class_name AerialLocomotionController
extends LocomotionController

# Milestone 9 / Proving Grounds 120 Hz Aerial Flight Engine for the 5 Sky-Wing Flying Mounts.
# Supports seamless Ground-Taxi <-> Ceremonial Cliff Leap / Double-Tap Takeoff <-> 120 Hz Energy Flight
# (pitch-for-speed dive/climb, Air-Brake Sky-Drifts, Low-Altitude Skim Rush, Wind-Road Assist, and flare landing anywhere).

const StepUp = preload("res://scripts/racing/step_up_helper.gd")
const DRIFT_TIER_1_SEC: float = 0.58
const DRIFT_TIER_2_SEC: float = 1.32
const DRIFT_TIER_3_SEC: float = 2.15
const GROUND_GRAVITY_MPS2: float = 19.0
const SKIM_RUSH_MAX_AGL_M: float = 10.2
const SKIM_RUSH_MIN_AGL_M: float = 0.6

var _is_flying: bool = false
var _heading_yaw: float = 0.0
var _pitch_rad: float = 0.0
var _bank_rad: float = 0.0
var _airspeed_mps: float = 0.0
var _ground_speed_mps: float = 0.0

var _boost_bonus_mps: float = 0.0
var _boost_timer: float = 0.0
var _signature_timer: float = 0.0
var _signature_cooldown: float = 0.0
var _updraft_lift_vel: float = 0.0

var _is_sky_drifting: bool = false
var _drift_dir: float = 0.0
var _drift_charge_sec: float = 0.0
var _drift_tier: int = 0
var _is_skim_rush: bool = false

var _wingbeat_cooldown: float = 0.0
var _cliff_air_grace_sec: float = 0.0
var _landing_requested: bool = false
var _agl_m: float = 0.0
var _is_hovering: bool = false
var _vertical_assist_vel: float = 0.0
var _boundary_turnback_active: bool = false
var _stepped_up_last_frame: bool = false
var _last_floor_y: float = NAN

var _wind_road_active: bool = false
var _wind_road_tangent: Vector3 = Vector3.FORWARD
var _wind_road_target_pos: Vector3 = Vector3.ZERO


func setup_controller(racer: CharacterBody3D, profile: MountHandlingProfile) -> void:
	super.setup_controller(racer, profile)
	if _racer != null:
		_heading_yaw = _racer.global_rotation.y


func reset_state() -> void:
	_set_flying_mode(false)
	_pitch_rad = 0.0
	_bank_rad = 0.0
	_airspeed_mps = 0.0
	_ground_speed_mps = 0.0
	_boost_bonus_mps = 0.0
	_boost_timer = 0.0
	_signature_timer = 0.0
	_signature_cooldown = 0.0
	_updraft_lift_vel = 0.0
	_is_sky_drifting = false
	_drift_charge_sec = 0.0
	_drift_tier = 0
	_landing_requested = false
	_is_hovering = false
	_vertical_assist_vel = 0.0
	_boundary_turnback_active = false
	_stepped_up_last_frame = false
	_last_floor_y = NAN
	_reset_wall_glance_state()
	if _racer != null:
		_heading_yaw = _racer.global_rotation.y
		_racer.velocity = Vector3.ZERO


func sync_heading_from_racer() -> void:
	_reset_wall_glance_state()
	_stepped_up_last_frame = false
	_last_floor_y = NAN
	if _racer != null:
		_heading_yaw = _racer.global_rotation.y


func engage_midair_flight_transfer(yaw_rad: float) -> void:
	_heading_yaw = yaw_rad
	if _racer != null:
		_racer.global_rotation.y = yaw_rad
	_engage_liftoff(2.2, 2.0)


func cancel_safe_landing_for_dismount() -> void:
	_landing_requested = false


func apply_boundary_wind_turnback(inward_dir_ws: Vector3, radial_strength: float, ceiling_strength: float, delta: float) -> void:
	if _racer == null:
		return
	_boundary_turnback_active = (radial_strength > 0.05 or ceiling_strength > 0.05)
	if radial_strength > 0.25:
		_reset_wall_glance_state()
	if radial_strength > 0.001:
		var desired_yaw: float = atan2(-inward_dir_ws.x, -inward_dir_ws.z)
		var turn_k: float = clampf(delta * (2.2 + radial_strength * 5.2), 0.0, 1.0)
		var yaw_diff: float = angle_difference(_heading_yaw, desired_yaw)
		_heading_yaw = lerp_angle(_heading_yaw, desired_yaw, turn_k)
		_racer.global_rotation.y = _heading_yaw
		_bank_rad = lerpf(_bank_rad, clampf(-yaw_diff * 0.65, -0.58, 0.58), minf(1.0, delta * 7.0))
		if _is_flying:
			_is_hovering = false
			_airspeed_mps = maxf(_airspeed_mps, (_profile.cruise_speed_mps if _profile != null else 20.0) * 0.72)
	if ceiling_strength > 0.001 and _is_flying:
		var target_down_pitch: float = lerpf(-0.04, -0.26, ceiling_strength)
		_pitch_rad = lerpf(_pitch_rad, minf(_pitch_rad, target_down_pitch), clampf(delta * (3.5 + ceiling_strength * 5.5), 0.0, 1.0))
		_updraft_lift_vel = minf(_updraft_lift_vel, 0.0)
		_vertical_assist_vel = minf(_vertical_assist_vel, -lerpf(1.5, 5.5, ceiling_strength))


