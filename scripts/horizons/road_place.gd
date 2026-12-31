class_name RoadPlace
extends Node3D
## One place beside the desert road with everything that can be used there: things to pick up, beds, taps,
## machines, mines. The unchanging part comes from RoadShells. The front faces +Z, towards the road.

const COLA := 250  ## cents
const GAMBLE := 500
const TAP := 0.9  ## litres per second
const FUEL_PRICE := 235  ## cents per litre, there is no competition
const MINE_REACH := 0.75
const HOUSE_LIGHT := Color(1.0, 0.82, 0.58)

var road: Horizons
var spot: DesertMap.Place
var beacon := false  ## keeps saucers away
var station: FuelStation
var burnt := 0.0  ## seconds the pumps still burn
var wake := Vector3.INF  ## where one gets up from the bed here
var parking := Vector3(0, 0, 14)
var zombie_spots: Array[Vector3] = []
var mines: Array[Vector3] = []  ## in own coordinates; blown ones are gone
var _rng := RandomNumberGenerator.new()
var _bits := 0
var _lights: Array[OmniLight3D] = []
var _glow: Node3D
static var _mine: Mesh


func setup(p_road: Horizons, p_spot: DesertMap.Place) -> void:
	road = p_road
	spot = p_spot
	name = "%s %d" % [String(spot.kind).capitalize(), spot.index]
	_rng.seed = spot.seed
	add_child(RoadShells.copy(spot.kind))
	set_meta(&"kind", spot.kind)
	call("_" + spot.kind)
	road.main.world.climate.lamps_changed.connect(_switch)
	_switch(road.main.world.climate.lamps_on)


## The one and only filling station must not be freed together with the place.
func release() -> void:
	if station:
		station.hang_up()
		remove_child(station)
		station = null


func _switch(on: bool) -> void:
	for light in _lights:
		light.visible = on


func _light(at: Vector3, reach := 7.0, energy := 1.5, color := HOUSE_LIGHT, always := false) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.omni_range = reach
	light.light_energy = energy
	light.light_color = color
	light.omni_attenuation = 1.2
	light.light_specular = 0.4
	light.distance_fade_enabled = true
	light.distance_fade_begin = 70.0
	light.distance_fade_length = 25.0
	light.light_bake_mode = Light3D.BAKE_DISABLED
	add_child(light)
	if not always:
		_lights.append(light)


## Lamps in a room burn by day as well.
func _room_light(at: Vector3, reach: float, energy := 1.6) -> void:
	_light(at, reach, energy, HOUSE_LIGHT, true)


func _dry(center: Vector3, size: Vector3) -> void:
	var box := GPUParticlesCollisionBox3D.new()
	box.size = size
	box.position = center
	add_child(box)


# --- Things to use ----------------------------------------------------------

func _use(size: Vector3, center: Vector3, prompt: Callable, done: Callable, hold := 0.0, action := &"hands") -> Interactable:
	var point := Interactable.create_box(size, center, prompt)
	point.get_action = func() -> StringName: return action
	if hold > 0.0:
		point.get_hold = func() -> float: return hold
	point.interacted.connect(done)
	add_child(point)
	return point


func is_taken(bit: int) -> bool:
	return road.taken.get(spot.index, 0) & (1 << bit) != 0


func take_bit(bit: int) -> void:
	road.taken[spot.index] = int(road.taken.get(spot.index, 0)) | (1 << bit)


func _next_bit() -> int:
	_bits += 1
	return _bits - 1


func _give(find: Variant) -> void:
	var player := road.main.player
	if find is int:
		player.wallet.earn(find, "Found on the road")
	elif find is InventoryItem:
		player.inventory.add(find)
	player.notify(RoadLoot.tell(find))


## Something that lies there and can be picked up. `chance` that it is there at all.
func _find(table: StringName, at: Vector3, chance := 0.75) -> void:
	var bit := _next_bit()
	var there := _rng.randf() < chance
	var find: Variant = RoadLoot.draw(table, _rng)
	if not there or not find is InventoryItem or is_taken(bit):
		return
	var item: InventoryItem = find
	var model := ItemModels.create(item)
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = _rng.randf() * TAU
	holder.add_child(model)
	add_child(holder)
	var box := ItemModels.bounds(model)
	if box.size.y > 1.6 * maxf(box.size.x, box.size.z) and item.kind == InventoryItem.Kind.SUPPLY and item.id in ToolController.RODS:
		model.rotation.x = PI * 0.5
		box = model.transform * box
	model.position -= Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var size := (box.size + Vector3.ONE * 0.12).max(Vector3.ONE * 0.24)
	var point := _use(size, at + Vector3(0, box.size.y * 0.5, 0), func() -> String: return "take the %s" % item.label().to_lower(), func(_player: Node) -> void:
		take_bit(bit)
		_give(item)
		holder.queue_free())
	point.rank = 1
	point.interacted.connect(func(_player: Node) -> void: point.queue_free())


