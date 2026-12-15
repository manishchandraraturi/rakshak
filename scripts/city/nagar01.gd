extends Node3D

## Nagar-01: a bright stylised Indian smart-city diorama.
##
## All architecture, roads, greenery and vehicles come from the CC0
## "Kit Cidade Low Poly" pack (kayquer/kit-cidade-lowpoly). The kit works on
## 2 x 2 unit lots, so every model is placed with KIT scale: one lot becomes a
## 6.4 unit tile and buildings keep their exact authored proportions.
## Repeated models are drawn with one MultiMesh per model, so the whole city
## stays inside a few hundred draw calls.

@export var seed_value: int = 2026

const KIT: float = 3.2
const BLDG_KIT: float = 4.0
const HERO_KIT: float = 3.84
const TILE: float = 6.4
const COLS: int = 5
const ROWS: int = 4
const BLOCK: float = 19.2
const PITCH: float = 25.6
const ISLAND: float = 140.8
const HALF_ISLAND: float = 70.4

const CANAL_Z: float = -64.0
const CANAL_HALF: float = 6.4
const CANAL_SOUTH: float = -57.6
const CANAL_WATER_Y: float = -0.62
const PROMENADE_Z: float = -56.0

const EARTH_COLOR := Color("#4f3d2f")
const EARTH_DARK := Color("#382b21")
const CANAL_BED_COLOR := Color("#0e3a4a")
const STONE_COLOR := Color("#a8a194")
const WALL_COLOR := Color("#746f67")

const GRASS_MAIN := Color("#3f5a34")
const GRASS_DARK := Color("#48663b")
const GRASS_LIGHT := Color("#516f41")

const RESIDENTIAL_MODELS: Array[String] = [
	"cidade/residencial/casa_simples",
	"cidade/residencial/casa_simples_b",
	"cidade/residencial/casa_simples_c",
	"cidade/residencial/casa_media",
	"cidade/residencial/casa_medio_alta",
	"cidade/residencial/casa_sobrado",
	"cidade/residencial/casa_terraco",
	"cidade/residencial/casa_sotao",
	"cidade/residencial/casa_madeira_sul",
	"cidade/residencial/casas_geminadas",
	"cidade/residencial/casas_geminadas_b",
	"cidade/residencial/casa_economica",
	"cidade/residencial/casas_comunidade",
]

const CARS: Array[String] = [
	"cidade/veiculos/carro",
	"cidade/veiculos/carro_eletrico",
	"cidade/veiculos/taxi",
	"cidade/veiculos/caminhao_pipa",
]

var _batch: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _rotors: Array[Node3D] = []
var _x_lines: Array[float] = []
var _z_lines: Array[float] = []
var _asphalt_materials: Array[StandardMaterial3D] = []
var _window_materials: Array[StandardMaterial3D] = []
var _tex_grass: Texture2D
var _tex_asphalt: Texture2D
var _tex_concrete: Texture2D
var _tex_plaster: Texture2D
var _tex_soil: Texture2D


func _ready() -> void:
	_load_textures()
	_rng.seed = seed_value
	for i in range(COLS + 1):
		_x_lines.append(_road_x(i))
	for j in range(ROWS + 1):
		_z_lines.append(_road_z(j))
	_build_island()
	_build_roads()
	_build_canal()
	_build_blocks()
	_build_street_props()
	_build_edge_greenery()
	_flush_batches()
	_animate_rotors()


# --- grid helpers ---------------------------------------------------------

func _road_x(index: int) -> float:
	return (float(index) - float(COLS) * 0.5) * PITCH


func _road_z(index: int) -> float:
	return (float(index) - float(ROWS) * 0.5) * PITCH


func _block_x(index: int) -> float:
	return (float(index) - float(COLS - 1) * 0.5) * PITCH


func _block_z(index: int) -> float:
	return (float(index) - float(ROWS - 1) * 0.5) * PITCH


# --- ground ---------------------------------------------------------------

func _build_island() -> void:
	var tiles := int(round(ISLAND / TILE))
	for ix in range(tiles):
		for iz in range(tiles):
			var x := -HALF_ISLAND + TILE * (float(ix) + 0.5)
			var z := -HALF_ISLAND + TILE * (float(iz) + 0.5)
			if z < CANAL_SOUTH + 0.01:
				continue
			var variant := (ix * 7 + iz * 13) % 5
			var key := "cidade/terreno/grama"
			if variant == 1:
				key = "cidade/terreno/grama#dark"
			elif variant == 3:
				key = "cidade/terreno/grama#light"
			_place(key, Vector3(x, 0.0, z), 0.0, KIT)

	# Solid warm earth/soil skirt so the diorama reads as a physical miniature slab.
	_slab("DioramaEarth", Vector3(0.0, -1.65, 6.4), Vector3(ISLAND, 2.7, ISLAND - 12.8),
			EARTH_COLOR)
	_slab("DioramaBase", Vector3(0.0, -4.3, 0.0), Vector3(ISLAND + 0.2, 2.6, ISLAND + 0.2),
			EARTH_DARK)
	_slab("CanalBed", Vector3(0.0, -2.0, CANAL_Z), Vector3(ISLAND, 2.0, CANAL_HALF * 2.0),
			CANAL_BED_COLOR)


func _load_textures() -> void:
	_tex_grass = load("res://assets/textures/grass_detail.png") as Texture2D
	_tex_asphalt = load("res://assets/textures/asphalt_detail.png") as Texture2D
	_tex_concrete = load("res://assets/textures/concrete_detail.png") as Texture2D
	_tex_plaster = load("res://assets/textures/plaster_detail.png") as Texture2D
	_tex_soil = load("res://assets/textures/soil_detail.png") as Texture2D


