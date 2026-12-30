class_name GaugeCluster
extends Control
## Driving HUD: speed, rpm, fuel and temperature arcs, gear, tell-tales and warning lamps.

const START := deg_to_rad(140.0)
const SWEEP := deg_to_rad(260.0)
const INK := Color(0.93, 0.95, 0.97)
const DIM := Color(1, 1, 1, 0.16)
const AMBER := Color(0.98, 0.72, 0.2)
const RED := Color(1.0, 0.28, 0.2)
const GREEN := Color(0.25, 0.95, 0.35)
const BLUE := Color(0.4, 0.7, 1.0)

var vehicle: Vehicle


func _init() -> void:
	custom_minimum_size = Vector2(530, 256)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_dt: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if vehicle == null:
		return
	var config := vehicle.config
	var state := vehicle.condition
	var alive := state.health(&"instruments") > 10.0
	var rpm := vehicle.engine.rpm() if alive else 0.0
	var speed := absf(vehicle.forward_speed()) * 3.6 if alive else 0.0
	var fuel := state.fluid(&"fuel")
	var temperature := state.cooling.temperature
	var rpm_max := ceilf(config.redline_rpm / 1000.0 + 0.5) * 1000.0
	draw_style_box(_backdrop(), Rect2(0, 208, 530, 48))
	_dial(Vector2(400, 108), 92.0, speed / config.speedo_max, roundi(config.speedo_max / 20.0), 1.0, "%d" % roundi(speed) if alive else "--", "km/h", 44)
	_dial(Vector2(212, 122), 74.0, rpm / rpm_max, roundi(rpm_max / 1000.0), config.redline_rpm / rpm_max,
			vehicle.gearbox.label(), "%d rpm" % (roundi(rpm / 10.0) * 10) if alive else "--", 40)
	_small(Vector2(62, 54), fuel.fraction() if alive else 0.0, "%.0f L" % fuel.level if alive else "--", "FUEL",
			RED if state.lamp(&"fuel") else AMBER)
	_small(Vector2(62, 150), (temperature - 40.0) / 90.0 if alive else 0.0, "%.0f°" % temperature if alive else "--", "TEMP",
			RED if state.lamp(&"temperature") else (BLUE if temperature < 70.0 else GREEN))
	_lamps()


func _backdrop() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.03, 0.04, 0.05, 0.72)
	box.set_corner_radius_all(8)
	return box


func _dial(center: Vector2, radius: float, value: float, steps: int, red_from: float, main: String, unit: String, size_px: int) -> void:
	draw_circle(center, radius + 8.0, Color(0.03, 0.04, 0.05, 0.72), true, -1.0, true)
	draw_arc(center, radius - 5.0, START, START + SWEEP, 64, DIM, 7.0, true)
	if red_from < 1.0:
		draw_arc(center, radius - 5.0, START + SWEEP * red_from, START + SWEEP, 24, Color(0.9, 0.15, 0.1, 0.7), 7.0, true)
	var fill := clampf(value, 0.0, 1.0)
	if fill > 0.003:
		draw_arc(center, radius - 5.0, START, START + SWEEP * fill, 64, RED if value > red_from else AMBER, 7.0, true)
	for i in steps + 1:
		var direction := Vector2.from_angle(START + SWEEP * i / steps)
		draw_line(center + direction * (radius - 20.0), center + direction * (radius - 13.0), INK, 2.0, true)
	_text(main, center + Vector2(0, size_px * 0.32), size_px, INK)
	_text(unit, center + Vector2(0, size_px * 0.32 + 21.0), 15, Color(INK, 0.7))


func _small(center: Vector2, value: float, main: String, unit: String, color: Color) -> void:
	draw_circle(center, 46.0, Color(0.03, 0.04, 0.05, 0.72), true, -1.0, true)
	draw_arc(center, 37.0, START, START + SWEEP, 40, DIM, 6.0, true)
	var fill := clampf(value, 0.0, 1.0)
	if fill > 0.005:
		draw_arc(center, 37.0, START, START + SWEEP * fill, 40, color, 6.0, true)
	_text(main, center + Vector2(0, 6), 18, INK)
	_text(unit, center + Vector2(0, 24), 12, Color(INK, 0.7))


func _lamps() -> void:
	var lit := vehicle.indicator if vehicle.indicator_lit() else 0
	var state := vehicle.condition
	var hand := vehicle.parking_brake or vehicle.handbrake > 0.5
	_row(225.0, [["◀", lit == -1, GREEN], ["LIGHTS", vehicle.headlights and state.electrical.powered, BLUE],
			["HANDBRAKE", hand, RED], ["ENGINE OFF", not vehicle.engine.is_running(), RED], ["▶", lit == 1, GREEN]])
	_row(247.0, [["CHECK ENGINE", state.lamp(&"check"), AMBER], ["OIL", state.lamp(&"oil"), RED],
			["BATTERY", state.lamp(&"battery"), RED], ["TEMP", state.lamp(&"temperature"), RED],
			["FUEL", state.lamp(&"fuel"), AMBER], ["BRAKES", state.lamp(&"brakes"), RED]])


func _row(y: float, items: Array) -> void:
	var font := get_theme_default_font()
	var widths: Array[float] = []
	var total := 0.0
	for item: Array in items:
		widths.append(font.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
		total += widths[-1]
	var gap := (size.x - 24.0 - total) / items.size()
	var x := 12.0 + gap * 0.5
	for i in items.size():
		draw_string(font, Vector2(x, y), items[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, items[i][2] if items[i][1] else DIM)
		x += widths[i] + gap


func _text(value: String, center: Vector2, size_px: int, color: Color) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	draw_string(font, center - Vector2(width * 0.5, 0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)
