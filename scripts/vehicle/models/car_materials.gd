class_name CarMaterials
extends RefCounted
## Materials of the modelled cars, by the names their surfaces carry. All cars share them.

const FOLDER := "res://assets/cars/textures/%s"
const TRIMS: Array[StringName] = [&"trim", &"trim_gt", &"trim_lt", &"mask", &"cabin", &"cabin_one", &"cabin_gt"]

static var _made: Dictionary[StringName, Material] = {}


static func picture(name: String) -> Texture2D:
	var photo := FOLDER % name + ".jpg"
	return load(photo if ResourceLoader.exists(photo) else FOLDER % name + ".png")


static func of(kind: StringName) -> Material:
	if not _made.has(kind):
		_made[kind] = _make(kind)
	return _made[kind]


static func _make(kind: StringName) -> Material:
	if kind == &"glass":
		return Surfaces.glass()
	if kind == &"liner":
		return MeshBuilder.material(Color(0.035, 0.035, 0.038), 0.8)
	if kind == &"lens":  # clear covers in front of the lamps
		var cover := lamp_picture(Color(1, 1, 1, 0.45))
		cover.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		return cover
	var mat := MeshBuilder.material(Color.WHITE)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if kind in [&"badges", &"badges_two", &"plates"]:
		mat.albedo_texture = picture(kind)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.4
		mat.metallic = 0.0 if kind == &"plates" else 0.6
		mat.roughness = 0.35
		return mat
	mat.albedo_texture = picture(kind)
	var orm := picture("trim_gt_orm" if kind == &"cabin_gt" else String(kind) + "_orm")
	mat.metallic = 1.0
	mat.metallic_texture = orm
	mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	mat.roughness_texture = orm
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	if not String(kind).begins_with("cabin"):  # there the red channel is empty
		mat.ao_enabled = true
		mat.ao_texture = orm
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if kind == &"tire_mud":
		mat.normal_enabled = true
		mat.normal_texture = picture("tire_mud_n")
	return mat


## Coloured glass of the lamps.
static func lamp_picture(tint := Color.WHITE) -> StandardMaterial3D:
	var mat := MeshBuilder.material(tint, 0.12)
	mat.albedo_texture = picture("lens")
	mat.metallic_specular = 0.6
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


## A lamp that can light up: `glow` is what it shines in, on top of its picture.
static func lamp(glow: Color, energy: float, see_through := false) -> StandardMaterial3D:
	var mat := lamp_picture(Color(1.5, 1.5, 1.5, 0.6 if see_through else 1.0))
	if see_through:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = glow
	mat.emission_energy_multiplier = energy
	return mat


## Hands out the materials of a mesh; `own` holds those that belong to one car only.
static func dress(node: MeshInstance3D, own: Dictionary) -> MeshInstance3D:
	var mesh := node.mesh as ArrayMesh
	for i in mesh.get_surface_count():
		var kind := StringName(mesh.surface_get_name(i))
		node.set_surface_override_material(i, own[kind] if own.has(kind) else of(kind))
	return node
