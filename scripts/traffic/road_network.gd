class_name RoadNetwork
extends RefCounted
## Lanes and turns for traffic, derived from the road measurements in World. People drive on
## the right. Everything is flat, so points are Vector2(x, z).

const STEP := 2.0
const CORNERING := 2.6  ## m/s2 that ordinary drivers accept in a bend


class Lane:
	var points := PackedVector2Array()
	var limits := PackedFloat32Array()  ## m/s at each point
	var length := 0.0
	var spacing := STEP
	var is_turn := false
	var from: Junction
	var to: Junction
	var major := true
	var axis := 0  ## signal group on arrival: 0 along Z, 1 along X
	var nexts: Array[Lane] = []  ## turns after a lane, or the one lane after a turn
	var origin: Lane  ## of a turn
	var bend := 0  ## -1 left, 0 straight on, 1 right
	var conflicts: Array[Lane] = []  ## turns that cross or join this one
	var yields: Array[Lane] = []  ## lanes whose traffic goes first
	var users: Array = []  ## cars that have claimed this turn

	func at(s: float) -> Vector2:
		var f := clampf(s / spacing, 0.0, points.size() - 1.0)
		var i := mini(int(f), points.size() - 2)
		return points[i].lerp(points[i + 1], f - i)

	func limit(s: float) -> float:
		return limits[clampi(int(s / spacing), 0, limits.size() - 1)]


class Junction:
	var at: Vector2
	var arrivals: Array[Lane] = []
	var departures: Array[Lane] = []
	var signals: TrafficSignals = null


var lanes: Array[Lane] = []
var turns: Array[Lane] = []
var junctions: Array[Junction] = []


func _init() -> void:
	var loop := World.loop_points()
	var x := World.LOOP.x
	var z := World.LOOP.y
	# Streets, cut at every place where another one begins or crosses
	for street in StreetPlan.streets:
		var stops: Array[float] = [street.from, street.to]
		for other in StreetPlan.crossing_streets(street):
			if other.at not in stops:
				stops.append(other.at)
		stops.sort()
		for i in stops.size() - 1:
			_street(_junction(street.point(stops[i])), _junction(street.point(stops[i + 1])), [], street.width * 0.25 - 0.1 if street.width > 8.5 else 1.95, 50, false)
	# The highway, clockwise on the map from the east end of Broadway
	var ring: Array = [[Vector2(x, 0), loop.slice(0, 25)], [Vector2(World.AVENUE_X, z), []], [Vector2(-170, z), loop.slice(25, 50)], [Vector2(-x, World.CEDAR_Z), []], [Vector2(-x, 0), loop.slice(50, 75)],
			[Vector2(World.AVENUE_X, -z), []], [Vector2(World.PAD_ROAD_X, -z), loop.slice(75, 100)], [Vector2(x, -75), []]]
	for i in ring.size():
		_street(_junction(ring[i][0]), _junction(ring[(i + 1) % ring.size()][0]), ring[i][1], 3.1, 80, true)
	for junction in junctions:
		_connect_lanes(junction)


func set_signals(at: Vector2, signals: TrafficSignals) -> void:
	for junction in junctions:
		if junction.at == at:
			junction.signals = signals


## Drivers take this place no faster than `speed`.
func slow_near(at: Vector2, reach: float, speed: float) -> void:
	for lane in lanes:
		for i in lane.points.size():
			if lane.points[i].distance_to(at) < reach:
				lane.limits[i] = minf(lane.limits[i], speed)


func _junction(at: Vector2) -> Junction:
	for junction in junctions:
		if junction.at.is_equal_approx(at):
			return junction
	var result := Junction.new()
	result.at = at
	junctions.append(result)
	return result


func _street(from: Junction, to: Junction, between: PackedVector2Array, offset: float, kmh: float, major: bool) -> void:
	var middle := PackedVector2Array([from.at])
	middle.append_array(between)
	middle.append(to.at)
	var back := middle.duplicate()
	back.reverse()
	for data: Array in [[middle, from, to], [back, to, from]]:
		var lane := Lane.new()
		lane.from = data[1]
		lane.to = data[2]
		lane.major = major
		_fill(lane, _shifted(data[0], offset, 9.5), kmh / 3.6)
		var last := lane.points[-1] - lane.points[-2]
		lane.axis = 1 if absf(last.x) > absf(last.y) else 0
		lanes.append(lane)
		lane.from.departures.append(lane)
		lane.to.arrivals.append(lane)


