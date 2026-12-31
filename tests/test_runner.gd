extends Node
## Plays the real game through key events and checks the outcome.
## Run one suite: godot --headless --fixed-fps 120 --path . res://tests/test_runner.tscn -- --suite=drive
## Run everything: tests/run_tests.ps1

const STRIP := Vector3(-240, 0.02, 0)  ## west end of Broadway
const EAST := -PI / 2.0

var main: Main
var car: Vehicle
var player: Player
var _failures := 0
var _checks := 0


func _ready() -> void:
	Settings.persist = false
	GameInput.reset()
	SaveGame.path = ""
	Settings.manual_transmission = false
	Settings.auto_clutch = true
	Settings.traffic = 0.0
	var suite := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--suite="):
			suite = arg.trim_prefix("--suite=")
	# "wheels+third" runs a suite in third person, "swap_bay@finch_900" with another car
	var full_name := suite
	Settings.third_person = suite.ends_with("+third")
	suite = suite.trim_suffix("+third")
	var model := StringName(suite.get_slice("@", 1)) if "@" in suite else &""
	suite = suite.get_slice("@", 0)
	if not has_method("suite_" + suite):
		push_error("Unknown suite '%s'" % suite)
		get_tree().quit(2)
		return
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	if model != &"":
		main._load_cars(model, {}, [])
	car = main.car
	player = main.player
	main.world.climate.automatic = false  # the weather only changes when a suite says so
	if suite != "start":
		renew()
	await seconds(1.0)
	await call("suite_" + suite)
	print("RESULT %s: %d checks, %d failed" % [full_name, _checks, _failures])
	get_tree().quit(1 if _failures else 0)


# --- Helpers ----------------------------------------------------------------

func check(ok: bool, text: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  %s  %s" % ["ok  " if ok else "FAIL", text])


func seconds(time: float) -> void:
	for i in ceili(time * 120.0):
		await get_tree().physics_frame


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func tap(code: Key) -> void:
	key(code, true)
	await seconds(0.05)
	key(code, false)
	await seconds(0.05)


func hold(code: Key, time: float) -> void:
	key(code, true)
	await seconds(time)
	key(code, false)


## Waits until the condition is true; returns the time taken or -1.
func until(condition: Callable, limit: float) -> float:
	for i in ceili(limit * 120.0):
		if condition.call():
			return i / 120.0
		await get_tree().physics_frame
	return -1.0


## Puts the car somewhere with the player at the wheel and the engine running.
func drive_from(at: Vector3, yaw: float, start := true) -> void:
	car.teleport(Transform3D(Basis(Vector3.UP, yaw), at))
	await seconds(0.3)
	if player.state == Player.State.ON_FOOT:
		player.place(car.to_global(Vector3(-1.5, 0.05, 0)), car.global_position)
		await seconds(0.1)
		await tap(KEY_F)
		await seconds(1.5)
	if start and not car.engine.is_running():
		await tap(KEY_E)
		await seconds(1.8)


func renew() -> void:
	car.condition.rng.seed = 1300  # repeatable crash damage and punctures
	car.condition.restore_new()
	PerformanceModel.apply(car)


## Gives the car a running start.
func launch(speed: float, gear: int) -> void:
	car.gearbox.select(gear)
	car.parking_brake = false
	car.linear_velocity = -car.global_basis.z * speed
	car._last_velocity = car.linear_velocity
	for wheel in car.wheels:
		wheel.omega = speed / wheel.radius


## Lets only the condition systems run for a while, with the car standing still.
func idle_systems(time: float) -> void:
	for i in ceili(time / VehicleCondition.STEP):
		car.condition.tick(car, VehicleCondition.STEP)
	await seconds(0.05)


func part(id: StringName) -> VehicleComponent:
	return car.condition.part(id)


func fluid(id: StringName) -> VehicleFluid:
	return car.condition.fluid(id)


func carry(kind: InventoryItem.Kind, id: StringName, in_hand := false) -> InventoryItem:
	var item := InventoryItem.create(kind, id)
	player.inventory.add(item)
	if in_hand:
		player.inventory.hold(item)
	return item


func all_tools() -> void:
	for id: StringName in ItemCatalog.TOOLS:
		if not player.inventory.has_tool(id):
			carry(InventoryItem.Kind.TOOL, id)


## Walks the player around the car, standing and crouching, until the crosshair finds the target.
func reach(target: Interactable, limit := 0.75) -> bool:
	var goal := target.to_global(target.focus)
	for crouch: bool in [false, true]:
		player.set_crouching(crouch)
		var spots: Array[Vector3] = []
		for side: float in [-1.0, 1.0]:
			for z: float in [-2.0, -1.2, -0.4, 0.4, 1.2, 2.0]:
				spots.append(Vector3(side * (0.8 + limit), 0.03, z))
		for x: float in [-0.5, 0.0, 0.5]:
			spots.append(Vector3(x, 0.03, -2.0 - limit))
			spots.append(Vector3(x, 0.03, 1.95 + limit))
		for i in spots.size():
			spots[i] = car.rest_transform() * spots[i]
		spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(goal) < b.distance_to(goal))
		for spot in spots:
			player.place(spot, goal)
			await seconds(0.35)
			await aim(goal)
			if player.interactor.current == target:
				return true
	return false


## Turns the view to a point. Over the shoulder that takes a few corrections.
func aim(goal: Vector3) -> void:
	player.place(player.global_position, goal)
	await seconds(0.05)
	for i in (6 if Settings.third_person else 0):
		player.view.look_at_point(goal - player.view.aim().origin)
		await seconds(0.05)


## Holds E until the current step is done.
func work(limit := 9.0) -> bool:
	key(KEY_E, true)
	await seconds(0.05)
	var started := player.interactor.is_working()
	await until(func() -> bool: return not player.interactor.is_working(), limit)
	key(KEY_E, false)
	await seconds(0.05)
	return started


## Does steps until the part is out, or fitted again.
func finish(id: StringName, fitted: bool) -> bool:
	for i in 8:
		var item := part(id)
		if (fitted and item.is_fitted()) or (not fitted and not item.is_installed()):
			return true
		if not await reach(car.service.part_points[id]):
			print("    %s cannot be reached at step %d, sees '%s'" % [id, item.service_step, player.interactor.current.prompt() if player.interactor.current else ""])
			return false
		if not await work():
			print("    %s blocked at step %d: %s" % [id, item.service_step, main.hud.prompt_text.replace("\n", " | ")])
			return false
	return false


func jack(corner: int) -> bool:
	if not await reach(car.service.jack_points[corner]):
		return false
	await work()
	await seconds(1.1)
	return car.is_lifted()


func unjack() -> bool:
	if not await reach(car.service.jack_handle):
		return false
	await work()
	await seconds(1.4)
	return car.jack_corner < 0


func kmh() -> float:
	return car.forward_speed() * 3.6


# --- Suites -----------------------------------------------------------------

func suite_world() -> void:
	var map := main.world.surfaces
	check(map.kind_at(Vector3(-100, 0, 0)) == SurfaceMap.Kind.ASPHALT, "Broadway is asphalt")
	check(map.kind_at(Vector3(300, 0, 100)) == SurfaceMap.Kind.ASPHALT, "east highway is asphalt")
	check(map.kind_at(Vector3(0, 0, -220)) == SurfaceMap.Kind.ASPHALT, "north highway is asphalt")
	check(map.kind_at(Vector3(-100, 0, -50)) == SurfaceMap.Kind.GRASS, "field is grass")
	check(map.kind_at(Vector3(170, 0, 100)) == SurfaceMap.Kind.CONCRETE, "proving ground is concrete")
	var gravel := 0
	for z in range(-150, -90):
		gravel += int(map.kind_at(Vector3(-130, 0, z)) == SurfaceMap.Kind.GRAVEL)
	check(gravel >= 5, "gravel track exists (%d m wide)" % gravel)
	for key_name: String in ["engine", "skid", "horn"]:
		var stream := SoundBank.engine(1.0) if key_name == "engine" else (SoundBank.skid() if key_name == "skid" else SoundBank.horn())
		var peak := 0
		for i in stream.data.size() / 2:
			peak = maxi(peak, absi(stream.data.decode_s16(i * 2)))
		check(peak > 5000, "%s sound is audible (peak %d)" % [key_name, peak])
	# Nothing solid may stand on a road
	var space := car.get_world_3d().direct_space_state
	var probe := BoxShape3D.new()
	probe.size = Vector3(5, 1.5, 5)
	var blocked := 0
	for x in range(-290, 291, 5):
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = probe
		query.transform.origin = Vector3(x, 1.2, 0)
		query.collision_mask = Layers.WORLD
		blocked += int(not space.intersect_shape(query, 1).is_empty())
	for z in range(-210, 211, 5):
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = probe
		query.transform.origin = Vector3(40, 1.2, z)
		query.collision_mask = Layers.WORLD
		blocked += int(not space.intersect_shape(query, 1).is_empty())
	check(blocked == 0, "roads are clear (%d obstructions)" % blocked)
	var upright := 0
	for cone in get_tree().get_nodes_in_group(&"cones"):
		upright += int((cone as Node3D).global_basis.y.y > 0.95)
	check(upright == 16, "all cones stand (%d of 16)" % upright)


func suite_player() -> void:
	check(player.is_on_floor(), "player stands on the floor")
	player.place(Vector3(-20, 0.05, 2), Vector3(-60, 1.6, 2))
	await seconds(0.2)
	var from := player.global_position
	await hold(KEY_W, 2.0)
	var walked := from.distance_to(player.global_position)
	check(walked > 4.0 and walked < 5.2, "walks forward %.1f m in 2 s" % walked)
	check(player.global_position.x < from.x, "W moves in the view direction")
	await seconds(0.5)
	from = player.global_position
	key(KEY_SHIFT, true)
	await hold(KEY_W, 2.0)
	key(KEY_SHIFT, false)
	var ran := from.distance_to(player.global_position)
	check(ran > walked * 1.7, "sprint is faster: %.1f m" % ran)
	await seconds(0.5)
	from = player.global_position
	await hold(KEY_D, 1.0)
	check(player.global_position.z < from.z - 1.5, "D strafes right")
	await seconds(0.5)
	var floor_y := player.global_position.y
	await tap(KEY_SPACE)
	await seconds(0.3)
	check(player.global_position.y > floor_y + 0.5, "jumps %.2f m" % (player.global_position.y - floor_y))
	await seconds(1.0)
	check(player.is_on_floor(), "lands again")
	# Garage back wall
	player.place(Vector3(-3, 0.05, -24), Vector3(-3, 1.6, -40))
	await hold(KEY_W, 2.5)
	check(player.global_position.z > -27.0, "walls stop the player (z %.2f)" % player.global_position.z)
	# Kerb
	player.place(Vector3(-60, 0.05, 2.5), Vector3(-60, 1.6, 20))
	await hold(KEY_W, 1.4)
	check(player.global_position.y > 0.08, "steps onto the pavement (y %.2f)" % player.global_position.y)


func suite_interact() -> void:
	var hood := car.model.panels[&"hood"]
	var trunk := car.model.panels[&"trunk"]
	var car_eye := func(from: Vector3, target: Vector3) -> void:
		player.place(car.to_global(from), car.to_global(target))
		await aim(car.to_global(target))
	for data: Array in [
			["hood", hood, Vector3(0.3, 0, -2.7), Vector3(0, 0.88, -1.4)],
			["trunk", trunk, Vector3(0.0, 0, 2.7), Vector3(0, 0.92, 1.6)],
			["driver door", car.model.driver_door, Vector3(-1.9, 0, 0.1), Vector3(-0.8, 0.8, 0.0)],
			["passenger door", car.model.panels[&"passenger_door"], Vector3(1.9, 0, 0.1), Vector3(0.8, 0.8, 0.0)]]:
		var panel: HingedPanel = data[1]
		await car_eye.call(data[2], data[3])
		await seconds(0.2)
		check("Press E to Open" in main.hud.prompt_text, "%s shows prompt '%s'" % [data[0], main.hud.prompt_text.get_slice("\n", 0)])
		await tap(KEY_E)
		await seconds(0.8)
		check(panel.is_open and panel.rotation.length() > 0.9, "%s swings open" % data[0])
		panel.set_open(false)
		await seconds(0.7)
		check(panel.rotation.length() < 0.01, "%s closes" % data[0])
	hood.set_open(true)
	await seconds(0.7)
	var tip := hood.to_global(Vector3(0, 0, -1.1))
	check(tip.y > 1.5, "open hood lifts up (%.2f m)" % tip.y)
	trunk.set_open(true)
	await seconds(0.7)
	check(trunk.to_global(Vector3(0, 0, 0.5)).y > 1.2, "open trunk lifts up")
	var door := car.model.driver_door
	door.set_open(true)
	await seconds(0.7)
	check(car.to_local(door.to_global(Vector3(0, 0, 1.0))).x < -1.3, "driver door swings outwards")
	door.set_open(false)
	# Garage door
	var garage := main.world.garage
	player.place(garage.to_global(Vector3(-1.5, 0.05, 3.3)), garage.to_global(Vector3(-1.5, 1.3, 5)))
	await seconds(0.2)
	await hold(KEY_W, 2.0)
	check(garage.to_local(player.global_position).z < 5.0, "closed garage door blocks the way")
	check("garage door" in main.hud.prompt_text, "garage door prompt is shown")
	await tap(KEY_E)
	await seconds(1.8)
	await hold(KEY_W, 1.5)
	check(garage.to_local(player.global_position).z > 5.5, "open garage door lets the player out")
	player.place(garage.to_global(Vector3(-3.2, 0.05, 6.3)), garage.to_global(Vector3(-3.2, 1.3, 5)))
	await aim(garage.to_global(Vector3(-3.2, 1.3, 5)))
	await seconds(0.2)
	await tap(KEY_E)
	await seconds(1.6)
	check(not garage.door_open, "outside switch closes the door")
	# Blocked door
	garage.set_door_open(true)
	await seconds(1.6)
	car.teleport(Transform3D(Basis(Vector3.UP, PI), garage.to_global(Vector3(0, 0.02, 5))))
	await seconds(0.3)
	check(not garage.set_door_open(false), "door refuses to close on the car")
	player.place(Vector3(-60, 0.05, 2), Vector3(-100, 1.6, 2))
	await seconds(0.2)
	check(main.hud.prompt_text == "", "no prompt in empty space")


func suite_entry() -> void:
	player.place(Vector3(-60, 0.05, 2), Vector3(-100, 1.6, 2))
	await seconds(0.2)
	await tap(KEY_F)
	await seconds(1.2)
	check(player.state == Player.State.ON_FOOT, "F does nothing far from a car")
	car.teleport(Transform3D(Basis(Vector3.UP, EAST), STRIP))
	await seconds(0.3)
	player.place(car.to_global(Vector3(-1.6, 0.05, 0)), car.global_position + Vector3.UP)
	await seconds(0.2)
	check("Press F" in main.hud.prompt_text, "prompt offers to enter the car")
	await tap(KEY_F)
	await seconds(0.3)
	check(car.model.driver_door.is_open, "door opens while getting in")
	await seconds(1.4)
	check(player.state == Player.State.DRIVING and car.driver == player, "player is in the driver's seat")
	check(not car.model.driver_door.is_open, "door closes afterwards")
	var rig: VehicleCameraRig = car.get_node("CameraRig")
	check(get_viewport().get_camera_3d() == rig.camera, "car camera is active")
	await seconds(0.1)
	var positions: Array[Vector3] = []
	for i in 3:
		positions.append(car.to_local(rig.camera.global_position))
		await tap(KEY_C)
		await seconds(0.3)
	check(positions[0].distance_to(car.model.eye.origin) < 0.05, "camera 1 is the driver's eye")
	check(positions[1].z > 3.5 and positions[1].y > 1.5, "camera 2 is behind the car %s" % positions[1])
	check(positions[2].distance_to(car.model.hood_view.origin) < 0.05, "camera 3 is over the hood")
	check(rig.mode == VehicleCameraRig.Mode.COCKPIT, "camera cycles back")
	check("start the engine" in main.hud.prompt_text, "ignition hint shown")
	await hold(KEY_W, 1.5)
	check(absf(kmh()) < 0.3, "car does not move with the engine off")
	await tap(KEY_E)
	check(car.engine.state == EngineSim.State.CRANKING, "E cranks the starter")
	await seconds(2.0)
	check(car.engine.is_running() and absf(car.engine.rpm() - 850) < 120, "engine idles at %d rpm" % car.engine.rpm())
	await hold(KEY_W, 3.0)
	check(kmh() > 15, "car drives off (%.0f km/h)" % kmh())
	await tap(KEY_F)
	await seconds(0.3)
	check(player.state == Player.State.DRIVING, "cannot get out while moving")
	await hold(KEY_S, 3.0)
	await tap(KEY_F)
	await seconds(1.6)
	check(player.state == Player.State.ON_FOOT and car.driver == null, "gets out when stopped")
	check(car.to_local(player.global_position).x < -1.0, "stands on the driver's side")
	check(player.is_on_floor() and get_viewport().get_camera_3d() == player.camera, "back on foot with own camera")
	check(car.engine.is_running(), "engine keeps running")
	var parked := car.global_position
	await seconds(3.0)
	check(parked.distance_to(car.global_position) < 0.05, "parked car stays put")
	# Driver side against a wall
	await drive_from(Vector3(5.0, 0.02, -23), PI, false)
	check(player.state == Player.State.DRIVING, "entered beside the wall")
	await tap(KEY_F)
	await seconds(1.6)
	check(player.state == Player.State.ON_FOOT and absf(player.global_position.x) < 5.8, "blocked side: gets out on the free side (x %.1f)" % player.global_position.x)
	# Pause and tow
	player.place(Vector3(-60, 0.05, 2), Vector3(-100, 1.6, 2))
	await tap(KEY_ESCAPE)
	check(get_tree().paused and main.pause_menu.visible, "Esc pauses")
	await tap(KEY_ESCAPE)
	check(not get_tree().paused, "Esc resumes")
	car.teleport(Transform3D(Basis(Vector3.BACK, PI), Vector3(-100, 1.6, 0)))
	await seconds(1.5)
	check(car.global_basis.y.y < 0.3, "car lies on its roof")
	main.tow_home()
	await seconds(1.0)
	check(car.global_basis.y.y > 0.99 and car.global_position.distance_to(Vector3(0, 0, -12.5)) < 0.5, "tow brings it home upright")


func suite_drive() -> void:
	await drive_from(STRIP, EAST)
	check(absf(car.global_position.y) < 0.03, "car rests at design height (%.3f m)" % car.global_position.y)
	key(KEY_W, true)
	var top_gear := 0
	var t60 := -1.0
	var t100 := -1.0
	for i in 120 * 25:
		await get_tree().physics_frame
		top_gear = maxi(top_gear, car.gearbox.gear)
		if t60 < 0 and kmh() >= 60:
			t60 = i / 120.0
		if kmh() >= 100:
			t100 = i / 120.0
			break
	key(KEY_W, false)
	check(t60 > 4.0 and t60 < 9.0, "0-60 km/h in %.1f s" % t60)
	check(t100 > 10.0 and t100 < 20.0, "0-100 km/h in %.1f s" % t100)
	check(top_gear >= 3, "automatic shifted up to gear %d" % top_gear)
	check(absf(car.global_position.z) < 1.0, "tracks straight (drift %.2f m)" % car.global_position.z)
	var v := car.forward_speed()
	var at := car.global_position
	key(KEY_S, true)
	var stop_time := await until(func() -> bool: return car.forward_speed() < 0.2, 10.0)
	var distance := at.distance_to(car.global_position)
	check(stop_time > 0 and distance > 35 and distance < 65, "brakes from %.0f km/h in %.0f m" % [v * 3.6, distance])
	await seconds(1.0)
	check(absf(kmh()) < 0.6, "holding the brake keeps it stopped (%.2f)" % kmh())
	check(car.gearbox.gear == 1, "downshifted to first (%s)" % car.gearbox.label())
	key(KEY_S, false)
	await seconds(0.2)
	await hold(KEY_S, 3.0)
	check(kmh() < -8 and car.gearbox.gear == Gearbox.REVERSE, "second press of S reverses (%.0f km/h)" % kmh())
	await hold(KEY_W, 2.0)
	check(absf(kmh()) < 1.5, "W brakes while reversing (%.1f)" % kmh())
	await seconds(0.2)
	await tap(KEY_R)
	var toggled := car.gearbox.gear
	check(toggled != Gearbox.NEUTRAL, "R selects a direction (%s)" % car.gearbox.label())
	# Lights and horn
	await tap(KEY_L)
	check(car.headlights and car.model.headlight_lamps[0].visible, "L switches the headlights")
	await tap(KEY_Z)
	var lit := 0
	for i in 172:
		await get_tree().physics_frame
		lit += int(car.model.indicator_materials[0].emission_energy_multiplier > 0)
	check(lit > 60 and lit < 115, "left indicator blinks")
	await tap(KEY_X)
	check(car.indicator == 1, "right indicator replaces left")
	key(KEY_H, true)
	await seconds(0.1)
	check(car.horn, "horn sounds")
	key(KEY_H, false)
	await tap(KEY_E)
	await seconds(1.5)
	check(not car.engine.is_running() and car.engine.rpm() < 5, "E stops the engine (%.0f rpm, state %d)" % [car.engine.rpm(), car.engine.state])


func suite_topspeed() -> void:
	# Highway straights are too short for a true maximum, so begin near it.
	await drive_from(Vector3(-235, 0.02, -220), EAST)
	car.gearbox.select(4)
	car.linear_velocity = Vector3(38, 0, 0)
	car._last_velocity = car.linear_velocity
	car.parking_brake = false
	for wheel in car.wheels:
		wheel.omega = 38 / car.config.wheel_radius
	key(KEY_W, true)
	await seconds(9.0)
	key(KEY_W, false)
	check(kmh() > 132 and kmh() < 170, "near top speed after 9 s: %.0f km/h in %s" % [kmh(), car.gearbox.label()])
	check(absf(car.global_position.z + 220) < 2.0, "stable at speed (offset %.2f m)" % (car.global_position.z + 220))


func suite_handling() -> void:
	await drive_from(Vector3(125, 0.02, 100), EAST)
	key(KEY_W, true)
	await until(func() -> bool: return kmh() > 30, 8.0)
	var heading := car.global_rotation.y
	key(KEY_A, true)
	await seconds(1.0)
	key(KEY_A, false)
	key(KEY_W, false)
	check(angle_difference(heading, car.global_rotation.y) > 0.3, "A turns left (%.0f deg)" % rad_to_deg(angle_difference(heading, car.global_rotation.y)))
	await hold(KEY_S, 2.5)
	await drive_from(Vector3(125, 0.02, 100), EAST)
	key(KEY_W, true)
	await until(func() -> bool: return kmh() > 30, 8.0)
	heading = car.global_rotation.y
	await hold(KEY_D, 1.0)
	key(KEY_W, false)
	check(angle_difference(heading, car.global_rotation.y) < -0.3, "D turns right")
	await hold(KEY_S, 2.5)
	# Violent steering at speed must not roll the car
	await drive_from(STRIP, EAST)
	key(KEY_W, true)
	await until(func() -> bool: return kmh() > 80, 20.0)
	key(KEY_W, false)
	var tilt := 1.0
	for code: Key in [KEY_A, KEY_D, KEY_A]:
		key(code, true)
		for i in 90:
			await get_tree().physics_frame
			tilt = minf(tilt, car.global_basis.y.y)
		key(code, false)
	check(tilt > 0.9, "swerving at 80 km/h stays on its wheels (tilt %.0f deg)" % rad_to_deg(acos(minf(tilt, 1.0))))
	await hold(KEY_S, 4.0)


func suite_surfaces() -> void:
	var results: Dictionary[String, float] = {}
	for data: Array in [["asphalt", Vector3(-240, 0.02, 0)], ["grass", Vector3(-240, 0.02, -50)]]:
		await drive_from(data[1], EAST)
		car.gearbox.select(2)
		car.parking_brake = false
		car.linear_velocity = Vector3(16.7, 0, 0)
		car._last_velocity = car.linear_velocity
		for wheel in car.wheels:
			wheel.omega = 16.7 / car.config.wheel_radius
		var at := car.global_position
		key(KEY_S, true)
		await until(func() -> bool: return car.forward_speed() < 0.3, 10.0)
		key(KEY_S, false)
		results[data[0]] = at.distance_to(car.global_position)
	check(results["asphalt"] > 12 and results["asphalt"] < 24, "60-0 on asphalt: %.1f m" % results["asphalt"])
	check(results["grass"] > results["asphalt"] * 1.4, "60-0 on grass is longer: %.1f m" % results["grass"])
	# Handbrake
	await drive_from(STRIP, EAST)
	key(KEY_W, true)
	await until(func() -> bool: return kmh() > 40, 10.0)
	key(KEY_W, false)
	key(KEY_SPACE, true)
	await seconds(0.4)
	check(absf(car.wheels[2].omega) < 0.5 and car.wheels[0].omega > 5.0, "handbrake locks only the rear wheels")
	var stopped := await until(func() -> bool: return absf(car.forward_speed()) < 0.3, 10.0)
	key(KEY_SPACE, false)
	check(stopped > 0, "handbrake stops the car in %.1f s" % stopped)


## Grass, gravel and road each have to feel different, and none may stop the car from moving.
func suite_offroad() -> void:
	var map: SurfaceMap = main.world.surfaces
	var z := -World.LOOP.y
	var pad := World.PAD.get_center()
	var pull := {}
	var turn := {}
	var bounce := {}
	for kind: SurfaceMap.Kind in [SurfaceMap.Kind.ASPHALT, SurfaceMap.Kind.GRAVEL, SurfaceMap.Kind.GRASS]:
		var title: String = SurfaceMap.Kind.keys()[kind].to_lower()
		map.stamp_rect(Vector2(0, z), Vector2(520, 12), kind)
		map.stamp_rect(pad, World.PAD.size, kind)
		await drive_from(Vector3(-225, 0.02, z), EAST)
		await seconds(1.0)
		var at := car.global_position
		await seconds(1.0)
		check(at.distance_to(car.global_position) < 0.005, "stands still on %s" % title)
		car.gearbox.select(1)
		key(KEY_W, true)
		await seconds(2.0)
		var rear := car.wheels[2]
		check(rear.omega * rear.radius > car.forward_speed() * 0.8 and car.forward_speed() > 2.0, "all wheels roll on %s" % title)
		pull[kind] = 2.0 + await until(func() -> bool: return kmh() > 60, 25.0)
		check(pull[kind] > 2.0, "0-60 on %s: %.1f s" % [title, pull[kind]])
		var bumps := 0.0
		for i in 120:
			await get_tree().physics_frame
			bumps += absf(car.linear_velocity.y) / 120.0
		bounce[kind] = bumps
		var dirt := (car.get_node("Effects") as VehicleEffects).is_throwing_dirt()
		check(dirt == SurfaceMap.is_loose(kind), "wheels throw dirt on loose ground only (%s)" % title)
		key(KEY_W, false)
		await drive_from(Vector3(pad.x - 25, 0.02, pad.y + 15), EAST)
		launch(12.5, 2)
		var yaw := 0.0
		var was := car.global_rotation.y
		key(KEY_A, true)
		for i in 240:
			await get_tree().physics_frame
			yaw += wrapf(car.global_rotation.y - was, -PI, PI)
			was = car.global_rotation.y
		key(KEY_A, false)
		turn[kind] = rad_to_deg(yaw)
	var road := SurfaceMap.Kind.ASPHALT
	var gravel := SurfaceMap.Kind.GRAVEL
	var grass := SurfaceMap.Kind.GRASS
	if car.config.drive_layout == VehicleConfig.DriveLayout.AWD:
		check(pull[grass] > pull[road] * 1.1 and pull[grass] < pull[road] * 1.6, "four driven wheels cope well with grass")
	else:
		check(pull[grass] > pull[road] * 1.6 and pull[gravel] > pull[road] * 1.05, "two driven wheels struggle on grass")
	check(turn[grass] < turn[road] * 0.6 and turn[gravel] < turn[road] * 0.8 and turn[grass] < turn[gravel], "turns %.0f degrees on the road, %.0f on gravel, %.0f on grass" % [turn[road], turn[gravel], turn[grass]])
	check(turn[grass] > 25.0, "but it can still be steered on grass")
	check(bounce[grass] > bounce[road] * 3.0 and bounce[grass] > bounce[gravel], "the field is bumpy: %.3f against %.3f m/s" % [bounce[grass], bounce[road]])
	check(car.condition.overall_health() > 99.0, "driving off the road does no crash damage (%.1f%%)" % car.condition.overall_health())
	# From the field across the road at speed
	map.stamp_rect(Vector2(0, z), Vector2(520, 12), road)
	renew()
	await drive_from(Vector3(-60, 0.02, z - 14), EAST - 0.25)
	launch(24.0, 3)
	var wheels_on := {}
	var jolt := 0.0
	for i in 360:
		await get_tree().physics_frame
		wheels_on[car.wheels[0].surface] = true
		jolt = maxf(jolt, absf(car.linear_velocity.y))
	check(wheels_on.size() > 1 and jolt < 0.6 and car.condition.overall_health() > 99.0, "crossing the edge of the road is smooth (%.2f m/s, %d surfaces)" % [jolt, wheels_on.size()])


## Where bumps, potholes and grates lie, and that steam comes from grates only.
func suite_hazards() -> void:
	var hazards := main.world.hazards
	var relief := hazards.relief
	var kinds := hazards.grates.map(func(grate: RoadHazards.Grate) -> int: return grate.kind)
	print("    %d bumps, %d potholes, %d drains, %d grates, %d covers, %d plumes" % [relief.bumps.size(), relief.holes.size(), kinds.count(0), kinds.count(1), kinds.count(2), hazards.plumes.size()])
	check(relief.bumps.size() >= 10 and relief.holes.size() >= 40 and range(3).all(func(kind: int) -> bool: return kinds.count(kind) >= 15), "there are enough of each")
	var overlaps := 0
	for i in hazards.taken.size():
		for k in i:
			overlaps += int(hazards.taken[i].intersects(hazards.taken[k]))
	check(overlaps == 0, "nothing lies on anything else (%d)" % overlaps)
	# Checked against the real outlines, not against the rectangles they were placed with
	var stray := 0
	var hidden := 0
	var covers: Array[Rect2] = []
	for crossing in StreetPlan.crossings():
		covers.append(Rect2(crossing.a, Vector2.ZERO).expand(crossing.b).grow(1.1))
	for x: float in World.ZEBRAS:
		covers.append(Rect2(x - 1.1, -4.5, 2.2, 9.0))
	var outlines: Array[PackedVector2Array] = []
	for bump in relief.bumps:
		var side := Vector2(bump.along.y, bump.along.x) * bump.half
		var long := bump.along * RoadRelief.BUMP_HALF
		outlines.append(PackedVector2Array([bump.at - side - long, bump.at - side + long, bump.at + side + long, bump.at + side - long]))
	for hole in relief.holes:
		var ring := PackedVector2Array()
		for k in 16:
			var p := Vector2.from_angle(k * TAU / 16.0) * hole.half
			ring.append(hole.at + Vector2(cos(hole.turn), -sin(hole.turn)) * p.x + Vector2(sin(hole.turn), cos(hole.turn)) * p.y)
		outlines.append(ring)
	for grate in hazards.grates:
		var area := grate.area()
		outlines.append(PackedVector2Array([area.position, area.position + Vector2(area.size.x, 0), area.end, area.position + Vector2(0, area.size.y)]))
	for outline in outlines:
		for p in outline:
			var on_road := StreetPlan.streets.any(func(street: StreetPlan.Street) -> bool:
				var beside := absf((p.y if street.along_x else p.x) - street.at)
				return beside < street.width * 0.5 and street.touches(p.x if street.along_x else p.y))
			stray += int(not on_road or main.world.sidewalks.any(func(area: Rect2) -> bool: return area.has_point(p)))
			hidden += int(covers.any(func(area: Rect2) -> bool: return area.has_point(p)))
	check(stray == 0, "all lie on the road, none reaches a pavement (%d corners do)" % stray)
	check(hidden == 0, "none lies on a zebra crossing (%d corners do)" % hidden)
	var touching := 0
	for i in outlines.size():
		for k in i:
			touching += int(not Geometry2D.intersect_polygons(outlines[i], outlines[k]).is_empty())
	check(touching == 0, "their outlines do not touch either (%d)" % touching)
	var main_road := func(at: Vector2) -> bool: return absf(at.y) < 5.0
	var highway := func(at: Vector2) -> bool: return absf(at.x) > World.LOOP.x - 12.0 or absf(at.y) > World.LOOP.y - 12.0
	check(relief.bumps.all(func(bump: RoadRelief.Bump) -> bool: return not main_road.call(bump.at) and not highway.call(bump.at)), "no speed bump on Broadway or the highway")
	check(relief.bumps.all(func(bump: RoadRelief.Bump) -> bool: return StreetPlan.streets.any(func(street: StreetPlan.Street) -> bool: return street.along_x == (bump.along.x != 0.0) and bump.at.is_equal_approx(street.point(bump.at.x if street.along_x else bump.at.y)))), "every bump lies square across its street")
	# Steam
	var steaming := hazards.grates.filter(func(grate: RoadHazards.Grate) -> bool: return grate.steaming)
	check(hazards.plumes.size() == steaming.size() and steaming.size() < hazards.grates.size() / 2, "steam from %d of %d grates" % [steaming.size(), hazards.grates.size()])
	check(hazards.plumes.all(func(plume: GPUParticles3D) -> bool: return hazards.grate_of(plume) != null and absf(plume.global_position.y) < 0.03), "each plume stands exactly on its grate")
	var elsewhere := 0
	for node: Node in main.world.find_children("*", "GPUParticles3D", true, false) + main.world.find_children("*", "CPUParticles3D", true, false):
		var emitter := node as GPUParticles3D
		if emitter and emitter.draw_pass_1.surface_get_material(0) is ShaderMaterial and not emitter.one_shot and emitter not in hazards.plumes:
			elsewhere += 1
	check(elsewhere == 0, "and no steam comes from anywhere else (%d)" % elsewhere)
	var process: ParticleProcessMaterial = hazards.plumes[0].process_material
	var push := Vector2(process.gravity.x, process.gravity.z)
	var drift := 0.5 * push.length() * hazards.plumes[0].lifetime ** 2
	check(push.normalized().dot(RoadHazards.WIND.normalized()) > 0.99 and drift > 0.5, "the wind takes it along (%.1f m)" % drift)
	# Feet
	var bump := relief.bumps[0]
	var from := bump.at - bump.along * 1.6
	player.place(Vector3(from.x, 0.05, from.y), Vector3(bump.at.x, 1.6, bump.at.y))
	key(KEY_W, true)
	var highest := 0.0
	for i in 180:
		await get_tree().physics_frame
		highest = maxf(highest, player.global_position.y)
	key(KEY_W, false)
	check(highest > 0.05 and player.global_position.distance_to(Vector3(from.x, 0, from.y)) > 2.5, "people step over a bump (%.2f m high)" % highest)
	# Drivers
	var slow := 0
	for lane in main.world.network.lanes:
		for i in lane.points.size():
			if relief.bumps.any(func(one: RoadRelief.Bump) -> bool: return one.at.distance_to(lane.points[i]) < 3.0):
				slow += int(lane.limits[i] <= RoadHazards.SLOW)
	check(slow >= relief.bumps.size() * 2, "traffic slows down for bumps in both lanes (%d places)" % slow)
	player.place(Vector3(bump.at.x, 0.2, bump.at.y) + Vector3(bump.along.y, 0, bump.along.x) * 7.0, Vector3(bump.at.x, 1, bump.at.y))
	await _start_traffic(1.0 / Traffic.MOST)
	var one := main.traffic.cars[0]
	var best: RoadNetwork.Lane = null
	var begin := 0.0
	for lane in main.world.network.lanes:
		for i in range(12, lane.points.size()):
			if best == null and lane.points[i].distance_to(bump.at) < 2.6:
				best = lane
				begin = i * lane.spacing - 22.0
	one.start(best, begin)
	var lifted := 0.0
	var tilted := 0.0
	var speed := INF
	for i in 120 * 8:
		await get_tree().physics_frame
		if one.rock.x > 0.01:
			speed = minf(speed, one.speed)
		lifted = maxf(lifted, one.rock.x)
		tilted = maxf(tilted, absf(one.rock.y))
	check(lifted > 0.02 and tilted > 0.01 and speed < 8.0, "a car of the traffic rocks over it: %.0f mm, %.1f degrees, %.0f km/h" % [lifted * 1000.0, rad_to_deg(tilted), speed * 3.6])
	await _start_traffic(0.0)


