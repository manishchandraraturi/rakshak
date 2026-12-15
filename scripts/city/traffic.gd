extends Node3D
class_name Traffic

## Ambient traffic: vehicles drive strictly in right-hand lanes along the
## RoadNetwork waypoint graph at ROAD_Y, rounding intersections via smooth
## Bezier arcs and stopping before closed barriers or flooded roads.
## All GLB vehicle models face -Z forward, so rotation.y = atan2(-dx, -dz).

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
var _sim_speed: float = 1.0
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


func set_sim_speed(speed: float) -> void:
	_sim_speed = speed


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
	var dir := next_pos - start_pos
	dir.y = 0.0
	var d_norm := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var lane_shift := RoadNetwork.right_of(d_norm) * RoadNetwork.LANE_OFFSET

	var t := _rng.randf_range(0.15, 0.65)
	node.position = start_pos.lerp(next_pos, t) + lane_shift
	node.position.y = RoadNetwork.ROAD_Y
	node.rotation.y = atan2(-d_norm.x, -d_norm.z)

	var after_id := _pick_next_node(next_id, start_id)
	var queue := _build_approach_queue(start_id, next_id, after_id)

	_vehicles.append({
		"node": node,
		"prev_id": start_id,
		"curr_id": next_id,
		"next_id": after_id,
		"queue": queue,
		"tangent": d_norm,
		"speed": speed,
	})


func _build_approach_queue(from_id: String, at_id: String, to_id: String) -> Array[Vector3]:
	var p_from := RoadNetwork.node_pos(from_id)
	var p_at := RoadNetwork.node_pos(at_id)
	var p_to := RoadNetwork.node_pos(to_id)
	var d_in := p_at - p_from
	d_in.y = 0.0
	var d_out := p_to - p_at
	d_out.y = 0.0
	if d_in.length_squared() < 0.001 or d_out.length_squared() < 0.001:
		return [p_at]
	d_in = d_in.normalized()
	d_out = d_out.normalized()
	if d_in.dot(d_out) > 0.9:
		return [p_at + RoadNetwork.right_of(d_out) * RoadNetwork.LANE_OFFSET]
	return RoadNetwork.build_turn_arc(p_at, d_in, d_out, RoadNetwork.LANE_OFFSET)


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
		var prev_id := String(vehicle["prev_id"])
		var queue: Array = vehicle["queue"]

		# Stop cleanly before a closed/flooded intersection node.
		if _is_node_blocked(curr_id):
			var center_dist := Vector2(
				RoadNetwork.node_pos(curr_id).x - node.position.x,
				RoadNetwork.node_pos(curr_id).z - node.position.z
			).length()
			if center_dist <= RoadNetwork.BARRIER_STOP_DIST + 0.6:
				continue

		if queue.is_empty():
			var next_id := String(vehicle["next_id"])
			if next_id == curr_id or _is_node_blocked(next_id):
				next_id = _pick_next_node(curr_id, prev_id)
				if next_id == curr_id:
					continue
			var after_id := _pick_next_node(next_id, curr_id)
			vehicle["prev_id"] = curr_id
			vehicle["curr_id"] = next_id
			vehicle["next_id"] = after_id
			vehicle["queue"] = _build_approach_queue(curr_id, next_id, after_id)
			queue = vehicle["queue"]

		var target: Vector3 = queue[0]
		var direction := target - node.position
		direction.y = 0.0
		var dist := direction.length()
		var speed := float(vehicle["speed"]) * _sim_speed
		if dist <= maxf(0.18, speed * delta):
			node.position = target
			node.position.y = RoadNetwork.ROAD_Y
			queue.pop_front()
			continue

		var d_norm := direction.normalized()
		node.position += d_norm * minf(speed * delta, dist)
		node.position.y = RoadNetwork.ROAD_Y
		node.rotation.y = atan2(-d_norm.x, -d_norm.z)
		vehicle["tangent"] = d_norm
