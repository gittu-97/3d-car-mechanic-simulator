class_name JobManager
extends Node3D
## The job board: offers, the accepted job and the customer's car standing at the garage.

signal changed
signal car_arrived(car: Vehicle)
signal job_finished(job: RepairJob, excellent: bool, cents: int)

const OFFERS := 3
const HANDOVER_DISTANCE := 28.0  ## metres from the garage

var offers: Array[RepairJob] = []
var active: RepairJob = null
var car: Vehicle = null  ## the customer's
var finished := 0
var rng := RandomNumberGenerator.new()
var _player: Player
var _garage: Garage
var _career: Career


func setup(player: Player, garage: Garage, career: Career) -> void:
	_player = player
	_garage = garage
	_career = career


func _ready() -> void:
	rng.randomize()
	new_offers()


## The first offer never needs more than the starter tools.
func new_offers() -> void:
	offers.clear()
	var kinds := JobCatalog.JOBS.keys().filter(func(kind: StringName) -> bool:
		return JobCatalog.JOBS[kind].tier < _career.level())
	while offers.size() < OFFERS:
		var kind: StringName = kinds[rng.randi() % kinds.size()]
		if offers.is_empty() and not JobCatalog.JOBS[kind].get("basic", false):
			continue
		kinds.erase(kind)
		offers.append(RepairJob.create(kind, rng, _career.pay_factor()))
	changed.emit()


func accept(job: RepairJob) -> bool:
	if active or job not in offers:
		return false
	var spot := _garage.free_spot(null, true)
	if _player.vehicle == null and _player.global_position.distance_to(spot.origin) < 3.0:
		_player.notify("Step off the customer parking first")
		return false
	active = job
	offers.erase(job)
	_spawn(job.configure(rng), spot)
	if job.punctured != &"":
		car.condition.part(job.punctured).fault = VehicleComponent.PUNCTURED
	if job.faults.has(&"battery") or job.faults.has(&"alternator"):
		car.condition.electrical.charge = 0.05
	job.remember_start(car.condition)
	_player.wallet.advance(job.deposit, "Advance for parts: %s" % job.customer)
	_player.notify("%s left the car next to the garage" % job.customer)
	changed.emit()
	return true


func _spawn(config: VehicleConfig, at: Transform3D) -> void:
	car = CarCatalog.spawn(config)
	car.transform = at
	add_child(car)
	car_arrived.emit(car)


## Why the car cannot be handed back right now; empty when it can.
func handover_problem() -> String:
	if active == null:
		return "There is no job"
	if _player.vehicle == car:
		return "Get out of the car first"
	if car.jack_corner >= 0:
		return "Take the car off the jack first"
	if car.rest_transform().origin.distance_to(_garage.global_position) > HANDOVER_DISTANCE:
		return "Bring the car back to the garage first"
	if car.engine.state != EngineSim.State.OFF:
		return "Switch the engine off first"
	var points := active.open_points(car.condition)
	return "" if points.is_empty() else "Not done yet. %s" % "; ".join(points)


## Returns true when the customer took the car back and paid.
func finish() -> bool:
	if handover_problem() != "":
		return false
	var state := car.condition
	var bonus := active.bonus(state)
	var damages := active.damages(state)
	var refund := active.refund(state)
	_player.wallet.earn(active.labour, "Repair for %s: %s" % [active.customer, active.title()])
	if bonus > 0:
		_player.wallet.earn(bonus, "Bonus for excellent work")
	if refund > 0:
		_player.wallet.charge(refund, "Returned to %s: not new parts" % active.customer)
	if damages > 0:
		_player.wallet.charge(damages, "Damage to %s's car" % active.customer)
	var text := "%s paid %s" % [active.customer, Wallet.money(active.labour + bonus)]
	if bonus > 0:
		text += ", including a bonus"
	if refund > 0:
		text += " and got %s of the advance back" % Wallet.money(refund)
	if damages > 0:
		text += ". New damage cost you %s" % Wallet.money(damages)
	_player.notify(text)
	finished += 1
	var job := active
	var excellent := job.is_excellent(state)
	_dismiss()
	job_finished.emit(job, excellent, job.labour + bonus)
	return true


## What giving up costs: the advance, plus everything that is worse than before.
func cancel_cost() -> int:
	return active.deposit + active.damages(car.condition)


func cancel() -> bool:
	if active == null or _player.vehicle == car:
		return false
	_player.wallet.charge(cancel_cost(), "Gave up the job for %s" % active.customer)
	_player.notify("%s took the car back, unrepaired" % active.customer)
	_dismiss()
	return true


func _dismiss() -> void:
	_player.interactor.stop()
	_player.interactor.current = null
	car.lower_jack(true)  # gives the jack back
	car.remove_from_group(&"vehicles")
	car.queue_free()
	car = null
	active = null
	new_offers()


func to_dict() -> Dictionary:
	return {"finished": finished, "offers": offers.map(func(job: RepairJob) -> Dictionary: return job.to_dict()),
			"active": active.to_dict() if active else {}, "car": car.to_dict() if car else {}}


func from_dict(data: Dictionary) -> void:
	finished = maxi(0, int(data.get("finished", 0)))
	if car:
		car.remove_from_group(&"vehicles")
		car.queue_free()
		car = null
	offers.clear()
	for entry: Variant in data.get("offers", []):
		var job := RepairJob.from_dict(entry) if entry is Dictionary else null
		if job:
			offers.append(job)
	if offers.is_empty():
		new_offers()
	var job_data: Dictionary = data.get("active", {})
	active = RepairJob.from_dict(job_data) if not job_data.is_empty() else null
	if active:
		_spawn(active.configure(rng), _garage.free_spot(null, true))
		car.from_dict(data.get("car", {}))
	changed.emit()
