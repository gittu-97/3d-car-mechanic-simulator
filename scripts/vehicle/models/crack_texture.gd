class_name CrackTexture
extends RefCounted
## Generated overlays for damaged and dirty glass, created once and shared.

const SIZE := 256
static var _cracks: StandardMaterial3D
static var _dirt: ImageTexture
static var _drops: ImageTexture


static func material() -> StandardMaterial3D:
	if _cracks:
		return _cracks
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for impact: Vector2 in [Vector2(0.32, 0.42), Vector2(0.74, 0.62)]:
		for ray in 13:
			var at := impact * SIZE
			var angle := ray * TAU / 13.0 + rng.randf_range(-0.2, 0.2)
			for step in rng.randi_range(40, 130):
				angle += rng.randf_range(-0.12, 0.12)
				at += Vector2.from_angle(angle)
				_dot(image, at, 0.8)
		for ring: float in [9.0, 20.0]:
			for i in 90:
				if i % 15 < 11:
					_dot(image, impact * SIZE + Vector2.from_angle(i * TAU / 90.0) * ring, 0.6)
	image.generate_mipmaps()
	_cracks = StandardMaterial3D.new()
	_cracks.albedo_texture = ImageTexture.create_from_image(image)
	_cracks.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cracks.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cracks.roughness = 0.4
	return _cracks


static func dirt() -> ImageTexture:
	if _dirt:
		return _dirt
	var noise := FastNoiseLite.new()
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var amount := clampf(0.55 + noise.get_noise_2d(x, y) * 0.9, 0.1, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, amount))
	_dirt = ImageTexture.create_from_image(image)
	return _dirt


static func _dot(image: Image, at: Vector2, alpha: float) -> void:
	var p := Vector2i(at)
	if Rect2i(0, 0, SIZE, SIZE).has_point(p):
		image.set_pixelv(p, Color(0.95, 0.97, 1.0, alpha))


## Rain drops with a bright rim.
static func drops() -> ImageTexture:
	if _drops:
		return _drops
	var image := Image.create_empty(SIZE * 2, SIZE * 2, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0.05))
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for i in 1100:
		var center := Vector2(rng.randf_range(6, SIZE * 2 - 7), rng.randf_range(6, SIZE * 2 - 7))
		var radius := rng.randf_range(1.2, 4.2)
		for y in range(-5, 6):
			for x in range(-5, 6):
				var d := Vector2(x, y).length() / radius
				if d < 1.0:
					var tone := lerpf(0.55, 1.0, d) if y < 0 else 1.0
					image.set_pixel(int(center.x) + x, int(center.y) + y, Color(tone, tone, tone, 0.3 + 0.6 * d * d))
	image.generate_mipmaps()
	_drops = ImageTexture.create_from_image(image)
	return _drops
