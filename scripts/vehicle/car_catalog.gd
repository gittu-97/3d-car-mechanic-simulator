class_name CarCatalog
extends RefCounted
## Every car model in the game. To add one: data file and prefab named after its id, and the id here.

const IDS: Array[StringName] = [&"finch_900", &"marlin_1300", &"bison_4x4", &"harrier_gt"]  ## cheapest first
## Cars that only drive in traffic: they need the data file with a kit, but no prefab.
const TRAFFIC: Array[StringName] = [&"riverside_88", &"fairheaven_sw_84", &"fairheaven_lt_80", &"sialia_sw_68", &"conquer_89_pickup", &"sanremo_70", &"duke_69", &"ukrainer_79"]
const PAINTS := [Color(0.45, 0.09, 0.07), Color(0.1, 0.2, 0.42), Color(0.62, 0.62, 0.6), Color(0.12, 0.26, 0.16), Color(0.7, 0.55, 0.18),
		Color(0.08, 0.08, 0.09), Color(0.75, 0.73, 0.66), Color(0.35, 0.42, 0.45), Color(0.72, 0.3, 0.06), Color(0.3, 0.55, 0.62)]


static func config(id: StringName) -> VehicleConfig:
	return load("res://data/vehicles/%s.tres" % id)  # cached by the engine while in use


## Straight from the factory: no wear, full fluids.
static func new_config(id: StringName, paint: Color) -> VehicleConfig:
	var result: VehicleConfig = config(id).duplicate()
	result.paint = paint
	result.starting_health = {} as Dictionary[StringName, float]
	result.starting_fluids = {} as Dictionary[StringName, Vector2]
	result.starting_odometer = 8.0
	return result


static func spawn(from: VehicleConfig) -> Vehicle:
	var car: Vehicle = load("res://scenes/vehicles/%s.tscn" % from.id).instantiate()
	car.config = from
	return car
