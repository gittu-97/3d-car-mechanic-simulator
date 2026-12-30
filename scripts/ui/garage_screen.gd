class_name GarageScreen
extends GameScreen
## The player's cars as they are in the save file, to look at from the main menu.

signal closed

const DIM := Color(0.7, 0.75, 0.8)
const GOLD := Color(1.0, 0.75, 0.3)

var save := {}
var _rows: VBoxContainer


func _ready() -> void:
	super()
	_title.text = "Your garage"
	_rows = _list(_body, 760, 420)


func open() -> void:
	super()
	_subtitle.text = summary(save)
	_clear(_rows)
	for data in cars(save):
		_show_car(data)


## Back to the main menu, where the mouse stays free.
func close() -> void:
	hide()
	get_tree().paused = false
	closed.emit()


## The entries Main would load: the car used last comes first.
static func cars(data: Dictionary) -> Array:
	var all: Array = [data.get("car", {})] + data.get("cars", [])
	return all.filter(func(car: Dictionary) -> bool: return CarCatalog.IDS.has(StringName(car.get("model", "")))).slice(0, CarMarket.MAX_CARS)


static func summary(data: Dictionary) -> String:
	var career := Career.new()
	if data.has("career"):
		career.from_dict(data.career)
	else:
		career.start_from_jobs(int(data.get("jobs", {}).get("finished", 0)))
	var wallet := Wallet.new()
	wallet.from_dict(data.get("wallet", {}))
	var count := cars(data).size()
	return "Level %d   %s   %d %s" % [career.level(), Wallet.money(wallet.balance), count, "car" if count == 1 else "cars"]


func _show_car(data: Dictionary) -> void:
	var config := CarCatalog.new_config(StringName(data.model), Color.GRAY)
	var condition := VehicleCondition.new(config)
	condition.from_dict(data.get("condition", {}))
	var row := HBoxContainer.new()
	_rows.add_child(row)
	var chip := ColorRect.new()
	chip.color = Color.from_string(data.get("paint", ""), config.paint)
	chip.custom_minimum_size = Vector2(40, 24)
	row.add_child(chip)
	_text(row, config.display_name, 20, GOLD)
	var upgrades := UpgradeCatalog.from_dict(data.get("upgrades", {})).size()
	_text(_rows, "%d km   Overall condition %.0f%%   %d %s" % [int(condition.odometer_km), condition.overall_health(),
			upgrades, "upgrade" if upgrades == 1 else "upgrades"], 15)
	var worn := condition.parts.values().filter(func(item: VehicleComponent) -> bool: return item.status() not in ["Good", "Needs attention"])
	var faults := _text(_rows, "Needs work: %s" % ", ".join(worn.map(func(item: VehicleComponent) -> String: return item.display_name)) if not worn.is_empty() else "Nothing needs work", 15, DIM)
	faults.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	faults.custom_minimum_size.x = 720
	_rows.add_child(HSeparator.new())
