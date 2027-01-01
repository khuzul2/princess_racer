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

const LOD0_MAX_ACTIVE_CHARACTERS: int = 8
const LOD0_HERO_DIST_M: float = 18.0

static var _registered_modifiers: Array[AnimeHairPhysicsModifier3D] = []
static var _lod0_cache_frame: int = -1
static var _lod0_winner_by_vp: Dictionary = {}
static var _lod0_rigs_scratch: Dictionary = {}
static var _lod0_sort_rigs: PackedInt64Array = PackedInt64Array()
static var _lod0_sort_d2: PackedFloat32Array = PackedFloat32Array()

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
var manual_step_mode: bool = false

var _body_skel: Skeleton3D = null
var _rig_root: Node3D = null
var _gpu_mats: Array[ShaderMaterial] = []
var _chains: Array[Dictionary] = []
var _cached_p: Dictionary = {}

var _b_head: int = -1
var _b_neck: int = -1
var _b_chest: int = -1
var _b_uchest: int = -1
var _b_lua: int = -1
var _b_rua: int = -1
var _body_bones_cached: bool = false
var _bust_morph: float = 0.0
var _shoulder_morph: float = 0.0
var _body_bulk_morph: float = 0.0

var _sim_time: float = 0.0
var _activity_blend: float = 0.0
var _was_calm_locked: bool = false
var _was_lod1_gpu_only: bool = false
var _prev_head_pos: Vector3 = Vector3.ZERO
var _prev_head_quat: Quaternion = Quaternion.IDENTITY
var _prev_head_omega_ws: Vector3 = Vector3.ZERO
var _last_contact_normal: Vector3 = Vector3.ZERO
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

# 9th dynamic Hat-Brim collider state (in HairRoot / hair skeleton local space) + 10th Ground-Plane Floor barrier (for Dodge-Roll!)
var _hat_compress: float = 0.0
var _hat_brim_y_local: float = 0.065
var ground_floor_collision_enabled: bool = true
var ground_floor_offset_y: float = 0.022

# The cape she wears: her back hair lies over it, not through it
const BACK_COVER_PAD: float = 0.024
## Hair this far in front of the cape is on her chest and stays there
const BACK_COVER_REACH: float = 0.14
var _cover: TriangleMesh = null
var _cover_bone: int = -1
var _cover_bind: Transform3D = Transform3D.IDENTITY
var _cover_xf: Transform3D = Transform3D.IDENTITY # the cape's mesh space -> world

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


func update_morph_profile(profile: PrincessProfile) -> void:
	if profile == null:
		_bust_morph = 0.0
		_shoulder_morph = 0.0
		_body_bulk_morph = 0.0
		return
	var mw: Dictionary = profile.morph_weights
	_bust_morph = clampf(float(mw.get("Body_Bust_Size", 0.0)), -0.5, 1.25)
	_shoulder_morph = clampf(float(mw.get("Body_Shoulder_Width", 0.0)), -0.5, 1.25)
	var stocky_v: float = maxf(0.0, -profile.stocky_slender) + maxf(0.0, float(mw.get("Body_Frame_Stocky", 0.0)))
	var slender_v: float = maxf(0.0, profile.stocky_slender) + maxf(0.0, float(mw.get("Body_Frame_Slender", 0.0)))
	_body_bulk_morph = clampf(
		0.55 * maxf(profile.fat_mass, float(mw.get("Body_Fat_Mass", 0.0)))
		+ 0.45 * maxf(profile.muscle_mass, float(mw.get("Body_Muscle_Mass", 0.0)))
		+ 0.40 * stocky_v
		- 0.30 * slender_v,
		-0.35,
		1.25
	)


func set_wind_and_jump_state(wind_mps_world: Vector3, is_jumping_now: bool) -> void:
	_wind_vel_mps_world = wind_mps_world
	_is_jumping = is_jumping_now


func set_hat_collider_state(hat_compress: float, hat_brim_y_local: float) -> void:
	_hat_compress = clampf(hat_compress, 0.0, 1.0)
	_hat_brim_y_local = hat_brim_y_local


## `cover` is the cape's drape in the space of its mesh, which `bind` of `bone` takes into the body; null without a cape
func set_back_cover(cover: TriangleMesh, bone: int = -1, bind: Transform3D = Transform3D.IDENTITY) -> void:
	if cover == null and _cover == null:
		return
	# another cape, or none: her hair forgets how it lay and hangs as modelled until it has settled anew
	var hs: Skeleton3D = get_skeleton()
	for ch: Dictionary in _chains:
		if ch.has("drape_q"):
			ch.erase("drape_q")
			if hs != null:
				for b: int in ch["bones"] as PackedInt32Array:
					hs.reset_bone_pose(b)
	_cover = cover
	_cover_bone = bone
	_cover_bind = bind
	_was_calm_locked = false # her hair has to settle anew


