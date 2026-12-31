class_name Vehicle
extends RigidBody3D
## Drivable car. Takes control inputs, runs engine -> clutch -> gearbox -> wheels -> body.
## Inputs come from VehicleDriverInput now; AI drivers can set the same fields later.

signal impact(delta_v: float)

var last_push := Vector3.ZERO  ## change of velocity in the last impact: points away from what was hit
signal jolted(strength: float, wheel: VehicleWheel)  ## a wheel hit a speed bump or the edge of a pothole, 0..1
signal driver_changed(driver: Node)
signal jack_changed(corner: int)

const SUBSTEPS := 8
const IMPACT_THRESHOLD := 1.2  ## m/s lost within a single tick
const JACK_SECONDS := 0.9
const JOLT_FROM := 0.55  ## m/s at which the road lifts a wheel, from where on it is felt as a knock
const JOLT_FULL := 3.0
const JOLT_MASS := 38.0  ## kg of wheel, tire and axle that are thrown against the body
const JOLT_PAUSE := 0.12
const PULL := 0.045  ## rad that a hard hit on one side turns the front wheels
const JACK_ROLL := deg_to_rad(5.5)
const JACK_PITCH := deg_to_rad(2.0)

@export var config: VehicleConfig  ## this car's own copy once it is in the world
var base_config: VehicleConfig  ## the same without upgrades
var upgrades: Dictionary[StringName, int] = {}  ## upgrade id -> stage

# Controls, 0..1 unless noted
var throttle := 0.0
var brake := 0.0
var steer := 0.0  ## -1 right .. +1 left
var handbrake := 0.0
var clutch := 0.0

var parking_brake := true
var headlights := false
var indicator := 0  ## -1 left, 0 off, +1 right
var horn := false
var washing := false
var driver: Node = null

var engine: EngineSim
var gearbox: Gearbox
var wheels: Array[VehicleWheel] = []
var model: CarModel
var condition: VehicleCondition
@onready var service: VehicleService = $Service

# Set by PerformanceModel from the condition of the parts
var drive_efficiency := 0.9
var clutch_capacity := 190.0
var brake_factor_front := 1.0
var brake_factor_rear := 1.0
var handbrake_factor := 1.0
var steer_wander := 0.0
var steer_authority := 1.0
var drag_factor := 1.0

# Collected here, consumed by WearSystem
var brake_energy_front := 0.0
var brake_energy_rear := 0.0
var clutch_heat := 0.0

var windshield_rain := 0.0  ## 0 clear .. 1 covered with drops
var wiping := false  ## the wipers work by themselves while it rains
var _wiper_time := 0.0
var _sheltered := false
var _shelter_check := 0.0

var jack_corner := -1  ## index into wheels, -1 = standing on its wheels
var _jack_rest := Transform3D.IDENTITY
var _jack_lift := 0.0
var _jack_target := 0.0

var _steer_angle := 0.0
var pull := 0.0  ## rad that a pothole has knocked the steering aside
var _jolt_pause := PackedFloat32Array([0, 0, 0, 0])
var _last_velocity := Vector3.ZERO
var _ignore_impact_ticks := 2
var _blink := 0.0
var _query: PhysicsRayQueryParameters3D


func _ready() -> void:
	base_config = config
	config = config.duplicate()
	mass = config.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = config.center_of_mass
	collision_layer = Layers.VEHICLE
	collision_mask = Layers.WORLD | Layers.VEHICLE | Layers.PROPS | Layers.PLAYER
	can_sleep = false
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.05
	var material := PhysicsMaterial.new()
	material.friction = 0.35
	physics_material_override = material

	condition = VehicleCondition.new(config)
	engine = EngineSim.new(config)
	gearbox = Gearbox.new(config)
	for is_front: bool in [true, false]:
		for side: float in [-1.0, 1.0]:
			wheels.append(VehicleWheel.new(config, is_front, side))
	_query = PhysicsRayQueryParameters3D.new()
	_query.collision_mask = Layers.SOLID
	_query.exclude = [get_rid()]

	model = config.model_script.new()
	add_child(model)
	model.build(config)
	PerformanceModel.apply(self)
	Settings.changed.connect(_apply_settings)
	_apply_settings()


