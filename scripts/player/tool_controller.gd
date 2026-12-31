class_name ToolController
extends Node3D
## The item in the player's hands and the places of both hands, in either perspective. Tools
## are moved to the part being worked on, the arms follow by inverse kinematics, and the tool
## is finally drawn where the hand really is, so the two always fit together.

enum Hold { ROD, SIDE, BOTH }  ## handle in the fist, one hand at its side, both hands

const REST := Vector3(0.22, -0.2, -0.4)  ## first person: in front of the camera
const REST_BOTH := Vector3(0.0, -0.31, -0.36)
const LOWERED := Vector3(0.3, -0.75, -0.12)
const REACH := 0.5  ## metres from the shoulder to a grip
const LONGEST_LEAN := 0.26  ## metres won by bending forward, third person
const LONGEST_STRETCH := 0.3  ## metres the arms are moved closer, first person
const STROKE := 0.68  ## seconds for a stroke and back, as long as the working clips
const RODS: Array[StringName] = [&"screwdriver", &"wrench", &"socket_set", &"tire_iron", &"funnel", &"baseball_bat", &"crowbar", &"pistol"]
## Turns a hand hanging down into the direction of a tool carried in it
const CARRIED := Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1))


class Grip:
	var palm := Vector3.ZERO
	var turn := Basis.IDENTITY
	var curl := 0.7
	var weight := 1.0


var working := 0.0  ## 0 at rest .. 1 at the part
var hold := Hold.ROD
var _item: InventoryItem = null
var _model: Node3D = null
var _labels: Array[Node] = []
var _dipstick: Node3D = null
var _box := AABB()  ## of the item
var _materials: Array[BaseMaterial3D] = []
var _time := 0.0
var _last_sound := 0.0
var _sounds: Dictionary[StringName, AudioStreamPlayer] = {}
var _shown: Dictionary[StringName, float] = {&"Left": 0.0, &"Right": 0.0}
var _last: Dictionary[StringName, Grip] = {&"Left": Grip.new(), &"Right": Grip.new()}
var _near: Dictionary[StringName, Transform3D] = {&"Left": Transform3D.IDENTITY, &"Right": Transform3D.IDENTITY}  ## the same, seen from the chest
var _in_hand := Basis.IDENTITY  ## hand -> tool
var _grip_at := Vector3.ZERO  ## point of the tool that lies in the palm
var _follow := false  ## the tool is drawn where the right hand is
var _place := Transform3D.IDENTITY  ## or here, when both hands hold it
var _move := &""
var _work_place := Transform3D.IDENTITY
var _excess := -INF  ## metres that the hands are short of their goal, negative when within reach
var _stretch := 0.0  ## metres won so far
@onready var player: Player = owner


func setup() -> void:
	for key: StringName in [&"ratchet", &"rustle", &"pour"]:
		var sound := AudioStreamPlayer.new()
		sound.stream = SoundBank.one_shot(key)
		sound.volume_db = -12.0
		add_child(sound)
		_sounds[key] = sound
	player.inventory.changed.connect(_refresh)
	player.animation.event.connect(_on_event)
	player.body.posed.connect(_draw_tool.bind(player.body))
	player.arms.rig.posed.connect(_draw_tool.bind(player.arms.rig))
	_refresh()


func arms_needed() -> bool:
	return maxf(_shown[&"Left"], _shown[&"Right"]) > 0.01


func _active_rig() -> CharacterRig:
	if player.state == Player.State.DRIVING:
		return player.arms.rig if player.vehicle_actions.in_cockpit() else player.body
	return player.body if player.view.is_third_person() else player.arms.rig


func _refresh() -> void:
	if player.inventory.held == _item:
		return
	_item = player.inventory.held
	if _model:
		_discard(_model)
		_model = null
	_materials.clear()
	_labels.clear()
	if _item == null:
		return
	_model = ItemModels.create(_item)
	_labels = _model.find_children("*", "Label3D", true, false)
	_adopt(_model)
	_box = AABB()
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var box := _model.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		_box = box if _box.size == Vector3.ZERO else _box.merge(box)
	if _item.kind == InventoryItem.Kind.FLUID or (_item.kind in [InventoryItem.Kind.TOOL, InventoryItem.Kind.SUPPLY] and _item.id in RODS):
		hold = Hold.ROD
	else:
		hold = Hold.BOTH if _box.size.x >= 0.18 else Hold.SIDE
	_grip_at = Vector3.ZERO if hold == Hold.ROD else _side_of_box(1.0)