func apply_rail_assist_yaw(yaw_delta_rad: float) -> void:
	if _racer == null or absf(yaw_delta_rad) < 1e-6:
		return
	_heading_yaw = wrapf(_heading_yaw + yaw_delta_rad, -PI, PI)
	_racer.global_rotation.y = _heading_yaw
	var fwd_dir: Vector3 = Vector3(-sin(_heading_yaw), 0.0, -cos(_heading_yaw))
	var cur_planar: Vector3 = Vector3(_racer.velocity.x, 0.0, _racer.velocity.z)
	var spd: float = cur_planar.length()
	if spd > 0.1:
		var blended: Vector3 = cur_planar.lerp(fwd_dir * spd, 0.65)
		_racer.velocity.x = blended.x
		_racer.velocity.z = blended.z


func apply_external_boost(bonus_mps: float, duration_sec: float) -> void:
	_boost_bonus_mps = maxf(_boost_bonus_mps, bonus_mps)
	_boost_timer = maxf(_boost_timer, duration_sec)
	if _is_flying:
		_airspeed_mps = maxf(_airspeed_mps, (_profile.cruise_speed_mps if _profile != null else 21.0) + bonus_mps * 0.75)
	else:
		_ground_speed_mps = maxf(_ground_speed_mps, (_profile.top_speed_mps if _profile != null else 18.0) * 0.85 + bonus_mps * 0.6)


func apply_jump_ramp_impulse(up_mps: float, forward_bonus_mps: float) -> void:
	if _racer == null:
		return
	if not _is_flying:
		_engage_liftoff(maxf(up_mps, 6.2), forward_bonus_mps)
	else:
		apply_external_boost(forward_bonus_mps, 1.4)


func apply_updraft_lift(lift_mps2: float, delta: float) -> void:
	if not _is_flying:
		_engage_liftoff(5.5, 3.0)
	_updraft_lift_vel = clampf(_updraft_lift_vel + lift_mps2 * delta, 0.0, 11.5)


func set_wind_road_corridor(active: bool, tangent_ws: Vector3, target_pos_ws: Vector3) -> void:
	_wind_road_active = active
	if tangent_ws.length_squared() > 0.001:
		_wind_road_tangent = tangent_ws.normalized()
	_wind_road_target_pos = target_pos_ws


func can_dismount_now() -> bool:
	if _racer == null:
		return false
	if not _is_flying:
		return (_racer.is_on_floor() or _stepped_up_last_frame) and absf(_ground_speed_mps) < 6.0
	return _agl_m <= 2.6


func request_safe_landing_for_dismount() -> void:
	_landing_requested = true
	if _is_flying and _agl_m <= 2.8:
		_touchdown_to_ground()


func is_flying_active() -> bool:
	return _is_flying


func get_forward_speed_mps() -> float:
	return _airspeed_mps if _is_flying else absf(_ground_speed_mps)


func get_max_reference_speed_mps() -> float:
	if _profile == null:
		return 22.0
	return _profile.cruise_speed_mps if _is_flying else _profile.top_speed_mps


func get_dive_fold_weight() -> float:
	if not _is_flying:
		return 0.0
	return clampf((-_pitch_rad - 0.22) / 0.62, 0.0, 1.0)