func _apply_settings() -> void:
	gearbox.manual = Settings.manual_transmission
	gearbox.auto_clutch = Settings.auto_clutch


func set_upgrades(value: Dictionary[StringName, int]) -> void:
	upgrades = value
	UpgradeCatalog.apply(base_config, config, upgrades)
	mass = config.mass
	for wheel in wheels:
		wheel.update_travel()
	PerformanceModel.apply(self)


func repaint(color: Color) -> void:
	config.paint = color
	model.set_paint(color)


## Signed speed along the car's nose, m/s.
func forward_speed() -> float:
	return -linear_velocity.dot(global_basis.z)


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func toggle_ignition() -> void:
	if engine.state == EngineSim.State.OFF:
		engine.start()
	else:
		engine.stop()


func set_driver(value: Node) -> void:
	driver = value
	if value == null:
		throttle = 0.0
		brake = 0.0
		steer = 0.0
		handbrake = 0.0
		clutch = 0.0
		horn = false
		washing = false
		parking_brake = true
	driver_changed.emit(value)


func seat_transform() -> Transform3D:
	return global_transform * model.eye


# --- Jack -------------------------------------------------------------------

## Holds the car still with one corner in the air.
func jack_up(corner: int, instantly := false) -> void:
	_jack_rest = global_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	jack_corner = corner
	_jack_target = 1.0
	_jack_lift = 1.0 if instantly else 0.0
	jack_changed.emit(corner)


func lower_jack(instantly := false) -> void:
	_jack_target = 0.0
	if instantly and jack_corner >= 0:
		_jack_lift = 0.0
		_leave_jack()


func is_lifted() -> bool:
	return jack_corner >= 0 and _jack_lift >= 1.0 and _jack_target > 0.0


## Where the car stands, or will stand once it is off the jack.
func rest_transform() -> Transform3D:
	return _jack_rest if jack_corner >= 0 else global_transform


func _update_jack(dt: float) -> void:
	_ignore_impact_ticks = 3
	_jack_lift = move_toward(_jack_lift, _jack_target, dt / JACK_SECONDS)
	# Tilts around the far wheels, so the other corners stay near the ground.
	var side := wheels[jack_corner].side
	var end := 1.0 if wheels[jack_corner].front else -1.0
	var side_pivot := Vector3(-side * config.track_width * 0.5, 0, 0)
	var end_pivot := Vector3(0, 0, config.rear_axle_z if end > 0.0 else config.front_axle_z)
	var roll := Basis(Vector3.BACK, side * JACK_ROLL * _jack_lift)
	var pitch := Basis(Vector3.RIGHT, end * JACK_PITCH * _jack_lift)
	global_transform = _jack_rest * Transform3D(roll, side_pivot - roll * side_pivot) \
			* Transform3D(pitch, end_pivot - pitch * end_pivot)
	if _jack_target == 0.0 and _jack_lift == 0.0:
		_leave_jack()


func _leave_jack() -> void:
	global_transform = _jack_rest
	freeze = false
	jack_corner = -1
	parking_brake = true
	_ignore_impact_ticks = 3
	jack_changed.emit(-1)


## Moves the car without treating the jump as a crash.
func teleport(target: Transform3D) -> void:
	lower_jack(true)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = target
	_last_velocity = Vector3.ZERO
	_ignore_impact_ticks = 3
	for wheel in wheels:
		wheel.omega = 0.0
	parking_brake = true
	gearbox.select(Gearbox.NEUTRAL)
	reset_physics_interpolation()


## Moves the car with the land under it: it keeps its speed and feels nothing.
func move_by(way: Vector3) -> void:
	global_position += way
	_jack_rest.origin += way
	reset_physics_interpolation()


## Puts the car somewhere else as it is, also when it stands on the jack.
func move_to(target: Transform3D) -> void:
	var offset := rest_transform().affine_inverse() * global_transform
	_jack_rest = target
	global_transform = target * offset
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	_ignore_impact_ticks = 3
	reset_physics_interpolation()


## Goes on driving at another place.
func carry_over(target: Transform3D, speed: float) -> void:
	global_transform = target
	angular_velocity = Vector3.ZERO
	linear_velocity = -target.basis.z * speed
	_last_velocity = linear_velocity
	_ignore_impact_ticks = 3
	for wheel in wheels:
		wheel.omega = speed / wheel.radius
	reset_physics_interpolation()


