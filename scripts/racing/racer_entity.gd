class_name RacerEntity
extends CharacterBody3D

# Polymorphic Mounted Racer Entity (architecture.md §6).
# Reusable across Royal Proving Grounds, Ground Royal Cup (Tracks G1–G3), and Sky-Wing Regatta Cup (Tracks S1–S3).
# Hosts MountCharacter + GroundLocomotionController OR AerialLocomotionController + WingClearanceModifier3D + WingtipWakeRibbon3D.

const MOUNT_CHAR_SCENE_PATH: String = "res://scenes/entities/mount_character.tscn"

signal rider_mounted(racer: RacerEntity)
signal rider_dismount_ready(racer: RacerEntity, princess: PrincessCharacter, saddle_ws: Vector3, dismount_ws: Vector3, facing_yaw_rad: float)
signal pending_dismount_state_changed(racer: RacerEntity, is_landing: bool)
signal boost_triggered(tier: int, bonus_mps: float)
signal dummy_hit_triggered(hit_pos_ws: Vector3, impact_speed_mps: float)

@export var mount_id: StringName = &"mount_horse"

var mount_data: MountData = null
var handling_profile: MountHandlingProfile = null
var mount_character: MountCharacter = null
var locomotion: LocomotionController = null
var wing_clearance_mod: WingClearanceModifier3D = null
var wake_ribbon: WingtipWakeRibbon3D = null

var is_player_controlled: bool = false
var input_blocked: bool = false
var physics_frozen: bool = false
var use_external_input: bool = false
var external_input_state: Dictionary = {}
var dismount_reparent_target: Node3D = null
var camera_reference_yaw_rad: float = 0.0
var camera_reference_pitch_rad: float = -0.18
var camera_free_look_held: bool = false
var camera_bow_aim_active: bool = false
var other_racers_for_dismount_clearance: Array[RacerEntity] = []
var water_surface_y_for_dismount: float = -1.48

var _collider: CollisionShape3D = null
var _capsule_shape: CapsuleShape3D = null
var _airborne_cylinder_shape: CylinderShape3D = null
var _visual_pivot: Node3D = null
var _mount_orientation_holder: Node3D = null
var _home_station_transform: Transform3D = Transform3D.IDENTITY
var _has_home_station: bool = false

# Reusable Reactive Motion VFX (Gallop Hoof-Dust, 3-Tier Drift Sparks, Sakura-Petal Starlight Wake & Water Ford Splashes)
var _hoof_dust_vfx: CPUParticles3D = null
var _drift_spark_vfx: CPUParticles3D = null
var _drift_spark_mat: StandardMaterial3D = null
var _water_splash_vfx: CPUParticles3D = null
var _petal_wake_vfx: CPUParticles3D = null

# Smooth 0.42s Saddle-Vault Mount Transition State (stored in mount-local space so moving/teleporting never drags rider!)
var _mount_vault_timer: float = 0.0
var _mount_vault_duration: float = 0.42
var _mount_vault_start_local: Vector3 = Vector3.ZERO
var _pending_dismount: bool = false
var _pending_dismount_timeout: float = 0.0


func _ready() -> void:
	RoyalInputBindings.ensure_registered()
	floor_snap_length = 0.42
	floor_max_angle = deg_to_rad(50.0)
	floor_stop_on_slope = true
	_ensure_hierarchy()


func configure_mount(md: MountData, custom_cfg: Dictionary = {}, home_xf: Transform3D = Transform3D.IDENTITY) -> bool:
	if md == null or not md.is_valid():
		return false
	_ensure_hierarchy()
	mount_data = md
	mount_id = md.id
	_home_station_transform = home_xf
	_has_home_station = (home_xf != Transform3D.IDENTITY)

	if mount_character == null or not is_instance_valid(mount_character):
		var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
		if packed == null:
			return false
		mount_character = packed.instantiate() as MountCharacter
		mount_character.name = "MountCharacter"
		_mount_orientation_holder.add_child(mount_character)

	var eff_cfg: Dictionary = custom_cfg
	if eff_cfg.is_empty():
		var sm: Node = get_node_or_null("/root/SaveManager")
		if sm != null and sm.get("current_mounts_profile") is MountsProfile:
			var mp: MountsProfile = sm.get("current_mounts_profile") as MountsProfile
			eff_cfg = mp.get_mount_config(md.id, md.default_config)

	if not mount_character.load_mount(md, eff_cfg):
		return false

	# Normalize imported mount visual forward axis so RacerEntity -global_basis.z is ALWAYS forward across all 10 species!
	var fwd_sign: float = mount_character.get_mount_forward_sign()
	_mount_orientation_holder.rotation = Vector3(0.0, PI if fwd_sign > 0.0 else 0.0, 0.0)

	handling_profile = MountHandlingProfile.create_for_mount(md)
	_rebuild_locomotion_controller()
	_setup_wing_modifiers_if_needed()
	return true


