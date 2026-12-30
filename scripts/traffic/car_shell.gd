class_name CarShell
extends RefCounted
## Bakes the detailed model of a car into a few meshes, for cars that are only looked at.
## About ten draw calls instead of three hundred. Modelled cars bring such a mesh with them (CarKit).

const DRIVERS := ["male_adult_03", "female_adult_05", "male_adult_08", "male_adult_16"]  ## tools/build_people.gd

enum Part { BODY, PAINT, GLASS, HEAD, TAIL, BRAKE, LEFT, RIGHT }

var mesh: ArrayMesh
var eye := Vector3.ZERO  ## of whoever drives
var wheel: ArrayMesh  ## right-hand side
var surfaces: Dictionary[Part, int] = {}
var size := Vector2(0.8, 1.9)  ## half width, half length
var middle := 0.0  ## z of the body's centre
var glass_material: ShaderMaterial
var modelled := false
static var _cache: Dictionary[StringName, CarShell] = {}
static var _drivers := 0
static var _dark: Dictionary[Part, StandardMaterial3D] = {}
static var _lit: Dictionary[Part, StandardMaterial3D] = {}
static var _pictured: Dictionary[Vector2i, StandardMaterial3D] = {}  ## lamps of modelled cars, by part and state


static func of(id: StringName) -> CarShell:
	if not _cache.has(id):
		_cache[id] = CarShell.new(id)
	return _cache[id]


## Lamp material, shared by all cars.
func lamp(part: Part, on: bool) -> StandardMaterial3D:
	return pictured_lamp(part, on) if modelled else plain_lamp(part, on)


static func pictured_lamp(part: Part, on: bool) -> StandardMaterial3D:
	var key := Vector2i(part, int(on))
	if not _pictured.has(key):
		var glow: Array = {Part.HEAD: [Color(1.0, 0.96, 0.85), 3.0], Part.TAIL: [Color(0.8, 0.02, 0.01), 0.7], Part.BRAKE: [Color(1.0, 0.03, 0.01), 2.0]}.get(part, [Color(1.0, 0.42, 0.02), 1.8])
		_pictured[key] = CarMaterials.lamp(glow[0], glow[1] if on else 0.0)
	return _pictured[key]


static func plain_lamp(part: Part, on: bool) -> StandardMaterial3D:
	if _dark.is_empty():
		for data: Array in [[Part.HEAD, Color(1.0, 0.96, 0.85), 3.0], [Part.TAIL, Color(0.6, 0.015, 0.01), 0.8], [Part.BRAKE, Color(0.9, 0.015, 0.01), 1.8],
				[Part.LEFT, Color(1.0, 0.36, 0.0), 1.8], [Part.RIGHT, Color(1.0, 0.36, 0.0), 1.8]]:
			_dark[data[0]] = MeshBuilder.glow(data[1], 0.0)
			_lit[data[0]] = MeshBuilder.glow(data[1], data[2])
			var off := _dark[data[0]]  # looks like glass, or like a mirror in the headlights
			if data[0] == Part.HEAD:
				off.albedo_color = Color(0.85, 0.86, 0.88)
				off.metallic = 0.9
				off.roughness = 0.16
			else:
				off.clearcoat_enabled = true
			Surfaces.add_bumps(off, &"ribs", 0.7)
	return _lit[part] if on else _dark[part]


func _init(id: StringName) -> void:
	var config := CarCatalog.config(id)
	var model: BodyModel = config.model_script.new() if config.model_script else null
	if model == null or model is SculptedModel:
		_from_kit(CarKit.of(config.kit), config)
		if model:
			model.free()
		return
	model.build(config)
	size = Vector2(model.half_width + 0.05, (model.tail_z - model.nose_z) * 0.5 + 0.1)
	middle = (model.tail_z + model.nose_z) * 0.5
	glass_material = model._glass
	var kinds: Dictionary[Material, Part] = {
		model._paint: Part.PAINT, model._glass: Part.GLASS, model.tail_material: Part.TAIL, model.brake_material: Part.BRAKE,
		model.headlight_materials[0]: Part.HEAD, model.headlight_materials[1]: Part.HEAD,
		model.indicator_materials[0]: Part.LEFT, model.indicator_materials[1]: Part.RIGHT,
	}
	var skip: Array[Node] = [model.steering_wheel]
	skip.append_array(model.wipers)
	skip.append_array(model.hub_nodes)
	skip.append_array(model.wheel_nodes)
	for needle: Node3D in [model.speed_needle, model.rpm_needle, model.fuel_needle, model.temperature_needle]:
		skip.append(needle.get_parent())
	var tools: Dictionary[Part, Array] = {}
	_collect(model, Transform3D.IDENTITY, model, kinds, skip, tools)
	eye = model.eye.origin
	mesh = ArrayMesh.new()
	for part in tools:
		surfaces[part] = mesh.get_surface_count()
		_commit(mesh, tools[part])
		mesh.surface_set_material(surfaces[part], glass_material if part == Part.GLASS else (MeshBuilder.painted(0.6) if part <= Part.PAINT else plain_lamp(part, false)))
	var rolling: Dictionary[Part, Array] = {}
	_collect(model.wheel_nodes[1], Transform3D.IDENTITY, model, {}, [], rolling)
	wheel = ArrayMesh.new()
	_commit(wheel, rolling[Part.BODY])
	wheel.surface_set_material(0, MeshBuilder.painted(0.6))
	mesh = _with_levels(mesh)
	wheel = _with_levels(wheel)
	model.free()


