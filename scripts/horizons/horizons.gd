class_name Horizons
extends Node3D
## The desert behind the tunnel: an endless road with places beside it, in the manner of a long road trip.
## Lies in the same scene as the city, 4 km east of it, and only exists while somebody is there. The land comes
## towards the player: every WRAP metres everything is moved back, so that the numbers stay small.
##
##   DesertMap     where everything is        DesertChunk  land, road, plants
##   RoadPlace     one place and its uses     RoadShells   its walls      RoadLoot  what one finds
##   RoadNeeds     hunger, thirst, health     RoadActions  eating, shooting
##   RoadZombie, RoadSaucer                   the dangers

const WRAP := 4608.0  ## a multiple of the chunks and of every pattern in the sand
const AHEAD := 5  ## chunks
const BEHIND := 3
const EXIT_Z := 398.0  ## the city's end of the tunnel
const ARRIVE := 9.0  ## m in front of a tunnel
const TOW_PER_KM := 500  ## cents
const TOW_MOST := 40000
const RESCUE := 10000  ## cents for being found
const ZOMBIES := 4
const RECORDS := 10  ## wrecks that are remembered
const SAUCER_FROM := 8000.0  ## m from the city
const NAMES := {&"home": "house", &"fuel": "filling station", &"garage": "garage", &"motel": "motel", &"diner": "diner", &"radio": "radio mast", &"water": "water tower",
		&"camp": "camp", &"graves": "graveyard", &"dump": "dump", &"wreck": "wreck", &"bus": "bus stop", &"board": "billboard", &"mines": "minefield", &"ramp": "ramp"}

signal arrived
signal left

var main: Main
var active := false
var busy := false  ## behind the black screen
var map: DesertMap
var surface: DesertSurface
var needs := RoadNeeds.new()
var actions: RoadActions
var rng := RandomNumberGenerator.new()
var taken := {}  ## index of a place -> bits of what was taken there
var wrecks := {}  ## index of a place -> {} when it is gone, or {"s", "car"}
var bed := -1  ## place where the player slept last
var best := 0.0  ## m, farthest from the city
var chunks: Dictionary[int, DesertChunk] = {}
var places: Dictionary[int, RoadPlace] = {}
var zombies: Array[RoadZombie] = []
var saucer: RoadSaucer
var _works: Dictionary[int, Array] = {}  ## chunk -> [task, Work]
var _away: Dictionary[Vehicle, float] = {}  ## own cars left behind in the desert -> metres along the road
var _asleep: Array[Vehicle] = []  ## cars in the city while the player is here
var _hidden: Array[Array] = []
var _station: FuelStation
var _plain := MeshInstance3D.new()
var _floor := StaticBody3D.new()
var _shade := ColorRect.new()
var _killed := {}  ## place -> how many zombies are gone for now
var _direction := 1
var _farthest_here := 0.0
var _tick := 0
var _saucer_wait := 90.0
var _city_door: Area3D
var _desert_door: Area3D
static var _white: ImageTexture


func _ready() -> void:
	rng.randomize()
	visible = false
	set_physics_process(false)
	actions = RoadActions.new()
	actions.name = "Actions"
	actions.road = self
	add_child(actions)
	var layer := CanvasLayer.new()
	layer.layer = 8
	_shade.color = Color(0, 0, 0, 0)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.visible = false
	layer.add_child(_shade)
	add_child(layer)
	needs.passed_out.connect(_on_passed_out)
	needs.warned.connect(main.player.notify)
	needs.hurt.connect(func(amount: float) -> void: main.hud.flash_hurt(amount))
	# The way out of the city
	var gate := RoadShells.copy(&"portal")
	main.world.add_child(gate)
	gate.name = "DesertTunnel"
	gate.position = Vector3(World.AVENUE_X, 0, EXIT_Z)
	gate.rotation.y = PI
	_city_door = _door(gate)
	_city_door.body_entered.connect(func(body: Node3D) -> void: _through(body, true))


