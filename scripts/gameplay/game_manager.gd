extends Node3D

## Mission controller: camera, mood, AI risk polling, incidents, rescues, timer, HUD.

# Localhost default keeps desktop dev working (run_all.bat / start_backend.bat).
# Web builds default to the deployed Render backend.
# Override via env: RAKSHAK_BACKEND_URL=https://...
# Or override via res://backend_config.cfg:
#   [backend]
#   url="https://<your-render-service>.onrender.com"
const DEFAULT_BACKEND_URL := "http://127.0.0.1:8000"
const WEB_BACKEND_URL := "https://rakshak-ai-backend-66uz.onrender.com"
var backend_url: String = DEFAULT_BACKEND_URL
const AI_POLL_INTERVAL := 1.5
const MISSION_DURATION := 120.0
const MAX_RESCUE_UNITS := 3
const MAX_PUMP_CHARGES := 2
const PUMP_RECHARGE_SEC := 35.0
const MAX_WASTE_CHARGES := 3
const WASTE_RECHARGE_SEC := 30.0
const MAX_TANKER_CHARGES := 2
const TANKER_RECHARGE_SEC := 35.0
const WARNING_LEAD_TIME := 5.0
const SPAWN_MIN := 6.0
const SPAWN_MAX := 10.0
const MAX_INCIDENTS := 5

const CAM_DEFAULT_POS := Vector3(72, 54, 48)
const CAM_DEFAULT_LOOK := Vector3(0, 0, -1)
const CAM_DEFAULT_SIZE := 122.0

const INCIDENT_TYPES: Array = [
	{"name": "Medical Emergency", "unit": "ambulancia", "ttl": 34.0},
	{"name": "Stranded Citizens", "unit": "caminhao_bombeiros", "ttl": 36.0},
	{"name": "Blocked Drain / Pump Needed", "unit": "caminhao_pipa", "ttl": 38.0},
	{"name": "Waste Overflow / Drain Blockage", "unit": "caminhao_lixo", "ttl": 36.0},
	{"name": "Water Scarcity / Contaminated Supply", "unit": "caminhao_pipa", "ttl": 36.0},
	{"name": "Building Collapse Risk", "unit": "caminhao_bombeiros", "ttl": 32.0},
	{"name": "Power Outage", "unit": "caminhao_bombeiros", "ttl": 40.0},
	{"name": "Traffic Gridlock", "unit": "caminhao_bombeiros", "ttl": 35.0},
]

const CALM_LIGHT := Color(1.0, 0.94, 0.84)
const STORM_LIGHT := Color(0.50, 0.62, 0.78)
const CALM_SKY_TOP := Color("#3c6e9f")
const CALM_SKY_HORIZON := Color("#c9d6e2")
const STORM_SKY_TOP := Color("#141e2b")
const STORM_SKY_HORIZON := Color("#33475b")
const CALM_AMBIENT := Color(0.42, 0.52, 0.66)
const STORM_AMBIENT := Color(0.26, 0.34, 0.46)
const STORM_FOG := Color(0.14, 0.20, 0.28)

@onready var nagar01: Node3D = $Nagar01
@onready var flood_simulator: FloodSimulator = $FloodSimulator
@onready var zone_manager: ZoneManager = $ZoneManager
@onready var citizens: Citizens = $Citizens
@onready var traffic: Traffic = $Traffic
@onready var emergency_vehicles: EmergencyVehicles = $EmergencyVehicles
@onready var hud: GameHUD = $HUD
@onready var audio: Node = $AudioManager

var ai_enabled: bool = true
var ai_online: bool = false
var _ai_ever_polled: bool = false
var _ai_fail_streak: int = 0
var ai_latency_ms: float = 0.0
var _ai_latency_sum: float = 0.0
var _ai_latency_count: int = 0
var _ai_uses_fallback: bool = true

var mission_running: bool = false
var mission_over: bool = false
var time_left: float = MISSION_DURATION
var _mission_time: float = 0.0
var _paused: bool = false
var _sim_speed: float = 1.0
var _help_open: bool = false

var rescue_units: int = MAX_RESCUE_UNITS
var pump_charges: int = MAX_PUMP_CHARGES
var _pump_recharge_timer: float = 0.0
var _pumps_deployed: int = 0
var waste_charges: int = MAX_WASTE_CHARGES
var _waste_recharge_timer: float = 0.0
var _waste_crews_dispatched: int = 0
var _waste_cleared_total: float = 0.0
var tanker_charges: int = MAX_TANKER_CHARGES
var _tanker_recharge_timer: float = 0.0
var _tankers_dispatched: int = 0
var _water_restored_total: float = 0.0
var _evac_ordered: bool = false
var citizens_rescued: int = 0
var _ignored_incidents: int = 0
var _casualties: int = 0
var response_times: Array[float] = []
var incidents: Array[Dictionary] = []
var _handled_incidents: int = 0
var _advisor_state: Dictionary = {"action": "none", "zone_id": "", "text": "Monitoring Nagar-01", "confidence": 0}
var _cam_pan := Vector2.ZERO
var _cam_zoom: float = CAM_DEFAULT_SIZE

var _http: HTTPRequest
var _http_busy: bool = false
var _poll_timer: float = 0.0
var _spawn_timer: float = SPAWN_MIN
var _pending_warnings: Array[Dictionary] = []
var _alert_text: String = ""
var _alert_timer: float = 0.0
var _rng := RandomNumberGenerator.new()
var _prev_risks: Dictionary = {}
var _rain_audio_on: bool = false
var _flood_audio_on: bool = false

var _storm: float = 0.0
var _flash: float = 0.0
var _flash_timer: float = 5.0
var _light: DirectionalLight3D
var _rim_light: DirectionalLight3D
var _environment: Environment
var _sky_material: ProceduralSkyMaterial


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_camera()
	_setup_light_and_environment()
	_rng.randomize()
	_resolve_backend_url()

	_http = HTTPRequest.new()
	_http.name = "AiHttp"
	_http.use_threads = true
	_http.timeout = 2.0
	add_child(_http)
	_http.request_completed.connect(_on_ai_response)

	hud.toggle_ai_requested.connect(_toggle_ai)
	hud.close_road_requested.connect(_toggle_road)
	hud.dispatch_requested.connect(_dispatch_rescue)
	hud.pump_requested.connect(_deploy_pump)
	hud.evac_requested.connect(_toggle_evac)
	hud.waste_requested.connect(_dispatch_waste)
	hud.water_requested.connect(_dispatch_water)
	hud.apply_advice_requested.connect(_apply_advisor_action)
	hud.speed_requested.connect(_toggle_speed)
	hud.help_requested.connect(_toggle_help)
	hud.pause_requested.connect(_toggle_pause)
	hud.restart_requested.connect(_restart_mission)
	hud.storm_requested.connect(_toggle_storm)
	hud.fullscreen_requested.connect(_toggle_fullscreen)
	hud.mute_requested.connect(_toggle_mute)
	hud.zone_badge_clicked.connect(_on_zone_badge_clicked)
	hud.hide_end_screen()

	traffic.set_zone_manager(zone_manager)
	emergency_vehicles.set_zone_manager(zone_manager)
	zone_manager.set_ai_enabled(ai_enabled)
	citizens.set_flood_level(flood_simulator.water_level)
	traffic.set_flood_level(flood_simulator.water_level)
	hud.set_weather("Calm", Color("#3b9a68"), "Pre-storm")
	hud.set_charges(rescue_units, pump_charges, waste_charges, tanker_charges)
	hud.set_speed_label(_sim_speed)
	_update_hud()


