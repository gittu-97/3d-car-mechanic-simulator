extends SceneTree
## Makes the people in assets/characters from Microsoft's Rocketbox library (docs/ASSET_LIST.md, MIT licence).
##   godot --headless --path . -s tools/build_people.gd -- <downloads> [name ...]
## Run tools/build_people.py first (pictures), then import.
##
## The originals rest with lowered arms on a Biped skeleton of 81 bones. Here everybody gets the 52 bones of
## Humanoid in T-pose, without rotations and looking towards +Z. The skin keeps the original posture as its
## reference, so nothing is lost by bending it twice. Bones of the face join the head.

const OUT := "res://assets/characters/people/"
const PEOPLE := ["Gardener_Male_01", "Wood_Male_01", "Business_Male_02", "Female_Adult_01", "Female_Adult_05", "Female_Adult_08", "Female_Adult_09", "Female_Adult_13",
		"Business_Female_01", "Male_Adult_03", "Male_Adult_04", "Male_Adult_08", "Male_Adult_12", "Male_Adult_14", "Male_Adult_16"]
const BIPED := {"Hips": "Pelvis", "Spine": "Spine", "Chest": "Spine1", "UpperChest": "Spine2", "Neck": "Neck", "Head": "Head", "Shoulder": "Clavicle", "UpperArm": "UpperArm", "LowerArm": "Forearm",
		"Hand": "Hand", "UpperLeg": "Thigh", "LowerLeg": "Calf", "Foot": "Foot", "Toes": "Toe0"}
const FINGERS := {"Thumb": ["Metacarpal", "Proximal", "Distal"], "Index": ["Proximal", "Intermediate", "Distal"], "Middle": ["Proximal", "Intermediate", "Distal"],
		"Ring": ["Proximal", "Intermediate", "Distal"], "Little": ["Proximal", "Intermediate", "Distal"]}
## bone -> next bone: these point along the T-pose
const ALIGNED := {"UpperArm": "LowerArm", "LowerArm": "Hand", "UpperLeg": "LowerLeg", "LowerLeg": "Foot", "ThumbMetacarpal": "ThumbProximal", "ThumbProximal": "ThumbDistal",
		"IndexProximal": "IndexIntermediate", "IndexIntermediate": "IndexDistal", "MiddleProximal": "MiddleIntermediate", "MiddleIntermediate": "MiddleDistal",
		"RingProximal": "RingIntermediate", "RingIntermediate": "RingDistal", "LittleProximal": "LittleIntermediate", "LittleIntermediate": "LittleDistal"}

const MECHANIC := "res://assets/characters/mechanic/mechanic.scn"
const DRIVERS := ["Female_Adult_05", "Male_Adult_03", "Male_Adult_08", "Male_Adult_16"]
## name -> [file, whose proportions, metres for two steps, 0 = as recorded, -1 = stands]
## The player's walk and run are faster than the recorded ones, so their steps are made longer.
const MOTIONS := {
	"walk_m": ["m_walk_neutral_01", "Male_Adult_03", 0.0], "walk_f": ["f_walk_neutral_01", "Female_Adult_01", 0.0], "run_m": ["m_run_neutral_01", "Male_Adult_03", 0.0],
	"idle_m": ["m_idle_neutral_01", "Male_Adult_03", -1.0], "idle_f": ["f_idle_neutral_01", "Female_Adult_01", -1.0],
	"walk": ["m_walk_neutral_01", "Gardener_Male_01", CharacterAnimationController.WALK_STRIDE], "run": ["m_run_neutral_01", "Gardener_Male_01", CharacterAnimationController.RUN_STRIDE],
	"idle": ["m_idle_neutral_01", "Gardener_Male_01", -1.0],
}
const LANDING := 0.03  ## moment of a walk at which the left foot comes down (MotionLibrary)

var names: Array[StringName] = Humanoid.names
var source: Skeleton3D
var index: Dictionary[StringName, int] = {}  ## Humanoid name -> bone of the original
var at: Dictionary[StringName, Vector3] = {}  ## places in the original posture
var turn: Dictionary[StringName, Basis] = {}  ## from the original posture to T-pose
var goal: Dictionary[StringName, Vector3] = {}  ## places in T-pose


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	for person: String in PEOPLE:
		if args.size() < 2 or person in args:
			_make(person, args[0])
	if args.size() < 2 or "motions" in args:
		_motions(args[0])
	quit()


## Humanoid looks towards -Z, model files towards +Z.
static func reference(id: StringName) -> Vector3:
	return Humanoid.at[id] * Vector3(-1, 1, -1)


