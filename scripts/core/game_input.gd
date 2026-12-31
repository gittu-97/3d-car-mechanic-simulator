extends Node
## Every input action with its key and its gamepad button, in one place (autoload: GameInput).
## The player can change them (ControlsScreen); Settings stores what differs from the defaults.
##
## A binding is a text: "key:87" (physical key), "mouse:5" (mouse button), "button:0"
## (gamepad button), "axis:1-" (gamepad axis and direction) or "" for none.

signal device_changed  ## the player went from keyboard to gamepad or back
signal bindings_changed
signal pad_lost  ## the gamepad in use was disconnected

## Where an action is read. The same key may serve one action on foot and one in the car.
enum Context { FOOT = 1, CAR = 2, BOTH = 3 }
enum Slot { KEYBOARD, PAD }

## action: [context, label, key, gamepad]
const ACTIONS := {
	"move_forward": [Context.FOOT, "Walk forward", KEY_W, "axis:1-"],
	"move_back": [Context.FOOT, "Walk back", KEY_S, "axis:1+"],
	"move_left": [Context.FOOT, "Walk left", KEY_A, "axis:0-"],
	"move_right": [Context.FOOT, "Walk right", KEY_D, "axis:0+"],
	"sprint": [Context.FOOT, "Sprint", KEY_SHIFT, "axis:5+"],
	"jump": [Context.FOOT, "Jump", KEY_SPACE, "button:0"],
	"crouch": [Context.FOOT, "Crouch", KEY_C, "button:1"],
	"interact": [Context.FOOT, "Interact, hold to work", KEY_E, "button:2"],
	"item_previous": [Context.FOOT, "Previous item", "mouse:4", "button:9"],
	"item_next": [Context.FOOT, "Next item", "mouse:5", "button:10"],
	"use_item": [Context.FOOT, "Use, eat, hit or shoot", "mouse:1", "axis:4+"],
	"relieve": [Context.FOOT, "Relieve yourself", KEY_B, "button:13"],
	"inventory": [Context.FOOT, "Inventory", KEY_TAB, "button:4"],
	"inspect": [Context.FOOT, "Inspect the car", KEY_I, "button:11"],
	"career": [Context.FOOT, "Career", KEY_P, "button:12"],
	"perspective": [Context.FOOT, "First / third person", KEY_V, "button:8"],

	"accelerate": [Context.CAR, "Gas", KEY_W, "axis:5+"],
	"brake": [Context.CAR, "Brake / reverse", KEY_S, "axis:4+"],
	"steer_left": [Context.CAR, "Steer left", KEY_A, "axis:0-"],
	"steer_right": [Context.CAR, "Steer right", KEY_D, "axis:0+"],
	"handbrake": [Context.CAR, "Handbrake", KEY_SPACE, "button:0"],
	"ignition": [Context.CAR, "Start / stop the engine", KEY_E, "button:2"],
	"gear_up": [Context.CAR, "Gear up, drive / reverse", KEY_R, "button:10"],
	"gear_down": [Context.CAR, "Gear down", KEY_Q, "button:9"],
	"clutch": [Context.CAR, "Clutch", KEY_SHIFT, "button:1"],
	"camera": [Context.CAR, "Change camera", KEY_C, "button:8"],
	"headlights": [Context.CAR, "Headlights", KEY_L, "button:11"],
	"indicator_left": [Context.CAR, "Left indicator", KEY_Z, "button:13"],
	"indicator_right": [Context.CAR, "Right indicator", KEY_X, "button:14"],
	"horn": [Context.CAR, "Horn", KEY_H, "button:7"],
	"wash": [Context.CAR, "Wash the windshield", KEY_V, "button:12"],

	"use_vehicle": [Context.BOTH, "Get in / out", KEY_F, "button:3"],
	"look_up": [Context.BOTH, "Look up", "", "axis:3-"],
	"look_down": [Context.BOTH, "Look down", "", "axis:3+"],
	"look_left": [Context.BOTH, "Look left", "", "axis:2-"],
	"look_right": [Context.BOTH, "Look right", "", "axis:2+"],
	"pause": [Context.BOTH, "Menu", KEY_ESCAPE, "button:6"],
}
## Always the same, so that nobody can lock themselves out of the menu.
const FIXED := ["pause"]
const RESERVED := ["key:%d" % KEY_ESCAPE, "button:%d" % JOY_BUTTON_START]
const LOOK_RATE := 2.9  ## radians per second with the stick fully over
const XBOX := ["A", "B", "X", "Y", "Back", "Guide", "Start", "LS", "RS", "LB", "RB", "D-pad up", "D-pad down", "D-pad left", "D-pad right"]
const PLAYSTATION := ["Cross", "Circle", "Square", "Triangle", "Share", "PS", "Options", "L3", "R3", "L1", "R1", "D-pad up", "D-pad down", "D-pad left", "D-pad right"]
const AXES := {"axis:0-": "Left stick left", "axis:0+": "Left stick right", "axis:1-": "Left stick up", "axis:1+": "Left stick down",
		"axis:2-": "Right stick left", "axis:2+": "Right stick right", "axis:3-": "Right stick up", "axis:3+": "Right stick down",
		"axis:4+": "LT", "axis:5+": "RT"}
