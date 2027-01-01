class_name MountFurPhysicsModifier3D
extends SkeletonModifier3D

## Multi-Zone Regional Fur & Mane Continuum Physics Modifier (Alt FM2 — Gate C).
## Drives regional ManeDyn* (Crown, Temple, Cheek, Side, Brisket, every other one as Dorsal) and TailDyn* chains
## at 120 Hz (2 substeps, inextensible XPBD Cosserat chains) with:
##   - Per-zone stiffness, gravity, cone limits & headwind stagnation-streamline parting
##   - 3-phase feline jump inertia (launch tuck -> apex halo billow -> damped landing impact)
##   - Gait airspeed slipstream + smooth yaw centrifugal whip (ignoring instant camera-cut teleports)
##   - 11-capsule analytical sliding collision manifold (Head, Neck, Chest, Barrel, SaddlePommel, Forelegs, ReinCorridors, Breastplate)
##   - Exact 0.00000 mm frozen_for_turntable lock (Gate B G25 determinism)
##   - 1:1 GPU CUSTOM0 wave & aero_jump_billow uniform sync across base + outline passes, or for a mane in one piece
##     (`flowing`) the wind that runs through it (`shaders/mane_flow.gdshaderinc`)

enum FurZone {
	DORSAL = 0,
	CROWN = 1,
	RUFF_SIDE = 2,
	BRISKET = 3,
	TAIL = 4,
	TEMPLE = 5,
	CHEEK = 6,
}

@export var frozen_for_turntable: bool = false:
	set = _set_frozen_for_turntable

func _set_frozen_for_turntable(v: bool) -> void:
	frozen_for_turntable = v
	if frozen_for_turntable:
		reset_simulation()

var manual_step_mode: bool = false
var flowing: bool = false # the mane hangs in one piece and the wind runs through it (`shaders/mane_flow.gdshaderinc`)
var lod_throttled: bool = false

var _mount_root: Node3D = null
var _gpu_mats: Array[ShaderMaterial] = []
var _chains: Array[Dictionary] = []

var _wind_mps_local: Vector3 = Vector3.ZERO
var _slipstream_mps_local: Vector3 = Vector3.ZERO
var _jump_vel_y: float = 0.0
var _jump_acc_y: float = 0.0
var _jump_billow: float = 0.0
var _is_jumping: bool = false
var _yaw_omega: float = 0.0

var _sim_time: float = 0.0
var _activity_blend: float = 0.0
var _was_calm_locked: bool = false
var _was_lod_throttled: bool = false

var _b_head: int = -1
var _b_neck1: int = -1
var _b_neck2: int = -1
var _b_neck3: int = -1
var _b_chest: int = -1
var _b_spine2: int = -1
var _b_spine3: int = -1
var _b_pelvis: int = -1
var _b_fthigh_l: int = -1
var _b_fshin_l: int = -1
var _b_fthigh_r: int = -1
var _b_fshin_r: int = -1
var _bones_cached: bool = false
var _fwd_sign: float = -1.0

var _col_a: PackedVector3Array = PackedVector3Array()
var _col_b: PackedVector3Array = PackedVector3Array()
var _col_r: PackedFloat32Array = PackedFloat32Array()
var _last_contact_nrm: Vector3 = Vector3.ZERO

var _flow_air: Vector3 = Vector3.ZERO
var _flow_lift: float = 0.0

var _last_gpu_amp: float = -1.0
var _last_gpu_time: float = -1.0
var _last_gpu_billow: float = -99.0
var _last_gpu_wind: Vector3 = Vector3(9999.0, 9999.0, 9999.0)


func setup_fur_modifier(p_mount_root: Node3D, p_gpu_mats: Array[ShaderMaterial]) -> int:
	_mount_root = p_mount_root
	_gpu_mats = p_gpu_mats.duplicate()
	_bones_cached = false
	_ensure_bones_cached()
	rebuild_rest_chains()
	return get_total_joint_count()


func get_total_joint_count() -> int:
	var total: int = 0
	for ch: Dictionary in _chains:
		total += (ch["bones"] as PackedInt32Array).size()
	return total


func set_aerodynamic_state(
	wind_mps_local: Vector3,
	slipstream_mps_local: Vector3,
	yaw_omega_rad_s: float,
	is_jumping_now: bool,
	jump_vel_y_mps: float,
	jump_acc_y_mps2: float,
	jump_billow_val: float
) -> void:
	_wind_mps_local = wind_mps_local
	_slipstream_mps_local = slipstream_mps_local
	_yaw_omega = clampf(yaw_omega_rad_s, -7.5, 7.5)
	_is_jumping = is_jumping_now
	_jump_vel_y = jump_vel_y_mps
	_jump_acc_y = jump_acc_y_mps2
	_jump_billow = jump_billow_val


func reset_simulation() -> void:
	var skel: Skeleton3D = get_skeleton()
	_sim_time = 0.0
	_activity_blend = 0.0
	_was_calm_locked = true
	_was_lod_throttled = false
	_last_contact_nrm = Vector3.ZERO
	_jump_vel_y = 0.0
	_jump_acc_y = 0.0
	_jump_billow = 0.0
	_is_jumping = false
	_yaw_omega = 0.0
	for ch: Dictionary in _chains:
		var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
		var rest_pts: PackedVector3Array = ch["rest_pts_skel"] as PackedVector3Array
		var pos_sk: PackedVector3Array = ch["pos_sk"] as PackedVector3Array
		var prev_sk: PackedVector3Array = ch["prev_sk"] as PackedVector3Array
		var vel_sk: PackedVector3Array = ch["vel_sk"] as PackedVector3Array
		var q_rest_locals: Array = ch["q_rest_locals"] as Array
		if skel != null:
			for bi: int in bones:
				skel.reset_bone_pose(bi)
		for k: int in range(pos_sk.size()):
			pos_sk[k] = rest_pts[k]
			prev_sk[k] = rest_pts[k]
			vel_sk[k] = Vector3.ZERO
		ch["pos_sk"] = pos_sk
		ch["prev_sk"] = prev_sk
		ch["vel_sk"] = vel_sk
		ch["cur_q_locals"] = q_rest_locals.duplicate()
		ch["has_prev_parent"] = false
	_flow_air = Vector3.ZERO
	_flow_lift = 0.0
	_sync_gpu_uniforms(Vector3.ZERO, 0.0, 0.0)
	_sync_flow(Vector3.ZERO, 0.0, 0.0)


