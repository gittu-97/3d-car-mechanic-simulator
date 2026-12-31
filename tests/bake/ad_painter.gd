extends Node2D
## Lays out every advertisement of scripts/world/ads.gd: logo, picture, headline, badge, tagline and small print.
## Everything is drawn from shapes; the letters come from fonts of the computer that bakes them, and only their
## picture is kept. Drawn twice: once without letters (`inks` off), once only letters and boxes, one colour channel each.

const F := "C:/Windows/Fonts/"
const HEAD := Color(1, 0, 0)
const FINE := Color(0, 1, 0)
const BOX := Color(0, 0, 1)
## name of the brand, headline, tagline
const TYPE := {
	&"cola": ["BRUSHSCI.TTF", "impact.ttf", "GOTHICB.TTF"], &"train": ["GOTHICB.TTF", "BROADW.TTF", "GOTHICB.TTF"], &"bank": ["BOD_B.TTF", "TCCB____.TTF", "TCM_____.TTF"],
	&"radio": ["FRADMCN.TTF", "HATTEN.TTF", "FRADM.TTF"], &"hotel": ["ITCEDSCR.TTF", "CASTELAR.TTF", "GOUDOS.TTF"], &"burger": ["COOPBL.TTF", "HATTEN.TTF", "ARLRDBD.TTF"],
	&"shoes": ["ariblk.ttf", "impact.ttf", "FRADM.TTF"], &"phone": ["GOTHICB.TTF", "TCCB____.TTF", "GOTHIC.TTF"], &"island": ["FORTE.TTF", "BERNHC.TTF", "GILB____.TTF"],
	&"velvet": ["VLADIMIR.TTF", "BOD_PSTC.TTF", "GOTHIC.TTF"], &"whiskey": ["ROCKEB.TTF", "ROCCB___.TTF", "BASKVILL.TTF"], &"airline": ["GILBI___.TTF", "TCCEB.TTF", "GILB____.TTF"],
	&"coffee": ["BRUSHSCI.TTF", "ROCKEB.TTF", "COPRGTB.TTF"], &"soap": ["BRUSHSCI.TTF", "BERNHC.TTF", "GILB____.TTF"], &"paint": ["ROCKB.TTF", "impact.ttf", "FRADMCN.TTF"],
	&"moving": ["ROCKEB.TTF", "FRADMCN.TTF", "FRADMCN.TTF"], &"flour": ["BRUSHSCI.TTF", "ROCCB___.TTF", "COPRGTB.TTF"], &"piano": ["ITCEDSCR.TTF", "BROADW.TTF", "GILB____.TTF"],
}
const SPACES: Array[Vector2] = [Vector2(1000, 1500), Vector2(1600, 900), Vector2(2000, 500), Vector2(1000, 1500), Vector2(1600, 900)]

static var _fonts := {}

var brand: Dictionary
var format: Ads.Format
var side := 2048.0
var inks := false
var _base := Transform2D.IDENTITY
var _rng := RandomNumberGenerator.new()


static func font(file: String, tracking := 0) -> Font:
	var key := "%s/%d" % [file, tracking]
	if not _fonts.has(key):
		var plain := FontFile.new()
		plain.data = FileAccess.get_file_as_bytes(F + file)
		plain.multichannel_signed_distance_field = true
		plain.msdf_size = 160
		plain.msdf_pixel_range = 16
		var spaced := FontVariation.new()
		spaced.base_font = plain
		spaced.spacing_glyph = tracking
		_fonts[key] = spaced
	return _fonts[key]


func _draw() -> void:
	var space := SPACES[format]
	_base = Transform2D.IDENTITY.scaled(Vector2.ONE * side / space)
	_rng.seed = hash(brand.id)
	_plain()
	if format >= Ads.Format.WALL_TALL:
		_wall(space)
	elif format == Ads.Format.TALL:
		_tall(space)
	elif format == Ads.Format.WIDE:
		_wide(space)
	else:
		_banner(space)


# --- Layouts ----------------------------------------------------------------

func _tall(s: Vector2) -> void:
	var kind := Ads.BRANDS.find(brand) % 3
	_ground(s)
	match kind:
		0:  # headline above, picture below it, name at the foot
			_hero(Vector2(520, 840), 350)
			_lines(brand.head, 1, Rect2(70, 80, 860, 390), HORIZONTAL_ALIGNMENT_LEFT)
			_badge(Vector2(815, 590), 118)
			_text(brand.name, 0, Rect2(70, 1205, 860, 118), HORIZONTAL_ALIGNMENT_LEFT)
			_text(brand.tag, 2, Rect2(70, 1368, 860, 42), HORIZONTAL_ALIGNMENT_LEFT)
		1:  # name above, headline in the lower third
			_text(brand.name, 0, Rect2(150, 70, 700, 110), HORIZONTAL_ALIGNMENT_CENTER)
			_rule(Rect2(400, 200, 200, 6))
			_hero(Vector2(500, 600), 345)
			_badge(Vector2(835, 320), 112)
			_lines(brand.head, 1, Rect2(80, 990, 840, 340), HORIZONTAL_ALIGNMENT_CENTER)
			_text(brand.tag, 2, Rect2(80, 1355, 840, 46), HORIZONTAL_ALIGNMENT_CENTER)
		2:  # picture on top, headline on a bar of its own
			_hero(Vector2(500, 480), 420)
			_badge(Vector2(170, 170), 118)
			_lines(brand.head, 1, Rect2(70, 915, 860, 290), HORIZONTAL_ALIGNMENT_LEFT)
			_text(brand.tag, 2, Rect2(70, 1235, 860, 46), HORIZONTAL_ALIGNMENT_LEFT)
			_text(brand.name, 0, Rect2(70, 1312, 700, 92), HORIZONTAL_ALIGNMENT_LEFT)
	_text(brand.small, 3, Rect2(70, 1438, 860, 24), HORIZONTAL_ALIGNMENT_CENTER if kind == 1 else HORIZONTAL_ALIGNMENT_LEFT)


func _wide(s: Vector2) -> void:
	var left := Ads.BRANDS.find(brand) % 2 == 0
	_ground(s)
	_hero(Vector2(1190 if left else 410, 450), 345)
	var x := 80.0 if left else 830.0
	var align := HORIZONTAL_ALIGNMENT_LEFT
	_text(brand.name, 0, Rect2(x, 75, 560, 105), align)
	_lines(brand.head, 1, Rect2(x, 215, 690, 400), align)
	_text(brand.tag, 2, Rect2(x, 655, 690, 52), align)
	_rule(Rect2(x, 738, 130, 8))
	_text(brand.small, 3, Rect2(x, 790, 690, 28), align)
	_badge(Vector2(1450 if left else 130, 160), 108)