func _from_kit(kit: CarKit, config: VehicleConfig) -> void:
	modelled = true
	mesh = kit.shell
	wheel = kit.wheel
	size = Vector2(config.track_width * 0.5 + 0.15, kit.size.z * 0.5)
	middle = kit.low.z + size.y
	eye = kit.marks[&"steering"].at + Vector3(0, 0.3, 0.41)
	eye.y = minf(eye.y, kit.low.y + kit.size.y - 0.19)
	for i in mesh.get_surface_count():
		var title := mesh.surface_get_name(i)
		if Part.has(title):
			surfaces[Part[title]] = i
			mesh.surface_set_material(i, lamp(Part[title], false))
			continue
		var kind := StringName(title)
		if kind == &"paint":
			surfaces[Part.PAINT] = i
		elif kind == &"glass":
			surfaces[Part.GLASS] = i
			glass_material = CarMaterials.of(kind)
		elif kind in CarMaterials.TRIMS and not kind.begins_with("cabin"):
			surfaces[Part.BODY] = i
		if kind != &"paint":
			mesh.surface_set_material(i, CarMaterials.of(kind))
	for i in wheel.get_surface_count():
		wheel.surface_set_material(i, CarMaterials.of(wheel.surface_get_name(i)))


## Adds simpler versions of the mesh, which the engine picks with distance.
static func _with_levels(full: ArrayMesh) -> ArrayMesh:
	var importer := ImporterMesh.new()
	for i in full.get_surface_count():
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, full.surface_get_arrays(i), [], {}, full.surface_get_material(i))
	importer.generate_lods(60.0, 25.0, [])
	return importer.get_mesh()


## One array set per kind: [vertices, normals, colours, indices].
func _collect(node: Node, at: Transform3D, model: BodyModel, kinds: Dictionary[Material, Part], skip: Array[Node], into: Dictionary[Part, Array]) -> void:
	if node in skip or node is Label3D or node is Interactable or node is Light3D:
		return
	if node is MeshInstance3D and node.mesh:
		var box: AABB = at * node.mesh.get_aabb()
		# Hidden under the closed hood or below the floor
		var bay := box.end.z < model.cowl_z and box.position.z > model.nose_z + 0.02 and box.end.y < 0.88 and box.position.x > -0.72 and box.end.x < 0.72
		for i in node.mesh.get_surface_count():
			var mat: Material = node.mesh.surface_get_material(i)
			var part: Part = kinds.get(mat, Part.BODY)
			var plain := mat as StandardMaterial3D
			if part == Part.GLASS:
				_append(into, part, node.mesh.surface_get_arrays(i), at, Color.WHITE)
				continue
			if plain == null or plain == model.dirt_material or plain == model.rain_material or plain == model.reverse_material:
				continue
			if part == Part.BODY and (bay or plain.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED):
				continue
			_append(into, part, node.mesh.surface_get_arrays(i), at, plain.albedo_color)
	for child in node.get_children():
		var offset: Transform3D = (child as Node3D).transform if child is Node3D else Transform3D.IDENTITY
		_collect(child, at * offset, model, kinds, skip, into)


func _append(into: Dictionary[Part, Array], part: Part, arrays: Array, at: Transform3D, color: Color) -> void:
	if not into.has(part):
		into[part] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
	var target := into[part]
	var verts: PackedVector3Array = target[0]
	var normals: PackedVector3Array = target[1]
	var colors: PackedColorArray = target[2]
	var indices: PackedInt32Array = target[3]
	var base := verts.size()
	verts.append_array(at * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	normals.append_array(_turned(arrays[Mesh.ARRAY_NORMAL], at.basis))
	var own: Variant = arrays[Mesh.ARRAY_COLOR]
	for i in verts.size() - base:
		colors.append(own[i] if own != null else color)
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		indices.append(base + index)
	into[part] = [verts, normals, colors, indices]


static func _turned(normals: PackedVector3Array, basis: Basis) -> PackedVector3Array:
	return Transform3D(basis, Vector3.ZERO) * normals


func _commit(target: ArrayMesh, data: Array) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data[0]
	arrays[Mesh.ARRAY_NORMAL] = data[1]
	arrays[Mesh.ARRAY_COLOR] = data[2]
	arrays[Mesh.ARRAY_INDEX] = data[3]
	target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## A car to look at, standing on the ground: body with paint, and four wheels.
func instance(paint: Color, config: VehicleConfig, driven := true) -> Node3D:
	var holder := Node3D.new()
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = mesh
	body.set_surface_override_material(surfaces[Part.PAINT], paint_material(paint))
	holder.add_child(body)
	if driven:
		var person := MeshInstance3D.new()
		person.name = "Driver"
		_drivers += 1
		person.mesh = load("res://assets/characters/people/driver_%s.res" % DRIVERS[_drivers % DRIVERS.size()])
		person.position = eye
		person.visibility_range_end = 120.0  # nobody is seen behind the glass from there
		holder.add_child(person)
	for i in 4:
		var node := MeshInstance3D.new()
		node.name = "Wheel%d" % i
		node.mesh = wheel
		var side := -1.0 if i % 2 == 0 else 1.0
		node.position = Vector3(side * config.track_width * 0.5, config.wheel_radius, config.front_axle_z if i < 2 else config.rear_axle_z)
		node.rotation.y = PI if side < 0.0 else 0.0
		holder.add_child(node)
	return holder


static func paint_material(paint: Color) -> StandardMaterial3D:
	return Surfaces.car_paint(paint)