func _door(gate: Node3D) -> Area3D:
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = Layers.VEHICLE | Layers.PLAYER
	area.position = Vector3(0, 2, -9.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(9, 4, 5)
	shape.shape = box
	area.add_child(shape)
	gate.add_child(area)
	return area


func _exit_tree() -> void:
	if not _plain.get_parent():  # nobody went to the desert
		_plain.free()
		_floor.free()
	for index in _works:
		WorkerThreadPool.wait_for_task_completion(_works[index][0])
	_works.clear()
	if _station and not _station.is_inside_tree():
		_station.free()
	RoadShells.forget()
	if active:
		main.world.climate.desert = false
		RenderingServer.global_shader_parameter_set(&"sky_light", load("res://assets/city/sky_light.res"))


# --- Where things are -------------------------------------------------------

func along(at: Vector3) -> float:
	return surface.shift - at.z


func at(s: float, beside := 0.0, y := 0.0) -> Vector3:
	return Vector3(DesertMap.MIDDLE + map.road_x(s) + beside, y, surface.shift - s)


## Metres from the city, 0 when the player is not here.
func distance() -> float:
	return maxf(along(main.player.global_position), 0.0) if active else 0.0


func name_of(kind: StringName) -> String:
	return NAMES[kind]


## All cars that are here now.
func vehicles() -> Array[Vehicle]:
	var found: Array[Vehicle] = []
	for node in get_tree().get_nodes_in_group(&"vehicles"):
		found.append(node as Vehicle)
	return found


func tow_price() -> int:
	return mini(TOW_MOST, roundi(distance() / 1000.0 * TOW_PER_KM)) if active else 0


# --- Coming and going -------------------------------------------------------

func _through(body: Node3D, outwards: bool) -> void:
	var player := main.player
	var car := player.vehicle
	if busy or outwards == active or (body != player and body != car) or player.state == Player.State.MOVING_SEAT:
		return
	if car and outwards and car not in main.market.cars:
		player.notify("This car does not belong to you. It has to stay in the city")
		_turn_back(car)
		return
	if car and not outwards and car not in main.market.cars:
		player.notify("You already have %d cars. Without papers this one stays outside" % CarMarket.MAX_CARS)
		_turn_back(car)
		return
	travel(func() -> void:
		if outwards:
			enter(car)
		else:
			leave(car))


func _turn_back(car: Vehicle) -> void:
	car.linear_velocity = Vector3(0, 0, -4.0)


## Does something behind a black screen.
func travel(what: Callable) -> void:
	if busy:
		return
	busy = true
	_shade.visible = true
	var fade := create_tween()
	fade.tween_property(_shade, "color:a", 1.0, 0.35)
	await fade.finished
	what.call()
	for i in 6:
		await get_tree().physics_frame
	fade = create_tween()
	fade.tween_property(_shade, "color:a", 0.0, 0.6)
	busy = false
	await fade.finished
	if not busy:
		_shade.visible = false


func _prepare(number: int) -> void:
	map = DesertMap.new(number)
	surface = DesertSurface.new(map)
	if zombies.is_empty():
		_plain.mesh = PlaneMesh.new()
		(_plain.mesh as PlaneMesh).size = Vector2(7000, 7000)
		(_plain.mesh as PlaneMesh).material = DesertChunk.sand_material()
		_plain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_plain)
		_floor.collision_layer = Layers.WORLD
		_floor.set_meta(&"surface", SurfaceMap.Kind.GRAVEL)
		var ground := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(3000, 4, 3000)
		ground.shape = box
		ground.position.y = -3.45
		_floor.add_child(ground)
		add_child(_floor)
		var people: Array[StringName] = [&"male_adult_08", &"female_adult_05", &"male_adult_14", &"female_adult_09"]
		for i in ZOMBIES:
			var zombie := RoadZombie.new()
			zombie.name = "Zombie %d" % i
			add_child(zombie)
			zombie.setup(self, people[i])
			zombies.append(zombie)
		saucer = RoadSaucer.new()
		saucer.name = "Saucer"
		saucer.road = self
		add_child(saucer)
		_station = FuelStation.new()
		_station.brand = "LAST GAS"
		_station.price = RoadPlace.FUEL_PRICE
		_station.sold.connect(func(litres: float) -> void: main.career.count(&"litres", litres))
		add_child(_station)
		remove_child(_station)
		for kind: StringName in DesertMap.KINDS:
			RoadShells.copy(kind).free()


## Shows the desert around `s` and puts the city to sleep.
func _open(s: float) -> void:
	if map == null:
		_prepare(rng.randi() & 0x3fffffff)
	surface.shift = floorf(s / WRAP) * WRAP
	DesertChunk.tell_shift(surface.shift)
	if not active:
		active = true
		visible = true
		_farthest_here = s
		_sleep_city(true)
	_stream(s, true)
	set_physics_process(true)


