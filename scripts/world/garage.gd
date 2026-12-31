class_name Garage
extends Node3D
## Player garage: a closed building with a working roller door. Front faces +Z.

signal door_moved(open: bool)
signal storage_opened
signal jobs_opened
signal bench_used
signal rested

const SIZE := Vector3(12, 3.4, 10)
const DOORWAY := Vector2(5.4, 2.7)
const WALL := 0.25
const WINDOW := Rect2(-3.5, 1.35, 2.1, 1.1)  ## in the left wall: z, y

var door_open := false
var storage_point: Interactable
var job_board: Interactable
var bench: Interactable
var couch: Interactable
var rest_prompt := func() -> String: return "rest"
var _door_visual: Node3D
var _door_shape: CollisionShape3D
var _door_zone: Area3D
var _door_handle: Interactable
var _tween: Tween
var _body: StaticBody3D
var _door_shade: OccluderInstance3D  ## hides what is outside while the door is shut


func _ready() -> void:
	_body = StaticBody3D.new()
	_body.collision_layer = Layers.WORLD
	_body.set_meta(&"surface", SurfaceMap.Kind.CONCRETE)
	add_child(_body)
	_build_shell()
	_build_furniture()
	_calm_shadows()
	_build_door()


func car_spot() -> Transform3D:
	return global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0.6, 0.02, -0.6))


func driveway_spot() -> Transform3D:
	return global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.02, 9.5))


## Parking places outside, right and left of the driveway.
func parking_spot(side: float, row := 0) -> Transform3D:
	return global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(side * (10.5 + 4.7 * row), 0.02, 6.0))


func is_inside(at: Vector3) -> bool:
	var local := to_local(at)
	return absf(local.x) < SIZE.x * 0.5 and absf(local.z) < SIZE.z * 0.5


## First place outside that no other car stands on. Customers prefer the parking places.
func free_spot(car: Vehicle, for_customer := false) -> Transform3D:
	var spots := [parking_spot(1.0), parking_spot(1.0, 1), parking_spot(1.0, 2), parking_spot(-1.0), parking_spot(-1.0, 1), driveway_spot()]
	if not for_customer:
		spots.reverse()
	for spot: Transform3D in spots:
		if get_tree().get_nodes_in_group(&"vehicles").all(func(other: Vehicle) -> bool:
				return other == car or other.global_position.distance_to(spot.origin) > 4.6):
			return spot
	return spots[0]


func player_spot() -> Vector3:
	return global_transform * Vector3(-3.0, 0.05, 2.4)


func set_door_open(value: bool) -> bool:
	if value == door_open:
		return true
	if not value and _door_zone.has_overlapping_bodies():
		return false  # something is parked in the doorway
	door_open = value
	door_moved.emit(value)
	if _tween:
		_tween.kill()
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.tween_property(_door_visual, "scale:y", 0.07 if value else 1.0, 1.4).set_trans(Tween.TRANS_SINE)
	if value:
		_door_shade.visible = false
		_tween.tween_callback(_door_shape.set_deferred.bind("disabled", true))
	else:
		_tween.tween_callback(_door_shade.show)
		_door_shape.set_deferred("disabled", false)
	return true


func _toggle(player: Node) -> void:
	if not set_door_open(not door_open) and player.has_method("notify"):
		player.call("notify", "Something is blocking the garage door")


func _prompt() -> String:
	return "Close garage door" if door_open else "Open garage door"


func _wall(builder: MeshBuilder, size: Vector3, center: Vector3) -> void:
	builder.box(center, size)
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	node.shape = shape
	node.position = center
	_body.add_child(node)


