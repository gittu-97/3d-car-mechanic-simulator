class_name RepairJob
extends RefCounted
## One customer's order: what is wrong with the car, what it pays and whether it is done.

const ACCEPTABLE := 60.0  ## health a repaired part needs
const EXCELLENT := 90.0
const BONUS := 0.2  ## of the labour, when every repaired part is excellent or its puncture closed
const FLUID_FILL := 0.8
const FLUID_CONDITION := 0.6
const TOLERANCE := 3.0  ## % a part may lose on the way without a complaint
const DAMAGE_SHARE := 1.2  ## of the new price, for harm done to the customer's car

var kind: StringName
var model := &"marlin_1300"
var customer := ""
var paint := Color.WHITE
var faults: Dictionary[StringName, float] = {}  ## part -> health when it came in
var punctured := &""
var fluids: Dictionary[StringName, Vector2] = {}  ## fluid -> (fill, condition) when it came in
var deposit := 0  ## cents, paid at the start and meant for parts
var labour := 0  ## cents, paid at the end
var start_health: Dictionary[StringName, float] = {}  ## all parts when the car arrived
var start_fill: Dictionary[StringName, float] = {}


static func create(p_kind: StringName, rng: RandomNumberGenerator, pay := 1.0) -> RepairJob:
	var job := RepairJob.new()
	var data: Dictionary = JobCatalog.JOBS[p_kind]
	job.kind = p_kind
	var models := CarCatalog.IDS.filter(_can_have.bind(data.faults))
	job.model = models[rng.randi() % models.size()] if not models.is_empty() else CarCatalog.IDS[0]
	job.customer = JobCatalog.CUSTOMERS[rng.randi() % JobCatalog.CUSTOMERS.size()]
	job.paint = JobCatalog.PAINTS[rng.randi() % JobCatalog.PAINTS.size()]
	var corner := ComponentCatalog.CORNERS[rng.randi() % 4]
	for pattern: StringName in data.faults:
		var id := StringName(String(pattern).replace("?", corner))
		var span: Vector2 = data.faults[pattern]
		job.faults[id] = roundf(rng.randf_range(span.x, span.y))
		if data.get("punctured", false):
			job.punctured = id
	for id: StringName in data.get("fluids", {}):
		job.fluids[id] = data.fluids[id]
	job.deposit = job._parts_estimate()
	job.labour = roundi(data.labour * rng.randf_range(0.9, 1.2) * pay) * 100
	return job


static func _can_have(p_model: StringName, patterns: Dictionary) -> bool:
	return patterns.keys().all(func(pattern: StringName) -> bool:
		return ComponentCatalog.CORNERS.all(func(corner: StringName) -> bool:
			return CarCatalog.config(p_model).has_part(StringName(String(pattern).replace("?", corner)))))


## New parts plus the fluids that are needed or get lost on the way.
func _parts_estimate() -> int:
	var total := 0
	var needed := fluids.keys()
	for id: StringName in faults:
		total += PriceList.part(id)
		needed.append_array(ServiceCatalog.DRAINS.get(id, []))
		if ServiceCatalog.BEHIND.has(id):
			needed.append_array(ServiceCatalog.DRAINS.get(ServiceCatalog.BEHIND[id], []))
	var counted := []
	for id: StringName in needed:
		if id not in counted:
			counted.append(id)
			var item := _config().oil_grade if id == &"engine_oil" else id
			total += PriceList.FLUIDS[item] * 100 * ceili(_capacity(id) / ItemCatalog.FLUIDS[item][1])
	return total


func _config() -> VehicleConfig:
	return CarCatalog.config(model)


## Litres to buy when this fluid was lost. A few litres of fuel are enough.
func _capacity(id: StringName) -> float:
	match id:
		&"engine_oil":
			return _config().oil_capacity
		&"coolant":
			return _config().coolant_capacity
		&"transmission_fluid":
			return _config().transmission_fluid_capacity
	return 0.5


func xp(excellent: bool) -> int:
	return roundi(labour / 100.0 * (1.25 if excellent else 1.0))


func title() -> String:
	return JobCatalog.JOBS[kind].title


func says() -> String:
	return JobCatalog.JOBS[kind].says


func total() -> int:
	return deposit + labour


## A used car with exactly these faults: everything else is good enough to leave alone.
func configure(rng: RandomNumberGenerator) -> VehicleConfig:
	var config := CarCatalog.new_config(model, paint)
	config.display_name = "%s's %s" % [customer, config.display_name]
	config.starting_odometer = rng.randf_range(60000, 210000)
	var health: Dictionary[StringName, float] = {}
	for id: StringName in ComponentCatalog.PARTS:
		health[id] = faults[id] if faults.has(id) else roundf(rng.randf_range(62, 92))
	config.starting_health = health
	var fill: Dictionary[StringName, Vector2] = {}
	for id: StringName in [&"fuel", &"engine_oil", &"coolant", &"brake_fluid", &"transmission_fluid", &"washer_fluid"]:
		fill[id] = fluids[id] if fluids.has(id) else Vector2(rng.randf_range(0.82, 0.95), rng.randf_range(0.62, 0.9))
	fill[&"fuel"] = Vector2(rng.randf_range(0.25, 0.5), 0.95)
	config.starting_fluids = fill
	return config