func enter(car: Vehicle) -> void:
	_open(0.0)
	_arrive(car, at(ARRIVE), car.linear_velocity.length() if car else 0.0)
	if bed < 0:
		main.player.notify("The desert road. Nobody has ever seen its end")
	arrived.emit()


func leave(car: Vehicle) -> void:
	_close(car)
	_arrive(car, Vector3(World.AVENUE_X, 0, EXIT_Z - ARRIVE), car.linear_velocity.length() if car else 0.0)
	left.emit()
	main.save()


## Puts the player, or their car with them in it, in front of a tunnel. Both face -Z.
func _arrive(car: Vehicle, spot: Vector3, speed: float) -> void:
	if car:
		car.carry_over(Transform3D(Basis.IDENTITY, spot + Vector3(1.9, 0.05, 0)), clampf(speed, 2.0, 12.0))
	else:
		main.player.place(spot + Vector3(1.5, 0.1, 0), spot + Vector3(1.5, 1.6, -20))


## Ends the desert. `car` comes along, all others stay where they are.
func _close(car: Vehicle) -> void:
	if not active:
		return
	saucer.hide_away()
	for vehicle in vehicles():
		if vehicle != car:
			_put_away(vehicle)
	for index: int in chunks.keys():
		_drop(index)
	active = false
	visible = false
	set_physics_process(false)
	_sleep_city(false)


func _sleep_city(value: bool) -> void:
	var world := main.world
	world.climate.desert = value
	RenderingServer.global_shader_parameter_set(&"sky_light", _all_white() if value else load("res://assets/city/sky_light.res"))
	if value:
		for node: Node in world.get_children() + [main.traffic, main.people]:
			if node is Climate or node is LocalLights or node is PlanarMirror or node is Effects or node is Ambience:
				continue
			_hidden.append([node, node.process_mode, node.visible if node is Node3D else true])
			node.process_mode = Node.PROCESS_MODE_DISABLED
			if node is Node3D:
				node.visible = false
		for vehicle in vehicles():
			if vehicle != main.player.vehicle and not _is_here(vehicle):
				_rest(vehicle)
				_asleep.append(vehicle)
	else:
		for data in _hidden:
			if is_instance_valid(data[0]):
				data[0].process_mode = data[1]
				if data[0] is Node3D:
					data[0].visible = data[2]
		_hidden.clear()
		for vehicle in _asleep:
			if is_instance_valid(vehicle):
				_wake(vehicle)
		_asleep.clear()


static func _all_white() -> ImageTexture:
	if _white == null:
		var image := Image.create(4, 4, false, Image.FORMAT_L8)
		image.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(image)
	return _white


static func _is_here(vehicle: Vehicle) -> bool:
	return vehicle.global_position.x > DesertMap.MIDDLE * 0.5


func _rest(vehicle: Vehicle) -> void:
	vehicle.engine.stop()
	vehicle.process_mode = Node.PROCESS_MODE_DISABLED
	vehicle.visible = false
	vehicle.remove_from_group(&"vehicles")


func _wake(vehicle: Vehicle) -> void:
	vehicle.process_mode = Node.PROCESS_MODE_INHERIT
	vehicle.visible = true
	vehicle.add_to_group(&"vehicles")
	vehicle.reset_physics_interpolation()


## Something else moves this car, for example a tow truck.
func release(vehicle: Vehicle) -> void:
	if _away.has(vehicle):
		_away.erase(vehicle)
		_wake(vehicle)
	elif vehicle in _asleep:
		_asleep.erase(vehicle)
		_wake(vehicle)
	if vehicle.has_meta(&"wreck"):
		wrecks[vehicle.get_meta(&"wreck")] = {}
		vehicle.remove_meta(&"wreck")


## A car whose land is no longer there. Wrecks are written down, own cars wait.
func _put_away(vehicle: Vehicle) -> void:
	var s := along(vehicle.rest_transform().origin)
	if vehicle in main.market.cars:
		_rest(vehicle)
		_away[vehicle] = s
		return
	if vehicle.has_meta(&"wreck"):
		if vehicle.has_meta(&"touched"):
			wrecks[vehicle.get_meta(&"wreck")] = _record(vehicle)
			_forget_wrecks()
		vehicle.remove_from_group(&"vehicles")
		vehicle.queue_free()


func _record(vehicle: Vehicle) -> Dictionary:
	return {"s": along(vehicle.rest_transform().origin), "car": vehicle.to_dict()}


