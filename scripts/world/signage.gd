class_name Signage
extends Node3D
## Signs of the city: advertising screens, boards and letters on the roofs, names of shops, paintings on brick, neon,
## and the glow around lamps. Every kind is one MultiMesh, so hundreds of them cost six draws. What they show comes from
## Ads, where they may hang from SignPlaces. Screens light the street in
## the colours that they show: one wide lamp in front of each, without shadows, fading out with the distance. Real area
## lights (AreaLight3D) were tried: three of them took 2.5 ms of the graphics card, 24 took 5 ms, these lamps 0.4 ms.

enum Kind { LED, LCD, VINYL }

const GASES: Array[Color] = [Color(1.0, 0.06, 0.55), Color(0.04, 0.75, 1.0), Color(1.0, 0.14, 0.05), Color(0.04, 0.75, 1.0), Color(1.0, 0.06, 0.55), Color(0.5, 0.15, 1.0), Color(0.1, 1.0, 0.45)]
const SWITCH := 11.0  ## the same in screen.gdshader
const ROOF_BOARDS := 14
const LAMP_POWER := 4.0

static var _letter: ShaderMaterial
static var _print: FontVariation

var climate: Climate
var screens: Array[Transform3D] = []  ## scale = width, height
var formats: Array[Ads.Format] = []  ## of the screens
var customs: Array[Color] = []  ## of the screens: chance, kind + 4 * format, first advertisement, brightness
var letters: Array[Transform3D] = []
var murals: Array[Transform3D] = []
var roof_spots: Array[AABB] = []  ## taken by trusses
var neons: Array[Transform3D] = []
var lights: Array[OmniLight3D] = []  ## one for each screen
var halos: Array[Transform3D] = []
var _neon_looks: Array[Array] = []
var _halo_colors: Array[Color] = []
var _letter_looks: Array[Color] = []
var _letter_paints: Array[Color] = []
var _mural_looks: Array[Color] = []
var _mural_paints: Array[Color] = []
var _names: Texture2D = load(Ads.NAMES_SHEET)
var _rng := RandomNumberGenerator.new()
var _screen := ShaderMaterial.new()
var _neon := ShaderMaterial.new()
var _halo := ShaderMaterial.new()
var _mural := ShaderMaterial.new()
var _frames := CityMesh.new()
var _boards := 0
var _clock := 0.0
var _glows: Array[Color] = []


func _init() -> void:
	_rng.seed = 42


static func _letter_material() -> ShaderMaterial:
	if _letter == null:
		_letter = ShaderMaterial.new()
		_letter.shader = load("res://assets/shaders/letters.gdshader")
		_letter.set_shader_parameter(&"names", load(Ads.NAMES_SHEET))
		_letter.set_shader_parameter(&"cells", Vector2(2, ceili(Ads.NAMES.size() * 0.5)))
	return _letter


## One name for a house that is not part of the city, as a node of its own that looks along +z.
static func name_in_metal(text: String, tall: float, room: float, paint: Color, depth := 0.09, light := 1) -> MultiMeshInstance3D:
	var number := Ads.NAMES.find(text)
	var ink: Vector2 = load(Ads.NAMES_SHEET).get_meta(&"sizes")[number]
	var metre := minf(tall / ink.y, room / ink.x)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _letter_material()
	var one := MultiMesh.new()
	one.transform_format = MultiMesh.TRANSFORM_3D
	one.use_custom_data = true
	one.use_colors = true
	one.mesh = quad
	one.instance_count = 1
	one.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(minf(ink.x + 60.0, Ads.NAME_CELL.x) * metre, Ads.NAME_CELL.y * metre, 1.0)), Vector3(0, 0, depth)))
	one.set_instance_custom_data(0, Color(number, depth, light, 0))
	one.set_instance_color(0, paint.srgb_to_linear())
	var node := MultiMeshInstance3D.new()
	node.multimesh = one
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## For small print on boards and plates: narrow and bold as on street signs, sharp in every size.
static func print_font() -> Font:
	if _print == null:
		var own: FontFile = ThemeDB.fallback_font.duplicate()
		own.multichannel_signed_distance_field = true
		own.msdf_pixel_range = 14
		own.msdf_size = 64
		_print = FontVariation.new()
		_print.base_font = own
		_print.variation_embolden = 0.55
		_print.variation_transform = Transform2D(Vector2(0.84, 0), Vector2(0, 1), Vector2.ZERO)
	return _print


