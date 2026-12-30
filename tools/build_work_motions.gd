extends "res://tools/build_people.gd"
## Makes assets/characters/mechanic/work_motions.scn: the recorded motions for working, kneeling, jumping and
## changing seats. Sources and licences: docs/ASSET_LIST.md, group 7.
##   python tools/fetch_people.py <downloads> docs/work_motion_files.csv
##   godot --headless --path . -s tools/build_work_motions.gd -- <downloads>
##
## Two kinds of recordings are read: Rocketbox (.fbx, Biped skeleton) and Carnegie Mellon (.bvh, T-pose in the
## first frame). Both become turns away from the T-pose, looking towards +Z like all model files.

const TARGET := "res://assets/characters/mechanic/work_motions.scn"
const RATE := 30.0
const BEAT := ToolController.STROKE
## CMU joint -> Humanoid. The hips of the recording carry the legs and the lower back.
const CMU := {"Hips": "Hips", "LowerBack": "Spine", "Spine": "Chest", "Spine1": "UpperChest", "Neck": "Neck", "Head": "Head",
		"Shoulder": "Shoulder", "Arm": "UpperArm", "ForeArm": "LowerArm", "Hand": "Hand", "UpLeg": "UpperLeg", "Leg": "LowerLeg", "Foot": "Foot", "ToeBase": "Toes"}
const KNEE := 0.055  ## metres from the knee joint to the ground when kneeling


class Take:  ## a stretch of a recording
	var turns: Array[Dictionary] = []  ## for each frame: Humanoid bone -> turn away from the T-pose
	var hips: Array[Vector3] = []  ## metres, for the legs of the mechanic

	func size() -> int:
		return turns.size()


var _root := ""


func _go() -> void:
	_root = OS.get_cmdline_user_args()[0]
	var holder := (load(MECHANIC) as PackedScene).instantiate() as Node3D
	var bones: Skeleton3D = holder.get_node("Skeleton3D")
	for id in names:
		goal[id] = bones.get_bone_global_rest(bones.find_bone(id)).origin
	holder.free()
	var library := AnimationLibrary.new()
	var clips := _clips()
	for id: String in clips:
		library.add_animation(id, _write(clips[id][0], clips[id][1], clips[id][2]))
		print("%-20s %.2f s, %d frames" % [id, clips[id][1], (clips[id][0] as Take).size()])
	holder = Node3D.new()
	holder.name = "WorkMotions"
	bones = skeleton()
	bones.motion_scale = goal[&"Hips"].y
	holder.add_child(bones)
	bones.owner = holder
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	player.add_animation_library(&"", library)
	holder.add_child(player)
	player.owner = holder
	_save(holder, TARGET)
	quit()


## name -> [take, seconds, loops]
func _clips() -> Dictionary:
	# Leaning over a bolt with a wrench. The actor takes 1.5 s for a stroke and back, the game two beats of the tool.
	var strokes := 4
	var frames := int(strokes * BEAT * RATE) + 1
	var loosen := centred(with_fingers(loop(cmu("62_01"), 3.7, 6.7, frames, 0.4), 0.5))
	var tighten := centred(with_fingers(loop(cmu("62_02"), 3.2, 6.0, frames, 0.4), 0.5))
	# Down on the right knee, comforting somebody, so only the legs are used
	var knee := grounded(centred(swing(cmu("23_03"), 2.4, 3.2, 121)))
	var resting := centred(cut(rocketbox("m_crouch_idle"), 0.0, 4.0, 121), &"UpperChest")
	var jump := with_fingers(centred(cmu("16_01")), 0.3)
	var sitting := rocketbox("m_sit_down_chair_right")
	var door := rocketbox("m_try_door_outwards")
	var enter := _enter(sitting, door)
	var leave := _leave(sitting)
	return {
		"repair": [grounded(loosen), strokes * BEAT, true],
		"tool_use": [grounded(tighten), strokes * BEAT, true],
		"kneel": [layer(knee, resting), 4.0, true],
		"kneel_repair": [layer(knee, loosen), strokes * BEAT, true],
		"kneel_tool_use": [layer(knee, tighten), strokes * BEAT, true],
		"jump": [_upright(grounded(cut(jump, 0.93, 1.22, 13))), 0.35, false],
		"fall": [_upright(grounded(swing(jump, 1.17, 1.32, 25))), 0.8, true],
		"land": [_upright(grounded(cut(jump, 1.38, 1.85, 13))), 0.3, false],
		"enter_vehicle": [enter, 1.2, false],
		"enter_vehicle_right": [mirrored(enter), 1.2, false],
		"exit_vehicle": [leave, 0.9, false],
		"exit_vehicle_right": [mirrored(leave), 0.9, false],
	}


