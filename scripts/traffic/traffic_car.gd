class_name TrafficCar
extends RigidBody3D
## A car driven by the computer. It follows lanes as a kinematic body, which costs almost
## nothing. Shortly before it would hit something it becomes a normal rigid body.

enum State { PARKED, DRIVING, CRASHED, RETURNING }

const THINK_TICKS := 10
const COMFORT := 2.3  ## m/s2 of normal braking
const HARDEST := 8.0
const ACCELERATION := 1.9
const SPACE := 2.4  ## metres to the car in front when standing
const PASS_SPACE := 7.5  ## metres to something that will not move, enough to steer around it
const PASS_OFFSET := 3.5
const PASS_SLOPE := 0.5  ## sideways metres per metre
const PASS_SPEED := 5.0
const FEEL := 80.0  ## m from the player within which it rocks over bumps and potholes
const HALF := 0.92  ## half width used when looking ahead

var traffic: Traffic
var state := State.PARKED
var config: VehicleConfig
var shell: CarShell
var speed := 0.0
var lane: RoadNetwork.Lane
var s := 0.0  ## metres along the lane, of the car's origin
var turn: RoadNetwork.Lane  ## chosen for the end of the lane
var claimed := false  ## has the right to enter `turn`
var lateral := 0.0  ## metres to the right of the lane's middle
var passing := 0.0  ## wanted `lateral`
var braking := false
var blocker: Object = null  ## what it waits for, if not another moving car
var stuck := 0.0
var honks := 0
var crashes := 0

var _last_lane: RoadNetwork.Lane
var _goal_accel := 0.0
var _waited := 0.0
var _stopped := false
var _think := 0
var _crash_time := 0.0
var _return_from := Transform3D.IDENTITY
var _return := 0.0
var _spin := 0.0
var _away := INF  ## m from the player
var rock := Vector3.ZERO  ## lift in m, pitch and roll in rad from what lies on the road
var _heading := Vector2(0, -1)
var _blink := 0.0
var _lamps: Dictionary[CarShell.Part, bool] = {}
var _body: MeshInstance3D
var _wheels: Array[MeshInstance3D] = []
var _beam: SpotLight3D
var is_cab := false
static var _cab_glow: StandardMaterial3D
var _engine: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _horn_left := 0.0


func setup(id: StringName, paint: Color, p_traffic: Traffic) -> void:
	traffic = p_traffic
	config = CarCatalog.config(id)
	shell = CarShell.of(id)
	mass = config.mass
	collision_layer = Layers.VEHICLE
	collision_mask = Layers.WORLD | Layers.VEHICLE | Layers.PROPS | Layers.PLAYER
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = config.center_of_mass
	var material := PhysicsMaterial.new()
	material.friction = 0.6
	physics_material_override = material
	for data: Array in [[Vector3(shell.size.x * 2.0 - 0.08, 0.78, shell.size.y * 2.0 - 0.1), 0.41], [Vector3(1.24, 0.5, 1.4), 1.08]]:
		var node := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = data[0]
		node.shape = shape
		node.position = Vector3(0, data[1], shell.middle if data[1] < 1.0 else 0.35)
		add_child(node)
	var look := shell.instance(paint, config)
	add_child(look)
	_body = look.get_node("Body")
	for i in 4:
		_wheels.append(look.get_node("Wheel%d" % i))
	for node in look.get_children():
		(node as GeometryInstance3D).visibility_range_end = 330.0
	_beam = SpotLight3D.new()
	_beam.position = Vector3(0, 0.66, shell.middle - shell.size.y - 0.05)
	_beam.rotation.x = deg_to_rad(-4)
	_beam.spot_range = 32.0
	_beam.spot_angle = 36.0
	_beam.light_energy = 7.0
	_beam.light_specular = 0.25
	_beam.light_color = Color(1.0, 0.93, 0.8)
	_beam.distance_fade_enabled = true
	_beam.distance_fade_begin = 90.0
	_beam.distance_fade_length = 30.0
	_beam.visible = false
	add_child(_beam)
	_engine = _sound(SoundBank.engine(0.25), 45.0)
	_horn = _sound(SoundBank.horn(), 120.0)
	_think = randi() % THINK_TICKS
	park()


