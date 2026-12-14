extends Node3D

## Mission controller: camera, mood, AI risk polling, incidents, rescues, timer, HUD.

const BACKEND_URL := "http://127.0.0.1:8000"
const AI_POLL_INTERVAL := 1.5
const MISSION_DURATION := 120.0
const MAX_RESCUE_UNITS := 3
const WARNING_LEAD_TIME := 5.0
const SPAWN_MIN := 6.0
const SPAWN_MAX := 10.0
const MAX_INCIDENTS := 5

const CALM_LIGHT := Color(1.0, 0.94, 0.84)
const STORM_LIGHT := Color(0.54, 0.66, 0.82)
const CALM_SKY_TOP := Color("#4a7fb5")
const CALM_SKY_HORIZON := Color("#d7e3ee")
const STORM_SKY_TOP := Color("#1b2635")
const STORM_SKY_HORIZON := Color("#3a4a5c")
const CALM_AMBIENT := Color(0.55, 0.65, 0.78)
const STORM_AMBIENT := Color(0.30, 0.38, 0.50)
const STORM_FOG := Color(0.16, 0.22, 0.30)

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

var rescue_units: int = MAX_RESCUE_UNITS
var citizens_rescued: int = 0
var response_times: Array[float] = []
var incidents: Array[Dictionary] = []
var _handled_incidents: int = 0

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

	_http = HTTPRequest.new()
	_http.name = "AiHttp"
	_http.use_threads = true
	_http.timeout = 2.0
	add_child(_http)
	_http.request_completed.connect(_on_ai_response)

	hud.toggle_ai_requested.connect(_toggle_ai)
	hud.close_road_requested.connect(_toggle_road)
	hud.dispatch_requested.connect(_dispatch_rescue)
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
	hud.set_weather("CALM", Color(0.85, 0.95, 1, 1))
	hud.set_rescue_units(rescue_units)
	_update_hud()


func _process(delta: float) -> void:
	if _paused:
		return
	_update_storm()
	_update_mood(delta)
	if mission_running:
		time_left -= delta
		_mission_time += delta
		if time_left <= 0.0:
			_end_mission()
	citizens.set_flood_level(flood_simulator.water_level)
	traffic.set_flood_level(flood_simulator.water_level)
	_update_zones(delta)
	_poll_ai(delta)
	_update_alerts(delta)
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
	cam.position = Vector3(64, 78, 50)
	cam.look_at(Vector3(0, 0, -2), Vector3.UP)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 138.0
	cam.near = 0.5
	cam.far = 700.0
	cam.current = true


func _setup_light_and_environment() -> void:
	_light = get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if _light != null:
		_light.rotation_degrees = Vector3(-43, -34, 0)
		_light.light_color = CALM_LIGHT
		_light.light_energy = 1.05
		_light.shadow_enabled = true
		_light.shadow_opacity = 0.55
		_light.shadow_bias = 0.035
		_light.shadow_blur = 1.5
		_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_light.directional_shadow_max_distance = 280.0
	_rim_light = get_node_or_null("RimLight") as DirectionalLight3D
	if _rim_light != null:
		_rim_light.rotation_degrees = Vector3(-16, 148, 0)
		_rim_light.light_color = Color(0.55, 0.72, 0.92)
		_rim_light.light_energy = 0.12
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
	_sky_material.ground_horizon_color = Color("#b8cbe0")
	_sky_material.ground_bottom_color = Color("#1e2d3d")
	_sky_material.sun_angle_max = 18.0
	var sky := Sky.new()
	sky.sky_material = _sky_material

	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = CALM_AMBIENT
	_environment.ambient_light_energy = 0.38
	_environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	_environment.tonemap_exposure = 1.0
	_environment.fog_enabled = false
	_environment.fog_light_color = STORM_FOG
	_environment.fog_light_energy = 0.5
	_environment.fog_density = 0.0
	_environment.fog_aerial_perspective = 0.06
	_environment.glow_enabled = true
	_environment.glow_intensity = 0.12
	_environment.glow_bloom = 0.02
	_environment.glow_hdr_threshold = 1.25
	_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_environment.adjustment_enabled = true
	_environment.adjustment_brightness = 1.0
	_environment.adjustment_contrast = 1.08
	_environment.adjustment_saturation = 1.08