func set_storm_wetness(amount: float) -> void:
	var w := clampf(amount, 0.0, 1.0)
	var dry_col := Color("#262a2f")
	var wet_col := Color("#171b20")
	var col := dry_col.lerp(wet_col, w)
	var rough := lerpf(0.92, 0.32, w)
	for mat in _asphalt_materials:
		if mat != null:
			mat.albedo_color = col
			mat.roughness = rough
	for wmat in _window_materials:
		if wmat != null:
			wmat.emission_enabled = w > 0.15
			wmat.emission = Color("#ffd584")
			wmat.emission_energy_multiplier = w * 0.55


func _slab(node_name: String, spot: Vector3, box_size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	var mat := _flat(color)
	if node_name.begins_with("Diorama") and _tex_soil != null:
		_apply_triplanar(mat, _tex_soil, 0.16)
	elif (node_name.begins_with("Promenade") or node_name.begins_with("Canal")) and _tex_concrete != null:
		_apply_triplanar(mat, _tex_concrete, 0.22)
	instance.material_override = mat
	instance.position = spot
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(instance)
	return instance


func _apply_triplanar(material: StandardMaterial3D, tex: Texture2D, scale: float) -> void:
	if tex == null:
		return
	material.albedo_texture = tex
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3(scale, scale, scale)


func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	return material


# --- roads ----------------------------------------------------------------

func _build_roads() -> void:
	for ix in range(COLS + 1):
		for iz in range(ROWS + 1):
			var pos := Vector3(_x_lines[ix], 0.0, _z_lines[iz])
			var tile := "cidade/ruas/asfalto_cruzamento"
			var yaw := 0.0
			if ix == 0 and iz == 0:
				tile = "cidade/ruas/asfalto_curva"
				yaw = PI
			elif ix == COLS and iz == 0:
				tile = "cidade/ruas/asfalto_curva"
				yaw = PI * 0.5
			elif ix == 0 and iz == ROWS:
				tile = "cidade/ruas/asfalto_curva"
				yaw = -PI * 0.5
			elif ix == COLS and iz == ROWS:
				tile = "cidade/ruas/asfalto_curva"
				yaw = 0.0
			elif iz == 0 and ix == 3:
				# Bridge junction connects north across the canal bridge.
				tile = "cidade/ruas/asfalto_cruzamento"
				yaw = 0.0
			elif iz == 0:
				tile = "cidade/ruas/asfalto_t"
				yaw = PI * 0.5
			elif iz == ROWS:
				tile = "cidade/ruas/asfalto_t"
				yaw = -PI * 0.5
			elif ix == 0:
				tile = "cidade/ruas/asfalto_t"
				yaw = PI
			elif ix == COLS:
				tile = "cidade/ruas/asfalto_t"
				yaw = 0.0
			_place(tile, pos, yaw, KIT)

	# North-south streets (the kit tile connects -Z to +Z).
	for x in _x_lines:
		var steps := int(round((_z_lines[_z_lines.size() - 1] - _z_lines[0]) / TILE))
		for step in range(steps + 1):
			var z := _z_lines[0] + TILE * float(step)
			if _on_any_line(z, _z_lines):
				continue
			var tile := "cidade/ruas/asfalto_reta"
			if _near_any_line(z, _z_lines):
				tile = "cidade/ruas/asfalto_faixa_pedestre"
			_place(tile, Vector3(x, 0.0, z), 0.0, KIT)

	# East-west streets: the same tile, quarter turn.
	for z in _z_lines:
		var steps := int(round((_x_lines[_x_lines.size() - 1] - _x_lines[0]) / TILE))
		for step in range(steps + 1):
			var x := _x_lines[0] + TILE * float(step)
			if _on_any_line(x, _x_lines):
				continue
			var tile := "cidade/ruas/asfalto_reta"
			if _near_any_line(x, _x_lines):
				tile = "cidade/ruas/asfalto_faixa_pedestre"
			_place(tile, Vector3(x, 0.0, z), PI * 0.5, KIT)

	# Connector road tile linking north avenue x = _road_x(3) seamlessly to the canal bridge.
	_place("cidade/ruas/asfalto_reta", Vector3(_road_x(3), 0.0, -56.0), 0.0, KIT)


func _on_any_line(value: float, lines: Array[float]) -> bool:
	for line in lines:
		if absf(value - line) < 0.05:
			return true
	return false


func _near_any_line(value: float, lines: Array[float]) -> bool:
	for line in lines:
		if absf(value - line) < TILE * 1.1:
			return true
	return false



# --- canal ----------------------------------------------------------------

func _build_canal() -> void:
	var road_bridge_x := _road_x(3)
	var foot_bridge_x := _road_x(1)
	var bridge_gaps := [
		Vector2(foot_bridge_x - 1.4, foot_bridge_x + 1.4),
		Vector2(road_bridge_x - 3.25, road_bridge_x + 3.25),
	]
	var north_gaps := [
		Vector2(road_bridge_x - 3.25, road_bridge_x + 3.25),
	]

	# Stone embankments on both sides of the channel (cleanly split at bridge openings).
	_segmented_slab("CanalWallSouth", -0.66, CANAL_SOUTH + 0.3, 1.48, 0.6, WALL_COLOR, [])
	_segmented_slab("CanalWallNorth", -0.66, -HALF_ISLAND + 0.3, 1.48, 0.6, WALL_COLOR, north_gaps)
	_segmented_slab("CanalCoping", 0.08, CANAL_SOUTH + 0.3, 0.16, 0.9, STONE_COLOR, bridge_gaps)
	# Neat east/west canal end caps connecting embankments cleanly to the diorama edge.
	_slab("CanalEndWest", Vector3(-HALF_ISLAND + 0.3, -0.66, CANAL_Z), Vector3(0.6, 1.48, CANAL_HALF * 2.0), WALL_COLOR)
	_slab("CanalEndEast", Vector3(HALF_ISLAND - 0.3, -0.66, CANAL_Z), Vector3(0.6, 1.48, CANAL_HALF * 2.0), WALL_COLOR)

	var water := MeshInstance3D.new()
	water.name = "CanalWater"
	var plane := PlaneMesh.new()
	plane.size = Vector2(ISLAND - 0.8, CANAL_HALF * 2.0 - 0.8)
	water.mesh = plane
	water.material_override = _canal_material()
	water.position = Vector3(0.0, CANAL_WATER_Y, CANAL_Z)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

	# Promenade slab along the south bank, with perimeter railings (open at bridges).
	_segmented_slab("Promenade", 0.06, PROMENADE_Z, 0.12, 3.2, STONE_COLOR,
			[Vector2(road_bridge_x - 3.25, road_bridge_x + 3.25)])
	var rail_z := CANAL_SOUTH + 0.75
	_segmented_slab("PromenadeRail", 0.92, rail_z, 0.09, 0.12, Color("#e6dfcd"), bridge_gaps)
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.12, 0.95, 0.12)
	var posts: Array[Transform3D] = []
	var x := -HALF_ISLAND + 1.0
	while x < HALF_ISLAND:
		var in_gap := false
		for gap in bridge_gaps:
			if x >= gap.x - 0.2 and x <= gap.y + 0.2:
				in_gap = true
				break
		if not in_gap:
			posts.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.45, rail_z)))
		x += 3.2
	_multimesh("PromenadePosts", post_mesh, _flat(Color("#e6dfcd")), posts, false)

	# One road bridge over the canal, plus a pedestrian footbridge.
	for step in range(2):
		var z := CANAL_Z - CANAL_HALF + TILE * (float(step) + 0.5)
		_place("cidade/ruas/ponte", Vector3(road_bridge_x, 0.0, z), 0.0, KIT)
	_build_footbridge(foot_bridge_x)

	# Boats sit inside the real canal water (built-in agua pads stripped in _flush_batches).
	_place("cidade/beira_rio/canoa", Vector3(-22.0, CANAL_WATER_Y - 0.05, CANAL_Z - 1.2), 0.5, KIT)
	_place("cidade/beira_rio/barco_pesca", Vector3(26.0, CANAL_WATER_Y - 0.04, CANAL_Z + 1.8), -1.1, KIT)
	_place("cidade/beira_rio/canoa", Vector3(46.0, CANAL_WATER_Y - 0.05, CANAL_Z - 2.2), 2.2, KIT)
	_place("cidade/beira_rio/trapiche", Vector3(52.0, -0.30, CANAL_SOUTH - 1.8), 0.0, KIT)
	_place("cidade/beira_rio/garca", Vector3(-6.0, 0.14, CANAL_SOUTH + 0.9), 0.9, KIT)

	var tree_x := -HALF_ISLAND + 5.0
	var flip := false
	while tree_x < HALF_ISLAND - 4.0:
		if absf(tree_x - foot_bridge_x) > 4.2 and absf(tree_x - road_bridge_x) > 5.8:
			_place(_tree_model(flip), Vector3(tree_x, 0.0, PROMENADE_Z - 1.15),
					_rng.randf_range(0.0, TAU), KIT * _rng.randf_range(0.82, 0.98))
		if absf(tree_x - _road_x(2)) > 6.0 and absf(tree_x - _road_x(4)) > 6.0 and absf(tree_x - road_bridge_x) > 5.5:
			_place("cidade/mobiliario/poste_luz", Vector3(tree_x, 0.0, PROMENADE_Z + 1.2),
					PI, KIT)
		flip = not flip
		tree_x += 6.4


