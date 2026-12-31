class_name SignPlaces
extends RefCounted
## Where a sign may hang. Knows every wall of the city with its windows, and everything that stands in front of walls or
## on roofs, and refuses places that cover a window, a fire escape or another sign, or that reach over a corner.
## Rectangles on a wall count in metres from its left end, seen from outside, and from the ground up.

enum What { PAINT, SCREEN, LETTERS, BLADE }

const CLEAR := 7.0  ## metres in front of a painted wall in which nothing may stand
const EDGE: Array[float] = [0.6, 0.25, 0.1, 0.0]  ## distance from the corners for each What


class Facade:
	var left: Vector2
	var out: Vector2
	var right: Vector2
	var width: float
	var low: float
	var high: float
	var bays := 0.0  ## windows side by side; none in a blank wall
	var floors := 0.0
	var color: Color
	var house := 0
	var bare: Array[Rect2] = []  ## clad parts without windows, for screens
	var blocked: Array[Rect2] = []  ## fire escapes
	var signs: Array[Rect2] = []

	func at(spot: Vector2, before := 0.0) -> Vector3:
		var p := left + right * spot.x + out * before
		return Vector3(p.x, spot.y, p.y)

	func window(bay: int, story: int) -> Rect2:
		var size := Vector2(width / bays, (high - low) / floors)
		return Rect2(Vector2((bay + 0.17) * size.x, low + (story + 0.12) * size.y), size * Vector2(0.66, 0.78))

	func covers_window(area: Rect2) -> bool:
		if bays == 0.0 or bare.any(func(part: Rect2) -> bool: return part.encloses(area)):
			return false
		for bay in int(bays):
			for story in int(floors):
				if window(bay, story).intersects(area):
					return true
		return false


var sides: Array[Facade] = []
var boxes: Array[AABB] = []  ## houses, and what stands on their roofs
var placed: Array[Array] = []  ## [side, rectangle, What]


func add_side(left: Vector2, out: Vector2, width: float, low: float, high: float, bays: float, floors: float, color: Color, house: int) -> Facade:
	var side := Facade.new()
	side.left = left
	side.out = out
	side.right = Vector2(out.y, -out.x)
	side.width = width
	side.low = low
	side.high = high
	side.bays = bays
	side.floors = floors
	side.color = color
	side.house = house
	sides.append(side)
	return side


## Why a sign may not hang there; empty when it may.
func trouble(side: Facade, area: Rect2, what: What) -> String:
	var edge := EDGE[what]
	if area.position.x < edge - 0.001 or area.end.x > side.width - edge + 0.001:
		return "reaches over a corner"
	if area.position.y < side.low - 0.001 or area.end.y > side.high - edge + 0.001:
		return "is higher than the wall"
	if side.covers_window(area):
		return "covers windows"
	for other in side.blocked:
		if other.intersects(area):
			return "is behind a fire escape"
	for other in side.signs:
		if other.intersects(area):
			return "covers another sign"
	return ""


func place(side: Facade, area: Rect2, what: What) -> void:
	side.signs.append(area)
	placed.append([side, area, what])


## True when nothing on a roof stands in this space.
func is_free(space: AABB) -> bool:
	return not boxes.any(func(box: AABB) -> bool: return box.intersects(space))


## Shadows of all boxes that stand close in front of the wall, on the wall.
func in_front(side: Facade, clear := CLEAR) -> Array[Rect2]:
	var found: Array[Rect2] = []
	for box in boxes:
		var a := Vector2(box.position.x, box.position.z)
		var b := Vector2(box.end.x, box.end.z)
		var far := maxf((a - side.left).dot(side.out), (b - side.left).dot(side.out))
		var near := minf((a - side.left).dot(side.out), (b - side.left).dot(side.out))
		if far < 0.05 or near > clear:
			continue
		var one := (a - side.left).dot(side.right)
		var two := (b - side.left).dot(side.right)
		var shade := Rect2(minf(one, two), box.position.y, absf(two - one), box.size.y)
		if shade.end.x > 0.05 and shade.position.x < side.width - 0.05:
			found.append(shade)
	return found


## Largest free place for a painting of this shape on a wall without windows. No size when there is none.
func bare_wall(side: Facade, shades: Array[Rect2], aspect: float, most := 13.0) -> Rect2:
	const STEP := 0.9
	const LEAST := 5.0
	var low := maxf(side.low, 3.4)
	for shade in shades:  # a house next door hides everything up to its roof
		if shade.position.x < 0.8 and shade.end.x > side.width - 0.8:
			low = maxf(low, shade.end.y)
	var width := minf(side.width - 2.0 * EDGE[What.PAINT], minf(most, (side.high - 1.0 - low) * aspect))
	while width >= LEAST:
		var size := Vector2(width, width / aspect)
		var y := side.high - 1.0 - size.y  # high up, where the street sees it over cars and trees
		while y >= low + 0.3:
			var room := side.width - 2.0 * EDGE[What.PAINT] - width
			var x := 0.0
			while x <= room * 0.5 + 0.001:  # from the middle to both sides
				for way: float in [-1.0, 1.0]:
					var area := Rect2(Vector2(EDGE[What.PAINT] + room * 0.5 + x * way, y), size)
					if not shades.any(func(shade: Rect2) -> bool: return shade.intersects(area)) and trouble(side, area, What.PAINT) == "":
						return area
				x += STEP
			y -= STEP

		width -= STEP
	return Rect2()


## Casts rays from places on the street to the middle and the corners. Counts the places that see all of them.
func seen_from_street(side: Facade, area: Rect2, surfaces: SurfaceMap) -> int:
	var count := 0
	var near: Array[AABB] = []
	var around := AABB(side.at(area.get_center()), Vector3.ZERO).grow(100.0)
	for box in boxes:
		if box.intersects(around):
			near.append(box)
	for away: float in [12.0, 26.0, 42.0, 65.0, 95.0]:
		for aside: float in [0.0, -16.0, 16.0, -22.0, 22.0, -34.0, 34.0]:
			var eye := side.at(Vector2(area.get_center().x + aside, 1.7), away)
			if surfaces.kind_at(eye) != SurfaceMap.Kind.ASPHALT:
				continue
			var clear := true
			for spot: Vector2 in [area.get_center(), area.position, area.end, Vector2(area.end.x, area.position.y), Vector2(area.position.x, area.end.y)]:
				var there := side.at(spot, 0.1)
				if near.any(func(box: AABB) -> bool: return box.intersects_segment(eye, there) != null):
					clear = false
					break
			count += int(clear)
			if count == 6:  # good enough
				return count
	return count