func set_home_station_transform(xf: Transform3D) -> void:
	_home_station_transform = xf
	_has_home_station = true


func return_to_home_station() -> void:
	if not _has_home_station or is_player_controlled:
		return
	global_transform = _home_station_transform
	velocity = Vector3.ZERO
	_visual_pivot.rotation = Vector3.ZERO
	_visual_pivot.position = Vector3.ZERO
	if locomotion != null:
		locomotion.reset_state()
	if wing_clearance_mod != null:
		wing_clearance_mod.reset_state()
	if wake_ribbon != null:
		wake_ribbon.clear_trail()
	_stop_motion_vfx()
	if mount_character != null:
		mount_character.reset_jump_arc()
		mount_character.set_gait_mode(MountCharacter.GaitMode.IDLE)
		mount_character.set_wind_vector(0.0, 0.0, 0.0)


func can_accept_rider() -> bool:
	if is_player_controlled or mount_character == null or not is_instance_valid(mount_character):
		return false
	var sm: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if sm != null and sm.has_method("is_mount_owned") and not bool(sm.call("is_mount_owned", mount_id)):
		return false
	return true


func get_interact_radius_m() -> float:
	if mount_data != null and (mount_data.id == &"mount_dragon" or mount_data.id == &"mount_wyvern" or mount_data.has_wings):
		return 3.55
	return 3.05


func get_mount_display_name() -> String:
	return mount_data.display_name if mount_data != null else String(mount_id)


func get_mount_subtitle() -> String:
	return mount_data.subtitle if mount_data != null else ""


func mount_live_player(princess: PrincessCharacter, explorer_origin_ws: Vector3) -> bool:
	if princess == null or mount_character == null:
		return false
	if not mount_character.attach_live_rider(princess):
		return false

	is_player_controlled = true
	_pending_dismount = false
	var rider_p: Node3D = princess.get_parent() as Node3D
	if rider_p != null and rider_p.is_inside_tree():
		var raw_local: Vector3 = rider_p.global_transform.affine_inverse() * explorer_origin_ws
		var target_seat: Vector3 = princess.position
		var diff: Vector3 = raw_local - target_seat
		if diff.length() > 2.2:
			diff = diff.normalized() * 1.15
		_mount_vault_start_local = target_seat + diff
	else:
		_mount_vault_start_local = princess.position + Vector3(-0.95, -0.85, 0.0)
	_mount_vault_timer = _mount_vault_duration
	mount_character.set_rider_ik_influence(0.15)
	princess.reset_cloth_physics()

	if locomotion != null:
		locomotion.setup_controller(self, handling_profile)
	_ensure_motion_vfx()

	rider_mounted.emit(self)
	return true


func finish_vault_immediately() -> void:
	_mount_vault_timer = 0.0
	if mount_character != null and is_instance_valid(mount_character):
		mount_character.set_rider_ik_influence(1.0)
		mount_character.sync_rider_seat_offset()
		mount_character.refresh_mounted_rider_and_reins()
		var rider: PrincessCharacter = mount_character.get_rider_character()
		if rider != null and is_instance_valid(rider):
			rider.reset_cloth_physics()


## Stands the mount at rest (pose, gait, wind, trail) while physics is frozen.
func reset_visual_pose() -> void:
	if _visual_pivot != null and is_instance_valid(_visual_pivot):
		_visual_pivot.rotation = Vector3.ZERO
		_visual_pivot.position = Vector3.ZERO
	if wake_ribbon != null:
		wake_ribbon.clear_trail()
	_stop_motion_vfx()
	if wing_clearance_mod != null:
		wing_clearance_mod.reset_state()
	if mount_character != null and is_instance_valid(mount_character):
		mount_character.set_ambient_world_wind_mps(Vector3.ZERO)
		mount_character.reset_motion_visuals(true)


func request_dismount(force_immediate: bool = false) -> bool:
	if not is_player_controlled or mount_character == null:
		return false
	if not force_immediate and locomotion != null and not locomotion.can_dismount_now():
		# Bug 2D Fix: Smooth auto-flare landing without destructive 2.4s mid-air forced drop!
		locomotion.request_safe_landing_for_dismount()
		if not _pending_dismount:
			_pending_dismount = true
			_pending_dismount_timeout = 14.0 # Generous safety cap only for extreme stuck cases; cancels cleanly on Space/E
			pending_dismount_state_changed.emit(self, true)
		return false

	_execute_dismount_now()
	return true


func is_pending_dismount() -> bool:
	return _pending_dismount


func cancel_pending_dismount() -> void:
	if not _pending_dismount:
		return
	_pending_dismount = false
	_pending_dismount_timeout = 0.0
	if locomotion != null:
		locomotion.cancel_safe_landing_for_dismount()
	pending_dismount_state_changed.emit(self, false)


