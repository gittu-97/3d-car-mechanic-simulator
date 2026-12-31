class_name VehicleService
extends Node3D
## Makes every part of the parent vehicle workable by hand: taking parts off, fitting them,
## repairing them, filling fluids and using the jack. The rules come from ServiceCatalog, the
## places to touch come from the CarModel.

signal message(text: String)
signal part_fitted(id: StringName)
signal part_repaired(id: StringName)

const TOO_HOT := 80.0  ## deg C, above this the cooling system stays closed
const WORN := 45.0  ## health below which a part is listed as needing work
const JACK_HOLD := 2.5
const DRAIN_HOLD := 3.0
const DIPSTICK_HOLD := 1.8
const POUR_RATE := {  ## litres per second
	&"engine_oil": 0.7, &"coolant": 0.9, &"brake_fluid": 0.15, &"transmission_fluid": 0.6,
	&"washer_fluid": 0.8, &"fuel": 2.0,
}
const WRONG_OIL_QUALITY := 0.75

enum Mode { STEP, REPAIR, TEST }

var inventory := Inventory.new()  ## of whoever works on the car; set by Main
var part_points: Dictionary[StringName, Interactable] = {}
var other_side_points: Dictionary[StringName, Interactable] = {}  ## brakes at the right wheels
var fill_points: Dictionary[StringName, Interactable] = {}
var jack_points: Array[Interactable] = []
var drain_point: Interactable
var dipstick: Interactable
var jack_handle: Interactable  ## exists while the jack is in use
var guide: PartGuide
var _jack: Node3D
@onready var _vehicle: Vehicle = get_parent()


func _ready() -> void:
	await _vehicle.ready
	var model := _vehicle.model
	for id: StringName in model.service_points:
		if not _vehicle.condition.parts.has(id):
			continue
		part_points[id] = _part_target(id, model.service_points[id], 0)
		if model.other_side_points.has(id):
			other_side_points[id] = _part_target(id, model.other_side_points[id], 1)
	for id: StringName in model.fill_points:
		var target := _target(model.fill_points[id], func() -> String:
			return "" if not _bay_open(id) else "pour in %s" % _vehicle.condition.fluid(id).display_name.to_lower())
		target.get_detail = _fluid_detail.bind(id)
		target.get_blocked = _pour_blocked.bind(id)
		target.get_needed = _pour_needed.bind(id)
		target.on_hold = _pour.bind(id)
		target.get_action = func() -> StringName: return &"refuel" if id == &"fuel" else &"pour"
		fill_points[id] = target
	drain_point = _target(model.drain_point, func() -> String:
		return "drain the engine oil" if _vehicle.is_lifted() and _oil().level > 0.0 else "")
	drain_point.get_detail = _fluid_detail.bind(&"engine_oil")
	drain_point.get_blocked = func() -> String:
		return _running() if _running() != "" else _pan_missing()
	drain_point.get_needed = func() -> Array: return [InventoryItem.Kind.TOOL, &"wrench"]
	drain_point.get_hold = func() -> float: return DRAIN_HOLD
	drain_point.get_action = func() -> StringName: return &"wrench"
	drain_point.interacted.connect(func(_player: Node) -> void:
		_oil().level = 0.0
		message.emit("The old oil is out. Fill in fresh oil"))
	if not model.dipstick_point.is_empty():
		dipstick = _target(model.dipstick_point, func() -> String:
			return "check the engine oil" if _bay_open(&"engine_oil") and _part(&"engine").is_installed() else "")
		dipstick.get_blocked = _running
		dipstick.get_hold = func() -> float: return DIPSTICK_HOLD
		dipstick.get_action = func() -> StringName: return &"check_oil"
		dipstick.interacted.connect(func(_player: Node) -> void: message.emit(oil_report()))
	for i in 4:
		jack_points.append(_build_jack_point(i))
	_vehicle.jack_changed.connect(_on_jack_changed)
	guide = PartGuide.new()
	add_child(guide)