func _build_shell() -> void:
	var walls := MeshBuilder.new()
	var h := SIZE * 0.5
	_wall(walls, Vector3(SIZE.x, SIZE.y, WALL), Vector3(0, h.y, -h.z))
	_wall(walls, Vector3(WALL, SIZE.y, SIZE.z), Vector3(h.x, h.y, 0))
	# The left wall has a window
	var from := WINDOW.position
	var to := WINDOW.end
	_wall(walls, Vector3(WALL, SIZE.y, from.x + h.z), Vector3(-h.x, h.y, (from.x - h.z) * 0.5))
	_wall(walls, Vector3(WALL, SIZE.y, h.z - to.x), Vector3(-h.x, h.y, (to.x + h.z) * 0.5))
	_wall(walls, Vector3(WALL, from.y, WINDOW.size.x), Vector3(-h.x, from.y * 0.5, WINDOW.get_center().x))
	_wall(walls, Vector3(WALL, SIZE.y - to.y, WINDOW.size.x), Vector3(-h.x, (SIZE.y + to.y) * 0.5, WINDOW.get_center().x))
	var pane := MeshBuilder.new()
	_wall(pane, Vector3(0.012, WINDOW.size.y, WINDOW.size.x), Vector3(-h.x, WINDOW.get_center().y, WINDOW.get_center().x))
	pane.instance(Surfaces.glass(), self, "WindowPane")
	for side: float in [-1.0, 1.0]:
		var pier := (SIZE.x - DOORWAY.x) * 0.5
		_wall(walls, Vector3(pier, SIZE.y, WALL), Vector3(side * (DOORWAY.x + pier) * 0.5, h.y, h.z))
	_wall(walls, Vector3(DOORWAY.x, SIZE.y - DOORWAY.y, WALL), Vector3(0, (SIZE.y + DOORWAY.y) * 0.5, h.z))
	walls.instance(Surfaces.make(&"block", Color(0.86, 0.84, 0.79)), self, "Walls")
	var roof := MeshBuilder.new()
	_wall(roof, Vector3(SIZE.x + 0.7, 0.2, SIZE.z + 0.7), Vector3(0, SIZE.y + 0.1, 0))
	roof.instance(Surfaces.make(&"sheet", Color(0.42, 0.45, 0.48), true, 0.3), self, "Roof")
	var floor_slab := MeshBuilder.new()
	floor_slab.quad(Vector3(-h.x, 0.004, -h.z), Vector3(h.x, 0.004, -h.z), Vector3(h.x, 0.004, h.z + 0.13), Vector3(-h.x, 0.004, h.z + 0.13))
	PlanarMirror.lay(floor_slab.instance(Surfaces.street(&"garagefloor", Color.WHITE, false, 0.5, 0.8), self, "Floor"))
	_build_details()
	var stripes := MeshBuilder.new()
	for x: float in [-0.95, 2.15]:
		stripes.box(Vector3(x, 0.007, -0.6), Vector3(0.07, 0.002, 4.8))
	stripes.instance(MeshBuilder.material(Color(0.85, 0.65, 0.08), 0.7), self, "BayLines")
	for z: float in [-2.6, 2.0]:
		for i in 3:
			for side: float in [-0.05, 0.05]:
				Props.lay(self, &"lamp", Transform3D(Basis(Vector3.RIGHT, PI), Vector3((i - 1) * 0.92, SIZE.y - 0.065, z + side)))
		var light := OmniLight3D.new()
		light.position = Vector3(0, SIZE.y - 0.5, z)
		light.omni_range = 9.0
		light.light_energy = 0.95
		light.light_specular = 0.25
		light.light_color = Color(0.95, 0.97, 1.0)
		add_child(light)
	# The lamps shine to all sides, which would cost six pictures for shadows each. One beam downwards needs a single one.
	var down := SpotLight3D.new()
	down.name = "SoftShadow"
	down.position = Vector3(0.3, SIZE.y - 0.12, -0.3)
	down.rotation.x = -PI * 0.5
	down.spot_range = 7.5
	down.spot_angle = 72.0
	down.spot_attenuation = 0.8
	down.spot_angle_attenuation = 0.7
	down.light_energy = 3.2
	down.light_color = Color(0.95, 0.97, 1.0)
	down.light_specular = 0.0  # the tubes above it shine already
	down.shadow_enabled = true
	down.light_size = 0.35
	down.shadow_blur = 1.5
	down.distance_fade_enabled = true
	down.distance_fade_begin = 24.0
	down.distance_fade_shadow = 14.0
	down.distance_fade_length = 6.0
	add_child(down)
	# Nothing outside is drawn as long as the walls hide it. They reach below the floor for the eye of PlanarMirror.
	var deep := SIZE.y * 2.0 - 0.1
	_shade(Vector3(SIZE.x, deep, 0.1), Vector3(0, 0, -h.z))
	_shade(Vector3(0.1, deep, SIZE.z), Vector3(h.x, 0, 0))
	_shade(Vector3(0.1, deep, from.x + h.z), Vector3(-h.x, 0, (from.x - h.z) * 0.5))
	_shade(Vector3(0.1, deep, h.z - to.x), Vector3(-h.x, 0, (to.x + h.z) * 0.5))
	_shade(Vector3(0.1, from.y + SIZE.y, WINDOW.size.x), Vector3(-h.x, (from.y - SIZE.y) * 0.5, WINDOW.get_center().x))
	_shade(Vector3(0.1, SIZE.y - to.y, WINDOW.size.x), Vector3(-h.x, (SIZE.y + to.y) * 0.5, WINDOW.get_center().x))
	for side: float in [-1.0, 1.0]:
		var pier := (SIZE.x - DOORWAY.x) * 0.5
		_shade(Vector3(pier, deep, 0.1), Vector3(side * (DOORWAY.x + pier) * 0.5, 0, h.z))
	_shade(Vector3(DOORWAY.x, SIZE.y - DOORWAY.y, 0.1), Vector3(0, (SIZE.y + DOORWAY.y) * 0.5, h.z))
	_shade(Vector3(SIZE.x, 0.1, SIZE.z), Vector3(0, SIZE.y + 0.1, 0))
	_door_shade = _shade(Vector3(DOORWAY.x, DOORWAY.y * 2.0, 0.04), Vector3(0, 0, h.z))
	Effects.motes(self, Vector3(0, SIZE.y * 0.5, 0), SIZE - Vector3(1.0, 0.6, 1.0))
	Ambience.echo_in(self, Vector3(0, SIZE.y * 0.5, 0), SIZE)


