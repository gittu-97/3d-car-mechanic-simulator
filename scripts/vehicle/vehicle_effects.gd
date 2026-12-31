class_name VehicleEffects
extends Node3D
## Visible symptoms: steam from the hood, exhaust smoke, and dirt thrown up by the wheels. Also pops a wrecked hood open.

var _steam: CPUParticles3D
var _smoke: CPUParticles3D
var _dirt: CPUParticles3D
var _tire_smoke: CPUParticles3D
var _spray: CPUParticles3D
var _splash := 0.0  ## s that a wheel still throws up the water of a pothole
var _dirt_from := SurfaceMap.Kind.ASPHALT
@onready var _vehicle: Vehicle = get_parent()


func _ready() -> void:
	_steam = _emitter(Color(0.95, 0.95, 0.95, 0.42), 1.6, 40)
	_steam.local_coords = true  # stays over the hood instead of blowing through the cabin
	_smoke = _emitter(Color(0.4, 0.44, 0.52, 0.34), 1.2, 30)
	_smoke.scale_amount_min = 0.25
	_smoke.scale_amount_max = 0.6
	_smoke.direction = Vector3(0, 0.2, 1)
	_dirt = _emitter(Color.WHITE, 1.8, 48)
	_dirt.lifetime = 0.9
	_dirt.direction = Vector3(0, 0.55, 1)
	_dirt.spread = 28.0
	_dirt.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_tire_smoke = _emitter(Color(0.85, 0.85, 0.87, 0.22), 0.9, 40)
	_tire_smoke.lifetime = 1.4
	_tire_smoke.scale_amount_max = 1.8
	_tire_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray = _emitter(Color(0.85, 0.88, 0.92, 0.12), 2.2, 44)
	_spray.lifetime = 0.55
	_spray.direction = Vector3(0, 0.5, 1)
	_spray.spread = 24.0
	_spray.gravity = Vector3(0, -3.0, 0)
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	await _vehicle.ready
	_dirt.position = Vector3(0, 0.1, _vehicle.config.rear_axle_z + 0.2)
	_dirt.emission_box_extents = Vector3(_vehicle.config.track_width * 0.5, 0.03, 0.05)
	for low: CPUParticles3D in [_tire_smoke, _spray]:
		low.position = _dirt.position
		low.emission_box_extents = _dirt.emission_box_extents
	_vehicle.impact.connect(_on_impact)
	_vehicle.jolted.connect(func(_strength: float, wheel: VehicleWheel) -> void:
		var hole := wheel.on_thing as RoadRelief.Hole
		if hole and hole.water + SurfaceMap.wetness > 0.3:
			_splash = 0.18)
	_steam.position = _vehicle.model.steam_point
	_smoke.position = _vehicle.model.exhaust_point


func _emitter(color: Color, speed: float, amount: int) -> CPUParticles3D:
	var node := CPUParticles3D.new()
	node.emitting = false
	node.amount = amount
	node.lifetime = 1.8
	node.local_coords = false
	node.direction = Vector3.UP
	node.spread = 22.0
	node.gravity = Vector3(0, 0.7, 0)
	node.initial_velocity_min = speed * 0.6
	node.initial_velocity_max = speed
	node.angle_max = 360.0
	node.scale_amount_min = 0.5
	node.scale_amount_max = 1.1
	var growth := Curve.new()
	growth.add_point(Vector2(0, 0.25))
	growth.add_point(Vector2(1, 1.0))
	node.scale_amount_curve = growth
	var fade := Gradient.new()
	fade.set_color(0, color)
	fade.set_color(1, Color(color, 0.0))
	node.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.9
	quad.material = Surfaces.smoke(1.0 if color.r > 0.9 else 0.4, 0.35)
	node.mesh = quad
	add_child(node)
	return node


func is_throwing_dirt() -> bool:
	return _dirt.emitting


## Dust on dry gravel, soil and grass on the lawn; soaked gravel does not dust.
func _update_dirt() -> void:
	var kind := SurfaceMap.Kind.ASPHALT
	var slip := 0.0
	for wheel in _vehicle.wheels:
		if wheel.grounded and SurfaceMap.is_loose(wheel.surface):
			kind = wheel.surface
			slip = maxf(slip, wheel.slip_speed)
	var dusty := kind == SurfaceMap.Kind.GRASS or SurfaceMap.wetness < 0.4
	_dirt.emitting = SurfaceMap.is_loose(kind) and dusty and (slip > 1.5 or _vehicle.linear_velocity.length() > (9.0 if kind == SurfaceMap.Kind.GRASS else 4.0))
	if _dirt.emitting and kind != _dirt_from:
		_dirt_from = kind
		var grass := kind == SurfaceMap.Kind.GRASS
		var color := Color(0.2, 0.17, 0.09, 0.5) if grass else Color(0.62, 0.57, 0.48, 0.32)
		_dirt.color_ramp.set_color(0, color)
		_dirt.color_ramp.set_color(1, Color(color, 0.0))
		_dirt.scale_amount_min = 0.15 if grass else 0.5
		_dirt.scale_amount_max = 0.4 if grass else 1.4
		_dirt.gravity = Vector3(0, -4.0 if grass else 0.3, 0)


## Smoke of sliding tires on a dry road, spray on a wet one.
func _update_tires() -> void:
	var slip := 0.0
	var hard := 0
	for wheel in _vehicle.wheels:
		if wheel.grounded and not SurfaceMap.is_loose(wheel.surface):
			slip = maxf(slip, wheel.slip_speed)
			hard += 1
	_tire_smoke.emitting = slip > 4.0 and SurfaceMap.wetness < 0.35
	_spray.emitting = _splash > 0.0 or hard > 1 and SurfaceMap.wetness > 0.4 and _vehicle.linear_velocity.length() > 7.0


func _on_impact(delta: float) -> void:
	if delta < 1.5:
		return
	var side := _vehicle.global_basis.inverse() * _vehicle.last_push.normalized() * Vector3(1, 0, 1)
	var at := _vehicle.to_global(Vector3(-side.x * 0.85, 0.55, -side.z * 2.0))
	Effects.burst(&"dust", at)
	Effects.burst(&"sparks", at)
	if delta > 4.0:
		Effects.burst(&"shards", at)


func is_steaming() -> bool:
	return _steam.emitting


func is_smoking() -> bool:
	return _smoke.emitting


func _physics_process(dt: float) -> void:
	_splash -= dt
	_update_dirt()
	_update_tires()
	var state := _vehicle.condition
	var temperature := state.cooling.temperature
	var leaking := state.health(&"radiator") < 30.0 and temperature > 80.0 and state.fluid(&"coolant").level > 0.0
	_steam.emitting = temperature > CoolingSystem.WARN_AT or leaking
	# Oil or unburnt fuel in the exhaust
	_smoke.emitting = _vehicle.engine.is_running() \
			and (state.health(&"engine") < 40.0 or state.health(&"spark_plugs") < 20.0)
	var hood: HingedPanel = _vehicle.model.panels[&"hood"]
	if state.part(&"hood").is_installed() and state.health(&"hood") < 15.0 and _vehicle.speed_kmh() > 60.0 and not hood.is_open:
		hood.set_open(true)  # the bent latch gives way