func _segmented_slab(node_name: String, y: float, z: float, height: float, depth: float,
		color: Color, gaps: Array) -> void:
	var sorted := gaps.duplicate()
	sorted.sort_custom(func(a, b): return a.x < b.x)
	var cursor := -HALF_ISLAND
	var idx := 0
	for gap in sorted:
		var g: Vector2 = gap
		if g.x > cursor + 0.1:
			var w := g.x - cursor
			_slab("%s_%d" % [node_name, idx], Vector3(cursor + w * 0.5, y, z),
					Vector3(w, height, depth), color)
			idx += 1
		cursor = maxf(cursor, g.y)
	if HALF_ISLAND > cursor + 0.1:
		var w := HALF_ISLAND - cursor
		_slab("%s_%d" % [node_name, idx], Vector3(cursor + w * 0.5, y, z),
				Vector3(w, height, depth), color)


func _build_footbridge(x: float) -> void:
	var deck := BoxMesh.new()
	deck.size = Vector3(2.6, 0.28, CANAL_HALF * 2.0 + 1.4)
	var instance := MeshInstance3D.new()
	instance.name = "Footbridge"
	instance.mesh = deck
	instance.material_override = _flat(Color("#c9a06a"))
	instance.position = Vector3(x, 0.35, CANAL_Z)
	add_child(instance)
	for side in [-1.0, 1.0]:
		_slab("FootbridgeRail", Vector3(x + side * 1.25, 0.9, CANAL_Z),
				Vector3(0.12, 0.9, CANAL_HALF * 2.0 + 1.2), Color("#a9825a"))


