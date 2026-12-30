class_name CharacterAnimationController
extends Node
## Owns the AnimationTree of the character: a state machine whose states get their clips from
## MotionLibrary. Decides every frame which state fits what the player is doing, and passes
## the events inside the clips on to the systems that do the real work.

signal event(id: StringName)
signal state_changed(id: StringName)

const FADE := 0.18
const WALK_STRIDE := 1.75  ## metres for two steps
const RUN_STRIDE := 3.4
const CROUCH_STRIDE := 0.95

## State -> motion. Move and Crouch blend several motions by speed.
const STATES := {
	&"Move": &"", &"Crouch": &"",
	&"Jump": &"jump", &"Fall": &"fall", &"Land": &"land", &"Kneel": &"kneel",
	&"Interact": &"interact", &"OpenDoor": &"open_door", &"CloseDoor": &"close_door",
	&"OpenLid": &"open_lid", &"CloseLid": &"close_lid", &"Inspect": &"inspect", &"CheckOil": &"check_oil",
	&"Repair": &"repair", &"KneelRepair": &"kneel_repair", &"ToolUse": &"tool_use", &"KneelToolUse": &"kneel_tool_use",
	&"Pour": &"pour", &"EnterVehicle": &"enter_vehicle", &"ExitVehicle": &"exit_vehicle",
	&"EnterVehicleRight": &"enter_vehicle_right", &"ExitVehicleRight": &"exit_vehicle_right", &"Drive": &"drive",
}

var tree: AnimationTree
var motions: MotionLibrary
var state := &"Move"
var player: Player
var speed := 0.0  ## of the feet over the ground, negative backwards
var _playback: AnimationNodeStateMachinePlayback
var _once := &""  ## state played once, then back to normal
var _once_left := 0.0
var _once_age := 0.0
var _air := 0.0
var _jumped := false
var _landing := 0.0


func setup(owner_player: Player, body: CharacterRig) -> void:
	player = owner_player
	tree = $AnimationTree
	tree.active = false
	motions = MotionLibrary.build(body, body.get_path_to(body.skeleton), body.get_path_to(self))
	tree.root_node = tree.get_path_to(body)
	if tree.has_animation_library(&""):
		tree.remove_animation_library(&"")
	tree.add_animation_library(&"", motions.library)
	tree.tree_root = _build_states()
	tree.callback_mode_method = AnimationMixer.ANIMATION_CALLBACK_MODE_METHOD_IMMEDIATE
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true
	_playback = tree.get("parameters/playback")
	_playback.start(state)


func _clip(id: StringName) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = id
	return node


## still <- blend -> pace(moving clips by speed)
func _moving(still: StringName, clips: Array) -> AnimationNodeBlendTree:
	var blend_tree := AnimationNodeBlendTree.new()
	var space := AnimationNodeBlendSpace1D.new()
	space.min_space = 0.0
	space.max_space = 10.0
	space.sync = true  # keeps the steps of walking and running together
	for data: Array in clips:
		space.add_blend_point(_clip(data[0]), data[1], -1, data[0])
	blend_tree.add_node(&"still", _clip(still))
	blend_tree.add_node(&"gait", space)
	blend_tree.add_node(&"pace", AnimationNodeTimeScale.new())
	blend_tree.add_node(&"blend", AnimationNodeBlend2.new())
	blend_tree.connect_node(&"pace", 0, &"gait")
	blend_tree.connect_node(&"blend", 0, &"still")
	blend_tree.connect_node(&"blend", 1, &"pace")
	blend_tree.connect_node(&"output", 0, &"blend")
	return blend_tree


func _build_states() -> AnimationNodeStateMachine:
	var machine := AnimationNodeStateMachine.new()
	var i := 0
	for id: StringName in STATES:
		var node: AnimationRootNode
		if id == &"Move":
			node = _moving(&"idle", [[&"walk", Player.WALK_SPEED], [&"run", Player.SPRINT_SPEED]])
		elif id == &"Crouch":
			node = _moving(&"crouch_idle", [[&"crouch_walk", Player.CROUCH_SPEED]])
		else:
			node = _clip(STATES[id])
		machine.add_node(id, node, Vector2(220 * (i % 6), 120 * (i / 6)))
		i += 1
	for from: StringName in STATES:
		for to: StringName in STATES:
			if from != to:
				var transition := AnimationNodeStateMachineTransition.new()
				transition.xfade_time = _fade(from, to)
				machine.add_transition(from, to, transition)
	return machine


