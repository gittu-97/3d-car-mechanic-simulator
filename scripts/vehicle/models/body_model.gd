class_name BodyModel
extends CarModel
## Adjustable car body with engine bay, underbody, interior and wheels. Each car model is a
## subclass that changes the measurements in _shape() and adds details in _build_extras().
## Units are metres, origin on the ground under the middle of the car, -Z is forward.

const DENTED: Array[StringName] = [&"hood", &"trunk", &"door_left", &"door_right", &"front_bumper", &"rear_bumper"]

var sill_y := 0.24
var nose_z := -1.9
var tail_z := 1.88
var cowl_z := -0.72  ## windscreen base / hood hinge
var door_end_z := 0.42
var deck_z := 1.3  ## rear window base / trunk hinge
var pillar_z := 1.06  ## where the rear side window ends
var roof_y := 1.33
var rail_x := 0.6
var roof_front_z := -0.2
var roof_rear_z := 0.84
var half_width := 0.8
var belt_tail := 0.93
var fabric := Color(0.24, 0.2, 0.17)
var alloy_wheels := false
var painted_bumpers := false
var bright_trim := true  ## chrome around windows and in the bumpers
var arch_radius := 0.355  ## follows from the wheel size
var wheel_y := 0.29
var inner_wings := true  ## build the side walls of the engine bay
var bay_place := Transform3D.IDENTITY  ## where the engine bay sits, for bodies of another shape
var under_place := Transform3D.IDENTITY  ## the same for everything that is worked on from below
var pump_at := Vector3.ZERO  ## moves the fuel pump in the trunk
var fuel_at := Vector3(0.79, 0.74, 1.5)  ## filler cap
var _wide := 0.0  ## how much wider than the standard body, per side

var _config: VehicleConfig
const CORNER := 0.17  ## how far the front and the rear wrap around to the sides
const BOW := 0.07  ## how far their middle stands out
const LEAN := 0.045  ## how far their upper edge lies back

var _paint: StandardMaterial3D
var _glass: ShaderMaterial
var _clear := Surfaces.glass(Color(0.75, 0.78, 0.8, 0.1))  ## lamp covers
var _black := Surfaces.add_bumps(MeshBuilder.material(Color(0.03, 0.03, 0.035), 0.55), &"leather", 0.25)
var _trim := Surfaces.make(&"leather", Color(0.1, 0.095, 0.09), false)
var _fabric: StandardMaterial3D
var _chrome := MeshBuilder.material(Color(0.8, 0.81, 0.83), 0.1, 1.0)
var _steel := Surfaces.make(&"metal", Color(0.5, 0.51, 0.53), false, 0.85, 0.85)
var _alloy := MeshBuilder.material(Color(0.62, 0.63, 0.65), 0.28, 0.9)
var _rubber := Surfaces.make(&"rubber", Color(0.05, 0.05, 0.052), false)
var _seal := MeshBuilder.material(Color(0.012, 0.012, 0.013), 0.6)  ## window rubber and gaps between panels
var _lens: MeshBuilder  ## lamp covers of all lamps
var _bezel: MeshBuilder  ## their frames


func build(config: VehicleConfig) -> void:
	_config = config
	speed_max = config.speedo_max
	arch_radius = config.wheel_radius + 0.065
	wheel_y = config.wheel_radius
	_shape()
	_wide = half_width - 0.8
	_fabric = Surfaces.make(&"fabric", fabric * 1.25, false)
	driver_side = 1.0 if config.right_hand_drive else -1.0
	_paint = Surfaces.car_paint(config.paint)
	_glass = Surfaces.glass()
	eye = Transform3D(Basis.IDENTITY, Vector3(driver_side * 0.34, minf(roof_y - 0.2, 1.13 + (roof_y - 1.33) * 0.3), 0.12))
	hood_view = Transform3D(Basis.IDENTITY, Vector3(0, 1.12, -0.95))
	steam_point = Vector3(0, 0.85, -1.7)
	exhaust_point = Vector3(0.38, 0.22, tail_z + 0.17)
	_build_sides()
	_build_fascias()
	_build_lids()
	_build_doors()
	_build_cabin_shell()
	_build_underbody()
	_build_engine_bay()
	_build_interior()
	_build_instruments()
	_build_wheels()
	_build_extras()
	for id: StringName in DENTED:
		for node: Node in part_nodes[id]:
			for skin: Node in [node] + node.find_children("Skin", "MeshInstance3D", true, false) + node.find_children("Liner", "MeshInstance3D", true, false):
				if skin is MeshInstance3D:
					_add_dents(skin, id)
					if not dent_nodes.has(id):
						dent_nodes[id] = []
					dent_nodes[id].append(skin)


func _add_dents(skin: MeshInstance3D, id: StringName) -> void:
	Dents.add(skin, hash(id))


## Subclasses set the measurements here.
func _shape() -> void:
	pass


## Subclasses add spoilers, racks and stripes here.
func _build_extras() -> void:
	pass


func set_paint(color: Color) -> void:
	_paint.albedo_color = color


# --- Body shape -------------------------------------------------------------

func _belt(z: float) -> float:
	if z < cowl_z:
		return lerpf(0.77, 0.9, smoothstep(nose_z - 0.4, cowl_z, z))
	return lerpf(0.9, belt_tail, smoothstep(cowl_z, tail_z, z))


func _half_width(z: float) -> float:
	var front := smoothstep(-1.1, nose_z, z)
	var rear := smoothstep(1.2, tail_z, z)
	return half_width - 0.05 * front * front - 0.04 * rear * rear


## Outline of the side: tucked in below, a crease under the shoulder, swollen around the wheels.
func _side_x(y: float, z: float) -> float:
	var low := clampf((0.5 - y) / 0.26, 0.0, 1.0)
	var high := clampf((y - 0.72) / 0.2, 0.0, 1.0)
	var x := _half_width(z) - 0.055 * low * low - 0.045 * high * high
	x -= 0.013 * smoothstep(0.7, 0.655, y) * smoothstep(0.4, 0.6, y)
	for axle: float in [_config.front_axle_z, _config.rear_axle_z]:
		x += 0.02 * smoothstep(arch_radius + 0.12, arch_radius, Vector2(z - axle, y - wheel_y).length())
	return x


## How much further back the front (or rear) lies at a height, compared with its middle.
func _lean(y: float) -> float:
	var top := smoothstep(0.58, 0.8, y)
	var low := clampf((0.46 - y) / 0.22, 0.0, 1.0)
	return LEAN * top * top + 0.05 * low * low


func _bottom(z: float) -> float:
	var result := sill_y
	for axle: float in [_config.front_axle_z, _config.rear_axle_z]:
		var d := absf(z - axle)
		if d < arch_radius:
			result = maxf(result, wheel_y + sqrt(arch_radius * arch_radius - d * d))
	return result


## `lean_from` and `lean_to` follow the slope of the front or rear at that end.
func _side_patch(builder: MeshBuilder, side: float, z0: float, z1: float, columns: int, inset := 0.0, lean_from := 0.0, lean_to := 0.0) -> void:
	builder.patch(func(u: float, v: float) -> Vector3:
		var z := lerpf(z0, z1, u)
		var y := lerpf(_bottom(z), _belt(z), v)
		z += _lean(y) * (lean_from * pow(1.0 - u, 4.0) - lean_to * pow(u, 4.0))
		return Vector3(side * (_side_x(y, z) - inset), y, z), columns, 20)


## Dark line where two panels meet.
func _gap(builder: MeshBuilder, points: PackedVector3Array, width := 0.004) -> void:
	builder.tube(points, width, 5)


## Vertical gap in the side at z, from the sill to the belt line.
func _side_gap(builder: MeshBuilder, side: float, z: float) -> void:
	var points := PackedVector3Array()
	for i in 13:
		var y := lerpf(_bottom(z), _belt(z), i / 12.0)
		points.append(Vector3(side * (_side_x(y, z) - 0.002), y, z))
	_gap(builder, points)


func _build_sides() -> void:
	var body := MeshBuilder.new()
	var arch := MeshBuilder.new()
	var gaps := MeshBuilder.new()
	for side: float in [-1.0, 1.0]:
		_side_patch(body, side, nose_z + CORNER, cowl_z, 54, 0.0, 1.0)
		_side_patch(body, side, door_end_z + 0.01, tail_z - CORNER, 60, 0.0, 0.0, 1.0)
		_side_gap(gaps, side, cowl_z + 0.005)
		_side_gap(gaps, side, door_end_z + 0.005)
		var sill := PackedVector3Array()
		for i in 9:
			var z := lerpf(cowl_z, door_end_z, i / 8.0)
			sill.append(Vector3(side * (_side_x(sill_y, z) - 0.004), sill_y - 0.002, z))
		_gap(gaps, sill, 0.007)
		for span: Vector2 in [Vector2(nose_z + CORNER, cowl_z), Vector2(deck_z, tail_z - CORNER)]:
			var edge := PackedVector3Array()
			for i in 13:
				var z := lerpf(span.x, span.y, i / 12.0)
				edge.append(Vector3(side * (_side_x(_belt(z), z) - 0.003), _belt(z), z))
			_gap(gaps, edge)
		# Turned-in wheel arch lips
		for axle: float in [_config.front_axle_z, _config.rear_axle_z]:
			var lip := PackedVector3Array()
			for i in 33:
				var angle := lerpf(-0.05, PI + 0.05, i / 32.0)
				var at := Vector2(axle + cos(angle) * arch_radius, maxf(wheel_y + sin(angle) * arch_radius, sill_y))
				lip.append(Vector3(side * (_side_x(at.y, at.x) - 0.004), at.y, at.x))
			body.tube(lip, 0.009, 7)
			arch.patch(func(u: float, v: float) -> Vector3:
				var angle := lerpf(-0.12, PI + 0.12, u)
				var z: float = axle + cos(angle) * arch_radius
				var y := wheel_y + sin(angle) * arch_radius
				return Vector3(side * lerpf(_side_x(y, z), 0.5, v), y, z), 24, 1)
			arch.patch(func(u: float, v: float) -> Vector3:
				var angle := lerpf(-0.12, PI + 0.12, u)
				return Vector3(side * 0.5, wheel_y + sin(angle) * arch_radius * v, axle + cos(angle) * arch_radius * v), 24, 1)
		# Rubbing strip and sill
		arch.patch(func(u: float, v: float) -> Vector3:
			var z := lerpf(door_end_z + 0.02, 0.78, u)
			var y := lerpf(0.5, 0.54, v)
			return Vector3(side * (_side_x(y, z) + 0.008), y, z), 6, 1)
	body.instance(_paint, self, "BodySides")
	gaps.instance(_seal, self, "PanelGaps")
	arch.instance(_black, self, "WheelArches")