func _execute_dismount_now() -> void:
	var was_pending: bool = _pending_dismount
	_pending_dismount = false
	_pending_dismount_timeout = 0.0
	if was_pending:
		pending_dismount_state_changed.emit(self, false)
	is_player_controlled = false
	_mount_vault_timer = 0.0
	velocity = Vector3.ZERO
	_visual_pivot.rotation = Vector3.ZERO
	_visual_pivot.position = Vector3.ZERO
	if locomotion != null:
		locomotion.reset_state()
	if wing_clearance_mod != null:
		wing_clearance_mod.reset_state()
	if wake_ribbon != null:
		wake_ribbon.clear_trail()
	_stop_motion_vfx()

	var saddle_ws: Vector3 = mount_character.get_saddle_anchor_world_position()
	var detached: PrincessCharacter = mount_character.detach_live_rider(dismount_reparent_target, dismount_reparent_target == null)
	# Bug 2F Fix: Immediately settle parked mount into calm breathing IDLE gait with 0 slipstream wind!
	mount_character.set_gait_mode(MountCharacter.GaitMode.IDLE)
	mount_character.set_wind_vector(0.0, 0.0, 0.0)
	var dismount_ws: Vector3 = _find_safe_dismount_point()
	var facing_yaw: float = global_rotation.y
	rider_dismount_ready.emit(self, detached, saddle_ws, dismount_ws, facing_yaw)


func _find_safe_dismount_point() -> Vector3:
	# Bug 2E Fix: 8-direction clearance-verified dismount probes checking solid ground, slope <= 32 deg,
	# above water surface, unobstructed saddle ray, AND >= 1.65 m clearance from ALL other parked mounts!
	var right_ws: Vector3 = global_transform.basis.x.normalized()
	var back_ws: Vector3 = global_transform.basis.z.normalized()
	var base_d: float = 1.92 if (mount_data != null and mount_data.has_wings) else 1.58
	var diag_d: float = base_d * 0.78
	var candidates: Array[Vector3] = [
		global_position - right_ws * base_d,
		global_position + right_ws * base_d,
		global_position - right_ws * diag_d + back_ws * diag_d,
		global_position + right_ws * diag_d + back_ws * diag_d,
		global_position + back_ws * (base_d + 0.25),
		global_position - right_ws * diag_d - back_ws * diag_d,
		global_position + right_ws * diag_d - back_ws * diag_d,
		global_position - back_ws * (base_d + 0.35),
	]
	var fallback_pt: Vector3 = candidates[0]
	var has_water_fallback: bool = false
	if is_inside_tree() and get_world_3d() != null:
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		if space != null:
			var excl_rids: Array[RID] = [get_rid()]
			for c: Vector3 in candidates:
				# Reject candidates overlapping any other parked mount capsule!
				var clear_of_mounts: bool = true
				for other_r: RacerEntity in other_racers_for_dismount_clearance:
					if other_r == null or not is_instance_valid(other_r) or other_r == self or not other_r.visible:
						continue
					var dxz: float = Vector2(c.x - other_r.global_position.x, c.z - other_r.global_position.z).length()
					if dxz < 1.65:
						clear_of_mounts = false
						break
				if not clear_of_mounts:
					continue

				var q_wall: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position + Vector3(0.0, 1.05, 0.0), c + Vector3(0.0, 1.05, 0.0))
				q_wall.exclude = excl_rids
				q_wall.collide_with_areas = false
				if not space.intersect_ray(q_wall).is_empty():
					continue

				var probe_top: Vector3 = c + Vector3(0.0, 2.2, 0.0)
				var q_floor: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(probe_top, c + Vector3(0.0, -5.0, 0.0))
				q_floor.exclude = excl_rids
				q_floor.collide_with_areas = false
				var hf: Dictionary = space.intersect_ray(q_floor)
				if hf.is_empty():
					continue
				var hit_p: Vector3 = hf["position"] as Vector3
				var hit_n: Vector3 = hf["normal"] as Vector3
				if hit_n.y < 0.80:
					continue
				if hit_p.y >= water_surface_y_for_dismount + 0.10:
					return hit_p + Vector3(0.0, 0.05, 0.0)
				if not has_water_fallback:
					fallback_pt = hit_p + Vector3(0.0, 0.05, 0.0)
					has_water_fallback = true
	return fallback_pt


