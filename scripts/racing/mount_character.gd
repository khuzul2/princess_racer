class_name MountCharacter
extends Node3D

const UBER_SHADER_PATH: String = "res://shaders/anime_toon_uber.gdshader"
const OUTLINE_SHADER_PATH: String = "res://shaders/anime_toon_outline.gdshader"
const IRIS_SHADER_PATH: String = "res://shaders/anime_eye_iris.gdshader"
const SCLERA_SHADER_PATH: String = "res://shaders/anime_eye_sclera.gdshader"
const MOUNT_PATTERN_TEX_PATH: String = "res://assets/mounts/masks/tex_mount_patterns_rgba.png"
const TACK_MASK_TEX_PATH: String = "res://assets/mounts/masks/tex_mount_tack_mask.png"
const LION_BODY_DETAIL_TEX_PATH: String = "res://assets/mounts/masks/mount_lion_detail_albedo.png"
const LION_MANE_DETAIL_TEX_PATH: String = "res://assets/mounts/masks/mount_lion_mane_detail.png"
const EQUINE_MANE_DETAIL_TEX_PATH: String = "res://assets/mounts/masks/tex_equine_mane_detail.png"
const FUR_COLLAR_DETAIL_TEX_PATH: String = "res://assets/mounts/masks/tex_fur_collar_detail.png"
const IRIS_MASK_TEX_PATH: String = "res://assets/characters/princess_base/masks/tex_iris_mask_rgba.png"
const HAIR_FLOW_TEX_PATH: String = "res://assets/characters/princess_base/masks/tex_hair_strand_flow_rgba.png"
const PRINCESS_CHAR_SCENE_PATH: String = "res://scenes/entities/princess_character.tscn"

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
	var _l_uleg: int = -1
	var _r_uleg: int = -1
	var _l_lleg: int = -1
	var _r_lleg: int = -1
	var _l_foot: int = -1
	var _r_foot: int = -1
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
		pole_skel: Vector3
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
		var max_d: float = (len1 + len2) - 0.004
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

	static func _level_foot_to_rest(skel: Skeleton3D, foot_i: int) -> void:
		if foot_i < 0:
			return
		var p_foot_i: int = skel.get_bone_parent(foot_i)
		var parent_gb: Basis = skel.get_bone_global_pose(p_foot_i).basis if p_foot_i >= 0 else Basis.IDENTITY
		var rest_gb: Basis = skel.get_bone_global_rest(foot_i).basis
		var local_b: Basis = (parent_gb.inverse() * rest_gb).orthonormalized()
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
			_l_uleg = skel.find_bone("LeftUpperLeg")
			_r_uleg = skel.find_bone("RightUpperLeg")
			_l_lleg = skel.find_bone("LeftLowerLeg")
			_r_lleg = skel.find_bone("RightLowerLeg")
			_l_foot = skel.find_bone("LeftFoot")
			_r_foot = skel.find_bone("RightFoot")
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

		# Slight noble forward lean in the saddle (Princess faces -Z, so -X pitch leans forward)
		if _spine >= 0:
			skel.set_bone_pose_rotation(_spine, (skel.get_bone_rest(_spine).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, deg_to_rad(-forward_lean_deg))).normalized())
		if _chest >= 0:
			skel.set_bone_pose_rotation(_chest, (skel.get_bone_rest(_chest).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, deg_to_rad(-forward_lean_deg * 0.72))).normalized())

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

		# Closed equestrian rein-grip fist (~55 deg finger curl + inward thumb wrap — 0 stiff T-pose splayed fingers)
		var q_lf: Quaternion = Quaternion(Vector3.FORWARD, deg_to_rad(55.0))
		var q_rf: Quaternion = Quaternion(Vector3.FORWARD, deg_to_rad(-55.0))
		for lfi: int in _l_fingers:
			skel.set_bone_pose_rotation(lfi, (skel.get_bone_rest(lfi).basis.get_rotation_quaternion() * q_lf).normalized())
		for rfi: int in _r_fingers:
			skel.set_bone_pose_rotation(rfi, (skel.get_bone_rest(rfi).basis.get_rotation_quaternion() * q_rf).normalized())
		var q_lt: Quaternion = Quaternion(Vector3.UP, deg_to_rad(32.0)) * Quaternion(Vector3.FORWARD, deg_to_rad(28.0))
		var q_rt: Quaternion = Quaternion(Vector3.UP, deg_to_rad(-32.0)) * Quaternion(Vector3.FORWARD, deg_to_rad(-28.0))
		for lti: int in _l_thumbs:
			skel.set_bone_pose_rotation(lti, (skel.get_bone_rest(lti).basis.get_rotation_quaternion() * q_lt).normalized())
		for rti: int in _r_thumbs:
			skel.set_bone_pose_rotation(rti, (skel.get_bone_rest(rti).basis.get_rotation_quaternion() * q_rt).normalized())

		# Exact deterministic Law-of-Cosines 2-Bone Leg-to-Stirrup & Arm-to-Rein IK (works identically in Vulkan & --headless)
		if skel.is_inside_tree():
			var inv_skel: Transform3D = skel.global_transform.affine_inverse()
			var skel_back_ws: Vector3 = skel.global_transform.basis.z.normalized()
			var up_off_ws: Vector3 = Vector3(0.0, 0.104 * rig_scale, 0.0) + skel_back_ws * (0.022 * rig_scale)
			if stirrup_l_node != null and is_instance_valid(stirrup_l_node) and stirrup_l_node.is_inside_tree():
				var st_l_t: Vector3 = inv_skel * (stirrup_l_node.global_position + up_off_ws)
				var kp_l: Vector3 = (inv_skel * knee_pole_l_node.global_position) if (knee_pole_l_node != null and is_instance_valid(knee_pole_l_node) and knee_pole_l_node.is_inside_tree()) else (st_l_t + Vector3(-0.18, 0.25, -0.45))
				_solve_two_bone_ik(skel, _l_uleg, _l_lleg, _l_foot, st_l_t, kp_l)
				_level_foot_to_rest(skel, _l_foot)
			if stirrup_r_node != null and is_instance_valid(stirrup_r_node) and stirrup_r_node.is_inside_tree():
				var st_r_t: Vector3 = inv_skel * (stirrup_r_node.global_position + up_off_ws)
				var kp_r: Vector3 = (inv_skel * knee_pole_r_node.global_position) if (knee_pole_r_node != null and is_instance_valid(knee_pole_r_node) and knee_pole_r_node.is_inside_tree()) else (st_r_t + Vector3(0.18, 0.25, -0.45))
				_solve_two_bone_ik(skel, _r_uleg, _r_lleg, _r_foot, st_r_t, kp_r)
				_level_foot_to_rest(skel, _r_foot)
			if rein_grip_l_node != null and is_instance_valid(rein_grip_l_node) and rein_grip_l_node.is_inside_tree():
				var rg_l_t: Vector3 = inv_skel * rein_grip_l_node.global_position
				var ep_l: Vector3 = (inv_skel * elbow_pole_l_node.global_position) if (elbow_pole_l_node != null and is_instance_valid(elbow_pole_l_node) and elbow_pole_l_node.is_inside_tree()) else (rg_l_t + Vector3(-0.28, -0.10, 0.35))
				_solve_two_bone_ik(skel, _l_uarm, _l_larm, _l_hand, rg_l_t, ep_l)
			if rein_grip_r_node != null and is_instance_valid(rein_grip_r_node) and rein_grip_r_node.is_inside_tree():
				var rg_r_t: Vector3 = inv_skel * rein_grip_r_node.global_position
				var ep_r: Vector3 = (inv_skel * elbow_pole_r_node.global_position) if (elbow_pole_r_node != null and is_instance_valid(elbow_pole_r_node) and elbow_pole_r_node.is_inside_tree()) else (rg_r_t + Vector3(0.28, -0.10, 0.35))
				_solve_two_bone_ik(skel, _r_uarm, _r_larm, _r_hand, rg_r_t, ep_r)


