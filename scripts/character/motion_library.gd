class_name MotionLibrary
extends RefCounted
## Gives every state of the character an animation. For each motion the first of these is used:
##  1. a clip with a matching name in res://assets/characters/animations/ or in the model file,
##  2. a recorded motion that comes with the game (RECORDED),
##  3. the motion generated here from BodyPose key postures,
##  4. a placeholder: the character stands still and `missing` names the motion.
## So the state machine never refers to an animation that does not exist.
## docs/ANIMATIONS.md explains how to add clips and motions.

const CLIP_FOLDER := "res://assets/characters/animations/"
const RECORDED: Array[String] = [
	"res://assets/characters/people/motions.scn",  ## idle, walk, run: tools/build_people.gd
	"res://assets/characters/mechanic/work_motions.scn",  ## working, kneeling, jumping, changing seats: tools/build_work_motions.gd
]
const RATE := 24.0  ## keys per second of generated motions
const CLIP_RATE := 30.0

enum Source { CLIP, GENERATED, PLACEHOLDER }

## id: [seconds, loops, other names clips may have, {event: moment as a fraction of the clip}]
## Walking and running last one second for two steps; the state machine sets their pace.
const MOTIONS := {
	&"idle": [4.0, true, "idle standing_idle breathing_idle stand", {}],
	&"walk": [1.0, true, "walk walking walk_forward", {&"step_left": 0.03, &"step_right": 0.53}],
	&"run": [1.0, true, "run running sprint jog jogging", {&"step_left": 0.03, &"step_right": 0.53}],
	&"crouch_idle": [3.0, true, "crouch crouching crouch_idle crouching_idle", {}],
	&"crouch_walk": [1.0, true, "crouch_walk crouched_walking crouch_walking sneak", {&"step_left": 0.03, &"step_right": 0.53}],
	&"jump": [0.35, false, "jump jumping jump_start", {}],
	&"fall": [0.8, true, "fall falling falling_idle jump_loop", {}],
	&"land": [0.3, false, "land landing jump_land", {}],
	&"kneel": [3.0, true, "kneel kneeling kneeling_idle", {}],
	&"interact": [0.7, false, "interact standing_interaction pressing_button use", {&"contact": 0.3}],
	&"open_door": [0.7, false, "open_door opening_door open_car_door", {&"contact": 0.22}],
	&"close_door": [0.6, false, "close_door closing_door close_car_door", {&"contact": 0.25}],
	&"open_lid": [0.8, false, "open_lid open_hood open_bonnet", {&"contact": 0.2}],
	&"close_lid": [0.8, false, "close_lid close_hood close_bonnet", {&"contact": 0.2}],
	&"inspect": [2.4, true, "inspect looking_down inspect_engine", {&"look": 0.1}],
	&"check_oil": [1.8, false, "check_oil checking_oil", {&"pull": 0.25, &"read": 0.6}],
	&"repair": [0.68, true, "repair repairing fixing working_on_device", {&"stroke": 0.05, &"stroke_back": 0.55}],
	&"kneel_repair": [0.68, true, "kneel_repair kneeling_repair", {&"stroke": 0.05, &"stroke_back": 0.55}],
	&"tool_use": [0.68, true, "tool_use using_tool wrench", {&"stroke": 0.05, &"stroke_back": 0.55}],
	&"kneel_tool_use": [0.68, true, "kneel_tool_use kneeling_tool", {&"stroke": 0.05, &"stroke_back": 0.55}],
	&"pour": [1.36, true, "pour pouring refuel", {&"stroke": 0.05, &"stroke_back": 0.55}],
	&"enter_vehicle": [1.2, false, "enter_vehicle entering_car enter_car", {&"contact": 0.12, &"seated": 0.86}],
	&"exit_vehicle": [0.9, false, "exit_vehicle exiting_car exit_car", {&"contact": 0.02, &"outside": 0.95}],
	&"enter_vehicle_right": [1.2, false, "", {&"contact": 0.12, &"seated": 0.86}],
	&"exit_vehicle_right": [0.9, false, "", {&"contact": 0.02, &"outside": 0.95}],
	&"drive": [4.0, true, "drive driving sitting driving_idle", {}],
}
const CYCLES: Array[StringName] = [&"walk", &"run", &"crouch_walk"]

