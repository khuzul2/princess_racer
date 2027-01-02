class_name TailorRaceRival
extends Node3D

## Lightweight spline path-following rival (mount + princess rider) for the Tailor Race.
## No physics body, collision shape, or Area3D: never blocks/pushes the player and never
## triggers arches, boosts, or combat.

const MOUNT_CHAR_SCENE_PATH: String = "res://scenes/entities/mount_character.tscn"
const SPRINT_BONUS_RAMP_MPS2: float = 20.0

var rival_index: int = 0
var rival_name: String = "Rival"
var mount_id: StringName = &"mount_unicorn"
var mount_character: MountCharacter = null

var speed_factor: float = 0.86
var lane_offset_m: float = 0.0
var phase_offset_rad: float = 0.0
var speed_variation_amp: float = 0.03
var speed_variation_freq_hz: float = 0.14

var lap_s: float = -6.0
var finished: bool = false
var finish_time_sec: float = 0.0
var current_speed_mps: float = 0.0
var race_stamina: RaceStamina = null

var _handling_profile: MountHandlingProfile = null
var _sprint_bonus_mps: float = 0.0
var _orientation_holder: Node3D = null
var _is_anim_paused: bool = false
var _vertical_y: float = 0.0
var _vertical_vel: float = 0.0
var _is_airborne: bool = false
var _was_on_ramp: bool = false
var _has_vertical_y: bool = false
var _bump_speed_mult: float = 1.0
var _bump_speed_recover_rate: float = 0.0
var _bump_lateral_offset_m: float = 0.0
var _bump_lateral_vel_mps: float = 0.0
var _bump_lateral_decay_mps2: float = 0.0
var _lateral_vel_mps: float = 0.0
var _current_lane_m: float = 0.0
var _effective_lane_m: float = 0.0
var _stumble_timer: float = 0.0
var _stumble_duration: float = 1.0
var _stumble_speed_factor: float = 1.0
var _stumble_speed_mult: float = 1.0
var _base_orient_yaw: float = 0.0


func configure_rival(
	p_index: int,
	p_name: String,
	md: MountData,
	mount_cfg: Dictionary,
	rider_profile: PrincessProfile,
	p_speed_factor: float,
	p_lane_offset_m: float,
	p_phase_rad: float,
	p_var_amp: float = 0.03,
	p_var_freq_hz: float = 0.14
) -> bool:
	rival_index = p_index
	rival_name = p_name
	speed_factor = maxf(0.1, p_speed_factor)
	lane_offset_m = p_lane_offset_m
	phase_offset_rad = p_phase_rad
	speed_variation_amp = clampf(p_var_amp, 0.0, 0.25)
	speed_variation_freq_hz = maxf(0.01, p_var_freq_hz)

	if md == null or not md.is_valid():
		return false
	mount_id = md.id

	if _orientation_holder == null or not is_instance_valid(_orientation_holder):
		_orientation_holder = Node3D.new()
		_orientation_holder.name = "RivalOrientationHolder"
		add_child(_orientation_holder)

	if mount_character == null or not is_instance_valid(mount_character):
		var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
		if packed == null:
			return false
		mount_character = packed.instantiate() as MountCharacter
		mount_character.name = "RivalMountCharacter"
		_orientation_holder.add_child(mount_character)

	if not mount_character.load_mount(md, mount_cfg):
		return false

	var fwd_sign: float = mount_character.get_mount_forward_sign()
	_base_orient_yaw = PI if fwd_sign > 0.0 else 0.0
	_orientation_holder.rotation = Vector3(0.0, _base_orient_yaw, 0.0)
	mount_character.set_rider_visible(true, rider_profile)
	mount_character.set_gait_mode(MountCharacter.GaitMode.IDLE)
	_handling_profile = MountHandlingProfile.create_for_mount(md)
	_handling_profile.reset_tuning_multipliers()
	race_stamina = RaceStamina.new(mount_id)
	return true


