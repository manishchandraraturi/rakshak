# RAKSHAK — AI City Disaster Command

**Game for Good 2026 | Track 1 — Problem Statement PS01 (Smart City Flood Resilience & Emergency Response)**

RAKSHAK is a real-time 3D smart-city disaster response simulation built in **Godot 4.8 (GL Compatibility)** paired with a local **Intel OpenVINO CPU** inference backend (**FastAPI**). Players manage **Nagar-01**, a 12-zone city diorama, during escalating monsoon storms—comparing predictive AI risk command against reactive rule-based fallback.

---

## Track 1 (PS01) Mapping

- **Predictive Early Warning:** OpenVINO CPU MLP evaluates 7 real-time zone features (`rainfall_intensity`, `rainfall_duration`, `drainage_capacity`, `terrain_elevation`, `water_depth`, `imperviousness`, `distance_to_drain`) every 1.5s to forecast flood risk (`Low`, `Moderate`, `High`, `Critical`) before streets submerge.
- **Preemptive Traffic & Infrastructure Protection:** Players inspect `Z01`–`Z12` risk telemetry, close vulnerable roads (`[C]`) with physical barriers that halt or reroute traffic on the road graph, and dispatch rescue units (`[E]`) along valid street paths.
- **AI vs Reactive Comparison (`[T]`):** Toggling AI OFF demonstrates reactive emergency management without early forecasts, resulting in delayed incident detection and lower mission scores.
- **Resilient Offline Operation:** If the local OpenVINO server stops or is unreachable, the simulation seamlessly transitions to `AI: OFFLINE — RULE FALLBACK` without interrupting gameplay.

---

## Architecture

```
+-----------------------------------+        HTTP POST /predict-batch (1.5s)       +----------------------------------------+
|  Godot 4.8 (GL Compatibility)     | -------------------------------------------> |  FastAPI Backend (127.0.0.1:8000)      |
|  - Nagar01 3D City & Canal        |                                              |  - Loads persisted OpenVINO IR model   |
|  - RoadNetwork & Sidewalk Graph   | <------------------------------------------- |    ai/backend/model/rakshak_flood_risk |
|  - FloodSimulator & ZoneManager   |   {results[], inference_ms, device: "CPU"}   |  - Falls back to deterministic rules   |
|  - Compact Command HUD & Audio    |                                              |    if OpenVINO runtime is unavailable  |
+-----------------------------------+                                              +----------------------------------------+
```

Key files:
- `scenes/Main.tscn`, `scenes/city/Nagar01.tscn`, `scenes/ui/HUD.tscn`
- `scripts/gameplay/game_manager.gd` — mission loop, lighting/weather, AI polling, rescue `PathFollow3D` dispatch
- `scripts/city/nagar01.gd` — batched MultiMesh smart-city diorama, canal, bridges, and earth skirt
- `scripts/city/road_network.gd` — explicit road-centerline (`ROAD_Y = 0.128`) & sidewalk (`SIDEWALK_Y = 0.224`) waypoint graphs
- `scripts/city/traffic.gd`, `scripts/city/emergency_vehicles.gd`, `scripts/city/citizens.gd` — road-locked vehicles & sidewalk-locked citizens
- `scripts/simulation/flood_simulator.gd`, `scripts/simulation/zone_manager.gd`
- `scripts/ui/hud.gd`, `scripts/audio/audio_manager.gd`
- `ai/backend/main.py`, `ai/backend/benchmark.py`, `ai/backend/metrics.json`, `ai/backend/model/rakshak_flood_risk.xml` (+ `.bin`)

---

## Run Instructions

### Quick One-Command Launch
Run `run_all.bat` at the project root to start the OpenVINO CPU backend and launch Godot 4.8 together:
```bat
run_all.bat
```

