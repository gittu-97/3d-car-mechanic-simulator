class_name DesertChunk
extends Node3D
## 256 m of the desert: sand, road, power line, rocks and plants. The numbers are worked out by a worker
## thread (Work.run), only the nodes are made on the main thread (build).

const CELL := 4.0
const COLS := 129  ## points across
const ROWS := 65  ## points along the road
const VIEW := 170.0  ## m at which small plants are gone
const SOLID: Array[StringName] = [&"boulders", &"boulder_tall", &"boulder_flat", &"boulder_dark", &"outcrop", &"quiver_tree", &"dead_trunk"]
## name: [how many at most in a chunk, nearest to the road, farthest, smallest, largest]
const SCATTER := {
	&"scrub_c": [110, 6.5, 95.0, 1.7, 3.4], &"scrub_b": [36, 7.0, 95.0, 1.6, 3.2], &"scrub_a": [10, 7.5, 90.0, 1.5, 3.0], &"dry_shrub": [14, 7.0, 80.0, 0.7, 1.2],
	&"dry_branch": [8, 6.0, 60.0, 0.9, 2.0], &"boulders": [3, 12.0, 170.0, 0.8, 1.8], &"boulder_tall": [3, 14.0, 190.0, 0.6, 2.2],
	&"boulder_flat": [6, 9.0, 160.0, 0.7, 2.4], &"boulder_dark": [6, 9.0, 170.0, 0.7, 2.6], &"outcrop": [2, 38.0, 200.0, 0.8, 2.0],
	&"quiver_tree": [3, 13.0, 130.0, 2.1, 3.6], &"dead_trunk": [2, 11.0, 110.0, 0.8, 1.5],
}
const LOD_STEPS := {0.45: 2, 1.6: 4}  ## size of the error in metres: every how many points are left

static var sand: ShaderMaterial
static var _shapes: Dictionary[StringName, Shape3D] = {}
static var _mesas: Array[Mesh] = []
static var _mesa_shapes: Array[Shape3D] = []