## Colour of a glowing body of this temperature, as the sun and lamps are sold by it.
static func kelvin(degrees: float) -> Color:
	var t := degrees / 100.0
	var red := 1.0 if t <= 66.0 else clampf(1.2929 * pow(t - 60.0, -0.1332), 0.0, 1.0)
	var green := clampf(0.39008 * log(t) - 0.63184, 0.0, 1.0) if t <= 66.0 else clampf(1.1299 * pow(t - 60.0, -0.0755), 0.0, 1.0)
	var blue := 1.0 if t >= 66.0 else (0.0 if t <= 19.0 else clampf(0.54321 * log(t - 10.0) - 1.19625, 0.0, 1.0))
	return Color(red, green, blue)


## `at` is the middle of the picture, `out` where it looks. The largest advertisement that fits into `space` is taken, in
## one of the shapes that posters really have. `gap` is the distance to the wall behind it, 0 when there is none.
func add_screen(at: Vector3, out: Vector2, space: Vector2, kind: Kind, gap := 0.0, ad := -1) -> Vector2:
	var format := Ads.Format.TALL
	for other: Ads.Format in [Ads.Format.WIDE, Ads.Format.BANNER]:
		if Ads.fit(other, space).x * Ads.fit(other, space).y > Ads.fit(format, space).x * Ads.fit(format, space).y:
			format = other
	var size := Ads.fit(format, space)
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	screens.append(Transform3D(turn * Basis.from_scale(Vector3(size.x, size.y, 1.0)), at))
	formats.append(format)
	var many := Ads.pages(format).y
	customs.append(Color(_rng.randf(), kind + 4 * format, (ad if ad >= 0 else _rng.randi()) % many, _rng.randf_range(0.6, 1.15)))
	_mount(at, turn, size, kind, gap)
	return size


## Box behind the picture, a border around it, brackets to the wall, and lamps on goosenecks above print.
func _mount(at: Vector3, turn: Basis, size: Vector2, kind: Kind, gap: float) -> void:
	var dark := Color(0.09, 0.09, 0.1) if kind != Kind.VINYL else Color(0.2, 0.21, 0.2)
	var steel := Color(0.13, 0.13, 0.14)
	var to := func(x: float, y: float, z: float) -> Vector3: return at + turn * Vector3(x, y, z)
	_frames.trim = CityMesh.Trim.SHEET
	_frames.box(to.call(0, 0, -0.16), Vector3(size.x + 0.1, size.y + 0.1, 0.24), dark, turn)
	_frames.trim = CityMesh.Trim.STEEL
	for side: float in [-1.0, 1.0]:
		_frames.box(to.call(side * (size.x * 0.5 + 0.09), 0, -0.08), Vector3(0.18, size.y + 0.36, 0.36), dark, turn)
		_frames.box(to.call(0, side * (size.y * 0.5 + 0.09), -0.08), Vector3(size.x + 0.36, 0.18, 0.36), dark, turn)
	if gap > 0.3:
		var count := maxi(2, roundi(size.x / 2.6))
		for i in count:
			var x := ((i + 0.5) / count - 0.5) * size.x
			for y: float in [-size.y * 0.5 + 0.3, 0.0, size.y * 0.5 - 0.3]:
				_frames.bar(to.call(x, y, -0.26), to.call(x, y, -gap), 0.12, steel)
				_frames.bar(to.call(x, y - 0.1, -0.26), to.call(x, y - 0.5, -gap), 0.07, steel)
				_frames.box(to.call(x, y - 0.2, -gap + 0.02), Vector3(0.24, 0.8, 0.04), steel, turn)
	if kind != Kind.VINYL:
		return
	var lamps := maxi(2, roundi(size.x / 2.2))  # the same in screen.gdshader
	for i in lamps:
		var x := ((i + 0.5) / lamps - 0.5) * size.x
		var y := size.y * 0.5 + 0.16
		var last: Vector3 = to.call(x, y, -0.1)
		for joint: Vector2 in [Vector2(-0.1, 0.4), Vector2(0.06, 0.62), Vector2(0.34, 0.72), Vector2(0.7, 0.66), Vector2(0.88, 0.5)]:  # forwards, up
			var next: Vector3 = to.call(x, y + joint.y, joint.x)
			_frames.bar(last, next, 0.045, steel)
			last = next
		_frames.turned([Vector2(0.24, -0.16), Vector2(0.2, -0.06), Vector2(0.07, 0.06), Vector2(0.0, 0.08)] as Array[Vector2], last, 10, Color(0.1, 0.16, 0.13))
		add_halo(last - Vector3(0, 0.16, 0), kelvin(3000.0) * 0.8, 0.5)


