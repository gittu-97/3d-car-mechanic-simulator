class_name RoadActions
extends Node
## What the player does with the thing in the hands that is neither a tool nor a part: eating and drinking,
## hitting, shooting, light. Also relieving oneself.

const GUN_REACH := 90.0
const GUN_HARM := 55.0
const HITS := {&"baseball_bat": 42.0, &"crowbar": 50.0}
const SIP := 0.5  ## litres from a canister
const RELIEF := 0.4  ## litres of a full bladder

var road: Horizons
var lamp := SpotLight3D.new()
var _wait := 0.0
var _flash := OmniLight3D.new()


func _ready() -> void:
	lamp.light_color = Color(1.0, 0.95, 0.84)
	lamp.light_energy = 5.0
	lamp.spot_range = 32.0
	lamp.spot_angle = 24.0
	lamp.shadow_enabled = true
	lamp.visible = false
	lamp.light_bake_mode = Light3D.BAKE_DISABLED
	add_child(lamp)
	_flash.light_color = Color(1.0, 0.7, 0.35)
	_flash.light_energy = 5.0
	_flash.omni_range = 7.0
	_flash.visible = false
	add_child(_flash)
	road.main.player.inventory.changed.connect(func() -> void:
		if not _holds(&"flashlight"):
			lamp.visible = false)


func _holds(id: StringName) -> bool:
	return road.main.player.inventory.holds(InventoryItem.Kind.SUPPLY, id)


func _process(dt: float) -> void:
	_wait = maxf(0.0, _wait - dt)
	_flash.visible = _flash.visible and _wait > 0.22
	if lamp.visible:
		var player := road.main.player
		lamp.visible = player.state == Player.State.ON_FOOT
		lamp.global_transform = player.view.aim().translated_local(Vector3(0.22, -0.25, -0.3))


func _unhandled_input(event: InputEvent) -> void:
	var player := road.main.player
	if get_tree().paused or road.busy or player.state != Player.State.ON_FOOT or player.interactor.is_working():
		return
	if GameInput.began(event, "use_item"):
		use_item()
	elif GameInput.began(event, "relieve") and road.active:
		relieve()


func use_item() -> void:
	var player := road.main.player
	var item := player.inventory.held
	if item == null or _wait > 0.0:
		return
	if item.kind == InventoryItem.Kind.FLUID and item.id == &"water":
		_drink(item)
	if item.kind != InventoryItem.Kind.SUPPLY:
		return
	match item.id:
		&"flashlight":
			lamp.visible = not lamp.visible
			road.sound(&"tick", player.global_position + Vector3.UP)
			_wait = 0.2
		&"baseball_bat", &"crowbar":
			_swing(HITS[item.id])
		&"pistol":
			_shoot()
		ItemCatalog.AMMO:
			player.notify("Take the pistol in hand")
		_:
			_consume(item)


func _consume(item: InventoryItem) -> void:
	var player := road.main.player
	if not road.active:
		player.notify("Better keep it for the desert road")
		return
	if item.id == &"medkit" and road.needs.values[&"health"] > 99.0:
		player.notify("You are not hurt")
		return
	_wait = 0.6
	road.needs.apply(ItemCatalog.SUPPLIES[item.id][2])
	road.sound(&"rustle" if item.id == &"medkit" else &"gulp", player.global_position + Vector3.UP * 1.5)
	player.inventory.remove(item)
	player.notify("%s: %s" % [InventoryItem.name_of(item.kind, item.id), _effects(ItemCatalog.SUPPLIES[item.id][2])])


static func _effects(what: Dictionary) -> String:
	var words := PackedStringArray()
	for id: StringName in what:
		if id != &"bladder":
			words.append("%s +%d" % [RoadNeeds.NAMES[id].to_lower(), what[id]])
	return ", ".join(words)


func _drink(item: InventoryItem) -> void:
	var player := road.main.player
	if not road.active:
		return
	if item.litres < 0.05:
		player.notify("The canister is empty")
	elif item.damage > 0.0:
		player.notify("You would rather not. It is still good enough for a radiator")
	else:
		var amount := minf(SIP, item.litres)
		_wait = 0.6
		item.litres -= amount
		road.needs.apply({&"thirst": 45.0 * amount, &"bladder": 14.0 * amount})
		road.sound(&"gulp", player.global_position + Vector3.UP * 1.5)
		player.inventory.changed.emit()