func _process(delta: float) -> void:
	_update_camera_pan(delta)
	if _paused:
		return
	var sim_dt := delta * _sim_speed
	_update_storm()
	_update_mood(sim_dt)
	if mission_running:
		time_left -= sim_dt
		_mission_time += sim_dt
		if pump_charges < MAX_PUMP_CHARGES:
			_pump_recharge_timer += sim_dt
			if _pump_recharge_timer >= PUMP_RECHARGE_SEC:
				_pump_recharge_timer = 0.0
				pump_charges += 1
		if waste_charges < MAX_WASTE_CHARGES:
			_waste_recharge_timer += sim_dt
			if _waste_recharge_timer >= WASTE_RECHARGE_SEC:
				_waste_recharge_timer = 0.0
				waste_charges += 1
		if tanker_charges < MAX_TANKER_CHARGES:
			_tanker_recharge_timer += sim_dt
			if _tanker_recharge_timer >= TANKER_RECHARGE_SEC:
				_tanker_recharge_timer = 0.0
				tanker_charges += 1
		if time_left <= 0.0:
			_end_mission()
	citizens.set_flood_level(flood_simulator.water_level)
	traffic.set_flood_level(flood_simulator.water_level)
	_update_zones(sim_dt)
	_update_incidents(sim_dt)
	_poll_ai(delta)
	_update_alerts(sim_dt)
	_sync_audio()
	_update_hud()


# --- camera, light, environment -------------------------------------------

func _setup_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		var new_camera := Camera3D.new()
		new_camera.name = "Camera"
		add_child(new_camera)
		cam = new_camera
	_cam_pan = Vector2.ZERO
	_cam_zoom = CAM_DEFAULT_SIZE
	_apply_camera_transform()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.5
	cam.far = 700.0
	cam.current = true


func _apply_camera_transform() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var offset := Vector3(_cam_pan.x, 0.0, _cam_pan.y)
	cam.position = CAM_DEFAULT_POS + offset
	cam.look_at(CAM_DEFAULT_LOOK + offset, Vector3.UP)
	cam.size = _cam_zoom


func _update_camera_pan(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
		dir.y += 1.0
	if Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_UP):
		dir.x -= 1.0
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_DOWN):
		dir.x += 1.0
		dir.y += 1.0
	if dir.length_squared() > 0.0:
		_cam_pan += dir.normalized() * 34.0 * delta
		_cam_pan.x = clampf(_cam_pan.x, -26.0, 26.0)
		_cam_pan.y = clampf(_cam_pan.y, -26.0, 26.0)
		_apply_camera_transform()


func _setup_light_and_environment() -> void:
	_light = get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if _light != null:
		_light.rotation_degrees = Vector3(-43, -34, 0)
		_light.light_color = CALM_LIGHT
		_light.light_energy = 0.98
		_light.shadow_enabled = true
		_light.shadow_opacity = 0.58
		_light.shadow_bias = 0.035
		_light.shadow_blur = 1.5
		_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_light.directional_shadow_max_distance = 280.0
	_rim_light = get_node_or_null("RimLight") as DirectionalLight3D
	if _rim_light != null:
		_rim_light.rotation_degrees = Vector3(-16, 148, 0)
		_rim_light.light_color = Color(0.48, 0.66, 0.88)
		_rim_light.light_energy = 0.10
		_rim_light.shadow_enabled = false

	var world_environment := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_environment == null:
		return
	if world_environment.environment == null:
		world_environment.environment = Environment.new()
	_environment = world_environment.environment

	_sky_material = ProceduralSkyMaterial.new()
	_sky_material.sky_top_color = CALM_SKY_TOP
	_sky_material.sky_horizon_color = CALM_SKY_HORIZON
	_sky_material.sky_curve = 0.16
	_sky_material.ground_horizon_color = Color("#aebfd0")
	_sky_material.ground_bottom_color = Color("#1a2633")
	_sky_material.sun_angle_max = 18.0
	var sky := Sky.new()
	sky.sky_material = _sky_material

	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = CALM_AMBIENT
	_environment.ambient_light_energy = 0.34
	_environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	_environment.tonemap_exposure = 0.94
	_environment.fog_enabled = false
	_environment.fog_light_color = STORM_FOG
	_environment.fog_light_energy = 0.45
	_environment.fog_density = 0.0
	_environment.fog_aerial_perspective = 0.05
	_environment.glow_enabled = true
	_environment.glow_intensity = 0.08
	_environment.glow_bloom = 0.01
	_environment.glow_hdr_threshold = 1.3
	_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_environment.adjustment_enabled = true
	_environment.adjustment_brightness = 1.0
	_environment.adjustment_contrast = 1.12
	_environment.adjustment_saturation = 0.98


## Natural daylight fades into a deep monsoon slate storm, with wet-road sheen, thunder & lightning.
func _update_mood(delta: float) -> void:
	var target := 1.0 if flood_simulator.rain_intensity > 0.0 else 0.0
	_storm = move_toward(_storm, target, delta * 0.55)
	if nagar01 != null and nagar01.has_method("set_storm_wetness"):
		nagar01.set_storm_wetness(_storm)
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 5.5, 0.0)
	elif _storm > 0.55 and flood_simulator.rain_intensity >= 0.65:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_flash = 1.0
			_flash_timer = _rng.randf_range(4.0, 9.0)
			audio.play_thunder()

	if _light != null:
		_light.light_color = CALM_LIGHT.lerp(STORM_LIGHT, _storm).lerp(Color(0.86, 0.92, 1.0),
				_flash * 0.65)
		_light.light_energy = lerpf(0.98, 0.58, _storm) + _flash * 1.2
	if _rim_light != null:
		_rim_light.light_energy = lerpf(0.10, 0.42, _storm)
	if _environment == null:
		return
	_environment.ambient_light_color = CALM_AMBIENT.lerp(STORM_AMBIENT, _storm)
	_environment.ambient_light_energy = lerpf(0.34, 0.52, _storm) + _flash * 0.22
	_environment.fog_enabled = _storm > 0.02
	_environment.fog_light_color = STORM_FOG
	_environment.fog_density = lerpf(0.0, 0.0032, _storm)
	_environment.fog_aerial_perspective = lerpf(0.0, 0.05, _storm)
	if _sky_material != null:
		_sky_material.sky_top_color = CALM_SKY_TOP.lerp(STORM_SKY_TOP, _storm).lerp(
				Color("#cad8f0"), _flash * 0.65)
		_sky_material.sky_horizon_color = CALM_SKY_HORIZON.lerp(STORM_SKY_HORIZON, _storm).lerp(
				Color("#dce6f5"), _flash * 0.65)
		_sky_material.ground_horizon_color = _sky_material.sky_horizon_color


# --- mission flow ---------------------------------------------------------

func _start_mission() -> void:
	mission_running = true
	if time_left <= 0.0:
		time_left = MISSION_DURATION
	_alert_text = "Storm started · protect Nagar-01"
	_alert_timer = 3.0


func _update_storm() -> void:
	var raining := flood_simulator.rain_intensity > 0.0
	if raining and not mission_running and not mission_over:
		_start_mission()


