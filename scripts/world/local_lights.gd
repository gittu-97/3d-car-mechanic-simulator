class_name LocalLights
extends Node3D
## Light of park lanterns, shop windows and neon signs. There are hundreds of them, so a few real lights are kept in a pool and
## go to the ones next to the camera. Also a weak fill light that lifts the character off the background.

const POOL := 10
const FIGURE_LAYER := 256  ## render layer 9: what the fill light shines on
const LANTERN := Color(1.0, 0.78, 0.48)
const WINDOW := Color(1.0, 0.84, 0.62)
const REACH := 55.0

var world: World
var player: Player
var places: Array[Transform3D] = []  ## origin = where, basis.x = colour, basis.y = energy, range
var fill := OmniLight3D.new()
var _lights: Array[OmniLight3D] = []
var _holds: Array[int] = []  ## place of every light, -1 = none
var _wait := 0.0


func add_lantern(at: Vector3) -> void:
	_add(at, LANTERN, 2.6, 9.0)


func add_window(at: Vector3) -> void:
	_add(at, WINDOW, 1.5, 6.5)


## Shop with a neon sign: its colour mixes with the light from the window.
func add_neon(at: Vector3, gas: Color) -> void:
	_add(at, gas.lerp(WINDOW, 0.2), 2.4, 8.0)


func _add(at: Vector3, color: Color, energy: float, reach: float) -> void:
	places.append(Transform3D(Basis(Vector3(color.r, color.g, color.b), Vector3(energy, reach, 0), Vector3.ZERO), at))


func _ready() -> void:
	for i in POOL:
		var light := OmniLight3D.new()
		light.omni_attenuation = 1.2
		light.light_specular = 0.4
		light.light_energy = 0.0
		light.visible = false
		light.light_bake_mode = Light3D.BAKE_DISABLED
		add_child(light)
		_lights.append(light)
		_holds.append(-1)
	fill.light_cull_mask = FIGURE_LAYER
	fill.light_specular = 0.0
	fill.omni_range = 5.0
	fill.omni_attenuation = 0.6
	fill.light_bake_mode = Light3D.BAKE_DISABLED
	fill.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fill.visible = false
	add_child(fill)


func _process(dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_wait -= dt
	if _wait <= 0.0:
		_wait = 0.3
		assign(camera.global_position)
	var on := world.climate.lamps_on
	for i in POOL:
		var light := _lights[i]
		var goal := 0.0
		if on and _holds[i] >= 0:
			var place := places[_holds[i]]
			goal = place.basis.y.x * smoothstep(REACH, REACH * 0.6, camera.global_position.distance_to(place.origin))
		light.light_energy = move_toward(light.light_energy, goal, dt * 5.0)
		light.visible = light.light_energy > 0.01
	fill.visible = Settings.graphics > 0 and player != null and Settings.third_person and player.state == Player.State.ON_FOOT
	if fill.visible:
		# From the camera's left and a little above, opposite to the shoulder it looks over
		fill.global_position = player.body.global_position + Vector3(0, 1.9, 0) + camera.global_basis.z * 1.5 - camera.global_basis.x * 1.3
		fill.light_energy = lerpf(0.32, 0.2, world.climate.darkness)
		fill.light_color = Color(0.86, 0.92, 1.0).lerp(Color(1.0, 0.88, 0.72), world.climate.darkness)


## Gives the lights to the nearest places. A light that already stands at one of them stays there.
func assign(eye: Vector3) -> void:
	var near: Array[Vector2] = []
	for i in places.size():
		var away := places[i].origin.distance_to(eye)
		if away < REACH:
			near.append(Vector2(away, i))
	near.sort()
	var wanted := near.slice(0, POOL).map(func(entry: Vector2) -> int: return int(entry.y))
	var waiting := wanted.filter(func(place: int) -> bool: return place not in _holds)
	for i in POOL:
		if _holds[i] in wanted:
			continue
		_holds[i] = -1 if waiting.is_empty() else waiting.pop_front()
		if _holds[i] >= 0:
			var place := places[_holds[i]]
			_lights[i].global_position = place.origin
			_lights[i].light_color = Color(place.basis.x.x, place.basis.x.y, place.basis.x.z)
			_lights[i].omni_range = place.basis.y.y
			_lights[i].light_energy = 0.0


## Marks what the fill light may shine on.
static func highlight(figure: Node) -> void:
	for node: VisualInstance3D in figure.find_children("*", "VisualInstance3D", true, false):
		node.layers |= FIGURE_LAYER
