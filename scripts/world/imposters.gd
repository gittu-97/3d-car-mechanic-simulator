class_name Imposters
extends RefCounted
## Trees beyond Greenery.NEAR_RANGE: one flat picture each, all kinds together in a few large groups.
## tests/bake/bake.gd takes the pictures from the real trees.

enum Kind { BROADLEAF, STREET, CONIFER }

const FOLDER := "res://assets/imposters/"
const FRAMES := 8
const TILE := 256  ## pixels
const CELL := 220.0
## Width, height, lower edge of the picture in metres, for a tree of size 1
const SIZES: Array[Vector4] = [Vector4(5.8, 6.2, -0.05, 0), Vector4(5.8, 6.2, -0.05, 0), Vector4(4.4, 6.7, -0.05, 0)]

static var _material: ShaderMaterial
static var _waiting: Array[Array] = []  ## [place, colour, middle of its group, kind]


static func add(place: Transform3D, color: Color, group: Vector3, kind: Kind) -> void:
	_waiting.append([place, color, group, kind])


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://assets/shaders/imposter.gdshader")
		_material.set_shader_parameter(&"pictures", load(FOLDER + "trees.res"))
		_material.set_shader_parameter(&"relief", load(FOLDER + "trees_n.res"))
		_material.set_shader_parameter(&"frames", Vector4(FRAMES, SIZES.size(), 0, 0))
		var sizes := SIZES.duplicate()
		sizes.resize(4)
		_material.set_shader_parameter(&"sizes", sizes)
		_material.set_shader_parameter(&"near_range", Greenery.NEAR_RANGE)
	return _material


## Draws everything that was added since the last time.
static func build(parent: Node3D) -> int:
	var quad := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	quad.surface_set_material(0, material())
	var cells: Dictionary[Vector2i, Array] = {}
	for tree in _waiting:
		var at: Vector3 = (tree[0] as Transform3D).origin
		var key := Vector2i((Vector2(at.x, at.z) / CELL).floor())
		cells.get_or_add(key, []).append(tree)
	for key in cells:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.use_custom_data = true
		multi.mesh = quad
		multi.instance_count = cells[key].size()
		var bounds := AABB((cells[key][0][0] as Transform3D).origin, Vector3.ZERO)
		for i in cells[key].size():
			var tree: Array = cells[key][i]
			var place: Transform3D = tree[0]
			var group: Vector3 = tree[2]
			multi.set_instance_transform(i, place)
			multi.set_instance_color(i, tree[1])
			multi.set_instance_custom_data(i, Color(group.x, group.y, group.z, tree[3] + 0.5))
			bounds = bounds.expand(place.origin)
		var node := MultiMeshInstance3D.new()
		node.name = "Imposters %d %d" % [key.x, key.y]
		node.multimesh = multi
		node.custom_aabb = AABB(bounds.position - Vector3(6, 1, 6), bounds.size + Vector3(12, 15, 12))
		parent.add_child(node)
	var count := _waiting.size()
	_waiting.clear()
	return count
