class_name CreditsScreen
extends GameScreen
## Names the people whose models and pictures the game uses. The licence of the cars asks for this.
## Opened from the pause menu and returns to it.

signal closed

const DIM := Color(0.7, 0.75, 0.8)
const GOLD := Color(1.0, 0.75, 0.3)
const ARTIST := "Daniel Zhabotinsky"
const ARTIST_PAGE := "https://sketchfab.com/DanielZhabotinsky"
const LICENCE := "CC BY 4.0"
const LICENCE_PAGE := "http://creativecommons.org/licenses/by/4.0/"
const CARS := [  # title, address, car in the game
	["Kiri '86 - Low poly model", "https://sketchfab.com/3d-models/kiri-86-low-poly-model-5c17c582ef9549798f694b660feea42a", "Marlin 1300"],
	["Milano '95 - Low poly model", "https://sketchfab.com/3d-models/milano-95-low-poly-model-122a22d210234596ad23623588d0d166", "Finch 900"],
	["Bokaroo '67 - Low poly model", "https://sketchfab.com/3d-models/bokaroo-67-low-poly-model-22015d1863d6455aa31cfd738b972c50", "Bison 4x4"],
	["Tiara GT '83 Tuned - Low poly model", "https://sketchfab.com/3d-models/tiara-gt-83-tuned-low-poly-model-59a0eaaa2af144b2956957e7032d0221", "Harrier GT"],
	["Conquer '89 Pickup - Low poly model", "https://sketchfab.com/3d-models/conquer-89-pickup-low-poly-model-6c48c94be8974dc7a5932f697c0ba68f", "traffic"],
	["Duke '69 - Low Poly Model", "https://sketchfab.com/3d-models/duke-69-low-poly-model-46fed79f600c4fc69e060991f9e3e4f9", "traffic"],
	["Fairheaven LT '80 - Low poly model", "https://sketchfab.com/3d-models/fairheaven-lt-80-low-poly-model-e2678da920cc4be68dbc193727919ffb", "traffic"],
	["Fairheaven SW '84 - Low poly model", "https://sketchfab.com/3d-models/fairheaven-sw-84-low-poly-model-aa0becb6e854422596cac6b21bf79787", "traffic"],
	["Riverside '88 - Low poly model", "https://sketchfab.com/3d-models/riverside-88-low-poly-model-8509a7f82665442592627940b7a1cfab", "traffic"],
	["Sanremo '70 - Low poly model", "https://sketchfab.com/3d-models/sanremo-70-low-poly-model-b2261c471645417a8b7e5882d541c248", "traffic"],
	["Sialia SW '68 - Low poly model", "https://sketchfab.com/3d-models/sialia-sw-68-low-poly-model-eea2291a90f04a4b860c9e74be14f2d6", "traffic"],
	["Ukrainer '79 - Low poly model", "https://sketchfab.com/3d-models/ukrainer-79-low-poly-model-7129af29b710479ca62cd5376fbc4aa4", "traffic"],
]
const CHANGES := "Changed for this game: doors and tailgates cut out so that they open, scaled, sorted into parts, engines and some small parts removed, cabins made lighter, paint, glass and gauges replaced."
const OTHERS := [
	["People and their movements", "Microsoft Rocketbox, (c) 2020 Microsoft, MIT licence: github.com/microsoft/Microsoft-Rocketbox"],
	["Movements for working, kneeling and jumping", "The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217."],
	["Photographed surfaces, props, tools and plants", "polyhaven.com and ambientcg.com, CC0 (public domain)"],
	["Engine", "Godot Engine, (c) 2014-present Godot Engine contributors, MIT licence: godotengine.org"],
]


func _ready() -> void:
	super()
	layer = 11
	_title.text = "Credits"
	var rows := _list(_body, 860, 540)
	_text(rows, "Cars by %s" % ARTIST, 19, GOLD)
	_line(rows, "%s\nLicence of all cars: %s, %s" % [ARTIST_PAGE, LICENCE, LICENCE_PAGE])
	for car: Array in CARS:
		_text(rows, "%s   (%s)" % [car[0], car[2]], 16)
		_line(rows, car[1])
	_line(rows, CHANGES)
	for other: Array in OTHERS:
		_text(rows, other[0], 19, GOLD)
		_line(rows, other[1])


func _line(parent: Control, text: String) -> void:
	var label := _text(parent, text, 13, DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 820
	label.focus_mode = Control.FOCUS_ALL  # so that a gamepad can scroll through the list


func open() -> void:
	super()
	_subtitle.text = "The game is built on the work of these people. Thank you!"


func close() -> void:
	hide()
	closed.emit()
