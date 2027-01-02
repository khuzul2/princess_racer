class_name LocomotionController
extends Node

# Abstract polymorphic locomotion base for RacerEntity (architecture.md §6).
# Implemented by GroundLocomotionController (Terrestrial) & AerialLocomotionController (Sky-Wing).

signal drift_boost_released(tier: int, bonus_mps: float)
signal jump_or_wingbeat_triggered(is_air_jump: bool)
signal signature_burst_triggered(mount_id: StringName)
signal skim_rush_state_changed(active: bool)
signal flight_mode_changed(is_flying: bool)

var _racer: CharacterBody3D = null
var _profile: MountHandlingProfile = null
var is_in_water_ford: bool = false
var is_on_road_surface: bool = true

var _wall_glance_side: float = 1.0
var _last_wall_tangent: Vector3 = Vector3.ZERO
var _wall_contact_timer: float = 0.0
var _wall_blocked_frames: int = 0


func _reset_wall_glance_state() -> void:
	_wall_glance_side = 1.0
	_last_wall_tangent = Vector3.ZERO
	_wall_contact_timer = 0.0
	_wall_blocked_frames = 0


## Shared wall & solid-prop glancing deflection for GroundLocomotionController and AerialLocomotionController (ground taxi).
## Smoothly turns (delta-scaled), respects floor_max_angle, ignores CharacterBody3D racers,
## follows A/D steering on head-on hits, and stays off while braking or nearly stopped-throttle.
func _apply_shared_wall_glance(
	fwd_dir: Vector3,
	pre_planar: Vector3,
	pre_speed: float,
	cur_speed: float,
	heading_yaw: float,
	steer_in: float,
	throttle_in: float,
	brake_held: bool,
	actual_planar_disp: Vector3,
	delta: float
) -> Dictionary:
	var result: Dictionary = {
		"deflected": false,
		"speed": cur_speed,
		"heading_yaw": heading_yaw,
		"heavy_hit": false,
	}
	if _racer == null or brake_held or throttle_in <= 0.05 or pre_speed <= 0.5:
		_wall_blocked_frames = 0
		return result

	var wall_ny_thresh: float = cos(_racer.floor_max_angle) - 0.02
	var impact_dir: Vector3 = pre_planar.normalized() if pre_planar.length_squared() > 1.0 else fwd_dir

	var best_dot: float = 0.0
	var best_wall_n: Vector3 = Vector3.ZERO
	var found: bool = false
	for i: int in range(_racer.get_slide_collision_count()):
		var col: KinematicCollision3D = _racer.get_slide_collision(i)
		if col == null:
			continue
		if col.get_collider() is CharacterBody3D:
			continue
		var n: Vector3 = col.get_normal()
		if n.y >= wall_ny_thresh:
			continue
		var hn: Vector3 = Vector3(n.x, 0.0, n.z)
		if hn.length_squared() < 1e-4:
			continue
		hn = hn.normalized()
		# Check both facing direction and planar velocity direction so sideways drift hits AND
		# consecutive glance frames (where velocity is already tangential) both stay deflected.
		var d: float = minf(fwd_dir.dot(hn), impact_dir.dot(hn))
		if d < best_dot:
			best_dot = d
			best_wall_n = hn
			found = true

	if not found or best_dot >= -0.04:
		_wall_blocked_frames = 0
		return result

	var actual_spd: float = actual_planar_disp.length() / maxf(0.001, delta)
	var outward_push: float = 0.14
	if actual_spd < pre_speed * 0.28:
		_wall_blocked_frames += 1
		if _wall_blocked_frames >= 4:
			# Wedged in a V-pocket between two props: flip glance side and step outward cleanly.
			_wall_glance_side = -_wall_glance_side
			_last_wall_tangent = Vector3.ZERO
			_wall_blocked_frames = 0
			outward_push = 0.42
	else:
		_wall_blocked_frames = 0

	var cos_hit: float = clampf(-best_dot, 0.0, 1.0)
	# Vector3.UP.cross(best_wall_n) = (best_wall_n.z, 0, -best_wall_n.x) is true rider-RIGHT when approaching -best_wall_n.
	var t_right: Vector3 = Vector3(best_wall_n.z, 0.0, -best_wall_n.x)
	var t_dot: float = impact_dir.dot(t_right)
	var tangent: Vector3
	if _wall_contact_timer > 0.0 and _last_wall_tangent.length_squared() > 0.5 and absf(steer_in) < 0.25:
		tangent = t_right if _last_wall_tangent.dot(t_right) >= 0.0 else -t_right
		_wall_glance_side = 1.0 if tangent.dot(t_right) >= 0.0 else -1.0
	elif outward_push > 0.30:
		tangent = t_right * _wall_glance_side
	elif absf(t_dot) > 0.14:
		tangent = t_right if t_dot > 0.0 else -t_right
		_wall_glance_side = 1.0 if t_dot > 0.0 else -1.0
	else:
		# Near head-on hit: A (steer_in > 0) glances LEFT (-t_right), D (steer_in < 0) glances RIGHT (+t_right).
		if absf(steer_in) > 0.15:
			_wall_glance_side = -signf(steer_in)
		tangent = t_right * _wall_glance_side

	_last_wall_tangent = tangent
	_wall_contact_timer = 0.45
	var glance_dir: Vector3 = (tangent + best_wall_n * outward_push).normalized()
	var keep: float = lerpf(0.95, 0.72, cos_hit)
	var min_glance_spd: float = minf(pre_speed, maxf(6.5 * clampf(throttle_in, 0.0, 1.0), pre_speed * keep))
	var new_speed: float = maxf(cur_speed * keep, min_glance_spd)
	var target_yaw: float = atan2(-glance_dir.x, -glance_dir.z)
	var turn_rate_k: float = lerpf(7.5, 16.0, cos_hit)
	var turn_alpha: float = 1.0 - exp(-turn_rate_k * delta)
	var new_yaw: float = wrapf(lerp_angle(heading_yaw, target_yaw, turn_alpha), -PI, PI)

	_racer.global_rotation.y = new_yaw
	_racer.velocity.x = glance_dir.x * new_speed
	_racer.velocity.z = glance_dir.z * new_speed

	result["deflected"] = true
	result["speed"] = new_speed
	result["heading_yaw"] = new_yaw
	result["heavy_hit"] = cos_hit > 0.45
	return result