func physics_step(delta: float, input_state: Dictionary) -> void:
	if _racer == null or _profile == null:
		return

	_agl_m = _measure_altitude_agl()

	if _boost_timer > 0.0:
		_boost_timer = maxf(0.0, _boost_timer - delta)
		if _boost_timer <= 0.0:
			_boost_bonus_mps = move_toward(_boost_bonus_mps, 0.0, 12.0 * delta)
	else:
		_boost_bonus_mps = move_toward(_boost_bonus_mps, 0.0, 12.0 * delta)

	if _signature_timer > 0.0:
		_signature_timer = maxf(0.0, _signature_timer - delta)
	if _signature_cooldown > 0.0:
		_signature_cooldown = maxf(0.0, _signature_cooldown - delta)
	if _wingbeat_cooldown > 0.0:
		_wingbeat_cooldown = maxf(0.0, _wingbeat_cooldown - delta)
	_updraft_lift_vel = move_toward(_updraft_lift_vel, 0.0, 9.5 * delta)

	var sig_just: bool = bool(input_state.get("signature_just_pressed", false))
	if sig_just and _signature_cooldown <= 0.0:
		_signature_cooldown = _profile.signature_cooldown_sec
		_signature_timer = 1.45
		apply_external_boost(_profile.signature_burst_bonus_mps * _profile.tune_accel_surge, 1.45)
		signature_burst_triggered.emit(_profile.mount_id)

	if not _is_flying:
		_step_ground_taxi(delta, input_state)
	else:
		# 120 Hz Sub-Stepped Flight Integration (2 substeps at 60 Hz physics tick)
		var sub_dt: float = delta * 0.5
		_step_flight_substep(sub_dt, input_state, true)
		_step_flight_substep(sub_dt, input_state, false)
		var pre_col_vel: Vector3 = _racer.velocity
		_racer.move_and_slide()
		# V12 Graceful Aerial Glance-Deflection: solid rocks, trees, canopies, viaduct piers & ring rims deflect smoothly instead of snagging!
		var sc_cnt: int = _racer.get_slide_collision_count()
		if sc_cnt > 0:
			var sum_nrm: Vector3 = Vector3.ZERO
			var has_wall_hit: bool = false
			for ci: int in range(sc_cnt):
				var col_i: KinematicCollision3D = _racer.get_slide_collision(ci)
				if col_i == null:
					continue
				var cn: Vector3 = col_i.get_normal()
				if cn.y < 0.72:
					sum_nrm += cn
					has_wall_hit = true
			if has_wall_hit and sum_nrm.length_squared() > 0.001:
				var wall_n: Vector3 = sum_nrm.normalized()
				var vn: float = pre_col_vel.dot(wall_n)
				if vn < 0.0:
					var tang_v: Vector3 = pre_col_vel - wall_n * vn
					var bounce_mag: float = clampf(-vn * 0.42, 3.2, 8.5)
					_racer.velocity = tang_v * 0.78 + wall_n * bounce_mag
					_airspeed_mps = clampf(_racer.velocity.length(), _profile.min_flight_speed_mps * 0.55, _profile.max_dive_speed_mps)
					var horiz_def: Vector3 = Vector3(_racer.velocity.x, 0.0, _racer.velocity.z)
					if horiz_def.length_squared() > 1.0:
						var def_yaw: float = atan2(-horiz_def.x, -horiz_def.z)
						_heading_yaw = lerp_angle(_heading_yaw, def_yaw, 0.35)
						_racer.global_rotation.y = _heading_yaw

		var skim_now: bool = (_agl_m >= SKIM_RUSH_MIN_AGL_M and _agl_m <= SKIM_RUSH_MAX_AGL_M and _airspeed_mps >= 13.5)
		if skim_now != _is_skim_rush:
			_is_skim_rush = skim_now
			skim_rush_state_changed.emit(_is_skim_rush)

		# Auto-flare touchdown when descending gently onto flat ground or requesting landing
		var brake_held: bool = bool(input_state.get("brake_held", false))
		if (_racer.is_on_floor() and _pitch_rad <= 0.08 and (brake_held or _landing_requested or _airspeed_mps <= _profile.min_flight_speed_mps + 2.5)) or (_landing_requested and _agl_m <= 1.4):
			_touchdown_to_ground()