## `side` counts through the corners the part can be reached from.
func _part_target(id: StringName, place: Array, side: int) -> Interactable:
	var target := _target(place, _part_prompt.bind(id, side))
	target.get_detail = _part_detail.bind(id)
	target.get_blocked = _part_blocked.bind(id)
	target.get_hold = _part_hold.bind(id)
	target.get_needed = _part_needed.bind(id)
	target.get_action = _part_action.bind(id)
	target.interacted.connect(func(_player: Node) -> void: _work_on(id))
	return target


func _target(place: Array, prompt: Callable) -> Interactable:
	var target := Interactable.create_box(place[2], place[1], prompt)
	target.rank = 1
	(place[0] as Node3D).add_child(target)
	return target


func _part(id: StringName) -> VehicleComponent:
	return _vehicle.condition.part(id)


func _oil() -> VehicleFluid:
	return _vehicle.condition.fluid(&"engine_oil")


## What the dipstick shows.
func oil_report() -> String:
	var oil := _oil()
	if oil.fraction() < 0.08:
		return "The dipstick is dry! The engine must not run like this"
	var level := "full" if oil.fraction() > 0.9 else ("a little low" if oil.fraction() > 0.65 else ("low, top it up" if oil.fraction() > 0.4 else "far too low"))
	var look := "clear" if oil.condition > 0.75 else ("brown" if oil.condition > 0.4 else "black, it should be changed")
	return "Oil level: %s (%.1f of %.1f L). The oil is %s" % [level, oil.level, oil.capacity, look]


func _running() -> String:
	return "" if _vehicle.engine.state == EngineSim.State.OFF else "Stop the engine first"


func _pan_missing() -> String:
	if _oil().level < 0.2 or inventory.has_tool(&"drain_pan"):
		return ""
	return "You need the oil drain pan to catch the oil"


# --- Access -----------------------------------------------------------------

func _panel_open(panel: StringName, part_id: StringName) -> bool:
	return _vehicle.model.panels[panel].is_open or not _part(part_id).is_installed()


## Can the part be reached right now?
func can_reach(id: StringName) -> bool:
	match ServiceCatalog.access(id):
		ServiceCatalog.HOOD:
			return _panel_open(&"hood", &"hood")
		ServiceCatalog.TRUNK:
			return _panel_open(&"trunk", &"trunk")
		ServiceCatalog.DOOR:
			return _panel_open(&"driver_door", &"door_left" if _vehicle.model.driver_side < 0.0 else &"door_right")
		ServiceCatalog.UNDER:
			return _vehicle.is_lifted()
		ServiceCatalog.CORNER:
			return _is_corner_up(id)
		ServiceCatalog.HUB:
			return _is_corner_up(id) and not _raised_tire().is_installed()
	return true


func _is_corner_up(id: StringName) -> bool:
	return _vehicle.is_lifted() and _raised_corner() in ServiceCatalog.CORNERS_OF[id]


func _raised_corner() -> StringName:
	return ComponentCatalog.CORNERS[_vehicle.jack_corner] if _vehicle.jack_corner >= 0 else &""


func _raised_tire() -> VehicleComponent:
	return _part(StringName("tire_" + _raised_corner()))


func _bay_open(fluid_id: StringName) -> bool:
	return fluid_id == &"fuel" or _panel_open(&"hood", &"hood")


# --- Parts ------------------------------------------------------------------

func _mode(id: StringName) -> Mode:
	var held := inventory.held
	if held and _part(id).is_fitted():
		if held.kind == InventoryItem.Kind.CONSUMABLE and ServiceCatalog.REPAIRS.has(id) \
				and ServiceCatalog.REPAIRS[id][0] == held.id:
			return Mode.REPAIR
		if held.is_a(InventoryItem.Kind.TOOL, &"multimeter") and id in [&"battery", &"alternator"]:
			return Mode.TEST
	return Mode.STEP


## Body parts would be in the way of opening doors and lids, so an intact one only
## offers work to somebody holding the tool or material for it.
func _is_wanted(id: StringName) -> bool:
	if ServiceCatalog.access(id) not in [ServiceCatalog.OUTSIDE, ServiceCatalog.DOOR] or not _part(id).is_fitted():
		return true
	return _mode(id) != Mode.STEP or inventory.holds(InventoryItem.Kind.TOOL, ServiceCatalog.step(id, 0)[1])