## Hips over the feet's place on the ground: the game moves the character while jumping.
func _upright(take: Take) -> Take:
	for k in take.size():
		take.hips[k] *= Vector3(0, 1, 0)
	return take


# --- Changing seats ---------------------------------------------------------
# No library with a free licence has somebody getting into a car. The recording of somebody who comes from the left,
# turns and sits down on a chair is the closest. The game carries the body from the door to the seat, see
# VehicleInteractionController.body_transform(), so way and turn are taken out here as they are added there.

const BESIDE := -1.107  ## atan2(-1, 0.5): somebody beside the car looks at it and a little ahead
const STOOL := PI / 2.0  ## the recorded chair stands across

## Recorded second for a moment of the game's clip, from pairs of both.
func _clock(t: float, keys: Array) -> float:
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			return lerpf(keys[i - 1][1], keys[i][1], inverse_lerp(keys[i - 1][0], keys[i][0], t))
	return keys[-1][1]


## Posture behind the wheel, as MotionLibrary shows it while driving.
func _at_wheel() -> Array:
	var pose := MotionLibrary.seated().solve()
	var half := Basis(Vector3.UP, PI)
	var turns: Dictionary[StringName, Basis] = {}
	for bone in names:
		turns[bone] = half * pose.turns[bone] * half
	var ratio := goal[&"Hips"].y / Humanoid.at[&"Hips"].y
	return [turns, goal[&"Hips"] + half * (pose.hips - Humanoid.at[&"Hips"]) * ratio]


## `part`: how far the game has brought the body from the door to the seat.
func _carried(pose: Array, part: float) -> Array:
	var take := turned(grounded(collect([pose])), -lerpf(BESIDE, 0.0, part))
	var seat: Vector3 = _at_wheel()[1]
	take.hips[0] = Vector3(0, take.hips[0].y, seat.z * part)
	return [take.turns[0], take.hips[0]]


func _enter(sitting: Take, door: Take) -> Take:
	var chair := turned(sitting, -STOOL)
	var handle := turned(door, BESIDE)
	return collect(range(37).map(func(k: int) -> Array:
		var t := k / 36.0 * 1.2
		var reach := sample(handle, _clock(t, [[0.0, 0.1], [0.14, 0.6], [0.4, 1.0]]) * RATE)
		var sit := sample(chair, _clock(t, [[0.15, 1.1], [0.42, 2.0], [0.6, 2.65], [0.75, 2.9], [1.2, 3.6]]) * RATE)
		var pose := _carried(mix(reach, sit, smoothstep(0.2, 0.42, t)), smoothstep(0.4, 1.0, t))
		return mix(pose, _at_wheel(), smoothstep(0.55, 1.0, t))))


## The same recording backwards: up from the seat, a turn to the right and a step out to the left.
func _leave(sitting: Take) -> Take:
	var chair := turned(sitting, -STOOL)
	return collect(range(28).map(func(k: int) -> Array:
		var t := k / 27.0 * 0.9
		var sit := sample(chair, _clock(t, [[0.0, 3.2], [0.2, 2.9], [0.42, 2.7], [0.58, 2.3], [0.85, 1.1], [0.9, 0.9]]) * RATE)
		return mix(_at_wheel(), _carried(sit, 1.0 - smoothstep(0.1, 0.78, t)), smoothstep(0.05, 0.42, t))))