func _banner(s: Vector2) -> void:
	_ground(s)
	_hero(Vector2(1700, 250), 205)
	_text(brand.name, 0, Rect2(60, 60, 460, 170), HORIZONTAL_ALIGNMENT_LEFT)
	_text(brand.tag, 2, Rect2(60, 270, 460, 40), HORIZONTAL_ALIGNMENT_LEFT)
	_text(brand.small, 3, Rect2(60, 420, 460, 20), HORIZONTAL_ALIGNMENT_LEFT)
	_rule(Rect2(565, 70, 7, 360))
	_text((brand.head as String).replace("\n", " "), 1, Rect2(620, 95, 715, 310), HORIZONTAL_ALIGNMENT_LEFT)
	_badge(Vector2(1432, 125), 80)


## As sign painters did it: a border, one big word, few colours.
func _wall(s: Vector2) -> void:
	_rect(Rect2(Vector2.ZERO, s), brand.top)
	if inks:
		var m := 34.0
		for edge: Rect2 in [Rect2(m, m, s.x - 2 * m, 14), Rect2(m, s.y - m - 14, s.x - 2 * m, 14), Rect2(m, m, 14, s.y - 2 * m), Rect2(s.x - m - 14, m, 14, s.y - 2 * m)]:
			draw_rect(edge, FINE)
	if format == Ads.Format.WALL_TALL:
		_text(brand.name, 0, Rect2(100, 90, 800, 250), HORIZONTAL_ALIGNMENT_CENTER)
		_hero(Vector2(500, 655), 285)
		_text(brand.head, 1, Rect2(90, 960, 820, 230), HORIZONTAL_ALIGNMENT_CENTER)
		_text(brand.tag, 2, Rect2(100, 1225, 800, 62), HORIZONTAL_ALIGNMENT_CENTER)
		if inks:
			_round(Rect2(190, 1322, 620, 92), 20, BOX)
		_text(brand.small, 2, Rect2(230, 1340, 540, 56), HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_text(brand.name, 0, Rect2(110, 85, 850, 270), HORIZONTAL_ALIGNMENT_LEFT)
		_hero(Vector2(1245, 240), 178)
		_text(brand.head, 1, Rect2(100, 420, 1400, 210), HORIZONTAL_ALIGNMENT_CENTER)
		_text(brand.tag, 2, Rect2(110, 655, 1380, 62), HORIZONTAL_ALIGNMENT_CENTER)
		if inks:
			_round(Rect2(330, 748, 940, 82), 18, BOX)
		_text(brand.small, 2, Rect2(370, 764, 860, 50), HORIZONTAL_ALIGNMENT_CENTER)


func _ground(s: Vector2) -> void:
	_fade(Rect2(Vector2.ZERO, s), brand.top, brand.low)


func _badge(at: Vector2, r: float) -> void:
	if not inks:
		return
	var burst := PackedVector2Array()
	if brand.id in [&"burger", &"cola", &"shoes"]:  # a star shouts, a disc speaks
		for i in 36:
			burst.append(at + Vector2.from_angle(i * TAU / 36.0) * (r if i % 2 == 0 else r * 0.88))
	else:
		for i in 72:
			burst.append(at + Vector2.from_angle(i * TAU / 72.0) * r)
	draw_colored_polygon(burst, BOX)
	_lines(brand.badge, 2 if brand.id == &"train" else 1, Rect2(at - Vector2(r, r) * 0.62, Vector2(r, r) * 1.24), HORIZONTAL_ALIGNMENT_CENTER, FINE)


func _rule(area: Rect2) -> void:
	if inks:
		draw_rect(area, BOX)


## `kind`: 0 name, 1 headline, 2 tagline, 3 small print. As large as fits into the box.
func _text(text: String, kind: int, box: Rect2, align: HorizontalAlignment, channel := Color.BLACK) -> void:
	if not inks:
		return
	var type := font(TYPE[brand.id][kind] if kind < 3 else "FRABK.TTF", {0: 0, 1: 0, 2: 3, 3: 4}[kind])
	var need := type.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 100)
	# The height of capitals fills the box, not the empty space above and below them
	var scale := minf(box.size.x / need.x, box.size.y / (type.get_ascent(100) * 0.82))
	var size := int(100.0 * scale)
	while size > 6 and type.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > box.size.x:  # the space between letters does not shrink with them
		size -= 1
	var wide := type.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := box.position.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x += (box.size.x - wide) * 0.5
	var base := box.position.y + box.size.y * 0.5 + type.get_ascent(size) * 0.36
	draw_string(type, Vector2(x, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, channel if channel != Color.BLACK else (HEAD if kind == 1 else FINE))


## Several lines of one size, set tight.
func _lines(text: String, kind: int, box: Rect2, align: HorizontalAlignment, channel := HEAD) -> void:
	if not inks:
		return
	var lines := text.split("\n")
	var type := font(TYPE[brand.id][kind])
	var wide := 0.0
	for line in lines:
		wide = maxf(wide, type.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x)
	const LEAD := 0.86
	var size := int(100.0 * minf(box.size.x / wide, box.size.y / (type.get_ascent(100) * (0.75 + LEAD * (lines.size() - 1)) )))
	var step := type.get_ascent(size) * LEAD
	var y := box.position.y + (box.size.y - step * (lines.size() - 1) - type.get_ascent(size) * 0.72) * 0.5 + type.get_ascent(size) * 0.72
	for line in lines:
		var x := box.position.x
		if align == HORIZONTAL_ALIGNMENT_CENTER:
			x += (box.size.x - type.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) * 0.5
		draw_string(type, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, channel)
		y += step


# --- Tools ------------------------------------------------------------------

func _plain() -> void:
	draw_set_transform_matrix(_base)


## The next shapes count from `at`, in units of `scale`.
func _frame(at: Vector2, scale: float, turn := 0.0) -> void:
	draw_set_transform_matrix(_base * Transform2D(turn, Vector2.ONE * scale, 0.0, at))


func _rect(area: Rect2, color: Color) -> void:
	if not inks:
		draw_rect(area, color)


func _round(area: Rect2, r: float, color: Color) -> void:
	var points := PackedVector2Array()
	for corner in 4:
		var middle := area.position + Vector2(r if corner in [1, 2] else area.size.x - r, r if corner in [2, 3] else area.size.y - r)
		for i in 9:
			points.append(middle + Vector2.from_angle((corner + i / 8.0) * PI * 0.5) * r)
	draw_colored_polygon(points, color)


func _oval(at: Vector2, r: Vector2, color: Color, turn := 0.0) -> void:
	var points := PackedVector2Array()
	for i in 64:
		points.append(at + (Vector2.from_angle(i * TAU / 64.0) * r).rotated(turn))
	draw_colored_polygon(points, color)


func _poly(numbers: Array, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0, numbers.size(), 2):
		points.append(Vector2(numbers[i], numbers[i + 1]))
	draw_colored_polygon(points, color)


## Smooth closed outline through the points.
func _blob(numbers: Array, color: Color) -> void:
	var points := PackedVector2Array()
	var n := numbers.size() / 2
	var p := func(i: int) -> Vector2: return Vector2(numbers[(i + n) % n * 2], numbers[(i + n) % n * 2 + 1])
	for i in n:
		for k in 10:
			points.append((p.call(i) as Vector2).cubic_interpolate(p.call(i + 1), p.call(i - 1), p.call(i + 2), k / 10.0))
	draw_colored_polygon(points, color)


func _fade(area: Rect2, one: Color, two: Color, across := false) -> void:
	if inks:
		return
	var a := area.position
	var b := area.end
	draw_polygon(PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]), PackedColorArray([one, two if across else one, two, one if across else two]))


