class_name OnFootExplorerController
extends CharacterBody3D

# Reusable 3rd-person Jolt Physics on-foot Princess controller for the Royal Proving Grounds
# and Milestone 8 3D Royal Hub (Grand Courtyard, Boutique, Royal Stables & High Eyrie).

const StepUp = preload("res://scripts/racing/step_up_helper.gd")
const PRINCESS_SCENE_PATH: String = "res://scenes/entities/princess_character.tscn"

## A step after a target that walks on gets at most this much longer than planned.
const BENT_STEP_LONGER_M: float = 2.0

signal mount_prompt_changed(can_mount: bool, target_racer: Node3D, display_label: String, subtitle_label: String)
signal mounted_into_racer(racer: Node3D)
signal dismount_completed()
signal splash_ford_stepped(world_pos: Vector3, speed_mps: float)

@export var walk_speed_mps: float = 2.0
@export var run_speed_mps: float = 4.6
@export var sprint_speed_mps: float = 7.6
@export var dodge_roll_speed_mps: float = 8.4
@export var acceleration_mps2: float = 26.0
@export var deceleration_mps2: float = 30.0
@export var air_control_factor: float = 0.56
@export var jump_velocity_mps: float = 6.5
@export var gravity_mps2: float = 17.8
@export var turn_speed_rad_s: float = 13.5
@export var mount_interact_radius_m: float = 3.1

var princess: PrincessCharacter = null
var anim_controller: PrincessAnimationController = null
var foot_modifier: PrincessFootLocomotionModifier3D = null
var camera_reference_yaw_rad: float = 0.0
var is_active_explorer: bool = true
var input_blocked: bool = false
var external_move_input: Vector2 = Vector2.ZERO
var use_external_input: bool = false
var external_sprint: bool = false
var external_jump_just_pressed: bool = false
var external_dodge_roll_just_pressed: bool = false

var _roll_dir_ws: Vector3 = Vector3.FORWARD
var _roll_timer: float = 0.0
var _roll_cooldown: float = 0.0
var combat_lock_target_ws: Vector3 = Vector3.ZERO
var has_combat_lock: bool = false
var _lunge_dir_ws: Vector3 = Vector3.FORWARD
var _lunge_speed_mps: float = 0.0
var _lunge_timer: float = 0.0
var _lunge_distance_m: float = 0.0
var _lunge_planned_m: float = 0.0
var _lunge_duration: float = 0.0
var _is_fast_step: bool = false # the last step of a roll or a dash is still fast when its time has already run out

var _collider: CollisionShape3D = null
var _visual_pivot: Node3D = null
var _nearest_mount_target: Node3D = null
var _last_prompt_target: Node3D = null
var _mount_candidates: Array[Node3D] = []
var _prev_yaw: float = 0.0
var _dismount_vault_timer: float = 0.0
var _dismount_vault_duration: float = 0.28
var _dismount_start_offset_ws: Vector3 = Vector3.ZERO
var _dismount_grace_racer: CharacterBody3D = null
var _dismount_grace_timer: float = 0.0
var _water_level_y: float = -999.0
var _splash_cooldown: float = 0.0
var _stepped_up_last_frame: bool = false
var _last_floor_y: float = NAN


func _ready() -> void:
	RoyalInputBindings.ensure_registered()
	floor_snap_length = 0.32
	floor_max_angle = deg_to_rad(48.0)
	floor_stop_on_slope = true
	_ensure_collision_capsule()
	_ensure_visual_pivot()
	_prev_yaw = global_rotation.y


func setup_princess_from_save(override_profile: PrincessProfile = null) -> PrincessCharacter:
	_ensure_visual_pivot()
	if princess == null or not is_instance_valid(princess):
		var packed: PackedScene = ResourceLoader.load(PRINCESS_SCENE_PATH) as PackedScene
		if packed != null:
			princess = packed.instantiate() as PrincessCharacter
			princess.name = "ExplorerPrincess"
			_visual_pivot.add_child(princess)
			princess.ensure_initialized()

	var prof: PrincessProfile = override_profile
	if prof == null:
		var sm: Node = get_node_or_null("/root/SaveManager")
		if sm != null:
			if sm.has_method("has_saved_profile") and bool(sm.call("has_saved_profile")) and sm.get("current_profile") == null:
				sm.call("load_profile")
			if sm.get("current_profile") is PrincessProfile:
				prof = sm.get("current_profile") as PrincessProfile
		if prof == null:
			prof = PrincessProfile.new()
	prof = _ensure_clothed_riding_profile(prof)

	princess.idle_motion_enabled = false
	princess.apply_profile(prof, true)
	_attach_or_refresh_foot_modifier(princess)
	return princess


