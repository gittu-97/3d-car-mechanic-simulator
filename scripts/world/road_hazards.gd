class_name RoadHazards
extends Node3D
## Speed bumps, potholes, drains, grates and manhole covers, and the steam that comes out of some of them.
## Bumps and potholes keep to the side streets: Broadway is the main road and the highway has to stay fast.
## Every thing takes a rectangle on the road (`taken`) before it is built, so nothing lies on anything else.

enum Kind { DRAIN, GRATE, MANHOLE }

const VIEW := 130.0
const STEAM_VIEW := 90.0
const JUNCTION := 12.0  ## m from the middle of a crossing: its asphalt, zebra crossings and stop lines
const LOOP_END := 17.0  ## the same where a street meets the highway
const APPROACH := 24.0  ## m before a crossing with lights, where a speed bump lies
const RESIDENTIAL := [["W 14 St", -266.0], ["W 14 St", -216.0]]  ## between the houses with gardens
const AGE := {"W 14 St": 1.0, "8 Av": 0.9, "E 42 St": 0.5, "5 Av": 0.4, "Park Av": 0.35}  ## how broken a street is
const SLOW := 5.5  ## m/s of ordinary drivers over a bump
const SIZES := {Kind.DRAIN: Vector2(0.9, 0.46), Kind.GRATE: Vector2(0.62, 0.62), Kind.MANHOLE: Vector2(0.74, 0.74)}  ## along and across the road
const PLUMES := 22
const PLUME_SPACING := 55.0
const WIND := Vector2(0.85, 0.525)  ## the way the gusts go in the trees and the grass (plant.gdshaderinc)
const TOP := 0.013  ## m, top of the iron: level with the asphalt of the crossings


class Grate:
	var kind: Kind
	var at: Vector2
	var along: Vector2  ## direction of the road
	var steaming := false

	func size() -> Vector2:  ## along X and Z
		var own: Vector2 = SIZES[kind]
		return own if along.x != 0.0 else Vector2(own.y, own.x)

	func area() -> Rect2:
		return Rect2(at - size() * 0.5, size())


var network: RoadNetwork
var relief := RoadRelief.new()
var grates: Array[Grate] = []
var plumes: Array[GPUParticles3D] = []
var taken: Array[Rect2] = []
var _rng := RandomNumberGenerator.new()
var _steam_kinds: Dictionary[Vector2, ParticleProcessMaterial] = {}
var _until := 0.0


func _ready() -> void:
	_rng.seed = 1907
	_place_bumps()
	_place_grates()
	_place_holes()
	_show_bumps()
	_show_holes()
	_show_grates()
	_choose_steam()


func _process(dt: float) -> void:
	_until -= dt
	if _until <= 0.0:
		_until = 0.25
		_blow()


# --- Places -------------------------------------------------------------------

## Room for something flat on the road?
func is_free(area: Rect2, margin := 0.35) -> bool:
	var wide := area.grow(margin)
	return not taken.any(func(other: Rect2) -> bool: return other.intersects(wide))


func _take(area: Rect2, margin := 0.35) -> bool:
	if not is_free(area, margin):
		return false
	taken.append(area)
	return true


## Rectangle on a street: `s` along it, `beside` its middle.
static func on_street(street: StreetPlan.Street, s: float, beside: float, size: Vector2) -> Rect2:
	var turned := size if street.along_x else Vector2(size.y, size.x)
	return Rect2(street.point(s, beside) - turned * 0.5, turned)


## Away from crossings, stop lines and the highway.
static func is_open(street: StreetPlan.Street, s: float, half := 0.0) -> bool:
	for other in StreetPlan.crossing_streets(street):
		if absf(other.at - s) < JUNCTION + half:
			return false
	for end: float in [street.from, street.to]:
		if absf(end) == (World.LOOP.x if street.along_x else World.LOOP.y) and absf(end - s) < LOOP_END + half:
			return false
	if s < street.from + half or s > street.to - half:
		return false
	return not (_is_main(street) and World.ZEBRAS.any(func(x: float) -> bool: return absf(x - s) < 4.0 + half))


static func _is_main(street: StreetPlan.Street) -> bool:
	return street.along_x and street.at == 0.0


static func _along(street: StreetPlan.Street) -> Vector2:
	return Vector2(1, 0) if street.along_x else Vector2(0, 1)


