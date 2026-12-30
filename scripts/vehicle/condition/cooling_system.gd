class_name CoolingSystem
extends RefCounted
## Engine temperature as one heat store: combustion heats it, coolant and airflow cool it.

const HEAT_CAPACITY := 45000.0  ## J/K, engine block plus coolant
const HEAT_SHARE := 0.3  ## part of the fuel energy that ends up in the coolant
const WARN_AT := 112.0
const DAMAGE_AT := 116.0
const BOIL_AT := 120.0

var temperature := SimBalance.AMBIENT
var fan_on := false


## `fuel_energy` is the unscaled chemical energy burnt during this step, in joules.
func tick(car: Vehicle, fuel_energy: float, dt: float) -> void:
	var state := car.condition
	var coolant := state.fluid(&"coolant")
	var running := car.engine.is_running()
	var leak := clampf((50.0 - state.health(&"radiator")) / 50.0, 0.0, 1.0)
	coolant.drain(leak * 0.025 * dt)
	if temperature > BOIL_AT:
		coolant.drain((temperature - BOIL_AT) * 0.001 * dt)

	fan_on = running and state.electrical.powered and temperature > (92.0 if fan_on else 97.0)
	var heat := fuel_energy * HEAT_SHARE
	heat *= 1.0 + 1.5 * (1.0 - state.lubrication.quality)  # friction heat
	heat *= 1.0 + 0.8 * clampf((50.0 - state.health(&"engine")) / 50.0, 0.0, 1.0)

	# Cooling down is faster than real so waiting at the roadside stays short.
	var loss := 15.0 if running else 250.0
	if running:
		var thermostat := smoothstep(80.0, 92.0, temperature)
		var airflow := 60.0 + 30.0 * car.linear_velocity.length() + (350.0 if fan_on else 0.0)
		loss += thermostat * airflow * car.config.cooling_capacity * _efficiency(state)
	temperature += (heat - loss * (temperature - SimBalance.AMBIENT) * dt) / HEAT_CAPACITY
	temperature = clampf(temperature, SimBalance.AMBIENT, 165.0)

	if temperature > DAMAGE_AT:
		# Stopping the engine is what saves it, so a hot but idle block only suffers a little.
		var rate := (temperature - DAMAGE_AT) * (0.05 if running else 0.004)
		state.part(&"engine").add_damage(rate * dt)


func _efficiency(state: VehicleCondition) -> float:
	var coolant := state.fluid(&"coolant")
	return smoothstep(0.08, 0.7, coolant.fraction()) * lerpf(0.75, 1.0, coolant.condition) \
			* state.effect(&"radiator", 0.12) * state.effect(&"water_pump", 0.08)
