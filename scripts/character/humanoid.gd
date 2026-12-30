class_name Humanoid
extends RefCounted
## The skeleton that all motions are written for: a 1.80 m person in T-pose, facing -Z.
## Every rotation is a *delta from the T-pose* in body space, so motions know nothing about
## the bone axes of a model. CharacterRig translates them to whatever model is loaded.

const SIDES := {&"Left": -1.0, &"Right": 1.0}
const FINGERS := [&"Thumb", &"Index", &"Middle", &"Ring", &"Little"]
const UPPER_ARM := 0.283
const LOWER_ARM := 0.26
const UPPER_LEG := 0.43
const LOWER_LEG := 0.4114
const PALM := Vector3(0.088, -0.03, 0.0)  ## from the right wrist to the middle of a grip

static var names: Array[StringName] = []  ## parents come first
static var parent: Dictionary[StringName, StringName] = {}
static var at: Dictionary[StringName, Vector3] = {}
static var _aliases: Dictionary[String, StringName] = {}


static func _static_init() -> void:
	_bone(&"Hips", &"", Vector3(0, 0.97, 0))
	_bone(&"Spine", &"Hips", Vector3(0, 1.07, 0.005))
	_bone(&"Chest", &"Spine", Vector3(0, 1.19, 0.01))
	_bone(&"UpperChest", &"Chest", Vector3(0, 1.31, 0.015))
	_bone(&"Neck", &"UpperChest", Vector3(0, 1.49, 0.02))
	_bone(&"Head", &"Neck", Vector3(0, 1.585, 0.002))
	var lengths := {&"Index": [0.81, 0.046, 0.027, -0.008], &"Middle": [0.815, 0.05, 0.031, 0.013], &"Ring": [0.813, 0.046, 0.029, 0.034], &"Little": [0.808, 0.036, 0.021, 0.054]}
	for side: StringName in SIDES:
		var s: float = SIDES[side]
		_bone(side + "Shoulder", &"UpperChest", Vector3(s * 0.03, 1.44, 0.01))
		_bone(side + "UpperArm", side + "Shoulder", Vector3(s * 0.182, 1.44, 0.02))
		_bone(side + "LowerArm", side + "UpperArm", Vector3(s * 0.465, 1.44, 0.02))
		_bone(side + "Hand", side + "LowerArm", Vector3(s * 0.725, 1.44, 0.02))
		_bone(side + "ThumbMetacarpal", side + "Hand", Vector3(s * 0.748, 1.43, -0.002))
		_bone(side + "ThumbProximal", side + "ThumbMetacarpal", Vector3(s * 0.785, 1.42, -0.03))
		_bone(side + "ThumbDistal", side + "ThumbProximal", Vector3(s * 0.815, 1.414, -0.048))
		for finger: StringName in lengths:
			var l: Array = lengths[finger]
			_bone(side + finger + "Proximal", side + "Hand", Vector3(s * l[0], 1.438, l[3]))
			_bone(side + finger + "Intermediate", side + finger + "Proximal", Vector3(s * (l[0] + l[1]), 1.438, l[3]))
			_bone(side + finger + "Distal", side + finger + "Intermediate", Vector3(s * (l[0] + l[1] + l[2]), 1.438, l[3]))
		_bone(side + "UpperLeg", &"Hips", Vector3(s * 0.095, 0.93, 0))
		_bone(side + "LowerLeg", side + "UpperLeg", Vector3(s * 0.1, 0.5, -0.008))
		_bone(side + "Foot", side + "LowerLeg", Vector3(s * 0.1, 0.09, 0.025))
		_bone(side + "Toes", side + "Foot", Vector3(s * 0.108, 0.03, -0.105))


static func _bone(id: StringName, above: StringName, position: Vector3) -> void:
	names.append(id)
	parent[id] = above
	at[id] = position


# --- Names used by other tools ----------------------------------------------