func _place_bumps() -> void:
	for data: Array in RESIDENTIAL:
		for street in StreetPlan.streets:
			if street.name == data[0]:
				_bump(street, data[1])
	for street in StreetPlan.streets:
		if _is_main(street):
			continue
		for other in StreetPlan.crossing_streets(street):
			for side: float in [-1.0, 1.0]:
				_bump(street, other.at + side * APPROACH)


func _bump(street: StreetPlan.Street, s: float) -> void:
	if not is_open(street, s, 4.0):
		return
	var at := street.point(s)
	if relief.bumps.any(func(other: RoadRelief.Bump) -> bool: return other.at.distance_to(at) < 34.0):
		return
	var half := street.width * 0.5 - 0.55  # leaves the gutter open
	if _take(on_street(street, s, 0.0, Vector2(RoadRelief.BUMP_HALF * 2.0, street.width))):
		relief.add_bump(at, _along(street), half)
		network.slow_near(at, 3.5, SLOW)


func _place_grates() -> void:
	for street in StreetPlan.streets:
		var lane := street.width * 0.25
		var gutter: float = street.width * 0.5 - 0.05 - SIZES[Kind.DRAIN].y * 0.5
		var s := street.from + 14.0
		var i := 0
		while s < street.to - 10.0:
			var side := 1.0 if i % 2 == 0 else -1.0
			# Both kerbs have drains; covers lie in the middle of a lane, between the wheels
			_grate(street, Kind.DRAIN, s, gutter)
			_grate(street, Kind.DRAIN, s + 1.0, -gutter)
			_grate(street, Kind.MANHOLE if i % 3 != 1 else Kind.GRATE, s + _rng.randf_range(9.0, 14.0), side * lane)
			_grate(street, Kind.GRATE if i % 3 != 1 else Kind.MANHOLE, s + _rng.randf_range(20.0, 25.0), -side * lane)
			s += _rng.randf_range(30.0, 36.0)
			i += 1


func _grate(street: StreetPlan.Street, kind: Kind, s: float, beside: float) -> void:
	for shift: float in [0.0, 3.0, -3.0, 6.0]:
		if is_open(street, s + shift, 0.5) and _take(on_street(street, s + shift, beside, SIZES[kind])):
			var grate := Grate.new()
			grate.kind = kind
			grate.at = street.point(s + shift, beside)
			grate.along = _along(street)
			grates.append(grate)
			return


func _place_holes() -> void:
	for street in StreetPlan.streets:
		var age: float = AGE.get(street.name, 0.0)
		if age <= 0.0:
			continue
		var s := street.from + 10.0
		while s < street.to - 5.0:
			s += _rng.randf_range(5.0, 15.0) / age
			for i in (2 if _rng.randf() < 0.3 * age else 1):  # one hole often brings another
				_hole(street, s + i * _rng.randf_range(1.5, 2.6))


func _hole(street: StreetPlan.Street, s: float) -> void:
	# Mostly where the wheels run
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	var beside := side * (street.width * 0.25 + (0.72 if _rng.randf() < 0.6 else -0.72) + _rng.randf_range(-0.2, 0.2))
	var long := _rng.randf_range(0.42, 1.0)
	var half := Vector2(long, long * _rng.randf_range(0.68, 1.0))
	var turn := _rng.randf() * TAU
	var depth := lerpf(0.038, 0.075, clampf((long - 0.42) / 0.58 * 0.6 + _rng.randf() * 0.4, 0.0, 1.0))
	var shape := _rng.randi() % RoadRelief.SHAPES
	var water := maxf(0.0, _rng.randf_range(-0.9, 1.0))
	var right := Vector2(cos(turn), -sin(turn)) * half.x
	var down := Vector2(sin(turn), cos(turn)) * half.y
	var reach := Vector2(Vector2(right.x, down.x).length(), Vector2(right.y, down.y).length())  # of the turned oval
	var across := reach.y if street.along_x else reach.x
	var along := reach.x if street.along_x else reach.y
	# Between the yellow line and the gutter
	var room := Vector2(0.22 + across, street.width * 0.5 - 0.1 - across)
	if room.x > room.y or not is_open(street, s, along):
		return
	beside = side * clampf(absf(beside), room.x, room.y)
	if _take(on_street(street, s, beside, Vector2(along, across) * 2.0)):
		relief.add_hole(street.point(s, beside), turn, half, depth, shape, water)


# --- Looks --------------------------------------------------------------------

