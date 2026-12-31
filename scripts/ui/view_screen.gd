class_name ViewScreen
extends GameScreen
## Settings of the picture: camera, effects and speed. Opened from the pause menu and returns to it.

signal closed


func _ready() -> void:
	super()
	layer = 11
	_title.text = "View and effects"
	_subtitle.text = "The level of graphics is chosen in the pause menu."
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 520
	box.add_theme_constant_override("separation", 12)
	_body.add_child(box)
	_number(box, "Field of view", 60, 95, 1, "field_of_view", func(value: float) -> String: return "%d°" % value)
	_switch(box, "Depth of field at close work (high graphics)", "depth_of_field")
	_switch(box, "Motion blur (high graphics)", "motion_blur")
	_switch(box, "Dark corners and film grain", "film_look")
	_switch(box, "Bounced light, SDFGI (high graphics, costs speed)", "bounced_light")
	box.add_child(HSeparator.new())
	_switch(box, "VSync", "vsync")
	_number(box, "Most frames per second", 30, 250, 10, "frame_limit", func(value: float) -> String: return "no limit" if value >= 250 else "%d" % value)
	_switch(box, "Show frame rate", "show_fps")


func _switch(parent: Control, text: String, setting: StringName) -> void:
	var toggle := CheckButton.new()
	toggle.text = text
	toggle.button_pressed = Settings.get(setting)
	toggle.toggled.connect(func(on: bool) -> void:
		Settings.set(setting, on)
		Settings.commit())
	parent.add_child(toggle)


func _number(parent: Control, text: String, low: float, high: float, step: float, setting: StringName, words: Callable) -> void:
	var row := HBoxContainer.new()
	var label := _text(row, text)
	label.custom_minimum_size.x = 210
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = Settings.get(setting)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var shown := _text(row, words.call(slider.value))
	shown.custom_minimum_size.x = 80
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(value: float) -> void:
		shown.text = words.call(value)
		Settings.set(setting, value)
		Settings.commit())
	parent.add_child(row)


func close() -> void:
	hide()
	closed.emit()
