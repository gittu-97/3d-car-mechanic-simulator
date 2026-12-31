class_name SaveData
## The shape of the save file. Everything read from disk goes through clean(), so the
## from_dict() functions can rely on the types: what does not fit is left out and they
## use their defaults. New entries in a to_dict() must be added here too.
##
## A shape is a type, {"key": shape} for known keys, {"*": shape} for any key,
## [shape] for a list and [shape, n] for exactly n values.

const NUMBER := TYPE_FLOAT
const TEXT := TYPE_STRING
const FLAG := TYPE_BOOL
const LIMIT := 1e12  ## larger numbers do not survive the conversion to whole ones

const CONDITION := {
	"parts": {"*": {"wear": NUMBER, "damage": NUMBER, "fault": TEXT, "step": NUMBER}},
	"fluids": {"*": {"level": NUMBER, "condition": NUMBER}},
	"odometer_km": NUMBER, "charge": NUMBER, "temperature": NUMBER, "dirt": NUMBER,
}
const CAR := {"model": TEXT, "paint": TEXT, "upgrades": {"*": NUMBER}, "transform": [NUMBER, 7], "jack": NUMBER, "condition": CONDITION}
const ITEM := {"kind": NUMBER, "id": TEXT, "litres": NUMBER, "charge": NUMBER, "wear": NUMBER, "damage": NUMBER, "fault": TEXT}
const JOB := {
	"kind": TEXT, "model": TEXT, "customer": TEXT, "paint": TEXT, "faults": {"*": NUMBER}, "punctured": TEXT,
	"fluids": {"*": [NUMBER, 2]}, "deposit": NUMBER, "labour": NUMBER, "start_health": {"*": NUMBER}, "start_fill": {"*": NUMBER},
}
const GAME := {
	"version": NUMBER,
	"car": CAR,
	"cars": [CAR],
	"career": {"xp": NUMBER, "stats": {"*": NUMBER}, "sets": {"*": [TEXT]}, "done": [TEXT]},
	"market": {"offers": [{"model": TEXT, "paint": TEXT, "km": NUMBER, "health": {"*": NUMBER}, "price": NUMBER}]},
	"wallet": {"balance": NUMBER, "debt": NUMBER, "history": [{"label": TEXT, "amount": NUMBER}]},
	"jobs": {"finished": NUMBER, "offers": [JOB], "active": JOB, "car": CAR},
	"player": [NUMBER, 3],
	"garage_open": FLAG,
	"inventory": [ITEM],
	"held": NUMBER,
	"storage": [ITEM],
	"road": {
		"seed": NUMBER, "active": FLAG, "best": NUMBER, "bed": NUMBER, "needs": {"*": NUMBER}, "taken": {"*": NUMBER}, "player": [NUMBER, 3],
		"wrecks": {"*": {"s": NUMBER, "car": CAR}}, "cars": [{"car": NUMBER, "s": NUMBER, "at": [NUMBER, 7]}],
	},
	"climate": {"hours": NUMBER, "day": NUMBER, "weather": NUMBER, "wetness": NUMBER},
}


## The part of `value` that fits the shape, or null when nothing does. The names of
## the entries left out are added to `dropped`.
static func clean(value: Variant, shape: Variant, dropped: PackedStringArray, where := "save") -> Variant:
	var result: Variant = null
	if shape is Dictionary:
		if value is Dictionary:
			result = {}
			for key: Variant in value:
				var inner: Variant = shape.get("*", shape.get(key))
				var kept: Variant = clean(value[key], inner, dropped, "%s.%s" % [where, key]) if inner != null else null
				if kept != null:
					result[key] = kept
			return result
	elif shape is Array:
		if value is Array and (shape.size() == 1 or value.size() == shape[1]):
			result = []
			for i in value.size():
				var kept: Variant = clean(value[i], shape[0], dropped, "%s[%d]" % [where, i])
				if kept != null:
					result.append(kept)
				elif shape.size() > 1:
					return null
			return result
	elif shape == NUMBER:
		if (value is float or value is int) and absf(value) < LIMIT:  # false for NAN too
			return value
	elif typeof(value) == shape:
		return value
	dropped.append(where)
	return null
