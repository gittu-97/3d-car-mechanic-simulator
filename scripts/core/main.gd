class_name Main
extends Node3D
## Wires the world, the player, the starting car and the UI together; saves and loads.

const START_CAR := &"marlin_1300"
const AUTOSAVE_SECONDS := 60.0

const PLAYER_SCENE := preload("res://scenes/characters/PlayerCharacter.tscn")
const MEDICAL_BILL := 25000  ## cents for hitting somebody

var world: World
var traffic: Traffic
var people: Pedestrians
var mirrors: LiveMirrors
var player: Player
var career := Career.new()
var market: CarMarket
var car: Vehicle  ## the player's own car they used last
var hud: HUD
var pause_menu: PauseMenu
var storage := Inventory.new()  ## used parts and opened containers put away in the garage
var inventory_screen: InventoryScreen
var inspection_screen: InspectionScreen
var shop_screen: ShopScreen
var job_screen: JobScreen
var dealer_screen: DealerScreen
var upgrade_screen: UpgradeScreen
var career_screen: CareerScreen
var jobs: JobManager
var horizons: Horizons  ## the desert road
var _coin: AudioStreamPlayer
var _driven_km := 0.0  ## not yet reported to the career
var _top_speed := 0.0


func _ready() -> void:
	get_tree().auto_accept_quit = false
	add_child(SteadyPace.new())
	world = World.new()
	world.name = "World"
	add_child(world)

	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	add_child(player)
	market = CarMarket.new()
	market.name = "Cars"
	market.setup(player, career, world.dealership)
	market.car_arrived.connect(_adopt)
	market.car_leaving.connect(func(leaving: Vehicle) -> void:
		if leaving == car and not market.cars.is_empty():
			car = market.cars[0])
	add_child(market)
	car = market.deliver(CarCatalog.config(START_CAR), world.garage.car_spot())
	player.place(world.garage.player_spot(), car.global_position + Vector3.UP)

	traffic = Traffic.new()
	traffic.name = "Traffic"
	traffic.setup(world, player)
	add_child(traffic)
	people = Pedestrians.new()
	people.name = "People"
	people.setup(world, player, traffic)
	add_child(people)
	traffic.people = people
	people.knocked.connect(_on_person_hit)

	mirrors = LiveMirrors.new()
	mirrors.name = "LiveMirrors"
	mirrors.player = player
	mirrors.climate = world.climate
	add_child(mirrors)

	world.lights.player = player
	LocalLights.highlight(player.body)
	var lens := Lens.new()
	lens.name = "Lens"
	lens.player = player
	add_child(lens)

	hud = HUD.new(player)
	add_child(hud)
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	pause_menu.tow_requested.connect(tow_home)
	pause_menu.tow_price = func() -> String: return Wallet.money(tow_price())
	pause_menu.restart_requested.connect(start_over)
	pause_menu.quit_requested.connect(quit)
	jobs = JobManager.new()
	jobs.name = "Jobs"
	jobs.setup(player, world.garage, career)
	jobs.car_arrived.connect(_adopt)
	add_child(jobs)
	hud.jobs = jobs
	hud.career = career
	hud.climate = world.climate
	horizons = Horizons.new()
	horizons.name = "Horizons"
	horizons.main = self
	add_child(horizons)
	hud.horizons = horizons
	horizons.arrived.connect(hud._refresh_help)
	horizons.left.connect(hud._refresh_help)
	world.garage.rest_prompt = func() -> String: return "rest until %02d:00" % _rest_hour()
	world.garage.rested.connect(_rest)
	inventory_screen = InventoryScreen.new()
	inventory_screen.setup(player.inventory, storage)
	add_child(inventory_screen)
	inspection_screen = InspectionScreen.new()
	inspection_screen.inventory = player.inventory
	add_child(inspection_screen)
	shop_screen = ShopScreen.new()
	shop_screen.setup(player.inventory, player.wallet)
	add_child(shop_screen)
	job_screen = JobScreen.new()
	job_screen.setup(jobs, player.wallet)
	add_child(job_screen)
	job_screen.tow_requested.connect(func(broken: Vehicle) -> void: tow_home(broken))
	dealer_screen = DealerScreen.new()
	dealer_screen.setup(market, player.wallet)
	add_child(dealer_screen)
	upgrade_screen = UpgradeScreen.new()
	upgrade_screen.setup(player, career)
	add_child(upgrade_screen)
	career_screen = CareerScreen.new()
	career_screen.setup(career, market)
	add_child(career_screen)
	career_screen.tow_requested.connect(func(stranded: Vehicle) -> void: tow_home(stranded))
	world.dealership.opened.connect(dealer_screen.show_dealer)
	world.garage.bench_used.connect(_use_bench)
	world.garage.storage_opened.connect(inventory_screen.show_storage)
	world.garage.jobs_opened.connect(job_screen.show_board)
	world.shop.opened.connect(shop_screen.show_shop)
	_coin = AudioStreamPlayer.new()
	_coin.stream = SoundBank.one_shot(&"coin")
	_coin.volume_db = -14.0
	_coin.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_coin)
	player.vehicle_changed.connect(func(vehicle: Vehicle) -> void:
		if vehicle == null:
			save()
		elif vehicle in market.cars:
			car = vehicle
		horizons._on_vehicle(vehicle))
	load_state(SaveGame.read())
	if SaveGame.notice != "":
		player.notify(SaveGame.notice)
	traffic.populate()
	people.populate()
	player.wallet.booked.connect(_coin.play)
	_connect_career()

	var timer := Timer.new()
	timer.wait_time = AUTOSAVE_SECONDS
	timer.autostart = true
	timer.timeout.connect(save)
	add_child(timer)
	pause_menu.set_paused(false)