var _mount_data: MountData = null
var _current_config: Dictionary = {}
var _gait_mode: GaitMode = GaitMode.IDLE

var _rig_root: Node3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _alive_modifier: MountAliveModifier3D = null
var _spring_sim: SpringBoneSimulator3D = null
var _mount_spring_guards: Array[Dictionary] = []
var _active_spring_bones: int = 0
var _rein_mesh_inst: MeshInstance3D = null
var _rein_mat: ShaderMaterial = null
var _rein_outline_mat: ShaderMaterial = null

var _mesh_instances: Array[MeshInstance3D] = []
var _tack_nodes: Array[Node3D] = []

var _body_mats: Array[ShaderMaterial] = []
var _body_outline_mats: Array[ShaderMaterial] = []
var _mane_mats: Array[ShaderMaterial] = []
var _mane_outline_mats: Array[ShaderMaterial] = []
var _collar_mats: Array[ShaderMaterial] = []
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
var _stirrup_l: Node3D = null
var _stirrup_r: Node3D = null
var _rein_bit_l: Node3D = null
var _rein_bit_r: Node3D = null

var _rider_visible: bool = false
var _rider_profile: PrincessProfile = null
var _rider_mount_root: Node3D = null
var _rider_char: PrincessCharacter = null
var _rider_seated_mod: RiderSeatedModifier3D = null
var _rider_ik: TwoBoneIK3D = null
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
var _steady_wind_force: Vector3 = Vector3.ZERO
var _wind_impulse: Vector3 = Vector3.ZERO
var _last_yaw: float = 0.0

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

static var _shared_tex_cache: Dictionary = {}


func _ready() -> void:
	_last_yaw = global_rotation.y


func _exit_tree() -> void:
	_unregister_spring_sim()


func _process(delta: float) -> void:
	if _rig_root == null:
		return

	var cur_yaw: float = global_rotation.y
	var angular_vel: float = 0.0
	if delta > 0.0001:
		angular_vel = clampf(angle_difference(_last_yaw, cur_yaw) / delta, -12.0, 12.0)
	_last_yaw = cur_yaw

	var tangential_force: Vector3 = Vector3(-angular_vel * 0.20, 0.0, absf(angular_vel) * 0.08)
	var total_force: Vector3 = _steady_wind_force + _wind_impulse + tangential_force
	if _spring_sim != null and is_instance_valid(_spring_sim):
		_spring_sim.set_external_force(total_force)

	_wind_impulse = _wind_impulse.lerp(Vector3.ZERO, minf(1.0, delta * 3.4))
	_sync_mount_spring_guards()
	_update_rider_rein_grips()
	_sync_rider_collision_envelope()
	var show_tack_now: bool = bool(_current_config.get("show_tack", true))
	if (not show_tack_now) or (not is_rider_visible()) or _rider_ik == null or (not is_instance_valid(_rider_ik)) or (not _rider_ik_solved_once):
		_update_catenary_reins()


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
	var pattern_style: int = clampi(int(_current_config.get("pattern_style", 0)), 0, 3)
	var pattern_color: Color = _current_config.get("pattern_color", Color(0.98, 0.96, 0.92, 1.0)) as Color
	var pattern_intensity: float = clampf(float(_current_config.get("pattern_intensity", 0.0)), 0.0, 1.0)

	var mane_root: Color = _current_config.get("mane_root", Color(0.28, 0.16, 0.12, 1.0)) as Color
	var mane_tip: Color = _current_config.get("mane_tip", Color(0.68, 0.44, 0.24, 1.0)) as Color

	var wing_primary: Color = _current_config.get("wing_primary", Color(0.96, 0.94, 0.92, 1.0)) as Color
	var wing_secondary: Color = _current_config.get("wing_secondary", Color(0.86, 0.88, 0.96, 1.0)) as Color
	var wing_tips: Color = _current_config.get("wing_tips", Color(0.92, 0.78, 0.42, 1.0)) as Color

	var eye_top: Color = _current_config.get("eye_top", Color(0.18, 0.28, 0.56, 1.0)) as Color
	var eye_bottom: Color = _current_config.get("eye_bottom", Color(0.45, 0.76, 0.98, 1.0)) as Color
	var iris_style: int = clampi(int(_current_config.get("iris_style", 0)), 0, 5)

	var accent_primary: Color = _current_config.get("accent_primary", Color(0.22, 0.18, 0.17, 1.0)) as Color
	var accent_secondary: Color = _current_config.get("accent_secondary", Color(0.95, 0.84, 0.50, 1.0)) as Color

	var show_tack: bool = bool(_current_config.get("show_tack", true))
	var tack_primary: Color = _current_config.get("tack_primary", Color(0.56, 0.13, 0.23, 1.0)) as Color
	var tack_secondary: Color = _current_config.get("tack_secondary", Color(0.22, 0.13, 0.21, 1.0)) as Color
	var tack_trim: Color = _current_config.get("tack_trim", Color(0.92, 0.78, 0.42, 1.0)) as Color

	var body_outline_col: Color = Color(0.36, 0.40, 0.56, 1.0) if (body_primary.v > 0.88 and body_primary.s < 0.14) else body_primary.darkened(0.66)
	for bm: ShaderMaterial in _body_mats:
		var has_pat_tex: bool = bm.get_shader_parameter("mount_pattern_tex") != null
		bm.set_shader_parameter("primary_color", body_primary)
		bm.set_shader_parameter("secondary_color", body_secondary)
		bm.set_shader_parameter("trim_color", body_trim)
		bm.set_shader_parameter("use_mount_pattern", has_pat_tex and pattern_style > 0 and pattern_intensity > 0.001)
		bm.set_shader_parameter("mount_pattern_style", pattern_style)
		bm.set_shader_parameter("mount_pattern_color", pattern_color)
		bm.set_shader_parameter("mount_pattern_intensity", pattern_intensity)
	for om: ShaderMaterial in _body_outline_mats:
		om.set_shader_parameter("outline_color", body_outline_col)

	var mane_tip_lum: float = mane_tip.r * 0.299 + mane_tip.g * 0.587 + mane_tip.b * 0.114
	var mane_outline_col: Color = Color(0.44, 0.48, 0.64, 1.0) if mane_tip_lum > 0.74 else mane_tip.darkened(0.48)
	for mm: ShaderMaterial in _mane_mats:
		mm.set_shader_parameter("hair_root_color", mane_root)
		mm.set_shader_parameter("hair_tip_color", mane_tip)
	var collar_root_col: Color = body_secondary.darkened(0.28).lerp(body_primary, 0.24)
	for cm: ShaderMaterial in _collar_mats:
		cm.set_shader_parameter("hair_root_color", collar_root_col)
		cm.set_shader_parameter("hair_tip_color", body_secondary)
	for om: ShaderMaterial in _mane_outline_mats:
		om.set_shader_parameter("outline_color", mane_outline_col)

	var wing_outline_col: Color = wing_primary.darkened(0.58)
	for wm: ShaderMaterial in _wing_mats:
		wm.set_shader_parameter("primary_color", wing_primary)
		wm.set_shader_parameter("secondary_color", wing_secondary)
		wm.set_shader_parameter("trim_color", wing_tips)
	for om: ShaderMaterial in _wing_outline_mats:
		om.set_shader_parameter("outline_color", wing_outline_col)

	var accent_outline_col: Color = accent_primary.darkened(0.65)
	for am: ShaderMaterial in _accent_mats:
		am.set_shader_parameter("primary_color", accent_primary)
		am.set_shader_parameter("secondary_color", accent_secondary)
		am.set_shader_parameter("trim_color", accent_secondary.lightened(0.28))
	for om: ShaderMaterial in _accent_outline_mats:
		om.set_shader_parameter("outline_color", accent_outline_col)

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
	for om: ShaderMaterial in _tack_outline_mats:
		om.set_shader_parameter("outline_color", tack_outline_col)

	for tn: Node3D in _tack_nodes:
		if is_instance_valid(tn):
			tn.visible = show_tack
	if _rein_mat != null:
		_rein_mat.set_shader_parameter("base_tint", tack_primary)
	if _rein_outline_mat != null:
		_rein_outline_mat.set_shader_parameter("outline_color", tack_primary.darkened(0.66))
	if _rein_mesh_inst != null and is_instance_valid(_rein_mesh_inst):
		_rein_mesh_inst.visible = show_tack

	_sync_atmosphere_to_materials()
	_update_catenary_reins()
	config_applied.emit(_current_config)