var library := AnimationLibrary.new()
var sources: Dictionary[StringName, Source] = {}
var missing: Array[StringName] = []
var _rig: CharacterRig
var _tracks: NodePath
var _events: NodePath


## `events` is the path of the node whose `animation_event(name)` the clips call. Both paths
## start at the root node of the animation tree.
static func build(rig: CharacterRig, skeleton: NodePath, events: NodePath, extra: Array[StringName] = []) -> MotionLibrary:
	var result := MotionLibrary.new()
	result._rig = rig
	result._tracks = skeleton
	result._events = events
	rig.skeleton.motion_scale = 1.0  # the tracks hold real distances
	var clips := result._find_clips()
	for id: StringName in MOTIONS.keys() + extra:
		var animation: Animation
		if clips.has(id):
			animation = result._from_clip(id, clips[id][0], clips[id][1])
			result.sources[id] = Source.CLIP
		if animation == null and result.has_method("_" + id):
			animation = result._generate(id)
			result.sources[id] = Source.GENERATED
		if animation == null:
			animation = result._placeholder()
			result.sources[id] = Source.PLACEHOLDER
			result.missing.append(id)
		result._add_events(id, animation)
		result.library.add_animation(id, animation)
	for used in clips.values():
		if is_instance_valid(used[0]) and used[0] != rig:
			(used[0] as Node).queue_free()
	if not result.missing.is_empty():
		push_warning("No animation yet for: %s. A placeholder is shown" % ", ".join(result.missing))
	return result


# --- Making animations ------------------------------------------------------

func _record(poses: Array[BodyPose], length: float, loops: bool) -> Animation:
	var animation := Animation.new()
	animation.length = length
	animation.loop_mode = Animation.LOOP_LINEAR if loops else Animation.LOOP_NONE
	var tracks: Dictionary[int, int] = {}
	var hips := animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(hips, "%s:%s" % [_tracks, _rig.skeleton.get_bone_name(_rig.bones[&"Hips"])])
	for k in poses.size():
		var time := length * k / maxf(poses.size() - 1, 1.0)
		animation.position_track_insert_key(hips, time, _rig.local_hips(poses[k].hips))
		var rotations := _rig.local_rotations(poses[k].turns)
		for bone in rotations:
			if not tracks.has(bone):
				tracks[bone] = animation.add_track(Animation.TYPE_ROTATION_3D)
				animation.track_set_path(tracks[bone], "%s:%s" % [_tracks, _rig.skeleton.get_bone_name(bone)])
			animation.rotation_track_insert_key(tracks[bone], time, rotations[bone])
	return animation


func _generate(id: StringName) -> Animation:
	var length: float = MOTIONS[id][0]
	var count := maxi(9, ceili(length * (RATE if length <= 1.5 else 8.0))) + 1
	var poses: Array[BodyPose] = []
	for k in count:
		poses.append((call("_" + id, float(k) / (count - 1)) as BodyPose).solve())
	return _record(poses, length, MOTIONS[id][1])


func _placeholder() -> Animation:
	var animation := _record([BodyPose.new().solve(), BodyPose.new().solve()], 1.0, true)
	animation.resource_name = "placeholder"
	return animation