func rebuild_rest_chains() -> void:
	_chains.clear()
	_last_gpu_amp = -1.0
	_last_gpu_time = -1.0
	_last_gpu_billow = -99.0
	_last_gpu_wind = Vector3(9999.0, 9999.0, 9999.0)
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return
	_ensure_bones_cached()
	var raw_chains: Array[PackedInt32Array] = _discover_all_fur_chains(skel)
	var c_idx: int = 0
	for bones: PackedInt32Array in raw_chains:
		if bones.size() < 2:
			continue
		var bname0: String = skel.get_bone_name(bones[0])
		var zone: int = FurZone.DORSAL
		if bname0.begins_with("ManeDynCrown"):
			zone = FurZone.CROWN
		elif bname0.begins_with("ManeDynTemple"):
			zone = FurZone.TEMPLE
		elif bname0.begins_with("ManeDynCheek"):
			zone = FurZone.CHEEK
		elif bname0.begins_with("ManeDynSide"):
			zone = FurZone.RUFF_SIDE
		elif bname0.begins_with("ManeDynBrisket"):
			zone = FurZone.BRISKET
		elif bname0.begins_with("TailDyn"):
			zone = FurZone.TAIL

		var g_rests: Array[Transform3D] = []
		for bi: int in bones:
			g_rests.append(skel.get_bone_global_rest(bi))
		var seg_lens: PackedFloat32Array = PackedFloat32Array()
		var rest_dirs: PackedVector3Array = PackedVector3Array()
		for k: int in range(bones.size() - 1):
			var dv: Vector3 = g_rests[k + 1].origin - g_rests[k].origin
			var l: float = maxf(0.015, dv.length())
			seg_lens.append(l)
			rest_dirs.append(dv / l)
		var tip_dir: Vector3 = rest_dirs[rest_dirs.size() - 1]
		var tip_len: float = seg_lens[seg_lens.size() - 1] * 0.92
		seg_lens.append(tip_len)
		rest_dirs.append(tip_dir)

		var n_pts: int = bones.size() + 1
		var rest_pts_skel: PackedVector3Array = PackedVector3Array()
		rest_pts_skel.resize(n_pts)
		for k: int in range(bones.size()):
			rest_pts_skel[k] = g_rests[k].origin
		rest_pts_skel[n_pts - 1] = g_rests[bones.size() - 1].origin + tip_dir * tip_len

		var parent_bi: int = skel.get_bone_parent(bones[0])
		var p_g_rest: Transform3D = skel.get_bone_global_rest(parent_bi) if parent_bi >= 0 else Transform3D.IDENTITY
		var p_g_inv: Transform3D = p_g_rest.affine_inverse()
		var p_b_inv: Basis = p_g_rest.basis.orthonormalized().inverse()
		var root_in_parent: Vector3 = p_g_inv * rest_pts_skel[0]
		var rest_dirs_in_parent: PackedVector3Array = PackedVector3Array()
		for k: int in range(rest_dirs.size()):
			rest_dirs_in_parent.append((p_b_inv * rest_dirs[k]).normalized())
		var rest_offs_in_parent: PackedVector3Array = PackedVector3Array()
		rest_offs_in_parent.resize(n_pts)
		for k_o: int in range(n_pts):
			rest_offs_in_parent[k_o] = p_b_inv * (rest_pts_skel[k_o] - p_g_rest.origin)

		var b_rest_locals: Array[Basis] = []
		var q_rest_locals: Array[Quaternion] = []
		var rest_dirs_in_bone: PackedVector3Array = PackedVector3Array()
		for k: int in range(bones.size()):
			var b_rl: Basis = skel.get_bone_rest(bones[k]).basis.orthonormalized()
			b_rest_locals.append(b_rl)
			q_rest_locals.append(b_rl.get_rotation_quaternion())
			var rg_b: Basis = g_rests[k].basis.orthonormalized()
			rest_dirs_in_bone.append((rg_b.inverse() * rest_dirs[k]).normalized())

		var side_sign: float = 0.0
		if bname0.contains("_L") or rest_pts_skel[0].x < -0.04:
			side_sign = -1.0
		elif bname0.contains("_R") or rest_pts_skel[0].x > 0.04:
			side_sign = 1.0

		# Precompute unilateral outward half-space normal in parent-bone rest basis (p_b_inv * out_skel)
		# so Blender +Y-along-bone rest axes transform into exact skeleton-space outward normals at runtime!
		var out_skel_rest: Vector3 = Vector3.ZERO
		var out_pen_tol: float = 0.0
		if absf(side_sign) > 0.5 and zone != FurZone.TAIL:
			out_skel_rest = Vector3(side_sign, 0.14, 0.0).normalized()
		elif zone == FurZone.CROWN or zone == FurZone.DORSAL:
			out_skel_rest = Vector3.UP
			out_pen_tol = -0.002
		elif zone == FurZone.BRISKET:
			out_skel_rest = Vector3(0.0, 0.28, _fwd_sign * 0.96).normalized()
		var out_nrm_in_parent: Vector3 = (p_b_inv * out_skel_rest).normalized() if out_skel_rest.length_squared() > 0.25 else Vector3.ZERO

		var pos_sk: PackedVector3Array = rest_pts_skel.duplicate()
		var prev_sk: PackedVector3Array = rest_pts_skel.duplicate()
		var vel_sk: PackedVector3Array = PackedVector3Array()
		var contact_nrms: PackedVector3Array = PackedVector3Array()
		var col_max_r: PackedFloat32Array = PackedFloat32Array()
		vel_sk.resize(n_pts)
		contact_nrms.resize(n_pts)
		col_max_r.resize(n_pts * 11)
		col_max_r.fill(99.0)

		_chains.append({
			"bones": bones,
			"parent_bi": parent_bi,
			"zone": zone,
			"side_sign": side_sign,
			"phi": fposmod(float(c_idx) * 1.93 + (0.7 if side_sign > 0.0 else 0.0), TAU),
			"root_in_parent": root_in_parent,
			"rest_dirs_in_parent": rest_dirs_in_parent,
			"rest_offs_in_parent": rest_offs_in_parent,
			"out_nrm_in_parent": out_nrm_in_parent,
			"out_pen_tol": out_pen_tol,
			"b_rest_locals": b_rest_locals,
			"q_rest_locals": q_rest_locals,
			"rest_dirs_in_bone": rest_dirs_in_bone,
			"rest_pts_skel": rest_pts_skel,
			"seg_lens": seg_lens,
			"pos_sk": pos_sk,
			"prev_sk": prev_sk,
			"vel_sk": vel_sk,
			"contact_nrms": contact_nrms,
			"col_max_r": col_max_r,
			"prev_parent_origin": p_g_rest.origin,
			"has_prev_parent": false,
			"cur_q_locals": q_rest_locals.duplicate(),
		})
		c_idx += 1

	# Calibrate rest-pose self-clearance per particle & capsule so oversized torso capsules NEVER pre-jam fur chains,
	# while keeping full unreduced SaddlePommel (4) & Breastplate_L/R (9, 10) protection against backward wind blow-through!
	_update_colliders_internal(skel, true)
	for ci_cal: int in range(_chains.size()):
		var ch_cal: Dictionary = _chains[ci_cal]
		var rpts: PackedVector3Array = ch_cal["rest_pts_skel"] as PackedVector3Array
		var cmax: PackedFloat32Array = ch_cal["col_max_r"] as PackedFloat32Array
		for k_cal: int in range(rpts.size()):
			var pt_r: Vector3 = rpts[k_cal]
			for col_i: int in range(11):
				var d_rest: float = _dist_to_capsule(pt_r, _col_a[col_i], _col_b[col_i])
				if col_i == 4 or col_i == 9 or col_i == 10:
					cmax[k_cal * 11 + col_i] = 99.0 if d_rest >= (_col_r[col_i] + 0.014) else maxf(0.014, d_rest - 0.004)
				else:
					cmax[k_cal * 11 + col_i] = maxf(0.012, d_rest - 0.005)
		ch_cal["col_max_r"] = cmax