func apply_atmosphere_from_grounds(grounds: RoyalProvingGrounds) -> void:
	if mount_character == null or not is_instance_valid(mount_character) or grounds == null:
		return
	var idx: int = RoyalStageBackdrop.find_preset_index(grounds._active_lighting_id)
	var p: Dictionary = RoyalStageBackdrop.get_preset_by_index(idx)
	var is_twilight: bool = bool(p.get("is_twilight_cinema", false))
	var sky_top: Color = p["sky_top"] as Color
	var floor_tint: Color = p["floor_tint"] as Color
	var rim_col: Color = p["rim_col"] as Color
	var shadow_col: Color = p["shadow"] as Color
	var light_fwd: Vector3 = -grounds.key_light.global_transform.basis.z if (grounds.key_light != null) else Vector3(0.0, -0.6, -0.8)
	mount_character.apply_atmosphere_params(
		float(p["rim"]), rim_col, float(p["shade"]), shadow_col,
		float(p["dapple"]), 0.0, is_twilight, sky_top, floor_tint
	)
	mount_character.set_sun_direction(light_fwd)


func reset_to_start(start_s: float, spline_track: TrackSplineRibbon3D, arch0_spline_s: float, total_len: float) -> void:
	lap_s = start_s
	finished = false
	finish_time_sec = 0.0
	current_speed_mps = 0.0
	_sprint_bonus_mps = 0.0
	_vertical_vel = 0.0
	_is_airborne = false
	_was_on_ramp = false
	_has_vertical_y = false
	reset_bump_state()
	_lateral_vel_mps = 0.0
	_current_lane_m = lane_offset_m
	_effective_lane_m = lane_offset_m
	_stumble_timer = 0.0
	_stumble_duration = 1.0
	_stumble_speed_factor = 1.0
	_stumble_speed_mult = 1.0
	if _orientation_holder != null and is_instance_valid(_orientation_holder):
		_orientation_holder.rotation = Vector3(0.0, _base_orient_yaw, 0.0)
	if race_stamina != null:
		race_stamina.reset()
	set_paused_animation(false)
	_place_on_spline(lap_s, spline_track, arch0_spline_s, total_len, 0.0)
	if mount_character != null and is_instance_valid(mount_character):
		mount_character.reset_motion_visuals(true)


func stop_at_finish() -> void:
	current_speed_mps = 0.0
	_sprint_bonus_mps = 0.0
	_vertical_vel = 0.0
	_is_airborne = false
	_was_on_ramp = false
	reset_bump_state()
	_lateral_vel_mps = 0.0
	_stumble_timer = 0.0
	_stumble_speed_factor = 1.0
	_stumble_speed_mult = 1.0
	if _orientation_holder != null and is_instance_valid(_orientation_holder):
		_orientation_holder.rotation = Vector3(0.0, _base_orient_yaw, 0.0)
	if race_stamina != null:
		race_stamina.sprinting = false
		race_stamina.drafting = false
	set_paused_animation(false)
	if mount_character != null and is_instance_valid(mount_character):
		mount_character.reset_motion_visuals(true)


func reset_bump_state() -> void:
	_lateral_vel_mps -= _bump_lateral_vel_mps
	_bump_speed_mult = 1.0
	_bump_speed_recover_rate = 0.0
	_bump_lateral_offset_m = 0.0
	_bump_lateral_vel_mps = 0.0
	_bump_lateral_decay_mps2 = 0.0


func apply_bump(speed_loss_fraction: float, push_vel_ws: Vector3, push_duration_sec: float = 0.4) -> void:
	if finished:
		return
	var loss: float = clampf(speed_loss_fraction, 0.0, 0.35)
	_bump_speed_mult = clampf(_bump_speed_mult * (1.0 - loss), 1.0 - 0.35, 1.0)
	_bump_speed_recover_rate = maxf(0.05, (1.0 - _bump_speed_mult) / 1.0)

	var flat_push: Vector3 = Vector3(push_vel_ws.x, 0.0, push_vel_ws.z)
	if flat_push.length_squared() > 1e-8:
		var right_ws: Vector3 = global_transform.basis.x
		right_ws.y = 0.0
		right_ws = right_ws.normalized() if right_ws.length_squared() > 1e-5 else Vector3.RIGHT
		var lat_push: float = flat_push.dot(right_ws)
		_bump_lateral_vel_mps += lat_push
		_lateral_vel_mps += lat_push
		_bump_lateral_decay_mps2 = maxf(_bump_lateral_decay_mps2, absf(_bump_lateral_vel_mps) / maxf(0.05, push_duration_sec))


func is_airborne() -> bool:
	return _is_airborne


func get_vertical_velocity_mps() -> float:
	return _vertical_vel


func get_lateral_velocity_mps() -> float:
	return _lateral_vel_mps