func set_gait_mode(mode: GaitMode) -> void:
	_gait_mode = mode
	if _anim_player != null:
		var target_name: String = GAIT_ANIM_NAMES[clampi(int(mode), 0, GAIT_ANIM_NAMES.size() - 1)]
		var resolved: StringName = _resolve_animation_name(target_name)
		if not resolved.is_empty():
			_anim_player.play(resolved, 0.25)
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
	if not is_rider_visible():
		_update_catenary_reins()
		return
	if _skeleton != null and _skeleton.is_inside_tree():
		_skeleton.force_update_all_bone_transforms()
	_update_rider_rein_grips()
	if _rider_char != null and _rider_char.appearance != null:
		var r_skel: Skeleton3D = _rider_char.appearance.get_skeleton()
		if r_skel != null and r_skel.is_inside_tree():
			if _rider_seated_mod != null and is_instance_valid(_rider_seated_mod):
				_rider_seated_mod._process_modification_with_delta(1.0 / 60.0)
			r_skel.force_update_all_bone_transforms()
	_sync_rider_collision_envelope()
	_prev_rein_bl = Vector3(999.0, 999.0, 999.0)
	_prev_rein_br = Vector3(999.0, 999.0, 999.0)
	_update_catenary_reins()
	if _rider_char != null and is_instance_valid(_rider_char):
		_rider_char.set_wind_vector(_steady_wind_mps, _steady_wind_horiz_deg, _steady_wind_vert_deg)


func is_rider_visible() -> bool:
	return _rider_visible and _rider_char != null and is_instance_valid(_rider_char)


func get_rider_character() -> PrincessCharacter:
	return _rider_char


func set_wind_vector(strength_mps: float, horiz_deg: float, vert_deg: float) -> void:
	_steady_wind_mps = clampf(strength_mps, 0.0, 28.0)
	_steady_wind_horiz_deg = clampf(horiz_deg, -180.0, 180.0)
	_steady_wind_vert_deg = clampf(vert_deg, -45.0, 45.0)
	var h_rad: float = deg_to_rad(_steady_wind_horiz_deg)
	var v_rad: float = deg_to_rad(_steady_wind_vert_deg)
	var dir_local: Vector3 = Vector3(sin(h_rad) * cos(v_rad), sin(v_rad), -cos(h_rad) * cos(v_rad))
	_steady_wind_force = dir_local * (_steady_wind_mps * 0.14)
	if _rider_char != null and is_instance_valid(_rider_char):
		_rider_char.set_wind_vector(_steady_wind_mps, _steady_wind_horiz_deg, _steady_wind_vert_deg)


func trigger_wind_gust(strength: float = 1.0) -> void:
	var s: float = clampf(strength, 0.1, 3.0)
	_wind_impulse += Vector3(1.6 * s, 0.35 * s, -2.2 * s)
	if _alive_modifier != null:
		_alive_modifier.wind_gust_energy = clampf(_alive_modifier.wind_gust_energy + s, 0.0, 2.5)
	if _rider_char != null and is_instance_valid(_rider_char):
		_rider_char.apply_wind_gust(Vector3(1.4 * s, 0.25 * s, -1.8 * s))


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


func get_mount_data() -> MountData:
	return _mount_data


func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_animation_player() -> AnimationPlayer:
	return _anim_player


