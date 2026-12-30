class_name VehicleCondition
extends RefCounted
## The complete technical state of one car: parts, fluids, temperature, battery, mileage.
## Runs its systems at a fixed low rate and reports problems as they appear.

signal problem_started(id: StringName, text: String)

const STEP := 0.05
const PATCHED_HEALTH := 45.0  ## what roadside assistance can achieve
## Parts roadside assistance takes care of.
const ESSENTIAL: Array[StringName] = [&"engine", &"transmission", &"clutch", &"starter", &"battery", &"alternator", &"spark_plugs",
		&"air_filter", &"exhaust", &"fuel_pump", &"fuel_tank", &"oil_pan", &"radiator", &"water_pump", &"steering", &"brake_lines",
		&"brake_pads_front", &"brake_pads_rear", &"brake_discs_front", &"brake_discs_rear",
		&"suspension_fl", &"suspension_fr", &"suspension_rl", &"suspension_rr",
		&"tire_fl", &"tire_fr", &"tire_rl", &"tire_rr"]

var parts: Dictionary[StringName, VehicleComponent] = {}
var fluids: Dictionary[StringName, VehicleFluid] = {}
var fuel_system := FuelSystem.new()
var lubrication := LubricationSystem.new()
var cooling := CoolingSystem.new()
var electrical := ElectricalSystem.new()
var wear := WearSystem.new()
var odometer_km := 0.0
var windshield_dirt := 0.0
var running_time := 0.0
var rng := RandomNumberGenerator.new()
var problems: Dictionary[StringName, String] = {}  ## currently active, id -> text
var _accumulated := 0.0
var _config: VehicleConfig


func _init(config: VehicleConfig) -> void:
	_config = config
	rng.randomize()
	for id: StringName in ComponentCatalog.PARTS:
		if config.has_part(id):
			parts[id] = VehicleComponent.new(id)
	for data: Array in [
			[&"fuel", "Fuel", config.fuel_capacity],
			[&"engine_oil", "Engine oil", config.oil_capacity],
			[&"coolant", "Coolant", config.coolant_capacity],
			[&"brake_fluid", "Brake fluid", 0.5],
			[&"transmission_fluid", "Transmission fluid", config.transmission_fluid_capacity],
			[&"washer_fluid", "Washer fluid", 2.0]]:
		fluids[data[0]] = VehicleFluid.new(data[0], data[1], data[2])
	odometer_km = config.starting_odometer
	for id: StringName in config.starting_health:
		part(id).set_health(config.starting_health[id])
	for id: StringName in config.starting_fluids:
		var start: Vector2 = config.starting_fluids[id]
		fluid(id).level = fluid(id).capacity * start.x
		fluid(id).condition = start.y
	problems = _find_problems(null)


# --- Lookup -----------------------------------------------------------------

## The part, or a detached perfect one when this model does not have it.
func part(id: StringName) -> VehicleComponent:
	return parts[id] if parts.has(id) else VehicleComponent.new(id)


func fluid(id: StringName) -> VehicleFluid:
	return fluids[id]


func health(id: StringName) -> float:
	return parts[id].health if parts.has(id) else 100.0


func fitted(id: StringName) -> bool:
	return not parts.has(id) or parts[id].is_fitted()


## Performance multiplier: 1 while health is above `full_at`, falling to `worst` at zero.
func effect(id: StringName, worst: float, full_at := 80.0) -> float:
	return lerpf(worst, 1.0, clampf(health(id) / full_at, 0.0, 1.0))


func overall_health() -> float:
	if parts.is_empty():
		return 100.0
	var total := 0.0
	for item: VehicleComponent in parts.values():
		total += item.health
	return total / parts.size()


# --- Simulation -------------------------------------------------------------

func tick(car: Vehicle, dt: float) -> void:
	_accumulated += dt
	if _accumulated < STEP - 0.0001:
		return
	var step := _accumulated
	_accumulated = 0.0
	running_time += step
	var km := absf(car.forward_speed()) * step / 1000.0
	odometer_km += km
	var energy := car.engine.fuel_energy
	fuel_system.tick(car, step)
	lubrication.tick(car, km, step)
	electrical.tick(car, step)
	cooling.tick(car, energy, step)
	wear.tick(car, km, step)
	PerformanceModel.apply(car)
	var current := _find_problems(car)
	for id: StringName in current:
		if not problems.has(id):
			problem_started.emit(id, current[id])
	problems = current


