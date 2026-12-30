class_name TrafficSignals
extends Node3D
## Lights of one crossing: masts, lamps for cars and people, and the timing.
## Group 0 is traffic along Z (the avenue), group 1 along X.

enum Light { RED, YELLOW, GREEN }

const GREEN := 16.0
const YELLOW := 3.0
const CLEARING := 2.0
const CYCLE := 2.0 * (GREEN + YELLOW + CLEARING)
const WALK_NEEDS := 8.0  ## seconds of green left to start walking

var has_east := true  ## false at a T-junction without a road to the east
var time := 0.0
var _lamps: Array = [[], []]  ## group -> [red, yellow, green]
var _walk: Array = [[], []]  ## group -> [stop, go]


func light(group: int) -> Light:
	var t := fposmod(time - group * CYCLE * 0.5, CYCLE)
	if t < GREEN:
		return Light.GREEN
	return Light.YELLOW if t < GREEN + YELLOW else Light.RED


## People cross together with the traffic that runs beside them.
func can_walk(group: int) -> bool:
	return fposmod(time - group * CYCLE * 0.5, CYCLE) < GREEN - WALK_NEEDS


func _ready() -> void:
	var pole := MeshBuilder.new()
	var black := MeshBuilder.new()
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	add_child(body)
	for group in 2:
		var lamps: Array[MeshBuilder] = [MeshBuilder.new(), MeshBuilder.new(), MeshBuilder.new()]
		var people: Array[MeshBuilder] = [MeshBuilder.new(), MeshBuilder.new()]
		for direction: float in [-1.0, 1.0]:
			# Driving direction of the traffic this mast is for; the mast stands beyond the crossing
			var ahead := Vector3(0, 0, direction) if group == 0 else Vector3(direction, 0, 0)
			if group == 1 and direction < 0.0 and not has_east:
				continue
			var right := Vector3(-ahead.z, 0, ahead.x)
			var base := ahead * 7.6 + right * 6.95
			var top := base + Vector3(0, 5.6, 0)
			pole.tube(PackedVector3Array([base, top]), 0.085)
			pole.tube(PackedVector3Array([top - Vector3(0, 0.15, 0), top - right * 4.9]), 0.055)
			var node := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(0.18, 5.6, 0.18)
			node.shape = shape
			node.position = base + Vector3(0, 2.8, 0)
			body.add_child(node)
			for head: Vector3 in [top - right * 4.7 - Vector3(0, 0.45, 0), base + Vector3(0, 3.1, 0) - right * 0.25]:
				var size := Vector3(0.36, 1.05, 0.36) - ahead.abs() * 0.12
				black.box(head, size)
				black.box(head + ahead * 0.13, Vector3(0.62, 1.3, 0.62) - ahead.abs() * 0.6)
				for i in 3:
					var at := head + Vector3(0, 0.33 - i * 0.33, 0) - ahead * 0.13
					lamps[i].cylinder(at, ahead, 0.115, 0.03, 16)
					black.box(at + Vector3(0, 0.13, 0) - ahead * 0.08, Vector3(0.26, 0.02, 0.26) - ahead.abs() * 0.08)
			# Two lamps for people walking the same way
			var post := base - ahead * 0.0 + Vector3(0, 2.25, 0)
			black.box(post - ahead * 0.12, Vector3(0.24, 0.5, 0.24) - ahead.abs() * 0.1)
			for i in 2:
				people[i].box(post + Vector3(0, 0.11 - i * 0.22, 0) - ahead * 0.2, Vector3(0.16, 0.16, 0.16) - ahead.abs() * 0.12)
		for data: Array in [[lamps, _lamps[group], [Color(1, 0.015, 0.01), Color(1, 0.42, 0.0), Color(0.0, 1.0, 0.25)]],
				[people, _walk[group], [Color(1, 0.02, 0.01), Color(0.02, 1.0, 0.3)]]]:
			for i in data[0].size():
				var mat := MeshBuilder.glow(data[2][i], 0.0)
				mat.albedo_color = (data[2][i] as Color).darkened(0.9)
				data[0][i].instance(mat, self, "Lamp")
				data[1].append(mat)
	pole.instance(MeshBuilder.material(Color(0.28, 0.3, 0.31), 0.5, 0.6), self, "Masts")
	black.instance(MeshBuilder.material(Color(0.03, 0.03, 0.035), 0.8), self, "Heads")


func _physics_process(dt: float) -> void:
	time += dt
	for group in 2:
		var now := light(group)
		for i in 3:
			_lamps[group][i].emission_energy_multiplier = 1.5 if i == now else 0.0
		var left := fposmod(time - group * CYCLE * 0.5, CYCLE)
		# Blinks while there is still time to finish crossing
		var go := left < GREEN - WALK_NEEDS or (left < GREEN and fposmod(left, 0.8) < 0.4)
		_walk[group][0].emission_energy_multiplier = 0.0 if left < GREEN else 1.4
		_walk[group][1].emission_energy_multiplier = 1.4 if go else 0.0
