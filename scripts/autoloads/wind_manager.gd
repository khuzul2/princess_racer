extends Node

# Unified World Wind Field Autoload (Single Source of Truth for Clouds, Valley Mist,
# Princess Cloth & Hair, Mount Fur/Mane/Tail/Feathers, Sky-Ring Ribbons, Royal Flags & Foliage).
#
# Defaults to CALM / INACTIVE (0.0 m/s) in menus, Royal Persona, Royal Stables & Gate B turntables
# so studio wind presets and 0.000 mm determinism stay untouched. Playable tracks & hubs activate a
# live wind preset (default: Spring Breeze, 5.8 m/s WSW -> ENE) with continuous advection & rolling gusts.

signal wind_state_changed(preset_index: int, speed_mps: float, yaw_deg: float)

enum WorldWindPreset {
	CALM = 0,
	SPRING_BREEZE = 1,
	HIGHLAND_WIND = 2,
	STORM_GALE = 3,
}

const PRESET_SPECS: Array[Dictionary] = [
	{"id": "calm", "label": "Calm (0 m/s)", "speed_mps": 0.0, "gust_amp": 0.0, "gust_period": 14.0},
	{"id": "breeze", "label": "Spring Breeze (6 m/s)", "speed_mps": 5.8, "gust_amp": 3.4, "gust_period": 11.5},
	{"id": "highland", "label": "Highland Wind (12 m/s)", "speed_mps": 11.5, "gust_amp": 5.2, "gust_period": 8.5},
	{"id": "gale", "label": "Storm Gale (19 m/s)", "speed_mps": 18.5, "gust_amp": 7.0, "gust_period": 6.2},
]

var ambient_active: bool = false
var current_preset: int = WorldWindPreset.CALM
# Prevailing breeze compass yaw in degrees (108 deg = (+0.95, 0, -0.31) WSW -> ENE blowing cleanly Left->Right across Courtyard & Eyrie!)
var wind_yaw_deg: float = 108.0
var base_speed_mps: float = 0.0
var gust_amp_mps: float = 0.0
var gust_period_s: float = 11.5

var _sim_time: float = 0.0
var _travel_ws: Vector3 = Vector3.ZERO
var _wave_phase: float = 0.0
var _gust_wave_phase: float = 0.0
var _manual_gust_timer: float = 0.0
var _manual_gust_duration: float = 2.6
var _manual_gust_strength: float = 0.0

var _live_wind_ws: Vector3 = Vector3.ZERO
var _live_intensity: float = 0.0
var _live_gust_env: float = 0.0


func _ready() -> void:
	_push_shader_globals()


func _process(delta: float) -> void:
	var dt: float = clampf(delta, 0.0, 0.05)
	_step_wind(dt)


func set_world_wind_preset(preset_idx: int, activate: bool = true) -> void:
	current_preset = clampi(preset_idx, 0, PRESET_SPECS.size() - 1)
	var sp: Dictionary = PRESET_SPECS[current_preset]
	base_speed_mps = float(sp["speed_mps"])
	gust_amp_mps = float(sp["gust_amp"])
	gust_period_s = float(sp["gust_period"])
	ambient_active = activate and (base_speed_mps > 0.01 or _manual_gust_timer > 0.0)
	if not ambient_active:
		_live_wind_ws = Vector3.ZERO
		_live_intensity = 0.0
		_live_gust_env = 0.0
	_push_shader_globals()
	wind_state_changed.emit(current_preset, base_speed_mps, wind_yaw_deg)


func cycle_world_wind_preset() -> int:
	var nxt: int = (current_preset + 1) % PRESET_SPECS.size()
	set_world_wind_preset(nxt, nxt > 0)
	return nxt


func set_wind_direction_deg(yaw_deg: float) -> void:
	wind_yaw_deg = wrapf(yaw_deg, -180.0, 180.0)
	_push_shader_globals()
	wind_state_changed.emit(current_preset, base_speed_mps, wind_yaw_deg)


func set_ambient_disabled() -> void:
	ambient_active = false
	current_preset = WorldWindPreset.CALM
	base_speed_mps = 0.0
	gust_amp_mps = 0.0
	_manual_gust_timer = 0.0
	_manual_gust_strength = 0.0
	_live_wind_ws = Vector3.ZERO
	_live_intensity = 0.0
	_live_gust_env = 0.0
	_push_shader_globals()


func trigger_gust(extra_mps: float = 8.5, duration_s: float = 2.8) -> void:
	_manual_gust_strength = maxf(_manual_gust_strength, clampf(extra_mps, 1.0, 16.0))
	_manual_gust_duration = maxf(0.5, duration_s)
	_manual_gust_timer = maxf(_manual_gust_timer, _manual_gust_duration)
	ambient_active = true


func reset_deterministic_clock() -> void:
	_sim_time = 0.0
	_travel_ws = Vector3.ZERO
	_wave_phase = 0.0
	_gust_wave_phase = 0.0
	_step_wind(0.0)


func advance_deterministic(dt: float) -> void:
	_step_wind(maxf(0.0, dt))


func is_ambient_wind_active() -> bool:
	return ambient_active and (_live_wind_ws.length_squared() > 0.0025 or _manual_gust_timer > 0.0)


func get_preset_label(preset_idx: int = -1) -> String:
	var idx: int = clampi(current_preset if preset_idx < 0 else preset_idx, 0, PRESET_SPECS.size() - 1)
	return String(PRESET_SPECS[idx]["label"])


func get_wind_dir_ws() -> Vector3:
	var r: float = deg_to_rad(wind_yaw_deg)
	return Vector3(sin(r), 0.0, cos(r)).normalized()


func get_live_wind_velocity_mps() -> Vector3:
	return _live_wind_ws