func _canal_material() -> Material:
	var path := "res://assets/shaders/canal_water.gdshader"
	if ResourceLoader.exists(path):
		var shader := load(path) as Shader
		if shader != null:
			var material := ShaderMaterial.new()
			material.shader = shader
			return material
	var fallback := StandardMaterial3D.new()
	fallback.albedo_color = Color("#2fb6c9")
	fallback.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return fallback


# --- districts ------------------------------------------------------------

func _build_blocks() -> void:
	# North row (z = -38.4): park, homes, bus terminal, civic plaza, school.
	_build_park(Vector3(_block_x(0), 0.0, _block_z(0)))
	_build_residential(Vector3(_block_x(1), 0.0, _block_z(0)), 0)
	_build_transport_hub(Vector3(_block_x(2), 0.0, _block_z(0)))
	_build_civic_center(Vector3(_block_x(3), 0.0, _block_z(0)))
	_build_school(Vector3(_block_x(4), 0.0, _block_z(0)))

	# Middle row: hospital, bazaar, apartments, homes, fire station.
	_build_hospital(Vector3(_block_x(0), 0.0, _block_z(1)))
	_build_market(Vector3(_block_x(1), 0.0, _block_z(1)))
	_build_residential(Vector3(_block_x(2), 0.0, _block_z(1)), 1)
	_build_residential(Vector3(_block_x(3), 0.0, _block_z(1)), 2)
	_build_fire_station(Vector3(_block_x(4), 0.0, _block_z(1)))

	# South-middle row: homes, shops, garden square, homes, utilities.
	_build_residential(Vector3(_block_x(0), 0.0, _block_z(2)), 3)
	_build_commercial(Vector3(_block_x(1), 0.0, _block_z(2)), false)
	_build_garden_square(Vector3(_block_x(2), 0.0, _block_z(2)))
	_build_residential(Vector3(_block_x(3), 0.0, _block_z(2)), 4)
	_build_utilities(Vector3(_block_x(4), 0.0, _block_z(2)))

	# South row: homes, solar farm, mall, relief shelter, wind park.
	_build_residential(Vector3(_block_x(0), 0.0, _block_z(3)), 5)
	_build_solar_farm(Vector3(_block_x(1), 0.0, _block_z(3)))
	_build_commercial(Vector3(_block_x(2), 0.0, _block_z(3)), true)
	_build_shelter(Vector3(_block_x(3), 0.0, _block_z(3)))
	_build_wind_park(Vector3(_block_x(4), 0.0, _block_z(3)))


func _build_residential(center: Vector3, pattern: int) -> void:
	var offsets: Array[Vector2] = [Vector2(-5.8, -5.8), Vector2(5.8, -5.8),
		Vector2(-5.8, 5.8), Vector2(5.8, 5.8)]

	for idx in range(offsets.size()):
		var offset := offsets[idx]
		var model := RESIDENTIAL_MODELS[_rng.randi_range(0, RESIDENTIAL_MODELS.size() - 1)]
		if (pattern + idx) % 3 == 1:
			model = "cidade/residencial/predio_apartamentos"
		elif (pattern + idx) % 5 == 0:
			model = "cidade/comercial/predio_misto"
		var yaw := _facing_yaw(offset)
		_place(model, center + Vector3(offset.x, 0.0, offset.y), yaw, BLDG_KIT)
		if _rng.randf() < 0.55:
			_place("cidade/mobiliario/lixeira", center + Vector3(offset.x * 0.72, 0.0,
					offset.y * 0.72), _rng.randf_range(0.0, TAU), KIT)

	# Mid-block infill for denser Indian neighborhood clusters.
	match pattern % 3:
		0:
			_place("cidade/residencial/predio_alto", center + Vector3(0.0, 0.0, -4.4), 0.0, BLDG_KIT)
			_place("cidade/mobiliario/parquinho", center + Vector3(0.0, 0.0, 3.6), 0.0, KIT)
		1:
			_place("cidade/residencial/predio_apartamentos", center + Vector3(-5.8, 0.0, 0.0), PI * 0.5, BLDG_KIT)
			_place("cidade/mobiliario/quiosque", center + Vector3(1.5, 0.0, 0.5), 0.2, BLDG_KIT)
			_place("cidade/mobiliario/banco_praca", center + Vector3(0.0, 0.0, 3.2), 0.0, KIT)
		_:
			_place("cidade/residencial/predio_alto", center + Vector3(5.8, 0.0, 0.0), -PI * 0.5, BLDG_KIT)
			_place("cidade/mobiliario/quiosque", center + Vector3(-1.4, 0.0, 0.0), 0.4, BLDG_KIT)
			_place(_tree_model(true), center + Vector3(-2.6, 0.0, 3.2), 0.3, KIT)

	if _rng.randf() < 0.7:
		_place(_tree_model(true), center + Vector3(_rng.randf_range(-3.0, 3.0),
				0.0, _rng.randf_range(-3.0, 3.0)), _rng.randf_range(0.0, TAU), KIT)


