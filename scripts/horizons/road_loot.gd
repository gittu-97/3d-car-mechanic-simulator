class_name RoadLoot
extends RefCounted
## What lies around beside the desert road. The same seed always gives the same find.

const S := InventoryItem.Kind.SUPPLY
const F := InventoryItem.Kind.FLUID
const T := InventoryItem.Kind.TOOL
const C := InventoryItem.Kind.CONSUMABLE
const P := InventoryItem.Kind.PART
const CASH := -1
const ANY_PART := &"*"

## table: [weight, kind, id]
const TABLES := {
	&"food": [[4, S, &"beans"], [3, S, &"tomatoes"], [3, S, &"sardines"], [2, S, &"milk"], [4, S, &"water_bottle"], [2, S, &"soda"], [1, S, &"energy_drink"]],
	&"drink": [[4, S, &"water_bottle"], [3, S, &"soda"], [2, S, &"energy_drink"]],
	&"room": [[3, CASH, &""], [2, S, &"water_bottle"], [2, S, &"beans"], [2, S, &"soda"], [1, S, &"medkit"], [1, S, &"flashlight"], [1, S, &"ammo"], [1, S, &"pistol"], [1, S, &"baseball_bat"]],
	&"shop": [[5, P, ANY_PART], [2, F, &"oil_10w40"], [2, F, &"coolant"], [1, F, &"brake_fluid"], [1, F, &"transmission_fluid"], [2, C, &"tire_plug"], [1, C, &"sealant"],
			[1, C, &"wiring"], [1, C, &"filler"], [2, F, &"fuel"], [1, S, &"crowbar"], [1, T, &"repair_kit"], [1, T, &"multimeter"]],
	&"parts": [[1, P, ANY_PART]],
	&"tools": [[2, T, &"wrench"], [2, T, &"screwdriver"], [2, T, &"socket_set"], [2, T, &"tire_iron"], [2, T, &"jack"], [1, T, &"repair_kit"], [1, T, &"multimeter"], [1, T, &"funnel"], [2, S, &"crowbar"]],
	&"junk": [[4, CASH, &""], [2, S, &"soda"], [2, S, &"beans"], [2, P, ANY_PART], [1, C, &"tire_plug"], [1, F, &"water"], [5, S, &""]],
	&"canister": [[3, F, &"fuel"], [2, F, &"water"], [1, F, &"coolant"], [1, F, &"oil_10w40"]],
	&"weapon": [[2, S, &"baseball_bat"], [2, S, &"crowbar"], [2, S, &"pistol"], [3, S, &"ammo"]],
	&"medicine": [[1, S, &"medkit"]],
	&"treasure": [[2, S, &"pistol"], [2, S, &"medkit"], [2, S, &"ammo"], [3, P, ANY_PART]],
}


## One find: an item, an amount of cash in cents, or null.
static func draw(table: StringName, rng: RandomNumberGenerator) -> Variant:
	var entries: Array = TABLES[table]
	var total := 0
	for entry: Array in entries:
		total += entry[0]
	var roll := rng.randi() % total
	for entry: Array in entries:
		roll -= entry[0]
		if roll < 0:
			return _make(entry[1], entry[2], rng)
	return null


static func _make(kind: int, id: StringName, rng: RandomNumberGenerator) -> Variant:
	if kind == CASH:
		return rng.randi_range(2, 24) * 100
	if id == &"":
		return null
	if kind == P:
		var ids := ComponentCatalog.PARTS.keys()
		var part: StringName = ids[rng.randi() % ids.size()]
		var used := InventoryItem.create(kind, part)
		used.wear = roundf(rng.randf_range(12.0, 65.0))
		return used
	var item := InventoryItem.create(kind as InventoryItem.Kind, id)
	if kind == F:
		item.litres = snappedf(item.litres * rng.randf_range(0.25, 1.0), 0.1)
	elif id == ItemCatalog.AMMO:
		item.litres = rng.randi_range(4, 12)
	return item


## An own, worn and incomplete car for the wrecks.
static func wreck(rng: RandomNumberGenerator) -> VehicleConfig:
	var offer := UsedCar.create(rng)
	offer.km = roundf(rng.randf_range(120000, 420000))
	for id in offer.health:
		offer.health[id] = roundf(rng.randf_range(18, 80))
	var config := offer.configure()
	config.starting_fluids = {}
	for id: StringName in [&"fuel", &"engine_oil", &"coolant", &"brake_fluid", &"transmission_fluid", &"washer_fluid"]:
		config.starting_fluids[id] = Vector2(rng.randf_range(0.0, 0.5) if id != &"fuel" else rng.randf_range(0.0, 0.12), rng.randf_range(0.3, 0.9))
	return config


## Parts that somebody else has already taken out.
static func strip(car: Vehicle, rng: RandomNumberGenerator) -> void:
	const LOOSE: Array[StringName] = [&"battery", &"alternator", &"starter", &"radiator", &"tire_fl", &"tire_fr", &"tire_rl", &"tire_rr", &"air_filter", &"spark_plugs", &"fuel_pump", &"water_pump"]
	var there := LOOSE.filter(func(id: StringName) -> bool: return ComponentCatalog.PARTS.has(id) and car.config.has_part(id))
	for i in mini(rng.randi_range(1, 4), there.size()):
		var id: StringName = there[rng.randi() % there.size()]
		car.condition.part(id).service_step = ServiceCatalog.removal(id).size()
	car.condition.electrical.charge = rng.randf_range(0.05, 0.6)


static func tell(find: Variant) -> String:
	if find == null:
		return "Nothing useful"
	return "Found: %s" % (Wallet.money(find) if find is int else (find as InventoryItem).label())
