class_name Signage
extends Node3D
## Light of the city at night: advertising screens, boards on the roofs, neon signs, and the glow around lamps.
## Every kind is one MultiMesh, so hundreds of them cost four draws. Screens light the street in
## the colours that they show: one wide lamp in front of each, without shadows, fading out with the distance. Real area
## lights (AreaLight3D) were tried: three of them took 2.5 ms of the graphics card, 24 took 5 ms, these lamps 0.4 ms.

enum Kind { LED, LCD, VINYL }

const ADS := [  # words, two colours, pattern of screen.gdshader
	["BIG CITY\nCOLA", Color(0.75, 0.02, 0.05), Color(1.0, 0.35, 0.1), 0],
	["NIGHT TRAIN\nTHE MUSICAL", Color(0.02, 0.05, 0.35), Color(0.4, 0.05, 0.7), 1],
	["HARBOR BANK", Color(0.0, 0.25, 0.45), Color(0.1, 0.8, 0.9), 2],
	["LIVE\nTONIGHT", Color(0.85, 0.5, 0.02), Color(0.9, 0.1, 0.02), 3],
	["FRESH\nEVERY HOUR", Color(0.02, 0.35, 0.2), Color(0.6, 0.9, 0.1), 1],
	["SKYLINE\nFM 98", Color(0.12, 0.02, 0.3), Color(1.0, 0.3, 0.5), 4],
	["GRAND HOTEL", Color(0.02, 0.1, 0.5), Color(0.1, 0.5, 1.0), 0],
	["NEW!\nTURBO BURGER", Color(0.55, 0.02, 0.02), Color(0.95, 0.6, 0.05), 3],
	["ZEBRA\nSNEAKERS", Color(0.05, 0.05, 0.06), Color(0.9, 0.15, 0.1), 2],
	["TAXI? TAP.", Color(0.06, 0.05, 0.03), Color(0.85, 0.55, 0.02), 2],
	["AURORA\nPHONES", Color(0.02, 0.12, 0.2), Color(0.1, 0.9, 0.7), 1],
	["METRO MOVERS", Color(0.6, 0.2, 0.02), Color(1.0, 0.65, 0.2), 0],
	["SUMMER\nON THE ISLAND", Color(0.02, 0.2, 0.35), Color(1.0, 0.55, 0.2), 4],
	["VELVET\nLIPSTICK", Color(0.4, 0.0, 0.15), Color(1.0, 0.15, 0.45), 1],
	["OAK & SON\nWHISKEY", Color(0.2, 0.07, 0.02), Color(0.8, 0.4, 0.08), 0],
	["CLOUD NINE\nAIRLINES", Color(0.05, 0.2, 0.6), Color(0.6, 0.8, 1.0), 4],
]
const NEON := ["PIZZA", "WINE & LIQUOR", "COFFEE", "BARBER SHOP", "DINER", "RAMEN BAR", "JAZZ CLUB", "NOODLES", "RECORDS", "BAGELS", "DUMPLINGS", "PHARMACY", "NAIL SALON", "PAWN SHOP", "GYM", "FLOWERS"]
const GASES: Array[Color] = [Color(1.0, 0.06, 0.55), Color(0.04, 0.75, 1.0), Color(1.0, 0.14, 0.05), Color(0.04, 0.75, 1.0), Color(1.0, 0.06, 0.55), Color(0.5, 0.15, 1.0), Color(0.1, 1.0, 0.45)]
const COLUMNS := 4
const ROWS := 8
const CELL := Vector2i(512, 256)
const SWITCH := 11.0  ## the same in screen.gdshader
const ROOF_BOARDS := 14
const LAMP_POWER := 4.0

var climate: Climate
var screens: Array[Transform3D] = []  ## scale = width, height
var customs: Array[Color] = []  ## of the screens: chance, kind, first advertisement, brightness
var neons: Array[Transform3D] = []
var lights: Array[OmniLight3D] = []  ## one for each screen
var halos: Array[Transform3D] = []
var words: ImageTexture
var _neon_looks: Array[Array] = []
var _halo_colors: Array[Color] = []
var _rng := RandomNumberGenerator.new()
var _screen := ShaderMaterial.new()
var _neon := ShaderMaterial.new()
var _halo := ShaderMaterial.new()
var _frames := CityMesh.new()
var _boards := 0
var _clock := 0.0


