class_name World
extends Node3D
## Builds the city: terrain, roads (StreetPlan), buildings (City), trees, the garage and the proving ground.
## The ground is one flat collider at y = 0; road type comes from the SurfaceMap.

const HALF := 440
const LOOP := Vector2(300, 220)
const LOOP_RADIUS := 60.0
const AVENUE_X := 40.0  ## 5th Avenue
const CEDAR_Z := 100.0  ## 14th Street
const PAD := Rect2(110, 50, 120, 100)
const PAD_ROAD_X := 170.0
const STATION_X := 90.0  ## plots on the north side of Broadway used by businesses
const SHOP_X := -150.0
const DEALER_X := -75.0
const SPUR := Vector2(226.0, 398.0)  ## from the highway along the avenue's line to the desert tunnel
const CURB := 5.65  ## distance of the sidewalk's middle from the middle of the road
const ZEBRAS := [-112.0, -28.0, 128.0]  ## crossings without lights on Broadway

var surfaces := SurfaceMap.new(HALF)
var climate: Climate
var network: RoadNetwork
var signals: Array[TrafficSignals] = []
var sidewalks: Array[Rect2] = []
var driveways: Array[Rect2] = []
var garage: Garage
var shop: PartsShop
var dealership: Dealership
var stations: Array[FuelStation] = []
var house_models: HouseModels
var standing: Array[Vector3] = []  ## things on the pavements: x, radius, z
var city := City.new()
var lights := LocalLights.new()
var hazards := RoadHazards.new()
var trodden: Array[Vector3] = []  ## worn places in the lawn: x, z, radius
var _rng := RandomNumberGenerator.new()
var _concrete: ShaderMaterial
var _ground := Surfaces.ground()
var _hedges: Array[Transform3D] = []
var _window_glow: Array[StandardMaterial3D] = []
var lamp_glow := MeshBuilder.glow(Signage.kelvin(2700.0), 0.0)
var led_glow := MeshBuilder.glow(Signage.kelvin(4000.0), 0.0)
var _night_lights: Array[Light3D] = []
var _white := MeshBuilder.material(Color(0.82, 0.82, 0.78), 0.85)
var _statics: StaticBody3D


func _ready() -> void:
	_rng.seed = 1300
	_concrete = Surfaces.street(&"concrete")
	_statics = StaticBody3D.new()
	_statics.name = "Statics"
	_statics.collision_layer = Layers.WORLD
	_statics.set_meta(&"surface", SurfaceMap.Kind.CONCRETE)
	add_child(_statics)
	climate = Climate.new()
	climate.name = "Climate"
	climate.wet_ground = _ground
	add_child(climate)
	_build_ground()
	_build_roads()
	_build_sidewalks()
	garage = Garage.new()
	garage.name = "Garage"
	garage.position = Vector3(0, 0, -22)
	add_child(garage)
	_build_proving_ground()
	_build_businesses()
	lights.name = "LocalLights"
	lights.world = self
	add_child(lights)
	city.name = "City"
	city.world = self
	city.plan()
	_build_houses()
	add_child(city)
	_build_trees()
	for area in driveways:
		surfaces.stamp_rect(area.get_center(), area.size, SurfaceMap.Kind.CONCRETE)
	for area in sidewalks:  # after the trees, so those stay where they always were
		surfaces.stamp_rect(area.get_center(), area.size, SurfaceMap.Kind.CONCRETE)
	_build_spur()
	_build_lamps()
	network = RoadNetwork.new()
	for at in StreetPlan.junctions():
		var lights := TrafficSignals.new()
		lights.position = Vector3(at.x, 0, at.y)
		for street in StreetPlan.streets:
			for side: float in [-1.0, 1.0]:
				var here := at.x if street.along_x else at.y
				if is_equal_approx(street.at, at.y if street.along_x else at.x) and street.touches(here) and street.goes(here, side):
					lights.arms.append(Vector3(side, 0, 0) if street.along_x else Vector3(0, 0, side))
		add_child(lights)
		signals.append(lights)
		network.set_signals(at, lights)
	hazards.name = "RoadHazards"
	hazards.network = network
	surfaces.relief = hazards.relief
	add_child(hazards)
	var streets := StreetFurniture.new()
	streets.name = "Streets"
	streets.world = self
	add_child(streets)
	var life := StreetLife.new()
	life.name = "StreetLife"
	life.world = self
	add_child(life)
	var greenery := Greenery.new()
	greenery.name = "Greenery"
	greenery.surfaces = surfaces
	add_child(greenery)
	Imposters.build(self)
	for thing in standing:
		trodden.append(Vector3(thing.x, thing.z, 1.6))
	GroundMask.build(surfaces, trodden)
	var meadow := Meadow.new()
	meadow.name = "Meadow"
	meadow.world = self
	add_child(meadow)
	var mirror := PlanarMirror.new()
	mirror.name = "PlanarMirror"
	mirror.world = self
	add_child(mirror)
	var probes := StreetProbes.new()
	probes.name = "StreetProbes"
	probes.climate = climate
	add_child(probes)
	var effects := Effects.new()
	effects.name = "Effects"
	add_child(effects)
	var ambience := Ambience.new()
	ambience.name = "Ambience"
	ambience.world = self
	add_child(ambience)
	climate.add_roof(Vector3(0, 1.8, -22), Vector3(12.7, 3.6, 10.7))
	climate.add_roof(Vector3(SHOP_X, 1.8, -22), Vector3(12.6, 3.6, 9.6))
	climate.add_roof(Vector3(DEALER_X, 2.2, -27), Vector3(16.8, 4.4, 9.8))
	climate.add_roof(Vector3(STATION_X, 4.45, -15), Vector3(12, 0.7, 8))
	climate.add_roof(Vector3(283, 4.45, -110), Vector3(8, 0.7, 12))
	climate.in_closed_room = func(at: Vector3) -> bool: return garage.is_inside(at) and not garage.door_open
	city.signs.build_halos()
	climate.lamps_changed.connect(_switch_lamps)
	_switch_lamps(climate.lamps_on)