func _end_mission() -> void:
	mission_running = false
	mission_over = true
	time_left = 0.0
	_pending_warnings.clear()
	flood_simulator.storm_active = false
	flood_simulator.rain_intensity = 0.0

	var total_response := 0.0
	for value in response_times:
		total_response += value
	if response_times.size() > 0:
		total_response /= float(response_times.size())

	var exposed := 0
	for zone in zone_manager.zones:
		if flood_simulator.water_level + zone.drain_blockage * 0.30 - zone.local_drain_boost * 0.65 > zone.flood_threshold:
			exposed += 1
	var infra_saved := int(round((1.0 - float(exposed) / float(zone_manager.zones.size())) * 100.0))
	var evac_stats := citizens.get_evac_stats()
	var avgs := zone_manager.city_averages()
	var avg_drain := int(round(float(avgs["avg_drainage"])))
	var avg_traffic := int(round(float(avgs["traffic_accessibility"])))
	var avg_waste := int(round(float(avgs["avg_waste"])))
	var avg_supply := int(round(float(avgs["avg_supply"])))
	var waste_pct := int(round(clampf(_waste_cleared_total / 200.0 * 100.0, 0.0, 100.0)))
	if _waste_crews_dispatched == 0 and avg_waste < 50:
		waste_pct = 100 - avg_waste

	var mode := "Off · Rule fallback"
	if ai_enabled and ai_online:
		mode = "On · OpenVINO CPU"
	elif ai_enabled:
		mode = "Offline · Rule fallback"

	var avg_latency := (_ai_latency_sum / float(_ai_latency_count)) if _ai_latency_count > 0 else ai_latency_ms

	var score := (
		citizens_rescued * 3
		+ int(evac_stats["sheltered"])
		+ int(round(float(infra_saved) * 0.6))
		+ int(round(float(avg_supply) * 0.25))
		+ rescue_units * 4
		+ _pumps_deployed * 4
		+ _waste_crews_dispatched * 4
		+ _tankers_dispatched * 4
		- _ignored_incidents * 8
		- int(total_response)
	)
	if ai_enabled and ai_online:
		score += 12
	var grade := "C"
	if score >= 95:
		grade = "S"
	elif score >= 75:
		grade = "A"
	elif score >= 52:
		grade = "B"

	var verdict := "AI Off: Reactive mode delayed warnings and increased flood/supply damage."
	if ai_enabled and ai_online:
		verdict = "AI On: OpenVINO forecasts enabled earlier closures, drainage, and dispatch."
	elif ai_enabled:
		verdict = "Offline Fallback: Rule-based engine kept municipal ops running without live AI."

	var pump_word := "pump" if _pumps_deployed == 1 else "pumps"
	var crew_word := "crew" if _waste_crews_dispatched == 1 else "crews"
	var tanker_word := "tanker" if _tankers_dispatched == 1 else "tankers"
	var lines := PackedStringArray([
		"Flood Mitigation: %d%%  ·  Traffic Accessibility: %d%%" % [infra_saved, avg_traffic],
		"Drainage Capacity: %d%%  (%d %s deployed)" % [avg_drain, _pumps_deployed, pump_word],
		"Waste Management: %d%% cleared  (load %d%%, %d %s)" % [waste_pct, avg_waste, _waste_crews_dispatched, crew_word],
		"Clean Water Supply: %d%% avg  (%d %s dispatched)" % [avg_supply, _tankers_dispatched, tanker_word],
		"Citizens Rescued: %d  ·  Sheltered: %d/%d  ·  Casualties: %d" % [citizens_rescued, int(evac_stats["sheltered"]), int(evac_stats["total"]), _casualties],
		"Avg Response: %.1f s  ·  Ignored: %d  ·  Units Left: %d" % [total_response, _ignored_incidents, rescue_units],
		"AI Mode: %s  ·  Avg Latency: %.2f ms" % [mode, avg_latency],
		"",
		verdict,
		"",
		"Press R to restart mission",
	])
	hud.show_debrief(grade, "\n".join(lines))
	audio.play_fanfare()


func _restart_mission() -> void:
	mission_running = false
	mission_over = false
	_paused = false
	_sim_speed = 1.0
	_help_open = false
	time_left = MISSION_DURATION
	_mission_time = 0.0
	rescue_units = MAX_RESCUE_UNITS
	pump_charges = MAX_PUMP_CHARGES
	_pump_recharge_timer = 0.0
	_pumps_deployed = 0
	waste_charges = MAX_WASTE_CHARGES
	_waste_recharge_timer = 0.0
	_waste_crews_dispatched = 0
	_waste_cleared_total = 0.0
	tanker_charges = MAX_TANKER_CHARGES
	_tanker_recharge_timer = 0.0
	_tankers_dispatched = 0
	_water_restored_total = 0.0
	_evac_ordered = false
	citizens_rescued = 0
	_handled_incidents = 0
	_ignored_incidents = 0
	_casualties = 0
	response_times.clear()
	incidents.clear()
	_pending_warnings.clear()
	_spawn_timer = SPAWN_MIN
	_rain_audio_on = false
	_flood_audio_on = false
	audio.play_rain(false)
	audio.play_flood(false)
	_poll_timer = 0.0
	_ai_latency_sum = 0.0
	_ai_latency_count = 0
	_alert_text = ""
	_alert_timer = 0.0
	get_tree().paused = false
	flood_simulator.sim_speed = 1.0
	flood_simulator.reset()
	zone_manager.reset_state()
	zone_manager.set_ai_enabled(ai_enabled)
	citizens.reset_citizens()
	citizens.set_sim_speed(1.0)
	traffic.set_sim_speed(1.0)
	emergency_vehicles.set_sim_speed(1.0)
	hud.hide_end_screen()
	hud.set_help_visible(false)
	hud.set_speed_label(1.0)
	hud.set_charges(rescue_units, pump_charges, waste_charges, tanker_charges)
	_update_hud()


# --- zones and incidents --------------------------------------------------

func _update_zones(delta: float) -> void:
	if mission_running:
		zone_manager.advance_urban_systems(delta, flood_simulator.rain_intensity)
	zone_manager.update_water_level(flood_simulator.water_level)
	zone_manager.refresh_visuals()
	if not mission_running:
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = _rng.randf_range(SPAWN_MIN, SPAWN_MAX)
		_request_incident()
	if not ai_enabled:
		_check_reactive_incidents()


func _request_incident() -> void:
	if incidents.size() >= MAX_INCIDENTS:
		return
	var best = null
	for zone in zone_manager.zones:
		if zone.incident_active or zone.rescued or zone.closed_road:
			continue
		if best == null or zone.risk > best.risk:
			best = zone
	if best == null:
		return
	if ai_enabled:
		if best.risk < 0.35:
			return
		_alert_text = "AI Forecast · %s %s Risk (%d%%) — prepare response" % [
			best.zone_id, ZoneManager.risk_class(best.risk), int(round(best.risk * 100.0))]
		_alert_timer = WARNING_LEAD_TIME
		_pending_warnings.append({"zone_id": best.zone_id, "delay": WARNING_LEAD_TIME})
	else:
		if flood_simulator.water_level <= best.flood_threshold:
			return
		_trigger_incident(best)


func _check_reactive_incidents() -> void:
	for zone in zone_manager.zones:
		if zone.incident_active or zone.rescued or zone.closed_road:
			continue
		if flood_simulator.water_level > zone.flood_threshold + 0.2:
			_trigger_incident(zone)
			return


