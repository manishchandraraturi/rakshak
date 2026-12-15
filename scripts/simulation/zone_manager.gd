extends Node3D
class_name ZoneManager

## 12 flood-risk zones of Nagar-01. Each zone is marked with a thin glowing
## holographic ring flush with the road plus a small floating badge, so the
## marker never hides a building.

const RING_RADIUS: float = 2.85
const RING_Y: float = 0.145
const BADGE_Y: float = 2.2
const BEACON_HEIGHT: float = 2.4
const DRAIN_Z: float = -64.0

const NEUTRAL_COLOR := Color("#8c96a3")
const FLOODED_COLOR := Color("#38bdf8")
const LOW_COLOR := Color("#35d07f")
const MODERATE_COLOR := Color("#f2c94c")
const HIGH_COLOR := Color("#ff8a3d")
const CRITICAL_COLOR := Color("#ff3b52")
const SELECTED_COLOR := Color("#fff0b8")
const HOVER_COLOR := Color("#e8f7ff")

const LANDMARKS: Dictionary = {
	"Z01": "Market Junction",
	"Z02": "Canal Bridge",
	"Z03": "School Crossroads",
	"Z04": "Hospital Road",
	"Z05": "Civic Plaza",
	"Z06": "Fire Station",
	"Z07": "Park Avenue",
	"Z08": "Transport Hub",
	"Z09": "Solar Farm",
	"Z10": "Mall Junction",
	"Z11": "Shelter Hill",
	"Z12": "Garden Square",
}

const ZONE_DEFS: Array = [
	{"id": "Z01", "pos": Vector3(-64.0, 0.0, -51.2), "elevation": 0.30, "drainage": 0.52, "impervious": 0.88, "threshold": 0.50},
	{"id": "Z02", "pos": Vector3(-12.8, 0.0, -51.2), "elevation": 0.38, "drainage": 0.60, "impervious": 0.80, "threshold": 0.62},
	{"id": "Z03", "pos": Vector3(38.4, 0.0, -51.2), "elevation": 0.44, "drainage": 0.66, "impervious": 0.74, "threshold": 0.70},
	{"id": "Z04", "pos": Vector3(-64.0, 0.0, -12.8), "elevation": 0.34, "drainage": 0.50, "impervious": 0.90, "threshold": 0.52},
	{"id": "Z05", "pos": Vector3(-12.8, 0.0, -12.8), "elevation": 0.48, "drainage": 0.68, "impervious": 0.78, "threshold": 0.66},
	{"id": "Z06", "pos": Vector3(38.4, 0.0, -12.8), "elevation": 0.55, "drainage": 0.76, "impervious": 0.70, "threshold": 0.78},
	{"id": "Z07", "pos": Vector3(-64.0, 0.0, 25.6), "elevation": 0.52, "drainage": 0.62, "impervious": 0.82, "threshold": 0.64},
	{"id": "Z08", "pos": Vector3(-12.8, 0.0, 25.6), "elevation": 0.60, "drainage": 0.74, "impervious": 0.74, "threshold": 0.76},
	{"id": "Z09", "pos": Vector3(38.4, 0.0, 25.6), "elevation": 0.66, "drainage": 0.82, "impervious": 0.68, "threshold": 0.84},
	{"id": "Z10", "pos": Vector3(12.8, 0.0, -25.6), "elevation": 0.52, "drainage": 0.72, "impervious": 0.72, "threshold": 0.72},
	{"id": "Z11", "pos": Vector3(64.0, 0.0, 51.2), "elevation": 0.78, "drainage": 0.90, "impervious": 0.60, "threshold": 0.95},
	{"id": "Z12", "pos": Vector3(-38.4, 0.0, 51.2), "elevation": 0.72, "drainage": 0.86, "impervious": 0.64, "threshold": 0.90},
]