## What one worker thread makes.
class Work:
	var map: DesertMap
	var index: int
	var arrays := []
	var lods := {}
	var heights := PackedFloat32Array()
	var plants: Dictionary[StringName, Array] = {}
	var mesas: Array[Transform3D] = []
	var road := MeshBuilder.new()
	var paint := MeshBuilder.new()
	var wires := MeshBuilder.new()
	var poles: Array[Transform3D] = []
	var near: Array[DesertMap.Place]

	func _init(p_map: DesertMap, p_index: int) -> void:
		map = p_map
		index = p_index

	func run() -> void:
		var from := index * DesertMap.CHUNK
		near = map.places_between(from - 8.0, from + DesertMap.CHUNK + 8.0)
		_land(from)
		_scatter(from)
		if index >= 0:
			_road(from)
			_power(from)

	func _land(from: float) -> void:
		var wide := COLS + 2  # one more all around, for the slopes at the edges
		var grid := PackedFloat32Array()
		grid.resize(wide * (ROWS + 2))
		for r in ROWS + 2:
			var s := from + (r - 1) * CELL
			var middle := map.road_x(s)
			for c in wide:
				grid[r * wide + c] = map.height((c - 1) * CELL - DesertMap.HALF_WIDTH, s, near, middle)
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		points.resize(COLS * ROWS)
		normals.resize(COLS * ROWS)
		colors.resize(COLS * ROWS)
		heights.resize(COLS * ROWS)
		for r in ROWS:
			var s := from + r * CELL
			var middle := map.road_x(s)
			for c in COLS:
				var here := (r + 1) * wide + c + 1
				var i := r * COLS + c
				var x := c * CELL - DesertMap.HALF_WIDTH
				points[i] = Vector3(x, grid[here], -r * CELL)
				normals[i] = Vector3(grid[here - 1] - grid[here + 1], 2.0 * CELL, grid[here + wide] - grid[here - wide]).normalized()
				colors[i] = Color(smoothstep(12.0, 4.0, absf(x - middle)), 0, 0)
				# The height map counts its rows the other way round
				heights[(ROWS - 1 - r) * COLS + c] = grid[here] / CELL
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = _triangles(1)
		for error: float in LOD_STEPS:
			lods[error] = _triangles(LOD_STEPS[error])

	func _triangles(step: int) -> PackedInt32Array:
		var result := PackedInt32Array()
		for r in range(0, ROWS - 1, step):
			for c in range(0, COLS - 1, step):
				var a := r * COLS + c
				var b := a + step * COLS
				result.append_array([a, b, a + step, a + step, b, b + step])
		return result

	func _open(x: float, s: float, room: float) -> bool:
		if absf(x - map.road_x(s)) < 5.5 + room or absf(x) > DesertMap.HALF_WIDTH - 30.0:
			return false
		for spot in near:
			if Vector2(x - spot.x, s - spot.s).length() < spot.radius + room:
				return false
		return true

	func _scatter(from: float) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([map.number, index, "scatter"])
		for kind: StringName in SCATTER:
			var data: Array = SCATTER[kind]
			var places: Array[Transform3D] = []
			for i: int in data[0]:
				var s := from + rng.randf() * DesertMap.CHUNK
				var beside := lerpf(data[1], data[2], pow(rng.randf(), 1.5)) * (1.0 if rng.randf() < 0.5 else -1.0)
				var size := rng.randf_range(data[3], data[4])
				var turn := rng.randf() * TAU
				var lean := Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.12, 0.12))
				var x := map.road_x(s) + beside
				if (kind in SOLID and rng.randf() < 0.35) or not _open(x, s, size * 0.8 if kind in SOLID else 0.3):
					continue
				var y := map.height(x, s, near) - (0.18 * size if kind in SOLID else 0.03)
				if kind == &"outcrop":
					y -= 0.6 * size
				var basis := Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
				if kind != &"outcrop":
					basis = Basis.from_euler(Vector3(lean.x, 0, lean.y)) * basis
				places.append(Transform3D(basis, Vector3(x, y, from - s)))
			if not places.is_empty():
				plants[kind] = places
		for side: float in [-1.0, 1.0]:
			if rng.randf() < 0.42:
				var size := rng.randf_range(0.7, 1.7)
				var at := Vector3(side * rng.randf_range(430.0, 1150.0), -4.0, -rng.randf() * DesertMap.CHUNK)
				mesas.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.6, 1.1), size)), at))

	func _road(from: float) -> void:
		const STEPS := 32
		var points := PackedVector2Array()
		var sides := PackedVector2Array()
		for i in STEPS + 1:
			var s := from + i * DesertMap.CHUNK / STEPS
			points.append(Vector2(map.road_x(s), from - s))
			sides.append(-Vector2(4.0, map.road_x(s + 2.0) - map.road_x(s - 2.0)).normalized())  # to the left, so that the top is the front
		# The same wheel tracks and dusty edges as the streets of the city
		var half := DesertMap.ROAD * 0.5
		var lane := half * 0.5
		var stops := [[-half, 1.35], [-half + 0.5, 1.1], [-lane - 0.8, 0.88], [-lane, 1.0], [-lane + 0.8, 0.88], [0.0, 1.12],
				[lane - 0.8, 0.88], [lane, 1.0], [lane + 0.8, 0.88], [half - 0.5, 1.1], [half, 1.35]]
		for i in stops.size() - 1:
			_ribbon(road, points, sides, stops[i][0], stops[i + 1][0], 0.0)
			road.shade_pairs((STEPS + 1) * 2, stops[i][1], stops[i + 1][1])
		for edge: float in [-half + 0.3, half - 0.3]:
			_ribbon(paint, points, sides, edge - 0.06, edge + 0.06, 0.008)
		for k in int(DesertMap.CHUNK / 8.0):
			var s := from + k * 8.0
			var a := Vector3(map.road_x(s), 0.008, from - s)
			var b := Vector3(map.road_x(s + 3.0), 0.008, from - s - 3.0)
			var out := Vector3(0.07, 0, 0)
			paint.quad(a + out, a - out, b - out, b + out)

	func _ribbon(builder: MeshBuilder, points: PackedVector2Array, sides: PackedVector2Array, left: float, right: float, y: float) -> void:
		var last := points.size() - 1
		builder.patch(func(u: float, v: float) -> Vector3:
			var i := roundi(v * last)
			var p := points[i] + sides[i] * lerpf(left, right, u)
			return Vector3(p.x, y, p.y), 1, last)

	func _power(from: float) -> void:
		var first := roundi(from / DesertMap.POLE_STEP)
		for k in range(first, first + roundi(DesertMap.CHUNK / DesertMap.POLE_STEP)):
			var s := map.pole(k)
			var next := map.pole(k + 1)
			var a := Vector3(map.pole_x(s), 0, from - s)
			var b := Vector3(map.pole_x(next), 0, from - next)
			poles.append(Transform3D(Basis(Vector3.UP, map.heading(s)), a))
			for out: float in [-0.52, 0.0, 0.52]:
				var line := PackedVector3Array()
				for i in 7:
					var t := i / 6.0
					line.append(a.lerp(b, t) + Vector3(out, 5.85 - 3.2 * t * (1.0 - t), 0))
				wires.tube(line, 0.013, 3)


