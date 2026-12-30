class_name WearSystem
extends RefCounted
## Wear from driving: distance, braking, clutch slip, sliding tires; and punctures.

const PAD_WEAR := 0.05  ## % per MJ
const CLUTCH_WEAR := 0.8e-6  ## % per J of slip
const SLIDE_WEAR := 0.01  ## % per metre a tire slides on a hard road
const DRY_GEAR_WEAR := 0.4  ## % per km without any gear oil


func tick(car: Vehicle, km: float, dt: float) -> void:
	var state := car.condition
	var life := km * SimBalance.WEAR / car.config.durability
	for part: VehicleComponent in state.parts.values():
		if part.wear_per_km > 0.0:
			part.add_wear(part.wear_per_km * life)

	_brakes(state, &"front", car.brake_energy_front)
	_brakes(state, &"rear", car.brake_energy_rear)
	car.brake_energy_front = 0.0
	car.brake_energy_rear = 0.0
	state.part(&"clutch").add_wear(car.clutch_heat * CLUTCH_WEAR)
	car.clutch_heat = 0.0

	_tires(car, km, dt)
	_minor_fluids(state, km, dt)
	var loose := SurfaceMap.is_loose(car.wheels[0].surface)
	state.windshield_dirt = minf(1.0, state.windshield_dirt + km * (0.12 if loose else 0.02))
	if car.washing and state.electrical.powered and state.fluid(&"washer_fluid").drain(0.05 * dt) > 0.0:
		state.windshield_dirt = maxf(0.0, state.windshield_dirt - 0.5 * dt)


func _brakes(state: VehicleCondition, axle: String, joules: float) -> void:
	var pads := state.part(StringName("brake_pads_" + axle))
	pads.add_wear(joules * 1.0e-6 * PAD_WEAR)
	var scoring := 0.25 if pads.health > 5.0 else 4.0  # bare metal eats the disc
	state.part(StringName("brake_discs_" + axle)).add_wear(joules * 1.0e-6 * PAD_WEAR * scoring)


func _tires(car: Vehicle, km: float, dt: float) -> void:
	for i in 4:
		var tire := car.condition.part(StringName("tire_" + ComponentCatalog.CORNERS[i]))
		var wheel := car.wheels[i]
		if not tire.is_fitted():
			continue
		var hard := not SurfaceMap.is_loose(wheel.surface)
		tire.add_wear(minf(wheel.slip_speed, 15.0) * (SLIDE_WEAR if hard else SLIDE_WEAR * 0.13) * dt)
		if tire.fault == VehicleComponent.PUNCTURED:
			tire.add_damage(km * 8.0)  # driving on the rim ruins it
			continue
		# Bald tires puncture ever more easily: about once per 5 km when nearly finished.
		var risk := clampf((25.0 - tire.health) / 25.0, 0.0, 1.0)
		if tire.health <= 0.0 or car.condition.rng.randf() < risk * risk * 0.2 * km:
			tire.fault = VehicleComponent.PUNCTURED


func _minor_fluids(state: VehicleCondition, km: float, dt: float) -> void:
	var brake := state.fluid(&"brake_fluid")
	brake.drain(clampf((50.0 - state.health(&"brake_lines")) / 50.0, 0.0, 1.0) * 0.003 * dt)
	brake.degrade(km * 0.00003 * SimBalance.WEAR)
	var gear_oil := state.fluid(&"transmission_fluid")
	gear_oil.drain(clampf((40.0 - state.health(&"transmission")) / 40.0, 0.0, 1.0) * 0.004 * dt)
	gear_oil.degrade(km * 0.00002 * SimBalance.WEAR)
	var dry := 1.0 - smoothstep(0.1, 0.6, gear_oil.fraction()) * lerpf(0.5, 1.0, gear_oil.condition)
	state.part(&"transmission").add_wear(dry * km * DRY_GEAR_WEAR)
	state.fluid(&"coolant").degrade(km * 0.00002 * SimBalance.WEAR)
