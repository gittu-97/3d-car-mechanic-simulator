extends Node
## Renders a set of views for visual review and prints the frame rate of each.
## godot --path . res://tests/screenshots.tscn -- --out=C:/some/folder [--service]
## With --service only the views of repairs, tools and screens are rendered.

var _out := ""
var _camera: Camera3D
var main: Main


func _ready() -> void:
	Settings.persist = false
	GameInput.reset()
	SaveGame.path = ""
	Settings.master_volume = 0.0
	Settings.manual_transmission = false
	Settings.commit()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--graphics="):  # 0 low, 1 medium, 2 high
			Settings.graphics = int(arg.trim_prefix("--graphics="))
			Settings.commit()
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_camera = Camera3D.new()
	_camera.far = 900.0
	_camera.fov = 55.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)
	main.pause_menu.pause_on_focus_loss = false
	await get_tree().create_timer(2.0).timeout
	var car := main.car
	if "--service" in OS.get_cmdline_user_args():
		await _service_shots(car)
		get_tree().quit()
		return
	if "--character" in OS.get_cmdline_user_args():
		await _character_shots(car)
		get_tree().quit()
		return
	if "--cost" in OS.get_cmdline_user_args():
		await _character_cost()
		get_tree().quit()
		return
	if "--controls" in OS.get_cmdline_user_args():
		await _control_shots()
		get_tree().quit()
		return
	if "--houses" in OS.get_cmdline_user_args():
		await _house_shots()
		get_tree().quit()
		return
	if "--economy" in OS.get_cmdline_user_args():
		await _economy_shots()
		get_tree().quit()
		return
	if "--places" in OS.get_cmdline_user_args():
		await _place_shots()
		get_tree().quit()
		return
	if "--props" in OS.get_cmdline_user_args():
		await _prop_shots()
		get_tree().quit()
		return
	if "--cars" in OS.get_cmdline_user_args():
		await _car_shots()
		get_tree().quit()
		return
	if "--shells" in OS.get_cmdline_user_args():
		for i in CarCatalog.IDS.size():
			var shell := CarShell.of(CarCatalog.IDS[i]).instance(CarCatalog.PAINTS[i + 1], CarCatalog.config(CarCatalog.IDS[i]))
			shell.position = Vector3(-100 + i * 3.2, 0.02, 1)
			add_child(shell)
		await _look("60_shells_front", Vector3(-95.2, 2.7, -5.4), Vector3(-95.2, 0.5, 0.6))
		await _look("61_shells_rear", Vector3(-95.2, 2.7, 7.4), Vector3(-95.2, 0.5, 1.4))
		var person: Pedestrian = main.people.walkers[0]
		person.appear(main.people.links[0], main.people.links[0].a, 10.0)
		await get_tree().create_timer(0.5).timeout
		person.set_physics_process(false)
		await _look("62_person_back", person.to_global(Vector3(0.8, 1.4, 1.9)), person.to_global(Vector3(0, 1.0, 0)))
		get_tree().quit()
		return
	if "--city" in OS.get_cmdline_user_args():
		await _city_shots()
		get_tree().quit()
		return
	if "--hazards" in OS.get_cmdline_user_args():
		await _hazard_shots()
		get_tree().quit()
		return
	if "--town" in OS.get_cmdline_user_args():
		await _town_shots()
		get_tree().quit()
		return
	if "--career" in OS.get_cmdline_user_args():
		await _career_shots()
		get_tree().quit()
		return
	if "--horizons" in OS.get_cmdline_user_args():
		if "--drive" in OS.get_cmdline_user_args():
			await _horizon_drive(car)
		elif "--people" in OS.get_cmdline_user_args():
			await _horizon_people(car)
		else:
			await _horizon_shots(car)
		get_tree().quit()
		return
	var rig: VehicleCameraRig = car.get_node("CameraRig")
	await _shot("01_start")
	car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-30, 0.02, 2.2)))
	car.condition.restore_new()
	await _view("02_front", car, Vector3(-3.2, 1.5, -4.0), Vector3(0, 0.6, 0))
	await _view("03_side", car, Vector3(-5.2, 1.2, 0.2), Vector3(0, 0.65, 0))
	for panel: HingedPanel in car.model.panels.values():
		panel.set_open(true)
	await get_tree().create_timer(0.8).timeout
	await _view("04_open_rear", car, Vector3(3.0, 1.9, 4.2), Vector3(0, 0.6, 0))
	await _view("05_engine_bay", car, Vector3(-0.4, 1.75, -2.75), Vector3(0, 0.6, -1.25))
	for panel: HingedPanel in car.model.panels.values():
		panel.set_open(false)
	main.player.place(car.to_global(Vector3(-1.5, 0.05, 0)), car.global_position)
	await get_tree().create_timer(0.2).timeout
	main.player.enter_vehicle(car)
	await get_tree().create_timer(1.6).timeout
	car.engine.start()
	await get_tree().create_timer(1.5).timeout
	Input.action_press("accelerate")
	await get_tree().create_timer(3.0).timeout
	rig.camera.make_current()
	await _shot("06_cockpit")
	rig.mode = VehicleCameraRig.Mode.CHASE
	await get_tree().create_timer(0.8).timeout
	await _shot("07_chase")
	# Phase 2: symptoms of neglect
	var state := car.condition
	rig.mode = VehicleCameraRig.Mode.COCKPIT
	state.part(&"windshield").set_health(35)
	state.part(&"engine").set_health(30)
	state.fluid(&"engine_oil").level = 0.8
	state.fluid(&"fuel").level = 3.0
	state.cooling.temperature = 124.0
	state.windshield_dirt = 0.5
	car.headlights = true
	await get_tree().create_timer(1.5).timeout
	await _shot("12_trouble_cockpit")
	rig.mode = VehicleCameraRig.Mode.CHASE
	state.part(&"window_left").set_health(0)
	state.part(&"tire_fl").fault = VehicleComponent.PUNCTURED
	await get_tree().create_timer(1.0).timeout
	await _shot("13_trouble_chase")
	Input.action_release("accelerate")
	Input.action_press("brake")
	await get_tree().create_timer(3.0).timeout
	state.cooling.temperature = 126.0
	await _view("14_trouble_front", car, Vector3(-3.0, 1.5, -3.8), Vector3(0, 0.7, 0))
	state.restore_new()
	car.headlights = false
	Input.action_release("brake")
	Input.action_release("accelerate")
	Input.action_press("brake")
	await get_tree().create_timer(2.5).timeout
	Input.action_release("brake")
	_camera.global_position = Vector3(-70, 45, 75)
	_camera.look_at(Vector3(40, 0, -40))
	_camera.make_current()
	await _shot("08_town")
	_camera.global_position = Vector3(140, 14, 40)
	_camera.look_at(Vector3(180, 0, 105))
	await _shot("09_proving")
	_camera.global_position = Vector3(6, 3, -4)
	_camera.look_at(Vector3(-1, 1.5, -20))
	await _shot("10_garage")
	main.pause_menu.set_paused(true)
	await _shot("11_menu")
	get_tree().quit()


