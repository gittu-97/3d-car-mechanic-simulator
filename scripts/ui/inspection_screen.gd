class_name InspectionScreen
extends GameScreen
## Condition of every part and fluid of one car, and how to fix the selected part.
## A look shows rough states; exact figures need the diagnostic scanner.

const TABS := ["Needs work", "Mechanical", "Electrical", "Body", "Interior", "Safety", "Fluids"]
const GOOD := Color(0.45, 0.85, 0.45)
const FAIR := Color(0.95, 0.8, 0.3)
const BAD := Color(1.0, 0.42, 0.35)

var car: Vehicle
var inventory: Inventory
var tab := 0
var selected := &""
var _tabs: HBoxContainer
var _parts: VBoxContainer
var _detail: VBoxContainer


func _ready() -> void:
	super()
	tab_count = TABS.size()
	close_action = "inspect"
	var left := VBoxContainer.new()
	_body.add_child(left)
	_tabs = HBoxContainer.new()
	left.add_child(_tabs)
	_parts = _list(left, 620, 440)
	_detail = _list(_body, 400, 484)


func show_car(p_car: Vehicle) -> void:
	car = p_car
	selected = &""
	tab = 0
	open()
	_refresh()


func select_tab(index: int) -> void:
	tab = index
	_refresh()


func select(id: StringName) -> void:
	selected = id
	_refresh()


func has_scanner() -> bool:
	return inventory.has_tool(&"scanner")


func listed_parts() -> Array[VehicleComponent]:
	var found: Array[VehicleComponent] = []
	for part: VehicleComponent in car.condition.parts.values():
		if (tab == 0 and (part.health < VehicleService.WORN or part.fault != &"")) or (tab > 0 and tab < 6 and part.category == tab - 1):
			found.append(part)
	found.sort_custom(func(a: VehicleComponent, b: VehicleComponent) -> bool: return a.health < b.health)
	return found


func _refresh() -> void:
	var state := car.condition
	_title.text = "%s: inspection" % car.config.display_name
	_subtitle.text = "%s km   Overall: %s   Engine %.0f °C" % [_thousands(int(state.odometer_km)),
			"%.0f%%" % state.overall_health() if has_scanner() else _word(state.overall_health()), state.cooling.temperature]
	if not has_scanner():
		_subtitle.text += "   (carry the diagnostic scanner for exact figures)"
	_clear(_tabs)
	for i in TABS.size():
		_button(_tabs, TABS[i], select_tab.bind(i), tab == i)
	_clear(_parts)
	if tab == 6:
		for fluid: VehicleFluid in state.fluids.values():
			_fluid_row(fluid)
	else:
		for part in listed_parts():
			_part_row(part)
		if tab == 0:
			for fluid: VehicleFluid in state.fluids.values():
				if fluid.fraction() < 0.5 or fluid.condition < 0.4:
					_fluid_row(fluid)
		if _parts.get_child_count() == 0:
			_text(_parts, "Nothing needs work here.", 16, GOOD)
	_show_detail()


func _part_row(part: VehicleComponent) -> void:
	var row := HBoxContainer.new()
	_parts.add_child(row)
	var button := _button(row, part.display_name, select.bind(part.id), selected == part.id)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.x = 250
	_bar(row, part.raw_health)
	var text := part.status()
	if has_scanner() and part.is_installed():
		text += "  %.0f%%" % part.raw_health
	_text(row, text, 16, _color(part.health if part.fault == &"" else 0.0))


func _fluid_row(fluid: VehicleFluid) -> void:
	var row := HBoxContainer.new()
	_parts.add_child(row)
	_text(row, fluid.display_name).custom_minimum_size = Vector2(250, 34)
	_bar(row, fluid.fraction() * 100.0)
	var quality := "fresh" if fluid.condition > 0.75 else ("used" if fluid.condition > 0.4 else "worn out")
	_text(row, "%.1f of %.1f L, %s" % [fluid.level, fluid.capacity, quality], 16,
			_color(minf(fluid.fraction() * 1.3, fluid.condition * 1.3) * 100.0))


