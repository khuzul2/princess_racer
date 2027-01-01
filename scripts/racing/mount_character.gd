class_name MountCharacter
extends Node3D

const UBER_SHADER_PATH: String = "res://shaders/anime_toon_uber.gdshader"
const OUTLINE_SHADER_PATH: String = "res://shaders/anime_toon_outline.gdshader"
const IRIS_SHADER_PATH: String = "res://shaders/anime_eye_iris.gdshader"
const SCLERA_SHADER_PATH: String = "res://shaders/anime_eye_sclera.gdshader"
const MOUNT_PATTERN_TEX_PATH: String = "res://assets/mounts/masks/tex_mount_patterns_rgba.png"
const MOUNT_SURFACE_ATLAS_PATH: String = "res://assets/mounts/masks/tex_mount_surface_textures.png"
const MOUNT_PATTERN_ATLAS_PATH: String = "res://assets/mounts/masks/tex_mount_patterns_atlas.png"
const TACK_MASK_TEX_PATH: String = "res://assets/mounts/masks/tex_mount_tack_mask.png"
const TACK_ART_TEX_PATH: String = "res://assets/mounts/masks/%s_tack_%s.png"
const LION_MANE_DETAIL_TEX_PATH: String = "res://assets/mounts/masks/mount_lion_mane_detail.png"
const PONY_MANE_DETAIL_TEX_PATH: String = "res://assets/mounts/masks/mount_pony_mane_detail.png"
const HORSE_MANE_DETAIL_TEX_PATH: String = "res://assets/mounts/masks/mount_horse_mane_detail.png"
const UNICORN_MANE_DETAIL_TEX_PATH: String = "res://assets/mounts/masks/mount_unicorn_mane_detail.png"
const KIRIN_MANE_DETAIL_TEX_PATH: String = "res://assets/mounts/masks/mount_kirin_mane_detail.png"
const COLLAR_DETAIL_TEX_PATH: String = "res://assets/mounts/masks/%s_collar_detail.png"
const EQUINE_MANE_DETAIL_TEX_PATH: String = "res://assets/mounts/masks/tex_equine_mane_detail.png"
const FUR_COLLAR_DETAIL_TEX_PATH: String = "res://assets/mounts/masks/tex_fur_collar_detail.png"
const IRIS_MASK_TEX_PATH: String = "res://assets/characters/princess_base/masks/tex_iris_mask_rgba.png"
## Winged mounts with an animal's eye of their own, not one of the jewel eyes: half width and height of the pupil, place and size of the light in it.
const CLEAN_EYES: Dictionary = {
	"mount_griffin": [Vector2(0.355, 0.355), Vector3(0.28, -0.235, 0.14)],
	"mount_dragon": [Vector2(0.090, 0.36), Vector3(-0.27, -0.12, 0.085)],
	"mount_wyvern": [Vector2(0.090, 0.36), Vector3(-0.27, -0.12, 0.085)],
	"mount_pegasus": [Vector2(0.40, 0.40), Vector3(-0.24, -0.24, 0.20)],
}
## Ways of the live reins on the winged mounts, as two bend points between bit ring and hand: how far the
## first one stands out from the neck, the places of both along the rein, the share of that width at the
## second one, and their heights. Fitted so that no rein comes closer to skin or plates than 6 mm.
const WINGED_REINS: Dictionary = {
	"mount_dragon": [0.099, 0.20, 0.79, 0.228, 0.0, 0.068],
	"mount_wyvern": [0.03, 0.302, 0.712, 0.598, -0.017, 0.11],
	"mount_griffin": [0.153, 0.238, 0.631, 0.257, -0.004, 0.02],
	"mount_pegasus": [0.049, 0.171, 0.945, 1.0, 0.016, -0.2],
	"mount_alicorn": [0.044, 0.129, 0.928, 2.79, -0.021, -0.247],
}
const HAIR_FLOW_TEX_PATH: String = "res://assets/characters/princess_base/masks/tex_hair_strand_flow_rgba.png"
const PRINCESS_CHAR_SCENE_PATH: String = "res://scenes/entities/princess_character.tscn"
const SHEET_MOUNTS: Array[String] = ["mount_pony", "mount_horse", "mount_unicorn", "mount_kirin", "mount_lion"] # built after their approved sheets
const WINGED_HORSES: Array[String] = ["mount_pegasus", "mount_alicorn"] # the same for the two that share the horse's body and hair
const LION_MANE_FLOW: float = 0.095 # metres that the wind of a gallop carries the loosest tips of his mane

## Where the wrist of her left hand is while it holds both reins, above the front of the saddle, and the right hand has sword
## or lance: from SaddleAnchor, for a rider of scale 1.
const ONE_HAND_GRIP: Dictionary = {
	"mount_horse": Vector3(-0.095, 0.25, -0.18),
	"mount_unicorn": Vector3(-0.095, 0.25, -0.18),
	"mount_kirin": Vector3(-0.095, 0.25, -0.18),
	"mount_pony": Vector3(-0.095, 0.27, -0.15),
	"mount_pegasus": Vector3(-0.095, 0.25, -0.18),
	"mount_alicorn": Vector3(-0.095, 0.25, -0.18),
	"mount_griffin": Vector3(-0.095, 0.25, -0.18),
	"mount_dragon": Vector3(-0.095, 0.25, -0.18),
	"mount_wyvern": Vector3(-0.095, 0.25, -0.18),
	"mount_lion": Vector3(-0.095, 0.26, -0.12),
}

## The eye around the iris. On their approved sheets horse and kirin show no white, and the unicorn's is lilac.
const EYE_WHITES: Dictionary = {"mount_horse": Color(0.17, 0.10, 0.075), "mount_unicorn": Color(0.80, 0.72, 0.86), "mount_kirin": Color(0.11, 0.15, 0.13), "mount_lion": Color(0.20, 0.11, 0.07)}

const LEFT_IRIS_UV: Vector4 = Vector4(0.75, 0.50, 0.20, 0.36)
const RIGHT_IRIS_UV: Vector4 = Vector4(0.25, 0.50, 0.20, 0.36)

enum GaitMode {
	IDLE = 0,
	MOVE_SLOW = 1,
	MOVE_FAST = 2,
	SIGNATURE = 3,
}

const GAIT_ANIM_NAMES: PackedStringArray = [
	"anim_idle",
	"anim_move_slow",
	"anim_move_fast",
	"anim_signature",
]

signal mount_loaded(mount_data: MountData)
signal gait_changed(mode: GaitMode)
signal config_applied(config: Dictionary)


class RiderSeatedModifier3D:
	extends SkeletonModifier3D

	var thigh_splay_deg: float = 28.0
	var thigh_pitch_deg: float = 40.0
	var knee_bend_deg: float = -48.0
	var knee_counter_roll: float = 0.32
	var forward_lean_deg: float = 7.0
	var rig_scale: float = 1.0
	# Equestrian foot placement: the BALL of the foot (LeftToes/RightToes bone) rests on the stirrup tread, ball_forward_bias m relative to the iron centre.
	var ball_align: bool = true
	var ball_forward_bias: float = 0.022
	var tread_up_extra: float = 0.0
	var foot_lateral_bias: float = -0.006
	var min_knee_lateral_m: float = 0.0
	# The sole stays on the tread whatever the heel does, and a knee that has to clear the barrel turns about the line from hip to ankle.
	var feet_stay_on_tread: bool = false
	var heel_scale: float = 1.0
	# Half-seat in the gallop: how far the hips rise off the saddle and at most, their own swing, how much of the mount's heave the
	# knees take up, how far the hips move toward the pommel, how far the trunk leans and how much further per metre of heave.
	var gallop_lift_m: float = 0.068
	var gallop_lift_max_m: float = 0.165
	var gallop_swing_m: float = 0.026
	var gallop_absorb: float = 0.85
	var gallop_forward_m: float = 0.042
	var gallop_lean_deg: float = 12.5
	var gallop_fold_deg_per_m: float = 0.0
	var gallop_rock: float = 1.0 # share of the full swing to and fro with every stride
	# true: hips and trunk even out the barrel's movement without a lag, and take up a new gait softly within half a second.
	var steady_trunk: bool = false
	# Trot: false = she gives way at every beat, true = she rises and sits once per stride; share of the heave that she takes up
	# while she is up, and how far the trunk folds as she rises.
	var rising_trot: bool = false
	var trot_absorb: float = 0.72
	var trot_fold_deg: float = 5.5
	# Rearing: how far she folds and slides forward.
	var rear_fold_deg: float = 8.5
	var rear_forward_m: float = 0.072
	var pounce_fold: float = 0.0 # 0 to 1: how far she is in the seat of a leap while the lion pounces
	const BRACE_LEAN_DEG: float = 12.5 # of the trunk while she rises to shoot or strike in a slower gait
	# Trot and jump: share of the full rise out of the saddle, shift of the hips over a fence and how far the trunk folds there.
	var rise_scale: float = 1.0
	var jump_forward_m: float = 0.0
	var jump_fold_deg: float = 11.5

	# V10.1 4-Joint Equestrian Kinetic Suspension (Walk 3-Point Absorption -> Trot Posting -> Gallop/Combat Two-Point Half-Seat + Heels-Down Ankle Spring!)
	var equestrian_active: bool = false
	var equestrian_gait_mode: int = 0
	var equestrian_stride_phase: float = 0.0
	var equestrian_barrel_pitch_rad: float = 0.0
	var equestrian_barrel_heave_m: float = 0.0
	var equestrian_is_flying: bool = false
	var equestrian_combat_brace_side: float = 0.0
	var equestrian_combat_brace_w: float = 0.0
	var equestrian_jump_active: bool = false
	var equestrian_jump_u: float = 0.0
	var _smooth_pelvis_lift: float = 0.0
	var _smooth_pitch_comp: float = 0.0
	var _smooth_heel_l: float = 0.0
	var _smooth_heel_r: float = 0.0
	var _smooth_brace_x: float = 0.0
	var _smooth_lean: float = 0.0
	var _smooth_fwd: float = 0.0
	var _heave_mean: float = 0.0
	var _last_way: int = -1
	var _way_time: float = 0.0

	var stirrup_l_node: Node3D = null
	var stirrup_r_node: Node3D = null
	var rein_grip_l_node: Node3D = null
	var rein_grip_r_node: Node3D = null
	var knee_pole_l_node: Node3D = null
	var knee_pole_r_node: Node3D = null
	var elbow_pole_l_node: Node3D = null
	var elbow_pole_r_node: Node3D = null

	var _cached_skel_id: int = 0
	var _hips: int = -1
	var _spine: int = -1
	var _chest: int = -1
	var _neck: int = -1
	var _head: int = -1
	var _l_uleg: int = -1
	var _r_uleg: int = -1
	var _l_lleg: int = -1
	var _r_lleg: int = -1
	var _l_foot: int = -1
	var _r_foot: int = -1
	var _l_ball_off: Vector3 = Vector3.ZERO
	var _r_ball_off: Vector3 = Vector3.ZERO
	var _l_uarm: int = -1
	var _r_uarm: int = -1
	var _l_larm: int = -1
	var _r_larm: int = -1
	var _l_hand: int = -1
	var _r_hand: int = -1
	var _l_fingers: PackedInt32Array = PackedInt32Array()
	var _r_fingers: PackedInt32Array = PackedInt32Array()
	var _l_thumbs: PackedInt32Array = PackedInt32Array()
	var _r_thumbs: PackedInt32Array = PackedInt32Array()
	var _l_finger_curl_sign: float = -1.0
	var _r_finger_curl_sign: float = 1.0

	static func _from_to_quat(from_v: Vector3, to_v: Vector3) -> Quaternion:
		var u: Vector3 = from_v.normalized()
		var v: Vector3 = to_v.normalized()
		var d: float = clampf(u.dot(v), -1.0, 1.0)
		if d > 0.99999:
			return Quaternion.IDENTITY
		if d < -0.99999:
			var ortho: Vector3 = Vector3.RIGHT.cross(u)
			if ortho.length_squared() < 1e-5:
				ortho = Vector3.UP.cross(u)
			return Quaternion(ortho.normalized(), PI)
		var axis: Vector3 = u.cross(v)
		var w: float = 1.0 + d
		return Quaternion(axis.x, axis.y, axis.z, w).normalized()

	static func _solve_two_bone_ik(
		skel: Skeleton3D,
		root_i: int,
		mid_i: int,
		end_i: int,
		target_skel: Vector3,
		pole_skel: Vector3,
		min_mid_lat_x: float = 0.0,
		max_reach_ratio: float = 0.992,
		keep_end: bool = false
	) -> void:
		if root_i < 0 or mid_i < 0 or end_i < 0:
			return
		var gp_root: Transform3D = skel.get_bone_global_pose(root_i)
		var gp_mid: Transform3D = skel.get_bone_global_pose(mid_i)
		var gp_end: Transform3D = skel.get_bone_global_pose(end_i)
		var p_root: Vector3 = gp_root.origin
		var p_mid: Vector3 = gp_mid.origin
		var p_end: Vector3 = gp_end.origin
		var len1: float = p_root.distance_to(p_mid)
		var len2: float = p_mid.distance_to(p_end)
		if len1 < 0.005 or len2 < 0.005:
			return
		var to_target: Vector3 = target_skel - p_root
		var raw_d: float = to_target.length()
		if raw_d < 0.001:
			return
		var dir_t: Vector3 = to_target / raw_d
		var min_d: float = absf(len1 - len2) + 0.004
		var max_d: float = maxf(min_d + 0.004, (len1 + len2) * clampf(max_reach_ratio, 0.70, 0.996) - 0.004)
		var d: float = clampf(raw_d, min_d, max_d)
		var cos_a: float = clampf((len1 * len1 + d * d - len2 * len2) / (2.0 * len1 * d), -1.0, 1.0)
		var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
		var to_pole: Vector3 = pole_skel - p_root
		var pole_perp: Vector3 = to_pole - dir_t * to_pole.dot(dir_t)
		if pole_perp.length_squared() < 1e-6:
			var cur_bend: Vector3 = (p_mid - p_root) - dir_t * (p_mid - p_root).dot(dir_t)
			pole_perp = cur_bend if cur_bend.length_squared() > 1e-6 else Vector3.FORWARD
		pole_perp = pole_perp.normalized()
		var desired_mid: Vector3 = p_root + (dir_t * cos_a + pole_perp * sin_a) * len1
		# Live Mount-Barrel Ellipsoid Clearance Push: guarantees inner thighs & knees wrap cleanly OUTSIDE ribcage/shoulder!
		if min_mid_lat_x > 0.01 and absf(desired_mid.x) < min_mid_lat_x:
			var sgn_x: float = -1.0 if (pole_skel.x < 0.0 or p_root.x < 0.0) else 1.0
			if absf(pole_skel.x) > 0.05:
				sgn_x = signf(pole_skel.x)
			var outward: Vector3 = Vector3(sgn_x, 0.0, 0.0) - dir_t * (dir_t.x * sgn_x)
			if keep_end and sin_a > 0.02 and outward.length_squared() > 0.01:
				outward = outward.normalized()
				var centre: Vector3 = p_root + dir_t * (cos_a * len1)
				var share: float = clampf((min_mid_lat_x - centre.x * sgn_x) / (sin_a * len1 * outward.x * sgn_x), -1.0, 1.0)
				var onward: Vector3 = outward.cross(dir_t).normalized()
				if onward.dot(pole_perp) < 0.0:
					onward = -onward
				desired_mid = centre + (outward * share + onward * sqrt(1.0 - share * share)) * (sin_a * len1)
			else:
				var req_dx: float = clampf(sgn_x * min_mid_lat_x - p_root.x, -len1 * 0.92, len1 * 0.92)
				var rem_yz: float = sqrt(maxf(0.0004, len1 * len1 - req_dx * req_dx))
				var cur_yz: Vector2 = Vector2(desired_mid.y - p_root.y, desired_mid.z - p_root.z)
				var yz_dir: Vector2 = (cur_yz / cur_yz.length()) if cur_yz.length() > 1e-4 else Vector2(-0.707, -0.707)
				desired_mid = Vector3(p_root.x + req_dx, p_root.y + yz_dir.x * rem_yz, p_root.z + yz_dir.y * rem_yz)
		var cur_u_dir: Vector3 = (p_mid - p_root).normalized()
		var des_u_dir: Vector3 = (desired_mid - p_root).normalized()
		var dq_root: Quaternion = _from_to_quat(cur_u_dir, des_u_dir)
		var new_root_gb: Basis = Basis(dq_root) * gp_root.basis
		var p_root_i: int = skel.get_bone_parent(root_i)
		var parent_gb: Basis = skel.get_bone_global_pose(p_root_i).basis if p_root_i >= 0 else Basis.IDENTITY
		var local_root_b: Basis = (parent_gb.inverse() * new_root_gb).orthonormalized()
		skel.set_bone_pose_rotation(root_i, local_root_b.get_rotation_quaternion().normalized())

		var gp_mid2: Transform3D = skel.get_bone_global_pose(mid_i)
		var gp_end2: Transform3D = skel.get_bone_global_pose(end_i)
		var cur_l_dir: Vector3 = (gp_end2.origin - gp_mid2.origin).normalized()
		var des_l_dir: Vector3 = (target_skel - gp_mid2.origin).normalized()
		var dq_mid: Quaternion = _from_to_quat(cur_l_dir, des_l_dir)
		var new_mid_gb: Basis = Basis(dq_mid) * gp_mid2.basis
		var parent_mid_gb: Basis = skel.get_bone_global_pose(root_i).basis
		var local_mid_b: Basis = (parent_mid_gb.inverse() * new_mid_gb).orthonormalized()
		skel.set_bone_pose_rotation(mid_i, local_mid_b.get_rotation_quaternion().normalized())

	## Horizontal (skeleton-space) vector from the ankle (Foot) to the ball of the foot (Toes) in rest pose; ZERO if toes are missing.
	static func _rest_ball_offset(skel: Skeleton3D, foot_i: int, toes_i: int) -> Vector3:
		if foot_i < 0 or toes_i < 0:
			return Vector3.ZERO
		var d: Vector3 = skel.get_bone_global_rest(toes_i).origin - skel.get_bone_global_rest(foot_i).origin
		d.y = 0.0
		return d

	## Skeleton-space ankle target so the ball of the foot lands flush ON TOP of the golden stirrup tread (0-1mm contact, zero under-sole air gap, locked in posed saddle/stirrup basis across +38 deg rears & jumps).
	func _foot_target_skel(inv_skel: Transform3D, skel_up_ws: Vector3, stirrup_ws: Vector3, skel_back_ws: Vector3, ball_off: Vector3, heel_deg: float) -> Vector3:
		var lat_in_ws: Vector3 = Vector3(signf(stirrup_ws.x) * foot_lateral_bias, 0.0, 0.0) if absf(stirrup_ws.x) > 0.05 else Vector3.ZERO
		if ball_align and ball_off.length() > 0.02:
			var up_ws: Vector3 = skel_up_ws * (minf(0.134, 0.125 * rig_scale) + tread_up_extra)
			if feet_stay_on_tread:
				var tread_from_ankle: Vector3 = ball_off - ball_off.normalized() * ball_forward_bias - inv_skel.basis * up_ws
				return inv_skel * (stirrup_ws + lat_in_ws) - Basis(Vector3.RIGHT, deg_to_rad(heel_deg) * (1.0 if ball_off.z < 0.0 else -1.0)) * tread_from_ankle
			return inv_skel * (stirrup_ws + up_ws + lat_in_ws) - ball_off + ball_off.normalized() * ball_forward_bias
		return inv_skel * (stirrup_ws + skel_up_ws * (minf(0.131, 0.122 * rig_scale) + tread_up_extra) + lat_in_ws + skel_back_ws * (0.010 * rig_scale))

	static func _level_foot_to_rest(skel: Skeleton3D, foot_i: int, heel_down_rad: float = 0.0, ball_off: Vector3 = Vector3(0.0, 0.0, -0.10)) -> void:
		if foot_i < 0:
			return
		var p_foot_i: int = skel.get_bone_parent(foot_i)
		var parent_gb: Basis = skel.get_bone_global_pose(p_foot_i).basis if p_foot_i >= 0 else Basis.IDENTITY
		var rest_gb: Basis = skel.get_bone_global_rest(foot_i).basis
		# Auto-aligned dorsiflexion: lifts toes UP (+Y) and presses heel DOWN (-Y) regardless of +Z/-Z skeleton facing!
		var toe_fwd_sign: float = -1.0 if ball_off.z < 0.0 else 1.0
		var signed_rad: float = -toe_fwd_sign * heel_down_rad
		var target_gb: Basis = (Basis(Vector3.RIGHT, signed_rad) * rest_gb).orthonormalized() if absf(signed_rad) > 0.001 else rest_gb
		var local_b: Basis = (parent_gb.inverse() * target_gb).orthonormalized()
		skel.set_bone_pose_rotation(foot_i, local_b.get_rotation_quaternion().normalized())

	func _process_modification_with_delta(_delta: float) -> void:
		var skel: Skeleton3D = get_skeleton()
		if skel == null:
			return
		if skel.get_instance_id() != _cached_skel_id:
			_cached_skel_id = skel.get_instance_id()
			_hips = skel.find_bone("Hips")
			_spine = skel.find_bone("Spine")
			_chest = skel.find_bone("Chest")
			_neck = skel.find_bone("Neck")
			_head = skel.find_bone("Head")
			_l_uleg = skel.find_bone("LeftUpperLeg")
			_r_uleg = skel.find_bone("RightUpperLeg")
			_l_lleg = skel.find_bone("LeftLowerLeg")
			_r_lleg = skel.find_bone("RightLowerLeg")
			_l_foot = skel.find_bone("LeftFoot")
			_r_foot = skel.find_bone("RightFoot")
			_l_ball_off = _rest_ball_offset(skel, _l_foot, skel.find_bone("LeftToes"))
			_r_ball_off = _rest_ball_offset(skel, _r_foot, skel.find_bone("RightToes"))
			_l_uarm = skel.find_bone("LeftUpperArm")
			_r_uarm = skel.find_bone("RightUpperArm")
			_l_larm = skel.find_bone("LeftLowerArm")
			_r_larm = skel.find_bone("RightLowerArm")
			_l_hand = skel.find_bone("LeftHand")
			_r_hand = skel.find_bone("RightHand")
			_l_fingers.clear()
			_r_fingers.clear()
			_l_thumbs.clear()
			_r_thumbs.clear()
			for f_grp: String in ["Index", "Middle", "Ring", "Little"]:
				for f_seg: String in ["Proximal", "Intermediate", "Distal"]:
					var lfi: int = skel.find_bone("Left%s%s" % [f_grp, f_seg])
					if lfi >= 0:
						_l_fingers.append(lfi)
					var rfi: int = skel.find_bone("Right%s%s" % [f_grp, f_seg])
					if rfi >= 0:
						_r_fingers.append(rfi)
			for t_seg: String in ["Proximal", "Distal"]:
				var lti: int = skel.find_bone("LeftThumb%s" % t_seg)
				if lti >= 0:
					_l_thumbs.append(lti)
				var rti: int = skel.find_bone("RightThumb%s" % t_seg)
				if rti >= 0:
					_r_thumbs.append(rti)
			var lmp_i: int = skel.find_bone("LeftMiddleProximal")
			var lmd_i: int = skel.find_bone("LeftMiddleDistal")
			if lmp_i >= 0 and lmd_i >= 0:
				var p_mp: Transform3D = skel.get_bone_global_rest(lmp_i)
				var d_rest: Vector3 = skel.get_bone_global_rest(lmd_i).origin - p_mp.origin
				var pos_curl_y: float = (p_mp.basis * Basis(Vector3.FORWARD, deg_to_rad(45.0)) * (p_mp.basis.inverse() * d_rest)).y
				var neg_curl_y: float = (p_mp.basis * Basis(Vector3.FORWARD, deg_to_rad(-45.0)) * (p_mp.basis.inverse() * d_rest)).y
				_l_finger_curl_sign = 1.0 if pos_curl_y < neg_curl_y else -1.0
				_r_finger_curl_sign = -_l_finger_curl_sign

		# V10.1 4-Joint Equestrian Kinetic Suspension:
		# Uncouples Hips from rigid saddle lock during Walk/Trot/Gallop/Soar/Combat so rider actively uses thighs,
		# knees (18-26 deg shock-absorber wave!), pelvis suspension (+5.5..+7.0 cm two-point half-seat in gallop/combat),
		# and spring-loaded "heels-down" (-12..-22 deg) ankles in swinging stirrup leathers!
		var dt_eq: float = clampf(_delta if _delta > 0.0 else (1.0 / 60.0), 0.002, 0.05)
		var ph: float = equestrian_stride_phase
		var target_lift_m: float = 0.0
		var target_fwd_m: float = 0.0
		var target_pitch_comp_deg: float = 0.0
		var target_hip_lean_extra_deg: float = 0.0
		var target_pelvis_roll_deg: float = 0.0
		var target_heel_l_deg: float = 0.0
		var target_heel_r_deg: float = 0.0
		var stirrup_pend_z: float = 0.0
		var target_brace_x: float = 0.0

		if equestrian_active:
			var b_pitch_deg: float = rad_to_deg(equestrian_barrel_pitch_rad)
			var is_fast: bool = (equestrian_gait_mode == 2)
			var is_slow: bool = (equestrian_gait_mode == 1)
			var is_sig: bool = (equestrian_gait_mode == 3)
			var brace_w: float = clampf(equestrian_combat_brace_w, 0.0, 1.0)
			var heave_m: float = equestrian_barrel_heave_m
			if steady_trunk: # she takes up the movement, not the lower carriage of the gait
				if not is_sig and not equestrian_jump_active:
					_heave_mean = lerpf(_heave_mean, heave_m, minf(1.0, dt_eq * 1.5))
				heave_m -= _heave_mean
			if equestrian_jump_active and brace_w <= 0.10:
				# Show-jumper Two-Point Crest-Release Fold over the jump arc (crouch gather -> buoyant apex fold -> landing shock absorption!)
				var ju: float = clampf(equestrian_jump_u, 0.0, 1.0)
				var air_bell: float = sin(clampf((ju - 0.12) / 0.74, 0.0, 1.0) * PI)
				var land_abs: float = sin(clampf((ju - 0.80) / 0.20, 0.0, 1.0) * PI)
				target_lift_m = (0.045 + 0.058 * air_bell - 0.024 * land_abs) * rise_scale * rig_scale
				target_fwd_m = (0.032 + 0.046 * air_bell + jump_forward_m) * rig_scale
				target_hip_lean_extra_deg = 10.0 + jump_fold_deg * air_bell + 4.0 * land_abs
				target_pitch_comp_deg = clampf(b_pitch_deg * 0.75, -18.0, 22.0)
				target_heel_l_deg = 15.0 + 7.0 * (air_bell * 0.6 + land_abs)
				target_heel_r_deg = target_heel_l_deg
			elif is_fast or (brace_w > 0.10 and not (is_sig and steady_trunk)): # a rearing mount needs her weight ahead, also for a blow
				# Two-Point / Half-Seat Cavalry & Yabusame Suspension!
				# Pelvis actively absorbs full 15-25cm mount gallop heave through hips & knees while boots stay locked on stirrups!
				var fast_w: float = 1.0 if is_fast else brace_w
				var stride_pump: float = sin(ph - 0.35)
				var heave_cancel: float = clampf(-heave_m * gallop_absorb, -0.145, 0.145)
				var dynamic_bob: float = (0.024 if equestrian_is_flying else gallop_swing_m) * stride_pump
				target_lift_m = clampf((gallop_lift_m + 0.014 * brace_w) * fast_w + heave_cancel + dynamic_bob * fast_w, -0.065, gallop_lift_max_m) * rig_scale
				target_fwd_m = (gallop_forward_m + 0.016 * brace_w - 0.032 * gallop_rock * cos(ph)) * fast_w * rig_scale
				var fast_lean_deg: float = lerpf(gallop_lean_deg, BRACE_LEAN_DEG, brace_w) + gallop_fold_deg_per_m * equestrian_barrel_heave_m if is_fast else BRACE_LEAN_DEG # upright for a blow, or she looks down into the mane
				target_hip_lean_extra_deg = (9.0 if equestrian_is_flying else fast_lean_deg) * fast_w
				target_pitch_comp_deg = clampf(b_pitch_deg * 0.88 - 2.2 * gallop_rock * cos(ph - 0.25) * fast_w, -24.0, 28.0)
				target_pelvis_roll_deg = (3.4 * sin(ph) * fast_w) + (4.5 * equestrian_combat_brace_side * brace_w)
				# Heels-down gastrocnemius shock-absorber spring (-12.5 deg base, flexing down to -24 deg under peak compression!)
				var comp_wave: float = clampf(0.5 - 0.5 * stride_pump + maxf(0.0, equestrian_barrel_heave_m * 5.0), 0.0, 1.0)
				target_heel_l_deg = 13.0 + 9.5 * comp_wave + (5.5 * brace_w if equestrian_combat_brace_side < -0.1 else 1.5 * brace_w)
				target_heel_r_deg = 13.0 + 9.5 * comp_wave + (5.5 * brace_w if equestrian_combat_brace_side > 0.1 else 1.5 * brace_w)
				stirrup_pend_z = (0.018 * cos(ph - 0.22) * fast_w) * rig_scale
				target_brace_x = (0.028 * equestrian_combat_brace_side * brace_w) * rig_scale
			elif is_slow:
				# Active Posting / Diagonal Trot Suspension (absorbs 5-9cm trot bounce cleanly through hips & knees!)
				var post_u: float = 0.5 - 0.5 * (cos(ph - 0.88) if rising_trot else cos(2.0 * ph - 0.30))
				var trot_heave_cancel: float = clampf(-heave_m * trot_absorb * (0.5 + 0.5 * post_u if rising_trot else 1.0), -0.080, 0.080)
				target_lift_m = clampf(0.012 + 0.044 * post_u + trot_heave_cancel, -0.055, 0.115) * rise_scale * rig_scale
				target_fwd_m = (0.026 * post_u) * rig_scale
				target_hip_lean_extra_deg = 4.5 + trot_fold_deg * post_u
				target_pitch_comp_deg = clampf(b_pitch_deg * 0.80, -16.0, 20.0)
				target_pelvis_roll_deg = 2.6 * sin(ph)
				target_heel_l_deg = 11.0 + 8.5 * post_u
				target_heel_r_deg = 11.0 + 8.5 * (1.0 - post_u * 0.30)
				stirrup_pend_z = (0.014 * sin(2.0 * ph)) * rig_scale
			elif is_sig:
				# Heroic Rear / Dive live dynamic counter-balance: lean forward (+b_pitch_deg) & glide pelvis toward pommel in 1:1 phase with rear angle so boots stay 100% locked on stirrup treads!
				var rear_up_u: float = clampf(b_pitch_deg / 34.0, 0.0, 1.25)
				target_lift_m = lerpf(-0.012 * rear_up_u, 0.103 * rise_scale, pounce_fold) * rig_scale # over a pounce as over a fence
				target_fwd_m = lerpf(rear_forward_m * rear_up_u, 0.078 + jump_forward_m, pounce_fold) * rig_scale
				target_hip_lean_extra_deg = lerpf(rear_fold_deg * rear_up_u, 10.0 + jump_fold_deg, pounce_fold) + (0.0 if equestrian_is_flying else 2.0)
				target_pitch_comp_deg = clampf(b_pitch_deg * 0.88, -24.0, 38.0)
				target_pelvis_roll_deg = 4.5 * equestrian_combat_brace_side * brace_w
				target_brace_x = (0.028 * equestrian_combat_brace_side * brace_w) * rig_scale
				target_heel_l_deg = 11.0 + 5.0 * rear_up_u
				target_heel_r_deg = 11.0 + 5.0 * rear_up_u
			else:
				# Idle / Walk 3-Point Deep Dressage Seat (pelvis absorbs gentle sway, soft -9 deg equestrian heel poise)
				target_lift_m = (0.004 * sin(ph)) * rig_scale
				target_pitch_comp_deg = clampf(b_pitch_deg * 0.65, -12.0, 16.0)
				target_pelvis_roll_deg = 1.4 * sin(ph)
				target_heel_l_deg = 9.0
				target_heel_r_deg = 9.0

		var sm_k: float = minf(1.0, dt_eq * 36.0)
		var body_k: float = sm_k
		if steady_trunk:
			var way: int = 4 if equestrian_jump_active and equestrian_combat_brace_w <= 0.10 else (2 if equestrian_combat_brace_w > 0.10 and equestrian_gait_mode != 3 else equestrian_gait_mode)
			_way_time = _way_time + dt_eq if way == _last_way else 0.0
			_last_way = way
			body_k = minf(1.0, dt_eq * lerpf(5.0, 240.0, smoothstep(0.15, 0.70, _way_time)))
			_smooth_lean = lerpf(_smooth_lean, target_hip_lean_extra_deg, body_k) if equestrian_active else 0.0
			_smooth_fwd = lerpf(_smooth_fwd, target_fwd_m, body_k) if equestrian_active else 0.0
			target_hip_lean_extra_deg = _smooth_lean
			target_fwd_m = _smooth_fwd
		_smooth_pelvis_lift = lerpf(_smooth_pelvis_lift, target_lift_m, body_k) if equestrian_active else 0.0
		_smooth_pitch_comp = lerpf(_smooth_pitch_comp, target_pitch_comp_deg, maxf(sm_k, body_k)) if equestrian_active else 0.0 # never late, or she nods when a rearing breaks off
		_smooth_heel_l = lerpf(_smooth_heel_l, target_heel_l_deg * heel_scale, sm_k) if equestrian_active else 0.0
		_smooth_heel_r = lerpf(_smooth_heel_r, target_heel_r_deg * heel_scale, sm_k) if equestrian_active else 0.0
		_smooth_brace_x = lerpf(_smooth_brace_x, target_brace_x, sm_k) if equestrian_active else 0.0

		# Couple Hips & Spine with active Two-Point elevation + lumbar horizon decoupling so rider actively rides with her legs!
		var eff_lean_deg: float = forward_lean_deg + target_hip_lean_extra_deg
		if _hips >= 0:
			var rest_h: Transform3D = skel.get_bone_rest(_hips)
			skel.set_bone_pose_position(_hips, rest_h.origin + Vector3(_smooth_brace_x, _smooth_pelvis_lift, -target_fwd_m))
			var q_h_eq: Quaternion = Quaternion(Vector3.RIGHT, deg_to_rad(-(eff_lean_deg * 0.72 + _smooth_pitch_comp * 0.62))) * Quaternion(Vector3.FORWARD, deg_to_rad(target_pelvis_roll_deg))
			skel.set_bone_pose_rotation(_hips, (rest_h.basis.get_rotation_quaternion() * q_h_eq).normalized())
		if _spine >= 0:
			var q_sp_eq: Quaternion = Quaternion(Vector3.RIGHT, deg_to_rad(-_smooth_pitch_comp * 0.22)) * Quaternion(Vector3.FORWARD, deg_to_rad(-target_pelvis_roll_deg * 0.50))
			skel.set_bone_pose_rotation(_spine, (skel.get_bone_rest(_spine).basis.get_rotation_quaternion() * q_sp_eq).normalized())
		if _chest >= 0:
			var q_ch_eq: Quaternion = Quaternion(Vector3.RIGHT, deg_to_rad(-(eff_lean_deg * 0.24 + _smooth_pitch_comp * 0.16))) * Quaternion(Vector3.FORWARD, deg_to_rad(-target_pelvis_roll_deg * 0.45))
			skel.set_bone_pose_rotation(_chest, (skel.get_bone_rest(_chest).basis.get_rotation_quaternion() * q_ch_eq).normalized())

		# Vestibulo-ocular world-horizon stabilization on Neck + Head (G38: keeps rider gaze strictly level within <= 5 deg even across 15 deg gallop trunk tilts!)
		if equestrian_active and _head >= 0 and skel.is_inside_tree():
			if _neck >= 0:
				skel.set_bone_pose_rotation(_neck, skel.get_bone_rest(_neck).basis.get_rotation_quaternion())
			skel.set_bone_pose_rotation(_head, skel.get_bone_rest(_head).basis.get_rotation_quaternion())
			var sk_gb: Basis = skel.global_transform.basis.orthonormalized()
			var hd_gp0: Transform3D = skel.get_bone_global_pose(_head)
			var hd_ws0: Basis = (sk_gb * hd_gp0.basis).orthonormalized()
			var hd_fwd_ws: Vector3 = (-hd_ws0.z).normalized()
			var cur_pitch_rad: float = asin(clampf(hd_fwd_ws.y, -1.0, 1.0))
			var desired_pitch_rad: float = deg_to_rad(-0.8 * sin(ph)) if equestrian_gait_mode == 2 else 0.0
			var corr_rad: float = clampf(desired_pitch_rad - cur_pitch_rad, deg_to_rad(-42.0), deg_to_rad(42.0))
			var pitch_axis_ws: Vector3 = hd_ws0.x.normalized()
			if _neck >= 0 and absf(corr_rad) > 0.0005:
				var nk_p: int = skel.get_bone_parent(_neck)
				var nk_par_ws: Basis = (sk_gb * skel.get_bone_global_pose(nk_p).basis).orthonormalized() if nk_p >= 0 else sk_gb
				var nk_ws: Basis = (sk_gb * skel.get_bone_global_pose(_neck).basis).orthonormalized()
				var nk_tgt_ws: Basis = (Basis(pitch_axis_ws, corr_rad * 0.42) * nk_ws).orthonormalized()
				skel.set_bone_pose_rotation(_neck, (nk_par_ws.inverse() * nk_tgt_ws).orthonormalized().get_rotation_quaternion().normalized())
			if absf(corr_rad) > 0.0005:
				var hd_p: int = skel.get_bone_parent(_head)
				var hd_par_ws: Basis = (sk_gb * skel.get_bone_global_pose(hd_p).basis).orthonormalized() if hd_p >= 0 else sk_gb
				var hd_ws1: Basis = (sk_gb * skel.get_bone_global_pose(_head).basis).orthonormalized()
				var hd_fwd1: Vector3 = (-hd_ws1.z).normalized()
				var rem_corr_rad: float = clampf(desired_pitch_rad - asin(clampf(hd_fwd1.y, -1.0, 1.0)), deg_to_rad(-36.0), deg_to_rad(36.0))
				var hd_tgt_ws: Basis = (Basis(hd_ws1.x.normalized(), rem_corr_rad) * hd_ws1).orthonormalized()
				skel.set_bone_pose_rotation(_head, (hd_par_ws.inverse() * hd_tgt_ws).orthonormalized().get_rotation_quaternion().normalized())

		# Species-adaptive equestrian straddle baseline (refined by TwoBoneIK3D to Stirrup_L/R):
		var splay_rad: float = deg_to_rad(clampf(thigh_splay_deg, 18.0, 78.0))
		var pitch_rad: float = deg_to_rad(clampf(thigh_pitch_deg, 12.0, 78.0))
		var bend_rad: float = deg_to_rad(clampf(knee_bend_deg, -138.0, -32.0))
		var roll_k: float = clampf(knee_counter_roll, -1.65, 0.85)
		if _l_uleg >= 0:
			var ql: Quaternion = Quaternion(Vector3.RIGHT, pitch_rad) * Quaternion(Vector3.FORWARD, splay_rad)
			skel.set_bone_pose_rotation(_l_uleg, (skel.get_bone_rest(_l_uleg).basis.get_rotation_quaternion() * ql).normalized())
		if _r_uleg >= 0:
			var qr: Quaternion = Quaternion(Vector3.RIGHT, pitch_rad) * Quaternion(Vector3.FORWARD, -splay_rad)
			skel.set_bone_pose_rotation(_r_uleg, (skel.get_bone_rest(_r_uleg).basis.get_rotation_quaternion() * qr).normalized())
		if _l_lleg >= 0:
			var qll: Quaternion = Quaternion(Vector3.FORWARD, -splay_rad * roll_k) * Quaternion(Vector3.RIGHT, bend_rad)
			skel.set_bone_pose_rotation(_l_lleg, (skel.get_bone_rest(_l_lleg).basis.get_rotation_quaternion() * qll).normalized())
		if _r_lleg >= 0:
			var qrl: Quaternion = Quaternion(Vector3.FORWARD, splay_rad * roll_k) * Quaternion(Vector3.RIGHT, bend_rad)
			skel.set_bone_pose_rotation(_r_lleg, (skel.get_bone_rest(_r_lleg).basis.get_rotation_quaternion() * qrl).normalized())

		# Relaxed equestrian rein-holding baseline (elbows tucked cleanly at waist, hands over pommel at |x| ~= 0.14m, y_bl ~= +0.26m, clearing all wings & rearing bridles!)
		if _l_uarm >= 0:
			var qla: Quaternion = Quaternion(Vector3.UP, deg_to_rad(-34.0)) * Quaternion(Vector3.FORWARD, deg_to_rad(-36.0))
			skel.set_bone_pose_rotation(_l_uarm, (skel.get_bone_rest(_l_uarm).basis.get_rotation_quaternion() * qla).normalized())
		if _r_uarm >= 0:
			var qra: Quaternion = Quaternion(Vector3.UP, deg_to_rad(34.0)) * Quaternion(Vector3.FORWARD, deg_to_rad(36.0))
			skel.set_bone_pose_rotation(_r_uarm, (skel.get_bone_rest(_r_uarm).basis.get_rotation_quaternion() * qra).normalized())
		if _l_larm >= 0:
			skel.set_bone_pose_rotation(_l_larm, (skel.get_bone_rest(_l_larm).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, deg_to_rad(-58.0))).normalized())
		if _r_larm >= 0:
			skel.set_bone_pose_rotation(_r_larm, (skel.get_bone_rest(_r_larm).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, deg_to_rad(58.0))).normalized())

		# Closed equestrian rein-grip fist (auto-detected palmar flexion sign -> fingers wrap inward around rein inside palm!)
		var q_lf: Quaternion = Quaternion(Vector3.FORWARD, deg_to_rad(64.0 * _l_finger_curl_sign))
		var q_rf: Quaternion = Quaternion(Vector3.FORWARD, deg_to_rad(64.0 * _r_finger_curl_sign))
		for lfi: int in _l_fingers:
			skel.set_bone_pose_rotation(lfi, (skel.get_bone_rest(lfi).basis.get_rotation_quaternion() * q_lf).normalized())
		for rfi: int in _r_fingers:
			skel.set_bone_pose_rotation(rfi, (skel.get_bone_rest(rfi).basis.get_rotation_quaternion() * q_rf).normalized())
		var q_lt: Quaternion = Quaternion(Vector3.UP, deg_to_rad(-34.0 * _l_finger_curl_sign)) * Quaternion(Vector3.FORWARD, deg_to_rad(30.0 * _l_finger_curl_sign))
		var q_rt: Quaternion = Quaternion(Vector3.UP, deg_to_rad(-34.0 * _r_finger_curl_sign)) * Quaternion(Vector3.FORWARD, deg_to_rad(30.0 * _r_finger_curl_sign))
		for lti: int in _l_thumbs:
			skel.set_bone_pose_rotation(lti, (skel.get_bone_rest(lti).basis.get_rotation_quaternion() * q_lt).normalized())
		for rti: int in _r_thumbs:
			skel.set_bone_pose_rotation(rti, (skel.get_bone_rest(rti).basis.get_rotation_quaternion() * q_rt).normalized())

		# Exact deterministic Law-of-Cosines 2-Bone Leg-to-Stirrup & Arm-to-Rein IK (works identically in Vulkan & --headless)
		if skel.is_inside_tree():
			var inv_skel: Transform3D = skel.global_transform.affine_inverse()
			var skel_up_ws: Vector3 = skel.global_transform.basis.y.normalized()
			var skel_back_ws: Vector3 = skel.global_transform.basis.z.normalized()
			if stirrup_l_node != null and is_instance_valid(stirrup_l_node) and stirrup_l_node.is_inside_tree():
				var st_l_t: Vector3 = _foot_target_skel(inv_skel, skel_up_ws, stirrup_l_node.global_position, skel_back_ws, _l_ball_off, _smooth_heel_l) + Vector3(0.0, 0.0, stirrup_pend_z)
				var kp_l: Vector3 = (inv_skel * knee_pole_l_node.global_position) if (knee_pole_l_node != null and is_instance_valid(knee_pole_l_node) and knee_pole_l_node.is_inside_tree()) else (st_l_t + Vector3(-0.28, 0.25, -0.35))
				_solve_two_bone_ik(skel, _l_uleg, _l_lleg, _l_foot, st_l_t, kp_l, min_knee_lateral_m, 0.992, feet_stay_on_tread)
				_level_foot_to_rest(skel, _l_foot, deg_to_rad(_smooth_heel_l), _l_ball_off)
			if stirrup_r_node != null and is_instance_valid(stirrup_r_node) and stirrup_r_node.is_inside_tree():
				var st_r_t: Vector3 = _foot_target_skel(inv_skel, skel_up_ws, stirrup_r_node.global_position, skel_back_ws, _r_ball_off, _smooth_heel_r) + Vector3(0.0, 0.0, stirrup_pend_z)
				var kp_r: Vector3 = (inv_skel * knee_pole_r_node.global_position) if (knee_pole_r_node != null and is_instance_valid(knee_pole_r_node) and knee_pole_r_node.is_inside_tree()) else (st_r_t + Vector3(0.28, 0.25, -0.35))
				_solve_two_bone_ik(skel, _r_uleg, _r_lleg, _r_foot, st_r_t, kp_r, min_knee_lateral_m, 0.992, feet_stay_on_tread)
				_level_foot_to_rest(skel, _r_foot, deg_to_rad(_smooth_heel_r), _r_ball_off)
			if rein_grip_l_node != null and is_instance_valid(rein_grip_l_node) and rein_grip_l_node.is_inside_tree():
				var rg_l_t: Vector3 = inv_skel * rein_grip_l_node.global_position
				var ep_l: Vector3 = (inv_skel * elbow_pole_l_node.global_position) if (elbow_pole_l_node != null and is_instance_valid(elbow_pole_l_node) and elbow_pole_l_node.is_inside_tree()) else (rg_l_t + Vector3(-0.28, -0.10, 0.35))
				_solve_two_bone_ik(skel, _l_uarm, _l_larm, _l_hand, rg_l_t, ep_l, 0.0, 0.875)
			if rein_grip_r_node != null and is_instance_valid(rein_grip_r_node) and rein_grip_r_node.is_inside_tree():
				var rg_r_t: Vector3 = inv_skel * rein_grip_r_node.global_position
				var ep_r: Vector3 = (inv_skel * elbow_pole_r_node.global_position) if (elbow_pole_r_node != null and is_instance_valid(elbow_pole_r_node) and elbow_pole_r_node.is_inside_tree()) else (rg_r_t + Vector3(0.28, -0.10, 0.35))
				_solve_two_bone_ik(skel, _r_uarm, _r_larm, _r_hand, rg_r_t, ep_r, 0.0, 0.875)


class MountJumpBasculeModifier3D:
	extends SkeletonModifier3D
	## Biomechanical 4-Phase Equine/Feline Show-Jumper Bascule Modifier.
	## Active STRICTLY when `jump_active == true` (`0.00000 mm` effect during Idle, Turntables, and standard Gait clips):
	##   Phase 1 (u in 0.00..0.16): Coiled takeoff crouch
	##   Phase 2 (u in 0.16..0.52): Hind launch extension + tight folded-carpus foreleg tuck & forward neck bascule
	##   Phase 3 (u in 0.52..0.82): Airborne apex bascule -> hind hock tuck over rail & foreleg reaching extension for touchdown
	##   Phase 4 (u in 0.82..1.00): Elastic landing absorption & smooth blend back to gait

	var jump_active: bool = false
	var jump_u: float = 0.0
	var hoofed: bool = false ## uses HOOFED_JUMP
	var feline: bool = false ## uses MountFelineLeap
	var _feline_leap: MountFelineLeap = null

	var _cached_id: int = 0
	var _fwd_sign: float = -1.0
	var _neck_1: int = -1
	var _neck_2: int = -1
	var _head: int = -1
	var _f_thigh_l: int = -1
	var _f_thigh_r: int = -1
	var _f_shin_l: int = -1
	var _f_shin_r: int = -1
	var _f_past_l: int = -1
	var _f_past_r: int = -1
	var _r_thigh_l: int = -1
	var _r_thigh_r: int = -1
	var _r_shin_l: int = -1
	var _r_shin_r: int = -1

	## Jump of the mounts whose leg bones bend at the drawn knee, hock and fetlock, in degrees from the standing pose.
	## The lion has a leap of his own in `mount_feline_leap.gd`, the winged mounts keep the values further down.
	## u, forearm, knee, fore fetlock, hip, stifle, hock, hind fetlock, neck, head
	const HOOFED_JUMP: Array[Array] = [
		[0.00, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		[0.06, 28.0, -57.0, -12.0, 9.0, -17.0, 15.0, 3.0, 9.0, -6.0],
		[0.19, 36.0, -88.0, -36.0, 0.0, -6.0, 4.0, 0.0, 7.0, -5.0],
		[0.30, 50.0, -108.0, -48.0, -28.0, 4.0, -4.0, -36.0, -7.0, 2.0],
		[0.42, 52.0, -112.0, -48.0, -31.0, -24.0, 28.0, -46.0, -15.0, 5.0],
		[0.54, 48.0, -84.0, -30.0, -20.0, -52.0, 54.0, -44.0, -14.0, 4.0],
		[0.66, 40.0, -28.0, -4.0, 4.0, -50.0, 52.0, -26.0, -5.0, 0.0],
		[0.78, 25.0, -4.0, 10.0, 20.0, -34.0, 34.0, -4.0, 7.0, -5.0],
		[0.89, 11.0, -24.0, 14.0, 11.0, -14.0, 10.0, 4.0, 4.0, -4.0],
		[1.00, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	]
	const HOOFED_LIMBS: Array[String] = ["FrontThigh_", "FrontShin_", "FrontFetlock_", "RearThigh_", "RearShin_", "RearHock_", "RearPastern_"]
	var _hoofed_left: PackedInt32Array = PackedInt32Array()
	var _hoofed_right: PackedInt32Array = PackedInt32Array()

	## The joints of the seven limb parts on one side, or nothing when one is missing.
	static func _find_hoofed_limbs(skel: Skeleton3D, side: String) -> PackedInt32Array:
		var found: PackedInt32Array = PackedInt32Array()
		for part: String in HOOFED_LIMBS:
			var bi: int = skel.find_bone(part + side)
			if bi < 0:
				return PackedInt32Array()
			found.append(bi)
		return found

	static func _sample_hoofed_jump(u: float, column: int) -> float:
		return MountFelineLeap.sample(HOOFED_JUMP, u, column)

	func _apply_hoofed_jump(skel: Skeleton3D, u: float, w: float) -> void:
		for part: int in range(HOOFED_LIMBS.size()):
			# One leg of each pair leads a little.
			_blend_pitch_from_rest(skel, _hoofed_left[part], deg_to_rad(_sample_hoofed_jump(clampf(u - 0.012, 0.0, 1.0), part + 1)), w)
			_blend_pitch_from_rest(skel, _hoofed_right[part], deg_to_rad(_sample_hoofed_jump(clampf(u + 0.012, 0.0, 1.0), part + 1)), w)
		var neck: float = deg_to_rad(_sample_hoofed_jump(u, 8))
		_blend_pitch_from_rest(skel, _neck_1, neck * 0.60, w * 0.85)
		_blend_pitch_from_rest(skel, _neck_2, neck * 0.45, w * 0.85)
		_blend_pitch_from_rest(skel, _head, deg_to_rad(_sample_hoofed_jump(u, 9)), w * 0.85)

	static func _blend_pitch_from_rest(skel: Skeleton3D, bi: int, pitch_rad: float, w: float) -> void:
		if bi < 0 or w <= 0.001:
			return
		var cur_q: Quaternion = skel.get_bone_pose_rotation(bi)
		var rest_q: Quaternion = skel.get_bone_rest(bi).basis.get_rotation_quaternion()
		var tgt_q: Quaternion = (rest_q * Quaternion(Vector3.RIGHT, pitch_rad)).normalized()
		skel.set_bone_pose_rotation(bi, cur_q.slerp(tgt_q, clampf(w, 0.0, 1.0)).normalized())

	func _process_modification_with_delta(_delta: float) -> void:
		if not jump_active:
			return
		var skel: Skeleton3D = get_skeleton()
		if skel == null:
			return
		if skel.get_instance_id() != _cached_id:
			_cached_id = skel.get_instance_id()
			_neck_1 = skel.find_bone("Neck_01")
			_neck_2 = skel.find_bone("Neck_02")
			_head = skel.find_bone("Head")
			_f_thigh_l = skel.find_bone("FrontThigh_L")
			_f_thigh_r = skel.find_bone("FrontThigh_R")
			_f_shin_l = skel.find_bone("FrontShin_L")
			_f_shin_r = skel.find_bone("FrontShin_R")
			_f_past_l = skel.find_bone("FrontPastern_L")
			_f_past_r = skel.find_bone("FrontPastern_R")
			_r_thigh_l = skel.find_bone("RearThigh_L")
			_r_thigh_r = skel.find_bone("RearThigh_R")
			_r_shin_l = skel.find_bone("RearShin_L")
			_r_shin_r = skel.find_bone("RearShin_R")
			_hoofed_left = _find_hoofed_limbs(skel, "L") if hoofed else PackedInt32Array()
			_hoofed_right = _find_hoofed_limbs(skel, "R") if hoofed else PackedInt32Array()
			_feline_leap = MountFelineLeap.new(skel) if feline else null
			var pv: int = skel.find_bone("Pelvis")
			if _head >= 0 and pv >= 0:
				var dz: float = skel.get_bone_global_rest(_head).origin.z - skel.get_bone_global_rest(pv).origin.z
				_fwd_sign = 1.0 if dz >= 0.0 else -1.0

		var u: float = clampf(jump_u, 0.0, 1.0)
		# Envelope w rises smoothly across takeoff -> airborne bascule -> landing reach, returning cleanly to 0 at u=0 and u=1
		var w: float = sin(clampf(u / 0.16, 0.0, 1.0) * PI * 0.5) if u < 0.16 else (1.0 if u < 0.78 else cos(clampf((u - 0.78) / 0.22, 0.0, 1.0) * PI * 0.5))
		if w <= 0.001:
			return
		if _feline_leap != null:
			_feline_leap.lay(skel, u, w)
			return
		if not _hoofed_left.is_empty() and not _hoofed_right.is_empty():
			_apply_hoofed_jump(skel, u, w)
			return

		# Sign convention verified on canonical equine/feline armatures (local +X = RIGHT):
		#   +pitch on FrontThigh swings foreleg FORWARD; -pitch on FrontShin folds carpal knee BACKWARD/TUCKED!
		#   -pitch on RearThigh extends hind leg BACKWARD; +pitch on RearShin folds hock!
		var f_thigh_deg: float = 0.0
		var f_shin_deg: float = 0.0
		var f_past_deg: float = 0.0
		var r_thigh_deg: float = 0.0
		var r_shin_deg: float = 0.0
		var neck_deg: float = 0.0
		var head_deg: float = 0.0
		if u < 0.16:
			var t0: float = u / 0.16
			f_thigh_deg = -10.0 * t0
			f_shin_deg = -18.0 * t0
			r_thigh_deg = 16.0 * t0
			r_shin_deg = 22.0 * t0
			neck_deg = -7.0 * t0
			head_deg = 5.0 * t0
		elif u < 0.62:
			var t1: float = (u - 0.16) / 0.46
			var tuck_bell: float = sin(clampf(t1 * 1.15, 0.0, 1.0) * PI * 0.82)
			f_thigh_deg = lerpf(20.0, 34.0, tuck_bell)
			f_shin_deg = lerpf(-24.0, -44.0, tuck_bell)
			f_past_deg = -16.0 * tuck_bell
			# Hind push at launch (t1 < 0.45) transitioning into clean airborne hind bascule tuck over apex (t1 >= 0.45)!
			if t1 < 0.45:
				var tp: float = t1 / 0.45
				r_thigh_deg = lerpf(10.0, -26.0, sin(tp * PI * 0.5))
				r_shin_deg = lerpf(14.0, -12.0, tp)
			else:
				var ta: float = (t1 - 0.45) / 0.55
				r_thigh_deg = lerpf(-26.0, -10.0, ta)
				r_shin_deg = lerpf(-12.0, -34.0, sin(ta * PI * 0.5))
			neck_deg = -9.0 * tuck_bell
			head_deg = 7.0 * tuck_bell
		else:
			# Descent & landing reach (forelegs unfold forward toward ground while hind legs gather underneath!)
			var t2: float = clampf((u - 0.62) / 0.38, 0.0, 1.0)
			f_thigh_deg = lerpf(30.0, 16.0, t2)
			f_shin_deg = lerpf(-40.0, -5.0, minf(1.0, t2 * 1.35))
			f_past_deg = lerpf(-14.0, 6.0, t2)
			r_thigh_deg = lerpf(-10.0, 12.0, t2)
			r_shin_deg = lerpf(-32.0, -8.0, t2)
			neck_deg = lerpf(-8.0, 4.0, t2)
			head_deg = lerpf(6.0, -2.0, t2)

		# Slight natural 6-deg left/right show-jumper lead offset so forelegs & hind legs never look mirrored-robotic!
		_blend_pitch_from_rest(skel, _f_thigh_l, deg_to_rad(f_thigh_deg - 4.5), w * 0.92)
		_blend_pitch_from_rest(skel, _f_thigh_r, deg_to_rad(f_thigh_deg + 4.5), w * 0.92)
		_blend_pitch_from_rest(skel, _f_shin_l, deg_to_rad(f_shin_deg - 4.0), w * 0.95)
		_blend_pitch_from_rest(skel, _f_shin_r, deg_to_rad(f_shin_deg + 4.0), w * 0.95)
		_blend_pitch_from_rest(skel, _f_past_l, deg_to_rad(f_past_deg), w * 0.88)
		_blend_pitch_from_rest(skel, _f_past_r, deg_to_rad(f_past_deg), w * 0.88)
		_blend_pitch_from_rest(skel, _r_thigh_l, deg_to_rad(r_thigh_deg - 3.5), w * 0.88)
		_blend_pitch_from_rest(skel, _r_thigh_r, deg_to_rad(r_thigh_deg + 3.5), w * 0.88)
		_blend_pitch_from_rest(skel, _r_shin_l, deg_to_rad(r_shin_deg), w * 0.90)
		_blend_pitch_from_rest(skel, _r_shin_r, deg_to_rad(r_shin_deg), w * 0.90)
		_blend_pitch_from_rest(skel, _neck_1, deg_to_rad(neck_deg * 0.60), w * 0.85)
		_blend_pitch_from_rest(skel, _neck_2, deg_to_rad(neck_deg * 0.45), w * 0.85)
		_blend_pitch_from_rest(skel, _head, deg_to_rad(head_deg), w * 0.85)


var _mount_data: MountData = null
var _current_config: Dictionary = {}
var _gait_mode: GaitMode = GaitMode.IDLE

var _rig_root: Node3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _alive_modifier: MountAliveModifier3D = null
var _jump_bascule_modifier: MountJumpBasculeModifier3D = null
var _fur_modifier: MountFurPhysicsModifier3D = null
var _fur_gpu_mats: Array[ShaderMaterial] = []
var _spring_sim: SpringBoneSimulator3D = null
var _mount_spring_guards: Array[Dictionary] = []
var _active_spring_bones: int = 0
var _frozen_for_turntable: bool = false
var _gait_slipstream_enabled: bool = true
var _rein_mesh_inst: MeshInstance3D = null
var _rein_array_mesh: ArrayMesh = null
var _resting_reins: MountRestingReins = null
var _rein_laid: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO] # where the bit rings were when they were laid last
var _rein_wait: float = 0.0 # seconds since then
var _rein_calm: float = 0.0 # seconds since the mount stands and nobody rides
var _rein_hold: Vector2 = Vector2.ZERO # only with _resting_reins. x: her left hand has taken both reins, y: both hands have let go, 0 to 1
var _rein_fists: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO] # from the grips to where her hands hold the reins, left and right
var _resting_stirrups: MountRestingStirrupsModifier3D = null
var _rein_verts_buf: PackedVector3Array = PackedVector3Array()
var _rein_norms_buf: PackedVector3Array = PackedVector3Array()
var _rein_indices_buf: PackedInt32Array = PackedInt32Array()
var _rein_mat: ShaderMaterial = null
var _alive_overlay: Dictionary[int, Array] = {}
var _rein_outline_mat: ShaderMaterial = null

var _mesh_instances: Array[MeshInstance3D] = []
var _tack_nodes: Array[Node3D] = []

var _body_mats: Array[ShaderMaterial] = []
var _body_outline_mats: Array[ShaderMaterial] = []
var _mane_mats: Array[ShaderMaterial] = []
var _mane_outline_mats: Array[ShaderMaterial] = []
var _collar_mats: Array[ShaderMaterial] = []
var _collar_outline_mats: Array[ShaderMaterial] = []
var _fetlock_mats: Array[ShaderMaterial] = []
var _fetlock_outline_mats: Array[ShaderMaterial] = []
var _wing_mats: Array[ShaderMaterial] = []
var _wing_outline_mats: Array[ShaderMaterial] = []
var _accent_mats: Array[ShaderMaterial] = []
var _accent_outline_mats: Array[ShaderMaterial] = []
var _tack_mats: Array[ShaderMaterial] = []
var _tack_outline_mats: Array[ShaderMaterial] = []
var _iris_mats: Array[ShaderMaterial] = []
var _sclera_mats: Array[ShaderMaterial] = []
var _eyelash_mats: Array[ShaderMaterial] = []
var _teeth_mats: Array[ShaderMaterial] = []
var _oral_mats: Array[ShaderMaterial] = []

var _saddle_anchor: Node3D = null
var _cantle_height: float = 0.035
var _stirrup_l: Node3D = null
var _stirrup_r: Node3D = null
var _rein_bit_l: Node3D = null
var _rein_bit_r: Node3D = null

var _rider_visible: bool = false
var _owns_rider_instance: bool = true
var _rider_profile: PrincessProfile = null
var _rider_own_zones: int = -1 # what her clothes alone hide, while the seat hides more
var _rider_mount_root: Node3D = null
var _rider_char: PrincessCharacter = null
var _rider_seated_mod: RiderSeatedModifier3D = null
var _rider_ik_solved_once: bool = false
var _rein_grip_l: Marker3D = null
var _rein_grip_r: Marker3D = null
var _prev_rein_bl: Vector3 = Vector3(999.0, 999.0, 999.0)
var _prev_rein_br: Vector3 = Vector3(999.0, 999.0, 999.0)
var _prev_rein_hl: Vector3 = Vector3(999.0, 999.0, 999.0)
var _prev_rein_hr: Vector3 = Vector3(999.0, 999.0, 999.0)

var _steady_wind_mps: float = 0.0
var _steady_wind_horiz_deg: float = 0.0
var _steady_wind_vert_deg: float = 0.0
var _ambient_world_wind_mps: Vector3 = Vector3.ZERO
var _steady_wind_force: Vector3 = Vector3.ZERO
var _steady_wind_mps_world: Vector3 = Vector3.ZERO
var _wind_impulse: Vector3 = Vector3.ZERO
var _wind_gust_mps_world: Vector3 = Vector3.ZERO
var _wind_time_acc: float = 0.0
var _last_yaw: float = 0.0
var _has_last_yaw: bool = false

const MOUNT_JUMP_DURATION: float = 0.92
var _jump_active: bool = false
var _leaping: bool = false # the race itself lifts the mount, see follow_leap()
var _leap_mps: float = 0.0
var _leap_frame: int = 0 # physics frame in which the race last told how the flight goes on
var _leap_rest: float = 0.0 # seconds on the ground since the leap began
var _surge: MountSurge = MountSurge.new()
var _jump_time: float = 0.0
var _jump_vel_y: float = 0.0
var _jump_acc_y: float = 0.0
var _jump_billow: float = 0.0

static var _shared_tex_cache: Dictionary = {}
static var _fur_custom0_mesh_cache: Dictionary = {}
static var _symmetrized_wing_mesh_cache: Dictionary = {}

var _atmo_rim_intensity: float = 0.28
var _atmo_rim_color: Color = Color(1.0, 0.93, 0.82, 1.0)
var _atmo_shadow_depth: float = 1.0
var _atmo_shadow_color: Color = Color(0.90, 0.74, 0.70, 1.0)
var _atmo_dapple_intensity: float = 0.0
var _atmo_dapple_offset: float = 0.0
var _atmo_theatrical_twilight: bool = false
var _atmo_hemi_sky: Color = Color(0.82, 0.90, 1.0, 1.0)
var _atmo_hemi_ground: Color = Color(0.42, 0.36, 0.62, 1.0)
var _last_light_forward_ws: Vector3 = Vector3(-0.491, -0.375, -0.786).normalized()

var _gait_natural_speed_1x: Dictionary = {}
var _gait_stride_length_m: Dictionary = {}
var _gait_clip_duration_s: Dictionary = {}

static var _shared_tex_cache_unused: bool = false


func _ready() -> void:
	_last_yaw = global_rotation.y
	_has_last_yaw = true


func _exit_tree() -> void:
	_unregister_spring_sim()


func _process(delta: float) -> void:
	if _rig_root == null:
		return

	if not _alive_overlay.is_empty():
		_release_alive_overlay()
	_step_mount_aerodynamics(delta, false)
	_sync_mount_spring_guards()
	_sync_rider_equestrian_suspension()
	_step_rein_hold(delta)
	_update_rider_rein_grips()
	_sync_rider_collision_envelope()
	var show_tack_now: bool = bool(_current_config.get("show_tack", true))
	if _reins_rest() and show_tack_now:
		pass # they follow the mount's own pose, see _on_mount_skeleton_updated()
	elif (not show_tack_now) or (not is_rider_visible()) or (not _rider_ik_solved_once):
		_update_catenary_reins() # afterwards they follow her hands, see _on_rider_skeleton_updated()


func _sync_rider_equestrian_suspension() -> void:
	if _rider_seated_mod == null or not is_instance_valid(_rider_seated_mod):
		return
	var active_eq: bool = (not _frozen_for_turntable) and is_rider_visible()
	_rider_seated_mod.equestrian_active = active_eq
	_rider_seated_mod.equestrian_gait_mode = int(_gait_mode)
	_rider_seated_mod.equestrian_stride_phase = _get_active_stride_phase()
	_rider_seated_mod.pounce_fold = clampf(_pounce(MountFelineLeap.POUNCE_FOLD), 0.0, 1.0)
	_rider_seated_mod.equestrian_is_flying = (_mount_data != null and _mount_data.has_wings)
	_rider_seated_mod.equestrian_jump_active = active_eq and _jump_active
	_rider_seated_mod.equestrian_jump_u = clampf(_jump_time / MOUNT_JUMP_DURATION, 0.0, 1.0) if _jump_active else 0.0
	if not active_eq or _skeleton == null or not _skeleton.is_inside_tree():
		_rider_seated_mod.equestrian_barrel_pitch_rad = 0.0
		_rider_seated_mod.equestrian_barrel_heave_m = 0.0
		_rider_seated_mod.equestrian_combat_brace_side = 0.0
		_rider_seated_mod.equestrian_combat_brace_w = 0.0
		return
	# Measure live Pelvis -> Chest barrel pitch & vertical heave relative to rest pose!
	var pel_i: int = _skeleton.find_bone("Pelvis")
	var ch_i: int = _skeleton.find_bone("Chest")
	if pel_i >= 0 and ch_i >= 0:
		var r_pel: Vector3 = _skeleton.get_bone_global_rest(pel_i).origin
		var r_ch: Vector3 = _skeleton.get_bone_global_rest(ch_i).origin
		var p_pel: Vector3 = _skeleton.get_bone_global_pose(pel_i).origin
		var p_ch: Vector3 = _skeleton.get_bone_global_pose(ch_i).origin
		var r_v: Vector3 = r_ch - r_pel
		var p_v: Vector3 = p_ch - p_pel
		var r_pitch: float = atan2(r_v.y, maxf(0.1, absf(r_v.z)))
		var p_pitch: float = atan2(p_v.y, maxf(0.1, absf(p_v.z)))
		var jump_pitch_rad: float = 0.0
		if _jump_active and _rig_root != null:
			jump_pitch_rad = -_detect_mount_forward_sign() * _rig_root.rotation.x
		_rider_seated_mod.equestrian_barrel_pitch_rad = clampf((p_pitch - r_pitch) + jump_pitch_rad, -0.82, 0.82)
		var sp2_i: int = _skeleton.find_bone("Spine_02")
		var heave_m: float = 0.0
		if sp2_i >= 0:
			heave_m = _skeleton.get_bone_global_pose(sp2_i).origin.y - _skeleton.get_bone_global_rest(sp2_i).origin.y
		else:
			heave_m = 0.5 * ((p_pel.y - r_pel.y) + (p_ch.y - r_ch.y))
		_rider_seated_mod.equestrian_barrel_heave_m = clampf(heave_m, -0.30, 0.30)
	# Sync live mounted combat stirrup bracing & winged-mount flag + strike wing-bank reflex
	if _rider_char != null and is_instance_valid(_rider_char):
		var r_ac: PrincessAnimationController = _rider_char.get_animation_controller()
		if r_ac != null:
			r_ac.is_winged_mount = (_mount_data != null and _mount_data.has_wings)
			var br: Vector2 = r_ac.get_mounted_combat_brace_state()
			_rider_seated_mod.equestrian_combat_brace_side = br.x
			_rider_seated_mod.equestrian_combat_brace_w = br.y
			if _alive_modifier != null and is_instance_valid(_alive_modifier) and _mount_data != null and _mount_data.has_wings:
				if not r_ac.strike_wing_bank_requested.is_connected(_alive_modifier.trigger_strike_wing_bank):
					r_ac.strike_wing_bank_requested.connect(_alive_modifier.trigger_strike_wing_bank)
				if not r_ac.deterministic_clip_override.is_empty():
					var dck: String = String(r_ac.deterministic_clip_override)
					if dck.contains("sword"):
						_alive_modifier.set_strike_wing_bank_deterministic(br.x, br.y)
					elif dck.contains("bow"):
						_alive_modifier.set_strike_wing_bank_deterministic(-1.0, 1.0)
					else:
						_alive_modifier.set_strike_wing_bank_deterministic(0.0, 0.0)


func _get_active_stride_phase() -> float:
	if _anim_player != null and is_instance_valid(_anim_player) and not _anim_player.current_animation.is_empty():
		var alen: float = _anim_player.current_animation_length
		if alen > 0.01:
			return (_anim_player.current_animation_position / alen) * TAU
	return _wind_time_acc * TAU * 2.0


## Wind, fold or throw of the lion's pounce at this moment of its clip; 0 for the others, which rear on the spot.
func _pounce(column: int) -> float:
	if _gait_mode != GaitMode.SIGNATURE or _jump_bascule_modifier == null or not _jump_bascule_modifier.feline:
		return 0.0
	return MountFelineLeap.sample(MountFelineLeap.POUNCE, clampf(_get_active_stride_phase() / TAU, 0.0, 1.0), column)


func _compute_gait_slipstream_local(time_s: float) -> Vector3:
	if _frozen_for_turntable or not _gait_slipstream_enabled:
		return Vector3.ZERO
	var fwd_s: float = _detect_mount_forward_sign()
	var aft_local: Vector3 = Vector3(0.0, 0.0, -fwd_s)
	var right_local: Vector3 = Vector3(-fwd_s, 0.0, 0.0)
	var ph: float = _get_active_stride_phase()
	if _gait_mode == GaitMode.MOVE_SLOW:
		# Two-beat diagonal trot: rhythmic 2x-per-stride airwash & gentle lateral shoulder rock
		var trot_pulse: float = 1.0 + 0.42 * sin(ph * 2.0 - 0.35)
		return aft_local * (6.2 * trot_pulse) + right_local * (1.25 * sin(ph)) + Vector3(0.0, 0.85 * sin(ph * 2.0 - 0.8), 0.0)
	elif _gait_mode == GaitMode.MOVE_FAST:
		# Sustained 14.5 m/s gallop slipstream with rhythmic +/-18% stride surge (keeps both mount tail & rider hair buoyantly elevated 55-70 deg in 1:1 phase!)
		var gal_pulse: float = 1.0 + 0.18 * sin(ph - 0.20)
		return aft_local * (14.5 * gal_pulse) + right_local * (2.6 * sin(ph + 0.65)) + Vector3(0.0, 2.2 * sin(ph - 0.75), 0.0)
	elif _gait_mode == GaitMode.SIGNATURE:
		if _is_sheet_mount(): # the hoofed mounts rear on the spot, so mane and tail hang and swing with the body; the lion has the wind of his leap
			return aft_local * (1.1 + 11.0 * _pounce(MountFelineLeap.POUNCE_WIND))
		var sig_pulse: float = 0.65 + 0.45 * sin(ph)
		return aft_local * (8.4 * sig_pulse) + Vector3(0.0, 2.1 * sin(ph - 0.4), 0.0)
	return Vector3.ZERO


func _compute_gait_stride_fur_heave() -> Vector3:
	# Returns Vector3(stride_vel_y, stride_acc_y, stride_billow) phase-locked to the active locomotion clip!
	# Even when Pelvis.location is kept level for strict G20/G24 girth clearance, a galloping/trotting lion
	# imparts heavy vertical suspension & forepaw-touchdown G-loads onto its solar mane & sternum brisket every stride!
	if _frozen_for_turntable or not _gait_slipstream_enabled:
		return Vector3.ZERO
	var ph: float = _get_active_stride_phase()
	if _gait_mode == GaitMode.MOVE_FAST:
		var v_y: float = 2.75 * sin(ph - 0.55)
		var a_y: float = 34.0 * cos(ph - 0.30)
		var billow: float = 1.02 * sin(ph - 0.85)
		return Vector3(v_y, a_y, billow)
	elif _gait_mode == GaitMode.MOVE_SLOW:
		var v_y_t: float = 1.15 * sin(ph * 2.0 - 0.50)
		var a_y_t: float = 16.0 * cos(ph * 2.0 - 0.25)
		var billow_t: float = 0.45 * sin(ph * 2.0 - 0.85)
		return Vector3(v_y_t, a_y_t, billow_t)
	elif _gait_mode == GaitMode.SIGNATURE:
		if _is_sheet_mount():
			return Vector3(0.0, 0.0, _pounce(MountFelineLeap.POUNCE_THROW))
		var v_y_s: float = 1.25 * cos(ph * 0.5)
		var a_y_s: float = -14.0 * sin(ph)
		var billow_s: float = 0.52 * sin(ph * 0.5)
		return Vector3(v_y_s, a_y_s, billow_s)
	return Vector3.ZERO


func _step_jump_kinematics(dt: float) -> void:
	if not _jump_active or _frozen_for_turntable:
		_jump_vel_y = 0.0
		_jump_acc_y = 0.0
		_jump_billow = 0.0
		if _jump_bascule_modifier != null and is_instance_valid(_jump_bascule_modifier):
			_jump_bascule_modifier.jump_active = false
			_jump_bascule_modifier.jump_u = 0.0
		if _rig_root != null and not _frozen_for_turntable:
			if absf(_rig_root.position.y) > 0.0005:
				_rig_root.position.y = lerpf(_rig_root.position.y, 0.0, minf(1.0, dt * 14.0))
			if absf(_rig_root.rotation.x) > 0.0005:
				_rig_root.rotation.x = lerpf(_rig_root.rotation.x, 0.0, minf(1.0, dt * 14.0))
		return

	if not _leaping or Engine.get_physics_frames() - _leap_frame > 3: # nobody follows the flight any more, such as after she has got off
		_jump_time += dt
	var u: float = clampf(_jump_time / MOUNT_JUMP_DURATION, 0.0, 1.0)
	if _jump_bascule_modifier != null and is_instance_valid(_jump_bascule_modifier):
		_jump_bascule_modifier.jump_active = true
		_jump_bascule_modifier.jump_u = u
	var fwd_s: float = _detect_mount_forward_sign()
	var pitch_sign: float = -fwd_s
	var y_off: float = 0.0
	var pitch_deg: float = 0.0
	if u < 0.16:
		# Phase 1: Feline crouch anticipation
		var t0: float = u / 0.16
		y_off = -0.062 * sin(t0 * PI)
		pitch_deg = -4.5 * sin(t0 * PI)
		_jump_vel_y = -0.55 * cos(t0 * PI)
		_jump_acc_y = 5.5
		_jump_billow = -0.22 * t0
	elif u < 0.48:
		# Phase 2: Powerful upward leap (+0.52 m) -> mane & brisket tuck backward-down
		var t1: float = (u - 0.16) / 0.32
		y_off = 0.52 * sin(t1 * PI * 0.5)
		pitch_deg = 13.5 * sin(t1 * PI)
		_jump_vel_y = lerpf(3.45, 0.15, t1)
		_jump_acc_y = lerpf(15.0, -9.81, t1)
		_jump_billow = lerpf(-0.50, 0.48, t1)
	elif u < 0.82:
		# Phase 3: Airborne apex & descent -> crown, cheek ruffs & brisket billow upward/outward!
		var t2: float = (u - 0.48) / 0.34
		y_off = 0.52 * cos(t2 * PI * 0.5)
		pitch_deg = -10.5 * sin(t2 * PI)
		var b_env: float = sin(t2 * PI)
		_jump_vel_y = lerpf(-0.15, -3.55, t2)
		_jump_acc_y = -9.81
		_jump_billow = 1.32 * (0.35 + 0.65 * b_env)
	else:
		# Phase 4: Heavy front-paw touchdown -> D'Alembert downward fur slam & damped rebound
		var t3: float = (u - 0.82) / 0.18
		y_off = -0.052 * sin(t3 * PI) * (1.0 - 0.35 * t3)
		pitch_deg = -3.2 * sin(t3 * PI) * (1.0 - t3)
		_jump_vel_y = lerpf(-1.15, 0.0, t3)
		_jump_acc_y = 26.5 * sin(t3 * PI) * (1.0 - 0.45 * t3)
		_jump_billow = lerpf(-0.36, 0.0, t3)

	if _rig_root != null:
		_rig_root.position.y = 0.0 if _leaping else y_off
		_rig_root.rotation.x = deg_to_rad(pitch_deg * pitch_sign)

	if _jump_time >= MOUNT_JUMP_DURATION:
		_jump_active = false
		_leaping = false
		_jump_time = 0.0
		_jump_vel_y = 0.0
		_jump_acc_y = 0.0
		_jump_billow = 0.0
		if _jump_bascule_modifier != null and is_instance_valid(_jump_bascule_modifier):
			_jump_bascule_modifier.jump_active = false
			_jump_bascule_modifier.jump_u = 0.0
		if _rig_root != null:
			_rig_root.position.y = 0.0
			_rig_root.rotation.x = 0.0


func _step_mount_aerodynamics(delta: float, step_fur_manually: bool) -> void:
	var dt: float = clampf(delta, 0.0001, 0.05)
	_wind_time_acc += dt

	var cur_yaw: float = global_rotation.y
	var angular_vel: float = 0.0
	if _has_last_yaw and dt > 0.0001:
		var dyaw: float = angle_difference(_last_yaw, cur_yaw)
		# Ignore instantaneous >38 deg single-frame camera-angle teleports in Quad-View rendering
		if absf(dyaw) < deg_to_rad(38.0):
			angular_vel = clampf(dyaw / dt, -7.5, 7.5)
	_last_yaw = cur_yaw
	_has_last_yaw = true

	_step_jump_kinematics(dt)

	# Organic +/-9% turbulent breath when steady wind is active.
	# Match PrincessCharacter AerodynamicPhysicsController 1:1: horiz_deg=0 blows front-to-back along mount's aft axis,
	# so the mount's solar mane and the seated Princess rider's hair & dress ALWAYS blow in the exact same physical 3D direction!
	var gust_breath: float = (1.0 + 0.09 * sin(_wind_time_acc * 3.4) + 0.05 * cos(_wind_time_acc * 5.9)) if _steady_wind_mps > 0.05 else 1.0
	var fwd_s_w: float = _detect_mount_forward_sign()
	var aft_local_w: Vector3 = Vector3(0.0, 0.0, -fwd_s_w)
	var right_local_w: Vector3 = Vector3(-fwd_s_w, 0.0, 0.0)
	var h_rad_w: float = deg_to_rad(_steady_wind_horiz_deg)
	var v_rad_w: float = deg_to_rad(_steady_wind_vert_deg)
	var steady_dir_sk: Vector3 = (
		right_local_w * (sin(h_rad_w) * cos(v_rad_w))
		+ Vector3.UP * sin(v_rad_w)
		+ aft_local_w * (cos(h_rad_w) * cos(v_rad_w))
	).normalized()
	var skel_basis_ws: Basis = _skeleton.global_transform.basis.orthonormalized() if (_skeleton != null and _skeleton.is_inside_tree()) else global_transform.basis.orthonormalized()
	var ambient_local_mps: Vector3 = skel_basis_ws.inverse() * _ambient_world_wind_mps if _ambient_world_wind_mps.length_squared() > 0.0001 else Vector3.ZERO
	var wind_local_mps: Vector3 = ((steady_dir_sk * (_steady_wind_mps * gust_breath) if _steady_wind_mps >= 0.005 else Vector3.ZERO) + _wind_gust_mps_world + ambient_local_mps).limit_length(28.0)
	var wind_ws: Vector3 = skel_basis_ws * wind_local_mps
	var slip_local_mps: Vector3 = _compute_gait_slipstream_local(_wind_time_acc)

	# Sync combined stage wind + world ambient wind + gait airspeed slipstream 1:1 to seated Princess rider!
	if _rider_char != null and is_instance_valid(_rider_char):
		var tot_air_sk: Vector3 = wind_local_mps + slip_local_mps
		var tot_spd: float = tot_air_sk.length()
		_rider_char.set_ambient_world_wind_mps(_ambient_world_wind_mps)
		if tot_spd >= 0.05:
			var r_comp: float = tot_air_sk.dot(right_local_w)
			var a_comp: float = tot_air_sk.dot(aft_local_w)
			var u_comp: float = tot_air_sk.y
			var eff_h_deg: float = clampf(rad_to_deg(atan2(r_comp, maxf(0.05, a_comp))) * 0.35, -28.0, 28.0)
			var eff_v_deg: float = clampf(rad_to_deg(asin(clampf(u_comp / tot_spd, -0.7, 0.7))) * 0.35, -12.0, 12.0)
			_rider_char.set_wind_vector(minf(tot_spd * 0.90, 26.5), eff_h_deg, eff_v_deg)
		else:
			_rider_char.set_wind_vector(0.0, 0.0, 0.0)

	var stride_heave: Vector3 = _compute_gait_stride_fur_heave()
	var eff_vel_y: float = _jump_vel_y + (stride_heave.x * 0.45 if _jump_active else stride_heave.x)
	var eff_acc_y: float = _jump_acc_y + (stride_heave.y * 0.35 if _jump_active else stride_heave.y)
	var eff_billow: float = clampf(_jump_billow + (stride_heave.z * 0.35 if _jump_active else stride_heave.z), -0.95, 1.45)

	if _fur_modifier != null and is_instance_valid(_fur_modifier):
		if not _frozen_for_turntable:
			var vp_cam: Camera3D = get_viewport().get_camera_3d() if (is_inside_tree() and get_viewport() != null) else null
			var over_22m: bool = (vp_cam != null and global_position.distance_squared_to(vp_cam.global_position) > 484.0)
			var sim_off: bool = (_spring_sim != null and is_instance_valid(_spring_sim) and not _spring_sim.active)
			_fur_modifier.lod_throttled = sim_off or over_22m
		_fur_modifier.set_aerodynamic_state(
			wind_local_mps,
			slip_local_mps,
			angular_vel,
			_jump_active or (_gait_mode == GaitMode.MOVE_FAST and not _frozen_for_turntable),
			eff_vel_y,
			eff_acc_y,
			eff_billow
		)
		if step_fur_manually:
			if _skeleton != null and _skeleton.is_inside_tree():
				_skeleton.force_update_all_bone_transforms()
			_fur_modifier.step_fur_physics(dt)

	var tangential_force: Vector3 = Vector3(-angular_vel * 0.20, 0.0, absf(angular_vel) * 0.08)
	var total_force: Vector3 = (wind_ws * 0.14) + _wind_impulse + tangential_force
	if _spring_sim != null and is_instance_valid(_spring_sim) and _spring_sim.get_setting_count() > 0:
		_spring_sim.set_external_force(total_force)

	_wind_impulse = _wind_impulse.lerp(Vector3.ZERO, minf(1.0, dt * 3.4))
	_wind_gust_mps_world = _wind_gust_mps_world.lerp(Vector3.ZERO, minf(1.0, dt * 2.6))
	if _wind_gust_mps_world.length_squared() < 0.0025:
		_wind_gust_mps_world = Vector3.ZERO


func step_fur_physics_deterministic(dt: float) -> void:
	_step_mount_aerodynamics(dt, true)
	if _resting_stirrups != null and not is_rider_visible():
		_resting_stirrups.step(dt)
	if _skeleton != null and _skeleton.is_inside_tree():
		_skeleton.force_update_all_bone_transforms()
	if is_rider_visible():
		_sync_rider_equestrian_suspension()
		refresh_mounted_rider_and_reins()
	else:
		_update_catenary_reins()


func set_fur_manual_step_mode(enabled: bool) -> void:
	if _fur_modifier != null and is_instance_valid(_fur_modifier):
		_fur_modifier.manual_step_mode = enabled
	if _resting_stirrups != null:
		_resting_stirrups.manual_step_mode = enabled


func set_gait_slipstream_enabled(enabled: bool) -> void:
	_gait_slipstream_enabled = enabled


func trigger_jump_billow() -> void:
	if _frozen_for_turntable or _jump_active:
		return
	_jump_active = true
	_jump_time = 0.0
	if _rider_char != null and is_instance_valid(_rider_char):
		_rider_char.trigger_jump_billow()


## The race has thrown the mount into the air, or once more while it is there: legs, back and rider take the poses of the jump.
func leap() -> void:
	if _frozen_for_turntable or (_mount_data != null and _mount_data.has_wings):
		return
	if not _leaping:
		_jump_time = 0.0
	_jump_active = true
	_leaping = true
	_leap_mps = 0.0
	_leap_rest = 0.0
	_leap_frame = Engine.get_physics_frames()


## Keeps the pose of a leap in step with the flight: `climb_mps` runs from the jump's own speed down to the same speed
## downward. If the ground lies deeper, the forelegs wait stretched out, and once it is there the mount gallops on.
func follow_leap(climb_mps: float, airborne: bool, delta: float) -> void:
	if not _leaping:
		return
	_leap_frame = Engine.get_physics_frames()
	_leap_mps = maxf(_leap_mps, climb_mps)
	_leap_rest = 0.0 if airborne else _leap_rest + delta
	var u: float = _jump_time / MOUNT_JUMP_DURATION
	if airborne:
		u = move_toward(u, remap(clampf(climb_mps / maxf(_leap_mps, 0.1), -1.0, 1.0), 1.0, -1.0, 0.18, 0.78), 3.2 * delta)
	elif u < (0.17 if _leap_mps > 0.0 else 0.30): # a hop over an edge, or a low roof stopped the jump: back the way it came
		u = move_toward(u, 0.0, 3.2 * delta)
		if u <= 0.0 and (_leap_mps > 0.0 or _leap_rest > 0.1):
			u = 1.0
	else:
		u = move_toward(u, 1.0, 1.6 * delta)
	_jump_time = u * MOUNT_JUMP_DURATION


func reset_jump_arc() -> void:
	_jump_active = false
	_leaping = false
	_jump_time = 0.0
	_jump_vel_y = 0.0
	_jump_acc_y = 0.0
	_jump_billow = 0.0
	if _jump_bascule_modifier != null and is_instance_valid(_jump_bascule_modifier):
		_jump_bascule_modifier.jump_active = false
		_jump_bascule_modifier.jump_u = 0.0
	if _rig_root != null:
		_rig_root.position.y = 0.0
		_rig_root.rotation.x = 0.0


func load_mount(md: MountData, cfg: Dictionary = {}) -> bool:
	if md == null or not md.is_valid():
		push_error("MountCharacter: Cannot load invalid MountData.")
		return false
	if not ResourceLoader.exists(md.scene_path):
		push_error("MountCharacter: Missing mount scene at %s" % md.scene_path)
		return false

	var packed: PackedScene = ResourceLoader.load(md.scene_path) as PackedScene
	if packed == null:
		push_error("MountCharacter: Failed to load PackedScene at %s" % md.scene_path)
		return false

	var prev_rider_vis: bool = _rider_visible
	var prev_rider_prof: PrincessProfile = _rider_profile
	var prev_gait: GaitMode = _gait_mode

	_clear_current_mount()

	_mount_data = md
	_rig_root = packed.instantiate() as Node3D
	if _rig_root == null:
		return false
	_rig_root.name = "MountRigRoot"
	add_child(_rig_root)

	_skeleton = _find_skeleton(_rig_root)
	_anim_player = _find_animation_player(_rig_root)
	_collect_meshes_and_tack(_rig_root)
	_locate_sockets()

	# Mandatory instance-local Skin duplication (8-racer safety)
	for mi: MeshInstance3D in _mesh_instances:
		if mi.skin != null:
			mi.skin = mi.skin.duplicate() as Skin

	_apply_mount_materials()
	_setup_alive_modifier()
	_setup_spring_simulator()
	_configure_animations()
	_measure_ground_gait_stride_speeds()
	_cantle_height = _measure_cantle()
	if MountRestingReins.fits(String(md.id), true) and _saddle_anchor != null and _rein_bit_l != null and _rein_bit_r != null: # measures the neck while the mount loads, not when she first draws a sword
		_resting_reins = MountRestingReins.new(String(md.id), _skeleton, _mesh_instances, _saddle_anchor, _rein_bit_l, _rein_bit_r)

	var merged_cfg: Dictionary = MountsProfile._normalize_config(MountsProfile.FALLBACK_CONFIG)
	if not md.default_config.is_empty():
		var norm_def: Dictionary = MountsProfile._normalize_config(md.default_config)
		for k: Variant in norm_def.keys():
			merged_cfg[String(k)] = norm_def[k]
	if not cfg.is_empty():
		var norm_in: Dictionary = MountsProfile._normalize_config(cfg)
		for k: Variant in norm_in.keys():
			merged_cfg[String(k)] = norm_in[k]

	apply_mount_config(merged_cfg)
	set_gait_mode(prev_gait)

	if prev_rider_vis:
		set_rider_visible(true, prev_rider_prof)

	_last_yaw = global_rotation.y
	mount_loaded.emit(_mount_data)
	return true


func apply_mount_config(cfg: Dictionary) -> void:
	if cfg.is_empty():
		return
	var norm: Dictionary = MountsProfile._normalize_config(cfg)
	for k: Variant in norm.keys():
		_current_config[String(k)] = norm[k]

	var body_primary: Color = _current_config.get("body_primary", Color(0.88, 0.80, 0.72, 1.0)) as Color
	var body_secondary: Color = _current_config.get("body_secondary", Color(0.96, 0.93, 0.88, 1.0)) as Color
	var body_trim: Color = _current_config.get("body_trim", Color(0.76, 0.62, 0.48, 1.0)) as Color
	var muzzle_color: Color = _current_config.get("muzzle_color", Color(0.94, 0.88, 0.82, 1.0)) as Color
	var paw_tips_color: Color = _current_config.get("paw_tips_color", Color(0.28, 0.20, 0.18, 1.0)) as Color
	var fur_collar_color: Color = _current_config.get("fur_collar_color", body_secondary) as Color
	var surface_texture: int = clampi(int(_current_config.get("surface_texture", 1)), 0, 5)
	var wing_surface_texture: int = clampi(int(_current_config.get("wing_surface_texture", -1)), -1, 5)
	var eff_wing_surface: int = wing_surface_texture if wing_surface_texture >= 0 else surface_texture
	var texture_relief: float = clampf(float(_current_config.get("texture_relief", 0.68)), 0.0, 1.0)
	var pattern_style: int = clampi(int(_current_config.get("pattern_style", 0)), 0, 9)
	var pattern_color: Color = _current_config.get("pattern_color", Color(0.98, 0.96, 0.92, 1.0)) as Color
	var pattern_intensity: float = clampf(float(_current_config.get("pattern_intensity", 0.0)), 0.0, 1.0)
	var pattern_scale: float = clampf(float(_current_config.get("pattern_scale", 1.0)), 0.6, 1.6)
	var wing_pattern_enabled: bool = bool(_current_config.get("wing_pattern_enabled", true))
	var stocking_height: float = clampf(float(_current_config.get("stocking_height", 0.35)), 0.0, 1.0)

	var mane_root: Color = _current_config.get("mane_root", Color(0.28, 0.16, 0.12, 1.0)) as Color
	var mane_tip: Color = _current_config.get("mane_tip", Color(0.68, 0.44, 0.24, 1.0)) as Color

	var wing_primary: Color = _current_config.get("wing_primary", Color(0.96, 0.94, 0.92, 1.0)) as Color
	var wing_secondary: Color = _current_config.get("wing_secondary", Color(0.86, 0.88, 0.96, 1.0)) as Color
	var wing_tips: Color = _current_config.get("wing_tips", Color(0.92, 0.78, 0.42, 1.0)) as Color

	var eye_top: Color = _current_config.get("eye_top", Color(0.18, 0.28, 0.56, 1.0)) as Color
	var eye_bottom: Color = _current_config.get("eye_bottom", Color(0.45, 0.76, 0.98, 1.0)) as Color
	var iris_style: int = clampi(int(_current_config.get("iris_style", 0)), 0, 5)
	if _mount_data != null and CLEAN_EYES.has(String(_mount_data.id)): # each has one kind of eye, whatever "Randomize" or an old save says
		iris_style = clampi(int(_mount_data.default_config.get("iris_style", 0)), 0, 5)

	var accent_primary: Color = _current_config.get("accent_primary", Color(0.22, 0.18, 0.17, 1.0)) as Color
	var accent_secondary: Color = _current_config.get("accent_secondary", Color(0.95, 0.84, 0.50, 1.0)) as Color

	var show_tack: bool = bool(_current_config.get("show_tack", true))
	var tack_primary: Color = _current_config.get("tack_primary", Color(0.56, 0.13, 0.23, 1.0)) as Color
	var tack_secondary: Color = _current_config.get("tack_secondary", Color(0.22, 0.13, 0.21, 1.0)) as Color
	var tack_trim: Color = _current_config.get("tack_trim", Color(0.92, 0.78, 0.42, 1.0)) as Color

	var body_outline_col: Color = Color(0.36, 0.40, 0.56, 1.0) if (body_primary.v > 0.88 and body_primary.s < 0.14) else body_primary.darkened(0.66)
	if _mount_data != null and String(_mount_data.id) in SHEET_MOUNTS:
		body_outline_col = Color(0.27, 0.20, 0.31, 1.0) if _is_white_coat() else body_primary.darkened(0.70)
	for bm: ShaderMaterial in _body_mats:
		var has_pat_tex: bool = bm.get_shader_parameter("mount_pattern_tex") != null
		bm.set_shader_parameter("primary_color", body_primary)
		bm.set_shader_parameter("secondary_color", body_secondary)
		bm.set_shader_parameter("trim_color", body_trim)
		bm.set_shader_parameter("mount_muzzle_color", muzzle_color)
		bm.set_shader_parameter("mount_paw_tips_color", paw_tips_color)
		bm.set_shader_parameter("mount_stocking_height", stocking_height)
		bm.set_shader_parameter("mount_surface_style", surface_texture)
		bm.set_shader_parameter("mount_texture_relief", texture_relief)
		bm.set_shader_parameter("mount_surface_uv_scale", 18.0 if surface_texture >= 4 else 22.0)
		bm.set_shader_parameter("use_mount_pattern", has_pat_tex and pattern_style > 0 and pattern_intensity > 0.001)
		bm.set_shader_parameter("mount_pattern_style", pattern_style)
		bm.set_shader_parameter("mount_pattern_color", pattern_color)
		bm.set_shader_parameter("mount_pattern_intensity", pattern_intensity)
		bm.set_shader_parameter("mount_pattern_scale", pattern_scale)
	for om: ShaderMaterial in _body_outline_mats:
		om.set_shader_parameter("outline_color", body_outline_col)
		if _mount_data != null and String(_mount_data.id) in SHEET_MOUNTS:
			om.set_shader_parameter("outline_width", 0.0055 if _is_white_coat() else (0.0034 if String(_mount_data.id) == "mount_pony" else 0.0046)) # the glow of the stage eats into the contour of a white coat

	var mane_tip_lum: float = mane_tip.r * 0.299 + mane_tip.g * 0.587 + mane_tip.b * 0.114
	var is_cool_white_mane: bool = (mane_tip_lum > 0.78 and mane_tip.s < 0.16 and (mane_root.r - mane_root.b) <= 0.06)
	var mane_outline_col: Color = Color(0.44, 0.48, 0.64, 1.0) if is_cool_white_mane else mane_root.lerp(mane_tip, 0.22).darkened(0.44)
	if _mount_data != null and (String(_mount_data.id) in SHEET_MOUNTS or String(_mount_data.id) in WINGED_HORSES):
		mane_outline_col = mane_root.darkened(0.58) # the drawn contour of the approved sheets
	for mm: ShaderMaterial in _mane_mats:
		mm.set_shader_parameter("hair_root_color", mane_root)
		mm.set_shader_parameter("hair_tip_color", mane_tip)
	var is_warm_collar: bool = (fur_collar_color.r - fur_collar_color.b) >= 0.04
	var mid_col_s: String = String(_mount_data.id) if _mount_data != null else ""
	var is_pony_collar: bool = (mid_col_s == "mount_pony")
	var is_kirin_collar: bool = (mid_col_s == "mount_kirin")
	var collar_root_col: Color = mane_root if is_pony_collar else (fur_collar_color * Color(0.88, 0.80, 0.695) if is_kirin_collar else (Color(
		fur_collar_color.r * 0.91,
		fur_collar_color.g * 0.80,
		fur_collar_color.b * 0.65,
		fur_collar_color.a
	) if is_warm_collar else fur_collar_color.darkened(0.24)))
	var collar_tip_col: Color = fur_collar_color
	var collar_outline_col: Color = mane_outline_col if is_pony_collar else (collar_root_col.darkened(0.42) if (is_warm_collar or is_kirin_collar) else Color(0.44, 0.48, 0.64, 1.0))
	if is_kirin_collar:
		collar_outline_col = fur_collar_color * Color(0.44, 0.347, 0.291)
	for cm: ShaderMaterial in _collar_mats:
		cm.set_shader_parameter("hair_root_color", collar_root_col)
		cm.set_shader_parameter("hair_tip_color", collar_tip_col)
	var fet_uses_mane_palette: bool = mid_col_s in SHEET_MOUNTS or mid_col_s == "mount_alicorn"
	var fet_tip_col: Color = mane_tip if fet_uses_mane_palette else paw_tips_color.lerp(muzzle_color, 0.35)
	var fet_root_col: Color = mane_root if fet_uses_mane_palette else Color(fet_tip_col.r * 0.93, fet_tip_col.g * 0.86, fet_tip_col.b * 0.76, fet_tip_col.a)
	if mid_col_s == "mount_alicorn": # small wings, paler than the mane
		fet_root_col = fet_root_col.lerp(Color.WHITE, 0.5)
		fet_tip_col = fet_tip_col.lerp(Color.WHITE, 0.3)
	var fet_outline_col: Color = mane_outline_col if fet_uses_mane_palette else body_outline_col.lerp(collar_outline_col, 0.45)
	for fm: ShaderMaterial in _fetlock_mats:
		fm.set_shader_parameter("hair_root_color", fet_root_col)
		fm.set_shader_parameter("hair_tip_color", fet_tip_col)
	for om: ShaderMaterial in _mane_outline_mats:
		om.set_shader_parameter("outline_color", mane_outline_col)
	for com: ShaderMaterial in _collar_outline_mats:
		com.set_shader_parameter("outline_color", collar_outline_col)
	for fom: ShaderMaterial in _fetlock_outline_mats:
		fom.set_shader_parameter("outline_color", fet_outline_col)

	var wing_outline_col: Color = wing_primary.darkened(0.58)
	var id_w_l: String = String(_mount_data.id).to_lower() if _mount_data != null else ""
	var is_feathered_w_mount: bool = (
		id_w_l.contains("pegasus")
		or id_w_l.contains("griffin")
		or id_w_l.contains("alicorn")
	)
	var wings_are_painted: bool = is_feathered_w_mount or (_mount_data != null and _mount_data.has_wings and _resolve_mount_mask("res://assets/mounts/masks/%s_wing_detail.png" % String(_mount_data.id)) != null)
	for wm: ShaderMaterial in _wing_mats:
		var has_w_pat_tex: bool = wm.get_shader_parameter("mount_pattern_tex") != null
		wm.set_shader_parameter("primary_color", wing_primary)
		wm.set_shader_parameter("secondary_color", wing_secondary)
		wm.set_shader_parameter("trim_color", wing_tips)
		wm.set_shader_parameter("mount_surface_style", eff_wing_surface)
		# Option W-A single-feather UV0 plumes carry baked 1024px barb masks: disable corduroy surface-atlas striping on feathered avian wings!
		var has_w_surf_tex: bool = wm.get_shader_parameter("mount_surface_tex") != null
		wm.set_shader_parameter("use_mount_surface_tex", (not is_feathered_w_mount) and has_w_surf_tex)
		wm.set_shader_parameter("mount_texture_relief", 0.0 if wings_are_painted else texture_relief * 0.72)
		wm.set_shader_parameter("mount_surface_uv_scale", 2.8 if is_feathered_w_mount else (12.0 if eff_wing_surface >= 4 else 14.0))
		wm.set_shader_parameter("use_mount_pattern", has_w_pat_tex and wing_pattern_enabled and pattern_style > 0 and pattern_intensity > 0.001)
		wm.set_shader_parameter("mount_pattern_style", pattern_style)
		wm.set_shader_parameter("mount_pattern_color", pattern_color)
		wm.set_shader_parameter("mount_pattern_intensity", pattern_intensity * 0.85)
		wm.set_shader_parameter("mount_pattern_scale", pattern_scale)
	for om: ShaderMaterial in _wing_outline_mats:
		om.set_shader_parameter("outline_color", wing_outline_col)

	var accent_outline_col: Color = accent_primary.darkened(0.65)
	for am: ShaderMaterial in _accent_mats:
		am.set_shader_parameter("primary_color", accent_primary)
		am.set_shader_parameter("secondary_color", accent_secondary)
		am.set_shader_parameter("trim_color", accent_secondary.lightened(0.28))
		am.set_shader_parameter("use_mount_surface_tex", false)
		am.set_shader_parameter("use_mount_pattern", false)
	for om: ShaderMaterial in _accent_outline_mats:
		om.set_shader_parameter("outline_color", accent_outline_col)

	if _mount_data != null and String(_mount_data.id) == "mount_griffin": # an eagle's eye glows brighter than a saved colour can be
		eye_bottom = Color(eye_bottom.r * 1.25, eye_bottom.g * 1.25, eye_bottom.b * 1.25)
	for im: ShaderMaterial in _iris_mats:
		im.set_shader_parameter("iris_top_color", eye_top)
		im.set_shader_parameter("iris_bottom_color", eye_bottom)
		im.set_shader_parameter("iris_style", iris_style)

	var lash_col: Color = Color(0.03, 0.02, 0.03, 1.0)
	for elm: ShaderMaterial in _eyelash_mats:
		elm.set_shader_parameter("base_tint", lash_col)
		elm.set_shader_parameter("shadow_color", Color(0.02, 0.01, 0.02, 1.0))
		elm.set_shader_parameter("hemi_sky_color", Color(0.02, 0.01, 0.02, 1.0))
		elm.set_shader_parameter("hemi_ground_color", Color(0.02, 0.01, 0.02, 1.0))
		elm.set_shader_parameter("shadow_depth", 1.0)
		elm.set_shader_parameter("dark_dye_fold_lift", 0.0)
		elm.set_shader_parameter("velvet_sheen", 0.0)
		elm.set_shader_parameter("scale_sheen_intensity", 0.0)
		elm.set_shader_parameter("cel_threshold", 0.99)
		elm.set_shader_parameter("cel_softness", 0.01)
		elm.set_shader_parameter("backlight_rim_intensity", 0.0)

	var tack_outline_col: Color = tack_primary.darkened(0.66)
	for tm: ShaderMaterial in _tack_mats:
		tm.set_shader_parameter("primary_color", tack_primary)
		tm.set_shader_parameter("secondary_color", tack_secondary)
		tm.set_shader_parameter("trim_color", tack_trim)
		tm.set_shader_parameter("base_tint", _plain_leather())
	for om: ShaderMaterial in _tack_outline_mats:
		om.set_shader_parameter("outline_color", tack_outline_col)

	for tn: Node3D in _tack_nodes:
		if is_instance_valid(tn):
			tn.visible = show_tack
	if _rein_mat != null:
		_rein_mat.set_shader_parameter("base_tint", _rein_tint())
	if _rein_outline_mat != null:
		_rein_outline_mat.set_shader_parameter("outline_color", Color(0.12, 0.06, 0.04, 1.0))
	if _rein_mesh_inst != null and is_instance_valid(_rein_mesh_inst):
		_rein_mesh_inst.visible = show_tack

	_sync_atmosphere_to_materials()
	_update_catenary_reins()
	config_applied.emit(_current_config)


func set_gait_mode(mode: GaitMode, blend_sec: float = 0.25, from_sec: float = 0.0) -> void:
	_gait_mode = mode
	if _anim_player != null:
		var target_name: String = GAIT_ANIM_NAMES[clampi(int(mode), 0, GAIT_ANIM_NAMES.size() - 1)]
		var resolved: StringName = _resolve_animation_name(target_name)
		if not resolved.is_empty():
			_anim_player.play(resolved, blend_sec)
			if from_sec > 0.0:
				_anim_player.seek(from_sec)
	_update_rider_seat_offset()
	gait_changed.emit(_gait_mode)


func get_gait_mode() -> GaitMode:
	return _gait_mode


func set_rider_visible(show_rider: bool, rider_profile: PrincessProfile = null) -> void:
	_rider_visible = show_rider
	if rider_profile != null:
		_rider_profile = rider_profile

	if not show_rider:
		_despawn_rider()
		return

	if _rig_root == null:
		return

	var prof: PrincessProfile = _rider_profile
	if prof == null:
		var sm: Node = get_node_or_null("/root/SaveManager")
		if sm != null and sm.get("current_profile") is PrincessProfile:
			prof = sm.get("current_profile") as PrincessProfile
		else:
			prof = PrincessProfile.new()
	prof = _ensure_clothed_rider_profile(prof)
	_rider_profile = prof

	if _rider_char == null or not is_instance_valid(_rider_char):
		_spawn_rider(prof)
	else:
		_rider_char.apply_profile(prof)
		_draw_in_seated_skin(prof)
		_update_rider_seat_offset()
		_rider_char.apply_atmosphere_params(
			_atmo_rim_intensity,
			_atmo_rim_color,
			_atmo_shadow_depth,
			_atmo_shadow_color,
			_atmo_dapple_intensity,
			_atmo_dapple_offset,
			_atmo_theatrical_twilight,
			_atmo_hemi_sky,
			_atmo_hemi_ground
		)
		_rider_char.set_sun_direction(_last_light_forward_ws)
	refresh_mounted_rider_and_reins()


func refresh_mounted_rider_and_reins() -> void:
	if _alive_modifier != null and is_instance_valid(_alive_modifier):
		_alive_modifier.has_seated_rider = is_rider_visible()
	if not is_rider_visible():
		_update_catenary_reins()
		return
	if _skeleton != null and _skeleton.is_inside_tree():
		_skeleton.force_update_all_bone_transforms()
	_sync_rider_equestrian_suspension()
	if _alive_modifier != null and is_instance_valid(_alive_modifier) and _alive_modifier.active and _skeleton != null and _skeleton.is_inside_tree():
		_apply_alive_overlay()
		_skeleton.force_update_all_bone_transforms()
	_step_rein_hold()
	_update_rider_rein_grips()
	if _rider_char != null and _rider_char.appearance != null:
		_rider_char.set_quiver_mounted_posture(true)
		var r_skel: Skeleton3D = _rider_char.appearance.get_skeleton()
		if r_skel != null and r_skel.is_inside_tree():
			if _rider_seated_mod != null and is_instance_valid(_rider_seated_mod):
				_rider_seated_mod._process_modification_with_delta(1.0 / 60.0)
			var r_ac_rf: PrincessAnimationController = _rider_char.get_animation_controller()
			if r_ac_rf != null and is_instance_valid(r_ac_rf) and not r_ac_rf.deterministic_clip_override.is_empty():
				r_ac_rf._process_modification_with_delta(1.0 / 60.0)
			r_skel.force_update_all_bone_transforms()
	_sync_rider_collision_envelope()
	_prev_rein_bl = Vector3(999.0, 999.0, 999.0)
	_prev_rein_br = Vector3(999.0, 999.0, 999.0)
	_update_catenary_reins()
	if _rider_char != null and is_instance_valid(_rider_char) and _compute_gait_slipstream_local(_wind_time_acc).length() < 0.05 and _wind_gust_mps_world.length() < 0.05:
		_rider_char.set_wind_vector(_steady_wind_mps, _steady_wind_horiz_deg, _steady_wind_vert_deg)


## Runs the alive layer once outside the skeleton's own update and remembers what it changed.
func _apply_alive_overlay() -> void:
	_release_alive_overlay()
	var before: Array[Array] = []
	for bi: int in range(_skeleton.get_bone_count()):
		before.append(_bone_pose(bi))
	_alive_modifier._process_modification_with_delta(0.0)
	for bi: int in range(before.size()):
		var after: Array = _bone_pose(bi)
		if after != before[bi]:
			_alive_overlay[bi] = [before[bi], after]


func _bone_pose(bi: int) -> Array:
	return [_skeleton.get_bone_pose_rotation(bi), _skeleton.get_bone_pose_position(bi), _skeleton.get_bone_pose_scale(bi)]


## Takes the overlay off again, except where a clip has moved the bone since. Otherwise bones without a track, such as the
## jaw and the end of the tail, would turn further with every call.
func _release_alive_overlay() -> void:
	_lift_alive_overlay()
	_alive_overlay.clear()


## The same inside the skeleton's update, where the layer comes on anew. The skeleton puts the overlay back afterwards.
func _lift_alive_overlay() -> void:
	if _skeleton != null and is_instance_valid(_skeleton):
		for bi: int in _alive_overlay:
			var before: Array = _alive_overlay[bi][0]
			var after: Array = _alive_overlay[bi][1]
			if _skeleton.get_bone_pose_rotation(bi) == after[0]:
				_skeleton.set_bone_pose_rotation(bi, before[0])
			if _skeleton.get_bone_pose_position(bi) == after[1]:
				_skeleton.set_bone_pose_position(bi, before[1])
			if _skeleton.get_bone_pose_scale(bi) == after[2]:
				_skeleton.set_bone_pose_scale(bi, before[2])


func is_rider_visible() -> bool:
	return _rider_visible and _rider_char != null and is_instance_valid(_rider_char) and _rider_char.visible


func get_mount_data() -> MountData:
	return _mount_data


func get_mount_forward_sign() -> float:
	return _detect_mount_forward_sign()


func get_saddle_anchor_world_position() -> Vector3:
	if _saddle_anchor != null and is_instance_valid(_saddle_anchor) and _saddle_anchor.is_inside_tree():
		return _saddle_anchor.global_position
	return global_position + Vector3(0.0, 1.15, 0.0)


func set_rider_ik_influence(weight: float) -> void:
	if _rider_seated_mod != null and is_instance_valid(_rider_seated_mod):
		_rider_seated_mod.influence = clampf(weight, 0.0, 1.0)


func _measure_ground_gait_stride_speeds() -> void:
	_gait_natural_speed_1x.clear()
	_gait_stride_length_m.clear()
	_gait_clip_duration_s.clear()
	if _mount_data == null or _mount_data.has_wings or _skeleton == null or _anim_player == null:
		return
	var pelv_i: int = _skeleton.find_bone("Pelvis")
	var head_i: int = _skeleton.find_bone("Head")
	if pelv_i < 0 or head_i < 0:
		return
	var p_pel0: Vector3 = _skeleton.get_bone_global_rest(pelv_i).origin
	var p_hd0: Vector3 = _skeleton.get_bone_global_rest(head_i).origin
	var fwd_sign: float = -1.0 if p_hd0.z < p_pel0.z else 1.0
	var foot_names: PackedStringArray = PackedStringArray(["FrontFoot_L", "FrontFoot_R", "RearFoot_L", "RearFoot_R"])
	var f_idx: PackedInt32Array = PackedInt32Array()
	for fn: String in foot_names:
		var bi: int = _skeleton.find_bone(fn)
		if bi >= 0:
			f_idx.append(bi)
	if f_idx.is_empty():
		return

	var prev_anim: StringName = _anim_player.current_animation
	var prev_playing: bool = _anim_player.is_playing()
	var n_s: int = 36
	for g_mode: int in [GaitMode.MOVE_SLOW, GaitMode.MOVE_FAST]:
		var target_name: String = GAIT_ANIM_NAMES[g_mode]
		var resolved: StringName = _resolve_animation_name(target_name)
		if resolved.is_empty() or not _anim_player.has_animation(resolved):
			continue
		var anim: Animation = _anim_player.get_animation(resolved)
		if anim == null or anim.length <= 0.01:
			continue
		var dur: float = anim.length
		var dt: float = dur / float(n_s)
		var f_pts: Array = []
		for _j: int in range(f_idx.size()):
			f_pts.append(PackedVector3Array())
		for k: int in range(n_s):
			_anim_player.play(resolved, 0.0)
			_anim_player.seek((float(k) / float(n_s)) * dur, true)
			_skeleton.force_update_all_bone_transforms()
			for j: int in range(f_idx.size()):
				var pa: PackedVector3Array = f_pts[j] as PackedVector3Array
				pa.append(_skeleton.get_bone_global_pose(f_idx[j]).origin)
				f_pts[j] = pa
		var v_sum: float = 0.0
		var v_cnt: int = 0
		for j: int in range(f_idx.size()):
			var pts: PackedVector3Array = f_pts[j] as PackedVector3Array
			var fymin: float = 999.0
			for p: Vector3 in pts:
				fymin = minf(fymin, p.y)
			var iv_sum: float = 0.0
			var iv_cnt: int = 0
			var av_sum: float = 0.0
			var av_cnt: int = 0
			for k: int in range(n_s):
				var kp: int = (k - 1 + n_s) % n_s
				var kn: int = (k + 1) % n_s
				var vb: float = -((pts[kn].z - pts[kp].z) * fwd_sign) / (2.0 * dt)
				if pts[k].y <= fymin + 0.045 and vb > 0.05:
					av_sum += vb
					av_cnt += 1
					if pts[kp].y <= fymin + 0.045 and pts[kn].y <= fymin + 0.045:
						iv_sum += vb
						iv_cnt += 1
			if iv_cnt >= 2:
				v_sum += iv_sum / float(iv_cnt)
				v_cnt += 1
			elif av_cnt > 0:
				v_sum += av_sum / float(av_cnt)
				v_cnt += 1
		if v_cnt > 0:
			var v1x: float = v_sum / float(v_cnt)
			_gait_natural_speed_1x[g_mode] = v1x
			_gait_stride_length_m[g_mode] = v1x * dur
			_gait_clip_duration_s[g_mode] = dur
	_anim_player.stop()
	_skeleton.reset_bone_poses()
	_skeleton.force_update_all_bone_transforms()
	if prev_playing and not prev_anim.is_empty():
		_anim_player.play(prev_anim, 0.0)


func get_gait_stride_length_m(mode: GaitMode) -> float:
	return float(_gait_stride_length_m.get(int(mode), 0.0))


func update_motion_visuals(
	speed_mps: float,
	max_speed_mps: float,
	is_airborne_or_flying: bool = false,
	force_signature: bool = false
) -> void:
	var norm_spd: float = clampf(speed_mps / maxf(1.0, max_speed_mps), 0.0, 1.4)
	var winged: bool = _mount_data != null and _mount_data.has_wings
	var was_leap: bool = _surge.now == MountSurge.LEAP
	if not winged and _anim_player != null:
		var playing: bool = _gait_mode == GaitMode.SIGNATURE and _anim_player.is_playing()
		var at: float = _anim_player.current_animation_position if playing else 0.0
		var left: float = _anim_player.current_animation_length - at if playing else 0.0
		_surge.step(force_signature, speed_mps, _jump_bascule_modifier != null and _jump_bascule_modifier.feline, _leaping, at, left)
	var desired_gait: GaitMode = GaitMode.IDLE
	if _surge.now != MountSurge.NONE or (force_signature and winged):
		desired_gait = GaitMode.SIGNATURE
	elif is_airborne_or_flying and winged:
		desired_gait = GaitMode.MOVE_FAST if norm_spd >= 0.42 else GaitMode.MOVE_SLOW
	else:
		if speed_mps < 0.45:
			desired_gait = GaitMode.IDLE
		elif norm_spd < 0.44:
			desired_gait = GaitMode.MOVE_SLOW
		else:
			desired_gait = GaitMode.MOVE_FAST

	if _surge.now == MountSurge.LEAP and not was_leap:
		set_gait_mode(desired_gait, MountSurge.LEAP_BLEND, MountSurge.LEAP_FROM)
	elif desired_gait != _gait_mode:
		if was_leap and desired_gait == GaitMode.MOVE_FAST and not _leaping:
			set_gait_mode(desired_gait, MountSurge.LEAP_BLEND, MountSurge.GALLOP_FROM)
		else:
			set_gait_mode(desired_gait)

	if _anim_player != null:
		var anim_scale: float = 1.0
		var is_ground_gait: bool = not is_airborne_or_flying and not winged
		if _surge.now == MountSurge.LEAP:
			anim_scale = MountSurge.LEAP_RATE
		elif is_ground_gait and (desired_gait == GaitMode.MOVE_SLOW or desired_gait == GaitMode.MOVE_FAST):
			var stride_m: float = float(_gait_stride_length_m.get(int(desired_gait), 0.0))
			var clip_dur: float = float(_gait_clip_duration_s.get(int(desired_gait), 0.0))
			if stride_m > 0.20 and clip_dur > 0.05:
				# Playback rate directly from authored stride length & live ground speed:
				#   cycles_per_sec = speed_mps / stride_m  =>  speed_scale = cycles_per_sec * clip_dur
				var raw_scale: float = (speed_mps / stride_m) * clip_dur
				var is_pony: bool = (_mount_data != null and String(_mount_data.id) == "mount_pony")
				if desired_gait == GaitMode.MOVE_SLOW:
					anim_scale = clampf(raw_scale, 0.35, 2.60)
				else:
					var max_hz: float = 3.35 if is_pony else 2.85
					var most: float = 1.26 if _mount_data != null and String(_mount_data.id) == "mount_kirin" else 1.20 # its stride is short for its speed
					anim_scale = clampf(raw_scale, 0.45, maxf(most, max_hz * clip_dur))
			else:
				anim_scale = clampf(speed_mps / 6.0, 0.45, 2.0)
		elif desired_gait == GaitMode.MOVE_SLOW:
			anim_scale = clampf(lerpf(0.84, 1.24, norm_spd / 0.44), 0.80, 1.28)
		elif desired_gait == GaitMode.MOVE_FAST:
			anim_scale = clampf(lerpf(0.90, 1.32, (norm_spd - 0.44) / 0.66), 0.88, 1.36)
		if _leaping:
			anim_scale = minf(anim_scale, 0.35) # the back of the galloping clip must not rock in the air
		# The rate also holds for the clip that fades out: a gallop that suddenly ran at the rate of the trot would whip its legs.
		_anim_player.speed_scale = minf(anim_scale, _anim_player.speed_scale + 6.0 * get_physics_process_delta_time())

	# Feed rig-local aft aerodynamic slipstream (horiz_deg = 0 blows front-to-back along mount aft axis!)
	set_wind_vector(clampf(speed_mps * 0.82, 0.0, 22.0), 0.0, -6.0 if is_airborne_or_flying else 0.0)


func reset_motion_visuals(reset_sim: bool = true) -> void:
	reset_jump_arc()
	_surge.reset()
	set_gait_mode(GaitMode.IDLE)
	if _anim_player != null and is_instance_valid(_anim_player):
		_anim_player.speed_scale = 1.0
	set_wind_vector(0.0, 0.0, 0.0)
	_wind_impulse = Vector3.ZERO
	_wind_gust_mps_world = Vector3.ZERO
	_has_last_yaw = false
	if reset_sim:
		if _alive_modifier != null and is_instance_valid(_alive_modifier):
			_alive_modifier.reset_procedural_state()
		if _fur_modifier != null and is_instance_valid(_fur_modifier):
			_fur_modifier.reset_simulation()
		if _spring_sim != null and is_instance_valid(_spring_sim) and _spring_sim.has_method("reset"):
			_spring_sim.call("reset")
	if _rider_char != null and is_instance_valid(_rider_char):
		_rider_char.set_wind_vector(0.0, 0.0, 0.0)
		if reset_sim:
			_rider_char.reset_cloth_physics()


func sync_rider_seat_offset() -> void:
	_update_rider_seat_offset()


func attach_live_rider(external_princess: PrincessCharacter) -> bool:
	if external_princess == null or not is_instance_valid(external_princess) or _rig_root == null:
		return false
	if _rider_char != null and _rider_char != external_princess:
		_despawn_rider()

	_owns_rider_instance = false
	_rider_visible = true
	_rider_profile = external_princess.current_profile

	var parent_anchor: Node3D = _saddle_anchor if _saddle_anchor != null else _rig_root
	if _rider_mount_root == null or not is_instance_valid(_rider_mount_root):
		_rider_mount_root = Node3D.new()
		_rider_mount_root.name = "MountedRiderRoot"
		parent_anchor.add_child(_rider_mount_root)

	var mount_fwd_sign: float = _detect_mount_forward_sign()
	_rider_mount_root.rotation = Vector3(0.0, PI if mount_fwd_sign > 0.0 else 0.0, 0.0)

	_rider_char = external_princess
	_rider_char.idle_motion_enabled = false
	var r_skel_attach: Skeleton3D = _rider_char.appearance.get_skeleton() if _rider_char.appearance != null else null
	if r_skel_attach != null:
		for ch_idx: int in range(r_skel_attach.get_child_count()):
			var cn: Node = r_skel_attach.get_child(ch_idx)
			if cn is PrincessFootLocomotionModifier3D:
				(cn as PrincessFootLocomotionModifier3D).active = false
				(cn as PrincessFootLocomotionModifier3D).influence = 0.0

	if _rider_char.get_parent() != _rider_mount_root:
		_rider_char.set_live_reparenting(true)
		if _rider_char.get_parent() != null:
			_rider_char.reparent(_rider_mount_root, false)
		else:
			_rider_mount_root.add_child(_rider_char)
		_rider_char.set_live_reparenting(false)
	_rider_char.rotation = Vector3.ZERO
	_rider_char.scale = Vector3.ONE
	_rider_char.reset_cloth_physics()
	_rider_char.apply_atmosphere_params(
		_atmo_rim_intensity,
		_atmo_rim_color,
		_atmo_shadow_depth,
		_atmo_shadow_color,
		_atmo_dapple_intensity,
		_atmo_dapple_offset,
		_atmo_theatrical_twilight,
		_atmo_hemi_sky,
		_atmo_hemi_ground
	)
	_rider_char.set_sun_direction(_last_light_forward_ws)
	_draw_in_seated_skin(_rider_profile)
	_update_rider_seat_offset()
	_attach_rider_ik()
	refresh_mounted_rider_and_reins()
	return true


func detach_live_rider(reparent_target: Node3D = null, preserve_gpu_for_caller_reparent: bool = false) -> PrincessCharacter:
	if _rider_char == null or not is_instance_valid(_rider_char):
		_rider_visible = false
		_owns_rider_instance = true
		return null

	var detached: PrincessCharacter = _rider_char
	if _rider_own_zones >= 0:
		detached.set_hidden_body_zones(_rider_own_zones)
		_rider_own_zones = -1
	if detached.aero != null and is_instance_valid(detached.aero):
		detached.aero.suppress_rig_jump_y = false
	var d_ac: PrincessAnimationController = detached.get_animation_controller()
	if d_ac != null and is_instance_valid(d_ac):
		d_ac.set_mounted_couched_lance(false)
		d_ac.cancel_bow_aim()
		d_ac.is_mounted_mode = false
	var r_skel: Skeleton3D = detached.appearance.get_skeleton() if detached.appearance != null else null
	if r_skel != null:
		if r_skel.skeleton_updated.is_connected(_on_rider_skeleton_updated):
			r_skel.skeleton_updated.disconnect(_on_rider_skeleton_updated)
		if _rider_seated_mod != null and is_instance_valid(_rider_seated_mod):
			if _rider_seated_mod.get_parent() == r_skel:
				r_skel.remove_child(_rider_seated_mod)
			_rider_seated_mod.queue_free()
		r_skel.reset_bone_poses()

	detached.set_mounted_collision_envelope(false, PackedVector3Array(), PackedVector3Array(), PackedFloat32Array())
	detached.set_quiver_mounted_posture(false)
	detached.set_wind_vector(0.0, 0.0, 0.0)
	if _alive_modifier != null and is_instance_valid(_alive_modifier):
		_alive_modifier.has_seated_rider = false
	detached.set_forward_speed(0.0)
	detached.reset_cloth_physics()
	if _anim_player != null:
		_anim_player.speed_scale = 1.0 # from here on update_motion_visuals() no longer sets it

	var has_target: bool = reparent_target != null and is_instance_valid(reparent_target)
	if has_target:
		detached.set_live_reparenting(true)
		if detached.get_parent() != null:
			detached.reparent(reparent_target, false)
		else:
			reparent_target.add_child(detached)
		detached.set_live_reparenting(false)
	else:
		detached.set_live_reparenting(preserve_gpu_for_caller_reparent)
		if detached.get_parent() != null:
			detached.get_parent().remove_child(detached)

	detached.position = Vector3.ZERO
	detached.rotation = Vector3.ZERO
	detached.scale = Vector3.ONE

	_rider_ik_solved_once = false
	_rein_hold = Vector2.ZERO
	_rein_fists.fill(Vector3.ZERO)
	_rider_seated_mod = null
	_rider_char = null
	_rider_visible = false
	_owns_rider_instance = true
	_rein_grip_l = null
	_rein_grip_r = null
	if _rider_mount_root != null and is_instance_valid(_rider_mount_root):
		if _rider_mount_root.get_parent() != null:
			_rider_mount_root.get_parent().remove_child(_rider_mount_root)
		_rider_mount_root.queue_free()
	_rider_mount_root = null
	if _anim_player != null:
		_anim_player.speed_scale = 1.0
	set_gait_mode(GaitMode.IDLE)
	_update_catenary_reins()
	return detached


func get_rider_character() -> PrincessCharacter:
	return _rider_char


func set_wind_vector(strength_mps: float, horiz_deg: float, vert_deg: float) -> void:
	_steady_wind_mps = clampf(strength_mps, 0.0, 28.0)
	_steady_wind_horiz_deg = clampf(horiz_deg, -180.0, 180.0)
	_steady_wind_vert_deg = clampf(vert_deg, -45.0, 45.0)
	var h_rad: float = deg_to_rad(_steady_wind_horiz_deg)
	var v_rad: float = deg_to_rad(_steady_wind_vert_deg)
	# Stage/world wind vector: horiz_deg=0 blows front-to-back along stage +Z (matching PrincessCharacter AerodynamicPhysicsController 1:1)
	var dir_ws: Vector3 = Vector3(sin(h_rad) * cos(v_rad), sin(v_rad), cos(h_rad) * cos(v_rad)).normalized()
	_steady_wind_mps_world = dir_ws * _steady_wind_mps if _steady_wind_mps >= 0.005 else Vector3.ZERO
	_steady_wind_force = _steady_wind_mps_world * 0.14
	if _rider_char != null and is_instance_valid(_rider_char):
		var tot_air_r: Vector3 = _compute_gait_slipstream_local(_wind_time_acc)
		if _steady_wind_mps >= 0.005 or tot_air_r.length() < 0.05:
			_rider_char.set_wind_vector(_steady_wind_mps, _steady_wind_horiz_deg, _steady_wind_vert_deg)


func set_ambient_world_wind_mps(wind_ws: Vector3, gust_env: float = 0.0) -> void:
	_ambient_world_wind_mps = wind_ws.limit_length(28.0)
	if _alive_modifier != null and not _frozen_for_turntable:
		var spd_w: float = _ambient_world_wind_mps.length()
		var target_e: float = clampf((spd_w / 14.0) * (0.45 + 0.95 * gust_env), 0.0, 1.8)
		if target_e > _alive_modifier.wind_gust_energy:
			_alive_modifier.wind_gust_energy = lerpf(_alive_modifier.wind_gust_energy, target_e, 0.28)


func trigger_wind_gust(strength: float = 1.0) -> void:
	var s: float = clampf(strength, 0.1, 3.0)
	var fwd_s_g: float = _detect_mount_forward_sign()
	var aft_g: Vector3 = Vector3(0.0, 0.0, -fwd_s_g)
	var right_g: Vector3 = Vector3(-fwd_s_g, 0.0, 0.0)
	var h_rad_g: float = deg_to_rad(_steady_wind_horiz_deg if _steady_wind_mps > 0.05 else 18.0)
	var gust_dir_sk: Vector3 = (right_g * sin(h_rad_g) + Vector3.UP * 0.16 + aft_g * cos(h_rad_g)).normalized()
	_wind_gust_mps_world = (_wind_gust_mps_world + gust_dir_sk * (10.5 * s)).limit_length(28.0)
	_wind_impulse += Vector3(1.6 * s, 0.35 * s, 2.2 * s)
	if _alive_modifier != null:
		_alive_modifier.wind_gust_energy = clampf(_alive_modifier.wind_gust_energy + s, 0.0, 2.5)
	if _rider_char != null and is_instance_valid(_rider_char):
		_rider_char.apply_wind_gust(Vector3(1.4 * s, 0.25 * s, 1.8 * s))


func apply_atmosphere_params(
	rim_intensity: float,
	rim_color: Color,
	shadow_depth: float,
	shadow_color: Color,
	dapple_intensity: float = 0.0,
	dapple_offset: float = 0.0,
	theatrical_twilight: bool = false,
	hemi_sky: Color = Color(0.82, 0.90, 1.0, 1.0),
	hemi_ground: Color = Color(0.42, 0.36, 0.62, 1.0)
) -> void:
	_atmo_rim_intensity = clampf(rim_intensity, 0.0, 2.0)
	_atmo_rim_color = rim_color
	_atmo_shadow_depth = clampf(shadow_depth, 0.2, 1.4)
	_atmo_shadow_color = shadow_color
	_atmo_dapple_intensity = clampf(dapple_intensity, 0.0, 1.0)
	_atmo_dapple_offset = clampf(dapple_offset, -1.0, 1.0)
	_atmo_theatrical_twilight = theatrical_twilight
	_atmo_hemi_sky = hemi_sky
	_atmo_hemi_ground = hemi_ground
	_sync_atmosphere_to_materials()
	if _rider_char != null and is_instance_valid(_rider_char):
		_rider_char.apply_atmosphere_params(
			_atmo_rim_intensity,
			_atmo_rim_color,
			_atmo_shadow_depth,
			_atmo_shadow_color,
			_atmo_dapple_intensity,
			_atmo_dapple_offset,
			_atmo_theatrical_twilight,
			_atmo_hemi_sky,
			_atmo_hemi_ground
		)


func apply_stage_atmosphere(
	rim_intensity: float,
	rim_color: Color,
	shadow_depth: float,
	shadow_color: Color,
	dapple_intensity: float = 0.0,
	dapple_offset: float = 0.0,
	theatrical_twilight: bool = false,
	hemi_sky: Color = Color(0.82, 0.90, 1.0, 1.0),
	hemi_ground: Color = Color(0.42, 0.36, 0.62, 1.0)
) -> void:
	apply_atmosphere_params(
		rim_intensity,
		rim_color,
		shadow_depth,
		shadow_color,
		dapple_intensity,
		dapple_offset,
		theatrical_twilight,
		hemi_sky,
		hemi_ground
	)


func set_dapple_intensity(val: float) -> void:
	_atmo_dapple_intensity = clampf(val, 0.0, 1.0)
	_sync_atmosphere_to_materials()
	if _rider_char != null and is_instance_valid(_rider_char):
		_rider_char.apply_atmosphere_params(
			_atmo_rim_intensity,
			_atmo_rim_color,
			_atmo_shadow_depth,
			_atmo_shadow_color,
			_atmo_dapple_intensity,
			_atmo_dapple_offset,
			_atmo_theatrical_twilight,
			_atmo_hemi_sky,
			_atmo_hemi_ground
		)


func set_sun_direction(light_forward_ws: Vector3) -> void:
	if light_forward_ws.length_squared() > 0.0001:
		_last_light_forward_ws = light_forward_ws.normalized()
	if _rider_char != null and is_instance_valid(_rider_char):
		_rider_char.set_sun_direction(_last_light_forward_ws)


func get_rider_face_exclusion_sphere() -> Vector4:
	if is_rider_visible():
		return _rider_char.get_face_crease_exclusion_sphere()
	return Vector4(0.0, -99.0, 0.0, 0.0)


func get_visual_aabb() -> AABB:
	if _rig_root == null or _mesh_instances.is_empty():
		return AABB(Vector3(-0.7, 0.0, -1.2), Vector3(1.4, 1.8, 2.4))
	var inv_self: Transform3D = global_transform.affine_inverse() if is_inside_tree() else Transform3D.IDENTITY
	var first: bool = true
	var min_v: Vector3 = Vector3.ZERO
	var max_v: Vector3 = Vector3.ZERO

	var all_meshes: Array[MeshInstance3D] = _mesh_instances.duplicate()
	if is_rider_visible():
		var stack: Array[Node] = [_rider_char]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D:
				all_meshes.append(n as MeshInstance3D)
			for ch: Node in n.get_children():
				stack.append(ch)

	for mi: MeshInstance3D in all_meshes:
		if not is_instance_valid(mi) or not mi.visible or mi.mesh == null:
			continue
		var aabb: AABB = mi.get_aabb()
		var to_local: Transform3D = (inv_self * mi.global_transform) if mi.is_inside_tree() else mi.transform
		for ci: int in range(8):
			var p: Vector3 = to_local * aabb.get_endpoint(ci)
			if first:
				min_v = p
				max_v = p
				first = false
			else:
				min_v = min_v.min(p)
				max_v = max_v.max(p)
	if first:
		return AABB(Vector3(-0.7, 0.0, -1.2), Vector3(1.4, 1.8, 2.4))
	return AABB(min_v, (max_v - min_v).max(Vector3(0.2, 0.2, 0.2)))


func get_visual_bounds_y() -> Vector2:
	var box: AABB = get_visual_aabb()
	return Vector2(box.position.y, box.end.y)


func get_head_focus_local() -> Vector3:
	if _skeleton != null:
		var head_idx: int = _skeleton.find_bone("Head")
		if head_idx >= 0:
			var head_in_skel: Vector3 = _skeleton.get_bone_global_pose(head_idx).origin
			if _skeleton.is_inside_tree() and is_inside_tree():
				return global_transform.affine_inverse() * (_skeleton.global_transform * head_in_skel)
			return head_in_skel
	var box: AABB = get_visual_aabb()
	return Vector3(box.get_center().x, lerpf(box.position.y, box.end.y, 0.78), box.end.z * 0.6)


func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_animation_player() -> AnimationPlayer:
	return _anim_player


func get_alive_modifier() -> MountAliveModifier3D:
	return _alive_modifier


func set_frozen_for_turntable(frozen: bool) -> void:
	_frozen_for_turntable = frozen
	if frozen:
		reset_jump_arc()
	if _jump_bascule_modifier != null and is_instance_valid(_jump_bascule_modifier):
		_jump_bascule_modifier.active = not frozen
		if frozen:
			_jump_bascule_modifier.jump_active = false
			_jump_bascule_modifier.jump_u = 0.0
	if _alive_modifier != null and is_instance_valid(_alive_modifier):
		_alive_modifier.frozen_for_turntable = frozen
		_alive_modifier.active = not frozen
		if frozen:
			_alive_modifier.reset_procedural_state()
	if _fur_modifier != null and is_instance_valid(_fur_modifier):
		_fur_modifier.frozen_for_turntable = frozen
		_fur_modifier.active = not frozen
		if frozen:
			_fur_modifier.reset_simulation()
	if _spring_sim != null and is_instance_valid(_spring_sim):
		_spring_sim.active = not frozen
	if _resting_stirrups != null:
		_resting_stirrups.frozen = frozen


func get_active_spring_bone_count() -> int:
	return _active_spring_bones


func _clear_current_mount() -> void:
	_despawn_rider()
	_unregister_spring_sim()
	_spring_sim = null
	_fur_modifier = null
	_fur_gpu_mats.clear()
	_mount_spring_guards.clear()
	_alive_modifier = null
	_resting_stirrups = null
	_jump_bascule_modifier = null
	_active_spring_bones = 0
	_jump_active = false
	_leaping = false
	_surge.reset()
	_jump_time = 0.0
	_jump_vel_y = 0.0
	_jump_acc_y = 0.0
	_jump_billow = 0.0
	if _rein_mesh_inst != null and is_instance_valid(_rein_mesh_inst):
		if _rein_mesh_inst.get_parent() != null:
			_rein_mesh_inst.get_parent().remove_child(_rein_mesh_inst)
		_rein_mesh_inst.queue_free()
	_rein_mesh_inst = null
	_rein_array_mesh = null
	_resting_reins = null
	_rein_mat = null
	_rein_outline_mat = null
	_alive_overlay.clear()
	_skeleton = null
	_anim_player = null
	_saddle_anchor = null
	_stirrup_l = null
	_stirrup_r = null
	_rein_bit_l = null
	_rein_bit_r = null
	_mesh_instances.clear()
	_tack_nodes.clear()
	_body_mats.clear()
	_body_outline_mats.clear()
	_mane_mats.clear()
	_mane_outline_mats.clear()
	_collar_mats.clear()
	_collar_outline_mats.clear()
	_fetlock_mats.clear()
	_fetlock_outline_mats.clear()
	_wing_mats.clear()
	_wing_outline_mats.clear()
	_accent_mats.clear()
	_accent_outline_mats.clear()
	_tack_mats.clear()
	_tack_outline_mats.clear()
	_iris_mats.clear()
	_sclera_mats.clear()
	_eyelash_mats.clear()
	_teeth_mats.clear()
	_oral_mats.clear()
	if _rig_root != null and is_instance_valid(_rig_root):
		remove_child(_rig_root)
		_rig_root.queue_free()
	_rig_root = null


func _unregister_spring_sim() -> void:
	if _spring_sim != null and is_instance_valid(_spring_sim):
		var gm: Node = get_node_or_null("/root/GraphicsManager")
		if gm != null and gm.has_method("unregister_spring_simulator"):
			gm.call("unregister_spring_simulator", _spring_sim)


func _collect_meshes_and_tack(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		# Keep LOD0 active across configurator, SubViewport macro renders & UI portrait cards (distant track racers >22m still use LOD1)
		mi.lod_bias = 6.0
		_mesh_instances.append(mi)
		if mi.name.to_lower().contains("mount_tack") or mi.name.to_lower() == "tack":
			_tack_nodes.append(mi)
	for child: Node in node.get_children():
		_collect_meshes_and_tack(child)


func _locate_sockets() -> void:
	if _rig_root == null:
		return
	_saddle_anchor = _rig_root.find_child("SaddleAnchor", true, false) as Node3D
	_stirrup_l = _rig_root.find_child("Stirrup_L", true, false) as Node3D
	_stirrup_r = _rig_root.find_child("Stirrup_R", true, false) as Node3D
	_rein_bit_l = _rig_root.find_child("ReinBit_L", true, false) as Node3D
	_rein_bit_r = _rig_root.find_child("ReinBit_R", true, false) as Node3D
	if _skeleton != null and not _skeleton.skeleton_updated.is_connected(_on_mount_skeleton_updated):
		_skeleton.skeleton_updated.connect(_on_mount_skeleton_updated)

	# If SaddleAnchor is not yet parented under a BoneAttachment3D, create a Spine attachment
	if _saddle_anchor == null and _skeleton != null:
		var spine_idx: int = _skeleton.find_bone("Spine_03")
		if spine_idx < 0:
			spine_idx = _skeleton.find_bone("Spine_02")
		if spine_idx < 0:
			spine_idx = _skeleton.find_bone("Spine_01")
		if spine_idx >= 0:
			var ba: BoneAttachment3D = BoneAttachment3D.new()
			ba.name = "SaddleSpineAttachment"
			ba.bone_name = _skeleton.get_bone_name(spine_idx)
			_skeleton.add_child(ba)
			_saddle_anchor = ba


func _apply_mount_materials() -> void:
	var uber_shader: Shader = ResourceLoader.load(UBER_SHADER_PATH) as Shader
	var outline_shader: Shader = ResourceLoader.load(OUTLINE_SHADER_PATH) as Shader
	var iris_shader: Shader = ResourceLoader.load(IRIS_SHADER_PATH) as Shader
	var sclera_shader: Shader = ResourceLoader.load(SCLERA_SHADER_PATH) as Shader

	var species_pattern_tex: Texture2D = _resolve_mount_mask("res://assets/mounts/masks/%s_pattern_mask.png" % String(_mount_data.id))
	var pattern_tex: Texture2D = species_pattern_tex if species_pattern_tex != null else _get_cached_tex(MOUNT_PATTERN_TEX_PATH)
	var surf_tex: Texture2D = _get_cached_tex(MOUNT_SURFACE_ATLAS_PATH)
	var pat_atlas_tex: Texture2D = _get_cached_tex(MOUNT_PATTERN_ATLAS_PATH)
	var ilm_tex: Texture2D = _resolve_mount_mask("res://assets/mounts/masks/%s_ilm_rgba.png" % String(_mount_data.id))
	var lion_mane_detail_tex: Texture2D = _get_cached_tex(LION_MANE_DETAIL_TEX_PATH)
	var pony_mane_detail_tex: Texture2D = _get_cached_tex(PONY_MANE_DETAIL_TEX_PATH)
	var horse_mane_detail_tex: Texture2D = _get_cached_tex(HORSE_MANE_DETAIL_TEX_PATH)
	var unicorn_mane_detail_tex: Texture2D = _get_cached_tex(UNICORN_MANE_DETAIL_TEX_PATH)
	var kirin_mane_detail_tex: Texture2D = _get_cached_tex(KIRIN_MANE_DETAIL_TEX_PATH)
	var own_collar_detail_tex: Texture2D = _get_cached_tex(COLLAR_DETAIL_TEX_PATH % String(_mount_data.id))
	var equine_mane_detail_tex: Texture2D = _get_cached_tex(EQUINE_MANE_DETAIL_TEX_PATH)
	# Flying mounts bring their own painted locks, scales and feathers
	var own_mane_det: Texture2D = _resolve_mount_mask("res://assets/mounts/masks/%s_mane_detail.png" % String(_mount_data.id)) if _mount_data.has_wings else null
	var own_body_det: Texture2D = _resolve_mount_mask("res://assets/mounts/masks/%s_body_detail.png" % String(_mount_data.id)) if _mount_data.has_wings else null
	var own_wing_det: Texture2D = _resolve_mount_mask("res://assets/mounts/masks/%s_wing_detail.png" % String(_mount_data.id)) if _mount_data.has_wings else null
	var own_oral_det: Texture2D = _resolve_mount_mask("res://assets/mounts/masks/%s_oral_detail.png" % String(_mount_data.id)) if _mount_data.has_wings else null
	# A painted horn or beak of the mount's own
	var own_accent_det: Texture2D = _resolve_mount_mask("res://assets/mounts/masks/%s_accent_detail.png" % String(_mount_data.id))
	var fur_collar_detail_tex: Texture2D = _get_cached_tex(FUR_COLLAR_DETAIL_TEX_PATH)
	var iris_mask_tex: Texture2D = _get_cached_tex(IRIS_MASK_TEX_PATH)
	var hair_flow_tex: Texture2D = _get_cached_tex(HAIR_FLOW_TEX_PATH)
	var body_mask_tex: Texture2D = _resolve_mount_mask(_mount_data.body_mask_path)
	var wing_mask_tex: Texture2D = _resolve_mount_mask(_mount_data.wing_mask_path)
	var accent_mask_tex: Texture2D = _resolve_mount_mask(_mount_data.accent_mask_path)

	var id_l: String = String(_mount_data.id).to_lower()
	var is_scaled_species: bool = (
		id_l.contains("kirin")
		or id_l.contains("wyvern")
		or id_l.contains("dragon")
		or id_l.contains("griffin")
	)
	var is_furry_species: bool = not (id_l.contains("wyvern") or id_l.contains("dragon"))
	var body_sheen: float = 0.12 if (id_l.contains("wyvern") or id_l.contains("dragon")) else (0.12 if is_scaled_species else 0.06)
	# Coats after the approved sheets: a deep coat would turn grey under the sheen and orange where the shade begins
	var is_sheet_coat: bool = id_l in SHEET_MOUNTS or id_l in WINGED_HORSES
	if is_sheet_coat:
		body_sheen = 0.03

	for mi: MeshInstance3D in _mesh_instances:
		if mi.mesh == null:
			continue
		var mi_name_l: String = mi.name.to_lower()
		var is_tack_mesh: bool = mi_name_l.contains("mount_tack") or mi_name_l == "tack"
		var is_collar_mesh: bool = mi_name_l.contains("collar")
		var is_fetlock_mesh: bool = mi_name_l.contains("fetlock")
		var is_mane_mesh: bool = mi_name_l.contains("mane") or mi_name_l.contains("tail_plume") or is_collar_mesh or is_fetlock_mesh
		if _mount_data != null and _mount_data.has_wings and own_wing_det == null and mi_name_l.contains("body"): # wings with a painting of their own stay as modelled
			var orig_am_wing: ArrayMesh = mi.mesh as ArrayMesh
			if orig_am_wing != null:
				mi.mesh = _ensure_bilateral_wing_surface_mesh(orig_am_wing, _skeleton, mi.skin)
		if is_mane_mesh and (not mi_name_l.contains("body")) and (not id_l.contains("wyvern")) and (not id_l.contains("dragon")):
			var orig_am_mane: ArrayMesh = mi.mesh as ArrayMesh
			if orig_am_mane != null:
				# Locks modelled one by one keep their shape: their spring bones carry the motion, the waves only add some life.
				# The lion's mane is one piece, and `mane_flow` moves all of its loose ends in full
				var flutter: float = (0.15 if is_collar_mesh else 1.0 if id_l == "mount_lion" else 0.35) if (is_sheet_coat or own_mane_det != null) else 1.0
				mi.mesh = _ensure_mane_custom0_mesh(orig_am_mane, _skeleton, mi.skin, is_fetlock_mesh, flutter, id_l == "mount_lion")
		for surf_i: int in range(mi.mesh.get_surface_count()):
			var orig_mat: Material = mi.mesh.surface_get_material(surf_i)
			var mat_name_l: String = orig_mat.resource_name.to_lower() if orig_mat != null else ""
			var imported_tex: Texture2D = null
			if orig_mat is BaseMaterial3D:
				imported_tex = (orig_mat as BaseMaterial3D).albedo_texture

			if mat_name_l.contains("eye_iris") or mat_name_l.contains("iris"):
				var im: ShaderMaterial = ShaderMaterial.new()
				im.shader = iris_shader
				if imported_tex != null:
					im.set_shader_parameter("albedo_tex", imported_tex)
				if iris_mask_tex != null:
					im.set_shader_parameter("iris_mask_tex", iris_mask_tex)
				im.set_shader_parameter("left_iris_uv", LEFT_IRIS_UV)
				im.set_shader_parameter("right_iris_uv", RIGHT_IRIS_UV)
				im.set_shader_parameter("parallax_depth", 0.012)
				# Mounts after the approved sheets: iris and white of the eye are one dome, whose texture coordinates are laid out for 0.9.
				var iris_rad_sc: float = 0.9 if is_sheet_coat else 1.38
				im.set_shader_parameter("iris_radius_scale", iris_rad_sc)
				if CLEAN_EYES.has(id_l):
					im.set_shader_parameter("clean_iris", 1.0)
					im.set_shader_parameter("clean_pupil", CLEAN_EYES[id_l][0])
					im.set_shader_parameter("clean_light", CLEAN_EYES[id_l][1])
					im.set_shader_parameter("small_lights", 1.0 if id_l == "mount_pegasus" else 0.0)
					if id_l == "mount_dragon" or id_l == "mount_wyvern":
						im.set_shader_parameter("pupil_color", Color(0.05, 0.02, 0.03)) # a thin slit looks brown in the default colour
						im.set_shader_parameter("iris_radius_scale", 1.0) # its dark rim ends where the iris does
				if EYE_WHITES.has(id_l):
					var around: Color = (EYE_WHITES[id_l] as Color).srgb_to_linear()
					im.set_shader_parameter("white_color", Vector3(around.r, around.g, around.b))
					im.set_shader_parameter("white_shade", Vector3(around.r, around.g, around.b) * 0.55)
				mi.set_surface_override_material(surf_i, im)
				_iris_mats.append(im)
				continue

			if mat_name_l.contains("eye_sclera") or mat_name_l.contains("sclera"):
				var sm: ShaderMaterial = ShaderMaterial.new()
				sm.shader = sclera_shader
				if imported_tex != null:
					sm.set_shader_parameter("albedo_tex", imported_tex)
				if EYE_WHITES.has(id_l): # here it is only the rim of the lower lid
					sm.set_shader_parameter("sclera_color", (EYE_WHITES[id_l] as Color).lightened(0.12))
					sm.set_shader_parameter("upper_shadow_color", EYE_WHITES[id_l])
				mi.set_surface_override_material(surf_i, sm)
				_sclera_mats.append(sm)
				continue

			if mat_name_l.contains("eyelash"):
				var elm: ShaderMaterial = ShaderMaterial.new()
				elm.shader = uber_shader
				elm.set_shader_parameter("base_tint", Color(0.03, 0.02, 0.03, 1.0))
				elm.set_shader_parameter("shadow_color", Color(0.02, 0.01, 0.02, 1.0))
				elm.set_shader_parameter("hemi_sky_color", Color(0.02, 0.01, 0.02, 1.0))
				elm.set_shader_parameter("hemi_ground_color", Color(0.02, 0.01, 0.02, 1.0))
				elm.set_shader_parameter("shadow_depth", 1.0)
				elm.set_shader_parameter("use_palette_mask", false)
				elm.set_shader_parameter("use_mount_pattern", false)
				elm.set_shader_parameter("dark_dye_fold_lift", 0.0)
				elm.set_shader_parameter("velvet_sheen", 0.0)
				elm.set_shader_parameter("scale_sheen_intensity", 0.0)
				elm.set_shader_parameter("cel_threshold", 0.99)
				elm.set_shader_parameter("cel_softness", 0.01)
				elm.set_shader_parameter("backlight_rim_intensity", 0.0)
				mi.set_surface_override_material(surf_i, elm)
				_eyelash_mats.append(elm)
				continue

			var smat: ShaderMaterial = ShaderMaterial.new()
			smat.shader = uber_shader
			smat.set_shader_parameter("cel_threshold", 0.06)
			smat.set_shader_parameter("cel_softness", 0.025)
			if own_body_det != null:
				smat.set_shader_parameter("terminator_glow", 0.25) # painted coats turn brick-red where the shade begins
				smat.set_shader_parameter("shade_tint", 0.5 if is_sheet_coat else 0.35)

			var omat: ShaderMaterial = null
			if outline_shader != null:
				omat = ShaderMaterial.new()
				omat.shader = outline_shader
				omat.set_shader_parameter("use_vertex_color_normal", true)
				omat.set_shader_parameter("outline_width", 0.0026)
				if own_body_det != null:
					omat.set_shader_parameter("trace_lift", 0.15) # painted coats and scales take a dark line; the lifted trace is lighter than they are

			if mat_name_l.contains("mane") or is_mane_mesh:
				var is_draconic_frill: bool = id_l.contains("wyvern") or id_l.contains("dragon")
				var is_closed_fm2_mane: bool = id_l in ["mount_lion", "mount_pony", "mount_horse", "mount_unicorn", "mount_kirin"] or (own_mane_det != null and not is_draconic_frill)
				var is_collar_surf: bool = is_collar_mesh or mat_name_l.contains("collar")
				if is_mane_mesh and (not mi_name_l.contains("body")):
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				smat.set_shader_parameter("is_hair", true)
				smat.set_shader_parameter("use_seamfree_fur_detail", not is_draconic_frill)
				if is_draconic_frill and own_mane_det != null:
					smat.set_shader_parameter("albedo_tex", own_mane_det)
				smat.set_shader_parameter("mane_flow", LION_MANE_FLOW if id_l == "mount_lion" else 0.0)
				smat.set_shader_parameter("use_hair_flow", is_closed_fm2_mane and hair_flow_tex != null and not is_sheet_coat)
				if is_closed_fm2_mane and hair_flow_tex != null:
					smat.set_shader_parameter("hair_flow_tex", hair_flow_tex)
				var sheen_val: float = 0.08
				if is_sheet_coat or own_mane_det != null:
					sheen_val = 0.0 # their strand texture has the light painted in; the band would cross every lock as a bar
					smat.set_shader_parameter("painted_light", 1.0 if is_sheet_coat or id_l == "mount_griffin" else 0.0)
					if id_l in SHEET_MOUNTS:
						smat.set_shader_parameter("shade_tint", 1.0 if id_l == "mount_pony" else 0.5)
					elif id_l == "mount_griffin":
						smat.set_shader_parameter("hair_shade_power", Vector3(1.0, 1.30, 1.65)) # warm shade on white
					elif id_l == "mount_alicorn":
						smat.set_shader_parameter("hair_aurora", 1.0)
				elif is_closed_fm2_mane:
					sheen_val = 0.11
				smat.set_shader_parameter("hair_sheen_intensity", sheen_val)
				smat.set_shader_parameter("hair_sheen_band_v", 0.28 if is_closed_fm2_mane else 0.36)
				smat.set_shader_parameter("velvet_sheen", 0.10 if is_closed_fm2_mane else 0.04)
				var is_griffin_undercoat: bool = (id_l.contains("griffin") and (not is_collar_surf) and (not mi_name_l.contains("mane"))) or (mi_name_l.contains("body") and mat_name_l.contains("mane"))
				if is_griffin_undercoat:
					smat.set_shader_parameter("use_seamfree_fur_detail", false)
				var mane_det: Texture2D = null
				if (not is_draconic_frill) and (not is_griffin_undercoat):
					if own_mane_det != null:
						mane_det = own_mane_det
					elif id_l.contains("lion"):
						mane_det = lion_mane_detail_tex if lion_mane_detail_tex != null else equine_mane_detail_tex
					elif id_l == "mount_pony":
						mane_det = pony_mane_detail_tex if pony_mane_detail_tex != null else equine_mane_detail_tex
					elif id_l == "mount_horse":
						mane_det = horse_mane_detail_tex if horse_mane_detail_tex != null else equine_mane_detail_tex
					elif id_l == "mount_unicorn":
						mane_det = unicorn_mane_detail_tex if unicorn_mane_detail_tex != null else equine_mane_detail_tex
					elif id_l == "mount_kirin":
						mane_det = kirin_mane_detail_tex if kirin_mane_detail_tex != null else equine_mane_detail_tex
					elif is_collar_surf or id_l.contains("griffin"):
						mane_det = fur_collar_detail_tex
					else:
						mane_det = equine_mane_detail_tex
					if is_sheet_coat and is_collar_surf and own_collar_detail_tex != null:
						mane_det = own_collar_detail_tex # short fur in tufts instead of long strands
				if mane_det != null:
					smat.set_shader_parameter("albedo_tex", mane_det)
				elif is_griffin_undercoat:
					smat.set_shader_parameter("use_seamfree_fur_detail", false)
				# Open/thin double-sided legacy Tripo fur/mane shells expose backfaces on lock undersides;
				# attach `cull_front` inverted-hull outline pass on closed manifold draconic dorsal fins AND closed manifold Alt FM2 lock rigs (`is_closed_fm2_mane`).
				if omat != null and (is_draconic_frill or is_closed_fm2_mane):
					omat.set_shader_parameter("use_vertex_color_normal", true)
					omat.set_shader_parameter("is_hair", true)
					omat.set_shader_parameter("use_seamfree_fur_detail", not is_draconic_frill)
					omat.set_shader_parameter("outline_width", (0.0022 if is_fetlock_mesh and _mount_data.has_wings else 0.0036) if is_sheet_coat else (0.0014 if is_closed_fm2_mane else 0.0012))
					omat.set_shader_parameter("set_back", 0.035 if id_l == "mount_lion" else 0.0) # his locks lie close on each other, where a line would break up into dots
					omat.set_shader_parameter("mane_flow", LION_MANE_FLOW if id_l == "mount_lion" else 0.0)
					if is_sheet_coat:
						omat.set_shader_parameter("trace_lift", 0.0)
					smat.next_pass = omat
					if is_fetlock_mesh:
						_fetlock_outline_mats.append(omat)
					elif is_collar_surf and (not id_l.contains("griffin")):
						_collar_outline_mats.append(omat)
					else:
						_mane_outline_mats.append(omat)
					if not is_draconic_frill:
						_fur_gpu_mats.append(omat)
				if (not is_draconic_frill) and (not is_griffin_undercoat):
					_fur_gpu_mats.append(smat)
				if is_fetlock_mesh:
					_fetlock_mats.append(smat)
				elif is_collar_surf and (not id_l.contains("griffin")):
					_collar_mats.append(smat)
				else:
					_mane_mats.append(smat)
			elif mat_name_l.contains("wing"):
				var wm_tex: Texture2D = wing_mask_tex if wing_mask_tex != null else imported_tex
				smat.set_shader_parameter("use_palette_mask", wm_tex != null)
				if wm_tex != null:
					smat.set_shader_parameter("palette_mask_tex", wm_tex)
				var is_feathered_wing: bool = (
					id_l.contains("pegasus")
					or id_l.contains("griffin")
					or id_l.contains("alicorn")
				)
				smat.set_shader_parameter("use_mount_surface_tex", (not is_feathered_wing) and surf_tex != null)
				if surf_tex != null:
					smat.set_shader_parameter("mount_surface_tex", surf_tex)
				smat.set_shader_parameter("mount_surface_uv_scale", 2.8 if is_feathered_wing else 12.0)
				smat.set_shader_parameter("mount_texture_relief", 0.0 if is_feathered_wing or own_wing_det != null else 0.55)
				if own_wing_det != null: # painted scales and feathers shine like those of the body, or the root of the wing stands out from the shoulder
					smat.set_shader_parameter("disable_fur_pearl_ring", true)
					smat.set_shader_parameter("velvet_sheen", 0.05 if is_feathered_wing else 0.08)
					smat.set_shader_parameter("covert_lift", 0.04 if is_feathered_wing else 0.0)
				smat.set_shader_parameter("use_mount_pattern_atlas", pat_atlas_tex != null)
				if pat_atlas_tex != null:
					smat.set_shader_parameter("mount_pattern_tex", pat_atlas_tex)
				smat.set_shader_parameter("wing_translucency_strength", 0.85)
				smat.set_shader_parameter("wing_shadow_through", 0.0 if is_feathered_wing else 0.85) # the shadow map draws a saw edge across thin skin
				# A strong sheen turns dark feathers white in full light, and even a weak one lays a veil over the coat that runs up a painted wing
				smat.set_shader_parameter("scale_sheen_intensity", 0.0 if own_wing_det != null else (0.05 if is_feathered_wing else 0.35))
				if own_wing_det != null:
					smat.set_shader_parameter("albedo_tex", own_wing_det)
					smat.set_shader_parameter("shade_tint", 0.35) # white feathers turn beige with the full tint
				# Thin multi-layered 3D feather cards expose opposite-side `cull_front` hulls through concave inner wing bends;
				# attach inverted-hull outline pass strictly to thick closed draconic wing limbs (feathered wings use screen-space crease calligraphy).
				if omat != null and (not is_feathered_wing):
					omat.set_shader_parameter("outline_width", 0.0020)
					smat.next_pass = omat
					_wing_outline_mats.append(omat)
				_wing_mats.append(smat)
			elif mat_name_l.contains("teeth") or mat_name_l.contains("fang"):
				var warm_teeth: bool = own_body_det != null and String(_mount_data.id) != "mount_wyvern"
				smat.set_shader_parameter("base_tint", Color(0.93, 0.86, 0.72, 1.0) if warm_teeth else (Color(0.95, 0.92, 0.84, 1.0) if own_body_det != null else Color(0.98, 0.95, 0.88, 1.0)))
				smat.set_shader_parameter("use_palette_mask", false)
				smat.set_shader_parameter("use_mount_pattern", false)
				if omat != null:
					omat.set_shader_parameter("outline_width", 0.0012)
					omat.set_shader_parameter("outline_color", Color(0.26, 0.16, 0.16, 1.0))
					smat.next_pass = omat
				_teeth_mats.append(smat)
			elif mat_name_l.contains("oral"):
				smat.set_shader_parameter("base_tint", Color(0.78, 0.36, 0.41, 1.0) if own_body_det != null else Color(0.46, 0.11, 0.16, 1.0))
				if own_oral_det != null: # a painted tongue keeps its own colours
					smat.set_shader_parameter("albedo_tex", own_oral_det)
					smat.set_shader_parameter("base_tint", Color.WHITE)
					smat.set_shader_parameter("shade_tint", 0.1)
				smat.set_shader_parameter("use_palette_mask", false)
				smat.set_shader_parameter("use_mount_pattern", false)
				smat.next_pass = null
				_oral_mats.append(smat)
			elif mat_name_l.contains("accent"):
				var am_tex: Texture2D = accent_mask_tex if accent_mask_tex != null else imported_tex
				smat.set_shader_parameter("use_palette_mask", am_tex != null)
				if am_tex != null:
					smat.set_shader_parameter("palette_mask_tex", am_tex)
				smat.set_shader_parameter("is_accent_gold", true)
				smat.set_shader_parameter("use_mount_surface_tex", false)
				smat.set_shader_parameter("use_mount_pattern", false)
				smat.set_shader_parameter("scale_sheen_intensity", 0.0 if is_sheet_coat or _mount_data.has_wings else 0.45) # a flat brow plate would turn white in the sun
				if own_accent_det != null:
					smat.set_shader_parameter("albedo_tex", own_accent_det)
					smat.set_shader_parameter("is_accent_gold", false) # painted horn has its light painted in and is no metal
				if is_sheet_coat:
					smat.set_shader_parameter("terminator_glow", 0.0) # or a red line runs down dark hooves where the light ends
				if _mount_data.has_wings:
					smat.set_shader_parameter("shade_tint", 0.1) # horn turns orange with more
				elif is_sheet_coat:
					smat.set_shader_parameter("shade_tint", 1.0 if id_l == "mount_pony" else 0.35)
				if omat != null:
					omat.set_shader_parameter("outline_width", 0.0030 if is_sheet_coat else 0.0020)
					if is_sheet_coat:
						omat.set_shader_parameter("trace_lift", 0.0)
					smat.next_pass = omat
					_accent_outline_mats.append(omat)
				_accent_mats.append(smat)
			elif mat_name_l.contains("tack") or is_tack_mesh:
				# Tack that was drawn for its mount has its own layout: a palette mask and the drawing that is multiplied with it
				var tack_art: Texture2D = _get_cached_tex(TACK_ART_TEX_PATH % [String(_mount_data.id), "detail"])
				var tack_mask: Texture2D = _get_cached_tex(TACK_MASK_TEX_PATH if tack_art == null else TACK_ART_TEX_PATH % [String(_mount_data.id), "mask"])
				if tack_mask == null:
					tack_mask = imported_tex
				if id_l in SHEET_MOUNTS and id_l != "mount_pony":
					smat.set_shader_parameter("shade_tint", 0.35) # gold stays gold in the shade
					smat.set_shader_parameter("gold_gleam", 0.0 if id_l == "mount_lion" else 0.30) # its reflections are drawn; the lion has broad gold that a flash would bleach
				if tack_art != null:
					smat.set_shader_parameter("albedo_tex", tack_art)
					smat.set_shader_parameter("velvet_sheen", 0.0)
					smat.set_shader_parameter("terminator_glow", 0.0)
					if _mount_data.has_wings:
						smat.set_shader_parameter("gold_gleam", 0.12)
						smat.set_shader_parameter("shade_tint", 0.35) # leather and gold turn brick-red with the full tint
				smat.set_shader_parameter("use_palette_mask", tack_mask != null)
				if tack_mask != null:
					smat.set_shader_parameter("palette_mask_tex", tack_mask)
				smat.set_shader_parameter("is_tack_gold_matcap", true)
				smat.set_shader_parameter("scale_sheen_intensity", 0.0 if tack_art != null else 0.32) # drawn leather has its shine painted in
				if omat != null:
					omat.set_shader_parameter("outline_width", 0.0030 if tack_art != null else 0.0018)
					if tack_art != null:
						omat.set_shader_parameter("trace_lift", 0.0)
					smat.next_pass = omat
					_tack_outline_mats.append(omat)
				_tack_mats.append(smat)
			else:
				# Primary body surface (mat_mount_body)
				var bm_tex: Texture2D = body_mask_tex if body_mask_tex != null else imported_tex
				if own_body_det != null:
					smat.set_shader_parameter("albedo_tex", own_body_det)
				smat.set_shader_parameter("use_palette_mask", false)
				smat.set_shader_parameter("use_mount_body_zones", bm_tex != null)
				if bm_tex != null:
					smat.set_shader_parameter("palette_mask_tex", bm_tex)
				smat.set_shader_parameter("use_mount_surface_tex", surf_tex != null)
				if surf_tex != null:
					smat.set_shader_parameter("mount_surface_tex", surf_tex)
				smat.set_shader_parameter("mount_surface_uv_scale", 22.0)
				var eff_pat_tex: Texture2D = pat_atlas_tex if pat_atlas_tex != null else pattern_tex
				smat.set_shader_parameter("use_mount_pattern_atlas", pat_atlas_tex != null)
				smat.set_shader_parameter("use_mount_pattern", eff_pat_tex != null)
				if eff_pat_tex != null:
					smat.set_shader_parameter("mount_pattern_tex", eff_pat_tex)
				smat.set_shader_parameter("use_ilm_tex", ilm_tex != null)
				if ilm_tex != null:
					smat.set_shader_parameter("ilm_tex", ilm_tex)
				smat.set_shader_parameter("disable_fur_pearl_ring", true)
				if is_furry_species:
					smat.set_shader_parameter("velvet_sheen", 0.05)
				else:
					smat.set_shader_parameter("velvet_sheen", 0.08)
				# Painted scales and feathers have their light painted in; the sheen would turn them pale in the sun
				smat.set_shader_parameter("scale_sheen_intensity", 0.0 if own_body_det != null and not is_sheet_coat else body_sheen)
				if id_l in SHEET_MOUNTS:
					smat.set_shader_parameter("terminator_glow", 0.25)
					smat.set_shader_parameter("painted_shade", 1.0)
					smat.set_shader_parameter("shade_tint", 1.0 if id_l == "mount_pony" else 0.0 if id_l == "mount_lion" else 0.30) # or a brown coat turns crimson in the shade, and the lion's tan mustard
					if omat != null:
						omat.set_shader_parameter("trace_lift", 0.0)
						omat.set_shader_parameter("set_back", 0.006 if id_l == "mount_lion" else 0.0)
				elif id_l == "mount_dragon" or id_l == "mount_wyvern":
					smat.set_shader_parameter("painted_shade", 1.0) # no light on the edges in the fold between thigh and tail
				if omat != null:
					smat.next_pass = omat
					_body_outline_mats.append(omat)
				_body_mats.append(smat)

			mi.set_surface_override_material(surf_i, smat)


func _setup_alive_modifier() -> void:
	if _skeleton == null:
		return
	_alive_modifier = MountAliveModifier3D.new()
	_alive_modifier.name = "MountAliveModifier3D"
	_alive_modifier.has_wings = _mount_data != null and _mount_data.has_wings
	_alive_modifier.lift_overlay = _lift_alive_overlay
	_alive_modifier.ears_in_clips = _is_sheet_mount()
	_alive_modifier.steady_forelegs = _is_sheet_mount()
	_skeleton.add_child(_alive_modifier)
	_jump_bascule_modifier = MountJumpBasculeModifier3D.new()
	_jump_bascule_modifier.name = "MountJumpBasculeModifier3D"
	_jump_bascule_modifier.feline = _mount_data != null and String(_mount_data.id) == "mount_lion"
	_jump_bascule_modifier.hoofed = _is_sheet_mount() and not _jump_bascule_modifier.feline
	_skeleton.add_child(_jump_bascule_modifier)
	if MountRestingStirrupsModifier3D.fits(_skeleton):
		_resting_stirrups = MountRestingStirrupsModifier3D.new()
		_resting_stirrups.name = "MountRestingStirrupsModifier3D"
		_resting_stirrups.is_ridden = is_rider_visible
		_skeleton.add_child(_resting_stirrups)


func _setup_spring_simulator() -> void:
	if _skeleton == null:
		return
	var chains: Array[Dictionary] = []
	chains.append_array(_discover_dynamic_chains(_skeleton, "ManeDyn"))
	chains.append_array(_discover_dynamic_chains(_skeleton, "TailDyn"))
	if chains.is_empty():
		return

	var id_l: String = String(_mount_data.id).to_lower() if _mount_data != null else ""
	var use_regional_fur_solver: bool = id_l in ["mount_lion", "mount_pony", "mount_horse", "mount_unicorn", "mount_kirin"]

	_spring_sim = SpringBoneSimulator3D.new()
	_spring_sim.name = "MountSpringSimulator"
	_skeleton.add_child(_spring_sim)

	if use_regional_fur_solver:
		# Regional XPBD Cosserat fur solver owns all ManeDyn* & TailDyn* chains + GPU CUSTOM0 wave/billow sync;
		# MountSpringSimulator remains mounted with 0 active settings & >=7 capsule guards for G16 & GraphicsManager LOD parity.
		_spring_sim.set_setting_count(0)
		_fur_modifier = MountFurPhysicsModifier3D.new()
		_fur_modifier.name = "MountFurPhysicsModifier3D"
		_fur_modifier.flowing = id_l == "mount_lion"
		_skeleton.add_child(_fur_modifier)
		_active_spring_bones = _fur_modifier.setup_fur_modifier(self, _fur_gpu_mats)
	else:
		_spring_sim.set_setting_count(chains.size())
		_active_spring_bones = 0
		for i: int in range(chains.size()):
			var ch: Dictionary = chains[i]
			var is_mane: bool = bool(ch.get("is_mane", true))
			_spring_sim.set_root_bone(i, int(ch["root"]))
			_spring_sim.set_end_bone(i, int(ch["end"]))
			_spring_sim.set_extend_end_bone(i, false)
			_spring_sim.set_stiffness(i, 1.15 if is_mane else 0.85)
			_spring_sim.set_drag(i, 0.36 if is_mane else 0.30)
			_spring_sim.set_gravity(i, 0.45)
			_spring_sim.set_gravity_direction(i, Vector3(0.0, -1.0, 0.0))
			_spring_sim.set_radius(i, 0.03)
			_spring_sim.set_enable_all_child_collisions(i, true)
			_active_spring_bones += int(ch["count"])

	_setup_mount_spring_guards()

	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("register_spring_simulator"):
		gm.call("register_spring_simulator", _spring_sim)


static func _smoothstep_f(e0: float, e1: float, x: float) -> float:
	var t: float = clampf((x - e0) / maxf(0.0001, e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _mirror_lr_bone_name(bn: String) -> String:
	if bn.ends_with("_L"):
		return bn.trim_suffix("_L") + "_R"
	if bn.ends_with("_R"):
		return bn.trim_suffix("_R") + "_L"
	if bn.contains("_L_"):
		return bn.replace("_L_", "_R_")
	if bn.contains("_R_"):
		return bn.replace("_R_", "_L_")
	return bn


static func _ensure_bilateral_wing_surface_mesh(orig_am: ArrayMesh, skel: Skeleton3D, skin: Skin) -> ArrayMesh:
	var cache_key: String = "%s::wing_sym" % (orig_am.resource_path if not orig_am.resource_path.is_empty() else ("rid:%d" % orig_am.get_rid().get_id()))
	if _symmetrized_wing_mesh_cache.has(cache_key):
		var cached_w: Variant = _symmetrized_wing_mesh_cache[cache_key]
		if cached_w is ArrayMesh and is_instance_valid(cached_w):
			return cached_w as ArrayMesh

	var needs_repair: bool = false
	var repair_surfs: Dictionary = {}
	for s_chk: int in range(orig_am.get_surface_count()):
		var omat_chk: Material = orig_am.surface_get_material(s_chk)
		var sname_l: String = orig_am.surface_get_name(s_chk).to_lower()
		var mname_l: String = omat_chk.resource_name.to_lower() if omat_chk != null else ""
		if not (sname_l.contains("wing") or mname_l.contains("wing")):
			continue
		var arr_chk: Array = orig_am.surface_get_arrays(s_chk)
		if arr_chk.is_empty() or arr_chk[Mesh.ARRAY_VERTEX] == null or arr_chk[Mesh.ARRAY_INDEX] == null:
			continue
		var vs_chk: PackedVector3Array = arr_chk[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var idx_chk: PackedInt32Array = arr_chk[Mesh.ARRAY_INDEX] as PackedInt32Array
		var area_neg: float = 0.0
		var area_pos: float = 0.0
		var max_edge_neg: float = 0.0
		var max_edge_pos: float = 0.0
		var straddle: int = 0
		var n_tri_chk: int = idx_chk.size() / 3
		for ti_c: int in range(n_tri_chk):
			var va: Vector3 = vs_chk[idx_chk[ti_c * 3]]
			var vb: Vector3 = vs_chk[idx_chk[ti_c * 3 + 1]]
			var vc: Vector3 = vs_chk[idx_chk[ti_c * 3 + 2]]
			var ar_c: float = 0.5 * (vb - va).cross(vc - va).length()
			var mx_e: float = maxf(va.distance_to(vb), maxf(vb.distance_to(vc), vc.distance_to(va)))
			if va.x < -0.02 and vb.x < -0.02 and vc.x < -0.02:
				area_neg += ar_c
				max_edge_neg = maxf(max_edge_neg, mx_e)
			elif va.x > 0.02 and vb.x > 0.02 and vc.x > 0.02:
				area_pos += ar_c
				max_edge_pos = maxf(max_edge_pos, mx_e)
			else:
				straddle += 1
		var max_ar: float = maxf(area_neg, area_pos)
		# Also detect avian 4-tier wing surfaces containing disconnected <10-tri micro-shard coverts
		var pos_key_chk: Dictionary = {}
		var canon_chk: PackedInt32Array = PackedInt32Array()
		canon_chk.resize(vs_chk.size())
		for vi_c: int in range(vs_chk.size()):
			var pc: Vector3 = vs_chk[vi_c]
			var pk_c: Vector3i = Vector3i(roundi(pc.x * 2000.0), roundi(pc.y * 2000.0), roundi(pc.z * 2000.0))
			if not pos_key_chk.has(pk_c):
				pos_key_chk[pk_c] = vi_c
			canon_chk[vi_c] = int(pos_key_chk[pk_c])
		var uf_chk: PackedInt32Array = PackedInt32Array()
		uf_chk.resize(vs_chk.size())
		for vi_u: int in range(vs_chk.size()):
			uf_chk[vi_u] = vi_u
		for ti_u: int in range(n_tri_chk):
			var va_u: Vector3 = vs_chk[idx_chk[ti_u * 3]]
			var vb_u: Vector3 = vs_chk[idx_chk[ti_u * 3 + 1]]
			var vc_u: Vector3 = vs_chk[idx_chk[ti_u * 3 + 2]]
			if (va_u.x < -0.02 and vb_u.x < -0.02 and vc_u.x < -0.02) or (va_u.x > 0.02 and vb_u.x > 0.02 and vc_u.x > 0.02):
				_uf_unite(uf_chk, canon_chk[idx_chk[ti_u * 3]], canon_chk[idx_chk[ti_u * 3 + 1]])
				_uf_unite(uf_chk, canon_chk[idx_chk[ti_u * 3 + 1]], canon_chk[idx_chk[ti_u * 3 + 2]])
		var comp_cnt_chk: Dictionary = {}
		for ti_k: int in range(n_tri_chk):
			var r_k: int = _uf_find(uf_chk, canon_chk[idx_chk[ti_k * 3]])
			comp_cnt_chk[r_k] = int(comp_cnt_chk.get(r_k, 0)) + 1
		var has_micro_shards: bool = false
		for rk_v: Variant in comp_cnt_chk.keys():
			if int(comp_cnt_chk[rk_v]) < 10:
				has_micro_shards = true
				break
		if straddle == 0 and max_ar > 0.05 and ((absf(area_neg - area_pos) / max_ar) > 0.025 or has_micro_shards):
			needs_repair = true
			# Restore full lush feather silhouette symmetrically across both wings!
			repair_surfs[s_chk] = (area_neg >= area_pos)

	if not needs_repair:
		_symmetrized_wing_mesh_cache[cache_key] = orig_am
		return orig_am

	# Build exact _L <-> _R skin-bind index mirror table
	var bind_mirror: PackedInt32Array = PackedInt32Array()
	if skin != null and skin.get_bind_count() > 0:
		var bcnt: int = skin.get_bind_count()
		bind_mirror.resize(bcnt)
		var name_to_bind: Dictionary = {}
		var names_list: Array[String] = []
		names_list.resize(bcnt)
		for bi_s: int in range(bcnt):
			var bnm: String = skin.get_bind_name(bi_s)
			if bnm.is_empty() and skel != null:
				var sb_i: int = skin.get_bind_bone(bi_s)
				if sb_i >= 0 and sb_i < skel.get_bone_count():
					bnm = skel.get_bone_name(sb_i)
			names_list[bi_s] = bnm
			if not bnm.is_empty():
				name_to_bind[bnm] = bi_s
		for bi_s2: int in range(bcnt):
			var mbn: String = _mirror_lr_bone_name(names_list[bi_s2])
			bind_mirror[bi_s2] = int(name_to_bind.get(mbn, bi_s2))
	elif skel != null:
		var scnt: int = skel.get_bone_count()
		bind_mirror.resize(scnt)
		for si_b: int in range(scnt):
			var mbn_s: String = _mirror_lr_bone_name(skel.get_bone_name(si_b))
			var found_s: int = skel.find_bone(mbn_s)
			bind_mirror[si_b] = found_s if found_s >= 0 else si_b

	var dup_w: ArrayMesh = ArrayMesh.new()
	var bs_cnt: int = orig_am.get_blend_shape_count()
	for bsi_w: int in range(bs_cnt):
		dup_w.add_blend_shape(orig_am.get_blend_shape_name(bsi_w))
	dup_w.blend_shape_mode = orig_am.blend_shape_mode

	for s_i: int in range(orig_am.get_surface_count()):
		var omat_s: Material = orig_am.surface_get_material(s_i)
		var oarr_s: Array = orig_am.surface_get_arrays(s_i)
		var obs_s: Array[Array] = []
		if bs_cnt > 0:
			obs_s = orig_am.surface_get_blend_shape_arrays(s_i)
		if not repair_surfs.has(s_i):
			var fmt_keep: int = orig_am.surface_get_format(s_i) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
			var orig_lods: Dictionary = _extract_surface_lods_dict(orig_am, s_i)
			dup_w.add_surface_from_arrays(orig_am.surface_get_primitive_type(s_i), oarr_s, obs_s, orig_lods, fmt_keep)
			dup_w.surface_set_name(s_i, orig_am.surface_get_name(s_i))
			if omat_s != null:
				dup_w.surface_set_material(s_i, omat_s)
			continue

		var src_is_neg: bool = bool(repair_surfs[s_i])
		var vs_in: PackedVector3Array = oarr_s[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var ns_in: PackedVector3Array = oarr_s[Mesh.ARRAY_NORMAL] as PackedVector3Array if oarr_s[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var ts_in: PackedFloat32Array = oarr_s[Mesh.ARRAY_TANGENT] as PackedFloat32Array if oarr_s[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
		var cs_in: PackedColorArray = oarr_s[Mesh.ARRAY_COLOR] as PackedColorArray if oarr_s[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var uv_in: PackedVector2Array = oarr_s[Mesh.ARRAY_TEX_UV] as PackedVector2Array if oarr_s[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var uv2_in: PackedVector2Array = oarr_s[Mesh.ARRAY_TEX_UV2] as PackedVector2Array if oarr_s[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
		var bn_in: PackedInt32Array = oarr_s[Mesh.ARRAY_BONES] as PackedInt32Array if oarr_s[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var wt_in: PackedFloat32Array = oarr_s[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array if oarr_s[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var idx_in: PackedInt32Array = oarr_s[Mesh.ARRAY_INDEX] as PackedInt32Array
		var wpv_w: int = (wt_in.size() / vs_in.size()) if (vs_in.size() > 0 and wt_in.size() >= vs_in.size() * 4) else 0

		var old_to_src: Dictionary = {}
		var src_old_ids: PackedInt32Array = PackedInt32Array()
		var src_tris: PackedInt32Array = PackedInt32Array()
		var n_tri_in: int = idx_in.size() / 3
		for ti_w: int in range(n_tri_in):
			var i0: int = idx_in[ti_w * 3]
			var i1: int = idx_in[ti_w * 3 + 1]
			var i2: int = idx_in[ti_w * 3 + 2]
			var cx_w: float = vs_in[i0].x + vs_in[i1].x + vs_in[i2].x
			if (src_is_neg and cx_w >= 0.0) or ((not src_is_neg) and cx_w <= 0.0):
				continue
			for oi: int in [i0, i1, i2]:
				if not old_to_src.has(oi):
					old_to_src[oi] = src_old_ids.size()
					src_old_ids.append(oi)
			src_tris.append(int(old_to_src[i0]))
			src_tris.append(int(old_to_src[i1]))
			src_tris.append(int(old_to_src[i2]))

		var rebuilt_half: Dictionary = _rebuild_clean_avian_wing_half(
			src_old_ids, src_tris, vs_in, ns_in, ts_in, cs_in, uv_in, uv2_in, bn_in, wt_in, wpv_w, obs_s
		)
		var half_vs: PackedVector3Array = rebuilt_half["vs"] as PackedVector3Array
		var half_ns: PackedVector3Array = rebuilt_half["ns"] as PackedVector3Array
		var half_ts: PackedFloat32Array = rebuilt_half["ts"] as PackedFloat32Array
		var half_cs: PackedColorArray = rebuilt_half["cs"] as PackedColorArray
		var half_uv: PackedVector2Array = rebuilt_half["uv"] as PackedVector2Array
		var half_uv2: PackedVector2Array = rebuilt_half["uv2"] as PackedVector2Array
		var half_bn: PackedInt32Array = rebuilt_half["bn"] as PackedInt32Array
		var half_wt: PackedFloat32Array = rebuilt_half["wt"] as PackedFloat32Array
		var half_tris: PackedInt32Array = rebuilt_half["tris"] as PackedInt32Array
		var half_bs: Array = rebuilt_half["bs"] as Array

		var n_src: int = half_vs.size()
		var n_out: int = n_src * 2
		var vs_out: PackedVector3Array = PackedVector3Array(); vs_out.resize(n_out)
		var ns_out: PackedVector3Array = PackedVector3Array()
		if half_ns.size() == n_src:
			ns_out.resize(n_out)
		var ts_out: PackedFloat32Array = PackedFloat32Array()
		if half_ts.size() == n_src * 4:
			ts_out.resize(n_out * 4)
		var cs_out: PackedColorArray = PackedColorArray()
		if half_cs.size() == n_src:
			cs_out.resize(n_out)
		var uv_out: PackedVector2Array = PackedVector2Array()
		if half_uv.size() == n_src:
			uv_out.resize(n_out)
		var uv2_out: PackedVector2Array = PackedVector2Array()
		if half_uv2.size() == n_src:
			uv2_out.resize(n_out)
		var bn_out: PackedInt32Array = PackedInt32Array()
		var wt_out: PackedFloat32Array = PackedFloat32Array()
		if wpv_w > 0 and half_wt.size() == n_src * wpv_w:
			bn_out.resize(n_out * wpv_w)
			wt_out.resize(n_out * wpv_w)

		var bm_len: int = bind_mirror.size()
		for k_s: int in range(n_src):
			var mk: int = n_src + k_s
			var pv_s: Vector3 = half_vs[k_s]
			vs_out[k_s] = pv_s
			vs_out[mk] = Vector3(-pv_s.x, pv_s.y, pv_s.z)
			if not ns_out.is_empty():
				var nv_s: Vector3 = half_ns[k_s]
				ns_out[k_s] = nv_s
				ns_out[mk] = Vector3(-nv_s.x, nv_s.y, nv_s.z)
			if not ts_out.is_empty():
				var tx: float = half_ts[k_s * 4]
				var ty: float = half_ts[k_s * 4 + 1]
				var tz: float = half_ts[k_s * 4 + 2]
				var tw: float = half_ts[k_s * 4 + 3]
				ts_out[k_s * 4] = tx; ts_out[k_s * 4 + 1] = ty; ts_out[k_s * 4 + 2] = tz; ts_out[k_s * 4 + 3] = tw
				ts_out[mk * 4] = -tx; ts_out[mk * 4 + 1] = ty; ts_out[mk * 4 + 2] = tz; ts_out[mk * 4 + 3] = -tw
			if not cs_out.is_empty():
				cs_out[k_s] = half_cs[k_s]
				cs_out[mk] = half_cs[k_s]
			if not uv_out.is_empty():
				uv_out[k_s] = half_uv[k_s]
				uv_out[mk] = half_uv[k_s]
			if not uv2_out.is_empty():
				uv2_out[k_s] = half_uv2[k_s]
				uv2_out[mk] = half_uv2[k_s]
			if not wt_out.is_empty():
				for j_w: int in range(wpv_w):
					var b_orig: int = half_bn[k_s * wpv_w + j_w]
					var w_orig: float = half_wt[k_s * wpv_w + j_w]
					bn_out[k_s * wpv_w + j_w] = b_orig
					wt_out[k_s * wpv_w + j_w] = w_orig
					bn_out[mk * wpv_w + j_w] = bind_mirror[b_orig] if (b_orig >= 0 and b_orig < bm_len) else b_orig
					wt_out[mk * wpv_w + j_w] = w_orig

		var n_st: int = half_tris.size() / 3
		var idx_out: PackedInt32Array = PackedInt32Array()
		idx_out.resize(n_st * 6)
		for ti_o: int in range(n_st):
			var a_o: int = half_tris[ti_o * 3]
			var b_o: int = half_tris[ti_o * 3 + 1]
			var c_o: int = half_tris[ti_o * 3 + 2]
			idx_out[ti_o * 6] = a_o
			idx_out[ti_o * 6 + 1] = b_o
			idx_out[ti_o * 6 + 2] = c_o
			idx_out[ti_o * 6 + 3] = n_src + a_o
			idx_out[ti_o * 6 + 4] = n_src + c_o
			idx_out[ti_o * 6 + 5] = n_src + b_o

		var narr: Array = []
		narr.resize(Mesh.ARRAY_MAX)
		narr[Mesh.ARRAY_VERTEX] = vs_out
		if not ns_out.is_empty():
			narr[Mesh.ARRAY_NORMAL] = ns_out
		if not ts_out.is_empty():
			narr[Mesh.ARRAY_TANGENT] = ts_out
		if not cs_out.is_empty():
			narr[Mesh.ARRAY_COLOR] = cs_out
		if not uv_out.is_empty():
			narr[Mesh.ARRAY_TEX_UV] = uv_out
		if not uv2_out.is_empty():
			narr[Mesh.ARRAY_TEX_UV2] = uv2_out
		if not wt_out.is_empty():
			narr[Mesh.ARRAY_BONES] = bn_out
			narr[Mesh.ARRAY_WEIGHTS] = wt_out
		narr[Mesh.ARRAY_INDEX] = idx_out

		var nbs_list: Array[Array] = []
		for bsi_s: int in range(obs_s.size()):
			var b_half_e: Dictionary = half_bs[bsi_s] as Dictionary
			var nb_entry: Array = []
			nb_entry.resize(Mesh.ARRAY_MAX)
			if b_half_e.has("vs"):
				var bvs_h: PackedVector3Array = b_half_e["vs"] as PackedVector3Array
				var bvs_out: PackedVector3Array = PackedVector3Array(); bvs_out.resize(n_out)
				for k_b: int in range(n_src):
					var bv: Vector3 = bvs_h[k_b]
					bvs_out[k_b] = bv
					bvs_out[n_src + k_b] = Vector3(-bv.x, bv.y, bv.z)
				nb_entry[Mesh.ARRAY_VERTEX] = bvs_out
			if b_half_e.has("ns"):
				var bns_h: PackedVector3Array = b_half_e["ns"] as PackedVector3Array
				var bns_out: PackedVector3Array = PackedVector3Array(); bns_out.resize(n_out)
				for k_bn: int in range(n_src):
					var bn_v: Vector3 = bns_h[k_bn]
					bns_out[k_bn] = bn_v
					bns_out[n_src + k_bn] = Vector3(-bn_v.x, bn_v.y, bn_v.z)
				nb_entry[Mesh.ARRAY_NORMAL] = bns_out
			if b_half_e.has("ts"):
				var bts_h: PackedFloat32Array = b_half_e["ts"] as PackedFloat32Array
				var bts_out: PackedFloat32Array = PackedFloat32Array(); bts_out.resize(n_out * 3)
				for k_bt: int in range(n_src):
					var mk_bt: int = n_src + k_bt
					bts_out[k_bt * 3] = bts_h[k_bt * 3]; bts_out[k_bt * 3 + 1] = bts_h[k_bt * 3 + 1]; bts_out[k_bt * 3 + 2] = bts_h[k_bt * 3 + 2]
					bts_out[mk_bt * 3] = -bts_h[k_bt * 3]; bts_out[mk_bt * 3 + 1] = bts_h[k_bt * 3 + 1]; bts_out[mk_bt * 3 + 2] = bts_h[k_bt * 3 + 2]
				nb_entry[Mesh.ARRAY_TANGENT] = bts_out
			nbs_list.append(nb_entry)

		var fmt_w: int = Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_INDEX
		if wpv_w == 8:
			fmt_w |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		dup_w.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, narr, nbs_list, {}, fmt_w)
		dup_w.surface_set_name(s_i, orig_am.surface_get_name(s_i))
		if omat_s != null:
			dup_w.surface_set_material(s_i, omat_s)

	_symmetrized_wing_mesh_cache[cache_key] = dup_w
	return dup_w


static func _extract_surface_lods_dict(am: ArrayMesh, surf_idx: int) -> Dictionary:
	var out_lods: Dictionary = {}
	var sd: Dictionary = RenderingServer.mesh_get_surface(am.get_rid(), surf_idx)
	var vcount: int = int(sd.get("vertex_count", 0))
	var lods_v: Variant = sd.get("lods", [])
	if not (lods_v is Array):
		return out_lods
	var is_u16: bool = (vcount < 65536)
	var stride_b: int = 2 if is_u16 else 4
	for le_v: Variant in (lods_v as Array):
		if not (le_v is Dictionary):
			continue
		var ld: Dictionary = le_v as Dictionary
		var edge_len: float = float(ld.get("edge_length", 0.0))
		var raw_b: PackedByteArray = ld.get("index_data", PackedByteArray()) as PackedByteArray
		var cnt: int = raw_b.size() / stride_b
		if cnt < 3 or edge_len <= 0.0:
			continue
		var idx_arr: PackedInt32Array = PackedInt32Array()
		idx_arr.resize(cnt)
		if is_u16:
			for k: int in range(cnt):
				idx_arr[k] = raw_b.decode_u16(k * 2)
		else:
			for k2: int in range(cnt):
				idx_arr[k2] = raw_b.decode_s32(k2 * 4)
		out_lods[edge_len] = idx_arr
	return out_lods


static func _uf_find(p: PackedInt32Array, x: int) -> int:
	var c: int = x
	while p[c] != c:
		c = p[c]
	var r: int = c
	c = x
	while p[c] != r:
		var nx: int = p[c]
		p[c] = r
		c = nx
	return r


static func _uf_unite(p: PackedInt32Array, a: int, b: int) -> void:
	var ra: int = _uf_find(p, a)
	var rb: int = _uf_find(p, b)
	if ra != rb:
		p[rb] = ra


static func _rebuild_clean_avian_wing_half(
	src_old_ids: PackedInt32Array,
	src_tris: PackedInt32Array,
	vs_in: PackedVector3Array,
	ns_in: PackedVector3Array,
	ts_in: PackedFloat32Array,
	cs_in: PackedColorArray,
	uv_in: PackedVector2Array,
	uv2_in: PackedVector2Array,
	bn_in: PackedInt32Array,
	wt_in: PackedFloat32Array,
	wpv_w: int,
	obs_s: Array[Array]
) -> Dictionary:
	var n_in_v: int = vs_in.size()
	var has_ns: bool = (ns_in.size() == n_in_v)
	var has_ts: bool = (ts_in.size() == n_in_v * 4)
	var has_cs: bool = (cs_in.size() == n_in_v)
	var has_uv: bool = (uv_in.size() == n_in_v)
	var has_uv2: bool = (uv2_in.size() == n_in_v)
	var has_wt: bool = (wpv_w > 0 and wt_in.size() == n_in_v * wpv_w)

	var n_raw: int = src_old_ids.size()
	var raw_vs: PackedVector3Array = PackedVector3Array(); raw_vs.resize(n_raw)
	for i: int in range(n_raw):
		raw_vs[i] = vs_in[src_old_ids[i]]

	# Position-welded connected components on the source wing half
	var pos_key: Dictionary = {}
	var canon: PackedInt32Array = PackedInt32Array(); canon.resize(n_raw)
	for i: int in range(n_raw):
		var p: Vector3 = raw_vs[i]
		var pk: Vector3i = Vector3i(roundi(p.x * 2000.0), roundi(p.y * 2000.0), roundi(p.z * 2000.0))
		if not pos_key.has(pk):
			pos_key[pk] = i
		canon[i] = int(pos_key[pk])
	var uf: PackedInt32Array = PackedInt32Array(); uf.resize(n_raw)
	for i: int in range(n_raw):
		uf[i] = i
	var n_st_in: int = src_tris.size() / 3
	for ti: int in range(n_st_in):
		var a: int = canon[src_tris[ti * 3]]
		var b: int = canon[src_tris[ti * 3 + 1]]
		var c: int = canon[src_tris[ti * 3 + 2]]
		_uf_unite(uf, a, b)
		_uf_unite(uf, b, c)

	var comp_tris_map: Dictionary = {}
	var comp_uvy_max: Dictionary = {}
	for ti: int in range(n_st_in):
		var i0: int = src_tris[ti * 3]
		var i1: int = src_tris[ti * 3 + 1]
		var i2: int = src_tris[ti * 3 + 2]
		var r: int = _uf_find(uf, canon[i0])
		if not comp_tris_map.has(r):
			comp_tris_map[r] = PackedInt32Array()
		var ct: PackedInt32Array = comp_tris_map[r] as PackedInt32Array
		ct.append(i0); ct.append(i1); ct.append(i2)
		comp_tris_map[r] = ct
		if has_uv:
			var umax: float = maxf(uv_in[src_old_ids[i0]].y, maxf(uv_in[src_old_ids[i1]].y, uv_in[src_old_ids[i2]].y))
			comp_uvy_max[r] = maxf(float(comp_uvy_max.get(r, -99.0)), umax)

	var micro_shard_cnt: int = 0
	for r_v: Variant in comp_tris_map.keys():
		var t_cnt: int = (comp_tris_map[r_v] as PackedInt32Array).size() / 3
		if t_cnt < 10:
			micro_shard_cnt += 1

	# Non-avian wings (Dragon/Wyvern continuous patagium) have 0 micro-shards -> return unmodified half
	if micro_shard_cnt == 0 or not has_uv:
		return _pack_passthrough_wing_half(
			src_old_ids, src_tris, vs_in, ns_in, ts_in, cs_in, uv_in, uv2_in, bn_in, wt_in, wpv_w, obs_s
		)

	# Avian 4-tier wing: keep ONLY the welded Leading-Edge Arm (>=100 tris) and intact Flight Remiges (>=10 tris, uvy_max>=0.80)
	var out_vs: PackedVector3Array = PackedVector3Array()
	var out_ns: PackedVector3Array = PackedVector3Array()
	var out_ts: PackedFloat32Array = PackedFloat32Array()
	var out_cs: PackedColorArray = PackedColorArray()
	var out_uv: PackedVector2Array = PackedVector2Array()
	var out_uv2: PackedVector2Array = PackedVector2Array()
	var out_bn: PackedInt32Array = PackedInt32Array()
	var out_wt: PackedFloat32Array = PackedFloat32Array()
	var out_tris: PackedInt32Array = PackedInt32Array()
	var out_bs: Array = []
	for bsi: int in range(obs_s.size()):
		var b_src: Array = obs_s[bsi]
		var bd: Dictionary = {}
		if b_src[Mesh.ARRAY_VERTEX] != null:
			bd["vs"] = PackedVector3Array()
		if b_src[Mesh.ARRAY_NORMAL] != null:
			bd["ns"] = PackedVector3Array()
		if b_src[Mesh.ARRAY_TANGENT] != null:
			bd["ts"] = PackedFloat32Array()
		out_bs.append(bd)

	var le_raw_verts: PackedInt32Array = PackedInt32Array()
	var remige_out_groups: Array[PackedInt32Array] = []
	var global_nrm_acc: Vector3 = Vector3.ZERO

	for r_v2: Variant in comp_tris_map.keys():
		var r_id: int = int(r_v2)
		var ct2: PackedInt32Array = comp_tris_map[r_id] as PackedInt32Array
		var t_cnt2: int = ct2.size() / 3
		var umax2: float = float(comp_uvy_max.get(r_id, 0.0))
		var is_le: bool = (t_cnt2 >= 100)
		var is_remige: bool = (t_cnt2 >= 10 and t_cnt2 < 100 and umax2 >= 0.80)
		if not is_le and not is_remige:
			continue

		var local_remap: Dictionary = {}
		var comp_out_vids: PackedInt32Array = PackedInt32Array()
		for k_i: int in range(ct2.size()):
			var raw_vi: int = ct2[k_i]
			if not local_remap.has(raw_vi):
				var oi: int = src_old_ids[raw_vi]
				var new_id: int = out_vs.size()
				local_remap[raw_vi] = new_id
				comp_out_vids.append(new_id)
				if is_le:
					le_raw_verts.append(new_id)
				out_vs.append(vs_in[oi])
				if has_ns:
					out_ns.append(ns_in[oi])
				if has_ts:
					out_ts.append(ts_in[oi * 4]); out_ts.append(ts_in[oi * 4 + 1])
					out_ts.append(ts_in[oi * 4 + 2]); out_ts.append(ts_in[oi * 4 + 3])
				if has_cs:
					out_cs.append(cs_in[oi])
				if has_uv:
					out_uv.append(uv_in[oi])
				if has_uv2:
					out_uv2.append(uv2_in[oi])
				if has_wt:
					for jw: int in range(wpv_w):
						out_bn.append(bn_in[oi * wpv_w + jw])
						out_wt.append(wt_in[oi * wpv_w + jw])
				for bsi2: int in range(obs_s.size()):
					var b_src2: Array = obs_s[bsi2]
					var bd2: Dictionary = out_bs[bsi2] as Dictionary
					if bd2.has("vs"):
						var bva: PackedVector3Array = bd2["vs"] as PackedVector3Array
						bva.append((b_src2[Mesh.ARRAY_VERTEX] as PackedVector3Array)[oi])
						bd2["vs"] = bva
					if bd2.has("ns"):
						var bna: PackedVector3Array = bd2["ns"] as PackedVector3Array
						bna.append((b_src2[Mesh.ARRAY_NORMAL] as PackedVector3Array)[oi])
						bd2["ns"] = bna
					if bd2.has("ts"):
						var bta: PackedFloat32Array = bd2["ts"] as PackedFloat32Array
						var bts_src: PackedFloat32Array = b_src2[Mesh.ARRAY_TANGENT] as PackedFloat32Array
						bta.append(bts_src[oi * 3]); bta.append(bts_src[oi * 3 + 1]); bta.append(bts_src[oi * 3 + 2])
						bd2["ts"] = bta
			out_tris.append(int(local_remap[raw_vi]))

		if is_remige:
			remige_out_groups.append(comp_out_vids)

	# Build Leading-Edge station table sorted by u = uv.x
	var le_bucket: Dictionary = {}
	for le_vid: int in le_raw_verts:
		var uk: int = roundi(out_uv[le_vid].x * 10000.0)
		if not le_bucket.has(uk):
			le_bucket[uk] = PackedInt32Array()
		var arr_l: PackedInt32Array = le_bucket[uk] as PackedInt32Array
		arr_l.append(le_vid)
		le_bucket[uk] = arr_l
	var le_ukeys: Array = le_bucket.keys()
	le_ukeys.sort()
	var le_stations: Array[Dictionary] = []
	for uk_v: Variant in le_ukeys:
		var vids_l: PackedInt32Array = le_bucket[uk_v] as PackedInt32Array
		var ctr_l: Vector3 = Vector3.ZERO
		for vl: int in vids_l:
			ctr_l += out_vs[vl]
		ctr_l /= float(maxi(1, vids_l.size()))
		var rmax_l: float = 0.0
		for vl2: int in vids_l:
			rmax_l = maxf(rmax_l, out_vs[vl2].distance_to(ctr_l))
		le_stations.append({
			"u": float(int(uk_v)) / 10000.0,
			"ctr": ctr_l,
			"rmax": rmax_l,
			"rep_vid": vids_l[0],
		})

	# Un-pinch every Flight Remige's root ring (uv.y ~ 0.32) strictly in its own plane & tuck cleanly behind LE arm
	var remige_guides: Array[Dictionary] = []
	for rg: PackedInt32Array in remige_out_groups:
		var ring_map: Dictionary = {}
		for vid_r: int in rg:
			var vk: int = roundi(out_uv[vid_r].y * 1000.0)
			if not ring_map.has(vk):
				ring_map[vk] = PackedInt32Array()
			var rb: PackedInt32Array = ring_map[vk] as PackedInt32Array
			rb.append(vid_r)
			ring_map[vk] = rb
		var vkeys: Array = ring_map.keys()
		vkeys.sort()
		if vkeys.size() < 2:
			continue
		var r0_groups: Array[PackedInt32Array] = _group_ring_unique_positions(ring_map[vkeys[0]] as PackedInt32Array, out_vs)
		var r1_groups: Array[PackedInt32Array] = _group_ring_unique_positions(ring_map[vkeys[1]] as PackedInt32Array, out_vs)
		if r0_groups.size() != 3 or r1_groups.size() != 3:
			continue

		var r0_reps: PackedInt32Array = PackedInt32Array([r0_groups[0][0], r0_groups[1][0], r0_groups[2][0]])
		var r1_reps: PackedInt32Array = PackedInt32Array([r1_groups[0][0], r1_groups[1][0], r1_groups[2][0]])
		var r0_ord: PackedInt32Array = _order_vane_ring_triplet_indices(r0_reps, out_vs)
		var r1_ord: PackedInt32Array = _order_vane_ring_triplet_indices(r1_reps, out_vs)
		var g0_lead: PackedInt32Array = r0_groups[r0_ord[0]]
		var g0_mid: PackedInt32Array = r0_groups[r0_ord[1]]
		var g0_trail: PackedInt32Array = r0_groups[r0_ord[2]]
		var v_lead: int = g0_lead[0]; var v_mid: int = g0_mid[0]; var v_trail: int = g0_trail[0]
		var m_lead: int = r1_groups[r1_ord[0]][0]
		var m_mid: int = r1_groups[r1_ord[1]][0]
		var m_trail: int = r1_groups[r1_ord[2]][0]
		if (out_vs[v_lead] - out_vs[v_trail]).dot(out_vs[m_lead] - out_vs[m_trail]) < 0.0:
			var tmp_g: PackedInt32Array = g0_lead
			g0_lead = g0_trail
			g0_trail = tmp_g
			v_lead = g0_lead[0]
			v_trail = g0_trail[0]

		var p_vmid: Vector3 = out_vs[v_mid]
		var p_mmid: Vector3 = out_vs[m_mid]
		var f_vec: Vector3 = p_mmid - p_vmid
		if f_vec.length_squared() < 1e-6:
			continue
		var f_dir: Vector3 = f_vec.normalized()
		var lat_r1: Vector3 = out_vs[m_lead] - out_vs[m_trail]
		var w_r1: float = lat_r1.length()
		if w_r1 < 1e-4:
			continue
		var nrm_p: Vector3 = f_dir.cross(lat_r1).normalized()
		if has_ns and nrm_p.dot(out_ns[m_mid]) < 0.0:
			nrm_p = -nrm_p
		var lat_dir: Vector3 = nrm_p.cross(f_dir).normalized()
		if lat_dir.dot(lat_r1) < 0.0:
			lat_dir = -lat_dir
		global_nrm_acc += nrm_p

		# Also find tip position of this remige (highest uv.y ring) for carpal-bridge synthesis
		var tip_g: PackedInt32Array = ring_map[vkeys[vkeys.size() - 1]] as PackedInt32Array
		var p_tip_rem: Vector3 = out_vs[tip_g[0]]

		var u_span: float = out_uv[v_mid].x
		var camber_v: Vector3 = nrm_p * (p_vmid - 0.5 * (out_vs[v_lead] + out_vs[v_trail])).dot(nrm_p)
		var base_c: Vector3 = p_vmid - camber_v

		# Un-pinch ALL split vertices in ring 0 laterally in-plane while clamping every ring0<->ring1 edge <= 0.545m
		var d_chord_r1: float = base_c.distance_to(p_mmid)
		var max_lat_r0: float = sqrt(maxf(0.0025, 0.545 * 0.545 - d_chord_r1 * d_chord_r1))
		var want_lead_w: float = minf(w_r1 * 0.44 * 0.96, minf(max_lat_r0 * 0.94, 0.25))
		var want_trail_w: float = minf(w_r1 * 0.60 * (0.56 if u_span < 0.12 else 0.95), minf(max_lat_r0 * 0.94, 0.27))
		var new_p_mid: Vector3 = base_c + camber_v
		var new_p_lead: Vector3 = base_c + lat_dir * want_lead_w
		var new_p_trail: Vector3 = base_c - lat_dir * want_trail_w
		for vid_m: int in g0_mid:
			out_vs[vid_m] = new_p_mid
			if has_cs: out_cs[vid_m].a = 0.0
		for vid_l: int in g0_lead:
			out_vs[vid_l] = new_p_lead
			if has_cs: out_cs[vid_l].a = 0.0
		for vid_t: int in g0_trail:
			out_vs[vid_t] = new_p_trail
			if has_cs: out_cs[vid_t].a = 0.0

		# Extrude 1 short in-plane Root-Cuff Quad Pair (uv.y = 0.20) forward to 14mm behind Leading-Edge Golden Wing Arm
		var cuff_root_c: Vector3 = base_c
		if not le_stations.is_empty():
			var u_le_hi: float = float(le_stations[le_stations.size() - 1]["u"])
			if u_span <= u_le_hi + 0.04:
				var le_s: Dictionary = _sample_le_station(le_stations, u_span)
				var le_c: Vector3 = le_s["ctr"] as Vector3
				var le_r: float = float(le_s["rmax"])
				var cur_gap: float = (base_c - le_c).dot(f_dir)
				var tgt_gap: float = le_r + (0.034 if u_span < 0.14 else 0.014)
				var max_adv: float = 0.016 if u_span < 0.12 else 0.125
				var adv: float = clampf(cur_gap - tgt_gap, 0.0, max_adv)
				if adv > 0.008:
					cuff_root_c = base_c - f_dir * adv
					var c_lead_p: Vector3 = cuff_root_c + lat_dir * (want_lead_w * 0.94)
					var c_mid_p: Vector3 = cuff_root_c + camber_v
					var c_trail_p: Vector3 = cuff_root_c - lat_dir * (want_trail_w * 0.94)
					var c_uv: Vector2 = Vector2(u_span, 0.20)
					var c_lead_id: int = _append_wing_synth_vert(
						c_lead_p, nrm_p, c_uv, v_lead,
						out_vs, out_ns, out_ts, out_cs, out_uv, out_uv2, out_bn, out_wt, wpv_w, out_bs,
						has_ns, has_ts, has_cs, has_uv2, has_wt
					)
					var c_mid_id: int = _append_wing_synth_vert(
						c_mid_p, nrm_p, c_uv, v_mid,
						out_vs, out_ns, out_ts, out_cs, out_uv, out_uv2, out_bn, out_wt, wpv_w, out_bs,
						has_ns, has_ts, has_cs, has_uv2, has_wt
					)
					var c_trail_id: int = _append_wing_synth_vert(
						c_trail_p, nrm_p, c_uv, v_trail,
						out_vs, out_ns, out_ts, out_cs, out_uv, out_uv2, out_bn, out_wt, wpv_w, out_bs,
						has_ns, has_ts, has_cs, has_uv2, has_wt
					)
					_append_oriented_quad(out_tris, out_vs, c_lead_id, c_mid_id, v_mid, v_lead, nrm_p)
					_append_oriented_quad(out_tris, out_vs, c_mid_id, c_trail_id, v_trail, v_mid, nrm_p)

		var ring_rep_vids: PackedInt32Array = PackedInt32Array()
		for vkv: Variant in vkeys:
			var r_vids_s: PackedInt32Array = ring_map[vkv] as PackedInt32Array
			ring_rep_vids.append(r_vids_s[0])

		remige_guides.append({
			"u": u_span,
			"root": cuff_root_c,
			"r0_mid": base_c,
			"tip": p_tip_rem,
			"w": w_r1,
			"lat_dir": lat_dir,
			"f_dir": f_dir,
			"nrm": nrm_p,
			"rep_vid": v_mid,
			"ring_reps": ring_rep_vids,
			"all_vids": rg,
		})

	# Synthesize 2-feather Japanese-fan (sensu) Carpal Bridge (u ~ 0.574 & 0.613) + elastic carpal weight coupling
	# across WingElbow <-> WingWrist hinge (0 wrist V-notch!), plus Dorsal/Ventral Scalloped Greater-Covert Mantle
	remige_guides.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["u"]) < float(b["u"]))
	if remige_guides.size() >= 6 and le_stations.size() >= 4 and global_nrm_acc.length_squared() > 1e-4:
		var sheet_nrm: Vector3 = global_nrm_acc.normalized()
		var carp_idx: int = -1
		for gi: int in range(remige_guides.size() - 1):
			var u0_g: float = float(remige_guides[gi]["u"])
			var u1_g: float = float(remige_guides[gi + 1]["u"])
			if u0_g <= 0.58 and u1_g >= 0.58:
				carp_idx = gi
				break
		if carp_idx >= 0:
			var g_a: Dictionary = remige_guides[carp_idx]
			var g_b: Dictionary = remige_guides[carp_idx + 1]
			var reps_a: PackedInt32Array = g_a["ring_reps"] as PackedInt32Array
			var reps_b: PackedInt32Array = g_b["ring_reps"] as PackedInt32Array

			# Couple neighbor remiges across the carpal joint (22% into distal secondary, 16% into proximal primary)
			if has_wt and reps_a.size() >= 2 and reps_b.size() >= 2:
				var donor_b_tip: int = reps_b[reps_b.size() - 1]
				var donor_a_tip: int = reps_a[reps_a.size() - 1]
				var donor_b_root: int = reps_b[0]
				var donor_a_root: int = reps_a[0]
				for vid_ga: int in (g_a["all_vids"] as PackedInt32Array):
					var tf_ga: float = clampf((out_uv[vid_ga].y - 0.28) / 0.68, 0.0, 1.0)
					var db_v: int = donor_b_tip if tf_ga >= 0.45 else donor_b_root
					_mix_vertex_weights_in_place(out_bn, out_wt, wpv_w, vid_ga, db_v, 0.24)
				for vid_gb: int in (g_b["all_vids"] as PackedInt32Array):
					var tf_gb: float = clampf((out_uv[vid_gb].y - 0.28) / 0.68, 0.0, 1.0)
					var da_v: int = donor_a_tip if tf_gb >= 0.45 else donor_a_root
					_mix_vertex_weights_in_place(out_bn, out_wt, wpv_w, vid_gb, da_v, 0.16)

			var bridge_specs: Array[Dictionary] = [
				{"alpha": 0.30, "w_t": 0.38, "z_off": 0.0135},
				{"alpha": 0.58, "w_t": 0.64, "z_off": 0.0168},
				{"alpha": 0.82, "w_t": 0.84, "z_off": 0.0200},
			]
			for bs_d: Dictionary in bridge_specs:
				var alpha_f: float = float(bs_d["alpha"])
				var wt_blend: float = float(bs_d["w_t"])
				var z_off_f: float = float(bs_d["z_off"])
				var u_ax: float = lerpf(float(g_a["u"]), float(g_b["u"]), alpha_f)
				var r_ax: Vector3 = (g_a["root"] as Vector3).lerp(g_b["root"] as Vector3, alpha_f) + sheet_nrm * z_off_f
				var t_ax: Vector3 = (g_a["tip"] as Vector3).lerp(g_b["tip"] as Vector3, alpha_f) + sheet_nrm * z_off_f
				var ax_vec: Vector3 = t_ax - r_ax
				var ax_len: float = ax_vec.length()
				if ax_len <= 0.25:
					continue
				var ax_f: Vector3 = ax_vec / ax_len
				var ax_lat: Vector3 = (sheet_nrm.cross(ax_f)).normalized()
				if ax_lat.dot(g_a["lat_dir"] as Vector3) < 0.0:
					ax_lat = -ax_lat
				var w_ax: float = minf(0.42, 0.78 * (float(g_a["w"]) + float(g_b["w"])))
				var n_ax_st: int = 5
				var ax_rings: Array[PackedInt32Array] = []
				for asi: int in range(n_ax_st):
					var tf_a: float = float(asi) / float(n_ax_st - 1)
					var c_ax: Vector3 = r_ax.lerp(t_ax, tf_a)
					var uv_y_ax: float = lerpf(0.22, 0.96, tf_a)
					var ia_st: int = clampi(roundi(tf_a * float(reps_a.size() - 1)), 0, reps_a.size() - 1)
					var ib_st: int = clampi(roundi(tf_a * float(reps_b.size() - 1)), 0, reps_b.size() - 1)
					var vid_a: int = reps_a[ia_st]
					var vid_b: int = reps_b[ib_st]
					if asi == n_ax_st - 1:
						var vt_id: int = _append_wing_synth_vert_blended(
							c_ax, sheet_nrm, Vector2(u_ax, uv_y_ax), vid_a, vid_b, wt_blend, 0.16,
							out_vs, out_ns, out_ts, out_cs, out_uv, out_uv2, out_bn, out_wt, wpv_w, out_bs,
							has_ns, has_ts, has_cs, has_uv2, has_wt
						)
						ax_rings.append(PackedInt32Array([vt_id]))
					else:
						var w_s: float = w_ax * (0.94 if tf_a < 0.25 else (1.04 if tf_a < 0.72 else pow(1.0 - (tf_a - 0.72) / 0.28, 0.68)))
						var lid: int = _append_wing_synth_vert_blended(
							c_ax + ax_lat * (w_s * 0.48), sheet_nrm, Vector2(u_ax, uv_y_ax), vid_a, vid_b, clampf(wt_blend - 0.06, 0.0, 1.0), 0.0,
							out_vs, out_ns, out_ts, out_cs, out_uv, out_uv2, out_bn, out_wt, wpv_w, out_bs,
							has_ns, has_ts, has_cs, has_uv2, has_wt
						)
						var mid_id: int = _append_wing_synth_vert_blended(
							c_ax + sheet_nrm * 0.0012, sheet_nrm, Vector2(u_ax, uv_y_ax), vid_a, vid_b, wt_blend, 0.0,
							out_vs, out_ns, out_ts, out_cs, out_uv, out_uv2, out_bn, out_wt, wpv_w, out_bs,
							has_ns, has_ts, has_cs, has_uv2, has_wt
						)
						var tid: int = _append_wing_synth_vert_blended(
							c_ax - ax_lat * (w_s * 0.52), sheet_nrm, Vector2(u_ax, uv_y_ax), vid_a, vid_b, clampf(wt_blend + 0.06, 0.0, 1.0), 0.0,
							out_vs, out_ns, out_ts, out_cs, out_uv, out_uv2, out_bn, out_wt, wpv_w, out_bs,
							has_ns, has_ts, has_cs, has_uv2, has_wt
						)
						ax_rings.append(PackedInt32Array([lid, mid_id, tid]))
				for asi2: int in range(n_ax_st - 1):
					var ra_ax: PackedInt32Array = ax_rings[asi2]
					var rb_ax: PackedInt32Array = ax_rings[asi2 + 1]
					if rb_ax.size() == 1:
						var tv_ax: int = rb_ax[0]
						_append_oriented_tri(out_tris, out_vs, ra_ax[0], ra_ax[1], tv_ax, sheet_nrm)
						_append_oriented_tri(out_tris, out_vs, ra_ax[1], ra_ax[2], tv_ax, sheet_nrm)
					else:
						_append_oriented_quad(out_tris, out_vs, ra_ax[0], ra_ax[1], rb_ax[1], rb_ax[0], sheet_nrm)
						_append_oriented_quad(out_tris, out_vs, ra_ax[1], ra_ax[2], rb_ax[2], rb_ax[1], sheet_nrm)

		var u_le_max_val: float = float(le_stations[le_stations.size() - 1]["u"])
		var u_cov_hi: float = minf(0.88, float(remige_guides[remige_guides.size() - 1]["u"]) - 0.04)
		var u_cov_lo: float = maxf(0.11, float(remige_guides[0]["u"]) + 0.02)
		var n_sc: int = 19  # 9 smooth scalloped covert feather arches with blended weights across WingWrist!
		if u_cov_hi > u_cov_lo + 0.15:
			for side_s: float in [1.0, -1.0]:
				var plane_off: Vector3 = sheet_nrm * (0.0245 * side_s)
				var face_nrm: Vector3 = sheet_nrm * side_s
				var row_root_ids: PackedInt32Array = PackedInt32Array()
				var row_mid_ids: PackedInt32Array = PackedInt32Array()
				var row_tip_ids: PackedInt32Array = PackedInt32Array()
				for si: int in range(n_sc):
					var ft: float = float(si) / float(n_sc - 1)
					var u_c: float = lerpf(u_cov_lo, u_cov_hi, ft)
					var rg_s: Dictionary = _sample_remige_guide_blended(remige_guides, u_c)
					var fd_c: Vector3 = (rg_s["f_dir"] as Vector3)
					fd_c = (fd_c - sheet_nrm * fd_c.dot(sheet_nrm)).normalized()
					var root_plane_pt: Vector3 = rg_s["root"] as Vector3
					var p_r_base: Vector3 = root_plane_pt
					if u_c <= u_le_max_val:
						var le_st: Dictionary = _sample_le_station(le_stations, u_c)
						var le_ctr_p: Vector3 = le_st["ctr"] as Vector3
						var le_on_plane: Vector3 = le_ctr_p + sheet_nrm * (root_plane_pt - le_ctr_p).dot(sheet_nrm)
						var le_anchor: Vector3 = le_on_plane + fd_c * (float(le_st["rmax"]) + 0.015)
						var hand_fade: float = _smoothstep_f(u_le_max_val - 0.16, u_le_max_val, u_c)
						p_r_base = le_anchor.lerp(root_plane_pt, hand_fade)
					var scallop: float = absf(sin(ft * 9.0 * PI))
					var cov_len: float = (0.20 + 0.11 * sin(ft * PI * 0.88)) * (0.78 + 0.26 * scallop)
					var p_r: Vector3 = p_r_base + plane_off
					var p_m: Vector3 = p_r + fd_c * (cov_len * 0.52) + sheet_nrm * (0.0025 * side_s * scallop)
					var p_t: Vector3 = p_r + fd_c * cov_len
					var vid_0: int = int(rg_s["vid_a"])
					var vid_1: int = int(rg_s["vid_b"])
					var blend_t: float = float(rg_s["blend_t"])
					row_root_ids.append(_append_wing_synth_vert_blended(
						p_r, face_nrm, Vector2(u_c, 0.16), vid_0, vid_1, blend_t, 0.0,
						out_vs, out_ns, out_ts, out_cs, out_uv, out_uv2, out_bn, out_wt, wpv_w, out_bs,
						has_ns, has_ts, has_cs, has_uv2, has_wt
					))
					row_mid_ids.append(_append_wing_synth_vert_blended(
						p_m, face_nrm, Vector2(u_c, 0.28), vid_0, vid_1, blend_t, 0.0,
						out_vs, out_ns, out_ts, out_cs, out_uv, out_uv2, out_bn, out_wt, wpv_w, out_bs,
						has_ns, has_ts, has_cs, has_uv2, has_wt
					))
					row_tip_ids.append(_append_wing_synth_vert_blended(
						p_t, face_nrm, Vector2(u_c, 0.44), vid_0, vid_1, blend_t, 0.0,
						out_vs, out_ns, out_ts, out_cs, out_uv, out_uv2, out_bn, out_wt, wpv_w, out_bs,
						has_ns, has_ts, has_cs, has_uv2, has_wt
					))
				for si2: int in range(n_sc - 1):
					var r_a: int = row_root_ids[si2]; var r_b: int = row_root_ids[si2 + 1]
					var m_a: int = row_mid_ids[si2]; var m_b: int = row_mid_ids[si2 + 1]
					var t_a: int = row_tip_ids[si2]; var t_b: int = row_tip_ids[si2 + 1]
					_append_oriented_quad(out_tris, out_vs, r_a, r_b, m_b, m_a, face_nrm)
					_append_oriented_quad(out_tris, out_vs, m_a, m_b, t_b, t_a, face_nrm)

	return {
		"vs": out_vs, "ns": out_ns, "ts": out_ts, "cs": out_cs,
		"uv": out_uv, "uv2": out_uv2, "bn": out_bn, "wt": out_wt,
		"tris": out_tris, "bs": out_bs,
	}


static func _pack_passthrough_wing_half(
	src_old_ids: PackedInt32Array,
	src_tris: PackedInt32Array,
	vs_in: PackedVector3Array,
	ns_in: PackedVector3Array,
	ts_in: PackedFloat32Array,
	cs_in: PackedColorArray,
	uv_in: PackedVector2Array,
	uv2_in: PackedVector2Array,
	bn_in: PackedInt32Array,
	wt_in: PackedFloat32Array,
	wpv_w: int,
	obs_s: Array[Array]
) -> Dictionary:
	var n_in_v: int = vs_in.size()
	var n_src: int = src_old_ids.size()
	var h_vs: PackedVector3Array = PackedVector3Array(); h_vs.resize(n_src)
	var h_ns: PackedVector3Array = PackedVector3Array()
	if ns_in.size() == n_in_v:
		h_ns.resize(n_src)
	var h_ts: PackedFloat32Array = PackedFloat32Array()
	if ts_in.size() == n_in_v * 4:
		h_ts.resize(n_src * 4)
	var h_cs: PackedColorArray = PackedColorArray()
	if cs_in.size() == n_in_v:
		h_cs.resize(n_src)
	var h_uv: PackedVector2Array = PackedVector2Array()
	if uv_in.size() == n_in_v:
		h_uv.resize(n_src)
	var h_uv2: PackedVector2Array = PackedVector2Array()
	if uv2_in.size() == n_in_v:
		h_uv2.resize(n_src)
	var h_bn: PackedInt32Array = PackedInt32Array()
	var h_wt: PackedFloat32Array = PackedFloat32Array()
	if wpv_w > 0 and wt_in.size() == n_in_v * wpv_w:
		h_bn.resize(n_src * wpv_w)
		h_wt.resize(n_src * wpv_w)
	for i: int in range(n_src):
		var oi: int = src_old_ids[i]
		h_vs[i] = vs_in[oi]
		if not h_ns.is_empty():
			h_ns[i] = ns_in[oi]
		if not h_ts.is_empty():
			h_ts[i * 4] = ts_in[oi * 4]; h_ts[i * 4 + 1] = ts_in[oi * 4 + 1]
			h_ts[i * 4 + 2] = ts_in[oi * 4 + 2]; h_ts[i * 4 + 3] = ts_in[oi * 4 + 3]
		if not h_cs.is_empty():
			h_cs[i] = cs_in[oi]
		if not h_uv.is_empty():
			h_uv[i] = uv_in[oi]
		if not h_uv2.is_empty():
			h_uv2[i] = uv2_in[oi]
		if not h_wt.is_empty():
			for jw: int in range(wpv_w):
				h_bn[i * wpv_w + jw] = bn_in[oi * wpv_w + jw]
				h_wt[i * wpv_w + jw] = wt_in[oi * wpv_w + jw]
	var h_bs: Array = []
	for bsi: int in range(obs_s.size()):
		var b_e: Array = obs_s[bsi]
		var bd: Dictionary = {}
		if b_e[Mesh.ARRAY_VERTEX] != null:
			var bvs_src: PackedVector3Array = b_e[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var bvs_h: PackedVector3Array = PackedVector3Array(); bvs_h.resize(n_src)
			for k: int in range(n_src):
				bvs_h[k] = bvs_src[src_old_ids[k]]
			bd["vs"] = bvs_h
		if b_e[Mesh.ARRAY_NORMAL] != null:
			var bns_src: PackedVector3Array = b_e[Mesh.ARRAY_NORMAL] as PackedVector3Array
			var bns_h: PackedVector3Array = PackedVector3Array(); bns_h.resize(n_src)
			for k2: int in range(n_src):
				bns_h[k2] = bns_src[src_old_ids[k2]]
			bd["ns"] = bns_h
		if b_e[Mesh.ARRAY_TANGENT] != null:
			var bts_src: PackedFloat32Array = b_e[Mesh.ARRAY_TANGENT] as PackedFloat32Array
			var bts_h: PackedFloat32Array = PackedFloat32Array(); bts_h.resize(n_src * 3)
			for k3: int in range(n_src):
				var oi3: int = src_old_ids[k3]
				bts_h[k3 * 3] = bts_src[oi3 * 3]; bts_h[k3 * 3 + 1] = bts_src[oi3 * 3 + 1]; bts_h[k3 * 3 + 2] = bts_src[oi3 * 3 + 2]
			bd["ts"] = bts_h
		h_bs.append(bd)
	return {
		"vs": h_vs, "ns": h_ns, "ts": h_ts, "cs": h_cs,
		"uv": h_uv, "uv2": h_uv2, "bn": h_bn, "wt": h_wt,
		"tris": src_tris, "bs": h_bs,
	}


static func _mix_vertex_weights_in_place(
	out_bn: PackedInt32Array,
	out_wt: PackedFloat32Array,
	wpv_w: int,
	target_vid: int,
	donor_vid: int,
	donor_frac: float
) -> void:
	var w_map: Dictionary = {}
	var keep_f: float = 1.0 - donor_frac
	for jw: int in range(wpv_w):
		var bt: int = out_bn[target_vid * wpv_w + jw]
		var wt_v: float = out_wt[target_vid * wpv_w + jw] * keep_f
		if wt_v > 1e-5:
			w_map[bt] = float(w_map.get(bt, 0.0)) + wt_v
		var bd: int = out_bn[donor_vid * wpv_w + jw]
		var wd_v: float = out_wt[donor_vid * wpv_w + jw] * donor_frac
		if wd_v > 1e-5:
			w_map[bd] = float(w_map.get(bd, 0.0)) + wd_v
	var pairs: Array[Dictionary] = []
	for bk_v: Variant in w_map.keys():
		pairs.append({"b": int(bk_v), "w": float(w_map[bk_v])})
	pairs.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["w"]) > float(y["w"]))
	var w_sum: float = 0.0
	var take_n: int = mini(wpv_w, pairs.size())
	for pi: int in range(take_n):
		w_sum += float(pairs[pi]["w"])
	for pi2: int in range(wpv_w):
		if pi2 < take_n and w_sum > 1e-5:
			out_bn[target_vid * wpv_w + pi2] = int(pairs[pi2]["b"])
			out_wt[target_vid * wpv_w + pi2] = float(pairs[pi2]["w"]) / w_sum
		else:
			out_bn[target_vid * wpv_w + pi2] = 0
			out_wt[target_vid * wpv_w + pi2] = 0.0


static func _group_ring_unique_positions(vids: PackedInt32Array, vs: PackedVector3Array) -> Array[PackedInt32Array]:
	var buckets: Dictionary = {}
	var order_keys: Array[Vector3i] = []
	for vid: int in vids:
		var p: Vector3 = vs[vid]
		var k: Vector3i = Vector3i(roundi(p.x * 2000.0), roundi(p.y * 2000.0), roundi(p.z * 2000.0))
		if not buckets.has(k):
			buckets[k] = PackedInt32Array()
			order_keys.append(k)
		var arr: PackedInt32Array = buckets[k] as PackedInt32Array
		arr.append(vid)
		buckets[k] = arr
	var out_g: Array[PackedInt32Array] = []
	for ok: Vector3i in order_keys:
		out_g.append(buckets[ok] as PackedInt32Array)
	return out_g


static func _order_vane_ring_triplet_indices(reps: PackedInt32Array, vs: PackedVector3Array) -> PackedInt32Array:
	var dab: float = vs[reps[0]].distance_squared_to(vs[reps[1]])
	var dbc: float = vs[reps[1]].distance_squared_to(vs[reps[2]])
	var dca: float = vs[reps[2]].distance_squared_to(vs[reps[0]])
	if dab >= dbc and dab >= dca:
		return PackedInt32Array([0, 2, 1])
	if dbc >= dab and dbc >= dca:
		return PackedInt32Array([1, 0, 2])
	return PackedInt32Array([2, 1, 0])


static func _sample_remige_guide_blended(guides: Array[Dictionary], u_q: float) -> Dictionary:
	var n: int = guides.size()
	if u_q <= float(guides[0]["u"]) or n == 1:
		var v0: int = int(guides[0]["rep_vid"])
		return {
			"u": u_q, "root": guides[0]["root"], "f_dir": guides[0]["f_dir"],
			"nrm": guides[0]["nrm"], "vid_a": v0, "vid_b": v0, "blend_t": 0.0,
		}
	if u_q >= float(guides[n - 1]["u"]):
		var vn: int = int(guides[n - 1]["rep_vid"])
		return {
			"u": u_q, "root": guides[n - 1]["root"], "f_dir": guides[n - 1]["f_dir"],
			"nrm": guides[n - 1]["nrm"], "vid_a": vn, "vid_b": vn, "blend_t": 0.0,
		}
	for i: int in range(n - 1):
		var u0: float = float(guides[i]["u"])
		var u1: float = float(guides[i + 1]["u"])
		if u_q <= u1:
			var t: float = clampf((u_q - u0) / maxf(1e-5, u1 - u0), 0.0, 1.0)
			return {
				"u": u_q,
				"root": (guides[i]["root"] as Vector3).lerp(guides[i + 1]["root"] as Vector3, t),
				"f_dir": ((guides[i]["f_dir"] as Vector3).lerp(guides[i + 1]["f_dir"] as Vector3, t)).normalized(),
				"nrm": ((guides[i]["nrm"] as Vector3).lerp(guides[i + 1]["nrm"] as Vector3, t)).normalized(),
				"vid_a": int(guides[i]["rep_vid"]),
				"vid_b": int(guides[i + 1]["rep_vid"]),
				"blend_t": t,
			}
	var vl: int = int(guides[n - 1]["rep_vid"])
	return {
		"u": u_q, "root": guides[n - 1]["root"], "f_dir": guides[n - 1]["f_dir"],
		"nrm": guides[n - 1]["nrm"], "vid_a": vl, "vid_b": vl, "blend_t": 0.0,
	}


static func _append_wing_synth_vert_blended(
	pos: Vector3,
	nrm: Vector3,
	uv_p: Vector2,
	vid_a: int,
	vid_b: int,
	blend_t: float,
	outline_a: float,
	out_vs: PackedVector3Array,
	out_ns: PackedVector3Array,
	out_ts: PackedFloat32Array,
	out_cs: PackedColorArray,
	out_uv: PackedVector2Array,
	out_uv2: PackedVector2Array,
	out_bn: PackedInt32Array,
	out_wt: PackedFloat32Array,
	wpv_w: int,
	out_bs: Array,
	has_ns: bool,
	has_ts: bool,
	has_cs: bool,
	has_uv2: bool,
	has_wt: bool
) -> int:
	var nid: int = out_vs.size()
	out_vs.append(pos)
	if has_ns:
		out_ns.append(nrm)
	if has_ts:
		var t_ref: Vector3 = Vector3(0.0, 1.0, 0.0) if absf(nrm.y) < 0.92 else Vector3(1.0, 0.0, 0.0)
		var tan_v: Vector3 = t_ref.cross(nrm).normalized()
		out_ts.append(tan_v.x); out_ts.append(tan_v.y); out_ts.append(tan_v.z); out_ts.append(1.0)
	if has_cs:
		var ca: Color = out_cs[vid_a]
		var cb: Color = out_cs[vid_b]
		var cm: Color = ca.lerp(cb, blend_t)
		out_cs.append(Color(cm.r, cm.g, cm.b, outline_a))
	out_uv.append(uv_p)
	if has_uv2:
		out_uv2.append(Vector2(clampf(uv_p.x, 0.02, 0.98), clampf(1.0 - uv_p.y, 0.02, 0.98)))
	if has_wt:
		var w_map: Dictionary = {}
		var wa_f: float = 1.0 - blend_t
		var wb_f: float = blend_t
		for jw: int in range(wpv_w):
			var ba: int = out_bn[vid_a * wpv_w + jw]
			var wa: float = out_wt[vid_a * wpv_w + jw] * wa_f
			if wa > 1e-5:
				w_map[ba] = float(w_map.get(ba, 0.0)) + wa
			var bb: int = out_bn[vid_b * wpv_w + jw]
			var wb: float = out_wt[vid_b * wpv_w + jw] * wb_f
			if wb > 1e-5:
				w_map[bb] = float(w_map.get(bb, 0.0)) + wb
		var pairs: Array[Dictionary] = []
		for bk_v: Variant in w_map.keys():
			pairs.append({"b": int(bk_v), "w": float(w_map[bk_v])})
		pairs.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["w"]) > float(y["w"]))
		var w_sum: float = 0.0
		var take_n: int = mini(wpv_w, pairs.size())
		for pi: int in range(take_n):
			w_sum += float(pairs[pi]["w"])
		for pi2: int in range(wpv_w):
			if pi2 < take_n and w_sum > 1e-5:
				out_bn.append(int(pairs[pi2]["b"]))
				out_wt.append(float(pairs[pi2]["w"]) / w_sum)
			else:
				out_bn.append(0)
				out_wt.append(0.0)
	for bsi: int in range(out_bs.size()):
		var bd: Dictionary = out_bs[bsi] as Dictionary
		if bd.has("vs"):
			var bva: PackedVector3Array = bd["vs"] as PackedVector3Array
			bva.append(pos)
			bd["vs"] = bva
		if bd.has("ns"):
			var bna: PackedVector3Array = bd["ns"] as PackedVector3Array
			bna.append(nrm)
			bd["ns"] = bna
		if bd.has("ts"):
			var bta: PackedFloat32Array = bd["ts"] as PackedFloat32Array
			bta.append(1.0); bta.append(0.0); bta.append(0.0)
			bd["ts"] = bta
	return nid


static func _append_oriented_tri(
	out_tris: PackedInt32Array,
	out_vs: PackedVector3Array,
	a: int,
	b: int,
	c: int,
	want_nrm: Vector3
) -> void:
	var n_chk: Vector3 = (out_vs[b] - out_vs[a]).cross(out_vs[c] - out_vs[a])
	if n_chk.dot(want_nrm) >= 0.0:
		out_tris.append(a); out_tris.append(b); out_tris.append(c)
	else:
		out_tris.append(a); out_tris.append(c); out_tris.append(b)


static func _order_vane_ring_triplet(vids: PackedInt32Array, vs: PackedVector3Array) -> PackedInt32Array:
	var a: int = vids[0]; var b: int = vids[1]; var c: int = vids[2]
	var dab: float = vs[a].distance_squared_to(vs[b])
	var dbc: float = vs[b].distance_squared_to(vs[c])
	var dca: float = vs[c].distance_squared_to(vs[a])
	if dab >= dbc and dab >= dca:
		return PackedInt32Array([a, c, b])
	if dbc >= dab and dbc >= dca:
		return PackedInt32Array([b, a, c])
	return PackedInt32Array([c, b, a])


static func _sample_le_station(stations: Array[Dictionary], u_q: float) -> Dictionary:
	var n: int = stations.size()
	if u_q <= float(stations[0]["u"]) or n == 1:
		return stations[0]
	if u_q >= float(stations[n - 1]["u"]):
		return stations[n - 1]
	for i: int in range(n - 1):
		var u0: float = float(stations[i]["u"])
		var u1: float = float(stations[i + 1]["u"])
		if u_q <= u1:
			var t: float = clampf((u_q - u0) / maxf(1e-5, u1 - u0), 0.0, 1.0)
			return {
				"u": u_q,
				"ctr": (stations[i]["ctr"] as Vector3).lerp(stations[i + 1]["ctr"] as Vector3, t),
				"rmax": lerpf(float(stations[i]["rmax"]), float(stations[i + 1]["rmax"]), t),
				"rep_vid": int(stations[i]["rep_vid"] if t < 0.5 else stations[i + 1]["rep_vid"]),
			}
	return stations[n - 1]


static func _sample_remige_guide(guides: Array[Dictionary], u_q: float) -> Dictionary:
	var n: int = guides.size()
	if u_q <= float(guides[0]["u"]) or n == 1:
		return guides[0]
	if u_q >= float(guides[n - 1]["u"]):
		return guides[n - 1]
	for i: int in range(n - 1):
		var u0: float = float(guides[i]["u"])
		var u1: float = float(guides[i + 1]["u"])
		if u_q <= u1:
			var t: float = clampf((u_q - u0) / maxf(1e-5, u1 - u0), 0.0, 1.0)
			return {
				"u": u_q,
				"root": (guides[i]["root"] as Vector3).lerp(guides[i + 1]["root"] as Vector3, t),
				"f_dir": ((guides[i]["f_dir"] as Vector3).lerp(guides[i + 1]["f_dir"] as Vector3, t)).normalized(),
				"nrm": ((guides[i]["nrm"] as Vector3).lerp(guides[i + 1]["nrm"] as Vector3, t)).normalized(),
				"rep_vid": int(guides[i]["rep_vid"] if t < 0.5 else guides[i + 1]["rep_vid"]),
			}
	return guides[n - 1]


static func _append_wing_synth_vert(
	pos: Vector3,
	nrm: Vector3,
	uv_p: Vector2,
	donor_vid: int,
	out_vs: PackedVector3Array,
	out_ns: PackedVector3Array,
	out_ts: PackedFloat32Array,
	out_cs: PackedColorArray,
	out_uv: PackedVector2Array,
	out_uv2: PackedVector2Array,
	out_bn: PackedInt32Array,
	out_wt: PackedFloat32Array,
	wpv_w: int,
	out_bs: Array,
	has_ns: bool,
	has_ts: bool,
	has_cs: bool,
	has_uv2: bool,
	has_wt: bool
) -> int:
	var nid: int = out_vs.size()
	out_vs.append(pos)
	if has_ns:
		out_ns.append(nrm)
	if has_ts:
		var t_ref: Vector3 = Vector3(0.0, 1.0, 0.0) if absf(nrm.y) < 0.92 else Vector3(1.0, 0.0, 0.0)
		var tan_v: Vector3 = t_ref.cross(nrm).normalized()
		out_ts.append(tan_v.x); out_ts.append(tan_v.y); out_ts.append(tan_v.z); out_ts.append(1.0)
	if has_cs:
		var dc: Color = out_cs[donor_vid]
		out_cs.append(Color(dc.r, dc.g, dc.b, 0.0))
	out_uv.append(uv_p)
	if has_uv2:
		out_uv2.append(Vector2(clampf(uv_p.x, 0.02, 0.98), clampf(1.0 - uv_p.y, 0.02, 0.98)))
	if has_wt:
		for jw: int in range(wpv_w):
			out_bn.append(out_bn[donor_vid * wpv_w + jw])
			out_wt.append(out_wt[donor_vid * wpv_w + jw])
	for bsi: int in range(out_bs.size()):
		var bd: Dictionary = out_bs[bsi] as Dictionary
		if bd.has("vs"):
			var bva: PackedVector3Array = bd["vs"] as PackedVector3Array
			bva.append(pos)
			bd["vs"] = bva
		if bd.has("ns"):
			var bna: PackedVector3Array = bd["ns"] as PackedVector3Array
			bna.append(nrm)
			bd["ns"] = bna
		if bd.has("ts"):
			var bta: PackedFloat32Array = bd["ts"] as PackedFloat32Array
			bta.append(1.0); bta.append(0.0); bta.append(0.0)
			bd["ts"] = bta
	return nid


static func _append_oriented_quad(
	out_tris: PackedInt32Array,
	out_vs: PackedVector3Array,
	a: int,
	b: int,
	c: int,
	d: int,
	want_nrm: Vector3
) -> void:
	var n_chk: Vector3 = (out_vs[b] - out_vs[a]).cross(out_vs[c] - out_vs[a])
	if n_chk.dot(want_nrm) >= 0.0:
		out_tris.append(a); out_tris.append(b); out_tris.append(c)
		out_tris.append(a); out_tris.append(c); out_tris.append(d)
	else:
		out_tris.append(a); out_tris.append(c); out_tris.append(b)
		out_tris.append(a); out_tris.append(d); out_tris.append(c)


## `flutter` scales the waves that the shader adds to the hair on top of its spring bones. Short tufts need less of them.
## With `as_one` the waves run through all its tiers alike, and each lock moves with its edges, also where those have no ink (alpha 0).
static func _ensure_mane_custom0_mesh(orig_am: ArrayMesh, skel: Skeleton3D, skin_res: Skin = null, is_fetlock_surf: bool = false, flutter: float = 1.0, as_one: bool = false) -> ArrayMesh:
	var cache_key: String = "%s::fet=%d:%.2f:%d" % [orig_am.resource_path if not orig_am.resource_path.is_empty() else ("rid:%d" % orig_am.get_rid().get_id()), 1 if is_fetlock_surf else 0, flutter, 1 if as_one else 0]
	if _fur_custom0_mesh_cache.has(cache_key):
		var cached: Variant = _fur_custom0_mesh_cache[cache_key]
		if cached is ArrayMesh and is_instance_valid(cached):
			return cached as ArrayMesh

	var is_dyn_bone: PackedByteArray = PackedByteArray()
	var bind_to_skel: PackedInt32Array = PackedInt32Array()
	var p_hd: Vector3 = Vector3(0.0, 1.22, -0.92)
	var p_ch: Vector3 = Vector3(0.0, 0.92, -0.42)
	var p_pv: Vector3 = Vector3(0.0, 0.90, 0.35)
	if skel != null:
		var bc: int = skel.get_bone_count()
		is_dyn_bone.resize(bc)
		for bi: int in range(bc):
			var bn: String = skel.get_bone_name(bi)
			is_dyn_bone[bi] = 1 if (bn.begins_with("ManeDyn") or bn.begins_with("TailDyn")) else 0
		if skin_res != null and skin_res.get_bind_count() > 0:
			var scnt: int = skin_res.get_bind_count()
			bind_to_skel.resize(scnt)
			for sbi: int in range(scnt):
				var sk_i: int = skin_res.get_bind_bone(sbi)
				if sk_i < 0:
					var bnm: StringName = skin_res.get_bind_name(sbi)
					if bnm != &"":
						sk_i = skel.find_bone(String(bnm))
				bind_to_skel[sbi] = sk_i
		var hi: int = skel.find_bone("Head")
		var ci: int = skel.find_bone("Chest")
		var pi: int = skel.find_bone("Pelvis")
		if hi >= 0:
			p_hd = skel.get_bone_global_rest(hi).origin
		if ci >= 0:
			p_ch = skel.get_bone_global_rest(ci).origin
		if pi >= 0:
			p_pv = skel.get_bone_global_rest(pi).origin
	var fwd_s: float = 1.0 if (p_hd.z - p_pv.z) >= 0.0 else -1.0
	var axis_ab: Vector3 = p_hd - p_ch
	var axis_ab2: float = maxf(0.001, axis_ab.length_squared())

	var dup_m: ArrayMesh = ArrayMesh.new()
	var bs_count: int = orig_am.get_blend_shape_count()
	for bsi: int in range(bs_count):
		dup_m.add_blend_shape(orig_am.get_blend_shape_name(bsi))
	dup_m.blend_shape_mode = orig_am.blend_shape_mode

	for s: int in range(orig_am.get_surface_count()):
		var orig_mat: Material = orig_am.surface_get_material(s)
		var orig_arr: Array = orig_am.surface_get_arrays(s)
		if orig_arr.is_empty():
			continue
		var verts: PackedVector3Array = orig_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var nv: int = verts.size()
		var colors_v: Variant = orig_arr[Mesh.ARRAY_COLOR]
		var colors: PackedColorArray = colors_v as PackedColorArray if colors_v is PackedColorArray else PackedColorArray()
		var uvs_v: Variant = orig_arr[Mesh.ARRAY_TEX_UV]
		var uvs_arr: PackedVector2Array = uvs_v as PackedVector2Array if uvs_v is PackedVector2Array else PackedVector2Array()
		var bones_v: Variant = orig_arr[Mesh.ARRAY_BONES]
		var bones_arr: PackedInt32Array = bones_v as PackedInt32Array if bones_v is PackedInt32Array else PackedInt32Array()
		var weights_v: Variant = orig_arr[Mesh.ARRAY_WEIGHTS]
		var weights_arr: PackedFloat32Array = weights_v as PackedFloat32Array if weights_v is PackedFloat32Array else PackedFloat32Array()
		var weights_per_v: int = (weights_arr.size() / nv) if (nv > 0 and weights_arr.size() >= nv * 4) else 0

		var dyn_w_per_v: PackedFloat32Array = PackedFloat32Array()
		dyn_w_per_v.resize(nv)
		var max_dyn_w: float = 0.0
		if weights_per_v >= 4 and not is_dyn_bone.is_empty():
			var bcnt: int = is_dyn_bone.size()
			var use_b2s: bool = not bind_to_skel.is_empty()
			var b2s_cnt: int = bind_to_skel.size()
			for vi: int in range(nv):
				var base_o: int = vi * weights_per_v
				var dw: float = 0.0
				for k: int in range(weights_per_v):
					var raw_bi: int = bones_arr[base_o + k]
					var bi_v: int = bind_to_skel[raw_bi] if (use_b2s and raw_bi >= 0 and raw_bi < b2s_cnt) else raw_bi
					if bi_v >= 0 and bi_v < bcnt and is_dyn_bone[bi_v] == 1:
						dw += weights_arr[base_o + k]
				dyn_w_per_v[vi] = dw
				max_dyn_w = maxf(max_dyn_w, dw)

		var idxs_v: Variant = orig_arr[Mesh.ARRAY_INDEX]
		var idxs_arr: PackedInt32Array = idxs_v as PackedInt32Array if idxs_v is PackedInt32Array else PackedInt32Array()

		# Weld 3D vertex positions across UV seams & run 2-pass Laplacian smoothing on lock_flex
		# so UV-split vertices receive BIT-IDENTICAL CUSTOM0.y (0.000000 mm UV-seam cracking!)
		var pos_to_weld: Dictionary = {}
		var v_to_weld: PackedInt32Array = PackedInt32Array()
		v_to_weld.resize(nv)
		var weld_pts: PackedVector3Array = PackedVector3Array()
		for vi: int in range(nv):
			var pv: Vector3 = verts[vi]
			var pk: Vector3i = Vector3i(int(roundf(pv.x * 2000.0)), int(roundf(pv.y * 2000.0)), int(roundf(pv.z * 2000.0)))
			if pos_to_weld.has(pk):
				v_to_weld[vi] = int(pos_to_weld[pk])
			else:
				var wid: int = weld_pts.size()
				pos_to_weld[pk] = wid
				v_to_weld[vi] = wid
				weld_pts.append(pv)
		var nw: int = weld_pts.size()
		var w_adj: Array = []
		w_adj.resize(nw)
		for wi_a: int in range(nw):
			w_adj[wi_a] = PackedInt32Array()
		var nt_idx: int = idxs_arr.size() / 3
		for ti: int in range(nt_idx):
			var wa: int = v_to_weld[idxs_arr[ti * 3]]
			var wb: int = v_to_weld[idxs_arr[ti * 3 + 1]]
			var wc: int = v_to_weld[idxs_arr[ti * 3 + 2]]
			if wa != wb and not (w_adj[wa] as PackedInt32Array).has(wb):
				var aa: PackedInt32Array = w_adj[wa]; aa.append(wb); w_adj[wa] = aa
				var ab: PackedInt32Array = w_adj[wb]; ab.append(wa); w_adj[wb] = ab
			if wb != wc and not (w_adj[wb] as PackedInt32Array).has(wc):
				var bb: PackedInt32Array = w_adj[wb]; bb.append(wc); w_adj[wb] = bb
				var bc2: PackedInt32Array = w_adj[wc]; bc2.append(wb); w_adj[wc] = bc2
			if wc != wa and not (w_adj[wc] as PackedInt32Array).has(wa):
				var cc: PackedInt32Array = w_adj[wc]; cc.append(wa); w_adj[wc] = cc
				var ca: PackedInt32Array = w_adj[wa]; ca.append(wc); w_adj[wa] = ca

		# Detect discrete 3D connected topological fur-tier & lock islands over w_adj:
		# The largest connected island is the watertight inner cushion (CUSTOM0.w = 0.0);
		# every overlapping outer sculpted fur-tier shell and tail lock receives a CONSTANT per-island phase (CUSTOM0.x)
		# and outer-clump flag (CUSTOM0.w = 1.0) so adjacent fur tiers flutter, splay, and breathe asynchronously with 0.000 mm seam tearing!
		var w_visited: PackedByteArray = PackedByteArray()
		w_visited.resize(nw)
		var w_island_phi: PackedFloat32Array = PackedFloat32Array()
		w_island_phi.resize(nw)
		var w_is_clump: PackedFloat32Array = PackedFloat32Array()
		w_is_clump.resize(nw)
		var comps_list: Array = []
		var comp_centroids: PackedVector3Array = PackedVector3Array()
		var max_comp_sz: int = 0
		var max_comp_idx: int = -1
		for wi_r: int in range(0 if (is_fetlock_surf or as_one) else nw): # those have no islands
			if w_visited[wi_r] == 1:
				continue
			var comp: PackedInt32Array = PackedInt32Array([wi_r])
			w_visited[wi_r] = 1
			var head_q: int = 0
			var c_sum: Vector3 = Vector3.ZERO
			while head_q < comp.size():
				var u_q: int = comp[head_q]
				head_q += 1
				c_sum += weld_pts[u_q]
				var nbs_q: PackedInt32Array = w_adj[u_q] as PackedInt32Array
				for nb_q: int in nbs_q:
					if w_visited[nb_q] == 0:
						w_visited[nb_q] = 1
						comp.append(nb_q)
			var c_idx_cur: int = comps_list.size()
			comps_list.append(comp)
			comp_centroids.append(c_sum / float(maxi(1, comp.size())))
			if comp.size() > max_comp_sz:
				max_comp_sz = comp.size()
				max_comp_idx = c_idx_cur
		var second_max_sz: int = 0
		for ci_chk: int in range(comps_list.size()):
			if ci_chk != max_comp_idx:
				second_max_sz = maxi(second_max_sz, (comps_list[ci_chk] as PackedInt32Array).size())
		var has_large_base_cushion: bool = (max_comp_sz > maxi(64, second_max_sz * 2))
		if (not is_fetlock_surf) and (not as_one) and comps_list.size() > 1:
			for ci_isl: int in range(comps_list.size()):
				if has_large_base_cushion and ci_isl == max_comp_idx:
					continue
				var comp_i: PackedInt32Array = comps_list[ci_isl] as PackedInt32Array
				if comp_i.size() < 4:
					continue
				var c_avg: Vector3 = comp_centroids[ci_isl]
				var c_phi: float = fposmod(absf(c_avg.x) * 23.4 + c_avg.y * 17.1 + absf(c_avg.z) * 13.7 + (0.65 if c_avg.x < -0.02 else 0.0), TAU)
				for u_c: int in comp_i:
					w_island_phi[u_c] = c_phi
					w_is_clump[u_c] = 1.0

		var w_flex: PackedFloat32Array = PackedFloat32Array()
		var w_pinned: PackedByteArray = PackedByteArray()
		w_flex.resize(nw)
		w_flex.fill(1.0)
		w_pinned.resize(nw)
		for vi: int in range(nv):
			var wid2: int = v_to_weld[vi]
			var p: Vector3 = verts[vi]
			var col_a: float = colors[vi].a if vi < colors.size() and not as_one else 1.0
			var rim_ok: float = _smoothstep_f(0.08, 0.36, col_a) if w_is_clump[wid2] < 0.5 else 1.0
			if is_fetlock_surf:
				# Pinned at pastern skin seam (col_a < 0.08) -> lively tip recoil lag on all modular upward/downward fetlock plumes & cob feathers!
				var uvy_f: float = uvs_arr[vi].y if vi < uvs_arr.size() else 0.80
				var tip_f: float = _smoothstep_f(0.69, 0.94, uvy_f) if uvy_f >= 0.66 else _smoothstep_f(0.20, 0.90, uvy_f)
				var lf_fet: float = clampf(tip_f * rim_ok * 0.95, 0.0, 1.0)
				if col_a < 0.08 or lf_fet < 0.02:
					w_pinned[wid2] = 1
					w_flex[wid2] = 0.0
				else:
					w_flex[wid2] = minf(w_flex[wid2], lf_fet)
				continue
			var is_tail_v: bool = ((p.z - p_pv.z) * (-fwd_s)) > 0.35
			var lf: float = 0.0
			if w_is_clump[wid2] > 0.5 and not is_tail_v:
				lf = clampf(_smoothstep_f(0.015, 0.48, dyn_w_per_v[vi]), 0.0, 1.0) if max_dyn_w > 0.05 else 0.5
			elif is_tail_v and as_one:
				pass # its tuft swings on its springs alone
			elif is_tail_v:
				var hw_vt: float = clampf(((p - p_pv).length() - 0.50) / 0.52, 0.0, 1.0)
				lf = clampf(_smoothstep_f(0.02, 0.38, dyn_w_per_v[vi]) * rim_ok, 0.0, 1.0) if max_dyn_w > 0.05 else (hw_vt * rim_ok)
			else:
				var t_ax: float = clampf((p - p_ch).dot(axis_ab) / axis_ab2, 0.0, 1.0)
				var d_ax: float = p.distance_to(p_ch + axis_ab * t_ax)
				if max_dyn_w > 0.05:
					var dw_norm: float = _smoothstep_f(0.015, 0.24, dyn_w_per_v[vi])
					var rad_boost: float = 0.86 + 0.14 * _smoothstep_f(0.16, 0.32, d_ax)
					lf = clampf(dw_norm * rad_boost * rim_ok, 0.0, 1.0)
				else:
					lf = clampf(_smoothstep_f(0.18, 0.34, d_ax) * rim_ok, 0.0, 1.0)
			if col_a < 0.08 or (max_dyn_w > 0.05 and dyn_w_per_v[vi] < 0.015):
				w_pinned[wid2] = 1
				w_flex[wid2] = 0.0
			else:
				w_flex[wid2] = minf(w_flex[wid2], lf)

		for _it_sm: int in range(2):
			var nxt_f: PackedFloat32Array = w_flex.duplicate()
			for wi_s: int in range(nw):
				if w_pinned[wi_s] == 1:
					nxt_f[wi_s] = 0.0
					continue
				var nbs_w: PackedInt32Array = w_adj[wi_s] as PackedInt32Array
				if nbs_w.is_empty():
					continue
				var s_acc: float = 0.0
				for nb_i: int in nbs_w:
					s_acc += w_flex[nb_i]
				nxt_f[wi_s] = 0.50 * w_flex[wi_s] + 0.50 * (s_acc / float(nbs_w.size()))
			w_flex = nxt_f

		var custom0: PackedFloat32Array = PackedFloat32Array()
		custom0.resize(nv * 4)
		for vi: int in range(nv):
			var p: Vector3 = verts[vi]
			var wid_f: int = v_to_weld[vi]
			var hw_v: float = clampf((p_hd.y + 0.24 - p.y) * 0.72 + ((p.z - p_hd.z) * (-fwd_s)) * 0.55, 0.0, 1.0)
			custom0[vi * 4] = w_island_phi[wid_f]
			custom0[vi * 4 + 1] = w_flex[wid_f] * flutter
			custom0[vi * 4 + 2] = hw_v
			custom0[vi * 4 + 3] = w_is_clump[wid_f]

		var new_arr: Array = orig_arr.duplicate()
		new_arr[Mesh.ARRAY_CUSTOM0] = custom0

		var surf_dict: Dictionary = RenderingServer.mesh_get_surface(orig_am.get_rid(), s)
		var vcount: int = int(surf_dict.get("vertex_count", nv))
		var use_16bit: bool = (vcount < 65536)
		var lods_out: Dictionary = {}
		var lods_var: Variant = surf_dict.get("lods", [])
		if lods_var is Array:
			for ld_v: Variant in (lods_var as Array):
				if ld_v is Dictionary:
					var ld: Dictionary = ld_v as Dictionary
					var edge_len: float = float(ld.get("edge_length", 0.0))
					var idx_bytes: PackedByteArray = ld.get("index_data", PackedByteArray()) as PackedByteArray
					if not idx_bytes.is_empty():
						var lod_idx: PackedInt32Array = PackedInt32Array()
						if use_16bit:
							var u16_cnt: int = idx_bytes.size() / 2
							lod_idx.resize(u16_cnt)
							for li: int in range(u16_cnt):
								lod_idx[li] = idx_bytes.decode_u16(li * 2)
						else:
							lod_idx = idx_bytes.to_int32_array()
						if edge_len <= 0.0 or lods_out.has(edge_len):
							edge_len = maxf(0.001, edge_len) + 0.001 * float(lods_out.size() + 1)
						lods_out[edge_len] = lod_idx

		var bs_arrs: Array[Array] = []
		if bs_count > 0:
			bs_arrs = orig_am.surface_get_blend_shape_arrays(s)
		var fmt_flags: int = orig_am.surface_get_format(s)
		fmt_flags = (fmt_flags & ~(7 << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		dup_m.add_surface_from_arrays(orig_am.surface_get_primitive_type(s), new_arr, bs_arrs, lods_out, fmt_flags)
		dup_m.surface_set_name(s, orig_am.surface_get_name(s))
		if orig_mat != null:
			dup_m.surface_set_material(s, orig_mat)

	_fur_custom0_mesh_cache[cache_key] = dup_m
	return dup_m


func _setup_mount_spring_guards() -> void:
	_mount_spring_guards.clear()
	if _spring_sim == null or _skeleton == null:
		return
	var guard_specs: Array[Dictionary] = [
		{"name": "Head", "a_bone": "Head", "b_bone": "Head", "a_off": Vector3(0.0, 0.0, 0.06), "b_off": Vector3(0.0, 0.0, -0.06), "r": 0.105},
		{"name": "NeckCrest", "a_bone": "Neck_01", "b_bone": "Neck_03", "a_off": Vector3.ZERO, "b_off": Vector3.ZERO, "r": 0.088},
		{"name": "Chest", "a_bone": "Spine_03", "b_bone": "Neck_01", "a_off": Vector3(0.0, -0.06, 0.0), "b_off": Vector3(0.0, -0.04, 0.0), "r": 0.215},
		{"name": "Barrel", "a_bone": "Pelvis", "b_bone": "Spine_03", "a_off": Vector3(0.0, -0.02, 0.0), "b_off": Vector3(0.0, -0.02, 0.0), "r": 0.245},
		{"name": "Buttock_L", "a_bone": "Pelvis", "b_bone": "Pelvis", "a_off": Vector3(-0.11, -0.04, -0.06), "b_off": Vector3(-0.11, -0.14, -0.10), "r": 0.135},
		{"name": "Buttock_R", "a_bone": "Pelvis", "b_bone": "Pelvis", "a_off": Vector3(0.11, -0.04, -0.06), "b_off": Vector3(0.11, -0.14, -0.10), "r": 0.135},
		{"name": "SaddleTree", "a_bone": "Spine_02", "b_bone": "Spine_03", "a_off": Vector3(0.0, 0.14, 0.0), "b_off": Vector3(0.0, 0.14, 0.0), "r": 0.175},
	]
	for spec: Dictionary in guard_specs:
		var cap: SpringBoneCollisionCapsule3D = SpringBoneCollisionCapsule3D.new()
		cap.name = "Guard_" + String(spec["name"])
		cap.radius = float(spec["r"])
		_spring_sim.add_child(cap)
		var a_idx: int = _find_bone_fallback(String(spec["a_bone"]))
		var b_idx: int = _find_bone_fallback(String(spec["b_bone"]))
		_mount_spring_guards.append({
			"node": cap,
			"a_idx": a_idx,
			"b_idx": b_idx,
			"a_off": spec["a_off"] as Vector3,
			"b_off": spec["b_off"] as Vector3,
			"r": float(spec["r"]),
		})
	_sync_mount_spring_guards()


func _find_bone_fallback(bone_name: String) -> int:
	if _skeleton == null:
		return -1
	var idx: int = _skeleton.find_bone(bone_name)
	if idx >= 0:
		return idx
	if bone_name == "Neck_03":
		idx = _skeleton.find_bone("Neck_02")
		if idx >= 0:
			return idx
		return _skeleton.find_bone("Head")
	if bone_name == "Spine_03":
		idx = _skeleton.find_bone("Spine_02")
		if idx >= 0:
			return idx
		return _skeleton.find_bone("Spine_01")
	return _skeleton.find_bone("Pelvis")


func _sync_mount_spring_guards() -> void:
	if _skeleton == null or _mount_spring_guards.is_empty() or not _skeleton.is_inside_tree():
		return
	var skel_xf: Transform3D = _skeleton.global_transform
	for g: Dictionary in _mount_spring_guards:
		var cap: SpringBoneCollisionCapsule3D = g["node"] as SpringBoneCollisionCapsule3D
		if cap == null or not is_instance_valid(cap) or not cap.is_inside_tree():
			continue
		var ai: int = int(g["a_idx"])
		var bi: int = int(g["b_idx"])
		if ai < 0 or bi < 0:
			continue
		var a_ws: Vector3 = skel_xf * (_skeleton.get_bone_global_pose(ai).origin + (g["a_off"] as Vector3))
		var b_ws: Vector3 = skel_xf * (_skeleton.get_bone_global_pose(bi).origin + (g["b_off"] as Vector3))
		_position_mount_capsule_guard(cap, a_ws, b_ws, float(g["r"]))


static func _position_mount_capsule_guard(cap: SpringBoneCollisionCapsule3D, a_ws: Vector3, b_ws: Vector3, r_ws: float) -> void:
	if cap == null or not is_instance_valid(cap) or not cap.is_inside_tree():
		return
	var mid: Vector3 = (a_ws + b_ws) * 0.5
	var axis: Vector3 = b_ws - a_ws
	var seg_len: float = axis.length()
	cap.radius = maxf(0.02, r_ws)
	cap.height = maxf(cap.radius * 2.0 + 0.01, seg_len + cap.radius * 2.0)
	var up_dir: Vector3 = (axis / seg_len) if seg_len > 0.001 else Vector3.UP
	var ref_v: Vector3 = Vector3.RIGHT if absf(up_dir.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var x_axis: Vector3 = ref_v.cross(up_dir).normalized()
	var z_axis: Vector3 = x_axis.cross(up_dir).normalized()
	cap.global_transform = Transform3D(Basis(x_axis, up_dir, z_axis), mid)


func _configure_animations() -> void:
	if _anim_player == null:
		return
	for lib_name: StringName in _anim_player.get_animation_library_list():
		var lib: AnimationLibrary = _anim_player.get_animation_library(lib_name)
		if lib == null:
			continue
		for anim_name: StringName in lib.get_animation_list():
			var anim: Animation = lib.get_animation(anim_name)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR


func _resolve_animation_name(target: String) -> StringName:
	if _anim_player == null:
		return &""
	if _anim_player.has_animation(target):
		return StringName(target)
	var target_l: String = target.to_lower()
	for anim_name: StringName in _anim_player.get_animation_list():
		var s: String = String(anim_name).to_lower()
		if s == target_l or s.ends_with("/" + target_l) or s.contains(target_l):
			return anim_name
	return &""


const TROUSER_HEMS: Dictionary = {"bottom_04b": 0.450, "bottom_08a": 0.110, "bottom_12b": 0.086} # metres above the sole
const BOOT_TOPS: Dictionary = {"shoe_01a": 0.458, "shoe_01b": 0.461, "shoe_02a": 0.599, "shoe_02b": 0.380, "shoe_04a": 0.220, "shoe_04b": 0.252, "shoe_05b": 0.585, "shoe_06b": 0.179}


## Skin that is drawn in or left out under her clothes, so that the deep bends of the seat don't push it through them: torso,
## hips and arms, and what the clothes hide anyway (`own`). Everything below the knee only goes when trousers and boots
## close over it; in shoes, stockings or under a skirt her legs are to be seen.
static func _seated_skin_zones(prof: PrincessProfile, own: int) -> int:
	var zones: int = own | 30
	var hem: float = float(TROUSER_HEMS.get(String(prof.get_equipped_item("BOTTOM")).left(10), INF))
	var boots: StringName = prof.get_equipped_item("SHOES")
	var sheer: bool = prof.resolve_effective_fabric(boots, null) == int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE)
	if own & 32 != 0 and not sheer and hem < float(BOOT_TOPS.get(String(boots).left(8), 0.0)):
		zones |= 64
	return zones


func _draw_in_seated_skin(prof: PrincessProfile) -> void:
	_rider_own_zones = -1
	if prof == null or prof.get_equipped_item("BOTTOM").is_empty() or prof.get_equipped_item("SHOES").is_empty() or _rider_char._body_mats.is_empty():
		return
	var worn: ShaderMaterial = _rider_char._body_mats[0]
	_rider_own_zones = int(worn.get_shader_parameter("hidden_body_zones")) | int(worn.get_shader_parameter("body_shrink_zones"))
	_rider_char.set_hidden_body_zones(_seated_skin_zones(prof, _rider_own_zones))


func _spawn_rider(prof: PrincessProfile) -> void:
	_despawn_rider()
	_owns_rider_instance = true
	if not ResourceLoader.exists(PRINCESS_CHAR_SCENE_PATH):
		return
	var packed: PackedScene = ResourceLoader.load(PRINCESS_CHAR_SCENE_PATH) as PackedScene
	if packed == null:
		return

	var parent_anchor: Node3D = _saddle_anchor if _saddle_anchor != null else _rig_root
	_rider_mount_root = Node3D.new()
	_rider_mount_root.name = "MountedRiderRoot"
	parent_anchor.add_child(_rider_mount_root)

	# Align Princess forward (-Z) to Mount's forward direction
	var mount_fwd_sign: float = _detect_mount_forward_sign()
	if mount_fwd_sign > 0.0:
		_rider_mount_root.rotation.y = PI
	else:
		_rider_mount_root.rotation.y = 0.0

	_rider_char = packed.instantiate() as PrincessCharacter
	if _rider_char == null:
		return
	_rider_char.name = "MountedPrincess"
	_rider_char.idle_motion_enabled = false
	_rider_mount_root.add_child(_rider_char)
	_rider_char.ensure_initialized()
	var r_skel_spawn: Skeleton3D = _rider_char.appearance.get_skeleton() if _rider_char.appearance != null else null
	if r_skel_spawn != null:
		for ch_idx: int in range(r_skel_spawn.get_child_count()):
			var cn: Node = r_skel_spawn.get_child(ch_idx)
			if cn is PrincessFootLocomotionModifier3D:
				(cn as PrincessFootLocomotionModifier3D).active = false
				(cn as PrincessFootLocomotionModifier3D).influence = 0.0
	_rider_char.apply_profile(prof)
	_rider_char.reset_cloth_physics()
	_draw_in_seated_skin(prof)
	_rider_char.apply_atmosphere_params(
		_atmo_rim_intensity,
		_atmo_rim_color,
		_atmo_shadow_depth,
		_atmo_shadow_color,
		_atmo_dapple_intensity,
		_atmo_dapple_offset,
		_atmo_theatrical_twilight,
		_atmo_hemi_sky,
		_atmo_hemi_ground
	)
	_rider_char.set_sun_direction(_last_light_forward_ws)
	_update_rider_seat_offset()
	_attach_rider_ik()
	_sync_rider_collision_envelope()
	_update_catenary_reins()


func _update_rider_seat_offset() -> void:
	if _rider_char == null or _rider_char.appearance == null:
		return
	var r_skel: Skeleton3D = _rider_char.appearance.get_skeleton()
	var rig_root: Node3D = _rider_char.get_rig_root()
	if r_skel == null or rig_root == null:
		return
	var hips_idx: int = r_skel.find_bone("Hips")
	if hips_idx >= 0:
		var scale_y: float = rig_root.scale.y
		var hips_y: float = r_skel.get_bone_global_rest(hips_idx).origin.y * scale_y
		# Seat pelvis flush IN the leather saddle seat bowl (sad_lift_z + seat_y_off ~= 0.130..0.145 m <= 0.155 m G28d!)
		# Rise into authentic equestrian two-point racing half-seat (+0.075 m) during gallop / signature!
		var mid_s: String = String(_mount_data.id) if _mount_data != null else ""
		var seat_y_off: float = 0.065
		var seat_z_off: float = -0.072
		if mid_s == "mount_wyvern" or mid_s == "mount_dragon":
			seat_y_off = 0.094
			seat_z_off = 0.010
		elif mid_s == "mount_lion":
			seat_y_off = 0.094
			seat_z_off = 0.010
		elif mid_s == "mount_griffin":
			seat_y_off = 0.094
			seat_z_off = 0.010
		elif mid_s == "mount_pegasus":
			seat_y_off = 0.094
			seat_z_off = 0.010
		elif mid_s == "mount_alicorn":
			seat_y_off = 0.094
			seat_z_off = 0.010
		elif mid_s == "mount_pony":  # the ground mounts: in the hollow of the seat, whose lowest point lies just in front of the anchor
			seat_y_off = 0.088
			seat_z_off = 0.030
		elif mid_s == "mount_horse":
			seat_y_off = 0.094
			seat_z_off = 0.010
		elif mid_s == "mount_unicorn":
			seat_y_off = 0.094
			seat_z_off = 0.010
		elif mid_s == "mount_kirin":
			seat_y_off = 0.098
			seat_z_off = 0.008
		var is_winged_mount: bool = _mount_data != null and _mount_data.has_wings
		if _gait_mode == GaitMode.MOVE_FAST:
			seat_y_off += 0.0 if mid_s in SHEET_MOUNTS else 0.030
		elif _gait_mode == GaitMode.SIGNATURE:
			if is_winged_mount:
				seat_y_off += 0.025
		if _rider_seated_mod != null and is_instance_valid(_rider_seated_mod):
			_rider_seated_mod.forward_lean_deg = 10.0 if (mid_s == "mount_wyvern" or mid_s == "mount_dragon") else (8.0 if is_winged_mount else 7.0)
		_rider_char.position = Vector3(0.0, -hips_y + seat_y_off * scale_y, seat_z_off)


func _attach_rider_ik() -> void:
	if _rider_char == null or _rider_char.appearance == null:
		return
	var r_skel: Skeleton3D = _rider_char.appearance.get_skeleton()
	if r_skel == null:
		return

	_rider_seated_mod = RiderSeatedModifier3D.new()
	_rider_seated_mod.name = "RiderSeatedModifier3D"

	# Adapt thigh straddle splay & knee poles dynamically to each species' actual Stirrup_L-to-Stirrup_R barrel width
	var stirrup_span: float = 0.68
	if _stirrup_l != null and _stirrup_r != null:
		if _stirrup_l.is_inside_tree() and _stirrup_r.is_inside_tree():
			stirrup_span = _stirrup_l.global_position.distance_to(_stirrup_r.global_position)
		else:
			stirrup_span = _stirrup_l.position.distance_to(_stirrup_r.position)
	var mid_s: String = String(_mount_data.id) if _mount_data != null else ""
	var adaptive_splay: float = clampf(lerpf(42.0, 54.0, (stirrup_span - 0.42) / 0.42), 42.0, 54.0)
	if mid_s == "mount_wyvern":
		_rider_seated_mod.thigh_splay_deg = 36.0
		_rider_seated_mod.thigh_pitch_deg = 32.0
		_rider_seated_mod.knee_bend_deg = -54.0
		_rider_seated_mod.knee_counter_roll = 0.55
		_rider_seated_mod.forward_lean_deg = 10.0
	elif mid_s == "mount_dragon":
		_rider_seated_mod.thigh_splay_deg = 36.0
		_rider_seated_mod.thigh_pitch_deg = 32.0
		_rider_seated_mod.knee_bend_deg = -54.0
		_rider_seated_mod.knee_counter_roll = 0.55
		_rider_seated_mod.forward_lean_deg = 10.0
	elif mid_s == "mount_alicorn":
		_rider_seated_mod.thigh_splay_deg = 36.0
		_rider_seated_mod.thigh_pitch_deg = 32.0
		_rider_seated_mod.knee_bend_deg = -54.0
		_rider_seated_mod.knee_counter_roll = 0.55
		_rider_seated_mod.forward_lean_deg = 8.0
	elif mid_s == "mount_griffin":
		_rider_seated_mod.thigh_splay_deg = 36.0
		_rider_seated_mod.thigh_pitch_deg = 32.0
		_rider_seated_mod.knee_bend_deg = -54.0
		_rider_seated_mod.knee_counter_roll = 0.55
		_rider_seated_mod.forward_lean_deg = 8.0
	elif mid_s == "mount_pegasus":
		_rider_seated_mod.thigh_splay_deg = 36.0
		_rider_seated_mod.thigh_pitch_deg = 32.0
		_rider_seated_mod.knee_bend_deg = -54.0
		_rider_seated_mod.knee_counter_roll = 0.55
		_rider_seated_mod.forward_lean_deg = 8.0
	elif mid_s == "mount_lion":
		_rider_seated_mod.thigh_splay_deg = 42.0
		_rider_seated_mod.thigh_pitch_deg = 44.0
		_rider_seated_mod.knee_bend_deg = -64.0
		_rider_seated_mod.knee_counter_roll = 0.36
		_rider_seated_mod.forward_lean_deg = 7.0
	elif mid_s == "mount_pony":
		_rider_seated_mod.thigh_splay_deg = 43.0
		_rider_seated_mod.thigh_pitch_deg = 39.0
		_rider_seated_mod.knee_bend_deg = -63.0
		_rider_seated_mod.knee_counter_roll = 0.44
		_rider_seated_mod.forward_lean_deg = 7.0
	elif mid_s == "mount_kirin":
		_rider_seated_mod.thigh_splay_deg = 42.0
		_rider_seated_mod.thigh_pitch_deg = 44.0
		_rider_seated_mod.knee_bend_deg = -64.0
		_rider_seated_mod.knee_counter_roll = 0.36
		_rider_seated_mod.forward_lean_deg = 7.0
	else:
		_rider_seated_mod.thigh_splay_deg = adaptive_splay
		_rider_seated_mod.thigh_pitch_deg = 50.0
		_rider_seated_mod.knee_bend_deg = -74.0
		_rider_seated_mod.knee_counter_roll = 0.30
		_rider_seated_mod.forward_lean_deg = 7.0
	r_skel.add_child(_rider_seated_mod)

	# Facing -Z in _rider_mount_root space: Left = -X, Right = +X, Forward = -Z, Back = +Z
	# Aim knee poles forward-and-downward along the saddle knee-rolls on Ground equines so thighs drape naturally around the barrel (never 160-deg horizontal split!)
	var is_ground_equine: bool = mid_s in SHEET_MOUNTS
	var knee_pole_x: float = maxf(0.50, stirrup_span * 0.94) if is_ground_equine else maxf(0.76, stirrup_span * 1.28)
	var knee_pole_y: float = -0.20 if is_ground_equine else -0.06
	var knee_pole_z: float = -0.36 if is_ground_equine else -0.24
	if mid_s in ["mount_horse", "mount_unicorn", "mount_kirin", "mount_lion"]:  # the thigh points forward along the flap; min_knee_lateral_m sets how far out it lies
		knee_pole_x = 0.40
		knee_pole_z = -0.60
	if mid_s in WINGED_REINS:  # as on the horse, whose saddle they share
		knee_pole_x = 0.40
		knee_pole_y = -0.20
		knee_pole_z = -0.60
		_rider_seated_mod.feet_stay_on_tread = true
		_rider_seated_mod.heel_scale = 0.55
	if is_ground_equine:
		_rider_seated_mod.feet_stay_on_tread = true
		_rider_seated_mod.heel_scale = 0.55
		_rider_seated_mod.gallop_lift_m = 0.050
		_rider_seated_mod.gallop_lift_max_m = 0.070
		_rider_seated_mod.gallop_swing_m = 0.025
		_rider_seated_mod.gallop_absorb = 0.60
		_rider_seated_mod.gallop_forward_m = -0.020
		_rider_seated_mod.gallop_lean_deg = 32.0
		_rider_seated_mod.gallop_fold_deg_per_m = 0.0
		_rider_seated_mod.gallop_rock = 0.0
		_rider_seated_mod.steady_trunk = true
		_rider_seated_mod.rising_trot = true
		_rider_seated_mod.trot_absorb = 1.33
		_rider_seated_mod.trot_fold_deg = 3.5
		_rider_seated_mod.rear_fold_deg = 6.0
		_rider_seated_mod.rear_forward_m = 0.050
		_rider_seated_mod.rise_scale = 0.60
		_rider_seated_mod.jump_forward_m = -0.060
		_rider_seated_mod.jump_fold_deg = 30.0
	var min_knee_x_species: float = 0.340
	if mid_s in ["mount_horse", "mount_pegasus", "mount_alicorn", "mount_griffin", "mount_dragon"]:
		min_knee_x_species = 0.348
	elif mid_s == "mount_unicorn":
		min_knee_x_species = 0.342
	elif mid_s == "mount_kirin":
		min_knee_x_species = 0.322
	elif mid_s == "mount_pony":
		min_knee_x_species = 0.308
	elif mid_s == "mount_wyvern":
		min_knee_x_species = 0.322
	elif mid_s == "mount_lion":
		min_knee_x_species = 0.338
	_rider_seated_mod.min_knee_lateral_m = min_knee_x_species
	var knee_pole_l: Marker3D = Marker3D.new()
	knee_pole_l.name = "KneePole_L"
	knee_pole_l.position = Vector3(-knee_pole_x, knee_pole_y, knee_pole_z)
	_rider_mount_root.add_child(knee_pole_l)

	var knee_pole_r: Marker3D = Marker3D.new()
	knee_pole_r.name = "KneePole_R"
	knee_pole_r.position = Vector3(knee_pole_x, knee_pole_y, knee_pole_z)
	_rider_mount_root.add_child(knee_pole_r)

	var elbow_pole_l: Marker3D = Marker3D.new()
	elbow_pole_l.name = "ElbowPole_L"
	elbow_pole_l.position = Vector3(-0.34, 0.16, 0.28)
	_rider_mount_root.add_child(elbow_pole_l)

	var elbow_pole_r: Marker3D = Marker3D.new()
	elbow_pole_r.name = "ElbowPole_R"
	elbow_pole_r.position = Vector3(0.34, 0.16, 0.28)
	_rider_mount_root.add_child(elbow_pole_r)

	# Natural lowered waist/pommel equestrian rein-grip targets
	_rein_grip_l = Marker3D.new()
	_rein_grip_l.name = "ReinGrip_L"
	_rein_grip_l.position = Vector3(-0.17, 0.16, -0.30)
	_rider_mount_root.add_child(_rein_grip_l)

	_rein_grip_r = Marker3D.new()
	_rein_grip_r.name = "ReinGrip_R"
	_rein_grip_r.position = Vector3(0.17, 0.16, -0.30)
	_rider_mount_root.add_child(_rein_grip_r)
	_update_rider_rein_grips()

	# Wire analytical 2-bone leg-to-stirrup & arm-to-rein IK targets directly into RiderSeatedModifier3D
	var rig_scale_ik: float = _rider_char.get_rig_root().scale.y if (_rider_char != null and _rider_char.get_rig_root() != null) else 1.0
	_rider_seated_mod.rig_scale = rig_scale_ik
	if mid_s in ["mount_pegasus", "mount_alicorn", "mount_griffin", "mount_wyvern", "mount_dragon"]:
		_rider_seated_mod.foot_lateral_bias = -0.003
		_rider_seated_mod.ball_forward_bias = 0.035
		_rider_seated_mod.tread_up_extra = -0.015
	elif mid_s == "mount_kirin":
		_rider_seated_mod.foot_lateral_bias = -0.002
		_rider_seated_mod.ball_forward_bias = 0.036
		_rider_seated_mod.tread_up_extra = -0.015
	elif mid_s == "mount_pony":
		_rider_seated_mod.foot_lateral_bias = -0.003
		_rider_seated_mod.ball_forward_bias = 0.024
		_rider_seated_mod.tread_up_extra = -0.006
	elif mid_s in ["mount_horse", "mount_unicorn", "mount_lion"]:
		_rider_seated_mod.foot_lateral_bias = -0.003
		_rider_seated_mod.ball_forward_bias = 0.035
		_rider_seated_mod.tread_up_extra = -0.015
	else:
		_rider_seated_mod.foot_lateral_bias = -0.006
	_rider_seated_mod.stirrup_l_node = _stirrup_l
	_rider_seated_mod.stirrup_r_node = _stirrup_r
	_rider_seated_mod.rein_grip_l_node = _rein_grip_l
	_rider_seated_mod.rein_grip_r_node = _rein_grip_r
	_rider_seated_mod.knee_pole_l_node = knee_pole_l
	_rider_seated_mod.knee_pole_r_node = knee_pole_r
	_rider_seated_mod.elbow_pole_l_node = elbow_pole_l
	_rider_seated_mod.elbow_pole_r_node = elbow_pole_r

	# Phase C2 (Alt M2): Ensure PrincessAnimationController evaluates AFTER RiderSeatedModifier3D,
	# and cloth & hair SkeletonModifier3D nodes evaluate AFTER both!
	var r_ac: PrincessAnimationController = _rider_char.ensure_animation_controller()
	if r_ac != null and is_instance_valid(r_ac) and r_ac.get_parent() == r_skel:
		r_ac.is_mounted_mode = true
		r_skel.move_child(r_ac, r_skel.get_child_count() - 1)
	if _rider_char.aero != null and is_instance_valid(_rider_char.aero):
		_rider_char.aero.suppress_rig_jump_y = true
	var lcm: LayeredClothPhysicsModifier3D = _rider_char.get_layered_cloth_modifier()
	if lcm != null and is_instance_valid(lcm) and lcm.get_parent() == r_skel:
		r_skel.move_child(lcm, r_skel.get_child_count() - 1)
	var csim: SpringBoneSimulator3D = _rider_char.get_cloth_cage_simulator()
	if csim != null and is_instance_valid(csim) and csim.get_parent() == r_skel:
		r_skel.move_child(csim, r_skel.get_child_count() - 1)
	var post_ik_mods: Array[Node] = []
	for ch_idx: int in range(r_skel.get_child_count()):
		var ch_n: Node = r_skel.get_child(ch_idx)
		if (ch_n is AnimeHairPhysicsModifier3D) or (ch_n is SpringBoneSimulator3D and ch_n != csim):
			post_ik_mods.append(ch_n)
	for mod_n: Node in post_ik_mods:
		r_skel.move_child(mod_n, r_skel.get_child_count() - 1)

	# Bind catenary rein updates strictly to post-IK skeleton_updated so pre-IK A-pose resets never create ghost-hand rein spikes
	_rider_ik_solved_once = false
	if not r_skel.skeleton_updated.is_connected(_on_rider_skeleton_updated):
		r_skel.skeleton_updated.connect(_on_rider_skeleton_updated)


func _on_rider_skeleton_updated() -> void:
	_rider_ik_solved_once = true
	if is_rider_visible(): # otherwise see _process() and _on_mount_skeleton_updated()
		_update_catenary_reins(get_process_delta_time() if is_processing() and can_process() else INF)


## With sword or lance in the right hand the left one holds both reins, and for the bow
## she lets them drop on the saddle. Without `sec` at once.
func _step_rein_hold(sec: float = INF) -> void:
	var want: Vector2 = Vector2.ZERO
	if _resting_reins != null and _rider_char != null and is_instance_valid(_rider_char):
		var ac: PrincessAnimationController = _rider_char.get_animation_controller()
		if ac != null and ac.is_mounted_both_hands_busy():
			want.y = 1.0
		elif _rider_char.get_equipped_training_weapon_id() in [&"wooden_sword", &"wooden_lance"] or (ac != null and ac.is_mounted_right_hand_busy()):
			want.x = 1.0
	_rein_hold = Vector2(move_toward(_rein_hold.x, want.x, 5.0 * sec), move_toward(_rein_hold.y, want.y, 5.0 * sec))


func _update_rider_rein_grips() -> void:
	if _rider_mount_root == null or not _rider_mount_root.is_inside_tree():
		return
	var rig_scale: float = _rider_char.get_rig_root().scale.y if (_rider_char != null and _rider_char.get_rig_root() != null) else 1.0
	if _rider_seated_mod != null and is_instance_valid(_rider_seated_mod):
		_rider_seated_mod.rig_scale = rig_scale
	var mid_rg: String = String(_mount_data.id) if _mount_data != null else ""
	var in_sig_clip: bool = (_gait_mode == GaitMode.SIGNATURE) or (_anim_player != null and is_instance_valid(_anim_player) and _anim_player.current_animation == "anim_signature")
	var rear_env: float = 0.0
	var pel_lift: float = 0.0
	if _rider_seated_mod != null and is_instance_valid(_rider_seated_mod):
		if in_sig_clip and mid_rg in SHEET_MOUNTS:
			rear_env = clampf(_rider_seated_mod.equestrian_barrel_pitch_rad / deg_to_rad(40.0), 0.0, 1.0)
		pel_lift = _rider_seated_mod._smooth_pelvis_lift
	var is_compact_pony: bool = (mid_rg == "mount_pony")
	var rest_grip_l: Vector3 = Vector3(-0.16, 0.20, -0.22) if is_compact_pony else Vector3(-0.17, 0.17, -0.27)
	var rest_grip_r: Vector3 = Vector3(0.16, 0.20, -0.22) if is_compact_pony else Vector3(0.17, 0.17, -0.27)
	var ahead: Vector3 = Vector3(0.20, 0.12, -0.40)
	if mid_rg == "mount_lion": # clear of his mane, which reaches back to the pommel
		rest_grip_r = Vector3(0.19, 0.20, -0.15)
		rest_grip_l = rest_grip_r * Vector3(-1.0, 1.0, 1.0)
		ahead = Vector3(0.20, 0.19, -0.19)
	# While the mount rears or leaps, her hands go forward along the crest and leave the reins long.
	var base_l: Vector3 = rest_grip_l.lerp(ahead * Vector3(-1.0, 1.0, 1.0), rear_env) * rig_scale + Vector3(0.0, pel_lift * 0.88, -pel_lift * 0.25)
	var base_r: Vector3 = rest_grip_r.lerp(ahead, rear_env) * rig_scale + Vector3(0.0, pel_lift * 0.88, -pel_lift * 0.25)
	var one: float = smoothstep(0.0, 1.0, _rein_hold.x) * (1.0 - rear_env)
	if one > 0.0:
		base_l = base_l.lerp((ONE_HAND_GRIP[mid_rg] as Vector3) * rig_scale + Vector3(0.0, pel_lift * 0.88, -pel_lift * 0.25), one)
	var inv_root: Transform3D = _rider_mount_root.global_transform.affine_inverse()
	var bit_pull_w: float = (0.15 if is_compact_pony else 0.22) * (1.0 - 0.72 * rear_env)
	if _rein_grip_l != null and is_instance_valid(_rein_grip_l):
		if _rein_bit_l != null and _rein_bit_l.is_inside_tree():
			var bit_l_local: Vector3 = inv_root * _rein_bit_l.global_position
			if one > 0.0 and _rein_bit_r != null and _rein_bit_r.is_inside_tree(): # both reins pull at it
				bit_l_local = bit_l_local.lerp(inv_root * _rein_bit_r.global_position, 0.5 * one)
			var dir_l: Vector3 = (bit_l_local - base_l)
			var offset_l: Vector3 = dir_l.limit_length(0.12) * bit_pull_w
			_rein_grip_l.position = base_l + offset_l
		else:
			_rein_grip_l.position = base_l
	if _rein_grip_r != null and is_instance_valid(_rein_grip_r):
		if _rein_bit_r != null and _rein_bit_r.is_inside_tree():
			var bit_r_local: Vector3 = inv_root * _rein_bit_r.global_position
			var dir_r: Vector3 = (bit_r_local - base_r)
			var offset_r: Vector3 = dir_r.limit_length(0.12) * bit_pull_w
			_rein_grip_r.position = base_r + offset_r
		else:
			_rein_grip_r.position = base_r


func _despawn_rider() -> void:
	if not _owns_rider_instance and _rider_char != null and is_instance_valid(_rider_char):
		var orphan: PrincessCharacter = detach_live_rider(null, false)
		if orphan != null and is_instance_valid(orphan) and orphan.get_parent() == null:
			orphan.set_live_reparenting(false)
			orphan.queue_free()
		return
	if _rider_char != null and is_instance_valid(_rider_char):
		if _rider_char.aero != null and is_instance_valid(_rider_char.aero):
			_rider_char.aero.suppress_rig_jump_y = false
		if _rider_char.appearance != null:
			var r_skel: Skeleton3D = _rider_char.appearance.get_skeleton()
			if r_skel != null and r_skel.skeleton_updated.is_connected(_on_rider_skeleton_updated):
				r_skel.skeleton_updated.disconnect(_on_rider_skeleton_updated)
		_rider_char.set_mounted_collision_envelope(false, PackedVector3Array(), PackedVector3Array(), PackedFloat32Array())
	_rider_ik_solved_once = false
	_rein_hold = Vector2.ZERO
	_rein_fists.fill(Vector3.ZERO)
	_rider_seated_mod = null
	_rider_char = null
	_rein_grip_l = null
	_rein_grip_r = null
	if _rider_mount_root != null and is_instance_valid(_rider_mount_root):
		if _rider_mount_root.get_parent() != null:
			_rider_mount_root.get_parent().remove_child(_rider_mount_root)
		_rider_mount_root.queue_free()
	_rider_mount_root = null
	_update_catenary_reins()


## How far the back of the saddle rises above the seat, so that skirts and coats lie over it.
func _measure_cantle() -> float:
	var top: float = 0.035
	if String(_mount_data.id) not in SHEET_MOUNTS or _saddle_anchor == null:
		return top
	var seat: Vector3 = _skeleton.get_bone_global_rest((_saddle_anchor.get_parent() as BoneAttachment3D).bone_idx) * _saddle_anchor.position
	for mi: MeshInstance3D in _mesh_instances:
		if String(mi.name).contains("Tack"):
			for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
				if absf(v.x) < 0.03 and v.z - seat.z > 0.10 and v.z - seat.z < 0.28:
					top = maxf(top, v.y - seat.y)
	return top


func _sync_rider_collision_envelope() -> void:
	if not is_rider_visible() or _skeleton == null or not _skeleton.is_inside_tree():
		return
	var skel_xf: Transform3D = _skeleton.global_transform
	var pelvis_i: int = _find_bone_fallback("Pelvis")
	var spine3_i: int = _find_bone_fallback("Spine_03")
	var neck1_i: int = _find_bone_fallback("Neck_01")
	var neck2_i: int = _find_bone_fallback("Neck_03")
	var p_pelvis: Vector3 = skel_xf * _skeleton.get_bone_global_pose(pelvis_i).origin if pelvis_i >= 0 else global_position + Vector3(0.0, 0.74, -0.40)
	var p_chest: Vector3 = skel_xf * _skeleton.get_bone_global_pose(spine3_i).origin if spine3_i >= 0 else global_position + Vector3(0.0, 0.78, 0.45)
	var p_neck1: Vector3 = skel_xf * _skeleton.get_bone_global_pose(neck1_i).origin if neck1_i >= 0 else p_chest + Vector3(0.0, 0.14, 0.16)
	var p_neck2: Vector3 = skel_xf * _skeleton.get_bone_global_pose(neck2_i).origin if neck2_i >= 0 else p_neck1 + Vector3(0.0, 0.24, 0.28)

	var fwd_ws: Vector3 = (p_chest - p_pelvis).normalized()
	if fwd_ws.length_squared() < 0.001:
		fwd_ws = -global_transform.basis.z.normalized()
	var right_ws: Vector3 = Vector3.UP.cross(fwd_ws).normalized()
	if right_ws.length_squared() < 0.001:
		right_ws = global_transform.basis.x.normalized()

	var seat_ws: Vector3 = _saddle_anchor.global_position if (_saddle_anchor != null and _saddle_anchor.is_inside_tree()) else p_pelvis.lerp(p_chest, 0.55) + Vector3(0.0, 0.18, 0.0)
	var is_winged: bool = _mount_data != null and _mount_data.has_wings
	var r0: float = 0.228 if is_winged else 0.214
	var r2: float = 0.205
	# Extend barrel/croup spine capsule aft past the rump so long royal capes glide smoothly over the croup!
	var cap0_a: Vector3 = p_pelvis - fwd_ws * 0.28 + Vector3(0.0, 0.025, 0.0)
	cap0_a.y = minf(cap0_a.y, seat_ws.y - 0.018 - r0)
	var cap0_b: Vector3 = p_chest + Vector3(0.0, 0.005, 0.0)
	cap0_b.y = minf(cap0_b.y, seat_ws.y - 0.032 - r0)

	# Saddle-Cantle & Croup Dorsal Arch Capsule: arches right behind the rider's seat over the cantle & croup!
	var r3: float = 0.225 if is_winged else 0.210
	var cap3_a: Vector3 = seat_ws - fwd_ws * 0.20 + Vector3(0.0, 0.025, 0.0)
	var cap3_b: Vector3 = p_pelvis - fwd_ws * 0.44 + Vector3(0.0, 0.015, 0.0)
	cap3_a.y = minf(cap3_a.y, seat_ws.y + _cantle_height - r3)
	cap3_b.y = minf(p_pelvis.y + 0.05, seat_ws.y - 0.015 - r3)

	var wing_caps_a: Array[Vector3] = []
	var wing_caps_b: Array[Vector3] = []
	var wing_caps_r: Array[float] = []
	if is_winged:
		var wsl_i: int = _skeleton.find_bone("WingShoulder_L")
		var wsr_i: int = _skeleton.find_bone("WingShoulder_R")
		var wel_i: int = _skeleton.find_bone("WingElbow_L")
		var wer_i: int = _skeleton.find_bone("WingElbow_R")
		if wsl_i >= 0 and wsr_i >= 0:
			var wl_s: Vector3 = skel_xf * _skeleton.get_bone_global_pose(wsl_i).origin
			var wr_s: Vector3 = skel_xf * _skeleton.get_bone_global_pose(wsr_i).origin
			var wl_e: Vector3 = (skel_xf * _skeleton.get_bone_global_pose(wel_i).origin) if wel_i >= 0 else (wl_s - right_ws * 0.55 + Vector3(0.0, 0.14, 0.0))
			var wr_e: Vector3 = (skel_xf * _skeleton.get_bone_global_pose(wer_i).origin) if wer_i >= 0 else (wr_s + right_ws * 0.55 + Vector3(0.0, 0.14, 0.0))
			# Keep cap3 spanning the full croup/cantle AND append dedicated left/right Wing-Root Arch shields so capes never clip wings!
			wing_caps_a.append(wl_s + Vector3(0.0, 0.04, 0.0))
			wing_caps_b.append(wl_s.lerp(wl_e, 0.72) + Vector3(0.0, 0.05, 0.0))
			wing_caps_r.append(0.215)
			wing_caps_a.append(wr_s + Vector3(0.0, 0.04, 0.0))
			wing_caps_b.append(wr_s.lerp(wr_e, 0.72) + Vector3(0.0, 0.05, 0.0))
			wing_caps_r.append(0.215)
	var cap_lum_a: Vector3 = p_neck1
	var cap_lum_b: Vector3 = p_neck2
	var r_lum: float = 0.195
	var r_skel_env: Skeleton3D = _rider_char.appearance.get_skeleton() if (_rider_char != null and _rider_char.appearance != null) else null
	if r_skel_env != null and r_skel_env.is_inside_tree():
		var rh_i: int = r_skel_env.find_bone("Hips")
		var rs_i: int = r_skel_env.find_bone("Spine")
		if rh_i >= 0 and rs_i >= 0:
			var r_xf: Transform3D = r_skel_env.global_transform
			var r_sc: float = _rider_char.get_rig_root().scale.y if _rider_char.get_rig_root() != null else 1.0
			var p_rh: Vector3 = r_xf * r_skel_env.get_bone_global_pose(rh_i).origin
			var p_rs: Vector3 = r_xf * r_skel_env.get_bone_global_pose(rs_i).origin
			# Her own lower back keeps hanging coats and capes off her trousers; what fits the body ignores it (anime_toon_uber.gdshader).
			# It lies behind her back, not towards the croup, also when she leans forward
			var r_back: Vector3 = (p_rs - p_rh).cross(right_ws).normalized()
			cap_lum_a = p_rh + r_back * (0.024 * r_sc)
			cap_lum_b = p_rs + r_back * (0.020 * r_sc)
			r_lum = 0.092 * r_sc
	var caps_a: PackedVector3Array = PackedVector3Array([
		cap0_a,
		seat_ws - fwd_ws * 0.34 - Vector3(0.0, 0.042 + r2, 0.0),
		cap3_a,
		cap_lum_a,
	])
	var caps_b: PackedVector3Array = PackedVector3Array([
		cap0_b,
		seat_ws + fwd_ws * 0.18 - Vector3(0.0, 0.056 + r2, 0.0),
		cap3_b,
		cap_lum_b,
	])
	var caps_r: PackedFloat32Array = PackedFloat32Array([r0, r2, r3, r_lum])
	for wi_c: int in range(wing_caps_a.size()):
		caps_a.append(wing_caps_a[wi_c])
		caps_b.append(wing_caps_b[wi_c])
		caps_r.append(wing_caps_r[wi_c])

	# Append 4 live anatomical haunch (RearThigh -> RearShin) & fore-shoulder (FrontThigh -> FrontShin) capsules
	# clamped strictly below the rider's straddled thigh line so Continuum Planar-DAT coats never sandwich or crush!
	var limb_pairs: Array[Array] = [
		["RearThigh_L", "RearShin_L", 0.156, -right_ws * 0.16, p_pelvis],
		["RearThigh_R", "RearShin_R", 0.156, right_ws * 0.16, p_pelvis],
		["FrontThigh_L", "FrontShin_L", 0.140, -right_ws * 0.15, p_chest],
		["FrontThigh_R", "FrontShin_R", 0.140, right_ws * 0.15, p_chest],
	]
	for lp: Array in limb_pairs:
		var bi_a: int = _skeleton.find_bone(String(lp[0]))
		var bi_b: int = _skeleton.find_bone(String(lp[1]))
		var rad_l: float = float(lp[2])
		var lat_off: Vector3 = lp[3] as Vector3
		var fb_root: Vector3 = lp[4] as Vector3
		var pa_l: Vector3 = (skel_xf * _skeleton.get_bone_global_pose(bi_a).origin) if bi_a >= 0 else (fb_root + lat_off)
		var pb_l: Vector3 = (skel_xf * _skeleton.get_bone_global_pose(bi_b).origin) if bi_b >= 0 else (pa_l - Vector3(0.0, 0.34, 0.0))
		var pa_c: Vector3 = pa_l
		pa_c.y = minf(pa_c.y, seat_ws.y - 0.105 - rad_l)
		var pb_c: Vector3 = pa_l.lerp(pb_l, 0.85)
		pb_c.y = minf(pb_c.y, pa_c.y - 0.05)
		caps_a.append(pa_c)
		caps_b.append(pb_c)
		caps_r.append(rad_l)

	_rider_char.set_mounted_collision_envelope(true, caps_a, caps_b, caps_r)


func _pick_preferred_garment_id(items: Array, preferred_ids: Array[String], preferred_keywords: Array[String], exclude_keywords: Array[String] = []) -> StringName:
	if items.is_empty():
		return &""
	for pid: String in preferred_ids:
		for gv: Variant in items:
			var gd: GarmentData = gv as GarmentData
			if gd != null and String(gd.id) == pid:
				return gd.id
	for kw: String in preferred_keywords:
		for gv: Variant in items:
			var gd: GarmentData = gv as GarmentData
			if gd == null:
				continue
			var gidl: String = String(gd.id).to_lower()
			var skip: bool = false
			for ex: String in exclude_keywords:
				if gidl.contains(ex):
					skip = true
					break
			if not skip and gidl.contains(kw):
				return gd.id
	for gv: Variant in items:
		var gd: GarmentData = gv as GarmentData
		if gd == null:
			continue
		var gidl: String = String(gd.id).to_lower()
		var skip: bool = false
		for ex: String in exclude_keywords:
			if gidl.contains(ex):
				skip = true
				break
		if not skip:
			return gd.id
	var first_gd: GarmentData = items[0] as GarmentData
	return first_gd.id if first_gd != null else &""


func _ensure_clothed_rider_profile(in_prof: PrincessProfile) -> PrincessProfile:
	var prof: PrincessProfile = in_prof if in_prof != null else PrincessProfile.new()
	if not prof.get_equipped_item("BOTTOM").is_empty() or not prof.get_equipped_item("MID_TOP").is_empty():
		return prof
	var clothed: PrincessProfile = PrincessProfile.from_dict(prof.to_dict())
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb != null and wdb.has_method("get_garments_by_slot"):
		var inners: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.INNER_TOP)
		var pick_in: StringName = _pick_preferred_garment_id(inners, ["inner_01a_royal_jabot_poet"], ["poet", "jabot"])
		if not pick_in.is_empty():
			clothed.set_equipped_item("INNER_TOP", pick_in)
		var mids: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.MID_TOP)
		var pick_mid: StringName = _pick_preferred_garment_id(mids, ["mid_02a_courser_leather_vest"], ["vest", "courser"], ["corset"])
		if not pick_mid.is_empty():
			clothed.set_equipped_item("MID_TOP", pick_mid)
			clothed.set_item_palette(pick_mid, PackedColorArray([Color(0.125, 0.106, 0.176, 1.0), Color(0.215, 0.188, 0.286, 1.0), Color(0.902, 0.757, 0.353, 1.0)]))
		var outers: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.OUTER_COAT)
		var pick_out: StringName = _pick_preferred_garment_id(outers, ["outer_03b_cropped_matador_bolero"], ["bolero", "cropped", "shrug"], ["longcoat", "cape", "cloak"])
		if not pick_out.is_empty():
			clothed.set_equipped_item("OUTER_COAT", pick_out)
		var bottoms: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.BOTTOM)
		var pick_b: StringName = _pick_preferred_garment_id(bottoms, ["bottom_12b_sleek_riding_leggings", "bottom_04b_aristocrat_knee_breeches"], ["leggings", "breeches", "trousers", "shorts", "skort"], ["ballgown", "gown", "train"])
		if not pick_b.is_empty():
			clothed.set_equipped_item("BOTTOM", pick_b)
		var shoes: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.SHOES)
		var pick_sh: StringName = _pick_preferred_garment_id(shoes, ["shoe_01a_courser_buckled_boots"], ["courser", "boots"])
		if not pick_sh.is_empty():
			clothed.set_equipped_item("SHOES", pick_sh)
	return clothed


func _rein_tint() -> Color:
	"""Leather reins to the bridles that were drawn after the approved sheets, gold ones for the others."""
	match String(_mount_data.id) if _mount_data != null else "":
		"mount_horse":
			return (_current_config.get("tack_primary", Color(0.46, 0.22, 0.14)) as Color) * Color(0.754, 0.812, 0.880)
		"mount_pony":
			return (_current_config.get("tack_primary", Color(0.90, 0.72, 0.66)) as Color).darkened(0.18)
		"mount_unicorn":
			return _plain_leather() * Color(1.043, 0.997, 0.959)
		"mount_kirin":
			return _plain_leather() * Color(0.956, 0.923, 0.958)
		"mount_griffin":
			return (_current_config.get("tack_primary", Color(0.46, 0.22, 0.14)) as Color) * Color(0.95, 0.97, 0.97)
		"mount_dragon", "mount_wyvern":
			return (_current_config.get("tack_primary", Color(0.46, 0.22, 0.14)) as Color) * Color(0.81, 0.87, 0.94)
		"mount_pegasus", "mount_alicorn":
			return (_current_config.get("tack_primary", Color(0.46, 0.22, 0.14)) as Color) * Color(0.83, 0.85, 0.84)
		"mount_lion":
			return (_current_config.get("tack_primary", Color(0.78, 0.53, 0.50)) as Color) * Color(0.86, 0.86, 0.86) # like his breast strap
	return (_current_config.get("tack_trim", Color(0.92, 0.78, 0.42)) as Color).lightened(0.08)


## Leather in no colour of the stable, as unicorn and kirin wear it on their approved sheets: the tone of the trim, darker
## and paler. ground_tack_paint.py says where it lies.
func _plain_leather() -> Color:
	var trim: Color = _current_config.get("tack_trim", Color(0.92, 0.78, 0.42)) as Color
	if _mount_data != null and String(_mount_data.id) == "mount_kirin": # its gold is stronger and yellower
		return Color.from_hsv(fposmod(trim.h - 0.018, 1.0), trim.s * 0.589, trim.v * 0.734)
	return Color.from_hsv(trim.h, trim.s * 0.864, trim.v * 0.75)


func _has_leather_reins() -> bool:
	return _is_sheet_mount() or (_mount_data != null and String(_mount_data.id) in WINGED_REINS)


func _is_sheet_mount() -> bool:
	return _mount_data != null and String(_mount_data.id) in SHEET_MOUNTS


## Without a rider the reins lie on the saddle, as long as it is to be seen.
func _reins_rest() -> bool:
	if is_rider_visible() or _tack_nodes.is_empty() or not _tack_nodes[0].visible or _saddle_anchor == null or not _saddle_anchor.is_inside_tree():
		return false
	return _mount_data != null and MountRestingReins.fits(String(_mount_data.id))


## While the mount stands, its free reins move by millimetres: farther away they are laid anew only when the bit has moved
## so far that it can be seen, about one pixel, or after a quarter of a second.
func _on_mount_skeleton_updated() -> void:
	if not _reins_rest() or _resting_reins == null or _gait_mode != GaitMode.IDLE or _jump_active or _frozen_for_turntable:
		_rein_calm = 0.0
	if not _reins_rest():
		return
	var sec: float = get_process_delta_time()
	_rein_calm += sec
	_rein_wait += sec
	if _rein_bit_l != null and _rein_bit_r != null:
		var bits: PackedVector3Array = [to_local(_rein_bit_l.global_position), to_local(_rein_bit_r.global_position)]
		var cam: Camera3D = get_viewport().get_camera_3d()
		var away: float = global_position.distance_to(cam.global_position) if cam != null else 0.0
		if _rein_calm > 0.6 and away > 6.0 and _rein_wait < 0.25 and maxf(bits[0].distance_to(_rein_laid[0]), bits[1].distance_to(_rein_laid[1])) < 0.001 * away:
			return
		_rein_laid = bits
	_update_catenary_reins(_rein_wait)
	_rein_wait = 0.0


func _ensure_rein_mesh_node() -> void:
	if _rein_mesh_inst != null and is_instance_valid(_rein_mesh_inst):
		return
	var uber_sh: Shader = ResourceLoader.load(UBER_SHADER_PATH) as Shader
	var out_sh: Shader = ResourceLoader.load(OUTLINE_SHADER_PATH) as Shader
	_rein_mat = ShaderMaterial.new()
	_rein_mat.shader = uber_sh
	_rein_mat.set_shader_parameter("base_tint", _rein_tint())
	_rein_mat.set_shader_parameter("use_palette_mask", false)
	_rein_mat.set_shader_parameter("velvet_sheen", 0.14)
	_rein_mat.set_shader_parameter("is_tack_gold_matcap", not _has_leather_reins())
	if _has_leather_reins():
		_rein_mat.set_shader_parameter("shade_tint", 1.0 if String(_mount_data.id) == "mount_pony" else 0.35)
		_rein_mat.set_shader_parameter("velvet_sheen", 0.0)
		_rein_mat.set_shader_parameter("terminator_glow", 0.0)
	if out_sh != null:
		_rein_outline_mat = ShaderMaterial.new()
		_rein_outline_mat.shader = out_sh
		_rein_outline_mat.set_shader_parameter("outline_color", Color(0.12, 0.06, 0.04, 1.0))
		_rein_outline_mat.set_shader_parameter("outline_width", 0.0022)
		_rein_outline_mat.set_shader_parameter("trace_lift", 0.0 if _has_leather_reins() else 1.0)
		_rein_mat.next_pass = _rein_outline_mat
	_rein_mesh_inst = MeshInstance3D.new()
	_rein_mesh_inst.name = "MountCatenaryReins"
	_rein_mesh_inst.material_override = _rein_mat
	_rein_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rein_mesh_inst)
	_sync_atmosphere_to_materials() # the reins come after the light has been set


## Reins that give way to neck, mane and leather: on the saddle, or up to `lift` 1 in her `hands`, see MountRestingReins.lay().
func _lay_reins_by_shape(sec: float, hands: PackedVector3Array = [], lift: float = 0.0, curves: PackedVector3Array = [], free: float = 0.0) -> void:
	if _resting_reins == null:
		return
	if _rein_array_mesh == null:
		_rein_array_mesh = ArrayMesh.new()
	_resting_reins.hair_lift = 0.04 if _gait_mode in [GaitMode.MOVE_SLOW, GaitMode.MOVE_FAST] else 0.30
	_resting_reins.wing_beat = 2.0 if _gait_mode == GaitMode.SIGNATURE else (1.0 if _gait_mode != GaitMode.IDLE or _jump_active else 0.0)
	_resting_reins.lay(_rein_array_mesh, global_transform.affine_inverse() * _skeleton.global_transform, Vector2(0.55, 1.60) * 0.0052, sec, hands, lift, curves, free)
	_rein_mesh_inst.mesh = _rein_array_mesh
	_prev_rein_bl = Vector3(999.0, 999.0, 999.0)


## Where a rein ends: in her fist, which lies a little ahead of the `grip` of its wrist. It follows the fist at 1.5 m/s at the
## most, and while the hand is `free` for a weapon never further than 13 cm from the grip, so the rein doesn't go along with it.
func _get_rein_end(side: int, grip: Vector3, fist: Vector3, free: bool, sec: float) -> Vector3:
	_rein_fists[side] = _rein_fists[side].move_toward((fist - grip).limit_length(0.13) if free else fist - grip, 1.5 * sec)
	return grip + _rein_fists[side]


## `sec` is the time since the last call while the mount moves on; without it the reins lie at once where they belong.
func _update_catenary_reins(sec: float = INF) -> void:
	if _rig_root == null or not is_inside_tree():
		return
	var show_tack: bool = bool(_current_config.get("show_tack", true))
	var at_rest: bool = _reins_rest()
	if (not show_tack) or (not is_rider_visible() and not at_rest):
		if _rein_mesh_inst != null and is_instance_valid(_rein_mesh_inst):
			_rein_mesh_inst.visible = false
			_rein_mesh_inst.mesh = null
		_prev_rein_bl = Vector3(999.0, 999.0, 999.0)
		return
	if _rein_bit_l == null or _rein_bit_r == null or not _rein_bit_l.is_inside_tree() or not _rein_bit_r.is_inside_tree():
		return
	_ensure_rein_mesh_node()
	_rein_mesh_inst.visible = true

	var inv_self: Transform3D = global_transform.affine_inverse()
	var bit_l: Vector3 = inv_self * _rein_bit_l.global_position
	var bit_r: Vector3 = inv_self * _rein_bit_r.global_position
	if at_rest:
		_lay_reins_by_shape(sec)
		return
	if _rider_char == null or _rider_char.appearance == null:
		return
	var r_skel: Skeleton3D = _rider_char.appearance.get_skeleton()
	if r_skel == null or not r_skel.is_inside_tree():
		return
	var lh_i: int = r_skel.find_bone("LeftHand")
	var rh_i: int = r_skel.find_bone("RightHand")
	var lmid_i: int = r_skel.find_bone("LeftMiddleProximal")
	var rmid_i: int = r_skel.find_bone("RightMiddleProximal")
	var hand_l: Vector3 = bit_l.lerp(bit_r, 0.25)
	var hand_r: Vector3 = bit_l.lerp(bit_r, 0.75)
	var lmi_i: int = r_skel.find_bone("LeftMiddleIntermediate")
	var rmi_i: int = r_skel.find_bone("RightMiddleIntermediate")
	var lti_i: int = r_skel.find_bone("LeftThumbDistal")
	var rti_i: int = r_skel.find_bone("RightThumbDistal")
	var is_sky_rein: bool = _mount_data != null and String(_mount_data.id).to_lower() in ["mount_pegasus", "mount_alicorn", "mount_griffin", "mount_wyvern", "mount_dragon"]
	if is_sky_rein and lti_i >= 0 and lmi_i >= 0 and lmid_i >= 0:
		var p_tl: Vector3 = r_skel.get_bone_global_pose(lti_i).origin
		var p_il: Vector3 = r_skel.get_bone_global_pose(lmi_i).origin
		var p_pl: Vector3 = r_skel.get_bone_global_pose(lmid_i).origin
		hand_l = inv_self * (r_skel.global_transform * (p_tl * 0.45 + p_il * 0.40 + p_pl * 0.15))
	elif lmid_i >= 0 and lmi_i >= 0 and lh_i >= 0:
		var p_h_l: Vector3 = r_skel.get_bone_global_pose(lh_i).origin
		var p_p_l: Vector3 = r_skel.get_bone_global_pose(lmid_i).origin
		var p_i_l: Vector3 = r_skel.get_bone_global_pose(lmi_i).origin
		hand_l = inv_self * (r_skel.global_transform * (p_h_l * 0.25 + p_p_l * 0.35 + p_i_l * 0.40))
	elif lmid_i >= 0:
		var gp_lm: Transform3D = r_skel.get_bone_global_pose(lmid_i)
		hand_l = inv_self * (r_skel.global_transform * gp_lm.origin)
	elif lh_i >= 0:
		var gp_l: Transform3D = r_skel.get_bone_global_pose(lh_i)
		hand_l = inv_self * (r_skel.global_transform * (gp_l.origin + gp_l.basis.y * 0.045))
	if is_sky_rein and rti_i >= 0 and rmi_i >= 0 and rmid_i >= 0:
		var p_tr: Vector3 = r_skel.get_bone_global_pose(rti_i).origin
		var p_ir: Vector3 = r_skel.get_bone_global_pose(rmi_i).origin
		var p_pr: Vector3 = r_skel.get_bone_global_pose(rmid_i).origin
		hand_r = inv_self * (r_skel.global_transform * (p_tr * 0.45 + p_ir * 0.40 + p_pr * 0.15))
	elif rmid_i >= 0 and rmi_i >= 0 and rh_i >= 0:
		var p_h_r: Vector3 = r_skel.get_bone_global_pose(rh_i).origin
		var p_p_r: Vector3 = r_skel.get_bone_global_pose(rmid_i).origin
		var p_i_r: Vector3 = r_skel.get_bone_global_pose(rmi_i).origin
		hand_r = inv_self * (r_skel.global_transform * (p_h_r * 0.25 + p_p_r * 0.35 + p_i_r * 0.40))
	elif rmid_i >= 0:
		var gp_rm: Transform3D = r_skel.get_bone_global_pose(rmid_i)
		hand_r = inv_self * (r_skel.global_transform * gp_rm.origin)
	elif rh_i >= 0:
		var gp_r: Transform3D = r_skel.get_bone_global_pose(rh_i)
		hand_r = inv_self * (r_skel.global_transform * (gp_r.origin + gp_r.basis.y * 0.045))
	var w_id_rein: StringName = _rider_char.get_equipped_training_weapon_id()
	if _resting_reins != null and _rein_grip_l != null and _rein_grip_r != null:
		hand_l = _get_rein_end(0, inv_self * _rein_grip_l.global_position, hand_l, w_id_rein == &"wooden_bow" or _rein_hold.y > 0.0, sec)
		hand_r = _get_rein_end(1, inv_self * _rein_grip_r.global_position, hand_r, w_id_rein in [&"wooden_sword", &"wooden_lance", &"wooden_bow"] or _rein_hold != Vector2.ZERO, sec)
		hand_r = hand_r.lerp(hand_l, smoothstep(0.0, 1.0, _rein_hold.x))
	elif bit_l.distance_squared_to(hand_r) + bit_r.distance_squared_to(hand_l) < bit_l.distance_squared_to(hand_l) + bit_r.distance_squared_to(hand_r):
		var tmp_h: Vector3 = hand_l
		hand_l = hand_r
		hand_r = tmp_h

	# Mounted Combat Rein Routing:
	# - Parthian 2-hand Bow draw: both reins loop cleanly over saddle pommel (_rein_grip_l / _rein_grip_r)
	# - 1-hand Cavalry Sword / Jousting Lance: LeftHand holds BOTH reins (hand_r = hand_l -> 0 stretched rein to sword fist!)
	# With _resting_reins _step_rein_hold() does both.
	var r_ac_rein: PrincessAnimationController = _rider_char.get_animation_controller()
	if _resting_reins != null:
		pass
	elif (r_ac_rein != null and r_ac_rein.is_mounted_both_hands_busy()) or w_id_rein == &"wooden_bow":
		if r_ac_rein != null and r_ac_rein.is_mounted_both_hands_busy():
			if _rein_grip_l != null and _rein_grip_l.is_inside_tree():
				hand_l = inv_self * _rein_grip_l.global_position
			if _rein_grip_r != null and _rein_grip_r.is_inside_tree():
				hand_r = inv_self * _rein_grip_r.global_position
	elif (r_ac_rein != null and r_ac_rein.is_mounted_right_hand_busy()) or w_id_rein == &"wooden_sword" or w_id_rein == &"wooden_lance":
		hand_r = hand_l

	# Skip CPU/GPU ArrayMesh allocation if all 4 endpoints moved < 2.5 mm since last commit!
	if _rein_hold == Vector2.ZERO and _rein_mesh_inst.mesh != null and bit_l.distance_squared_to(_prev_rein_bl) < 0.000006 and bit_r.distance_squared_to(_prev_rein_br) < 0.000006 and hand_l.distance_squared_to(_prev_rein_hl) < 0.000006 and hand_r.distance_squared_to(_prev_rein_hr) < 0.000006:
		return
	_prev_rein_bl = bit_l
	_prev_rein_br = bit_r
	_prev_rein_hl = hand_l
	_prev_rein_hr = hand_r

	var mid_l: String = String(_mount_data.id).to_lower() if _mount_data != null else ""
	var neck_clear_x: float = 0.045
	var p1_t: float = 0.32
	var p2_t: float = 0.76
	var p2_x_mul: float = 0.18
	var p1_y_off: float = -0.022
	var p2_y_off: float = -0.024
	var p1_z_off: float = 0.0
	if mid_l.contains("lion"): # from the ring of his breast strap up behind the tips of the mane
		neck_clear_x = 0.087
		p1_t = 0.47
		p2_t = 0.81
		p2_x_mul = 0.59
		p1_y_off = 0.093
		p2_y_off = 0.020
		p1_z_off = 0.108
	elif WINGED_REINS.has(mid_l):
		var way: Array = WINGED_REINS[mid_l]
		neck_clear_x = way[0]
		p1_t = way[1]
		p2_t = way[2]
		p2_x_mul = way[3]
		p1_y_off = way[4]
		p2_y_off = way[5]
	elif mid_l.contains("horse"):
		neck_clear_x = 0.068
	elif mid_l.contains("unicorn"):
		neck_clear_x = 0.064
	elif mid_l == "mount_pony":
		neck_clear_x = 0.128
		p1_t = 0.28
		p2_t = 0.72
		p2_x_mul = 0.45
		p1_y_off = -0.008
		p2_y_off = -0.004
	var sgn_l: float = -1.0 if (bit_l.x + hand_l.x) < 0.0 else 1.0
	var sgn_r: float = -sgn_l
	var p1_l: Vector3 = bit_l.lerp(hand_l, p1_t) + Vector3(sgn_l * neck_clear_x, p1_y_off, p1_z_off)
	var p2_l: Vector3 = bit_l.lerp(hand_l, p2_t) + Vector3(sgn_l * (neck_clear_x * p2_x_mul), p2_y_off, 0.0)
	var p1_r: Vector3 = bit_r.lerp(hand_r, p1_t) + Vector3(sgn_r * neck_clear_x, p1_y_off, p1_z_off)
	var p2_r: Vector3 = bit_r.lerp(hand_r, p2_t) + Vector3(sgn_r * (neck_clear_x * p2_x_mul), p2_y_off, 0.0)
	var rein_sag: float = 0.015 if (mid_l.contains("pegasus") or mid_l.contains("alicorn") or mid_l.contains("griffin") or mid_l.contains("dragon") or mid_l.contains("wyvern")) else (0.018 if mid_l == "mount_pony" else 0.028)
	var rein_rad: float = 0.0052
	if _rein_hold != Vector2.ZERO:
		var down: Vector3 = Vector3(0.0, rein_sag / 0.75, 0.0)
		var free: float = 1.0 - smoothstep(0.0, 0.35, maxf(_rein_hold.x, _rein_hold.y)) # so that they don't jump at the start and the end
		_lay_reins_by_shape(sec, [hand_l, hand_r], 1.0 - smoothstep(0.0, 1.0, _rein_hold.y), [bit_l, p1_l - down, p2_l - down, hand_l, bit_r, p1_r - down, p2_r - down, hand_r], free)
		return
	# Reuse persistent _rein_array_mesh + pre-sized buffers (0 per-frame SurfaceTool/ArrayMesh heap allocations across 8 racers!)
	const REIN_ST: int = 16
	const REIN_SEG: int = 6
	const VERTS_PER_REIN: int = REIN_ST * REIN_SEG
	const IDX_PER_REIN: int = (REIN_ST - 1) * REIN_SEG * 6
	if _rein_verts_buf.size() != VERTS_PER_REIN * 2:
		_rein_verts_buf.resize(VERTS_PER_REIN * 2)
		_rein_norms_buf.resize(VERTS_PER_REIN * 2)
		_rein_indices_buf.resize(IDX_PER_REIN * 2)
		for ri: int in range(2):
			var v_base: int = ri * VERTS_PER_REIN
			var i_off: int = ri * IDX_PER_REIN
			for si_r: int in range(REIN_ST - 1):
				var r_a: int = v_base + si_r * REIN_SEG
				var r_b: int = v_base + (si_r + 1) * REIN_SEG
				for k_r: int in range(REIN_SEG):
					var kn_r: int = (k_r + 1) % REIN_SEG
					_rein_indices_buf[i_off] = r_a + k_r
					_rein_indices_buf[i_off + 1] = r_a + kn_r
					_rein_indices_buf[i_off + 2] = r_b + kn_r
					_rein_indices_buf[i_off + 3] = r_a + k_r
					_rein_indices_buf[i_off + 4] = r_b + kn_r
					_rein_indices_buf[i_off + 5] = r_b + k_r
					i_off += 6
	_write_catenary_ribbon_buffers(_rein_verts_buf, _rein_norms_buf, 0, bit_l, p1_l, p2_l, hand_l, rein_rad, rein_sag, _has_leather_reins(), mid_l == "mount_lion")
	_write_catenary_ribbon_buffers(_rein_verts_buf, _rein_norms_buf, VERTS_PER_REIN, bit_r, p1_r, p2_r, hand_r, rein_rad, rein_sag, _has_leather_reins(), mid_l == "mount_lion")
	if _rein_array_mesh == null:
		_rein_array_mesh = ArrayMesh.new()
	else:
		_rein_array_mesh.clear_surfaces()
	var rein_arrs: Array = []
	rein_arrs.resize(Mesh.ARRAY_MAX)
	rein_arrs[Mesh.ARRAY_VERTEX] = _rein_verts_buf
	rein_arrs[Mesh.ARRAY_NORMAL] = _rein_norms_buf
	rein_arrs[Mesh.ARRAY_INDEX] = _rein_indices_buf
	_rein_array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rein_arrs)
	if _resting_reins != null:
		_resting_reins.forget()
	if _rein_mat != null:
		_rein_array_mesh.surface_set_material(0, _rein_mat)
	_rein_mesh_inst.mesh = _rein_array_mesh


static func _write_catenary_ribbon_buffers(
	out_verts: PackedVector3Array,
	out_norms: PackedVector3Array,
	v_offset: int,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	rad: float,
	sag: float,
	on_edge: bool = false,
	upright: bool = false
) -> void:
	const N_ST: int = 16
	const N_SEG: int = 6
	# A leather strap hangs on its edge and shows its broad side, a cord is a little wider than high
	var wide: float = rad * (0.55 if on_edge else 1.25)
	var high: float = rad * (1.60 if on_edge else 0.65)
	for i: int in range(N_ST):
		var t: float = float(i) / float(N_ST - 1)
		var omt: float = 1.0 - t
		var pt: Vector3 = omt * omt * omt * p0 + 3.0 * omt * omt * t * p1 + 3.0 * omt * t * t * p2 + t * t * t * p3
		pt.y -= sag * sin(t * PI)
		var tn: float = minf(1.0, t + 0.05)
		var tp: float = maxf(0.0, t - 0.05)
		var on: float = 1.0 - tn
		var op: float = 1.0 - tp
		var ptn: Vector3 = on * on * on * p0 + 3.0 * on * on * tn * p1 + 3.0 * on * tn * tn * p2 + tn * tn * tn * p3
		var ptp: Vector3 = op * op * op * p0 + 3.0 * op * op * tp * p1 + 3.0 * op * tp * tp * p2 + tp * tp * tp * p3
		var tang: Vector3 = (ptn - ptp).normalized()
		if tang.length_squared() < 0.0001:
			tang = Vector3.FORWARD
		var ref_up: Vector3 = Vector3.RIGHT if absf(tang.dot(Vector3.UP)) > 0.95 else Vector3.UP
		var side_v: Vector3 = tang.cross(ref_up).normalized()
		if upright and absf(tang.x) < 0.95: # a rein that climbs steeply keeps its broad side to the outside, or it would twist where it stands upright
			side_v = (Vector3.RIGHT - tang * tang.x).normalized()
		var up_v: Vector3 = side_v.cross(tang).normalized()
		var row_base: int = v_offset + i * N_SEG
		for k: int in range(N_SEG):
			var ang: float = TAU * float(k) / float(N_SEG)
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			out_norms[row_base + k] = (side_v * ca + up_v * sa).normalized()
			out_verts[row_base + k] = pt + side_v * (ca * wide) + up_v * (sa * high)


func _detect_mount_forward_sign() -> float:
	if _skeleton == null:
		return 1.0
	var head_idx: int = _skeleton.find_bone("Head")
	var pelvis_idx: int = _skeleton.find_bone("Pelvis")
	if head_idx >= 0 and pelvis_idx >= 0:
		var dz: float = _skeleton.get_bone_global_rest(head_idx).origin.z - _skeleton.get_bone_global_rest(pelvis_idx).origin.z
		return 1.0 if dz >= 0.0 else -1.0
	return 1.0


func _is_white_coat() -> bool:
	var coat: Color = _current_config.get("body_primary", Color.GRAY) as Color
	return coat.v > 0.88 and coat.s < 0.14


func _sync_atmosphere_to_materials() -> void:
	var all_groups: Array[Array] = [_body_mats, _mane_mats, _collar_mats, _fetlock_mats, _wing_mats, _accent_mats, _tack_mats, _teeth_mats, _oral_mats]
	# A white rim turns the edges of coloured hair chalky, so the rebuilt manes take the rim light in their own colour
	var mane_rim_color: Color = _atmo_rim_color
	var mid_rim: String = String(_mount_data.id) if _mount_data != null else ""
	var on_ground: bool = mid_rim in SHEET_MOUNTS
	if on_ground or mid_rim in WINGED_HORSES or mid_rim == "mount_griffin":
		var root_c: Color = _current_config.get("mane_root", _atmo_rim_color) as Color
		mane_rim_color = _atmo_rim_color * root_c.lerp(_current_config.get("mane_tip", _atmo_rim_color) as Color, 0.5)
	var is_drawn_tack: bool = on_ground or mid_rim in WINGED_REINS
	var coat_depth: float = _atmo_shadow_depth * (0.55 if mid_rim == "mount_pony" else 1.0) # deep shade turns a cream coat orange
	var is_lilac: bool = on_ground and mid_rim != "mount_pony" and _is_white_coat() # white takes the hue of the shade colour itself: lilac as on the sheet, not beige
	var coat_shadow: Color = Color(0.79, 0.73, 0.90) if is_lilac else _atmo_shadow_color
	var coat_ground: Color = Color(0.78, 0.72, 0.86) if is_lilac else _atmo_hemi_ground
	var metal_depth: float = _atmo_shadow_depth * (0.7 if on_ground and mid_rim != "mount_pony" else 1.0) # gold and horn stay bright in it
	for g_idx: int in range(all_groups.size()):
		var group: Array = all_groups[g_idx]
		var is_mane_group: bool = (g_idx == 1 or g_idx == 2 or g_idx == 3)
		var eff_rim: float = minf(_atmo_rim_intensity, 0.10) if is_mane_group else _atmo_rim_intensity
		if group == _tack_mats and is_drawn_tack:
			eff_rim = 0.0 # a rim light would lie as a white bar on the side of every strap
		elif group == _accent_mats and mid_rim == "mount_lion":
			eff_rim = 0.0 # or the light from behind paints the corner of his open mouth white
		if is_mane_group and mid_rim in ["mount_wyvern", "mount_dragon"]:
			eff_rim = 0.0 # their mane is plates and spikes: on such flat faces it looks like glass
		for m: Variant in group:
			var sm: ShaderMaterial = m as ShaderMaterial
			if sm == null:
				continue
			sm.set_shader_parameter("backlight_rim_intensity", eff_rim)
			sm.set_shader_parameter("backlight_rim_color", mane_rim_color if is_mane_group else _atmo_rim_color)
			var is_metal: bool = group == _tack_mats or group == _accent_mats
			sm.set_shader_parameter("shadow_depth", coat_depth if g_idx == 0 else (metal_depth if is_metal else _atmo_shadow_depth))
			sm.set_shader_parameter("shadow_color", coat_shadow if g_idx == 0 else _atmo_shadow_color)
			sm.set_shader_parameter("dapple_intensity", _atmo_dapple_intensity)
			sm.set_shader_parameter("dapple_offset", _atmo_dapple_offset)
			sm.set_shader_parameter("theatrical_twilight_mode", _atmo_theatrical_twilight)
			sm.set_shader_parameter("hemi_sky_color", _atmo_hemi_sky)
			sm.set_shader_parameter("hemi_ground_color", coat_ground if g_idx == 0 else _atmo_hemi_ground)
	if _rein_mat != null:
		_rein_mat.set_shader_parameter("backlight_rim_intensity", 0.0 if is_drawn_tack else _atmo_rim_intensity)
		_rein_mat.set_shader_parameter("backlight_rim_color", _atmo_rim_color)
		_rein_mat.set_shader_parameter("shadow_depth", metal_depth) # like the bridle
		_rein_mat.set_shader_parameter("shadow_color", _atmo_shadow_color)
		_rein_mat.set_shader_parameter("theatrical_twilight_mode", _atmo_theatrical_twilight)
		_rein_mat.set_shader_parameter("hemi_sky_color", _atmo_hemi_sky)
		_rein_mat.set_shader_parameter("hemi_ground_color", _atmo_hemi_ground)


func _resolve_mount_mask(path: String) -> Texture2D:
	if path.is_empty():
		return null
	var tex: Texture2D = _get_cached_tex(path)
	if tex != null:
		return tex
	# Fallback if mask file omits "mount_" prefix
	var alt_path: String = path.replace("/mount_", "/")
	if alt_path != path:
		return _get_cached_tex(alt_path)
	return null


static func _get_cached_tex(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if _shared_tex_cache.has(res_path):
		return _shared_tex_cache[res_path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img: Image = Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_shared_tex_cache[res_path] = tex
	return tex


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found: Skeleton3D = _find_skeleton(child)
		if found != null:
			return found
	return null


static func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child: Node in node.get_children():
		var found: AnimationPlayer = _find_animation_player(child)
		if found != null:
			return found
	return null


static func _discover_dynamic_chains(skel: Skeleton3D, prefix: String) -> Array[Dictionary]:
	var chains: Array[Dictionary] = []
	var count: int = skel.get_bone_count()
	var children_map: Dictionary = {}
	for i: int in range(count):
		var p: int = skel.get_bone_parent(i)
		if p >= 0:
			if not children_map.has(p):
				children_map[p] = PackedInt32Array()
			var arr: PackedInt32Array = children_map[p]
			arr.append(i)
			children_map[p] = arr

	var is_mane: bool = prefix.begins_with("Mane")
	for i: int in range(count):
		var bname: String = skel.get_bone_name(i)
		if not bname.begins_with(prefix):
			continue
		var p: int = skel.get_bone_parent(i)
		var parent_is_dyn: bool = p >= 0 and skel.get_bone_name(p).begins_with(prefix)
		if parent_is_dyn:
			continue
		var prefix_root: String = bname.substr(0, bname.rfind("_")) if bname.rfind("_") > 0 else prefix
		var cur: int = i
		var chain_len: int = 1
		while children_map.has(cur):
			var kids: PackedInt32Array = children_map[cur]
			var next_dyn: int = -1
			for k: int in kids:
				if skel.get_bone_name(k).begins_with(prefix_root):
					next_dyn = k
					break
			if next_dyn < 0:
				break
			cur = next_dyn
			chain_len += 1
		chains.append({"root": i, "end": cur, "count": chain_len, "is_mane": is_mane})
	return chains
