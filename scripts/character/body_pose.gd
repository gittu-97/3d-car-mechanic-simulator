class_name BodyPose
extends RefCounted
## One posture of a person, described by what matters: hips, spine, where hands and feet are.
## `solve()` turns that into a rotation for every bone of the Humanoid skeleton.

var hips := Vector3(0, 0.955, 0)
var hips_turn := Basis.IDENTITY
var spine := Vector3.ZERO  ## degrees: lean forward, turn left, bend right; shared by three bones
var neck := Vector3.ZERO  ## the same for neck and head
var wrist: Dictionary[StringName, Vector3] = {&"Left": Vector3(-0.25, 0.915, -0.03), &"Right": Vector3(0.25, 0.915, -0.03)}
var hand: Dictionary[StringName, Basis] = {}  ## empty: hanging down, palm inwards
var elbow: Dictionary[StringName, Vector3] = {&"Left": Vector3(-0.35, 0, 1), &"Right": Vector3(0.35, 0, 1)}
var with_torso := false  ## hand positions move and turn with the chest
var ankle: Dictionary[StringName, Vector3] = {&"Left": Vector3(-0.1, 0.09, 0.025), &"Right": Vector3(0.1, 0.09, 0.025)}
var foot: Dictionary[StringName, float] = {&"Left": 0.0, &"Right": 0.0}  ## degrees, heel up
var knee: Dictionary[StringName, Vector3] = {&"Left": Vector3(-0.12, 0, -1), &"Right": Vector3(0.12, 0, -1)}
var curl: Dictionary[StringName, float] = {&"Left": 0.3, &"Right": 0.3}  ## 0 flat .. 1 fist

var turns: Dictionary[StringName, Basis] = {}  ## result
var places: Dictionary[StringName, Vector3] = {}


static func degrees(v: Vector3) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(v.y)) * Basis(Vector3.RIGHT, deg_to_rad(-v.x)) * Basis(Vector3.FORWARD, deg_to_rad(v.z))


## A posture between two others.
static func mix(a: BodyPose, b: BodyPose, t: float) -> BodyPose:
	var c := BodyPose.new()
	c.hips = a.hips.lerp(b.hips, t)
	c.hips_turn = a.hips_turn.slerp(b.hips_turn, t)
	c.spine = a.spine.lerp(b.spine, t)
	c.neck = a.neck.lerp(b.neck, t)
	c.with_torso = a.with_torso and b.with_torso
	for side: StringName in Humanoid.SIDES:
		c.wrist[side] = a.wrist[side].lerp(b.wrist[side], t)
		c.elbow[side] = a.elbow[side].lerp(b.elbow[side], t)
		c.ankle[side] = a.ankle[side].lerp(b.ankle[side], t)
		c.foot[side] = lerpf(a.foot[side], b.foot[side], t)
		c.knee[side] = a.knee[side].lerp(b.knee[side], t)
		c.curl[side] = lerpf(a.curl[side], b.curl[side], t)
		c.hand[side] = a.palm(side).orthonormalized().slerp(b.palm(side).orthonormalized(), t)
	return c


## The same posture with left and right swapped.
func mirrored() -> BodyPose:
	const FLIP := Vector3(-1, 1, 1)
	var c := BodyPose.new()
	c.hips = hips * FLIP
	c.hips_turn = _flip(hips_turn)
	c.spine = spine * Vector3(1, -1, -1)
	c.neck = neck * Vector3(1, -1, -1)
	c.with_torso = with_torso
	for side: StringName in Humanoid.SIDES:
		var other := &"Right" if side == &"Left" else &"Left"
		c.wrist[side] = wrist[other] * FLIP
		c.elbow[side] = elbow[other] * FLIP
		c.ankle[side] = ankle[other] * FLIP
		c.foot[side] = foot[other]
		c.knee[side] = knee[other] * FLIP
		c.curl[side] = curl[other]
		c.hand[side] = _flip(palm(other))
	return c


static func _flip(b: Basis) -> Basis:
	return Basis(b.x * Vector3(1, -1, -1), b.y * Vector3(-1, 1, 1), b.z * Vector3(-1, 1, 1))


