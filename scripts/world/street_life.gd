class_name StreetLife
extends Node3D
## What stands on the pavements of the city: trees, subway entrances, letter boxes, newspaper boxes, food
## carts, scaffolds and steam from the manholes. And in the park a pond with lamps and benches.

const VIEW := 110.0
const OFFSET := 7.35  ## from the middle of the road: beside the path that people walk on
const STEAM := [Vector2(30.5, -1.9), Vector2(-86, 2.1), Vector2(43, -52), Vector2(168, -36), Vector2(37.5, 62), Vector2(-172, 62)]
const POND := Rect2(-176, -198, 58, 30)

var world: World
var trees := 0
var subways := 0
var _rng := RandomNumberGenerator.new()
var _near := MeshBuilder.new()
var _far := MeshBuilder.new()
var _glow := MeshBuilder.new()
var _green := MeshBuilder.new()
var _green_glow := MeshBuilder.glow(Color(0.15, 0.9, 0.4), 0.0)
var _clouds: Array[StandardMaterial3D] = []
var _until := 0.0


func _ready() -> void:
	_rng.seed = 23
	for data: Array in [[Vector2(-28, 8.9), Vector2(1, 0), "14 St - Broadway"], [Vector2(56, -8.9), Vector2(1, 0), "Times Sq"], [Vector2(48.4, 70), Vector2(0, 1), "Spring St"], [Vector2(-161.6, 30), Vector2(0, 1), "8 Av"], [Vector2(161.6, -44), Vector2(0, -1), "Grand Central"], [Vector2(-262, -8.9), Vector2(-1, 0), "Riverside Pk"]]:
		_subway(data[0], data[1], data[2])
	for at: Vector2 in [Vector2(-62, 8.0), Vector2(49, -40), Vector2(120, -8.2), Vector2(31.3, 40)]:
		_food_cart(at)
	for data: Array in [[Vector2(-116, 8.7), true], [Vector2(48.7, 140), false], [Vector2(100, -66.6), true]]:
		_scaffold(data[0], data[1])
	_things_on_pavements()
	_pond()
	for part in _near.instance_cells(MeshBuilder.painted(0.55), self, "StreetThings"):
		part.visibility_range_end = 230.0
	_far.instance(WorkshopProps.painted(&"wood", 0.8), self, "Scaffolds")
	_glow.instance(world.lamp_glow, self, "Globes")
	_green.instance(_green_glow, self, "SubwayGlobes")
	for at: Vector2 in STEAM:
		_steam(Vector3(at.x, 0.05, at.y))


func _process(dt: float) -> void:
	_until -= dt
	if _until > 0.0:
		return
	_until = 0.5
	var bright := lerpf(0.95, 0.3, world.climate.darkness)
	for cloud in _clouds:
		cloud.albedo_color = Color(bright, bright, bright * 1.02, 0.2)
	_green_glow.emission_energy_multiplier = 2.2 if world.climate.lamps_on else 0.15


## Room for something on the pavement between the walking path and the houses.
func _free(at: Vector2, radius: float) -> bool:
	if not City.APRONS.any(func(area: Rect2) -> bool: return area.grow(-0.1).has_point(at)):
		return false
	if world.driveways.any(func(area: Rect2) -> bool: return area.grow(radius).has_point(at)):
		return false
	return not world.standing.any(func(other: Vector3) -> bool: return Vector2(other.x, other.z).distance_to(at) < radius + other.y)


func _take(at: Vector2, radius: float) -> void:
	world.standing.append(Vector3(at.x, radius, at.y))


