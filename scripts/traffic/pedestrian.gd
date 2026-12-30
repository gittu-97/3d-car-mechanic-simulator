class_name Pedestrian
extends AnimatableBody3D
## Somebody walking along the sidewalks. Moves along the edges of the Pedestrians graph.

signal knocked(person: Pedestrian, vehicle: Vehicle)

const LOOK_TICKS := 3
const REACTION := 0.35  ## seconds before anybody jumps

enum State { WALKING, WAITING, DODGING, DOWN }

const PERSON_LAYER := Layers.PEOPLE

var state := State.WALKING
var velocity := Vector3.ZERO
var model: PersonModel
var people: Pedestrians
var pace := 1.35
var side := 0.45  ## metres to the right of the path's middle
var from := 0  ## graph nodes
var to := 0
var walked := 0.0
var link: Pedestrians.Link
var waiting_at: Traffic.Zebra = null
var _time := 0.0
var _blocked := 0.0
var _dodge := Vector3.ZERO
var _yaw := 0.0
var _height := 0.12
var _shift := 0.0
var _tick := randi() % 12
var _rest := 1  ## ticks from one pose to the next, more in the distance
var _ground := 0.12
var _way := Pedestrians.Way.FREE
var _alarm := 0.0  ## how long the danger has been in sight


func setup(rng: RandomNumberGenerator, p_people: Pedestrians) -> void:
	people = p_people
	sync_to_physics = false
	collision_layer = PERSON_LAYER
	collision_mask = 0
	var node := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.24
	shape.height = 1.75
	node.shape = shape
	node.position.y = 0.88
	add_child(node)
	model = PersonModel.new()
	add_child(model)
	model.setup(rng)
	model.scale = Vector3.ONE * rng.randf_range(0.93, 1.05)
	pace = rng.randf_range(1.15, 1.55)
	side = rng.randf_range(0.25, 0.6)
	hide_away()


func hide_away() -> void:
	_stop_waiting()
	visible = false
	collision_layer = 0
	velocity = Vector3.ZERO
	global_position = Vector3(0, -40, 0)


func appear(p_link: Pedestrians.Link, start: int, at: float) -> void:
	visible = true
	collision_layer = PERSON_LAYER
	state = State.WALKING
	link = p_link
	from = start
	to = link.b if link.a == start else link.a
	walked = at
	_blocked = 0.0
	_shift = side
	model.rotation = Vector3.ZERO
	global_position = _goal()
	_yaw = _course()
	rotation.y = _yaw
	reset_physics_interpolation()


func _direction() -> Vector2:
	return (people.nodes[to] - people.nodes[from]).normalized()


func _course() -> float:
	var d := _direction()
	return atan2(-d.x, -d.y)


func _goal() -> Vector3:
	var d := _direction()
	var p := people.nodes[from] + d * walked + Vector2(-d.y, d.x) * _shift
	return Vector3(p.x, 0.0, p.y)


func _physics_process(dt: float) -> void:
	if not visible:
		return
	_tick += 1
	var before := global_position
	match state:
		State.WALKING:
			_walk(dt)
		State.WAITING:
			_wait(dt)
		State.DODGING:
			_run(dt)
		State.DOWN:
			_lie(dt)
	if state != State.DOWN and _tick % LOOK_TICKS == 0:
		_look_out(dt * LOOK_TICKS)
	velocity = (global_position - before) / dt
	var flat := Vector2(velocity.x, velocity.z).length()
	if state != State.DOWN:
		rotation.y = lerp_angle(rotation.y, _yaw, 1.0 - exp(-8.0 * dt))
	if _tick % 12 == 0:
		var away := people.distance_to_player(self)
		_rest = 1 if away < 9.0 else (2 if away < 25.0 else (4 if away < 60.0 else 8))
		model.umbrella.visible = Climate.rain > 0.12 and state != State.DOWN
	if state != State.DOWN and _tick % _rest == 0:
		model.move(flat, dt * _rest)


func _step_to(target: Vector3, dt: float, quickness: float) -> void:
	var at := global_position
	var move := Vector3(target.x - at.x, 0, target.z - at.z).limit_length(quickness * dt)
	at += move
	if _tick % 6 == 0:
		_ground = people.world.walk_height(at)
	_height = move_toward(_height, _ground, 0.9 * dt)
	at.y = _height
	global_position = at