const MOUSE := {1: "Left mouse button", 2: "Right mouse button", 3: "Middle mouse button", 4: "Wheel up", 5: "Wheel down", 8: "Mouse button 4", 9: "Mouse button 5"}

var bindings := {}  ## action -> [keyboard, gamepad]
var pad_active := false  ## what the player used last; decides which hints are shown
var _pad := -1  ## device number of the gamepad used last


func _enter_tree() -> void:
	for data: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		InputMap.action_add_event(data[0], event_of("button:%d" % data[1]))
	reset()
	# Seen here first, before anything can mark the event as handled
	get_window().window_input.connect(_notice_device)
	Input.joy_connection_changed.connect(func(device: int, connected: bool) -> void:
		if not connected and device == _pad and pad_active:
			_use_pad(false)
			pad_lost.emit())


# --- Reading ----------------------------------------------------------------

## True once per press. A stick or trigger sends many events while it is held.
func began(event: InputEvent, action: String) -> bool:
	if event is InputEventJoypadMotion:
		return Input.is_action_just_pressed_by_event(action, event)
	return event.is_action_pressed(action) and not event.is_echo()


## How far to turn the view this frame, in radians: x to the left, y up.
func look(dt: float) -> Vector2:
	var stick := Input.get_vector("look_right", "look_left", "look_down", "look_up")
	if Settings.invert_stick:
		stick.y = -stick.y
	return stick * stick.length() * LOOK_RATE * Settings.stick_speed * dt  # finer near the middle


