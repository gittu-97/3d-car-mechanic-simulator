class_name VehicleWheel
extends RefCounted
## One wheel: ray suspension, contact state and an impulse-limited friction-circle tire.

const CORNER_C := 1.35  ## slip-angle curve; with SurfaceMap.bite() it peaks near 9 degrees on asphalt, 18 on grass
const DIP_RATE := 1.5  ## m/s, softens the edge between road and field
const LATERAL_RELAX := 0.8
const DROP := 75.0  ## m/s2 at which the spring pushes a hanging wheel down: a fast car flies over the first part of a hole
const SQUASH := 0.6  ## the tire gives way at an edge, so it pushes the car back less than a hard one

var front: bool
var driven: bool
var side: float  ## -1 left, +1 right
var top: Vector3  ## local position of the wheel centre at full bump
var travel: float
var omega := 0.0  ## rad/s, positive rolls forward
var spin := 0.0  ## accumulated visual angle
var steer := 0.0
var compression := 0.0
var grounded := false
var contact := Vector3.ZERO
var normal := Vector3.UP
var load := 0.0  ## N on the contact patch
var surface := SurfaceMap.Kind.ASPHALT
var radius: float  ## smaller when the tire is flat
var grip_factor := 1.0
var rolling_factor := 1.0
var damping_factor := 1.0
var spring_factor := 1.0
var slip_speed := 0.0  ## m/s of sliding at the contact, for audio

var rise := 0.0  ## m that a speed bump lifts, or a pothole lowers, this wheel
var climb := 0.0  ## m/s at which the road lifts it: how hard it hits an edge
var on_thing: Object = null  ## the RoadRelief.Bump or Hole below it

var _fall := 0.0
var _forward := Vector3.FORWARD
var _right := Vector3.RIGHT
var _v_long := 0.0
var _v_lat := 0.0
var _share := 0.0  ## kg of the car this wheel has to move
var _grip_force := 0.0
var _long_impulse := 0.0
var _dip := 0.0  ## m the uneven ground lies lower under this wheel
var _config: VehicleConfig


func _init(config: VehicleConfig, is_front: bool, p_side: float) -> void:
	_config = config
	radius = config.wheel_radius
	front = is_front
	side = p_side
	driven = config.drives_axle(is_front)
	top = Vector3(side * config.track_width * 0.5, config.wheel_radius + config.bump_travel,
			config.front_axle_z if is_front else config.rear_axle_z)
	update_travel()


## Static load decides droop, so every car sits level at its design height.
func update_travel() -> void:
	var arm := absf((_config.rear_axle_z if front else _config.front_axle_z) - _config.center_of_mass.z)
	var static_load := _config.mass * 9.81 * arm / _config.wheelbase() * 0.5
	travel = _config.bump_travel + static_load / _config.spring_rate


func center() -> Vector3:
	return top + Vector3.DOWN * (travel - compression)


func update_contact(body: RigidBody3D, space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D, dt: float) -> void:
	var up := body.global_basis.y
	var origin := body.to_global(top)
	query.from = origin + up * 0.25
	query.to = origin - up * (travel + radius + RoadRelief.BUMP_HEIGHT)  # a bump may reach a wheel that hangs over the flat road
	var hit := space.intersect_ray(query)
	var previous := compression
	grounded = not hit.is_empty() and up.dot(hit.normal) > 0.3
	if grounded:
		contact = hit.position
		normal = hit.normal
		_follow_relief(body, hit.collider, dt)
		grounded = (origin - contact).dot(up) <= travel + radius
	else:
		_forget_relief()
	if not grounded:
		compression = move_toward(compression, 0.0, 2.0 * dt)
		load = 0.0
		climb = 0.0
		return
	surface = SurfaceMap.kind_for(hit.collider, contact)
	_dip = move_toward(_dip, SurfaceMap.dip(surface, contact), DIP_RATE * dt)
	var distance := (origin - contact).dot(up) + _dip
	compression = clampf(travel + radius - distance, 0.0, travel + 0.05)
	var rate := _config.spring_rate * spring_factor
	var damper := 2.0 * _config.damping_ratio * damping_factor * sqrt(_config.spring_rate * _config.mass * 0.25)
	load = rate * compression + damper * clampf((compression - previous) / dt, -3.0, 3.0)
	load += maxf(0.0, compression - travel + 0.02) * _config.spring_rate * 10.0  # bump stop
	load = maxf(0.0, load)