static func _noisy(dark: Color, bright: Color, roughness: float, scale_factor: float) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.03
	noise.fractal_octaves = 5
	var ramp := Gradient.new()
	ramp.set_color(0, dark)
	ramp.set_color(1, bright)
	var texture := NoiseTexture2D.new()
	texture.width = 512
	texture.height = 512
	texture.seamless = true
	texture.generate_mipmaps = true
	texture.noise = noise
	texture.color_ramp = ramp
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.roughness = roughness
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * scale_factor
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


func add_solid(size: Vector3, center: Vector3, yaw := 0.0) -> void:
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	node.shape = shape
	node.position = center
	node.rotation.y = yaw
	_statics.add_child(node)


# --- Environment ------------------------------------------------------------

func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface_map", surfaces)
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1000, 4, 1000)
	node.shape = shape
	node.position.y = -2.0
	body.add_child(node)
	add_child(body)

	var grass := MeshBuilder.new()
	grass.patch(func(u: float, v: float) -> Vector3: return Vector3((u - 0.5) * 2.0 * City.SHORE, -0.02, (v - 0.5) * 2.0 * City.SHORE), 10, 10)
	PlanarMirror.lay(grass.instance(_ground, self, "Grass"))
	for side: float in [-1.0, 1.0]:
		add_solid(Vector3(2, 30, 2 * HALF), Vector3(side * (HALF - 5), 15, 0))
		add_solid(Vector3(2 * HALF, 30, 2), Vector3(0, 15, side * (HALF - 5)))


# --- Roads ------------------------------------------------------------------

func _build_roads() -> void:
	var road := MeshBuilder.new()
	var paint := MeshBuilder.new()
	var yellow := MeshBuilder.new()
	var gravel := MeshBuilder.new()
	var loop := loop_points()
	_road(road, paint, loop, 13.0, true)
	for street in StreetPlan.streets:
		_road(road, yellow, _line(street.point(street.from), street.point(street.to)), street.width, false, true)
	_road(road, paint, _line(Vector2(PAD_ROAD_X, 0), Vector2(PAD_ROAD_X, PAD.position.y)), 8.0)

	# Clean asphalt over the crossings hides overlapping lane markings
	for at in StreetPlan.junctions():
		var smaller := 9.0 if at.x == PAD_ROAD_X and at.y == 0.0 else 13.0
		_flat(road, at, Vector2(9 if at.y == CEDAR_Z and at.x == AVENUE_X else 13, 12 if at.y == CEDAR_Z else smaller), 0.012)
	for street in StreetPlan.streets:
		for end: float in [street.from, street.to]:
			if absf(end) == (LOOP.x if street.along_x else LOOP.y):
				_flat(road, street.point(end), Vector2(13, 13), 0.012)

	var trail := PackedVector2Array()
	for i in 171:
		var x := lerpf(AVENUE_X, -LOOP.x, i / 170.0)
		var ease_ends := smoothstep(0.0, 0.1, i / 170.0) * smoothstep(1.0, 0.9, i / 170.0)
		trail.append(Vector2(x, -120.0 + sin(x * 0.045) * 26.0 * ease_ends))
	_ribbon(gravel, trail, false, -3.5, 3.5, -0.006)
	_stamp(trail, 7.0, SurfaceMap.Kind.GRAVEL)
	_stamp(loop, 13.0, SurfaceMap.Kind.ASPHALT)
	for street in StreetPlan.streets:
		_stamp(_line(street.point(street.from), street.point(street.to)), street.width, SurfaceMap.Kind.ASPHALT)

	PlanarMirror.lay(road.instance(Surfaces.street(&"asphalt"), self, "Roads"))  # its colours are wheel tracks and dusty edges
	PlanarMirror.lay(paint.instance(_white, self, "RoadMarkings"))
	PlanarMirror.lay(yellow.instance(MeshBuilder.material(Color(0.78, 0.52, 0.06), 0.8), self, "YellowLines"))
	PlanarMirror.lay(gravel.instance(Surfaces.make(&"gravel"), self, "GravelTrack"))


static func loop_points() -> PackedVector2Array:
	var result := PackedVector2Array()
	var corners := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for c in 4:
		var center: Vector2 = corners[c] * (LOOP - Vector2.ONE * LOOP_RADIUS)
		for i in 25:
			result.append(center + Vector2.from_angle(c * PI * 0.5 + i / 24.0 * PI * 0.5) * LOOP_RADIUS)
	return result


static func _line(a: Vector2, b: Vector2) -> PackedVector2Array:
	return PackedVector2Array([a, b])