func _step_ground_taxi(delta: float, input_state: Dictionary) -> void:
	var move_vec: Vector2 = input_state.get("move", Vector2.ZERO) as Vector2
	var steer_in: float = clampf(-move_vec.x, -1.0, 1.0)
	var throttle_in: float = clampf(-move_vec.y, -1.0, 1.0)
	if bool(input_state.get("auto_gallop", false)) and throttle_in > -0.15:
		throttle_in = maxf(throttle_in, 0.85)
	if bool(input_state.get("mouse_steers_mount", false)) and absf(steer_in) < 0.08 and (_ground_speed_mps > 1.0 or throttle_in > 0.15):
		var cam_yaw_t: float = float(input_state.get("camera_yaw_rad", _heading_yaw))
		steer_in = clampf(angle_difference(_heading_yaw, cam_yaw_t) * 1.35, -0.72, 0.72)
	var jump_just: bool = bool(input_state.get("jump_just_pressed", false))
	var brake_held: bool = bool(input_state.get("brake_held", false))

	var grounded: bool = _racer.is_on_floor() or _stepped_up_last_frame
	if not grounded:
		_cliff_air_grace_sec += delta
		# Running off the High Eyrie cliff ledge automatically launches Ceremonial Flight!
		if (_cliff_air_grace_sec >= 0.20 and _agl_m > 2.2) or jump_just:
			_engage_liftoff(3.2 if not jump_just else 5.8, 5.5)
			return
	else:
		_cliff_air_grace_sec = 0.0

	if jump_just and grounded:
		# Single hop if stationary, immediate Wingbeat Liftoff if trotting/cantering or pressed again in air!
		if _ground_speed_mps >= 3.2:
			_engage_liftoff(6.4, 3.8)
			return
		else:
			_racer.velocity.y = 6.8
			grounded = false
			_stepped_up_last_frame = false
			jump_or_wingbeat_triggered.emit(false)

	var eff_top: float = _profile.top_speed_mps + _boost_bonus_mps
	if brake_held:
		_ground_speed_mps = move_toward(_ground_speed_mps, 0.0, 24.0 * delta)
	elif throttle_in > 0.05:
		_ground_speed_mps = move_toward(_ground_speed_mps, eff_top * throttle_in, _profile.accel_mps2 * _profile.tune_accel_surge * delta)
	elif throttle_in < -0.10:
		_ground_speed_mps = move_toward(_ground_speed_mps, -4.2 * absf(throttle_in), 14.0 * delta)
	else:
		_ground_speed_mps = move_toward(_ground_speed_mps, 0.0, 10.5 * delta)

	var yaw_rate: float = steer_in * 2.35 * _profile.tune_turn_authority * (0.55 + 0.45 * clampf(absf(_ground_speed_mps) / 8.0, 0.0, 1.0))
	_heading_yaw = wrapf(_heading_yaw + yaw_rate * delta, -PI, PI)
	_racer.global_rotation.y = _heading_yaw

	var fwd: Vector3 = Vector3(-sin(_heading_yaw), 0.0, -cos(_heading_yaw))
	var desired_planar: Vector3 = fwd * _ground_speed_mps
	var cur_planar: Vector3 = Vector3(_racer.velocity.x, 0.0, _racer.velocity.z)
	var next_planar: Vector3 = cur_planar.lerp(desired_planar, minf(1.0, delta * 20.0))
	_racer.velocity.x = next_planar.x
	_racer.velocity.z = next_planar.z
	if grounded and _racer.velocity.y <= 0.0:
		_racer.velocity.y = -0.4
	else:
		_racer.velocity.y = maxf(_racer.velocity.y - GROUND_GRAVITY_MPS2 * delta, -24.0)

	var pre_xf: Transform3D = _racer.global_transform
	if _racer.is_on_floor():
		_last_floor_y = pre_xf.origin.y
	var pre_planar: Vector3 = Vector3(_racer.velocity.x, 0.0, _racer.velocity.z)
	var pre_ground_spd: float = _ground_speed_mps
	_racer.move_and_slide()
	if _racer.is_on_floor():
		_last_floor_y = _racer.global_position.y

	# Shared step-up over kerbs, stairs, and low obstacles up to 0.30 m (forward & reverse).
	var stepped_up: bool = false
	if grounded and _racer.velocity.y <= 0.1 and absf(pre_ground_spd) > 0.1:
		stepped_up = StepUp.try_step_up(_racer, pre_xf, pre_planar, delta, StepUp.MAX_STEP_HEIGHT_M, _last_floor_y)
	_stepped_up_last_frame = stepped_up
	var grounded_now: bool = _racer.is_on_floor() or stepped_up

	# Shared wall & solid-prop glancing deflection while taxiing on the ground.
	_tick_wall_glance_timers(delta)
	var actual_planar_disp: Vector3 = Vector3(_racer.global_position.x - pre_xf.origin.x, 0.0, _racer.global_position.z - pre_xf.origin.z)
	var deflected: bool = false
	if not stepped_up and pre_ground_spd > 0.5:
		var glance: Dictionary = _apply_shared_wall_glance(
			fwd, pre_planar, pre_ground_spd, _ground_speed_mps, _heading_yaw,
			steer_in, throttle_in, brake_held, actual_planar_disp, grounded_now, delta
		)
		if bool(glance["deflected"]):
			deflected = true
			_ground_speed_mps = float(glance["speed"])
			_heading_yaw = float(glance["heading_yaw"])
	elif not stepped_up:
		_wall_blocked_frames = 0

	if not stepped_up and not deflected:
		var post_planar: Vector3 = Vector3(_racer.velocity.x, 0.0, _racer.velocity.z)
		var proj_fwd: float = post_planar.dot(fwd)
		if absf(_ground_speed_mps) > 1.0 and absf(proj_fwd) < absf(_ground_speed_mps) * 0.65:
			_ground_speed_mps = lerpf(_ground_speed_mps, proj_fwd, minf(1.0, delta * 12.0))

	_pitch_rad = lerpf(_pitch_rad, 0.0, minf(1.0, delta * 9.0))
	_bank_rad = lerpf(_bank_rad, clampf(yaw_rate * 0.08, -0.22, 0.22), minf(1.0, delta * 9.0))