func _forget_wrecks() -> void:
	var known := wrecks.keys().filter(func(index: int) -> bool: return not wrecks[index].is_empty())
	known.sort_custom(func(a: int, b: int) -> bool: return absf(map.place(a).s - distance()) < absf(map.place(b).s - distance()))
	for index: int in known.slice(RECORDS):
		wrecks[index] = {}


## To another place on the road, or back into the city when `s` is negative.
func go_to(s: float) -> void:
	if active:
		for vehicle in vehicles():
			_put_away(vehicle)
		for index: int in chunks.keys():
			_drop(index)
	_open(s)


# --- Land -------------------------------------------------------------------

func _stream(s: float, at_once := false) -> void:
	var here := floori(s / DesertMap.CHUNK)
	var first := maxi(here - (BEHIND if _direction > 0 else AHEAD), -2)
	var last := here + (AHEAD if _direction > 0 else BEHIND)
	if at_once:
		first = maxi(here - BEHIND, -2)
	for index: int in chunks.keys():
		if index < first - 1 or index > last + 1:
			_drop(index)
	for index in range(first, last + 1):
		if not chunks.has(index) and not _works.has(index):
			var work := DesertChunk.Work.new(map, index)
			_works[index] = [WorkerThreadPool.add_task(work.run), work]
	var built := false
	for index: int in _works.keys():
		if not at_once and not WorkerThreadPool.is_task_completed(_works[index][0]):
			continue
		if built and not at_once:
			break  # one each time is enough
		WorkerThreadPool.wait_for_task_completion(_works[index][0])
		var work: DesertChunk.Work = _works[index][1]
		_works.erase(index)
		if index < first - 1 or index > last + 1 or chunks.has(index) or work.map != map:
			continue
		_lay(index, work)
		built = true
	for index in chunks:
		if absf(index - here) <= 2 or at_once:
			_fill(index, at_once)
	_plain.position = Vector3(snappedf(main.player.global_position.x, 512.0) if active and _is_near() else DesertMap.MIDDLE, -1.45, snappedf(surface.shift - s, 512.0))
	_floor.position = Vector3(_plain.position.x, 0, _plain.position.z)


func _is_near() -> bool:
	return absf(main.player.global_position.x - DesertMap.MIDDLE) < 20000.0


func _lay(index: int, work: DesertChunk.Work) -> void:
	var chunk := DesertChunk.new()
	add_child(chunk)
	chunk.build(work, surface)
	chunk.position = Vector3(DesertMap.MIDDLE, 0, surface.shift - index * DesertMap.CHUNK)
	chunks[index] = chunk
	if index == 0:
		var gate := RoadShells.copy(&"portal")
		gate.rotation.y = PI
		chunk.add_child(gate)
		_desert_door = _door(gate)
		_desert_door.body_entered.connect(func(body: Node3D) -> void: _through(body, false))


## Places come later than the land, and one after the other.
func _fill(index: int, all := false) -> void:
	var from := index * DesertMap.CHUNK
	for spot in map.places_between(from, from + DesertMap.CHUNK):
		if places.has(spot.index) or spot.s < from or spot.s >= from + DesertMap.CHUNK:
			continue
		var place := RoadPlace.new()
		place.position = Vector3(spot.x, 0, from - spot.s)
		place.rotation.y = map.heading(spot.s) - spot.side * PI * 0.5
		chunks[index].add_child(place)
		places[spot.index] = place
		place.setup(self, spot)
		if not all:
			break
	for vehicle: Vehicle in _away.keys():
		if not is_instance_valid(vehicle):
			_away.erase(vehicle)
		elif floori(_away[vehicle] / DesertMap.CHUNK) == index:
			vehicle.move_by(Vector3(0, 0, surface.shift - _away[vehicle] - vehicle.rest_transform().origin.z))
			_away.erase(vehicle)
			_wake(vehicle)
	for number: int in wrecks:
		var record: Dictionary = wrecks[number]
		if not record.is_empty() and not record.has("out") and floori(record.s / DesertMap.CHUNK) == index:
			record["out"] = true
			_restore_wreck(number, record)


func _drop(index: int) -> void:
	var from := index * DesertMap.CHUNK
	for number: int in places.keys():
		var place := places[number]
		if place.get_parent() == chunks[index]:
			for zombie in zombies:
				if zombie.place == place:
					zombie.hide_away()
			place.release()
			places.erase(number)
	for vehicle in vehicles():
		var s := along(vehicle.rest_transform().origin)
		if s >= from and s < from + DesertMap.CHUNK and vehicle != main.player.vehicle and _is_here(vehicle):
			_put_away(vehicle)
	chunks[index].queue_free()
	chunks.erase(index)