func _things_on_pavements() -> void:
	var places: Array[Transform3D] = []
	for street in StreetPlan.streets:
		for side: float in [-1.0, 1.0]:
			var s := street.from + 20.0 + _rng.randf() * 6.0
			while s < street.to - 16.0:
				var at := street.point(s, side * OFFSET)
				var inward := street.point(s, 0.0) - at  # towards the road
				var yaw := atan2(inward.x, inward.y)
				var roll := _rng.randf()
				s += _rng.randf_range(7.0, 11.0)
				if not _free(at, 0.9):
					continue
				_take(at, 0.9)
				if roll < 0.62 and at.distance_to(Vector2(World.AVENUE_X, 0)) > 28.0:
					var grow := _rng.randf_range(0.72, 1.02)
					places.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(grow * 0.85, grow, grow * 0.85)), Vector3(at.x, 0.1, at.y)))
					_near.tinted(Color(0.17, 0.12, 0.08)).box(Vector3(at.x, 0.115, at.y), Vector3(1.3, 0.03, 1.3))
					_near.tinted(Color(0.05, 0.05, 0.05))
					for k in 4:
						var edge := Vector2.from_angle(k * PI / 2.0) * 0.67
						_near.box(Vector3(at.x + edge.x, 0.24, at.y + edge.y), Vector3(0.03 if k % 2 == 0 else 1.34, 0.22, 1.34 if k % 2 == 0 else 0.03))
					world.add_solid(Vector3(0.36, 3, 0.36), Vector3(at.x, 1.6, at.y))
				elif roll < 0.72 and roll > 0.31:
					_letter_box(at, yaw)
				elif roll < 0.86 and roll > 0.15:
					_newspapers(at, yaw)
				else:
					_hydrant(at, yaw)
	trees = places.size()
	Greenery.scatter(self, Greenery.leafy_tree(0.5), places, null, Imposters.Kind.STREET)


