class_name Inventory
extends RefCounted
## What the player carries, and which item is in their hands.

signal changed

var items: Array[InventoryItem] = []
var held: InventoryItem = null  ## null = empty hands


func add(item: InventoryItem) -> void:
	items.append(item)
	changed.emit()


func remove(item: InventoryItem) -> void:
	items.erase(item)
	if held == item:
		held = null
	changed.emit()


func hold(item: InventoryItem) -> void:
	held = item if item in items else null
	changed.emit()


## Best match: for parts the healthiest one, for fluids the fullest container.
func find(kind: InventoryItem.Kind, id: StringName) -> InventoryItem:
	var best: InventoryItem = null
	for item in items:
		if item.is_a(kind, id) and (best == null or item.health() > best.health() or item.litres > best.litres):
			best = item
	return best


func has_tool(id: StringName) -> bool:
	return find(InventoryItem.Kind.TOOL, id) != null


func holds(kind: InventoryItem.Kind, id: StringName) -> bool:
	return held != null and held.is_a(kind, id)


func hold_by_id(kind: InventoryItem.Kind, id: StringName) -> bool:
	var item := find(kind, id)
	if item:
		hold(item)
	return item != null


## Mouse wheel: steps through everything carried, with empty hands as one stop.
func cycle(direction: int) -> void:
	var index := wrapi((items.find(held) if held else -1) + 1 + direction, 0, items.size() + 1)
	hold(null if index == 0 else items[index - 1])


func to_array() -> Array:
	return items.filter(func(item: InventoryItem) -> bool: return not item.is_borrowed()).map(func(item: InventoryItem) -> Dictionary: return item.to_dict())


func from_array(data: Array) -> void:
	items.clear()
	held = null
	for entry: Variant in data:
		var item := InventoryItem.from_dict(entry) if entry is Dictionary else null
		if item:
			items.append(item)
	changed.emit()