func _service_shots(car: Vehicle) -> void:
	var player := main.player
	var bag := player.inventory
	var look := func(from: Vector3, target: Vector3) -> void:
		player.place(car.rest_transform() * from, car.rest_transform() * target)
		await get_tree().create_timer(0.7).timeout
	for id: StringName in ItemCatalog.TOOLS:
		bag.add(InventoryItem.create(InventoryItem.Kind.TOOL, id))
	car.model.panels[&"hood"].set_open(true)
	await get_tree().create_timer(0.8).timeout
	bag.hold_by_id(InventoryItem.Kind.TOOL, &"wrench")
	await look.call(Vector3(0.4, 0.03, -2.6), Vector3(0.38, 0.72, -0.94))
	await _shot("20_battery_work")
	car.condition.part(&"battery").service_step = 2
	bag.add(InventoryItem.create(InventoryItem.Kind.PART, &"battery"))
	bag.hold_by_id(InventoryItem.Kind.PART, &"battery")
	await look.call(Vector3(-0.2, 0.03, -2.6), Vector3(-0.05, 0.6, -1.3))
	await _shot("21_bay_no_battery")
	car.condition.part(&"battery").service_step = 0
	car.model.panels[&"hood"].set_open(false)
	bag.remove(bag.find(InventoryItem.Kind.TOOL, &"jack"))
	car.jack_up(0)
	car.condition.part(&"tire_fl").service_step = 2
	player.set_crouching(true)
	bag.hold_by_id(InventoryItem.Kind.TOOL, &"wrench")
	await look.call(Vector3(-1.75, 0.03, -1.0), Vector3(-0.68, 0.3, -1.2))
	await _shot("22_hub")
	bag.hold_by_id(InventoryItem.Kind.TOOL, &"socket_set")
	await look.call(Vector3(-1.5, 0.03, -0.55), Vector3(-0.1, 0.24, -1.15))
	await _shot("23_underside")
	_camera.global_position = car.rest_transform() * Vector3(-3.4, 1.3, -3.2)
	_camera.look_at(car.rest_transform() * Vector3(-0.3, 0.5, -0.5))
	_camera.make_current()
	await _shot("24_on_jack")
	player.camera.make_current()
	car.condition.part(&"tire_fl").service_step = 0
	car.lower_jack(true)
	player.set_crouching(false)
	await look.call(Vector3(-1.6, 0.03, 0.2), Vector3(-0.2, 0.7, -0.2))
	car.condition.part(&"brake_pads_front").set_health(20)
	car.service.guide.start(&"brake_pads_front")
	await look.call(Vector3(2.4, 0.03, -1.9), Vector3(0.6, 0.4, -1.1))
	await _shot("24b_guide_jack")
	main.inspection_screen.show_car(car)
	main.inspection_screen.select(&"brake_pads_front")
	await _shot("24c_inspect_pads")
	main.inspection_screen.close()
	bag.remove(bag.find(InventoryItem.Kind.TOOL, &"jack"))
	car.jack_up(1, true)
	car.condition.part(&"tire_fr").service_step = 2
	player.set_crouching(true)
	await look.call(Vector3(1.75, 0.03, -1.0), Vector3(0.68, 0.3, -1.2))
	await _shot("24d_guide_pads")
	player.set_crouching(false)
	car.condition.part(&"tire_fr").service_step = 0
	car.lower_jack(true)
	car.service.guide.stop()
	await look.call(Vector3(-1.6, 0.03, 0.2), Vector3(-0.2, 0.7, -0.2))
	bag.hold_by_id(InventoryItem.Kind.TOOL, &"socket_set")
	main.inspection_screen.show_car(car)
	main.inspection_screen.select_tab(1)
	main.inspection_screen.select(&"radiator")
	await _shot("25_inspection")
	main.inspection_screen.close()
	main.inventory_screen.show_storage()
	await _shot("26_storage")
	main.inventory_screen.close()


## Phase 4: places, screens and a customer's car.
func _economy_shots() -> void:
	var world := main.world
	var player := main.player
	var at := func(from: Vector3, target: Vector3) -> void:
		_camera.global_position = from
		_camera.look_at(target)
		_camera.make_current()
	at.call(Vector3(107, 4.5, 12), Vector3(88, 2, -16))
	await _shot("30_station")
	at.call(Vector3(306, 4, -90), Vector3(282, 2, -112))
	await _shot("31_highway_station")
	at.call(Vector3(-141, 3, 2), Vector3(-150, 1.6, -22))
	await _shot("32_shop_front")
	var station := world.stations[0]
	main.car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2.0), station.to_global(Vector3(-1.6, 0.02, 2.4))))
	player.place(station.to_global(Vector3(-3.6, 0.2, 1.1)), station.to_global(Vector3(-2.4, 1.2, 0)))
	player.camera.make_current()
	await get_tree().create_timer(0.6).timeout
	await _shot("33_pump")
	station.points[0].interacted.emit(player)
	var cap := main.car.service.fill_points[&"fuel"]
	var filler := main.car.to_local(cap.to_global(cap.focus))
	player.place(main.car.to_global(Vector3(signf(filler.x) * 1.7, 0.03, filler.z + 0.5)), cap.to_global(cap.focus))
	await get_tree().create_timer(0.6).timeout
	await _shot("34_filling")
	station.hang_up()
	player.place(world.shop.to_global(Vector3(0.8, 0.05, 2.6)), world.shop.to_global(Vector3(-0.3, 1.2, -4)))
	await get_tree().create_timer(0.6).timeout
	await _shot("35_shop_inside")
	player.inventory.add(InventoryItem.create(InventoryItem.Kind.PART, &"radiator"))
	main.shop_screen.show_shop()
	await _shot("36_shop_screen")
	main.shop_screen.close()
	main.car.teleport(world.garage.car_spot())
	player.place(world.garage.to_global(Vector3(-3.4, 0.05, -2.6)), world.garage.to_global(Vector3(-3.6, 1.6, -4.8)))
	await get_tree().create_timer(0.6).timeout
	await _shot("37_board")
	main.job_screen.show_board()
	await _shot("38_offers")
	main.job_screen.accept(main.jobs.offers[0])
	main.job_screen.show_board()
	await _shot("39_active_job")
	main.job_screen.close()
	at.call(Vector3(5, 4, 0), Vector3(3, 1, -20))
	await get_tree().create_timer(0.6).timeout
	await _shot("40_customer_car")