## The pieces of the thing in the hands, for short moves of their own.
func held_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = []
	if _model:
		for node in _model.get_children():
			if node is Node3D:
				parts.append(node)
	return parts


## Adds a model with materials of its own, which first person draws in front of walls.
func _adopt(model: Node3D) -> void:
	add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(i)
			if material is BaseMaterial3D:
				material = material.duplicate()
				_materials.append(material)
				mesh.set_surface_override_material(i, material)
	_set_look(not player.view.is_third_person())


## Takes the materials of its own off first: they would be gone before the meshes that show them.
func _discard(model: Node3D) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.get_surface_override_material_count():
			mesh.set_surface_override_material(i, null)
	model.queue_free()


func _set_look(first_person: bool) -> void:
	set_meta(&"first_person", first_person)
	for material in _materials:
		FirstPersonArms.bring_forward(material, first_person)
	for model: Node3D in [_model, _dipstick]:
		if model == null:
			continue
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if first_person else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for label: Label3D in model.find_children("*", "Label3D", true, false):
			label.no_depth_test = first_person


func _side_of_box(side: float) -> Vector3:
	var center := _box.get_center()
	return Vector3(center.x + side * (_box.size.x * 0.5 - 0.01), center.y, center.z)


# --- Every frame ------------------------------------------------------------

func update(dt: float) -> void:
	var rig := _active_rig()
	for other: CharacterRig in [player.body, player.arms.rig]:
		if other != rig:
			for side in _shown:
				other.arms.release(side)
	var on_foot := player.state == Player.State.ON_FOOT
	visible = on_foot
	if not on_foot:
		working = 0.0
		_stretch = 0.0
		player.body.arms.lean = 0.0
		player.arms.stretch = Vector3.ZERO
		_show_dipstick(false)
		if player.state == Player.State.DRIVING:
			_steer(rig)
			_steer(player.body)
		else:
			for side in _shown:
				_shown[side] = 0.0
				rig.arms.release(side)
		return
	var first_person := not player.view.is_third_person()
	if get_meta(&"first_person", not first_person) != first_person:
		_set_look(first_person)
	var actions := player.vehicle_actions
	var busy := player.interactor.is_working()
	_time = _time + dt if busy else 0.0
	if not busy:
		_last_sound = -1.0
	elif _time - _last_sound > STROKE * 0.75:
		_make_sound()  # the body walks, so no working clip gives the beat
	if busy:
		_move = ActionCatalog.of(actions.action).get("move", &"hands")
	working = move_toward(working, 1.0 if busy else 0.0, dt * 5.0)
	var want: Dictionary[StringName, Grip] = {}
	_excess = -INF
	_hold_item(rig, first_person, want)
	if working > 0.0:
		_work(rig, want, busy)
	if not busy and ActionCatalog.of(actions.action).get("move", &"") == &"panel":
		_move_panel(rig, want)
	_stretch_out(first_person, dt)
	_move_arms(rig, first_person, want, dt)


## Bends the body, or moves the first person arms, until the hands get where they should be.
func _stretch_out(first_person: bool, dt: float) -> void:
	if _excess == -INF:
		_stretch = move_toward(_stretch, 0.0, dt * 0.7)
	else:
		_stretch = clampf(_stretch + clampf(_excess * 6.0, -0.7, 0.9) * dt, 0.0, LONGEST_STRETCH if first_person else LONGEST_LEAN)
	player.body.arms.lean = 0.0 if first_person else _stretch / 0.4
	var point := player.vehicle_actions.focus()
	if not first_person or _stretch == 0.0:
		player.arms.stretch = Vector3.ZERO
	elif point.is_finite():
		player.arms.stretch = (point - player.camera.global_position).normalized() * _stretch
	else:
		player.arms.stretch = player.arms.stretch.limit_length(_stretch)


## Chest or head: hands keep their place relative to it.
func _frame(rig: CharacterRig, first_person: bool) -> Transform3D:
	if first_person:
		return player.camera.global_transform
	return Transform3D(rig.global_basis.orthonormalized(), rig.arms.leaned(rig.bone_position(&"Neck")))


