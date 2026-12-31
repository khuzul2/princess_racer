class_name SlowMotion
extends Node

## Slows the whole game down for a moment. It always gives back the speed that it found: at the end, when the game is
## paused, when the scene goes away, and when somebody else sets another speed in the meantime.
## All times are real seconds, counted from the length of the frames, so a recorded film shows the same as the game.

signal time_runs_on

## Never 0, because then no frame would have a length and the time would stand still for ever.
const FREEZE_SCALE: float = 0.04
const LONGEST_SEC: float = 1.5

var _is_on: bool = false
var _found_scale: float = 1.0
var _set_scale: float = 1.0
## Speed with which the length of the running frame was made, and the number of that frame
var _frame_scale: float = 1.0
var _frame_number: int = -1
var _age_sec: float = 0.0
var _freeze_sec: float = 0.0
var _hold_sec: float = 0.0
var _back_sec: float = 0.0
var _slow_scale: float = 1.0
var _has_told: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100


func _exit_tree() -> void:
	_has_told = true
	stop()


func is_on() -> bool:
	return _is_on


## Real length of a frame whose scaled length is `delta`
func to_real_sec(delta: float) -> float:
	return delta / maxf(_frame_scale, 0.001)


## Stands almost still for `freeze_sec`, runs at `scale` for `hold_sec`, and needs `back_sec` to come back to full speed.
func start(freeze_sec: float, hold_sec: float, back_sec: float, scale: float) -> void:
	if not is_inside_tree():
		return
	_note_frame()
	if not _is_on:
		_found_scale = Engine.time_scale
	_is_on = true
	_has_told = false
	_age_sec = 0.0
	_freeze_sec = freeze_sec
	_hold_sec = minf(hold_sec, LONGEST_SEC)
	_back_sec = back_sec
	_slow_scale = clampf(scale, FREEZE_SCALE, 1.0)
	_set_engine_scale(_get_scale())


func stop() -> void:
	if not _is_on:
		return
	_note_frame()
	_is_on = false
	if is_equal_approx(Engine.time_scale, _set_scale):
		Engine.time_scale = _found_scale
	if not _has_told:
		_has_told = true
		time_runs_on.emit()


## The engine measures a frame at the speed that is set when the frame begins. A change counts from the next frame on.
func _note_frame() -> void:
	var number: int = Engine.get_process_frames()
	if number != _frame_number:
		_frame_number = number
		_frame_scale = Engine.time_scale


func _process(delta: float) -> void:
	_note_frame()
	if not _is_on:
		return
	if not is_equal_approx(Engine.time_scale, _set_scale):
		# Somebody else has taken over, and their speed counts.
		stop()
		return
	_age_sec += to_real_sec(delta)
	if _age_sec >= _freeze_sec + _hold_sec and not _has_told:
		_has_told = true
		time_runs_on.emit()
	if _age_sec >= _freeze_sec + _hold_sec + _back_sec:
		stop()
		return
	_set_engine_scale(_get_scale())


func _get_scale() -> float:
	if _age_sec < _freeze_sec:
		return FREEZE_SCALE * _found_scale
	var t: float = _age_sec - _freeze_sec - _hold_sec
	if t <= 0.0:
		return _slow_scale * _found_scale
	return lerpf(_slow_scale, 1.0, smoothstep(0.0, _back_sec, t)) * _found_scale


func _set_engine_scale(scale: float) -> void:
	_set_scale = scale
	Engine.time_scale = scale