func set_paused_animation(paused: bool) -> void:
	if _is_anim_paused == paused:
		return
	_is_anim_paused = paused
	if mount_character == null or not is_instance_valid(mount_character):
		return
	var ap: AnimationPlayer = mount_character.get("_anim_player") as AnimationPlayer
	if ap != null and is_instance_valid(ap):
		if paused:
			ap.pause()
		elif not ap.current_animation.is_empty():
			ap.play()


func _get_max_sprint_bonus_mps(base_top_speed_mps: float) -> float:
	if race_stamina == null:
		return 0.0
	var prof_top: float = _handling_profile.top_speed_mps if _handling_profile != null else base_top_speed_mps
	var prof_burst: float = _handling_profile.signature_burst_bonus_mps if _handling_profile != null else 6.2
	return race_stamina.get_sprint_bonus_mps(prof_top, prof_burst, 1.0) * speed_factor


func compute_target_speed_mps(base_top_speed_mps: float, elapsed_sec: float, sprint_bonus_mps: float = -1.0) -> float:
	var own_top: float = _handling_profile.top_speed_mps if _handling_profile != null else base_top_speed_mps
	var base: float = maxf(1.0, own_top) * speed_factor
	var eff_ramp_sec: float = maxf(0.05, (maxf(1.0, own_top) / maxf(1.0, _handling_profile.accel_mps2)) if _handling_profile != null else 1.2)
	var ramp: float = clampf(elapsed_sec / eff_ramp_sec, 0.0, 1.0)
	var smooth_ramp: float = ramp * ramp * (3.0 - 2.0 * ramp)
	var wave: float = 1.0 + speed_variation_amp * sin(TAU * speed_variation_freq_hz * elapsed_sec + phase_offset_rad)
	var sprint_bonus: float = maxf(0.0, sprint_bonus_mps) if sprint_bonus_mps >= 0.0 else _sprint_bonus_mps
	return (base * wave + sprint_bonus) * smooth_ramp


func apply_obstacle_stumble(speed_keep_factor: float = 0.60, duration_sec: float = 1.0) -> void:
	_stumble_speed_factor = clampf(speed_keep_factor, 0.1, 0.95)
	_stumble_speed_mult = _stumble_speed_factor
	_stumble_duration = maxf(0.1, duration_sec)
	_stumble_timer = _stumble_duration
	_sprint_bonus_mps = 0.0
	if race_stamina != null:
		race_stamina.sprinting = false


func is_stumbling() -> bool:
	return _stumble_timer > 0.0


