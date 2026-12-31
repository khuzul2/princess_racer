class_name CombatSounds3D
extends Node3D

## Plays the files in assets/audio/combat at a place in the world, each time with a slightly different pitch.

const FOLDER: String = "res://assets/audio/combat/"
const PLAYERS: int = 14
const BUS: StringName = &"Combat"
const LOUDEST_DB: float = -1.0
const PITCH_SPREAD: float = 0.06
## The same sound twice within this time is only louder, not better.
const SHORTEST_REPEAT_SEC: float = 0.045

## The files are recorded at very different loudness. This brings them to one level, in dB.
const LEVEL_DB: Dictionary = {
	&"hit_light": -3.0,
	&"hit_heavy": -1.0,
	&"whoosh_big": -4.0,
	&"launch": -13.0,
	&"armor_clatter": -8.0,
	&"straw_burst": 1.0,
	&"finisher_start": -12.0,
	&"finisher_boom": 0.0,
	&"dizzy": -5.0,
}
## Silence at the start of a file that would make a blow sound late
const START_SEC: Dictionary = {
	&"straw_burst": 0.08,
}

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer3D] = []
var _next: int = 0
## Real time, counted from the length of the frames, so that a recorded film sounds like the game
var _clock_sec: float = 0.0
var _last_played_sec: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	# A paused game finishes the sound that has begun.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_set_up_bus()
	for sound: StringName in LEVEL_DB:
		var path: String = FOLDER + String(sound) + ".mp3"
		if ResourceLoader.exists(path):
			_streams[sound] = ResourceLoader.load(path) as AudioStream
	for i: int in range(PLAYERS):
		var p: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		p.name = "Player%02d" % i
		p.top_level = true
		p.unit_size = 13.0
		p.max_distance = 90.0
		p.panning_strength = 0.6
		p.attenuation_filter_cutoff_hz = 20500.0
		p.max_polyphony = 1
		p.bus = BUS
		add_child(p)
		_players.append(p)


## A full charge plays several loud sounds at once. Without a limiter their sum would crackle.
static func _set_up_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	var i: int = AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, &"Master")
	var limiter: AudioEffectHardLimiter = AudioEffectHardLimiter.new()
	limiter.ceiling_db = LOUDEST_DB
	AudioServer.add_bus_effect(i, limiter)


func _process(delta: float) -> void:
	_clock_sec += SlowMotion.to_real_sec(delta)


func has_sound(sound: StringName) -> bool:
	return _streams.has(sound)


func get_playing_count() -> int:
	var n: int = 0
	for p: AudioStreamPlayer3D in _players:
		if p.playing:
			n += 1
	return n


## `extra_db` on top of the evened-out level, `pitch` above 1 for something small.
func play(sound: StringName, at: Vector3, extra_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream: AudioStream = _streams.get(sound, null) as AudioStream
	if stream == null or not is_inside_tree():
		return
	if _clock_sec - float(_last_played_sec.get(sound, -1.0)) < SHORTEST_REPEAT_SEC:
		return
	_last_played_sec[sound] = _clock_sec
	var p: AudioStreamPlayer3D = _pick_player()
	p.stream = stream
	p.global_position = at
	p.volume_db = float(LEVEL_DB[sound]) + extra_db
	p.pitch_scale = pitch * _rng.randf_range(1.0 - PITCH_SPREAD, 1.0 + PITCH_SPREAD)
	p.play(float(START_SEC.get(sound, 0.0)))


## The next free player, or the one that has played longest.
func _pick_player() -> AudioStreamPlayer3D:
	for i: int in range(PLAYERS):
		var p: AudioStreamPlayer3D = _players[(_next + i) % PLAYERS]
		if not p.playing:
			_next = (_next + i + 1) % PLAYERS
			return p
	var oldest: AudioStreamPlayer3D = _players[_next]
	_next = (_next + 1) % PLAYERS
	return oldest


func stop_all() -> void:
	for p: AudioStreamPlayer3D in _players:
		p.stop()


## Plays nothing any more, for the way back to the menu.
func fall_silent() -> void:
	_streams.clear()
	stop_all()
