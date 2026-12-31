class_name CarMarket
extends Node3D
## The player's cars, and buying and selling them at the dealership.

signal changed
signal car_arrived(car: Vehicle)
signal car_leaving(car: Vehicle)

const MAX_CARS := 4
const OFFERS := 3
const DEALER_SHARE := 0.7  ## what the dealer pays for a perfect car, of the new price
const SHELL_SHARE := 0.15  ## of the value that is left when every part is ruined
const OLD_SHARE := 0.65  ## of the value that is left at OLD_KM
const OLD_KM := 250000.0
const USED_MARKUP := 1.25
const UPGRADE_SHARE := 0.35

var cars: Array[Vehicle] = []
var offers: Array[UsedCar] = []
var rng := RandomNumberGenerator.new()
var _player: Player
var _career: Career
var _dealership: Dealership


func setup(player: Player, career: Career, dealership: Dealership) -> void:
	_player = player
	_career = career
	_dealership = dealership


func _ready() -> void:
	rng.randomize()
	refill()


func refill() -> void:
	while offers.size() < OFFERS:
		offers.append(UsedCar.create(rng))
	changed.emit()


## The oldest offer is sold to somebody else now and then.
func rotate_offers() -> void:
	offers.pop_front()
	refill()


# --- Value ------------------------------------------------------------------

## What the dealer pays, in cents. `health_of` returns the health of a part by id.
static func estimate(config: VehicleConfig, km: float, health_of: Callable) -> int:
	var worth := 0.0
	var full := 0.0
	for id: StringName in ComponentCatalog.PARTS:
		if not config.has_part(id):
			continue
		var cost := PriceList.part(id)
		full += cost
		worth += cost * float(health_of.call(id)) / 100.0
	var age := lerpf(1.0, OLD_SHARE, clampf(km / OLD_KM, 0.0, 1.0))
	return roundi(config.price * 100.0 * DEALER_SHARE * age * lerpf(SHELL_SHARE, 1.0, worth / full if full > 0.0 else 1.0))


static func value(car: Vehicle) -> int:
	var parts := estimate(car.config, car.condition.odometer_km, func(id: StringName) -> float: return car.condition.part(id).raw_health)
	return parts + roundi(UpgradeCatalog.spent(car.upgrades) * UPGRADE_SHARE)


# --- Trading ----------------------------------------------------------------

func price_new(id: StringName) -> int:
	return CarCatalog.config(id).price * 100


## Why nothing can be bought right now, or an empty string.
func buying_problem(cents: int, level := 1) -> String:
	if _career.level() < level:
		return "Needs level %d" % level
	if cars.size() >= MAX_CARS:
		return "No room for more than %d cars" % MAX_CARS
	if not _player.wallet.can_pay(cents):
		return "Not enough money"
	if not _dealership.free_spot().origin.is_finite():
		return "Clear the lot first"
	return ""


func buy_new(id: StringName, paint: Color) -> Vehicle:
	var cents := price_new(id)
	var config := CarCatalog.config(id)
	if buying_problem(cents, config.required_level) != "":
		return null
	_player.wallet.pay(cents, "Bought: new %s" % config.display_name)
	return _bought(CarCatalog.new_config(id, paint))


func buy_used(offer: UsedCar) -> Vehicle:
	if offer not in offers or buying_problem(offer.price) != "":
		return null
	_player.wallet.pay(offer.price, "Bought: used %s" % offer.title())
	offers.erase(offer)
	return _bought(offer.configure())


func _bought(config: VehicleConfig) -> Vehicle:
	var car := deliver(config, _dealership.free_spot())
	_career.count(&"cars_bought")
	_player.notify("Your %s stands in front of the showroom" % config.display_name)
	refill()
	return car


## Why this car cannot be sold right now, or an empty string.
func selling_problem(car: Vehicle) -> String:
	if car not in cars:
		return "This is not your car"
	if cars.size() < 2:
		return "You need at least one car"
	if car.driver != null or _player.vehicle == car:
		return "Get out of the car first"
	if car.jack_corner >= 0:
		return "Take the car off the jack first"
	if not _dealership.is_on_lot(car.global_position):
		return "Bring the car to the dealership"
	return ""


func sell(car: Vehicle) -> bool:
	if selling_problem(car) != "":
		return false
	_player.wallet.earn(value(car), "Sold: %s" % car.config.display_name)
	remove(car)
	return true


# --- Cars in the world ------------------------------------------------------

## Takes over a car that was found. Returns false when there is no room for another one.
func claim(car: Vehicle) -> bool:
	if cars.size() >= MAX_CARS:
		return false
	cars.append(car)
	_career.collect(&"models_owned", car.config.id)
	changed.emit()
	return true


func deliver(config: VehicleConfig, at: Transform3D) -> Vehicle:
	var car := CarCatalog.spawn(config)
	car.transform = at
	add_child(car)
	cars.append(car)
	_career.collect(&"models_owned", config.id)
	car_arrived.emit(car)
	changed.emit()
	return car


func remove(car: Vehicle) -> void:
	_player.interactor.stop()
	_player.interactor.current = null
	cars.erase(car)
	car.remove_from_group(&"vehicles")
	car_leaving.emit(car)
	car.queue_free()
	changed.emit()


func to_dict() -> Dictionary:
	return {"offers": offers.map(func(offer: UsedCar) -> Dictionary: return offer.to_dict())}


func from_dict(data: Dictionary) -> void:
	offers.clear()
	for entry: Variant in data.get("offers", []):
		var offer := UsedCar.from_dict(entry) if entry is Dictionary else null
		if offer:
			offers.append(offer)
	refill()