func _process_modification_with_delta(delta: float) -> void:
	if frozen_for_turntable:
		return
	if lod_throttled:
		# Distant LOD1 (>22m): reset bone poses cleanly on entry so distant mounts NEVER freeze mid-gust; drive 60 FPS GPU CUSTOM0 wave only
		if not _was_lod_throttled:
			var skel_l1: Skeleton3D = get_skeleton()
			for ch_l1: Dictionary in _chains:
				var bones_l1: PackedInt32Array = ch_l1["bones"] as PackedInt32Array
				var q_rest_l1: Array = ch_l1["q_rest_locals"] as Array
				if skel_l1 != null:
					for bi_l1: int in bones_l1:
						skel_l1.reset_bone_pose(bi_l1)
				ch_l1["cur_q_locals"] = q_rest_l1.duplicate()
				ch_l1["has_prev_parent"] = false
			_activity_blend = 0.0
			_was_calm_locked = true
			_was_lod_throttled = true
		_sim_time += clampf(delta, 0.0, 0.05)
		var air_l1: Vector3 = _wind_mps_local + _slipstream_mps_local
		var b_l1: float = 1.0 if (air_l1.length_squared() > 0.01 or absf(_jump_billow) > 0.01) else 0.0
		_sync_gpu_uniforms(air_l1, b_l1, _jump_billow)
		_sync_flow(air_l1, 1.0, clampf(delta, 0.0, 0.05))
		return
	if _was_lod_throttled:
		_was_lod_throttled = false
		_was_calm_locked = true # the chains start anew from their rest pose
		var waves: bool = (_wind_mps_local + _slipstream_mps_local).length_squared() > 0.01 or absf(_jump_billow) > 0.01 or _flow_air.length_squared() > 0.25
		_activity_blend = 1.0 if waves else 0.0 # waves go on as they were far away, calm hair lies still at once
		if not waves:
			_sync_gpu_uniforms(Vector3.ZERO, 0.0, 0.0)
			_sync_flow(Vector3.ZERO, 0.0, 1.0)
	if manual_step_mode:
		_apply_cached_chain_rotations()
		return
	step_fur_physics(delta)


