class_name Dealership
extends Building
## Showroom with a sales desk, new cars on display outside and room for deliveries.

signal opened

const SIZE := Vector3(16, 4.2, 9)
const LOT := Vector2(42, 31)  ## the paved area, around the origin
const SHOW_Z := 9.5
const PICKUP_Z := 18.0
const VIEW_RANGE := 110.0  ## display cars are not drawn beyond this

var desk: Interactable
var show_points: Dictionary[StringName, Interactable] = {}


func _ready() -> void:
	PersonModel.clerk(self, Vector3(0.3, 0.0, -2.6), &"business_male_02")
	_make_body()
	var walls := MeshBuilder.new()
	var dark := MeshBuilder.new()
	var trim := MeshBuilder.new()
	var glass := MeshBuilder.new()
	var wood := MeshBuilder.new()
	var h := SIZE * 0.5
	const DOOR := 3.0
	_solid(walls, Vector3(0, h.y, -h.z), Vector3(SIZE.x, SIZE.y, 0.25))
	for side: float in [-1.0, 1.0]:
		_solid(walls, Vector3(side * h.x, h.y, 0), Vector3(0.25, SIZE.y, SIZE.z))
		var width := h.x - DOOR * 0.5
		_solid(glass, Vector3(side * (DOOR * 0.5 + width * 0.5), 1.6, h.z), Vector3(width, 3.2, 0.05))
		for i in 4:
			dark.box(Vector3(side * (DOOR * 0.5 + width * i / 3.0), 1.6, h.z), Vector3(0.1, 3.2, 0.14))
	_solid(trim, Vector3(0, 3.7, h.z), Vector3(SIZE.x + 0.1, 1.0, 0.3))
	_solid(dark, Vector3(0, SIZE.y + 0.1, 0), Vector3(SIZE.x + 0.8, 0.2, SIZE.z + 0.8))
	var title := Signage.name_in_metal("BROADWAY MOTORS", 0.62, 9.0, Color(1.0, 0.97, 0.9))
	title.position = Vector3(0, 3.7, h.z + 0.17)
	add_child(title)
	var tiles := MeshBuilder.new()
	tiles.quad(Vector3(-h.x, 0.012, -h.z), Vector3(h.x, 0.012, -h.z), Vector3(h.x, 0.012, h.z), Vector3(-h.x, 0.012, h.z))
	PlanarMirror.lay(tiles.instance(Surfaces.street(&"concrete", Color(0.8, 0.8, 0.79), false, 1.0, 0.45, 0.2), self, "Floor"))
	_solid(wood, Vector3(0, 0.5, -1.6), Vector3(3.2, 1.0, 0.8))
	dark.box(Vector3(0.7, 1.2, -1.6), Vector3(0.5, 0.34, 0.05))
	dark.box(Vector3(0.7, 1.02, -1.6), Vector3(0.16, 0.05, 0.16))
	for i in 3:
		trim.box(Vector3(-4.5 + i * 4.5, 2.2, -h.z + 0.15), Vector3(2.4, 1.3, 0.04))
	desk = Interactable.create_box(Vector3(3.2, 1.4, 1.1), Vector3(0, 0.8, -1.6), func() -> String: return "talk about cars")
	desk.interacted.connect(func(_player: Node) -> void: opened.emit())
	add_child(desk)
	var light := OmniLight3D.new()
	light.position = Vector3(0, SIZE.y - 0.6, 0)
	light.omni_range = 13.0
	light.light_energy = 1.8
	add_child(light)
	var b := MeshBuilder.new()
	b.tinted(Color(0.88, 0.88, 0.87)).box(Vector3(0, SIZE.y - 0.012, 0), Vector3(SIZE.x - 0.25, 0.02, SIZE.z - 0.25))
	b.tinted(Color(0.08, 0.09, 0.1)).rounded(Vector3(0, 1.015, -1.6), Vector3(3.35, 0.04, 0.95), 0.014)
	b.tinted(Color(0.05, 0.3, 0.32)).box(Vector3(0, 0.62, -1.195), Vector3(3.0, 0.3, 0.012))
	var offers := ["FAIR PRICES", "TRADE-IN WELCOME", "FULL SERVICE"]
	for i in 3:  # framed boards
		var at := Vector3(-4.5 + i * 4.5, 2.2, -h.z + 0.175)
		b.tinted(Color(0.8, 0.8, 0.78))
		for side: float in [-1.0, 1.0]:
			b.box(at + Vector3(side * 1.2, 0, 0), Vector3(0.05, 1.35, 0.03))
			b.box(at + Vector3(0, side * 0.65, 0), Vector3(2.45, 0.05, 0.03))
		_sign(offers[i], at + Vector3(0, 0, 0.002), 0.22)
	for x: float in [-1.75, 1.75]:  # visitors' chairs
		b.tinted(Color(0.16, 0.17, 0.19)).rounded(Vector3(x, 0.46, 0.2), Vector3(0.52, 0.12, 0.52), 0.045)
		b.rounded(Vector3(x, 0.76, 0.44), Vector3(0.5, 0.52, 0.1), 0.045, Basis(Vector3.RIGHT, 0.15))
		for leg: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			b.tinted(Color(0.6, 0.61, 0.62)).cylinder(Vector3(x + leg.x * 0.2, 0.2, 0.2 + leg.y * 0.2), Vector3.UP, 0.014, 0.4, 10)
	b.instance(WorkshopProps.painted(&"plaster", 0.7), self, "Details")
	var panels := MeshBuilder.new()
	for x: float in [-5.0, 0.0, 5.0]:
		for z: float in [-2.2, 1.8]:
			panels.box(Vector3(x, SIZE.y - 0.03, z), Vector3(1.2, 0.03, 0.6))
	panels.instance(MeshBuilder.glow(Color(0.97, 0.98, 1.0), 1.8), self, "LightPanels")
	WorkshopProps.room_light(self, Vector3(0, SIZE.y * 0.5, 0), Vector3(SIZE.x - 0.2, SIZE.y, SIZE.z - 0.2), 0.6)
	walls.instance(Surfaces.make(&"plaster", Color(0.86, 0.86, 0.84)), self, "Walls")
	dark.instance(Surfaces.make(&"metal", Color(0.2, 0.21, 0.23), true, 0.4, 0.7), self, "Dark")
	trim.instance(MeshBuilder.material(Color(0.05, 0.3, 0.32), 0.6), self, "Trim")
	glass.instance(Surfaces.glass(), self, "Panes")
	wood.instance(Surfaces.make(&"wood"), self, "Desk")
	var x := -15.0
	for id: StringName in CarCatalog.IDS:
		_show_car(CarCatalog.config(id), Vector3(x, 0.0, SHOW_Z))
		x += 10.0