## Half the width of the front and rear where they meet the sides.
func _face_half() -> float:
	return half_width - 0.045


## How far the front and rear bulge outwards at a given x; negative where they wrap around.
func _bow(x: float) -> float:
	var t := minf(absf(x) / _face_half(), 1.0)
	return BOW - (BOW + CORNER) * (1.0 - pow(1.0 - pow(t, 3.2), 1.0 / 3.2))


## A point on the front (direction -1) or rear (+1), `push` metres in front of the surface.
func _face_point(x: float, y: float, direction: float, push := 0.0) -> Vector3:
	var end := nose_z if direction < 0.0 else tail_z
	var t := minf(absf(x) / _face_half(), 1.0)
	var edge := _side_x(y, end - direction * CORNER)
	# Around the corner the push turns to the side
	var turn := t * t * t * t * t * t
	return Vector3(signf(x) * (t * edge + push * turn), y, end + direction * (_bow(x) - _lean(y) + push * (1.0 - 0.8 * turn)))


func _fascia(builder: MeshBuilder, direction: float, y0: float, y1: float, x0: float, x1: float, push := 0.0) -> void:
	var w := _face_half()
	var from := asin(clampf(x0 / w, -1.0, 1.0))
	var to := asin(clampf(x1 / w, -1.0, 1.0))
	builder.patch(func(u: float, v: float) -> Vector3:
		return _face_point(sin(lerpf(from, to, u)) * w, lerpf(y0, y1, v), direction, push),
			clampi(ceili(absf(to - from) / 0.07), 3, 44), clampi(ceili((y1 - y0) / 0.04), 1, 14))


## The painted panel itself; its upper edge meets the hood or trunk.
func _face_panel(builder: MeshBuilder, direction: float) -> void:
	var w := _face_half()
	builder.patch(func(u: float, v: float) -> Vector3:
		var x := sin(lerpf(-PI * 0.5, PI * 0.5, u)) * w
		return _face_point(x, lerpf(sill_y, _face_top(x, direction), v), direction), 48, 18)


func _face_top(x: float, direction: float) -> float:
	var z := (nose_z if direction < 0.0 else tail_z) + direction * (_bow(x) - LEAN)
	return _belt(z) + 0.028 * (1.0 - pow(minf(absf(x) / _face_half(), 1.0), 3.0)) - 0.004


## Rectangular lamp: dark frame and clear cover around whatever is put into `inside`.
func _lamp(inside: MeshBuilder, direction: float, y0: float, y1: float, x0: float, x1: float, covered := true) -> void:
	var out := signf(x1 - x0)
	_fascia(inside, direction, y0, y1, x0, x1, 0.007)
	if covered:
		_fascia(_lens, direction, y0, y1, x0, x1, 0.016)
	for edge: Array in [[y0 - 0.007, y0 + 0.002, x0 - out * 0.007, x1 + out * 0.007], [y1 - 0.002, y1 + 0.007, x0 - out * 0.007, x1 + out * 0.007],
			[y0, y1, x0 - out * 0.007, x0 + out * 0.002], [y0, y1, x1 - out * 0.002, x1 + out * 0.007]]:
		_fascia(_bezel, direction, edge[0], edge[1], edge[2], edge[3], 0.018)


## Round lamp with a bowl, a domed cover and a ring.
func _round_lamp(inside: MeshBuilder, x: float, y: float, radius: float) -> void:
	var at := _face_point(x, y, -1.0, 0.018)  # clear of the panel behind it
	inside.lathe(PackedVector2Array([Vector2(0, 0.0), Vector2(radius * 0.4, 0.002), Vector2(radius * 0.8, 0.012), Vector2(radius, 0.026)]), at, Vector3.FORWARD, 28)
	_lens.lathe(PackedVector2Array([Vector2(radius, 0.024), Vector2(radius * 0.7, 0.037), Vector2(radius * 0.35, 0.043), Vector2(0, 0.045)]), at, Vector3.FORWARD, 28)
	_bezel.lathe(PackedVector2Array([Vector2(radius * 1.16, -0.03), Vector2(radius * 1.15, 0.012), Vector2(radius * 1.08, 0.031), Vector2(radius * 0.99, 0.026)]), at, Vector3.FORWARD, 32)


func _headlight(builder: MeshBuilder, side: float) -> void:
	_lamp(builder, -1.0, 0.56, 0.71, side * 0.39, side * 0.6)


func _grille(dark: MeshBuilder, chrome: MeshBuilder) -> void:
	_fascia(dark, -1.0, 0.55, 0.72, -0.37, 0.37, 0.004)
	for i in 5:
		var y := 0.572 + i * 0.03
		_fascia(chrome, -1.0, y, y + 0.007, -0.36, 0.36, 0.014)
	for edge: Array in [[0.546, 0.555, -0.375, 0.375], [0.716, 0.725, -0.375, 0.375], [0.55, 0.72, -0.377, -0.368], [0.55, 0.72, 0.368, 0.377]]:
		_fascia(chrome, -1.0, edge[0], edge[1], edge[2], edge[3], 0.018)
	chrome.cylinder(_face_point(0.0, 0.636, -1.0, 0.018), Vector3.FORWARD, 0.03, 0.012, 24)


func _build_fascias() -> void:
	var body := MeshBuilder.new()
	var dark := MeshBuilder.new()
	var chrome := MeshBuilder.new()
	_lens = MeshBuilder.new()
	_bezel = MeshBuilder.new()
	var gaps := MeshBuilder.new()
	for direction: float in [-1.0, 1.0]:
		_face_panel(body, direction)
		var line := PackedVector3Array()
		for i in 25:
			var x := sin(lerpf(-1.5, 1.5, i / 24.0)) * _face_half()
			line.append(_face_point(x, _face_top(x, direction), direction, -0.002))
		_gap(gaps, line)
	gaps.instance(_seal, self, "LidGaps")
	_fascia(dark, -1.0, 0.262, 0.31, -0.4, 0.4, 0.003)  # air intake below the bumper
	_grille(dark, chrome)
	# Bumpers wrap around the corners
	var bumpers: Array[Array] = []
	for front: bool in [true, false]:
		var bumper := MeshBuilder.new()
		var z := nose_z if front else tail_z
		var direction := -1.0 if front else 1.0
		var section := PackedVector2Array([Vector2(-0.02, -0.078), Vector2(0.03, -0.078), Vector2(0.05, -0.068), Vector2(0.056, -0.05),
				Vector2(0.056, 0.045), Vector2(0.05, 0.062), Vector2(0.03, 0.07), Vector2(-0.02, 0.07)])
		bumper.patch(func(u: float, v: float) -> Vector3:
			var at := section[roundi(v * 7.0)]
			return _face_point(sin(lerpf(-PI * 0.5, PI * 0.5, u)) * _face_half(), 0.39 + at.y, direction, at.x), 48, 7)
		var bumper_node := bumper.instance(_paint if painted_bumpers else _black, self, "FrontBumper" if front else "RearBumper")
		var strip := MeshBuilder.new()
		_fascia(strip, direction, 0.383, 0.401, -0.95 * _face_half(), 0.95 * _face_half(), 0.0595)
		strip.instance(_chrome if bright_trim else _black, bumper_node, "Strip")
		bumpers.append([bumper_node])
		register(&"front_bumper" if front else &"rear_bumper", bumpers[-1], self, Vector3(0, 0.39, z + direction * 0.1), Vector3(1.1, 0.16, 0.2))
	body.instance(_paint, self, "Fascias")
	dark.instance(_black, self, "Grille")
	if not chrome.is_empty():
		chrome.instance(_chrome, self, "GrilleBars")

	tail_material = MeshBuilder.glow(Color(0.65, 0.03, 0.02), 0.0)
	brake_material = MeshBuilder.glow(Color(0.8, 0.05, 0.03), 0.0)
	reverse_material = MeshBuilder.glow(Color(0.85, 0.85, 0.85), 0.0)
	var tail := MeshBuilder.new()
	var brakes := MeshBuilder.new()
	var reverse := MeshBuilder.new()
	var blinker_nodes := []
	for side: float in [-1.0, 1.0]:
		var bulb := MeshBuilder.glow(Color(1.0, 0.96, 0.85), 0.0)  # a mirror that lights up
		bulb.albedo_color = Color(0.85, 0.86, 0.88)
		bulb.metallic = 0.9
		bulb.roughness = 0.16
		Surfaces.add_bumps(bulb, &"ribs", 0.7)
		headlight_materials.append(bulb)
		var head := MeshBuilder.new()
		_headlight(head, side)
		var head_node := head.instance(bulb, self, "Headlight")
		register(&"headlight_left" if side < 0.0 else &"headlight_right", [head_node], self,
				Vector3(side * 0.5, 0.635, nose_z - 0.06), Vector3(0.22, 0.17, 0.14))
		_lamp(tail, 1.0, 0.59, 0.685, side * 0.47, side * 0.715, false)
		_lamp(brakes, 1.0, 0.685, 0.77, side * 0.47, side * 0.715, false)
		_lamp(reverse, 1.0, 0.59, 0.77, side * 0.4, side * 0.46, false)
		var amber := MeshBuilder.glow(Color(1.0, 0.45, 0.03), 0.0)
		indicator_materials.append(amber)
		var blinkers := MeshBuilder.new()
		_blinker(blinkers, side)
		_lamp(blinkers, 1.0, 0.77, 0.82, side * 0.47, side * 0.715, false)
		blinker_nodes.append(blinkers.instance(amber, self, "Indicators"))
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(side * 0.5, 0.64, nose_z - 0.12)
		lamp.rotation.x = deg_to_rad(-3.5)
		lamp.spot_range = 45.0
		lamp.spot_angle = 32.0
		lamp.light_energy = 9.0
		lamp.light_color = Color(1.0, 0.93, 0.8)
		lamp.visible = false
		add_child(lamp)
		headlight_lamps.append(lamp)
	register(&"indicators", blinker_nodes, self, Vector3(-0.67, 0.635, nose_z - 0.03), Vector3(0.12, 0.17, 0.12))
	register(&"tail_lights", [tail.instance(tail_material, self, "TailLights"),
			brakes.instance(brake_material, self, "BrakeLights"), reverse.instance(reverse_material, self, "ReverseLights")],
			self, Vector3(-0.58, 0.69, tail_z + 0.05), Vector3(0.28, 0.2, 0.14))

	for lamp_material: StandardMaterial3D in [tail_material, brake_material, reverse_material, indicator_materials[0], indicator_materials[1]]:
		lamp_material.clearcoat_enabled = true
		lamp_material.clearcoat = 1.0
		lamp_material.clearcoat_roughness = 0.05
		Surfaces.add_bumps(lamp_material, &"ribs", 0.8)
	_lens.instance(_clear, self, "LampCovers")
	_bezel.instance(_chrome if bright_trim else _seal, self, "LampFrames")

	for front: bool in [true, false]:
		var plate := MeshBuilder.new()
		plate.box(Vector3(0, 0.4, nose_z - 0.135) if front else Vector3(0, 0.66, tail_z + 0.08), Vector3(0.42, 0.1, 0.01))
		var plate_node := plate.instance(MeshBuilder.material(Color(0.85, 0.85, 0.8), 0.5), self, "Plate")
		if front:
			bumpers[0].append(plate_node)
		var text := Label3D.new()
		text.text = _config.plate
		text.font_size = 64
		text.pixel_size = 0.0011
		text.modulate = Color(0.05, 0.05, 0.08)
		text.outline_size = 0
		text.position = Vector3(0, 0.4, nose_z - 0.142) if front else Vector3(0, 0.66, tail_z + 0.087)
		text.rotation.y = PI if front else 0.0
		plate_node.add_child(text)