func step_rival(
	delta: float,
	is_racing: bool,
	paused: bool,
	elapsed_sec: float,
	base_top_speed_mps: float,
	spline_track: TrackSplineRibbon3D,
	arch0_spline_s: float,
	total_len: float,
	other_progresses: Array[float] = [],
	obstacles: RaceObstacles = null
) -> void:
	set_paused_animation(paused)
	if paused or delta <= 0.0:
		return

	if not is_racing:
		if current_speed_mps > 0.0 or _is_airborne or (mount_character != null and is_instance_valid(mount_character) and mount_character.get_gait_mode() != MountCharacter.GaitMode.IDLE):
			stop_at_finish()
		return

	if finished:
		if current_speed_mps > 0.0 or _is_airborne or (mount_character != null and is_instance_valid(mount_character) and mount_character.get_gait_mode() != MountCharacter.GaitMode.IDLE):
			stop_at_finish()
		return

	if _stumble_timer > 0.0:
		_stumble_timer = maxf(0.0, _stumble_timer - delta)
	var stumbling: bool = _stumble_timer > 0.0

	var prev_lane_m: float = _effective_lane_m
	var prev_world_y: float = global_position.y
	if obstacles != null:
		var own_jump_mps: float = _handling_profile.jump_impulse_mps if _handling_profile != null else obstacles.rival_jump_impulse_mps
		var plan: Dictionary = obstacles.compute_rival_plan(rival_index, lap_s, lane_offset_m, _effective_lane_m, _is_airborne, current_speed_mps, own_jump_mps)
		var target_lane: float = float(plan.get("target_lane_m", lane_offset_m))
		var lane_rate: float = float(plan.get("lane_change_rate_mps", 4.4))
		_current_lane_m = move_toward(_current_lane_m, target_lane, lane_rate * delta)
		if bool(plan.get("should_jump", false)) and not _is_airborne and not stumbling:
			_vertical_vel = float(plan.get("jump_impulse_mps", own_jump_mps))
			_is_airborne = true
			if mount_character != null and is_instance_valid(mount_character):
				mount_character.leap()
	else:
		_current_lane_m = move_toward(_current_lane_m, lane_offset_m, 4.0 * delta)

	var is_sprinting: bool = false
	if race_stamina != null:
		var gap_ahead_m: float = INF
		var gap_behind_m: float = INF
		for other_s: float in other_progresses:
			var diff: float = other_s - lap_s
			if diff > 0.0 and diff < gap_ahead_m:
				gap_ahead_m = diff
			elif diff < 0.0 and -diff < gap_behind_m:
				gap_behind_m = -diff
		race_stamina.drafting = RaceStamina.is_drafting(lap_s, other_progresses, race_stamina.draft_range_m)
		var dist_to_finish: float = maxf(0.0, total_len - lap_s)
		var wants_sprint: bool = (not stumbling) and RaceStamina.decide_rival_sprint(
			race_stamina,
			race_stamina.sprinting,
			gap_ahead_m,
			gap_behind_m,
			dist_to_finish
		)
		is_sprinting = race_stamina.step(delta, wants_sprint)

	var target_sprint_bonus: float = _get_max_sprint_bonus_mps(base_top_speed_mps) if is_sprinting else 0.0
	_sprint_bonus_mps = move_toward(_sprint_bonus_mps, target_sprint_bonus, SPRINT_BONUS_RAMP_MPS2 * delta)
	if _bump_speed_mult < 1.0:
		_bump_speed_mult = move_toward(_bump_speed_mult, 1.0, maxf(0.05, _bump_speed_recover_rate) * delta)
	if absf(_bump_lateral_vel_mps) > 0.01:
		_bump_lateral_offset_m = clampf(_bump_lateral_offset_m + _bump_lateral_vel_mps * delta, -4.0, 4.0)
		_bump_lateral_vel_mps = move_toward(_bump_lateral_vel_mps, 0.0, _bump_lateral_decay_mps2 * delta)
	elif absf(_bump_lateral_offset_m) > 0.001:
		_bump_lateral_offset_m = move_toward(_bump_lateral_offset_m, 0.0, 2.2 * delta)
	if stumbling:
		_stumble_speed_mult = _stumble_speed_factor
	else:
		_stumble_speed_mult = move_toward(_stumble_speed_mult, 1.0, 0.85 * delta)
	current_speed_mps = compute_target_speed_mps(base_top_speed_mps, elapsed_sec, _sprint_bonus_mps) * _stumble_speed_mult * _bump_speed_mult
	var prev_lap_s: float = lap_s
	lap_s += current_speed_mps * delta
	var just_finished: bool = false
	if lap_s >= total_len:
		lap_s = total_len
		finished = true
		finish_time_sec = elapsed_sec
		current_speed_mps = 0.0
		just_finished = true

	_place_on_spline(lap_s, spline_track, arch0_spline_s, total_len, delta)
	_lateral_vel_mps = (_effective_lane_m - prev_lane_m) / delta

	if obstacles != null and not just_finished:
		var hit_res: Dictionary = obstacles.check_racer_hit("rival_%d" % rival_index, prev_lap_s, lap_s, _effective_lane_m, global_position.y, prev_lane_m, prev_world_y)
		if bool(hit_res.get("hit", false)):
			var keep_f: float = RaceObstacles.scaled_keep_factor(float(hit_res.get("speed_keep_factor", 0.60)), mount_id)
			apply_obstacle_stumble(keep_f, float(hit_res.get("duration_sec", 1.0)))

	if _orientation_holder != null and is_instance_valid(_orientation_holder):
		if _stumble_timer > 0.0:
			var su: float = _stumble_timer / maxf(0.01, _stumble_duration)
			_orientation_holder.rotation = Vector3(-0.14 * su, _base_orient_yaw, sin((1.0 - su) * PI * 5.0) * 0.13 * su)
		else:
			_orientation_holder.rotation = Vector3(0.0, _base_orient_yaw, 0.0)

	if just_finished:
		stop_at_finish()
	elif mount_character != null and is_instance_valid(mount_character):
		var anim_ref_spd: float = _handling_profile.top_speed_mps if _handling_profile != null else base_top_speed_mps
		mount_character.follow_leap(_vertical_vel, _is_airborne, delta)
		mount_character.update_motion_visuals(current_speed_mps, maxf(1.0, anim_ref_spd), false, false)