## Lush green border strictly inside the diorama bounds.
func _build_edge_greenery() -> void:
	var x := -HALF_ISLAND + 4.5
	while x < HALF_ISLAND - 4.0:
		for row in range(2):
			var z := 57.5 + float(row) * 5.0 + _rng.randf_range(-0.8, 0.8)
			_place(_tree_model(true), Vector3(x, 0.0, z), _rng.randf_range(0.0, TAU),
					KIT * _rng.randf_range(0.85, 1.1))
		x += 7.4

	for side in [-1.0, 1.0]:
		var z := -46.0
		while z < 50.0:
			_place(_tree_model(true), Vector3(side * (HALF_ISLAND - 2.6), 0.0, z),
					_rng.randf_range(0.0, TAU), KIT * _rng.randf_range(0.8, 1.0))
			z += 8.4

	for step in range(9):
		var spot := Vector3(-32.0 + float(step) * 8.0, 0.0, 64.0)
		_place("cidade/mobiliario/banco_praca", spot, 0.0, KIT)
		_place("cidade/mobiliario/poste_luz", spot + Vector3(3.0, 0.0, 1.6), PI, KIT)


func _facing_yaw(offset: Vector2) -> float:
	if absf(offset.x) >= absf(offset.y):
		return PI * 0.5 if offset.x > 0.0 else -PI * 0.5
	return 0.0 if offset.y < 0.0 else PI


func _tree_model(flip: bool) -> String:
	var green_models: Array[String] = [
		"cidade/vegetacao/araucaria",
		"cidade/vegetacao/araucaria",
		"cidade/vegetacao/buriti",
		"cidade/vegetacao/arbustos",
		"cidade/terreno/arvores_mata",
	]
	if flip and _rng.randf() < 0.07:
		return "cidade/vegetacao/ipe_amarelo"
	return green_models[_rng.randi_range(0, green_models.size() - 1)]


func _scatter_trees(center: Vector3, half: float, count: int) -> void:
	for _i in range(count):
		var spot := center + Vector3(_rng.randf_range(-half, half), 0.0, _rng.randf_range(-half, half))
		_place(_tree_model(true), spot, _rng.randf_range(0.0, TAU),
				KIT * _rng.randf_range(0.85, 1.08))


func _build_park(center: Vector3) -> void:
	_place("cidade/parques/parque_linear", center, 0.0, KIT)
	_place("cidade/mobiliario/parquinho", center + Vector3(-4.2, 0.0, 5.6), 0.2, KIT)
	_place("cidade/mobiliario/banco_praca", center + Vector3(2.6, 0.0, 5.4), 0.0, KIT)
	_place("cidade/mobiliario/banco_praca", center + Vector3(-2.4, 0.0, 3.9), PI, KIT)
	_place("cidade/mobiliario/quiosque", center + Vector3(5.6, 0.0, 5.2), -0.4, KIT)


func _build_garden_square(center: Vector3) -> void:
	for step in [-3, -1, 1, 3]:
		_place("cidade/ruas/praca", center + Vector3(float(step) * 3.2, 0.0, 0.0), 0.0, KIT)
	for dz in [-6.4, 6.4]:
		for dx in [-6.4, 0.0, 6.4]:
			_place("cidade/ruas/praca", center + Vector3(dx, 0.0, dz), 0.0, KIT)
	_place("cidade/publicos/monumento", center + Vector3(0.0, 0.0, -6.4), PI, KIT)
	_place("cidade/mobiliario/banco_praca", center + Vector3(-4.4, 0.0, 2.0), 0.7, KIT)
	_place("cidade/mobiliario/banco_praca", center + Vector3(4.4, 0.0, 2.0), -0.7, KIT)
	_scatter_trees(center, 8.2, 4)


func _build_civic_center(center: Vector3) -> void:
	_place("cidade/publicos/prefeitura", center + Vector3(0.0, 0.0, -1.6), PI, HERO_KIT)
	for dx in [-6.4, 0.0, 6.4]:
		_place("cidade/ruas/calcada", center + Vector3(dx, 0.0, 6.4), 0.0, KIT)
	_flagpole(center + Vector3(-5.4, 0.0, 6.2), Color("#d97724"))
	_flagpole(center + Vector3(5.4, 0.0, 6.2), Color("#267338"))
	_place("cidade/mobiliario/vaso_planta", center + Vector3(-2.4, 0.0, 5.2), 0.0, KIT)
	_place("cidade/mobiliario/vaso_planta", center + Vector3(2.4, 0.0, 5.2), 0.0, KIT)
	_place("cidade/mobiliario/semaforo", center + Vector3(8.8, 0.0, 9.2), PI * 0.5, KIT)


func _build_school(center: Vector3) -> void:
	_place("cidade/publicos/escola", center + Vector3(0.0, 0.0, -2.0), PI, HERO_KIT)
	_slab("Court", center + Vector3(4.6, 0.1, 6.2), Vector3(7.0, 0.14, 5.4),
			Color("#3b6b4c"))
	for dx in [-3.0, 3.0]:
		_slab("CourtLine", center + Vector3(4.6 + dx, 0.19, 6.2),
				Vector3(0.1, 0.03, 5.4), Color("#cfcac0"))
	_slab("CourtLine", center + Vector3(4.6, 0.19, 6.2), Vector3(7.0, 0.03, 0.1),
			Color("#cfcac0"))
	_flagpole(center + Vector3(-7.4, 0.0, 6.4), Color("#d97724"))
	_place("cidade/mobiliario/parquinho", center + Vector3(-4.4, 0.0, 6.4), 0.0, KIT)


