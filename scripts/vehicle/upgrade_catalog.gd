class_name UpgradeCatalog
extends RefCounted
## Upgrades in three stages. Each one multiplies values of the car's VehicleConfig, so the
## simulation uses them without knowing about upgrades.

const STAGES := 3
const STAGE_LEVELS := [1, 3, 5]  ## career level needed for stage 1, 2, 3
const RESPRAY := 25000  ## cents

## id: name, what it does, prices in dollars, {VehicleConfig property: multiplier per stage}
const UPGRADES := {
	&"engine": {"name": "Engine tuning", "text": "More torque over the whole range, and more heat", "prices": [600, 1400, 2800],
			"effects": {"torque_curve": [1.12, 1.26, 1.42]}},
	&"cooling": {"name": "Bigger radiator", "text": "Keeps a hard working engine cool", "prices": [150, 320, 600],
			"effects": {"cooling_capacity": [1.3, 1.7, 2.2]}},
	&"transmission": {"name": "Sports gearbox and clutch", "text": "Faster shifts, a clutch that holds more torque", "prices": [350, 800, 1600],
			"effects": {"shift_time": [0.75, 0.5, 0.3], "clutch_torque": [1.15, 1.35, 1.6]}},
	&"tires": {"name": "Sports tires", "text": "More grip for braking, corners and take-off", "prices": [250, 550, 1100],
			"effects": {"tire_grip": [1.07, 1.15, 1.24]}},
	&"brakes": {"name": "Sports brakes", "text": "More braking force. Only useful with enough grip", "prices": [200, 450, 900],
			"effects": {"brake_torque": [1.12, 1.24, 1.36], "handbrake_torque": [1.12, 1.24, 1.36]}},
	&"suspension": {"name": "Sports suspension", "text": "Stiffer, leans less in corners", "prices": [300, 650, 1300],
			"effects": {"spring_rate": [1.15, 1.3, 1.5], "anti_roll": [1.3, 1.7, 2.2], "damping_ratio": [1.1, 1.2, 1.3]}},
	&"weight": {"name": "Weight reduction", "text": "Everything not needed comes out", "prices": [300, 800, 1800],
			"effects": {"mass": [0.95, 0.9, 0.85]}},
}


## Price in cents of bringing an upgrade to `stage` from the one before.
static func price(id: StringName, stage: int) -> int:
	return UPGRADES[id].prices[stage - 1] * 100


static func spent(upgrades: Dictionary) -> int:
	var total := 0
	for id: StringName in upgrades:
		for stage in range(1, upgrades[id] + 1):
			total += price(id, stage)
	return total


## Writes the values of `base` with the upgrades applied into `target`.
static func apply(base: VehicleConfig, target: VehicleConfig, upgrades: Dictionary) -> void:
	for id: StringName in UPGRADES:
		var stage: int = upgrades.get(id, 0)
		var effects: Dictionary = UPGRADES[id].effects
		for property: String in effects:
			var factor: float = effects[property][stage - 1] if stage > 0 else 1.0
			if property == "torque_curve":
				var curve := base.torque_curve.duplicate()
				for i in curve.size():
					curve[i].y *= factor
				target.torque_curve = curve
			else:
				target.set(property, base.get(property) * factor)


## Unknown ids are dropped, stages stay in range.
static func from_dict(data: Dictionary) -> Dictionary[StringName, int]:
	var result: Dictionary[StringName, int] = {}
	for id: Variant in data:
		if UPGRADES.has(StringName(id)) and int(data[id]) > 0:
			result[StringName(id)] = mini(int(data[id]), STAGES)
	return result
