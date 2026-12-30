class_name ComponentCatalog
extends RefCounted
## Every kind of part a car can have. A VehicleConfig may omit parts it does not use.

enum Category { MECHANICAL, ELECTRICAL, BODY, INTERIOR, SAFETY }

const M := Category.MECHANICAL
const E := Category.ELECTRICAL
const B := Category.BODY
const S := Category.SAFETY

## id: [name, category, wear in % per km before WEAR_SCALE, {impact zone: fragility}]
const PARTS := {
	&"engine": ["Engine", M, 0.0004, {&"front": 0.2}],
	&"transmission": ["Transmission", M, 0.0004, {&"front": 0.1, &"under": 0.2}],
	&"clutch": ["Clutch", M, 0.0002, {}],
	&"starter": ["Starter motor", E, 0.0005, {}],
	&"battery": ["Battery", E, 0.0012, {&"front": 0.35}],
	&"alternator": ["Alternator", E, 0.0006, {&"front": 0.3}],
	&"spark_plugs": ["Spark plugs", E, 0.003, {}],
	&"fuel_pump": ["Fuel pump", M, 0.0006, {}],
	&"fuel_tank": ["Fuel tank", M, 0.0001, {&"rear": 0.45, &"under": 0.3}],
	&"air_filter": ["Air filter", M, 0.005, {}],
	&"oil_filter": ["Oil filter", M, 0.006, {}],
	&"oil_pan": ["Oil pan", M, 0.0002, {&"under": 0.8, &"front": 0.15}],
	&"radiator": ["Radiator", M, 0.0007, {&"front": 0.9}],
	&"water_pump": ["Water pump", M, 0.0007, {&"front": 0.15}],
	&"exhaust": ["Exhaust", M, 0.001, {&"rear": 0.5, &"under": 0.6}],
	&"steering": ["Steering", S, 0.0005, {&"front": 0.25, &"left": 0.2, &"right": 0.2}],
	&"brake_lines": ["Brake lines", S, 0.0004, {&"under": 0.3, &"front": 0.1}],
	&"brake_pads_front": ["Front brake pads", S, 0.0, {}],
	&"brake_pads_rear": ["Rear brake pads", S, 0.0, {}],
	&"brake_discs_front": ["Front brake discs", S, 0.0, {}],
	&"brake_discs_rear": ["Rear brake discs", S, 0.0, {}],
	&"suspension_fl": ["Front left suspension", M, 0.0007, {&"front": 0.3, &"left": 0.4, &"under": 0.8}],
	&"suspension_fr": ["Front right suspension", M, 0.0007, {&"front": 0.3, &"right": 0.4, &"under": 0.8}],
	&"suspension_rl": ["Rear left suspension", M, 0.0007, {&"rear": 0.3, &"left": 0.4, &"under": 0.8}],
	&"suspension_rr": ["Rear right suspension", M, 0.0007, {&"rear": 0.3, &"right": 0.4, &"under": 0.8}],
	&"tire_fl": ["Front left tire", S, 0.0025, {&"front": 0.1, &"left": 0.2, &"under": 0.3}],
	&"tire_fr": ["Front right tire", S, 0.0025, {&"front": 0.1, &"right": 0.2, &"under": 0.3}],
	&"tire_rl": ["Rear left tire", S, 0.0025, {&"rear": 0.1, &"left": 0.2, &"under": 0.3}],
	&"tire_rr": ["Rear right tire", S, 0.0025, {&"rear": 0.1, &"right": 0.2, &"under": 0.3}],
	&"headlight_left": ["Left headlight", E, 0.0006, {&"front": 1.6}],
	&"headlight_right": ["Right headlight", E, 0.0006, {&"front": 1.6}],
	&"tail_lights": ["Tail lights", E, 0.0005, {&"rear": 1.6}],
	&"indicators": ["Indicators", E, 0.0005, {&"front": 0.8, &"rear": 0.8}],
	&"instruments": ["Instrument cluster", Category.INTERIOR, 0.0001, {&"front": 0.15}],
	&"windshield": ["Windshield", S, 0.0002, {&"front": 0.8, &"under": 0.1}],
	&"rear_window": ["Rear window", B, 0.0001, {&"rear": 1.0}],
	&"window_left": ["Left window", B, 0.0001, {&"left": 1.3}],
	&"window_right": ["Right window", B, 0.0001, {&"right": 1.3}],
	&"mirror_left": ["Left mirror", S, 0.0001, {&"left": 1.7}],
	&"mirror_right": ["Right mirror", S, 0.0001, {&"right": 1.7}],
	&"front_bumper": ["Front bumper", B, 0.0, {&"front": 1.8}],
	&"rear_bumper": ["Rear bumper", B, 0.0, {&"rear": 1.8}],
	&"hood": ["Hood", B, 0.0, {&"front": 1.0}],
	&"trunk": ["Trunk lid", B, 0.0, {&"rear": 1.0}],
	&"door_left": ["Left door", B, 0.0, {&"left": 1.2}],
	&"door_right": ["Right door", B, 0.0, {&"right": 1.2}],
}

## Wheel order used by Vehicle.wheels.
const CORNERS: Array[StringName] = [&"fl", &"fr", &"rl", &"rr"]