func get_live_gust_envelope() -> float:
	return _live_gust_env


func sample_gust_envelope(world_pos: Vector3) -> float:
	if not ambient_active:
		return 0.0
	var dir_ws: Vector3 = get_wind_dir_ws()
	var along: float = world_pos.x * dir_ws.x + world_pos.z * dir_ws.z
	var wave_a: float = 0.5 + 0.5 * sin(along * 0.026 - _gust_wave_phase)
	var wave_b: float = 0.5 + 0.5 * cos(along * 0.015 + (world_pos.x * dir_ws.z - world_pos.z * dir_ws.x) * 0.018 - _gust_wave_phase * 0.72)
	var nat_gust: float = clampf(pow(maxf(0.0, wave_a * 0.68 + wave_b * 0.32), 1.5), 0.0, 1.0)
	var man_env: float = 0.0
	if _manual_gust_timer > 0.0:
		var u: float = clampf(_manual_gust_timer / maxf(0.1, _manual_gust_duration), 0.0, 1.0)
		man_env = sin(u * PI)
	return clampf(maxf(nat_gust, man_env), 0.0, 1.0)


func sample_wind_velocity_mps(world_pos: Vector3) -> Vector3:
	if not ambient_active:
		return Vector3.ZERO
	var dir_ws: Vector3 = get_wind_dir_ws()
	var right_ws: Vector3 = Vector3(-dir_ws.z, 0.0, dir_ws.x)
	var along: float = world_pos.x * dir_ws.x + world_pos.z * dir_ws.z
	var gust_local: float = sample_gust_envelope(world_pos)
	var man_mps: float = 0.0
	if _manual_gust_timer > 0.0:
		var u: float = clampf(_manual_gust_timer / maxf(0.1, _manual_gust_duration), 0.0, 1.0)
		man_mps = _manual_gust_strength * sin(u * PI)
	var speed_local: float = base_speed_mps + gust_amp_mps * gust_local + man_mps
	# Subtle altitude wind-shear boost (higher Eyrie / sky rings feel crisper breeze)
	var alt_boost: float = 1.0 + clampf(world_pos.y / 85.0, 0.0, 0.35)
	speed_local *= alt_boost
	# Organic lateral eddy sway & slight upward updraft lift on gusts
	var eddy_lat: float = sin(along * 0.045 - _wave_phase * 0.85) * (0.12 * speed_local)
	var eddy_up: float = (0.04 + 0.08 * gust_local) * speed_local * sin(along * 0.032 - _wave_phase * 0.60)
	return dir_ws * speed_local + right_ws * eddy_lat + Vector3.UP * eddy_up


func _step_wind(dt: float) -> void:
	_sim_time += dt
	var man_mps: float = 0.0
	var man_env: float = 0.0
	if _manual_gust_timer > 0.0:
		_manual_gust_timer = maxf(0.0, _manual_gust_timer - dt)
		var u: float = clampf(_manual_gust_timer / maxf(0.1, _manual_gust_duration), 0.0, 1.0)
		man_env = sin(u * PI)
		man_mps = _manual_gust_strength * man_env
		if _manual_gust_timer <= 0.0:
			_manual_gust_strength = 0.0
			if base_speed_mps <= 0.01:
				ambient_active = false

	if not ambient_active:
		_live_wind_ws = Vector3.ZERO
		_live_intensity = 0.0
		_live_gust_env = 0.0
		_push_shader_globals()
		return

	var dir_ws: Vector3 = get_wind_dir_ws()
	var g_freq: float = TAU / maxf(3.0, gust_period_s)
	var raw_nat: float = 0.5 + 0.36 * sin(_sim_time * g_freq) + 0.14 * cos(_sim_time * g_freq * 0.57 + 1.1)
	var nat_env: float = clampf(pow(maxf(0.0, raw_nat), 1.35), 0.0, 1.0)
	_live_gust_env = clampf(maxf(nat_env, man_env), 0.0, 1.0)

	var eff_speed: float = base_speed_mps + gust_amp_mps * nat_env + man_mps
	_live_wind_ws = dir_ws * eff_speed
	_live_intensity = clampf(eff_speed / 10.0, 0.0, 2.4)

	# Integrate advection travel & wave phase continuously so live wind changes never pop or jump backward!
	_travel_ws += _live_wind_ws * dt
	# Keep _travel_ws nicely bounded inside [-16000, +16000] to avoid float32 precision drift in multi-hour play
	_travel_ws.x = wrapf(_travel_ws.x, -8000.0, 8000.0)
	_travel_ws.z = wrapf(_travel_ws.z, -8000.0, 8000.0)

	var wave_spd: float = 1.65 + eff_speed * 0.34
	_wave_phase = fposmod(_wave_phase + wave_spd * dt, TAU * 1024.0)
	var gust_spd: float = 0.65 + eff_speed * 0.14
	_gust_wave_phase = fposmod(_gust_wave_phase + gust_spd * dt, TAU * 1024.0)

	_push_shader_globals()


func _push_shader_globals() -> void:
	var w_yaw: float = deg_to_rad(wind_yaw_deg)
	var active_f: float = 1.0 if ambient_active else 0.0
	RenderingServer.global_shader_parameter_set(
		"g_world_wind_vec",
		Quaternion(_live_wind_ws.x, _live_wind_ws.y, _live_wind_ws.z, _live_intensity)
	)
	RenderingServer.global_shader_parameter_set(
		"g_world_wind_travel",
		Quaternion(_travel_ws.x, _travel_ws.y, _travel_ws.z, _wave_phase)
	)
	RenderingServer.global_shader_parameter_set(
		"g_world_wind_gust",
		Quaternion(_live_gust_env, _gust_wave_phase, w_yaw, active_f)
	)
