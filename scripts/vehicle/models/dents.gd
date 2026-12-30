class_name Dents
extends RefCounted
## Gives a panel a second, crumpled shape. How far it shows follows the damage of the part,
## so repairs, new parts and saved games need nothing extra.

const DEPTH := 0.075  ## metres at the deepest places


## `push` = one direction for the whole panel, for panels of several layers: all of them move together.
## Zero = every point moves inwards. `share` gives the part of the depth at a point, 0 to 1.
static func add(node: MeshInstance3D, salt: int, push := Vector3.ZERO, share := Callable()) -> void:
	var source := node.mesh as ArrayMesh
	if source == null or source.get_blend_shape_count() > 0:
		return
	var noise := FastNoiseLite.new()
	noise.seed = salt
	noise.frequency = 1.9
	noise.fractal_octaves = 3
	var result := ArrayMesh.new()
	result.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	result.add_blend_shape(&"dent")
	for i in source.get_surface_count():
		var arrays := source.surface_get_arrays(i)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var bent := verts.duplicate()
		for k in verts.size():
			var at := verts[k] - push * verts[k].dot(push)
			var n := noise.get_noise_3dv(at)
			var ripple := noise.get_noise_3dv(at * 3.1 + Vector3.ONE * 7.0)
			var depth := DEPTH * (clampf(n * 2.4 + 0.15, 0.0, 1.0) + ripple * 0.35)
			if share.is_valid():
				depth *= float(share.call(verts[k]))
			bent[k] = verts[k] + (-normals[k] if push == Vector3.ZERO else push) * depth
		var turned := PackedVector3Array()
		turned.resize(verts.size())
		for k in range(0, indices.size(), 3):
			var a := indices[k]
			var b := indices[k + 1]
			var c := indices[k + 2]
			var face := (bent[c] - bent[a]).cross(bent[b] - bent[a])
			if face.dot(normals[a] + normals[b] + normals[c]) < 0.0:
				face = -face
			turned[a] += face
			turned[b] += face
			turned[c] += face
		for k in turned.size():
			turned[k] = turned[k].normalized() if turned[k].length_squared() > 1e-14 else normals[k]
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = bent
		shape[Mesh.ARRAY_NORMAL] = turned
		if arrays[Mesh.ARRAY_TANGENT] != null:
			shape[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
		shape.resize(3)
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [shape])
		result.surface_set_material(i, source.surface_get_material(i))
	node.mesh = result
