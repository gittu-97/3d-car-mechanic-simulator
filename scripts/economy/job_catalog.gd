class_name JobCatalog
extends RefCounted
## What customers come in with. Pure data; RepairJob turns an entry into a real case.
##
## faults: part -> (lowest, highest) health. "tire_?" and "suspension_?" pick a random corner.
## fluids: fluid -> (fill, condition). tier: career levels above 1 it needs. basic: the
## starter tools are enough. labour is in dollars, parts are paid for on top.

const JOBS := {
	&"flat": {"title": "Flat tire", "says": "It suddenly pulls to one side and rumbles.",
			"faults": {&"tire_?": Vector2(30, 55)}, "punctured": true, "labour": 35, "tier": 0, "basic": true},
	&"brakes": {"title": "Weak brakes", "says": "The front brakes squeal and it takes ages to stop.",
			"faults": {&"brake_pads_front": Vector2(4, 14)}, "labour": 60, "tier": 0, "basic": true},
	&"battery": {"title": "Does not start", "says": "In the morning it only clicks. I had to push it here.",
			"faults": {&"battery": Vector2(5, 14)}, "labour": 35, "tier": 0, "basic": true},
	&"plugs": {"title": "Runs rough", "says": "It stutters, drinks fuel and has no power.",
			"faults": {&"spark_plugs": Vector2(8, 20), &"air_filter": Vector2(8, 20)}, "labour": 45, "tier": 0, "basic": true},
	&"exhaust": {"title": "Loud exhaust", "says": "The neighbours complain about the noise.",
			"faults": {&"exhaust": Vector2(8, 25)}, "labour": 70, "tier": 0, "basic": true},
	&"lights": {"title": "Lights out", "says": "The police stopped me: half of the lights are dead.",
			"faults": {&"headlight_right": Vector2(0, 4), &"tail_lights": Vector2(0, 4)}, "labour": 50, "tier": 0, "basic": true},
	&"mirror": {"title": "Parking accident", "says": "I got too close to a post on the right.",
			"faults": {&"mirror_right": Vector2(0, 5), &"window_right": Vector2(0, 5)}, "labour": 55, "tier": 0, "basic": true},
	&"oil": {"title": "Oil service", "says": "I think the last oil change was three years ago.",
			"faults": {&"oil_filter": Vector2(5, 20)}, "fluids": {&"engine_oil": Vector2(0.6, 0.08)}, "labour": 45, "tier": 0},
	&"overheat": {"title": "Overheating", "says": "Steam comes out of the hood on every hill.",
			"faults": {&"radiator": Vector2(10, 28)}, "fluids": {&"coolant": Vector2(0.3, 0.4)}, "labour": 90, "tier": 1, "basic": true},
	&"charging": {"title": "Battery always flat", "says": "New battery, and it is flat again after two days.",
			"faults": {&"alternator": Vector2(2, 9)}, "labour": 70, "tier": 1, "basic": true},
	&"bounce": {"title": "Bouncy ride", "says": "One corner bounces like a ship.",
			"faults": {&"suspension_?": Vector2(5, 18)}, "labour": 90, "tier": 1, "basic": true},
	&"steering": {"title": "Vague steering", "says": "It wanders all over the road.",
			"faults": {&"steering": Vector2(8, 20)}, "labour": 120, "tier": 1, "basic": true},
	&"tank": {"title": "Smell of fuel", "says": "There is a puddle under the car every morning.",
			"faults": {&"fuel_tank": Vector2(8, 22)}, "labour": 95, "tier": 2, "basic": true},
	&"clutch": {"title": "Slipping clutch", "says": "The engine revs but it hardly moves.",
			"faults": {&"clutch": Vector2(3, 12)}, "labour": 170, "tier": 2, "basic": true},
	&"crash": {"title": "Front-end crash", "says": "The other driver came out of nowhere!",
			"faults": {&"front_bumper": Vector2(0, 8), &"headlight_left": Vector2(0, 4), &"hood": Vector2(15, 30), &"radiator": Vector2(20, 35)},
			"fluids": {&"coolant": Vector2(0.4, 0.7)}, "labour": 210, "tier": 2, "basic": true},
	&"engine": {"title": "Dead engine", "says": "There was a bang, a lot of smoke, and then nothing.",
			"faults": {&"engine": Vector2(1, 4)}, "fluids": {&"engine_oil": Vector2(0.45, 0.15)}, "labour": 390, "tier": 4},
}


const CUSTOMERS := ["Dana", "Alex", "Robin", "Kim", "Sasha", "Jules", "Noor", "Charlie", "Sam", "Toni", "Ren", "Jamie"]
const PAINTS := [Color(0.1, 0.2, 0.42), Color(0.62, 0.62, 0.6), Color(0.12, 0.26, 0.16), Color(0.7, 0.55, 0.18),
		Color(0.08, 0.08, 0.09), Color(0.75, 0.73, 0.66), Color(0.35, 0.42, 0.45)]
