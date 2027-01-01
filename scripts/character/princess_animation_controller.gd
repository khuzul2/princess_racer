class_name PrincessAnimationController
extends SkeletonModifier3D

## V10 Biomechanical 22-Clip Princess Animation & Mounted/Dismounted Combat Pose Controller.
## Loads the standalone 60-FPS world-space retargeted library `res://assets/characters/princess_base/princess_animations.glb`
## (leaving frozen `base_princess.glb` 99-bone rig 100% untouched per AGENTS.md §3.4), registers a real `AnimationLibrary`
## onto `PrincessCharacter`'s `AnimationPlayer`, and evaluates layered full-body locomotion/agility + upper-body
## strafe-archery & mounted cavalry combat directly inside `Skeleton3D`'s deterministic modifier stack
## (AFTER `MountCharacter.RiderSeatedModifier3D` when mounted, and BEFORE `LayeredClothPhysicsModifier3D` & `AnimeHairPhysicsModifier3D`).

const ANIM_LIBRARY_GLB_PATH: String = "res://assets/characters/princess_base/princess_animations.glb"

const REQUIRED_22_CLIPS: PackedStringArray = [
	"anim_idle_poise",
	"anim_walk",
	"anim_run",
	"anim_sprint",
	"anim_jump_anticipation",
	"anim_jump_takeoff_apex",
	"anim_jump_land_recover",
	"anim_dodge_roll",
	"anim_sword_slash_1",
	"anim_sword_slash_2",
	"anim_sword_slash_3",
	"anim_sword_heavy_lunge",
	"anim_mount_sword_sweep_R",
	"anim_mount_sword_sweep_L",
	"anim_sky_mount_sword_strike_R",
	"anim_sky_mount_sword_strike_L",
	"anim_lance_thrust_combo",
	"anim_lance_charge_thrust",
	"anim_mount_lance_jab",
	"anim_mount_lance_couched_charge",
	"anim_bow_draw",
	"anim_bow_aim_hold",
	"anim_bow_release",
	"anim_mount_bow_parthian_aim_release",
]

const MELEE_CONTACT_FRACTIONS: Dictionary = {
	&"anim_sword_slash_1": 0.41,
	&"anim_sword_slash_2": 0.35,
	&"anim_sword_slash_3": 0.41,
	&"anim_sword_heavy_lunge": 0.48,
	&"anim_lance_thrust_combo": 0.37,
	&"anim_lance_charge_thrust": 0.50,
	&"anim_lance_sweep": 0.44,
	&"anim_lance_tempest_wheel": 0.40,
	&"anim_sword_whirl": 0.40,
	&"anim_mount_sword_sweep_R": 0.38,
	&"anim_mount_sword_sweep_L": 0.47,
	&"anim_sky_mount_sword_strike_R": 0.43,
	&"anim_sky_mount_sword_strike_L": 0.44,
	&"anim_mount_lance_jab": 0.36,
}

const MELEE_CHAIN_FRACTIONS: Dictionary = {
	&"anim_sword_slash_1": 0.56,
	&"anim_sword_slash_2": 0.52,
	&"anim_sword_slash_3": 0.60,
	&"anim_sword_heavy_lunge": 0.65,
	&"anim_lance_thrust_combo": 0.58,
	&"anim_lance_charge_thrust": 0.68,
	&"anim_lance_sweep": 0.72,
	&"anim_lance_tempest_wheel": 0.92,
	&"anim_sword_whirl": 0.92,
}

## A mounted swing can wait for its target here, at the end of its wind-up, or run faster up to this rate.
const MOUNTED_WOUND_FRACTION: float = 0.22
const MOUNTED_LONGEST_WAIT_SEC: float = 0.45
const MOUNTED_FASTEST_RATE: float = 2.2

## From this turn on a body that breaks off a spin finishes it forwards.
const BODY_SPIN_MIN_RAD: float = 1.9

## From this weight of the sprint on, run and sprint are mixed, below it idle, walk and run.
const SPRINT_MIX_MIN: float = 0.05

enum BaseState {
	LOCOMOTION = 0,
	JUMP_ANTICIPATION = 1,
	JUMP_AIR = 2,
	JUMP_LAND = 3,
	DODGE_ROLL = 4,
	MELEE_ACTION = 5,
}

enum BowUpperState {
	NONE = 0,
	DRAWING = 1,
	AIM_HOLD = 2,
	RELEASING = 3,
}

signal melee_hit_frame_reached(clip_name: StringName, is_heavy: bool)
signal bow_arrow_released(aim_yaw_rad: float, aim_pitch_rad: float, draw_ratio: float)
signal dodge_roll_finished()
signal action_finished(clip_name: StringName)
signal strike_wing_bank_requested(side_sign: float, duration_sec: float)

# Live locomotion & mount state inputs
var is_mounted_mode: bool = false
var is_winged_mount: bool = false
var planar_speed_mps: float = 0.0
var walk_ref_speed_mps: float = 2.0
var run_ref_speed_mps: float = 4.6
var sprint_ref_speed_mps: float = 7.6
var is_sprinting: bool = false
var is_grounded: bool = true
var vertical_velocity_mps: float = 0.0
var turn_lean_rad: float = 0.0
var wide_gown_equipped: bool = false
var vault_pose_weight: float = 0.0

# Aiming inputs (relative to character forward -Z)
var aim_relative_yaw_rad: float = 0.0
var aim_pitch_rad: float = 0.0
var bow_aim_target_ws: Vector3 = Vector3.ZERO
var has_bow_aim_target: bool = false

# V12 Hold-to-Charge Melee Coiled Stance State
var _melee_charge_active: bool = false
var _melee_charge_ratio: float = 0.0
var _melee_charge_tier: int = 0
var _melee_charge_is_secondary: bool = false
var last_melee_charge_tier: int = 0
var last_melee_is_secondary: bool = false
var attack_hitstop_active: bool = false

# Point that a lance attack should hit. Without a target the lance points straight ahead.
var melee_aim_target_ws: Vector3 = Vector3.ZERO
var has_melee_aim_target: bool = false
var _lance_pose: LanceAttackPose = LanceAttackPose.new()
var _footwork: CombatFootworkPose = CombatFootworkPose.new()
var _charge_pose: ChargeCarryPose = ChargeCarryPose.new()
var _melee_wait_sec: float = 0.0
var _mounted_wait_sec: float = 0.0
var _mounted_waited_sec: float = 0.0
var _mounted_rate: float = 1.0

# Direct deterministic clip preview override (used by headless Gate C audits & fixed-dt 60 FPS video capture)
var deterministic_clip_override: StringName = &""
var deterministic_clip_time_sec: float = 0.0
var fixed_step_dt: float = 0.0

var princess_owner: PrincessCharacter = null
var anim_player: AnimationPlayer = null

# Shared static cache of decoded 22-clip tracks (`clip_name -> Dictionary` of bone tracks)
static var _shared_loaded: bool = false
static var _shared_anim_library: AnimationLibrary = null
static var _shared_clip_data: Dictionary = {}

var _cached_skel_id: int = 0
var _core_bone_indices: PackedInt32Array = PackedInt32Array()
var _bone_idx_by_name: Dictionary = {}
var _upper_body_weights: Dictionary = {}
var _mounted_onehand_weights: Dictionary = {}
var _mounted_twohand_weights: Dictionary = {}

var _base_state: BaseState = BaseState.LOCOMOTION
var _loco_cycle_u: float = 0.0
var _idle_time_sec: float = 0.0
var _smoothed_speed_mps: float = 0.0
var _smoothed_sprint_w: float = 0.0
var _was_grounded: bool = true

var _state_clip: StringName = &"anim_idle_poise"
var _state_time_sec: float = 0.0
var _state_blend_w: float = 0.0
var _melee_hit_emitted: bool = false
var _melee_is_heavy: bool = false
var _sword_combo_step: int = 0
var _sword_combo_reset_timer: float = 0.0

# Upper-body bow / mounted combat overlay state
var _bow_state: BowUpperState = BowUpperState.NONE
var _bow_clip: StringName = &""
var _bow_time_sec: float = 0.0
var _bow_blend_w: float = 0.0
var _bow_draw_ratio: float = 0.0

var _mounted_clip: StringName = &""
var _mounted_time_sec: float = 0.0
var _mounted_blend_w: float = 0.0
var _mounted_looping: bool = false
var _mounted_two_handed: bool = false
var _mounted_hit_emitted: bool = false

# AAA Critically-Damped Spring-Damper Pose Inertializer (GDC Gears of War / Ubisoft C1 velocity continuity!)
var _inert_initialized: bool = false
var _inert_pending_snapshot: bool = false
var _inert_half_life: float = 0.11
var _prev_out_rot: Dictionary = {}        # bone_idx -> Quaternion
var _prev_out_angvel: Dictionary = {}     # bone_idx -> Vector3 (axis-angle rad/s)
var _inert_off_vec: Dictionary = {}       # bone_idx -> Vector3 (current rotation vector offset)
var _inert_off_vel: Dictionary = {}       # bone_idx -> Vector3 (current angular velocity offset)
var _prev_out_hips: Vector3 = Vector3.ZERO
var _prev_out_hips_vel: Vector3 = Vector3.ZERO
var _inert_hips_off: Vector3 = Vector3.ZERO
var _inert_hips_vel: Vector3 = Vector3.ZERO
var _prev_loco_band: int = 0              # 0=Idle, 1=Walk, 2=Run, 3=Sprint
# What the inertializer gave before the weapon turned her body
var _prev_unarmed_rot: Dictionary = {}    # bone_idx -> Quaternion
var _prev_unarmed_angvel: Dictionary = {} # bone_idx -> Vector3