class Zone:
	var zone_id: String = ""
	var world_position: Vector3 = Vector3.ZERO
	var drainage_capacity: float = 0.6
	var terrain_elevation: float = 0.5
	var imperviousness: float = 0.7
	var distance_to_drain: float = 0.5
	var water_depth: float = 0.0
	var flood_threshold: float = 0.6
	var closed_road: bool = false
	var incident_active: bool = false
	var rescued: bool = false
	var pumped: bool = false
	var evacuated: bool = false
	var local_drain_boost: float = 0.0
	var risk: float = 0.0
	var ring: MeshInstance3D = null
	var disc: MeshInstance3D = null
	var beacon: MeshInstance3D = null
	var label: Label3D = null
	var material: StandardMaterial3D = null
	var disc_material: StandardMaterial3D = null
	var beacon_material: StandardMaterial3D = null
	var landmark: String = ""
	var barrier: Node3D = null
	var hazard: Label3D = null
	var heat_label: Label3D = null
	var glow: MeshInstance3D = null
	var glow_material: StandardMaterial3D = null


var zones: Array[Zone] = []
var selected_zone_id: String = ""
var hovered_zone_id: String = ""

var _water_level: float = -0.9
var _ai_enabled: bool = false
var _pulse: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_zones()
	refresh_visuals()


func _process(delta: float) -> void:
	_pulse += delta
	refresh_pulse()


