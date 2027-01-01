class_name PrincessCombatController
extends Node3D

## V12 AAA Polymorphic Dismounted, Mounted Cavalry & Aerial Sky-Wing Combat Controller.
## Features:
## - 3 Live-Switchable Bow Aiming Systems (Option A1 Default: Over-Shoulder + Exact Ballistic Convergence;
##   Option A2: True First-Person Bow ADS; Option A3: Over-Shoulder + Live 3D Golden Parabolic Arc & Target Impact Ring)
## - Fixed LMB Quick-Draw Bow Shot (without needing RMB!) + Full-Draw Tier 1/2 Sovereign Piercer & RMB Tap Twin-Fan / Hold Focus Aim
## - 3 Live-Switchable Melee Target-Lock Systems (Option L1 Default: Dual Hard-Lock [Q/MMB/R3] + Auto Soft-Lock Magnetic Step-In;
##   Option L2: Pure Smart Soft-Lock; Option L3: Focus-Cam Hard Lock + Camera-Relative Free Swings)
## - Universal Hold-to-Charge Primary (LMB) & Secondary (RMB) Attacks across Sword, Lance & Bow (Tap < 0.18s Normal vs.
##   Tier 1 Sunlit Charge 1.6x vs. Tier 2 Sovereign Full Charge 2.4x with coiled stance, weapon glow, chimes, hitstop & shockwave VFX!)

const WEAPON_IDS_ORDERED: Array[StringName] = [
	&"wooden_sword",
	&"wooden_lance",
	&"wooden_bow",
	&"unarmed",
]

const WEAPON_DISPLAY_NAMES: Dictionary = {
	"wooden_sword": "Royal Wooden Practice Sword",
	"wooden_lance": "Royal Wooden Jousting Lance",
	"wooden_bow": "Royal Practice Recurve Bow",
	"unarmed": "Unarmed (Royal Poise)",
}

const TAP_THRESHOLD_SEC: float = 0.18
const TIER_1_SEC: float = 0.22
const TIER_2_SEC: float = 0.70
const BOW_QUICK_DRAW_MIN_SEC: float = 0.18
const BOW_RMB_TAP_MAX_SEC: float = 0.22
const BOW_STANCE_YAW_COMP_RAD: float = 0.5427974  # Exact measured 31.1 deg RH->LH archery draw line so bow & arm align 0.0 deg to crosshair!
const MELEE_QUEUE_MAX_AGE_SEC: float = 0.55
const LANCE_AIM_RANGE_M: float = 6.2

## Distance to the middle of the target at which the weapon meets its surface.
const SWORD_STANDOFF_M: float = 1.45
const LANCE_STANDOFF_M: float = 3.22
const LANCE_SWEEP_STANDOFF_M: float = 2.35
const TARGET_HALF_WIDTH_M: float = 0.30
const LANCE_STEP_BACK_M: float = 1.10
const LUNGE_SPEED_MPS: float = 13.0
const LONGEST_STEP_M: float = 3.8
const LONGER_STEP_PER_TIER_M: float = 0.85
## A step ends a moment before the weapon lands.
const STEP_LEAD_SEC: float = 0.03

## A knight who walks on while she strikes: how fast she turns with him, how much further she goes after him, how much she
## gives way to him, and how near he comes at most. One who walks into her stays in front of her.
const FOLLOW_TURN_RAD_S: float = 10.0
const GO_AFTER_M: float = 1.20
const GIVE_WAY_M: float = 0.60
const CLOSEST_MEETING_M: float = 0.60

## Step towards a locked target that is out of reach, and the height above her shoulders from which no step helps.
const FAR_TARGET_STEP_M: float = 1.2
const TOO_HIGH_M: float = 2.2

## The further she comes from, the harder the blow. She stands still when the weapon lands, so the damage takes the
## speed of her run-up instead: all of it for a charged blow, a third for a quick one. The way counts from the distance
## at which the weapon hits without a step.
const LANCE_RUN_UP_END_M: float = 2.15
const RUN_UP_MIN_M: float = 0.20
const RUN_UP_MIN_MPS: float = 3.5
const RUN_UP_MAX_MPS: float = 13.5
const CHARGED_RUN_UP_SEC: float = 0.18
const QUICK_RUN_UP_SEC: float = 0.14
const QUICK_RUN_UP_SHARE: float = 0.35
## The couched lance hits when its point is this near to the target. A gallop covers twice as much in one frame.
const JOUST_LEAD_M: float = 0.15
const MELEE_RELEASE_GLOW_FADE_SEC: float = 0.15
## On a mount: how far ahead of her saddle each blow lands, and from which speed on the blow waits until she is there.
const MOUNTED_BLOW_AHEAD_M: Dictionary = {
	&"anim_mount_sword_sweep_R": 0.55,
	&"anim_mount_sword_sweep_L": 0.65,
	&"anim_sky_mount_sword_strike_R": 1.33,
	&"anim_sky_mount_sword_strike_L": 1.38,
	&"anim_mount_lance_jab": 2.75,
}
const RIDE_BY_MIN_MPS: float = 4.0
const RIDE_BY_LONGEST_SEC: float = 0.75
## Where a target has to be at least when the blow lands, counted ahead from the middle of the mount. A cut goes to the
## side, so it still reaches a little behind her.
const MOUNTED_THRUST_LEAST_AHEAD_M: float = 0.0
const MOUNTED_CUT_LEAST_AHEAD_M: float = -2.0

signal weapon_changed(weapon_id: StringName, display_name: String)
signal bow_aim_mode_changed(is_aiming: bool, draw_ratio: float)
signal combat_hit_scored(world_pos: Vector3, headline: String, subline: String, is_critical: bool)
signal melee_impact_landed(contact_ws: Vector3, strike_dir_ws: Vector3, charge_tier: int, is_heavy: bool, target_count: int)
## Every melee blow in the moment in which it lands or goes into the air
signal melee_blow_finished(blow: MeleeBlow)
signal arrow_released(arrow: BluntPracticeArrow3D)
signal armory_rack_prompt_changed(near_rack: bool, prompt_text: String)
signal target_lock_changed(locked_target: Node3D)
signal combat_lock_visual_updated(hard_target: Node3D, soft_target: Node3D, lead_point_ws: Vector3, has_lead: bool)
signal charge_state_changed(is_charging: bool, charge_ratio: float, charge_tier: int, is_secondary: bool, label: String)
signal charge_fov_offset_changed(fov_offset_deg: float)

var active_weapon_id: StringName = &"wooden_sword"
var explorer_ref: OnFootExplorerController = null
var active_racer_ref: RacerEntity = null
var camera_ref: Camera3D = null
var projectile_parent: Node3D = null
var input_blocked: bool = false
var external_preview_bow_aim: bool = false
var external_preview_bow_target_ws: Vector3 = Vector3.ZERO
var external_preview_charge_active: bool = false
var external_preview_charge_tier: int = 0
var external_preview_charge_label: String = ""

var _armory_rack_positions_ws: Array[Vector3] = []
var _near_armory_rack: bool = false
var _locked_target: Node3D = null
var _soft_lock_target: Node3D = null
var _couched_hit_cooldown: float = 0.0
var _hitstop_timer: float = 0.0
var _hitstop_anim_controller: PrincessAnimationController = null
var _hitstop_held_targets: Dictionary = {}
var _melee_feedback: MeleeFeedback3D = null
var _melee_aim_target: Node3D = null
var _step_end_m: float = 0.0
var _ride_by_target: Node3D = null

# Hold-to-Charge Melee State (Sword & Lance — Primary LMB & Secondary RMB)
var _prim_down: bool = false
var _prim_hold_sec: float = 0.0
var _prim_charging_entered: bool = false
var _sec_down: bool = false
var _sec_hold_sec: float = 0.0
var _sec_charging_entered: bool = false
var _active_charge_tier_announced: int = 0
var _pending_melee_charge_tier: int = 0
var _pending_melee_is_secondary: bool = false
var _melee_run_up_mps: float = 0.0
var _melee_running_mps: float = 0.0
var _run_up_from_ws: Vector3 = Vector3.ZERO
var _run_up_step_m: float = 0.0
var _couched_lance_charge_sec: float = 0.0
var _queued_melee_valid: bool = false
var _queued_melee_is_lance: bool = false
var _queued_melee_is_secondary: bool = false
var _queued_melee_age_sec: float = 0.0
var _queued_melee_charge_tier: int = 0
var _queued_melee_charge_ratio: float = 0.0
var _was_dodge_rolling: bool = false
var _was_jumping: bool = false
var _pending_move_sec: float = 0.0
var _had_princess: bool = false
var _release_glow_active: bool = false
var _release_glow_fading: bool = false
var _release_glow_peak_intensity: float = 0.0
var _release_glow_color: Color = Color(1.0, 0.86, 0.36, 1.0)
var _release_glow_fade_elapsed: float = 0.0

# Bow Quick-Draw, Full-Draw Charge & Focus State
var _bow_lmb_down: bool = false
var _bow_lmb_hold_sec: float = 0.0
var _bow_waiting_hold_sec: float = 0.0
var _bow_since_roll_sec: float = 1.0
var _bow_quick_draw_active: bool = false
var _bow_quick_draw_elapsed: float = 0.0
var _bow_quick_release_queued: bool = false
var _bow_rmb_down: bool = false
var _bow_rmb_hold_sec: float = 0.0
var _bow_rmb_fired_while_aiming: bool = false
var _bow_focus_ratio: float = 0.0
var _bow_cached_aim_point_ws: Vector3 = Vector3.ZERO
var _bow_cached_aim_target: Node3D = null

# Option A3 Live 3D Golden Parabolic Trajectory Arc + Target Impact Ring
var _arc_preview_mi: MeshInstance3D = null
var _arc_preview_mat: StandardMaterial3D = null
var _arc_ring_mi: MeshInstance3D = null
var _arc_ring_mat: StandardMaterial3D = null

# Lightweight Procedural Crystal Charge Chimes (skipped in headless mode)
var _chime_player: AudioStreamPlayer = null
var _chime_tier1_wav: AudioStreamWAV = null
var _chime_tier2_wav: AudioStreamWAV = null


func _ready() -> void:
	RoyalInputBindings.ensure_registered()
	_setup_arc_preview_nodes()
	_setup_procedural_charge_chimes()
	_melee_feedback = MeleeFeedback3D.new()
	_melee_feedback.name = "MeleeFeedback"
	_melee_feedback.setup(self)
	add_child(_melee_feedback)


func _exit_tree() -> void:
	if _hitstop_timer > 0.0 or not _hitstop_held_targets.is_empty() or _hitstop_anim_controller != null:
		_end_hitstop()


func register_armory_rack_position(pos_ws: Vector3) -> void:
	_armory_rack_positions_ws.append(pos_ws)


func get_bow_aim_mode() -> int:
	var sm: Node = get_node_or_null("/root/SaveManager")
	return clampi(int(sm.get("bow_aim_mode")), 0, 2) if sm != null else 0


func get_melee_lock_mode() -> int:
	var sm: Node = get_node_or_null("/root/SaveManager")
	return clampi(int(sm.get("melee_lock_mode")), 0, 2) if sm != null else 0


func get_locked_target() -> Node3D:
	return _locked_target if (_locked_target != null and is_instance_valid(_locked_target) and _locked_target.is_inside_tree()) else null


func get_soft_lock_target() -> Node3D:
	return _soft_lock_target if (_soft_lock_target != null and is_instance_valid(_soft_lock_target) and _soft_lock_target.is_inside_tree()) else null


func get_active_princess() -> PrincessCharacter:
	if active_racer_ref != null and is_instance_valid(active_racer_ref) and active_racer_ref.is_player_controlled:
		if active_racer_ref.mount_character != null:
			return active_racer_ref.mount_character.get_rider_character()
	if explorer_ref != null and is_instance_valid(explorer_ref):
		return explorer_ref.get_active_princess()
	return null


func get_active_anim_controller() -> PrincessAnimationController:
	var p: PrincessCharacter = get_active_princess()
	if p == null:
		return null
	return p.get_animation_controller()


func is_currently_mounted() -> bool:
	return active_racer_ref != null and is_instance_valid(active_racer_ref) and active_racer_ref.is_player_controlled


## True while attacker and target stand still after a blow.
func is_hit_frozen() -> bool:
	return _hitstop_timer > 0.0


## The full-charge attacks that hit all around her.
func is_whirl_attack(charge_tier: int, is_secondary: bool) -> bool:
	var is_lance: bool = active_weapon_id == &"wooden_lance"
	return charge_tier >= 2 and ((not is_lance and not is_secondary) or (is_lance and is_secondary and not is_currently_mounted()))


