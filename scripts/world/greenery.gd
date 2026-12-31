class_name Greenery
extends Node3D
## Grass tufts, bushes and conifers. Drawn in chunks that disappear with distance.

const CHUNK := 40.0
const GRASS_RANGE := 62.0
const TUFTS := 230  ## per chunk
const TREES := 260
const TREE_CELL := 110.0  ## trees are drawn in larger chunks, at any distance
const NEAR_CELL := 36.0  ## in smaller ones where a simpler tree takes over with distance
const NEAR_RANGE := 75.0
const EXTRA_TUFTS := 620  ## more grass per chunk on medium and high

var surfaces: SurfaceMap
var _rng := RandomNumberGenerator.new()
var _extra: Array[Node3D] = []


func _ready() -> void:
	_rng.seed = 88
	var grass := tuft_mesh(Meadow.material(0.0))
	var conifer := conifer_mesh()
	var more := RandomNumberGenerator.new()  # its own numbers, so that every tree stays where it was
	more.seed = 21
	var bush := _bush_mesh()
	var half := int(World.HALF / CHUNK)
	for cz in range(-half, half):
		for cx in range(-half, half):
			var corner := Vector2(cx, cz) * CHUNK
			var tufts: Array[Transform3D] = []
			for i in TUFTS:
				var p := corner + Vector2(_rng.randf(), _rng.randf()) * CHUNK
				if surfaces.is_open_grass(p, 1):
					tufts.append(_spot(p, 0.7, 1.5))
			if tufts.size() > 20:
				_chunk(grass, tufts, corner, GRASS_RANGE)
			var dense: Array[Transform3D] = []
			for i in EXTRA_TUFTS:
				var p := corner + Vector2(more.randf(), more.randf()) * CHUNK
				if surfaces.is_open_grass(p, 1):
					dense.append(Transform3D(Basis(Vector3.UP, more.randf() * TAU).scaled(Vector3.ONE * more.randf_range(0.45, 1.1)), Vector3(p.x, -0.03, p.y)))
			if dense.size() > 20:
				_extra.append(_chunk(grass, dense, corner, GRASS_RANGE))
	var trees: Array[Transform3D] = []
	var bushes: Array[Transform3D] = []
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	add_child(body)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.2
	trunk.height = 3.0
	var tries := 0
	while trees.size() < TREES and tries < 6000:
		tries += 1
		var p := Vector2(_rng.randf_range(-428, 428), _rng.randf_range(-428, 428))
		if surfaces.is_open_grass(p, 5):
			trees.append(_spot(p, 0.8, 1.7))
			var node := CollisionShape3D.new()
			node.shape = trunk
			node.position = Vector3(p.x, 1.5, p.y)
			body.add_child(node)
			if trees.size() % 2 == 0:
				var beside := p + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.5, 3.5)
				if surfaces.is_open_grass(beside, 2):
					bushes.append(_spot(beside, 0.6, 1.4))
	scatter(self, conifer, trees, null, Imposters.Kind.CONIFER)
	scatter(self, bush, bushes, null, -1, 170.0)
	Settings.changed.connect(_apply_graphics)
	_apply_graphics()


func _apply_graphics() -> void:
	for node in _extra:
		node.visible = Settings.graphics > 0


## Draws many copies of a mesh in square cells, so that those out of view cost nothing.
## With a `far_shape`, that one is drawn instead beyond NEAR_RANGE; with a `picture`, a flat picture of the plant.
static func scatter(parent: Node3D, shape: ArrayMesh, places: Array[Transform3D], far_shape: ArrayMesh = null, picture := -1, view := 0.0) -> void:
	var size := NEAR_CELL if far_shape or picture >= 0 else TREE_CELL
	var cells := {}
	for place in places:
		var cell := Vector2i((Vector2(place.origin.x, place.origin.z) / size).floor())
		if not cells.has(cell):
			cells[cell] = [] as Array[Transform3D]
		cells[cell].append(place)
	for cell: Vector2i in cells:
		var middle := Vector3(cell.x + 0.5, 0, cell.y + 0.5) * size
		var node := _instances(shape, cells[cell], middle)
		parent.add_child(node)
		node.visibility_range_end = view
		if picture >= 0:
			node.visibility_range_end = NEAR_RANGE
			# The engine measures the distance to the middle of the box around the group
			var group := (parent.transform if parent.is_inside_tree() else Transform3D.IDENTITY) * (middle + node.get_aabb().get_center())
			for place: Transform3D in cells[cell]:
				Imposters.add(place, shade_of(place.origin), group, picture as Imposters.Kind)
		if far_shape:
			node.visibility_range_end = NEAR_RANGE
			var far := _instances(far_shape, cells[cell], middle)
			far.visibility_range_begin = NEAR_RANGE
			parent.add_child(far)


