extends Node3D
class_name Traffic

## Ambient traffic: vehicles drive strictly along the RoadNetwork centerline
## waypoint graph at ROAD_Y, stopping before closed barriers / flooded roads
## or rerouting onto open streets. Never crosses lawns or buildings.

const KIT: float = 3.2

const VEHICLES: Array[String] = [
	"cidade/veiculos/carro",
	"cidade/veiculos/taxi",
	"cidade/veiculos/carro_eletrico",
	"cidade/veiculos/caminhao",
	"cidade/veiculos/onibus",
	"cidade/veiculos/carro",
	"cidade/veiculos/caminhao_pipa",
	"cidade/veiculos/carro_eletrico",
]

const SPAWN_NODES: Array[String] = [
	"G_0_1", "G_1_0", "G_2_2", "G_3_1",
	"G_4_2", "G_1_3", "G_3_3", "G_5_2",
]

var _vehicles: Array[Dictionary] = []
var _flood: float = -0.9
var _zone_manager: ZoneManager = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	RoadNetwork.ensure_built()
	_rng.seed = 771
	_zone_manager = get_node_or_null("../ZoneManager") as ZoneManager
	for index in range(VEHICLES.size()):
		var start_id: String = SPAWN_NODES[index % SPAWN_NODES.size()]
		var speed := _rng.randf_range(5.8, 8.6)
		_spawn(index, String(VEHICLES[index]), start_id, speed)


func set_zone_manager(zm: ZoneManager) -> void:
	_zone_manager = zm


func set_flood_level(level: float) -> void:
	_flood = level


func _spawn(index: int, model_path: String, start_id: String, speed: float) -> void:
	var packed := ModelLibrary.scene(model_path)
	if packed == null:
		return
	var node := packed.instantiate() as Node3D
	if node == null:
		return
	node.name = "Traffic_%02d" % (index + 1)
	node.scale = Vector3.ONE * KIT
	add_child(node)

	var nbs := RoadNetwork.neighbors(start_id)
	var next_id := nbs[_rng.randi_range(0, nbs.size() - 1)] if not nbs.is_empty() else start_id
	var start_pos := RoadNetwork.node_pos(start_id)
	var next_pos := RoadNetwork.node_pos(next_id)
	var t := _rng.randf_range(0.1, 0.7)
	node.position = start_pos.lerp(next_pos, t)
	var dir := next_pos - start_pos
	dir.y = 0.0
	if dir.length_squared() > 0.001:
		node.rotation.y = atan2(dir.x, dir.z)

	_vehicles.append({
		"node": node,
		"prev_id": start_id,
		"curr_id": start_id,
		"next_id": next_id,
		"speed": speed,
	})


func _is_node_blocked(node_id: String) -> bool:
	if _zone_manager == null:
		return false
	var zid := RoadNetwork.node_zone_id(node_id)
	if zid == "":
		return false
	var zone = _zone_manager.get_zone(zid)
	if zone == null:
		return false
	return bool(zone.closed_road) or float(zone.water_depth) > 0.25


func _pick_next_node(curr_id: String, prev_id: String) -> String:
	var nbs := RoadNetwork.neighbors(curr_id)
	var open_forward: Array[String] = []
	var open_any: Array[String] = []
	for nb in nbs:
		if nb == "BRIDGE_N":
			continue
		if _is_node_blocked(nb):
			continue
		open_any.append(nb)
		if nb != prev_id:
			open_forward.append(nb)
	if not open_forward.is_empty():
		return open_forward[_rng.randi_range(0, open_forward.size() - 1)]
	if not open_any.is_empty():
		return open_any[_rng.randi_range(0, open_any.size() - 1)]
	return curr_id


func _process(delta: float) -> void:
	var street_flooded := _flood > 0.22
	for vehicle in _vehicles:
		var node: Node3D = vehicle["node"]
		if node == null or street_flooded:
			continue

		var curr_id := String(vehicle["curr_id"])
		var next_id := String(vehicle["next_id"])
		if next_id == curr_id:
			next_id = _pick_next_node(curr_id, String(vehicle["prev_id"]))
			vehicle["next_id"] = next_id
			if next_id == curr_id:
				continue

		var target := RoadNetwork.node_pos(next_id)
		var direction := target - node.position
		direction.y = 0.0
		var dist := direction.length()

		# If the upcoming node is closed/flooded, stop cleanly before the barrier.
		if _is_node_blocked(next_id):
			if dist <= RoadNetwork.BARRIER_STOP_DIST + 0.6:
				# If still close to curr_id, try rerouting from curr_id instead of sitting stuck.
				var curr_dist := node.position.distance_to(RoadNetwork.node_pos(curr_id))
				if curr_dist < 1.2:
					var alt := _pick_next_node(curr_id, next_id)
					if alt != curr_id and alt != next_id:
						vehicle["next_id"] = alt
				continue

		if dist < 0.45:
			node.position = target
			vehicle["prev_id"] = curr_id
			vehicle["curr_id"] = next_id
			vehicle["next_id"] = _pick_next_node(next_id, curr_id)
			continue

		var speed: float = float(vehicle["speed"])
		node.position += direction.normalized() * minf(speed * delta, dist)
		node.position.y = RoadNetwork.ROAD_Y
		node.rotation.y = atan2(direction.x, direction.z)
