class_name SculptedModel
extends BodyModel
## A car whose body, glass, lamps, seats and wheels come from a modelled kit (CarKit), while everything
## that is repaired or read - engine bay, brakes, underside, instruments - is still built by BodyModel.
## VehicleConfig names the kit; subclasses say where the engine bay, the gauges and the driver go.

var kit: CarKit
var gauges := Transform3D.IDENTITY  ## middle of the instrument cluster, facing the driver, scaled
var cluster_plate := true  ## a dark plate behind the gauges
var dial_places: Array[float] = [0.062, -0.153, 0.153]  ## x of the big gauges, of the thermometer and of the fuel gauge
var small_dials_down := 0.0
var eye_from_wheel := Vector3(0, 0.3, 0.41)  ## the driver's eyes, seen from the steering wheel
var trunk_swing := Vector3(deg_to_rad(-68), 0, 0)
var trunk_hinge_side := 0.0  ## -1 = a back door hinged on the left
var plate_on_trunk := false
var plates: Dictionary[bool, Vector3] = {}  ## places of the front (true) and rear plate, where the model's own are no good
var bay_half := 0.55  ## the engine bay's inner walls
var glass_on_trunk := false  ## the rear window opens with the lid
var _own: Dictionary = {}  ## materials of this car only, by surface name


func _shape() -> void:
	kit = CarKit.of(_config.kit)
	nose_z = kit.low.z + 0.08
	tail_z = kit.low.z + kit.size.z - 0.08
	cowl_z = kit.box(&"hood").end.z
	door_end_z = kit.box(&"door_left").end.z
	deck_z = kit.box(&"trunk").position.z
	roof_y = kit.low.y + kit.size.y - 0.03
	var body := kit.box(&"body")
	half_width = body.size.x * 0.5
	fuel_at.x = 0.79
	inner_wings = false


## One piece of the kit, placed so that `pivot` becomes the origin of `parent`.
func _piece(id: StringName, parent: Node3D, pivot := Vector3.ZERO, title := "", own := _own) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title if title else String(id).to_pascal_case()
	node.mesh = kit.pieces[id]
	node.position = -pivot
	CarMaterials.dress(node, own)
	parent.add_child(node)
	return node


func _middle(id: StringName) -> Vector3:
	return kit.box(id).get_center()


func _build_sides() -> void:
	_own = {&"paint": _paint, &"jamb": _paint}
	_piece(&"body", self, Vector3.ZERO, "BodySides")


# --- Lamps and bumpers --------------------------------------------------------

