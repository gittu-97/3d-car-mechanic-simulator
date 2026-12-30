class_name CityMesh
extends RefCounted
## Collects the flat walls and simple boxes of many buildings for one mesh. Quicker and leaner than
## MeshBuilder, whose boxes have rounded edges.

## Layers of assets/city/walls_*.res, in the order of LAYERS in tools/build_city.py.
enum Wall { BRICK, TENEMENT, BROWNSTONE, LIMESTONE, DECO, GLASS, CONCRETE, BRONZE, IRON, BLANK, SHOP, DOOR, SHUTTER, LOBBY }

const FACES := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]

static var _walls: ShaderMaterial

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _uvs := PackedVector2Array()
var _layers := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


static func wall_material() -> ShaderMaterial:
	if _walls == null:
		_walls = ShaderMaterial.new()
		_walls.shader = load("res://assets/shaders/building.gdshader")
		_walls.set_shader_parameter(&"walls", load("res://assets/city/walls_a.res"))
		_walls.set_shader_parameter(&"relief", load("res://assets/city/walls_b.res"))
	return _walls


## Four corners as seen from outside: lower left, lower right, upper right, upper left.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, uv := Rect2(0, 0, 1, 1), layer := 0.0, house := 0.0) -> void:
	var base := _verts.size()
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 1e-10:
		normal = (c - a).cross(d - a)
	normal = normal.normalized()
	_verts.append_array([a, b, c, d])
	_uvs.append_array([Vector2(uv.position.x, uv.end.y), uv.end, Vector2(uv.end.x, uv.position.y), uv.position])
	for i in 4:
		_normals.append(normal)
		_layers.append(Vector2(layer, house))
		_colors.append(color)
	_indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2])


## Upright wall. `from` is its lower left corner seen from outside, `along` the way to the right.
## It shows `bays` windows side by side and `floors` above each other; `first` is the number of the lowest floor.
func wall(from: Vector3, along: Vector3, height: float, bays: float, floors: float, layer: Wall, color: Color, house: float, first := 0.0) -> void:
	var up := Vector3(0, height, 0)
	quad(from, from + along, from + along + up, from + up, color, Rect2(0, -first - floors, bays, floors), layer, house)


func box(center: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	var h := size * 0.5
	for n: Vector3 in FACES:
		var up := Vector3.UP if n.y == 0.0 else Vector3.FORWARD
		var right := up.cross(n)
		var middle := center + basis * (n * h)
		var r := basis * (right * h)
		var u := basis * (up * h)
		quad(middle - r - u, middle + r - u, middle + r + u, middle - r + u, color)


## Upright round body from (radius, height) points.
func turned(profile: Array[Vector2], center: Vector3, sides: int, color: Color, twist := 0.0) -> void:
	for i in profile.size() - 1:
		for k in sides:
			var one := Vector2.from_angle(k * TAU / sides + twist)
			var two := Vector2.from_angle((k + 1) * TAU / sides + twist)
			var low := profile[i]
			var high := profile[i + 1]
			quad(center + Vector3(two.x * low.x, low.y, two.y * low.x), center + Vector3(one.x * low.x, low.y, one.y * low.x),
					center + Vector3(one.x * high.x, high.y, one.y * high.x), center + Vector3(two.x * high.x, high.y, two.y * high.x), color)


## Straight bar with four sides.
func bar(a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.95 else Vector3.RIGHT).normalized()
	box((a + b) * 0.5, Vector3(thick, thick, a.distance_to(b)), color, Basis(side, along.cross(side), along))


func is_empty() -> bool:
	return _verts.is_empty()


func triangles() -> int:
	return _indices.size() / 3


func instance(material: Material, parent: Node3D, title: String) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_TEX_UV2] = _layers
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	parent.add_child(node)
	return node