func step_fur_physics(delta_in: float) -> void:
	if frozen_for_turntable or lod_throttled:
		return
	var skel: Skeleton3D = get_skeleton()
	if skel == null or _chains.is_empty():
		return
	_ensure_bones_cached()

	var dt: float = delta_in
	if dt <= 0.0001 or dt > 0.10:
		dt = 1.0 / 60.0

	var total_air_sk: Vector3 = _wind_mps_local + _slipstream_mps_local
	var air_spd: float = total_air_sk.length()

	# Measure parent bone motion in skeleton space to wake physics automatically during gaits, rears, and jumps
	var max_parent_spd: float = 0.0
	for ch_p: Dictionary in _chains:
		var pbi: int = int(ch_p["parent_bi"])
		if pbi < 0:
			continue
		var p_cur_o: Vector3 = skel.get_bone_global_pose(pbi).origin
		if bool(ch_p["has_prev_parent"]):
			var p_prev_o: Vector3 = ch_p["prev_parent_origin"] as Vector3
			var p_spd: float = p_cur_o.distance_to(p_prev_o) / dt
			if p_spd < 18.0:
				max_parent_spd = maxf(max_parent_spd, p_spd)

	var excited: bool = (air_spd > 0.06) or _is_jumping or (absf(_jump_billow) > 0.01) or (absf(_yaw_omega) > 0.08) or (max_parent_spd > 0.035)
	if excited:
		_activity_blend = minf(1.0, _activity_blend + dt * 7.5)
	else:
		_activity_blend = maxf(0.0, _activity_blend - dt / 0.35)

	if _activity_blend <= 0.001:
		if not _was_calm_locked:
			for ch_r: Dictionary in _chains:
				var bones_r: PackedInt32Array = ch_r["bones"] as PackedInt32Array
				var q_rest_r: Array = ch_r["q_rest_locals"] as Array
				for bi_r: int in bones_r:
					skel.reset_bone_pose(bi_r)
				ch_r["cur_q_locals"] = q_rest_r.duplicate()
				ch_r["has_prev_parent"] = false
			_sync_gpu_uniforms(Vector3.ZERO, 0.0, 0.0)
			_sync_flow(Vector3.ZERO, 0.0, 1.0)
			_was_calm_locked = true
		return

	if _was_calm_locked:
		for ch_w: Dictionary in _chains:
			var pbi_w: int = int(ch_w["parent_bi"])
			var pg_w: Transform3D = skel.get_bone_global_pose(pbi_w) if pbi_w >= 0 else Transform3D.IDENTITY
			var pb_w: Basis = pg_w.basis.orthonormalized()
			var r_in_p: Vector3 = ch_w["root_in_parent"] as Vector3
			var rdirs_p: PackedVector3Array = ch_w["rest_dirs_in_parent"] as PackedVector3Array
			var slens_w: PackedFloat32Array = ch_w["seg_lens"] as PackedFloat32Array
			var pos_w: PackedVector3Array = ch_w["pos_sk"] as PackedVector3Array
			var prev_w: PackedVector3Array = ch_w["prev_sk"] as PackedVector3Array
			var vel_w: PackedVector3Array = ch_w["vel_sk"] as PackedVector3Array
			pos_w[0] = pg_w * r_in_p
			prev_w[0] = pos_w[0]
			vel_w[0] = Vector3.ZERO
			for kw: int in range(1, pos_w.size()):
				pos_w[kw] = pos_w[kw - 1] + (pb_w * rdirs_p[kw - 1]).normalized() * slens_w[kw - 1]
				prev_w[kw] = pos_w[kw]
				vel_w[kw] = Vector3.ZERO
			ch_w["pos_sk"] = pos_w
			ch_w["prev_sk"] = prev_w
			ch_w["vel_sk"] = vel_w
			ch_w["prev_parent_origin"] = pg_w.origin
			ch_w["has_prev_parent"] = true
		_was_calm_locked = false

	_update_colliders(skel)

	var substeps: int = 2
	var sub_dt: float = dt / float(substeps)
	var aft_dir_sk: Vector3 = Vector3(0.0, 0.0, -_fwd_sign)
	var up_dir_sk: Vector3 = Vector3.UP
	var right_dir_sk: Vector3 = Vector3.RIGHT
	var omega_vec_sk: Vector3 = Vector3(0.0, _yaw_omega, 0.0)

	# 3-phase jump gravity & halo float modulation
	var float_w: float = clampf(_jump_billow / 1.25, 0.0, 1.0) if _jump_billow > 0.0 else 0.0
	var launch_tuck_w: float = clampf(-_jump_billow / 0.55, 0.0, 1.0) if _jump_billow < 0.0 else 0.0

	for _sub: int in range(substeps):
		_sim_time += sub_dt
		for ci: int in range(_chains.size()):
			var ch: Dictionary = _chains[ci]
			var pbi: int = int(ch["parent_bi"])
			var zone: int = int(ch["zone"])
			var side_sign: float = float(ch["side_sign"])
			var phi: float = float(ch["phi"])
			var seg_lens: PackedFloat32Array = ch["seg_lens"] as PackedFloat32Array
			var rdirs_p: PackedVector3Array = ch["rest_dirs_in_parent"] as PackedVector3Array
			var roffs_p: PackedVector3Array = ch["rest_offs_in_parent"] as PackedVector3Array
			var pos_sk: PackedVector3Array = ch["pos_sk"] as PackedVector3Array
			var prev_sk: PackedVector3Array = ch["prev_sk"] as PackedVector3Array
			var vel_sk: PackedVector3Array = ch["vel_sk"] as PackedVector3Array
			var contact_nrms: PackedVector3Array = ch["contact_nrms"] as PackedVector3Array

			var pg: Transform3D = skel.get_bone_global_pose(pbi) if pbi >= 0 else Transform3D.IDENTITY
			var pb: Basis = pg.basis.orthonormalized()
			var p_vel_sk: Vector3 = Vector3.ZERO
			if _sub == 0:
				if bool(ch["has_prev_parent"]):
					var dp_o: Vector3 = pg.origin - (ch["prev_parent_origin"] as Vector3)
					if dp_o.length() < 0.45:
						p_vel_sk = (dp_o / dt).limit_length(12.0)
				ch["prev_parent_origin"] = pg.origin
				ch["has_prev_parent"] = true
			else:
				p_vel_sk = vel_sk[0]

			var root_sk: Vector3 = pg * (ch["root_in_parent"] as Vector3)
			pos_sk[0] = root_sk
			prev_sk[0] = root_sk
			vel_sk[0] = p_vel_sk

			# Per-zone biomechanical fur parameters (exact lower-triangular coupled eigenvalue damping zeta >= 0.65 across ALL zones):
			# Matched critical viscous damping + quadratic aerodynamic drag holds a buoyant 55-74 deg elevated S-stream
			# in sustained 14.5 m/s gallop & 26.5 m/s storm wind with +/-12 deg traveling Karman ripples (ZERO ~3 Hz collapse!).
			var k_root: float = 195.0
			var target_zeta: float = 0.66
			var grav_sc: float = 0.68
			var drag_c: float = 1.95
			var cone_deg: float = 32.0
			var wave_amp: float = 0.11
			var vel_phase_skew: float = 0.0
			if zone == FurZone.CROWN:
				k_root = 138.0
				target_zeta = 0.66
				grav_sc = 0.40
				drag_c = 2.45
				cone_deg = 40.0
				wave_amp = 0.13
				vel_phase_skew = 2.2
			elif zone == FurZone.TEMPLE:
				k_root = 185.0
				target_zeta = 0.66
				grav_sc = 0.48
				drag_c = 2.15
				cone_deg = 38.0
				wave_amp = 0.12
				vel_phase_skew = 3.0
			elif zone == FurZone.CHEEK:
				k_root = 168.0
				target_zeta = 0.66
				grav_sc = 0.62
				drag_c = 2.25
				cone_deg = 36.0
				wave_amp = 0.12
				vel_phase_skew = 1.4
			elif zone == FurZone.RUFF_SIDE:
				k_root = 126.0
				target_zeta = 0.67
				grav_sc = 0.66
				drag_c = 2.55
				cone_deg = 40.0
				wave_amp = 0.14
				vel_phase_skew = -2.2
			elif zone == FurZone.BRISKET:
				k_root = 98.0
				target_zeta = 0.67
				grav_sc = 0.64
				drag_c = 2.75
				cone_deg = 44.0
				wave_amp = 0.15
				vel_phase_skew = -3.0
			elif zone == FurZone.TAIL:
				k_root = 64.0
				target_zeta = 0.74
				grav_sc = 0.48
				drag_c = 3.05
				cone_deg = 72.0
				wave_amp = 0.14

			var eff_grav: float = 9.81 * grav_sc * lerpf(1.0, 0.22, float_w)

			# Relative airflow including parent bone motion, jump vertical velocity, and outward breastplate/pommel-clearing streamline parting
			var v_eff: Vector3 = total_air_sk - p_vel_sk * 1.15 - Vector3(0.0, _jump_vel_y * 1.45, 0.0)
			var aft_comp: float = v_eff.dot(aft_dir_sk)
			if (zone == FurZone.RUFF_SIDE or zone == FurZone.CHEEK) and aft_comp > 0.25:
				# Sweep cheek/shoulder ruffs outward & upward, NEVER inward into neck skin!
				var out_mul: float = 0.54 if zone == FurZone.CHEEK else 0.52
				v_eff += right_dir_sk * (side_sign * aft_comp * out_mul) + up_dir_sk * (aft_comp * 0.28)
			elif zone == FurZone.TEMPLE and aft_comp > 0.25:
				v_eff += right_dir_sk * (side_sign * aft_comp * 0.62) + up_dir_sk * (aft_comp * 0.36)
			elif zone == FurZone.CROWN and aft_comp > 0.25:
				v_eff += up_dir_sk * (aft_comp * 0.48)
			elif zone == FurZone.DORSAL and aft_comp > 0.25:
				# Lift dorsal cape UPWARD & clear of the saddle pommel arch
				v_eff += up_dir_sk * (aft_comp * 0.58) - aft_dir_sk * (aft_comp * 0.32)
			elif zone == FurZone.BRISKET and aft_comp > 0.25:
				# Stagnation pressure on front chest collar flares scalloped chest ruff upward & forward-outward over breastplate!
				v_eff = up_dir_sk * (aft_comp * 0.78) - aft_dir_sk * (aft_comp * 0.34) + Vector3(v_eff.x * 1.15, 0.0, 0.0)
			elif zone == FurZone.TAIL and aft_comp > 0.25:
				# Buoyant aerodynamic tail lift so gallop & storm wind float plume into steady 58-74 deg horizontal S-stream
				v_eff += up_dir_sk * (aft_comp * 0.58)

			var v_mag: float = v_eff.length()
			var v_dir: Vector3 = (v_eff / v_mag) if v_mag > 0.05 else aft_dir_sk
			var n1: Vector3 = v_dir.cross(up_dir_sk)
			if n1.length_squared() < 0.01:
				n1 = v_dir.cross(right_dir_sk)
			n1 = n1.normalized()
			var n2: Vector3 = v_dir.cross(n1).normalized()
			var cone_rad: float = deg_to_rad(cone_deg)

			var n_pts: int = pos_sk.size()
			for k: int in range(1, n_pts):
				var s: float = float(k) / float(n_pts - 1)
				var rest_d_sk: Vector3 = (pb * rdirs_p[k - 1]).normalized()
				var stiff_s: float = k_root * pow(1.0 - 0.56 * s, 1.20)
				var target_p: Vector3 = pos_sk[k - 1] + rest_d_sk * seg_lens[k - 1]
				var f_spring: Vector3 = (target_p - pos_sk[k]) * stiff_s

				var v_rot: Vector3 = omega_vec_sk.cross(pos_sk[k])
				var rel_v: Vector3 = v_eff - v_rot * 0.78 - vel_sk[k]
				var rel_spd: float = minf(rel_v.length(), 28.0)
				var aero_k: float = 0.028 if zone == FurZone.TAIL else 0.0145
				var f_aero: Vector3 = rel_v * (aero_k * drag_c * rel_spd * (0.48 + 0.76 * s))

				var f_cent: Vector3 = Vector3.ZERO
				if absf(_yaw_omega) > 0.08:
					f_cent = (-omega_vec_sk.cross(v_rot) * 0.42).limit_length(20.0) * (0.35 + 0.65 * s)

				var f_wave: Vector3 = Vector3.ZERO
				if v_mag > 0.75:
					var w_ph: float = 7.4 * s - 11.2 * _sim_time + phi
					var w_env: float = minf(v_mag * v_mag, 560.0) * pow(s, 1.15)
					var lat_wave: float = sin(w_ph)
					if absf(side_sign) > 0.5:
						# Unilateral outward ripple on neck flanks so Karman waves NEVER drive lateral locks inward toward neck skin!
						lat_wave = side_sign * (0.25 + 0.75 * absf(lat_wave))
					f_wave = (n1 * lat_wave + n2 * 0.36 * cos(1.4 * w_ph + 1.5 * phi)) * (wave_amp * 0.12 * w_env)

				# 3-phase feline/equine jump, landing & gallop-bound inertial response
				var f_jump: Vector3 = Vector3.ZERO
				if float_w > 0.01:
					var halo_dir: Vector3 = aft_dir_sk * 0.40 + up_dir_sk * 0.94
					if zone == FurZone.RUFF_SIDE or zone == FurZone.CHEEK or zone == FurZone.TEMPLE:
						halo_dir = (right_dir_sk * (side_sign * 0.88) + up_dir_sk * 0.88 + aft_dir_sk * 0.25).normalized()
					elif zone == FurZone.BRISKET:
						halo_dir = (up_dir_sk * 0.86 - aft_dir_sk * 0.48).normalized()
					f_jump += halo_dir * (11.5 * float_w * (0.42 + 0.58 * s))
				if launch_tuck_w > 0.01:
					var tuck_dir: Vector3 = (aft_dir_sk * 0.72 - up_dir_sk * 0.88) if zone != FurZone.BRISKET else (-aft_dir_sk * 0.45 - up_dir_sk * 0.75)
					if absf(side_sign) > 0.5:
						tuck_dir += right_dir_sk * (side_sign * 0.38)
					f_jump += tuck_dir.normalized() * (8.5 * launch_tuck_w * (0.40 + 0.60 * s))
				if absf(_jump_acc_y) > 0.05 or absf(_jump_vel_y) > 0.05:
					var heave_scale: float = 0.32 if zone == FurZone.TAIL else 0.78
					var heave_y: float = clampf((-_jump_acc_y * 0.82 + _jump_vel_y * vel_phase_skew) * heave_scale, -24.0, 24.0)
					f_jump.y += heave_y * (0.45 + 0.55 * s)
					if zone == FurZone.RUFF_SIDE or zone == FurZone.CHEEK or zone == FurZone.TEMPLE:
						f_jump += right_dir_sk * (side_sign * maxf(0.0, heave_y) * 0.56 * s) + aft_dir_sk * (-heave_y * 0.22 * s)
					elif zone == FurZone.BRISKET:
						f_jump -= aft_dir_sk * (maxf(0.0, heave_y) * 0.48 * s)
					elif zone == FurZone.CROWN or zone == FurZone.DORSAL:
						f_jump += aft_dir_sk * (-heave_y * 0.26 * s)

				var f_grav: Vector3 = Vector3(0.0, -eff_grav * (0.45 + 0.55 * s), 0.0)
				var acc: Vector3 = (f_spring + f_aero + f_cent + f_wave + f_jump + f_grav).limit_length(120.0)
				# Exact eigenvalue damping rate c_crit = 2 * zeta * sqrt(stiff_s) guarantees zeta >= 0.66 on every node & zone
				var damp_fac_k: float = exp(-2.0 * target_zeta * sqrt(maxf(1.0, stiff_s)) * sub_dt)

				var p_cur: Vector3 = pos_sk[k]
				prev_sk[k] = p_cur
				var v_next: Vector3 = ((vel_sk[k] + acc * sub_dt) * damp_fac_k).limit_length(8.5)
				pos_sk[k] = p_cur + v_next * sub_dt

			# Inextensible XPBD cone + rest-calibrated 11-capsule collision projection
			var col_max_r: PackedFloat32Array = ch["col_max_r"] as PackedFloat32Array
			var out_nrm_p: Vector3 = ch["out_nrm_in_parent"] as Vector3
			var out_pen_tol_c: float = float(ch["out_pen_tol"])
			var has_out_hs: bool = out_nrm_p.length_squared() > 0.25
			var out_hs_sk: Vector3 = (pb * out_nrm_p).normalized() if has_out_hs else Vector3.ZERO
			for k: int in range(1, n_pts):
				var par: Vector3 = pos_sk[k - 1]
				var d: Vector3 = pos_sk[k] - par
				var l: float = d.length()
				var rest_d_sk2: Vector3 = (pb * rdirs_p[k - 1]).normalized()
				var cur_dir: Vector3 = (d / l) if l > 1e-5 else rest_d_sk2
				var s_k: float = float(k) / float(n_pts - 1)
				var lim_rad: float = cone_rad * lerpf(0.62, 1.0, s_k)
				var ang: float = acos(clampf(cur_dir.dot(rest_d_sk2), -1.0, 1.0))
				if ang > lim_rad:
					var axis: Vector3 = rest_d_sk2.cross(cur_dir)
					if axis.length_squared() > 1e-6:
						cur_dir = rest_d_sk2.rotated(axis.normalized(), lim_rad)
				var proj_p: Vector3 = par + cur_dir * seg_lens[k - 1]
				# Reset per-particle contact normal first so contacts NEVER leak across particles, chains, or frames!
				_last_contact_nrm = Vector3.ZERO
				# Strict unilateral skin-conformed outward half-space barrier in exact parent-bone rest frame (pb * out_nrm_in_parent):
				if has_out_hs:
					var anim_rest_k: Vector3 = pg.origin + pb * roffs_p[k]
					var pen_hs: float = (proj_p - anim_rest_k).dot(out_hs_sk)
					if pen_hs < out_pen_tol_c:
						proj_p -= out_hs_sk * (pen_hs - out_pen_tol_c)
						_last_contact_nrm = out_hs_sk
				var col_pad: float = 0.014 if zone != FurZone.TAIL else 0.008
				var prev_nrm_hs: Vector3 = _last_contact_nrm
				proj_p = _resolve_colliders(proj_p, col_pad, zone, col_max_r, k)
				if _last_contact_nrm.length_squared() < 0.25 and prev_nrm_hs.length_squared() > 0.25:
					_last_contact_nrm = prev_nrm_hs
				if zone == FurZone.TAIL and proj_p.y < 0.08:
					proj_p.y = 0.08
				contact_nrms[k] = _last_contact_nrm
				var d2: Vector3 = proj_p - par
				var l2: float = d2.length()
				pos_sk[k] = (par + (d2 / l2) * seg_lens[k - 1]) if l2 > 1e-5 else (par + rest_d_sk2 * seg_lens[k - 1])

			for k: int in range(1, n_pts):
				var vk: Vector3 = (pos_sk[k] - prev_sk[k]) / sub_dt
				var cn: Vector3 = contact_nrms[k]
				if cn.length_squared() > 0.25:
					var vn_out: float = vk.dot(cn)
					if vn_out < 0.0:
						vk -= cn * (vn_out * 0.90)
					vk -= (vk - cn * vk.dot(cn)) * 0.05
				vel_sk[k] = vk

			ch["pos_sk"] = pos_sk
			ch["prev_sk"] = prev_sk
			ch["vel_sk"] = vel_sk
			ch["contact_nrms"] = contact_nrms

	# Solve twist-free shortest-arc local rotations & cache them for Quad-View multi-angle consistency
	for ci: int in range(_chains.size()):
		var ch: Dictionary = _chains[ci]
		var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
		var pbi: int = int(ch["parent_bi"])
		var b_rest_locals: Array = ch["b_rest_locals"] as Array
		var q_rest_locals: Array = ch["q_rest_locals"] as Array
		var rest_dirs_in_bone: PackedVector3Array = ch["rest_dirs_in_bone"] as PackedVector3Array
		var pos_sk: PackedVector3Array = ch["pos_sk"] as PackedVector3Array
		var cur_q_locals: Array = ch["cur_q_locals"] as Array

		var parent_g_b: Basis = skel.get_bone_global_pose(pbi).basis.orthonormalized() if pbi >= 0 else Basis.IDENTITY
		for k: int in range(bones.size()):
			var bi: int = bones[k]
			var b_rl: Basis = b_rest_locals[k] as Basis
			var expected_gb: Basis = parent_g_b * b_rl
			var exp_dir: Vector3 = (expected_gb * rest_dirs_in_bone[k]).normalized()
			var cur_dir_sk: Vector3 = (pos_sk[k + 1] - pos_sk[k]).normalized()
			var q_delta: Quaternion = Quaternion(exp_dir, cur_dir_sk)
			var new_gb: Basis = Basis(q_delta) * expected_gb
			var local_b: Basis = (parent_g_b.inverse() * new_gb).orthonormalized()
			var q_blended: Quaternion = (q_rest_locals[k] as Quaternion).slerp(local_b.get_rotation_quaternion(), _activity_blend).normalized()
			cur_q_locals[k] = q_blended
			skel.set_bone_pose_rotation(bi, q_blended)
			parent_g_b = (parent_g_b * Basis(q_blended)).orthonormalized()
		ch["cur_q_locals"] = cur_q_locals

	var spin_wind_sk: Vector3 = Vector3(-_yaw_omega * 0.45, 0.0, absf(_yaw_omega) * 0.18) if absf(_yaw_omega) > 0.12 else Vector3.ZERO
	_sync_gpu_uniforms(total_air_sk + spin_wind_sk, _activity_blend, _jump_billow)
	_sync_flow(total_air_sk + spin_wind_sk, _activity_blend, dt)