## Drives over one place and tells what the car felt.
func _ride_over(at: Vector2, along: Vector2, speed: float, beside := 0.0) -> Dictionary:
	var right := Vector2(-along.y, along.x)
	var from := at - along * (3.5 + speed * 0.25) + right * beside
	renew()
	await drive_from(Vector3(from.x, 0.02, from.y), atan2(-along.x, -along.y))
	launch(speed, 2 if speed > 6.0 else 1)
	var rest: Array = car.wheels.map(func(wheel: VehicleWheel) -> float: return wheel.compression)
	var felt := {"most": [0.0, 0.0, 0.0, 0.0], "least": [0.0, 0.0, 0.0, 0.0], "rise": [0.0, 0.0, 0.0, 0.0], "sink": [0.0, 0.0, 0.0, 0.0], "lift": 0.0, "jolts": [], "pull": 0.0, "turn": 0.0, "crash": 0.0, "shake": 0.0, "loud": false, "splash": false}
	var on_jolt := func(strength: float, wheel: VehicleWheel) -> void: felt.jolts.append([strength, wheel.on_thing])
	var on_crash := func(delta: float) -> void: felt.crash = maxf(felt.crash, delta)
	car.jolted.connect(on_jolt)
	car.impact.connect(on_crash)
	var yaw := car.global_rotation.y
	var sounds := car.find_children("*", "VehicleAudio", true, false)[0] as VehicleAudio
	var effects := car.get_node("Effects") as VehicleEffects
	for i in 120 * 8:
		await get_tree().physics_frame
		if (Vector2(car.global_position.x, car.global_position.z) - at).dot(along) > 2.6 + speed * 0.25:
			break  # before it reaches the next thing
		for k in 4:
			var wheel := car.wheels[k]
			felt.most[k] = maxf(felt.most[k], wheel.compression - rest[k])
			felt.least[k] = minf(felt.least[k], wheel.compression - rest[k])
			felt.rise[k] = maxf(felt.rise[k], wheel.rise)
			felt.sink[k] = minf(felt.sink[k], wheel.rise)
		felt.lift = maxf(felt.lift, absf(car.linear_velocity.y))
		if absf(car.pull) > absf(felt.pull):
			felt.pull = car.pull
		felt.turn = maxf(felt.turn, absf(wrapf(car.global_rotation.y - yaw, -PI, PI)))
		felt.loud = felt.loud or sounds._players[&"thump"].playing or sounds._players[&"bang"].playing
		felt.splash = felt.splash or effects._splash > 0.0
		felt.shake = maxf(felt.shake, (car.get_node("CameraRig") as VehicleCameraRig)._shake)
	car.jolted.disconnect(on_jolt)
	car.impact.disconnect(on_crash)
	felt["health"] = car.condition.overall_health()
	return felt


func suite_hazards_drive() -> void:
	var relief := main.world.hazards.relief
	# The tire on its own
	var hole: RoadRelief.Hole = relief.holes.reduce(func(a: RoadRelief.Hole, b: RoadRelief.Hole) -> RoadRelief.Hole: return a if a.half.y * a.depth > b.half.y * b.depth else b)
	check(relief.height(hole.at) < -hole.depth * 0.6 and relief.height(hole.at + Vector2(hole.half.x * 1.5, 0).rotated(-hole.turn)) == 0.0, "the biggest pothole is %.0f mm deep and %.1f m long" % [-relief.height(hole.at) * 1000.0, hole.half.x * 1.2])
	check(relief.tire(hole.at, Vector2(1, 0), 0.3).x > relief.height(hole.at) - 0.001, "a tire never goes deeper than the hole")
	var small := RoadRelief.new()
	small.add_hole(Vector2.ZERO, 0.0, Vector2.ONE * 0.12, 0.07, 0, 0.0)
	check(small.tire(Vector2.ZERO, Vector2(1, 0), 0.3).x > -0.02, "and bridges a small one (%.0f mm)" % (small.tire(Vector2.ZERO, Vector2(1, 0), 0.3).x * 1000.0))
	# Speed bump, slowly and fast
	var bump: RoadRelief.Bump = relief.bumps.filter(func(one: RoadRelief.Bump) -> bool: return not relief.holes.any(func(near: RoadRelief.Hole) -> bool: return near.at.distance_to(one.at) < 11.0))[0]
	var slow := await _ride_over(bump.at, bump.along, 4.0, 2.0)
	var fast := await _ride_over(bump.at, bump.along, 11.0, 2.0)
	for data: Array in [["14 km/h", slow], ["40 km/h", fast]]:
		var felt: Dictionary = data[1]
		print("    bump at %s: springs in by %s mm, out by %s mm, up to %.2f m/s, %d jolts, crash %.2f" % [data[0], felt.most.map(func(m: float) -> int: return roundi(m * 1000)), felt.least.map(func(m: float) -> int: return roundi(m * 1000)), felt.lift, felt.jolts.size(), felt.crash])
		check(felt.rise.all(func(high: float) -> bool: return high > RoadRelief.BUMP_HEIGHT * 0.85), "all four wheels climb the bump at %s" % data[0])
		check(felt.most.all(func(m: float) -> bool: return m > 0.015) and felt.least.all(func(m: float) -> bool: return m < -0.008), "each spring is pressed in and rebounds at %s" % data[0])
		check(felt.crash == 0.0 and felt.health > 99.5, "and it does no crash damage at %s" % data[0])
	var hardest := func(felt: Dictionary) -> float: return felt.jolts.map(func(jolt: Array) -> float: return jolt[0]).max() if not felt.jolts.is_empty() else 0.0
	check(hardest.call(fast) > hardest.call(slow) + 0.1, "the knock is harder at speed: %.2f and %.2f" % [hardest.call(slow), hardest.call(fast)])
	check(fast.jolts.size() >= 2 and fast.jolts.all(func(jolt: Array) -> bool: return jolt[1] is RoadRelief.Bump) and fast.loud and fast.shake > 0.1, "it thumps, and the view trembles (%.2f)" % fast.shake)
	check(absf(fast.turn) < deg_to_rad(4.0), "the car stays on its course")
	# Pothole under the left wheels
	var along := Vector2(1, 0) if StreetPlan.streets.any(func(street: StreetPlan.Street) -> bool: return street.along_x and absf(street.at - hole.at.y) < street.width * 0.5) else Vector2(0, 1)
	var half_track := car.config.track_width * 0.5
	for speed: float in [3.0, 10.0]:
		var felt := await _ride_over(hole.at, along, speed, half_track)
		print("    pothole at %.0f km/h: wheels sink %s mm, springs in by %s mm, %d jolts, pull %.1f degrees, crash %.2f" % [speed * 3.6, felt.sink.map(func(m: float) -> int: return roundi(m * 1000)), felt.most.map(func(m: float) -> int: return roundi(m * 1000)), felt.jolts.size(), rad_to_deg(felt.pull), felt.crash])
		check(felt.sink[0] < -0.02 and felt.sink[0] < felt.sink[1] - 0.015, "the wheel in the hole drops at %.0f km/h, the one beside it does not" % (speed * 3.6))
		check(felt.crash == 0.0 and felt.health > 99.5, "without crash damage")
		if speed > 5.0:
			check(felt.jolts.size() >= 1 and felt.jolts[0][1] is RoadRelief.Hole and felt.loud, "it bangs")
			check(felt.pull > 0.003, "the steering is pulled to the side of the hole (%.1f degrees)" % rad_to_deg(felt.pull))
			check(felt.turn < deg_to_rad(12.0), "but the car can be held")
	# An even road stays even
	var flat := await _ride_over(Vector2(-200, 0), Vector2(1, 0), 11.0)
	check(flat.jolts.is_empty() and flat.rise.max() == 0.0 and absf(flat.pull) < 1e-4, "nothing is felt on Broadway")
	# Standing on a bump
	car.teleport(Transform3D(Basis(Vector3.UP, atan2(-bump.along.x, -bump.along.y)), Vector3(bump.at.x, 0.05, bump.at.y) - Vector3(bump.along.x, 0, bump.along.y) * -car.config.front_axle_z))
	await seconds(2.0)
	var at := car.global_position
	await seconds(2.0)
	check(at.distance_to(car.global_position) < 0.01 and car.wheels[0].rise > 0.05, "a car can park on a bump")


func suite_crash() -> void:
	# House wall at 21 m north of Broadway
	var hits: Array[float] = []
	car.impact.connect(func(delta: float) -> void: hits.append(delta))
	await drive_from(Vector3(-240, 0.02, 0), EAST)
	check(hits.is_empty(), "teleport and settling are not crashes")
	car.teleport(Transform3D(Basis(Vector3.UP, 0), Vector3(-90, 0.02, -6)))
	await seconds(0.3)
	hits.clear()
	car.linear_velocity = Vector3(0, 0, -25)
	car._last_velocity = car.linear_velocity
	car.parking_brake = false
	await seconds(2.5)
	check(not hits.is_empty(), "impact reported (%.1f m/s)" % (hits.max() if hits else 0.0))
	check(car.global_position.z > -17.5, "wall stops a 90 km/h crash (z %.1f)" % car.global_position.z)
	check(car.global_position.is_finite() and car.global_position.y > -0.2 and car.global_position.y < 1.5, "car stays in the world")
	renew()  # that crash wrecked the car
	# Cones get knocked over
	await drive_from(Vector3(130, 0.02, 52), PI)
	key(KEY_W, true)
	await seconds(4.0)
	key(KEY_W, false)
	var moved := 0
	for cone in get_tree().get_nodes_in_group(&"cones"):
		var node := cone as Node3D
		moved += int(absf(node.global_position.x - 130) > 0.5 and node.global_position.x < 140 or (node.global_position.x < 140 and node.global_basis.y.y < 0.8))
	check(moved >= 1, "cones are knocked away (%d)" % moved)
	# Ramp jump: ramp climbs towards -Z and ends at z = 97
	await drive_from(Vector3(210, 0.02, 140), 0.0)
	key(KEY_W, true)
	var airborne := false
	for i in 120 * 7:
		await get_tree().physics_frame
		airborne = airborne or not car.wheels.any(func(w: VehicleWheel) -> bool: return w.grounded)
		if car.global_position.z < 85:
			break
	key(KEY_W, false)
	await hold(KEY_S, 3.0)
	check(airborne, "ramp launches the car")
	check(car.global_basis.y.y > 0.95 and absf(car.global_position.y) < 0.1, "lands on its wheels")


func suite_manual() -> void:
	Settings.manual_transmission = true
	Settings.commit()
	await drive_from(STRIP, EAST)
	check(car.gearbox.gear == Gearbox.NEUTRAL, "starts in neutral")
	await hold(KEY_W, 0.8)
	check(absf(kmh()) < 0.5 and car.engine.rpm() > 2000, "neutral only revs the engine (%d rpm)" % car.engine.rpm())
	await seconds(1.5)
	await tap(KEY_R)
	check(car.gearbox.gear == 1, "R selects first")
	await hold(KEY_W, 8.0)
	check(car.gearbox.gear == 1 and kmh() < 65 and car.engine.rpm() < 6300, "stays in first, limiter holds (%.0f km/h, %d rpm)" % [kmh(), car.engine.rpm()])
	await tap(KEY_R)
	await hold(KEY_W, 2.0)
	check(car.gearbox.gear == 2 and kmh() > 45, "second gear pulls on (%.0f km/h)" % kmh())
	await tap(KEY_Q)
	check(car.gearbox.gear == 1, "Q shifts down")
	await tap(KEY_Q)
	await tap(KEY_Q)
	check(car.gearbox.gear == Gearbox.NEUTRAL, "reverse is refused while rolling forward")
	await hold(KEY_S, 4.0)
	await tap(KEY_Q)
	check(car.gearbox.gear == Gearbox.REVERSE, "reverse engages when stopped")
	await hold(KEY_W, 2.0)
	check(kmh() < -5, "reverses with the gas pedal (%.0f km/h)" % kmh())
	await hold(KEY_S, 2.5)
	check(car.engine.is_running(), "automatic clutch prevents stalling")
	# Own clutch
	await tap(KEY_R)
	Settings.auto_clutch = false
	Settings.commit()
	check(car.gearbox.gear == Gearbox.NEUTRAL, "back in neutral")
	await tap(KEY_R)
	check(car.gearbox.gear == Gearbox.NEUTRAL, "gear refuses without the clutch")
	key(KEY_SHIFT, true)
	await seconds(0.2)
	await tap(KEY_R)
	check(car.gearbox.gear == 1, "gear engages with the clutch pressed")
	key(KEY_W, true)
	await seconds(0.45)
	key(KEY_SHIFT, false)
	await seconds(2.5)
	key(KEY_W, false)
	check(car.engine.is_running() and kmh() > 10, "releasing the clutch moves off (%.0f km/h)" % kmh())
	await hold(KEY_S, 4.0)
	check(not car.engine.is_running(), "stopping in gear without the clutch stalls the engine")


# --- Phase 2 suites ---------------------------------------------------------

## The worn starting car as a new player gets it.
func suite_start() -> void:
	var state := car.condition
	check(state.parts.size() >= 44, "%d separate components" % state.parts.size())
	check(state.odometer_km > 100000, "used car with %d km" % state.odometer_km)
	check(absf(state.health(&"engine") - 74) < 0.1 and absf(state.health(&"air_filter") - 38) < 0.1, "parts start with their own wear")
	check(state.problems.is_empty(), "no active problems at the start %s" % [state.problems.values()])
	await drive_from(STRIP, EAST)
	check(car.engine.is_running(), "worn car starts")
	key(KEY_W, true)
	var t60 := await until(func() -> bool: return kmh() >= 60, 20.0)
	key(KEY_W, false)
	check(t60 > 7.2 and t60 < 13.0, "worn car is slower: 0-60 in %.1f s (new: 6.6)" % t60)
	await hold(KEY_S, 4.0)
	check(state.odometer_km > 148230.05, "odometer counts")


func suite_fuel() -> void:
	await drive_from(STRIP, EAST)
	var tank := fluid(&"fuel")
	var before := tank.level
	await seconds(10.0)
	var idle := before - tank.level
	check(idle > 0.0005 and idle < 0.03, "idling uses fuel: %.1f mL in 10 s" % (idle * 1000))
	before = tank.level
	await hold(KEY_W, 10.0)
	var driving := before - tank.level
	check(driving > idle * 6, "full throttle uses far more: %.0f mL in 10 s" % (driving * 1000))
	await hold(KEY_S, 5.0)
	# Worn plugs and filter waste fuel at the same work
	var use_at := func() -> float:
		car.engine.fuel_energy = 1.0e6
		var level := tank.level
		car.condition.fuel_system.tick(car, 0.05)
		return level - tank.level
	var good: float = use_at.call()
	part(&"air_filter").set_health(10)
	part(&"spark_plugs").set_health(30)
	check(use_at.call() > good * 1.2, "worn filter and plugs raise consumption")
	renew()
	# Low, then empty
	tank.level = 3.0
	await seconds(0.1)
	check(car.condition.lamp(&"fuel"), "low fuel lamp")
	tank.level = 0.01
	key(KEY_W, true)
	var died := await until(func() -> bool: return not car.engine.is_running(), 15.0)
	key(KEY_W, false)
	check(died > 0 and tank.level == 0.0, "engine dies when the tank is empty")
	await hold(KEY_S, 4.0)
	await tap(KEY_E)
	await seconds(4.5)
	check(not car.engine.is_running() and car.engine.state == EngineSim.State.OFF, "empty car cranks but does not start")
	tank.fill(10.0, 1.0)
	await tap(KEY_E)
	await seconds(2.0)
	check(car.engine.is_running(), "starts again after refuelling")
	tank.condition = 0.2
	await seconds(0.1)
	check(car.engine.power < 0.9, "bad fuel costs power (%.2f)" % car.engine.power)
	tank.fill(tank.capacity, 1.0)
	check(tank.condition > 0.7 and tank.level == tank.capacity, "good fuel dilutes the bad, no overfilling")
	part(&"fuel_tank").set_health(10)
	before = tank.level
	idle_systems(60)
	check(before - tank.level > 0.8, "damaged tank leaks (%.1f L per minute)" % (before - tank.level))


func suite_oil() -> void:
	await drive_from(STRIP, EAST)
	var oil := fluid(&"engine_oil")
	await hold(KEY_W, 8.0)
	check(oil.level < oil.capacity and oil.condition < 1.0, "driving uses and ages oil")
	await hold(KEY_S, 5.0)
	renew()
	var health_after := func(level: float, condition: float, time: float) -> float:
		renew()
		oil.level = oil.capacity * level
		oil.condition = condition
		car.engine.omega = 3000 / EngineSim.RPM
		for i in roundi(time / 0.05):
			car.condition.lubrication.tick(car, 0.0, 0.05)
		return part(&"engine").health
	var full: float = health_after.call(1.0, 1.0, 60.0)
	var low: float = health_after.call(0.12, 1.0, 60.0)
	var empty: float = health_after.call(0.0, 1.0, 60.0)
	check(full > 99.5, "full oil protects the engine (%.1f%%)" % full)
	check(low < 95 and low > empty, "low oil damages it (%.0f%%)" % low)
	check(empty < 50, "one minute without oil is severe (%.0f%%)" % empty)
	check((health_after.call(0.0, 1.0, 120.0) as float) == 0.0, "two minutes without oil destroy it")
	await seconds(0.3)
	check(not car.engine.is_running(), "destroyed engine stops")
	await tap(KEY_E)
	await seconds(4.0)
	check(not car.engine.is_running(), "destroyed engine cannot be started")
	renew()
	oil.level = 0.3 * oil.capacity
	await seconds(0.2)
	check(car.condition.lamp(&"oil"), "oil lamp lights")
	oil.level = oil.capacity
	oil.condition = 0.05
	await seconds(0.2)
	check(car.engine.friction_scale > 1.25, "dirty oil adds friction (%.2f)" % car.engine.friction_scale)
	renew()
	part(&"oil_pan").set_health(5)
	idle_systems(60)
	check(oil.level < oil.capacity * 0.75, "cracked oil pan leaks (%.1f L left)" % oil.level)


func suite_cooling() -> void:
	await drive_from(STRIP, EAST)
	var cooling := car.condition.cooling
	check(cooling.temperature < 40, "cold start at %.0f deg" % cooling.temperature)
	# Holding the engine at load on the spot: the hardest case for a healthy system
	var run := func(time: float, watts: float, speed: float) -> float:
		var real := car.linear_velocity
		car.linear_velocity = -car.global_basis.z * speed
		var peak := 0.0
		for i in roundi(time / 0.05):
			cooling.tick(car, watts * 0.05, 0.05)
			peak = maxf(peak, cooling.temperature)
		car.linear_velocity = real
		return peak
	var cruise: float = run.call(600.0, 70000.0, 22.0)
	check(cruise > 80 and cruise < 100, "cruising settles at %.0f deg" % cruise)
	var hard: float = run.call(300.0, 190000.0, 36.0)
	check(hard < 108, "flat out stays cool enough: %.0f deg" % hard)
	var jam: float = run.call(600.0, 6000.0, 0.0)
	check(cooling.temperature < 100, "idling in traffic is fine: %.0f deg (peak %.0f)" % [cooling.temperature, jam])
	# Broken radiator while cruising
	part(&"radiator").set_health(5)
	run.call(240.0, 70000.0, 22.0)
	check(fluid(&"coolant").level < 3.5, "broken radiator leaks coolant (%.1f L left)" % fluid(&"coolant").level)
	check(cooling.temperature > 120, "and the engine overheats: %.0f deg" % cooling.temperature)
	check(part(&"engine").damage > 5, "overheating damages the engine (%.0f%%)" % part(&"engine").damage)
	await seconds(0.3)
	check(car.condition.lamp(&"temperature") and &"overheating" in car.condition.problems, "warning is shown")
	check((car.get_node("Effects") as VehicleEffects).is_steaming(), "steam rises from the hood")
	check(car.engine.power < 0.9, "hot engine loses power")
	car.engine.stop()
	run.call(400.0, 0.0, 0.0)
	check(cooling.temperature < 75, "cools down when switched off (%.0f deg)" % cooling.temperature)
	renew()
	car.engine.state = EngineSim.State.RUNNING
	fluid(&"coolant").level = 0.4
	run.call(300.0, 70000.0, 22.0)
	check(cooling.temperature > 120, "too little coolant overheats as well")
	# Real driving warms the engine up
	renew()
	await tap(KEY_E) if not car.engine.is_running() else await seconds(0.1)
	await seconds(1.5)
	key(KEY_W, true)
	await seconds(12.0)
	key(KEY_W, false)
	check(cooling.temperature > 32, "driving warms the engine (%.0f deg)" % cooling.temperature)


func suite_electrical() -> void:
	await drive_from(STRIP, EAST, false)
	var electrical := car.condition.electrical
	await tap(KEY_E)
	await seconds(2.0)
	check(electrical.charge < 0.995, "starting takes charge (%.1f%%)" % (electrical.charge * 100))
	electrical.charge = 0.5
	await hold(KEY_W, 6.0)
	check(electrical.charge > 0.52 and electrical.charging, "alternator recharges (%.0f%%)" % (electrical.charge * 100))
	await hold(KEY_S, 4.0)
	# Dead alternator: runs on the battery, then dies
	part(&"alternator").set_health(0)
	electrical.charge = 0.03
	await seconds(0.1)
	check(car.condition.lamp(&"battery"), "battery lamp")
	var died := await until(func() -> bool: return not car.engine.is_running(), 30.0)
	check(died > 0, "engine dies once the battery is flat")
	electrical.charge = 0.05
	await seconds(0.1)
	await tap(KEY_E)
	await seconds(0.3)
	check(car.engine.state == EngineSim.State.OFF, "flat battery: starter only clicks")
	renew()
	electrical.charge = 0.22
	await seconds(0.1)
	await tap(KEY_E)
	var slow := await until(func() -> bool: return car.engine.is_running(), 5.0)
	check(slow > 1.2, "weak battery cranks slowly (%.1f s)" % slow)
	await tap(KEY_E)
	await seconds(1.0)
	renew()
	car.headlights = true
	idle_systems(900)
	check(electrical.charge < 0.05 and not car.model.headlight_lamps[0].visible, "headlights left on drain the battery and go out")
	car.headlights = false
	part(&"battery").set_health(20)
	idle_systems(1)
	electrical.charge = 1.0
	idle_systems(1)
	check(electrical.charge < 0.45, "damaged battery cannot hold a full charge")
	renew()
	part(&"starter").set_health(0)
	await seconds(0.1)
	await tap(KEY_E)
	check(car.engine.state == EngineSim.State.OFF, "broken starter does nothing")


func suite_wear() -> void:
	await drive_from(STRIP, EAST)
	launch(27.0, 3)
	await hold(KEY_S, 5.0)
	var pads := part(&"brake_pads_front").wear
	check(pads > 0.005 and pads < 0.05, "one hard stop wears the pads %.3f%%" % pads)
	check(pads > part(&"brake_pads_rear").wear, "front pads wear faster than rear")
	renew()
	launch(20.0, 2)
	key(KEY_SPACE, true)
	await seconds(2.0)
	key(KEY_SPACE, false)
	check(part(&"tire_rl").wear > part(&"tire_fl").wear * 3, "locked rear tires wear (%.2f%%)" % part(&"tire_rl").wear)
	await hold(KEY_S, 3.0)
	# A long trip in fast forward
	renew()
	for i in 1000:
		car.condition.wear.tick(car, 0.5, 0.05)
	var tire := part(&"tire_fl").health
	check(tire > 85 and tire < 97, "tires after 500 km: %.0f%%" % tire)
	check(part(&"air_filter").health > 70 and part(&"air_filter").health < 90, "air filter after 500 km: %.0f%%" % part(&"air_filter").health)
	check(part(&"engine").health > 98, "engine after 500 km: %.0f%%" % part(&"engine").health)
	check(part(&"clutch").health != part(&"radiator").health, "parts wear independently")
	# Bald tire eventually punctures
	part(&"tire_fr").set_health(4)
	part(&"tire_fr").fault = &""
	var punctured := false
	for i in 400:
		car.condition.wear.tick(car, 0.1, 0.05)
		if part(&"tire_fr").fault == VehicleComponent.PUNCTURED:
			punctured = true
			break
	check(punctured, "bald tire punctures")
	# Windshield
	renew()
	car.condition.windshield_dirt = 0.8
	key(KEY_V, true)
	await seconds(2.0)
	key(KEY_V, false)
	check(car.condition.windshield_dirt < 0.1 and fluid(&"washer_fluid").level < 1.95, "V washes the windshield")
	fluid(&"washer_fluid").level = 0.0
	car.condition.windshield_dirt = 0.8
	await hold(KEY_V, 1.0)
	check(car.condition.windshield_dirt > 0.75, "no washing without fluid")


func suite_damage() -> void:
	var crash := func(position: Vector3, yaw: float, velocity: Vector3) -> void:
		renew()
		car.teleport(Transform3D(Basis(Vector3.UP, yaw), position))
		await seconds(0.3)
		car.parking_brake = false
		car.linear_velocity = velocity
		car._last_velocity = velocity
		await seconds(1.5)
	await crash.call(Vector3(-90, 0.02, -8), 0.0, Vector3(0, 0, -20))
	check(part(&"front_bumper").health < 30, "front crash wrecks the bumper (%.0f%%)" % part(&"front_bumper").health)
	check(part(&"radiator").health < 60, "and hits the radiator (%.0f%%)" % part(&"radiator").health)
	check(part(&"headlight_left").health < 20, "and the headlights")
	check(part(&"rear_bumper").health > 85 and part(&"tail_lights").health > 85, "rear stays intact (%.0f%%)" % part(&"rear_bumper").health)
	var hard := part(&"radiator").health
	await crash.call(Vector3(-90, 0.02, -8), 0.0, Vector3(0, 0, -6))
	check(part(&"radiator").health > hard + 15, "slower crash does less (%.0f%%)" % part(&"radiator").health)
	await crash.call(Vector3(-90, 0.02, -8), PI, Vector3(0, 0, -14))
	check(part(&"rear_bumper").health < 50 and part(&"radiator").health > 80, "reversing into a wall hits the rear")
	await crash.call(Vector3(-90, 0.02, -9), PI / 2, Vector3(0, 0, -14))
	var right := part(&"door_right").health
	check(right < 80 and part(&"door_left").health > right + 15, "side impact hits that side (left %.0f%%, right %.0f%%)" % [part(&"door_left").health, right])
	renew()
	car.teleport(Transform3D(Basis(Vector3.UP, EAST), STRIP))
	await seconds(1.0)
	check(car.condition.overall_health() > 99.9, "towing or parking causes no damage")
	await drive_from(STRIP, EAST)
	await hold(KEY_W, 6.0)
	await hold(KEY_S, 5.0)
	var bodywork := part(&"front_bumper").health + part(&"door_left").health + part(&"oil_pan").damage
	check(bodywork == 200.0, "normal driving causes no crash damage")


## Condition has to be felt in the driving itself.
func suite_effects() -> void:
	var stop_distance := func() -> float:
		await drive_from(STRIP, EAST)
		launch(16.7, 2)
		await seconds(0.1)
		var at := car.global_position
		key(KEY_S, true)
		await until(func() -> bool: return car.forward_speed() < 0.3, 15.0)
		key(KEY_S, false)
		return at.distance_to(car.global_position)
	var good: float = await stop_distance.call()
	part(&"brake_pads_front").set_health(5)
	part(&"brake_pads_rear").set_health(5)
	var worn: float = await stop_distance.call()
	check(worn > good * 1.5, "worn pads: 60-0 in %.0f m instead of %.0f m" % [worn, good])
	renew()
	fluid(&"brake_fluid").level = 0.03
	var dry: float = await stop_distance.call()
	check(dry > good * 2, "no brake fluid: %.0f m" % dry)
	renew()
	for corner in ComponentCatalog.CORNERS:
		part(StringName("tire_" + corner)).set_health(8)
	await seconds(0.1)
	check(car.wheels[0].grip_factor < 0.7, "bald tires lose grip (%.2f)" % car.wheels[0].grip_factor)
	renew()
	# Flat front left pulls to the left
	await drive_from(STRIP, EAST)
	part(&"tire_fl").fault = VehicleComponent.PUNCTURED
	await seconds(0.5)
	check(car.wheels[0].radius < 0.26 and car.global_basis.x.y > 0.005, "car leans on the flat tire")
	launch(16.0, 2)
	key(KEY_W, true)
	await seconds(2.0)
	key(KEY_W, false)
	check(car.global_position.z < -0.8, "punctured car pulls to the flat side (%.1f m)" % car.global_position.z)
	await hold(KEY_S, 4.0)
	renew()
	# Engine
	part(&"engine").set_health(40)
	await seconds(0.1)
	check(absf(car.engine.power - 0.75) < 0.03, "engine at 40%% gives %.0f%% power" % (car.engine.power * 100))
	part(&"engine").set_health(10)
	await seconds(0.2)
	check(car.engine.misfire_rate > 1.0 and (car.get_node("Effects") as VehicleEffects).is_smoking(), "engine at 10%% misfires and smokes")
	check(car.condition.lamp(&"check"), "check engine lamp")
	renew()
	part(&"clutch").set_health(0)
	await drive_from(STRIP, EAST)
	await hold(KEY_W, 4.0)
	var slipping := kmh()
	await hold(KEY_S, 3.0)
	renew()
	await drive_from(STRIP, EAST)
	await hold(KEY_W, 4.0)
	check(slipping < kmh() * 0.75, "burnt clutch slips: %.0f instead of %.0f km/h" % [slipping, kmh()])
	await hold(KEY_S, 4.0)
	part(&"transmission").set_health(5)
	await seconds(0.1)
	check(car.gearbox.shift_time > 0.9 and car.drive_efficiency < 0.65, "bad gearbox shifts slowly and wastes power")
	renew()
	# Glass and lights
	part(&"windshield").set_health(40)
	part(&"window_left").set_health(5)
	part(&"headlight_left").set_health(0)
	car.headlights = true
	await seconds(0.2)
	check(car.model.glass[&"windshield"].material_overlay != null, "windshield shows cracks")
	check(not car.model.glass[&"window_left"].visible and car.model.glass[&"window_right"].visible, "left window is gone, right one is not")
	check(car.model.headlight_lamps[0].light_energy == 0.0 and car.model.headlight_lamps[1].light_energy > 5.0, "only the broken headlight is dark")
	part(&"hood").set_health(5)
	launch(20.0, 3)
	await seconds(0.5)
	check(car.model.panels[&"hood"].is_open, "wrecked hood flies open at speed")


func suite_persist() -> void:
	SaveGame.path = "user://test_save_%d.json" % OS.get_process_id()
	SaveGame.erase()
	check(SaveGame.read().is_empty(), "no save yet")
	part(&"engine").add_wear(20)
	part(&"engine").add_damage(13)
	part(&"tire_rr").fault = VehicleComponent.PUNCTURED
	fluid(&"engine_oil").level = 1.25
	fluid(&"fuel").level = 17.5
	fluid(&"fuel").condition = 0.6
	car.condition.cooling.temperature = 88.0
	car.condition.odometer_km = 150001.5
	var spot := Transform3D(Basis(Vector3.UP, 1.0), Vector3(-100, 0.02, 1))
	car.teleport(spot)
	await seconds(0.3)
	player.place(Vector3(-103, 0.05, 1), car.global_position)
	main.save()
	main.queue_free()
	await seconds(0.3)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	car = main.car
	player = main.player
	await seconds(0.5)
	var engine := part(&"engine")
	check(absf(engine.wear - 20) < 0.01 and absf(engine.damage - 13) < 0.01, "engine wear and damage are restored")
	check(part(&"tire_rr").fault == VehicleComponent.PUNCTURED, "puncture is restored")
	check(absf(fluid(&"engine_oil").level - 1.25) < 0.01 and absf(fluid(&"fuel").level - 17.5) < 0.01, "fluid levels are restored")
	check(absf(fluid(&"fuel").condition - 0.6) < 0.01, "fuel quality is restored")
	check(absf(car.condition.odometer_km - 150001.5) < 0.1 and car.condition.cooling.temperature > 85, "odometer and temperature are restored")
	check(car.global_position.distance_to(spot.origin) < 0.3, "car is where it was left")
	check(player.global_position.distance_to(Vector3(-103, 0, 1)) < 0.4, "player is where they were")
	# Saves from before repairs existed lack these entries
	var old := SaveGame.read()
	for key_name: String in ["inventory", "held", "storage", "wallet", "jobs"]:
		old.erase(key_name)
	old["car"].erase("jack")
	for entry: Dictionary in old["car"]["condition"]["parts"].values():
		entry.erase("step")
	carry(InventoryItem.Kind.TOOL, &"wrench")
	main.load_state(old)
	await seconds(0.3)
	check(car.condition.parts.values().all(func(item: VehicleComponent) -> bool: return item.is_fitted()) and car.jack_corner < 0 \
			and player.inventory.items.is_empty() and absf(part(&"engine").wear - 20) < 0.01, "saves from Phase 2 still load")
	check(player.wallet.balance == Wallet.START and PriceList.STARTER_TOOLS.all(main.storage.has_tool), "and get the starting money and basic tools")
	# Saves from Phase 3 bring their own tools; the jack may be under the car
	old["car"]["jack"] = 1
	old["inventory"] = [InventoryItem.create(InventoryItem.Kind.TOOL, &"wrench").to_dict()]
	main.load_state(old)
	check(car.jack_corner == 1 and not main.storage.has_tool(&"jack") and not main.storage.has_tool(&"wrench") \
			and main.storage.has_tool(&"tire_iron"), "Phase 3 saves only get the tools they lack")
	car.lower_jack(true)
	# Saving from the seat puts the player beside the car
	player.place(car.to_global(Vector3(-1.5, 0.05, 0)), car.global_position)
	await seconds(0.1)
	await tap(KEY_F)
	await seconds(1.5)
	main.save()
	var feet: Array = SaveGame.read()["player"]
	check(player.state == Player.State.DRIVING and feet.size() == 3 and absf(car.to_local(Vector3(feet[0], feet[1], feet[2])).x) > 1.0, "saving while driving works")
	# Damaged file falls back to the backup
	var file := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	file.store_string("{ broken")
	file.close()
	check(not SaveGame.read().is_empty(), "unreadable save falls back to the backup")
	# Roadside assistance rescues a total wreck
	for item: VehicleComponent in car.condition.parts.values():
		item.set_health(0)
	for item: VehicleFluid in car.condition.fluids.values():
		item.level = 0.0
	car.condition.electrical.charge = 0.0
	await seconds(0.2)
	await tap(KEY_E)
	await seconds(1.0)
	check(not car.engine.is_running(), "total wreck does not start")
	main.tow_home()
	await seconds(0.3)
	await tap(KEY_E)
	await seconds(3.5)
	check(car.engine.is_running(), "after roadside assistance it starts")
	await hold(KEY_W, 4.0)
	check(car.speed_kmh() > 8.0, "and drives (%.0f km/h)" % car.speed_kmh())
	check(part(&"engine").health <= 45.0 and part(&"hood").health == 0.0, "but it is not repaired for free")
	SaveGame.erase()
	check(not FileAccess.file_exists(SaveGame.path), "start over removes the save")
	SaveGame.path = ""


## Cost of the vehicle simulation; at 120 ticks per second the budget per tick is small.
func suite_perf() -> void:
	await drive_from(STRIP, EAST)
	var dt := 1.0 / 120.0
	var cost := func(work: Callable) -> float:
		var begin := Time.get_ticks_usec()
		for i in 600:
			work.call()
		return (Time.get_ticks_usec() - begin) / 600.0
	var condition: float = cost.call(func() -> void: car.condition.tick(car, dt))
	var problems: float = cost.call(func() -> void: car.condition._find_problems(car))
	var visuals: float = cost.call(func() -> void: car._update_model(dt))
	var drivetrain: float = cost.call(func() -> void: car._update_drivetrain(dt))
	var suspension: float = cost.call(func() -> void: car._update_suspension(dt))
	print("  us per call: condition %.0f (problem scan %.0f), visuals %.0f, drivetrain %.0f, suspension %.0f" % [condition, problems, visuals, drivetrain, suspension])
	var total := condition + visuals + drivetrain + suspension
	check(total < 1200.0, "vehicle costs %.0f us per tick" % total)


# --- Phase 3: working on the car --------------------------------------------

