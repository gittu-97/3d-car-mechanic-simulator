class_name ArmIK
extends SkeletonModifier3D
## Brings the hands to given places after the animation has been applied, so that they really
## touch tools, handles and the steering wheel.


class Goal:
	var wrist := Vector3.ZERO  ## world space
	var turn := Basis.IDENTITY  ## of the hand, world space, as a turn from the T-pose
	var weight := 0.0
	var pole := Vector3.DOWN  ## direction of the elbow, world space
	var curl := -1.0  ## 0 flat .. 1 fist, below 0 leaves the fingers to the animation


const NECK_SHARE := 0.6  ## of a lean that the neck takes back, to keep looking ahead

var rig: CharacterRig
var lean := 0.0  ## radians the upper body bends forward to reach further
var goals: Dictionary[StringName, Goal] = {&"Left": Goal.new(), &"Right": Goal.new()}


## Puts the palm of a hand around a point.
func grip(side: StringName, palm: Vector3, turn: Basis, weight: float, curl := 0.75, pole := Vector3.DOWN) -> void:
	var s: float = Humanoid.SIDES[side]
	var goal := goals[side]
	goal.turn = turn.orthonormalized()
	goal.wrist = palm - goal.turn * (Humanoid.PALM * Vector3(s, 1, 1))
	goal.weight = weight
	goal.curl = curl
	goal.pole = pole


func release(side: StringName) -> void:
	goals[side].weight = 0.0
	goals[side].curl = -1.0


## Where a point of the upper body is once the lean is applied.
func leaned(point: Vector3) -> Vector3:
	var pivot := rig.bone_position(&"Spine")
	return pivot + _lean_turn(lean) * (point - pivot)


func _lean_turn(angle: float) -> Basis:
	return Basis(rig.global_basis.x.normalized(), -angle)


func _process_modification_with_delta(_dt: float) -> void:
	if lean > 0.001:
		_turn_bone(&"Spine", _lean_turn(lean) * rig.bone_turn(&"Spine"))
		if rig.bones.has(&"Neck"):
			_turn_bone(&"Neck", _lean_turn(-lean * NECK_SHARE) * rig.bone_turn(&"Neck"))
	for side in goals:
		if goals[side].weight > 0.001:
			_reach(side, goals[side])
		elif goals[side].curl >= 0.0:
			_close_hand(side, rig.bone_turn(side + "Hand"), goals[side].curl)


func _reach(side: StringName, goal: Goal) -> void:
	var s: float = Humanoid.SIDES[side]
	var upper: StringName = side + "UpperArm"
	var lower: StringName = side + "LowerArm"
	var hand: StringName = side + "Hand"
	var shoulder := rig.bone_position(upper)
	var first := shoulder.distance_to(rig.bone_position(lower))
	var second := rig.bone_position(lower).distance_to(rig.bone_position(hand))
	var wrist := rig.bone_position(hand).lerp(goal.wrist, goal.weight)
	var turn := Basis(Quaternion(rig.bone_turn(hand)).slerp(Quaternion(goal.turn), goal.weight))
	var body := rig.global_basis.orthonormalized()
	var elbow := Humanoid.joint(shoulder, wrist, first, second, goal.pole)
	wrist = elbow + (wrist - elbow).normalized() * second
	var back := body.inverse()
	var arm := Humanoid.arm(s, back * shoulder, back * elbow, back * wrist, back * turn)
	_turn_bone(upper, body * arm[0])
	_turn_bone(lower, body * arm[1])
	_turn_bone(hand, turn)
	if goal.curl >= 0.0:
		_close_hand(side, turn, goal.curl)


func _close_hand(side: StringName, turn: Basis, curl: float) -> void:
	var fingers: Dictionary[StringName, Basis] = {}
	BodyPose.curl_fingers(fingers, side, turn, curl)
	for id in fingers:
		if rig.bones.has(id):
			_turn_bone(id, fingers[id])


func _turn_bone(id: StringName, turn: Basis) -> void:
	var skeleton := get_skeleton()
	var i := rig.bones[id]
	var above := skeleton.get_bone_parent(i)
	var base := skeleton.get_bone_global_pose(above).basis.orthonormalized() if above >= 0 else Basis.IDENTITY
	skeleton.set_bone_pose_rotation(i, Quaternion((base.inverse() * rig.bone_basis(id, turn)).orthonormalized()))