func _blinker(builder: MeshBuilder, side: float) -> void:
	_lamp(builder, -1.0, 0.56, 0.71, side * 0.614, side * 0.735, false)


## A point on the hood (direction -1) or trunk (+1): t = -1..1 across, v = 0 at the hinge, 1 at the outer edge.
func _lid_place(t: float, v: float, hinge: float, direction: float) -> Vector3:
	var end := (nose_z if direction < 0.0 else tail_z) + direction * (_bow(t * _face_half()) - LEAN + 0.006)
	var z := lerpf(hinge, end, v)
	var y := _belt(z)
	var sculpt := 0.009 * smoothstep(0.62, 0.52, absf(t)) * smoothstep(0.0, 0.12, v) * smoothstep(1.0, 0.8, v)
	return Vector3(t * (_side_x(y, z) - 0.007), y + 0.028 * (1.0 - pow(absf(t), 3.0)) + sculpt, z)


func _lid_skin(builder: MeshBuilder, hinge: float, direction: float, columns: int, rows: int) -> void:
	var across := func(u: float) -> float: return -direction * sin(lerpf(-PI * 0.5, PI * 0.5, u))
	builder.patch(func(u: float, v: float) -> Vector3: return _lid_place(across.call(u), v, hinge, direction), columns, rows)
	builder.patch(func(u: float, v: float) -> Vector3:  # rolled edge
		return _lid_place(across.call(u), 1.0, hinge, direction) + Vector3(0, -0.02 * v, -direction * 0.012 * v * v), columns, 2)


func _lid_point(u: float, v: float, z0: float, z1: float) -> Vector3:
	var z := lerpf(z0, z1, v)
	var y := _belt(z)
	var w := _side_x(y, z) - 0.004
	var t := u * 2.0 - 1.0
	return Vector3(t * w, y + 0.028 * (1.0 - pow(absf(t), 3.0)), z)


func _build_lids() -> void:
	var hood := HingedPanel.new()
	hood.name = "Hood"
	hood.position = Vector3(0, _belt(cowl_z), cowl_z)
	add_child(hood)
	hood.setup("hood", Vector3(deg_to_rad(56), 0, 0), Vector3(1.4, 0.2, 1.15), Vector3(0, -0.02, -0.62))
	hood.grips = [Vector3(-0.28, 0, nose_z - cowl_z + 0.02), Vector3(0.28, 0, nose_z - cowl_z + 0.02)]
	var skin := MeshBuilder.new()
	skin.offset = hood.position
	_lid_skin(skin, cowl_z - 0.01, -1.0, 36, 24)
	skin.instance(_paint, hood, "Skin")
	var liner := MeshBuilder.new()
	liner.offset = hood.position
	liner.patch(func(u: float, v: float) -> Vector3:
		return _lid_point(0.08 + u * 0.84, v, nose_z + 0.1, cowl_z - 0.08) - Vector3(0, 0.02, 0), 10, 6)
	liner.instance(_trim, hood, "Liner")
	panels[&"hood"] = hood
	register(&"hood", [hood], self, Vector3(0, 0.92, cowl_z - 0.02), Vector3(0.9, 0.12, 0.14))

	var trunk := HingedPanel.new()
	trunk.name = "Trunk"
	trunk.position = Vector3(0, _belt(deck_z), deck_z)
	add_child(trunk)
	trunk.setup("trunk", Vector3(deg_to_rad(-68), 0, 0), Vector3(1.4, 0.2, tail_z - deck_z + 0.02), Vector3(0, -0.02, (tail_z - deck_z) * 0.5 + 0.05))
	trunk.grips = [Vector3(-0.28, 0, tail_z - deck_z), Vector3(0.28, 0, tail_z - deck_z)]
	var deck := MeshBuilder.new()
	deck.offset = trunk.position
	_lid_skin(deck, deck_z + 0.01, 1.0, 36, 16)
	deck.instance(_paint, trunk, "Skin")
	panels[&"trunk"] = trunk
	register(&"trunk", [trunk], self, Vector3(0, 0.95, deck_z + 0.03), Vector3(0.9, 0.12, 0.14))


# --- Doors and greenhouse ---------------------------------------------------

func _rail(z: float, side: float) -> Vector3:
	return Vector3(side * rail_x, roof_y, z)


func _belt_point(z: float, side: float) -> Vector3:
	return Vector3(side * (_side_x(_belt(z), z) - 0.015), _belt(z), z)


## A point on the glass house: v = 0 at the belt line, 1 at the roof, slightly rounded in between.
func _upper(z_low: float, z_high: float, v: float, side: float, out := 0.0) -> Vector3:
	var p := _belt_point(z_low, side).lerp(_rail(z_high, side), v)
	return p + Vector3(side * (0.018 * sin(PI * v) + out), 0, 0)


## Pillar or window frame between two lines on the glass house. Lines are [z at the belt, z at the roof].
func _pillar(builder: MeshBuilder, side: float, a: Vector2, b: Vector2, out := 0.0, v0 := 0.0, v1 := 1.0, thick := 0.03) -> void:
	builder.patch(func(u: float, v: float) -> Vector3:
		var across := clampf(u * 5.0 - 1.0, 0.0, 3.0) / 3.0
		var deep := thick if u < 0.1 or u > 0.9 else (0.003 if across < 0.1 or across > 0.9 else 0.0)
		return _upper(lerpf(a.x, b.x, across), lerpf(a.y, b.y, across), lerpf(v0, v1, v), side, out - deep), 5, 9)


## Frame along the belt line or the roof, between two heights.
func _rail_frame(builder: MeshBuilder, side: float, a: Vector2, b: Vector2, v0: float, v1: float, out := 0.0, thick := 0.03) -> void:
	builder.patch(func(u: float, v: float) -> Vector3:
		var up := clampf(v * 4.0 - 1.0, 0.0, 2.0) * 0.5
		var deep := thick if v < 0.1 or v > 0.9 else 0.0
		return _upper(lerpf(a.x, b.x, u), lerpf(a.y, b.y, u), lerpf(v0, v1, up), side, out - deep), 8, 4)


## Pane with its black rubber, between two lines on the glass house.
func _pane(pane: MeshBuilder, rubber: MeshBuilder, side: float, a: Vector2, b: Vector2, v0 := 0.02, v1 := 0.94) -> void:
	pane.patch(func(u: float, v: float) -> Vector3:
		return _upper(lerpf(a.x, b.x, u if side > 0.0 else 1.0 - u), lerpf(a.y, b.y, u if side > 0.0 else 1.0 - u), lerpf(v0, v1, v), side, -0.012), 6, 8)
	var wide := 0.014
	_pillar(rubber, side, a, a + Vector2(wide, wide), -0.006, v0, v1, 0.012)
	_pillar(rubber, side, b - Vector2(wide, wide), b, -0.006, v0, v1, 0.012)
	_rail_frame(rubber, side, a, b, v0, v0 + 0.04, -0.006, 0.012)
	_rail_frame(rubber, side, a, b, v1 - 0.035, v1, -0.006, 0.012)