func _road(road: MeshBuilder, paint: MeshBuilder, points: PackedVector2Array, width: float, closed := false, street := false) -> void:
	var half := width * 0.5
	# Dusty edges, lanes polished dark by the tires, oil in the middle of each lane
	var lane := half * 0.5
	var stops := [[-half, 1.35], [-half + 0.5, 1.1], [-lane - 0.8, 0.88], [-lane, 1.0], [-lane + 0.8, 0.88], [0.0, 1.12],
			[lane - 0.8, 0.88], [lane, 1.0], [lane + 0.8, 0.88], [half - 0.5, 1.1], [half, 1.35]]
	for i in stops.size() - 1:
		_ribbon(road, points, closed, stops[i][0], stops[i + 1][0], 0.0, stops[i][1], stops[i + 1][1])
	for side: float in [-1.0, 1.0]:
		var line := 0.13 if street else half - 0.35  # double yellow line, or the edges of a highway
		_ribbon(paint, points, closed, side * line - 0.06, side * line + 0.06, 0.006)
	if not street:
		_dashes(paint, points, closed)
	_stamp(points, width, SurfaceMap.Kind.ASPHALT)


func _ribbon(builder: MeshBuilder, points: PackedVector2Array, closed: bool, from: float, to: float, y: float, shade_from := 1.0, shade_to := 1.0) -> void:
	var count := points.size()
	var last := count if closed else count - 1
	builder.patch(func(u: float, v: float) -> Vector3:
		var i := roundi(v * last)
		var p := points[i % count]
		var before := points[(i - 1 + count) % count] if closed or i > 0 else p
		var after := points[(i + 1) % count] if closed or i < count - 1 else p
		var normal := (after - before).normalized().orthogonal()
		var q := p + normal * lerpf(from, to, u)
		return Vector3(q.x, y, q.y), 1, last)
	builder.shade_pairs((last + 1) * 2, shade_from, shade_to)


func _walk(points: PackedVector2Array, closed: bool, step: float, visit: Callable) -> void:
	var carry := 0.0
	var count := points.size()
	for i in (count if closed else count - 1):
		var a := points[i]
		var b := points[(i + 1) % count]
		var length := a.distance_to(b)
		while carry < length:
			visit.call(a.lerp(b, carry / length), (b - a) / length)
			carry += step
		carry -= length


func _dashes(paint: MeshBuilder, points: PackedVector2Array, closed: bool) -> void:
	_walk(points, closed, 8.0, func(p: Vector2, direction: Vector2) -> void:
		var side := direction.orthogonal() * 0.07
		var end := p + direction * 3.0
		paint.quad(_v3(p - side), _v3(p + side), _v3(end + side), _v3(end - side)))


static func _v3(p: Vector2, y := 0.006) -> Vector3:
	return Vector3(p.x, y, p.y)


func _stamp(points: PackedVector2Array, width: float, kind: SurfaceMap.Kind) -> void:
	_walk(points, false, 2.0, func(p: Vector2, _d: Vector2) -> void: surfaces.stamp_disc(p, width * 0.5, kind))
	if points.size() > 50 and points[0].distance_to(points[-1]) > 100.0 and kind == SurfaceMap.Kind.ASPHALT:
		_walk(PackedVector2Array([points[-1], points[0]]), false, 2.0,
				func(p: Vector2, _d: Vector2) -> void: surfaces.stamp_disc(p, width * 0.5, kind))


func _flat(builder: MeshBuilder, center: Vector2, size: Vector2, y: float) -> void:
	var h := size * 0.5
	builder.quad(Vector3(center.x - h.x, y, center.y - h.y), Vector3(center.x + h.x, y, center.y - h.y),
			Vector3(center.x + h.x, y, center.y + h.y), Vector3(center.x - h.x, y, center.y + h.y))


func _build_sidewalks() -> void:
	var walk := MeshBuilder.new()
	var kerb := MeshBuilder.new()
	for street in StreetPlan.streets:
		for side: float in [-1.0, 1.0]:
			var gaps: Array[Vector2] = []
			var span := Vector2(street.from, street.to)
			for other in StreetPlan.crossing_streets(street):
				# Streets along X keep the corners
				var reach := other.width * 0.5 if street.along_x else other.curb + 1.15
				if other.at < street.from + 1.0:
					span.x += reach
				elif other.at > street.to - 1.0:
					span.y -= reach
				elif other.goes(street.at, side):
					gaps.append(Vector2(other.at - reach, other.at + reach))
			var end := LOOP.x if street.along_x else LOOP.y
			if span.x == -end:
				span.x += 12.0
			if span.y == end:
				span.y -= 12.0
			if street.at == 0.0 and street.along_x:
				if side < 0.0:
					gaps.append_array([Vector2(SHOP_X - 7, SHOP_X + 7), Vector2(DEALER_X - 20, DEALER_X + 20), Vector2(-5, 5), Vector2(STATION_X - 11, STATION_X + 11)])
				else:
					gaps.append(Vector2(PAD_ROAD_X - 8, PAD_ROAD_X + 8))
			gaps.sort()
			gaps.append(Vector2(span.y, span.y))
			var start := span.x
			for gap in gaps:
				var middle := street.at + side * street.curb
				var area := Rect2(start, middle - 1.15, gap.x - start, 2.3) if street.along_x else Rect2(middle - 1.15, start, 2.3, gap.x - start)
				_sidewalk(walk, kerb, area, not street.along_x, side)
				start = gap.y
	for area: Rect2 in City.APRONS:  # up to the houses
		var middle := area.get_center()
		walk.box(Vector3(middle.x, 0.05, middle.y), Vector3(area.size.x, 0.14, area.size.y))
		add_solid(Vector3(area.size.x, 0.14, area.size.y), Vector3(middle.x, 0.05, middle.y))
		sidewalks.append(area)
	PlanarMirror.lay(walk.instance(Surfaces.street(&"pavement", Color(0.8, 0.84, 0.88)), self, "Sidewalks"))
	PlanarMirror.lay(kerb.instance(Surfaces.street(&"concrete", Color(1.25, 1.25, 1.22)), self, "Kerbs"))