func suite_inventory() -> void:
	var bag := player.inventory
	check(bag.items.is_empty(), "starts with empty pockets")
	player.place(main.world.garage.to_global(Vector3(4.3, 0.05, -2.9)), main.world.garage.to_global(Vector3(5.6, 1.4, -2.9)))
	await seconds(0.3)
	check("storage" in main.hud.prompt_text, "shelves offer the storage")
	await tap(KEY_E)
	var screen := main.inventory_screen
	check(screen.visible and screen.at_storage and get_tree().paused, "E opens the storage and pauses the game")
	screen.take_all()
	check(bag.items.size() == PriceList.STARTER_TOOLS.size() and main.storage.items.is_empty(), "takes the %d basic tools" % bag.items.size())
	all_tools()
	carry(InventoryItem.Kind.PART, &"battery")
	carry(InventoryItem.Kind.PART, &"tire_rr")
	check(bag.items[-1].label() == "Tire (new)", "one kind of tire for all corners")
	var used := carry(InventoryItem.Kind.PART, &"radiator")
	used.damage = 40
	screen.put_away(used)
	check(main.storage.items == [used] and used not in bag.items, "used parts are kept in storage")
	screen.put_away(bag.find(InventoryItem.Kind.PART, &"battery"))
	check(main.storage.items.size() == 2, "new parts are kept as well")
	screen.take_stored(main.storage.items[1])
	screen.take_stored(used)
	check(main.storage.items.is_empty() and used in bag.items and used.health() == 60.0, "takes the used part back unchanged")
	await tap(KEY_ESCAPE)
	check(not screen.visible and not get_tree().paused and not main.pause_menu.visible, "Esc closes the screen only")
	await tap(KEY_TAB)
	check(screen.visible and not screen.at_storage, "Tab opens the inventory anywhere")
	await tap(KEY_TAB)
	check(not screen.visible, "Tab closes it")
	bag.hold(null)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	Input.parse_input_event(wheel)
	Input.flush_buffered_events()
	await seconds(0.1)
	check(bag.held == bag.items[0] and player.hands._model != null, "mouse wheel takes the first item in hand")
	for item in bag.items.duplicate():
		bag.hold(item)
	for id: StringName in ItemCatalog.FLUIDS:
		carry(InventoryItem.Kind.FLUID, id, true)
	for id: StringName in ComponentCatalog.PARTS:
		carry(InventoryItem.Kind.PART, id, true)
	for id: StringName in ItemCatalog.CONSUMABLES:
		carry(InventoryItem.Kind.CONSUMABLE, id, true)
	await seconds(0.1)
	check(player.hands.get_children().size() >= 4, "every item can be held")
	# Crouching
	player.place(Vector3(-60, 0.05, 2), Vector3(-100, 1.6, 2))
	await tap(KEY_C)
	await seconds(0.5)
	check(player.crouching and player.camera.global_position.y - player.global_position.y < 0.8, "C crouches")
	await tap(KEY_C)
	await seconds(0.5)
	check(not player.crouching and player.is_on_floor(), "and stands up again")
	# Inspection
	await tap(KEY_I)
	check(not main.inspection_screen.visible, "nothing to inspect far from the car")
	player.place(car.to_global(Vector3(-1.5, 0.05, 0)), car.global_position)
	await seconds(0.2)
	part(&"radiator").set_health(20)
	part(&"tire_fl").fault = VehicleComponent.PUNCTURED
	fluid(&"engine_oil").level = 0.5
	await tap(KEY_I)
	var view := main.inspection_screen
	check(view.visible and view.car == car, "I inspects the car")
	var ids := view.listed_parts().map(func(p: VehicleComponent) -> StringName: return p.id)
	check(ids.size() == 2 and &"radiator" in ids and &"tire_fl" in ids, "lists exactly what needs work: %s" % [ids])
	var listed := 0
	for i in range(1, 6):
		view.select_tab(i)
		listed += view.listed_parts().size()
	view.select_tab(6)
	check(listed == 46, "all %d parts appear in the categories" % listed)
	for id: StringName in ComponentCatalog.PARTS:
		view.select(id)
	check(view.has_scanner(), "scanner gives exact figures")
	bag.remove(bag.find(InventoryItem.Kind.TOOL, &"scanner"))
	view.select(&"radiator")
	check(not view.has_scanner(), "without it only rough states")
	await tap(KEY_I)
	check(not view.visible, "I closes it")


## Battery swap from start to finish, with all the ways to get it wrong.
func suite_battery() -> void:
	car.teleport(Transform3D(Basis(Vector3.UP, EAST), STRIP))
	await seconds(0.5)
	var service := car.service
	part(&"battery").set_health(30)
	car.condition.electrical.charge = 0.3
	check(not await reach(service.part_points[&"battery"]), "battery is out of reach under the closed hood")
	car.model.panels[&"hood"].set_open(true)
	await seconds(0.7)
	check(await reach(service.part_points[&"battery"]), "open hood gives access")
	check("You need: Wrench" in main.hud.prompt_text, "prompt names the missing tool")
	check(not await work() and part(&"battery").service_step == 0, "nothing happens without the tool")
	all_tools()
	key(KEY_E, true)
	await seconds(0.5)
	check(player.inventory.holds(InventoryItem.Kind.TOOL, &"wrench"), "E takes the carried wrench in hand")
	key(KEY_E, false)
	await seconds(1.5)
	check(part(&"battery").service_step == 0, "letting go early does not finish the step")
	check(await work() and part(&"battery").service_step == 1, "holding E undoes the terminals")
	check(part(&"battery").health == 0.0 and part(&"battery").status() == "Loose", "loose battery counts as not fitted")
	car.engine.start()
	await seconds(1.5)
	check(not car.engine.is_running(), "engine does not start with loose terminals")
	car.engine.stop()
	check(await finish(&"battery", false), "battery comes out")
	var old := player.inventory.find(InventoryItem.Kind.PART, &"battery")
	check(old != null and absf(old.health() - 30) < 0.5 and absf(old.charge - 0.3) < 0.05, "the old one is in the inventory, still worn")
	check(not (car.model.part_nodes[&"battery"][0] as Node3D).visible, "and gone from the engine bay")
	player.inventory.remove(old)
	check(await reach(service.part_points[&"battery"]) and not await work(), "cannot fit a battery you do not have")
	player.inventory.add(old)
	carry(InventoryItem.Kind.PART, &"battery")
	check(await finish(&"battery", true), "new battery goes in")
	check(part(&"battery").health > 99 and car.condition.electrical.charge > 0.95, "healthy and charged")
	check(old in player.inventory.items, "the better one of the two was used")
	car.engine.start()
	await seconds(1.5)
	check(car.engine.is_running(), "engine starts again")
	check(await reach(service.part_points[&"radiator"]) and not await work(), "no work on a running engine")
	car.engine.stop()
	await seconds(1.0)
	car.condition.cooling.temperature = 95.0
	check(not await work() and "too hot" in main.hud.prompt_text, "hot radiator stays closed")
	player.inventory.hold_by_id(InventoryItem.Kind.TOOL, &"multimeter")
	check(await reach(service.part_points[&"battery"]) and "voltage" in main.hud.prompt_text, "multimeter measures the battery")
	# Refit the used one by holding it
	player.inventory.hold(null)
	check(await finish(&"battery", false), "battery comes out again")
	player.inventory.hold(old)
	check(await finish(&"battery", true) and absf(part(&"battery").health - 30) < 0.5, "a held part wins over a better one in the bag")


func suite_wheels() -> void:
	car.teleport(Transform3D(Basis(Vector3.UP, EAST), STRIP))
	await seconds(0.5)
	var service := car.service
	all_tools()
	var resting := car.global_transform
	check(await jack(0), "jack lifts the front left corner")
	check(not player.inventory.has_tool(&"jack"), "the jack is under the car")
	check(not car.wheels[0].grounded and car.wheels[1].grounded and car.wheels[3].grounded, "front left hangs free, the right side stands")
	player.place(car.to_global(Vector3(-1.6, 0.05, 0)), car.global_position + Vector3.UP)
	await tap(KEY_F)
	await seconds(0.5)
	check(player.state == Player.State.ON_FOOT, "cannot drive on the jack")
	part(&"tire_fl").set_health(12)
	part(&"brake_pads_front").set_health(8)
	part(&"brake_discs_front").set_health(30)
	check(await finish(&"tire_fl", false), "wheel comes off")
	check(not car.model.wheel_nodes[0].visible and car.model.hub_nodes[0].visible, "hub is visible behind it")
	check(await reach(service.jack_handle) and not await work(), "cannot lower the car without the wheel")
	check(await reach(service.part_points[&"brake_discs_front"]) and "Take out" in main.hud.prompt_text, "pads are in front of the disc")
	check(await finish(&"brake_pads_front", false) and await finish(&"brake_discs_front", false), "pads and disc come out")
	carry(InventoryItem.Kind.PART, &"brake_pads_front")
	carry(InventoryItem.Kind.PART, &"brake_discs_front")
	carry(InventoryItem.Kind.PART, &"tire_fl")
	check(await reach(service.part_points[&"brake_pads_front"]) and not await work(), "pads cannot go in before the disc")
	check(await finish(&"brake_discs_front", true) and await finish(&"brake_pads_front", true), "new disc and pads go in")
	player.inventory.hold_by_id(InventoryItem.Kind.PART, &"tire_fl")
	check(await finish(&"tire_fl", true) and part(&"tire_fl").health > 99, "new wheel goes on")
	check(await unjack(), "car comes down")
	check(player.inventory.has_tool(&"jack"), "jack is back in the inventory")
	await seconds(1.0)
	check(car.global_position.distance_to(resting.origin) < 0.05 and car.global_basis.y.y > 0.999, "it stands where it stood")
	check(car.condition.overall_health() > 98, "lifting and lowering does no damage (%.1f%%)" % car.condition.overall_health())
	await drive_from(car.global_position, EAST)
	await hold(KEY_W, 4.0)
	check(kmh() > 30, "and it drives (%.0f km/h)" % kmh())
	await hold(KEY_S, 3.0)
	await tap(KEY_E)
	await tap(KEY_F)
	await seconds(1.8)
	# Tire plug
	part(&"tire_rr").set_health(60)
	part(&"tire_rr").fault = VehicleComponent.PUNCTURED
	check(await jack(3), "rear right goes up")
	carry(InventoryItem.Kind.CONSUMABLE, &"tire_plug", true)
	check(await reach(service.part_points[&"tire_rr"]) and await work(), "tire plug can be used")
	check(part(&"tire_rr").fault == &"" and absf(part(&"tire_rr").health - 60) < 1.0, "puncture is closed, tread is unchanged")
	check(await finish(&"tire_rr", false), "wheel off again")
	main.tow_home()
	await seconds(0.5)
	check(car.jack_corner < 0 and part(&"tire_rr").is_fitted() and player.inventory.has_tool(&"jack"), "roadside assistance sorts out a half-finished job")


## Worn brake pads: found from the inspection screen, reached from either side, and guided there.
func suite_find_brakes() -> void:
	car.teleport(Transform3D(Basis(Vector3.UP, EAST), STRIP))
	await seconds(0.5)
	var service := car.service
	var guide := service.guide
	var view := main.inspection_screen
	part(&"brake_pads_front").set_health(20)
	check(await reach(service.jack_points[1]) and "front brake pads" in main.hud.prompt_text, "the wheel says that worn pads are behind it")
	check(await reach(service.jack_points[2]) and "front brake pads" not in main.hud.prompt_text, "the rear wheel does not")
	view.show_car(car)
	view.select(&"brake_pads_front")
	var texts := func() -> String: return "\n".join(view._detail.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	check("front left or front right" in texts.call(), "inspection names the wheels")
	for button: Button in view._detail.find_children("*", "Button", true, false):
		if button.text == "Show me on the car":
			button.pressed.emit()
			break
	check(not view.visible and guide.id == &"brake_pads_front", "the arrow starts and the screen closes")
	# Right side: the closest corner is offered
	player.place(car.to_global(Vector3(2.0, 0.05, -1.2)), car.global_position)
	await seconds(0.3)
	check(guide.visible and "You need: " in guide.text() and "Jack up" in guide.text(), "first the jack is missing")
	check(guide.global_position.distance_to(service.jack_points[1].to_global(service.jack_points[1].focus)) < 0.05, "the arrow is at the closest front wheel")
	all_tools()
	await seconds(0.1)
	check("With: " in guide.text(), "then it is in the bag")
	check(await jack(1), "jacks up the front right corner")
	check("behind this wheel" in guide.text(), "next is the wheel")
	check(await finish(&"tire_fr", false), "the wheel comes off")
	await seconds(0.1)
	var pads := service.other_side_points[&"brake_pads_front"]
	check("Open the caliper" in guide.text() and guide.global_position.distance_to(pads.to_global(pads.focus)) < 0.05, "then the caliper of this side")
	check(service.part_points[&"brake_pads_front"].prompt() == "", "the left side stays out of reach")
	for i in 2:
		check(await reach(pads) and await work(), "removing the pads from the right, step %d" % (i + 1))
	await seconds(0.1)
	check("parts shop" in guide.text(), "then new pads are needed")
	carry(InventoryItem.Kind.PART, &"brake_pads_front", true)
	for i in 2:
		check(await reach(pads) and await work(), "fitting the new pads, step %d" % (i + 1))
	check(part(&"brake_pads_front").is_fitted() and part(&"brake_pads_front").health > 99, "both sides have new pads")
	check(guide.id == &"" and not guide.visible, "the arrow is gone when the job is done")
	player.inventory.hold_by_id(InventoryItem.Kind.PART, &"tire_fl")
	check(await finish(&"tire_fr", true) and await unjack(), "wheel on, car down")
	# Every part can be shown, from any state of the car
	var shown := 0
	for id: StringName in ComponentCatalog.PARTS:
		var step := service.next_step(id, player.global_position)
		if step.text != "" and car.to_local(step.at).length() < 3.5:
			shown += 1
	check(shown == ComponentCatalog.PARTS.size(), "the arrow knows all %d parts" % shown)
	check("hood" in service.next_step(&"battery", Vector3.ZERO).text and "caliper" not in service.next_step(&"brake_discs_rear", Vector3.ZERO).text, "with the way to them")
	check(await jack(2), "rear left goes up")
	check("Lower the car" in service.next_step(&"brake_pads_front", Vector3.ZERO).text, "the wrong corner is up")
	await finish(&"tire_rl", false)
	check("Open the caliper" in service.next_step(&"brake_discs_rear", Vector3.ZERO).text, "pads come before the disc")
	guide.start(&"brake_pads_rear")
	view.show_car(car)
	view.select(&"brake_pads_rear")
	view._toggle_guide()
	check(guide.id == &"" and view.visible, "and it can be switched off")
	view.close()


func suite_fluids() -> void:
	car.teleport(Transform3D(Basis(Vector3.UP, EAST), STRIP))
	await seconds(0.5)
	var service := car.service
	all_tools()
	fluid(&"engine_oil").level = 2.5
	fluid(&"engine_oil").condition = 0.1
	check(await jack(0), "car is up")
	player.inventory.remove(player.inventory.find(InventoryItem.Kind.TOOL, &"drain_pan"))
	check(await reach(service.drain_point) and not await work(), "no oil change without the drain pan")
	all_tools()
	check(await reach(service.drain_point) and await work() and fluid(&"engine_oil").level == 0.0, "old oil drains out")
	carry(InventoryItem.Kind.PART, &"oil_filter")
	part(&"oil_filter").set_health(10)
	check(await finish(&"oil_filter", false) and await finish(&"oil_filter", true), "oil filter is replaced")
	check(await unjack(), "car is down")
	car.model.panels[&"hood"].set_open(true)
	await seconds(0.7)
	check(await reach(service.fill_points[&"engine_oil"]) and not await work(), "no oil to fill in yet")
	var can := carry(InventoryItem.Kind.FLUID, &"oil_10w40")
	check(await work(12.0), "oil is poured in while E is held")
	check(fluid(&"engine_oil").fraction() > 0.99 and fluid(&"engine_oil").condition > 0.99, "full and fresh")
	check(absf(can.litres - 0.5) < 0.05, "the can keeps the rest (%.2f L)" % can.litres)
	fluid(&"engine_oil").level = 0.0
	player.inventory.remove(can)
	carry(InventoryItem.Kind.FLUID, &"oil_5w30")
	check(await work(12.0) and absf(fluid(&"engine_oil").condition - 0.75) < 0.01, "the wrong grade protects less")
	for data: Array in [[&"coolant", &"coolant"], [&"brake_fluid", &"brake_fluid"], [&"transmission_fluid", &"transmission_fluid"],
			[&"washer_fluid", &"washer_fluid"], [&"fuel", &"fuel"]]:
		fluid(data[0]).level = fluid(data[0]).capacity * 0.5
		var before := fluid(data[0]).level
		var bottle := carry(InventoryItem.Kind.FLUID, data[1])
		var litres := bottle.litres
		check(await reach(service.fill_points[data[0]]) and await work(14.0) and fluid(data[0]).level > before + 0.2, "%s is filled up" % fluid(data[0]).display_name)
		check(absf((litres - bottle.litres) - (fluid(data[0]).level - before)) < 0.02, "  nothing appears or vanishes")
	# Repairs
	part(&"radiator").set_health(30)
	var sealant := carry(InventoryItem.Kind.CONSUMABLE, &"sealant", true)
	check(await reach(service.part_points[&"radiator"]) and await work(), "leaking radiator is sealed")
	check(absf(part(&"radiator").health - 65) < 0.5 and sealant not in player.inventory.items, "to 65%, and the sealant is used up")
	carry(InventoryItem.Kind.CONSUMABLE, &"sealant", true)
	check(not await work(), "nothing more to seal")
	part(&"radiator").set_health(2)
	check(not await work() and "replaced" in main.hud.prompt_text, "a destroyed radiator has to be replaced")
	part(&"door_right").set_health(40)
	carry(InventoryItem.Kind.CONSUMABLE, &"filler", true)
	check(await reach(service.part_points[&"door_right"]) and await work() and part(&"door_right").health > 89, "dented door is repaired")


## Every part must really be removable and replaceable from where a player can stand.
func _swap_all(ids: Array) -> void:
	for id: StringName in ids:
		part(id).set_health(40)
		player.inventory.items.clear()
		player.inventory.held = null
		all_tools()
		if car.jack_corner >= 0:
			player.inventory.remove(player.inventory.find(InventoryItem.Kind.TOOL, &"jack"))
		var tool: StringName = ServiceCatalog.removal(id)[0][1]
		if tool != ServiceCatalog.HAND:
			player.inventory.hold_by_id(InventoryItem.Kind.TOOL, tool)
		var out := await finish(id, false)
		var found := player.inventory.find(InventoryItem.Kind.PART, id)
		var hidden: bool = car.model.part_nodes[id].all(func(node: Node3D) -> bool: return not node.visible)
		player.inventory.items.erase(found)
		carry(InventoryItem.Kind.PART, id)
		var back := await finish(id, true)
		check(out and back and found != null and hidden and part(id).health > 99, "%s can be replaced" % part(id).display_name)


func _prepare_swaps(panels: Array) -> void:
	car.teleport(Transform3D(Basis(Vector3.UP, EAST), STRIP))
	all_tools()
	for id: StringName in panels:
		car.model.panels[id].set_open(true)
	await seconds(0.8)


func _parts_with(access: Array) -> Array:
	return ComponentCatalog.PARTS.keys().filter(func(id: StringName) -> bool: return ServiceCatalog.access(id) in access)


func suite_swap_bay() -> void:
	await _prepare_swaps([&"hood", &"trunk", &"driver_door"])
	await _swap_all(_parts_with([ServiceCatalog.HOOD, ServiceCatalog.TRUNK, ServiceCatalog.DOOR]))


func suite_swap_body() -> void:
	await _prepare_swaps([])
	await _swap_all(_parts_with([ServiceCatalog.OUTSIDE]))


func suite_swap_under() -> void:
	await _prepare_swaps([])
	check(await jack(0), "car is up")
	var ids := _parts_with([ServiceCatalog.UNDER])
	ids.erase(&"clutch")
	await _swap_all(ids)
	check(await finish(&"transmission", false), "transmission out")
	await _swap_all([&"clutch"])


func suite_swap_corners() -> void:
	await _prepare_swaps([])
	for corner in 4:
		var key_name := ComponentCatalog.CORNERS[corner]
		all_tools()
		check(await jack(corner), "corner %s is up" % key_name)
		await _swap_all([StringName("tire_" + key_name)])
		player.inventory.hold_by_id(InventoryItem.Kind.TOOL, &"tire_iron")
		await finish(StringName("tire_" + key_name), false)
		await _swap_all([StringName("suspension_" + key_name)])
		if corner % 2 == 0:
			var axle := "front" if corner == 0 else "rear"
			var pads := StringName("brake_pads_" + axle)
			await _swap_all([pads])
			await finish(pads, false)
			await _swap_all([StringName("brake_discs_" + axle)])
			carry(InventoryItem.Kind.PART, pads)
			await finish(pads, true)
		carry(InventoryItem.Kind.PART, &"tire_fl", true)
		check(await finish(StringName("tire_" + key_name), true) and await unjack(), "corner %s is down again" % key_name)


## Missing parts have consequences, and a half-finished job survives saving.
func suite_unfitted() -> void:
	SaveGame.path = "user://test_save_%d.json" % OS.get_process_id()
	SaveGame.erase()
	all_tools()
	var missing := func(id: StringName) -> void:
		renew()
		part(id).service_step = ServiceCatalog.removal(id).size()
		PerformanceModel.apply(car)
	for id: StringName in [&"engine", &"spark_plugs", &"fuel_pump", &"battery", &"starter"]:
		missing.call(id)
		car.condition.tick(car, 0.05)
		car.engine.start()
		await seconds(1.6)
		check(not car.engine.is_running(), "no start without: %s" % part(id).display_name)
		car.engine.stop()
	missing.call(&"clutch")
	check(car.clutch_capacity == 0.0, "no drive without a clutch")
	missing.call(&"brake_pads_front")
	check(car.brake_factor_front == 0.0 and car.brake_factor_rear > 0.9, "no front brakes without pads")
	missing.call(&"steering")
	check(car.steer_authority == 0.0, "no steering without the steering gear")
	renew()
	car.engine.start()
	await seconds(1.5)
	part(&"oil_filter").service_step = 1
	await seconds(10.0)
	check(fluid(&"engine_oil").level < 2.5, "oil is pumped out without a filter (%.1f L left)" % fluid(&"engine_oil").level)
	car.engine.stop()
	renew()
	# Save with the car on the jack and the wheel off
	var spot := Transform3D(Basis(Vector3.UP, EAST), Vector3(-100, 0.02, 1))
	car.teleport(spot)
	await seconds(0.5)
	check(await jack(0) and await finish(&"tire_fl", false), "wheel is off")
	part(&"brake_pads_front").service_step = 1
	var worn := carry(InventoryItem.Kind.PART, &"radiator", true)
	worn.damage = 33
	main.storage.items.clear()  # the basic tools
	main.storage.add(InventoryItem.create(InventoryItem.Kind.FLUID, &"coolant"))
	main.storage.items[0].litres = 1.5
	var count := player.inventory.items.size()
	player.set_crouching(false)
	await seconds(0.2)
	main.save()
	main.queue_free()
	await seconds(0.3)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	car = main.car
	player = main.player
	await seconds(0.5)
	check(car.is_lifted() and not part(&"tire_fl").is_installed() and part(&"brake_pads_front").status() == "Loose", "unfinished job is still there")
	check(player.inventory.items.size() == count and not player.inventory.has_tool(&"jack"), "all %d items are still carried" % count)
	check(player.inventory.held != null and absf(player.inventory.held.health() - 67) < 0.1, "with the same item in hand")
	check(main.storage.items.size() == 1 and absf(main.storage.items[0].litres - 1.5) < 0.01, "storage is kept")
	player.inventory.hold_by_id(InventoryItem.Kind.PART, &"tire_fl")
	check(await finish(&"tire_fl", true) and await unjack(), "job can be finished after loading")
	check(car.global_position.distance_to(spot.origin) < 0.1, "car is where it was")
	SaveGame.erase()
	SaveGame.path = ""


# --- Phase 4: money ---------------------------------------------------------

## Wallet arithmetic, price table and the tab.
func suite_money() -> void:
	check(Wallet.money(123456789) == "$1,234,567.89" and Wallet.money(-5) == "-$0.05", "money is written as %s" % Wallet.money(123456789))
	var purse := Wallet.new()
	check(purse.balance == Wallet.START and not purse.pay(Wallet.START + 1, "x") and purse.balance == Wallet.START, "cannot spend more than there is")
	check(purse.charge(Wallet.START + 5000, "bill") == Wallet.START + 5000 and purse.balance == 0 and purse.debt == 5000, "an unavoidable bill goes on the tab")
	purse.advance(1000, "parts")
	check(purse.balance == 1000 and purse.debt == 5000, "advances for parts are not taken away")
	purse.earn(7000, "work")
	check(purse.balance == 3000 and purse.debt == 0, "income pays the tab off first")
	purse.balance = 0
	check(purse.charge(90000, "tow", 50000) == 50000 and purse.debt == 50000, "the tab for towing is limited")
	check(purse.charge(6000, "tow", 50000) == 0 and purse.debt == 50000, "beyond that help is free")
	for i in 60:
		purse.earn(1, "n%d" % i)
	check(purse.history.size() == Wallet.HISTORY, "the books keep the last %d entries" % purse.history.size())
	var copy := Wallet.new()
	copy.from_dict(JSON.parse_string(JSON.stringify(purse.to_dict())))
	check(copy.balance == purse.balance and copy.debt == purse.debt and copy.history == purse.history, "wallet survives saving")
	# Every item has a price, and trading it back and forth never makes money
	var priced := 0
	var bad := PackedStringArray()
	for data: Array in [[InventoryItem.Kind.TOOL, ItemCatalog.TOOLS], [InventoryItem.Kind.PART, ComponentCatalog.PARTS],
			[InventoryItem.Kind.FLUID, ItemCatalog.FLUIDS], [InventoryItem.Kind.CONSUMABLE, ItemCatalog.CONSUMABLES]]:
		for id: StringName in data[1]:
			if id == ItemCatalog.NOZZLE:
				continue
			var item := InventoryItem.create(data[0], id)
			var price := PriceList.buy(data[0], id)
			priced += 1
			if price <= 0 or PriceList.sell(item) >= price:
				bad.append(id)
			if data[0] == InventoryItem.Kind.PART:
				item.wear = 100.0 - PriceList.USED_HEALTH
				if PriceList.sell(item) >= PriceList.used_part(id):
					bad.append(id)
				item.wear = 100.0 - VehicleCondition.PATCHED_HEALTH
				if PriceList.sell(item) >= PriceList.part(id) * PriceList.PATCH_SHARE * 0.45:
					bad.append(id)
	check(priced == 46 + ItemCatalog.TOOLS.size() + ItemCatalog.FLUIDS.size() - 1 + ItemCatalog.CONSUMABLES.size() and bad.is_empty(),
			"%d items are priced without a way to cheat %s" % [priced, bad])
	# Towing is billed in the real game
	var wallet := player.wallet
	player.place(Vector3(-60, 0.05, 2), Vector3(-100, 1.6, 2))
	car.teleport(Transform3D(Basis.IDENTITY, Vector3(-100, 0.02, 0)))
	await seconds(0.3)
	var before := wallet.balance
	main.tow_home()
	check(before - wallet.balance == PriceList.CALLOUT, "towing a sound car costs the call-out only: %s" % Wallet.money(before - wallet.balance))
	part(&"engine").set_health(0)
	await seconds(0.2)
	var expected := PriceList.tow(car.condition)
	main.tow_home()
	check(expected > PriceList.CALLOUT + 20000 and wallet.debt == expected - (before - PriceList.CALLOUT) and wallet.balance == 0,
			"a dead engine costs %s, the rest is on the tab" % Wallet.money(expected))
	check(part(&"engine").health == VehicleCondition.PATCHED_HEALTH, "help comes without money too")
	await seconds(0.3)
	check("On your tab" in main.hud._money.text, "HUD shows '%s'" % main.hud._money.text.replace("\n", " | "))
	await tap(KEY_ESCAPE)
	check(Wallet.money(PriceList.CALLOUT) in main.pause_menu._tow.text, "menu shows the price: %s" % main.pause_menu._tow.text)
	await tap(KEY_ESCAPE)


## Drives to both stations, fills up by hand and pays.
func suite_station() -> void:
	var wallet := player.wallet
	var town := main.world.stations[0]
	# From the road onto the forecourt under the car's own power
	await drive_from(Vector3(70, 0.02, -2.2), EAST)
	key(KEY_W, true)
	await until(func() -> bool: return car.global_position.x > 74.0, 6.0)
	key(KEY_W, false)
	key(KEY_A, true)
	key(KEY_W, true)
	var reached := await until(func() -> bool: return car.global_position.z < -7.5, 8.0)
	key(KEY_A, false)
	key(KEY_W, false)
	await hold(KEY_S, 1.0)
	check(reached >= 0.0 and main.world.surfaces.kind_at(car.global_position) == SurfaceMap.Kind.CONCRETE and part(&"front_bumper").health > 99.0,
			"drives onto the forecourt (%.0f, %.0f)" % [car.global_position.x, car.global_position.z])
	if car.engine.is_running():
		await tap(KEY_E)
	await until(func() -> bool: return absf(kmh()) < 0.5, 5.0)
	await tap(KEY_F)
	await seconds(1.5)
	check(player.state == Player.State.ON_FOOT, "gets out")
	for data: Array in [[town, 0], [main.world.stations[1], 1]]:
		var station: FuelStation = data[0]
		var spot := station.global_transform * Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(station.PUMPS[data[1]] + 0.8, 0.02, 2.5))
		car.teleport(spot)
		fluid(&"fuel").level = 10.0
		wallet.balance = 20000
		await seconds(0.4)
		check(car.global_basis.y.y > 0.999 and car.linear_velocity.length() < 0.1, "%s: car stands at the pump" % station.brand)
		var pump := station.points[data[1]]
		player.place(station.to_global(Vector3(station.PUMPS[data[1]], 0.2, 1.15)), pump.to_global(pump.focus))
		await seconds(0.3)
		check("take the fuel nozzle" in main.hud.prompt_text and Wallet.money(station.price) in main.hud.prompt_text, "offers fuel at %s" % Wallet.money(station.price))
		await tap(KEY_E)
		check(player.inventory.held != null and player.inventory.held.is_borrowed(), "the nozzle is in the hand")
		check(await reach(car.service.fill_points[&"fuel"]), "the filler is reached with the hose")
		key(KEY_E, true)
		await seconds(3.0)
		key(KEY_E, false)
		await seconds(0.1)
		var got := fluid(&"fuel").level - 10.0
		var paid := 20000 - wallet.balance
		check(got > 4.0 and absf(paid - got * station.price) <= 2.0, "%.2f L cost %s" % [got, Wallet.money(paid)])
		check("%.1f L" % got in station._displays[data[1] * 2].text, "the pump display agrees")
		check(await reach(car.service.fill_points[&"fuel"]), "goes on filling")
		await work(40.0)
		check(fluid(&"fuel").fraction() > 0.99, "until the tank is full")
		player.place(station.to_global(Vector3(station.PUMPS[data[1]], 0.2, 1.15)), pump.to_global(pump.focus))
		await seconds(0.3)
		await tap(KEY_E)
		check(player.inventory.items.is_empty() and wallet.history[-1].label == "Fuel", "hangs the nozzle up")
	# Walking off, running out of money, being broke
	town.points[0].interacted.emit(player)
	check(player.inventory.items.size() == 1, "takes it again")
	check(player.inventory.to_array().is_empty() and PriceList.sell(player.inventory.held) == 0, "the nozzle cannot be saved or sold")
	player.place(town.to_global(Vector3(-2, 0.05, 9)), town.global_position)
	await seconds(0.2)
	check(player.inventory.items.is_empty(), "walking away puts it back")
	car.teleport(town.global_transform * Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-1.6, 0.02, 2.5)))
	fluid(&"fuel").level = 10.0
	wallet.balance = 480
	await seconds(0.3)
	player.place(town.to_global(Vector3(-2.4, 0.2, 1.15)), town.points[0].to_global(town.points[0].focus))
	await seconds(0.2)
	await tap(KEY_E)
	await reach(car.service.fill_points[&"fuel"])
	await work(20.0)
	check(absf(fluid(&"fuel").level - 13.0) < 0.05 and wallet.balance <= 1 and player.inventory.items.is_empty(), "$4.80 buys %.2f L and no more" % (fluid(&"fuel").level - 10.0))
	town.points[0].interacted.emit(player)
	check(player.inventory.items.is_empty() and wallet.balance >= 0, "no money, no fuel")


## Walks into the shop, buys and sells.
func suite_shop() -> void:
	var shop := main.world.shop
	var screen := main.shop_screen
	var wallet := player.wallet
	var bag := player.inventory
	player.place(shop.to_global(Vector3(0, 0.1, 9)), shop.to_global(Vector3(0, 1.4, 0)))
	await hold(KEY_W, 4.5)
	check(absf(shop.to_local(player.global_position).z) < 1.5, "walks in through the door to the counter")
	player.place(player.global_position, shop.counter.to_global(Vector3(0, 0.9, -1.4)))
	await seconds(0.2)
	check("buy or sell" in main.hud.prompt_text, "the counter offers trade")
	await tap(KEY_E)
	check(screen.visible and get_tree().paused, "E opens the shop")
	for i in 4:
		screen.select_tab(i)
	check(screen.buy(InventoryItem.Kind.PART, &"battery") and wallet.balance == Wallet.START - 8500 and bag.items.size() == 1, "buys a battery")
	check(screen.buy_used(&"radiator") and wallet.balance == Wallet.START - 15000 and bag.items[1].health() == PriceList.USED_HEALTH, "buys a used radiator at half price")
	check(not screen.buy(InventoryItem.Kind.PART, &"engine") and bag.items.size() == 2 and wallet.balance == 20000, "an engine is too expensive")
	check(screen.buy(InventoryItem.Kind.TOOL, &"funnel") and not screen.buy(InventoryItem.Kind.TOOL, &"funnel"), "nobody needs a second funnel")
	check(screen.buy(InventoryItem.Kind.FLUID, &"coolant") and screen.buy(InventoryItem.Kind.CONSUMABLE, &"sealant"), "buys coolant and sealant")
	var before := wallet.balance
	var radiator := bag.items[1]
	check(screen.sell(radiator) and wallet.balance == before + roundi(13000 * 0.35 * 0.65) and radiator not in bag.items, "sells the radiator for %s" % Wallet.money(wallet.balance - before))
	check(not screen.sell(radiator), "but only once")
	var scrap := carry(InventoryItem.Kind.PART, &"radiator")
	scrap.wear = 80
	check(PriceList.sell(scrap) == 520, "broken parts are scrap metal")
	var wrench := carry(InventoryItem.Kind.TOOL, &"wrench")
	check(not screen.sell(wrench), "basic tools stay")
	await tap(KEY_ESCAPE)
	check(not screen.visible and not get_tree().paused, "Esc leaves the counter")


## Every kind of job: exactly the promised faults, solvable, and paid correctly.
func suite_jobs() -> void:
	var jobs := main.jobs
	var wallet := player.wallet
	check(jobs.offers.size() == 3 and JobCatalog.JOBS[jobs.offers[0].kind].get("basic", false), "three customers wait, one with simple work")
	for i in 40:
		jobs.new_offers()
		if not JobCatalog.JOBS[jobs.offers[0].kind].get("basic", false) \
				or jobs.offers.any(func(job: RepairJob) -> bool: return JobCatalog.JOBS[job.kind].tier > 0):
			check(false, "beginners get hard work")
	var board := main.world.garage.job_board
	player.place(main.world.garage.to_global(Vector3(-3.5, 0.05, -2.9)), board.to_global(board.focus))
	await seconds(0.3)
	check("job board" in main.hud.prompt_text, "the board can be used")
	await tap(KEY_E)
	check(main.job_screen.visible, "E opens it")
	await tap(KEY_ESCAPE)
	main.career.xp = Career.xp_for(Career.MAX_LEVEL)  # no rewards for levels in between
	for kind: StringName in JobCatalog.JOBS:
		var data: Dictionary = JobCatalog.JOBS[kind]
		var job := RepairJob.create(kind, jobs.rng)
		jobs.offers = [job]
		wallet.balance = 0
		main.job_screen.accept(job)
		await seconds(0.4)
		var state := jobs.car.condition
		var trouble := state.parts.values().filter(func(item: VehicleComponent) -> bool:
			return item.health < RepairJob.ACCEPTABLE or item.fault != &"").map(func(item: VehicleComponent) -> StringName: return item.id)
		trouble.sort()
		var promised := job.faults.keys()
		promised.sort()
		var problem := jobs.handover_problem()
		var ok := trouble == promised and problem.begins_with("Not done") and wallet.balance == job.deposit and not jobs.finish()
		ok = ok and jobs.car.global_basis.y.y > 0.99 and jobs.car.global_position.distance_to(car.global_position) > 4.0
		# The advance must cover all new parts, and basic jobs only need basic tools
		var cost := 0
		var tools_ok := true
		for id: StringName in job.faults:
			cost += PriceList.part(id)
			for one: StringName in [id, ServiceCatalog.BEHIND.get(id, id)]:
				for step: Array in ServiceCatalog.removal(one) + ServiceCatalog.installation(one):
					tools_ok = tools_ok and (step[1] in [ServiceCatalog.HAND, ServiceCatalog.PART] or step[1] in PriceList.STARTER_TOOLS)
				if one in [&"engine", &"oil_pan"]:
					tools_ok = false
		ok = ok and job.deposit >= cost and (tools_ok or not data.get("basic", false))
		main.job_screen.show_board()
		main.job_screen.close()
		for id: StringName in job.faults:
			state.part(id).set_health(100)
			state.part(id).fault = &""
		for item: VehicleFluid in state.fluids.values():
			item.fill(item.capacity, 1.0)
			item.condition = 1.0
		var ready := jobs.handover_problem() == ""
		var paid := jobs.finish()
		check(ok and ready and paid and wallet.balance == job.total() + roundi(job.labour * RepairJob.BONUS) and jobs.car == null,
				"%s: %s pays %s + %s %s" % [kind, job.customer, Wallet.money(job.deposit), Wallet.money(job.labour), problem if not ok else ""])
		await seconds(0.05)
	check(jobs.finished == JobCatalog.JOBS.size() and jobs.offers.size() == 3, "%d jobs finished, new customers wait" % jobs.finished)
	# Cheap parts, new damage, giving up
	var cheap := RepairJob.create(&"battery", jobs.rng)
	jobs.offers = [cheap]
	wallet.balance = 0
	jobs.accept(cheap)
	await seconds(0.3)
	jobs.car.condition.part(&"battery").set_health(65)
	jobs.car.condition.part(&"hood").set_health(jobs.car.condition.health(&"hood") - 50)
	jobs.finish()
	check(wallet.balance + wallet.debt * -1 == cheap.total() - roundi(8500 * 0.35) - roundi(18000 * 1.2 * 0.5), "used parts and new damage are deducted: %s" % Wallet.money(wallet.balance - wallet.debt))
	wallet.balance = 0
	wallet.debt = 0
	var given_up := RepairJob.create(&"brakes", jobs.rng)
	jobs.offers = [given_up]
	jobs.accept(given_up)
	await seconds(0.3)
	var stolen := jobs.car.condition.part(&"door_left")
	var worth := stolen.raw_health
	stolen.service_step = ServiceCatalog.removal(&"door_left").size()
	check(jobs.handover_problem().contains("Left door"), "a missing door is noticed")
	jobs.cancel()
	check(wallet.balance == 0 and absi(wallet.debt - roundi(24000 * 1.2 * worth / 100.0)) <= 1, "stolen parts are billed when giving up: %s" % Wallet.money(wallet.debt))


