class_name RoadNeeds
extends RefCounted
## Hunger, thirst, sleep and health on the desert road. 100 is well, 0 is bad; the bladder fills up instead.
## In the city there is always a kitchen around the corner, so nothing changes there.

signal hurt(amount: float)
signal passed_out(why: String)
signal warned(text: String)

const LAST := {&"hunger": 42.0 * 60.0, &"thirst": 27.0 * 60.0, &"energy": 50.0 * 60.0}  ## seconds from 100 to 0
const BLADDER_SECONDS := 55.0 * 60.0  ## from empty to full without drinking
const EMPTY_HARM := 0.55  ## health lost each second for every need that is at 0
const HEAL_SECONDS := 420.0
const NAMES := {&"hunger": "Food", &"thirst": "Water", &"energy": "Rest", &"bladder": "Bladder", &"health": "Health"}
const WARNINGS := {&"hunger": "You are hungry", &"thirst": "You are thirsty", &"energy": "You can hardly keep your eyes open", &"bladder": "You really have to go"}

var values: Dictionary[StringName, float] = {&"hunger": 85.0, &"thirst": 85.0, &"energy": 90.0, &"bladder": 10.0, &"health": 100.0}
var _warned: Dictionary[StringName, bool] = {}


func tick(dt: float, effort: float) -> void:
	for id: StringName in LAST:
		var rate: float = 100.0 / LAST[id] * (effort if id != &"energy" else 1.0)
		values[id] = maxf(0.0, values[id] - rate * dt)
		if values[id] <= 0.0:
			_lose(EMPTY_HARM * dt, "You collapsed from %s" % {&"hunger": "hunger", &"thirst": "thirst", &"energy": "tiredness"}[id])
		_warn(id, values[id] < 20.0)
	values[&"bladder"] += 100.0 / BLADDER_SECONDS * dt
	_warn(&"bladder", values[&"bladder"] > 85.0)
	if values[&"bladder"] >= 100.0:
		values[&"bladder"] = 0.0
		warned.emit("Too late. How embarrassing")
	if values[&"hunger"] > 25.0 and values[&"thirst"] > 25.0:
		values[&"health"] = minf(100.0, values[&"health"] + 100.0 / HEAL_SECONDS * dt)


func _warn(id: StringName, now: bool) -> void:
	if now and not _warned.get(id, false):
		warned.emit(WARNINGS[id])
	_warned[id] = now


## Food, drink and medicine.
func apply(effects: Dictionary) -> void:
	for id: StringName in effects:
		values[id] = clampf(values[id] + effects[id], 0.0, 100.0 if id != &"bladder" else 99.0)


func harm(amount: float, why: String) -> void:
	hurt.emit(amount)
	_lose(amount, why)


func _lose(amount: float, why: String) -> void:
	var before := values[&"health"]
	values[&"health"] = maxf(0.0, before - amount)
	if before > 0.0 and values[&"health"] <= 0.0:
		passed_out.emit(why)


func sleep() -> void:
	values[&"energy"] = 100.0
	values[&"hunger"] = maxf(25.0, values[&"hunger"] - 15.0)
	values[&"thirst"] = maxf(25.0, values[&"thirst"] - 20.0)
	values[&"health"] = 100.0
	values[&"bladder"] = minf(80.0, values[&"bladder"] + 25.0)


## After being found unconscious.
func recover() -> void:
	values = {&"hunger": 60.0, &"thirst": 60.0, &"energy": 80.0, &"bladder": 10.0, &"health": 70.0} as Dictionary[StringName, float]
	_warned.clear()


func to_dict() -> Dictionary:
	return RepairJob.plain(values)


func from_dict(data: Dictionary) -> void:
	for id in values:
		values[id] = clampf(data.get(String(id), values[id]), 0.0, 100.0)
	if values[&"health"] <= 0.0:
		values[&"health"] = 30.0