## Into the canister in hand if there is room. Better than nothing for a boiling engine.
func relieve() -> void:
	var player := road.main.player
	var fill: float = road.needs.values[&"bladder"]
	if fill < 15.0:
		player.notify("You do not have to")
		return
	road.needs.values[&"bladder"] = 0.0
	road.sound(&"pour", player.global_position)
	var item := player.inventory.held
	if item and item.kind == InventoryItem.Kind.FLUID and item.id == &"water":
		var more := minf(RELIEF * fill / 100.0, ItemCatalog.FLUIDS[&"water"][1] - item.litres)
		if more > 0.01:
			item.damage = clampf((item.damage * item.litres + 100.0 * more) / (item.litres + more), 1.0, 100.0)
			item.litres += more
			player.inventory.changed.emit()
			player.notify("The radiator will not mind")
			return
	player.notify("Much better")


func _swing(harm: float) -> void:
	var player := road.main.player
	_wait = 0.55
	road.sound(&"swing", player.global_position + Vector3.UP * 1.4, -4.0)
	player.animation.play_once(&"Interact")
	for part in player.hands.held_parts():
		var from := part.rotation
		var tween := create_tween()
		tween.tween_property(part, "rotation", from + Vector3(-1.1, 0.5, 0), 0.12)
		tween.tween_property(part, "rotation", from, 0.3)
	var eye := player.view.aim()
	for zombie in road.zombies:
		var way := zombie.global_position + Vector3.UP - eye.origin
		way.y = 0.0
		if zombie.is_up() and way.length() < 2.3 and way.normalized().dot(-(eye.basis.z * Vector3(1, 0, 1)).normalized()) > 0.45:
			zombie.hit(harm, way.normalized() * 3.2)
			road.sound(&"thump", zombie.global_position + Vector3.UP)


func _shoot() -> void:
	var player := road.main.player
	if not road.active:
		player.notify("Not in the city")
		return
	var ammo := player.inventory.find(InventoryItem.Kind.SUPPLY, ItemCatalog.AMMO)
	if ammo == null:
		_wait = 0.3
		road.sound(&"tick", player.global_position + Vector3.UP)
		player.notify("No ammunition")
		return
	_wait = 0.32
	ammo.litres -= 1.0
	if ammo.litres < 0.5:
		player.inventory.remove(ammo)
	else:
		player.inventory.changed.emit()
	var eye := player.view.aim()
	road.sound(&"shot", eye.origin, 4.0)
	_flash.global_position = eye.origin - eye.basis.z * 0.9
	_flash.visible = true
	for part in player.hands.held_parts():
		var from := part.rotation
		var tween := create_tween()
		tween.tween_property(part, "rotation", from + Vector3(0.35, 0, 0), 0.04)
		tween.tween_property(part, "rotation", from, 0.2)
	road.make_noise(eye.origin, 70.0)
	var query := PhysicsRayQueryParameters3D.create(eye.origin, eye.origin - eye.basis.z * GUN_REACH, Layers.SOLID | Layers.PEOPLE)
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	Effects.burst(&"dust", hit.position)
	var target: Node = hit.collider
	if target is RoadZombie:
		var high: float = hit.position.y - target.global_position.y
		target.hit(GUN_HARM * (2.0 if high > 1.48 else 1.0), -eye.basis.z * 1.6)
	elif target.get_parent() is RoadSaucer:
		if not target.get_parent().shot():
			player.notify("It bounces off. Wait until it glows red")
	elif target is Vehicle:
		DamageSystem.apply_impact(target.condition, target.global_basis.inverse() * (-eye.basis.z * 2.4))
	else:
		for index in road.places:
			var place := road.places[index]
			if place.station == null:
				continue
			for x: float in FuelStation.PUMPS:
				if place.to_global(Vector3(x, 0.9, 0)).distance_to(hit.position) < 0.75:
					place.ignite()
					return