func _shade(size: Vector3, center: Vector3) -> OccluderInstance3D:
	var box := BoxOccluder3D.new()
	box.size = size
	var node := OccluderInstance3D.new()
	node.occluder = box
	node.position = center
	add_child(node)
	return node


## Everything on the building that is only there to be looked at.
func _build_details() -> void:
	var h := SIZE * 0.5
	var b := MeshBuilder.new()
	var inner := WALL * 0.5 + 0.003
	# Washable paint on the lower part of the walls, with a line on top
	for band: Array in [[Color(0.2, 0.29, 0.36), 0.55, 1.1, 0.0], [Color(0.75, 0.6, 0.1), 1.12, 0.04, 0.001]]:
		b.tinted(band[0])
		b.box(Vector3(0, band[1], -h.z + inner), Vector3(SIZE.x - WALL, band[2], 0.004 + band[3]))
		for side: float in [-1.0, 1.0]:
			b.box(Vector3(side * (h.x - inner), band[1], 0), Vector3(0.004 + band[3], band[2], SIZE.z - WALL))
			var pier := (SIZE.x - DOORWAY.x) * 0.5 - 0.1
			b.box(Vector3(side * (h.x - pier * 0.5 - 0.1), band[1], h.z - inner), Vector3(pier, band[2], 0.004 + band[3]))
	WorkshopProps.beams(b, SIZE.x - WALL, SIZE.y, [-4.0, -1.4, 0.7, 3.4] as Array[float])
	# Outside: foundation, roof edge, gutter with pipes, frame of the doorway
	b.tinted(Color(0.3, 0.3, 0.3))
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * (h.x + 0.13), 0.13, 0), Vector3(0.03, 0.26, SIZE.z + 0.29))
		b.box(Vector3(side * (DOORWAY.x * 0.25 + h.x * 0.5 + 0.07), 0.13, h.z + 0.13), Vector3(h.x - DOORWAY.x * 0.5 + 0.12, 0.26, 0.03))
	b.box(Vector3(0, 0.13, -h.z - 0.13), Vector3(SIZE.x + 0.29, 0.26, 0.03))
	b.tinted(Color(0.16, 0.2, 0.24))
	b.box(Vector3(0, SIZE.y + 0.1, h.z + 0.37), Vector3(SIZE.x + 0.78, 0.28, 0.04))
	b.box(Vector3(0, SIZE.y + 0.1, -h.z - 0.37), Vector3(SIZE.x + 0.78, 0.28, 0.04))
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * (h.x + 0.37), SIZE.y + 0.1, 0), Vector3(0.04, 0.28, SIZE.z + 0.78))
		b.box(Vector3(side * (DOORWAY.x * 0.5 + 0.06), DOORWAY.y * 0.5, h.z + 0.02), Vector3(0.12, DOORWAY.y, WALL + 0.06))
		b.tube(PackedVector3Array([Vector3(side * (h.x + 0.1), SIZE.y, h.z + 0.32), Vector3(side * (h.x - 0.1), SIZE.y - 0.3, h.z + 0.18), Vector3(side * (h.x - 0.1), 0.15, h.z + 0.18)]), 0.04)
	b.box(Vector3(0, DOORWAY.y + 0.06, h.z + 0.02), Vector3(DOORWAY.x + 0.24, 0.12, WALL + 0.06))
	b.tube(PackedVector3Array([Vector3(-h.x - 0.3, SIZE.y - 0.02, h.z + 0.42), Vector3(h.x + 0.3, SIZE.y - 0.02, h.z + 0.42)]), 0.05)
	# Window frame
	b.tinted(Color(0.85, 0.84, 0.8))
	var middle := WINDOW.get_center()
	for z: float in [WINDOW.position.x, middle.x, WINDOW.end.x]:
		b.box(Vector3(-h.x, middle.y, z), Vector3(0.09, WINDOW.size.y + 0.06, 0.06))
	for y: float in [WINDOW.position.y, WINDOW.end.y]:
		b.box(Vector3(-h.x, y, middle.x), Vector3(0.09, 0.06, WINDOW.size.x + 0.06))
	b.box(Vector3(-h.x + 0.16, WINDOW.position.y - 0.02, middle.x), Vector3(0.12, 0.03, WINDOW.size.x + 0.16))
	# Conduits and sockets, light housings
	b.tinted(Color(0.55, 0.56, 0.57))
	b.tube(PackedVector3Array([Vector3(-1.4, 1.35, -h.z + 0.15), Vector3(-1.4, SIZE.y - 0.03, -h.z + 0.15)]), 0.012)
	b.rounded(Vector3(-1.4, 1.3, -h.z + 0.15), Vector3(0.09, 0.13, 0.05), 0.01)
	b.tube(PackedVector3Array([Vector3(0, SIZE.y - 0.03, -4.8), Vector3(0, SIZE.y - 0.03, 2.0)]), 0.012)
	for z: float in [-2.6, 2.0]:
		b.box(Vector3(0, SIZE.y - 0.035, z), Vector3(2.75, 0.06, 0.26))
	_build_props(b)
	# Posters
	for poster: Array in [[Vector3(-5.86, 1.95, 0.2), Color(0.62, 0.12, 0.08)], [Vector3(-5.86, 1.95, 1.2), Color(0.1, 0.24, 0.4)]]:
		var at: Vector3 = poster[0]
		b.tinted(Color(0.85, 0.83, 0.76)).box(at, Vector3(0.004, 0.9, 0.62))
		b.tinted(poster[1]).box(at + Vector3(0.002, 0.08, 0), Vector3(0.004, 0.62, 0.54))
		b.tinted(Color(0.9, 0.75, 0.3)).cylinder(at + Vector3(0.004, 0.12, 0), Vector3.RIGHT, 0.17, 0.004, 28)
	b.instance(WorkshopProps.painted(&"metal", 0.7), self, "Details")
	WorkshopProps.room_light(self, Vector3(0, SIZE.y * 0.5, 0), Vector3(SIZE.x - 0.2, SIZE.y, SIZE.z - 0.2))


