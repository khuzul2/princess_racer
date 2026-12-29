class_name PrincessFootLocomotionModifier3D
extends SkeletonModifier3D

# Pose-only 60 Hz procedural anime feminine on-foot locomotion modifier.
# STRICT INVARIANT (AGENTS.md §3.4): Never mutates bone rest transforms on the frozen 99-bone rig.
# Evaluates BEFORE LayeredClothPhysicsModifier3D & AnimeHairPhysicsModifier3D so all 107 Planar-DAT
# skirts/coats and 42 hairstyles automatically drape and billow around stepping thighs.

var planar_speed_mps: float = 0.0
var max_run_speed_mps: float = 6.6
var vertical_velocity_mps: float = 0.0
var is_grounded: bool = true
var turn_lean_rad: float = 0.0
var wide_gown_equipped: bool = false
var vault_pose_weight: float = 0.0

var _phase: float = 0.0
var _idle_time: float = 0.0
var _smoothed_loco_t: float = 0.0
var _smoothed_run_t: float = 0.0
var _smoothed_air_t: float = 0.0
var _landing_compress: float = 0.0
var _was_grounded: bool = true

var _cached_skel_id: int = 0
var _hips: int = -1
var _spine: int = -1
var _chest: int = -1
var _upper_chest: int = -1
var _neck: int = -1
var _head: int = -1
var _l_uleg: int = -1
var _r_uleg: int = -1
var _l_lleg: int = -1
var _r_lleg: int = -1
var _l_foot: int = -1
var _r_foot: int = -1
var _l_toes: int = -1
var _r_toes: int = -1
var _l_uarm: int = -1
var _r_uarm: int = -1
var _l_larm: int = -1
var _r_larm: int = -1
var _l_hand: int = -1
var _r_hand: int = -1
var _l_fingers: PackedInt32Array = PackedInt32Array()
var _r_fingers: PackedInt32Array = PackedInt32Array()


func reset_locomotion_state() -> void:
	planar_speed_mps = 0.0
	vertical_velocity_mps = 0.0
	is_grounded = true
	turn_lean_rad = 0.0
	vault_pose_weight = 0.0
	_smoothed_loco_t = 0.0
	_smoothed_run_t = 0.0
	_smoothed_air_t = 0.0
	_landing_compress = 0.0
	_was_grounded = true


func _cache_bones(skel: Skeleton3D) -> void:
	if skel.get_instance_id() == _cached_skel_id:
		return
	_cached_skel_id = skel.get_instance_id()
	_hips = skel.find_bone("Hips")
	_spine = skel.find_bone("Spine")
	_chest = skel.find_bone("Chest")
	_upper_chest = skel.find_bone("UpperChest")
	_neck = skel.find_bone("Neck")
	_head = skel.find_bone("Head")
	_l_uleg = skel.find_bone("LeftUpperLeg")
	_r_uleg = skel.find_bone("RightUpperLeg")
	_l_lleg = skel.find_bone("LeftLowerLeg")
	_r_lleg = skel.find_bone("RightLowerLeg")
	_l_foot = skel.find_bone("LeftFoot")
	_r_foot = skel.find_bone("RightFoot")
	_l_toes = skel.find_bone("LeftToes")
	_r_toes = skel.find_bone("RightToes")
	_l_uarm = skel.find_bone("LeftUpperArm")
	_r_uarm = skel.find_bone("RightUpperArm")
	_l_larm = skel.find_bone("LeftLowerArm")
	_r_larm = skel.find_bone("RightLowerArm")
	_l_hand = skel.find_bone("LeftHand")
	_r_hand = skel.find_bone("RightHand")
	_l_fingers.clear()
	_r_fingers.clear()
	for f_grp: String in ["Index", "Middle", "Ring", "Little"]:
		for f_seg: String in ["Proximal", "Intermediate", "Distal"]:
			var li: int = skel.find_bone("Left%s%s" % [f_grp, f_seg])
			if li >= 0:
				_l_fingers.append(li)
			var ri: int = skel.find_bone("Right%s%s" % [f_grp, f_seg])
			if ri >= 0:
				_r_fingers.append(ri)


