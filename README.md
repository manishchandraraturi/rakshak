# RAKSHAK — Nagar-01 Municipal Command

**Game for Good 2026 | Track 1 — Problem Statement PS01 (Rebuild India: Intelligent Cities)**

Live Demo https://s-kunwar.itch.io/rakshak

RAKSHAK is a real-time 3D smart-city simulation and civic decision-support prototype built in **Godot 4.8 (GL Compatibility)** paired with a local **Intel OpenVINO CPU** inference backend (**FastAPI**). Players command **Nagar-01**, a 12-zone Indian ward diorama, solving **all five PS01 urban challenges**—**flooding**, **traffic**, **water scarcity**, **drainage**, and **waste management**—while experiencing firsthand how predictive edge AI outperforms reactive rule-based crisis response.

<p align="center">
  <img src="https://github.com/user-attachments/assets/771d3161-8018-44a2-94e3-203c2ba5f7b9" alt="RAKSHAK Nagar-01 3D Smart City Diorama Overview" width="100%" />
</p>

---

## Real-World Social Impact & Beyond-the-Jam Utility

Urban monsoon disasters in India rarely fail from a single point of breakdown; they cascade because drainage, sanitation, traffic, and water networks are managed in silos. While built as an interactive tactical simulation, **RAKSHAK** is designed around a digital-twin architecture that creates direct value for three real-world groups:

1. **Urban & City Planners (Terrain- & Rainfall-Aware Master Planning):**
   - **Pre-Construction Stress Testing:** Planners can model how proposed road networks, surface imperviousness (concrete vs. permeable cover), canal bottlenecks, and drain spacing behave under localized rainfall intensities before laying asphalt.
   - **Infrastructure Prioritization:** By observing which low-lying zones (`terrain_elevation`) suffer compounding `drain_blockage` from uncollected solid waste, municipal engineers can target high-ROI interventions—such as decentralized storm-drain grates, retention basins, and waste-collection routes—where they prevent the widest downstream gridlock.

2. **Homebuyers & Residents (Hyper-Local Climate & Livability Due Diligence):**
   - **Neighborhood Crisis Readiness:** Buying a home in a rapidly developing ward often hides seasonal risks that are invisible during dry months. Using RAKSHAK's zone-level telemetry (`terrain_elevation`, `distance_to_drain`, `drainage_capacity`, and flood thresholds), prospective homebuyers and residents can visualize how a specific micro-neighborhood and its access roads perform during a peak monsoon surge.
   - **Emergency Access & Utility Resilience:** Residents can evaluate whether critical egress routes remain passable for ambulances during waterlogging, how quickly local water supply (`water_supply`) degrades under contamination pressure, and how close their block sits to relief shelters.

3. **Tier-2 & Tier-3 Municipal Control Rooms (Zero-Cloud Edge Analytics):**
   - **Offline-First Edge AI:** Severe storms frequently knock out cellular backhaul and cloud connectivity right when decisions matter most. Running **Intel OpenVINO** locally on standard municipal CPU hardware proves that sub-millisecond multi-sensor risk forecasting (`0.167 ms` per 12-zone batch) requires zero cloud dependency or expensive discrete GPUs.

---

## Track 1 (PS01) Mapping — All 5 Urban Pillars

<p align="center">
  <img src="https://github.com/user-attachments/assets/c9477047-83c2-4e2a-88cf-b2d9f62d195d" alt="Monsoon Surge and Zone Telemetry HUD" width="100%" />
</p>

1. **Flood Mitigation (`SPACE` / `Z01`–`Z12`):** Multi-phase monsoon storm (`Calm` → `Light Rain` → `Heavy Monsoon` → `Peak Surge` → `Subsiding`) with rising floodwater, lightning/thunder, and OpenVINO CPU risk forecasts (`Low`, `Moderate`, `High`, `Critical`) evaluated every 1.5s across 7 real-time zone features (`rainfall_intensity`, `rainfall_duration`, `drainage_capacity`, `terrain_elevation`, `water_depth`, `imperviousness`, `distance_to_drain`).
2. **Traffic Accessibility (`C`):** Preemptive road closures deploy physical barriers + cones on `Z01`–`Z12` intersections; vehicles stay strictly on right-hand lanes (`RoadNetwork`) and stop/reroute around closed or flooded roads without crossing lawns. `Traffic Gridlock` incidents also impact urban mobility.
3. **Drainage Capacity (`Q`):** Deploying municipal drainage pumps lowers flood depth, installs a 3D pump skid prop, boosts local drainage capacity, and resolves `Blocked Drain / Pump Needed` incidents.
4. **Waste Management (`X`):** Each zone tracks `waste_level` (`0–100%`) and resulting `drain_blockage` (`0–1`), which feeds directly into effective `drainage_capacity` sent to OpenVINO. Zones at `>= 65%` waste display 3D overflowing bin/debris props. Dispatching a Waste Crew (`caminhao_lixo.glb` along `RoadNetwork`) clears waste, unblocks drains, and resolves `Waste Overflow / Drain Blockage` incidents.
5. **Water Scarcity & Clean Supply (`W`):** Each zone tracks `water_supply` (`0–100%`), which drops during flooding, heavy surges, power outages, or high waste contamination. Dispatching a Water Tanker (`caminhao_pipa.glb` along `RoadNetwork`) restores clean supply to `100%` and resolves `Water Scarcity / Contaminated Supply` incidents.

