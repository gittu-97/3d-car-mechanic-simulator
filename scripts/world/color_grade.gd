class_name ColorGrade
extends RefCounted
## The look of the film as a colour table: cool shadows, warm lights, a soft shoulder. Worked out, not painted.

const SIDE := 17

static var _film: ImageTexture3D


static func film() -> ImageTexture3D:
	if _film:
		return _film
	var layers: Array[Image] = []
	for b in SIDE:
		var data := PackedByteArray()
		for g in SIDE:
			for r in SIDE:
				var c := graded(Color(r, g, b) / (SIDE - 1.0))
				data.append_array([c.r8, c.g8, c.b8])
		layers.append(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGB8, data))
	_film = ImageTexture3D.new()
	_film.create(Image.FORMAT_RGB8, SIDE, SIDE, SIDE, false, layers)
	return _film


## One colour as it leaves the lab. Black stays black and white stays white.
static func graded(color: Color) -> Color:
	var light := clampf(color.r * 0.3 + color.g * 0.59 + color.b * 0.11, 0.0, 1.0)
	var middle := light * (1.0 - light) * 4.0
	var warm := smoothstep(0.25, 0.85, light)
	var shift := Vector3(-0.006, 0.0, 0.009).lerp(Vector3(0.02, 0.006, -0.018), warm) * middle
	var result := Vector3(color.r, color.g, color.b)
	for i in 3:
		result[i] = lerpf(result[i], smoothstep(0.0, 1.0, result[i]), 0.16 * smoothstep(0.0, 0.5, light)) + shift[i]
	return Color(clampf(result.x, 0, 1), clampf(result.y, 0, 1), clampf(result.z, 0, 1))