## Phase 5: the car models, the dealership and the new screens.
func _career_shots() -> void:
	var player := main.player
	var market := main.market
	var lot := main.world.dealership
	player.wallet.balance = 4000000
	main.career.xp = 1300.0
	main.career.stats[&"km"] = 42.0
	_camera.global_position = lot.to_global(Vector3(-16, 5.5, 31))
	_camera.look_at(lot.to_global(Vector3(0, 0.8, 6)))
	_camera.make_current()
	await _shot("50_dealership")
	player.place(lot.to_global(Vector3(-3, 0.05, 17)), lot.to_global(Vector3(-6, 1.1, 9)))
	player.camera.make_current()
	await get_tree().create_timer(0.6).timeout
	await _shot("50b_lot")
	player.place(lot.to_global(Vector3(-0.6, 0.05, 3.2)), lot.to_global(Vector3(0, 1.0, -2)))
	player.camera.make_current()
	await get_tree().create_timer(0.6).timeout
	await _shot("51_showroom")
	main.dealer_screen.show_dealer()
	await _shot("52_new_cars")
	main.dealer_screen.select_tab(1)
	await _shot("53_used_cars")
	main.dealer_screen.close()
	var spot := 0
	for id: StringName in [&"finch_900", &"bison_4x4", &"harrier_gt"]:
		var begin := Time.get_ticks_msec()
		var car := market.deliver(CarCatalog.new_config(id, CarCatalog.config(id).paint), Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-30 + spot * 12, 0.02, 2.2)))
		print("built %s in %d ms" % [id, Time.get_ticks_msec() - begin])
		spot += 1
		await get_tree().create_timer(0.7).timeout
		await _view("54_%s_front" % id, car, Vector3(-3.2, 1.5, -4.0), Vector3(0, 0.6, 0))
		await _view("55_%s_side" % id, car, Vector3(-5.2, 1.2, 0.2), Vector3(0, 0.65, 0))
		for panel: HingedPanel in car.model.panels.values():
			panel.set_open(true)
		await get_tree().create_timer(0.8).timeout
		await _view("56_%s_open" % id, car, Vector3(3.0, 1.9, 4.2), Vector3(0, 0.6, 0))
		await _view("57_%s_bay" % id, car, Vector3(-0.4, 1.75, -2.75), Vector3(0, 0.6, -1.25))
		for panel: HingedPanel in car.model.panels.values():
			panel.set_open(false)
		player.place(car.to_global(Vector3(-1.5, 0.05, 0)), car.global_position)
		await get_tree().create_timer(0.2).timeout
		player.enter_vehicle(car)
		await get_tree().create_timer(1.6).timeout
		(car.get_node("CameraRig") as VehicleCameraRig).camera.make_current()
		await _shot("58_%s_cockpit" % id)
		player.exit_vehicle()
		await get_tree().create_timer(1.6).timeout
	var garage := main.world.garage
	for vehicle in market.cars:
		if garage.is_inside(vehicle.global_position):
			main.upgrade_screen.show_car(vehicle)
	await _shot("59_upgrades")
	main.upgrade_screen.close()
	main.career_screen.show_career()
	await _shot("60_career")
	main.career_screen.select_tab(1)
	await _shot("61_achievements")
	main.career_screen.select_tab(2)
	await _shot("62_my_cars")
	main.career_screen.close()


## Phase 6: streets, light and weather.
func _fixed(from: Vector3, target: Vector3) -> void:
	_camera.global_position = from
	_camera.look_at(target)
	_camera.make_current()


## The photographed models from close by: garage, street, and the tools in both perspectives.
func _prop_shots() -> void:
	main.world.climate.automatic = false
	Settings.traffic = 0.0
	Settings.commit()
	var garage: Node3D = main.world.garage
	var car: Vehicle = main.car
	car.global_position += Vector3(0, 0, 40)
	for data: Array in [["k_bench", Vector3(-3.4, 1.65, -2.3), Vector3(-3.6, 1.1, -4.8)], ["l_board", Vector3(0.4, 1.7, -3.0), Vector3(0.3, 1.75, -4.8)],
			["m_back", Vector3(2.2, 1.6, -1.2), Vector3(3.6, 1.0, -4.8)], ["n_right", Vector3(2.4, 1.6, 0.6), Vector3(5.6, 0.7, 0.4)], ["o_right", Vector3(2.2, 1.6, 1.6), Vector3(5.5, 0.6, 3.6)], ["o_corner", Vector3(-2.6, 1.6, 1.4), Vector3(-5.0, 0.6, 4.6)]]:
		main.player.place(garage.to_global(Vector3(-2, 0.05, 3)), garage.global_position)
		_fixed(garage.to_global(data[1]), garage.to_global(data[2]))
		await _pause(0.4)
		await _shot(data[0])
	for data: Array in [["p_bin", Vector3(-41.0, 1.6, 4.6), Vector3(-44.0, 0.5, 7.3)], ["q_hydrant", Vector3(13, 1.4, 4.9), Vector3(14, 0.4, 7.1)],
			["r_barrier", Vector3(150, 1.7, 142), Vector3(160, 0.4, 149)], ["s_fence", Vector3(12, 1.7, -14), Vector3(18, 0.9, -21.6)]]:
		main.player.place(data[1] - Vector3(4, 1.6, 0), data[2])
		_fixed(data[1], data[2])
		await _pause(0.6)
		await _shot(data[0])
	var bag := main.player.inventory
	for third: bool in [false, true]:
		Settings.third_person = third
		main.player.place(Vector3(-60, 0.05, 1), Vector3(-70, 1.2, 1))
		main.player.camera.make_current()
		for data: Array in [[InventoryItem.Kind.TOOL, &"screwdriver"], [InventoryItem.Kind.TOOL, &"wrench"], [InventoryItem.Kind.TOOL, &"socket_set"], [InventoryItem.Kind.TOOL, &"multimeter"], [InventoryItem.Kind.FLUID, &"fuel"]]:
			var item := InventoryItem.create(data[0], data[1])
			bag.add(item)
			bag.hold(item)
			if third:
				_camera.global_position = main.player.global_position + Vector3(-1.5, 1.2, -0.9)
				_camera.look_at(main.player.global_position + Vector3(0, 0.95, 0))
				_camera.make_current()
			await _pause(0.6)
			await _snap("%s_%s" % ["u" if third else "t", data[1]])


## Buildings from outside and inside, people and plants from close by.
func _place_shots() -> void:
	main.world.climate.automatic = false
	for data: Array in [["a_garage", Vector3(7, 1.7, -7), Vector3(0, 1.5, -18)], ["b_garage", Vector3(4.8, 1.7, -17.9), Vector3(-3, 1.0, -26)], ["c_garage", Vector3(-4.8, 1.7, -18.2), Vector3(5, 1.0, -23)],
			["d_shop", Vector3(-150, 1.65, -19.4), Vector3(-150, 1.2, -25)], ["e_dealer", Vector3(-70, 1.65, -24), Vector3(-76, 1.4, -31)], ["f_station", Vector3(98, 1.7, -6), Vector3(88, 1.7, -17)],
			["g_tree", Vector3(-30, 1.7, 12), Vector3(-60, 2.5, 45)], ["h_field", Vector3(80, 1.7, 45), Vector3(100, 1.2, 90)]]:
		main.player.place(data[1] + (data[1] - data[2]).normalized() * Vector3(3, 0, 3) - Vector3(0, 1.6, 0), data[2])
		_fixed(data[1], data[2])
		await get_tree().create_timer(0.7).timeout
		await _shot(data[0])
	for i in 4:
		var rng := RandomNumberGenerator.new()
		rng.seed = [1, 2, 5, 8][i]
		var person := PersonModel.new()
		main.add_child(person)
		person.setup(rng)
		person.position = Vector3(-34 + i * 0.95, 0.02, 1)
		person.rotation.y = PI + 0.4 - i * 0.25
		person.move(0.0 if i == 3 else 1.35, 0.01)
		person.move(0.0 if i == 3 else 1.35, 0.3 + i * 0.25)
	_fixed(Vector3(-32.6, 1.5, 4.2), Vector3(-32.6, 0.95, 1))
	await _shot("i_people")
	_fixed(Vector3(-33.0, 1.65, 2.1), Vector3(-33.4, 1.55, 1))
	await _shot("j_faces")