func register_mount_candidates(candidates: Array[Node3D]) -> void:
	_mount_candidates = candidates


func set_water_ford_level(y_level: float) -> void:
	_water_level_y = y_level


func get_active_princess() -> PrincessCharacter:
	return princess if is_instance_valid(princess) else null


func get_visual_pivot() -> Node3D:
	_ensure_visual_pivot()
	return _visual_pivot


func get_nearest_mount_target() -> Node3D:
	return _nearest_mount_target


func get_camera_focus_world_position() -> Vector3:
	if _visual_pivot != null and _visual_pivot.is_inside_tree():
		return _visual_pivot.global_position + Vector3(0.0, 1.24, 0.0)
	return global_position + Vector3(0.0, 1.24, 0.0)


func apply_combat_lunge(dir_ws: Vector3, speed_mps: float, duration_sec: float = 0.16) -> void:
	var flat_d: Vector3 = Vector3(dir_ws.x, 0.0, dir_ws.z)
	if flat_d.length_squared() < 0.0001:
		return
	_lunge_dir_ws = flat_d.normalized()
	_lunge_speed_mps = clampf(speed_mps, 1.5, 14.5)
	_lunge_timer = clampf(duration_sec, 0.06, 0.34)
	_lunge_distance_m = 0.0
	face_combat_direction(_lunge_dir_ws)


## Carries her over an exact distance towards the target, fast at first and slower at the end. A negative distance
## is a step back, and without a distance she stops where she is. She faces the target in all cases, and stands still for
## `wait_sec` before she starts.
func apply_combat_step(to_target_ws: Vector3, distance_m: float, duration_sec: float, wait_sec: float = 0.0) -> void:
	var flat_d: Vector3 = Vector3(to_target_ws.x, 0.0, to_target_ws.z)
	if flat_d.length_squared() < 0.0001:
		return
	flat_d = flat_d.normalized()
	face_combat_direction(flat_d)
	_lunge_dir_ws = flat_d * signf(distance_m)
	_lunge_distance_m = absf(distance_m)
	_lunge_planned_m = _lunge_distance_m
	_lunge_speed_mps = 0.0
	_lunge_duration = clampf(duration_sec, 0.05, 0.60)
	_lunge_timer = _lunge_duration + maxf(0.0, wait_sec)


## Bends the rest of an exact step, because its target walks on: she turns to it and ends `distance_m` from where she
## is now. If something holds her up, she doesn't make up for all of it, or she would shoot along it at the end.
func bend_combat_step(to_target_ws: Vector3, distance_m: float, max_turn_rad: float) -> void:
	var flat_d: Vector3 = Vector3(to_target_ws.x, 0.0, to_target_ws.z)
	var left: float = 1.0 - _get_step_progress(_lunge_timer)
	if _lunge_timer <= 0.0 or _lunge_speed_mps > 0.0 or left < 0.01 or flat_d.length_squared() < 0.0001:
		return
	flat_d = flat_d.normalized()
	_lunge_dir_ws = flat_d * signf(distance_m)
	_lunge_distance_m = minf(absf(distance_m) / left, _lunge_planned_m + BENT_STEP_LONGER_M)
	var turn: float = angle_difference(global_rotation.y, atan2(-flat_d.x, -flat_d.z))
	global_rotation.y += clampf(turn, -max_turn_rad, max_turn_rad)
	_prev_yaw = global_rotation.y


## Ends a lunge or step at once. She keeps no more speed from it than she can run.
func cancel_combat_step() -> void:
	if _lunge_timer > 0.0:
		var flat: Vector2 = Vector2(velocity.x, velocity.z).limit_length(run_speed_mps)
		velocity.x = flat.x
		velocity.z = flat.y
	_lunge_timer = 0.0
	_lunge_distance_m = 0.0


## A dodge roll, a step of a blow or the dash of a finisher: she means to be that fast.
func is_rolling_or_dashing() -> bool:
	return _roll_timer > 0.0 or _lunge_timer > 0.0 or _is_fast_step


