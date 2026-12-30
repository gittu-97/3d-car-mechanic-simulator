class_name ServiceCatalog
extends RefCounted
## How each part is taken off, put on and repaired. Pure data; VehicleService runs it.
##
## Steps are [description, tool, seconds]. Tool HAND needs nothing in particular; PART means
## the replacement has to be in the player's hands. The last removal step frees the part and
## the first installation step puts one in.

const HAND := &""
const PART := &"#part"

# Access: what must be true before a part can be reached
const HOOD := &"hood"
const TRUNK := &"trunk"
const DOOR := &"driver_door"
const UNDER := &"under"  ## any corner jacked up
const CORNER := &"corner"  ## the part's own corner jacked up
const HUB := &"hub"  ## the part's own corner jacked up and its wheel off
const OUTSIDE := &"outside"

const BOLTS_OFF := [["undo the bolts", &"socket_set", 2.0], ["take it out", HAND, 1.0]]
const BOLTS_ON := [["put it in place", PART, 1.0], ["tighten the bolts", &"socket_set", 2.0]]
const WRENCH_OFF := [["undo the fittings", &"wrench", 2.0], ["take it out", HAND, 1.0]]
const WRENCH_ON := [["put it in place", PART, 1.0], ["tighten the fittings", &"wrench", 2.0]]
const SCREWS_OFF := [["undo the screws", &"screwdriver", 1.5], ["take it off", HAND, 0.8]]
const SCREWS_ON := [["put it in place", PART, 0.8], ["tighten the screws", &"screwdriver", 1.5]]
const GLASS_OFF := [["cut the seal", &"screwdriver", 3.0], ["lift the glass out", HAND, 1.5]]
const GLASS_ON := [["set the glass in", PART, 1.5], ["press the seal in", &"screwdriver", 2.0]]
const WHEEL_OFF := [["remove the wheel nuts", &"tire_iron", 2.5], ["pull the wheel off", HAND, 1.0]]
const WHEEL_ON := [["fit the wheel", PART, 1.0], ["tighten the wheel nuts", &"tire_iron", 2.5]]
const PADS_OFF := [["open the caliper", &"wrench", 2.0], ["slide the pads out", HAND, 1.0]]
const PADS_ON := [["slide the pads in", PART, 1.0], ["close the caliper", &"wrench", 2.0]]