func _part_prompt(id: StringName, side := 0) -> String:
	if not can_reach(id) or not _is_wanted(id):
		return ""
	if ServiceCatalog.CORNERS_OF.has(id) and ServiceCatalog.CORNERS_OF[id][side] != _raised_corner():
		return ""  # the same brakes, but at the wheel that stands on the ground
	if ServiceCatalog.access(id) == ServiceCatalog.CORNER:
		# With the wheel in hand the whole hub is a target, otherwise the brakes behind it are.
		var fitting := not _part(id).is_installed() and inventory.holds(InventoryItem.Kind.PART, id)
		part_points[id].rank = 2 if fitting else 1
		part_points[id].focus.y = 0.0 if fitting or _part(id).is_installed() else -0.22
	match _mode(id):
		Mode.REPAIR:
			return "repair it with %s" % inventory.held.label().to_lower()
		Mode.TEST:
			return "measure the voltage"
	return ServiceCatalog.step(id, _part(id).service_step)[0]


func _part_detail(id: StringName) -> String:
	var part := _part(id)
	var text := "%s: %s" % [part.display_name, part.status().to_lower()]
	var total := ServiceCatalog.removal(id).size()
	if _mode(id) == Mode.STEP:
		var step := part.service_step
		var fitting := step >= total
		text += "   (%s, step %d of %d)" % ["fitting" if fitting else "removing",
				step - (total if fitting else 0) + 1, ServiceCatalog.installation(id).size() if fitting else total]
	if ServiceCatalog.access(id) == ServiceCatalog.CORNER and part.is_installed():
		text += _behind_note(ServiceCatalog.CORNERS_OF[id][0])
	return text


## Tells somebody looking at a wheel what is hidden behind it.
func _behind_note(corner: StringName) -> String:
	var names := PackedStringArray()
	for id: StringName in ServiceCatalog.behind_wheel(corner):
		if _part(id).health < WORN:
			names.append(_part(id).display_name.to_lower())
	return "\nBehind this wheel, needs work: %s" % ", ".join(names) if not names.is_empty() else "\nBehind this wheel: brakes and suspension"


func _part_blocked(id: StringName) -> String:
	var part := _part(id)
	var mode := _mode(id)
	if mode == Mode.TEST:
		return ""
	if _running() != "" and ServiceCatalog.access(id) != ServiceCatalog.OUTSIDE:
		return _running()
	if mode == Mode.REPAIR:
		if part.health < ServiceCatalog.REPAIR_MINIMUM:
			return "Too far gone, it has to be replaced"
		if not ServiceCatalog.can_repair(part):
			return "There is nothing to repair here"
		var tool: StringName = ServiceCatalog.REPAIRS[id][1]
		return "" if inventory.has_tool(tool) else "You also need: %s" % ItemCatalog.TOOLS[tool]
	var out_at := ServiceCatalog.removal(id).size()
	if ServiceCatalog.BEHIND.has(id):
		var front := _part(ServiceCatalog.BEHIND[id])
		if front.is_installed():
			return "Take out the %s first" % front.display_name.to_lower()
	for hidden: StringName in ServiceCatalog.BEHIND:
		if ServiceCatalog.BEHIND[hidden] == id and part.service_step == out_at and not _part(hidden).is_fitted():
			return "Fit the %s first" % _part(hidden).display_name.to_lower()
	if part.is_fitted():
		if id in [&"radiator", &"water_pump"] and _vehicle.condition.cooling.temperature > TOO_HOT:
			return "The coolant is too hot, let the engine cool down"
		if id == &"oil_pan" or id == &"engine":
			return _pan_missing()
	return ""


func _part_hold(id: StringName) -> float:
	match _mode(id):
		Mode.REPAIR:
			return ServiceCatalog.REPAIRS[id][2]
		Mode.TEST:
			return 0.0
	return ServiceCatalog.step(id, _part(id).service_step)[2]


func _part_needed(id: StringName) -> Array:
	if _mode(id) != Mode.STEP:
		return []
	var tool: StringName = ServiceCatalog.step(id, _part(id).service_step)[1]
	if tool == ServiceCatalog.HAND:
		return []
	if tool == ServiceCatalog.PART:
		return [InventoryItem.Kind.PART, ServiceCatalog.item_id(id)]
	return [InventoryItem.Kind.TOOL, tool]


