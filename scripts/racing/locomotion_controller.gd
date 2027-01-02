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
var _wall_progress_anchor: Vector3 = Vector3.ZERO
var _wall_has_anchor: bool = false
var _wall_stuck_timer: float = 0.0
var _wall_escape_timer: float = 0.0
var _wall_escape_dir: Vector3 = Vector3.ZERO
var _wall_pocket_anchor: Vector3 = Vector3.ZERO
var _wall_escape_level: int = 0


func _reset_wall_glance_state() -> void:
	_wall_glance_side = 1.0
	_last_wall_tangent = Vector3.ZERO
	_wall_contact_timer = 0.0
	_wall_blocked_frames = 0
	_wall_progress_anchor = Vector3.ZERO
	_wall_has_anchor = false
	_wall_stuck_timer = 0.0
	_wall_escape_timer = 0.0
	_wall_escape_dir = Vector3.ZERO
	_wall_pocket_anchor = Vector3.ZERO
	_wall_escape_level = 0


func _tick_wall_glance_timers(delta: float) -> void:
	_wall_contact_timer = maxf(0.0, _wall_contact_timer - delta)
	_wall_escape_timer = maxf(0.0, _wall_escape_timer - delta)
	if _wall_escape_timer <= 0.0:
		_wall_escape_dir = Vector3.ZERO
	if _wall_contact_timer <= 0.0 and _wall_escape_timer <= 0.0:
		_wall_has_anchor = false
		_wall_stuck_timer = 0.0
		_wall_escape_level = 0


## Probes +t_right vs -t_right to see which side around a pillar, post, or bridge parapet is open.
## Returns +1.0 for +t_right, -1.0 for -t_right, or 0.0 when both sides are symmetric.
func _probe_open_wall_side(origin: Vector3, wall_n: Vector3, t_right: Vector3) -> float:
	if _racer == null or not _racer.is_inside_tree() or _racer.get_world_3d() == null:
		return 0.0
	var space: PhysicsDirectSpaceState3D = _racer.get_world_3d().direct_space_state
	if space == null:
		return 0.0
	var rid: RID = _racer.get_rid()
	var mask: int = _racer.collision_mask
	var base: Vector3 = origin + Vector3(0.0, 0.75, 0.0)
	var probe_lat: float = 1.15
	var probe_fwd: float = 2.80
	var into_wall: Vector3 = -wall_n

	var score_right: float = _probe_side_clearance(space, rid, mask, base, t_right, into_wall, probe_lat, probe_fwd)
	var score_left: float = _probe_side_clearance(space, rid, mask, base, -t_right, into_wall, probe_lat, probe_fwd)
	if score_right > score_left + 0.35:
		return 1.0
	if score_left > score_right + 0.35:
		return -1.0
	return 0.0