## Tools and machines along the walls and on the workbench.
func _build_props(b: MeshBuilder) -> void:
	var back := -SIZE.z * 0.5 + WALL * 0.5
	# Right wall: trolley with the tool chest, drums, tires, compressor
	Props.put(self, &"tool_cart", Vector3(5.46, 0, -0.6), PI * 0.5)
	Props.put(self, &"tool_chest", Vector3(5.52, 0.9, -0.62), -PI * 0.5)
	_block(Vector3(0.72, 1.3, 1.2), Vector3(5.5, 0.65, -0.6))
	Props.put(self, &"drum_blue", Vector3(5.5, 0, 0.6), 0.7, 0.92)
	Props.put(self, &"drum_red", Vector3(5.52, 0, 1.24), -1.3)
	_block(Vector3(0.56, 0.9, 1.2), Vector3(5.5, 0.45, 0.92))
	var tires: Array[Transform3D] = []
	for i in 4:
		tires.append(Transform3D(Basis(Vector3.UP, i * 2.1).scaled(Vector3.ONE * 0.97), Vector3(5.52 + 0.015 * (i % 2), i * 0.16, 1.95)))
	Props.many(self, &"tire", tires)
	_block(Vector3(0.58, 0.66, 0.58), Vector3(5.52, 0.33, 1.95))
	Props.put(self, &"compressor", Vector3(5.5, 0, 3.2), 0.0)
	_block(Vector3(0.56, 0.9, 1.5), Vector3(5.54, 0.45, 3.2))
	Props.put(self, &"extinguisher", Vector3(3.3, 0, 4.6), PI)
	Props.put(self, &"drum_plastic", Vector3(-5.5, 0, 4.4), 0.4)
	_block(Vector3(0.5, 0.88, 0.5), Vector3(-5.5, 0.44, 4.4))
	Props.lay(self, &"broom", Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, 0.0), Vector3(-4.7, 0, 4.55)))
	# Back wall
	Props.put(self, &"hand_truck", Vector3(2.2, 0, back + 0.4), 0.0)
	_block(Vector3(0.58, 1.3, 0.3), Vector3(2.2, 0.65, back + 0.2))
	Props.put(self, &"ladder", Vector3(3.5, 0, back + 0.36), 0.0)
	_block(Vector3(0.95, 1.7, 0.6), Vector3(3.5, 0.85, back + 0.36))
	Props.put(self, &"fuse_box", Vector3(-1.45, 1.62, back + 0.2))
	Props.put(self, &"stool", Vector3(-1.45, 0, -4.35), 0.5)
	# On and under the workbench
	const TOP := 0.955
	Props.put(self, &"vise", Vector3(-2.15, TOP, -4.26))
	Props.put(self, &"drill_press", Vector3(-5.02, TOP, -4.5))
	Props.put(self, &"toolbox", Vector3(-3.1, TOP, -4.52), 0.15)
	Props.put(self, &"spray_cans", Vector3(-2.62, TOP, -4.6), 0.3)
	Props.put(self, &"oil_can", Vector3(-3.62, TOP, -4.4), 2.5)
	Props.lay(self, &"drill", Transform3D(Basis(Vector3.UP, 0.6), Vector3(-4.2, TOP, -4.4)))
	Props.put(self, &"crate", Vector3(-4.6, 0, -4.45), 0.1)
	Props.put(self, &"jerrycan", Vector3(-4.0, 0, -4.45), 0.4)
	_hang_tools(b, Vector3(0.2, 1.85, back + 0.025))


