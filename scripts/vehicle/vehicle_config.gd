class_name VehicleConfig
extends Resource
## All data that makes one car model different from another.

enum DriveLayout { FWD, RWD, AWD }

@export_group("Identity")
@export var id: StringName
@export var display_name := ""
@export var model_script: Script  ## a CarModel subclass that builds the visuals
@export var kit := ""  ## modelled body in assets/cars (CarKit), for SculptedModel and for traffic
@export var paint := Color.WHITE
@export var right_hand_drive := false
@export var plate := ""
@export var speedo_max := 180.0  ## end of the speedometer scale, km/h

@export_group("Dealership")
@export var price := 5000  ## dollars, new
@export var required_level := 1
@export_multiline var description := ""

@export_group("Chassis")
@export var mass := 1000.0
@export var center_of_mass := Vector3(0, 0.5, 0)  ## origin is on the ground, -Z is forward
@export var front_axle_z := -1.25
@export var rear_axle_z := 1.15
@export var track_width := 1.36
@export var drag_area := 0.7  ## Cd * frontal area, m^2

@export_group("Suspension")
@export var spring_rate := 22000.0  ## N/m per wheel
@export var damping_ratio := 0.38
@export var bump_travel := 0.1
@export var anti_roll := 6000.0  ## N/m of left/right compression difference

@export_group("Wheels")
@export var wheel_radius := 0.29
@export var wheel_inertia := 0.9
@export var tire_grip := 0.95
@export var max_steer_degrees := 36.0
@export_range(0, 1) var soft_ground_drag := 1.0  ## how much the wheels dig into grass and gravel

@export_group("Brakes")
@export var brake_torque := 2200.0  ## total for all four wheels, Nm
@export_range(0, 1) var brake_front_bias := 0.72
@export var handbrake_torque := 1500.0  ## total for the rear axle, Nm

@export_group("Engine")
@export var torque_curve := PackedVector2Array()  ## (rpm, Nm) at full throttle, ascending rpm
@export var idle_rpm := 850.0
@export var redline_rpm := 6000.0
@export var stall_rpm := 420.0
@export var engine_inertia := 0.14
@export var engine_friction := Vector2(9.0, 0.004)  ## constant Nm, Nm per rpm
@export var crank_time := 0.9

@export_group("Transmission")
@export var drive_layout := DriveLayout.FWD
@export var gear_ratios := PackedFloat32Array([3.45, 1.94, 1.28, 0.95, 0.78])
@export var reverse_ratio := 3.36
@export var final_drive := 4.06
@export var clutch_torque := 190.0
@export var shift_time := 0.3
@export_range(0, 1) var efficiency := 0.9


@export_group("Consumables")
@export var fuel_capacity := 40.0  ## litres
@export var oil_capacity := 3.5
@export var oil_grade := &"oil_10w40"  ## item id; other grades protect less
@export var coolant_capacity := 5.5
@export var transmission_fluid_capacity := 3.0
@export var battery_ah := 45.0
@export var alternator_amps := 55.0
@export var cooling_capacity := 1.0  ## radiator size relative to a small car

@export_group("Condition")
@export var durability := 1.0  ## higher = parts last longer
@export var omitted_components: Array[StringName] = []  ## catalogue parts this model lacks
@export var starting_odometer := 0.0
@export var starting_health: Dictionary[StringName, float] = {}  ## part id -> health %
@export var starting_fluids: Dictionary[StringName, Vector2] = {}  ## fluid id -> (fill 0..1, condition 0..1)


func has_part(id: StringName) -> bool:
	return id not in omitted_components


func torque_at(rpm: float) -> float:
	if torque_curve.is_empty() or rpm <= 0.0:
		return 0.0
	if rpm <= torque_curve[0].x:
		return torque_curve[0].y
	for i in range(1, torque_curve.size()):
		if rpm <= torque_curve[i].x:
			var a := torque_curve[i - 1]
			var b := torque_curve[i]
			return lerpf(a.y, b.y, (rpm - a.x) / (b.x - a.x))
	return torque_curve[torque_curve.size() - 1].y


func wheelbase() -> float:
	return rear_axle_z - front_axle_z


func drives_axle(front: bool) -> bool:
	return drive_layout == DriveLayout.AWD or (drive_layout == DriveLayout.FWD) == front
