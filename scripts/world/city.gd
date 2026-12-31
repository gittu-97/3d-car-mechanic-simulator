class_name City
extends Node3D
## The buildings of the city: rows of houses along the streets of World, towers, shop fronts, the screens
## at the big crossing, and the river with a bridge and the skyline on the other shore.
## Everything is worked out from the lists below; walls come from assets/city (tools/build_city.py).

const CELL := 70.0  ## buildings of one square are drawn together
const NEAR := 95.0  ## fire escapes and awnings are drawn up to this distance
const SIGNS := 70.0  ## shop names
const GROUND := 4.6  ## height of a floor with shops
const FLOOR := 3.4
const BAY := 3.2
const SHORE := 442.0
const SHOPS := ["PIZZA", "DELI & GROCERY", "BAGELS", "LAUNDROMAT", "NAIL SALON", "WINE & LIQUOR", "PHARMACY", "COFFEE", "HARDWARE", "BARBER SHOP", "FLOWERS", "DINER",
		"BOOKS", "RAMEN BAR", "TAILOR", "PAWN SHOP", "99 CENT STORE", "ELECTRONICS", "SHOE REPAIR", "JAZZ CLUB", "NOODLES", "BAKERY", "RECORDS", "OPTICIAN", "FRESH FISH", "DUMPLINGS", "LOCKSMITH", "GYM"]
const FRONTS: Array[Color] = [Color(0.05, 0.13, 0.09), Color(0.05, 0.05, 0.06), Color(0.24, 0.05, 0.05), Color(0.05, 0.09, 0.2), Color(0.62, 0.57, 0.46), Color(0.3, 0.17, 0.08), Color(0.12, 0.27, 0.3)]
const AWNINGS: Array[Color] = [Color(0.45, 0.05, 0.05), Color(0.04, 0.22, 0.12), Color(0.05, 0.1, 0.32), Color(0.5, 0.36, 0.08), Color(0.12, 0.12, 0.13)]
const BRICKS: Array[Color] = [Color(0.45, 0.17, 0.11), Color(0.37, 0.15, 0.1), Color(0.5, 0.29, 0.18), Color(0.58, 0.44, 0.31), Color(0.32, 0.18, 0.14), Color(0.62, 0.57, 0.5), Color(0.48, 0.22, 0.13)]
const BROWNSTONES: Array[Color] = [Color(0.3, 0.17, 0.12), Color(0.36, 0.22, 0.15), Color(0.26, 0.15, 0.12), Color(0.42, 0.31, 0.23)]
const STONES: Array[Color] = [Color(0.66, 0.61, 0.52), Color(0.6, 0.57, 0.52), Color(0.72, 0.66, 0.55), Color(0.52, 0.49, 0.45)]
const PANES: Array[Color] = [Color(0.1, 0.2, 0.27), Color(0.07, 0.17, 0.2), Color(0.16, 0.22, 0.3), Color(0.09, 0.12, 0.17)]
const IRONS: Array[Color] = [Color(0.72, 0.69, 0.6), Color(0.6, 0.64, 0.62), Color(0.36, 0.42, 0.4), Color(0.55, 0.42, 0.36)]
const TAR := Color(0.1, 0.1, 0.105)

enum District { MIDTOWN, AVENUE, LOW, VILLAGE, SOHO, WORKS }

const W := CityMesh.Wall
## narrowest, widest plot, fewest, most floors, kinds of walls
const RULES := {
	District.MIDTOWN: [20.0, 34.0, 13, 40, [W.GLASS, W.DECO, W.LIMESTONE, W.CONCRETE, W.GLASS, W.BRONZE, W.DECO]],
	District.AVENUE: [11.0, 21.0, 6, 14, [W.BRICK, W.LIMESTONE, W.TENEMENT, W.LIMESTONE, W.BRICK, W.CONCRETE, W.IRON]],
	District.LOW: [7.5, 12.0, 4, 5, [W.TENEMENT, W.BRICK, W.TENEMENT]],
	District.VILLAGE: [6.6, 9.5, 3, 5, [W.BROWNSTONE, W.BROWNSTONE, W.BROWNSTONE, W.TENEMENT, W.BROWNSTONE, W.BRICK]],
	District.SOHO: [10.0, 18.0, 5, 8, [W.IRON, W.TENEMENT, W.IRON, W.BRICK, W.LIMESTONE]],
	District.WORKS: [16.0, 30.0, 2, 6, [W.BRICK, W.CONCRETE, W.BRICK, W.IRON]],
}
## Rows of plots: first corner on the building line, direction, length, side of the street, depth, district.
const ROWS := [
	# Broadway, north side
	[Vector2(-284, -10.5), Vector2(1, 0), 125.0, Vector2(0, 1), 24.0, District.AVENUE],
	[Vector2(-141, -10.5), Vector2(1, 0), 44.0, Vector2(0, 1), 24.0, District.AVENUE],
	[Vector2(-53, -10.5), Vector2(1, 0), 32.0, Vector2(0, 1), 24.0, District.AVENUE],
	[Vector2(24.3, -10.5), Vector2(1, 0), 5.2, Vector2(0, 1), 22.0, District.LOW],
	[Vector2(50.5, -10.5), Vector2(1, 0), 27.0, Vector2(0, 1), 26.0, District.MIDTOWN],
	[Vector2(102.5, -10.5), Vector2(1, 0), 57.0, Vector2(0, 1), 26.0, District.MIDTOWN],
	[Vector2(180.5, -10.5), Vector2(1, 0), 104.0, Vector2(0, 1), 26.0, District.AVENUE],
	# Broadway, south side; low opposite the garage, so that the sun reaches it
	[Vector2(-284, 10.5), Vector2(1, 0), 103.5, Vector2(0, -1), 24.0, District.AVENUE],
	[Vector2(-159.5, 10.5), Vector2(1, 0), 112.0, Vector2(0, -1), 24.0, District.AVENUE],
	[Vector2(-47.5, 10.5), Vector2(1, 0), 77.0, Vector2(0, -1), 18.0, District.LOW],
	[Vector2(50.5, 10.5), Vector2(1, 0), 109.0, Vector2(0, -1), 26.0, District.MIDTOWN],
	[Vector2(179.5, 10.5), Vector2(1, 0), 105.0, Vector2(0, -1), 24.0, District.WORKS],
	# 14th Street
	[Vector2(-159.5, 90), Vector2(1, 0), 189.0, Vector2(0, 1), 15.0, District.VILLAGE],
	[Vector2(-159.5, 110), Vector2(1, 0), 189.0, Vector2(0, -1), 17.0, District.SOHO],
	# 5th Avenue
	[Vector2(29.5, 29.5), Vector2(0, 1), 45.0, Vector2(1, 0), 15.0, District.SOHO],
	[Vector2(29.5, 127.5), Vector2(0, 1), 78.0, Vector2(1, 0), 20.0, District.AVENUE],
	[Vector2(50.5, 37), Vector2(0, 1), 168.0, Vector2(-1, 0), 22.0, District.SOHO],
	[Vector2(50.5, -183), Vector2(0, 1), 70.0, Vector2(-1, 0), 25.0, District.MIDTOWN],
	# Park Avenue
	[Vector2(159.5, -183), Vector2(0, 1), 70.0, Vector2(1, 0), 25.0, District.MIDTOWN],
	[Vector2(180.5, -183), Vector2(0, 1), 70.0, Vector2(-1, 0), 25.0, District.MIDTOWN],
	# 42nd Street
	[Vector2(50.5, -85.5), Vector2(1, 0), 109.0, Vector2(0, 1), 26.0, District.MIDTOWN],
	[Vector2(180.5, -85.5), Vector2(1, 0), 80.0, Vector2(0, 1), 26.0, District.MIDTOWN],
	[Vector2(50.5, -64.5), Vector2(1, 0), 109.0, Vector2(0, -1), 24.0, District.MIDTOWN],
	[Vector2(180.5, -64.5), Vector2(1, 0), 104.0, Vector2(0, -1), 24.0, District.AVENUE],
	# 8th Avenue
	[Vector2(-180.5, 35), Vector2(0, 1), 55.0, Vector2(1, 0), 15.0, District.VILLAGE],
	[Vector2(-180.5, 110), Vector2(0, 1), 95.0, Vector2(1, 0), 15.0, District.VILLAGE],
	[Vector2(-159.5, 35), Vector2(0, 1), 39.5, Vector2(-1, 0), 15.0, District.VILLAGE],
	[Vector2(-159.5, 127.5), Vector2(0, 1), 58.0, Vector2(-1, 0), 18.0, District.SOHO],
	# Along the highway
	[Vector2(50.5, -205), Vector2(1, 0), 109.0, Vector2(0, -1), 21.0, District.MIDTOWN],
	[Vector2(180.5, -205), Vector2(1, 0), 52.0, Vector2(0, -1), 21.0, District.MIDTOWN],
	[Vector2(-159.5, 205), Vector2(1, 0), 169.0, Vector2(0, 1), 18.0, District.WORKS],
	[Vector2(73, 205), Vector2(1, 0), 160.0, Vector2(0, 1), 22.0, District.WORKS],
]
## Towers with a shape of their own: plot, kind.
const LANDMARKS := [[Rect2(82, -137, 44, 50), &"spire"], [Rect2(112, -64.5, 28, 24), &"crown"], [Rect2(208, -165, 42, 42), &"prism"], [Rect2(50.5, 10.5, 24, 26), &"glass"], [Rect2(132, -36.5, 27.5, 26), &"deco"]]
## Paved ground between the buildings
const YARDS := [Rect2(46.8, -68.2, 116.4, 61.4), Rect2(176.8, -68.2, 109, 61.4), Rect2(46.8, -207, 116.4, 125.2), Rect2(176.8, -207, 84, 125.2), Rect2(46.8, 6.8, 62, 200), Rect2(108, 6.8, 53, 42), Rect2(178.5, 6.8, 108, 42),
		Rect2(108, 152, 130, 55), Rect2(231, 48, 55, 120), Rect2(-285, -36, 126.5, 29.2), Rect2(-141.5, -36, 45, 29.2), Rect2(-53.5, -36, 34.5, 29.2), Rect2(23.7, -36, 9.5, 29.2),
		Rect2(-285, 6.8, 108.2, 29), Rect2(-163.2, 6.8, 196.4, 29), Rect2(-163.2, 72, 196.4, 22), Rect2(-163.2, 106.3, 196.4, 22), Rect2(-196, 30, 19.2, 64), Rect2(-196, 106.3, 19.2, 101), Rect2(-163.2, 30, 20, 50),
		Rect2(-163.2, 126, 24, 82), Rect2(8, 30, 25.2, 50), Rect2(8, 126, 25.2, 82), Rect2(-163.2, 185, 196.4, 22), Rect2(-78, 42, 36, 36)]