## Light that fades out from the middle.
func _glow(at: Vector2, r: float, color: Color) -> void:
	const RINGS := 40
	for i in RINGS:
		var f := 1.0 - i / float(RINGS)
		_oval(at, Vector2.ONE * r * f, Color(color, color.a * 2.4 / RINGS * (1.0 - f * 0.7)))


## Bottle, cartridge or tube: half outline of (width, height) points, shaded round.
func _body(profile: Array, color: Color, light := 0.35, dark := 0.55) -> void:
	const STRIPS := 24
	for i in STRIPS:
		var f := (i + 0.5) / STRIPS * 2.0 - 1.0
		var shade := lerpf(1.0, dark, smoothstep(0.1, 1.0, absf(f)))
		var c := Color(color.r * shade, color.g * shade, color.b * shade, color.a).lerp(Color(1, 1, 1, color.a), light * exp(-pow((f + 0.45) * 6.0, 2.0)))
		var points := PackedVector2Array()
		var u := i / float(STRIPS) * 2.0 - 1.0
		var v := (i + 1.12) / float(STRIPS) * 2.0 - 1.0
		for k in range(0, profile.size(), 2):
			points.append(Vector2(profile[k] * u, profile[k + 1]))
		for k in range(profile.size() - 2, -1, -2):
			points.append(Vector2(profile[k] * minf(v, 1.0), profile[k + 1]))
		draw_colored_polygon(points, c)


func _shadow(at: Vector2, r: Vector2) -> void:
	for i in 14:
		_oval(at, r * (1.0 - i * 0.05), Color(0, 0, 0, 0.045))


# --- Pictures: about -1 to 1 in both directions ------------------------------

func _hero(at: Vector2, scale: float) -> void:
	if inks:
		return
	_frame(at, scale)
	call("_" + brand.id)
	_plain()


func _cola() -> void:
	_glow(Vector2(0, 0), 1.6, Color(brand.accent, 0.5))
	for i in 24:  # rays
		var a := i * TAU / 24.0
		_poly([0, 0, cos(a) * 9.0, sin(a) * 9.0, cos(a + 0.13) * 9.0, sin(a + 0.13) * 9.0], Color(1.0, 0.5, 0.2, 0.09))
	_shadow(Vector2(0.05, 1.0), Vector2(0.55, 0.1))
	_body([0.13, -1.0, 0.13, -0.72, 0.17, -0.55, 0.3, -0.25, 0.34, 0.0, 0.29, 0.22, 0.27, 0.36, 0.33, 0.62, 0.33, 0.95, 0.28, 1.0], Color(0.17, 0.04, 0.02), 0.75, 0.35)
	_body([0.305, -0.2, 0.34, 0.0, 0.3, 0.2], Color(0.86, 0.05, 0.06), 0.3)
	_oval(Vector2(0, 0.0), Vector2(0.18, 0.1), Color(1, 0.95, 0.88))
	_oval(Vector2(0, 0.0), Vector2(0.13, 0.06), Color(0.86, 0.05, 0.06))
	_body([0.155, -1.06, 0.165, -0.96], Color(0.95, 0.78, 0.3), 0.6)
	for i in 60:  # drops on the cold glass, bubbles around it
		var p := Vector2(_rng.randf_range(-0.27, 0.27), _rng.randf_range(-0.2, 0.9))
		_oval(p, Vector2(0.011, 0.015) * _rng.randf_range(0.6, 1.5), Color(1, 1, 1, 0.5))
	for i in 46:
		var r := _rng.randf_range(0.012, 0.06)
		var p := Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 0.95))
		if absf(p.x) > 0.42:
			_oval(p, Vector2.ONE * r, Color(1, 0.85, 0.7, 0.22))
			_oval(p - Vector2(r, r) * 0.3, Vector2.ONE * r * 0.3, Color(1, 1, 1, 0.6))


func _train() -> void:
	_glow(Vector2(0, -0.1), 1.3, Color(1.0, 0.75, 0.4, 0.7))
	for i in 40:
		_oval(Vector2(_rng.randf_range(-1.4, 1.4), _rng.randf_range(-1.1, -0.2)), Vector2.ONE * _rng.randf_range(0.004, 0.011), Color(1, 1, 0.9, 0.8))
	_poly([-0.12, 0.1, 0.12, 0.1, 5.4, 4.0, -5.4, 4.0], Color(1.0, 0.85, 0.5, 0.18))
	for i in 9:  # sleepers and rails
		var y := 0.6 + pow(i / 8.0, 1.8) * 0.55
		var w := 0.34 + (y - 0.6) * 1.1
		_rect(Rect2(-w, y, w * 2.0, 0.02 + i * 0.004), Color(0.1, 0.05, 0.12))
	for x: float in [-1.0, 1.0]:
		_poly([x * 0.26, 0.6, x * 0.3, 0.6, x * 0.78, 1.15, x * 0.68, 1.15], Color(0.9, 0.7, 0.5))
	for i in 9:  # steam
		_oval(Vector2(sin(i * 1.9) * 0.35 + i * 0.05, -0.62 - i * 0.05), Vector2(0.3, 0.2), Color(0.8, 0.72, 0.95, 0.13))
	_poly([-0.5, 0.62, -0.42, 0.36, 0.42, 0.36, 0.5, 0.62], Color(0.35, 0.06, 0.08))
	for i in 9:
		_rect(Rect2(-0.44 + i * 0.105, 0.4, 0.03, 0.22), Color(0.75, 0.55, 0.22))
	_oval(Vector2(0, -0.02), Vector2(0.43, 0.43), Color(0.035, 0.03, 0.055))
	_oval(Vector2(0, -0.02), Vector2(0.385, 0.385), Color(0.13, 0.12, 0.17))
	_oval(Vector2(0, -0.02), Vector2(0.35, 0.35), Color(0.06, 0.055, 0.085))
	_rect(Rect2(-0.1, -0.68, 0.2, 0.26), Color(0.05, 0.045, 0.07))
	_rect(Rect2(-0.14, -0.72, 0.28, 0.06), Color(0.75, 0.55, 0.22))
	for i in 12:
		var a := i * TAU / 12.0
		_oval(Vector2(cos(a), sin(a)) * 0.365 + Vector2(0, -0.02), Vector2.ONE * 0.012, Color(0.85, 0.65, 0.3))
	_glow(Vector2(0, -0.05), 0.55, Color(1.0, 0.9, 0.6, 1.0))
	_oval(Vector2(0, -0.05), Vector2.ONE * 0.12, Color(1.0, 0.98, 0.88))


