extends Node3D
class_name FloodSimulator

## Flood layer: an animated, semi-transparent water plane that rises while
## rain is on, plus dense diagonal rain and splash rings on the surface.
## The canal keeps its own water; this plane joins it when the flood rises.

signal flood_level_changed(level: float)
signal rain_toggled(raining: bool)

const WATER_SIZE: float = 140.4
const MAX_WATER_LEVEL: float = 3.0
const MIN_WATER_LEVEL: float = -0.9
const RAIN_RISE_RATE: float = 0.068
const DRAIN_RATE: float = 0.025
const RAIN_AREA: float = 78.0
const RAIN_HEIGHT: float = 26.0
const WATER_SHADER: String = "res://assets/shaders/water.gdshader"

var water_level: float = MIN_WATER_LEVEL
var rain_intensity: float = 0.0
var rainfall_duration: float = 0.0
var storm_active: bool = false
var storm_elapsed: float = 0.0
var sim_speed: float = 1.0

var _water_plane: MeshInstance3D
var _water_material: ShaderMaterial
var _rain: CPUParticles3D
var _splashes: CPUParticles3D
var _time: float = 0.0
var _rain_material: StandardMaterial3D


func _ready() -> void:
	_build_water()
	_build_rain()
	_build_splashes()


func _build_water() -> void:
	_water_plane = MeshInstance3D.new()
	_water_plane.name = "WaterPlane"
	var plane := PlaneMesh.new()
	plane.size = Vector2(WATER_SIZE, WATER_SIZE)
	_water_plane.mesh = plane
	_water_plane.material_override = _water_material_for()
	_water_plane.position.y = water_level
	_water_plane.visible = false
	_water_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water_plane)


func _water_material_for() -> Material:
	if ResourceLoader.exists(WATER_SHADER):
		var shader := load(WATER_SHADER) as Shader
		if shader != null:
			_water_material = ShaderMaterial.new()
			_water_material.shader = shader
			return _water_material
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.25, 0.3, 0.28, 0.8)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


func _build_rain() -> void:
	var streak := BoxMesh.new()
	streak.size = Vector3(0.075, 2.5, 0.075)
	_rain_material = StandardMaterial3D.new()
	_rain_material.albedo_color = Color(0.88, 0.95, 1.0, 0.7)
	_rain_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_rain = CPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = 2200
	_rain.lifetime = 1.4
	_rain.emitting = false
	_rain.mesh = streak
	_rain.material_override = _rain_material
	_rain.position = Vector3(0.0, RAIN_HEIGHT, -6.0)
	_rain.direction = Vector3(0.36, -1.0, 0.18)
	_rain.spread = 3.0
	_rain.gravity = Vector3(0.0, -20.0, 0.0)
	_rain.initial_velocity_min = 28.0
	_rain.initial_velocity_max = 38.0
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(RAIN_AREA, 1.0, RAIN_AREA)
	_rain.scale_amount_min = 0.7
	_rain.scale_amount_max = 1.5
	add_child(_rain)


func _build_splashes() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.24
	ring.outer_radius = 0.38
	ring.rings = 14
	ring.ring_segments = 4

	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.84, 0.93, 1.0, 0.55)
	material.emission_enabled = true
	material.emission = Color(0.6, 0.78, 0.95)
	material.emission_energy_multiplier = 0.7
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_splashes = CPUParticles3D.new()
	_splashes.name = "SplashRings"
	_splashes.amount = 160
	_splashes.lifetime = 0.9
	_splashes.emitting = false
	_splashes.mesh = ring
	_splashes.material_override = material
	_splashes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_splashes.emission_box_extents = Vector3(RAIN_AREA, 0.05, RAIN_AREA)
	_splashes.gravity = Vector3.ZERO
	_splashes.initial_velocity_min = 0.0
	_splashes.initial_velocity_max = 0.2
	_splashes.direction = Vector3.UP
	_splashes.spread = 5.0
	_splashes.scale_amount_min = 0.6
	_splashes.scale_amount_max = 1.1
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.6))
	_splashes.scale_amount_curve = grow
	_splashes.position = Vector3(0.0, MIN_WATER_LEVEL + 0.03, -6.0)
	add_child(_splashes)


func _process(delta: float) -> void:
	var dt := delta * sim_speed
	_time += dt
	if storm_active:
		storm_elapsed += dt
		rainfall_duration += dt
		rain_intensity = _phase_intensity(storm_elapsed)
		if storm_elapsed >= 90.0:
			water_level = maxf(water_level - DRAIN_RATE * dt, MIN_WATER_LEVEL)
		else:
			water_level = minf(water_level + rain_intensity * RAIN_RISE_RATE * dt, MAX_WATER_LEVEL)
		flood_level_changed.emit(water_level)
	elif rain_intensity > 0.0:
		rainfall_duration += dt
		water_level = minf(water_level + rain_intensity * RAIN_RISE_RATE * dt, MAX_WATER_LEVEL)
		flood_level_changed.emit(water_level)

	_water_plane.position.y = water_level + sin(_time * 0.9) * 0.012
	_water_plane.visible = water_level > -0.78

	var raining := rain_intensity > 0.0
	_rain.emitting = raining
	_rain.amount = 2200 if rain_intensity >= 0.65 else 1100
	_splashes.emitting = raining
	_splashes.position.y = maxf(water_level, MIN_WATER_LEVEL) + 0.03
	if _rain_material != null:
		_rain_material.albedo_color.a = 0.35 + 0.35 * rain_intensity
	if _water_material != null:
		_water_material.set_shader_parameter("flow_speed", 0.35 + 0.5 * rain_intensity)


func _phase_intensity(elapsed: float) -> float:
	if elapsed < 25.0:
		return 0.40
	if elapsed < 55.0:
		return 0.78
	if elapsed < 90.0:
		return 1.0
	return 0.22


func storm_phase_name() -> String:
	if not storm_active and rain_intensity <= 0.0:
		return "CALM"
	if storm_elapsed < 25.0:
		return "LIGHT RAIN"
	if storm_elapsed < 55.0:
		return "HEAVY MONSOON"
	if storm_elapsed < 90.0:
		return "PEAK SURGE"
	return "SUBSIDING"


func storm_forecast_text() -> String:
	if not storm_active and rain_intensity <= 0.0:
		return "Pre-storm"
	if storm_elapsed < 25.0:
		return "Heavy in ~%ds" % int(ceil(25.0 - storm_elapsed))
	if storm_elapsed < 55.0:
		return "Surge in ~%ds" % int(ceil(55.0 - storm_elapsed))
	if storm_elapsed < 90.0:
		return "Peak (~%ds)" % int(ceil(90.0 - storm_elapsed))
	return "Draining"


func toggle_storm() -> void:
	storm_active = not storm_active
	if storm_active:
		rain_intensity = _phase_intensity(storm_elapsed)
	else:
		rain_intensity = 0.0
	rain_toggled.emit(storm_active)


func drain_water(amount: float) -> void:
	water_level = maxf(water_level - amount, MIN_WATER_LEVEL)
	flood_level_changed.emit(water_level)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_SPACE:
			toggle_storm()
			get_viewport().set_input_as_handled()


## Normalised rainfall strength, read by the AI feature builder (0..1).
var rainfall_intensity: float:
	get:
		return rain_intensity


func reset() -> void:
	storm_active = false
	storm_elapsed = 0.0
	rain_intensity = 0.0
	rainfall_duration = 0.0
	water_level = MIN_WATER_LEVEL
	_water_plane.position.y = water_level
	_water_plane.visible = false
	_rain.emitting = false
	_splashes.emitting = false
	flood_level_changed.emit(water_level)