## All four models from outside and inside.
func _car_shots() -> void:
	main.world.climate.automatic = false
	for i in CarCatalog.IDS.size():
		var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("--car="))
		if only and int(only[0].get_slice("=", 1)) != i:
			continue
		var id: StringName = CarCatalog.IDS[i]
		var car: Vehicle = main.car if id == main.car.config.id else CarCatalog.spawn(CarCatalog.new_config(id, [Color(0.5, 0.05, 0.04), Color(0.08, 0.2, 0.42), Color(0.12, 0.26, 0.16), Color(0.75, 0.42, 0.03)][i]))
		if car != main.car:
			main.add_child(car)
			car.add_to_group(&"vehicles")
			await get_tree().physics_frame
		car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-30 - 9 * i, 0.02, 2.2)))
		car.condition.restore_new()
		await get_tree().create_timer(0.4).timeout
		await _view("a%d_front" % i, car, Vector3(-3.0, 1.35, -3.9), Vector3(0, 0.55, -0.2))
		await _view("b%d_rear" % i, car, Vector3(3.0, 1.5, 3.9), Vector3(0, 0.55, 0.2))
		await _view("c%d_side" % i, car, Vector3(-4.9, 1.1, 0.1), Vector3(0, 0.62, 0))
		await _view("d%d_lamp" % i, car, Vector3(-1.5, 0.9, -2.9), Vector3(-0.4, 0.6, -1.6))
		await _view("e%d_wheel" % i, car, Vector3(-1.9, 0.6, -1.7), Vector3(-0.6, 0.4, -1.2))
		await _view("f%d_seat" % i, car, car.model.eye.origin, car.model.eye * Vector3(0.12, -0.3, -1.0))
		for panel: HingedPanel in car.model.panels.values():
			panel.set_open(true)
		await get_tree().create_timer(0.8).timeout
		await _view("g%d_bay" % i, car, Vector3(-0.4, 1.75, -2.75), Vector3(0, 0.6, -1.25))
		await _view("h%d_open" % i, car, Vector3(3.0, 1.9, 4.2), Vector3(0, 0.6, 0))


## Views of the city by day and night; `--only=name` takes the matching ones.
func _city_shots() -> void:
	var climate := main.world.climate
	climate.automatic = false
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=")
	var views := [
		["c01_broadway_east", Vector3(-20, 1.8, 1.5), Vector3(40, 6, 0), 10.0],
		["c02_crossing", Vector3(24, 2.2, 7.6), Vector3(56, 11, -9), 10.0],
		["c03_avenue_north", Vector3(38, 1.7, 30), Vector3(42, 16, -90), 10.0],
		["c04_midtown", Vector3(166, 1.7, -30), Vector3(171, 24, -150), 10.0],
		["c05_village", Vector3(-60, 1.7, 101), Vector3(-100, 3.5, 92), 10.0],
		["c06_stoops", Vector3(-88, 1.7, 98), Vector3(-93, 2.4, 88), 10.0],
		["c07_shops", Vector3(-100, 1.7, 1.5), Vector3(-112, 3.2, 12), 10.0],
		["c08_garage", Vector3(12, 1.8, 6), Vector3(-6, 3, -22), 10.0],
		["c09_park", Vector3(-120, 1.8, -70), Vector3(40, 30, -90), 10.0],
		["c10_highway", Vector3(303, 1.8, 40), Vector3(320, 14, -80), 10.0],
		["c11_bridge", Vector3(330, 3, 30), Vector3(560, 30, -46), 10.0],
		["c12_soho", Vector3(38, 1.7, 118), Vector3(52, 9, 80), 10.0],
		["c13_eighth", Vector3(-168, 1.7, 40), Vector3(-172, 6, 110), 10.0],
		["c14_air", Vector3(-230, 170, 260), Vector3(80, 10, -40), 10.0],
		["c15_air_close", Vector3(-40, 70, 60), Vector3(60, 25, -30), 10.0],
		["d01_subway", Vector3(-32, 1.75, 4.5), Vector3(-27, 1.2, 8.9), 10.0],
		["d02_cart", Vector3(-66, 1.75, 4.6), Vector3(-62, 1.2, 8.0), 10.0],
		["d03_pond", Vector3(-125, 2.6, -168), Vector3(-150, 0, -185), 10.0],
		["d04_roofs", Vector3(-10, 27, 30), Vector3(-60, 17, 18), 10.0],
		["d05_sheds", Vector3(-126, 1.7, 5.2), Vector3(-108, 2.4, 9.5), 10.0],
		["c16_dusk", Vector3(-20, 1.8, 1.5), Vector3(40, 6, 0), 18.3],
		["c17_night_crossing", Vector3(24, 2.2, 7.6), Vector3(56, 11, -9), 22.5],
		["c18_night_avenue", Vector3(38, 1.7, 30), Vector3(42, 16, -90), 22.5],
		["c19_night_air", Vector3(-230, 170, 260), Vector3(80, 10, -40), 22.5],
		["c20_night_shops", Vector3(-100, 1.7, 1.5), Vector3(-112, 3.2, 12), 22.5]]
	for view: Array in views:
		if only != "" and not RegEx.create_from_string(only).search(view[0]):
			continue
		if climate.hours != view[3]:
			climate.set_hours(view[3])
			await get_tree().create_timer(1.5).timeout
		var back: Vector3 = (view[1] - view[2]) * Vector3(1, 0, 1)
		main.player.place(view[1] * Vector3(1, 0, 1) + back.normalized() * 4.0 + Vector3(0, 0.3, 0), view[2])
		main.traffic.populate()
		main.people.populate()
		await get_tree().create_timer(1.0).timeout
		await _look(view[0], view[1], view[2])
	if only != "" and "cab" not in only:
		return
	climate.set_hours(10.0)
	for car in main.traffic.active():
		if car.is_cab:
			main.player.place(car.to_global(Vector3(-3.4, 0.3, 4.0)), car.global_position)
			_camera.global_position = car.to_global(Vector3(-2.9, 1.5, -4.6))
			_camera.look_at(car.to_global(Vector3(0, 0.7, 0)))
			_camera.make_current()
			car.set_physics_process(false)
			await _shot("e01_cab")
			break