## id: [access, removal steps, installation steps]
const PROCEDURES := {
	&"engine": [HOOD, [["disconnect wiring and hoses", &"screwdriver", 2.5], ["unbolt the mounts", &"socket_set", 4.0], ["lift the engine out", HAND, 2.5]],
			[["lower the engine in", PART, 2.5], ["bolt the mounts", &"socket_set", 4.0], ["connect wiring and hoses", &"screwdriver", 2.5]]],
	&"transmission": [UNDER, BOLTS_OFF, BOLTS_ON],
	&"clutch": [UNDER, BOLTS_OFF, BOLTS_ON],
	&"starter": [HOOD, BOLTS_OFF, BOLTS_ON],
	&"battery": [HOOD, [["disconnect the terminals", &"wrench", 1.5], ["lift the battery out", HAND, 1.0]],
			[["set the battery in", PART, 1.0], ["connect the terminals", &"wrench", 1.5]]],
	&"alternator": [HOOD, [["release the belt", &"wrench", 1.5], ["undo the bolts", &"socket_set", 2.0], ["take it out", HAND, 1.0]],
			[["put it in place", PART, 1.0], ["tighten the bolts", &"socket_set", 2.0], ["tension the belt", &"wrench", 1.5]]],
	&"spark_plugs": [HOOD, [["pull the leads off", HAND, 1.0], ["unscrew the plugs", &"socket_set", 3.0]],
			[["insert the plugs", PART, 1.0], ["tighten the plugs", &"socket_set", 3.0], ["push the leads on", HAND, 1.0]]],
	&"fuel_pump": [TRUNK, SCREWS_OFF, SCREWS_ON],
	&"fuel_tank": [UNDER, BOLTS_OFF, BOLTS_ON],
	&"air_filter": [HOOD, [["open the filter housing", &"screwdriver", 1.5], ["take the filter out", HAND, 0.6]],
			[["insert the filter", PART, 0.6], ["close the filter housing", &"screwdriver", 1.5]]],
	&"oil_filter": [UNDER, [["unscrew the filter", &"wrench", 2.0]], [["screw the filter on", PART, 1.0], ["tighten the filter", &"wrench", 1.0]]],
	&"oil_pan": [UNDER, BOLTS_OFF, BOLTS_ON],
	&"radiator": [HOOD, [["loosen the hose clamps", &"screwdriver", 1.5], ["undo the bolts", &"socket_set", 2.0], ["lift the radiator out", HAND, 1.0]],
			[["set the radiator in", PART, 1.0], ["tighten the bolts", &"socket_set", 2.0], ["fasten the hose clamps", &"screwdriver", 1.5]]],
	&"water_pump": [HOOD, BOLTS_OFF, BOLTS_ON],
	&"exhaust": [UNDER, WRENCH_OFF, WRENCH_ON],
	&"steering": [HOOD, WRENCH_OFF, WRENCH_ON],
	&"brake_lines": [UNDER, WRENCH_OFF, WRENCH_ON],
	&"brake_pads_front": [HUB, PADS_OFF, PADS_ON],
	&"brake_pads_rear": [HUB, PADS_OFF, PADS_ON],
	&"brake_discs_front": [HUB, BOLTS_OFF, BOLTS_ON],
	&"brake_discs_rear": [HUB, BOLTS_OFF, BOLTS_ON],
	&"suspension_fl": [HUB, BOLTS_OFF, BOLTS_ON],
	&"suspension_fr": [HUB, BOLTS_OFF, BOLTS_ON],
	&"suspension_rl": [HUB, BOLTS_OFF, BOLTS_ON],
	&"suspension_rr": [HUB, BOLTS_OFF, BOLTS_ON],
	&"tire_fl": [CORNER, WHEEL_OFF, WHEEL_ON],
	&"tire_fr": [CORNER, WHEEL_OFF, WHEEL_ON],
	&"tire_rl": [CORNER, WHEEL_OFF, WHEEL_ON],
	&"tire_rr": [CORNER, WHEEL_OFF, WHEEL_ON],
	&"headlight_left": [OUTSIDE, SCREWS_OFF, SCREWS_ON],
	&"headlight_right": [OUTSIDE, SCREWS_OFF, SCREWS_ON],
	&"tail_lights": [OUTSIDE, SCREWS_OFF, SCREWS_ON],
	&"indicators": [OUTSIDE, SCREWS_OFF, SCREWS_ON],
	&"instruments": [DOOR, SCREWS_OFF, SCREWS_ON],
	&"windshield": [OUTSIDE, GLASS_OFF, GLASS_ON],
	&"rear_window": [OUTSIDE, GLASS_OFF, GLASS_ON],
	&"window_left": [OUTSIDE, GLASS_OFF, GLASS_ON],
	&"window_right": [OUTSIDE, GLASS_OFF, GLASS_ON],
	&"mirror_left": [OUTSIDE, SCREWS_OFF, SCREWS_ON],
	&"mirror_right": [OUTSIDE, SCREWS_OFF, SCREWS_ON],
	&"front_bumper": [OUTSIDE, BOLTS_OFF, BOLTS_ON],
	&"rear_bumper": [OUTSIDE, BOLTS_OFF, BOLTS_ON],
	&"hood": [OUTSIDE, BOLTS_OFF, BOLTS_ON],
	&"trunk": [OUTSIDE, BOLTS_OFF, BOLTS_ON],
	&"door_left": [OUTSIDE, BOLTS_OFF, BOLTS_ON],
	&"door_right": [OUTSIDE, BOLTS_OFF, BOLTS_ON],
}

## The corners a HUB or CORNER part can be worked on from. Brakes come as a set for both wheels
## of an axle, so either side will do.
const CORNERS_OF := {
	&"brake_pads_front": [&"fl", &"fr"], &"brake_discs_front": [&"fl", &"fr"],
	&"brake_pads_rear": [&"rl", &"rr"], &"brake_discs_rear": [&"rl", &"rr"],
	&"suspension_fl": [&"fl"], &"suspension_fr": [&"fr"], &"suspension_rl": [&"rl"], &"suspension_rr": [&"rr"],
	&"tire_fl": [&"fl"], &"tire_fr": [&"fr"], &"tire_rl": [&"rl"], &"tire_rr": [&"rr"],
}

## Parts that sit behind another one: that one has to be out first.
const BEHIND := {
	&"clutch": &"transmission",
	&"brake_discs_front": &"brake_pads_front",
	&"brake_discs_rear": &"brake_pads_rear",
}

