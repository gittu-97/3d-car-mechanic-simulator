class_name GameScreen
extends CanvasLayer
## Base for full screens opened during play. The game pauses while one is open;
## Esc, B on the gamepad or the key that opened it closes it again.

var close_action := ""  ## input action that also closes the screen
var tab_count := 0  ## screens with tabs have select_tab(index) and a variable tab
var _title: Label
var _subtitle: Label
var _body: HBoxContainer


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.04, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.09, 0.105, 0.12, 0.97), 10, 26))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_title = _text(header, "", 28)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(header, "Close", close)
	_subtitle = _text(column, "", 16, Color(0.7, 0.75, 0.8))
	_body = HBoxContainer.new()
	_body.add_theme_constant_override("separation", 24)
	column.add_child(_body)
	add_child(MenuFocus.new(self, _body))
	hide()


func open() -> void:
	show()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Runs before the buttons see the event, because Tab would otherwise move the focus.
func _input(event: InputEvent) -> void:
	if not visible or event is InputEventMouse:  # clicks are for the buttons, whatever they do in play
		return
	if tab_count > 0 and event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		get_viewport().set_input_as_handled()
		call("select_tab", wrapi(int(get("tab")) + (1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1), 0, tab_count))
	elif GameInput.began(event, "pause") or GameInput.began(event, "ui_cancel") or (close_action != "" and GameInput.began(event, close_action)):
		get_viewport().set_input_as_handled()
		close()


# --- Building blocks --------------------------------------------------------

static func _style(color: Color, radius: int, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style


## A frame around the button the gamepad is on.
static func focus_style(radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.set_corner_radius_all(radius)
	style.set_border_width_all(2)
	style.border_color = Color(1.0, 0.75, 0.3)
	return style


func _text(parent: Control, text: String, size_px := 16, color := Color(0.92, 0.94, 0.96)) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, action: Callable, selected := false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 34
	var base := Color(0.55, 0.36, 0.08) if selected else Color(0.19, 0.22, 0.25)
	for data: Array in [["normal", base], ["hover", base.lightened(0.12)], ["pressed", base.darkened(0.2)], ["disabled", Color(0.13, 0.145, 0.16)]]:
		var style := _style(data[1], 5, 4)
		style.content_margin_left = 12
		style.content_margin_right = 12
		button.add_theme_stylebox_override(data[0], style)
	button.add_theme_stylebox_override("focus", focus_style(5))
	button.pressed.connect(action)
	parent.add_child(button)
	return button


## A fixed-size scrolling column. Returns the box to put rows into.
func _list(parent: Control, width: float, height: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(width, height)
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 5)
	scroll.add_child(box)
	return box


static func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