func _bank() -> void:
	_glow(Vector2(0.15, 0.1), 1.3, Color(brand.accent, 0.9))
	_oval(Vector2(0.15, 0.1), Vector2.ONE * 0.36, Color(1.0, 0.83, 0.5))
	for k in 3:  # hills behind the harbour
		var y := 0.18 + k * 0.1
		_blob([-9.0, y + 0.1, -1.5, y + 0.05, -1.0, y - 0.08 + k * 0.03, -0.4, y + 0.02, 0.2, y - 0.1 + k * 0.05, 0.8, y + 0.03, 1.5, y - 0.03, 9.0, y, 9.0, 1.2, -9.0, 1.2], Color(0.04, 0.24, 0.38).lerp(Color(0.015, 0.09, 0.2), k / 2.0))
	_fade(Rect2(-9.0, 0.5, 18.0, 3.5), Color(0.03, 0.17, 0.3), Color(0.01, 0.06, 0.14))
	for i in 26:
		var y := 0.53 + i * 0.024
		var w := _rng.randf_range(0.08, 0.36)
		_rect(Rect2(0.15 - w + _rng.randf_range(-0.12, 0.12), y, w * 2.0, 0.008), Color(1.0, 0.8, 0.5, 0.5))
	_poly([-0.56, 0.56, -0.47, -0.5, -0.31, -0.5, -0.22, 0.56], Color(0.96, 0.95, 0.92))  # lighthouse
	for i in 3:
		var a := i * 0.36 - 0.36
		_poly([-0.485 - (a + 0.36) * 0.085, a, -0.295 + (a + 0.36) * 0.085, a, -0.28 + (a + 0.36) * 0.085, a + 0.17, -0.5 - (a + 0.36) * 0.085, a + 0.17], Color(0.8, 0.13, 0.1))
	_rect(Rect2(-0.52, -0.54, 0.26, 0.05), Color(0.1, 0.12, 0.16))
	_rect(Rect2(-0.46, -0.7, 0.14, 0.17), Color(1.0, 0.95, 0.65))
	_poly([-0.5, -0.7, -0.39, -0.86, -0.28, -0.7], Color(0.8, 0.13, 0.1))
	_poly([-0.32, -0.66, 1.5, -1.05, 1.5, -0.45, -0.32, -0.58], Color(1.0, 0.95, 0.7, 0.2))
	_poly([0.42, 0.66, 0.9, 0.66, 0.84, 0.75, 0.48, 0.75], Color(0.97, 0.97, 0.95))  # a boat
	_poly([0.66, 0.63, 0.66, 0.05, 0.93, 0.63], Color(1, 1, 1))
	_poly([0.63, 0.63, 0.63, 0.16, 0.45, 0.63], Color(0.98, 0.74, 0.4))


func _radio() -> void:
	_glow(Vector2(0, 0.3), 1.4, Color(1.0, 0.45, 0.3, 0.8))
	_oval(Vector2(0, 0.1), Vector2.ONE * 0.75, Color(1.0, 0.6, 0.3))
	for i in 8:
		_rect(Rect2(-0.8, 0.22 + i * 0.075, 1.6, 0.012 + i * 0.006), Color(0.68, 0.08, 0.42))
	for i in 21:  # a skyline that is also the level of the music
		var x := -1.05 + i * 0.1
		var high := 0.25 + 0.75 * absf(sin(i * 1.7) * cos(i * 0.6)) * (1.0 - absf(x) * 0.35)
		for k in int(high / 0.055):
			var f := k * 0.055 / 1.0
			_rect(Rect2(x, 0.85 - k * 0.055, 0.075, 0.04), Color(0.1, 0.95, 0.85).lerp(Color(1.0, 0.2, 0.6), f).lerp(Color(1, 1, 0.5), maxf(0.0, f - 0.6)))
	draw_arc(Vector2(0, -0.1), 0.8, PI, TAU, 64, Color(0.06, 0.02, 0.12), 0.11)
	draw_arc(Vector2(0, -0.1), 0.815, PI * 1.05, TAU - PI * 0.05, 64, Color(0.4, 0.2, 0.6), 0.025)
	for x: float in [-1.0, 1.0]:
		_round(Rect2(x * 0.8 - 0.13, -0.22, 0.26, 0.5), 0.1, Color(0.06, 0.02, 0.12))
		_round(Rect2(x * 0.74 - 0.07, -0.17, 0.14, 0.4), 0.06, Color(0.1, 0.95, 0.85))


func _hotel() -> void:
	_glow(Vector2(0, 0.5), 1.4, Color(brand.accent, 0.5))
	var gold: Color = brand.accent
	for i in 15:  # fan of rays, as over a lift door
		var a := PI + (i + 0.5) * PI / 15.0
		_poly([0, 0.9, cos(a - 0.05) * 1.5, 0.9 + sin(a - 0.05) * 1.75, cos(a + 0.05) * 1.5, 0.9 + sin(a + 0.05) * 1.75], Color(gold, 0.13))
	for step: Array in [[0.8, 0.9, 0.3], [0.62, 0.6, 0.55], [0.44, 0.05, 0.5], [0.28, -0.45, 0.32]]:
		_rect(Rect2(-step[0], step[1] - step[2], step[0] * 2.0, step[2]), Color(0.09, 0.19, 0.19))
		_rect(Rect2(-step[0] - 0.02, step[1] - step[2] - 0.03, step[0] * 2.0 + 0.04, 0.035), gold)
		var many := int(step[0] * 2.0 / 0.11)
		for i in many:
			for k in int(step[2] / 0.12):
				if _rng.randf() < 0.72:
					_rect(Rect2(-step[0] + 0.035 + i * 0.112, step[1] - step[2] + 0.035 + k * 0.12, 0.05, 0.075), Color(1.0, 0.83, 0.48) * _rng.randf_range(0.7, 1.05))
	_poly([-0.09, -0.8, 0.0, -1.12, 0.09, -0.8], gold)
	_round(Rect2(-0.17, 0.62, 0.34, 0.4), 0.15, gold)
	_round(Rect2(-0.13, 0.66, 0.26, 0.4), 0.12, Color(1.0, 0.92, 0.7))
	_rect(Rect2(-1.0, 0.9, 2.0, 0.14), Color(0.03, 0.08, 0.09))
	_poly([-0.13, 0.9, 0.13, 0.9, 0.24, 1.04, -0.24, 1.04], Color(0.6, 0.05, 0.07))