func _build_fascias() -> void:
	for front: bool in [true, false]:
		var id := &"front_bumper" if front else &"rear_bumper"
		var bumper := _piece(id, self, Vector3.ZERO, "FrontBumper" if front else "RearBumper")
		var box := kit.box(id)
		var nodes: Array = [bumper]
		register(id, nodes, self, Vector3(0, box.get_center().y, box.position.z + 0.05 if front else box.end.z - 0.05), Vector3(1.1, 0.18, 0.2))
	tail_material = CarMaterials.lamp(Color(0.9, 0.03, 0.02), 0.0, kit.pieces.has(&"brake"))
	brake_material = CarMaterials.lamp(Color(1.0, 0.04, 0.02), 0.0)
	reverse_material = CarMaterials.lamp(Color(0.9, 0.9, 0.88), 0.0)
	var blinkers := []
	for side: float in [-1.0, 1.0]:
		var word := "left" if side < 0.0 else "right"
		var bulb := CarMaterials.lamp(Color(1.0, 0.95, 0.82), 0.0)
		headlight_materials.append(bulb)
		var id := StringName("head_" + word)
		var lamp := _piece(id, self, Vector3.ZERO, "Headlight", {&"lens": bulb})
		var nodes: Array = [lamp]
		var cover := StringName("head_lens_" + word)
		if kit.pieces.has(cover):
			nodes.append(_piece(cover, self, Vector3.ZERO, "HeadlightCover"))
		var at := _middle(id)
		at.z = kit.box(id).position.z
		register(StringName("headlight_" + word), nodes, self, at, Vector3(0.24, 0.18, 0.16))
		var amber := CarMaterials.lamp(Color(1.0, 0.45, 0.03), 0.0)
		indicator_materials.append(amber)
		blinkers.append(_piece(StringName("blinker_" + word), self, Vector3.ZERO, "Indicators", {&"lens": amber}))
		var beam := SpotLight3D.new()
		beam.position = at + Vector3(0, 0, -0.1)
		beam.rotation.x = deg_to_rad(-3.5)
		beam.spot_range = 45.0
		beam.spot_angle = 32.0
		beam.light_energy = 9.0
		beam.light_color = Color(1.0, 0.93, 0.8)
		beam.visible = false
		add_child(beam)
		headlight_lamps.append(beam)
	var corner := kit.box(&"blinker_left")
	register(&"indicators", blinkers, self, Vector3(corner.position.x + 0.05, _middle(&"head_left").y, corner.position.z + 0.02), Vector3(0.14, 0.17, 0.14))
	var rear := kit.box(&"tail")
	register(&"tail_lights", [_piece(&"tail", self, Vector3.ZERO, "TailLights", {&"lens": tail_material}),
			_piece(&"brake", self, Vector3.ZERO, "BrakeLights", {&"lens": brake_material}),
			_piece(&"reverse", self, Vector3.ZERO, "ReverseLights", {&"lens": reverse_material})],
			self, Vector3(rear.position.x + 0.14, rear.get_center().y, rear.end.z), Vector3(0.28, 0.22, 0.16))


## Number plates with the car's own number.
func _build_plates() -> void:
	for front: bool in [true, false]:
		var holder: Node3D = self
		var mark := kit.marks[&"plate_front" if front else &"plate_rear"]
		var place := Transform3D(Basis(Vector3.UP, PI if front else 0.0), plates.get(front, mark.at + Vector3(0, 0, -0.004 if front else 0.004)))
		if front:
			holder = part_nodes[&"front_bumper"][0]
		elif plate_on_trunk:
			holder = panels[&"trunk"]
		var plate := MeshBuilder.new()
		plate.rounded(Vector3.ZERO, Vector3(0.36, 0.115, 0.008), 0.003, Basis.IDENTITY, 2)
		var node := plate.instance(MeshBuilder.material(Color(0.85, 0.85, 0.8), 0.45), holder, "Plate")
		node.transform = place.scaled_local(Vector3.ONE * minf(1.0, mark.size.x / 0.36))
		if holder != self:
			node.position -= holder.position
		var text := Label3D.new()
		text.text = _config.plate
		text.font_size = 64
		text.pixel_size = 0.00112
		text.modulate = Color(0.05, 0.05, 0.08)
		text.outline_size = 0
		text.position.z = 0.006
		node.add_child(text)


# --- Hood, trunk, doors -------------------------------------------------------

func _build_lids() -> void:
	for id: StringName in [&"hood", &"trunk"]:
		var is_hood := id == &"hood"
		var box := kit.box(id)
		var lid := HingedPanel.new()
		lid.name = "Hood" if is_hood else "Trunk"
		lid.position = Vector3(0, box.end.y - 0.02, box.end.z - 0.01 if is_hood else box.position.z + 0.01)
		if not is_hood and trunk_hinge_side != 0.0:
			lid.position = Vector3(box.position.x + 0.01 if trunk_hinge_side < 0.0 else box.end.x - 0.01, box.get_center().y, box.get_center().z)
		add_child(lid)
		var area := box.size + Vector3(0.02, 0.1, 0.06)
		lid.setup("hood" if is_hood else "trunk", Vector3(deg_to_rad(56), 0, 0) if is_hood else trunk_swing, area, box.get_center() - lid.position)
		var edge := Vector3(0, box.position.y + 0.03, box.position.z if is_hood else box.end.z) - lid.position
		lid.grips = [edge + Vector3(-0.28, 0, 0), edge + Vector3(0.28, 0, 0)]
		if not is_hood and trunk_hinge_side != 0.0:
			var far := box.end.x - 0.06 if trunk_hinge_side < 0.0 else box.position.x + 0.06
			lid.grips = [Vector3(far, box.get_center().y, box.end.z) - lid.position]
		_piece(id, lid, lid.position, "Skin")
		panels[id] = lid
		register(id, [lid], self, lid.position + (Vector3(0, 0.02, 0) if trunk_hinge_side == 0.0 or is_hood else Vector3.ZERO), Vector3(0.9, 0.12, 0.14) if is_hood or trunk_hinge_side == 0.0 else Vector3(0.14, 0.9, 0.16))


