class_name MenuFocus
extends Node
## Makes a menu usable with a gamepad: something always has the focus, also after the menu
## has rebuilt its buttons, and the look stick scrolls lists.

const SCROLL_RATE := 1100.0  ## pixels per second

var _menu: CanvasLayer
var _first: Control  ## the focus starts in here when it has a button
var _last := Vector2.INF  ## middle of the control that had the focus
var _settling := 0


func _init(menu: CanvasLayer, first: Control = null) -> void:
	_menu = menu
	_first = first
	process_mode = Node.PROCESS_MODE_ALWAYS
	menu.visibility_changed.connect(func() -> void: _last = Vector2.INF)


## Questions and drop-down lists close themselves with Esc only, so this adds B.
static func close_by_pad(window: Window) -> void:
	window.window_input.connect(func(event: InputEvent) -> void:
		if event is InputEventJoypadButton and GameInput.began(event, "ui_cancel"):
			window.hide())


func _process(dt: float) -> void:
	if not _menu.visible or not GameInput.pad_active or not get_viewport().get_embedded_subwindows().is_empty():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused and _menu.is_ancestor_of(focused):
		_last = focused.get_global_rect().get_center()
		_settling = 0
		_scroll(focused, dt)
		return
	_settling += 1
	if _settling > 2:  # new buttons get their places with the next frame
		var next := _choose()
		if next:
			next.grab_focus()


## Where the focus was before, otherwise the first control that can be used.
func _choose() -> Control:
	var all: Array[Control] = []
	for node: Control in _menu.find_children("*", "Control", true, false):
		if node.focus_mode == Control.FOCUS_ALL and node.is_visible_in_tree():
			all.append(node)
	if all.is_empty():
		return null
	if _last.is_finite():
		var nearest := all[0]
		for one in all:
			if _way(one) < _way(nearest):
				nearest = one
		return nearest
	var usable := all.filter(func(one: Control) -> bool: return not (one is BaseButton and one.disabled))
	for one: Control in usable:
		if _first == null or _first.is_ancestor_of(one):
			return one
	return all[0]


func _way(one: Control) -> float:
	return one.get_global_rect().get_center().distance_to(_last)


## The list with the focus follows it anyway, so the stick moves the other ones first.
func _scroll(focused: Control, dt: float) -> void:
	var speed := Input.get_axis("look_up", "look_down")
	if speed == 0.0:
		return
	var long := _menu.find_children("*", "ScrollContainer", true, false).filter(func(list: ScrollContainer) -> bool:
		return list.is_visible_in_tree() and list.get_v_scroll_bar().max_value > list.size.y + 1.0)
	var others := long.filter(func(list: ScrollContainer) -> bool: return not list.is_ancestor_of(focused))
	for list: ScrollContainer in (others if not others.is_empty() else long):
		list.scroll_vertical += roundi(speed * SCROLL_RATE * dt)
