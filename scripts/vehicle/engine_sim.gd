class_name EngineSim
extends RefCounted
## Crankshaft model: starter, combustion torque, friction, idle governor, limiter, stalling.
## PerformanceModel sets the condition fields; this class only knows their mechanical meaning.

signal started
signal stopped(stalled: bool)
signal start_failed(clicked: bool)  ## clicked: the starter had no strength to turn

enum State { OFF, CRANKING, RUNNING }

const RPM := 60.0 / TAU
const CRANK_RPM := 260.0
const CRANK_LIMIT := 3.5  ## seconds before the driver gives up
const COMBUSTION_EFFICIENCY := 0.28

var state := State.OFF
var omega := 0.0  ## crankshaft speed, rad/s
var load_factor := 0.0  ## 0..1 effective throttle, used by audio and gauges
var fuel_energy := 0.0  ## J of fuel burnt since the last take_fuel_energy()

# Condition
var power := 1.0
var friction_scale := 1.0
var misfire_rate := 0.0  ## misfires per second
var can_run := true
var crank_strength := 1.0

var _config: VehicleConfig
var _crank_left := 0.0
var _crank_time := 0.0
var _stall_grace := 0.0
var _misfire_left := 0.0
var _limiter := false


func _init(config: VehicleConfig) -> void:
	_config = config


func rpm() -> float:
	return omega * RPM


func is_running() -> bool:
	return state == State.RUNNING


func is_misfiring() -> bool:
	return _misfire_left > 0.0


func take_fuel_energy() -> float:
	var energy := fuel_energy
	fuel_energy = 0.0
	return energy


func start() -> void:
	if state != State.OFF:
		return
	if crank_strength < 0.12:
		start_failed.emit(true)
		return
	state = State.CRANKING
	_crank_left = _config.crank_time
	_crank_time = 0.0


func stop(stalled := false) -> void:
	if state != State.OFF:
		state = State.OFF
		load_factor = 0.0
		stopped.emit(stalled)


## Call once per physics tick, before the drivetrain substeps.
func tick(dt: float) -> void:
	_misfire_left = maxf(0.0, _misfire_left - dt)
	match state:
		State.CRANKING:
			_crank_left -= dt * crank_strength
			_crank_time += dt
			if _crank_left <= 0.0 and can_run:
				state = State.RUNNING
				_stall_grace = 1.0
				started.emit()
			elif _crank_time > CRANK_LIMIT or crank_strength < 0.12:
				state = State.OFF
				start_failed.emit(false)
		State.RUNNING:
			_stall_grace = maxf(0.0, _stall_grace - dt)
			if not can_run or (_stall_grace == 0.0 and rpm() < _config.stall_rpm):
				stop(true)
			elif misfire_rate > 0.0 and randf() < misfire_rate * dt:
				_misfire_left = randf_range(0.05, 0.13)


## Integrates the engine's own torque. The clutch acts on omega separately.
func integrate(throttle: float, dt: float) -> void:
	var speed := rpm()
	var friction := (_config.engine_friction.x + _config.engine_friction.y * absf(speed)) * friction_scale
	var torque := 0.0
	match state:
		State.RUNNING:
			var full := _config.torque_at(speed)
			# Idle governor: feed-forward for friction plus a proportional correction.
			var idle := friction / (friction + maxf(full * power, 1.0)) \
					+ (_config.idle_rpm - speed) * 0.0015
			load_factor = clampf(maxf(throttle, idle), 0.0, 1.0)
			if speed > _config.redline_rpm:
				_limiter = true
			elif speed < _config.redline_rpm - 150.0:
				_limiter = false
			if _limiter:
				load_factor = 0.0
			fuel_energy += load_factor * (full + friction) * omega * dt / COMBUSTION_EFFICIENCY
			torque = -friction if is_misfiring() else lerpf(-friction, full * power, load_factor)
		State.CRANKING:
			omega = move_toward(omega, CRANK_RPM * crank_strength / RPM, 90.0 * dt)
			return
		State.OFF:
			# Without combustion, compression stops the crank quickly.
			omega = move_toward(omega, 0.0, 2.0 * friction / _config.engine_inertia * dt)
			return
	omega = maxf(0.0, omega + torque / _config.engine_inertia * dt)