## Wooden board with the tools, on a wall that faces +Z.
func _hang_tools(b: MeshBuilder, at: Vector3) -> void:
	var board := MeshBuilder.new()
	board.box(at, Vector3(1.6, 1.0, 0.03))
	board.instance(Surfaces.make(&"wood", Color(0.75, 0.75, 0.75)), self, "ToolBoard")
	var flat := Basis(Vector3.RIGHT, PI * 0.5)  # things that lie along Z hang down
	var front := at + Vector3(0, 0, 0.018)
	for i in 6:  # spanners from large to small
		var size := 1.0 - 0.1 * i
		Props.lay(self, &"wrench", Transform3D(flat.scaled(Vector3.ONE * size), front + Vector3(-0.7 + i * 0.075, 0.44 - 0.168 * size, 0.0)))
	for i in 5:
		var name: StringName = [&"screwdriver", &"flat_screwdriver"][i % 2]
		Props.lay(self, name, Transform3D(Basis(Vector3.BACK, PI), front + Vector3(-0.18 + i * 0.06, 0.45, 0.015)))
	var x := 0.2
	for data: Array in [[&"hammer", 0.1], [&"adjustable_wrench", 0.11], [&"pipe_wrench", 0.12], [&"ratchet", 0.09]]:
		var height := Props.mesh(data[0]).get_aabb().size.y
		Props.put(self, data[0], front + Vector3(x, 0.44 - height, 0.018))
		x += data[1] + 0.03
	Props.lay(self, &"pliers", Transform3D(flat, front + Vector3(-0.62, -0.28, 0.0)))
	Props.lay(self, &"crowbar", Transform3D(Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, PI * 0.5), front + Vector3(0.5, -0.36, 0.02)))
	b.tinted(Color(0.15, 0.15, 0.16))
	for i in 22:  # pegs
		b.cylinder(at + Vector3(-0.735 + i * 0.07, 0.462, 0.03), Vector3.BACK, 0.003, 0.04, 6)


