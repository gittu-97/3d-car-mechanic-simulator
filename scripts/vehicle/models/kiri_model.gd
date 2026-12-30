extends SculptedModel
## Marlin 1300 with the body of the Kiri '86, a four-door saloon. The rear doors stay shut.


func _shape() -> void:
	super()
	bay_place = Transform3D(Basis.from_scale(Vector3(1, 0.9, 1)), Vector3(0, 0.0, -0.03))
	gauges = Transform3D(Basis.from_scale(Vector3.ONE * 0.9), Vector3(-0.331, 0.833, -0.538))
	pump_at = Vector3(0, 0.25, 0.12)
