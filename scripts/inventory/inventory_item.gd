class_name InventoryItem
extends RefCounted
## One thing the player carries. Parts remember their wear, so used ones can be refitted.

enum Kind { TOOL, PART, FLUID, CONSUMABLE, SUPPLY }

var kind: Kind
var id: StringName
var litres := 0.0  ## fluids; rounds in a box of ammunition
var charge := 1.0  ## batteries only
var wear := 0.0  ## parts only
var damage := 0.0  ## of water: how much of it is something else
var fault := &""


static func create(p_kind: Kind, p_id: StringName) -> InventoryItem:
	var item := InventoryItem.new()
	item.kind = p_kind
	item.id = ServiceCatalog.item_id(p_id) if p_kind == Kind.PART else p_id
	if p_kind == Kind.FLUID:
		item.litres = ItemCatalog.FLUIDS[p_id][1]
	elif p_id == ItemCatalog.AMMO:
		item.litres = ItemCatalog.ROUNDS
	return item


static func from_component(part: VehicleComponent) -> InventoryItem:
	var item := create(Kind.PART, part.id)
	item.wear = part.wear
	item.damage = part.damage
	item.fault = part.fault
	return item


static func exists(p_kind: Kind, p_id: StringName) -> bool:
	match p_kind:
		Kind.TOOL:
			return ItemCatalog.TOOLS.has(p_id)
		Kind.PART:
			return ComponentCatalog.PARTS.has(p_id)
		Kind.FLUID:
			return ItemCatalog.FLUIDS.has(p_id)
		Kind.SUPPLY:
			return ItemCatalog.SUPPLIES.has(p_id)
	return ItemCatalog.CONSUMABLES.has(p_id)


static func name_of(p_kind: Kind, p_id: StringName) -> String:
	match p_kind:
		Kind.TOOL:
			return ItemCatalog.TOOLS[p_id]
		Kind.PART:
			return "Tire" if String(p_id).begins_with("tire_") else ComponentCatalog.PARTS[p_id][0]
		Kind.FLUID:
			return ItemCatalog.FLUIDS[p_id][0]
		Kind.SUPPLY:
			return ItemCatalog.SUPPLIES[p_id][0]
	return ItemCatalog.CONSUMABLES[p_id]


func is_a(p_kind: Kind, p_id: StringName) -> bool:
	return kind == p_kind and id == (ServiceCatalog.item_id(p_id) if p_kind == Kind.PART else p_id)


## Used parts and opened containers.
func is_used() -> bool:
	if kind == Kind.FLUID:
		return litres < ItemCatalog.FLUIDS[id][1] - 0.01
	return kind == Kind.PART and (health() < 99.9 or fault != &"")


## Handed out for the moment, cannot be stored, sold or saved.
func is_borrowed() -> bool:
	return id == ItemCatalog.NOZZLE


func health() -> float:
	return clampf(100.0 - wear - damage, 0.0, 100.0)


func label() -> String:
	var text := name_of(kind, id)
	if kind == Kind.FLUID and not is_borrowed():
		text += " (%.1f L)" % litres if litres >= 0.05 or id not in ItemCatalog.REFILLABLE else " (empty)"
		if damage > 0.0:
			text += ", fouled"
	elif id == ItemCatalog.AMMO:
		text += " (%d rounds)" % roundi(litres)
	elif kind == Kind.PART:
		if fault != &"":
			text += " (%s)" % fault
		elif health() >= 99.9:
			text += " (new)"
		else:
			text += " (used, %.0f%%)" % health()
	return text


func to_dict() -> Dictionary:
	return {"kind": kind, "id": String(id), "litres": litres, "charge": charge, "wear": wear, "damage": damage, "fault": String(fault)}


## Returns null for items this version does not know.
static func from_dict(data: Dictionary) -> InventoryItem:
	var p_kind := int(data.get("kind", -1))
	var p_id := StringName(data.get("id", ""))
	if p_kind < 0 or p_kind >= Kind.size() or not exists(p_kind as Kind, p_id):
		return null
	var item := create(p_kind as Kind, p_id)
	if p_kind == Kind.FLUID:
		item.litres = clampf(data.get("litres", 0.0), 0.0, ItemCatalog.FLUIDS[p_id][1])
	elif p_id == ItemCatalog.AMMO:
		item.litres = clampf(data.get("litres", 0.0), 1.0, ItemCatalog.ROUNDS)
	item.charge = clampf(data.get("charge", 1.0), 0.0, 1.0)
	item.wear = clampf(data.get("wear", 0.0), 0.0, 100.0)
	item.damage = clampf(data.get("damage", 0.0), 0.0, 100.0)
	item.fault = VehicleComponent.known_fault(data.get("fault", ""))
	return item