### Simulation & Telemetry Views

| Tactical Crisis Response & Road Rerouting | Zone Intel & AI Advisor Prioritization |
| :---: | :---: |
| <img src="https://github.com/user-attachments/assets/f5b34bc4-7398-4c24-ab5a-72f6a307a3c3" alt="Tactical Crisis Response and Road Rerouting" width="100%" /> | <img src="https://github.com/user-attachments/assets/d63d4dfb-f76f-48ed-9642-63dfab0d60b5" alt="Zone Intel and AI Advisor HUD" width="100%" /> |

| OpenVINO Live Telemetry Pill | Offline / Rule-Based Fallback State |
| :---: | :---: |
| <img src="https://github.com/user-attachments/assets/2bffcbc9-b74f-4417-8cb9-64f109aa00f9" alt="OpenVINO Live Telemetry Status" width="100%" /> | <img src="https://github.com/user-attachments/assets/858dfdfe-0a76-49a8-a2c9-051d142c7b13" alt="Offline Rule Fallback Status" width="100%" /> |

### Additional Resilience Guarantees
- **AI vs. Reactive A/B Comparison (`T`):** Toggling AI OFF switches to `Off · Rule fallback` without early warnings or advisor recommendations, demonstrating delayed emergency response.
- **Resilient Offline Operation:** If the local OpenVINO server stops or is unreachable, the HUD gracefully switches to `Offline · Rule fallback` without interrupting 60 FPS gameplay.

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

### Key Project Files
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
| `C` | Close / reopen selected zone road (deploys barrier & cones, reroutes vehicles) |
| `E` | Dispatch matching rescue unit (`Ambulance` / `Fire` / `Water Tanker` / `Waste Truck`) along road graph |
| `Q` | Deploy Drainage Pump to lower water depth & boost local drainage in selected zone |
| `F` | Order citizen evacuation along sidewalks to Relief Shelter (`Shelter X/18`) |
| `X` | Dispatch Waste Crew (`caminhao_lixo`) to clear waste overflow & unblock zone drainage |
| `W` | Dispatch Water Tanker (`caminhao_pipa`) to restore clean water supply to `100%` |
| `G` | Apply AI Advisor recommended action across all 5 urban pillars |
| `T` | Toggle AI On (`OpenVINO CPU`) / Off (`Rule fallback`) |
| `Tab` | Toggle simulation speed (`1x` / `2x`) |
| `H` | Toggle PS01 Briefing & Controls overlay |
| `Arrows` / `Wheel` / `Home` | Pan, zoom, and reset camera |
| `P` | Pause / resume mission |
| `R` | Restart mission |
| `M` | Mute / unmute procedural audio |
| `F11` | Toggle fullscreen / maximized window |
a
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

1. With the game running and `OpenVINO CPU · X.XX ms` live in the top-right status pill, stop the Python backend (`Ctrl+C` or close `start_backend.bat`).
2. Within ~1.5–3.0s, the pill switches to **`Offline · Rule fallback`**, the Zone Intel card marks risk values as `(Rule)`, and gameplay continues uninterrupted at 60 FPS.
3. Restarting `start_backend.bat` automatically restores live OpenVINO CPU inference on the next poll.

---

## Known Limitations & Roadmap

- **Sensor Retraining:** The OpenVINO IR MLP currently uses calibrated analytical weights (`rakshak_flood_risk.xml` / `.bin`) rather than historical city gauge telemetry; retraining on real municipal rain-gauge, DEM elevation, and IoT drain-sensor logs is drop-in via the same 7-feature schema.
- **Hydrological Solver:** Flood propagation uses a uniform water plane height (`water_level`) compared against per-zone `flood_threshold` rather than a full 2D shallow-water Navier-Stokes solver, prioritizing steady 60 FPS under Compatibility rendering.
- **Zone Hotkeys:** Zones `Z10`–`Z12` can be selected by clicking their 3D markers or HUD badges (`1`–`9` map to `Z01`–`Z09`).
