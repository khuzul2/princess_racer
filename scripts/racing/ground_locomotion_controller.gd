class_name GroundLocomotionController
extends LocomotionController

# Jolt Physics 4-ray slope-aligned Ground Division locomotion with 3-Tier Drift-Gallop
# (Azure -> Rose-Magenta -> Sovereign Gold), species signature bursts, and Nimble Double-Vault.

const StepUp = preload("res://scripts/racing/step_up_helper.gd")
const AirborneWallBlock = preload("res://scripts/racing/airborne_wall_block.gd")
const DRIFT_TIER_1_SEC: float = 0.62
const DRIFT_TIER_2_SEC: float = 1.40
const DRIFT_TIER_3_SEC: float = 2.28
const GRAVITY_MPS2: float = 19.5

var _forward_speed: float = 0.0
var _heading_yaw: float = 0.0
var _boost_bonus_mps: float = 0.0
var _boost_timer: float = 0.0
var _sprint_bonus_mps: float = 0.0
var _signature_timer: float = 0.0
var _signature_cooldown: float = 0.0

var _is_drifting: bool = false
var _drift_dir: float = 0.0 # -1.0 = right turn, +1.0 = left turn in +Y yaw
var _drift_charge_sec: float = 0.0
var _drift_tier: int = 0

var _jumps_used: int = 0
var _was_on_floor: bool = true
var _landing_compress: float = 0.0
var _stepped_up_last_frame: bool = false
var _last_floor_y: float = NAN

var _is_road_surface: bool = true
var _is_shallow_water: bool = false

var _visual_pitch: float = 0.0
var _visual_bank: float = 0.0
var _visual_drift_yaw: float = 0.0
var _last_turn_rate: float = 0.0

var race_stamina: RaceStamina = null
var _was_race_sprinting: bool = false
var _bump_push_vel: Vector3 = Vector3.ZERO
var _bump_push_decay_mps2: float = 0.0
var _applied_bump_vel: Vector3 = Vector3.ZERO
var _stumble_timer: float = 0.0
var _stumble_duration: float = 1.0
var _stumble_speed_keep_factor: float = 0.60


func setup_controller(racer: CharacterBody3D, profile: MountHandlingProfile) -> void:
	super.setup_controller(racer, profile)
	if _racer != null:
		_heading_yaw = _racer.global_rotation.y


func reset_state() -> void:
	_forward_speed = 0.0
	_boost_bonus_mps = 0.0
	_boost_timer = 0.0
	_sprint_bonus_mps = 0.0
	_signature_timer = 0.0
	_signature_cooldown = 0.0
	_is_drifting = false
	_drift_dir = 0.0
	_drift_charge_sec = 0.0
	_drift_tier = 0
	_jumps_used = 0
	_landing_compress = 0.0
	_stepped_up_last_frame = false
	_last_floor_y = NAN
	_reset_wall_glance_state()
	_visual_pitch = 0.0
	_visual_bank = 0.0
	_visual_drift_yaw = 0.0
	_was_race_sprinting = false
	_bump_push_vel = Vector3.ZERO
	_bump_push_decay_mps2 = 0.0
	_applied_bump_vel = Vector3.ZERO
	_stumble_timer = 0.0
	_stumble_duration = 1.0
	_stumble_speed_keep_factor = 0.60
	if race_stamina != null:
		race_stamina.sprinting = false
		race_stamina.drafting = false
	if _racer != null:
		_heading_yaw = _racer.global_rotation.y
		_racer.velocity = Vector3.ZERO


func apply_external_boost(bonus_mps: float, duration_sec: float) -> void:
	_boost_bonus_mps = maxf(_boost_bonus_mps, bonus_mps)
	_boost_timer = maxf(_boost_timer, duration_sec)
	_forward_speed = maxf(_forward_speed, (_profile.top_speed_mps if _profile != null else 18.0) * 0.88 + bonus_mps * 0.6)