func get_melee_reach_m(is_lance: bool, is_secondary: bool, is_heavy: bool, charge_tier: int) -> float:
	var base_reach: float = 3.20 if is_lance else 2.25
	if is_currently_mounted():
		base_reach += 1.65  # Generous aerial & cavalry blade/lance sweep clearance for soaring Sky-Target Drones!
	return base_reach + (1.75 if (is_lance and not is_secondary and charge_tier >= 2) else (0.95 if charge_tier >= 2 else (0.45 if (is_heavy or charge_tier == 1) else 0.0)))


## Prepares the effects of a blow behind a loading curtain, see `MeleeFeedback3D.warm_up`.
func warm_up_melee_feedback() -> void:
	if _melee_feedback != null:
		_melee_feedback.warm_up(_gather_combat_targets())


func get_melee_feedback() -> MeleeFeedback3D:
	return _melee_feedback


func get_carrier_world_position() -> Vector3:
	if is_currently_mounted():
		return active_racer_ref.global_position
	if explorer_ref != null and is_instance_valid(explorer_ref):
		return explorer_ref.global_position
	return global_position


func get_carrier_forward_world() -> Vector3:
	if is_currently_mounted():
		return -active_racer_ref.global_transform.basis.z.normalized()
	if explorer_ref != null and is_instance_valid(explorer_ref):
		return -explorer_ref.global_transform.basis.z.normalized()
	return Vector3.FORWARD


func get_carrier_speed_mps() -> float:
	if is_currently_mounted() and active_racer_ref.locomotion != null:
		return active_racer_ref.locomotion.get_forward_speed_mps()
	if explorer_ref != null and is_instance_valid(explorer_ref):
		return Vector2(explorer_ref.velocity.x, explorer_ref.velocity.z).length()
	return 0.0


func equip_weapon(weapon_id: StringName) -> void:
	var clean_id: StringName = weapon_id if WEAPON_DISPLAY_NAMES.has(String(weapon_id)) else &"unarmed"
	var p: PrincessCharacter = get_active_princess()
	if clean_id == active_weapon_id and p != null and p.get_equipped_training_weapon_id() == clean_id:
		return  # She already holds it, so a swing, a charge or an aimed bow goes on.
	_reset_all_charge_and_bow_states()
	active_weapon_id = clean_id
	var ac: PrincessAnimationController = get_active_anim_controller()
	if explorer_ref != null and is_instance_valid(explorer_ref):
		explorer_ref.cancel_combat_step()
	if ac != null:
		ac.cancel_bow_aim()
		ac.cancel_melee_charge()
		ac.cancel_melee_attack()
		ac.set_mounted_couched_lance(false)
		_connect_anim_signals_if_needed(ac)
	if p != null:
		p.equip_training_weapon(clean_id)
		_clear_release_glow(p)
	else:
		_clear_release_glow()
	bow_aim_mode_changed.emit(false, 0.0)
	weapon_changed.emit(clean_id, String(WEAPON_DISPLAY_NAMES.get(String(clean_id), "Unarmed")))


func cycle_next_weapon(include_unarmed: bool = false) -> void:
	var limit: int = 4 if include_unarmed else 3
	var cur_idx: int = WEAPON_IDS_ORDERED.find(active_weapon_id)
	var next_idx: int = (cur_idx + 1) % limit if cur_idx >= 0 and cur_idx < limit else 0
	equip_weapon(WEAPON_IDS_ORDERED[next_idx])


func try_interact_armory_rack() -> bool:
	if input_blocked or not _near_armory_rack or is_currently_mounted():
		return false
	cycle_next_weapon(false)
	return true


func sync_after_mount_or_dismount() -> void:
	_reset_all_charge_and_bow_states()
	var p: PrincessCharacter = get_active_princess()
	var ac: PrincessAnimationController = get_active_anim_controller()
	if p != null:
		p.set_first_person_head_hidden(false)
		if p.get_equipped_training_weapon_id() != active_weapon_id:
			p.equip_training_weapon(active_weapon_id)
		_clear_release_glow(p)
	else:
		_clear_release_glow()
	_was_dodge_rolling = false
	_was_jumping = false
	_pending_move_sec = 0.0
	if ac != null:
		ac.is_mounted_mode = is_currently_mounted()
		ac.cancel_bow_aim()
		ac.cancel_melee_charge()
		ac.set_mounted_couched_lance(false)
		_connect_anim_signals_if_needed(ac)
	bow_aim_mode_changed.emit(false, 0.0)


func clear_target_lock() -> void:
	var had_lock: bool = (_locked_target != null or _soft_lock_target != null)
	_locked_target = null
	_soft_lock_target = null
	if had_lock:
		target_lock_changed.emit(null)
		combat_lock_visual_updated.emit(null, null, Vector3.ZERO, false)


func toggle_target_lock() -> Node3D:
	if get_melee_lock_mode() == 1:
		# Option L2 (Pure Smart Soft-Lock) intentionally keeps camera 100% free!
		if _locked_target != null:
			_locked_target = null
			target_lock_changed.emit(null)
		return null
	if _locked_target != null and is_instance_valid(_locked_target):
		_locked_target = null
		target_lock_changed.emit(null)
		return null
	var max_lock_r: float = 64.0 if is_currently_mounted() else 36.0
	_locked_target = _find_best_combat_target(max_lock_r, true)
	target_lock_changed.emit(_locked_target)
	return _locked_target


func switch_locked_target(dir_sign: int) -> Node3D:
	if _locked_target == null or not is_instance_valid(_locked_target) or camera_ref == null:
		return _locked_target
	var cam_r: Vector3 = camera_ref.global_transform.basis.x.normalized()
	var origin: Vector3 = get_carrier_world_position()
	var cur_p: Vector3 = _get_target_aim_point(_locked_target)
	var cur_proj: float = (cur_p - origin).dot(cam_r)
	var max_r: float = 66.0 if is_currently_mounted() else 38.0
	var best_n: Node3D = null
	var best_score: float = 1e9
	for cand: Node3D in _gather_combat_targets():
		if cand == _locked_target:
			continue
		var cp: Vector3 = _get_target_aim_point(cand)
		var d: float = origin.distance_to(cp)
		if d > max_r or d < 0.4:
			continue
		var lat_delta: float = (cp - origin).dot(cam_r) - cur_proj
		if float(dir_sign) * lat_delta <= 0.35:
			continue
		var sc: float = absf(lat_delta) + d * 0.25
		if sc < best_score:
			best_score = sc
			best_n = cand
	if best_n != null:
		_locked_target = best_n
		target_lock_changed.emit(_locked_target)
	return _locked_target


func _reset_all_charge_and_bow_states() -> void:
	_prim_down = false
	_prim_hold_sec = 0.0
	_prim_charging_entered = false
	_sec_down = false
	_sec_hold_sec = 0.0
	_sec_charging_entered = false
	_active_charge_tier_announced = 0
	_couched_lance_charge_sec = 0.0
	_clear_queued_melee_attack()
	_bow_lmb_down = false
	_bow_lmb_hold_sec = 0.0
	_bow_waiting_hold_sec = 0.0
	_bow_quick_draw_active = false
	_bow_quick_draw_elapsed = 0.0
	_bow_quick_release_queued = false
	_bow_rmb_down = false
	_bow_rmb_hold_sec = 0.0
	_bow_rmb_fired_while_aiming = false
	_bow_focus_ratio = 0.0
	if _hitstop_timer > 0.0 or not _hitstop_held_targets.is_empty() or _hitstop_anim_controller != null:
		_end_hitstop()
	_pending_move_sec = 0.0
	_set_arc_preview_visible(false)
	charge_state_changed.emit(false, 0.0, 0, false, "")
	charge_fov_offset_changed.emit(0.0)


func _process(delta: float) -> void:
	if _hitstop_timer > 0.0:
		# Slow motion, for instance of an arrow that hits at the same time, doesn't make the freeze longer.
		_hitstop_timer = maxf(0.0, _hitstop_timer - SlowMotion.to_real_sec(delta))
		if _hitstop_timer <= 0.0:
			_end_hitstop()
	if _couched_hit_cooldown > 0.0:
		_couched_hit_cooldown = maxf(0.0, _couched_hit_cooldown - delta)

	var p: PrincessCharacter = get_active_princess()
	var ac: PrincessAnimationController = get_active_anim_controller()
	if p == null or ac == null:
		if _had_princess:
			_had_princess = false
			_reset_all_charge_and_bow_states()
			_clear_release_glow()
			if explorer_ref != null and is_instance_valid(explorer_ref):
				explorer_ref.cancel_combat_step()
		return
	_had_princess = true
	_connect_anim_signals_if_needed(ac)
	ac.is_mounted_mode = is_currently_mounted()

	# Validate locked target range & continuously refresh Soft-Lock highlight candidate
	_refresh_combat_target_locks()

	# Compute exact crosshair world target + update bow & upper-body aim angles
	_update_aim_angles(ac, delta)
	_update_melee_aim(ac)
	_follow_walking_target(ac, delta)
	_time_ride_by_blow(ac)
	_update_armory_rack_sensor()

	if external_preview_bow_aim and active_weapon_id == &"wooden_bow":
		_bow_cached_aim_point_ws = external_preview_bow_target_ws
		ac.has_bow_aim_target = true
		ac.bow_aim_target_ws = external_preview_bow_target_ws
		if not ac.is_bow_aiming_or_drawing():
			ac.begin_bow_draw()
		ac._bow_draw_ratio = 0.92
		ac._bow_blend_w = 1.0
		bow_aim_mode_changed.emit(true, 0.92)
		if get_bow_aim_mode() == 2:
			_update_option_a3_trajectory_arc(p, 2, true)
		else:
			_set_arc_preview_visible(false)
		return
	if external_preview_charge_active:
		_apply_weapon_charge_visuals(p, 0.96, external_preview_charge_tier, false, external_preview_charge_label)
		return

	if input_blocked:
		_reset_all_charge_and_bow_states()
		_was_dodge_rolling = false
		_was_jumping = false
		if ac.is_bow_aiming_or_drawing():
			ac.cancel_bow_aim()
		if active_weapon_id == &"wooden_bow":
			bow_aim_mode_changed.emit(false, 0.0) # also in a roll, where she aims on without the raised bow
		ac.cancel_melee_charge()
		ac.set_mounted_couched_lance(false)
		_clear_release_glow(p)
		return

	var is_rolling_now: bool = ac.is_dodge_rolling()
	var roll_just_started: bool = is_rolling_now and not _was_dodge_rolling
	_was_dodge_rolling = is_rolling_now
	# Walking off a ledge is no jump, so a click at that moment still counts.
	var is_jumping_now: bool = (not is_currently_mounted()) and (ac._base_state == PrincessAnimationController.BaseState.JUMP_ANTICIPATION or (_was_jumping and ac._base_state == PrincessAnimationController.BaseState.JUMP_AIR))
	var jump_just_started: bool = is_jumping_now and not _was_jumping
	_was_jumping = is_jumping_now

	# At a high frame rate the roll or the jump starts some frames after its key, with the next physics step.
	var move_about_to_start: bool = _is_jump_or_roll_about_to_start(is_rolling_now)
	if roll_just_started or jump_just_started:
		_pending_move_sec = 0.0
	elif move_about_to_start:
		_pending_move_sec = 0.10
	elif _pending_move_sec > 0.0:
		_pending_move_sec = maxf(0.0, _pending_move_sec - delta)

	if roll_just_started or jump_just_started or move_about_to_start:
		# A stored quick click does not survive a jump or roll, and hitstop ends. A held charge stays.
		if _queued_melee_valid and _queued_melee_charge_tier == 0:
			_clear_queued_melee_attack()
		if _hitstop_timer > 0.0:
			_end_hitstop()

	# 1. Weapon Hotbar [1] Sword, [2] Lance, [3] Bow, [4] Unarmed
	if Input.is_action_just_pressed(&"action_weapon_1"):
		equip_weapon(&"wooden_sword")
	elif Input.is_action_just_pressed(&"action_weapon_2"):
		equip_weapon(&"wooden_lance")
	elif Input.is_action_just_pressed(&"action_weapon_3"):
		equip_weapon(&"wooden_bow")
	elif Input.is_action_just_pressed(&"action_weapon_4"):
		equip_weapon(&"unarmed")

	if Input.is_action_just_pressed(&"action_target_lock"):
		toggle_target_lock()

	# 2. Weapon-Specific Hold-to-Charge & Aim Execution
	if active_weapon_id == &"wooden_sword":
		_step_melee_charge_weapon(delta, p, ac, false)
		_set_arc_preview_visible(false)
	elif active_weapon_id == &"wooden_lance":
		_step_melee_charge_weapon(delta, p, ac, true)
		_set_arc_preview_visible(false)
	elif active_weapon_id == &"wooden_bow":
		_step_recurve_bow_combat(delta, p, ac)
	else:
		_clear_release_glow(p)
		_set_arc_preview_visible(false)
		charge_state_changed.emit(false, 0.0, 0, false, "")
		charge_fov_offset_changed.emit(0.0)

	_step_release_glow(delta, p, ac)


