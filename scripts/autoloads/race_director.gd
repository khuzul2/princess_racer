extends Node

enum RaceState {
	IDLE = 0,
	COUNTDOWN = 1,
	RACING = 2,
	SNATCH_CLIMAX = 3,
	FINISHED = 4,
}

signal race_state_changed(new_state: RaceState)
signal lap_completed(racer_id: StringName, lap_index: int)
signal prince_snatched(racer_id: StringName, prince_id: StringName)

var current_state: RaceState = RaceState.IDLE
var active_track_id: StringName = &"track_01_meadowbrook"
var race_elapsed_seconds: float = 0.0
var total_laps: int = 3
var _racer_progress: Dictionary = {}


func start_race(track_id: StringName = &"track_01_meadowbrook", laps: int = 3) -> void:
	active_track_id = track_id
	total_laps = maxi(1, laps)
	race_elapsed_seconds = 0.0
	_racer_progress.clear()
	set_race_state(RaceState.COUNTDOWN)


func set_race_state(new_state: RaceState) -> void:
	if current_state == new_state:
		return
	current_state = new_state
	race_state_changed.emit(current_state)


func update_racer_progress(racer_id: StringName, normalized_progress: float, lap_index: int) -> void:
	var prev_lap: int = int(_racer_progress.get(racer_id, {}).get("lap", 0))
	_racer_progress[racer_id] = {
		"progress": clampf(normalized_progress, 0.0, 1.0),
		"lap": lap_index,
	}
	if lap_index > prev_lap:
		lap_completed.emit(racer_id, lap_index)


func notify_prince_snatched(racer_id: StringName, prince_id: StringName) -> void:
	set_race_state(RaceState.SNATCH_CLIMAX)
	prince_snatched.emit(racer_id, prince_id)


func reset_race() -> void:
	race_elapsed_seconds = 0.0
	_racer_progress.clear()
	set_race_state(RaceState.IDLE)
