class_name PriceList
extends RefCounted
## Every price in the game. The tables are in dollars, all functions return cents.

const PARTS := {
	&"engine": 1400, &"transmission": 750, &"clutch": 180, &"starter": 120, &"battery": 85, &"alternator": 140,
	&"spark_plugs": 24, &"fuel_pump": 90, &"fuel_tank": 160, &"air_filter": 15, &"oil_filter": 12, &"oil_pan": 70,
	&"radiator": 130, &"water_pump": 65, &"exhaust": 150, &"steering": 210, &"brake_lines": 60,
	&"brake_pads_front": 38, &"brake_pads_rear": 32, &"brake_discs_front": 75, &"brake_discs_rear": 68,
	&"suspension_fl": 110, &"suspension_fr": 110, &"suspension_rl": 100, &"suspension_rr": 100, &"tire_fl": 65,
	&"headlight_left": 55, &"headlight_right": 55, &"tail_lights": 60, &"indicators": 25, &"instruments": 140,
	&"windshield": 190, &"rear_window": 130, &"window_left": 70, &"window_right": 70,
	&"mirror_left": 35, &"mirror_right": 35, &"front_bumper": 120, &"rear_bumper": 110,
	&"hood": 180, &"trunk": 160, &"door_left": 240, &"door_right": 240,
}
const TOOLS := {
	&"screwdriver": 12, &"wrench": 18, &"socket_set": 45, &"tire_iron": 20, &"jack": 60, &"drain_pan": 15,
	&"funnel": 6, &"multimeter": 35, &"repair_kit": 55, &"scanner": 180,
}
const FLUIDS := {
	&"oil_10w40": 28, &"oil_5w30": 36, &"coolant": 14, &"brake_fluid": 9, &"transmission_fluid": 24,
	&"washer_fluid": 5, &"fuel": 22, &"water": 6,
}
const SUPPLIES := {
	&"water_bottle": 2, &"soda": 2, &"energy_drink": 4, &"milk": 3, &"beans": 3, &"tomatoes": 3, &"sardines": 4, &"medkit": 30,
	&"flashlight": 15, &"baseball_bat": 25, &"crowbar": 18, &"ammo": 24, &"pistol": 240,
}
const CONSUMABLES := {&"sealant": 12, &"wiring": 14, &"filler": 18, &"tire_plug": 8, &"gasket_set": 45}

## Every garage owner has these. They cannot be sold, so work is always possible.
const STARTER_TOOLS: Array[StringName] = [&"screwdriver", &"wrench", &"socket_set", &"tire_iron", &"jack"]

const USED_HEALTH := 65.0  ## state of the used parts the shop offers
const USED_SHARE := 0.5
const RESALE_SHARE := 0.35  ## of the new price, times health
const RESALE_MINIMUM := 50.0  ## anything worse is scrap metal
const SCRAP_SHARE := 0.04
const UNUSED_SHARE := 0.6

const CALLOUT := 6000  ## roadside assistance, cents
const PATCH_SHARE := 0.4  ## of the new price, times the health gained
const TOW_DEBT_LIMIT := 50000


static func buy(kind: InventoryItem.Kind, id: StringName) -> int:
	match kind:
		InventoryItem.Kind.TOOL:
			return TOOLS[id] * 100
		InventoryItem.Kind.PART:
			return part(id)
		InventoryItem.Kind.FLUID:
			return FLUIDS[id] * 100
		InventoryItem.Kind.SUPPLY:
			return SUPPLIES[id] * 100
	return CONSUMABLES[id] * 100


static func part(id: StringName) -> int:
	return PARTS[ServiceCatalog.item_id(id)] * 100


static func used_part(id: StringName) -> int:
	return roundi(part(id) * USED_SHARE)


static func can_sell(item: InventoryItem) -> bool:
	return not item.is_borrowed() and not (item.kind == InventoryItem.Kind.TOOL and item.id in STARTER_TOOLS)


static func sell(item: InventoryItem) -> int:
	if not can_sell(item):
		return 0
	var price := buy(item.kind, item.id)
	if item.kind == InventoryItem.Kind.FLUID:
		return roundi(price * UNUSED_SHARE * item.litres / ItemCatalog.FLUIDS[item.id][1])
	if not item.is_used():
		return roundi(price * UNUSED_SHARE)
	if item.fault != &"" or item.health() < RESALE_MINIMUM:
		return roundi(price * SCRAP_SHARE)
	return roundi(price * RESALE_SHARE * item.health() / 100.0)


## Bill for towing this car home and patching it up.
static func tow(state: VehicleCondition) -> int:
	var total := float(CALLOUT)
	for id in VehicleCondition.ESSENTIAL:
		total += part(id) * PATCH_SHARE * state.patch_gain(id) / 100.0
	return roundi(total)
