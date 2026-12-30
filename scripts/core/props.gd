class_name Props
extends RefCounted
## The photographed CC0 models in assets/models (docs/ASSET_LIST.md, tools/build_models.gd).
## Each is one mesh with simpler versions for the distance. It stands on the ground at its origin.


static var _meshes: Dictionary[StringName, Mesh] = {}  ## kept, because tools are taken in hand again and again


static func mesh(name: StringName) -> Mesh:
	if not _meshes.has(name):
		_meshes[name] = load("res://assets/models/%s.res" % name)
	return _meshes[name]


## Puts one down; `turn` is the angle around the vertical axis.
static func put(parent: Node3D, name: StringName, at: Vector3, turn := 0.0, size := 1.0, view := 0.0) -> MeshInstance3D:
	return lay(parent, name, Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), at), view)


static func lay(parent: Node3D, name: StringName, place: Transform3D, view := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh(name)
	node.transform = place
	node.visibility_range_end = view
	parent.add_child(node)
	return node


## Many of the same kind close together, drawn as one.
static func many(parent: Node3D, name: StringName, places: Array[Transform3D], view := 0.0) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh(name)
	multi.instance_count = places.size()
	for i in places.size():
		multi.set_instance_transform(i, places[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.visibility_range_end = view
	parent.add_child(node)
	return node


## A carton of the wanted size (width along `side`) standing on `at`.
static func carton_place(at: Vector3, size: Vector3, quarter: bool) -> Transform3D:
	const OWN := Vector3(0.387, 0.342, 0.516)
	var wide := Vector3(size.z, size.y, size.x) if quarter else size
	return Transform3D(Basis(Vector3.UP, PI * 0.5 if quarter else 0.0) * Basis.from_scale(wide / OWN), at)
