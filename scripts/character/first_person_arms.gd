class_name FirstPersonArms
extends Node3D
## The arms the player sees in first person: the same model as the body, cut down to its arms,
## on a skeleton of its own. On foot they hang below the camera, in a car they sit where the
## body sits. ToolController moves the hands.

const ARM_BONES := ["UpperArm", "LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little"]
const DEPTH := 0.35  ## drawn this much closer, so that walls never cut through hands

var player: Player
var rig: CharacterRig
var triangles := 0
var _materials: Array[BaseMaterial3D] = []
var _eye := Vector3.ZERO  ## of the model, relative to its feet
var _sway := Vector3.ZERO
var _seated := false
var stretch := Vector3.ZERO  ## world space; brings the arms closer to work that is far away


func setup(owner_player: Player) -> void:
	player = owner_player
	rig = $Rig
	top_level = true
	rig.load_model(player.body.path)
	for mesh in rig.meshes.duplicate():
		if not _cut(mesh):
			rig.meshes.erase(mesh)
			mesh.queue_free()
	for mesh in rig.meshes:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.apply(BodyPose.new().solve())
	_eye = Vector3(0, 1.695, -0.087) * rig.height / 1.82


## Keeps the triangles that hang on arm bones. Returns false when there are none.
func _cut(instance: MeshInstance3D) -> bool:
	var skin := instance.skin
	if skin == null:
		return false
	var is_arm := PackedByteArray()
	for bind in skin.get_bind_count():
		is_arm.append(int(_belongs_to_arm(rig.bind_bone(skin, bind))))
	var result := ArrayMesh.new()
	for surface in instance.mesh.get_surface_count():
		var arrays := instance.mesh.surface_get_arrays(surface)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var count: int = arrays[Mesh.ARRAY_VERTEX].size()
		var per := weights.size() / count
		var keep := PackedByteArray()
		keep.resize(count)
		for i in count:
			var share := 0.0
			for k in range(i * per, (i + 1) * per):
				if is_arm[bones[k]]:
					share += weights[k]
			keep[i] = int(share > 0.6)
		if keep.count(1) == 0:
			continue
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(count))
		var new_index := PackedInt32Array()
		new_index.resize(count)
		new_index.fill(-1)
		var chosen := PackedInt32Array()
		var kept := PackedInt32Array()
		for i in range(0, indices.size(), 3):
			if keep[indices[i]] and keep[indices[i + 1]] and keep[indices[i + 2]]:
				for k in 3:
					var vertex := indices[i + k]
					if new_index[vertex] < 0:
						new_index[vertex] = chosen.size()
						chosen.append(vertex)
					kept.append(new_index[vertex])
		if kept.is_empty():
			continue
		for slot in Mesh.ARRAY_MAX:
			if slot == Mesh.ARRAY_INDEX or arrays[slot] == null:
				continue
			var source: Variant = arrays[slot]
			var width: int = source.size() / count
			var target: Variant = source.duplicate()
			target.resize(chosen.size() * width)
			for i in chosen.size():
				for k in width:
					target[i * width + k] = source[chosen[i] * width + k]
			arrays[slot] = target
		arrays[Mesh.ARRAY_INDEX] = kept
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		var material := instance.get_active_material(surface)
		if material is BaseMaterial3D:
			material = material.duplicate()
			_materials.append(material)
		result.surface_set_material(result.get_surface_count() - 1, material)
		triangles += kept.size() / 3
	if result.get_surface_count() == 0:
		return false
	for surface in instance.get_surface_override_material_count():
		instance.set_surface_override_material(surface, null)
	instance.mesh = result
	return true


func _belongs_to_arm(bone: int) -> bool:
	while bone >= 0:
		var id := Humanoid.recognise(rig.skeleton.get_bone_name(bone))
		if id != &"":
			return ARM_BONES.any(func(part: String) -> bool: return part in String(id))
		bone = rig.skeleton.get_bone_parent(bone)
	return false


static func bring_forward(material: BaseMaterial3D, value: bool) -> void:
	material.use_z_clip_scale = value
	material.z_clip_scale = DEPTH


func update(dt: float) -> void:
	var driving := player.state == Player.State.DRIVING
	if driving != _seated:
		_seated = driving
		rig.apply((MotionLibrary.seated() if driving else BodyPose.new()).solve())
	if driving:
		visible = player.vehicle_actions.in_cockpit()
		global_transform = player.body.global_transform
	else:
		visible = not player.view.is_third_person() and player.state == Player.State.ON_FOOT and player.hands.arms_needed()
		# The arms lag behind quick turns a little and swing with the steps
		var bob := sin(player.view.step_phase * TAU)
		var pace := clampf(player.ground_speed() / Player.SPRINT_SPEED, 0.0, 1.0)
		_sway = _sway.lerp(Vector3(bob * 0.02, absf(bob) * -0.018, 0) * pace, 1.0 - exp(-14.0 * dt))
		global_transform = player.camera.global_transform * Transform3D(Basis.IDENTITY, _sway - _eye)
		global_position += stretch
	for material in _materials:
		if material.use_z_clip_scale == driving:
			bring_forward(material, not driving)
