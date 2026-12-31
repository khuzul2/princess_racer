class_name SlowMotion
extends Node

## Slows the whole game down for a moment. It always gives back the speed that it found: at the end, when the game is
## paused, when the scene goes away, and when somebody else sets another speed in the meantime.
## All times are real seconds, counted from the length of the frames, so a recorded film shows the same as the game.

## Never 0, because then no frame would have a length and the time would stand still for ever.
const FREEZE_SCALE: float = 0.04
const LONGEST_SEC: float = 1.5

## Only one slow motion runs at a time. This is how much it slows the time now (1 when there is none), the speed that it
## has set, how much it slowed the running frame, and the number of that frame.
static var _slowing: float = 1.0
static var _set_scale: float = 1.0
static var _frame_slowing: float = 1.0
static var _frame_number: int = -1

var _is_on: bool = false
var _found_scale: float = 1.0
var _age_sec: float = 0.0
var _freeze_sec: float = 0.0
var _hold_sec: float = 0.0
var _back_sec: float = 0.0
var _slow_scale: float = 1.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100


func _exit_tree() -> void:
	stop()


func is_on() -> bool:
	return _is_on


## True until time begins to run on.
func is_holding() -> bool:
	return _is_on and _age_sec < _freeze_sec + _hold_sec


## Length that a frame has without the slow motion. `delta` is its length with it.
static func to_real_sec(delta: float) -> float:
	_note_frame()
	return delta / _frame_slowing


## Stands almost still for `freeze_sec`, runs at `scale` for `hold_sec`, and needs `back_sec` to come back to full speed.
func start(freeze_sec: float, hold_sec: float, back_sec: float, scale: float) -> void:
	if not is_inside_tree():
		return
	if _is_on and not is_equal_approx(Engine.time_scale, _set_scale):
		stop()  # Somebody else has taken over since.
	if not _is_on:
		_found_scale = Engine.time_scale
	_is_on = true
	_age_sec = 0.0
	_freeze_sec = freeze_sec
	_hold_sec = minf(hold_sec, LONGEST_SEC)
	_back_sec = back_sec
	_slow_scale = clampf(scale, FREEZE_SCALE, 1.0)
	_slow_to(_get_slowing())


func stop() -> void:
	if not _is_on:
		return
	_is_on = false
	_note_frame()
	_slowing = 1.0
	if is_equal_approx(Engine.time_scale, _set_scale):
		Engine.time_scale = _found_scale


func _process(delta: float) -> void:
	if not _is_on:
		return
	if not is_equal_approx(Engine.time_scale, _set_scale):
		# Somebody else has taken over, and their speed counts.
		stop()
		return
	_age_sec += to_real_sec(delta)
	if _age_sec >= _freeze_sec + _hold_sec + _back_sec:
		stop()
		return
	_slow_to(_get_slowing())


func _get_slowing() -> float:
	if _age_sec < _freeze_sec:
		return FREEZE_SCALE
	var t: float = _age_sec - _freeze_sec - _hold_sec
	if t <= 0.0:
		return _slow_scale
	return lerpf(_slow_scale, 1.0, smoothstep(0.0, _back_sec, t))


func _slow_to(slowing: float) -> void:
	_note_frame()
	_slowing = slowing
	_set_scale = slowing * _found_scale
	Engine.time_scale = _set_scale


## The engine measures a frame at the speed that is set when the frame begins. A change counts from the next frame on.
static func _note_frame() -> void:
	var number: int = Engine.get_process_frames()
	if number != _frame_number:
		_frame_number = number
		# Under a speed that somebody else has set since, nothing of the slow motion is in the frame.
		_frame_slowing = _slowing if is_equal_approx(Engine.time_scale, _set_scale) else 1.0