func _step_flight_substep(sub_dt: float, input_state: Dictionary, is_first_substep: bool) -> void:
	# Option F1 (Skyriding — Default), Option F2 (Arcade Horizon-Locked), Option F3 (Hybrid Cruise + 360 Hover)
	# Fixes inverted W=Dive & decoupled free-orbit camera while keeping crisp Wingbeat, 3-Tier Sky-Drift, & Flare Landing!
	var flight_mode: int = clampi(int(input_state.get("flight_control_mode", 0)), 0, 2)
	var move_vec: Vector2 = input_state.get("move", Vector2.ZERO) as Vector2
	var bank_key_in: float = clampf(-move_vec.x, -1.0, 1.0) # A = +1 (+yaw left), D = -1 (-yaw right)
	var throttle_in: float = clampf(-move_vec.y, -1.0, 1.0) # W = +1 (forward surge), S = -1 (air-brake / hover)
	var invert_pitch: bool = bool(input_state.get("invert_flight_pitch", false))
	var free_look_held: bool = bool(input_state.get("free_look_held", false))
	var bow_aim_active: bool = bool(input_state.get("bow_aim_active", false))
	var cam_yaw_rad: float = float(input_state.get("camera_yaw_rad", _heading_yaw))
	var cam_pitch_rad: float = float(input_state.get("camera_pitch_rad", -0.18))

	var jump_just: bool = is_first_substep and bool(input_state.get("jump_just_pressed", false))
	var jump_held: bool = bool(input_state.get("jump_held", false))
	var brake_held: bool = bool(input_state.get("brake_held", false))
	var wind_assist_on: bool = bool(input_state.get("wind_assist", true))

	if _landing_requested:
		brake_held = true
		throttle_in = -0.35

	# Determine Hover State cleanly per mode:
	# - Option F1 (Skyriding): Holding S brakes smoothly to slow hover (2.2 m/s); releasing W glides gently
	# - Option F2 (Arcade): Holding S or releasing W decelerates smoothly toward stationary hover (0 m/s)
	# - Option F3 (Hybrid): Holding W (or boost) cruises camera-guided; tapping S or releasing W enters 360 free-aim Hover!
	if flight_mode == 2:
		if throttle_in > 0.12 or _boost_timer > 0.05:
			_is_hovering = false
		elif throttle_in < -0.10 or _airspeed_mps < 4.2:
			_is_hovering = true
	elif flight_mode == 1:
		_is_hovering = (throttle_in <= 0.08 and _airspeed_mps < 3.6)
	else:
		_is_hovering = (throttle_in < -0.15 and _airspeed_mps < 4.5)

	# Powered Wingbeat Climb (Space tap) & Continuous Vertical Lift/Descend (Space held / Ctrl held)
	if jump_just and _wingbeat_cooldown <= 0.0 and not _landing_requested:
		_wingbeat_cooldown = 0.34
		if flight_mode == 0 or (flight_mode == 2 and not _is_hovering):
			_airspeed_mps = minf(_profile.max_dive_speed_mps, _airspeed_mps + _profile.wingbeat_forward_surge_mps * 0.65 * _profile.tune_accel_surge)
		_updraft_lift_vel = maxf(_updraft_lift_vel, _profile.wingbeat_climb_impulse_mps * 0.92)
		jump_or_wingbeat_triggered.emit(true)

	# Air-Brake Tail-Flare "Sky-Drift" (hold Space while banking A/D at speed)
	if not _is_sky_drifting:
		if jump_held and absf(bank_key_in) > 0.32 and not brake_held and not _is_hovering and _airspeed_mps > 9.0:
			_is_sky_drifting = true
			_drift_dir = signf(bank_key_in)
			_drift_charge_sec = 0.0
			_drift_tier = 0
	else:
		if not jump_held or brake_held or _is_hovering:
			if _drift_tier > 0:
				var bonuses: PackedFloat32Array = PackedFloat32Array([0.0, 4.6, 7.4, 10.4])
				var durs: PackedFloat32Array = PackedFloat32Array([0.0, 0.90, 1.40, 1.95])
				var b_mps: float = bonuses[clampi(_drift_tier, 0, 3)] * _profile.tune_accel_surge
				apply_external_boost(b_mps, durs[clampi(_drift_tier, 0, 3)])
				drift_boost_released.emit(_drift_tier, b_mps)
			_is_sky_drifting = false
			_drift_dir = 0.0
			_drift_charge_sec = 0.0
			_drift_tier = 0
		else:
			var skim_bonus: float = 1.15 if _is_skim_rush else 1.0
			var into_bank: float = clampf(bank_key_in * _drift_dir, -0.5, 1.0)
			_drift_charge_sec += sub_dt * (0.82 + 0.48 * maxf(0.0, into_bank)) * _profile.drift_charge_rate * skim_bonus
			if _drift_charge_sec >= DRIFT_TIER_3_SEC:
				_drift_tier = 3
			elif _drift_charge_sec >= DRIFT_TIER_2_SEC:
				_drift_tier = 2
			elif _drift_charge_sec >= DRIFT_TIER_1_SEC:
				_drift_tier = 1

	# Camera-Guided Heading Steering (active unless Alt Free-Look, Bow Aim, Hybrid Hover, or Boundary Wind Turnback!)
	var camera_guides_steering: bool = (not free_look_held) and (not bow_aim_active) and (not _boundary_turnback_active)
	if flight_mode == 2 and _is_hovering:
		camera_guides_steering = false

	var cam_yaw_err: float = angle_difference(_heading_yaw, cam_yaw_rad)
	var steer_cmd: float = bank_key_in
	var lateral_strafe_vel: Vector3 = Vector3.ZERO
	if flight_mode == 2 and _is_hovering:
		# Hybrid Hover Mode: A/D smoothly strafes wings sideways while hovering!
		var right_ws: Vector3 = Vector3(cos(_heading_yaw), 0.0, -sin(_heading_yaw))
		lateral_strafe_vel = right_ws * (-bank_key_in * 7.2)
		steer_cmd = 0.0
	elif camera_guides_steering and absf(bank_key_in) < 0.08 and not _is_sky_drifting:
		var guide_gain: float = 2.45 if flight_mode == 0 else 2.10
		steer_cmd = clampf(cam_yaw_err * guide_gain, -1.0, 1.0)
	elif camera_guides_steering and not _is_sky_drifting:
		# Blend keyboard A/D authority with subtle camera alignment
		steer_cmd = clampf(bank_key_in + clampf(cam_yaw_err * 0.45, -0.35, 0.35), -1.0, 1.0)

	# Pitch Guidance:
	# - Option F1 (Skyriding) & F3 Cruise: Smoothly tracks Mouse Look pitch (Mouse UP = climb, Mouse DOWN = dive; W NEVER dives!)
	# - Option F2 (Arcade) & F3 Hover / Bow Aim / Free-Look: Holds crisp level horizon (0 unintended pitch dive!)
	var target_pitch_rad: float = 0.0
	var neutral_cam_pitch: float = -0.16
	if _landing_requested:
		target_pitch_rad = -0.18
	elif flight_mode == 1 or _is_hovering or bow_aim_active or free_look_held:
		# Horizon-locked steady flight: slight aesthetic nose lift/dip only when climbing/descending with Space/Ctrl
		if jump_held and not _is_sky_drifting:
			target_pitch_rad = 0.14
		elif brake_held:
			target_pitch_rad = -0.14
		else:
			target_pitch_rad = 0.0
	else:
		# Option F1 Skyriding / Option F3 Cruise: Mouse pitch smoothly aims flight nose!
		var raw_cam_aim: float = (cam_pitch_rad - neutral_cam_pitch) * 1.18 * _profile.tune_flight_pitch_authority
		if invert_pitch:
			raw_cam_aim = -raw_cam_aim
		target_pitch_rad = clampf(raw_cam_aim, deg_to_rad(-42.0), deg_to_rad(36.0))
		if jump_held and not _is_sky_drifting:
			target_pitch_rad = maxf(target_pitch_rad, deg_to_rad(14.0))
		elif brake_held:
			target_pitch_rad = minf(target_pitch_rad, deg_to_rad(-16.0))

	# Predictive floor safety cushion (prevents accidental nose-dive crashes unless holding Ctrl / landing)
	if _agl_m < 3.8 and target_pitch_rad < -0.04 and not brake_held and not _landing_requested:
		var floor_push: float = clampf((3.8 - _agl_m) / 3.2, 0.0, 1.0)
		target_pitch_rad = lerpf(target_pitch_rad, 0.08, floor_push)

	var pitch_resp: float = 7.2 if (flight_mode == 0 or flight_mode == 2) else 8.5
	_pitch_rad = lerpf(_pitch_rad, clampf(target_pitch_rad, deg_to_rad(-44.0), deg_to_rad(38.0)), minf(1.0, sub_dt * pitch_resp))

	# Wind-Road Assist (subtle guidance only when flying near rings with neutral mouse/keys)
	var manual_override: bool = absf(bank_key_in) > 0.08 or absf(cam_yaw_err) > 0.14 or _is_sky_drifting or brake_held or _is_hovering or bow_aim_active or _boundary_turnback_active
	if wind_assist_on and _wind_road_active and not manual_override:
		var desired_yaw: float = atan2(-_wind_road_tangent.x, -_wind_road_tangent.z)
		_heading_yaw = lerp_angle(_heading_yaw, desired_yaw, minf(1.0, sub_dt * 1.8))
		var dy_corridor: float = clampf((_wind_road_target_pos.y - _racer.global_position.y) * 0.08, -0.22, 0.22)
		_pitch_rad = lerpf(_pitch_rad, dy_corridor, minf(1.0, sub_dt * 1.8))

	# Bank & Yaw Integration
	var turn_mult: float = (_profile.sky_drift_turn_mult if _is_sky_drifting else 1.0) * _profile.tune_turn_authority
	var eff_bank_cmd: float = (_drift_dir * 0.80 + bank_key_in * 0.42) if _is_sky_drifting else steer_cmd
	var yaw_rate: float = eff_bank_cmd * _profile.bank_turn_rate_rad_s * turn_mult
	_heading_yaw = wrapf(_heading_yaw + yaw_rate * sub_dt, -PI, PI)
	_racer.global_rotation.y = _heading_yaw

	var max_bank_rad: float = deg_to_rad(_profile.max_bank_angle_deg * (1.14 if _is_sky_drifting else (0.72 if flight_mode == 1 else 0.96)))
	var bank_spd_scale: float = clampf(_airspeed_mps / 8.0, 0.18, 1.0)
	# V12 Flight Bank Fix: Godot -Z forward, +X right, +Y up -> turning LEFT (+yaw, eff_bank_cmd > 0)
	# requires POSITIVE +Z roll so left wingtip (-X) dips DOWN into the turn!
	var target_bank: float = clampf(eff_bank_cmd * max_bank_rad * bank_spd_scale, -max_bank_rad, max_bank_rad)
	_bank_rad = lerpf(_bank_rad, target_bank, minf(1.0, sub_dt * _profile.bank_roll_response))

	# Airspeed Throttle & Gentle Pitch-for-Speed Energy Exchange
	var base_cruise: float = _profile.cruise_speed_mps + _boost_bonus_mps
	var target_spd: float = base_cruise * 0.72
	if brake_held or _landing_requested:
		target_spd = 2.0 if flight_mode == 0 else 0.0
	elif flight_mode == 0:
		# Option F1: W = brisk surge (1.12x cruise), Neutral = graceful glide (0.72x cruise), S = slow hover (2.2 m/s)
		if throttle_in > 0.08:
			target_spd = lerpf(base_cruise * 0.76, base_cruise * 1.14, throttle_in)
		elif throttle_in < -0.08:
			target_spd = lerpf(base_cruise * 0.65, 2.2, absf(throttle_in))
		else:
			target_spd = base_cruise * 0.72
	elif flight_mode == 1:
		# Option F2: W = forward cruise, Neutral = gentle slow coast, S = full stationary hover!
		if throttle_in > 0.08:
			target_spd = base_cruise * throttle_in
		elif throttle_in < -0.08:
			target_spd = 0.0
		else:
			target_spd = 0.0
	else:
		# Option F3: Hold W = brisk cruise, S / Idle = stationary 360 hover
		target_spd = (base_cruise * 1.08 * throttle_in) if throttle_in > 0.08 else 0.0

	if bow_aim_active and _airspeed_mps > 7.5:
		target_spd = minf(target_spd, 7.5)

	var accel_rate: float = (18.5 if target_spd < _airspeed_mps else _profile.accel_mps2) * _profile.tune_accel_surge
	_airspeed_mps = move_toward(_airspeed_mps, target_spd, accel_rate * sub_dt)

	# Dive kinetic surge bonus in Skyriding / Hybrid Cruise when aiming nose down!
	var sin_p: float = sin(_pitch_rad)
	if (flight_mode == 0 or (flight_mode == 2 and not _is_hovering)) and sin_p < -0.10 and not brake_held and throttle_in >= -0.05:
		var dive_gain: float = (-sin_p) * _profile.dive_gravity_gain_mps2 * 0.55 * _profile.tune_accel_surge
		_airspeed_mps = minf(_profile.max_dive_speed_mps + _boost_bonus_mps, _airspeed_mps + dive_gain * sub_dt)

	# Dedicated Space (Climb +Y) & Ctrl/C (Descend -Y) vertical authority across ALL 3 modes!
	var climb_scale: float = maxf(0.2, _profile.climb_lift_mps2 / 14.5)
	var target_vert_v: float = 0.0
	var vert_rate: float = 9.5
	if _landing_requested:
		target_vert_v = -7.6
	elif brake_held:
		target_vert_v = -7.2 if flight_mode == 1 else -6.4
	elif jump_held and not _is_sky_drifting:
		target_vert_v = (7.8 if flight_mode == 1 else 6.4) * climb_scale
		vert_rate = 9.5 * climb_scale
	_vertical_assist_vel = lerpf(_vertical_assist_vel, target_vert_v, minf(1.0, sub_dt * vert_rate))

	var cos_p: float = cos(_pitch_rad)
	var fwd_3d: Vector3 = Vector3(-sin(_heading_yaw) * cos_p, sin_p, -cos(_heading_yaw) * cos_p).normalized()
	if flight_mode == 1 or _is_hovering:
		fwd_3d = Vector3(-sin(_heading_yaw), 0.0, -cos(_heading_yaw))

	var vel_target: Vector3 = fwd_3d * _airspeed_mps + lateral_strafe_vel + Vector3(0.0, _updraft_lift_vel + _vertical_assist_vel, 0.0)
	_racer.velocity = _racer.velocity.lerp(vel_target, minf(1.0, sub_dt * 12.0))
	_boundary_turnback_active = false