## Pavement between the sidewalks and the houses
const APRONS := [
	Rect2(-285, -10.5, 127, 3.7), Rect2(-142, -10.5, 46, 3.7), Rect2(-54, -10.5, 35, 3.7), Rect2(24, -10.5, 9.2, 3.7), Rect2(46.8, -10.5, 31.2, 3.7), Rect2(102, -10.5, 61.2, 3.7), Rect2(176.8, -10.5, 108.2, 3.7),
	Rect2(-285, 6.8, 108.2, 3.7), Rect2(-163.2, 6.8, 196.4, 3.7), Rect2(46.8, 6.8, 114.8, 3.7), Rect2(178.4, 6.8, 106.6, 3.7),
	Rect2(-163.2, 90, 196.4, 3.7), Rect2(-163.2, 106.3, 196.4, 3.7),
	Rect2(29.5, -36, 3.7, 25.5), Rect2(29.5, 10.5, 3.7, 79.5), Rect2(29.5, 110, 3.7, 97),
	Rect2(46.8, -207, 3.7, 121.5), Rect2(46.8, -64.5, 3.7, 54), Rect2(46.8, 10.5, 3.7, 196.5),
	Rect2(46.8, -85.5, 116.4, 3.7), Rect2(176.8, -85.5, 108.2, 3.7), Rect2(46.8, -68.2, 116.4, 3.7), Rect2(176.8, -68.2, 108.2, 3.7),
	Rect2(159.5, -207, 3.7, 121.5), Rect2(159.5, -64.5, 3.7, 54), Rect2(176.8, -207, 3.7, 121.5), Rect2(176.8, -64.5, 3.7, 54),
	Rect2(-180.5, 10.5, 3.7, 83.2), Rect2(-180.5, 106.3, 3.7, 100.7), Rect2(-163.2, 10.5, 3.7, 79.5), Rect2(-163.2, 110, 3.7, 97),
]


class Cell:
	var walls := CityMesh.new()
	var trims := CityMesh.new()
	var near := CityMesh.new()


## Screens around the crossing of Broadway and 5th Avenue: about where the middle is, direction it faces, about how
## large, kind. The wall gets a clad part without windows for each, in whole bays and floors.
const SCREENS := [
	[Vector3(50.2, 13.5, -17.5), Vector2(-1, 0), Vector2(10, 14), Signage.Kind.LED],
	[Vector3(56.5, 12.0, -10.2), Vector2(0, 1), Vector2(9, 11), Signage.Kind.LED],
	[Vector3(68.5, 15.0, -10.2), Vector2(0, 1), Vector2(11, 7), Signage.Kind.LCD],
	[Vector3(50.2, 12.0, 17.0), Vector2(-1, 0), Vector2(9, 12), Signage.Kind.LED],
	[Vector3(56.8, 14.0, 10.2), Vector2(0, -1), Vector2(10, 15), Signage.Kind.LED],
	[Vector3(68.8, 11.0, 10.2), Vector2(0, -1), Vector2(9, 6), Signage.Kind.VINYL],
	[Vector3(29.8, 11.0, 14.6), Vector2(1, 0), Vector2(7, 8), Signage.Kind.LCD],
	[Vector3(25.5, 11.5, 10.2), Vector2(0, -1), Vector2(6.5, 8), Signage.Kind.LED],
	[Vector3(29.8, 11.0, -16.0), Vector2(1, 0), Vector2(8, 9), Signage.Kind.VINYL],
	[Vector3(26.9, 11.0, -10.2), Vector2(0, 1), Vector2(4.6, 9), Signage.Kind.LCD],
]
const MURALS := 12  ## at most


static var footprints: Array[Rect2] = []  ## of all buildings, on the ground

var world: World
var water_material: ShaderMaterial
var heights: Array[float] = []  ## of the buildings in `footprints`
var kinds: Dictionary[int, int] = {}  ## Wall -> number of buildings
var shops := 0
var vents: Array[Vector3] = []  ## on roofs, where steam comes out
var build_ms := 0
var screens := 0  ## at the big crossing
var lintels: Array[Vector4] = []  ## printed width and height of each shop name, and of the board behind it
var signs := Signage.new()
var places := SignPlaces.new()
var _cells: Dictionary[Vector2i, Cell] = {}
var _rng := RandomNumberGenerator.new()
var _body: StaticBody3D
var _now: Cell
var _house := 0.0
var _until_glow := 0.0
var _blades: Array[Array] = []  ## neon signs of the building that is made now
var _front: SignPlaces.Facade  ## last wall that was made