## Speed bumps, potholes, grates and their steam from near and far.
func _hazard_shots() -> void:
	var hazards := main.world.hazards
	var climate := main.world.climate
	main.hud.visible = false
	climate.automatic = false
	climate.clock_running = false
	climate.set_weather(Climate.Weather.CLEAR, true)
	climate.set_hours(10.0)
	var at := func(p: Vector2, along: Vector2, back: float, side: float, high: float) -> Vector3:
		var q := p - along * back + Vector2(-along.y, along.x) * side
		return Vector3(q.x, high, q.y)
	var bump := hazards.relief.bumps[1]
	var bump_at := Vector3(bump.at.x, 0, bump.at.y)
	main.player.place(at.call(bump.at, bump.along, -14.0, 6.0, 0.3), bump_at)
	await _look("bump_driver", at.call(bump.at, bump.along, 9.0, 1.9, 1.3), bump_at + Vector3(0, 0.3, 0))
	await _look("bump_near", at.call(bump.at, bump.along, 1.9, 2.6, 0.9), at.call(bump.at, bump.along, 0.0, 1.2, 0.0))
	var holes := hazards.relief.holes.duplicate()
	holes.sort_custom(func(a: RoadRelief.Hole, b: RoadRelief.Hole) -> bool: return a.half.x * a.depth > b.half.x * b.depth)
	var dry: RoadRelief.Hole = holes.filter(func(one: RoadRelief.Hole) -> bool: return one.water == 0.0)[0]
	var wet: RoadRelief.Hole = holes.filter(func(one: RoadRelief.Hole) -> bool: return one.water > 0.5)[0]
	for data: Array in [["dry", dry], ["wet", wet]]:
		var p: Vector2 = data[1].at
		main.player.place(Vector3(p.x + 9.0, 0.3, p.y + 9.0), Vector3(p.x, 0, p.y))
		await _look("hole_%s_top" % data[0], Vector3(p.x + 0.3, 1.7, p.y + 0.9), Vector3(p.x, 0, p.y))
		await _look("hole_%s_low" % data[0], Vector3(p.x + 1.7, 0.75, p.y + 1.3), Vector3(p.x, 0, p.y))
		await _look("hole_%s_far" % data[0], Vector3(p.x + 6.0, 1.4, p.y + 5.0), Vector3(p.x, 0, p.y))
	for kind in 3:
		var some: Array = hazards.grates.filter(func(one: RoadHazards.Grate) -> bool: return one.kind == kind and one.steaming)
		if some.is_empty():
			continue
		var grate: RoadHazards.Grate = some[0]
		var name_of: String = RoadHazards.Kind.keys()[kind].to_lower()
		var spot := Vector3(grate.at.x, 0, grate.at.y)
		main.player.place(spot + Vector3(9, 0.3, 9), spot)
		_camera.global_position = spot + Vector3(4.2, 1.6, 3.4)
		_camera.look_at(spot + Vector3(0, 0.9, 0))
		await _pause(4.0)
		await _look("steam_" + name_of, spot + Vector3(4.2, 1.6, 3.4), spot + Vector3(0, 0.9, 0))
		var bare: RoadHazards.Grate = hazards.grates.filter(func(one: RoadHazards.Grate) -> bool: return one.kind == kind and not one.steaming)[0]
		spot = Vector3(bare.at.x, 0, bare.at.y)
		main.player.place(spot + Vector3(9, 0.3, 9), spot)
		await _look("grate_" + name_of, spot + Vector3(0.35, 1.15, 0.75), spot)
	climate.set_weather(Climate.Weather.RAIN, true)
	SurfaceMap.wetness = 0.8
	var pool := wet.at
	main.player.place(Vector3(pool.x + 9.0, 0.3, pool.y + 9.0), Vector3(pool.x, 0, pool.y))
	await _look("hole_rain", Vector3(pool.x + 2.2, 1.3, pool.y + 1.8), Vector3(pool.x, 0, pool.y))
	climate.set_weather(Climate.Weather.CLEAR, true)
	SurfaceMap.wetness = 0.0
	climate.set_hours(18.0)
	var evening := hazards.plumes[0].global_position
	main.player.place(evening + Vector3(9, 0.3, 9), evening)
	_camera.global_position = evening + Vector3(6, 1.6, 2)
	_camera.look_at(evening + Vector3(0, 1.0, 0))
	await _pause(4.0)
	await _look("steam_evening", evening + Vector3(6, 1.6, 2), evening + Vector3(0, 1.0, 0))


func _town_shots() -> void:
	var climate := main.world.climate
	climate.automatic = false
	var car := main.car
	var rig: VehicleCameraRig = car.get_node("CameraRig")
	car.condition.restore_new()
	main.player.place(Vector3(24, 0.2, 9.5), Vector3(40, 1, 0))
	main.traffic.populate()
	main.people.populate()
	await get_tree().create_timer(9.0).timeout
	await _look("40_crossing", Vector3(20, 3.2, 9.5), Vector3(42, 0.8, -2))
	await _look("41_street", Vector3(-6, 1.7, 5.6), Vector3(-60, 1.2, -2))
	await _look("42_houses", Vector3(-150, 2.2, -4), Vector3(-165, 1.5, -21))
	var near: TrafficCar = null
	for one in main.traffic.active():
		if near == null or one.global_position.distance_to(main.player.global_position) < near.global_position.distance_to(main.player.global_position):
			near = one
	_camera.global_position = near.to_global(Vector3(-2.6, 1.4, -4.2))
	_camera.look_at(near.to_global(Vector3(0, 0.6, 0)))
	_camera.make_current()
	near.set_physics_process(false)
	await _shot("43_traffic_car")
	_camera.global_position = near.to_global(Vector3(0, 2.6, -3.4))
	_camera.look_at(near.to_global(Vector3(0, 0.8, -0.6)))
	await _shot("43b_traffic_car")
	near.set_physics_process(true)
	var person: Pedestrian = main.people.walkers.filter(func(one: Pedestrian) -> bool: return one.visible)[0]
	person.set_physics_process(false)
	_camera.global_position = person.to_global(Vector3(-1.3, 1.5, -2.2))
	_camera.look_at(person.to_global(Vector3(0, 0.95, 0)))
	await _shot("44_person")
	person.set_physics_process(true)
	await _look("45_shop_clerk", Vector3(World.SHOP_X - 1.6, 1.7, -20.5), Vector3(World.SHOP_X + 0.9, 1.1, -24.5))
	await _look("46_highway_sign", Vector3(-262, 1.6, 1.5), Vector3(-245, 1.8, 7))
	await _look("47_bend", Vector3(190, 1.5, 217), Vector3(270, 1.0, 200))
	await _look("48_dealer", Vector3(World.DEALER_X + 10, 2.0, -4), Vector3(World.DEALER_X, 1.0, -22))
	await _look("49_dealer_clerk", Vector3(World.DEALER_X + 2, 1.6, -21.5), Vector3(World.DEALER_X, 1.1, -29))
	climate.set_hours(18.0)
	await get_tree().create_timer(0.7).timeout
	await _look("50_dusk", Vector3(-6, 1.7, 5.6), Vector3(-60, 3.2, -2))
	climate.set_hours(22.5)
	await get_tree().create_timer(3.0).timeout
	await _look("51_night", Vector3(20, 3.2, 9.5), Vector3(42, 0.8, -2))
	await _look("52_night_street", Vector3(-120, 1.7, 5.6), Vector3(-160, 1.6, -8))
	climate.set_weather(Climate.Weather.RAIN, true)
	climate.set_hours(10.0)
	await get_tree().create_timer(2.5).timeout
	await _look("53_rain", Vector3(20, 2.2, 9.5), Vector3(42, 0.8, -2))
	car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-40, 0.02, 2.2)))
	main.player.place(car.to_global(Vector3(-1.5, 0.05, 0)), car.global_position)
	await get_tree().create_timer(0.3).timeout
	main.player.enter_vehicle(car)
	await get_tree().create_timer(1.6).timeout
	car.engine.start()
	await get_tree().create_timer(2.0).timeout
	rig.camera.make_current()
	await _shot("54_rain_cockpit")
	climate.set_weather(Climate.Weather.CLEAR, true)
	car.windshield_rain = 0.0
	SurfaceMap.wetness = 0.0
	await get_tree().create_timer(0.8).timeout
	await _shot("55_mirrors")
	Settings.live_mirrors = false
	await get_tree().create_timer(0.3).timeout
	await _shot("56_no_mirrors")
	climate.set_weather(Climate.Weather.FOG, true)
	climate.set_hours(6.6)
	await get_tree().create_timer(0.8).timeout
	await _look("57_fog", Vector3(-6, 1.7, 5.6), Vector3(-60, 1.2, -2))
	climate.set_weather(Climate.Weather.CLEAR, true)
	climate.set_hours(10.0)
	for id: StringName in car.model.dent_nodes:
		car.condition.part(id).add_damage(65.0)
	await get_tree().create_timer(0.8).timeout
	await _view("58_dents", car, Vector3(-3.2, 1.5, -4.0), Vector3(0, 0.6, 0))


func _look(shot_name: String, from: Vector3, target: Vector3) -> void:
	_camera.global_position = from
	_camera.look_at(target)
	_camera.make_current()
	await _shot(shot_name)


