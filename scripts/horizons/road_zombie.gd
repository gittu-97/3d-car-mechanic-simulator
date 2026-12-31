class_name RoadZombie
extends CharacterBody3D
## A lost soul at a place beside the road. Stands around, comes when it sees or hears somebody.

const HEALTH := 100.0
const SIGHT := 22.0
const LOST := 48.0
const REACH := 1.25
const HARM := 11.0
const PAUSE := 1.25

enum State { AWAY, IDLE, CHASE, DOWN }

var state := State.AWAY
var health := HEALTH
var road: Horizons
var place: RoadPlace
var model: PersonModel
var _home := Vector3.ZERO
var _time := 0.0
var _until_hit := 0.0
var _tick := 0
var _seen := false
var _voice := AudioStreamPlayer3D.new()
static var _skin: StandardMaterial3D


func setup(p_road: Horizons, who: StringName) -> void:
	road = p_road
	collision_layer = 0
	collision_mask = Layers.SOLID
	var node := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.27
	shape.height = 1.75
	node.shape = shape
	node.position.y = 0.88
	add_child(node)
	model = PersonModel.new()
	add_child(model)
	model.setup(road.rng, who)
	if _skin == null:
		_skin = MeshBuilder.material(Color(0.2, 0.27, 0.13, 0.6), 0.95)
		_skin.cull_mode = BaseMaterial3D.CULL_BACK
	for part: MeshInstance3D in model.find_children("Body", "MeshInstance3D", true, false):
		part.material_overlay = _skin
	_voice.stream = SoundBank.one_shot(&"groan")
	_voice.position.y = 1.5
	_voice.unit_size = 5.0
	_voice.max_distance = 45.0
	add_child(_voice)
	hide_away()


func hide_away() -> void:
	state = State.AWAY
	place = null
	visible = false
	collision_layer = 0
	set_physics_process(false)
	global_position = Vector3(DesertMap.MIDDLE, -60, 0)


func appear(p_place: RoadPlace, at: Vector3) -> void:
	place = p_place
	_home = at  # local, because the land may be moved
	health = HEALTH
	state = State.IDLE
	_seen = false
	visible = true
	collision_layer = Layers.PEOPLE
	velocity = Vector3.ZERO
	model.rotation.x = 0.0
	model.position.y = 0.0
	global_position = place.to_global(at) + Vector3.UP * 0.08
	rotation.y = road.rng.randf() * TAU
	reset_physics_interpolation()
	set_physics_process(true)


func is_up() -> bool:
	return state == State.IDLE or state == State.CHASE


func hears(at: Vector3, how_far: float) -> void:
	if state == State.IDLE and global_position.distance_to(at) < how_far:
		_wake()


func _wake() -> void:
	state = State.CHASE
	_voice.pitch_scale = road.rng.randf_range(0.8, 1.15)
	_voice.play()


func hit(damage: float, push: Vector3) -> void:
	if not is_up():
		return
	health -= damage
	velocity += push
	Effects.burst(&"dust", global_position + Vector3.UP * 1.2)
	if health <= 0.0:
		state = State.DOWN
		_time = 0.0
		collision_layer = 0
		road.killed(self)
	elif state == State.IDLE:
		_wake()


func _physics_process(dt: float) -> void:
	_tick += 1
	var player := road.main.player
	var goal := player.global_position
	var flat := Vector3(goal.x - global_position.x, 0, goal.z - global_position.z)
	var away := flat.length()
	var night := road.main.world.climate.darkness
	if state == State.DOWN:
		_time += dt
		model.rotation.x = smoothstep(0.0, 0.5, _time) * PI * 0.5
		model.position.y = 0.12 * smoothstep(0.0, 0.5, _time)
	elif _tick % 6 == 0:
		_look_for_cars()
		if state == State.IDLE and away < SIGHT * (0.45 if player.crouching else 1.0) * (1.25 if night > 0.6 else 1.0) and player.state != Player.State.DRIVING:
			_wake()
		elif state == State.CHASE and away > LOST:
			state = State.IDLE
	var pace := 0.0
	var way := flat
	if state == State.CHASE:
		pace = lerpf(2.1, 3.5, night)
		if away < REACH * 0.8 or (player.state == Player.State.DRIVING and away < 2.2):
			pace = 0.0
		_until_hit -= dt
		if away < (REACH if player.state != Player.State.DRIVING else 2.6) and absf(goal.y - global_position.y) < 1.6 and _until_hit <= 0.0:
			_until_hit = PAUSE
			_strike(player)
	elif state == State.IDLE:
		way = place.to_global(_home) - global_position
		way.y = 0.0
		pace = 0.8 if way.length() > 1.0 else 0.0
	if pace > 0.0 and way.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-6.0 * dt))
	var wish := -global_basis.z * pace
	var ease := 1.0 - exp(-(7.0 if state != State.DOWN else 2.5) * dt)
	velocity.x = lerpf(velocity.x, wish.x, ease)
	velocity.z = lerpf(velocity.z, wish.z, ease)
	velocity.y -= 9.8 * dt
	move_and_slide()
	if pace > 0.0 and is_on_wall() and is_on_floor() and _tick % 50 == 0:
		velocity.y = 3.2  # over low things
	if state != State.DOWN:
		model.move(Vector2(velocity.x, velocity.z).length(), dt)


func _strike(player: Player) -> void:
	_voice.play()
	if player.state == Player.State.DRIVING:
		road.sound(&"clunk", global_position + Vector3.UP)
		player.vehicle.condition.part(&"door_left").add_damage(1.5)
		return
	road.needs.harm(HARM, "Something at the %s got you" % road.name_of(place.spot.kind))


## A car runs it over.
func _look_for_cars() -> void:
	for car in road.vehicles():
		var speed := car.linear_velocity.length()
		if speed < 3.0 or car.global_position.distance_to(global_position) > 5.0:
			continue
		var local := car.to_local(global_position)
		var box := Traffic.outline(car)
		if absf(local.x) < box[2].x + 0.35 and absf(local.z) < box[2].y + 0.45:
			road.sound(&"thump", global_position)
			hit(speed * 16.0, car.linear_velocity * 0.7 + Vector3.UP * 2.0)
