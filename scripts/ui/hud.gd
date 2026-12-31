class_name HUD
extends CanvasLayer
## Crosshair, interaction prompts, notices, key help and the driving gauges.

var player: Player
var prompt_text := ""  ## what is currently shown, also read by tests
var _cross: Label
var _prompt: Label
var _notice: Label
var _help: Label
var jobs: JobManager
var career: Career
var climate: Climate
var horizons: Horizons
var _road := VBoxContainer.new()
var _far: Label
var _bars := {}  ## need -> ProgressBar
var _hurt := ColorRect.new()
var _clock: Label
var _money: Label
var _hands: Label
var _progress: ProgressBar
var _gauges: GaugeCluster
var _notices: Array[Array] = []  ## [text, seconds left], newest last


func _init(p_player: Player) -> void:
	player = p_player


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_cross = _label(root, Control.PRESET_CENTER, 22, HORIZONTAL_ALIGNMENT_CENTER)
	_cross.text = "•"
	_prompt = _label(root, Control.PRESET_CENTER, 22, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.offset_top = 150
	_prompt.offset_bottom = 150
	_prompt.grow_vertical = Control.GROW_DIRECTION_END
	_notice = _label(root, Control.PRESET_CENTER_TOP, 22, HORIZONTAL_ALIGNMENT_CENTER)
	_notice.offset_top = 40
	_notice.grow_vertical = Control.GROW_DIRECTION_END
	_notice.modulate = Color(1.0, 0.8, 0.35)
	_help = _label(root, Control.PRESET_BOTTOM_LEFT, 15, HORIZONTAL_ALIGNMENT_LEFT)
	_help.offset_left = 24
	_help.offset_bottom = -20
	_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help.modulate = Color(1, 1, 1, 0.75)
	_hands = _label(root, Control.PRESET_BOTTOM_RIGHT, 18, HORIZONTAL_ALIGNMENT_RIGHT)
	_hands.offset_right = -24
	_hands.offset_bottom = -20
	_hands.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hands.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_money = _label(root, Control.PRESET_TOP_RIGHT, 20, HORIZONTAL_ALIGNMENT_RIGHT)
	_money.offset_right = -24
	_money.offset_top = 16
	_money.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_money.grow_vertical = Control.GROW_DIRECTION_END
	_clock = _label(root, Control.PRESET_TOP_LEFT, 18, HORIZONTAL_ALIGNMENT_LEFT)
	_clock.offset_left = 24
	_clock.offset_top = 16
	_clock.grow_vertical = Control.GROW_DIRECTION_END
	_build_road(root)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.max_value = 1.0
	_progress.set_anchors_preset(Control.PRESET_CENTER)
	_progress.offset_left = -110
	_progress.offset_right = 110
	_progress.offset_top = 22
	_progress.offset_bottom = 32
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for data: Array in [["background", Color(0, 0, 0, 0.6)], ["fill", Color(1.0, 0.72, 0.2)]]:
		var style := StyleBoxFlat.new()
		style.bg_color = data[1]
		style.set_corner_radius_all(4)
		_progress.add_theme_stylebox_override(data[0], style)
	root.add_child(_progress)
	_gauges = GaugeCluster.new()
	root.add_child(_gauges)
	_gauges.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_gauges.hide()
	player.notice.connect(show_notice)
	player.vehicle_changed.connect(_on_vehicle_changed)
	Settings.changed.connect(_refresh_help)
	GameInput.device_changed.connect(_refresh_help)
	GameInput.bindings_changed.connect(_refresh_help)
	_on_vehicle_changed(null)


## Distance and needs, shown only on the desert road.
func _build_road(root: Control) -> void:
	_hurt.color = Color(0.7, 0.05, 0.02, 0.0)
	_hurt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hurt)
	_road.position = Vector2(24, 100)
	_road.add_theme_constant_override("separation", 3)
	_road.visible = false
	root.add_child(_road)
	_far = _label(_road, Control.PRESET_TOP_LEFT, 18, HORIZONTAL_ALIGNMENT_LEFT)
	for id: StringName in [&"health", &"hunger", &"thirst", &"energy", &"bladder"]:
		var row := HBoxContainer.new()
		_road.add_child(row)
		var word := _label(row, Control.PRESET_TOP_LEFT, 15, HORIZONTAL_ALIGNMENT_LEFT)
		word.text = RoadNeeds.NAMES[id]
		word.custom_minimum_size.x = 62
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(120, 9)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for data: Array in [["background", Color(0, 0, 0, 0.55)], ["fill", Color(0.85, 0.85, 0.8)]]:
			var style := StyleBoxFlat.new()
			style.bg_color = data[1]
			style.set_corner_radius_all(3)
			bar.add_theme_stylebox_override(data[0], style)
		row.add_child(bar)
		_bars[id] = bar


