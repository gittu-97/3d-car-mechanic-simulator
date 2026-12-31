class_name Building
extends Node3D
## Base for procedural buildings: boxes that are visible and solid at the same time.
## The front faces +Z.

var _body: StaticBody3D


func _make_body() -> void:
	_body = StaticBody3D.new()
	_body.collision_layer = Layers.WORLD
	_body.set_meta(&"surface", SurfaceMap.Kind.CONCRETE)
	add_child(_body)


func _solid(builder: MeshBuilder, center: Vector3, size: Vector3) -> void:
	builder.box(center, size)
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	node.shape = shape
	node.position = center
	_body.add_child(node)


func _sign(text: String, at: Vector3, height: float, color := Color.WHITE) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = Signage.print_font()
	label.font_size = 96
	label.pixel_size = height / 96.0
	label.modulate = color
	label.outline_size = 0
	label.position = at
	add_child(label)
	return label
