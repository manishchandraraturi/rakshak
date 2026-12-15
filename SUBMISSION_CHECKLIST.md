# RAKSHAK — Submission & Verification Checklist

## Pre-Submission Technical Checklist
- [x] Persisted OpenVINO IR model files present at `ai/backend/model/rakshak_flood_risk.xml` and `.bin`
- [x] `GET /health` reports `status: "ok"`, `device: "CPU"`, `model_path`, `model_version`, `model_loaded_from_disk: true`
- [x] `ai/backend/benchmark.py` runs 600 synthetic scenarios and generates `ai/backend/metrics.json`
- [x] All `.gd` scripts pass `godot --headless --check-only` with 0 errors and 0 warnings
- [x] All vehicles (`Traffic`, `EmergencyVehicles`, dispatched `RescueVehicle`) stay strictly on road centerlines (`ROAD_Y = 0.128`) and stop/reroute at closed barriers
- [x] All citizens walk strictly on concrete sidewalks/crosswalks (`SIDEWALK_Y = 0.224`) and evacuate along sidewalks to the Relief Shelter during floods
- [x] All 5 PS01 pillars implemented: **Flooding** (`SPACE`), **Traffic** (`C`), **Drainage** (`Q`), **Waste Management** (`X`), and **Water Scarcity / Clean Supply** (`W`)
- [x] Multi-phase monsoon storm (`Calm` → `Light Rain` → `Heavy Monsoon` → `Peak Surge` → `Subsiding`), 8 incident types with countdowns (`Medical Emergency`, `Stranded Citizens`, `Blocked Drain / Pump Needed`, `Waste Overflow / Drain Blockage`, `Water Scarcity / Contaminated Supply`, `Building Collapse Risk`, `Power Outage`, `Traffic Gridlock`), `[F]` Evacuation, `[G]` AI Advisor, `[Tab]` 1x/2x speed, `[H]` Help overlay
- [x] Grounded matte municipal ops UI (`#14181d` / `#2b333c`, zero neon cyan glow) with compact single-row bottom bar fitting cleanly at `1280x720` and fullscreen
- [x] `README.md`, `CREDITS.md`, and `SUBMISSION_CHECKLIST.md` complete
- [x] `.gitignore` excludes `.godot/`, `_external/`, `*.tmp`, `*.import`, `__pycache__/`, `ai/backend/.deps_installed`

---

## Offline Fallback Test Steps
1. Start `ai\backend\start_backend.bat` and launch RAKSHAK in Godot (`F5`).
2. Confirm top-right HUD pill displays `OpenVINO CPU · X.XX ms` with green dot.
3. Terminate the backend terminal (`Ctrl+C`).
4. Observe the HUD pill transition to `Offline · Rule fallback` (red dot) within 3 seconds while vehicles, citizens, storm (`SPACE`), road closure (`C`), rescue (`E`), pump (`Q`), waste crew (`X`), and water tanker (`W`) continue smoothly.
5. Restart `start_backend.bat` and confirm live OpenVINO status automatically recovers.

---

## 90-Second Demo Script

- **0:00–0:15 | Calm City & Live OpenVINO Status:**
  Show Nagar-01 in natural daylight with matte `Z01`–`Z12` zone badges, dense Indian urban blocks & canal boats, vehicles on right-hand lanes, citizens on sidewalks, and `OpenVINO CPU · X.XX ms` in the top-right pill.
- **0:15–0:30 | Start Monsoon Storm (`SPACE`) & Zone Intel (`1`–`9` / Click):**
  Press `SPACE` to trigger the multi-phase monsoon storm and watch `AI FORECAST` populate with rising risk percentages and Flood ETAs. Click `Z04` (Hospital Road) to inspect drainage, waste load, clean water supply, and recommended action.
- **0:30–0:55 | All 5 PS01 Actions (`C`, `Q`, `X`, `W`, `F`):**
  Press `C` on `Z04` to deploy the road barrier + cones and reroute traffic; press `Q` to install a drainage pump skid; press `X` on a high-waste zone (`Z01`) to dispatch a waste truck clearing overflow props & drain blockage; press `W` to dispatch a water tanker restoring clean supply; press `F` to evacuate citizens along sidewalks.
- **0:55–1:12 | Incident Dispatch (`E`) & AI Off Comparison (`T`):**
  When an incident triggers, press `E` (or `[G] Apply` AI Advisor) to dispatch the matching vehicle along `RoadNetwork`. Toggle `T` to show `Off · Rule fallback` reactive mode contrast, then toggle `T` back On.
- **1:12–1:30 | Offline Resilience & 5-Pillar Debrief:**
  Summarize offline fallback resilience (`Offline · Rule fallback`) and show the Operations Debrief screen reporting Flood Mitigation %, Traffic Accessibility %, Drainage Capacity %, Waste Management % cleared, Clean Water Supply %, Citizens Rescued/Sheltered, Avg Response Time, AI Mode, and Avg AI Latency (ms).