func _trigger_incident(zone) -> void:
	if zone.incident_active or incidents.size() >= MAX_INCIDENTS:
		return
	zone.incident_active = true
	zone.rescued = false
	var itype: Dictionary = INCIDENT_TYPES[_rng.randi_range(0, INCIDENT_TYPES.size() - 1)]
	var iname := String(itype["name"])
	if iname.find("Waste") >= 0:
		zone.waste_level = maxf(zone.waste_level, 82.0)
		zone.drain_blockage = maxf(zone.drain_blockage, 0.65)
		zone_manager.refresh_visuals()
	elif iname.find("Water Scarcity") >= 0:
		zone.water_supply = minf(zone.water_supply, 42.0)
	elif iname.find("Power Outage") >= 0:
		zone.water_supply = maxf(zone.water_supply - 18.0, 20.0)
	elif iname.find("Drain") >= 0:
		zone.drain_blockage = maxf(zone.drain_blockage, 0.55)
	var priority := "Critical" if zone.risk >= 0.85 else ("High" if zone.risk >= 0.55 else "Moderate")
	if priority == "Critical" or priority == "High":
		audio.play_alarm()
	incidents.append({
		"zone_id": zone.zone_id,
		"type": iname,
		"unit": String(itype["unit"]),
		"priority": priority,
		"time_spawned": _mission_time,
		"countdown": float(itype["ttl"]),
		"status": "active",
	})
	_alert_text = "%s · %s in %s" % [priority, iname, zone.zone_id]
	_alert_timer = 4.0


func _update_incidents(delta: float) -> void:
	if incidents.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for inc in incidents:
		inc["countdown"] = float(inc.get("countdown", 30.0)) - delta
		if float(inc["countdown"]) <= 0.0:
			_ignored_incidents += 1
			_casualties += 1
			var zid := String(inc["zone_id"])
			var zone = zone_manager.get_zone(zid)
			if zone != null:
				zone.incident_active = false
			_alert_text = "Incident expired in %s · infrastructure damaged" % zid
			_alert_timer = 3.5
			audio.play_alarm()
		else:
			remaining.append(inc)
	incidents = remaining


func _update_alerts(delta: float) -> void:
	if _alert_timer > 0.0:
		_alert_timer -= delta
		if _alert_timer <= 0.0:
			_alert_text = ""
	var still_pending: Array[Dictionary] = []
	for pending in _pending_warnings:
		pending["delay"] = float(pending["delay"]) - delta
		if float(pending["delay"]) <= 0.0:
			var zone = zone_manager.get_zone(String(pending["zone_id"]))
			if zone != null:
				_trigger_incident(zone)
		else:
			still_pending.append(pending)
	_pending_warnings = still_pending


# --- AI backend -----------------------------------------------------------

func _resolve_backend_url() -> void:
	# Priority: env var > res://backend_config.cfg > platform default.
	# - Desktop/local dev: defaults to localhost (keeps existing workflow).
	# - Web export: defaults to deployed Render backend.
	# This means localhost is not broken, and the web build works without edits.
	var env_url := OS.get_environment("RAKSHAK_BACKEND_URL").strip_edges()
	if env_url != "":
		backend_url = env_url
		print("[RAKSHAK] Backend URL (env): %s" % backend_url)
		return
	var cfg := ConfigFile.new()
	if cfg.load("res://backend_config.cfg") == OK:
		var cfg_url := str(cfg.get_value("backend", "url", "")).strip_edges()
		if cfg_url != "" and not _is_localhost_url(cfg_url):
			backend_url = cfg_url
			print("[RAKSHAK] Backend URL (config): %s" % backend_url)
			return
		# If config is localhost but we're running as a web build, prefer the
		# deployed backend so the exported site works out of the box.
		if cfg_url != "" and _is_localhost_url(cfg_url) and not OS.has_feature("web"):
			backend_url = cfg_url
			print("[RAKSHAK] Backend URL (config/local): %s" % backend_url)
			return

	if OS.has_feature("web"):
		backend_url = WEB_BACKEND_URL
		print("[RAKSHAK] Backend URL (web default): %s" % backend_url)
	else:
		backend_url = DEFAULT_BACKEND_URL
		print("[RAKSHAK] Backend URL (default): %s" % backend_url)


func _is_localhost_url(url: String) -> bool:
	var u := url.to_lower()
	return u.contains("127.0.0.1") or u.contains("localhost")


func _poll_ai(delta: float) -> void:
	if not ai_enabled:
		ai_online = false
		_ai_uses_fallback = true
		return
	if _http_busy:
		return
	_poll_timer -= delta
	if _poll_timer > 0.0:
		return
	_poll_timer = AI_POLL_INTERVAL

	var zone_payload: Array = []
	for zone in zone_manager.zones:
		var entry: Dictionary = zone_manager.features(zone,
				flood_simulator.rainfall_intensity, flood_simulator.rainfall_duration)
		entry["zone_id"] = zone.zone_id
		zone_payload.append(entry)

	var body := JSON.stringify({"zones": zone_payload})
	_http_busy = true
	var err := _http.request(backend_url + "/predict-batch",
			["Content-Type: application/json", "Connection: close"], HTTPClient.METHOD_POST, body)
	if err != OK:
		_http_busy = false
		_mark_ai_poll_failed()


func _mark_ai_poll_failed() -> void:
	_ai_ever_polled = true
	_ai_fail_streak += 1
	if _ai_fail_streak >= 2 or not ai_online:
		ai_online = false
		_apply_rule_fallback()


func _on_ai_response(result: int, response_code: int,
		_headers: PackedStringArray, body: PackedByteArray) -> void:
	_http_busy = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_mark_ai_poll_failed()
		return

	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(data) != TYPE_DICTIONARY:
		_mark_ai_poll_failed()
		return
	if bool(data.get("fallback", false)):
		_ai_ever_polled = true
		ai_online = false
		_apply_rule_fallback()
		return

	_ai_ever_polled = true
	_ai_fail_streak = 0
	ai_online = true
	_ai_uses_fallback = false
	ai_latency_ms = float(data.get("inference_ms", 0.0))
	_ai_latency_sum += ai_latency_ms
	_ai_latency_count += 1
	var results: Array = data.get("results", [])
	for entry in results:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var zone = zone_manager.get_zone(String(entry.get("zone_id", "")))
		if zone != null:
			zone.risk = clampf(float(entry.get("risk", 0.0)), 0.0, 1.0)


func _apply_rule_fallback() -> void:
	_ai_uses_fallback = true
	for zone in zone_manager.zones:
		var entry: Dictionary = zone_manager.features(zone,
				flood_simulator.rainfall_intensity, flood_simulator.rainfall_duration)
		zone.risk = rule_risk(entry)


static func rule_risk(entry: Dictionary) -> float:
	var weighted := (
		1.6 * float(entry["rainfall_intensity"])
		+ 1.2 * float(entry["rainfall_duration"])
		+ 1.4 * float(entry["water_depth"])
		+ 1.3 * float(entry["imperviousness"])
		- 1.2 * float(entry["terrain_elevation"])
		- 1.1 * float(entry["drainage_capacity"])
		- 0.8 * float(entry["distance_to_drain"]))
	return clampf(0.5 + 0.3 * weighted, 0.0, 1.0)


# --- player actions -------------------------------------------------------

