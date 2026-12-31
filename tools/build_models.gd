extends SceneTree
## Makes the props in assets/models from the downloaded CC0 models (docs/ASSET_LIST.md):
## joined into one mesh each, thinned out to `most` triangles and with simpler versions for the distance.
##   godot --headless --path . -s tools/build_models.gd -- <downloads> [name ...]
## Run tools/build_models.py first, then import. Models stand on the ground at the origin, their middle over it.

const OUT := "res://assets/models/"
## name: [download, most triangles, only these nodes ("" = all, "!" = without), turned (degrees)]
const MODELS := {
	"tool_chest": ["metal_tool_chest", 7000, "", Vector3.ZERO],
	"tool_cart": ["tool_cart", 9000, "", Vector3.ZERO],
	"toolbox": ["metal_toolbox", 6000, "", Vector3.ZERO],
	"rack": ["worn_metal_rack", 3000, "", Vector3.ZERO],
	"vise": ["bench_vice_01", 2900, "", Vector3.ZERO],
	"drill_press": ["drill_press_01", 9000, "", Vector3.ZERO],
	"compressor": ["old_military_compressor", 14000, "", Vector3.ZERO],
	"extinguisher": ["korean_fire_extinguisher_01", 5000, "", Vector3.ZERO],
	"drum_red": ["Barrel_01", 2700, "", Vector3.ZERO],
	"drum_plastic": ["Barrel_02", 2700, "", Vector3.ZERO],
	"drum_blue": ["barrel_03", 1500, "", Vector3.ZERO],
	"carton": ["cardboard_box_01", 1800, "", Vector3.ZERO],
	"tire": ["old_tyre", 2900, "", Vector3(90, 0, 0)],
	"hand_truck": ["hand_truck", 5000, "", Vector3.ZERO],
	"ladder": ["wooden_ladder_02", 4000, "", Vector3.ZERO],
	"lamp": ["mounted_fluorescent_lights", 2000, "lights_g", Vector3.ZERO],
	"crate": ["plastic_crate_02", 4000, "", Vector3.ZERO],
	"stool": ["metal_stool_02", 4000, "", Vector3.ZERO],
	"fuse_box": ["power_box_01", 5000, "", Vector3.ZERO],
	"broom": ["plastic_broom", 5000, "", Vector3.ZERO],
	"oil_can": ["small_oil_can_01", 4000, "", Vector3.ZERO],
	"spray_cans": ["spray_paint_bottles", 3000, "", Vector3.ZERO],
	"wrench": ["combination_wrench", 2000, "", Vector3.ZERO],
	"ratchet": ["ratchet_wrench", 4500, "", Vector3.ZERO],
	"screwdriver": ["screwdriver", 2500, "", Vector3.ZERO],
	"flat_screwdriver": ["flathead_screwdriver", 2000, "", Vector3.ZERO],
	"multimeter": ["retro_multimeter", 3000, "!cables", Vector3.ZERO],
	"jerrycan": ["metal_jerrycan_green", 6000, "", Vector3.ZERO],
	"adjustable_wrench": ["adjustable_wrench", 3000, "", Vector3.ZERO],
	"pipe_wrench": ["pipe_wrench", 4000, "", Vector3.ZERO],
	"pliers": ["tongue_groove_pliers", 2700, "", Vector3.ZERO],
	"hammer": ["cross_pein_hammer", 2200, "", Vector3.ZERO],
	"crowbar": ["crowbar_01", 1500, "", Vector3.ZERO],
	"drill": ["Drill_01", 3000, "", Vector3.ZERO],
	"hydrant": ["fire_hydrant", 7000, "!aged", Vector3.ZERO],
	"barrier": ["concrete_road_barrier_02", 1500, "", Vector3.ZERO],
	"trashbag": ["trashbag", 2000, "", Vector3.ZERO],
	"trash_can": ["metal_trash_can", 4000, "!rust", Vector3.ZERO],
	"trash_can_rusty": ["metal_trash_can", 4500, "rust", Vector3.ZERO],
	"bench": ["modular_street_seating", 9000, "bench", Vector3.ZERO],
	"fence": ["modular_chainlink_fence", 1200, "fence", Vector3.ZERO],
	"fence_post": ["modular_chainlink_fence", 500, "post", Vector3.ZERO],
	# Along the desert road; pictures from tools/build_desert.mjs
	"boulders": ["namaqualand_boulder_02", 3500, "", Vector3.ZERO],
	"boulder_tall": ["namaqualand_boulder_03", 2000, "", Vector3.ZERO],
	"boulder_flat": ["namaqualand_boulder_05", 2000, "", Vector3.ZERO],
	"boulder_dark": ["namaqualand_boulder_06", 2000, "", Vector3.ZERO],
	"outcrop": ["namaqualand_cliff_01", 5000, "", Vector3.ZERO],
	"scrub_a": ["wild_rooibos_bush", 9000, "bush_c", Vector3.ZERO],
	"scrub_b": ["wild_rooibos_bush", 9000, "bush_d", Vector3.ZERO],
	"scrub_c": ["wild_rooibos_bush", 9000, "bush_e", Vector3.ZERO],
	"dry_shrub": ["shrub_02", 5300, "02_d", Vector3.ZERO],
	"quiver_tree": ["quiver_tree_02", 9000, "", Vector3.ZERO],
	"dead_trunk": ["dead_quiver_trunk", 1500, "", Vector3.ZERO],
	"dry_branch": ["dry_branches_medium_01", 1500, "01_c", Vector3.ZERO],
	"power_pole": ["modular_electricity_poles", 4000, "preset_02", Vector3.ZERO],
	"day_bed": ["vintage_day_bed", 2800, "", Vector3.ZERO],
	"television": ["television_02", 2400, "", Vector3.ZERO],
	"stove": ["electric_stove", 4000, "", Vector3.ZERO],
	"sofa": ["sofa_02", 2800, "", Vector3.ZERO],
	"picnic_table": ["wooden_picnic_table", 3500, "", Vector3.ZERO],
	"plastic_chair": ["plastic_monobloc_chair_01", 2500, "", Vector3.ZERO],
	"steel_shelves": ["steel_frame_shelves_01", 2500, "", Vector3.ZERO],
	"bar_stool": ["bar_chair_round_01", 3500, "", Vector3.ZERO],
	"wooden_table": ["painted_wooden_table", 700, "", Vector3.ZERO],
	"wooden_chair": ["painted_wooden_chair_01", 800, "", Vector3.ZERO],
	"cabinet": ["painted_wooden_cabinet", 2300, "", Vector3.ZERO],
	"payphone": ["korean_public_payphone_01", 6000, "", Vector3.ZERO],
	"covered_car": ["covered_car", 6000, "", Vector3.ZERO],
	"milk": ["long_life_food", 1500, "milk", Vector3.ZERO],
	"tomatoes": ["long_life_food", 1500, "tomatoes", Vector3.ZERO],
	"beans": ["long_life_food", 1500, "beans", Vector3.ZERO],
	"sardines": ["long_life_food", 1500, "sardines", Vector3.ZERO],
	"water_jug": ["plastic_bottle_gallon", 3000, "", Vector3.ZERO],
	"medical_box": ["medical_box", 3000, "", Vector3.ZERO],
	"pistol": ["service_pistol", 5000, "", Vector3.ZERO],
	"baseball_bat": ["baseball_bat", 1500, "", Vector3.ZERO],
	"ammo_box": ["ammo_box", 2500, "", Vector3.ZERO],
	"gas_bottle": ["propane_tank", 3000, "", Vector3.ZERO],
	"fire_pit": ["stone_fire_pit", 3000, "", Vector3.ZERO],
	"generator": ["portable_generator", 9000, "", Vector3.ZERO],
	"boombox": ["boombox", 4000, "", Vector3.ZERO],
	"flashlight": ["signal_flashlight", 3000, "", Vector3.ZERO],
}
## Where a material and its pictures do not have the same name
const PICTURES := {
	"boulder_02": "namaqualand_boulder_02", "boulder_03": "namaqualand_boulder_03", "drone_rock_01": "namaqualand_cliff_01", "Bar Chair": "bar_chair_round_01",
	"wild_rooibos_bush_twigs": "wild_rooibos_bush", "wild_rooibos_bush_leaves": "wild_rooibos_bush", "wooden_picnic_table_table": "wooden_picnic_table_top",
	"boombox_speakers": "boombox", "signal_flashlight_light": "signal_flashlight",
}
const TOO_LARGE := {"steel_shelves": 0.1}  ## downloads in other units
## Left as they are: their many small leaves would not survive thinning out
const LEAFY := ["wild_rooibos_bush", "shrub_02"]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	for name: String in MODELS:
		if args.size() < 2 or name in args:
			_make(name, args[0])
	quit()