func _process_modification_with_delta(delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return
	_cache_bones(skel)

	var dt: float = clampf(delta if delta > 0.0 else (1.0 / 60.0), 0.0005, 0.05)
	_idle_time += dt

	if is_grounded and not _was_grounded:
		_landing_compress = 1.0
	_was_grounded = is_grounded
	_landing_compress = move_toward(_landing_compress, 0.0, dt * 5.2)

	var target_loco: float = clampf(planar_speed_mps / 1.85, 0.0, 1.0)
	var target_run: float = clampf((planar_speed_mps - 3.1) / maxf(0.5, max_run_speed_mps - 3.1), 0.0, 1.0)
	var target_air: float = 0.0 if is_grounded else 1.0

	var blend_k: float = minf(1.0, dt * 11.5)
	_smoothed_loco_t = lerpf(_smoothed_loco_t, target_loco, blend_k)
	_smoothed_run_t = lerpf(_smoothed_run_t, target_run, blend_k)
	_smoothed_air_t = lerpf(_smoothed_air_t, target_air, minf(1.0, dt * 14.0))

	# Advance gait phase smoothly with stride frequency scaled to speed
	var cadence_hz: float = lerpf(1.45, 2.75, _smoothed_run_t)
	if _smoothed_loco_t > 0.02 and is_grounded:
		_phase = fposmod(_phase + dt * TAU * cadence_hz * (0.42 + 0.58 * _smoothed_loco_t), TAU)

	var s_l: float = sin(_phase)
	var c_l: float = cos(_phase)
	var s_r: float = -s_l
	var c_r: float = -c_l

	# 1. Hips vertical double-bounce, pelvic counter-twist & landing cushion
	if _hips >= 0:
		var rest_hips: Transform3D = skel.get_bone_rest(_hips)
		var stride_bob_y: float = -absf(cos(_phase)) * lerpf(0.020, 0.044, _smoothed_run_t) * _smoothed_loco_t * (1.0 - _smoothed_air_t)
		var land_dip_y: float = -sin(_landing_compress * PI) * 0.045
		var pelvis_yaw: float = s_l * deg_to_rad(lerpf(4.5, 8.5, _smoothed_run_t)) * _smoothed_loco_t * (1.0 - _smoothed_air_t)
		var pelvis_roll: float = c_l * deg_to_rad(2.4) * _smoothed_loco_t * (1.0 - _smoothed_air_t) + clampf(turn_lean_rad * 0.35, -0.18, 0.18)
		skel.set_bone_pose_position(_hips, rest_hips.origin + Vector3(0.0, stride_bob_y + land_dip_y, 0.0))
		var q_hips: Quaternion = Quaternion(Vector3.UP, pelvis_yaw) * Quaternion(Vector3.FORWARD, pelvis_roll)
		skel.set_bone_pose_rotation(_hips, (rest_hips.basis.get_rotation_quaternion() * q_hips).normalized())

	# 2. Spine & Chest noble forward lean + breathing + counter-twist
	var fwd_lean_deg: float = lerpf(1.5, 11.5, _smoothed_run_t) * _smoothed_loco_t + _landing_compress * 5.0
	var breath_rad: float = sin(_idle_time * 2.0) * 0.014 * (1.0 - _smoothed_loco_t * 0.6)
	var counter_yaw: float = -s_l * deg_to_rad(lerpf(3.5, 7.5, _smoothed_run_t)) * _smoothed_loco_t * (1.0 - _smoothed_air_t)
	if _spine >= 0:
		var q_sp: Quaternion = Quaternion(Vector3.RIGHT, deg_to_rad(-fwd_lean_deg * 0.55)) * Quaternion(Vector3.UP, counter_yaw * 0.5)
		skel.set_bone_pose_rotation(_spine, (skel.get_bone_rest(_spine).basis.get_rotation_quaternion() * q_sp).normalized())
	if _chest >= 0:
		var q_ch: Quaternion = Quaternion(Vector3.RIGHT, deg_to_rad(-fwd_lean_deg * 0.45) + breath_rad) * Quaternion(Vector3.UP, counter_yaw * 0.5) * Quaternion(Vector3.FORWARD, clampf(turn_lean_rad * 0.45, -0.22, 0.22))
		skel.set_bone_pose_rotation(_chest, (skel.get_bone_rest(_chest).basis.get_rotation_quaternion() * q_ch).normalized())
	if _head >= 0:
		var head_level_pitch: float = deg_to_rad(fwd_lean_deg * 0.62)
		var idle_sway: float = sin(_idle_time * 1.15) * 0.016 * (1.0 - _smoothed_loco_t)
		var q_hd: Quaternion = Quaternion(Vector3.RIGHT, head_level_pitch) * Quaternion(Vector3.UP, -counter_yaw * 0.35 + idle_sway)
		skel.set_bone_pose_rotation(_head, (skel.get_bone_rest(_head).basis.get_rotation_quaternion() * q_hd).normalized())

	# 3. Legs: Feminine anime stride (+X rotation on UpperLeg swings thigh forward in VRM -Z rig, -X on LowerLeg bends knee back)
	var thigh_amp_deg: float = lerpf(21.0, 39.0, _smoothed_run_t)
	if wide_gown_equipped:
		thigh_amp_deg *= 0.84 # Keep stride graceful inside full bell ballgowns
	var knee_lift_deg: float = lerpf(32.0, 66.0, _smoothed_run_t)
	var stance_knee_deg: float = lerpf(7.0, 14.0, _smoothed_run_t) + _landing_compress * 18.0

	var l_thigh_deg: float = (s_l * thigh_amp_deg + _smoothed_run_t * 5.0) * _smoothed_loco_t
	var r_thigh_deg: float = (s_r * thigh_amp_deg + _smoothed_run_t * 5.0) * _smoothed_loco_t
	var l_swing: float = maxf(0.0, c_l)
	var r_swing: float = maxf(0.0, c_r)
	var l_knee_deg: float = -(stance_knee_deg + l_swing * knee_lift_deg) * _smoothed_loco_t - _landing_compress * 14.0
	var r_knee_deg: float = -(stance_knee_deg + r_swing * knee_lift_deg) * _smoothed_loco_t - _landing_compress * 14.0

	# Airborne / jump pose blend (graceful anime split-tuck leap)
	if _smoothed_air_t > 0.01:
		var vy_norm: float = clampf(vertical_velocity_mps / 5.5, -1.0, 1.0)
		var air_l_thigh: float = lerpf(18.0, 34.0, 0.5 + 0.5 * vy_norm)
		var air_r_thigh: float = lerpf(-8.0, 10.0, 0.5 - 0.5 * vy_norm)
		var air_l_knee: float = lerpf(-42.0, -64.0, 0.5 + 0.5 * vy_norm)
		var air_r_knee: float = lerpf(-28.0, -52.0, 0.5 + 0.5 * vy_norm)
		l_thigh_deg = lerpf(l_thigh_deg, air_l_thigh, _smoothed_air_t)
		r_thigh_deg = lerpf(r_thigh_deg, air_r_thigh, _smoothed_air_t)
		l_knee_deg = lerpf(l_knee_deg, air_l_knee, _smoothed_air_t)
		r_knee_deg = lerpf(r_knee_deg, air_r_knee, _smoothed_air_t)

	# Saddle-vault mid-leap straddle blend
	if vault_pose_weight > 0.01:
		l_thigh_deg = lerpf(l_thigh_deg, 36.0, vault_pose_weight)
		r_thigh_deg = lerpf(r_thigh_deg, 36.0, vault_pose_weight)
		l_knee_deg = lerpf(l_knee_deg, -58.0, vault_pose_weight)
		r_knee_deg = lerpf(r_knee_deg, -58.0, vault_pose_weight)

	var leg_adduct_rad: float = deg_to_rad(-1.6 * (1.0 - vault_pose_weight) + 26.0 * vault_pose_weight)
	if _l_uleg >= 0:
		var qlu: Quaternion = Quaternion(Vector3.RIGHT, deg_to_rad(l_thigh_deg)) * Quaternion(Vector3.FORWARD, leg_adduct_rad)
		skel.set_bone_pose_rotation(_l_uleg, (skel.get_bone_rest(_l_uleg).basis.get_rotation_quaternion() * qlu).normalized())
	if _r_uleg >= 0:
		var qru: Quaternion = Quaternion(Vector3.RIGHT, deg_to_rad(r_thigh_deg)) * Quaternion(Vector3.FORWARD, -leg_adduct_rad)
		skel.set_bone_pose_rotation(_r_uleg, (skel.get_bone_rest(_r_uleg).basis.get_rotation_quaternion() * qru).normalized())
	if _l_lleg >= 0:
		skel.set_bone_pose_rotation(_l_lleg, (skel.get_bone_rest(_l_lleg).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, deg_to_rad(l_knee_deg))).normalized())
	if _r_lleg >= 0:
		skel.set_bone_pose_rotation(_r_lleg, (skel.get_bone_rest(_r_lleg).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, deg_to_rad(r_knee_deg))).normalized())

	# Ankle push-off & toe roll
	var l_ankle_deg: float = (-l_thigh_deg * 0.45 - l_knee_deg * 0.32) * (1.0 - _smoothed_air_t) - 14.0 * _smoothed_air_t
	var r_ankle_deg: float = (-r_thigh_deg * 0.45 - r_knee_deg * 0.32) * (1.0 - _smoothed_air_t) - 18.0 * _smoothed_air_t
	if _l_foot >= 0:
		skel.set_bone_pose_rotation(_l_foot, (skel.get_bone_rest(_l_foot).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, deg_to_rad(clampf(l_ankle_deg, -28.0, 26.0)))).normalized())
	if _r_foot >= 0:
		skel.set_bone_pose_rotation(_r_foot, (skel.get_bone_rest(_r_foot).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, deg_to_rad(clampf(r_ankle_deg, -28.0, 26.0)))).normalized())

	# 4. Dress-aware regal arm drop & counter-phase swing (VRM rest is ~70 deg T-pose -> 54 deg drop = natural 16 deg relaxed poise)
	var base_drop_deg: float = 43.0 if wide_gown_equipped else 54.0
	var arm_swing_amp_deg: float = lerpf(14.0, 32.0, _smoothed_run_t) * _smoothed_loco_t
	var l_arm_swing_rad: float = deg_to_rad(-s_l * arm_swing_amp_deg - 10.0 * _smoothed_air_t + 3.5)
	var r_arm_swing_rad: float = deg_to_rad(-s_r * arm_swing_amp_deg - 10.0 * _smoothed_air_t + 3.5)
	var base_elbow_deg: float = lerpf(12.0, 48.0, _smoothed_run_t * _smoothed_loco_t) + 18.0 * _smoothed_air_t

	if _l_uarm >= 0:
		var q_la: Quaternion = Quaternion(Vector3.FORWARD, deg_to_rad(-base_drop_deg + 8.0 * _smoothed_air_t)) * Quaternion(Vector3.UP, l_arm_swing_rad)
		skel.set_bone_pose_rotation(_l_uarm, (skel.get_bone_rest(_l_uarm).basis.get_rotation_quaternion() * q_la).normalized())
	if _r_uarm >= 0:
		var q_ra: Quaternion = Quaternion(Vector3.FORWARD, deg_to_rad(base_drop_deg - 8.0 * _smoothed_air_t)) * Quaternion(Vector3.UP, -r_arm_swing_rad)
		skel.set_bone_pose_rotation(_r_uarm, (skel.get_bone_rest(_r_uarm).basis.get_rotation_quaternion() * q_ra).normalized())
	if _l_larm >= 0:
		var l_elb: float = base_elbow_deg + maxf(0.0, -s_l) * 14.0 * _smoothed_loco_t
		skel.set_bone_pose_rotation(_l_larm, (skel.get_bone_rest(_l_larm).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, deg_to_rad(l_elb))).normalized())
	if _r_larm >= 0:
		var r_elb: float = base_elbow_deg + maxf(0.0, -s_r) * 14.0 * _smoothed_loco_t
		skel.set_bone_pose_rotation(_r_larm, (skel.get_bone_rest(_r_larm).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, deg_to_rad(-r_elb))).normalized())
	if _l_hand >= 0:
		skel.set_bone_pose_rotation(_l_hand, (skel.get_bone_rest(_l_hand).basis.get_rotation_quaternion() * Quaternion(Vector3.FORWARD, deg_to_rad(-6.0))).normalized())
	if _r_hand >= 0:
		skel.set_bone_pose_rotation(_r_hand, (skel.get_bone_rest(_r_hand).basis.get_rotation_quaternion() * Quaternion(Vector3.FORWARD, deg_to_rad(6.0))).normalized())

	# Soft relaxed anime finger curl (never stiff splayed A-pose fingers)
	var finger_curl_deg: float = lerpf(16.0, 38.0, _smoothed_run_t * _smoothed_loco_t)
	var q_fl: Quaternion = Quaternion(Vector3.FORWARD, deg_to_rad(finger_curl_deg))
	var q_fr: Quaternion = Quaternion(Vector3.FORWARD, deg_to_rad(-finger_curl_deg))
	for fi_l: int in _l_fingers:
		skel.set_bone_pose_rotation(fi_l, (skel.get_bone_rest(fi_l).basis.get_rotation_quaternion() * q_fl).normalized())
	for fi_r: int in _r_fingers:
		skel.set_bone_pose_rotation(fi_r, (skel.get_bone_rest(fi_r).basis.get_rotation_quaternion() * q_fr).normalized())