func _letter_box(at: Vector2, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var base := Vector3(at.x, 0.12, at.y)
	_near.tinted(Color(0.03, 0.09, 0.3)).box(base + Vector3(0, 0.62, 0), Vector3(0.56, 0.8, 0.52), turn)
	_near.cylinder(base + turn * Vector3(0, 1.02, 0), turn.x, 0.26, 0.55, 18)
	for x: float in [-0.22, 0.22]:
		for z: float in [-0.2, 0.2]:
			_near.box(base + turn * Vector3(x, 0.12, z), Vector3(0.06, 0.26, 0.06), turn)
	_near.tinted(Color(0.8, 0.8, 0.8)).box(base + turn * Vector3(0, 1.0, 0.262), Vector3(0.34, 0.05, 0.02), turn)
	_near.tinted(Color(0.75, 0.75, 0.78)).box(base + turn * Vector3(0, 0.62, 0.262), Vector3(0.3, 0.2, 0.01), turn)
	world.add_solid(Vector3(0.6, 1.3, 0.6), base + Vector3(0, 0.65, 0), yaw)


func _newspapers(at: Vector2, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var colors := [Color(0.55, 0.04, 0.03), Color(0.75, 0.55, 0.04), Color(0.04, 0.2, 0.45), Color(0.05, 0.3, 0.12), Color(0.75, 0.75, 0.72)]
	for i in 3:
		var base := Vector3(at.x, 0.12, at.y) + turn * Vector3((i - 1) * 0.5, 0, 0)
		_near.tinted(colors[_rng.randi() % colors.size()]).box(base + Vector3(0, 0.75, 0), Vector3(0.44, 0.62, 0.4), turn)
		_near.box(base + Vector3(0, 0.24, 0), Vector3(0.12, 0.46, 0.12), turn)
		_near.box(base + Vector3(0, 0.02, 0), Vector3(0.4, 0.04, 0.36), turn)
		_near.tinted(Color(0.6, 0.62, 0.62)).box(base + turn * Vector3(0, 0.8, 0.202), Vector3(0.32, 0.34, 0.01), turn)
	world.add_solid(Vector3(1.5, 1.1, 0.44), Vector3(at.x, 0.65, at.y), yaw)


func _hydrant(at: Vector2, yaw: float) -> void:
	Props.put(self, &"hydrant", Vector3(at.x, 0.12, at.y), yaw, 1.0, 70.0)
	world.add_solid(Vector3(0.26, 0.75, 0.26), Vector3(at.x, 0.5, at.y))


## Stairs down to the subway. They can be looked at only.
func _subway(at: Vector2, along: Vector2, title: String) -> void:
	subways += 1
	var turn := Basis(Vector3.UP, atan2(-along.x, -along.y))  # -Z goes down the stairs
	var base := Vector3(at.x, 0.12, at.y)
	var put := func(p: Vector3) -> Vector3: return base + turn * p
	const LONG := 4.4
	const WIDE := 1.7
	for i in 11:
		var shade := lerpf(0.4, 0.008, pow(i / 10.0, 0.6))
		_near.tinted(Color(shade, shade, shade * 0.97)).box(put.call(Vector3(0, 0.004, LONG * 0.5 - (i + 0.5) * LONG / 11.0)), Vector3(WIDE, 0.008, LONG / 11.0 - (0.03 if i < 7 else 0.0)), turn)
	_near.tinted(Color(0.015, 0.1, 0.06))
	for x: float in [-WIDE * 0.5, WIDE * 0.5]:
		for y: float in [0.25, 1.1]:
			_near.box(put.call(Vector3(x, y, 0)), Vector3(0.06, 0.07, LONG), turn)
		for i in 20:
			_near.box(put.call(Vector3(x, 0.55, (i / 19.0 - 0.5) * LONG)), Vector3(0.03, 1.1, 0.03), turn)
		var post: Vector3 = put.call(Vector3(x, 0, LONG * 0.5))
		_near.cylinder(post + Vector3(0, 1.2, 0), Vector3.UP, 0.06, 2.4, 12)
		var globe := PackedVector2Array()
		for k in 9:
			globe.append(Vector2(sin(k / 8.0 * PI) * 0.21, -cos(k / 8.0 * PI) * 0.21))
		_green.lathe(globe, post + Vector3(0, 2.6, 0), Vector3.UP, 16)
	for y: float in [0.25, 1.1]:
		_near.box(put.call(Vector3(0, y, -LONG * 0.5)), Vector3(WIDE, 0.07, 0.06), turn)
	for i in 8:
		_near.box(put.call(Vector3((i / 7.0 - 0.5) * WIDE, 0.55, -LONG * 0.5)), Vector3(0.03, 1.1, 0.03), turn)
	_near.tinted(Color(0.02, 0.02, 0.022)).box(put.call(Vector3(0, 2.15, LONG * 0.5)), Vector3(WIDE, 0.42, 0.06), turn)
	for back: float in [0.0, PI]:
		var facing := turn * Basis(Vector3.UP, back)
		_label("SUBWAY  %s" % title, base + turn * Vector3(0, 2.15, LONG * 0.5) + facing.z * 0.04, facing, minf(0.2, WIDE * 1.5 / (title.length() + 8.0)), Color.WHITE)
	world.add_solid(Vector3(WIDE + 0.1, 1.2, LONG), base + Vector3(0, 0.6, 0), turn.get_euler().y)
	for step: float in [-2.0, 0.0, 2.0]:
		_take(at + along * step, 1.6)


func _food_cart(at: Vector2) -> void:
	if not _free(at, 1.0):
		return
	_take(at, 1.9)
	var along_x := absf(at.y) < 10.0 or absf(at.y + 75.0) < 10.0
	var turn := Basis(Vector3.UP, 0.0 if along_x else PI * 0.5)
	var base := Vector3(at.x, 0.12, at.y)
	_near.tinted(Color(0.62, 0.64, 0.66)).box(base + Vector3(0, 0.85, 0), Vector3(1.9, 0.85, 0.95), turn)
	_near.box(base + Vector3(0, 1.3, 0), Vector3(2.1, 0.05, 1.05), turn)
	_near.tinted(Color(0.65, 0.08, 0.04)).box(base + Vector3(0, 1.12, 0), Vector3(1.94, 0.2, 0.99), turn)
	_near.tinted(Color(0.03, 0.03, 0.03))
	for x: float in [-0.6, 0.6]:
		_near.cylinder(base + turn * Vector3(x, 0.25, 0), turn.z, 0.25, 1.0, 16)
	_near.tinted(Color(0.7, 0.7, 0.7)).cylinder(base + Vector3(0, 1.9, 0), Vector3.UP, 0.025, 1.3, 8)
	for k in 8:
		var one := Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * 1.25
		var two := Vector3(cos((k + 1) * TAU / 8.0), 0, sin((k + 1) * TAU / 8.0)) * 1.25
		var rim := base + Vector3(0, 2.2, 0)
		var tip := base + Vector3(0, 2.65, 0)
		_near.tinted(Color(0.7, 0.06, 0.03) if k % 2 == 0 else Color(0.85, 0.62, 0.08)).quad(rim + one, rim + two, tip, tip)
	for back: float in [0.0, PI]:
		var facing := turn * Basis(Vector3.UP, back)
		_label("HOT DOGS", base + Vector3(0, 0.75, 0) + facing.z * 0.49, facing, 0.24, Color(0.75, 0.05, 0.03))
	world.add_solid(Vector3(2.0, 1.4, 1.0), base + Vector3(0, 0.7, 0), turn.get_euler().y)


## Roof over the pavement in front of a house that is being repaired.
func _scaffold(at: Vector2, along_x: bool) -> void:
	var turn := Basis(Vector3.UP, 0.0 if along_x else PI * 0.5)
	var base := Vector3(at.x, 0.12, at.y)
	const LONG := 15.0
	_far.tinted(Color(0.03, 0.16, 0.1)).box(base + Vector3(0, 3.15, 0), Vector3(LONG, 0.14, 3.3), turn)
	for z: float in [-1.6, 1.6]:
		_far.box(base + turn * Vector3(0, 3.65, z), Vector3(LONG, 0.95, 0.06), turn)
	_near.tinted(Color(0.42, 0.43, 0.44))
	for i in 6:
		for z: float in [-1.5, 1.5]:
			var foot := base + turn * Vector3((i / 5.0 - 0.5) * (LONG - 0.4), 0, z)
			_near.cylinder(foot + Vector3(0, 1.55, 0), Vector3.UP, 0.045, 3.1, 8)
			world.add_solid(Vector3(0.12, 3.0, 0.12), foot + Vector3(0, 1.5, 0))
			if i < 5:
				_near.tube(PackedVector3Array([foot + Vector3(0, 2.3, 0), foot + turn * Vector3((LONG - 0.4) / 5.0, 3.0, 0)]), 0.025, 6)
	for i in 8:
		_take(at + (Vector2(i * 2.0 - 7.0, 0) if along_x else Vector2(0, i * 2.0 - 7.0)), 1.4)


func _label(text: String, at: Vector3, facing: Basis, height: float, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.pixel_size = height / 38.0
	label.modulate = color
	label.outline_size = 0
	label.transform = Transform3D(facing, at)
	label.visibility_range_end = 60.0
	add_child(label)


func _steam(at: Vector3) -> void:
	_near.tinted(Color(0.09, 0.09, 0.1)).cylinder(at + Vector3(0, -0.04, 0), Vector3.UP, 0.36, 0.02, 20)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.set_interpolation_mode(Gradient.GRADIENT_INTERPOLATE_CUBIC)
	var soft := GradientTexture2D.new()
	soft.gradient = fade
	soft.width = 64
	soft.height = 64
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var cloud := StandardMaterial3D.new()
	cloud.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	cloud.vertex_color_use_as_albedo = true
	cloud.albedo_texture = soft
	cloud.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	cloud.distance_fade_min_distance = 0.8
	cloud.distance_fade_max_distance = 3.5
	_clouds.append(cloud)
	var puff := QuadMesh.new()
	puff.material = cloud
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.2
	process.direction = Vector3(0.18, 1, 0.1)
	process.spread = 9.0
	process.initial_velocity_min = 0.6
	process.initial_velocity_max = 1.2
	process.gravity = Vector3(0.12, 0.05, 0.05)
	process.angle_max = 360.0
	process.scale_min = 0.8
	process.scale_max = 1.3
	var growth := Curve.new()
	growth.max_value = 3.0
	growth.add_point(Vector2(0, 0.45))
	growth.add_point(Vector2(1, 2.6))
	var sizes := CurveTexture.new()
	sizes.curve = growth
	process.scale_curve = sizes
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.0))
	ramp.add_point(0.15, Color(1, 1, 1, 1.0))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var colors := GradientTexture1D.new()
	colors.gradient = ramp
	process.color_ramp = colors
	var steam := GPUParticles3D.new()
	steam.name = "Steam"
	steam.amount = 16
	steam.lifetime = 3.6
	steam.process_material = process
	steam.draw_pass_1 = puff
	steam.position = at
	steam.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(7, 8, 7))
	steam.visibility_range_end = 90.0
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(steam)