func _place_on_spline(s_lap: float, spline_track: TrackSplineRibbon3D, arch0_spline_s: float, total_len: float, delta: float = 0.0) -> void:
	if spline_track == null or spline_track.curve == null or total_len <= 0.01:
		return
	var sample: Dictionary
	var center_ws: Vector3
	var tangent_ws: Vector3
	var right_ws: Vector3
	if s_lap < 0.0:
		# Tangent-continuous start grid behind Arch 0: shares the exact road frame at Arch 0
		# so all racers align with the road through Arch 0 and join the spline cleanly at s = 0.
		sample = sample_road_frame(spline_track, fposmod(arch0_spline_s, total_len), total_len)
		center_ws = sample["center_ws"] as Vector3
		var t_raw: Vector3 = sample["tangent_ws"] as Vector3
		var t_flat: Vector3 = Vector3(t_raw.x, 0.0, t_raw.z)
		tangent_ws = t_flat.normalized() if t_flat.length_squared() > 1e-5 else Vector3.FORWARD
		var r_raw: Vector3 = sample["right_ws"] as Vector3
		var r_flat: Vector3 = Vector3(r_raw.x, 0.0, r_raw.z)
		right_ws = r_flat.normalized() if r_flat.length_squared() > 1e-5 else tangent_ws.cross(Vector3.UP).normalized()
		center_ws = center_ws + tangent_ws * s_lap
	else:
		var d_spline: float = fposmod(arch0_spline_s + s_lap, total_len)
		sample = sample_road_frame(spline_track, d_spline, total_len)
		center_ws = sample["center_ws"] as Vector3
		tangent_ws = sample["tangent_ws"] as Vector3
		right_ws = sample["right_ws"] as Vector3

	var lane_scale: float = 1.0
	var road_max_lat: float = maxf(0.5, spline_track.road_width_m * 0.5 - 0.7)
	var max_lat: float = road_max_lat
	if spline_track.bridge_clear_radius_m > 0.1:
		var d_br: float = Vector2(center_ws.x, center_ws.z).distance_to(spline_track.bridge_center_xz)
		var funnel: float = smoothstep(7.8, 20.0, d_br)
		lane_scale = lerpf(0.72, 1.0, funnel)
		var bridge_max_lat: float = maxf(0.5, spline_track.bridge_inner_half_width_m - 0.75)
		max_lat = lerpf(bridge_max_lat, road_max_lat, funnel)
	var eff_lane: float = clampf((_current_lane_m + _bump_lateral_offset_m) * lane_scale, -max_lat, max_lat)
	_effective_lane_m = eff_lane
	var pos_ws: Vector3 = center_ws + right_ws * eff_lane

	var terrain_y: float = RoyalProvingGrounds.sample_terrain_height(pos_ws.x, pos_ws.z) + 0.06
	var base_y: float = maxf(terrain_y, center_ws.y)
	var surface_y: float = base_y
	var hit_ramp: bool = false

	if is_inside_tree() and get_world_3d() != null and get_world_3d().space.is_valid():
		var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		var ray_top: float = maxf(base_y, _vertical_y if _has_vertical_y else base_y) + 2.4
		var ray_bot: float = base_y - 1.5
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(pos_ws.x, ray_top, pos_ws.z),
			Vector3(pos_ws.x, ray_bot, pos_ws.z)
		)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit: Dictionary = space_state.intersect_ray(query)
		if not hit.is_empty():
			var col: Object = hit.get("collider") as Object
			var hit_n: Vector3 = hit.get("normal", Vector3.UP) as Vector3
			var hit_p: Vector3 = hit.get("position", pos_ws) as Vector3
			if col is StaticBody3D and not (col is TrackSpeedArch3D) and hit_n.y >= 0.55 and hit_p.y <= base_y + 2.3:
				if hit_p.y > surface_y:
					surface_y = hit_p.y
				if col is TrackJumpRamp3D:
					hit_ramp = true

	if not _has_vertical_y or delta <= 0.0:
		_vertical_y = surface_y
		_vertical_vel = 0.0
		_is_airborne = false
		_was_on_ramp = hit_ramp
		_has_vertical_y = true
	else:
		if _is_airborne:
			_vertical_vel -= GroundLocomotionController.GRAVITY_MPS2 * delta
			_vertical_y += _vertical_vel * delta
			if _vertical_y <= surface_y:
				_vertical_y = surface_y
				_vertical_vel = 0.0
				_is_airborne = false
		else:
			if _was_on_ramp and not hit_ramp and (_vertical_y - surface_y) > 0.35:
				_vertical_vel = maxf(_vertical_vel, 6.2)
				_is_airborne = true
				_vertical_y += _vertical_vel * delta
				if mount_character != null and is_instance_valid(mount_character):
					mount_character.leap()
			else:
				var dy_dt: float = (surface_y - _vertical_y) / maxf(0.001, delta)
				_vertical_vel = clampf(dy_dt, 0.0, 9.0) if hit_ramp else 0.0
				_vertical_y = surface_y
		_was_on_ramp = hit_ramp

	pos_ws.y = _vertical_y
	global_position = pos_ws
	var tang_xz: Vector2 = Vector2(tangent_ws.x, tangent_ws.z)
	if tang_xz.length_squared() > 1e-5:
		tang_xz = tang_xz.normalized()
		global_rotation = Vector3(0.0, atan2(-tang_xz.x, -tang_xz.y), 0.0)