## True for places inside a building, where nothing may stand.
static func is_built(at: Vector3, margin := 0.0) -> bool:
	var p := Vector2(at.x, at.z)
	return footprints.any(func(area: Rect2) -> bool: return area.grow(margin).has_point(p))


## Marks the ground of the buildings, before trees are planted.
func plan() -> void:
	for area: Rect2 in YARDS:
		world.surfaces.stamp_rect(area.get_center(), area.size, SurfaceMap.Kind.CONCRETE)
	world.surfaces.stamp_rect(StreetLife.POND.get_center(), StreetLife.POND.size * 1.2, SurfaceMap.Kind.CONCRETE)


func _ready() -> void:
	var begin := Time.get_ticks_msec()
	footprints.clear()
	_rng.seed = 1811  # the year of the grid plan
	_body = StaticBody3D.new()
	_body.name = "Buildings"
	_body.collision_layer = Layers.WORLD
	_body.set_meta(&"surface", SurfaceMap.Kind.CONCRETE)
	add_child(_body)
	for data: Array in LANDMARKS:
		_landmark(data[0], data[1])
	for data: Array in ROWS:
		_row(data[0], data[1], data[2], data[3], data[4], data[5])
	_draw_cells()
	_draw_yards()
	_paint_walls()
	signs.name = "Signage"
	signs.climate = world.climate
	add_child(signs)
	signs.build()
	_draw_river()
	_draw_skyline()
	_draw_bridge()
	build_ms = Time.get_ticks_msec() - begin


func _process(dt: float) -> void:
	_until_glow -= dt
	if _until_glow > 0.0:
		return
	_until_glow = 0.5
	var night := smoothstep(0.25, 0.8, world.climate.darkness)
	CityMesh.wall_material().set_shader_parameter(&"night", night)
	# In the evening most people are at home; after midnight one window after the other goes dark
	var hour := world.climate.hours
	CityMesh.wall_material().set_shader_parameter(&"awake", lerpf(1.0, 0.45, smoothstep(22.5, 27.0, hour if hour > 12.0 else hour + 24.0)))


# --- Plots ------------------------------------------------------------------

func _row(from: Vector2, along: Vector2, length: float, out: Vector2, depth: float, district: District) -> void:
	var rule: Array = RULES[district]
	var kinds_here: Array = rule[4]
	var done := 0.0
	var last := -1
	while length - done > 4.0:
		var width := minf(_rng.randf_range(rule[0], rule[1]), length - done)
		if length - done - width < rule[0] * 0.75:
			width = length - done
		var a := from + along * done
		var b := a + along * width - out * depth
		var area := Rect2(a.min(b), (a - b).abs())
		done += width
		var taken := footprints.any(func(other: Rect2) -> bool: return other.grow(-0.05).intersects(area))
		if taken:
			done += 1.0 - width  # beside a landmark: feel for the next free place
			continue
		var pick := _rng.randi() % kinds_here.size()
		if pick == last:
			pick = (pick + 1) % kinds_here.size()
		last = pick
		var kind: CityMesh.Wall = kinds_here[pick]
		var floors := _rng.randi_range(rule[2], rule[3])
		if kind == W.BROWNSTONE:
			floors = _rng.randi_range(3, 4)
		elif kind == W.TENEMENT:
			floors = mini(floors, 6)
		if width < 13.0:
			floors = mini(floors, 9)
		_building(area, out, kind, floors, district)


func _cell(at: Vector2) -> Cell:
	var key := Vector2i((at / CELL).floor())
	if not _cells.has(key):
		_cells[key] = Cell.new()
	return _cells[key]


func _begin(area: Rect2, height: float, solid_height := 0.0) -> void:
	_now = _cell(area.get_center())
	_house += 1.0
	footprints.append(area)
	heights.append(height)
	var middle := area.get_center()
	var size := Vector3(area.size.x, solid_height if solid_height > 0.0 else height, area.size.y)
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	node.shape = shape
	node.position = Vector3(middle.x, size.y * 0.5, middle.y)
	_body.add_child(node)
	# What stands behind a house need not be drawn
	var box := BoxOccluder3D.new()
	box.size = Vector3(size.x - 0.6, size.y * 2.0 - 0.6, size.z - 0.6)  # also below the ground, for the eye of PlanarMirror
	var occluder := OccluderInstance3D.new()
	occluder.occluder = box
	occluder.position = Vector3(middle.x, 0, middle.y)
	add_child(occluder)
	places.boxes.append(AABB(Vector3(area.position.x, 0, area.position.y), Vector3(area.size.x, height + 0.8, area.size.y)))