## Something to look through. Forced ones need the crowbar and make noise.
func _search(size: Vector3, center: Vector3, what: String, table: StringName, most := 2, forced := false) -> void:
	var bit := _next_bit()
	var finds: Array = []
	for i in _rng.randi_range(1, most):
		finds.append(RoadLoot.draw(table, _rng))
	if forced:
		finds = [_rng.randi_range(40, 160) * 100]
	var point := _use(size, center, func() -> String: return "" if is_taken(bit) else ("break open the %s" if forced else "search the %s") % what, func(_player: Node) -> void:
		take_bit(bit)
		var good := finds.filter(func(one: Variant) -> bool: return one != null)
		if good.is_empty():
			_give(null)
		for find: Variant in good:
			_give(find)
		if forced:
			road.make_noise(global_position, 60.0), 7.0 if forced else 1.3)
	if forced:
		point.get_needed = func() -> Array: return [InventoryItem.Kind.SUPPLY, &"crowbar"]


func _bed(center: Vector3, size: Vector3, beside: Vector3) -> void:
	wake = beside
	_use(size, center, func() -> String: return "sleep until %02d:00" % road.main._rest_hour(), func(_player: Node) -> void: road.sleep_at(self))


func _vending(at: Vector3) -> void:
	_use(Vector3(1.0, 1.9, 0.9), at + Vector3(0, 0.95, 0), func() -> String: return "buy a drink for %s" % Wallet.money(COLA), func(player: Player) -> void:
		if not player.wallet.pay(COLA, "Vending machine"):
			player.notify("Not enough money")
			return
		road.sound(&"clunk", to_global(at))
		_give(RoadLoot.draw(&"drink", road.rng)))


func _slots(at: Vector3) -> void:
	_use(Vector3(0.9, 1.8, 0.9), at + Vector3(0, 0.9, 0), func() -> String: return "play for %s" % Wallet.money(GAMBLE), func(player: Player) -> void:
		if not player.wallet.pay(GAMBLE, "Slot machine", true):
			player.notify("Not enough money")
			return
		road.sound(&"ratchet", to_global(at))
		var roll := road.rng.randf()
		var win := 0
		for step: Array in [[0.004, 50000], [0.03, 5000], [0.13, 1500], [0.3, 500]]:
			if roll < step[0]:
				win = step[1]
				break
		if win > 0:
			player.wallet.earn(win, "Slot machine")
		player.notify("You win %s" % Wallet.money(win) if win > 0 else "No luck this time"))


## Water from a tap or barrel: fills canisters, otherwise one drinks from it.
func _tap(size: Vector3, center: Vector3) -> void:
	var player := road.main.player
	var can := func() -> InventoryItem:
		for item in player.inventory.items:
			if item.kind == InventoryItem.Kind.FLUID and item.id == &"water" and item.litres < ItemCatalog.FLUIDS[&"water"][1] - 0.02:
				return item
		return null
	var time := [0.0]
	var point := _use(size, center, func() -> String: return "fill the water canister" if can.call() else "drink", func(_p: Node) -> void: pass, 0.0, &"pour")
	point.on_hold = func(dt: float) -> float:
		var item: InventoryItem = can.call()
		if item:
			player.inventory.hold(item)
			var more := minf(TAP * dt, ItemCatalog.FLUIDS[&"water"][1] - item.litres)
			item.damage *= item.litres / maxf(item.litres + more, 0.01)
			item.damage = 0.0 if item.damage < 1.0 else item.damage
			item.litres += more
			var full: float = item.litres / ItemCatalog.FLUIDS[&"water"][1]
			if full > 0.995:
				player.inventory.changed.emit()
				return -1.0
			return full
		time[0] += dt
		if time[0] >= 1.2:
			time[0] = 0.0
			road.needs.apply({&"thirst": 30.0, &"bladder": 9.0})
			road.sound(&"gulp", player.global_position + Vector3.UP * 1.5)
			return -1.0
		return time[0] / 1.2


