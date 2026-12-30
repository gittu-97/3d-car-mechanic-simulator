class_name FuelStation
extends Building
## Self-service pumps. Taking a nozzle puts it in the player's hand; the fuel goes into the
## car through its normal filler and is paid for while it flows.

const HOSE := 5.5  ## metres
const PUMPS := [-2.4, 2.4]
const LEAST := 0.5  ## litres one must be able to pay for

signal sold(litres: float)

var price := 160  ## cents per litre
var brand := "FUEL"
var points: Array[Interactable] = []
var _displays: Array[Label3D] = []
var _player: Player = null  ## who has the nozzle
var _nozzle: InventoryItem = null
var _pump := -1
var _last := 0.0
var _litres := 0.0
var _owed := 0.0
var _paid := 0


func _ready() -> void:
	_make_body()
	var white := MeshBuilder.new()
	var red := MeshBuilder.new()
	var dark := MeshBuilder.new()
	var island := MeshBuilder.new()
	var glass := MeshBuilder.new()
	# Canopy on two posts
	for x: float in [-4.4, 4.4]:
		_solid(white, Vector3(x, 2.2, 0), Vector3(0.3, 4.4, 0.3))
	_solid(white, Vector3(0, 4.55, 0), Vector3(12, 0.3, 8))
	for side: float in [-1.0, 1.0]:
		red.box(Vector3(0, 4.62, side * 4.03), Vector3(12.1, 0.55, 0.08))
		red.box(Vector3(side * 6.03, 4.62, 0), Vector3(0.08, 0.55, 8.1))
	_solid(island, Vector3(0, 0.07, 0), Vector3(9.4, 0.14, 1.1))
	for i in PUMPS.size():
		var x: float = PUMPS[i]
		_solid(MeshBuilder.new(), Vector3(x, 0.85, 0), Vector3(0.7, 1.45, 0.42))
		red.rounded(Vector3(x, 0.85, 0), Vector3(0.7, 1.45, 0.42), 0.04)
		white.rounded(Vector3(x, 1.68, 0), Vector3(0.76, 0.2, 0.48), 0.05)
		white.box(Vector3(x, 0.6, 0), Vector3(0.56, 0.62, 0.424))
		dark.box(Vector3(x, 1.25, 0), Vector3(0.52, 0.34, 0.45))
		for side: float in [-1.0, 1.0]:
			dark.box(Vector3(x + 0.38, 1.0, side * 0.1), Vector3(0.07, 0.26, 0.07))
			dark.tube(PackedVector3Array([Vector3(x + 0.4, 0.95, side * 0.1), Vector3(x + 0.55, 0.45, side * 0.14),
					Vector3(x + 0.46, 0.3, side * 0.12), Vector3(x + 0.36, 0.7, side * 0.12)]), 0.014)
			var display := _sign("", Vector3(x, 1.25, side * 0.232), 0.07, Color(0.55, 1.0, 0.6))
			display.rotation.y = 0.0 if side > 0.0 else PI
			_displays.append(display)
		var point := Interactable.create_box(Vector3(0.95, 1.7, 0.8), Vector3(x, 0.95, 0), _prompt.bind(i))
		point.get_detail = func() -> String: return "%s per litre" % Wallet.money(price)
		point.interacted.connect(_use.bind(i))
		add_child(point)
		points.append(point)
	# Kiosk
	_solid(white, Vector3(0, 1.6, -10), Vector3(9, 3.2, 4.5))
	red.box(Vector3(0, 3.1, -7.72), Vector3(9.1, 0.5, 0.1))
	glass.box(Vector3(1.2, 1.55, -7.74), Vector3(5.2, 1.6, 0.06))
	glass.box(Vector3(-2.9, 1.1, -7.74), Vector3(1.1, 2.2, 0.06))
	_sign(brand, Vector3(0, 3.1, -7.65), 0.4)
	# Window bars, door handle, lamps under the canopy, bollards at the island
	for x: float in [-1.4, 0.33, 2.07, 3.8]:
		white.box(Vector3(x, 1.55, -7.72), Vector3(0.07, 1.68, 0.09))
	for y: float in [0.73, 2.37]:
		white.box(Vector3(1.2, y, -7.71), Vector3(5.4, 0.07, 0.12))
	for side: float in [-1.0, 1.0]:
		white.box(Vector3(-2.9 + side * 0.58, 1.12, -7.72), Vector3(0.07, 2.26, 0.09))
		dark.box(Vector3(0, 0.14, -10 + side * 2.26), Vector3(9.04, 0.28, 0.03))
	white.tube(PackedVector3Array([Vector3(-2.48, 0.95, -7.66), Vector3(-2.48, 1.35, -7.66)]), 0.014)
	dark.box(Vector3(0, 3.25, -10), Vector3(9.4, 0.12, 4.9))
	var lamps := MeshBuilder.new()
	for x: float in [-3.0, 0.0, 3.0]:
		for z: float in [-2.2, 2.2]:
			lamps.box(Vector3(x, 4.39, z), Vector3(0.7, 0.03, 0.7))
			white.box(Vector3(x, 4.4, z), Vector3(0.8, 0.04, 0.8))
	lamps.instance(MeshBuilder.glow(Color(0.98, 0.98, 1.0), 1.2), self, "CanopyLamps")
	for x: float in [-4.5, 4.5]:
		for z: float in [-0.35, 0.35]:
			red.cylinder(Vector3(x, 0.45, z), Vector3.UP, 0.05, 0.75, 16)
			white.cylinder(Vector3(x, 0.72, z), Vector3.UP, 0.052, 0.1, 16)
	# Price board at the road
	_solid(dark, Vector3(8.6, 1.5, 8.2), Vector3(0.2, 3.0, 0.2))
	_solid(red, Vector3(8.6, 3.7, 8.2), Vector3(2.4, 1.6, 0.2))
	for side: float in [-1.0, 1.0]:
		var board := _sign("%s\n%s / L" % [brand, Wallet.money(price)], Vector3(8.6, 3.7, 8.2 + side * 0.11), minf(0.48, 4.0 / brand.length()))
		var over := _sign(brand, Vector3(0, 4.62, side * 4.08), 0.42)
		board.rotation.y = 0.0 if side > 0.0 else PI
		over.rotation.y = board.rotation.y
	white.instance(Surfaces.make(&"metal", Color(0.88, 0.89, 0.88), false, 0.0, 0.75), self, "Building")
	red.instance(Surfaces.car_paint(Color(0.6, 0.06, 0.04)), self, "Trim")
	dark.instance(MeshBuilder.material(Color(0.06, 0.06, 0.07), 0.7), self, "Dark")
	island.instance(Surfaces.make(&"concrete", Color(1.1, 1.1, 1.08), false), self, "Island")
	glass.instance(MeshBuilder.material(Color(0.08, 0.11, 0.14), 0.1, 0.5), self, "Glass")
	_show()