func _make(name: String, root: String) -> void:
	var data: Array = MODELS[name]
	var source: String = data[0]
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file("%s/%s/%s_1k.gltf" % [root, source, source], state) != OK:
		push_error("cannot read " + source)
		return
	var scene := document.generate_scene(state) as Node3D
	var tools := {}  # material name -> SurfaceTool
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var place: Variant = _placed(name, node, data[2])
		if place == null:
			continue
		for i in node.mesh.get_surface_count():
			var kind := node.mesh.surface_get_material(i).resource_name
			kind = PICTURES.get(kind, kind)
			if kind.ends_with("_glass") and source != "mounted_fluorescent_lights" or kind.ends_with("_paper"):
				continue
			if not tools.has(kind):
				tools[kind] = SurfaceTool.new()
			(tools[kind] as SurfaceTool).append_from(node.mesh, i, place)
	scene.free()
	var turn := Transform3D(Basis.from_euler(data[3] * PI / 180.0), Vector3.ZERO).scaled(Vector3.ONE * TOO_LARGE.get(name, 1.0))
	var all := {}
	var total := 0
	for kind: String in tools:
		var arrays := (tools[kind] as SurfaceTool).commit_to_arrays()
		arrays[Mesh.ARRAY_VERTEX] = turn * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		arrays[Mesh.ARRAY_NORMAL] = Transform3D(turn.basis.orthonormalized(), Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
		all[kind] = arrays
		total += _triangles(arrays)
	var box := AABB()
	for kind: String in all:
		all[kind] = _thinned(all[kind], int(float(data[1]) * _triangles(all[kind]) / total))
		if source in LEAFY:
			all[kind][1] = {}
		for v: Vector3 in all[kind][0][Mesh.ARRAY_VERTEX]:
			box = AABB(v, Vector3.ZERO) if box == AABB() else box.expand(v)
	var foot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var result := ImporterMesh.new()
	var count := 0
	for kind: String in all:
		var arrays: Array = all[kind][0]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			verts[i] -= foot
		arrays[Mesh.ARRAY_VERTEX] = verts
		count += _triangles(arrays)
		result.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], all[kind][1], _material(source, kind), kind)
	var mesh := result.get_mesh()
	ResourceSaver.save(mesh, OUT + name + ".res", ResourceSaver.FLAG_COMPRESS)
	print("%-18s %6d -> %5d triangles, %d surfaces, size %s" % [name, total, count, mesh.get_surface_count(), mesh.get_aabb().size.snappedf(0.001)])