func _update_cover_space() -> void:
	if _cover != null and _body_skel != null and _body_skel.is_inside_tree() and _cover_bone >= 0:
		_cover_xf = _body_skel.global_transform * _body_skel.get_bone_global_pose(_cover_bone) * _cover_bind


func _over_cover(p: Vector3) -> Vector3:
	var q: Vector3 = _cover_xf.affine_inverse() * p
	var hit: Dictionary = _cover.intersect_segment(Vector3(q.x, q.y, -0.4), Vector3(q.x, q.y, 0.9))
	if hit.is_empty():
		return p
	var over: float = (hit.position as Vector3).z + BACK_COVER_PAD
	if q.z >= over or q.z < over - BACK_COVER_REACH:
		return p
	q.z = over
	return _cover_xf * q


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


func _compute_symmetric_chain_link_caps() -> PackedInt32Array:
	var n_c: int = _chains.size()
	var caps: PackedInt32Array = PackedInt32Array()
	caps.resize(n_c)
	if _max_active_joints <= 0 or n_c == 0:
		return caps
	var total_full: int = get_total_joint_count()
	if total_full <= _max_active_joints:
		for ci: int in range(n_c):
			caps[ci] = (_chains[ci]["bones"] as PackedInt32Array).size()
		return caps
	if _max_active_joints >= 2 * n_c:
		var per_chain: int = _max_active_joints / n_c
		var rem_extra: int = _max_active_joints - (per_chain * n_c)
		# Distribute any extra pairs symmetrically in pairs of 2 so bilateral L/R chains always match!
		for ci: int in range(n_c):
			var full_b: int = (_chains[ci]["bones"] as PackedInt32Array).size()
			var bonus: int = 0
			if rem_extra >= 2 and (ci % 2 == 0) and (ci + 1 < n_c):
				var full_next: int = (_chains[ci + 1]["bones"] as PackedInt32Array).size()
				if per_chain < full_b and per_chain < full_next:
					bonus = 1
			caps[ci] = mini(full_b, per_chain + bonus)
			if bonus == 1:
				caps[ci + 1] = mini((_chains[ci + 1]["bones"] as PackedInt32Array).size(), per_chain + 1)
				rem_extra -= 2
		# Ensure odd partner wasn't overwritten if bonus applied
		var pair_idx: int = 0
		var budget_rem: int = _max_active_joints - (per_chain * n_c)
		while pair_idx + 1 < n_c:
			var fb0: int = (_chains[pair_idx]["bones"] as PackedInt32Array).size()
			var fb1: int = (_chains[pair_idx + 1]["bones"] as PackedInt32Array).size()
			var add_b: int = 1 if (budget_rem >= 2 and per_chain < fb0 and per_chain < fb1) else 0
			caps[pair_idx] = mini(fb0, per_chain + add_b)
			caps[pair_idx + 1] = mini(fb1, per_chain + add_b)
			if add_b == 1:
				budget_rem -= 2
			pair_idx += 2
		if (n_c % 2) == 1:
			var last_fb: int = (_chains[n_c - 1]["bones"] as PackedInt32Array).size()
			caps[n_c - 1] = mini(last_fb, per_chain + (1 if budget_rem >= 1 and per_chain < last_fb else 0))
		return caps
	# Tight budget (< 2 links per chain): activate bilateral pairs (0,1), (2,3)... with 2 links each; never split a pair!
	var rem: int = _max_active_joints
	var pi: int = 0
	while pi + 1 < n_c and rem >= 4:
		caps[pi] = mini(2, (_chains[pi]["bones"] as PackedInt32Array).size())
		caps[pi + 1] = mini(2, (_chains[pi + 1]["bones"] as PackedInt32Array).size())
		rem -= (caps[pi] + caps[pi + 1])
		pi += 2
	if pi == n_c - 1 and rem >= 2:
		caps[pi] = mini(2, (_chains[pi]["bones"] as PackedInt32Array).size())
	return caps


