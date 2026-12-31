class_name VehicleInteractionController
extends Node
## Connects the character to cars: getting in and out, and what the body does while the player
## opens, repairs or fills something. The effects come from the systems of the car itself
## (HingedPanel, VehicleService); this node starts them when the animation says that the hand
## is there, and shows the work while it lasts.

signal action_started(id: StringName, target: Interactable)
signal action_finished(id: StringName, target: Interactable, completed: bool)

const ENTER_REACH := 1.5  ## metres from the car's bodywork
const MAX_EXIT_SPEED := 1.2  ## m/s
const PATIENCE := 0.4  ## s, then things happen even if the animation has not reported
const DOOR_WALK := 3.6  ## m/s around the car
const WORK_DISTANCE := 0.62  ## metres between the visible body and its work
const LONGEST_STEP := 0.6
const STEP_SPEED := 1.8  ## m/s

var action := &""  ## ActionCatalog id of what the body does right now
var target: Interactable = null
var age := 0.0  ## s since the action began
var last_trigger := &""  ## what set off the last effect: &"animation" or &"timer"
var _pending: Callable  ## effect waiting for the hand
var _pending_event := &""
var _pending_left := 0.0
var _length := 0.0
var _moving := &""  ## &"in" or &"out" while changing seats
var _clock := 0.0
var _from := Transform3D.IDENTITY
var _step := Vector3.ZERO  ## how far the visible body has stepped up to its work
var _seen: Dictionary[StringName, bool] = {}  ## clip events since the seat change began
@onready var player: Player = owner


func _ready() -> void:
	await player.ready
	player.animation.event.connect(_on_event)


# --- Working ----------------------------------------------------------------

func is_busy() -> bool:
	return _pending.is_valid()


## An instant interaction: plays its motion and does it, at the moment of contact if it matters.
func perform(on: Interactable) -> void:
	_begin(on)
	var data := ActionCatalog.of(action)
	player.animation.play_once(ActionCatalog.state_for(action, height_of(on)))
	_length = player.animation.length_of(data.state)
	if data.get("wait", false):
		_expect(&"contact", func() -> void:
			if is_instance_valid(on) and on.prompt() != "" and on.blocked() == "":
				on.interact(player))
	else:
		on.interact(player)


## The player holds E: the motion goes on until end_work().
func start_work(on: Interactable) -> void:
	_begin(on)


func end_work(completed: bool) -> void:
	_finish(completed)


func _begin(on: Interactable) -> void:
	if action != &"":
		_finish(true)
	player.animation.stop_once()
	target = on
	action = on.action()
	age = 0.0
	_length = 0.0
	action_started.emit(action, on)


func _finish(completed: bool) -> void:
	if action == &"":
		return
	var id := action
	var was := target
	action = &""
	target = null
	action_finished.emit(id, was if is_instance_valid(was) else null, completed)


func _expect(event: StringName, effect: Callable) -> void:
	_pending = effect
	_pending_event = event
	_pending_left = PATIENCE


func _on_event(id: StringName) -> void:
	_seen[id] = true
	if _pending.is_valid() and id == _pending_event:
		_trigger(&"animation")


func _trigger(by: StringName) -> void:
	var effect := _pending
	_pending = Callable()
	last_trigger = by
	effect.call()


## Looks into the open engine bay first, then calls `show`. Elsewhere it shows at once.
func inspect(car: Vehicle, show: Callable) -> void:
	var place := car.to_local(player.global_position)
	if is_busy():
		return
	if not car.model.panels[&"hood"].is_open or place.z > -1.0:
		show.call()
		return
	action = &"inspect_engine"
	target = null
	age = 0.0
	_length = 0.9
	action_started.emit(action, null)
	player.animation.play_once(&"Inspect")
	_expect(&"look", show)


func height_of(on: Interactable) -> float:
	return on.to_global(on.focus).y - player.global_position.y


