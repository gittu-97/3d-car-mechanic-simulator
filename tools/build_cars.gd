extends SceneTree
## Second half of making the modelled cars, after tools/build_cars.py and an import:
##   godot --headless --path . -s tools/build_cars.gd -- <work folder> [car ...]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	for file in DirAccess.get_files_at(args[0]):
		var name := file.trim_suffix(".json")
		if file.ends_with(".json") and FileAccess.file_exists(args[0].path_join(name + ".bin")) and (args.size() < 2 or name in args):
			_build(args[0].path_join(name), name)
	quit()


func _build(path: String, name: String) -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	var blob := FileAccess.get_file_as_bytes(path + ".bin")
	var kit := CarKit.new()
	var player: bool = info.has("mirror_inner")
	for piece: String in info.pieces:
		if piece == "wheel":
			kit.wheel = _mesh(info.pieces[piece], blob, true)
		elif player:
			kit.pieces[StringName(piece)] = _mesh(info.pieces[piece], blob, false)
	kit.shell = _mesh(info.shell, blob, true)
	for mark: String in ["steering", "mirror_left", "mirror_right", "mirror_inner", "plate_front", "plate_rear"]:
		if info.has(mark):
			var entry := {}
			for key: String in info[mark]:
				var value: Variant = info[mark][key]
				entry[StringName(key)] = Vector3(value[0], value[1], value[2]) if value is Array else value
			kit.marks[StringName(mark)] = entry
	kit.size = kit.shell.get_aabb().size
	kit.low = kit.shell.get_aabb().position
	ResourceSaver.save(kit, CarKit.FOLDER % name, ResourceSaver.FLAG_COMPRESS)
	print(name, " ", kit.pieces.size(), " pieces, shell ", kit.shell.get_surface_count(), " surfaces")


func _mesh(kinds: Dictionary, blob: PackedByteArray, far: bool) -> ArrayMesh:
	var importer := ImporterMesh.new()
	for kind: String in kinds:
		var start := int(kinds[kind][0])
		var count := int(kinds[kind][1])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = blob.slice(start, start + count * 12).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = blob.slice(start + count * 12, start + count * 24).to_vector3_array()
		arrays[Mesh.ARRAY_TEX_UV] = blob.slice(start + count * 24, start + count * 32).to_vector2_array()
		arrays[Mesh.ARRAY_INDEX] = blob.slice(start + count * 32, start + count * 32 + int(kinds[kind][2]) * 4).to_int32_array()
		if kind == "tire_mud":  # the only one with a relief picture
			var tool := SurfaceTool.new()
			tool.create_from_arrays(arrays)
			tool.generate_tangents()
			arrays = tool.commit_to_arrays()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, kind)
	if far:
		importer.generate_lods(60.0, 25.0, [])
	return importer.get_mesh()