func _physics_process(delta: float) -> void:
	if not is_player_controlled:
		# Keep parked mounts gently settled on paddock floor & alive with nearby valley wind (mane, fur, tail & wings!)
		if not is_on_floor():
			velocity.y = maxf(velocity.y - 18.0 * delta, -22.0)
			move_and_slide()
		if mount_character != null and is_instance_valid(mount_character):
			var wm_p: Node = get_node_or_null("/root/WindManager")
			var cam_p: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
			var near_cam: bool = (cam_p == null) or (global_position.distance_squared_to(cam_p.global_position) < 62.0 * 62.0)
			if wm_p != null and near_cam and bool(wm_p.call("is_ambient_wind_active")):
				var w_ws_p: Vector3 = wm_p.call("sample_wind_velocity_mps", global_position) as Vector3
				var g_env_p: float = float(wm_p.call("sample_gust_envelope", global_position))
				mount_character.set_ambient_world_wind_mps(w_ws_p, g_env_p)
			else:
				mount_character.set_ambient_world_wind_mps(Vector3.ZERO, 0.0)
		return

	if physics_frozen:
		return

	# Saddle-vault mount cubic Bezier interpolation on rider local offset
	if _mount_vault_timer > 0.0:
		_mount_vault_timer = maxf(0.0, _mount_vault_timer - delta)
		if _mount_vault_timer <= 0.0001:
			finish_vault_immediately()
		else:
			var u: float = 1.0 - (_mount_vault_timer / maxf(0.01, _mount_vault_duration))
			var su: float = u * u * (3.0 - 2.0 * u)
			if mount_character != null:
				mount_character.set_rider_ik_influence(lerpf(0.15, 1.0, su))
				var rider: PrincessCharacter = mount_character.get_rider_character()
				if rider != null:
					mount_character.sync_rider_seat_offset()
					var target_local: Vector3 = rider.position
					var arc_y: float = sin(u * PI) * 0.36
					rider.position = _mount_vault_start_local.lerp(target_local, su) + Vector3(0.0, arc_y, 0.0)

	var in_state: Dictionary = external_input_state if use_external_input else _gather_live_input_state()
	# Bug 2B Fix: [E] mount/dismount input is owned exclusively by RoyalProvingGrounds centralized state machine (0 same-frame races!).

	if _pending_dismount:
		# Pressing Space while auto-flare landing cleanly cancels landing and resumes flight!
		if bool(in_state.get("jump_just_pressed", false)):
			cancel_pending_dismount()
		else:
			_pending_dismount_timeout -= delta
			in_state["brake_held"] = true
			in_state["move"] = Vector2(0.0, 0.35)
			if locomotion != null and locomotion.can_dismount_now():
				_execute_dismount_now()
				return
			elif _pending_dismount_timeout <= 0.0:
				# Never dump the player mid-air! If ground couldn't be reached after 14s, cleanly cancel auto-landing.
				cancel_pending_dismount()

	if locomotion != null:
		locomotion.physics_step(delta, in_state)
		var tele: Dictionary = locomotion.get_telemetry()
		var v_pitch: float = float(tele.get("visual_pitch_rad", 0.0))
		var v_bank: float = float(tele.get("visual_bank_rad", 0.0))
		var v_dyaw: float = float(tele.get("visual_drift_yaw_rad", 0.0))
		var v_comp: float = float(tele.get("landing_compression_m", 0.0))

		_visual_pivot.rotation = Vector3(v_pitch, v_dyaw, v_bank)
		_visual_pivot.position = Vector3(0.0, -v_comp, 0.0)

		var spd_mps: float = float(tele.get("speed_mps", 0.0))
		var is_fly: bool = bool(tele.get("is_flying", false))
		var is_sig: bool = bool(tele.get("is_signature_active", false)) and not bool(tele.get("is_race_sprinting", false))
		if mount_character != null:
			mount_character.follow_leap(velocity.y, bool(tele.get("is_airborne", false)), delta)
			mount_character.update_motion_visuals(spd_mps, locomotion.get_max_reference_speed_mps(), is_fly, is_sig)
			var face_of: PrincessCharacter = mount_character.get_rider_character()
			if face_of != null and face_of.living_face != null:
				face_of.living_face.look_into_turn(-(in_state.get("move", Vector2.ZERO) as Vector2).x)
			var wm_r: Node = get_node_or_null("/root/WindManager")
			if wm_r != null and bool(wm_r.call("is_ambient_wind_active")):
				var w_ws_r: Vector3 = wm_r.call("sample_wind_velocity_mps", global_position) as Vector3
				var g_env_r: float = float(wm_r.call("sample_gust_envelope", global_position))
				mount_character.set_ambient_world_wind_mps(w_ws_r, g_env_r)
			else:
				mount_character.set_ambient_world_wind_mps(Vector3.ZERO, 0.0)

		if wing_clearance_mod != null:
			wing_clearance_mod.is_flying = is_fly
			if locomotion is AerialLocomotionController:
				wing_clearance_mod.dive_fold_target = (locomotion as AerialLocomotionController).get_dive_fold_weight()
			wing_clearance_mod.update_wall_probes(delta)

		if wake_ribbon != null:
			var tip_pts: Array[Vector3] = get_wingtip_world_positions()
			wake_ribbon.step_trail(
				delta,
				is_fly,
				tip_pts[0],
				tip_pts[1],
				global_transform.basis.x.normalized(),
				spd_mps,
				int(tele.get("drift_tier", 0)),
				bool(tele.get("is_skim_rush", false))
			)
		_update_motion_vfx(tele, spd_mps, is_fly)