static func _v3(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


## To the right for somebody who looks at a wall with this outward direction.
static func _right(out: Vector2) -> Vector2:
	return Vector2(out.y, -out.x)


## Middle of the wall on that side.
static func _face(area: Rect2, out: Vector2) -> Vector2:
	return area.get_center() + out * area.size * 0.5


static func _span(area: Rect2, out: Vector2) -> float:
	return area.size.x if out.x == 0.0 else area.size.y


func _side(area: Rect2, out: Vector2, low: float, high: float, floors: float, layer: CityMesh.Wall, color: Color, first := 0.0, bay := BAY) -> void:
	var width := _span(area, out)
	var right := _right(out)
	var left := _face(area, out) - right * width * 0.5
	var bays := maxf(1.0, roundf(width / bay))
	_front = places.add_side(left, out, width, low, high, 0.0 if layer == W.BLANK else bays, floors, color, int(_house))
	var wishes: Array[Array] = []
	for wish: Array in SCREENS:
		var from := Vector2(wish[0].x, wish[0].z) - left
		var middle := Vector2(from.dot(right), wish[0].y)
		if wish[1] == out and absf(from.dot(out)) < 1.0 and Rect2(0, low, width, high - low).has_point(middle):
			wishes.append([middle, wish])
	if not wishes.is_empty():
		_clad(_front, wishes, layer, first)
		return
	_now.walls.wall(_v3(left, low), _v3(right * width), high - low, bays, floors, layer, color, _house, first)


## Wall with parts where sheet metal takes the place of whole windows, and a screen on each.
func _clad(side: SignPlaces.Facade, wishes: Array[Array], layer: CityMesh.Wall, first: float) -> void:
	var pane := Vector2(side.width / side.bays, (side.high - side.low) / side.floors)
	var whole := Vector2i(int(side.bays), int(side.floors))
	var show := func(a: Vector2i, b: Vector2i) -> void:  # windows that are left
		if b.x > a.x and b.y > a.y:
			var low := side.at(Vector2(a.x * pane.x, side.low + a.y * pane.y))
			var along := _v3(side.right * (b.x - a.x) * pane.x)
			var up := Vector3.UP * (b.y - a.y) * pane.y
			_now.walls.quad(low, low + along, low + along + up, low + up, side.color, Rect2(a.x, -first - b.y, b.x - a.x, b.y - a.y), layer, _house)
	wishes.sort_custom(func(a: Array, b: Array) -> bool: return a[0].x < b[0].x)
	var done := 0  # windows from the left
	for wish in wishes:
		var middle: Vector2 = wish[0]
		var size: Vector2 = wish[1][2] + Vector2(1.0, 1.0)
		var count := Vector2i(clampi(roundi(size.x / pane.x), 1, whole.x - done), clampi(roundi(size.y / pane.y), 1, whole.y))
		var from := Vector2i(clampi(roundi((middle.x - size.x * 0.5) / pane.x), done, whole.x - count.x), clampi(roundi((middle.y - side.low - size.y * 0.5) / pane.y), 0, whole.y - count.y))
		var to := from + count
		show.call(Vector2i(done, 0), Vector2i(from.x, whole.y))
		show.call(Vector2i(from.x, 0), Vector2i(to.x, from.y))
		show.call(Vector2i(from.x, to.y), Vector2i(to.x, whole.y))
		done = to.x
		var bare := Rect2(Vector2(from) * pane + Vector2(0, side.low), Vector2(count) * pane)
		side.bare.append(bare)
		_hang_screen(side, bare, wish[1][3])
	show.call(Vector2i(done, 0), whole)


func _hang_screen(side: SignPlaces.Facade, bare: Rect2, kind: Signage.Kind) -> void:
	var turn := Basis(Vector3.UP, atan2(side.out.x, side.out.y))
	_now.trims.trim = CityMesh.Trim.SHEET
	_now.trims.box(side.at(bare.get_center(), -0.05), Vector3(bare.size.x, bare.size.y, 0.16), Color(0.17, 0.175, 0.18), turn)
	_now.trims.trim = CityMesh.Trim.STEEL
	for end: float in [bare.position.y, bare.end.y]:
		_now.trims.box(side.at(Vector2(bare.get_center().x, end), 0.04), Vector3(bare.size.x + 0.1, 0.16, 0.22), Color(0.25, 0.25, 0.25), turn)
	const GAP := 0.62
	var hung := signs.add_screen(side.at(bare.get_center(), GAP + 0.03), side.out, bare.size - Vector2(1.0, 1.1), kind, GAP, screens)
	screens += 1
	places.place(side, Rect2(bare.get_center() - hung * 0.5, hung).grow(0.18), SignPlaces.What.SCREEN)


func _is_front(area: Rect2, out: Vector2) -> bool:
	var before := _face(area, out) + out * 8.5
	return world.surfaces.kind_at(_v3(before)) == SurfaceMap.Kind.ASPHALT


func _flat_roof(area: Rect2, height: float, color := TAR) -> void:
	var a := area.position
	var b := area.end
	_now.trims.quad(Vector3(a.x, height, b.y), Vector3(b.x, height, b.y), Vector3(b.x, height, a.y), Vector3(a.x, height, a.y), color, CityMesh.strips(area.size * Vector2(1, 0.25)), CityMesh.Trim.FELT)


## Low wall around a roof.
func _parapet(area: Rect2, height: float, color: Color, tall := 0.9, thick := 0.3) -> void:
	_now.trims.trim = CityMesh.Trim.COPING
	for out: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var middle := _face(area, out) - out * (thick * 0.5 - 0.04)
		var size := Vector3(_span(area, out) + 0.08, tall, thick) if out.x == 0.0 else Vector3(thick, tall, _span(area, out) + 0.08)
		_now.trims.box(_v3(middle, height + tall * 0.5), size, color)


func _building(area: Rect2, out: Vector2, kind: CityMesh.Wall, floors: int, district: District) -> void:
	kinds[kind] = kinds.get(kind, 0) + 1
	if floors > 15:
		_tower(area, out, kind, floors)
		return
	var busy := _rng.randf_range(0.35, 0.75)
	var palette: Array[Color] = {W.BROWNSTONE: BROWNSTONES, W.LIMESTONE: STONES, W.CONCRETE: STONES, W.DECO: STONES, W.GLASS: PANES, W.IRON: IRONS}.get(kind, BRICKS)
	var color := palette[_rng.randi() % palette.size()] * _rng.randf_range(0.88, 1.12)
	color.a = busy
	var home := kind == W.BROWNSTONE
	var ground := FLOOR if home else GROUND
	var height := ground + (floors - 1) * FLOOR
	_begin(area, height)
	var old := kind in [W.BRICK, W.TENEMENT, W.BROWNSTONE, W.IRON]
	var trim := color.lerp(Color(0.6, 0.56, 0.48), 0.45) if kind != W.IRON else color * 0.95
	for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var front := side == out or _is_front(area, side)
		if front:
			if home:
				_side(area, side, 0.0, height, floors, kind, color)
				_front.blocked.append(Rect2(0, 0, _front.width, GROUND))  # door and steps
				_stoop(area, side, color)
			else:
				_shop_front(area, side, district)
				_side(area, side, ground, height, floors - 1, kind, color, 1.0)
				_now.trims.box(_v3(_face(area, side) + side * 0.06, ground), Vector3(_span(area, side) + 0.12, 0.3, 0.24) if side.x == 0.0 else Vector3(0.24, 0.3, _span(area, side) + 0.12), trim)
			_cornice(area, side, height, trim, old)
			if kind in [W.TENEMENT, W.BRICK] and floors <= 7 and _span(area, side) > 6.5 and _rng.randf() < 0.7:
				_fire_escape(area, side, floors, ground)
			_hang_blades()
		elif not old:
			_side(area, side, 0.0, height, floors, kind, color)
		elif side == -out:
			_side(area, side, 0.0, height, floors, W.BRICK, BRICKS[int(_house) % BRICKS.size()] * Color(0.9, 0.9, 0.9, busy))
		else:
			_side(area, side, 0.0, height, floors, W.BLANK, BRICKS[int(_house * 3.0) % BRICKS.size()] * Color(0.85, 0.85, 0.85, 1.0))
	_flat_roof(area, height)
	_parapet(area, height - 0.05, trim * 0.9, 0.8 if old else 1.1)
	_on_the_roof(area, height, floors)
	if old and not home and district != District.VILLAGE and floors in range(3, 8) and _span(area, out) > 8.0:
		signs.add_roof_board(_face(area, out), out, _span(area, out), height, places)


func _cornice(area: Rect2, out: Vector2, height: float, color: Color, rich: bool) -> void:
	var width := _span(area, out)
	var at := _face(area, out)
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	_now.trims.trim = CityMesh.Trim.MOULDING
	_now.near.trim = CityMesh.Trim.PLASTER
	if not rich:
		_now.trims.box(_v3(at + out * 0.08, height + 0.2), Vector3(width + 0.16, 0.5, 0.3), color, turn)
		return
	_now.trims.box(_v3(at + out * 0.3, height + 0.42), Vector3(width + 0.1, 0.2, 0.72), color, turn)
	_now.trims.box(_v3(at + out * 0.2, height + 0.22), Vector3(width + 0.06, 0.2, 0.5), color * 0.92, turn)
	_now.trims.box(_v3(at + out * 0.05, height - 0.42), Vector3(width + 0.02, 0.12, 0.2), color, turn)
	var count := maxi(2, roundi(width / 1.1))
	for i in count:
		var spot := at + _right(out) * ((i + 0.5) / count - 0.5) * (width - 0.4)
		_now.near.box(_v3(spot + out * 0.17, height - 0.08), Vector3(0.16, 0.5, 0.36), color * 0.95, turn)


func _on_the_roof(area: Rect2, height: float, floors: int) -> void:
	var middle := area.get_center()
	var free := area.grow(-1.6)
	if free.size.x < 3.0 or free.size.y < 3.0:
		return
	var spot := func(margin: float) -> Vector2:
		var inner := free.grow(-margin)
		return Vector2(_rng.randf_range(inner.position.x, inner.end.x), _rng.randf_range(inner.position.y, inner.end.y)) if inner.size.x > 0.2 and inner.size.y > 0.2 else middle
	var hut: Vector2 = spot.call(1.4)
	_now.trims.trim = CityMesh.Trim.SHEET
	_now.near.trim = CityMesh.Trim.STEEL
	_now.trims.box(_v3(hut, height + 1.35), Vector3(2.6, 2.7, 3.0), Color(0.36, 0.3, 0.26))
	_takes(hut, height, Vector3(2.6, 2.7, 3.0))
	if vents.size() < 14 and footprints.size() % 5 == 0:
		vents.append(_v3(hut, height + 2.9))
		_now.near.box(_v3(hut, height + 2.85), Vector3(0.7, 0.5, 0.7), Color(0.4, 0.41, 0.42))
	if floors >= 5 and _rng.randf() < 0.6:
		var tank: Vector2 = spot.call(1.7)
		_water_tower(_v3(tank, height))
		_takes(tank, height, Vector3(4.0, 8.5, 4.0))
	for i in _rng.randi_range(1, 3):
		var unit: Vector2 = spot.call(0.7)
		_now.near.box(_v3(unit, height + 0.5), Vector3(1.5, 1.0, 1.1), Color(0.5, 0.52, 0.53))
		_takes(unit, height, Vector3(1.5, 1.0, 1.1))


## Something on a roof that no sign may stand in or behind.
func _takes(at: Vector2, height: float, size: Vector3) -> void:
	places.boxes.append(AABB(Vector3(at.x - size.x * 0.5, height, at.y - size.z * 0.5), size))


## Wooden tank on steel legs.
func _water_tower(at: Vector3) -> void:
	var size := _rng.randf_range(0.9, 1.15)
	var steel := Color(0.12, 0.12, 0.13)
	_now.trims.trim = CityMesh.Trim.STEEL
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_now.trims.bar(at + Vector3(x * 1.15, 0, z * 1.15) * size, at + Vector3(x, 3.2, z) * size, 0.16, steel)
		_now.trims.bar(at + Vector3(x * 1.1, 0.6, -1.1) * size, at + Vector3(x, 2.9, 1.0) * size, 0.07, steel)
		_now.trims.bar(at + Vector3(-1.1, 0.6, x * 1.1) * size, at + Vector3(1.0, 2.9, x) * size, 0.07, steel)
	var wood := Color(0.3, 0.2, 0.13) * _rng.randf_range(0.8, 1.3)
	_now.trims.trim = CityMesh.Trim.BOARDS
	_now.trims.turned([Vector2(0.0, 3.2), Vector2(1.75, 3.2), Vector2(1.7, 6.6)] as Array[Vector2], at * Vector3(1, 1, 1), 14, wood)
	_now.trims.turned([Vector2(1.9, 6.55), Vector2(0.0, 7.9)] as Array[Vector2], at, 14, Color(0.2, 0.17, 0.15))
	for y: float in [3.9, 4.8, 5.7]:
		_now.near.turned([Vector2(1.77, y), Vector2(1.77, y + 0.07)] as Array[Vector2], at, 14, steel)


# --- At street level --------------------------------------------------------

func _shop_front(area: Rect2, out: Vector2, district: District) -> void:
	var width := _span(area, out)
	var bays := maxi(1, roundi(width / 3.3))
	var step := width / bays
	var right := _right(out)
	var left := _face(area, out) - right * width * 0.5
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	var i := 0
	const TOP := 3.85
	while i < bays:
		var count := mini(_rng.randi_range(2, 4), bays - i)
		if bays - i - count == 1:
			count += 1
		var paint := FRONTS[_rng.randi() % FRONTS.size()]
		paint.a = 0.95
		var closed := _rng.randf() < (0.4 if district == District.WORKS else 0.08)
		_house += 1.0
		for k in count:
			var layer := W.SHUTTER if closed else (W.DOOR if k == count / 2 else W.SHOP)
			_now.walls.wall(_v3(left + right * step * (i + k)), _v3(right * step), TOP, 1.0, 1.0, layer, paint, _house, k)
		var middle := left + right * step * (i + count * 0.5)
		_now.trims.trim = CityMesh.Trim.BOARDS
		_now.trims.box(_v3(middle + out * 0.06, (TOP + GROUND) * 0.5), Vector3(step * count, GROUND - TOP, 0.24), paint * 0.75, turn)
		if not closed and count > 0:
			var door := left + right * step * (i + count / 2 + 0.5) + out
			world.trodden.append(Vector3(door.x, door.y, 2.4))
			var text := _shop_sign(middle + out * 0.18, out, step * count, paint)
			_blades.append([text, middle, right, out, step * count])
			if _rng.randf() < 0.5:
				var cloth := AWNINGS[_rng.randi() % AWNINGS.size()]
				_now.near.trim = CityMesh.Trim.CANVAS
				_now.near.box(_v3(middle + out * 0.62, 3.3), Vector3(step * count - 0.5, 0.05, 1.35), cloth, turn * Basis(Vector3.RIGHT, 0.5))
				_now.near.box(_v3(middle + out * 1.2, 2.86), Vector3(step * count - 0.5, 0.28, 0.03), cloth * 0.85, turn)
				signs.add_letters(text, _v3(middle + out * 1.216, 2.86), out, 0.15, step * count - 1.0, Color(0.93, 0.9, 0.82), 0.0)
		shops += 1
		i += count


func _shop_sign(at: Vector2, out: Vector2, width: float, paint: Color) -> String:
	var text: String = SHOPS[_rng.randi() % SHOPS.size()]
	var dark := paint.get_luminance() < 0.3
	var look := hash(at) % 5
	var face: Color = [Color(1.0, 0.86, 0.55), Color(0.95, 0.93, 0.88), Color(0.86, 0.68, 0.34), Color(0.98, 0.95, 0.85), Color(0.9, 0.32, 0.2)][look] if dark else [Color(0.12, 0.05, 0.04), Color(0.05, 0.12, 0.1), Color(0.3, 0.05, 0.05), Color(0.06, 0.07, 0.14), Color(0.1, 0.1, 0.1)][look]
	var size := signs.add_letters(text, _v3(at, (3.85 + GROUND) * 0.5), out, 0.42, width - 0.7, face, 0.08, [2, 1, 2, 1, 1][look] if dark else 0)
	lintels.append(Vector4(size.x, size.y, width, GROUND - 3.85))
	return text


## Neon signs stand beside the fire escape, not in it, and in front of masonry, not of a window.
func _hang_blades() -> void:
	for blade: Array in _blades:
		var middle: Vector2 = blade[1]
		var right: Vector2 = blade[2]
		var out: Vector2 = blade[3]
		var gas := Color.TRANSPARENT
		for aside: float in [0.42, -0.42, 0.3, -0.3]:
			var u: float = (middle + right * blade[4] * aside - _front.left).dot(right)
			var pane := _front.width / maxf(_front.bays, 1.0)
			u = clampf(roundf(u / pane) * pane, 0.12, _front.width - 0.12)
			var area := Rect2(u - 0.06, GROUND + 0.42, 0.12, 1.1)
			if places.trouble(_front, area, SignPlaces.What.BLADE) == "":
				gas = signs.add_neon(blade[0], _front.left + right * u, out, GROUND + 0.9)
				if gas.a > 0.0:
					places.place(_front, area, SignPlaces.What.BLADE)
				break
		if gas.a > 0.0:
			world.lights.add_neon(_v3(middle + out * 1.7, 3.6), gas)
		else:
			world.lights.add_window(_v3(middle + out * 1.5, 2.3))
	_blades.clear()


## Steps up to the front door of a brownstone.
func _stoop(area: Rect2, out: Vector2, color: Color) -> void:
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	var bays := maxf(1.0, roundf(_span(area, out) / BAY))
	var at := _face(area, out) - _right(out) * _span(area, out) * (0.5 - 0.5 / bays)
	var stone := color * 1.1
	_now.near.trim = CityMesh.Trim.COPING
	const RISE := 1.1
	const STEPS := 6
	for i in STEPS:
		var deep := 0.3 * (STEPS - i) + 0.35
		_now.near.box(_v3(at + out * deep * 0.5, RISE * (i + 0.5) / STEPS), Vector3(1.5, RISE / STEPS, deep), stone, turn)
	var right := _right(out)
	var low := at - right * 0.62
	_now.walls.wall(_v3(low + out * 0.045, RISE), _v3(right * 1.24), 2.35, 1.0, 1.0, W.DOOR, Color(0.09, 0.06, 0.05, 0.4), _house)
	_now.near.box(_v3(at + out * 0.18, RISE + 2.5), Vector3(1.6, 0.22, 0.42), stone, turn)
	for side: float in [-1.0, 1.0]:
		_now.near.box(_v3(at + right * side * 0.72 + out * 0.09, RISE + 1.2), Vector3(0.2, 2.4, 0.2), stone, turn)
		_now.near.box(_v3(at + right * side * 0.86 + out * 1.0, 0.5), Vector3(0.24, 1.0, 2.1), stone, turn)
		_now.near.bar(_v3(at + right * side * 0.86 + out * 2.0, 1.45), _v3(at + right * side * 0.86 + out * 0.2, 2.1), 0.05, Color(0.03, 0.03, 0.03))
		for k in 4:
			var p := at + right * side * 0.86 + out * (0.3 + k * 0.55)
			_now.near.box(_v3(p, 1.4), Vector3(0.03, 1.0, 0.03), Color(0.03, 0.03, 0.03))
	world.add_solid(Vector3(1.95, RISE, 2.1) if out.x == 0.0 else Vector3(2.1, RISE, 1.95), _v3(at + out * 1.05, RISE * 0.5))


func _fire_escape(area: Rect2, out: Vector2, floors: int, ground: float) -> void:
	var width := _span(area, out)
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	var right := _right(out)
	var at := _face(area, out) + right * _rng.randf_range(-0.2, 0.2) * width
	var aside := (at - _front.left).dot(right)
	if not _front.bare.is_empty():  # beside the screen, or nowhere
		var bare := _front.bare[0]
		var free := bare.position.x if bare.position.x > width - bare.end.x else width - bare.end.x
		if free < 3.6:
			_rng.randf()  # colour of the iron; the houses after this one stay as they are
			return
		at += right * ((free * 0.5 if bare.position.x == free else width - free * 0.5) - aside)
		aside = (at - _front.left).dot(right)
	_front.blocked.append(Rect2(aside - 1.75, ground - 1.6, 3.5, (floors - 1) * FLOOR + 1.6))
	var iron := Color(0.05, 0.05, 0.055) if _rng.randf() < 0.7 else Color(0.2, 0.07, 0.05)
	var near := _now.near
	near.trim = CityMesh.Trim.STEEL
	const LONG := 3.3
	const DEEP := 0.95
	for i in floors - 1:
		var y := ground + i * FLOOR + 0.35
		near.box(_v3(at + out * DEEP * 0.5, y), Vector3(LONG, 0.05, DEEP), iron, turn)
		for rail: float in [0.5, 0.95]:
			near.box(_v3(at + out * DEEP, y + rail), Vector3(LONG, 0.035, 0.035), iron, turn)
			for side: float in [-1.0, 1.0]:
				near.box(_v3(at + right * side * LONG * 0.5 + out * DEEP * 0.5, y + rail), Vector3(0.035, 0.035, DEEP), iron, turn)
		for k in 9:
			near.box(_v3(at + right * (k / 8.0 - 0.5) * LONG + out * DEEP, y + 0.48), Vector3(0.022, 0.96, 0.022), iron, turn)
		if i < floors - 2:
			var way := 1.0 if i % 2 == 0 else -1.0
			for edge: float in [0.3, 0.78]:
				near.bar(_v3(at - right * way * 1.2 + out * edge, y), _v3(at + right * way * 1.2 + out * edge, y + FLOOR), 0.045, iron)
			for k in 8:
				var f := (k + 0.5) / 8.0
				near.box(_v3(at + right * way * lerpf(-1.2, 1.2, f) + out * 0.54, y + FLOOR * f), Vector3(0.2, 0.025, 0.48), iron, turn)
	for edge: float in [-0.2, 0.2]:  # the ladder that is let down
		near.bar(_v3(at + right * (1.2 + edge) + out * DEEP, ground - 1.6), _v3(at + right * (1.2 + edge) + out * DEEP, ground + 1.3), 0.035, iron)


# --- Towers -----------------------------------------------------------------

func _tower(area: Rect2, out: Vector2, kind: CityMesh.Wall, floors: int) -> void:
	var stone := kind in [W.DECO, W.LIMESTONE, W.CONCRETE]
	var palette := STONES if stone else PANES
	var color := palette[_rng.randi() % palette.size()] * _rng.randf_range(0.85, 1.1)
	color.a = _rng.randf_range(0.5, 0.9)
	var height := GROUND + (floors - 1) * FLOOR
	var steps: Array = [[1.0, 0.0]]  # share of the height, metres stepped back
	if kind == W.DECO or kind == W.LIMESTONE:
		steps = [[_rng.randf_range(0.35, 0.5), 0.0], [_rng.randf_range(0.65, 0.78), 2.4], [0.92, 4.6], [1.0, 6.4]]
	elif _rng.randf() < 0.5:
		steps = [[_rng.randf_range(0.12, 0.25), 0.0], [1.0, 2.6]]
	var most := minf(area.size.x, area.size.y) * 0.5 - 4.0
	_begin(area, height, GROUND + roundf(floors * steps[0][0]) * FLOOR)
	_foot(area, out, color, stone)
	var low := GROUND
	var first := 1.0
	for i in steps.size():
		var part := area.grow(-minf(steps[i][1], most))
		var count := maxf(1.0, roundf((floors - 1) * steps[i][0]) - (first - 1.0))
		var high := low + count * FLOOR
		for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			_side(part, side, low, high, count, kind, color, first)
		_flat_roof(part, high)
		var rim := Color(0.13, 0.14, 0.15) if not stone else color * 1.05
		_parapet(part, high - 0.1, Color(rim, 1.0), 1.4 if stone else 2.6)
		low = high
		first += count
		area = part
	_now.trims.trim = CityMesh.Trim.SHEET
	if kind == W.DECO and _rng.randf() < 0.6:
		_now.trims.turned([Vector2(area.size.x * 0.32, 0), Vector2(area.size.x * 0.26, 5), Vector2(area.size.x * 0.1, 10), Vector2(0.25, 13), Vector2(0.12, 26)] as Array[Vector2], _v3(area.get_center(), low), 8, Color(0.33, 0.44, 0.4), PI / 8.0)
	else:
		var top := area.grow(-area.size.x * 0.22)
		_now.trims.box(_v3(top.get_center(), low + 2.2), Vector3(top.size.x, 4.4, top.size.y), Color(0.24, 0.25, 0.26))
		if _rng.randf() < 0.4:
			_now.trims.bar(_v3(top.get_center(), low + 4.0), _v3(top.get_center(), low + 18.0), 0.3, Color(0.4, 0.1, 0.08))


## Lobby with entrances towards every street.
func _foot(area: Rect2, out: Vector2, color: Color, stone: bool) -> void:
	var paint := Color(color * 0.95 if stone else Color(0.4, 0.41, 0.42), 0.95)
	for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		if side != out and not _is_front(area, side):
			_side(area, side, 0.0, GROUND, 1.0, W.CONCRETE, Color(0.4, 0.38, 0.36, 0.3))
			continue
		var width := _span(area, side)
		var right := _right(side)
		var bays := maxi(3, roundi(width / 3.6))
		var left := _face(area, side) - right * width * 0.5
		for k in bays:
			_now.walls.wall(_v3(left + right * width * k / bays), _v3(right * width / bays), GROUND, 1.0, 1.0, W.DOOR if k == bays / 2 else W.LOBBY, paint, -_house, k)
		var turn := Basis(Vector3.UP, atan2(side.x, side.y))
		_now.trims.trim = CityMesh.Trim.MOULDING
		_now.trims.box(_v3(_face(area, side) + side * 0.1, GROUND), Vector3(width + 0.2, 0.4, 0.34), Color(paint * 0.85, 1.0), turn)
		_now.trims.box(_v3(_face(area, side) + right * width * ((bays / 2 + 0.5) / bays - 0.5) + side * 1.1, 3.7), Vector3(4.6, 0.22, 2.2), Color(0.1, 0.09, 0.07), turn)


func _landmark(area: Rect2, kind: StringName) -> void:
	match kind:
		&"glass":
			_tower(area, Vector2(0, -1), W.GLASS, 34)
		&"deco":
			_tower(area, Vector2(0, 1), W.DECO, 38)
		&"spire":  # limestone, stepped back again and again, with a mast
			var stone := Color(0.64, 0.6, 0.53, 0.75)
			_begin(area, 285.0, 24.0)
			_foot(area, Vector2(0, 1), stone, true)
			var low := GROUND
			var first := 1.0
			for step: Array in [[5, 0.0], [16, 4.0], [18, 7.0], [22, 9.5], [6, 12.0], [3, 14.0]]:
				var part := area.grow(-step[1])
				var high: float = low + step[0] * FLOOR
				for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
					_side(part, side, low, high, step[0], W.DECO, stone, first)
				_flat_roof(part, high)
				_parapet(part, high - 0.1, Color(stone, 1.0), 1.2)
				low = high
				first += step[0]
			_now.trims.trim = CityMesh.Trim.STEEL
			_now.trims.turned([Vector2(5.5, 0), Vector2(5.0, 9), Vector2(3.4, 11), Vector2(3.0, 20), Vector2(1.6, 23), Vector2(0.6, 26), Vector2(0.18, 52)] as Array[Vector2], _v3(area.get_center(), low), 12, Color(0.5, 0.52, 0.53))
		&"crown":  # brick and steel, with a crown of arches
			var brick := Color(0.6, 0.58, 0.55, 0.7)
			_begin(area, 205.0, 60.0)
			_foot(area, Vector2(0, -1), brick, true)
			var low := GROUND
			var first := 1.0
			for step: Array in [[16, 0.0], [12, 2.5], [18, 5.0]]:
				var part := area.grow(-step[1])
				var high: float = low + step[0] * FLOOR
				for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
					_side(part, side, low, high, step[0], W.DECO, brick, first)
				_flat_roof(part, high)
				_parapet(part, high - 0.1, Color(0.62, 0.64, 0.66), 1.2)
				low = high
				first += step[0]
			var steel := Color(0.66, 0.69, 0.72)
			_now.trims.trim = CityMesh.Trim.STEEL
			var at := area.get_center()
			var wide := area.size.y * 0.5 - 5.0
			for i in 6:  # each arch smaller and higher than the last
				var half := wide * (1.0 - i * 0.145)
				var y := low + i * 4.3
				_now.trims.turned([Vector2(half * 1.414, 0), Vector2(half * 1.36, 2.6), Vector2(half * 1.12, 4.8), Vector2(half * 0.7, 6.4)] as Array[Vector2], _v3(at, y), 4, steel * (1.0 - 0.05 * (i % 2)), PI / 4.0)
				for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
					for k in 3:
						var x := (k - 1) * half * 0.5
						var p := at + side * (half + 0.03) + _right(side) * x
						var w := _v3(_right(side) * half * 0.17)
						_now.walls.quad(_v3(p, y + 0.5) - w, _v3(p, y + 0.5) + w, _v3(p - side * half * 0.06, y + 2.7), _v3(p - side * half * 0.06, y + 2.7), Color(1, 1, 1, 1.4), Rect2(0.3 + i, 0.3 + k, 0.4, 0.2), W.GLASS, _house)
			_now.trims.turned([Vector2(2.4, 0), Vector2(0.9, 7), Vector2(0.12, 34)] as Array[Vector2], _v3(at, low + 27.5), 8, steel)
		&"prism":  # a square that turns by an eighth on its way up
			_begin(area, 262.0, 20.0)
			_foot(area, Vector2(0, 1), Color(0.5, 0.52, 0.54), false)
			var tint := Color(0.13, 0.22, 0.3, 0.8)
			for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				_side(area, side, GROUND, 21.6, 5, W.GLASS, tint, 1.0)
			var at := area.get_center()
			var low := 21.6
			var high := low + 62 * FLOOR
			var half := area.size.x * 0.5
			for i in 4:
				var corner := Vector2.from_angle(PI / 4.0 + i * PI / 2.0) * half * sqrt(2.0)
				var next := Vector2.from_angle(PI / 4.0 + (i + 1) * PI / 2.0) * half * sqrt(2.0)
				var above := Vector2.from_angle((i + 1) * PI / 2.0) * half
				var before := Vector2.from_angle(i * PI / 2.0) * half
				_now.walls.quad(_v3(at + next, low), _v3(at + corner, low), _v3(at + above, high), _v3(at + above, high), tint, Rect2(0, -68, 13, 62), W.GLASS, _house)
				_now.walls.quad(_v3(at + corner, low), _v3(at + corner, low), _v3(at + before, high), _v3(at + above, high), tint, Rect2(0, -68, 13, 62), W.GLASS, _house + 1.0)
			_now.trims.trim = CityMesh.Trim.STEEL
			_now.trims.turned([Vector2(half * 0.98, 0), Vector2(half * 0.98, 2.5), Vector2(0, 2.5)] as Array[Vector2], _v3(at, high), 4, Color(0.2, 0.22, 0.24))
			_now.trims.turned([Vector2(5, 0), Vector2(5, 1.2), Vector2(0.9, 1.4), Vector2(0.5, 30), Vector2(0.12, 46)] as Array[Vector2], _v3(at, high + 2.5), 8, Color(0.72, 0.74, 0.75))


# --- Drawing ----------------------------------------------------------------

func _draw_cells() -> void:
	for key in _cells:
		var cell := _cells[key]
		cell.walls.instance(CityMesh.wall_material(), self, "Walls %s" % key).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		if not cell.trims.is_empty():
			cell.trims.instance(CityMesh.trim_material(), self, "Trims %s" % key).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # too small to miss
		if not cell.near.is_empty():
			var near := cell.near.instance(CityMesh.trim_material(), self, "Near %s" % key)
			near.visibility_range_end = NEAR + CELL * 0.5
	_cells.clear()


func _draw_yards() -> void:
	var ground := CityMesh.new()
	for area: Rect2 in YARDS:
		var a := area.position
		var b := area.end
		ground.quad(Vector3(a.x, -0.003, b.y), Vector3(b.x, -0.003, b.y), Vector3(b.x, -0.003, a.y), Vector3(a.x, -0.003, a.y), Color.WHITE)
	PlanarMirror.lay(ground.instance(Surfaces.street(&"oldasphalt", Color(0.8, 0.8, 0.8)), self, "Yards"))


## Old advertisements on walls without windows that rise above the house next door and that the street can see.
func _paint_walls() -> void:
	var found: Array[Array] = []
	for side in places.sides:
		if side.bays > 0.0 or side.width < 6.0:
			continue
		var shades := places.in_front(side)
		var best := Rect2()
		var shape := Ads.Format.WALL_TALL
		for format: Ads.Format in [Ads.Format.WALL_TALL, Ads.Format.WALL_WIDE]:
			var area := places.bare_wall(side, shades, Ads.ASPECT[format])
			if area.get_area() > best.get_area():
				best = area
				shape = format
		if best.has_area():
			var seen := places.seen_from_street(side, best, world.surfaces)
			if seen > 0:
				found.append([side, best, shape, best.get_area() * (1.0 + 0.1 * seen)])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3])
	var free := {}  # paintings of each shape that no wall has yet
	for wall: Array in found:
		var side: SignPlaces.Facade = wall[0]
		var at := side.at((wall[1] as Rect2).get_center())
		if signs.murals.size() >= MURALS or signs.murals.any(func(other: Transform3D) -> bool: return other.origin.distance_to(at) < 35.0):
			continue
		var book := Ads.pages(wall[2])
		if free.get(wall[2], []).is_empty():
			free[wall[2]] = range(book.x, book.x + book.y)
		var pages: Array = free[wall[2]]
		var brick := side.color.get_luminance()
		pages.sort_custom(func(a: int, b: int) -> bool: return Ads.contrast(a, brick) > Ads.contrast(b, brick))
		signs.add_mural(side, wall[1], pages.pop_front())
		places.place(side, wall[1], SignPlaces.What.PAINT)


