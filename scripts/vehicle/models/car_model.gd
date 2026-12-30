class_name CarModel
extends Node3D
## Visual interface every car model provides. Subclasses build the geometry and fill these in.

var speed_max := 180.0  ## end of the speedometer scale, km/h
var eye := Transform3D.IDENTITY  ## driver's head, local to the car
var hood_view := Transform3D.IDENTITY
var driver_side := -1.0  ## -1 = driver sits left
var driver_door: HingedPanel
var panels: Dictionary[StringName, HingedPanel] = {}
var wheel_nodes: Array[Node3D] = []  ## front-left, front-right, rear-left, rear-right
var steering_wheel: Node3D
var speed_needle: Node3D
var rpm_needle: Node3D
var fuel_needle: Node3D
var temperature_needle: Node3D
var steam_point := Vector3(0, 0.9, -1.5)
var exhaust_point := Vector3(0, 0.25, 2.0)
var glass: Dictionary[StringName, MeshInstance3D] = {}  ## part id -> pane or mirror
var dirt_material: StandardMaterial3D  ## film on the windshield
var rain_material: StandardMaterial3D  ## drops on the windshield
var wipers: Array[Node3D] = []
var mirror_mounts: Dictionary[int, Dictionary] = {}  ## 0 interior, 1 driver's door: glass, at, size
var dent_nodes: Dictionary[StringName, Array] = {}
var _dent_shown: Dictionary[StringName, float] = {}
var headlight_lamps: Array[SpotLight3D] = []
var headlight_materials: Array[StandardMaterial3D] = []  ## left, right
var tail_material: StandardMaterial3D
var brake_material: StandardMaterial3D
var reverse_material: StandardMaterial3D
var indicator_materials: Array[StandardMaterial3D] = []  ## left, right

## Where to work on the car: id -> [parent node, position in it, size of the target]
var service_points: Dictionary[StringName, Array] = {}
var other_side_points: Dictionary[StringName, Array] = {}  ## the same for brakes, at the right wheel
var fill_points: Dictionary[StringName, Array] = {}
var drain_point: Array = []
var dipstick_point: Array = []
var dipstick_node: Node3D
var part_nodes: Dictionary[StringName, Array] = {}  ## part id -> nodes that vanish with the part
var hub_nodes: Array[Node3D] = []  ## what is left when a wheel is off, same order as wheel_nodes

const NEEDLE_START := deg_to_rad(130.0)
const NEEDLE_SWEEP := deg_to_rad(260.0)

const RPM_MAX := 8000.0


func build(_config: VehicleConfig) -> void:
	push_error("CarModel subclasses must implement build()")


func set_paint(_color: Color) -> void:
	pass


## Declares which nodes show a part and where it is worked on. `at` is in the parent's space.
func register(id: StringName, nodes: Array, parent: Node3D, at: Vector3, size := Vector3.ONE * 0.14) -> void:
	part_nodes[id] = nodes
	service_points[id] = [parent, at, size]


func update_wheels(wheels: Array[VehicleWheel]) -> void:
	for i in wheels.size():
		var wheel := wheels[i]
		wheel_nodes[i].transform = Transform3D(
				Basis(Vector3.UP, wheel.steer) * Basis(Vector3.RIGHT, -wheel.spin), wheel.center())
		hub_nodes[i].transform = Transform3D(Basis(Vector3.UP, wheel.steer), wheel.center())


func update_controls(steer_ratio: float, kmh: float, rpm: float) -> void:
	steering_wheel.rotation.z = steer_ratio * 7.5
	speed_needle.rotation.z = NEEDLE_START - NEEDLE_SWEEP * clampf(kmh / speed_max, 0.0, 1.0)
	rpm_needle.rotation.z = NEEDLE_START - NEEDLE_SWEEP * clampf(rpm / RPM_MAX, 0.0, 1.0)


func update_minor_gauges(fuel: float, temperature: float) -> void:
	fuel_needle.rotation.z = NEEDLE_START - NEEDLE_SWEEP * clampf(fuel, 0.0, 1.0)
	temperature_needle.rotation.z = NEEDLE_START - NEEDLE_SWEEP * clampf((temperature - 40.0) / 90.0, 0.0, 1.0)


## Shows cracked and missing glass, dead headlights, a dirty windshield and dead dials.
func update_condition(state: VehicleCondition) -> void:
	for id: StringName in dent_nodes:
		var amount := clampf(state.part(id).damage / 85.0, 0.0, 1.0)
		if absf(amount - _dent_shown.get(id, 0.0)) > 0.005:
			_dent_shown[id] = amount
			for node: MeshInstance3D in dent_nodes[id]:
				node.set_blend_shape_value(0, amount)
	for id: StringName in part_nodes:
		var present := state.part(id).is_installed()
		for node: Node3D in part_nodes[id]:
			node.visible = present
	for id: StringName in glass:
		var health := state.part(id).raw_health
		glass[id].visible = health > 10.0
		glass[id].material_overlay = CrackTexture.material() if health < 60.0 else null
	dirt_material.albedo_color.a = 0.75 * state.windshield_dirt if glass[&"windshield"].visible else 0.0
	for i in 2:
		var lamp_id: StringName = [&"headlight_left", &"headlight_right"][i]
		var power := clampf(state.health(lamp_id) / 40.0, 0.0, 1.0) if state.health(lamp_id) > 5.0 else 0.0
		headlight_lamps[i].light_energy = 9.0 * power
		headlight_materials[i].emission_energy_multiplier *= power
	if state.health(&"instruments") <= 10.0:
		for needle: Node3D in [speed_needle, rpm_needle, fuel_needle, temperature_needle]:
			needle.rotation.z = NEEDLE_START


## `wipe` is 0 with the wipers at rest and 1 at the end of their sweep.
func update_rain(drops: float, wipe: float) -> void:
	rain_material.albedo_color.a = 0.85 * drops if glass[&"windshield"].visible else 0.0
	for arm in wipers:
		arm.rotation.z = lerpf(deg_to_rad(-88), deg_to_rad(4), wipe)


## indicator: -1 left lamp lit, +1 right lamp lit, 0 none (blinking is done by the vehicle).
func update_lights(head: bool, braking: bool, reversing: bool, indicator: int, rear_lamps := true) -> void:
	for lamp in headlight_lamps:
		lamp.visible = head
	for mat in headlight_materials:
		mat.emission_energy_multiplier = 4.0 if head else 0.0
	tail_material.emission_energy_multiplier = 1.2 if head and rear_lamps else 0.0
	brake_material.emission_energy_multiplier = 4.0 if braking else 0.0
	reverse_material.emission_energy_multiplier = 2.5 if reversing else 0.0
	indicator_materials[0].emission_energy_multiplier = 4.0 if indicator == -1 else 0.0
	indicator_materials[1].emission_energy_multiplier = 4.0 if indicator == 1 else 0.0