static func _triangles(arrays: Array) -> int:
	return (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


## Where a part goes, or null to leave it out. The sheets of the modular sets are taken apart here.
func _placed(name: String, node: MeshInstance3D, wanted: String) -> Variant:
	var at := node.transform
	var parent := node.get_parent() as Node3D
	while parent:  # parts can hang on other parts
		at = parent.transform * at
		parent = parent.get_parent() as Node3D
	var id := String(node.name)
	match name:
		"bench":  # seat and back on two pairs of legs
			match id:
				"seat", "seat_back", "crossbar", "back_support_r", "back_support_l":
					return at.translated(Vector3(1.16, 0, 0))
				"legs_single":
					return Transform3D(at.basis, Vector3(-0.93, 0, 0))
				"legs_double":
					return Transform3D(at.basis, Vector3(0.93, 0, 0))
				"arm_rest_01":
					return Transform3D(at.basis, Vector3(-0.93, at.origin.y, 0))
				_:
					return null
		"fence":
			return Transform3D.IDENTITY if id == "modular_chainlink_fence_double" else null
		"fence_post":
			return Transform3D.IDENTITY if id == "modular_chainlink_post_middle" else null
		"trash_can", "trash_can_rusty":
			if id.contains("rust") != (name == "trash_can_rusty"):
				return null
			if id.ends_with("lid"):  # closed instead of leaning beside it
				return Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.5 if name == "trash_can" else -0.5, 0.86, 0))
			return at
		"pistol":
			return at if id.ends_with("_a") else null
	if wanted.begins_with("!"):
		return null if id.contains(wanted.substr(1)) else at
	return at if wanted == "" or id.contains(wanted) else null