func get_active_joint_count() -> int:
	if not active or _lod_throttled or _max_active_joints <= 0:
		return 0
	var caps: PackedInt32Array = _compute_symmetric_chain_link_caps()
	var used: int = 0
	for c_len: int in caps:
		used += c_len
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
	_prev_head_omega_ws = Vector3.ZERO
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
		if bname0.contains("_L") or bname0.contains("BraidL") or rest_pts_skel[0].x < -0.018:
			side_sign = -1.0
		elif bname0.contains("_R") or bname0.contains("BraidR") or rest_pts_skel[0].x > 0.018:
			side_sign = 1.0
		var is_braid: bool = bname0.to_lower().contains("braid")
		var sym_group: int = (chain_idx / 2) if (is_braid or absf(side_sign) > 0.5) else chain_idx
		var phi: float = fposmod(float(sym_group) * 2.13 + (1.1 if is_bangs_slot else 0.0), TAU)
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
		var contact_nrms: PackedVector3Array = PackedVector3Array()
		contact_nrms.resize(n_pts)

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
			"contact_nrms": contact_nrms,
			"is_bangs": is_bangs_slot or bname0.contains("Bangs"),
			"is_braid": is_braid,
			"side_sign": side_sign,
			"phi": phi,
			"cur_q_locals": q_rest_locals.duplicate(),
		})
	_activity_blend = 0.0
	_was_calm_locked = false # the new chains have to settle over the cape again
	_has_prev_head = false
	_prev_head_omega_ws = Vector3.ZERO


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
	_b_lua = _body_skel.find_bone("LeftUpperArm")
	_b_rua = _body_skel.find_bone("RightUpperArm")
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
		for vp_clear_k: Variant in _lod0_winner_by_vp.keys():
			(_lod0_winner_by_vp[vp_clear_k] as Dictionary).clear()
		for vp_scr_k: Variant in _lod0_rigs_scratch.keys():
			(_lod0_rigs_scratch[vp_scr_k] as Dictionary).clear()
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
			if not _lod0_rigs_scratch.has(vp_id):
				_lod0_rigs_scratch[vp_id] = {}
			var vp_rigs: Dictionary = _lod0_rigs_scratch[vp_id] as Dictionary
			var d2: float = 0.0
			if mcam != null:
				d2 = mcam.global_position.distance_squared_to(ms.global_position)
				if d2 > max_d2:
					continue
			var prev_d2: float = float(vp_rigs.get(rig_id, INF))
			if d2 < prev_d2:
				vp_rigs[rig_id] = d2
		for vp_key: Variant in _lod0_rigs_scratch.keys():
			var vp_id_k: int = int(vp_key)
			var vp_rigs_k: Dictionary = _lod0_rigs_scratch[vp_id_k] as Dictionary
			var n_rigs: int = vp_rigs_k.size()
			if n_rigs == 0:
				continue
			_lod0_sort_rigs.resize(n_rigs)
			_lod0_sort_d2.resize(n_rigs)
			var idx_r: int = 0
			for rig_key: Variant in vp_rigs_k.keys():
				_lod0_sort_rigs[idx_r] = int(rig_key)
				_lod0_sort_d2[idx_r] = float(vp_rigs_k[rig_key])
				idx_r += 1
			for si: int in range(1, n_rigs):
				var cur_r: int = _lod0_sort_rigs[si]
				var cur_d: float = _lod0_sort_d2[si]
				var sj: int = si - 1
				while sj >= 0:
					var prev_d: float = _lod0_sort_d2[sj]
					var prev_r: int = _lod0_sort_rigs[sj]
					var swap_needed: bool = (cur_d < prev_d - 0.0001) or (absf(cur_d - prev_d) <= 0.0001 and cur_r < prev_r)
					if not swap_needed:
						break
					_lod0_sort_rigs[sj + 1] = prev_r
					_lod0_sort_d2[sj + 1] = prev_d
					sj -= 1
				_lod0_sort_rigs[sj + 1] = cur_r
				_lod0_sort_d2[sj + 1] = cur_d
			if not _lod0_winner_by_vp.has(vp_id_k):
				_lod0_winner_by_vp[vp_id_k] = {}
			var winners_set: Dictionary = _lod0_winner_by_vp[vp_id_k] as Dictionary
			var take_n: int = mini(n_rigs, LOD0_MAX_ACTIVE_CHARACTERS)
			for ei: int in range(take_n):
				winners_set[_lod0_sort_rigs[ei]] = true
	var my_vp_id: int = vp.get_instance_id()
	var my_rig_id: int = _rig_root.get_instance_id() if _rig_root != null else get_instance_id()
	if not _lod0_winner_by_vp.has(my_vp_id):
		return false
	var my_winners: Dictionary = _lod0_winner_by_vp[my_vp_id] as Dictionary
	return my_winners.has(my_rig_id)