func _build_hospital(center: Vector3) -> void:
	_place("cidade/publicos/hospital", center + Vector3(0.0, 0.0, -1.6), PI, HERO_KIT)
	for dx in [-3.2, 3.2]:
		_place("cidade/ruas/calcada", center + Vector3(dx, 0.0, 6.2), 0.0, KIT)
	_place("cidade/veiculos/ambulancia", center + Vector3(-5.6, 0.0, 6.6), PI * 0.5, KIT)
	_place("cidade/mobiliario/ponto_onibus", center + Vector3(6.4, 0.0, 8.4), PI, KIT)
	_scatter_trees(center + Vector3(0.0, 0.0, 7.0), 8.0, 2)


func _build_fire_station(center: Vector3) -> void:
	_place("cidade/publicos/bombeiros", center + Vector3(-3.4, 0.0, -4.0), 0.0, BLDG_KIT)
	_place("cidade/ruas/estacionamento", center + Vector3(2.6, 0.0, 4.2), 0.0, KIT)
	_place("cidade/veiculos/caminhao_bombeiros", center + Vector3(2.0, 0.0, 4.6),
			PI * 0.5, KIT)
	_place("cidade/mobiliario/hidrante", center + Vector3(-7.8, 0.0, 2.0), 0.0, KIT)
	_place("cidade/mobiliario/hidrante", center + Vector3(7.8, 0.0, -1.0), 0.0, KIT)
	_scatter_trees(center + Vector3(0.0, 0.0, 7.6), 7.5, 2)


func _build_transport_hub(center: Vector3) -> void:
	_place("cidade/transporte/rodoviaria", center + Vector3(0.0, 0.0, -2.4), PI, HERO_KIT)
	_place("cidade/ruas/estacionamento", center + Vector3(-4.6, 0.0, 6.0), 0.0, KIT)
	_place("cidade/veiculos/onibus", center + Vector3(-5.0, 0.0, 5.6), PI * 0.5, KIT)
	_place("cidade/veiculos/onibus", center + Vector3(4.6, 0.0, 5.6), PI * 0.5, KIT)
	_place("cidade/mobiliario/ponto_onibus", center + Vector3(0.0, 0.0, 8.6), 0.0, KIT)
	_place("cidade/mobiliario/semaforo", center + Vector3(-8.6, 0.0, 8.4), 0.0, KIT)


func _build_market(center: Vector3) -> void:
	_place("cidade/comercial/feira_livre", center + Vector3(-1.2, 0.0, -1.8), PI, HERO_KIT)
	_place("cidade/comercial/mercado", center + Vector3(6.2, 0.0, 5.8), -PI * 0.5, BLDG_KIT)
	_place("cidade/mobiliario/quiosque", center + Vector3(-6.4, 0.0, 6.2), 0.3, BLDG_KIT)
	_place("cidade/mobiliario/quiosque", center + Vector3(-2.8, 0.0, 7.4), -0.5, BLDG_KIT)
	_place("cidade/veiculos/caminhao", center + Vector3(2.6, 0.0, 7.0), PI * 0.5, KIT)
	_place("cidade/veiculos/taxi", center + Vector3(-7.4, 0.0, 2.0), PI, KIT)
	_scatter_trees(center + Vector3(4.0, 0.0, 8.0), 4.0, 2)


func _build_commercial(center: Vector3, mall: bool) -> void:
	if mall:
		_place("cidade/comercial/shopping", center + Vector3(0.0, 0.0, -2.0), PI, HERO_KIT)
		_place("cidade/ruas/estacionamento", center + Vector3(-4.8, 0.0, 6.0), 0.0, KIT)
		for dx in [-6.6, -3.0]:
			_place("cidade/veiculos/carro", center + Vector3(dx, 0.0, 5.4), PI * 0.5, KIT)
		_place("cidade/veiculos/carro_eletrico", center + Vector3(-6.6, 0.0, 7.4),
				PI * 0.5, KIT)
		_place("cidade/comercial/posto_recarga", center + Vector3(6.6, 0.0, 6.4), 0.0, BLDG_KIT)
	else:
		_place("cidade/comercial/escritorio", center + Vector3(-5.2, 0.0, -4.8), 0.0, BLDG_KIT)
		_place("cidade/comercial/loja_esquina", center + Vector3(3.6, 0.0, -4.0),
				-PI * 0.5, BLDG_KIT)
		_place("cidade/comercial/banco", center + Vector3(-5.4, 0.0, 4.4), PI, BLDG_KIT)
		_place("cidade/comercial/restaurante", center + Vector3(4.2, 0.0, 4.4), PI, BLDG_KIT)
		_place("cidade/veiculos/taxi", center + Vector3(0.8, 0.0, 8.4), PI * 0.5, KIT)
		_place("cidade/mobiliario/vaso_planta", center + Vector3(-1.0, 0.0, 2.2), 0.0, KIT)
		_place("cidade/mobiliario/lixeira", center + Vector3(1.2, 0.0, 2.2), 0.0, KIT)


func _build_solar_farm(center: Vector3) -> void:
	_place("cidade/energia/usina_solar", center, 0.0, KIT)


func _build_wind_park(center: Vector3) -> void:
	var packed := ModelLibrary.scene("cidade/energia/parque_eolico")
	if packed == null:
		_scatter_trees(center, 7.0, 5)
		return
	var node := packed.instantiate() as Node3D
	if node == null:
		return
	node.position = center
	node.scale = Vector3.ONE * KIT
	add_child(node)
	_tune_node_materials(node)
	for child in node.get_children():
		if String(child.name).begins_with("pas_"):
			_rotors.append(child as Node3D)
	_scatter_trees(center + Vector3(0.0, 0.0, 8.0), 6.5, 2)