func _view(shot_name: String, car: Vehicle, from: Vector3, target: Vector3) -> void:
	_camera.global_position = car.to_global(from)
	_camera.look_at(car.to_global(target))
	_camera.make_current()
	await _shot(shot_name)


func _shot(shot_name: String) -> void:
	for i in 10:
		await get_tree().process_frame
	var begin := Time.get_ticks_usec()
	for i in 40:
		await get_tree().process_frame
	var fps := 40.0e6 / (Time.get_ticks_usec() - begin)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_out.path_join(shot_name + ".jpg"), 0.88)
	print("%s  %d fps  %d draw calls" % [shot_name, fps, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])


func _press(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _pause(time: float) -> void:
	await get_tree().create_timer(time).timeout


## The player's character in both perspectives: moving, working on the car, getting in.
func _character_shots(car: Vehicle) -> void:
	var player := main.player
	var bag := player.inventory
	main.world.climate.automatic = false
	Settings.traffic = 0.0  # nobody may run into the car
	Settings.commit()
	await _pause(0.5)
	bag.items.clear()
	bag.held = null
	for id: StringName in ItemCatalog.TOOLS:
		bag.add(InventoryItem.create(InventoryItem.Kind.TOOL, id))
	# On the street
	Settings.third_person = true
	var street := Vector3(-60, 0.05, 1)
	player.place(street, street + Vector3(-10, 0.6, -1))
	await _pause(0.6)
	player.camera.make_current()
	await _shot("70_third_idle")
	for data: Array in [["71_walk", [KEY_W]], ["72_run", [KEY_SHIFT, KEY_W]], ["72b_run_to_camera", [KEY_SHIFT, KEY_S]]]:
		for code: Key in data[1]:
			_press(code, true)
		await _pause(0.9)
		await _snap(data[0])
		for code: Key in data[1]:
			_press(code, false)
		await _pause(0.4)
	player.set_crouching(true)
	await _pause(0.6)
	await _snap("73_crouch")
	player.set_crouching(false)
	await _pause(0.4)
	_press(KEY_SPACE, true)
	await _pause(0.3)
	await _snap("74_jump")
	_press(KEY_SPACE, false)
	await _pause(0.8)
	# Carrying
	for data: Array in [["74b_wrench", InventoryItem.Kind.TOOL, &"wrench"], ["74c_can", InventoryItem.Kind.FLUID, &"oil_5w30"], ["74d_tire", InventoryItem.Kind.PART, &"tire_fl"], ["74e_box", InventoryItem.Kind.PART, &"alternator"], ["74f_meter", InventoryItem.Kind.TOOL, &"multimeter"]]:
		var item := InventoryItem.create(data[1], data[2])
		bag.add(item)
		bag.hold(item)
		Settings.third_person = false
		player.camera.make_current()
		player.place(street, street + Vector3(-10, 1.2, -1))
		await _pause(0.5)
		await _snap(data[0] + "_c")
		_camera.global_position = street + Vector3(-1.9, 1.5, 1.2)
		_camera.look_at(street + Vector3(0, 0.95, 0))
		_camera.make_current()
		Settings.third_person = true
		await _pause(0.4)
		await _snap(data[0] + "_b")
		bag.remove(item)
	player.camera.make_current()
	# At the car, each scene in third person and through the eyes
	player.place(street + Vector3(12, 0, 0), street)  # out of the way of the car
	await _pause(0.2)
	car.teleport(Transform3D(Basis(Vector3.UP, 0.4), Vector3(-60, 0.02, 0)))
	await _pause(0.6)
	var service := car.service
	var hood := car.model.panels[&"hood"]
	var door := car.model.panels[&"passenger_door"]
	var lid: Interactable = hood.find_children("*", "Interactable", true, false)[0]
	var handle: Interactable = door.find_children("*", "Interactable", true, false)[0]
	await _work_shot("75_door", car, Vector3(1.75, 0, 0.35), handle, 0.32, null)
	door.set_open(false)
	await _work_shot("76_hood", car, Vector3(0.1, 0, -2.6), lid, 0.4, null)
	hood.set_open(true)
	await _pause(0.7)
	await _work_shot("77_oil_check", car, Vector3(0.1, 0, -2.5), service.dipstick, 1.0, null)
	await _work_shot("78_battery_wrench", car, Vector3(0.45, 0, -2.45), service.part_points[&"battery"], 0.9, bag.find(InventoryItem.Kind.TOOL, &"wrench"))
	var oil := InventoryItem.create(InventoryItem.Kind.FLUID, &"oil_10w40")
	bag.add(oil)
	car.condition.fluid(&"engine_oil").level = 0.5
	await _work_shot("79_oil_pour", car, Vector3(-0.2, 0, -2.4), service.fill_points[&"engine_oil"], 0.8, oil)
	var battery := InventoryItem.create(InventoryItem.Kind.PART, &"battery")
	bag.add(battery)
	car.condition.part(&"battery").service_step = ServiceCatalog.removal(&"battery").size()
	await _work_shot("80_battery_fit", car, Vector3(0.45, 0, -2.45), service.part_points[&"battery"], 0.5, battery)
	car.condition.part(&"battery").service_step = 0
	hood.set_open(false)
	car.condition.fluid(&"fuel").level = 5.0
	var fuel := InventoryItem.create(InventoryItem.Kind.FLUID, ItemCatalog.NOZZLE)
	bag.add(fuel)
	var cap := service.fill_points[&"fuel"]
	var filler := car.to_local(cap.to_global(cap.focus))
	await _work_shot("81_refuel", car, Vector3(signf(filler.x) * 1.6, 0, filler.z + 0.2), cap, 0.8, fuel)
	bag.remove(bag.find(InventoryItem.Kind.TOOL, &"jack"))
	car.jack_up(0)
	await _pause(1.0)
	await _work_shot("82_tire_iron", car, Vector3(-1.75, 0, -1.2), service.part_points[&"tire_fl"], 0.7, bag.find(InventoryItem.Kind.TOOL, &"tire_iron"))
	var tire := InventoryItem.create(InventoryItem.Kind.PART, &"tire_fl")
	bag.add(tire)
	car.condition.part(&"tire_fl").service_step = ServiceCatalog.removal(&"tire_fl").size()
	await _work_shot("83_tire_fit", car, Vector3(-1.75, 0, -1.2), service.part_points[&"tire_fl"], 0.5, tire)
	await _work_shot("84_brake_wrench", car, Vector3(-1.6, 0, -1.2), service.part_points[&"suspension_fl"], 0.7, bag.find(InventoryItem.Kind.TOOL, &"wrench"))
	car.condition.part(&"tire_fl").service_step = 0
	car.lower_jack(true)
	# Getting in, watched from outside
	bag.hold(null)
	Settings.third_person = true
	player.place(car.to_global(Vector3(-1.7, 0.05, 0.4)), car.global_position + Vector3.UP * 0.8)
	await _pause(0.5)
	_camera.global_position = car.to_global(Vector3(-3.0, 1.7, -2.2))
	_camera.look_at(car.to_global(Vector3(-0.7, 0.8, 0.1)))
	_camera.make_current()
	_press(KEY_F, true)
	for i in 5:
		await _pause(0.17)
		await _snap("85_enter_%d" % i)
	_press(KEY_F, false)
	await _pause(0.8)
	_camera.make_current()
	await _shot("86_seated")
	var rig: VehicleCameraRig = car.get_node("CameraRig")
	rig.mode = VehicleCameraRig.Mode.COCKPIT
	rig.camera.make_current()
	await _pause(0.2)
	await _shot("87_cockpit")
	_press(KEY_A, true)
	await _pause(0.5)
	await _snap("88_cockpit_steering")
	_press(KEY_A, false)
	_camera.make_current()
	_press(KEY_F, true)
	await _pause(0.3)
	await _snap("89_exit")
	_press(KEY_F, false)


## The house models of the town by day and by night.
func _house_shots() -> void:
	main.world.climate.automatic = false
	Settings.traffic = 0.0
	Settings.commit()
	var houses := get_tree().get_nodes_in_group(&"houses")
	houses.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(Vector3(-165, 0, -21)) < b.global_position.distance_to(Vector3(-165, 0, -21)))
	var place := (houses[0] as Node3D).global_transform
	for data: Array in [["90_front", Vector3(-3.5, 1.7, 19), Vector3(0, 3.0, 0)], ["91_corner", Vector3(14, 3.0, 17), Vector3(0, 2.8, 0)], ["92_porch", Vector3(-3.4, 1.65, 11.0), Vector3(0.3, 1.9, 5)],
			["93_garage", Vector3(5.2, 1.6, 12.5), Vector3(3.6, 2.8, 2)], ["94_back", Vector3(-11, 4, -16), Vector3(0, 3, 0)], ["95_above", Vector3(13, 13, 17), Vector3(0, 3, 0)], ["96_window", Vector3(-5.6, 1.7, 9.2), Vector3(-4.0, 2.0, 5)]]:
		await _look(data[0], place * (data[1] as Vector3), place * (data[2] as Vector3))
	await _look("97_street", Vector3(-150, 2.0, 4.5), Vector3(-215, 3.0, -8))
	main.world.climate.hours = 21.5
	await _pause(1.0)
	await _look("98_night", place * Vector3(-5, 1.7, 18), place * Vector3(0, 2.8, 0))
	await _look("99_night_street", Vector3(-150, 2.0, 4.5), Vector3(-215, 3.0, -8))


