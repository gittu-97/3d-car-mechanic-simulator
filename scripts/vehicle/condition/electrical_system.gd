class_name ElectricalSystem
extends RefCounted
## Battery charge, alternator output and every consumer.

const STARTER_AMPS := 150.0

var charge := 1.0  ## 0..1 of the battery's present capacity
var powered := true  ## false when neither battery nor alternator can feed the car
var charging := false


func tick(car: Vehicle, dt: float) -> void:
	var state := car.condition
	var running := car.engine.is_running()
	var draw := 0.0
	if running:
		draw += 4.0
	if car.engine.state == EngineSim.State.CRANKING:
		draw += STARTER_AMPS
	if car.headlights:
		draw += 10.0
	if car.indicator != 0:
		draw += 3.0
	if car.horn:
		draw += 4.0
	if car.washing:
		draw += 3.0
	if state.cooling.fan_on:
		draw += 8.0
	var supply := 0.0
	if running:
		supply = car.config.alternator_amps * state.effect(&"alternator", 0.0) \
				* clampf(car.engine.rpm() / 1800.0, 0.0, 1.0)
	charging = supply > draw
	if not state.fitted(&"battery"):
		powered = charging  # disconnected: the battery keeps its charge
		return
	var battery := state.health(&"battery")
	var capacity := car.config.battery_ah * maxf(battery / 100.0, 0.08)
	charge += (supply - draw) * dt * SimBalance.ELECTRICAL / 3600.0 / capacity
	# A damaged battery no longer accepts a full charge.
	charge = clampf(charge, 0.0, clampf(battery / 50.0, 0.05, 1.0))
	powered = charge > 0.02 or charging


## 0..1 speed of the starter motor; near zero it only clicks.
func crank_strength(state: VehicleCondition) -> float:
	var push := clampf((charge - 0.08) / 0.3, 0.0, 1.0) * clampf(state.health(&"battery") / 35.0, 0.0, 1.0)
	return push * state.effect(&"starter", 0.0)


func voltage() -> float:
	return 14.2 if charging else lerpf(9.0, 12.7, charge)