func _build_doors() -> void:
	for side: float in [-1.0, 1.0]:
		var is_driver := side == driver_side
		var door := HingedPanel.new()
		door.name = "DriverDoor" if is_driver else "PassengerDoor"
		door.position = Vector3(side * (0.77 + _wide), 0.6, cowl_z + 0.02)
		add_child(door)
		door.setup("door", Vector3(0, side * deg_to_rad(62), 0), Vector3(0.2, 0.95, 1.05), Vector3(side * -0.03, 0.15, 0.55))
		door.grips = [Vector3(side * 0.03, 0.2, door_end_z - cowl_z - 0.16)]
		panels[&"driver_door" if is_driver else &"passenger_door"] = door
		register(&"door_left" if side < 0.0 else &"door_right", [door], self, Vector3(side * (0.78 + _wide), 0.65, cowl_z + 0.05), Vector3(0.2, 0.5, 0.14))
		if is_driver:
			driver_door = door

		var skin := MeshBuilder.new()
		skin.offset = door.position
		_side_patch(skin, side, cowl_z + 0.01, door_end_z, 14)
		var front := Vector2(cowl_z + 0.066, roof_front_z + 0.045)
		var back := Vector2(door_end_z - 0.002, door_end_z - 0.004)
		_pillar(skin, side, front, front + Vector2(0.03, 0.026))
		_pillar(skin, side, back - Vector2(0.03, 0.03), back)
		_rail_frame(skin, side, front, back, 0.93, 0.985)
		skin.instance(_paint, door, "Skin")

		var card := MeshBuilder.new()
		card.offset = door.position
		_side_patch(card, side, cowl_z + 0.03, door_end_z - 0.02, 8, 0.07)
		card.quad(_belt_point(cowl_z + 0.02, side), _belt_point(door_end_z, side),
				_belt_point(door_end_z, side) - Vector3(side * 0.06, 0, 0), _belt_point(cowl_z + 0.02, side) - Vector3(side * 0.06, 0, 0))
		card.rounded(Vector3(side * (0.67 + _wide), 0.68, 0.0), Vector3(0.07, 0.06, 0.38), 0.025)
		card.rounded(Vector3(side * (0.695 + _wide), 0.42, 0.0), Vector3(0.05, 0.14, 0.62), 0.02)
		card.patch(func(u: float, v: float) -> Vector3:
			var z := lerpf(cowl_z + 0.02, door_end_z - 0.01, u)
			var y := lerpf(0.5, 0.54, v)
			return Vector3(side * (_side_x(y, z) + 0.008), y, z), 8, 1)
		card.instance(_trim, door, "Trim")

		var handle := MeshBuilder.new()
		handle.offset = door.position
		var grip := _side_x(0.77, 0.3)
		handle.rounded(Vector3(side * (grip + 0.012), 0.774, 0.3), Vector3(0.018, 0.026, 0.13), 0.008)
		handle.cylinder(Vector3(side * (grip + 0.004), 0.774, 0.2), Vector3.RIGHT, 0.011, 0.008, 14)
		handle.instance(_chrome, door, "Handle")

		var window := MeshBuilder.new()
		window.offset = door.position
		var rubber := MeshBuilder.new()
		rubber.offset = door.position
		_pane(window, rubber, side, front + Vector2(0.027, 0.023), back - Vector2(0.027, 0.027))
		rubber.instance(_seal, door, "WindowSeal")
		var belt_trim := MeshBuilder.new()
		belt_trim.offset = door.position
		_belt_strip(belt_trim, side, cowl_z + 0.05, door_end_z - 0.002)
		belt_trim.instance(_chrome if bright_trim else _black, door, "BeltTrim")
		glass[&"window_left" if side < 0.0 else &"window_right"] = window.instance(_glass, door, "Window")
		register(&"window_left" if side < 0.0 else &"window_right", [], door,
				Vector3(side * (0.7 + _wide), (0.83 + roof_y) * 0.5, 0.05) - door.position, Vector3(0.14, 0.24, 0.4))

		var mirror := MeshBuilder.new()
		mirror.offset = door.position
		mirror.rounded(Vector3(side * (0.87 + _wide), 0.99, cowl_z + 0.19), Vector3(0.18, 0.12, 0.08), 0.02)
		mirror.rounded(Vector3(side * (0.77 + _wide), 0.95, cowl_z + 0.2), Vector3(0.09, 0.035, 0.05), 0.014)
		register(&"mirror_left" if side < 0.0 else &"mirror_right", [mirror.instance(_black, door, "Mirror")], door,
				Vector3(side * (0.87 + _wide), 0.99, cowl_z + 0.2) - door.position, Vector3(0.2, 0.14, 0.12))
		var mirror_glass := MeshBuilder.new()
		mirror_glass.offset = door.position
		mirror_glass.box(Vector3(side * (0.87 + _wide), 0.99, cowl_z + 0.232), Vector3(0.15, 0.09, 0.004))
		glass[&"mirror_left" if side < 0.0 else &"mirror_right"] = \
				mirror_glass.instance(MeshBuilder.material(Color(0.8, 0.85, 0.9), 0.03, 1.0), door, "MirrorGlass")
		if side == driver_side:
			mirror_mounts[1] = {
				"glass": glass[&"mirror_left" if side < 0.0 else &"mirror_right"],
				"at": Transform3D(Basis.IDENTITY, Vector3(side * (0.87 + _wide), 0.99, cowl_z + 0.2355) - door.position),
				"size": Vector2(0.15, 0.09),
			}


## Thin bright strip where the windows meet the body.
func _belt_strip(builder: MeshBuilder, side: float, z0: float, z1: float) -> void:
	var points := PackedVector3Array()
	for i in 9:
		points.append(_belt_point(lerpf(z0, z1, i / 8.0), side) + Vector3(side * 0.006, 0.002, 0))
	builder.tube(points, 0.007, 6)


func _build_cabin_shell() -> void:
	var paint := MeshBuilder.new()
	var seal := MeshBuilder.new()
	paint.patch(func(u: float, v: float) -> Vector3:
		var t := sin(lerpf(-PI * 0.5, PI * 0.5, u))
		var s := v * 2.0 - 1.0
		var round_edge := 1.0 - pow(absf(t), 4.0)
		# The ends follow the curves of the windows
		var z := lerpf(roof_front_z - 0.05 * (1.0 - t * t), roof_rear_z + 0.04 * (1.0 - t * t), v)
		return Vector3(t * (rail_x + 0.016), roof_y + 0.012 * round_edge + 0.04 * (1.0 - t * t) * (1.0 - 0.4 * s * s), z), 26, 18)
	var pillar_trim := MeshBuilder.new()
	for side: float in [-1.0, 1.0]:
		for lined: Array in [[Vector2(cowl_z - 0.02, roof_front_z - 0.02), Vector2(cowl_z + 0.068, roof_front_z + 0.048)],
				[Vector2(door_end_z - 0.004, door_end_z - 0.006), Vector2(door_end_z + 0.056, door_end_z + 0.05)],
				[Vector2(pillar_z - 0.006, roof_rear_z - 0.106), Vector2(deck_z + 0.004, roof_rear_z + 0.004)]]:
			_pillar(pillar_trim, side, lined[0], lined[1], -0.034, 0.0, 1.0, -0.028)
		var cant := PackedVector3Array()
		for i in 9:
			cant.append(_rail(lerpf(roof_front_z, roof_rear_z, i / 8.0), side) + Vector3(side * -0.004, -0.006, 0))
		paint.tube(cant, 0.021, 12)
		_pillar(paint, side, Vector2(cowl_z - 0.004, roof_front_z - 0.004), Vector2(cowl_z + 0.06, roof_front_z + 0.04))
		_pillar(paint, side, Vector2(door_end_z + 0.004, door_end_z + 0.002), Vector2(door_end_z + 0.05, door_end_z + 0.045))
		_pillar(paint, side, Vector2(pillar_z, roof_rear_z - 0.1), Vector2(deck_z + 0.004, roof_rear_z + 0.004))  # wide rear pillar
		_rail_frame(paint, side, Vector2(door_end_z + 0.04, door_end_z + 0.04), Vector2(pillar_z + 0.01, roof_rear_z - 0.09), 0.93, 1.0)
		var line := PackedVector3Array()
		for i in 9:
			line.append(_upper(lerpf(door_end_z, cowl_z + 0.063, i / 8.0), lerpf(door_end_z, roof_front_z + 0.042, i / 8.0), 0.99, side, 0.001))
		_gap(seal, line, 0.0035)
		for gap: Vector2 in [Vector2(cowl_z + 0.063, roof_front_z + 0.0425), Vector2(door_end_z + 0.001, door_end_z - 0.001)]:
			var up := PackedVector3Array()
			for i in 7:
				up.append(_upper(gap.x, gap.y, i / 6.0, side, -0.002))
			_gap(seal, up, 0.0035)
	# Panel between dashboard and windscreen base, then cowl strip and rear shelf surround
	paint.patch(func(u: float, v: float) -> Vector3:
		var p := _lid_point(u, 0.0, cowl_z + 0.01, cowl_z)
		return Vector3(p.x, lerpf(0.8, p.y, v), p.z), 18, 1)
	paint.patch(func(u: float, v: float) -> Vector3: return _lid_point(u, v, cowl_z - 0.03, cowl_z + 0.03) - Vector3(0, 0.004, 0), 18, 1)
	paint.patch(func(u: float, v: float) -> Vector3: return _lid_point(u, v, deck_z - 0.03, deck_z + 0.03) - Vector3(0, 0.004, 0), 18, 1)
	paint.instance(_paint, self, "Roof")

	var lining := MeshBuilder.new()
	lining.patch(func(u: float, v: float) -> Vector3:
		var t := u * 2.0 - 1.0
		return Vector3(t * rail_x, roof_y - 0.012 + 0.04 * (1.0 - t * t), lerpf(roof_front_z + 0.01, roof_rear_z - 0.01, v)), 8, 2)
	lining.instance(MeshBuilder.material(Color(0.5, 0.48, 0.44), 1.0), self, "Headliner")

	var screen := func(z0: float, z1: float, bow: float) -> Callable:
		return func(u: float, v: float) -> Vector3:
			var t := u * 2.0 - 1.0
			var low := _belt_point(z0, 1.0)
			var p := low.lerp(_rail(z1, 1.0), v)
			return Vector3(t * (p.x + 0.018 * sin(PI * v)), p.y + 0.028 * (1.0 - t * t), p.z + bow * (1.0 - t * t))
	var front: Callable = screen.call(cowl_z, roof_front_z, -0.05)
	for data: Array in [[front, -1.0], [screen.call(deck_z, roof_rear_z, 0.04), 1.0]]:
		var place: Callable = data[0]
		var lift := Vector3(0, 0.002, data[1] * 0.003)
		for part: Array in [[0.0, 0.035, 0.0, 1.0], [0.965, 1.0, 0.0, 1.0], [0.0, 1.0, 0.0, 0.05], [0.0, 1.0, 0.945, 1.0]]:
			seal.patch(func(u: float, v: float) -> Vector3: return place.call(lerpf(part[0], part[1], u), lerpf(part[2], part[3], v)) + lift, 14, 8)
	glass[&"windshield"] = MeshBuilder.new().patch(front, 12, 6).instance(_glass, self, "Windshield")
	glass[&"rear_window"] = MeshBuilder.new().patch(screen.call(deck_z, roof_rear_z, 0.04), 12, 6) \
			.instance(_glass, self, "RearWindow")
	register(&"windshield", [], self, Vector3(0, (0.95 + roof_y) * 0.5, (cowl_z + roof_front_z) * 0.5 - 0.04), Vector3(0.7, 0.22, 0.2))
	register(&"rear_window", [], self, Vector3(0, (0.95 + roof_y) * 0.5, (deck_z + roof_rear_z) * 0.5 + 0.01), Vector3(0.7, 0.2, 0.2))
	dirt_material = MeshBuilder.material(Color(0.36, 0.3, 0.22, 0.0), 1.0)
	dirt_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dirt_material.albedo_texture = CrackTexture.dirt()
	var film := MeshBuilder.new()
	film.offset = Vector3(0, 0, 0.006)
	film.patch(front, 12, 6).instance(dirt_material, self, "WindshieldDirt")
	rain_material = MeshBuilder.material(Color(0.85, 0.9, 0.95, 0.0), 0.2)
	rain_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_material.albedo_texture = CrackTexture.drops()
	var wet := MeshBuilder.new()
	wet.offset = Vector3(0, 0, 0.012)
	wet.patch(front, 12, 6).instance(rain_material, self, "WindshieldRain")
	# Wipers lie in front of the glass: x to the right, y up along the slope
	var low := Vector3(0, _belt(cowl_z), cowl_z)
	var slope := (Vector3(0, roof_y, roof_front_z) - low).normalized()
	for x: float in [-0.12, 0.5]:
		var arm := Node3D.new()
		arm.transform = Transform3D(Basis(Vector3.RIGHT, slope, Vector3.RIGHT.cross(slope)), low + Vector3(x, 0.03, -0.062))
		add_child(arm)
		var blade := MeshBuilder.new()
		blade.box(Vector3(0, 0.11, 0), Vector3(0.012, 0.22, 0.008))
		blade.box(Vector3(0, 0.25, 0), Vector3(0.016, 0.36, 0.014))
		blade.instance(_black, arm, "Wiper")
		arm.rotation.z = deg_to_rad(-88)
		wipers.append(arm)
	var quarter := MeshBuilder.new()
	var trim := MeshBuilder.new()
	for side: float in [-1.0, 1.0]:
		_pane(quarter, seal, side, Vector2(door_end_z + 0.046, door_end_z + 0.041), Vector2(pillar_z + 0.004, roof_rear_z - 0.096))
		_belt_strip(trim, side, door_end_z + 0.004, deck_z - 0.01)
	quarter.instance(_glass, self, "QuarterWindows")
	trim.instance(_chrome if bright_trim else _black, self, "BeltTrim")
	seal.instance(_seal, self, "WindowSeals")
	pillar_trim.instance(_trim, self, "PillarTrim")