func _tune_node_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var m := (node as MeshInstance3D).mesh
		if m != null:
			_tune_shared_materials(m)
	for child in node.get_children():
		_tune_node_materials(child)


func _build_utilities(center: Vector3) -> void:
	_place("cidade/agua/caixa_dagua", center + Vector3(-5.4, 0.0, -4.4), 0.0, KIT)
	_place("cidade/agua/reservatorio", center + Vector3(3.6, 0.0, -5.0), PI * 0.5, KIT)
	_place("cidade/energia/torre_celular", center + Vector3(5.6, 0.0, 4.2), 0.0, KIT)
	_place("cidade/agua/bomba_agua", center + Vector3(-4.6, 0.0, 4.6), PI, KIT)
	_place("cidade/mobiliario/cisterna", center + Vector3(0.6, 0.0, 6.4), 0.3, KIT)
	_scatter_trees(center + Vector3(0.0, 0.0, 6.0), 7.0, 2)


func _build_shelter(center: Vector3) -> void:
	_place("cidade/industrial/galpao", center + Vector3(0.0, 0.0, -3.4), PI, KIT)
	_place("cidade/mobiliario/quiosque", center + Vector3(-6.4, 0.0, 5.4), 0.0, KIT)
	_place("cidade/mobiliario/quiosque", center + Vector3(6.4, 0.0, 5.4), 0.0, KIT)
	_slab("ShelterTentA", center + Vector3(-3.0, 1.1, 6.6), Vector3(3.2, 2.2, 3.2),
			Color("#efe7d2"))
	_slab("ShelterTentARoof", center + Vector3(-3.0, 2.3, 6.6), Vector3(3.6, 0.22, 3.6),
			Color("#d2603c"))
	_slab("ShelterTentB", center + Vector3(3.0, 1.1, 6.6), Vector3(3.2, 2.2, 3.2),
			Color("#efe7d2"))
	_slab("ShelterTentBRoof", center + Vector3(3.0, 2.3, 6.6), Vector3(3.6, 0.22, 3.6),
			Color("#d2603c"))
	_slab("ShelterCrossA", center + Vector3(0.0, 3.2, 8.0), Vector3(2.2, 0.7, 0.2),
			Color("#e03b3b"))
	_slab("ShelterCrossB", center + Vector3(0.0, 3.2, 8.0), Vector3(0.7, 2.2, 0.2),
			Color("#e03b3b"))
	_flagpole(center + Vector3(-7.6, 0.0, 8.2), Color("#3b9a68"))


func _flagpole(base: Vector3, cloth: Color) -> void:
	_slab("FlagPole", base + Vector3(0.0, 3.0, 0.0), Vector3(0.16, 6.0, 0.16),
			Color("#e8e6df"))
	_slab("Flag", base + Vector3(0.62, 5.3, 0.0), Vector3(1.2, 0.75, 0.06), cloth)


# --- street props ---------------------------------------------------------

func _build_street_props() -> void:
	# Street lights along block sidewalk edges (never inside road lanes).
	for i in range(COLS):
		for j in range(ROWS):
			var center := Vector3(_block_x(i), 0.0, _block_z(j))
			var corner := BLOCK * 0.5 + 0.55
			for side in [-1.0, 1.0]:
				_place("cidade/mobiliario/poste_luz", center + Vector3(corner, 0.0,
						side * (BLOCK * 0.5 - 3.2)), PI * 0.5, KIT)
				_place("cidade/mobiliario/poste_luz", center + Vector3(-corner, 0.0,
						side * (BLOCK * 0.5 - 3.2)), -PI * 0.5, KIT)

	# Traffic lights and hydrants at interior junctions (on sidewalk corners).
	for i in [1, 3]:
		for j in [1, 2]:
			var junction := Vector3(_road_x(i), 0.0, _road_z(j))
			_place("cidade/mobiliario/semaforo", junction + Vector3(3.8, 0.0, 3.8),
					PI * 0.5, KIT)
			_place("cidade/mobiliario/semaforo", junction + Vector3(-3.8, 0.0, -3.8),
					-PI * 0.5, KIT)
			_place("cidade/mobiliario/hidrante", junction + Vector3(-4.0, 0.0, 4.0), 0.0, KIT)

	# Boulevard trees tucked neatly inside block borders, clear of sidewalks and roads.
	for x in _x_lines:
		var z := -44.8
		var flip := _rng.randf() < 0.5
		while z < 48.0:
			if not _near_any_line(z, _z_lines):
				var side := 3.7 if flip else -3.7
				var tx := x + side
				if absf(tx) < HALF_ISLAND - 2.0:
					_place(_tree_model(true), Vector3(tx, 0.0, z),
							_rng.randf_range(0.0, TAU), KIT * _rng.randf_range(0.75, 0.92))
				flip = not flip
			z += 12.8
	for z in _z_lines:
		var x := -57.6
		var flip := _rng.randf() < 0.5
		while x < 60.0:
			if not _near_any_line(x, _x_lines):
				var side := 3.7 if flip else -3.7
				var tz := z + side
				if tz > CANAL_SOUTH + 2.5 and tz < HALF_ISLAND - 2.0:
					_place(_tree_model(true), Vector3(x, 0.0, tz),
							_rng.randf_range(0.0, TAU), KIT * _rng.randf_range(0.75, 0.92))
				flip = not flip
			x += 12.8


# --- batching -------------------------------------------------------------