func take_station() -> FuelStation:
	if _station.get_parent():
		_station.get_parent().remove_child(_station)
	for point in _station.points:
		point.visible = true
	return _station


## Moves everything here, so that the player is near the origin again.
func _move_land(by: float) -> void:
	surface.shift += by
	DesertChunk.tell_shift(surface.shift)
	var way := Vector3(0, 0, by)
	for index in chunks:
		chunks[index].position += way
	for vehicle in vehicles():
		vehicle.move_by(way)
	for zombie in zombies:
		if zombie.state != RoadZombie.State.AWAY:
			zombie.global_position += way
			zombie.reset_physics_interpolation()
	if saucer.state != RoadSaucer.State.AWAY:
		saucer.global_position += way
		saucer.reset_physics_interpolation()
	var player := main.player
	player.global_position += way
	player.reset_physics_interpolation()
	if player.state == Player.State.ON_FOOT:
		player.view.snap()
	_plain.position += way
	_floor.position += way


# --- Wrecks -----------------------------------------------------------------

## A place wants its broken-down car. It is always the same one until somebody touches it.
func want_wreck(place: RoadPlace, where: Vector3, turn: float) -> void:
	var index := place.spot.index
	if wrecks.has(index):
		return
	var dice := RandomNumberGenerator.new()
	dice.seed = place.spot.seed + 7
	var config := RoadLoot.wreck(dice)
	var spot := place.global_transform * Transform3D(Basis(Vector3.UP, turn), where + Vector3(0, 0.05, 0))
	var car := _spawn(config, spot, index)
	RoadLoot.strip(car, dice)


func _spawn(config: VehicleConfig, spot: Transform3D, index: int) -> Vehicle:
	var car := CarCatalog.spawn(config)
	main.market.add_child(car)
	car.global_transform = spot
	car.reset_physics_interpolation()
	car.set_meta(&"wreck", index)
	main._adopt(car)
	car.parking_brake = true
	return car


func _restore_wreck(index: int, record: Dictionary) -> void:
	var data: Dictionary = record.car
	var model := StringName(data.get("model", ""))
	if not CarCatalog.IDS.has(model):
		wrecks[index] = {}
		return
	var car := _spawn(CarCatalog.new_config(model, Color.GRAY), _place_from(data.get("transform"), record.s), index)
	car.set_meta(&"touched", true)
	car.from_dict(data)


func _place_from(value: Variant, s: float) -> Transform3D:
	if value is Array and value.size() == 7:
		var turn := Quaternion(value[3], value[4], value[5], value[6])
		if turn.length_squared() > 0.5 and absf(value[0] - DesertMap.MIDDLE) < 1200.0:
			return Transform3D(Basis(turn.normalized()), Vector3(value[0], clampf(value[1], -1.0, 40.0) + 0.05, surface.shift - s))
	return Transform3D(Basis(Vector3.UP, map.heading(s)), at(s, 2.0, 0.05))


## Whoever gets a wreck going may keep it.
func _on_vehicle(car: Vehicle) -> void:
	if not active or car == null or not car.has_meta(&"wreck"):
		return
	car.set_meta(&"touched", true)
	if main.market.claim(car):
		wrecks[car.get_meta(&"wreck")] = {}
		car.remove_meta(&"wreck")
		main.car = car
		main.career.count(&"wrecks")
		main.player.notify("Finders keepers. The %s is yours now" % car.config.display_name)
	else:
		main.player.notify("You already have %d cars, so you cannot keep this one" % CarMarket.MAX_CARS)


# --- What happens -----------------------------------------------------------

func _physics_process(dt: float) -> void:
	if busy:
		return
	_tick += 1
	var player := main.player
	var s := along(player.global_position)
	if player.global_position.z < -WRAP * 0.75:
		_move_land(WRAP)
	elif player.global_position.z > WRAP * 0.45 and surface.shift > 0.0:
		_move_land(-WRAP)
	if s > _farthest_here + 60.0:
		_direction = 1
		_farthest_here = s
	elif s < _farthest_here - 60.0:
		_direction = -1
		_farthest_here = s
	elif signf(s - _farthest_here) == _direction:
		_farthest_here = s
	if _tick % 12 == 0:
		_stream(s)
		best = maxf(best, s)
		main.career.record(&"road_km", floorf(best / 100.0) / 10.0)
	needs.tick(dt, 1.0 + 0.6 * clampf((player.ground_speed() - 2.6) / 2.6, 0.0, 1.0) if player.state == Player.State.ON_FOOT else 0.8)
	for index in places:
		places[index].tick(dt)
	if _tick % 30 == 0:
		_people(s)
		_mark_touched()
	if s > SAUCER_FROM and saucer.state == RoadSaucer.State.AWAY and main.world.climate.darkness > 0.9:
		_saucer_wait -= dt
		if _saucer_wait <= 0.0:
			_saucer_wait = rng.randf_range(150.0, 360.0)
			if not is_guarded(player.global_position):
				saucer.come(player.global_position + Vector3(rng.randf_range(-160, 160), 95.0, -260.0 * _direction))
				player.notify("What is that light over there?")
	if player.global_position.y < -8.0:
		player.place(at(s, 2.0, 0.2), at(s + 20.0, 2.0, 1.6))


