extends SculptedModel
## Harrier GT with the body of the Tiara GT '83, a low coupe with a big hatch.


func _shape() -> void:
	super()
	glass_on_trunk = true
	bay_place = Transform3D(Basis.from_scale(Vector3(0.96, 0.82, 0.93)), Vector3(0, 0.0, -0.135))
	under_place = Transform3D(Basis.IDENTITY, Vector3(0, -0.055, 0))
	gauges = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-17.5)).scaled(Vector3.ONE * 0.74), Vector3(-0.367, 0.79, -0.588))
	pump_at = Vector3(0, 0.44, 0.7)
	fuel_at = Vector3(0.79, 0.68, 1.62)