func get_alive_modifier() -> MountAliveModifier3D:
	return _alive_modifier


func set_frozen_for_turntable(frozen: bool) -> void:
	if _alive_modifier != null and is_instance_valid(_alive_modifier):
		_alive_modifier.frozen_for_turntable = frozen
		_alive_modifier.active = not frozen
		if frozen:
			_alive_modifier.reset_procedural_state()


func get_active_spring_bone_count() -> int:
	return _active_spring_bones


func _clear_current_mount() -> void:
	_despawn_rider()
	_unregister_spring_sim()
	_spring_sim = null
	_mount_spring_guards.clear()
	_alive_modifier = null
	_active_spring_bones = 0
	if _rein_mesh_inst != null and is_instance_valid(_rein_mesh_inst):
		if _rein_mesh_inst.get_parent() != null:
			_rein_mesh_inst.get_parent().remove_child(_rein_mesh_inst)
		_rein_mesh_inst.queue_free()
	_rein_mesh_inst = null
	_rein_mat = null
	_rein_outline_mat = null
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
	var ilm_tex: Texture2D = _resolve_mount_mask("res://assets/mounts/masks/%s_ilm_rgba.png" % String(_mount_data.id))
	var lion_body_detail_tex: Texture2D = _get_cached_tex(LION_BODY_DETAIL_TEX_PATH)
	var lion_mane_detail_tex: Texture2D = _get_cached_tex(LION_MANE_DETAIL_TEX_PATH)
	var equine_mane_detail_tex: Texture2D = _get_cached_tex(EQUINE_MANE_DETAIL_TEX_PATH)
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

	for mi: MeshInstance3D in _mesh_instances:
		if mi.mesh == null:
			continue
		var mi_name_l: String = mi.name.to_lower()
		var is_tack_mesh: bool = mi_name_l.contains("mount_tack") or mi_name_l == "tack"
		var is_collar_mesh: bool = mi_name_l.contains("collar")
		var is_mane_mesh: bool = mi_name_l.contains("mane") or mi_name_l.contains("tail_plume") or is_collar_mesh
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
				im.set_shader_parameter("iris_radius_scale", 1.38)
				mi.set_surface_override_material(surf_i, im)
				_iris_mats.append(im)
				continue

			if mat_name_l.contains("eye_sclera") or mat_name_l.contains("sclera"):
				var sm: ShaderMaterial = ShaderMaterial.new()
				sm.shader = sclera_shader
				if imported_tex != null:
					sm.set_shader_parameter("albedo_tex", imported_tex)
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

			var omat: ShaderMaterial = null
			if outline_shader != null:
				omat = ShaderMaterial.new()
				omat.shader = outline_shader
				omat.set_shader_parameter("use_vertex_color_normal", true)
				omat.set_shader_parameter("outline_width", 0.0026)

			if mat_name_l.contains("mane") or is_mane_mesh:
				var is_draconic_frill: bool = id_l.contains("wyvern") or id_l.contains("dragon")
				var is_collar_surf: bool = is_collar_mesh or mat_name_l.contains("collar")
				if is_mane_mesh and (not mi_name_l.contains("body")):
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				smat.set_shader_parameter("is_hair", true)
				smat.set_shader_parameter("use_seamfree_fur_detail", not is_draconic_frill)
				smat.set_shader_parameter("use_hair_flow", false)
				smat.set_shader_parameter("hair_sheen_intensity", 0.08)
				smat.set_shader_parameter("velvet_sheen", 0.04)
				var is_griffin_undercoat: bool = (id_l.contains("griffin") and (not is_collar_surf) and (not mi_name_l.contains("mane"))) or (mi_name_l.contains("body") and mat_name_l.contains("mane"))
				if is_griffin_undercoat:
					smat.set_shader_parameter("use_seamfree_fur_detail", false)
				var mane_det: Texture2D = null
				if (not is_draconic_frill) and (not is_griffin_undercoat):
					if id_l.contains("lion"):
						mane_det = lion_mane_detail_tex if lion_mane_detail_tex != null else equine_mane_detail_tex
					elif is_collar_surf or id_l.contains("griffin"):
						mane_det = fur_collar_detail_tex
					else:
						mane_det = equine_mane_detail_tex
				if mane_det != null:
					smat.set_shader_parameter("albedo_tex", mane_det)
				elif is_griffin_undercoat:
					smat.set_shader_parameter("use_seamfree_fur_detail", false)
				# Open/thin double-sided Tripo fur/mane shells (`cull_disabled`) expose backfaces on lock undersides & V-spikes;
				# only attach `cull_front` inverted-hull outline pass on closed manifold draconic dorsal fins (`is_draconic_frill`),
				# letting `anime_screen_crease.gdshader` draw clean screen-space silhouettes on sculpted fur/manes with zero dark backface triangles!
				if omat != null and is_draconic_frill:
					omat.set_shader_parameter("use_vertex_color_normal", true)
					omat.set_shader_parameter("outline_width", 0.0012)
					smat.next_pass = omat
					_mane_outline_mats.append(omat)
				if is_collar_surf and (not id_l.contains("griffin")):
					_collar_mats.append(smat)
				else:
					_mane_mats.append(smat)
			elif mat_name_l.contains("wing"):
				var wm_tex: Texture2D = wing_mask_tex if wing_mask_tex != null else imported_tex
				smat.set_shader_parameter("use_palette_mask", wm_tex != null)
				if wm_tex != null:
					smat.set_shader_parameter("palette_mask_tex", wm_tex)
				smat.set_shader_parameter("wing_translucency_strength", 0.85)
				smat.set_shader_parameter("scale_sheen_intensity", 0.35)
				var is_feathered_wing: bool = (
					id_l.contains("pegasus")
					or id_l.contains("griffin")
					or id_l.contains("alicorn")
				)
				if omat != null:
					omat.set_shader_parameter("outline_width", 0.0014 if is_feathered_wing else 0.0020)
					smat.next_pass = omat
					_wing_outline_mats.append(omat)
				_wing_mats.append(smat)
			elif mat_name_l.contains("teeth") or mat_name_l.contains("fang"):
				smat.set_shader_parameter("base_tint", Color(0.98, 0.95, 0.88, 1.0))
				smat.set_shader_parameter("use_palette_mask", false)
				smat.set_shader_parameter("use_mount_pattern", false)
				if omat != null:
					omat.set_shader_parameter("outline_width", 0.0012)
					omat.set_shader_parameter("outline_color", Color(0.26, 0.16, 0.16, 1.0))
					smat.next_pass = omat
				_teeth_mats.append(smat)
			elif mat_name_l.contains("oral"):
				smat.set_shader_parameter("base_tint", Color(0.46, 0.11, 0.16, 1.0))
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
				smat.set_shader_parameter("scale_sheen_intensity", 0.45)
				if omat != null:
					omat.set_shader_parameter("outline_width", 0.0020)
					smat.next_pass = omat
					_accent_outline_mats.append(omat)
				_accent_mats.append(smat)
			elif mat_name_l.contains("tack") or is_tack_mesh:
				var tack_mask: Texture2D = _get_cached_tex(TACK_MASK_TEX_PATH)
				if tack_mask == null:
					tack_mask = _resolve_mount_mask("res://assets/mounts/masks/%s_tack_mask.png" % String(_mount_data.id))
				if tack_mask == null:
					tack_mask = imported_tex
				smat.set_shader_parameter("use_palette_mask", tack_mask != null)
				if tack_mask != null:
					smat.set_shader_parameter("palette_mask_tex", tack_mask)
				smat.set_shader_parameter("is_tack_gold_matcap", true)
				smat.set_shader_parameter("scale_sheen_intensity", 0.32)
				if omat != null:
					omat.set_shader_parameter("outline_width", 0.0018)
					smat.next_pass = omat
					_tack_outline_mats.append(omat)
				_tack_mats.append(smat)
			else:
				# Primary body surface (mat_mount_body)
				var bm_tex: Texture2D = body_mask_tex if body_mask_tex != null else imported_tex
				if id_l.contains("lion") and lion_body_detail_tex != null:
					smat.set_shader_parameter("albedo_tex", lion_body_detail_tex)
				smat.set_shader_parameter("use_palette_mask", bm_tex != null)
				if bm_tex != null:
					smat.set_shader_parameter("palette_mask_tex", bm_tex)
				smat.set_shader_parameter("use_mount_pattern", pattern_tex != null)
				if pattern_tex != null:
					smat.set_shader_parameter("mount_pattern_tex", pattern_tex)
				smat.set_shader_parameter("use_ilm_tex", ilm_tex != null)
				if ilm_tex != null:
					smat.set_shader_parameter("ilm_tex", ilm_tex)
				smat.set_shader_parameter("disable_fur_pearl_ring", true)
				if is_furry_species:
					smat.set_shader_parameter("velvet_sheen", 0.05)
				else:
					smat.set_shader_parameter("velvet_sheen", 0.08)
				smat.set_shader_parameter("scale_sheen_intensity", body_sheen)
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
	_skeleton.add_child(_alive_modifier)