## Turns the car into a yellow cab: a lit sign on the roof and the name on the doors.
func make_cab() -> void:
	is_cab = true
	var top := _roof()
	var sign_box := MeshInstance3D.new()
	sign_box.name = "TaxiSign"
	var shape := BoxMesh.new()
	shape.size = Vector3(0.52, 0.15, 0.17)
	sign_box.mesh = shape
	if _cab_glow == null:
		_cab_glow = MeshBuilder.glow(Color(1.0, 0.8, 0.45), 0.9)
		_cab_glow.albedo_color = Color(0.95, 0.9, 0.75)
	sign_box.material_override = _cab_glow
	sign_box.position = top + Vector3(0, 0.075, 0)
	sign_box.visibility_range_end = 150.0
	add_child(sign_box)
	for data: Array in [[Vector3(0, 0.075, 0.087), 0.0], [Vector3(0, 0.075, -0.087), PI]]:
		var label := Label3D.new()
		label.text = "TAXI"
		label.font_size = 48
		label.pixel_size = 0.0026
		label.modulate = Color(0.02, 0.02, 0.02)
		label.outline_size = 0
		label.position = top + data[0]
		label.rotation.y = data[1]
		label.visibility_range_end = 40.0
		add_child(label)


## Highest point above the front seats.
func _roof() -> Vector3:
	var best := 0.0
	for i in shell.mesh.get_surface_count():
		var points: PackedVector3Array = shell.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		for p in points:
			if absf(p.x) < 0.25 and absf(p.z - shell.eye.z - 0.1) < 0.3:
				best = maxf(best, p.y)
	return Vector3(0, best, shell.eye.z + 0.1)