## What the character costs per frame, on foot in both perspectives. Every setting is
## measured several times in turn, so that warming up does not favour one of them.
func _character_cost() -> void:
	var player := main.player
	Settings.traffic = 0.0
	Settings.commit()
	await _pause(1.0)
	player.place(Vector3(-60, 0.05, 1), Vector3(-100, 1.4, 1))
	player.inventory.add(InventoryItem.create(InventoryItem.Kind.TOOL, &"wrench"))
	player.inventory.hold(player.inventory.items[-1])
	print("arms %d triangles" % player.arms.triangles)
	var best := {}
	for turn in 5:
		for setting: String in ["nobody", "first person", "third person"]:
			Settings.third_person = setting == "third person"
			player.set_process(true)
			for i in 20:
				await get_tree().process_frame
			player.set_process(setting != "nobody")
			player.body.visible = setting != "nobody"
			player.arms.visible = setting == "first person"
			player.hands.visible = setting != "nobody"
			player.animation.tree.active = setting != "nobody"
			for i in 10:
				await get_tree().process_frame
			var begin := Time.get_ticks_usec()
			for i in 90:
				await get_tree().process_frame
			best[setting] = minf(best.get(setting, INF), (Time.get_ticks_usec() - begin) / 90.0e3)
	# The same at the wheel, where the mirrors are drawn as well
	var car := main.car
	Settings.third_person = false
	player.place(car.to_global(Vector3(-1.6, 0.05, 0)), car.global_position)
	await _pause(0.3)
	player.enter_vehicle(car)
	await _pause(2.5)
	for turn in 5:
		for setting: String in ["cockpit, nobody", "cockpit, driver"]:
			var shown := setting.ends_with("driver")
			player.set_process(true)
			for i in 10:
				await get_tree().process_frame
			player.set_process(shown)
			player.body.visible = shown
			player.arms.visible = shown
			player.animation.tree.active = shown
			for i in 10:
				await get_tree().process_frame
			var begin := Time.get_ticks_usec()
			for i in 90:
				await get_tree().process_frame
			best[setting] = minf(best.get(setting, INF), (Time.get_ticks_usec() - begin) / 90.0e3)
	for setting: String in best:
		print("%s: %.2f ms per frame" % [setting, best[setting]])


## Catches a moment without waiting to measure the frame rate.
func _snap(shot_name: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_out.path_join(shot_name + ".jpg"), 0.88)


## One interaction in progress, first over the shoulder and from the side, then through the eyes.
func _work_shot(title: String, car: Vehicle, from: Vector3, target: Interactable, after: float, item: InventoryItem) -> void:
	var player := main.player
	player.inventory.hold(item)
	var low := target.to_global(target.focus).y < ActionCatalog.LOW
	player.set_crouching(low)
	for third: bool in [true, false]:
		Settings.third_person = third
		player.camera.make_current()
		player.place(car.rest_transform() * (from + Vector3(0, 0.05, 0)), target.to_global(target.focus))
		await _pause(0.6)
		if third:  # the crosshair is beside the head, so aim again from there
			for i in 4:
				player.view.look_at_point(target.to_global(target.focus) - player.view.aim().origin)
				await get_tree().process_frame
				await get_tree().process_frame
		await _pause(0.1)
		if player.interactor.current != target:
			print("  %s (%s) is not under the crosshair" % [title, "third" if third else "first"])
		_press(KEY_E, true)
		await _pause(after)
		await _snap(title + ("_a" if third else "_c"))
		if third:
			var at := target.to_global(target.focus)
			var body := player.global_position
			var middle := (at + body) * 0.5
			var side := (at - body).cross(Vector3.UP).normalized()
			_camera.global_position = Vector3(middle.x, body.y + (0.9 if low else 1.4), middle.z) + side * 1.9 - (at - body).normalized() * 0.2
			_camera.look_at(Vector3(middle.x, body.y + (0.45 if low else 1.0), middle.z))
			_camera.make_current()
			await _snap(title + "_b")
		_press(KEY_E, false)
		await _pause(0.9)
		if target.get_parent() is HingedPanel:
			(target.get_parent() as HingedPanel).set_open(false)
			await _pause(0.6)


func _tap_pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await _pause(0.1)


## Menus and hints as they look with a gamepad.
func _control_shots() -> void:
	var board := main.world.garage.job_board
	main.player.place(main.world.garage.to_global(Vector3(-3.5, 0.05, -2.9)), board.to_global(board.focus))
	main.player.view.camera.make_current()
	await _pause(0.5)
	await _shot("80_hints_keyboard")
	await _tap_pad(JOY_BUTTON_B)
	await _tap_pad(JOY_BUTTON_B)
	await _shot("81_hints_gamepad")
	await _tap_pad(JOY_BUTTON_START)
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	await _shot("82_pause_menu")
	await _tap_pad(JOY_BUTTON_A)
	for i in 8:
		await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	await _shot("83_controls")
	main.pause_menu.controls.wait_for("jump", GameInput.Slot.PAD)
	await _shot("84_waiting")
	await _tap_pad(JOY_BUTTON_X)
	await _shot("85_swapped")
	GameInput.reset()
	await _tap_pad(JOY_BUTTON_B)
	await _tap_pad(JOY_BUTTON_B)
	main.shop_screen.show_shop()
	await _pause(0.2)
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	await _shot("86_shop")
	await _tap_pad(JOY_BUTTON_B)