## Without the scanner the bar only shows quarters.
func _bar(parent: Control, value: float) -> void:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.value = value if has_scanner() else ceilf(value / 25.0) * 25.0
	bar.custom_minimum_size = Vector2(130, 12)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", _style(Color(0.16, 0.18, 0.2), 3, 0))
	bar.add_theme_stylebox_override("fill", _style(_color(value), 3, 0))
	parent.add_child(bar)


func _show_detail() -> void:
	_clear(_detail)
	if selected == &"":
		_paragraph("Select a part to see how to reach it and what the job needs.")
		return
	var part := car.condition.part(selected)
	_text(_detail, part.display_name, 22)
	_text(_detail, part.status(), 17, _color(part.health if part.fault == &"" else 0.0))
	if has_scanner() and part.is_installed():
		_paragraph("Wear %.0f%%, damage %.0f%%" % [part.wear, part.damage])
	_heading("Access")
	_paragraph(ServiceCatalog.access_text(selected))
	var showing := car.service.guide.id == selected
	_button(_detail, "Stop showing it" if showing else "Show me on the car", _toggle_guide)
	if ServiceCatalog.BEHIND.has(selected):
		_paragraph("Take out first: %s" % car.condition.part(ServiceCatalog.BEHIND[selected]).display_name)
	_heading("Replace")
	_paragraph("Tools: %s" % ", ".join(ServiceCatalog.tools_for(selected)))
	for entry: Array in ServiceCatalog.removal(selected) + ServiceCatalog.installation(selected):
		_paragraph("• " + String(entry[0]).left(1).to_upper() + String(entry[0]).substr(1))
	var spare := inventory.find(InventoryItem.Kind.PART, selected)
	_paragraph("You carry: %s" % spare.label() if spare else "At the parts shop: %s new, %s used" % [
			Wallet.money(PriceList.part(selected)), Wallet.money(PriceList.used_part(selected))])
	for id: StringName in ServiceCatalog.DRAINS.get(selected, []):
		_paragraph("%s runs out and has to be refilled" % car.condition.fluid(id).display_name)
	if ServiceCatalog.REPAIRS.has(selected):
		var repair: Array = ServiceCatalog.REPAIRS[selected]
		_heading("Repair")
		_paragraph("%s in hand, plus: %s" % [ItemCatalog.CONSUMABLES[repair[0]], ItemCatalog.TOOLS[repair[1]]])
		if repair[3] > 0.0:
			_paragraph("Restores up to %.0f%%" % repair[3])
		else:
			_paragraph("Closes the hole, but brings no tread back")
		if not ServiceCatalog.can_repair(part):
			_paragraph("Not needed now" if part.health >= ServiceCatalog.REPAIR_MINIMUM else "Not possible any more: replace it")


## Closes the screen and lets an arrow on the car lead to the part.
func _toggle_guide() -> void:
	if car.service.guide.id == selected:
		car.service.guide.stop()
		_refresh()
		return
	car.service.guide.start(selected)
	car.service.message.emit("Follow the yellow arrow on the car: %s" % car.service.part_name(selected).to_lower())
	close()


func _heading(text: String) -> void:
	_text(_detail, text, 17, Color(1.0, 0.75, 0.3))


func _paragraph(text: String) -> void:
	var label := _text(_detail, text, 15)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 380


static func _word(health: float) -> String:
	return "good" if health >= 75.0 else ("fair" if health >= 45.0 else "poor")


static func _color(health: float) -> Color:
	return GOOD if health >= 75.0 else (FAIR if health >= 45.0 else BAD)


static func _thousands(value: int) -> String:
	var text := str(value)
	var result := ""
	while text.length() > 3:
		result = "," + text.right(3) + result
		text = text.left(text.length() - 3)
	return text + result
