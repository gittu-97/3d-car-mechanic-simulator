class_name Traffic
extends Node3D
## Keeps a number of cars moving around the player and tells them what is where.

## Two unknown cars for each one that the dealer sells.
const KINDS: Array[StringName] = [&"duke_69", &"marlin_1300", &"riverside_88", &"conquer_89_pickup", &"finch_900", &"fairheaven_sw_84", &"sanremo_70", &"harrier_gt", &"ukrainer_79", &"fairheaven_lt_80", &"bison_4x4", &"sialia_sw_68"]
const CABS: Array[StringName] = [&"riverside_88", &"fairheaven_lt_80"]
const CAB_YELLOW := Color(1.0, 0.7, 0.03)
const MOST := 18  ## every third one a cab
const NEAR := 105.0  ## closest distance at which cars appear in view
const FAR := 270.0
const GONE := 330.0


## Something drivers must not hit, as a circle.
class Thing:
	var at: Vector2
	var velocity: Vector2
	var radius: float
	var still: bool  ## will not move by itself
	var owner: Object


class Zebra:
	var at: Vector2
	var waiting := 0  ## people who want to cross


var cars: Array[TrafficCar] = []
var things: Array[Thing] = []
var zebras: Array[Zebra] = []
var people: Pedestrians
var rng := RandomNumberGenerator.new()
var lights_needed := false
var _world: World
var _player: Player
var _tick := 0
var _spawn_wait := 0.0


func setup(world: World, player: Player) -> void:
	_world = world
	_player = player
	for x: float in World.ZEBRAS:
		var zebra := Zebra.new()
		zebra.at = Vector2(x, 0)
		zebras.append(zebra)


func _ready() -> void:
	rng.randomize()
	Settings.changed.connect(_match_settings)
	_match_settings()


func wanted() -> int:
	var count := MOST * Settings.traffic
	return roundi(count * lerpf(1.0, 0.55, _world.climate.darkness))


func _match_settings() -> void:
	while cars.size() < roundi(MOST * Settings.traffic):
		var car := TrafficCar.new()
		car.name = "TrafficCar%d" % cars.size()
		add_child(car)
		var i := cars.size()
		if i % 3 == 2:
			car.setup(CABS[(i / 3) % CABS.size()], CAB_YELLOW, self)
			car.make_cab()
		else:
			car.setup(KINDS[(i - i / 3) % KINDS.size()], CarCatalog.PAINTS[rng.randi() % CarCatalog.PAINTS.size()], self)
		cars.append(car)
	while cars.size() > roundi(MOST * Settings.traffic):
		var last: TrafficCar = cars.pop_back()
		last.park()
		last.queue_free()


func distance_to_player(node: Node3D) -> float:
	return node.global_position.distance_to(_player.global_position)


func relief() -> RoadRelief:
	return _world.hazards.relief


func active() -> Array[TrafficCar]:
	return cars.filter(func(car: TrafficCar) -> bool: return car.state != TrafficCar.State.PARKED)


func _physics_process(dt: float) -> void:
	if cars.is_empty():
		return
	_tick += 1
	if _tick % 5 == 0:
		_look_around()
	var climate := _world.climate
	lights_needed = climate.darkness > 0.3 or Climate.rain > 0.2 or climate.fog > 0.4
	_prevent_overlap(dt)
	_spawn_wait -= dt
	if _spawn_wait <= 0.0:
		_spawn_wait = 0.25
		_manage()


# --- What is where ----------------------------------------------------------

func _look_around() -> void:
	things.clear()
	for vehicle: Vehicle in get_tree().get_nodes_in_group(&"vehicles"):
		var velocity := Vector2(vehicle.linear_velocity.x, vehicle.linear_velocity.z)
		_add_car(vehicle, -vehicle.global_basis.z, velocity, vehicle.model, velocity.length() < 0.5)
	for car in cars:
		if car.state == TrafficCar.State.PARKED:
			continue
		var heading := car.heading()
		var crashed := car.state == TrafficCar.State.CRASHED
		_add_circles(car, car.flat_position() - heading * car.shell.middle, heading, heading * car.speed, car.shell.size, crashed)
	if _player.state == Player.State.ON_FOOT:
		_add_person(_player, _player.velocity)
	if people:
		for person in people.walkers:
			if person.visible:
				_add_person(person, person.velocity)


func _add_car(vehicle: Vehicle, forward: Vector3, velocity: Vector2, model: CarModel, still: bool) -> void:
	var body := model as BodyModel
	var heading := Vector2(forward.x, forward.z).normalized()
	var center := Vector2(vehicle.global_position.x, vehicle.global_position.z) - heading * (body.nose_z + body.tail_z) * 0.5
	_add_circles(vehicle, center, heading, velocity, Vector2(body.half_width, (body.tail_z - body.nose_z) * 0.5), still)


func _add_circles(owner_of: Object, center: Vector2, heading: Vector2, velocity: Vector2, size: Vector2, still: bool) -> void:
	for offset: float in [-1.0, 0.0, 1.0]:
		var thing := Thing.new()
		thing.at = center + heading * offset * (size.y - size.x)
		thing.velocity = velocity
		thing.radius = size.x
		thing.still = still
		thing.owner = owner_of
		things.append(thing)


func _add_person(person: Node3D, velocity: Vector3) -> void:
	var thing := Thing.new()
	thing.at = Vector2(person.global_position.x, person.global_position.z)
	thing.velocity = Vector2(velocity.x, velocity.z)
	thing.radius = 0.45
	thing.still = person == _player and velocity.length() < 0.2
	thing.owner = person
	things.append(thing)