func to_dict() -> Dictionary:
	return {"model": String(config.id), "paint": config.paint.to_html(), "upgrades": RepairJob.plain(upgrades),
			"transform": SaveGame.pack_transform(rest_transform()), "jack": jack_corner, "condition": condition.to_dict()}


func from_dict(data: Dictionary) -> void:
	condition.from_dict(data.get("condition", {}))
	repaint(Color.from_string(data.get("paint", ""), base_config.paint))
	set_upgrades(UpgradeCatalog.from_dict(data.get("upgrades", {})))
	teleport(SaveGame.unpack_transform(data.get("transform"), global_transform))
	var corner := int(data.get("jack", -1))
	if corner >= 0 and corner < 4:
		jack_up(corner, true)


func _physics_process(dt: float) -> void:
	if jack_corner >= 0:
		_update_jack(dt)
	_detect_impact()
	condition.tick(self, dt)
	_update_steering(dt)
	_update_suspension(dt)
	_update_drivetrain(dt)
	for wheel in wheels:
		wheel.apply_forces(self, dt)
		wheel.integrate_spin(dt)
	apply_central_force(-linear_velocity * linear_velocity.length() * 0.6 * config.drag_area * drag_factor)
	_update_rain(dt)
	_update_model(dt)


func _update_rain(dt: float) -> void:
	_shelter_check -= dt
	if _shelter_check <= 0.0:
		_shelter_check = 0.3
		if Climate.rain > 0.0:
			var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.6, global_position + Vector3.UP * 12.0, Layers.WORLD)
			_sheltered = not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	var falling := 0.0 if _sheltered else Climate.rain
	wiping = falling > 0.05 and driver != null and condition.electrical.powered
	windshield_rain += (falling * 0.35 - (1.1 * windshield_rain + 0.1 if wiping else 0.02)) * dt
	windshield_rain = clampf(windshield_rain, 0.0, 1.0)
	condition.windshield_dirt = maxf(0.0, condition.windshield_dirt - falling * 0.02 * dt)
	if wiping or _wiper_time > 0.0:
		_wiper_time += dt / 1.2
		if _wiper_time >= 1.0:
			_wiper_time = fposmod(_wiper_time, 1.0) if wiping else 0.0
	model.update_rain(windshield_rain, sin(_wiper_time * PI))


func _detect_impact() -> void:
	var change := linear_velocity - _last_velocity
	var delta := change.length()
	_last_velocity = linear_velocity
	if _ignore_impact_ticks > 0:
		_ignore_impact_ticks -= 1
	elif delta > IMPACT_THRESHOLD:
		DamageSystem.apply_impact(condition, global_basis.inverse() * change)
		last_push = change
		impact.emit(delta)


func _update_steering(dt: float) -> void:
	# At speed the lock is limited to roughly what the tires can use; on loose ground they need more.
	var speed := maxf(absf(forward_speed()), 1.0)
	var usable := atan(config.wheelbase() * config.tire_grip * 9.81 / (speed * speed)) + deg_to_rad(56.0 / SurfaceMap.bite(wheels[0].surface))
	var limit := minf(deg_to_rad(config.max_steer_degrees), usable)
	var target := steer * limit * steer_authority + steer_wander * clampf(speed / 15.0, 0.0, 1.0)
	var rate := 3.0 if absf(target) < absf(_steer_angle) else 1.6
	_steer_angle = move_toward(_steer_angle, target, rate * dt * maxf(limit, 0.15) / 0.6)
	for wheel in wheels:
		if wheel.front:
			wheel.steer = _steer_angle + pull


func _update_suspension(dt: float) -> void:
	var space := get_world_3d().direct_space_state
	for wheel in wheels:
		wheel.update_contact(self, space, _query, dt)
	for i in [0, 2]:
		var left := wheels[i]
		var right := wheels[i + 1]
		var transfer := (left.compression - right.compression) * config.anti_roll
		if left.grounded:
			left.load = maxf(0.0, left.load + transfer)
		if right.grounded:
			right.load = maxf(0.0, right.load - transfer)
	_feel_edges(dt)
	for wheel in wheels:
		wheel.prepare_tire(self)