# --- Reading ----------------------------------------------------------------

func rocketbox(file: String) -> Take:
	var figure := read("%s/Gardener_Male_01/Gardener_Male_01.fbx" % _root)
	var kept := goal.duplicate()
	measure()
	goal = kept
	var stance: Dictionary[StringName, Basis] = {}
	for bone in names:
		stance[bone] = source.get_bone_global_rest(index[bone]).basis.orthonormalized()
	figure.free()
	var scene := read("%s/motions/%s.max.fbx" % [_root, file])
	get_root().add_child(scene)
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var clip := player.get_animation_list()[0]
	var length := player.get_animation(clip).length
	player.play(clip)
	var take := Take.new()
	var size := 0.0
	for k in int(length * RATE) + 1:
		player.seek(minf(k / RATE, length - 0.0001), true)
		var spots: Dictionary[StringName, Vector3] = {}
		var turns: Dictionary[StringName, Basis] = {}
		for bone in names:
			var now := source.global_transform * source.get_bone_global_pose(index[bone])
			turns[bone] = now.basis.orthonormalized() * stance[bone].inverse() * turn[bone].inverse()
			spots[bone] = now.origin
		if size == 0.0:
			size = _leg(goal) / _leg(spots)
		take.turns.append(turns)
		take.hips.append(spots[&"Hips"] * size)
	scene.free()
	return take


func _leg(spots: Dictionary[StringName, Vector3]) -> float:
	return spots[&"LeftUpperLeg"].distance_to(spots[&"LeftLowerLeg"]) + spots[&"LeftLowerLeg"].distance_to(spots[&"LeftFoot"])


## Bruce Hahne's BVH version of the CMU library, 120 frames per second.
func cmu(file: String) -> Take:
	var text := FileAccess.get_file_as_string("%s/motions/%s.bvh" % [_root, file]).split("MOTION")
	var joints: Array[Dictionary] = []
	var stack: Array[int] = []
	for line in text[0].split("\n"):
		var words := line.strip_edges().replace("\t", " ").split(" ", false)
		if words.is_empty():
			continue
		match words[0]:
			"ROOT", "JOINT", "End":
				joints.append({"name": words[1], "above": stack[-1] if not stack.is_empty() else -1, "axes": []})
			"{":
				stack.append(joints.size() - 1)
			"}":
				stack.pop_back()
			"OFFSET":
				joints[-1].offset = Vector3(float(words[1]), float(words[2]), float(words[3]))
			"CHANNELS":
				joints[-1].axes = words.slice(2)
	var rows := text[1].strip_edges().split("\n")
	var step := roundi(1.0 / RATE / float(rows[1].split(":")[1]))
	var own: Dictionary[int, StringName] = {}
	for i in joints.size():
		var word: String = joints[i].name
		var side := "Left" if word.begins_with("Left") else ("Right" if word.begins_with("Right") else "")
		var plain: String = CMU.get(word.trim_prefix(side), "")
		if plain != "" and StringName(side + plain) in names:
			own[i] = StringName(side + plain)
	var take := Take.new()
	var first: Dictionary[StringName, Basis] = {}
	var size := 0.0
	for row in [0] + range(1, rows.size() - 2, step):
		var values := rows[row + 2].strip_edges().split_floats(" ", false)
		var places: Array[Transform3D] = []
		var next := 0
		for joint in joints:
			var spot: Vector3 = joint.offset
			var way := Basis.IDENTITY
			for axis: String in joint.axes:
				var unit := Vector3(int(axis[0] == "X"), int(axis[0] == "Y"), int(axis[0] == "Z"))
				if axis.ends_with("position"):
					spot += unit * values[next]
				else:
					way = way * Basis(unit, deg_to_rad(values[next]))
				next += 1
			places.append((places[joint.above] if joint.above >= 0 else Transform3D.IDENTITY) * Transform3D(way, spot))
		var spots: Dictionary[StringName, Vector3] = {}
		var turns: Dictionary[StringName, Basis] = {}
		for i in own:
			spots[own[i]] = places[i].origin
			if row == 0:
				first[own[i]] = places[i].basis
			turns[own[i]] = places[i].basis * first[own[i]].inverse()
		if row == 0:
			size = _leg(goal) / _leg(spots)
			continue  # the T-pose is not part of the motion
		take.turns.append(turns)
		take.hips.append(spots[&"Hips"] * size)
	return take