static func shade_of(at: Vector3) -> Color:
	var shade := fposmod(at.x * 12.9898 + at.z * 78.233, 1.0)
	return Color(0.8 + 0.5 * shade, 0.9 + 0.2 * shade, 0.75 + 0.3 * fposmod(shade * 7.0, 1.0))


static func _instances(shape: ArrayMesh, places: Array[Transform3D], middle: Vector3) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = shape
	multi.instance_count = places.size()
	for i in places.size():
		# Every plant has its own shade
		multi.set_instance_color(i, shade_of(places[i].origin))
		multi.set_instance_transform(i, places[i].translated(-middle))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.position = middle
	return node


func _spot(p: Vector2, low: float, high: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(low, high)), Vector3(p.x, -0.03, p.y))


func _chunk(shape: ArrayMesh, places: Array[Transform3D], corner: Vector2, view: float) -> Node3D:
	var node := _instances(shape, places, Vector3(corner.x + CHUNK * 0.5, 0, corner.y + CHUNK * 0.5))
	node.visibility_range_end = view
	node.layers = 2
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


static func tuft_mesh(mat: Material) -> ArrayMesh:
	var b := MeshBuilder.new()
	for i in 3:
		var side := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 3.0 + 0.3)
		var lean := side.cross(Vector3.UP) * (0.05 if i % 2 else -0.05)
		b.tinted(Color(1, 1, 1, 0)).card(side.cross(Vector3.UP) * 0.05 * (i - 1), Vector3(0, 0.22, 0) + lean, side * 0.42, Vector3.UP, Color.WHITE)
	return b.mesh(mat, true)


static func _scattered(i: int, count: int) -> Vector3:
	var y := 1.0 - 2.0 * (i + 0.5) / count
	return Vector3(cos(i * 2.39996) * sqrt(1.0 - y * y), y, sin(i * 2.39996) * sqrt(1.0 - y * y))


## Leafy twigs over and inside a rounded crown; `heart` is the middle of all crowns of a tree. The inner and lower ones lie in the shade.
static func _crown(b: MeshBuilder, center: Vector3, radius: Vector3, count: int, size: float, rng: RandomNumberGenerator, heart := Vector3.INF) -> void:
	for i in count:
		var n := _scattered(i, count)
		var deep := 0.95 if i % 3 else 0.55
		var root := center + n * radius * (deep - 0.45 * size / radius.x)
		var up := (n + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.0, 0.7), rng.randf_range(-0.6, 0.6))).normalized()
		var side := up.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))).normalized()
		var big := size * rng.randf_range(0.8, 1.25)
		# Away from the middle of the whole tree, so that the bunches are lit as one round canopy
		var out := n if heart == Vector3.INF else (n * 0.4 + (root - heart).normalized()).normalized()
		var shade := (0.5 + 0.5 * deep) * lerpf(0.55, 1.12, n.y * 0.5 + 0.5)
		b.tinted(Color(shade, shade, shade)).card(root, up * big, side * big, (out + Vector3(0, 0.25, 0)).normalized())