func _show_bumps() -> void:
	var body := StaticBody3D.new()
	body.name = "BumpShapes"
	body.collision_layer = Layers.ROAD
	body.set_meta(&"surface", SurfaceMap.Kind.ASPHALT)
	add_child(body)
	var meshes: Dictionary[float, Mesh] = {}
	var shapes: Dictionary[float, Shape3D] = {}
	for bump in relief.bumps:
		if not meshes.has(bump.half):
			meshes[bump.half] = _bump_mesh(bump.half)
			shapes[bump.half] = _bump_shape(bump.half)
		var turn := Basis(Vector3.UP, atan2(bump.along.x, bump.along.y))
		var node := MeshInstance3D.new()
		node.name = "Bump"
		node.mesh = meshes[bump.half]
		node.transform = Transform3D(turn, Vector3(bump.at.x, 0, bump.at.y))
		node.visibility_range_end = 220.0
		PlanarMirror.lay(node)
		add_child(node, true)
		var solid := CollisionShape3D.new()
		solid.shape = shapes[bump.half]
		solid.transform = node.transform
		body.add_child(solid)


## Across the road along X, with the profile that the wheels feel.
static func _bump_mesh(half: float) -> Mesh:
	var place := func(u: float, v: float) -> Vector3:
		# More points where the ends slope down
		var x := lerpf(-half, half, u)
		if u > 0.0 and u < 1.0:
			var inner := half - RoadRelief.BUMP_END
			x = lerpf(-half, -inner, u / 0.2) if u < 0.2 else (lerpf(inner, half, (u - 0.8) / 0.2) if u > 0.8 else lerpf(-inner, inner, (u - 0.2) / 0.6))
		var z := lerpf(-1.0, 1.0, v) * RoadRelief.BUMP_HALF
		return Vector3(x, 0.004 + RoadRelief.bump_profile(z) * smoothstep(0.0, RoadRelief.BUMP_END, half - absf(x)), z)
	var b := MeshBuilder.new()
	b.patch(place, 20, 18)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/bump.gdshader")
	mat.set_shader_parameter(&"picture", Surfaces.picture("oldasphalt"))
	mat.set_shader_parameter(&"bumps", Surfaces.picture("rubber_n"))
	mat.set_shader_parameter(&"gloss", Surfaces.picture("oldasphalt_r"))
	mat.set_shader_parameter(&"noise", Surfaces.noise())
	mat.set_shader_parameter(&"lane", (half + 0.55) * 0.5)
	return b.mesh(mat)


static func _bump_shape(half: float) -> Shape3D:
	var points := PackedVector3Array()
	var inner := half - RoadRelief.BUMP_END
	for i in 9:
		var z := lerpf(-1.0, 1.0, i / 8.0) * RoadRelief.BUMP_HALF
		for x: float in [-inner, inner]:
			points.append(Vector3(x, RoadRelief.bump_profile(z), z))
	for x: float in [-half, half]:
		for z: float in [-RoadRelief.BUMP_HALF, RoadRelief.BUMP_HALF]:
			points.append(Vector3(x, 0, z))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return shape


func _show_holes() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/pothole.gdshader")
	mat.render_priority = -1  # below steam, glass and rain
	mat.set_shader_parameter(&"shapes", RoadRelief.pictures())
	mat.set_shader_parameter(&"asphalt", Surfaces.picture("oldasphalt"))
	mat.set_shader_parameter(&"gravel", Surfaces.picture("gravel"))
	mat.set_shader_parameter(&"gravel_bumps", Surfaces.picture("gravel_n"))
	mat.set_shader_parameter(&"noise", Surfaces.noise())
	var card := PlaneMesh.new()
	card.size = Vector2.ONE
	card.material = mat
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = card
	many.instance_count = relief.holes.size()
	for i in relief.holes.size():
		var hole := relief.holes[i]
		var turn := Basis(Vector3.UP, hole.turn) * Basis.from_scale(Vector3(hole.half.x * 2.0, 1, hole.half.y * 2.0))
		many.set_instance_transform(i, Transform3D(turn, Vector3(hole.at.x, 0.005, hole.at.y)))
		many.set_instance_custom_data(i, Color(hole.depth, hole.shape, hole.water, i * 0.37))
	var node := MultiMeshInstance3D.new()
	node.name = "Potholes"
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PlanarMirror.lay(node)
	add_child(node)


