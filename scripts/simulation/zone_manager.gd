extends Node3D
class_name ZoneManager

## 12 municipal zones of Nagar-01. Uses muted, matte ground rings and compact
## 3D operational props (road barriers + cones, waste overflow piles, drain pumps).

const RING_RADIUS: float = 2.75
const RING_Y: float = 0.142
const BEACON_HEIGHT: float = 2.0
const DRAIN_Z: float = -64.0

const NEUTRAL_COLOR := Color("#7c8794")
const FLOODED_COLOR := Color("#3b82a6")
const LOW_COLOR := Color("#3b9a68")
const MODERATE_COLOR := Color("#d49a2a")
const HIGH_COLOR := Color("#d96b27")
const CRITICAL_COLOR := Color("#d64545")
const SELECTED_COLOR := Color("#eef1f4")
const HOVER_COLOR := Color("#cfd6de")
const WASTE_COLOR := Color("#8f7a4b")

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
	{"id": "Z01", "pos": Vector3(-64.0, 0.0, -51.2), "elevation": 0.30, "drainage": 0.52, "impervious": 0.88, "threshold": 0.50, "waste": 62.0, "supply": 86.0},
	{"id": "Z02", "pos": Vector3(-12.8, 0.0, -51.2), "elevation": 0.38, "drainage": 0.60, "impervious": 0.80, "threshold": 0.62, "waste": 44.0, "supply": 90.0},
	{"id": "Z03", "pos": Vector3(38.4, 0.0, -51.2), "elevation": 0.44, "drainage": 0.66, "impervious": 0.74, "threshold": 0.70, "waste": 36.0, "supply": 94.0},
	{"id": "Z04", "pos": Vector3(-64.0, 0.0, -12.8), "elevation": 0.34, "drainage": 0.50, "impervious": 0.90, "threshold": 0.52, "waste": 58.0, "supply": 84.0},
	{"id": "Z05", "pos": Vector3(-12.8, 0.0, -12.8), "elevation": 0.48, "drainage": 0.68, "impervious": 0.78, "threshold": 0.66, "waste": 48.0, "supply": 90.0},
	{"id": "Z06", "pos": Vector3(38.4, 0.0, -12.8), "elevation": 0.55, "drainage": 0.76, "impervious": 0.70, "threshold": 0.78, "waste": 28.0, "supply": 96.0},
	{"id": "Z07", "pos": Vector3(-64.0, 0.0, 25.6), "elevation": 0.52, "drainage": 0.62, "impervious": 0.82, "threshold": 0.64, "waste": 38.0, "supply": 92.0},
	{"id": "Z08", "pos": Vector3(-12.8, 0.0, 25.6), "elevation": 0.60, "drainage": 0.74, "impervious": 0.74, "threshold": 0.76, "waste": 55.0, "supply": 88.0},
	{"id": "Z09", "pos": Vector3(38.4, 0.0, 25.6), "elevation": 0.66, "drainage": 0.82, "impervious": 0.68, "threshold": 0.84, "waste": 22.0, "supply": 98.0},
	{"id": "Z10", "pos": Vector3(12.8, 0.0, -25.6), "elevation": 0.52, "drainage": 0.72, "impervious": 0.72, "threshold": 0.72, "waste": 52.0, "supply": 88.0},
	{"id": "Z11", "pos": Vector3(64.0, 0.0, 51.2), "elevation": 0.78, "drainage": 0.90, "impervious": 0.60, "threshold": 0.95, "waste": 20.0, "supply": 100.0},
	{"id": "Z12", "pos": Vector3(-38.4, 0.0, 51.2), "elevation": 0.72, "drainage": 0.86, "impervious": 0.64, "threshold": 0.90, "waste": 24.0, "supply": 96.0},
]


