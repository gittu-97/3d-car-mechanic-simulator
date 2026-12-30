class_name VehicleDriverInput
extends Node
## Turns keyboard or gamepad input into smooth pedal and steering positions for the parent vehicle.

@onready var _vehicle: Vehicle = get_parent()
var _was_braking := false


func _physics_process(dt: float) -> void:
	if _vehicle.driver == null:
		return
	var gas := Input.get_action_strength("accelerate")
	var stop := Input.get_action_strength("brake")
	if not _vehicle.gearbox.manual:
		if _vehicle.gearbox.gear == Gearbox.REVERSE:
			var swap := gas
			gas = stop
			stop = swap
		_auto_direction(stop)
	_was_braking = stop > 0.0

	if gas > 0.0 and _vehicle.gearbox.gear != Gearbox.NEUTRAL and _vehicle.engine.is_running():
		_vehicle.parking_brake = false
	_vehicle.throttle = move_toward(_vehicle.throttle, gas, dt * (3.5 if gas > 0.0 else 7.0))
	_vehicle.brake = move_toward(_vehicle.brake, stop, dt * (4.0 if stop > 0.0 else 8.0))
	_vehicle.steer = Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
	_vehicle.handbrake = Input.get_action_strength("handbrake")
	_vehicle.clutch = move_toward(_vehicle.clutch, Input.get_action_strength("clutch"),
			dt * (12.0 if Input.is_action_pressed("clutch") else 2.2))
	_vehicle.horn = Input.is_action_pressed("horn") and _vehicle.condition.electrical.powered
	_vehicle.washing = Input.is_action_pressed("wash")


## Automatic: pressing the brake again once stopped changes direction, and W/S
## in neutral picks drive or reverse.
func _auto_direction(stop: float) -> void:
	var box := _vehicle.gearbox
	if not _vehicle.engine.is_running():
		return
	if box.gear == Gearbox.NEUTRAL:
		if Input.is_action_pressed("accelerate"):
			box.select(1)
		elif Input.is_action_pressed("brake"):
			box.select(Gearbox.REVERSE)
	elif stop > 0.0 and not _was_braking and absf(_vehicle.forward_speed()) < 0.6:
		box.select(1 if box.gear == Gearbox.REVERSE else Gearbox.REVERSE)


func _unhandled_input(event: InputEvent) -> void:
	if _vehicle.driver == null:
		return
	if GameInput.began(event, "ignition"):
		_vehicle.toggle_ignition()
	elif GameInput.began(event, "gear_up"):
		_on_gear_key(1)
	elif GameInput.began(event, "gear_down"):
		_on_gear_key(-1)
	elif GameInput.began(event, "headlights"):
		_vehicle.headlights = not _vehicle.headlights
	elif GameInput.began(event, "indicator_left"):
		_vehicle.indicator = 0 if _vehicle.indicator == -1 else -1
	elif GameInput.began(event, "indicator_right"):
		_vehicle.indicator = 0 if _vehicle.indicator == 1 else 1


func _on_gear_key(direction: int) -> void:
	var box := _vehicle.gearbox
	var target := box.gear + direction
	if not box.manual:
		if direction < 0:
			return
		target = 1 if box.gear <= Gearbox.NEUTRAL else Gearbox.REVERSE
	# Never engage a gear against the direction of travel.
	var speed := _vehicle.forward_speed()
	if (target == Gearbox.REVERSE and speed > 1.5) or (target > 0 and speed < -1.5):
		return
	box.select(target, _vehicle.clutch)