func face_combat_direction(dir_ws: Vector3) -> void:
	var tgt_y: float = atan2(-dir_ws.x, -dir_ws.z)
	global_rotation.y = tgt_y
	_prev_yaw = tgt_y


## Part of an exact step that is done when `remaining_sec` are left.
func _get_step_progress(remaining_sec: float) -> float:
	var x: float = 1.0 - clampf(remaining_sec / maxf(0.01, _lunge_duration), 0.0, 1.0)
	return x * (1.5 - 0.5 * x * x)


func handoff_princess_for_mounting() -> PrincessCharacter:
	if princess == null or not is_instance_valid(princess):
		return null
	if anim_controller != null and is_instance_valid(anim_controller):
		anim_controller.reset_locomotion_state()
		anim_controller.is_mounted_mode = true
	if foot_modifier != null and is_instance_valid(foot_modifier):
		foot_modifier.reset_locomotion_state()
		foot_modifier.active = false
		foot_modifier.influence = 0.0
	_roll_timer = 0.0
	_is_fast_step = false
	_stepped_up_last_frame = false
	_last_floor_y = NAN
	cancel_combat_step()
	is_active_explorer = false
	visible = false
	if _collider != null:
		_collider.disabled = true
	velocity = Vector3.ZERO
	_clear_mount_prompt()
	var handed: PrincessCharacter = princess
	princess = null
	return handed


func receive_dismounted_princess(
	returned_princess: PrincessCharacter,
	saddle_origin_ws: Vector3,
	land_target_ws: Vector3,
	facing_yaw_rad: float,
	dismounted_from_racer: CharacterBody3D = null
) -> void:
	_clear_dismount_collision_grace()
	_ensure_visual_pivot()
	global_position = land_target_ws
	global_rotation = Vector3(0.0, facing_yaw_rad, 0.0)
	_prev_yaw = facing_yaw_rad
	velocity = Vector3.ZERO
	_stepped_up_last_frame = false
	_last_floor_y = NAN
	visible = true
	if _collider != null:
		_collider.disabled = false
	if dismounted_from_racer != null and is_instance_valid(dismounted_from_racer):
		add_collision_exception_with(dismounted_from_racer)
		_dismount_grace_racer = dismounted_from_racer
		_dismount_grace_timer = 0.55
	is_active_explorer = true

	princess = returned_princess
	if princess != null and is_instance_valid(princess):
		princess.set_live_reparenting(true)
		if princess.get_parent() != _visual_pivot:
			if princess.get_parent() != null:
				princess.reparent(_visual_pivot, false)
			else:
				_visual_pivot.add_child(princess)
		princess.set_live_reparenting(false)
		princess.position = Vector3.ZERO
		princess.rotation = Vector3.ZERO
		princess.scale = Vector3.ONE
		princess.idle_motion_enabled = false
		_attach_or_refresh_foot_modifier(princess)
		if anim_controller != null and is_instance_valid(anim_controller):
			anim_controller.reset_locomotion_state()
			anim_controller.is_mounted_mode = false
			anim_controller.active = true
			anim_controller.influence = 1.0
		princess.trigger_jump_billow()

	# Smooth 0.36 s parabolic dismount vault offset on _visual_pivot so zero snapping occurs
	var raw_off: Vector3 = saddle_origin_ws - land_target_ws
	if raw_off.length() > 2.4:
		raw_off = raw_off.normalized() * 1.25
	_dismount_start_offset_ws = raw_off
	_dismount_vault_timer = _dismount_vault_duration
	_visual_pivot.global_position = land_target_ws + _dismount_start_offset_ws
	dismount_completed.emit()


func finish_vault_immediately() -> void:
	_dismount_vault_timer = 0.0
	if _visual_pivot != null:
		_visual_pivot.position = Vector3.ZERO
	if foot_modifier != null and is_instance_valid(foot_modifier):
		foot_modifier.vault_pose_weight = 0.0
	if princess != null and is_instance_valid(princess):
		princess.reset_cloth_physics()


func _clear_dismount_collision_grace() -> void:
	if _dismount_grace_racer != null and is_instance_valid(_dismount_grace_racer):
		remove_collision_exception_with(_dismount_grace_racer)
	_dismount_grace_racer = null
	_dismount_grace_timer = 0.0


