class_name Career
extends RefCounted
## Experience, level, statistics and achievements of the player.

signal changed
signal level_reached(level: int)
signal achieved(id: StringName)

const MAX_LEVEL := 10
const XP_PER_KM := 5.0
const PAY_PER_LEVEL := 0.05  ## better known mechanics charge more
const LEVEL_REWARD := 5000  ## cents per level reached, times the level

var xp := 0.0
var stats: Dictionary[StringName, float] = {}
var sets: Dictionary[StringName, Array] = {}  ## for statistics that count different things
var done: Array[StringName] = []


## Total XP needed for a level: 0, 100, 300, 600, 1000 ...
static func xp_for(target: int) -> int:
	return 50 * target * (target - 1)


func level() -> int:
	var result := 1
	while result < MAX_LEVEL and xp >= xp_for(result + 1):
		result += 1
	return result


func pay_factor() -> float:
	return 1.0 + PAY_PER_LEVEL * (level() - 1)


func add_xp(amount: float) -> void:
	var before := level()
	xp += maxf(0.0, amount)
	for reached in range(before + 1, level() + 1):
		level_reached.emit(reached)
	changed.emit()


func stat(id: StringName) -> float:
	return stats.get(id, 0.0)


func count(id: StringName, amount := 1.0) -> void:
	stats[id] = stat(id) + amount
	_check(id)


## For records: only ever goes up.
func record(id: StringName, value: float) -> void:
	if value > stat(id):
		stats[id] = value
		_check(id)


## Counts different things, each once.
func collect(id: StringName, thing: StringName) -> void:
	var known: Array = sets.get_or_add(id, [])
	if thing not in known:
		known.append(thing)
		record(id, known.size())


func _check(changed_stat: StringName) -> void:
	for id: StringName in AchievementCatalog.ACHIEVEMENTS:
		var data: Array = AchievementCatalog.ACHIEVEMENTS[id]
		if data[2] == changed_stat and id not in done and stat(changed_stat) >= data[3]:
			done.append(id)
			achieved.emit(id)
			add_xp(data[4])


func drove(km: float, kmh: float) -> void:
	if km > 0.0:
		add_xp(km * XP_PER_KM)
		count(&"km", km)
	record(&"top_speed", kmh)


func finished_job(job: RepairJob, excellent: bool, cents: int) -> void:
	count(&"jobs")
	collect(&"job_kinds", job.kind)
	if excellent:
		count(&"excellent")
	count(&"earned", cents / 100.0)
	add_xp(job.xp(excellent))


## Saves from before careers existed: the jobs done so far keep their worth.
func start_from_jobs(finished: int) -> void:
	if finished > 0:
		stats[&"jobs"] = finished
		xp = maxf(finished * 60.0, xp_for(clampi(1 + finished / 2, 1, 5)))


func to_dict() -> Dictionary:
	var plain := {}
	for id in stats:
		plain[String(id)] = stats[id]
	var lists := {}
	for id in sets:
		lists[String(id)] = sets[id].map(func(thing: StringName) -> String: return String(thing))
	return {"xp": xp, "stats": plain, "sets": lists, "done": done.map(func(id: StringName) -> String: return String(id))}


func from_dict(data: Dictionary) -> void:
	xp = maxf(0.0, data.get("xp", 0.0))
	stats.clear()
	sets.clear()
	done.clear()
	for id: String in data.get("stats", {}):
		stats[StringName(id)] = float(data.stats[id])
	for id: String in data.get("sets", {}):
		sets[StringName(id)] = data.sets[id].map(func(thing: String) -> StringName: return StringName(thing))
	for id: String in data.get("done", []):
		if AchievementCatalog.ACHIEVEMENTS.has(StringName(id)):
			done.append(StringName(id))
	changed.emit()