static func ensure_library_loaded() -> bool:
	if _shared_loaded and _shared_anim_library != null and not _shared_clip_data.is_empty():
		return true
	if not ResourceLoader.exists(ANIM_LIBRARY_GLB_PATH):
		push_warning("PrincessAnimationController: Missing %s" % ANIM_LIBRARY_GLB_PATH)
		return false
	var pk: PackedScene = ResourceLoader.load(ANIM_LIBRARY_GLB_PATH) as PackedScene
	if pk == null:
		return false
	var inst: Node = pk.instantiate()
	if inst == null:
		return false

	var src_ap: AnimationPlayer = _find_anim_player_recursive(inst)
	if src_ap == null:
		inst.free()
		return false

	_shared_anim_library = AnimationLibrary.new()
	_shared_clip_data.clear()

	var anim_list: PackedStringArray = src_ap.get_animation_list()
	for raw_name: String in anim_list:
		var src_anim: Animation = src_ap.get_animation(raw_name)
		if src_anim == null:
			continue
		var clean_name: String = raw_name
		if clean_name.contains("/"):
			clean_name = clean_name.get_slice("/", clean_name.get_slice_count("/") - 1)
		var dup_anim: Animation = src_anim.duplicate(false) as Animation
		var is_cyc: bool = clean_name in [
			"anim_idle_poise", "anim_walk", "anim_run", "anim_sprint",
			"anim_mount_lance_couched_charge", "anim_bow_aim_hold",
		]
		dup_anim.loop_mode = Animation.LOOP_LINEAR if is_cyc else Animation.LOOP_NONE

		var rot_tracks: Dictionary = {}
		var pos_tracks: Dictionary = {}
		for ti: int in range(dup_anim.get_track_count()):
			var np: NodePath = dup_anim.track_get_path(ti)
			if np.get_subname_count() <= 0:
				continue
			var bname: String = String(np.get_subname(0))
			dup_anim.track_set_path(ti, NodePath("GeneralSkeleton:" + bname))
			var ttype: Animation.TrackType = dup_anim.track_get_type(ti)
			if ttype == Animation.TYPE_ROTATION_3D:
				rot_tracks[bname] = ti
			elif ttype == Animation.TYPE_POSITION_3D:
				pos_tracks[bname] = ti

		_shared_anim_library.add_animation(StringName(clean_name), dup_anim)
		_shared_clip_data[clean_name] = {
			"anim": dup_anim,
			"length": maxf(0.0167, dup_anim.length),
			"loop": is_cyc,
			"rot_tracks": rot_tracks,
			"pos_tracks": pos_tracks,
		}

	inst.free()
	_shared_loaded = not _shared_clip_data.is_empty()
	return _shared_loaded


