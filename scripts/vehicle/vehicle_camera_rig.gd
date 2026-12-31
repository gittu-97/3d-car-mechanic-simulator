class_name VehicleCameraRig
extends Node3D
## Cockpit, chase and hood views for the parent vehicle. Runs every rendered frame.

enum Mode { COCKPIT, CHASE, HOOD }

const RECENTER_DELAY := 2.0
const CHASE_DISTANCE := 5.2
const STICK_DELAY := 0.4  ## s until the view swings back after the stick is let go

var mode := Mode.COCKPIT
var camera: Camera3D
var _look := Vector2.ZERO  ## yaw, pitch in radians
var _chase_yaw := 0.0
var _chase_reach := CHASE_DISTANCE
var _idle := 0.0
var _by_stick := false  ## the last look around was made with the gamepad
var _ease_from := Transform3D.IDENTITY
var _ease := 1.0
var _shake := 0.0  ## strength of the last knock from the road
var _shake_side := 0.0
var _shake_time := 1.0
@onready var _vehicle: Vehicle = get_parent()


func _ready() -> void:
	camera = Camera3D.new()
	camera.top_level = true
	camera.near = 0.04
	camera.far = 1600.0
	camera.fov = Settings.field_of_view  # Lens opens it with speed
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	set_process(false)
	_vehicle.driver_changed.connect(_on_driver_changed)
	_vehicle.jolted.connect(_on_jolt)


func _on_driver_changed(driver: Node) -> void:
	set_process(driver != null)
	if driver:
		_look = Vector2.ZERO
		_chase_yaw = _vehicle.global_rotation.y
		_place(0.0)
		camera.make_current()


func _on_jolt(strength: float, wheel: VehicleWheel) -> void:
	_shake = maxf(strength, _shake * exp(-9.0 * _shake_time))
	_shake_side = wheel.side
	_shake_time = 0.0


## A short tremble after a knock, on top of the movement of the car itself.
func _tremble(dt: float) -> void:
	_shake_time += dt
	if _shake_time > 0.6 or _shake <= 0.0:
		return
	var swing := _shake * exp(-9.0 * _shake_time) * sin(_shake_time * 44.0)
	camera.global_transform *= Transform3D(Basis.from_euler(Vector3(swing * 0.011, 0, swing * 0.007 * _shake_side)), Vector3(0, swing * 0.014, 0))


func _unhandled_input(event: InputEvent) -> void:
	if _vehicle.driver == null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var scale_factor := deg_to_rad(Settings.mouse_sensitivity)
		_look -= (event as InputEventMouseMotion).relative * scale_factor
		_by_stick = false
		_limit_look()
	elif GameInput.began(event, "camera"):
		mode = ((mode + 1) % Mode.size()) as Mode
		_look = Vector2.ZERO
		_chase_yaw = _vehicle.global_rotation.y


func _limit_look() -> void:
	_look.x = clampf(_look.x, -PI, PI) if mode == Mode.CHASE else clampf(_look.x, -2.4, 2.4)
	_look.y = clampf(_look.y, -1.1, 0.35) if mode == Mode.CHASE else clampf(_look.y, -1.1, 0.8)
	_idle = 0.0


## Unlike the mouse, the stick is let go to look ahead again.
func _look_by_stick(dt: float) -> void:
	var turn := GameInput.look(dt)
	if turn != Vector2.ZERO:
		_look += turn
		_by_stick = true
		_limit_look()
	elif _by_stick and _idle > STICK_DELAY:
		_look = _look.lerp(Vector2.ZERO, 1.0 - exp(-6.0 * dt))


func _process(dt: float) -> void:
	_look_by_stick(dt)
	_place(dt)
	_tremble(dt)
	if _ease < 1.0:
		_ease = minf(1.0, _ease + dt / 0.5)
		camera.global_transform = _ease_from.interpolate_with(camera.global_transform, smoothstep(0.0, 1.0, _ease))


## Glides over from another camera instead of cutting.
func ease_from(from: Transform3D) -> void:
	_ease_from = from
	_ease = 0.0
	camera.global_transform = from


## Where the chase camera of a car standing there begins.
func chase_view(car: Transform3D) -> Transform3D:
	var forward := -car.basis.z
	var look := Basis.from_euler(Vector3(-0.2, atan2(-forward.x, -forward.z), 0))
	return Transform3D(look, _chase_place(car, look))


func _place(dt: float) -> void:
	var car := _vehicle.get_global_transform_interpolated() if dt > 0.0 else _vehicle.global_transform
	_idle += dt
	if mode == Mode.CHASE:
		_place_chase(car, dt)
		return
	var anchor := _vehicle.model.eye if mode == Mode.COCKPIT else _vehicle.model.hood_view
	var look := Basis.from_euler(Vector3(_look.y, _look.x, 0))
	camera.global_transform = car * anchor * Transform3D(look, Vector3.ZERO)


func _place_chase(car: Transform3D, dt: float) -> void:
	var forward := -car.basis.z
	var yaw := atan2(-forward.x, -forward.z)
	_chase_yaw = lerp_angle(_chase_yaw, yaw, 1.0 - exp(-5.0 * dt))
	if _idle > RECENTER_DELAY and _vehicle.speed_kmh() > 8.0:
		_look = _look.lerp(Vector2.ZERO, 1.0 - exp(-3.0 * dt))
	var basis_look := Basis.from_euler(Vector3(_look.y - 0.2, _chase_yaw + _look.x, 0))
	var focus := car.origin + Vector3.UP * 1.15
	var wanted := _chase_place(car, basis_look)
	# In at once when something is in the way, back out gently when it is gone
	var reach := focus.distance_to(wanted)
	_chase_reach = reach if dt <= 0.0 or reach < _chase_reach else lerpf(_chase_reach, reach, 1.0 - exp(-5.0 * dt))
	wanted = focus + focus.direction_to(wanted) * _chase_reach
	camera.global_position = wanted
	if wanted.distance_to(focus) > 0.05:
		camera.look_at(focus)


func _chase_place(car: Transform3D, look: Basis) -> Vector3:
	var focus := car.origin + Vector3.UP * 1.15
	var wanted := focus + look.z * CHASE_DISTANCE
	var query := PhysicsRayQueryParameters3D.create(focus, wanted, Layers.SOLID, [_vehicle.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		wanted = hit.position + hit.normal * 0.2
	wanted.y = maxf(wanted.y, 0.3)
	return wanted
