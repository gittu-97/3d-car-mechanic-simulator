class_name Player
extends CharacterBody3D
## The player's character, scenes/characters/PlayerCharacter.tscn. This script is the part
## other systems talk to; the work is done by its child nodes:
##   PlayerController             moving on foot
##   PlayerCameraController       first and third person view
##   CharacterRig                 the visible body
##   CharacterAnimationController animation tree and clip events
##   FirstPersonArms              arms seen in first person
##   InteractionController        what is under the crosshair, pressing and holding E
##   VehicleInteractionController getting in and out, what the body does while working
##   ToolController               the item in the hands and where the hands are

signal notice(text: String)
signal vehicle_changed(vehicle: Vehicle)

enum State { ON_FOOT, MOVING_SEAT, DRIVING }

const WALK_SPEED := 2.4
const SPRINT_SPEED := 5.2
const JUMP_SPEED := 4.0
const EYE_HEIGHT := 1.66
const RADIUS := 0.3
const HEIGHT := 1.78
const CROUCH_SPEED := 1.1
const CROUCH_EYE := 0.62
const CROUCH_HEIGHT := 0.9

var state := State.ON_FOOT
var vehicle: Vehicle = null
var inventory := Inventory.new()
var wallet := Wallet.new()
var crouching := false
@onready var camera: Camera3D = $CameraController/Camera
@onready var shape: CollisionShape3D = $Shape
@onready var controller: PlayerController = $Controller
@onready var view: PlayerCameraController = $CameraController
@onready var body: CharacterRig = $Body
@onready var animation: CharacterAnimationController = $Animation
@onready var arms: FirstPersonArms = $FirstPersonArms
@onready var interactor: InteractionController = $Interaction
@onready var vehicle_actions: VehicleInteractionController = $VehicleInteraction
@onready var hands: ToolController = $Tools


func _ready() -> void:
	collision_layer = Layers.PLAYER
	collision_mask = Layers.SOLID | Layers.PEOPLE | Layers.ROAD
	shape.shape = shape.shape.duplicate()
	body.top_level = true
	body.load_model()
	animation.setup(self, body)
	arms.setup(self)
	hands.setup()
	animation.event.connect(func(id: StringName) -> void:
		if id in [&"step_left", &"step_right"]:
			controller.footstep())
	camera.make_current()


func notify(text: String) -> void:
	notice.emit(text)


func place(at: Vector3, look_at_point: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	view.look_at_point(look_at_point - (at + Vector3.UP * (CROUCH_EYE if crouching else EYE_HEIGHT)))
	controller.facing = view.yaw
	reset_physics_interpolation()
	view.snap()


func set_crouching(value: bool) -> bool:
	return controller.set_crouching(value)


func ground_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Where the character stands in this frame, smoothed between physics steps.
func feet() -> Vector3:
	return get_global_transform_interpolated().origin


func nearby_vehicle() -> Vehicle:
	return vehicle_actions.nearby_vehicle()


func enter_vehicle(car: Vehicle) -> void:
	vehicle_actions.enter(car)


func exit_vehicle() -> void:
	vehicle_actions.leave()


func find_exit(car: Vehicle) -> Vector3:
	return vehicle_actions.find_exit(car)


func _unhandled_input(event: InputEvent) -> void:
	if GameInput.began(event, "use_vehicle"):
		if state == State.DRIVING:
			exit_vehicle()
		elif state == State.ON_FOOT:
			var target := nearby_vehicle()
			if target:
				enter_vehicle(target)
	if state != State.ON_FOOT:
		return
	view.handle_input(event)
	controller.handle_input(event)
	if GameInput.began(event, "interact"):
		interactor.begin()
	elif not interactor.is_working():
		if GameInput.began(event, "item_previous"):
			inventory.cycle(-1)
		elif GameInput.began(event, "item_next"):
			inventory.cycle(1)


## The order matters: each step uses what the one before has decided.
func _process(dt: float) -> void:
	controller.turn_body(dt)
	view.update(dt)
	body.global_transform = vehicle_actions.body_transform(dt)
	body.set_shadow_only(view.hides_body())
	animation.update(dt)
	arms.update(dt)
	hands.update(dt)
