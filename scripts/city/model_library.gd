class_name ModelLibrary
extends RefCounted

## Loads the CC0 model packs that live in res://assets/models.
## Callers pass a pack-prefixed path such as "cidade/publicos/hospital".
## Scenes are cached, so each GLB is parsed once.

const ROOT: String = "res://assets/models/"
const EXTENSIONS: Array[String] = [".glb", ".gltf"]

static var _scenes: Dictionary = {}
static var _meshes: Dictionary = {}


static func scene(model_path: String) -> PackedScene:
	if _scenes.has(model_path):
		return _scenes[model_path] as PackedScene
	var packed: PackedScene = null
	for extension in EXTENSIONS:
		var full_path := ROOT + model_path + extension
		if ResourceLoader.exists(full_path):
			packed = load(full_path) as PackedScene
			if packed != null:
				break
	_scenes[model_path] = packed
	return packed


## First mesh of a model, used for MultiMesh instancing.
## Every model of the city kit is a single mesh with one material per colour.
static func mesh(model_path: String) -> Mesh:
	if _meshes.has(model_path):
		return _meshes[model_path] as Mesh
	var found: Mesh = null
	var packed := scene(model_path)
	if packed != null:
		var node := packed.instantiate()
		var mesh_node := _find_mesh(node)
		if mesh_node != null:
			found = mesh_node.mesh
		node.free()
	_meshes[model_path] = found
	return found


static func has_model(model_path: String) -> bool:
	return scene(model_path) != null


static func _find_mesh(node: Node) -> MeshInstance3D:
	var mesh_instance := node as MeshInstance3D
	if mesh_instance != null:
		return mesh_instance
	for child in node.get_children():
		var hit := _find_mesh(child)
		if hit != null:
			return hit
	return null
