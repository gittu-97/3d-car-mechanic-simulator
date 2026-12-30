extends Node
## Frame rate at fixed places, for comparing two versions of the game. Uses no save file.
## godot --path . --resolution 1920x1080 res://tests/benchmark.tscn -- --out=C:/some/folder [--graphics=2] [--only=night] [--pictures] [--seconds=3]

const VIEWS := [  # name, camera, target, hour, weather
	["garage_inside", Vector3(-3.0, 1.7, -19.6), Vector3(1.5, 0.9, -24.0), 10.0, 0],
	["garage_door", Vector3(12, 1.8, 6), Vector3(-6, 3, -22), 10.0, 0],
	["broadway", Vector3(-20, 1.8, 1.5), Vector3(40, 6, 0), 10.0, 0],
	["crossing", Vector3(24, 2.2, 7.6), Vector3(56, 11, -9), 10.0, 0],
	["avenue", Vector3(38, 1.7, 30), Vector3(42, 16, -90), 15.0, 0],
	["midtown", Vector3(166, 1.7, -30), Vector3(171, 24, -150), 10.0, 0],
	["soho", Vector3(38, 1.7, 118), Vector3(52, 9, 80), 10.0, 0],
	["village", Vector3(-60, 1.7, 101), Vector3(-100, 3.5, 92), 10.0, 0],
	["park", Vector3(-120, 1.8, -70), Vector3(40, 30, -90), 10.0, 0],
	["pond", Vector3(-125, 2.6, -168), Vector3(-150, 0, -185), 10.0, 0],
	["air", Vector3(-40, 70, 60), Vector3(60, 25, -30), 10.0, 0],
	["dusk", Vector3(-20, 1.8, 1.5), Vector3(40, 6, 0), 18.2, 0],
	["night_crossing", Vector3(24, 2.2, 7.6), Vector3(56, 11, -9), 22.5, 0],
	["night_avenue", Vector3(38, 1.7, 30), Vector3(42, 16, -90), 22.5, 0],
	["rain_broadway", Vector3(-20, 1.8, 1.5), Vector3(40, 6, 0), 10.0, 2],
	["rain_night", Vector3(24, 2.2, 7.6), Vector3(56, 11, -9), 22.5, 2],
	["fog_morning", Vector3(-20, 1.8, 1.5), Vector3(40, 6, 0), 8.0, 4],
]

var _out := ""
var _only := ""
var _seconds := 3.0
var _pictures := false
var _camera := Camera3D.new()
var main: Main


func _ready() -> void:
	Settings.persist = false
	GameInput.reset()
	SaveGame.path = ""
	Settings.master_volume = 0.0
	Settings.traffic = 1.0
	Settings.graphics = Settings.Graphics.HIGH
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--graphics="):
			Settings.graphics = int(arg.trim_prefix("--graphics="))
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=")
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg == "--pictures":
			_pictures = true
	Settings.commit()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	seed(1)
	var begin := Time.get_ticks_msec()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var loading := Time.get_ticks_msec() - begin
	_camera.far = 1600.0
	_camera.fov = 72.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)
	main.pause_menu.pause_on_focus_loss = false
	main.hud.visible = false
	main.world.climate.automatic = false
	main.world.climate.clock_running = false
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	await get_tree().create_timer(2.0).timeout
	print("start %d ms, size %s, %s" % [loading, get_viewport().get_visible_rect().size, RenderingServer.get_video_adapter_name()])
	print("%-16s %6s %6s %7s %7s %7s %7s %6s %9s" % ["view", "fps", "1%low", "script", "physics", "cpu ms", "gpu ms", "draws", "triangles"])
	var sum := 0.0
	var count := 0
	for view: Array in VIEWS:
		if _only != "" and not RegEx.create_from_string(_only).search(view[0]):
			continue
		sum += await _measure(view)
		count += 1
	await _drive()
	print("average frame %.2f ms = %.0f fps" % [sum / count, 1000.0 * count / sum])
	print("memory: video %.0f MB, textures %.0f MB, buffers %.0f MB" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0])
	get_tree().quit()


func _measure(view: Array) -> float:
	var climate := main.world.climate
	climate.set_weather(view[4], true)
	climate.set_hours(view[3])
	var back: Vector3 = (view[1] - view[2]) * Vector3(1, 0, 1)
	if view[0] == "garage_inside":
		main.player.place(Vector3(-3.0, 0.05, -18.2), view[2])
	else:
		main.player.place(view[1] * Vector3(1, 0, 1) + back.normalized() * 4.0 + Vector3(0, 0.3, 0), view[2])
	main.traffic.rng.seed = 7
	main.people._rng.seed = 7
	main.traffic.populate()
	main.people.populate()
	_camera.global_position = view[1]
	_camera.look_at(view[2])
	_camera.make_current()
	await get_tree().create_timer(1.6).timeout
	return await _sample(view[0])


## Times every frame for a while.
func _sample(title: String) -> float:
	var frames: Array[float] = []
	var cpu := 0.0
	var gpu := 0.0
	var script := 0.0
	var physics := 0.0
	var viewport := get_viewport().get_viewport_rid()
	var begin := Time.get_ticks_usec()
	var last := begin
	while Time.get_ticks_usec() - begin < _seconds * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewport) + RenderingServer.get_frame_setup_time_cpu()
		script += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	var mean := (last - begin) / 1000.0 / frames.size()
	frames.sort()
	var slow := frames.slice(-maxi(1, frames.size() / 100))
	var low: float = slow.reduce(func(a: float, b: float) -> float: return a + b) / slow.size()
	print("%-16s %6.0f %6.0f %7.2f %7.2f %7.2f %7.2f %6d %9d" % [title, 1000.0 / mean, 1000.0 / low, script / frames.size(), physics / frames.size(), cpu / frames.size(), gpu / frames.size(),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	if _pictures and _out != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(_out.path_join(title + ".jpg"), 0.9)
	return mean


## A camera that moves through the streets like a car: shows what a still view hides.
func _drive() -> void:
	if _only != "" and not RegEx.create_from_string(_only).search("drive"):
		return
	main.world.climate.set_weather(Climate.Weather.CLEAR, true)
	main.world.climate.set_hours(10.0)
	main.player.place(Vector3(-40, 0.3, 8), Vector3(0, 1, 0))
	main.traffic.populate()
	var way := create_tween()
	_camera.global_position = Vector3(-150, 1.4, 2.4)
	_camera.look_at(Vector3(0, 1.4, 2.4))
	way.tween_property(_camera, "global_position:x", -150 + 15.0 * (_seconds * 2.0 + 1.0), _seconds * 2.0 + 1.0)
	await get_tree().create_timer(0.5).timeout
	var was := _seconds
	_seconds *= 2.0
	await _sample("drive")
	_seconds = was
	way.kill()