func _update_8_colliders(head_t: Transform3D) -> void:
	var hb: Basis = head_t.basis.orthonormalized()
	var rb: Basis = _rig_root.global_basis.orthonormalized() if _rig_root != null else hb
	var ho: Vector3 = head_t.origin
	var neck_p: Vector3 = ho + hb * Vector3(0.0, -0.09, 0.0)
	var uo: Vector3 = ho + rb * Vector3(0.0, -0.20, 0.0)
	var chest_p: Vector3 = ho + rb * Vector3(0.0, -0.31, 0.0)
	var sh_x_ext: float = 0.155 + 0.018 * _shoulder_morph
	var sh_l_p: Vector3 = uo + rb * Vector3(-sh_x_ext, 0.035, 0.0)
	var sh_r_p: Vector3 = uo + rb * Vector3(sh_x_ext, 0.035, 0.0)
	if _body_skel != null and _body_skel.is_inside_tree():
		var b_xf: Transform3D = _body_skel.global_transform
		if _b_neck >= 0:
			neck_p = b_xf * _body_skel.get_bone_global_pose(_b_neck).origin
		if _b_uchest >= 0:
			uo = b_xf * _body_skel.get_bone_global_pose(_b_uchest).origin
		if _b_chest >= 0:
			chest_p = b_xf * _body_skel.get_bone_global_pose(_b_chest).origin
		if _b_lua >= 0:
			sh_l_p = b_xf * _body_skel.get_bone_global_pose(_b_lua).origin + rb * Vector3(-0.018 * _shoulder_morph, 0.010, 0.0)
		if _b_rua >= 0:
			sh_r_p = b_xf * _body_skel.get_bone_global_pose(_b_rua).origin + rb * Vector3(0.018 * _shoulder_morph, 0.010, 0.0)

	var ext_n: int = _ext_world_a.size()
	var total_n: int = 8 + ext_n
	if _col_a.size() != total_n:
		_col_a.resize(total_n)
		_col_b.resize(total_n)
		_col_r.resize(total_n)

	var bust_pos: float = maxf(0.0, _bust_morph)
	# 0: Cranium, 1: Forehead/Face, 2: Chin/Jaw, 3: Neck, 4: UpperChest/Bust, 5: UpperBack/Gorget, 6: Clavicle-Shoulder L, 7: Clavicle-Shoulder R
	_col_a[0] = ho + hb * Vector3(0.0, 0.055, 0.005); _col_b[0] = _col_a[0]; _col_r[0] = 0.104
	_col_a[1] = ho + hb * Vector3(0.0, 0.015, -0.018); _col_b[1] = _col_a[1]; _col_r[1] = 0.098
	_col_a[2] = ho + hb * Vector3(0.0, -0.035, -0.030); _col_b[2] = _col_a[2]; _col_r[2] = 0.070
	_col_a[3] = neck_p; _col_b[3] = ho; _col_r[3] = 0.058 + 0.006 * _body_bulk_morph
	_col_a[4] = chest_p + rb * Vector3(0.0, 0.0, -0.016 * bust_pos); _col_b[4] = uo + rb * Vector3(0.0, -0.01, -0.032 - 0.024 * bust_pos); _col_r[4] = 0.122 + 0.022 * _bust_morph + 0.014 * _body_bulk_morph
	_col_a[5] = uo + rb * Vector3(0.0, 0.045, 0.025); _col_b[5] = chest_p + rb * Vector3(0.0, 0.020, 0.030); _col_r[5] = 0.130 + 0.014 * _body_bulk_morph
	_col_a[6] = uo + rb * Vector3(-0.105, 0.038, 0.004); _col_b[6] = sh_l_p; _col_r[6] = 0.084 + 0.009 * _body_bulk_morph
	_col_a[7] = uo + rb * Vector3(0.105, 0.038, 0.004); _col_b[7] = sh_r_p; _col_r[7] = 0.084 + 0.009 * _body_bulk_morph

	for ei: int in range(ext_n):
		_col_a[8 + ei] = _ext_world_a[ei]
		_col_b[8 + ei] = _ext_world_b[ei]
		_col_r[8 + ei] = _ext_world_r[ei]


func _resolve_colliders(p: Vector3, pad: float, is_bangs: bool, sx: Transform3D, sx_inv: Transform3D) -> Vector3:
	_last_contact_normal = Vector3.ZERO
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
		if ci >= 3:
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
			_last_contact_normal = nrm

	if _cover != null and not is_bangs:
		var over: Vector3 = _over_cover(out)
		if over != out:
			out = over
			_last_contact_normal = _cover_xf.basis.z.normalized()

	# 9th dynamic Hat-Brim Upper-Plane/Dome collider when a hat is equipped
	if _hat_compress > 0.01:
		var p_loc: Vector3 = sx_inv * out
		var brim_y: float = _hat_brim_y_local - 0.008
		if p_loc.y > brim_y:
			p_loc.y = lerpf(p_loc.y, brim_y, _hat_compress)
			out = sx * p_loc
			_last_contact_normal = (sx.basis * Vector3(0.0, -1.0, 0.0)).normalized()

	# 10th Ground-Plane Floor barrier (prevents twin braids from stabbing underground like rigid stilts during inverted Dodge-Roll!)
	if ground_floor_collision_enabled and _ext_world_a.is_empty() and _rig_root != null and _rig_root.is_inside_tree():
		var floor_y: float = _rig_root.global_position.y + ground_floor_offset_y + pad
		if out.y < floor_y:
			var pen_y: float = floor_y - out.y
			out.y = floor_y
			var aft_slide: Vector3 = _rig_root.global_basis.z.normalized()
			out += aft_slide * minf(0.032, pen_y * 0.45)
			_last_contact_normal = Vector3.UP
	return out


func _process_modification_with_delta(delta: float) -> void:
	if manual_step_mode:
		_apply_cached_chain_rotations()
		return
	_step_hair_solver(delta)