## A car body without any simulation, standing on the lot.
func _show_car(config: VehicleConfig, at: Vector3) -> void:
	var stand := Node3D.new()
	stand.position = at
	stand.rotation.y = PI - 0.45
	add_child(stand)
	var look := CarShell.of(config.id).instance(config.paint, config, false)
	stand.add_child(look)
	for node in look.get_children():
		(node as GeometryInstance3D).visibility_range_end = VIEW_RANGE
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.66, 1.35, 3.95)
	node.shape = shape
	node.position.y = 0.7
	body.add_child(node)
	stand.add_child(body)
	var point := Interactable.create_box(Vector3(2.1, 1.6, 4.4), Vector3(0, 0.8, 0), func() -> String: return "ask about the %s" % config.display_name)
	point.get_detail = func() -> String: return "New: %s" % Wallet.money(config.price * 100)
	point.interacted.connect(func(_player: Node) -> void: opened.emit())
	stand.add_child(point)
	show_points[config.id] = point
	var tag := _sign("%s\n$%d" % [config.display_name, config.price], at + Vector3(0, 1.95, 0), 0.24, Color(1.0, 0.95, 0.75))
	tag.outline_size = 10
	tag.visibility_range_end = 45.0


## Where a bought car is handed over; not finite when all places are taken.
func free_spot() -> Transform3D:
	for x: float in [0.0, -7.0, 7.0, -14.0, 14.0]:
		var spot := global_transform * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, 0.02, PICKUP_Z))
		if get_tree().get_nodes_in_group(&"vehicles").all(func(car: Vehicle) -> bool:
				return car.global_position.distance_to(spot.origin) > 4.8):
			return spot
	return Transform3D(Basis.IDENTITY, Vector3.INF)


func is_on_lot(at: Vector3) -> bool:
	var local := to_local(at)
	return absf(local.x) < LOT.x * 0.5 + 2.0 and local.z > -8.0 and local.z < 26.0
