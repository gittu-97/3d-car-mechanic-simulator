class_name MeshBuilder
extends RefCounted
## Builds smooth procedural meshes from parametric patches. One builder = one material.

var offset := Vector3.ZERO  ## subtracted from every vertex; use it as the part's pivot
var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var tint := Color.WHITE  ## colour of the next vertices, for materials made with painted()
var _colors := PackedColorArray()
var _tinted := false
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()
var bevel := -1.0  ## of boxes, in metres; negative = by size
static var _box_corners := PackedVector3Array()
static var _box_indices := PackedInt32Array()


static func material(color: Color, roughness := 0.7, metallic := 0.0, two_sided := true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if two_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


## Shows the tints of the builder, so one mesh can have many colours.
static func painted(roughness := 0.8) -> StandardMaterial3D:
	var mat := material(Color.WHITE, roughness)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	return mat


func tinted(color: Color) -> MeshBuilder:
	tint = color
	_tinted = true
	return self


static func glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := material(color, 0.3)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


## Surface from fn(u, v) -> Vector3 with u and v in 0..1.
func patch(fn: Callable, nu: int, nv: int) -> MeshBuilder:
	var base := _verts.size()
	var row := nu + 1
	var points := PackedVector3Array()
	for j in nv + 1:
		for i in row:
			points.append(fn.call(float(i) / nu, float(j) / nv))
	var sums := PackedVector3Array()
	sums.resize(points.size())
	for j in nv:
		for i in nu:
			var a := j * row + i
			_accumulate(points, sums, a, a + 1, a + row, base)
			_accumulate(points, sums, a + 1, a + row + 1, a + row, base)
	for k in points.size():
		_verts.append(points[k] - offset)
		_colors.append(tint)
		_normals.append(sums[k].normalized() if sums[k].length_squared() > 0.0 else Vector3.UP)
		_uvs.append(Vector2(float(k % row) / nu, float(k / row) / nv))
	return self


## Colours the last `count` vertices in pairs: left edge, right edge.
func shade_pairs(count: int, left: float, right: float) -> void:
	for i in range(_colors.size() - count, _colors.size()):
		var shade := left if i % 2 == 0 else right
		_colors[i] = Color(shade, shade, shade)
	_tinted = true


func _accumulate(points: PackedVector3Array, sums: PackedVector3Array, a: int, b: int, c: int, base: int) -> void:
	# Godot front faces wind clockwise, so the outward normal is (c - a) x (b - a).
	var n := (points[c] - points[a]).cross(points[b] - points[a])
	for k: int in [a, b, c]:
		sums[k] += n
		_indices.append(base + k)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> MeshBuilder:
	return patch(func(u: float, v: float) -> Vector3: return a.lerp(b, u).lerp(d.lerp(c, u), v), 1, 1)


## Box with softened edges, so that they catch the light like real ones.
func box(center: Vector3, size: Vector3, basis := Basis.IDENTITY) -> MeshBuilder:
	if _box_indices.is_empty():
		_prepare_box()
	var h := size * 0.5
	var smallest := minf(size.x, minf(size.y, size.z))
	var soft := minf(smallest * 0.25, 0.012) if bevel < 0.0 else minf(bevel, smallest * 0.49)
	var base := _verts.size()
	for k in 24:
		var corner := _box_corners[k]
		var axis := k % 3
		var p := corner * (h - Vector3.ONE * soft)
		p[axis] = corner[axis] * h[axis]
		var n := Vector3.ZERO
		n[axis] = corner[axis]
		_verts.append(center + basis * p - offset)
		_normals.append((basis * n).normalized())
		_colors.append(tint)
		_uvs.append(Vector2(corner[(axis + 1) % 3], corner[(axis + 2) % 3]) * 0.5 + Vector2(0.5, 0.5))
	for index in _box_indices:
		_indices.append(base + index)
	return self


## Vertex k belongs to corner k / 3 and to the face on axis k % 3.
static func _prepare_box() -> void:
	for c in 8:
		for axis in 3:
			_box_corners.append(Vector3(1 if c & 1 else -1, 1 if c & 2 else -1, 1 if c & 4 else -1))
	for axis in 3:
		var s := 1 << ((axis + 1) % 3)
		var t := 1 << ((axis + 2) % 3)
		for start: int in [0, 1 << axis]:
			_box_face([start * 3 + axis, (start | s) * 3 + axis, (start | s | t) * 3 + axis, (start | t) * 3 + axis])
		# The four edges along this axis, between the faces of the other two
		for around: int in [0, s, t, s | t]:
			var end := around | (1 << axis)
			var one := (axis + 1) % 3
			var two := (axis + 2) % 3
			_box_face([around * 3 + one, end * 3 + one, end * 3 + two, around * 3 + two])
	for c in 8:
		_box_face([c * 3, c * 3 + 1, c * 3 + 2])


static func _box_face(ring: Array[int]) -> void:
	var at := ring.map(func(k: int) -> Vector3:
		var p := _box_corners[k] * 0.9
		p[k % 3] = _box_corners[k][k % 3]
		return p)
	for i in range(1, ring.size() - 1):
		var outward: bool = (at[i + 1] - at[0]).cross(at[i] - at[0]).dot(at[0] + at[i] + at[i + 1]) > 0.0
		_box_indices.append_array([ring[0], ring[i], ring[i + 1]] if outward else [ring[0], ring[i + 1], ring[i]])


## Box with large round edges: cushions, housings, covers.
func rounded(center: Vector3, size: Vector3, radius: float, basis := Basis.IDENTITY, steps := 4) -> MeshBuilder:
	var h := size * 0.5
	var r := minf(radius, minf(h.x, minf(h.y, h.z)))
	var inner := h - Vector3.ONE * r
	for axis in 3:
		var a := (axis + 1) % 3
		var b := (axis + 2) % 3
		for direction: float in [-1.0, 1.0]:
			var base := _verts.size()
			var row := steps * 2 + 2
			for j in row:
				for i in row:
					var p := Vector3.ZERO
					p[axis] = direction * h[axis]
					p[a] = _round_step(i, steps, h[a], r)
					p[b] = _round_step(j, steps, h[b], r)
					var core := p.clamp(-inner, inner)
					var n := (p - core).normalized()
					_verts.append(center + basis * (core + n * r) - offset)
					_normals.append((basis * n).normalized())
					_colors.append(tint)
					_uvs.append(Vector2(i, j) / (row - 1.0))
			for j in row - 1:
				for i in row - 1:
					var k := base + j * row + i
					_indices.append_array([k, k + row, k + 1, k + 1, k + row, k + row + 1] if direction > 0.0 else [k, k + 1, k + row, k + 1, k + row + 1, k + row])
	return self


static func _round_step(i: int, steps: int, h: float, r: float) -> float:
	return -h + r * i / steps if i <= steps else h - r * (steps * 2 + 1 - i) / steps


## Flat picture that stands on `root`, lit as if it faced `normal`: leaves, grass.
func card(root: Vector3, up: Vector3, side: Vector3, normal: Vector3, tip := Color(-1, 0, 0)) -> MeshBuilder:
	var base := _verts.size()
	for corner: Vector2 in [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]:
		_verts.append(root + side * (corner.x - 0.5) + up * (1.0 - corner.y) - offset)
		_normals.append(normal)
		_colors.append(tip if tip.r >= 0.0 and corner.y == 0.0 else tint)
		_uvs.append(corner)
	_indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	return self


## Revolves profile points (radius, height) around `axis` through `center`.
func lathe(profile: PackedVector2Array, center: Vector3, axis: Vector3, segments := 20) -> MeshBuilder:
	var frame := _frame(axis.normalized())
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		patch(func(u: float, v: float) -> Vector3:
			var p := a.lerp(b, v)
			var angle := u * TAU
			return center + frame * Vector3(cos(angle) * p.x, p.y, sin(angle) * p.x), segments, 1)
	return self


func cylinder(center: Vector3, axis: Vector3, radius: float, length: float, segments := 16) -> MeshBuilder:
	var h := length * 0.5
	return lathe(PackedVector2Array([Vector2(0, -h), Vector2(radius, -h), Vector2(radius, h), Vector2(0, h)]),
			center, axis, segments)


## Round bar along a polyline.
func tube(points: PackedVector3Array, radius: float, segments := 8) -> MeshBuilder:
	var last := points.size() - 1
	return patch(func(u: float, v: float) -> Vector3:
		var i := roundi(v * last)
		var direction := (points[mini(i + 1, last)] - points[maxi(i - 1, 0)]).normalized()
		var frame := _frame(direction)
		var angle := u * TAU
		return points[i] + frame * Vector3(cos(angle), 0, sin(angle)) * radius, segments, last)


static func _frame(up: Vector3) -> Basis:
	var helper := Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD
	var x := helper.cross(up).normalized()
	return Basis(x, up, x.cross(up))


func is_empty() -> bool:
	return _verts.is_empty()


## `quantized` packs positions and directions into 16 bits: 24 instead of 44 bytes a vertex. For things that never bend.
func mesh(mat: Material, quantized := false) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _indices
	if _tinted:
		arrays[Mesh.ARRAY_COLOR] = _colors
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if quantized else 0)
	result.surface_set_material(0, mat)
	return result


