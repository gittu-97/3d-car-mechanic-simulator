extends BodyModel
## Harrier GT: low rear-wheel drive coupe with twin lamps, spoiler and racing stripes.


func _shape() -> void:
	tail_z = 1.96
	deck_z = 1.42
	pillar_z = 0.98
	roof_front_z = -0.12
	roof_rear_z = 0.66
	roof_y = 1.23
	rail_x = 0.57
	half_width = 0.83
	belt_tail = 0.96
	fabric = Color(0.1, 0.1, 0.11)
	alloy_wheels = true
	painted_bumpers = true
	bright_trim = false


func _headlight(builder: MeshBuilder, side: float) -> void:
	for x: float in [0.43, 0.58]:
		_round_lamp(builder, side * x, 0.635, 0.06)


func _grille(dark: MeshBuilder, _chrome_bars: MeshBuilder) -> void:
	_fascia(dark, -1.0, 0.55, 0.72, -0.7, 0.7, 0.005)


func _build_extras() -> void:
	var white := Surfaces.car_paint(Color(0.85, 0.85, 0.83))
	for data: Array in [[&"hood", cowl_z - 0.01, -1.0], [&"trunk", deck_z + 0.01, 1.0]]:
		var panel := panels[data[0]]
		var stripes := MeshBuilder.new()
		stripes.offset = panel.position
		for side: float in [-1.0, 1.0]:
			stripes.patch(func(u: float, v: float) -> Vector3:
				var p := _lid_place(side * lerpf(0.06, 0.26, u) * -data[2], v * 0.995, data[1], data[2])
				return p + Vector3(0, 0.003, 0), 3, 24)
		stripes.instance(white, panel, "Stripes")
	var trunk := panels[&"trunk"]
	var wing := MeshBuilder.new()
	wing.offset = trunk.position
	wing.rounded(Vector3(0, 1.12, tail_z - 0.06), Vector3(1.38, 0.03, 0.2), 0.014, Basis(Vector3.RIGHT, 0.12))
	for side: float in [-1.0, 1.0]:
		wing.box(Vector3(side * 0.5, 1.04, tail_z - 0.07), Vector3(0.03, 0.16, 0.12))
	wing.instance(_black, trunk, "Spoiler")
	var scoop := MeshBuilder.new()
	var hood := panels[&"hood"]
	scoop.offset = hood.position
	scoop.rounded(Vector3(0, 0.885, -1.15), Vector3(0.34, 0.06, 0.3), 0.025, Basis(Vector3.RIGHT, 0.12))
	scoop.instance(_black, hood, "Scoop")
