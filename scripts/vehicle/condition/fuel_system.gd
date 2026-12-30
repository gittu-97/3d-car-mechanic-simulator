class_name FuelSystem
extends RefCounted
## Turns the engine's work into fuel use, and leaks from a damaged tank.

const JOULES_PER_LITRE := 32.0e6

var litres_used := 0.0  ## since the car was created, burnt only


func tick(car: Vehicle, dt: float) -> void:
	var state := car.condition
	var tank := state.fluid(&"fuel")
	# Bad combustion burns more fuel for the same work.
	var waste := 1.0 + 0.25 * (1.0 - state.effect(&"air_filter", 0.0)) \
			+ 0.3 * (1.0 - state.effect(&"spark_plugs", 0.0)) \
			+ 0.2 * (1.0 - state.effect(&"engine", 0.0))
	var burnt := car.engine.take_fuel_energy() / JOULES_PER_LITRE * waste * SimBalance.FUEL
	litres_used += tank.drain(burnt)
	var hole := clampf((40.0 - state.health(&"fuel_tank")) / 40.0, 0.0, 1.0)
	tank.drain(hole * 0.03 * dt)
