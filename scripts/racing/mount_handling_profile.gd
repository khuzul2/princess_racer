class_name MountHandlingProfile
extends Resource

# Species-specific Ground & 120 Hz Aerial Flight handling parameters (game-design.md §5).
# Supports real-time Feel & Stage Lab tuning and JSON / .tres persistence.

const USER_OVERRIDES_PATH: String = "user://mount_handling_overrides.json"

@export var mount_id: StringName = &"mount_horse"
@export var is_flying_mount: bool = false

# Ground Handling
@export var weight_kg: float = 500.0
@export var top_speed_mps: float = 19.2
@export var sprint_speed_mps: float = 23.4
@export var reverse_speed_mps: float = 5.0
@export var accel_mps2: float = 17.5
@export var brake_decel_mps2: float = 26.0
@export var coast_decel_mps2: float = 9.5
@export var base_turn_rate_rad_s: float = 2.45
@export var high_speed_turn_scale: float = 0.68
@export var drift_turn_bonus_mult: float = 1.38
@export var drift_grip: float = 0.78
@export var drift_charge_rate: float = 1.0
@export var jump_impulse_mps: float = 7.4
@export var double_jump_impulse_mps: float = 0.0
@export var max_jumps: int = 1
@export var width_m: float = 1.05
@export var offroad_speed_mult: float = 0.89
@export var signature_burst_bonus_mps: float = 6.2
@export var signature_cooldown_sec: float = 4.5

# 120 Hz Aerial Flight Handling (Flying Division)
@export var cruise_speed_mps: float = 21.0
@export var min_flight_speed_mps: float = 11.5
@export var max_dive_speed_mps: float = 31.0
@export var climb_lift_mps2: float = 13.8
@export var dive_gravity_gain_mps2: float = 14.5
@export var wingbeat_climb_impulse_mps: float = 4.8
@export var wingbeat_forward_surge_mps: float = 2.4
@export var pitch_rate_rad_s: float = 1.75
@export var bank_turn_rate_rad_s: float = 1.95
@export var bank_roll_response: float = 7.8
@export var max_bank_angle_deg: float = 44.0
@export var sky_drift_turn_mult: float = 1.42
@export var wingspan_m: float = 4.2

# Live Feel-Lab Multipliers (1.0 = baseline canonical tuning)
@export var tune_turn_authority: float = 1.0
@export var tune_drift_grip: float = 1.0
@export var tune_accel_surge: float = 1.0
@export var tune_flight_pitch_authority: float = 1.0
@export var tune_camera_fov_surge: float = 1.0


static func create_for_mount(md: MountData) -> MountHandlingProfile:
	var p: MountHandlingProfile = MountHandlingProfile.new()
	if md == null:
		return p
	p.mount_id = md.id
	p.is_flying_mount = (md.domain == MountData.MountDomain.SKY)
	p.wingspan_m = maxf(3.2, md.wingspan_m) if md.has_wings else 0.0

	var res_path: String = "res://data/mounts/handling/handling_%s.tres" % String(md.id)
	if ResourceLoader.exists(res_path):
		var loaded: MountHandlingProfile = ResourceLoader.load(res_path) as MountHandlingProfile
		if loaded != null:
			p = loaded.duplicate() as MountHandlingProfile

	_apply_species_preset(p, md.id)
	p.load_user_override_if_present()
	return p