func _burger() -> void:
	for i in 28:
		var a := i * TAU / 28.0
		_poly([0, 0, cos(a) * 9.0, sin(a) * 9.0, cos(a + 0.11) * 9.0, sin(a + 0.11) * 9.0], Color(1.0, 0.95, 0.5, 0.2))
	_shadow(Vector2(0, 0.76), Vector2(1.0, 0.13))
	_blob([-0.8, 0.44, 0.8, 0.44, 0.78, 0.68, 0.5, 0.76, -0.5, 0.76, -0.78, 0.68], Color(0.8, 0.45, 0.13))
	_blob([-0.8, 0.12, 0.8, 0.12, 0.8, 0.33, -0.8, 0.33], Color(0.8, 0.45, 0.13))
	for row: float in [0.3, -0.01]:
		_blob([-0.86, row, 0.86, row, 0.9, row + 0.09, 0.82, row + 0.18, -0.82, row + 0.18, -0.9, row + 0.09], Color(0.27, 0.11, 0.05))
		for i in 34:
			_oval(Vector2(_rng.randf_range(-0.8, 0.8), row + _rng.randf_range(0.03, 0.15)), Vector2(0.03, 0.014), Color(0.42, 0.2, 0.1, 0.7))
		_poly([-0.86, row - 0.02, 0.86, row - 0.02, 0.88, row + 0.03, 0.62, row + 0.05, 0.45, row + 0.16, 0.28, row + 0.05, -0.2, row + 0.05, -0.36, row + 0.2, -0.54, row + 0.05, -0.88, row + 0.03], Color(1.0, 0.72, 0.08))
	for i in 3:
		_oval(Vector2(-0.52 + i * 0.52, -0.08), Vector2(0.3, 0.07), Color(0.82, 0.12, 0.07))
	for i in 15:  # lettuce
		_oval(Vector2(-0.86 + i * 0.123, -0.14 + 0.03 * sin(i * 2.3)), Vector2(0.095, 0.06), Color(0.3, 0.62, 0.12).lerp(Color(0.5, 0.78, 0.2), 0.5 + 0.5 * sin(i * 1.7)))
	_blob([-0.84, -0.18, -0.8, -0.52, -0.5, -0.8, 0.0, -0.9, 0.5, -0.8, 0.8, -0.52, 0.84, -0.18, 0.0, -0.13], Color(0.86, 0.5, 0.15))
	_blob([-0.7, -0.4, -0.5, -0.7, 0.0, -0.82, 0.35, -0.77, -0.1, -0.64, -0.5, -0.36], Color(0.97, 0.69, 0.32, 0.75))
	for i in 34:
		var a := _rng.randf_range(-0.95, 0.95)
		_oval(Vector2(sin(a) * 0.72, -0.3 - cos(a) * _rng.randf_range(0.18, 0.5)), Vector2(0.032, 0.018), Color(1.0, 0.93, 0.74), _rng.randf_range(-1.0, 1.0))


func _shoes() -> void:
	for i in 9:  # stripes of the brand run through the picture
		var x := -1.25 + i * 0.3
		_blob([x, -1.0, x + 0.13, -1.0, x + 0.3 + 0.05 * sin(i * 2.0), -0.2, x + 0.1, 0.45, x + 0.06, 0.45, x + 0.16, -0.2], Color(0.05, 0.05, 0.06, 0.13))
	_oval(Vector2(0.1, 0.0), Vector2.ONE * 0.78, Color(brand.accent, 0.95))
	_shadow(Vector2(0, 0.66), Vector2(1.05, 0.09))
	_frame_turn(-0.16)
	_blob([-0.95, 0.42, -0.98, 0.6, -0.6, 0.66, 0.4, 0.66, 0.98, 0.6, 1.02, 0.44, 0.6, 0.4, -0.5, 0.4], Color(0.97, 0.97, 0.95))
	_blob([-0.92, 0.44, -0.9, 0.05, -0.86, -0.38, -0.6, -0.4, -0.42, -0.22, -0.2, -0.26, 0.12, 0.02, 0.5, 0.14, 0.9, 0.24, 0.99, 0.45, 0.4, 0.47, -0.5, 0.47], Color(0.05, 0.05, 0.06))
	for i in 6:
		var x := -0.62 + i * 0.17
		_poly([x, 0.45, x + 0.075, 0.45, x + 0.16 + i * 0.012, 0.02 + i * 0.022, x + 0.12, 0.0 + i * 0.022], Color(0.97, 0.97, 0.95))
	for i in 5:
		_poly([-0.26 + i * 0.12, -0.2 + i * 0.075, -0.2 + i * 0.12, -0.22 + i * 0.075, -0.06 + i * 0.12, -0.02 + i * 0.05, -0.12 + i * 0.12, 0.0 + i * 0.05], Color(1.0, 0.27, 0.06))
	_blob([-0.88, -0.36, -0.62, -0.4, -0.45, -0.24, -0.62, -0.18, -0.84, -0.24], Color(0.2, 0.2, 0.22))
	_rect(Rect2(-0.93, 0.5, 1.9, 0.035), Color(1.0, 0.27, 0.06))
	_blob([0.62, 0.4, 0.66, 0.22, 0.88, 0.26, 0.98, 0.42, 0.8, 0.46], Color(0.93, 0.93, 0.91))


var _hero_at := Vector2.ZERO


func _frame_turn(turn: float) -> void:
	draw_set_transform_matrix(_current() * Transform2D(turn, Vector2.ZERO))


func _current() -> Transform2D:
	# The frame that _hero set for this shape
	var data: Array = {Ads.Format.TALL: [[Vector2(520, 840), 350.0], [Vector2(500, 600), 345.0], [Vector2(500, 480), 420.0]][Ads.BRANDS.find(brand) % 3 if brand in Ads.BRANDS else 0],
			Ads.Format.WIDE: [Vector2(1190.0 if Ads.BRANDS.find(brand) % 2 == 0 else 410.0, 450), 345.0], Ads.Format.BANNER: [Vector2(1700, 250), 205.0]}[format]
	return _base * Transform2D(0.0, Vector2.ONE * data[1], 0.0, data[0])