## What the hands do for the next step, see ActionCatalog.
func _part_action(id: StringName) -> StringName:
	match _mode(id):
		Mode.REPAIR:
			return &"repair"
		Mode.TEST:
			return &"measure"
	match ServiceCatalog.step(id, _part(id).service_step)[1]:
		&"wrench", &"socket_set":
			return &"wrench"
		&"screwdriver":
			return &"screwdriver"
		&"tire_iron":
			return &"tire_iron"
	if String(id).begins_with("tire_"):
		return &"change_tire"
	return &"battery" if id == &"battery" else &"hands"


func _work_on(id: StringName) -> void:
	match _mode(id):
		Mode.REPAIR:
			_repair(id)
		Mode.TEST:
			var electrical := _vehicle.condition.electrical
			message.emit("%.1f V, battery %.0f%% charged. %s is at %.0f%%" % [electrical.voltage(), electrical.charge * 100.0,
					_part(id).display_name, _part(id).health])
		_:
			_do_step(id)
	PerformanceModel.apply(_vehicle)


func _repair(id: StringName) -> void:
	var part := _part(id)
	inventory.remove(inventory.held)
	part.patch_up(ServiceCatalog.REPAIRS[id][3])
	part.fault = &""
	message.emit("%s repaired: %.0f%%" % [part.display_name, part.health])
	part_repaired.emit(id)


func _do_step(id: StringName) -> void:
	var part := _part(id)
	var out_at := ServiceCatalog.removal(id).size()
	var electrical := _vehicle.condition.electrical
	if part.service_step == out_at:
		var item := inventory.held
		part.wear = item.wear
		part.damage = item.damage
		part.fault = item.fault
		if id == &"battery":
			electrical.charge = item.charge
		inventory.remove(item)
	var before := InventoryItem.from_component(part)
	before.charge = electrical.charge
	part.service_step += 1
	if part.service_step == out_at:
		inventory.add(before)
		part.wear = 0.0
		part.damage = 0.0
		part.fault = &""
		for fluid_id: StringName in ServiceCatalog.DRAINS.get(id, []):
			_vehicle.condition.fluid(fluid_id).level = 0.0
		message.emit("%s removed (%.0f%%)" % [part.display_name, before.health()])
	elif part.service_step >= ServiceCatalog.step_count(id):
		part.service_step = 0
		message.emit("%s fitted (%.0f%%)" % [part.display_name, part.health])
		part_fitted.emit(id)


# --- Finding parts ------------------------------------------------------------

func part_name(id: StringName) -> String:
	return _part(id).display_name


func is_occupied() -> bool:
	return _vehicle.driver != null


## What to do next to replace a part: a text, and the place on the car where it is done.
## Of several places the one closest to `from` is chosen.
func next_step(id: StringName, from: Vector3) -> Dictionary:
	var place := part_points[id]
	if can_reach(id) and other_side_points.has(id) and _raised_corner() == ServiceCatalog.CORNERS_OF[id][1]:
		place = other_side_points[id]
	if _running() != "" and ServiceCatalog.access(id) != ServiceCatalog.OUTSIDE:
		return _hint("Stop the engine first", place)
	if not can_reach(id):
		return _access_step(id, from)
	if ServiceCatalog.BEHIND.has(id) and _part(ServiceCatalog.BEHIND[id]).is_installed():
		return next_step(ServiceCatalog.BEHIND[id], from)
	var step := _part(id).service_step
	for hidden: StringName in ServiceCatalog.BEHIND:
		if ServiceCatalog.BEHIND[hidden] == id and step == ServiceCatalog.removal(id).size() and not _part(hidden).is_fitted():
			return next_step(hidden, from)
	var entry := ServiceCatalog.step(id, step)
	return _hint(_sentence(entry[0]) + _needs(entry[1], id), place)


