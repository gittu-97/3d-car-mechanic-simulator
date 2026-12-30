class_name UsedCar
extends RefCounted
## A second-hand car on offer: worn everywhere, with a few parts that need work soon.

var model: StringName
var paint := Color.GRAY
var km := 0.0
var health: Dictionary[StringName, float] = {}
var price := 0  ## cents


static func create(rng: RandomNumberGenerator) -> UsedCar:
	var offer := UsedCar.new()
	var models := CarCatalog.IDS
	offer.model = models[rng.randi() % models.size()]
	offer.paint = CarCatalog.PAINTS[rng.randi() % CarCatalog.PAINTS.size()]
	offer.km = roundf(rng.randf_range(35000, 260000))
	var ids := ComponentCatalog.PARTS.keys().filter(CarCatalog.config(offer.model).has_part)
	for id: StringName in ids:
		offer.health[id] = roundf(rng.randf_range(52, 88))
	for i in rng.randi_range(2, 5) if not ids.is_empty() else 0:
		offer.health[ids[rng.randi() % ids.size()]] = roundf(rng.randf_range(15, 38))
	var worth := CarMarket.estimate(CarCatalog.config(offer.model), offer.km, func(id: StringName) -> float: return offer.health[id])
	offer.price = roundi(worth * CarMarket.USED_MARKUP / 1000.0) * 1000
	return offer


func title() -> String:
	return CarCatalog.config(model).display_name


func overall() -> float:
	if health.is_empty():
		return 100.0
	var total := 0.0
	for id in health:
		total += health[id]
	return total / health.size()


## Names of the parts that need work, as the seller has to tell.
func known_faults() -> PackedStringArray:
	var result := PackedStringArray()
	for id in health:
		if health[id] < 45.0:
			result.append(ComponentCatalog.PARTS[id][0])
	return result


func configure() -> VehicleConfig:
	var config := CarCatalog.new_config(model, paint)
	config.starting_odometer = km
	config.starting_health = health.duplicate()
	config.starting_fluids = {&"fuel": Vector2(0.25, 0.95), &"engine_oil": Vector2(0.75, 0.5), &"coolant": Vector2(0.85, 0.6),
			&"brake_fluid": Vector2(0.85, 0.6), &"transmission_fluid": Vector2(0.85, 0.6), &"washer_fluid": Vector2(0.4, 1.0)} \
			as Dictionary[StringName, Vector2]
	return config


func to_dict() -> Dictionary:
	return {"model": String(model), "paint": paint.to_html(), "km": km, "health": RepairJob.plain(health), "price": price}


## Returns null for models this version does not know.
static func from_dict(data: Dictionary) -> UsedCar:
	var offer := UsedCar.new()
	offer.model = StringName(data.get("model", ""))
	if not CarCatalog.IDS.has(offer.model) or int(data.get("price", 0)) <= 0:
		return null
	offer.paint = Color.from_string(data.get("paint", ""), Color.GRAY)
	offer.km = maxf(0.0, data.get("km", 100000.0))
	offer.price = int(data.price)
	for id: StringName in ComponentCatalog.PARTS.keys().filter(CarCatalog.config(offer.model).has_part):
		offer.health[id] = clampf(data.get("health", {}).get(String(id), 70.0), 0.0, 100.0)
	return offer