func _is_jump_or_roll_about_to_start(is_rolling_now: bool) -> bool:
	if is_rolling_now or is_currently_mounted() or explorer_ref == null or not is_instance_valid(explorer_ref) or not explorer_ref.is_on_floor():
		return false
	return Input.is_action_just_pressed(&"action_jump_drift") or (explorer_ref._roll_cooldown <= 0.0 and Input.is_action_just_pressed(&"action_dodge_roll"))


func _refresh_combat_target_locks() -> void:
	var lock_mode: int = get_melee_lock_mode()
	var origin: Vector3 = get_carrier_world_position()
	if lock_mode == 1 and _locked_target != null:
		_locked_target = null
		target_lock_changed.emit(null)
	if _locked_target != null:
		if not is_instance_valid(_locked_target) or not _locked_target.is_inside_tree() or origin.distance_to(_locked_target.global_position) > 76.0:
			_locked_target = null
			target_lock_changed.emit(null)

	# Compute soft-lock candidate (active in L1 unlocked & L2 always; hidden in L3 unlocked)
	if _locked_target == null and lock_mode != 2:
		var soft_r: float = 28.0 if is_currently_mounted() else 12.5
		_soft_lock_target = _find_best_combat_target(soft_r, false)
	else:
		_soft_lock_target = null

	# Drive OnFootExplorerController duel strafe-orbit facing while Hard-Locked
	if explorer_ref != null and is_instance_valid(explorer_ref):
		if _locked_target != null and not is_currently_mounted():
			explorer_ref.has_combat_lock = true
			explorer_ref.combat_lock_target_ws = _get_target_aim_point(_locked_target)
		else:
			explorer_ref.has_combat_lock = false

	# Compute velocity lead-pip for moving Ground Patrol Knights & Aerial Sky-Target Drones!
	var active_vis_t: Node3D = _locked_target if _locked_target != null else _soft_lock_target
	var lead_pt: Vector3 = Vector3.ZERO
	var has_lead: bool = false
	if active_vis_t != null and active_vis_t.has_method("get_velocity_world"):
		var tv: Vector3 = active_vis_t.call("get_velocity_world") as Vector3
		if tv.length_squared() > 1.2:
			var tp: Vector3 = _get_target_aim_point(active_vis_t)
			var dist_l: float = origin.distance_to(tp)
			var arrow_spd_est: float = 52.0 if active_weapon_id == &"wooden_bow" else 22.0
			lead_pt = tp + tv * clampf(dist_l / arrow_spd_est, 0.05, 0.85)
			has_lead = true
	combat_lock_visual_updated.emit(_locked_target, _soft_lock_target, lead_pt, has_lead)


func _clear_queued_melee_attack() -> void:
	_queued_melee_valid = false
	_queued_melee_is_lance = false
	_queued_melee_is_secondary = false
	_queued_melee_age_sec = 0.0
	_queued_melee_charge_tier = 0
	_queued_melee_charge_ratio = 0.0


func _request_melee_attack(p: PrincessCharacter, ac: PrincessAnimationController, is_lance: bool, is_secondary: bool, charge_tier: int, charge_ratio: float = 0.0) -> void:
	if _pending_move_sec <= 0.0 and (ac.is_melee_charging() or ac.can_start_melee_attack()):
		_clear_queued_melee_attack()
		_release_melee_attack(p, ac, is_lance, is_secondary, charge_tier)
		return
	# A later quick click never replaces a waiting charged blow.
	if _queued_melee_valid and _queued_melee_charge_tier > 0 and charge_tier == 0:
		return
	_queued_melee_valid = true
	_queued_melee_is_lance = is_lance
	_queued_melee_is_secondary = is_secondary
	_queued_melee_age_sec = 0.0
	_queued_melee_charge_tier = charge_tier
	_queued_melee_charge_ratio = charge_ratio


func _step_queued_melee_attack(delta: float, p: PrincessCharacter, ac: PrincessAnimationController) -> void:
	if not _queued_melee_valid:
		return
	if _queued_melee_charge_tier == 0:
		if _hitstop_timer <= 0.0:
			_queued_melee_age_sec += delta
		if _queued_melee_age_sec > MELEE_QUEUE_MAX_AGE_SEC:
			_clear_queued_melee_attack()
			return
	if _pending_move_sec > 0.0 or not ac.can_start_melee_attack():
		return
	var q_is_lance: bool = _queued_melee_is_lance
	var q_is_secondary: bool = _queued_melee_is_secondary
	var q_tier: int = _queued_melee_charge_tier
	_clear_queued_melee_attack()
	_release_melee_attack(p, ac, q_is_lance, q_is_secondary, q_tier, _prim_charging_entered or _sec_charging_entered)


func _clear_release_glow(p: PrincessCharacter = null) -> void:
	_release_glow_active = false
	_release_glow_fading = false
	_release_glow_peak_intensity = 0.0
	_release_glow_fade_elapsed = 0.0
	if p != null and is_instance_valid(p):
		p.set_weapon_charge_glow(0.0)


func _step_release_glow(delta: float, p: PrincessCharacter, ac: PrincessAnimationController) -> void:
	if not _release_glow_active:
		return
	if ac.is_melee_charging():
		_release_glow_active = false
		_release_glow_fading = false
		_release_glow_peak_intensity = 0.0
		_release_glow_fade_elapsed = 0.0
		return
	if not _release_glow_fading:
		var swing_running: bool = (not ac._mounted_clip.is_empty() and not ac._mounted_looping) if is_currently_mounted() else (ac._base_state == PrincessAnimationController.BaseState.MELEE_ACTION)
		if not swing_running:
			_release_glow_fading = true
			_release_glow_fade_elapsed = 0.0
		else:
			p.set_weapon_charge_glow(_release_glow_peak_intensity, _release_glow_color)
			return
	if _hitstop_timer > 0.0:
		p.set_weapon_charge_glow(_release_glow_peak_intensity, _release_glow_color)
		return
	_release_glow_fade_elapsed += delta
	var fade_u: float = clampf(_release_glow_fade_elapsed / MELEE_RELEASE_GLOW_FADE_SEC, 0.0, 1.0)
	if fade_u >= 1.0:
		_clear_release_glow(p)
	else:
		p.set_weapon_charge_glow(lerpf(_release_glow_peak_intensity, 0.0, fade_u), _release_glow_color)


func _get_melee_charge_label(is_lance: bool, is_secondary: bool, charge_tier: int) -> String:
	if is_secondary:
		return ("ROYAL TEMPEST WHEEL" if is_lance else "SOVEREIGN FALLING STAR") if charge_tier >= 2 else ("CHARGED SWEEP" if is_lance else "CHARGED OVERHEAD")
	return ("PIERCING SPIRAL DRILL" if is_lance else "ROYAL CRESCENT WHIRL") if charge_tier >= 2 else ("SUNLIT THRUST" if is_lance else "SUNLIT CRESCENT")


func _step_melee_charge_button(
	delta: float,
	p: PrincessCharacter,
	ac: PrincessAnimationController,
	is_lance: bool,
	is_secondary: bool,
	just_pressed: bool,
	held: bool,
	released: bool
) -> void:
	var other_down: bool = _prim_down if is_secondary else _sec_down
	var is_down: bool = _sec_down if is_secondary else _prim_down
	var hold_sec: float = _sec_hold_sec if is_secondary else _prim_hold_sec
	var charging: bool = _sec_charging_entered if is_secondary else _prim_charging_entered

	if just_pressed and not other_down:
		is_down = true
		hold_sec = 0.0
		charging = false
		_active_charge_tier_announced = 0
	if is_down:
		if held and not released:
			hold_sec += delta
			if hold_sec >= TAP_THRESHOLD_SEC:
				var waiting_charged: bool = _queued_melee_valid and _queued_melee_charge_tier > 0
				if not charging and not waiting_charged and (ac.can_start_melee_attack() or ac.is_dodge_rolling()):
					charging = true
					if ac.can_start_melee_attack():
						ac.begin_melee_charge(active_weapon_id, is_secondary, _resolve_mounted_flank_right())
				if charging:
					# Restore the charge pose after a roll or jump ends it without re-announcing the tier.
					if not ac.is_melee_charging() and ac.can_start_melee_attack():
						ac.begin_melee_charge(active_weapon_id, is_secondary, _resolve_mounted_flank_right())
					var ch_ratio: float = clampf((hold_sec - TAP_THRESHOLD_SEC) / maxf(0.1, TIER_2_SEC - TAP_THRESHOLD_SEC), 0.0, 1.0)
					var ch_tier: int = 2 if hold_sec >= TIER_2_SEC else 1
					_announce_charge_tier_if_new(ch_tier)
					ac.update_melee_charge(ch_ratio, ch_tier)
					_apply_weapon_charge_visuals(p, ch_ratio, ch_tier, is_secondary, _get_melee_charge_label(is_lance, is_secondary, ch_tier))
		else:
			var tier_out: int = 0
			var ratio_out: float = 0.0
			if charging:
				tier_out = 2 if hold_sec >= TIER_2_SEC else 1
				ratio_out = clampf((hold_sec - TAP_THRESHOLD_SEC) / maxf(0.1, TIER_2_SEC - TAP_THRESHOLD_SEC), 0.0, 1.0)
			_request_melee_attack(p, ac, is_lance, is_secondary, tier_out, ratio_out)
			is_down = false
			hold_sec = 0.0
			charging = false

	if is_secondary:
		_sec_down = is_down
		_sec_hold_sec = hold_sec
		_sec_charging_entered = charging
	else:
		_prim_down = is_down
		_prim_hold_sec = hold_sec
		_prim_charging_entered = charging


func _step_melee_charge_weapon(delta: float, p: PrincessCharacter, ac: PrincessAnimationController, is_lance: bool) -> void:
	if is_lance and is_currently_mounted() and Input.is_action_pressed(&"action_secondary_aim_heavy"):
		_clear_queued_melee_attack()
	_step_queued_melee_attack(delta, p, ac)

	var prim_just: bool = Input.is_action_just_pressed(&"action_primary_attack")
	var prim_held: bool = Input.is_action_pressed(&"action_primary_attack")
	var prim_rel: bool = Input.is_action_just_released(&"action_primary_attack")
	var sec_just: bool = Input.is_action_just_pressed(&"action_secondary_aim_heavy")
	var sec_held: bool = Input.is_action_pressed(&"action_secondary_aim_heavy")
	var sec_rel: bool = Input.is_action_just_released(&"action_secondary_aim_heavy")

	# Mounted Lance RMB = Hold-to-Charge Supercharged Couched Jousting Lance!
	if is_lance and is_currently_mounted():
		if sec_held:
			_clear_queued_melee_attack()
			_ride_by_target = null
			ac.set_mounted_couched_lance(true)
			_couched_lance_charge_sec += delta
			var c_ratio: float = clampf(_couched_lance_charge_sec / TIER_2_SEC, 0.0, 1.0)
			var c_tier: int = 2 if _couched_lance_charge_sec >= TIER_2_SEC else (1 if _couched_lance_charge_sec >= TIER_1_SEC else 0)
			_announce_charge_tier_if_new(c_tier)
			_apply_weapon_charge_visuals(p, c_ratio, c_tier, true, "SUPER COUCHED JOUST" if c_tier >= 2 else "COUCHED JOUST")
			_poll_couched_lance_charge_impact(c_tier)
			return
		else:
			if ac.is_couched_lance_active():
				ac.set_mounted_couched_lance(false)
			if _couched_lance_charge_sec > 0.0:
				_couched_lance_charge_sec = 0.0
				_active_charge_tier_announced = 0
				p.set_weapon_charge_glow(0.0)
				charge_state_changed.emit(false, 0.0, 0, true, "")
				charge_fov_offset_changed.emit(0.0)

	_step_melee_charge_button(delta, p, ac, is_lance, false, prim_just, prim_held, prim_rel)
	_step_melee_charge_button(delta, p, ac, is_lance, true, sec_just, sec_held, sec_rel)

	if not _prim_charging_entered and not _sec_charging_entered:
		if _queued_melee_valid and _queued_melee_charge_tier > 0:
			var q_lbl: String = _get_melee_charge_label(_queued_melee_is_lance, _queued_melee_is_secondary, _queued_melee_charge_tier)
			_apply_weapon_charge_visuals(p, _queued_melee_charge_ratio, _queued_melee_charge_tier, _queued_melee_is_secondary, q_lbl)
		else:
			if not _release_glow_active:
				p.set_weapon_charge_glow(0.0)
			charge_state_changed.emit(false, 0.0, 0, false, "")
			charge_fov_offset_changed.emit(0.0)