# --- Cutting and joining ----------------------------------------------------

## Pose between two frames; `at` is a frame number and may have a fraction.
func sample(take: Take, at: float) -> Array:
	var low := clampi(floori(at), 0, take.size() - 1)
	var high := mini(low + 1, take.size() - 1)
	return mix([take.turns[low], take.hips[low]], [take.turns[high], take.hips[high]], clampf(at - low, 0.0, 1.0))


func mix(a: Array, b: Array, part: float) -> Array:
	var turns: Dictionary[StringName, Basis] = {}
	for bone: StringName in a[0]:
		turns[bone] = (a[0][bone] as Basis).orthonormalized().slerp((b[0].get(bone, a[0][bone]) as Basis).orthonormalized(), part)
	return [turns, (a[1] as Vector3).lerp(b[1], part)]


func collect(poses: Array) -> Take:
	var take := Take.new()
	for pose: Array in poses:
		take.turns.append(pose[0])
		take.hips.append(pose[1])
	return take


## `count` frames, evenly spread between two moments given in seconds.
func cut(take: Take, from: float, to: float, count: int) -> Take:
	return collect(range(count).map(func(k: int) -> Array: return sample(take, lerpf(from, to, k / (count - 1.0)) * RATE)))


## The same, but the last frames lead back to the first. The recording must go on for `fade` seconds.
func loop(take: Take, from: float, to: float, count: int, fade: float) -> Take:
	return collect(range(count).map(func(k: int) -> Array:
		var time := (to - from) * (k % (count - 1)) / (count - 1.0)
		var pose := sample(take, (from + time) * RATE)
		return mix(sample(take, (to + time) * RATE), pose, smoothstep(0.0, fade, time)) if time < fade else pose))


## Forwards and backwards, slowly at the ends: a loop out of a short stretch.
func swing(take: Take, from: float, to: float, count: int) -> Take:
	return collect(range(count).map(func(k: int) -> Array: return sample(take, lerpf(from, to, 0.5 - 0.5 * cos(TAU * k / (count - 1.0))) * RATE)))


## Hips and legs of one take, everything above of another.
func layer(legs: Take, body: Take) -> Take:
	var result := Take.new()
	for k in body.size():
		var low := sample(legs, float(k) * (legs.size() - 1) / (body.size() - 1))
		var turns: Dictionary[StringName, Basis] = body.turns[k].duplicate()
		for bone: StringName in low[0]:
			if bone == &"Hips" or "Leg" in String(bone) or "Foot" in String(bone) or "Toes" in String(bone):
				turns[bone] = low[0][bone]
		result.turns.append(turns)
		result.hips.append(low[1])
	return result


# --- Placing ----------------------------------------------------------------

## Where somebody looks, as an angle around the vertical axis. 0 is +Z.
func heading(turns: Dictionary, bone := &"Hips") -> float:
	var way: Vector3 = (turns[bone] as Basis) * Vector3.BACK
	return atan2(way.x, way.z)


func turned(take: Take, angle: float) -> Take:
	var way := Basis(Vector3.UP, angle)
	return collect(range(take.size()).map(func(k: int) -> Array:
		var turns: Dictionary[StringName, Basis] = {}
		for bone: StringName in take.turns[k]:
			turns[bone] = way * (take.turns[k][bone] as Basis)
		return [turns, way * take.hips[k]]))