func _engage_liftoff(up_vel: float, forward_bonus: float) -> void:
	_landing_requested = false
	_stepped_up_last_frame = false
	_last_floor_y = NAN
	_reset_wall_glance_state()
	_set_flying_mode(true)
	var base_spd: float = maxf(_ground_speed_mps, _profile.cruise_speed_mps * 0.78) + forward_bonus
	_airspeed_mps = clampf(base_spd, _profile.min_flight_speed_mps, _profile.max_dive_speed_mps)
	_pitch_rad = clampf(atan2(up_vel, maxf(8.0, _airspeed_mps)), -0.15, 0.34)
	_updraft_lift_vel = maxf(_updraft_lift_vel, up_vel * 0.65)
	jump_or_wingbeat_triggered.emit(true)


func _touchdown_to_ground() -> void:
	_landing_requested = false
	_stepped_up_last_frame = false
	_last_floor_y = NAN
	_reset_wall_glance_state()
	_is_sky_drifting = false
	_drift_charge_sec = 0.0
	_drift_tier = 0
	if _is_skim_rush:
		_is_skim_rush = false
		skim_rush_state_changed.emit(false)
	_ground_speed_mps = clampf(Vector2(_racer.velocity.x, _racer.velocity.z).length(), 0.0, _profile.top_speed_mps)
	_pitch_rad = 0.0
	_set_flying_mode(false)


