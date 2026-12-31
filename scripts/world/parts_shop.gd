class_name PartsShop
extends Building
## Walk-in shop. The counter opens the shop screen.

signal opened

const SIZE := Vector3(12, 3.4, 9)
const DOORWAY := 2.4
const WALL := 0.25

var counter: Interactable


func _ready() -> void:
	PersonModel.clerk(self, Vector3(0.9, 0.0, -2.35), &"wood_male_01")
	_make_body()
	var walls := MeshBuilder.new()
	var dark := MeshBuilder.new()
	var blue := MeshBuilder.new()
	var wood := MeshBuilder.new()
	var h := SIZE * 0.5
	_solid(walls, Vector3(0, h.y, -h.z), Vector3(SIZE.x, SIZE.y, WALL))
	for side: float in [-1.0, 1.0]:
		_solid(walls, Vector3(side * h.x, h.y, 0), Vector3(WALL, SIZE.y, SIZE.z))
		# Shop windows: low wall, glass, lintel
		var width := h.x - DOORWAY * 0.5
		var x := side * (DOORWAY * 0.5 + width * 0.5)
		_solid(walls, Vector3(x, 0.4, h.z), Vector3(width, 0.8, WALL))
		_solid(walls, Vector3(x, 2.95, h.z), Vector3(width, 0.9, WALL))
		_solid(MeshBuilder.new(), Vector3(x, 1.65, h.z), Vector3(width, 1.7, 0.08))
		for post: float in [DOORWAY * 0.5, h.x * 0.62, h.x]:
			walls.box(Vector3(side * post, 1.65, h.z), Vector3(0.14, 1.75, WALL))
	_solid(walls, Vector3(0, 2.95, h.z), Vector3(DOORWAY, 0.9, WALL))
	_solid(dark, Vector3(0, SIZE.y + 0.1, 0), Vector3(SIZE.x + 0.6, 0.2, SIZE.z + 0.6))
	blue.box(Vector3(0, 2.98, h.z + 0.16), Vector3(SIZE.x + 0.1, 0.72, 0.08))
	var title := Signage.name_in_metal("AUTO PARTS", 0.44, 6.0, Color(1.0, 0.97, 0.9))
	title.position = Vector3(0, 2.98, h.z + 0.21)
	add_child(title)
	var floor_slab := MeshBuilder.new()
	floor_slab.quad(Vector3(-h.x, 0.012, -h.z), Vector3(h.x, 0.012, -h.z), Vector3(h.x, 0.012, h.z), Vector3(-h.x, 0.012, h.z))
	floor_slab.instance(Surfaces.make(&"concrete", Color(0.72, 0.71, 0.68), true, 0.0, 0.7, 0.3), self, "Floor")
	# Counter with a till, goods behind it and along the walls
	_solid(wood, Vector3(0, 0.5, -1.4), Vector3(5.4, 1.0, 0.7))
	dark.box(Vector3(1.4, 1.12, -1.4), Vector3(0.42, 0.24, 0.36))
	counter = Interactable.create_box(Vector3(5.4, 1.3, 1.0), Vector3(0, 0.75, -1.4), func() -> String: return "buy or sell")
	counter.interacted.connect(func(_player: Node) -> void: opened.emit())
	add_child(counter)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var cartons: Array[Transform3D] = []
	for y: float in [0.5, 1.2, 1.9, 2.6]:
		_solid(dark, Vector3(0, y, -4.05), Vector3(10.5, 0.04, 0.55))
		for i in 15:
			if y < 2.5:
				var s := Vector3(rng.randf_range(0.3, 0.55), rng.randf_range(0.2, 0.5), 0.42)
				cartons.append(Props.carton_place(Vector3(-4.9 + i * 0.7, y + 0.02, -4.05), s, i % 3 == 1))
	Props.many(self, &"carton", cartons, 60.0)
	var tires: Array[Transform3D] = []
	for x: float in [-5.2, 5.2]:
		for z: float in [0.4, 1.3, 2.2]:
			for i in 4:
				tires.append(Transform3D(Basis(Vector3.UP, i * 1.9 + z).scaled(Vector3.ONE * 0.97), Vector3(x + 0.012 * (i % 2), 0.012 + i * 0.16, z)))
			_solid(MeshBuilder.new(), Vector3(x, 0.35, z), Vector3(0.56, 0.7, 0.56))
	var tubes := MeshBuilder.new()
	tubes.box(Vector3(0, SIZE.y - 0.06, 0.5), Vector3(5.0, 0.05, 0.2))
	var light := OmniLight3D.new()
	light.position = Vector3(0, SIZE.y - 0.6, 0.6)
	light.omni_range = 10.0
	light.light_energy = 1.7
	add_child(light)
	# White ceiling, counter top and front, racks of cans, price cards
	var b := MeshBuilder.new()
	b.tinted(Color(0.86, 0.86, 0.84)).box(Vector3(0, SIZE.y - 0.012, 0), Vector3(SIZE.x - WALL, 0.02, SIZE.z - WALL))
	b.tinted(Color(0.7, 0.7, 0.68))
	for i in 9:
		b.box(Vector3(-4.8 + i * 1.2, SIZE.y - 0.024, 0), Vector3(0.025, 0.006, SIZE.z - WALL))
	for i in 7:
		b.box(Vector3(0, SIZE.y - 0.024, -3.6 + i * 1.2), Vector3(SIZE.x - WALL, 0.006, 0.025))
	b.tinted(Color(0.1, 0.11, 0.12)).rounded(Vector3(0, 1.02, -1.38), Vector3(5.6, 0.045, 0.84), 0.015)
	b.box(Vector3(0, 0.06, -1.05), Vector3(5.42, 0.12, 0.02))
	b.tinted(Color(0.06, 0.16, 0.42)).box(Vector3(0, 0.62, -1.045), Vector3(5.0, 0.34, 0.012))
	b.tinted(Color(0.75, 0.76, 0.76)).box(Vector3(1.4, 1.17, -1.216), Vector3(0.34, 0.1, 0.006), Basis(Vector3.RIGHT, -0.3))
	var cans := [Color(0.75, 0.1, 0.05), Color(0.1, 0.3, 0.6), Color(0.85, 0.65, 0.08), Color(0.12, 0.42, 0.2)]
	for i in 7:  # oil on the counter
		b.tinted(cans[i % 4]).lathe(PackedVector2Array([Vector2(0.045, 0), Vector2(0.045, 0.15), Vector2(0.018, 0.19), Vector2(0.018, 0.21), Vector2(0, 0.21)]), Vector3(-2.4 + i * 0.12, 1.045, -1.5), Vector3.UP, 16)
	for y: float in [0.5, 1.2, 1.9]:
		b.tinted(Color(0.85, 0.7, 0.1)).box(Vector3(0, y, -3.772), Vector3(10.5, 0.035, 0.004))
		for i in 15:
			b.tinted(Color(0.92, 0.92, 0.9)).box(Vector3(-4.9 + i * 0.7, y, -3.768), Vector3(0.09, 0.045, 0.004))
	b.instance(WorkshopProps.painted(&"plaster", 0.8), self, "Details")
	WorkshopProps.room_light(self, Vector3(0, SIZE.y * 0.5, 0), Vector3(SIZE.x - 0.2, SIZE.y, SIZE.z - 0.2), 0.55)
	walls.instance(Surfaces.make(&"plaster", Color(0.8, 0.78, 0.72)), self, "Walls")
	dark.instance(Surfaces.make(&"metal", Color(0.24, 0.25, 0.28), true, 0.3, 0.8), self, "Dark")
	blue.instance(MeshBuilder.material(Color(0.06, 0.16, 0.42), 0.6), self, "SignBoard")
	wood.instance(Surfaces.make(&"wood"), self, "Counter")
	Props.many(self, &"tire", tires, 60.0)
	tubes.instance(MeshBuilder.glow(Color(0.95, 0.97, 1.0), 2.0), self, "LightTube")
	var panes := MeshBuilder.new()
	for side: float in [-1.0, 1.0]:
		var width := h.x - DOORWAY * 0.5
		panes.box(Vector3(side * (DOORWAY * 0.5 + width * 0.5), 1.65, h.z), Vector3(width, 1.7, 0.03))
	panes.instance(Surfaces.glass(), self, "Panes")