## Knocks from speed bumps and potholes: the thrown-up wheel hits the body, and one on its own tugs at the steering.
func _feel_edges(dt: float) -> void:
	pull *= exp(-7.0 * dt)
	for i in 4:
		_jolt_pause[i] = maxf(0.0, _jolt_pause[i] - dt)
		var wheel := wheels[i]
		if wheel.climb < JOLT_FROM or _jolt_pause[i] > 0.0:
			continue
		_jolt_pause[i] = JOLT_PAUSE
		var strength := clampf((wheel.climb - JOLT_FROM) / (JOLT_FULL - JOLT_FROM), 0.02, 1.0)
		apply_impulse(Vector3.UP * minf(wheel.climb, JOLT_FULL) * JOLT_MASS, wheel.contact - global_position)
		if wheel.front:
			pull = clampf(pull - wheel.side * PULL * (0.3 + 0.7 * strength), -PULL, PULL)
		jolted.emit(strength, wheel)


func _update_drivetrain(dt: float) -> void:
	engine.tick(dt)
	gearbox.tick(dt, throttle, brake > 0.05 or handbrake > 0.05 or parking_brake, clutch,
			engine.rpm(), _driven_omega(), forward_speed())
	var ratio := gearbox.ratio()
	var driven := 0
	for wheel in wheels:
		driven += int(wheel.driven)
	var axle_inertia := driven * config.wheel_inertia
	var capacity := clutch_capacity * gearbox.engagement
	var engine_throttle := 0.0 if gearbox.is_shifting() else throttle
	var step := dt / SUBSTEPS
	var brakes := PackedFloat32Array()
	for wheel in wheels:
		var torque := _brake_torque(wheel)
		brakes.append(torque)
		var energy := torque * absf(wheel.omega) * dt
		if wheel.front:
			brake_energy_front += energy
		else:
			brake_energy_rear += energy
	for i in SUBSTEPS:
		engine.integrate(engine_throttle, step)
		if capacity > 0.0 and ratio != 0.0:
			var slip := engine.omega - _driven_omega() * ratio
			var inverse := 1.0 / config.engine_inertia + ratio * ratio / axle_inertia
			var torque := clampf(slip / step / inverse, -capacity, capacity)
			clutch_heat += absf(torque * slip) * step
			engine.omega = maxf(0.0, engine.omega - torque / config.engine_inertia * step)
			for wheel in wheels:
				if wheel.driven:
					wheel.omega += torque * ratio * drive_efficiency / axle_inertia * step
		for w in 4:
			wheels[w].substep(brakes[w], step)


func _driven_omega() -> float:
	var total := 0.0
	var count := 0
	for wheel in wheels:
		if wheel.driven:
			total += wheel.omega
			count += 1
	return total / count


func _brake_torque(wheel: VehicleWheel) -> float:
	var bias := config.brake_front_bias if wheel.front else 1.0 - config.brake_front_bias
	var torque := brake * config.brake_torque * bias * 0.5 * (brake_factor_front if wheel.front else brake_factor_rear)
	if not wheel.front:
		var hand := 1.0 if parking_brake else handbrake
		torque += hand * config.handbrake_torque * 0.5 * handbrake_factor
	return torque


func indicator_lit() -> bool:
	return indicator != 0 and _blink < 0.36 and condition.electrical.powered \
			and condition.health(&"indicators") > 5.0


func _update_model(dt: float) -> void:
	_blink = fposmod(_blink + dt, 0.72) if indicator != 0 else 0.0
	model.update_wheels(wheels)
	model.update_controls((_steer_angle + pull) / deg_to_rad(config.max_steer_degrees),
			absf(forward_speed()) * 3.6, engine.rpm())
	model.update_minor_gauges(condition.fluid(&"fuel").fraction(), condition.cooling.temperature)
	var rear_lamps := condition.electrical.powered and condition.health(&"tail_lights") > 5.0
	model.update_lights(headlights and condition.electrical.powered, brake > 0.02 and rear_lamps,
			gearbox.gear == Gearbox.REVERSE and rear_lamps, indicator if indicator_lit() else 0, rear_lamps)
	model.update_condition(condition)