static func biped(id: StringName) -> String:
	var text := String(id)
	var side := ""
	for word: String in ["Left", "Right"]:
		if text.begins_with(word):
			side = word[0] + " "
			text = text.trim_prefix(word)
	if BIPED.has(text):
		return "Bip01 " + side + BIPED[text]
	var number := 0
	for finger: String in FINGERS:
		if text.begins_with(finger):
			var part: int = FINGERS[finger].find(text.trim_prefix(finger))
			return "Bip01 %sFinger%d%s" % [side, number, str(part) if part > 0 else ""]
		number += 1
	return ""


func read(file: String) -> Node3D:
	var document := FBXDocument.new()
	var state := FBXState.new()
	if document.append_from_file(file, state) != OK:
		push_error("cannot read " + file)
		return null
	var scene := document.generate_scene(state) as Node3D
	source = scene.find_children("*", "Skeleton3D", true, false)[0]
	index.clear()
	for id in names:
		index[id] = source.find_bone(biped(id))
		if index[id] < 0:
			push_error("%s: no bone %s" % [file, biped(id)])
	return scene


## Finds out how each bone has to be turned to reach the T-pose.
func measure() -> void:
	for id in names:
		at[id] = source.get_bone_global_rest(index[id]).origin
	for id in names:
		var above := Humanoid.parent[id]
		var now: Basis = turn[above] if above != &"" else Basis.IDENTITY
		var side := "Left" if String(id).begins_with("Left") else "Right"
		var plain := String(id).trim_prefix(side)
		if ALIGNED.has(plain):
			var next := StringName(side + ALIGNED[plain])
			now = Humanoid.turn(now * (at[next] - at[id]), reference(next) - reference(id)) * now
		elif plain == "Hand":  # fingers outwards, palm down
			var middle := StringName(side + "MiddleProximal")
			var across := at[StringName(side + "IndexProximal")] - at[StringName(side + "LittleProximal")]
			now = Humanoid.frame(reference(middle) * Vector3(1, 0, 1) - reference(id) * Vector3(1, 0, 1), Vector3.BACK) * Humanoid.frame(at[middle] - at[id], across).inverse()
		elif plain == "Foot":  # only around the vertical axis, soles are flat already
			var next := StringName(side + "Toes")
			var way := (at[next] - at[id]) * Vector3(1, 0, 1)
			now = Humanoid.turn(way, (reference(next) - reference(id)) * Vector3(1, 0, 1))
		elif "Leg" not in plain and "Toes" not in plain and "Hand" not in plain and not FINGERS.keys().any(func(f: String) -> bool: return plain.begins_with(f)):
			now = Basis.IDENTITY
		turn[id] = now
		goal[id] = goal[above] + turn[above] * (at[id] - at[above]) if above != &"" else at[id]


func skeleton() -> Skeleton3D:
	var result := Skeleton3D.new()
	result.name = "Skeleton3D"
	for id in names:
		var bone := result.add_bone(id)
		var above := Humanoid.parent[id]
		if above != &"":
			result.set_bone_parent(bone, names.find(above))
		result.set_bone_rest(bone, Transform3D(Basis.IDENTITY, goal[id] - (goal[above] if above != &"" else Vector3.ZERO)))
	result.reset_bone_poses()
	return result