# --- The park ---------------------------------------------------------------

func _pond() -> void:
	const SIDES := 28
	var middle := POND.get_center()
	var edge := func(k: int, more: float) -> Vector3:
		var angle := k * TAU / SIDES
		var wobble := 1.0 + 0.09 * sin(angle * 3.0 + 1.0) + 0.05 * sin(angle * 5.0)
		var p := Vector2(cos(angle), sin(angle)) * (POND.size * 0.5 * wobble + Vector2.ONE * more)
		return Vector3(middle.x + p.x, 0, middle.y + p.y)
	var water := MeshBuilder.new()
	var stones := MeshBuilder.new()
	for k in SIDES:
		var one: Vector3 = edge.call(k, 0.0) + Vector3(0, 0.03, 0)
		var two: Vector3 = edge.call(k + 1, 0.0) + Vector3(0, 0.03, 0)
		var centre := Vector3(middle.x, 0.03, middle.y)
		water.quad(one, two, centre, centre)
		var a: Vector3 = edge.call(k, 0.3)
		var b: Vector3 = edge.call(k + 1, 0.3)
		var way := b - a
		var yaw := atan2(-way.z, way.x)
		stones.tinted(Color(0.42, 0.4, 0.37) * _rng.randf_range(0.8, 1.15)).rounded((a + b) * 0.5 + Vector3(0, 0.14, 0), Vector3(way.length() + 0.12, 0.62, 0.7), 0.16, Basis(Vector3.UP, yaw + _rng.randf_range(-0.05, 0.05)), 2)
		world.add_solid(Vector3(way.length(), 0.9, 0.6), (a + b) * 0.5 + Vector3(0, 0.2, 0), yaw)
	var still: ShaderMaterial = world.city.water_material.duplicate()
	still.set_shader_parameter(&"mirrors", 1.0)
	PlanarMirror.lay(water.instance(still, self, "Pond")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stones.instance(WorkshopProps.painted(&"concrete", 0.95), self, "PondStones")
	for k in 6:
		var at: Vector3 = edge.call(k * 5, 2.6)
		var centre := Vector3(middle.x, 0, middle.y)
		var facing := (centre - at).normalized()
		Props.put(self, &"bench", at, atan2(facing.x, facing.z), 0.88, 90.0)
		world.trodden.append(Vector3(at.x + facing.x * 0.7, at.z + facing.z * 0.7, 2.6))
		world.add_solid(Vector3(1.7, 0.9, 0.5), at + Vector3(0, 0.45, 0), atan2(facing.x, facing.z))
		_park_lamp(at + facing.cross(Vector3.UP) * 1.6)
	for x: float in [-250.0, -215.0, -180.0, -145.0, -110.0, -75.0, -40.0, -5.0]:
		_park_lamp(Vector3(x, 0, -44.0))


## Old-fashioned lamp with a globe. LocalLights gives it real light when somebody is near.
func _park_lamp(at: Vector3) -> void:
	world.lights.add_lantern(at + Vector3(0, 3.1, 0))
	world.city.signs.add_halo(at + Vector3(0, 3.22, 0), LocalLights.LANTERN, 2.0)
	world.trodden.append(Vector3(at.x, at.z, 1.8))
	_near.tinted(Color(0.02, 0.05, 0.04)).cylinder(at + Vector3(0, 1.5, 0), Vector3.UP, 0.05, 3.0, 10)
	_near.cylinder(at + Vector3(0, 0.2, 0), Vector3.UP, 0.13, 0.4, 12)
	var globe := PackedVector2Array()
	for k in 9:
		globe.append(Vector2(sin(k / 8.0 * PI) * 0.2, -cos(k / 8.0 * PI) * 0.26))
	_glow.lathe(globe, at + Vector3(0, 3.22, 0), Vector3.UP, 14)
	world.add_solid(Vector3(0.14, 3.2, 0.14), at + Vector3(0, 1.6, 0))
