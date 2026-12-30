class_name PersonModel
extends Node3D
## Townsperson with recorded motions. Feet at y = 0, looks towards -Z.
## Figures and motions come from Microsoft's Rocketbox library (tools/build_people.gd).

const FOLDER := "res://assets/characters/people/"
const WOMEN: Array[StringName] = [&"female_adult_01", &"female_adult_05", &"female_adult_08", &"female_adult_09", &"female_adult_13", &"business_female_01"]
const MEN: Array[StringName] = [&"male_adult_03", &"male_adult_04", &"male_adult_08", &"male_adult_12", &"male_adult_14", &"male_adult_16"]
const RUNS := 2.4  ## m/s
const STANDS := 0.15
const BLEND := 0.25  ## seconds from one motion to the next

var umbrella: MeshInstance3D
var figure := &""
var motion := &""
var _bones: Skeleton3D
var _player: AnimationPlayer
var _woman := false
static var _umbrella_mesh: ArrayMesh
static var _motions: AnimationLibrary
static var _fingers: Dictionary[StringName, Quaternion] = {}  ## they keep still, so they are set only once
static var _last := -1


## Without a name, everybody in town gets their turn before somebody appears twice.
func setup(rng: RandomNumberGenerator, who := &"") -> void:
	if who == &"":
		_last += 1
		var pair := (_last / 2) % MEN.size()
		who = WOMEN[pair] if _last % 2 == 0 else MEN[pair]
	figure = who
	_woman = who in WOMEN
	var model: Node3D = (load(FOLDER + who + ".scn") as PackedScene).instantiate()
	model.rotation.y = PI  # models look towards +Z
	add_child(model)
	_bones = model.get_node("Skeleton3D")
	var body := _bones.get_node("Body") as MeshInstance3D
	body.visibility_range_end = 150.0
	for i in body.mesh.get_surface_count():
		Surfaces.skin(body.mesh.surface_get_material(i))
	if _motions == null:
		_load_motions()
	for bone in _fingers:
		_turn(bone, _fingers[bone])
	_player = AnimationPlayer.new()
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_player.add_animation_library(&"", _motions)
	model.add_child(_player)
	umbrella = MeshInstance3D.new()
	umbrella.mesh = _umbrella()
	umbrella.position = Vector3(0.2, 1.1, -0.2)
	umbrella.visible = false
	umbrella.visibility_range_end = 150.0
	add_child(umbrella)
	stand()
	_player.advance(rng.randf() * 10.0)  # not everybody breathes at the same time


static func _load_motions() -> void:
	var source := (load(FOLDER + "motions.scn") as PackedScene).instantiate()
	var all := (source.get_node("AnimationPlayer") as AnimationPlayer).get_animation_library(&"")
	_motions = AnimationLibrary.new()
	for id: StringName in [&"idle_m", &"idle_f", &"walk_m", &"walk_f", &"run_m"]:
		var clip := all.get_animation(id).duplicate() as Animation
		clip.set_meta(&"stride", all.get_animation(id).get_meta(&"stride"))
		for track in range(clip.get_track_count() - 1, -1, -1):
			if clip.track_get_key_count(track) == 1:
				if id == &"idle_m":
					_fingers[clip.track_get_path(track).get_concatenated_subnames()] = clip.track_get_key_value(track, 0)
				clip.remove_track(track)
		_motions.add_animation(id, clip)
	source.free()


## Somebody standing behind a counter, looking towards +Z.
static func clerk(parent: Node3D, at: Vector3, who: StringName) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(at)
	var person := PersonModel.new()
	parent.add_child(person)
	person.setup(rng, who)
	person.position = at
	person.rotation.y = PI
	person._player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	var seen := VisibleOnScreenEnabler3D.new()  # moves only while somebody looks
	seen.aabb = AABB(Vector3(-0.5, 0, -0.5), Vector3(1, 1.9, 1))
	person.add_child(seen)
	seen.enable_node_path = seen.get_path_to(person._player)


static func _umbrella() -> ArrayMesh:
	if _umbrella_mesh == null:
		var b := MeshBuilder.new()
		b.tinted(Color(0.1, 0.1, 0.11)).cylinder(Vector3(0, 0.45, 0), Vector3.UP, 0.009, 1.0, 6)
		b.tinted(Color(0.13, 0.16, 0.24)).lathe(PackedVector2Array([Vector2(0.56, 0.72), Vector2(0.48, 0.83), Vector2(0.28, 0.93), Vector2(0, 0.98)]), Vector3.ZERO, Vector3.UP, 10)
		_umbrella_mesh = b.mesh(MeshBuilder.painted(0.8))
	return _umbrella_mesh


## Goes on with the motion that fits `speed` (m/s). The steps are as quick as the way needs.
func move(speed: float, dt: float) -> void:
	var next := &"run_m"
	if speed < STANDS:
		next = &"idle_f" if _woman else &"idle_m"
	elif speed < RUNS:
		next = &"walk_f" if _woman else &"walk_m"
	if next != motion:
		_player.play(next, BLEND if motion != &"" else 0.0)
		motion = next
	var clip := _motions.get_animation(next)
	var stride := float(clip.get_meta(&"stride")) * scale.y
	_player.advance(dt * (speed * clip.length / stride if stride > 0.0 else 1.0))
	if umbrella.visible:
		_turn("RightShoulder", Quaternion(Vector3.BACK, 0.12))
		_turn("RightUpperArm", Quaternion(Vector3.RIGHT, -0.45) * Quaternion(Vector3.BACK, 1.33))
		_turn("RightLowerArm", Quaternion(Vector3.UP, 1.75))


func _turn(bone: String, turn: Quaternion) -> void:
	_bones.set_bone_pose_rotation(_bones.find_bone(bone), turn)


func stand() -> void:
	move(0.0, 0.0)
