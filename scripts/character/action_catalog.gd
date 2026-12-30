class_name ActionCatalog
extends RefCounted
## What the character does for each kind of interaction. Interactable.get_action names the
## action; the movement of tool and hands is made by ToolController.
##
##  state  state of the animation tree
##  low    the same when the target is close to the ground
##  move   how the hands move: see ToolController._work()
##  wait   the real effect happens when the animation reports &"contact"

const LOW := 0.52  ## metres above the feet

const ACTIONS := {
	&"interact": {"state": &"Interact"},
	&"open_door": {"state": &"OpenDoor", "move": &"panel", "wait": true},
	&"close_door": {"state": &"CloseDoor", "move": &"panel", "wait": true},
	&"open_lid": {"state": &"OpenLid", "move": &"panel", "wait": true},
	&"close_lid": {"state": &"CloseLid", "move": &"panel", "wait": true},
	&"inspect_engine": {"state": &"Inspect"},
	&"check_oil": {"state": &"CheckOil", "move": &"dipstick"},
	&"refuel": {"state": &"Pour", "low": &"Pour", "move": &"nozzle"},
	&"pour": {"state": &"Pour", "low": &"KneelToolUse", "move": &"pour"},
	&"wrench": {"state": &"ToolUse", "low": &"KneelToolUse", "move": &"turn"},
	&"screwdriver": {"state": &"ToolUse", "low": &"KneelToolUse", "move": &"twist"},
	&"tire_iron": {"state": &"Repair", "low": &"KneelRepair", "move": &"spin"},
	&"change_tire": {"state": &"Repair", "low": &"KneelRepair", "move": &"lift"},
	&"battery": {"state": &"Repair", "low": &"KneelRepair", "move": &"lift"},
	&"hands": {"state": &"Repair", "low": &"KneelRepair", "move": &"hands"},
	&"repair": {"state": &"Repair", "low": &"KneelRepair", "move": &"rub"},
	&"measure": {"state": &"Interact"},
	&"jack": {"state": &"ToolUse", "low": &"KneelToolUse", "move": &"pump"},
}


static func of(id: StringName) -> Dictionary:
	return ACTIONS.get(id, ACTIONS[&"interact"])


static func state_for(id: StringName, height: float) -> StringName:
	var data := of(id)
	return data.low if height < LOW and data.has("low") else data.state