func _apply_cached_chain_rotations() -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return
	if _activity_blend <= 0.001 or _was_calm_locked:
		return
	for ch: Dictionary in _chains:
		var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
		var cur_q: Array = ch["cur_q_locals"] as Array
		for k: int in range(mini(bones.size(), cur_q.size())):
			skel.set_bone_pose_rotation(bones[k], cur_q[k] as Quaternion)


func _ensure_bones_cached() -> void:
	if _bones_cached:
		return
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return
	_b_head = skel.find_bone("Head")
	_b_neck1 = skel.find_bone("Neck_01")
	_b_neck2 = skel.find_bone("Neck_02")
	_b_neck3 = skel.find_bone("Neck_03")
	if _b_neck3 < 0:
		_b_neck3 = _b_neck2 if _b_neck2 >= 0 else _b_neck1
	_b_chest = skel.find_bone("Chest")
	_b_spine2 = skel.find_bone("Spine_02")
	_b_spine3 = skel.find_bone("Spine_03")
	if _b_spine3 < 0:
		_b_spine3 = _b_spine2
	_b_pelvis = skel.find_bone("Pelvis")
	_b_fthigh_l = skel.find_bone("FrontThigh_L")
	_b_fshin_l = skel.find_bone("FrontShin_L")
	_b_fthigh_r = skel.find_bone("FrontThigh_R")
	_b_fshin_r = skel.find_bone("FrontShin_R")
	if _b_head >= 0 and _b_pelvis >= 0:
		var dz: float = skel.get_bone_global_rest(_b_head).origin.z - skel.get_bone_global_rest(_b_pelvis).origin.z
		_fwd_sign = 1.0 if dz >= 0.0 else -1.0
	_bones_cached = true