func _init() -> void:
	_rng.seed = 42


## Colour of a glowing body of this temperature, as the sun and lamps are sold by it.
static func kelvin(degrees: float) -> Color:
	var t := degrees / 100.0
	var red := 1.0 if t <= 66.0 else clampf(1.2929 * pow(t - 60.0, -0.1332), 0.0, 1.0)
	var green := clampf(0.39008 * log(t) - 0.63184, 0.0, 1.0) if t <= 66.0 else clampf(1.1299 * pow(t - 60.0, -0.0755), 0.0, 1.0)
	var blue := 1.0 if t >= 66.0 else (0.0 if t <= 19.0 else clampf(0.54321 * log(t - 10.0) - 1.19625, 0.0, 1.0))
	return Color(red, green, blue)


## `at` is the middle of the picture, `out` where it looks.
func add_screen(at: Vector3, out: Vector2, size: Vector2, kind: Kind, ad := -1) -> void:
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	screens.append(Transform3D(turn * Basis.from_scale(Vector3(size.x, size.y, 1.0)), at))
	customs.append(Color(_rng.randf(), kind, ad if ad >= 0 else _rng.randi() % ADS.size(), _rng.randf_range(0.6, 1.15)))
	# A frame that stands out a little and throws its edge on the picture
	var dark := Color(0.09, 0.09, 0.1) if kind != Kind.VINYL else Color(0.2, 0.21, 0.2)
	_frames.trim = CityMesh.Trim.STEEL
	_frames.box(at - turn.z * 0.2, Vector3(size.x + 0.4, size.y + 0.4, 0.34), dark, turn)
	for side: float in [-1.0, 1.0]:
		_frames.box(at + turn.x * side * (size.x * 0.5 + 0.12) - turn.z * 0.1, Vector3(0.24, size.y + 0.48, 0.42), dark, turn)
		_frames.box(at + Vector3.UP * side * (size.y * 0.5 + 0.12) - turn.z * 0.1, Vector3(size.x + 0.48, 0.24, 0.42), dark, turn)


## Printed board on posts at the front of a roof, if there is still one to give away.
func add_roof_board(at: Vector2, out: Vector2, width: float, height: float) -> void:
	if _boards >= ROOF_BOARDS or _rng.randf() > 0.3:
		return
	_boards += 1
	var size := Vector2(minf(width - 1.6, 11.0), 0.0)
	size.y = clampf(size.x * 0.45, 2.6, 4.6)
	var middle := Vector3(at.x - out.x * 1.3, height + 1.5 + size.y * 0.5, at.y - out.y * 1.3)
	add_screen(middle, out, size, Kind.VINYL)
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	for i in 4:
		var foot := middle + turn.x * (i / 3.0 - 0.5) * (size.x - 0.8) - turn.z * 0.5
		_frames.bar(Vector3(foot.x, height, foot.z), foot + Vector3.UP * size.y * 0.3, 0.14, Color(0.13, 0.13, 0.14))
		_frames.bar(Vector3(foot.x, height, foot.z) - turn.z * 1.5, foot, 0.1, Color(0.13, 0.13, 0.14))


## Sign that stands out from the wall, with the same word on both sides. Returns the colour of its light;
## transparent when there is no neon for this word.
func add_neon(text: String, wall: Vector2, out: Vector2, height: float) -> Color:
	var word := NEON.find(text)
	if word < 0 or _rng.randf() < 0.25:
		return Color.TRANSPARENT
	var gas := GASES[_rng.randi() % GASES.size()]
	var middle := Vector3(wall.x + out.x * 1.2, height, wall.y + out.y * 1.2)
	var side := Vector2(out.y, -out.x)
	_frames.trim = CityMesh.Trim.STEEL
	var turn := Basis(Vector3.UP, atan2(side.x, side.y))
	_frames.box(middle, Vector3(1.9, 0.95, 0.1), Color(0.05, 0.05, 0.06), turn)
	_frames.bar(Vector3(wall.x, height + 0.55, wall.y), middle + Vector3(0, 0.55, 0), 0.05, Color(0.1, 0.1, 0.1))
	var look := [gas, Color(_rng.randf(), ADS.size() + word, 1.0 if _rng.randf() < 0.2 else 0.0, 0)]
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
	_screen.set_shader_parameter(&"one", PackedColorArray(ADS.map(func(ad: Array) -> Color: return ad[1])))
	_screen.set_shader_parameter(&"two", PackedColorArray(ADS.map(func(ad: Array) -> Color: return ad[2])))
	_screen.set_shader_parameter(&"pattern", PackedInt32Array(ADS.map(func(ad: Array) -> int: return ad[3])))
	_screen.set_shader_parameter(&"noise", Surfaces.noise())
	var frames := _frames.instance(CityMesh.trim_material(), self, "SignFrames")
	frames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_many("Screens", _screen, screens, customs)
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
	_print_words()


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