func setup_controller(racer: CharacterBody3D, profile: MountHandlingProfile) -> void:
	_racer = racer
	_profile = profile


func reset_state() -> void:
	pass


func physics_step(_delta: float, _input_state: Dictionary) -> void:
	pass


func apply_external_boost(_bonus_mps: float, _duration_sec: float) -> void:
	pass


func apply_jump_ramp_impulse(_up_mps: float, _forward_bonus_mps: float) -> void:
	pass


func apply_updraft_lift(_lift_mps2: float, _delta: float) -> void:
	pass


func set_surface_type(on_road: bool, in_shallow_water: bool) -> void:
	is_on_road_surface = on_road
	is_in_water_ford = in_shallow_water


func set_wind_road_corridor(_active: bool, _tangent_ws: Vector3, _target_pos_ws: Vector3) -> void:
	pass


func apply_boundary_wind_turnback(_inward_dir_ws: Vector3, _radial_strength: float, _ceiling_strength: float, _delta: float) -> void:
	pass


func sync_heading_from_racer() -> void:
	pass


func can_dismount_now() -> bool:
	return true


func request_safe_landing_for_dismount() -> void:
	pass


func cancel_safe_landing_for_dismount() -> void:
	pass


func get_forward_speed_mps() -> float:
	return 0.0


func get_max_reference_speed_mps() -> float:
	return _profile.top_speed_mps if _profile != null else 19.0


func is_flying_active() -> bool:
	return false


func get_telemetry() -> Dictionary:
	return {
		"speed_mps": 0.0,
		"speed_kmh": 0.0,
		"drift_tier": 0,
		"drift_charge": 0.0,
		"is_drifting": false,
		"is_airborne": false,
		"is_flying": false,
		"is_skim_rush": false,
		"is_signature_active": false,
		"gait_label": "IDLE",
		"visual_bank_rad": 0.0,
		"visual_pitch_rad": 0.0,
		"visual_drift_yaw_rad": 0.0,
		"landing_compression_m": 0.0,
	}