func apply_bump(speed_loss_fraction: float, push_vel_ws: Vector3, push_duration_sec: float = 0.4) -> void:
	var loss: float = clampf(speed_loss_fraction, 0.0, 0.35)
	_forward_speed *= (1.0 - loss)
	var flat_push: Vector3 = Vector3(push_vel_ws.x, 0.0, push_vel_ws.z)
	if flat_push.length_squared() > 1e-8:
		var right_dir: Vector3 = Vector3(cos(_heading_yaw), 0.0, -sin(_heading_yaw))
		var lat_push: float = flat_push.dot(right_dir)
		_bump_push_vel += right_dir * lat_push
		var mag: float = _bump_push_vel.length()
		if mag > 1e-4:
			_bump_push_decay_mps2 = maxf(_bump_push_decay_mps2, mag / maxf(0.05, push_duration_sec))


func apply_jump_ramp_impulse(up_mps: float, forward_bonus_mps: float) -> void:
	if _racer == null:
		return
	_racer.velocity.y = maxf(_racer.velocity.y, up_mps)
	apply_external_boost(forward_bonus_mps, 1.35)
	jump_or_wingbeat_triggered.emit(false)


func apply_obstacle_stumble(speed_keep_factor: float = 0.60, duration_sec: float = 1.0) -> void:
	var keep: float = clampf(speed_keep_factor, 0.1, 0.95)
	_stumble_speed_keep_factor = keep
	_forward_speed *= keep
	if _racer != null:
		_racer.velocity.x *= keep
		_racer.velocity.z *= keep
	_boost_timer = 0.0
	_boost_bonus_mps = 0.0
	_sprint_bonus_mps = 0.0
	_is_drifting = false
	_drift_dir = 0.0
	_drift_charge_sec = 0.0
	_drift_tier = 0
	_stumble_duration = maxf(0.1, duration_sec)
	_stumble_timer = _stumble_duration
	_landing_compress = maxf(_landing_compress, 0.85)
	_reset_wall_glance_state()


func is_stumbling() -> bool:
	return _stumble_timer > 0.0


func set_surface_type(is_road_surface: bool, is_shallow_water: bool) -> void:
	super.set_surface_type(is_road_surface, is_shallow_water)
	_is_road_surface = is_road_surface
	_is_shallow_water = is_shallow_water


func sync_heading_from_racer() -> void:
	_reset_wall_glance_state()
	_stepped_up_last_frame = false
	_last_floor_y = NAN
	if _racer != null:
		_heading_yaw = _racer.global_rotation.y


func apply_boundary_wind_turnback(inward_dir_ws: Vector3, radial_strength: float, _ceiling_strength: float, delta: float) -> void:
	if _racer == null or radial_strength <= 0.001:
		return
	if radial_strength > 0.25:
		_reset_wall_glance_state()
	var desired_yaw: float = atan2(-inward_dir_ws.x, -inward_dir_ws.z)
	var turn_k: float = clampf(delta * (1.8 + radial_strength * 4.2), 0.0, 1.0)
	_heading_yaw = lerp_angle(_heading_yaw, desired_yaw, turn_k)
	_racer.global_rotation.y = _heading_yaw
	# Gently trim speed when pressed hard against forested perimeter ridge
	if radial_strength > 0.55 and _forward_speed > 10.5:
		_forward_speed = move_toward(_forward_speed, 10.5, 16.0 * delta)
	var fwd_in: Vector3 = Vector3(-sin(_heading_yaw), 0.0, -cos(_heading_yaw))
	_racer.velocity.x = lerpf(_racer.velocity.x, fwd_in.x * maxf(_forward_speed, 6.0), turn_k)
	_racer.velocity.z = lerpf(_racer.velocity.z, fwd_in.z * maxf(_forward_speed, 6.0), turn_k)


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


func can_dismount_now() -> bool:
	return _racer != null and (_racer.is_on_floor() or _stepped_up_last_frame) and absf(_forward_speed) < 5.5


func get_forward_speed_mps() -> float:
	return _forward_speed


func get_max_reference_speed_mps() -> float:
	return _profile.top_speed_mps if _profile != null else 19.2


