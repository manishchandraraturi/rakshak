class_name RoadNetwork
extends RefCounted

## Explicit road-centerline and sidewalk waypoint graphs for Nagar-01.
## All moving vehicles follow road centerlines at ROAD_Y (0.128);
## all pedestrians follow concrete sidewalks & crosswalks at SIDEWALK_Y (0.224).

const ROAD_X: Array[float] = [-64.0, -38.4, -12.8, 12.8, 38.4, 64.0]
const ROAD_Z: Array[float] = [-51.2, -25.6, 0.0, 25.6, 51.2]
const ROAD_Y: float = 0.128
const SIDEWALK_Y: float = 0.224
const SIDEWALK_OFFSET: float = 2.62
const BARRIER_STOP_DIST: float = 4.4

const ZONE_NODE_MAP: Dictionary = {
	"Z01": "G_0_0",
	"Z02": "G_2_0",
	"Z03": "G_4_0",
	"Z04": "M_0_1",
	"Z05": "M_2_1",
	"Z06": "M_4_1",
	"Z07": "G_0_3",
	"Z08": "G_2_3",
	"Z09": "G_4_3",
	"Z10": "G_3_1",
	"Z11": "G_5_4",
	"Z12": "G_1_4",
}

const SHELTER_SIDEWALK_ID: String = "SW_SHELTER"

static var _built: bool = false
static var _nodes: Dictionary = {}        # id -> {pos: Vector3, zone_id: String}
static var _adj: Dictionary = {}          # id -> Array[String]
static var _sw_nodes: Dictionary = {}     # id -> Vector3
static var _sw_adj: Dictionary = {}       # id -> Array[String]


static func ensure_built() -> void:
	if _built:
		return
	_built = true
	_build_road_graph()
	_build_sidewalk_graph()


static func _grid_id(ix: int, iz: int) -> String:
	return "G_%d_%d" % [ix, iz]


static func _mid_id(ix: int, iz: int) -> String:
	return "M_%d_%d" % [ix, iz]


static func _add_node(id: String, pos: Vector3, zone_id: String = "") -> void:
	_nodes[id] = {"pos": pos, "zone_id": zone_id}
	if not _adj.has(id):
		_adj[id] = []


static func _add_edge(a: String, b: String) -> void:
	if not (_adj[a] as Array).has(b):
		(_adj[a] as Array).append(b)
	if not (_adj[b] as Array).has(a):
		(_adj[b] as Array).append(a)


static func _build_road_graph() -> void:
	_nodes.clear()
	_adj.clear()

	var node_zone: Dictionary = {}
	for zid in ZONE_NODE_MAP.keys():
		node_zone[String(ZONE_NODE_MAP[zid])] = String(zid)

	for ix in range(ROAD_X.size()):
		for iz in range(ROAD_Z.size()):
			var id := _grid_id(ix, iz)
			_add_node(id, Vector3(ROAD_X[ix], ROAD_Y, ROAD_Z[iz]), String(node_zone.get(id, "")))

	# Midpoint nodes for Z04 (ix=0), Z05 (ix=2), Z06 (ix=4) between iz=1 (-25.6) and iz=2 (0.0).
	for ix in [0, 2, 4]:
		var mid := _mid_id(ix, 1)
		_add_node(mid, Vector3(ROAD_X[ix], ROAD_Y, -12.8), String(node_zone.get(mid, "")))

	# North bridge turnaround node at x = ROAD_X[3] = 12.8 across the canal.
	_add_node("BRIDGE_N", Vector3(ROAD_X[3], ROAD_Y, -68.0), "")

	# East-West edges.
	for iz in range(ROAD_Z.size()):
		for ix in range(ROAD_X.size() - 1):
			_add_edge(_grid_id(ix, iz), _grid_id(ix + 1, iz))

	# North-South edges.
	for ix in range(ROAD_X.size()):
		for iz in range(ROAD_Z.size() - 1):
			if iz == 1 and (ix == 0 or ix == 2 or ix == 4):
				var mid := _mid_id(ix, 1)
				_add_edge(_grid_id(ix, 1), mid)
				_add_edge(mid, _grid_id(ix, 2))
			else:
				_add_edge(_grid_id(ix, iz), _grid_id(ix, iz + 1))

	_add_edge(_grid_id(3, 0), "BRIDGE_N")


static func _sw_id(ix: int, iz: int, sx: int, sz: int) -> String:
	return "SW_%d_%d_%d_%d" % [ix, iz, sx, sz]


static func _add_sw_node(id: String, pos: Vector3) -> void:
	_sw_nodes[id] = pos
	if not _sw_adj.has(id):
		_sw_adj[id] = []


static func _add_sw_edge(a: String, b: String) -> void:
	if not (_sw_adj[a] as Array).has(b):
		(_sw_adj[a] as Array).append(b)
	if not (_sw_adj[b] as Array).has(a):
		(_sw_adj[b] as Array).append(a)


