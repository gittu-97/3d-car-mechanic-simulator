extends SculptedModel
## Finch 900 with the body of the Milano '95, a small three-door hatchback.


func _shape() -> void:
	super()
	glass_on_trunk = true
	plate_on_trunk = true
	trunk_swing = Vector3(deg_to_rad(-80), 0, 0)
	bay_place = Transform3D(Basis.from_scale(Vector3(0.95, 0.8, 0.88)), Vector3(0, 0.0, -0.3))
	gauges = Transform3D(Basis.from_scale(Vector3.ONE * 0.8), Vector3(-0.32, 0.89, -0.572))
	pump_at = Vector3(0, 0.14, 0.32)
	fuel_at = Vector3(0.79, 0.72, 1.2)
