class_name LubricationSystem
extends RefCounted
## Engine oil: consumption, leaks, aging, and the damage done when it is missing.

const SAFE_QUALITY := 0.55

var quality := 1.0  ## 0 = metal on metal, 1 = perfect film


func tick(car: Vehicle, km: float, dt: float) -> void:
	var state := car.condition
	var oil := state.fluid(&"engine_oil")
	var engine_wear := 1.0 - state.health(&"engine") / 100.0
	oil.drain(km * 0.0003 * SimBalance.WEAR * (1.0 + 3.0 * engine_wear))
	var leak := clampf((50.0 - state.health(&"oil_pan")) / 50.0, 0.0, 1.0)
	oil.drain(leak * leak * 0.03 * dt)
	if car.engine.is_running() and not state.fitted(&"oil_filter"):
		oil.drain(0.15 * dt)  # pumped straight out of the open filter mount
	var dirt_rate := 1.0 + 2.0 * (1.0 - state.effect(&"oil_filter", 0.0))
	oil.degrade(km * 0.0001 * SimBalance.WEAR * dirt_rate)

	quality = smoothstep(0.02, 0.4, oil.fraction()) * lerpf(0.6, 1.0, oil.condition)
	if not car.engine.is_running():
		return
	var strain := car.engine.rpm() / 3000.0
	if quality < SAFE_QUALITY:
		var lack := 1.0 - quality / SAFE_QUALITY
		state.part(&"engine").add_damage(lack * lack * 1.1 * strain * dt)
	# Extra wear from tired oil and from holding the limiter.
	var abuse := (1.0 - quality) * 0.001 * strain
	if car.engine.rpm() > car.config.redline_rpm * 0.97:
		abuse += 0.015
	state.part(&"engine").add_wear(abuse * dt)