## Natural daylight fades into a deep monsoon slate storm, with wet-road sheen & lightning.
func _update_mood(delta: float) -> void:
	var target := 1.0 if flood_simulator.rain_intensity > 0.0 else 0.0
	_storm = move_toward(_storm, target, delta * 0.55)
	if nagar01 != null and nagar01.has_method("set_storm_wetness"):
		nagar01.set_storm_wetness(_storm)
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 5.5, 0.0)
	elif _storm > 0.55:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_flash = 1.0
			_flash_timer = _rng.randf_range(3.0, 8.0)

	if _light != null:
		_light.light_color = CALM_LIGHT.lerp(STORM_LIGHT, _storm).lerp(Color(0.86, 0.92, 1.0),
				_flash * 0.65)
		_light.light_energy = lerpf(1.05, 0.45, _storm) + _flash * 1.4
	if _rim_light != null:
		_rim_light.light_energy = lerpf(0.12, 0.38, _storm)
	if _environment == null:
		return
	_environment.ambient_light_color = CALM_AMBIENT.lerp(STORM_AMBIENT, _storm)
	_environment.ambient_light_energy = lerpf(0.38, 0.42, _storm) + _flash * 0.30
	_environment.fog_enabled = _storm > 0.02
	_environment.fog_light_color = STORM_FOG
	_environment.fog_density = lerpf(0.0, 0.0035, _storm)
	_environment.fog_aerial_perspective = lerpf(0.0, 0.06, _storm)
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
	_alert_text = "STORM STARTED - PROTECT NAGAR-01"
	_alert_timer = 3.0


func _update_storm() -> void:
	var raining := flood_simulator.rain_intensity > 0.0
	if raining and not mission_running and not mission_over:
		_start_mission()
	if raining and mission_running:
		var ramp := 0.45 + (_mission_time / MISSION_DURATION) * 0.55
		flood_simulator.rain_intensity = clampf(ramp, 0.45, 1.0)


func _end_mission() -> void:
	mission_running = false
	mission_over = true
	time_left = 0.0
	_pending_warnings.clear()
	flood_simulator.rain_intensity = 0.0

	var total_response := 0.0
	for value in response_times:
		total_response += value
	if response_times.size() > 0:
		total_response /= float(response_times.size())

	var exposed := 0
	for zone in zone_manager.zones:
		if flood_simulator.water_level > zone.flood_threshold:
			exposed += 1
	var infra_saved := int(round((1.0 - float(exposed) / float(zone_manager.zones.size())) * 100.0))

	var mode := "OFF — RULE FALLBACK"
	if ai_enabled and ai_online:
		mode = "ON — OPENVINO CPU"
	elif ai_enabled:
		mode = "OFFLINE — RULE FALLBACK"

	var avg_latency := (_ai_latency_sum / float(_ai_latency_count)) if _ai_latency_count > 0 else ai_latency_ms

	var score := citizens_rescued * 2 + infra_saved + rescue_units * 5 - int(total_response)
	if ai_enabled and ai_online:
		score += 12
	var grade := "C"
	if score >= 90:
		grade = "S"
	elif score >= 70:
		grade = "A"
	elif score >= 50:
		grade = "B"

	var verdict := "Verdict: Reactive mode delayed response and increased infrastructure damage."
	if ai_enabled and ai_online:
		verdict = "Verdict: AI-assisted command reduced flood impact and response time."
	elif ai_enabled:
		verdict = "Verdict: AI enabled but offline; rule fallback limited prediction."

	var lines := PackedStringArray([
		"Citizens Rescued: %d" % citizens_rescued,
		"Avg Response Time: %.1f s" % total_response,
		"Infrastructure Saved: %d%%" % infra_saved,
		"Rescue Units Left: %d" % rescue_units,
		"AI Mode: %s" % mode,
		"Avg AI Latency: %.2f ms" % avg_latency,
		"",
		verdict,
		"",
		"Press R to restart",
	])
	hud.show_debrief(grade, "\n".join(lines))
	audio.play_fanfare()


