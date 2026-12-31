class_name SurfaceMap
extends RefCounted
## What the ground is made of, stored as a 1 m grid so wheels can look it up instantly.
## Colliders opt in with meta "surface_map" (this grid) or meta "surface" (a fixed Kind).

enum Kind { GRASS, ASPHALT, CONCRETE, GRAVEL }

const GRIP := [0.5, 1.0, 0.96, 0.66]
const WET_GRIP := [0.68, 0.72, 0.7, 0.88]  ## share of the grip left when soaked
const BITE := [7.0, 14.0, 14.0, 8.5]  ## how directly tires answer the steering; loose ground lets them slide first
const ROLLING := [0.06, 0.013, 0.014, 0.032]  ## drag as a share of the load
const PLOUGHING := [0.0075, 0.0, 0.0, 0.002]  ## more of it per m/s, as the wheels dig into soft ground
const DEPTH := [0.05, 0.0, 0.0, 0.018]  ## m, how uneven the ground is; it is drawn flat

static var _bumps := _make_bumps()
static var wetness := 0.0  ## 0 dry .. 1 soaked, set by Climate

var relief: RoadRelief  ## speed bumps and potholes
var _half: int
var _size: int
var _cells := PackedByteArray()


func _init(half_extent: int) -> void:
	_half = half_extent
	_size = half_extent * 2
	_cells.resize(_size * _size)


static func grip(kind: Kind) -> float:
	return GRIP[kind] * lerpf(1.0, WET_GRIP[kind], wetness)


static func bite(kind: Kind) -> float:
	return BITE[kind]


static func is_loose(kind: Kind) -> bool:
	return kind == Kind.GRASS or kind == Kind.GRAVEL


## `softness` is less than 1 for cars made for such ground.
static func rolling(kind: Kind, speed := 0.0, softness := 1.0) -> float:
	return ROLLING[kind] + PLOUGHING[kind] * absf(speed) * softness


## How far the ground lies below its even surface here, in metres.
static func dip(kind: Kind, at: Vector3) -> float:
	if DEPTH[kind] == 0.0:
		return 0.0
	return DEPTH[kind] * clampf(0.5 + 0.9 * _bumps.get_noise_2d(at.x, at.z), 0.0, 1.0)


static func _make_bumps() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.22
	noise.fractal_octaves = 2
	return noise


static func kind_for(collider: Object, at: Vector3) -> Kind:
	if collider.has_meta(&"surface_map"):
		var map: SurfaceMap = collider.get_meta(&"surface_map")
		return map.kind_at(at)
	return collider.get_meta(&"surface", Kind.CONCRETE)


func kind_at(at: Vector3) -> Kind:
	var x := floori(at.x) + _half
	var z := floori(at.z) + _half
	if x < 0 or z < 0 or x >= _size or z >= _size:
		return Kind.GRASS
	return _cells[z * _size + x] as Kind


func stamp_rect(center: Vector2, size: Vector2, kind: Kind) -> void:
	var from := center - size * 0.5
	var to := center + size * 0.5
	for z in range(maxi(roundi(from.y) + _half, 0), mini(roundi(to.y) + _half, _size)):
		for x in range(maxi(roundi(from.x) + _half, 0), mini(roundi(to.x) + _half, _size)):
			_cells[z * _size + x] = kind


func stamp_disc(center: Vector2, radius: float, kind: Kind) -> void:
	var reach := ceili(radius)
	var cx := floori(center.x)
	var cz := floori(center.y)
	for z in range(cz - reach, cz + reach + 1):
		for x in range(cx - reach, cx + reach + 1):
			if Vector2(x + 0.5, z + 0.5).distance_squared_to(center) > radius * radius:
				continue
			if absi(x) < _half and absi(z) < _half:
				_cells[(z + _half) * _size + x + _half] = kind


## True when no cell within `radius` differs from grass.
func is_open_grass(center: Vector2, radius: int) -> bool:
	for z in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if kind_at(Vector3(center.x + x, 0, center.y + z)) != Kind.GRASS:
				return false
	return true


## White where the ground is not grass.
func hard_ground() -> Image:
	var image := Image.create_from_data(_size, _size, false, Image.FORMAT_L8, _cells)
	image.adjust_bcs(255.0, 1.0, 1.0)
	return image