## Two complete jobs by hand with nothing but the starter tools, the shop and the advance.
func suite_job_by_hand() -> void:
	var jobs := main.jobs
	var wallet := player.wallet
	main.inventory_screen.take_all()
	var job := RepairJob.create(&"battery", jobs.rng)
	jobs.offers = [job]
	main.job_screen.accept(job)
	await seconds(0.5)
	car = jobs.car
	check("Job: " in main.hud._money.text or await until(func() -> bool: return "Job: " in main.hud._money.text, 0.5) >= 0.0, "HUD shows the job")
	player.place(car.to_global(Vector3(-1.5, 0.05, 0)), car.global_position)
	await seconds(0.2)
	await tap(KEY_I)
	check(main.inspection_screen.visible and main.inspection_screen.car == car \
			and main.inspection_screen.listed_parts().any(func(p: VehicleComponent) -> bool: return p.id == &"battery"), "I inspects the customer's car")
	await tap(KEY_I)
	await tap(KEY_F)
	await seconds(1.5)
	check(player.vehicle == car, "the customer's car can be driven")
	await tap(KEY_E)
	await seconds(2.0)
	check(not car.engine.is_running(), "it really does not start")
	await tap(KEY_F)
	await seconds(1.5)
	check(main.shop_screen.buy(InventoryItem.Kind.PART, &"battery"), "buys a battery")
	car.model.panels[&"hood"].set_open(true)
	await seconds(0.8)
	check(await finish(&"battery", false) and await finish(&"battery", true), "swaps the battery")
	check(jobs.handover_problem() == "", "the job is done %s" % jobs.handover_problem())
	var before := wallet.balance
	jobs.finish()
	check(wallet.balance == before + job.labour + roundi(job.labour * 0.2), "earns %s with the bonus" % Wallet.money(wallet.balance - before))
	check(main.shop_screen.sell(player.inventory.find(InventoryItem.Kind.PART, &"battery")), "the old battery is scrap")
	await seconds(0.2)
	job = RepairJob.create(&"flat", jobs.rng)
	jobs.offers = [job]
	player.place(main.world.garage.parking_spot(1.0).origin, Vector3.ZERO)
	check(not jobs.accept(job) and jobs.car == null, "no car is parked on top of the player")
	player.place(main.world.garage.player_spot(), Vector3.ZERO)
	main.job_screen.accept(job)
	await seconds(0.5)
	car = jobs.car
	main.shop_screen.buy(InventoryItem.Kind.PART, job.punctured)
	var corner := ComponentCatalog.CORNERS.find(StringName(String(job.punctured).trim_prefix("tire_")))
	check(await jack(corner), "jacks the car up")
	check("jack" in jobs.handover_problem(), "it cannot be handed back like that")
	check(await finish(job.punctured, false) and await finish(job.punctured, true) and await unjack(), "changes the wheel")
	# A test drive that ends far away
	player.place(Vector3(-60, 0.05, 2), Vector3(-100, 1.6, 2))
	var home := car.global_transform
	car.teleport(Transform3D(Basis.IDENTITY, Vector3(-100, 0.02, 0)))
	await seconds(0.2)
	check("Bring the car back" in jobs.handover_problem(), "the car has to come back")
	before = wallet.balance
	main.career.xp = Career.xp_for(2)  # or the achievement for the first tow may bring the reward for level 2
	var bill := PriceList.tow(car.condition)  # patching costs extra when the customer's car has weak parts
	main.tow_home(car)
	await seconds(0.3)
	check(bill >= PriceList.CALLOUT and before - wallet.balance == bill and car.global_position.distance_to(home.origin) < 1.0, "it can be towed too")
	check(jobs.finish() and jobs.finished == 2, "second customer is happy")


## Money, offers and the customer's half-finished car survive saving.
func suite_persist_jobs() -> void:
	SaveGame.path = "user://test_save_%d.json" % OS.get_process_id()
	SaveGame.erase()
	var jobs := main.jobs
	var job := RepairJob.create(&"crash", jobs.rng)
	jobs.offers = [job, RepairJob.create(&"flat", jobs.rng)]
	jobs.finished = 5
	jobs.accept(job)
	await seconds(0.3)
	jobs.car.condition.part(&"hood").set_health(97)
	jobs.car.condition.part(&"radiator").service_step = 2
	jobs.car.jack_up(2, true)
	var spot := jobs.car.rest_transform()
	var odometer := jobs.car.condition.odometer_km
	player.wallet.debt = 777
	var balance := player.wallet.balance
	var history := player.wallet.history.duplicate(true)
	carry(InventoryItem.Kind.PART, &"radiator", true)
	main.save()
	main.queue_free()
	await seconds(0.3)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	player = main.player
	jobs = main.jobs
	await seconds(0.5)
	check(player.wallet.balance == balance and player.wallet.debt == 777 and player.wallet.history == history, "money, tab and books are restored")
	check(jobs.finished == 5 and jobs.offers.size() == 1 and jobs.offers[0].kind == &"flat" and jobs.offers[0].punctured != &"", "offers are restored")
	check(jobs.active != null and jobs.active.kind == &"crash" and jobs.active.faults == job.faults and jobs.active.total() == job.total() \
			and jobs.active.customer == job.customer, "the active job is restored")
	var state := jobs.car.condition
	check(absf(state.health(&"hood") - 97) < 0.01 and state.part(&"radiator").service_step == 2 and absf(state.odometer_km - odometer) < 0.1, "with the work done so far")
	check(jobs.car.jack_corner == 2 and jobs.car.rest_transform().origin.distance_to(spot.origin) < 0.05, "and still on the jack")
	check(jobs.car.config.paint.to_html() == job.paint.to_html() and jobs.car.service.inventory == player.inventory, "same paint, still repairable")
	check(jobs.active.damages(state) == job.damages(state) and jobs.active.damages(state) == 0, "no phantom damage appears")
	check(get_tree().get_nodes_in_group(&"vehicles").size() == 2, "two cars exist")
	main.load_state(SaveGame.read())
	await seconds(0.2)
	check(get_tree().get_nodes_in_group(&"vehicles").size() == 2, "loading twice leaves no extra car")
	SaveGame.erase()
	SaveGame.path = ""


## Any car model: stands level, accelerates, brakes, corners, and can be entered and left.
func suite_model() -> void:
	var limits: Array = {&"finch_900": [14.0, 26.0, 115.0, 165.0], &"marlin_1300": [8.0, 16.5, 140.0, 180.0],
			&"bison_4x4": [8.0, 15.5, 130.0, 180.0], &"harrier_gt": [4.5, 8.5, 185.0, 245.0]}[car.config.id]
	check(car.config.id != &"" and car.condition.parts.size() == 46, "%s has 46 parts" % car.config.display_name)
	var hidden := ComponentCatalog.PARTS.keys().filter(func(id: StringName) -> bool: return car.model.part_nodes.get(id, []).is_empty() and not car.model.glass.has(id))
	check(hidden.is_empty(), "every part can be seen %s" % [hidden])
	# The highway straight, made endless by jumping back
	var again := func() -> void:
		if car.global_position.x > 110.0:
			car.global_position.x -= 300.0
			car.reset_physics_interpolation()
	await drive_from(Vector3(-235, 0.05, -220), EAST)
	check(player.state == Player.State.DRIVING and car.engine.is_running(), "player gets in and starts it")
	await seconds(1.0)
	check(car.wheels.all(func(wheel: VehicleWheel) -> bool: return wheel.grounded) and absf(car.global_basis.z.y) < 0.02, "stands level on four wheels")
	check(absf(car.wheels[0].compression - (car.wheels[0].travel - car.config.bump_travel)) < 0.03, "at its design height")
	key(KEY_W, true)
	var sprint := await until(func() -> bool:
		again.call()
		return kmh() > 100.0, 35.0)
	check(sprint > limits[0] and sprint < limits[1], "0-100 km/h in %.1f s" % sprint)
	key(KEY_W, false)
	key(KEY_S, true)
	var from := car.global_position
	await until(func() -> bool: return kmh() < 2.0, 10.0)
	key(KEY_S, false)
	var distance := from.distance_to(car.global_position)
	check(distance > 32.0 and distance < 68.0, "stops from 100 km/h in %.0f m" % distance)
	# Top speed on an endless road
	key(KEY_W, true)
	var best := 0.0
	for i in 45:
		await seconds(1.0)
		best = maxf(best, kmh())
		again.call()
	key(KEY_W, false)
	check(best > limits[2] and best < limits[3], "top speed %d km/h" % best)
	check(best < car.config.speedo_max, "which the speedometer can show")
	check(car.condition.overall_health() > 98.0 and car.condition.cooling.temperature < 112.0, "without harm: %.1f %%, %.0f degrees" % [car.condition.overall_health(), car.condition.cooling.temperature])
	await drive_from(Vector3(150, 0.05, 130), 0.0)
	launch(16.0, 2)
	key(KEY_D, true)
	key(KEY_W, true)
	var lowest := 1.0
	for i in 30:
		await seconds(0.1)
		lowest = minf(lowest, car.global_basis.y.y)
	key(KEY_D, false)
	key(KEY_W, false)
	check(lowest > 0.9, "does not roll over in a full turn (%.2f)" % lowest)
	key(KEY_S, true)
	await until(func() -> bool: return absf(kmh()) < 1.0, 6.0)
	key(KEY_S, false)
	await tap(KEY_F)
	await seconds(1.5)
	check(player.state == Player.State.ON_FOOT and player.global_position.distance_to(car.global_position) < 3.0, "player gets out")


func suite_career() -> void:
	var career := main.career
	var wallet := player.wallet
	check(career.level() == 1 and career.xp == 0.0, "starts at level 1")
	await drive_from(STRIP, EAST)
	var km := car.condition.odometer_km
	await hold(KEY_W, 12.0)
	key(KEY_S, true)
	await until(func() -> bool: return kmh() < 1.0, 8.0)
	key(KEY_S, false)
	var driven := car.condition.odometer_km - km
	check(driven > 0.15 and absf(career.stat(&"km") - driven) < 0.06, "%.2f km driven, %.2f counted" % [driven, career.stat(&"km")])
	check(absf(career.xp - career.stat(&"km") * 5.0) < 0.01 and career.stat(&"top_speed") > 80.0, "driving gives %.1f XP, top speed %d" % [career.xp, career.stat(&"top_speed")])
	await tap(KEY_F)
	await seconds(1.5)
	# A job, from the offer to the reward
	var jobs := main.jobs
	var job := RepairJob.create(&"battery", jobs.rng)
	jobs.offers = [job]
	jobs.accept(job)
	await seconds(0.3)
	jobs.car.condition.part(&"battery").set_health(100)
	jobs.car.condition.part(&"battery").fault = &""
	career.xp = 90.0
	wallet.balance = 0
	check(jobs.finish(), "a job is finished")
	check(is_equal_approx(career.xp, 90.0 + job.xp(true) + 25), "gives %d XP and 25 for the achievement" % job.xp(true))
	check(career.level() == 2 and wallet.balance == job.labour + roundi(job.labour * RepairJob.BONUS) + 2 * Career.LEVEL_REWARD, "level 2 pays its reward once")
	check(&"first_job" in career.done and career.stat(&"excellent") == 1, "the achievement is reached")
	check(is_equal_approx(career.pay_factor(), 1.05), "customers pay 5 % more")
	for level in [1, 3, 5]:
		career.xp = Career.xp_for(level)
		var hardest := 0
		for i in 60:
			jobs.new_offers()
			for offer in jobs.offers:
				hardest = maxi(hardest, JobCatalog.JOBS[offer.kind].tier)
		check(hardest <= level - 1 and (level == 1 or hardest > 0), "level %d gets jobs up to tier %d" % [level, hardest])
	var models := {}
	for i in 40:
		jobs.new_offers()
		models[jobs.offers[0].model] = true
	check(models.size() == 4, "customers drive all models")
	wallet.balance = 0
	wallet.debt = 5000
	wallet.changed.emit()
	wallet.earn(9000, "test")
	check(career.stat(&"tabs_paid") == 1.0 and wallet.debt == 0, "paying the tab counts")
	car.teleport(Transform3D(Basis.IDENTITY, Vector3(-60, 0.02, 60)))
	await seconds(0.2)
	wallet.balance = 100000
	main.tow_home()
	check(career.stat(&"tows") == 1.0, "a tow counts")
	# Every achievement can be reached and counts something that exists
	var used := {}
	for id: StringName in AchievementCatalog.ACHIEVEMENTS:
		used[AchievementCatalog.ACHIEVEMENTS[id][2]] = true
	var source := ""
	for path: String in ["res://scripts/core/main.gd", "res://scripts/career/career.gd", "res://scripts/economy/car_market.gd", "res://scripts/horizons/horizons.gd"]:
		source += FileAccess.get_file_as_string(path)
	var orphans := used.keys().filter(func(id: StringName) -> bool: return not ('(&"%s"' % id) in source)
	check(orphans.is_empty(), "every achievement has a source %s" % [orphans])
	check(AchievementCatalog.ACHIEVEMENTS[&"all_kinds"][3] == JobCatalog.JOBS.size() and AchievementCatalog.ACHIEVEMENTS[&"tuner"][3] == UpgradeCatalog.UPGRADES.size() \
			and AchievementCatalog.ACHIEVEMENTS[&"collector"][3] == CarCatalog.IDS.size(), "the totals match the game's content")
	await tap(KEY_P)
	check(main.career_screen.visible, "P opens the career screen")
	for i in 3:
		main.career_screen.select_tab(i)
		await seconds(0.05)
	await tap(KEY_P)
	check(not main.career_screen.visible, "and closes it")
	check("Level 5" in main.hud._money.text, "the level is on screen")


func suite_dealer() -> void:
	var market := main.market
	var lot := main.world.dealership
	var screen := main.dealer_screen
	var wallet := player.wallet
	var career := main.career
	player.place(lot.to_global(Vector3(0, 0.1, 7)), lot.to_global(Vector3(0, 1.4, 0)))
	await hold(KEY_W, 4.5)
	check(absf(lot.to_local(player.global_position).z) < 1.5, "walks through the door to the desk")
	player.place(player.global_position, lot.desk.to_global(Vector3(0, 0.8, -1.4)))
	await seconds(0.2)
	check("talk about cars" in main.hud.prompt_text, "the desk can be used")
	await tap(KEY_E)
	check(screen.visible, "E opens the dealer")
	for i in 3:
		screen.select_tab(i)
	check(market.sell(car) == false and market.selling_problem(car) != "", "the only car cannot be sold")
	check(market.buy_new(&"finch_900", Color.RED) == null and market.cars.size() == 1, "nothing without money")
	wallet.balance = 5000000
	career.xp = Career.xp_for(4) + 1  # the first purchase does not reach the next level
	check(market.buy_new(&"harrier_gt", Color.RED) == null, "a Harrier needs level 5")
	screen.select_tab(0)
	screen._choose_paint(CarCatalog.PAINTS[4])
	screen._buy_new(&"finch_900")
	await seconds(0.8)
	check(not screen.visible and wallet.balance == 5000000 - 490000 and market.cars.size() == 2, "buys a Finch for $4,900")
	var finch := market.cars[1]
	check(finch.config.paint == CarCatalog.PAINTS[4] and finch.condition.overall_health() > 99.9 and finch.condition.odometer_km < 10.0 and lot.is_on_lot(finch.global_position), "new, in the chosen colour, on the lot")
	check(finch.wheels.all(func(wheel: VehicleWheel) -> bool: return wheel.grounded) and finch.linear_velocity.length() < 0.1 and finch.condition.overall_health() > 99.9, "standing free of obstacles")
	check(career.stat(&"cars_bought") == 1.0 and career.stat(&"models_owned") == 2.0, "the career counts it")
	# Drive it off the lot
	player.place(finch.to_global(Vector3(-1.5, 0.05, 0)), finch.global_position)
	await seconds(0.2)
	await tap(KEY_F)
	await seconds(1.5)
	check(player.vehicle == finch and main.car == finch, "it becomes the current car")
	check(market.selling_problem(finch) != "", "not for sale with the owner inside")
	await tap(KEY_E)
	await seconds(1.8)
	var at := finch.global_position
	await hold(KEY_W, 1.5)
	check(finch.global_position.distance_to(at) > 1.5, "and drives (%.1f m, engine running: %s, brake: %s, gear %s)" % [finch.global_position.distance_to(at), finch.engine.is_running(), finch.parking_brake, finch.gearbox.label()])
	key(KEY_S, true)
	await until(func() -> bool: return absf(finch.forward_speed()) < 0.2, 5.0)
	key(KEY_S, false)
	await tap(KEY_F)
	await seconds(1.5)
	# Used
	var offer := market.offers[0]
	var before := wallet.balance
	var used := market.buy_used(offer)
	await seconds(0.6)
	check(used != null and wallet.balance == before - offer.price and offer not in market.offers and market.offers.size() == 3, "buys a used %s for %s" % [offer.title(), Wallet.money(offer.price)])
	check(absf(used.condition.overall_health() - offer.overall()) < 1.0 and absf(used.condition.odometer_km - offer.km) < 1.0, "in the condition the dealer told: %.0f %%" % used.condition.overall_health())
	check(used.service.inventory == player.inventory and used.is_in_group(&"vehicles"), "it can be repaired")
	career.xp = Career.xp_for(5)
	check(market.buy_new(&"harrier_gt", Color.RED) != null, "level 5 buys a Harrier")
	check(market.cars.size() == 4 and market.buy_new(&"finch_900", Color.RED) == null, "four cars are the limit")
	await seconds(0.6)
	var clear := true
	for a in market.cars:
		for b in market.cars:
			clear = clear and (a == b or a.global_position.distance_to(b.global_position) > 3.5)
	check(clear, "the cars do not stand in each other")
	# Selling
	used.teleport(main.world.garage.driveway_spot())
	await seconds(0.3)
	check("Bring the car" in market.selling_problem(used), "cars are sold on the lot only")
	used.teleport(Transform3D(Basis(Vector3.UP, EAST), lot.to_global(Vector3(-14, 0.02, 18))))
	await seconds(0.3)
	var worth := CarMarket.value(used)
	before = wallet.balance
	check(worth < offer.price and market.sell(used) and wallet.balance == before + worth and market.cars.size() == 3, "sold for %s, less than it cost" % Wallet.money(worth))
	check(not market.sell(used), "but only once")
	# Selling the current car leaves another one
	var current := main.car
	current.teleport(Transform3D(Basis(Vector3.UP, EAST), lot.to_global(Vector3(-14, 0.02, 18))))
	await seconds(0.3)
	check(market.sell(current) and main.car in market.cars, "selling the current car picks another one")
	await seconds(0.3)
	main.inspection_screen.close()
	# Tow the other car through the career screen
	var far := market.cars[1]
	far.teleport(Transform3D(Basis.IDENTITY, Vector3(-60, 0.02, 70)))
	await seconds(0.2)
	main.career_screen.show_career()
	main.career_screen.tow_requested.emit(far)
	main.career_screen.close()
	await seconds(0.3)
	check(far.global_position.distance_to(main.world.garage.global_position) < 40.0, "any own car can be towed home")
	# No money machine: buying a car to sell it, or its parts, always loses
	var new_parts := 0
	for id: StringName in ComponentCatalog.PARTS:
		var item := InventoryItem.create(InventoryItem.Kind.PART, id)
		new_parts += PriceList.sell(item)
	var shell := func(id: StringName) -> int: return CarMarket.estimate(CarCatalog.config(id), 0, func(_part: StringName) -> float: return 0.0)
	for id: StringName in CarCatalog.IDS:
		check(new_parts + shell.call(id) < market.price_new(id), "%s: parts %s + shell %s are worth less than a new one" % [id, Wallet.money(new_parts), Wallet.money(shell.call(id))])
	var worst := INF
	for i in 400:
		var random := UsedCar.create(market.rng)
		var strip: int = shell.call(random.model)
		for id: StringName in random.health:
			var item := InventoryItem.create(InventoryItem.Kind.PART, id)
			item.wear = 100.0 - random.health[id]
			strip += PriceList.sell(item)
			# Best case for repairs: replace a part whenever that raises the value more than it costs
		var repaired: Dictionary = random.health.duplicate()
		var spent := 0
		for id: StringName in repaired:
			var old := InventoryItem.create(InventoryItem.Kind.PART, id)
			old.wear = 100.0 - repaired[id]
			for choice: Array in [[100.0, PriceList.part(id)], [PriceList.USED_HEALTH, PriceList.used_part(id)]]:
				var now := CarMarket.estimate(CarCatalog.config(random.model), random.km, func(one: StringName) -> float: return repaired[one])
				var was: float = repaired[id]
				repaired[id] = choice[0]
				var then := CarMarket.estimate(CarCatalog.config(random.model), random.km, func(one: StringName) -> float: return repaired[one])
				if then - now > choice[1] - PriceList.sell(old):
					spent += choice[1] - PriceList.sell(old)
					break
				repaired[id] = was
		var resale := CarMarket.estimate(CarCatalog.config(random.model), random.km, func(one: StringName) -> float: return repaired[one])
		worst = minf(worst, minf(random.price - strip, random.price + spent - resale))
	check(worst > -60000, "best deal in 400 used cars earns %s" % Wallet.money(roundi(-worst)))


func suite_upgrades() -> void:
	var garage := main.world.garage
	var screen := main.upgrade_screen
	var wallet := player.wallet
	var career := main.career
	var sprint := func() -> Array:
		await drive_from(STRIP, EAST)
		key(KEY_W, true)
		var time := await until(func() -> bool: return kmh() > 80.0, 20.0)
		key(KEY_W, false)
		var from := car.global_position
		key(KEY_S, true)
		await until(func() -> bool: return kmh() < 2.0, 10.0)
		key(KEY_S, false)
		var distance := from.distance_to(car.global_position)
		await seconds(0.3)
		await tap(KEY_E)
		await seconds(0.3)
		await tap(KEY_F)
		await seconds(1.5)
		renew()
		return [time, distance]
	var standard: Array = await sprint.call()
	check(player.state == Player.State.ON_FOOT, "test drive is over (state %d, %.2f km/h, running %s)" % [player.state, kmh(), car.engine.is_running()])
	main._use_bench()
	check(not screen.visible, "the bench needs a car in the garage")
	car.teleport(garage.car_spot())
	await seconds(0.5)
	player.place(garage.to_global(Vector3(-4.6, 0.05, -3.2)), garage.to_global(Vector3(-4.6, 0.9, -4.1)))
	await seconds(0.3)
	check("upgrade" in main.hud.prompt_text, "the bench can be used: '%s'" % main.hud.prompt_text.get_slice("\n", 0))
	await tap(KEY_E)
	check(screen.visible and screen.car == car, "E opens it for the car inside")
	wallet.balance = 0
	check(not screen.buy(&"engine") and car.upgrades.is_empty(), "no money, no upgrade")
	wallet.balance = 5000000
	check(screen.buy(&"engine") and wallet.balance == 5000000 - 60000 and car.upgrades[&"engine"] == 1, "engine stage 1 costs $600")
	check(not screen.buy(&"engine"), "stage 2 needs level 3")
	career.xp = Career.xp_for(5)
	for id: StringName in UpgradeCatalog.UPGRADES:
		while car.upgrades.get(id, 0) < 3 and screen.buy(id):
			pass
	check(UpgradeCatalog.UPGRADES.keys().all(func(id: StringName) -> bool: return car.upgrades.get(id, 0) == 3), "level 5 can fit everything")
	check(not screen.buy(&"engine") and wallet.balance == 5000000 - UpgradeCatalog.spent(car.upgrades), "paid %s in total" % Wallet.money(UpgradeCatalog.spent(car.upgrades)))
	check(&"tuner" in career.done and career.stat(&"upgrades") == 21.0, "achievement for a fully tuned car")
	check(is_equal_approx(car.mass, car.base_config.mass * 0.85) and is_equal_approx(car.config.torque_at(3000), car.base_config.torque_at(3000) * 1.42), "the car's data changes")
	check(car.base_config.mass == CarCatalog.config(&"marlin_1300").mass and CarCatalog.config(&"marlin_1300").torque_at(3000) == car.base_config.torque_at(3000), "other cars of this model stay standard")
	var before := wallet.balance
	check(screen.respray(Color.BLUE) and wallet.balance == before - 25000 and car.model._paint.albedo_color == Color.BLUE, "a respray colours the car")
	await tap(KEY_ESCAPE)
	check(not screen.visible, "Esc leaves the bench")
	await seconds(1.0)
	check(car.wheels.all(func(wheel: VehicleWheel) -> bool: return wheel.grounded) and absf(car.global_basis.z.y) < 0.02 and car.linear_velocity.length() < 0.05, "still stands level")
	var tuned: Array = await sprint.call()
	check(tuned[0] > 0 and tuned[0] < standard[0] * 0.8, "0-80 km/h: %.1f s, was %.1f" % [tuned[0], standard[0]])
	check(tuned[1] < standard[1] * 0.92, "stops from 80 km/h in %.0f m, was %.0f" % [tuned[1], standard[1]])
	# Wear still matters on a tuned car
	part(&"engine").set_health(20)
	PerformanceModel.apply(car)
	var worn: Array = await sprint.call()
	check(worn[0] > tuned[0] * 1.15, "a worn engine is weak in spite of tuning: %.1f s" % worn[0])


func suite_persist_career() -> void:
	SaveGame.path = "user://test_save_%d.json" % OS.get_process_id()
	SaveGame.erase()
	var career := main.career
	player.wallet.balance = 5000000
	career.xp = Career.xp_for(5) + 7
	career.count(&"km", 12.5)
	var harrier := main.market.buy_new(&"harrier_gt", CarCatalog.PAINTS[3])
	var finch := main.market.buy_new(&"finch_900", CarCatalog.PAINTS[6])
	await seconds(0.5)
	harrier.set_upgrades({&"engine": 2, &"weight": 1} as Dictionary[StringName, int])
	harrier.repaint(Color.BLUE)
	harrier.condition.part(&"hood").set_health(41)
	finch.condition.odometer_km = 4321.0
	finch.teleport(main.world.garage.parking_spot(-1.0))
	main.car = harrier
	await seconds(0.4)
	var offers := main.market.to_dict()
	var kept := career.to_dict()
	var place := finch.global_position
	var mass := harrier.mass
	main.save()
	var written := SaveGame.read()
	main.queue_free()
	await seconds(0.3)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	player = main.player
	await seconds(0.6)
	var market := main.market
	check(market.cars.size() == 3 and main.car.config.id == &"harrier_gt", "three cars are back, the current one is the Harrier")
	check(main.car.upgrades == ({&"engine": 2, &"weight": 1} as Dictionary[StringName, int]) and is_equal_approx(main.car.mass, mass), "with its upgrades")
	check(main.car.config.paint == Color.BLUE and main.car.model._paint.albedo_color == Color.BLUE and absf(main.car.condition.health(&"hood") - 41) < 0.01, "paint and damage")
	var others := market.cars.filter(func(one: Vehicle) -> bool: return one.config.id == &"finch_900")
	check(others.size() == 1 and absf(others[0].condition.odometer_km - 4321.0) < 0.1 and others[0].global_position.distance_to(place) < 0.1 and others[0].config.paint.to_html() == CarCatalog.PAINTS[6].to_html(), "the Finch stands where it was left")
	check(JSON.stringify(main.career.to_dict()) == JSON.stringify(kept), "level, statistics and achievements are restored")
	check(JSON.stringify(market.to_dict()) == JSON.stringify(offers), "the dealer still has the same used cars")
	var balance := player.wallet.balance
	main.load_state(SaveGame.read())
	await seconds(0.3)
	check(get_tree().get_nodes_in_group(&"vehicles").size() == 3 and player.wallet.balance == balance, "loading twice changes nothing")
	# Phase 4 save: one Marlin, no career
	var old: Dictionary = written.duplicate(true)
	for name_of: String in ["career", "cars", "market"]:
		old.erase(name_of)
	old.car.model = "marlin_1300"
	for name_of: String in ["paint", "upgrades"]:
		old.car.erase(name_of)
	old.jobs = {"finished": 5}
	main.career.stats.clear()
	main.career.xp = 0.0
	balance = int(old.wallet.balance)
	main.load_state(old)
	await seconds(0.4)
	check(market.cars.size() == 1 and main.car.config.id == &"marlin_1300" and main.car.upgrades.is_empty(), "saves from before Phase 5 load")
	check(main.career.level() == 3 and main.career.stat(&"jobs") == 5.0 and player.wallet.balance == balance, "and earlier jobs count: level %d" % main.career.level())
	# Broken data must not stop the game
	old["career"] = {"xp": 120, "done": ["nonsense"], "stats": {}}
	old["cars"] = [{"model": "spaceship"}, 5, {"model": "bison_4x4"}]
	old["market"] = {"offers": [{"model": "spaceship"}, 3]}
	old.car.upgrades = {"engine": 99, "wings": 2}
	main.load_state(old)
	await seconds(0.4)
	check(market.cars.size() == 2 and market.offers.size() == 3 and main.career.done.is_empty() and main.car.upgrades == ({&"engine": 3} as Dictionary[StringName, int]), "unknown content is skipped")
	SaveGame.erase()
	SaveGame.path = ""


# --- Phase 6: the living town -----------------------------------------------

func suite_daylight() -> void:
	var climate := main.world.climate
	check(climate.clock_text() == "09:00" and climate.weather == Climate.Weather.CLEAR, "the game starts on a clear morning at %s" % climate.clock_text())
	await seconds(12.0)
	check(absf(climate.hours - 9.0 - 13.0 * 24.0 / Climate.DAY_SECONDS) < 0.02, "time passes: %s" % climate.clock_text())
	climate.set_hours(12.0)
	var noon := climate._light.light_energy
	var up := climate._light.global_basis.z.y
	check(up > 0.6 and noon > 1.0 and not climate.lamps_on, "noon: high sun, lamps off")
	climate.set_hours(18.0)
	check(climate.sun_direction().y < 0.05 and climate._light.light_energy < noon * 0.5, "the sun sets at six")
	climate.set_hours(23.5)
	check(climate.lamps_on and climate.darkness > 0.95 and climate._light.light_energy < 0.3, "night: dark, lamps on")
	check(climate._light.global_basis.z.y > 0.3, "the moon is up")
	check(main.world._night_lights.all(func(light: Light3D) -> bool: return light.visible), "all %d street lights shine" % main.world._night_lights.size())
	climate.set_hours(23.999)
	var day := climate.day
	await seconds(1.0)
	check(climate.day == day + 1 and climate.hours < 1.0, "midnight starts day %d" % climate.day)
	var largest := 0.0
	var before := -1.0
	for i in 480:
		climate.set_hours(i * 0.05)
		if before >= 0.0:
			largest = maxf(largest, absf(climate._light.light_energy - before))
		before = climate._light.light_energy
	check(largest < 0.12, "light changes smoothly (largest step %.3f)" % largest)
	# Resting
	climate.set_hours(20.0)
	var couch := main.world.garage.couch
	player.place(couch.to_global(couch.focus + Vector3(1.6, -0.47, 0)), couch.to_global(couch.focus))
	await seconds(0.4)
	player.place(player.global_position, couch.to_global(couch.focus))
	await seconds(0.1)
	check(player.interactor.current == couch, "the couch can be used: '%s'" % main.hud.prompt_text)
	await tap(KEY_E)
	await seconds(0.3)
	check(climate.hours >= 7.0 and climate.hours < 7.1, "resting until %s" % climate.clock_text())


func _stop_from(speed: float) -> float:
	await drive_from(STRIP, EAST)
	launch(speed, 3)
	var at := car.global_position
	key(KEY_S, true)
	await until(func() -> bool: return car.forward_speed() < 0.3, 14.0)
	key(KEY_S, false)
	return at.distance_to(car.global_position)


func suite_weather() -> void:
	var climate := main.world.climate
	var dry := await _stop_from(16.7)
	climate.set_weather(Climate.Weather.RAIN)
	check(Climate.rain == 0.0, "rain does not start at once")
	var began := await until(func() -> bool: return Climate.rain > 0.3, 60.0)
	check(began > 5.0, "clouds gather, then it rains (after %.0f s)" % began)
	await until(func() -> bool: return SurfaceMap.wetness > 0.95, 100.0)
	check(SurfaceMap.wetness > 0.95 and climate._asphalt_roughness() < 0.3, "the roads get wet and shine")
	var wet := await _stop_from(16.7)
	check(wet > dry * 1.15 and wet < dry * 1.8, "60-0 takes %.1f m instead of %.1f m" % [wet, dry])
	for id: StringName in [&"tire_fl", &"tire_fr", &"tire_rl", &"tire_rr"]:
		part(id).set_health(20)
	PerformanceModel.apply(car)
	var worn := await _stop_from(16.7)
	check(worn > wet * 1.15, "and %.1f m on worn tires" % worn)
	check(car.wiping and car.windshield_rain > 0.02 and car.windshield_rain < 0.5, "wipers keep the windshield clear (%.2f)" % car.windshield_rain)
	await tap(KEY_E)
	await seconds(4.0)
	key(KEY_F, true)
	await seconds(0.1)
	key(KEY_F, false)
	await seconds(3.0)
	check(not car.wiping and car.windshield_rain > 0.4, "drops collect on a parked car (%.2f)" % car.windshield_rain)


func suite_shelter() -> void:
	var climate := main.world.climate
	climate.set_weather(Climate.Weather.RAIN, true)
	car.teleport(Transform3D(Basis.IDENTITY, STRIP))
	car.windshield_rain = 0.6
	car.condition.windshield_dirt = 0.5
	await seconds(5.0)
	check(car.condition.windshield_dirt < 0.48, "rain washes dirt off")
	car.teleport(Transform3D(Basis.IDENTITY, main.world.garage.global_position + Vector3(0, 0.05, 0)))
	await seconds(0.5)
	var drops := car.windshield_rain
	await seconds(9.0)
	check(car.windshield_rain < drops - 0.1 and climate.is_sheltered(car.global_position + Vector3.UP), "the garage keeps the car dry")
	climate.set_weather(Climate.Weather.CLEAR)
	await until(func() -> bool: return Climate.rain == 0.0, 60.0)
	var soaked := SurfaceMap.wetness
	await seconds(20.0)
	check(Climate.rain == 0.0 and SurfaceMap.wetness < soaked - 0.05 and SurfaceMap.wetness > 0.3, "it stops and the roads dry slowly")
	climate.set_weather(Climate.Weather.FOG, true)
	check(climate._env.fog_density > 0.015, "fog limits the view")
	climate.set_weather(Climate.Weather.STORM, true)
	climate._next_bolt = 0.2
	var bolts := [0]
	climate.lightning.connect(func() -> void: bolts[0] += 1)
	await seconds(1.0)
	check(bolts[0] == 1, "lightning in a thunderstorm")
	climate.automatic = true
	climate._next_change = 0.1
	var kinds: Dictionary[int, bool] = {}
	for i in 200:
		kinds[climate._draw_weather()] = true
	check(kinds.size() >= 4, "%d kinds of weather come up by themselves" % kinds.size())
	SurfaceMap.wetness = 0.0


func suite_signals() -> void:
	var network := main.world.network
	check(network.lanes.size() == 48 and network.turns.size() == 108, "%d lanes and %d turns" % [network.lanes.size(), network.turns.size()])
	var off_road := 0
	for lane in network.lanes + network.turns:
		for p in lane.points:
			off_road += int(main.world.surfaces.kind_at(Vector3(p.x, 0, p.y)) != SurfaceMap.Kind.ASPHALT)
	var closest := INF
	for turn in network.turns:
		for p in turn.points:
			for area in main.world.sidewalks:
				closest = minf(closest, p.distance_to(p.clamp(area.position, area.end)))
	check(closest > 1.0, "turning cars stay clear of the sidewalks (%.2f m)" % closest)
	check(off_road == 0, "all of them lie on asphalt (%d points off)" % off_road)
	var dead_ends := network.lanes.filter(func(lane: RoadNetwork.Lane) -> bool: return lane.nexts.is_empty()).size()
	check(dead_ends == 0, "no dead ends")
	var both := false
	var seen: Dictionary[int, bool] = {}
	var walk_on_red := false
	for lights in main.world.signals:
		for i in int(TrafficSignals.CYCLE * 10.0):
			lights.time = i * 0.1
			var a := lights.light(0)
			var b := lights.light(1)
			seen[a] = true
			both = both or (a != TrafficSignals.Light.RED and b != TrafficSignals.Light.RED)
			walk_on_red = walk_on_red or (lights.can_walk(0) and b != TrafficSignals.Light.RED)
	check(not both and seen.size() == 3, "crossing roads never have green together")
	check(not walk_on_red, "people only walk while the crossing traffic has red")
	check(main.world.get_node("Streets").signs > 40, "%d road signs" % main.world.get_node("Streets").signs)