func _phone() -> void:
	for i in 70:
		_oval(Vector2(_rng.randf_range(-1.4, 1.4), _rng.randf_range(-1.1, 1.1)), Vector2.ONE * _rng.randf_range(0.003, 0.009), Color(1, 1, 1, _rng.randf_range(0.3, 0.9)))
	_glow(Vector2(0, 0), 1.35, Color(0.1, 0.8, 0.6, 0.7))
	_round(Rect2(-0.5, -1.0, 1.0, 2.0), 0.13, Color(0.55, 0.6, 0.63))
	_round(Rect2(-0.485, -0.985, 0.97, 1.97), 0.12, Color(0.02, 0.025, 0.03))
	_fade(Rect2(-0.45, -0.88, 0.9, 1.76), Color(0.01, 0.03, 0.12), Color(0.03, 0.22, 0.27))
	for band in 3:  # northern lights over mountains
		for i in 60:
			var x := -0.45 + i * 0.015
			var y := -0.35 + band * 0.17 + 0.14 * sin(x * 5.0 + band * 1.9) + 0.05 * sin(x * 13.0 + band)
			var c := Color(0.15, 1.0, 0.65, 0.34).lerp(Color(0.6, 0.3, 1.0, 0.3), band / 2.0)
			_rect(Rect2(x, y - 0.42, 0.0155, 0.24), Color(c, c.a * 0.25))
			_rect(Rect2(x, y - 0.2, 0.0155, 0.14), Color(c, c.a * 0.6))
			_rect(Rect2(x, y - 0.08, 0.0155, 0.09), c)
	_poly([-0.45, 0.5, -0.25, 0.22, -0.12, 0.38, 0.08, 0.1, 0.28, 0.4, 0.36, 0.3, 0.45, 0.42, 0.45, 0.88, -0.45, 0.88], Color(0.01, 0.05, 0.08))
	_poly([0.08, 0.1, 0.16, 0.22, 0.09, 0.26, 0.0, 0.21], Color(0.7, 0.95, 0.95, 0.8))
	_round(Rect2(-0.13, -0.95, 0.26, 0.05), 0.024, Color(0, 0, 0))
	_oval(Vector2(0, 0.74), Vector2.ONE * 0.075, Color(1, 1, 1, 0.9))
	_oval(Vector2(0, 0.74), Vector2.ONE * 0.058, Color(0.02, 0.1, 0.13))
	_oval(Vector2(0, 0.74), Vector2.ONE * 0.047, Color(1, 1, 1, 0.95))
	_poly([-0.45, -0.88, -0.1, -0.88, -0.45, 0.1], Color(1, 1, 1, 0.06))


func _island() -> void:
	_glow(Vector2(0.0, -0.1), 1.5, Color(1.0, 0.95, 0.65, 0.9))
	_oval(Vector2(0.0, -0.05), Vector2.ONE * 0.52, Color(1.0, 0.93, 0.6))
	_rect(Rect2(-9.0, 0.36, 18.0, 0.7), Color(0.05, 0.5, 0.62))
	for i in 34:
		_rect(Rect2(_rng.randf_range(-1.6, 1.2), 0.38 + i * 0.013, _rng.randf_range(0.1, 0.5), 0.008), Color(1, 1, 0.85, 0.4))
	_blob([-9.0, 0.85, -1.6, 0.8, -0.9, 0.62, -0.2, 0.68, 0.6, 0.78, 1.5, 0.72, 9.0, 0.8, 9.0, 5.0, -9.0, 5.0], Color(0.97, 0.83, 0.58))
	for palm: Array in [[-0.62, 0.72, 1.15, 0.22], [-0.86, 0.72, 0.8, -0.16]]:  # foot, height, lean
		var foot := Vector2(palm[0], palm[1])
		var crown := foot + Vector2(palm[3], -palm[2])
		for i in 14:
			var f := i / 14.0
			var p := foot.lerp(crown, f) + Vector2(-0.12 * sin(f * PI) * signf(palm[3]), 0)
			_oval(p, Vector2(0.034 - f * 0.012, 0.055), Color(0.32, 0.18, 0.1))
		for i in 8:
			var a := -PI * 0.5 + (i - 3.5) * 0.52
			var tip := crown + Vector2(cos(a), sin(a) * 0.55 + 0.33) * 0.46
			var mid := crown.lerp(tip, 0.5) + Vector2(0, -0.1)
			draw_colored_polygon(PackedVector2Array([crown, mid + Vector2(0, -0.045), tip, mid + Vector2(0, 0.045)]), Color(0.03, 0.32, 0.2).lerp(Color(0.1, 0.48, 0.25), (i % 3) / 2.0))
	_poly([0.2, 0.42, 1.0, 0.42, 0.92, 0.56, 0.3, 0.56], Color(1, 1, 1))  # the ferry
	_rect(Rect2(0.34, 0.33, 0.5, 0.09), Color(0.95, 0.97, 1.0))
	_rect(Rect2(0.42, 0.25, 0.28, 0.08), Color(1, 1, 1))
	_rect(Rect2(0.54, 0.12, 0.09, 0.13), Color(0.9, 0.22, 0.18))
	for i in 7:
		_rect(Rect2(0.36 + i * 0.066, 0.355, 0.04, 0.035), Color(0.05, 0.25, 0.4))
	_rect(Rect2(0.24, 0.47, 0.72, 0.025), Color(0.9, 0.22, 0.18))


func _velvet() -> void:
	_glow(Vector2(0.0, -0.2), 1.3, Color(1.0, 0.2, 0.35, 0.6))
	for i in 9:  # folds of cloth
		var x := -1.4 + i * 0.35
		_blob([x, -1.4, x + 0.1, -1.4, x + 0.2, -0.3, x + 0.08, 0.7, x + 0.22, 1.5, x, 1.5, x - 0.08, 0.6, x + 0.06, -0.3], Color(1.0, 0.2, 0.3, 0.07))
	_shadow(Vector2(0, 1.0), Vector2(0.5, 0.08))
	_body([0.245, 0.2, 0.25, 1.0], Color(0.08, 0.04, 0.05), 0.55)
	_body([0.225, 0.02, 0.225, 0.22], Color(0.95, 0.75, 0.45), 0.8)
	_body([0.255, 0.21, 0.255, 0.27], Color(0.95, 0.75, 0.45), 0.8)
	_body([0.18, -0.16, 0.18, 0.03], Color(0.98, 0.82, 0.55), 0.8)
	const STRIPS := 20
	for i in STRIPS:  # the slanted tip
		var u := i / float(STRIPS) * 2.0 - 1.0
		var v := (i + 1.1) / float(STRIPS) * 2.0 - 1.0
		var top := func(f: float) -> float: return -0.52 - 0.32 * (f * 0.5 + 0.5) + 0.3 * pow(absf(f), 4.0)
		var c := Color(0.85, 0.02, 0.12) * lerpf(1.0, 0.5, smoothstep(0.1, 1.0, absf(u)))
		c = c.lerp(Color(1, 0.75, 0.75), 0.55 * exp(-pow((u + 0.45) * 6.0, 2.0)))
		_poly([u * 0.16, top.call(u), minf(v, 1.0) * 0.16, top.call(minf(v, 1.0)), minf(v, 1.0) * 0.16, -0.15, u * 0.16, -0.15], Color(c, 1.0))
	_blob([-1.0, 0.62, -0.72, 0.46, -0.6, 0.52, -0.48, 0.46, -0.32, 0.6, -0.6, 0.6], Color(0.95, 0.08, 0.2, 0.9))  # a kiss
	_blob([-1.0, 0.64, -0.6, 0.65, -0.32, 0.63, -0.48, 0.8, -0.66, 0.84, -0.86, 0.78], Color(0.95, 0.08, 0.2, 0.9))