func _phone(center: Vector3) -> void:
	var point := _use(Vector3(0.5, 0.9, 0.5), center, func() -> String: return "call a tow truck back to the city", func(_player: Node) -> void: road.main.tow_home())
	point.get_detail = func() -> String: return "%s, %.1f km from the city" % [Wallet.money(road.main.tow_price()), road.distance() / 1000.0]


# --- The places -------------------------------------------------------------

func _home() -> void:
	_bed(Vector3(-2.9, 0.5, -2.2), Vector3(2.1, 0.9, 1.1), Vector3(-1.4, 0.15, -0.6))
	_tap(Vector3(0.7, 1.0, 0.7), Vector3(5.3, 0.5, 2.0))
	_search(Vector3(1.0, 1.0, 0.7), Vector3(2.2, 0.6, -2.7), "cabinet", &"food", 3)
	_search(Vector3(0.7, 2.0, 1.2), Vector3(3.7, 1.1, 0.9), "shelves", &"shop", 3)
	_find(&"food", Vector3(1.6, 0.86, 0.5), 1.0)
	_find(&"canister", Vector3(-4.6, 0.12, 4.2), 1.0)
	_find(&"weapon", Vector3(0.3, 0.13, -2.8), 1.0)
	_find(&"tools", Vector3(3.0, 0.12, 2.6), 1.0)
	_search(Vector3(0.6, 0.9, 0.6), Vector3(-5.0, 0.45, 2.6), "trash can", &"junk")
	_light(Vector3(-0.3, 2.4, 3.9), 8.0)
	_room_light(Vector3(0, 2.5, 0.2), 8.0, 2.6)
	_dry(Vector3(0, 3.0, 1.2), Vector3(9, 0.3, 9.6))
	parking = Vector3(-2.0, 0, 11.0)
	road.want_wreck(self, Vector3(8.6, 0, -2.6), 0.5)


func _garage() -> void:
	_search(Vector3(2.0, 1.2, 0.9), Vector3(-3.6, 0.7, -3.6), "workbench", &"tools", 2)
	_search(Vector3(1.6, 2.0, 0.8), Vector3(2.6, 1.1, -3.7), "shelves", &"shop", 3)
	_search(Vector3(0.9, 1.1, 0.8), Vector3(0, 0.7, -3.6), "tool chest", &"tools", 1)
	_search(Vector3(0.8, 1.1, 0.9), Vector3(-5.4, 0.6, -1.2), "tool cart", &"shop", 2)
	_search(Vector3(0.6, 0.9, 0.6), Vector3(-7.2, 0.45, 3.3), "trash can", &"junk")
	_find(&"parts", Vector3(4.9, 0.6, 2.9))
	_find(&"parts", Vector3(0.6, 0.07, -1.8), 0.6)
	_find(&"canister", Vector3(-1.4, 0.07, -3.4))
	for x: float in [-2.9, 2.9]:
		_room_light(Vector3(x, 3.5, 0.0), 9.0, 2.8)
	_dry(Vector3(0, 4.1, 0), Vector3(12.9, 0.3, 9.1))
	zombie_spots = [Vector3(3.0, 0.1, 0.5), Vector3(-7.8, 0, -3.0)]
	if _rng.randf() < 0.6:
		road.want_wreck(self, Vector3(-2.9, 0.06, 0.6), PI)


func _motel() -> void:
	for i in 3:
		var x := -9.1 + i * 6.05
		_use(Vector3(2.1, 0.9, 1.1), Vector3(x + 4.4, 0.5, -1.9), func() -> String: return "sleep until %02d:00" % road.main._rest_hour(), func(_player: Node) -> void: road.sleep_at(self))
		_search(Vector3(1.0, 1.0, 0.7), Vector3(x + 1.0, 0.6, -2.55), "cabinet", &"room", 2)
		_find(&"room", Vector3(x + 2.6, 0.11, 0.6), 0.5)
		_room_light(Vector3(x + 3.0, 2.6, 0), 6.5, 2.0)
		_light(Vector3(x + 2.6, 2.7, 4.2), 6.5, 1.2)
	wake = Vector3(-6.2, 0.15, 0.4)
	_vending(Vector3(-5.9, 0.1, 3.5))
	_slots(Vector3(6.5, 0.1, 3.5))
	_search(Vector3(0.7, 1.0, 0.7), Vector3(9.9, 0.5, 4.0), "trash can", &"junk")
	_search(Vector3(0.7, 1.0, 0.7), Vector3(10.6, 0.5, 3.6), "trash can", &"junk")
	_dry(Vector3(0, 3.1, 0.9), Vector3(19.4, 0.3, 8.6))
	zombie_spots = [Vector3(1.5, 0.12, 0.5), Vector3(-11.0, 0, -2.0)]