# --- Under the skin ---------------------------------------------------------

func _build_underbody() -> void:
	var b := MeshBuilder.new()
	b.box(Vector3(0, 0.235, (nose_z + tail_z) * 0.5), Vector3(1.0, 0.02, tail_z - nose_z - 0.08))
	b.box(Vector3(0, 0.235, -0.1), Vector3(1.46, 0.02, 1.5))
	b.box(Vector3(0, 0.55, cowl_z + 0.02), Vector3(1.44, 0.64, 0.02))  # firewall
	b.box(Vector3(0, 0.6, 0.98), Vector3(1.0, 0.62, 0.02))  # rear bulkhead
	b.box(Vector3(0, 0.92, (0.97 + deck_z) * 0.5), Vector3(1.4, 0.02, deck_z - 0.96))  # parcel shelf
	b.box(Vector3(0, 0.34, (0.97 + tail_z) * 0.5), Vector3(1.0, 0.02, tail_z - 0.99))  # trunk floor
	for z: float in [_config.front_axle_z, _config.rear_axle_z]:
		b.cylinder(Vector3(0, wheel_y, z), Vector3.RIGHT, 0.028, 1.2, 8)
	b.instance(_black, self, "Underbody")

	_build_under_parts()


## Everything that is worked on from below.
func _build_under_parts() -> void:
	var under := Node3D.new()
	under.name = "UnderParts"
	under.transform = under_place
	add_child(under)
	var exhaust := MeshBuilder.new()
	exhaust.tube(PackedVector3Array([Vector3(0.38, 0.21, -0.95), Vector3(0.38, 0.21, tail_z - 0.68)]), 0.02)
	exhaust.cylinder(Vector3(0.38, 0.205, tail_z - 0.53), Vector3.BACK, 0.055, 0.42, 14)
	exhaust.cylinder(Vector3(0.38, 0.22, tail_z - 0.1), Vector3.BACK, 0.022, 0.5, 10)
	_part(&"exhaust", exhaust, _steel, under, Vector3(0.38, 0.2, tail_z - 0.58), Vector3(0.16, 0.14, 0.4))
	var tank := MeshBuilder.new()
	tank.box(Vector3(-0.08, 0.205, 0.72), Vector3(0.66, 0.05, 0.4))
	_part(&"fuel_tank", tank, _black, under, Vector3(-0.08, 0.2, 0.72), Vector3(0.6, 0.1, 0.36))
	var lines := MeshBuilder.new()
	for x: float in [-0.44, -0.415]:
		lines.tube(PackedVector3Array([Vector3(x, 0.215, -1.0), Vector3(x, 0.215, 1.0)]), 0.006, 6)
	_part(&"brake_lines", lines, MeshBuilder.material(Color(0.6, 0.42, 0.2), 0.4, 0.7), under, Vector3(-0.43, 0.215, -0.15), Vector3(0.12, 0.08, 0.5))
	var gears := MeshBuilder.new()
	gears.box(Vector3(0.35, 0.21, -1.22), Vector3(0.24, 0.06, 0.26))
	gears.cylinder(Vector3(0.35, 0.205, -1.08), Vector3.RIGHT, 0.045, 0.2, 12)
	_part(&"transmission", gears, _steel, under, Vector3(0.36, 0.2, -1.22), Vector3(0.2, 0.12, 0.26))
	var bell := MeshBuilder.new()
	bell.box(Vector3(0.18, 0.21, -1.22), Vector3(0.05, 0.05, 0.28))
	_part(&"clutch", bell, _black, under, Vector3(0.18, 0.2, -1.22), Vector3(0.1, 0.12, 0.26))


## Adds a part's mesh and registers it in one go.
func _part(id: StringName, builder: MeshBuilder, mat: Material, parent: Node3D, at: Vector3, size := Vector3.ONE * 0.14) -> Node3D:
	var node := builder.instance(mat, parent, String(id).to_pascal_case())
	register(id, [node], parent, at, size)
	return node


## Wiring, pipes and labels that stay in the bay whatever is taken out.
func _dress_bay(bay: Node3D) -> void:
	var wires := MeshBuilder.new()
	var wall := cowl_z - 0.03
	wires.tube(PackedVector3Array([Vector3(-0.6, 0.8, -1.7), Vector3(-0.61, 0.79, -1.3), Vector3(-0.6, 0.79, wall - 0.1), Vector3(-0.45, 0.8, wall), Vector3(0.0, 0.79, wall), Vector3(0.45, 0.8, wall), Vector3(0.6, 0.79, wall - 0.1), Vector3(0.61, 0.79, -1.3), Vector3(0.6, 0.8, -1.7)]), 0.011, 8)
	for x: float in [-0.3, 0.12, 0.3]:
		wires.tube(PackedVector3Array([Vector3(x, 0.79, wall), Vector3(x + 0.02, 0.74, wall - 0.05), Vector3(x + 0.04, 0.6, wall - 0.06)]), 0.007, 6)
	wires.rounded(Vector3(0.2, 0.76, wall - 0.02), Vector3(0.14, 0.09, 0.05), 0.012)  # fuse box
	wires.lathe(PackedVector2Array([Vector2(0, -0.05), Vector2(0.1, -0.045), Vector2(0.105, 0.0), Vector2(0.1, 0.03), Vector2(0.05, 0.05), Vector2(0.03, 0.08), Vector2(0, 0.08)]), Vector3(-0.45, 0.66, wall - 0.06), Vector3.FORWARD, 28)  # brake booster
	wires.instance(_seal, bay, "Wiring")
	_build_cowl(bay)
	var pipes := MeshBuilder.new()
	for i in 2:
		pipes.tube(PackedVector3Array([Vector3(-0.45, 0.67 - i * 0.02, -0.92), Vector3(-0.53, 0.68 - i * 0.02, -0.98), Vector3(-0.505, 0.7 - i * 0.02, -1.25), Vector3(-0.505, 0.6 - i * 0.02, -1.6)]), 0.004, 6)
	pipes.instance(_chrome, bay, "Pipes")
	var labels := MeshBuilder.new()
	labels.tinted(Color(0.88, 0.86, 0.8)).box(Vector3(0.2, 0.808, wall - 0.02), Vector3(0.09, 0.003, 0.03))
	labels.instance(MeshBuilder.painted(0.6), bay, "Labels")


func _build_cowl(bay: Node3D) -> void:
	var panel := MeshBuilder.new()  # the wall below the windscreen, seen with the hood open
	panel.patch(func(u: float, v: float) -> Vector3:
		var p := _lid_point(u, 0.0, cowl_z - 0.034, cowl_z)
		return Vector3(p.x * 0.985, lerpf(0.72, p.y - 0.012, v), p.z), 18, 1)
	panel.instance(_black, bay, "Cowl")