## Recognises the bone names of Mixamo, Unreal, Unity, VRM, Rigify, Biped and similar rigs.
static func recognise(bone: String) -> StringName:
	if _aliases.is_empty():
		for id in names:
			_aliases[String(id).to_lower()] = id
		for data: Array in [["hips", "pelvis hip root_hip"], ["spine", "spine_01 spine0 abdomen waist"], ["chest", "spine1 spine_02 torso"],
				["upperchest", "spine2 spine_03 spine3 spine_04 spine_05"], ["neck", "neck_01 neck1"], ["head", ""],
				["#shoulder", "clavicle collar"], ["#upperarm", "arm upper_arm uparm"], ["#lowerarm", "forearm lower_arm"], ["#hand", "wrist"],
				["#upperleg", "upleg thigh upper_leg"], ["#lowerleg", "leg calf shin lower_leg knee"], ["#foot", "ankle"], ["#toes", "toebase ball toe toe0"],
				["#thumbmetacarpal", "handthumb1 thumb_01 thumb1"], ["#thumbproximal", "handthumb2 thumb_02 thumb2"], ["#thumbdistal", "handthumb3 thumb_03 thumb3"]]:
			for alias: String in (data[1] as String).split(" ", false):
				_alias(alias, data[0])
		for finger: String in ["index", "middle", "ring", "little"]:
			for word: String in ([finger, "pinky"] if finger == "little" else [finger]):
				for i in 3:
					for pattern: String in ["hand%s%d", "%s_0%d", "%s%d", "f_%s_0%d"]:
						_alias(pattern % [word, i + 1], "#" + finger + ["proximal", "intermediate", "distal"][i])
	var clean := bone.to_lower().replace("mixamorig", "").replace("bip001", "").replace("bip01", "").replace("def-", "").replace("j_bip_", "").replace(" ", "_")
	var colon := clean.rfind(":")
	if colon >= 0:
		clean = clean.substr(colon + 1)
	clean = clean.trim_prefix("_").trim_prefix("c_")
	var side := ""
	for mark: Array in [["left", "left"], ["right", "right"]]:
		if clean.contains(mark[0]):
			side = mark[1]
			clean = clean.replace(mark[0], "")
	if side == "":
		for mark: Array in [["l", "left"], ["r", "right"]]:
			for form: String in ["_%s", ".%s", "-%s"]:
				if clean.ends_with(form % mark[0]):
					side = mark[1]
					clean = clean.left(-2)
			if side == "" and clean.begins_with(mark[0] + "_"):
				side = mark[1]
				clean = clean.substr(2)
	clean = clean.trim_prefix("_").trim_suffix("_").trim_suffix(".")
	return _aliases.get(side + clean, &"")


static func _alias(alias: String, id: String) -> void:
	for side: String in (["left", "right"] if id.begins_with("#") else [""]):
		var target := _aliases[side + id.trim_prefix("#")]
		_aliases[side + alias] = target


# --- Mathematics ------------------------------------------------------------

## Right-handed frame with x along `along` and z as close to `towards` as possible.
static func frame(along: Vector3, towards: Vector3) -> Basis:
	var x := along.normalized()
	var y := towards.cross(x)
	if y.length_squared() < 1e-8:
		y = (Vector3.UP if absf(x.y) < 0.9 else Vector3.RIGHT).cross(x)
	y = y.normalized()
	return Basis(x, y, x.cross(y))


static func turn(from: Vector3, to: Vector3) -> Basis:
	var a := from.normalized()
	var b := to.normalized()
	if a.dot(b) > 0.99999:
		return Basis.IDENTITY
	if a.dot(b) < -0.99999:
		return Basis(a.cross(Vector3.UP if absf(a.y) < 0.9 else Vector3.RIGHT).normalized(), PI)
	return Basis(Quaternion(a, b))


## Where the elbow or knee goes when the limb reaches from `start` to `goal`.
static func joint(start: Vector3, goal: Vector3, first: float, second: float, pole: Vector3) -> Vector3:
	var way := goal - start
	var distance := clampf(way.length(), absf(first - second) + 0.005, (first + second) * 0.998)
	var along := way.normalized() if way.length() > 0.001 else Vector3.DOWN
	var aside := pole - along * pole.dot(along)
	if aside.length_squared() < 1e-6:
		aside = Vector3.UP - along * along.y
	var reach := (first * first - second * second + distance * distance) / (2.0 * distance)
	return start + along * reach + aside.normalized() * sqrt(maxf(first * first - reach * reach, 0.0))


## Rotation of a hand from where its fingers point and where its palm looks.
static func hand(side: float, fingers: Vector3, palm: Vector3) -> Basis:
	var x := fingers.normalized() * side
	var y := -(palm - x * palm.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


## Rotation of a hand around a handle. `back` is the direction from the working end of the
## tool to its grip, `fingers` roughly where the forearm points.
static func grip(side: float, back: Vector3, fingers: Vector3) -> Basis:
	var z := back.normalized()
	var x := fingers - z * fingers.dot(z)
	if x.length_squared() < 1e-6:
		x = Vector3.FORWARD - z * z.dot(Vector3.FORWARD) if absf(z.z) < 0.9 else Vector3.LEFT * side
	x = x.normalized() * side
	return Basis(x, z.cross(x), z)


## Rotations of upper arm and forearm for shoulder, elbow and wrist positions. The forearm
## takes half of the twist of the hand, as real ones do.
static func arm(side: float, shoulder: Vector3, elbow: Vector3, wrist: Vector3, hand_basis: Basis) -> Array[Basis]:
	var rest := frame(Vector3.RIGHT * side, Vector3.BACK).inverse()
	var upper := elbow - shoulder
	var lower := wrist - elbow
	var axis := upper.cross(lower)
	var point := (-lower.normalized() + upper.normalized()) if axis.length() > 0.004 else Vector3.BACK
	var a := frame(upper, point) * rest
	var b := frame(lower, point) * rest
	var relative := Quaternion((b.inverse() * hand_basis).orthonormalized())
	var twist := 2.0 * atan2(relative.x, relative.w)
	b = b * Basis(Vector3.RIGHT, wrapf(twist, -PI, PI) * 0.5)
	return [a, b]