func _apply_cached_chain_rotations() -> void:
	var hs: Skeleton3D = get_skeleton()
	if hs == null:
		return
	var chain_caps: PackedInt32Array = _compute_symmetric_chain_link_caps()
	for ci: int in range(_chains.size()):
		var ch: Dictionary = _chains[ci]
		var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
		var cur_q: Array = ch["cur_q_locals"] as Array
		var active_b_c: int = mini(bones.size(), mini(chain_caps[ci], cur_q.size()))
		if active_b_c < 2 or _activity_blend <= 0.001:
			for bi_r: int in bones:
				hs.reset_bone_pose(bi_r)
			continue
		for k: int in range(active_b_c):
			hs.set_bone_pose_rotation(bones[k], cur_q[k] as Quaternion)
		for k_rem: int in range(active_b_c, bones.size()):
			hs.reset_bone_pose(bones[k_rem])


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

	# Hair Skeleton3D is parented under HairRoot (Head BoneAttachment3D) -> Head transform comes from hs.global_transform
	# (read-only _body_skel neck/chest/shoulder poses are queried only when active & LOD0 inside _update_8_colliders).
	var sx: Transform3D = hs.global_transform
	var head_t: Transform3D = sx
	var head_pos: Vector3 = head_t.origin

	var head_quat: Quaternion = head_t.basis.orthonormalized().get_rotation_quaternion()
	var head_vel: Vector3 = Vector3.ZERO
	var head_omega_ws: Vector3 = Vector3.ZERO
	var head_alpha_ws: Vector3 = Vector3.ZERO
	if _has_prev_head and dt > 0.0001:
		var d_pos_raw: float = head_pos.distance_to(_prev_head_pos)
		var dq: Quaternion = head_quat * _prev_head_quat.inverse()
		if dq.w < 0.0:
			dq = -dq
		var dq_ang: float = 2.0 * acos(clampf(dq.w, -1.0, 1.0))
		# Guard against instantaneous camera-cut / Quad-View turntable teleports (>0.40 m or >38 deg in a single frame):
		# rigidly carry already-solved hair strands into the new head frame without double-stepping or synthetic 100 m/s impulse!
		if d_pos_raw > 0.40 or dq_ang > deg_to_rad(38.0):
			var prev_ht: Transform3D = Transform3D(Basis(_prev_head_quat), _prev_head_pos)
			var rel_xf: Transform3D = head_t * prev_ht.affine_inverse()
			for ch_tp: Dictionary in _chains:
				var pos_tp: PackedVector3Array = ch_tp["pos_ws"] as PackedVector3Array
				var prev_tp: PackedVector3Array = ch_tp["prev_ws"] as PackedVector3Array
				var vel_tp: PackedVector3Array = ch_tp["vel_ws"] as PackedVector3Array
				for kt: int in range(pos_tp.size()):
					pos_tp[kt] = rel_xf * pos_tp[kt]
					prev_tp[kt] = rel_xf * prev_tp[kt]
					vel_tp[kt] = rel_xf.basis * vel_tp[kt]
				ch_tp["pos_ws"] = pos_tp
				ch_tp["prev_ws"] = prev_tp
				ch_tp["vel_ws"] = vel_tp
			_prev_head_pos = head_pos
			_prev_head_quat = head_quat
			var head_b_tp: Basis = head_t.basis.orthonormalized()
			_update_gpu_wave_uniforms(head_b_tp.inverse() * _wind_vel_mps_world, _activity_blend)
			return
		head_vel = (head_pos - _prev_head_pos) / dt
		if dq_ang > 1e-4 and dq_ang < PI:
			var sin_half: float = sqrt(maxf(1.0 - dq.w * dq.w, 1e-8))
			var dq_axis: Vector3 = Vector3(dq.x, dq.y, dq.z) / sin_half
			head_omega_ws = (dq_axis * (dq_ang / dt)).limit_length(14.0)
		head_alpha_ws = ((head_omega_ws - _prev_head_omega_ws) / dt).limit_length(48.0)
	_prev_head_pos = head_pos
	_prev_head_quat = head_quat
	_prev_head_omega_ws = head_omega_ws
	_has_prev_head = true

	var wind_spd: float = _wind_vel_mps_world.length()
	var omega_spd: float = head_omega_ws.length()
	var excited: bool = (wind_spd > 0.05) or _is_jumping or (head_vel.length() > 0.08) or (omega_spd > 0.16)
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
		if _cover != null:
			_settle_over_cover(hs, sx)
		_update_gpu_wave_uniforms(Vector3.ZERO, 0.0)
		_was_calm_locked = true
		return

	# LOD1 (distant racers beyond 8 active hero racers / > 18 m): skip _update_8_colliders() + CPU XPBD completely; run pure 60 FPS GPU CUSTOM0 wave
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
		var spin_l1_ws: Vector3 = -head_omega_ws.cross(head_b_l1 * Vector3(0.0, -0.14, 0.10)) * 0.85 if omega_spd > 0.16 else Vector3.ZERO
		var w_head_l1: Vector3 = head_b_l1.inverse() * (_wind_vel_mps_world + spin_l1_ws)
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
	_update_cover_space()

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

	# Symmetric per-chain link budgeting so bilateral L/R chains (e.g. twin braids) ALWAYS animate together!
	var chain_caps: PackedInt32Array = _compute_symmetric_chain_link_caps()
	var n_chains_total: int = _chains.size()

	for _sub: int in range(substeps):
		_sim_time += sub_dt
		for ci: int in range(n_chains_total):
			var active_b: int = chain_caps[ci]
			if active_b < 2:
				continue
			var ch: Dictionary = _chains[ci]
			var rest_pts: PackedVector3Array = ch["rest_pts_skel"] as PackedVector3Array
			var seg_lens: PackedFloat32Array = ch["seg_lens"] as PackedFloat32Array
			var rest_dirs: PackedVector3Array = ch["rest_dirs"] as PackedVector3Array
			var pos_ws: PackedVector3Array = ch["pos_ws"] as PackedVector3Array
			var prev_ws: PackedVector3Array = ch["prev_ws"] as PackedVector3Array
			var vel_ws: PackedVector3Array = ch["vel_ws"] as PackedVector3Array
			var contact_nrms: PackedVector3Array = ch["contact_nrms"] as PackedVector3Array
			var is_bangs: bool = bool(ch["is_bangs"])
			var is_braid: bool = bool(ch["is_braid"])
			var side_sign: float = float(ch["side_sign"])
			var phi: float = float(ch["phi"])
			var n_pts: int = mini(pos_ws.size(), active_b + 1)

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

				var r_head: Vector3 = pos_ws[k] - head_pos
				var v_rot_node: Vector3 = head_omega_ws.cross(r_head)
				var rel_v: Vector3 = v_eff - v_rot_node * 0.72 - vel_ws[k]
				var rel_spd: float = minf(rel_v.length(), 28.0)
				var seg_scale: float = (0.78 if is_bangs else (0.72 if is_braid else 1.0)) * (0.45 + 0.75 * s)
				var f_aero: Vector3 = rel_v * (0.046 * drag_c * rel_spd * seg_scale)
				if not is_bangs and v_mag > 1.0:
					f_aero += up_dir_ws * (0.012 * lift_c * minf(v_mag * v_mag, 580.0) * (0.35 + 0.65 * s))

				var f_rot: Vector3 = Vector3.ZERO
				if omega_spd > 0.12:
					var rot_scale: float = (0.30 if is_bangs else (0.72 if is_braid else 1.0)) * (0.35 + 0.65 * s)
					var f_euler: Vector3 = -head_alpha_ws.cross(r_head) * 0.42
					var f_centrifugal: Vector3 = -head_omega_ws.cross(v_rot_node) * 0.34
					f_rot = (f_euler + f_centrifugal).limit_length(24.0) * rot_scale

				var eff_wave_spd: float = maxf(v_mag, v_rot_node.length() * 0.85)
				var f_wave: Vector3 = Vector3.ZERO
				if eff_wave_spd > 0.8:
					var w_ph: float = wave_k * s - wave_omega * _sim_time + phi
					var w_env: float = minf(eff_wave_spd * eff_wave_spd, 560.0) * pow(s, 1.2) * (0.55 if is_bangs else 1.0)
					var lat_mirror: float = side_sign if absf(side_sign) > 0.5 else 1.0
					f_wave = (n1 * (lat_mirror * sin(w_ph)) + n2 * 0.45 * cos(1.6 * w_ph + 1.7 * phi)) * (wave_amp * 0.16 * w_env)

				var f_halo: Vector3 = Vector3.ZERO
				if float_w > 0.01:
					var rad_out: Vector3 = pos_ws[k] - crown_center_ws
					rad_out.y = 0.0
					rad_out = rad_out.normalized() if rad_out.length_squared() > 1e-5 else back_dir_ws
					var up_boost: float = 0.85 if not is_bangs else 0.55
					f_halo = (rad_out * 0.85 + up_dir_ws * up_boost) * (jump_halo * float_w * (0.40 + 0.60 * s))

				var f_grav: Vector3 = Vector3(0.0, -eff_grav * (0.45 + 0.55 * s), 0.0)
				var acc: Vector3 = f_spring + f_aero + f_rot + f_wave + f_halo + f_grav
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
					var inv_roll_t: float = clampf((0.35 - head_b.y.y) / 0.85, 0.0, 1.0)
					var eff_cone_rad: float = lerpf(cone_max_rad, deg_to_rad(138.0), inv_roll_t)
					var lim_rad: float = (bang_max_up_rad * lerpf(0.24, 1.0, s_k)) if is_bangs else (eff_cone_rad * lerpf(0.48, 1.0, s_k))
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
					contact_nrms[k] = Vector3.ZERO
					if do_collide:
						var col_pad: float = 0.010 if is_bangs else 0.014
						var mid_nrm: Vector3 = Vector3.ZERO
						if not is_bangs and seg_lens[k - 1] > 0.075:
							var mid_p: Vector3 = 0.5 * (par + proj_p)
							var mid_res: Vector3 = _resolve_colliders(mid_p, col_pad * 0.92, false, sx, sx_inv)
							if mid_res.distance_squared_to(mid_p) > 1e-8:
								proj_p += (mid_res - mid_p) * 1.35
								mid_nrm = _last_contact_normal
						proj_p = _resolve_colliders(proj_p, col_pad, is_bangs, sx, sx_inv)
						contact_nrms[k] = _last_contact_normal if _last_contact_normal.length_squared() > 0.25 else mid_nrm
					var d2: Vector3 = proj_p - par
					var l2: float = d2.length()
					pos_ws[k] = (par + (d2 / l2) * seg_lens[k - 1]) if l2 > 1e-5 else (par + rest_d_ws * seg_lens[k - 1])

			for k: int in range(1, n_pts):
				var vk: Vector3 = (pos_ws[k] - prev_ws[k]) / sub_dt
				var cn: Vector3 = contact_nrms[k]
				if cn.length_squared() > 0.25:
					var vn_out: float = vk.dot(cn)
					if vn_out > 0.0:
						vk -= cn * (vn_out * 0.88)
					var vt_slide: Vector3 = vk - cn * vk.dot(cn)
					vk -= vt_slide * 0.04
				vel_ws[k] = vk
			ch["pos_ws"] = pos_ws
			ch["prev_ws"] = prev_ws
			ch["vel_ws"] = vel_ws
			ch["contact_nrms"] = contact_nrms

		# Neighbor-chain velocity cohesion (0.045) across adjacent back locks so strands glide & part coherently over shoulders
		if n_chains_total >= 2:
			for ci_a: int in range(n_chains_total - 1):
				if chain_caps[ci_a] < 2 or chain_caps[ci_a + 1] < 2:
					continue
				var ch_a: Dictionary = _chains[ci_a]
				if bool(ch_a["is_bangs"]):
					continue
				var ch_b2: Dictionary = _chains[ci_a + 1]
				if bool(ch_b2["is_bangs"]):
					continue
				var pos_a: PackedVector3Array = ch_a["pos_ws"] as PackedVector3Array
				var pos_b: PackedVector3Array = ch_b2["pos_ws"] as PackedVector3Array
				if pos_a[0].distance_squared_to(pos_b[0]) > 0.0121:
					continue
				var vel_a: PackedVector3Array = ch_a["vel_ws"] as PackedVector3Array
				var vel_b: PackedVector3Array = ch_b2["vel_ws"] as PackedVector3Array
				var min_pts: int = mini(mini(vel_a.size(), vel_b.size()), mini(chain_caps[ci_a], chain_caps[ci_a + 1]) + 1)
				for k_c: int in range(1, min_pts):
					var dv_ab: Vector3 = (vel_b[k_c] - vel_a[k_c]) * 0.045
					vel_a[k_c] += dv_ab
					vel_b[k_c] -= dv_ab
				ch_a["vel_ws"] = vel_a
				ch_b2["vel_ws"] = vel_b

	# Apply twist-free shortest-arc local rotations to hair Skeleton3D
	var max_deg: float = 0.0
	for ci: int in range(n_chains_total):
		var ch: Dictionary = _chains[ci]
		var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
		var active_b_out: int = mini(bones.size(), chain_caps[ci])
		if active_b_out < 2:
			for bi_off: int in bones:
				hs.reset_bone_pose(bi_off)
			continue
		var parent_bi: int = int(ch["parent_bi"])
		var b_rest_locals: Array = ch["b_rest_locals"] as Array
		var q_rest_locals: Array = ch["q_rest_locals"] as Array
		var rest_dirs_in_bone: PackedVector3Array = ch["rest_dirs_in_bone"] as PackedVector3Array
		var rest_dirs: PackedVector3Array = ch["rest_dirs"] as PackedVector3Array
		var pos_ws: PackedVector3Array = ch["pos_ws"] as PackedVector3Array
		var n_b: int = bones.size()

		var pts_sk: PackedVector3Array = ch["pts_sk"] as PackedVector3Array
		for k: int in range(active_b_out + 1):
			pts_sk[k] = sx_inv * pos_ws[k]

		var parent_g_basis: Basis = hs.get_bone_global_pose(parent_bi).basis.orthonormalized() if parent_bi >= 0 else Basis.IDENTITY
		var cur_q_locals: Array = ch["cur_q_locals"] as Array
		for k: int in range(active_b_out):
			var bi: int = bones[k]
			var b_rest_local: Basis = b_rest_locals[k] as Basis
			var expected_g_b: Basis = parent_g_basis * b_rest_local
			var exp_dir_sk: Vector3 = (expected_g_b * rest_dirs_in_bone[k]).normalized()
			var cur_dir_sk: Vector3 = (pts_sk[k + 1] - pts_sk[k]).normalized()
			var q_delta_sk: Quaternion = Quaternion(exp_dir_sk, cur_dir_sk)
			var new_g_b: Basis = Basis(q_delta_sk) * expected_g_b
			var local_pose_b: Basis = (parent_g_basis.inverse() * new_g_b).orthonormalized()
			var q_still: Quaternion = (ch["drape_q"] as Array)[k] if ch.has("drape_q") else q_rest_locals[k]
			var q_blended: Quaternion = q_still.slerp(local_pose_b.get_rotation_quaternion(), _activity_blend)
			cur_q_locals[k] = q_blended
			hs.set_bone_pose_rotation(bi, q_blended)
			parent_g_basis = (parent_g_basis * Basis(q_blended)).orthonormalized()
			var ang_deg: float = rad_to_deg(acos(clampf(rest_dirs[k].dot(cur_dir_sk), -1.0, 1.0)))
			max_deg = maxf(max_deg, ang_deg)
		for k_rem: int in range(active_b_out, n_b):
			cur_q_locals[k_rem] = q_rest_locals[k_rem]
			hs.reset_bone_pose(bones[k_rem])
		ch["cur_q_locals"] = cur_q_locals
	_max_deflection_deg = max_deg

	# Sync Connected-Island Per-Lock GPU Wave uniforms (including rotational head-spin slipstream)
	var spin_wind_ws: Vector3 = -head_omega_ws.cross(head_b * Vector3(0.0, -0.14, 0.10)) * 0.85 if omega_spd > 0.16 else Vector3.ZERO
	var wind_head_loc: Vector3 = head_b_inv * (v_rel_base + spin_wind_ws)
	_update_gpu_wave_uniforms(wind_head_loc, _activity_blend)