func _build_doors() -> void:
	_build_plates()
	for side: float in [-1.0, 1.0]:
		var word := "left" if side < 0.0 else "right"
		var is_driver := side == driver_side
		var id := StringName("door_" + word)
		var box := kit.box(id)
		var skin_x := half_width - 0.03
		var door := HingedPanel.new()
		door.name = "DriverDoor" if is_driver else "PassengerDoor"
		door.position = Vector3(side * skin_x, 0.6, box.position.z + 0.02)
		add_child(door)
		door.setup("door", Vector3(0, side * deg_to_rad(62), 0), Vector3(0.24, box.size.y, box.size.z), Vector3(side * (skin_x - 0.04), box.get_center().y, box.get_center().z) - door.position)
		door.grips = [Vector3(side * (skin_x + 0.02), 0.78 + (roof_y - 1.3) * 0.4, box.end.z - 0.14) - door.position]
		panels[&"driver_door" if is_driver else &"passenger_door"] = door
		register(id, [door], self, Vector3(side * skin_x, 0.65, box.position.z + 0.05), Vector3(0.2, 0.5, 0.14))
		if is_driver:
			driver_door = door
		_piece(id, door, door.position, "Skin")
		var window := StringName("window_" + word)
		glass[window] = _piece(window, door, door.position, "Window")
		register(window, [], door, _middle(window) - door.position, Vector3(0.14, 0.24, 0.4))
		var mirror := StringName("mirror_" + word)
		register(mirror, [_piece(mirror, door, door.position, "Mirror")], door, _middle(mirror) - door.position, Vector3(0.2, 0.16, 0.14))
		var mount := _mirror_mount(mirror, door, door.position, Vector2(0.86, 0.8))
		glass[mirror] = mount.glass
		if is_driver:
			mirror_mounts[1] = mount


## A pane of real mirror glass on the back of a mirror housing.
func _mirror_mount(mark: StringName, parent: Node3D, pivot: Vector3, share: Vector2) -> Dictionary:
	var data := kit.marks[mark]
	var z: Vector3 = data.normal
	var x := Vector3.UP.cross(z).normalized()
	var basis := Basis(x, z.cross(x), z)
	var size := Vector2(data.size.x, data.size.y) * share
	var pane := MeshBuilder.new()
	pane.box(Vector3.ZERO, Vector3(size.x, size.y, 0.003))
	var node := pane.instance(MeshBuilder.material(Color(0.8, 0.85, 0.9), 0.03, 1.0), parent, "MirrorGlass")
	node.transform = Transform3D(basis, data.at + z * 0.004 - pivot)
	return {"glass": node, "at": Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0025)), "size": size}


# --- Glass --------------------------------------------------------------------