## Zombies wait at the places nearby, never more than there are models for.
func _people(s: float) -> void:
	for index in places:
		var place := places[index]
		var away := absf(place.spot.s - s)
		var here := zombies.filter(func(one: RoadZombie) -> bool: return one.place == place)
		if away > 190.0:
			for zombie: RoadZombie in here:
				zombie.hide_away()
			continue
		if away > 150.0 or away < 25.0 or place.zombie_spots.is_empty() or not here.is_empty() or place.get_meta(&"peopled", false):
			continue
		place.set_meta(&"peopled", true)
		var dice := RandomNumberGenerator.new()
		dice.seed = place.spot.seed + 3
		var most := mini(DesertMap.KINDS[place.spot.kind][2], place.zombie_spots.size())
		var count := dice.randi_range(0, most)
		if main.world.climate.darkness > 0.6:
			count = most
		count -= int(_killed.get(index, 0))
		for spot in place.zombie_spots.slice(0, maxi(count, 0)):
			for zombie in zombies:
				if zombie.state == RoadZombie.State.AWAY:
					zombie.appear(place, spot)
					break


func _mark_touched() -> void:
	for vehicle in vehicles():
		if vehicle.has_meta(&"wreck") and vehicle.global_position.distance_to(main.player.global_position) < 5.0:
			vehicle.set_meta(&"touched", true)


func killed(zombie: RoadZombie) -> void:
	_killed[zombie.place.spot.index] = int(_killed.get(zombie.place.spot.index, 0)) + 1
	main.career.count(&"zombies")


func make_noise(from: Vector3, how_far: float) -> void:
	for zombie in zombies:
		zombie.hears(from, how_far)


func is_guarded(where: Vector3) -> bool:
	for index in places:
		if places[index].beacon and places[index].global_position.distance_to(where) < 500.0:
			return true
	return false


func saucer_down() -> void:
	main.player.wallet.earn(50000, "Reward for a strange find")
	main.career.count(&"saucers")
	main.player.notify("It is down! Somebody will pay %s for the pieces" % Wallet.money(50000))


func sound(key: StringName, where: Vector3, loud := 0.0) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = SoundBank.one_shot(key)
	player.volume_db = loud
	player.unit_size = 8.0 + maxf(loud, 0.0) * 3.0
	player.max_distance = 400.0
	add_child(player)
	player.global_position = where
	player.play()
	player.finished.connect(player.queue_free)