func _add_events(id: StringName, animation: Animation) -> void:
	var events: Dictionary = MOTIONS[id][3] if MOTIONS.has(id) else {}
	if events.is_empty():
		return
	var track := animation.add_track(Animation.TYPE_METHOD)
	animation.track_set_path(track, _events)
	for event: StringName in events:
		# A working clip may hold several strokes; the tool in the hand makes one every ToolController.STROKE
		var times := maxi(1, roundi(animation.length / float(MOTIONS[id][0]))) if event in [&"stroke", &"stroke_back"] else 1
		for k in times:
			animation.track_insert_key(track, (k + float(events[event])) * animation.length / times, {"method": &"animation_event", "args": [event]})


# --- Clips from files -------------------------------------------------------

static func _plain(text: String) -> String:
	var clean := text.get_slice("|", text.count("|")).to_snake_case().replace(" ", "_").replace("-", "_")
	for noise: String in ["_loop", "_anim", "_in_place", "_inplace"]:
		clean = clean.trim_suffix(noise)
	return clean


## Which motion a clip is meant for, or an empty name.
static func motion_for(clip: String, file := "") -> StringName:
	for text: String in [clip, file]:
		var name := _plain(text)
		for id: StringName in MOTIONS:
			if name == String(id) or name in (MOTIONS[id][2] as String).split(" ", false):
				return id
	return &""


## motion -> [rig that plays the clip, name of the clip]
func _find_clips() -> Dictionary[StringName, Array]:
	var found: Dictionary[StringName, Array] = {}
	for file in ResourceLoader.list_directory(CLIP_FOLDER):
		if file.get_extension().to_lower() in ["glb", "gltf", "fbx", "tscn", "scn"]:
			_open(CLIP_FOLDER + file, found)
	_collect(_rig, "", found)
	for file in RECORDED:
		_open(file, found)
	return found


func _open(file: String, found: Dictionary[StringName, Array]) -> void:
	var rig := CharacterRig.new()
	_rig.add_child(rig)
	if rig._try(file):
		_collect(rig, file.get_file().get_basename(), found)
	else:
		push_warning("Animations of %s cannot be used: %s" % [file, rig.problem])
	if not found.values().any(func(entry: Array) -> bool: return entry[0] == rig):
		rig.queue_free()


func _collect(rig: CharacterRig, file: String, found: Dictionary[StringName, Array]) -> void:
	for player: AnimationPlayer in rig.model.find_children("*", "AnimationPlayer", true, false):
		for clip in player.get_animation_list():
			var id := motion_for(clip, file)
			if id != &"" and not found.has(id):
				found[id] = [rig, clip]


## Plays the clip on its own skeleton and writes down the turns of the humanoid bones, so
## that clips made for another person fit this one.
func _from_clip(id: StringName, rig: CharacterRig, clip: String) -> Animation:
	for player: AnimationPlayer in rig.model.find_children("*", "AnimationPlayer", true, false):
		if not player.has_animation(clip):
			continue
		var length := maxf(player.get_animation(clip).length, 0.1)
		var count := maxi(2, ceili(length * CLIP_RATE) + 1)
		var home := rig.global_transform.affine_inverse() * rig.bone_rest(&"Hips")
		var poses: Array[BodyPose] = []
		player.play(clip)
		for k in count:
			player.seek(length * k / (count - 1), true)
			var pose := BodyPose.new()
			for bone in rig.bones:
				pose.turns[bone] = rig.global_basis.orthonormalized().inverse() * rig.bone_turn(bone)
			var now := rig.global_transform.affine_inverse() * rig.bone_position(&"Hips")
			pose.hips = Humanoid.at[&"Hips"] + (now - home) / rig.leg_ratio
			poses.append(pose)
		player.stop()
		rig.skeleton.reset_bone_poses()
		_stay_in_place(poses, _seat_shift(id))
		# Two steps of a supplied walk take one second here, like the generated one
		return _record(poses, 1.0 if id in CYCLES else length, MOTIONS[id][1])
	return null


## How far the hips move away from the spot: somebody at the wheel sits a little behind it.
static func _seat_shift(id: StringName) -> Vector3:
	var way := 1.0 if String(id).begins_with("enter_vehicle") else (-1.0 if String(id).begins_with("exit_vehicle") else 0.0)
	return seated().hips * Vector3(1, 0, 1) * way


