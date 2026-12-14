"""Benchmark OpenVINO CPU flood-risk IR model vs deterministic rule-based baseline.

Generates 600 synthetic validation scenarios (150 per class: Low, Moderate, High, Critical)
with physically grounded hydrological features, evaluates MAE, RMSE, 4-class accuracy,
avg/P95 inference latency (ms), and throughput on CPU, and saves ai/backend/metrics.json.
"""

from datetime import datetime, timezone
import json
from pathlib import Path
import time

import numpy as np
import openvino as ov

from main import (
    FEATURE_KEYS,
    MODEL_REL_PATH,
    MODEL_VERSION,
    MODEL_XML,
    _risk_class,
    _rule_risk,
    export_model,
)

METRICS_PATH = Path(__file__).resolve().parent / "metrics.json"


def _reference_hydrology_risk(row: np.ndarray) -> float:
    """Reference non-linear urban flood-risk ground truth in [0, 1]."""
    rainfall, duration, drainage, elevation, depth, impervious, distance = [
        float(v) for v in row
    ]
    runoff_pressure = (
        0.34 * rainfall * (0.55 + 0.45 * impervious)
        + 0.24 * duration * (0.50 + 0.50 * rainfall)
        + 0.36 * depth
        + 0.14 * impervious
    )
    mitigation = (
        0.26 * drainage
        + 0.24 * elevation
        + 0.14 * distance
    )
    net = runoff_pressure - mitigation + 0.10
    # Smooth hydrological saturation curve aligned with 0..1 risk bands.
    return float(np.clip(1.0 / (1.0 + np.exp(-5.0 * (net - 0.16))), 0.0, 1.0))


def generate_validation_dataset(
    per_class: int = 150, seed: int = 2026
) -> tuple[np.ndarray, np.ndarray, list[str]]:
    """Generate stratified synthetic scenarios across Low, Moderate, High, Critical."""
    rng = np.random.default_rng(seed)
    class_targets = ("Low", "Moderate", "High", "Critical")
    buckets: dict[str, list[tuple[np.ndarray, float]]] = {c: [] for c in class_targets}

    while any(len(buckets[c]) < per_class for c in class_targets):
        batch = rng.uniform(0.0, 1.0, size=(2048, len(FEATURE_KEYS))).astype(np.float32)
        for row in batch:
            gt = _reference_hydrology_risk(row)
            cls = _risk_class(gt)
            if len(buckets[cls]) < per_class:
                buckets[cls].append((row, gt))

    rows: list[np.ndarray] = []
    targets: list[float] = []
    labels: list[str] = []
    for cls in class_targets:
        for row, gt in buckets[cls]:
            rows.append(row)
            targets.append(gt)
            labels.append(cls)

    return (
        np.vstack(rows).astype(np.float32),
        np.array(targets, dtype=np.float32),
        labels,
    )


def _classification_accuracy(preds: np.ndarray, labels: list[str]) -> float:
    correct = sum(
        1 for pred, truth in zip(preds, labels) if _risk_class(float(pred)) == truth
    )
    return float(correct) / float(len(labels))


def run_benchmark() -> dict:
    if not MODEL_XML.exists():
        export_model()

    core = ov.Core()
    model = core.read_model(str(MODEL_XML))
    compiled = core.compile_model(model, "CPU")
    output_layer = compiled.output(0)

    X, y_true, y_labels = generate_validation_dataset(per_class=150, seed=2026)
    num_scenarios = int(X.shape[0])

    # Warmup OpenVINO CPU runtime.
    for i in range(25):
        _ = compiled([X[i : i + 1]])[output_layer]

    # Single-scenario OpenVINO CPU benchmark.
    ov_preds = np.empty(num_scenarios, dtype=np.float32)
    ov_latencies_ms = np.empty(num_scenarios, dtype=np.float64)
    total_start = time.perf_counter()
    for i in range(num_scenarios):
        sample = X[i : i + 1]
        t0 = time.perf_counter()
        out = compiled([sample])[output_layer]
        ov_latencies_ms[i] = (time.perf_counter() - t0) * 1000.0
        ov_preds[i] = float(out[0][0])
    total_ov_s = time.perf_counter() - total_start

    # 12-zone batch OpenVINO CPU benchmark (matches Godot 12-zone poll).
    batch_12 = X[:12]
    batch_latencies_ms = []
    for _ in range(200):
        t0 = time.perf_counter()
        _ = compiled([batch_12])[output_layer]
        batch_latencies_ms.append((time.perf_counter() - t0) * 1000.0)

    # Rule-based baseline benchmark.
    rule_preds = np.empty(num_scenarios, dtype=np.float32)
    rule_latencies_ms = np.empty(num_scenarios, dtype=np.float64)
    total_rule_start = time.perf_counter()
    for i in range(num_scenarios):
        row_list = X[i].tolist()
        t0 = time.perf_counter()
        rule_preds[i] = _rule_risk(row_list)
        rule_latencies_ms[i] = (time.perf_counter() - t0) * 1000.0
    total_rule_s = time.perf_counter() - total_rule_start

    ov_err = ov_preds - y_true
    rule_err = rule_preds - y_true

    metrics = {
        "model_name": "rakshak_flood_risk",
        "model_path": MODEL_REL_PATH,
        "model_version": MODEL_VERSION,
        "device": "CPU",
        "num_scenarios": num_scenarios,
        "class_distribution": {
            "Low": 150,
            "Moderate": 150,
            "High": 150,
            "Critical": 150,
        },
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "openvino_cpu": {
            "mae": round(float(np.mean(np.abs(ov_err))), 4),
            "rmse": round(float(np.sqrt(np.mean(ov_err ** 2))), 4),
            "classification_accuracy": round(_classification_accuracy(ov_preds, y_labels), 4),
            "avg_latency_ms": round(float(np.mean(ov_latencies_ms)), 4),
            "p95_latency_ms": round(float(np.percentile(ov_latencies_ms, 95)), 4),
            "batch12_avg_latency_ms": round(float(np.mean(batch_latencies_ms)), 4),
            "batch12_p95_latency_ms": round(float(np.percentile(batch_latencies_ms, 95)), 4),
            "throughput_rps": round(float(num_scenarios / total_ov_s), 2),
        },
        "rule_baseline": {
            "mae": round(float(np.mean(np.abs(rule_err))), 4),
            "rmse": round(float(np.sqrt(np.mean(rule_err ** 2))), 4),
            "classification_accuracy": round(_classification_accuracy(rule_preds, y_labels), 4),
            "avg_latency_ms": round(float(np.mean(rule_latencies_ms)), 4),
            "p95_latency_ms": round(float(np.percentile(rule_latencies_ms, 95)), 4),
            "throughput_rps": round(float(num_scenarios / total_rule_s), 2),
        },
    }

    METRICS_PATH.write_text(json.dumps(metrics, indent=2) + "\n", encoding="utf-8")
    return metrics


if __name__ == "__main__":
    result = run_benchmark()
    print(json.dumps(result, indent=2))