static func sample_road_frame(spline_track: TrackSplineRibbon3D, d_spline: float, total_len: float) -> Dictionary:
	var pts: PackedVector3Array = spline_track.get("_sampled_points") as PackedVector3Array
	var tangs: PackedVector3Array = spline_track.get("_sampled_tangents") as PackedVector3Array
	var rights: PackedVector3Array = spline_track.get("_sampled_rights") as PackedVector3Array
	var lifts: PackedFloat32Array = spline_track.get("_sampled_bridge_lift") as PackedFloat32Array

	if pts != null and pts.size() >= 2 and tangs != null and rights != null and pts.size() == tangs.size() and pts.size() == rights.size():
		var seg_count: int = pts.size() - 1
		var u: float = clampf(d_spline / maxf(1.0, total_len), 0.0, 1.0)
		var f_idx: float = u * float(seg_count)
		var i0: int = clampi(int(floorf(f_idx)), 0, seg_count - 1)
		var i1: int = i0 + 1
		var t: float = clampf(f_idx - float(i0), 0.0, 1.0)
		var p_local: Vector3 = pts[i0].lerp(pts[i1], t)
		var tang_local: Vector3 = tangs[i0].lerp(tangs[i1], t)
		var right_local: Vector3 = rights[i0].lerp(rights[i1], t)
		var lift: float = lerpf(lifts[i0], lifts[i1], t) if (lifts != null and lifts.size() == pts.size()) else 0.0
		var tang_ws: Vector3 = (spline_track.global_transform.basis * tang_local).normalized()
		var right_ws: Vector3 = (spline_track.global_transform.basis * right_local).normalized()
		return {
			"center_ws": spline_track.to_global(p_local),
			"tangent_ws": tang_ws,
			"right_ws": right_ws,
			"bridge_lift": lift,
		}

	var p_c: Vector3 = spline_track.to_global(spline_track.curve.sample_baked(d_spline, true))
	var p_n: Vector3 = spline_track.to_global(spline_track.curve.sample_baked(fposmod(d_spline + 1.5, total_len), true))
	var t_ws: Vector3 = (p_n - p_c).normalized()
	var r_ws: Vector3 = t_ws.cross(Vector3.UP).normalized()
	return {
		"center_ws": p_c,
		"tangent_ws": t_ws,
		"right_ws": r_ws,
		"bridge_lift": 0.0,
	}


