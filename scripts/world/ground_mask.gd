class_name GroundMask
extends RefCounted
## Where the lawn is worn: a picture of the whole map, 1 pixel per metre. 1 = road, path or house, values between are
## trodden earth around doorways, benches and lamps. Its blurred versions tell how near a path is.
## The lawn, the grass on it, and the mist read it (global shader parameter "ground_mask").

static var picture: Image
static var _texture: ImageTexture


static func build(surfaces: SurfaceMap, trodden: Array[Vector3]) -> void:  ## x, z, radius
	picture = surfaces.hard_ground()
	var side := picture.get_width()
	# Trees keep off a wide rectangle around the pond; the lawn goes right up to its stones
	var pond := StreetLife.POND
	var shore := Rect2i(Rect2(pond.get_center() - pond.size * 0.6 + Vector2.ONE * side * 0.5, pond.size * 1.2)).grow(1)
	for y in range(shore.position.y, shore.end.y):
		for x in range(shore.position.x, shore.end.x):
			var p := (Vector2(x + 0.5, y + 0.5) - Vector2.ONE * side * 0.5 - pond.get_center()) / (pond.size * 0.5 + Vector2.ONE * 1.2)
			picture.set_pixel(x, y, Color.WHITE if p.length() < 1.0 else Color.BLACK)
	for spot in trodden:
		var reach := ceili(spot.z)
		var middle := Vector2(spot.x, spot.y) + Vector2.ONE * side * 0.5
		for y in range(maxi(int(middle.y) - reach, 0), mini(int(middle.y) + reach + 1, side)):
			for x in range(maxi(int(middle.x) - reach, 0), mini(int(middle.x) + reach + 1, side)):
				var near := 0.62 * smoothstep(spot.z, spot.z * 0.3, middle.distance_to(Vector2(x + 0.5, y + 0.5)))
				if near > picture.get_pixel(x, y).r:
					picture.set_pixel(x, y, Color(near, near, near))
	picture.generate_mipmaps()
	_texture = ImageTexture.create_from_image(picture)
	RenderingServer.global_shader_parameter_set(&"ground_mask", _texture)


static func at(place: Vector3) -> float:
	var half := picture.get_width() / 2
	var x := int(place.x) + half
	var y := int(place.z) + half
	return picture.get_pixel(x, y).r if Rect2i(0, 0, half * 2, half * 2).has_point(Vector2i(x, y)) else 0.0
