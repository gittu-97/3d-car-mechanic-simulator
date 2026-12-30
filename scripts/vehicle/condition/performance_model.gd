class_name PerformanceModel
extends RefCounted
## Translates part and fluid condition into how the car actually drives.

const ENGINE_POWER := [Vector2(0, 0), Vector2(15, 0.4), Vector2(40, 0.75), Vector2(70, 0.93), Vector2(100, 1)]


static func apply(car: Vehicle) -> void:
	var state := car.condition
	_engine(car, state)
	_driveline(car, state)
	_chassis(car, state)


static func _engine(car: Vehicle, state: VehicleCondition) -> void:
	var engine := car.engine
	var health := state.health(&"engine")
	var fuel := state.fluid(&"fuel")
	var heat_loss := 1.0 - 0.4 * smoothstep(CoolingSystem.WARN_AT, 135.0, state.cooling.temperature)
	engine.power = _curve(ENGINE_POWER, health) * heat_loss * lerpf(0.8, 1.0, fuel.condition) \
			* state.effect(&"air_filter", 0.78) * state.effect(&"spark_plugs", 0.75) \
			* state.effect(&"fuel_pump", 0.45) * state.effect(&"exhaust", 0.88)
	engine.friction_scale = 1.0 + 0.9 * (1.0 - state.lubrication.quality) + 0.5 * (1.0 - health / 100.0)
	engine.misfire_rate = 5.0 * clampf((35.0 - state.health(&"spark_plugs")) / 35.0, 0.0, 1.0) \
			+ 6.0 * clampf((25.0 - health) / 25.0, 0.0, 1.0)
	if fuel.level < 0.25:
		engine.misfire_rate += 4.0  # the pump sucks air
	engine.can_run = health > 0.0 and fuel.level > 0.0 and state.health(&"fuel_pump") > 2.0 \
			and state.health(&"spark_plugs") > 2.0 and state.electrical.powered
	engine.crank_strength = state.electrical.crank_strength(state)


static func _driveline(car: Vehicle, state: VehicleCondition) -> void:
	var gear_oil := state.fluid(&"transmission_fluid")
	var oiled := smoothstep(0.05, 0.5, gear_oil.fraction())
	car.drive_efficiency = car.config.efficiency * state.effect(&"transmission", 0.6) * lerpf(0.8, 1.0, oiled)
	car.clutch_capacity = car.config.clutch_torque * state.effect(&"clutch", 0.2)
	if not (state.fitted(&"engine") and state.fitted(&"clutch") and state.fitted(&"transmission")):
		car.clutch_capacity = 0.0
	car.gearbox.shift_time = car.config.shift_time * lerpf(4.0, 1.0, state.effect(&"transmission", 0.0))
	# A ruined manual box jumps out of gear under power.
	var bad := clampf((20.0 - state.health(&"transmission")) / 20.0, 0.0, 1.0)
	if car.gearbox.manual and car.gearbox.gear != Gearbox.NEUTRAL and car.throttle > 0.5 \
			and state.rng.randf() < bad * 0.4 * VehicleCondition.STEP:
		car.gearbox.select(Gearbox.NEUTRAL)


static func _chassis(car: Vehicle, state: VehicleCondition) -> void:
	var brake_fluid := state.fluid(&"brake_fluid")
	var hydraulics := smoothstep(0.05, 0.5, brake_fluid.fraction()) * lerpf(0.75, 1.0, brake_fluid.condition)
	var front := state.effect(&"brake_pads_front", 0.2, 60.0) * state.effect(&"brake_discs_front", 0.6)
	var rear := state.effect(&"brake_pads_rear", 0.2, 60.0) * state.effect(&"brake_discs_rear", 0.6)
	if not state.fitted(&"brake_pads_front") or not state.fitted(&"brake_discs_front"):
		front = 0.0
	if not state.fitted(&"brake_pads_rear") or not state.fitted(&"brake_discs_rear"):
		rear = 0.0
	if not state.fitted(&"brake_lines"):
		hydraulics = 0.0
	car.steer_authority = 1.0 if state.fitted(&"steering") else 0.0
	car.brake_factor_front = front * hydraulics
	car.brake_factor_rear = rear * hydraulics
	car.handbrake_factor = rear  # cable operated
	var pull := 0.0  # a flat front tire drags the steering to its side
	for i in 4:
		var corner := ComponentCatalog.CORNERS[i]
		var tire := state.part(StringName("tire_" + corner))
		var strut := StringName("suspension_" + corner)
		var flat := tire.fault == VehicleComponent.PUNCTURED
		var wheel := car.wheels[i]
		# Worn tread cannot push water aside
		var tread := 1.0 - 0.3 * SurfaceMap.wetness * (1.0 - state.effect(tire.id, 0.0))
		wheel.grip_factor = state.effect(tire.id, 0.6) * tread * (0.5 if flat else 1.0)
		wheel.radius = car.config.wheel_radius * (0.84 if flat else 1.0)
		wheel.rolling_factor = 18.0 if flat else 1.0
		if flat and wheel.front:
			pull -= wheel.side * 0.02
		wheel.damping_factor = state.effect(strut, 0.15)
		wheel.spring_factor = state.effect(strut, 0.7)
	# Worn joints let the car wander.
	var slack := 1.0 - state.effect(&"steering", 0.0)
	var time := state.running_time
	car.steer_wander = pull + slack * 0.035 * (sin(time * 0.9) + 0.6 * sin(time * 2.3))
	var body := 0.0
	for id: StringName in [&"front_bumper", &"rear_bumper", &"hood", &"trunk", &"door_left", &"door_right", &"windshield"]:
		body += 1.0 - state.health(id) / 100.0
	car.drag_factor = 1.0 + body * 0.06


static func _curve(points: Array, x: float) -> float:
	for i in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		if x <= b.x:
			return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
	return points[-1].y