# --- Around the city --------------------------------------------------------

func _draw_river() -> void:
	var water := MeshInstance3D.new()
	water.name = "River"
	var plane := PlaneMesh.new()
	plane.size = Vector2(3600, 3600)
	var material := ShaderMaterial.new()
	material.shader = load("res://assets/shaders/water.gdshader")
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	var bumps := NoiseTexture2D.new()
	bumps.width = 256
	bumps.height = 256
	bumps.seamless = true
	bumps.as_normal_map = true
	bumps.bump_strength = 5.0
	bumps.generate_mipmaps = true
	bumps.noise = noise
	material.set_shader_parameter(&"waves", bumps)
	water_material = material
	plane.material = material
	water.mesh = plane
	water.position.y = -1.6
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PlanarMirror.lay(water)
	add_child(water)
	# Quay wall with a railing
	var quay := CityMesh.new()
	var rail := Color(0.1, 0.16, 0.14)
	const EDGE := SHORE - 8.0
	for out: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var turn := Basis(Vector3.UP, atan2(out.x, out.y))
		quay.box(_v3(out * (SHORE - 0.5), -1.0), Vector3(SHORE * 2.0, 2.3, 1.2), Color(0.42, 0.41, 0.39), turn)
		quay.box(_v3(out * (EDGE + 3.5), 0.0), Vector3(EDGE * 2.0 + 8.0, 0.08, 6.0), Color(0.5, 0.49, 0.46), turn)
		for y: float in [0.55, 1.08]:
			quay.box(_v3(out * EDGE, y), Vector3(EDGE * 2.0, 0.06, 0.06), rail, turn)
		for i in int(EDGE * 2.0 / 4.0) + 1:
			quay.box(_v3(out * EDGE + _right(out) * (i * 4.0 - EDGE), 0.55), Vector3(0.09, 1.15, 0.09), rail, turn)
	quay.instance(WorkshopProps.painted(&"concrete", 0.85), self, "Quay").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _draw_skyline() -> void:
	var far := CityMesh.new()
	var land := CityMesh.new()
	const SIDES := 48
	for k in SIDES:
		var one := Vector2.from_angle(k * TAU / SIDES)
		var two := Vector2.from_angle((k + 1) * TAU / SIDES)
		land.quad(_v3(one * 655.0, -0.6), _v3(two * 655.0, -0.6), _v3(two * 1500.0, 1.0), _v3(one * 1500.0, 1.0), Color(0.16, 0.2, 0.13))
	for i in 300:
		var angle := i * 2.39996
		var radius := _rng.randf_range(680.0, 960.0)
		var at := Vector2.from_angle(angle) * radius
		# Clusters of towers, lower quarters between them
		var centre := maxf(pow(maxf(cos(angle - 0.25), 0.0), 6.0), maxf(pow(maxf(cos(angle - 2.5), 0.0), 9.0), pow(maxf(cos(angle + 1.75), 0.0), 7.0)))
		var height := lerpf(_rng.randf_range(12, 34), _rng.randf_range(55, 210), centre * _rng.randf_range(0.45, 1.0))
		var size := Vector2(_rng.randf_range(20, 46), _rng.randf_range(20, 46))
		var kind: CityMesh.Wall = [W.GLASS, W.LIMESTONE, W.CONCRETE, W.BRICK, W.DECO][_rng.randi() % 5]
		var palette: Array[Color] = {W.GLASS: PANES, W.BRICK: BRICKS}.get(kind, STONES)
		var color := palette[_rng.randi() % palette.size()]
		color.a = _rng.randf_range(0.4, 0.8)
		var area := Rect2(at - size * 0.5, size)
		for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			if side.dot(at) < 0.0:  # the rest cannot be seen from here
				var right := _right(side)
				var width := _span(area, side)
				far.wall(_v3(_face(area, side) - right * width * 0.5, -1.0), _v3(right * width), height + 1.0, roundf(width / BAY), roundf(height / FLOOR), kind, color, 5000.0 + i)
	far.instance(CityMesh.wall_material(), self, "Skyline").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	land.instance(MeshBuilder.painted(1.0), self, "FarShore").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Suspension bridge over the river, seen from the end of Broadway.