func _physics_process(delta: float) -> void:
	if not is_active_explorer:
		return

	if _dismount_grace_timer > 0.0:
		_dismount_grace_timer = maxf(0.0, _dismount_grace_timer - delta)
		if _dismount_grace_timer <= 0.0:
			_clear_dismount_collision_grace()

	var vaulting_off: bool = (_dismount_vault_timer > 0.0)
	if vaulting_off:
		_dismount_vault_timer = maxf(0.0, _dismount_vault_timer - delta)
		var u: float = 1.0 - (_dismount_vault_timer / maxf(0.01, _dismount_vault_duration))
		var smooth_u: float = u * u * (3.0 - 2.0 * u)
		var arc_lift: float = sin(u * PI) * 0.34
		var cur_off_ws: Vector3 = _dismount_start_offset_ws.lerp(Vector3.ZERO, smooth_u) + Vector3(0.0, arc_lift, 0.0)
		_visual_pivot.global_position = global_position + cur_off_ws
		if foot_modifier != null and is_instance_valid(foot_modifier):
			foot_modifier.vault_pose_weight = 1.0 - smooth_u
	else:
		_visual_pivot.position = Vector3.ZERO
		if foot_modifier != null and is_instance_valid(foot_modifier):
			foot_modifier.vault_pose_weight = 0.0

	if _roll_cooldown > 0.0:
		_roll_cooldown = maxf(0.0, _roll_cooldown - delta)

	# Bug 2E Fix: Hold WASD/Jump/Roll cleanly during the 0.28 s dismount hop so _visual_pivot never drifts/snaps!
	var block_ctrl: bool = input_blocked or vaulting_off
	var move_in: Vector2 = external_move_input if use_external_input else (Vector2.ZERO if block_ctrl else RoyalInputBindings.get_move_vector())
	# V10 Issue #6 Fix: NEVER force sprinting on `move_in.length() > 0.92` (which broke keyboard WASD)!
	# Default WASD runs cleanly at 4.6 m/s (`anim_run`); holding Left Shift / L3 / LB triggers 7.6 m/s (`anim_sprint`)!
	var sprinting: bool = external_sprint if use_external_input else (false if block_ctrl else Input.is_action_pressed(&"action_sprint_boost"))
	var jump_pressed: bool = external_jump_just_pressed if use_external_input else (false if block_ctrl else Input.is_action_just_pressed(&"action_jump_drift"))
	var roll_pressed: bool = external_dodge_roll_just_pressed if use_external_input else (false if block_ctrl else Input.is_action_just_pressed(&"action_dodge_roll"))
	external_jump_just_pressed = false
	external_dodge_roll_just_pressed = false

	var cam_basis: Basis = Basis(Vector3.UP, camera_reference_yaw_rad)
	var wish_dir: Vector3 = (cam_basis * Vector3(move_in.x, 0.0, move_in.y))
	wish_dir.y = 0.0
	var wish_mag: float = clampf(move_in.length(), 0.0, 1.0)
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()

	var grounded_before: bool = is_on_floor() or _stepped_up_last_frame

	# 8-Way Grounded Combat Dodge-Roll (ALT / Gamepad B)
	if roll_pressed and grounded_before and _roll_timer <= 0.0 and _roll_cooldown <= 0.0:
		_roll_dir_ws = wish_dir if wish_mag > 0.08 else (-global_transform.basis.z.normalized())
		if anim_controller == null or anim_controller.trigger_dodge_roll():
			_roll_timer = 0.58
			_roll_cooldown = 0.68
			var r_yaw: float = atan2(-_roll_dir_ws.x, -_roll_dir_ws.z)
			global_rotation.y = r_yaw
			_prev_yaw = r_yaw

	# While her blow is frozen she stays where she is, also in the air. Afterwards she goes on as if no time had passed.
	if anim_controller != null and anim_controller.is_swing_frozen() and not (jump_pressed and grounded_before):
		return

	if grounded_before and _roll_timer <= 0.0 and wish_mag > 0.30 and anim_controller != null:
		anim_controller.cancel_melee_recovery()

	var is_bow_aiming: bool = anim_controller != null and anim_controller.is_bow_aiming_or_drawing()
	var is_melee_committed: bool = anim_controller != null and anim_controller.is_melee_committed()
	var is_melee_swing_air: bool = (not grounded_before) and anim_controller != null and anim_controller.is_melee_attacking() and not anim_controller.is_melee_charging()
	var horiz_vel: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var ctrl_k: float = 1.0 if grounded_before else air_control_factor

	_is_fast_step = _roll_timer > 0.0 or _lunge_timer > 0.0
	if _roll_timer > 0.0:
		_roll_timer = maxf(0.0, _roll_timer - delta)
		_lunge_timer = 0.0
		var roll_u: float = 1.0 - (_roll_timer / 0.58)
		var roll_spd: float = dodge_roll_speed_mps * (1.0 - 0.42 * roll_u * roll_u)
		horiz_vel = _roll_dir_ws * roll_spd
	elif _lunge_timer > 0.0:
		var remaining_before: float = _lunge_timer
		_lunge_timer = maxf(0.0, _lunge_timer - delta)
		var l_spd: float = _lunge_speed_mps * clampf(_lunge_timer / 0.12, 0.35, 1.0)
		if _lunge_distance_m > 0.0:
			l_spd = _lunge_distance_m * (_get_step_progress(_lunge_timer) - _get_step_progress(remaining_before)) / maxf(0.001, delta)
		horiz_vel = _lunge_dir_ws * l_spd
	elif is_melee_committed and grounded_before:
		horiz_vel = horiz_vel.move_toward(Vector3.ZERO, deceleration_mps2 * delta)
	elif is_melee_swing_air:
		pass
	else:
		var max_move_spd: float = sprint_speed_mps if sprinting else run_speed_mps
		if is_bow_aiming:
			max_move_spd = walk_speed_mps * 1.25  # Poised 360-deg strafe speed while drawing Recurve Bow!
		elif has_combat_lock and not sprinting:
			max_move_spd = run_speed_mps * 0.88   # Agile duel strafe-orbit speed while Hard-Locked!
		var target_top: float = (lerpf(0.0, walk_speed_mps, wish_mag / 0.55) if wish_mag < 0.55 else lerpf(walk_speed_mps, max_move_spd, (wish_mag - 0.55) / 0.45))
		if wish_mag >= 0.90:
			target_top = max_move_spd
		if wish_mag > 0.04:
			horiz_vel = horiz_vel.move_toward(wish_dir * target_top, acceleration_mps2 * ctrl_k * delta)
		else:
			horiz_vel = horiz_vel.move_toward(Vector3.ZERO, deceleration_mps2 * ctrl_k * delta)

	velocity.x = horiz_vel.x
	velocity.z = horiz_vel.z

	if grounded_before:
		if jump_pressed and _roll_timer <= 0.0:
			cancel_combat_step()
			velocity.y = jump_velocity_mps
			grounded_before = false
			_stepped_up_last_frame = false
			_last_floor_y = NAN
			if anim_controller != null and is_instance_valid(anim_controller):
				anim_controller.trigger_jump()
			if princess != null and is_instance_valid(princess):
				princess.trigger_jump_billow()
		elif velocity.y < 0.0:
			velocity.y = -0.25
	else:
		velocity.y = maxf(velocity.y - gravity_mps2 * delta, -26.0)

	var pre_xf: Transform3D = global_transform
	if is_on_floor():
		_last_floor_y = pre_xf.origin.y
	var pre_planar: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	move_and_slide()
	if is_on_floor():
		_last_floor_y = global_position.y

	var stepped_up: bool = false
	if grounded_before and velocity.y <= 0.1 and pre_planar.length() > 0.05:
		stepped_up = StepUp.try_step_up(self, pre_xf, pre_planar, delta, StepUp.MAX_STEP_HEIGHT_M, _last_floor_y)
	_stepped_up_last_frame = stepped_up
	var grounded_now: bool = is_on_floor() or stepped_up

	var planar_spd: float = Vector2(velocity.x, velocity.z).length()
	var turn_lean: float = 0.0
	if _roll_timer <= 0.0 and _lunge_timer <= 0.0 and not is_bow_aiming:
		if has_combat_lock and not sprinting:
			# Duel Strafe-Orbit Facing: Princess keeps blade/lance squarely facing locked enemy while A/D strafes!
			var to_lock: Vector3 = combat_lock_target_ws - global_position
			to_lock.y = 0.0
			if to_lock.length_squared() > 0.04:
				var lock_yaw: float = atan2(-to_lock.x, -to_lock.z)
				global_rotation.y = lerp_angle(global_rotation.y, lock_yaw, minf(1.0, 16.0 * delta))
				_prev_yaw = global_rotation.y
		elif not (is_melee_committed and grounded_now) and wish_mag > 0.06 and wish_dir.length_squared() > 0.001:
			# Canonical Princess forward is -Z, so atan2(-x, -z) aligns -global_basis.z with wish_dir
			var target_yaw: float = atan2(-wish_dir.x, -wish_dir.z)
			var new_yaw: float = lerp_angle(global_rotation.y, target_yaw, minf(1.0, turn_speed_rad_s * delta))
			var dyaw: float = angle_difference(_prev_yaw, new_yaw)
			if delta > 0.0001:
				turn_lean = clampf(-(dyaw / delta) * 0.035 * (planar_spd / maxf(1.0, sprint_speed_mps)), -0.22, 0.22)
			global_rotation.y = new_yaw
			_prev_yaw = new_yaw

	if anim_controller != null and is_instance_valid(anim_controller):
		anim_controller.is_mounted_mode = false
		anim_controller.planar_speed_mps = planar_spd
		anim_controller.walk_ref_speed_mps = walk_speed_mps
		anim_controller.run_ref_speed_mps = run_speed_mps
		anim_controller.sprint_ref_speed_mps = sprint_speed_mps
		anim_controller.is_sprinting = sprinting and not is_bow_aiming
		anim_controller.vertical_velocity_mps = velocity.y
		anim_controller.is_grounded = grounded_now
		anim_controller.turn_lean_rad = turn_lean
		if princess != null and is_instance_valid(princess):
			anim_controller.wide_gown_equipped = princess._has_wide_ballgown_equipped()

	if princess != null and is_instance_valid(princess):
		princess.set_forward_speed(planar_spd)
		var wm: Node = get_node_or_null("/root/WindManager")
		if wm != null and bool(wm.call("is_ambient_wind_active")):
			var w_ws: Vector3 = wm.call("sample_wind_velocity_mps", global_position) as Vector3
			princess.set_ambient_world_wind_mps(w_ws)
		else:
			princess.set_ambient_world_wind_mps(Vector3.ZERO)

	if _splash_cooldown > 0.0:
		_splash_cooldown -= delta
	if grounded_now and global_position.y <= _water_level_y + 0.16 and planar_spd > 0.8 and _splash_cooldown <= 0.0:
		_splash_cooldown = 0.28
		splash_ford_stepped.emit(global_position, planar_spd)

	_update_mount_proximity_sensor()
	# Bug 2B Fix: [E] mount interaction is dispatched centrally by RoyalProvingGrounds (0 same-frame dismount->remount races!).


