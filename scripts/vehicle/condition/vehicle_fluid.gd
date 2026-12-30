class_name VehicleFluid
extends RefCounted
## A reservoir: how much is in it and how good the fluid still is.

var id: StringName
var display_name: String
var capacity: float  ## litres
var level: float  ## litres
var condition := 1.0  ## 1 = fresh, 0 = spent


func _init(p_id: StringName, p_name: String, p_capacity: float) -> void:
	id = p_id
	display_name = p_name
	capacity = p_capacity
	level = p_capacity


func fraction() -> float:
	return level / capacity


func drain(litres: float) -> float:
	var taken := minf(level, litres)
	level -= taken
	return taken


## Adds fluid and blends its condition with what is already there.
func fill(litres: float, quality := 1.0) -> float:
	var added := minf(litres, capacity - level)
	if added > 0.0:
		condition = (condition * level + quality * added) / (level + added)
		level += added
	return added


func degrade(amount: float) -> void:
	condition = maxf(0.0, condition - amount)
