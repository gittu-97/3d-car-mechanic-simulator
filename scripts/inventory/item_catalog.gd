class_name ItemCatalog
extends RefCounted
## Everything that can be carried, except car parts: those come from ComponentCatalog.

const TOOLS := {
	&"screwdriver": "Screwdriver",
	&"wrench": "Wrench",
	&"socket_set": "Socket set",
	&"tire_iron": "Tire iron",
	&"jack": "Car jack",
	&"drain_pan": "Oil drain pan",
	&"funnel": "Oil funnel",
	&"multimeter": "Multimeter",
	&"repair_kit": "Repair kit",
	&"scanner": "Diagnostic scanner",
}

const NOZZLE := &"nozzle"  ## belongs to a fuel station, never kept

## id: [name, litres per container, vehicle fluid it goes into]
const FLUIDS := {
	&"oil_10w40": ["Engine oil 10W-40", 4.0, &"engine_oil"],
	&"oil_5w30": ["Engine oil 5W-30", 4.0, &"engine_oil"],
	&"coolant": ["Coolant", 5.0, &"coolant"],
	&"brake_fluid": ["Brake fluid", 1.0, &"brake_fluid"],
	&"transmission_fluid": ["Transmission fluid", 3.0, &"transmission_fluid"],
	&"washer_fluid": ["Washer fluid", 3.0, &"washer_fluid"],
	&"fuel": ["Fuel canister", 10.0, &"fuel"],
	&"water": ["Water canister", 6.0, &"coolant"],
	NOZZLE: ["Fuel nozzle", 100.0, &"fuel"],
}

const REFILLABLE: Array[StringName] = [&"fuel", &"water"]  ## canisters are kept when they are empty
const WATER_QUALITY := 0.7  ## as a coolant

const AMMO := &"ammo"
const ROUNDS := 12.0  ## in a box

## Food and other things for the desert road.
## id: [name, model, what one of them does to RoadNeeds]
const SUPPLIES := {
	&"water_bottle": ["Bottle of water", &"", {&"thirst": 45.0, &"bladder": 16.0}],
	&"soda": ["Can of soda", &"", {&"thirst": 26.0, &"hunger": 5.0, &"bladder": 12.0}],
	&"energy_drink": ["Energy drink", &"", {&"energy": 35.0, &"thirst": 10.0, &"bladder": 12.0}],
	&"milk": ["Carton of milk", &"milk", {&"hunger": 18.0, &"thirst": 24.0, &"bladder": 12.0}],
	&"beans": ["Can of baked beans", &"beans", {&"hunger": 45.0}],
	&"tomatoes": ["Can of tomatoes", &"tomatoes", {&"hunger": 32.0, &"thirst": 8.0}],
	&"sardines": ["Can of sardines", &"sardines", {&"hunger": 28.0}],
	&"medkit": ["First aid kit", &"medical_box", {&"health": 60.0}],
	&"baseball_bat": ["Baseball bat", &"baseball_bat", {}],
	&"crowbar": ["Crowbar", &"crowbar", {}],
	&"pistol": ["Pistol", &"pistol", {}],
	AMMO: ["Pistol ammunition", &"ammo_box", {}],
	&"flashlight": ["Flashlight", &"flashlight", {}],
}

const CONSUMABLES := {
	&"sealant": "Leak sealant",
	&"wiring": "Wiring set",
	&"filler": "Body filler",
	&"tire_plug": "Tire plug",
	&"gasket_set": "Gasket set",
}