## Line to the right of the middle, without the ends that lie in the junctions.
static func _shifted(middle: PackedVector2Array, offset: float, trim: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	var last := middle.size() - 1
	for i in middle.size():
		var direction := (middle[mini(i + 1, last)] - middle[maxi(i - 1, 0)]).normalized()
		var p := middle[i]
		if i == 0:
			p += direction * trim
		elif i == last:
			p -= direction * trim
		result.append(p + Vector2(-direction.y, direction.x) * offset)
	return result


## Resamples evenly and works out how fast each place can be taken.
static func _fill(lane: Lane, raw: PackedVector2Array, limit: float) -> void:
	var curve := Curve2D.new()
	curve.bake_interval = 0.5
	for p in raw:
		curve.add_point(p)
	lane.length = curve.get_baked_length()
	var count := maxi(3, roundi(lane.length / STEP))
	lane.spacing = lane.length / count
	for i in count + 1:
		lane.points.append(curve.sample_baked(i * lane.spacing))
	for i in count + 1:
		var a := lane.points[maxi(i - 2, 0)]
		var b := lane.points[mini(i + 2, count)]
		var p := lane.points[i]
		var speed := limit
		if a != p and b != p:
			var turn := absf((p - a).angle_to(b - p))
			if turn > 0.01:
				speed = minf(limit, sqrt(CORNERING * (a.distance_to(p) + p.distance_to(b)) * 0.5 / turn))
		lane.limits.append(maxf(speed, 3.5))


func _connect_lanes(junction: Junction) -> void:
	var here: Array[Lane] = []
	for arrival in junction.arrivals:
		for departure in junction.departures:
			if arrival.from == departure.to and arrival.points[-1].distance_to(departure.points[0]) < 8.0:
				continue  # no U-turns
			here.append(_turn(junction, arrival, departure))
	for turn in here:
		for other in here:
			if other.origin != turn.origin and _touch(turn, other):
				turn.conflicts.append(other)
	for turn in here:
		for other in turn.conflicts:
			var lane := other.origin
			if lane in turn.yields:
				continue
			var first := false
			if lane.major != turn.origin.major:
				first = lane.major
			else:  # equal roads: whoever turns left waits
				first = turn.bend < 0 and other.bend >= 0
			if first:
				turn.yields.append(lane)


func _turn(junction: Junction, arrival: Lane, departure: Lane) -> Lane:
	var turn := Lane.new()
	turn.is_turn = true
	turn.from = junction
	turn.to = junction
	turn.origin = arrival
	var a := arrival.points[-1]
	var b := departure.points[0]
	var da := (a - arrival.points[-2]).normalized()
	var db := (departure.points[1] - b).normalized()
	var angle := da.angle_to(db)
	turn.bend = 0 if absf(angle) < 0.5 else (1 if angle > 0.0 else -1)
	var control := (a + b) * 0.5
	if turn.bend != 0:
		control = Geometry2D.line_intersects_line(a, da, b, db)
	# Right turns begin late, or the car would cut across the corner of the sidewalk
	var leg := 5.6 if turn.bend > 0 else INF
	var enter := control + (a - control).limit_length(leg)
	var leave := control + (b - control).limit_length(leg)
	var raw := PackedVector2Array()
	if enter.distance_to(a) > 0.1:
		raw.append(a)
	for i in 17:
		var t := i / 16.0
		raw.append(enter.lerp(control, t).lerp(control.lerp(leave, t), t))
	if leave.distance_to(b) > 0.1:
		raw.append(b)
	_fill(turn, raw, minf(arrival.limits[-1], departure.limits[0]))
	arrival.nexts.append(turn)
	turn.nexts.append(departure)
	turns.append(turn)
	return turn


static func _touch(a: Lane, b: Lane) -> bool:
	for p in a.points:
		for q in b.points:
			if p.distance_squared_to(q) < 5.8:
				return true
	return false