func instance(mat: Material, parent: Node3D, node_name := "Mesh") -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh(mat)
	parent.add_child(node)
	return node


## Like instance(), but cut into squares of `cell` metres, so that those out of view or behind houses are not drawn.
## Triangles stay whole; each goes to the square of its middle.
func instance_cells(mat: Material, parent: Node3D, node_name: String, cell := 70.0) -> Array[MeshInstance3D]:
	var cells: Dictionary[Vector2i, MeshBuilder] = {}
	var moved: Dictionary[Vector2i, Dictionary] = {}
	for i in range(0, _indices.size(), 3):
		var middle := (_verts[_indices[i]] + _verts[_indices[i + 1]] + _verts[_indices[i + 2]]) / 3.0
		var key := Vector2i((Vector2(middle.x, middle.z) / cell).floor())
		if not cells.has(key):
			cells[key] = MeshBuilder.new()
			cells[key]._tinted = _tinted
			moved[key] = {}
		var part := cells[key]
		var places := moved[key]
		for k in 3:
			var from := _indices[i + k]
			if not places.has(from):
				places[from] = part._verts.size()
				part._verts.append(_verts[from])
				part._normals.append(_normals[from])
				part._colors.append(_colors[from])
				part._uvs.append(_uvs[from])
			part._indices.append(places[from])
	var result: Array[MeshInstance3D] = []
	for key in cells:
		var node := MeshInstance3D.new()
		node.name = "%s %d %d" % [node_name, key.x, key.y]
		node.mesh = cells[key].mesh(mat, true)
		parent.add_child(node)
		result.append(node)
	return result