## The game moves the character, so a clip must not walk away by itself.
func _stay_in_place(poses: Array[BodyPose], shift := Vector3.ZERO) -> void:
	var drift := (poses[-1].hips - poses[0].hips) * Vector3(1, 0, 1) - shift
	for k in poses.size():
		poses[k].hips -= drift * k / (poses.size() - 1)


# --- Generated motions ------------------------------------------------------

## Posture at time t between key postures: [[time, pose], ...]
static func _between(t: float, keys: Array) -> BodyPose:
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			return BodyPose.mix(keys[i - 1][1], keys[i][1], smoothstep(keys[i - 1][0], keys[i][0], t))
	return keys[-1][1]


static func _wave(t: float, shift := 0.0) -> float:
	return sin((t + shift) * TAU)


func _idle(t: float) -> BodyPose:
	var p := BodyPose.new()
	p.hips = Vector3(0.008 * _wave(t), 0.964 + 0.002 * _wave(t * 2.0), 0)
	p.spine = Vector3(1.5 + 0.8 * _wave(t * 2.0), 0, 0)
	p.neck = Vector3(1, 5.0 * _wave(t), 0)
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		p.wrist[side] = Vector3(s * 0.255, 0.925 + 0.003 * _wave(t * 2.0), -0.05)
		p.ankle[side].x = s * 0.115
	return p


## One leg of a step cycle. `p` runs from the heel strike (0) once around.
static func _step(pose: BodyPose, side: StringName, p: float, half: float, stance: float, lift: float, heel: float) -> void:
	p = fposmod(p, 1.0)
	var z: float
	var y := 0.0
	var pitch: float
	if p < stance:
		var u := p / stance
		z = lerpf(-half, half, u)
		pitch = lerpf(-16.0, 0.0, minf(u * 5.0, 1.0)) + heel * smoothstep(0.55, 1.0, u)
	else:
		var u := (p - stance) / (1.0 - stance)
		z = lerpf(half, -half, smoothstep(0.0, 1.0, u))
		y = lift * pow(sin(PI * u), 1.3) * (1.35 - 0.7 * u)
		pitch = lerpf(heel, -16.0, smoothstep(0.1, 0.9, u))
	var raised := sin(deg_to_rad(maxf(pitch, 0.0))) * 0.14
	pose.foot[side] = pitch
	pose.ankle[side] = Vector3(Humanoid.SIDES[side] * 0.085, 0.09 + y + raised, z + 0.02 - raised * 0.35)


func _walk(t: float) -> BodyPose:
	var p := BodyPose.new()
	p.hips = Vector3(0.014 * _wave(t, -0.02), 0.905 - 0.02 * cos(t * TAU * 2.0), -0.01)
	p.hips_turn = Basis(Vector3.UP, 0.1 * -cos(t * TAU))
	p.spine = Vector3(4, 11.0 * cos(t * TAU), 0)
	p.neck = Vector3(-2, -5.0 * cos(t * TAU), 0)
	_step(p, &"Left", t, 0.4, 0.56, 0.05, 42.0)
	_step(p, &"Right", t + 0.5, 0.4, 0.56, 0.05, 42.0)
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		var swing := cos(t * TAU) * -s  # the arm opposite to the leading foot
		p.wrist[side] = Vector3(s * 0.25, 0.93 + 0.04 * swing + 0.05 * absf(swing), 0.0 + 0.24 * swing * (-1.0))
		p.elbow[side] = Vector3(s * 0.25, 0, 1)
		var fingers := Vector3(0, -1, -0.25 - 0.45 * swing)
		p.hand[side] = Humanoid.hand(s, fingers, Vector3(-s, 0, 0))
		p.curl[side] = 0.38
	return p