## Printed board on a steel truss at the front of a roof, or a name in large letters, if there is still one to give
## away and nothing on the roof is in its way.
func add_roof_board(at: Vector2, out: Vector2, width: float, height: float, places: SignPlaces) -> void:
	if _boards >= ROOF_BOARDS or _rng.randf() > 0.45:
		return
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	var right := Vector2(out.y, -out.x)
	var named := _boards % 5 == 2 and width > 10.0
	var space := Vector2(minf(width - 1.2, 11.0), 1.9 if named else (2.9 if _boards % 2 == 1 and width > 9.5 else 5.0))
	const BEFORE := 0.7  # of the board, and what stands behind it
	const BEHIND := 2.2
	const LIFT := 2.4
	for shrink: float in [1.0, 0.85, 0.7]:
		var room := space * Vector2(shrink, shrink if not named else 1.0)
		for aside: float in [0.0, -0.5, 0.5]:
			var middle := at - out * 1.4 + right * aside * (width - 1.0 - room.x)
			var one := middle + right * room.x * 0.5 + out * BEFORE
			var two := middle - right * room.x * 0.5 - out * BEHIND
			var low := one.min(two)
			var ground := (one - two).abs()
			var taken := AABB(Vector3(low.x, height + 0.85, low.y), Vector3(ground.x, room.y + LIFT, ground.y))
			if not places.is_free(taken):
				continue
			var size := Vector2(room.x, room.y)
			var spot := Vector3(middle.x, 0, middle.y)
			if named:
				var word := Ads.ROOF_NAMES[(_boards / 5) % Ads.ROOF_NAMES.size()]
				size = _letters(word, spot + Vector3.UP * (height + LIFT + 0.9), out, 1.5, room.x, Color(0.95, 0.88, 0.7), 0.24, 1)
				size.y = 1.7
				spot.y = height + LIFT + 0.9
			else:
				size = Ads.fit(Ads.Format.BANNER if room.x / room.y > 2.9 else Ads.Format.WIDE, room)
				spot.y = height + LIFT + size.y * 0.5
				add_screen(spot, out, size, Kind.VINYL)
			_truss(spot, turn, size, height, not named)
			_boards += 1
			roof_spots.append(taken)
			return


## Posts with crossed braces behind a board, legs behind them, and planks for the painter.
func _truss(at: Vector3, turn: Basis, size: Vector2, roof: float, planks: bool) -> void:
	var steel := Color(0.16, 0.15, 0.15)
	_frames.trim = CityMesh.Trim.STEEL
	var to := func(x: float, y: float, z: float) -> Vector3: return Vector3(at.x, y, at.z) + turn * Vector3(x, 0, z)
	var bays := maxi(2, roundi(size.x / 2.2))
	var low := at.y - size.y * 0.5
	var top := at.y + size.y * 0.5
	for i in bays + 1:
		var x := (i / float(bays) - 0.5) * (size.x - 0.3)
		_frames.bar(to.call(x, roof, -0.4), to.call(x, top, -0.4), 0.14, steel)
		_frames.bar(to.call(x, roof, -2.1), to.call(x, lerpf(low, top, 0.7), -0.45), 0.1, steel)
		_frames.bar(to.call(x, roof + 0.12, -2.1), to.call(x, roof + 0.12, -0.4), 0.08, steel)
		_frames.box(to.call(x, roof + 0.03, -0.4), Vector3(0.36, 0.06, 0.36), steel, turn)
		if i < bays:
			var next := ((i + 1) / float(bays) - 0.5) * (size.x - 0.3)
			_frames.bar(to.call(x, roof + 0.1, -0.4), to.call(next, low - 0.05, -0.4), 0.06, steel)
			_frames.bar(to.call(next, roof + 0.1, -0.4), to.call(x, low - 0.05, -0.4), 0.06, steel)
			_frames.bar(to.call(x, low, -0.46), to.call(next, top, -0.46), 0.05, steel)
	for y: float in [low - 0.05, lerpf(low, top, 0.5), top]:
		_frames.bar(to.call(-size.x * 0.5, y, -0.36), to.call(size.x * 0.5, y, -0.36), 0.09, steel)
	if planks:
		_frames.trim = CityMesh.Trim.BOARDS
		_frames.box(to.call(0, low - 0.32, 0.3), Vector3(size.x, 0.05, 0.6), Color(0.3, 0.26, 0.2), turn)