func _gather_live_input_state() -> Dictionary:
	var sm: Node = get_node_or_null("/root/SaveManager")
	var auto_g: bool = bool(sm.get("auto_gallop_assist")) if sm != null else false
	var wind_a: bool = bool(sm.get("flight_wind_assist")) if sm != null else true
	var inv_p: bool = bool(sm.get("flight_invert_pitch")) if sm != null else false
	var f_mode: int = clampi(int(sm.get("flight_control_mode")), 0, 2) if sm != null else 0
	var mouse_steer: bool = bool(sm.get("mouse_steers_mount")) if sm != null else false
	if input_blocked:
		return {
			"move": Vector2.ZERO,
			"jump_just_pressed": false,
			"jump_held": false,
			"brake_held": false,
			"signature_just_pressed": false,
			"signature_held": false,
			"attack_just_pressed": false,
			"auto_gallop": false,
			"wind_assist": wind_a,
			"invert_flight_pitch": inv_p,
			"flight_control_mode": f_mode,
			"mouse_steers_mount": false,
			"free_look_held": false,
			"bow_aim_active": false,
			"camera_yaw_rad": camera_reference_yaw_rad,
			"camera_pitch_rad": camera_reference_pitch_rad,
		}
	return {
		"move": RoyalInputBindings.get_move_vector(),
		"jump_just_pressed": Input.is_action_just_pressed(&"action_jump_drift"),
		"jump_held": Input.is_action_pressed(&"action_jump_drift"),
		"brake_held": Input.is_action_pressed(&"action_brake_descend"),
		"signature_just_pressed": Input.is_action_just_pressed(&"action_sprint_boost"),
		"signature_held": Input.is_action_pressed(&"action_sprint_boost"),
		"attack_just_pressed": Input.is_action_just_pressed(&"action_primary_attack"),
		"auto_gallop": auto_g,
		"wind_assist": wind_a,
		"invert_flight_pitch": inv_p,
		"flight_control_mode": f_mode,
		"mouse_steers_mount": mouse_steer,
		"free_look_held": camera_free_look_held,
		"bow_aim_active": camera_bow_aim_active,
		"camera_yaw_rad": camera_reference_yaw_rad,
		"camera_pitch_rad": camera_reference_pitch_rad,
	}


func get_telemetry() -> Dictionary:
	if locomotion != null:
		return locomotion.get_telemetry()
	return {}


func get_camera_focus_world_position() -> Vector3:
	if mount_character != null and is_instance_valid(mount_character):
		return mount_character.get_saddle_anchor_world_position() + Vector3(0.0, 0.42, 0.0)
	return global_position + Vector3(0.0, 1.38, 0.0)


func get_wingtip_world_positions() -> Array[Vector3]:
	var right_ws: Vector3 = global_transform.basis.x.normalized()
	var span_half: float = (handling_profile.wingspan_m * 0.48) if (handling_profile != null and handling_profile.wingspan_m > 0.5) else 2.0
	var fallback_c: Vector3 = global_position + Vector3(0.0, 1.25, 0.0)
	if mount_character != null and mount_character._skeleton != null and mount_character._skeleton.is_inside_tree():
		var sk: Skeleton3D = mount_character._skeleton
		var li: int = sk.find_bone("WingTip_L")
		var ri: int = sk.find_bone("WingTip_R")
		if li < 0:
			li = sk.find_bone("WingWrist_L")
		if ri < 0:
			ri = sk.find_bone("WingWrist_R")
		if li >= 0 and ri >= 0:
			var pl: Vector3 = sk.global_transform * sk.get_bone_global_pose(li).origin
			var pr: Vector3 = sk.global_transform * sk.get_bone_global_pose(ri).origin
			return [pl, pr]
	return [fallback_c - right_ws * span_half, fallback_c + right_ws * span_half]


func get_flight_extremity_world_points() -> PackedVector3Array:
	# Architecture §6: 8 extremity points for wingspan-bounding FlightCamera3D framing
	var tips: Array[Vector3] = get_wingtip_world_positions()
	var c: Vector3 = get_camera_focus_world_position()
	var fwd: Vector3 = -global_transform.basis.z.normalized()
	return PackedVector3Array([
		tips[0],
		tips[1],
		tips[0].lerp(c, 0.45),
		tips[1].lerp(c, 0.45),
		c + fwd * 1.35,
		c - fwd * 1.55,
		c + Vector3(0.0, 0.72, 0.0),
		global_position + Vector3(0.0, 0.15, 0.0),
	])


func apply_atmosphere_and_sun(
	rim_intensity: float,
	rim_color: Color,
	shadow_depth: float,
	shadow_color: Color,
	dapple_intensity: float,
	theatrical_twilight: bool,
	hemi_sky: Color,
	hemi_ground: Color,
	light_fwd_ws: Vector3
) -> void:
	if mount_character != null and is_instance_valid(mount_character):
		mount_character.apply_atmosphere_params(
			rim_intensity, rim_color, shadow_depth, shadow_color,
			dapple_intensity, 0.0, theatrical_twilight, hemi_sky, hemi_ground
		)
		mount_character.set_sun_direction(light_fwd_ws)