func _whiskey() -> void:
	_glow(Vector2(0.0, 0.1), 1.3, Color(1.0, 0.5, 0.1, 0.7))
	for i in 40:  # boards of a table
		_rect(Rect2(-9.0, 0.92 + i * 0.07, 18.0, 0.062), Color(0.3, 0.14, 0.05).lerp(Color(0.1, 0.045, 0.02), minf(i / 7.0, 1.0)))
	_shadow(Vector2(-0.1, 0.95), Vector2(0.95, 0.07))
	_body([0.12, -0.98, 0.12, -0.55, 0.16, -0.47, 0.4, -0.32, 0.44, -0.2, 0.44, 0.86, 0.4, 0.93], Color(0.72, 0.31, 0.05), 0.65, 0.35)
	_body([0.135, -1.08, 0.135, -0.82], Color(0.09, 0.05, 0.03), 0.4)
	_rect(Rect2(-0.37, -0.1, 0.74, 0.72), Color(0.94, 0.87, 0.7))
	_rect(Rect2(-0.34, -0.07, 0.68, 0.66), Color(0.24, 0.1, 0.04))
	_rect(Rect2(-0.325, -0.055, 0.65, 0.63), Color(0.94, 0.87, 0.7))
	for i in 7:  # an oak
		_oval(Vector2(0.09 * sin(i * 2.4), 0.13 - 0.075 * cos(i * 2.4)), Vector2(0.1, 0.085), Color(0.24, 0.1, 0.04))
	_rect(Rect2(-0.022, 0.15, 0.044, 0.2), Color(0.24, 0.1, 0.04))
	_rect(Rect2(-0.24, 0.41, 0.48, 0.028), Color(0.62, 0.14, 0.05))
	_rect(Rect2(-0.17, 0.48, 0.34, 0.018), Color(0.24, 0.1, 0.04))
	_poly([0.56, 0.42, 1.08, 0.42, 1.03, 0.93, 0.61, 0.93], Color(1, 0.95, 0.85, 0.2))  # the glass
	_poly([0.58, 0.62, 1.06, 0.62, 1.03, 0.91, 0.61, 0.91], Color(0.95, 0.5, 0.1, 0.85))
	_poly([0.66, 0.52, 0.84, 0.48, 0.9, 0.68, 0.71, 0.73], Color(1, 0.96, 0.88, 0.55))
	_poly([0.84, 0.6, 1.0, 0.63, 0.96, 0.8, 0.81, 0.77], Color(1, 0.96, 0.88, 0.4))
	_poly([0.6, 0.44, 0.65, 0.44, 0.68, 0.9, 0.645, 0.9], Color(1, 1, 1, 0.35))


func _airline() -> void:
	_glow(Vector2(0.4, -0.5), 1.2, Color(1, 1, 0.9, 0.8))
	for i in 34:  # clouds
		var x := _rng.randf_range(-1.25, 1.05)
		_oval(Vector2(x, 0.82 + _rng.randf_range(-0.12, 0.2)), Vector2(0.34, 0.17) * _rng.randf_range(0.6, 1.2), Color(1, 1, 1, 0.35))
	_poly([-1.5, 0.62, -0.72, 0.19, -0.7, 0.23, -1.5, 0.72], Color(1, 1, 1, 0.35))
	_poly([0.02, -0.02, -0.42, -0.62, -0.26, -0.66, 0.42, -0.14], Color(0.72, 0.8, 0.9))  # far wing
	_blob([-0.86, 0.34, -0.5, 0.1, 0.1, -0.2, 0.62, -0.46, 0.92, -0.55, 0.96, -0.46, 0.76, -0.28, 0.2, 0.06, -0.35, 0.32, -0.75, 0.42], Color(0.97, 0.98, 1.0))
	_blob([-0.8, 0.38, -0.35, 0.23, 0.2, -0.03, 0.76, -0.33, 0.94, -0.46, 0.76, -0.28, 0.2, 0.06, -0.35, 0.32, -0.75, 0.42], Color(0.62, 0.72, 0.85))
	_poly([-0.82, 0.3, -1.0, -0.14, -0.84, -0.18, -0.5, 0.14], Color(1.0, 0.8, 0.1))
	_poly([-0.72, 0.33, -0.98, 0.42, -0.9, 0.47, -0.55, 0.35], Color(0.8, 0.87, 0.95))
	_poly([-0.06, 0.08, 0.36, -0.12, 0.28, 0.72, 0.13, 0.76], Color(0.86, 0.91, 0.97))
	_poly([-0.06, 0.08, 0.04, 0.03, 0.2, 0.74, 0.13, 0.76], Color(0.65, 0.75, 0.87))
	_oval(Vector2(0.27, 0.25), Vector2(0.13, 0.055), Color(1.0, 0.8, 0.1), -0.48)
	for i in 13:
		_oval(Vector2(-0.42 + i * 0.085, 0.1 - i * 0.043), Vector2(0.014, 0.019), Color(0.05, 0.2, 0.45))
	_poly([0.74, -0.45, 0.86, -0.505, 0.88, -0.45, 0.78, -0.4], Color(0.05, 0.2, 0.45))


# The painted walls