func try_mount_nearest() -> bool:
	if not is_active_explorer or _nearest_mount_target == null or not is_instance_valid(_nearest_mount_target):
		return false
	if _nearest_mount_target.has_method("can_accept_rider") and not bool(_nearest_mount_target.call("can_accept_rider")):
		return false
	mounted_into_racer.emit(_nearest_mount_target)
	return true


func _update_mount_proximity_sensor() -> void:
	var best_node: Node3D = null
	var best_dist_sq: float = mount_interact_radius_m * mount_interact_radius_m
	for cand: Node3D in _mount_candidates:
		if cand == null or not is_instance_valid(cand) or not cand.is_inside_tree() or not cand.visible:
			continue
		if cand.has_method("can_accept_rider") and not bool(cand.call("can_accept_rider")):
			continue
		var eff_r: float = mount_interact_radius_m
		if cand.has_method("get_interact_radius_m"):
			eff_r = float(cand.call("get_interact_radius_m"))
		var d_sq: float = global_position.distance_squared_to(cand.global_position)
		if d_sq <= eff_r * eff_r and d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_node = cand

	_nearest_mount_target = best_node
	if _nearest_mount_target != _last_prompt_target:
		_last_prompt_target = _nearest_mount_target
		if _nearest_mount_target == null:
			mount_prompt_changed.emit(false, null, "", "")
		else:
			var disp: String = str(_nearest_mount_target.call("get_mount_display_name")) if _nearest_mount_target.has_method("get_mount_display_name") else _nearest_mount_target.name
			var sub: String = str(_nearest_mount_target.call("get_mount_subtitle")) if _nearest_mount_target.has_method("get_mount_subtitle") else "Ready to Ride"
			mount_prompt_changed.emit(true, _nearest_mount_target, disp, sub)


