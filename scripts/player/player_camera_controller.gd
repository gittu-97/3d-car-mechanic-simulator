class_name PlayerCameraController
extends Node
## The view on foot: through the character's eyes or over the shoulder. Settings.third_person
## remembers the choice, V switches. In a car VehicleCameraRig takes over.

const DISTANCE := 2.7
const SHOULDER := 0.45  ## metres to the right of the character
const PIVOT := 1.58
const CROUCH_PIVOT := 0.95
const FOLLOW := 16.0  ## 1/s, how quickly the camera catches up
const PROBE := 0.17  ## radius kept free around the camera
const TOO_CLOSE := 0.75  ## the character is hidden when the camera is nearer than this

var yaw := 0.0
var pitch := 0.0
var camera: Camera3D
var step_phase := 0.0  ## 0..1 over two steps
var _eye_height := Player.EYE_HEIGHT
var _pivot := Vector3.ZERO
var _pivot_height := PIVOT
var _distance := DISTANCE
var _blend_from := Transform3D.IDENTITY
var _blend := 1.0  ## 0..1 camera move between seat and standing
var _blend_to_seat := false
var _probe := SphereShape3D.new()
@onready var player: Player = owner


func _ready() -> void:
	camera = $Camera
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_probe.radius = PROBE


func is_third_person() -> bool:
	return Settings.third_person


## The character must not be seen from inside.
func hides_body() -> bool:
	if player.state == Player.State.DRIVING:
		return player.vehicle_actions.in_cockpit()
	if not is_third_person():
		return true
	return camera.global_position.distance_to(player.body.global_position + Vector3.UP * _pivot_height) < TOO_CLOSE


func handle_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var delta := (event as InputEventMouseMotion).relative * deg_to_rad(Settings.mouse_sensitivity)
		yaw -= delta.x
		pitch = clampf(pitch - delta.y, -1.5, 1.5)
	elif GameInput.began(event, "perspective"):
		Settings.third_person = not Settings.third_person
		Settings.commit()


func look_at_point(direction: Vector3) -> void:
	yaw = atan2(-direction.x, -direction.z)
	pitch = atan2(direction.y, Vector2(direction.x, direction.z).length())


## Jumps to the character instead of following smoothly.
func snap() -> void:
	_pivot = player.global_position
	_distance = DISTANCE


func blend_from(from: Transform3D, to_seat: bool) -> void:
	_blend_from = from
	_blend_to_seat = to_seat
	_blend = 0.0
	camera.global_transform = from


func arrived() -> void:
	_blend_to_seat = false
	_blend = 1.0


## Start and direction of the player's reach: from the eyes, along the crosshair.
func aim() -> Transform3D:
	var view := camera.global_transform
	if is_third_person():
		var eyes := player.global_position + Vector3.UP * _eye_height
		view.origin -= view.basis.z * maxf((eyes - view.origin).dot(-view.basis.z), 0.0)
	return view


func update(dt: float) -> void:
	_eye_height = lerpf(_eye_height, Player.CROUCH_EYE if player.crouching else Player.EYE_HEIGHT, 1.0 - exp(-12.0 * dt))
	step_phase = fposmod(step_phase + player.ground_speed() * dt / CharacterAnimationController.WALK_STRIDE, 1.0)
	if player.state == Player.State.DRIVING:
		return
	if player.state == Player.State.ON_FOOT:
		var turn := GameInput.look(dt)
		yaw += turn.x
		pitch = clampf(pitch + turn.y, -1.5, 1.5)
	var goal := _over_shoulder(dt) if is_third_person() else _through_eyes()
	if _blend < 1.0:
		_blend = minf(1.0, _blend + dt / 0.6)
	if _blend_to_seat and player.vehicle:
		var car := player.vehicle.get_global_transform_interpolated()
		goal = player.vehicle.get_node("CameraRig").chase_view(car) if is_third_person() else car * player.vehicle.model.eye
	if _blend < 1.0:
		goal = _blend_from.interpolate_with(goal, smoothstep(0.0, 1.0, _blend))
	camera.global_transform = goal


func _through_eyes() -> Transform3D:
	var bob := sin(step_phase * TAU * 2.0) * 0.014 * clampf(player.ground_speed() / Player.WALK_SPEED, 0.0, 1.5)
	var at := player.feet() + Vector3.UP * (_eye_height + bob)
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0)), at)


func _over_shoulder(dt: float) -> Transform3D:
	var feet := player.feet()
	if _pivot.distance_to(feet) > 3.0:
		_pivot = feet
	_pivot = _pivot.lerp(feet, 1.0 - exp(-FOLLOW * dt))
	_pivot_height = lerpf(_pivot_height, CROUCH_PIVOT if player.crouching else PIVOT, 1.0 - exp(-8.0 * dt))
	var look := Basis.from_euler(Vector3(clampf(pitch, -1.35, 1.1), yaw, 0))
	var head := _pivot + Vector3.UP * _pivot_height
	var side := look.x * SHOULDER
	var from := head + side * _free_way(head, side)
	var back := look.z * DISTANCE
	var free := DISTANCE * _free_way(from, back)
	_distance = minf(free, lerpf(_distance, free, 1.0 - exp(-6.0 * dt)))  # in at once, out gently
	return Transform3D(look, from + look.z * _distance)


## 0..1, how far the camera can move without touching anything solid.
func _free_way(from: Vector3, motion: Vector3) -> float:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _probe
	query.transform.origin = from
	query.motion = motion
	query.collision_mask = Layers.WORLD if player.state != Player.State.ON_FOOT else Layers.SOLID
	return player.get_world_3d().direct_space_state.cast_motion(query)[0]