## `side` tells on which side of its road it lies; the kerb goes to the other edge.
func _sidewalk(walk: MeshBuilder, kerb: MeshBuilder, area: Rect2, along_z: bool, side: float) -> void:
	var middle := area.get_center()
	var center := Vector3(middle.x, 0.05, middle.y)
	var size := Vector3(area.size.x, 0.14, area.size.y)
	walk.box(center, size)
	add_solid(size, center)
	sidewalks.append(area)
	if along_z:
		kerb.box(center - Vector3(side * (size.x * 0.5 - 0.06), -0.004, 0), Vector3(0.14, 0.145, size.z + 0.01))
	else:
		kerb.box(center - Vector3(0, -0.004, side * (size.z * 0.5 - 0.06)), Vector3(size.x + 0.01, 0.145, 0.14))


## Height of the ground for people: sidewalks are raised.
func walk_height(at: Vector3) -> float:
	var p := Vector2(at.x, at.z)
	for area in sidewalks:
		if area.has_point(p):
			return 0.12
	return 0.01


# --- Places -----------------------------------------------------------------

func _build_proving_ground() -> void:
	var center := PAD.get_center()
	var slab := MeshBuilder.new()
	_flat(slab, center, PAD.size, 0.002)
	# Driveway and garage apron share the same concrete
	_flat(slab, Vector2(0, -10.5), Vector2(7, 13), 0.003)
	surfaces.stamp_rect(center, PAD.size, SurfaceMap.Kind.CONCRETE)
	surfaces.stamp_rect(Vector2(0, -16), Vector2(12, 24), SurfaceMap.Kind.CONCRETE)

	var ramp := ConvexPolygonShape3D.new()
	var p := PackedVector3Array([Vector3(-3, 0, 6), Vector3(3, 0, 6), Vector3(-3, 1.1, -3), Vector3(3, 1.1, -3), Vector3(-3, 0, -3), Vector3(3, 0, -3)])
	ramp.points = p
	var node := CollisionShape3D.new()
	node.shape = ramp
	node.position = Vector3(210, 0, 100)
	_statics.add_child(node)
	var o := node.position
	slab.quad(o + p[0], o + p[1], o + p[3], o + p[2])
	slab.quad(o + p[2], o + p[3], o + p[5], o + p[4])
	slab.quad(o + p[0], o + p[2], o + p[4], o + p[0])
	slab.quad(o + p[1], o + p[5], o + p[3], o + p[1])
	PlanarMirror.lay(slab.instance(_concrete, self, "ProvingGround"))
	# Concrete blocks along the far edge
	for i in 12:
		var at := Vector3(PAD.position.x + 8.0 + i * 9.4, 0, PAD.end.y - 0.8)
		Props.put(self, &"barrier", at, 0.05 * (i % 3 - 1), 1.0, 220.0)
		add_solid(Vector3(1.56, 1.0, 0.4), at + Vector3(0, 0.5, 0))
	_build_yard_fence()

	var cone_mesh := _cone_mesh()
	for i in 9:
		_cone(cone_mesh, Vector3(130, 0, 60 + i * 10))
	for i in 7:
		var angle := i * TAU / 7.0
		_cone(cone_mesh, Vector3(165 + cos(angle) * 5, 0, 115 + sin(angle) * 5))