## Broadleaf tree: leaves and bark. `detail` 1 for the park, lower for the many in the streets.
static func leafy_tree(detail: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 14
	var trunk := MeshBuilder.new()
	var sides := 10 if detail >= 1.0 else 5
	trunk.lathe(PackedVector2Array([Vector2(0.36, 0), Vector2(0.25, 0.12), Vector2(0.2, 0.5), Vector2(0.16, 1.5), Vector2(0.12, 2.4), Vector2(0.05, 4.2)]), Vector3.ZERO, Vector3.UP, sides)
	var leaves := MeshBuilder.new()
	for blob: Array in [[Vector3(0, 4.3, 0), Vector3(1.5, 1.25, 1.5), 70], [Vector3(1.05, 3.4, 0.45), Vector3(1.15, 0.9, 1.15), 44], [Vector3(-0.95, 3.55, -0.6), Vector3(1.2, 0.95, 1.2), 44],
			[Vector3(-0.35, 3.2, 1.05), Vector3(1.05, 0.85, 1.05), 38], [Vector3(0.45, 3.65, -1.1), Vector3(1.05, 0.9, 1.05), 38]]:
		var middle: Vector3 = blob[0]
		if detail >= 1.0 and middle.x != 0.0:
			var fork := Vector3(0, 1.75 + 0.35 * absf(middle.x), 0)
			trunk.tube(PackedVector3Array([fork, fork.lerp(middle, 0.5) + Vector3(0, -0.12, 0), middle]), 0.055, 6)
		_crown(leaves, middle, blob[1], int(blob[2] * detail), 0.95 / pow(detail, 0.42), rng, Vector3(0, 3.1, 0))
	var mesh := leaves.mesh(Surfaces.foliage(&"leaves", Color(1.0, 1.0, 0.9), 0.02), true)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, trunk.mesh(null).surface_get_arrays(0), [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	mesh.surface_set_material(1, Surfaces.make(&"bark", Color.WHITE, false))
	return mesh


static func conifer_mesh() -> ArrayMesh:
	const RINGS := 9
	const AROUND := 11
	var b := MeshBuilder.new()
	for i in RINGS:
		var h := i / float(RINGS - 1)
		var y := lerpf(0.75, 5.5, pow(h, 0.9))
		var length := lerpf(1.75, 0.4, pow(h, 0.85))
		var count := maxi(4, roundi(AROUND * lerpf(1.0, 0.55, h)))
		for k in count:
			var a := k * TAU / count + i * 1.3
			var out := Vector3(cos(a), 0, sin(a))
			var up := (out + Vector3(0, lerpf(-0.28, 0.45, h) + 0.12 * sin(k * 5.0 + i), 0)).normalized()
			var flat := Vector3(-out.z, 0.25 * sin(k * 3.0), out.x).normalized()
			var shade := lerpf(0.75, 1.15, h)
			b.tinted(Color(shade, shade, shade)).card(Vector3(0, y, 0), up * length, flat * length, (out + Vector3(0, 0.8, 0)).normalized())
	for k in 3:  # the tip
		b.card(Vector3(0, 5.2, 0), Vector3(0, 1.25, 0), Vector3(cos(k * 1.05), 0, sin(k * 1.05)) * 0.7, Vector3(0, 1, 0))
	var mesh := b.mesh(Surfaces.foliage(&"needles", Color(1.15, 1.2, 1.0), 0.012), true)
	var trunk := MeshBuilder.new()
	trunk.lathe(PackedVector2Array([Vector2(0.2, 0), Vector2(0.14, 0.3), Vector2(0.03, 5.6)]), Vector3.ZERO, Vector3.UP, 7)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, trunk.mesh(null).surface_get_arrays(0), [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	mesh.surface_set_material(1, Surfaces.make(&"bark", Color.WHITE, false))
	return mesh


func _bush_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	_crown(b, Vector3(0, 0.4, 0), Vector3(0.65, 0.5, 0.65), 34, 0.55, rng)
	_crown(b, Vector3(0.45, 0.3, 0.2), Vector3(0.45, 0.36, 0.45), 18, 0.48, rng)
	_crown(b, Vector3(-0.35, 0.3, -0.25), Vector3(0.48, 0.38, 0.48), 18, 0.48, rng)
	return b.mesh(Surfaces.foliage(&"hedge", Color(0.8, 0.9, 0.7), 0.02), true)


## Half a metre of clipped hedge.
static func hedge_mesh(detailed: bool) -> ArrayMesh:
	var b := MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	b.tinted(Color(0.3, 0.3, 0.3))
	for i in (92 if detailed else 20):
		var face := i % 6
		var n := Vector3.UP if face < 2 else Vector3(0, 0.1, 1 if face % 2 == 0 else -1)
		var size := rng.randf_range(0.2, 0.3) if detailed else 0.5
		var at := Vector3(rng.randf_range(-0.25, 0.25), 0.74, rng.randf_range(-0.22, 0.22)) if face < 2 else Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(0.0, 0.72), n.z * 0.22)
		var up := (n * 0.45 + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.1, 0.7), rng.randf_range(-0.6, 0.6))).normalized()
		var side := up.cross(n + Vector3(rng.randf_range(-0.5, 0.5), 0, 0.01)).normalized()
		var shade := lerpf(0.55, 1.05, at.y / 0.74) * rng.randf_range(0.85, 1.1)
		b.tinted(Color(shade, shade, shade)).card(at - up * size * 0.3, up * size, side * size, (n + Vector3(0, 0.3, 0)).normalized())
	return b.mesh(Surfaces.foliage(&"hedge", Color(0.62, 0.8, 0.55), 0.0), true)