func _coffee() -> void:
	var c: Color = brand.accent
	_oval(Vector2(0, 0.0), Vector2.ONE * 1.02, brand.box)
	_oval(Vector2(0, 0.62), Vector2(0.72, 0.13), c)
	_oval(Vector2(0, 0.6), Vector2(0.6, 0.08), brand.box)
	draw_arc(Vector2(0.44, 0.12), 0.2, -PI * 0.5, PI * 0.55, 32, c, 0.09)
	_blob([-0.5, -0.12, 0.5, -0.12, 0.47, 0.25, 0.28, 0.56, -0.28, 0.56, -0.47, 0.25], c)
	_oval(Vector2(0, -0.12), Vector2(0.5, 0.1), c)
	_oval(Vector2(0, -0.12), Vector2(0.43, 0.07), Color(0.16, 0.08, 0.05))
	for x: float in [-0.22, 0.0, 0.22]:
		for i in 26:
			var f := i / 26.0
			_oval(Vector2(x + 0.06 * sin(f * 7.0), -0.28 - f * 0.5), Vector2.ONE * (0.035 * sin(PI * (f * 0.9 + 0.08))), c)


func _soap() -> void:
	var c: Color = brand.accent
	for i in 16:
		var a := i * TAU / 16.0
		_poly([0, 0, cos(a) * 1.05, sin(a) * 1.05, cos(a + 0.2) * 1.05, sin(a + 0.2) * 1.05], Color(brand.box, 1.0))
	_oval(Vector2(0, 0), Vector2.ONE * 0.62, brand.top)
	_round(Rect2(-0.72, -0.02, 1.44, 0.62), 0.2, c)
	_round(Rect2(-0.6, 0.08, 1.2, 0.42), 0.14, brand.top)
	_round(Rect2(-0.565, 0.115, 1.13, 0.35), 0.11, c)
	for b: Array in [[-0.5, -0.3, 0.17], [-0.15, -0.45, 0.24], [0.28, -0.28, 0.2], [0.55, -0.52, 0.13], [0.05, -0.8, 0.1], [-0.6, -0.64, 0.08]]:
		draw_arc(Vector2(b[0], b[1]), b[2], 0, TAU, 40, c, 0.035)
		draw_arc(Vector2(b[0], b[1]), b[2] * 0.68, PI * 1.05, PI * 1.45, 12, c, 0.035)


func _paint() -> void:
	var red: Color = brand.accent
	_poly([-0.36, -0.85, 0.36, -0.85, 0.28, -0.6, 0.66, 0.8, -0.66, 0.8, -0.28, -0.6], brand.box)  # a keystone
	_poly([-0.46, -0.05, 0.46, -0.05, 0.42, 0.62, -0.42, 0.62], brand.top)
	_oval(Vector2(0, -0.05), Vector2(0.46, 0.09), red)
	_oval(Vector2(0, 0.62), Vector2(0.42, 0.07), brand.top)
	_blob([-0.46, -0.05, 0.1, 0.02, 0.46, -0.05, 0.42, 0.18, 0.34, 0.2, 0.28, 0.08, 0.12, 0.1, 0.06, 0.4, -0.02, 0.42, -0.08, 0.12, -0.28, 0.1, -0.34, 0.27, -0.42, 0.24], red)
	draw_arc(Vector2(0, -0.02), 0.45, PI * 1.02, PI * 1.98, 40, brand.top, 0.03)


func _moving() -> void:
	var dark: Color = brand.accent
	_rect(Rect2(-1.25, -0.5, 1.6, 0.98), brand.box)
	_rect(Rect2(-1.19, -0.44, 1.48, 0.05), brand.top)
	_oval(Vector2(-0.45, 0.04), Vector2.ONE * 0.33, brand.top)  # the world on the side of the van
	_oval(Vector2(-0.45, 0.04), Vector2.ONE * 0.29, brand.box)
	for k in 3:
		_ring(Vector2(-0.45, 0.04), Vector2(0.29 * [0.35, 0.72, 1.0][k], 0.29), brand.top)
	_rect(Rect2(-0.74, 0.03, 0.58, 0.022), brand.top)
	_blob([0.38, 0.48, 0.38, -0.12, 0.52, -0.2, 0.82, -0.18, 0.96, 0.08, 1.2, 0.14, 1.25, 0.48], dark)
	_poly([0.52, -0.1, 0.78, -0.09, 0.88, 0.1, 0.52, 0.1], brand.top)
	for x: float in [-0.85, 0.0, 0.9]:
		_oval(Vector2(x, 0.52), Vector2.ONE * 0.21, dark)
		_oval(Vector2(x, 0.52), Vector2.ONE * 0.1, brand.top)


func _ring(at: Vector2, r: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 49:
		points.append(at + Vector2.from_angle(i * TAU / 48.0) * r)
	draw_polyline(points, color, 0.02)


func _flour() -> void:
	var gold: Color = brand.accent
	for x: float in [-1.0, 1.0]:  # two ears of wheat around a mill wheel
		for i in 9:
			var f := i / 8.0
			var p := Vector2(x * (0.55 + 0.42 * sin(f * PI * 0.6)), 0.85 - f * 1.55)
			_oval(p + Vector2(x * 0.09, -0.03), Vector2(0.055, 0.13), gold, x * 0.7)
			_oval(p - Vector2(x * 0.07, 0.03), Vector2(0.055, 0.13), gold, -x * 0.35)
	for i in 8:
		var a := i * TAU / 8.0
		_poly([cos(a - 0.09) * 0.2, sin(a - 0.09) * 0.2, cos(a - 0.12) * 0.55, sin(a - 0.12) * 0.55, cos(a + 0.12) * 0.55, sin(a + 0.12) * 0.55, cos(a + 0.09) * 0.2, sin(a + 0.09) * 0.2], brand.box)
	draw_arc(Vector2.ZERO, 0.56, 0, TAU, 64, brand.box, 0.1)
	_oval(Vector2.ZERO, Vector2.ONE * 0.2, brand.box)
	_oval(Vector2.ZERO, Vector2.ONE * 0.09, brand.top)


func _piano() -> void:
	var c: Color = brand.accent
	_poly([-1.0, -0.05, -0.75, -0.95, 0.35, -0.75, 0.95, -0.12], brand.box)
	_poly([-0.86, -0.12, -0.67, -0.82, 0.3, -0.64, 0.8, -0.15], brand.top)
	_blob([-1.02, -0.06, 0.6, -0.06, 1.05, 0.02, 1.06, 0.2, 0.7, 0.26, -1.02, 0.26], c)
	_rect(Rect2(-1.12, 0.14, 0.5, 0.12), brand.box)
	for i in 14:
		_rect(Rect2(-0.6 + i * 0.09, 0.12, 0.075, 0.12), brand.top if i % 7 in [1, 2, 4, 5, 6] else brand.box)
	for x: float in [-0.85, 0.8]:
		_poly([x - 0.07, 0.26, x + 0.07, 0.26, x + 0.04, 0.95, x - 0.04, 0.95], c)
	_poly([-0.09, 0.26, 0.09, 0.26, 0.16, 0.95, -0.16, 0.95], c)
	_rect(Rect2(-0.71, -0.85, 0.02, 0.8), c)