func _make(person: String, root: String) -> void:
	var scene := read("%s/%s/%s.fbx" % [root, person, person])
	if scene == null:
		return
	measure()
	var bones := skeleton()
	# Which new bone takes over the weights of which old one
	var heir := PackedInt32Array()
	for i in source.get_bone_count():
		var old := i
		while old >= 0 and index.values().find(old) < 0:
			old = source.get_bone_parent(old)
		heir.append(index.values().find(old) if old >= 0 else 0)
	var skin := Skin.new()
	for i in names.size():
		skin.add_named_bind(names[i], Transform3D(turn[names[i]].inverse(), at[names[i]]).affine_inverse())
	var result := ImporterMesh.new()
	var report := []
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var bake := source.get_bone_global_rest(_bone_of(node.skin, 0)) * node.skin.get_bind_pose(0)
		for s in node.mesh.get_surface_count():
			var arrays := node.mesh.surface_get_arrays(s)
			var kind := node.mesh.surface_get_material(s).resource_name
			var out := _surface(arrays, bake, node.skin, heir)
			result.add_surface(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, _material(kind), kind.get_slice("_", 1))
			report.append("%s %d" % [kind.get_slice("_", 1), (out[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3])
	result.generate_lods(60.0, 25.0, [])
	var holder := Node3D.new()
	holder.name = person
	holder.add_child(bones)
	bones.owner = holder
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = result.get_mesh()
	body.skin = skin
	bones.add_child(body)
	body.owner = holder
	body.skeleton = NodePath("..")
	bones.motion_scale = goal[&"Hips"].y
	_save(holder, MECHANIC if person == PEOPLE[0] else OUT + person.to_lower() + ".scn")
	if person in DRIVERS:
		_driver(person, result, bones, skin)
	print("%-20s %.2f m, %s, simpler versions %s" % [person, body.mesh.get_aabb().size.y, ", ".join(report), range(result.get_surface_count()).map(func(i: int) -> int: return result.get_surface_lod_count(i))])
	holder.free()
	scene.free()


func _bone_of(skin: Skin, bind: int) -> int:
	var by_name := skin.get_bind_name(bind)
	return source.find_bone(by_name) if by_name != &"" else skin.get_bind_bone(bind)


## Vertices in metres, upright; weights on the new bones, four each.
func _surface(arrays: Array, bake: Transform3D, skin: Skin, heir: PackedInt32Array) -> Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := weights.size() / verts.size()
	var upright := bake.basis.orthonormalized()
	var new_bones := PackedInt32Array()
	var new_weights := PackedFloat32Array()
	for i in verts.size():
		verts[i] = bake * verts[i]
		normals[i] = (upright * normals[i]).normalized()
		var shares := {}
		for k in range(i * per, (i + 1) * per):
			if weights[k] > 0.0:
				var bone := heir[_bone_of(skin, bones[k])]
				shares[bone] = shares.get(bone, 0.0) + weights[k]
		var order := shares.keys()
		order.sort_custom(func(a: int, b: int) -> bool: return shares[a] > shares[b])
		var sum := 0.0
		for bone: int in order.slice(0, 4):
			sum += shares[bone]
		for k in 4:
			new_bones.append(order[k] if k < order.size() else 0)
			new_weights.append(shares[order[k]] / sum if k < order.size() else 0.0)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = arrays[Mesh.ARRAY_TEX_UV]
	out[Mesh.ARRAY_INDEX] = arrays[Mesh.ARRAY_INDEX]
	var tool := SurfaceTool.new()
	tool.create_from_arrays(out)
	tool.generate_tangents()
	out[Mesh.ARRAY_TANGENT] = tool.commit_to_arrays()[Mesh.ARRAY_TANGENT]
	out[Mesh.ARRAY_BONES] = new_bones
	out[Mesh.ARRAY_WEIGHTS] = new_weights
	return out


func _material(kind: String) -> StandardMaterial3D:
	var part := kind.get_slice("_", 1)
	var files := OUT + "textures/" + kind
	var mat := StandardMaterial3D.new()
	mat.resource_name = kind
	mat.albedo_texture = load(files + ("_color.png" if part == "opacity" else "_color.jpg"))
	mat.metallic_specular = 0.35
	mat.roughness = {"head": 0.62, "opacity": 0.7}.get(part, 0.85)
	if ResourceLoader.exists(files + "_normal.jpg"):
		mat.normal_enabled = true
		mat.normal_texture = load(files + "_normal.jpg")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if part == "opacity":  # hair, lashes, hems
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.4
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _save(holder: Node, file: String) -> void:
	var packed := PackedScene.new()
	packed.pack(holder)
	ResourceSaver.save(packed, file, ResourceSaver.FLAG_COMPRESS)


## Upper half of somebody at the wheel, stiff, with the eyes at the origin.
func _driver(person: String, body: ImporterMesh, bones: Skeleton3D, skin: Skin) -> void:
	var pose := MotionLibrary.seated().solve()
	var place: Array[Transform3D] = []
	for i in names.size():
		var id := names[i]
		var above := Humanoid.parent[id]
		var half := Basis(Vector3.UP, PI)
		var way := half * pose.turns[id] * half
		var from := place[names.find(above)] * (goal[id] - goal[above]) if above != &"" else goal[id]
		place.append(Transform3D(way, from))
	var head := place[names.find(&"Head")]
	var eyes := (source.get_bone_global_rest(source.find_bone("Bip01 LEye")).origin + source.get_bone_global_rest(source.find_bone("Bip01 REye")).origin) * 0.5
	var eye := head * (eyes - at[&"Head"])
	var lowest := place[0].origin.y - 0.02
	var out := ImporterMesh.new()
	for s in body.get_surface_count():
		var arrays := body.get_surface_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var seat := PackedByteArray()
		for i in verts.size():
			var sum := Vector3.ZERO
			var normal := Vector3.ZERO
			var tangent := Vector3.ZERO
			for k in range(i * 4, i * 4 + 4):
				var weight: float = arrays[Mesh.ARRAY_WEIGHTS][k]
				var full := place[arrays[Mesh.ARRAY_BONES][k]] * skin.get_bind_pose(arrays[Mesh.ARRAY_BONES][k])
				sum += full * verts[i] * weight
				normal += full.basis * normals[i] * weight
				tangent += full.basis * Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2]) * weight
			seat.append(int(sum.y > lowest and sum.z - place[0].origin.z < 0.62))
			verts[i] = (sum - eye) * Vector3(-1, 1, -1)  # cars drive towards -Z
			normals[i] = (normal * Vector3(-1, 1, -1)).normalized()
			tangent = (tangent * Vector3(-1, 1, -1)).normalized()
			for c in 3:
				tangents[i * 4 + c] = tangent[c]
		var kept := PackedInt32Array()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			if seat[indices[i]] and seat[indices[i + 1]] and seat[indices[i + 2]]:
				kept.append_array(indices.slice(i, i + 3))
		if kept.is_empty():
			continue
		var small := SurfaceTool.new()  # without the points of the legs
		small.begin(Mesh.PRIMITIVE_TRIANGLES)
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in kept:
			small.set_normal(normals[i])
			small.set_tangent(Plane(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2], tangents[i * 4 + 3]))
			small.set_uv(uvs[i])
			small.add_vertex(verts[i])
		small.index()
		arrays = small.commit_to_arrays()
		arrays[Mesh.ARRAY_BONES] = null
		arrays[Mesh.ARRAY_WEIGHTS] = null
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, body.get_surface_material(s), body.get_surface_name(s))
	out.generate_lods(60.0, 25.0, [])
	ResourceSaver.save(out.get_mesh(), OUT + "driver_" + person.to_lower() + ".res", ResourceSaver.FLAG_COMPRESS)


