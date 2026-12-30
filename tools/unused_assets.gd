extends SceneTree
## Tree shaking: finds files in assets/ that no script, scene, shader or used resource names, and leaves them out of
## the exported game. Files stay in the project. Names put together in code ("%s_n.jpg") count by their stem.
## godot --headless --path . --script res://tools/unused_assets.gd [-- --write]

const PRESETS := "res://export_presets.cfg"
const KEEP := ["LICENSE", "README", ".txt", ".md"]
const ALWAYS := "tests/*,tools/*,docs/*"
const LISTED := {"res://assets/houses": ["glb", "gltf", "fbx", "tscn"]}  ## folders that the game looks through by itself

var _words: Dictionary[String, bool] = {}


func _init() -> void:
	var assets := _files("res://assets")
	for path in _files("res://scripts") + _files("res://scenes") + _files("res://data") + _files("res://assets/shaders") + PackedStringArray(["res://project.godot"]):
		if path.get_extension() in ["gd", "tscn", "tres", "gdshader", "glsl", "godot"]:
			_read(FileAccess.get_file_as_string(path))
	var used: Dictionary[String, bool] = {}
	var waiting: Array[String] = []
	for path in assets:
		if _is_named(path):
			waiting.append(path)
	while not waiting.is_empty():  # what used things need is used as well
		var path: String = waiting.pop_back()
		if used.has(path):
			continue
		used[path] = true
		for need in ResourceLoader.get_dependencies(path):
			var file := need.get_slice("::", need.get_slice_count("::") - 1)
			if file.begins_with("uid://"):
				file = ResourceUID.uid_to_path(file)
			waiting.append(file)
	var spare := PackedStringArray()
	var size := 0
	for path in assets:
		if not used.has(path) and not KEEP.any(func(part: String) -> bool: return part in path.get_file()):
			spare.append(path)
			size += _shipped(path)
			print("%8d kB  %s" % [_shipped(path) / 1024, path])
	print("%d of %d files are not used, %.1f MB" % [spare.size(), assets.size(), size / 1048576.0])
	if "--write" in OS.get_cmdline_user_args():
		var presets := FileAccess.get_file_as_string(PRESETS)
		var expression := RegEx.create_from_string("exclude_filter=\"[^\"]*\"")
		var list := ALWAYS
		for path in spare:
			list += "," + path.trim_prefix("res://")
		var file := FileAccess.open(PRESETS, FileAccess.WRITE)
		file.store_string(expression.sub(presets, "exclude_filter=\"%s\"" % list, true))
		print("written to export_presets.cfg")
	quit()


static func _files(folder: String) -> PackedStringArray:
	var result := PackedStringArray()
	for name in DirAccess.get_files_at(folder):
		if name.get_extension() not in ["import", "uid"]:
			result.append(folder.path_join(name))
	for name in DirAccess.get_directories_at(folder):
		result.append_array(_files(folder.path_join(name)))
	return result


## Size of what the exported game would carry: the imported file.
static func _shipped(path: String) -> int:
	var settings := ConfigFile.new()
	if settings.load(path + ".import") == OK:
		var total := 0
		for file: String in settings.get_value("deps", "dest_files", []):
			total += FileAccess.get_file_as_bytes(file).size()
		return total
	return FileAccess.get_file_as_bytes(path).size()


func _read(text: String) -> void:
	for found in RegEx.create_from_string("[A-Za-z0-9_]+").search_all(text):
		_words[found.get_string()] = true


func _is_named(path: String) -> bool:
	var stem := path.get_file().get_basename()
	if path.get_extension() in LISTED.get(path.get_base_dir(), []):
		return true
	if _words.has(stem):
		return true
	for k in range(1, stem.length()):  # "driver_%s"
		if stem[k - 1] == "_" and _words.has(stem.left(k)):
			return true
	var cut := stem.rfind("_")
	while cut > 0:  # asphalt_n belongs to asphalt
		stem = stem.left(cut)
		if _words.has(stem) and path.get_file().get_basename().substr(cut) in ["_n", "_r", "_orm", "_a", "_b", "_shape", "_light"]:
			return true
		cut = stem.rfind("_")
	return false