func _build_zones() -> void:
	var container := Node3D.new()
	container.name = "ZoneMarkers"
	add_child(container)

	for def in ZONE_DEFS:
		var zone := Zone.new()
		zone.zone_id = String(def["id"])
		zone.world_position = def["pos"]
		zone.terrain_elevation = float(def["elevation"])
		zone.drainage_capacity = float(def["drainage"])
		zone.imperviousness = float(def["impervious"])
		zone.flood_threshold = float(def["threshold"])
		zone.distance_to_drain = clampf(absf(zone.world_position.z - DRAIN_Z) / 130.0, 0.05, 1.0)
		zone.landmark = String(LANDMARKS.get(zone.zone_id, "Zone " + zone.zone_id))

		# Flat holographic ring: a torus that lies in the XZ plane, squashed.
		var torus := TorusMesh.new()
		torus.inner_radius = RING_RADIUS - 0.38
		torus.outer_radius = RING_RADIUS
		torus.rings = 48
		torus.ring_segments = 6

		var material := StandardMaterial3D.new()
		material.albedo_color = NEUTRAL_COLOR
		material.emission_enabled = true
		material.emission = NEUTRAL_COLOR
		material.emission_energy_multiplier = 1.35
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.disable_receive_shadows = true

		var ring := MeshInstance3D.new()
		ring.name = "Ring_" + zone.zone_id
		ring.mesh = torus
		ring.material_override = material
		ring.scale = Vector3(1.0, 0.16, 1.0)
		ring.position = zone.world_position + Vector3(0.0, RING_Y, 0.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(ring)

		# Very faint disc under the ring gives the hologram some body.
		var disc_mesh := CylinderMesh.new()
		disc_mesh.top_radius = RING_RADIUS
		disc_mesh.bottom_radius = RING_RADIUS
		disc_mesh.height = 0.02
		disc_mesh.radial_segments = 32
		disc_mesh.rings = 1

		var disc_material := StandardMaterial3D.new()
		disc_material.albedo_color = Color(NEUTRAL_COLOR.r, NEUTRAL_COLOR.g, NEUTRAL_COLOR.b, 0.12)
		disc_material.emission_enabled = true
		disc_material.emission = NEUTRAL_COLOR
		disc_material.emission_energy_multiplier = 0.5
		disc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		disc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		disc_material.cull_mode = BaseMaterial3D.CULL_DISABLED

		var disc := MeshInstance3D.new()
		disc.name = "Disc_" + zone.zone_id
		disc.mesh = disc_mesh
		disc.material_override = disc_material
		disc.position = zone.world_position + Vector3(0.0, RING_Y - 0.02, 0.0)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(disc)

		# AI ground glow disc, visible only when AI predicts risk.
		var glow_mesh := CylinderMesh.new()
		glow_mesh.top_radius = RING_RADIUS + 1.2
		glow_mesh.bottom_radius = RING_RADIUS + 1.2
		glow_mesh.height = 0.03
		glow_mesh.radial_segments = 40
		glow_mesh.rings = 1

		var glow_material := StandardMaterial3D.new()
		glow_material.albedo_color = Color(LOW_COLOR.r, LOW_COLOR.g, LOW_COLOR.b, 0.0)
		glow_material.emission_enabled = true
		glow_material.emission = LOW_COLOR
		glow_material.emission_energy_multiplier = 0.0
		glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow_material.cull_mode = BaseMaterial3D.CULL_DISABLED

		var glow := MeshInstance3D.new()
		glow.name = "Glow_" + zone.zone_id
		glow.mesh = glow_mesh
		glow.material_override = glow_material
		glow.position = zone.world_position + Vector3(0.0, 0.135, 0.0)
		glow.visible = false
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(glow)

		# Thin beacon line, only visible for the selected zone.
		var beacon_mesh := CylinderMesh.new()
		beacon_mesh.top_radius = 0.07
		beacon_mesh.bottom_radius = 0.07
		beacon_mesh.height = BEACON_HEIGHT
		beacon_mesh.radial_segments = 6

		var beacon_material := StandardMaterial3D.new()
		beacon_material.albedo_color = Color(NEUTRAL_COLOR.r, NEUTRAL_COLOR.g, NEUTRAL_COLOR.b, 0.55)
		beacon_material.emission_enabled = true
		beacon_material.emission = NEUTRAL_COLOR
		beacon_material.emission_energy_multiplier = 1.4
		beacon_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beacon_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

		var beacon := MeshInstance3D.new()
		beacon.name = "Beacon_" + zone.zone_id
		beacon.mesh = beacon_mesh
		beacon.material_override = beacon_material
		beacon.position = zone.world_position + Vector3(0.0, RING_Y + BEACON_HEIGHT * 0.5, 0.0)
		beacon.visible = false
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(beacon)

		var label := Label3D.new()
		label.name = "Label_" + zone.zone_id
		label.text = zone.zone_id
		label.visible = false
		container.add_child(label)

		# AI heat label showing predicted risk (rendered in crisp HUD pill).
		var heat_label := Label3D.new()
		heat_label.name = "Heat_" + zone.zone_id
		heat_label.text = ""
		heat_label.visible = false
		container.add_child(heat_label)

		# Hazard icon for critical/flooded zones.
		var hazard := Label3D.new()
		hazard.name = "Hazard_" + zone.zone_id
		hazard.text = "⚠"
		hazard.font_size = 72
		hazard.pixel_size = 0.02
		hazard.outline_size = 24
		hazard.outline_modulate = Color(0.05, 0.01, 0.01, 0.95)
		hazard.modulate = CRITICAL_COLOR
		hazard.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		hazard.no_depth_test = true
		hazard.render_priority = 5
		hazard.position = zone.world_position + Vector3(0.0, 3.4, 0.0)
		hazard.visible = false
		container.add_child(hazard)

		# Closed-road barrier.
		var barrier := Node3D.new()
		barrier.name = "Barrier_" + zone.zone_id
		barrier.position = zone.world_position
		barrier.visible = false
		container.add_child(barrier)

		var barrier_box := BoxMesh.new()
		barrier_box.size = Vector3(4.8, 0.7, 0.35)
		for side in [-1.0, 1.0]:
			var slab := MeshInstance3D.new()
			slab.name = "BarrierSlab"
			slab.mesh = barrier_box
			slab.material_override = _barrier_material(side > 0.0)
			slab.position = Vector3(0.0, 0.35, side * 0.9)
			slab.rotation_degrees = Vector3(0.0, 45.0 * side, 0.0)
			slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			barrier.add_child(slab)

		var closed_label := Label3D.new()
		closed_label.name = "ClosedLabel"
		closed_label.text = "ROAD CLOSED"
		closed_label.font_size = 30
		closed_label.pixel_size = 0.022
		closed_label.outline_size = 16
		closed_label.outline_modulate = Color(0.05, 0.01, 0.01, 0.95)
		closed_label.modulate = HIGH_COLOR
		closed_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		closed_label.no_depth_test = true
		closed_label.render_priority = 4
		closed_label.position = Vector3(0.0, 1.4, 0.0)
		barrier.add_child(closed_label)

		zone.ring = ring
		zone.disc = disc
		zone.beacon = beacon
		zone.label = label
		zone.material = material
		zone.disc_material = disc_material
		zone.beacon_material = beacon_material
		zone.glow = glow
		zone.glow_material = glow_material
		zone.heat_label = heat_label
		zone.hazard = hazard
		zone.barrier = barrier
		zones.append(zone)


# --- state -----------------------------------------------------------------

func update_water_level(level: float) -> void:
	_water_level = level
	for zone in zones:
		var effective_level := level - zone.local_drain_boost * 0.65
		zone.water_depth = clampf((effective_level - zone.flood_threshold) / 1.5, 0.0, 1.0)


func deploy_pump(zone: Zone) -> void:
	if zone == null:
		return
	zone.pumped = true
	zone.local_drain_boost = clampf(zone.local_drain_boost + 0.45, 0.0, 0.9)
	zone.drainage_capacity = clampf(zone.drainage_capacity + 0.15, 0.0, 1.0)
	update_water_level(_water_level)
	refresh_visuals()


func set_ai_enabled(enabled: bool) -> void:
	_ai_enabled = enabled
	refresh_visuals()


func set_hovered(zone_id: String) -> void:
	if hovered_zone_id == zone_id:
		return
	hovered_zone_id = zone_id
	for zone in zones:
		_apply_zone_style(zone)
		_update_extras(zone)


func refresh_visuals() -> void:
	for zone in zones:
		_apply_zone_style(zone)
		_update_extras(zone)


func refresh_pulse() -> void:
	for zone in zones:
		if zone.ring == null:
			continue
		var selected := zone.zone_id == selected_zone_id
		var hovered := zone.zone_id == hovered_zone_id
		var alarming := (_ai_enabled and zone.risk >= 0.6) or zone.incident_active
		var amplitude := 0.0
		if alarming:
			amplitude = 0.05
		var wave := 1.0 + amplitude * sin(_pulse * 4.0 + float(zone.world_position.x) * 0.15)
		if selected or hovered:
			wave *= 1.12
		zone.ring.scale = Vector3(wave, 0.22, wave)
		if zone.disc != null:
			zone.disc.scale = Vector3(wave, 1.0, wave)
		if zone.label != null:
			var lift := 0.08 * sin(_pulse * 2.2 + float(zone.world_position.x) * 0.2)
			zone.label.position.y = BADGE_Y + lift
		if zone.beacon != null:
			zone.beacon.visible = selected or hovered
		if zone.hazard != null and zone.hazard.visible:
			zone.hazard.position.y = 3.4 + 0.12 * sin(_pulse * 3.0)
		if zone.glow != null and zone.glow.visible:
			var glow_wave := 1.0 + 0.08 * sin(_pulse * 2.8)
			zone.glow.scale = Vector3(glow_wave, 1.0, glow_wave)


func _apply_zone_style(zone: Zone) -> void:
	var color := color_for_zone(zone)
	var selected := zone.zone_id == selected_zone_id
	var hovered := zone.zone_id == hovered_zone_id
	if zone.material != null:
		zone.material.albedo_color = Color(color.r, color.g, color.b, 0.95 if (selected or hovered) else 0.85)
		zone.material.emission = color
		zone.material.emission_energy_multiplier = 2.0 if (selected or hovered) else 1.25
	if zone.disc_material != null:
		zone.disc_material.albedo_color = Color(color.r, color.g, color.b, 0.22 if (selected or hovered) else 0.10)
		zone.disc_material.emission = color
		zone.disc_material.emission_energy_multiplier = 0.6 if (selected or hovered) else 0.3
	if zone.beacon_material != null:
		zone.beacon_material.albedo_color = Color(color.r, color.g, color.b, 0.65)
		zone.beacon_material.emission = color
	_update_extras(zone)


func _update_extras(zone: Zone) -> void:
	var color := color_for_zone(zone)
	# Barrier visibility.
	if zone.barrier != null:
		zone.barrier.visible = zone.closed_road
	# Hazard icon: critical or flooded.
	var hazard_visible := (zone.risk >= 0.85) or (zone.water_depth > 0.35) or (not _ai_enabled and _water_level > zone.flood_threshold)
	if zone.hazard != null:
		zone.hazard.visible = hazard_visible
		zone.hazard.modulate = CRITICAL_COLOR
	# Ground glow: AI on and predicted risk >= 0.3.
	var heat_visible := _ai_enabled and zone.risk >= 0.3
	if zone.glow != null:
		zone.glow.visible = heat_visible
		if heat_visible and zone.glow_material != null:
			zone.glow_material.albedo_color = Color(color.r, color.g, color.b, 0.22)
			zone.glow_material.emission = color
			zone.glow_material.emission_energy_multiplier = 0.9


func color_for_zone(zone: Zone) -> Color:
	if _water_level > zone.flood_threshold and zone.water_depth > 0.05:
		return FLOODED_COLOR
	if not _ai_enabled:
		if _water_level > zone.flood_threshold:
			return FLOODED_COLOR
		return NEUTRAL_COLOR
	if zone.risk >= 0.85:
		return CRITICAL_COLOR
	if zone.risk >= 0.6:
		return HIGH_COLOR
	if zone.risk >= 0.3:
		return MODERATE_COLOR
	return LOW_COLOR


func select_zone(zone_id: String) -> void:
	selected_zone_id = zone_id
	for zone in zones:
		_apply_zone_style(zone)


func reset_state() -> void:
	for zone in zones:
		zone.closed_road = false
		zone.incident_active = false
		zone.rescued = false
		zone.pumped = false
		zone.evacuated = false
		zone.local_drain_boost = 0.0
		zone.risk = 0.0
		zone.water_depth = 0.0
	select_zone("")
	refresh_visuals()


# --- queries ---------------------------------------------------------------

func get_zone(zone_id: String) -> Variant:
	for zone in zones:
		if zone.zone_id == zone_id:
			return zone
	return null


func find_zone_near(point: Vector3, radius: float) -> Variant:
	var best: Variant = null
	var best_distance: float = radius
	for zone in zones:
		var offset := Vector2(zone.world_position.x - point.x, zone.world_position.z - point.z)
		var distance := offset.length()
		if distance <= best_distance:
			best_distance = distance
			best = zone
	return best


func features(zone: Zone, rainfall_intensity: float, rainfall_duration: float) -> Dictionary:
	return {
		"rainfall_intensity": clampf(rainfall_intensity, 0.0, 1.0),
		"rainfall_duration": clampf(rainfall_duration, 0.0, 1.0),
		"drainage_capacity": clampf(zone.drainage_capacity, 0.0, 1.0),
		"terrain_elevation": clampf(zone.terrain_elevation, 0.0, 1.0),
		"water_depth": clampf(zone.water_depth, 0.0, 1.0),
		"imperviousness": clampf(zone.imperviousness, 0.0, 1.0),
		"distance_to_drain": clampf(zone.distance_to_drain, 0.0, 1.0),
	}


func landmark_name(zone_id: String) -> String:
	var zone: Variant = get_zone(zone_id)
	if zone == null:
		return ""
	return String(zone.landmark)


static func risk_class(risk: float) -> String:
	if risk >= 0.85:
		return "Critical"
	if risk >= 0.6:
		return "High"
	if risk >= 0.3:
		return "Moderate"
	return "Low"


func _barrier_material(red_white: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#ff3b52") if red_white else Color("#f2f2f2")
	material.emission_enabled = true
	material.emission = Color("#ff3b52") if red_white else Color("#ffffff")
	material.emission_energy_multiplier = 1.2
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
