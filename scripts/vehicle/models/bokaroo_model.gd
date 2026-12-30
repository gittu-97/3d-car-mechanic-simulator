extends SculptedModel
## Bison 4x4 with the body of the Bokaroo '67, an off-roader with a back door.


func _shape() -> void:
	super()
	glass_on_trunk = true
	trunk_hinge_side = -1.0
	trunk_swing = Vector3(0, deg_to_rad(-95), 0)
	bay_half = 0.6
	bay_place = Transform3D(Basis.IDENTITY, Vector3(0, 0.32, 0))
	under_place = Transform3D(Basis.IDENTITY, Vector3(0, 0.25, 0))
	gauges = Transform3D(Basis.from_scale(Vector3.ONE * 0.88), Vector3(-0.406, 1.229, -0.343))
	dial_places = [0.079, 0.264, 0.34]
	small_dials_down = 0.017  # inside the modelled rings
	cluster_plate = false
	pump_at = Vector3(0, 0.45, -0.1)
	plates = {true: Vector3(0, 0.665, -2.095), false: Vector3(0, 0.67, 2.3)}
	fuel_at = Vector3(0.79, 0.98, 1.5)
