class_name VehicleComponent
extends RefCounted
## One physical part of one car. Health is what wear and damage have left over.

const PUNCTURED := &"punctured"

var id: StringName
var display_name: String
var category: ComponentCatalog.Category
var wear_per_km: float
var zones: Dictionary
var wear := 0.0  ## % lost to use
var damage := 0.0  ## % lost to crashes, heat or lack of oil
var fault := &""  ## a specific defect besides low health, e.g. PUNCTURED
## Steps of ServiceCatalog done so far. 0 = fitted; in between the part is loose or missing.
var service_step := 0
var _removed_at: int

## What the car gets out of the part: nothing while it is loose or missing.
var health: float:
	get:
		return raw_health if service_step == 0 else 0.0
## State of the part itself, fitted or not.
var raw_health: float:
	get:
		return clampf(100.0 - wear - damage, 0.0, 100.0) if service_step != _removed_at else 0.0


func _init(p_id: StringName) -> void:
	id = p_id
	var data: Array = ComponentCatalog.PARTS[p_id]
	display_name = data[0]
	category = data[1]
	wear_per_km = data[2]
	zones = data[3]
	_removed_at = ServiceCatalog.removal(p_id).size()


## For text from a save: faults this version does not know count as none.
static func known_fault(text: String) -> StringName:
	return PUNCTURED if StringName(text) == PUNCTURED else &""


func is_fitted() -> bool:
	return service_step == 0


## False while the slot is empty. A loose part is still there.
func is_installed() -> bool:
	return service_step != _removed_at


func add_wear(percent: float) -> void:
	if is_installed():
		wear = minf(wear + percent, 100.0 - damage)


func add_damage(percent: float) -> void:
	if is_installed():
		damage = minf(damage + percent, 100.0 - wear)


## Restores the part to at least `minimum` health, taking damage off first.
func patch_up(minimum: float) -> void:
	var missing := minimum - health
	if missing > 0.0:
		var from_damage := minf(damage, missing)
		damage -= from_damage
		wear -= missing - from_damage


func set_health(value: float) -> void:
	wear = 100.0 - clampf(value, 0.0, 100.0)
	damage = 0.0


func status() -> String:
	if not is_installed():
		return "Missing"
	if not is_fitted():
		return "Loose"
	if fault != &"":
		return String(fault).capitalize()
	if health <= 0.0:
		return "Failed"
	if health < 20.0:
		return "Critical"
	if health < 45.0:
		return "Worn"
	if health < 75.0:
		return "Needs attention"
	return "Good"
