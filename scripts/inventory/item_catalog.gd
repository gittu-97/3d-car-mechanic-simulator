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
	NOZZLE: ["Fuel nozzle", 100.0, &"fuel"],
}

const CONSUMABLES := {
	&"sealant": "Leak sealant",
	&"wiring": "Wiring set",
	&"filler": "Body filler",
	&"tire_plug": "Tire plug",
	&"gasket_set": "Gasket set",
}