func _access_step(id: StringName, from: Vector3) -> Dictionary:
	match ServiceCatalog.access(id):
		ServiceCatalog.HOOD:
			return _hint("Open the hood", part_points[&"hood"])
		ServiceCatalog.TRUNK:
			return _hint("Open the trunk", part_points[&"trunk"])
		ServiceCatalog.DOOR:
			return _hint("Open the driver's door", part_points[&"door_left" if _vehicle.model.driver_side < 0.0 else &"door_right"])
	var corners: Array = ServiceCatalog.CORNERS_OF.get(id, ComponentCatalog.CORNERS)
	if _vehicle.jack_corner >= 0:
		if _raised_corner() not in corners:
			return _hint("Lower the car, then jack up the %s corner" % ServiceCatalog.where(id), jack_handle)
		if not _vehicle.is_lifted():
			return _hint("The car is moving on the jack", jack_points[_vehicle.jack_corner])
		var tire := StringName("tire_" + _raised_corner())
		var entry := ServiceCatalog.step(tire, _part(tire).service_step)
		return _hint("It is behind this wheel: %s" % entry[0] + _needs(entry[1], tire), part_points[tire])
	var nearest: Interactable = null
	for corner: StringName in corners:
		var point := jack_points[ComponentCatalog.CORNERS.find(corner)]
		if nearest == null or point.to_global(point.focus).distance_to(from) < nearest.to_global(nearest.focus).distance_to(from):
			nearest = point
	return _hint("Jack up this corner" + _needs(&"jack", id), nearest)


func _hint(text: String, place: Interactable) -> Dictionary:
	return {"text": text, "at": place.to_global(place.focus)}


## The tool or part for a step, and where to get it when it is not carried.
func _needs(tool: StringName, id: StringName) -> String:
	if tool == ServiceCatalog.HAND:
		return ""
	if tool == ServiceCatalog.PART:
		var item := ServiceCatalog.item_id(id)
		var spare := inventory.find(InventoryItem.Kind.PART, item)
		if spare and spare.health() >= WORN:  # not the worn one that just came out
			return "\nTake it in your hands"
		return "\nYou need a new one: parts shop, %s" % Wallet.money(PriceList.part(item))
	var tool_name: String = ItemCatalog.TOOLS[tool]
	return "\nWith: %s" % tool_name if inventory.has_tool(tool) else "\nYou need: %s (garage storage or parts shop)" % tool_name


