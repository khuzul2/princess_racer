class_name WingClearanceModifier3D
extends SkeletonModifier3D

# Architecture §4.1: Asymmetric inside-wing wall-guard tuck (2 lightweight lateral Jolt probes)
# plus high-speed dive wing-sweep fold on the 5 Sky-Wing Flying Mounts.

var host_body: CollisionObject3D = null
var wingspan_m: float = 4.4
var dive_fold_target: float = 0.0
var is_flying: bool = false

var _left_tuck: float = 0.0
var _right_tuck: float = 0.0
var _dive_fold: float = 0.0

var _cached_skel_id: int = 0
var _l_sh: int = -1
var _r_sh: int = -1
var _l_el: int = -1
var _r_el: int = -1
var _l_wr: int = -1
var _r_wr: int = -1


func update_wall_probes(delta: float) -> void:
	var target_l: float = 0.0
	var target_r: float = 0.0
	if is_flying and host_body != null and host_body.is_inside_tree() and host_body.get_world_3d() != null:
		var space: PhysicsDirectSpaceState3D = host_body.get_world_3d().direct_space_state
		if space != null:
			var half_span: float = maxf(1.8, wingspan_m * 0.52)
			var center_ws: Vector3 = host_body.global_position + Vector3(0.0, 1.15, 0.0)
			var right_ws: Vector3 = host_body.global_transform.basis.x.normalized()
			var ql: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(center_ws, center_ws - right_ws * half_span)
			ql.exclude = [host_body.get_rid()]
			var qr: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(center_ws, center_ws + right_ws * half_span)
			qr.exclude = [host_body.get_rid()]
			var hl: Dictionary = space.intersect_ray(ql)
			var hr: Dictionary = space.intersect_ray(qr)
			if not hl.is_empty():
				var dl: float = center_ws.distance_to(hl["position"] as Vector3)
				target_l = clampf(1.0 - (dl / half_span), 0.0, 0.88)
			if not hr.is_empty():
				var dr: float = center_ws.distance_to(hr["position"] as Vector3)
				target_r = clampf(1.0 - (dr / half_span), 0.0, 0.88)

	var l_rate: float = 11.8 if target_l > _left_tuck else 3.2
	var r_rate: float = 11.8 if target_r > _right_tuck else 3.2
	_left_tuck = lerpf(_left_tuck, target_l, minf(1.0, delta * l_rate))
	_right_tuck = lerpf(_right_tuck, target_r, minf(1.0, delta * r_rate))
	_dive_fold = lerpf(_dive_fold, clampf(dive_fold_target, 0.0, 1.0), minf(1.0, delta * 6.5))


func get_left_tuck_weight() -> float:
	return _left_tuck


func get_right_tuck_weight() -> float:
	return _right_tuck


func reset_state() -> void:
	_left_tuck = 0.0
	_right_tuck = 0.0
	_dive_fold = 0.0
	dive_fold_target = 0.0
	is_flying = false


func _process_modification_with_delta(_delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return
	if skel.get_instance_id() != _cached_skel_id:
		_cached_skel_id = skel.get_instance_id()
		_l_sh = skel.find_bone("WingShoulder_L")
		_r_sh = skel.find_bone("WingShoulder_R")
		_l_el = skel.find_bone("WingElbow_L")
		_r_el = skel.find_bone("WingElbow_R")
		_l_wr = skel.find_bone("WingWrist_L")
		_r_wr = skel.find_bone("WingWrist_R")

	var eff_l: float = clampf(maxf(_left_tuck, _dive_fold * 0.72), 0.0, 1.0)
	var eff_r: float = clampf(maxf(_right_tuck, _dive_fold * 0.72), 0.0, 1.0)
	if eff_l <= 0.004 and eff_r <= 0.004:
		return

	# Cambered exterior fold (strictly keeps wings outside barrel & rider!)
	if eff_l > 0.004:
		_apply_wing_joint_fold(skel, _l_sh, _l_el, _l_wr, eff_l, -1.0)
	if eff_r > 0.004:
		_apply_wing_joint_fold(skel, _r_sh, _r_el, _r_wr, eff_r, 1.0)


func _apply_wing_joint_fold(skel: Skeleton3D, sh_i: int, el_i: int, wr_i: int, w: float, side_sign: float) -> void:
	if sh_i >= 0:
		var q_cur: Quaternion = skel.get_bone_pose_rotation(sh_i)
		var q_tuck: Quaternion = Quaternion(Vector3.UP, side_sign * deg_to_rad(28.0 * w)) * Quaternion(Vector3.FORWARD, -side_sign * deg_to_rad(18.0 * w))
		skel.set_bone_pose_rotation(sh_i, (q_cur * q_tuck).normalized())
	if el_i >= 0:
		var q_el: Quaternion = skel.get_bone_pose_rotation(el_i)
		var q_fold: Quaternion = Quaternion(Vector3.UP, -side_sign * deg_to_rad(36.0 * w))
		skel.set_bone_pose_rotation(el_i, (q_el * q_fold).normalized())
	if wr_i >= 0:
		var q_wr: Quaternion = skel.get_bone_pose_rotation(wr_i)
		var q_wfold: Quaternion = Quaternion(Vector3.UP, side_sign * deg_to_rad(24.0 * w))
		skel.set_bone_pose_rotation(wr_i, (q_wr * q_wfold).normalized())