func _connect_career() -> void:
	career.level_reached.connect(func(level: int) -> void:
		var reward := Career.LEVEL_REWARD * level
		player.wallet.earn(reward, "Level %d reached" % level)
		player.notify("Level %d! %s from the guild, and better paid jobs" % [level, Wallet.money(reward)]))
	career.achieved.connect(func(id: StringName) -> void:
		var data: Array = AchievementCatalog.ACHIEVEMENTS[id]
		player.notify("Achievement: %s  (+%d XP)" % [data[0], data[4]]))
	jobs.job_finished.connect(func(job: RepairJob, excellent: bool, cents: int) -> void:
		career.finished_job(job, excellent, cents)
		market.rotate_offers())
	for station in world.stations:
		station.sold.connect(func(litres: float) -> void: career.count(&"litres", litres))
	var owed := [player.wallet.debt]
	player.wallet.changed.connect(func() -> void:
		var had: int = owed[0]
		owed[0] = player.wallet.debt  # first, because achievements may pay money
		if had > 0 and player.wallet.debt == 0:
			career.count(&"tabs_paid"))
	upgrade_screen.fitted.connect(func(vehicle: Vehicle) -> void:
		career.count(&"upgrades")
		career.record(&"full_upgrades", vehicle.upgrades.values().count(UpgradeCatalog.STAGES)))


## Morning, midday or evening, whatever comes next.
func _rest_hour() -> int:
	for hour: int in [7, 13, 19]:
		if world.climate.hours < hour - 0.5:
			return hour
	return 7


func _rest() -> void:
	world.climate.skip_to(_rest_hour())
	player.notify("It is %s. %s" % [world.climate.clock_text(), world.climate.weather_name()])
	save()


func _on_person_hit(_person: Pedestrian, vehicle: Vehicle) -> void:
	if vehicle == player.vehicle:
		player.wallet.charge(MEDICAL_BILL, "Accident: medical bill")
		player.notify("You hit somebody! They will be all right, but you pay the doctor: %s" % Wallet.money(MEDICAL_BILL))


## Upgrades are fitted to one of the player's own cars standing in the garage.
func _use_bench() -> void:
	for vehicle in market.cars:
		if world.garage.is_inside(vehicle.global_position):
			upgrade_screen.show_car(vehicle)
			return
	player.notify("Park one of your own cars in the garage first")