## State of the animation tree for the work in progress, or an empty name.
func work_state() -> StringName:
	if not player.interactor.is_working() or not is_instance_valid(target):
		return &""
	return ActionCatalog.state_for(action, height_of(target))


## The point the body turns to and the hands reach for, or Vector3.INF.
func focus() -> Vector3:
	if is_instance_valid(target) and target.is_inside_tree():
		return target.to_global(target.focus)
	return Vector3.INF


func is_near_low_target() -> bool:
	var seen := player.interactor.current
	return seen != null and height_of(seen) < ActionCatalog.LOW


func _physics_process(dt: float) -> void:
	age += dt
	if _pending.is_valid():
		_pending_left -= dt
		if _pending_left <= 0.0:
			_trigger(&"timer")
	if action != &"" and not player.interactor.is_working() and age > _length and not is_busy():
		if action == &"inspect_engine":
			player.animation.stop_once()
		_finish(true)
	if player.state == Player.State.DRIVING:
		player.global_position = player.vehicle.global_position


# --- Getting in and out -----------------------------------------------------

## Closest car whose bodywork is within reach, or null.
func nearby_vehicle() -> Vehicle:
	var best: Vehicle = null
	var best_distance := ENTER_REACH
	for node in get_tree().get_nodes_in_group(&"vehicles"):
		var car := node as Vehicle
		var local := car.to_local(player.global_position)
		var gap := Vector2(maxf(absf(local.x) - 0.8, 0.0), maxf(absf(local.z) - 1.95, 0.0)).length()
		if gap < best_distance and absf(local.y) < 2.0:
			best = car
			best_distance = gap
	return best


func enter(car: Vehicle) -> void:
	if player.state != Player.State.ON_FOOT or car.driver != null or is_busy():
		return
	if car.jack_corner >= 0:
		player.notify("Take the car off the jack first")
		return
	player.interactor.stop()
	_finish(false)
	player.set_crouching(false)
	player.state = Player.State.MOVING_SEAT
	player.vehicle = car
	player.shape.set_deferred("disabled", true)
	player.velocity = Vector3.ZERO
	await _walk_to_door(car)
	var door := car.model.driver_door
	_start_moving(&"in", &"EnterVehicle", car)
	action_started.emit(&"enter_vehicle", null)
	await _reached(&"contact", 0.3)
	door.set_open(true)
	await _clock_at(0.35)
	player.view.blend_from(player.camera.global_transform, true)
	await _reached(&"seated", 0.75)
	door.set_open(false)
	await _clock_at(1.08)
	_moving = &""
	player.state = Player.State.DRIVING
	player.view.arrived()
	var rig: VehicleCameraRig = car.get_node("CameraRig")
	var outside := player.view.is_third_person()
	if outside and rig.mode == VehicleCameraRig.Mode.COCKPIT:
		rig.mode = VehicleCameraRig.Mode.CHASE
	car.set_driver(player)
	if outside:
		rig.ease_from(player.camera.global_transform)
	action_finished.emit(&"enter_vehicle", null, true)
	player.vehicle_changed.emit(car)


func leave() -> void:
	if player.state != Player.State.DRIVING:
		return
	var car := player.vehicle
	if car.linear_velocity.length() > MAX_EXIT_SPEED:
		player.notify("Stop the car before getting out")
		return
	var spot := find_exit(car)
	if not spot.is_finite():
		player.notify("There is no room to get out here")
		return
	player.state = Player.State.MOVING_SEAT
	var view_from := get_viewport().get_camera_3d().global_transform
	car.set_driver(null)
	var door := car.model.driver_door
	_start_moving(&"out", &"ExitVehicle", car)
	action_started.emit(&"exit_vehicle", null)
	door.set_open(true)
	player.place(spot, car.global_transform * Vector3(0, 1.2, -0.6))
	player.vehicle = null
	player.view.blend_from(view_from, false)
	player.camera.make_current()
	player.vehicle_changed.emit(null)
	await _clock_at(0.6)
	player.shape.disabled = false
	player.state = Player.State.ON_FOOT
	await _reached(&"outside", 0.35)
	action_finished.emit(&"exit_vehicle", null, true)
	if car.driver == null:
		door.set_open(false)