func _setup_spring_simulator() -> void:
	if _skeleton == null:
		return
	var chains: Array[Dictionary] = []
	chains.append_array(_discover_dynamic_chains(_skeleton, "ManeDyn_"))
	chains.append_array(_discover_dynamic_chains(_skeleton, "TailDyn_"))
	if chains.is_empty():
		return

	_spring_sim = SpringBoneSimulator3D.new()
	_spring_sim.name = "MountSpringSimulator"
	_skeleton.add_child(_spring_sim)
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


func _spawn_rider(prof: PrincessProfile) -> void:
	_despawn_rider()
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
	_rider_char.apply_profile(prof)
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
		var seat_z_off: float = 0.015
		if mid_s == "mount_wyvern" or mid_s == "mount_dragon":
			seat_y_off = 0.075
			seat_z_off = 0.015
		elif mid_s == "mount_lion":
			seat_y_off = 0.072
			seat_z_off = -0.015
		elif mid_s == "mount_griffin":
			seat_y_off = 0.072
			seat_z_off = 0.010
		elif mid_s == "mount_pegasus" or mid_s == "mount_alicorn":
			seat_y_off = 0.070
			seat_z_off = 0.015
		if _gait_mode == GaitMode.MOVE_FAST or _gait_mode == GaitMode.SIGNATURE:
			seat_y_off += 0.035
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
	var adaptive_splay: float = clampf(lerpf(60.0, 72.0, (stirrup_span - 0.42) / 0.42), 60.0, 72.0)
	if mid_s == "mount_wyvern":
		_rider_seated_mod.thigh_splay_deg = 42.0
		_rider_seated_mod.thigh_pitch_deg = 38.0
		_rider_seated_mod.knee_bend_deg = -62.0
		_rider_seated_mod.knee_counter_roll = 0.48
		_rider_seated_mod.forward_lean_deg = 10.0
	elif mid_s == "mount_dragon":
		_rider_seated_mod.thigh_splay_deg = 46.0
		_rider_seated_mod.thigh_pitch_deg = 50.0
		_rider_seated_mod.knee_bend_deg = -74.0
		_rider_seated_mod.knee_counter_roll = 0.42
		_rider_seated_mod.forward_lean_deg = 10.0
	elif mid_s == "mount_alicorn":
		_rider_seated_mod.thigh_splay_deg = 36.0
		_rider_seated_mod.thigh_pitch_deg = 32.0
		_rider_seated_mod.knee_bend_deg = -54.0
		_rider_seated_mod.knee_counter_roll = 0.55
		_rider_seated_mod.forward_lean_deg = 8.0
	elif mid_s == "mount_griffin":
		_rider_seated_mod.thigh_splay_deg = 50.0
		_rider_seated_mod.thigh_pitch_deg = 52.0
		_rider_seated_mod.knee_bend_deg = -74.0
		_rider_seated_mod.knee_counter_roll = 0.36
		_rider_seated_mod.forward_lean_deg = 8.0
	elif mid_s == "mount_pegasus":
		_rider_seated_mod.thigh_splay_deg = 36.0
		_rider_seated_mod.thigh_pitch_deg = 32.0
		_rider_seated_mod.knee_bend_deg = -54.0
		_rider_seated_mod.knee_counter_roll = 0.55
		_rider_seated_mod.forward_lean_deg = 8.0
	elif mid_s == "mount_lion":
		_rider_seated_mod.thigh_splay_deg = 74.0
		_rider_seated_mod.thigh_pitch_deg = 56.0
		_rider_seated_mod.knee_bend_deg = -76.0
		_rider_seated_mod.knee_counter_roll = 0.20
		_rider_seated_mod.forward_lean_deg = 7.0
	else:
		_rider_seated_mod.thigh_splay_deg = adaptive_splay
		_rider_seated_mod.thigh_pitch_deg = 50.0
		_rider_seated_mod.knee_bend_deg = -74.0
		_rider_seated_mod.knee_counter_roll = 0.30
		_rider_seated_mod.forward_lean_deg = 7.0
	r_skel.add_child(_rider_seated_mod)

	# Facing -Z in _rider_mount_root space: Left = -X, Right = +X, Forward = -Z, Back = +Z
	# Splay knee poles cleanly outward (+X/-X) so analytical 2-bone IK knees ride OUTSIDE full-width Option S1 saddle flaps while boots stay flat on Stirrup_L/R!
	var knee_pole_x: float = maxf(0.56, stirrup_span * 1.05)
	var knee_pole_l: Marker3D = Marker3D.new()
	knee_pole_l.name = "KneePole_L"
	knee_pole_l.position = Vector3(-knee_pole_x, -0.10, -0.34)
	_rider_mount_root.add_child(knee_pole_l)

	var knee_pole_r: Marker3D = Marker3D.new()
	knee_pole_r.name = "KneePole_R"
	knee_pole_r.position = Vector3(knee_pole_x, -0.10, -0.34)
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
	_rider_seated_mod.stirrup_l_node = _stirrup_l
	_rider_seated_mod.stirrup_r_node = _stirrup_r
	_rider_seated_mod.rein_grip_l_node = _rein_grip_l
	_rider_seated_mod.rein_grip_r_node = _rein_grip_r
	_rider_seated_mod.knee_pole_l_node = knee_pole_l
	_rider_seated_mod.knee_pole_r_node = knee_pole_r
	_rider_seated_mod.elbow_pole_l_node = elbow_pole_l
	_rider_seated_mod.elbow_pole_r_node = elbow_pole_r
	_rider_ik = null

	# Phase C2 (Alt M2): Ensure cloth & hair SkeletonModifier3D nodes evaluate AFTER RiderSeatedModifier3D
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
	_update_catenary_reins()


