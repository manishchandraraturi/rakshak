extends Node3D
class_name EmergencyVehicles

## Emergency patrol vehicles follow right-hand lanes on the RoadNetwork graph
## at ROAD_Y with smooth intersection arcs, flashing beacons, and detour
## routing around closed-road barriers. Vehicles face -Z forward.

const KIT: float = 3.2
const FLASH_SPEED: float = 7.0

var _vehicles: Array[Dictionary] = []
var _time: float = 0.0
var _sim_speed: float = 1.0
var _zone_manager: ZoneManager = null


func _ready() -> void:
	RoadNetwork.ensure_built()
	_zone_manager = get_node_or_null("../ZoneManager") as ZoneManager
	_spawn("cidade/veiculos/ambulancia", Color("#e03b4b"), Color("#2b7bff"), 8.5,
			["G_1_1", "G_2_1", "G_3_1", "G_3_2", "G_3_3", "G_2_3", "G_1_3", "G_1_2"])
	_spawn("cidade/veiculos/caminhao_bombeiros", Color("#ff2b3a"), Color("#2b7bff"), 6.8,
			["G_4_0", "G_3_0", "G_2_0", "G_1_0", "G_1_1", "G_2_1", "G_3_1", "G_4_1"])


func set_zone_manager(zm: ZoneManager) -> void:
	_zone_manager = zm


func set_sim_speed(speed: float) -> void:
	_sim_speed = speed


