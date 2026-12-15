extends Node3D
class_name Citizens

## Stylised citizens that stroll strictly on the RoadNetwork sidewalk polylines
## and crosswalks at SIDEWALK_Y. When flood water rises they evacuate along
## sidewalks and crosswalks to the Relief Shelter.

const CITIZEN_COUNT: int = 18
const WALK_SPEED: float = 1.65
const FLEE_SPEED: float = 4.6

const SHIRT_COLORS: Array[Color] = [
	Color("#e05c5c"), Color("#e8b04b"), Color("#3f8fd0"), Color("#4aa06a"),
	Color("#b06fd0"), Color("#d97b3f"), Color("#f0e6d2"), Color("#5f7fd0"),
	Color("#ef7fa8"), Color("#38b6a8"),
]
const PANTS_COLORS: Array[Color] = [
	Color("#3b3f48"), Color("#2f4a6b"), Color("#6b5a44"), Color("#2c3138"),
]
const SKIN_COLORS: Array[Color] = [
	Color("#8a5a3b"), Color("#a9744f"), Color("#c99a6d"), Color("#6f4529"),
]

var _flood: float = -0.9
var _evac_ordered: bool = false
var _sim_speed: float = 1.0
var _rng := RandomNumberGenerator.new()
var _citizens: Array[Dictionary] = []


func _ready() -> void:
	RoadNetwork.ensure_built()
	_rng.randomize()
	_build_citizens()


func set_flood_level(level: float) -> void:
	_flood = level


func set_evac_ordered(ordered: bool) -> void:
	_evac_ordered = ordered


func set_sim_speed(speed: float) -> void:
	_sim_speed = speed


func get_evac_stats() -> Dictionary:
	var sheltered := 0
	for citizen in _citizens:
		if String(citizen["curr_sw"]) == RoadNetwork.SHELTER_SIDEWALK_ID:
			sheltered += 1
	var total := _citizens.size()
	return {
		"total": total,
		"sheltered": sheltered,
		"at_risk": total - sheltered,
	}


func reset_citizens() -> void:
	_evac_ordered = false
	for citizen in _citizens:
		citizen["fleeing"] = false
		(citizen["evac_path"] as Array).clear()
		var panic: Label3D = citizen["panic"]
		if panic != null:
			panic.visible = false


func _build_citizens() -> void:
	var sw_ids := RoadNetwork.all_sidewalk_ids()
	for index in range(CITIZEN_COUNT):
		var figure := Node3D.new()
		figure.name = "Citizen_%02d" % (index + 1)
		add_child(figure)

		var shirt: Color = SHIRT_COLORS[_rng.randi_range(0, SHIRT_COLORS.size() - 1)]
		var pants: Color = PANTS_COLORS[_rng.randi_range(0, PANTS_COLORS.size() - 1)]
		var skin: Color = SKIN_COLORS[_rng.randi_range(0, SKIN_COLORS.size() - 1)]
		var shirt_material := _material(shirt)
		var pants_material := _material(pants)
		var skin_material := _material(skin)

		var torso := MeshInstance3D.new()
		torso.name = "Torso"
		var torso_mesh := CapsuleMesh.new()
		torso_mesh.radius = 0.24
		torso_mesh.height = 0.86
		torso.mesh = torso_mesh
		torso.material_override = shirt_material
		torso.position = Vector3(0.0, 1.02, 0.0)
		figure.add_child(torso)

		var head := MeshInstance3D.new()
		head.name = "Head"
		var head_mesh := SphereMesh.new()
		head_mesh.radius = 0.17
		head_mesh.height = 0.34
		head.mesh = head_mesh
		head.material_override = skin_material
		head.position = Vector3(0.0, 1.58, 0.0)
		figure.add_child(head)

		var hair := MeshInstance3D.new()
		hair.name = "Hair"
		var hair_mesh := SphereMesh.new()
		hair_mesh.radius = 0.175
		hair_mesh.height = 0.2
		hair.mesh = hair_mesh
		hair.material_override = _material(Color("#241c17"))
		hair.position = Vector3(0.0, 1.66, 0.0)
		figure.add_child(hair)

		var leg := BoxMesh.new()
		leg.size = Vector3(0.15, 0.58, 0.15)
		var left_leg := MeshInstance3D.new()
		left_leg.name = "LeftLeg"
		left_leg.mesh = leg
		left_leg.material_override = pants_material
		left_leg.position = Vector3(-0.11, 0.3, 0.0)
		figure.add_child(left_leg)

		var right_leg := MeshInstance3D.new()
		right_leg.name = "RightLeg"
		right_leg.mesh = leg
		right_leg.material_override = pants_material
		right_leg.position = Vector3(0.11, 0.3, 0.0)
		figure.add_child(right_leg)

		var arm_mesh := BoxMesh.new()
		arm_mesh.size = Vector3(0.12, 0.5, 0.12)
		var left_arm := MeshInstance3D.new()
		left_arm.name = "LeftArm"
		left_arm.mesh = arm_mesh
		left_arm.material_override = shirt_material
		left_arm.position = Vector3(-0.3, 1.05, 0.0)
		figure.add_child(left_arm)

		var right_arm := MeshInstance3D.new()
		right_arm.name = "RightArm"
		right_arm.mesh = arm_mesh
		right_arm.material_override = shirt_material
		right_arm.position = Vector3(0.3, 1.05, 0.0)
		figure.add_child(right_arm)

		var panic := Label3D.new()
		panic.name = "Panic"
		panic.text = "!"
		panic.font_size = 96
		panic.pixel_size = 0.012
		panic.outline_size = 24
		panic.outline_modulate = Color(0.05, 0.02, 0.02, 0.9)
		panic.modulate = Color("#ff4b4b")
		panic.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		panic.no_depth_test = true
		panic.render_priority = 4
		panic.position = Vector3(0.0, 2.15, 0.0)
		panic.visible = false
		figure.add_child(panic)

		var start_sw := sw_ids[_rng.randi_range(0, sw_ids.size() - 1)]
		var next_sw := _pick_sidewalk_neighbor(start_sw, "")
		var start_pos := RoadNetwork.sidewalk_pos(start_sw)
		var next_pos := RoadNetwork.sidewalk_pos(next_sw)
		figure.position = start_pos.lerp(next_pos, _rng.randf_range(0.0, 0.8))

		_citizens.append({
			"node": figure,
			"prev_sw": start_sw,
			"curr_sw": start_sw,
			"next_sw": next_sw,
			"evac_path": [] as Array[String],
			"phase": _rng.randf_range(0.0, TAU),
			"left_leg": left_leg,
			"right_leg": right_leg,
			"left_arm": left_arm,
			"right_arm": right_arm,
			"panic": panic,
			"fleeing": false,
		})


