class_name VehicleAudio
extends Node3D
## Engine, tire and body sounds for the parent vehicle, driven by simulation state.

const ENGINE_BASE_RPM := 1500.0

var _players: Dictionary[StringName, AudioStreamPlayer3D] = {}
var _last_blink := false
@onready var _vehicle: Vehicle = get_parent()


func _ready() -> void:
	_add_loop(&"engine_soft", SoundBank.engine(0.25))
	_add_loop(&"engine_hard", SoundBank.engine(1.0))
	_add_loop(&"starter", SoundBank.starter())
	_add_loop(&"skid", SoundBank.skid())
	_add_loop(&"roll", SoundBank.rumble())
	_add_loop(&"horn", SoundBank.horn())
	_add_loop(&"spray", SoundBank.hiss())
	for key: StringName in [&"clunk", &"crash", &"tick", &"gear", &"shutdown", &"thump", &"bang"]:
		_add(key, SoundBank.one_shot(key))
	await _vehicle.ready
	_vehicle.engine.stopped.connect(func(_stalled: bool) -> void: _shot(&"shutdown", 0.7))
	_vehicle.engine.start_failed.connect(func(clicked: bool) -> void: _shot(&"tick" if clicked else &"shutdown", 0.8))
	_vehicle.gearbox.shifted.connect(func(_gear: int) -> void: _shot(&"gear", 0.35))
	_vehicle.impact.connect(func(delta: float) -> void: _shot(&"crash", clampf(delta / 8.0, 0.15, 1.0)))
	_vehicle.jolted.connect(func(strength: float, wheel: VehicleWheel) -> void:
		_shot(&"bang" if wheel.on_thing is RoadRelief.Hole else &"thump", 0.15 + 0.75 * strength))
	for panel: HingedPanel in _vehicle.model.panels.values():
		panel.moved.connect(_on_panel_moved.bind(panel))


func _on_panel_moved(opening: bool, panel: HingedPanel) -> void:
	if not opening:
		await get_tree().create_timer(panel.duration * 0.9).timeout
	_shot(&"clunk", 0.35 if opening else 0.8)


func _add(key: StringName, stream: AudioStream) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.unit_size = 6.0
	player.max_distance = 120.0
	player.position = Vector3(0, 0.6, -0.6)
	add_child(player)
	_players[key] = player


func _add_loop(key: StringName, stream: AudioStream) -> void:
	_add(key, stream)
	_players[key].volume_linear = 0.0


func _shot(key: StringName, volume: float) -> void:
	_players[key].volume_linear = volume
	_players[key].pitch_scale = randf_range(0.95, 1.05)
	_players[key].play()


func _loop(key: StringName, volume: float, pitch := 1.0) -> void:
	var player := _players[key]
	if volume < 0.005:
		if player.playing:
			player.stop()
		return
	player.volume_linear = volume
	player.pitch_scale = clampf(pitch, 0.1, 6.0)
	if not player.playing:
		player.play()


func _physics_process(_dt: float) -> void:
	var engine := _vehicle.engine
	var running := engine.is_running()
	var pitch := engine.rpm() / ENGINE_BASE_RPM
	var load_mix := engine.load_factor if running else 0.0
	var level := 0.35 + 0.35 * clampf(engine.rpm() / 6000.0, 0.0, 1.0)
	# A holed exhaust is louder; a misfire is heard as a gap.
	level *= 1.0 + 0.6 * (1.0 - _vehicle.condition.effect(&"exhaust", 0.0))
	if engine.is_misfiring():
		level *= 0.25
	_loop(&"engine_soft", level * (1.0 - 0.6 * load_mix) if running else 0.0, pitch)
	_loop(&"engine_hard", level * load_mix if running else 0.0, pitch)
	_loop(&"starter", 0.5 if engine.state == EngineSim.State.CRANKING else 0.0)

	var skid := 0.0
	var loose := false
	for wheel in _vehicle.wheels:
		skid = maxf(skid, wheel.slip_speed)
		loose = loose or (wheel.grounded and SurfaceMap.is_loose(wheel.surface))
	var speed := _vehicle.linear_velocity.length()
	_loop(&"skid", 0.0 if loose else clampf(skid / 8.0, 0.0, 0.6), 0.9 + clampf(skid / 40.0, 0.0, 0.3))
	_loop(&"roll", clampf(speed / 40.0, 0.0, 0.5) * (1.8 if loose else 1.0), 0.6 + speed / 50.0)
	_loop(&"horn", 0.6 if _vehicle.horn else 0.0)
	_loop(&"spray", 0.0 if loose else clampf(speed / 30.0, 0.0, 0.7) * smoothstep(0.25, 0.8, SurfaceMap.wetness), 0.8 + speed / 80.0)
	if _vehicle.indicator_lit() != _last_blink:
		_last_blink = _vehicle.indicator_lit()
		_shot(&"tick", 0.25)
