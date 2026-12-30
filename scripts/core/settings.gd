extends Node
## Player preferences, saved to user://settings.cfg (autoload: Settings).

signal changed

enum Graphics { LOW, MEDIUM, HIGH }

var path := "user://settings.cfg"  ## tests point this at their own file

var manual_transmission := false
var auto_clutch := true
var mouse_sensitivity := 0.25  ## degrees per pixel
var stick_speed := 1.0  ## for looking with the gamepad
var invert_stick := false
var master_volume := 0.8
var traffic := 1.0  ## 0..1, how many cars and people are about
var live_mirrors := true
var motion_blur := true  ## only with high graphics
var third_person := false  ## view on foot
var graphics: int = Graphics.HIGH
## Tests turn this off so they never touch the player's own settings file.
var persist := true
var _applied := -1


func _ready() -> void:
	read()


func read() -> void:
	var file := ConfigFile.new()
	if file.load(path) == OK:
		manual_transmission = _stored(file, "driving", "manual_transmission", manual_transmission)
		auto_clutch = _stored(file, "driving", "auto_clutch", auto_clutch)
		mouse_sensitivity = _stored(file, "input", "mouse_sensitivity", mouse_sensitivity)
		stick_speed = _stored(file, "input", "stick_speed", stick_speed)
		invert_stick = _stored(file, "input", "invert_stick", invert_stick)
		GameInput.from_dict(_stored(file, "input", "bindings", {}))
		master_volume = _stored(file, "audio", "master_volume", master_volume)
		traffic = _stored(file, "world", "traffic", traffic)
		live_mirrors = _stored(file, "world", "live_mirrors", live_mirrors)
		motion_blur = _stored(file, "view", "motion_blur", motion_blur)
		third_person = _stored(file, "view", "third_person", third_person)
		graphics = clampi(_stored(file, "view", "graphics", graphics), Graphics.LOW, Graphics.HIGH)
	_apply_audio()
	_apply_graphics()


## The value from the file, or the default when it is missing or of another type.
func _stored(file: ConfigFile, section: String, key: String, default: Variant) -> Variant:
	var value: Variant = file.get_value(section, key, default)
	return value if typeof(value) == typeof(default) else default


func commit() -> void:
	_apply_audio()
	_apply_graphics()
	changed.emit()
	if not persist:
		return
	var file := ConfigFile.new()
	file.set_value("driving", "manual_transmission", manual_transmission)
	file.set_value("driving", "auto_clutch", auto_clutch)
	file.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	file.set_value("input", "stick_speed", stick_speed)
	file.set_value("input", "invert_stick", invert_stick)
	file.set_value("input", "bindings", GameInput.to_dict())
	file.set_value("audio", "master_volume", master_volume)
	file.set_value("world", "traffic", traffic)
	file.set_value("world", "live_mirrors", live_mirrors)
	file.set_value("view", "third_person", third_person)
	file.set_value("view", "graphics", graphics)
	file.set_value("view", "motion_blur", motion_blur)
	var err := file.save(path)
	if err != OK:
		push_warning("Could not save settings: %s" % error_string(err))


func _apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))


## Shadows and edge smoothing; the climate takes care of the rain and the shadow distance.
func _apply_graphics() -> void:
	if graphics == _applied:
		return
	_applied = graphics
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][graphics], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][graphics])
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][graphics])
	RenderingServer.sub_surface_scattering_set_quality([RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED,
			RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_LOW, RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM][graphics])
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW if graphics < 2 else RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 45.0, 90.0)
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if graphics == Graphics.LOW else Viewport.MSAA_2X