### 1. Start the OpenVINO CPU Backend
Double-click `ai\backend\start_backend.bat` (or run from terminal):
```bat
cd E:\Projects\rakshak\ai\backend
start_backend.bat
```
Verify health endpoint at `http://127.0.0.1:8000/health`:
```json
{
  "status": "ok",
  "device": "CPU",
  "backend": "openvino",
  "model_path": "ai/backend/model/rakshak_flood_risk.xml",
  "model_version": "1.0.0",
  "model_loaded_from_disk": true,
  "fallback": false
}
```

### 2. Launch the Game (Godot 4.8)
Open `E:\Projects\rakshak\project.godot` in **Godot 4.8** and press **F5** (or run `Godot_v4.8-stable_win64.exe --path E:\Projects\rakshak`).

---

## Controls

| Input | Action |
|---|---|
| `SPACE` | Start / stop multi-phase monsoon storm (`Light Rain` → `Heavy Monsoon` → `Peak Surge` → `Subsiding`) |
| `1`–`9` or Click Zone / Badge | Select zone (`Z01`–`Z12`) |
| `C` | Close / reopen selected zone road (deploys barrier & reroutes vehicles) |
| `E` | Dispatch matching rescue unit (`Ambulance` / `Fire` / `Pump`) along road graph to active incident |
| `Q` | Deploy Pump / Sandbag to drain water & boost local drainage in selected zone |
| `F` | Order citizen evacuation along sidewalks to Relief Shelter (`SHELTER X/18`) |
| `G` | Apply AI Advisor recommended action |
| `T` | Toggle AI ON (OpenVINO CPU) / OFF (Reactive Rule Fallback) |
| `Tab` | Toggle simulation speed (`1x` / `2x`) |
| `H` | Toggle Track 1 PS01 Briefing & Controls overlay |
| `Arrows` / `Wheel` / `Home` | Pan, zoom, and reset camera |
| `P` | Pause / resume mission |
| `R` | Restart mission |
| `M` | Mute / unmute procedural audio |
| `F11` | Toggle fullscreen / maximized window |

---

## OpenVINO Benchmark Metrics (`ai/backend/metrics.json`)

Generated via `python ai/backend/benchmark.py` across **600 synthetic validation scenarios** (150 each for `Low`, `Moderate`, `High`, `Critical`) on `CPU`:

| Metric | OpenVINO CPU (`rakshak_flood_risk.xml`) | Rule-Based Baseline |
|---|---|---|
| MAE | **0.1286** | 0.1787 |
| RMSE | **0.1434** | 0.1945 |
| 4-Class Accuracy | **73.33%** (`0.7333`) | 37.50% (`0.375`) |
| Avg Inference Latency (1 zone) | **0.3337 ms** | 0.0011 ms |
| P95 Inference Latency (1 zone) | **0.8028 ms** | 0.0011 ms |
| Avg Batch-12 Latency | **0.1669 ms** (P95: **0.2357 ms**) | — |
| Throughput | **2,930.27 req/s** | — |

---

## Offline Fallback Proof

1. With the game running and `AI: OPENVINO CPU | 0.xx ms | LIVE` active, stop the Python backend (`Ctrl+C` or close `start_backend.bat`).
2. Within ~1.5–3.0s, the top-right pill switches to **`AI: OFFLINE — RULE FALLBACK`**, the Zone Intel card marks risk values as `(Rule)`, and gameplay continues uninterrupted at 60 FPS.
3. Restarting `start_backend.bat` automatically restores live OpenVINO CPU inference on the next poll.

---

## Known Limitations

- The OpenVINO IR MLP uses calibrated analytical weights (`rakshak_flood_risk.xml` / `.bin`) rather than historical city gauge telemetry; retraining on real hydrological sensor logs is drop-in via the same 7-feature schema.
- Flood propagation uses a uniform water plane height (`water_level`) compared against per-zone `flood_threshold` rather than a full 2D shallow-water Navier-Stokes solver, prioritizing steady 60 FPS under Compatibility rendering.
- Zones `Z10`–`Z12` are selected by clicking their 3D markers or HUD badges (`1`–`9` map to `Z01`–`Z09`).