func _shoulder(rig: CharacterRig, side: StringName) -> Vector3:
	return rig.arms.leaned(rig.bone_position(side + "UpperArm"))


func _hold_item(rig: CharacterRig, first_person: bool, want: Dictionary[StringName, Grip]) -> void:
	_follow = false
	if _model == null:
		return
	for label: Label3D in _labels:
		label.visible = working < 0.2  # it would show through the hand
	_model.visible = working < 0.5 or _move not in [&"hands", &"lift", &"dipstick"] or _item.kind == InventoryItem.Kind.PART
	var frame := _frame(rig, first_person)
	if hold == Hold.BOTH:
		var at := REST_BOTH if first_person else Vector3(0, -0.36, -0.3)
		var center := _box.get_center()
		# The near side of big things must not touch the chest or the camera
		_place = frame * Transform3D(Basis.IDENTITY, at - Vector3(center.x, center.y, center.z + _box.size.z * 0.5))
		if first_person:
			_place = frame * Transform3D(Basis.IDENTITY, Vector3(at.x - center.x, (-0.21 if _is_bulky() else -0.17) - _box.end.y, at.z - _box.end.z + 0.1))
		if working > 0.0 and _uses_item() and first_person and _is_bulky():
			# In front of the eyes it would hide the work, so it is only pushed forward
			_place.origin += frame.basis * Vector3(0, 0.03 + 0.015 * sin(_time / STROKE * TAU), -0.12) * _ease(working)
		elif working > 0.0 and _uses_item():
			_place = _place.interpolate_with(_work_transform(rig), _ease(working))
		for side: StringName in Humanoid.SIDES:
			want[side] = _at_side(_place, side)
		return
	_follow = true
	var place := Transform3D.IDENTITY
	if first_person:
		var turn := Basis.from_euler(Vector3(0.62, 0.5, 0)) if hold == Hold.ROD else Basis.from_euler(Vector3(0.15, 0.25, 0))
		if _item.kind == InventoryItem.Kind.FLUID:
			turn = Basis.from_euler(Vector3(0.05, 0.75, 0))
		var sideways := Vector3(_box.size.x * 0.5, 0, 0) if hold == Hold.SIDE else Vector3.ZERO
		place = frame * Transform3D(turn, REST - sideways)
	if working > 0.0 and _uses_item():
		var goal := _work_transform(rig)
		place = place.interpolate_with(goal, _ease(working)) if first_person else goal
	elif not first_person:
		_in_hand = CARRIED if hold == Hold.ROD else _side_turn(Basis.IDENTITY, 1.0).inverse()
		return
	var grip := _in_fist(place, rig) if hold == Hold.ROD else _at_side(place, &"Right")
	grip.weight = 1.0 if first_person else _ease(working)
	want[&"Right"] = grip
	var fitting := (place.basis.inverse() * grip.turn).inverse()
	_in_hand = fitting if first_person or hold == Hold.SIDE else Basis(Quaternion(CARRIED).slerp(Quaternion(fitting.orthonormalized()), _ease(working)))


func _is_bulky() -> bool:
	return _box.size.y > 0.3


func _uses_item() -> bool:
	return _model != null and _move not in [&"hands", &"dipstick"] and (_move != &"lift" or _item.kind == InventoryItem.Kind.PART)


static func _ease(t: float) -> float:
	return smoothstep(0.0, 1.0, t)


func _side_turn(basis_of_item: Basis, side: float) -> Basis:
	return basis_of_item * Humanoid.hand(side, Vector3(-side * 0.15, 0.1, -1), Vector3(-side, 0, 0))


func _at_side(place: Transform3D, side: StringName) -> Grip:
	var s: float = Humanoid.SIDES[side]
	var grip := Grip.new()
	grip.palm = place * _side_of_box(s)
	grip.turn = _side_turn(place.basis, s)
	grip.curl = 0.3
	return grip


## A handle along the Z axis of the tool. The forearm decides from which side it is held.
func _in_fist(place: Transform3D, rig: CharacterRig) -> Grip:
	var grip := Grip.new()
	var forearm := (place.origin - _shoulder(rig, &"Right")).normalized()
	var along := forearm
	if absf(forearm.dot(place.basis.z)) > 0.8:  # tool in line with the arm, like a screwdriver
		along = -place.basis.y - place.basis.x * 0.4
	grip.palm = place.origin
	grip.turn = Humanoid.grip(1.0, place.basis.z, along)
	# A fist holds a handle slanted, not square to the forearm
	grip.turn = grip.turn * Basis(Vector3.UP, 0.45 if along != forearm else 0.2)
	grip.curl = 0.82
	return grip