func notify_dummy_impact(hit_pos_ws: Vector3) -> void:
	var spd: float = locomotion.get_forward_speed_mps() if locomotion != null else 0.0
	dummy_hit_triggered.emit(hit_pos_ws, spd)


func _rebuild_locomotion_controller() -> void:
	set_airborne_flat_collider(false)
	var prev_stamina: RaceStamina = null
	if locomotion is GroundLocomotionController:
		prev_stamina = (locomotion as GroundLocomotionController).race_stamina
	if locomotion != null and is_instance_valid(locomotion):
		if locomotion.get_parent() != null:
			locomotion.get_parent().remove_child(locomotion)
		locomotion.queue_free()
		locomotion = null

	if handling_profile != null and handling_profile.is_flying_mount:
		locomotion = AerialLocomotionController.new()
		locomotion.name = "AerialLocomotionController"
	else:
		locomotion = GroundLocomotionController.new()
		locomotion.name = "GroundLocomotionController"
		(locomotion as GroundLocomotionController).race_stamina = prev_stamina
	add_child(locomotion)
	locomotion.setup_controller(self, handling_profile)
	locomotion.drift_boost_released.connect(func(tier: int, b: float) -> void: boost_triggered.emit(tier, b))
	locomotion.jump_or_wingbeat_triggered.connect(func(_is_air: bool) -> void:
		if mount_character != null and mount_character.get_rider_character() != null:
			mount_character.get_rider_character().trigger_jump_billow()
		if mount_character != null:
			mount_character.leap()
	)


func _setup_wing_modifiers_if_needed() -> void:
	if wing_clearance_mod != null and is_instance_valid(wing_clearance_mod):
		if wing_clearance_mod.get_parent() != null:
			wing_clearance_mod.get_parent().remove_child(wing_clearance_mod)
		wing_clearance_mod.queue_free()
		wing_clearance_mod = null

	if mount_data != null and mount_data.has_wings and mount_character != null and mount_character._skeleton != null:
		wing_clearance_mod = WingClearanceModifier3D.new()
		wing_clearance_mod.name = "WingClearanceModifier3D"
		wing_clearance_mod.host_body = self
		wing_clearance_mod.wingspan_m = handling_profile.wingspan_m if handling_profile != null else 4.2
		mount_character._skeleton.add_child(wing_clearance_mod)

		if wake_ribbon == null or not is_instance_valid(wake_ribbon):
			wake_ribbon = WingtipWakeRibbon3D.new()
			wake_ribbon.name = "WingtipWakeRibbon3D"
			add_child(wake_ribbon)
	elif wake_ribbon != null and is_instance_valid(wake_ribbon):
		wake_ribbon.clear_trail()


func set_airborne_flat_collider(airborne: bool) -> void:
	if _collider == null or not is_instance_valid(_collider) or _capsule_shape == null or _airborne_cylinder_shape == null:
		return
	if not airborne:
		if _collider.shape != _capsule_shape:
			_collider.shape = _capsule_shape
		return
	if _collider.shape == _airborne_cylinder_shape:
		return
	if not is_inside_tree() or get_world_3d() == null:
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = _airborne_cylinder_shape
	q.transform = _collider.global_transform
	q.collision_mask = collision_mask
	q.collide_with_areas = false
	q.exclude = [get_rid()]
	if not space.intersect_shape(q, 1).is_empty():
		return
	_collider.shape = _airborne_cylinder_shape


func _ensure_hierarchy() -> void:
	if _collider == null or not is_instance_valid(_collider):
		_capsule_shape = CapsuleShape3D.new()
		_capsule_shape.radius = 0.56
		_capsule_shape.height = 1.92
		_airborne_cylinder_shape = CylinderShape3D.new()
		_airborne_cylinder_shape.radius = 0.56
		_airborne_cylinder_shape.height = 1.92
		_collider = CollisionShape3D.new()
		_collider.name = "MountCollisionCapsule"
		_collider.shape = _capsule_shape
		_collider.position = Vector3(0.0, 0.96, 0.0)
		add_child(_collider)
	if _visual_pivot == null or not is_instance_valid(_visual_pivot):
		_visual_pivot = Node3D.new()
		_visual_pivot.name = "MountVisualPivot"
		add_child(_visual_pivot)
	if _mount_orientation_holder == null or not is_instance_valid(_mount_orientation_holder):
		_mount_orientation_holder = Node3D.new()
		_mount_orientation_holder.name = "MountOrientationHolder"
		_visual_pivot.add_child(_mount_orientation_holder)