func _update_rider_rein_grips() -> void:
	if _rider_mount_root == null or not _rider_mount_root.is_inside_tree():
		return
	var rig_scale: float = _rider_char.get_rig_root().scale.y if (_rider_char != null and _rider_char.get_rig_root() != null) else 1.0
	if _rider_seated_mod != null and is_instance_valid(_rider_seated_mod):
		_rider_seated_mod.rig_scale = rig_scale
	var base_l: Vector3 = Vector3(-0.17, 0.16, -0.30) * rig_scale
	var base_r: Vector3 = Vector3(0.17, 0.16, -0.30) * rig_scale
	var inv_root: Transform3D = _rider_mount_root.global_transform.affine_inverse()
	if _rein_grip_l != null and is_instance_valid(_rein_grip_l):
		if _rein_bit_l != null and _rein_bit_l.is_inside_tree():
			var bit_l_local: Vector3 = inv_root * _rein_bit_l.global_position
			var dir_l: Vector3 = (bit_l_local - base_l)
			var offset_l: Vector3 = dir_l.limit_length(0.12) * 0.28
			_rein_grip_l.position = base_l + offset_l
		else:
			_rein_grip_l.position = base_l
	if _rein_grip_r != null and is_instance_valid(_rein_grip_r):
		if _rein_bit_r != null and _rein_bit_r.is_inside_tree():
			var bit_r_local: Vector3 = inv_root * _rein_bit_r.global_position
			var dir_r: Vector3 = (bit_r_local - base_r)
			var offset_r: Vector3 = dir_r.limit_length(0.12) * 0.28
			_rein_grip_r.position = base_r + offset_r
		else:
			_rein_grip_r.position = base_r


func _despawn_rider() -> void:
	if _rider_char != null and is_instance_valid(_rider_char):
		if _rider_char.appearance != null:
			var r_skel: Skeleton3D = _rider_char.appearance.get_skeleton()
			if r_skel != null and r_skel.skeleton_updated.is_connected(_on_rider_skeleton_updated):
				r_skel.skeleton_updated.disconnect(_on_rider_skeleton_updated)
		_rider_char.set_mounted_collision_envelope(false, PackedVector3Array(), PackedVector3Array(), PackedFloat32Array())
	_rider_ik = null
	_rider_ik_solved_once = false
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
	var cap3_a: Vector3 = seat_ws - fwd_ws * 0.20 - right_ws * 0.08
	var cap3_b: Vector3 = seat_ws - fwd_ws * 0.20 + right_ws * 0.08
	var cap3_r: float = 0.145
	if is_winged:
		var wsl_i: int = _skeleton.find_bone("WingShoulder_L")
		var wsr_i: int = _skeleton.find_bone("WingShoulder_R")
		var wel_i: int = _skeleton.find_bone("WingElbow_L")
		var wer_i: int = _skeleton.find_bone("WingElbow_R")
		if wsl_i >= 0 and wsr_i >= 0:
			var wl_p: Vector3 = skel_xf * _skeleton.get_bone_global_pose(wsl_i).origin
			var wr_p: Vector3 = skel_xf * _skeleton.get_bone_global_pose(wsr_i).origin
			if wel_i >= 0 and wer_i >= 0:
				wl_p = wl_p.lerp(skel_xf * _skeleton.get_bone_global_pose(wel_i).origin, 0.35)
				wr_p = wr_p.lerp(skel_xf * _skeleton.get_bone_global_pose(wer_i).origin, 0.35)
			cap3_a = wl_p - Vector3(0.0, 0.04, 0.0)
			cap3_b = wr_p - Vector3(0.0, 0.04, 0.0)
			cap3_r = 0.255
	var caps_a: PackedVector3Array = PackedVector3Array([
		p_pelvis + Vector3(0.0, 0.010, 0.0),
		seat_ws - fwd_ws * 0.16 - Vector3(0.0, 0.245, 0.0),
		cap3_a - Vector3(0.0, 0.055, 0.0),
		p_neck1,
	])
	var caps_b: PackedVector3Array = PackedVector3Array([
		p_chest + Vector3(0.0, 0.010, 0.0),
		seat_ws + fwd_ws * 0.18 - Vector3(0.0, 0.245, 0.0),
		cap3_b - Vector3(0.0, 0.055, 0.0),
		p_neck2,
	])
	var caps_r: PackedFloat32Array = PackedFloat32Array([0.242 if is_winged else 0.224, 0.205, minf(cap3_r, 0.195), 0.205])

	# Append 4 live anatomical haunch (RearThigh -> RearShin) & fore-shoulder (FrontThigh -> FrontShin) capsules
	# so Continuum Planar-DAT skirts & coats ride cleanly above pumping hindquarters & shoulders during 60 FPS gallop!
	var limb_pairs: Array[Array] = [
		["RearThigh_L", "RearShin_L", 0.188, -right_ws * 0.16, p_pelvis],
		["RearThigh_R", "RearShin_R", 0.188, right_ws * 0.16, p_pelvis],
		["FrontThigh_L", "FrontShin_L", 0.172, -right_ws * 0.15, p_chest],
		["FrontThigh_R", "FrontShin_R", 0.172, right_ws * 0.15, p_chest],
	]
	for lp: Array in limb_pairs:
		var bi_a: int = _skeleton.find_bone(String(lp[0]))
		var bi_b: int = _skeleton.find_bone(String(lp[1]))
		var rad_l: float = float(lp[2])
		var lat_off: Vector3 = lp[3] as Vector3
		var fb_root: Vector3 = lp[4] as Vector3
		var pa_l: Vector3 = (skel_xf * _skeleton.get_bone_global_pose(bi_a).origin) if bi_a >= 0 else (fb_root + lat_off)
		var pb_l: Vector3 = (skel_xf * _skeleton.get_bone_global_pose(bi_b).origin) if bi_b >= 0 else (pa_l - Vector3(0.0, 0.34, 0.0))
		caps_a.append(pa_l + Vector3(0.0, 0.03, 0.0))
		caps_b.append(pa_l.lerp(pb_l, 0.85))
		caps_r.append(rad_l)

	_rider_char.set_mounted_collision_envelope(true, caps_a, caps_b, caps_r)