func _find_problems(car: Vehicle) -> Dictionary[StringName, String]:
	var found: Dictionary[StringName, String] = {}
	for item: VehicleComponent in parts.values():
		if not item.is_fitted():
			found[StringName(item.id + "_loose")] = "%s: %s" % [item.display_name, item.status().to_lower()]
		elif item.fault == VehicleComponent.PUNCTURED:
			found[item.id] = "%s: punctured" % item.display_name
		elif item.health <= 0.0:
			found[StringName(item.id + "_failed")] = "%s: %s" % [item.display_name,
					"destroyed" if item.category == ComponentCatalog.Category.BODY else "failed"]
		elif item.health < 20.0:
			found[item.id] = "%s: critical condition" % item.display_name
	if fluid(&"fuel").level <= 0.0:
		found[&"fuel_empty"] = "Out of fuel"
	elif fluid(&"fuel").fraction() < 0.12:
		found[&"fuel"] = "Fuel is low"
	for data: Array in [[&"engine_oil", 0.4], [&"coolant", 0.5], [&"brake_fluid", 0.4], [&"transmission_fluid", 0.4]]:
		if fluid(data[0]).fraction() < data[1]:
			found[data[0]] = "%s is low" % fluid(data[0]).display_name
	if fluid(&"engine_oil").condition < 0.15:
		found[&"oil_dirty"] = "Engine oil is worn out"
	if cooling.temperature > CoolingSystem.WARN_AT:
		found[&"overheating"] = "Engine is overheating, stop and let it cool"
	if electrical.charge < 0.2:
		found[&"battery_low"] = "Battery is almost flat"
	if car and car.engine.is_running() and health(&"alternator") < 10.0:
		found[&"not_charging"] = "Battery is not charging"
	return found


## Dashboard tell-tales.
func lamp(which: StringName) -> bool:
	match which:
		&"check":
			return health(&"engine") < 40.0 or health(&"spark_plugs") < 25.0 or health(&"fuel_pump") < 25.0 \
					or health(&"transmission") < 25.0
		&"oil":
			return problems.has(&"engine_oil")
		&"battery":
			return problems.has(&"battery_low") or problems.has(&"not_charging")
		&"temperature":
			return problems.has(&"overheating") or problems.has(&"coolant")
		&"fuel":
			return problems.has(&"fuel") or problems.has(&"fuel_empty")
		&"brakes":
			return problems.has(&"brake_fluid") or health(&"brake_pads_front") < 20.0 or health(&"brake_pads_rear") < 20.0
	return false


# --- Recovery and persistence -----------------------------------------------

## Brings every part and fluid to showroom state.
func restore_new() -> void:
	for item: VehicleComponent in parts.values():
		item.service_step = 0
		item.set_health(100.0)
		item.fault = &""
	for item: VehicleFluid in fluids.values():
		item.level = item.capacity
		item.condition = 1.0
	electrical.charge = 1.0
	cooling.temperature = SimBalance.AMBIENT
	windshield_dirt = 0.0


## Roadside assistance: just enough to drive again, never better than it was.
func emergency_service() -> void:
	for id in ESSENTIAL:
		if not part(id).is_installed():
			part(id).set_health(PATCHED_HEALTH)  # they bring a used spare
		part(id).service_step = 0
		part(id).patch_up(PATCHED_HEALTH)
		part(id).fault = &""
	for id: StringName in [&"engine_oil", &"coolant", &"brake_fluid", &"transmission_fluid"]:
		fluid(id).fill(maxf(0.0, fluid(id).capacity * 0.6 - fluid(id).level), 0.6)
	fluid(&"fuel").fill(maxf(0.0, 8.0 - fluid(&"fuel").level), 0.9)
	electrical.charge = maxf(electrical.charge, 0.6)
	cooling.temperature = minf(cooling.temperature, 60.0)


## Health points emergency_service() would add to this part.
func patch_gain(id: StringName) -> float:
	return maxf(0.0, PATCHED_HEALTH - part(id).raw_health)


func to_dict() -> Dictionary:
	var part_data := {}
	for item: VehicleComponent in parts.values():
		part_data[String(item.id)] = {"wear": item.wear, "damage": item.damage, "fault": String(item.fault), "step": item.service_step}
	var fluid_data := {}
	for item: VehicleFluid in fluids.values():
		fluid_data[String(item.id)] = {"level": item.level, "condition": item.condition}
	return {
		"parts": part_data, "fluids": fluid_data, "odometer_km": odometer_km,
		"charge": electrical.charge, "temperature": cooling.temperature, "dirt": windshield_dirt,
	}


## Unknown ids are ignored and missing ones keep their defaults, so old saves stay loadable.
func from_dict(data: Dictionary) -> void:
	var part_data: Dictionary = data.get("parts", {})
	for id: String in part_data:
		if parts.has(StringName(id)):
			var item := parts[StringName(id)]
			item.wear = clampf(part_data[id].get("wear", 0.0), 0.0, 100.0)
			item.damage = clampf(part_data[id].get("damage", 0.0), 0.0, 100.0 - item.wear)
			item.fault = VehicleComponent.known_fault(part_data[id].get("fault", ""))
			item.service_step = posmod(int(part_data[id].get("step", 0)), ServiceCatalog.step_count(item.id))
	var fluid_data: Dictionary = data.get("fluids", {})
	for id: String in fluid_data:
		if fluids.has(StringName(id)):
			var item := fluids[StringName(id)]
			item.level = clampf(fluid_data[id].get("level", item.level), 0.0, item.capacity)
			item.condition = clampf(fluid_data[id].get("condition", 1.0), 0.0, 1.0)
	odometer_km = maxf(0.0, data.get("odometer_km", odometer_km))
	electrical.charge = clampf(data.get("charge", 1.0), 0.0, 1.0)
	cooling.temperature = clampf(data.get("temperature", SimBalance.AMBIENT), SimBalance.AMBIENT, 165.0)
	windshield_dirt = clampf(data.get("dirt", 0.0), 0.0, 1.0)
	problems = _find_problems(null)
