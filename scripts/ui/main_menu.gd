class_name MainMenu
extends Node
## The first thing the player sees: continue, new game, a look into the garage, quit.
## The game itself is a scene of its own, which loads the save when it starts.

const GAME := "res://scenes/main.tscn"

## Tests replace this, because it takes the whole tree along.
var enter_game := func() -> void: get_tree().change_scene_to_file(GAME)
var front := CanvasLayer.new()  ## the buttons; hidden while the garage is shown
var garage := GarageScreen.new()
var save := {}  ## what "Continue" would load, empty without a usable save
var continue_button: Button
var new_button: Button
var garage_button: Button
var question: ConfirmationDialog
var _loading: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Unusable files are put aside here already, so the game would not know about them any more
	save = SaveGame.read()
	var back := CanvasLayer.new()
	add_child(back)
	var wall := ColorRect.new()
	wall.color = Color(0.045, 0.055, 0.065)
	wall.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.add_child(wall)
	_loading = Label.new()
	_loading.text = "Loading the city ..."
	_loading.add_theme_font_size_override("font_size", 24)
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_loading.hide()
	back.add_child(_loading)
	add_child(front)
	_build_front(SaveGame.notice)
	garage.save = save
	garage.closed.connect(func() -> void:
		front.show()
		if GameInput.pad_active:
			garage_button.grab_focus())
	add_child(garage)


func _build_front(notice: String) -> void:
	front.layer = 2
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	front.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 420
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)
	_line(box, "Car Mechanic\n& Driving Simulator", 40, Color(1.0, 0.75, 0.3))
	_line(box, GarageScreen.summary(save) if not save.is_empty() else "No saved game yet", 16, Color(0.7, 0.75, 0.8))
	if notice != "":
		_line(box, notice, 16, Color(1.0, 0.55, 0.4))
	continue_button = PauseMenu._button(box, "Continue", start)
	continue_button.disabled = save.is_empty()
	new_button = PauseMenu._button(box, "New game", _new_game)
	garage_button = PauseMenu._button(box, "Garage", _show_garage)
	garage_button.disabled = save.is_empty()
	PauseMenu._button(box, "Quit", func() -> void: get_tree().quit())
	question = ConfirmationDialog.new()
	question.title = "New game"
	question.dialog_text = "Delete your saved progress and start a new game?"
	question.ok_button_text = "Delete and start"
	question.confirmed.connect(func() -> void:
		SaveGame.erase()
		start())
	front.add_child(question)
	MenuFocus.close_by_pad(question)
	front.add_child(MenuFocus.new(front))


func _line(parent: Control, text: String, size_px: int, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)


## Without a usable save there is nothing to lose. Files put aside as unreadable are kept then.
func _new_game() -> void:
	if save.is_empty():
		start()
	else:
		question.popup_centered()
		question.get_cancel_button().grab_focus()  # pressing twice must not delete anything


func _show_garage() -> void:
	front.hide()
	garage.open()


func start() -> void:
	front.hide()
	_loading.show()
	# Building the city stops the picture, so the text has to be on it first
	for i in 2:
		await get_tree().process_frame
	enter_game.call()
