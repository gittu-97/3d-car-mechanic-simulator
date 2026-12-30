class_name Surfaces
extends RefCounted
## Materials with real surface detail, made from the files in assets/textures: photographs (.jpg, see
## docs/ASSET_LIST.md and tools/build_photos.py) and a few generated ones (.png, tools/build_textures.py).
## Textures are projected from three sides, so procedural meshes need no texture coordinates.

const FOLDER := "res://assets/textures/%s"

## metres covered by one repeat
const SCALE := {
	&"asphalt": 2.1, &"oldasphalt": 3.0, &"concrete": 3.0, &"pavement": 1.8, &"garagefloor": 2.6, &"gravel": 2.0, &"grass": 1.9, &"soil": 2.1, &"plaster": 2.4,
	&"block": 1.6, &"wood": 1.0, &"metal": 1.0, &"shutter": 2.0, &"sheet": 2.0, &"leather": 0.35, &"fabric": 0.3, &"rubber": 0.5, &"bark": 1.3, &"rooftiles": 2.5, &"flakes": 0.2, &"ribs": 0.04,
}

static var _glass: Dictionary[Color, ShaderMaterial] = {}


static func picture(name: String) -> Texture2D:
	var photo := FOLDER % name + ".jpg"
	return load(photo if ResourceLoader.exists(photo) else FOLDER % name + ".png")


## `world` pins the texture to the ground instead of the object: for things that never move.
static func make(surface: StringName, tint := Color.WHITE, world := true, metallic := 0.0, roughness := 1.0, depth := 1.0) -> StandardMaterial3D:
	var mat := MeshBuilder.material(tint, roughness, metallic)
	mat.albedo_texture = picture(surface)
	mat.roughness_texture = picture(surface + "_r")
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.ao_enabled = true
	mat.ao_texture = mat.roughness_texture
	mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.ao_light_affect = 0.4
	add_bumps(mat, surface, depth, world)
	return mat


static func add_bumps(mat: StandardMaterial3D, surface: StringName, depth := 1.0, world := false) -> StandardMaterial3D:
	mat.normal_enabled = true
	mat.normal_texture = picture(surface + "_n")
	mat.normal_scale = depth
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = world
	mat.uv1_triplanar_sharpness = 4.0
	mat.uv1_scale = Vector3.ONE / SCALE[surface]
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


## Lacquer over colour with a hint of metal flakes.
static func car_paint(color: Color) -> StandardMaterial3D:
	var mat := MeshBuilder.material(color, 0.42, 0.25)
	mat.clearcoat_enabled = true
	mat.clearcoat = 1.0
	mat.clearcoat_roughness = 0.04
	return add_bumps(mat, &"flakes", 0.35)


## Glass that is clear when looked through straight and mirrors the sky at an angle.
static func glass(tint := Color(0.03, 0.045, 0.042, 0.34)) -> ShaderMaterial:
	if not _glass.has(tint):
		var mat := ShaderMaterial.new()
		mat.shader = load("res://assets/shaders/glass.gdshader")
		mat.set_shader_parameter(&"tint", tint)
		_glass[tint] = mat
	return _glass[tint]


## Cut-out leaves; their normals are set by the mesh, so a crown is lit as a whole.
static func foliage(surface: StringName, tint := Color.WHITE, sway := 0.03, vanish := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/foliage.gdshader")
	mat.set_shader_parameter(&"leaves", picture(surface))
	mat.set_shader_parameter(&"tint", tint)
	mat.set_shader_parameter(&"sway", sway)
	mat.set_shader_parameter(&"vanish", vanish)
	return mat


static func ground() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/ground.gdshader")
	for surface: String in ["grass", "soil"]:
		mat.set_shader_parameter(surface, picture(surface))
		mat.set_shader_parameter(surface + "_bumps", picture(surface + "_n"))
	var noise := FastNoiseLite.new()
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.generate_mipmaps = true
	texture.noise = noise
	mat.set_shader_parameter(&"noise", texture)
	return mat