func _run(t: float) -> BodyPose:
	var p := BodyPose.new()
	p.hips = Vector3(0.01 * _wave(t, -0.02), 0.9 + 0.035 * cos((t * 2.0 - 0.72) * TAU), -0.02)
	p.hips_turn = Basis(Vector3.UP, 0.16 * -cos(t * TAU))
	p.spine = Vector3(13, 17.0 * cos(t * TAU), 0)
	p.neck = Vector3(-8, -8.0 * cos(t * TAU), 0)
	_step(p, &"Left", t, 0.42, 0.36, 0.3, 58.0)
	_step(p, &"Right", t + 0.5, 0.42, 0.36, 0.3, 58.0)
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		var swing := cos(t * TAU) * -s
		p.with_torso = true
		p.wrist[side] = Vector3(s * (0.2 - 0.05 * swing), 1.12 + 0.13 * swing, -0.12 - 0.27 * swing)
		p.elbow[side] = Vector3(s * 0.35, -0.6, 1)
		p.hand[side] = Humanoid.hand(s, Vector3(-s * 0.15, 0.1 + 0.55 * swing, -1), Vector3(-s, 0, 0))
		p.curl[side] = 0.62
	return p


func _squat() -> BodyPose:
	var p := BodyPose.new()
	p.hips = Vector3(0, 0.34, 0.1)
	p.spine = Vector3(38, 0, 0)
	p.neck = Vector3(-26, 0, 0)
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		p.ankle[side] = Vector3(s * 0.15, 0.13, 0.06 if s > 0.0 else -0.12)
		p.foot[side] = 24.0 if s > 0.0 else 8.0
		p.knee[side] = Vector3(s * 0.45, 0.2, -1)
		p.wrist[side] = Vector3(s * 0.2, 0.52, -0.42)
		p.elbow[side] = Vector3(s, -0.5, 0.3)
		p.hand[side] = Humanoid.hand(s, Vector3(-s * 0.35, -0.6, -1), Vector3(-s, -0.4, 0))
	return p


func _crouch_idle(t: float) -> BodyPose:
	var p := _squat()
	p.hips.y += 0.004 * _wave(t)
	p.spine.x += _wave(t)
	return p


func _crouch_walk(t: float) -> BodyPose:
	var p := _squat()
	p.hips = Vector3(0.02 * _wave(t, -0.02), 0.42 - 0.012 * cos(t * TAU * 2.0), 0.08)
	p.spine.y = 8.0 * cos(t * TAU)
	_step(p, &"Left", t, 0.2, 0.6, 0.07, 28.0)
	_step(p, &"Right", t + 0.5, 0.2, 0.6, 0.07, 28.0)
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		p.ankle[side].x = s * 0.13
		p.wrist[side] += Vector3(0, 0.08, 0.1 * cos(t * TAU) * s)
	return p


func _ready_to_jump() -> BodyPose:
	var p := BodyPose.new()
	p.hips = Vector3(0, 0.78, 0.04)
	p.spine = Vector3(22, 0, 0)
	for side: StringName in Humanoid.SIDES:
		p.wrist[side] = Vector3(Humanoid.SIDES[side] * 0.27, 0.86, 0.2)
	return p


func _in_the_air() -> BodyPose:
	var p := BodyPose.new()
	p.hips = Vector3(0, 0.97, 0)
	p.spine = Vector3(8, 0, 0)
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		p.wrist[side] = Vector3(s * 0.42, 1.12, -0.18)
		p.hand[side] = Humanoid.hand(s, Vector3(s * 0.4, -0.3, -1), Vector3(-s * 0.4, -1, 0))
		p.ankle[side] = Vector3(s * 0.1, 0.26 if s < 0.0 else 0.18, -0.12 if s < 0.0 else 0.16)
		p.foot[side] = 28.0
	return p


func _jump(t: float) -> BodyPose:
	return _between(t, [[0.0, _ready_to_jump()], [0.45, BodyPose.new()], [1.0, _in_the_air()]])