static func _apply_species_preset(p: MountHandlingProfile, id: StringName) -> void:
	match id:
		&"mount_pony":
			p.top_speed_mps = 17.6
			p.accel_mps2 = 23.0
			p.base_turn_rate_rad_s = 3.15
			p.high_speed_turn_scale = 0.78
			p.drift_turn_bonus_mult = 1.46
			p.drift_grip = 0.84
			p.drift_charge_rate = 1.15
			p.jump_impulse_mps = 8.0
			p.max_jumps = 2 # Nimble Double-Vault!
			p.signature_burst_bonus_mps = 5.6
		&"mount_horse":
			p.top_speed_mps = 19.6
			p.accel_mps2 = 17.2
			p.base_turn_rate_rad_s = 2.40
			p.drift_grip = 0.76
			p.jump_impulse_mps = 7.3
			p.signature_burst_bonus_mps = 7.2 # Trample Charge!
		&"mount_unicorn":
			p.top_speed_mps = 19.2
			p.accel_mps2 = 19.6
			p.base_turn_rate_rad_s = 2.68
			p.drift_grip = 0.82
			p.drift_charge_rate = 1.28
			p.jump_impulse_mps = 7.7
			p.signature_burst_bonus_mps = 8.4 # Prismatic Blink Dash!
		&"mount_kirin":
			p.top_speed_mps = 20.6
			p.accel_mps2 = 21.0
			p.base_turn_rate_rad_s = 2.86
			p.drift_grip = 0.90
			p.drift_charge_rate = 1.24
			p.offroad_speed_mult = 1.00 # Cloud-Step ignores grass drag!
			p.jump_impulse_mps = 8.2
			p.signature_burst_bonus_mps = 7.5
		&"mount_lion":
			p.top_speed_mps = 21.0
			p.accel_mps2 = 24.2
			p.base_turn_rate_rad_s = 2.58
			p.drift_grip = 0.79
			p.jump_impulse_mps = 8.4
			p.signature_burst_bonus_mps = 8.2 # Solar Roar Blitz!
		&"mount_pegasus":
			p.is_flying_mount = true
			p.top_speed_mps = 17.8
			p.cruise_speed_mps = 20.8
			p.max_dive_speed_mps = 30.2
			p.climb_lift_mps2 = 15.2
			p.wingbeat_climb_impulse_mps = 5.3
			p.pitch_rate_rad_s = 1.92
			p.bank_turn_rate_rad_s = 2.25
			p.bank_roll_response = 8.8
			p.sky_drift_turn_mult = 1.48
			p.wingspan_m = 4.2
		&"mount_griffin":
			p.is_flying_mount = true
			p.top_speed_mps = 18.2
			p.cruise_speed_mps = 21.4
			p.max_dive_speed_mps = 31.2
			p.climb_lift_mps2 = 14.0
			p.wingbeat_climb_impulse_mps = 4.9
			p.pitch_rate_rad_s = 1.85
			p.bank_turn_rate_rad_s = 2.38
			p.bank_roll_response = 10.2 # Crisp Raptor roll-snap!
			p.sky_drift_turn_mult = 1.45
			p.drift_charge_rate = 1.22
			p.wingspan_m = 4.5
		&"mount_wyvern":
			p.is_flying_mount = true
			p.top_speed_mps = 17.5
			p.cruise_speed_mps = 21.6
			p.max_dive_speed_mps = 32.8
			p.climb_lift_mps2 = 12.8
			p.dive_gravity_gain_mps2 = 16.4
			p.bank_turn_rate_rad_s = 1.88
			p.bank_roll_response = 7.4
			p.sky_drift_turn_mult = 1.38
			p.wingspan_m = 4.8
		&"mount_alicorn":
			p.is_flying_mount = true
			p.top_speed_mps = 19.4
			p.cruise_speed_mps = 22.4
			p.max_dive_speed_mps = 32.2
			p.climb_lift_mps2 = 15.8
			p.wingbeat_climb_impulse_mps = 5.5
			p.pitch_rate_rad_s = 1.95
			p.bank_turn_rate_rad_s = 2.28
			p.bank_roll_response = 9.0
			p.sky_drift_turn_mult = 1.46
			p.drift_charge_rate = 1.26
			p.wingspan_m = 4.6
		&"mount_dragon":
			p.is_flying_mount = true
			p.top_speed_mps = 18.8
			p.cruise_speed_mps = 23.2
			p.max_dive_speed_mps = 34.5
			p.climb_lift_mps2 = 13.6
			p.dive_gravity_gain_mps2 = 17.2
			p.wingbeat_forward_surge_mps = 3.4
			p.pitch_rate_rad_s = 1.68
			p.bank_turn_rate_rad_s = 1.84
			p.bank_roll_response = 7.0
			p.sky_drift_turn_mult = 1.36
			p.signature_burst_bonus_mps = 9.2 # Sovereign Ember Jet!
			p.wingspan_m = 5.4

	var stats: Dictionary = MountStats.get_stats(id)
	if not stats.is_empty():
		if stats.has("weight_kg"):
			p.weight_kg = float(stats["weight_kg"])
		if stats.has("sprint_mps"):
			p.sprint_speed_mps = float(stats["sprint_mps"])
		if stats.has("accel_mps2"):
			p.accel_mps2 = float(stats["accel_mps2"])
		if stats.has("run_mps"):
			p.top_speed_mps = float(stats["run_mps"])
		if stats.has("turn_rad_s"):
			p.base_turn_rate_rad_s = float(stats["turn_rad_s"])
		if stats.has("highspeed_turn_scale"):
			p.high_speed_turn_scale = float(stats["highspeed_turn_scale"])
		if stats.has("jump_m"):
			p.jump_impulse_mps = MountStats.jump_impulse_for_height(float(stats["jump_m"]))
		if stats.has("double_jump_m"):
			var jump_m: float = float(stats.get("jump_m", 0.0))
			var double_jump_m: float = float(stats["double_jump_m"])
			if double_jump_m > jump_m:
				p.double_jump_impulse_mps = MountStats.jump_impulse_for_height(double_jump_m - jump_m)
				p.max_jumps = 2
			else:
				p.double_jump_impulse_mps = 0.0
				p.max_jumps = 1
		elif stats.has("jump_m"):
			p.double_jump_impulse_mps = 0.0
			p.max_jumps = 1
		if stats.has("width_m"):
			p.width_m = float(stats["width_m"])
		if stats.has("cruise_mps"):
			p.cruise_speed_mps = float(stats["cruise_mps"])
		if stats.has("bank_turn_rad_s"):
			p.bank_turn_rate_rad_s = float(stats["bank_turn_rad_s"])
		if stats.has("climb_mps2"):
			p.climb_lift_mps2 = float(stats["climb_mps2"])
		if stats.has("wingspan_m"):
			p.wingspan_m = float(stats["wingspan_m"])