## Times every frame of a fast drive, new land and places included.
func _horizon_drive(car: Vehicle) -> void:
	var road := main.horizons
	main.world.climate.automatic = false
	road._prepare(4711)
	road.enter(null)
	car.move_to(Transform3D(Basis.IDENTITY, road.at(20.0, 2.0, 0.05)))
	road.release(car)
	main.player.place(car.to_global(Vector3(-1.6, 0.1, 0)), car.global_position)
	await get_tree().create_timer(0.5).timeout
	main.player.enter_vehicle(car)
	await get_tree().create_timer(2.5).timeout
	print("driving %s, car at %.0f m, camera %s" % [main.player.state, road.along(car.global_position), get_viewport().get_camera_3d().get_path()])
	var times := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	var end := last + 40_000_000
	var part := PackedFloat32Array()
	var next := 0.0
	car.parking_brake = false
	car.carry_over(car.global_transform, 33.0)
	get_tree().physics_frame.connect(func() -> void:
		var s := road.along(car.global_position)
		car.global_transform = Transform3D(Basis(Vector3.UP, road.map.heading(s)), Vector3(DesertMap.MIDDLE + road.map.road_x(s) + 2.0, car.global_position.y, car.global_position.z))
		car.linear_velocity = -car.global_basis.z * 33.0 + Vector3.UP * minf(car.linear_velocity.y, 0.0)
		car._last_velocity = car.linear_velocity)
	while last < end:
		var s := road.along(car.global_position)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		part.append(times[-1])
		road.needs.values[&"health"] = 100.0
		if s > next:
			part.sort()
			print("  at %4.0f m: %.1f ms median, %.1f longest, %d draws, %d k triangles, script %.1f, places %s" % [s, part[part.size() / 2], part[-1], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, road.places.values().map(func(p: RoadPlace) -> String: return p.name)])
			part.clear()
			next = s + 100.0
		if times[-1] > 45.0:
			print("  %.0f ms at %.0f m, script %.1f ms, physics %.1f ms, %d chunks" % [times[-1], s, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, road.chunks.size()])
		last = now
	times.sort()
	print("drive: %.2f ms median, %.2f ms 99 %%, %.2f ms longest, %d frames, %.0f m" % [times[times.size() / 2], times[int(times.size() * 0.99)], times[-1], times.size(), road.distance()])


func _horizon_people(_car: Vehicle) -> void:
	var road := main.horizons
	var player := main.player
	var climate := main.world.climate
	climate.automatic = false
	Settings.third_person = false
	Settings.commit()
	climate.clock_running = false
	climate.set_hours(9.5)
	road._prepare(4711)
	road.enter(null)
	road.go_to(130.0)
	await get_tree().create_timer(0.5).timeout
	var place := road.places[0]
	for i in 2:
		road.zombies[i].appear(place, Vector3(-2 + i * 1.7, 0, 12))
		road.zombies[i].rotation.y = 3.3 + i * 0.5
		road.zombies[i].set_physics_process(false)
		road.zombies[i].model.move(2.0, 0.4)
		road.zombies[i].state = RoadZombie.State.CHASE if i == 0 else RoadZombie.State.IDLE
		road.zombies[i].shamble()
	player.place(place.to_global(Vector3(-1, 0.1, 15.5)), place.to_global(Vector3(-1, 1.2, 12)))
	for id: StringName in ItemCatalog.SUPPLIES:
		var item := InventoryItem.create(InventoryItem.Kind.SUPPLY, id)
		player.inventory.add(item)
		player.inventory.hold(item)
		await get_tree().create_timer(0.35).timeout
		await _shot("i_" + id)
	for id: StringName in [&"water", &"fuel"]:
		var item := InventoryItem.create(InventoryItem.Kind.FLUID, id)
		player.inventory.add(item)
		player.inventory.hold(item)
		await get_tree().create_timer(0.35).timeout
		await _shot("i_" + id)
	await _look("s_zombie", place.to_global(Vector3(0.2, 1.6, 13.4)), place.to_global(Vector3(-1.4, 1.1, 12)))
	climate.set_hours(23.8)
	road.saucer.come(player.global_position + Vector3(6, 17, 3))
	await get_tree().create_timer(3.0).timeout
	await _look("s_saucer", player.global_position + Vector3(14, 1.7, 22), player.global_position + Vector3(0, 8, 0))
	road.explode(place.to_global(Vector3(0, 0.2, 12)), 1.0, "")
	await get_tree().create_timer(0.12).timeout
	await _look("s_blast", place.to_global(Vector3(6, 2, 24)), place.to_global(Vector3(0, 1.5, 12)))


func _horizon_shots(car: Vehicle) -> void:
	var road := main.horizons
	var climate := main.world.climate
	climate.automatic = false
	climate.clock_running = false
	climate.set_weather(Climate.Weather.CLEAR, true)
	climate.set_hours(10.0)
	await _look("h00_city_tunnel", Vector3(34, 2.2, 372), Vector3(40, 3.0, 400))
	await _look("h01_city_spur", Vector3(33, 3.0, 212), Vector3(40, 1.0, 300))
	seed(5)
	road._prepare(4711)
	road.enter(null)
	car.move_to(Transform3D(Basis(Vector3.UP, 0.0), road.at(30.0, 2.0, 0.05)))
	road.release(car)
	await get_tree().create_timer(1.0).timeout
	await _look("h02_begin", road.at(52.0, -5.0, 1.8), road.at(10.0, 0.0, 2.0))
	await _look("h03_out", road.at(20.0, 0.0, 2.4), road.at(140.0, 0.0, 1.0))
	var seen := {}
	for i in 90:
		var spot := road.map.place(i)
		if seen.has(spot.kind):
			continue
		seen[spot.kind] = true
		road.go_to(spot.s)
		main.player.place(road.at(spot.s - 6.0, 0.0, 0.2), road.at(spot.s + 30.0, 0.0, 1.0))
		await get_tree().create_timer(0.5).timeout
		var place: RoadPlace = road.places[i]
		var back := 26.0 if spot.kind in [&"radio", &"water", &"motel", &"fuel", &"mines"] else 17.0
		await _look("p_%s" % spot.kind, place.to_global(Vector3(back * 0.5, 2.6, back)), place.to_global(Vector3(0, 1.6 if spot.kind != &"radio" else 12.0, 0)))
		if spot.kind in [&"home", &"motel", &"diner", &"garage"]:
			await _look("p_%s_in" % spot.kind, place.to_global(Vector3(-0.6, 1.7, 2.6) if spot.kind != &"motel" else Vector3(-7.6, 1.7, 2.7)), place.to_global(Vector3(1.4, 0.8, -3.0) if spot.kind != &"motel" else Vector3(-5.0, 0.8, -3)))
	road.go_to(5200.0)
	main.player.place(road.at(5200.0, 0.0, 0.2), road.at(5300.0, 0.0, 1.0))
	await get_tree().create_timer(0.5).timeout
	for data: Array in [["noon", 13.0, 0], ["dusk", 19.6, 0], ["night", 23.5, 0], ["dust", 14.0, 4], ["rain", 12.0, 2]]:
		climate.set_weather(data[2], true)
		climate.set_hours(data[1])
		await _look("w_%s" % data[0], road.at(5200.0, 1.0, 1.7), road.at(5290.0, 4.0, 3.0))
	climate.set_weather(Climate.Weather.CLEAR, true)
	climate.set_hours(9.0)
	await _look("w_side", road.at(5200.0, 40.0, 9.0), road.at(5260.0, 0.0, 2.0))