class Zone:
	var zone_id: String = ""
	var world_position: Vector3 = Vector3.ZERO
	var base_drainage_capacity: float = 0.6
	var drainage_capacity: float = 0.6
	var terrain_elevation: float = 0.5
	var imperviousness: float = 0.7
	var distance_to_drain: float = 0.5
	var water_depth: float = 0.0
	var flood_threshold: float = 0.6
	var initial_waste: float = 35.0
	var waste_level: float = 35.0
	var drain_blockage: float = 0.0
	var initial_water_supply: float = 92.0
	var water_supply: float = 92.0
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
	var material: StandardMaterial3D = null
	var disc_material: StandardMaterial3D = null
	var beacon_material: StandardMaterial3D = null
	var landmark: String = ""
	var barrier: Node3D = null
	var waste_prop: Node3D = null
	var pump_prop: Node3D = null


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
		zone.base_drainage_capacity = float(def["drainage"])
		zone.drainage_capacity = zone.base_drainage_capacity
		zone.imperviousness = float(def["impervious"])
		zone.flood_threshold = float(def["threshold"])
		zone.initial_waste = float(def.get("waste", 35.0))
		zone.waste_level = zone.initial_waste
		zone.drain_blockage = clampf(maxf(zone.waste_level - 55.0, 0.0) / 45.0, 0.0, 1.0)
		zone.initial_water_supply = float(def.get("supply", 92.0))
		zone.water_supply = zone.initial_water_supply
		zone.distance_to_drain = clampf(absf(zone.world_position.z - DRAIN_Z) / 130.0, 0.05, 1.0)
		zone.landmark = String(LANDMARKS.get(zone.zone_id, "Zone " + zone.zone_id))
		_recompute_drainage(zone)

		# Thin matte ground ring flush on the asphalt.
		var torus := TorusMesh.new()
		torus.inner_radius = RING_RADIUS - 0.24
		torus.outer_radius = RING_RADIUS
		torus.rings = 48
		torus.ring_segments = 6

		var material := StandardMaterial3D.new()
		material.albedo_color = Color(NEUTRAL_COLOR.r, NEUTRAL_COLOR.g, NEUTRAL_COLOR.b, 0.45)
		material.emission_enabled = true
		material.emission = NEUTRAL_COLOR
		material.emission_energy_multiplier = 0.25
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.disable_receive_shadows = true

		var ring := MeshInstance3D.new()
		ring.name = "Ring_" + zone.zone_id
		ring.mesh = torus
		ring.material_override = material
		ring.scale = Vector3(1.0, 0.14, 1.0)
		ring.position = zone.world_position + Vector3(0.0, RING_Y, 0.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(ring)

		# Subtle low-opacity risk tint disc.
		var disc_mesh := CylinderMesh.new()
		disc_mesh.top_radius = RING_RADIUS - 0.15
		disc_mesh.bottom_radius = RING_RADIUS - 0.15
		disc_mesh.height = 0.015
		disc_mesh.radial_segments = 32
		disc_mesh.rings = 1

		var disc_material := StandardMaterial3D.new()
		disc_material.albedo_color = Color(NEUTRAL_COLOR.r, NEUTRAL_COLOR.g, NEUTRAL_COLOR.b, 0.06)
		disc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		disc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		disc_material.cull_mode = BaseMaterial3D.CULL_DISABLED

		var disc := MeshInstance3D.new()
		disc.name = "Disc_" + zone.zone_id
		disc.mesh = disc_mesh
		disc.material_override = disc_material
		disc.position = zone.world_position + Vector3(0.0, RING_Y - 0.012, 0.0)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(disc)

		# Thin matte vertical pin visible only when selected or hovered.
		var beacon_mesh := CylinderMesh.new()
		beacon_mesh.top_radius = 0.05
		beacon_mesh.bottom_radius = 0.05
		beacon_mesh.height = BEACON_HEIGHT
		beacon_mesh.radial_segments = 6

		var beacon_material := StandardMaterial3D.new()
		beacon_material.albedo_color = Color(SELECTED_COLOR.r, SELECTED_COLOR.g, SELECTED_COLOR.b, 0.45)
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

		# Closed-road barrier with matte crimson/off-white slabs + cones.
		var barrier := _build_barrier(zone)
		container.add_child(barrier)

		# Waste overflow prop cluster on curb edge (visible when waste_level >= 65).
		var waste_prop := _build_waste_prop(zone)
		container.add_child(waste_prop)

		# Compact municipal pump skid prop (visible when pump deployed).
		var pump_prop := _build_pump_prop(zone)
		container.add_child(pump_prop)

		zone.ring = ring
		zone.disc = disc
		zone.beacon = beacon
		zone.material = material
		zone.disc_material = disc_material
		zone.beacon_material = beacon_material
		zone.barrier = barrier
		zone.waste_prop = waste_prop
		zone.pump_prop = pump_prop
		zones.append(zone)


func _build_barrier(zone: Zone) -> Node3D:
	var barrier := Node3D.new()
	barrier.name = "Barrier_" + zone.zone_id
	barrier.position = zone.world_position
	barrier.visible = false

	var barrier_box := BoxMesh.new()
	barrier_box.size = Vector3(4.4, 0.65, 0.28)
	for side in [-1.0, 1.0]:
		var slab := MeshInstance3D.new()
		slab.mesh = barrier_box
		slab.material_override = _barrier_material(side > 0.0)
		slab.position = Vector3(0.0, 0.40, side * 0.85)
		slab.rotation_degrees = Vector3(0.0, 45.0 * side, 0.0)
		barrier.add_child(slab)

	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.05
	cone_mesh.bottom_radius = 0.22
	cone_mesh.height = 0.55
	var cone_mat := _matte_material(Color("#d96b27"), 0.78)
	for offset in [Vector3(-1.9, 0.40, 1.4), Vector3(1.9, 0.40, -1.4)]:
		var cone := MeshInstance3D.new()
		cone.mesh = cone_mesh
		cone.material_override = cone_mat
		cone.position = offset
		barrier.add_child(cone)

	return barrier


func _build_waste_prop(zone: Zone) -> Node3D:
	var prop := Node3D.new()
	prop.name = "WasteProp_" + zone.zone_id
	prop.position = zone.world_position + Vector3(2.8, 0.22, 2.8)
	prop.visible = false

	var bin_ps := ModelLibrary.scene("cidade/mobiliario/lixeira")
	if bin_ps != null:
		for dx in [-0.45, 0.35]:
			var b := bin_ps.instantiate() as Node3D
			if b != null:
				b.scale = Vector3.ONE * 2.2
				b.position = Vector3(dx, 0.0, 0.0)
				prop.add_child(b)

	var bag_mesh := SphereMesh.new()
	bag_mesh.radius = 0.32
	bag_mesh.height = 0.48
	var bag_mat := _matte_material(Color("#474d3d"), 0.90)
	var bag_mat2 := _matte_material(Color("#6b5c42"), 0.92)
	for i in range(3):
		var bag := MeshInstance3D.new()
		bag.mesh = bag_mesh
		bag.material_override = bag_mat if i % 2 == 0 else bag_mat2
		bag.position = Vector3(-0.35 + float(i) * 0.42, 0.18, 0.45 if i == 1 else 0.18)
		prop.add_child(bag)

	return prop


func _build_pump_prop(zone: Zone) -> Node3D:
	var prop := Node3D.new()
	prop.name = "PumpProp_" + zone.zone_id
	prop.position = zone.world_position + Vector3(-2.75, 0.22, 2.65)
	prop.visible = false

	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(1.1, 0.65, 0.72)
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.material_override = _matte_material(Color("#3b82a6"), 0.65)
	body.position = Vector3(0.0, 0.33, 0.0)
	prop.add_child(body)

	var pipe_mesh := CylinderMesh.new()
	pipe_mesh.top_radius = 0.11
	pipe_mesh.bottom_radius = 0.11
	pipe_mesh.height = 1.4
	var pipe := MeshInstance3D.new()
	pipe.mesh = pipe_mesh
	pipe.material_override = _matte_material(Color("#6f7a86"), 0.55)
	pipe.position = Vector3(0.6, 0.22, 0.0)
	pipe.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	prop.add_child(pipe)

	return prop


# --- state -----------------------------------------------------------------

func _recompute_drainage(zone: Zone) -> void:
	zone.drainage_capacity = clampf(
		zone.base_drainage_capacity - zone.drain_blockage * 0.42 + zone.local_drain_boost * 0.32,
		0.12,
		1.0
	)


func update_water_level(level: float) -> void:
	_water_level = level
	for zone in zones:
		_recompute_drainage(zone)
		var blockage_penalty := zone.drain_blockage * 0.30
		var effective_level := level + blockage_penalty - zone.local_drain_boost * 0.65
		zone.water_depth = clampf((effective_level - zone.flood_threshold) / 1.5, 0.0, 1.0)


func advance_urban_systems(delta: float, rain_intensity: float) -> void:
	for zone in zones:
		# Waste accumulates gradually during rain runoff & dense urban load.
		var waste_rate := (0.45 + rain_intensity * 1.15) * (0.65 + zone.imperviousness * 0.5)
		zone.waste_level = clampf(zone.waste_level + waste_rate * delta, 0.0, 100.0)
		if zone.waste_level >= 55.0:
			zone.drain_blockage = clampf((zone.waste_level - 55.0) / 45.0, 0.0, 1.0)
		else:
			zone.drain_blockage = maxf(zone.drain_blockage - 0.05 * delta, 0.0)
		_recompute_drainage(zone)

		# Clean water supply drops under flooding, heavy storm surges, or high waste contamination.
		var scarcity_rate := 0.0
		if zone.water_depth > 0.15:
			scarcity_rate += 1.65 * zone.water_depth
		if rain_intensity > 0.70:
			scarcity_rate += 0.55
		if zone.waste_level > 75.0:
			scarcity_rate += 0.45
		if scarcity_rate > 0.0:
			zone.water_supply = clampf(zone.water_supply - scarcity_rate * delta, 0.0, 100.0)


func deploy_pump(zone: Zone) -> void:
	if zone == null:
		return
	zone.pumped = true
	zone.local_drain_boost = clampf(zone.local_drain_boost + 0.48, 0.0, 0.92)
	zone.drain_blockage = maxf(zone.drain_blockage - 0.25, 0.0)
	_recompute_drainage(zone)
	update_water_level(_water_level)
	refresh_visuals()


func clear_waste(zone: Zone) -> float:
	if zone == null:
		return 0.0
	var cleared := maxf(zone.waste_level - 10.0, 0.0)
	zone.waste_level = 10.0
	zone.drain_blockage = 0.0
	_recompute_drainage(zone)
	update_water_level(_water_level)
	refresh_visuals()
	return cleared


func restore_water_supply(zone: Zone) -> float:
	if zone == null:
		return 0.0
	var restored := maxf(100.0 - zone.water_supply, 0.0)
	zone.water_supply = 100.0
	refresh_visuals()
	return restored


func city_averages() -> Dictionary:
	var n := maxf(float(zones.size()), 1.0)
	var sum_waste := 0.0
	var sum_supply := 0.0
	var sum_drain := 0.0
	var open_passable := 0
	for zone in zones:
		sum_waste += zone.waste_level
		sum_supply += zone.water_supply
		sum_drain += zone.drainage_capacity
		if not zone.closed_road and zone.water_depth < 0.45:
			open_passable += 1
	return {
		"avg_waste": sum_waste / n,
		"avg_supply": sum_supply / n,
		"avg_drainage": (sum_drain / n) * 100.0,
		"traffic_accessibility": (float(open_passable) / n) * 100.0,
	}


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
		var wave := 1.08 if (selected or hovered) else 1.0
		zone.ring.scale = Vector3(wave, 0.14, wave)
		if zone.disc != null:
			zone.disc.scale = Vector3(wave, 1.0, wave)
		if zone.beacon != null:
			zone.beacon.visible = selected or hovered


func _apply_zone_style(zone: Zone) -> void:
	var color := color_for_zone(zone)
	var selected := zone.zone_id == selected_zone_id
	var hovered := zone.zone_id == hovered_zone_id
	if zone.material != null:
		zone.material.albedo_color = Color(color.r, color.g, color.b, 0.90 if (selected or hovered) else 0.42)
		zone.material.emission = color
		zone.material.emission_energy_multiplier = 0.65 if (selected or hovered) else 0.18
	if zone.disc_material != null:
		zone.disc_material.albedo_color = Color(color.r, color.g, color.b, 0.14 if (selected or hovered) else 0.05)
	if zone.beacon_material != null:
		zone.beacon_material.albedo_color = Color(SELECTED_COLOR.r, SELECTED_COLOR.g, SELECTED_COLOR.b, 0.48)
	_update_extras(zone)


func _update_extras(zone: Zone) -> void:
	if zone.barrier != null:
		zone.barrier.visible = zone.closed_road
	if zone.waste_prop != null:
		zone.waste_prop.visible = zone.waste_level >= 65.0
	if zone.pump_prop != null:
		zone.pump_prop.visible = zone.pumped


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
		zone.waste_level = zone.initial_waste
		zone.drain_blockage = clampf(maxf(zone.waste_level - 55.0, 0.0) / 45.0, 0.0, 1.0)
		zone.water_supply = zone.initial_water_supply
		_recompute_drainage(zone)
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
	return _matte_material(Color("#c9433d") if red_white else Color("#dcd8d0"), 0.80)


func _matte_material(color: Color, rough: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = rough
	material.metallic = 0.0
	return material
