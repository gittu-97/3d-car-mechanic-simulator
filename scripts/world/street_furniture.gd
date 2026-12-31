class_name StreetFurniture
extends Node3D
## Road signs, stop lines, crossings and the small things that stand beside a street.

const VIEW := 130.0  ## metres at which sign texts are dropped

var world: World
var signs := 0
var _metal := MeshBuilder.new()
var _faces := MeshBuilder.new()  ## painted
var _things := MeshBuilder.new()  ## painted
var _paint := MeshBuilder.new()


func _ready() -> void:
	_mark_junctions()
	_place_signs()
	_place_things()
	_metal.instance(MeshBuilder.material(Color(0.42, 0.44, 0.45), 0.5, 0.5), self, "Posts")
	_faces.instance_cells(MeshBuilder.painted(0.55), self, "Signs")
	_things.instance_cells(WorkshopProps.painted(&"metal", 0.85), self, "Things")
	_paint.instance(MeshBuilder.material(Color(0.82, 0.82, 0.78), 0.85), self, "Crossings")


func _flat(center: Vector2, size: Vector2) -> void:
	var h := size * 0.5
	const Y := 0.018
	_paint.quad(Vector3(center.x - h.x, Y, center.y - h.y), Vector3(center.x + h.x, Y, center.y - h.y),
			Vector3(center.x + h.x, Y, center.y + h.y), Vector3(center.x - h.x, Y, center.y + h.y))


## Stripes across a road. `along_x`: people walk along X, so the road runs along Z.
func _zebra(center: Vector2, width: float, along_x: bool) -> void:
	var count := int(width / 1.0)
	for i in count:
		var offset := (i - (count - 1) * 0.5) * 1.0
		_flat(center + (Vector2(offset, 0) if along_x else Vector2(0, offset)), Vector2(0.5, 2.2) if along_x else Vector2(2.2, 0.5))


func _mark_junctions() -> void:
	for crossing in StreetPlan.crossings():
		_zebra((crossing.a + crossing.b) * 0.5, crossing.width - 0.6, crossing.a.y == crossing.b.y)
	for x: float in World.ZEBRAS:
		_zebra(Vector2(x, 0), 8.4, false)
	# Stop lines where lanes end
	for lane in world.network.lanes:
		if lane.major:
			continue
		var end := lane.points[-1]
		var ahead := (end - lane.points[-2]).normalized()
		_flat(end + ahead * 1.2, Vector2(3.4, 0.4) if absf(ahead.y) > 0.5 else Vector2(0.4, 3.4))


# --- Signs ------------------------------------------------------------------

