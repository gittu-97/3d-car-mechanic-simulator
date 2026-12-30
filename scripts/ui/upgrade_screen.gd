class_name UpgradeScreen
extends GameScreen
## The garage workbench: upgrades and paint for one of the player's cars.

signal fitted(car: Vehicle)

const DIM := Color(0.7, 0.75, 0.8)

var car: Vehicle
var _player: Player
var _career: Career
var _rows: VBoxContainer


func setup(player: Player, career: Career) -> void:
	_player = player
	_career = career


func _ready() -> void:
	super()
	_rows = _list(_body, 900, 500)
	_player.wallet.changed.connect(_refresh)


func show_car(p_car: Vehicle) -> void:
	car = p_car
	open()
	_refresh()


func _refresh() -> void:
	if not visible or not is_instance_valid(car):
		return
	_title.text = "Upgrades: %s" % car.config.display_name
	_subtitle.text = "You have %s.   %s" % [Wallet.money(_player.wallet.balance), DealerScreen.facts(car.config)]
	_clear(_rows)
	for id: StringName in UpgradeCatalog.UPGRADES:
		var data: Dictionary = UpgradeCatalog.UPGRADES[id]
		var stage: int = car.upgrades.get(id, 0)
		var row := HBoxContainer.new()
		_rows.add_child(row)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		_text(words, "%s   %s" % [data.name, "stage %d of %d" % [stage, UpgradeCatalog.STAGES] if stage > 0 else "standard"], 17)
		_text(words, data.text, 14, DIM)
		var problem := problem_with(id)
		var label := problem
		if stage < UpgradeCatalog.STAGES:
			label = "Stage %d   %s" % [stage + 1, Wallet.money(UpgradeCatalog.price(id, stage + 1))]
			if problem != "":
				label += "   (%s)" % problem
		var button := _button(row, label, buy.bind(id))
		button.custom_minimum_size.x = 330
		button.disabled = problem != ""
	_rows.add_child(HSeparator.new())
	_text(_rows, "Respray for %s: choose a colour" % Wallet.money(UpgradeCatalog.RESPRAY), 17)
	DealerScreen.swatches(self, _rows, car.config.paint, respray)


## Why the next stage cannot be fitted right now, or an empty string.
func problem_with(id: StringName) -> String:
	var stage: int = car.upgrades.get(id, 0) + 1
	if stage > UpgradeCatalog.STAGES:
		return "Nothing better to get"
	if _career.level() < UpgradeCatalog.STAGE_LEVELS[stage - 1]:
		return "level %d" % UpgradeCatalog.STAGE_LEVELS[stage - 1]
	if not _player.wallet.can_pay(UpgradeCatalog.price(id, stage)):
		return "too expensive"
	if car.engine.state != EngineSim.State.OFF:
		return "engine is running"
	if car.jack_corner >= 0:
		return "car is on the jack"
	return ""


func buy(id: StringName) -> bool:
	if problem_with(id) != "":
		return false
	var next := car.upgrades.duplicate()
	next[id] = next.get(id, 0) + 1
	car.set_upgrades(next)
	_player.wallet.pay(UpgradeCatalog.price(id, next[id]), "%s, stage %d" % [UpgradeCatalog.UPGRADES[id].name, next[id]])
	fitted.emit(car)
	_refresh()
	return true


func respray(color: Color) -> bool:
	if color == car.config.paint or not _player.wallet.can_pay(UpgradeCatalog.RESPRAY):
		return false
	car.repaint(color)
	_player.wallet.pay(UpgradeCatalog.RESPRAY, "Respray")
	return true