## A name in letters of sheet metal. `at` is the middle of the board behind them, `tall` the height of the letters,
## `room` how wide the name may be. Returns the size of what is printed.
func add_letters(text: String, at: Vector3, out: Vector2, tall: float, room: float, paint: Color, depth := 0.07, light := 0) -> Vector2:
	return _letters(Ads.NAMES.find(text), at, out, tall, room, paint, depth, light)


func _letters(number: int, at: Vector3, out: Vector2, tall: float, room: float, paint: Color, depth: float, light: int) -> Vector2:
	assert(number >= 0, "Bake this name first: tests/bake/bake.gd")
	var ink: Vector2 = _names.get_meta(&"sizes")[number]
	var metre := minf(tall / ink.y, room / ink.x)
	var cell := Vector2(minf(ink.x + 60.0, Ads.NAME_CELL.x), Ads.NAME_CELL.y) * metre
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	letters.append(Transform3D(turn * Basis.from_scale(Vector3(cell.x, cell.y, 1.0)), at + turn.z * (depth + 0.004)))
	_letter_looks.append(Color(number, depth, light, _rng.randf()))
	_letter_paints.append(paint.srgb_to_linear())
	return ink * metre


## Advertisement painted on the bare bricks of this wall.
func add_mural(side: SignPlaces.Facade, area: Rect2, page: int) -> void:
	var turn := Basis(Vector3.UP, atan2(side.out.x, side.out.y))
	murals.append(Transform3D(turn * Basis.from_scale(Vector3(area.size.x, area.size.y, 1.0)), side.at(area.get_center(), 0.02)))
	# The same bricks as below it: CityMesh.wall counts windows from the left and floors from above
	var scale := Vector2(maxf(1.0, roundf(side.width / City.BAY)) / side.width, side.floors / (side.high - side.low))
	var first := Vector2(area.position.x, side.high - area.end.y) * scale
	_mural_looks.append(Color(fposmod(first.x, 1.0), fposmod(first.y - side.floors, 1.0), scale.x, scale.y))
	_mural_paints.append(Color(side.color, page))


## Sign that stands out from the wall, with the same word on both sides. Returns the colour of its light;
## transparent when there is no neon for this word.
func add_neon(text: String, wall: Vector2, out: Vector2, height: float) -> Color:
	var word := Ads.NEON.find(text)
	if word < 0 or _rng.randf() < 0.25:
		return Color.TRANSPARENT
	var gas := GASES[_rng.randi() % GASES.size()]
	var middle := Vector3(wall.x + out.x * 1.2, height, wall.y + out.y * 1.2)
	var side := Vector2(out.y, -out.x)
	_frames.trim = CityMesh.Trim.STEEL
	var turn := Basis(Vector3.UP, atan2(side.x, side.y))
	_frames.box(middle, Vector3(1.9, 0.95, 0.1), Color(0.05, 0.05, 0.06), turn)
	_frames.bar(Vector3(wall.x, height + 0.55, wall.y), middle + Vector3(0, 0.55, 0), 0.05, Color(0.1, 0.1, 0.1))
	var look := [gas, Color(_rng.randf(), word, 1.0 if _rng.randf() < 0.2 else 0.0, 0)]
	for face: float in [-1.0, 1.0]:
		var there := Basis(Vector3.UP, atan2(side.x * face, side.y * face))
		neons.append(Transform3D(there * Basis.from_scale(Vector3(1.9, 0.95, 1)), middle + there.z * 0.08))
		_neon_looks.append(look)
	return gas


func add_halo(at: Vector3, color: Color, radius: float) -> void:
	halos.append(Transform3D(Basis.from_scale(Vector3.ONE * radius), at))
	_halo_colors.append(color.srgb_to_linear())


## Draws the glow around all lamps, once the last of them stands.
func build_halos() -> void:
	var glows := _many("Halos", _halo, halos, [], _halo_colors)
	glows.custom_aabb = AABB(Vector3(-300, 0, -300), Vector3(600, 40, 600))