func _sound(stream: AudioStream, reach: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.unit_size = 5.0
	player.max_distance = reach
	player.position.y = 0.6
	add_child(player)
	return player


## Takes the car out of the world until it is needed again.
func park() -> void:
	_release()
	state = State.PARKED
	speed = 0.0
	freeze = true
	visible = false
	collision_layer = 0
	collision_mask = 0
	_engine.stop()
	_horn.stop()
	global_position = Vector3(0, -60, 0)


func start(p_lane: RoadNetwork.Lane, at: float) -> void:
	_release()
	state = State.DRIVING
	freeze = true
	lane = p_lane
	_last_lane = null
	s = at
	speed = lane.limit(s) * 0.8
	lateral = 0.0
	passing = 0.0
	stuck = 0.0
	blocker = null
	_stopped = false
	_choose_turn()
	visible = true
	collision_layer = Layers.VEHICLE
	collision_mask = Layers.WORLD | Layers.VEHICLE | Layers.PROPS | Layers.PLAYER
	_follow()
	reset_physics_interpolation()


func _release() -> void:
	for used in [turn, lane, _last_lane]:
		if used:
			used.users.erase(self)
	claimed = false


func _choose_turn() -> void:
	claimed = false
	_waited = 0.0
	turn = lane.nexts[traffic.rng.randi() % lane.nexts.size()] if not lane.is_turn else null


func half_length() -> float:
	return shell.size.y


func flat_position() -> Vector2:
	return Vector2(global_position.x, global_position.z)


func heading() -> Vector2:
	return _heading


# --- Path -------------------------------------------------------------------

## Point on the way ahead or behind, `d` metres from the start of the present lane.
func path_point(d: float) -> Vector2:
	if d < 0.0:
		if _last_lane:
			return _last_lane.at(_last_lane.length + d)
		return lane.points[0] + (lane.points[0] - lane.points[1]).normalized() * -d
	if d <= lane.length:
		return lane.at(d)
	d -= lane.length
	if lane.is_turn:
		return lane.nexts[0].at(d)
	if d <= turn.length:
		return turn.at(d)
	return turn.nexts[0].at(d - turn.length)


func _path_limit(d: float) -> float:
	if d <= lane.length:
		return lane.limit(d)
	d -= lane.length
	if lane.is_turn:
		return lane.nexts[0].limit(d)
	return turn.limit(d) if d <= turn.length else turn.nexts[0].limit(d - turn.length)


func _advance(distance: float) -> void:
	s += distance
	if s <= lane.length:
		return
	s -= lane.length
	if _last_lane:
		_last_lane.users.erase(self)
	_last_lane = lane
	if lane.is_turn:
		lane = lane.nexts[0]
		_choose_turn()
	else:
		lane = turn
		turn = null
		claimed = false
	_stopped = false


## Puts the body where the path says, front and rear axle both on the line.
func _path_transform() -> Transform3D:
	var front := path_point(s - config.front_axle_z)
	var rear := path_point(s - config.rear_axle_z)
	_heading = (front - rear).normalized()
	var right := Vector2(-_heading.y, _heading.x)
	var middle := rear + _heading * config.rear_axle_z + right * lateral
	var lean := clampf((passing - lateral) * 0.06, -0.2, 0.2) * clampf(speed, 0.0, 1.0)
	return Transform3D(Basis(Vector3.UP, atan2(-_heading.x, -_heading.y) - lean), Vector3(middle.x, 0.0, middle.y))


func _follow(dt := 1.0) -> void:
	var flat := _path_transform()
	var goal := Vector3.ZERO
	if _away < FEEL:
		var relief := traffic.relief()
		var high: Array[float] = []
		for z: float in [config.front_axle_z, config.rear_axle_z]:
			for x: float in [-0.5, 0.5]:
				var wheel := flat * Vector3(x * config.track_width, 0, z)
				high.append(relief.height(Vector2(wheel.x, wheel.z)))
		goal = Vector3((high[0] + high[1] + high[2] + high[3]) * 0.25, (high[0] + high[1] - high[2] - high[3]) * 0.5 / config.wheelbase(),
				(high[0] + high[2] - high[1] - high[3]) * 0.5 / config.track_width)
	rock = rock.lerp(goal, 1.0 - exp(-28.0 * dt)) if rock.distance_squared_to(goal) > 1e-9 else goal
	if rock != Vector3.ZERO:
		flat *= Transform3D(Basis(Vector3.RIGHT, rock.y) * Basis(Vector3.BACK, -rock.z), Vector3(0, rock.x, 0))
	global_transform = flat


# --- Thinking ---------------------------------------------------------------

func _physics_process(dt: float) -> void:
	match state:
		State.PARKED:
			return
		State.DRIVING:
			_think += 1
			if _think >= THINK_TICKS:
				_think = 0
				_goal_accel = _decide(dt * THINK_TICKS)
			speed = maxf(0.0, speed + _goal_accel * dt)
			_advance(speed * dt)
			lateral = move_toward(lateral, passing, speed * PASS_SLOPE * dt)
			_follow(dt)
			_spin = fposmod(_spin + speed * dt / config.wheel_radius, TAU)
		State.CRASHED:
			_lie_there(dt)
		State.RETURNING:
			_return = minf(1.0, _return + dt / 2.5)
			global_transform = _return_from.interpolate_with(_path_transform(), smoothstep(0.0, 1.0, _return))
			if _return >= 1.0:
				state = State.DRIVING
	_show(dt)


func _decide(dt: float) -> float:
	var look := 14.0 + speed * speed / (2.0 * COMFORT)
	var wanted := PASS_SPEED if passing != 0.0 or absf(lateral) > 0.3 else lane.limit(s)
	# Slow down in time for bends
	var d := 0.0
	while d < look:
		var limit := _path_limit(s + d)
		wanted = minf(wanted, sqrt(limit * limit + 2.0 * 0.8 * COMFORT * maxf(0.0, d - 2.0)))
		d += 4.0
	var accel := _toward(wanted)
	# Held up until the lights changed: the turn is given back
	if claimed and turn and lane.to.signals and not lane.is_turn and lane.to.signals.light(lane.axis) != TrafficSignals.Light.GREEN \
			and speed * speed / (2.0 * COMFORT * 1.6) < lane.length - s - half_length() + shell.middle:
		claimed = false
		turn.users.erase(self)
	# The end of the lane
	if turn and not claimed:
		var room := lane.length - s - half_length() + shell.middle
		if room < look + 6.0:
			var stop := _may_enter(room, dt)
			if stop:
				accel = minf(accel, _keep(room, 0.0, 0.5))
			elif room < maxf(4.0, speed * speed / (2.0 * COMFORT) + 5.0):
				claimed = true
				turn.users.append(self)
	# Whatever is in the way
	var ahead := _scan(look)
	blocker = null
	if ahead.gap < INF:
		var standing: bool = ahead.still
		accel = minf(accel, _keep(ahead.gap, ahead.speed, PASS_SPACE if standing and ahead.gap > 4.0 and passing == 0.0 else SPACE))
		if standing:
			blocker = ahead.what
	_mind_blocker(ahead, dt)
	braking = accel < -0.6 or (speed < 0.3 and accel <= 0.05)
	return clampf(accel, -HARDEST, ACCELERATION)


func _toward(wanted: float) -> float:
	if speed > wanted:
		return maxf(-HARDEST, (wanted - speed) * 1.6)
	return ACCELERATION * (1.0 - pow(speed / maxf(wanted, 0.5), 3.0))


## Intelligent driver model: distance to keep to something moving at `other`.
func _keep(gap: float, other: float, space: float) -> float:
	var closing := speed - other
	var ideal := space + maxf(0.0, speed * 1.1 + speed * closing / (2.0 * sqrt(ACCELERATION * COMFORT)))
	if gap < 0.3:
		return -HARDEST
	return ACCELERATION * (1.0 - pow(ideal / gap, 2.0)) if speed > 0.05 or gap > space + 0.3 else 0.0


## True while the car has to stop at the end of its lane.
func _may_enter(room: float, dt: float) -> bool:
	if speed < 0.5 and room < 3.0:
		_stopped = true
		_waited += dt
	var junction := lane.to
	if junction.signals:
		var now := junction.signals.light(lane.axis)
		if now == TrafficSignals.Light.RED:
			return true
		if now == TrafficSignals.Light.YELLOW and speed * speed / (2.0 * COMFORT * 1.6) < room:
			return true
	elif not lane.major and not _stopped:
		return true  # stop sign
	for other in turn.conflicts:
		if not other.users.is_empty():
			return true
	var beyond := turn.nexts[0]
	for car in traffic.cars:
		if car != self and car.lane == beyond and car.state != State.PARKED and car.s < 9.0 and car.speed < 3.0:
			return true  # do not block the crossing
	if _waited > 25.0:
		return false  # somebody has to begin
	for other in turn.yields:
		for car in traffic.cars:
			if car.lane == other and car.state == State.DRIVING:
				var left := other.length - car.s
				if left < maxf(11.0, car.speed * 4.5) and (car.speed > 1.0 or not turn.origin.major):
					return true
	return traffic.somebody_coming(turn)


## First thing on the way: gap to it, its speed along the road, whether it just stands there.
func _scan(look: float) -> Dictionary:
	var best := {"gap": INF, "speed": 0.0, "still": false, "what": null}
	var here := flat_position()
	var nose := half_length() - shell.middle
	# The way ahead once, as points with their directions
	var way := PackedVector2Array()
	var courses := PackedVector2Array()
	var reach := look + nose
	var p := path_point(s)
	var d := 0.0
	while d < reach:
		var next := path_point(s + d + 2.0)
		var along := (next - p).normalized()
		way.append(p + Vector2(-along.y, along.x) * move_toward(lateral, passing, d * PASS_SLOPE))
		courses.append(along)
		p = next
		d += 2.0
	for thing: Traffic.Thing in traffic.things:
		if thing.owner == self or thing.at.distance_squared_to(here) > (look + 6.0) * (look + 6.0):
			continue
		# The path is at most as long as the straight line, so skip ahead by the distance
		var i := 0
		while i < way.size():
			var offset := thing.at - way[i]
			var apart := offset.length()
			if apart < 4.0:
				var forward := offset.dot(courses[i])
				if forward > -0.6 and forward < 1.8 and absf(offset.cross(courses[i])) < HALF + thing.radius:
					var gap := i * 2.0 + forward - nose - thing.radius
					if i * 2.0 + forward > 0.3 and gap < best.gap:
						best = {"gap": maxf(gap, 0.0), "speed": thing.velocity.dot(courses[i]), "still": thing.still, "what": thing.owner}
					break
			i += maxi(1, int((apart - 4.0) * 0.45))
	for zebra in traffic.zebras:
		if zebra.waiting > 0 and zebra.at.distance_squared_to(here) < look * look:
			for i in range(2, way.size()):
				if way[i].distance_squared_to(zebra.at) < 9.0:
					var gap := i * 2.0 - nose - 2.6
					if gap < best.gap and gap > -1.0 and gap > speed * speed / (2.0 * HARDEST * 0.5) - 1.0:
						best = {"gap": maxf(gap, 0.0), "speed": 0.0, "still": false, "what": null}
					break
	return best


## Waits, honks, and drives around things that do not move.
func _mind_blocker(ahead: Dictionary, dt: float) -> void:
	if blocker and speed < 0.4:
		stuck += dt
	else:
		stuck = maxf(0.0, stuck - dt * 2.0)
	if passing != 0.0:
		if _passed():
			passing = 0.0
		return
	if blocker and stuck > 3.0 and stuck - dt * 1.01 <= 3.0:
		honk()
	if blocker and stuck > 5.0 and not lane.is_turn and lane.length - s > 24.0 and ahead.gap > 4.5 and traffic.side_is_free(self, 48.0):
		passing = -PASS_OFFSET
		stuck = 0.0
		_passing_object = blocker


var _passing_object: Object = null


func _passed() -> bool:
	if not is_instance_valid(_passing_object):
		return true
	var other := _passing_object as Node3D
	var behind := (flat_position() - Vector2(other.global_position.x, other.global_position.z)).dot(_heading)
	return behind > 5.5 or lane.is_turn


func honk() -> void:
	honks += 1
	_horn_left = 0.5


# --- Accidents --------------------------------------------------------------

## Lets physics take over.
func crash() -> void:
	if state == State.CRASHED or state == State.PARKED:
		return
	crashes += 1
	_release()
	state = State.CRASHED
	_crash_time = 0.0
	passing = 0.0
	var velocity := Vector3(_heading.x, 0, _heading.y) * speed
	freeze = false
	linear_velocity = velocity
	angular_velocity = Vector3.ZERO
	braking = true


func _lie_there(dt: float) -> void:
	_crash_time += dt
	speed = 0.0
	_heading = Vector2(-global_basis.z.x, -global_basis.z.z).normalized()
	if _crash_time < 5.0 or linear_velocity.length() > 0.3:
		return
	var road := _nearest_on_lane()
	var upright := global_basis.y.y > 0.9
	if upright and road.distance_to(flat_position()) < 5.0 and traffic.is_clear(road, 4.6, self) and not lane.is_turn:
		freeze = true
		_return_from = global_transform
		_return = 0.0
		lateral = 0.0
		state = State.RETURNING
	elif traffic.distance_to_player(self) > (45.0 if _crash_time < 60.0 else 22.0):
		park()


func _nearest_on_lane() -> Vector2:
	var best := INF
	var here := flat_position()
	for i in lane.points.size():
		var d := lane.points[i].distance_to(here)
		if d < best:
			best = d
			s = clampf(i * lane.spacing + 2.0, 0.0, lane.length)
	if not lane.is_turn and turn == null:
		_choose_turn()
	return lane.at(s)


# --- Looks and sounds -------------------------------------------------------

func _lamp(part: CarShell.Part, on: bool) -> void:
	if _lamps.get(part, false) != on:
		_lamps[part] = on
		_body.set_surface_override_material(shell.surfaces[part], shell.lamp(part, on))


func _show(dt: float) -> void:
	_blink = fposmod(_blink + dt, 0.72)
	var away := traffic.distance_to_player(self)
	_away = away
	if away < 90.0:
		_turn_wheels()
	if (_think + 3) % 5 != 0 and state != State.CRASHED:
		return  # lamps and sounds need no more than 24 updates per second
	dt *= 5.0
	var dark := traffic.lights_needed
	_lamp(CarShell.Part.HEAD, dark)
	_lamp(CarShell.Part.TAIL, dark)
	_lamp(CarShell.Part.BRAKE, braking)
	_beam.visible = dark
	var on := _blink < 0.36
	var bend := 0
	if lane.is_turn:
		bend = lane.bend
	elif turn and lane.length - s < 45.0:
		bend = turn.bend
	if passing != 0.0:
		bend = -1
	var hazard := state == State.CRASHED or state == State.RETURNING
	_lamp(CarShell.Part.LEFT, on and (bend < 0 or hazard))
	_lamp(CarShell.Part.RIGHT, on and (bend > 0 or hazard))
	_body.rotation.x = lerpf(_body.rotation.x, clampf(_goal_accel * 0.004, -0.025, 0.01) if state == State.DRIVING else 0.0, 1.0 - exp(-6.0 * dt))
	var near := away < 48.0
	if near and state != State.CRASHED:
		_engine.volume_linear = 0.22 + speed * 0.012
		_engine.pitch_scale = 0.6 + fposmod(speed, 9.0) * 0.12 + speed * 0.015
		if not _engine.playing:
			_engine.play()
	elif _engine.playing:
		_engine.stop()
	_horn_left -= dt
	if _horn_left > 0.0 and not _horn.playing:
		_horn.volume_linear = 0.5
		_horn.play()
	elif _horn_left <= 0.0 and _horn.playing:
		_horn.stop()


func _turn_wheels() -> void:
	var steer := 0.0
	if state == State.DRIVING:
		var ahead := path_point(s + 4.0) - path_point(s + 2.0)
		steer = clampf(-_heading.angle_to(ahead) * 1.4 + (lateral - passing) * 0.05, -0.6, 0.6)
	for i in 4:
		var left := i % 2 == 0
		_wheels[i].basis = Basis(Vector3.UP, (steer if i < 2 else 0.0) + (PI if left else 0.0)) * Basis(Vector3.RIGHT, _spin if left else -_spin)