## Speed bumps and potholes: moves the contact up or down and tilts it towards the edge the tire touches.
func _follow_relief(body: RigidBody3D, ground: Object, dt: float) -> void:
	var map: SurfaceMap = ground.get_meta(&"surface_map") if ground.has_meta(&"surface_map") else null
	if map == null or map.relief == null:
		_forget_relief()
		return
	var here := Vector2(contact.x, contact.z)
	var heading := -body.global_basis.z.rotated(body.global_basis.y, steer)
	var ahead := Vector2(heading.x, heading.z).normalized()
	var stand := map.relief.tire(here, ahead, radius)
	on_thing = map.relief.touched(here, ahead) if stand.x != 0.0 or rise != 0.0 else null
	if stand.x < rise:
		_fall += DROP * dt
		rise = maxf(stand.x, rise - _fall * dt)
		climb = 0.0
	else:
		_fall = 0.0
		climb = lerpf(climb, (stand.x - rise) / dt, 0.5)
		rise = stand.x
	contact += normal * rise
	if rise == stand.x and stand.y != 0.0:
		var lean := stand.y * SQUASH
		normal = (normal * sqrt(1.0 - lean * lean) - heading.slide(normal).normalized() * lean).normalized()


func _forget_relief() -> void:
	rise = 0.0
	climb = 0.0
	_fall = 0.0
	on_thing = null


func prepare_tire(body: RigidBody3D) -> void:
	_long_impulse = 0.0
	slip_speed = 0.0
	if not grounded:
		return
	var heading := -body.global_basis.z.rotated(body.global_basis.y, steer)
	_forward = heading.slide(normal).normalized()
	_right = _forward.cross(normal)
	var arm := contact - body.to_global(body.center_of_mass)
	var velocity := body.linear_velocity + body.angular_velocity.cross(arm)
	_v_long = velocity.dot(_forward)
	_v_lat = velocity.dot(_right)
	_share = maxf(load / 9.81, 1.0)
	_grip_force = load * _config.tire_grip * grip_factor * SurfaceMap.grip(surface)


## One drivetrain substep: brakes, rolling resistance and longitudinal grip.
func substep(brake: float, dt: float) -> void:
	var inertia := _config.wheel_inertia
	var drag := brake
	if grounded:
		# Never enough to lock the wheel by itself
		drag += radius * minf(load * SurfaceMap.rolling(surface, _v_long, _config.soft_ground_drag) * rolling_factor, _grip_force * 0.6)
	omega = move_toward(omega, 0.0, drag / inertia * dt)
	if not grounded:
		return
	if omega == 0.0 and drag > 0.0:
		# Wheel held by the brake: stops the car directly if the brake can take it. Otherwise,
		# say with rolling resistance alone, the ground sets the wheel turning again below.
		var hold := clampf(-_v_long * _share / dt, -_grip_force, _grip_force)
		if absf(hold) * radius <= drag:
			_apply_long(hold, dt)
			return
	var slip := omega * radius - _v_long
	var force := slip / dt / (radius * radius / inertia + 1.0 / _share)
	force = clampf(force, -_grip_force, _grip_force)
	omega -= force * radius / inertia * dt
	_apply_long(force, dt)


func _apply_long(force: float, dt: float) -> void:
	_long_impulse += force * dt
	_v_long += force / _share * dt


## Combines both directions inside the friction circle and pushes the body.
func apply_forces(body: RigidBody3D, dt: float) -> void:
	if not grounded:
		return
	var long_force := _long_impulse / dt
	var slip_angle := atan2(absf(_v_lat), maxf(absf(_v_long), 0.5))
	var cornering := _grip_force * sin(CORNER_C * atan(SurfaceMap.bite(surface) * tan(minf(slip_angle, 1.5))))
	var cancel := absf(_v_lat) * _share / dt * LATERAL_RELAX
	var lat_force := -signf(_v_lat) * minf(cornering, cancel)
	var total := Vector2(long_force, lat_force)
	if total.length() > _grip_force:
		total = total.normalized() * _grip_force
	var offset := contact - body.global_position
	body.apply_force(normal * load + _forward * total.x + _right * total.y, offset)
	var spin_slip := absf(omega * radius - _v_long)
	slip_speed = maxf(spin_slip - 0.8, 0.0)
	if slip_angle > 0.14 and absf(_v_lat) > 1.0:
		slip_speed += absf(_v_lat)


func integrate_spin(dt: float) -> void:
	spin = fposmod(spin + omega * dt, TAU)
