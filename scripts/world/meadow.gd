class_name Meadow
extends Node3D
## Thick grass and wild flowers around the camera. Both are one MultiMesh whose plants jump ahead of the camera as it
## moves (meadow.gdshader), so the number drawn stays the same in the whole map. They take shadows but cast none.

const LEVELS := [Vector2i(0, 0), Vector2i(7000, 800), Vector2i(20000, 3000)]  ## tufts and flowers per graphics level
const SIDE := 46.0  ## of the square, metres
const PETALS: Array[Color] = [Color(0.8, 0.8, 0.75), Color(0.85, 0.6, 0.04), Color(0.3, 0.14, 0.62), Color(0.72, 0.07, 0.05), Color(0.78, 0.28, 0.45)]

var world: World
var _grass: MultiMeshInstance3D
var _flowers: MultiMeshInstance3D


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	_grass = _carpet("MeadowGrass", Greenery.tuft_mesh(material(SIDE)), LEVELS[2].x, rng, func() -> Color: return Greenery.shade_of(Vector3(rng.randf() * 50.0, 0, 0)), 0.45, 1.05)
	_flowers = _carpet("Flowers", _flower(), LEVELS[2].y, rng, func() -> Color: return PETALS[rng.randi() % PETALS.size()], 0.5, 0.95)
	Settings.changed.connect(_apply)
	_apply()


static func material(carpet: float, patches := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/meadow.gdshader")
	mat.set_shader_parameter(&"blades", Surfaces.picture("blades"))
	mat.set_shader_parameter(&"noise", Surfaces.noise())
	mat.set_shader_parameter(&"tint", Color(1.02, 1.08, 0.86))
	mat.set_shader_parameter(&"carpet", carpet)
	mat.set_shader_parameter(&"reach", carpet * 0.5 if carpet > 0.0 else Greenery.GRASS_RANGE)
	mat.set_shader_parameter(&"patches", patches)
	return mat


func _apply() -> void:
	var many: Vector2i = LEVELS[Settings.graphics]
	_grass.multimesh.visible_instance_count = many.x
	_flowers.multimesh.visible_instance_count = many.y


func _process(_dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	visible = Settings.graphics > 0 and camera != null and camera.global_position.y < 25.0 and not world.climate.is_indoors()


func _carpet(title: String, mesh: Mesh, count: int, rng: RandomNumberGenerator, color: Callable, low: float, high: float) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = count
	for i in count:
		var at := Vector3(rng.randf_range(-0.5, 0.5) * SIDE, -0.03, rng.randf_range(-0.5, 0.5) * SIDE)
		multi.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(low, high)), at))
		multi.set_instance_color(i, color.call())
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = multi
	node.layers = 2  # not in mirrors
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.custom_aabb = AABB(Vector3(-450, -1, -450), Vector3(900, 3, 900))
	add_child(node)
	return node


## A stalk with a leaf and six petals. UV.x tells the shader what a corner belongs to: 2 petal, 3 middle, 4 stalk.
static func _flower() -> ArrayMesh:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var add := func(a: Vector3, b: Vector3, c: Vector3, part: float) -> void:
		for v: Vector3 in [a, b, c]:
			verts.append(v)
			colors.append(Color(1, 1, 1, clampf(v.y / 0.34, 0.0, 1.0)))
			uvs.append(Vector2(part, 0))
			normals.append(Vector3.UP)
	const TOP := Vector3(0, 0.34, 0)
	add.call(Vector3(-0.006, 0, 0), Vector3(0.006, 0, 0), TOP, 4.0)
	add.call(Vector3(0, 0, -0.006), Vector3(0, 0, 0.006), TOP, 4.0)
	add.call(Vector3(0, 0.05, 0), Vector3(0.09, 0.17, 0.02), Vector3(0.05, 0.1, -0.03), 4.0)
	for i in 6:
		var a := i * TAU / 6.0
		var out := Vector3(cos(a), 0.25, sin(a)) * 0.05
		var side := Vector3(-sin(a), 0, cos(a)) * 0.022
		add.call(TOP, TOP + out + side, TOP + out - side, 2.0)
	for i in 4:
		var a := i * TAU / 4.0
		var up := TOP + Vector3(0, 0.012, 0)
		add.call(up, up + Vector3(cos(a), 0, sin(a)) * 0.014, up + Vector3(cos(a + TAU / 4), 0, sin(a + TAU / 4)) * 0.014, 3.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material(SIDE, 1.0))
	return mesh