func _place(model_path: String, spot: Vector3, yaw: float = 0.0,
		model_scale: float = KIT) -> void:
	if not _batch.has(model_path):
		_batch[model_path] = []
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * model_scale)
	(_batch[model_path] as Array).append(Transform3D(basis, spot))


func _flush_batches() -> void:
	for batch_key in _batch.keys():
		var key_str := String(batch_key)
		var parts := key_str.split("#")
		var model_path := parts[0]
		var variant := parts[1] if parts.size() > 1 else ""
		var transforms: Array = _batch[batch_key]
		var mesh := ModelLibrary.mesh(model_path)
		if mesh == null:
			push_warning("Missing model: " + model_path)
			continue

		if model_path in ["cidade/beira_rio/canoa", "cidade/beira_rio/barco_pesca",
				"cidade/beira_rio/trapiche", "cidade/ruas/ponte"]:
			mesh = _strip_water_pad(mesh)
		elif variant != "":
			mesh = mesh.duplicate(true) as Mesh

		_tune_shared_materials(mesh, variant)
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = transforms.size()
		for i in range(transforms.size()):
			multimesh.set_instance_transform(i, transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.name = "Batch_" + key_str.replace("cidade/", "").replace("/", "_").replace("#", "_")
		instance.multimesh = multimesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(instance)
	_batch.clear()


func _strip_water_pad(source: Mesh) -> ArrayMesh:
	var clean := ArrayMesh.new()
	for s in range(source.get_surface_count()):
		var mat := source.surface_get_material(s)
		if mat != null and mat.resource_name == "agua":
			continue
		var arrays := source.surface_get_arrays(s)
		var prim := Mesh.PRIMITIVE_TRIANGLES
		if source is ArrayMesh:
			prim = (source as ArrayMesh).surface_get_primitive_type(s)
		clean.add_surface_from_arrays(prim, arrays)
		clean.surface_set_material(clean.get_surface_count() - 1, mat)
	return clean


func _tune_shared_materials(mesh: Mesh, grass_variant: String = "") -> void:
	var grass_color := GRASS_MAIN
	if grass_variant == "dark":
		grass_color = GRASS_DARK
	elif grass_variant == "light":
		grass_color = GRASS_LIGHT

	for index in range(mesh.get_surface_count()):
		var material := mesh.surface_get_material(index) as StandardMaterial3D
		if material == null:
			continue
		material.metallic = 0.0
		match material.resource_name:
			"grama":
				material.albedo_color = grass_color
				material.roughness = 0.95
				_apply_triplanar(material, _tex_grass, 0.24)
			"terra":
				material.albedo_color = EARTH_COLOR
				material.roughness = 0.95
				_apply_triplanar(material, _tex_soil, 0.22)
			"asfalto":
				material.albedo_color = Color("#262a2f")
				material.roughness = 0.92
				_apply_triplanar(material, _tex_asphalt, 0.30)
				if not _asphalt_materials.has(material):
					_asphalt_materials.append(material)
			"piso":
				material.albedo_color = Color("#a8a194")
				material.roughness = 0.92
				_apply_triplanar(material, _tex_concrete, 0.28)
			"concreto":
				material.albedo_color = Color("#b6afa2")
				material.roughness = 0.90
				_apply_triplanar(material, _tex_concrete, 0.28)
			"concreto_escuro":
				material.albedo_color = Color("#7c776e")
				material.roughness = 0.92
			"parede":
				material.albedo_color = Color("#cfc5b4")
				material.roughness = 0.88
				_apply_triplanar(material, _tex_plaster, 0.26)
			"creme":
				material.albedo_color = Color("#c8bea9")
				material.roughness = 0.88
				_apply_triplanar(material, _tex_plaster, 0.26)
			"telhado_vermelho", "vermelho":
				material.albedo_color = Color("#9c573f")
				material.roughness = 0.86
			"telhado_azul", "azul":
				material.albedo_color = Color("#496f72")
				material.roughness = 0.86
			"rosa", "flor_rosa":
				material.albedo_color = Color("#a97369")
				material.roughness = 0.88
			"areia", "bege":
				material.albedo_color = Color("#bda076")
				material.roughness = 0.90
			"cinza":
				material.albedo_color = Color("#84827d")
				material.roughness = 0.88
			"metal":
				material.albedo_color = Color("#84827d")
				material.metallic = 0.35
				material.roughness = 0.55
			"vidro", "vidro_escuro":
				material.roughness = 0.18
				if not _window_materials.has(material):
					_window_materials.append(material)
			"amarelo":
				material.albedo_color = Color("#c99c2c")
				material.roughness = 0.80
				material.emission_enabled = false
			"verde":
				material.albedo_color = Color("#42673a")
				material.roughness = 0.92
			"verde_escuro", "verde_garrafa":
				material.albedo_color = Color("#34542c")
				material.roughness = 0.92
			"folha":
				material.albedo_color = Color("#587a45")
				material.roughness = 0.92
			"flor_amarela":
				material.albedo_color = Color("#b89135")
				material.roughness = 0.86
			"madeira_escura", "marrom":
				material.albedo_color = Color("#5c4332")
				material.roughness = 0.92


func _multimesh(node_name: String, mesh: Mesh, material: Material,
		transforms: Array[Transform3D], shadows: bool) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in range(transforms.size()):
		multimesh.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	if material != null:
		instance.material_override = material
	if shadows:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	else:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _animate_rotors() -> void:
	for rotor in _rotors:
		var spin := rotor.create_tween()
		spin.set_loops()
		spin.tween_property(rotor, "rotation:z", TAU, 7.0).from(0.0)