## Makes a car usable by the player: driving, repairs, messages.
func _adopt(vehicle: Vehicle) -> void:
	vehicle.add_to_group(&"vehicles")
	vehicle.service.inventory = player.inventory
	vehicle.service.message.connect(player.notify)
	vehicle.condition.problem_started.connect(func(_id: StringName, text: String) -> void:
		if player.vehicle == vehicle:
			player.notify(text))
	vehicle.impact.connect(func(delta_v: float) -> void: horizons.crashed(delta_v, vehicle))
	vehicle.engine.start_failed.connect(_on_start_failed.bind(vehicle))
	vehicle.service.part_fitted.connect(func(id: StringName) -> void:
		career.count(&"parts_fitted")
		if id == &"engine":
			career.count(&"engines_fitted")
		if vehicle in market.cars:
			career.record(&"best_condition", vehicle.condition.overall_health()))


## Basic tools wait on the shelves; everything else has to be bought.
func _give_starter_kit() -> void:
	for id in PriceList.STARTER_TOOLS:
		var in_use := id == &"jack" and car.jack_corner >= 0
		if not in_use and not player.inventory.has_tool(id) and not storage.has_tool(id):
			storage.add(InventoryItem.create(InventoryItem.Kind.TOOL, id))


## Screens close themselves; this only opens them.
func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused or player.state != Player.State.ON_FOOT:
		return
	if GameInput.began(event, "inventory"):
		inventory_screen.show_carried()
	elif GameInput.began(event, "career"):
		career_screen.show_career()
	elif GameInput.began(event, "inspect"):
		var target := player.nearby_vehicle()
		if target:
			player.vehicle_actions.inspect(target, inspection_screen.show_car.bind(target))
		else:
			player.notify("Stand next to a car to inspect it")
	else:
		return
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit()


func quit() -> void:
	save()
	get_tree().quit()


func save() -> void:
	var feet := player.global_position
	if player.vehicle:
		# Loading always starts on foot, so remember a place beside the car.
		feet = player.find_exit(player.vehicle)
	var others := market.cars.filter(func(vehicle: Vehicle) -> bool: return vehicle != car)
	SaveGame.write({
		"car": car.to_dict(),
		"cars": others.map(func(vehicle: Vehicle) -> Dictionary: return vehicle.to_dict()),
		"career": career.to_dict(),
		"market": market.to_dict(),
		"wallet": player.wallet.to_dict(),
		"jobs": jobs.to_dict(),
		"player": [feet.x, feet.y, feet.z] if feet.is_finite() else [],
		"garage_open": world.garage.door_open,
		"inventory": player.inventory.to_array(),
		"held": player.inventory.items.find(player.inventory.held),
		"storage": storage.to_array(),
		"climate": world.climate.to_dict(),
		"road": horizons.to_dict(),
	})


func load_state(data: Dictionary) -> void:
	var car_data: Dictionary = data.get("car", {})
	var model := StringName(car_data.get("model", ""))
	if not CarCatalog.IDS.has(model):
		_give_starter_kit()
		player.notify("Money is tight. The job board above the workbench has customers")
		return
	if data.has("career"):
		career.from_dict(data["career"])
	else:  # saved before careers existed
		career.start_from_jobs(int(data.get("jobs", {}).get("finished", 0)))
	horizons.reset()
	_load_cars(model, car_data, data.get("cars", []))
	market.from_dict(data.get("market", {}))
	world.climate.from_dict(data.get("climate", {}))
	player.inventory.from_array(data.get("inventory", []))
	var held := int(data.get("held", -1))
	if held >= 0 and held < player.inventory.items.size():
		player.inventory.hold(player.inventory.items[held])
	storage.from_array(data.get("storage", []))
	if data.has("wallet"):
		player.wallet.from_dict(data["wallet"])
	else:  # saved before money existed
		_give_starter_kit()
	jobs.from_dict(data.get("jobs", {}))
	if data.get("garage_open", false):
		world.garage.set_door_open(true)
	var feet: Array = data.get("player", [])
	if feet.size() == 3 and SaveGame.is_in_town(Vector3(feet[0], feet[1], feet[2])):
		player.place(Vector3(feet[0], feet[1], feet[2]), car.global_position + Vector3.UP)
	var order: Array[Vehicle] = [car]
	order.append_array(market.cars.filter(func(vehicle: Vehicle) -> bool: return vehicle != car))
	horizons.from_dict(data.get("road", {}), order)


