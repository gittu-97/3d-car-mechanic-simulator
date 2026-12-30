class_name StreetPlan
extends RefCounted
## The streets inside the highway loop. Roads, sidewalks, crossings, traffic lights, lanes and the ways
## people walk are all worked out from this list.


class Street:
	var name: String
	var along_x: bool
	var at: float  ## z of a street along X, x of one along Z
	var from: float
	var to: float
	var width: float
	var curb: float  ## distance of the sidewalk's middle from the middle of the road

	func _init(p_name: String, p_along_x: bool, p_at: float, p_from: float, p_to: float, p_width: float) -> void:
		name = p_name
		along_x = p_along_x
		at = p_at
		from = p_from
		to = p_to
		width = p_width
		curb = width * 0.5 + 1.15

	func point(s: float, beside := 0.0) -> Vector2:
		return Vector2(s, at + beside) if along_x else Vector2(at + beside, s)

	func touches(s: float) -> bool:
		return s > from - 0.1 and s < to + 0.1

	## True if the street goes on beyond `s` in that direction.
	func goes(s: float, side: float) -> bool:
		return to > s + 1.0 if side > 0.0 else from < s - 1.0


## A marked way across a street with traffic lights.
class Crossing:
	var a: Vector2
	var b: Vector2
	var junction: Vector2
	var group: int  ## people walk together with this group of the lights
	var width: float


static var streets: Array[Street] = [
	Street.new("Broadway", true, 0.0, -World.LOOP.x, World.LOOP.x, 9.0),
	Street.new("5 Av", false, World.AVENUE_X, -World.LOOP.y, World.LOOP.y, 9.0),
	Street.new("W 14 St", true, World.CEDAR_Z, -World.LOOP.x, World.AVENUE_X, 8.0),
	Street.new("Park Av", false, World.PAD_ROAD_X, -World.LOOP.y, 0.0, 9.0),
	Street.new("E 42 St", true, -75.0, World.AVENUE_X, World.LOOP.x, 9.0),
	Street.new("8 Av", false, -170.0, 0.0, World.LOOP.y, 9.0),
]


static func crossing_streets(street: Street) -> Array[Street]:
	var result: Array[Street] = []
	for other in streets:
		if other.along_x != street.along_x and street.touches(other.at) and other.touches(street.at):
			result.append(other)
	return result


## Where streets meet inside the loop; all of these have traffic lights.
static func junctions() -> Array[Vector2]:
	var result: Array[Vector2] = []
	for street in streets:
		if street.along_x:
			for other in crossing_streets(street):
				result.append(Vector2(other.at, street.at))
	return result


static func crossings() -> Array[Crossing]:
	var result: Array[Crossing] = []
	for h in streets:
		if not h.along_x:
			continue
		for v in crossing_streets(h):
			for side: float in [-1.0, 1.0]:
				if v.goes(h.at, side):
					result.append(_crossing(v.point(h.at + side * h.curb, -v.curb), v.point(h.at + side * h.curb, v.curb), Vector2(v.at, h.at), 1, v.width))
				if h.goes(v.at, side):
					result.append(_crossing(h.point(v.at + side * v.curb, -h.curb), h.point(v.at + side * v.curb, h.curb), Vector2(v.at, h.at), 0, h.width))
	return result


static func _crossing(a: Vector2, b: Vector2, junction: Vector2, group: int, width: float) -> Crossing:
	var result := Crossing.new()
	result.a = a
	result.b = b
	result.junction = junction
	result.group = group
	result.width = width
	return result
