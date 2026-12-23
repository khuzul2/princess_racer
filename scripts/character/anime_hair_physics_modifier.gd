@tool
class_name AnimeHairPhysicsModifier3D
extends SkeletonModifier3D

## Production Option H2 + H3 Hybrid Anime Hair Continuum Physics Modifier.
## Drives HairDyn_* chains on Bangs/Back hair Skeleton3Ds at 120 Hz (2 substeps,
## inextensible XPBD Cosserat chains) with:
##   - Graded root-to-tip stiffness & Anime Hair Studio cone limits
##   - Forehead stagnation-streamline bang parting (0 eye/forehead stabbing)
##   - Root-to-tip phase-lagged Karman traveling S-waves
##   - 8-body sliding collision manifold + 9th dynamic Hat-Brim dome + mounted capsules
##   - 3-phase Sakuga jump inertia (launch tuck -> apex halo -> landing bounce)
##   - Connected-Island Per-Lock GPU Wave uniform sync (CUSTOM0)
##   - Exact 0.00000 mm calm sleep lock & per-Viewport LOD0/LOD1 budget scaling

const LOD0_MAX_ACTIVE_CHARACTERS: int = 1
const LOD0_HERO_DIST_M: float = 16.0

static var _registered_modifiers: Array[AnimeHairPhysicsModifier3D] = []
static var _lod0_cache_frame: int = -1
static var _lod0_winner_by_vp: Dictionary = {}

var hair_physics_config: HairPhysicsConfig = null:
	set(v):
		if hair_physics_config != null and hair_physics_config.changed.is_connected(_refresh_cached_params):
			hair_physics_config.changed.disconnect(_refresh_cached_params)
		hair_physics_config = v
		if hair_physics_config != null and not hair_physics_config.changed.is_connected(_refresh_cached_params):
			hair_physics_config.changed.connect(_refresh_cached_params)
		_refresh_cached_params()

var hair_class_idx: int = HairPhysicsConfig.HairPhysicsClass.SILKY_CURTAIN
var is_bangs_slot: bool = false
var length_scale: float = 1.0

var _body_skel: Skeleton3D = null
var _rig_root: Node3D = null
var _gpu_mats: Array[ShaderMaterial] = []
var _chains: Array[Dictionary] = []
var _cached_p: Dictionary = {}

var _b_head: int = -1
var _b_neck: int = -1
var _b_chest: int = -1
var _b_uchest: int = -1
var _body_bones_cached: bool = false

var _sim_time: float = 0.0
var _activity_blend: float = 0.0
var _was_calm_locked: bool = false
var _was_lod1_gpu_only: bool = false
var _prev_head_pos: Vector3 = Vector3.ZERO
var _last_gpu_amp: float = -1.0
var _last_gpu_k: float = -1.0
var _last_gpu_omega: float = -1.0
var _last_gpu_time: float = -1.0
var _last_gpu_wind: Vector3 = Vector3(9999.0, 9999.0, 9999.0)
var _has_prev_head: bool = false
var _wind_vel_mps_world: Vector3 = Vector3.ZERO
var _is_jumping: bool = false
var _lod_throttled: bool = false
var _max_active_joints: int = 28
var _max_deflection_deg: float = 0.0
var _max_calm_drift_m: float = 0.0

# 9th dynamic Hat-Brim collider state (in HairRoot / hair skeleton local space)
var _hat_compress: float = 0.0
var _hat_brim_y_local: float = 0.065

# 8-body collision manifold + optional external mounted capsules
var _col_a: PackedVector3Array = PackedVector3Array()
var _col_b: PackedVector3Array = PackedVector3Array()
var _col_r: PackedFloat32Array = PackedFloat32Array()
var _ext_world_a: PackedVector3Array = PackedVector3Array()
var _ext_world_b: PackedVector3Array = PackedVector3Array()
var _ext_world_r: PackedFloat32Array = PackedFloat32Array()


func _enter_tree() -> void:
	if not _registered_modifiers.has(self):
		_registered_modifiers.append(self)


func _exit_tree() -> void:
	_registered_modifiers.erase(self)


func setup_hair_modifier(
	p_body_skel: Skeleton3D,
	p_rig_root: Node3D,
	p_config: HairPhysicsConfig,
	p_class_idx: int,
	p_is_bangs: bool,
	p_gpu_mats: Array[ShaderMaterial]
) -> void:
	_body_skel = p_body_skel
	_rig_root = p_rig_root
	hair_class_idx = clampi(p_class_idx, 0, HairPhysicsConfig.CLASS_PREFIXES.size() - 1)
	is_bangs_slot = p_is_bangs
	_gpu_mats = p_gpu_mats.duplicate()
	hair_physics_config = p_config if p_config != null else HairPhysicsConfig.load_active_config()
	_body_bones_cached = false
	_ensure_body_bones_cached()
	rebuild_rest_chains()


func set_hair_class(class_idx: int) -> void:
	hair_class_idx = clampi(class_idx, 0, HairPhysicsConfig.CLASS_PREFIXES.size() - 1)
	_refresh_cached_params()