static func build_rival_presets() -> Array[Dictionary]:
	# Three distinct rivals: differing ground mounts, outfits, hairstyles, and palettes.
	var p0: PrincessProfile = PrincessProfile.new()
	p0.princess_name = "Lady Celestia"
	p0.hair_scalp_id = &"scalp_high_plume_tail"
	p0.hair_bangs_id = &"bangs_high_plume_tail"
	p0.hair_back_id = &"back_high_plume_tail"
	p0.hair_root_color = Color(0.24, 0.34, 0.58, 1.0)
	p0.hair_tip_color = Color(0.68, 0.80, 0.98, 1.0)
	p0.eye_primary_color = Color(0.18, 0.36, 0.72, 1.0)
	p0.set_equipped_item("BOTTOM", &"dress_03a_midnight_star_gown")
	p0.wardrobe_palettes["BOTTOM"] = PackedColorArray([
		Color(0.18, 0.28, 0.62, 1.0),
		Color(0.92, 0.94, 1.0, 1.0),
		Color(0.84, 0.76, 0.96, 1.0),
	])
	p0.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")
	p0.wardrobe_palettes["SHOES"] = PackedColorArray([
		Color(0.18, 0.28, 0.62, 1.0),
		Color(0.92, 0.94, 1.0, 1.0),
		Color(0.94, 0.84, 0.42, 1.0),
	])

	var p1: PrincessProfile = PrincessProfile.new()
	p1.princess_name = "Duchess Aurelia"
	p1.hair_scalp_id = &"scalp_royal_braids"
	p1.hair_bangs_id = &"bangs_royal_braids"
	p1.hair_back_id = &"back_royal_braids"
	p1.hair_root_color = Color(0.76, 0.52, 0.18, 1.0)
	p1.hair_tip_color = Color(0.98, 0.86, 0.44, 1.0)
	p1.eye_primary_color = Color(0.16, 0.52, 0.36, 1.0)
	p1.set_equipped_item("BOTTOM", &"dress_01a_rose_court_ballgown")
	p1.wardrobe_palettes["BOTTOM"] = PackedColorArray([
		Color(0.76, 0.16, 0.28, 1.0),
		Color(0.98, 0.94, 0.86, 1.0),
		Color(0.94, 0.76, 0.28, 1.0),
	])
	p1.set_equipped_item("SHOES", &"shoe_01b_brocade_laced_tallboots")
	p1.wardrobe_palettes["SHOES"] = PackedColorArray([
		Color(0.68, 0.14, 0.24, 1.0),
		Color(0.96, 0.92, 0.84, 1.0),
		Color(0.94, 0.76, 0.28, 1.0),
	])

	var p2: PrincessProfile = PrincessProfile.new()
	p2.princess_name = "Princess Briar"
	p2.hair_scalp_id = &"scalp_ringlets"
	p2.hair_bangs_id = &"bangs_ringlets"
	p2.hair_back_id = &"back_ringlets"
	p2.hair_root_color = Color(0.68, 0.26, 0.22, 1.0)
	p2.hair_tip_color = Color(0.96, 0.56, 0.42, 1.0)
	p2.eye_primary_color = Color(0.54, 0.28, 0.62, 1.0)
	p2.set_equipped_item("BOTTOM", &"dress_02a_meadow_sundress")
	p2.wardrobe_palettes["BOTTOM"] = PackedColorArray([
		Color(0.18, 0.56, 0.40, 1.0),
		Color(0.98, 0.96, 0.88, 1.0),
		Color(0.96, 0.78, 0.34, 1.0),
	])
	p2.set_equipped_item("SHOES", &"shoe_01a_courser_buckled_boots")
	p2.wardrobe_palettes["SHOES"] = PackedColorArray([
		Color(0.42, 0.26, 0.16, 1.0),
		Color(0.86, 0.76, 0.58, 1.0),
		Color(0.94, 0.78, 0.34, 1.0),
	])

	return [
		{
			"name": "Lady Celestia",
			"mount_id": &"mount_unicorn",
			"mount_overrides": {
				"body_primary": Color(0.95, 0.94, 1.0, 1.0),
				"body_secondary": Color(0.62, 0.66, 0.88, 1.0),
				"mane_root": Color(0.46, 0.56, 0.92, 1.0),
				"mane_tip": Color(0.84, 0.90, 1.0, 1.0),
			},
			"profile": p0,
		},
		{
			"name": "Duchess Aurelia",
			"mount_id": &"mount_kirin",
			"mount_overrides": {
				"body_primary": Color(0.92, 0.82, 0.62, 1.0),
				"body_secondary": Color(0.66, 0.22, 0.26, 1.0),
				"mane_root": Color(0.82, 0.20, 0.24, 1.0),
				"mane_tip": Color(0.98, 0.82, 0.34, 1.0),
			},
			"profile": p1,
		},
		{
			"name": "Princess Briar",
			"mount_id": &"mount_pony",
			"mount_overrides": {
				"body_primary": Color(0.76, 0.52, 0.36, 1.0),
				"body_secondary": Color(0.96, 0.90, 0.80, 1.0),
				"mane_root": Color(0.42, 0.22, 0.14, 1.0),
				"mane_tip": Color(0.88, 0.66, 0.42, 1.0),
			},
			"profile": p2,
		},
	]


