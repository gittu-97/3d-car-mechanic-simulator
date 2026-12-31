class_name SteadyPace
extends Node
## Keeps one long frame from making the next ones long too. Physics runs 120 times a second. After a hitch the engine
## would do three or four steps at once; meanwhile the graphics card has nothing to do and slows its clock, so the next
## picture takes twice as long, and the steps pile up again: 60 frames per second instead of 130, for seconds or minutes.
## With at most two steps per frame the clock of the game waits for a moment instead. A computer that really is slower
## than 50 frames per second may do more steps, so that the game does not run in slow motion there.

const FEW := 2
const MANY := 12
const SLOW := 1.0 / 50.0  ## seconds per frame above which two steps are not enough
const JUDGE := 4.0  ## seconds that are averaged
const RETRY := 45.0  ## seconds until few steps get another chance; doubles every time

var _frames := 0
var _time := 0.0
var _last := 0
var _patience := 0.0
var _retry := RETRY


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Engine.max_physics_steps_per_frame = FEW
	_last = Time.get_ticks_usec()


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()  # the frame time of the engine leaves out what it skipped
	count((now - _last) / 1e6)
	_last = now


## One more frame that took `seconds`.
func count(seconds: float) -> void:
	_patience -= seconds
	if seconds > 0.25:  # loading, or the window was moved
		return
	_frames += 1
	_time += seconds
	if _time < JUDGE:
		return
	var slow := _time / _frames > SLOW
	_time = 0.0
	_frames = 0
	if slow and Engine.max_physics_steps_per_frame == FEW:
		Engine.max_physics_steps_per_frame = MANY
		_patience = _retry
		_retry *= 2.0
	elif Engine.max_physics_steps_per_frame == MANY and _patience <= 0.0:
		Engine.max_physics_steps_per_frame = FEW