func palm(side: StringName) -> Basis:
	var s: float = Humanoid.SIDES[side]
	return hand.get(side, Humanoid.hand(s, Vector3(0, -1, -0.12), Vector3(-s, 0, 0)))


func _put(id: StringName, rotation: Basis) -> void:
	var above := Humanoid.parent[id]
	if above == &"":
		places[id] = hips
	else:
		places[id] = _end(above, id)
	turns[id] = rotation


func _end(id: StringName, child: StringName) -> Vector3:
	return places[id] + turns[id] * (Humanoid.at[child] - Humanoid.at[id])


func solve() -> BodyPose:
	_put(&"Hips", hips_turn)
	var third := degrees(spine / 3.0)
	_put(&"Spine", hips_turn * third)
	_put(&"Chest", turns[&"Spine"] * third)
	_put(&"UpperChest", turns[&"Chest"] * third)
	_put(&"Neck", turns[&"UpperChest"] * degrees(neck * 0.4))
	_put(&"Head", turns[&"Neck"] * degrees(neck * 0.6))
	var chest := turns[&"UpperChest"]
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		_put(side + "Shoulder", chest)
		var shoulder := _end(side + "Shoulder", side + "UpperArm")
		var goal := wrist[side]
		var turn := palm(side)
		var pole := elbow[side]
		if with_torso:
			goal = places[&"UpperChest"] + chest * (goal - Humanoid.at[&"UpperChest"])
			turn = chest * turn
			pole = chest * pole
		var bend := Humanoid.joint(shoulder, goal, Humanoid.UPPER_ARM, Humanoid.LOWER_ARM, pole)
		goal = bend + (goal - bend).normalized() * Humanoid.LOWER_ARM
		var arm := Humanoid.arm(s, shoulder, bend, goal, turn)
		_put(side + "UpperArm", arm[0])
		_put(side + "LowerArm", arm[1])
		_put(side + "Hand", turn)
		curl_fingers(turns, side, turn, curl[side])
		var hip := _end(&"Hips", side + "UpperLeg")
		var bent := Humanoid.joint(hip, ankle[side], Humanoid.UPPER_LEG, Humanoid.LOWER_LEG, knee[side])
		var rest_upper := Humanoid.at[side + "LowerLeg"] - Humanoid.at[side + "UpperLeg"]
		var rest_lower := Humanoid.at[side + "Foot"] - Humanoid.at[side + "LowerLeg"]
		var forward := knee[side]
		_put(side + "UpperLeg", Humanoid.frame(bent - hip, forward) * Humanoid.frame(rest_upper, Vector3.FORWARD).inverse())
		_put(side + "LowerLeg", Humanoid.frame(ankle[side] - bent, forward) * Humanoid.frame(rest_lower, Vector3.FORWARD).inverse())
		var sole := Basis(Vector3.RIGHT, deg_to_rad(-foot[side]))
		_put(side + "Foot", sole)
		_put(side + "Toes", Basis(Vector3.RIGHT, deg_to_rad(-minf(foot[side], 0.0) if foot[side] < 0.0 else -foot[side] * 0.35)))
	return self


## Bends the fingers around the palm. The thumb closes against them.
static func curl_fingers(into: Dictionary[StringName, Basis], side: StringName, palm: Basis, amount: float) -> void:
	var s: float = Humanoid.SIDES[side]
	for finger: StringName in Humanoid.FINGERS:
		var bent := palm
		if finger == &"Thumb":
			var angle := amount * 0.62
			for part: String in ["Metacarpal", "Proximal", "Distal"]:
				bent = bent * Basis(Vector3(0.45 * s, -0.25, -0.6).normalized(), angle * s * 0.9) * Basis(Vector3.UP, angle * s * -0.5)
				into[side + finger + part] = bent
			continue
		var spread := {&"Index": 0.95, &"Middle": 1.0, &"Ring": 1.05, &"Little": 1.1}
		for data: Array in [["Proximal", 1.25], ["Intermediate", 1.55], ["Distal", 0.95]]:
			bent = bent * Basis(Vector3.FORWARD, s * float(data[1]) * amount * float(spread[finger]))
			into[side + finger + data[0]] = bent
