class_name CharacterRig
extends Node3D
## Loads a rigged humanoid model and hides its peculiarities: bone names, bone axes, scale,
## facing direction and rest pose. Everything else works with Humanoid bones only.
##
## The model is the first .glb, .gltf, .fbx, .tscn or .scn in res://assets/characters/player/.
## Without one, the mechanic is used (tools/build_people.gd).

const FOLDER := "res://assets/characters/player/"
const FALLBACK := "res://assets/characters/mechanic/mechanic.scn"
const LOWEST := 1.75
const HIGHEST := 1.85
const HEIGHT := 1.8
const NEEDED: Array[StringName] = [&"Hips", &"Spine", &"Head", &"LeftUpperArm", &"LeftLowerArm", &"LeftHand", &"RightUpperArm", &"RightLowerArm", &"RightHand",
		&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"RightUpperLeg", &"RightLowerLeg", &"RightFoot"]
## Limbs that are straightened when a model does not rest in T-pose: bone -> next bone
const STRAIGHTENED := {"UpperArm": "LowerArm", "LowerArm": "Hand", "Hand": "MiddleProximal", "UpperLeg": "LowerLeg", "LowerLeg": "Foot",
		"IndexProximal": "IndexIntermediate", "MiddleProximal": "MiddleIntermediate", "RingProximal": "RingIntermediate", "LittleProximal": "LittleIntermediate"}

signal posed  ## the skeleton has its final pose of this frame, hands included

const TEXTURE_LIMIT := 2048  ## pixels; larger pictures of a model are scaled down

var path := ""
var model: Node3D
var skeleton: Skeleton3D
var bones: Dictionary[StringName, int] = {}  ## Humanoid name -> index in the skeleton
var meshes: Array[MeshInstance3D] = []
var original_height := 0.0
var height := 0.0
var leg_ratio := 1.0
var problem := ""  ## why a model could not be used
var arms: ArmIK
var palms: Dictionary[StringName, Transform3D] = {}  ## final grip points in world space
var shrunk := 0  ## textures that were larger than TEXTURE_LIMIT
var _stance: Array[Basis] = []  ## rotation of each bone in T-pose, in body space
var _to_body := Transform3D.IDENTITY  ## skeleton space -> this node
var _humanoid_of: Dictionary[int, StringName] = {}


static func model_path() -> String:
	for file in ResourceLoader.list_directory(FOLDER):
		if file.get_extension().to_lower() in ["glb", "gltf", "fbx", "tscn", "scn"]:
			return FOLDER + file
	return FALLBACK


## Returns false when the file holds no usable humanoid; `problem` says why.
func load_model(from := "") -> bool:
	path = from if from != "" else model_path()
	if _try(path):
		return true
	push_warning("Character %s cannot be used: %s" % [path, problem])
	if path != FALLBACK:
		path = FALLBACK
		var reason := problem
		_try(path)
		problem = reason
	return false


func _try(file: String) -> bool:
	if model:
		model.free()
		model = null
	bones.clear()
	meshes.clear()
	_stance.clear()
	_humanoid_of.clear()
	problem = ""
	var scene := load(file) as PackedScene
	if scene == null:
		problem = "it is not a 3D scene"
		return false
	model = scene.instantiate()
	model.name = "Model"
	add_child(model)
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		problem = "it has no skeleton"
		return false
	skeleton = found[0]
	for node in found:  # some files carry a second skeleton for hair or clothes
		if (node as Skeleton3D).get_bone_count() > skeleton.get_bone_count():
			skeleton = node
	for i in skeleton.get_bone_count():
		var id := Humanoid.recognise(skeleton.get_bone_name(i))
		if id != &"" and not bones.has(id):
			bones[id] = i
			_humanoid_of[i] = id
	# The importer adds a number to a bone that is called the same as a mesh, e.g. "Head"
	for i in skeleton.get_bone_count():
		var id := Humanoid.recognise(skeleton.get_bone_name(i).rstrip("0123456789").trim_suffix("_"))
		if id != &"" and not bones.has(id) and not _humanoid_of.has(i):
			bones[id] = i
			_humanoid_of[i] = id
	var missing := NEEDED.filter(func(id: StringName) -> bool: return not bones.has(id))
	if not missing.is_empty():
		problem = "these bones were not found: %s" % ", ".join(missing)
		return false
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		meshes.append(node)
	_fit()
	_find_stance()
	_limit_textures()
	arms = ArmIK.new()
	arms.name = "ArmIK"
	arms.rig = self
	skeleton.add_child(arms)
	skeleton.skeleton_updated.connect(_on_posed)
	return true