func _build_engine_bay() -> void:
	var bay := Node3D.new()
	bay.name = "EngineBay"
	bay.transform = bay_place
	add_child(bay)
	var walls := MeshBuilder.new()
	for side: float in [-1.0, 1.0]:
		walls.box(Vector3(side * 0.57, 0.62, -1.3), Vector3(0.12, 0.3, 1.1))
		walls.cylinder(Vector3(side * 0.53, 0.76, _config.front_axle_z), Vector3.UP, 0.09, 0.06)  # strut towers
		walls.lathe(PackedVector2Array([Vector2(0.075, 0.03), Vector2(0.06, 0.045), Vector2(0.03, 0.05), Vector2(0.03, 0.07), Vector2(0, 0.07)]), Vector3(side * 0.53, 0.76, _config.front_axle_z), Vector3.UP, 20)
	if inner_wings:
		walls.instance(_black, bay, "InnerWings")
	_dress_bay(bay)

	# Parts bolted to the engine hang on its node, so they come out together with it.
	var engine := Node3D.new()
	engine.name = "Engine"
	bay.add_child(engine)
	register(&"engine", [engine], bay, Vector3(-0.05, 0.6, -1.2), Vector3(0.4, 0.2, 0.2))
	var block := MeshBuilder.new()
	block.box(Vector3(-0.05, 0.45, -1.22), Vector3(0.5, 0.34, 0.3))
	block.box(Vector3(0.3, 0.4, -1.22), Vector3(0.24, 0.24, 0.26))
	block.cylinder(Vector3(-0.35, 0.42, -1.22), Vector3.RIGHT, 0.085, 0.04)
	# Cylinder head, flanges, ribs, cooling fins of the gearbox, belt and pulleys
	block.box(Vector3(-0.05, 0.605, -1.22), Vector3(0.53, 0.05, 0.27))
	block.box(Vector3(-0.05, 0.575, -1.22), Vector3(0.54, 0.012, 0.31))
	for i in 7:
		block.box(Vector3(-0.27 + i * 0.075, 0.44, -1.375), Vector3(0.012, 0.24, 0.014))
	for i in 6:
		block.box(Vector3(0.22 + i * 0.036, 0.4, -1.22), Vector3(0.01, 0.26, 0.28))
	for i in 5:
		block.cylinder(Vector3(-0.26 + i * 0.105, 0.638, -1.335), Vector3.UP, 0.011, 0.014, 6)
	block.instance(_steel, engine, "EngineBlock")
	var belt := MeshBuilder.new()
	belt.tube(PackedVector3Array([Vector3(-0.375, 0.34, -1.2), Vector3(-0.375, 0.42, -1.305), Vector3(-0.375, 0.6, -1.468), Vector3(-0.375, 0.645, -1.43), Vector3(-0.375, 0.645, -1.2),
			Vector3(-0.375, 0.6, -1.14), Vector3(-0.375, 0.42, -1.135), Vector3(-0.375, 0.34, -1.2)]), 0.007, 6)
	belt.instance(_seal, engine, "Belt")
	# Intake runners towards the firewall, exhaust manifold towards the radiator
	var manifold := MeshBuilder.new()
	for i in 4:
		var x := -0.215 + i * 0.11
		manifold.tube(PackedVector3Array([Vector3(x, 0.6, -1.09), Vector3(x, 0.63, -1.03), Vector3(lerpf(x, 0.03, 0.4), 0.66, -0.98)]), 0.02, 10)
	manifold.tube(PackedVector3Array([Vector3(-0.17, 0.665, -0.975), Vector3(0.16, 0.665, -0.975)]), 0.033, 14)
	manifold.instance(_alloy, engine, "Intake")
	var hot := MeshBuilder.new()
	for i in 4:
		var x := -0.225 + i * 0.09
		hot.tube(PackedVector3Array([Vector3(x, 0.52, -1.37), Vector3(x, 0.5, -1.43), Vector3(lerpf(x, -0.09, 0.5), 0.42, -1.45), Vector3(-0.09, 0.33, -1.43)]), 0.017, 10)
	hot.instance(Surfaces.make(&"metal", Color(0.36, 0.24, 0.17), false, 0.5, 1.0), engine, "ExhaustManifold")
	var alternator := MeshBuilder.new()
	alternator.cylinder(Vector3(-0.35, 0.6, -1.42), Vector3.RIGHT, 0.045, 0.04)
	alternator.cylinder(Vector3(-0.27, 0.6, -1.42), Vector3.RIGHT, 0.06, 0.11)
	_part(&"alternator", alternator, _chrome, engine, Vector3(-0.29, 0.61, -1.42))
	var pump := MeshBuilder.new()
	pump.cylinder(Vector3(-0.36, 0.58, -1.2), Vector3.RIGHT, 0.06, 0.05)
	pump.cylinder(Vector3(-0.33, 0.58, -1.2), Vector3.RIGHT, 0.035, 0.09)
	_part(&"water_pump", pump, _steel, engine, Vector3(-0.36, 0.59, -1.2), Vector3(0.12, 0.14, 0.14))
	var starter := MeshBuilder.new()
	starter.cylinder(Vector3(0.27, 0.56, -1.42), Vector3.RIGHT, 0.042, 0.17)
	starter.cylinder(Vector3(0.25, 0.62, -1.42), Vector3.RIGHT, 0.022, 0.1)
	_part(&"starter", starter, _steel, engine, Vector3(0.27, 0.58, -1.42), Vector3(0.18, 0.14, 0.12))
	var plugs := MeshBuilder.new()
	for i in 4:
		var x := -0.18 + i * 0.09
		plugs.cylinder(Vector3(x, 0.62, -1.385), Vector3(0, 0.35, -1), 0.013, 0.06, 8)
		plugs.tube(PackedVector3Array([Vector3(x, 0.63, -1.41), Vector3(x, 0.7, -1.4), Vector3(x + 0.03, 0.71, -1.3)]), 0.006, 6)
	_part(&"spark_plugs", plugs, MeshBuilder.material(Color(0.62, 0.25, 0.08), 0.6), engine, Vector3(-0.04, 0.65, -1.4), Vector3(0.3, 0.1, 0.08))
	var pan := MeshBuilder.new()
	pan.box(Vector3(-0.1, 0.21, -1.24), Vector3(0.36, 0.07, 0.24))
	_part(&"oil_pan", pan, _steel, engine, Vector3(-0.12, 0.2, -1.28), Vector3(0.3, 0.12, 0.18))
	var plug := MeshBuilder.new()
	plug.cylinder(Vector3(-0.06, 0.2, -1.105), Vector3.BACK, 0.016, 0.03, 6)
	plug.instance(_chrome, engine, "DrainPlug")
	drain_point = [engine, Vector3(-0.06, 0.19, -1.08), Vector3(0.12, 0.1, 0.1)]
	var oil_filter := MeshBuilder.new()
	oil_filter.cylinder(Vector3(-0.31, 0.215, -1.1), Vector3.UP, 0.042, 0.09, 14)
	_part(&"oil_filter", oil_filter, MeshBuilder.material(Color(0.85, 0.4, 0.05), 0.5), engine, Vector3(-0.31, 0.2, -1.1), Vector3(0.12, 0.12, 0.12))
	var rack := MeshBuilder.new()
	rack.tube(PackedVector3Array([Vector3(-0.42, 0.56, -0.86), Vector3(0.2, 0.56, -0.86)]), 0.026, 10)
	_part(&"steering", rack, _steel, bay, Vector3(-0.2, 0.57, -0.86), Vector3(0.34, 0.12, 0.1))
	var cover := MeshBuilder.new()
	cover.rounded(Vector3(-0.05, 0.655, -1.22), Vector3(0.48, 0.075, 0.2), 0.022)
	for i in 4:
		cover.rounded(Vector3(0.02, 0.693, -1.285 + i * 0.043), Vector3(0.28, 0.012, 0.014), 0.005, Basis.IDENTITY, 2)
	var bolts := MeshBuilder.new()
	for x: float in [-0.26, -0.05, 0.16]:
		for z: float in [-1.312, -1.128]:
			bolts.cylinder(Vector3(x, 0.642, z), Vector3.UP, 0.009, 0.022, 6)
	bolts.instance(_chrome, engine, "CoverBolts")
	cover.instance(MeshBuilder.material(Color(0.12, 0.2, 0.42), 0.5, 0.3), engine, "ValveCover")
	var cap := MeshBuilder.new()
	var oil_cap := MeshBuilder.new()
	oil_cap.cylinder(Vector3(-0.2, 0.705, -1.22), Vector3.UP, 0.034, 0.035)
	oil_cap.instance(_black, engine, "OilCap")
	cap.cylinder(Vector3(0.42, 0.775, -1.6), Vector3.UP, 0.03, 0.025)
	cap.cylinder(Vector3(-0.45, 0.775, -0.86), Vector3.UP, 0.026, 0.025)
	cap.cylinder(Vector3(0.34, 0.53, -1.22), Vector3.UP, 0.024, 0.03)
	cap.cylinder(Vector3(-0.42, 0.8, -1.62), Vector3.UP, 0.03, 0.025)
	cap.cylinder(Vector3(0, 0.755, -1.77), Vector3.UP, 0.028, 0.025)
	cap.instance(_black, bay, "Caps")
	var dipstick := MeshBuilder.new()
	dipstick.tube(PackedVector3Array([Vector3(0.1, 0.5, -1.4), Vector3(0.1, 0.72, -1.42)]), 0.005)
	dipstick.tube(PackedVector3Array([Vector3(0.1, 0.72, -1.42), Vector3(0.08, 0.75, -1.42), Vector3(0.1, 0.78, -1.42), Vector3(0.12, 0.75, -1.42), Vector3(0.1, 0.72, -1.42)]), 0.006)
	dipstick_node = dipstick.instance(MeshBuilder.material(Color(0.95, 0.75, 0.05), 0.5), engine, "Dipstick")
	dipstick_point = [engine, Vector3(0.1, 0.75, -1.42), Vector3.ONE * 0.1]
	var filter := MeshBuilder.new()
	filter.lathe(PackedVector2Array([Vector2(0.1, -0.04), Vector2(0.128, -0.035), Vector2(0.13, -0.02), Vector2(0.126, 0.012), Vector2(0.134, 0.015), Vector2(0.134, 0.024), Vector2(0.12, 0.035),
			Vector2(0.095, 0.036), Vector2(0.088, 0.029), Vector2(0.04, 0.029), Vector2(0.034, 0.036), Vector2(0, 0.036)]), Vector3(0.03, 0.75, -1.08), Vector3.UP, 36)
	filter.tube(PackedVector3Array([Vector3(0.12, 0.745, -1.16), Vector3(0.2, 0.74, -1.28), Vector3(0.22, 0.72, -1.4)]), 0.032, 14)
	_part(&"air_filter", filter, _black, engine, Vector3(0.05, 0.77, -1.06), Vector3(0.24, 0.1, 0.2))

	var battery := MeshBuilder.new()
	battery.rounded(Vector3(0.38, 0.65, -0.94), Vector3(0.24, 0.16, 0.17), 0.01, Basis.IDENTITY, 2)
	battery.rounded(Vector3(0.38, 0.738, -0.94), Vector3(0.246, 0.024, 0.176), 0.006, Basis.IDENTITY, 2)
	for i in 6:
		battery.cylinder(Vector3(0.335 + (i % 3) * 0.045, 0.752, -0.965 + (i / 3) * 0.05), Vector3.UP, 0.01, 0.008, 12)
	var battery_nodes := [battery.instance(MeshBuilder.material(Color(0.07, 0.07, 0.08), 0.6), bay, "Battery")]
	register(&"battery", battery_nodes, bay, Vector3(0.38, 0.72, -0.94), Vector3(0.24, 0.16, 0.17))
	for data: Array in [[0.3, Color(0.7, 0.05, 0.05)], [0.46, Color(0.05, 0.05, 0.05)]]:
		var x: float = data[0]
		var lead := MeshBuilder.new()
		lead.cylinder(Vector3(x, 0.765, -0.94), Vector3.UP, 0.014, 0.03, 10)
		lead.tube(PackedVector3Array([Vector3(x, 0.77, -0.94), Vector3(x, 0.79, -1.02), Vector3(x - 0.05, 0.62, -1.12)]), 0.009)
		battery_nodes.append(lead.instance(MeshBuilder.material(data[1], 0.6), bay, "BatteryLead"))

	var radiator := MeshBuilder.new()
	radiator.box(Vector3(0, 0.55, -1.77), Vector3(0.62, 0.36, 0.05))
	for i in 24:
		radiator.box(Vector3(-0.29 + i * 0.0252, 0.55, -1.742), Vector3(0.005, 0.32, 0.012))
	var radiator_node := radiator.instance(_steel, bay, "Radiator")
	var hoses := MeshBuilder.new()
	hoses.tube(PackedVector3Array([Vector3(-0.22, 0.7, -1.75), Vector3(-0.23, 0.72, -1.62), Vector3(-0.2, 0.66, -1.48), Vector3(-0.18, 0.6, -1.36)]), 0.022, 10)
	hoses.tube(PackedVector3Array([Vector3(0.24, 0.42, -1.75), Vector3(0.26, 0.4, -1.6), Vector3(0.2, 0.4, -1.38)]), 0.022, 10)
	register(&"radiator", [radiator_node, hoses.instance(_rubber, bay, "Hoses")], bay, Vector3(0.1, 0.7, -1.76), Vector3(0.4, 0.16, 0.12))
	var tanks := MeshBuilder.new()
	tanks.rounded(Vector3(-0.42, 0.7, -1.62), Vector3(0.14, 0.17, 0.16), 0.028)
	tanks.rounded(Vector3(0.42, 0.68, -1.6), Vector3(0.13, 0.17, 0.18), 0.028)
	tanks.rounded(Vector3(-0.45, 0.72, -0.86), Vector3(0.1, 0.09, 0.1), 0.02)  # brake fluid
	for tank_at: Vector3 in [Vector3(-0.42, 0.7, -1.62), Vector3(0.42, 0.68, -1.6)]:
		tanks.rounded(tank_at, Vector3(0.144, 0.012, 0.184), 0.005, Basis.IDENTITY, 2)  # moulding seam
	var plastic := MeshBuilder.material(Color(0.74, 0.75, 0.68), 0.45)
	plastic.rim_enabled = true
	plastic.rim = 0.3
	tanks.instance(plastic, bay, "Tanks")

	var cap_size := Vector3(0.12, 0.1, 0.12)
	fill_points = {
		&"engine_oil": [engine, Vector3(-0.2, 0.72, -1.22), cap_size],
		&"coolant": [bay, Vector3(-0.42, 0.81, -1.62), cap_size],
		&"washer_fluid": [bay, Vector3(0.42, 0.785, -1.6), cap_size],
		&"brake_fluid": [bay, Vector3(-0.45, 0.785, -0.86), cap_size],
		&"transmission_fluid": [bay, Vector3(0.34, 0.55, -1.22), cap_size],
		&"fuel": [self, fuel_at + Vector3(_wide, 0, 0), Vector3(0.1, 0.16, 0.16)],
	}
	_build_trunk_parts()


