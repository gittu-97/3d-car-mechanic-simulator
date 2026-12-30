class_name PlayerController
extends Node
## Moves the character on foot: walking, sprinting, crouching, jumping, stepping onto kerbs.

const STEP_HEIGHT := 0.2
const TURN_RATE := 9.0

var facing := 0.0  ## direction the body looks, independent of the camera
@onready var player: Player = owner
@onready var _steps: AudioStreamPlayer = $Steps


func _ready() -> void:
	_steps.stream = SoundBank.one_shot(&"step")


func handle_input(event: InputEvent) -> void:
	if GameInput.began(event, "crouch"):
		set_crouching(not player.crouching)


## Returns false when there is no headroom to stand up.
func set_crouching(value: bool) -> bool:
	if value == player.crouching:
		return true
	var shape := player.shape
	var capsule := shape.shape as CapsuleShape3D
	if not value and not shape.disabled and player.test_move(player.global_transform, Vector3.UP * (Player.HEIGHT - Player.CROUCH_HEIGHT)):
		return false
	player.crouching = value
	capsule.height = Player.CROUCH_HEIGHT if value else Player.HEIGHT
	shape.position.y = capsule.height * 0.5
	return true


func _physics_process(dt: float) -> void:
	if player.state != Player.State.ON_FOOT:
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Basis(Vector3.UP, player.view.yaw) * Vector3(input.x, 0, input.y)
	# In third person the character turns to where it runs, so it can sprint any way
	var sprinting := Input.is_action_pressed("sprint") and (input.y < 0.0 or (player.view.is_third_person() and input != Vector2.ZERO))
	if player.crouching and (sprinting or Input.is_action_just_pressed("jump")):
		set_crouching(false)
	var target := direction * (Player.CROUCH_SPEED if player.crouching else (Player.SPRINT_SPEED if sprinting else Player.WALK_SPEED))
	var agility := 12.0 if player.is_on_floor() else 2.5
	player.velocity.x = lerpf(player.velocity.x, target.x, 1.0 - exp(-agility * dt))
	player.velocity.z = lerpf(player.velocity.z, target.z, 1.0 - exp(-agility * dt))
	if player.is_on_floor():
		if Input.is_action_just_pressed("jump") and not player.crouching:
			player.velocity.y = Player.JUMP_SPEED
			player.animation.jumped()
	else:
		player.velocity += player.get_gravity() * dt
	_climb_step(dt)
	player.move_and_slide()
	_push_props()


## Turns the body: towards the work, along the way it walks, or with the view in first person.
func turn_body(dt: float) -> void:
	var flat := Vector3(player.velocity.x, 0, player.velocity.z)
	var goal := facing
	var backwards := false
	var focus := player.vehicle_actions.focus()
	if focus.is_finite() and flat.length() < 0.5:
		var way := focus - player.global_position
		if Vector2(way.x, way.z).length() > 0.15:
			goal = atan2(-way.x, -way.z)
	elif player.view.is_third_person():
		if flat.length() > 0.3:
			goal = atan2(-flat.x, -flat.z)
	else:
		goal = player.view.yaw
		if flat.length() > 0.3:
			var offset := wrapf(atan2(-flat.x, -flat.z) - goal, -PI, PI)
			backwards = absf(offset) > PI * 0.6
			if backwards:
				offset = wrapf(offset + PI, -PI, PI)
			goal += offset * 0.8
	facing = lerp_angle(facing, goal, 1.0 - exp(-TURN_RATE * dt))
	player.animation.speed = player.ground_speed() * (-1.0 if backwards else 1.0)


## A foot touches the ground, says the animation.
func footstep() -> void:
	if player.state != Player.State.ON_FOOT or not player.is_on_floor() or player.ground_speed() < 0.5:
		return
	_steps.pitch_scale = randf_range(0.85, 1.15)
	_steps.volume_db = -24.0 if player.crouching else (-15.0 if player.ground_speed() > 3.5 else -18.0)
	_steps.play()


## Lifts the player onto kerbs and other low edges that would stop the capsule.
func _climb_step(dt: float) -> void:
	var motion := Vector3(player.velocity.x, 0, player.velocity.z) * dt
	var here := player.global_transform
	if not player.is_on_floor() or motion.length() < 0.001 or not player.test_move(here, motion):
		return
	var ahead := motion.normalized() * maxf(motion.length(), 0.08)
	var raised := here.translated(Vector3.UP * STEP_HEIGHT)
	if player.test_move(here, Vector3.UP * STEP_HEIGHT) or player.test_move(raised, ahead):
		return
	var landing := KinematicCollision3D.new()
	if player.test_move(raised.translated(ahead), Vector3.DOWN * STEP_HEIGHT, landing) \
			and landing.get_normal().y > 0.7:
		player.global_position.y += STEP_HEIGHT + landing.get_travel().y


func _push_props() -> void:
	for i in player.get_slide_collision_count():
		var hit := player.get_slide_collision(i)
		var body := hit.get_collider() as RigidBody3D
		if body and body.mass < 50.0:
			body.apply_impulse(-hit.get_normal() * 0.4, hit.get_position() - body.global_position)