func _place_signs() -> void:
	var loop := World.LOOP
	var a := World.AVENUE_X
	var c := World.CEDAR_Z
	var east := Vector2(1, 0)
	var west := Vector2(-1, 0)
	var south := Vector2(0, 1)
	var north := Vector2(0, -1)
	# position on the road's middle, direction of travel, distance to the right, kind, text
	for data: Array in [
			[Vector2(-loop.x + 9.5, 0), west, 7.1, &"stop"], [Vector2(loop.x - 9.5, 0), east, 7.1, &"stop"],
			[Vector2(a, -loop.y + 9.5), north, 5.4, &"stop"], [Vector2(a, loop.y - 9.5), south, 5.4, &"stop"],
			[Vector2(-loop.x + 9.5, c), west, 6.7, &"stop"],
			[Vector2(World.PAD_ROAD_X, 11), north, 5.0, &"yield"],
			[Vector2(-272, 0), east, 7.1, &"limit", "50"], [Vector2(272, 0), west, 7.1, &"limit", "50"],
			[Vector2(a, -196), south, 7.1, &"limit", "50"], [Vector2(a, 196), north, 7.1, &"limit", "50"],
			[Vector2(-272, c), east, 6.7, &"limit", "50"],
			[Vector2(75, -loop.y), east, 7.7, &"limit", "80"], [Vector2(5, -loop.y), west, 7.7, &"limit", "80"],
			[Vector2(75, loop.y), east, 7.7, &"limit", "80"], [Vector2(5, loop.y), west, 7.7, &"limit", "80"],
			[Vector2(loop.x, 35), south, 7.7, &"limit", "80"], [Vector2(loop.x, -35), north, 7.7, &"limit", "80"],
			[Vector2(-loop.x, -35), north, 7.7, &"limit", "80"], [Vector2(-loop.x, 135), south, 7.7, &"limit", "80"],
			[Vector2(205, -loop.y), east, 7.7, &"curve"], [Vector2(-205, -loop.y), west, 7.7, &"curve"],
			[Vector2(205, loop.y), east, 7.7, &"curve"], [Vector2(-205, loop.y), west, 7.7, &"curve"],
			[Vector2(loop.x, 125), south, 7.7, &"curve"], [Vector2(loop.x, -125), north, 7.7, &"curve"],
			[Vector2(-loop.x, -125), north, 7.7, &"curve"], [Vector2(-loop.x, 145), south, 7.7, &"curve"],
			[Vector2(-24, 0), east, 7.1, &"lights"], [Vector2(104, 0), west, 7.1, &"lights"],
			[Vector2(a, -62), south, 7.1, &"lights"], [Vector2(a, 160), north, 7.1, &"lights"],
			[Vector2(-26, c), east, 6.7, &"lights"],
			[Vector2(170, -210.5), north, 5.4, &"stop"], [Vector2(-170, 210.5), south, 5.4, &"stop"], [Vector2(290.5, -75), east, 5.4, &"stop"],
			[Vector2(170, -196), south, 7.1, &"limit", "50"], [Vector2(-170, 196), north, 7.1, &"limit", "50"], [Vector2(272, -75), west, 7.1, &"limit", "50"],
			[Vector2(-232, 0), east, 7.1, &"lights"], [Vector2(232, 0), west, 7.1, &"lights"], [Vector2(170, -140), south, 7.1, &"lights"], [Vector2(-170, 160), north, 7.1, &"lights"],
			[Vector2(-250, 0), east, 7.3, &"guide", "AUTO PARTS  100 m\nDEALER  175 m\nGARAGE  250 m"],
			[Vector2(250, 0), west, 7.3, &"guide", "CITY FUEL  160 m\nGARAGE  250 m\nDEALER  325 m"],
			[Vector2(-8, 0), east, 7.3, &"guide", "CITY FUEL  100 m\nTEST TRACK  180 m"],
			[Vector2(265, -loop.y + 105), south, 7.7, &"none"]]:
		if data[3] != &"none":
			_sign(data[0], data[1], data[2], data[3], data[4] if data.size() > 4 else "")
	for x: float in World.ZEBRAS:
		_sign(Vector2(x - 2.2, 0), east, 7.1, &"crossing")
		_sign(Vector2(x + 2.2, 0), west, 7.1, &"crossing")
	for at in StreetPlan.junctions():
		var names := StreetPlan.streets.filter(func(street: StreetPlan.Street) -> bool: return is_equal_approx(street.at, at.y if street.along_x else at.x) and street.touches(at.x if street.along_x else at.y))
		_street_names(at + Vector2(-7.6, -7.4), names[0].name if names[0].along_x else names[1].name, names[1].name if names[0].along_x else names[0].name)
	for street in StreetPlan.streets:
		for end: float in [street.from, street.to]:
			if absf(end) == (World.LOOP.x if street.along_x else World.LOOP.y):
				var at := street.point(end - signf(end) * 8.5, 8.0 * signf(end))
				_street_names(at, street.name if street.along_x else "Riverside Dr", "Riverside Dr" if street.along_x else street.name)
	_chevrons()


func _post(at: Vector3, height: float, solid := true) -> void:
	_metal.cylinder(at + Vector3(0, height * 0.5, 0), Vector3.UP, 0.035, height, 8)
	if solid:
		world.add_solid(Vector3(0.09, height, 0.09), at + Vector3(0, height * 0.5, 0))