static func sand_material() -> ShaderMaterial:
	if sand == null:
		sand = ShaderMaterial.new()
		sand.shader = load("res://assets/shaders/sand.gdshader")
		sand.set_shader_parameter(&"sand", Surfaces.picture("sand"))
		sand.set_shader_parameter(&"bumps", Surfaces.picture("sand_n"))
		sand.set_shader_parameter(&"gloss", Surfaces.picture("sand_r"))
		sand.set_shader_parameter(&"noise", Surfaces.noise())
	return sand


## Solid form of a rock or trunk, the same for every copy.
static func shape_of(kind: StringName) -> Shape3D:
	if not _shapes.has(kind):
		if kind in [&"quiver_tree", &"dead_trunk"]:
			var trunk := CylinderShape3D.new()
			trunk.radius = 0.11
			trunk.height = 1.4
			_shapes[kind] = trunk
		else:
			_shapes[kind] = Props.mesh(kind).create_convex_shape(true, true)
	return _shapes[kind]


## Table mountains, in a few forms.
static func mesa(i: int) -> Mesh:
	if _mesas.is_empty():
		var noise := FastNoiseLite.new()
		noise.frequency = 0.013
		noise.fractal_octaves = 4
		var rock := Surfaces.make(&"mesa", Color(1.25, 0.92, 0.72), false, 0.0, 1.0, 1.4)
		for form in 3:
			noise.seed = form + 5
			var stretch: Vector2 = [Vector2(1.7, 0.8), Vector2(1.0, 1.0), Vector2(2.4, 0.7)][form]
			# Rubble at the foot, a steep wall, a flat top
			var profile := [Vector2(118, 0), Vector2(98, 12), Vector2(80, 28), Vector2(70, 36), Vector2(65, 50), Vector2(63, 66), Vector2(60, 80), Vector2(56, 86), Vector2(30, 89), Vector2(0, 90)]
			var b := MeshBuilder.new()
			b.patch(func(u: float, v: float) -> Vector3:
				var p: Vector2 = profile[roundi(v * (profile.size() - 1))]
				var way := Vector2.from_angle(u * TAU)
				var rough := 1.0 + 0.55 * noise.get_noise_3d(way.x * 90.0, p.y * 0.35, way.y * 90.0)
				return Vector3(way.x * p.x * rough * stretch.x, p.y * (1.0 + 0.12 * noise.get_noise_2d(way.x * 60.0, way.y * 60.0)), way.y * p.x * rough * stretch.y), 56, profile.size() - 1)
			_mesas.append(b.mesh(rock))
	return _mesas[i % _mesas.size()]


