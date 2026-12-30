class_name Interactable
extends Area3D
## Anything the player can look at and use with the interact key, instantly or by holding it.

signal interacted(player: Node)

## Returns the verb shown after "Press E to"; an empty string hides the prompt.
var get_prompt: Callable
## Optional. Returns a line shown above the prompt, e.g. the state of the part.
var get_detail: Callable
## Optional. Returns why it cannot be used right now, or an empty string.
var get_blocked: Callable
## Optional. Returns the seconds the key has to be held; 0 means instantly.
var get_hold: Callable
## Optional. Called with dt while the key is held, returns progress 0..1 or -1 to stop.
var on_hold: Callable
## Optional. Returns [InventoryItem.Kind, id] of the item needed, or an empty array.
var get_needed: Callable
## Optional. Returns the ActionCatalog id of what the character does to use it.
var get_action: Callable
var rank := 0  ## small targets beat the big panel they sit on
var focus := Vector3.ZERO  ## local centre, used to choose between close targets


static func create_box(size: Vector3, center: Vector3, prompt: Callable) -> Interactable:
	var area := Interactable.new()
	area.get_prompt = prompt
	area.focus = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	area.add_child(shape)
	return area


func _init() -> void:
	collision_layer = Layers.INTERACT
	collision_mask = 0
	monitoring = false


func prompt() -> String:
	return get_prompt.call() if get_prompt.is_valid() else ""


func detail() -> String:
	return get_detail.call() if get_detail.is_valid() else ""


func blocked() -> String:
	return get_blocked.call() if get_blocked.is_valid() else ""


func hold_seconds() -> float:
	return get_hold.call() if get_hold.is_valid() else 0.0


func is_held_type() -> bool:
	return on_hold.is_valid() or hold_seconds() > 0.0


func needed() -> Array:
	return get_needed.call() if get_needed.is_valid() else []


func action() -> StringName:
	return get_action.call() if get_action.is_valid() else &"interact"


func interact(player: Node) -> void:
	interacted.emit(player)