func _label(text: String, at: Vector3, facing: Basis, height: float, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = Signage.print_font()
	label.font_size = 64
	label.pixel_size = height / 64.0
	label.modulate = color
	label.outline_size = 0
	label.shaded = true
	label.transform = Transform3D(facing, at)
	label.visibility_range_end = VIEW
	add_child(label)


func _sign(on_road: Vector2, travel: Vector2, right: float, kind: StringName, text := "") -> void:
	signs += 1
	var spot := on_road + Vector2(-travel.y, travel.x) * right
	var base := _off_driveways(Vector3(spot.x, 0, spot.y), Vector2(0.4, 2.7 if kind == &"guide" else 0.5))
	var out := Vector3(-travel.x, 0, -travel.y)  # towards the driver
	for i in 4:  # no tree in front of it
		var before := base + out * (i * 3.5)
		world.standing.append(Vector3(before.x, 3.0 if kind == &"guide" else 1.6, before.z))
	var facing := Basis(Vector3.UP.cross(out), Vector3.UP, out)
	var height := 2.35
	var plate := base + Vector3(0, height, 0) + out * 0.05
	var red := Color(0.7, 0.04, 0.03)
	var white := Color(0.88, 0.88, 0.86)
	var black := Color(0.03, 0.03, 0.03)
	var bare := Color(0.5, 0.51, 0.52)  # metal on the back
	match kind:
		&"stop":
			_disc(plate, out, 0.42, 8, white)
			_disc(plate + out * 0.012, out, 0.38, 8, red)
			_label("STOP", plate + out * 0.03, facing, 0.24, white)
		&"limit":
			_disc(plate, out, 0.38, 28, red)
			_disc(plate + out * 0.012, out, 0.29, 28, white)
			_label(text, plate + out * 0.03, facing, 0.34, black)
		&"yield":
			_triangle(plate, facing, 0.5, red, true)
			_triangle(plate + out * 0.012, facing, 0.31, white, true)
		&"curve", &"lights":
			_triangle(plate, facing, 0.5, red, false)
			_triangle(plate + out * 0.012, facing, 0.34, white, false)
			if kind == &"lights":
				var colors := [Color(0.8, 0.05, 0.03), Color(0.9, 0.6, 0.05), Color(0.05, 0.6, 0.15)]
				for i in 3:
					_disc(plate + Vector3(0, 0.07 - i * 0.115, 0) + out * 0.02, out, 0.045, 12, colors[i])
			else:  # every corner of the loop turns away from the side of the sign
				_label("↱" if _turns_right(on_road, travel) else "↰", plate + Vector3(0, -0.06, 0) + out * 0.03, facing, 0.36, black)
		&"crossing":
			_faces.tinted(Color(0.03, 0.14, 0.5)).box(plate, Vector3(0.72, 0.72, 0.02), facing)
			_triangle(plate + out * 0.014, facing, 0.31, white, false)
			_disc(plate + Vector3(0, 0.05, 0) + out * 0.02, out, 0.035, 10, black)
			for limb: Array in [[Vector3(0, -0.03, 0), 0.12, 0.0], [Vector3(-0.03, -0.12, 0), 0.12, -0.4], [Vector3(0.03, -0.12, 0), 0.12, 0.4]]:
				_faces.box(plate + facing * (limb[0] as Vector3) + out * 0.024, Vector3(0.026, limb[1], 0.004), facing * Basis(Vector3.BACK, limb[2]))
		&"guide":
			var lines := text.count("\n") + 1
			var size := Vector3(3.0, 0.42 * lines + 0.25, 0.04)
			plate = base + Vector3(0, 2.2 + size.y * 0.5, 0) + out * 0.06 + facing.x * 1.2
			_faces.tinted(white).box(plate, size, facing)
			_faces.tinted(Color(0.02, 0.27, 0.13)).box(plate + out * 0.006, size - Vector3(0.1, 0.1, 0), facing)
			_label(text, plate + out * 0.04, facing, 0.27, white)
			_faces.tinted(bare).box(plate - out * 0.025, size - Vector3(0.02, 0.02, 0.01), facing)
			height = 2.2 + size.y
			_post(base + facing.x * 2.4, height)
	var behind := plate - out * 0.012
	match kind:
		&"stop": _disc(behind, out, 0.42, 8, bare)
		&"limit": _disc(behind, out, 0.38, 28, bare)
		&"yield", &"curve", &"lights": _triangle(behind, facing, 0.5, bare, kind == &"yield")
		&"crossing": _faces.tinted(bare).box(behind, Vector3(0.71, 0.71, 0.008), facing)
	_post(base, height + 0.1)


func _turns_right(on_road: Vector2, travel: Vector2) -> bool:
	return travel.cross(-on_road) > 0.0  # the loop bends around the town in the middle


func _disc(at: Vector3, out: Vector3, radius: float, segments: int, color: Color) -> void:
	var facing := Basis(Vector3.UP.cross(out), Vector3.UP, out)
	_faces.tinted(color).patch(func(u: float, v: float) -> Vector3:
		var angle := -(u + 0.5 / segments) * TAU
		return at + facing * (Vector3(cos(angle), sin(angle), 0) * radius * v), segments, 1)


func _triangle(at: Vector3, facing: Basis, radius: float, color: Color, down: bool) -> void:
	var turn := -1.0 if down else 1.0
	var p: Array[Vector3] = []
	for i in 3:
		p.append(at + facing * (Vector3(sin(i * TAU / 3.0), cos(i * TAU / 3.0) * turn, 0) * radius))
	_faces.tinted(color).quad(p[0], p[1], p[2], p[2])


func _street_names(at: Vector2, along_x: String, along_z: String) -> void:
	signs += 1
	var base := Vector3(at.x, 0, at.y)
	_post(base, 3.0)
	world.standing.append(Vector3(at.x, 0.4, at.y))
	for data: Array in [[along_x, 2.95, Basis.IDENTITY], [along_z, 2.68, Basis(Vector3.UP, PI * 0.5)]]:
		var facing: Basis = data[2]
		_faces.tinted(Color(0.01, 0.25, 0.13)).box(base + Vector3(0, data[1], 0), Vector3(1.25, 0.24, 0.03), facing)
		for side: float in [0.0, PI]:
			var turned := facing * Basis(Vector3.UP, side)
			_label(data[0], base + Vector3(0, data[1], 0) + turned.z * 0.02, turned, 0.19, Color(0.9, 0.9, 0.88))


## Arrow boards on the outside of the highway bends, readable from both directions.
func _chevrons() -> void:
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var center := corner * (World.LOOP - Vector2.ONE * World.LOOP_RADIUS)
		for i in 5:
			var angle := corner.angle() + deg_to_rad(-32 + i * 16)
			var p := center + Vector2.from_angle(angle) * (World.LOOP_RADIUS + 9.5)
			var base := Vector3(p.x, 0, p.y)
			var out := Vector3(-cos(angle), 0, -sin(angle))
			var facing := Basis(Vector3.UP.cross(out), Vector3.UP, out)
			_post(base, 1.5)
			_faces.tinted(Color(0.85, 0.68, 0.05)).box(base + Vector3(0, 1.3, 0) + out * 0.05, Vector3(1.1, 0.62, 0.03), facing)
			_label("◄   ►", base + Vector3(0, 1.3, 0) + out * 0.08, facing, 0.42, Color(0.03, 0.03, 0.03))


## The nearest place along the street where a thing of this half size blocks no driveway or path.
func _off_driveways(at: Vector3, half: Vector2) -> Vector3:
	for i in 40:
		var x := at.x + ceilf(i * 0.5) * 0.3 * (1.0 if i % 2 == 0 else -1.0)
		var area := Rect2(Vector2(x, at.z) - half, half * 2.0)
		if not world.driveways.any(func(way: Rect2) -> bool: return way.intersects(area)):
			return Vector3(x, at.y, at.z)
	return at


# --- Things -----------------------------------------------------------------

func _place_things() -> void:
	for data: Array in [[-205.0, 1.0], [-128.0, -1.0], [-45.0, 1.0], [-14.0, 1.0], [22.0, -1.0], [62.0, 1.0], [112.0, -1.0], [205.0, 1.0]]:
		var side: float = data[1]
		var at := _off_driveways(Vector3(data[0] + 0.35, 0, side * 7.25), Vector2(1.35, 0.4)) - Vector3(0.35, 0, 0)
		# Bench facing the street, with a bin beside it
		at.y = world.walk_height(at)
		world.standing.append(Vector3(at.x, 1.9, at.z))
		Props.put(self, &"bench", at, PI if side > 0.0 else 0.0, 0.88, VIEW)
		world.add_solid(Vector3(1.7, 0.9, 0.5), at + Vector3(0, 0.45, 0))
		var bin := at + Vector3(1.4, 0, 0)
		Props.put(self, [&"trash_can", &"trash_can_rusty"][roundi(absf(data[0])) % 2], bin, data[0], 0.82, VIEW)
		if roundi(absf(data[0])) % 3 == 2:
			Props.put(self, &"trashbag", bin + Vector3(0.1, 0, side * 0.55), data[0], 0.9, VIEW)
		world.add_solid(Vector3(0.4, 0.9, 0.4), bin + Vector3(0, 0.45, 0))
	for data: Array in [[-178.0, -1.0], [-60.0, 1.0], [14.0, 1.0], [148.0, -1.0], [236.0, 1.0]]:
		var at := _off_driveways(Vector3(data[0], 0, data[1] * 7.1), Vector2(0.4, 0.4))
		at.y = world.walk_height(at)
		world.standing.append(Vector3(at.x, 0.4, at.z))
		Props.put(self, &"hydrant", at, PI if data[1] > 0.0 else 0.0, 1.0, VIEW)
		world.add_solid(Vector3(0.26, 0.75, 0.26), at + Vector3(0, 0.38, 0))
	# Manhole covers and repaired spots make the asphalt look used
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var patches := MeshBuilder.new()
	for i in 34:
		var x := rng.randf_range(-280, 280)
		var lane := rng.randf_range(-3.4, 3.4)
		if absf(x - World.AVENUE_X) < 9.0 or World.ZEBRAS.any(func(z: float) -> bool: return absf(x - z) < 4.0):
			continue
		if i % 3 == 0:
			_things.tinted(Color(0.09, 0.09, 0.1)).cylinder(Vector3(x, -0.004, lane), Vector3.UP, 0.33, 0.02, 20)
		else:
			var h := Vector2(rng.randf_range(0.7, 2.6), rng.randf_range(0.4, 1.0))
			patches.quad(Vector3(x - h.x, 0.004, lane - h.y), Vector3(x + h.x, 0.004, lane - h.y), Vector3(x + h.x, 0.004, lane + h.y), Vector3(x - h.x, 0.004, lane + h.y))
	PlanarMirror.lay(patches.instance(Surfaces.street(&"oldasphalt", Color(0.85, 0.85, 0.86)), self, "RoadRepairs"))