## Draws the signs that were added.
func build() -> void:
	_screen.shader = load("res://assets/shaders/screen.gdshader")
	_neon.shader = load("res://assets/shaders/neon.gdshader")
	_halo.shader = load("res://assets/shaders/halo.gdshader")
	_mural.shader = load("res://assets/shaders/mural.gdshader")
	_neon.set_shader_parameter(&"words", load(Ads.NEON_SHEET))
	var pages := Ads.layers()
	for material: ShaderMaterial in [_screen, _mural]:
		material.set_shader_parameter(&"art", load(Ads.ART))
		material.set_shader_parameter(&"ink", load(Ads.INK))
		material.set_shader_parameter(&"noise", Surfaces.noise())
		for key: Array in [[&"head", &"ink"], [&"fine", &"fine"], [&"box", &"box"]]:
			material.set_shader_parameter(key[0], PackedColorArray(pages.map(func(page: Array) -> Color: return page[0][key[1]])))
		material.set_shader_parameter(&"on_box", PackedColorArray(pages.map(func(page: Array) -> Color: return Ads.on_box(page[0]))))
	_screen.set_shader_parameter(&"pages", range(5).map(func(format: int) -> Vector2i: return Ads.pages(format)))
	for name: StringName in [&"walls", &"relief"]:
		_mural.set_shader_parameter(name, CityMesh.wall_material().get_shader_parameter(name))
	_glows.resize(pages.size())
	for i in pages.size():
		_glows[i] = Ads.glow(i)
	var frames := _frames.instance(CityMesh.trim_material(), self, "SignFrames")
	frames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_many("Screens", _screen, screens, customs)
	_many("Letters", _letter_material(), letters, _letter_looks, _letter_paints)
	_many("Murals", _mural, murals, _mural_looks, _mural_paints)
	_many("Neon", _neon, neons, _neon_looks.map(func(look: Array) -> Color: return look[1]), _neon_looks.map(func(look: Array) -> Color: return (look[0] as Color).srgb_to_linear()))
	for i in screens.size():
		var size := maxf(screens[i].basis.x.length(), screens[i].basis.y.length())
		var lamp := OmniLight3D.new()
		lamp.omni_range = 10.0 + size * 0.8
		lamp.omni_attenuation = 1.1
		lamp.position = screens[i].origin + screens[i].basis.z * (2.0 + size * 0.25) - Vector3(0, screens[i].basis.y.length() * 0.25, 0)
		lamp.light_specular = 0.35
		lamp.light_volumetric_fog_energy = 1.5
		lamp.light_bake_mode = Light3D.BAKE_DISABLED
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 70.0
		lamp.distance_fade_length = 30.0
		lamp.visible = false
		add_child(lamp)
		lights.append(lamp)


func _many(title: String, material: Material, places: Array[Transform3D], looks: Array, colors: Array = []) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.material = material
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = not looks.is_empty()
	many.use_colors = not colors.is_empty()
	many.mesh = quad
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
		if many.use_custom_data:
			many.set_instance_custom_data(i, looks[i])
		if many.use_colors:
			many.set_instance_color(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## The advertisement that a screen shows now, as page of Ads.layers().
func showing(i: int) -> int:
	var turn := 0 if int(customs[i].g) % 4 == Kind.VINYL else floori(_clock / SWITCH + customs[i].r)
	var book := Ads.pages(formats[i])
	return book.x + (int(customs[i].b) + turn * 5) % book.y


func _process(dt: float) -> void:
	_clock += dt
	var night := smoothstep(0.25, 0.8, climate.darkness)
	var haze := clampf(climate.rain * 0.6 + climate.fog + climate.mist * 0.35, 0.0, 1.0)
	_screen.set_shader_parameter(&"clock", _clock)
	_screen.set_shader_parameter(&"night", night)
	_screen.set_shader_parameter(&"power", lerpf(1.25, 1.7, night))
	_neon.set_shader_parameter(&"clock", _clock)
	_letter_material().set_shader_parameter(&"night", night)
	_mural.set_shader_parameter(&"wet", SurfaceMap.wetness)
	_neon.set_shader_parameter(&"power", lerpf(0.35, 1.0, night))
	_halo.set_shader_parameter(&"haze", haze)
	_halo.set_shader_parameter(&"strength", night if climate.lamps_on else 0.0)
	for i in lights.size():
		var lamp := lights[i]
		lamp.light_color = lamp.light_color.lerp(_glows[showing(i)].lerp(Color.WHITE, 0.1), 1.0 - exp(-4.0 * dt))
		var energy := night * customs[i].a * (1.0 if int(customs[i].g) % 4 != Kind.VINYL else 0.55)
		lamp.light_energy = energy * LAMP_POWER
		lamp.visible = lamp.light_energy > 0.01 and (Settings.graphics > 0 or i % 3 == 1)