## `next_goes_on`: she already charges the next blow, and its chime and its display go on.
func _release_melee_attack(
	p: PrincessCharacter, ac: PrincessAnimationController, is_lance: bool, is_secondary: bool, charge_tier: int, next_goes_on: bool = false
) -> void:
	_pending_melee_charge_tier = charge_tier
	_pending_melee_is_secondary = is_secondary
	if charge_tier >= 2:
		_release_glow_active = true
		_release_glow_fading = false
		_release_glow_peak_intensity = 1.85
		_release_glow_color = Color(1.0, 0.52, 0.66, 1.0)
		_release_glow_fade_elapsed = 0.0
		p.set_weapon_charge_glow(_release_glow_peak_intensity, _release_glow_color)
	elif charge_tier == 1:
		_release_glow_active = true
		_release_glow_fading = false
		_release_glow_peak_intensity = 1.15
		_release_glow_color = Color(1.0, 0.86, 0.36, 1.0)
		_release_glow_fade_elapsed = 0.0
		p.set_weapon_charge_glow(_release_glow_peak_intensity, _release_glow_color)
	else:
		_clear_release_glow(p)
	if not next_goes_on:
		_active_charge_tier_announced = 0
		charge_state_changed.emit(false, 0.0, 0, is_secondary, "")
		charge_fov_offset_changed.emit(0.0)

	if ac.is_melee_charging():
		ac.release_melee_charge(charge_tier, is_secondary)
	elif charge_tier >= 1:
		# A waiting charged blow starts without an active charge pose; enter and release it so the right clip runs.
		ac.begin_melee_charge(active_weapon_id, is_secondary, _resolve_mounted_flank_right())
		ac.update_melee_charge(1.0, charge_tier)
		ac.release_melee_charge(charge_tier, is_secondary)
	else:
		ac.last_melee_charge_tier = charge_tier
		ac.last_melee_is_secondary = is_secondary
		if is_lance:
			ac.trigger_lance_attack(is_secondary)
		else:
			var flank_r: bool = _resolve_mounted_flank_right()
			ac.trigger_sword_attack(is_secondary, flank_r)

	# Apply Melee Target-Lock Orientation & Magnetic Step-In Lunge!
	_apply_melee_attack_orientation_and_lunge(ac, is_lance, charge_tier)


## How hard the way to the target makes a blow, as a speed.
func _get_run_up_mps(distance_m: float, is_lance: bool, is_charged: bool) -> float:
	var way_m: float = distance_m - (LANCE_RUN_UP_END_M if is_lance else SWORD_STANDOFF_M)
	if way_m <= RUN_UP_MIN_M:
		return 0.0
	if is_charged:
		return clampf(way_m / CHARGED_RUN_UP_SEC, RUN_UP_MIN_MPS, RUN_UP_MAX_MPS)
	return clampf(way_m / QUICK_RUN_UP_SEC, RUN_UP_MIN_MPS, RUN_UP_MAX_MPS) * QUICK_RUN_UP_SHARE


## Speed of the run-up when the blow lands. Her step counts only as far as she got, because something can stand in her way.
## The run before it counts in any case.
func _get_landed_run_up_mps() -> float:
	if _run_up_step_m <= RUN_UP_MIN_M or explorer_ref == null or not is_instance_valid(explorer_ref):
		return maxf(_melee_running_mps, _melee_run_up_mps)
	var gone: Vector3 = explorer_ref.global_position - _run_up_from_ws
	return maxf(_melee_running_mps, _melee_run_up_mps * clampf((Vector2(gone.x, gone.z).length() + RUN_UP_MIN_M) / _run_up_step_m, 0.0, 1.0))


## Distance from which the weapon reaches its target.
func _get_standoff_m(ac: PrincessAnimationController, is_lance: bool) -> float:
	var standoff_m: float = SWORD_STANDOFF_M
	if is_lance:
		standoff_m = LANCE_SWEEP_STANDOFF_M if LanceAttackPose.is_sweep(ac.get_active_melee_clip()) else LANCE_STANDOFF_M
	# Her arms and the weapon grow with her body height, the target doesn't.
	return TARGET_HALF_WIDTH_M + (standoff_m - TARGET_HALF_WIDTH_M) * _melee_feedback.get_weapon_scale()


## Length of the step that closes the gap to the target. Below zero she steps back, because the lance needs its length
## or because the target comes closer by `approach_m`.
func _get_combat_step_m(is_lance: bool, charge_tier: int, gap_m: float, approach_m: float) -> float:
	var longest_m: float = LONGEST_STEP_M + float(charge_tier) * LONGER_STEP_PER_TIER_M + clampf(-approach_m, 0.0, GO_AFTER_M)
	if gap_m > longest_m + RUN_UP_MIN_M:
		return FAR_TARGET_STEP_M
	var longest_back_m: float = (LANCE_STEP_BACK_M if is_lance else 0.0) + clampf(approach_m, 0.0, GIVE_WAY_M)
	return clampf(gap_m, -longest_back_m if explorer_ref.is_on_floor() else 0.0, longest_m)


## Way over the ground from her to the place where a target is after `sec`.
func _get_way_to_target(target: Node3D, sec: float) -> Vector3:
	var way: Vector3 = _get_target_aim_point(target) - explorer_ref.global_position
	way.y = 0.0
	if not target.has_method("get_velocity_world"):
		return way
	var walked: Vector3 = (target.call("get_velocity_world") as Vector3) * sec
	walked.y = 0.0
	var ahead: Vector3 = way.normalized()
	return way + walked + ahead * maxf(0.0, minf(way.length(), CLOSEST_MEETING_M) - (way + walked).dot(ahead))


## How far ahead of the mount's middle she sits. From one mount to the next that differs by more than half a metre.
func _get_saddle_ahead_m() -> float:
	var mount: MountCharacter = active_racer_ref.mount_character
	return (mount.get_saddle_anchor_world_position() - get_carrier_world_position()).dot(get_carrier_forward_world()) if mount != null else 0.0


## Seconds until the mount has carried her so far that a target is beside a weapon that strikes `ahead_m` in front of the
## middle of the mount. Without end if she is too slow, or if the target stays out of reach.
func _get_sec_to_pass(target: Node3D, ahead_m: float) -> float:
	var fwd: Vector3 = get_carrier_forward_world()
	# In a dive or a climb the mount flies steeper than it faces.
	var closing: Vector3 = active_racer_ref.velocity
	if target.has_method("get_velocity_world"):
		closing -= target.call("get_velocity_world") as Vector3
	if closing.dot(fwd) < RIDE_BY_MIN_MPS:
		return INF
	var way: Vector3 = _get_target_aim_point(target) - get_carrier_world_position()
	var sec: float = (way.dot(fwd) - ahead_m) / closing.dot(fwd)
	var then: Vector3 = way - closing * sec
	return sec if (then - fwd * then.dot(fwd)).length() < get_melee_reach_m(false, false, false, 0) else INF


## Target of a blow from the saddle: the locked one, or the next one that she rides past, or the best one near her.
func _get_mounted_target() -> Node3D:
	if _locked_target != null and is_instance_valid(_locked_target):
		return _locked_target
	var next: Node3D = null
	var soonest_sec: float = RIDE_BY_LONGEST_SEC
	var ahead_m: float = _get_saddle_ahead_m() + 0.5
	for cand: Node3D in _gather_combat_targets():
		var sec: float = _get_sec_to_pass(cand, ahead_m)
		if sec > -0.04 and sec < soonest_sec and not _is_mounted_blow_too_late(cand):
			soonest_sec = sec
			next = cand
	return next if next != null else _find_best_combat_target(11.5, false)


## True if she is past a target before the running blow can land, however much it hurries.
func _is_mounted_blow_too_late(target: Node3D) -> bool:
	var ac: PrincessAnimationController = get_active_anim_controller()
	var is_thrust: bool = String(ac.get_active_melee_clip()).contains("lance")
	var least_ahead_m: float = MOUNTED_THRUST_LEAST_AHEAD_M if is_thrust else MOUNTED_CUT_LEAST_AHEAD_M
	return _get_sec_to_pass(target, least_ahead_m) < ac.get_shortest_mounted_contact_sec()


## The mount carries her past her target, so the blow lands in the moment in which the weapon is beside it.
func _time_ride_by_blow(ac: PrincessAnimationController) -> void:
	if not is_currently_mounted():
		return
	var sec: float = INF
	if _ride_by_target != null and is_instance_valid(_ride_by_target) and _ride_by_target.is_inside_tree() and not _is_mounted_blow_too_late(_ride_by_target):
		sec = _get_sec_to_pass(_ride_by_target, _get_saddle_ahead_m() + float(MOUNTED_BLOW_AHEAD_M.get(ac.get_active_melee_clip(), 0.5)))
	ac.meet_mounted_target_in(sec)


## A knight who walks on is somewhere else when the weapon lands, so she turns with him and bends the rest of her step.
func _follow_walking_target(ac: PrincessAnimationController, delta: float) -> void:
	if not ac.has_melee_aim_target or not _melee_aim_target.has_method("get_velocity_world"):
		return
	var contact_sec: float = ac.get_time_to_melee_contact()
	if contact_sec <= 0.0 or explorer_ref == null or not is_instance_valid(explorer_ref):
		return
	var way: Vector3 = _get_way_to_target(_melee_aim_target, contact_sec)
	explorer_ref.bend_combat_step(way, way.length() - _step_end_m, FOLLOW_TURN_RAD_S * delta)


func _apply_melee_attack_orientation_and_lunge(ac: PrincessAnimationController, is_lance: bool, charge_tier: int) -> void:
	_melee_run_up_mps = 0.0
	_melee_running_mps = 0.0
	_run_up_step_m = 0.0
	if is_currently_mounted():
		_ride_by_target = _get_mounted_target()
		_time_ride_by_blow(ac)
		return
	if explorer_ref == null or not is_instance_valid(explorer_ref):
		return
	# A blow out of a run keeps the speed of the run, although she stops for it.
	_melee_running_mps = Vector2(explorer_ref.velocity.x, explorer_ref.velocity.z).length()
	var lock_mode: int = get_melee_lock_mode()
	var target_node: Node3D = null
	if _locked_target != null and is_instance_valid(_locked_target):
		target_node = _locked_target
	elif lock_mode != 2:
		# Options L1 & L2: Auto Soft-Lock turns Princess & applies crisp magnetic step-in lunge toward nearest enemy!
		target_node = _find_best_combat_target(LANCE_AIM_RANGE_M if is_lance else 5.2, false)

	_melee_aim_target = target_node

	if target_node != null:
		var way_now: Vector3 = _get_way_to_target(target_node, 0.0)
		var far_now_m: float = way_now.length()
		var is_too_high: bool = absf(_get_target_aim_point(target_node).y - explorer_ref.global_position.y - 1.20) > TOO_HIGH_M
		if is_too_high and far_now_m > 0.15:
			# No step brings her to a target up there, so she only turns to it.
			explorer_ref.face_combat_direction(way_now)
		elif far_now_m > 0.15:
			var standoff_m: float = _get_standoff_m(ac, is_lance)
			# She arrives just before the weapon does. On a long way the swing waits for her, and after a slow
			# wind-up on the spot she waits for the swing.
			var ready_sec: float = ac.get_time_to_melee_contact() - STEP_LEAD_SEC
			var shortest_sec: float = clampf(ready_sec, 0.08, 0.40 if _melee_running_mps > 1.0 else 0.20)
			var step_sec: float = shortest_sec
			var step_m: float = 0.0
			var way: Vector3 = Vector3.ZERO
			# A longer step takes longer, and a knight who walks is further on by then.
			for _i: int in range(3):
				way = _get_way_to_target(target_node, maxf(ready_sec, step_sec) + STEP_LEAD_SEC)
				step_m = _get_combat_step_m(is_lance, charge_tier, way.length() - standoff_m, far_now_m - way.length())
				step_sec = maxf(absf(step_m) / LUNGE_SPEED_MPS, shortest_sec)
			var far_m: float = way.length()
			# Only a way that she really goes makes the blow harder, not the distance to a target that she can't reach.
			var missing_m: float = far_m - standoff_m - step_m
			var run_up_to_m: float = far_m if missing_m <= RUN_UP_MIN_M + 0.01 else far_m - missing_m
			_melee_run_up_mps = _get_run_up_mps(run_up_to_m, is_lance, charge_tier >= 1)
			if absf(step_m) <= 0.05:
				# Near enough, so she stops here. The speed of a run would carry her into the target.
				step_m = 0.0
			var wait_sec: float = maxf(0.0, ready_sec - step_sec)
			explorer_ref.apply_combat_step(way, step_m, step_sec, wait_sec)
			ac.begin_combat_step(step_m, step_sec, wait_sec)
			ac.delay_melee_strike(step_sec - ready_sec)
			_step_end_m = far_m - step_m
			_run_up_from_ws = explorer_ref.global_position
			_run_up_step_m = step_m
		return

	# No target (or Option L3 unlocked manual facing): align melee swing cleanly toward Camera Crosshair!
	if camera_ref != null and is_instance_valid(camera_ref):
		var cam_f: Vector3 = -camera_ref.global_transform.basis.z
		cam_f.y = 0.0
		if cam_f.length_squared() > 0.001:
			cam_f = cam_f.normalized()
			if charge_tier >= 1:
				var lunge_spd: float = 10.5 if (is_lance and charge_tier >= 2) else 6.8
				_melee_run_up_mps = lunge_spd
				explorer_ref.apply_combat_lunge(cam_f, lunge_spd, 0.18)
			else:
				explorer_ref.global_rotation.y = atan2(-cam_f.x, -cam_f.z)