func _show_grates() -> void:
	var iron := MeshBuilder.new()
	var pits := MeshBuilder.new()
	for grate in grates:
		var shade := _rng.randf_range(0.8, 1.15)
		iron.tinted(Color(0.36, 0.35, 0.34) * shade if _rng.randf() < 0.7 else Color(0.38, 0.27, 0.2) * shade)
		match grate.kind:
			Kind.DRAIN: _drain(iron, pits, grate)
			Kind.GRATE: _square(iron, pits, grate)
			Kind.MANHOLE: _manhole(iron, pits, grate)
	var dark := ShaderMaterial.new()
	dark.shader = load("res://assets/shaders/pit.gdshader")
	dark.set_shader_parameter(&"noise", Surfaces.noise())
	for part in iron.instance_cells(WorkshopProps.painted(&"metal", 0.8, 0.35), self, "Iron") + pits.instance_cells(dark, self, "Shafts"):
		part.visibility_range_end = VIEW
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		PlanarMirror.lay(part)


## Opening with a shaft below it. The size goes to the shader in the colour.
static func _pit(pits: MeshBuilder, at: Vector2, size: Vector2, y: float, circle := false) -> void:
	var h := size * 0.5
	pits.tinted(Color(size.x, size.y, 1.0 if circle else 0.0))
	pits.quad(Vector3(at.x - h.x, y, at.y - h.y), Vector3(at.x + h.x, y, at.y - h.y), Vector3(at.x + h.x, y, at.y + h.y), Vector3(at.x - h.x, y, at.y + h.y))


## `long` runs along the road, `wide` across it.
static func _bar(iron: MeshBuilder, grate: Grate, s: float, beside: float, long: float, wide: float, top := TOP) -> void:
	var across := Vector2(grate.along.y, grate.along.x)
	var p := grate.at + grate.along * s + across * beside
	var size := grate.along * long + across * wide
	iron.box(Vector3(p.x, top * 0.5, p.y), Vector3(size.x, top, size.y))


static func _frame(iron: MeshBuilder, grate: Grate, rim: float) -> void:
	var size: Vector2 = SIZES[grate.kind]
	for side: float in [-1.0, 1.0]:
		_bar(iron, grate, 0.0, side * (size.y - rim) * 0.5, size.x, rim)
		_bar(iron, grate, side * (size.x - rim) * 0.5, 0.0, rim, size.y - rim * 2.0)


## Storm drain at the kerb. Its bars lie across the road, or bicycle wheels would fall in.
static func _drain(iron: MeshBuilder, pits: MeshBuilder, grate: Grate) -> void:
	var size: Vector2 = SIZES[Kind.DRAIN]
	_pit(pits, grate.at, grate.size() - Vector2.ONE * 0.04, 0.003)
	_frame(iron, grate, 0.045)
	for i in 14:
		_bar(iron, grate, ((i + 0.5) / 14.0 - 0.5) * (size.x - 0.09), 0.0, 0.024, size.y - 0.08, TOP - 0.002)
	_bar(iron, grate, 0.0, 0.0, size.x - 0.08, 0.03, TOP - 0.003)


static func _square(iron: MeshBuilder, pits: MeshBuilder, grate: Grate) -> void:
	var size: Vector2 = SIZES[Kind.GRATE]
	_pit(pits, grate.at, grate.size() - Vector2.ONE * 0.04, 0.003)
	_frame(iron, grate, 0.05)
	for i in 9:
		_bar(iron, grate, ((i + 0.5) / 9.0 - 0.5) * (size.x - 0.1), 0.0, 0.026, size.y - 0.09, TOP - 0.002)
	for i in 3:
		_bar(iron, grate, 0.0, (i - 1) * 0.15, size.x - 0.09, 0.026, TOP - 0.003)


## Cast cover in a ring, with raised squares and eight vent holes.
static func _manhole(iron: MeshBuilder, pits: MeshBuilder, grate: Grate) -> void:
	var at := Vector3(grate.at.x, 0, grate.at.y)
	var radius: float = SIZES[Kind.MANHOLE].x * 0.5
	iron.lathe(PackedVector2Array([Vector2(radius, 0.0), Vector2(radius - 0.004, TOP), Vector2(radius - 0.04, TOP), Vector2(radius - 0.044, 0.004),
			Vector2(radius - 0.052, 0.004), Vector2(radius - 0.056, TOP - 0.005), Vector2(0.0, TOP - 0.005)]), at, Vector3.UP, 28)
	var worn := iron.tint * 1.35  # tires keep the raised squares bright
	iron.tinted(Color(worn, 1.0))
	for x in range(-4, 5):
		for z in range(-4, 5):
			var p := Vector2(x, z) * 0.066
			if p.length() < 0.225:
				iron.box(at + Vector3(p.x, TOP - 0.003, p.y), Vector3(0.042, 0.01, 0.042))
	for i in 8:
		_pit(pits, grate.at + Vector2.from_angle((i + 0.5) * TAU / 8.0) * 0.272, Vector2.ONE * 0.046, TOP - 0.0035, true)