func _restart_mission() -> void:
	mission_running = false
	mission_over = false
	_paused = false
	time_left = MISSION_DURATION
	_mission_time = 0.0
	rescue_units = MAX_RESCUE_UNITS
	citizens_rescued = 0
	_handled_incidents = 0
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
	flood_simulator.reset()
	zone_manager.reset_state()
	zone_manager.set_ai_enabled(ai_enabled)
	hud.hide_end_screen()
	hud.set_rescue_units(rescue_units)
	_update_hud()


# --- zones and incidents --------------------------------------------------

func _update_zones(delta: float) -> void:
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
		_alert_text = "⚠ AI PREDICTION — %s %s RISK (%.2f) | Dispatch preemptive action" % [
			best.zone_id, ZoneManager.risk_class(best.risk).to_upper(), best.risk]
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
	var priority := "Critical" if zone.risk >= 0.85 else "High"
	if priority == "Critical" or priority == "High":
		audio.play_alarm()
	incidents.append({
		"zone_id": zone.zone_id,
		"priority": priority,
		"time_spawned": _mission_time,
		"status": "active",
	})
	_alert_text = "%s INCIDENT IN %s - Dispatch rescue [E]" % [priority.to_upper(), zone.zone_id]
	_alert_timer = 4.0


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
	var err := _http.request(BACKEND_URL + "/predict-batch",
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
	_alert_text = "AI ON - OpenVINO risk overlay" if ai_enabled else "AI OFF - REACTIVE MODE (Rule Fallback)"
	_alert_timer = 3.0
	audio.play_ui_tick()


func _toggle_road() -> void:
	audio.play_ui_tick()
	var zone = _selected_zone()
	if zone == null:
		_alert_text = "SELECT A ZONE FIRST (1-9 or click a zone marker)"
		_alert_timer = 3.0
		return
	zone.closed_road = not zone.closed_road
	_alert_text = "%s ROAD %s" % [zone.zone_id, "CLOSED" if zone.closed_road else "OPEN"]
	_alert_timer = 3.0


func _dispatch_rescue() -> void:
	var zone = _selected_zone()
	if zone == null:
		_alert_text = "SELECT A ZONE FIRST (1-9 or click a zone marker)"
		_alert_timer = 3.0
		return
	if not zone.incident_active:
		_alert_text = "NO ACTIVE INCIDENT IN %s" % zone.zone_id
		_alert_timer = 3.0
		return
	if rescue_units <= 0:
		_alert_text = "NO RESCUE UNITS LEFT"
		_alert_timer = 3.0
		return

	rescue_units -= 1
	var incident: Variant = _pop_incident(zone.zone_id)
	if incident != null:
		var response: float = maxf(_mission_time - float(incident.get("time_spawned", _mission_time)), 0.0)
		response_times.append(response)
	citizens_rescued += _rng.randi_range(1, 2)
	_handled_incidents += 1
	zone.incident_active = false
	zone.rescued = true
	_alert_text = "RESCUE COMPLETE IN %s" % zone.zone_id
	_alert_timer = 3.0
	hud.set_rescue_units(rescue_units)
	audio.play_siren()
	_animate_rescue(zone)


func _animate_rescue(zone) -> void:
	var packed := ModelLibrary.scene("cidade/veiculos/ambulancia")
	if packed == null:
		return
	var vehicle := packed.instantiate() as Node3D
	if vehicle == null:
		return
	vehicle.name = "RescueVehicle"
	vehicle.scale = Vector3.ONE * 3.2
	vehicle.rotation.y = 0.0

	var light := OmniLight3D.new()
	light.light_color = Color("#ff2b3a")
	light.light_energy = 1.4
	light.omni_range = 12.0
	light.position = Vector3(0.0, 2.0, -0.55)
	vehicle.add_child(light)

	var blocked := {}
	for z in zone_manager.zones:
		if z.closed_road:
			blocked[z.zone_id] = true

	var goal_id := RoadNetwork.zone_node_id(zone.zone_id)
	var hospital_id := RoadNetwork.zone_node_id("Z04")
	var fire_id := RoadNetwork.zone_node_id("Z06")
	var path_hosp := RoadNetwork.find_path(hospital_id, goal_id, blocked, true)
	var path_fire := RoadNetwork.find_path(fire_id, goal_id, blocked, true)
	var path_nodes: Array[String] = path_hosp
	if path_nodes.is_empty() or (not path_fire.is_empty() and path_fire.size() < path_nodes.size()):
		path_nodes = path_fire
	if path_nodes.is_empty():
		path_nodes = RoadNetwork.find_path(hospital_id, goal_id, {}, true)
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
	flash.tween_property(light, "light_energy", 1.6, 0.12)

	var target: Vector3 = RoadNetwork.node_pos(goal_id)
	tween.finished.connect(func():
		var burst := Label3D.new()
		burst.text = "RESCUED"
		burst.font_size = 72
		burst.pixel_size = 0.02
		burst.outline_size = 24
		burst.outline_modulate = Color(0.02, 0.08, 0.03, 0.95)
		burst.modulate = Color("#35d07f")
		burst.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		burst.no_depth_test = true
		burst.render_priority = 6
		burst.position = target + Vector3(0.0, 2.4, 0.0)
		add_child(burst)
		var burst_tween := create_tween()
		burst_tween.tween_property(burst, "position:y", target.y + 4.2, 1.0)
		burst_tween.parallel().tween_property(burst, "modulate:a", 0.0, 1.0)
		burst_tween.finished.connect(burst.queue_free)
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
	elif event is InputEventMouseMotion:
		_hover_zone_at((event as InputEventMouseMotion).position)


func _on_zone_badge_clicked(zone_id: String) -> void:
	zone_manager.select_zone(zone_id)
	audio.play_ui_tick()
	_update_hud()


func _toggle_pause() -> void:
	_paused = not _paused
	get_tree().paused = _paused
	_alert_text = "PAUSED (press P)" if _paused else "RESUMED"
	_alert_timer = 2.0
	audio.play_ui_tick()


func _toggle_storm() -> void:
	flood_simulator.rain_intensity = 0.0 if flood_simulator.rain_intensity > 0.0 else 1.0
	flood_simulator.rain_toggled.emit(flood_simulator.rain_intensity > 0.0)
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
	_alert_text = "AUDIO MUTED [M]" if audio.muted else "AUDIO ON [M]"
	_alert_timer = 1.8
	audio.play_ui_tick()


# --- HUD ------------------------------------------------------------------

func _update_hud() -> void:
	var remaining := int(ceil(maxf(time_left, 0.0)))
	var minutes := int(remaining / 60.0)
	var seconds := remaining % 60
	hud.set_mission_time(minutes, seconds)
	hud.set_mission_progress(time_left / MISSION_DURATION)
	hud.set_weather(_weather_text(), _weather_color())
	hud.set_water(flood_simulator.water_level)
	hud.set_alert_level(_alert_level())
	hud.set_ai_status(_ai_status_text(), ai_enabled and ai_online)
	if _alert_text == "" and not ai_enabled and not mission_over:
		hud.set_alert("AI OFF — REACTIVE MODE (Rule Fallback)")
	else:
		hud.set_alert(_alert_text)
	_update_zone_card()
	hud.update_zone_badges(zone_manager.zones, get_viewport().get_camera_3d(),
			ai_enabled, zone_manager.selected_zone_id, zone_manager.hovered_zone_id, zone_manager)
	hud.set_incidents(_incident_text())
	hud.set_forecast(_forecast_text())
	hud.set_rescue_units(rescue_units)
	var vignette := 0.0
	if _alert_level() == "CRITICAL":
		vignette = 0.24 + 0.08 * sin(_mission_time * 4.0)
	elif _alert_level() == "HIGH":
		vignette = 0.14
	if flood_simulator.water_level > 2.0:
		vignette = maxf(vignette, 0.20)
	hud.set_vignette(vignette)


func _weather_text() -> String:
	if flood_simulator.rain_intensity <= 0.0:
		return "CALM"
	if flood_simulator.water_level > 1.5 or flood_simulator.rain_intensity > 0.8:
		return "SEVERE FLOOD"
	return "MONSOON RAIN"


func _weather_color() -> Color:
	match _weather_text():
		"SEVERE FLOOD":
			return Color("#ff8a3d")
		"MONSOON RAIN":
			return Color("#9fd8ff")
		_:
			return Color("#8fd8a0")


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
	return "Flood ETA: ~%ds" % int(ceil(maxf(seconds, 0.0)))


func _forecast_text() -> String:
	if not ai_enabled:
		return "[color=#94a3b8]AI forecast inactive (Rule Fallback)[/color]"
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
		var color := "#35d07f"
		if zone.risk >= 0.85:
			color = "#ff3b52"
		elif zone.risk >= 0.6:
			color = "#ff8a3d"
		elif zone.risk >= 0.3:
			color = "#f2c94c"
		lines.append("[color=%s]%s  %s  %d%% %s — %s[/color]" % [
				color, zone.zone_id, ZoneManager.risk_class(zone.risk).to_upper(),
				risk_pct, arrow, eta])
	# Store current risks for trend detection next poll.
	_prev_risks.clear()
	for zone in zone_manager.zones:
		_prev_risks[zone.zone_id] = zone.risk
	if lines.is_empty():
		return "All zones stable"
	return "\n".join(lines)


func _ai_status_text() -> String:
	if not ai_enabled:
		return "AI: OFF — RULE FALLBACK"
	if ai_online:
		return "AI: OPENVINO CPU | %.2f ms | LIVE" % ai_latency_ms
	if not _ai_ever_polled:
		return "AI: CONNECTING..."
	return "AI: OFFLINE — RULE FALLBACK"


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
		if rescue_units > 0:
			return "Dispatch Rescue [E]"
		return "No rescue units left"
	if zone.water_depth > 0.0 and not zone.closed_road:
		return "Close Road [C]"
	if zone.risk >= 0.6:
		return "Close Road [C]"
	return "Monitor"


func _incident_text() -> String:
	if incidents.is_empty():
		return "No active incidents"
	var sorted := incidents.duplicate()
	sorted.sort_custom(_compare_incidents)
	var lines := PackedStringArray(["[color=#7f8b99]Active: %d[/color]" % incidents.size()])
	for incident in sorted:
		var zone = zone_manager.get_zone(String(incident["zone_id"]))
		var risk := 0.0
		if zone != null:
			risk = zone.risk
		var elapsed := maxf(_mission_time - float(incident["time_spawned"]), 0.0)
		var priority := String(incident["priority"])
		var priority_color := "#ff3b52" if priority == "Critical" else "#ff8a3d"
		lines.append("[color=%s]%s[/color]  %s  risk %.2f  %.0fs" % [
			priority_color, String(incident["zone_id"]), priority, risk, elapsed])
	return "\n".join(lines)


func _compare_incidents(a: Dictionary, b: Dictionary) -> bool:
	var order := {"Critical": 0, "High": 1}
	var priority_a: int = order.get(String(a["priority"]), 2)
	var priority_b: int = order.get(String(b["priority"]), 2)
	if priority_a != priority_b:
		return priority_a < priority_b
	return String(a["zone_id"]) < String(b["zone_id"])