# --- Work -------------------------------------------------------------------

## Tool at the part being worked on. When the work ends, the last place is kept for the way back.
func _work_transform(rig: CharacterRig) -> Transform3D:
	var point := player.vehicle_actions.focus()
	if not point.is_finite() or not player.interactor.is_working():
		return _work_place
	var shoulder := _shoulder(rig, &"Right")
	var way := (point - shoulder).normalized()
	var beat := sin(_time / STROKE * TAU)
	var place: Transform3D
	match _move:
		&"turn":  # around the bolt, square to the view
			var down := (Vector3.DOWN + rig.global_basis.x * 0.7)
			var handle := (down - way * down.dot(way)).normalized().rotated(way, beat * 0.4)
			var length := -_box.position.z
			place = Transform3D(Basis(-way.cross(handle), -way, handle).orthonormalized(), point + handle * length * 0.95 - way * 0.03)
		&"twist", &"spin":
			var up := (Vector3.UP - way * way.y).normalized()
			place = Transform3D(Basis(up.cross(-way), up, -way).rotated(way, beat * (0.5 if _move == &"twist" else 0.75)), point + way * _box.position.z)
		&"nozzle":
			var flat := (way * Vector3(1, 0.3, 1)).normalized()
			place = Transform3D(Basis.looking_at(flat), point - flat * 0.2 + Vector3.UP * 0.04)
		&"pour":  # spout above the opening
			# Tipped over to the left, which is a turn of the forearm
			var flat := (way * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, 1.2)
			var turn := Basis.looking_at(flat) * Basis(Vector3.RIGHT, -0.95 - 0.05 * beat)
			place = Transform3D(turn, point + Vector3.UP * 0.05 - turn * Vector3(0, 0.055, -0.14))
		&"pump":
			var flat := (way * Vector3(1, 0, 1)).normalized()
			place = Transform3D(Basis.looking_at(flat), point - flat * 0.12 + Vector3.UP * (0.02 + 0.03 * beat))
		&"lift":
			place = Transform3D(Basis.looking_at((way * Vector3(1, 0.4, 1)).normalized()), point)
			place.origin -= place.basis * _box.get_center() + place.basis * Vector3(0, 0.02 * beat, -0.05)
		_:  # rubbing, holding against the part
			place = Transform3D(Basis.looking_at(way), point - way * 0.1)
			place.origin += place.basis * Vector3(cos(_time / STROKE * TAU), beat, 0) * 0.03 - place.basis * _box.get_center() * Vector3(1, 1, 0)
	var grip := place * _grip_at
	_excess = grip.distance_to(shoulder) - REACH
	if _excess > 0.0:
		place.origin += (shoulder - grip).normalized() * _excess
	_work_place = place
	return place


## Hands that do not hold the tool: bare hands at the part, the second hand, the dipstick.
func _work(rig: CharacterRig, want: Dictionary[StringName, Grip], busy: bool) -> void:
	var weight := _ease(working)
	_show_dipstick(busy and _move == &"dipstick")
	if _move == &"dipstick":
		_read_dipstick(rig, want, weight)
		return
	if _move == &"spin" and _follow:
		# Both ends of the wheel brace
		var bar := _work_place * Vector3(0, 0, -0.06)
		for side: StringName in Humanoid.SIDES:
			var s: float = Humanoid.SIDES[side]
			var grip := Grip.new()
			grip.palm = bar + _work_place.basis.x * s * 0.14
			grip.turn = Humanoid.grip(s, _work_place.basis.x * s, -_work_place.basis.z)
			grip.curl = 0.8
			grip.weight = weight
			if side == &"Left":
				want[side] = grip
		return
	if _uses_item():
		return
	var point := player.vehicle_actions.focus()
	if not point.is_finite():
		for side: StringName in Humanoid.SIDES:
			if not want.has(side) and _last[side].weight > 0.0:
				_last[side].weight = weight
				want[side] = _last[side]
		return
	var beat := sin(_time / STROKE * TAU)
	var wide := 0.2 if _move == &"lift" else 0.09
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		if want.has(side) and hold == Hold.BOTH and _model and _model.visible:
			continue
		var way := (point - _shoulder(rig, side)).normalized()
		_excess = maxf(_excess, point.distance_to(_shoulder(rig, side)) - REACH - 0.05)
		var right := way.cross(Vector3.UP).normalized() if absf(way.y) < 0.95 else rig.global_basis.x
		var moving := Vector3.UP * beat * 0.025 if _move in [&"lift", &"pump"] else right.rotated(way, _time / STROKE * TAU * s) * 0.018
		var grip := Grip.new()
		grip.palm = point + right * s * wide + moving - way * 0.02
		grip.turn = Humanoid.hand(s, way, -right * s + Vector3.DOWN * 0.35)
		grip.curl = 0.4 + 0.12 * beat * s
		grip.weight = weight
		want[side] = grip
	if _model and not _model.visible:
		_follow = false


