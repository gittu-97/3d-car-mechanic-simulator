class_name ItemModels
extends RefCounted
## Models of the things a player holds, photographed or procedural. The grip is at the origin and the
## working end points to -Z.


static func create(item: InventoryItem) -> Node3D:
	match item.kind:
		InventoryItem.Kind.TOOL:
			return _tool(item.id)
		InventoryItem.Kind.PART:
			return _part(item.id)
		InventoryItem.Kind.FLUID:
			return _container(item.id)
		InventoryItem.Kind.SUPPLY:
			return _supply(item.id)
	return _box(InventoryItem.name_of(item.kind, item.id), Color(0.75, 0.55, 0.15), Vector3(0.1, 0.07, 0.07))


## The space a new model takes up, in its own coordinates.
static func bounds(model: Node3D) -> AABB:
	var whole := AABB()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var place := Transform3D.IDENTITY
		var node: Node3D = mesh
		while node != model:
			place = node.transform * place
			node = node.get_parent()
		var box := place * mesh.get_aabb()
		whole = box if whole.size == Vector3.ZERO else whole.merge(box)
	return whole


static func _steel() -> StandardMaterial3D:
	return MeshBuilder.material(Color(0.62, 0.63, 0.66), 0.3, 0.85)


static func _rubber(color := Color(0.05, 0.05, 0.055)) -> StandardMaterial3D:
	return MeshBuilder.material(color, 0.85)


## A photographed model with its upper end pointing forward (-Z); `grip` is the height held.
static func _model(name: StringName, grip: float, size := 1.0, turn := Basis.IDENTITY) -> Node3D:
	var root := Node3D.new()
	var basis := Basis(Vector3.RIGHT, -PI * 0.5) * turn
	Props.lay(root, name, Transform3D(basis.scaled(Vector3.ONE * size), Vector3(0, 0, grip * size)))
	return root


static func _tool(id: StringName) -> Node3D:
	match id:
		&"screwdriver":
			return _model(&"screwdriver", 0.05, 1.15)
		&"socket_set":
			return _model(&"ratchet", 0.07)
		&"multimeter":
			var meter := _model(&"multimeter", 0.12, 0.7)
			meter.get_child(0).position.y = -0.028
			return meter
		&"wrench":
			var spanner := Node3D.new()
			Props.lay(spanner, &"wrench", Transform3D(Basis.from_scale(Vector3.ONE * 0.8), Vector3(0, -0.009, -0.075)))
			return spanner
	var root := Node3D.new()
	var metal := MeshBuilder.new()
	var grip := MeshBuilder.new()
	var grip_color := Color(0.7, 0.08, 0.05)
	match id:
		&"tire_iron":
			metal.cylinder(Vector3(0, 0, -0.06), Vector3.BACK, 0.009, 0.36, 10)
			metal.cylinder(Vector3(0, 0, -0.06), Vector3.RIGHT, 0.009, 0.36, 10)
			metal.cylinder(Vector3(0, 0, -0.25), Vector3.BACK, 0.016, 0.035, 12)
		&"jack":
			root.free()
			var folded := jack(0.12)
			folded.scale = Vector3.ONE * 0.7
			return folded
		&"drain_pan":
			grip.lathe(PackedVector2Array([Vector2(0, -0.04), Vector2(0.15, -0.04), Vector2(0.18, 0.03), Vector2(0.17, 0.03), Vector2(0.14, -0.03), Vector2(0, -0.03)]), Vector3(0, -0.02, -0.12), Vector3.UP, 24)
			grip_color = Color(0.08, 0.08, 0.09)
		&"funnel":
			grip.lathe(PackedVector2Array([Vector2(0.008, -0.12), Vector2(0.01, -0.03), Vector2(0.06, 0.04), Vector2(0.062, 0.06)]), Vector3(0, 0, -0.05), Vector3.UP, 20)
			grip_color = Color(0.85, 0.35, 0.05)
		_:  # scanner and repair kit
			root.free()
			return _box(ItemCatalog.TOOLS[id], Color(0.12, 0.3, 0.55) if id == &"scanner" else Color(0.6, 0.1, 0.08), Vector3(0.1, 0.035, 0.16))
	if not metal.is_empty():
		metal.instance(_steel(), root)
	if not grip.is_empty():
		grip.instance(_rubber(grip_color), root)
	return root


## Pulled out of the engine to read the oil level.
static func dipstick() -> Node3D:
	var root := Node3D.new()
	var ring := MeshBuilder.new()
	ring.tube(PackedVector3Array([Vector3(0, 0, -0.03), Vector3(-0.02, 0, 0), Vector3(0, 0, 0.03), Vector3(0.02, 0, 0), Vector3(0, 0, -0.03)]), 0.006)
	ring.instance(MeshBuilder.material(Color(0.95, 0.75, 0.05), 0.5), root)
	var blade := MeshBuilder.new()
	blade.box(Vector3(0, 0, -0.17), Vector3(0.007, 0.002, 0.28))
	blade.instance(_steel(), root)
	var oil := MeshBuilder.new()
	oil.box(Vector3(0, 0, -0.285), Vector3(0.0085, 0.0035, 0.05))
	oil.instance(MeshBuilder.material(Color(0.12, 0.07, 0.02), 0.15), root)
	return root