func physics_step(delta: float, input_state: Dictionary) -> void:
	if _racer == null or _profile == null:
		return

	var move_vec: Vector2 = input_state.get("move", Vector2.ZERO) as Vector2
	var steer_in: float = clampf(-move_vec.x, -1.0, 1.0) # +1 = steer left (+yaw), -1 = steer right (-yaw)
	var throttle_in: float = clampf(-move_vec.y, -1.0, 1.0) # +1 = forward, -1 = reverse/brake
	var auto_gallop: bool = bool(input_state.get("auto_gallop", false))
	if auto_gallop and throttle_in > -0.15:
		throttle_in = maxf(throttle_in, 0.92)
	if bool(input_state.get("mouse_steers_mount", false)) and absf(steer_in) < 0.08 and not _is_drifting and (_forward_speed > 1.2 or throttle_in > 0.15):
		var cam_yaw: float = float(input_state.get("camera_yaw_rad", _heading_yaw))
		var yaw_err: float = angle_difference(_heading_yaw, cam_yaw)
		steer_in = clampf(yaw_err * 1.45, -0.78, 0.78)

	var jump_just_pressed: bool = bool(input_state.get("jump_just_pressed", false))
	var jump_held: bool = bool(input_state.get("jump_held", false))
	var brake_held: bool = bool(input_state.get("brake_held", false))
	var sig_just_pressed: bool = bool(input_state.get("signature_just_pressed", false))
	var sig_held: bool = bool(input_state.get("signature_held", false))

	# Cooldowns & boost decay
	if _boost_timer > 0.0:
		_boost_timer = maxf(0.0, _boost_timer - delta)
		if _boost_timer <= 0.0:
			_boost_bonus_mps = move_toward(_boost_bonus_mps, 0.0, 14.0 * delta)
	else:
		_boost_bonus_mps = move_toward(_boost_bonus_mps, 0.0, 14.0 * delta)

	if _signature_timer > 0.0:
		_signature_timer = maxf(0.0, _signature_timer - delta)
	if _signature_cooldown > 0.0:
		_signature_cooldown = maxf(0.0, _signature_cooldown - delta)
	if _stumble_timer > 0.0:
		_stumble_timer = maxf(0.0, _stumble_timer - delta)
	var stumbling: bool = _stumble_timer > 0.0

	var is_race_sprinting: bool = false
	if race_stamina != null:
		var wants_sprint: bool = (not stumbling) and sig_held and throttle_in > 0.05 and not brake_held
		is_race_sprinting = race_stamina.step(delta, wants_sprint)
		if is_race_sprinting:
			_sprint_bonus_mps = race_stamina.get_sprint_bonus_mps(_profile.top_speed_mps, _profile.signature_burst_bonus_mps, _profile.tune_accel_surge)
			if not _was_race_sprinting:
				signature_burst_triggered.emit(_profile.mount_id)
		else:
			_sprint_bonus_mps = move_toward(_sprint_bonus_mps, 0.0, 14.0 * delta)
		_was_race_sprinting = is_race_sprinting
	else:
		_was_race_sprinting = false
		_sprint_bonus_mps = move_toward(_sprint_bonus_mps, 0.0, 14.0 * delta)
		if sig_just_pressed and _signature_cooldown <= 0.0:
			_signature_cooldown = _profile.signature_cooldown_sec
			_signature_timer = 1.25
			apply_external_boost(_profile.signature_burst_bonus_mps * _profile.tune_accel_surge, 1.25)
			signature_burst_triggered.emit(_profile.mount_id)

	var grounded: bool = _racer.is_on_floor() or _stepped_up_last_frame
	if grounded and not _was_on_floor:
		_jumps_used = 0
		_landing_compress = 1.0
	elif grounded:
		_jumps_used = 0
	_was_on_floor = grounded
	_landing_compress = move_toward(_landing_compress, 0.0, delta * 4.8)

	# Surface top-speed cap
	var surf_mult: float = 1.0
	if not _is_road_surface and _boost_timer <= 0.05:
		surf_mult = _profile.offroad_speed_mult
	if _is_shallow_water and _boost_timer <= 0.05:
		surf_mult = minf(surf_mult, 0.91)
	var eff_bonus_mps: float = maxf(_boost_bonus_mps, _sprint_bonus_mps)
	var eff_top_speed: float = _profile.top_speed_mps * surf_mult + eff_bonus_mps
	var eff_accel: float = _profile.accel_mps2 * _profile.tune_accel_surge * (1.55 if is_race_sprinting else 1.0)

	# Throttle & braking
	if brake_held:
		_forward_speed = move_toward(_forward_speed, 0.0, _profile.brake_decel_mps2 * delta)
	elif throttle_in > 0.05:
		var target_spd: float = eff_top_speed * throttle_in
		if stumbling:
			var stumble_cap: float = _profile.top_speed_mps * surf_mult * _stumble_speed_keep_factor
			var stumbled_target: float = minf(target_spd, stumble_cap)
			if _forward_speed > stumbled_target:
				_forward_speed = move_toward(_forward_speed, stumbled_target, _profile.coast_decel_mps2 * 0.45 * delta)
			else:
				_forward_speed = move_toward(_forward_speed, stumbled_target, eff_accel * 0.65 * delta)
		elif _forward_speed > target_spd and _boost_timer > 0.0:
			_forward_speed = move_toward(_forward_speed, target_spd, _profile.coast_decel_mps2 * 0.45 * delta)
		else:
			_forward_speed = move_toward(_forward_speed, target_spd, eff_accel * delta)
	elif throttle_in < -0.10:
		if _forward_speed > 0.5:
			_forward_speed = move_toward(_forward_speed, 0.0, _profile.brake_decel_mps2 * delta)
		else:
			_forward_speed = move_toward(_forward_speed, -_profile.reverse_speed_mps * absf(throttle_in), eff_accel * 0.65 * delta)
	else:
		_forward_speed = move_toward(_forward_speed, 0.0, _profile.coast_decel_mps2 * delta)

	# Jump & Pony Nimble Double-Vault
	if jump_just_pressed:
		if grounded:
			_racer.velocity.y = _profile.jump_impulse_mps
			_jumps_used = 1
			grounded = false
			jump_or_wingbeat_triggered.emit(false)
		elif _jumps_used < _profile.max_jumps:
			_racer.velocity.y = _profile.double_jump_impulse_mps if _profile.double_jump_impulse_mps > 0.0 else _profile.jump_impulse_mps * 0.92
			_jumps_used += 1
			jump_or_wingbeat_triggered.emit(true)

	# 3-Tier Drift-Gallop state machine (hold Jump/Drift while turning at >= 7.0 m/s on ground)
	var can_sustain_drift: bool = grounded and jump_held and _forward_speed >= 6.8 and not stumbling
	if not _is_drifting:
		if can_sustain_drift and absf(steer_in) > 0.28 and _forward_speed >= 7.8:
			_is_drifting = true
			_drift_dir = signf(steer_in)
			_drift_charge_sec = 0.0
			_drift_tier = 0
	else:
		if stumbling:
			_is_drifting = false
			_drift_dir = 0.0
			_drift_charge_sec = 0.0
			_drift_tier = 0
		elif not jump_held or _forward_speed < 5.5:
			# Release accumulated drift boost!
			if _drift_tier > 0:
				var tier_bonuses: PackedFloat32Array = PackedFloat32Array([0.0, 4.4, 7.0, 9.8])
				var tier_durs: PackedFloat32Array = PackedFloat32Array([0.0, 0.85, 1.30, 1.85])
				var b_mps: float = tier_bonuses[clampi(_drift_tier, 0, 3)] * _profile.tune_accel_surge
				var b_dur: float = tier_durs[clampi(_drift_tier, 0, 3)]
				apply_external_boost(b_mps, b_dur)
				drift_boost_released.emit(_drift_tier, b_mps)
			_is_drifting = false
			_drift_dir = 0.0
			_drift_charge_sec = 0.0
			_drift_tier = 0
		elif grounded:
			# Counter-steering modulates radius; steering into the drift charges boost faster!
			var into_turn: float = clampf(steer_in * _drift_dir, -0.6, 1.0)
			var charge_gain: float = (0.78 + 0.52 * maxf(0.0, into_turn)) * _profile.drift_charge_rate
			_drift_charge_sec += delta * charge_gain
			if _drift_charge_sec >= DRIFT_TIER_3_SEC:
				_drift_tier = 3
			elif _drift_charge_sec >= DRIFT_TIER_2_SEC:
				_drift_tier = 2
			elif _drift_charge_sec >= DRIFT_TIER_1_SEC:
				_drift_tier = 1

	# Responsive speed-shaped steering & drift counter-steer
	var spd_norm: float = clampf(absf(_forward_speed) / maxf(1.0, _profile.top_speed_mps), 0.0, 1.2)
	var turn_scale: float = lerpf(1.12, _profile.high_speed_turn_scale, clampf(spd_norm, 0.0, 1.0))
	var eff_turn_rate: float = _profile.base_turn_rate_rad_s * turn_scale * _profile.tune_turn_authority
	var yaw_delta_rate: float = 0.0

	if _is_drifting:
		# Base locked drift arc + player fine-tune inside/wide line control
		var drift_steer: float = _drift_dir * 0.78 + steer_in * 0.44
		yaw_delta_rate = drift_steer * eff_turn_rate * _profile.drift_turn_bonus_mult
	else:
		# Allow gentle turn-in-place pivoting in paddock even at very low trot/walk speeds!
		var low_spd_gate: float = clampf(0.38 + absf(_forward_speed) * 0.35, 0.38, 1.0)
		if absf(_forward_speed) < 0.25 and absf(steer_in) > 0.12:
			low_spd_gate = 0.62
		var rev_sign: float = -1.0 if _forward_speed < -0.25 else 1.0
		yaw_delta_rate = steer_in * eff_turn_rate * low_spd_gate * rev_sign

	if not grounded:
		yaw_delta_rate *= 0.62

	_heading_yaw = wrapf(_heading_yaw + yaw_delta_rate * delta, -PI, PI)
	_last_turn_rate = yaw_delta_rate
	_racer.global_rotation.y = _heading_yaw

	# Velocity integration with lateral drift slip vs grip
	var fwd_dir: Vector3 = Vector3(-sin(_heading_yaw), 0.0, -cos(_heading_yaw))
	var desired_planar: Vector3 = fwd_dir * _forward_speed
	var cur_planar: Vector3 = Vector3(_racer.velocity.x, 0.0, _racer.velocity.z) - _applied_bump_vel
	var grip_k: float = clampf(_profile.drift_grip * _profile.tune_drift_grip, 0.35, 0.98) if _is_drifting else 0.94
	var lateral_lerp: float = minf(1.0, delta * lerpf(5.5, 22.0, grip_k))
	if _wall_deflected_last_frame and throttle_in > 0.05 and not brake_held and absf(steer_in) <= 0.15 and _forward_speed > 0.5:
		lateral_lerp = minf(lateral_lerp, delta * 6.0)
	var next_planar: Vector3 = cur_planar.lerp(desired_planar, lateral_lerp)
	_applied_bump_vel = _bump_push_vel
	_racer.velocity.x = next_planar.x + _applied_bump_vel.x
	_racer.velocity.z = next_planar.z + _applied_bump_vel.z
	if _bump_push_vel.length_squared() > 1e-6:
		_bump_push_vel = _bump_push_vel.move_toward(Vector3.ZERO, _bump_push_decay_mps2 * delta)
		if _bump_push_vel.length_squared() <= 1e-6:
			_bump_push_vel = Vector3.ZERO
			_bump_push_decay_mps2 = 0.0

	if grounded and _racer.velocity.y <= 0.0:
		_racer.velocity.y = -0.45
	else:
		_racer.velocity.y = maxf(_racer.velocity.y - GRAVITY_MPS2 * delta, -30.0)

	var pre_xf: Transform3D = _racer.global_transform
	if _racer.is_on_floor():
		_last_floor_y = pre_xf.origin.y
	var pre_planar: Vector3 = Vector3(_racer.velocity.x, 0.0, _racer.velocity.z)
	var pre_fwd_speed: float = _forward_speed
	var air_wall_normal: Vector3 = Vector3.ZERO
	if not grounded or _racer.velocity.y > 0.5:
		air_wall_normal = AirborneWallBlock.apply(_racer, _last_floor_y, delta)
	_racer.move_and_slide()
	if _racer.is_on_floor():
		_last_floor_y = _racer.global_position.y

	if _applied_bump_vel.length_squared() > 1e-6 or _bump_push_vel.length_squared() > 1e-6:
		for ci: int in range(_racer.get_slide_collision_count()):
			var col: KinematicCollision3D = _racer.get_slide_collision(ci)
			if col == null:
				continue
			var n: Vector3 = col.get_normal()
			if n.y >= 0.65:
				continue
			var n_flat: Vector3 = Vector3(n.x, 0.0, n.z)
			if n_flat.length_squared() <= 1e-6:
				continue
			n_flat = n_flat.normalized()
			var app_into: float = _applied_bump_vel.dot(n_flat)
			if app_into < 0.0:
				_applied_bump_vel -= n_flat * app_into
			var push_into: float = _bump_push_vel.dot(n_flat)
			if push_into < 0.0:
				_bump_push_vel -= n_flat * push_into
		if _bump_push_vel.length_squared() <= 1e-6:
			_bump_push_vel = Vector3.ZERO
			_bump_push_decay_mps2 = 0.0

	# Step-up over kerbs, stairs, and low obstacles up to StepUpHelper.MAX_STEP_HEIGHT_M (0.30 m) without losing speed.
	# Supports both forward and reverse movement; caps cumulative ungrounded rise above _last_floor_y to prevent chain-climbing.
	var stepped_up: bool = false
	if grounded and _racer.velocity.y <= 0.1 and absf(pre_fwd_speed) > 0.1:
		stepped_up = StepUp.try_step_up(_racer, pre_xf, pre_planar, delta, StepUp.MAX_STEP_HEIGHT_M, _last_floor_y)
	_stepped_up_last_frame = stepped_up
	var grounded_now: bool = _racer.is_on_floor() or stepped_up

	# Wall & solid-prop glancing deflection: never stop a rider dead; turn smoothly and keep speed along the obstacle surface.
	_tick_wall_glance_timers(delta)
	var actual_planar_disp: Vector3 = Vector3(_racer.global_position.x - pre_xf.origin.x, 0.0, _racer.global_position.z - pre_xf.origin.z)
	var deflected: bool = false
	if not stepped_up and pre_fwd_speed > 0.5:
		var glance: Dictionary = _apply_shared_wall_glance(
			fwd_dir, pre_planar, pre_fwd_speed, _forward_speed, _heading_yaw,
			steer_in, throttle_in, brake_held, actual_planar_disp, grounded_now, delta,
			air_wall_normal
		)
		if bool(glance["deflected"]):
			deflected = true
			_forward_speed = float(glance["speed"])
			_heading_yaw = float(glance["heading_yaw"])
			_applied_bump_vel = Vector3.ZERO
			_bump_push_vel = Vector3.ZERO
			_bump_push_decay_mps2 = 0.0
			if bool(glance["heavy_hit"]) and _is_drifting:
				_is_drifting = false
				_drift_dir = 0.0
				_drift_charge_sec = 0.0
				_drift_tier = 0
	elif not stepped_up:
		_wall_blocked_frames = 0
	_wall_deflected_last_frame = deflected

	# Keep forward speed synchronized with wall slides so hitting barriers doesn't store phantom speed
	if not stepped_up and not deflected:
		var post_planar: Vector3 = Vector3(_racer.velocity.x, 0.0, _racer.velocity.z) - _applied_bump_vel
		var proj_fwd: float = post_planar.dot(fwd_dir)
		var eff_post_spd: float = maxf(proj_fwd, post_planar.length()) if (throttle_in > 0.05 and not brake_held and _forward_speed > 0.0) else proj_fwd
		if absf(_forward_speed) > 1.0 and absf(eff_post_spd) < absf(_forward_speed) * 0.65:
			_forward_speed = lerpf(_forward_speed, eff_post_spd, minf(1.0, delta * 12.0))

	# 4-Corner Jolt Slope Pitch & Dynamic Turn Bank (+yaw_delta_rate = turning left -> +Z roll leans INWARD into the corner!)
	var target_pitch: float = _sample_ground_slope_pitch(fwd_dir) if grounded_now else clampf(_racer.velocity.y * 0.032, -0.32, 0.36)
	var target_bank: float = clampf(yaw_delta_rate * 0.11 * clampf(spd_norm, 0.15, 1.15), -0.30, 0.30)
	var target_drift_yaw: float = (_drift_dir * deg_to_rad(16.0)) if _is_drifting else 0.0

	_visual_pitch = lerpf(_visual_pitch, target_pitch, minf(1.0, delta * 10.5))
	_visual_bank = lerpf(_visual_bank, target_bank, minf(1.0, delta * 9.5))
	_visual_drift_yaw = lerpf(_visual_drift_yaw, target_drift_yaw, minf(1.0, delta * 10.0))