## Bends her still back hair from its modelled shape over the cape
func _settle_over_cover(hs: Skeleton3D, sx: Transform3D) -> void:
	_update_cover_space()
	var sx_inv: Transform3D = sx.affine_inverse()
	for ch: Dictionary in _chains:
		ch.erase("drape_q")
		if bool(ch["is_bangs"]):
			continue
		var rest_pts: PackedVector3Array = ch["rest_pts_skel"] as PackedVector3Array
		var seg_lens: PackedFloat32Array = ch["seg_lens"] as PackedFloat32Array
		var pos_ws: PackedVector3Array = ch["pos_ws"] as PackedVector3Array
		var pts_sk: PackedVector3Array = ch["pts_sk"] as PackedVector3Array
		for k: int in range(1, pos_ws.size()):
			var want: Vector3 = _over_cover(sx * rest_pts[k])
			var dir: Vector3 = (want - pos_ws[k - 1]).normalized()
			pos_ws[k] = pos_ws[k - 1] + dir * seg_lens[k - 1]
		ch["pos_ws"] = pos_ws
		ch["prev_ws"] = pos_ws.duplicate()
		for k: int in range(pos_ws.size()):
			pts_sk[k] = sx_inv * pos_ws[k]
		var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
		var turns: Array = _chain_turns(hs, ch, pts_sk, bones.size())
		for k: int in range(bones.size()):
			hs.set_bone_pose_rotation(bones[k], turns[k] as Quaternion)
		ch["drape_q"] = turns


