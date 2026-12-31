class_name RoadSaucer
extends Node3D
## Comes at night, far from the city. Follows its victim, lifts it with a beam and drops it. While it glows red
## to gather strength a few shots bring it down. A running radio transmitter keeps it away.

const HOVER := 17.0
const FOLLOW := 26.0  ## m/s at most; a fast car gets away
const LIFT := 7.5
const HARD := 3

enum State { AWAY, COMING, BEAM, WEAK, LEAVING, FALLING }

var state := State.AWAY
var hits := 0
var road: Horizons
var _time := 0.0
var _speed := Vector3.ZERO
var _ring := MeshBuilder.glow(Color(0.3, 1.0, 0.55), 3.0)
var _beam := MeshInstance3D.new()
var _light := SpotLight3D.new()
var _hum := AudioStreamPlayer3D.new()


func _init() -> void:
	var hull := MeshBuilder.new()
	hull.lathe(PackedVector2Array([Vector2(0, -0.7), Vector2(1.6, -0.62), Vector2(4.4, -0.1), Vector2(4.6, 0.08), Vector2(4.3, 0.24), Vector2(1.9, 0.8), Vector2(0, 0.95)]), Vector3.ZERO, Vector3.UP, 48)
	hull.instance(MeshBuilder.material(Color(0.5, 0.52, 0.55), 0.28, 0.85), self, "Hull")
	var dome := MeshBuilder.new()
	dome.lathe(PackedVector2Array([Vector2(1.55, 0.75), Vector2(1.35, 1.35), Vector2(0.8, 1.8), Vector2(0, 1.95)]), Vector3.ZERO, Vector3.UP, 32)
	dome.instance(MeshBuilder.material(Color(0.2, 0.35, 0.3), 0.08, 0.6), self, "Dome")
	var lamps := MeshBuilder.new()
	for i in 14:
		var a := i / 14.0 * TAU
		lamps.rounded(Vector3(cos(a) * 3.5, -0.34, sin(a) * 3.5), Vector3(0.34, 0.2, 0.34), 0.08)
	lamps.lathe(PackedVector2Array([Vector2(1.3, -0.68), Vector2(1.2, -0.74), Vector2(0, -0.76)]), Vector3.ZERO, Vector3.UP, 32)
	lamps.instance(_ring, self, "Lamps")
	var cone := MeshBuilder.new()
	cone.lathe(PackedVector2Array([Vector2(1.1, -0.8), Vector2(3.4, -HOVER)]), Vector3.ZERO, Vector3.UP, 32)
	var haze := MeshBuilder.material(Color(0.4, 1.0, 0.65, 0.09), 1.0)
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam.mesh = cone.mesh(haze)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	_light.rotation.x = -PI * 0.5
	_light.position.y = -0.9
	_light.spot_range = 30.0
	_light.spot_angle = 14.0
	_light.light_color = Color(0.45, 1.0, 0.65)
	_light.light_energy = 9.0
	add_child(_light)
	_hum.stream = SoundBank.saucer()
	_hum.unit_size = 16.0
	_hum.max_distance = 260.0
	add_child(_hum)
	var body := StaticBody3D.new()
	body.name = "Target"
	body.collision_layer = Layers.PEOPLE
	var shape := CollisionShape3D.new()
	var disc := CylinderShape3D.new()
	disc.radius = 4.5
	disc.height = 1.8
	shape.shape = disc
	body.add_child(shape)
	add_child(body)


func _ready() -> void:
	hide_away()


func hide_away() -> void:
	state = State.AWAY
	visible = false
	set_physics_process(false)
	position = Vector3(DesertMap.MIDDLE, -200, 0)
	if _hum.is_inside_tree():
		_hum.stop()


func come(from: Vector3) -> void:
	global_position = from
	reset_physics_interpolation()
	hits = 0
	visible = true
	rotation = Vector3.ZERO
	_hum.play()
	set_physics_process(true)
	_go(State.COMING)


func _go(next: State) -> void:
	state = next
	_time = 0.0
	var color := Color(1.0, 0.12, 0.06) if next == State.WEAK or next == State.FALLING else Color(0.3, 1.0, 0.55)
	_ring.albedo_color = color
	_ring.emission = color
	_beam.visible = next == State.BEAM
	_light.visible = next == State.BEAM or next == State.WEAK
	_light.light_color = color.lerp(Color.WHITE, 0.25)


## Returns whether the shot did anything.
func shot() -> bool:
	if state != State.WEAK:
		return false
	hits += 1
	Effects.burst(&"sparks", global_position + Vector3.DOWN)
	if hits >= HARD:
		_go(State.FALLING)
	return true


func _physics_process(dt: float) -> void:
	_time += dt
	rotate_y(dt * (0.7 if state != State.WEAK else 2.4))
	var player := road.main.player
	var prey := player.global_position
	var car := player.vehicle if player.state == Player.State.DRIVING else null
	var goal := prey + Vector3.UP * HOVER
	if state != State.LEAVING and state != State.FALLING and (road.main.world.climate.darkness < 0.6 or road.is_guarded(prey)):
		_go(State.LEAVING)
		player.notify("It turns away")
	match state:
		State.COMING:
			if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 4.0:
				_go(State.BEAM)
			elif _time > 45.0:
				_go(State.LEAVING)  # outrun
		State.BEAM:
			var aside := Vector2(prey.x - global_position.x, prey.z - global_position.z).length()
			if aside < 3.6:
				var up := LIFT * smoothstep(0.0, 2.0, _time)
				if car:
					var want := clampf((LIFT - car.global_position.y) * 1.1, -1.0, 3.0)
					car.apply_central_force(Vector3.UP * car.mass * (9.8 + (want - car.linear_velocity.y) * 2.5))
					car.apply_torque(Vector3(0.25, 0.5, 0.2) * car.mass)
				elif player.state == Player.State.ON_FOOT:
					player.velocity.y = move_toward(player.velocity.y, 2.2 if player.global_position.y < up else 0.0, 24.0 * dt)
			if _time > 6.0:
				_go(State.WEAK)
			elif aside > 14.0:
				_go(State.COMING)
		State.WEAK:
			if _time > 8.0:
				_go(State.COMING if road.rng.randf() < 0.55 else State.LEAVING)
		State.LEAVING:
			goal = global_position + Vector3(40, 60, -40)
			if _time > 9.0:
				hide_away()
				return
		State.FALLING:
			_speed.y -= 7.0 * dt
			global_position += _speed * dt
			rotation.z += dt * 0.5
			if global_position.y < 1.2:
				road.explode(global_position, 2.0, "It fell on you")
				hide_away()
				road.saucer_down()
			return
	var wish := (goal - global_position).limit_length(FOLLOW)
	if state == State.WEAK:
		wish *= 0.15
	_speed = _speed.lerp(wish, 1.0 - exp(-1.6 * dt))
	global_position += _speed * dt