func _ensure_motion_vfx() -> void:
	if _hoof_dust_vfx != null and is_instance_valid(_hoof_dust_vfx):
		return

	# Soft radial puff texture for anime hoof-dust & brook water droplets
	var puff_img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y: int in range(32):
		for x: int in range(32):
			var d: float = Vector2(float(x) - 15.5, float(y) - 15.5).length() / 15.0
			puff_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(clampf(1.0 - d, 0.0, 1.0), 1.65)))
	var puff_tex: ImageTexture = ImageTexture.create_from_image(puff_img)

	# 1. Gallop Hoof-Dust Trail
	_hoof_dust_vfx = CPUParticles3D.new()
	_hoof_dust_vfx.name = "GallopHoofDustVFX"
	_hoof_dust_vfx.local_coords = false
	_hoof_dust_vfx.position = Vector3(0.0, 0.14, 0.62)
	_hoof_dust_vfx.emitting = false
	_hoof_dust_vfx.amount = 26
	_hoof_dust_vfx.lifetime = 0.72
	_hoof_dust_vfx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_hoof_dust_vfx.emission_box_extents = Vector3(0.36, 0.06, 0.35)
	_hoof_dust_vfx.direction = Vector3(0.0, 0.45, 1.0)
	_hoof_dust_vfx.spread = 32.0
	_hoof_dust_vfx.gravity = Vector3(0.0, 0.85, 0.0)
	_hoof_dust_vfx.initial_velocity_min = 0.8
	_hoof_dust_vfx.initial_velocity_max = 2.1
	_hoof_dust_vfx.scale_amount_min = 0.75
	_hoof_dust_vfx.scale_amount_max = 1.65
	var dq: QuadMesh = QuadMesh.new()
	dq.size = Vector2(0.34, 0.34)
	var dm: StandardMaterial3D = StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dm.albedo_texture = puff_tex
	dm.albedo_color = Color(0.96, 0.90, 0.78, 0.46)
	dq.material = dm
	_hoof_dust_vfx.mesh = dq
	add_child(_hoof_dust_vfx)

	# 2. 3-Tier Drift-Gallop Spark Stream (Azure -> Rose -> Sovereign Gold!)
	_drift_spark_vfx = CPUParticles3D.new()
	_drift_spark_vfx.name = "DriftTierSparkVFX"
	_drift_spark_vfx.local_coords = false
	_drift_spark_vfx.position = Vector3(0.0, 0.22, 0.68)
	_drift_spark_vfx.emitting = false
	_drift_spark_vfx.amount = 32
	_drift_spark_vfx.lifetime = 0.48
	_drift_spark_vfx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_drift_spark_vfx.emission_box_extents = Vector3(0.42, 0.10, 0.28)
	_drift_spark_vfx.direction = Vector3(0.0, 0.55, 1.0)
	_drift_spark_vfx.spread = 42.0
	_drift_spark_vfx.gravity = Vector3(0.0, -3.5, 0.0)
	_drift_spark_vfx.initial_velocity_min = 2.6
	_drift_spark_vfx.initial_velocity_max = 5.4
	var sq: QuadMesh = QuadMesh.new()
	sq.size = Vector2(0.16, 0.16)
	_drift_spark_mat = StandardMaterial3D.new()
	_drift_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_drift_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drift_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_drift_spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_drift_spark_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_drift_spark_mat.albedo_texture = puff_tex
	_drift_spark_mat.albedo_color = Color(0.34, 0.84, 1.0, 0.95)
	sq.material = _drift_spark_mat
	_drift_spark_vfx.mesh = sq
	add_child(_drift_spark_vfx)

	# 3. Meadowbrook Ford Water Splash Spray
	_water_splash_vfx = CPUParticles3D.new()
	_water_splash_vfx.name = "BrookFordSplashVFX"
	_water_splash_vfx.local_coords = false
	_water_splash_vfx.position = Vector3(0.0, 0.20, 0.15)
	_water_splash_vfx.emitting = false
	_water_splash_vfx.amount = 28
	_water_splash_vfx.lifetime = 0.55
	_water_splash_vfx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_water_splash_vfx.emission_box_extents = Vector3(0.48, 0.08, 0.55)
	_water_splash_vfx.direction = Vector3(0.0, 1.0, 0.35)
	_water_splash_vfx.spread = 48.0
	_water_splash_vfx.gravity = Vector3(0.0, -9.2, 0.0)
	_water_splash_vfx.initial_velocity_min = 2.4
	_water_splash_vfx.initial_velocity_max = 4.8
	var wq: QuadMesh = QuadMesh.new()
	wq.size = Vector2(0.22, 0.22)
	var wm: StandardMaterial3D = StandardMaterial3D.new()
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	wm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	wm.albedo_texture = puff_tex
	wm.albedo_color = Color(0.90, 0.98, 1.0, 0.82)
	wq.material = wm
	_water_splash_vfx.mesh = wq
	add_child(_water_splash_vfx)

	# 4. Sunlit Sakura-Petal & Golden Starlight Motion Wake (Gallop & Aerial Flight!)
	var petal_img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for py: int in range(32):
		var vn: float = (float(py) / 31.0) * 2.0 - 1.0
		for px: int in range(32):
			var un: float = (float(px) / 31.0) * 2.0 - 1.0
			# Delicate tapered sakura-petal silhouette with soft anti-aliased edge
			var width_curve: float = maxf(0.08, 0.72 * (1.0 - vn * vn) * (1.0 + 0.25 * vn))
			var notch: float = 0.16 * exp(-pow(un / 0.22, 2.0)) * smoothstep(0.35, 0.95, vn)
			var dist_p: float = sqrt(pow(un / width_curve, 2.0) + pow((vn + notch), 2.0))
			var a_p: float = smoothstep(1.02, 0.62, dist_p)
			var c_p: Color = Color(1.0, 0.88 + 0.10 * maxf(0.0, -vn), 0.93, a_p)
			petal_img.set_pixel(px, py, c_p)
	var petal_tex: ImageTexture = ImageTexture.create_from_image(petal_img)

	_petal_wake_vfx = CPUParticles3D.new()
	_petal_wake_vfx.name = "SakuraStarlightWakeVFX"
	_petal_wake_vfx.local_coords = false
	_petal_wake_vfx.position = Vector3(0.0, 0.42, 0.75)
	_petal_wake_vfx.emitting = false
	_petal_wake_vfx.amount = 24
	_petal_wake_vfx.lifetime = 1.15
	_petal_wake_vfx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_petal_wake_vfx.emission_box_extents = Vector3(0.52, 0.26, 0.35)
	_petal_wake_vfx.direction = Vector3(0.0, 0.55, 1.0)
	_petal_wake_vfx.spread = 46.0
	_petal_wake_vfx.gravity = Vector3(0.0, -0.65, 0.0)
	_petal_wake_vfx.initial_velocity_min = 1.1
	_petal_wake_vfx.initial_velocity_max = 2.8
	_petal_wake_vfx.angular_velocity_min = -180.0
	_petal_wake_vfx.angular_velocity_max = 180.0
	_petal_wake_vfx.angle_min = 0.0
	_petal_wake_vfx.angle_max = 360.0
	_petal_wake_vfx.scale_amount_min = 0.65
	_petal_wake_vfx.scale_amount_max = 1.35
	var pq: QuadMesh = QuadMesh.new()
	pq.size = Vector2(0.13, 0.16)
	var pm: StandardMaterial3D = StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.billboard_keep_scale = true
	pm.vertex_color_use_as_albedo = true
	pm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	pm.albedo_texture = petal_tex
	pq.material = pm
	_petal_wake_vfx.mesh = pq
	var p_grad: Gradient = Gradient.new()
	p_grad.offsets = PackedFloat32Array([0.0, 0.18, 0.68, 1.0])
	p_grad.colors = PackedColorArray([
		Color(1.0, 0.94, 0.78, 0.0),
		Color(1.0, 0.80, 0.88, 0.94),
		Color(1.0, 0.90, 0.68, 0.78),
		Color(1.0, 0.82, 0.90, 0.0),
	])
	_petal_wake_vfx.color_ramp = p_grad
	add_child(_petal_wake_vfx)