## Out of its tube, up to the eyes, and back again.
func _read_dipstick(rig: CharacterRig, want: Dictionary[StringName, Grip], weight: float) -> void:
	var point := player.vehicle_actions.focus()
	var progress := clampf(player.interactor.progress, 0.0, 1.0)
	if not point.is_finite():
		return
	var out := smoothstep(0.18, 0.42, progress) * (1.0 - smoothstep(0.85, 1.0, progress))
	var frame := _frame(rig, not player.view.is_third_person())
	var eyes := frame.origin if not player.view.is_third_person() else frame * Vector3(0, 0.18, -0.05)
	var in_tube := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), point)
	var view := Transform3D(frame.basis * Basis.from_euler(Vector3(0.25, 1.25, 0)), eyes + frame.basis * Vector3(0.13, -0.11, -0.4))
	var place := in_tube.interpolate_with(view, out)
	place.origin.y += sin(out * PI) * 0.1
	var shoulder := _shoulder(rig, &"Right")
	var excess := place.origin.distance_to(shoulder) - REACH - 0.06
	if excess > 0.0:
		place.origin += (shoulder - place.origin).normalized() * excess
	var grip := _in_fist(place, rig)
	grip.weight = weight
	want[&"Right"] = grip
	_in_hand = (place.basis.inverse() * grip.turn).inverse()
	_follow = true


func _show_dipstick(value: bool) -> void:
	if value == (_dipstick != null):
		return
	if value:
		_dipstick = ItemModels.dipstick()
		_adopt(_dipstick)
	else:
		_discard(_dipstick)
		_dipstick = null
	for car: Vehicle in get_tree().get_nodes_in_group(&"vehicles"):
		if car.model.dipstick_node:
			car.model.dipstick_node.visible = not (value and car.service.dipstick == player.vehicle_actions.target)


## Hands on a door handle or on the edge of a lid, following it as it swings.
func _move_panel(rig: CharacterRig, want: Dictionary[StringName, Grip]) -> void:
	var actions := player.vehicle_actions
	if not is_instance_valid(actions.target):
		return
	var panel := actions.target.get_parent() as HingedPanel
	if panel == null or panel.grips.is_empty():
		return
	var length: float = player.animation.length_of(ActionCatalog.of(actions.action).state)
	var part := clampf(actions.age / length, 0.0, 1.0)
	var weight := smoothstep(0.0, 0.2, part) * (1.0 - smoothstep(0.75, 1.0, part))
	var full_hands := _model != null
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		if (full_hands and (side == &"Right" or hold == Hold.BOTH)) or (panel.grips.size() == 1 and not full_hands and side == &"Left"):
			continue
		var shoulder := _shoulder(rig, side)
		var point := panel.to_global(panel.grips[0])
		for other in panel.grips:
			if panel.grips.size() > 1 and rig.to_local(panel.to_global(other)).x * s > rig.to_local(point).x * s:
				point = panel.to_global(other)
		var far := point.distance_to(shoulder)
		# First person: moved up to a raised lid, the ends of the sleeves would show
		if player.view.is_third_person() or point.y < shoulder.y:
			_excess = maxf(_excess, far - REACH - 0.05)
		var grip := Grip.new()
		grip.palm = shoulder + (point - shoulder).normalized() * minf(far, REACH + 0.08)
		grip.turn = Humanoid.hand(s, point - shoulder, Vector3.UP if panel.grips.size() > 1 and panel.is_open else Vector3.DOWN - rig.global_basis.x * s * 0.6)
		grip.curl = 0.55
		grip.weight = weight * (1.0 - smoothstep(1.3, 1.9, far))
		want[side] = grip