## Wire fence behind and beside the parking places at the garage.
func _build_yard_fence() -> void:
	const HIGH := 0.8
	var panels: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	for run: Array in [[Vector3(6.6, 0, -21.6), Vector3(23.6, 0, -21.6)], [Vector3(23.6, 0, -21.6), Vector3(23.6, 0, -10.6)],
			[Vector3(-18.1, 0, -21.6), Vector3(-6.6, 0, -21.6)], [Vector3(-18.1, 0, -21.6), Vector3(-18.1, 0, -10.6)]]:
		var from: Vector3 = run[0]
		var to: Vector3 = run[1]
		var count := roundi(from.distance_to(to) / 1.95)
		var turn := Basis(Vector3.UP, 0.0 if from.z == to.z else PI * 0.5)
		for i in count:
			var width := from.distance_to(to) / count / 1.92
			panels.append(Transform3D(turn * Basis.from_scale(Vector3(width, HIGH, 1)), from.lerp(to, (i + 0.5) / count)))
		for i in count + 1:
			posts.append(Transform3D(turn * Basis.from_scale(Vector3(1, HIGH, 1)), from.lerp(to, i / float(count))))
		add_solid((to - from).abs() + Vector3(0.08, 1.9, 0.08), (from + to) * 0.5 + Vector3(0, 0.95, 0))
	Props.many(self, &"fence", panels, 110.0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # wire would cast a solid one
	Props.many(self, &"fence_post", posts, 110.0)


func _build_businesses() -> void:
	var slab := MeshBuilder.new()
	for area: Rect2 in [Rect2(STATION_X - 12, -30.5, 24, 26), Rect2(267.6, -122, 26, 24), Rect2(SHOP_X - 8, -26.5, 16, 22),
			Rect2(DEALER_X - 21, -35.5, 42, 31), Rect2(6.5, -21.5, 17, 11), Rect2(-18, -21.5, 11.5, 11)]:  # the last two: parking beside the garage
		_flat(slab, area.get_center(), area.size, 0.003)
		surfaces.stamp_rect(area.get_center(), area.size, SurfaceMap.Kind.CONCRETE)
	PlanarMirror.lay(slab.instance(_concrete, self, "Forecourts"))
	for data: Array in [["CITY FUEL", 160, Vector3(STATION_X, 0, -15), 0.0], ["HIGHWAY FUEL", 185, Vector3(283, 0, -110), PI * 0.5]]:
		var station := FuelStation.new()
		station.brand = data[0]
		station.price = data[1]
		station.position = data[2]
		station.rotation.y = data[3]
		add_child(station)
		stations.append(station)
	shop = PartsShop.new()
	shop.position = Vector3(SHOP_X, 0, -22)
	add_child(shop)
	dealership = Dealership.new()
	dealership.position = Vector3(DEALER_X, 0, -27)
	add_child(dealership)


func _cone_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.lathe(PackedVector2Array([Vector2(0.15, 0.03), Vector2(0.025, 0.55), Vector2(0, 0.55)]), Vector3.ZERO, Vector3.UP, 14)
	b.box(Vector3(0, 0.015, 0), Vector3(0.36, 0.03, 0.36))
	return b.mesh(MeshBuilder.material(Color(0.95, 0.3, 0.04), 0.6))


func _cone(cone_mesh: ArrayMesh, at: Vector3) -> void:
	var body := RigidBody3D.new()
	body.mass = 1.8
	body.collision_layer = Layers.PROPS
	body.collision_mask = Layers.SOLID | Layers.PLAYER
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0, 0.12, 0)
	body.position = at
	body.add_to_group(&"cones")
	for data: Array in [[Vector3(0.36, 0.03, 0.36), 0.015], [Vector3(0.16, 0.5, 0.16), 0.28]]:
		var node := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = data[0]
		shape.margin = 0.005
		node.shape = shape
		node.position.y = data[1]
		body.add_child(node)
	var visual := MeshInstance3D.new()
	visual.mesh = cone_mesh
	body.add_child(visual)
	add_child(body)


func _build_houses() -> void:
	var spots: Array[Vector3] = []  # x, z, facing (+1 = front towards +Z)
	for x: float in [-279.0, -256.0, -233.0, -210.0]:  # what is left of the old suburb
		spots.append(Vector3(x, CEDAR_Z + 20, -1))
		spots.append(Vector3(x, CEDAR_Z - 20, 1))
	var palette := [Color(0.72, 0.66, 0.55), Color(0.6, 0.3, 0.22), Color(0.78, 0.76, 0.72), Color(0.45, 0.53, 0.56), Color(0.68, 0.56, 0.4)]
	var walls: Array[MeshBuilder] = []
	for color: Color in palette:
		walls.append(MeshBuilder.new())
	var roof := MeshBuilder.new()
	var glass: Array[MeshBuilder] = [MeshBuilder.new(), MeshBuilder.new(), MeshBuilder.new()]
	var trim := MeshBuilder.new()
	var extras := MeshBuilder.new()
	house_models = HouseModels.new()
	var paving := MeshBuilder.new()
	for i in spots.size():
		var at := Vector3(spots[i].x + _rng.randf_range(-3, 3), 0, spots[i].y)
		if not house_models.models.is_empty():
			_model_house(paving, extras, at, spots[i].z, i)
			continue
		var size := _house(walls[i % walls.size()], roof, glass, trim, at, spots[i].z)
		_house_extras(extras, at, size, spots[i].z, i)
	if not house_models.models.is_empty():
		var pavers := house_models.material_named("Pavers")
		if pavers:
			pavers = pavers.duplicate()
			pavers.vertex_color_use_as_albedo = false
			pavers.uv1_triplanar = true
			pavers.uv1_world_triplanar = true
			pavers.uv1_scale = Vector3.ONE / 1.6
		paving.instance(pavers if pavers else _concrete, self, "HousePaving")
		extras.instance(MeshBuilder.painted(0.9), self, "HouseExtras")
		Greenery.scatter(self, Greenery.hedge_mesh(true), _hedges, Greenery.hedge_mesh(false))
		_window_glow.append_array(house_models.glow)
		return
	for i in walls.size():
		walls[i].instance(MeshBuilder.material(palette[i], 0.95), self, "HouseWalls")
	roof.instance(_noisy(Color(0.17, 0.1, 0.08), Color(0.3, 0.19, 0.15), 0.95, 0.5), self, "HouseRoofs")
	for i in glass.size():  # the first group stays dark at night
		var pane := MeshBuilder.glow(Color(1.0, 0.76, 0.42), 0.0)
		pane.albedo_color = Color(0.07, 0.09, 0.12)
		pane.roughness = 0.08
		pane.metallic = 0.6
		if i > 0:
			_window_glow.append(pane)
		glass[i].instance(pane, self, "HouseWindows")
	extras.instance(MeshBuilder.painted(0.9), self, "HouseExtras")
	trim.instance(MeshBuilder.material(Color(0.85, 0.84, 0.8), 0.8), self, "HouseTrim")


