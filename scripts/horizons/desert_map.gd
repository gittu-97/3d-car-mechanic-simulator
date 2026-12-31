class_name DesertMap
extends RefCounted
## Where the desert road runs, how high the sand lies and which places stand beside it. All of it follows
## from the seed, so a save only needs that number. `s` counts the metres along the road from the tunnel.
## Only reads its fields, so chunks can ask it from other threads.

const MIDDLE := 4000.0  ## x of the road's beginning; far enough from the city that neither is seen from the other
const CHUNK := 256.0  ## m along the road
const HALF_WIDTH := 256.0  ## m of sand to either side
const ROAD := 9.0
const POLE_STEP := 64.0
const FIRST := 520.0  ## m to the first place after the house at the beginning
const STEP := 560.0  ## m between places

## id: [radius of the flat ground, distance of its middle from the road, zombies at most]
const KINDS := {
	&"home": [27.0, 31.0, 0], &"fuel": [24.0, 24.0, 1], &"garage": [24.0, 27.0, 2], &"motel": [27.0, 30.0, 2], &"diner": [22.0, 25.0, 2],
	&"radio": [20.0, 40.0, 2], &"water": [16.0, 26.0, 1], &"camp": [16.0, 28.0, 2], &"graves": [18.0, 30.0, 3], &"dump": [20.0, 27.0, 2],
	&"wreck": [12.0, 15.0, 1], &"bus": [10.0, 11.0, 1], &"board": [12.0, 20.0, 0], &"mines": [22.0, 40.0, 0], &"ramp": [18.0, 18.0, 0],
}
const SMALL: Array[StringName] = [&"wreck", &"bus", &"camp", &"board", &"dump", &"graves", &"ramp", &"mines", &"water", &"wreck"]
const LARGE: Array[StringName] = [&"motel", &"diner", &"radio", &"garage"]


class Place:
	var index: int
	var kind: StringName
	var s: float
	var side: float  ## +1 right of the road when driving out
	var x: float  ## of its middle, from MIDDLE
	var radius: float
	var seed: int


var number: int
var _phase := Vector2.ZERO
var _dunes := FastNoiseLite.new()
var _ripples := FastNoiseLite.new()


func _init(p_seed: int) -> void:
	number = p_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	_phase = Vector2(rng.randf() * TAU, rng.randf() * TAU)
	_dunes.seed = p_seed & 0xffff
	_dunes.frequency = 1.0 / 150.0
	_dunes.fractal_octaves = 3
	_ripples.seed = (p_seed & 0xffff) + 1
	_ripples.frequency = 1.0 / 34.0
	_ripples.fractal_octaves = 2


## x of the road's middle line, from MIDDLE. Straight at first, then wide bends.
func road_x(s: float) -> float:
	return smoothstep(160.0, 900.0, s) * (62.0 * sin(s / 410.0 + _phase.x) + 24.0 * sin(s / 163.0 + _phase.y))


## Angle around the vertical axis of a car that follows the road outwards.
func heading(s: float) -> float:
	return -atan2(road_x(s + 2.0) - road_x(s - 2.0), 4.0)


func place(index: int) -> Place:
	var spot := Place.new()
	spot.index = index
	spot.seed = hash([number, index])
	var rng := RandomNumberGenerator.new()
	rng.seed = spot.seed
	spot.side = 1.0 if rng.randf() < 0.5 else -1.0
	if index == 0:
		spot.kind = &"home"
		spot.s = 130.0
		spot.side = 1.0
	else:
		spot.s = FIRST + (index - 1) * STEP + rng.randf_range(-110.0, 110.0)
		if index % 2 == 0:
			spot.kind = SMALL[rng.randi() % SMALL.size()]
		elif index % 6 == 1:  # never more than 3.6 km between two pumps
			spot.kind = &"fuel"
		elif index % 6 == 3:
			spot.kind = &"garage" if index % 12 == 3 else &"motel"
		else:
			spot.kind = LARGE[rng.randi() % LARGE.size()]
	spot.radius = KINDS[spot.kind][0]
	spot.x = road_x(spot.s) + spot.side * KINDS[spot.kind][1]
	return spot


## All places whose ground reaches into this stretch of the road.
func places_between(from: float, to: float) -> Array[Place]:
	var found: Array[Place] = []
	var first := maxi(0, floori((from - FIRST) / STEP))
	for index in range(first, maxi(first, ceili((to - FIRST) / STEP) + 2) + 1):
		var spot := place(index)
		if spot.s + spot.radius + 30.0 > from and spot.s - spot.radius - 30.0 < to:
			found.append(spot)
	return found


## Height of the sand. `near` are the places around, from places_between().
## `middle` is road_x(s), if it is known.
func height(x: float, s: float, near: Array[Place], middle := INF) -> float:
	var beside := absf(x - (middle if middle != INF else road_x(s)))
	var rise := smoothstep(14.0, 90.0, beside) if s > -4.0 else 1.0
	for spot in near:
		rise = minf(rise, smoothstep(spot.radius, spot.radius + 30.0, Vector2(x - spot.x, s - spot.s).length()))
	var bump := 0.0
	if rise > 0.0:
		var dune := clampf(_dunes.get_noise_2d(x, s) * 0.9 + 0.45, 0.0, 1.0)
		bump = rise * (dune * dune * 13.0 + (_ripples.get_noise_2d(x, s) + 0.5) * 0.9)
	if s < 6.0:  # the hills the tunnel comes out of
		bump += smoothstep(4.0, -70.0, s) * (30.0 + 16.0 * _dunes.get_noise_2d(x * 1.7, s))
		if s > -24.0:
			bump *= smoothstep(6.5, 13.0, beside)
	return lerpf(maxf(bump, 0.0) - 0.04, -1.6, smoothstep(HALF_WIDTH - 40.0, HALF_WIDTH - 1.0, absf(x)))


## Metres along the road of a power pole; they make room for places.
func pole(k: int) -> float:
	var s := (k + 0.5) * POLE_STEP
	for spot in places_between(s, s):
		if spot.side < 0.0 and absf(spot.s - s) < 11.0:
			s = spot.s + (13.0 if s >= spot.s else -13.0)
	return s


func pole_x(s: float) -> float:
	return road_x(s) - 8.6