func _spawn(model_path: String, red: Color, blue: Color, speed: float,
		loop_nodes: Array[String]) -> void:
	var packed := ModelLibrary.scene(model_path)
	if packed == null:
		return
	var node := packed.instantiate() as Node3D
	if node == null:
		return
	node.name = model_path.get_file() + "_Patrol"
	node.scale = Vector3.ONE * KIT
	add_child(node)

	var beacon_y := 2.15 if model_path.contains("ambulancia") else 2.05
	var red_beacon := _beacon(node, Vector3(-0.34, beacon_y, -0.55), red)
	var blue_beacon := _beacon(node, Vector3(0.34, beacon_y, -0.55), blue)

	var red_light := OmniLight3D.new()
	red_light.name = "RedLight"
	red_light.light_color = red
	red_light.light_energy = 0.9
	red_light.omni_range = 8.0
	red_light.shadow_enabled = false
	red_light.position = Vector3(-0.34, beacon_y + 0.2, -0.55)
	node.add_child(red_light)

	var blue_light := OmniLight3D.new()
	blue_light.name = "BlueLight"
	blue_light.light_color = blue
	blue_light.light_energy = 0.9
	blue_light.omni_range = 8.0
	blue_light.shadow_enabled = false
	blue_light.position = Vector3(0.34, beacon_y + 0.2, -0.55)
	node.add_child(blue_light)

	var start_pos := RoadNetwork.node_pos(loop_nodes[0])
	var next_pos := RoadNetwork.node_pos(loop_nodes[1])
	var d := (next_pos - start_pos)
	d.y = 0.0
	var d_norm := d.normalized()
	node.position = start_pos + RoadNetwork.right_of(d_norm) * RoadNetwork.LANE_OFFSET
	node.position.y = RoadNetwork.ROAD_Y
	node.rotation.y = atan2(-d_norm.x, -d_norm.z)

	var queue := _build_approach_queue(loop_nodes[0], loop_nodes[1], loop_nodes[2])
	_vehicles.append({
		"node": node,
		"loop": loop_nodes,
		"loop_idx": 1,
		"prev_id": loop_nodes[0],
		"curr_id": loop_nodes[1],
		"next_id": loop_nodes[2],
		"detour": [] as Array[String],
		"queue": queue,
		"tangent": d_norm,
		"speed": speed,
		"red_material": red_beacon.material_override,
		"blue_material": blue_beacon.material_override,
		"red_light": red_light,
		"blue_light": blue_light,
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


func _beacon(parent: Node3D, spot: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.34, 0.2, 0.34)
	var instance := MeshInstance3D.new()
	instance.name = "Beacon"
	instance.mesh = mesh
	instance.material_override = _beacon_material(color)
	instance.position = spot
	parent.add_child(instance)
	return instance


func _blocked_zones() -> Dictionary:
	var blocked := {}
	if _zone_manager == null:
		return blocked
	for zone in _zone_manager.zones:
		if zone.closed_road or zone.water_depth > 0.55:
			blocked[zone.zone_id] = true
	return blocked


func _is_node_blocked(node_id: String, blocked: Dictionary) -> bool:
	var zid := RoadNetwork.node_zone_id(node_id)
	return zid != "" and bool(blocked.get(zid, false))


func _pick_after(curr_id: String, prev_id: String, vehicle: Dictionary, blocked: Dictionary) -> String:
	var detour: Array = vehicle["detour"]
	if not detour.is_empty():
		var cand := String(detour.pop_front())
		if not _is_node_blocked(cand, blocked) and RoadNetwork.neighbors(curr_id).has(cand):
			return cand
		detour.clear()

	var loop: Array = vehicle["loop"]
	var loop_idx := int(vehicle["loop_idx"])
	if curr_id == String(loop[loop_idx]):
		loop_idx = (loop_idx + 1) % loop.size()
		vehicle["loop_idx"] = loop_idx
	var target_id := String(loop[loop_idx])

	if RoadNetwork.neighbors(curr_id).has(target_id) and not _is_node_blocked(target_id, blocked):
		return target_id

	for attempt in range(loop.size()):
		var goal := String(loop[(loop_idx + attempt) % loop.size()])
		if _is_node_blocked(goal, blocked):
			continue
		var path := RoadNetwork.find_path(curr_id, goal, blocked, false)
		if path.size() >= 2:
			vehicle["loop_idx"] = (loop_idx + attempt) % loop.size()
			path.pop_front()
			var first := String(path.pop_front())
			vehicle["detour"] = path
			return first

	for nb in RoadNetwork.neighbors(curr_id):
		if nb != "BRIDGE_N" and nb != prev_id and not _is_node_blocked(nb, blocked):
			return nb
	return curr_id


func _process(delta: float) -> void:
	_time += delta
	var flash := sin(_time * FLASH_SPEED)
	var red_energy := 2.0 if flash > 0.0 else 0.2
	var blue_energy := 0.2 if flash > 0.0 else 2.0
	var blocked := _blocked_zones()

	for vehicle in _vehicles:
		var node: Node3D = vehicle["node"]
		if node == null:
			continue
		var red_material := vehicle["red_material"] as StandardMaterial3D
		if red_material != null:
			red_material.emission_energy_multiplier = red_energy
		var blue_material := vehicle["blue_material"] as StandardMaterial3D
		if blue_material != null:
			blue_material.emission_energy_multiplier = blue_energy
		var red_light := vehicle["red_light"] as OmniLight3D
		if red_light != null:
			red_light.light_energy = 1.0 if flash > 0.0 else 0.0
		var blue_light := vehicle["blue_light"] as OmniLight3D
		if blue_light != null:
			blue_light.light_energy = 0.0 if flash > 0.0 else 1.0

		var curr_id := String(vehicle["curr_id"])
		var prev_id := String(vehicle["prev_id"])
		var queue: Array = vehicle["queue"]

		if _is_node_blocked(curr_id, blocked):
			var center_dist := Vector2(
				RoadNetwork.node_pos(curr_id).x - node.position.x,
				RoadNetwork.node_pos(curr_id).z - node.position.z
			).length()
			if center_dist <= RoadNetwork.BARRIER_STOP_DIST + 0.6:
				continue

		if queue.is_empty():
			var next_id := String(vehicle["next_id"])
			if next_id == curr_id or _is_node_blocked(next_id, blocked):
				next_id = _pick_after(curr_id, prev_id, vehicle, blocked)
				if next_id == curr_id:
					continue
			var after_id := _pick_after(next_id, curr_id, vehicle, blocked)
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


func _beacon_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 2.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