func _build_trunk_parts() -> void:
	var supply := MeshBuilder.new()
	var pump_z := deck_z + 0.02
	supply.cylinder(Vector3(-0.28, 0.4, pump_z), Vector3.UP, 0.06, 0.1, 16)
	supply.tube(PackedVector3Array([Vector3(-0.28, 0.46, pump_z), Vector3(-0.2, 0.47, pump_z - 0.12), Vector3(-0.2, 0.36, pump_z - 0.27)]), 0.01)
	var holder := Node3D.new()
	holder.name = "TrunkParts"
	holder.position = pump_at
	add_child(holder)
	_part(&"fuel_pump", supply, _steel, holder, Vector3(-0.28, 0.42, pump_z), Vector3(0.2, 0.18, 0.2))
	_build_fuel_flap()


func _build_fuel_flap() -> void:
	var flap := MeshBuilder.new()
	flap.box(Vector3(_side_x(0.74, 1.5), 0.74, 1.5), Vector3(0.01, 0.13, 0.13))
	flap.instance(_paint, self, "FuelFlap")


# --- Interior ---------------------------------------------------------------

func _build_interior() -> void:
	var dash := MeshBuilder.new()
	dash.patch(func(u: float, v: float) -> Vector3:
		var angle := lerpf(-0.6, PI * 0.5, v)
		return Vector3(lerpf(-0.71, 0.71, u), 0.78 + sin(angle) * 0.12, -0.56 + cos(angle) * 0.13), 4, 8)
	dash.quad(Vector3(-0.72, 0.9, -0.7), Vector3(0.72, 0.9, -0.7), Vector3(0.71, 0.9, -0.55), Vector3(-0.71, 0.9, -0.55))
	dash.rounded(Vector3(0, 0.55, -0.5), Vector3(0.3, 0.36, 0.2), 0.03)
	dash.rounded(Vector3(0, 0.3, 0.1), Vector3(0.18, 0.12, 1.2), 0.03)
	dash.rounded(Vector3(-driver_side * 0.36, 0.69, -0.47), Vector3(0.4, 0.13, 0.12), 0.025)  # glove box
	dash.tube(PackedVector3Array([Vector3(0, 0.34, -0.12), Vector3(0, 0.55, -0.16)]), 0.009)
	dash.cylinder(Vector3(0, 0.57, -0.163), Vector3.UP, 0.024, 0.05, 12)
	dash.tube(PackedVector3Array([Vector3(0, 0.37, 0.3), Vector3(0, 0.45, 0.08)]), 0.016)
	var sx := driver_side * 0.34
	dash.rounded(Vector3(sx, 0.94, -0.53), Vector3(0.48, 0.028, 0.18), 0.012)  # cluster hood
	for i in 3:
		dash.box(Vector3(sx - 0.12 + i * 0.12, 0.36, -0.6), Vector3(0.06, 0.09, 0.015), Basis(Vector3.RIGHT, 0.4))
	dash.instance(_trim, self, "Dashboard")

	var radio := MeshBuilder.new()
	radio.box(Vector3(0, 0.66, -0.398), Vector3(0.19, 0.055, 0.01))
	for i in 4:
		radio.box(Vector3(-0.24 + i * 0.16, 0.79, -0.428), Vector3(0.11, 0.05, 0.012))
	radio.instance(_black, self, "RadioAndVents")

	var seats := MeshBuilder.new()
	var posts := MeshBuilder.new()
	for side: float in [-1.0, 1.0]:
		var recline := Basis(Vector3.RIGHT, 0.22)
		var x := side * 0.34
		seats.rounded(Vector3(x, 0.46, 0.12), Vector3(0.36, 0.15, 0.5), 0.05, Basis(Vector3.RIGHT, 0.08))
		seats.rounded(Vector3(x, 0.76, 0.4), Vector3(0.34, 0.56, 0.12), 0.05, recline)
		for edge: float in [-1.0, 1.0]:  # side bolsters
			seats.rounded(Vector3(x + edge * 0.195, 0.475, 0.12), Vector3(0.085, 0.17, 0.48), 0.04, Basis(Vector3.RIGHT, 0.08) * Basis(Vector3.BACK, edge * 0.15))
			seats.rounded(Vector3(x + edge * 0.18, 0.74, 0.385), Vector3(0.085, 0.46, 0.14), 0.04, recline)
			posts.cylinder(Vector3(x + edge * 0.05, 1.03, 0.463), recline.y, 0.006, 0.12, 8)
		seats.rounded(Vector3(x, 1.11, 0.48), Vector3(0.25, 0.16, 0.09), 0.04, recline)
	seats.rounded(Vector3(0, 0.46, 0.76), Vector3(1.05, 0.14, 0.4), 0.05)
	for x: float in [-0.35, 0.0, 0.35]:
		seats.rounded(Vector3(x, 0.72, 0.92), Vector3(0.355, 0.44, 0.12), 0.05, Basis(Vector3.RIGHT, 0.15))
	posts.instance(_chrome, self, "HeadrestPosts")
	seats.instance(_fabric, self, "Seats")

	# Rear-view mirror housing
	var mirror := MeshBuilder.new()
	var aim := Basis(Vector3.UP, driver_side * 0.25)
	mirror.box(Vector3(0, roof_y - 0.045, roof_front_z), Vector3(0.19, 0.052, 0.018), aim)
	mirror.instance(_black, self, "RearViewMirror")
	var mirror_glass := MeshBuilder.new()
	mirror_glass.box(Vector3(0, roof_y - 0.045, roof_front_z) + aim.z * 0.01, Vector3(0.18, 0.042, 0.002), aim)
	mirror_mounts[0] = {
		"glass": mirror_glass.instance(MeshBuilder.material(Color(0.8, 0.85, 0.9), 0.03, 1.0), self, "RearViewMirrorGlass"),
		"at": Transform3D(aim, Vector3(0, roof_y - 0.045, roof_front_z) + aim.z * 0.0125),
		"size": Vector2(0.18, 0.042),
	}

	var column := Node3D.new()
	column.position = Vector3(sx, 0.83, -0.29)
	column.rotation.x = deg_to_rad(-24)
	add_child(column)
	steering_wheel = Node3D.new()
	steering_wheel.name = "SteeringWheel"
	column.add_child(steering_wheel)
	var ring := PackedVector3Array()
	for i in 33:
		var a := i * TAU / 32.0
		ring.append(Vector3(cos(a), sin(a), 0) * 0.175)
	var wheel := MeshBuilder.new()
	wheel.tube(ring, 0.013, 8)
	for a: float in [0.0, PI, -PI * 0.5]:
		wheel.box(Vector3(cos(a), sin(a), 0) * 0.095, Vector3(0.16, 0.032, 0.01), Basis(Vector3.BACK, a))
	wheel.cylinder(Vector3(0, 0, 0.004), Vector3.BACK, 0.05, 0.03, 18)
	wheel.instance(MeshBuilder.material(Color(0.075, 0.075, 0.08), 0.6), steering_wheel, "Rim")


func _build_instruments() -> void:
	var sx := driver_side * 0.34
	speed_needle = _dial(Vector3(sx + 0.062, 0.862, -0.423), 0.058, range(0, int(speed_max) + 1, 20 if speed_max <= 180.0 else 40), "km/h")
	rpm_needle = _dial(Vector3(sx - 0.062, 0.862, -0.423), 0.058, range(0, 9), "x1000")
	fuel_needle = _dial(Vector3(sx + 0.153, 0.868, -0.42), 0.031, ["E", "", "F"], "FUEL")
	temperature_needle = _dial(Vector3(sx - 0.153, 0.868, -0.42), 0.031, ["C", "", "H"], "TEMP")
	register(&"instruments", [speed_needle, rpm_needle, fuel_needle, temperature_needle].map(
			func(needle: Node3D) -> Node3D: return needle.get_parent()), self, Vector3(sx, 0.87, -0.42), Vector3(0.4, 0.14, 0.12))