func _diner() -> void:
	_search(Vector3(1.2, 2.1, 0.8), Vector3(-5.4, 1.1, -3.5), "shelves", &"food", 4)
	_search(Vector3(1.0, 1.0, 0.8), Vector3(0.4, 0.6, -3.4), "cabinet", &"food", 3)
	_find(&"food", Vector3(-3.6, 1.16, -0.5))
	_find(&"food", Vector3(3.9, 0.86, 2.3), 0.5)
	_find(&"weapon", Vector3(-1.2, 0.12, -2.6), 0.5)
	_find(&"medicine", Vector3(1.6, 0.12, -3.5), 0.4)
	_slots(Vector3(-6.3, 0.1, 3.0))
	_room_light(Vector3(-2.0, 2.8, -3.0), 6.5)
	_search(Vector3(0.9, 1.7, 0.8), Vector3(0.6, 0.95, 4.6), "cash machine", &"room", 1, true)
	_vending(Vector3(-0.7, 0.1, 4.65))
	_search(Vector3(0.6, 0.9, 0.6), Vector3(7.8, 0.45, 3.4), "trash can", &"junk")
	_search(Vector3(0.6, 0.9, 0.6), Vector3(7.8, 0.45, -1.8), "trash can", &"junk")
	for x: float in [-4.5, 0.0, 4.5]:
		_room_light(Vector3(x, 2.8, 1.4), 7.5, 1.9)
	_light(Vector3(0, 2.9, 5.2), 7.0, 1.3)
	_dry(Vector3(0, 3.3, 0.4), Vector3(14.8, 0.3, 9.4))
	zombie_spots = [Vector3(2.0, 0.12, -3.0), Vector3(9.5, 0, -4.0)]


func _fuel() -> void:
	station = road.take_station()
	add_child(station)
	station.transform = Transform3D.IDENTITY
	var can := _use(Vector3(0.9, 1.2, 0.8), Vector3(-7.6, 0.6, 0.05), func() -> String: return "" if burnt > 0.0 else "fill the fuel canister", func(_player: Node) -> void: pass, 0.0, &"pour")
	can.get_detail = func() -> String: return "%s per litre" % Wallet.money(FUEL_PRICE)
	can.get_needed = func() -> Array: return [InventoryItem.Kind.FLUID, &"fuel"]
	var player := road.main.player
	var owed := [0.0]
	can.get_blocked = func() -> String:
		var item := player.inventory.held if player.inventory.holds(InventoryItem.Kind.FLUID, &"fuel") else player.inventory.find(InventoryItem.Kind.FLUID, &"fuel")
		if item and item.litres > ItemCatalog.FLUIDS[&"fuel"][1] - 0.05:
			return "it is full"
		return "" if player.wallet.can_pay(10) else "you have no money"
	can.on_hold = func(dt: float) -> float:
		var item := player.inventory.held
		var more := minf(0.8 * dt, ItemCatalog.FLUIDS[&"fuel"][1] - item.litres)
		owed[0] += more * FUEL_PRICE
		var due := floori(owed[0])
		if due > 0 and not player.wallet.pay(due, "Fuel", true):
			return -1.0
		owed[0] -= due
		item.litres += more
		return item.litres / ItemCatalog.FLUIDS[&"fuel"][1]
	_vending(Vector3(2.9, 0, -7.35))
	_search(Vector3(0.7, 1.0, 0.7), Vector3(5.2, 0.5, -8.2), "trash can", &"junk")
	_search(Vector3(0.7, 1.0, 0.7), Vector3(-5.4, 0.5, -9.0), "trash can", &"junk")
	_find(&"shop", Vector3(-3.4, 0.0, -7.3), 0.7)
	_find(&"shop", Vector3(4.2, 0.0, -7.2), 0.5)
	_light(Vector3(-2.6, 4.1, 0), 9.0, 2.0, Color(0.96, 0.97, 1.0))
	_light(Vector3(2.6, 4.1, 0), 9.0, 2.0, Color(0.96, 0.97, 1.0))
	_dry(Vector3(0, 4.55, 0), Vector3(12, 0.3, 8))
	zombie_spots = [Vector3(0, 0, -14.0)]


