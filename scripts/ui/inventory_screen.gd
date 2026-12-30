class_name InventoryScreen
extends GameScreen
## What the player carries and, at the garage shelves, what is stored there.

var at_storage := false
var _carried: Inventory
var _storage: Inventory
var _left: VBoxContainer
var _right_column: VBoxContainer
var _right: VBoxContainer


func setup(carried: Inventory, storage: Inventory) -> void:
	_carried = carried
	_storage = storage


func _ready() -> void:
	super()
	close_action = "inventory"
	var left_column := VBoxContainer.new()
	_body.add_child(left_column)
	_text(left_column, "Carried", 19)
	_left = _list(left_column, 440, 450)
	_right_column = VBoxContainer.new()
	_body.add_child(_right_column)
	_text(_right_column, "On the shelves", 19)
	_right = _list(_right_column, 480, 442)
	_carried.changed.connect(_refresh)
	_storage.changed.connect(_refresh)


func show_carried() -> void:
	at_storage = false
	_open_with("Inventory", "Choose an item to take it in your hands. Tools and parts are sold on Main Street.")


func show_storage() -> void:
	at_storage = true
	_open_with("Garage storage", "Things you put away stay here. New parts and tools come from the parts shop.")


func _open_with(title: String, subtitle: String) -> void:
	_title.text = title
	_subtitle.text = subtitle
	_right_column.visible = at_storage
	open()
	_refresh()


func _refresh() -> void:
	if not visible:
		return
	_clear(_left)
	_row(_left, "Empty hands", _carried.hold.bind(null), _carried.held == null)
	for item in _carried.items:
		var row := _row(_left, item.label(), _carried.hold.bind(item), _carried.held == item)
		if at_storage:
			_button(row, "Put away", put_away.bind(item))
	if not at_storage:
		return
	_clear(_right)
	if _storage.items.is_empty():
		_text(_right, "The shelves are empty.", 15, Color(0.7, 0.75, 0.8))
		return
	_button(_right, "Take everything", take_all)
	for item in _storage.items:
		_button(_right, "Take  " + item.label(), take_stored.bind(item)).alignment = HORIZONTAL_ALIGNMENT_LEFT


func _row(parent: Control, text: String, action: Callable, selected: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var button := _button(row, text, action, selected)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row


func take_all() -> void:
	for item: InventoryItem in _storage.items.duplicate():
		take_stored(item)


func take_stored(item: InventoryItem) -> void:
	_storage.remove(item)
	_carried.add(item)


func put_away(item: InventoryItem) -> void:
	if item.is_borrowed():
		return
	_carried.remove(item)
	_storage.add(item)