## Twist-free local rotations that lay a chain through the points `pts_sk`
func _chain_turns(hs: Skeleton3D, ch: Dictionary, pts_sk: PackedVector3Array, count: int) -> Array:
	var parent_bi: int = int(ch["parent_bi"])
	var b_rest_locals: Array = ch["b_rest_locals"] as Array
	var rest_dirs_in_bone: PackedVector3Array = ch["rest_dirs_in_bone"] as PackedVector3Array
	var parent_g_basis: Basis = hs.get_bone_global_pose(parent_bi).basis.orthonormalized() if parent_bi >= 0 else Basis.IDENTITY
	var out: Array = []
	for k: int in range(count):
		var expected_g_b: Basis = parent_g_basis * (b_rest_locals[k] as Basis)
		var exp_dir_sk: Vector3 = (expected_g_b * rest_dirs_in_bone[k]).normalized()
		var cur_dir_sk: Vector3 = (pts_sk[k + 1] - pts_sk[k]).normalized()
		var new_g_b: Basis = Basis(Quaternion(exp_dir_sk, cur_dir_sk)) * expected_g_b
		var local_pose_b: Basis = (parent_g_basis.inverse() * new_g_b).orthonormalized()
		out.append(local_pose_b.get_rotation_quaternion())
		parent_g_basis = (parent_g_basis * Basis(local_pose_b.get_rotation_quaternion())).orthonormalized()
	return out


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