func _radio() -> void:
	_use(Vector3(1.8, 1.8, 0.8), Vector3(6.2, 1.0, -1.3), func() -> String: return "switch the transmitter %s" % ("off" if beacon else "on"), func(player: Player) -> void:
		beacon = not beacon
		road.sound(&"clunk", to_global(Vector3(6.2, 1.0, -1.3)))
		player.notify("The transmitter hums. Whatever flies at night will keep away from here" if beacon else "Silence"), 1.5)
	_search(Vector3(1.2, 2.0, 0.7), Vector3(8.2, 1.1, -1.4), "shelves", &"shop", 2)
	_find(&"weapon", Vector3(5.0, 0.11, 1.0), 0.6)
	_find(&"canister", Vector3(7.0, 0.11, 1.2), 0.8)
	_room_light(Vector3(6.5, 2.3, 0), 5.5)
	_dry(Vector3(6.5, 2.7, 0), Vector3(5.2, 0.3, 4.2))
	zombie_spots = [Vector3(2.4, 0, 3.4), Vector3(10.5, 0, -2.5)]
	parking = Vector3(4.0, 0, 30.0)


func _water() -> void:
	_tap(Vector3(0.6, 1.2, 0.8), Vector3(0, 0.8, 0.4))
	_find(&"canister", Vector3(-1.6, 0.6, -0.6), 0.6)
	zombie_spots = [Vector3(-4.5, 0, -3.0)]


func _camp() -> void:
	_bed(Vector3(-3.4, 0.35, -2.4), Vector3(1.6, 0.8, 2.2), Vector3(-1.4, 0.05, 0.2))
	_search(Vector3(0.9, 0.9, 0.9), Vector3(-1.9, 0.45, 2.7), "crate", &"food", 3)
	_find(&"room", Vector3(3.1, 0.05, -2.6), 0.8)
	_find(&"food", Vector3(1.0, 0.0, 2.9), 0.8)
	_find(&"canister", Vector3(5.4, 0.0, -0.4), 0.5)
	zombie_spots = [Vector3(7.5, 0, 3.0), Vector3(-7.0, 0, -5.0)]


func _graves() -> void:
	_search(Vector3(0.5, 2.0, 1.4), Vector3(6.6, 1.0, 3.4), "tomb", &"treasure", 2, false)
	_find(&"weapon", Vector3(-3.0, 0.15, -2.0), 0.4)
	zombie_spots = [Vector3(-4.5, 0, 0.0), Vector3(1.6, 0, 3.6), Vector3(4.8, 0, -5.4)]


func _dump() -> void:
	_search(Vector3(3.5, 1.6, 1.9), Vector3(-9.6, 0.8, 2.6), "dumpster", &"junk", 4)
	_search(Vector3(3.0, 1.0, 2.0), Vector3(1.0, 0.5, -2.4), "junk", &"shop", 2)
	_find(&"parts", Vector3(-1.4, 0.0, 0.2))
	_find(&"parts", Vector3(3.2, 0.0, 0.0))
	_find(&"tools", Vector3(-5.0, 0.0, 1.6), 0.5)
	zombie_spots = [Vector3(8.5, 0, -5.0), Vector3(-4.0, 0, -9.0)]


func _wreck() -> void:
	_find(&"parts", Vector3(-3.0, 0.0, 2.6), 0.6)
	_find(&"canister", Vector3(2.7, 0.0, -2.2), 0.5)
	zombie_spots = [Vector3(5.0, 0, -4.0)]
	parking = Vector3(-7, 0, 9.0)
	road.want_wreck(self, Vector3(0, 0, 0), 1.1)


func _bus() -> void:
	_phone(Vector3(1.55, 1.3, -0.75))
	_search(Vector3(0.7, 1.0, 0.7), Vector3(-3.0, 0.5, 0.3), "trash can", &"junk")
	_find(&"food", Vector3(-0.4, 0.55, -0.62), 0.5)
	_light(Vector3(0, 2.1, 0.4), 6.0, 1.2)
	_dry(Vector3(0, 2.38, 0.05), Vector3(4.8, 0.2, 2.7))
	zombie_spots = [Vector3(-5.5, 0, -3.0)]


func _board() -> void:
	const TEXTS: Array[String] = ["LAST FUEL WAS\n%d KM AGO", "TIRED?\nMOTEL AHEAD", "DID YOU CHECK\nYOUR OIL?", "TURN BACK.\nOR DON'T.", "%d KM\nTO NOWHERE", "WATER IS LIFE.\nBRING SOME."]
	var text := TEXTS[_rng.randi() % TEXTS.size()]
	var label := Label3D.new()
	label.text = text % _rng.randi_range(12, 900) if "%d" in text else text
	label.font = Signage.print_font()
	label.font_size = 128
	label.pixel_size = 1.05 / 128.0
	label.outline_size = 0
	label.modulate = Color(0.32, 0.1, 0.06)
	label.shaded = true
	label.position = Vector3(0, 4.6, 0.15)
	add_child(label)
	rotation.y += 0.45 * spot.side  # towards the traffic
	_find(&"junk", Vector3(2.0, 0, -1.4), 0.6)