func set_length_scale(scale_val: float) -> void:
	length_scale = clampf(scale_val, 0.45, 1.55)


func set_wind_and_jump_state(wind_mps_world: Vector3, is_jumping_now: bool) -> void:
	_wind_vel_mps_world = wind_mps_world
	_is_jumping = is_jumping_now


func set_hat_collider_state(hat_compress: float, hat_brim_y_local: float) -> void:
	_hat_compress = clampf(hat_compress, 0.0, 1.0)
	_hat_brim_y_local = hat_brim_y_local


func set_external_world_colliders(
	ext_a: PackedVector3Array,
	ext_b: PackedVector3Array,
	ext_r: PackedFloat32Array
) -> void:
	var n: int = mini(ext_a.size(), mini(ext_b.size(), ext_r.size()))
	_ext_world_a.resize(n)
	_ext_world_b.resize(n)
	_ext_world_r.resize(n)
	for i: int in range(n):
		_ext_world_a[i] = ext_a[i]
		_ext_world_b[i] = ext_b[i]
		_ext_world_r[i] = maxf(0.01, ext_r[i])


func clear_external_world_colliders() -> void:
	_ext_world_a.clear()
	_ext_world_b.clear()
	_ext_world_r.clear()


func set_lod_throttled(throttled: bool) -> void:
	_lod_throttled = throttled
	if _lod_throttled:
		_update_gpu_wave_uniforms(Vector3.ZERO, 0.0)


func set_max_active_joints(budget: int) -> void:
	_max_active_joints = maxi(0, budget)


func get_total_joint_count() -> int:
	var total: int = 0
	for ch: Dictionary in _chains:
		var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
		total += bones.size()
	return total


func get_active_joint_count() -> int:
	if not active or _lod_throttled or _max_active_joints <= 0:
		return 0
	var used: int = 0
	for ch: Dictionary in _chains:
		var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
		if used + bones.size() <= _max_active_joints:
			used += bones.size()
		else:
			break
	return used


func get_max_deflection_deg() -> float:
	return _max_deflection_deg


func get_max_calm_drift_mm() -> float:
	return _max_calm_drift_m * 1000.0


func reset_simulation() -> void:
	var skel: Skeleton3D = get_skeleton()
	_activity_blend = 0.0
	_was_calm_locked = false
	_was_lod1_gpu_only = false
	_has_prev_head = false
	_max_deflection_deg = 0.0
	_max_calm_drift_m = 0.0
	if skel != null:
		var sx: Transform3D = skel.global_transform if skel.is_inside_tree() else Transform3D.IDENTITY
		for ch: Dictionary in _chains:
			var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
			var rest_pts: PackedVector3Array = ch["rest_pts_skel"] as PackedVector3Array
			var pos_ws: PackedVector3Array = ch["pos_ws"] as PackedVector3Array
			var prev_ws: PackedVector3Array = ch["prev_ws"] as PackedVector3Array
			var vel_ws: PackedVector3Array = ch["vel_ws"] as PackedVector3Array
			for bi: int in bones:
				skel.reset_bone_pose(bi)
			for k: int in range(pos_ws.size()):
				var pw: Vector3 = sx * rest_pts[k]
				pos_ws[k] = pw
				prev_ws[k] = pw
				vel_ws[k] = Vector3.ZERO
			ch["pos_ws"] = pos_ws
			ch["prev_ws"] = prev_ws
			ch["vel_ws"] = vel_ws
	_update_gpu_wave_uniforms(Vector3.ZERO, 0.0)


