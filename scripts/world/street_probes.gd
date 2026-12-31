class_name StreetProbes
extends Node3D
## Pictures of the surroundings for paint and glass: without them a car would mirror open sky in the middle of a
## street. Each ReflectionProbe is drawn once and again when the light has changed, one after the other. The ground
## takes no part; it has the better mirror of PlanarMirror. High graphics only.

const HEIGHT := 60.0
const STALE := 0.4  ## hours after which a picture is out of date

var climate: Climate
var probes: Array[ReflectionProbe] = []
var drawn: Array[Vector3] = []  ## of every probe: hour, clouds, wetness at its last picture
var renewed := 0
var _wait := 1.0


func _ready() -> void:
	# The crossing first, then pieces of the streets next to it. Middle, length along x, along z
	for data: Array in [[Vector2(40, 0), 34.0, 34.0], [Vector2(-1, 0), 48.0, 21.0], [Vector2(-52, 0), 54.0, 21.0], [Vector2(-107, 0), 56.0, 21.0], [Vector2(88, 0), 62.0, 21.0], [Vector2(147, 0), 56.0, 21.0],
			[Vector2(40, 46), 21.0, 58.0], [Vector2(40, 112), 21.0, 74.0], [Vector2(40, -46), 21.0, 58.0], [Vector2(170, -46), 21.0, 74.0]]:
		var probe := ReflectionProbe.new()
		probe.position = Vector3(data[0].x, HEIGHT * 0.5 - 1.0, data[0].y)
		probe.size = Vector3(data[1], HEIGHT, data[2])
		probe.origin_offset = Vector3(0, 3.5 - probe.position.y, 0)
		probe.box_projection = true
		probe.blend_distance = 3.0
		probe.max_distance = 220.0
		probe.mesh_lod_threshold = 6.0
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED  # the light of the sky stays as it is
		probe.cull_mask = 1 | PlanarMirror.GROUND_LAYER | Climate.SUN_LAYER
		probe.reflection_mask = 1
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		add_child(probe)
		probes.append(probe)
		drawn.append(Vector3(-99, 0, 0))
	Settings.changed.connect(_apply_graphics)
	_apply_graphics()


func _apply_graphics() -> void:
	visible = Settings.graphics == Settings.Graphics.HIGH


func _now() -> Vector3:
	return Vector3(climate.hours, climate.clouds, SurfaceMap.wetness)


func _process(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0 or not visible:
		return
	_wait = 0.7
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	# The nearest one that is out of date
	var best := -1
	var least := 150.0
	for i in probes.size():
		var past := (_now() - drawn[i]).abs()
		var away := probes[i].global_position.distance_to(camera.global_position)
		if (minf(past.x, 24.0 - past.x) > STALE or past.y > 0.15 or past.z > 0.25) and away < least:
			best = i
			least = away
	if best >= 0:
		renew(best)


## Has a probe drawn anew; the engine does one side per frame.
func renew(i: int) -> void:
	drawn[i] = _now()
	renewed += 1
	probes[i].position.y += 0.002 if renewed % 2 == 0 else -0.002  # moving it is what makes the engine draw it again