## Scissor jack standing on the ground at the origin.
static func jack(height: float) -> Node3D:
	var root := Node3D.new()
	var frame := MeshBuilder.new()
	frame.box(Vector3(0, 0.012, 0), Vector3(0.12, 0.024, 0.2))
	frame.box(Vector3(0, height - 0.012, 0), Vector3(0.07, 0.024, 0.1))
	var reach := sqrt(maxf(0.05 - pow(height * 0.45, 2.0), 0.004))
	for end: float in [-1.0, 1.0]:
		frame.tube(PackedVector3Array([Vector3(0, 0.02, 0), Vector3(0, height * 0.5, end * reach), Vector3(0, height - 0.02, 0)]), 0.015, 6)
	frame.instance(MeshBuilder.material(Color(0.65, 0.1, 0.06), 0.5, 0.3), root)
	var screw := MeshBuilder.new()
	screw.cylinder(Vector3(0, height * 0.5, 0), Vector3.BACK, 0.009, reach * 2.0 + 0.1, 8)
	screw.instance(_steel(), root)
	return root


static func _part(id: StringName) -> Node3D:
	var root := Node3D.new()
	var body := MeshBuilder.new()
	var color := Color(0.42, 0.43, 0.45)
	var metallic := 0.7
	match id:
		&"tire_fl":
			var r := 0.29
			body.lathe(PackedVector2Array([Vector2(r * 0.62, -0.07), Vector2(r * 0.95, -0.078), Vector2(r, -0.05), Vector2(r, 0.05), Vector2(r * 0.95, 0.078), Vector2(r * 0.62, 0.07)]),
					Vector3(0, -0.12, -0.12), Vector3.BACK, 32)
			var rim := MeshBuilder.new()
			rim.cylinder(Vector3(0, -0.12, -0.12), Vector3.BACK, r * 0.62, 0.1, 24)
			rim.instance(_steel(), root)
			color = Color(0.045, 0.045, 0.05)
			metallic = 0.0
		&"battery":
			body.box(Vector3(0, -0.04, -0.1), Vector3(0.22, 0.16, 0.16))
			color = Color(0.07, 0.07, 0.08)
			metallic = 0.0
		&"brake_discs_front", &"brake_discs_rear":
			body.cylinder(Vector3(0, 0, -0.12), Vector3(0.3, 1, 0.2), 0.15, 0.02, 28)
			body.cylinder(Vector3(0, 0.012, -0.12), Vector3(0.3, 1, 0.2), 0.06, 0.04, 20)
		&"oil_filter":
			body.cylinder(Vector3(0, 0, -0.06), Vector3.UP, 0.042, 0.1, 16)
			color = Color(0.85, 0.4, 0.05)
			metallic = 0.1
		&"air_filter":
			body.cylinder(Vector3(0, 0, -0.1), Vector3.UP, 0.12, 0.06, 24)
			color = Color(0.75, 0.7, 0.55)
			metallic = 0.0
		&"spark_plugs":
			for i in 4:
				body.cylinder(Vector3(-0.036 + i * 0.024, 0, -0.05), Vector3.BACK, 0.007, 0.07, 8)
		_:
			root.free()
			return _box(ComponentCatalog.PARTS[id][0], Color(0.5, 0.38, 0.24), Vector3(0.2, 0.13, 0.16))
	body.instance(MeshBuilder.material(color, 0.5, metallic), root)
	return root