func _pick_sidewalk_neighbor(curr_sw: String, prev_sw: String) -> String:
	var nbs := RoadNetwork.sidewalk_neighbors(curr_sw)
	if nbs.is_empty():
		return curr_sw
	var forward: Array[String] = []
	for nb in nbs:
		if nb != prev_sw:
			forward.append(nb)
	if not forward.is_empty():
		return forward[_rng.randi_range(0, forward.size() - 1)]
	return nbs[_rng.randi_range(0, nbs.size() - 1)]


func _process(delta: float) -> void:
	var dt := delta * _sim_speed
	var fleeing: bool = _evac_ordered or _flood > 0.3
	for citizen in _citizens:
		var figure: Node3D = citizen["node"]
		if figure == null:
			continue

		var was_fleeing: bool = bool(citizen["fleeing"])
		citizen["fleeing"] = fleeing
		if fleeing and not was_fleeing:
			var next_sw := String(citizen["next_sw"])
			var path := RoadNetwork.find_sidewalk_path(next_sw, RoadNetwork.SHELTER_SIDEWALK_ID)
			if path.size() > 1:
				path.pop_front()
			else:
				path.clear()
			citizen["evac_path"] = path
		elif not fleeing and was_fleeing:
			(citizen["evac_path"] as Array).clear()

		var target := RoadNetwork.sidewalk_pos(String(citizen["next_sw"]))
		var direction := target - figure.position
		direction.y = 0.0
		var dist := direction.length()

		var speed := FLEE_SPEED if fleeing else WALK_SPEED
		if dist <= maxf(0.12, speed * dt):
			figure.position.x = target.x
			figure.position.z = target.z
			var arrived := String(citizen["next_sw"])
			citizen["prev_sw"] = String(citizen["curr_sw"])
			citizen["curr_sw"] = arrived
			if fleeing:
				var evac: Array = citizen["evac_path"]
				if not evac.is_empty():
					citizen["next_sw"] = String(evac.pop_front())
				elif arrived != RoadNetwork.SHELTER_SIDEWALK_ID:
					var path := RoadNetwork.find_sidewalk_path(arrived, RoadNetwork.SHELTER_SIDEWALK_ID)
					if path.size() > 1:
						path.pop_front()
						citizen["next_sw"] = String(path.pop_front())
						citizen["evac_path"] = path
			else:
				citizen["next_sw"] = _pick_sidewalk_neighbor(arrived, String(citizen["prev_sw"]))
		else:
			figure.position += direction.normalized() * minf(speed * dt, dist)
			figure.rotation.y = atan2(-direction.x, -direction.z)

		var phase: float = float(citizen["phase"]) + dt * (11.0 if fleeing else 4.6)
		citizen["phase"] = phase
		var swing := sin(phase) * (0.6 if fleeing else 0.32)
		var left_leg: Node3D = citizen["left_leg"]
		var right_leg: Node3D = citizen["right_leg"]
		var left_arm: Node3D = citizen["left_arm"]
		var right_arm: Node3D = citizen["right_arm"]
		if left_leg != null:
			left_leg.rotation.x = swing
		if right_leg != null:
			right_leg.rotation.x = -swing
		if left_arm != null:
			left_arm.rotation.x = -swing * 0.8
		if right_arm != null:
			right_arm.rotation.x = swing * 0.8
		figure.position.y = RoadNetwork.SIDEWALK_Y + absf(sin(phase)) * 0.045

		var panic: Label3D = citizen["panic"]
		if panic != null:
			panic.visible = fleeing
			panic.position.y = 2.15 + 0.06 * sin(phase * 1.7)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material
