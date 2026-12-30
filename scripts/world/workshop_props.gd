class_name WorkshopProps
extends RefCounted
## Materials, beams and light shared by the garage and the shops. For furnishing see Props.


## Painted material with the surface of sheet metal, for objects of many colours.
static func painted(surface: StringName, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var mat := Surfaces.make(surface, Color.WHITE, false, metallic, roughness)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	return mat


## Steel beams under a ceiling, along X.
static func beams(b: MeshBuilder, width: float, top: float, places: Array[float]) -> void:
	b.tinted(Color(0.3, 0.32, 0.34))
	for z in places:
		b.box(Vector3(0, top - 0.008, z), Vector3(width, 0.016, 0.13))
		b.box(Vector3(0, top - 0.1, z), Vector3(width, 0.17, 0.014))
		b.box(Vector3(0, top - 0.192, z), Vector3(width, 0.016, 0.13))


## Makes a closed room dark where no lamp shines, and lets polished things mirror it.
static func room_light(parent: Node3D, center: Vector3, size: Vector3, ambient := 0.55) -> void:
	var probe := ReflectionProbe.new()
	probe.position = center
	probe.size = size
	probe.interior = true
	probe.box_projection = true
	probe.blend_distance = 0.3
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.92, 0.94, 1.0)
	probe.ambient_color_energy = ambient
	parent.add_child(probe)