func _fall(t: float) -> BodyPose:
	var p := _in_the_air()
	for side: StringName in Humanoid.SIDES:
		p.wrist[side].y += 0.03 * _wave(t)
	return p


func _land(t: float) -> BodyPose:
	return _between(t, [[0.0, _in_the_air()], [0.3, _ready_to_jump()], [1.0, BodyPose.new()]])


func _on_one_knee() -> BodyPose:
	var p := BodyPose.new()
	p.hips = Vector3(0, 0.52, 0.02)
	p.spine = Vector3(10, 0, 0)
	p.neck = Vector3(8, 0, 0)
	p.ankle[&"Right"] = Vector3(0.12, 0.17, 0.4)
	p.foot[&"Right"] = 62.0
	p.knee[&"Right"] = Vector3(0.12, -1, -0.45)
	p.ankle[&"Left"] = Vector3(-0.14, 0.09, -0.36)
	p.knee[&"Left"] = Vector3(-0.2, 1, -0.6)
	p.wrist[&"Left"] = Vector3(-0.17, 0.62, -0.36)
	p.hand[&"Left"] = Humanoid.hand(-1.0, Vector3(0.1, -0.35, -1), Vector3(0, -1, 0.3))
	p.elbow[&"Left"] = Vector3(-1, 0, 0.4)
	p.wrist[&"Right"] = Vector3(0.27, 0.5, -0.12)
	return p


func _kneel(t: float) -> BodyPose:
	var p := _on_one_knee()
	p.spine.x += _wave(t)
	p.neck.y = 4.0 * _wave(t)
	return p


## One or two hands stretched out to a point in front of the body.
func _reaching(at: Vector3, both := false, lean := 6.0) -> BodyPose:
	var p := BodyPose.new()
	p.spine = Vector3(lean, 0 if both else 10, 0)
	p.hips.z = lean * 0.0015
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		if s > 0.0 or both:
			p.wrist[side] = at * Vector3(s, 1, 1)
			p.hand[side] = Humanoid.hand(s, Vector3(-s * 0.1, 0.15, -1), Vector3(-s * 0.5, -1, 0))
			p.elbow[side] = Vector3(s * 0.6, -1, 0.3)
			p.curl[side] = 0.5
	return p


func _interact(t: float) -> BodyPose:
	return _between(t, [[0.0, BodyPose.new()], [0.3, _reaching(Vector3(0.12, 1.18, -0.48))], [0.5, _reaching(Vector3(0.12, 1.16, -0.46))], [1.0, BodyPose.new()]])


func _open_door(t: float) -> BodyPose:
	var pulled := _reaching(Vector3(0.24, 1.0, -0.22), false, 0.0)
	pulled.spine.y = -16.0
	pulled.ankle[&"Right"].z = 0.2
	return _between(t, [[0.0, BodyPose.new()], [0.2, _reaching(Vector3(0.14, 0.98, -0.5))], [0.65, pulled], [1.0, BodyPose.new()]])


func _close_door(t: float) -> BodyPose:
	var pushed := _reaching(Vector3(0.06, 1.05, -0.54), false, 12.0)
	pushed.ankle[&"Left"].z = -0.2
	return _between(t, [[0.0, BodyPose.new()], [0.2, _reaching(Vector3(0.22, 1.05, -0.3))], [0.6, pushed], [1.0, BodyPose.new()]])


func _open_lid(t: float) -> BodyPose:
	var low := _reaching(Vector3(0.24, 0.92, -0.42), true, 24.0)
	var high := _reaching(Vector3(0.24, 1.72, -0.36), true, -3.0)
	high.neck = Vector3(-14, 0, 0)
	return _between(t, [[0.0, BodyPose.new()], [0.18, low], [0.7, high], [1.0, BodyPose.new()]])