func _probe_side_clearance(
	space: PhysicsDirectSpaceState3D,
	rid: RID,
	mask: int,
	base: Vector3,
	side_dir: Vector3,
	fwd_dir: Vector3,
	lat_dist: float,
	fwd_dist: float
) -> float:
	var side_pt: Vector3 = base + side_dir * lat_dist
	var q_lat: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(base, side_pt)
	q_lat.exclude = [rid]
	q_lat.collision_mask = mask
	q_lat.collide_with_areas = false
	var h_lat: Dictionary = space.intersect_ray(q_lat)
	if not h_lat.is_empty() and not (h_lat.get("collider") is CharacterBody3D):
		return base.distance_to(h_lat["position"] as Vector3)

	var q_fwd: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(side_pt, side_pt + fwd_dir * fwd_dist)
	q_fwd.exclude = [rid]
	q_fwd.collision_mask = mask
	q_fwd.collide_with_areas = false
	var h_fwd: Dictionary = space.intersect_ray(q_fwd)
	if not h_fwd.is_empty() and not (h_fwd.get("collider") is CharacterBody3D):
		return lat_dist + side_pt.distance_to(h_fwd["position"] as Vector3)
	return lat_dist + fwd_dist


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
	var wall_normals: Array[Vector3] = []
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
		var is_dup: bool = false
		for wn: Vector3 in wall_normals:
			if wn.dot(hn) > 0.92:
				is_dup = true
				break
		if not is_dup:
			wall_normals.append(hn)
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

	var cos_hit: float = clampf(-best_dot, 0.0, 1.0)
	var cur_pos: Vector3 = _racer.global_position
	if not _wall_has_anchor:
		_wall_progress_anchor = cur_pos
		_wall_pocket_anchor = cur_pos
		_wall_has_anchor = true
		_wall_stuck_timer = 0.0
		_wall_escape_level = 0
	else:
		var anchor_dist: float = Vector2(cur_pos.x - _wall_progress_anchor.x, cur_pos.z - _wall_progress_anchor.z).length()
		var pocket_dist: float = Vector2(cur_pos.x - _wall_pocket_anchor.x, cur_pos.z - _wall_pocket_anchor.z).length()
		if pocket_dist >= 2.20:
			_wall_pocket_anchor = cur_pos
			_wall_escape_level = 0
		if anchor_dist >= 1.35:
			_wall_progress_anchor = cur_pos
			_wall_stuck_timer = 0.0
			if _wall_escape_level <= 1 or pocket_dist >= 2.20:
				_wall_escape_timer = 0.0
				_wall_escape_dir = Vector3.ZERO
		else:
			_wall_stuck_timer += delta

	# Detect a multi-wall V-pocket (two distinct wall normals meeting at an angle) and compute its outward bisector.
	var corner_bisector: Vector3 = Vector3.ZERO
	if wall_normals.size() >= 2:
		var min_pair_dot: float = 1.0
		var sum_n: Vector3 = Vector3.ZERO
		for wi: int in range(wall_normals.size()):
			sum_n += wall_normals[wi]
			for wj: int in range(wi + 1, wall_normals.size()):
				min_pair_dot = minf(min_pair_dot, wall_normals[wi].dot(wall_normals[wj]))
		if min_pair_dot < 0.72 and sum_n.length_squared() > 0.04:
			corner_bisector = sum_n.normalized()

	var actual_spd: float = actual_planar_disp.length() / maxf(0.001, delta)
	var outward_push: float = lerpf(0.08, 0.16, cos_hit)
	var flip_escape: bool = false
	if actual_spd < pre_speed * 0.28:
		_wall_blocked_frames += 1
		if _wall_blocked_frames >= 4 and _wall_escape_timer <= 0.0:
			flip_escape = true
	else:
		_wall_blocked_frames = 0
	if _wall_stuck_timer >= 0.28 and _wall_escape_timer <= 0.0:
		flip_escape = true

	# Vector3.UP.cross(best_wall_n) = (best_wall_n.z, 0, -best_wall_n.x) is true rider-RIGHT when approaching -best_wall_n.
	var t_right: Vector3 = Vector3(best_wall_n.z, 0.0, -best_wall_n.x)
	var fwd_t_dot: float = fwd_dir.dot(t_right)
	if corner_bisector.length_squared() > 0.5 and (actual_spd < pre_speed * 0.45 or flip_escape) and _wall_escape_timer <= 0.0:
		# Pinched in a V-pocket between two props: slide directly out along the corner bisector!
		_wall_escape_level += 1
		_wall_escape_dir = corner_bisector
		_wall_escape_timer = 0.65 if _wall_escape_level >= 2 else 0.38
		_wall_blocked_frames = 0
		_wall_stuck_timer = 0.0
		_wall_progress_anchor = cur_pos
		_last_wall_tangent = corner_bisector
		_wall_glance_side = 1.0 if corner_bisector.dot(t_right) >= 0.0 else -1.0
	elif flip_escape:
		_wall_escape_level += 1
		if _wall_escape_level >= 2:
			# Repeated snag inside a tight multi-prop pocket/cul-de-sac: push cleanly outward along wall normal to exit the mouth.
			_wall_escape_dir = best_wall_n
			_wall_escape_timer = 0.65
		elif absf(fwd_t_dot) > 0.35:
			# Snagged on a protrusion/post along a side wall: step strongly outward off the wall while continuing forward!
			var fwd_tang: Vector3 = t_right if fwd_t_dot > 0.0 else -t_right
			_wall_escape_dir = (best_wall_n * 0.85 + fwd_tang * 0.52).normalized()
			_last_wall_tangent = fwd_tang
			_wall_glance_side = 1.0 if fwd_t_dot > 0.0 else -1.0
			_wall_escape_timer = 0.38
		else:
			# Head-on against a parapet/pillar/wall: flip to the other tangent side and step outward.
			_wall_glance_side = -_wall_glance_side
			_wall_escape_dir = (t_right * _wall_glance_side * 0.85 + best_wall_n * 0.52).normalized()
			_last_wall_tangent = t_right * _wall_glance_side
			_wall_escape_timer = 0.38
		_wall_blocked_frames = 0
		_wall_stuck_timer = 0.0
		_wall_progress_anchor = cur_pos

	var glance_dir: Vector3
	if _wall_escape_timer > 0.0 and _wall_escape_dir.length_squared() > 0.5:
		# Project the committed world-space escape direction so it never pushes back into the current wall.
		var esc_d: Vector3 = _wall_escape_dir
		var into_cur: float = esc_d.dot(best_wall_n)
		if into_cur < 0.08:
			esc_d = (esc_d + best_wall_n * (0.14 - into_cur)).normalized()
		glance_dir = esc_d
	else:
		var imp_t_dot: float = impact_dir.dot(t_right)
		var tangent: Vector3
		if absf(steer_in) > 0.15:
			# Explicit A (steer_in > 0) glances LEFT (-t_right), D (steer_in < 0) glances RIGHT (+t_right).
			_wall_glance_side = -signf(steer_in)
			tangent = t_right * _wall_glance_side
		elif absf(fwd_t_dot) > 0.20:
			tangent = t_right if fwd_t_dot > 0.0 else -t_right
			_wall_glance_side = 1.0 if fwd_t_dot > 0.0 else -1.0
		elif _wall_contact_timer > 0.0 and _last_wall_tangent.length_squared() > 0.5:
			tangent = t_right if _last_wall_tangent.dot(t_right) >= 0.0 else -t_right
			_wall_glance_side = 1.0 if tangent.dot(t_right) >= 0.0 else -1.0
		elif absf(imp_t_dot) > 0.14:
			tangent = t_right if imp_t_dot > 0.0 else -t_right
			_wall_glance_side = 1.0 if imp_t_dot > 0.0 else -1.0
		else:
			# Fresh head-on hit with neutral steering: probe which tangent side around the obstacle is open.
			var probed_side: float = _probe_open_wall_side(cur_pos, best_wall_n, t_right)
			if absf(probed_side) > 0.5:
				_wall_glance_side = probed_side
			tangent = t_right * _wall_glance_side
		_last_wall_tangent = tangent
		glance_dir = (tangent + best_wall_n * outward_push).normalized()

	_wall_contact_timer = 0.45
	var keep: float = lerpf(0.95, 0.72, cos_hit)
	var min_glance_spd: float = minf(maxf(pre_speed, cur_speed), maxf(6.5 * clampf(throttle_in, 0.0, 1.0), pre_speed * keep))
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
