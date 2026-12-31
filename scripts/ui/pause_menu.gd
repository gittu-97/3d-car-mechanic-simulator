class_name PauseMenu
extends CanvasLayer
## Pause screen with settings. Owns the paused state and the mouse mode.

signal tow_requested
signal restart_requested
signal quit_requested

## Returns the present price of a tow as text.
var tow_price: Callable
var pause_on_focus_loss := true
var _tow: Button
var _auto_clutch: CheckButton
var controls := ControlsScreen.new()
var credits := CreditsScreen.new()
var view := ViewScreen.new()


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.04, 0.7)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.105, 0.12, 0.97)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(30)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 420
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Paused"
	title.add_theme_font_size_override("font_size", 32)
	box.add_child(title)
	_button(box, "Resume", set_paused.bind(false))
	_tow = _button(box, "Tow home", func() -> void:
		set_paused(false)
		tow_requested.emit())
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 12)
	box.add_child(pair)
	for entry: Array in [["Controls", show_controls], ["View", show_view], ["Credits", show_credits]]:
		_button(pair, entry[0], entry[1]).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(HSeparator.new())
	_toggle(box, "Manual transmission", Settings.manual_transmission, func(on: bool) -> void:
		Settings.manual_transmission = on
		_auto_clutch.disabled = not on
		Settings.commit())
	_auto_clutch = _toggle(box, "Automatic clutch", Settings.auto_clutch, func(on: bool) -> void:
		Settings.auto_clutch = on
		Settings.commit())
	_auto_clutch.disabled = not Settings.manual_transmission
	_slider(box, "Mouse sensitivity", 0.05, 0.8, 0.01, Settings.mouse_sensitivity, func(value: float) -> void:
		Settings.mouse_sensitivity = value
		Settings.commit())
	_slider(box, "Gamepad look speed", 0.3, 2.0, 0.05, Settings.stick_speed, func(value: float) -> void:
		Settings.stick_speed = value
		Settings.commit())
	_toggle(box, "Gamepad: look up and down reversed", Settings.invert_stick, func(on: bool) -> void:
		Settings.invert_stick = on
		Settings.commit())
	_slider(box, "Volume", 0.0, 1.0, 0.05, Settings.master_volume, func(value: float) -> void:
		Settings.master_volume = value
		Settings.commit())
	_slider(box, "Traffic and people", 0.0, 1.0, 0.05, Settings.traffic, func(value: float) -> void:
		Settings.traffic = value
		Settings.commit())
	var perspective := _toggle(box, "Third-person view on foot", Settings.third_person, func(on: bool) -> void:
		if on != Settings.third_person:
			Settings.third_person = on
			Settings.commit())
	Settings.changed.connect(func() -> void: perspective.set_pressed_no_signal(Settings.third_person))
	_toggle(box, "Live mirrors", Settings.live_mirrors, func(on: bool) -> void:
		Settings.live_mirrors = on
		Settings.commit())
	_choice(box, "Graphics", ["Low", "Medium", "High"], Settings.graphics, func(index: int) -> void:
		Settings.graphics = index
		Settings.commit())
	box.add_child(HSeparator.new())
	var confirm := ConfirmationDialog.new()
	confirm.title = "Start over"
	confirm.dialog_text = "Delete your saved progress and start a new game?"
	confirm.ok_button_text = "Start over"
	confirm.confirmed.connect(restart_requested.emit)
	add_child(confirm)
	MenuFocus.close_by_pad(confirm)
	_button(box, "Start over", confirm.popup_centered)
	_button(box, "Save and quit", quit_requested.emit)
	add_child(MenuFocus.new(self))
	add_child(controls)
	controls.closed.connect(show)
	add_child(credits)
	credits.closed.connect(show)
	add_child(view)
	view.closed.connect(show)
	GameInput.pad_lost.connect(func() -> void:
		if not get_tree().paused:
			set_paused(true))
	hide()


## Also used by the main menu.
static func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 42
	for data: Array in [["normal", Color(0.19, 0.22, 0.25)], ["hover", Color(0.27, 0.32, 0.36)], ["pressed", Color(0.14, 0.16, 0.18)], ["disabled", Color(0.13, 0.145, 0.16)]]:
		var style := StyleBoxFlat.new()
		style.bg_color = data[1]
		style.set_corner_radius_all(6)
		button.add_theme_stylebox_override(data[0], style)
	button.add_theme_stylebox_override("focus", GameScreen.focus_style(6))
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _toggle(parent: Control, text: String, value: bool, action: Callable) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.text = text
	toggle.button_pressed = value
	toggle.toggled.connect(action)
	parent.add_child(toggle)
	return toggle


func _choice(parent: Control, text: String, names: Array, value: int, action: Callable) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var choice := OptionButton.new()
	choice.custom_minimum_size.x = 130
	for entry: String in names:
		choice.add_item(entry)
	choice.selected = value
	MenuFocus.close_by_pad(choice.get_popup())
	choice.item_selected.connect(action)
	row.add_child(choice)
	parent.add_child(row)


func _slider(parent: Control, text: String, low: float, high: float, step: float, value: float, action: Callable) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 170
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(action)
	row.add_child(slider)
	parent.add_child(row)


## The game stays paused while the other screen is open.
func show_controls() -> void:
	hide()
	controls.open()


func show_credits() -> void:
	hide()
	credits.open()


func show_view() -> void:
	hide()
	view.open()


func set_paused(value: bool) -> void:
	visible = value
	if value and tow_price.is_valid():
		_tow.text = "Roadside assistance: tow home  (%s)" % tow_price.call()
	get_tree().paused = value
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if value else Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if GameInput.began(event, "pause") or (visible and GameInput.began(event, "ui_cancel")):
		set_paused(not visible)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	# Alt-tabbing away should not leave the car driving itself.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and pause_on_focus_loss and is_inside_tree() and not visible and not get_tree().paused and DisplayServer.get_name() != "headless":
		set_paused(true)
