extends BodyModel
## Finch 900: short city hatchback with a steep tail, round lamps and a cream roof.


func _shape() -> void:
	tail_z = 1.62
	deck_z = 1.34
	pillar_z = 1.02
	roof_rear_z = 1.08
	roof_y = 1.38
	half_width = 0.78
	belt_tail = 0.91
	fabric = Color(0.35, 0.3, 0.2)


func _headlight(builder: MeshBuilder, side: float) -> void:
	_round_lamp(builder, side * 0.48, 0.635, 0.085)


func _grille(dark: MeshBuilder, chrome: MeshBuilder) -> void:
	_fascia(dark, -1.0, 0.59, 0.67, -0.3, 0.3, 0.006)
	_fascia(chrome, -1.0, 0.67, 0.68, -0.31, 0.31, 0.012)
	_fascia(chrome, -1.0, 0.58, 0.59, -0.31, 0.31, 0.012)


func _build_extras() -> void:
	var roof := MeshBuilder.new()
	roof.patch(func(u: float, v: float) -> Vector3:
		var t := u * 2.0 - 1.0
		var s := v * 2.0 - 1.0
		return Vector3(t * rail_x, roof_y + 0.004 + 0.012 * (1.0 - pow(absf(t), 4.0)) + 0.04 * (1.0 - t * t) * (1.0 - 0.4 * s * s), lerpf(roof_front_z, roof_rear_z, v)), 26, 18)
	roof.instance(Surfaces.car_paint(Color(0.82, 0.79, 0.7)), self, "CreamRoof")
