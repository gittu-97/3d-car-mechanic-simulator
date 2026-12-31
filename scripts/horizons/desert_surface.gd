class_name DesertSurface
extends SurfaceMap
## What the wheels roll on in the desert: the road, or sand and gravel.

var map: DesertMap
var shift := 0.0  ## metres along the road at z = 0


func _init(p_map: DesertMap) -> void:
	super(1)
	map = p_map


func kind_at(at: Vector3) -> Kind:
	var s := shift - at.z
	return Kind.ASPHALT if s > -20.0 and absf(at.x - DesertMap.MIDDLE - map.road_x(s)) < DesertMap.ROAD * 0.5 + 0.1 else Kind.GRAVEL