func _on_posed() -> void:
	for side: StringName in Humanoid.SIDES:
		var turn := bone_turn(side + "Hand")
		var offset := Humanoid.PALM * Vector3(Humanoid.SIDES[side], 1, 1)
		palms[side] = Transform3D(turn, bone_position(side + "Hand") + turn * offset)
	posed.emit()


## Some models come with 4K and 8K pictures, which only cost memory at this size on screen.
func _limit_textures() -> void:
	shrunk = 0
	var done: Dictionary[Texture2D, Texture2D] = {}
	for mesh in meshes:
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(i) as BaseMaterial3D
			if material == null:
				continue
			Surfaces.skin(material)
			for slot in BaseMaterial3D.TEXTURE_MAX:
				var texture := material.get_texture(slot)
				if texture == null or maxi(texture.get_width(), texture.get_height()) <= TEXTURE_LIMIT:
					continue
				if not done.has(texture):
					var image := texture.get_image()
					if image.is_compressed():
						image.decompress()
					var factor := float(TEXTURE_LIMIT) / maxi(image.get_width(), image.get_height())
					image.resize(maxi(1, int(image.get_width() * factor)), maxi(1, int(image.get_height() * factor)), Image.INTERPOLATE_LANCZOS)
					image.generate_mipmaps()
					done[texture] = ImageTexture.create_from_image(image)
				material.set_texture(slot, done[texture])
	shrunk = done.size()


func _place_of(id: StringName) -> Vector3:
	return _to_body * skeleton.get_bone_global_rest(bones[id]).origin


## Turns the model towards -Z, scales it to a human size and puts its feet on the ground.
func _fit() -> void:
	_to_body = _relative(skeleton)
	var left := _place_of(&"LeftUpperArm") - _place_of(&"RightUpperArm")
	var up := _place_of(&"Head") - _place_of(&"Hips")
	var forward := (left.cross(up) * Vector3(1, 0, 1)).normalized()  # a person looks that way
	model.transform = Transform3D(Basis(Vector3.UP, forward.signed_angle_to(Vector3.FORWARD, Vector3.UP)), Vector3.ZERO) * model.transform
	var box := _bounds()
	original_height = box.size.y
	var factor := 1.0 if original_height >= LOWEST and original_height <= HIGHEST else HEIGHT / original_height
	model.transform = Transform3D(Basis.from_scale(Vector3.ONE * factor), Vector3.ZERO) * model.transform
	box = _bounds()
	height = box.size.y
	_to_body = _relative(skeleton)
	var middle := _place_of(&"Hips")
	model.position -= Vector3(middle.x, box.position.y, middle.z)
	_to_body = _relative(skeleton)
	leg_ratio = _place_of(&"Hips").y / Humanoid.at[&"Hips"].y


func _relative(node: Node3D) -> Transform3D:
	var result := node.transform
	var above := node.get_parent()
	while above != self:
		if above is Node3D:
			result = (above as Node3D).transform * result
		above = above.get_parent()
	return result