func to_override_dict() -> Dictionary:
	return {
		"tune_turn_authority": tune_turn_authority,
		"tune_drift_grip": tune_drift_grip,
		"tune_accel_surge": tune_accel_surge,
		"tune_flight_pitch_authority": tune_flight_pitch_authority,
		"tune_camera_fov_surge": tune_camera_fov_surge,
	}


func apply_override_dict(d: Dictionary) -> void:
	tune_turn_authority = clampf(float(d.get("tune_turn_authority", 1.0)), 0.5, 1.8)
	tune_drift_grip = clampf(float(d.get("tune_drift_grip", 1.0)), 0.5, 1.6)
	tune_accel_surge = clampf(float(d.get("tune_accel_surge", 1.0)), 0.5, 1.8)
	tune_flight_pitch_authority = clampf(float(d.get("tune_flight_pitch_authority", 1.0)), 0.5, 1.8)
	tune_camera_fov_surge = clampf(float(d.get("tune_camera_fov_surge", 1.0)), 0.4, 1.8)


func reset_tuning_multipliers() -> void:
	tune_turn_authority = 1.0
	tune_drift_grip = 1.0
	tune_accel_surge = 1.0
	tune_flight_pitch_authority = 1.0
	tune_camera_fov_surge = 1.0


func load_user_override_if_present() -> void:
	if not FileAccess.file_exists(USER_OVERRIDES_PATH):
		return
	var f: FileAccess = FileAccess.open(USER_OVERRIDES_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		var all_d: Dictionary = parsed as Dictionary
		var key: String = String(mount_id)
		if all_d.get(key, null) is Dictionary:
			apply_override_dict(all_d[key] as Dictionary)


func save_user_override() -> Error:
	var all_d: Dictionary = {}
	if FileAccess.file_exists(USER_OVERRIDES_PATH):
		var rf: FileAccess = FileAccess.open(USER_OVERRIDES_PATH, FileAccess.READ)
		if rf != null:
			var parsed: Variant = JSON.parse_string(rf.get_as_text())
			rf.close()
			if parsed is Dictionary:
				all_d = parsed as Dictionary
	all_d[String(mount_id)] = to_override_dict()
	var wf: FileAccess = FileAccess.open(USER_OVERRIDES_PATH, FileAccess.WRITE)
	if wf == null:
		return FileAccess.get_open_error()
	wf.store_string(JSON.stringify(all_d, "\t"))
	wf.close()
	return OK