func remember_start(state: VehicleCondition) -> void:
	for item: VehicleComponent in state.parts.values():
		start_health[item.id] = item.raw_health
	for item: VehicleFluid in state.fluids.values():
		start_fill[item.id] = item.fraction()


## What the customer would still complain about; empty when the job is done.
func open_points(state: VehicleCondition) -> PackedStringArray:
	var found := PackedStringArray()
	for item: VehicleComponent in state.parts.values():
		if not item.is_fitted():
			found.append("%s: %s" % [item.display_name, item.status().to_lower()])
		elif item.fault != &"":
			found.append("%s: %s" % [item.display_name, item.fault])
		elif faults.has(item.id) and item.id != punctured and item.health < ACCEPTABLE:
			found.append("%s: still in bad shape" % item.display_name)
	for item: VehicleFluid in state.fluids.values():
		if fluids.has(item.id):
			if item.fraction() < FLUID_FILL:
				found.append("%s: too low" % item.display_name)
			elif item.condition < FLUID_CONDITION:
				found.append("%s: old and dirty" % item.display_name)
		elif item.id == &"fuel":
			if item.level < 2.0:
				found.append("Fuel: the tank is empty")
		elif item.id != &"washer_fluid" and item.fraction() < minf(start_fill.get(item.id, 1.0), 0.8) - 0.1:
			found.append("%s: too low" % item.display_name)
	return found


func is_excellent(state: VehicleCondition) -> bool:
	return faults.keys().all(func(id: StringName) -> bool:
		return state.health(id) >= EXCELLENT or (id == punctured and _is_patched(state.part(id))))


## A puncture is the hole, not the tread: the customer's own tire, tight again, is good work.
func _is_patched(tire: VehicleComponent) -> bool:
	return tire.is_fitted() and tire.fault == &"" and tire.health >= faults[punctured] - TOLERANCE


func bonus(state: VehicleCondition) -> int:
	return roundi(labour * BONUS) if is_excellent(state) else 0


## The advance was for new parts. For anything less the customer wants part of it back.
func refund(state: VehicleCondition) -> int:
	var back := 0.0
	for id: StringName in faults:
		if state.health(id) < EXCELLENT:
			back += PriceList.part(id) * (100.0 - state.health(id)) / 100.0
	return roundi(back)


## Bill for parts that are worse than they were, whoever's fault it is.
func damages(state: VehicleCondition) -> int:
	var bill := 0.0
	for item: VehicleComponent in state.parts.values():
		var lost: float = start_health.get(item.id, 0.0) - item.raw_health
		if lost > TOLERANCE:
			bill += PriceList.part(item.id) * DAMAGE_SHARE * lost / 100.0
	return roundi(bill)


func to_dict() -> Dictionary:
	var fluid_data := {}
	for id: StringName in fluids:
		fluid_data[String(id)] = [fluids[id].x, fluids[id].y]
	return {"kind": String(kind), "model": String(model), "customer": customer, "paint": paint.to_html(), "faults": plain(faults),
			"punctured": String(punctured), "fluids": fluid_data, "deposit": deposit, "labour": labour,
			"start_health": plain(start_health), "start_fill": plain(start_fill)}


static func plain(source: Dictionary) -> Dictionary:
	var result := {}
	for id: StringName in source:
		result[String(id)] = source[id]
	return result


## Returns null for jobs this version does not know or that lost their content.
static func from_dict(data: Dictionary) -> RepairJob:
	var job := RepairJob.new()
	job.kind = StringName(data.get("kind", ""))
	if not JobCatalog.JOBS.has(job.kind):
		return null
	job.model = StringName(data.get("model", "marlin_1300"))
	if not CarCatalog.IDS.has(job.model):
		return null
	job.customer = data.get("customer", "Someone")
	job.paint = Color.from_string(data.get("paint", ""), Color.GRAY)
	job.punctured = StringName(data.get("punctured", ""))
	job.deposit = maxi(0, int(data.get("deposit", 0)))
	job.labour = maxi(0, int(data.get("labour", 0)))
	for id: String in data.get("faults", {}):
		if ComponentCatalog.PARTS.has(StringName(id)):
			job.faults[StringName(id)] = data.faults[id]
	var fluid_data: Dictionary = data.get("fluids", {})
	for id: StringName in JobCatalog.JOBS[job.kind].get("fluids", {}):
		if fluid_data.has(String(id)):
			job.fluids[id] = Vector2(fluid_data[String(id)][0], fluid_data[String(id)][1])
	if job.faults.is_empty() and job.fluids.is_empty():
		return null  # nothing left to repair
	if not job.faults.has(job.punctured):
		job.punctured = &""
	for id: String in data.get("start_health", {}):
		job.start_health[StringName(id)] = data.start_health[id]
	for id: String in data.get("start_fill", {}):
		job.start_fill[StringName(id)] = data.start_fill[id]
	return job
