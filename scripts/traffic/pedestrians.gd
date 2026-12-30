class_name Pedestrians
extends Node3D
## People on the sidewalks around the player, and the graph they walk on.

signal knocked(person: Pedestrian, vehicle: Vehicle)

enum Kind { WALK, SIGNAL, ZEBRA }
enum Way { FREE, PERSON, SOLID }

const MOST := 16
const FAR := 105.0
const GONE := 130.0


class Link:
	var a: int
	var b: int
	var kind := Kind.WALK
	var signals: TrafficSignals
	var group := 0
	var zebra: Traffic.Zebra


var world: World
var walkers: Array[Pedestrian] = []
var nodes: Array[Vector2] = []
var links: Array[Link] = []
var fast_cars: Array[Traffic.Thing] = []
var _by_node: Dictionary[int, Array] = {}
var _player: Player
var _traffic: Traffic
var _rng := RandomNumberGenerator.new()
var _tick := 0


func setup(p_world: World, player: Player, traffic: Traffic) -> void:
	world = p_world
	_player = player
	_traffic = traffic
	_build_graph()


func _ready() -> void:
	_rng.randomize()
	Settings.changed.connect(_match_settings)
	_match_settings()


func _match_settings() -> void:
	var count := roundi(MOST * Settings.traffic)
	while walkers.size() < count:
		var person := Pedestrian.new()
		add_child(person)
		person.setup(_rng, self)
		person.knocked.connect(knocked.emit)
		walkers.append(person)
	while walkers.size() > count:
		var last: Pedestrian = walkers.pop_back()
		last.hide_away()
		last.queue_free()


func wanted() -> int:
	return roundi(MOST * Settings.traffic * lerpf(1.0, 0.4, world.climate.darkness) * lerpf(1.0, 0.6, Climate.rain))


# --- Graph ------------------------------------------------------------------

func _node(at: Vector2) -> int:
	for i in nodes.size():
		if nodes[i].distance_to(at) < 0.5:
			return i
	nodes.append(at)
	return nodes.size() - 1


func _link(a: Vector2, b: Vector2, kind := Kind.WALK) -> Link:
	var link := Link.new()
	link.a = _node(a)
	link.b = _node(b)
	link.kind = kind
	links.append(link)
	for end: int in [link.a, link.b]:
		if not _by_node.has(end):
			_by_node[end] = []
		_by_node[end].append(link)
	return link


func _build_graph() -> void:
	var curb := World.CURB
	var a := World.AVENUE_X
	var c := World.CEDAR_Z
	var cedar := curb - 0.5
	for side: float in [-1.0, 1.0]:
		var stops: Array[float] = [-286.0]
		for x: float in World.ZEBRAS:
			stops.append(x)
		stops.append(a - curb)
		stops.append(a + curb)
		stops.append(286.0)
		stops.sort()
		for i in stops.size() - 1:
			if not is_equal_approx(stops[i], a - curb):
				_link(Vector2(stops[i], side * curb), Vector2(stops[i + 1], side * curb))
		_link(Vector2(-286, c + side * cedar), Vector2(a - curb, c + side * cedar))
		_link(Vector2(a + side * curb, curb), Vector2(a + side * curb, c - cedar))
		# Across the avenue, beside the traffic on Main Street
		_crossing(Vector2(a - curb, side * curb), Vector2(a + curb, side * curb), 0, 1)
		# Across Main Street, beside the traffic on the avenue
		_crossing(Vector2(a + side * curb, -curb), Vector2(a + side * curb, curb), 0, 0)
	_crossing(Vector2(a - curb, c - cedar), Vector2(a + curb, c - cedar), 1, 1)
	_crossing(Vector2(a - curb, c - cedar), Vector2(a - curb, c + cedar), 1, 0)
	for zebra in _traffic.zebras:
		_link(zebra.at + Vector2(0, -curb), zebra.at + Vector2(0, curb), Kind.ZEBRA).zebra = zebra


func _crossing(a: Vector2, b: Vector2, junction: int, group: int) -> void:
	var link := _link(a, b, Kind.SIGNAL)
	link.signals = world.signals[junction]
	link.group = group


func next_link(node: int, came: Link) -> Link:
	var choices: Array = _by_node[node].filter(func(link: Link) -> bool: return link != came)
	return choices[_rng.randi() % choices.size()] if not choices.is_empty() else came


func distance_to_player(node: Node3D) -> float:
	return node.global_position.distance_to(_player.global_position)


func may_cross(link: Link, start: int) -> bool:
	if link.kind == Kind.SIGNAL:
		return link.signals.can_walk(link.group)
	# Everybody has stopped or is far enough away
	var at := link.zebra.at
	for thing in _traffic.things:
		var speed := thing.velocity.length()
		if speed < 0.8 or thing.owner is Pedestrian or thing.owner is Player:
			continue
		var offset := at - thing.at
		if offset.length() < speed * 4.5 + 5.0 and offset.dot(thing.velocity) > 0.0 and absf(offset.cross(thing.velocity / speed)) < 6.0:
			return false
	return start >= 0


## What stands within the next step of a walking person.
func in_the_way(person: Pedestrian, course: Vector2) -> Way:
	var here := Vector2(person.global_position.x, person.global_position.z)
	for thing in _traffic.things:
		if thing.owner == person:
			continue
		var offset := thing.at - here
		var reach := thing.radius + 0.9
		if offset.length_squared() > reach * reach:
			continue
		var ahead := offset.dot(course)
		if ahead <= 0.0 or absf(offset.cross(course)) > thing.radius + 0.2:
			continue
		if thing.owner is Pedestrian or thing.owner is Player:
			if thing.owner is Player or thing.velocity.dot(course) < 0.3:
				return Way.PERSON
			continue
		return Way.SOLID
	return Way.FREE


# --- Coming and going -------------------------------------------------------

func _physics_process(_dt: float) -> void:
	if walkers.is_empty():
		return
	_tick += 1
	if _tick % 5 == 0:
		if _traffic.cars.is_empty():
			_traffic._look_around()
		fast_cars = _traffic.things.filter(func(thing: Traffic.Thing) -> bool:
			return thing.velocity.length() > 1.6 and (thing.owner is Vehicle or thing.owner is TrafficCar))
	if _tick % 30 != 0:
		return
	var count := 0
	var idle: Pedestrian = null
	for person in walkers:
		if not person.visible:
			idle = person
		elif person.global_position.distance_to(_player.global_position) > GONE:
			person.hide_away()
		else:
			count += 1
	if idle and count < wanted():
		place(idle, 28.0)


func place(person: Pedestrian, nearest: float) -> bool:
	var camera := get_viewport().get_camera_3d()
	for attempt in 16:
		var link := links[_rng.randi() % links.size()]
		if link.kind != Kind.WALK:
			continue
		var a := nodes[link.a]
		var b := nodes[link.b]
		var at := _rng.randf_range(0.0, a.distance_to(b))
		var p := a + (b - a).normalized() * at
		var spot := Vector3(p.x, 1.0, p.y)
		var distance := spot.distance_to(_player.global_position)
		if distance < nearest or distance > FAR:
			continue
		if distance < 75.0 and nearest > 20.0 and camera and camera.is_position_in_frustum(spot):
			continue
		var forward := _rng.randf() < 0.5
		person.appear(link, link.a if forward else link.b, at if forward else a.distance_to(b) - at)
		return true
	return false


func populate() -> void:
	for i in mini(wanted(), walkers.size()):
		if not walkers[i].visible:
			place(walkers[i], 8.0)