func _block(size: Vector3, center: Vector3) -> void:
	_wall(MeshBuilder.new(), size, center)


func _build_furniture() -> void:
	var wood := MeshBuilder.new()
	var metal := MeshBuilder.new()
	_wall(wood, Vector3(3.4, 0.07, 0.75), Vector3(-3.6, 0.92, -4.45))
	for x: float in [-5.2, -2.0]:
		_wall(metal, Vector3(0.07, 0.9, 0.7), Vector3(x, 0.45, -4.45))
	var racks: Array[Transform3D] = []
	for i in 3:
		racks.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(5.54, 0, -3.84 + i * 0.94)))
	Props.many(self, &"rack", racks)
	_block(Vector3(0.6, 1.9, 2.85), Vector3(5.54, 0.95, -2.9))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cartons: Array[Transform3D] = []
	for y: float in [0.45, 0.93, 1.43, 1.905]:
		for i in 5:
			var s := Vector3(rng.randf_range(0.34, 0.46), rng.randf_range(0.2, 0.36), rng.randf_range(0.34, 0.48))
			if not (i == 2 and y < 1.0):
				cartons.append(Props.carton_place(Vector3(5.56, y, -4.0 + i * 0.55), s, i % 2 == 1))
	Props.many(self, &"carton", cartons)
	Props.put(self, &"spray_cans", Vector3(5.42, 0.93, -2.86), 1.7)
	Props.put(self, &"oil_can", Vector3(5.45, 0.45, -2.9), 0.4)
	var shelf := Interactable.create_box(Vector3(0.7, 2.4, 3.1), Vector3(5.6, 1.2, -2.9),
			func() -> String: return "open the tool and parts storage")
	shelf.interacted.connect(func(_player: Node) -> void: storage_opened.emit())
	add_child(shelf)
	storage_point = shelf
	var cork := MeshBuilder.new()
	cork.box(Vector3(-3.6, 1.75, -4.85), Vector3(1.7, 0.95, 0.04))
	cork.instance(MeshBuilder.material(Color(0.55, 0.38, 0.2), 1.0), self, "JobBoard")
	var notes := MeshBuilder.new()
	for i in 6:
		notes.box(Vector3(-4.2 + (i % 3) * 0.58, 1.95 - (i / 3) * 0.4, -4.825), Vector3(0.3, 0.3, 0.006),
				Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12)))
	notes.instance(MeshBuilder.material(Color(0.9, 0.88, 0.75), 0.9), self, "Notes")
	job_board = Interactable.create_box(Vector3(1.8, 1.1, 0.9), Vector3(-3.6, 1.7, -4.5),
			func() -> String: return "look at the job board")
	job_board.interacted.connect(func(_player: Node) -> void: jobs_opened.emit())
	add_child(job_board)
	bench = Interactable.create_box(Vector3(3.4, 0.8, 0.9), Vector3(-3.6, 0.65, -4.4),
			func() -> String: return "upgrade the car in the garage")
	bench.interacted.connect(func(_player: Node) -> void: bench_used.emit())
	add_child(bench)
	var cushions := MeshBuilder.new()
	_block(Vector3(0.8, 0.42, 1.9), Vector3(-5.4, 0.24, 0.7))
	_block(Vector3(0.22, 0.5, 1.9), Vector3(-5.72, 0.6, 0.7))
	cushions.rounded(Vector3(-5.4, 0.2, 0.7), Vector3(0.78, 0.24, 1.9), 0.04)
	for side: float in [-1.0, 1.0]:
		cushions.rounded(Vector3(-5.38, 0.36, 0.7 + side * 0.455), Vector3(0.72, 0.17, 0.9), 0.06)
		cushions.rounded(Vector3(-5.68, 0.66, 0.7 + side * 0.455), Vector3(0.22, 0.46, 0.9), 0.08, Basis(Vector3.BACK, 0.14))
		cushions.rounded(Vector3(-5.4, 0.36, 0.7 + side * 1.0), Vector3(0.82, 0.54, 0.18), 0.07)
	cushions.instance(Surfaces.make(&"fabric", Color(0.27, 0.37, 0.46), false), self, "Couch")
	couch = Interactable.create_box(Vector3(1.0, 0.9, 2.1), Vector3(-5.35, 0.5, 0.7), func() -> String: return rest_prompt.call())
	couch.interacted.connect(func(_player: Node) -> void: rested.emit())
	add_child(couch)
	wood.instance(Surfaces.make(&"wood"), self, "Workbench")
	metal.instance(Surfaces.make(&"metal", Color(0.36, 0.4, 0.45), false, 0.5, 0.8), self, "Shelving")


