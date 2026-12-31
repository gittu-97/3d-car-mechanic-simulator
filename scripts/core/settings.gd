extends Node
## Player preferences, saved to user://settings.cfg (autoload: Settings).

signal changed

enum Graphics { LOW, MEDIUM, HIGH }
const VIEW: Array[String] = ["depth_of_field", "film_look", "bounced_light", "field_of_view", "vsync", "frame_limit", "show_fps"]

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
var depth_of_field := true  ## only with high graphics
var film_look := true  ## darker corners and grain, from medium graphics up
var bounced_light := false  ## SDFGI, only with high graphics
var field_of_view := 75.0  ## degrees, from top to bottom
var vsync := true
var frame_limit := 250.0  ## frames per second; 250 = none
var show_fps := false
var third_person := false  ## view on foot
var graphics: int = Graphics.HIGH
## Tests turn this off so they never touch the player's own settings file.
var persist := true
var _applied := -1
var _synced := true  ## the project starts with VSync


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
		for key in VIEW:
			set(key, _stored(file, "view", key, get(key)))
		field_of_view = clampf(field_of_view, 60.0, 95.0)
		frame_limit = clampf(frame_limit, 30.0, 250.0)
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
	for key in VIEW:
		file.set_value("view", key, get(key))
	var err := file.save(path)
	if err != OK:
		push_warning("Could not save settings: %s" % error_string(err))


func _apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))


## Not together with bounced light: with MSAA some graphics cards (seen on an RX 6600 XT) leave rows of the depth picture
## empty, and SDFGI, which reads it, turns them into dark lines. SMAA then smooths the edges alone.
func edge_smoothing() -> Viewport.MSAA:
	if graphics == Graphics.LOW or (graphics == Graphics.HIGH and bounced_light):
		return Viewport.MSAA_DISABLED
	return Viewport.MSAA_2X


## Shadows and edge smoothing; the climate takes care of the rain and the shadow distance.
func _apply_graphics() -> void:
	Engine.max_fps = 0 if frame_limit >= 250.0 else int(frame_limit)
	if vsync != _synced and DisplayServer.get_name() != "headless":
		_synced = vsync
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	var msaa := edge_smoothing()
	if get_viewport().msaa_3d != msaa:
		get_viewport().msaa_3d = msaa
	if graphics == _applied:
		return
	_applied = graphics
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][graphics], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][graphics])
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][graphics])
	RenderingServer.sub_surface_scattering_set_quality([RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED,
			RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_LOW, RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM][graphics])
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW if graphics < 2 else RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 45.0, 90.0)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_LOW, true, 0.5, 4, 40.0, 80.0)
	RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_8)
	RenderingServer.environment_set_sdfgi_frames_to_converge(RenderingServer.ENV_SDFGI_CONVERGE_IN_25_FRAMES)
	RenderingServer.environment_set_sdfgi_frames_to_update_light(RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_8_FRAMES)
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_LOW, true)
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if graphics == Graphics.HIGH else Viewport.SCREEN_SPACE_AA_DISABLED  # MSAA leaves steps inside surfaces, such as window grids