func _mines() -> void:
	_search(Vector3(1.2, 1.1, 1.2), Vector3(0, 0.6, 0), "crate", &"treasure", 3)
	Props.put(self, &"crate", Vector3(0, 0.12, 0), 0.3)
	Props.put(self, &"ammo_box", Vector3(1.1, 0.12, 0.5), 0.9)
	if _mine == null:
		var b := MeshBuilder.new()
		b.lathe(PackedVector2Array([Vector2(0.17, -0.03), Vector2(0.17, 0.035), Vector2(0.14, 0.05), Vector2(0.07, 0.05), Vector2(0.065, 0.075), Vector2(0, 0.075)]), Vector3.ZERO, Vector3.UP, 20)
		_mine = b.mesh(MeshBuilder.material(Color(0.24, 0.24, 0.16), 0.85))
	for i in 30:
		var bit := _next_bit()
		var a := _rng.randf() * TAU
		var r := lerpf(3.6, 14.0, sqrt(_rng.randf()))
		var at := Vector3(cos(a) * r, -0.05, sin(a) * r)
		if is_taken(bit) or (i > 0 and mines.any(func(other: Vector3) -> bool: return other.distance_to(at) < 1.7)):
			continue
		var node := MeshInstance3D.new()
		node.mesh = _mine
		node.position = at
		node.visibility_range_end = 60.0
		node.set_meta(&"bit", bit)
		node.name = "Mine %d" % mines.size()
		add_child(node)
		mines.append(at)


func _ramp() -> void:
	# The model rises along +X; going out must be uphill
	if spot.side < 0.0:
		rotation.y += PI
	_find(&"junk", Vector3(6.0, 0, 3.4), 0.6)


# --- What goes on -----------------------------------------------------------

func tick(dt: float) -> void:
	if burnt > 0.0:
		burnt -= dt
		if _glow and Engine.get_physics_frames() % 9 == 0:
			Effects.burst(&"dust", to_global(Vector3(road.rng.randf_range(-3, 3), 1.5, 0)))
			Effects.burst(&"sparks", to_global(Vector3(road.rng.randf_range(-3, 3), 0.8, 0)))
		if burnt <= 0.0 and _glow:
			_glow.queue_free()
			_glow = null
	if not mines.is_empty():
		_check_mines()


func _check_mines() -> void:
	var near: Array[Vector3] = []
	if road.main.player.state == Player.State.ON_FOOT:
		near.append(to_local(road.main.player.global_position))
	for car in road.vehicles():
		if car.global_position.distance_to(global_position) < 20.0:
			for wheel in car.wheels:
				near.append(to_local(car.to_global(wheel.position)))
	for zombie in road.zombies:
		if zombie.is_up():
			near.append(to_local(zombie.global_position))
	for i in range(mines.size() - 1, -1, -1):
		for at in near:
			if Vector2(at.x - mines[i].x, at.z - mines[i].z).length() < MINE_REACH and at.y < 1.6:
				blow(i)
				break


func blow(i: int) -> void:
	var at := mines[i]
	mines.remove_at(i)
	for node in get_children():
		if node.has_meta(&"bit") and (node as Node3D).position.is_equal_approx(at):
			take_bit(node.get_meta(&"bit"))
			node.queue_free()
	road.explode(to_global(at), 1.0, "You stepped on a mine")


## The pumps go up. They work again when the place is visited another time.
func ignite() -> void:
	if station == null or burnt > 0.0:
		return
	station.hang_up()
	burnt = 75.0
	for point in station.points:
		point.visible = false
	for x: float in FuelStation.PUMPS:
		road.explode(to_global(Vector3(x, 1.0, 0)), 1.6, "The filling station blew up")
	_glow = Node3D.new()
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.45, 0.14)
	light.light_energy = 6.0
	light.omni_range = 22.0
	light.position.y = 2.0
	_glow.add_child(light)
	for x: float in FuelStation.PUMPS:
		_glow.add_child(Horizons.flames(Vector3(x, 0.4, 0)))
	add_child(_glow)
