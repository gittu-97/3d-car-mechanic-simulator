class_name Wallet
extends RefCounted
## The player's money in whole cents, with a tab for bills that could not be paid.

signal changed
signal booked  ## a new entry in the books

const START := 35000
const HISTORY := 40

var balance := START
var debt := 0
var history: Array[Dictionary] = []  ## {"label", "amount"}, newest last


static func money(cents: int) -> String:
	var whole := str(absi(cents) / 100)
	var grouped := ""
	while whole.length() > 3:
		grouped = "," + whole.right(3) + grouped
		whole = whole.left(whole.length() - 3)
	return "%s$%s%s.%02d" % ["-" if cents < 0 else "", whole, grouped, absi(cents) % 100]


func can_pay(cents: int) -> bool:
	return balance >= cents


## Pays in full or not at all. `merge` adds to the last entry, for things metered bit by bit.
func pay(cents: int, label: String, merge := false) -> bool:
	if cents < 0 or not can_pay(cents):
		return false
	balance -= cents
	_note(label, -cents, merge)
	return true


## Takes a bill that must be paid: what the balance cannot cover goes on the tab.
## With a `limit` the tab never grows past it, the rest is waived. Returns the amount billed.
func charge(cents: int, label: String, limit := -1) -> int:
	var paid := mini(balance, cents)
	var rest := cents - paid
	if limit >= 0:
		rest = clampi(limit - debt, 0, rest)
	balance -= paid
	debt += rest
	_note(label, -(paid + rest), false)
	return paid + rest


## Income; the tab is settled first.
func earn(cents: int, label: String) -> void:
	var settled := mini(debt, cents)
	debt -= settled
	balance += cents - settled
	_note(label, cents, false)


## Money meant for buying parts. It ignores the tab, so work is always possible.
func advance(cents: int, label: String) -> void:
	balance += cents
	_note(label, cents, false)


func _note(label: String, amount: int, merge: bool) -> void:
	if merge and not history.is_empty() and history[-1].label == label:
		history[-1].amount += amount
	elif amount != 0:
		history.append({"label": label, "amount": amount})
		if history.size() > HISTORY:
			history.pop_front()
		booked.emit()
	changed.emit()


func to_dict() -> Dictionary:
	return {"balance": balance, "debt": debt, "history": history}


func from_dict(data: Dictionary) -> void:
	balance = maxi(0, int(data.get("balance", START)))
	debt = maxi(0, int(data.get("debt", 0)))
	history.clear()
	for entry: Variant in data.get("history", []):
		if entry is Dictionary:
			history.append({"label": str(entry.get("label", "")), "amount": int(entry.get("amount", 0))})
	changed.emit()