# --- Motions ----------------------------------------------------------------

## One skeleton and one player with all recorded motions. The height of the hips is stored
## for hips at 1 m: Skeleton3D.motion_scale brings it to the size of the person.
func _motions(root: String) -> void:
	var library := AnimationLibrary.new()
	var holder := Node3D.new()
	holder.name = "Motions"
	for id: String in MOTIONS:
		var data: Array = MOTIONS[id]
		var figure := read("%s/%s/%s.fbx" % [root, data[1], data[1]])
		measure()
		var stance: Dictionary[StringName, Basis] = {}
		for bone in names:
			stance[bone] = source.get_bone_global_rest(index[bone]).basis.orthonormalized()
		figure.free()
		library.add_animation(id, _motion("%s/motions/%s.max.fbx" % [root, data[0]], stance, data[2], id))
	var bones := skeleton()  # the last one is the mechanic
	bones.motion_scale = goal[&"Hips"].y
	holder.add_child(bones)
	bones.owner = holder
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	player.add_animation_library(&"", library)
	holder.add_child(player)
	player.owner = holder
	_save(holder, OUT + "motions.scn")


func _motion(file: String, stance: Dictionary[StringName, Basis], stride: float, id: String) -> Animation:
	var scene := read(file)
	get_root().add_child(scene)
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var clip := player.get_animation_list()[0]
	var length := player.get_animation(clip).length
	player.play(clip)
	var loops := stride >= 0.0
	var count := roundi(length * (30.0 if loops else 10.0))
	var place := func(bone: StringName) -> Vector3: return (source.global_transform * source.get_bone_global_pose(index[bone])).origin
	player.seek(0.0, true)
	var limbs := 0.0
	var own := 0.0
	for pair: Array in [[&"LeftUpperLeg", &"LeftLowerLeg"], [&"LeftLowerLeg", &"LeftFoot"]]:
		limbs += (place.call(pair[0]) as Vector3).distance_to(place.call(pair[1]))
		own += goal[pair[0]].distance_to(goal[pair[1]])
	var size := own / limbs
	var frames: Array[Dictionary] = []
	for k in count + 1:
		player.seek(minf(length * k / count, length - 0.0001), true)
		var frame := {"hips": (place.call(&"Hips") as Vector3) * size, "foot": (place.call(&"LeftFoot") as Vector3) * size, "toes": (place.call(&"LeftToes") as Vector3) * size}
		for bone in names:
			var now := (source.global_basis * source.get_bone_global_pose(index[bone]).basis).orthonormalized()
			frame[bone] = now * stance[bone].inverse() * turn[bone].inverse()
		frames.append(frame)
	scene.free()
	var travel: Vector3 = (frames[-1].hips - frames[0].hips) * Vector3(1, 0, 1)
	var first := 0
	if loops:
		for k in count:  # the left foot comes to rest
			var before: float = (frames[k].toes - frames[posmod(k - 1, count)].toes - (travel if k == 0 else Vector3.ZERO) * -1.0).z
			var after: float = (frames[k + 1].toes - frames[k].toes).z
			if before > travel.z / count * 0.5 and after <= travel.z / count * 0.5:
				first = k
	var factor := stride / travel.z if stride > 0.0 else 1.0
	var start := first - LANDING * count if loops else 0.0
	var middle := Vector3.ZERO
	for k in count:
		middle += ((frames[k].hips as Vector3) - travel * k / count) / count
	var animation := Animation.new()
	animation.length = length
	animation.loop_mode = Animation.LOOP_LINEAR
	animation.set_meta(&"stride", maxf(stride, 0.0) if stride != 0.0 else travel.z)
	var tracks: Dictionary[StringName, int] = {}
	var hips := animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(hips, "Skeleton3D:Hips")
	for bone in names:
		tracks[bone] = animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.track_set_path(tracks[bone], "Skeleton3D:" + bone)
	for k in count + 1:
		var when := start + k
		var low := floori(when)
		var a := frames[posmod(low, count)]
		var b := frames[posmod(low, count) + 1]
		var part := when - low
		var spot: Vector3 = (a.hips as Vector3).lerp(b.hips, part) - travel * (posmod(low, count) + part) / count - middle * Vector3(1, 0, 1)
		var turns: Dictionary[StringName, Basis] = {}
		for bone in names:
			turns[bone] = (a[bone] as Basis).slerp(b[bone], part)
		if factor != 1.0:
			spot = _lengthen(turns, spot, factor)
		var time := length * k / count
		animation.position_track_insert_key(hips, time, spot / goal[&"Hips"].y)
		for bone in names:
			var finger := FINGERS.keys().any(func(f: String) -> bool: return f in String(bone))
			if finger and k > 0:
				continue
			var above := Humanoid.parent[bone]
			animation.rotation_track_insert_key(tracks[bone], time, Quaternion(((turns[above].inverse() if above != &"" else Basis.IDENTITY) * turns[bone]).orthonormalized()))
	print("%-8s %.2f s, %.2f m%s, left foot down at %d of %d" % [id, length, travel.z, " made %.2f m" % stride if stride > 0.0 else "", first, count])
	return animation


