"""RAKSHAK flood-risk inference backend.

Persists and loads an OpenVINO IR risk model (7 inputs -> 1 output) on CPU:
    ai/backend/model/rakshak_flood_risk.xml (+ .bin)

The graph is a two-layer MLP:
    features (N, 7) -> matmul(W1) + b1 -> clamp(0, 6) -> matmul(W2) + b2 -> clamp(0, 1)

Endpoint list:
    GET  /health         backend, model path/version, and device status
    POST /predict-risk   one feature dict -> risk score
    POST /predict-batch  many feature dicts -> risk scores

If OpenVINO is missing or inference fails, the API answers with a deterministic
rule-based score and marks the answer with "fallback": true.
"""

from pathlib import Path
import os
import time
from typing import List, Optional

import numpy as np

MODEL_VERSION = "1.0.0"
BACKEND_DIR = Path(__file__).resolve().parent
MODEL_DIR = BACKEND_DIR / "model"
MODEL_XML = MODEL_DIR / "rakshak_flood_risk.xml"
MODEL_BIN = MODEL_DIR / "rakshak_flood_risk.bin"
MODEL_REL_PATH = "ai/backend/model/rakshak_flood_risk.xml"

try:
    import openvino as ov
    from openvino import opset13 as ops

    OV_IMPORT_ERROR: Optional[str] = None
except Exception as exc:  # noqa: BLE001 - any import problem means fallback mode
    ov = None
    ops = None
    OV_IMPORT_ERROR = "openvino import failed: {}".format(exc)

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

FEATURE_KEYS = (
    "rainfall_intensity",
    "rainfall_duration",
    "drainage_capacity",
    "terrain_elevation",
    "water_depth",
    "imperviousness",
    "distance_to_drain",
)

# Hidden layer weights, one row per feature, four hidden units.
W1 = np.array(
    [
        [1.2, 0.8, 1.5, 0.6],    # rainfall_intensity
        [0.9, 1.1, 0.7, 1.3],    # rainfall_duration
        [-0.8, -0.6, -1.0, -0.4],  # drainage_capacity (better drainage = less risk)
        [-0.9, -0.5, -1.1, -0.7],  # terrain_elevation (higher ground = less risk)
        [1.3, 1.0, 1.6, 0.8],    # water_depth
        [1.1, 0.9, 1.2, 0.6],    # imperviousness
        [-0.7, -0.5, -0.9, -0.6],  # distance_to_drain (closer drain = more risk)
    ],
    dtype=np.float32,
)
B1 = np.array([0.2, 0.1, -0.3, 0.0], dtype=np.float32)
W2 = np.array([[0.18], [0.14], [0.22], [0.12]], dtype=np.float32)
B2 = np.array([0.02], dtype=np.float32)


def _build_ov_model():
    """Build the OpenVINO MLP graph in memory."""
    features = ops.parameter([-1, 7], np.float32, name="features")
    hidden = ops.matmul(features, ops.constant(W1), False, False)
    hidden = ops.add(hidden, ops.constant(B1))
    hidden = ops.clamp(hidden, np.array(0.0, np.float32), np.array(6.0, np.float32))
    output = ops.matmul(hidden, ops.constant(W2), False, False)
    output = ops.add(output, ops.constant(B2))
    output = ops.clamp(output, np.array(0.0, np.float32), np.array(1.0, np.float32))
    return ov.Model([output.output(0)], [features], "rakshak_risk_mlp")


def export_model() -> Path:
    """Build and persist the OpenVINO IR model (.xml + .bin) to disk."""
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    ov_model = _build_ov_model()
    ov.save_model(ov_model, str(MODEL_XML))
    return MODEL_XML


COMPILED = None
CORE = None
MODEL = None
MODEL_LOADED_FROM_DISK = False
BACKEND_ERROR: Optional[str] = OV_IMPORT_ERROR
try:
    if ops is None:
        raise RuntimeError(BACKEND_ERROR or "openvino is not available")
    CORE = ov.Core()
    if not (MODEL_XML.exists() and MODEL_BIN.exists()):
        export_model()
    MODEL = CORE.read_model(str(MODEL_XML))
    MODEL_LOADED_FROM_DISK = True
    COMPILED = CORE.compile_model(MODEL, "CPU")
    BACKEND_ERROR = None
except Exception as exc:  # noqa: BLE001 - start in fallback mode instead of crashing
    COMPILED = None
    MODEL_LOADED_FROM_DISK = False
    BACKEND_ERROR = "{}: {}".format(type(exc).__name__, exc)

app = FastAPI(title="RAKSHAK AI Backend", version="1.0.0")