func _toggle_ai() -> void:
	ai_enabled = not ai_enabled
	ai_online = false
	_poll_timer = 0.0
	_prev_risks.clear()
	if not ai_enabled:
		for zone in zone_manager.zones:
			zone.risk = 0.0
	zone_manager.set_ai_enabled(ai_enabled)
	_alert_text = "AI On · OpenVINO forecasting enabled" if ai_enabled else "AI Off · Reactive rule fallback"
	_alert_timer = 3.0
	audio.play_ui_tick()


func _toggle_road() -> void:
	audio.play_barrier()
	var zone = _selected_zone()
	if zone == null:
		_alert_text = "Select a zone first (keys 1-9 or click marker)"
		_alert_timer = 3.0
		return
	zone.closed_road = not zone.closed_road
	_alert_text = "%s road %s" % [zone.zone_id, "closed" if zone.closed_road else "reopened"]
	_alert_timer = 3.0


func _dispatch_rescue() -> void:
	var zone = _selected_zone()
	if zone == null:
		_alert_text = "Select a zone first (keys 1-9 or click marker)"
		_alert_timer = 3.0
		return
	if not zone.incident_active:
		_alert_text = "No active incident in %s" % zone.zone_id
		_alert_timer = 3.0
		return
	if rescue_units <= 0:
		_alert_text = "No rescue units remaining"
		_alert_timer = 3.0
		return

	rescue_units -= 1
	var unit_model := "cidade/veiculos/ambulancia"
	var incident: Variant = _pop_incident(zone.zone_id)
	if incident != null:
		var response: float = maxf(_mission_time - float(incident.get("time_spawned", _mission_time)), 0.0)
		response_times.append(response)
		var itype := String(incident.get("type", ""))
		if itype.find("Waste") >= 0:
			_waste_cleared_total += zone_manager.clear_waste(zone)
		elif itype.find("Water Scarcity") >= 0:
			_water_restored_total += zone_manager.restore_water_supply(zone)
		unit_model = "cidade/veiculos/" + String(incident.get("unit", "ambulancia"))
	citizens_rescued += _rng.randi_range(1, 2)
	_handled_incidents += 1
	zone.incident_active = false
	zone.rescued = true
	_alert_text = "Rescue unit dispatched to %s" % zone.zone_id
	_alert_timer = 3.0
	hud.set_charges(rescue_units, pump_charges, waste_charges, tanker_charges)
	audio.play_siren()
	_animate_rescue(zone, unit_model, "RESCUED", Color("#3b9a68"))


func _deploy_pump() -> void:
	var zone = _selected_zone()
	if zone == null:
		_alert_text = "Select a zone first (keys 1-9 or click marker)"
		_alert_timer = 3.0
		return
	if pump_charges <= 0:
		_alert_text = "Pumps recharging (~%ds)" % int(ceil(PUMP_RECHARGE_SEC - _pump_recharge_timer))
		_alert_timer = 3.0
		return
	pump_charges -= 1
	_pumps_deployed += 1
	zone_manager.deploy_pump(zone)
	flood_simulator.drain_water(0.08)
	var inc: Variant = _pop_incident_matching(zone.zone_id, "Drain")
	if inc != null:
		response_times.append(maxf(_mission_time - float(inc.get("time_spawned", _mission_time)), 0.0))
		zone.incident_active = _has_incident_in_zone(zone.zone_id)
		zone.rescued = true
		_handled_incidents += 1
	hud.set_charges(rescue_units, pump_charges, waste_charges, tanker_charges)
	audio.play_pump()
	_spawn_burst(zone.world_position, "DRAINED", Color("#3b82a6"))
	_alert_text = "Pump deployed at %s · drainage boosted" % zone.zone_id
	_alert_timer = 3.0


func _dispatch_waste() -> void:
	var zone = _selected_zone()
	if zone == null:
		_alert_text = "Select a zone first (keys 1-9 or click marker)"
		_alert_timer = 3.0
		return
	if waste_charges <= 0:
		_alert_text = "Waste crews recharging (~%ds)" % int(ceil(WASTE_RECHARGE_SEC - _waste_recharge_timer))
		_alert_timer = 3.0
		return
	waste_charges -= 1
	_waste_crews_dispatched += 1
	var cleared := zone_manager.clear_waste(zone)
	_waste_cleared_total += cleared
	var inc: Variant = _pop_incident_matching(zone.zone_id, "Waste")
	if inc != null:
		response_times.append(maxf(_mission_time - float(inc.get("time_spawned", _mission_time)), 0.0))
		zone.incident_active = _has_incident_in_zone(zone.zone_id)
		zone.rescued = true
		_handled_incidents += 1
	hud.set_charges(rescue_units, pump_charges, waste_charges, tanker_charges)
	audio.play_pump()
	_alert_text = "Waste crew dispatched to %s · cleared %d%%" % [zone.zone_id, int(round(cleared))]
	_alert_timer = 3.0
	_animate_rescue(zone, "cidade/veiculos/caminhao_lixo", "CLEARED", Color("#8f7a4b"))


func _dispatch_water() -> void:
	var zone = _selected_zone()
	if zone == null:
		_alert_text = "Select a zone first (keys 1-9 or click marker)"
		_alert_timer = 3.0
		return
	if tanker_charges <= 0:
		_alert_text = "Water tankers recharging (~%ds)" % int(ceil(TANKER_RECHARGE_SEC - _tanker_recharge_timer))
		_alert_timer = 3.0
		return
	tanker_charges -= 1
	_tankers_dispatched += 1
	var restored := zone_manager.restore_water_supply(zone)
	_water_restored_total += restored
	var inc: Variant = _pop_incident_matching(zone.zone_id, "Water Scarcity")
	if inc != null:
		response_times.append(maxf(_mission_time - float(inc.get("time_spawned", _mission_time)), 0.0))
		zone.incident_active = _has_incident_in_zone(zone.zone_id)
		zone.rescued = true
		_handled_incidents += 1
	hud.set_charges(rescue_units, pump_charges, waste_charges, tanker_charges)
	audio.play_pump()
	_alert_text = "Water tanker dispatched to %s · supply restored" % zone.zone_id
	_alert_timer = 3.0
	_animate_rescue(zone, "cidade/veiculos/caminhao_pipa", "SUPPLY 100%", Color("#3b82a6"))


func _pop_incident_matching(zone_id: String, keyword: String) -> Variant:
	for index in range(incidents.size()):
		var inc := incidents[index]
		if String(inc["zone_id"]) == zone_id and String(inc.get("type", "")).find(keyword) >= 0:
			return incidents.pop_at(index)
	return null


func _has_incident_in_zone(zone_id: String) -> bool:
	for inc in incidents:
		if String(inc["zone_id"]) == zone_id:
			return true
	return false


func _toggle_evac() -> void:
	_evac_ordered = not _evac_ordered
	citizens.set_evac_ordered(_evac_ordered)
	var zone = _selected_zone()
	if zone != null and _evac_ordered:
		zone.evacuated = true
	audio.play_ui_tick()
	_alert_text = "Shelter evacuation ordered · citizens moving on sidewalks" if _evac_ordered else "Evacuation order cleared"
	_alert_timer = 3.0


