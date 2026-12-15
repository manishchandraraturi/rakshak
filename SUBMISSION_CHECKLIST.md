# RAKSHAK — Submission & Verification Checklist

## Pre-Submission Technical Checklist
- [x] Persisted OpenVINO IR model files present at `ai/backend/model/rakshak_flood_risk.xml` and `.bin`
- [x] `GET /health` reports `status: "ok"`, `device: "CPU"`, `model_path`, `model_version`, `model_loaded_from_disk: true`
- [x] `ai/backend/benchmark.py` runs 600 synthetic scenarios and generates `ai/backend/metrics.json`
- [x] All `.gd` scripts pass `godot --headless --check-only` with 0 errors and 0 warnings
- [x] All vehicles (`Traffic`, `EmergencyVehicles`, dispatched `RescueVehicle`) stay strictly on road centerlines (`ROAD_Y = 0.128`) and stop/reroute at closed barriers
- [x] All citizens walk strictly on concrete sidewalks/crosswalks (`SIDEWALK_Y = 0.224`) and evacuate along sidewalks to the Relief Shelter during floods
- [x] Multi-phase monsoon storm (`Calm` → `Light Rain` → `Heavy Monsoon` → `Peak Surge` → `Subsiding`), 6 incident types with countdowns, `[Q]` Pump, `[F]` Evacuation, `[G]` AI Advisor, `[Tab]` 1x/2x speed, `[H]` Help overlay
- [x] `README.md`, `CREDITS.md`, and `SUBMISSION_CHECKLIST.md` complete
- [x] `.gitignore` excludes `.godot/`, `_external/`, `*.tmp`, `*.import`, `__pycache__/`, `ai/backend/.deps_installed`

---

## Offline Fallback Test Steps
1. Start `ai\backend\start_backend.bat` and launch RAKSHAK in Godot (`F5`).
2. Confirm top-right HUD pill displays `AI: OPENVINO CPU | 0.xx ms | LIVE`.
3. Terminate the backend terminal (`Ctrl+C`).
4. Observe the HUD pill transition to `AI: OFFLINE — RULE FALLBACK` within 3 seconds while vehicles, citizens, storm toggle (`SPACE`), road closure (`C`), and rescue dispatch (`E`) continue smoothly.
5. Restart `start_backend.bat` and confirm live OpenVINO status automatically recovers.

---

## 90-Second Demo Script

- **0:00–0:15 | Calm City & Live OpenVINO Status:**
  Show Nagar-01 in calm sunlight with crisp floating zone badges (`Z01`–`Z12`), vibrant diorama slab & canal boats, vehicles on roads, citizens on sidewalks, and `AI: OPENVINO CPU | 0.xx ms | LIVE` in the top-right pill.
- **0:15–0:30 | Start Monsoon Storm (`SPACE`) & Zone Intel (`1`–`9` / Click):**
  Press `SPACE` to trigger monsoon rain and watch `AI PREDICTION FEED` populate with rising risk percentages and Flood ETAs. Click `Z04` (Hospital Road) to inspect drainage, elevation, and recommended action.
- **0:30–0:50 | Preemptive Road Closure (`C`) & Traffic Rerouting:**
  Press `C` on `Z04` to deploy the 3D `ROAD CLOSED` barrier; show approaching traffic halting cleanly before the barrier and rerouting along open streets without crossing lawns.
- **0:50–1:10 | Incident & Rescue Dispatch (`E`) + AI OFF Comparison (`T`):**
  When an incident triggers, press `E` to dispatch an ambulance following the street `PathFollow3D` route to the zone. Briefly press `T` to show `AI: OFF — RULE FALLBACK` reactive mode contrast, then press `T` back ON.
- **1:10–1:30 | Offline Resilience & Mission Debrief:**
  Briefly mention/show offline rule-fallback resilience (`AI: OFFLINE — RULE FALLBACK`) and the Mission Debrief summary displaying Citizens Rescued, Infrastructure Saved %, AI Mode (`ON — OPENVINO CPU`), and measured Avg AI Latency (ms).