func rebuild_rest_chains() -> void:
	_chains.clear()
	var hs: Skeleton3D = get_skeleton()
	if hs == null:
		return
	var discovered: Array[Dictionary] = _discover_hair_chains(hs)
	var sx: Transform3D = hs.global_transform if hs.is_inside_tree() else Transform3D.IDENTITY
	var chain_idx: int = 0
	for ch_def: Dictionary in discovered:
		var bones: PackedInt32Array = ch_def["bones"] as PackedInt32Array
		if bones.size() < 2:
			continue
		var g_rests: Array[Transform3D] = []
		for bi: int in bones:
			g_rests.append(hs.get_bone_global_rest(bi))
		var seg_lens: PackedFloat32Array = PackedFloat32Array()
		var rest_dirs: PackedVector3Array = PackedVector3Array()
		for k: int in range(bones.size() - 1):
			var dv: Vector3 = g_rests[k + 1].origin - g_rests[k].origin
			var l: float = maxf(0.012, dv.length())
			seg_lens.append(l)
			rest_dirs.append(dv / l)
		var tip_dir: Vector3 = rest_dirs[rest_dirs.size() - 1]
		var tip_len: float = seg_lens[seg_lens.size() - 1] * 0.90
		seg_lens.append(tip_len)
		rest_dirs.append(tip_dir)

		var n_pts: int = bones.size() + 1
		var rest_pts_skel: PackedVector3Array = PackedVector3Array()
		rest_pts_skel.resize(n_pts)
		for k: int in range(bones.size()):
			rest_pts_skel[k] = g_rests[k].origin
		rest_pts_skel[n_pts - 1] = g_rests[bones.size() - 1].origin + tip_dir * tip_len

		var bname0: String = hs.get_bone_name(bones[0])
		var side_sign: float = 0.0
		if bname0.contains("_L") or rest_pts_skel[0].x < -0.018:
			side_sign = -1.0
		elif bname0.contains("_R") or rest_pts_skel[0].x > 0.018:
			side_sign = 1.0
		var is_braid: bool = bname0.to_lower().contains("braid")
		var phi: float = fposmod(float(chain_idx) * 2.13 + (1.1 if is_bangs_slot else 0.0), TAU)
		chain_idx += 1

		var pos_ws: PackedVector3Array = PackedVector3Array()
		var prev_ws: PackedVector3Array = PackedVector3Array()
		var vel_ws: PackedVector3Array = PackedVector3Array()
		pos_ws.resize(n_pts)
		prev_ws.resize(n_pts)
		vel_ws.resize(n_pts)
		for k: int in range(n_pts):
			var pw: Vector3 = sx * rest_pts_skel[k]
			pos_ws[k] = pw
			prev_ws[k] = pw
			vel_ws[k] = Vector3.ZERO

		var b_rest_locals: Array[Basis] = []
		var q_rest_locals: Array[Quaternion] = []
		var rest_dirs_in_bone: PackedVector3Array = PackedVector3Array()
		for k: int in range(bones.size()):
			var b_rl: Basis = hs.get_bone_rest(bones[k]).basis.orthonormalized()
			b_rest_locals.append(b_rl)
			q_rest_locals.append(b_rl.get_rotation_quaternion())
			var rg_b: Basis = g_rests[k].basis.orthonormalized()
			rest_dirs_in_bone.append(rg_b.inverse() * rest_dirs[k])

		var pts_sk: PackedVector3Array = PackedVector3Array()
		pts_sk.resize(n_pts)

		_chains.append({
			"bones": bones,
			"parent_bi": hs.get_bone_parent(bones[0]),
			"g_rests": g_rests,
			"b_rest_locals": b_rest_locals,
			"q_rest_locals": q_rest_locals,
			"rest_dirs_in_bone": rest_dirs_in_bone,
			"rest_pts_skel": rest_pts_skel,
			"rest_dirs": rest_dirs,
			"seg_lens": seg_lens,
			"pos_ws": pos_ws,
			"prev_ws": prev_ws,
			"vel_ws": vel_ws,
			"pts_sk": pts_sk,
			"is_bangs": is_bangs_slot or bname0.contains("Bangs"),
			"is_braid": is_braid,
			"side_sign": side_sign,
			"phi": phi,
		})
	_activity_blend = 0.0
	_has_prev_head = false


func _refresh_cached_params() -> void:
	if hair_physics_config == null:
		return
	_cached_p = hair_physics_config.get_class_params(hair_class_idx)


func _ensure_body_bones_cached() -> void:
	if _body_bones_cached or _body_skel == null:
		return
	_b_head = _body_skel.find_bone("Head")
	_b_neck = _body_skel.find_bone("Neck")
	_b_chest = _body_skel.find_bone("Chest")
	_b_uchest = _body_skel.find_bone("UpperChest")
	_body_bones_cached = true


func _is_lod0() -> bool:
	var skel: Skeleton3D = get_skeleton()
	if skel == null or not skel.is_inside_tree():
		return true
	var vp: Viewport = skel.get_viewport()
	if vp == null:
		return true
	var cur_frame: int = Engine.get_process_frames()
	if _lod0_cache_frame != cur_frame:
		_lod0_cache_frame = cur_frame
		_lod0_winner_by_vp.clear()
		var best_dist_by_vp: Dictionary = {}
		var max_d2: float = LOD0_HERO_DIST_M * LOD0_HERO_DIST_M
		for m: AnimeHairPhysicsModifier3D in _registered_modifiers:
			if not is_instance_valid(m) or not m.active or m._lod_throttled:
				continue
			var ms: Skeleton3D = m.get_skeleton()
			if ms == null or not ms.is_inside_tree():
				continue
			var mvp: Viewport = ms.get_viewport()
			if mvp == null:
				continue
			var mcam: Camera3D = mvp.get_camera_3d()
			var vp_id: int = mvp.get_instance_id()
			var rig_id: int = m._rig_root.get_instance_id() if m._rig_root != null else m.get_instance_id()
			if mcam == null:
				if not _lod0_winner_by_vp.has(vp_id):
					_lod0_winner_by_vp[vp_id] = rig_id
				continue
			var d2: float = mcam.global_position.distance_squared_to(ms.global_position)
			if d2 > max_d2:
				continue
			var prev_best: float = float(best_dist_by_vp.get(vp_id, INF))
			var prev_rig: int = int(_lod0_winner_by_vp.get(vp_id, 0))
			if d2 < prev_best - 0.0001 or (absf(d2 - prev_best) <= 0.0001 and (prev_rig == 0 or rig_id < prev_rig)):
				best_dist_by_vp[vp_id] = d2
				_lod0_winner_by_vp[vp_id] = rig_id
	var my_vp_id: int = vp.get_instance_id()
	var my_rig_id: int = _rig_root.get_instance_id() if _rig_root != null else get_instance_id()
	return int(_lod0_winner_by_vp.get(my_vp_id, my_rig_id)) == my_rig_id