func _toggle_speed() -> void:
	_sim_speed = 2.0 if _sim_speed < 1.5 else 1.0
	flood_simulator.sim_speed = _sim_speed
	citizens.set_sim_speed(_sim_speed)
	traffic.set_sim_speed(_sim_speed)
	emergency_vehicles.set_sim_speed(_sim_speed)
	hud.set_speed_label(_sim_speed)
	audio.play_ui_tick()
	_alert_text = "Simulation speed · %dx" % int(round(_sim_speed))
	_alert_timer = 1.8


func _toggle_help() -> void:
	_help_open = not _help_open
	hud.set_help_visible(_help_open)
	audio.play_ui_tick()


func _apply_advisor_action() -> void:
	var adv := _compute_advisor()
	var action := String(adv.get("action", "none"))
	var zid := String(adv.get("zone_id", ""))
	if action == "none" or zid == "":
		return
	zone_manager.select_zone(zid)
	match action:
		"rescue":
			_dispatch_rescue()
		"pump":
			_deploy_pump()
		"waste":
			_dispatch_waste()
		"water":
			_dispatch_water()
		"road":
			_toggle_road()
		"evac":
			if not _evac_ordered:
				_toggle_evac()
	_update_hud()


func _spawn_burst(target: Vector3, label_text: String, col: Color) -> void:
	var burst := Label3D.new()
	burst.text = label_text
	burst.font_size = 72
	burst.pixel_size = 0.02
	burst.outline_size = 24
	burst.outline_modulate = Color(0.02, 0.06, 0.08, 0.95)
	burst.modulate = col
	burst.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	burst.no_depth_test = true
	burst.render_priority = 6
	burst.position = target + Vector3(0.0, 2.4, 0.0)
	add_child(burst)
	var burst_tween := create_tween()
	burst_tween.tween_property(burst, "position:y", target.y + 4.2, 1.0)
	burst_tween.parallel().tween_property(burst, "modulate:a", 0.0, 1.0)
	burst_tween.finished.connect(burst.queue_free)