func _prompt(pump: int) -> String:
	if _nozzle == null:
		return "take the fuel nozzle"
	return "hang up the nozzle" if pump == _pump else ""


func _use(player: Player, pump: int) -> void:
	if _nozzle:
		hang_up()
		return
	var affordable := float(player.wallet.balance) / price
	if affordable < LEAST:
		player.notify("You cannot pay for any fuel")
		return
	_player = player
	_pump = pump
	_nozzle = InventoryItem.create(InventoryItem.Kind.FLUID, ItemCatalog.NOZZLE)
	_nozzle.litres = minf(_nozzle.litres, affordable)
	_last = _nozzle.litres
	_litres = 0.0
	_owed = 0.0
	_paid = 0
	player.inventory.add(_nozzle)
	player.inventory.hold(_nozzle)
	player.notify("Hold %s at the car's fuel cap to fill up" % GameInput.hint("interact"))
	_show()


func hang_up() -> void:
	if _nozzle == null:
		return
	_meter()
	var item := _nozzle
	_nozzle = null
	_player.inventory.remove(item)
	if _litres > 0.0:
		_player.notify("%.1f L for %s" % [_litres, Wallet.money(_paid)])
		sold.emit(_litres)
	_player = null


func _physics_process(_dt: float) -> void:
	if _nozzle == null:
		return
	_meter()
	var pump := to_global(Vector3(PUMPS[_pump], 0.0, 0.0))
	if _nozzle not in _player.inventory.items or _player.state != Player.State.ON_FOOT \
			or _player.global_position.distance_to(pump) > HOSE:
		hang_up()


func _meter() -> void:
	var used := _last - _nozzle.litres
	if used <= 0.0:
		return
	_last = _nozzle.litres
	_litres += used
	_owed += used * price
	var due := mini(floori(_owed), _player.wallet.balance)
	if due > 0:
		_owed -= due
		_paid += due
		_player.wallet.pay(due, "Fuel", true)
	_show()


func _show() -> void:
	for i in _displays.size():
		_displays[i].text = "%.1f L\n%s" % [_litres, Wallet.money(_paid)] if i / 2 == _pump else "0.0 L\n$0.00"