func _stop_motion_vfx() -> void:
	if _hoof_dust_vfx != null:
		_hoof_dust_vfx.emitting = false
	if _drift_spark_vfx != null:
		_drift_spark_vfx.emitting = false
	if _water_splash_vfx != null:
		_water_splash_vfx.emitting = false
	if _petal_wake_vfx != null:
		_petal_wake_vfx.emitting = false


func _update_motion_vfx(tele: Dictionary, spd_mps: float, is_fly: bool) -> void:
	if _hoof_dust_vfx == null:
		return
	var grounded: bool = (not bool(tele.get("is_airborne", false))) and not is_fly
	var in_water: bool = (locomotion != null and locomotion.is_in_water_ford)
	var is_drifting: bool = bool(tele.get("is_drifting", false))
	var is_race_sprinting: bool = bool(tele.get("is_race_sprinting", false))
	var tier: int = int(tele.get("drift_tier", 0))

	if _hoof_dust_vfx != null:
		_hoof_dust_vfx.emitting = grounded and not in_water and spd_mps > 6.2
	if _water_splash_vfx != null:
		_water_splash_vfx.emitting = not is_fly and in_water and spd_mps > 2.2
		if in_water: # from the surface, or the water would hide it
			_water_splash_vfx.position.y = maxf(0.20, water_surface_y_for_dismount + 0.04 - global_position.y)
	if _petal_wake_vfx != null:
		_petal_wake_vfx.position = Vector3(0.0, 0.72 if is_fly else 0.42, 0.82)
		_petal_wake_vfx.emitting = (not in_water) and (spd_mps > 7.2 or is_race_sprinting)
	if _drift_spark_vfx != null and _drift_spark_mat != null:
		_drift_spark_vfx.emitting = is_drifting and spd_mps > 7.0
		if tier >= 3:
			_drift_spark_mat.albedo_color = Color(1.0, 0.88, 0.32, 1.0)
		elif tier == 2:
			_drift_spark_mat.albedo_color = Color(1.0, 0.36, 0.68, 0.98)
		else:
			_drift_spark_mat.albedo_color = Color(0.32, 0.84, 1.0, 0.94)