func _clear_mount_prompt() -> void:
	_nearest_mount_target = null
	if _last_prompt_target != null:
		_last_prompt_target = null
		mount_prompt_changed.emit(false, null, "", "")


func _attach_or_refresh_foot_modifier(p: PrincessCharacter) -> void:
	if p == null or p.appearance == null:
		return
	var skel: Skeleton3D = p.appearance.get_skeleton()
	if skel == null:
		return
	# Disable any legacy procedural sine-wave modifier if present
	for i: int in range(skel.get_child_count()):
		var ch: Node = skel.get_child(i)
		if ch is PrincessFootLocomotionModifier3D:
			(ch as PrincessFootLocomotionModifier3D).active = false
			(ch as PrincessFootLocomotionModifier3D).influence = 0.0
	anim_controller = p.ensure_animation_controller()
	if anim_controller != null:
		anim_controller.is_mounted_mode = false
		anim_controller.active = true
		anim_controller.influence = 1.0
		anim_controller.wide_gown_equipped = p._has_wide_ballgown_equipped()
		if p.aero != null:
			p.aero.is_jump_held = anim_controller.is_swing_frozen


func _ensure_collision_capsule() -> void:
	if _collider != null and is_instance_valid(_collider):
		return
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.64
	_collider = CollisionShape3D.new()
	_collider.name = "ExplorerCollisionCapsule"
	_collider.shape = cap
	_collider.position = Vector3(0.0, 0.82, 0.0)
	add_child(_collider)