## Looks towards +Z on average and stays over the origin.
func centred(take: Take, bone := &"Hips") -> Take:
	var way := Vector3.ZERO
	for turns in take.turns:
		way += (turns[bone] as Basis) * Vector3.BACK
	var result := turned(take, -atan2(way.x, way.z))
	var middle := Vector3.ZERO
	for spot in result.hips:
		middle += spot / result.size()
	for k in result.size():
		result.hips[k] -= middle * Vector3(1, 0, 1)
	return result


func places(turns: Dictionary, hips: Vector3) -> Dictionary[StringName, Vector3]:
	var result: Dictionary[StringName, Vector3] = {&"Hips": hips}
	for bone in names:
		var above := Humanoid.parent[bone]
		if above != &"" and turns.has(bone):
			result[bone] = result[above] + (turns[above] as Basis) * (goal[bone] - goal[above])
	return result


## The mechanic has other proportions than the actor, so his lowest foot or knee is put on the ground.
func grounded(take: Take) -> Take:
	for k in take.size():
		var turns := take.turns[k]
		var at_now := places(turns, take.hips[k])
		var lowest := INF
		for side: String in ["Left", "Right"]:
			var foot := StringName(side + "Foot")
			var toes := StringName(side + "Toes")
			lowest = minf(lowest, (at_now[foot] + (turns[foot] as Basis) * Vector3(0, -goal[foot].y, -0.05)).y)
			lowest = minf(lowest, (at_now[toes] + (turns[toes] as Basis) * Vector3(0, -goal[toes].y, 0.0)).y)
			lowest = minf(lowest, (at_now[toes] + (turns[toes] as Basis) * Vector3(0, -goal[toes].y, 0.07)).y)
			lowest = minf(lowest, at_now[StringName(side + "LowerLeg")].y - KNEE)
		take.hips[k].y -= lowest
	return take


## Bends the fingers of a recording that has none.
func with_fingers(take: Take, curl: float) -> Take:
	var half := Basis(Vector3.UP, PI)
	for turns in take.turns:
		for side: StringName in Humanoid.SIDES:
			var bent: Dictionary[StringName, Basis] = {}
			BodyPose.curl_fingers(bent, side, half * (turns[side + "Hand"] as Basis) * half, curl)
			for bone in bent:
				turns[bone] = half * bent[bone] * half
	return take


func mirrored(take: Take) -> Take:
	return collect(range(take.size()).map(func(k: int) -> Array:
		var turns: Dictionary[StringName, Basis] = {}
		for bone: StringName in take.turns[k]:
			var text := String(bone)
			var other := StringName(text.replace("Left", "Right") if text.begins_with("Left") else text.replace("Right", "Left"))
			turns[other] = BodyPose._flip(take.turns[k][bone])
		return [turns, take.hips[k] * Vector3(-1, 1, 1)]))


# --- Writing ----------------------------------------------------------------

func _write(take: Take, length: float, loops: bool) -> Animation:
	var animation := Animation.new()
	animation.length = length
	animation.loop_mode = Animation.LOOP_LINEAR if loops else Animation.LOOP_NONE
	var hips := animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(hips, "Skeleton3D:Hips")
	for bone in names:
		var track := animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.track_set_path(track, "Skeleton3D:" + bone)
		var above := Humanoid.parent[bone]
		for k in take.size():
			var time := length * k / (take.size() - 1)
			var base: Basis = take.turns[k][above] if above != &"" else Basis.IDENTITY
			animation.rotation_track_insert_key(track, time, Quaternion((base.inverse() * (take.turns[k][bone] as Basis)).orthonormalized()))
			if above == &"":
				animation.position_track_insert_key(hips, time, take.hips[k] / goal[&"Hips"].y)
	return animation