## A house from a model file with its path, driveway and hedge.
func _model_house(paving: MeshBuilder, extras: MeshBuilder, at: Vector3, facing: float, index: int) -> void:
	# The random numbers of the simple houses are still drawn, so that every tree stays in place
	var size := Vector3(_rng.randf_range(10, 13), 3.2 if _rng.randf() < 0.55 else 5.8, _rng.randf_range(8, 10))
	surfaces.stamp_rect(Vector2(at.x, at.z), Vector2(size.x + 2, size.z + 2), SurfaceMap.Kind.CONCRETE)
	var side := 1.0 if (index / 4) % 2 == 0 else -1.0
	var house := house_models.build(index, at, facing, side)
	for palm: Node in house.find_children("Palms*", "MeshInstance3D", true, false):
		palm.queue_free()  # they do not grow in New York
	add_child(house)
	var bounds := house_models.models[index % house_models.models.size()].bounds
	var road_z := (0.0 if absf(at.z) < 50.0 else CEDAR_Z) - facing * (CURB + 1.15 if absf(at.z) < 50.0 else CURB + 0.65)
	# The garage is on the right, the entrance in the middle of the model
	for strip: Vector3 in [Vector3(-0.2, 1.5, bounds.size.z * 0.5), Vector3(4.25, 3.7, bounds.size.z * 0.5 - 2.1)]:  # x, width, start
		var x := at.x + side * strip.x
		var begin := at.z + facing * strip.z
		var length := absf(begin - road_z)
		paving.box(Vector3(x, -0.004, (begin + road_z) * 0.5), Vector3(strip.y, 0.03, length))
		driveways.append(Rect2(x - strip.y * 0.5, minf(begin, road_z), strip.y, length))
	var edge := road_z + facing * -0.6
	for span: Vector2 in [Vector2(-6.4, -1.3), Vector2(0.95, 2.1)]:
		var width := span.y - span.x
		var x := at.x + side * (span.x + span.y) * 0.5
		extras.tinted(Color(0.13, 0.2, 0.07)).box(Vector3(x, 0.36, edge), Vector3(width - 0.06, 0.74, 0.42))
		var pieces := maxi(1, roundi(width / 0.5))
		for k in pieces:
			var turned := Basis(Vector3.UP, PI if (k + index) % 2 else 0.0)
			_hedges.append(Transform3D(turned.scaled_local(Vector3(width / pieces / 0.5, 1, 1)), Vector3(x + ((k + 0.5) / pieces - 0.5) * width, 0, edge)))
		add_solid(Vector3(width, 0.85, 0.5), Vector3(x, 0.42, edge))


func _house(walls: MeshBuilder, roof: MeshBuilder, panes: Array[MeshBuilder], trim: MeshBuilder, at: Vector3, facing: float) -> Vector3:
	var size := Vector3(_rng.randf_range(10, 13), 3.2 if _rng.randf() < 0.55 else 5.8, _rng.randf_range(8, 10))
	var h := size * 0.5
	walls.box(at + Vector3(0, h.y, 0), size)
	add_solid(size, at + Vector3(0, h.y, 0))
	surfaces.stamp_rect(Vector2(at.x, at.z), Vector2(size.x + 2, size.z + 2), SurfaceMap.Kind.CONCRETE)
	# Gable roof with overhang
	var e := Vector3(h.x + 0.5, 0, h.z + 0.6)
	var ridge := size.y + 2.4
	var eave := size.y - 0.15
	for s: float in [-1.0, 1.0]:
		roof.quad(at + Vector3(-e.x, eave, s * e.z), at + Vector3(e.x, eave, s * e.z), at + Vector3(e.x, ridge, 0), at + Vector3(-e.x, ridge, 0))
		walls.quad(at + Vector3(s * h.x, size.y, -h.z), at + Vector3(s * h.x, size.y, h.z), at + Vector3(s * h.x, ridge - 0.1, 0), at + Vector3(s * h.x, size.y, -h.z))
	var front := at + Vector3(0, 0, facing * h.z)
	var out := Vector3(0, 0, facing * 0.03)
	trim.box(front + Vector3(0, 1.08, 0) + out, Vector3(1.15, 2.16, 0.08))
	for floor_y: float in ([1.6] if size.y < 4.0 else [1.6, 4.4]):
		for x: float in [-0.62, 0.62]:
			var w := Vector3(x * h.x, floor_y, 0)
			trim.box(front + w + out, Vector3(1.75, 1.35, 0.08))
			var pick := posmod(int(at.x * 3.0) + int(floor_y) + int(x * 2.0), panes.size())
			for half: float in [-1.0, 1.0]:  # a bar divides the pane
				panes[pick].box(front + w + out * 1.6 + Vector3(half * 0.395, 0, 0), Vector3(0.74, 1.15, 0.06))
	trim.box(front + Vector3(0, 0.06, facing * 0.8), Vector3(2.2, 0.12, 1.6))
	return size