func _set_flying_mode(flying: bool) -> void:
	if _is_flying == flying:
		return
	_is_flying = flying
	flight_mode_changed.emit(_is_flying)


func _measure_altitude_agl() -> float:
	if _racer == null or not _racer.is_inside_tree() or _racer.get_world_3d() == null:
		return 0.0
	if _racer.is_on_floor() and not _is_flying:
		return 0.0
	var space: PhysicsDirectSpaceState3D = _racer.get_world_3d().direct_space_state
	if space == null:
		return 0.0
	var from_p: Vector3 = _racer.global_position + Vector3(0.0, 0.5, 0.0)
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from_p, from_p + Vector3(0.0, -80.0, 0.0))
	q.exclude = [_racer.get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty():
		return maxf(0.0, _racer.global_position.y - (hit["position"] as Vector3).y)
	return 80.0


func get_telemetry() -> Dictionary:
	var spd: float = get_forward_speed_mps()
	var gait_lbl: String = "PERCHED"
	if _is_flying:
		if _signature_timer > 0.05:
			gait_lbl = "SOVEREIGN SURGE"
		elif _is_sky_drifting:
			gait_lbl = "SKY-DRIFT TIER %d" % _drift_tier if _drift_tier > 0 else "SKY-DRIFT"
		elif _pitch_rad < -0.26:
			gait_lbl = "FALCON DIVE"
		elif _is_skim_rush:
			gait_lbl = "SKIM RUSH"
		elif spd >= _profile.cruise_speed_mps * 0.85:
			gait_lbl = "SOAR"
		else:
			gait_lbl = "HOVER"
	else:
		if spd >= _profile.top_speed_mps * 0.45:
			gait_lbl = "CANTER"
		elif spd >= 0.45:
			gait_lbl = "TAXI TROT"

	return {
		"speed_mps": spd,
		"speed_kmh": spd * 3.6,
		"drift_tier": _drift_tier,
		"drift_charge": clampf(_drift_charge_sec / DRIFT_TIER_3_SEC, 0.0, 1.0),
		"is_drifting": _is_sky_drifting,
		"is_airborne": _is_flying or (_racer != null and not (_racer.is_on_floor() or _stepped_up_last_frame)),
		"is_flying": _is_flying,
		"is_hovering": _is_hovering,
		"is_skim_rush": _is_skim_rush,
		"is_signature_active": _signature_timer > 0.05,
		"altitude_agl_m": _agl_m,
		"gait_label": gait_lbl,
		"visual_bank_rad": _bank_rad,
		"visual_pitch_rad": _pitch_rad,
		"visual_drift_yaw_rad": (_drift_dir * deg_to_rad(11.0)) if _is_sky_drifting else 0.0,
		"landing_compression_m": 0.0,
	}