func _update_8_colliders(head_t: Transform3D) -> void:
	var hb: Basis = head_t.basis.orthonormalized()
	var rb: Basis = _rig_root.global_basis.orthonormalized() if _rig_root != null else hb
	var ho: Vector3 = head_t.origin
	var neck_p: Vector3 = ho + hb * Vector3(0.0, -0.09, 0.0)
	var uo: Vector3 = ho + rb * Vector3(0.0, -0.20, 0.0)
	var chest_p: Vector3 = ho + rb * Vector3(0.0, -0.31, 0.0)

	var ext_n: int = _ext_world_a.size()
	var total_n: int = 8 + ext_n
	if _col_a.size() != total_n:
		_col_a.resize(total_n)
		_col_b.resize(total_n)
		_col_r.resize(total_n)

	# 0: Cranium, 1: Forehead/Face, 2: Chin/Jaw, 3: Neck, 4: UpperChest/Bust, 5: UpperBack/Gorget, 6: Shoulder L, 7: Shoulder R
	_col_a[0] = ho + hb * Vector3(0.0, 0.055, 0.005); _col_b[0] = _col_a[0]; _col_r[0] = 0.104
	_col_a[1] = ho + hb * Vector3(0.0, 0.015, -0.018); _col_b[1] = _col_a[1]; _col_r[1] = 0.098
	_col_a[2] = ho + hb * Vector3(0.0, -0.035, -0.030); _col_b[2] = _col_a[2]; _col_r[2] = 0.070
	_col_a[3] = neck_p; _col_b[3] = ho; _col_r[3] = 0.058
	_col_a[4] = chest_p; _col_b[4] = uo + rb * Vector3(0.0, -0.01, -0.032); _col_r[4] = 0.122
	_col_a[5] = uo + rb * Vector3(0.0, 0.045, 0.025); _col_b[5] = _col_a[5]; _col_r[5] = 0.130
	_col_a[6] = uo + rb * Vector3(-0.155, 0.035, 0.0); _col_b[6] = _col_a[6]; _col_r[6] = 0.084
	_col_a[7] = uo + rb * Vector3(0.155, 0.035, 0.0); _col_b[7] = _col_a[7]; _col_r[7] = 0.084

	for ei: int in range(ext_n):
		_col_a[8 + ei] = _ext_world_a[ei]
		_col_b[8 + ei] = _ext_world_b[ei]
		_col_r[8 + ei] = _ext_world_r[ei]


func _resolve_colliders(p: Vector3, pad: float, is_bangs: bool, sx: Transform3D, sx_inv: Transform3D) -> Vector3:
	var out: Vector3 = p
	var n_c: int = _col_a.size()
	# Fast slot-filtered loop: bangs only ever contact 0..3 (Head/Face/Chin/Neck), back contacts 0, 3..n_c
	var start_i: int = 0
	var end_i: int = mini(4, n_c) if is_bangs else n_c
	for ci: int in range(start_i, end_i):
		if not is_bangs and (ci == 1 or ci == 2):
			continue
		var a: Vector3 = _col_a[ci]
		var r: float = _col_r[ci] + pad
		var cl: Vector3 = a
		if ci == 3 or ci == 4 or ci >= 8:
			var ab: Vector3 = _col_b[ci] - a
			var ab2: float = ab.length_squared()
			if ab2 > 1e-6:
				var t: float = clampf((out - a).dot(ab) / ab2, 0.0, 1.0)
				cl = a + ab * t
		var d: Vector3 = out - cl
		var d2: float = d.length_squared()
		if d2 < r * r:
			var dist: float = sqrt(maxf(d2, 1e-10))
			var nrm: Vector3 = (d / dist) if dist > 1e-4 else Vector3(0.0, 1.0, 0.0)
			out = cl + nrm * r

	# 9th dynamic Hat-Brim Upper-Plane/Dome collider when a hat is equipped
	if _hat_compress > 0.01:
		var p_loc: Vector3 = sx_inv * out
		var brim_y: float = _hat_brim_y_local - 0.008
		if p_loc.y > brim_y:
			p_loc.y = lerpf(p_loc.y, brim_y, _hat_compress)
			out = sx * p_loc
	return out


func _process_modification_with_delta(delta: float) -> void:
	_step_hair_solver(delta)