static func _build_sidewalk_graph() -> void:
	_sw_nodes.clear()
	_sw_adj.clear()

	for ix in range(ROAD_X.size()):
		for iz in range(ROAD_Z.size()):
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					var id := _sw_id(ix, iz, sx, sz)
					var pos := Vector3(
						ROAD_X[ix] + float(sx) * SIDEWALK_OFFSET,
						SIDEWALK_Y,
						ROAD_Z[iz] + float(sz) * SIDEWALK_OFFSET
					)
					_add_sw_node(id, pos)

	for ix in range(ROAD_X.size()):
		for iz in range(ROAD_Z.size()):
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					var cur := _sw_id(ix, iz, sx, sz)
					# Crosswalks across intersection (only inside valid road directions).
					_add_sw_edge(cur, _sw_id(ix, iz, -sx, sz))
					_add_sw_edge(cur, _sw_id(ix, iz, sx, -sz))
					# Along block sidewalk East-West.
					if sx == 1 and ix < ROAD_X.size() - 1:
						_add_sw_edge(cur, _sw_id(ix + 1, iz, -1, sz))
					# Along block sidewalk North-South.
					if sz == 1 and iz < ROAD_Z.size() - 1:
						_add_sw_edge(cur, _sw_id(ix, iz + 1, sx, -1))

	# Shelter front sidewalk node in front of block (3, 3) at (25.6, SIDEWALK_Y, 48.58).
	_add_sw_node(SHELTER_SIDEWALK_ID, Vector3(25.6, SIDEWALK_Y, ROAD_Z[4] - SIDEWALK_OFFSET))
	_add_sw_edge(_sw_id(3, 4, 1, -1), SHELTER_SIDEWALK_ID)
	_add_sw_edge(SHELTER_SIDEWALK_ID, _sw_id(4, 4, -1, -1))


# --- Road Graph Queries ----------------------------------------------------

static func all_node_ids() -> Array[String]:
	ensure_built()
	var out: Array[String] = []
	for k in _nodes.keys():
		out.append(String(k))
	return out


static func node_pos(id: String) -> Vector3:
	ensure_built()
	if _nodes.has(id):
		return (_nodes[id] as Dictionary)["pos"]
	return Vector3(0.0, ROAD_Y, 0.0)


static func node_zone_id(id: String) -> String:
	ensure_built()
	if _nodes.has(id):
		return String((_nodes[id] as Dictionary)["zone_id"])
	return ""


static func zone_node_id(zone_id: String) -> String:
	ensure_built()
	return String(ZONE_NODE_MAP.get(zone_id, "G_2_2"))


static func neighbors(id: String) -> Array[String]:
	ensure_built()
	var out: Array[String] = []
	for n in _adj.get(id, []):
		out.append(String(n))
	return out


static func nearest_node(pos: Vector3) -> String:
	ensure_built()
	var best_id := "G_2_2"
	var best_d := 1e12
	for id in _nodes.keys():
		var p: Vector3 = (_nodes[id] as Dictionary)["pos"]
		var d := Vector2(p.x - pos.x, p.z - pos.z).length_squared()
		if d < best_d:
			best_d = d
			best_id = String(id)
	return best_id


static func find_path(start_id: String, goal_id: String, blocked_zones: Dictionary = {},
		allow_goal_if_blocked: bool = false) -> Array[String]:
	ensure_built()
	if start_id == goal_id:
		return [start_id]
	var queue: Array[String] = [start_id]
	var prev: Dictionary = {start_id: ""}
	var head := 0
	var found := false
	while head < queue.size():
		var cur := queue[head]
		head += 1
		if cur == goal_id:
			found = true
			break
		for nxt in _adj.get(cur, []):
			var nxt_s := String(nxt)
			if prev.has(nxt_s):
				continue
			var zid := node_zone_id(nxt_s)
			if zid != "" and bool(blocked_zones.get(zid, false)):
				if not (allow_goal_if_blocked and nxt_s == goal_id):
					continue
			prev[nxt_s] = cur
			queue.append(nxt_s)
	if not found:
		return []
	var path: Array[String] = []
	var walk := goal_id
	while walk != "":
		path.push_front(walk)
		walk = String(prev.get(walk, ""))
	return path


static func build_curve_from_nodes(node_ids: Array[String]) -> Curve3D:
	ensure_built()
	var curve := Curve3D.new()
	for id in node_ids:
		curve.add_point(node_pos(id))
	return curve


# --- Sidewalk Graph Queries ------------------------------------------------

static func all_sidewalk_ids() -> Array[String]:
	ensure_built()
	var out: Array[String] = []
	for k in _sw_nodes.keys():
		out.append(String(k))
	return out


static func sidewalk_pos(id: String) -> Vector3:
	ensure_built()
	return _sw_nodes.get(id, Vector3(0.0, SIDEWALK_Y, 0.0))


static func sidewalk_neighbors(id: String) -> Array[String]:
	ensure_built()
	var out: Array[String] = []
	for n in _sw_adj.get(id, []):
		out.append(String(n))
	return out


static func find_sidewalk_path(start_id: String, goal_id: String) -> Array[String]:
	ensure_built()
	if start_id == goal_id:
		return [start_id]
	var queue: Array[String] = [start_id]
	var prev: Dictionary = {start_id: ""}
	var head := 0
	var found := false
	while head < queue.size():
		var cur := queue[head]
		head += 1
		if cur == goal_id:
			found = true
			break
		for nxt in _sw_adj.get(cur, []):
			var nxt_s := String(nxt)
			if prev.has(nxt_s):
				continue
			prev[nxt_s] = cur
			queue.append(nxt_s)
	if not found:
		return []
	var path: Array[String] = []
	var walk := goal_id
	while walk != "":
		path.push_front(walk)
		walk = String(prev.get(walk, ""))
	return path