func _draw_bridge() -> void:
	var stone := CityMesh.new()
	var steel := CityMesh.new()
	var granite := Color(0.5, 0.43, 0.35)
	var gray := Color(0.3, 0.32, 0.33)
	const Z := -46.0
	const DECK := 24.0
	const FIRST := 500.0
	const SECOND := 690.0
	for x: float in [FIRST, SECOND]:
		for z: float in [-13.0, 0.0, 13.0]:
			stone.box(Vector3(x, 33, Z + z), Vector3(9, 70, 5.0), granite)
		stone.box(Vector3(x, 12, Z), Vector3(10, 26, 31), granite * 0.95)
		stone.box(Vector3(x, 66, Z), Vector3(10, 9, 32), granite)
		stone.box(Vector3(x, 71.5, Z), Vector3(11.5, 2.2, 34), granite * 1.08)
		for side: float in [-6.5, 6.5]:  # pointed arches
			for k in 6:
				var up := k / 5.0
				for edge: float in [-1.0, 1.0]:
					stone.box(Vector3(x, 52.0 + up * 10.0, Z + side + edge * (4.0 - 4.0 * up * up) * 0.98), Vector3(9, 2.6, 1.8), granite * 0.97)
	stone.box(Vector3(442, 11, Z), Vector3(16, 26, 34), granite)
	steel.box(Vector3(660, DECK, Z), Vector3(440, 1.6, 25), gray)
	for z: float in [-12.4, 12.4]:
		steel.box(Vector3(660, DECK + 2.6, Z + z), Vector3(440, 0.5, 0.5), gray)
		var before := Vector3.ZERO
		for i in 81:
			var x := 440.0 + i * 5.5
			var sag := 0.0
			if x < FIRST:
				sag = lerpf(DECK + 1.0, 70.0, pow((x - 440.0) / (FIRST - 440.0), 1.25))
			elif x < SECOND:
				sag = DECK + 6.0 + (64.0 - DECK) * pow((x - (FIRST + SECOND) * 0.5) / ((SECOND - FIRST) * 0.5), 2.0)
			else:
				sag = lerpf(70.0, DECK + 1.0, pow(clampf((x - SECOND) / 190.0, 0.0, 1.0), 0.8))
			var p := Vector3(x, sag, Z + z)
			if i > 0:
				steel.bar(before, p, 0.75, gray)
			before = p
			if sag > DECK + 2.0:
				steel.bar(Vector3(x, DECK, Z + z), p, 0.14, gray)
	stone.instance(WorkshopProps.painted(&"block", 0.95), self, "BridgeTowers").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steel.instance(MeshBuilder.painted(0.6), self, "BridgeDeck").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Changes with any building, so that the light worked out for them can be checked (tests/bake/bake.gd).
func fingerprint() -> int:
	var places := PackedFloat32Array()
	for i in footprints.size():
		places.append_array([footprints[i].position.x, footprints[i].position.y, footprints[i].size.x, footprints[i].size.y, heights[i]])
	return hash(places)
