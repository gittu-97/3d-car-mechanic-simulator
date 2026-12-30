class_name Gearbox
extends RefCounted
## Gear selection and clutch engagement for automatic and manual driving.

signal shifted(gear: int)

const REVERSE := -1
const NEUTRAL := 0

var gear := NEUTRAL
var manual := false
var auto_clutch := true
var engagement := 0.0  ## 0 = clutch open, 1 = fully locked
var shift_time: float  ## seconds; grows as the gearbox wears
var _config: VehicleConfig
var _shift_left := 0.0
var _cooldown := 0.0


func _init(config: VehicleConfig) -> void:
	_config = config
	shift_time = config.shift_time


func ratio(for_gear := gear) -> float:
	if for_gear == REVERSE:
		return -_config.reverse_ratio * _config.final_drive
	if for_gear == NEUTRAL:
		return 0.0
	return _config.gear_ratios[for_gear - 1] * _config.final_drive


func is_shifting() -> bool:
	return _shift_left > 0.0


func label() -> String:
	if gear == REVERSE:
		return "R"
	if gear == NEUTRAL:
		return "N"
	return str(gear) if manual else "D%d" % gear


## Returns false when the change is not possible.
func select(new_gear: int, clutch_pedal := 1.0) -> bool:
	if new_gear < REVERSE or new_gear > _config.gear_ratios.size() or new_gear == gear:
		return false
	if manual and not auto_clutch and clutch_pedal < 0.5 and new_gear != NEUTRAL:
		return false  # gears grind: the clutch has to be pressed
	gear = new_gear
	_shift_left = shift_time
	_cooldown = 0.4 + shift_time
	engagement = 0.0
	shifted.emit(gear)
	return true


func tick(dt: float, throttle: float, braking: bool, clutch_pedal: float,
		engine_rpm: float, wheel_omega: float, ground_speed: float) -> void:
	_shift_left = maxf(0.0, _shift_left - dt)
	_cooldown = maxf(0.0, _cooldown - dt)
	if not manual and gear > NEUTRAL:
		_auto_shift(throttle, ground_speed)
	_update_clutch(dt, throttle, braking, clutch_pedal, engine_rpm, wheel_omega)


func _auto_shift(throttle: float, ground_speed: float) -> void:
	if _cooldown > 0.0:
		return
	# Road speed rather than wheel speed, so wheelspin does not cause upshifts.
	var shaft := maxf(ground_speed, 0.0) / _config.wheel_radius * EngineSim.RPM
	var up_at := lerpf(2300.0, _config.redline_rpm * 0.93, throttle)
	var down_at := lerpf(1100.0, _config.redline_rpm * 0.5, throttle)
	if gear < _config.gear_ratios.size() and shaft * ratio() > up_at:
		select(gear + 1)
	elif gear > 1 and shaft * ratio() < down_at and shaft * ratio(gear - 1) < up_at * 0.85:
		select(gear - 1)


func _update_clutch(dt: float, throttle: float, braking: bool, clutch_pedal: float,
		engine_rpm: float, wheel_omega: float) -> void:
	var target := 0.0
	if gear != NEUTRAL and not is_shifting():
		if manual and not auto_clutch:
			target = 1.0
		elif wheel_omega * ratio() * EngineSim.RPM > _config.idle_rpm * 1.15:
			target = 1.0
		elif throttle > 0.02:
			target = smoothstep(_config.idle_rpm, _config.idle_rpm + 1000.0, engine_rpm)
		elif not manual and not braking:
			target = 0.06  # automatic creep
	target = minf(target, 1.0 - clutch_pedal)
	if target < engagement:
		engagement = target
	else:
		engagement = move_toward(engagement, target, dt / 0.35)