## Fluids that are lost when the part comes out.
const DRAINS := {
	&"engine": [&"engine_oil", &"coolant"], &"oil_pan": [&"engine_oil"], &"radiator": [&"coolant"],
	&"water_pump": [&"coolant"], &"transmission": [&"transmission_fluid"],
	&"brake_lines": [&"brake_fluid"], &"fuel_tank": [&"fuel"],
}

## Parts that must be fitted before a fluid can be filled in.
const HOLDS := {
	&"engine_oil": [&"engine", &"oil_pan", &"oil_filter"], &"coolant": [&"engine", &"radiator", &"water_pump"],
	&"brake_fluid": [&"brake_lines"], &"transmission_fluid": [&"transmission"],
	&"fuel": [&"fuel_tank"], &"washer_fluid": [],
}

const SEAL := [&"sealant", &"repair_kit", 3.0, 65.0]
const WIRE := [&"wiring", &"multimeter", 3.0, 75.0]
const BEAT := [&"filler", &"repair_kit", 4.0, 90.0]
const PLUG := [&"tire_plug", &"repair_kit", 2.5, 0.0]  # closes the hole, brings no tread back

## Repairs without replacement: [consumable in hand, tool carried, seconds, best health it can reach]
const REPAIRS := {
	&"engine": [&"gasket_set", &"socket_set", 8.0, 85.0],
	&"radiator": SEAL, &"fuel_tank": SEAL, &"oil_pan": SEAL, &"exhaust": SEAL, &"brake_lines": SEAL,
	&"tail_lights": WIRE, &"indicators": WIRE, &"instruments": WIRE, &"alternator": WIRE, &"starter": WIRE,
	&"front_bumper": BEAT, &"rear_bumper": BEAT, &"hood": BEAT, &"trunk": BEAT, &"door_left": BEAT, &"door_right": BEAT,
	&"tire_fl": PLUG, &"tire_fr": PLUG, &"tire_rl": PLUG, &"tire_rr": PLUG,
}
const REPAIR_MINIMUM := 5.0  ## anything worse has to be replaced


## Tires fit every corner, so all four share one item.
static func item_id(id: StringName) -> StringName:
	return &"tire_fl" if String(id).begins_with("tire_") else id


static func access(id: StringName) -> StringName:
	return PROCEDURES[id][0]


static func removal(id: StringName) -> Array:
	return PROCEDURES[id][1]


static func installation(id: StringName) -> Array:
	return PROCEDURES[id][2]


static func step_count(id: StringName) -> int:
	return removal(id).size() + installation(id).size()


static func step(id: StringName, index: int) -> Array:
	var off := removal(id)
	return off[index] if index < off.size() else installation(id)[index - off.size()]


static func can_repair(part: VehicleComponent) -> bool:
	if not REPAIRS.has(part.id) or part.health < REPAIR_MINIMUM:
		return false
	return part.fault != &"" or part.health < REPAIRS[part.id][3] - 0.5


static func access_text(id: StringName) -> String:
	match access(id):
		HOOD:
			return "Open the hood"
		TRUNK:
			return "Open the trunk"
		DOOR:
			return "Open the driver's door"
		UNDER:
			return "Jack up the car at any corner"
		CORNER:
			return "Jack up the %s corner" % where(id)
		HUB:
			return "Behind the wheel: jack up the %s corner and take that wheel off" % where(id)
	return "Reachable from outside"


## "front left", or "front left or front right" for brakes.
static func where(id: StringName) -> String:
	return " or ".join(CORNERS_OF[id].map(corner_name))


## Parts hidden behind the wheel of a corner.
static func behind_wheel(corner: StringName) -> Array:
	return CORNERS_OF.keys().filter(func(id: StringName) -> bool: return access(id) == HUB and corner in CORNERS_OF[id])


static func corner_name(corner: StringName) -> String:
	return {&"fl": "front left", &"fr": "front right", &"rl": "rear left", &"rr": "rear right"}[corner]


## Names of all tools the replacement needs, in order of first use.
static func tools_for(id: StringName) -> PackedStringArray:
	var names := PackedStringArray()
	for entry: Array in removal(id) + installation(id):
		if ItemCatalog.TOOLS.has(entry[1]) and ItemCatalog.TOOLS[entry[1]] not in names:
			names.append(ItemCatalog.TOOLS[entry[1]])
	return names
