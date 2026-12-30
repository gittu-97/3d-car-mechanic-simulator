class_name PartGuide
extends Node3D
## An arrow on the car that shows where a chosen part is and what to do next to get to it.
## It moves on with every step and disappears when the part is fitted or repaired.

const SIGHT := 14.0  ## m, further away the arrow is hidden

var id := &""  ## part shown now, empty = none
var _arrow: MeshInstance3D
var _label: Label3D
var _time := 0.0
@onready var _service: VehicleService = get_parent()


func _ready() -> void:
	top_level = true
	var cone := CylinderMesh.new()
	cone.top_radius = 0.045
	cone.bottom_radius = 0.0
	cone.height = 0.12
	cone.radial_segments = 16
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.72, 0.12)
	mat.no_depth_test = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA  # drawn after the car
	mat.render_priority = 10
	cone.material = mat
	_arrow = MeshInstance3D.new()
	_arrow.mesh = cone
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_arrow)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.0011
	_label.font_size = 28
	_label.outline_size = 10
	_label.render_priority = 11
	_label.outline_render_priority = 10
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(_label)
	hide()
	_service.part_fitted.connect(_on_done)
	_service.part_repaired.connect(_on_done)


func start(part_id: StringName) -> void:
	id = part_id
	_refresh()


func stop() -> void:
	id = &""
	hide()


func text() -> String:
	return _label.text if visible else ""


func _on_done(part_id: StringName) -> void:
	if part_id == id:
		stop()


func _process(dt: float) -> void:
	if id != &"":
		_time += dt
		_refresh()


func _refresh() -> void:
	var camera := get_viewport().get_camera_3d()
	var from := camera.global_position if camera else _service.global_position
	visible = not _service.is_occupied() and from.distance_to(_service.global_position) < SIGHT
	if not visible:
		return
	var next := _service.next_step(id, from)
	global_position = next.at
	var grow := clampf(from.distance_to(next.at) * 0.6, 1.0, 5.0)  # stays visible across the garage
	_arrow.scale = Vector3.ONE * grow
	_arrow.position.y = (0.12 + 0.02 * sin(_time * 5.0)) * grow
	_label.position.y = 0.22 * grow
	_label.text = "%s\n%s" % [_service.part_name(id), next.text]