## Hurts everybody around, throws cars and sets off pumps next to it.
func explode(where: Vector3, strength: float, why: String) -> void:
	sound(&"blast", where, 8.0)
	var fire := flames(Vector3.ZERO)
	fire.scale = Vector3.ONE * (1.3 + strength)
	add_child(fire)
	fire.global_position = where
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 14.0
	light.omni_range = 16.0 * strength + 6.0
	add_child(light)
	light.global_position = where + Vector3.UP
	var fade := create_tween()
	fade.tween_property(light, "light_energy", 0.0, 0.9)
	fade.parallel().tween_property(fire, "scale", Vector3.ONE * 0.05, 1.1).set_ease(Tween.EASE_IN)
	fade.tween_callback(light.queue_free)
	fade.tween_callback(fire.queue_free)
	for i in 4:
		Effects.burst(&"sparks", where + Vector3(rng.randf_range(-1, 1), 0.4, rng.randf_range(-1, 1)))
		Effects.burst(&"dust", where + Vector3(rng.randf_range(-1.5, 1.5), 0.6 + i * 0.4, rng.randf_range(-1.5, 1.5)))
	var reach := 4.0 + 4.0 * strength
	var player := main.player
	var away := player.global_position.distance_to(where)
	if away < reach:
		var force := 1.0 - away / reach
		var inside := 0.35 if player.state == Player.State.DRIVING else 1.0
		needs.harm(130.0 * strength * force * inside, why)
		if player.state == Player.State.ON_FOOT:
			player.velocity += (player.global_position - where).normalized() * 6.0 * force + Vector3.UP * 3.0 * force
	for vehicle in vehicles():
		var gap := vehicle.global_position.distance_to(where)
		if gap < reach:
			var force := 1.0 - gap / reach
			var push := (vehicle.global_position + Vector3.UP * 0.8 - where).normalized() * 6.0 * strength * force
			vehicle.apply_impulse(push * vehicle.mass, vehicle.global_basis * Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-1, 1)))
			DamageSystem.apply_impact(vehicle.condition, vehicle.global_basis.inverse() * push * 1.6)
	for zombie in zombies:
		if zombie.is_up() and zombie.global_position.distance_to(where) < reach:
			zombie.hit(200.0, (zombie.global_position - where).normalized() * 7.0 + Vector3.UP * 4.0)
	make_noise(where, 90.0)
	for index in places:
		var place := places[index]
		if place.station and place.burnt <= 0.0 and place.global_position.distance_to(where) < 5.0 + strength * 2.0:
			place.ignite()


static var _fire: Array[ArrayMesh] = []

## A still picture of fire: three glowing tongues. Good enough for a second, or behind smoke.
static func flames(where: Vector3) -> Node3D:
	if _fire.is_empty():
		for data: Array in [[Color(1.0, 0.3, 0.05, 0.5), 1.0], [Color(1.0, 0.6, 0.12, 0.6), 0.7], [Color(1.0, 0.9, 0.55, 0.8), 0.42]]:
			var b := MeshBuilder.new()
			var size: float = data[1]
			for i in 4:
				var a := i * 1.7
				var foot := Vector3(cos(a), 0, sin(a)) * 0.35 * size
				b.lathe(PackedVector2Array([Vector2(0, -0.2), Vector2(0.55, 0.1), Vector2(0.6, 0.5), Vector2(0.34, 1.1 + 0.2 * i), Vector2(0, 1.7 + 0.35 * i)]), foot, Vector3(cos(a) * 0.18, 1, sin(a) * 0.18).normalized(), 10)
			var mat := MeshBuilder.glow(data[0], 4.0)
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_fire.append(b.mesh(mat))
	var root := Node3D.new()
	root.position = where
	for i in 3:
		var node := MeshInstance3D.new()
		node.mesh = _fire[i]
		node.scale = Vector3.ONE * [1.0, 0.75, 0.5][i]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
	return root


## The player's car crashed into something.
func crashed(delta_v: float, car: Vehicle) -> void:
	if not active or busy or car != main.player.vehicle:
		return
	if delta_v > 5.0:
		needs.harm((delta_v - 5.0) * 5.5, "You did not survive the crash unharmed")
	for index in places:
		var place := places[index]
		if place.station and delta_v > 4.0 and place.burnt <= 0.0:
			for x: float in FuelStation.PUMPS:
				if place.to_global(Vector3(x, 0.5, 0)).distance_to(car.global_position) < 3.4:
					place.ignite()
					return


# --- Beds and bad ends ------------------------------------------------------

func sleep_at(place: RoadPlace) -> void:
	if zombies.any(func(one: RoadZombie) -> bool: return one.state == RoadZombie.State.CHASE):
		main.player.notify("Not while somebody is after you")
		return
	bed = place.spot.index
	travel(func() -> void:
		needs.sleep()
		main._rest())


func _on_passed_out(why: String) -> void:
	if not active or busy:
		needs.recover()
		return
	travel(func() -> void: _wake_up(why))


## Found by somebody and brought to the last bed, with the car.
func _wake_up(why: String) -> void:
	var player := main.player
	var car := player.vehicle
	if player.state != Player.State.ON_FOOT:
		player.vehicle_actions.throw_out()
	if car == null and main.car and (_away.has(main.car) or main.car in vehicles()) and main.car in main.market.cars:
		car = main.car
	var index := maxi(bed, 0)
	var spot := map.place(index)
	saucer.hide_away()
	for zombie in zombies:
		zombie.hide_away()
	go_to(spot.s)
	var place := places[index]
	var beside := place.to_global(place.wake if place.wake.is_finite() else Vector3(0, 0.1, 3))
	player.place(beside, place.to_global(Vector3(0, 1.4, 12)))
	if car:
		if _away.has(car):
			release(car)
		car.teleport(Transform3D(place.global_basis * Basis(Vector3.UP, PI * 0.5), place.to_global(place.parking) + Vector3.UP * 0.05))
	needs.recover()
	var bill := player.wallet.charge(RESCUE, "Found on the road", PriceList.TOW_DEBT_LIMIT)
	main.world.climate.skip_to(7.0)
	player.notify("%s. Somebody brought you to the %s and took %s" % [why, name_of(spot.kind), Wallet.money(bill)])
	main.save()