## Door, shutters, chimney, porch roof, path, driveway and a hedge or fence. Uses no random
## numbers of the world, so the houses keep their places.
func _house_extras(b: MeshBuilder, at: Vector3, size: Vector3, facing: float, index: int) -> void:
	var h := size * 0.5
	var front := at + Vector3(0, 0, facing * h.z)
	var out := Vector3(0, 0, facing)
	var accents := [Color(0.35, 0.1, 0.08), Color(0.1, 0.22, 0.14), Color(0.12, 0.18, 0.32), Color(0.3, 0.19, 0.1), Color(0.2, 0.22, 0.24)]
	var accent: Color = accents[(index * 7 + 3) % accents.size()]
	b.tinted(accent)
	b.box(front + Vector3(0, 1.05, 0) + out * 0.05, Vector3(0.95, 2.05, 0.06))
	b.tinted(Color(0.75, 0.65, 0.35)).box(front + Vector3(0.36, 1.02, 0) + out * 0.1, Vector3(0.05, 0.05, 0.07))
	if index % 2 == 0:
		b.tinted(accent)
		for floor_y: float in ([1.6] if size.y < 4.0 else [1.6, 4.4]):
			for x: float in [-0.62, 0.62]:
				for side: float in [-1.0, 1.0]:
					b.box(front + Vector3(x * h.x + side * 1.08, floor_y, 0) + out * 0.04, Vector3(0.38, 1.3, 0.06))
	# Porch roof on two posts
	if index % 3 != 1:
		b.tinted(Color(0.28, 0.18, 0.14)).box(front + Vector3(0, 2.62, 0) + out * 0.8, Vector3(2.5, 0.1, 1.8), Basis(Vector3.RIGHT, facing * 0.14))
		b.tinted(Color(0.8, 0.79, 0.75))
		for side: float in [-1.0, 1.0]:
			b.box(front + Vector3(side * 1.05, 1.25, 0) + out * 1.45, Vector3(0.1, 2.5, 0.1))
	b.tinted(Color(0.42, 0.2, 0.15)).box(at + Vector3(h.x * 0.55, size.y + 2.0, facing * -1.2), Vector3(0.7, 2.2, 0.7))
	b.tinted(Color(0.3, 0.3, 0.3)).box(at + Vector3(h.x * 0.55, size.y + 3.12, facing * -1.2), Vector3(0.84, 0.1, 0.84))
	# Path to the street, driveway with a side gate line, hedge or fence towards the road
	var road_z := (0.0 if absf(at.z) < 50.0 else CEDAR_Z) - facing * (CURB + 1.15 if absf(at.z) < 50.0 else CURB + 0.65)
	var length := absf(front.z - road_z)
	var middle := (front.z + road_z) * 0.5
	b.tinted(Color(0.5, 0.48, 0.44)).box(Vector3(at.x, -0.004, middle), Vector3(1.3, 0.03, length))
	b.tinted(Color(0.3, 0.3, 0.3)).box(Vector3(at.x + h.x - 0.4, -0.005, middle), Vector3(2.9, 0.03, length))
	driveways.append(Rect2(at.x - 0.65, minf(front.z, road_z), 1.3, length))
	driveways.append(Rect2(at.x + h.x - 1.85, minf(front.z, road_z), 2.9, length))
	var edge := road_z + facing * -0.6
	for span: Vector2 in [Vector2(-h.x - 0.6, -1.0), Vector2(1.0, h.x - 2.2)]:
		var width := span.y - span.x
		var x := at.x + (span.x + span.y) * 0.5
		if index % 3 == 0:
			b.tinted(Color(0.09, 0.19, 0.06)).box(Vector3(x, 0.42, edge), Vector3(width, 0.86, 0.55))
			b.tinted(Color(0.13, 0.25, 0.08)).box(Vector3(x, 0.86, edge), Vector3(width - 0.1, 0.1, 0.42))
			add_solid(Vector3(width, 0.9, 0.5), Vector3(x, 0.45, edge))
		elif index % 3 == 1:
			b.tinted(Color(0.8, 0.79, 0.74))
			for y: float in [0.35, 0.75]:
				b.box(Vector3(x, y, edge), Vector3(width, 0.08, 0.03))
			for i in int(width / 0.22):
				b.box(Vector3(at.x + span.x + 0.11 + i * 0.22, 0.5, edge + 0.03), Vector3(0.1, 0.95, 0.02))
			add_solid(Vector3(width, 0.95, 0.1), Vector3(x, 0.48, edge))


## The way to the desert tunnel (Horizons), beyond the ring road.
func _build_spur() -> void:
	var road := MeshBuilder.new()
	var paint := MeshBuilder.new()
	var line := _line(Vector2(AVENUE_X, SPUR.x), Vector2(AVENUE_X, SPUR.y))
	_road(road, paint, line, 9.0)
	_stamp(line, 9.0, SurfaceMap.Kind.ASPHALT)
	PlanarMirror.lay(road.instance(Surfaces.street(&"asphalt"), self, "DesertSpur"))
	PlanarMirror.lay(paint.instance(_white, self, "DesertSpurMarkings"))