func suite_city() -> void:
	var city := main.world.city
	var network := main.world.network
	print("    built in %d ms, %d shops" % [city.build_ms, city.shops])
	check(City.footprints.size() > 180 and city.kinds.size() >= 9, "%d buildings with %d kinds of walls" % [City.footprints.size(), city.kinds.size()])
	check(city.heights.max() > 250.0 and city.heights.filter(func(high: float) -> bool: return high > 60.0).size() > 20, "a skyline: %.0f m high, %d towers" % [city.heights.max(), city.heights.filter(func(high: float) -> bool: return high > 60.0).size()])
	check(city.shops > 150 and city.screens == 10, "shops on the ground floors, screens at the big crossing")
	var overlaps := 0
	for i in City.footprints.size():
		for k in i:
			overlaps += int(City.footprints[i].grow(-0.05).intersects(City.footprints[k]))
	check(overlaps == 0, "no building stands in another (%d)" % overlaps)
	# Streets, paths and the places of the player stay free
	var closest := INF
	for lane in network.lanes + network.turns:
		for i in lane.points.size() - 1:
			for f: float in [0.0, 0.25, 0.5, 0.75]:
				var p := lane.points[i].lerp(lane.points[i + 1], f)
				for area in City.footprints:
					closest = minf(closest, p.distance_to(p.clamp(area.position, area.end)))
	check(closest > 4.0, "houses keep %.1f m from the lanes" % closest)
	var built_over := 0
	for i in 3:
		built_over += int(City.is_built(main.world.garage.parking_spot(float(i)).origin, 3.0))
	for station in main.world.stations:
		built_over += int(City.is_built(station.global_position, 4.0))
	for area in main.world.driveways + ([World.PAD] as Array[Rect2]):
		for house in City.footprints:
			built_over += int(house.grow(-0.1).intersects(area))
	check(built_over == 0, "garage, shops, stations and test track are not built over (%d)" % built_over)
	var space := player.get_world_3d().direct_space_state
	var man := CapsuleShape3D.new()
	man.radius = 0.28
	man.height = 1.5
	var blocked := []
	for link in main.people.links:
		var ends := [main.people.nodes[link.a], main.people.nodes[link.b]]
		var steps := int(ends[0].distance_to(ends[1]) / 0.7) + 1
		for i in steps + 1:
			var p: Vector2 = ends[0].lerp(ends[1], float(i) / steps)
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = man
			query.transform.origin = Vector3(p.x, 1.1, p.y)
			query.collision_mask = Layers.WORLD
			if not space.intersect_shape(query, 1).is_empty():
				blocked.append(p.snappedf(0.1))
	check(blocked.is_empty(), "nothing stands in the way of people (%d places %s)" % [blocked.size(), blocked.slice(0, 5)])
	var through := 0
	for area in City.footprints:
		var middle := area.get_center()
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(middle.x, 400, middle.y), Vector3(middle.x, 1, middle.y), Layers.WORLD))
		through += int(not hit)
	check(through == 0, "every building is solid (%d are not)" % through)
	# Life in the streets
	var life: StreetLife = main.world.get_node("StreetLife")
	check(life.trees > 60 and life.subways == 6, "%d street trees, %d subway entrances" % [life.trees, life.subways])
	await _start_traffic(1.0)
	var cabs := main.traffic.cars.filter(func(one: TrafficCar) -> bool: return one.is_cab)
	check(cabs.size() == Traffic.MOST / 3 and cabs.all(func(one: TrafficCar) -> bool: return one.get_node("TaxiSign").position.y > 1.2), "%d yellow cabs with a sign on the roof" % cabs.size())
	# Lights at night
	main.world.climate.automatic = false
	main.world.climate.set_hours(12.0)
	await seconds(1.2)
	var by_day: float = CityMesh.wall_material().get_shader_parameter(&"night")
	main.world.climate.set_hours(23.0)
	await seconds(1.2)
	check(by_day < 0.05 and CityMesh.wall_material().get_shader_parameter(&"night") > 0.95, "windows are lit at night only")
	# A game that was saved where a house stands today
	var inside := City.footprints[0].get_center()
	check(not SaveGame.is_in_town(Vector3(inside.x, 0.5, inside.y)) and SaveGame.is_in_town(Vector3(0, 0.5, -22)) and SaveGame.is_in_town(Vector3(0, 0.5, 5)), "nobody is put inside a building")


func _start_traffic(share: float) -> void:
	Settings.traffic = share
	Settings.commit()
	await seconds(0.1)


## Four independent streets full of cars; run side by side they cover 200 seconds.
func suite_traffic_1() -> void:
	await _watch_traffic(11, Vector3(24, 0.2, 8.5), 9.0)


func suite_traffic_2() -> void:
	await _watch_traffic(22, Vector3(24, 0.2, 108.5), 22.0)


func suite_traffic_3() -> void:
	await _watch_traffic(33, Vector3(-180, 0.2, 40), 13.0)


func suite_traffic_4() -> void:
	await _watch_traffic(44, Vector3(190, 0.2, 8.5), 18.0)


func _watch_traffic(seed_of: int, place: Vector3, hour: float) -> void:
	const LENGTH := 50.0
	main.traffic.rng.seed = seed_of
	main.world.climate.set_hours(hour)
	player.place(place, Vector3(40, 1, 0))
	await _start_traffic(1.0)
	main.traffic.populate()
	var cars := main.traffic.cars
	check(main.traffic.active().size() >= main.traffic.wanted() - 2, "%d cars are on the road" % main.traffic.active().size())
	var overlaps := 0
	var red := 0
	var distance := 0.0
	var moving := 0.0
	var longest := 0.0
	var off := 0
	var turns: Dictionary[Object, bool] = {}
	var entered: Dictionary[Object, RoadNetwork.Lane] = {}
	var begin := Time.get_ticks_msec()
	for tick in int(120 * LENGTH):
		await get_tree().physics_frame
		for one in cars:
			if one.state != TrafficCar.State.DRIVING:
				continue
			distance += one.speed / 120.0
			moving += 1.0 / 120.0
			if one.lane.is_turn and entered.get(one) != one.lane:
				turns[one.lane] = true
				var lights := one.lane.from.signals
				if lights and lights.light(one.lane.origin.axis) == TrafficSignals.Light.RED:
					red += 1
			entered[one] = one.lane
		if tick % 12 == 0:
			for i in cars.size():
				if cars[i].state == TrafficCar.State.PARKED:
					continue
				longest = maxf(longest, cars[i]._waited)
				if main.world.surfaces.kind_at(cars[i].global_position) != SurfaceMap.Kind.ASPHALT:
					off += 1
					print("    off the road at %s: state %d, lateral %.1f, turn=%s, visible=%s" % [cars[i].global_position, cars[i].state, cars[i].lateral, cars[i].lane.is_turn, cars[i].visible])
				for k in i:
					if cars[k].state != TrafficCar.State.PARKED and cars[i].global_position.distance_to(cars[k].global_position) < 7.0 and Traffic.boxes_touch(cars[i], cars[k], -0.05):
						overlaps += 1
						if overlaps < 4:
							print("    overlap at %s: %s turn=%s, %s turn=%s" % [cars[i].global_position, cars[i].speed, cars[i].lane.is_turn, cars[k].speed, cars[k].lane.is_turn])
	var crashed := 0
	for one in cars:
		crashed += one.crashes
	print("    %.0f ms per simulated second" % ((Time.get_ticks_msec() - begin) / LENGTH))
	check(overlaps == 0 and crashed == 0, "nobody collides (%d overlaps, %d crashes)" % [overlaps, crashed])
	check(red == 0, "nobody runs a red light (%d)" % red)
	check(turns.size() >= 4, "%d different turns used" % turns.size())
	check(distance / moving > 4.0, "traffic flows: %.0f km/h on average" % (distance / moving * 3.6))
	check(longest < 45.0, "longest wait at a crossing %.0f s" % longest)
	check(off == 0, "all stay on the road (%d)" % off)
	await _start_traffic(0.0)
	await seconds(0.2)
	check(main.traffic.cars.is_empty() and main.people.walkers.is_empty(), "the setting switches traffic off")


## One traffic car on the eastbound lane of Broadway at the given x.
func _one_car(x: float) -> TrafficCar:
	await _start_traffic(1.0 / Traffic.MOST)
	var one := main.traffic.cars[0]
	for lane in main.world.network.lanes:
		if absf(lane.points[0].y - 2.15) < 0.1 and absf(lane.points[-1].y - 2.15) < 0.1 and lane.points[0].x < x and lane.points[-1].x > x:
			one.start(lane, x - lane.points[0].x)
	await seconds(0.1)
	return one


func suite_traffic_meets() -> void:
	# A parked car in the lane
	car.teleport(Transform3D(Basis(Vector3.UP, EAST), Vector3(-70, 0.02, 2.15)))
	player.place(Vector3(-70, 0.2, 9), Vector3(-80, 1, 0))
	var one := await _one_car(-145)
	var least := INF
	var stopped := false
	var passed := -1.0
	for i in 120 * 45:
		await get_tree().physics_frame
		if one.state != TrafficCar.State.DRIVING:
			break
		if Traffic.boxes_touch(one, car, 0.0):
			least = 0.0
		stopped = stopped or one.speed < 0.2
		if one.global_position.x > -58.0 and absf(one.lateral) < 0.1:
			passed = i / 120.0
			break
	check(stopped and least > 0.0, "stops behind a parked car")
	check(one.honks > 0, "honks")
	check(passed > 0.0 and one.crashes == 0, "drives around it and returns to its lane (%.0f s)" % passed)
	# Somebody standing in the road
	car.teleport(main.world.garage.parking_spot(1.0))
	player.place(Vector3(-60, 0.05, 2.1), Vector3(-90, 1, 2))
	one = await _one_car(-125)
	await seconds(9.0)
	check(one.speed < 0.2 and one.global_position.x < -60.5 and one.global_position.x > -75.0, "stops for somebody in the road (%.1f m away)" % (-60.0 - one.global_position.x))
	player.place(Vector3(-60, 0.2, 9), Vector3(-90, 1, 2))
	await seconds(3.0)
	check(one.speed > 1.0, "and drives on when the road is free")
	# The player crashes into it
	one = await _one_car(-130)
	await seconds(0.2)
	one.speed = 0.0
	await drive_from(Vector3(-100, 0.02, 2.15), PI / 2.0)
	one.start(one.lane, -130.0 - one.lane.points[0].x)
	launch(12.0, 2)
	var hits: Array[float] = []
	car.impact.connect(func(delta: float) -> void: hits.append(delta))
	await until(func() -> bool: return one.state == TrafficCar.State.CRASHED, 6.0)
	check(one.state == TrafficCar.State.CRASHED, "a crash hands the car over to physics")
	await seconds(2.5)
	check(not hits.is_empty() and hits.max() > 3.0, "the player's car takes the blow (%.1f m/s)" % (hits.max() if hits else 0.0))
	check(part(&"front_bumper").damage > 5.0 and car.model.dent_nodes[&"front_bumper"][0].get_blend_shape_value(0) > 0.05, "and shows dents (%.0f %% damage)" % part(&"front_bumper").damage)
	check(one.global_position.y > -0.3 and one.global_position.y < 1.5 and car.global_position.y < 1.0, "both stay on the ground")
	car.teleport(main.world.garage.parking_spot(1.0))
	var back := await until(func() -> bool: return one.state == TrafficCar.State.DRIVING and one.speed > 2.0, 25.0)
	check(back > 0.0 or one.state == TrafficCar.State.PARKED, "it returns to its lane or is towed away (%.0f s)" % back)


func suite_people_1() -> void:
	await _watch_people(5, Vector3(24, 0.2, 8.5))


func suite_people_2() -> void:
	await _watch_people(6, Vector3(30, 0.2, 60))


func _watch_people(seed_of: int, place: Vector3) -> void:
	const LENGTH := 60.0
	main.people._rng.seed = seed_of
	main.traffic.rng.seed = seed_of
	player.place(place, Vector3(40, 1, 0))
	await _start_traffic(1.0)
	main.traffic.populate()
	main.people.populate()
	var walkers := main.people.walkers
	var count := walkers.filter(func(one: Pedestrian) -> bool: return one.visible).size()
	check(count >= 10, "%d people are about" % count)
	var on_red := 0
	var crossings: Dictionary[int, int] = {}
	var before: Dictionary[Object, Pedestrian.State] = {}
	var inside := 0
	var walked := 0.0
	var falls := 0
	var space := main.get_world_3d().direct_space_state
	for tick in int(120 * LENGTH):
		await get_tree().physics_frame
		if tick % 6 != 0:
			continue
		for one in walkers:
			if not one.visible:
				before.erase(one)
				continue
			walked += Vector2(one.velocity.x, one.velocity.z).length() * 0.05
			if before.get(one) == Pedestrian.State.WAITING and one.state == Pedestrian.State.WALKING:
				crossings[one.link.kind] = crossings.get(one.link.kind, 0) + 1
				if one.link.kind == Pedestrians.Kind.SIGNAL and one.link.signals.light(one.link.group) != TrafficSignals.Light.GREEN:
					on_red += 1
			if before.get(one) != Pedestrian.State.DOWN and one.state == Pedestrian.State.DOWN:
				falls += 1
			before[one] = one.state
			if tick % 60 == 0:
				var query := PhysicsPointQueryParameters3D.new()
				query.position = one.global_position + Vector3.UP * 0.8
				query.collision_mask = Layers.WORLD
				if not space.intersect_point(query, 1).is_empty():
					inside += 1
					if inside < 5:
						print("    inside something at %s" % one.global_position)
	check(on_red == 0, "nobody starts to cross on red")
	check(not crossings.is_empty(), "people cross at lights and at zebra crossings %s" % crossings)
	check(inside == 0, "nobody walks through things (%d)" % inside)
	check(falls == 0, "traffic hits nobody (%d)" % falls)
	check(walked / walkers.size() > 30.0, "they walk %.0f m each in a minute" % (walked / walkers.size()))


func suite_people_meet() -> void:
	Settings.traffic = 1.0 / Pedestrians.MOST
	Settings.commit()
	await seconds(0.2)
	for one in main.traffic.cars:
		one.park()
	var person := main.people.walkers[0]
	var link := main.people.links.filter(func(l: Pedestrians.Link) -> bool: return l.kind == Pedestrians.Kind.ZEBRA)[0] as Pedestrians.Link
	var z_road := link.zebra.at
	await drive_from(Vector3(z_road.x - 45, 0.02, 2.15), EAST)
	person.appear(link, link.a, 6.4)
	person.pace = 0.0
	launch(11.0, 2)
	var dodged := false
	for i in 120 * 5:
		await get_tree().physics_frame
		dodged = dodged or person.state == Pedestrian.State.DODGING
		if person.state == Pedestrian.State.DOWN:
			break
	check(dodged and person.state != Pedestrian.State.DOWN, "somebody in the road jumps out of the way")
	var balance := player.wallet.balance
	await drive_from(Vector3(z_road.x - 25, 0.02, 2.15), EAST)
	launch(17.0, 3)
	await until(func() -> bool: return car.global_position.x > z_road.x - 6.0, 4.0)
	person.appear(link, link.a, link.zebra.at.y + 5.65 + 2.1)
	await seconds(0.6)
	check(person.state == Pedestrian.State.DOWN, "too late: the person is hit")
	check(player.wallet.balance == balance - Main.MEDICAL_BILL, "the doctor costs %s" % Wallet.money(balance - player.wallet.balance))
	await hold(KEY_S, 3.0)
	await seconds(7.0)
	check(person.state != Pedestrian.State.DOWN and person.model.rotation.x == 0.0, "and gets up again")


func suite_art() -> void:
	# Dents follow the damage of a panel
	var hood: MeshInstance3D = car.model.dent_nodes[&"hood"][0]
	await seconds(0.1)
	check(car.model.dent_nodes.size() == 6 and hood.get_blend_shape_value(0) == 0.0, "new panels are smooth")
	part(&"hood").wear = 60.0
	await seconds(0.1)
	check(hood.get_blend_shape_value(0) == 0.0, "wear does not dent")
	part(&"hood").add_damage(38.0)
	await seconds(0.1)
	check(hood.get_blend_shape_value(0) > 0.4, "damage does")
	renew()
	await seconds(0.1)
	check(hood.get_blend_shape_value(0) == 0.0, "repairs take the dents out")
	# Mirrors
	check(not main.mirrors.showing, "mirrors rest while nobody drives")
	await drive_from(STRIP, EAST)
	await seconds(0.3)
	check(main.mirrors.showing and main.mirrors._panes.size() == 2, "mirrors work from the driver's seat")
	var course := -main.mirrors._cameras[0].global_basis.z
	check(course.dot(car.global_basis.z) > 0.95, "and look back")
	part(&"mirror_left").set_health(40)
	await seconds(0.2)
	check(not main.mirrors._panes[1].visible, "a cracked mirror shows cracks")
	await tap(KEY_C)
	await seconds(0.2)
	check(not main.mirrors.showing, "other views do without them")
	for id in CarCatalog.IDS + CarCatalog.TRAFFIC:
		var shell := CarShell.of(id)
		var full := shell.surfaces.size() == 8 and shell.mesh.get_aabb().size.z > 3.0 and shell.mesh.get_aabb().position.y > -0.05
		check(full, "%s: %d surfaces, %s" % [id, shell.surfaces.size(), shell.mesh.get_aabb().size.snappedf(0.01)])


## Modelled bodies (CarKit): everything that opens, hides or carries repairable parts fits
func suite_bodies() -> void:
	for id in CarCatalog.IDS:
		var config := CarCatalog.config(id)
		var model: SculptedModel = config.model_script.new()
		add_child(model)
		model.build(config)
		# The hood from below, as a grid of its lowest points
		var low := {}
		var arrays := model.kit.pieces[&"hood"].surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			var a := verts[indices[i]]
			var b := verts[indices[i + 1]]
			var c := verts[indices[i + 2]]
			var steps := ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / 0.012)
			for u in steps + 1:
				for v in steps + 1 - u:
					var p := a + (b - a) * u / steps + (c - a) * v / steps
					var cell := Vector2i(roundi(p.x / 0.02), roundi(p.z / 0.02))
					low[cell] = minf(low.get(cell, INF), p.y)
		var worst := -INF
		var name := ""
		var bay: Node3D = model.get_node("EngineBay")
		for node: MeshInstance3D in bay.find_children("*", "MeshInstance3D", true, false):
			var place := model.global_transform.affine_inverse() * node.global_transform
			for i in node.mesh.get_surface_count():
				for vertex: Vector3 in node.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					var p := place * vertex
					var over: float = p.y - low.get(Vector2i(roundi(p.x / 0.02), roundi(p.z / 0.02)), INF)
					if over > worst:
						worst = over
						name = node.name
		check(low.size() > 1000 and worst < 0.004, "%s: nothing pokes through the hood (nearest: %s %.3f m)" % [id, name, worst])
		check(model.panels.size() == 4 and model.dent_nodes.size() == 6, "four panels open, six can be dented")
		# Dented panels stay whole: points that touch in the smooth shape still touch, in every layer
		var gap := 0.0
		var deepest := 0.0
		for nodes: Array in model.dent_nodes.values():
			for skin: MeshInstance3D in nodes:
				var moved := {}
				for i in skin.mesh.get_surface_count():
					var smooth: PackedVector3Array = skin.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
					var bent: PackedVector3Array = skin.mesh.surface_get_blend_shape_arrays(i)[0][Mesh.ARRAY_VERTEX]
					for k in smooth.size():
						var spot := smooth[k].snappedf(0.0001)
						var shift := bent[k] - smooth[k]
						deepest = maxf(deepest, shift.length())
						gap = maxf(gap, shift.distance_to(moved.get_or_add(spot, shift)))
		check(gap < 0.002 and deepest > 0.05, "dents up to %.3f m do not tear the panels (%.4f m)" % [deepest, gap])
		var tire: float = config.track_width * 0.5 + model.kit.wheel.get_aabb().end.x
		check(tire < model.half_width + 0.03 and absf(model.kit.wheel.get_aabb().size.y * 0.5 - config.wheel_radius) < 0.01, "wheels fit the arches and the data")
		check(model.eye.origin.y < model.roof_y - 0.06 and model.eye.origin.y > model.steering_wheel.global_position.y + 0.2, "room for a head at %.2f under a roof at %.2f" % [model.eye.origin.y, model.roof_y])
		var loose := model.part_nodes.keys().filter(func(part_id: StringName) -> bool: return model.part_nodes[part_id].any(func(node: Node) -> bool: return not model.is_ancestor_of(node)))
		check(loose.is_empty(), "every part hangs on the car %s" % [loose])
		var triangles := 0
		for piece: ArrayMesh in model.kit.pieces.values():
			for i in piece.get_surface_count():
				triangles += piece.surface_get_array_index_len(i) / 3
		check(triangles > 15000 and triangles < 60000, "%d triangles" % triangles)
		model.queue_free()
	for id in CarCatalog.TRAFFIC:
		var config := CarCatalog.config(id)
		var shell := CarShell.of(id)
		var bottom := config.wheel_radius - shell.wheel.get_aabb().size.y * 0.5
		check(config.id == id and shell.modelled and absf(bottom) < 0.01 and shell.eye.y > 0.85 and shell.eye.x < -0.2 and -config.front_axle_z < shell.size.y - shell.middle, "%s stands on its wheels and has a driver's seat" % id)
	# The bodies made by the game itself are the backup and still work
	for name: String in ["marlin", "finch", "bison", "harrier"]:
		var old: BodyModel = load("res://scripts/vehicle/models/%s_model.gd" % name).new()
		old.build(CarCatalog.config({"marlin": &"marlin_1300", "finch": &"finch_900", "bison": &"bison_4x4", "harrier": &"harrier_gt"}[name]))
		check(old.panels.size() == 4 and old.wheel_nodes.size() == 4 and old.part_nodes.size() > 40, "backup body of the %s builds" % name)
		old.free()


## Models, materials and their cheaper versions
func suite_looks() -> void:
	# Soft boxes are closed: every edge belongs to two triangles, and all face outwards
	for shape: MeshBuilder in [MeshBuilder.new().box(Vector3.ZERO, Vector3(1, 2, 3)), MeshBuilder.new().rounded(Vector3.ZERO, Vector3(1, 2, 3), 0.2)]:
		var arrays := shape.mesh(null).surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var edges := {}
		var outward := true
		for i in range(0, indices.size(), 3):
			var at := [verts[indices[i]], verts[indices[i + 1]], verts[indices[i + 2]]]
			var face: Vector3 = (at[2] - at[0]).cross(at[1] - at[0])
			if face.length() < 1e-7:
				continue
			outward = outward and face.dot(normals[indices[i]]) > 0.0
			for k in 3:
				var key := [(at[k] as Vector3).snappedf(0.001), (at[(k + 1) % 3] as Vector3).snappedf(0.001)]
				key.sort()
				edges[key] = edges.get(key, 0) + 1
		var size := shape.mesh(null).get_aabb().size
		check(outward and edges.values().all(func(n: int) -> bool: return n == 2) and size.is_equal_approx(Vector3(1, 2, 3)), "a soft box is closed and keeps its size (%d triangles)" % (indices.size() / 3))
	for surface: StringName in Surfaces.SCALE:
		if surface not in [&"flakes", &"ribs"]:
			var mat := Surfaces.make(surface)
			check(mat.albedo_texture and mat.normal_texture and mat.roughness_texture, "%s has colour, bumps and gloss" % surface)
	for id in CarCatalog.IDS + CarCatalog.TRAFFIC:
		var shell := CarShell.of(id)
		var glass := shell.mesh.surface_get_material(shell.surfaces[CarShell.Part.GLASS])
		check(glass is ShaderMaterial and shell.mesh.surface_get_array_index_len(shell.surfaces[CarShell.Part.GLASS]) > 100, "%s in traffic has windows" % id)
	# Photographed models: each has its pictures, stands on its origin and is light enough
	var names := Array(DirAccess.get_files_at("res://assets/models")).filter(func(file: String) -> bool: return file.ends_with(".res"))
	check(names.size() == 82, "%d photographed models" % names.size())
	for file: String in names:
		var mesh := Props.mesh(StringName(file.trim_suffix(".res")))
		var triangles := 0
		var dressed := true
		for i in mesh.get_surface_count():
			triangles += mesh.surface_get_array_index_len(i) / 3
			var mat := mesh.surface_get_material(i) as StandardMaterial3D
			dressed = dressed and mat and mat.albedo_texture and mat.normal_texture and mat.roughness_texture
		var box := mesh.get_aabb()
		check(dressed and triangles <= 10500 and absf(box.position.y) < 0.002 and Vector2(box.get_center().x, box.get_center().z).length() < 0.002, "%s: pictures, foot at the origin, %d triangles" % [file, triangles])
	# Every held tool lies in the hand
	for id: StringName in ItemCatalog.TOOLS:
		var model := ItemModels.create(InventoryItem.create(InventoryItem.Kind.TOOL, id))
		check(model.find_children("*", "MeshInstance3D", true, false).size() > 0, "%s has a model" % id)
		model.free()
	# People: recorded motions on figures of their own, each with pictures and simpler versions
	var seen := {}
	for i in 12:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var person := PersonModel.new()
		add_child(person)
		person.setup(rng)
		seen[person.figure] = true
		var body := person._bones.get_node("Body") as MeshInstance3D
		var tall := body.mesh.get_aabb().size.y
		var triangles := 0
		var dressed := true
		for s in body.mesh.get_surface_count():
			triangles += body.mesh.surface_get_array_index_len(s) / 3
			var mat := body.mesh.surface_get_material(s) as StandardMaterial3D
			dressed = dressed and mat.albedo_texture != null and (mat.normal_texture != null or body.mesh.surface_get_name(s) == "opacity") \
					and not (RenderingServer.mesh_get_surface(body.mesh.get_rid(), s).get("lods", []) as Array).is_empty()
		check(dressed and triangles < 10000 and tall > 1.7 and tall < 1.9, "%s: %.2f m, %d triangles, pictures, simpler versions" % [person.figure, tall, triangles])
		var place := func(bone: String) -> Vector3: return person._bones.get_bone_global_pose(person._bones.find_bone(bone)).origin
		check(place.call("LeftHand").y < 1.05 and place.call("RightHand").y < 1.05 and place.call("Head").y > 1.4, "%s stands with hanging arms" % person.figure)
		for pace: float in [1.35, 4.4]:
			var forward := 0.0
			var lowest := 1.0
			var slid := 0.0
			var way := 0.0
			var last := {}
			for k in 180:
				person.move(pace, 1.0 / 60.0)
				if k < 60:  # the first motion fades out
					continue
				var left: Vector3 = place.call("LeftToes")
				var right: Vector3 = place.call("RightToes")
				forward = maxf(forward, left.z - right.z)
				var low := "L" if left.y < right.y else "R"
				var at := left if low == "L" else right
				lowest = minf(lowest, at.y)
				way += pace / 60.0
				if last.has(low) and at.y < 0.06:
					slid += absf(at.z - last[low] + pace / 60.0)
				last = {low: at.z}
			check(forward > 0.3 and absf(lowest) < 0.05 and slid / way < 0.2, "%s at %.1f m/s: steps %.2f m, lowest toes %.2f m, feet slide %.0f%%" % [person.motion, pace, forward, lowest, slid / way * 100.0])
		person.queue_free()
	check(seen.size() == 12, "%d different people in a row" % seen.size())
	for who: String in CarShell.DRIVERS:
		var driver := load("res://assets/characters/people/driver_%s.res" % who) as Mesh
		var box := driver.get_aabb()
		check(box.end.y < 0.2 and box.position.y > -1.0 and box.size.x < 1.0 and box.has_point(Vector3(0, -0.1, 0)), "driver %s sits with the eyes at the origin" % who)
	# Plants change to a simpler version or to a picture with distance, without a gap
	var near := 0
	var far := 0
	var pictures := 0
	for node: MultiMeshInstance3D in main.world.find_children("*", "MultiMeshInstance3D", true, false):
		var many := node.multimesh.instance_count
		if node.name.begins_with("Imposters"):
			pictures += many
		elif node.visibility_range_end == Greenery.NEAR_RANGE:
			near += many
		elif node.visibility_range_begin == Greenery.NEAR_RANGE:
			far += many
	check(pictures > 600 and near == far + pictures, "%d plants nearby, in the distance %d simpler ones and %d pictures" % [near, far, pictures])
	# Settings
	var was := Settings.graphics
	var extras := main.world.get_node("Greenery") as Greenery
	var states := []
	for level in 3:
		Settings.graphics = level
		Settings.changed.emit()
		states.append([main.world.climate._env.ssao_enabled, extras._extra[0].visible])
	check(states == [[false, false], [false, true], [true, true]], "low and medium graphics leave out the costly parts")
	Settings.graphics = was
	Settings.changed.emit()