func _close_lid(t: float) -> BodyPose:
	var high := _reaching(Vector3(0.22, 1.72, -0.38), true, 0.0)
	var low := _reaching(Vector3(0.24, 0.95, -0.44), true, 26.0)
	return _between(t, [[0.0, BodyPose.new()], [0.2, high], [0.7, low], [1.0, BodyPose.new()]])


## Bent over the engine bay, one hand on the edge.
func _bent_over(lean := 30.0) -> BodyPose:
	var p := BodyPose.new()
	p.hips = Vector3(0, 0.93, 0.1)
	p.spine = Vector3(lean, 0, 0)
	p.neck = Vector3(14, 0, 0)
	p.ankle[&"Left"].z = -0.06
	p.ankle[&"Right"].z = 0.12
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		p.wrist[side] = Vector3(s * 0.2, 0.98, -0.5)
		p.elbow[side] = Vector3(s, -0.7, 0.3)
		p.hand[side] = Humanoid.hand(s, Vector3(-s * 0.25, -0.35, -1), Vector3(-s * 0.5, -1, 0))
		p.curl[side] = 0.5
	return p


func _inspect(t: float) -> BodyPose:
	var p := _bent_over(34.0)
	p.spine.y = 7.0 * _wave(t)
	p.neck.y = 16.0 * _wave(t, 0.08)
	p.wrist[&"Right"] = Vector3(0.22, 1.12, -0.32)
	p.hand[&"Right"] = Humanoid.hand(1.0, Vector3(-0.6, 0.8, -0.4), Vector3(-0.5, -0.2, 1))
	return p


func _check_oil(t: float) -> BodyPose:
	var grab := _bent_over(32.0)
	var look := _bent_over(10.0)
	look.neck = Vector3(4, -8, 0)
	look.wrist[&"Right"] = Vector3(0.14, 1.34, -0.4)
	look.hand[&"Right"] = Humanoid.hand(1.0, Vector3(-0.7, 0.3, -0.7), Vector3(-0.6, -0.2, 0.6))
	return _between(t, [[0.0, BodyPose.new()], [0.2, grab], [0.5, look], [0.8, look], [1.0, grab]])


func _hands_at_work(p: BodyPose, t: float) -> BodyPose:
	p.wrist[&"Right"] += Vector3(0.05 * _wave(t), 0.03 * _wave(t, 0.25), 0)
	p.wrist[&"Left"] += Vector3(0.012 * _wave(t, 0.5), 0, 0.01 * _wave(t))
	p.spine.y += 3.0 * _wave(t)
	return p


func _repair(t: float) -> BodyPose:
	return _hands_at_work(_bent_over(30.0), t)


func _kneel_repair(t: float) -> BodyPose:
	var p := _on_one_knee()
	p.spine = Vector3(26, 0, 0)
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		p.wrist[side] = Vector3(s * 0.15, 0.55, -0.5)
		p.elbow[side] = Vector3(s, -0.6, 0.3)
		p.hand[side] = Humanoid.hand(s, Vector3(-s * 0.25, -0.1, -1), Vector3(-s, -0.4, 0))
		p.curl[side] = 0.6
	return _hands_at_work(p, t)


func _one_handed(p: BodyPose, t: float, height: float) -> BodyPose:
	p.wrist[&"Right"] = Vector3(0.16 + 0.07 * _wave(t), height + 0.05 * _wave(t, 0.25), -0.46)
	p.hand[&"Right"] = Humanoid.hand(1.0, Vector3(-0.2, 0.2, -1), Vector3(-1, -0.2, 0))
	p.elbow[&"Right"] = Vector3(0.8, -0.8, 0.3)
	p.curl[&"Right"] = 0.75
	p.spine.y = 8.0 + 4.0 * _wave(t)
	return p


func _tool_use(t: float) -> BodyPose:
	var p := _bent_over(16.0)
	p.wrist[&"Left"] = Vector3(-0.2, 1.0, -0.42)
	return _one_handed(p, t, 1.08)