func _notice_device(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		_pad = event.device
		_use_pad(true)
	elif event is InputEventKey or event is InputEventMouseButton or (event is InputEventMouseMotion and event.relative.length() > 2.0):
		_use_pad(false)


func _use_pad(value: bool) -> void:
	if value != pad_active:
		pad_active = value
		device_changed.emit()


# --- Bindings ---------------------------------------------------------------

func default_of(action: String, slot: Slot) -> String:
	var value: Variant = ACTIONS[action][2 + slot]
	return "key:%d" % value if value is int else value


func reset() -> void:
	for action: String in ACTIONS:
		bindings[action] = [default_of(action, Slot.KEYBOARD), default_of(action, Slot.PAD)]
		_apply(action)
	bindings_changed.emit()


## Gives the action another key or button. Whatever used it in the same situation gets the
## old one instead, so nothing is left without. Returns the other actions that changed.
func assign(action: String, slot: Slot, text: String) -> Array[String]:
	var others: Array[String] = []
	var old: String = bindings[action][slot]
	if action in FIXED or text in RESERVED or text == old or not fits(text, slot):
		return others
	var swap := {text: old, old: text}
	var queue := [action]
	while not queue.is_empty():
		var one: String = queue.pop_front()
		var value: String = swap[bindings[one][slot]]
		for other: String in ACTIONS:
			if value != "" and other != action and other not in others and bindings[other][slot] == value and ACTIONS[other][0] & ACTIONS[one][0]:
				others.append(other)
				queue.append(other)
		bindings[one][slot] = value
		_apply(one)
	bindings_changed.emit()
	return others


func _apply(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	Input.action_release(action)  # the old key may still be down
	InputMap.action_erase_events(action)
	InputMap.action_set_deadzone(action, 0.1 if bindings[action][Slot.PAD] in ["axis:4+", "axis:5+"] else 0.2)
	for text: String in bindings[action]:
		var event := event_of(text)
		if event:
			InputMap.action_add_event(action, event)


## What differs from the defaults, for the settings file.
func to_dict() -> Dictionary:
	var changed := {}
	for action: String in ACTIONS:
		if bindings[action] != [default_of(action, Slot.KEYBOARD), default_of(action, Slot.PAD)]:
			changed[action] = bindings[action].duplicate()
	return changed


## Entries that make no sense are ignored.
func from_dict(data: Dictionary) -> void:
	for action: Variant in data:
		if action is not String or not ACTIONS.has(action) or action in FIXED or data[action] is not Array or data[action].size() != 2:
			continue
		for slot: Slot in [Slot.KEYBOARD, Slot.PAD]:
			var text: Variant = data[action][slot]
			if text is String and text not in RESERVED and (text == "" or fits(text, slot)):
				bindings[action][slot] = text
		_apply(action)
	bindings_changed.emit()


func fits(text: String, slot: Slot) -> bool:
	var event := event_of(text)
	return event != null and (event is InputEventJoypadButton or event is InputEventJoypadMotion) == (slot == Slot.PAD)


## The event a binding stands for, for any keyboard, mouse or gamepad; null when there is none.
static func event_of(text: String) -> InputEvent:
	var number := text.get_slice(":", 1)
	var event: InputEvent = null
	if AXES.has(text):
		event = InputEventJoypadMotion.new()
		event.axis = int(number[0])
		event.axis_value = -1.0 if number.ends_with("-") else 1.0
	elif not number.is_valid_int() or int(number) < 0:
		return null
	elif text.begins_with("key:") and int(number) > 0 and OS.get_keycode_string(int(number)) != "":
		event = InputEventKey.new()
		event.physical_keycode = int(number)
	elif text.begins_with("mouse:") and MOUSE.has(int(number)):
		event = InputEventMouseButton.new()
		event.button_index = int(number)
	elif text.begins_with("button:") and int(number) < JOY_BUTTON_SDL_MAX:
		event = InputEventJoypadButton.new()
		event.button_index = int(number)
	if event:
		event.device = -1
	return event


## The binding for something the player has just pressed; "" when it cannot be used.
static func text_of(event: InputEvent) -> String:
	var text := ""
	if event is InputEventKey and event.pressed and not event.echo:
		text = "key:%d" % (event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode)
	elif event is InputEventMouseButton and event.pressed:
		text = "mouse:%d" % event.button_index
	elif event is InputEventJoypadButton and event.pressed:
		text = "button:%d" % event.button_index
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.6:
		text = "axis:%d%s" % [event.axis, "+" if event.axis_value > 0.0 else "-"]
	return text if event_of(text) else ""


# --- Names for the screen ---------------------------------------------------

func binding_name(text: String) -> String:
	var event := event_of(text)
	if event is InputEventKey:
		var code: Key = event.physical_keycode
		if DisplayServer.get_name() != "headless":  # what is printed on this player's keyboard
			var printed := DisplayServer.keyboard_get_label_from_physical(code)
			code = printed if printed != KEY_NONE else code
		var label := OS.get_keycode_string(code)
		return "Esc" if label == "Escape" else label
	if event is InputEventMouseButton:
		return MOUSE[event.button_index]
	var sony := _is_playstation()
	if event is InputEventJoypadButton:
		var names := PLAYSTATION if sony else XBOX
		return names[event.button_index] if event.button_index < names.size() else "Button %d" % event.button_index
	if event is InputEventJoypadMotion:
		return ["L2", "R2"][event.axis - 4] if sony and event.axis >= 4 else AXES[text]
	return "-"


## The key or button of an action on the device in use.
func hint(action: String) -> String:
	return binding_name(bindings[action][Slot.PAD if pad_active else Slot.KEYBOARD])


## The same for actions that belong together: "WASD", "W/S", "Left stick", "Mouse wheel".
func hints(actions: Array) -> String:
	var names := actions.map(hint)
	if names.size() == 1:
		return names[0]
	for whole: Array in [["Left stick", "Left stick "], ["Right stick", "Right stick "], ["Mouse wheel", "Wheel "], ["D-pad", "D-pad "]]:
		if names.all(func(one: String) -> bool: return one.begins_with(whole[1])):
			return whole[0]
	if names.size() > 2 and names.all(func(one: String) -> bool: return one.length() == 1):
		return "".join(names)
	return "/".join(names)


func _is_playstation() -> bool:
	if _pad < 0:
		return false
	var model := Input.get_joy_name(_pad).to_lower()
	return ["ps3", "ps4", "ps5", "playstation", "dualshock", "dualsense"].any(func(word: String) -> bool: return word in model)
