class_name Ambience
extends Node
## What the city sounds like when nothing happens: traffic far away, wind, birds in the park by day and
## crickets by night. Every sound is synthesised by SoundBank.

const ROOM := &"Room"  ## audio bus with the echo of the garage

var world: World
var levels: Dictionary[StringName, float] = {}
var _players: Dictionary[StringName, AudioStreamPlayer] = {}
var _bird: AudioStreamPlayer3D
var _next_bird := 3.0
var _until_check := 0.0
var _rng := RandomNumberGenerator.new()


## The echo is one more bus; things inside an Area3D that names it send a part of their sound there.
static func prepare_room() -> void:
	if AudioServer.get_bus_index(ROOM) >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, ROOM)
	var echo := AudioEffectReverb.new()
	echo.room_size = 0.42
	echo.damping = 0.55
	echo.wet = 0.6
	echo.dry = 0.0
	AudioServer.add_bus_effect(index, echo)


## Makes sounds in this box echo.
static func echo_in(parent: Node3D, center: Vector3, size: Vector3, amount := 0.45) -> void:
	prepare_room()
	var area := Area3D.new()
	area.name = "Echo"
	area.collision_layer = 1 << 15
	area.collision_mask = 0
	area.monitoring = false
	area.reverb_bus_enabled = true
	area.reverb_bus_name = ROOM
	area.reverb_bus_amount = amount
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	node.shape = shape
	node.position = center
	area.add_child(node)
	parent.add_child(area)


func _ready() -> void:
	_rng.randomize()
	for data: Array in [[&"hum", SoundBank.city_hum()], [&"wind", SoundBank.wind()], [&"crickets", SoundBank.crickets()]]:
		var player := AudioStreamPlayer.new()
		player.stream = data[1]
		player.volume_linear = 0.0
		add_child(player)
		_players[data[0]] = player
		levels[data[0]] = 0.0
	_bird = AudioStreamPlayer3D.new()
	_bird.unit_size = 9.0
	_bird.max_distance = 90.0
	add_child(_bird)


## How green it is around here, 0..1.
static func nature(at: Vector3) -> float:
	var park := Rect2(-292, -206, 318, 160)
	var p := Vector2(at.x, at.z)
	return smoothstep(70.0, 0.0, p.distance_to(p.clamp(park.position, park.end)))


func wanted(at: Vector3, sheltered: bool) -> Dictionary[StringName, float]:
	var climate := world.climate
	if climate.desert:
		return _of_the_desert(sheltered)
	var green := nature(at)
	var night := climate.darkness
	var closed := 0.3 if sheltered else 1.0
	var storm := maxf(climate.clouds - 0.7, 0.0) * 1.6 + Climate.rain * 0.5
	return {
		&"hum": (0.16 - 0.09 * green) * lerpf(1.0, 0.65, night) * closed,
		&"wind": (0.05 + 0.06 * green + 0.2 * storm) * closed + clampf(at.y - 12.0, 0.0, 40.0) * 0.004,
		&"crickets": 0.12 * smoothstep(0.7, 1.0, night) * (0.15 + 0.85 * green) * (1.0 - minf(Climate.rain * 4.0, 1.0)) * closed,
	}


## Nothing but wind out there.
func _of_the_desert(sheltered: bool) -> Dictionary[StringName, float]:
	var climate := world.climate
	return {
		&"hum": 0.0,
		&"wind": (0.09 + 0.3 * climate.fog + 0.25 * maxf(climate.clouds - 0.7, 0.0)) * (0.4 if sheltered else 1.0),
		&"crickets": 0.03 * smoothstep(0.7, 1.0, climate.darkness),
	}


func _process(dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_until_check -= dt
	if _until_check <= 0.0:
		_until_check = 0.25
		levels = wanted(camera.global_position, world.garage.is_inside(camera.global_position) and not world.garage.door_open or world.climate.desert and world.climate.is_sheltered(camera.global_position))
	for key in _players:
		var player := _players[key]
		player.volume_linear = lerpf(player.volume_linear, levels[key], 1.0 - exp(-1.5 * dt))
		if player.playing != (player.volume_linear > 0.002):
			player.playing = not player.playing
	_next_bird -= dt
	if _next_bird <= 0.0:
		_next_bird = _rng.randf_range(1.5, 6.0)
		var green := nature(camera.global_position)
		if not world.climate.desert and world.climate.darkness < 0.35 and Climate.rain < 0.1 and _rng.randf() < green + 0.12:
			_bird.stream = SoundBank.bird(_rng.randi() % SoundBank.BIRDS)
			_bird.pitch_scale = _rng.randf_range(0.9, 1.12)
			_bird.volume_linear = _rng.randf_range(0.12, 0.3)
			_bird.global_position = camera.global_position + Vector3(_rng.randf_range(-20, 20), _rng.randf_range(3, 7), _rng.randf_range(-20, 20))
			_bird.play()