static func build_prince_banner_post(arch0: TrackSpeedArch3D, prince_tex: Texture2D) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "TailorPrinceBannerPost"

	var post_pos: Vector3 = Vector3(4.5, 0.0, -18.0)
	if arch0 != null and is_instance_valid(arch0):
		var arch_right: Vector3 = arch0.global_transform.basis.x
		arch_right.y = 0.0
		arch_right = arch_right.normalized() if arch_right.length_squared() > 1e-4 else Vector3.RIGHT
		var arch_fwd: Vector3 = -arch0.global_transform.basis.z
		arch_fwd.y = 0.0
		arch_fwd = arch_fwd.normalized() if arch_fwd.length_squared() > 1e-4 else Vector3.FORWARD
		post_pos = arch0.global_position + arch_right * 5.8 + arch_fwd * 1.4
	post_pos.y = RoyalProvingGrounds.sample_terrain_height(post_pos.x, post_pos.z)
	root.position = post_pos

	# Small royal timber & brass banner post
	var wood_mat: StandardMaterial3D = StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.40, 0.24, 0.16, 1.0)
	wood_mat.roughness = 0.78

	var gold_mat: StandardMaterial3D = StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.94, 0.78, 0.34, 1.0)
	gold_mat.metallic = 0.65
	gold_mat.roughness = 0.28

	# Build slender octangular post and crown finial via SurfaceTool
	var post_mi: MeshInstance3D = MeshInstance3D.new()
	post_mi.name = "BannerPostShaft"
	post_mi.mesh = _make_tapered_post_mesh(0.085, 0.055, 2.35)
	post_mi.material_override = wood_mat
	root.add_child(post_mi)

	TrackKitBuilder.add_torus(root, 0.09, 0.14, Vector3(0.0, 2.36, 0.0), Vector3.ZERO, gold_mat, 18)

	# Billboard portrait frame standing atop the banner post
	var tex: Texture2D = prince_tex if prince_tex != null else _make_fallback_prince_texture()
	var billboard_mi: MeshInstance3D = MeshInstance3D.new()
	billboard_mi.name = "PrincePortraitBillboard"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(1.55, 1.95)
	var bmat: StandardMaterial3D = StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bmat.albedo_texture = tex
	quad.material = bmat
	billboard_mi.mesh = quad
	billboard_mi.position = Vector3(0.0, 3.38, 0.0)
	root.add_child(billboard_mi)

	return root


static func _make_tapered_post_mesh(r_bot: float, r_top: float, height: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = 8
	var slope_y: float = (r_bot - r_top) / maxf(0.01, height)
	for i: int in range(sides):
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var b0: Vector3 = Vector3(cos(a0) * r_bot, 0.0, sin(a0) * r_bot)
		var b1: Vector3 = Vector3(cos(a1) * r_bot, 0.0, sin(a1) * r_bot)
		var t0: Vector3 = Vector3(cos(a0) * r_top, height, sin(a0) * r_top)
		var t1: Vector3 = Vector3(cos(a1) * r_top, height, sin(a1) * r_top)
		var n0: Vector3 = Vector3(cos(a0), slope_y, sin(a0)).normalized()
		var n1: Vector3 = Vector3(cos(a1), slope_y, sin(a1)).normalized()
		# Godot front-face winding is clockwise from the outside.
		st.set_normal(n0); st.add_vertex(b0)
		st.set_normal(n1); st.add_vertex(b1)
		st.set_normal(n1); st.add_vertex(t1)
		st.set_normal(n0); st.add_vertex(b0)
		st.set_normal(n1); st.add_vertex(t1)
		st.set_normal(n0); st.add_vertex(t0)
	return st.commit()


static func _make_fallback_prince_texture() -> ImageTexture:
	var img: Image = Image.create(64, 80, false, Image.FORMAT_RGBA8)
	for y: int in range(80):
		for x: int in range(64):
			var border: bool = (x < 4 or x >= 60 or y < 4 or y >= 76)
			if border:
				img.set_pixel(x, y, Color(0.92, 0.76, 0.34, 1.0))
			else:
				img.set_pixel(x, y, Color(0.32, 0.14, 0.24, 1.0))
	return ImageTexture.create_from_image(img)