## Longer steps: the feet reach further to the front and back, knees and hips follow.
func _lengthen(turns: Dictionary[StringName, Basis], hips: Vector3, factor: float) -> Vector3:
	var drop := 0.0
	var goals: Array[Array] = []
	for side: String in ["Left", "Right"]:
		var ids: Array[StringName] = [StringName(side + "UpperLeg"), StringName(side + "LowerLeg"), StringName(side + "Foot")]
		var hip := hips + turns[&"Hips"] * (goal[ids[0]] - goal[&"Hips"])
		var knee := hip + turns[ids[0]] * (goal[ids[1]] - goal[ids[0]])
		var foot := knee + turns[ids[1]] * (goal[ids[2]] - goal[ids[1]])
		var pole := knee - (hip + foot) * 0.5 + Vector3(0, 0, 0.05)
		var target := Vector3(foot.x, foot.y, hip.z + (foot.z - hip.z) * factor)
		var reach := (goal[ids[1]].distance_to(goal[ids[0]]) + goal[ids[2]].distance_to(goal[ids[1]])) * 0.992
		var flat := Vector2(target.x - hip.x, target.z - hip.z).length()
		drop = maxf(drop, hip.y - target.y - sqrt(maxf(reach * reach - flat * flat, 0.0)))
		goals.append([ids, hip, target, pole])
	hips.y -= drop
	for data: Array in goals:
		var ids: Array[StringName] = data[0]
		var hip: Vector3 = data[1] - Vector3(0, drop, 0)
		var upper := goal[ids[1]] - goal[ids[0]]
		var lower := goal[ids[2]] - goal[ids[1]]
		var knee := Humanoid.joint(hip, data[2], upper.length(), lower.length(), data[3])
		turns[ids[0]] = Humanoid.turn(turns[ids[0]] * upper, knee - hip) * turns[ids[0]]
		turns[ids[1]] = Humanoid.turn(turns[ids[1]] * lower, data[2] - knee) * turns[ids[1]]
	return hips
