class_name DamageSystem
extends RefCounted
## Spreads collision damage over the parts on the side that was hit.

const PERCENT_PER_MS := 4.0  ## damage per m/s of sudden speed change, before fragility
const HARMLESS := 1.0  ## m/s


## `delta_v` is the sudden velocity change in the car's own axes (-Z forward).
static func apply_impact(state: VehicleCondition, delta_v: Vector3) -> void:
	# The car is pushed away from the obstacle, so the obstacle is on the opposite side.
	var towards := -delta_v
	var sides := {
		&"front": -towards.z, &"rear": towards.z,
		&"left": -towards.x, &"right": towards.x,
		&"under": -towards.y,
	}
	for zone: StringName in sides:
		var hit: float = sides[zone] - HARMLESS
		if hit <= 0.0:
			continue
		for part: VehicleComponent in state.parts.values():
			var fragility: float = part.zones.get(zone, 0.0)
			if fragility > 0.0:
				part.add_damage(hit * PERCENT_PER_MS * fragility * state.rng.randf_range(0.7, 1.3))
		if hit > 3.0:
			_maybe_puncture(state, zone, hit)


static func _maybe_puncture(state: VehicleCondition, zone: StringName, hit: float) -> void:
	for corner in ComponentCatalog.CORNERS:
		var tire := state.part(StringName("tire_" + corner))
		var exposure: float = tire.zones.get(zone, 0.0)
		if tire.is_installed() and state.rng.randf() < exposure * hit * 0.06:
			tire.fault = VehicleComponent.PUNCTURED