## Sets all words once on one sheet: red = letters, green = letters with a rim, which neon.gdshader makes tubes of.
func _print_words() -> void:
	var sheet := SubViewport.new()
	sheet.size = CELL * Vector2i(COLUMNS, ROWS)
	sheet.disable_3d = true
	sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
	var ground := ColorRect.new()
	ground.color = Color.BLACK
	ground.size = sheet.size
	sheet.add_child(ground)
	var texts: Array = ADS.map(func(ad: Array) -> String: return ad[0]) + NEON
	var font := ThemeDB.fallback_font
	for i in texts.size():
		var need := font.get_multiline_string_size(texts[i], HORIZONTAL_ALIGNMENT_CENTER, -1, 100)
		var label := Label.new()
		var look := LabelSettings.new()
		look.font = font
		look.font_size = int(100.0 * minf((CELL.x - 50.0) / need.x, (CELL.y - 40.0) / need.y))
		look.font_color = Color(1, 1, 0)
		look.outline_color = Color(0, 1, 0)
		look.outline_size = 14
		label.label_settings = look
		label.text = texts[i]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.position = Vector2(CELL * Vector2i(i % COLUMNS, i / COLUMNS))
		label.size = CELL
		sheet.add_child(label)
	add_child(sheet)
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	if not is_instance_valid(sheet) or not is_inside_tree():
		return
	var image := sheet.get_texture().get_image()
	image.convert(Image.FORMAT_RG8)
	image.generate_mipmaps()  # a picture of a viewport has none, and far signs would sparkle
	words = ImageTexture.create_from_image(image)
	_screen.set_shader_parameter(&"words", words)
	_neon.set_shader_parameter(&"words", words)
	sheet.queue_free()


## The advertisement that a screen shows now.
func showing(i: int) -> int:
	var turn := 0 if int(customs[i].g) == Kind.VINYL else floori((_clock + customs[i].r * 97.0) / SWITCH)
	return (int(customs[i].b) + turn * 5) % ADS.size()


func _process(dt: float) -> void:
	_clock += dt
	var night := smoothstep(0.25, 0.8, climate.darkness)
	var haze := clampf(climate.rain * 0.6 + climate.fog + climate.mist * 0.35, 0.0, 1.0)
	_screen.set_shader_parameter(&"clock", _clock)
	_screen.set_shader_parameter(&"night", night)
	_screen.set_shader_parameter(&"power", lerpf(1.25, 1.7, night))
	_neon.set_shader_parameter(&"clock", _clock)
	_neon.set_shader_parameter(&"power", lerpf(0.35, 1.0, night))
	_halo.set_shader_parameter(&"haze", haze)
	_halo.set_shader_parameter(&"strength", night if climate.lamps_on else 0.0)
	for i in lights.size():
		var lamp := lights[i]
		var ad: Array = ADS[showing(i)]
		lamp.light_color = lamp.light_color.lerp((ad[1] as Color).lerp(ad[2], 0.6).lerp(Color.WHITE, 0.1), 1.0 - exp(-4.0 * dt))
		var energy := night * customs[i].a * (1.0 if int(customs[i].g) != Kind.VINYL else 0.55)
		lamp.light_energy = energy * LAMP_POWER
		lamp.visible = lamp.light_energy > 0.01 and (Settings.graphics > 0 or i % 3 == 1)