func _animate_rescue(zone, unit_model: String = "cidade/veiculos/ambulancia",
		burst_text: String = "RESCUED", burst_color: Color = Color("#3b9a68")) -> void:
	var packed := ModelLibrary.scene(unit_model)
	if packed == null:
		packed = ModelLibrary.scene("cidade/veiculos/ambulancia")
	if packed == null:
		return
	var vehicle := packed.instantiate() as Node3D
	if vehicle == null:
		return
	vehicle.name = "DispatchVehicle"
	vehicle.scale = Vector3.ONE * 3.2
	vehicle.rotation.y = 0.0

	var light := OmniLight3D.new()
	light.light_color = Color("#d64545") if unit_model.find("lixo") < 0 and unit_model.find("pipa") < 0 else Color("#d49a2a")
	light.light_energy = 1.2
	light.omni_range = 10.0
	light.position = Vector3(0.0, 2.0, -0.55)
	vehicle.add_child(light)

	var blocked := {}
	for z in zone_manager.zones:
		if z.closed_road:
			blocked[z.zone_id] = true

	var goal_id := RoadNetwork.zone_node_id(zone.zone_id)
	var hospital_id := RoadNetwork.zone_node_id("Z04")
	var fire_id := RoadNetwork.zone_node_id("Z06")
	var depot_id := RoadNetwork.zone_node_id("Z09")
	var start_a := depot_id if (unit_model.find("lixo") >= 0 or unit_model.find("pipa") >= 0) else hospital_id
	var start_b := fire_id
	var path_a := RoadNetwork.find_path(start_a, goal_id, blocked, true)
	var path_b := RoadNetwork.find_path(start_b, goal_id, blocked, true)
	var path_nodes: Array[String] = path_a
	if path_nodes.is_empty() or (not path_b.is_empty() and path_b.size() < path_nodes.size()):
		path_nodes = path_b
	if path_nodes.is_empty():
		path_nodes = RoadNetwork.find_path(start_a, goal_id, {}, true)
	if path_nodes.size() < 2:
		var goal_pos := RoadNetwork.node_pos(goal_id)
		path_nodes = [RoadNetwork.nearest_node(goal_pos + Vector3(0.0, 0.0, -25.6)), goal_id]

	var road_path := Path3D.new()
	road_path.name = "RescuePath_" + zone.zone_id
	road_path.curve = RoadNetwork.build_curve_from_nodes(path_nodes)
	add_child(road_path)

	var follower := PathFollow3D.new()
	follower.name = "RescueFollow"
	follower.loop = false
	follower.rotation_mode = PathFollow3D.ROTATION_Y
	road_path.add_child(follower)
	follower.add_child(vehicle)

	var travel_time := clampf(road_path.curve.get_baked_length() / 22.0, 1.6, 4.0)
	var tween := create_tween()
	tween.tween_property(follower, "progress_ratio", 1.0, travel_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var flash := vehicle.create_tween()
	flash.set_loops(int(ceil(travel_time / 0.24)) + 4)
	flash.tween_property(light, "light_energy", 0.2, 0.12)
	flash.tween_property(light, "light_energy", 1.4, 0.12)

	var target: Vector3 = RoadNetwork.node_pos(goal_id)
	tween.finished.connect(func():
		_spawn_burst(target, burst_text, burst_color)
		audio.play_chime()
		var cleanup := create_tween()
		cleanup.tween_interval(0.8)
		cleanup.tween_callback(road_path.queue_free)
	)


func _pop_incident(zone_id: String) -> Variant:
	for index in range(incidents.size()):
		if String(incidents[index]["zone_id"]) == zone_id:
			return incidents.pop_at(index)
	return null


func _selected_zone() -> Variant:
	return zone_manager.get_zone(zone_manager.selected_zone_id)


func _select_zone_index(index: int) -> void:
	if index < 0 or index >= zone_manager.zones.size():
		return
	var zone: Variant = zone_manager.zones[index]
	zone_manager.select_zone(String(zone.zone_id))
	audio.play_ui_tick()


func _zone_at(screen_position: Vector2) -> Variant:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return null
	var origin := cam.project_ray_origin(screen_position)
	var direction := cam.project_ray_normal(screen_position)
	if absf(direction.y) < 0.0001:
		return null
	var distance := -origin.y / direction.y
	var hit := origin + direction * distance
	return zone_manager.find_zone_near(hit, 5.0)


func _pick_zone_at(screen_position: Vector2) -> void:
	var zone = _zone_at(screen_position)
	if zone != null:
		zone_manager.select_zone(String(zone.zone_id))
		audio.play_ui_tick()


func _hover_zone_at(screen_position: Vector2) -> void:
	var zone = _zone_at(screen_position)
	zone_manager.set_hovered("" if zone == null else String(zone.zone_id))


# --- input ----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		match key.keycode:
			KEY_T:
				_toggle_ai()
			KEY_C:
				_toggle_road()
			KEY_E:
				_dispatch_rescue()
			KEY_Q:
				_deploy_pump()
			KEY_F:
				_toggle_evac()
			KEY_X:
				_dispatch_waste()
			KEY_W:
				_dispatch_water()
			KEY_G:
				_apply_advisor_action()
			KEY_H:
				_toggle_help()
			KEY_TAB:
				_toggle_speed()
			KEY_HOME:
				_cam_pan = Vector2.ZERO
				_cam_zoom = CAM_DEFAULT_SIZE
				_apply_camera_transform()
			KEY_P:
				_toggle_pause()
			KEY_R:
				_restart_mission()
			KEY_F11:
				_toggle_fullscreen()
			KEY_M:
				_toggle_mute()
			_:
				for index in range(1, 10):
					if key.keycode == KEY_0 + index:
						_select_zone_index(index - 1)
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			_pick_zone_at(mouse.position)
		elif mouse.pressed and mouse.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_zoom = clampf(_cam_zoom - 5.0, 64.0, 140.0)
			_apply_camera_transform()
		elif mouse.pressed and mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_zoom = clampf(_cam_zoom + 5.0, 64.0, 140.0)
			_apply_camera_transform()
	elif event is InputEventMouseMotion:
		_hover_zone_at((event as InputEventMouseMotion).position)


func _on_zone_badge_clicked(zone_id: String) -> void:
	zone_manager.select_zone(zone_id)
	audio.play_ui_tick()
	_update_hud()


func _toggle_pause() -> void:
	_paused = not _paused
	get_tree().paused = _paused
	_alert_text = "Paused (press P to resume)" if _paused else "Resumed"
	_alert_timer = 2.0
	audio.play_ui_tick()


func _toggle_storm() -> void:
	flood_simulator.toggle_storm()
	audio.play_ui_tick()


func _sync_audio() -> void:
	var raining := flood_simulator.rain_intensity > 0.0
	if raining != _rain_audio_on:
		_rain_audio_on = raining
		audio.play_rain(raining)
	var flooding := flood_simulator.water_level > 0.15
	if flooding != _flood_audio_on:
		_flood_audio_on = flooding
		audio.play_flood(flooding)


func _toggle_fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	audio.play_ui_tick()


func _toggle_mute() -> void:
	audio.set_muted(not audio.muted)
	_alert_text = "Audio muted [M]" if audio.muted else "Audio enabled [M]"
	_alert_timer = 1.8
	audio.play_ui_tick()


# --- HUD ------------------------------------------------------------------

func _update_hud() -> void:
	var remaining := int(ceil(maxf(time_left, 0.0)))
	var minutes := int(remaining / 60.0)
	var seconds := remaining % 60
	var avgs := zone_manager.city_averages()
	hud.set_mission_time(minutes, seconds)
	hud.set_mission_progress(time_left / MISSION_DURATION)
	hud.set_weather(_weather_text(), _weather_color(), flood_simulator.storm_forecast_text())
	hud.set_water(flood_simulator.water_level)
	hud.set_city_supply(float(avgs["avg_supply"]))
	hud.set_city_systems_summary(
		float(avgs["avg_drainage"]),
		float(avgs["traffic_accessibility"]),
		float(avgs["avg_waste"]),
		float(avgs["avg_supply"])
	)
	hud.set_alert_level(_alert_level())
	var evac_stats := citizens.get_evac_stats()
	hud.set_shelter_stats(int(evac_stats["sheltered"]), int(evac_stats["total"]))
	hud.set_ai_status(_ai_status_text(), ai_enabled and ai_online)
	if _alert_text == "" and not ai_enabled and not mission_over:
		hud.set_alert("AI Off · Reactive rule fallback active")
	else:
		hud.set_alert(_alert_text)
	_update_zone_card()
	hud.update_zone_badges(zone_manager.zones, get_viewport().get_camera_3d(),
			ai_enabled, zone_manager.selected_zone_id, zone_manager.hovered_zone_id, zone_manager)
	hud.set_incidents(_incident_text())
	hud.set_forecast(_forecast_text())
	_advisor_state = _compute_advisor()
	hud.set_advisor(String(_advisor_state["text"]), String(_advisor_state["action"]) != "none")
	hud.set_charges(rescue_units, pump_charges, waste_charges, tanker_charges)
	var vignette := 0.0
	if _alert_level() == "CRITICAL":
		vignette = 0.20 + 0.06 * sin(_mission_time * 4.0)
	elif _alert_level() == "HIGH":
		vignette = 0.10
	if flood_simulator.water_level > 2.0:
		vignette = maxf(vignette, 0.16)
	hud.set_vignette(vignette)


func _weather_text() -> String:
	match flood_simulator.storm_phase_name():
		"PEAK SURGE":
			return "Peak Surge"
		"HEAVY MONSOON":
			return "Heavy Monsoon"
		"LIGHT RAIN":
			return "Light Rain"
		"SUBSIDING":
			return "Subsiding"
		_:
			return "Calm"


func _weather_color() -> Color:
	match flood_simulator.storm_phase_name():
		"PEAK SURGE":
			return Color("#d64545")
		"HEAVY MONSOON":
			return Color("#d96b27")
		"LIGHT RAIN":
			return Color("#3b82a6")
		"SUBSIDING":
			return Color("#3b9a68")
		_:
			return Color("#3b9a68")


func _update_zone_card() -> void:
	var zone = _selected_zone()
	if zone == null:
		hud.set_zone_empty()
		return
	hud.set_zone_selected_header(zone.zone_id, zone_manager.landmark_name(zone.zone_id))
	hud.set_zone_risk(zone.risk, ai_enabled, _ai_uses_fallback)
	if ai_enabled:
		hud.set_zone_risk_class(ZoneManager.risk_class(zone.risk))
	else:
		hud.set_zone_risk_class("n/a (AI off)")
	hud.set_zone_water_depth(zone.water_depth)
	hud.set_zone_drainage(zone.drainage_capacity)
	hud.set_zone_elevation(zone.terrain_elevation)
	hud.set_zone_waste(zone.waste_level)
	hud.set_zone_supply(zone.water_supply)
	hud.set_zone_road(zone.closed_road)
	hud.set_zone_incident(_incident_state(zone))
	hud.set_zone_flood_eta(_flood_eta(zone))
	hud.set_zone_action(_recommended_action(zone))


func _flood_eta(zone) -> String:
	if not ai_enabled:
		return "AI off"
	if flood_simulator.water_level >= zone.flood_threshold:
		return "Flooded"
	if flood_simulator.rain_intensity <= 0.0:
		return "Rising soon" if zone.risk >= 0.45 else "Pre-storm watch"
	var rate := flood_simulator.rain_intensity * 0.075
	if rate <= 0.0:
		return "-"
	var seconds: float = (float(zone.flood_threshold) - flood_simulator.water_level) / rate
	return "Flood ETA ~%ds" % int(ceil(maxf(seconds, 0.0)))


func _forecast_text() -> String:
	if not ai_enabled:
		return "[color=#9aa4b0]AI forecast inactive (Rule fallback)[/color]"
	var sorted: Array = zone_manager.zones.duplicate()
	sorted.sort_custom(func(a, b): return a.risk > b.risk)
	if flood_simulator.rain_intensity <= 0.0 and not sorted.is_empty() and sorted[0].risk < 0.25:
		_prev_risks.clear()
		for zone in zone_manager.zones:
			_prev_risks[zone.zone_id] = zone.risk
		return "All zones stable"
	var lines := PackedStringArray()
	var count := 0
	for zone in sorted:
		if count >= 3:
			break
		count += 1
		var prev: float = float(_prev_risks.get(zone.zone_id, zone.risk))
		var arrow := "→"
		if zone.risk - prev > 0.02:
			arrow = "▲"
		elif prev - zone.risk > 0.02:
			arrow = "▼"
		var risk_pct := int(round(zone.risk * 100.0))
		var eta := _flood_eta(zone)
		var color := "#3b9a68"
		if zone.risk >= 0.85:
			color = "#d64545"
		elif zone.risk >= 0.6:
			color = "#d96b27"
		elif zone.risk >= 0.3:
			color = "#d49a2a"
		lines.append("[color=%s]%s[/color]  %s %d%% %s · [color=#9aa4b0]%s[/color]" % [
				color, zone.zone_id, ZoneManager.risk_class(zone.risk),
				risk_pct, arrow, eta])
	_prev_risks.clear()
	for zone in zone_manager.zones:
		_prev_risks[zone.zone_id] = zone.risk
	if lines.is_empty():
		return "All zones stable"
	return "\n".join(lines)


func _ai_status_text() -> String:
	if not ai_enabled:
		return "Off · Rule fallback"
	if ai_online:
		return "OpenVINO CPU · %.2f ms" % ai_latency_ms
	if not _ai_ever_polled:
		return "Connecting..."
	return "Offline · Rule fallback"


func _alert_level() -> String:
	var max_risk := 0.0
	var active := 0
	for zone in zone_manager.zones:
		max_risk = maxf(max_risk, zone.risk)
		if zone.incident_active:
			active += 1
	if max_risk >= 0.85:
		return "CRITICAL"
	if active > 0:
		return "HIGH"
	if max_risk >= 0.6:
		return "HIGH"
	if max_risk >= 0.3:
		return "MODERATE"
	if flood_simulator.water_level > 1.5:
		return "MODERATE"
	return "LOW"


func _incident_state(zone) -> String:
	if zone.incident_active:
		return "ACTIVE"
	if zone.rescued:
		return "RESCUED"
	return "none"


func _recommended_action(zone) -> String:
	if zone.incident_active:
		for inc in incidents:
			if String(inc["zone_id"]) == zone.zone_id:
				var itype := String(inc.get("type", ""))
				if itype.find("Waste") >= 0 and waste_charges > 0:
					return "Waste Crew [X]"
				if itype.find("Water Scarcity") >= 0 and tanker_charges > 0:
					return "Water Tanker [W]"
				if itype.find("Drain") >= 0 and pump_charges > 0:
					return "Deploy Pump [Q]"
		if rescue_units > 0:
			return "Dispatch Rescue [E]"
		return "No rescue units left"
	if zone.waste_level >= 70.0 and waste_charges > 0:
		return "Clear Waste [X]"
	if zone.water_supply < 65.0 and tanker_charges > 0:
		return "Send Tanker [W]"
	if zone.water_depth > 0.0 and not zone.closed_road:
		return "Close Road [C]"
	if zone.water_depth > 0.1 and not zone.pumped and pump_charges > 0:
		return "Deploy Pump [Q]"
	if zone.risk >= 0.6 and not zone.closed_road:
		return "Close Road [C]"
	return "Monitor"


func _compute_advisor() -> Dictionary:
	if not ai_enabled:
		return {"action": "none", "zone_id": "", "text": "AI off · manual command", "confidence": 0}
	if not incidents.is_empty():
		var sorted_inc := incidents.duplicate()
		sorted_inc.sort_custom(_compare_incidents)
		var top_inc: Dictionary = sorted_inc[0]
		var zid := String(top_inc["zone_id"])
		var itype := String(top_inc.get("type", "Incident"))
		var ttl := int(ceil(float(top_inc.get("countdown", 30.0))))
		if itype.find("Waste") >= 0 and waste_charges > 0:
			return {"action": "waste", "zone_id": zid, "text": "Send Waste Crew to %s (%ds left)" % [zid, ttl], "confidence": 92}
		if itype.find("Water Scarcity") >= 0 and tanker_charges > 0:
			return {"action": "water", "zone_id": zid, "text": "Send Water Tanker to %s (%ds left)" % [zid, ttl], "confidence": 92}
		if itype.find("Drain") >= 0 and pump_charges > 0:
			return {"action": "pump", "zone_id": zid, "text": "Deploy Pump at %s (%ds left)" % [zid, ttl], "confidence": 93}
		if rescue_units > 0:
			return {"action": "rescue", "zone_id": zid, "text": "Dispatch Rescue to %s (%s, %ds)" % [zid, itype, ttl], "confidence": 94}
	var worst_waste = null
	var worst_supply = null
	for z in zone_manager.zones:
		if worst_waste == null or z.waste_level > worst_waste.waste_level:
			worst_waste = z
		if worst_supply == null or z.water_supply < worst_supply.water_supply:
			worst_supply = z
	if worst_supply != null and worst_supply.water_supply < 65.0 and tanker_charges > 0:
		return {"action": "water", "zone_id": worst_supply.zone_id, "text": "Send Tanker to %s (supply %d%%)" % [worst_supply.zone_id, int(round(worst_supply.water_supply))], "confidence": 88}
	if worst_waste != null and worst_waste.waste_level >= 72.0 and waste_charges > 0:
		return {"action": "waste", "zone_id": worst_waste.zone_id, "text": "Clear Waste in %s (%d%% full)" % [worst_waste.zone_id, int(round(worst_waste.waste_level))], "confidence": 89}
	var sorted_z := zone_manager.zones.duplicate()
	sorted_z.sort_custom(func(a, b): return a.risk > b.risk)
	if not sorted_z.is_empty():
		var z = sorted_z[0]
		if z.water_depth > 0.15 and not z.pumped and pump_charges > 0:
			return {
				"action": "pump",
				"zone_id": z.zone_id,
				"text": "Deploy Pump at %s (depth %.2fm)" % [z.zone_id, z.water_depth],
				"confidence": int(round(z.risk * 100.0)),
			}
		if z.risk >= 0.6 and not z.closed_road:
			return {
				"action": "road",
				"zone_id": z.zone_id,
				"text": "Close Road %s (%d%% risk)" % [z.zone_id, int(round(z.risk * 100.0))],
				"confidence": int(round(z.risk * 100.0)),
			}
		if z.risk >= 0.45 and not _evac_ordered:
			return {
				"action": "evac",
				"zone_id": z.zone_id,
				"text": "Evacuate to Shelter (%s at %d%%)" % [z.zone_id, int(round(z.risk * 100.0))],
				"confidence": int(round(z.risk * 100.0)),
			}
	return {"action": "none", "zone_id": "", "text": "All zones monitored · no urgent action", "confidence": 90}


func _incident_text() -> String:
	if incidents.is_empty():
		return "No active incidents"
	var sorted := incidents.duplicate()
	sorted.sort_custom(_compare_incidents)
	var lines := PackedStringArray(["[color=#6f7a86]Active %d · Ignored %d[/color]" % [incidents.size(), _ignored_incidents]])
	for incident in sorted:
		var zid := String(incident["zone_id"])
		var itype := String(incident.get("type", "Incident"))
		var ttl := int(ceil(maxf(float(incident.get("countdown", 0.0)), 0.0)))
		var priority := String(incident["priority"])
		var priority_color := "#d64545" if priority == "Critical" else ("#d96b27" if priority == "High" else "#d49a2a")
		lines.append("[color=%s]● %s[/color] %s · %ds" % [priority_color, zid, itype, ttl])
	return "\n".join(lines)


func _compare_incidents(a: Dictionary, b: Dictionary) -> bool:
	var order := {"Critical": 0, "High": 1, "Moderate": 2}
	var priority_a: int = order.get(String(a["priority"]), 2)
	var priority_b: int = order.get(String(b["priority"]), 2)
	if priority_a != priority_b:
		return priority_a < priority_b
	return String(a["zone_id"]) < String(b["zone_id"])