## Out of the seat at once, wherever the car is; for somebody who lost consciousness.
func throw_out() -> void:
	var car := player.vehicle
	_moving = &""
	_finish(false)
	if car:
		car.set_driver(null)
		car.model.driver_door.set_open(false)
	player.vehicle = null
	player.shape.disabled = false
	player.state = Player.State.ON_FOOT
	player.camera.make_current()
	player.vehicle_changed.emit(null)


func _start_moving(way: StringName, state: StringName, car: Vehicle) -> void:
	_seen.clear()
	_moving = way
	_clock = 0.0
	_from = player.body.global_transform
	player.animation.play_once(state if car.model.driver_side < 0.0 else StringName(state + "Right"))


## Waits for an event of the clip, but not longer than `limit` seconds.
func _reached(event: StringName, limit: float) -> void:
	while limit > 0.0 and not _seen.has(event):
		await get_tree().physics_frame
		if not get_tree().paused:
			limit -= get_physics_process_delta_time()


func _clock_at(time: float) -> void:
	while _clock < time:
		await get_tree().physics_frame


## The seat change is over but the player is not driving yet.
func is_seated() -> bool:
	return _moving == &"in"


func in_cockpit() -> bool:
	return player.vehicle != null and player.state == Player.State.DRIVING \
			and (player.vehicle.get_node("CameraRig") as VehicleCameraRig).mode == VehicleCameraRig.Mode.COCKPIT


## Where the feet stand while the door is opened, local to the car.
func _door_spot(car: Vehicle) -> Vector3:
	return Vector3(car.model.driver_side * (absf(car.model.driver_door.position.x) + 0.58), 0, car.model.eye.origin.z + 0.12)


## Walks around the car if the player is not at the driver's door yet.
func _walk_to_door(car: Vehicle) -> void:
	var side := car.model.driver_side
	var door := _door_spot(car)
	var here := car.to_local(player.global_position)
	if Vector2(here.x - door.x, here.z - door.z).length() < 1.3:
		return
	var routes: Array = []
	if here.x * side > 0.85:
		routes.append([door])
	for end: float in ([-1.0, 1.0] if here.z < 0.0 else [1.0, -1.0]):
		var corner := Vector3(side * 1.4, 0, end * 2.6)
		routes.append([corner, door] if absf(here.z) > 2.05 and here.z * end > 0.0 else [Vector3(-side * 1.4, 0, end * 2.6), corner, door])
	for route: Array in routes:
		if _is_free(car, here, route):
			for stop: Vector3 in route:
				await _walk_to(car, stop)
			break
	player.velocity = Vector3.ZERO


func _is_free(car: Vehicle, from: Vector3, route: Array) -> bool:
	var space := car.get_world_3d().direct_space_state
	for stop: Vector3 in route:
		var query := PhysicsRayQueryParameters3D.create(car.to_global(from + Vector3.UP * 0.9), car.to_global(stop + Vector3.UP * 0.9), Layers.WORLD)
		if not space.intersect_ray(query).is_empty():
			return false
		from = stop
	return true


func _walk_to(car: Vehicle, stop: Vector3) -> void:
	while true:
		var dt := get_physics_process_delta_time()
		var way := (car.to_global(stop) - player.global_position) * Vector3(1, 0, 1)
		if way.length() < DOOR_WALK * dt * 1.5:
			return
		player.velocity = way.normalized() * DOOR_WALK
		player.global_position += player.velocity * dt
		if not player.view.is_third_person():
			player.view.yaw = lerp_angle(player.view.yaw, atan2(-way.x, -way.z), 1.0 - exp(-8.0 * dt))
			player.view.pitch = lerpf(player.view.pitch, -0.1, 1.0 - exp(-8.0 * dt))
		await get_tree().physics_frame


