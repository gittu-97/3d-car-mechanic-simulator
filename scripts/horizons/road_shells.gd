class_name RoadShells
extends RefCounted
## What the places beside the desert road look like: walls, furniture and everything solid that never changes.
## Each kind is built once and copied afterwards. RoadPlace adds what can be used. The front faces +Z.

static var _done: Dictionary[StringName, Node3D] = {}
static var _materials: Dictionary[StringName, Material] = {}

var root := Node3D.new()
var _body := StaticBody3D.new()
var _parts: Dictionary[StringName, MeshBuilder] = {}


## A copy to put into the world.
static func copy(kind: StringName) -> Node3D:
	if not _done.has(kind):
		var shell := RoadShells.new()
		shell._begin()
		shell.call("_" + kind)
		shell._finish()
		_done[kind] = shell.root
	return _done[kind].duplicate()


## Called when the desert is left for good, so that nothing is kept at the end of the game.
static func forget() -> void:
	for kind in _done:
		_done[kind].free()
	_done.clear()
	_materials.clear()


static func material(key: StringName) -> Material:
	if not _materials.has(key):
		_materials[key] = _make(key)
	return _materials[key]


static func _make(key: StringName) -> Material:
	match key:
		&"adobe":
			return Surfaces.make(&"plaster", Color(1.0, 0.8, 0.6))
		&"cream":
			return Surfaces.make(&"plaster", Color(1.0, 0.95, 0.82))
		&"mint":
			return Surfaces.make(&"plaster", Color(0.62, 0.86, 0.78))
		&"inside":
			return Surfaces.make(&"plaster", Color(0.86, 0.82, 0.74))
		&"block":
			return Surfaces.make(&"block", Color(0.95, 0.9, 0.82))
		&"wood":
			return Surfaces.make(&"wood", Color(0.9, 0.82, 0.72))
		&"gray wood":
			return Surfaces.make(&"wood", Color(0.75, 0.74, 0.72))
		&"sheet":
			return Surfaces.make(&"sheet", Color(0.8, 0.62, 0.5))
		&"steel":
			return Surfaces.make(&"metal", Color(0.62, 0.6, 0.57), true, 0.4, 0.8)
		&"rust":
			return Surfaces.make(&"metal", Color(0.6, 0.36, 0.22), true, 0.2, 1.0)
		&"slab":
			return Surfaces.make(&"concrete", Color(1.02, 0.96, 0.86))
		&"tiles":
			return Surfaces.make(&"pavement", Color(0.9, 0.82, 0.72))
		&"apron":
			return Surfaces.street(&"oldasphalt", Color(1.32, 1.18, 1.0))
		&"red":
			return Surfaces.make(&"metal", Color(0.62, 0.1, 0.06), true, 0.1, 0.75)
		&"teal":
			return Surfaces.make(&"metal", Color(0.12, 0.42, 0.42), true, 0.1, 0.75)
		&"yellow":
			return Surfaces.make(&"metal", Color(0.85, 0.6, 0.1), true, 0.1, 0.75)
		&"white":
			return MeshBuilder.material(Color(0.84, 0.82, 0.76), 0.75)
		&"dark":
			return MeshBuilder.material(Color(0.07, 0.07, 0.08), 0.65)
		&"black":
			var black := MeshBuilder.material(Color.BLACK, 1.0)
			black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			return black
		&"glass":
			return MeshBuilder.material(Color(0.42, 0.5, 0.5, 0.35), 0.08, 0.2)
		&"canvas":
			return Surfaces.make(&"fabric", Color(0.7, 0.62, 0.42))
		&"blue canvas":
			return Surfaces.make(&"fabric", Color(0.3, 0.42, 0.52))
		&"stone":
			return Surfaces.make(&"concrete", Color(0.8, 0.76, 0.7))
		&"lamp":
			return MeshBuilder.glow(Color(1.0, 0.86, 0.62), 1.6)
		&"red lamp":
			return MeshBuilder.glow(Color(1.0, 0.16, 0.08), 2.0)
		&"screen":
			return MeshBuilder.glow(Color(0.35, 0.75, 0.95), 0.9)
	push_error("No material %s" % key)
	return null


func _begin() -> void:
	_body.name = "Solid"
	_body.collision_layer = Layers.WORLD
	_body.set_meta(&"surface", SurfaceMap.Kind.CONCRETE)
	root.add_child(_body)


func _finish() -> void:
	for key in _parts:
		if _parts[key].is_empty():
			continue
		var node := _parts[key].instance(material(key), root, String(key).capitalize())
		if key == &"apron":
			PlanarMirror.lay(node)


func _of(key: StringName) -> MeshBuilder:
	if not _parts.has(key):
		_parts[key] = MeshBuilder.new()
	return _parts[key]


# --- Building blocks --------------------------------------------------------