## A real car or person about to cross the given turn.
func somebody_coming(turn: RoadNetwork.Lane) -> bool:
	for thing in things:
		if thing.owner is TrafficCar or thing.velocity.length() < 1.5:
			continue
		for time: float in [0.0, 1.2, 2.4, 3.6]:
			var p := thing.at + thing.velocity * time
			for q in turn.points:
				if p.distance_squared_to(q) < 7.0:
					return true
	return false


func is_clear(at: Vector2, radius: float, except: Object) -> bool:
	for thing in things:
		if thing.owner != except and thing.at.distance_to(at) < radius:
			return false
	return true


## Nothing moving towards the car or standing on the opposite lane for `reach` metres.
func side_is_free(car: TrafficCar, reach: float) -> bool:
	var here := car.flat_position()
	var heading := car.heading()
	var left := Vector2(heading.y, -heading.x)
	for thing in things:
		if thing.owner == car or thing.owner == car.blocker:
			continue
		var offset := thing.at - here
		var forward := offset.dot(heading)
		var side := offset.dot(left)
		if forward > -7.0 and forward < reach and side > 1.6 and side < 5.6:
			return false
		if thing.owner is TrafficCar and forward >= reach and forward < reach + 40.0 and side > 1.6 and side < 5.6 and thing.velocity.dot(heading) < -3.0:
			return false
	for other in cars:
		if other != car and other.passing != 0.0 and other.global_position.distance_to(car.global_position) < 40.0:
			return false
	return true


# --- Contact ----------------------------------------------------------------

## Hands a car over to physics just before it touches a real car, so both get pushed.
func _prevent_overlap(dt: float) -> void:
	var bodies: Array[RigidBody3D] = []
	bodies.assign(get_tree().get_nodes_in_group(&"vehicles"))
	for car in cars:
		if car.state == TrafficCar.State.CRASHED:
			bodies.append(car)
	for car in cars:
		if car.state != TrafficCar.State.DRIVING and car.state != TrafficCar.State.RETURNING:
			continue
		for body in bodies:
			var reach := car.global_position.distance_to(body.global_position)
			if reach > 7.0:
				continue
			var own := Vector3(car.heading().x, 0, car.heading().y) * car.speed
			var closing := (own - body.linear_velocity).length()
			if boxes_touch(car, body, 0.06 + closing * dt * 2.0):
				if closing > 0.4:
					car.crash()
				else:
					car.speed = 0.0
				break


static func outline(body: Node3D) -> Array:
	var size := Vector2(0.8, 1.9)
	var middle := 0.0
	if body is TrafficCar:
		size = body.shell.size
		middle = body.shell.middle
	elif body is Vehicle:
		var model := (body as Vehicle).model as BodyModel
		size = Vector2(model.half_width, (model.tail_z - model.nose_z) * 0.5 + 0.12)
		middle = (model.tail_z + model.nose_z) * 0.5
	var back := Vector2(body.global_basis.z.x, body.global_basis.z.z).normalized()
	return [Vector2(body.global_position.x, body.global_position.z) + back * middle, back, size]


## Separating axis test of two car outlines seen from above.
static func boxes_touch(a: Node3D, b: Node3D, margin: float) -> bool:
	var one := outline(a)
	var two := outline(b)
	var between: Vector2 = two[0] - one[0]
	for box: Array in [one, two]:
		var back: Vector2 = box[1]
		for axis: Vector2 in [back, Vector2(-back.y, back.x)]:
			var reach := margin
			for each: Array in [one, two]:
				var z: Vector2 = each[1]
				var size: Vector2 = each[2]
				reach += absf(axis.dot(z)) * size.y + absf(axis.dot(Vector2(-z.y, z.x))) * size.x
			if absf(between.dot(axis)) > reach:
				return false
	return true


# --- Coming and going -------------------------------------------------------

func _manage() -> void:
	var count := 0
	var idle: TrafficCar = null
	for car in cars:
		if car.state == TrafficCar.State.PARKED:
			idle = car
			continue
		count += 1
		if distance_to_player(car) > GONE and car.state == TrafficCar.State.DRIVING:
			car.park()
	if count > wanted():
		for car in cars:
			if car.state == TrafficCar.State.DRIVING and distance_to_player(car) > 160.0:
				car.park()
				break
	elif count < wanted() and idle:
		place(idle, NEAR)


## Puts the car on a random free piece of road around the player, out of sight if possible.
func place(car: TrafficCar, nearest: float) -> bool:
	var lanes := _world.network.lanes
	var camera := get_viewport().get_camera_3d()
	for attempt in 14:
		var lane := lanes[rng.randi() % lanes.size()]
		var s := rng.randf_range(8.0, lane.length - 40.0)
		if s < 8.0:
			continue
		var p := lane.at(s)
		var at := Vector3(p.x, 0.8, p.y)
		var distance := at.distance_to(_player.global_position)
		if distance < nearest or distance > FAR or not is_clear(p, 22.0, null):
			continue
		if distance < 210.0 and nearest > 60.0 and camera and camera.is_position_in_frustum(at):
			continue
		car.start(lane, s)
		return true
	return false


## Fills the streets at once, for the start of the game.
func populate() -> void:
	for car in cars:
		if car.state == TrafficCar.State.PARKED and active().size() < wanted():
			_look_around()
			place(car, 45.0)