func _load_cars(model: StringName, car_data: Dictionary, others: Array) -> void:
	for vehicle: Vehicle in market.cars.duplicate():
		if vehicle != car or model != car.config.id:
			market.remove(vehicle)
	if market.cars.is_empty():
		car = market.deliver(CarCatalog.new_config(model, Color.GRAY), world.garage.car_spot())
	car.from_dict(car_data)
	for entry: Variant in others:
		if entry is Dictionary and CarCatalog.IDS.has(StringName(entry.get("model", ""))) and market.cars.size() < CarMarket.MAX_CARS:
			market.deliver(CarCatalog.new_config(StringName(entry.model), Color.GRAY), SaveGame.unpack_transform(entry.get("transform"), world.garage.free_spot(null))).from_dict(entry)


func start_over() -> void:
	SaveGame.erase()
	get_tree().paused = false
	get_tree().reload_current_scene()


## Whatever the player sits in, otherwise their own car.
func _car_in_trouble() -> Vehicle:
	return player.vehicle if player.vehicle else car


## Recovery for a stuck, overturned or broken-down car; works from the seat or on foot.
## What the player cannot pay goes on the tab, so help always comes.
func tow_home(vehicle: Vehicle = null, for_free := false) -> void:
	if vehicle == null:
		vehicle = _car_in_trouble()
	if horizons.busy:
		return
	if horizons.active:
		horizons.travel(_tow_from_desert.bind(vehicle, for_free))
		return
	horizons.release(vehicle)
	var spot := world.garage.free_spot(vehicle, vehicle not in market.cars)
	if player.vehicle == null and player.global_position.distance_to(spot.origin) < 4.5:
		player.notify("Step aside first, the car would be dropped on you")
		return
	var bill := 0 if for_free else player.wallet.charge(PriceList.tow(vehicle.condition), "Roadside assistance", PriceList.TOW_DEBT_LIMIT)
	vehicle.engine.stop()
	vehicle.teleport(spot)
	vehicle.condition.emergency_service()
	if not for_free:
		career.count(&"tows")
	player.notify("Towed home for %s. The car was patched up just enough to drive" % Wallet.money(bill))
	save()


func tow_price() -> int:
	return PriceList.tow(_car_in_trouble().condition) + horizons.tow_price()


## The truck takes the player along. What they do not own is left behind.
func _tow_from_desert(vehicle: Vehicle, for_free: bool) -> void:
	var extra := 0 if for_free else horizons.tow_price()
	if player.state != Player.State.ON_FOOT:
		player.vehicle_actions.throw_out()
	if vehicle not in market.cars:
		vehicle = car
	horizons._close(null)
	horizons.release(vehicle)
	horizons.left.emit()
	var spot := world.garage.free_spot(vehicle, false)
	var bill := 0 if for_free else player.wallet.charge(PriceList.tow(vehicle.condition) + extra, "Tow from the desert road", PriceList.TOW_DEBT_LIMIT + extra)
	vehicle.engine.stop()
	vehicle.teleport(spot)
	vehicle.condition.emergency_service()
	player.place(world.garage.player_spot(), spot.origin + Vector3.UP)
	if not for_free:
		career.count(&"tows")
	player.notify("Towed home for %s. The car was patched up just enough to drive" % Wallet.money(bill))
	save()


func _on_start_failed(clicked: bool, vehicle: Vehicle) -> void:
	if clicked:
		player.notify("The starter only clicks. Battery or starter motor is too weak")
	elif vehicle.condition.fluid(&"fuel").level <= 0.0:
		player.notify("The engine turns but does not start. The tank is empty")
	else:
		player.notify("The engine turns but does not start")


func _physics_process(dt: float) -> void:
	if player.state == Player.State.DRIVING:
		_driven_km += absf(player.vehicle.forward_speed()) * dt / 1000.0
		_top_speed = maxf(_top_speed, absf(player.vehicle.forward_speed()) * 3.6 if player.vehicle.wheels[0].grounded else 0.0)
		if _driven_km > 0.05:
			career.drove(_driven_km, _top_speed)
			_driven_km = 0.0
			_top_speed = 0.0
	if player.state == Player.State.ON_FOOT and player.global_position.y < -10.0 and not horizons.active:
		player.place(world.garage.player_spot(), car.global_position)
	for vehicle: Vehicle in get_tree().get_nodes_in_group(&"vehicles"):
		if vehicle.global_position.y < -10.0:
			tow_home(vehicle, true)