func _show_road(dt: float) -> void:
	_road.visible = horizons != null and horizons.active
	_hurt.color.a = maxf(0.0, _hurt.color.a - 0.5 * dt)
	if not _road.visible:
		return
	_far.text = "%.1f km from the city" % (horizons.distance() / 1000.0)
	for id: StringName in _bars:
		var bar: ProgressBar = _bars[id]
		bar.value = horizons.needs.values[id]
		var bad: bool = bar.value > 80.0 if id == &"bladder" else bar.value < 25.0
		(bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(0.95, 0.32, 0.18) if bad else Color(0.85, 0.85, 0.8)


func flash_hurt(amount: float) -> void:
	_hurt.color.a = clampf(0.15 + amount * 0.012, 0.0, 0.6)


func _label(parent: Control, preset: Control.LayoutPreset, size_px: int, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.set_anchors_preset(preset)
	label.horizontal_alignment = align
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH if align == HORIZONTAL_ALIGNMENT_CENTER else Control.GROW_DIRECTION_END
	label.grow_vertical = Control.GROW_DIRECTION_BOTH
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func show_notice(text: String) -> void:
	_notices = _notices.filter(func(entry: Array) -> bool: return entry[0] != text)
	_notices.append([text, 4.0])
	if _notices.size() > 4:
		_notices.pop_front()


func _on_vehicle_changed(vehicle: Vehicle) -> void:
	_gauges.vehicle = vehicle
	_gauges.visible = vehicle != null
	_cross.visible = vehicle == null
	_refresh_help()


## Names the keys or buttons as they are set now. Actions without one are left out.
func _refresh_help() -> void:
	var lines := [
		[[["move_forward", "move_left", "move_back", "move_right"], "walk"], ["sprint", "sprint"], ["jump", "jump"], ["crouch", "crouch"],
			["interact", "interact / hold to work"], ["use_vehicle", "enter car"]],
		[["inventory", "inventory"], ["inspect", "inspect car"], ["career", "career"], ["perspective", "first / third person"],
			[["item_previous", "item_next"], "switch item"], ["use_item", "use item"]] + ([["relieve", "relieve yourself"]] if horizons and horizons.active else []) + [ ["pause", "menu"]]]
	if player.vehicle:
		var gears := [["gear_up", "drive/reverse"]]
		if Settings.manual_transmission:
			gears = [["gear_up", "gear up"], ["gear_down", "gear down"]] + ([] if Settings.auto_clutch else [["clutch", "clutch"]])
		lines = [
			[[["accelerate", "brake"], "gas/brake"], [["steer_left", "steer_right"], "steer"], ["handbrake", "handbrake"]] + gears + [["ignition", "ignition"]],
			[["camera", "camera"], ["headlights", "lights"], [["indicator_left", "indicator_right"], "indicators"], ["horn", "horn"],
				["wash", "wash windshield"], ["use_vehicle", "get out"], ["pause", "menu"]]]
	_help.text = "\n".join(lines.map(func(line: Array) -> String:
		var parts := line.map(func(entry: Array) -> String:
			return "%s %s" % [GameInput.hints(entry[0] if entry[0] is Array else [entry[0]]), entry[1]])
		return "   ".join(parts.filter(func(part: String) -> bool: return not part.begins_with("- ")))))


func _process(dt: float) -> void:
	for entry in _notices:
		entry[1] -= dt
	_notices = _notices.filter(func(entry: Array) -> bool: return entry[1] > 0.0)
	_notice.text = "\n".join(_notices.map(func(entry: Array) -> String: return entry[0]))
	prompt_text = _current_prompt()
	_prompt.text = prompt_text
	if climate:
		_clock.text = "Day %d   %s\n%s%s" % [climate.day, climate.clock_text(), climate.weather_name(),
				"" if SurfaceMap.wetness < 0.25 else "   Wet roads"]
	_show_road(dt)
	_money.text = Wallet.money(player.wallet.balance)
	if player.wallet.debt > 0:
		_money.text += "\nOn your tab: %s" % Wallet.money(player.wallet.debt)
	if career:
		var level := career.level()
		_money.text += "\nLevel %d" % level
		if level < Career.MAX_LEVEL:
			_money.text += "   %d / %d XP" % [int(career.xp), Career.xp_for(level + 1)]
	if jobs and jobs.active:
		_money.text += "\nJob: %s, %s" % [jobs.active.customer, jobs.active.title().to_lower()]
	var held := player.inventory.held
	_hands.visible = player.state == Player.State.ON_FOOT
	_hands.text = "In hand: %s" % (held.label() if held else "nothing")
	_progress.visible = player.interactor.is_working()
	_progress.value = maxf(player.interactor.progress, 0.0)


func _sentence(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


func _current_prompt() -> String:
	if player.state == Player.State.DRIVING:
		if player.vehicle.engine.state == EngineSim.State.OFF:
			return "Press %s to start the engine" % GameInput.hint("ignition")
		return ""
	if player.state != Player.State.ON_FOOT:
		return ""
	var lines := PackedStringArray()
	var target := player.interactor.current
	if target:
		if target.detail() != "":
			lines.append(target.detail())
		var need := target.needed()
		var reason := target.blocked()
		if reason != "":
			lines.append("%s: %s" % [_sentence(target.prompt()), reason])
		else:
			lines.append("%s %s to %s" % ["Hold" if target.is_held_type() else "Press", GameInput.hint("interact"), target.prompt()])
			if not need.is_empty():
				var have := player.inventory.find(need[0], need[1]) != null
				lines.append(("Uses: %s" if have else "You need: %s") % InventoryItem.name_of(need[0], need[1]))
	var car := player.nearby_vehicle()
	if car and car.jack_corner < 0 and not (target and target.is_held_type()):
		lines.append("Press %s to drive the %s" % [GameInput.hint("use_vehicle"), car.config.display_name])
	return "\n".join(lines)