## What is baked still fits the city, and the costly effects are only on where they are seen
func suite_graphics() -> void:
	var climate := main.world.climate
	var light := load("res://assets/city/sky_light.res") as Texture2D
	check(light.get_meta(&"city", 0) == main.world.city.fingerprint(), "the baked light belongs to these buildings (else run tests/bake/bake.tscn -- skylight)")
	var picture := light.get_image()
	if picture.is_compressed():
		picture.decompress()
	var sky_at := func(x: float, z: float) -> float: return picture.get_pixel(int(x) + picture.get_width() / 2, int(z) + picture.get_height() / 2).r
	check(sky_at.call(-150.0, -120.0) > 0.85 and sky_at.call(170.0, -140.0) < sky_at.call(-150.0, -120.0) - 0.15, "the park sees more sky (%.2f) than Park Avenue (%.2f)" % [sky_at.call(-150.0, -120.0), sky_at.call(170.0, -140.0)])
	check(ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling"), "houses hide what is behind them")
	var hidden := main.world.find_children("*", "OccluderInstance3D", true, false).size()
	check(hidden > City.footprints.size(), "%d of them, with the walls of the garage" % hidden)
	# Quantized meshes
	var small := 0
	for node: MeshInstance3D in main.world.city.find_children("Walls*", "MeshInstance3D", false, false):
		small += int((node.mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES != 0)
	check(small > 20, "%d groups of walls are quantized" % small)
	var strip := CityMesh.strips(Vector2(8.0, 1.0))
	check(strip.size == Vector2(2, 2) and CityMesh.trim_material() == CityMesh.trim_material(), "trims share one sheet and one material")
	# Mirror
	var mirror := main.world.get_node("PlanarMirror") as PlanarMirror
	var was := Settings.graphics
	Settings.graphics = Settings.Graphics.HIGH
	SurfaceMap.wetness = 0.0
	var street := Vector3(-20, 1.7, 1.5)
	check(mirror.need(street) == 0.0 and mirror.need(Vector3(0, 1.7, -22)) == 1.0 and mirror.need(Vector3(-150, 1.7, -160)) == 1.0, "a dry street mirrors nothing, the garage and the pond do")
	SurfaceMap.wetness = 1.0
	check(mirror.need(street) == 1.0 and mirror.need(street + Vector3(0, 60, 0)) == 0.0, "a wet street does, but not from the air")
	Settings.graphics = Settings.Graphics.MEDIUM
	check(mirror.need(street) == 0.0, "medium graphics go without")
	SurfaceMap.wetness = 0.0
	var eye := Transform3D(Basis.from_euler(Vector3(-0.3, 0.7, 0)), Vector3(3, 1.7, 5))
	var below := PlanarMirror.mirrored(eye)
	var thing := Vector3(1.0, 0.8, 1.0)
	var seen := below.affine_inverse() * thing
	var twin := eye.affine_inverse() * (thing * Vector3(1, -1, 1))
	check(below.basis.determinant() > 0.0 and seen.is_equal_approx(twin * Vector3(-1, 1, 1)), "the eye below the ground sees the mirror image")
	# Levels and switches
	main.world.garage.set_door_open(true)
	await seconds(2.0)  # behind the shut door the sun needs no soft shadows
	var states := []
	for level in 3:
		Settings.graphics = level
		Settings.changed.emit()
		states.append([climate._env.volumetric_fog_enabled, climate.blur.enabled, climate._light.light_angular_distance > 0.0])
	check(states == [[false, false, false], [false, false, false], [true, true, true]], "light beams, motion blur and soft sun shadows come with high graphics")
	Settings.motion_blur = false
	Settings.changed.emit()
	check(not climate.blur.enabled, "motion blur can be switched off")
	Settings.motion_blur = true
	check(climate._env.adjustment_color_correction != null and ColorGrade.graded(Color.BLACK).get_luminance() < 0.01 and ColorGrade.graded(Color.WHITE).get_luminance() > 0.98, "the colour grade keeps black and white")
	check(not climate.mirror_environment.volumetric_fog_enabled and not climate.ground_environment.volumetric_fog_enabled, "mirrors go without haze")
	var skins := 0
	for person in main.find_children("*", "MeshInstance3D", true, false):
		var body := person as MeshInstance3D
		for i in body.mesh.get_surface_count() if body.mesh and body.name == "Body" else 0:
			var mat := body.get_active_material(i) as BaseMaterial3D
			skins += int(mat != null and mat.subsurf_scatter_enabled)
	check(skins >= 1, "light goes through the skin of %d heads" % skins)
	# Pool of particle bursts
	var effects := main.world.get_node("Effects") as Effects
	var many := effects.get_child_count()
	for i in 30:
		Effects.burst(&"sparks", Vector3(i, 1, 0))
	check(effects.bursts == 30 and effects.get_child_count() == many, "30 bursts use the same %d emitters again" % many)
	Settings.graphics = Settings.Graphics.LOW
	Effects.burst(&"sparks", Vector3.ZERO)
	check(effects.bursts == 30, "low graphics go without")
	Settings.graphics = was
	Settings.changed.emit()
	# In the shut garage the sun only has to reach the window
	player.place(main.world.garage.player_spot(), car.global_position)
	main.world.garage.set_door_open(false)
	await seconds(2.0)
	check(climate._indoors and climate._light.directional_shadow_max_distance < 30.0 and main.world.garage._door_shade.visible, "the shut garage needs few shadows")
	main.world.garage.set_door_open(true)
	await seconds(2.0)
	check(not climate._indoors and not main.world.garage._door_shade.visible, "with an open door the street is back")
	# Sounds of the surroundings
	var ambience := main.world.get_node("Ambience") as Ambience
	climate.set_hours(12.0)
	var day := ambience.wanted(Vector3(-150, 1, -120), false)
	climate.set_hours(23.5)
	var night := ambience.wanted(Vector3(-150, 1, -120), false)
	var avenue := ambience.wanted(Vector3(60, 1, 0), false)
	check(day[&"crickets"] == 0.0 and night[&"crickets"] > 0.05 and avenue[&"hum"] > night[&"hum"], "crickets at night in the park, traffic in the streets")
	for sound: AudioStreamWAV in [SoundBank.city_hum(), SoundBank.wind(), SoundBank.crickets(), SoundBank.hiss(), SoundBank.bird(0)]:
		var loudest := 0
		for i in range(0, sound.data.size(), 2):
			loudest = maxi(loudest, absi(sound.data.decode_s16(i)))
		check(loudest > 3000, "a sound reaches %d%% of full level" % (loudest * 100 / 32767))
	var spray := car.get_node("Effects") as VehicleEffects if car.has_node("Effects") else null
	check(spray == null or not spray._spray.emitting, "a parked car throws up no water")
	await _graphics_two()
	await _city_lights()
	_advertising()
	await _daytime()

func _graphics_two() -> void:
	var climate := main.world.climate
	var env := climate._env
	Settings.graphics = Settings.Graphics.HIGH
	Settings.changed.emit()
	# Sun, sky, tone
	climate.set_weather(Climate.Weather.CLEAR, true)
	climate.set_hours(12.0)
	var sun := climate._light.light_color
	var sky := env.ambient_light_color
	check(sun.r > sun.b + 0.1 and sky.b > sky.r + 0.1, "warm sun %s, cool sky %s" % [sun, sky])
	check(env.tonemap_mode == Environment.TONE_MAPPER_AGX and env.ssao_enabled and env.ssil_enabled and not env.sdfgi_enabled, "AgX, SSAO and SSIL are on, SDFGI waits for its switch")
	Settings.bounced_light = true
	Settings.commit()
	check(env.sdfgi_enabled and not climate.mirror_environment.sdfgi_enabled, "SDFGI can be switched on, mirrors go without")
	check(get_viewport().msaa_3d == Viewport.MSAA_DISABLED, "never together with MSAA, which gives it dark lines")
	Settings.bounced_light = false
	Settings.commit()
	check(get_viewport().msaa_3d == Viewport.MSAA_2X, "MSAA is back without it")
	Settings.graphics = Settings.Graphics.MEDIUM
	Settings.changed.emit()
	check(not env.ssil_enabled and not climate._mist.visible, "medium graphics leave out SSIL and drifting mist")
	Settings.graphics = Settings.Graphics.HIGH
	Settings.changed.emit()
	var noon := climate.mist
	climate.set_hours(6.5)
	check(noon < 0.05 and climate.mist > 0.8, "mist in the morning (%.2f), none at noon (%.2f)" % [climate.mist, noon])
	# Lawn
	var path := Vector3(-103, 0, -92)
	check(GroundMask.at(path) > 0.99 and GroundMask.at(path + Vector3(0, 0, 6)) < 0.01, "the mask knows path and lawn")
	var bench := StreetLife.POND.get_center() + Vector2(StreetLife.POND.size.x * 0.5 + 12.0, 0)
	check(GroundMask.at(Vector3(bench.x, 0, bench.y)) < 0.99, "the bank of the pond is lawn")
	var tuft := Greenery.tuft_mesh(null).surface_get_arrays(0)
	var bends := true
	for i in tuft[Mesh.ARRAY_VERTEX].size():
		bends = bends and ((tuft[Mesh.ARRAY_COLOR][i] as Color).a > 0.9) == ((tuft[Mesh.ARRAY_VERTEX][i] as Vector3).y > 0.1)
	check(bends, "blades are fixed at the root and bend at the tip")
	var leaves := Greenery.leafy_tree(1.0).surface_get_arrays(0)
	var outward := 0
	for i in leaves[Mesh.ARRAY_VERTEX].size():
		outward += int((leaves[Mesh.ARRAY_NORMAL][i] as Vector3).dot((leaves[Mesh.ARRAY_VERTEX][i] as Vector3) - Vector3(0, 3.1, 0)) > 0.0)
	check(outward > leaves[Mesh.ARRAY_VERTEX].size() * 0.9, "%d%% of the leaves face away from the middle of the tree" % (outward * 100 / leaves[Mesh.ARRAY_VERTEX].size()))
	var meadow := main.world.get_node("Meadow") as Meadow
	var counts := []
	for level in 3:
		Settings.graphics = level
		Settings.changed.emit()
		counts.append(meadow._grass.multimesh.visible_instance_count + meadow._flowers.multimesh.visible_instance_count)
	check(counts[0] == 0 and counts[1] > 5000 and counts[2] > 20000 and meadow._grass.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "plants around the camera per level %s, without shadows of their own" % [counts])
	# Lights
	climate.set_hours(23.0)
	var lights := main.world.lights
	check(lights.places.size() > 100, "%d lanterns and shop windows share %d lights" % [lights.places.size(), LocalLights.POOL])
	lights.set_process(false)
	lights.assign(Vector3(-120, 1.7, -44))
	var held := lights._holds.filter(func(place: int) -> bool: return place >= 0)
	var nearest := range(lights.places.size()).reduce(func(best: int, i: int) -> int: return i if lights.places[i].origin.distance_to(Vector3(-120, 1.7, -44)) < lights.places[best].origin.distance_to(Vector3(-120, 1.7, -44)) else best, 0) as int
	check(nearest in held and held.size() <= LocalLights.POOL, "the nearest lantern has one")
	var before := lights._holds.duplicate()
	lights.assign(Vector3(-119, 1.7, -44))
	check(lights._holds == before, "lights stay where they are after one step")
	lights.set_process(true)
	Settings.third_person = true
	player.place(main.world.garage.player_spot(), car.global_position)
	await seconds(0.3)
	check(lights.fill.visible and lights.fill.light_cull_mask == LocalLights.FIGURE_LAYER, "a fill light follows the character")
	Settings.third_person = false
	await seconds(0.2)
	check(not lights.fill.visible, "and is off in first person")
	# Camera
	var lens := main.get_node("Lens") as Lens
	Settings.field_of_view = 85.0
	Settings.changed.emit()
	check(is_equal_approx(player.camera.fov, 85.0) and lens._film.visible, "field of view follows the setting, the film look is on")
	Settings.field_of_view = 75.0
	Settings.film_look = false
	Settings.changed.emit()
	check(not lens._film.visible, "vignette and grain can be switched off")
	Settings.film_look = true
	player.place(car.global_position + car.global_basis * Vector3(-1.5, 0.05, -1.2), car.global_position + car.global_basis * Vector3(-0.8, 0.75, -1.3))
	await seconds(1.5)
	var close := lens.focus
	player.view.pitch = 1.2
	await seconds(1.5)
	check(close > 0.5 and lens.focus < 0.1, "the background blurs at close work (%.2f) and not otherwise (%.2f)" % [close, lens.focus])
	Settings.frame_limit = 60.0
	Settings.commit()
	check(Engine.max_fps == 60, "frames can be limited")
	Settings.frame_limit = 250.0
	Settings.commit()
	check(Engine.max_fps == 0, "or not")
	main.pause_menu.set_paused(true)
	main.pause_menu.show_view()
	check(main.pause_menu.view.visible and not main.pause_menu.visible, "the menu leads to the view settings")
	main.pause_menu.view.close()
	check(main.pause_menu.visible, "and back")
	main.pause_menu.set_paused(false)


## Fourth round: sky worked out from the sun, shadows in four pictures, living plants, vapour, mirrors for paint and glass.
func _daytime() -> void:
	var climate := main.world.climate
	var light := climate._light
	Settings.graphics = Settings.Graphics.HIGH
	Settings.changed.emit()
	climate.set_weather(Climate.Weather.CLEAR, true)
	climate.set_hours(12.0)
	await seconds(0.8)
	var high := Vector3(0, 0.9, 0.43).normalized()
	var up := Air.sky(Vector3.UP, high, 0.005)
	var rim := Air.sky(Vector3(1, 0.05, 0).normalized(), high, 0.005)
	check(up.z > up.x * 2.0 and rim.z / rim.x < up.z / up.x * 0.7, "the sky is blue above (%.1f times as blue as red) and paler at the horizon (%.1f)" % [up.z / up.x, rim.z / rim.x])
	var noon := Air.passing(0.9, 0.0, 0.005)
	var late := Air.passing(0.05, 0.0, 0.005)
	check(noon.z / noon.x > 0.7 and late.z / late.x < 0.35, "sunlight is nearly white at noon (%.2f) and orange when low (%.2f)" % [noon.z / noon.x, late.z / late.x])
	check(light.light_color.b < 1.0 and climate._env.ambient_light_color.b > climate._env.ambient_light_color.r, "warm sun, cool shade")
	check(climate._env.fog_aerial_perspective > 0.5, "far houses take on the colour of the sky")
	check(light.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS and light.directional_shadow_blend_splits and light.directional_shadow_max_distance > 150.0, "four blended shadow pictures up to %d m" % light.directional_shadow_max_distance)
	check(light.directional_shadow_pancake_size > 200.0, "a low sun does not shine through houses")
	for shader: String in ["foliage", "meadow", "imposter"]:
		check("leaf_light(" in FileAccess.get_file_as_string("res://assets/shaders/%s.gdshader" % shader), "light comes through leaves: " + shader)
	check(Surfaces.bark().shader.resource_path.ends_with("bark.gdshader"), "trunks sway")
	var plumes := main.world.hazards.plumes
	check(plumes.size() > 12 and plumes.all(func(plume: GPUParticles3D) -> bool: return plume.process_material.turbulence_enabled), "%d plumes of curling steam" % plumes.size())
	var probes: StreetProbes = main.world.get_node("StreetProbes")
	check(probes.visible and probes.probes.size() == 10 and probes.probes.all(func(probe: ReflectionProbe) -> bool: return probe.update_mode == ReflectionProbe.UPDATE_ONCE and not probe.reflection_mask & PlanarMirror.GROUND_LAYER), "%d mirrors for paint and glass, drawn only when needed" % probes.probes.size())
	var pace := SteadyPace.new()
	add_child(pace)
	pace.set_process(false)
	for i in 530:
		pace.count(0.008)
	check(Engine.max_physics_steps_per_frame == SteadyPace.FEW, "a hitch does not pile up physics steps")
	for i in 220:
		pace.count(0.04)
	check(Engine.max_physics_steps_per_frame == SteadyPace.MANY, "but a slow computer keeps the game at full speed")
	pace.free()
	Engine.max_physics_steps_per_frame = SteadyPace.FEW
	probes.renew(0)
	check(absf(probes.drawn[0].x - climate.hours) < 0.01, "a mirror knows its hour")
	Settings.graphics = Settings.Graphics.MEDIUM
	Settings.changed.emit()
	await seconds(0.1)
	check(not probes.visible and light.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS and light.directional_shadow_max_distance < 100.0, "medium graphics save the mirrors and two shadow pictures")
	Settings.graphics = Settings.Graphics.HIGH
	Settings.changed.emit()


func _city_lights() -> void:
	var climate := main.world.climate
	var signs := main.world.city.signs
	Settings.graphics = Settings.Graphics.HIGH
	Settings.changed.emit()
	climate.set_weather(Climate.Weather.CLEAR, true)
	climate.set_hours(12.0)
	await seconds(0.6)
	var walls := CityMesh.wall_material()
	var noon := climate._env.ambient_light_energy
	check(signs.lights.all(func(light: Light3D) -> bool: return not light.visible), "by day the screens light nothing")
	climate.set_hours(22.5)
	await seconds(0.8)
	check(signs.screens.size() > 13 and signs.neons.size() > 20 and signs.halos.size() > 50, "%d screens and boards, %d faces of neon signs, %d halos" % [signs.screens.size(), signs.neons.size(), signs.halos.size()])
	check(["Screens", "Neon", "Halos"].all(func(title: String) -> bool: return signs.get_node(title) is MultiMeshInstance3D), "each kind is a single draw")
	var kinds := signs.customs.map(func(look: Color) -> int: return int(look.g) % 4)
	var powers := signs.customs.map(func(look: Color) -> float: return look.a)
	check(range(3).all(func(kind: int) -> bool: return kind in kinds) and powers.max() - powers.min() > 0.3, "LED, LCD and vinyl, brightness from %.2f to %.2f" % [powers.min(), powers.max()])
	check(signs.lights.size() == signs.screens.size() and signs.lights.all(func(light: Light3D) -> bool: return light.visible and not light.shadow_enabled and light.distance_fade_enabled), "at night each lights the street, without shadows and only near by")
	await seconds(1.5)
	var fits := true
	for i in signs.lights.size():
		var goal := Ads.glow(signs.showing(i))
		fits = fits and signs.lights[i].light_color.s > goal.s * 0.3
	check(fits, "in the colours of the picture")
	var led := kinds.find(Signage.Kind.LED)
	var first := signs.showing(led)
	signs._clock += Signage.SWITCH
	check(signs.showing(led) != first, "the advertisement changes")
	check(Signage.kelvin(2700.0).b < 0.5 and Signage.kelvin(5500.0).b > 0.85 and Signage.kelvin(5500.0).r > 0.99, "2700 K is warm %s, 5500 K nearly white %s" % [Signage.kelvin(2700.0), Signage.kelvin(5500.0)])
	var warmth := main.world._night_lights.filter(func(light: Light3D) -> bool: return light is SpotLight3D).map(func(light: Light3D) -> float: return light.light_color.b)
	check(warmth.max() - warmth.min() > 0.4, "street lamps from sodium to LED (blue %.2f to %.2f)" % [warmth.min(), warmth.max()])
	check(climate._env.ambient_light_energy < noon * 0.5, "the night is dark between the lamps (%.2f, noon %.2f)" % [climate._env.ambient_light_energy, noon])
	var evening: float = walls.get_shader_parameter(&"awake")
	climate.set_hours(3.0)
	await seconds(0.8)
	check(evening > 0.95 and walls.get_shader_parameter(&"awake") < 0.55, "most windows are dark at three in the morning")


func _advertising() -> void:
	var city: City = main.world.city
	var signs := city.signs
	var places := city.places
	var pages := Ads.layers()
	var art: Texture2DArray = load(Ads.ART)
	var ink: Texture2DArray = load(Ads.INK)
	check(art.get_layers() == pages.size() and ink.get_layers() == pages.size(), "%d advertisements with pictures and letters" % pages.size())
	check(art.has_mipmaps() and ink.has_mipmaps() and art.get_width() >= 1024, "sharp from far and near")
	check(pages.all(func(page: Array) -> bool: return ["name", "head", "tag", "small"].all(func(part: String) -> bool: return page[0][part] != "")), "each has a brand, a headline, a tagline and small print")
	check(Ads.BRANDS.all(func(brand: Dictionary) -> bool: return brand.badge != "" and absf(Ads.on_box(brand).get_luminance() - (brand.box as Color).get_luminance()) > 0.3), "and a badge that can be read")
	check(City.SHOPS.all(func(shop: String) -> bool: return shop in Ads.NAMES) and load(Ads.NAMES_SHEET).get_meta(&"sizes").size() == Ads.NAMES.size(), "every shop has its name in metal")
	check(signs.letters.size() >= city.lintels.size() and city.lintels.size() > 100, "%d names over shops" % city.lintels.size())
	check(city.lintels.all(func(sign: Vector4) -> bool: return sign.x <= sign.z - 0.5 and sign.y <= sign.w - 0.2 and sign.y > 0.12), "none longer or higher than the board behind it")

	var stretched := 0
	for i in signs.screens.size():
		var size := signs.screens[i].basis.get_scale()
		stretched += int(absf(size.x / size.y / Ads.ASPECT[signs.formats[i]] - 1.0) > 0.01)
	check(stretched == 0 and signs.formats.has(Ads.Format.TALL) and signs.formats.has(Ads.Format.WIDE) and signs.formats.has(Ads.Format.BANNER), "2:3, 16:9 and 4:1, none stretched")
	check(city.screens == City.SCREENS.size(), "%d screens at the crossing" % city.screens)

	# Every sign again, as if it was not there yet
	var faults: Array[String] = []
	var count := [0, 0, 0, 0]
	for sign: Array in places.placed:
		var side: SignPlaces.Facade = sign[0]
		side.signs.erase(sign[1])
		var fault := places.trouble(side, sign[1], sign[2])
		side.signs.append(sign[1])
		count[sign[2]] += 1
		if fault != "":
			faults.append("%s at %s %s" % [SignPlaces.What.keys()[sign[2]], side.at((sign[1] as Rect2).get_center()), fault])
	check(faults.is_empty(), "%d paintings, %d screens and %d neon signs clear of windows, fire escapes, corners and each other %s" % [count[0], count[1], count[3], faults.slice(0, 3)])
	var paintings := places.placed.filter(func(sign: Array) -> bool: return sign[2] == SignPlaces.What.PAINT)
	check(paintings.size() > 6 and paintings.all(func(sign: Array) -> bool: return sign[0].bays == 0.0), "paint only on bare brick")
	check(paintings.all(func(sign: Array) -> bool: return places.seen_from_street(sign[0], sign[1], main.world.surfaces) > 0), "each can be seen from a street")
	check(paintings.all(func(sign: Array) -> bool: return not places.in_front(sign[0]).any(func(shade: Rect2) -> bool: return shade.intersects(sign[1]))), "nothing stands close in front of one")
	check(signs.roof_spots.size() > 5 and signs.roof_spots.all(places.is_free), "%d boards on roofs, clear of huts, tanks and air conditioning" % signs.roof_spots.size())

	# The rules themselves, on a wall of 10 x 10 m with three windows on each of three floors
	var rules := SignPlaces.new()
	var wall := rules.add_side(Vector2.ZERO, Vector2(0, 1), 10.0, 0.0, 10.0, 3.0, 3.0, Color.WHITE, 0)
	const SCREEN := SignPlaces.What.SCREEN
	check(rules.trouble(wall, Rect2(2, 2, 5, 5), SCREEN) == "covers windows", "no sign over windows")
	wall.bare.append(Rect2(0, 0, 10, 10))
	check(rules.trouble(wall, Rect2(2, 2, 5, 5), SCREEN) == "", "but on a clad part")
	check(rules.trouble(wall, Rect2(6, 2, 5, 5), SCREEN) != "" and rules.trouble(wall, Rect2(2, 7, 5, 5), SCREEN) != "", "not over a corner or the roof")
	wall.blocked.append(Rect2(6, 0, 3, 8))
	check(rules.trouble(wall, Rect2(2, 2, 5, 5), SCREEN) != "", "not behind a fire escape")
	rules.place(wall, Rect2(1, 1, 3, 3), SCREEN)
	check(rules.trouble(wall, Rect2(3, 3, 2, 2), SCREEN) != "", "not on another sign")
	rules.boxes.append(AABB(Vector3(4, 0, 2), Vector3(2, 6, 2)))
	check(rules.in_front(wall).size() == 1 and rules.in_front(wall)[0].is_equal_approx(Rect2(4, 0, 2, 6)), "a house in front hides its own shape")


func suite_persist_world() -> void:
	SaveGame.path = "user://test_save_%d.json" % OS.get_process_id()
	SaveGame.erase()
	var climate := main.world.climate
	climate.set_weather(Climate.Weather.RAIN, true)
	climate.set_hours(21.25)
	climate.day = 4
	SurfaceMap.wetness = 0.6
	main.save()
	var written := SaveGame.read()
	main.queue_free()
	await seconds(0.3)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	player = main.player
	climate = main.world.climate
	climate.automatic = false
	await seconds(0.2)
	check(climate.day == 4 and absf(climate.hours - 21.25) < 0.02 and climate.lamps_on, "day %d, %s, lamps on" % [climate.day, climate.clock_text()])
	check(climate.weather == Climate.Weather.RAIN and Climate.rain > 0.5 and absf(SurfaceMap.wetness - 0.6) < 0.05, "still raining on wet roads")
	written.erase("climate")
	main.load_state(written)
	await seconds(0.1)
	check(climate.clock_text() == "09:00" and Climate.rain == 0.0, "saves from before Phase 6 start on a clear morning")
	written["climate"] = {"hours": -5, "weather": 77, "wetness": 9, "day": -3}
	main.load_state(written)
	await seconds(0.1)
	check(climate.hours >= 0.0 and climate.hours < 24.0 and climate.weather == Climate.Weather.FOG and climate.day == 1, "broken values are put right")
	SaveGame.erase()
	SaveGame.path = ""
	SurfaceMap.wetness = 0.0


## A fixed piece of work that uses nothing of the game; returns the microseconds it took. It mixes what the
## game's scripts do: arithmetic, vectors, calls, dictionaries and objects. Changing it changes YARDSTICK.
func _yardstick() -> int:
	var begin := Time.get_ticks_usec()
	var table := {}
	var things: Array[Node3D] = []
	for i in 64:
		things.append(Node3D.new())
	var sum := 0.0
	for i in 48000:
		var thing := things[i % 64]
		thing.position = Vector3(i, sin(i), 1.0).normalized()
		sum = lerpf(sum, thing.transform.origin.dot(Vector3.ONE), 0.1)
		table[i % 512] = sum + float(table.get((i * 7) % 512, 0.0))
	for thing in things:
		thing.free()
	return Time.get_ticks_usec() - begin


## Milliseconds of work per simulated second, with parts of the world switched off in turn.
## How fast a computer runs changes by the hour (heat, battery, other programs), so the yardstick is timed
## all through each measurement, and the limits are for a computer that needs YARDSTICK for it.
func suite_cost() -> void:
	const YARDSTICK := 14400.0  ## microseconds
	const SLICES := 16
	var measure := func(label: String) -> float:
		await seconds(0.2)
		var spent := 0
		var yardstick := 0
		for i in SLICES:
			yardstick += _yardstick()
			var begin := Time.get_ticks_usec()
			await seconds(4.0 / SLICES)
			spent += Time.get_ticks_usec() - begin
		var slowness := yardstick / (YARDSTICK * SLICES)
		var cost := spent / 4000.0 / slowness
		print("    %-28s %.0f ms per second (%.0f measured, computer %.2f times as slow as the reference)" % [label, cost, spent / 4000.0, slowness])
		return cost
	var quiet: float = await measure.call("empty town")
	for node: Node in [main.world.climate, main.world.signals[0], main.world.signals[1], main.hud, main.mirrors, main.people, main.traffic, car]:
		var before := node.process_mode
		node.process_mode = Node.PROCESS_MODE_DISABLED
		await measure.call("without " + node.name)
		node.process_mode = before
	var greenery := main.world.get_node("Greenery")
	main.world.remove_child(greenery)
	await measure.call("without greenery")
	main.world.add_child(greenery)
	player.place(Vector3(24, 0.2, 8.5), Vector3(40, 1, 0))
	await _start_traffic(1.0)
	main.traffic.populate()
	main.people.populate()
	var busy: float = await measure.call("full town")
	main.people.process_mode = Node.PROCESS_MODE_DISABLED
	await measure.call("full town without people")
	check(quiet < 250.0 and busy < 500.0, "the town leaves room for the game: %.0f and %.0f ms per second" % [quiet, busy])


# --- The player's character -------------------------------------------------

func suite_character() -> void:
	check(player.scene_file_path == "res://scenes/characters/PlayerCharacter.tscn" and player is CharacterBody3D, "the player is PlayerCharacter.tscn")
	var parts: Array = [player.controller, player.view, player.animation, player.arms, player.interactor, player.vehicle_actions, player.hands]
	check(parts.all(func(node: Node) -> bool: return node != null), "all seven systems are there")
	var body := player.body
	check(body.height >= 1.75 and body.height <= 1.85, "height %.2f m" % body.height)
	check(body.bones.size() == Humanoid.names.size(), "%d humanoid bones" % body.bones.size())
	var textured := 0
	var lods := 0
	var parts_of_body := 0
	for mesh in body.meshes:
		for i in mesh.mesh.get_surface_count():
			parts_of_body += 1
			var material := mesh.get_active_material(i) as StandardMaterial3D
			textured += int(material.albedo_texture != null and (material.normal_texture != null or mesh.mesh.surface_get_name(i) == "opacity"))
			var data := RenderingServer.mesh_get_surface(mesh.mesh.get_rid(), i)
			lods += int(not (data.get("lods", []) as Array).is_empty())
	check(parts_of_body == 3 and textured == 3, "%d of %d parts have colour and relief pictures" % [textured, parts_of_body])
	check(lods == 3, "%d parts have simpler versions for the distance" % lods)
	# Every state has an animation that exists, and every bone track finds its bone
	var animation := player.animation
	var library := animation.motions.library
	check(animation.motions.missing.is_empty(), "no motion is missing")
	check([&"idle", &"walk", &"run"].all(func(id: StringName) -> bool: return animation.motions.sources[id] == MotionLibrary.Source.CLIP), "standing, walking and running are recorded motions")
	var worked := [&"repair", &"tool_use", &"kneel", &"kneel_repair", &"kneel_tool_use", &"jump", &"fall", &"land", &"enter_vehicle", &"exit_vehicle", &"enter_vehicle_right", &"exit_vehicle_right"]
	var made_up := worked.filter(func(id: StringName) -> bool: return animation.motions.sources[id] != MotionLibrary.Source.CLIP)
	check(made_up.is_empty(), "so are working, kneeling, jumping and changing seats %s" % ", ".join(made_up))
	_check_recorded(library)
	for state: StringName in CharacterAnimationController.STATES:
		var clip: StringName = CharacterAnimationController.STATES[state]
		if clip != &"" and not library.has_animation(clip):
			check(false, "state %s has no animation" % state)
	var lost := 0
	for id in library.get_animation_list():
		var clip := library.get_animation(id)
		for track in clip.get_track_count():
			var path := clip.track_get_path(track)
			if clip.track_get_type(track) == Animation.TYPE_METHOD:
				lost += int(body.get_node_or_null(path) != animation)
			else:
				lost += int((body.get_node(NodePath(path.get_concatenated_names())) as Skeleton3D).find_bone(path.get_concatenated_subnames()) < 0)
	check(lost == 0, "all tracks lead somewhere (%d animations)" % library.get_animation_list().size())
	# A motion nobody has made
	var with_gap := MotionLibrary.build(body, body.get_path_to(body.skeleton), body.get_path_to(animation), [&"juggle"])
	check(with_gap.missing == [&"juggle"] and with_gap.library.has_animation(&"juggle") and with_gap.sources[&"juggle"] == MotionLibrary.Source.PLACEHOLDER, "an unknown motion gets a marked placeholder")
	# Collision shape follows the posture
	var capsule := player.shape.shape as CapsuleShape3D
	check(absf(capsule.height - 1.78) < 0.01, "capsule fits a standing person")
	player.set_crouching(true)
	check(absf(capsule.height - 0.9) < 0.01 and absf(player.shape.position.y - 0.45) < 0.01, "and a crouching one")


## The recorded working motions fit the timing of the game and the postures before and after them.
func _check_recorded(library: AnimationLibrary) -> void:
	for id: StringName in [&"repair", &"tool_use", &"kneel_repair", &"kneel_tool_use"]:
		var clip := library.get_animation(id)
		var beats := 0
		for track in clip.get_track_count():
			if clip.track_get_type(track) == Animation.TYPE_METHOD:
				beats = clip.track_get_key_count(track)
		check(absf(clip.length / beats - ToolController.STROKE * 0.5) < 0.01, "%s: %d sounds in %.2f s, in time with the tool" % [id, beats, clip.length])
	# Played on a body of its own, without the game around it
	var rig := CharacterRig.new()
	add_child(rig)
	rig.load_model()
	var drive := library.get_animation(&"drive")
	for data: Array in [[&"enter_vehicle", 1.0], [&"enter_vehicle_right", 1.0], [&"exit_vehicle", 0.0], [&"exit_vehicle_right", 0.0]]:
		_pose(rig, drive, 0.0)
		var head := rig.bone_position(&"Head")
		var foot := rig.bone_position(&"LeftFoot")
		var clip := library.get_animation(data[0])
		_pose(rig, clip, clip.length * data[1])
		var gap := maxf(head.distance_to(rig.bone_position(&"Head")), foot.distance_to(rig.bone_position(&"LeftFoot")))
		check(gap < 0.03, "%s meets the posture at the wheel (%.1f cm)" % [data[0], gap * 100.0])
	for data: Array in [[&"repair", &"LeftToes", 0.0, 0.08], [&"tool_use", &"LeftToes", 0.0, 0.08], [&"land", &"LeftToes", 0.0, 0.08], [&"kneel", &"RightLowerLeg", 0.0, 0.1], [&"kneel_repair", &"RightLowerLeg", 0.0, 0.1]]:
		var clip := library.get_animation(data[0])
		var low := INF
		var high := -INF
		for k in 9:
			_pose(rig, clip, clip.length * k / 8.0)
			var y := rig.bone_position(data[1]).y
			low = minf(low, y)
			high = maxf(high, y)
		check(low > data[2] and high < data[3], "%s: %s stays on the ground (%.0f to %.0f mm)" % [data[0], data[1], low * 1000.0, high * 1000.0])
	rig.free()


func _pose(rig: CharacterRig, clip: Animation, time: float) -> void:
	for track in clip.get_track_count():
		var bone := rig.skeleton.find_bone(clip.track_get_path(track).get_concatenated_subnames())
		match clip.track_get_type(track):
			Animation.TYPE_POSITION_3D:
				rig.skeleton.set_bone_pose_position(bone, clip.position_track_interpolate(track, time))
			Animation.TYPE_ROTATION_3D:
				rig.skeleton.set_bone_pose_rotation(bone, clip.rotation_track_interpolate(track, time))


## A model as other programs export it: other names, centimetres, rolled bones, lowered arms.
func suite_models() -> void:
	for data: Array in [["mixamorig:LeftForeArm", &"LeftLowerArm"], ["upperarm_l", &"LeftUpperArm"], ["thigh_r", &"RightUpperLeg"], ["J_Bip_L_Hand", &""], ["Spine2", &"UpperChest"],
			["RightHandIndex2", &"RightIndexIntermediate"], ["index_01_l", &"LeftIndexProximal"], ["pelvis", &"Hips"], ["Bip001 R Calf", &"RightLowerLeg"], ["hair_tip", &""],
			["DEF-forearm.L", &"LeftLowerArm"], ["DEF-thumb.02.R", &""], ["LeftToeBase", &"LeftToes"], ["ball_r", &"RightToes"], ["clavicle_l", &"LeftShoulder"], ["Head", &"Head"]]:
		var got := Humanoid.recognise(data[0])
		if data[1] != &"" or data[0] == "hair_tip":
			check(got == data[1], "%s is %s" % [data[0], got if got != &"" else &"nothing"])
	var plain := CharacterRig.new()
	var other := CharacterRig.new()
	add_child(plain)
	add_child(other)
	other.position = Vector3(3, 0, 0)
	check(plain.load_model("res://tests/assets/plain.glb") and other.load_model("res://tests/assets/variant.glb"), "both models load")
	check(other.bones.size() == 52 and other.height > 1.75 and other.height < 1.85, "bones found, %.2f m tall" % other.height)
	var pose := MotionLibrary.new()._run(0.3).solve()
	plain.apply(pose)
	other.apply(pose)
	await seconds(0.1)
	var worst := 0.0
	var worst_turn := 0.0
	for id in Humanoid.names:
		worst = maxf(worst, plain.bone_position(id).distance_to(other.bone_position(id) - other.position))
		worst_turn = maxf(worst_turn, Quaternion(plain.bone_turn(id)).angle_to(Quaternion(other.bone_turn(id))))
	check(worst < 0.01 and worst_turn < 0.05, "the same posture on both: %.1f mm, %.1f degrees apart" % [worst * 1000.0, rad_to_deg(worst_turn)])
	# A clip that comes with one model, played by the other
	var maker := MotionLibrary.build(other, other.get_path_to(other.skeleton), other.get_path_to(player.animation))
	var foreign := AnimationPlayer.new()
	other.model.add_child(foreign)
	foreign.root_node = foreign.get_path_to(other)
	var clips := AnimationLibrary.new()
	clips.add_animation(&"mixamo_com|Walking", maker.library.get_animation(&"walk"))
	clips.add_animation(&"Standing_Idle", maker.library.get_animation(&"idle"))
	foreign.add_animation_library(&"", clips)
	var found: Dictionary[StringName, Array] = {}
	var target := MotionLibrary.new()
	target._rig = plain
	target._tracks = plain.get_path_to(plain.skeleton)
	target._collect(other, "", found)
	check(found.has(&"walk") and found.has(&"idle"), "clips are recognised by name: %s" % ", ".join(found.keys()))
	var walk := target._from_clip(&"walk", other, found[&"walk"][1])
	var viewer := AnimationPlayer.new()
	plain.add_child(viewer)
	viewer.root_node = viewer.get_path_to(plain)
	var converted := AnimationLibrary.new()
	converted.add_animation(&"walk", walk)
	viewer.add_animation_library(&"", converted)
	worst = 0.0
	for k in 5:
		viewer.play(&"walk")
		viewer.seek(k * 0.2, true)
		foreign.play(&"mixamo_com|Walking")
		foreign.seek(k * 0.2, true)
		for id: StringName in [&"LeftFoot", &"RightFoot", &"LeftHand", &"RightHand", &"Head"]:
			worst = maxf(worst, plain.bone_position(id).distance_to(other.bone_position(id) - other.position))
	check(worst < 0.02 and walk.loop_mode == Animation.LOOP_LINEAR, "its walk fits the other skeleton within %.1f mm" % (worst * 1000.0))
	# Pictures larger than needed
	var big := StandardMaterial3D.new()
	big.albedo_texture = ImageTexture.create_from_image(Image.create(4096, 2048, false, Image.FORMAT_RGB8))
	plain.meshes[0].set_surface_override_material(0, big)
	plain._limit_textures()
	check(big.albedo_texture.get_width() == 2048 and big.albedo_texture.get_height() == 1024 and plain.shrunk == 1, "a 4K texture is scaled down to 2K")
	# Something that is no person
	var wrong := CharacterRig.new()
	add_child(wrong)
	check(not wrong.load_model("res://tests/assets/variant_0.png") and wrong.model != null and wrong.path == CharacterRig.FALLBACK, "a file that is no model is refused: %s" % wrong.problem)


func _mouse(relative: Vector2) -> void:
	# Headless there is no captured mouse, so the view gets the movement directly
	player.view.yaw -= deg_to_rad(relative.x * Settings.mouse_sensitivity)
	player.view.pitch = clampf(player.view.pitch - deg_to_rad(relative.y * Settings.mouse_sensitivity), -1.5, 1.5)


func suite_third_person() -> void:
	var animation := player.animation
	var street := Vector3(-60, 0.05, 1)
	player.place(street, street + Vector3(-10, 1.6, 0))
	await seconds(0.3)
	check(not player.view.is_third_person() and player.view.hides_body(), "the game starts in first person")
	await tap(KEY_V)
	await seconds(0.5)
	var camera := player.camera
	var offset := camera.global_position - player.global_position
	check(Settings.third_person and offset.x > 2.2 and offset.x < 3.0 and offset.y > 1.2, "V puts the camera behind the character %s" % offset.snappedf(0.01))
	check(not player.view.hides_body() and player.body.meshes[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and not player.arms.visible, "the body is seen, the first person arms are not")
	check(animation.motion() == &"idle" and animation.state == &"Move", "stands idle")
	var steps := [0]
	animation.event.connect(func(id: StringName) -> void: steps[0] += int(id in [&"step_left", &"step_right"]))
	# Walking and running
	key(KEY_W, true)
	await seconds(1.0)
	check(animation.motion() == &"walk" and absf(animation.speed - 2.4) < 0.1, "walks")
	var blend: float = animation.tree.get("parameters/Move/gait/blend_position")
	steps[0] = 0
	await seconds(2.0)
	check(steps[0] >= 4 and steps[0] <= 7, "%d footsteps in 2 s" % steps[0])
	key(KEY_SHIFT, true)
	var passed := []
	for i in 60:
		await get_tree().physics_frame
		passed.append(float(animation.tree.get("parameters/Move/gait/blend_position")))
	check(blend < 2.5 and passed[-1] > 5.0 and passed.any(func(v: float) -> bool: return v > 3.0 and v < 4.6), "walk blends into run with the speed")
	check(animation.motion() == &"run", "runs")
	var slip := await _foot_slip(1.0)
	check(slip < 0.35, "feet stay on the ground while running (slip %.0f%% of the way)" % (slip * 100.0))
	key(KEY_SHIFT, false)
	await seconds(0.6)
	slip = await _foot_slip(1.5)
	check(slip < 0.2, "and while walking (slip %.0f%%)" % (slip * 100.0))
	key(KEY_W, false)
	await seconds(0.6)
	check(animation.motion() == &"idle", "stops")
	# The body turns to where it walks, seen from the camera
	for data: Array in [[KEY_D, Vector3(0, 0, -1)], [KEY_S, Vector3(1, 0, 0)], [KEY_A, Vector3(0, 0, 1)]]:
		key(data[0], true)
		await seconds(0.8)
		var looks := -player.body.global_basis.z
		check(looks.dot(data[1]) > 0.97 and player.velocity.normalized().dot(data[1]) > 0.97, "%s: the character turns and goes there" % OS.get_keycode_string(data[0]))
		key(data[0], false)
		await seconds(0.3)
	key(KEY_SHIFT, true)
	await hold(KEY_S, 0.8)
	check(player.ground_speed() > 4.5, "sprints towards the camera too")
	key(KEY_SHIFT, false)
	await seconds(0.5)
	# Mouse
	Settings.mouse_sensitivity = 0.25
	var before := player.view.yaw
	_mouse(Vector2(360, 0))
	await seconds(0.4)
	offset = camera.global_position - player.global_position
	check(absf(wrapf(before - player.view.yaw, -PI, PI) - PI / 2.0) < 0.01 and offset.z > 2.0, "the mouse turns the camera around the character %s" % offset.snappedf(0.01))
	check((-player.body.global_basis.z).dot(-camera.global_basis.z) < 0.9, "the standing character does not turn with it")
	# Jump
	await tap(KEY_SPACE)
	check(animation.state == &"Jump", "jump: takes off")
	var seen := {}
	for i in 140:
		seen[animation.state] = true
		await get_tree().physics_frame
	check(seen.has(&"Fall") and seen.has(&"Land") and animation.state == &"Move", "falls, lands and stands: %s" % ", ".join(seen.keys()))
	# Crouching
	await tap(KEY_C)
	await seconds(0.6)
	check(animation.motion() == &"crouch_idle" and _final_height() < 1.15, "crouches (head at %.2f m)" % _final_height())
	key(KEY_W, true)
	await seconds(0.6)
	check(animation.motion() == &"crouch_walk", "walks crouched")
	key(KEY_W, false)
	await tap(KEY_C)
	await seconds(0.5)
	# Smooth following
	key(KEY_W, true)
	var jumps := 0.0
	var last := camera.global_position
	for i in 90:
		await get_tree().process_frame
		jumps = maxf(jumps, camera.global_position.distance_to(last))
		last = camera.global_position
	key(KEY_W, false)
	check(jumps < 0.06, "the camera follows smoothly (at most %.1f cm per frame)" % (jumps * 100.0))
	# Walls
	player.place(Vector3(-3, 0.05, -26.3), Vector3(-3, 1.6, 0))
	await seconds(0.6)
	var ray := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * 1.5, camera.global_position, Layers.WORLD)
	check(car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty() and camera.global_position.z > -26.9, "the camera stays in front of the wall")
	var gap := camera.global_position.distance_to(player.global_position + Vector3.UP * 1.58)
	check(gap > PlayerCameraController.TOO_CLOSE or player.view.hides_body(), "and never shows the character from inside (%.2f m)" % gap)
	# Back to first person
	await tap(KEY_V)
	await seconds(0.3)
	check(not Settings.third_person and absf(camera.global_position.y - player.global_position.y - 1.66) < 0.05 and player.view.hides_body(), "V goes back into the head")


## Height of the head bone as drawn.
func _final_height() -> float:
	return player.body.bone_position(&"Head").y - player.global_position.y


## Share of the way that the foot on the ground slides.
func _foot_slip(time: float) -> float:
	var slid := 0.0
	var way := 0.0
	var last := {}
	var position_before := player.feet()
	for i in ceili(time * 120.0):
		await get_tree().process_frame
		var here := player.feet()
		way += here.distance_to(position_before)
		position_before = here
		var lowest := &"LeftToes" if player.body.bone_position(&"LeftToes").y < player.body.bone_position(&"RightToes").y else &"RightToes"
		var at := player.body.bone_position(lowest)
		if last.has(lowest) and at.y - here.y < 0.06:
			slid += Vector2(at.x - last[lowest].x, at.z - last[lowest].z).length()
		last = {lowest: at}
	return slid / maxf(way, 0.01)


## Distance between the palm and the place where the held thing is gripped.
func _grip_error() -> float:
	var hands := player.hands
	var rig := hands._active_rig()
	var model: Node3D = hands._dipstick if hands._dipstick else hands._model
	if hands.hold == ToolController.Hold.BOTH and hands._dipstick == null:
		var worst := 0.0
		for side: StringName in Humanoid.SIDES:
			worst = maxf(worst, rig.palms[side].origin.distance_to(model.global_transform * hands._side_of_box(Humanoid.SIDES[side])))
		return worst
	return rig.palms[&"Right"].origin.distance_to(model.global_transform * (hands._grip_at if hands._dipstick == null else Vector3.ZERO))


func suite_first_person() -> void:
	var arms := player.arms
	var street := Vector3(-60, 0.05, 1)
	player.place(street, street + Vector3(-10, 1.6, 0))
	player.inventory.hold(null)
	await seconds(0.5)
	check(player.body.meshes.all(func(mesh: MeshInstance3D) -> bool: return mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY), "head and body only throw a shadow")
	check(not arms.visible, "empty hands stay out of the view")
	var names := arms.rig.meshes.map(func(mesh: MeshInstance3D) -> String: return mesh.name)
	check(arms.triangles > 1000 and arms.triangles < 30000 and "Face" not in names and "Boots" not in names, "arms of their own: %s, %d triangles" % [", ".join(names), arms.triangles])
	check(player.body.skeleton != arms.rig.skeleton, "on a skeleton of their own")
	# Everything that can be held, in both perspectives
	var things: Array[InventoryItem] = []
	for id: StringName in ItemCatalog.TOOLS:
		things.append(InventoryItem.create(InventoryItem.Kind.TOOL, id))
	for id: StringName in [&"oil_10w40", &"coolant"]:
		things.append(InventoryItem.create(InventoryItem.Kind.FLUID, id))
	for id: StringName in [&"tire_fl", &"battery", &"oil_filter", &"alternator", &"spark_plugs"]:
		things.append(InventoryItem.create(InventoryItem.Kind.PART, id))
	for third: bool in [false, true]:
		Settings.third_person = third
		var worst := 0.0
		var name_of_worst := ""
		var nearest := INF
		for item in things:
			player.inventory.add(item)
			player.inventory.hold(item)
			await seconds(0.35)
			var gap := _grip_error()
			if gap > worst:
				worst = gap
				name_of_worst = item.label()
			if not third:
				nearest = minf(nearest, player.arms.rig.palms[&"Right"].origin.distance_to(player.camera.global_position))
				if not arms.visible:
					check(false, "arms are visible with %s" % item.label())
			player.inventory.remove(item)
		check(worst < 0.05, "%s: hands lie on all %d items (worst %.1f cm, %s)" % ["third person" if third else "first person", things.size(), worst * 100.0, name_of_worst])
		if not third:
			check(nearest > 0.2, "no hand comes near the lens (%.2f m)" % nearest)
	Settings.third_person = false
	await seconds(0.6)
	check(not arms.visible, "without an item the arms go down again")
	carry(InventoryItem.Kind.TOOL, &"wrench", true)
	await seconds(0.4)
	check(arms._materials.all(func(m: BaseMaterial3D) -> bool: return m.use_z_clip_scale) and player.hands._materials.all(func(m: BaseMaterial3D) -> bool: return m.use_z_clip_scale), "arms and tools are drawn in front of walls")
	# They follow the view in every direction
	for pitch: float in [-1.4, 0.0, 1.4]:
		player.view.pitch = pitch
		await seconds(0.3)
		var seen := player.camera.global_transform.affine_inverse() * arms.rig.palms[&"Right"].origin
		check(seen.z < -0.2 and absf(seen.x) < 0.5 and absf(seen.y) < 0.5, "hand in view when looking %d degrees up %s" % [rad_to_deg(pitch), seen.snappedf(0.01)])


## One interaction from start to end. Returns what was seen on the way.
func _watch(target: Interactable, tap_only := false) -> Dictionary:
	var result := {"states": {}, "hand": INF, "grip": 0.0, "action": &"", "strokes": 0, "completed": false, "swing": 0.0, "off": 0.0}
	if not await reach(target):
		return result
	var seen := func(id: StringName) -> void: result.strokes += int(id in [&"stroke", &"stroke_back"])
	var done := func(_id: StringName, _on: Interactable, completed: bool) -> void: result.completed = completed
	player.animation.event.connect(seen)
	player.vehicle_actions.action_finished.connect(done)
	var goal := target.to_global(target.focus)
	key(KEY_E, true)
	var area := AABB()
	for i in 1100:
		await get_tree().physics_frame
		var actions := player.vehicle_actions
		if actions.action != &"":
			result.action = actions.action
		elif i > 5:
			break
		result.states[player.animation.state] = true
		var rig := player.hands._active_rig()
		for side: StringName in rig.palms:
			result.hand = minf(result.hand, rig.palms[side].origin.distance_to(goal))
		if player.hands.working >= 1.0:
			var at: Vector3 = rig.palms[&"Right"].origin
			area = AABB(at, Vector3.ZERO) if area == AABB() else area.expand(at)
			var eye := player.camera.global_position
			result.off = maxf(result.off, (at - eye).angle_to(goal - eye))
			if player.hands._follow or (player.hands.hold == ToolController.Hold.BOTH and player.hands._model and player.hands._model.visible):
				result.grip = maxf(result.grip, _grip_error())
		if tap_only and i == 6:
			key(KEY_E, false)
	key(KEY_E, false)
	result.swing = area.size.length()
	player.animation.event.disconnect(seen)
	player.vehicle_actions.action_finished.disconnect(done)
	return result


func suite_actions() -> void:
	var actions := player.vehicle_actions
	car.teleport(Transform3D(Basis(Vector3.UP, EAST), STRIP))
	await seconds(0.6)
	all_tools()
	var service := car.service
	var hood := car.model.panels[&"hood"]
	var trunk := car.model.panels[&"trunk"]
	var door := car.model.panels[&"passenger_door"]
	var area := func(panel: HingedPanel) -> Interactable: return panel.find_children("*", "Interactable", false, false)[0]
	player.inventory.hold(null)
	# Doors and lids move when the hand is there
	for data: Array in [[door, &"open_door", &"OpenDoor", &"close_door", &"CloseDoor", "door"], [trunk, &"open_lid", &"OpenLid", &"close_lid", &"CloseLid", "trunk"], [hood, &"open_lid", &"OpenLid", &"close_lid", &"CloseLid", "bonnet"]]:
		var panel: HingedPanel = data[0]
		for opening: bool in [true, false]:
			actions.last_trigger = &""
			var seen := await _watch(area.call(panel), true)
			var way := 1 if opening else 3
			check(panel.is_open == opening and seen.action == data[way] and seen.states.has(data[way + 1]) and actions.last_trigger == &"animation",
					"%s %s when the animation reaches it" % [data[5], "opens" if opening else "closes"])
			await seconds(0.6)
	# If a clip has no event, it still works
	player.animation.set_process(false)
	var block := player.animation.event.get_connections()
	for link in block:
		player.animation.event.disconnect(link.callable)
	await _watch(area.call(hood), true)
	check(hood.is_open and actions.last_trigger == &"timer", "a clip without events cannot block the game")
	for link in block:
		player.animation.event.connect(link.callable)
	await seconds(0.6)
	# Inspecting the engine
	player.place(car.to_global(Vector3(0, 0.05, -2.6)), car.to_global(Vector3(0, 0.7, -1.3)))
	await seconds(0.4)
	key(KEY_I, true)
	await seconds(0.1)
	key(KEY_I, false)
	check(player.animation.state == &"Inspect" and not main.inspection_screen.visible, "leans over the engine first")
	await until(func() -> bool: return main.inspection_screen.visible, 1.0)
	check(main.inspection_screen.visible and actions.last_trigger == &"animation", "then sees the condition of the parts")
	await tap(KEY_I)
	await seconds(1.2)
	check(player.animation.state == &"Move", "and straightens up")
	# Oil
	fluid(&"engine_oil").level = fluid(&"engine_oil").capacity * 0.5
	fluid(&"engine_oil").condition = 0.3
	var said := []
	var listen := func(text: String) -> void: said.append(text)
	service.message.connect(listen)
	var look := await _watch(service.dipstick)
	check(look.action == &"check_oil" and look.states.has(&"CheckOil") and look.completed, "checks the oil")
	check(said.size() == 1 and "low" in said[0] and "black" in said[0] and "%.1f of" % fluid(&"engine_oil").level in said[0], "and reads the real level: %s" % (said[0] if said else ""))
	check(car.model.dipstick_node.visible and player.hands._dipstick == null, "the dipstick is back in its place")
	said.clear()
	check(await reach(service.dipstick), "again")
	await hold(KEY_E, 0.6)
	check(player.hands._dipstick != null and not car.model.dipstick_node.visible, "while reading, the dipstick is in the hand")
	await seconds(0.3)
	check(said.is_empty() and player.hands._dipstick == null, "letting go early tells nothing")
	service.message.disconnect(listen)
	var can := carry(InventoryItem.Kind.FLUID, &"oil_10w40", true)
	var had := can.litres
	look = await _watch(service.fill_points[&"engine_oil"])
	check(look.action == &"pour" and look.states.has(&"Pour") and can.litres < had and fluid(&"engine_oil").fraction() > 0.99, "pours oil in (%d strokes)" % look.strokes)
	check(look.grip < 0.06, "the can stays in the hand (%.1f cm)" % (look.grip * 100.0))


func suite_actions_work() -> void:
	car.teleport(Transform3D(Basis(Vector3.UP, EAST), STRIP))
	await seconds(0.6)
	all_tools()
	var service := car.service
	car.model.panels[&"hood"].set_open(true)
	await seconds(0.7)
	# Battery: wrench, out by hand, in by hand, wrench
	part(&"battery").set_health(20)
	var seen := await _watch(service.part_points[&"battery"])
	check(seen.action == &"wrench" and seen.states.has(&"ToolUse") and part(&"battery").service_step == 1, "wrench loosens the battery")
	check(seen.strokes >= 4 and seen.swing > 0.03, "in %d strokes, the hand moves %.0f cm" % [seen.strokes, seen.swing * 100.0])
	check(seen.grip < 0.04, "the wrench lies in the hand (%.1f cm)" % (seen.grip * 100.0))
	seen = await _watch(service.part_points[&"battery"])
	check(seen.action == &"battery" and seen.states.has(&"Repair") and not part(&"battery").is_installed(), "both hands lift it out")
	carry(InventoryItem.Kind.PART, &"battery", true)
	seen = await _watch(service.part_points[&"battery"])
	check(seen.action == &"battery" and seen.grip < 0.06 and part(&"battery").service_step == 3, "the new one goes in between both hands (%.1f cm)" % (seen.grip * 100.0))
	if Settings.third_person:
		check(seen.hand < 0.55, "hands reach it (%.2f m from the middle of the battery)" % seen.hand)
	else:  # eyes stay where the player stands, so the arms can be too short
		check(seen.off < 0.8, "hands reach towards it (%d degrees off)" % rad_to_deg(seen.off))
	await _watch(service.part_points[&"battery"])
	check(part(&"battery").is_fitted() and part(&"battery").health > 99, "battery replaced")
	# Repairing
	part(&"radiator").set_health(30)
	carry(InventoryItem.Kind.CONSUMABLE, &"sealant", true)
	seen = await _watch(service.part_points[&"radiator"])
	check(seen.action == &"repair" and (seen.states.has(&"Repair") or seen.states.has(&"KneelRepair")) and part(&"radiator").health > 60, "repairs the radiator")
	# Fuel
	fluid(&"fuel").level = fluid(&"fuel").capacity - 4.0
	carry(InventoryItem.Kind.FLUID, &"fuel", true)
	seen = await _watch(service.fill_points[&"fuel"])
	check(seen.action == &"refuel" and seen.states.has(&"Pour") and fluid(&"fuel").fraction() > 0.99, "refuels")
	# Tire
	check(await reach(service.jack_points[0]), "at the jack point")
	seen = await _watch(service.jack_points[0])
	await seconds(1.1)
	check(seen.action == &"jack" and car.is_lifted(), "jacks the car up")
	seen = await _watch(service.part_points[&"tire_fl"])
	check(seen.action == &"tire_iron" and seen.states.has(&"KneelRepair") and part(&"tire_fl").service_step == 1, "kneels and loosens the wheel nuts")
	seen = await _watch(service.part_points[&"tire_fl"])
	check(seen.action == &"change_tire" and not part(&"tire_fl").is_installed(), "takes the wheel off")
	carry(InventoryItem.Kind.PART, &"tire_fl", true)
	seen = await _watch(service.part_points[&"tire_fl"])
	check(seen.action == &"change_tire" and part(&"tire_fl").service_step == 3, "puts the new one on")
	await _watch(service.part_points[&"tire_fl"])
	check(part(&"tire_fl").is_fitted(), "tire changed")
	# Kneeling without work, and working while walking
	player.inventory.hold(null)
	check(await reach(service.part_points[&"tire_fl"]), "looks at the wheel")
	player.set_crouching(true)
	await aim(service.part_points[&"tire_fl"].to_global(service.part_points[&"tire_fl"].focus))
	await seconds(0.4)
	check(player.animation.state == &"Kneel", "kneels in front of it")
	player.set_crouching(false)
	player.inventory.hold_by_id(InventoryItem.Kind.TOOL, &"tire_iron")
	await reach(service.part_points[&"tire_fl"])
	key(KEY_E, true)
	await seconds(0.3)
	var worked := player.interactor.is_working()
	await hold(KEY_S, 1.5)
	check(worked and not player.interactor.is_working() and player.animation.state != &"KneelRepair" and part(&"tire_fl").service_step == 0, "walking away stops the work")
	key(KEY_E, false)


func suite_seat() -> void:
	Settings.third_person = true
	var rig: VehicleCameraRig = car.get_node("CameraRig")
	car.teleport(Transform3D(Basis(Vector3.UP, EAST), STRIP))
	await seconds(0.5)
	player.place(car.to_global(Vector3(-1.6, 0.05, 0)), car.global_position + Vector3.UP)
	await seconds(0.3)
	key(KEY_F, true)
	await seconds(0.05)
	key(KEY_F, false)
	check(player.animation.state == &"EnterVehicle", "getting in has its own animation")
	var jump := 0.0
	var last := player.body.global_position
	var last_camera := player.camera.global_position
	var camera_jump := 0.0
	var highest := -INF
	while player.state == Player.State.MOVING_SEAT:
		await get_tree().process_frame
		jump = maxf(jump, player.body.global_position.distance_to(last))
		last = player.body.global_position
		var skull := car.to_local(player.body.bone_position(&"Head"))
		if absf(skull.x) < 0.55:  # under the roof
			highest = maxf(highest, skull.y + 0.2)
		camera_jump = maxf(camera_jump, get_viewport().get_camera_3d().global_position.distance_to(last_camera))
		last_camera = get_viewport().get_camera_3d().global_position
	check(highest > 0.0 and highest < 1.36, "the head stays under the roof (%.2f m)" % highest)
	check(jump < 0.08 and camera_jump < 0.2, "body and camera glide into place (%.1f and %.1f cm per frame)" % [jump * 100.0, camera_jump * 100.0])
	await seconds(0.8)
	check(player.state == Player.State.DRIVING and rig.mode == VehicleCameraRig.Mode.CHASE, "third person continues behind the car")
	check(player.animation.state == &"Drive" and not player.view.hides_body(), "the driver is seen at the wheel")
	var head := car.to_local(player.body.bone_position(&"Head"))
	check(absf(head.x - car.model.eye.origin.x) < 0.05 and absf(head.y + 0.11 - car.model.eye.origin.y) < 0.06, "head where the driver's eyes are %s" % head.snappedf(0.01))
	check(_wheel_gap(player.body) < 0.03, "both hands on the steering wheel (%.1f cm)" % (_wheel_gap(player.body) * 100.0))
	await tap(KEY_C)
	await tap(KEY_C)
	await seconds(0.2)
	check(rig.mode == VehicleCameraRig.Mode.COCKPIT and player.view.hides_body() and player.arms.visible, "in the cockpit only the arms are seen")
	key(KEY_A, true)
	await seconds(0.4)
	check(absf(car.model.steering_wheel.rotation.z) > 0.3 and _wheel_gap(player.arms.rig) < 0.03, "they turn the wheel (%.1f cm)" % (_wheel_gap(player.arms.rig) * 100.0))
	key(KEY_A, false)
	await tap(KEY_F)
	check(player.animation.state == &"ExitVehicle", "getting out too")
	await seconds(1.3)
	check(player.state == Player.State.ON_FOOT and player.animation.state == &"Move" and get_viewport().get_camera_3d() == player.camera, "back on foot")
	check(player.body.global_position.distance_to(player.global_position) < 0.05 and not car.model.driver_door.is_open, "body beside the car, door closed")
	# From the other side the character walks around the car
	for third: bool in [true, false]:
		Settings.third_person = third
		player.place(car.to_global(Vector3(1.6, 0.05, 0.2)), car.global_position + Vector3.UP)
		await seconds(0.3)
		await tap(KEY_F)
		var through := false
		var walked := false
		var took := 0.0
		while player.state != Player.State.DRIVING and took < 6.0:
			await get_tree().physics_frame
			took += 1.0 / 120.0
			if player.animation.state == &"Move":
				var at := car.to_local(player.body.global_position)
				through = through or (absf(at.x) < 0.8 and absf(at.z) < 1.9)
				walked = walked or player.animation.motion() != &"idle"
		check(walked and not through and took < 4.0, "%s person: walks around the car to the door (%.1f s)" % ["third" if third else "first", took])
		await tap(KEY_F)
		await seconds(1.3)
	# Right-hand drive uses the mirrored motions
	check(player.animation.motions.library.has_animation(&"enter_vehicle_right") and player.animation.motions.library.has_animation(&"exit_vehicle_right"), "mirrored motions for right-hand drive")


func _wheel_gap(rig: CharacterRig) -> float:
	var column := car.model.steering_wheel.get_parent() as Node3D
	var worst := 0.0
	for side: StringName in Humanoid.SIDES:
		var at := column.to_local(rig.palms[side].origin)
		worst = maxf(worst, Vector2(Vector2(at.x, at.y).length() - 0.178, at.z).length())
	return worst


# --- House models -----------------------------------------------------------

func suite_houses() -> void:
	var houses := get_tree().get_nodes_in_group(&"houses")
	var built := main.world.house_models
	check(built.models.size() >= 1 and houses.size() >= 8, "%d houses from %d model(s)" % [houses.size(), built.models.size()])
	var villa := built.models[0]
	check(villa.has_collision and villa.bounds.size.x > 12.0 and villa.bounds.size.x < 16.0 and villa.bounds.size.y > 6.0, "size %s" % villa.bounds.size.snappedf(0.1))
	var triangles := {}
	var lods := 0
	for mesh: MeshInstance3D in houses[0].find_children("*", "MeshInstance3D", true, false):
		var count := 0
		for i in mesh.mesh.get_surface_count():
			count += mesh.mesh.surface_get_array_index_len(i) / 3
			lods += int(not (RenderingServer.mesh_get_surface(mesh.mesh.get_rid(), i).get("lods", []) as Array).is_empty())
		triangles[mesh.name] = count
		if String(mesh.name).begins_with("Details"):
			check(mesh.visibility_range_end > 0.0, "small things are only drawn nearby")
	check(lods > 5, "simpler versions for the distance (%d); triangles %s" % [lods, triangles])
	var colors := {}
	var mirrored := {}
	for house: Node3D in houses:
		mirrored[house.global_basis.x.x > 0.0] = true
		for mesh: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
			for i in mesh.mesh.get_surface_count():
				var material := mesh.get_active_material(i) as StandardMaterial3D
				if material.resource_name == "Stucco":
					colors[material.albedo_color] = true
	check(colors.size() >= 5 and mirrored.size() == 2, "%d colours, some houses are mirrored" % colors.size())
	# Solid from every side, for each way of mirroring
	var space := player.get_world_3d().direct_space_state
	var wrong := 0
	for house: Node3D in houses:
		for data: Array in [[Vector3(-4.2, 1.5, 12), Vector3(-4.2, 1.5, 0), 5.0], [Vector3(4.2, 1.5, 12), Vector3(4.2, 1.5, 0), 4.6], [Vector3(-12, 1.5, 0), Vector3(0, 1.5, 0), -6.5], [Vector3(12, 1.5, 0), Vector3(0, 1.5, 0), 6.5], [Vector3(-0.2, 1.5, 12), Vector3(-0.2, 1.5, 0), 5.0]]:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(house.global_transform * (data[0] as Vector3), house.global_transform * (data[1] as Vector3), Layers.WORLD))
			var at: Vector3 = house.global_transform.affine_inverse() * hit.position if hit else Vector3.INF
			var reached := at.x if data[0].z == 0.0 else at.z
			if absf(reached - data[2]) > 0.3:
				wrong += 1
				if wrong < 6:
					print("    ", house.name, " ", data, " hit at ", at, " by ", hit.get("collider"))
	check(wrong == 0, "walls stand where they are seen, and the porch is open (%d rays wrong)" % wrong)
	# Nothing stands in a driveway
	var shape := BoxShape3D.new()
	var blocked := []
	for area in main.world.driveways:
		var query := PhysicsShapeQueryParameters3D.new()
		shape.size = Vector3(minf(area.size.x, 2.4), 1.2, area.size.y - 0.8)
		query.shape = shape
		query.transform.origin = Vector3(area.get_center().x, 1.0, area.get_center().y)
		query.collision_mask = Layers.WORLD
		if area.size.x > 3.0 and not space.intersect_shape(query, 1).is_empty():
			blocked.append(area.get_center().snappedf(0.1))
	check(blocked.is_empty(), "all driveways are free %s" % [blocked])
	# Walk from the sidewalk to the front door
	for facing: float in [1.0, -1.0]:
		var house: Node3D = houses.filter(func(one: Node3D) -> bool: return signf(one.global_basis.z.z) == facing)[3]
		player.place(house.global_transform * Vector3(-0.2, 0.05, 11.5), house.global_transform * Vector3(-0.2, 1.6, 0))
		await seconds(0.3)
		await hold(KEY_W, 3.2)
		var at := house.global_transform.affine_inverse() * player.global_position
		check(at.z < 5.6 and at.z > 5.0 and at.y > 0.1, "up the step to the front door %s" % at.snappedf(0.1))
	# Night
	main.world.climate.hours = 12.0
	await seconds(0.3)
	var day: float = built.glow.reduce(func(sum: float, one: StandardMaterial3D) -> float: return sum + one.emission_energy_multiplier, 0.0)
	main.world.climate.hours = 23.0
	await seconds(0.3)
	check(day == 0.0 and built.glow.size() >= 4 and built.glow.all(func(one: StandardMaterial3D) -> bool: return one.emission_energy_multiplier > 0.3), "windows are lit at night only")
	# A model that brings no collision and does not stand in its middle
	var other := HouseModels.Model.new()
	other.scene = load("res://tests/assets/variant.glb")
	other.bounds = AABB(Vector3(-1, 0, -0.5), Vector3(4, 2, 1))
	built.models = [other]
	var plain := built.build(1, Vector3(-60, 0, 300), -1.0, -1.0)
	add_child(plain)
	await seconds(0.1)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-50, 1, 300), Vector3(-60, 1, 300), Layers.WORLD))
	check(hit and absf(hit.position.x + 58.0) < 0.05, "a model without collision gets a box around its middle")


