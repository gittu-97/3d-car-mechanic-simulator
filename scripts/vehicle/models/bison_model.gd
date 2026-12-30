extends BodyModel
## Bison 4x4: tall estate car with a long roof, roof rack, bull bar and black cladding.


func _shape() -> void:
	sill_y = 0.28
	tail_z = 2.0
	deck_z = 1.76
	pillar_z = 1.6
	roof_rear_z = 1.56
	roof_y = 1.45
	rail_x = 0.63
	half_width = 0.84
	belt_tail = 0.94
	fabric = Color(0.16, 0.18, 0.2)
	alloy_wheels = true


func _headlight(builder: MeshBuilder, side: float) -> void:
	_lamp(builder, -1.0, 0.54, 0.73, side * 0.39, side * 0.6)


func _grille(dark: MeshBuilder, chrome: MeshBuilder) -> void:
	_fascia(dark, -1.0, 0.53, 0.74, -0.37, 0.37, 0.006)
	for i in 7:
		var x := -0.3 + i * 0.1
		_fascia(chrome, -1.0, 0.545, 0.725, x - 0.012, x + 0.012, 0.014)


func _build_extras() -> void:
	var rack := MeshBuilder.new()
	for side: float in [-1.0, 1.0]:
		rack.tube(PackedVector3Array([Vector3(side * 0.5, roof_y + 0.12, roof_front_z + 0.2), Vector3(side * 0.5, roof_y + 0.12, roof_rear_z - 0.1)]), 0.014)
		for z: float in [roof_front_z + 0.25, 0.7, roof_rear_z - 0.15]:
			rack.tube(PackedVector3Array([Vector3(side * 0.5, roof_y + 0.01, z), Vector3(side * 0.5, roof_y + 0.12, z)]), 0.012)
	for i in 6:
		var z := lerpf(roof_front_z + 0.25, roof_rear_z - 0.15, i / 5.0)
		rack.tube(PackedVector3Array([Vector3(-0.5, roof_y + 0.12, z), Vector3(0.5, roof_y + 0.12, z)]), 0.01)
	rack.instance(_black, self, "RoofRack")
	# The bar belongs to the front bumper and leaves with it
	var bar := MeshBuilder.new()
	var z := nose_z - 0.17
	bar.tube(PackedVector3Array([Vector3(-0.34, 0.36, z), Vector3(-0.32, 0.74, z), Vector3(-0.24, 0.79, z), Vector3(0.24, 0.79, z), Vector3(0.32, 0.74, z), Vector3(0.34, 0.36, z)]), 0.022, 10)
	bar.tube(PackedVector3Array([Vector3(-0.33, 0.52, z), Vector3(0.33, 0.52, z)]), 0.016)
	part_nodes[&"front_bumper"].append(bar.instance(_steel, self, "BullBar"))


## Wider arch trims.
func _build_sides() -> void:
	super()
	var cladding := MeshBuilder.new()
	for side: float in [-1.0, 1.0]:
		for axle: float in [_config.front_axle_z, _config.rear_axle_z]:
			cladding.patch(func(u: float, v: float) -> Vector3:
				var angle := lerpf(-0.05, PI + 0.05, u)
				var r := arch_radius + 0.045 * v
				var y := wheel_y + sin(angle) * r
				var at: float = axle + cos(angle) * r
				return Vector3(side * (_side_x(y, at) + 0.014), y, at), 24, 1)
	cladding.instance(_black, self, "Cladding")
