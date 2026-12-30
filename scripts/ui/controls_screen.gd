class_name ControlsScreen
extends GameScreen
## Shows every action with its key and gamepad button and lets the player change them.
## Opened from the pause menu and returns to it.

signal closed

const GROUPS := [["On foot", GameInput.Context.FOOT], ["In the car", GameInput.Context.CAR], ["Everywhere", GameInput.Context.BOTH]]
const DIM := Color(0.7, 0.75, 0.8)
const GOLD := Color(1.0, 0.75, 0.3)
const HELP := "Choose a key or button to change it. A key can do one thing on foot and another in the car."

var _buttons := {}  ## action -> [keyboard button, gamepad button]
var _waiting := ""  ## action that is getting a new key
var _slot: GameInput.Slot
var _held_axis := -1  ## a stick just chosen must not move the focus until it is let go


func _ready() -> void:
	super()
	layer = 11
	_title.text = "Controls"
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_body.add_child(column)
	var rows := _list(column, 860, 500)
	for group: Array in GROUPS:
		var head := HBoxContainer.new()
		rows.add_child(head)
		_text(head, group[0], 19, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for text: String in ["Keyboard and mouse", "Gamepad"]:
			_text(head, text, 15, DIM).custom_minimum_size.x = 230
		for action: String in GameInput.ACTIONS:
			if GameInput.ACTIONS[action][0] == group[1]:
				_add_row(rows, action)
	_button(column, "Back to the defaults", _reset).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	GameInput.bindings_changed.connect(_refresh)
	GameInput.device_changed.connect(_refresh)  # a PlayStation gamepad has other names


func _add_row(parent: Control, action: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	_text(row, GameInput.ACTIONS[action][1]).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buttons[action] = []
	for slot: GameInput.Slot in [GameInput.Slot.KEYBOARD, GameInput.Slot.PAD]:
		var button := _button(row, "", wait_for.bind(action, slot))
		button.custom_minimum_size.x = 226
		button.disabled = action in GameInput.FIXED
		_buttons[action].append(button)


func open() -> void:
	super()
	_subtitle.text = HELP
	_stop_waiting()


func close() -> void:
	_stop_waiting()
	hide()
	closed.emit()


## The next key or button pressed becomes the new one.
func wait_for(action: String, slot: GameInput.Slot) -> void:
	_waiting = action
	_slot = slot
	_subtitle.text = "%s: press %s. %s cancels." % [GameInput.ACTIONS[action][1],
			"a key or mouse button" if slot == GameInput.Slot.KEYBOARD else "a button, stick or trigger on the gamepad", GameInput.hint("pause")]
	_refresh()


func _stop_waiting() -> void:
	_waiting = ""
	_refresh()


func _reset() -> void:
	GameInput.reset()
	Settings.commit()
	_subtitle.text = "All keys and buttons are back to the defaults."


func _refresh() -> void:
	if not visible:
		return
	for action: String in _buttons:
		for slot: int in 2:
			var button: Button = _buttons[action][slot]
			var text := GameInput.binding_name(GameInput.bindings[action][slot])
			button.text = "Press now ..." if action == _waiting and slot == _slot else text


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadMotion and event.axis == _held_axis:
		if absf(event.axis_value) < 0.3:
			_held_axis = -1
		get_viewport().set_input_as_handled()
		return
	if _waiting == "":
		super(event)
		return
	if event is InputEventMouseMotion:
		return
	get_viewport().set_input_as_handled()
	var text := GameInput.text_of(event)
	if text in GameInput.RESERVED or (_slot == GameInput.Slot.PAD and event is InputEventMouseButton and event.pressed):
		_subtitle.text = HELP
		_stop_waiting()
	elif text != "" and GameInput.fits(text, _slot):
		_take(text)
		if event is InputEventJoypadMotion:
			_held_axis = event.axis


func _take(text: String) -> void:
	var action := _waiting
	_waiting = ""
	var others := GameInput.assign(action, _slot, text)
	_subtitle.text = "%s is now on %s." % [GameInput.ACTIONS[action][1], GameInput.binding_name(text)]
	for other in others:
		_subtitle.text += " %s moved to %s." % [GameInput.ACTIONS[other][1], GameInput.binding_name(GameInput.bindings[other][_slot])]
	Settings.commit()
	_refresh()