## Box around the skin in rest pose. Skinned vertices ignore the transform of their node.
func _bounds() -> AABB:
	var result := AABB()
	if meshes.is_empty():  # a file with nothing but motions
		var foot := _place_of(&"LeftFoot")
		return AABB(foot - Vector3(0, foot.y - _place_of(&"LeftToes").y if bones.has(&"LeftToes") else 0.0, 0), Vector3(0.4, (_place_of(&"Head").y - foot.y) * 1.17, 0.4))
	var to_body := _relative(skeleton)
	for mesh in meshes:
		var place := _relative(mesh)
		if mesh.skin and mesh.skin.get_bind_count() > 0:
			place = to_body * skeleton.get_bone_global_rest(bind_bone(mesh.skin, 0)) * mesh.skin.get_bind_pose(0)
		var box := place * mesh.mesh.get_aabb()
		result = box if result.size == Vector3.ZERO else result.merge(box)
	return result


func bind_bone(skin: Skin, bind: int) -> int:
	var by_name := skin.get_bind_name(bind)
	return skeleton.find_bone(by_name) if by_name != &"" else skin.get_bind_bone(bind)


func _find_stance() -> void:
	var fixes: Array[Basis] = []
	for i in skeleton.get_bone_count():
		var above := skeleton.get_bone_parent(i)
		var fix := fixes[above] if above >= 0 else Basis.IDENTITY
		var id: StringName = _humanoid_of.get(i, &"")
		var plain := String(id).trim_prefix("Left").trim_prefix("Right")
		if STRAIGHTENED.has(plain):
			var next := StringName(String(id).trim_suffix(plain) + STRAIGHTENED[plain])
			if bones.has(next):
				fix = Humanoid.turn(fix * (_place_of(next) - _place_of(id)), Humanoid.at[next] - Humanoid.at[id]) * fix
		fixes.append(fix)
		_stance.append(fix * (_to_body.basis * skeleton.get_bone_global_rest(i).basis).orthonormalized())


# --- Translating poses ------------------------------------------------------

## Local rotation for every bone of the model that takes part in the pose.
func local_rotations(turns: Dictionary[StringName, Basis]) -> Dictionary[int, Quaternion]:
	var result: Dictionary[int, Quaternion] = {}
	var now: Array[Basis] = []
	var root := _to_body.basis.orthonormalized()
	for i in skeleton.get_bone_count():
		var above := skeleton.get_bone_parent(i)
		var base := now[above] if above >= 0 else root
		var id: StringName = _humanoid_of.get(i, &"")
		if turns.has(id):
			var full := turns[id] * _stance[i]
			now.append(full)
			result[i] = Quaternion((base.inverse() * full).orthonormalized())
		else:
			now.append(base * Basis(skeleton.get_bone_rest(i).basis.get_rotation_quaternion()))
	return result


## Position of the hips bone relative to its parent for a Humanoid hips position.
func local_hips(hips: Vector3) -> Vector3:
	var i := bones[&"Hips"]
	var goal := _place_of(&"Hips") + (hips - Humanoid.at[&"Hips"]) * leg_ratio
	var above := skeleton.get_bone_parent(i)
	var base := _to_body * (skeleton.get_bone_global_rest(above) if above >= 0 else Transform3D.IDENTITY)
	return base.affine_inverse() * goal


func apply(pose: BodyPose) -> void:
	var rotations := local_rotations(pose.turns)
	for i in rotations:
		skeleton.set_bone_pose_rotation(i, rotations[i])
	skeleton.set_bone_pose_position(bones[&"Hips"], local_hips(pose.hips))


## Where a bone is right now, in world space.
func bone_position(id: StringName) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bones[id]).origin


## Where a bone is when nothing moves it, in world space.
func bone_rest(id: StringName) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_rest(bones[id]).origin


## How a bone is turned away from its T-pose right now, in world space.
func bone_turn(id: StringName) -> Basis:
	var i := bones[id]
	return (skeleton.global_basis * skeleton.get_bone_global_pose(i).basis).orthonormalized() * _stance[i].inverse()


## The opposite: rotation of the bone in skeleton space for a turn in world space.
func bone_basis(id: StringName, turn: Basis) -> Basis:
	return skeleton.global_basis.orthonormalized().inverse() * turn * _stance[bones[id]]


func set_shadow_only(value: bool) -> void:
	for mesh in meshes:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if value else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mesh.lod_bias = 0.1 if value else 1.0  # a shadow does not need every fold