static func mesa_shape(i: int) -> Shape3D:
	if _mesa_shapes.is_empty():
		for form in 3:
			_mesa_shapes.append(mesa(form).create_convex_shape(true, true))
	return _mesa_shapes[i % _mesa_shapes.size()]


func build(work: Work, surface: DesertSurface) -> void:
	name = "Chunk %d" % work.index
	var land := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, work.arrays, [], work.lods)
	mesh.surface_set_material(0, sand_material())
	land.mesh = mesh
	land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PlanarMirror.lay(land)
	add_child(land)

	var body := StaticBody3D.new()
	body.name = "Land"
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface_map", surface)
	var ground := CollisionShape3D.new()
	var field := HeightMapShape3D.new()
	field.map_width = COLS
	field.map_depth = ROWS
	field.map_data = work.heights
	ground.shape = field
	ground.scale = Vector3.ONE * CELL
	ground.position.z = -DesertMap.CHUNK * 0.5
	body.add_child(ground)
	add_child(body)

	var things := StaticBody3D.new()
	things.name = "Things"
	things.collision_layer = Layers.WORLD
	things.set_meta(&"surface", SurfaceMap.Kind.CONCRETE)
	add_child(things)
	for kind in work.plants:
		_plant(kind, work.plants[kind], things)
	for i in work.mesas.size():
		var node := MeshInstance3D.new()
		node.mesh = mesa(work.index * 7 + i * 3)
		node.transform = work.mesas[i]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_solid(things, mesa_shape(work.index * 7 + i * 3), work.mesas[i])
	if work.index < 0:
		return
	PlanarMirror.lay(work.road.instance(_road_material(), self, "Road"))
	PlanarMirror.lay(work.paint.instance(_paint_material(), self, "Markings"))
	var wire := work.wires.instance(_wire_material(), self, "Wires")
	wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wire.visibility_range_end = 400.0
	Props.many(self, &"power_pole", work.poles)
	var post := CylinderShape3D.new()
	post.radius = 0.12
	post.height = 6.0
	for place in work.poles:
		_solid(things, post, Transform3D(Basis.IDENTITY, place.origin + Vector3(0, 3, 0)))


static var _materials: Array[Material] = []

static func _prepare() -> void:
	if _materials.is_empty():
		_materials = [Surfaces.street(&"oldasphalt", Color(1.12, 1.06, 0.98)), MeshBuilder.material(Color(0.7, 0.66, 0.56), 0.9), MeshBuilder.material(Color(0.05, 0.05, 0.05), 0.6)]


## The land was moved: the pattern of the road stays where it is on it.
static func tell_shift(shift: float) -> void:
	_prepare()
	for one: ShaderMaterial in [_materials[0], RoadShells.material(&"apron")]:
		one.set_shader_parameter(&"along", shift)


static func _road_material() -> Material:
	_prepare()
	return _materials[0]


static func _paint_material() -> Material:
	_prepare()
	return _materials[1]


static func _wire_material() -> Material:
	_prepare()
	return _materials[2]


func _solid(body: StaticBody3D, shape: Shape3D, at: Transform3D) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = at
	body.add_child(node)


## Plants are drawn in groups of half a chunk, because a group is hidden as a whole.
func _plant(kind: StringName, places: Array, body: StaticBody3D) -> void:
	var solid := kind in SOLID
	var halves: Array[Array] = [[], []]
	for place: Transform3D in places:
		halves[int(place.origin.z < -DesertMap.CHUNK * 0.5)].append(place)
		if solid:
			var up := 0.7 if kind == &"quiver_tree" or kind == &"dead_trunk" else 0.0
			_solid(body, shape_of(kind), place.translated_local(Vector3(0, up, 0)))
	for half in halves:
		if half.is_empty():
			continue
		var typed: Array[Transform3D] = []
		typed.assign(half)
		var node := Props.many(self, kind, typed, 0.0 if solid else VIEW)
		if not solid:
			node.visibility_range_end_margin = 20.0
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			node.layers = 2 if kind != &"scrub_a" else 1
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind == &"dry_branch" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