# --- Steam --------------------------------------------------------------------

## Steam comes out of some of the grates, spread over the city, and from nowhere else.
func _choose_steam() -> void:
	var order := range(grates.size())
	for i in range(order.size() - 1, 0, -1):
		var other := _rng.randi() % (i + 1)
		var held: int = order[i]
		order[i] = order[other]
		order[other] = held
	for i: int in order:
		var grate := grates[i]
		if plumes.size() >= PLUMES:
			break
		if grates.any(func(one: Grate) -> bool: return one.steaming and one.at.distance_to(grate.at) < PLUME_SPACING):
			continue
		grate.steaming = true
		plumes.append(_steam(grate))
	_blow()


func _steam(grate: Grate) -> GPUParticles3D:
	var opening := grate.size() * 0.5 - Vector2.ONE * 0.06
	if not _steam_kinds.has(opening):
		_steam_kinds[opening] = _steam_process(opening)
	var steam := GPUParticles3D.new()
	steam.name = "Steam"
	steam.amount = 30
	steam.lifetime = 3.8
	steam.process_material = _steam_kinds[opening]
	steam.draw_pass_1 = _puff()
	steam.position = Vector3(grate.at.x, TOP, grate.at.y)
	steam.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(9, 8, 9))
	steam.visibility_range_end = STEAM_VIEW
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(steam, true)
	return steam


static var _puff_mesh: QuadMesh

static func _puff() -> QuadMesh:
	if _puff_mesh == null:
		_puff_mesh = QuadMesh.new()
		_puff_mesh.material = Surfaces.smoke(1.0, 0.22)  # soft only close to the iron: it is seen coming through the slots
	return _puff_mesh


## Thin wisps from all over the opening that rise, grow, curl and drift away with the wind.
static func _steam_process(opening: Vector2) -> ParticleProcessMaterial:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(opening.x, 0.002, opening.y)
	process.direction = Vector3.UP
	process.spread = 6.0
	process.initial_velocity_min = 0.8
	process.initial_velocity_max = 1.6
	process.angle_max = 360.0
	process.scale_min = 0.7
	process.scale_max = 1.2
	process.turbulence_enabled = true  # noise without sources (curl): the plume twists instead of spreading like a fan
	process.turbulence_noise_strength = 0.7
	process.turbulence_noise_scale = 3.0
	process.turbulence_noise_speed = Vector3(0.3, 0.5, 0.2)
	process.turbulence_influence_min = 0.02
	process.turbulence_influence_max = 0.07
	var growth := Curve.new()
	growth.max_value = 3.0
	growth.add_point(Vector2(0, 0.22))
	growth.add_point(Vector2(0.25, 0.9))
	growth.add_point(Vector2(1, 2.5))
	var sizes := CurveTexture.new()
	sizes.curve = growth
	process.scale_curve = sizes
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.0))
	ramp.add_point(0.06, Color(1, 1, 1, 0.5))
	ramp.add_point(0.45, Color(1, 1, 1, 0.34))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var colors := GradientTexture1D.new()
	colors.gradient = ramp
	process.color_ramp = colors
	return process


## The wind takes the steam along: harder in gusts and in bad weather.
func _blow() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var gust := 0.6 + 0.3 * sin(now * 0.43) + 0.2 * sin(now * 1.13 + 1.0) + 0.7 * Climate.rain
	for process: ParticleProcessMaterial in _steam_kinds.values():
		process.gravity = Vector3(WIND.x * gust * 0.55, 0.22, WIND.y * gust * 0.55)


## The grate a plume belongs to.
func grate_of(plume: GPUParticles3D) -> Grate:
	for grate in grates:
		if grate.steaming and grate.at.distance_to(Vector2(plume.global_position.x, plume.global_position.z)) < 0.01:
			return grate
	return null