## Small things on shelves and boards cast no shadows of their own: nobody sees them, yet the lamp would draw each six times.
func _calm_shadows() -> void:
	var big := [&"tool_cart", &"tool_chest", &"drum_blue", &"drum_red", &"drum_plastic", &"tire", &"compressor", &"rack", &"stool", &"ladder", &"hand_truck"].map(Props.mesh)
	for node in get_children():
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D:
			mesh = node.multimesh.mesh
		if mesh and mesh.resource_path.begins_with("res://assets/models/") and mesh not in big:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_door() -> void:
	var z := SIZE.z * 0.5
	_door_visual = Node3D.new()
	_door_visual.position = Vector3(0, DOORWAY.y, z - 0.02)
	add_child(_door_visual)
	var slats := MeshBuilder.new()
	slats.box(Vector3(0, -DOORWAY.y * 0.5, 0), Vector3(DOORWAY.x, DOORWAY.y, 0.05))
	slats.box(Vector3(0, -DOORWAY.y + 0.05, 0), Vector3(DOORWAY.x, 0.1, 0.075))
	slats.instance(Surfaces.make(&"shutter", Color(0.62, 0.66, 0.68), false, 0.3, 1.0, 1.4), _door_visual, "Slats")

	var door_body := StaticBody3D.new()
	door_body.collision_layer = Layers.WORLD
	_door_shape = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(DOORWAY.x, DOORWAY.y, 0.12)
	_door_shape.shape = shape
	_door_shape.position = Vector3(0, DOORWAY.y * 0.5, z)
	door_body.add_child(_door_shape)
	add_child(door_body)

	_door_zone = Area3D.new()
	_door_zone.collision_layer = 0
	_door_zone.collision_mask = Layers.VEHICLE | Layers.PLAYER | Layers.PROPS
	var zone_shape := CollisionShape3D.new()
	var zone_box := BoxShape3D.new()
	zone_box.size = Vector3(DOORWAY.x, DOORWAY.y, 0.9)
	zone_shape.shape = zone_box
	zone_shape.position = _door_shape.position
	_door_zone.add_child(zone_shape)
	add_child(_door_zone)

	# The door itself while closed, plus a switch on both sides of the wall
	_door_handle = Interactable.create_box(Vector3(DOORWAY.x, DOORWAY.y, 0.2), _door_shape.position,
			func() -> String: return "" if door_open else _prompt())
	_door_handle.interacted.connect(func(player: Node) -> void:
		if not door_open:
			_toggle(player))
	add_child(_door_handle)
	var plate := MeshBuilder.new()
	var button := MeshBuilder.new()
	for side: float in [-1.0, 1.0]:
		var at := Vector3(-3.2, 1.3, z + side * (WALL * 0.5 + 0.02))
		plate.box(at, Vector3(0.14, 0.22, 0.04))
		button.cylinder(at + Vector3(0, 0, side * 0.025), Vector3.BACK, 0.035, 0.025)
		var switch := Interactable.create_box(Vector3(0.4, 0.45, 0.2), at, _prompt)
		switch.interacted.connect(_toggle)
		add_child(switch)
	plate.instance(MeshBuilder.material(Color(0.15, 0.15, 0.16), 0.6), self, "SwitchPlates")
	button.instance(MeshBuilder.glow(Color(0.1, 0.8, 0.2), 0.8), self, "SwitchButtons")