func _block(center: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	node.shape = shape
	node.transform = Transform3D(turn, center)
	_body.add_child(node)


func _box(key: StringName, center: Vector3, size: Vector3, solid := true) -> void:
	_of(key).box(center, size)
	if solid:
		_block(center, size)


## Wall between two corners. `holes` are [distance from the first corner to the middle, width, from, to].
func _wall(key: StringName, a: Vector2, b: Vector2, height: float, holes: Array = [], thick := 0.2) -> void:
	var way := (b - a).normalized()
	var along := absf(way.x) > 0.5
	var piece := func(from: float, to: float, low: float, high: float) -> void:
		if to - from < 0.01 or high - low < 0.01:
			return
		var middle := a + way * (from + to) * 0.5
		_box(key, Vector3(middle.x, (low + high) * 0.5, middle.y), Vector3(to - from if along else thick, high - low, thick if along else to - from))
	var at := 0.0
	for hole: Array in holes:
		var from: float = hole[0] - hole[1] * 0.5
		piece.call(at, from, 0.0, height)
		piece.call(from, from + hole[1], 0.0, hole[2])
		piece.call(from, from + hole[1], hole[3], height)
		if hole[2] > 0.3:  # a window: frame and glass
			var middle := a + way * float(hole[0])
			var center := Vector3(middle.x, (hole[2] + hole[3]) * 0.5, middle.y)
			var size := Vector3(hole[1] if along else 0.02, hole[3] - hole[2], 0.02 if along else hole[1])
			_box(&"glass", center, size)
			for y: float in [hole[2], hole[3]]:
				_box(&"white", Vector3(center.x, y, center.z), Vector3(hole[1] + 0.1 if along else thick + 0.06, 0.07, thick + 0.06 if along else hole[1] + 0.1), false)
			_box(&"white", center, Vector3(0.05 if along else 0.06, size.y, 0.06 if along else 0.05), false)
		at = from + hole[1]
	piece.call(at, a.distance_to(b), 0.0, height)


func _prop(name: StringName, at: Vector3, turn := 0.0, size := 1.0, solid := true) -> void:
	var node := Props.put(root, name, at, turn, size, 90.0)
	if not solid:
		return
	var box := node.mesh.get_aabb()
	_block(at + Basis(Vector3.UP, turn) * (box.get_center() * size), box.size * size * 0.92, Basis(Vector3.UP, turn))


func _text(text: String, at: Vector3, height: float, color := Color.WHITE, turn := 0.0) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = Signage.print_font()
	label.font_size = 96
	label.pixel_size = height / 96.0
	label.modulate = color
	label.outline_size = 0
	label.position = at
	label.rotation.y = turn
	label.shaded = true
	label.double_sided = false
	label.visibility_range_end = 220.0
	root.add_child(label)


## Worn asphalt from the road to the building.
func _apron(kind: StringName, wide: float, from: float) -> void:
	var to: float = DesertMap.KINDS[kind][1] - DesertMap.ROAD * 0.5 + 0.3
	_of(&"apron").quad(Vector3(-wide * 0.5, -0.012, from), Vector3(wide * 0.5, -0.012, from), Vector3(wide * 0.5, -0.012, to), Vector3(-wide * 0.5, -0.012, to))


func _roof(key: StringName, center: Vector3, size: Vector3) -> void:
	_box(key, center, size)


## Vending machine, cash machine, slot machine.
func _machine(at: Vector3, paint: StringName, text: String, size := Vector3(0.95, 1.85, 0.75)) -> void:
	_block(at + Vector3(0, size.y * 0.5, 0), size)
	_of(paint).rounded(at + Vector3(0, size.y * 0.5, 0), size, 0.04)
	var front := at.z + size.z * 0.5
	_box(&"screen", Vector3(at.x - size.x * 0.1, at.y + size.y * 0.62, front + 0.005), Vector3(size.x * 0.62, size.y * 0.5, 0.02), false)
	_box(&"dark", Vector3(at.x + size.x * 0.36, at.y + size.y * 0.58, front + 0.005), Vector3(size.x * 0.16, size.y * 0.34, 0.03), false)
	_box(&"dark", Vector3(at.x, at.y + size.y * 0.16, front + 0.005), Vector3(size.x * 0.7, size.y * 0.12, 0.03), false)
	_text(text, Vector3(at.x, at.y + size.y * 0.93, front + 0.012), size.y * 0.085)


func _lamp(at: Vector3) -> void:
	_box(&"dark", at + Vector3(0, 0.05, 0), Vector3(0.2, 0.06, 0.2), false)
	_box(&"lamp", at, Vector3(0.15, 0.07, 0.15), false)


## Tall sign at the road.
func _pole_sign(text: String, at: Vector3, board: Vector2, paint: StringName) -> void:
	var top := 6.4
	for side: float in [-1.0, 1.0]:
		_box(&"steel", Vector3(at.x + side * board.x * 0.32, top * 0.5, at.z), Vector3(0.16, top, 0.16))
	_box(paint, Vector3(at.x, top - board.y * 0.5 + 0.3, at.z), Vector3(board.x, board.y, 0.24))
	_box(&"white", Vector3(at.x, top - board.y * 0.5 + 0.3, at.z), Vector3(board.x + 0.12, board.y + 0.12, 0.18), false)


# --- Places -----------------------------------------------------------------

## Both ends of the tunnel to the desert. The way in is from +Z.
func _portal() -> void:
	for side: float in [-1.0, 1.0]:
		_box(&"slab", Vector3(side * 5.3, 2.9, -8.0), Vector3(0.8, 5.8, 17.0))
		_box(&"slab", Vector3(side * 9.4, 3.1, 0.2), Vector3(7.6, 6.2, 0.9))
		_box(&"stone", Vector3(side * 5.3, 3.3, 0.55), Vector3(1.1, 6.6, 0.5))
		_box(&"yellow", Vector3(side * 5.3, 1.0, 0.82), Vector3(0.7, 1.4, 0.04), false)
	_box(&"slab", Vector3(0, 6.0, -8.0), Vector3(11.4, 0.7, 17.0))
	_box(&"slab", Vector3(0, 6.7, 0.2), Vector3(26.4, 1.5, 1.0))
	_box(&"stone", Vector3(0, 7.55, 0.2), Vector3(26.8, 0.25, 1.3), false)
	_box(&"black", Vector3(0, 2.9, -14.0), Vector3(9.8, 5.8, 0.3))
	for i in 3:
		_box(&"lamp", Vector3(0, 5.6, -2.2 - i * 4.2), Vector3(0.3, 0.06, 1.4), false)
	_text("DESERT HIGHWAY", Vector3(0, 6.7, 0.72), 0.95, Color(0.95, 0.88, 0.72))
	_of(&"apron").quad(Vector3(-4.9, 0.004, -13.8), Vector3(4.9, 0.004, -13.8), Vector3(4.9, 0.004, 3.0), Vector3(-4.9, 0.004, 3.0))
	_prop(&"outcrop", Vector3(-12.5, -0.6, -6.0), 0.4, 1.5)
	_prop(&"outcrop", Vector3(12.0, -0.6, -6.5), 2.4, 1.6)
	_prop(&"outcrop", Vector3(2.0, 0.2, -19.0), 1.4, 1.9)
	_prop(&"boulder_tall", Vector3(-14.5, -0.3, 1.5), 1.0, 1.4)
	_prop(&"boulders", Vector3(14.6, -0.2, 1.8), 0.3, 1.3)


func _home() -> void:
	_apron(&"home", 5.0, 4.6)
	_box(&"slab", Vector3(0, 0.0, 0), Vector3(9.4, 0.2, 7.6))
	_box(&"wood", Vector3(0, 0.105, 0), Vector3(8.0, 0.02, 6.2), false)
	var w := 4.1
	var d := 3.2
	_wall(&"adobe", Vector2(-w, d), Vector2(w, d), 2.9, [[2.5, 1.15, 0.0, 2.2], [5.6, 1.8, 0.95, 2.05]])
	_wall(&"adobe", Vector2(-w, -d), Vector2(w, -d), 2.9, [[6.2, 1.2, 1.15, 2.05]])
	_wall(&"adobe", Vector2(-w, -d), Vector2(-w, d), 2.9, [[3.2, 1.4, 1.0, 2.05]])
	_wall(&"adobe", Vector2(w, -d), Vector2(w, d), 2.9)
	_roof(&"sheet", Vector3(0, 3.0, 0), Vector3(9.0, 0.2, 7.2))
	_roof(&"sheet", Vector3(0, 2.75, d + 1.35), Vector3(9.0, 0.1, 2.5))
	for x: float in [-4.2, 0.6, 4.2]:
		_box(&"gray wood", Vector3(x, 1.35, d + 2.4), Vector3(0.13, 2.7, 0.13))
	_box(&"gray wood", Vector3(0, 0.05, d + 1.35), Vector3(9.0, 0.12, 2.5))
	_lamp(Vector3(-0.3, 2.62, d + 0.5))
	_lamp(Vector3(0, 2.82, 0))
	_prop(&"day_bed", Vector3(-2.9, 0.12, -2.2), 0.0)
	_prop(&"stove", Vector3(3.55, 0.12, -2.6), 0.0)
	_prop(&"cabinet", Vector3(2.2, 0.12, -2.7), 0.0)
	_prop(&"wooden_table", Vector3(1.9, 0.12, 0.6), 0.3)
	_prop(&"wooden_chair", Vector3(1.0, 0.12, 0.5), PI * 0.5, 1.0)
	_prop(&"steel_shelves", Vector3(3.7, 0.12, 0.9), -PI * 0.5)
	_prop(&"television", Vector3(-0.6, 0.12, -2.7), 0.0, 1.0)
	_prop(&"drum_blue", Vector3(5.3, 0, 2.0), 0.4)
	_prop(&"picnic_table", Vector3(8.6, 0, 5.0), 0.7)
	_prop(&"trash_can_rusty", Vector3(-5.0, 0, 2.6))
	_prop(&"tire", Vector3(-6.2, 0, 0.6))
	_prop(&"gas_bottle", Vector3(4.6, 0, -2.6))
	for x in 7:
		_prop(&"fence", Vector3(-9.0 + x * 3.0, 0, -9.5), 0.0, 1.0, true)


func _garage() -> void:
	_apron(&"garage", 15.0, 4.4)
	_box(&"slab", Vector3(0, 0, 0), Vector3(12.6, 0.12, 9.0))
	var w := 6.1
	var d := 4.2
	_wall(&"block", Vector2(-w, d), Vector2(w, d), 4.0, [[3.2, 4.4, 0.0, 3.3], [9.0, 4.4, 0.0, 3.3]], 0.25)
	_wall(&"block", Vector2(-w, -d), Vector2(w, -d), 4.0, [[2.4, 1.6, 2.2, 3.1], [9.8, 1.6, 2.2, 3.1]], 0.25)
	_wall(&"block", Vector2(-w, -d), Vector2(-w, d), 4.0, [], 0.25)
	_wall(&"block", Vector2(w, -d), Vector2(w, d), 4.0, [[4.2, 1.1, 0.0, 2.2]], 0.25)
	_roof(&"sheet", Vector3(0, 4.1, 0), Vector3(12.9, 0.18, 9.1))
	_box(&"red", Vector3(0, 3.68, d + 0.16), Vector3(12.4, 0.62, 0.06), false)
	_text("GARAGE   TIRES   PARTS", Vector3(0, 3.68, d + 0.2), 0.42, Color(0.95, 0.9, 0.8))
	_lamp(Vector3(-2.9, 3.9, 0))
	_lamp(Vector3(2.9, 3.9, 0))
	_prop(&"wooden_table", Vector3(-3.6, 0.06, -3.5), 0.0)
	_prop(&"vise", Vector3(-4.1, 0.8, -3.4), 0.0, 1.0, false)
	_prop(&"rack", Vector3(2.6, 0.06, -3.7), 0.0)
	_prop(&"tool_cart", Vector3(-5.4, 0.06, -1.2), PI * 0.5)
	_prop(&"tool_chest", Vector3(0, 0.06, -3.6), 0.0)
	_prop(&"compressor", Vector3(5.3, 0.06, -3.3), 0.2)
	_prop(&"drum_red", Vector3(5.5, 0.06, -1.9))
	for i in 4:
		_prop(&"tire", Vector3(7.2, 0.0, -2.6 + i * 0.75), 0.4 * i, 1.0, true)
	_prop(&"drum_plastic", Vector3(-7.1, 0, 2.2))
	_prop(&"trash_can_rusty", Vector3(-7.2, 0, 3.3))
	_prop(&"crate", Vector3(4.9, 0.06, 2.9), 0.2)
	_pole_sign("GARAGE", Vector3(9.4, 0, 13.0), Vector2(3.6, 1.5), &"red")
	_text("GARAGE", Vector3(9.4, 5.95, 13.14), 0.72, Color(0.96, 0.92, 0.82))
	_text("GARAGE", Vector3(9.4, 5.95, 12.86), 0.72, Color(0.96, 0.92, 0.82), PI)


func _motel() -> void:
	_apron(&"motel", 22.0, 4.2)
	_box(&"slab", Vector3(0, 0, 0.7), Vector3(19.0, 0.2, 8.0))
	var w := 9.1
	var d := 3.0
	var holes: Array = []
	for i in 3:
		holes.append([1.4 + i * 6.05, 1.05, 0.0, 2.15])
		holes.append([4.0 + i * 6.05, 1.9, 0.9, 2.1])
	_wall(&"cream", Vector2(-w, d), Vector2(w, d), 3.0, holes)
	_wall(&"cream", Vector2(-w, -d), Vector2(w, -d), 3.0)
	for x: float in [-w, w]:
		_wall(&"cream", Vector2(x, -d), Vector2(x, d), 3.0)
	for x: float in [-3.05, 3.0]:
		_wall(&"cream", Vector2(x, -d), Vector2(x, d), 3.0, [], 0.14)
	_box(&"teal", Vector3(0, 0.45, d + 0.11), Vector3(18.3, 0.12, 0.04), false)
	_roof(&"sheet", Vector3(0, 3.1, 0.9), Vector3(19.4, 0.2, 8.6))
	for i in 5:
		_box(&"white", Vector3(-9.0 + i * 4.5, 1.5, 4.8), Vector3(0.12, 3.0, 0.12))
	for i in 3:
		var x := -w + i * 6.05
		_prop(&"day_bed", Vector3(x + 4.4, 0.1, -1.9), 0.0)
		_prop(&"cabinet", Vector3(x + 1.0, 0.1, -2.55), 0.0)
		_prop(&"television", Vector3(x + 2.3, 0.1, -2.5), 0.0)
		_lamp(Vector3(x + 3.0, 2.92, 0))
		_lamp(Vector3(x + 2.6, 2.92, 4.0))
		_text(str(i + 1), Vector3(x + 0.65, 1.7, d + 0.11), 0.26, Color(0.1, 0.32, 0.32))
	_machine(Vector3(-5.9, 0.1, 3.5), &"red", "COLD DRINKS")
	_machine(Vector3(6.5, 0.1, 3.5), &"yellow", "LUCKY 7", Vector3(0.8, 1.7, 0.7))
	_prop(&"plastic_chair", Vector3(0.6, 0.1, 3.9), PI)
	_prop(&"trash_can", Vector3(9.9, 0, 4.0))
	_prop(&"trash_can", Vector3(10.6, 0, 3.6), 1.0)
	_pole_sign("MOTEL", Vector3(-9.0, 0, 17.0), Vector2(4.2, 1.9), &"teal")
	for turn: float in [0.0, PI]:
		var out := 0.14 if turn == 0.0 else -0.14
		_text("MOTEL", Vector3(-9.0, 6.0, 17.0 + out), 0.95, Color(1.0, 0.9, 0.7), turn)
		_text("ROOMS  FREE", Vector3(-9.0, 5.15, 17.0 + out), 0.36, Color(1.0, 0.5, 0.35), turn)


func _diner() -> void:
	_apron(&"diner", 18.0, 5.2)
	_box(&"slab", Vector3(0, 0, 0), Vector3(15.2, 0.2, 9.4))
	_box(&"tiles", Vector3(0, 0.105, 0), Vector3(13.8, 0.02, 7.8), false)
	var w := 7.0
	var d := 4.0
	_wall(&"mint", Vector2(-w, d), Vector2(w, d), 3.2, [[1.9, 2.9, 0.85, 2.4], [5.0, 1.3, 0.0, 2.25], [7.8, 2.9, 0.85, 2.4], [11.6, 3.4, 0.85, 2.4]])
	_wall(&"mint", Vector2(-w, -d), Vector2(w, -d), 3.2, [[12.6, 1.1, 0.0, 2.15]])
	for x: float in [-w, w]:
		_wall(&"mint", Vector2(x, -d), Vector2(x, d), 3.2)
	_wall(&"inside", Vector2(-w, -1.9), Vector2(w, -1.9), 3.2, [[4.0, 2.6, 1.05, 2.1], [12.2, 1.1, 0.0, 2.15]], 0.12)
	_roof(&"sheet", Vector3(0, 3.3, 0.4), Vector3(14.8, 0.2, 9.4))
	_box(&"red", Vector3(0, 0.55, d + 0.11), Vector3(14.0, 0.3, 0.03), false)
	_box(&"red", Vector3(0, 3.35, 5.12), Vector3(14.9, 0.4, 0.06), false)
	_box(&"red", Vector3(0, 4.15, 3.4), Vector3(6.4, 1.2, 0.2))
	_text("DESERT DINER", Vector3(0, 4.15, 3.51), 0.74, Color(1.0, 0.93, 0.78))
	_text("DESERT DINER", Vector3(0, 4.15, 3.29), 0.74, Color(1.0, 0.93, 0.78), PI)
	_box(&"wood", Vector3(-2.0, 0.6, -0.5), Vector3(7.6, 1.0, 0.6))
	_box(&"red", Vector3(-2.0, 1.12, -0.5), Vector3(7.8, 0.06, 0.8), false)
	for i in 5:
		_prop(&"bar_stool", Vector3(-5.0 + i * 1.45, 0.1, 0.35))
	for i in 2:
		_prop(&"wooden_table", Vector3(3.9, 0.1, 2.4 - i * 2.4), 0.0)
		_prop(&"plastic_chair", Vector3(2.8, 0.1, 2.4 - i * 2.4), -PI * 0.5)
		_prop(&"plastic_chair", Vector3(5.2, 0.1, 2.4 - i * 2.4), PI * 0.5)
	_prop(&"stove", Vector3(-3.0, 0.1, -3.4), 0.0)
	_prop(&"steel_shelves", Vector3(-5.4, 0.1, -3.55), 0.0)
	_prop(&"cabinet", Vector3(0.4, 0.1, -3.5), 0.0)
	for x: float in [-4.5, 0.0, 4.5]:
		_lamp(Vector3(x, 3.1, 1.4))
	_lamp(Vector3(-2.0, 3.1, -3.0))
	_machine(Vector3(-6.3, 0.1, 3.0), &"yellow", "LUCKY 7", Vector3(0.8, 1.7, 0.7))
	_machine(Vector3(0.6, 0.1, 4.6), &"teal", "CASH", Vector3(0.75, 1.6, 0.6))
	_machine(Vector3(-0.7, 0.1, 4.65), &"red", "COLD DRINKS")
	_prop(&"trash_can", Vector3(7.8, 0, 3.4))
	_prop(&"trashbag", Vector3(7.7, 0, -3.0), 0.5)
	_prop(&"trash_can_rusty", Vector3(7.8, 0, -1.8))


func _fuel() -> void:
	_apron(&"fuel", 22.0, -7.4)
	_machine(Vector3(2.9, 0, -7.35), &"red", "COLD DRINKS")
	_prop(&"trash_can", Vector3(5.2, 0, -8.2))
	_prop(&"trash_can_rusty", Vector3(-5.4, 0, -9.0))
	_prop(&"drum_red", Vector3(-6.1, 0, -10.2), 0.5)
	_prop(&"gas_bottle", Vector3(5.1, 0, -9.6))
	_prop(&"tire", Vector3(-5.3, 0, -11.2))
	_box(&"red", Vector3(-7.6, 0.55, 0.0), Vector3(0.7, 1.1, 0.5))
	_box(&"dark", Vector3(-7.6, 0.8, 0.26), Vector3(0.4, 0.3, 0.02), false)
	_text("CANS", Vector3(-7.6, 0.5, 0.262), 0.16)


func _radio() -> void:
	var legs := 1.7
	var top := 34.0
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_of(&"red").tube(PackedVector3Array([Vector3(x * legs, 0, z * legs), Vector3(x * 0.25, top, z * 0.25)]), 0.07, 6)
			_box(&"slab", Vector3(x * legs, 0.15, z * legs), Vector3(0.6, 0.3, 0.6))
	for i in 11:
		var low := i / 11.0
		var high := (i + 1) / 11.0
		var a := lerpf(legs, 0.25, low)
		var b := lerpf(legs, 0.25, high)
		var paint: StringName = &"white" if i % 2 == 0 else &"red"
		for k in 4:
			var turn := Basis(Vector3.UP, k * PI * 0.5)
			_of(paint).tube(PackedVector3Array([turn * Vector3(-a, low * top, a), turn * Vector3(b, high * top, b)]), 0.03, 4)
			_of(paint).tube(PackedVector3Array([turn * Vector3(-b, high * top, b), turn * Vector3(b, high * top, b)]), 0.03, 4)
	_block(Vector3(0, 3, 0), Vector3(3.0, 6, 3.0))
	_of(&"steel").tube(PackedVector3Array([Vector3(0, top, 0), Vector3(0, top + 5.0, 0)]), 0.04, 6)
	_box(&"red lamp", Vector3(0, top + 0.2, 0), Vector3(0.3, 0.4, 0.3), false)
	_box(&"slab", Vector3(6.5, 0, 0), Vector3(5.0, 0.2, 4.0))
	_wall(&"block", Vector2(4.2, 1.8), Vector2(8.8, 1.8), 2.6, [[1.3, 1.05, 0.0, 2.1], [3.2, 1.2, 1.0, 1.9]])
	_wall(&"block", Vector2(4.2, -1.8), Vector2(8.8, -1.8), 2.6)
	_wall(&"block", Vector2(4.2, -1.8), Vector2(4.2, 1.8), 2.6)
	_wall(&"block", Vector2(8.8, -1.8), Vector2(8.8, 1.8), 2.6)
	_roof(&"sheet", Vector3(6.5, 2.7, 0), Vector3(5.2, 0.16, 4.2))
	_lamp(Vector3(6.5, 2.55, 0))
	_prop(&"generator", Vector3(7.9, 0.1, 0.9), 0.0)
	_box(&"steel", Vector3(6.2, 0.95, -1.4), Vector3(1.7, 1.7, 0.55))
	_box(&"screen", Vector3(5.9, 1.35, -1.12), Vector3(0.6, 0.4, 0.02), false)
	_box(&"red lamp", Vector3(6.7, 1.45, -1.12), Vector3(0.07, 0.07, 0.03), false)
	_prop(&"steel_shelves", Vector3(8.2, 0.1, -1.4), 0.0)
	for i in 4:
		for side: float in [-1.0, 1.0]:
			_prop(&"fence", Vector3(-5.0 + i * 3.3 if side < 0.0 or i != 2 else 1.6, 0, side * 6.0), 0.0)


func _water() -> void:
	for k in 4:
		var turn := Basis(Vector3.UP, PI * 0.25 + k * PI * 0.5)
		_of(&"steel").tube(PackedVector3Array([turn * Vector3(3.2, 0, 0), turn * Vector3(2.4, 9.5, 0)]), 0.13, 8)
		_box(&"slab", turn * Vector3(3.2, 0.15, 0), Vector3(0.8, 0.3, 0.8))
		_block(turn * Vector3(3.0, 1.5, 0), Vector3(0.3, 3.0, 0.3))
		var next := Basis(Vector3.UP, PI * 0.75 + k * PI * 0.5)
		for y: float in [0.0, 4.6]:
			var out := 3.2 - y * 0.084
			var up := 3.2 - (y + 4.6) * 0.084
			_of(&"rust").tube(PackedVector3Array([turn * Vector3(out, y + 0.1, 0), next * Vector3(up, y + 4.6, 0)]), 0.035, 5)
			_of(&"rust").tube(PackedVector3Array([next * Vector3(out, y + 0.1, 0), turn * Vector3(up, y + 4.6, 0)]), 0.035, 5)
	_of(&"rust").lathe(PackedVector2Array([Vector2(0.0, 9.2), Vector2(2.0, 9.5), Vector2(3.0, 10.4), Vector2(3.0, 14.4), Vector2(3.15, 14.5), Vector2(0.0, 16.0)]), Vector3.ZERO, Vector3.UP, 28)
	_block(Vector3(0, 12, 0), Vector3(5, 5, 5))
	_text("WATER", Vector3(0, 12.6, 3.06), 1.5, Color(0.92, 0.88, 0.78))
	_of(&"steel").tube(PackedVector3Array([Vector3(0, 9.3, 0), Vector3(0, 0, 0)]), 0.11, 8)
	_block(Vector3(0, 2, 0), Vector3(0.3, 4, 0.3))
	_of(&"steel").tube(PackedVector3Array([Vector3(0, 1.0, 0), Vector3(0, 1.0, 0.5), Vector3(0, 0.88, 0.56)]), 0.035, 8)
	_of(&"red").cylinder(Vector3(0, 1.06, 0.36), Vector3.UP, 0.07, 0.02, 12)
	_prop(&"drum_plastic", Vector3(1.3, 0, 1.0))
	_prop(&"crate", Vector3(-1.6, 0, -0.6), 0.4)


func _tent(at: Vector3, turn: float, cloth: StringName) -> void:
	var place := Transform3D(Basis(Vector3.UP, turn), at)
	var b := _of(cloth)
	for side: float in [-1.0, 1.0]:
		b.quad(place * Vector3(0, 1.35, -1.2 * side), place * Vector3(0, 1.35, 1.2 * side), place * Vector3(1.0 * side, 0, 1.3 * side), place * Vector3(1.0 * side, 0, -1.3 * side))
		b.quad(place * Vector3(0, 1.33, 1.2 * side), place * Vector3(0, 1.35, -1.2 * side), place * Vector3(0.98 * side, 0, -1.3 * side), place * Vector3(0.98 * side, 0, 1.3 * side))
		for z: float in [-1.0, 1.0]:
			_box(&"gray wood", place * Vector3(0, 0.68, 1.22 * z), Vector3(0.05, 1.36, 0.05), false)
		_block(place * Vector3(0.55 * side, 0.6, 0), Vector3(0.08, 1.4, 2.5), place.basis * Basis(Vector3.BACK, 0.62 * side))
	b.quad(place * Vector3(-0.95, 0.02, -1.25), place * Vector3(0.95, 0.02, -1.25), place * Vector3(0.95, 0.02, 1.25), place * Vector3(-0.95, 0.02, 1.25))
	b.quad(place * Vector3(-1.0, 0, -1.22), place * Vector3(1.0, 0, -1.22), place * Vector3(0, 1.33, -1.18), place * Vector3(0, 1.33, -1.18))


func _camp() -> void:
	_tent(Vector3(-3.4, 0, -2.4), 0.5, &"canvas")
	_tent(Vector3(3.2, 0, -3.0), -0.4, &"blue canvas")
	_prop(&"fire_pit", Vector3(0, 0, 1.4))
	_prop(&"dead_trunk", Vector3(-6.6, 0, 1.8), 1.0)
	_prop(&"plastic_chair", Vector3(1.8, 0, 2.6), 2.2)
	_prop(&"crate", Vector3(-1.9, 0, 2.7), 0.6)
	_prop(&"gas_bottle", Vector3(4.9, 0, -0.9))
	_prop(&"generator", Vector3(6.0, 0, -2.0), 0.6)


func _graves() -> void:
	for i in 10:
		var at := Vector3(-6.0 + (i % 5) * 3.0, 0, -3.4 + (i / 5) * 5.0)
		if i % 3 == 1:
			_box(&"stone", at + Vector3(0, 0.45, 0), Vector3(0.62, 0.9, 0.14))
		else:
			_box(&"gray wood", at + Vector3(0, 0.55, 0), Vector3(0.1, 1.1, 0.08))
			_box(&"gray wood", at + Vector3(0, 0.78, 0), Vector3(0.55, 0.1, 0.07), false)
		_of(&"stone").rounded(at + Vector3(0, 0.02, 1.1), Vector3(0.9, 0.24, 1.9), 0.11)
	for i in 6:
		_prop(&"fence", Vector3(-8.3 + i * 3.3, 0, -6.6), 0.0)
	_prop(&"dead_trunk", Vector3(7.8, 0, -4.4), 0.4, 2.0)
	_box(&"stone", Vector3(8.0, 1.2, 3.4), Vector3(2.6, 2.4, 3.0))
	_box(&"stone", Vector3(8.0, 2.5, 3.4), Vector3(3.0, 0.25, 3.4))
	_box(&"rust", Vector3(6.68, 1.0, 3.4), Vector3(0.05, 1.9, 1.0), false)


func _dump() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	_prop(&"covered_car", Vector3(-7.0, 0, -4.0), 0.4)
	for i in 26:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 3.0
		var kinds: Array[StringName] = [&"trashbag", &"tire", &"drum_red", &"trashbag", &"drum_plastic", &"crate", &"tire", &"carton"]
		_prop(kinds[i % kinds.size()], Vector3(cos(a) * r * 1.5 + 1.0, 0, sin(a) * r - 5.0), rng.randf() * TAU, rng.randf_range(0.9, 1.2), i % 2 == 0)
	_prop(&"sofa", Vector3(6.6, 0, 1.2), -0.7)
	_prop(&"television", Vector3(4.4, 0, 1.6), 0.5)
	_prop(&"stove", Vector3(-3.6, 0, 1.0), 0.3)
	_box(&"steel", Vector3(-9.6, 0.7, 2.6), Vector3(3.4, 1.3, 1.7))
	_box(&"teal", Vector3(-9.6, 1.4, 2.6), Vector3(3.5, 0.12, 1.8))


func _wreck() -> void:
	_prop(&"barrier", Vector3(-4.6, 0, 4.4), 0.3)
	_prop(&"tire", Vector3(3.4, 0, 1.6), 0.9)


func _bus() -> void:
	_box(&"slab", Vector3(0, 0.03, 0), Vector3(5.0, 0.16, 2.6))
	_wall(&"block", Vector2(-2.1, -1.0), Vector2(2.1, -1.0), 2.3)
	_wall(&"block", Vector2(-2.1, -1.0), Vector2(-2.1, 0.7), 2.3)
	_wall(&"block", Vector2(2.1, -1.0), Vector2(2.1, 0.7), 2.3)
	_roof(&"sheet", Vector3(0, 2.38, 0.05), Vector3(4.8, 0.12, 2.7))
	_box(&"gray wood", Vector3(-0.4, 0.5, -0.62), Vector3(2.6, 0.07, 0.42))
	for x: float in [-1.5, 0.7]:
		_box(&"dark", Vector3(x, 0.28, -0.62), Vector3(0.07, 0.4, 0.36), false)
	_prop(&"payphone", Vector3(1.55, 0.95, -0.88), 0.0, 1.0, false)
	_lamp(Vector3(0, 2.28, 0.2))
	_box(&"steel", Vector3(3.6, 1.4, 1.6), Vector3(0.07, 2.8, 0.07))
	_box(&"yellow", Vector3(3.6, 2.55, 1.6), Vector3(0.05, 0.55, 0.55), false)
	_prop(&"trash_can", Vector3(-3.0, 0, 0.3))


func _board() -> void:
	for x: float in [-4.0, 0.0, 4.0]:
		_box(&"gray wood", Vector3(x, 2.9, -0.2), Vector3(0.3, 5.8, 0.3))
	_box(&"gray wood", Vector3(0, 4.6, 0.02), Vector3(10.2, 4.2, 0.12), false)
	_box(&"white", Vector3(0, 4.6, 0.1), Vector3(9.8, 3.8, 0.06), false)


func _mines() -> void:
	for k in 16:
		var a := k / 16.0 * TAU
		_prop(&"fence_post", Vector3(cos(a) * 15.0, 0, sin(a) * 15.0), a)
	for k in 5:
		var a := (k + 0.5) / 5.0 * TAU
		var turn := PI * 0.5 - a
		var at := Vector3(cos(a) * 15.3, 0, sin(a) * 15.3)
		_box(&"gray wood", at + Vector3(0, 0.7, 0), Vector3(0.07, 1.4, 0.07), false)
		var out := Vector3(cos(a), 0, sin(a))
		_of(&"red").quad(at + out * 0.05 + Vector3(-out.z * -0.45, 1.6, out.x * -0.45), at + out * 0.05 + Vector3(-out.z * 0.45, 1.6, out.x * 0.45), at + out * 0.05 + Vector3(-out.z * 0.45, 1.05, out.x * 0.45), at + out * 0.05 + Vector3(-out.z * -0.45, 1.05, out.x * -0.45))
		_text("DANGER\nMINES", at + out * 0.07 + Vector3(0, 1.32, 0), 0.2, Color(1.0, 0.93, 0.8), turn)
	_box(&"slab", Vector3(0, 0.05, 0), Vector3(3.4, 0.14, 3.4))


func _ramp() -> void:
	var b := _of(&"gray wood")
	var rise := 2.3
	var length := 9.0
	var half := 2.4
	# Along the road: up towards the direction out (local +X or -X is turned by RoadPlace)
	b.quad(Vector3(-length * 0.5, 0.0, half), Vector3(length * 0.5, rise, half), Vector3(length * 0.5, rise, -half), Vector3(-length * 0.5, 0.0, -half))
	b.quad(Vector3(length * 0.5, rise, half), Vector3(-length * 0.5, 0.0, half), Vector3(-length * 0.5, 0.0, -half), Vector3(length * 0.5, rise, -half))
	var tilt := atan2(rise, length)
	_block(Vector3(0, rise * 0.5, 0) + Basis(Vector3.BACK, tilt) * Vector3(0, -0.11, 0), Vector3(Vector2(rise, length).length(), 0.2, half * 2.0), Basis(Vector3.BACK, tilt))
	for x: float in [-1.5, 1.0, 3.6]:
		for z: float in [-half + 0.2, half - 0.2]:
			var high := rise * (x / length + 0.5) - 0.06
			_box(&"gray wood", Vector3(x, high * 0.5, z), Vector3(0.18, high, 0.18), false)
	for i in 5:
		_prop(&"drum_red" if i % 2 else &"drum_blue", Vector3(9.0 + (i % 3) * 0.75, 0, -1.2 + (i / 3) * 1.1), i * 0.7, 1.0, false)
	_box(&"gray wood", Vector3(-7.0, 0.9, half + 1.4), Vector3(0.1, 1.8, 0.1))
	_box(&"yellow", Vector3(-7.0, 1.7, half + 1.46), Vector3(1.9, 0.8, 0.05), false)
	_text("JUMP!", Vector3(-7.0, 1.7, half + 1.5), 0.55, Color(0.1, 0.08, 0.05))