func _step_recurve_bow_combat(delta: float, p: PrincessCharacter, ac: PrincessAnimationController) -> void:
	var prim_just: bool = Input.is_action_just_pressed(&"action_primary_attack")
	var prim_held: bool = Input.is_action_pressed(&"action_primary_attack")
	var prim_rel: bool = Input.is_action_just_released(&"action_primary_attack")
	var rmb_just: bool = Input.is_action_just_pressed(&"action_secondary_aim_heavy")
	var rmb_held: bool = Input.is_action_pressed(&"action_secondary_aim_heavy")
	var rmb_rel: bool = Input.is_action_just_released(&"action_secondary_aim_heavy")
	var is_rolling: bool = ac.is_dodge_rolling()
	_bow_since_roll_sec = 0.0 if is_rolling else _bow_since_roll_sec + delta

	# 1. RMB Precision Aim + Focus Charge vs Quick-Tap Twin-Arrow Snap Fan
	if rmb_just:
		_bow_rmb_down = true
		_bow_rmb_hold_sec = 0.0
		_bow_rmb_fired_while_aiming = false
		_bow_focus_ratio = 0.0
		if not ac.is_bow_aiming_or_drawing():
			ac.begin_bow_draw()
	if _bow_rmb_down:
		if rmb_held and not rmb_rel:
			_bow_rmb_hold_sec += delta
			_bow_focus_ratio = clampf((_bow_rmb_hold_sec - 0.12) / 0.65, 0.0, 1.0)
			if not ac.is_bow_aiming_or_drawing():
				ac.begin_bow_draw()
		else:
			# Released RMB!
			var was_quick_tap: bool = (_bow_rmb_hold_sec < BOW_RMB_TAP_MAX_SEC) and (not _bow_rmb_fired_while_aiming) and (not _bow_lmb_down) and (not _bow_quick_release_queued)
			_bow_rmb_down = false
			if was_quick_tap:
				# Secondary Quick Tap: Royal Twin-Arrow Snap Fan (2 tight arrows vs agile moving targets!)
				_bow_quick_draw_active = true
				_bow_quick_draw_elapsed = 0.0
				_bow_quick_release_queued = true
				if not ac.is_bow_aiming_or_drawing():
					ac.begin_bow_draw()
				_fire_twin_snap_fan_arrows(p)
				ac.release_bow_shot()
				_bow_quick_draw_active = false
				_bow_quick_release_queued = false
			else:
				if not _bow_lmb_down and not _bow_quick_release_queued:
					ac.cancel_bow_aim()
			_bow_rmb_hold_sec = 0.0
			_bow_focus_ratio = 0.0

	# 2. LMB Primary Quick-Draw Shot (works WITHOUT holding RMB!) & Full-Draw Charged Sovereign Piercer
	var waiting_charged: bool = _bow_quick_release_queued and _bow_waiting_hold_sec >= 0.36
	if prim_just:
		_bow_lmb_down = true
		_bow_lmb_hold_sec = 0.0
		if not waiting_charged:
			# A tier 0 waiting arrow is replaced by a new press; a charged one keeps waiting.
			_bow_quick_release_queued = false
			_bow_waiting_hold_sec = 0.0
			_active_charge_tier_announced = 0
			if not _bow_rmb_down:
				_bow_quick_draw_active = true
				_bow_quick_draw_elapsed = 0.0
		if not ac.is_bow_aiming_or_drawing():
			ac.begin_bow_draw()

	if _bow_lmb_down:
		if prim_held and not prim_rel:
			_bow_lmb_hold_sec += delta
			if not ac.is_bow_aiming_or_drawing():
				ac.begin_bow_draw()
			if _bow_quick_draw_active and not _bow_quick_release_queued:
				if is_rolling:
					_bow_quick_draw_elapsed = 0.0
				else:
					_bow_quick_draw_elapsed += delta
		else:
			# Released LMB!
			var released_hold_sec: float = _bow_lmb_hold_sec
			_bow_lmb_down = false
			_bow_lmb_hold_sec = 0.0
			if waiting_charged:
				# A short new press that ends before the waiting charged arrow leaves changes nothing.
				pass
			elif is_rolling or (_bow_since_roll_sec < BOW_QUICK_DRAW_MIN_SEC and ac._bow_blend_w < 0.78):
				# Wait until after the roll so the bow comes back up before releasing the arrow.
				_bow_waiting_hold_sec = released_hold_sec
				_bow_quick_draw_active = true
				_bow_quick_draw_elapsed = minf(released_hold_sec, _bow_since_roll_sec)
				_bow_quick_release_queued = true
			elif _bow_rmb_down:
				_bow_rmb_fired_while_aiming = true
				_bow_quick_draw_active = false
				_fire_charged_bow_arrow(p, ac, released_hold_sec, _bow_focus_ratio >= 0.72)
			elif _bow_quick_draw_elapsed >= BOW_QUICK_DRAW_MIN_SEC or ac._bow_blend_w >= 0.78:
				_fire_charged_bow_arrow(p, ac, released_hold_sec, false)
				_bow_quick_draw_active = false
			else:
				# Finish snappy 0.18s bow raise & orientation onto crosshair BEFORE releasing so 0 flicker / 0 floor shots!
				_bow_waiting_hold_sec = released_hold_sec
				_bow_quick_release_queued = true

	# Complete queued LMB quick-draw shot cleanly as soon as bow reaches aimed pose!
	if _bow_quick_release_queued:
		if is_rolling:
			_bow_quick_draw_elapsed = 0.0
		else:
			if not ac.is_bow_aiming_or_drawing():
				ac.begin_bow_draw()
			_bow_quick_draw_elapsed += delta
			if _bow_quick_draw_elapsed >= BOW_QUICK_DRAW_MIN_SEC:
				var wait_hold_sec: float = _bow_waiting_hold_sec
				_bow_quick_release_queued = false
				_bow_waiting_hold_sec = 0.0
				_bow_quick_draw_active = _bow_lmb_down and not _bow_rmb_down
				_bow_quick_draw_elapsed = 0.0
				_active_charge_tier_announced = 0
				if _bow_rmb_down:
					_bow_rmb_fired_while_aiming = true
				_fire_charged_bow_arrow(p, ac, wait_hold_sec, _bow_rmb_down and _bow_focus_ratio >= 0.72)

	# 3. Update Bow HUD Reticle, Weapon Charge Aura, Chimes & Option A3 3D Golden Trajectory Arc!
	waiting_charged = _bow_quick_release_queued and _bow_waiting_hold_sec >= 0.36
	var is_aiming_now: bool = _bow_rmb_down or _bow_lmb_down or _bow_quick_draw_active or _bow_quick_release_queued
	var shown_hold_sec: float = _bow_waiting_hold_sec if waiting_charged else (_bow_lmb_hold_sec if _bow_lmb_down else 0.0)
	var draw_charge_ratio: float = clampf(shown_hold_sec / 0.78, 0.0, 1.0) if (waiting_charged or _bow_lmb_down) else (0.45 + 0.55 * _bow_focus_ratio if _bow_rmb_down else ac.get_bow_draw_ratio())
	var bow_tier: int = 2 if shown_hold_sec >= 0.76 else (1 if shown_hold_sec >= 0.36 else 0)
	if waiting_charged:
		# Keep the waiting arrow's announced tier without playing its chime again.
		pass
	elif _bow_lmb_down:
		_announce_charge_tier_if_new(bow_tier)
	elif _bow_rmb_down and _bow_focus_ratio >= 0.95 and _active_charge_tier_announced < 1:
		_announce_charge_tier_if_new(1)
	else:
		_active_charge_tier_announced = 0

	bow_aim_mode_changed.emit(is_aiming_now, draw_charge_ratio)
	if waiting_charged or (_bow_lmb_down and _bow_lmb_hold_sec >= TAP_THRESHOLD_SEC):
		var lbl_b: String = "STARFALL PIERCER" if (bow_tier >= 2 and _bow_focus_ratio >= 0.72) else ("SOVEREIGN PIERCER" if bow_tier >= 2 else "SUNLIT DRAW")
		_apply_weapon_charge_visuals(p, draw_charge_ratio, maxi(1, bow_tier), false, lbl_b)
	elif _bow_rmb_down and _bow_focus_ratio > 0.12:
		_apply_weapon_charge_visuals(p, _bow_focus_ratio, 2 if _bow_focus_ratio >= 0.95 else 1, true, "FOCUS AIM")
	else:
		p.set_weapon_charge_glow(0.0)
		charge_state_changed.emit(false, 0.0, 0, false, "")
		charge_fov_offset_changed.emit(0.0)

	# Option A3 Live 3D Golden Parabolic Arc + Target Impact Ring!
	if is_aiming_now and get_bow_aim_mode() == 2:
		_update_option_a3_trajectory_arc(p, bow_tier, _bow_focus_ratio >= 0.72)
	else:
		_set_arc_preview_visible(false)


func _fire_charged_bow_arrow(p: PrincessCharacter, ac: PrincessAnimationController, hold_sec: float, is_focused: bool) -> BluntPracticeArrow3D:
	var tier: int = 2 if hold_sec >= 0.76 else (1 if hold_sec >= 0.36 else 0)
	var arr: BluntPracticeArrow3D = trigger_converged_bow_shot_at_point(_bow_cached_aim_point_ws, tier, is_focused)
	# Trigger release animation without double-spawning an arrow via signal
	if ac.is_bow_aiming_or_drawing():
		ac._bow_state = PrincessAnimationController.BowUpperState.RELEASING
		ac._bow_clip = &"anim_bow_release"
		ac._bow_time_sec = 0.0
	p.set_weapon_charge_glow(0.0)
	if not _bow_lmb_down:
		_bow_lmb_hold_sec = 0.0
	return arr