func _fade(from: StringName, to: StringName) -> float:
	if to in [&"Jump", &"Land"]:
		return 0.06
	if (to == &"Drive" and String(from).begins_with("Enter")) or (from == &"Drive" and String(to).begins_with("Exit")):
		return 0.05
	if String(from).begins_with("Kneel") != String(to).begins_with("Kneel") or from == &"Crouch" or to == &"Crouch":
		return 0.3
	return FADE


# --- Called by the clips ----------------------------------------------------

func animation_event(id: StringName) -> void:
	event.emit(id)


# --- Control ----------------------------------------------------------------

func length_of(which: StringName) -> float:
	return motions.library.get_animation(STATES[which]).length if STATES.get(which, &"") != &"" else 1.0


## Plays a state from its start and returns to normal afterwards.
func play_once(which: StringName) -> void:
	_once = which
	_once_left = length_of(which)
	_once_age = 0.0
	if state == which:
		_playback.start(which, true)
	_enter(which)


func stop_once() -> void:
	_once = &""


func jumped() -> void:
	_jumped = true


## Name of the motion that is mostly visible, e.g. for tests and debugging.
func motion() -> StringName:
	if state == &"Move":
		var pace := absf(speed)
		return &"idle" if pace < 0.4 else (&"walk" if pace < (Player.WALK_SPEED + Player.SPRINT_SPEED) * 0.5 else &"run")
	if state == &"Crouch":
		return &"crouch_idle" if absf(speed) < 0.3 else &"crouch_walk"
	return STATES[state]


func _enter(which: StringName) -> void:
	if which == state:
		return
	state = which
	_playback.travel(which)
	state_changed.emit(which)


func update(dt: float) -> void:
	_once_age += dt
	_once_left -= dt
	if _once != &"" and _once_left <= 0.0:
		_once = &""
	_enter(_wanted(dt))
	_set_gait(&"Move", 2.0 if state == &"Move" else 1.0, WALK_STRIDE if absf(speed) < Player.WALK_SPEED else \
			lerpf(WALK_STRIDE, RUN_STRIDE, clampf(inverse_lerp(Player.WALK_SPEED, Player.SPRINT_SPEED, absf(speed)), 0.0, 1.0)))
	_set_gait(&"Crouch", 1.0, CROUCH_STRIDE)
	tree.advance(dt)


func _set_gait(which: StringName, full_at: float, stride: float) -> void:
	var path := "parameters/%s/" % which
	tree.set(path + "gait/blend_position", absf(speed))
	tree.set(path + "blend/blend_amount", clampf(absf(speed) / (full_at * 0.45), 0.0, 1.0))
	tree.set(path + "pace/scale", speed / stride)


func _wanted(dt: float) -> StringName:
	if player.state != Player.State.ON_FOOT:
		_air = 0.0
		_landing = 0.0
		if player.state == Player.State.DRIVING:
			return &"Drive"
		return _once if _once != &"" else (&"Drive" if player.vehicle_actions.is_seated() else &"Move")
	var still := absf(speed) < 0.45
	if not player.is_on_floor():
		_air += dt
		if _jumped or _air > 0.15:
			return &"Jump" if _jumped and _air < length_of(&"Jump") else &"Fall"
	else:
		if _air > 0.25:
			_landing = length_of(&"Land")
		_air = 0.0
		if _landing > 0.0:
			_jumped = false
			_landing -= dt
			if still:
				return &"Land"
		elif _jumped and player.velocity.y <= 0.0:
			_jumped = false
	if _once != &"" and (still or _once_age < 0.3):
		return _once
	var work := player.vehicle_actions.work_state()
	if work != &"" and player.ground_speed() < 0.45:
		return work
	if player.crouching:
		return &"Kneel" if still and player.vehicle_actions.is_near_low_target() else &"Crouch"
	return &"Move"
