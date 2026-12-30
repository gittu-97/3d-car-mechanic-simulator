class_name HouseModels
extends RefCounted
## The house models in res://assets/houses/ (.glb, .gltf, .fbx or .tscn), used in turn for the
## plots of the town. A model stands with its front towards +Z and in metres; it is moved so that
## its middle is on the plot. Without any file the town builds its simple houses.
##
## Optional names inside a model:
##  node "Details..."      only drawn nearby
##  node "...-convcolonly" collision shape (Godot's importer); without one the model gets a box
##  material "Stucco"      painted in the colours of COLORS
##  material "Window..."   glows at night, in three groups that differ from house to house

const FOLDER := "res://assets/houses/"
const DETAIL_RANGE := 75.0
const COLORS: Array[Color] = [Color(0.86, 0.55, 0.45), Color(0.84, 0.8, 0.7), Color(0.42, 0.66, 0.62), Color(0.88, 0.7, 0.4),
		Color(0.82, 0.8, 0.78), Color(0.55, 0.66, 0.78), Color(0.85, 0.6, 0.62)]


class Model:
	var scene: PackedScene
	var bounds := AABB()  ## without plants and other parts called "Palms..." or "Details..."
	var has_collision := false


var models: Array[Model] = []
var glow: Array[StandardMaterial3D] = []  ## window materials that light up; every third stays dark
var _painted: Dictionary[String, Material] = {}


func _init() -> void:
	for file in ResourceLoader.list_directory(FOLDER):
		if file.get_extension().to_lower() not in ["glb", "gltf", "fbx", "tscn"]:
			continue
		var model := Model.new()
		model.scene = load(FOLDER + file) as PackedScene
		if model.scene == null:
			push_warning("House %s cannot be used: it is not a 3D scene" % file)
			continue
		var root := model.scene.instantiate() as Node3D
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false) if root else []:
			if not String(mesh.name).begins_with("Palms") and not String(mesh.name).begins_with("Details"):
				var box := _place_in(mesh, root) * mesh.get_aabb()
				model.bounds = box if model.bounds.size == Vector3.ZERO else model.bounds.merge(box)
		if model.bounds.size == Vector3.ZERO:
			push_warning("House %s cannot be used: it has no meshes" % file)
		else:
			model.has_collision = not root.find_children("*", "CollisionShape3D", true, false).is_empty()
			models.append(model)
		if root:
			root.free()


static func _place_in(node: Node3D, root: Node3D) -> Transform3D:
	var place := Transform3D.IDENTITY
	var step: Node = node
	while step != root:
		place = (step as Node3D).transform * place
		step = step.get_parent()
	return place


## Builds house number `index` at a plot. `facing` is +1 when the front looks towards +Z; `side`
## +1 or -1 mirrors the house, so that neighbours differ.
func build(index: int, at: Vector3, facing: float, side: float) -> Node3D:
	var model := models[index % models.size()]
	var house := model.scene.instantiate() as Node3D
	var mirror := Basis.from_scale(Vector3(side, 1, facing))
	for mesh: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
		if String(mesh.name).begins_with("Details"):
			mesh.visibility_range_end = DETAIL_RANGE
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mesh.mesh.get_surface_count():
			var material := _material(mesh.mesh.surface_get_material(i), index)
			if material:
				mesh.set_surface_override_material(i, material)
	for body: StaticBody3D in house.find_children("*", "StaticBody3D", true, false):
		_make_solid(body, mirror)
	if not model.has_collision:
		var body := StaticBody3D.new()
		var node := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = model.bounds.size
		node.shape = shape
		node.position = model.bounds.get_center()
		body.add_child(node)
		house.add_child(body)
		_make_solid(body, mirror)
	var center := model.bounds.get_center()
	house.transform = Transform3D(mirror, at - mirror * Vector3(center.x, 0, center.z)) * house.transform
	house.name = "House%d" % index
	house.add_to_group(&"houses")
	return house


## Physics bodies cannot be mirrored, so their shapes are mirrored instead.
func _make_solid(body: StaticBody3D, mirror: Basis) -> void:
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.set_meta(&"surface", SurfaceMap.Kind.CONCRETE)
	for node: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
		if node.shape is ConvexPolygonShape3D:
			var shape := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for point in (node.shape as ConvexPolygonShape3D).points:
				points.append(mirror * (node.transform * point))
			shape.points = points
			node.shape = shape
			node.transform = Transform3D.IDENTITY
		else:
			node.position = mirror * node.position
	body.transform = Transform3D(mirror, Vector3.ZERO)  # undoes the mirroring of the house


func _material(original: Material, index: int) -> Material:
	var standard := original as StandardMaterial3D
	if standard == null:
		return null
	var name := standard.resource_name
	var kind := 0
	if name.begins_with("Stucco"):
		kind = index % COLORS.size()
	elif name.begins_with("Window"):
		kind = (index + name.unicode_at(name.length() - 1)) % 3
	elif name.begins_with("Roof"):
		kind = 0
	else:
		return null
	var key := "%d %s %d" % [standard.get_rid().get_id(), name, kind]
	if not _painted.has(key):
		var copy := standard.duplicate() as StandardMaterial3D
		if name.begins_with("Stucco"):
			copy.albedo_color = COLORS[kind]
			_use_photo(copy, "plaster", 2.0)
		elif name.begins_with("Roof"):
			_use_photo(copy, "rooftiles", 1.76)
		else:
			copy.emission_enabled = true
			copy.emission_energy_multiplier = 0.0
			if copy.emission_texture == null:
				copy.emission = Color(1.0, 0.76, 0.42)
			if kind > 0:
				glow.append(copy)
		_painted[key] = copy
	return _painted[key]


## Puts a photographed surface on a material whose own picture covers `size` metres.
func _use_photo(material: StandardMaterial3D, surface: String, size: float) -> void:
	material.albedo_texture = Surfaces.picture(surface)
	material.normal_enabled = true
	material.normal_texture = Surfaces.picture(surface + "_n")
	material.roughness_texture = Surfaces.picture(surface + "_r")
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	material.uv1_scale = Vector3.ONE * size / Surfaces.SCALE[surface]


## One of the materials by name, or null. The world uses "Pavers" for paths and driveways.
func material_named(wanted: String) -> StandardMaterial3D:
	for model in models:
		var root := model.scene.instantiate()
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			for i in mesh.mesh.get_surface_count():
				var material := mesh.mesh.surface_get_material(i) as StandardMaterial3D
				if material and material.resource_name == wanted:
					root.free()
					return material
		root.free()
	return null