func _ensure_clothed_rider_profile(in_prof: PrincessProfile) -> PrincessProfile:
	var prof: PrincessProfile = in_prof if in_prof != null else PrincessProfile.new()
	if not prof.get_equipped_item("BOTTOM").is_empty() or not prof.get_equipped_item("MID_TOP").is_empty():
		return prof
	var clothed: PrincessProfile = PrincessProfile.from_dict(prof.to_dict())
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb != null and wdb.has_method("get_garments_by_slot"):
		var inners: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.INNER_TOP)
		if not inners.is_empty():
			clothed.set_equipped_item("INNER_TOP", (inners[0] as GarmentData).id)
		var mids: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.MID_TOP)
		if not mids.is_empty():
			clothed.set_equipped_item("MID_TOP", (mids[0] as GarmentData).id)
		var outers: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.OUTER_COAT)
		if not outers.is_empty():
			clothed.set_equipped_item("OUTER_COAT", (outers[0] as GarmentData).id)
		var bottoms: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.BOTTOM)
		if not bottoms.is_empty():
			var pick_b: StringName = &""
			# Prefer tailored equestrian riding breeches > skort > trousers > shorts (zero wide flared hem slicing wings!)
			for kw: String in ["breeches", "skort", "trousers", "shorts", "bloomers", "pleat"]:
				if not pick_b.is_empty():
					break
				for gv: Variant in bottoms:
					var gd: GarmentData = gv as GarmentData
					if gd == null:
						continue
					var gidl: String = String(gd.id).to_lower()
					if gidl.contains("ballgown"):
						continue
					if gidl.contains(kw):
						pick_b = gd.id
						break
			if pick_b.is_empty():
				for gv: Variant in bottoms:
					var gd: GarmentData = gv as GarmentData
					if gd != null and not String(gd.id).to_lower().contains("ballgown"):
						pick_b = gd.id
						break
			if pick_b.is_empty():
				pick_b = (bottoms[0] as GarmentData).id
			clothed.set_equipped_item("BOTTOM", pick_b)
		var shoes: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.SHOES)
		if not shoes.is_empty():
			clothed.set_equipped_item("SHOES", (shoes[0] as GarmentData).id)
	return clothed


func _ensure_rein_mesh_node() -> void:
	if _rein_mesh_inst != null and is_instance_valid(_rein_mesh_inst):
		return
	var uber_sh: Shader = ResourceLoader.load(UBER_SHADER_PATH) as Shader
	var out_sh: Shader = ResourceLoader.load(OUTLINE_SHADER_PATH) as Shader
	_rein_mat = ShaderMaterial.new()
	_rein_mat.shader = uber_sh
	var tack_prim: Color = _current_config.get("tack_primary", Color(0.56, 0.13, 0.23, 1.0)) as Color
	_rein_mat.set_shader_parameter("base_tint", tack_prim)
	_rein_mat.set_shader_parameter("use_palette_mask", false)
	_rein_mat.set_shader_parameter("velvet_sheen", 0.05)
	if out_sh != null:
		_rein_outline_mat = ShaderMaterial.new()
		_rein_outline_mat.shader = out_sh
		_rein_outline_mat.set_shader_parameter("outline_color", tack_prim.darkened(0.66))
		_rein_outline_mat.set_shader_parameter("outline_width", 0.0011)
		_rein_mat.next_pass = _rein_outline_mat
	_rein_mesh_inst = MeshInstance3D.new()
	_rein_mesh_inst.name = "MountCatenaryReins"
	_rein_mesh_inst.material_override = _rein_mat
	_rein_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rein_mesh_inst)


