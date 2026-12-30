class_name CarKit
extends Resource
## The pieces of a modelled car, made by tools/build_cars.py and .gd from Daniel Zhabotinsky's models.
## Every piece is a mesh in the car's own space; the names of its surfaces say what they are made of (CarMaterials).

const FOLDER := "res://assets/cars/%s.res"

@export var pieces: Dictionary[StringName, ArrayMesh] = {}
@export var shell: ArrayMesh  ## the whole car except its wheels, with simpler versions for a distance
@export var wheel: ArrayMesh  ## right-hand side
@export var marks: Dictionary[StringName, Dictionary] = {}  ## steering, mirror_left, mirror_right, mirror_inner: at, axis or normal, size or radius
@export var size := Vector3.ZERO
@export var low := Vector3.ZERO  ## corner of the box around the car


static func exists(name: String) -> bool:
	return ResourceLoader.exists(FOLDER % name)


static func of(name: String) -> CarKit:
	return load(FOLDER % name)  # cached by the engine while in use


func box(piece: StringName) -> AABB:
	return pieces[piece].get_aabb()