func _sample_ground_slope_pitch(fwd_dir: Vector3) -> float:
	if _racer == null or not _racer.is_inside_tree() or _racer.get_world_3d() == null:
		return 0.0
	var space: PhysicsDirectSpaceState3D = _racer.get_world_3d().direct_space_state
	if space == null:
		return 0.0
	var origin: Vector3 = _racer.global_position + Vector3(0.0, 0.85, 0.0)
	var p_front: Vector3 = origin + fwd_dir * 0.75
	var p_back: Vector3 = origin - fwd_dir * 0.75
	var qf: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p_front, p_front + Vector3(0.0, -1.9, 0.0))
	qf.exclude = [_racer.get_rid()]
	var qb: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p_back, p_back + Vector3(0.0, -1.9, 0.0))
	qb.exclude = [_racer.get_rid()]
	var hf: Dictionary = space.intersect_ray(qf)
	var hb: Dictionary = space.intersect_ray(qb)
	if not hf.is_empty() and not hb.is_empty():
		var dy: float = (hf["position"] as Vector3).y - (hb["position"] as Vector3).y
		return clampf(atan2(dy, 1.50), -0.46, 0.46)
	return 0.0


func get_telemetry() -> Dictionary:
	var spd: float = absf(_forward_speed)
	var sig_active: bool = _signature_timer > 0.05
	var is_grounded: bool = _racer != null and (_racer.is_on_floor() or _stepped_up_last_frame)
	var gait_lbl: String = "IDLE"
	if sig_active:
		gait_lbl = "SIGNATURE SURGE"
	elif _was_race_sprinting:
		gait_lbl = "SPRINT"
	elif not is_grounded:
		gait_lbl = "VAULT"
	elif _is_drifting:
		gait_lbl = "DRIFT TIER %d" % _drift_tier if _drift_tier > 0 else "DRIFTING"
	elif spd >= (_profile.top_speed_mps if _profile != null else 19.0) * 0.44:
		gait_lbl = "GALLOP"
	elif spd >= 0.45:
		gait_lbl = "TROT"

	var stumble_u: float = (_stumble_timer / maxf(0.01, _stumble_duration)) if _stumble_timer > 0.0 else 0.0
	var stumble_pitch: float = -0.15 * stumble_u
	var stumble_bank: float = sin((1.0 - stumble_u) * PI * 5.0) * 0.14 * stumble_u
	var stumble_comp: float = 0.095 * stumble_u

	return {
		"speed_mps": spd,
		"speed_kmh": spd * 3.6,
		"drift_tier": _drift_tier,
		"drift_charge": clampf(_drift_charge_sec / DRIFT_TIER_3_SEC, 0.0, 1.0),
		"is_drifting": _is_drifting,
		"is_airborne": _racer != null and not is_grounded,
		"is_flying": false,
		"is_skim_rush": false,
		"is_signature_active": sig_active,
		"is_race_sprinting": _was_race_sprinting,
		"is_stumbling": _stumble_timer > 0.0,
		"gait_label": gait_lbl,
		"visual_bank_rad": _visual_bank + stumble_bank,
		"visual_pitch_rad": _visual_pitch + stumble_pitch,
		"visual_drift_yaw_rad": _visual_drift_yaw,
		"landing_compression_m": sin(_landing_compress * PI) * 0.085 + stumble_comp,
	}