func _update_catenary_reins() -> void:
	if _rig_root == null or not is_inside_tree():
		return
	var show_tack: bool = bool(_current_config.get("show_tack", true))
	if (not show_tack) or (not is_rider_visible()):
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
	if _rider_ik != null and is_instance_valid(_rider_ik) and not _rider_ik_solved_once:
		if _rein_grip_l != null and _rein_grip_l.is_inside_tree():
			hand_l = inv_self * _rein_grip_l.global_position
		if _rein_grip_r != null and _rein_grip_r.is_inside_tree():
			hand_r = inv_self * _rein_grip_r.global_position
	else:
		if lmid_i >= 0:
			hand_l = inv_self * (r_skel.global_transform * r_skel.get_bone_global_pose(lmid_i).origin)
		elif lh_i >= 0:
			var gp_l: Transform3D = r_skel.get_bone_global_pose(lh_i)
			hand_l = inv_self * (r_skel.global_transform * (gp_l.origin + gp_l.basis.y * 0.045))
		if rmid_i >= 0:
			hand_r = inv_self * (r_skel.global_transform * r_skel.get_bone_global_pose(rmid_i).origin)
		elif rh_i >= 0:
			var gp_r: Transform3D = r_skel.get_bone_global_pose(rh_i)
			hand_r = inv_self * (r_skel.global_transform * (gp_r.origin + gp_r.basis.y * 0.045))
	if bit_l.distance_squared_to(hand_r) + bit_r.distance_squared_to(hand_l) < bit_l.distance_squared_to(hand_l) + bit_r.distance_squared_to(hand_r):
		var tmp_h: Vector3 = hand_l
		hand_l = hand_r
		hand_r = tmp_h

	# Skip CPU/GPU ArrayMesh allocation if all 4 endpoints moved < 2.5 mm since last commit!
	if _rein_mesh_inst.mesh != null and bit_l.distance_squared_to(_prev_rein_bl) < 0.000006 and bit_r.distance_squared_to(_prev_rein_br) < 0.000006 and hand_l.distance_squared_to(_prev_rein_hl) < 0.000006 and hand_r.distance_squared_to(_prev_rein_hr) < 0.000006:
		return
	_prev_rein_bl = bit_l
	_prev_rein_br = bit_r
	_prev_rein_hl = hand_l
	_prev_rein_hr = hand_r

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if _rein_mat != null:
		st.set_material(_rein_mat)
	var mid_l: String = String(_mount_data.id).to_lower() if _mount_data != null else ""
	var neck_clear_x: float = 0.148
	if mid_l.contains("lion") or mid_l.contains("dragon"):
		neck_clear_x = 0.195
	elif mid_l.contains("griffin") or mid_l.contains("wyvern"):
		neck_clear_x = 0.160
	var sgn_l: float = -1.0 if (bit_l.x + hand_l.x) < 0.0 else 1.0
	var sgn_r: float = -sgn_l
	var p1_l: Vector3 = bit_l.lerp(hand_l, 0.34) + Vector3(sgn_l * neck_clear_x, -0.018, 0.0)
	var p2_l: Vector3 = bit_l.lerp(hand_l, 0.72) + Vector3(sgn_l * 0.115, -0.022, 0.0)
	var p1_r: Vector3 = bit_r.lerp(hand_r, 0.34) + Vector3(sgn_r * neck_clear_x, -0.018, 0.0)
	var p2_r: Vector3 = bit_r.lerp(hand_r, 0.72) + Vector3(sgn_r * 0.115, -0.022, 0.0)
	_append_catenary_ribbon(st, bit_l, p1_l, p2_l, hand_l, 0.0072, 0.016)
	_append_catenary_ribbon(st, bit_r, p1_r, p2_r, hand_r, 0.0072, 0.016)
	_append_catenary_ribbon(st, hand_l, hand_l.lerp(hand_r, 0.33) + Vector3(0.0, -0.022, 0.0), hand_l.lerp(hand_r, 0.67) + Vector3(0.0, -0.022, 0.0), hand_r, 0.0062, 0.010)
	st.index()
	_rein_mesh_inst.mesh = st.commit()


static func _append_catenary_ribbon(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	rad: float,
	sag: float
) -> void:
	var n_st: int = 16
	var n_seg: int = 6
	var rings_p: Array[PackedVector3Array] = []
	var rings_n: Array[PackedVector3Array] = []
	for i: int in range(n_st):
		var t: float = float(i) / float(n_st - 1)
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
		var up_v: Vector3 = side_v.cross(tang).normalized()
		var rp: PackedVector3Array = PackedVector3Array()
		var rn: PackedVector3Array = PackedVector3Array()
		rp.resize(n_seg)
		rn.resize(n_seg)
		for k: int in range(n_seg):
			var ang: float = TAU * float(k) / float(n_seg)
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			rn[k] = (side_v * ca + up_v * sa).normalized()
			rp[k] = pt + side_v * (ca * rad * 1.25) + up_v * (sa * rad * 0.65)
		rings_p.append(rp)
		rings_n.append(rn)
	for i: int in range(n_st - 1):
		var ra: PackedVector3Array = rings_p[i]
		var na: PackedVector3Array = rings_n[i]
		var rb: PackedVector3Array = rings_p[i + 1]
		var nb: PackedVector3Array = rings_n[i + 1]
		for k: int in range(n_seg):
			var kn: int = (k + 1) % n_seg
			st.set_normal(na[k]); st.add_vertex(ra[k])
			st.set_normal(na[kn]); st.add_vertex(ra[kn])
			st.set_normal(nb[kn]); st.add_vertex(rb[kn])
			st.set_normal(na[k]); st.add_vertex(ra[k])
			st.set_normal(nb[kn]); st.add_vertex(rb[kn])
			st.set_normal(nb[k]); st.add_vertex(rb[k])


func _detect_mount_forward_sign() -> float:
	if _skeleton == null:
		return 1.0
	var head_idx: int = _skeleton.find_bone("Head")
	var pelvis_idx: int = _skeleton.find_bone("Pelvis")
	if head_idx >= 0 and pelvis_idx >= 0:
		var dz: float = _skeleton.get_bone_global_rest(head_idx).origin.z - _skeleton.get_bone_global_rest(pelvis_idx).origin.z
		return 1.0 if dz >= 0.0 else -1.0
	return 1.0


func _sync_atmosphere_to_materials() -> void:
	var all_groups: Array[Array] = [_body_mats, _mane_mats, _collar_mats, _wing_mats, _accent_mats, _tack_mats, _teeth_mats, _oral_mats]
	for g_idx: int in range(all_groups.size()):
		var group: Array = all_groups[g_idx]
		var is_mane_group: bool = (g_idx == 1 or g_idx == 2)
		var eff_rim: float = minf(_atmo_rim_intensity, 0.10) if is_mane_group else _atmo_rim_intensity
		for m: Variant in group:
			var sm: ShaderMaterial = m as ShaderMaterial
			if sm == null:
				continue
			sm.set_shader_parameter("backlight_rim_intensity", eff_rim)
			sm.set_shader_parameter("backlight_rim_color", _atmo_rim_color)
			sm.set_shader_parameter("shadow_depth", _atmo_shadow_depth)
			sm.set_shader_parameter("shadow_color", _atmo_shadow_color)
			sm.set_shader_parameter("dapple_intensity", _atmo_dapple_intensity)
			sm.set_shader_parameter("dapple_offset", _atmo_dapple_offset)
			sm.set_shader_parameter("theatrical_twilight_mode", _atmo_theatrical_twilight)
			sm.set_shader_parameter("hemi_sky_color", _atmo_hemi_sky)
			sm.set_shader_parameter("hemi_ground_color", _atmo_hemi_ground)
	if _rein_mat != null:
		_rein_mat.set_shader_parameter("backlight_rim_intensity", _atmo_rim_intensity)
		_rein_mat.set_shader_parameter("backlight_rim_color", _atmo_rim_color)
		_rein_mat.set_shader_parameter("shadow_depth", _atmo_shadow_depth)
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
		var cur: int = i
		var chain_len: int = 1
		while children_map.has(cur):
			var kids: PackedInt32Array = children_map[cur]
			var next_dyn: int = -1
			for k: int in kids:
				if skel.get_bone_name(k).begins_with(prefix):
					next_dyn = k
					break
			if next_dyn < 0:
				break
			cur = next_dyn
			chain_len += 1
		chains.append({"root": i, "end": cur, "count": chain_len, "is_mane": is_mane})
	return chains
