class_name InteractionController
extends Node
## Finds the Interactable under the crosshair and runs press and hold interactions.
## VehicleInteractionController is told about both, so that the body does what happens.

const REACH := 2.4
const MAX_HITS := 16

var current: Interactable = null
var progress := -1.0  ## 0..1 while working, -1 otherwise
var _working_on: Interactable = null
@onready var player: Player = owner


func _physics_process(dt: float) -> void:
	current = _find() if player.state == Player.State.ON_FOOT else null
	if _working_on:
		_work(dt)


func is_working() -> bool:
	return _working_on != null


## What the player holds E for, or null.
func working_on() -> Interactable:
	return _working_on


## Interact key went down.
func begin() -> void:
	if current == null or current.prompt() == "" or player.vehicle_actions.is_busy():
		return
	var reason := current.blocked()
	if reason != "":
		player.notify(reason)
		return
	# Take the right item in hand if it is carried; what is already held stays if it fits.
	var need := current.needed()
	if not need.is_empty() and not player.inventory.holds(need[0], need[1]) \
			and not player.inventory.hold_by_id(need[0], need[1]):
		player.notify("You need: %s" % InventoryItem.name_of(need[0], need[1]))
		return
	if current.is_held_type():
		_working_on = current
		progress = 0.0
		player.vehicle_actions.start_work(current)
	else:
		player.vehicle_actions.perform(current)


func stop() -> void:
	if _working_on:
		player.vehicle_actions.end_work(progress >= 1.0)
	_working_on = null
	progress = -1.0


func _work(dt: float) -> void:
	if current != _working_on or not Input.is_action_pressed("interact") or _working_on.blocked() != "":
		stop()
		return
	if _working_on.on_hold.is_valid():
		progress = _working_on.on_hold.call(dt)
		if progress < 0.0:
			stop()
		return
	progress += dt / maxf(_working_on.hold_seconds(), 0.01)
	if progress >= 1.0:
		var target := _working_on
		stop()  # every step needs its own key press
		target.interact(player)


func _find() -> Interactable:
	var view := player.view.aim()
	var from := view.origin
	var direction := -view.basis.z
	var to := from + direction * REACH
	var space := player.get_world_3d().direct_space_state
	# Vehicles do not block the ray: their own panels sit inside the body collider.
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD))
	var limit := from.distance_to(wall.position) + 0.15 if wall else INF
	var query := PhysicsRayQueryParameters3D.create(from, to, Layers.INTERACT)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.hit_from_inside = true
	var best: Interactable = null
	var best_score := INF
	var passed: Array[RID] = []
	for i in MAX_HITS:
		query.exclude = passed
		var hit := space.intersect_ray(query)
		if hit.is_empty() or from.distance_to(hit.position) > limit:
			break
		passed.append(hit.rid)
		var target := hit.collider as Interactable
		if target == null or not target.is_visible_in_tree() or target.prompt() == "":
			continue
		var score := from.distance_to(hit.position)
		if target.rank > 0:
			# Of several small targets take the one closest to the crosshair.
			var offset := target.to_global(target.focus) - from
			score = offset.cross(direction).length() - 100.0 * target.rank
		if score < best_score:
			best = target
			best_score = score
	return best
