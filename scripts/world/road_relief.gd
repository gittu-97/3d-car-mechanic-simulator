class_name RoadRelief
extends RefCounted
## What is not flat on the roads: speed bumps and potholes, as heights that wheels feel. The same numbers
## make the pictures (RoadHazards), so a wheel drops exactly where a hole is seen.

const CELL := 4.0  ## metres; bumps and holes are looked up by squares of this size
const REACH := 0.35  ## m around a thing in which a tire can touch it
const BUMP_HEIGHT := 0.07
const BUMP_HALF := 0.5  ## m, half of its length along the road
const BUMP_END := 0.3  ## m, slope at both ends
const TILE := 96  ## pixels of one hole's picture
const SHAPES := 6  ## different holes
const FEELERS := [0.0, -0.05, 0.05, -0.1, 0.1, -0.15, 0.15, -0.2, 0.2, -0.24, 0.24]  ## m before and behind the axle


class Bump:
	var at: Vector2
	var along: Vector2  ## direction of the road
	var half: float  ## m, half of its length across the road

	func height(p: Vector2) -> float:
		var way := p - at
		return RoadRelief.bump_profile(way.dot(along)) * smoothstep(0.0, BUMP_END, half - absf(way.cross(along)))


class Hole:
	var at: Vector2
	var turn: float  ## around the vertical axis
	var half: Vector2  ## m, of the whole picture with its cracks; the hole itself takes about 0.6 of it
	var depth: float
	var shape: int
	var water: float  ## 0 dry .. 1 full, before it rains
	var _right: Vector2
	var _down: Vector2

	func settle() -> void:
		_right = Vector2(cos(turn), -sin(turn)) / half
		_down = Vector2(sin(turn), cos(turn)) / half

	func height(p: Vector2) -> float:
		var way := p - at
		return -depth * RoadRelief.sample(shape, way.dot(_right), way.dot(_down))


var bumps: Array[Bump] = []
var holes: Array[Hole] = []
var _cells: Dictionary[Vector2i, Array] = {}
static var _shapes: Array[PackedByteArray] = []  ## red: depth, green: cracks, blue: grit


## Height over the road, `d` metres from the middle of a bump.
static func bump_profile(d: float) -> float:
	var u := absf(d) / BUMP_HALF
	return BUMP_HEIGHT * (1.0 - pow(u, 2.4)) if u < 1.0 else 0.0


func add_bump(at: Vector2, along: Vector2, half: float) -> Bump:
	var bump := Bump.new()
	bump.at = at
	bump.along = along
	bump.half = half
	bumps.append(bump)
	_enter(bump, at, along.abs() * BUMP_HALF + Vector2(absf(along.y), absf(along.x)) * half)
	return bump


func add_hole(at: Vector2, turn: float, half: Vector2, depth: float, shape: int, water: float) -> Hole:
	var hole := Hole.new()
	hole.at = at
	hole.turn = turn
	hole.half = half
	hole.depth = depth
	hole.shape = shape
	hole.water = water
	hole.settle()
	holes.append(hole)
	_enter(hole, at, Vector2.ONE * half.length() * 0.75)
	return hole


func _enter(thing: Object, at: Vector2, half: Vector2) -> void:
	var from := Vector2i(((at - half - Vector2.ONE * REACH) / CELL).floor())
	var to := Vector2i(((at + half + Vector2.ONE * REACH) / CELL).floor())
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			_cells.get_or_add(Vector2i(x, y), []).append(thing)


func _near(p: Vector2) -> Array:
	return _cells.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), [])


## The bump or hole that a tire touches here.
func touched(p: Vector2, forward: Vector2) -> Object:
	for thing: Object in _near(p):
		for d: float in FEELERS:
			if absf(thing.height(p + forward * d)) > 0.002:
				return thing
	return null


## Metres above (bump) or below (hole) the even road.
func height(p: Vector2) -> float:
	var result := 0.0
	for thing: Object in _near(p):
		result += thing.height(p)
	return result