func _sentence(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


# --- Fluids -----------------------------------------------------------------

func _fluid_detail(id: StringName) -> String:
	var fluid := _vehicle.condition.fluid(id)
	var quality := "fresh" if fluid.condition > 0.75 else ("used" if fluid.condition > 0.4 else "worn out")
	var text := "%s: %.1f of %.1f L" % [fluid.display_name, fluid.level, fluid.capacity]
	if fluid.level > 0.05:
		text += ", " + quality
	if id == &"engine_oil":
		text += "   (takes %s)" % ItemCatalog.FLUIDS[_vehicle.config.oil_grade][0]
	return text


func _pour_blocked(id: StringName) -> String:
	if _running() != "":
		return _running()
	for part_id: StringName in ServiceCatalog.HOLDS[id]:
		if not _part(part_id).is_fitted():
			return "Fit the %s first" % _part(part_id).display_name.to_lower()
	if id == &"coolant" and _vehicle.condition.cooling.temperature > TOO_HOT:
		return "The coolant is too hot, let the engine cool down"
	var fluid := _vehicle.condition.fluid(id)
	if fluid.level >= fluid.capacity - 0.005:
		return "%s is full" % fluid.display_name
	if id == &"engine_oil" and not inventory.has_tool(&"funnel"):
		return "You need the oil funnel"
	return ""


## Any container with the right fluid will do; what is in the hands wins, then the right grade.
func _pour_needed(id: StringName) -> Array:
	var wanted: StringName = _vehicle.config.oil_grade if id == &"engine_oil" else &""
	var found := &""
	if inventory.held and _is_container(inventory.held, id):
		found = inventory.held.id
	else:
		for item in inventory.items:
			if _is_container(item, id) and (found == &"" or item.id == wanted):
				found = item.id
	if found == &"":
		found = wanted if wanted != &"" else id
	return [InventoryItem.Kind.FLUID, found]


func _is_container(item: InventoryItem, fluid_id: StringName) -> bool:
	return item.kind == InventoryItem.Kind.FLUID and ItemCatalog.FLUIDS[item.id][2] == fluid_id and item.litres > 0.0


func _pour(dt: float, id: StringName) -> float:
	var item := inventory.held
	if item == null or not _is_container(item, id):
		return -1.0
	var fluid := _vehicle.condition.fluid(id)
	var right := id != &"engine_oil" or item.id == _vehicle.config.oil_grade
	var quality := ItemCatalog.WATER_QUALITY * (1.0 - 0.5 * item.damage / 100.0) if item.id == &"water" else (1.0 if right else WRONG_OIL_QUALITY)
	item.litres -= fluid.fill(minf(POUR_RATE[id] * dt, item.litres), quality)
	if item.litres < 0.005:
		if item.id in ItemCatalog.REFILLABLE:
			item.litres = 0.0
			item.damage = 0.0
			inventory.changed.emit()
		else:
			inventory.remove(item)
		message.emit("The pump stopped: that was all your money" if item.is_borrowed() else "The container is empty")
		return -1.0
	if fluid.level >= fluid.capacity - 0.005:
		message.emit("%s is full" % fluid.display_name)
		return -1.0
	return fluid.fraction()


# --- Jack -------------------------------------------------------------------

func _build_jack_point(corner: int) -> Interactable:
	var place := _vehicle.wheels[corner].center()
	var label := ServiceCatalog.corner_name(ComponentCatalog.CORNERS[corner])
	var target := _target([_vehicle.model, place, Vector3(0.26, 0.56, 0.56)], func() -> String:
		return "jack up the %s corner" % label if _vehicle.jack_corner < 0 else "")
	target.get_detail = _part_detail_short.bind(StringName("tire_" + ComponentCatalog.CORNERS[corner]))
	target.get_hold = func() -> float: return JACK_HOLD
	target.get_action = func() -> StringName: return &"jack"
	target.get_needed = func() -> Array: return [InventoryItem.Kind.TOOL, &"jack"]
	target.get_blocked = func() -> String:
		if _running() != "":
			return _running()
		if _vehicle.global_basis.y.y < 0.97:
			return "The jack needs level ground"
		return "" if _vehicle.linear_velocity.length() < 0.2 else "The car is moving"
	target.interacted.connect(func(_player: Node) -> void:
		inventory.remove(inventory.held)
		_vehicle.jack_up(corner))
	return target


func _part_detail_short(id: StringName) -> String:
	return "%s: %s%s" % [_part(id).display_name, _part(id).status().to_lower(), _behind_note(ServiceCatalog.CORNERS_OF[id][0])]


func _on_jack_changed(corner: int) -> void:
	if _jack:
		_jack.queue_free()
		_jack = null
		jack_handle = null
	if corner < 0:
		inventory.add(InventoryItem.create(InventoryItem.Kind.TOOL, &"jack"))
		return
	var wheel := _vehicle.wheels[corner]
	var inwards := 0.47 if wheel.front else -0.47
	_jack = ItemModels.jack(0.4)
	_jack.top_level = true
	add_child(_jack)
	_jack.global_transform = _vehicle.rest_transform() * Transform3D(Basis.IDENTITY, Vector3(wheel.side * 0.66, 0, wheel.top.z + inwards))
	jack_handle = _target([_jack, Vector3(0, 0.2, 0), Vector3(0.24, 0.4, 0.2)], func() -> String:
		return "lower the car" if _vehicle.is_lifted() else "")
	jack_handle.get_hold = func() -> float: return JACK_HOLD * 0.6
	jack_handle.get_action = func() -> StringName: return &"jack"
	jack_handle.get_blocked = _lower_blocked.bind(corner)
	jack_handle.interacted.connect(func(_player: Node) -> void: _vehicle.lower_jack())


func _lower_blocked(corner: int) -> String:
	var key := ComponentCatalog.CORNERS[corner]
	for id: StringName in [StringName("suspension_" + key), StringName("tire_" + key)]:
		if not _part(id).is_fitted():
			return "Fit the %s first" % _part(id).display_name.to_lower()
	return ""