# --- Saving -----------------------------------------------------------------

func to_dict() -> Dictionary:
	if map == null:
		return {}
	var left_cars := []
	for i in main.market.cars.size():
		var car := main.market.cars[i]
		var out := _away.has(car)
		if out or (active and car.is_in_group(&"vehicles")):
			left_cars.append({"car": 0 if car == main.car else main.market.cars.filter(func(one: Vehicle) -> bool: return one != main.car).find(car) + 1,
					"s": _away[car] if out else along(car.rest_transform().origin), "at": SaveGame.pack_transform(car.rest_transform())})
	var known := {}
	for index: int in wrecks:
		var record: Dictionary = wrecks[index]
		known[str(index)] = {} if record.is_empty() else {"s": record.s, "car": record.car}
	if active:
		for vehicle in vehicles():
			if vehicle.has_meta(&"wreck") and vehicle.has_meta(&"touched"):
				known[str(vehicle.get_meta(&"wreck"))] = _record(vehicle)
	var marks := {}
	for index: int in taken:
		marks[str(index)] = taken[index]
	var result := {"seed": map.number, "active": active, "best": best, "bed": bed, "needs": needs.to_dict(), "taken": marks, "wrecks": known, "cars": left_cars}
	if active:
		var feet := main.player.global_position
		if main.player.vehicle:
			var exit := main.player.find_exit(main.player.vehicle)
			feet = exit if exit.is_finite() else feet + Vector3(2, 0.3, 0)
		result["player"] = [along(feet), feet.x - DesertMap.MIDDLE, feet.y]
	return result


## `order` are the own cars as they were saved: the one in use first.
func from_dict(data: Dictionary, order: Array[Vehicle]) -> void:
	if not data.has("seed"):
		return
	_prepare(int(data.seed))
	best = maxf(0.0, data.get("best", 0.0))
	bed = clampi(int(data.get("bed", -1)), -1, 1000000)
	needs.from_dict(data.get("needs", {}))
	for key: String in data.get("taken", {}):
		if key.is_valid_int() and int(key) >= 0:
			taken[int(key)] = int(data.taken[key])
	for key: String in data.get("wrecks", {}):
		if key.is_valid_int() and int(key) >= 0:
			var record: Dictionary = data.wrecks[key]
			wrecks[int(key)] = record if record.has("s") and record.has("car") and record.s > -200.0 and record.s < 1e7 else {}
	for entry: Dictionary in data.get("cars", []):
		var index := int(entry.get("car", -1))
		var s: float = entry.get("s", -1.0)
		if index < 0 or index >= order.size() or s < -30.0 or s > 1e7 or _away.has(order[index]):
			continue
		surface.shift = floorf(s / WRAP) * WRAP
		var car := order[index]
		car.move_to(_place_from(entry.get("at"), s))
		_rest(car)
		_away[car] = s
	var feet: Array = data.get("player", [])
	if data.get("active", false) and feet.size() == 3 and feet[0] > -30.0 and feet[0] < 1e7 and absf(feet[1]) < 3000.0:
		_open(feet[0])
		var spot := Vector3(DesertMap.MIDDLE + feet[1], clampf(feet[2], -1.5, 60.0) + 0.1, surface.shift - feet[0])
		main.player.place(spot, order[0].global_position + Vector3.UP if _is_here(order[0]) else spot + Vector3(0, 1.6, -20))


## Back to the state before anybody had been here; for loading another game.
func reset() -> void:
	if active:
		for vehicle in vehicles():
			_put_away(vehicle)
		_close(null)
		main.player.place(main.world.garage.player_spot(), main.world.garage.player_spot() + Vector3(0, 1.6, -5))
	for vehicle: Vehicle in _away.keys():
		if is_instance_valid(vehicle):
			_wake(vehicle)
	_away.clear()
	taken.clear()
	wrecks.clear()
	_killed.clear()
	bed = -1
	best = 0.0
