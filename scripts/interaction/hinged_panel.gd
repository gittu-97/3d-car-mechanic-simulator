class_name HingedPanel
extends Node3D
## A part that swings open around its own origin: door, hood or trunk lid.

signal moved(opening: bool)

var label := "Panel"
var open_rotation := Vector3.ZERO  ## radians, relative to the closed pose
var duration := 0.5
var is_open := false
var grips: Array[Vector3] = []  ## where hands take hold, local
var _tween: Tween


func setup(p_label: String, p_open_rotation: Vector3, area_size: Vector3, area_center: Vector3) -> void:
	label = p_label
	open_rotation = p_open_rotation
	var area := Interactable.create_box(area_size, area_center, _prompt)
	area.interacted.connect(func(_player: Node) -> void: set_open(not is_open))
	area.get_action = func() -> StringName:
		return StringName(("close_" if is_open else "open_") + ("door" if label == "door" else "lid"))
	add_child(area)


func set_open(value: bool) -> void:
	if value == is_open:
		return
	is_open = value
	moved.emit(value)
	if _tween:
		_tween.kill()
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.tween_property(self, "rotation", open_rotation if value else Vector3.ZERO, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if value else Tween.EASE_IN)


func _prompt() -> String:
	return ("Close %s" if is_open else "Open %s") % label