## The player may work from further away than arms are long. The visible body then steps up
## to the work, as far as the car allows. The player's own position does not change.
func _step_closer(dt: float) -> void:
	var goal := Vector3.ZERO
	var point := focus()
	if point.is_finite() and player.ground_speed() < 0.45 and player.state == Player.State.ON_FOOT \
			and action not in [&"interact", &"open_door", &"close_door", &"measure"]:
		var way := (point - player.global_position) * Vector3(1, 0, 1)
		var missing := clampf(way.length() - WORK_DISTANCE, 0.0, LONGEST_STEP)
		if missing > 0.02:
			var hit := KinematicCollision3D.new()
			goal = way.normalized() * missing
			if player.test_move(player.global_transform.translated(Vector3.UP * 0.05), goal, hit):
				goal = hit.get_travel()
	var before := _step
	_step = _step.move_toward(goal, STEP_SPEED * dt)
	if dt > 0.0 and before != _step and player.ground_speed() < 0.45:
		var along := (_step - before) / dt
		player.animation.speed = along.length() * (1.0 if along.dot(-player.body.global_basis.z) >= 0.0 else -1.0)


## Where the visible body is in this frame.
func body_transform(dt: float) -> Transform3D:
	_step_closer(dt)
	var standing := Transform3D(Basis(Vector3.UP, player.controller.facing), player.feet() + _step)
	if player.state == Player.State.DRIVING:
		return _seat(player.vehicle)
	if _moving == &"":
		return standing
	_clock += dt
	if _moving == &"in":
		var car := player.vehicle.get_global_transform_interpolated()
		var at := car * _door_spot(player.vehicle)
		at.y = player.feet().y
		var way := car.basis * Vector3(-player.vehicle.model.driver_side, 0, -0.5)
		var beside := Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)), at)
		return _from.interpolate_with(beside, smoothstep(0.0, 0.3, _clock)).interpolate_with(_seat(player.vehicle), smoothstep(0.4, 1.0, _clock))
	if _clock > 0.9:
		_moving = &""
	return _from.interpolate_with(standing, smoothstep(0.1, 0.78, _clock))


func _seat(car: Vehicle) -> Transform3D:
	var eyes := MotionLibrary.seated_eye() * player.body.height / 1.82
	return car.get_global_transform_interpolated() * Transform3D(Basis.IDENTITY, car.model.eye.origin - eyes)


## Free standing position around the car: driver side first, the roof as last resort.
## Returns Vector3.INF when there is none.
func find_exit(car: Vehicle) -> Vector3:
	var side := car.model.driver_side
	var yaw := Basis(Vector3.UP, atan2(car.global_basis.z.x, car.global_basis.z.z))
	var space := car.get_world_3d().direct_space_state
	var probe := CapsuleShape3D.new()
	probe.radius = Player.RADIUS
	probe.height = Player.HEIGHT
	for offset: Vector3 in [Vector3(side * 1.4, 0, 0.1), Vector3(-side * 1.4, 0, 0.1), Vector3(side * 1.4, 0, 1.4),
			Vector3(0, 0, 2.6), Vector3(0, 0, -2.7), Vector3(0, 1.4, 0.3)]:
		var at := car.global_position + yaw * offset
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.4, at + Vector3.DOWN * 2.0, Layers.SOLID)
		var ground := space.intersect_ray(ray)
		if ground.is_empty():
			continue
		var spot: Vector3 = ground.position + Vector3.UP * 0.04
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = probe
		query.transform = Transform3D(Basis.IDENTITY, spot + Vector3.UP * Player.HEIGHT * 0.5)
		query.collision_mask = Layers.SOLID
		if not space.intersect_shape(query, 1).is_empty():
			continue
		# Never step through a wall
		var path := PhysicsRayQueryParameters3D.create(car.global_position + Vector3.UP, spot + Vector3.UP, Layers.WORLD)
		if space.intersect_ray(path).is_empty():
			return spot
	return Vector3.INF