func _build_trees() -> void:
	var places: Array[Transform3D] = []
	var shape := CylinderShape3D.new()
	shape.radius = 0.22
	shape.height = 3.0
	var tries := 0
	var skipped := 0
	while places.size() + skipped < 430 and tries < 6000:
		tries += 1
		var p := Vector2(_rng.randf_range(-425, 425), _rng.randf_range(-425, 425))
		if not surfaces.is_open_grass(p, 4):
			continue
		var grow := _rng.randf_range(0.8, 1.6)
		places.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * grow), Vector3(p.x, -0.05, p.y)))
		if absf(p.x - AVENUE_X) < 24.0 and p.y > SPUR.x - 4.0:  # the way to the tunnel stays free
			places.pop_back()
			skipped += 1
			continue
		var node := CollisionShape3D.new()
		node.shape = shape
		node.position = Vector3(p.x, 1.5, p.y)
		_statics.add_child(node)
	# The park is a small wood, open towards the houses
	var wild := RandomNumberGenerator.new()
	wild.seed = 1858
	tries = 0
	var most := places.size() + 260
	while places.size() < most and tries < 3000:
		tries += 1
		var p := Vector2(wild.randf_range(-292, 26), wild.randf_range(-206, -62))
		if not surfaces.is_open_grass(p, 3):
			continue
		places.append(Transform3D(Basis(Vector3.UP, wild.randf() * TAU).scaled(Vector3.ONE * wild.randf_range(0.9, 2.1)), Vector3(p.x, -0.05, p.y)))
		var node := CollisionShape3D.new()
		node.shape = shape
		node.position = Vector3(p.x, 1.5, p.y)
		_statics.add_child(node)
	Greenery.scatter(self, Greenery.leafy_tree(1.0), places, null, Imposters.Kind.BROADLEAF)


func _build_lamps() -> void:
	var pole := MeshBuilder.new()
	var heads := MeshBuilder.new()  # sodium vapour in the side streets, 2100 to 2700 K
	var modern := MeshBuilder.new()  # LED on Broadway, 3600 to 4300 K
	for x in range(-280, 281, 40):
		if absf(x - AVENUE_X) < 12.0 or absf(x) < 8.0:
			continue
		var side := 1.0 if (x / 40) % 2 == 0 else -1.0
		_lamp(pole, modern, Vector3(x, 0, side * 6.4), Vector3(0, 0, -side), 3950.0)
	for x in range(-270, 20, 48):
		var side := 1.0 if ((x + 270) / 48) % 2 == 0 else -1.0
		_lamp(pole, heads, Vector3(x, 0, CEDAR_Z + side * 6.0), Vector3(0, 0, -side))
	for street in StreetPlan.streets:
		if street.at == 0.0 and street.along_x or street.at == CEDAR_Z:
			continue
		var side := 1.0
		for s in range(int(street.from) + 26, int(street.to) - 10, 38):
			if StreetPlan.crossing_streets(street).any(func(other: StreetPlan.Street) -> bool: return absf(other.at - s) < 13.0):
				continue
			var foot := street.point(s, side * (street.curb + 0.75))
			_lamp(pole, heads, Vector3(foot.x, 0, foot.y), Vector3(0, 0, -side) if street.along_x else Vector3(-side, 0, 0))
			side = -side
	pole.instance_cells(MeshBuilder.material(Color(0.25, 0.27, 0.28), 0.5, 0.6), self, "StreetLamps")
	heads.instance_cells(lamp_glow, self, "LampGlass", 140.0)
	modern.instance_cells(led_glow, self, "LampGlassLed", 140.0)
	for station in stations:
		for x: float in [-3.0, 3.0]:
			var light := OmniLight3D.new()
			light.position = Vector3(x, 4.0, 0)
			light.omni_range = 10.0
			light.light_energy = 1.6
			light.light_color = Signage.kelvin(5500.0)
			station.add_child(light)
			_night_lights.append(light)


func _lamp(pole: MeshBuilder, heads: MeshBuilder, base: Vector3, over: Vector3, degrees := 2400.0) -> void:
	standing.append(Vector3(base.x, 0.3, base.z))
	pole.tube(PackedVector3Array([base, base + Vector3(0, 5.6, 0), base + Vector3(0, 6.1, 0) + over * 0.5, base + Vector3(0, 6.2, 0) + over * 1.7]), 0.06)
	var size := Vector3(0.25, 0.1, 0.25) + over.abs() * 0.45
	pole.box(base + Vector3(0, 6.18, 0) + over * 2.0, size)
	heads.box(base + Vector3(0, 6.12, 0) + over * 2.0, size - Vector3(0.05, 0.05, 0.05))
	add_solid(Vector3(0.16, 6, 0.16), base + Vector3(0, 3, 0))
	var light := SpotLight3D.new()
	light.position = base + Vector3(0, 6.0, 0) + over * 2.0
	light.rotation.x = -PI * 0.5
	light.spot_range = 20.0
	light.spot_angle = 64.0
	light.spot_attenuation = 0.8
	light.light_energy = 30.0
	light.light_color = Signage.kelvin(degrees + fposmod(base.x * 7.3 + base.z * 3.1, 7.0) * 100.0 - 300.0)  # no two are of the same age
	light.light_volumetric_fog_energy = 2.0
	city.signs.add_halo(light.position + Vector3(0, 0.08, 0), light.light_color, 2.6)
	light.distance_fade_enabled = true
	light.distance_fade_begin = 110.0
	light.distance_fade_length = 40.0
	add_child(light)
	_night_lights.append(light)


func add_night_light(light: Light3D) -> void:
	add_child(light)
	_night_lights.append(light)


func _switch_lamps(on: bool) -> void:
	lamp_glow.emission_energy_multiplier = 5.0 if on else 0.0
	led_glow.emission_energy_multiplier = 5.0 if on else 0.0
	for light in _night_lights:
		light.visible = on
	for i in _window_glow.size():
		_window_glow[i].emission_energy_multiplier = (1.5 if i % 2 == 0 else 1.0) if on else 0.0