# --- Damaged saves and other guards ------------------------------------------

## A save with something in every entry.
func _full_save() -> Dictionary:
	var jobs := main.jobs
	var job := RepairJob.create(&"crash", jobs.rng)
	jobs.offers = [job, RepairJob.create(&"flat", jobs.rng), RepairJob.create(&"oil", jobs.rng)]
	jobs.accept(job)
	jobs.finished = 3
	main.market.deliver(CarCatalog.new_config(&"finch_900", Color.RED), main.world.garage.free_spot(null))
	car.set_upgrades({UpgradeCatalog.UPGRADES.keys()[0]: 2} as Dictionary[StringName, int])
	car.jack_up(1, true)
	carry(InventoryItem.Kind.PART, &"radiator", true)
	main.storage.add(InventoryItem.create(InventoryItem.Kind.PART, &"battery"))
	player.wallet.earn(5000, "Something")
	main.career.count(&"tows")
	main.career.collect(&"models_owned", &"finch_900")
	main.career.done.append(AchievementCatalog.ACHIEVEMENTS.keys()[0])
	main.save()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.path))
	# A trip on the desert road, with the other car left behind there
	data["road"] = {
		"seed": 4711.0, "active": true, "best": 900.0, "bed": 0.0, "needs": {"health": 80.0, "hunger": 60.0}, "taken": {"0": 3.0}, "player": [60.0, 4.0, 0.1],
		"wrecks": {"4": {"s": 700.0, "car": data.cars[0].duplicate(true)}}, "cars": [{"car": 1.0, "s": 80.0, "at": data.cars[0].transform.duplicate()}],
	}
	return data


## Every place in the tree as [container, key].
func _places(node: Variant, found: Array) -> Array:
	for key_name: Variant in (node.keys() if node is Dictionary else range(node.size())):
		found.append([node, key_name])
		if node[key_name] is Dictionary or node[key_name] is Array:
			_places(node[key_name], found)
	return found


## The save reduced to one entry and the way to it. SaveData.clean() judges every entry by itself, except
## that lists of plain values may need an exact length, so those stay whole. Checking a changed entry this
## way takes a few steps; checking the whole save for each of its entries takes longer with every entry added.
func _branch(node: Variant, way: Array, value: Variant) -> Variant:
	if way.is_empty():
		return value
	var inner: Variant = _branch(node[way[0]], way.slice(1), value)
	if node is Dictionary:
		return {way[0]: inner}
	if node[way[0]] is Dictionary or node[way[0]] is Array:
		return [inner]
	var list: Array = node.duplicate()
	list[way[0]] = inner
	return list


## The way to every place in the tree, as a list of keys.
func _ways(node: Variant, before: Array, found: Array) -> Array:
	for key_name: Variant in (node.keys() if node is Dictionary else range(node.size())):
		var way := before + [key_name]
		found.append(way)
		if node[key_name] is Dictionary or node[key_name] is Array:
			_ways(node[key_name], way, found)
	return found


