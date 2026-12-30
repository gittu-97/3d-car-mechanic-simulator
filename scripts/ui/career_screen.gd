class_name CareerScreen
extends GameScreen
## Level, statistics, achievements and the player's cars.

signal tow_requested(car: Vehicle)

const TABS := ["Progress", "Achievements", "My cars"]
const DIM := Color(0.7, 0.75, 0.8)
const GOLD := Color(1.0, 0.75, 0.3)
const STATS := [["Jobs finished", &"jobs", "%d"], ["Excellent jobs", &"excellent", "%d"], ["Earned with repairs", &"earned", "$%d"],
		["Parts fitted", &"parts_fitted", "%d"], ["Upgrades fitted", &"upgrades", "%d"], ["Distance driven", &"km", "%.1f km"],
		["Top speed", &"top_speed", "%d km/h"], ["Fuel bought", &"litres", "%.1f L"], ["Cars bought", &"cars_bought", "%d"], ["Tows", &"tows", "%d"]]

var tab := 0
var _career: Career
var _market: CarMarket
var _tabs: HBoxContainer
var _rows: VBoxContainer


func setup(career: Career, market: CarMarket) -> void:
	_career = career
	_market = market


func _ready() -> void:
	super()
	tab_count = TABS.size()
	close_action = "career"
	var column := VBoxContainer.new()
	_body.add_child(column)
	_tabs = HBoxContainer.new()
	column.add_child(_tabs)
	_rows = _list(column, 760, 460)


func show_career() -> void:
	open()
	select_tab(tab)


func select_tab(index: int) -> void:
	tab = index
	var level := _career.level()
	_title.text = "Level %d mechanic" % level
	_subtitle.text = "%d XP. Highest level reached" % int(_career.xp) if level == Career.MAX_LEVEL \
			else "%d of %d XP for level %d" % [int(_career.xp), Career.xp_for(level + 1), level + 1]
	_clear(_tabs)
	for i in TABS.size():
		_button(_tabs, TABS[i], select_tab.bind(i), tab == i)
	_clear(_rows)
	match tab:
		0:
			_show_progress(level)
		1:
			_show_achievements()
		2:
			_show_cars()


func _bar(parent: Control, value: float) -> void:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.value = value
	bar.custom_minimum_size.y = 12
	bar.add_theme_stylebox_override("background", _style(Color(0.2, 0.23, 0.26), 4, 0))
	bar.add_theme_stylebox_override("fill", _style(Color(0.9, 0.6, 0.15), 4, 0))
	parent.add_child(bar)


func _show_progress(level: int) -> void:
	if level < Career.MAX_LEVEL:
		var from := Career.xp_for(level)
		_bar(_rows, (_career.xp - from) / (Career.xp_for(level + 1) - from))
	_text(_rows, "Customers pay you %d%% more than a beginner." % roundi((_career.pay_factor() - 1.0) * 100.0), 15, DIM)
	_text(_rows, "XP comes from jobs (one per dollar of labour), driving (%d per km) and achievements." % Career.XP_PER_KM, 15, DIM)
	for next in range(level + 1, Career.MAX_LEVEL + 1):
		var news := unlocks(next)
		if not news.is_empty():
			_text(_rows, "Level %d brings: %s" % [next, ", ".join(news)], 15, GOLD)
			break
	_rows.add_child(HSeparator.new())
	for entry: Array in STATS:
		var row := HBoxContainer.new()
		_rows.add_child(row)
		_text(row, entry[0]).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(row, entry[2] % _career.stat(entry[1]))


## What becomes available at a level.
static func unlocks(level: int) -> PackedStringArray:
	var result := PackedStringArray()
	for kind: StringName in JobCatalog.JOBS:
		if JobCatalog.JOBS[kind].tier + 1 == level:
			result.append("jobs like \"%s\"" % JobCatalog.JOBS[kind].title)
			break
	for id: StringName in CarCatalog.IDS:
		if CarCatalog.config(id).required_level == level:
			result.append("the new %s" % CarCatalog.config(id).display_name)
	var stage := UpgradeCatalog.STAGE_LEVELS.find(level)
	if stage >= 0:
		result.append("stage %d upgrades" % (stage + 1))
	return result


func _show_achievements() -> void:
	_text(_rows, "%d of %d reached" % [_career.done.size(), AchievementCatalog.ACHIEVEMENTS.size()], 15, DIM)
	for id: StringName in AchievementCatalog.ACHIEVEMENTS:
		var data: Array = AchievementCatalog.ACHIEVEMENTS[id]
		var reached := id in _career.done
		var row := HBoxContainer.new()
		_rows.add_child(row)
		_text(row, data[0], 17, GOLD if reached else Color(0.92, 0.94, 0.96)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(row, "Reached" if reached else "%d / %d" % [int(_career.stat(data[2])), data[3]], 15, GOLD if reached else DIM)
		_text(_rows, "%s   (%d XP)" % [data[1], data[4]], 14, DIM)
		if not reached:
			_bar(_rows, _career.stat(data[2]) / data[3])


func _show_cars() -> void:
	for car in _market.cars:
		_text(_rows, car.config.display_name, 18, GOLD)
		_text(_rows, "%d km   Overall condition %.0f%%   Fuel %.0f L" % [int(car.condition.odometer_km), car.condition.overall_health(),
				car.condition.fluid(&"fuel").level], 15, DIM)
		_button(_rows, "Have it towed home  (%s)" % Wallet.money(PriceList.tow(car.condition)), func() -> void:
			close()
			tow_requested.emit(car))