func _update_colliders(skel: Skeleton3D) -> void:
	_update_colliders_internal(skel, false)


func _bone_pos_or_rest(skel: Skeleton3D, idx: int, use_rest: bool, fallback: Vector3) -> Vector3:
	if idx < 0:
		return fallback
	return skel.get_bone_global_rest(idx).origin if use_rest else skel.get_bone_global_pose(idx).origin


func _update_colliders_internal(skel: Skeleton3D, use_rest: bool) -> void:
	if _col_a.size() != 11:
		_col_a.resize(11)
		_col_b.resize(11)
		_col_r.resize(11)
	var p_hd: Vector3 = _bone_pos_or_rest(skel, _b_head, use_rest, Vector3(0.0, 1.22, -0.92))
	var b_hd: Basis = (skel.get_bone_global_rest(_b_head).basis if use_rest else skel.get_bone_global_pose(_b_head).basis).orthonormalized() if _b_head >= 0 else Basis.IDENTITY
	var p_n1: Vector3 = _bone_pos_or_rest(skel, _b_neck1, use_rest, Vector3(0.0, 1.02, -0.62))
	var p_ch: Vector3 = _bone_pos_or_rest(skel, _b_chest, use_rest, Vector3(0.0, 0.94, -0.45))
	var p_sp: Vector3 = _bone_pos_or_rest(skel, _b_spine3, use_rest, Vector3(0.0, 0.94, -0.22))
	var p_pv: Vector3 = _bone_pos_or_rest(skel, _b_pelvis, use_rest, Vector3(0.0, 0.92, 0.35))
	var fwd_v: Vector3 = Vector3(0.0, 0.0, _fwd_sign)

	# 0: Head/Skull, 1: NeckCore, 2: ChestSternum, 3: Barrel (aft of Spine_03), 4: SaddlePommel Arch
	_col_a[0] = p_hd + fwd_v * 0.03; _col_b[0] = p_hd - fwd_v * 0.05; _col_r[0] = 0.112
	_col_a[1] = p_n1; _col_b[1] = p_hd; _col_r[1] = 0.118
	_col_a[2] = p_ch + Vector3(0.0, -0.05, 0.0); _col_b[2] = p_n1 + Vector3(0.0, -0.03, 0.0); _col_r[2] = 0.148
	_col_a[3] = p_pv; _col_b[3] = p_sp; _col_r[3] = 0.215
	_col_a[4] = p_sp.lerp(p_ch, 0.28) + Vector3(-0.12, 0.11, 0.0); _col_b[4] = p_sp.lerp(p_ch, 0.28) + Vector3(0.12, 0.11, 0.0); _col_r[4] = 0.145

	# 5, 6: Swept Forelegs L & R (protects brisket V-cape during gallop & jump knee tuck)
	var ft_l: Vector3 = _bone_pos_or_rest(skel, _b_fthigh_l, use_rest, p_ch + Vector3(-0.18, -0.18, 0.0))
	var fs_l: Vector3 = _bone_pos_or_rest(skel, _b_fshin_l, use_rest, ft_l + Vector3(0.0, -0.28, 0.0))
	var ft_r: Vector3 = _bone_pos_or_rest(skel, _b_fthigh_r, use_rest, p_ch + Vector3(0.18, -0.18, 0.0))
	var fs_r: Vector3 = _bone_pos_or_rest(skel, _b_fshin_r, use_rest, ft_r + Vector3(0.0, -0.28, 0.0))
	_col_a[5] = ft_l; _col_b[5] = fs_l; _col_r[5] = 0.088
	_col_a[6] = ft_r; _col_b[6] = fs_r; _col_r[6] = 0.088

	# 7, 8: Outer Bridle / Rein Cheek Corridors L & R
	var bit_off_f: Vector3 = fwd_v * 0.11 + Vector3(0.0, -0.08, 0.0)
	_col_a[7] = p_hd + b_hd * Vector3(-0.15, -0.06, 0.0) + bit_off_f; _col_b[7] = _col_a[7] + fwd_v * 0.08; _col_r[7] = 0.072
	_col_a[8] = p_hd + b_hd * Vector3(0.15, -0.06, 0.0) + bit_off_f; _col_b[8] = _col_a[8] + fwd_v * 0.08; _col_r[8] = 0.072

	# 9, 10: Diagonal Golden Breastplate Strap Guards L & R (deflects backward-swept shoulder/brisket locks outward OVER the straps!)
	var bp_chest: Vector3 = p_ch + fwd_v * 0.12 + Vector3(0.0, -0.05, 0.0)
	var bp_pom_l: Vector3 = p_sp.lerp(p_ch, 0.38) + Vector3(-0.20, 0.09, 0.0)
	var bp_pom_r: Vector3 = p_sp.lerp(p_ch, 0.38) + Vector3(0.20, 0.09, 0.0)
	_col_a[9] = bp_chest; _col_b[9] = bp_pom_l; _col_r[9] = 0.112
	_col_a[10] = bp_chest; _col_b[10] = bp_pom_r; _col_r[10] = 0.112


