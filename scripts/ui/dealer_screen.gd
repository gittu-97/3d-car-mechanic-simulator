class_name DealerScreen
extends GameScreen
## The dealership: new cars, used cars and selling one's own.

const TABS := ["New cars", "Used cars", "Sell a car"]
const DIM := Color(0.7, 0.75, 0.8)
const GOLD := Color(1.0, 0.75, 0.3)

var tab := 0
var paint: Color = CarCatalog.PAINTS[0]
var _market: CarMarket
var _wallet: Wallet
var _tabs: HBoxContainer
var _rows: VBoxContainer


func setup(market: CarMarket, wallet: Wallet) -> void:
	_market = market
	_wallet = wallet


func _ready() -> void:
	super()
	tab_count = TABS.size()
	_title.text = "Main Street Motors"
	var column := VBoxContainer.new()
	_body.add_child(column)
	_tabs = HBoxContainer.new()
	column.add_child(_tabs)
	_rows = _list(column, 900, 470)
	_market.changed.connect(_refresh)
	_wallet.changed.connect(_refresh)


func show_dealer() -> void:
	open()
	_refresh()


func select_tab(index: int) -> void:
	tab = index
	_refresh()


func _choose_paint(color: Color) -> void:
	paint = color
	_refresh()


func _refresh() -> void:
	if not visible:
		return
	_subtitle.text = "You have %s and %d of at most %d cars" % [Wallet.money(_wallet.balance), _market.cars.size(), CarMarket.MAX_CARS]
	_clear(_tabs)
	for i in TABS.size():
		_button(_tabs, TABS[i], select_tab.bind(i), tab == i)
	_clear(_rows)
	match tab:
		0:
			_show_new()
		1:
			for offer in _market.offers:
				_show_used(offer)
		2:
			_show_own()


func _show_new() -> void:
	swatches(self, _rows, paint, _choose_paint)
	for id: StringName in CarCatalog.IDS:
		var config := CarCatalog.config(id)
		_text(_rows, "%s   %s" % [config.display_name, Wallet.money(_market.price_new(id))], 20, GOLD)
		_text(_rows, config.description, 15, DIM)
		_text(_rows, facts(config), 15)
		var problem := _market.buying_problem(_market.price_new(id), config.required_level)
		_button(_rows, "Buy" if problem == "" else problem, _buy_new.bind(id)).disabled = problem != ""
		_rows.add_child(HSeparator.new())


## A row of colours to choose from.
static func swatches(screen: GameScreen, parent: Control, chosen: Color, action: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	screen._text(row, "Paint  ", 16)
	for color: Color in CarCatalog.PAINTS:
		var button := screen._button(row, "", action.bind(color))
		button.custom_minimum_size = Vector2(46, 30)
		for state: String in ["normal", "hover", "pressed"]:
			var style := _style(color, 5, 4)
			style.set_border_width_all(3 if color == chosen else 0)
			style.border_color = Color.WHITE
			button.add_theme_stylebox_override(state, style)


static func facts(config: VehicleConfig) -> String:
	var best := 0.0
	for rpm in range(1000, int(config.redline_rpm), 100):
		best = maxf(best, config.torque_at(rpm) * rpm / EngineSim.RPM)
	return "%d kW   %d kg   %s   %d gears   %.0f L tank" % [roundi(best / 1000.0), roundi(config.mass),
			["Front-wheel drive", "Rear-wheel drive", "All-wheel drive"][config.drive_layout], config.gear_ratios.size(), config.fuel_capacity]


func _show_used(offer: UsedCar) -> void:
	var row := HBoxContainer.new()
	_rows.add_child(row)
	var chip := ColorRect.new()
	chip.color = offer.paint
	chip.custom_minimum_size = Vector2(40, 24)
	row.add_child(chip)
	_text(row, "%s   %s" % [offer.title(), Wallet.money(offer.price)], 20, GOLD)
	_text(_rows, "%d,%03d km   Overall condition %.0f%%" % [int(offer.km) / 1000, int(offer.km) % 1000, offer.overall()], 15)
	var faults := _text(_rows, "Needs work: %s" % ", ".join(offer.known_faults()), 15, DIM)
	faults.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	faults.custom_minimum_size.x = 860
	var problem := _market.buying_problem(offer.price)
	_button(_rows, "Buy" if problem == "" else problem, _buy_used.bind(offer)).disabled = problem != ""
	_rows.add_child(HSeparator.new())


func _show_own() -> void:
	for car in _market.cars:
		_text(_rows, "%s   %s" % [car.config.display_name, Wallet.money(CarMarket.value(car))], 20, GOLD)
		_text(_rows, "%d km   Overall condition %.0f%%   %d upgrades" % [int(car.condition.odometer_km), car.condition.overall_health(), car.upgrades.size()], 15)
		var problem := _market.selling_problem(car)
		_button(_rows, "Sell" if problem == "" else problem, _market.sell.bind(car)).disabled = problem != ""
		_rows.add_child(HSeparator.new())


func _buy_new(id: StringName) -> void:
	if _market.buy_new(id, paint):
		close()


func _buy_used(offer: UsedCar) -> void:
	if _market.buy_used(offer):
		close()