## [arrays, simpler versions]: the first version with at most `most` triangles becomes the full one.
func _thinned(arrays: Array, most: int) -> Array:
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_tangents()
	arrays = tool.commit_to_arrays()
	var work := ImporterMesh.new()
	work.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	work.generate_lods(60.0, 25.0, [])
	var full: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var lods := {}
	for i in work.get_surface_lod_count(0):
		var indices := work.get_surface_lod_indices(0, i)
		if full.size() > most * 3 * 1.35:
			full = indices
		elif indices.size() > 90 and indices.size() < full.size() * 0.8:
			lods[work.get_surface_lod_size(0, i)] = indices
	# Points that only the left out triangles used go too
	var fresh := PackedInt32Array()
	fresh.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	fresh.fill(-1)
	var kept := PackedInt32Array()
	for list: PackedInt32Array in [full] + lods.values():
		for i in list:
			if fresh[i] < 0:
				fresh[i] = kept.size()
				kept.append(i)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for kind: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
		var from: Variant = arrays[kind]
		var to: Variant = PackedVector2Array() if kind == Mesh.ARRAY_TEX_UV else PackedVector3Array()
		for i in kept:
			to.append(from[i])
		out[kind] = to
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var turned := PackedFloat32Array()
	for i in kept:
		turned.append_array(tangents.slice(i * 4, i * 4 + 4))
	out[Mesh.ARRAY_TANGENT] = turned
	var renumber := func(list: PackedInt32Array) -> PackedInt32Array:
		var result := PackedInt32Array()
		result.resize(list.size())
		for i in list.size():
			result[i] = fresh[list[i]]
		return result
	out[Mesh.ARRAY_INDEX] = renumber.call(full)
	for size: float in lods:
		lods[size] = renumber.call(lods[size])
	return [out, lods]


func _material(source: String, kind: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var glow := kind.ends_with("lights_glass")
	var files := kind.trim_suffix("_glass").trim_suffix("_bristles")
	if source == "Barrel_01":
		files = "Barrel_01_explosive"
	var folder := OUT + "textures/" + files
	var clear := ResourceLoader.exists(folder + "_diff.png")
	mat.resource_name = kind
	mat.albedo_texture = load(folder + ("_diff.png" if clear else "_diff.jpg"))
	mat.normal_enabled = true
	mat.normal_texture = load(folder + "_nor_gl.jpg")
	var packed: Texture2D = load(folder + "_arm.jpg")
	mat.roughness_texture = packed
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.metallic = 0.0 if source in ["old_tyre", "cardboard_box_01", "concrete_road_barrier_02", "plastic_crate_02", "trashbag"] or kind.ends_with("timber") else 1.0
	mat.metallic_texture = packed
	mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	var average := Image.load_from_file(ProjectSettings.globalize_path(folder + "_arm.jpg"))
	average.resize(1, 1, Image.INTERPOLATE_LANCZOS)
	mat.ao_enabled = average.get_pixel(0, 0).r > 0.1  # some sets leave this channel empty, which would be black
	mat.ao_texture = packed
	mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.ao_light_affect = 0.3
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if clear and kind != "plastic_broom":
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.35
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if source in LEAFY:
		mat.metallic = 0.0
	if source == "plastic_crate_02":
		mat.albedo_color = Color(1.0, 0.67, 0.0)
	if kind == "modular_chainlink_fence_wire":
		mat.uv1_scale = Vector3(4, 4, 1)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS  # thin wire fades into a veil with distance
	if glow:
		mat.emission_enabled = true
		mat.emission = Color(0.95, 0.97, 1.0)
		mat.emission_energy_multiplier = 7.0
	return mat