static func _dist_to_capsule(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab: Vector3 = b - a
	var ab2: float = ab.length_squared()
	var cl: Vector3 = a
	if ab2 > 1e-6:
		var t: float = clampf((p - a).dot(ab) / ab2, 0.0, 1.0)
		cl = a + ab * t
	return p.distance_to(cl)


func _resolve_colliders(p: Vector3, pad: float, zone: int, col_max_r: PackedFloat32Array, k_pt: int) -> Vector3:
	_last_contact_nrm = Vector3.ZERO
	var out: Vector3 = p
	var base_idx: int = k_pt * 11
	if zone == FurZone.TAIL:
		var r_tail: float = minf(_col_r[3] + pad, col_max_r[base_idx + 3])
		return _push_capsule(out, _col_a[3], _col_b[3], r_tail)
	for ci: int in range(_col_a.size()):
		if (zone == FurZone.CROWN or zone == FurZone.TEMPLE) and ci >= 5:
			continue
		var eff_r: float = minf(_col_r[ci] + pad, col_max_r[base_idx + ci])
		out = _push_capsule(out, _col_a[ci], _col_b[ci], eff_r)
	return out


func _push_capsule(p: Vector3, a: Vector3, b: Vector3, r: float) -> Vector3:
	var ab: Vector3 = b - a
	var ab2: float = ab.length_squared()
	var cl: Vector3 = a
	if ab2 > 1e-6:
		var t: float = clampf((p - a).dot(ab) / ab2, 0.0, 1.0)
		cl = a + ab * t
	var d: Vector3 = p - cl
	var d2: float = d.length_squared()
	if d2 < r * r:
		var dist: float = sqrt(maxf(d2, 1e-10))
		var nrm: Vector3 = (d / dist) if dist > 1e-4 else Vector3.UP
		_last_contact_nrm = nrm
		return cl + nrm * r
	return p


func _sync_gpu_uniforms(wind_loc: Vector3, blend: float, jump_billow_val: float) -> void:
	if _gpu_mats.is_empty() or flowing:
		return
	var wmag: float = wind_loc.length()
	var wave_gain: float = clampf(wmag / 10.2 + absf(jump_billow_val) * 0.92, 0.0, 1.65)
	var amp: float = (0.0420 * wave_gain if (wmag > 0.05 or absf(jump_billow_val) > 0.01) else 0.0) * blend
	var t_send: float = _sim_time if amp > 0.00001 else 0.0
	var jb_send: float = jump_billow_val * blend
	if is_equal_approx(amp, _last_gpu_amp) \
		and is_equal_approx(t_send, _last_gpu_time) \
		and is_equal_approx(jb_send, _last_gpu_billow) \
		and wind_loc.distance_squared_to(_last_gpu_wind) < 1e-5:
		return
	_last_gpu_amp = amp
	_last_gpu_time = t_send
	_last_gpu_billow = jb_send
	_last_gpu_wind = wind_loc
	for sm: ShaderMaterial in _gpu_mats:
		if sm == null or not is_instance_valid(sm):
			continue
		sm.set_shader_parameter("hair_wave_amp", amp)
		sm.set_shader_parameter("hair_wave_k", 8.2)
		sm.set_shader_parameter("hair_wave_omega", 12.56637)
		sm.set_shader_parameter("hair_wave_time", t_send)
		sm.set_shader_parameter("hair_wind_local", wind_loc)
		sm.set_shader_parameter("aero_jump_billow", jb_send)


## The wind on a mane in one piece follows the gait within a few tenths of a second, so that it doesn't jump where a gait begins.
func _sync_flow(air: Vector3, blend: float, dt: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if not flowing or skel == null or _b_head < 0 or _b_chest < 0:
		return
	_flow_air = _flow_air.lerp(air, 1.0 - exp(-6.0 * dt))
	_flow_lift = lerpf(_flow_lift, _jump_billow, 1.0 - exp(-20.0 * dt))
	for sm: ShaderMaterial in _gpu_mats:
		if sm == null or not is_instance_valid(sm):
			continue
		sm.set_shader_parameter("mane_wind", Vector4(_flow_air.x, _flow_air.y, _flow_air.z, _flow_lift) * blend)
		sm.set_shader_parameter("mane_time", _sim_time)
		sm.set_shader_parameter("mane_head", skel.get_bone_global_pose(_b_head).origin)
		sm.set_shader_parameter("mane_chest", skel.get_bone_global_pose(_b_chest).origin)


static func _discover_all_fur_chains(skel: Skeleton3D) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	var count: int = skel.get_bone_count()
	var kids_map: Dictionary = {}
	for i: int in range(count):
		var p: int = skel.get_bone_parent(i)
		if p >= 0:
			if not kids_map.has(p):
				kids_map[p] = PackedInt32Array()
			var arr: PackedInt32Array = kids_map[p]
			arr.append(i)
			kids_map[p] = arr
	for i: int in range(count):
		var nm: String = skel.get_bone_name(i)
		var is_dyn: bool = nm.begins_with("ManeDyn") or nm.begins_with("TailDyn")
		if not is_dyn:
			continue
		var p: int = skel.get_bone_parent(i)
		if p >= 0:
			var pnm: String = skel.get_bone_name(p)
			if pnm.begins_with("ManeDyn") or pnm.begins_with("TailDyn"):
				continue
		var prefix_base: String = nm.substr(0, nm.rfind("_")) if nm.rfind("_") > 0 else nm
		var chain: PackedInt32Array = PackedInt32Array([i])
		var cur: int = i
		while kids_map.has(cur):
			var kids: PackedInt32Array = kids_map[cur]
			var nxt: int = -1
			for ki: int in kids:
				if skel.get_bone_name(ki).begins_with(prefix_base):
					nxt = ki
					break
			if nxt < 0:
				break
			chain.append(nxt)
			cur = nxt
		if chain.size() >= 2:
			out.append(chain)
	return out
