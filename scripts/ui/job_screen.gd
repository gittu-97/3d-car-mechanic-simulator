class_name JobScreen
extends GameScreen
## The job board: customers waiting, the job in progress, and the books.

signal tow_requested(car: Vehicle)

const DIM := Color(0.7, 0.75, 0.8)

var _jobs: JobManager
var _wallet: Wallet
var _left: VBoxContainer
var _books: VBoxContainer


func setup(jobs: JobManager, wallet: Wallet) -> void:
	_jobs = jobs
	_wallet = wallet


func _ready() -> void:
	super()
	_title.text = "Job board"
	_left = _list(_body, 640, 470)
	var right := VBoxContainer.new()
	_body.add_child(right)
	_text(right, "Money", 19)
	_books = _list(right, 400, 436)
	_jobs.changed.connect(_refresh)
	_wallet.changed.connect(_refresh)


func show_board() -> void:
	open()
	_refresh()


func _refresh() -> void:
	if not visible:
		return
	_subtitle.text = "Jobs finished: %d   You have %s" % [_jobs.finished, Wallet.money(_wallet.balance)]
	if _wallet.debt > 0:
		_subtitle.text += "   On your tab: %s (income pays it off first)" % Wallet.money(_wallet.debt)
	_clear(_left)
	if _jobs.active:
		_show_active()
	else:
		_note("The advance pays for new parts. Fit used ones or repair the old ones and the customer gets part of it back. Parts in top shape earn a bonus, and so does a patched puncture. Parts shop: right out of the garage, along Main Street. Fuel: left.")
		for job in _jobs.offers:
			_show_offer(job)
	_clear(_books)
	for i in range(_wallet.history.size() - 1, -1, -1):
		var entry := _wallet.history[i]
		var row := HBoxContainer.new()
		_books.add_child(row)
		var label := _text(row, entry.label, 14)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		_text(row, Wallet.money(entry.amount), 14, Color(0.45, 0.85, 0.45) if entry.amount > 0 else Color(1.0, 0.6, 0.5))
	if _wallet.history.is_empty():
		_text(_books, "Nothing yet.", 14, DIM)


func _show_offer(job: RepairJob) -> void:
	_describe(job)
	_text(_left, "%s     %d XP" % [CarCatalog.config(job.model).display_name, job.xp(false)], 15, DIM)
	_button(_left, "Take the job", accept.bind(job))
	_left.add_child(HSeparator.new())


func _describe(job: RepairJob) -> void:
	_text(_left, "%s: %s" % [job.customer, job.title()], 20, Color(1.0, 0.75, 0.3))
	_note("\"%s\"" % job.says())
	_text(_left, "Advance for parts %s     Labour %s" % [Wallet.money(job.deposit), Wallet.money(job.labour)], 15)


func _show_active() -> void:
	_describe(_jobs.active)
	_note("The car stands next to the garage. Inspect it with %s to find out what is wrong." % GameInput.hint("inspect"))
	var problem := _jobs.handover_problem()
	_text(_left, "State of the job", 17, Color(1.0, 0.75, 0.3))
	if problem == "":
		_text(_left, "Ready to be handed back.", 16, Color(0.45, 0.85, 0.45))
		var refund := _jobs.active.refund(_jobs.car.condition)
		if refund > 0:
			_note("%s of the advance goes back to the customer, because the parts are not new." % Wallet.money(refund))
		var bonus := _jobs.active.bonus(_jobs.car.condition)
		if bonus > 0:
			_note("Excellent work: %s come on top as a bonus." % Wallet.money(bonus))
		var damages := _jobs.active.damages(_jobs.car.condition)
		if damages > 0:
			_note("You will be billed %s for new damage." % Wallet.money(damages))
	else:
		_note(problem)
	_button(_left, "Hand the car back", _jobs.finish).disabled = problem != ""
	_left.add_child(HSeparator.new())
	_button(_left, "Have it towed here  (%s)" % Wallet.money(PriceList.tow(_jobs.car.condition)), func() -> void:
		close()
		tow_requested.emit(_jobs.car))
	_button(_left, "Give up  (costs %s)" % Wallet.money(_jobs.cancel_cost()), _jobs.cancel)


func _note(text: String) -> void:
	var label := _text(_left, text, 15, DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 610


func accept(job: RepairJob) -> void:
	if _jobs.accept(job):
		close()