func _kneel_tool_use(t: float) -> BodyPose:
	var p := _on_one_knee()
	p.spine.x = 20.0
	return _one_handed(p, t, 0.62)


func _pour(t: float) -> BodyPose:
	var p := _bent_over(14.0)
	p.wrist[&"Right"] = Vector3(0.12, 1.16 + 0.01 * _wave(t), -0.44)
	p.hand[&"Right"] = Humanoid.hand(1.0, Vector3(-0.4, -0.2, -1), Vector3(-1, -0.3, 0))
	p.curl[&"Right"] = 0.75
	p.wrist[&"Left"] = Vector3(-0.08, 1.02, -0.44)
	return p


## Behind the steering wheel. The feet are on the pedals, the game moves the hands.
static func seated() -> BodyPose:
	var p := BodyPose.new()
	p.hips = Vector3(0, 0.45, 0.1)
	p.spine = Vector3(-7, 0, 0)
	p.neck = Vector3(7, 0, 0)
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		p.ankle[side] = Vector3(s * 0.13, 0.27, -0.6)
		p.foot[side] = -30.0
		p.knee[side] = Vector3(s * 0.25, 1, -0.3)
		p.wrist[side] = Vector3(s * 0.17, 0.92, -0.3)
		p.elbow[side] = Vector3(s * 0.6, -1, 0.2)
		p.hand[side] = Humanoid.hand(s, Vector3(-s * 0.3, 0.6, -1), Vector3(-s, 0, -0.2))
		p.curl[side] = 0.7
	return p


## Eyes of the seated person, relative to the character's origin.
static func seated_eye() -> Vector3:
	var p := seated().solve()
	return p.places[&"Head"] + p.turns[&"Head"] * Vector3(0, 0.11, -0.087)


func _drive(t: float) -> BodyPose:
	var p := seated()
	p.neck.y = 2.0 * _wave(t)
	return p


## Getting in on the left side of a car. The *_right motions are its mirror image.
func _enter_vehicle(t: float) -> BodyPose:
	var handle := _reaching(Vector3(0.14, 0.98, -0.46))
	var stand := BodyPose.new()
	stand.wrist[&"Left"] = Vector3(-0.3, 1.2, -0.35)
	var duck := BodyPose.new()
	duck.hips = Vector3(0.02, 0.64, 0.12)
	duck.spine = Vector3(48, 0, 14)
	duck.neck = Vector3(-10, 0, 0)
	duck.ankle[&"Right"] = Vector3(0.2, 0.3, -0.42)
	duck.wrist[&"Right"] = Vector3(0.2, 0.95, -0.4)
	duck.wrist[&"Left"] = Vector3(-0.28, 1.05, -0.3)
	var drop := seated()
	drop.hips.y = 0.46
	drop.spine = Vector3(34, 0, 6)
	drop.ankle[&"Left"] = Vector3(-0.32, 0.34, -0.38)
	return _between(t, [[0.0, BodyPose.new()], [0.13, handle], [0.32, stand], [0.5, duck], [0.74, drop], [1.0, seated()]])


func _exit_vehicle(t: float) -> BodyPose:
	var out := seated()
	out.hips.y = 0.54
	out.spine = Vector3(20, 6, 8)
	out.ankle[&"Left"] = Vector3(-0.34, 0.12, -0.36)
	out.foot[&"Left"] = 0.0
	var rise := BodyPose.new()
	rise.hips = Vector3(0, 0.74, 0.1)
	rise.spine = Vector3(32, 0, 0)
	rise.ankle[&"Right"] = Vector3(0.18, 0.2, -0.3)
	return _between(t, [[0.0, seated()], [0.3, out], [0.62, rise], [1.0, BodyPose.new()]])


func _enter_vehicle_right(t: float) -> BodyPose:
	return _enter_vehicle(t).mirrored()


func _exit_vehicle_right(t: float) -> BodyPose:
	return _exit_vehicle(t).mirrored()