## How a round tire stands here: x = height of its lowest point, y = how far ahead of the axle it touches, as a
## share of its radius. A tire bridges a hole that is shorter than itself and climbs an edge before it is on it.
func tire(p: Vector2, forward: Vector2, radius: float) -> Vector2:
	var things := _near(p)
	if things.is_empty():
		return Vector2.ZERO
	var best := Vector2(-1.0, 0.0)
	for d: float in FEELERS:
		if absf(d) >= radius:
			continue
		var spot := p + forward * d
		var high := sqrt(radius * radius - d * d) - radius
		for thing: Object in things:
			high += thing.height(spot)
		if high > best.x:
			best = Vector2(high, d / radius)
	return best


# --- The shapes of holes ------------------------------------------------------

## Depth 0..1 of a shape at -1..1.
static func sample(shape: int, x: float, y: float) -> float:
	if absf(x) >= 0.98 or absf(y) >= 0.98:
		return 0.0
	var data := shapes()[shape]
	var fx := (x * 0.5 + 0.5) * TILE - 0.5
	var fy := (y * 0.5 + 0.5) * TILE - 0.5
	var ix := clampi(floori(fx), 0, TILE - 2)
	var iy := clampi(floori(fy), 0, TILE - 2)
	var i := (iy * TILE + ix) * 4
	fx -= ix
	fy -= iy
	return lerpf(lerpf(data[i], data[i + 4], fx), lerpf(data[i + TILE * 4], data[i + TILE * 4 + 4], fx), fy) / 255.0


static func shapes() -> Array[PackedByteArray]:
	if _shapes.is_empty():
		for i in SHAPES:
			_shapes.append(_make_shape(i))
	return _shapes


## The same shapes for the shader.
static func pictures() -> Texture2DArray:
	var images: Array[Image] = []
	for data in shapes():
		var image := Image.create_from_data(TILE, TILE, false, Image.FORMAT_RGBA8, data)
		image.generate_mipmaps()
		images.append(image)
	var result := Texture2DArray.new()
	result.create_from_images(images)
	return result


static func _noise(p_seed: int, frequency: float, cellular := false) -> PackedByteArray:
	var noise := FastNoiseLite.new()
	noise.seed = p_seed
	noise.frequency = frequency
	if cellular:
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		noise.domain_warp_enabled = true
		noise.domain_warp_amplitude = 9.0
		noise.domain_warp_frequency = 0.06
	var image := noise.get_image(TILE, TILE)
	image.convert(Image.FORMAT_L8)
	return image.get_data()


## An irregular outline, broken layers of asphalt down to the gravel, and cracks all around.
static func _make_shape(index: int) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = 71 + index
	var ragged := _noise(100 + index, 0.05)
	var lumps := _noise(200 + index, 0.11)
	var cracks := _noise(300 + index, 0.05, true)
	var grit := _noise(400 + index, 0.35)
	var phase := [rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU]
	var data := PackedByteArray()
	data.resize(TILE * TILE * 4)
	for y in TILE:
		for x in TILE:
			var i := y * TILE + x
			var p := Vector2((x + 0.5) / TILE * 2.0 - 1.0, (y + 0.5) / TILE * 2.0 - 1.0)
			var r := p.length()
			var a := p.angle()
			var rim: float = 0.54 + 0.08 * sin(a * 2.0 + phase[0]) + 0.05 * sin(a * 3.0 + phase[1]) + 0.025 * sin(a * 7.0 + phase[2]) + (ragged[i] / 255.0 - 0.5) * 0.24
			var inner := rim - r
			# The wearing course breaks off first and leaves a step
			var step := 0.42 * smoothstep(0.0, 0.045, inner) + 0.58 * smoothstep(0.07 + 0.1 * grit[i] / 255.0 * 0.4, 0.2, inner)
			data[i * 4] = roundi(255.0 * clampf(step * (0.6 + 0.4 * lumps[i] / 255.0), 0.0, 1.0))
			var crack := smoothstep(0.17, 0.05, cracks[i] / 255.0) * smoothstep(0.42, 0.08, r - rim)
			data[i * 4 + 1] = roundi(255.0 * maxf(crack, smoothstep(0.05, 0.0, absf(inner))) * smoothstep(1.0, 0.88, r))
			data[i * 4 + 2] = grit[i]
			data[i * 4 + 3] = 255
	return data