# CORS: allow the web game (Vercel) to call this API. Set ALLOWED_ORIGINS env
# to a comma-separated list (e.g. "https://your-game.vercel.app") in production.
# Default "*" keeps local dev and initial deploys working.
_allowed_origins = [o.strip() for o in os.environ.get("ALLOWED_ORIGINS", "*").split(",") if o.strip()]
app.add_middleware(
    CORSMiddleware,
    allow_origins=_allowed_origins or ["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


class RiskRequest(BaseModel):
    rainfall_intensity: float = 0.0
    rainfall_duration: float = 0.0
    drainage_capacity: float = 0.6
    terrain_elevation: float = 0.5
    water_depth: float = 0.0
    imperviousness: float = 0.7
    distance_to_drain: float = 0.5


class ZoneRiskRequest(RiskRequest):
    zone_id: str = ""


class BatchRequest(BaseModel):
    zones: List[ZoneRiskRequest] = []


def _clamp01(value) -> float:
    try:
        number = float(value)
    except (TypeError, ValueError):
        return 0.0
    return max(0.0, min(1.0, number))


def _row(payload) -> list:
    return [_clamp01(getattr(payload, key, 0.0)) for key in FEATURE_KEYS]


def _risk_class(risk: float) -> str:
    if risk >= 0.85:
        return "Critical"
    if risk >= 0.6:
        return "High"
    if risk >= 0.3:
        return "Moderate"
    return "Low"


def _rule_risk(row: list) -> float:
    """Deterministic rule score, used only when OpenVINO cannot answer."""
    rainfall, duration, drainage, elevation, depth, impervious, distance = row
    weighted = (
        1.6 * rainfall
        + 1.2 * duration
        + 1.4 * depth
        + 1.3 * impervious
        - 1.2 * elevation
        - 1.1 * drainage
        - 0.8 * distance
    )
    return _clamp01(0.5 + 0.3 * weighted)


def _infer(matrix: np.ndarray) -> np.ndarray:
    result = COMPILED([matrix])
    output = result[COMPILED.output(0)]
    return np.asarray(output, dtype=np.float32).reshape(-1)


def _startup_note() -> str:
    if COMPILED is not None:
        return "OpenVINO IR model loaded from {} (v{}) and compiled on CPU".format(
            MODEL_REL_PATH, MODEL_VERSION
        )
    return "OpenVINO unavailable, rule fallback active: {}".format(BACKEND_ERROR)


@app.on_event("startup")
def _log_startup() -> None:
    print("[RAKSHAK] {}".format(_startup_note()))


@app.get("/health")
def health() -> dict:
    if COMPILED is None:
        return {
            "status": "degraded",
            "device": "CPU",
            "backend": "rule-fallback",
            "model_path": MODEL_REL_PATH,
            "model_version": MODEL_VERSION,
            "model_loaded_from_disk": MODEL_LOADED_FROM_DISK,
            "fallback": True,
            "error": BACKEND_ERROR,
        }
    return {
        "status": "ok",
        "device": "CPU",
        "backend": "openvino",
        "model_path": MODEL_REL_PATH,
        "model_version": MODEL_VERSION,
        "model_loaded_from_disk": MODEL_LOADED_FROM_DISK,
        "fallback": False,
    }


@app.post("/predict-risk")
def predict_risk(payload: RiskRequest) -> dict:
    row = _row(payload)
    fallback = COMPILED is None

    started = time.perf_counter()
    if fallback:
        risk = _rule_risk(row)
    else:
        try:
            risk = float(_infer(np.array([row], dtype=np.float32))[0])
        except Exception:  # noqa: BLE001 - never fail the request
            fallback = True
            risk = _rule_risk(row)
    elapsed_ms = round((time.perf_counter() - started) * 1000.0, 2)

    response = {
        "risk": round(risk, 4),
        "risk_class": _risk_class(risk),
        "inference_ms": elapsed_ms,
        "device": "CPU",
    }
    if fallback:
        response["fallback"] = True
        response["backend"] = "rule-fallback"
        response["note"] = "OpenVINO unavailable, deterministic rule score used"
    return response


@app.post("/predict-batch")
def predict_batch(payload: BatchRequest) -> dict:
    zones = payload.zones or []
    if not zones:
        return {"results": [], "inference_ms": 0.0, "device": "CPU"}

    rows = [_row(zone) for zone in zones]
    matrix = np.array(rows, dtype=np.float32)
    fallback = COMPILED is None

    started = time.perf_counter()
    if fallback:
        risks = [_rule_risk(row) for row in rows]
    else:
        try:
            risks = [float(value) for value in _infer(matrix)]
        except Exception:  # noqa: BLE001 - never fail the request
            fallback = True
            risks = [_rule_risk(row) for row in rows]
    elapsed_ms = round((time.perf_counter() - started) * 1000.0, 2)

    results = []
    for index, (zone, risk) in enumerate(zip(zones, risks)):
        zone_id = zone.zone_id or "zone_{}".format(index)
        results.append(
            {
                "zone_id": zone_id,
                "risk": round(float(risk), 4),
                "risk_class": _risk_class(float(risk)),
            }
        )

    response = {
        "results": results,
        "inference_ms": elapsed_ms,
        "device": "CPU",
        "ai": not fallback,
    }
    if fallback:
        response["fallback"] = True
        response["backend"] = "rule-fallback"
        response["note"] = "OpenVINO unavailable, deterministic rule scores used"
    return response


if __name__ == "__main__":
    import uvicorn

    # PORT is provided by hosts like Render; default 8000 keeps local dev unchanged.
    port = int(os.environ.get("PORT", "8000"))
    # Bind 0.0.0.0 so cloud hosts can route traffic; localhost access still works.
    uvicorn.run(app, host="0.0.0.0", port=port)
