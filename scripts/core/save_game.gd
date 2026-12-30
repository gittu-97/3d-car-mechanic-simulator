class_name SaveGame
extends RefCounted
## Reads and writes the single save file. The previous save is kept as a backup.

const ASIDE := ".unreadable"

## One function (data: Dictionary) -> Dictionary per change of the format: the first turns
## version 1 into 2, and so on. Entries that may simply be missing need no step.
static var steps: Array[Callable] = []
## What the player should know about the last read(), or an empty string.
static var notice := ""

## Empty disables saving; tests point this at their own file.
static var path := "user://savegame.json"


static func version() -> int:
	return steps.size() + 1


static func write(data: Dictionary) -> bool:
	if path == "":
		return false
	data["version"] = version()
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write save: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	# Swap files only after the new one is complete, so a crash cannot destroy the save.
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(temp, path) == OK


## Returns an empty dictionary when there is nothing usable. Entries of the wrong kind are
## left out. A file that cannot be used at all is put aside, not overwritten.
static func read() -> Dictionary:
	notice = ""
	if path == "":
		return {}
	for candidate: String in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var data := _open(candidate)
		if not data.is_empty():
			if notice != "":
				notice = "The last save could not be read. The one before it was loaded"
			return data
		push_warning("Ignoring unusable save file %s" % candidate)
		notice = "The save could not be read. It was kept as a file ending in %s" % ASIDE
		DirAccess.rename_absolute(candidate, candidate + ASIDE)
	return {}


static func _open(file: String) -> Dictionary:
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(file)) != OK or not parser.data is Dictionary:
		return {}
	var data := upgrade(parser.data)
	if data.is_empty():
		return {}
	var dropped := PackedStringArray()
	data = SaveData.clean(data, SaveData.GAME, dropped)
	if not dropped.is_empty():
		push_warning("Left out of the save, not of the expected kind: %s" % ", ".join(dropped.slice(0, 12)))
	# Without a car it is no game, and the backup may still have one
	return data if CarCatalog.IDS.has(StringName(data.get("car", {}).get("model", ""))) else {}


## Brings data of an older version up to date; empty when the version is unknown or newer.
static func upgrade(data: Dictionary) -> Dictionary:
	var found: Variant = data.get("version")
	if not (found is float or found is int) or found < 1 or found > version():
		return {}
	for i in range(int(found) - 1, steps.size()):
		data = steps[i].call(data)
		data["version"] = i + 2
	return data


static func erase() -> void:
	for candidate: String in [path, path + ".bak", path + ".tmp", path + ASIDE, path + ".bak" + ASIDE]:
		if path != "" and FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)


## False for places outside the city, far below the ground or inside a building (saves from before it was built).
static func is_in_town(at: Vector3) -> bool:
	return absf(at.x) < World.HALF and absf(at.z) < World.HALF and at.y > -3.0 and at.y < 60.0 and not City.is_built(at, 0.4)


static func pack_transform(value: Transform3D) -> Array:
	var q := value.basis.get_rotation_quaternion()
	var o := value.origin
	return [o.x, o.y, o.z, q.x, q.y, q.z, q.w]


static func unpack_transform(value: Variant, fallback: Transform3D) -> Transform3D:
	if not value is Array or value.size() != 7:
		return fallback
	var q := Quaternion(value[3], value[4], value[5], value[6])
	if q.length_squared() < 0.5:
		return fallback
	var at := Vector3(value[0], value[1], value[2])
	return Transform3D(Basis(q.normalized()), at) if is_in_town(at) else fallback