static func _supply(id: StringName) -> Node3D:
	match id:
		&"baseball_bat":
			return _model(id, 0.12)
		&"crowbar":
			return _model(id, 0.1)
		&"pistol":
			var gun := Node3D.new()
			Props.lay(gun, id, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, -0.06, -0.06)))
			return gun
	var root := Node3D.new()
	var form: StringName = ItemCatalog.SUPPLIES[id][1]
	if form != &"":
		var size := 0.6 if id == &"medkit" or id == ItemCatalog.AMMO else 1.0
		var tall := Props.mesh(form).get_aabb().size.y * size
		Props.put(root, form, Vector3(0, -tall * 0.5, -0.04), PI if id == &"flashlight" or id == &"medkit" else 0.0, size)
		return root
	var body := MeshBuilder.new()
	if id == &"water_bottle":
		body.lathe(PackedVector2Array([Vector2(0, -0.1), Vector2(0.031, -0.1), Vector2(0.033, -0.09), Vector2(0.031, -0.02), Vector2(0.033, 0.045), Vector2(0.013, 0.085), Vector2(0.013, 0.1)]), Vector3(0, 0, -0.04), Vector3.UP, 20)
		body.instance(MeshBuilder.material(Color(0.62, 0.8, 0.9, 0.55), 0.08), root)
		var cap := MeshBuilder.new()
		cap.cylinder(Vector3(0, 0.106, -0.04), Vector3.UP, 0.015, 0.018, 16)
		cap.lathe(PackedVector2Array([Vector2(0.0335, -0.045), Vector2(0.0335, 0.02)]), Vector3(0, 0, -0.04), Vector3.UP, 20)
		cap.instance(MeshBuilder.material(Color(0.1, 0.3, 0.65), 0.45), root)
		return root
	var paint := Color(0.62, 0.07, 0.06) if id == &"soda" else Color(0.08, 0.32, 0.16)
	body.lathe(PackedVector2Array([Vector2(0.027, -0.06), Vector2(0.033, -0.052), Vector2(0.033, 0.046), Vector2(0.027, 0.058)]), Vector3(0, 0, -0.04), Vector3.UP, 24)
	body.instance(MeshBuilder.material(paint, 0.32, 0.55), root)
	var lids := MeshBuilder.new()
	for y: float in [-0.058, 0.057]:
		lids.cylinder(Vector3(0, y, -0.04), Vector3.UP, 0.0265, 0.004, 24)
	lids.instance(_steel(), root)
	return root


static func _container(id: StringName) -> Node3D:
	if id == &"water":
		var jug := Node3D.new()
		Props.put(jug, &"water_jug", Vector3(0, -0.36, 0.0), PI * 0.5, 1.4)
		return jug
	if id == ItemCatalog.NOZZLE:
		return _nozzle()
	if id == &"fuel":
		var can := Node3D.new()
		Props.put(can, &"jerrycan", Vector3(0, -0.31, -0.02), -PI * 0.5, 0.68)
		_label(can, ItemCatalog.FLUIDS[id][0], Vector3(0.062, -0.17, -0.02), 0.0003, 0.0)
		(can.get_child(-1) as Node3D).rotation = Vector3(0, PI * 0.5, 0)
		return can
	var root := Node3D.new()
	var colors := {
		&"oil_10w40": Color(0.1, 0.12, 0.14), &"oil_5w30": Color(0.55, 0.45, 0.1), &"coolant": Color(0.1, 0.45, 0.25),
		&"brake_fluid": Color(0.7, 0.65, 0.4), &"transmission_fluid": Color(0.5, 0.08, 0.08),
		&"washer_fluid": Color(0.15, 0.4, 0.75),
	}
	var body := MeshBuilder.new()
	body.box(Vector3(0, -0.06, -0.08), Vector3(0.09, 0.2, 0.15))
	body.box(Vector3(0, 0.055, -0.03), Vector3(0.02, 0.02, 0.1))
	body.instance(MeshBuilder.material(colors[id], 0.45), root)
	var cap := MeshBuilder.new()
	cap.cylinder(Vector3(0, 0.055, -0.13), Vector3.UP, 0.016, 0.035, 12)
	cap.instance(_rubber(), root)
	_label(root, ItemCatalog.FLUIDS[id][0], Vector3(0, -0.06, -0.003), 0.00022, 0.0)
	return root


static func _nozzle() -> Node3D:
	var root := Node3D.new()
	var body := MeshBuilder.new()
	body.box(Vector3(0, 0, -0.03), Vector3(0.035, 0.05, 0.16))
	body.tube(PackedVector3Array([Vector3(0, -0.02, 0.03), Vector3(0, -0.07, 0.0), Vector3(0, -0.07, -0.09)]), 0.008, 6)
	body.tube(PackedVector3Array([Vector3(0, 0, 0.05), Vector3(0.03, -0.05, 0.16), Vector3(0.1, -0.3, 0.25)]), 0.016)
	body.instance(_rubber(), root)
	var spout := MeshBuilder.new()
	spout.tube(PackedVector3Array([Vector3(0, 0, -0.1), Vector3(0, 0, -0.17), Vector3(0, -0.05, -0.23)]), 0.012)
	spout.instance(_steel(), root)
	return root


static func _box(text: String, color: Color, size: Vector3) -> Node3D:
	var root := Node3D.new()
	var body := MeshBuilder.new()
	body.box(Vector3(0, 0, -size.z * 0.5), size)
	body.instance(MeshBuilder.material(color, 0.8), root)
	_label(root, text, Vector3(0, size.y * 0.5 + 0.001, -size.z * 0.5), size.x * 0.0022, -PI * 0.5)
	return root


static func _label(parent: Node3D, text: String, at: Vector3, pixel: float, tilt: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 40
	label.pixel_size = pixel
	label.width = 380
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.outline_size = 6
	label.outline_modulate = Color(0, 0, 0, 0.6)
	label.position = at
	label.rotation.x = tilt
	parent.add_child(label)