func _build_cabin_shell() -> void:
	glass[&"windshield"] = _piece(&"windshield", self)
	var lid: HingedPanel = panels[&"trunk"]
	glass[&"rear_window"] = _piece(&"rear_window", lid if glass_on_trunk else self, lid.position if glass_on_trunk else Vector3.ZERO)
	_piece(&"quarter", self, Vector3.ZERO, "QuarterWindows")
	register(&"windshield", [], self, _middle(&"windshield") + Vector3(0, 0, -0.03), Vector3(0.7, 0.26, 0.24))
	register(&"rear_window", [], lid if glass_on_trunk else self, _middle(&"rear_window") - (lid.position if glass_on_trunk else Vector3.ZERO), Vector3(0.7, 0.22, 0.22))
	dirt_material = MeshBuilder.material(Color(0.36, 0.3, 0.22, 0.0), 1.0)
	dirt_material.albedo_texture = CrackTexture.dirt()
	rain_material = MeshBuilder.material(Color(0.85, 0.9, 0.95, 0.0), 0.2)
	rain_material.albedo_texture = CrackTexture.drops()
	for film: Array in [[dirt_material, "WindshieldDirt", 0.004], [rain_material, "WindshieldRain", 0.008]]:
		film[0].transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_piece(&"windshield", self, Vector3(0, -film[2] * 0.6, film[2]), film[1], {&"glass": film[0]})
	# Wipers: at rest the modelled ones are seen, these sweep while it rains
	var pane := kit.box(&"windshield")
	var low := Vector3(0, pane.position.y, pane.position.z)
	var slope := (Vector3(0, pane.end.y, pane.end.z) - low).normalized()
	var reach := (pane.end - pane.position).slide(Vector3.RIGHT).length() / 0.62
	for x: float in [-0.12, 0.5]:
		var arm := Node3D.new()
		arm.transform = Transform3D(Basis(Vector3.RIGHT, slope, Vector3.RIGHT.cross(slope)), low + Vector3(x * pane.size.x / 1.4, 0.0, 0.0) + Vector3.RIGHT.cross(slope) * 0.03)
		add_child(arm)
		var blade := MeshBuilder.new()
		blade.box(Vector3(0, 0.11, 0) * reach, Vector3(0.012, 0.22 * reach, 0.008))
		blade.box(Vector3(0, 0.25, 0) * reach, Vector3(0.016, 0.36 * reach, 0.014))
		blade.instance(_black, arm, "Wiper")
		arm.rotation.z = deg_to_rad(-88)
		arm.visible = false
		wipers.append(arm)


func update_rain(drops: float, wipe: float) -> void:
	super(drops, wipe)
	for arm in wipers:
		arm.visible = wipe > 0.0


## Panels have linings, trims and badges in layers, so everything moves the same way. Panes and plates
## do not bend, so the metal around them keeps its shape.
func _add_dents(skin: MeshInstance3D, id: StringName) -> void:
	var push: Vector3 = {&"hood": Vector3.DOWN, &"trunk": Vector3(0, -0.6, -0.8), &"door_left": Vector3.RIGHT, &"door_right": Vector3.LEFT,
			&"front_bumper": Vector3.BACK, &"rear_bumper": Vector3.FORWARD}[id]
	if id == &"trunk" and trunk_hinge_side != 0.0:
		push = Vector3.FORWARD
	var top := INF
	if id in [&"door_left", &"door_right"]:
		top = kit.box(StringName(String(id).replace("door", "window"))).position.y
	elif id == &"trunk" and glass_on_trunk:
		top = kit.box(&"rear_window").position.y
	var plate := Vector3.INF
	if id == &"front_bumper" or (id == &"trunk" and plate_on_trunk) or (id == &"rear_bumper" and plates.has(false)):
		var front := id == &"front_bumper"
		plate = plates.get(front, kit.marks[&"plate_front" if front else &"plate_rear"].at)
	var pushed := push.normalized()
	Dents.add(skin, hash(id), pushed, func(p: Vector3) -> float:
		var result := smoothstep(top, top - 0.12, p.y) if top < INF else 1.0
		if plate != Vector3.INF:
			result *= smoothstep(0.17, 0.36, Vector2(p.x - plate.x, (p.y - plate.y) * 1.6).length())
		return result)


# --- Below and inside ---------------------------------------------------------