func _fire_twin_snap_fan_arrows(p: PrincessCharacter) -> void:
	var spawn_ws: Vector3 = p.get_bow_arrow_shelf_world()
	var spd: float = 40.0
	var grav: float = 5.4
	var base_dir: Vector3 = compute_ballistic_aim_direction(spawn_ws, _bow_cached_aim_point_ws, spd, grav)
	var up_ref: Vector3 = Vector3.UP if absf(base_dir.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	for side_deg: float in [-1.5, 1.5]:
		var fan_dir: Vector3 = (Basis(up_ref, deg_to_rad(side_deg)) * base_dir).normalized()
		_spawn_blunt_arrow(fan_dir, 0.72, 0, spd, 18.0, grav, false, spawn_ws)


func trigger_converged_bow_shot_at_point(target_pt_ws: Vector3, charge_tier: int = 0, focused: bool = false) -> BluntPracticeArrow3D:
	var p: PrincessCharacter = get_active_princess()
	var spawn_ws: Vector3 = p.get_bow_arrow_shelf_world() if p != null else (get_carrier_world_position() + Vector3(0.0, 1.38, 0.0))
	var spd_arrow: float = 62.0 if charge_tier >= 2 else (48.0 if charge_tier == 1 else 36.0)
	if focused:
		spd_arrow *= 1.24
	var grav_arrow: float = 2.6 if charge_tier >= 2 else (4.6 if charge_tier == 1 else 6.2)
	var dmg_arrow: float = 56.0 if charge_tier >= 2 else (36.0 if charge_tier == 1 else 20.0)
	if focused:
		dmg_arrow = roundf(dmg_arrow * 1.22)
	var aim_dir: Vector3 = compute_ballistic_aim_direction(spawn_ws, target_pt_ws, spd_arrow, grav_arrow)
	var draw_r: float = 1.0 if charge_tier >= 2 else (0.78 if charge_tier == 1 else 0.55)
	return _spawn_blunt_arrow(aim_dir, draw_r, charge_tier, spd_arrow, dmg_arrow, grav_arrow, focused, spawn_ws)


func trigger_deterministic_bow_shot(aim_dir_ws: Vector3, draw_ratio: float = 1.0, charge_tier: int = 0) -> BluntPracticeArrow3D:
	var spd: float = lerpf(36.0, 62.0, clampf(draw_ratio, 0.35, 1.0))
	var dmg: float = roundf(lerpf(20.0, 56.0, clampf(draw_ratio, 0.35, 1.0)))
	var grav: float = 2.6 if charge_tier >= 2 else (4.6 if charge_tier == 1 else 6.2)
	return _spawn_blunt_arrow(aim_dir_ws, draw_ratio, charge_tier, spd, dmg, grav, false)


static func compute_ballistic_aim_direction(
	spawn_ws: Vector3,
	target_ws: Vector3,
	launch_speed_mps: float,
	gravity_mps2: float
) -> Vector3:
	var delta_v: Vector3 = target_ws - spawn_ws
	var dist: float = delta_v.length()
	if dist < 0.15:
		return Vector3.FORWARD
	var spd: float = maxf(14.0, launch_speed_mps)
	var t_flight: float = clampf(dist / spd, 0.01, 2.6)
	var horiz_sq: float = delta_v.x * delta_v.x + delta_v.z * delta_v.z
	for _it: int in range(2):
		var dy_c: float = delta_v.y + 0.5 * gravity_mps2 * t_flight * t_flight
		t_flight = clampf(sqrt(horiz_sq + dy_c * dy_c) / spd, 0.01, 2.6)
	var aim_vec: Vector3 = Vector3(delta_v.x, delta_v.y + 0.5 * gravity_mps2 * t_flight * t_flight, delta_v.z)
	return aim_vec.normalized()


func get_current_crosshair_world_point() -> Vector3:
	var res: Dictionary = _raycast_combat_crosshair()
	return res.get("point", get_carrier_world_position() + get_carrier_forward_world() * 28.0) as Vector3


func _raycast_combat_crosshair() -> Dictionary:
	if camera_ref == null or not is_instance_valid(camera_ref) or not camera_ref.is_inside_tree():
		var fb_p: Vector3 = get_carrier_world_position() + Vector3(0.0, 1.38, 0.0) + get_carrier_forward_world() * 28.0
		return {"point": fb_p, "target": null}
	var cam_orig: Vector3 = camera_ref.global_position
	var cam_fwd: Vector3 = -camera_ref.global_transform.basis.z.normalized()
	var fallback_pt: Vector3 = cam_orig + cam_fwd * 48.0
	if get_world_3d() == null or get_world_3d().direct_space_state == null:
		return {"point": fallback_pt, "target": null}

	var excl: Array[RID] = _collect_self_rids()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for _attempt: int in range(6):
		var rq: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(cam_orig + cam_fwd * 0.45, cam_orig + cam_fwd * 120.0)
		rq.collide_with_areas = true
		rq.collide_with_bodies = true
		rq.exclude = excl
		var rh: Dictionary = space.intersect_ray(rq)
		if rh.is_empty():
			return {"point": fallback_pt, "target": null}
		var col_obj: Object = rh.get("collider", null)
		var hit_pt: Vector3 = rh["position"] as Vector3
		if col_obj is Area3D:
			var combat_owner: Node3D = _resolve_combat_target_owner(col_obj as Node)
			if combat_owner == null:
				# Skip non-combat gameplay triggers (WindBellRing3D, ThermalUpdraftColumn3D, TrackSpeedArch3D)!
				var hit_rid: RID = rh.get("rid", RID()) as RID
				if hit_rid.is_valid():
					excl.append(hit_rid)
				continue
			return {"point": hit_pt, "target": combat_owner}
		var body_owner: Node3D = _resolve_combat_target_owner(col_obj as Node) if col_obj is Node else null
		return {"point": hit_pt, "target": body_owner}
	return {"point": fallback_pt, "target": null}


static func _resolve_combat_target_owner(n: Node) -> Node3D:
	var cur: Node = n
	while cur != null:
		if (
			cur is TrainingDummyTarget3D
			or cur is ArcheryBullseyeTarget3D
			or cur.has_method("is_aerial_target")
			or cur.is_in_group(&"combat_targets")
		):
			return cur as Node3D
		cur = cur.get_parent()
	return null


func _connect_anim_signals_if_needed(ac: PrincessAnimationController) -> void:
	if not ac.melee_hit_frame_reached.is_connected(_on_melee_hit_frame):
		ac.melee_hit_frame_reached.connect(_on_melee_hit_frame)
	if not ac.bow_arrow_released.is_connected(_on_bow_arrow_released):
		ac.bow_arrow_released.connect(_on_bow_arrow_released)


func _update_aim_angles(ac: PrincessAnimationController, delta: float) -> void:
	var carrier_fwd: Vector3 = get_carrier_forward_world()
	var carrier_pos: Vector3 = get_carrier_world_position() + Vector3(0.0, 1.35, 0.0)
	var ray_res: Dictionary = _raycast_combat_crosshair()
	_bow_cached_aim_point_ws = ray_res.get("point", carrier_pos + carrier_fwd * 32.0) as Vector3
	_bow_cached_aim_target = ray_res.get("target", null) as Node3D

	var aim_target_ws: Vector3 = _bow_cached_aim_point_ws
	if external_preview_bow_aim and active_weapon_id == &"wooden_bow":
		aim_target_ws = external_preview_bow_target_ws
		_bow_cached_aim_point_ws = external_preview_bow_target_ws
	elif _locked_target != null and is_instance_valid(_locked_target) and _locked_target.is_inside_tree() and not _bow_rmb_down:
		aim_target_ws = _get_target_aim_point(_locked_target)
		_bow_cached_aim_point_ws = aim_target_ws

	var to_aim: Vector3 = aim_target_ws - carrier_pos
	var aim_dir: Vector3 = to_aim.normalized() if to_aim.length_squared() > 0.05 else carrier_fwd

	var is_bow_active: bool = ac.is_bow_aiming_or_drawing() or _bow_rmb_down or _bow_lmb_down or _bow_quick_draw_active or external_preview_bow_aim
	ac.has_bow_aim_target = is_bow_active and active_weapon_id == &"wooden_bow"
	ac.bow_aim_target_ws = aim_target_ws

	# On-foot bow stance compensation: turn Princess pelvis 31.1 deg so her extended left bow shoulder aims DEAD-ON at crosshair!
	if not is_currently_mounted() and not ac.is_dodge_rolling() and is_bow_active and active_weapon_id == &"wooden_bow" and explorer_ref != null and is_instance_valid(explorer_ref):
		var flat_a: Vector2 = Vector2(aim_dir.x, aim_dir.z)
		if flat_a.length_squared() > 1e-4:
			var crosshair_yaw: float = atan2(-aim_dir.x, -aim_dir.z)
			var stance_pelvis_yaw: float = wrapf(crosshair_yaw - BOW_STANCE_YAW_COMP_RAD, -PI, PI)
			explorer_ref.global_rotation.y = lerp_angle(explorer_ref.global_rotation.y, stance_pelvis_yaw, minf(1.0, delta * 18.0))
			carrier_fwd = -explorer_ref.global_transform.basis.z.normalized()

	var flat_fwd: Vector2 = Vector2(carrier_fwd.x, carrier_fwd.z).normalized()
	var flat_aim: Vector2 = Vector2(aim_dir.x, aim_dir.z).normalized()
	if flat_fwd.length_squared() > 1e-4 and flat_aim.length_squared() > 1e-4:
		var yaw_c: float = atan2(-flat_fwd.x, -flat_fwd.y)
		var yaw_a: float = atan2(-flat_aim.x, -flat_aim.y)
		# Subtract natural 31.1 deg archery clip offset on BOTH on-foot AND mounted shots so torso twist aligns 0.0 deg to target!
		var raw_rel_yaw: float = angle_difference(yaw_c, yaw_a)
		ac.aim_relative_yaw_rad = angle_difference(BOW_STANCE_YAW_COMP_RAD, raw_rel_yaw) if (is_bow_active and active_weapon_id == &"wooden_bow") else raw_rel_yaw
	ac.aim_pitch_rad = asin(clampf(aim_dir.y, -0.78, 0.78))


func _resolve_mounted_flank_right() -> bool:
	if not is_currently_mounted():
		return true
	var right_ws: Vector3 = active_racer_ref.global_transform.basis.x.normalized()
	var origin_ws: Vector3 = get_carrier_world_position()
	var near_t: Node3D = _get_mounted_target()
	if near_t != null:
		return (near_t.global_position - origin_ws).dot(right_ws) >= -0.15
	if camera_ref != null and is_instance_valid(camera_ref):
		var cam_fwd: Vector3 = -camera_ref.global_transform.basis.z
		if absf(cam_fwd.dot(right_ws)) > 0.18:
			return cam_fwd.dot(right_ws) > 0.0
	return true


func _on_melee_hit_frame(clip_name: StringName, is_heavy: bool) -> void:
	var p: PrincessCharacter = get_active_princess()
	if p == null:
		return
	var ac: PrincessAnimationController = get_active_anim_controller()
	var c_tier: int = maxi(_pending_melee_charge_tier, ac.last_melee_charge_tier if ac != null else 0)
	var is_sec: bool = _pending_melee_is_secondary or (ac != null and ac.last_melee_is_secondary)
	_pending_melee_charge_tier = 0
	if _release_glow_active:
		_release_glow_fading = true
		_release_glow_fade_elapsed = 0.0

	# The couched lance ends with a thrust of its own. Right after a joust it would only strike the same target again.
	if clip_name == &"anim_mount_lance_couched_charge" and _couched_hit_cooldown > 0.0:
		return

	var is_lance: bool = String(clip_name).contains("lance")
	var charge_mult: float = 2.40 if c_tier >= 2 else (1.60 if c_tier == 1 else 1.0)
	var reach_m: float = get_melee_reach_m(is_lance, is_sec, is_heavy, c_tier)
	var base_dmg: float = (28.0 if is_sec else 22.0) if is_lance else (32.0 if is_sec else 22.0)
	var spd_mps: float = maxf(get_carrier_speed_mps(), _get_landed_run_up_mps())
	var spd_mult: float = 1.0 + clampf(spd_mps / 14.0, 0.0, 1.35)
	var final_dmg: float = roundf(base_dmg * charge_mult * spd_mult)

	var origin_ws: Vector3 = get_carrier_world_position() + Vector3(0.0, 1.20, 0.0)
	var fwd_ws: Vector3 = get_carrier_forward_world()
	var right_ws: Vector3 = Vector3.UP.cross(-fwd_ws).normalized()
	if right_ws.length_squared() < 1e-4:
		right_ws = Vector3.RIGHT

	var strike_dir: Vector3 = fwd_ws
	# Side of the mount on which the weapon goes past. She holds the lance on her right.
	var side_ws: Vector3 = right_ws if is_lance and is_currently_mounted() else Vector3.ZERO
	if clip_name == &"anim_mount_sword_sweep_R" or clip_name == &"anim_sky_mount_sword_strike_R":
		strike_dir = (right_ws * 0.72 + fwd_ws * 0.68).normalized()
		side_ws = right_ws
	elif clip_name == &"anim_mount_sword_sweep_L" or clip_name == &"anim_sky_mount_sword_strike_L":
		strike_dir = (-right_ws * 0.72 + fwd_ws * 0.68).normalized()
		side_ws = -right_ws

	var is_wide_360: bool = is_whirl_attack(c_tier, is_sec)
	if is_wide_360:
		side_ws = Vector3.ZERO
	var cone_min_dot: float = -1.0 if is_wide_360 else (-0.15 if (c_tier >= 1 or is_currently_mounted()) else 0.08)

	_evaluate_melee_cone_hits(origin_ws, strike_dir, reach_m, cone_min_dot, final_dmg, spd_mps, String(clip_name), is_heavy or c_tier >= 1, c_tier, is_sec, INF, side_ws)


func _poll_couched_lance_charge_impact(charge_tier: int = 0) -> void:
	if _couched_hit_cooldown > 0.0 or not is_currently_mounted():
		return
	var spd_mps: float = get_carrier_speed_mps()
	if spd_mps < 2.8:
		return
	var fwd_ws: Vector3 = get_carrier_forward_world()
	var tip_probe_ws: Vector3 = get_carrier_world_position() + Vector3(0.0, 1.28, 0.0) + fwd_ws * 1.85
	var speed_kmh: float = spd_mps * 3.6
	var ch_mult: float = 2.25 if charge_tier >= 2 else (1.50 if charge_tier == 1 else 1.0)
	var joust_dmg: float = roundf(38.0 * ch_mult * (1.0 + speed_kmh / 26.0))
	var reach_c: float = 3.65 if charge_tier >= 2 else 2.85
	var origin_ws: Vector3 = tip_probe_ws - fwd_ws * 1.0
	var tip_ahead_m: float = (_melee_feedback.get_weapon_tip_ws(tip_probe_ws + fwd_ws * reach_c) - origin_ws).dot(fwd_ws)
	if _evaluate_melee_cone_hits(origin_ws, fwd_ws, reach_c, -0.05, joust_dmg, spd_mps, "couched_joust", true, charge_tier, true, tip_ahead_m + JOUST_LEAD_M, fwd_ws.cross(Vector3.UP).normalized()):
		_couched_hit_cooldown = 0.44
		_melee_feedback.flash_thrust(maxi(1, charge_tier))


## In the saddle the weapon goes past on one side of the mount. What stands on the other side counts only if it is her own
## target, or if nothing else is in reach.
func _get_targets_beside_weapon(in_reach: Array[Node3D], origin_ws: Vector3, side_ws: Vector3) -> Array[Node3D]:
	var beside: Array[Node3D] = []
	for tgt: Node3D in in_reach:
		if tgt == _ride_by_target or (_get_target_aim_point(tgt) - origin_ws).dot(side_ws) > -MeleeFeedback3D.get_target_radius_m(tgt):
			beside.append(tgt)
	return in_reach if beside.is_empty() else beside


func _evaluate_melee_cone_hits(
	origin_ws: Vector3,
	strike_dir_ws: Vector3,
	reach_m: float,
	min_dot: float,
	damage_val: float,
	spd_mps: float,
	tag: String,
	is_crit: bool,
	charge_tier: int = 0,
	is_secondary: bool = false,
	max_ahead_m: float = INF,
	side_ws: Vector3 = Vector3.ZERO
) -> bool:
	if not is_inside_tree() or get_tree() == null:
		return false
	var in_reach: Array[Node3D] = []
	for tgt: Node3D in _gather_combat_targets():
		var delta_v: Vector3 = _get_target_aim_point(tgt) - origin_ws
		var dist: float = delta_v.length()
		var bonus_r: float = 1.45 if tgt.has_method("is_aerial_target") else 0.72
		if dist > reach_m + bonus_r:
			continue
		if dist > 0.35 and delta_v.normalized().dot(strike_dir_ws) < min_dot:
			continue
		if delta_v.dot(strike_dir_ws) - MeleeFeedback3D.get_target_radius_m(tgt) > max_ahead_m:
			continue
		in_reach.append(tgt)

	var hit_targets: Array[Node3D] = _get_targets_beside_weapon(in_reach, origin_ws, side_ws)
	var first_contact_ws: Vector3 = origin_ws
	var first_push_ws: Vector3 = strike_dir_ws
	var pushes: Array[Vector3] = []
	for tgt: Node3D in hit_targets:
		var tp: Vector3 = _get_target_aim_point(tgt)
		var delta_v: Vector3 = tp - origin_ws
		var push_d: Vector3 = delta_v.normalized() if delta_v.length() > 0.05 else strike_dir_ws
		var contact_ws: Vector3 = tp
		if _melee_feedback != null:
			contact_ws = _melee_feedback.predict_contact_ws(tgt, tp)
			push_d = _melee_feedback.get_push_dir_ws(push_d, StringName(tag))
		pushes.append(push_d)
		if tgt == hit_targets[0]:
			first_contact_ws = contact_ws
			first_push_ws = push_d
		var kmh: int = int(roundf(spd_mps * 3.6))
		var head_txt: String = "%d DMG" % int(damage_val)
		var sub_txt: String = "WOODEN SWORD"
		if tag == "couched_joust":
			head_txt = ("%s %d DMG" % ["SOVEREIGN JOUST!" if charge_tier >= 2 else "COUCHED JOUST!", int(damage_val)])
			sub_txt = "%d km/h Cavalry Impact" % kmh
		elif tag.contains("lance"):
			if charge_tier >= 2:
				head_txt = ("%s %d DMG" % ["TEMPEST WHEEL!" if is_secondary else "SPIRAL DRILL!", int(damage_val)])
			elif charge_tier == 1:
				head_txt = "SUNLIT LANCE! %d DMG" % int(damage_val)
			else:
				head_txt = "LANCE THRUST! %d DMG" % int(damage_val)
			sub_txt = "Royal Wooden Lance"
		else:
			if charge_tier >= 2:
				head_txt = ("%s %d DMG" % ["FALLING STAR!" if is_secondary else "ROYAL CRESCENT!", int(damage_val)])
			elif charge_tier == 1:
				head_txt = "SUNLIT CLEAVE! %d DMG" % int(damage_val)
			elif is_crit:
				head_txt = "HEAVY STRIKE! %d DMG" % int(damage_val)

		if tgt.has_method("is_aerial_target") and tgt.has_method("receive_weapon_strike"):
			tgt.call("receive_weapon_strike", contact_ws, push_d, damage_val, maxf(10.0, spd_mps + float(charge_tier) * 6.0), sub_txt, false)
			head_txt = "AIR " + head_txt
		elif tgt is TrainingDummyTarget3D:
			(tgt as TrainingDummyTarget3D).receive_weapon_strike(contact_ws, push_d, damage_val, maxf(5.0, spd_mps + float(charge_tier) * 5.0), sub_txt, false)
		elif tgt is ArcheryBullseyeTarget3D:
			(tgt as ArcheryBullseyeTarget3D).register_arrow_hit(tp, push_d, damage_val)
		combat_hit_scored.emit(tp, head_txt, sub_txt, is_crit or charge_tier >= 1 or tag == "couched_joust")

	if not hit_targets.is_empty():
		var hitstop_dur: float = 0.075 if charge_tier >= 2 else (0.056 if charge_tier == 1 else 0.040)
		_begin_hitstop(hitstop_dur, hit_targets)
		if _melee_feedback != null:
			_melee_feedback.report_blow(hit_targets, first_contact_ws, strike_dir_ws, charge_tier, is_crit, StringName(tag))
		melee_impact_landed.emit(first_contact_ws, first_push_ws, charge_tier, is_crit, hit_targets.size())
	# The couched lance asks in every frame, so there only a hit is a blow.
	if not hit_targets.is_empty() or tag != "couched_joust":
		var blow: MeleeBlow = MeleeBlow.new()
		blow.targets = hit_targets
		blow.pushes = pushes
		blow.contact_ws = first_contact_ws
		blow.charge_tier = charge_tier
		blow.clip_name = StringName(tag)
		blow.is_secondary = is_secondary
		blow.is_heavy = is_crit
		blow.damage = damage_val
		blow.speed_mps = spd_mps
		melee_blow_finished.emit(blow)
	return not hit_targets.is_empty()


func _begin_hitstop(duration_sec: float, hit_targets: Array[Node3D]) -> void:
	_hitstop_timer = maxf(_hitstop_timer, duration_sec)
	var ac: PrincessAnimationController = get_active_anim_controller()
	if _hitstop_anim_controller != null and _hitstop_anim_controller != ac and is_instance_valid(_hitstop_anim_controller):
		_hitstop_anim_controller.attack_hitstop_active = false
	_hitstop_anim_controller = ac
	if _hitstop_anim_controller != null and is_instance_valid(_hitstop_anim_controller):
		_hitstop_anim_controller.attack_hitstop_active = true
	for tgt: Node3D in hit_targets:
		if tgt == null or not is_instance_valid(tgt):
			continue
		var tid: int = tgt.get_instance_id()
		if not _hitstop_held_targets.has(tid):
			_hitstop_held_targets[tid] = {
				"node": tgt,
				"proc": tgt.is_processing(),
				"phys": tgt.is_physics_processing(),
			}
		tgt.set_process(false)
		tgt.set_physics_process(false)


func _end_hitstop() -> void:
	_hitstop_timer = 0.0
	if _hitstop_anim_controller != null and is_instance_valid(_hitstop_anim_controller):
		_hitstop_anim_controller.attack_hitstop_active = false
	_hitstop_anim_controller = null
	for entry: Variant in _hitstop_held_targets.values():
		var d: Dictionary = entry as Dictionary
		var tgt_obj: Variant = d.get("node", null)
		if tgt_obj != null and is_instance_valid(tgt_obj) and tgt_obj is Node3D:
			var tgt: Node3D = tgt_obj as Node3D
			tgt.set_process(bool(d.get("proc", false)))
			tgt.set_physics_process(bool(d.get("phys", false)))
	_hitstop_held_targets.clear()


func _on_bow_arrow_released(_rel_yaw: float, _pitch: float, draw_ratio: float) -> void:
	# Fallback signal handler if animation controller releases bow directly (e.g. scripted preview)
	var tier: int = 2 if draw_ratio >= 0.92 else (1 if draw_ratio >= 0.65 else 0)
	trigger_converged_bow_shot_at_point(_bow_cached_aim_point_ws, tier, false)


func _spawn_blunt_arrow(
	aim_dir_ws: Vector3,
	draw_ratio: float,
	charge_tier: int = 0,
	custom_speed: float = -1.0,
	custom_dmg: float = -1.0,
	custom_grav: float = -1.0,
	is_focused: bool = false,
	explicit_spawn_ws: Vector3 = Vector3.INF
) -> BluntPracticeArrow3D:
	var p: PrincessCharacter = get_active_princess()
	var spawn_ws: Vector3 = explicit_spawn_ws
	if spawn_ws == Vector3.INF:
		spawn_ws = p.get_bow_arrow_shelf_world() if p != null else (get_carrier_world_position() + Vector3(0.0, 1.38, 0.0) + aim_dir_ws * 0.45)

	var arrow: BluntPracticeArrow3D = BluntPracticeArrow3D.new()
	var host: Node = projectile_parent if (projectile_parent != null and is_instance_valid(projectile_parent)) else get_parent()
	if host == null:
		host = self
	host.add_child(arrow)

	var spd_arrow: float = custom_speed if custom_speed > 0.0 else lerpf(34.0, 56.0, clampf(draw_ratio, 0.35, 1.0))
	var dmg_arrow: float = custom_dmg if custom_dmg > 0.0 else roundf(lerpf(20.0, 48.0, clampf(draw_ratio, 0.35, 1.0)))
	arrow.setup_shot(spawn_ws, aim_dir_ws, spd_arrow, dmg_arrow, get_carrier_speed_mps(), _collect_self_rids(), charge_tier, custom_grav, is_focused)
	arrow.arrow_scored_hit.connect(_on_arrow_hit_scored)
	arrow_released.emit(arrow)
	return arrow


func simulate_melee_press_and_release(is_secondary: bool, hold_sec: float) -> Dictionary:
	## Deterministic helper used by headless Gate H1 to verify Tap vs. Tier 1 vs. Tier 2 damage & reach escalation!
	var is_lance: bool = (active_weapon_id == &"wooden_lance")
	var c_tier: int = 2 if hold_sec >= TIER_2_SEC else (1 if hold_sec >= TAP_THRESHOLD_SEC else 0)
	var charge_mult: float = 2.40 if c_tier >= 2 else (1.60 if c_tier == 1 else 1.0)
	var base_dmg: float = (28.0 if is_secondary else 22.0) if is_lance else (32.0 if is_secondary else 22.0)
	var base_reach: float = 3.20 if is_lance else 2.25
	var reach_m: float = base_reach + (1.75 if (is_lance and not is_secondary and c_tier >= 2) else (0.95 if c_tier >= 2 else (0.45 if c_tier == 1 else 0.0)))
	var p: PrincessCharacter = get_active_princess()
	var ac: PrincessAnimationController = get_active_anim_controller()
	if p != null and ac != null:
		if c_tier >= 1:
			ac.begin_melee_charge(active_weapon_id, is_secondary, true)
			ac.update_melee_charge(1.0 if c_tier >= 2 else 0.55, c_tier)
		_release_melee_attack(p, ac, is_lance, is_secondary, c_tier)
	return {
		"tier": c_tier,
		"damage": roundf(base_dmg * charge_mult),
		"reach_m": reach_m,
		"is_secondary": is_secondary,
		"weapon": String(active_weapon_id),
	}


func _on_arrow_hit_scored(world_pos: Vector3, headline: String, subline: String, is_critical: bool) -> void:
	combat_hit_scored.emit(world_pos, headline, subline, is_critical)


func _collect_self_rids() -> Array[RID]:
	var out: Array[RID] = []
	if explorer_ref != null and is_instance_valid(explorer_ref):
		out.append(explorer_ref.get_rid())
	if active_racer_ref != null and is_instance_valid(active_racer_ref):
		out.append(active_racer_ref.get_rid())
	return out


func _apply_weapon_charge_visuals(p: PrincessCharacter, ratio: float, tier: int, is_secondary: bool, label_str: String) -> void:
	_release_glow_active = false
	_release_glow_fading = false
	_release_glow_peak_intensity = 0.0
	_release_glow_fade_elapsed = 0.0
	var glow_col: Color = Color(1.0, 0.52, 0.66, 1.0) if tier >= 2 else Color(1.0, 0.86, 0.36, 1.0)
	var glow_i: float = 1.85 if tier >= 2 else lerpf(0.45, 1.15, clampf(ratio, 0.0, 1.0))
	p.set_weapon_charge_glow(glow_i, glow_col)
	charge_state_changed.emit(true, clampf(ratio, 0.0, 1.0), tier, is_secondary, label_str)
	charge_fov_offset_changed.emit(lerpf(-1.0, -3.6, clampf(ratio, 0.0, 1.0)))


func _announce_charge_tier_if_new(tier: int) -> void:
	if tier <= _active_charge_tier_announced:
		return
	_active_charge_tier_announced = tier
	if _chime_player != null and DisplayServer.get_name() != "headless":
		_chime_player.stream = _chime_tier2_wav if tier >= 2 else _chime_tier1_wav
		_chime_player.play()


func _setup_procedural_charge_chimes() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_chime_tier1_wav = _bake_chime_wav([880.0, 1318.5], 0.20, 0.14)
	_chime_tier2_wav = _bake_chime_wav([880.0, 1108.7, 1318.5, 1760.0], 0.30, 0.18)
	_chime_player = AudioStreamPlayer.new()
	_chime_player.name = "RoyalChargeChimePlayer"
	_chime_player.volume_db = -8.0
	add_child(_chime_player)


static func _bake_chime_wav(freqs_hz: Array[float], dur_sec: float, amp: float) -> AudioStreamWAV:
	var rate: int = 22050
	var count: int = int(float(rate) * dur_sec)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(count * 2)
	var n_f: float = maxf(1.0, float(freqs_hz.size()))
	for i: int in range(count):
		var t: float = float(i) / float(rate)
		var env: float = smoothstep(0.0, 0.012, t) * exp(-t * 9.5)
		var s: float = 0.0
		for f_hz: float in freqs_hz:
			s += sin(TAU * f_hz * t)
		var val_i: int = clampi(int(roundf((s / n_f) * env * amp * 32767.0)), -32767, 32767)
		bytes.encode_s16(i * 2, val_i)
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = bytes
	return wav


func _setup_arc_preview_nodes() -> void:
	_arc_preview_mi = MeshInstance3D.new()
	_arc_preview_mi.name = "OptionA3BowTrajectoryArc3D"
	_arc_preview_mi.top_level = true
	_arc_preview_mi.visible = false
	_arc_preview_mi.extra_cull_margin = 16384.0
	_arc_preview_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc_preview_mat = StandardMaterial3D.new()
	_arc_preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc_preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_arc_preview_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_arc_preview_mat.vertex_color_use_as_albedo = true
	_arc_preview_mi.material_override = _arc_preview_mat
	add_child(_arc_preview_mi)

	_arc_ring_mi = MeshInstance3D.new()
	_arc_ring_mi.name = "OptionA3TargetImpactRing3D"
	_arc_ring_mi.top_level = true
	_arc_ring_mi.visible = false
	_arc_ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = 0.56
	tm.outer_radius = 0.76
	tm.rings = 32
	tm.ring_segments = 10
	_arc_ring_mi.mesh = tm
	_arc_ring_mat = StandardMaterial3D.new()
	_arc_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_arc_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_arc_ring_mat.albedo_color = Color(1.42, 1.12, 0.30, 0.96)
	_arc_ring_mi.material_override = _arc_ring_mat
	add_child(_arc_ring_mi)

	var inner_ring: MeshInstance3D = MeshInstance3D.new()
	inner_ring.name = "OptionA3InnerBullseyeRing"
	var tm_in: TorusMesh = TorusMesh.new()
	tm_in.inner_radius = 0.22
	tm_in.outer_radius = 0.34
	tm_in.rings = 24
	tm_in.ring_segments = 8
	inner_ring.mesh = tm_in
	var in_mat: StandardMaterial3D = StandardMaterial3D.new()
	in_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	in_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	in_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	in_mat.albedo_color = Color(1.0, 0.36, 0.48, 0.94)
	inner_ring.material_override = in_mat
	_arc_ring_mi.add_child(inner_ring)


func _set_arc_preview_visible(vis: bool) -> void:
	if _arc_preview_mi != null:
		_arc_preview_mi.visible = vis
	if _arc_ring_mi != null:
		_arc_ring_mi.visible = vis


func _update_option_a3_trajectory_arc(p: PrincessCharacter, charge_tier: int, is_focused: bool) -> void:
	if _arc_preview_mi == null or _arc_ring_mi == null:
		return
	var spawn_ws: Vector3 = p.get_bow_arrow_shelf_world()
	var target_ws: Vector3 = _bow_cached_aim_point_ws
	var spd: float = (62.0 if charge_tier >= 2 else (48.0 if charge_tier == 1 else 36.0)) * (1.24 if is_focused else 1.0)
	var grav: float = 2.6 if charge_tier >= 2 else (4.6 if charge_tier == 1 else 6.2)
	var dir_0: Vector3 = compute_ballistic_aim_direction(spawn_ws, target_ws, spd, grav)
	var vel_0: Vector3 = dir_0 * spd
	var dist_t: float = spawn_ws.distance_to(target_ws)
	var t_total: float = clampf(dist_t / maxf(12.0, spd), 0.08, 1.8)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cam_pos: Vector3 = camera_ref.global_position if (camera_ref != null and is_instance_valid(camera_ref)) else (spawn_ws + Vector3(0.0, 2.0, 4.0))
	var segs: int = 28
	var pts: Array[Vector3] = []
	# Add subtle artistic apex lift strictly for readability on flat high-speed Tier 2 shots while landing 100% on exact target_ws!
	for i: int in range(segs + 1):
		var u_s: float = float(i) / float(segs)
		var t_s: float = t_total * u_s
		var pt_s: Vector3 = spawn_ws + vel_0 * t_s + Vector3(0.0, -0.5 * grav * t_s * t_s, 0.0)
		pt_s.y += sin(u_s * PI) * clampf(dist_t * 0.035, 0.14, 0.55)
		pts.append(pt_s)

	var col_core: Color = Color(1.45, 1.12, 0.28, 0.98) if charge_tier >= 2 else Color(1.32, 1.04, 0.34, 0.95)
	var col_edge: Color = Color(0.24, 0.10, 0.18, 0.88)
	for i: int in range(segs):
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var seg_d: Vector3 = p1 - p0
		if seg_d.length_squared() < 1e-6:
			continue
		var tang: Vector3 = seg_d.normalized()
		var to_cam: Vector3 = (cam_pos - p0).normalized()
		var side: Vector3 = tang.cross(to_cam)
		if side.length_squared() < 1e-4:
			side = Vector3.UP
		else:
			side = side.normalized()
		var u: float = float(i) / float(segs)
		var arch_w: float = 0.55 + 0.45 * sin(u * PI)
		var hw_edge: float = lerpf(0.095, 0.165, sin(u * PI))
		var hw_core: float = hw_edge * 0.56
		# Continuous dark-plum/bronze edge backing ribbon so golden arc pops crisply against bright daytime clouds & sky!
		var ce: Color = Color(col_edge.r, col_edge.g, col_edge.b, col_edge.a * arch_w)
		var p0_b: Vector3 = p0 - to_cam * 0.015
		var p1_b: Vector3 = p1 - to_cam * 0.015
		st.set_color(ce); st.add_vertex(p0_b - side * hw_edge)
		st.set_color(ce); st.add_vertex(p0_b + side * hw_edge)
		st.set_color(ce); st.add_vertex(p1_b + side * hw_edge)
		st.set_color(ce); st.add_vertex(p0_b - side * hw_edge)
		st.set_color(ce); st.add_vertex(p1_b + side * hw_edge)
		st.set_color(ce); st.add_vertex(p1_b - side * hw_edge)
		# Crisp bright HDR golden-amber dashed core pulses flying toward target!
		var is_dash: bool = (i % 3) != 2
		var cc: Color = Color(col_core.r, col_core.g, col_core.b, (0.98 if is_dash else 0.42) * arch_w)
		st.set_color(cc); st.add_vertex(p0 - side * hw_core)
		st.set_color(cc); st.add_vertex(p0 + side * hw_core)
		st.set_color(cc); st.add_vertex(p1 + side * hw_core)
		st.set_color(cc); st.add_vertex(p0 - side * hw_core)
		st.set_color(cc); st.add_vertex(p1 + side * hw_core)
		st.set_color(cc); st.add_vertex(p1 - side * hw_core)

	_arc_preview_mi.global_transform = Transform3D.IDENTITY
	_arc_preview_mi.mesh = st.commit()
	_arc_preview_mi.visible = true
	var ring_pos: Vector3 = target_ws + (cam_pos - target_ws).normalized() * 0.35
	_arc_ring_mi.global_position = ring_pos
	if camera_ref != null and is_instance_valid(camera_ref) and ring_pos.distance_squared_to(cam_pos) > 0.25:
		_arc_ring_mi.look_at(cam_pos, Vector3.UP)
		_arc_ring_mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	_arc_ring_mi.scale = Vector3.ONE * clampf(dist_t * 0.055, 0.90, 2.4)
	_arc_ring_mat.albedo_color = col_core
	_arc_ring_mi.visible = true


func _update_armory_rack_sensor() -> void:
	var pos: Vector3 = get_carrier_world_position()
	var found: bool = false
	for rp: Vector3 in _armory_rack_positions_ws:
		if pos.distance_squared_to(rp) <= 2.85 * 2.85:
			found = true
			break
	if found != _near_armory_rack:
		_near_armory_rack = found
		var cur_lbl: String = String(WEAPON_DISPLAY_NAMES.get(String(active_weapon_id), "Wooden Sword"))
		armory_rack_prompt_changed.emit(found, "[E] Cycle Royal Wooden Armory • Equipped: %s  ([1] Sword • [2] Lance • [3] Bow)" % cur_lbl)


## Gives the pose the point that a lance attack should hit. While she still charges, the target may change.
func _update_melee_aim(ac: PrincessAnimationController) -> void:
	if ac.is_melee_charging() or not ac.is_melee_attacking():
		_melee_aim_target = _locked_target
		if _locked_target == null and get_melee_lock_mode() != 2 and ac.is_melee_charging():
			_melee_aim_target = _find_best_combat_target(LANCE_AIM_RANGE_M, false)
	ac.has_melee_aim_target = _melee_aim_target != null and is_instance_valid(_melee_aim_target) and _melee_aim_target.is_inside_tree()
	if ac.has_melee_aim_target:
		ac.melee_aim_target_ws = _get_target_aim_point(_melee_aim_target)


func _gather_combat_targets() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if get_tree() == null:
		return out
	var grp: Array[Node] = get_tree().get_nodes_in_group(&"combat_targets")
	for n: Node in grp:
		if n is Node3D and is_instance_valid(n) and (n as Node3D).is_inside_tree() and (n as Node3D).visible:
			out.append(n as Node3D)
	return out


func _find_best_combat_target(max_dist_m: float, allow_high_aerial: bool) -> Node3D:
	var origin: Vector3 = get_carrier_world_position() + Vector3(0.0, 1.25, 0.0)
	var fwd: Vector3 = -camera_ref.global_transform.basis.z.normalized() if (camera_ref != null and is_instance_valid(camera_ref)) else get_carrier_forward_world()
	var best: Node3D = null
	var best_score: float = -1e9
	for cand: Node3D in _gather_combat_targets():
		var tp: Vector3 = _get_target_aim_point(cand)
		var d: float = origin.distance_to(tp)
		var is_air: bool = cand.has_method("is_aerial_target")
		var eff_max: float = (max_dist_m * 1.45) if (is_air and allow_high_aerial) else max_dist_m
		if d > eff_max or d < 0.25:
			continue
		if is_air and not allow_high_aerial and not is_currently_mounted() and active_weapon_id != &"wooden_bow":
			continue
		var align: float = ((tp - origin) / d).dot(fwd)
		if align < (-0.15 if not allow_high_aerial else 0.10):
			continue
		var score: float = align * 14.0 - d * 0.36 + (1.8 if (is_air and is_currently_mounted()) else 0.0)
		if score > best_score:
			best_score = score
			best = cand
	return best


func _get_target_aim_point(tgt: Node3D) -> Vector3:
	if tgt == null or not is_instance_valid(tgt):
		return Vector3.ZERO
	if tgt.has_method("get_target_lock_world_position"):
		return tgt.call("get_target_lock_world_position") as Vector3
	if tgt is ArcheryBullseyeTarget3D:
		return (tgt as ArcheryBullseyeTarget3D).get_bullseye_center_world()
	return tgt.global_position + Vector3(0.0, 1.18, 0.0)