static func _find_anim_player_recursive(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for ch: Node in n.get_children():
		var f: AnimationPlayer = _find_anim_player_recursive(ch)
		if f != null:
			return f
	return null


func bind_to_princess(p: PrincessCharacter) -> void:
	princess_owner = p
	ensure_library_loaded()
	if p == null or _shared_anim_library == null:
		return
	var rig: Node3D = p.get_rig_root()
	if rig == null:
		return
	var existing_ap: AnimationPlayer = rig.get_node_or_null("PrincessAnimationPlayer") as AnimationPlayer
	if existing_ap == null:
		existing_ap = AnimationPlayer.new()
		existing_ap.name = "PrincessAnimationPlayer"
		# Callback mode MANUAL so AnimationPlayer stays synced & inspectable without fighting SkeletonModifier3D order!
		existing_ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		rig.add_child(existing_ap)
		if not existing_ap.has_animation_library(&""):
			existing_ap.add_animation_library(&"", _shared_anim_library)
	anim_player = existing_ap


func get_loaded_clip_names() -> PackedStringArray:
	ensure_library_loaded()
	var out: PackedStringArray = PackedStringArray()
	for k: Variant in _shared_clip_data.keys():
		out.append(String(k))
	out.sort()
	return out


func has_clip(clip_name: StringName) -> bool:
	ensure_library_loaded()
	return _shared_clip_data.has(String(clip_name)) or LanceAttackPose.BUILT_CLIPS.has(clip_name)


func get_clip_length(clip_name: StringName) -> float:
	if LanceAttackPose.BUILT_CLIPS.has(clip_name):
		return float(LanceAttackPose.BUILT_CLIPS[clip_name])
	ensure_library_loaded()
	var d: Dictionary = _shared_clip_data.get(String(clip_name), {}) as Dictionary
	return float(d.get("length", 0.5))


func is_dodge_rolling() -> bool:
	return (not is_mounted_mode) and _base_state == BaseState.DODGE_ROLL


func is_in_invulnerable_roll_window() -> bool:
	return is_dodge_rolling() and _state_time_sec <= 0.38


func is_melee_attacking() -> bool:
	if is_mounted_mode:
		return not _mounted_clip.is_empty() and not _mounted_looping and _mounted_blend_w > 0.15
	return _base_state == BaseState.MELEE_ACTION or _melee_charge_active


## True while a swing on foot stands still because it has hit something.
func is_swing_frozen() -> bool:
	return attack_hitstop_active and _base_state == BaseState.MELEE_ACTION and not _melee_charge_active


func get_melee_contact_fraction(clip_name: StringName) -> float:
	return float(MELEE_CONTACT_FRACTIONS.get(clip_name, 0.36))


## Clip of the swing that is running now. Empty without one, and while it is still being charged.
func get_active_melee_clip() -> StringName:
	if _melee_charge_active:
		return &""
	if is_mounted_mode:
		return _mounted_clip if not _mounted_looping else &""
	return _state_clip if _base_state == BaseState.MELEE_ACTION else &""


## How far that swing has run, from 0 to 1.
func get_active_melee_fraction() -> float:
	var clip: StringName = get_active_melee_clip()
	if clip.is_empty():
		return 0.0
	return clampf((_mounted_time_sec if is_mounted_mode else _state_time_sec) / maxf(0.01, get_clip_length(clip)), 0.0, 1.0)


## Seconds until the running swing on foot meets its target, without pauses.
func get_time_to_melee_contact() -> float:
	if is_mounted_mode or _base_state != BaseState.MELEE_ACTION or _melee_hit_emitted:
		return 0.0
	var left_sec: float = get_clip_length(_state_clip) * get_melee_contact_fraction(_state_clip) - _state_time_sec
	return maxf(0.0, left_sec) / (1.24 if last_melee_charge_tier >= 1 else 1.0) + _melee_wait_sec


## Moves her legs for a step towards the target after `wait_sec`, or away from it with a negative distance.
func begin_combat_step(distance_m: float, duration_sec: float, wait_sec: float) -> void:
	_footwork.begin_step(_state_clip, distance_m, duration_sec, wait_sec)


## Lets the swing wait at the end of its wind-up, so that it lands when she has come into reach.
func delay_melee_strike(wait_sec: float) -> void:
	_melee_wait_sec = clampf(wait_sec, 0.0, 0.50)


## Lets a mounted swing land after `sec`, when the mount has carried her to the target. With a target that is too far away,
## gone or out of reach, the swing goes on at its own pace.
func meet_mounted_target_in(sec: float) -> void:
	if get_active_melee_clip().is_empty() or not is_mounted_mode or _mounted_hit_emitted:
		return
	var left_sec: float = _get_mounted_contact_left_sec()
	if sec - left_sec > MOUNTED_LONGEST_WAIT_SEC:
		_mounted_wait_sec = 0.0
		_mounted_rate = 1.0
		return
	_mounted_wait_sec = clampf(sec - left_sec, 0.0, maxf(0.0, MOUNTED_LONGEST_WAIT_SEC - _mounted_waited_sec))
	_mounted_rate = clampf(left_sec / maxf(sec, 0.001), 1.0, MOUNTED_FASTEST_RATE)


## Seconds until the running mounted swing meets its target, if it hurries as much as it can.
func get_shortest_mounted_contact_sec() -> float:
	if get_active_melee_clip().is_empty() or not is_mounted_mode or _mounted_hit_emitted:
		return 0.0
	return _get_mounted_contact_left_sec() / MOUNTED_FASTEST_RATE


func _get_mounted_contact_left_sec() -> float:
	var contact_sec: float = get_clip_length(_mounted_clip) * get_melee_contact_fraction(_mounted_clip)
	return maxf(0.0, contact_sec - _mounted_time_sec) / (1.24 if last_melee_charge_tier >= 1 else 1.0)


func _reset_mounted_timing() -> void:
	_mounted_wait_sec = 0.0
	_mounted_waited_sec = 0.0
	_mounted_rate = 1.0


func can_start_melee_attack() -> bool:
	if is_dodge_rolling():
		return false
	if _melee_charge_active:
		return true
	if is_mounted_mode:
		if not _mounted_clip.is_empty() and not _mounted_looping:
			var m_len: float = get_clip_length(_mounted_clip)
			var m_chain_t: float = m_len * float(MELEE_CHAIN_FRACTIONS.get(_mounted_clip, 0.62))
			if not _mounted_hit_emitted or _mounted_time_sec < m_chain_t:
				return false
		return true
	if _base_state == BaseState.MELEE_ACTION:
		var s_len: float = get_clip_length(_state_clip)
		var s_chain_t: float = s_len * float(MELEE_CHAIN_FRACTIONS.get(_state_clip, 0.62))
		if not _melee_hit_emitted or _state_time_sec < s_chain_t:
			return false
	return true


func is_melee_committed() -> bool:
	if is_mounted_mode or _base_state != BaseState.MELEE_ACTION or _melee_charge_active:
		return false
	var s_len: float = get_clip_length(_state_clip)
	var s_chain_t: float = s_len * float(MELEE_CHAIN_FRACTIONS.get(_state_clip, 0.62))
	return (not _melee_hit_emitted) or (_state_time_sec < s_chain_t)


func cancel_melee_recovery() -> bool:
	if is_mounted_mode or _base_state != BaseState.MELEE_ACTION or _melee_charge_active:
		return false
	var s_len: float = get_clip_length(_state_clip)
	var s_chain_t: float = s_len * float(MELEE_CHAIN_FRACTIONS.get(_state_clip, 0.62))
	if not _melee_hit_emitted or _state_time_sec < s_chain_t:
		return false
	var done_c: StringName = _state_clip
	_trigger_inertialize(0.115)
	_base_state = BaseState.LOCOMOTION
	_state_blend_w = 0.0
	last_melee_charge_tier = 0
	action_finished.emit(done_c)
	return true


func is_couched_lance_active() -> bool:
	return is_mounted_mode and _mounted_clip == &"anim_mount_lance_couched_charge" and _mounted_blend_w > 0.20


func is_bow_aiming_or_drawing() -> bool:
	return _bow_state == BowUpperState.DRAWING or _bow_state == BowUpperState.AIM_HOLD


func get_bow_draw_ratio() -> float:
	return _bow_draw_ratio


func is_mounted_right_hand_busy() -> bool:
	return is_mounted_mode and (_mounted_blend_w > 0.08 or _bow_blend_w > 0.08)


func is_mounted_both_hands_busy() -> bool:
	return is_mounted_mode and ((_mounted_two_handed and _mounted_blend_w > 0.08) or _bow_blend_w > 0.08)


func get_mounted_combat_brace_state() -> Vector2:
	## Returns Vector2(side_sign [-1 left, 0 center, +1 right], brace_weight [0..1]) for RiderSeatedModifier3D stirrup bracing!
	if not is_mounted_mode:
		return Vector2.ZERO
	if not deterministic_clip_override.is_empty():
		var ck: String = String(deterministic_clip_override)
		if ck.contains("bow"):
			var b_side: float = clampf(sin(aim_relative_yaw_rad), -1.0, 1.0)
			return Vector2(b_side if absf(b_side) > 0.12 else -0.65, 0.92)
		if ck.contains("sword") or ck.contains("lance"):
			var m_len_d: float = maxf(0.1, get_clip_length(deterministic_clip_override))
			var u_d: float = clampf(deterministic_clip_time_sec / m_len_d, 0.0, 1.0)
			var w_d: float = 0.85 if ck.contains("couched") else sin(u_d * PI)
			var s_d: float = -1.0 if ck.ends_with("_L") else 1.0
			return Vector2(s_d, w_d)
		return Vector2.ZERO
	if _bow_blend_w > 0.08:
		var bs_l: float = clampf(sin(aim_relative_yaw_rad), -1.0, 1.0)
		return Vector2(bs_l if absf(bs_l) > 0.12 else -0.65, _bow_blend_w * 0.92)
	if _mounted_blend_w > 0.08 and not _mounted_clip.is_empty():
		var s_live: float = -1.0 if String(_mounted_clip).ends_with("_L") else 1.0
		return Vector2(s_live, _mounted_blend_w * 0.90)
	return Vector2.ZERO


func _trigger_inertialize(half_life_sec: float = 0.105) -> void:
	if not _inert_initialized:
		return
	_inert_pending_snapshot = true
	_inert_half_life = clampf(half_life_sec, 0.055, 0.22)


static func _quat_to_rotvec(q_in: Quaternion) -> Vector3:
	var q: Quaternion = q_in.normalized()
	if q.w < 0.0:
		q = -q
	var sin_h: float = sqrt(q.x * q.x + q.y * q.y + q.z * q.z)
	if sin_h < 1e-6:
		return Vector3(q.x, q.y, q.z) * 2.0
	var ang: float = 2.0 * atan2(sin_h, q.w)
	return Vector3(q.x, q.y, q.z) * (ang / sin_h)


static func _rotvec_to_quat(rv: Vector3) -> Quaternion:
	var ang: float = rv.length()
	if ang < 1e-6:
		return Quaternion.IDENTITY
	return Quaternion(rv / ang, ang).normalized()


static func _decay_spring_vec(x: Vector3, v: Vector3, half_life: float, dt: float) -> Array[Vector3]:
	## Exact analytical critically-damped spring-damper decay (zero overshoot, C1 continuous velocity!)
	var wn: float = 0.69314718 * 2.0 / maxf(0.02, half_life)
	var j1: Vector3 = v + x * wn
	var e_fac: float = exp(-wn * dt)
	var x_new: Vector3 = (x + j1 * dt) * e_fac
	var v_new: Vector3 = (v - j1 * (wn * dt)) * e_fac
	if x_new.length_squared() < 1e-9 and v_new.length_squared() < 1e-9:
		return [Vector3.ZERO, Vector3.ZERO]
	return [x_new, v_new]


func _apply_inertialized_full_pose(skel: Skeleton3D, target_rot: Dictionary, target_hips: Vector3, dt: float) -> void:
	if not _inert_initialized:
		_inert_initialized = true
		_prev_out_hips = target_hips
		_prev_out_hips_vel = Vector3.ZERO
		_inert_hips_off = Vector3.ZERO
		_inert_hips_vel = Vector3.ZERO
		for bi: int in _core_bone_indices:
			var qt: Quaternion = target_rot[bi] as Quaternion
			_prev_out_rot[bi] = qt
			_prev_out_angvel[bi] = Vector3.ZERO
			_inert_off_vec[bi] = Vector3.ZERO
			_inert_off_vel[bi] = Vector3.ZERO
		_apply_full_pose_to_skeleton(skel, target_rot, target_hips)
		return

	if _inert_pending_snapshot:
		_inert_pending_snapshot = false
		_inert_hips_off = _prev_out_hips - target_hips
		_inert_hips_vel = _prev_out_hips_vel.limit_length(1.4)
		for bi: int in _core_bone_indices:
			var q_old: Quaternion = _prev_out_rot.get(bi, target_rot[bi]) as Quaternion
			var q_new: Quaternion = target_rot[bi] as Quaternion
			var dq_snap: Quaternion = (q_old * q_new.inverse()).normalized()
			_inert_off_vec[bi] = _quat_to_rotvec(dq_snap)
			_inert_off_vel[bi] = (_prev_out_angvel.get(bi, Vector3.ZERO) as Vector3).limit_length(9.0)
		_finish_body_spin(int(_bone_idx_by_name.get("Hips", -1)))

	var hp_dec: Array[Vector3] = _decay_spring_vec(_inert_hips_off, _inert_hips_vel, _inert_half_life, dt)
	_inert_hips_off = hp_dec[0]
	_inert_hips_vel = hp_dec[1]
	var final_hips: Vector3 = target_hips + _inert_hips_off
	_prev_out_hips_vel = ((final_hips - _prev_out_hips) / maxf(0.004, dt)).limit_length(3.2)
	_prev_out_hips = final_hips

	var inv_dt: float = 1.0 / maxf(0.004, dt)
	var final_rot: Dictionary = {}
	for bi: int in _core_bone_indices:
		var qt_b: Quaternion = target_rot[bi] as Quaternion
		var ov: Vector3 = _inert_off_vec.get(bi, Vector3.ZERO) as Vector3
		var vv: Vector3 = _inert_off_vel.get(bi, Vector3.ZERO) as Vector3
		var q_fin: Quaternion = qt_b
		if ov.length_squared() > 1e-8 or vv.length_squared() > 1e-8:
			var dec_b: Array[Vector3] = _decay_spring_vec(ov, vv, _inert_half_life, dt)
			_inert_off_vec[bi] = dec_b[0]
			_inert_off_vel[bi] = dec_b[1]
			q_fin = (_rotvec_to_quat(dec_b[0]) * qt_b).normalized()
		var q_prev: Quaternion = _prev_out_rot.get(bi, q_fin) as Quaternion
		_prev_out_angvel[bi] = (_quat_to_rotvec((q_fin * q_prev.inverse()).normalized()) * inv_dt).limit_length(18.0)
		_prev_out_rot[bi] = q_fin
		final_rot[bi] = q_fin

	_apply_full_pose_to_skeleton(skel, final_rot, final_hips)


## A body that is still spinning goes on around the short rest of the turn instead of unwinding a long part of it.
func _finish_body_spin(hips_bi: int) -> void:
	var off: Vector3 = _inert_off_vec.get(hips_bi, Vector3.ZERO) as Vector3
	if off.length() > BODY_SPIN_MIN_RAD and off.dot(_inert_off_vel[hips_bi] as Vector3) > 0.0:
		_inert_off_vec[hips_bi] = off - off.normalized() * TAU


func _apply_horizon_gaze_stabilization(skel: Skeleton3D, weight: float) -> void:
	## AAA Vestibulo-Ocular Gaze Stabilization: counter-damps 58% of Chest pitch/roll wobble on Neck + Head
	## so the Princess's eyes glide smoothly along the horizon instead of bobbing rigidly with Chest!
	if weight <= 0.01:
		return
	var chest_bi: int = int(_bone_idx_by_name.get("Chest", -1))
	var neck_bi: int = int(_bone_idx_by_name.get("Neck", -1))
	var head_bi: int = int(_bone_idx_by_name.get("Head", -1))
	if chest_bi < 0 or head_bi < 0:
		return
	var ch_g: Basis = skel.get_bone_global_pose(chest_bi).basis.orthonormalized()
	var ch_r: Basis = skel.get_bone_global_rest(chest_bi).basis.orthonormalized()
	var ch_delta_e: Vector3 = (ch_g * ch_r.inverse()).get_euler()
	var corr_pitch: float = clampf(-ch_delta_e.x * 0.56 * weight, -0.26, 0.26)
	var corr_roll: float = clampf(-ch_delta_e.z * 0.58 * weight, -0.22, 0.22)
	var q_corr_n: Quaternion = (Quaternion(Vector3.RIGHT, corr_pitch * 0.42) * Quaternion(Vector3.FORWARD, corr_roll * 0.42)).normalized()
	var q_corr_h: Quaternion = (Quaternion(Vector3.RIGHT, corr_pitch * 0.58) * Quaternion(Vector3.FORWARD, corr_roll * 0.58)).normalized()
	for pair: Array in [[neck_bi, q_corr_n], [head_bi, q_corr_h]]:
		var b_i: int = int(pair[0])
		if b_i < 0:
			continue
		var q_c: Quaternion = pair[1] as Quaternion
		var p_i: int = skel.get_bone_parent(b_i)
		var par_gb: Basis = skel.get_bone_global_pose(p_i).basis.orthonormalized() if p_i >= 0 else Basis.IDENTITY
		var cur_gb: Basis = skel.get_bone_global_pose(b_i).basis.orthonormalized()
		var new_gb: Basis = (Basis(q_c) * cur_gb).orthonormalized()
		skel.set_bone_pose_rotation(b_i, (par_gb.inverse() * new_gb).orthonormalized().get_rotation_quaternion().normalized())


func reset_locomotion_state() -> void:
	cancel_melee_attack()
	_lance_pose.reset()
	planar_speed_mps = 0.0
	vertical_velocity_mps = 0.0
	is_grounded = true
	is_sprinting = false
	turn_lean_rad = 0.0
	vault_pose_weight = 0.0
	_base_state = BaseState.LOCOMOTION
	_smoothed_speed_mps = 0.0
	_smoothed_sprint_w = 0.0
	_state_blend_w = 0.0
	_bow_state = BowUpperState.NONE
	_bow_blend_w = 0.0
	_bow_draw_ratio = 0.0
	_mounted_clip = &""
	_mounted_blend_w = 0.0
	_mounted_looping = false
	_was_grounded = true
	attack_hitstop_active = false
	_inert_initialized = false
	_inert_pending_snapshot = false
	_prev_unarmed_rot.clear()
	_prev_unarmed_angvel.clear()
	_prev_loco_band = 0


func trigger_jump() -> void:
	if is_mounted_mode or _base_state == BaseState.DODGE_ROLL:
		return
	if not _melee_charge_active: # only her legs jump, and the weapon stays raised
		cancel_melee_attack()
	_trigger_inertialize(0.085)
	_base_state = BaseState.JUMP_ANTICIPATION
	_state_clip = &"anim_jump_anticipation"
	_state_time_sec = 0.0
	_state_blend_w = 1.0


func is_melee_charging() -> bool:
	return _melee_charge_active


func get_melee_charge_ratio() -> float:
	return _melee_charge_ratio if _melee_charge_active else 0.0


func begin_melee_charge(weapon_id: StringName, is_secondary: bool, flank_right: bool = true) -> bool:
	cancel_bow_aim()
	if not is_mounted_mode and _base_state == BaseState.DODGE_ROLL:
		return false
	var clip_n: StringName = &"anim_sword_heavy_lunge" if is_secondary else &"anim_sword_slash_3"
	if weapon_id == &"wooden_lance":
		if is_mounted_mode:
			clip_n = &"anim_mount_lance_couched_charge" if is_secondary else &"anim_mount_lance_jab"
		else:
			clip_n = LanceAttackPose.SWEEP_CLIP if is_secondary else LanceAttackPose.HEAVY_CLIP
	elif is_mounted_mode:
		clip_n = (&"anim_sky_mount_sword_strike_R" if flank_right else &"anim_sky_mount_sword_strike_L") if is_winged_mount else (&"anim_mount_sword_sweep_R" if flank_right else &"anim_mount_sword_sweep_L")
		if not has_clip(clip_n):
			clip_n = &"anim_mount_sword_sweep_R" if flank_right else &"anim_mount_sword_sweep_L"

	if not has_clip(clip_n):
		return false
	_melee_charge_active = true
	_melee_wait_sec = 0.0
	_footwork.stop()
	_melee_charge_ratio = 0.0
	_melee_charge_tier = 0
	_melee_charge_is_secondary = is_secondary
	last_melee_charge_tier = 0
	last_melee_is_secondary = is_secondary
	if is_mounted_mode:
		_mounted_clip = clip_n
		_mounted_time_sec = 0.0
		_reset_mounted_timing()
		_mounted_looping = false
		_mounted_two_handed = false
		_mounted_hit_emitted = false
		_melee_is_heavy = true
	else:
		_trigger_inertialize(0.085)
		if _base_state == BaseState.MELEE_ACTION:
			_base_state = BaseState.LOCOMOTION
			_state_blend_w = 0.0
		_charge_pose.begin(self, clip_n)
		_melee_is_heavy = true
	return true


func update_melee_charge(charge_ratio: float, charge_tier: int) -> void:
	_melee_charge_ratio = clampf(charge_ratio, 0.0, 1.0)
	_melee_charge_tier = clampi(charge_tier, 0, 2)
	if _melee_charge_active and _melee_charge_tier >= 2:
		_wind_up_whirl()


## The full charge of the sword is a whirl. As soon as she has it, she lowers the raised sword and winds up for the turn.
func _wind_up_whirl() -> void:
	if is_mounted_mode or _charge_pose.clip != &"anim_sword_slash_3":
		return
	_trigger_inertialize(0.110)
	_charge_pose.change_clip(LanceAttackPose.WHIRL_CLIP, 0.0)


func release_melee_charge(charge_tier: int, is_secondary: bool) -> void:
	if not _melee_charge_active:
		return
	_melee_charge_active = false
	last_melee_charge_tier = clampi(charge_tier, 0, 2)
	last_melee_is_secondary = is_secondary
	_melee_is_heavy = (charge_tier >= 1) or is_secondary
	if charge_tier >= 2 and not is_mounted_mode:
		if _charge_pose.clip == LanceAttackPose.SWEEP_CLIP:
			var wound: float = _charge_pose.time_sec / get_clip_length(LanceAttackPose.SWEEP_CLIP)
			_charge_pose.change_clip(LanceAttackPose.WHEEL_CLIP, wound * get_clip_length(LanceAttackPose.WHEEL_CLIP))
		else:
			_wind_up_whirl()
	if not is_mounted_mode:
		var is_in_jump: bool = _base_state != BaseState.LOCOMOTION
		_charge_pose.let_go(_state_clip if is_in_jump else &"", _state_time_sec, _state_blend_w)
		_base_state = BaseState.MELEE_ACTION
		_state_clip = _charge_pose.clip
		_state_time_sec = _charge_pose.time_sec
		_state_blend_w = 1.0
		_melee_hit_emitted = false
	if is_mounted_mode and is_winged_mount and String(_mounted_clip).contains("sword"):
		var s_f: float = -1.0 if String(_mounted_clip).ends_with("_L") else 1.0
		strike_wing_bank_requested.emit(s_f, 0.42)


func cancel_melee_charge() -> void:
	if _melee_charge_active:
		cancel_melee_attack()


## Breaks off a charge or a swing at any moment. Nothing of it hits any more.
func cancel_melee_attack() -> void:
	var was_charging: bool = _melee_charge_active
	_melee_charge_active = false
	_melee_charge_ratio = 0.0
	_melee_charge_tier = 0
	_melee_wait_sec = 0.0
	last_melee_charge_tier = 0
	last_melee_is_secondary = false
	_footwork.stop()
	_charge_pose.stop()
	_reset_mounted_timing()
	if is_mounted_mode:
		_mounted_clip = &""
		_mounted_looping = false
		_mounted_blend_w = 0.0
	elif _base_state == BaseState.MELEE_ACTION:
		_trigger_inertialize(0.095)
		_base_state = BaseState.LOCOMOTION
		_state_blend_w = 0.0
	elif was_charging:
		_trigger_inertialize(0.095)


func trigger_dodge_roll() -> bool:
	if is_mounted_mode or not is_grounded or _base_state == BaseState.DODGE_ROLL:
		return false
	# Cancel melee charge, melee recovery, or bow draw cleanly into evasive combat roll with C1 inertial momentum!
	cancel_melee_attack()
	cancel_bow_aim()
	_trigger_inertialize(0.095)
	_base_state = BaseState.DODGE_ROLL
	_state_clip = &"anim_dodge_roll"
	_state_time_sec = 0.0
	_state_blend_w = 1.0
	return true


func trigger_sword_attack(is_heavy: bool, flank_right: bool = true) -> bool:
	cancel_bow_aim()
	if is_mounted_mode:
		var m_clip: StringName = &"anim_mount_sword_sweep_R" if flank_right else &"anim_mount_sword_sweep_L"
		if is_winged_mount:
			var sky_c: StringName = &"anim_sky_mount_sword_strike_R" if flank_right else &"anim_sky_mount_sword_strike_L"
			if has_clip(sky_c):
				m_clip = sky_c
			strike_wing_bank_requested.emit(1.0 if flank_right else -1.0, 0.36)
		return _start_mounted_action(m_clip, false, false, is_heavy)
	if _base_state == BaseState.DODGE_ROLL:
		return false
	# From one slash straight into the next the blend has to be over before the blade arrives.
	_trigger_inertialize(0.055 if _base_state == BaseState.MELEE_ACTION else 0.085)
	var d_clip: StringName = &"anim_sword_heavy_lunge"
	if not is_heavy:
		if _sword_combo_step == 0:
			d_clip = &"anim_sword_slash_1"
		elif _sword_combo_step == 1:
			d_clip = &"anim_sword_slash_2"
		else:
			d_clip = &"anim_sword_slash_3"
		_sword_combo_step = (_sword_combo_step + 1) % 3
		_sword_combo_reset_timer = 1.15
	else:
		_sword_combo_step = 0
	return _start_dismounted_melee(d_clip, is_heavy)


func trigger_lance_attack(is_heavy: bool) -> bool:
	cancel_bow_aim()
	if is_mounted_mode:
		if is_heavy:
			set_mounted_couched_lance(true)
			return true
		return _start_mounted_action(&"anim_mount_lance_jab", false, false, false)
	if _base_state == BaseState.DODGE_ROLL:
		return false
	_trigger_inertialize(0.090)
	var l_clip: StringName = &"anim_lance_charge_thrust" if is_heavy else &"anim_lance_thrust_combo"
	return _start_dismounted_melee(l_clip, is_heavy)


func set_mounted_couched_lance(active_hold: bool) -> void:
	if not is_mounted_mode:
		if _mounted_clip == &"anim_mount_lance_couched_charge":
			_mounted_looping = false
			_mounted_clip = &""
		return
	if active_hold:
		if _mounted_clip != &"anim_mount_lance_couched_charge":
			_mounted_clip = &"anim_mount_lance_couched_charge"
			_mounted_time_sec = 0.0
			_reset_mounted_timing()
			_mounted_looping = true
			_mounted_two_handed = false
			_mounted_hit_emitted = false
	else:
		if _mounted_clip == &"anim_mount_lance_couched_charge":
			_mounted_looping = false


func begin_bow_draw() -> void:
	if not is_mounted_mode and _base_state == BaseState.DODGE_ROLL:
		return
	if _bow_state == BowUpperState.DRAWING or _bow_state == BowUpperState.AIM_HOLD:
		return
	_mounted_clip = &""
	_mounted_looping = false
	_bow_state = BowUpperState.DRAWING
	_bow_clip = &"anim_bow_draw"
	_bow_time_sec = 0.0
	_bow_draw_ratio = 0.0


func release_bow_shot() -> bool:
	if _bow_state != BowUpperState.DRAWING and _bow_state != BowUpperState.AIM_HOLD:
		return false
	var fired_ratio: float = clampf(maxf(0.35, _bow_draw_ratio), 0.35, 1.0)
	_bow_state = BowUpperState.RELEASING
	_bow_clip = &"anim_bow_release"
	_bow_time_sec = 0.0
	bow_arrow_released.emit(aim_relative_yaw_rad, aim_pitch_rad, fired_ratio)
	return true


func cancel_bow_aim() -> void:
	_bow_state = BowUpperState.NONE
	_bow_draw_ratio = 0.0
	if princess_owner != null and is_instance_valid(princess_owner) and princess_owner._equipped_weapon_id == &"wooden_bow":
		princess_owner.set_bow_draw_state(0.0, false)


func _start_dismounted_melee(clip_n: StringName, is_heavy: bool) -> bool:
	if not has_clip(clip_n):
		return false
	_melee_wait_sec = 0.0
	_footwork.stop()
	_charge_pose.stop()
	_base_state = BaseState.MELEE_ACTION
	_state_clip = clip_n
	_state_time_sec = 0.0
	_state_blend_w = 1.0
	_melee_hit_emitted = false
	_melee_is_heavy = is_heavy
	return true


func _start_mounted_action(clip_n: StringName, looping: bool, two_handed: bool, is_heavy: bool) -> bool:
	if not has_clip(clip_n):
		return false
	_mounted_clip = clip_n
	_mounted_time_sec = 0.0
	_reset_mounted_timing()
	_mounted_looping = looping
	_mounted_two_handed = two_handed
	_mounted_hit_emitted = false
	_melee_is_heavy = is_heavy
	return true


func _cache_skeleton_bones(skel: Skeleton3D) -> void:
	if skel.get_instance_id() == _cached_skel_id:
		return
	_cached_skel_id = skel.get_instance_id()
	_core_bone_indices.clear()
	_bone_idx_by_name.clear()
	_upper_body_weights.clear()
	_mounted_onehand_weights.clear()
	_mounted_twohand_weights.clear()

	for bi: int in range(skel.get_bone_count()):
		var bn: String = skel.get_bone_name(bi)
		if bn.begins_with("Skirt_") or bn.begins_with("Cape_"):
			continue
		_core_bone_indices.append(bi)
		_bone_idx_by_name[bn] = bi

		var is_l_arm: bool = bn.begins_with("LeftShoulder") or bn.begins_with("LeftUpperArm") or bn.begins_with("LeftLowerArm") or bn.begins_with("LeftHand") or bn.begins_with("LeftThumb") or bn.begins_with("LeftIndex") or bn.begins_with("LeftMiddle") or bn.begins_with("LeftRing") or bn.begins_with("LeftLittle")
		var is_r_arm: bool = bn.begins_with("RightShoulder") or bn.begins_with("RightUpperArm") or bn.begins_with("RightLowerArm") or bn.begins_with("RightHand") or bn.begins_with("RightThumb") or bn.begins_with("RightIndex") or bn.begins_with("RightMiddle") or bn.begins_with("RightRing") or bn.begins_with("RightLittle")
		if bn == "Spine":
			_upper_body_weights[bi] = 0.35
			_mounted_onehand_weights[bi] = 0.28
			_mounted_twohand_weights[bi] = 0.38
		elif bn == "Chest":
			_upper_body_weights[bi] = 0.78
			_mounted_onehand_weights[bi] = 0.72
			_mounted_twohand_weights[bi] = 0.82
		elif bn in ["UpperChest", "Neck", "Head", "Eye_L", "Eye_R", "Jaw"]:
			_upper_body_weights[bi] = 1.0
			_mounted_onehand_weights[bi] = 1.0
			_mounted_twohand_weights[bi] = 1.0
		elif is_r_arm:
			_upper_body_weights[bi] = 1.0
			_mounted_onehand_weights[bi] = 1.0
			_mounted_twohand_weights[bi] = 1.0
		elif is_l_arm:
			_upper_body_weights[bi] = 1.0
			_mounted_onehand_weights[bi] = 0.0  # LeftHand keeps holding both reins during mounted 1-hand Sword/Lance!
			_mounted_twohand_weights[bi] = 1.0


func _sample_clip_pose(skel: Skeleton3D, clip_key: String, t_sec: float, out_rot: Dictionary, out_hips_pos: Array[Vector3]) -> bool:
	if not _shared_clip_data.has(clip_key):
		return false
	var d: Dictionary = _shared_clip_data[clip_key] as Dictionary
	var anim: Animation = d["anim"] as Animation
	var alen: float = float(d["length"])
	var is_loop: bool = bool(d["loop"])
	var eff_t: float = fposmod(t_sec, alen) if is_loop else clampf(t_sec, 0.0, alen)

	var r_tracks: Dictionary = d["rot_tracks"] as Dictionary
	var p_tracks: Dictionary = d["pos_tracks"] as Dictionary
	for bi: int in _core_bone_indices:
		var bn: String = skel.get_bone_name(bi)
		if r_tracks.has(bn):
			out_rot[bi] = (anim.rotation_track_interpolate(int(r_tracks[bn]), eff_t) as Quaternion).normalized()
		else:
			out_rot[bi] = skel.get_bone_rest(bi).basis.get_rotation_quaternion()
	var hips_bi: int = int(_bone_idx_by_name.get("Hips", -1))
	if p_tracks.has("Hips"):
		out_hips_pos[0] = anim.position_track_interpolate(int(p_tracks["Hips"]), eff_t) as Vector3
	elif hips_bi >= 0:
		out_hips_pos[0] = skel.get_bone_rest(hips_bi).origin
	return true


func _process_modification_with_delta(delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return
	if not ensure_library_loaded():
		return
	_cache_skeleton_bones(skel)

	var dt: float = clampf(fixed_step_dt if fixed_step_dt > 0.0 else (delta if delta > 0.0 else (1.0 / 60.0)), 0.0005, 0.05)

	# 0. Direct Deterministic Preview Override (Gate C Audits & Fixed-Timestep 60 FPS Video Capture)
	if not deterministic_clip_override.is_empty():
		var ckey: String = String(deterministic_clip_override)
		var is_mount_clip: bool = ckey.begins_with("anim_mount_") or ckey.begins_with("anim_sky_mount_")
		var d_rot: Dictionary = {}
		var d_hpos: Array[Vector3] = [Vector3.ZERO]
		if _sample_clip_pose(skel, ckey, deterministic_clip_time_sec, d_rot, d_hpos):
			if is_mount_clip and is_mounted_mode:
				var w_map: Dictionary = _mounted_twohand_weights if ckey.contains("bow") else _mounted_onehand_weights
				_blend_pose_layer_onto_skeleton(skel, d_rot, w_map, 1.0, aim_relative_yaw_rad, aim_pitch_rad, ckey.contains("bow"))
			else:
				_apply_full_pose_to_skeleton(skel, d_rot, d_hpos[0])
			if ckey.contains("bow"):
				_sync_live_bow_string_and_arrow(skel, true)
		return

	if _sword_combo_reset_timer > 0.0:
		_sword_combo_reset_timer = maxf(0.0, _sword_combo_reset_timer - dt)
		if _sword_combo_reset_timer <= 0.0:
			_sword_combo_step = 0

	# =========================================================================
	# MODE B — MOUNTED UPPER-BODY COMBAT OVERLAY (RiderSeatedModifier3D owns seat & stirrups!)
	# =========================================================================
	if is_mounted_mode:
		_step_bow_upper_state(dt, true)
		if _bow_blend_w > 0.005:
			var mb_rot: Dictionary = {}
			var mb_hp: Array[Vector3] = [Vector3.ZERO]
			if _sample_clip_pose(skel, String(_bow_clip), _bow_time_sec, mb_rot, mb_hp):
				_blend_pose_layer_onto_skeleton(skel, mb_rot, _mounted_twohand_weights, _bow_blend_w, aim_relative_yaw_rad, aim_pitch_rad, true)
				_sync_live_bow_string_and_arrow(skel, _bow_state != BowUpperState.RELEASING or _bow_time_sec < 0.06)
			return

		if not _mounted_clip.is_empty():
			var m_len: float = get_clip_length(_mounted_clip)
			if _melee_charge_active:
				# Hold heroic coiled anticipation apex while charging mounted Sword/Lance!
				var hold_t_m: float = m_len * MOUNTED_WOUND_FRACTION
				_mounted_time_sec = minf(hold_t_m, _mounted_time_sec + dt * 1.15)
				_mounted_blend_w = move_toward(_mounted_blend_w, 1.0, dt * 11.0)
			elif not attack_hitstop_active:
				var m_speed: float = (1.24 if last_melee_charge_tier >= 1 else 1.0) * _mounted_rate
				if _mounted_wait_sec > 0.0 and _mounted_time_sec >= m_len * MOUNTED_WOUND_FRACTION - 0.001:
					_mounted_wait_sec = maxf(0.0, _mounted_wait_sec - dt)
					_mounted_waited_sec += dt
				else:
					_mounted_time_sec += dt * m_speed
				if _mounted_looping:
					_mounted_blend_w = move_toward(_mounted_blend_w, 1.0, dt * 8.5)
				else:
					var rem: float = m_len - _mounted_time_sec
					if not _mounted_hit_emitted and _mounted_time_sec >= m_len * get_melee_contact_fraction(_mounted_clip):
						_mounted_hit_emitted = true
						_mounted_rate = 1.0
						melee_hit_frame_reached.emit(_mounted_clip, _melee_is_heavy)
					if rem <= 0.14:
						_mounted_blend_w = clampf(rem / 0.14, 0.0, 1.0)
					else:
						_mounted_blend_w = move_toward(_mounted_blend_w, 1.0, dt * 12.0)
					if _mounted_time_sec >= m_len:
						var done_mc: StringName = _mounted_clip
						_mounted_clip = &""
						_mounted_blend_w = 0.0
						last_melee_charge_tier = 0
						action_finished.emit(done_mc)
		else:
			_mounted_blend_w = move_toward(_mounted_blend_w, 0.0, dt * 8.0)

		if _mounted_blend_w > 0.005 and not _mounted_clip.is_empty():
			var mc_rot: Dictionary = {}
			var mc_hp: Array[Vector3] = [Vector3.ZERO]
			if _sample_clip_pose(skel, String(_mounted_clip), _mounted_time_sec, mc_rot, mc_hp):
				var wm: Dictionary = _mounted_twohand_weights if _mounted_two_handed else _mounted_onehand_weights
				_blend_pose_layer_onto_skeleton(skel, mc_rot, wm, _mounted_blend_w, 0.0, 0.0, false)
		return

	# =========================================================================
	# MODE A — DISMOUNTED FULL-BODY LOCOMOTION, 4-PHASE JUMP, DODGE-ROLL & COMBAT
	# =========================================================================
	_idle_time_sec += dt
	_smoothed_speed_mps = lerpf(_smoothed_speed_mps, planar_speed_mps, minf(1.0, dt * 13.0))
	var target_sp_w: float = 1.0 if (is_sprinting and planar_speed_mps > run_ref_speed_mps * 0.72) else 0.0
	_smoothed_sprint_w = lerpf(_smoothed_sprint_w, target_sp_w, minf(1.0, dt * 10.0))

	# Detect airborne / landing transitions automatically with C1 Inertializer!
	if not is_grounded and _was_grounded and _base_state == BaseState.LOCOMOTION:
		_trigger_inertialize(0.090)
		_base_state = BaseState.JUMP_AIR
		_state_clip = &"anim_jump_takeoff_apex"
		_state_time_sec = 0.08
		_state_blend_w = 1.0
	elif is_grounded and not _was_grounded and _base_state == BaseState.JUMP_AIR:
		_trigger_inertialize(0.095)
		_base_state = BaseState.JUMP_LAND
		_state_clip = &"anim_jump_land_recover"
		_state_time_sec = 0.0
		_state_blend_w = 1.0
	_was_grounded = is_grounded

	var cur_band: int = 0
	if _smoothed_speed_mps >= 0.20:
		# The same limits as in _evaluate_locomotion_4way_blend, or her legs jump when it changes from walk to run and sprint
		if (_smoothed_sprint_w >= SPRINT_MIX_MIN and _smoothed_speed_mps > walk_ref_speed_mps) or _smoothed_speed_mps > run_ref_speed_mps * 1.15:
			cur_band = 3
		elif _smoothed_speed_mps > walk_ref_speed_mps * 1.35:
			cur_band = 2
		else:
			cur_band = 1
	if cur_band != _prev_loco_band and _base_state == BaseState.LOCOMOTION:
		_trigger_inertialize(0.115)
		_prev_loco_band = cur_band

	# 1. Always advance underlying 4-point continuous locomotion blend (Idle <-> Walk <-> Run <-> Sprint)
	var cadence_hz: float = 1.0
	if _smoothed_speed_mps <= walk_ref_speed_mps:
		cadence_hz = lerpf(0.85, 1.0, clampf(_smoothed_speed_mps / maxf(0.2, walk_ref_speed_mps), 0.0, 1.0))
	elif _smoothed_speed_mps <= run_ref_speed_mps:
		var tr: float = (_smoothed_speed_mps - walk_ref_speed_mps) / maxf(0.2, run_ref_speed_mps - walk_ref_speed_mps)
		cadence_hz = lerpf(1.0, 1.0 / 0.70, clampf(tr, 0.0, 1.0))
	else:
		var ts: float = (_smoothed_speed_mps - run_ref_speed_mps) / maxf(0.2, sprint_ref_speed_mps - run_ref_speed_mps)
		cadence_hz = lerpf(1.0 / 0.70, 1.0 / 0.50, clampf(ts, 0.0, 1.0))
	if _smoothed_speed_mps > 0.08 and is_grounded:
		_loco_cycle_u = fposmod(_loco_cycle_u + dt * cadence_hz, 1.0)

	var base_rot: Dictionary = {}
	var base_hpos: Vector3 = _evaluate_locomotion_4way_blend(skel, base_rot)

	# In the frame of the hit she still moves, from the next one on she stands still.
	var is_frozen: bool = is_swing_frozen()

	# 2. Step one-shot agility / melee full-body state & crossfade cleanly over base locomotion
	if _base_state != BaseState.LOCOMOTION:
		var hold_melee_pose: bool = is_frozen
		if _melee_wait_sec > 0.0 and _base_state == BaseState.MELEE_ACTION and not hold_melee_pose:
			if _state_time_sec >= get_clip_length(_state_clip) * LanceAttackPose.get_wound_fraction(_state_clip) - 0.001:
				_melee_wait_sec = maxf(0.0, _melee_wait_sec - dt)
				hold_melee_pose = true
		if not hold_melee_pose:
			_state_time_sec += dt
		var s_len: float = get_clip_length(_state_clip)
		if _base_state == BaseState.JUMP_ANTICIPATION:
			_state_blend_w = 1.0
			if _state_time_sec >= s_len or not is_grounded:
				_trigger_inertialize(0.075)
				_base_state = BaseState.JUMP_AIR
				_state_clip = &"anim_jump_takeoff_apex"
				_state_time_sec = 0.0
		elif _base_state == BaseState.JUMP_AIR:
			_state_blend_w = move_toward(_state_blend_w, 1.0, dt * 14.0)
			if is_grounded and _state_time_sec > 0.12:
				_trigger_inertialize(0.085)
				_base_state = BaseState.JUMP_LAND
				_state_clip = &"anim_jump_land_recover"
				_state_time_sec = 0.0
		elif _base_state == BaseState.JUMP_LAND:
			var rem_l: float = s_len - _state_time_sec
			# Preserve run/sprint flow by crossfading out smoothly into inertialized locomotion!
			var fade_span: float = 0.18 if _smoothed_speed_mps > 1.5 else 0.12
			_state_blend_w = clampf(rem_l / fade_span, 0.0, 1.0) if rem_l < fade_span else 1.0
			if _state_time_sec >= s_len:
				_trigger_inertialize(0.105)
				_base_state = BaseState.LOCOMOTION
				_state_blend_w = 0.0
		elif _base_state == BaseState.DODGE_ROLL:
			var rem_r: float = s_len - _state_time_sec
			_state_blend_w = clampf(rem_r / 0.055, 0.0, 1.0) if rem_r < 0.055 else 1.0
			if _state_time_sec >= s_len:
				_trigger_inertialize(0.120)
				_base_state = BaseState.LOCOMOTION
				_state_blend_w = 0.0
				dodge_roll_finished.emit()
				action_finished.emit(&"anim_dodge_roll")
		elif _base_state == BaseState.MELEE_ACTION:
			_charge_pose.pass_into_swing(0.0 if is_frozen else dt)
			if not hold_melee_pose:
				if last_melee_charge_tier >= 1:
					_state_time_sec += dt * 0.24  # Snappy 1.24x explosive release snap!
				if not _melee_hit_emitted and _state_time_sec >= s_len * get_melee_contact_fraction(_state_clip):
					_melee_hit_emitted = true
					melee_hit_frame_reached.emit(_state_clip, _melee_is_heavy)
				var rem_m: float = s_len - _state_time_sec
				if _state_time_sec < 0.07 and last_melee_charge_tier == 0:
					_state_blend_w = clampf(_state_time_sec / 0.07, 0.25, 1.0)
				elif rem_m < 0.14:
					_state_blend_w = clampf(rem_m / 0.14, 0.0, 1.0)
				else:
					_state_blend_w = 1.0
				if _state_time_sec >= s_len:
					var done_c: StringName = _state_clip
					_trigger_inertialize(0.115)
					_base_state = BaseState.LOCOMOTION
					_state_blend_w = 0.0
					last_melee_charge_tier = 0
					action_finished.emit(done_c)

		if not _melee_charge_active:
			_step_lance_pose(skel, dt, base_rot, base_hpos)
		if _state_blend_w > 0.001:
			var st_rot: Dictionary = {}
			var st_hp: Array[Vector3] = [base_hpos]
			var is_blow: bool = _base_state == BaseState.MELEE_ACTION
			if _sample_blow_pose(skel, _state_clip, _state_time_sec, st_rot, st_hp) if is_blow else _sample_clip_pose(skel, String(_state_clip), _state_time_sec, st_rot, st_hp):
				if is_blow and _charge_pose.get_legs_weight() > 0.0:
					var carried: Dictionary = base_rot.duplicate()
					st_hp[0] = _charge_pose.apply(self, skel, carried, base_hpos, st_rot, st_hp[0])
					st_rot = carried
				for bi: int in _core_bone_indices:
					var qa: Quaternion = base_rot[bi] as Quaternion
					var qb: Quaternion = st_rot[bi] as Quaternion
					base_rot[bi] = qa.slerp(qb, _state_blend_w).normalized()
				base_hpos = base_hpos.lerp(st_hp[0], _state_blend_w)
	elif _lance_pose.is_active() and not _melee_charge_active:
		_step_lance_pose(skel, dt, base_rot, base_hpos)

	# A charge lies over whatever her legs do.
	if _melee_charge_active:
		_charge_pose.hold(self, dt, _melee_charge_ratio)
		_step_lance_pose(skel, dt, base_rot, base_hpos)
		var ch_rot: Dictionary = {}
		var ch_hp: Array[Vector3] = [base_hpos]
		if _sample_blow_pose(skel, _charge_pose.clip, _charge_pose.time_sec, ch_rot, ch_hp):
			base_hpos = _charge_pose.apply(self, skel, base_rot, base_hpos, ch_rot, ch_hp[0])

	# While a blow is frozen, her feet and what is left of an earlier blend stand still as well. Otherwise the blade
	# drifts on through the target.
	var is_swinging: bool = _base_state == BaseState.MELEE_ACTION
	var pose_dt: float = 0.0 if is_frozen else dt
	if is_swinging and is_grounded:
		var swing: float = _state_time_sec / maxf(0.01, get_clip_length(_state_clip))
		base_hpos = _footwork.apply(self, skel, pose_dt, _state_clip, swing, get_melee_contact_fraction(_state_clip), last_melee_charge_tier >= 1, base_rot, base_hpos)
	else:
		_footwork.stop()

	var last_rot: Dictionary = _prev_out_rot.duplicate() if _lance_pose.is_active() else {}
	if _inert_pending_snapshot and _lance_pose.goes_on():
		# The weapon keeps turning her body, so that turn is no part of the movement that fades out.
		_prev_out_rot.merge(_prev_unarmed_rot, true)
		_prev_out_angvel.merge(_prev_unarmed_angvel, true)
	_apply_inertialized_full_pose(skel, base_rot, base_hpos, pose_dt)

	# 2b. Vestibulo-Ocular Horizon Gaze Stabilization during upright locomotion & landing (disabled during inverted roll!)
	if _base_state != BaseState.DODGE_ROLL and _smoothed_speed_mps > 0.15:
		_apply_horizon_gaze_stabilization(skel, clampf(_smoothed_speed_mps / 3.5, 0.25, 1.0))

	# 3. Subtle turn-bank lean on Chest & Saddle-Vault straddle blend
	var chest_bi: int = int(_bone_idx_by_name.get("Chest", -1))
	if chest_bi >= 0 and absf(turn_lean_rad) > 0.002 and _base_state == BaseState.LOCOMOTION:
		var qc: Quaternion = skel.get_bone_pose_rotation(chest_bi)
		skel.set_bone_pose_rotation(chest_bi, (qc * Quaternion(Vector3.FORWARD, clampf(turn_lean_rad * 0.45, -0.20, 0.20))).normalized())

	if _lance_pose.is_active():
		_apply_lance_pose(skel, last_rot, dt)
	else:
		_prev_unarmed_rot.clear()

	# 4. Upper-Body Strafe-Archery Blend Layer (walk/strafe in 360° while drawing & firing Wooden Recurve Bow!)
	_step_bow_upper_state(dt, false)
	if _bow_blend_w > 0.005:
		var ub_rot: Dictionary = {}
		var ub_hp: Array[Vector3] = [Vector3.ZERO]
		if _sample_clip_pose(skel, String(_bow_clip), _bow_time_sec, ub_rot, ub_hp):
			_blend_pose_layer_onto_skeleton(skel, ub_rot, _upper_body_weights, _bow_blend_w, aim_relative_yaw_rad, aim_pitch_rad, true)
			_sync_live_bow_string_and_arrow(skel, _bow_state != BowUpperState.RELEASING or _bow_time_sec < 0.06)


## Pose of her whole body in a blow, or in the charge before it
func _sample_blow_pose(skel: Skeleton3D, clip: StringName, time_sec: float, out_rot: Dictionary, out_hips: Array[Vector3]) -> bool:
	if _lance_pose.is_attacking():
		return _lance_pose.sample_body(self, skel, out_rot, out_hips)
	return _sample_clip_pose(skel, String(clip), time_sec, out_rot, out_hips)


## Hands the running lance attack over to its pose layer. `rot` and `hips` are the pose without the attack.
func _step_lance_pose(skel: Skeleton3D, dt: float, rot: Dictionary, hips: Vector3) -> void:
	var weapon: Node3D = _get_posed_weapon()
	if weapon == null:
		_lance_pose.reset()
		return
	var clip: StringName = _charge_pose.clip if _melee_charge_active else (_state_clip if _base_state == BaseState.MELEE_ACTION else &"")
	if not LanceAttackPose.handles(clip):
		clip = &""
	var fraction: float = (_charge_pose.time_sec if _melee_charge_active else _state_time_sec) / maxf(0.01, get_clip_length(clip)) if not clip.is_empty() else 0.0
	_lance_pose.legs_weight = _charge_pose.get_legs_weight()
	var is_dropped: bool = clip.is_empty() and _base_state != BaseState.LOCOMOTION
	_lance_pose.set_attack(clip, fraction, get_melee_contact_fraction(clip), dt, is_dropped)
	if _lance_pose.is_active():
		_lance_pose.capture_carry(skel, rot, hips, weapon.transform, princess_owner._get_socket_transform("weapon_grip_r").origin)


## The weapon moves her body after the inertializer has smoothed the pose. `last_rot` is the final pose of the last frame.
## The inertializer then takes the result over as its own. Otherwise the turn of her body would vanish in a single frame
## when another movement starts in the middle of an attack.
func _apply_lance_pose(skel: Skeleton3D, last_rot: Dictionary, dt: float) -> void:
	var weapon: Node3D = _get_posed_weapon()
	if weapon == null:
		_lance_pose.reset()
		return
	var smoothed: Dictionary = {}
	for bone: StringName in LanceAttackPose.MOVED_BONES:
		var bi: int = int(_bone_idx_by_name.get(String(bone), -1))
		if bi >= 0:
			smoothed[bi] = skel.get_bone_pose_rotation(bi)
	var aim: Vector3 = skel.global_transform.affine_inverse() * melee_aim_target_ws if has_melee_aim_target else LanceAttackPose.AIM_AHEAD
	_lance_pose.apply(skel, weapon.transform, princess_owner._get_socket_transform("weapon_grip_r").origin, aim, 0.25 if has_melee_aim_target else INF)
	for bi: int in smoothed:
		var moved: Quaternion = skel.get_bone_pose_rotation(bi) * (smoothed[bi] as Quaternion).inverse()
		var unarmed: Quaternion = _prev_out_rot[bi] as Quaternion
		_prev_unarmed_angvel[bi] = (_quat_to_rotvec((unarmed * (_prev_unarmed_rot.get(bi, unarmed) as Quaternion).inverse()).normalized()) / maxf(0.004, dt)).limit_length(18.0)
		_prev_unarmed_rot[bi] = unarmed
		var final: Quaternion = (moved * unarmed).normalized()
		var last: Quaternion = last_rot.get(bi, final) as Quaternion
		_prev_out_rot[bi] = final
		_prev_out_angvel[bi] = (_quat_to_rotvec((final * last.inverse()).normalized()) / maxf(0.004, dt)).limit_length(18.0)


func _get_posed_weapon() -> Node3D:
	if princess_owner == null or not is_instance_valid(princess_owner):
		return null
	if not princess_owner.get_equipped_training_weapon_id() in [&"wooden_lance", &"wooden_sword"]:
		return null
	return princess_owner.get_equipped_training_weapon_node()


func _evaluate_locomotion_4way_blend(skel: Skeleton3D, out_rot: Dictionary) -> Vector3:
	var spd: float = _smoothed_speed_mps
	var rot_a: Dictionary = {}
	var rot_b: Dictionary = {}
	var hp_a: Array[Vector3] = [Vector3.ZERO]
	var hp_b: Array[Vector3] = [Vector3.ZERO]
	var w: float = 0.0

	if spd < 0.06:
		_sample_clip_pose(skel, "anim_idle_poise", _idle_time_sec, out_rot, hp_a)
		return hp_a[0]
	elif spd <= walk_ref_speed_mps:
		w = clampf(spd / maxf(0.1, walk_ref_speed_mps), 0.0, 1.0)
		_sample_clip_pose(skel, "anim_idle_poise", _idle_time_sec, rot_a, hp_a)
		_sample_clip_pose(skel, "anim_walk", _loco_cycle_u * get_clip_length(&"anim_walk"), rot_b, hp_b)
	elif spd <= run_ref_speed_mps and _smoothed_sprint_w < SPRINT_MIX_MIN:
		w = clampf((spd - walk_ref_speed_mps) / maxf(0.1, run_ref_speed_mps - walk_ref_speed_mps), 0.0, 1.0)
		_sample_clip_pose(skel, "anim_walk", _loco_cycle_u * get_clip_length(&"anim_walk"), rot_a, hp_a)
		_sample_clip_pose(skel, "anim_run", _loco_cycle_u * get_clip_length(&"anim_run"), rot_b, hp_b)
	else:
		var spd_w: float = clampf((spd - run_ref_speed_mps) / maxf(0.1, sprint_ref_speed_mps - run_ref_speed_mps), 0.0, 1.0)
		w = maxf(spd_w, _smoothed_sprint_w)
		_sample_clip_pose(skel, "anim_run", _loco_cycle_u * get_clip_length(&"anim_run"), rot_a, hp_a)
		_sample_clip_pose(skel, "anim_sprint", _loco_cycle_u * get_clip_length(&"anim_sprint"), rot_b, hp_b)

	# Keep wide ballgowns graceful by slightly moderating hip flexion amplitude toward rest
	for bi: int in _core_bone_indices:
		var qa: Quaternion = rot_a[bi] as Quaternion
		var qb: Quaternion = rot_b[bi] as Quaternion
		var q_mix: Quaternion = qa.slerp(qb, w).normalized()
		if wide_gown_equipped:
			var bn: String = skel.get_bone_name(bi)
			if bn == "LeftUpperLeg" or bn == "RightUpperLeg":
				q_mix = skel.get_bone_rest(bi).basis.get_rotation_quaternion().slerp(q_mix, 0.84).normalized()
		out_rot[bi] = q_mix
	return hp_a[0].lerp(hp_b[0], w)


func _step_bow_upper_state(dt: float, mounted_parthian: bool) -> void:
	if _bow_state == BowUpperState.NONE:
		_bow_blend_w = move_toward(_bow_blend_w, 0.0, dt * 8.0)
		_bow_draw_ratio = 0.0
		return

	_bow_time_sec += dt
	if _bow_state == BowUpperState.DRAWING:
		_bow_blend_w = move_toward(_bow_blend_w, 1.0, dt * 11.0)
		var d_len: float = get_clip_length(&"anim_bow_draw")
		_bow_draw_ratio = clampf(_bow_time_sec / maxf(0.05, d_len), 0.0, 1.0)
		if _bow_time_sec >= d_len:
			_bow_state = BowUpperState.AIM_HOLD
			_bow_clip = &"anim_bow_aim_hold"
			_bow_time_sec = 0.0
			_bow_draw_ratio = 1.0
	elif _bow_state == BowUpperState.AIM_HOLD:
		_bow_blend_w = move_toward(_bow_blend_w, 1.0, dt * 11.0)
		_bow_draw_ratio = 1.0
	elif _bow_state == BowUpperState.RELEASING:
		var r_len: float = get_clip_length(&"anim_bow_release")
		_bow_draw_ratio = clampf(1.0 - (_bow_time_sec / maxf(0.05, r_len * 0.45)), 0.0, 1.0)
		var rem: float = r_len - _bow_time_sec
		_bow_blend_w = clampf(rem / 0.12, 0.0, 1.0) if rem < 0.12 else 1.0
		if _bow_time_sec >= r_len:
			_bow_state = BowUpperState.NONE
			_bow_blend_w = 0.0
			_bow_draw_ratio = 0.0
			if princess_owner != null and is_instance_valid(princess_owner):
				princess_owner.set_bow_draw_state(0.0, false)
			action_finished.emit(&"anim_mount_bow_parthian_aim_release" if mounted_parthian else &"anim_bow_release")


func _apply_full_pose_to_skeleton(skel: Skeleton3D, rot_map: Dictionary, hips_pos: Vector3) -> void:
	for bi: int in _core_bone_indices:
		if rot_map.has(bi):
			skel.set_bone_pose_rotation(bi, rot_map[bi] as Quaternion)
	var hips_bi: int = int(_bone_idx_by_name.get("Hips", -1))
	if hips_bi >= 0:
		skel.set_bone_pose_position(hips_bi, hips_pos)


func _blend_pose_layer_onto_skeleton(
	skel: Skeleton3D,
	layer_rot: Dictionary,
	bone_weights: Dictionary,
	master_weight: float,
	aim_yaw: float,
	aim_pitch: float,
	apply_aim_offset: bool
) -> void:
	for k: Variant in bone_weights.keys():
		var bi: int = int(k)
		var bw: float = clampf(float(bone_weights[bi]) * master_weight, 0.0, 1.0)
		if bw <= 0.001 or not layer_rot.has(bi):
			continue
		var cur_q: Quaternion = skel.get_bone_pose_rotation(bi)
		var tgt_q: Quaternion = layer_rot[bi] as Quaternion
		skel.set_bone_pose_rotation(bi, cur_q.slerp(tgt_q, bw).normalized())

	# 360-deg Parthian / Strafe-Aim Waist & Chest Rotation in Skeleton Global Space!
	if apply_aim_offset and (absf(aim_yaw) > 0.002 or absf(aim_pitch) > 0.002):
		var max_yaw_deg: float = 125.0 if is_mounted_mode else 145.0
		var clamped_yaw: float = clampf(aim_yaw, deg_to_rad(-max_yaw_deg), deg_to_rad(max_yaw_deg)) * master_weight
		var clamped_pitch: float = clampf(aim_pitch, deg_to_rad(-34.0), deg_to_rad(42.0)) * master_weight
		var spine_chain: Array[Array] = [
			["Spine", 0.25],
			["Chest", 0.40],
			["UpperChest", 0.35],
		]
		for pair: Array in spine_chain:
			var s_bi: int = int(_bone_idx_by_name.get(String(pair[0]), -1))
			if s_bi < 0:
				continue
			var frac: float = float(pair[1])
			var gp: Transform3D = skel.get_bone_global_pose(s_bi)
			var w_dq: Basis = Basis(Vector3.UP, clamped_yaw * frac) * Basis(Vector3.RIGHT, clamped_pitch * frac)
			var new_gb: Basis = (w_dq * gp.basis).orthonormalized()
			var p_bi: int = skel.get_bone_parent(s_bi)
			var par_gb: Basis = skel.get_bone_global_pose(p_bi).basis if p_bi >= 0 else Basis.IDENTITY
			skel.set_bone_pose_rotation(s_bi, (par_gb.inverse() * new_gb).orthonormalized().get_rotation_quaternion().normalized())


func _sync_live_bow_string_and_arrow(skel: Skeleton3D, show_arrow: bool) -> void:
	if princess_owner == null or not is_instance_valid(princess_owner):
		return
	princess_owner.set_quiver_mounted_posture(is_mounted_mode)
	if princess_owner._equipped_weapon_id != &"wooden_bow":
		return
	var lh_bi: int = int(_bone_idx_by_name.get("LeftHand", -1))
	var rh_bi: int = int(_bone_idx_by_name.get("RightHand", -1))
	var rmid_bi: int = skel.find_bone("RightMiddleIntermediate")
	if lh_bi >= 0 and princess_owner._l_hand_attach != null:
		princess_owner._l_hand_attach.transform = skel.get_bone_global_pose(lh_bi)
		if princess_owner._equipped_weapon_node != null and princess_owner._l_hand_attach.is_inside_tree():
			princess_owner._l_hand_attach.global_transform = skel.global_transform * skel.get_bone_global_pose(lh_bi)
			# V12 Exact Bow-to-Crosshair Alignment: align the Recurve Bow's physical arrow axis (+X_local)
			# dead straight onto `bow_aim_target_ws` so bow riser & nocked arrow ALWAYS point directly at your crosshair!
			var base_w_xf: Transform3D = princess_owner._get_socket_transform("weapon_hand_l")
			princess_owner._equipped_weapon_node.transform = base_w_xf
			if has_bow_aim_target and _bow_blend_w > 0.12:
				var bow_orig_ws: Vector3 = princess_owner._equipped_weapon_node.global_position
				var to_tgt: Vector3 = bow_aim_target_ws - bow_orig_ws
				if to_tgt.length_squared() > 0.25:
					var desired_x: Vector3 = to_tgt.normalized()
					var up_ref: Vector3 = Vector3.UP if absf(desired_x.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
					var desired_z: Vector3 = desired_x.cross(up_ref).normalized()
					var desired_y: Vector3 = desired_z.cross(desired_x).normalized()
					var target_gb: Basis = Basis(desired_x, desired_y, desired_z).orthonormalized()
					var cur_gb: Basis = princess_owner._equipped_weapon_node.global_transform.basis.orthonormalized()
					var align_w: float = smoothstep(0.12, 0.58, _bow_blend_w)
					var blended_gb: Basis = cur_gb.slerp(target_gb, align_w).orthonormalized()
					princess_owner._equipped_weapon_node.global_transform = Transform3D(blended_gb, bow_orig_ws)
	if rh_bi >= 0 and princess_owner._r_hand_attach != null:
		princess_owner._r_hand_attach.transform = skel.get_bone_global_pose(rh_bi)
	var finger_bi: int = rmid_bi if rmid_bi >= 0 else rh_bi
	if finger_bi >= 0:
		var finger_ws: Vector3 = skel.global_transform * skel.get_bone_global_pose(finger_bi).origin
		princess_owner.set_bow_draw_to_world_target(finger_ws, show_arrow)