func _build_underbody() -> void:
	var b := MeshBuilder.new()
	var bay := bay_place * AABB(Vector3(-0.52, 0.225, -1.8), Vector3(1.04, 0.02, 1.06))
	var front := maxf(bay.position.z, kit.low.z + 0.34)
	b.box(Vector3(0, bay.position.y, (front + bay.end.z) * 0.5), Vector3(bay.size.x, 0.02, bay.end.z - front))
	b.box(Vector3(0, (bay.position.y + cowl_height()) * 0.5, cowl_z + 0.03), Vector3(half_width * 1.7, cowl_height() - bay.position.y, 0.02))  # firewall
	var top := kit.box(&"hood").position.y + 0.02
	for side: float in [-1.0, 1.0]:  # closes the gaps around the engine bay
		b.box(Vector3(side * bay_half, (bay.position.y + top) * 0.5, (front + cowl_z) * 0.5), Vector3(0.012, top - bay.position.y, cowl_z - front))
	b.instance(_black, self, "Underbody")
	_build_under_parts()


func cowl_height() -> float:
	return kit.box(&"hood").end.y - 0.06


func _build_cowl(_bay: Node3D) -> void:
	pass


func _build_fuel_flap() -> void:
	pass  # part of the modelled body


func _build_interior() -> void:
	_piece(&"cabin", self, Vector3.ZERO, "Seats")
	_piece(&"inner_mirror", self, Vector3.ZERO, "RearViewMirror")
	mirror_mounts[0] = _mirror_mount(&"mirror_inner", self, Vector3.ZERO, Vector2(0.94, 0.78))
	_piece(&"column", self, Vector3.ZERO, "Column")
	var data := kit.marks[&"steering"]
	var z: Vector3 = data.axis
	var x := Vector3.UP.cross(z).normalized()
	var column := Node3D.new()
	column.transform = Transform3D(Basis(x, z.cross(x), z), data.at)
	add_child(column)
	steering_wheel = Node3D.new()
	steering_wheel.name = "SteeringWheel"
	column.add_child(steering_wheel)
	var rim := _piece(&"steering", steering_wheel, Vector3.ZERO, "Rim")
	rim.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.188 / float(data.radius)), Vector3.ZERO) * column.transform.affine_inverse()


func _build_instruments() -> void:
	super()
	if cluster_plate:
		var cluster := MeshBuilder.new()
		cluster.rounded(Vector3(0, 0, -0.008), Vector3(0.39, 0.136, 0.006), 0.002, Basis.IDENTITY, 2)
		cluster.instance(_seal, self, "Cluster").transform = gauges
	var places := {speed_needle: dial_places[0], rpm_needle: -dial_places[0], temperature_needle: dial_places[1], fuel_needle: dial_places[2]}
	for needle: Node3D in places:
		var dial: Node3D = needle.get_parent()
		dial.transform = Transform3D(gauges.basis * dial.scale.x, gauges * Vector3(places[needle], 0.0 if needle in [speed_needle, rpm_needle] else -small_dials_down, 0))
	register(&"instruments", part_nodes[&"instruments"], self, gauges.origin, Vector3(0.4, 0.14, 0.12))


func _build_wheels() -> void:
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var node := Node3D.new()
		node.name = "Wheel%d" % i
		add_child(node)
		wheel_nodes.append(node)
		var rolling := MeshInstance3D.new()
		rolling.name = "Tire"
		rolling.mesh = kit.wheel
		rolling.rotation.y = PI if side < 0.0 else 0.0
		CarMaterials.dress(rolling, {})
		node.add_child(rolling)
		_build_hub(i, side)


func _build_extras() -> void:
	var data := kit.marks[&"steering"]
	eye = Transform3D(Basis.IDENTITY, Vector3(data.at.x, data.at.y, data.at.z) + eye_from_wheel)
	var hood := kit.box(&"hood")
	hood_view = Transform3D(Basis.IDENTITY, Vector3(0, hood.end.y + 0.22, hood.end.z - 0.2))
	steam_point = Vector3(0, hood.get_center().y, hood.position.z + 0.2)