func _step_hair_solver(delta_in: float) -> void:
	var hs: Skeleton3D = get_skeleton()
	if hs == null or _chains.is_empty() or _lod_throttled or _max_active_joints <= 0:
		return
	if not hs.is_inside_tree():
		return
	if hair_physics_config == null:
		hair_physics_config = HairPhysicsConfig.load_active_config()
	if _cached_p.is_empty():
		_refresh_cached_params()
	_ensure_body_bones_cached()
	if _body_skel == null or _b_head < 0:
		return

	var dt: float = delta_in
	if dt <= 0.0001 or dt > 0.10:
		dt = 1.0 / 60.0

	# Hair Skeleton3D is already parented under HairRoot (Head BoneAttachment3D) -> ZERO _body_skel.get_bone_global_pose() calls!
	var sx: Transform3D = hs.global_transform
	var head_t: Transform3D = sx
	var head_pos: Vector3 = head_t.origin

	var head_vel: Vector3 = Vector3.ZERO
	if _has_prev_head and dt > 0.0001:
		head_vel = (head_pos - _prev_head_pos) / dt
	_prev_head_pos = head_pos
	_has_prev_head = true

	var wind_spd: float = _wind_vel_mps_world.length()
	var excited: bool = (wind_spd > 0.05) or _is_jumping or (head_vel.length() > 0.08)
	if excited:
		_activity_blend = minf(1.0, _activity_blend + dt * 6.0)
	else:
		_activity_blend = maxf(0.0, _activity_blend - dt / 0.35)

	# Exact 0.00000 mm calm idle lock when stationary (O(1) fast path when already locked!)
	if _activity_blend <= 0.001:
		_max_deflection_deg = 0.0
		_max_calm_drift_m = 0.0
		if _was_calm_locked:
			return
		for ch: Dictionary in _chains:
			var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
			var rest_pts: PackedVector3Array = ch["rest_pts_skel"] as PackedVector3Array
			var pos_ws: PackedVector3Array = ch["pos_ws"] as PackedVector3Array
			var prev_ws: PackedVector3Array = ch["prev_ws"] as PackedVector3Array
			var vel_ws: PackedVector3Array = ch["vel_ws"] as PackedVector3Array
			for bi: int in bones:
				hs.reset_bone_pose(bi)
			for k: int in range(pos_ws.size()):
				var pw: Vector3 = sx * rest_pts[k]
				pos_ws[k] = pw
				prev_ws[k] = pw
				vel_ws[k] = Vector3.ZERO
			ch["pos_ws"] = pos_ws
			ch["prev_ws"] = prev_ws
			ch["vel_ws"] = vel_ws
		_update_gpu_wave_uniforms(Vector3.ZERO, 0.0)
		_was_calm_locked = true
		return

	# LOD1 (non-hero racers beyond closest 1): skip _update_8_colliders() + CPU XPBD completely; run pure 60 FPS GPU CUSTOM0 wave
	var lod0: bool = _is_lod0()
	if not lod0:
		_sim_time += dt
		if not _was_lod1_gpu_only:
			for ch_l1: Dictionary in _chains:
				var bones_l1: PackedInt32Array = ch_l1["bones"] as PackedInt32Array
				for bi_l1: int in bones_l1:
					hs.reset_bone_pose(bi_l1)
			_was_lod1_gpu_only = true
		var head_b_l1: Basis = head_t.basis.orthonormalized()
		var w_head_l1: Vector3 = head_b_l1.inverse() * _wind_vel_mps_world
		_update_gpu_wave_uniforms(w_head_l1, _activity_blend)
		return

	if _was_calm_locked or _was_lod1_gpu_only:
		# Re-anchor world positions cleanly on wake from calm lock or LOD1 -> LOD0 promotion
		for ch_w: Dictionary in _chains:
			var rest_pts_w: PackedVector3Array = ch_w["rest_pts_skel"] as PackedVector3Array
			var pos_w: PackedVector3Array = ch_w["pos_ws"] as PackedVector3Array
			var prev_w: PackedVector3Array = ch_w["prev_ws"] as PackedVector3Array
			var vel_w: PackedVector3Array = ch_w["vel_ws"] as PackedVector3Array
			for kw: int in range(pos_w.size()):
				var pw2: Vector3 = sx * rest_pts_w[kw]
				pos_w[kw] = pw2
				prev_w[kw] = pw2
				vel_w[kw] = Vector3.ZERO
			ch_w["pos_ws"] = pos_w
			ch_w["prev_ws"] = prev_w
			ch_w["vel_ws"] = vel_w
		_was_calm_locked = false
		_was_lod1_gpu_only = false

	_update_8_colliders(head_t)

	var back_dir_ws: Vector3 = _rig_root.global_basis.z.normalized() if _rig_root != null else Vector3(0.0, 0.0, 1.0)
	var right_dir_ws: Vector3 = _rig_root.global_basis.x.normalized() if _rig_root != null else Vector3(1.0, 0.0, 0.0)
	var up_dir_ws: Vector3 = _rig_root.global_basis.y.normalized() if _rig_root != null else Vector3(0.0, 1.0, 0.0)
	var head_b: Basis = head_t.basis.orthonormalized()
	var head_b_inv: Basis = head_b.inverse()

	var sx_inv: Transform3D = sx.affine_inverse()
	var sb: Basis = sx.basis.orthonormalized()

	var substeps: int = 2
	var iters: int = 1
	var sub_dt: float = dt / float(substeps)

	var len_inertia: float = clampf(length_scale, 0.65, 1.45)
	var k_root_base: float = float(_cached_p.get("k_root", 30.0)) / lerpf(1.0, len_inertia, 0.35)
	var drag_c: float = float(_cached_p.get("drag_coeff", 1.52))
	var lift_c: float = float(_cached_p.get("lift_coeff", 0.56))
	var grav_base: float = 9.81 * float(_cached_p.get("grav_scale", 0.84))
	var damp_fac: float = exp(-float(_cached_p.get("damping", 0.050)) * sub_dt * 60.0)
	var wave_amp: float = float(_cached_p.get("wave_amp", 0.105))
	var wave_k: float = float(_cached_p.get("wave_k", 7.4))
	var wave_omega: float = float(_cached_p.get("wave_omega", 11.2))
	var bang_part_gain: float = float(_cached_p.get("bang_part_gain", 1.15))
	var bang_max_up_rad: float = deg_to_rad(float(_cached_p.get("bang_max_up_deg", 22.0)))
	var cone_max_rad: float = deg_to_rad(float(_cached_p.get("cone_limit_deg", 74.0)))
	var jump_zero_g: float = float(_cached_p.get("jump_zero_g_scale", 0.18))
	var jump_halo: float = float(_cached_p.get("jump_halo_float", 3.8))
	var jump_max_up_sin: float = sin(deg_to_rad(38.0 if hair_class_idx == HairPhysicsConfig.HairPhysicsClass.TIED_STREAMERS else 28.0))
	var jump_air_m: float = float(_cached_p.get("jump_air_mult", 1.45))

	var float_w: float = 0.0
	if _is_jumping and head_vel.y < 0.55:
		float_w = clampf((0.55 - head_vel.y) / 1.45, 0.0, 1.0)
	var eff_grav: float = lerpf(grav_base, grav_base * jump_zero_g, float_w)
	var v_rel_base: Vector3 = _wind_vel_mps_world - head_vel * jump_air_m
	var crown_center_ws: Vector3 = head_pos + head_b * Vector3(0.0, 0.04, 0.0)

	# Determine how many chains fit within _max_active_joints
	var active_chain_count: int = 0
	var joint_acc: int = 0
	for ch_b: Dictionary in _chains:
		var bn: int = (ch_b["bones"] as PackedInt32Array).size()
		if joint_acc + bn <= _max_active_joints:
			joint_acc += bn
			active_chain_count += 1
		else:
			break

	for _sub: int in range(substeps):
		_sim_time += sub_dt
		for ci: int in range(active_chain_count):
			var ch: Dictionary = _chains[ci]
			var rest_pts: PackedVector3Array = ch["rest_pts_skel"] as PackedVector3Array
			var seg_lens: PackedFloat32Array = ch["seg_lens"] as PackedFloat32Array
			var rest_dirs: PackedVector3Array = ch["rest_dirs"] as PackedVector3Array
			var pos_ws: PackedVector3Array = ch["pos_ws"] as PackedVector3Array
			var prev_ws: PackedVector3Array = ch["prev_ws"] as PackedVector3Array
			var vel_ws: PackedVector3Array = ch["vel_ws"] as PackedVector3Array
			var is_bangs: bool = bool(ch["is_bangs"])
			var is_braid: bool = bool(ch["is_braid"])
			var side_sign: float = float(ch["side_sign"])
			var phi: float = float(ch["phi"])
			var n_pts: int = pos_ws.size()

			var root_ws: Vector3 = sx * rest_pts[0]
			pos_ws[0] = root_ws
			prev_ws[0] = root_ws
			vel_ws[0] = head_vel

			# Forehead stagnation-streamline parting on bangs
			var v_eff: Vector3 = v_rel_base
			if is_bangs:
				var w_head: Vector3 = head_b_inv * v_rel_base
				if w_head.z > 0.25:
					var hw_z: float = w_head.z
					var is_center_b: bool = absf(side_sign) < 0.1
					var center_s: float = 0.45 if is_center_b else 1.0
					var part_x: float = side_sign * hw_z * 0.85 * bang_part_gain * center_s
					if is_center_b:
						part_x = (1.0 if sin(phi) >= 0.0 else -1.0) * hw_z * 0.45 * bang_part_gain * center_s
					var lift_y: float = hw_z * (0.42 if is_center_b else 0.34) * bang_part_gain * center_s
					var sweep_z: float = hw_z * 0.44
					v_eff = head_b * Vector3(w_head.x * 0.65 + part_x, w_head.y * 0.70 + lift_y, sweep_z)

			var v_mag: float = v_eff.length()
			var v_dir: Vector3 = (v_eff / v_mag) if v_mag > 0.05 else back_dir_ws
			var n1: Vector3 = v_dir.cross(up_dir_ws)
			if n1.length_squared() < 0.01:
				n1 = v_dir.cross(right_dir_ws)
			n1 = n1.normalized()
			var n2: Vector3 = v_dir.cross(n1).normalized()

			for k: int in range(1, n_pts):
				var s: float = float(k) / float(n_pts - 1)
				var rest_dir_ws: Vector3 = sb * rest_dirs[k - 1]

				var stiff_s: float = k_root_base * pow(1.0 - 0.78 * s, 1.5)
				if is_bangs:
					stiff_s *= 1.35
				elif is_braid:
					stiff_s *= 1.55
				var target_p: Vector3 = pos_ws[k - 1] + rest_dir_ws * seg_lens[k - 1]
				var f_spring: Vector3 = (target_p - pos_ws[k]) * stiff_s

				var rel_v: Vector3 = v_eff - vel_ws[k]
				var rel_spd: float = minf(rel_v.length(), 28.0)
				var seg_scale: float = (0.78 if is_bangs else (0.72 if is_braid else 1.0)) * (0.45 + 0.75 * s)
				var f_aero: Vector3 = rel_v * (0.046 * drag_c * rel_spd * seg_scale)
				if not is_bangs and v_mag > 1.0:
					f_aero += up_dir_ws * (0.012 * lift_c * minf(v_mag * v_mag, 580.0) * (0.35 + 0.65 * s))

				var f_wave: Vector3 = Vector3.ZERO
				if v_mag > 0.8:
					var w_ph: float = wave_k * s - wave_omega * _sim_time + phi
					var w_env: float = minf(v_mag * v_mag, 560.0) * pow(s, 1.2) * (0.55 if is_bangs else 1.0)
					f_wave = (n1 * sin(w_ph) + n2 * 0.45 * cos(1.6 * w_ph + 1.7 * phi)) * (wave_amp * 0.16 * w_env)

				var f_halo: Vector3 = Vector3.ZERO
				if float_w > 0.01:
					var rad_out: Vector3 = pos_ws[k] - crown_center_ws
					rad_out.y = 0.0
					rad_out = rad_out.normalized() if rad_out.length_squared() > 1e-5 else back_dir_ws
					var up_boost: float = 0.85 if not is_bangs else 0.55
					f_halo = (rad_out * 0.85 + up_dir_ws * up_boost) * (jump_halo * float_w * (0.40 + 0.60 * s))

				var f_grav: Vector3 = Vector3(0.0, -eff_grav * (0.45 + 0.55 * s), 0.0)
				var acc: Vector3 = f_spring + f_aero + f_wave + f_halo + f_grav
				if acc.length() > 125.0:
					acc = acc.normalized() * 125.0

				var p_cur: Vector3 = pos_ws[k]
				prev_ws[k] = p_cur
				var v_next: Vector3 = (vel_ws[k] + acc * sub_dt) * damp_fac
				if v_next.length() > 9.5:
					v_next = v_next.normalized() * 9.5
				pos_ws[k] = p_cur + v_next * sub_dt

			for _it: int in range(iters):
				var do_collide: bool = (_it == iters - 1)
				for k: int in range(1, n_pts):
					var par: Vector3 = pos_ws[k - 1]
					var d: Vector3 = pos_ws[k] - par
					var l: float = d.length()
					var rest_d_ws: Vector3 = sb * rest_dirs[k - 1]
					var cur_dir: Vector3 = (d / l) if l > 1e-5 else rest_d_ws

					var s_k: float = float(k) / float(n_pts - 1)
					var lim_rad: float = (bang_max_up_rad * lerpf(0.24, 1.0, s_k)) if is_bangs else (cone_max_rad * lerpf(0.48, 1.0, s_k))
					var dot_r: float = clampf(cur_dir.dot(rest_d_ws), -1.0, 1.0)
					var ang: float = acos(dot_r)
					if ang > lim_rad:
						var axis: Vector3 = rest_d_ws.cross(cur_dir)
						if axis.length_squared() > 1e-6:
							cur_dir = rest_d_ws.rotated(axis.normalized(), lim_rad)
					if is_bangs:
						var local_d: Vector3 = head_b_inv * cur_dir
						if local_d.y > sin(lim_rad):
							local_d.y = sin(lim_rad)
							cur_dir = (head_b * local_d).normalized()
					elif _is_jumping and cur_dir.y > jump_max_up_sin:
						cur_dir.y = jump_max_up_sin
						if cur_dir.length_squared() > 1e-6:
							cur_dir = cur_dir.normalized()

					var proj_p: Vector3 = par + cur_dir * seg_lens[k - 1]
					if do_collide:
						var col_pad: float = 0.010 if is_bangs else 0.014
						proj_p = _resolve_colliders(proj_p, col_pad, is_bangs, sx, sx_inv)
					var d2: Vector3 = proj_p - par
					var l2: float = d2.length()
					pos_ws[k] = (par + (d2 / l2) * seg_lens[k - 1]) if l2 > 1e-5 else (par + rest_d_ws * seg_lens[k - 1])

			for k: int in range(1, n_pts):
				vel_ws[k] = (pos_ws[k] - prev_ws[k]) / sub_dt
			ch["pos_ws"] = pos_ws
			ch["prev_ws"] = prev_ws
			ch["vel_ws"] = vel_ws

	# Apply twist-free shortest-arc local rotations to hair Skeleton3D
	var max_deg: float = 0.0
	for ci: int in range(active_chain_count):
		var ch: Dictionary = _chains[ci]
		var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
		var parent_bi: int = int(ch["parent_bi"])
		var b_rest_locals: Array = ch["b_rest_locals"] as Array
		var q_rest_locals: Array = ch["q_rest_locals"] as Array
		var rest_dirs_in_bone: PackedVector3Array = ch["rest_dirs_in_bone"] as PackedVector3Array
		var rest_dirs: PackedVector3Array = ch["rest_dirs"] as PackedVector3Array
		var pos_ws: PackedVector3Array = ch["pos_ws"] as PackedVector3Array
		var n_b: int = bones.size()

		var pts_sk: PackedVector3Array = ch["pts_sk"] as PackedVector3Array
		for k: int in range(n_b + 1):
			pts_sk[k] = sx_inv * pos_ws[k]

		var parent_g_basis: Basis = hs.get_bone_global_pose(parent_bi).basis.orthonormalized() if parent_bi >= 0 else Basis.IDENTITY
		for k: int in range(n_b):
			var bi: int = bones[k]
			var b_rest_local: Basis = b_rest_locals[k] as Basis
			var expected_g_b: Basis = parent_g_basis * b_rest_local
			var exp_dir_sk: Vector3 = (expected_g_b * rest_dirs_in_bone[k]).normalized()
			var cur_dir_sk: Vector3 = (pts_sk[k + 1] - pts_sk[k]).normalized()
			var q_delta_sk: Quaternion = Quaternion(exp_dir_sk, cur_dir_sk)
			var new_g_b: Basis = Basis(q_delta_sk) * expected_g_b
			var local_pose_b: Basis = (parent_g_basis.inverse() * new_g_b).orthonormalized()
			var q_blended: Quaternion = (q_rest_locals[k] as Quaternion).slerp(local_pose_b.get_rotation_quaternion(), _activity_blend)
			hs.set_bone_pose_rotation(bi, q_blended)
			parent_g_basis = (parent_g_basis * Basis(q_blended)).orthonormalized()
			var ang_deg: float = rad_to_deg(acos(clampf(rest_dirs[k].dot(cur_dir_sk), -1.0, 1.0)))
			max_deg = maxf(max_deg, ang_deg)
	_max_deflection_deg = max_deg

	# Sync Connected-Island Per-Lock GPU Wave uniforms
	var wind_head_loc: Vector3 = head_b_inv * v_rel_base
	_update_gpu_wave_uniforms(wind_head_loc, _activity_blend)