func _dial(center: Vector3, radius: float, labels: Array, unit: String) -> Node3D:
	const RADIUS := 0.068  # drawn at this size, then scaled
	var steps := labels.size() - 1
	var dial := Node3D.new()
	dial.position = center
	dial.rotation.x = deg_to_rad(-18)
	dial.scale = Vector3.ONE * radius / RADIUS
	add_child(dial)
	var face := MeshBuilder.new()
	face.cylinder(Vector3.ZERO, Vector3.BACK, RADIUS, 0.006, 32)
	face.instance(MeshBuilder.material(Color(0.015, 0.015, 0.018), 0.6), dial, "Face")
	var ink := MeshBuilder.material(Color(0.95, 0.95, 0.9), 0.8)
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ticks := MeshBuilder.new()
	for i in steps * 2 + 1:
		var a := PI * 0.5 + NEEDLE_START - NEEDLE_SWEEP * i / (steps * 2.0)
		var direction := Vector3(cos(a), sin(a), 0)
		var length := 0.01 if i % 2 == 0 else 0.006
		ticks.box(direction * (RADIUS - 0.004 - length * 0.5) + Vector3(0, 0, 0.004), Vector3(length, 0.0014, 0.001), Basis(Vector3.BACK, a))
		if i % 2 == 0:
			_dial_text(dial, str(labels[i / 2]), direction * 0.044 + Vector3(0, 0, 0.005), 0.00023)
	ticks.instance(ink, dial, "Ticks")
	_dial_text(dial, unit, Vector3(0, -0.026, 0.005), 0.0002)
	var needle := Node3D.new()
	needle.position.z = 0.007
	dial.add_child(needle)
	var pointer := MeshBuilder.new()
	pointer.box(Vector3(0, 0.022, 0), Vector3(0.0026, 0.064, 0.001))
	pointer.cylinder(Vector3.ZERO, Vector3.BACK, 0.006, 0.003, 12)
	var red := MeshBuilder.material(Color(1.0, 0.25, 0.08), 0.8)
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pointer.instance(red, needle, "Pointer")
	return needle


func _dial_text(parent: Node3D, value: String, at: Vector3, pixel: float) -> void:
	var text := Label3D.new()
	text.text = value
	text.font_size = 48
	text.pixel_size = pixel
	text.outline_size = 0
	text.position = at
	parent.add_child(text)


# --- Wheels -----------------------------------------------------------------

func _build_wheels() -> void:
	var r := _config.wheel_radius
	var tire := MeshBuilder.new()
	# Bead, bulging sidewall with a rim protector, shoulder, and a tread with four grooves
	var outline := PackedVector2Array([Vector2(r * 0.64, 0.066), Vector2(r * 0.665, 0.077), Vector2(r * 0.69, 0.079), Vector2(r * 0.7, 0.083), Vector2(r * 0.8, 0.088),
			Vector2(r * 0.88, 0.087), Vector2(r * 0.94, 0.081), Vector2(r * 0.975, 0.072), Vector2(r * 0.99, 0.062)])
	for groove: float in [0.042, 0.015]:
		for point: Array in [[1.0, 0.0035], [0.978, 0.0028], [0.978, -0.0028], [1.0, -0.0035]]:
			outline.append(Vector2(r * point[0], groove + point[1]))
	var profile := PackedVector2Array()
	for i in outline.size():
		profile.append(outline[i] * Vector2(1, -1))
	outline.reverse()
	profile.append_array(outline)
	tire.patch(func(u: float, v: float) -> Vector3:
		var at := profile[roundi(v * (profile.size() - 1))]
		return Vector3(at.y, cos(u * TAU) * at.x, sin(u * TAU) * at.x), 48, profile.size() - 1)
	tire.bevel = 0.0
	for i in 60:  # shoulder blocks
		var a := i * TAU / 60.0
		for edge: float in [-1.0, 1.0]:
			tire.box(Vector3(edge * 0.066, cos(a) * (r * 0.984), sin(a) * (r * 0.984)), Vector3(0.024, 0.008, 0.017), Basis(Vector3.RIGHT, a) * Basis(Vector3.BACK, -edge * 0.45))
	var tire_mesh := tire.mesh(_rubber)
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var node := Node3D.new()
		node.name = "Wheel%d" % i
		add_child(node)
		wheel_nodes.append(node)
		var tire_node := MeshInstance3D.new()
		tire_node.mesh = tire_mesh
		node.add_child(tire_node)
		var axis := Vector3.RIGHT * side
		var rim := MeshBuilder.new()
		# Barrel with a rolled lip
		rim.lathe(PackedVector2Array([Vector2(r * 0.6, -0.075), Vector2(r * 0.55, -0.05), Vector2(r * 0.55, 0.035), Vector2(r * 0.605, 0.05), Vector2(r * 0.62, 0.066),
				Vector2(r * 0.655, 0.074), Vector2(r * 0.665, 0.07), Vector2(r * 0.64, 0.062)]), Vector3.ZERO, axis, 40)
		if alloy_wheels:
			_spokes(rim, side, r)
		else:
			_steel_disc(rim, side, r)
		rim.instance(_alloy if alloy_wheels else _wheel_paint(), node, "Rim")
		var details := MeshBuilder.new()
		for n in 4:
			var a := n * TAU / 4.0 + PI / 4.0
			details.cylinder(Vector3(side * 0.05, cos(a) * r * 0.2, sin(a) * r * 0.2), axis, 0.009, 0.016, 6)
		details.lathe(PackedVector2Array([Vector2(r * 0.13, 0.044), Vector2(r * 0.125, 0.06), Vector2(r * 0.09, 0.066), Vector2(0, 0.067)]), Vector3.ZERO, axis, 24)
		details.instance(_chrome, node, "Nuts")
		var dark := MeshBuilder.new()  # what can be seen between the spokes when the brake is out of sight
		dark.cylinder(Vector3(side * -0.055, 0, 0), axis, r * 0.55, 0.004, 28)
		dark.instance(_black, node, "RimBack")
		_build_hub(i, side)


static func _wheel_paint() -> StandardMaterial3D:
	return MeshBuilder.material(Color(0.5, 0.51, 0.53), 0.35, 0.6)


## Five twin spokes, thicker at the hub.
func _spokes(rim: MeshBuilder, side: float, r: float) -> void:
	for n in 10:
		var a := (n / 2) * TAU / 5.0 + (0.19 if n % 2 else -0.19)
		var lean := 0.1 if n % 2 else -0.1
		rim.patch(func(u: float, v: float) -> Vector3:
			var angle := u * TAU
			var cross := Vector2(signf(cos(angle)) * pow(absf(cos(angle)), 0.6), signf(sin(angle)) * pow(absf(sin(angle)), 0.6))
			var out := lerpf(r * 0.14, r * 0.63, v)
			var across := cross.x * lerpf(0.017, 0.0125, v) * (1.0 + 0.6 * pow(v, 8.0))
			var deep := 0.036 + 0.022 * v * v + cross.y * lerpf(0.016, 0.01, v)
			var turn := a + lean * (1.0 - v)
			var radial := Vector2(cos(turn), sin(turn)) * out + Vector2(-sin(turn), cos(turn)) * across
			return Vector3(side * deep, radial.x, radial.y), 10, 8)
	rim.lathe(PackedVector2Array([Vector2(r * 0.27, 0.02), Vector2(r * 0.27, 0.04), Vector2(r * 0.24, 0.047), Vector2(0, 0.047)]), Vector3.ZERO, Vector3.RIGHT * side, 28)


## Pressed steel wheel: a raised ring with holes, a dished centre.
func _steel_disc(rim: MeshBuilder, side: float, r: float) -> void:
	var axis := Vector3.RIGHT * side
	const HOLES := 10
	rim.patch(func(u: float, v: float) -> Vector3:
		var angle := u * TAU
		var hole := pow(maxf(0.0, cos(angle * HOLES)), 3.0) * smoothstep(0.0, 0.45, v) * smoothstep(1.0, 0.55, v)
		var out := lerpf(r * 0.34, r * 0.56, v)
		return Vector3(side * (0.03 + 0.026 * sin(PI * minf(v * 0.8 + 0.1, 1.0)) - 0.03 * hole), cos(angle) * out, sin(angle) * out), 120, 10)
	rim.lathe(PackedVector2Array([Vector2(r * 0.345, 0.036), Vector2(r * 0.3, 0.03), Vector2(r * 0.27, 0.034), Vector2(r * 0.15, 0.044), Vector2(0, 0.046)]), Vector3.ZERO, axis, 36)


## Brakes and suspension behind a wheel. Axle-wide parts are worked on from the left.
func _build_hub(index: int, side: float) -> void:
	var hub := Node3D.new()
	hub.name = "Hub%d" % index
	add_child(hub)
	hub_nodes.append(hub)
	var axis := Vector3.RIGHT * side
	var corner := ComponentCatalog.CORNERS[index]
	var axle := "front" if index < 2 else "rear"
	var r := _config.wheel_radius
	var studs := MeshBuilder.new()
	studs.cylinder(Vector3(side * 0.0, 0, 0), axis, 0.05, 0.05, 14)
	for n in 4:
		var a := n * TAU / 4.0 + PI / 4.0
		studs.cylinder(Vector3(side * 0.03, cos(a) * 0.035, sin(a) * 0.035), axis, 0.006, 0.03, 6)
	studs.instance(_black, hub, "Studs")
	var disc := MeshBuilder.new()
	disc.cylinder(Vector3(side * -0.02, 0, 0), axis, r * 0.55, 0.02, 28)
	var disc_node := disc.instance(_steel, hub, "Disc")
	var caliper := MeshBuilder.new()
	caliper.box(Vector3(side * -0.02, 0.09, 0.115), Vector3(0.07, 0.11, 0.07), Basis(Vector3.RIGHT, -0.9))
	var caliper_node := caliper.instance(_black, hub, "Caliper")
	var strut := MeshBuilder.new()
	strut.cylinder(Vector3(side * -0.1, 0.14, 0), Vector3.UP, 0.022, 0.32, 10)
	for n in 6:
		strut.lathe(PackedVector2Array([Vector2(0.045, -0.006), Vector2(0.058, 0), Vector2(0.045, 0.006), Vector2(0.036, 0), Vector2(0.045, -0.006)]),
				Vector3(side * -0.1, 0.13 + n * 0.028, 0), Vector3.UP, 14)
	register(StringName("suspension_" + corner), [strut.instance(MeshBuilder.material(Color(0.1, 0.16, 0.3), 0.5), hub, "Strut")],
			hub, Vector3(side * -0.08, 0.2, -0.02), Vector3(0.16, 0.16, 0.16))
	register(StringName("tire_" + corner), [wheel_nodes[index]], hub, Vector3.ZERO, Vector3(0.24, 0.56, 0.56))
	var pads := StringName("brake_pads_" + axle)
	var discs := StringName("brake_discs_" + axle)
	var pads_place := [hub, Vector3(0, 0.09, 0.115), Vector3(0.12, 0.13, 0.13)]
	var discs_place := [hub, Vector3(0, -0.04, -0.06), Vector3(0.1, 0.18, 0.18)]
	if index % 2 == 0:
		register(pads, [caliper_node], hub, pads_place[1], pads_place[2])
		register(discs, [disc_node], hub, discs_place[1], discs_place[2])
	else:
		other_side_points[pads] = pads_place
		other_side_points[discs] = discs_place
		part_nodes[pads].append(caliper_node)
		part_nodes[discs].append(disc_node)