func _ensure_visual_pivot() -> void:
	if _visual_pivot != null and is_instance_valid(_visual_pivot):
		return
	_visual_pivot = Node3D.new()
	_visual_pivot.name = "ExplorerVisualPivot"
	add_child(_visual_pivot)


func _ensure_clothed_riding_profile(in_prof: PrincessProfile) -> PrincessProfile:
	var prof: PrincessProfile = in_prof if in_prof != null else PrincessProfile.new()
	var sc_s: String = String(prof.hair_scalp_id).to_lower()
	var bk_s: String = String(prof.hair_back_id).to_lower()
	var needs_scalp_repair: bool = (not bk_s.is_empty() and not bk_s.contains("none") and (sc_s.is_empty() or sc_s.contains("bald") or sc_s.contains("none") or sc_s.contains("shaved")))
	# V12 Fix: Preserve EVERY user-selected outfit from the Princess Creator!
	# Only equip the starter Royal Equestrian Riding Habit if ALL primary garment slots are empty (brand-new profile).
	var has_any_custom_garment: bool = false
	for check_slot: String in ["INNER_TOP", "MID_TOP", "OUTER_COAT", "BOTTOM"]:
		var eq_id: StringName = prof.get_equipped_item(check_slot)
		if not eq_id.is_empty() and eq_id != &"none":
			has_any_custom_garment = true
			break
	if not needs_scalp_repair and has_any_custom_garment:
		return prof
	var clothed: PrincessProfile = PrincessProfile.from_dict(prof.to_dict())
	if needs_scalp_repair:
		clothed.hair_scalp_id = &"scalp_wavy"
		if String(clothed.hair_bangs_id).to_lower().contains("none") or String(clothed.hair_bangs_id).to_lower().contains("shaved") or String(clothed.hair_bangs_id).is_empty():
			clothed.hair_bangs_id = &"bangs_wavy"
	if has_any_custom_garment:
		return clothed
	# Equip purpose-built astride-certified Royal Equestrian Riding Habit (or base pieces in Standard mode!)
	var sm_std: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if sm_std != null and sm_std.has_method("is_standard_mode") and bool(sm_std.call("is_standard_mode")):
		CharacterRoster.apply_standard_starter_outfit(clothed)
		return clothed
	var riding_habit: Array[Array] = [
		["INNER_TOP", &"inner_01a_royal_jabot_poet"],
		["MID_TOP", &"mid_01a_royal_brocade_corset"],
		["OUTER_COAT", &"outer_03b_cropped_matador_bolero"],
		["BOTTOM", &"bottom_02b_boxpleat_laced_skort"],
		["LEGWEAR", &"leg_01b_twinbow_thigh_highs"],
		["SHOES", &"shoe_01a_courser_buckled_boots"],
		["CROWN", &"crown_04a_mini_tilted_coronet"],
	]
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	for pair: Array in riding_habit:
		var slot_k: String = String(pair[0])
		var item_id: StringName = pair[1] as StringName
		if wdb == null or not wdb.has_method("get_garment") or wdb.call("get_garment", item_id) != null:
			clothed.set_equipped_item(slot_k, item_id)
	return clothed