# --- Arms -------------------------------------------------------------------

func _move_arms(rig: CharacterRig, first_person: bool, want: Dictionary[StringName, Grip], dt: float) -> void:
	var frame := _frame(rig, first_person)
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		var wanted := want.has(side)
		_shown[side] = move_toward(_shown[side], 1.0 if wanted else 0.0, dt * 6.0)
		if wanted:
			_last[side] = want[side]
			_near[side] = frame.affine_inverse() * Transform3D(want[side].turn, want[side].palm)
		var grip := _last[side]
		if not wanted:  # stays with the body on the way down
			grip.palm = (frame * _near[side]).origin
			grip.turn = (frame * _near[side]).basis
		var pole := frame.basis * Vector3(s * 0.55, -1.0, 0.25)
		if not first_person:
			rig.arms.grip(side, grip.palm, grip.turn, _ease(_shown[side]) * grip.weight if wanted else 0.0, grip.curl, pole)
			if not wanted:
				rig.arms.goals[side].curl = 0.8 if side == &"Right" and _follow and _model and _model.visible else -1.0
			continue
		# First person: arms come up from below when there is something to do
		var share := _ease(_shown[side]) * grip.weight
		var low := frame * (LOWERED * Vector3(s, 1, 1))
		var low_turn := frame.basis * Humanoid.hand(s, Vector3(0, 0.3, -1), Vector3(-s, 0, 0))
		var at := low.lerp(grip.palm, share)
		rig.arms.grip(side, at, Basis(Quaternion(low_turn).slerp(Quaternion(grip.turn.orthonormalized()), share)), 1.0, grip.curl, pole)


## Both hands on the rim. They turn with the wheel for a while, then let it slip through.
func _steer(rig: CharacterRig) -> void:
	var car := player.vehicle
	var wheel := car.model.steering_wheel
	if wheel == null:
		return
	var column := car.get_global_transform_interpolated() * car.global_transform.affine_inverse() * (wheel.get_parent() as Node3D).global_transform
	var turned := clampf(wheel.rotation.z, -0.75, 0.75)
	for side: StringName in Humanoid.SIDES:
		var s: float = Humanoid.SIDES[side]
		var angle := (0.3 if s > 0.0 else PI - 0.3) + turned
		var rim := Vector3(cos(angle), sin(angle), 0)
		var upwards := Vector3(-rim.y, rim.x, 0) * s
		rig.arms.grip(side, column * (rim * 0.178), column.basis * Humanoid.grip(s, -upwards, Vector3(0, 0, -1)), 1.0, 0.85,
				column.basis * Vector3(s * 0.6, -1.0, 0.1))
		_shown[side] = 0.0


## Runs when the skeleton has its final pose.
func _draw_tool(rig: CharacterRig) -> void:
	if not visible or rig != _active_rig():
		return
	var model := _dipstick if _dipstick else _model
	if model == null:
		return
	if not _follow:
		if hold == Hold.BOTH and model == _model:
			model.global_transform = _place
		return
	var hand := rig.palms[&"Right"]
	var turn := (hand.basis * _in_hand).orthonormalized()
	model.global_transform = Transform3D(turn, hand.origin - turn * (_grip_at if model == _model else Vector3.ZERO))
	if _dipstick and _model:
		_model.visible = false


# --- Sound ------------------------------------------------------------------

func _on_event(id: StringName) -> void:
	if id in [&"stroke", &"stroke_back"] and player.interactor.is_working():
		_make_sound()


func _make_sound() -> void:
	if _time - _last_sound < STROKE * 0.3 and _last_sound >= 0.0:
		return
	_last_sound = _time
	var key := &"rustle"
	if _move in [&"turn", &"spin", &"twist", &"pump"]:
		key = &"ratchet"
	elif _move in [&"pour", &"nozzle"]:
		key = &"pour"
	_sounds[key].pitch_scale = randf_range(0.92, 1.08)
	_sounds[key].play()