func _walk(dt: float) -> void:
	var length := people.nodes[from].distance_to(people.nodes[to])
	var hurry := 1.25 if Climate.rain > 0.3 else 1.0
	if _tick % 6 == 0:
		_way = people.in_the_way(self, _direction())
	var way := _way
	if way == Pedestrians.Way.FREE:
		_blocked = 0.0
		_shift = move_toward(_shift, side, 0.5 * dt)
		walked += pace * hurry * dt
	else:
		_blocked += dt
		if way == Pedestrians.Way.PERSON:
			_shift = move_toward(_shift, side + 0.75 if side < 0.42 else side - 0.85, 0.9 * dt)
			walked += pace * 0.45 * dt
		elif _blocked > 2.5 and link.kind == Pedestrians.Kind.WALK:
			_blocked = 0.0
			walked = length - walked  # something is parked here: turn around
			var old := from
			from = to
			to = old
	_yaw = _course()
	_step_to(_goal(), dt, 3.2)
	if walked >= length:
		_arrive()


func _arrive() -> void:
	_stop_waiting()
	var here := to
	var came := link
	link = people.next_link(here, came)
	from = here
	to = link.b if link.a == here else link.a
	walked = 0.0
	if link.kind != Pedestrians.Kind.WALK:
		state = State.WAITING
		_time = 0.0
		if link.kind == Pedestrians.Kind.ZEBRA:
			waiting_at = link.zebra
			waiting_at.waiting += 1


func _wait(dt: float) -> void:
	_yaw = _course()
	_time += dt
	_step_to(_goal(), dt, pace)
	if _time > 0.8 and people.may_cross(link, from):
		state = State.WALKING
		if waiting_at:  # drivers see the person itself from now on
			_stop_waiting()


func _stop_waiting() -> void:
	if waiting_at:
		waiting_at.waiting -= 1
		waiting_at = null


## Jumps out of the way of a car, or gets hit by it.
func _look_out(dt: float) -> void:
	var danger := Vector2.ZERO
	var here := Vector2(global_position.x, global_position.z)
	for thing in people.fast_cars:
		var offset := here - thing.at
		var speed := thing.velocity.length()
		var course := thing.velocity / speed
		var ahead := offset.dot(course)
		var beside := offset.cross(course)
		if ahead < -0.9 or ahead > speed * 1.3 + 1.0:
			continue
		if ahead < 1.05 and absf(beside) < 1.05 and offset.length() < 1.15:
			_fall(thing)
			return
		if state != State.DODGING and absf(beside) < 1.5 and ahead / speed < 1.3:
			danger = Vector2(course.y, -course.x) * (1.0 if beside > 0.0 else -1.0)
	_alarm = _alarm + dt if danger != Vector2.ZERO else 0.0
	if _alarm > REACTION:
		_alarm = 0.0
		_dodge = Vector3(danger.x, 0, danger.y)
		_time = 0.0
		state = State.DODGING


func _run(dt: float) -> void:
	_time += dt
	if _time < 0.75:
		_yaw = atan2(-_dodge.x, -_dodge.z)
		_step_to(global_position + _dodge, dt, 4.4)
	else:
		_yaw = _course()
		var goal := _goal()
		_step_to(goal, dt, 1.6)
		if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 0.15:
			state = State.WAITING if waiting_at else State.WALKING


func _fall(thing: Traffic.Thing) -> void:
	state = State.DOWN
	_stop_waiting()
	_time = 0.0
	_dodge = Vector3(thing.velocity.x, 0, thing.velocity.y) * 0.45
	collision_layer = 0
	model.stand()
	if thing.owner is Vehicle:
		knocked.emit(self, thing.owner)


## Falls over, lies for a moment and gets up again.
func _lie(dt: float) -> void:
	_time += dt
	_dodge = _dodge.move_toward(Vector3.ZERO, 5.0 * dt)
	global_position += _dodge * dt
	global_position.y = move_toward(global_position.y, people.world.walk_height(global_position), 2.0 * dt)
	var down := smoothstep(0.0, 0.45, _time) * smoothstep(7.0, 5.5, _time)
	model.rotation.x = down * PI * 0.5
	model.position.y = 0.12 * down
	if _time > 7.0:
		model.rotation.x = 0.0
		model.position.y = 0.0
		_height = global_position.y
		collision_layer = PERSON_LAYER
		_time = 1.0
		state = State.DODGING  # walks back to the path