func _store(text: String, ending := "") -> void:
	var file := FileAccess.open(SaveGame.path + ending, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func suite_broken_save() -> void:
	SaveGame.path = "user://test_save_%d.json" % OS.get_process_id()
	SaveGame.erase()
	await seconds(0.3)
	var good := _full_save()
	var dropped := PackedStringArray()
	var cleaned: Dictionary = SaveData.clean(good, SaveData.GAME, dropped)
	check(dropped.is_empty() and JSON.stringify(cleaned) == JSON.stringify(good), "a good save passes unchanged %s" % [dropped])
	var filled := {}
	for place: Array in _places(good, []):
		var value: Variant = place[0][place[1]]
		if value is Dictionary or value is Array:
			filled[place[1]] = filled.get(place[1], false) or not value.is_empty()
	check(false not in filled.values(), "the sample has something in every kind of list %s" % [filled.keys().filter(func(id: Variant) -> bool: return not filled[id])])
	# Every single entry replaced by something else must be noticed or still be of the right type
	var wrong: Array = [null, "text", -5.0, 1e300, true, [], {}, [[]], {"wear": {}}, [1.0, "a"]]
	var kinds := {}
	for way: Array in _ways(good, [], []):
		kinds["%s" % [way[-1]]] = true
		for value: Variant in wrong:
			var result: Dictionary = SaveData.clean(_branch(good, way, value), SaveData.GAME, PackedStringArray())
			SaveData.clean(result, SaveData.GAME, dropped)
	check(dropped.is_empty() and kinds.size() > 80, "whatever is wrong, the rest fits the format (%d entries)" % kinds.size())
	# Loading files with many wrong entries; a script error would fail this suite
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var text := JSON.stringify(good)
	var loaded := 0
	var roads := 0
	var odd := []
	for i in 60:
		var bad: Dictionary = JSON.parse_string(text)
		var all := _places(bad, [])
		for j in 1 + i / 2:
			var place: Array = all[rng.randi() % all.size()]
			place[0][place[1]] = wrong[rng.randi() % wrong.size()]
		# The same for whole saves with many wrong entries at once
		SaveData.clean(SaveData.clean(bad, SaveData.GAME, PackedStringArray()), SaveData.GAME, dropped)
		_store(JSON.stringify(bad))
		var data := SaveGame.read()
		if not data.is_empty():
			loaded += 1
			main.load_state(data)
			await get_tree().physics_frame
			var road := main.horizons
			roads += int(road.active)
			for one: Vehicle in main.market.cars:
				if not one.global_position.is_finite() or not is_finite(one.condition.overall_health()) or not (SaveGame.is_in_town(one.global_position) or road._away.has(one) or (road.active and absf(one.global_position.x - DesertMap.MIDDLE) < 3000.0)):
					odd.append(i)
			if not player.global_position.is_finite() or player.wallet.balance < 0 or main.market.cars.is_empty():
				odd.append(i)
			main.save()
	check(dropped.is_empty(), "what is left of 60 damaged saves fits the format %s" % [dropped.slice(0, 5)])
	check(loaded > 25 and odd.is_empty(), "%d of 60 damaged saves or their backups load %s" % [loaded, odd])
	check(roads > 5, "%d of them in the desert" % roads)
	await _broken_files(good)
	SaveGame.erase()
	SaveGame.path = ""


func _broken_files(good: Dictionary) -> void:
	SaveGame.erase()
	good.wallet.balance = 111.0
	_store(JSON.stringify(good), ".bak")
	for text: String in ["{ broken", "[]", "", '{"version": 1}', '{"version": []}', '{"version": 1, "car": []}', '{"version": 99, "car": {"model": "finch_900"}}']:
		_store(text)
		var data := SaveGame.read()
		var kept := FileAccess.get_file_as_string(SaveGame.path + SaveGame.ASIDE)
		check(not data.is_empty() and data.wallet.balance == 111.0 and kept == text and SaveGame.notice != "", "the backup replaces '%s', which is kept" % text)
	_store("{ broken")
	_store("{ too", ".bak")
	check(SaveGame.read().is_empty() and FileAccess.file_exists(SaveGame.path + ".bak" + SaveGame.ASIDE), "with both unusable a new game starts and both are kept")
	check(SaveGame.notice != "", "and the player is told")
	# Positions outside the town
	good.erase("road")
	good.car.transform = [9000.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
	good.player = [0.0, -500.0, 0.0]
	_store(JSON.stringify(good))
	main.load_state(SaveGame.read())
	await seconds(0.3)
	check(SaveGame.is_in_town(main.car.global_position) and SaveGame.is_in_town(player.global_position), "nobody starts outside the town")
	# A later format
	SaveGame.steps = [func(data: Dictionary) -> Dictionary:
		data["wallet"] = {"balance": data["cash"]}
		data.erase("cash")
		return data]
	good.erase("wallet")
	good["cash"] = 4200.0
	good.version = 1.0
	_store(JSON.stringify(good))
	var lifted := SaveGame.read()
	check(lifted.version == 2 and lifted.wallet.balance == 4200.0 and not lifted.has("cash"), "an older format is brought up to date")
	SaveGame.steps = []


func suite_guards() -> void:
	# Cars without some or all parts
	var config := CarCatalog.new_config(&"finch_900", Color.RED)
	var perfect := func(_id: StringName) -> float: return 100.0
	var full := CarMarket.estimate(config, 0.0, perfect)
	config.omitted_components = [&"engine"]
	check(CarMarket.estimate(config, 0.0, func(id: StringName) -> float: return 0.0 if id == &"engine" else 100.0) == full, "a part the model lacks does not change the value")
	config.omitted_components.assign(ComponentCatalog.PARTS.keys())
	var bare := VehicleCondition.new(config)
	check(bare.parts.is_empty() and bare.overall_health() == 100.0 and CarMarket.estimate(config, 0.0, perfect) == full, "no parts at all give sensible numbers")
	# A puncture: patched, replaced by a worse tire, still flat
	var job := RepairJob.create(&"flat", main.jobs.rng)
	var state := VehicleCondition.new(job.configure(main.jobs.rng))
	var tire := state.part(job.punctured)
	tire.fault = VehicleComponent.PUNCTURED
	job.remember_start(state)
	check(tire.health < RepairJob.EXCELLENT and job.bonus(state) == 0, "no bonus for a flat tire")
	tire.fault = &""
	check(job.open_points(state).is_empty() and job.bonus(state) == roundi(job.labour * RepairJob.BONUS), "a patched puncture earns the bonus")
	check(job.refund(state) > 0, "but the advance for the new tire goes back")
	tire.service_step = 1
	check(job.bonus(state) == 0, "not while the wheel is loose")
	tire.service_step = 0
	tire.set_health(12)
	check(job.bonus(state) == 0, "nor for a worse tire")
	tire.set_health(100)
	check(job.bonus(state) > 0 and job.refund(state) == 0, "a new tire earns it too")
	# Planting ends even where nothing can grow
	var paved := SurfaceMap.new(World.HALF)
	paved.stamp_rect(Vector2.ZERO, Vector2.ONE * World.HALF * 2.0, SurfaceMap.Kind.ASPHALT)
	var begin := Time.get_ticks_msec()
	var desert := Greenery.new()
	desert.surfaces = paved
	add_child(desert)
	check(desert.find_children("*", "MultiMeshInstance3D", true, false).is_empty(), "planting gives up without grass (%d ms)" % (Time.get_ticks_msec() - begin))
	desert.queue_free()
	var conifers := 0
	for body: StaticBody3D in main.world.find_children("*", "StaticBody3D", true, false):
		if body.get_parent() is Greenery:
			conifers += body.get_child_count()
	check(conifers == Greenery.TREES, "the town has all its %d conifers" % conifers)
	await _camera_guards()
	# Graphics levels
	var amounts := []
	for level in 3:
		Settings.graphics = level
		Settings.commit()
		var drops: GPUParticles3D = main.world.climate.find_children("*", "GPUParticles3D", true, false)[0]
		amounts.append(drops.amount)
	check(amounts[0] < amounts[1] and amounts[1] < amounts[2], "graphics levels change the rain %s" % [amounts])
	check(main.pause_menu.find_children("*", "OptionButton", true, false).size() == 1, "and can be chosen in the menu")


func _camera_guards() -> void:
	var rig: VehicleCameraRig = car.get_node("CameraRig")
	car.teleport(Transform3D(Basis.IDENTITY, Vector3(-100, 0.02, 1)))
	await seconds(0.4)
	player.enter_vehicle(car)
	await until(func() -> bool: return player.state == Player.State.DRIVING, 8.0)
	rig.mode = VehicleCameraRig.Mode.CHASE
	await seconds(1.5)
	var focus := car.global_position + Vector3.UP * 1.15
	var free := rig.camera.global_position.distance_to(focus)
	check(absf(free - VehicleCameraRig.CHASE_DISTANCE) < 0.1, "the car itself does not push the camera (%.1f m)" % free)
	var truck := AnimatableBody3D.new()
	truck.collision_layer = Layers.VEHICLE
	truck.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(2.4, 3.5, 6)
	truck.add_child(shape)
	add_child(truck)
	truck.global_position = car.global_transform * Vector3(0, 1.75, 6.2)
	truck.reset_physics_interpolation()
	await seconds(0.3)
	var near := rig.camera.global_position.distance_to(focus)
	check(near < 3.4 and near > 2.0, "a truck behind keeps the camera out of its body (%.1f m)" % near)
	truck.queue_free()
	await seconds(0.1)
	var soon := rig.camera.global_position.distance_to(focus)
	await seconds(1.5)
	var later := rig.camera.global_position.distance_to(focus)
	check(soon < free - 0.5 and later > free - 0.1, "and it glides back afterwards (%.1f, then %.1f m)" % [soon, later])


# --- Gamepad and changed controls -------------------------------------------

## Real events arrive between the physics steps; the engine tells new presses by that.
func pad(button: JoyButton, down: bool) -> void:
	await get_tree().process_frame
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	event.pressure = 1.0 if down else 0.0
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func press(button: JoyButton) -> void:
	await pad(button, true)
	await seconds(0.06)
	await pad(button, false)
	await seconds(0.06)


func stick(axis: JoyAxis, value: float) -> void:
	await get_tree().process_frame
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func to_board() -> void:
	var board := main.world.garage.job_board
	player.place(main.world.garage.to_global(Vector3(-3.5, 0.05, -2.9)), board.to_global(board.focus))
	await seconds(0.3)


func suite_gamepad() -> void:
	# On foot
	player.place(Vector3(-100, 0.05, 6), Vector3(-90, 1.6, 6))
	await seconds(0.3)
	check(not GameInput.pad_active and "WASD walk" in main.hud._help.text and "Mouse wheel switch item" in main.hud._help.text, "keys are shown first")
	var start := player.global_position
	await stick(JOY_AXIS_LEFT_Y, -1.0)
	await seconds(1.0)
	var fast := player.ground_speed()
	check(player.global_position.x > start.x + 1.0 and absf(player.global_position.z - start.z) < 0.1, "the left stick walks")
	check(GameInput.pad_active and "Left stick walk" in main.hud._help.text and "LB/RB switch item" in main.hud._help.text \
			and "D-pad up inspect" in main.hud._help.text and "D-pad down career" in main.hud._help.text, "now the buttons are shown")
	await stick(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await seconds(0.8)
	check(player.ground_speed() > fast * 1.4, "RT sprints (%.1f instead of %.1f m/s)" % [player.ground_speed(), fast])
	await stick(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await stick(JOY_AXIS_LEFT_Y, -0.6)
	await seconds(0.8)
	check(player.ground_speed() < fast * 0.75 and player.ground_speed() > fast * 0.3, "half way is slower (%.1f m/s)" % player.ground_speed())
	await stick(JOY_AXIS_LEFT_Y, 0.0)
	var yaw := player.view.yaw
	await stick(JOY_AXIS_RIGHT_X, 1.0)
	await seconds(0.5)
	await stick(JOY_AXIS_RIGHT_X, 0.0)
	var turned := yaw - player.view.yaw
	check(turned > 1.0 and turned < 2.0, "the right stick turns the view to the right (%.2f)" % turned)
	await stick(JOY_AXIS_RIGHT_Y, -1.0)
	await seconds(0.2)
	var up := player.view.pitch
	Settings.invert_stick = true
	await seconds(0.4)
	check(up > 0.2 and player.view.pitch < up - 0.2, "up is up, or down when reversed")
	Settings.invert_stick = false
	await stick(JOY_AXIS_RIGHT_Y, 0.0)
	await seconds(0.2)
	var still := player.view.yaw
	await stick(JOY_AXIS_RIGHT_X, 0.1)
	await seconds(0.3)
	check(player.view.yaw == still, "a stick that does not rest exactly in the middle turns nothing")
	await stick(JOY_AXIS_RIGHT_X, 0.0)
	await press(JOY_BUTTON_B)
	check(player.crouching, "B crouches")
	await press(JOY_BUTTON_B)
	await pad(JOY_BUTTON_A, true)
	await seconds(0.15)
	check(not player.crouching and player.velocity.y > 0.5, "A jumps")
	await pad(JOY_BUTTON_A, false)
	all_tools()
	player.inventory.hold(null)
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	check(player.inventory.held == player.inventory.items[0], "RB takes the next item")
	await press(JOY_BUTTON_LEFT_SHOULDER)
	check(player.inventory.held == null, "LB the one before")
	await press(JOY_BUTTON_RIGHT_STICK)
	check(Settings.third_person, "RS switches to third person")
	await press(JOY_BUTTON_RIGHT_STICK)
	# Mouse and keyboard take over again
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(12, 0)
	Input.parse_input_event(mouse)
	await seconds(0.1)
	check(not GameInput.pad_active and "WASD" in main.hud._help.text, "moving the mouse brings the keys back")
	# In the car
	car.teleport(Transform3D(Basis(Vector3.UP, EAST), STRIP))
	await seconds(0.4)
	player.place(car.global_transform * Vector3(-1.6, 0.05, 0.2), car.global_position + Vector3.UP)
	await seconds(0.3)
	await stick(JOY_AXIS_RIGHT_X, 0.5)
	await stick(JOY_AXIS_RIGHT_X, 0.0)
	await seconds(0.1)
	check("Press Y to drive" in main.hud.prompt_text, "the hint names Y")
	await press(JOY_BUTTON_Y)
	await until(func() -> bool: return player.state == Player.State.DRIVING, 8.0)
	await seconds(0.1)
	check(player.state == Player.State.DRIVING and "Press X to start" in main.hud.prompt_text, "Y gets in")
	await press(JOY_BUTTON_X)
	await until(func() -> bool: return car.engine.is_running(), 4.0)
	check(car.engine.is_running(), "X starts the engine")
	await stick(JOY_AXIS_TRIGGER_RIGHT, 0.55)
	await seconds(1.5)
	check(absf(car.throttle - 0.5) < 0.03, "half the trigger is half the gas (%.2f)" % car.throttle)
	await stick(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await seconds(2.0)
	check(car.throttle > 0.99 and kmh() > 15.0, "the whole trigger drives off (%.0f km/h)" % kmh())
	await stick(JOY_AXIS_LEFT_X, 0.4)
	await seconds(0.1)
	var gentle := car.steer
	await stick(JOY_AXIS_LEFT_X, 0.0)
	check(gentle < -0.2 and gentle > -0.3, "a little stick steers a little (%.2f)" % gentle)
	var rig: VehicleCameraRig = car.get_node("CameraRig")
	await stick(JOY_AXIS_RIGHT_X, -1.0)
	await seconds(0.4)
	var aside := rig._look.x
	await stick(JOY_AXIS_RIGHT_X, 0.0)
	await seconds(1.6)
	check(aside > 0.5 and absf(rig._look.x) < 0.05, "looking aside in the car, and ahead again")
	await stick(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await stick(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await until(func() -> bool: return kmh() < 1.0, 6.0)
	check(kmh() < 1.0 and car.brake > 0.9, "LT brakes")
	await stick(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await press(JOY_BUTTON_DPAD_UP)
	check(car.headlights, "the D-pad switches the lights")
	# An action for one press on a trigger, which sends many events
	GameInput.assign("headlights", GameInput.Slot.PAD, "axis:4+")
	for value: float in [0.3, 0.5, 0.7, 0.9, 1.0, 0.8]:
		await stick(JOY_AXIS_TRIGGER_LEFT, value)
		await seconds(0.03)
	check(not car.headlights, "a pulled trigger counts once")
	await stick(JOY_AXIS_TRIGGER_LEFT, 0.0)
	GameInput.reset()
	await seconds(0.3)
	await press(JOY_BUTTON_Y)
	await until(func() -> bool: return player.state == Player.State.ON_FOOT, 8.0)
	check(player.state == Player.State.ON_FOOT, "Y gets out")
	# Work: hold X at a part
	await to_board()
	check("Press X to" in main.hud.prompt_text, "the board names X")
	await press(JOY_BUTTON_X)
	check(main.job_screen.visible, "X uses it")


func focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func suite_pad_menus() -> void:
	all_tools()
	player.place(Vector3(-100, 0.05, 6), Vector3(-90, 1.6, 6))
	await seconds(0.3)
	# A list that is rebuilt by every press
	await press(JOY_BUTTON_BACK)
	await seconds(0.1)
	check(main.inventory_screen.visible and focus() is Button and focus().text == "Empty hands", "Back opens the inventory with the first entry chosen")
	await press(JOY_BUTTON_DPAD_DOWN)
	await press(JOY_BUTTON_DPAD_DOWN)
	check(focus().text == player.inventory.items[1].label(), "the D-pad goes down the list")
	await press(JOY_BUTTON_A)
	await seconds(0.1)
	check(player.inventory.held == player.inventory.items[1] and focus() and focus().text == player.inventory.held.label(), "A takes the item and stays there")
	var before := focus()
	await stick(JOY_AXIS_LEFT_Y, 0.6)
	await stick(JOY_AXIS_LEFT_Y, 0.8)
	await stick(JOY_AXIS_LEFT_Y, 1.0)
	await seconds(0.05)
	await stick(JOY_AXIS_LEFT_Y, 0.0)
	await seconds(0.05)
	check(focus() != before and focus().text == player.inventory.items[2].label(), "the stick goes one further")
	for i in 14:
		await press(JOY_BUTTON_DPAD_DOWN)
	var list: ScrollContainer = main.inventory_screen._left.get_parent()
	check(list.get_global_rect().grow(2).encloses(focus().get_global_rect()), "the list follows")
	await press(JOY_BUTTON_B)
	await seconds(0.1)
	check(not main.inventory_screen.visible and not get_tree().paused and not player.crouching, "B closes it and does nothing else")
	# Tabs, buying, disabled buttons
	player.wallet.balance = 5000000
	main.shop_screen.show_shop()
	await seconds(0.1)
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	check(main.shop_screen.tab == 2, "RB opens the next tab")
	await press(JOY_BUTTON_LEFT_SHOULDER)
	await press(JOY_BUTTON_LEFT_SHOULDER)
	await press(JOY_BUTTON_LEFT_SHOULDER)
	check(main.shop_screen.tab == 4, "LB goes back, round the end")
	await seconds(0.1)
	var had := player.inventory.items.size()
	await press(JOY_BUTTON_DPAD_DOWN)
	check(focus() is Button and focus().text.begins_with("Buy"), "down leads from the tabs to the goods: '%s'" % (focus().text if focus() is Button else ""))
	await press(JOY_BUTTON_A)
	await press(JOY_BUTTON_A)
	check(player.inventory.items.size() == had + 2, "A buys, twice in a row")
	await press(JOY_BUTTON_B)
	# The stick scrolls text next to the list
	main.inspection_screen.show_car(car)
	main.inspection_screen.select_tab(1)
	main.inspection_screen.select(&"engine")
	await seconds(0.1)
	var detail: ScrollContainer = main.inspection_screen._detail.get_parent()
	await stick(JOY_AXIS_RIGHT_Y, 1.0)
	await seconds(0.4)
	await stick(JOY_AXIS_RIGHT_Y, 0.0)
	check(detail.scroll_vertical > 20 or detail.get_v_scroll_bar().max_value <= detail.size.y + 1.0, "the right stick scrolls the details (%d of %d)" % [detail.scroll_vertical, detail.get_v_scroll_bar().max_value - detail.size.y])
	await press(JOY_BUTTON_B)
	# Every screen gives the focus to something
	var lost := []
	for data: Array in [[main.job_screen, main.job_screen.show_board], [main.dealer_screen, main.dealer_screen.show_dealer], [main.career_screen, main.career_screen.show_career],
			[main.upgrade_screen, main.upgrade_screen.show_car.bind(car)], [main.inventory_screen, main.inventory_screen.show_storage]]:
		data[1].call()
		await seconds(0.1)
		if focus() == null or not data[0].is_ancestor_of(focus()):
			lost.append(data[0].name)
		await press(JOY_BUTTON_B)
		if data[0].visible:
			lost.append("%s stays" % data[0].name)
	check(lost.is_empty(), "all other screens can be used and closed %s" % [lost])
	# Pause menu, its slider and its question
	await press(JOY_BUTTON_START)
	await seconds(0.1)
	check(main.pause_menu.visible and focus() is Button and focus().text == "Resume", "Start opens the menu")
	for i in 30:
		if focus() is HSlider and focus().max_value == 1.0:
			break
		await press(JOY_BUTTON_DPAD_DOWN)
	focus().value = 0.5
	await press(JOY_BUTTON_DPAD_LEFT)
	check(absf(Settings.master_volume - 0.45) < 0.001, "left turns the volume down")
	for i in 30:
		if focus() is OptionButton:
			break
		await press(JOY_BUTTON_DPAD_DOWN)
	var choice: OptionButton = focus()
	choice.selected = 2
	await press(JOY_BUTTON_A)
	await seconds(0.1)
	check(choice.get_popup().visible, "A opens the list of graphics levels")
	await press(JOY_BUTTON_B)
	await seconds(0.1)
	check(not choice.get_popup().visible and main.pause_menu.visible and choice.selected == 2, "B closes only the list")
	await press(JOY_BUTTON_A)
	await seconds(0.1)
	await press(JOY_BUTTON_DPAD_UP)
	await press(JOY_BUTTON_A)
	await seconds(0.1)
	check(Settings.graphics == 1 and choice.selected == 1, "up and A choose the level above")
	for i in 30:
		if focus() is Button and focus().text == "Start over":
			break
		await press(JOY_BUTTON_DPAD_DOWN)
	await press(JOY_BUTTON_A)
	await seconds(0.1)
	var question: ConfirmationDialog = main.pause_menu.find_children("*", "ConfirmationDialog", true, false)[0]
	check(question.visible, "A asks before starting over")
	await press(JOY_BUTTON_B)
	await seconds(0.1)
	check(not question.visible and main.pause_menu.visible, "B says no and stays in the menu")
	await press(JOY_BUTTON_B)
	check(not main.pause_menu.visible and not get_tree().paused, "B leaves the menu")
	GameInput._pad = 0
	Input.joy_connection_changed.emit(0, false)
	await seconds(0.1)
	check(main.pause_menu.visible and not GameInput.pad_active, "a gamepad that goes away pauses the game")
	main.pause_menu.set_paused(false)


## Opens the main menu in place of the game. "Continue" and "New game" fill `entered` instead of changing the scene.
func _open_menu(entered: Array) -> MainMenu:
	var menu: MainMenu = load("res://scenes/main_menu.tscn").instantiate()
	menu.enter_game = func() -> void: entered.append(FileAccess.file_exists(SaveGame.path))
	add_child(menu)
	await seconds(0.1)
	return menu


func _close_menu(menu: MainMenu) -> void:
	menu.queue_free()
	await seconds(0.1)


func suite_main_menu() -> void:
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/main_menu.tscn", "the game opens on the main menu")
	SaveGame.path = "user://test_save_%d.json" % OS.get_process_id()
	SaveGame.erase()
	player.wallet.balance = 123400
	main.market.deliver(CarCatalog.new_config(&"finch_900", Color.RED), main.world.garage.free_spot(null))
	part(&"radiator").set_health(10)
	main.save()
	var good := FileAccess.get_file_as_string(SaveGame.path)
	main.queue_free()
	await seconds(0.3)
	SaveGame.erase()
	# Nothing saved
	var entered := []
	var menu := await _open_menu(entered)
	check(menu.front.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not get_tree().paused, "the menu is shown with the mouse free")
	check(menu.continue_button.disabled and menu.garage_button.disabled and not menu.new_button.disabled, "without a save only a new game is possible")
	menu.new_button.pressed.emit()
	await seconds(0.1)
	check(entered == [false] and not menu.question.visible, "and it starts without a question")
	await _close_menu(menu)
	# A good save
	_store(good)
	entered.clear()
	menu = await _open_menu(entered)
	check(not menu.continue_button.disabled and not menu.garage_button.disabled, "with a save all can be chosen")
	menu.garage_button.pressed.emit()
	await seconds(0.1)
	var words := "\n".join(menu.garage.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text))
	check(menu.garage.visible and not menu.front.visible and "Marlin 1300" in words and "Finch 900" in words and "$1,234.00" in words and "2 cars" in words, "the garage shows the cars and the money")
	check("Needs work: Radiator" in words and "Nothing needs work" in words, "and what is worn")
	await tap(KEY_ESCAPE)
	check(not menu.garage.visible and menu.front.visible and not get_tree().paused and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Esc leads back to the menu")
	menu.new_button.pressed.emit()
	await seconds(0.1)
	check(menu.question.visible and entered.is_empty(), "a new game asks first")
	check(menu.question.gui_get_focus_owner() == menu.question.get_cancel_button(), "with Cancel chosen")
	menu.question.get_cancel_button().pressed.emit()
	await seconds(0.1)
	check(not menu.question.visible and entered.is_empty() and FileAccess.get_file_as_string(SaveGame.path) == good, "no keeps the save as it was")
	# By gamepad
	await press(JOY_BUTTON_DPAD_DOWN)
	await seconds(0.1)
	check(focus() == menu.continue_button, "the gamepad starts at Continue")
	await press(JOY_BUTTON_DPAD_DOWN)
	await press(JOY_BUTTON_DPAD_DOWN)
	await press(JOY_BUTTON_A)
	await seconds(0.1)
	check(menu.garage.visible and focus() != null and menu.garage.is_ancestor_of(focus()), "A opens the garage")
	await press(JOY_BUTTON_B)
	await seconds(0.1)
	check(menu.front.visible and focus() == menu.garage_button, "B goes back to where it was")
	await press(JOY_BUTTON_DPAD_UP)
	await press(JOY_BUTTON_A)
	await seconds(0.1)
	await press(JOY_BUTTON_A)
	await seconds(0.1)
	check(not menu.question.visible and entered.is_empty() and FileAccess.get_file_as_string(SaveGame.path) == good, "A twice on New game deletes nothing")
	menu.continue_button.pressed.emit()
	await seconds(0.1)
	check(entered == [true] and not menu.front.visible and FileAccess.get_file_as_string(SaveGame.path) == good, "Continue enters the game with the save untouched")
	await _close_menu(menu)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await seconds(0.5)
	check(main.player.wallet.balance == 123400 and main.market.cars.size() == 2, "which loads it")
	check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless", "and takes the mouse")
	main.queue_free()
	await seconds(0.3)
	# Yes to the question
	_store(good)
	entered.clear()
	menu = await _open_menu(entered)
	menu.new_button.pressed.emit()
	menu.question.get_ok_button().pressed.emit()
	await seconds(0.1)
	check(entered == [false] and SaveGame.read().is_empty(), "yes removes the save and starts")
	await _close_menu(menu)
	# Damaged files
	_store("{ broken")
	_store(good, ".bak")
	entered.clear()
	menu = await _open_menu(entered)
	words = "\n".join(menu.front.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text))
	check(not menu.continue_button.disabled and "The one before it was loaded" in words, "the backup can be continued, and the player is told")
	await _close_menu(menu)
	SaveGame.erase()
	_store("{ broken")
	menu = await _open_menu(entered)
	check(menu.continue_button.disabled and menu.garage_button.disabled, "a save that cannot be used is not offered")
	menu.new_button.pressed.emit()
	await seconds(0.1)
	check(entered.size() == 1 and FileAccess.get_file_as_string(SaveGame.path + SaveGame.ASIDE) == "{ broken", "and a new game keeps the damaged file")
	await _close_menu(menu)
	SaveGame.erase()
	SaveGame.path = ""


## Actions that share a key although they are read at the same time, and actions without one.
func _clashes() -> Array:
	var found := []
	for slot in 2:
		var names := GameInput.ACTIONS.keys()
		for i in names.size():
			var text: String = GameInput.bindings[names[i]][slot]
			if text == "" and GameInput.default_of(names[i], slot) != "":
				found.append(names[i])
			for j in i:
				if text != "" and text == GameInput.bindings[names[j]][slot] and GameInput.ACTIONS[names[i]][0] & GameInput.ACTIONS[names[j]][0]:
					found.append("%s = %s" % [names[i], names[j]])
	return found


func suite_controls() -> void:
	check(_clashes().is_empty(), "the defaults do not clash %s" % [_clashes()])
	var screen := main.pause_menu.controls
	await to_board()
	await tap(KEY_ESCAPE)
	main.pause_menu.show_controls()
	await seconds(0.1)
	check(screen.visible and not main.pause_menu.visible and get_tree().paused, "the menu leads to the controls")
	check(screen._buttons.size() == GameInput.ACTIONS.size() and screen._buttons["interact"][0].text == "E" and screen._buttons["interact"][1].text == "X", "every action is listed")
	screen._buttons["interact"][0].pressed.emit()
	check(screen._buttons["interact"][0].text == "Press now ...", "it waits for a key")
	await tap(KEY_G)
	check(GameInput.bindings["interact"][0] == "key:%d" % KEY_G and screen._buttons["interact"][0].text == "G", "G is taken")
	screen.wait_for("interact", GameInput.Slot.KEYBOARD)
	await tap(KEY_ESCAPE)
	check(screen.visible and GameInput.bindings["interact"][0] == "key:%d" % KEY_G, "Esc cancels and changes nothing")
	check(screen._buttons["pause"][0].disabled, "the menu key is fixed")
	await tap(KEY_ESCAPE)
	check(not screen.visible and main.pause_menu.visible and get_tree().paused, "Esc goes back to the menu")
	main.pause_menu.show_credits()
	var credits := main.pause_menu.credits
	var words := credits.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	var all_words := "\n".join(words)
	check(credits.visible and CreditsScreen.CARS.size() == 12 and "Daniel Zhabotinsky" in all_words and "CC BY 4.0" in all_words
			and CreditsScreen.CARS.all(func(entry: Array) -> bool: return entry[0] in all_words and entry[1] in all_words), "the credits name the maker of the cars and all twelve models")
	await tap(KEY_ESCAPE)
	check(not credits.visible and main.pause_menu.visible, "and lead back to the menu")
	await tap(KEY_ESCAPE)
	check(not get_tree().paused, "and on to the game")
	await seconds(0.1)
	check("Press G to" in main.hud.prompt_text and "G interact" in main.hud._help.text, "the hints name G")
	await tap(KEY_E)
	check(not main.job_screen.visible, "E does nothing on foot any more")
	await tap(KEY_G)
	check(main.job_screen.visible, "G does")
	await tap(KEY_ESCAPE)
	check(GameInput.bindings["ignition"][0] == "key:%d" % KEY_E, "in the car E is still the ignition")
	# Swaps, also through several actions
	var others := GameInput.assign("interact", GameInput.Slot.KEYBOARD, "key:%d" % KEY_F)
	check(others == ["use_vehicle"] and GameInput.bindings["use_vehicle"][0] == "key:%d" % KEY_G and _clashes().is_empty(), "a key in use is swapped")
	GameInput.reset()
	others = GameInput.assign("interact", GameInput.Slot.KEYBOARD, "key:%d" % KEY_F)
	check("ignition" in others and GameInput.bindings["ignition"][0] == "key:%d" % KEY_F and _clashes().is_empty(), "the swap goes on where the old key is taken in the car")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var bad := []
	for i in 400:
		var slot := rng.randi() % 2
		var names := GameInput.ACTIONS.keys()
		var text: String = GameInput.bindings[names[rng.randi() % names.size()]][slot] if i % 3 else ("key:%d" % rng.randi_range(KEY_A, KEY_Z) if slot == 0 else "button:%d" % rng.randi_range(0, 16))
		if text == "":
			continue
		GameInput.assign(names[rng.randi() % names.size()], slot, text)
		bad.append_array(_clashes().filter(func(one: String) -> bool: return " = " in one))
	check(bad.is_empty() and GameInput.bindings["pause"] == ["key:%d" % KEY_ESCAPE, "button:6"], "400 random changes never clash %s" % [bad.slice(0, 3)])
	GameInput.reset()
	# Mouse button and wheel
	main.pause_menu.set_paused(true)
	main.pause_menu.show_controls()
	screen.wait_for("inventory", GameInput.Slot.KEYBOARD)
	_click(MOUSE_BUTTON_MIDDLE)
	check(GameInput.bindings["inventory"][0] == "mouse:3", "mouse buttons can be used")
	# Gamepad: a trigger, a stick, and no keys
	screen.wait_for("horn", GameInput.Slot.PAD)
	await tap(KEY_K)
	check(screen._waiting == "horn", "a key does not fit the gamepad column")
	await stick(JOY_AXIS_TRIGGER_LEFT, 0.3)
	check(screen._waiting == "horn", "a light touch is not enough")
	await stick(JOY_AXIS_TRIGGER_LEFT, 0.9)
	check(GameInput.bindings["horn"][1] == "axis:4+" and GameInput.bindings["brake"][1] == "button:7", "a trigger is taken and swapped")
	await stick(JOY_AXIS_TRIGGER_LEFT, 0.0)
	screen.wait_for("camera", GameInput.Slot.PAD)
	await press(JOY_BUTTON_START)
	check(screen.visible and screen._waiting == "" and GameInput.bindings["camera"][1] == "button:8", "Start cancels")
	await _all_by_pad(screen)
	screen.close()
	main.pause_menu.set_paused(false)
	await seconds(0.1)
	_click(MOUSE_BUTTON_MIDDLE)
	await seconds(0.1)
	check(main.inventory_screen.visible, "the middle button opens the inventory")
	_click(MOUSE_BUTTON_MIDDLE)
	check(main.inventory_screen.visible, "clicks in a screen do not close it")
	main.inventory_screen.close()
	_store_bindings()


func _click(button: MouseButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = down
		event.position = Vector2(3, 3)
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func _all_by_pad(screen: ControlsScreen) -> void:
	await press(JOY_BUTTON_DPAD_DOWN)
	await seconds(0.1)
	screen._buttons["jump"][1].grab_focus()
	await press(JOY_BUTTON_A)
	check(screen._waiting == "jump", "A chooses an entry")
	await stick(JOY_AXIS_RIGHT_Y, 0.9)
	await seconds(0.05)
	check(GameInput.bindings["jump"][1] == "axis:3+" and focus() == screen._buttons["jump"][1], "the stick is taken and does not move on")
	await stick(JOY_AXIS_RIGHT_Y, 0.0)
	await seconds(0.05)
	check(screen._held_axis == -1, "until it is let go")


func _store_bindings() -> void:
	var own := Settings.path
	Settings.path = "user://test_settings_%d.cfg" % OS.get_process_id()
	Settings.persist = true
	Settings.stick_speed = 1.5
	Settings.commit()
	var kept := GameInput.bindings.duplicate(true)
	GameInput.reset()
	Settings.stick_speed = 1.0
	check(GameInput.bindings != kept and GameInput.to_dict().is_empty(), "the defaults are back")
	Settings.read()
	check(GameInput.bindings == kept and Settings.stick_speed == 1.5, "the changes are restored from the file")
	GameInput.reset()
	var file := ConfigFile.new()
	file.set_value("input", "bindings", {"jump": ["key:74", "button:0"], "horn": 5, "brake": [1, 2], "nonsense": ["key:65", ""], "camera": ["key:abc", "mouse:2"],
			"pause": ["key:65", "button:1"], "crouch": ["key:%d" % KEY_ESCAPE, "axis:9+"], "wash": ["key:86"], 7: []})
	file.set_value("input", "stick_speed", "fast")
	file.save(Settings.path)
	Settings.read()
	check(GameInput.to_dict() == {"jump": ["key:74", "button:0"]} and Settings.stick_speed == 1.5, "wrong entries in the file are ignored")
	DirAccess.remove_absolute(Settings.path)
	Settings.path = own
	Settings.persist = false
	GameInput.reset()


# --- The desert road --------------------------------------------------------

## Behind the black screen everything has been moved.
func _travelled() -> void:
	await until(func() -> bool: return main.horizons.busy, 1.0)
	await until(func() -> bool: return not main.horizons.busy, 8.0)
	await seconds(0.3)


func _place_of(kind: StringName, from := 0) -> DesertMap.Place:
	for i in range(from, from + 200):
		if main.horizons.map.place(i).kind == kind:
			return main.horizons.map.place(i)
	return null


func _visit(kind: StringName, from := 0) -> RoadPlace:
	var spot := _place_of(kind, from)
	main.horizons.go_to(spot.s)
	player.place(main.horizons.at(spot.s, spot.side * 7.0, 0.2), main.horizons.at(spot.s, spot.side * 20.0, 1.5))
	await seconds(0.5)
	return main.horizons.places.get(spot.index)


func suite_road_trip() -> void:
	var road := main.horizons
	check(not road.active and not road.visible, "the desert is not there while one is in the city")
	var space := car.get_world_3d().direct_space_state
	var probe := BoxShape3D.new()
	probe.size = Vector3(6, 1.5, 4)
	var blocked := 0
	for z in range(214, 402, 3):
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = probe
		query.transform.origin = Vector3(World.AVENUE_X, 1.3, z)
		query.collision_mask = Layers.WORLD
		blocked += int(not space.intersect_shape(query, 1).is_empty())
	check(blocked == 0, "the way to the tunnel is clear (%d)" % blocked)
	await drive_from(Vector3(World.AVENUE_X - 1.9, 0.02, 340), PI)
	car.gearbox.select(1)
	key(KEY_W, true)
	var entered := await until(func() -> bool: return road.active, 20.0)
	key(KEY_W, false)
	await _travelled()
	check(entered > 0.0 and road.active, "one drives through the tunnel")
	check(player.state == Player.State.DRIVING and player.vehicle == car and car.engine.is_running(), "and goes on driving")
	check(absf(road.along(car.global_position) - 15.0) < 25.0 and car.global_position.x > 3900, "at the beginning of the road (%.0f m)" % road.distance())
	check(not main.world.garage.is_visible_in_tree() and not main.traffic.can_process(), "the city sleeps")
	check(road.chunks.size() >= 6 and road.places.has(0), "%d pieces of land, %d places" % [road.chunks.size(), road.places.size()])
	# Along the road, over the place where the land is moved
	car.carry_over(Transform3D(Basis(Vector3.UP, road.map.heading(3300.0)), road.at(3300.0, 1.9, 0.1)), 20.0)
	road.go_to(3300.0)
	car = main.car
	car.carry_over(Transform3D(Basis(Vector3.UP, road.map.heading(3300.0)), road.at(3300.0, 1.9, 0.1)), 20.0)
	var steps := 0
	var worst := 0.0
	var was := road.along(car.global_position)
	for i in 1200:
		var s := road.along(car.global_position)
		var goal := road.map.road_x(s + 18.0) + 1.9 + DesertMap.MIDDLE
		car.steer = clampf(((car.global_position.x - goal) / 18.0 - (-car.rotation.y * -1.0)) * 2.0, -1.0, 1.0)
		car.linear_velocity = -car.global_basis.z * 22.0 + Vector3.UP * car.linear_velocity.y
		car.global_basis = Basis(Vector3.UP, road.map.heading(s))
		car.global_position.x = road.map.road_x(s) + DesertMap.MIDDLE + 1.9
		await get_tree().physics_frame
		var now := road.along(car.global_position)
		worst = maxf(worst, absf(now - was))
		was = now
		steps += int(road.surface.shift > 0.0)
	check(steps > 0 and worst < 1.0, "the land moves back under the car without a jump (%.2f m)" % worst)
	check(absf(car.global_position.z) < 3700.0 and road.along(car.global_position) > 3450.0, "now at %.0f m, z %.0f" % [road.distance(), car.global_position.z])
	check(road.surface.kind_at(road.at(3600.0)) == SurfaceMap.Kind.ASPHALT and road.surface.kind_at(road.at(3600.0, 9.0)) == SurfaceMap.Kind.GRAVEL, "asphalt on the road, sand beside it")
	# All places can be built
	player.vehicle_actions.throw_out()
	for kind: StringName in DesertMap.KINDS:
		var place := await _visit(kind)
		check(place != null and place.spot.kind == kind and player.is_on_floor(), "%s at %.1f km, %d uses" % [road.name_of(kind), road.distance() / 1000.0, place.find_children("*", "Interactable", true, false).size() if place else 0])


func suite_road_life() -> void:
	var road := main.horizons
	road.enter(null)
	await seconds(0.5)
	check(road.active and player.is_on_floor(), "one can also walk through")
	check(main.hud._road.visible, "the needs are shown")
	road.needs.values[&"thirst"] = 40.0
	var bottle := carry(InventoryItem.Kind.SUPPLY, &"water_bottle", true)
	road.actions.use_item()
	check(road.needs.values[&"thirst"] > 80.0 and bottle not in player.inventory.items, "drinking a bottle helps")
	await seconds(0.8)
	var can := carry(InventoryItem.Kind.FLUID, &"water", true)
	can.litres = 1.0
	road.needs.values[&"bladder"] = 80.0
	road.actions.relieve()
	check(road.needs.values[&"bladder"] == 0.0 and can.litres > 1.2 and can.damage > 0.0, "relieved into the canister (%s)" % can.label())
	road.needs.values[&"thirst"] = 40.0
	road.actions.use_item()
	check(road.needs.values[&"thirst"] <= 40.0, "which nobody wants to drink")
	# Zombie, bat and pistol
	var place := await _visit(&"garage")
	await seconds(1.0)
	var zombie := road.zombies[0]
	zombie.appear(place, Vector3(0, 0, 12))
	player.place(place.to_global(Vector3(0, 0.1, 17)), place.to_global(Vector3(0, 1.6, 12)))
	carry(InventoryItem.Kind.SUPPLY, &"baseball_bat", true)
	check(await until(func() -> bool: return zombie.state == RoadZombie.State.CHASE, 2.0) >= 0.0, "it has seen the player")
	check(await until(func() -> bool: return road.needs.values[&"health"] < 95.0, 8.0) > 0.0, "it comes and hits (health %.0f)" % road.needs.values[&"health"])
	for i in 6:
		player.view.look_at_point(zombie.global_position + Vector3.UP * 1.4 - player.view.aim().origin)
		await seconds(0.1)
		road.actions.use_item()
		await seconds(0.7)
	check(zombie.state == RoadZombie.State.DOWN, "the bat ends it")
	road.needs.recover()
	zombie.hide_away()
	zombie.appear(place, Vector3(0, 0, 6))
	player.place(place.to_global(Vector3(0, 0.1, 17)), place.to_global(Vector3(0, 1.2, 6)))
	carry(InventoryItem.Kind.SUPPLY, &"pistol", true)
	var ammo := carry(InventoryItem.Kind.SUPPLY, ItemCatalog.AMMO)
	for i in 4:
		player.view.look_at_point(zombie.global_position + Vector3.UP * 1.3 - player.view.aim().origin)
		await seconds(0.05)
		road.actions.use_item()
		await seconds(0.4)
	check(zombie.state == RoadZombie.State.DOWN and ammo.litres < 11.5, "so does the pistol (%s)" % ammo.label())
	# Mines and pumps
	place = await _visit(&"mines")
	road.needs.recover()
	var left := place.mines.size()
	player.place(place.to_global(place.mines[0] + Vector3(0, 0.2, 0)), place.global_position)
	await until(func() -> bool: return place.mines.size() < left, 2.0)
	check(place.mines.size() < left and (road.needs.values[&"health"] < 40.0 or road.busy), "mines go off (health %.0f)" % road.needs.values[&"health"])
	await _travelled()
	check(road.along(player.global_position) < 300.0 and road.needs.values[&"health"] > 50.0, "one wakes up in the first house")
	place = await _visit(&"fuel")
	check(place.station != null and place.station.is_inside_tree(), "the filling station works")
	player.place(place.to_global(Vector3(2.4, 0.1, 20)), place.to_global(Vector3(2.4, 1.0, 0)))
	await seconds(0.4)
	road.actions.use_item()
	await seconds(0.3)
	check(place.burnt > 0.0 and road.active, "a shot at the pump and it blows up")
	# Sleep
	place = await _visit(&"motel", 5)
	for one in road.zombies:
		one.hide_away()
	main.world.climate.set_hours(20.0)
	road.needs.values[&"energy"] = 12.0
	road.sleep_at(place)
	await _travelled()
	check(road.bed == place.spot.index and road.needs.values[&"energy"] > 99.0 and absf(main.world.climate.hours - 7.0) < 0.2, "a bed brings the morning and rest")
	# Saucer
	main.world.climate.set_hours(0.5)
	road.go_to(13000.0)
	player.place(road.at(13000.0, 0.0, 0.2), road.at(13050.0, 0.0, 1.5))
	road.saucer.come(player.global_position + Vector3(0, 60, -60))
	check(await until(func() -> bool: return road.saucer.state == RoadSaucer.State.BEAM, 30.0) > 0.0, "the saucer finds the player")
	check(await until(func() -> bool: return player.global_position.y > 2.0, 6.0) > 0.0, "and lifts them")
	check(await until(func() -> bool: return road.saucer.state == RoadSaucer.State.WEAK, 10.0) > 0.0, "then it glows red")
	var money := player.wallet.balance
	for i in 3:
		road.saucer.shot()
	check(await until(func() -> bool: return player.wallet.balance > money, 10.0) > 0.0, "three shots bring it down")


func suite_road_save() -> void:
	var road := main.horizons
	SaveGame.path = "user://test_save_%d.json" % OS.get_process_id()
	SaveGame.erase()
	road.enter(null)
	car.move_to(Transform3D(Basis.IDENTITY, road.at(60.0, 2.0, 0.1)))
	if not car.is_in_group(&"vehicles"):
		road.release(car)
	var spot := road.map.place(0)
	await seconds(1.0)
	var wreck: Vehicle = null
	for one in road.vehicles():
		if one.get_meta(&"wreck", -1) == 0:
			wreck = one
	check(wreck != null, "a wreck waits at the first house: %s" % (wreck.config.display_name if wreck else ""))
	if wreck == null:
		return
	var missing := wreck.condition.parts.values().filter(func(one: VehicleComponent) -> bool: return not one.is_installed())
	check(not missing.is_empty(), "%d parts are missing" % missing.size())
	player.place(wreck.to_global(Vector3(-1.6, 0.2, 0)), wreck.global_position)
	await seconds(0.6)
	missing[0].service_step = 0
	missing[0].set_health(77.0)
	road.places[0].take_bit(3)
	road.needs.values[&"hunger"] = 33.0
	main.save()
	var name_of_wreck := wreck.config.id
	var data := SaveGame.read()
	check(data.get("road", {}).get("active", false), "it is saved out there")
	main.queue_free()
	await seconds(0.3)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	car = main.car
	player = main.player
	road = main.horizons
	await seconds(0.5)
	check(road.active and road.places.has(0) and road.places[0].is_taken(3), "loading brings one back to the road, and what was taken stays taken")
	check(absf(road.needs.values[&"hunger"] - 33.0) < 1.0, "hunger as well")
	check(absf(road.along(car.global_position) - 60.0) < 1.0 and car.is_in_group(&"vehicles"), "the car is where it was (%.1f m)" % road.along(car.global_position))
	wreck = null
	for one in road.vehicles():
		if one.get_meta(&"wreck", -1) == 0:
			wreck = one
	check(wreck != null and wreck.config.id == name_of_wreck and wreck.condition.part(missing[0].id).is_installed(), "and the wreck keeps the new part")
	# Leaving the car behind and coming back
	player.place(road.at(10.0, 1.0, 0.2), road.at(40.0, 1.0, 1.5))
	road.leave(null)
	await seconds(0.5)
	check(not road.active and main.world.garage.is_visible_in_tree() and not car.is_in_group(&"vehicles") and road._away.has(car), "back in the city, the car waits in the desert")
	main.save()
	road.enter(null)
	await seconds(0.5)
	check(car.is_in_group(&"vehicles") and absf(road.along(car.global_position) - 60.0) < 1.0, "and is found there again")
	# Keeping a wreck, towing home
	for one in road.vehicles():
		if one.get_meta(&"wreck", -1) == 0:
			wreck = one
	var cars := main.market.cars.size()
	road._on_vehicle(wreck)
	check(main.market.cars.size() == cars + 1 and not wreck.has_meta(&"wreck"), "a wreck becomes one's own")
	main.tow_home(car)
	await _travelled()
	check(not road.active and main.world.garage.global_position.distance_to(player.global_position) < 15.0 and SaveGame.is_in_town(car.global_position), "the tow truck brings both home")
	SaveGame.erase()