func _update_gpu_wave_uniforms(wind_loc: Vector3, blend: float) -> void:
	if _gpu_mats.is_empty():
		return
	var amp: float = float(_cached_p.get("gpu_wave_amp", 0.0095)) * blend
	var wk: float = float(_cached_p.get("gpu_wave_k", 8.0))
	var wom: float = float(_cached_p.get("gpu_wave_omega", 11.2))
	var t_send: float = _sim_time if amp > 0.00001 else 0.0
	if is_equal_approx(amp, _last_gpu_amp) \
		and is_equal_approx(wk, _last_gpu_k) \
		and is_equal_approx(wom, _last_gpu_omega) \
		and is_equal_approx(t_send, _last_gpu_time) \
		and wind_loc.distance_squared_to(_last_gpu_wind) < 1e-6:
		return
	_last_gpu_amp = amp
	_last_gpu_k = wk
	_last_gpu_omega = wom
	_last_gpu_time = t_send
	_last_gpu_wind = wind_loc
	for sm: ShaderMaterial in _gpu_mats:
		if sm == null or not is_instance_valid(sm):
			continue
		sm.set_shader_parameter("hair_wave_amp", amp)
		sm.set_shader_parameter("hair_wave_k", wk)
		sm.set_shader_parameter("hair_wave_omega", wom)
		sm.set_shader_parameter("hair_wave_time", t_send)
		sm.set_shader_parameter("hair_wind_local", wind_loc)


static func _discover_hair_chains(skel: Skeleton3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var count: int = skel.get_bone_count()
	var children_map: Dictionary = {}
	for i: int in range(count):
		var p: int = skel.get_bone_parent(i)
		if not children_map.has(p):
			children_map[p] = []
		(children_map[p] as Array).append(i)
	for i: int in range(count):
		var nm: String = skel.get_bone_name(i)
		if not nm.begins_with("HairDyn_"):
			continue
		var p: int = skel.get_bone_parent(i)
		var p_nm: String = skel.get_bone_name(p) if p >= 0 else ""
		if p_nm.begins_with("HairDyn_"):
			continue
		var chain: PackedInt32Array = PackedInt32Array([i])
		var cur: int = i
		while true:
			var kids: Array = children_map.get(cur, []) as Array
			var next_b: int = -1
			for kb: Variant in kids:
				var ki: int = int(kb)
				if skel.get_bone_name(ki).begins_with("HairDyn_"):
					next_b = ki
					break
			if next_b < 0:
				break
			chain.append(next_b)
			cur = next_b
		if chain.size() >= 2:
			out.append({"bones": chain})
	return out
