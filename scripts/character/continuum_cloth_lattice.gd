@tool
class_name ContinuumClothLattice
extends RefCounted

## Production Option W1-GPU 2D XPBD Continuum Surface-Deform Cloth Lattice.
## Simulates a clean regular Nu x Nv quad lattice (16x10 / 20x14 cylindrical skirt
## or 11x10 / 14x13 dorsal cape/shawl) with zero rest-pose mousetrap springs,
## per-triangle aerodynamic drag/lift + 3D spanwise Karman traveling waves,
## inside-out 14-capsule + live skirt-envelope collision, and uploads the deformed
## (pos, tu, tv, nrm) frame to a tiny Nu x (4*Nv) Image.FORMAT_RGBAF GPU texture
## for 0.00 ms CPU mesh-rewrite vertex-shader Surface-Deform!

var is_cylindrical: bool = false
var has_open_front_split: bool = false
var u_cut_l: int = -1
var u_cut_r: int = -1
var nu: int = 16
var nv: int = 10
var n_pts: int = 0
var is_initialized: bool = false

var parent_bone_idx: int = -1
var hips_bone_idx: int = -1
var parent_bind_inv: Transform3D = Transform3D.IDENTITY
var hips_xz: Vector2 = Vector2.ZERO
var y_top: float = 0.92
var y_bot: float = 0.14
var x_min_row: PackedFloat32Array = PackedFloat32Array()
var x_max_row: PackedFloat32Array = PackedFloat32Array()

var p_pos: PackedVector3Array = PackedVector3Array()
var p_prev: PackedVector3Array = PackedVector3Array()
var p_vel: PackedVector3Array = PackedVector3Array()
var p_rest: PackedVector3Array = PackedVector3Array()
var p_inv_mass: PackedFloat32Array = PackedFloat32Array()
var p_area: PackedFloat32Array = PackedFloat32Array()
var p_force: PackedVector3Array = PackedVector3Array()

var lat_tu: PackedVector3Array = PackedVector3Array()
var lat_tv: PackedVector3Array = PackedVector3Array()
var lat_n: PackedVector3Array = PackedVector3Array()
var max_outer_c0w: PackedFloat32Array = PackedFloat32Array()
var min_inner_c0w: PackedFloat32Array = PackedFloat32Array()

# Planar-DAT (Divide and Truncate, SIGGRAPH 2026 / arXiv:2604.15513) opt-in solver state
const MAX_DAT_PLANES_PER_VERT: int = 14
const DAT_GAMMA_R: float = 0.90
const DAT_HASH_BUCKETS: int = 2048
const DAT_HASH_MASK: int = 2047
const DAT_TRI_INV_CELL: float = 1.0 / 0.115
const DAT_PT_INV_CELL: float = 1.0 / 0.065
var use_planar_dat: bool = false
var solver_iterations: int = 2
var mounted_warm_started: bool = false
var _dat_n: PackedVector3Array = PackedVector3Array()
var _dat_d: PackedFloat32Array = PackedFloat32Array()
var _dat_g0: PackedFloat32Array = PackedFloat32Array()
var _dat_cnt: PackedInt32Array = PackedInt32Array()
var _tri_bmin: PackedVector3Array = PackedVector3Array()
var _tri_bmax: PackedVector3Array = PackedVector3Array()
var _tri_out_n: PackedVector3Array = PackedVector3Array()
var _tri_thick: PackedFloat32Array = PackedFloat32Array()
var _tri_in_thick: PackedFloat32Array = PackedFloat32Array()
var _tri_hash_head: PackedInt32Array = PackedInt32Array()
var _tri_hash_next: PackedInt32Array = PackedInt32Array()
var _pt_hash_head: PackedInt32Array = PackedInt32Array()
var _pt_hash_next: PackedInt32Array = PackedInt32Array()
var _avg_u_rest_edge: float = 0.035
var last_body_margin: float = 0.016
var _last_n_cols: int = 14
var last_step_usec: int = 0
var last_active_dat_planes: int = 0
var last_dat_truncations: int = 0

# Phase 2: Godot 4.7 RenderingDevice GLSL Compute + Zero-Copy Texture2DRD Backend
var gpu_solver: ContinuumClothGpuSolver = null
var gpu_active: bool = false
var occ_env_enabled_for_outer: bool = false
var occ_env_pad_for_outer: float = 0.012
var _last_uploaded_blend: float = -1.0
var _last_occ_state: int = -1
var _last_occ_bounds: Vector4 = Vector4(999.0, 999.0, 999.0, 999.0)

# Pillar 4: FORMAT_RF Outer-Surface Radius Barrier (24x16 legacy / 44x24 occupancy-masked Planar-DAT)
const ENV_NU: int = 24
const ENV_NV: int = 16
const DAT_ENV_NU: int = 44
const DAT_ENV_NV: int = 24
var _dat_env_img: Image = null
var dat_env_tex: ImageTexture = null
var env_radii_bind: PackedFloat32Array = PackedFloat32Array()
var env_radii_live: PackedFloat32Array = PackedFloat32Array()
var _env_img: Image = null
var env_tex: ImageTexture = null
var env_hips_xz_bind: Vector2 = Vector2.ZERO
var env_y_min: float = 0.05
var env_y_max: float = 1.05

var tri_a: PackedInt32Array = PackedInt32Array()
var tri_b: PackedInt32Array = PackedInt32Array()
var tri_c: PackedInt32Array = PackedInt32Array()
var n_tris: int = 0

var edge_a: PackedInt32Array = PackedInt32Array()
var edge_b: PackedInt32Array = PackedInt32Array()
var edge_rest: PackedFloat32Array = PackedFloat32Array()
var n_edges: int = 0

var bend_a: PackedInt32Array = PackedInt32Array()
var bend_b: PackedInt32Array = PackedInt32Array()
var bend_rest: PackedFloat32Array = PackedFloat32Array()
var n_bends: int = 0

var sim_time: float = 0.0
var _img: Image = null
var lattice_tex: ImageTexture = null
var _last_mass_density: float = -1.0

# Bound shader materials (base + outline next_pass)
var bound_materials: Array[ShaderMaterial] = []


func release_gpu() -> void:
	gpu_active = false
	if gpu_solver != null:
		gpu_solver.release()
		gpu_solver = null


func get_active_lattice_texture() -> Texture2D:
	if gpu_active and gpu_solver != null and gpu_solver.lattice_tex_rd != null:
		return gpu_solver.lattice_tex_rd
	return lattice_tex


func get_active_dat_env_texture() -> Texture2D:
	if gpu_active and gpu_solver != null and gpu_solver.dat_env_tex_rd != null:
		return gpu_solver.dat_env_tex_rd
	return dat_env_tex


func sync_gpu_to_cpu_if_needed() -> void:
	if gpu_active and gpu_solver != null and gpu_solver.gpu_state_dirty_on_cpu:
		gpu_solver.sync_live_state_to_cpu(n_pts, p_pos, p_vel, lat_n)


func _pidx(u: int, v: int) -> int:
	var uu: int = posmod(u, nu) if is_cylindrical else clampi(u, 0, nu - 1)
	var vv: int = clampi(v, 0, nv - 1)
	return vv * nu + uu


func _compute_lattice_frames(pts: PackedVector3Array, out_tu: PackedVector3Array, out_tv: PackedVector3Array, out_n: PackedVector3Array) -> void:
	for v: int in range(nv):
		for u: int in range(nu):
			var idx: int = v * nu + u
			var p_l: Vector3 = pts[idx] if (has_open_front_split and u == u_cut_r) else pts[_pidx(u - 1, v)]
			var p_r: Vector3 = pts[idx] if (has_open_front_split and u == u_cut_l) else pts[_pidx(u + 1, v)]
			var p_u: Vector3 = pts[_pidx(u, v - 1)]
			var p_d: Vector3 = pts[_pidx(u, v + 1)]
			var tu: Vector3 = p_r - p_l
			var tv: Vector3 = p_d - p_u
			tu = tu.normalized() if tu.length_squared() > 1e-10 else Vector3.RIGHT
			tv = tv.normalized() if tv.length_squared() > 1e-10 else Vector3.DOWN
			# Pillar 1: Keep pure continuous topological outward winding (NO radial or row-0 sign flips!)
			var cross_raw: Vector3 = tv.cross(tu) if is_cylindrical else tu.cross(tv)
			var cross_len2: float = cross_raw.length_squared()
			var prev_n: Vector3 = out_n[idx]
			var has_prev: bool = prev_n.length_squared() > 0.5
			var nrm: Vector3 = Vector3(0.0, 0.0, 1.0)
			if cross_len2 > 0.0004:
				nrm = cross_raw / sqrt(cross_len2)
			elif has_prev:
				nrm = prev_n.normalized()
			elif cross_len2 > 1e-10:
				nrm = cross_raw / sqrt(cross_len2)
			# Temporal continuity damper for ultra-light gossamer folds so normals never pop/flicker >60 deg in 1 frame
			if has_prev:
				var p_unit: Vector3 = prev_n.normalized()
				var ndot: float = nrm.dot(p_unit)
				if ndot < 0.50:
					var blended: Vector3 = p_unit * 0.65 + nrm * 0.35
					nrm = blended.normalized() if blended.length_squared() > 1e-6 else p_unit
			tu = (tu - nrm * tu.dot(nrm)).normalized()
			tv = nrm.cross(tu).normalized()
			out_tu[idx] = tu
			out_tv[idx] = tv
			out_n[idx] = nrm


func _sample_lattice_frame(u_f: float, v_f: float, pts: PackedVector3Array, f_tu: PackedVector3Array, f_tv: PackedVector3Array, f_n: PackedVector3Array) -> Array:
	var uu: float = fposmod(u_f, float(nu)) if is_cylindrical else clampf(u_f, 0.0, float(nu - 1) - 0.0001)
	var vv: float = clampf(v_f, 0.0, float(nv - 1) - 0.0001)
	var u0: int = int(floor(uu))
	var v0: int = int(floor(vv))
	var u1: int = (u0 + 1) % nu if is_cylindrical else mini(u0 + 1, nu - 1)
	var v1: int = mini(v0 + 1, nv - 1)
	var fu: float = uu - float(u0)
	var fv: float = vv - float(v0)

	var i00: int = v0 * nu + u0
	var i10: int = v0 * nu + u1
	var i01: int = v1 * nu + u0
	var i11: int = v1 * nu + u1

	var w00: float = (1.0 - fu) * (1.0 - fv)
	var w10: float = fu * (1.0 - fv)
	var w01: float = (1.0 - fu) * fv
	var w11: float = fu * fv

	var pos: Vector3 = pts[i00] * w00 + pts[i10] * w10 + pts[i01] * w01 + pts[i11] * w11
	var tu: Vector3 = (f_tu[i00] * w00 + f_tu[i10] * w10 + f_tu[i01] * w01 + f_tu[i11] * w11).normalized()
	var nrm: Vector3 = (f_n[i00] * w00 + f_n[i10] * w10 + f_n[i01] * w01 + f_n[i11] * w11).normalized()
	tu = (tu - nrm * tu.dot(nrm)).normalized()
	var tv: Vector3 = nrm.cross(tu).normalized()
	return [pos, tu, tv, nrm]


func _eval_bind_surface(mi: MeshInstance3D, skel: Skeleton3D, orig_mesh: ArrayMesh, si: int, cloth_prefix: String) -> Dictionary:
	var arrays: Array = orig_mesh.surface_get_arrays(si)
	var orig_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var orig_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] as PackedInt32Array if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var skin: Skin = mi.skin
	var nv_s: int = orig_v.size()
	var bw_stride: int = 8 if (nv_s > 0 and bones.size() == nv_s * 8) else 4

	var n_binds: int = skin.get_bind_count() if skin != null else 0
	var is_cb: PackedByteArray = PackedByteArray()
	var is_limb_b: PackedByteArray = PackedByteArray()
	is_cb.resize(n_binds)
	is_limb_b.resize(n_binds)
	for bi: int in range(n_binds):
		var bname: String = skin.get_bind_name(bi)
		is_cb[bi] = 1 if bname.begins_with(cloth_prefix) else 0
		is_limb_b[bi] = 1 if (bname.contains("UpperLeg") or bname.contains("LowerLeg") or bname.contains("UpperArm") or bname.contains("LowerArm")) else 0

	# Include active blend shape offsets so morphed bodies bind tightly to the lattice!
	var bs_v: PackedVector3Array = orig_v.duplicate()
	var bs_count: int = orig_mesh.get_blend_shape_count()
	if bs_count > 0:
		var bs_arrays: Array = orig_mesh.surface_get_blend_shape_arrays(si)
		for bsi: int in range(mini(bs_count, bs_arrays.size())):
			var w_bs: float = mi.get_blend_shape_value(bsi)
			if absf(w_bs) <= 0.0005:
				continue
			var b_arr: Array = bs_arrays[bsi] as Array
			if b_arr.size() > Mesh.ARRAY_VERTEX and b_arr[Mesh.ARRAY_VERTEX] != null:
				var dv: PackedVector3Array = b_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
				var n_m: int = mini(nv_s, dv.size())
				for vi: int in range(n_m):
					bs_v[vi] += (dv[vi] - orig_v[vi]) * w_bs

	var cw_arr: PackedFloat32Array = PackedFloat32Array()
	var limb_w_arr: PackedFloat32Array = PackedFloat32Array()
	cw_arr.resize(nv_s)
	limb_w_arr.resize(nv_s)
	for vi: int in range(nv_s):
		var cw: float = 0.0
		var lw: float = 0.0
		if n_binds > 0 and bones.size() >= (vi + 1) * bw_stride:
			for k: int in range(bw_stride):
				var w: float = weights[vi * bw_stride + k]
				if w <= 0.0001:
					continue
				var bidx: int = bones[vi * bw_stride + k]
				if bidx >= 0 and bidx < n_binds:
					if is_cb[bidx] == 1:
						cw += w
					elif is_limb_b[bidx] == 1:
						lw += w
		cw_arr[vi] = cw
		limb_w_arr[vi] = lw

	# Also compute Skeleton3D-space vertex positions using current parent bone pose (for rest lattice fit)
	var skel_v: PackedVector3Array = PackedVector3Array()
	skel_v.resize(nv_s)
	var m_parent: Transform3D = Transform3D.IDENTITY
	if parent_bone_idx >= 0:
		m_parent = skel.get_bone_global_pose(parent_bone_idx) * parent_bind_inv
	for vi: int in range(nv_s):
		skel_v[vi] = m_parent * bs_v[vi]

	return {
		"arrays": arrays,
		"bind_v": bs_v,
		"bind_n": orig_n,
		"skel_v": skel_v,
		"cw": cw_arr,
		"limb_w": limb_w_arr,
	}


func setup_and_bind_meshes(
	skel: Skeleton3D,
	meshes: Array[MeshInstance3D],
	p_cylindrical: bool,
	p_nu: int,
	p_nv: int,
	mass_density: float,
	shared_waist_y_top: float = -999.0
) -> bool:
	is_initialized = false
	release_gpu()
	bound_materials.clear()
	if skel == null or meshes.is_empty():
		return false

	is_cylindrical = p_cylindrical
	nu = maxi(6, p_nu)
	nv = maxi(5, p_nv)
	n_pts = nu * nv

	var p_bone_name: String = "Hips" if is_cylindrical else "UpperChest"
	parent_bone_idx = skel.find_bone(p_bone_name)
	if parent_bone_idx < 0:
		parent_bone_idx = skel.find_bone("Chest" if not is_cylindrical else "Hips")
	parent_bind_inv = Transform3D.IDENTITY
	# Extract exact bind_pose of parent_bone from first valid MeshInstance3D's Skin
	for mi: MeshInstance3D in meshes:
		if mi != null and is_instance_valid(mi) and mi.skin != null:
			for bi: int in range(mi.skin.get_bind_count()):
				if mi.skin.get_bind_name(bi) == p_bone_name:
					parent_bind_inv = mi.skin.get_bind_pose(bi)
					break
			break

	hips_bone_idx = skel.find_bone("Hips")
	var hips_o: Vector3 = skel.get_bone_global_pose(hips_bone_idx).origin if hips_bone_idx >= 0 else Vector3(0.0, 0.90, 0.0)
	hips_xz = Vector2(hips_o.x, hips_o.z)
	var prefix: String = "Skirt_" if is_cylindrical else "Cape_"

	var eval_list: Array[Dictionary] = []
	var cloth_pts_bind: Array[Vector3] = []
	y_top = -999.0
	y_bot = 999.0

	for mi: MeshInstance3D in meshes:
		if mi == null or not is_instance_valid(mi) or not (mi.mesh is ArrayMesh):
			continue
		var orig_m: ArrayMesh = (mi.get_meta("orig_lattice_mesh") as ArrayMesh) if mi.has_meta("orig_lattice_mesh") else (mi.mesh as ArrayMesh)
		if not mi.has_meta("orig_lattice_mesh"):
			mi.set_meta("orig_lattice_mesh", orig_m)
		var n_s: int = orig_m.get_surface_count()
		var surfs: Array[Dictionary] = []
		var mats: Array[Material] = []
		for si: int in range(n_s):
			var mat: Material = mi.get_surface_override_material(si)
			if mat == null:
				mat = orig_m.surface_get_material(si)
			mats.append(mat)
			var ev: Dictionary = _eval_bind_surface(mi, skel, orig_m, si, prefix)
			surfs.append(ev)
			var bv: PackedVector3Array = ev["bind_v"] as PackedVector3Array
			var cw: PackedFloat32Array = ev["cw"] as PackedFloat32Array
			for vi: int in range(bv.size()):
				var p: Vector3 = bv[vi]
				var r_xz: float = Vector2(p.x - hips_xz.x, p.z - hips_xz.y).length()
				var is_outer: bool = false
				if is_cylindrical:
					is_outer = (cw[vi] > 0.05) and (p.y < hips_o.y + 0.06)
				else:
					is_outer = (cw[vi] > 0.12)
				if is_outer:
					cloth_pts_bind.append(p)
					y_top = maxf(y_top, p.y)
					y_bot = minf(y_bot, p.y)
		eval_list.append({"mi": mi, "orig_mesh": orig_m, "mats": mats, "surfs": surfs})

	if cloth_pts_bind.size() < 16 or y_top <= y_bot + 0.10:
		return false

	# Build Nu x Nv rest lattice in bind space (with center-front -Z at u = 0.50 -> ZERO front branch-cut!)
	var p_rest_bind: PackedVector3Array = PackedVector3Array()
	p_rest_bind.resize(n_pts)
	x_min_row = PackedFloat32Array(); x_min_row.resize(nv)
	x_max_row = PackedFloat32Array(); x_max_row.resize(nv)

	has_open_front_split = false
	u_cut_l = -1
	u_cut_r = -1
	if is_cylindrical:
		var front_gap_pts: int = 0
		for p_chk: Vector3 in cloth_pts_bind:
			if p_chk.y < y_top - 0.14:
				var az_c: float = atan2(p_chk.x - hips_xz.x, -(p_chk.z - hips_xz.y))
				var un_c: float = fposmod(0.5 + az_c / TAU, 1.0)
				if un_c >= 0.462 and un_c <= 0.538:
					front_gap_pts += 1
		if front_gap_pts == 0:
			has_open_front_split = true
			u_cut_l = (nu / 2) - 1
			u_cut_r = nu / 2

		if use_planar_dat:
			# Smooth 5x5 Gaussian kernel splatting eliminates empty (u, v) bins on high-pleat 28x18+ grids
			var rad_wsum: PackedFloat32Array = PackedFloat32Array(); rad_wsum.resize(n_pts)
			var w_grid: PackedFloat32Array = PackedFloat32Array(); w_grid.resize(n_pts)
			var row_r_wsum: PackedFloat32Array = PackedFloat32Array(); row_r_wsum.resize(nv)
			var row_w: PackedFloat32Array = PackedFloat32Array(); row_w.resize(nv)
			for p: Vector3 in cloth_pts_bind:
				var vn: float = clampf((y_top - p.y) / maxf(y_top - y_bot, 0.05), 0.0, 0.9999)
				var vf_p: float = vn * float(nv - 1)
				var vb_c: int = clampi(int(roundf(vf_p)), 0, nv - 1)
				var az: float = atan2(p.x - hips_xz.x, -(p.z - hips_xz.y))
				var un: float = fposmod(0.5 + az / TAU, 1.0)
				var uf_p: float = fposmod(un * float(nu) - 0.5, float(nu)) if has_open_front_split else (un * float(nu))
				var ub_c: int = clampi(int(roundf(uf_p)) % nu, 0, nu - 1)
				var r: float = Vector2(p.x - hips_xz.x, p.z - hips_xz.y).length()
				for dv: int in range(-2, 3):
					var vv: int = vb_c + dv
					if vv < 0 or vv >= nv:
						continue
					var dy_b: float = float(vv) - vf_p
					var wv: float = exp(-0.5 * (dy_b * dy_b) / 1.10)
					row_r_wsum[vv] += r * wv
					row_w[vv] += wv
					for du: int in range(-2, 3):
						var uu: int = posmod(ub_c + du, nu)
						if has_open_front_split:
							# Do not splat across the open front split cut (u_cut_l | u_cut_r)
							var s_c: int = posmod(ub_c - u_cut_r, nu)
							var s_u: int = posmod(uu - u_cut_r, nu)
							if absi(s_u - s_c) > 2:
								continue
						var du_b: float = float(du)
						var w_tot: float = wv * exp(-0.5 * (du_b * du_b) / 1.10)
						var idx_g: int = vv * nu + uu
						rad_wsum[idx_g] += r * w_tot
						w_grid[idx_g] += w_tot
			for v: int in range(nv):
				var t_v: float = float(v) / float(nv - 1)
				var row_avg: float = (row_r_wsum[v] / row_w[v]) if row_w[v] > 1e-5 else lerpf(0.18, 0.36, t_v)
				var y_v: float = lerpf(y_top, y_bot, t_v)
				for u: int in range(nu):
					var idx: int = v * nu + u
					var r_uv: float = (rad_wsum[idx] / w_grid[idx]) if w_grid[idx] > 1e-4 else row_avg
					r_uv = lerpf(r_uv, row_avg, 0.18)
					var u_shift: float = (float(u) + 0.5) if has_open_front_split else float(u)
					var th: float = (u_shift / float(nu) - 0.5) * TAU
					p_rest_bind[idx] = Vector3(hips_xz.x + sin(th) * r_uv, y_v, hips_xz.y - cos(th) * r_uv)
		else:
			var rad_grid: PackedFloat32Array = PackedFloat32Array(); rad_grid.resize(n_pts)
			var cnt_grid: PackedInt32Array = PackedInt32Array(); cnt_grid.resize(n_pts)
			var row_r_sum: PackedFloat32Array = PackedFloat32Array(); row_r_sum.resize(nv)
			var row_r_cnt: PackedInt32Array = PackedInt32Array(); row_r_cnt.resize(nv)
			for p: Vector3 in cloth_pts_bind:
				var vn: float = clampf((y_top - p.y) / maxf(y_top - y_bot, 0.05), 0.0, 0.999)
				var vb: int = clampi(int(roundf(vn * float(nv - 1))), 0, nv - 1)
				var az: float = atan2(p.x - hips_xz.x, -(p.z - hips_xz.y))
				var un: float = fposmod(0.5 + az / TAU, 1.0)
				var u_bin_f: float = fposmod(un * float(nu) - 0.5, float(nu)) if has_open_front_split else (un * float(nu))
				var ub: int = clampi(int(roundf(u_bin_f)) % nu, 0, nu - 1)
				var r: float = Vector2(p.x - hips_xz.x, p.z - hips_xz.y).length()
				var idx: int = vb * nu + ub
				rad_grid[idx] += r
				cnt_grid[idx] += 1
				row_r_sum[vb] += r
				row_r_cnt[vb] += 1
			for v: int in range(nv):
				var t_v: float = float(v) / float(nv - 1)
				var row_avg: float = (row_r_sum[v] / float(row_r_cnt[v])) if row_r_cnt[v] > 0 else lerpf(0.18, 0.36, t_v)
				var y_v: float = lerpf(y_top, y_bot, t_v)
				for u: int in range(nu):
					var idx: int = v * nu + u
					var r_uv: float = (rad_grid[idx] / float(cnt_grid[idx])) if cnt_grid[idx] > 0 else row_avg
					r_uv = lerpf(r_uv, row_avg, 0.35)
					var u_shift: float = (float(u) + 0.5) if has_open_front_split else float(u)
					var th: float = (u_shift / float(nu) - 0.5) * TAU
					p_rest_bind[idx] = Vector3(hips_xz.x + sin(th) * r_uv, y_v, hips_xz.y - cos(th) * r_uv)
	else:
		if use_planar_dat:
			# Smooth 5x5 Gaussian rest-lattice splatting + bilateral X=0 dorsal cape symmetry:
			# 100% eliminates empty-bin fallback_z rectangular shadow steps & asymmetric rest-edge twisting on 20x16+!
			var half_w_raw: PackedFloat32Array = PackedFloat32Array(); half_w_raw.resize(nv)
			var half_w_has: PackedByteArray = PackedByteArray(); half_w_has.resize(nv)
			for p: Vector3 in cloth_pts_bind:
				var vn0: float = clampf((y_top - p.y) / maxf(y_top - y_bot, 0.05), 0.0, 0.9999)
				var vb0: int = clampi(int(roundf(vn0 * float(nv - 1))), 0, nv - 1)
				half_w_raw[vb0] = maxf(half_w_raw[vb0], absf(p.x))
				half_w_has[vb0] = 1
			# Fill any empty row half-widths linearly, then smooth across v
			for v: int in range(nv):
				if half_w_has[v] == 0:
					var prev_hw: float = -1.0
					var next_hw: float = -1.0
					for vp: int in range(v - 1, -1, -1):
						if half_w_has[vp] == 1:
							prev_hw = half_w_raw[vp]; break
					for vn_i: int in range(v + 1, nv):
						if half_w_has[vn_i] == 1:
							next_hw = half_w_raw[vn_i]; break
					if prev_hw > 0.0 and next_hw > 0.0:
						half_w_raw[v] = 0.5 * (prev_hw + next_hw)
					elif prev_hw > 0.0:
						half_w_raw[v] = prev_hw
					elif next_hw > 0.0:
						half_w_raw[v] = next_hw
					else:
						half_w_raw[v] = lerpf(0.18, 0.32, float(v) / float(nv - 1))
			for v: int in range(nv):
				var hm: float = half_w_raw[maxi(0, v - 1)] * 0.25 + half_w_raw[v] * 0.50 + half_w_raw[mini(nv - 1, v + 1)] * 0.25
				x_min_row[v] = -maxf(0.08, hm)
				x_max_row[v] = maxf(0.08, hm)

			var z_wsum: PackedFloat32Array = PackedFloat32Array(); z_wsum.resize(n_pts)
			var zw_cnt: PackedFloat32Array = PackedFloat32Array(); zw_cnt.resize(n_pts)
			var row_z_wsum: PackedFloat32Array = PackedFloat32Array(); row_z_wsum.resize(nv)
			var row_zw: PackedFloat32Array = PackedFloat32Array(); row_zw.resize(nv)
			for p: Vector3 in cloth_pts_bind:
				var vn: float = clampf((y_top - p.y) / maxf(y_top - y_bot, 0.05), 0.0, 0.9999)
				var vf_c: float = vn * float(nv - 1)
				var vb_c: int = clampi(int(roundf(vf_c)), 0, nv - 1)
				var un: float = clampf((p.x - x_min_row[vb_c]) / maxf(x_max_row[vb_c] - x_min_row[vb_c], 0.05), 0.0, 1.0)
				var uf_c: float = un * float(nu - 1)
				var ub_c: int = clampi(int(roundf(uf_c)), 0, nu - 1)
				for dv: int in range(-2, 3):
					var vv: int = vb_c + dv
					if vv < 0 or vv >= nv:
						continue
					var dy_c: float = float(vv) - vf_c
					var wv_c: float = exp(-0.5 * (dy_c * dy_c) / 1.45)
					row_z_wsum[vv] += p.z * wv_c
					row_zw[vv] += wv_c
					for du: int in range(-2, 3):
						var uu: int = ub_c + du
						if uu < 0 or uu >= nu:
							continue
						var dx_c: float = float(uu) - uf_c
						var w_tot_c: float = wv_c * exp(-0.5 * (dx_c * dx_c) / 1.45)
						var idx_c: int = vv * nu + uu
						z_wsum[idx_c] += p.z * w_tot_c
						zw_cnt[idx_c] += w_tot_c
			var z_sym: PackedFloat32Array = PackedFloat32Array(); z_sym.resize(n_pts)
			for v: int in range(nv):
				var t_v: float = float(v) / float(nv - 1)
				var fb_z: float = (row_z_wsum[v] / row_zw[v]) if row_zw[v] > 1e-5 else lerpf(0.10, 0.36, t_v)
				for u: int in range(nu):
					var idx: int = v * nu + u
					z_sym[idx] = (z_wsum[idx] / zw_cnt[idx]) if zw_cnt[idx] > 1e-4 else fb_z
			for v: int in range(nv):
				var t_v: float = float(v) / float(nv - 1)
				var y_v: float = lerpf(y_top, y_bot, t_v)
				for u: int in range(nu):
					var idx: int = v * nu + u
					var idx_m: int = v * nu + (nu - 1 - u)
					var t_u: float = float(u) / float(nu - 1)
					var x_u: float = lerpf(x_min_row[v], x_max_row[v], t_u)
					var z_u: float = 0.5 * (z_sym[idx] + z_sym[idx_m])
					p_rest_bind[idx] = Vector3(x_u, y_v, z_u)
		else:
			var z_sum: PackedFloat32Array = PackedFloat32Array(); z_sum.resize(n_pts)
			var z_cnt: PackedInt32Array = PackedInt32Array(); z_cnt.resize(n_pts)
			for v: int in range(nv):
				x_min_row[v] = 999.0
				x_max_row[v] = -999.0
			for p: Vector3 in cloth_pts_bind:
				var vn: float = clampf((y_top - p.y) / maxf(y_top - y_bot, 0.05), 0.0, 0.999)
				var vb: int = clampi(int(roundf(vn * float(nv - 1))), 0, nv - 1)
				x_min_row[vb] = minf(x_min_row[vb], p.x)
				x_max_row[vb] = maxf(x_max_row[vb], p.x)
			for v: int in range(nv):
				var t_v: float = float(v) / float(nv - 1)
				if x_min_row[v] > x_max_row[v] - 0.02:
					x_min_row[v] = lerpf(-0.18, -0.32, t_v)
					x_max_row[v] = lerpf(0.18, 0.32, t_v)
				else:
					var half_w: float = maxf(absf(x_min_row[v]), absf(x_max_row[v]))
					x_min_row[v] = -half_w
					x_max_row[v] = half_w
			for p: Vector3 in cloth_pts_bind:
				var vn: float = clampf((y_top - p.y) / maxf(y_top - y_bot, 0.05), 0.0, 0.999)
				var vb: int = clampi(int(roundf(vn * float(nv - 1))), 0, nv - 1)
				var un: float = clampf((p.x - x_min_row[vb]) / maxf(x_max_row[vb] - x_min_row[vb], 0.05), 0.0, 1.0)
				var ub: int = clampi(int(roundf(un * float(nu - 1))), 0, nu - 1)
				var idx: int = vb * nu + ub
				z_sum[idx] += p.z
				z_cnt[idx] += 1
			for v: int in range(nv):
				var t_v: float = float(v) / float(nv - 1)
				var y_v: float = lerpf(y_top, y_bot, t_v)
				var fallback_z: float = lerpf(0.10, 0.38, t_v)
				var rz_sum: float = 0.0
				var rz_n: int = 0
				for u: int in range(nu):
					var idx: int = v * nu + u
					if z_cnt[idx] > 0:
						rz_sum += z_sum[idx] / float(z_cnt[idx])
						rz_n += 1
				if rz_n > 0:
					fallback_z = rz_sum / float(rz_n)
				for u: int in range(nu):
					var idx: int = v * nu + u
					var t_u: float = float(u) / float(nu - 1)
					var x_u: float = lerpf(x_min_row[v], x_max_row[v], t_u)
					var z_u: float = (z_sum[idx] / float(z_cnt[idx])) if z_cnt[idx] > 0 else fallback_z
					p_rest_bind[idx] = Vector3(x_u, y_v, z_u)

	var rest_tu: PackedVector3Array = PackedVector3Array(); rest_tu.resize(n_pts)
	var rest_tv: PackedVector3Array = PackedVector3Array(); rest_tv.resize(n_pts)
	var rest_n: PackedVector3Array = PackedVector3Array(); rest_n.resize(n_pts)
	_compute_lattice_frames(p_rest_bind, rest_tu, rest_tv, rest_n)

	# Build regular quad-grid triangles, structural/shear edges & 2-hop bending constraints
	var ta: Array[int] = []; var tb: Array[int] = []; var tc: Array[int] = []
	var ea: Array[int] = []; var eb: Array[int] = []; var er: Array[float] = []
	var ba: Array[int] = []; var bb: Array[int] = []; var br: Array[float] = []
	p_area = PackedFloat32Array(); p_area.resize(n_pts)

	var u_quads: int = nu if is_cylindrical else (nu - 1)
	for v: int in range(nv - 1):
		for u: int in range(u_quads):
			if has_open_front_split and u == u_cut_l:
				continue
			var i00: int = _pidx(u, v); var i10: int = _pidx(u + 1, v)
			var i01: int = _pidx(u, v + 1); var i11: int = _pidx(u + 1, v + 1)
			ta.append(i00); tb.append(i10); tc.append(i11)
			ta.append(i00); tb.append(i11); tc.append(i01)
			var a1: float = 0.5 * (p_rest_bind[i10] - p_rest_bind[i00]).cross(p_rest_bind[i11] - p_rest_bind[i00]).length()
			var a2: float = 0.5 * (p_rest_bind[i11] - p_rest_bind[i00]).cross(p_rest_bind[i01] - p_rest_bind[i00]).length()
			p_area[i00] += (a1 + a2) / 3.0; p_area[i10] += a1 / 3.0
			p_area[i11] += (a1 + a2) / 3.0; p_area[i01] += a2 / 3.0
			ea.append(i00); eb.append(i11); er.append(p_rest_bind[i00].distance_to(p_rest_bind[i11]))
			ea.append(i10); eb.append(i01); er.append(p_rest_bind[i10].distance_to(p_rest_bind[i01]))

	for v: int in range(nv):
		for u: int in range(u_quads):
			var a: int = _pidx(u, v); var b: int = _pidx(u + 1, v)
			if v > 0 and not (has_open_front_split and u == u_cut_l):
				ea.append(a); eb.append(b); er.append(p_rest_bind[a].distance_to(p_rest_bind[b]))
			if (is_cylindrical or u + 2 < nu) and not (has_open_front_split and (u == u_cut_l or u == posmod(u_cut_l - 1, nu))):
				var b2: int = _pidx(u + 2, v)
				if v > 0:
					ba.append(a); bb.append(b2); br.append(p_rest_bind[a].distance_to(p_rest_bind[b2]))
	for v: int in range(nv - 1):
		for u: int in range(nu):
			var a: int = _pidx(u, v); var b: int = _pidx(u, v + 1)
			ea.append(a); eb.append(b); er.append(p_rest_bind[a].distance_to(p_rest_bind[b]))
			if v + 2 < nv:
				var b2: int = _pidx(u, v + 2)
				ba.append(a); bb.append(b2); br.append(p_rest_bind[a].distance_to(p_rest_bind[b2]))

	n_tris = ta.size()
	tri_a = PackedInt32Array(ta); tri_b = PackedInt32Array(tb); tri_c = PackedInt32Array(tc)
	n_edges = ea.size()
	edge_a = PackedInt32Array(ea); edge_b = PackedInt32Array(eb); edge_rest = PackedFloat32Array(er)
	n_bends = ba.size()
	bend_a = PackedInt32Array(ba); bend_b = PackedInt32Array(bb); bend_rest = PackedFloat32Array(br)

	p_rest = p_rest_bind.duplicate()
	p_pos = p_rest_bind.duplicate()
	p_prev = p_rest_bind.duplicate()
	p_vel = PackedVector3Array(); p_vel.resize(n_pts)
	p_force = PackedVector3Array(); p_force.resize(n_pts)
	p_inv_mass = PackedFloat32Array(); p_inv_mass.resize(n_pts)
	lat_tu = rest_tu.duplicate()
	lat_tv = rest_tv.duplicate()
	lat_n = rest_n.duplicate()
	max_outer_c0w = PackedFloat32Array(); max_outer_c0w.resize(n_pts)
	min_inner_c0w = PackedFloat32Array(); min_inner_c0w.resize(n_pts)
	for idx_c: int in range(n_pts):
		max_outer_c0w[idx_c] = 0.0
		min_inner_c0w[idx_c] = 0.0
	_dat_n = PackedVector3Array(); _dat_n.resize(n_pts * MAX_DAT_PLANES_PER_VERT)
	_dat_d = PackedFloat32Array(); _dat_d.resize(n_pts * MAX_DAT_PLANES_PER_VERT)
	_dat_g0 = PackedFloat32Array(); _dat_g0.resize(n_pts * MAX_DAT_PLANES_PER_VERT)
	_dat_cnt = PackedInt32Array(); _dat_cnt.resize(n_pts)
	_tri_bmin = PackedVector3Array(); _tri_bmin.resize(n_tris)
	_tri_bmax = PackedVector3Array(); _tri_bmax.resize(n_tris)
	_tri_out_n = PackedVector3Array(); _tri_out_n.resize(n_tris)
	_tri_thick = PackedFloat32Array(); _tri_thick.resize(n_tris)
	var u_edge_sum: float = 0.0
	var u_edge_cnt: int = 0
	for u_chk: int in range(nu - 1):
		var i_a: int = (nv / 2) * nu + u_chk
		var i_b: int = i_a + 1
		u_edge_sum += p_rest_bind[i_a].distance_to(p_rest_bind[i_b])
		u_edge_cnt += 1
	_avg_u_rest_edge = (u_edge_sum / float(u_edge_cnt)) if u_edge_cnt > 0 else 0.035
	mounted_warm_started = false
	_refresh_masses(mass_density)

	# Create GPU ImageTexture (Nu x 4*Nv, FORMAT_RGBAF) & 24x16 FORMAT_RF Outer-Surface Barrier Texture
	_img = Image.create(nu, nv * 4, false, Image.FORMAT_RGBAF)
	lattice_tex = ImageTexture.create_from_image(_img)
	env_radii_bind = PackedFloat32Array(); env_radii_bind.resize(ENV_NU * ENV_NV)
	env_radii_live = PackedFloat32Array(); env_radii_live.resize(ENV_NU * ENV_NV)
	_env_img = Image.create(ENV_NU, ENV_NV, false, Image.FORMAT_RF)
	env_tex = ImageTexture.create_from_image(_env_img)
	_dat_env_img = Image.create(DAT_ENV_NU, DAT_ENV_NV, false, Image.FORMAT_RF)
	dat_env_tex = ImageTexture.create_from_image(_dat_env_img)
	env_hips_xz_bind = hips_xz
	env_y_min = y_bot - 0.10
	env_y_max = y_top + 0.08

	# Bake CUSTOM0 (u_f, v_f, signed_bind_w, d_n) & CUSTOM1 (d_tu, d_tv, n_tu, n_tv) into duplicated ArrayMesh
	# preserving 100% of ARRAY_BONES, ARRAY_WEIGHTS, UV, UV2, COLOR, and all BlendShapes!
	var any_bound: bool = false
	for em: Dictionary in eval_list:
		var mi: MeshInstance3D = em["mi"] as MeshInstance3D
		var orig_m: ArrayMesh = em["orig_mesh"] as ArrayMesh
		var mats: Array = em["mats"] as Array
		var surfs: Array = em["surfs"] as Array

		var dup_m: ArrayMesh = ArrayMesh.new()
		var bs_count: int = orig_m.get_blend_shape_count()
		for bsi: int in range(bs_count):
			dup_m.add_blend_shape(orig_m.get_blend_shape_name(bsi))
		dup_m.blend_shape_mode = orig_m.blend_shape_mode

		var saved_bs_vals: PackedFloat32Array = PackedFloat32Array()
		saved_bs_vals.resize(bs_count)
		for bsi: int in range(bs_count):
			saved_bs_vals[bsi] = mi.get_blend_shape_value(bsi)

		for si: int in range(surfs.size()):
			var ev: Dictionary = surfs[si] as Dictionary
			var orig_arr: Array = (ev["arrays"] as Array).duplicate()
			var bv: PackedVector3Array = ev["bind_v"] as PackedVector3Array
			var bn: PackedVector3Array = ev["bind_n"] as PackedVector3Array
			var cw: PackedFloat32Array = ev["cw"] as PackedFloat32Array
			var lw: PackedFloat32Array = ev["limb_w"] as PackedFloat32Array
			var nv_s: int = bv.size()

			var custom0: PackedFloat32Array = PackedFloat32Array()
			var custom1: PackedFloat32Array = PackedFloat32Array()
			custom0.resize(nv_s * 4)
			custom1.resize(nv_s * 4)

			var ramp_y_top: float = minf(y_top, shared_waist_y_top) if (use_planar_dat and shared_waist_y_top > -100.0) else y_top
			var ramp_span_cyl: float = 0.028 if use_planar_dat else 0.070
			for vi: int in range(nv_s):
				var p: Vector3 = bv[vi]
				var bw: float = 0.0
				# Pillar 2: Shared Purely-Spatial Waist Ramp w_lat(y) so all concentric sublayers share identical bw (Delta_bw == 0.0000)!
				if is_cylindrical:
					if (cw[vi] > 0.04) and (p.y < ramp_y_top + 0.015):
						var t_w: float = clampf((ramp_y_top + 0.004 - p.y) / ramp_span_cyl, 0.0, 1.0)
						bw = t_w * t_w * (3.0 - 2.0 * t_w)
				else:
					if cw[vi] > 0.08:
						var t_w_c: float = clampf((y_top + 0.005 - p.y) / 0.055, 0.0, 1.0)
						bw = t_w_c * t_w_c * (3.0 - 2.0 * t_w_c)
				if use_planar_dat and lw[vi] > 0.02:
					var limb_t: float = clampf((lw[vi] - 0.02) / 0.35, 0.0, 1.0)
					bw *= (1.0 - limb_t * limb_t * (3.0 - 2.0 * limb_t))

				var c_off: int = vi * 4
				if bw > 0.001:
					any_bound = true
					var vn: float = clampf((y_top - p.y) / maxf(y_top - y_bot, 0.05), 0.0, 1.0)
					var v_f: float = vn * float(nv - 1)
					var u_f: float = 0.0
					if is_cylindrical:
						var az: float = atan2(p.x - hips_xz.x, -(p.z - hips_xz.y))
						if has_open_front_split:
							u_f = fposmod(0.5 + az / TAU, 1.0) * float(nu) - 0.5
							if u_f < 0.0:
								u_f += float(nu)
							if az < 0.0 and u_f > float(u_cut_l) - 0.002 and u_f < float(u_cut_r) + 0.5:
								u_f = float(u_cut_l) - 0.002
							elif az >= 0.0 and u_f < float(u_cut_r) + 0.002 and u_f > float(u_cut_l) - 0.5:
								u_f = float(u_cut_r) + 0.002
						else:
							u_f = fposmod(0.5 + az / TAU, 1.0) * float(nu)
					else:
						var vr: int = clampi(int(roundf(v_f)), 0, nv - 1)
						var un: float = clampf((p.x - x_min_row[vr]) / maxf(x_max_row[vr] - x_min_row[vr], 0.05), 0.0, 1.0)
						u_f = un * float(nu - 1)
					var f0: Array = _sample_lattice_frame(u_f, v_f, p_rest_bind, rest_tu, rest_tv, rest_n)
					var p0: Vector3 = f0[0] as Vector3
					var tu0: Vector3 = f0[1] as Vector3
					var tv0: Vector3 = f0[2] as Vector3
					var n0: Vector3 = f0[3] as Vector3
					var d: Vector3 = p - p0
					var dn_val: float = d.dot(n0)
					if bw > 0.1:
						var ub_i: int = clampi(int(roundf(u_f)) % nu, 0, nu - 1)
						var vb_i: int = clampi(int(roundf(v_f)), 0, nv - 1)
						var l_idx: int = vb_i * nu + ub_i
						if dn_val > 0.0:
							max_outer_c0w[l_idx] = maxf(max_outer_c0w[l_idx], dn_val)
						elif dn_val < 0.0:
							min_inner_c0w[l_idx] = maxf(min_inner_c0w[l_idx], -dn_val)
					var nrm_v: Vector3 = bn[vi] if vi < bn.size() else n0
					var n_tu: float = clampf(nrm_v.dot(tu0), -0.999, 0.999)
					var n_tv: float = clampf(nrm_v.dot(tv0), -0.999, 0.999)
					var n_sign: float = 1.0 if nrm_v.dot(n0) >= 0.0 else -1.0

					custom0[c_off] = u_f
					custom0[c_off + 1] = v_f
					custom0[c_off + 2] = bw * n_sign
					custom0[c_off + 3] = dn_val

					custom1[c_off] = d.dot(tu0)
					custom1[c_off + 1] = d.dot(tv0)
					custom1[c_off + 2] = n_tu
					custom1[c_off + 3] = n_tv
				else:
					custom0[c_off] = 0.0; custom0[c_off + 1] = 0.0; custom0[c_off + 2] = 0.0; custom0[c_off + 3] = 0.0
					custom1[c_off] = 0.0; custom1[c_off + 1] = 0.0; custom1[c_off + 2] = 0.0; custom1[c_off + 3] = 0.0

			orig_arr[Mesh.ARRAY_CUSTOM0] = custom0
			orig_arr[Mesh.ARRAY_CUSTOM1] = custom1

			var flags: int = (
				(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
				| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
			)
			if orig_arr[Mesh.ARRAY_BONES] != null and (orig_arr[Mesh.ARRAY_BONES] as PackedInt32Array).size() == nv_s * 8:
				flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS

			var bs_surf: Array = orig_m.surface_get_blend_shape_arrays(si) if bs_count > 0 else []
			dup_m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, orig_arr, bs_surf, {}, flags)
			var sname: String = orig_m.surface_get_name(si)
			if not sname.is_empty():
				dup_m.surface_set_name(si, sname)

		mi.mesh = dup_m
		for bsi: int in range(bs_count):
			mi.set_blend_shape_value(bsi, saved_bs_vals[bsi])
		for si: int in range(mats.size()):
			var mat: Material = mats[si] as Material
			if mat != null:
				mi.set_surface_override_material(si, mat)
				if mat is ShaderMaterial:
					var sm: ShaderMaterial = mat as ShaderMaterial
					_bind_shader_material(sm)
					if sm.next_pass is ShaderMaterial:
						_bind_shader_material(sm.next_pass as ShaderMaterial)

	is_initialized = any_bound
	if is_initialized:
		if use_planar_dat and ContinuumClothGpuSolver.is_gpu_available():
			var gs: ContinuumClothGpuSolver = ContinuumClothGpuSolver.new()
			if gs.initialize_for_lattice(
				nu, nv, n_pts, n_tris, p_rest, p_inv_mass,
				max_outer_c0w, min_inner_c0w, p_area,
				tri_a, tri_b, tri_c,
				edge_a, edge_b, edge_rest,
				bend_a, bend_b, bend_rest
			):
				gpu_solver = gs
				gpu_active = true
				for sm_rebind: ShaderMaterial in bound_materials:
					if is_instance_valid(sm_rebind):
						sm_rebind.set_shader_parameter("cloth_lattice_tex", get_active_lattice_texture())
		reset_to_skeleton_pose(skel)
		if not gpu_active:
			update_outer_env_texture(skel, 0.014, 1.0)
		upload_to_gpu(skel, 0.0)
	return is_initialized


func _bind_shader_material(sm: ShaderMaterial) -> void:
	if sm == null:
		return
	sm.set_shader_parameter("cloth_lattice_tex", get_active_lattice_texture())
	sm.set_shader_parameter("cloth_lattice_dims", Vector4(float(nu), float(nv), 1.0 if is_cylindrical else 0.0, 0.0))
	sm.set_shader_parameter("cloth_lattice_blend", 0.0)
	if not bound_materials.has(sm):
		bound_materials.append(sm)


func _refresh_masses(mass_density: float, hoop_memory: float = 0.0) -> void:
	# Multi-layer crinoline ballgowns (hoop_memory > 0.45) carry mild inner petticoat mass;
	# un-hooped riding/velvet/silk skirts stay supple so windward front wraps cleanly around thighs/knees!
	var eff_md: float = clampf(mass_density, 0.08, 3.0)
	if is_cylindrical:
		if hoop_memory > 0.45:
			eff_md *= (1.0 + clampf(hoop_memory - 0.45, 0.0, 0.55) * 0.75)
		else:
			eff_md = minf(eff_md, 0.32)
	if absf(eff_md - _last_mass_density) < 0.0005:
		return
	_last_mass_density = eff_md
	var target_garment_mass_kg: float = clampf(eff_md * (1.55 if is_cylindrical else 1.30), 0.22, 2.50)
	var min_pt_m: float = (target_garment_mass_kg / float(maxi(64, n_pts))) if use_planar_dat else 0.0025
	for v: int in range(nv):
		for u: int in range(nu):
			var idx: int = v * nu + u
			if v == 0:
				p_inv_mass[idx] = 0.0
			else:
				var m: float = maxf(min_pt_m, p_area[idx] * eff_md)
				p_inv_mass[idx] = 1.0 / m
	if gpu_active and gpu_solver != null and gpu_solver.is_ready:
		gpu_solver.update_masses_on_gpu(n_pts, p_rest, p_inv_mass)


func reset_to_skeleton_pose(skel: Skeleton3D) -> void:
	if not is_initialized or skel == null:
		return
	var m_parent: Transform3D = Transform3D.IDENTITY
	if parent_bone_idx >= 0:
		m_parent = skel.get_bone_global_pose(parent_bone_idx) * parent_bind_inv
	if hips_bone_idx >= 0:
		var ho_r: Vector3 = skel.get_bone_global_pose(hips_bone_idx).origin
		hips_xz = Vector2(ho_r.x, ho_r.z)
	for pi: int in range(n_pts):
		var wp: Vector3 = m_parent * p_rest[pi]
		p_pos[pi] = wp
		p_prev[pi] = wp
		p_vel[pi] = Vector3.ZERO
	mounted_warm_started = false
	sim_time = 0.0
	if gpu_active and gpu_solver != null and gpu_solver.is_ready:
		_compute_lattice_frames(p_pos, lat_tu, lat_tv, lat_n)
		gpu_solver.upload_live_state_from_cpu(n_pts, n_tris, is_cylindrical, _last_n_cols > 14, hips_xz, p_pos, p_vel, lat_n, max_outer_c0w, min_inner_c0w, tri_a, tri_b, tri_c)
		var m_inv_r: Transform3D = m_parent.affine_inverse()
		gpu_solver.upload_frame_to_texture_only(nu, nv, m_inv_r, m_inv_r.basis.orthonormalized(), p_pos, lat_tu, lat_tv, lat_n)


func step_xpbd(
	skel: Skeleton3D,
	dt: float,
	wind_vec_local: Vector3,
	jump_billow: float,
	mp: Dictionary,
	col_a: PackedVector3Array,
	col_b: PackedVector3Array,
	col_r: PackedFloat32Array,
	skirt_env: PackedFloat32Array,
	env_y_min: float,
	env_y_max: float,
	env_ny: int,
	env_naz: int,
	waist_y: float,
	substeps_in: int = 2,
	skirt_barrier: ContinuumClothLattice = null
) -> void:
	if not is_initialized or skel == null:
		return
	var mass_d: float = float(mp.get("mass_density", 0.26))
	var hoop_m: float = float(mp.get("hoop_memory", 0.0))
	_refresh_masses(mass_d, hoop_m)

	var m_parent: Transform3D = Transform3D.IDENTITY
	if parent_bone_idx >= 0:
		m_parent = skel.get_bone_global_pose(parent_bone_idx) * parent_bind_inv
	if hips_bone_idx >= 0:
		var ho: Vector3 = skel.get_bone_global_pose(hips_bone_idx).origin
		hips_xz = Vector2(ho.x, ho.z)

	# Keep row 0 pinned cleanly to live parent bone pose!
	for u: int in range(nu):
		var rp: Vector3 = m_parent * p_rest[u]
		p_pos[u] = rp
		p_prev[u] = rp
		p_vel[u] = Vector3.ZERO

	var substeps: int = clampi(substeps_in, 1, 3)
	var iters: int = (mini(4, solver_iterations) if substeps <= 2 else maxi(2, solver_iterations)) if use_planar_dat else 2
	var t0_usec: int = Time.get_ticks_usec()
	last_active_dat_planes = 0
	last_dat_truncations = 0
	var sub_dt: float = dt / float(substeps)
	var inv_sub_dt: float = 1.0 / sub_dt
	var stretch_c: float = 0.000010
	var bend_c: float = float(mp.get("bend_compliance", 0.018))
	if use_planar_dat:
		# Keep macroscopic physical bending stiffness invariant across grid resolution (nv) and substep count!
		var res_scale: float = pow(11.0 / float(maxi(8, nv - 1)), 2.2)
		var sub_scale: float = pow(2.0 / float(maxi(1, substeps)), 1.65)
		bend_c *= res_scale * sub_scale
	var alpha_s: float = stretch_c / (sub_dt * sub_dt)
	var alpha_b: float = bend_c / (sub_dt * sub_dt)
	var grav_scale: float = float(mp.get("gravity_scale", 1.0))
	var damp_rate: float = clampf(0.018 + float(mp.get("air_drag", 0.30)) * 0.065, 0.016, 0.070)
	var damp_fac: float = exp(-damp_rate * sub_dt * 60.0)
	var drag_c: float = float(mp.get("drag_coeff", 1.42))
	var lift_c: float = float(mp.get("lift_coeff", 1.15))
	var tang_c: float = 0.22
	var wave_k: float = float(mp.get("wave_k", 8.4))
	var wave_om: float = float(mp.get("wave_omega", 14.2))
	var vortex_amp: float = float(mp.get("vortex_amp", 0.44))
	var multi_h: float = float(mp.get("multi_harmonic", 0.34))
	var span_tw: float = float(mp.get("spanwise_twist", 1.4))
	var hem_rip: float = float(mp.get("hem_ripple_amp", 0.22))
	var hem_flutes: float = float(mp.get("hem_flute_count", 5.0))
	var max_elev_deg: float = float(mp.get("max_elev_deg", 14.0))
	var body_margin: float = clampf(float(mp.get("shell_thickness_m", 0.012)) + 0.004, 0.007, 0.026)
	if not is_cylindrical:
		# Open back capes/mantles need +18 mm clearance over contrapposto stepped-back thighs/calves when worn bare (no under-skirt)!
		body_margin = maxf(body_margin, 0.034)
	if use_planar_dat and skirt_barrier != null and skirt_barrier.is_initialized and skirt_barrier != self:
		body_margin = maxf(body_margin, skirt_barrier.last_body_margin + 0.015)
	last_body_margin = body_margin

	var n_cols: int = col_a.size()
	_last_n_cols = n_cols
	# Mounted open back capes/mantles gently trail rearward over the saddle cantle & croup even at low trot/hover!
	var eff_wind_vec: Vector3 = wind_vec_local
	if (not is_cylindrical) and n_cols > 14:
		eff_wind_vec = Vector3(eff_wind_vec.x, maxf(eff_wind_vec.y, 0.55), maxf(eff_wind_vec.z, 3.8))
	var wind_spd: float = eff_wind_vec.length()
	var g_vec: Vector3 = Vector3(0.0, -9.81 * grav_scale, 0.0)
	var cloth_len: float = maxf(0.30, y_top - y_bot)
	var half_rho: float = 0.5 * 1.225 * 0.025

	var w_fwd: Vector3 = (eff_wind_vec / wind_spd) if wind_spd > 0.05 else Vector3(0.0, 0.0, 1.0)
	var w_right: Vector3 = Vector3.UP.cross(w_fwd)
	w_right = w_right.normalized() if w_right.length_squared() > 1e-4 else Vector3.RIGHT
	var w_up: Vector3 = w_fwd.cross(w_right).normalized()
	var wind_pitch_rad_all: float = asin(clampf(w_fwd.y, -0.85, 0.85)) if wind_spd > 0.05 else 0.0
	var sin_max_elev: float = sin(wind_pitch_rad_all + deg_to_rad(max_elev_deg))

	# Phase 2 GPU Compute Fast-Path: Single-workgroup shared-memory Planar-DAT + zero-copy Texture2DRD!
	if use_planar_dat and gpu_active and gpu_solver != null and gpu_solver.is_ready:
		var m_inv_g: Transform3D = m_parent.affine_inverse()
		var b_inv_g: Basis = m_inv_g.basis.orthonormalized()
		var has_sk_g: bool = (skirt_barrier != null and skirt_barrier.is_initialized and skirt_barrier != self and skirt_barrier.gpu_active and skirt_barrier.gpu_solver != null)
		var sk_gpu: ContinuumClothGpuSolver = skirt_barrier.gpu_solver if has_sk_g else null
		var sk_nu_g: int = skirt_barrier.nu if has_sk_g else 0
		var sk_nv_g: int = skirt_barrier.nv if has_sk_g else 0
		var sk_npts_g: int = skirt_barrier.n_pts if has_sk_g else 0
		var sk_ntris_g: int = skirt_barrier.n_tris if has_sk_g else 0
		var sk_ytop_g: float = skirt_barrier.y_top if has_sk_g else 0.90
		var hips_orig_g: Vector3 = skel.get_bone_global_pose(hips_bone_idx).origin if hips_bone_idx >= 0 else Vector3(0.0, 0.90, 0.0)
		var center_bind_g: Vector3 = m_inv_g * hips_orig_g
		var occ_cxz_g: Vector2 = Vector2(center_bind_g.x, center_bind_g.z)
		var occ_ymin_g: float = center_bind_g.y - 0.92
		var occ_ymax_g: float = center_bind_g.y + 0.16
		var do_occ_g: bool = has_sk_g and occ_env_enabled_for_outer
		if has_sk_g:
			var occ_tex: Texture2D = skirt_barrier.get_active_dat_env_texture()
			var occ_bounds: Vector4 = Vector4(occ_cxz_g.x, occ_cxz_g.y, occ_ymin_g, occ_ymax_g)
			var want_occ_st: int = 1 if (do_occ_g and occ_tex != null) else 0
			if want_occ_st != _last_occ_state or occ_bounds.distance_squared_to(_last_occ_bounds) > 1e-6:
				_last_occ_state = want_occ_st
				_last_occ_bounds = occ_bounds
				for sm_b: ShaderMaterial in bound_materials:
					if is_instance_valid(sm_b):
						sm_b.set_shader_parameter("use_outer_skirt_barrier", want_occ_st == 1)
						if want_occ_st == 1:
							sm_b.set_shader_parameter("outer_skirt_env_tex", occ_tex)
							sm_b.set_shader_parameter("outer_skirt_env_bounds", occ_bounds)
		if gpu_solver.dispatch_step(
			nu, nv, n_pts, n_tris,
			is_cylindrical, has_open_front_split, u_cut_l, u_cut_r,
			substeps, iters, sub_dt, sim_time,
			alpha_s, alpha_b, -9.81 * grav_scale, damp_fac,
			eff_wind_vec, jump_billow,
			drag_c, lift_c, wave_k, wave_om,
			vortex_amp, multi_h, span_tw, cloth_len,
			hem_rip, hem_flutes, sin_max_elev, body_margin,
			hips_xz, hoop_m, y_bot, _avg_u_rest_edge,
			col_a, col_b, col_r,
			m_parent, m_inv_g, b_inv_g,
			sk_gpu, sk_nu_g, sk_nv_g, sk_npts_g, sk_ntris_g, sk_ytop_g,
			do_occ_g, occ_env_pad_for_outer, occ_cxz_g, occ_ymin_g, occ_ymax_g
		):
			sim_time += sub_dt * float(substeps)
			last_step_usec = Time.get_ticks_usec() - t0_usec
			return

	for _sub: int in range(substeps):
		sim_time += sub_dt
		for pi: int in range(n_pts):
			p_force[pi] = Vector3.ZERO

		if wind_spd > 0.05 or absf(jump_billow) > 0.02:
			for ti: int in range(n_tris):
				var a: int = tri_a[ti]; var b: int = tri_b[ti]; var c: int = tri_c[ti]
				var pa: Vector3 = p_pos[a]; var pb: Vector3 = p_pos[b]; var pc: Vector3 = p_pos[c]
				var cr: Vector3 = (pb - pa).cross(pc - pa)
				var cr_len: float = cr.length()
				if cr_len < 1e-7:
					continue
				var area: float = 0.5 * cr_len
				var nrm: Vector3 = cr / cr_len
				var cen: Vector3 = (pa + pb + pc) * 0.3333333
				var v_row_avg: float = (float(a / nu) + float(b / nu) + float(c / nu)) / (3.0 * float(nv - 1))
				var tri_vel: Vector3 = (p_vel[a] + p_vel[b] + p_vel[c]) * 0.3333333

				var s_arc: float = v_row_avg * cloth_len
				var env_s: float = clampf((v_row_avg - 0.04) / 0.30, 0.0, 1.0)
				env_s = env_s * env_s * (3.0 - 2.0 * env_s)
				var u_col_avg: float = (float(a % nu) + float(b % nu) + float(c % nu)) / (3.0 * float(maxi(nu - 1, 1)))
				var span_ph: float = span_tw * (u_col_avg - 0.5) * TAU
				var ph1: float = wave_k * s_arc - wave_om * sim_time + span_ph
				var ph2: float = (wave_k * 1.78) * s_arc - (wave_om * 1.56) * sim_time - span_ph * 1.45 + 1.15

				var w_trans_up: float = sin(ph1) * 0.90 + cos(ph2) * multi_h
				var w_trans_lat: float = sin(ph1 * 0.85 + 0.85) * 0.32 + sin(ph2 * 1.15) * (multi_h * 0.40)
				var v_vortex: Vector3 = (w_up * w_trans_up + w_right * w_trans_lat + w_fwd * (cos(ph1) * 0.22)) * (vortex_amp * wind_spd * env_s)

				if is_cylindrical and hem_rip > 0.001 and hem_flutes > 0.5 and v_row_avg > 0.25:
					var az_c: float = atan2(cen.x - hips_xz.x, -(cen.z - hips_xz.y))
					var hem_w: float = pow(clampf((v_row_avg - 0.25) / 0.75, 0.0, 1.0), 1.25)
					var rad_d: Vector3 = Vector3(cen.x - hips_xz.x, 0.0, cen.z - hips_xz.y)
					if rad_d.length_squared() > 1e-6:
						rad_d = rad_d.normalized()
						var flute_s: float = sin(az_c * hem_flutes - wave_om * 0.85 * sim_time + wave_k * 0.55 * s_arc)
						v_vortex += rad_d * (flute_s * hem_rip * wind_spd * hem_w)

				var v_air: Vector3 = wind_vec_local + v_vortex
				if absf(jump_billow) > 0.02:
					var rad_j: Vector3 = Vector3(cen.x - hips_xz.x, 0.0, cen.z - hips_xz.y)
					if rad_j.length_squared() > 1e-6:
						v_air += (rad_j.normalized() * 6.5 + Vector3(0.0, 5.5, 0.0)) * jump_billow * env_s

				var v_rel: Vector3 = v_air - tri_vel
				var vn: float = v_rel.dot(nrm)
				var dyn_p: float = half_rho * area
				var f_tri: Vector3 = (nrm * (vn * lift_c) + v_rel * (absf(vn) * drag_c + tang_c)) * dyn_p
				# Damp excessive upward vertical lift on cylindrical skirts/coats so hip swags & open front flaps never kick upward!
				if is_cylindrical and f_tri.y > 0.0:
					f_tri.y *= (0.04 if n_cols > 14 else 0.14)
				if (not is_cylindrical) and vortex_amp > 0.01 and wind_spd > 0.5:
					var wave_p: float = (sin(ph1) * 0.82 + cos(ph2) * multi_h) * dyn_p * wind_spd * wind_spd * 0.16 * env_s
					f_tri += (w_up * wave_p + w_right * (sin(ph1 + 1.1) * wave_p * 0.30))
				var f_sh: Vector3 = f_tri * 0.3333333
				p_force[a] += f_sh
				p_force[b] += f_sh
				p_force[c] += f_sh

		if use_planar_dat:
			_build_planar_dat_halfspaces(
				col_a,
				col_b,
				col_r,
				body_margin,
				skirt_barrier,
				waist_y,
				w_fwd,
				wind_spd,
				sin_max_elev
			)

		for pi: int in range(n_pts):
			var im: float = p_inv_mass[pi]
			if im <= 0.0:
				continue
			p_prev[pi] = p_pos[pi]
			var acc: Vector3 = g_vec + p_force[pi] * im
			var al: float = acc.length()
			if al > 92.0:
				acc *= (92.0 / al)
			var v_new: Vector3 = (p_vel[pi] + acc * sub_dt) * damp_fac
			var vl: float = v_new.length()
			if vl > 8.5:
				v_new *= (8.5 / vl)
			p_vel[pi] = v_new
			var cand_p: Vector3 = p_pos[pi] + v_new * sub_dt
			if use_planar_dat:
				cand_p = _truncate_planar_dat_point(pi, cand_p)
			p_pos[pi] = cand_p

		for _it: int in range(iters):
			for ei: int in range(n_edges):
				var a: int = edge_a[ei]; var b: int = edge_b[ei]
				var wa: float = p_inv_mass[a]; var wb: float = p_inv_mass[b]
				var wsum: float = wa + wb
				if wsum <= 0.0:
					continue
				var diff: Vector3 = p_pos[b] - p_pos[a]
				var d: float = diff.length()
				if d < 1e-6:
					continue
				var corr: Vector3 = (diff / d) * ((d - edge_rest[ei]) / (wsum + alpha_s))
				if wa > 0.0:
					p_pos[a] += corr * wa
				if wb > 0.0:
					p_pos[b] -= corr * wb

			for bi: int in range(n_bends):
				var a: int = bend_a[bi]; var b: int = bend_b[bi]
				var wa: float = p_inv_mass[a]; var wb: float = p_inv_mass[b]
				var wsum: float = wa + wb
				if wsum <= 0.0:
					continue
				var diff: Vector3 = p_pos[b] - p_pos[a]
				var d: float = diff.length()
				if d < 1e-6:
					continue
				var corr: Vector3 = (diff / d) * ((d - bend_rest[bi]) / (wsum + alpha_b))
				if wa > 0.0:
					p_pos[a] += corr * wa
				if wb > 0.0:
					p_pos[b] -= corr * wb

			if use_planar_dat:
				for pi_d: int in range(nu, n_pts):
					if p_inv_mass[pi_d] <= 0.0:
						continue
					var pt_d: Vector3 = _truncate_planar_dat_point(pi_d, p_pos[pi_d])
					if pt_d.y < 0.03:
						pt_d.y = 0.03
					var anchor_d: Vector3 = p_pos[pi_d % nu]
					var dist_ad: float = pt_d.distance_to(anchor_d)
					if not is_cylindrical:
						var max_yd: float = minf(1.42, anchor_d.y + dist_ad * sin_max_elev)
						if pt_d.y > max_yd:
							pt_d.y = lerpf(pt_d.y, max_yd, 0.82)
					else:
						var rear_td: float = clampf((pt_d.z - hips_xz.y) / 0.22, 0.0, 1.0)
						var max_yc: float = (anchor_d.y + lerpf(-0.010, 0.012 - dist_ad * 0.12, rear_td)) if (n_cols > 14) else (anchor_d.y + lerpf(-0.005, 0.025 + dist_ad * 0.34, rear_td))
						if pt_d.y > max_yc:
							pt_d.y = lerpf(pt_d.y, max_yc, 0.80)
						if hoop_m > 0.75 and n_cols <= 14:
							var plate_rp: Vector3 = m_parent * p_rest[pi_d]
							pt_d = pt_d.lerp(plate_rp, clampf((hoop_m - 0.75) * 0.10, 0.0, 0.022))
					p_pos[pi_d] = pt_d

		if use_planar_dat:
			_polish_planar_dat_curved_contacts(col_a, col_b, col_r, body_margin, skirt_barrier)
		else:
			var has_barrier: bool = (skirt_barrier != null and skirt_barrier.is_initialized)
			var has_env: bool = (not has_barrier) and ((not is_cylindrical) and skirt_env.size() == env_ny * env_naz)
			var wind_pitch_rad: float = asin(clampf(w_fwd.y, -0.85, 0.85)) if wind_spd > 0.05 else 0.0
			var max_elev_rad: float = wind_pitch_rad + deg_to_rad(max_elev_deg)
			var sin_max_elev_leg: float = sin(max_elev_rad)

			for pi: int in range(n_pts):
				if p_inv_mass[pi] <= 0.0:
					continue
				var pt: Vector3 = p_pos[pi]
				for ci: int in range(n_cols):
					var ca: Vector3 = col_a[ci]; var cb: Vector3 = col_b[ci]
					var is_arm_col: bool = (ci >= 10 and ci < 14)
					var cr: float = col_r[ci] + (body_margin + 0.028 if (is_cylindrical and is_arm_col) else body_margin)
					var ab: Vector3 = cb - ca
					var ab2: float = ab.length_squared()
					var closest: Vector3 = ca + ab * clampf((pt - ca).dot(ab) / maxf(ab2, 1e-6), 0.0, 1.0)
					var delta: Vector3 = pt - closest
					var d2: float = delta.length_squared()
					if d2 < cr * cr:
						var d: float = sqrt(maxf(d2, 1e-10))
						var nrm: Vector3 = (delta / d) if d > 0.0001 else Vector3(0.0, 0.0, 1.0)
						# On arm capsules (10..13), push dorsal capes rearward (+Z behind arm) instead of downward (-Y) to prevent inverted U-hook!
						if (not is_cylindrical) and is_arm_col:
							nrm.z = maxf(nrm.z, 0.70)
							nrm.y = maxf(nrm.y, -0.05)
							nrm = nrm.normalized()
						pt = closest + nrm * cr

				# Pillar 4 (Option C-A): Strict bilinear Outer-Surface Skirt Barrier (for BOTH dorsal capes AND cylindrical longcoats!)
				if has_barrier and pt.y < waist_y + 0.04:
					var rel_b: Vector2 = Vector2(pt.x - skirt_barrier.hips_xz.x, pt.z - skirt_barrier.hips_xz.y)
					var r_cur_b: float = rel_b.length()
					var min_r_b: float = skirt_barrier.sample_env_radius_live(pt)
					if min_r_b > 0.05 and r_cur_b < min_r_b:
						var dir_b: Vector2 = (rel_b / r_cur_b) if r_cur_b > 0.001 else Vector2(0.0, 1.0)
						var blend_yb: float = clampf((waist_y + 0.04 - pt.y) / 0.04, 0.0, 1.0)
						var push_rb: float = lerpf(r_cur_b, min_r_b, blend_yb)
						pt.x = skirt_barrier.hips_xz.x + dir_b.x * push_rb
						pt.z = skirt_barrier.hips_xz.y + dir_b.y * push_rb
				elif has_env and pt.y < waist_y + 0.04:
					var rel_xz: Vector2 = Vector2(pt.x - hips_xz.x, pt.z - hips_xz.y)
					var r_cur: float = rel_xz.length()
					var yn: float = clampf((pt.y - env_y_min) / maxf(env_y_max - env_y_min, 0.1), 0.0, 0.999)
					var yb: int = clampi(int(yn * float(env_ny)), 0, env_ny - 1)
					var az: float = atan2(rel_xz.x, rel_xz.y)
					var azb: int = clampi(int(fposmod((az + PI) / TAU, 1.0) * float(env_naz)), 0, env_naz - 1)
					var min_r: float = skirt_env[yb * env_naz + azb]
					if min_r > 0.05 and r_cur < min_r:
						var dir_xz: Vector2 = (rel_xz / r_cur) if r_cur > 0.001 else Vector2(0.0, 1.0)
						var blend_y: float = clampf((waist_y + 0.04 - pt.y) / 0.14, 0.0, 1.0)
						var push_r: float = lerpf(r_cur, min_r, blend_y)
						pt.x = hips_xz.x + dir_xz.x * push_r
						pt.z = hips_xz.y + dir_xz.y * push_r

				if pt.y < 0.03:
					pt.y = 0.03
				if not is_cylindrical:
					var anchor: Vector3 = p_pos[pi % nu]
					var dist_a: float = pt.distance_to(anchor)
					var max_y_allow: float = minf(1.42, anchor.y + dist_a * sin_max_elev_leg)
					if pt.y > max_y_allow:
						pt.y = lerpf(pt.y, max_y_allow, 0.82)
				p_pos[pi] = pt

		for pi: int in range(n_pts):
			if p_inv_mass[pi] <= 0.0:
				continue
			p_vel[pi] = (p_pos[pi] - p_prev[pi]) * inv_sub_dt
	last_step_usec = Time.get_ticks_usec() - t0_usec


func update_outer_env_texture(skel: Skeleton3D, pad: float = 0.014, temporal_alpha: float = 0.55) -> void:
	if not is_initialized or _env_img == null or env_tex == null:
		return
	var m_inv: Transform3D = Transform3D.IDENTITY
	if skel != null and parent_bone_idx >= 0:
		m_inv = (skel.get_bone_global_pose(parent_bone_idx) * parent_bind_inv).affine_inverse()
	var tmp_bind: PackedFloat32Array = PackedFloat32Array(); tmp_bind.resize(ENV_NU * ENV_NV)
	var tmp_live: PackedFloat32Array = PackedFloat32Array(); tmp_live.resize(ENV_NU * ENV_NV)
	var y_span: float = maxf(env_y_max - env_y_min, 0.1)

	for v: int in range(nv):
		for u: int in range(nu):
			var idx: int = v * nu + u
			var extra_r: float = max_outer_c0w[idx] + pad
			# 1. Bind-space sample for GPU shader (matches VERTEX space across Calm, Gale & Jump!)
			var pb: Vector3 = m_inv * p_pos[idx]
			var rb: float = Vector2(pb.x - env_hips_xz_bind.x, pb.z - env_hips_xz_bind.y).length() + extra_r
			var vnb: float = clampf((env_y_max - pb.y) / y_span, 0.0, 0.999)
			var evb: int = clampi(int(roundf(vnb * float(ENV_NV - 1))), 0, ENV_NV - 1)
			var azb: float = atan2(pb.x - env_hips_xz_bind.x, -(pb.z - env_hips_xz_bind.y))
			var eub: int = clampi(int(roundf(fposmod(0.5 + azb / TAU, 1.0) * float(ENV_NU))) % ENV_NU, 0, ENV_NU - 1)
			# 2. Live-space sample for CPU XPBD barrier
			var pl: Vector3 = p_pos[idx]
			var rl: float = Vector2(pl.x - hips_xz.x, pl.z - hips_xz.y).length() + extra_r
			var vnl: float = clampf((env_y_max - pl.y) / y_span, 0.0, 0.999)
			var evl: int = clampi(int(roundf(vnl * float(ENV_NV - 1))), 0, ENV_NV - 1)
			var azl: float = atan2(pl.x - hips_xz.x, -(pl.z - hips_xz.y))
			var eul: int = clampi(int(roundf(fposmod(0.5 + azl / TAU, 1.0) * float(ENV_NU))) % ENV_NU, 0, ENV_NU - 1)
			for dv: int in range(-1, 2):
				var vvb: int = clampi(evb + dv, 0, ENV_NV - 1)
				var vvl: int = clampi(evl + dv, 0, ENV_NV - 1)
				for du: int in range(-1, 2):
					var uub: int = posmod(eub + du, ENV_NU)
					var uul: int = posmod(eul + du, ENV_NU)
					var ib: int = vvb * ENV_NU + uub
					var il: int = vvl * ENV_NU + uul
					tmp_bind[ib] = maxf(tmp_bind[ib], rb)
					tmp_live[il] = maxf(tmp_live[il], rl)

	# Hole-fill & temporally smooth both bind-space GPU texture and live-space CPU barrier
	for ev: int in range(ENV_NV):
		var row_max_b: float = 0.14
		var row_max_l: float = 0.14
		for eu: int in range(ENV_NU):
			row_max_b = maxf(row_max_b, tmp_bind[ev * ENV_NU + eu])
			row_max_l = maxf(row_max_l, tmp_live[ev * ENV_NU + eu])
		for eu: int in range(ENV_NU):
			var eidx: int = ev * ENV_NU + eu
			var tb: float = tmp_bind[eidx] if tmp_bind[eidx] > 0.05 else row_max_b * 0.92
			var tl: float = tmp_live[eidx] if tmp_live[eidx] > 0.05 else row_max_l * 0.92
			env_radii_bind[eidx] = lerpf(env_radii_bind[eidx], tb, temporal_alpha) if (env_radii_bind[eidx] > 0.05 and temporal_alpha < 0.99) else tb
			env_radii_live[eidx] = lerpf(env_radii_live[eidx], tl, temporal_alpha) if (env_radii_live[eidx] > 0.05 and temporal_alpha < 0.99) else tl
			_env_img.set_pixel(eu, ev, Color(env_radii_bind[eidx], 0.0, 0.0, 1.0))
	env_tex.update(_env_img)


func sample_env_radius_live(pt: Vector3) -> float:
	if env_radii_live.size() != ENV_NU * ENV_NV:
		return 0.0
	var vn: float = clampf((env_y_max - pt.y) / maxf(env_y_max - env_y_min, 0.1), 0.0, 0.999)
	var az: float = atan2(pt.x - hips_xz.x, -(pt.z - hips_xz.y))
	var un: float = fposmod(0.5 + az / TAU, 1.0)
	var uf: float = un * float(ENV_NU)
	var vf: float = vn * float(ENV_NV - 1)
	var u0: int = int(floor(uf)) % ENV_NU
	var u1: int = (u0 + 1) % ENV_NU
	var v0: int = clampi(int(floor(vf)), 0, ENV_NV - 1)
	var v1: int = mini(v0 + 1, ENV_NV - 1)
	var fu: float = uf - floor(uf)
	var fv: float = vf - floor(vf)
	var r00: float = env_radii_live[v0 * ENV_NU + u0]
	var r10: float = env_radii_live[v0 * ENV_NU + u1]
	var r01: float = env_radii_live[v1 * ENV_NU + u0]
	var r11: float = env_radii_live[v1 * ENV_NU + u1]
	return lerpf(lerpf(r00, r10, fu), lerpf(r01, r11, fu), fv)


func apply_outer_skirt_barrier(skirt_lat: ContinuumClothLattice) -> void:
	var has_sk: bool = (skirt_lat != null and skirt_lat.is_initialized)
	if use_planar_dat:
		var env_t: Texture2D = skirt_lat.get_active_dat_env_texture() if has_sk else null
		var active_dat_b: bool = has_sk and env_t != null
		for sm: ShaderMaterial in bound_materials:
			if is_instance_valid(sm):
				sm.set_shader_parameter("use_outer_skirt_barrier", active_dat_b)
				if active_dat_b:
					sm.set_shader_parameter("outer_skirt_env_tex", env_t)
					sm.set_shader_parameter("outer_skirt_env_bounds", Vector4(skirt_lat.env_hips_xz_bind.x, skirt_lat.env_hips_xz_bind.y, skirt_lat.env_y_min, skirt_lat.env_y_max))
		return
	var active_b: bool = has_sk and skirt_lat.env_tex != null
	var bounds: Vector4 = Vector4(
		skirt_lat.env_hips_xz_bind.x, skirt_lat.env_hips_xz_bind.y, skirt_lat.env_y_min, skirt_lat.env_y_max
	) if active_b else Vector4(0.0, 0.0, 0.05, 1.05)
	for sm: ShaderMaterial in bound_materials:
		if is_instance_valid(sm):
			sm.set_shader_parameter("use_outer_skirt_barrier", active_b)
			if active_b:
				sm.set_shader_parameter("outer_skirt_env_tex", skirt_lat.env_tex)
				sm.set_shader_parameter("outer_skirt_env_bounds", bounds)


func set_gpu_mounted_envelope_enabled(enabled: bool) -> void:
	for sm: ShaderMaterial in bound_materials:
		if is_instance_valid(sm):
			sm.set_shader_parameter("mounted_envelope_active", enabled)


func update_occupancy_env_texture_for_outer(
	skel: Skeleton3D,
	outer_lat: ContinuumClothLattice,
	pad: float = 0.012,
	enable_gpu_barrier: bool = true
) -> void:
	if outer_lat == null or not outer_lat.is_initialized:
		return
	if not enable_gpu_barrier or not is_initialized or _dat_env_img == null or dat_env_tex == null or skel == null:
		for sm_off: ShaderMaterial in outer_lat.bound_materials:
			if is_instance_valid(sm_off):
				sm_off.set_shader_parameter("use_outer_skirt_barrier", false)
		return

	# Transform live inner-skirt triangles directly into outer_lat's EXACT parent bind-space (matches VERTEX 1:1
	# for both Hips-parented longcoats AND UpperChest-parented dorsal mantles under torso pitch/breathing!)
	var m_outer_inv: Transform3D = Transform3D.IDENTITY
	if outer_lat.parent_bone_idx >= 0:
		m_outer_inv = (skel.get_bone_global_pose(outer_lat.parent_bone_idx) * outer_lat.parent_bind_inv).affine_inverse()
	var center_bind: Vector3 = m_outer_inv * (skel.get_bone_global_pose(hips_bone_idx).origin if hips_bone_idx >= 0 else Vector3(0.0, 0.90, 0.0))
	var cxz: Vector2 = Vector2(center_bind.x, center_bind.z)

	var occ_grid: PackedFloat32Array = PackedFloat32Array()
	occ_grid.resize(DAT_ENV_NU * DAT_ENV_NV)
	var b_ymin: float = 999.0
	var b_ymax: float = -999.0
	var b_pts: PackedVector3Array = PackedVector3Array()
	b_pts.resize(n_pts)
	for pi: int in range(n_pts):
		var bp: Vector3 = m_outer_inv * p_pos[pi]
		b_pts[pi] = bp
		b_ymin = minf(b_ymin, bp.y)
		b_ymax = maxf(b_ymax, bp.y)
	b_ymin -= 0.04
	b_ymax += 0.03
	var y_span: float = maxf(b_ymax - b_ymin, 0.12)

	# Rasterize 4x4 interior barycentric samples per ACTUAL inner-skirt triangle (0 hole-filling in open splits or windward gaps!)
	var bary_steps: PackedFloat32Array = PackedFloat32Array([0.0, 0.3333, 0.6667, 1.0])
	for ti: int in range(n_tris):
		var ia: int = tri_a[ti]; var ib: int = tri_b[ti]; var ic: int = tri_c[ti]
		var pa: Vector3 = b_pts[ia]; var pb: Vector3 = b_pts[ib]; var pc: Vector3 = b_pts[ic]
		var tri_pad: float = maxf(max_outer_c0w[ia], maxf(max_outer_c0w[ib], max_outer_c0w[ic])) + pad
		for s_u: float in bary_steps:
			for s_v: float in bary_steps:
				if s_u + s_v > 1.001:
					continue
				var w_c: float = maxf(0.0, 1.0 - s_u - s_v)
				var sp: Vector3 = pa * w_c + pb * s_u + pc * s_v
				var rel: Vector2 = Vector2(sp.x - cxz.x, sp.z - cxz.y)
				var r_val: float = rel.length() + tri_pad
				var vn: float = clampf((b_ymax - sp.y) / y_span, 0.0, 0.9999)
				var ev: int = clampi(int(roundf(vn * float(DAT_ENV_NV - 1))), 0, DAT_ENV_NV - 1)
				var az: float = atan2(rel.x, -rel.y)
				var eu: int = clampi(int(roundf(fposmod(0.5 + az / TAU, 1.0) * float(DAT_ENV_NU))) % DAT_ENV_NU, 0, DAT_ENV_NU - 1)
				var gidx: int = ev * DAT_ENV_NU + eu
				if r_val > occ_grid[gidx]:
					occ_grid[gidx] = r_val

	# 1-texel border dilation so occupied skirt panel borders aren't eroded by bilinear 0-neighbor filtering,
	# while open front splits and windward thigh zones remain strictly 0.0 (ZERO phantom 360-deg hoop!)
	for ev2: int in range(DAT_ENV_NV):
		for eu2: int in range(DAT_ENV_NU):
			var best_r: float = occ_grid[ev2 * DAT_ENV_NU + eu2]
			if best_r <= 0.001:
				var nb_cnt: int = 0
				var nb_max: float = 0.0
				for dv2: int in range(-1, 2):
					var vv2: int = clampi(ev2 + dv2, 0, DAT_ENV_NV - 1)
					for du2: int in range(-1, 2):
						var nr: float = occ_grid[vv2 * DAT_ENV_NU + posmod(eu2 + du2, DAT_ENV_NU)]
						if nr > 0.05:
							nb_cnt += 1
							nb_max = maxf(nb_max, nr)
				# Fill isolated 1-texel interior pinholes (>=4 occupied neighbors), keep open splits/windward gaps 0.0!
				if nb_cnt >= 4:
					best_r = nb_max
				elif nb_cnt >= 2:
					best_r = nb_max * 0.985
			_dat_env_img.set_pixel(eu2, ev2, Color(best_r, 0.0, 0.0, 1.0))
	dat_env_tex.update(_dat_env_img)

	var bounds_dat: Vector4 = Vector4(cxz.x, cxz.y, b_ymin, b_ymax)
	for sm_on: ShaderMaterial in outer_lat.bound_materials:
		if is_instance_valid(sm_on):
			sm_on.set_shader_parameter("use_outer_skirt_barrier", true)
			sm_on.set_shader_parameter("outer_skirt_env_tex", dat_env_tex)
			sm_on.set_shader_parameter("outer_skirt_env_bounds", bounds_dat)


func build_radial_envelope(y_min: float, y_max: float, ny: int, naz: int, pad: float) -> PackedFloat32Array:
	var env: PackedFloat32Array = PackedFloat32Array()
	env.resize(ny * naz)
	if not is_initialized:
		return env
	for pi: int in range(n_pts):
		var pt: Vector3 = p_pos[pi]
		if pt.y < y_min or pt.y > y_max:
			continue
		var rel: Vector2 = Vector2(pt.x - hips_xz.x, pt.z - hips_xz.y)
		var r: float = rel.length() + pad
		var yn: float = clampf((pt.y - y_min) / maxf(y_max - y_min, 0.1), 0.0, 0.999)
		var yb: int = clampi(int(yn * float(ny)), 0, ny - 1)
		var az: float = atan2(rel.x, rel.y)
		var azb: int = clampi(int(fposmod((az + PI) / TAU, 1.0) * float(naz)), 0, naz - 1)
		var idx: int = yb * naz + azb
		if r > env[idx]:
			env[idx] = r
	var sm: PackedFloat32Array = env.duplicate()
	for yb: int in range(ny):
		for azb: int in range(naz):
			var best: float = env[yb * naz + azb]
			for dy: int in [-1, 0, 1]:
				var yy: int = clampi(yb + dy, 0, ny - 1)
				for da: int in [-1, 0, 1]:
					var aa: int = posmod(azb + da, naz)
					best = maxf(best, env[yy * naz + aa] * (1.0 if (dy == 0 and da == 0) else 0.99))
			sm[yb * naz + azb] = best
	return sm


func upload_to_gpu(skel: Skeleton3D, blend_weight: float) -> void:
	if not is_initialized:
		return
	var bw: float = clampf(blend_weight, 0.0, 1.0)
	if gpu_active and gpu_solver != null and gpu_solver.is_ready:
		if absf(bw - _last_uploaded_blend) > 0.0005:
			_last_uploaded_blend = bw
			for sm_g: ShaderMaterial in bound_materials:
				if is_instance_valid(sm_g):
					sm_g.set_shader_parameter("cloth_lattice_blend", bw)
		return
	if _img == null or lattice_tex == null:
		return
	if bw > 0.001 and skel != null:
		_compute_lattice_frames(p_pos, lat_tu, lat_tv, lat_n)
		var m_inv: Transform3D = Transform3D.IDENTITY
		if parent_bone_idx >= 0:
			m_inv = (skel.get_bone_global_pose(parent_bone_idx) * parent_bind_inv).affine_inverse()
		var b_inv: Basis = m_inv.basis.orthonormalized()
		for v: int in range(nv):
			for u: int in range(nu):
				var idx: int = v * nu + u
				var pb: Vector3 = m_inv * p_pos[idx]
				var tub: Vector3 = (b_inv * lat_tu[idx]).normalized()
				var tvb: Vector3 = (b_inv * lat_tv[idx]).normalized()
				var nb: Vector3 = (b_inv * lat_n[idx]).normalized()
				_img.set_pixel(u, v, Color(pb.x, pb.y, pb.z, 1.0))
				_img.set_pixel(u, nv + v, Color(tub.x, tub.y, tub.z, 0.0))
				_img.set_pixel(u, nv * 2 + v, Color(tvb.x, tvb.y, tvb.z, 0.0))
				_img.set_pixel(u, nv * 3 + v, Color(nb.x, nb.y, nb.z, 0.0))
		lattice_tex.update(_img)

	if absf(bw - _last_uploaded_blend) > 0.0005:
		_last_uploaded_blend = bw
		for sm: ShaderMaterial in bound_materials:
			if is_instance_valid(sm):
				sm.set_shader_parameter("cloth_lattice_blend", bw)


func set_blend_only(blend_weight: float) -> void:
	var bw: float = clampf(blend_weight, 0.0, 1.0)
	if absf(bw - _last_uploaded_blend) <= 0.0005:
		return
	_last_uploaded_blend = bw
	for sm: ShaderMaterial in bound_materials:
		if is_instance_valid(sm):
			sm.set_shader_parameter("cloth_lattice_blend", bw)


func get_max_swing_deg(skel: Skeleton3D) -> float:
	if not is_initialized or skel == null or n_pts == 0:
		return 0.0
	sync_gpu_to_cpu_if_needed()
	var m_parent: Transform3D = Transform3D.IDENTITY
	if parent_bone_idx >= 0:
		m_parent = skel.get_bone_global_pose(parent_bone_idx) * parent_bind_inv
	var max_deg: float = 0.0
	var v_tip: int = nv - 1
	for u: int in range(nu):
		var root_p: Vector3 = p_pos[u]
		var rest_tip: Vector3 = m_parent * p_rest[v_tip * nu + u]
		var cur_tip: Vector3 = p_pos[v_tip * nu + u]
		var d0: Vector3 = (rest_tip - root_p).normalized()
		var d1: Vector3 = (cur_tip - root_p).normalized()
		if d0.length_squared() > 0.5 and d1.length_squared() > 0.5:
			max_deg = maxf(max_deg, rad_to_deg(d0.angle_to(d1)))
	return max_deg


func _are_u_cols_non_adjacent(u_i: int, u_j: int) -> bool:
	if not is_cylindrical:
		return absi(u_i - u_j) >= 2
	if has_open_front_split and u_cut_r >= 0:
		var s_i: int = posmod(u_i - u_cut_r, nu)
		var s_j: int = posmod(u_j - u_cut_r, nu)
		return absi(s_i - s_j) >= 2
	var du: int = absi(u_i - u_j)
	return mini(du, nu - du) >= 2


static func _closest_point_on_tri(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab: Vector3 = b - a
	var ac: Vector3 = c - a
	var ap: Vector3 = p - a
	var d1: float = ab.dot(ap)
	var d2: float = ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp: Vector3 = p - b
	var d3: float = ab.dot(bp)
	var d4: float = ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc: float = d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var v_ab: float = d1 / maxf(d1 - d3, 1e-8)
		return a + ab * v_ab
	var cp: Vector3 = p - c
	var d5: float = ab.dot(cp)
	var d6: float = ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb: float = d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var w_ac: float = d2 / maxf(d2 - d6, 1e-8)
		return a + ac * w_ac
	var va: float = d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var w_bc: float = (d4 - d3) / maxf((d4 - d3) + (d5 - d6), 1e-8)
		return b + (c - b) * w_bc
	var denom: float = 1.0 / maxf(va + vb + vc, 1e-8)
	var v_in: float = vb * denom
	var w_in: float = vc * denom
	return a + ab * v_in + ac * w_in


func _prepare_planar_dat_surface_cache() -> void:
	if _tri_bmin.size() != n_tris:
		_tri_bmin.resize(n_tris)
		_tri_bmax.resize(n_tris)
		_tri_out_n.resize(n_tris)
		_tri_thick.resize(n_tris)
	if _tri_in_thick.size() != n_tris:
		_tri_in_thick.resize(n_tris)
	if _tri_hash_next.size() != n_tris:
		_tri_hash_next.resize(n_tris)
	if _tri_hash_head.size() != DAT_HASH_BUCKETS:
		_tri_hash_head.resize(DAT_HASH_BUCKETS)
	_tri_hash_head.fill(-1)

	for ti: int in range(n_tris):
		var ia: int = tri_a[ti]
		var ib: int = tri_b[ti]
		var ic: int = tri_c[ti]
		var pa: Vector3 = p_pos[ia]
		var pb: Vector3 = p_pos[ib]
		var pc: Vector3 = p_pos[ic]
		_tri_bmin[ti] = Vector3(
			minf(pa.x, minf(pb.x, pc.x)),
			minf(pa.y, minf(pb.y, pc.y)),
			minf(pa.z, minf(pb.z, pc.z))
		)
		_tri_bmax[ti] = Vector3(
			maxf(pa.x, maxf(pb.x, pc.x)),
			maxf(pa.y, maxf(pb.y, pc.y)),
			maxf(pa.z, maxf(pb.z, pc.z))
		)
		var cr: Vector3 = (pb - pa).cross(pc - pa) if is_cylindrical else (pc - pa).cross(pb - pa)
		var clen: float = cr.length()
		var nrm: Vector3 = (cr / clen) if clen > 1e-7 else Vector3(0.0, 1.0 if not is_cylindrical else 0.0, 1.0)
		var cen: Vector3 = (pa + pb + pc) * 0.3333333
		if is_cylindrical:
			var rx: float = cen.x - hips_xz.x
			var rz: float = cen.z - hips_xz.y
			var r_horiz2: float = rx * rx + rz * rz
			if (_last_n_cols > 14) and rz > 0.18 and absf(nrm.y) > 0.68 and r_horiz2 > 0.030:
				# Horizontal mounted horse-croup drape: exterior facing outer coat is strictly UPWARD (+Y)!
				if nrm.y < 0.0:
					nrm = -nrm
			elif r_horiz2 > 1e-5:
				var rad_xz: Vector2 = Vector2(rx, rz) / sqrt(r_horiz2)
				if (nrm.x * rad_xz.x + nrm.z * rad_xz.y) < -0.12:
					nrm = -nrm
				if _last_n_cols <= 14:
					nrm.y = clampf(nrm.y, -0.36, 0.46)
					if (nrm.x * rad_xz.x + nrm.z * rad_xz.y) < 0.35:
						var bxz: Vector2 = Vector2(nrm.x, nrm.z).lerp(rad_xz, 0.65).normalized()
						nrm.x = bxz.x
						nrm.z = bxz.y
					nrm = nrm.normalized()
		else:
			var rc_x: float = cen.x - hips_xz.x
			var rc_z: float = cen.z - hips_xz.y
			if (rc_x * rc_x + rc_z * rc_z) > 1e-4 and (rc_x * nrm.x + rc_z * nrm.z) < 0.0:
				nrm = -nrm
		_tri_out_n[ti] = nrm
		_tri_thick[ti] = maxf(max_outer_c0w[ia], maxf(max_outer_c0w[ib], max_outer_c0w[ic]))
		_tri_in_thick[ti] = maxf(min_inner_c0w[ia], maxf(min_inner_c0w[ib], min_inner_c0w[ic]))
		var hx: int = int(floor(cen.x * DAT_TRI_INV_CELL))
		var hy: int = int(floor(cen.y * DAT_TRI_INV_CELL))
		var hz: int = int(floor(cen.z * DAT_TRI_INV_CELL))
		var hb: int = ((hx * 73856093) ^ (hy * 19349663) ^ (hz * 83492791)) & DAT_HASH_MASK
		_tri_hash_next[ti] = _tri_hash_head[hb]
		_tri_hash_head[hb] = ti


func _add_dat_plane(pi: int, nrm: Vector3, plane_d: float, g0: float) -> void:
	var c: int = _dat_cnt[pi]
	if c >= MAX_DAT_PLANES_PER_VERT:
		return
	var base: int = pi * MAX_DAT_PLANES_PER_VERT + c
	_dat_n[base] = nrm
	_dat_d[base] = plane_d
	_dat_g0[base] = maxf(0.0, g0)
	_dat_cnt[pi] = c + 1
	last_active_dat_planes += 1


func _build_planar_dat_halfspaces(
	col_a: PackedVector3Array,
	col_b: PackedVector3Array,
	col_r: PackedFloat32Array,
	body_margin: float,
	skirt_barrier: ContinuumClothLattice,
	waist_y: float,
	_w_fwd: Vector3,
	_wind_spd: float,
	_sin_max_elev: float
) -> void:
	if _dat_cnt.size() != n_pts:
		_dat_n.resize(n_pts * MAX_DAT_PLANES_PER_VERT)
		_dat_d.resize(n_pts * MAX_DAT_PLANES_PER_VERT)
		_dat_g0.resize(n_pts * MAX_DAT_PLANES_PER_VERT)
		_dat_cnt.resize(n_pts)
	_dat_cnt.fill(0)

	var has_skirt_mesh: bool = (skirt_barrier != null and skirt_barrier.is_initialized and skirt_barrier != self)
	if has_skirt_mesh:
		skirt_barrier._prepare_planar_dat_surface_cache()

	var n_cols: int = col_a.size()
	var is_mounted_cols: bool = (n_cols > 14)
	var act_reach: float = 0.085
	var layer_reach: float = 0.085
	var sagitta_pad: float = 0.38 * (1.0 - cos(PI / float(maxi(12, nu)))) + (0.0145 if is_mounted_cols else 0.0085)

	# 1. Body + Mount/Saddle Analytic Capsule Separating Half-Spaces (lambda = 1.0)
	#    + 2A. VF (Outer Vertex -> Inner Skirt Triangles via O(1) 2048-bucket 3D Spatial Hash)
	for pi: int in range(nu, n_pts):
		if p_inv_mass[pi] <= 0.0:
			continue
		var pt: Vector3 = p_pos[pi]

		var v_row_i: int = pi / nu
		var waist_col_scale: float = clampf(float(v_row_i) / 2.2, 0.62, 1.0)
		for ci: int in range(n_cols):
			var is_arm_col: bool = (ci >= 10 and ci < 14)
			if is_cylindrical and ((ci >= 2 and ci <= 4) or is_arm_col):
				continue
			var ca: Vector3 = col_a[ci]
			var cb: Vector3 = col_b[ci]
			var is_ext_col: bool = (ci >= 14)
			var is_mounted_thigh: bool = (is_mounted_cols and (ci == 6 or ci == 7))
			var is_mounted_calf: bool = (is_mounted_cols and (ci == 8 or ci == 9))
			var eff_rad_base: float = col_r[ci] * (lerpf(0.84, 1.0, waist_col_scale) if (is_ext_col and v_row_i <= 2) else 1.0)
			if is_mounted_thigh:
				eff_rad_base += 0.032
			elif is_mounted_calf:
				eff_rad_base += 0.022
			var cr: float = eff_rad_base + (body_margin + 0.026 if ((not is_cylindrical) and is_arm_col) else body_margin) * waist_col_scale
			var ab: Vector3 = cb - ca
			var ab2: float = ab.length_squared()
			var closest: Vector3 = ca + ab * (clampf((pt - ca).dot(ab) / ab2, 0.0, 1.0) if ab2 > 1e-6 else 0.0)
			var delta: Vector3 = pt - closest
			var d2: float = delta.length_squared()
			var max_r: float = cr + act_reach
			if d2 < max_r * max_r:
				var dist: float = sqrt(maxf(d2, 1e-10))
				var nrm: Vector3 = (delta / dist) if dist > 0.0001 else Vector3(0.0, 1.0, 0.0)
				# Prevent lowered arm capsules from hooking capes downward, or horse neck (ci==17)/cantle (ci==16) from launching waist rows upward!
				if (not is_cylindrical) and is_arm_col:
					nrm.z = maxf(nrm.z, 0.55)
					nrm.y = maxf(nrm.y, -0.05)
					nrm = nrm.normalized()
				elif is_mounted_thigh and nrm.y > -0.25 and nrm.y < 0.30:
					nrm.y = 0.30
					nrm = nrm.normalized()
				elif ci == 17 and nrm.y > 0.08:
					nrm.y = 0.08
					if absf(nrm.x) < 0.20 and nrm.z < 0.25:
						nrm.z = 0.45
					nrm = nrm.normalized()
				elif is_ext_col and v_row_i <= 3 and nrm.y > 0.32:
					nrm.y = 0.32
					nrm = nrm.normalized()
				if dist < cr:
					pt = closest + nrm * (cr + 0.0004)
				var p_plane: Vector3 = closest + nrm * cr
				var pd: float = nrm.dot(p_plane)
				_add_dat_plane(pi, nrm, pd, nrm.dot(pt) - pd)

		if has_skirt_mesh and pt.y < skirt_barrier.y_top + 0.06:
			var coat_in_t: float = min_inner_c0w[pi]
			var best_t0: int = -1; var best_d0: float = 999.0
			var best_t1: int = -1; var best_d1: float = 999.0
			var qx: int = int(floor(pt.x * DAT_TRI_INV_CELL))
			var qy: int = int(floor(pt.y * DAT_TRI_INV_CELL))
			var qz: int = int(floor(pt.z * DAT_TRI_INV_CELL))
			for dx: int in range(-1, 2):
				for dy: int in range(-1, 2):
					for dz: int in range(-1, 2):
						var hb: int = (((qx + dx) * 73856093) ^ ((qy + dy) * 19349663) ^ ((qz + dz) * 83492791)) & DAT_HASH_MASK
						var ti: int = skirt_barrier._tri_hash_head[hb]
						while ti >= 0:
							var bmin: Vector3 = skirt_barrier._tri_bmin[ti]
							var bmax: Vector3 = skirt_barrier._tri_bmax[ti]
							if pt.x >= bmin.x - layer_reach and pt.x <= bmax.x + layer_reach \
								and pt.y >= bmin.y - layer_reach and pt.y <= bmax.y + layer_reach \
								and pt.z >= bmin.z - layer_reach and pt.z <= bmax.z + layer_reach:
								var ia: int = skirt_barrier.tri_a[ti]
								var ib: int = skirt_barrier.tri_b[ti]
								var ic: int = skirt_barrier.tri_c[ti]
								var cp: Vector3 = _closest_point_on_tri(pt, skirt_barrier.p_pos[ia], skirt_barrier.p_pos[ib], skirt_barrier.p_pos[ic])
								var dd2: float = pt.distance_squared_to(cp)
								if dd2 < best_d0 and ti != best_t0:
									best_d1 = best_d0; best_t1 = best_t0
									best_d0 = dd2; best_t0 = ti
								elif dd2 < best_d1 and ti != best_t0 and ti != best_t1:
									best_d1 = dd2; best_t1 = ti
							ti = skirt_barrier._tri_hash_next[ti]

			for pick_t: int in [best_t0, best_t1]:
				if pick_t < 0:
					continue
				var ia2: int = skirt_barrier.tri_a[pick_t]
				var ib2: int = skirt_barrier.tri_b[pick_t]
				var ic2: int = skirt_barrier.tri_c[pick_t]
				var cp2: Vector3 = _closest_point_on_tri(pt, skirt_barrier.p_pos[ia2], skirt_barrier.p_pos[ib2], skirt_barrier.p_pos[ic2])
				var tri_n: Vector3 = skirt_barrier._tri_out_n[pick_t]
				var diff_t: Vector3 = pt - cp2
				var len_t: float = diff_t.length()
				if len_t > layer_reach:
					continue
				var sep_n: Vector3 = tri_n
				if len_t > 0.002 and diff_t.dot(tri_n) > 0.25 * len_t:
					sep_n = diff_t / len_t
				var signed_s: float = sep_n.dot(pt - cp2)
				if signed_s < -0.10:
					continue
				var d_layer: float = skirt_barrier._tri_thick[pick_t] + coat_in_t + sagitta_pad + 0.004
				if signed_s < d_layer:
					pt += sep_n * (d_layer - signed_s + 0.0005)
				var p_pl_t: Vector3 = cp2 + sep_n * d_layer
				var pd_t: float = sep_n.dot(p_pl_t)
				_add_dat_plane(pi, sep_n, pd_t, sep_n.dot(pt) - pd_t)

		p_pos[pi] = pt

	# 2B. FV (Inner Skirt Wave-Crest Vertices -> Outer Coat Triangle Interiors via Spatial Hash)
	#     Uses idempotent per-vertex max-lift (never accumulating += multiple times on small high-pleat triangles!)
	if has_skirt_mesh:
		_prepare_planar_dat_surface_cache()
		var fv_max_lift: PackedFloat32Array = PackedFloat32Array()
		fv_max_lift.resize(n_pts)
		var fv_lift_dir: PackedVector3Array = PackedVector3Array()
		fv_lift_dir.resize(n_pts)
		for si: int in range(0, skirt_barrier.n_pts):
			var sq: Vector3 = skirt_barrier.p_pos[si]
			if sq.y >= skirt_barrier.y_top + 0.06:
				continue
			var best_ot: int = -1
			var best_od2: float = layer_reach * layer_reach
			var sx: int = int(floor(sq.x * DAT_TRI_INV_CELL))
			var sy: int = int(floor(sq.y * DAT_TRI_INV_CELL))
			var sz: int = int(floor(sq.z * DAT_TRI_INV_CELL))
			for dx2: int in range(-1, 2):
				for dy2: int in range(-1, 2):
					for dz2: int in range(-1, 2):
						var hb2: int = (((sx + dx2) * 73856093) ^ ((sy + dy2) * 19349663) ^ ((sz + dz2) * 83492791)) & DAT_HASH_MASK
						var oti: int = _tri_hash_head[hb2]
						while oti >= 0:
							var obmin: Vector3 = _tri_bmin[oti]
							var obmax: Vector3 = _tri_bmax[oti]
							if sq.x >= obmin.x - layer_reach and sq.x <= obmax.x + layer_reach \
								and sq.y >= obmin.y - layer_reach and sq.y <= obmax.y + layer_reach \
								and sq.z >= obmin.z - layer_reach and sq.z <= obmax.z + layer_reach:
								var oa: int = tri_a[oti]; var ob: int = tri_b[oti]; var oc: int = tri_c[oti]
								var ocp: Vector3 = _closest_point_on_tri(sq, p_pos[oa], p_pos[ob], p_pos[oc])
								var od2: float = sq.distance_squared_to(ocp)
								if od2 < best_od2:
									best_od2 = od2
									best_ot = oti
							oti = _tri_hash_next[oti]
			if best_ot >= 0:
				var oa2: int = tri_a[best_ot]; var ob2: int = tri_b[best_ot]; var oc2: int = tri_c[best_ot]
				var ocp2: Vector3 = _closest_point_on_tri(sq, p_pos[oa2], p_pos[ob2], p_pos[oc2])
				var out_n2: Vector3 = _tri_out_n[best_ot]
				var signed_fv: float = out_n2.dot(ocp2 - sq)
				var d_fv: float = skirt_barrier.max_outer_c0w[si] + _tri_in_thick[best_ot] + sagitta_pad + 0.0055
				if signed_fv > -0.085 and signed_fv < d_fv + 0.032:
					if signed_fv < d_fv:
						var need_lift: float = minf(0.028, d_fv - signed_fv + 0.0005)
						for ov: int in [oa2, ob2, oc2]:
							if p_inv_mass[ov] > 0.0 and need_lift > fv_max_lift[ov]:
								fv_max_lift[ov] = need_lift
								fv_lift_dir[ov] = out_n2
					var p_pl_fv: Vector3 = sq + out_n2 * d_fv
					var pd_fv: float = out_n2.dot(p_pl_fv)
					if p_inv_mass[oa2] > 0.0: _add_dat_plane(oa2, out_n2, pd_fv, out_n2.dot(p_pos[oa2]) - pd_fv)
					if p_inv_mass[ob2] > 0.0: _add_dat_plane(ob2, out_n2, pd_fv, out_n2.dot(p_pos[ob2]) - pd_fv)
					if p_inv_mass[oc2] > 0.0: _add_dat_plane(oc2, out_n2, pd_fv, out_n2.dot(p_pos[oc2]) - pd_fv)
		for ov_apply: int in range(nu, n_pts):
			if fv_max_lift[ov_apply] > 0.0:
				p_pos[ov_apply] += fv_lift_dir[ov_apply] * fv_max_lift[ov_apply]

	# 3. Non-Adjacent Cloth Self-Collision Midpoint Separating Half-Spaces (O(N) 256-bucket Spatial Hash!)
	var d_self: float = clampf(minf(0.016, _avg_u_rest_edge * 0.64), 0.008, 0.016)
	var self_reach: float = d_self + 0.036
	var self_reach2: float = self_reach * self_reach
	var start_self_idx: int = mini(n_pts, nu * 2)
	if _pt_hash_head.size() != DAT_HASH_BUCKETS:
		_pt_hash_head.resize(DAT_HASH_BUCKETS)
	if _pt_hash_next.size() != n_pts:
		_pt_hash_next.resize(n_pts)
	_pt_hash_head.fill(-1)
	for i_ins: int in range(start_self_idx, n_pts):
		if p_inv_mass[i_ins] <= 0.0:
			continue
		var pp: Vector3 = p_pos[i_ins]
		var px_i: int = int(floor(pp.x * DAT_PT_INV_CELL))
		var py_i: int = int(floor(pp.y * DAT_PT_INV_CELL))
		var pz_i: int = int(floor(pp.z * DAT_PT_INV_CELL))
		var ph: int = ((px_i * 73856093) ^ (py_i * 19349663) ^ (pz_i * 83492791)) & DAT_HASH_MASK
		_pt_hash_next[i_ins] = _pt_hash_head[ph]
		_pt_hash_head[ph] = i_ins

	for i: int in range(start_self_idx, n_pts):
		if p_inv_mass[i] <= 0.0 or _dat_cnt[i] >= MAX_DAT_PLANES_PER_VERT:
			continue
		var ui: int = i % nu
		var vi: int = i / nu
		var pi_p: Vector3 = p_pos[i]
		var cx: int = int(floor(pi_p.x * DAT_PT_INV_CELL))
		var cy: int = int(floor(pi_p.y * DAT_PT_INV_CELL))
		var cz: int = int(floor(pi_p.z * DAT_PT_INV_CELL))
		for dx3: int in range(-1, 2):
			for dy3: int in range(-1, 2):
				for dz3: int in range(-1, 2):
					var ph2: int = (((cx + dx3) * 73856093) ^ ((cy + dy3) * 19349663) ^ ((cz + dz3) * 83492791)) & DAT_HASH_MASK
					var j: int = _pt_hash_head[ph2]
					while j >= 0:
						if j > i and p_inv_mass[j] > 0.0:
							var uj: int = j % nu
							var vj: int = j / nu
							if _are_u_cols_non_adjacent(ui, uj) or absi(vi - vj) > 2:
								var pj_p: Vector3 = p_pos[j]
								var d2_s: float = pi_p.distance_squared_to(pj_p)
								if d2_s < self_reach2 and d2_s >= 1e-10:
									var dist_s: float = sqrt(d2_s)
									var n_ij: Vector3 = (pi_p - pj_p) / dist_s
									var mid_p: Vector3 = (pi_p + pj_p) * 0.5
									var half_gap: float = 0.5 * minf(d_self, dist_s * 0.90)
									var p_i_pl: Vector3 = mid_p + n_ij * half_gap
									var p_j_pl: Vector3 = mid_p - n_ij * half_gap
									var pd_i: float = n_ij.dot(p_i_pl)
									var pd_j: float = (-n_ij).dot(p_j_pl)
									_add_dat_plane(i, n_ij, pd_i, n_ij.dot(pi_p) - pd_i)
									_add_dat_plane(j, -n_ij, pd_j, (-n_ij).dot(pj_p) - pd_j)
						j = _pt_hash_next[j]


func _truncate_planar_dat_point(pi: int, cand: Vector3) -> Vector3:
	var cnt: int = _dat_cnt[pi]
	if cnt <= 0:
		return cand
	var x: Vector3 = cand
	var base: int = pi * MAX_DAT_PLANES_PER_VERT
	var keep_frac: float = 1.0 - DAT_GAMMA_R
	# Two POCS half-space projection passes enforce n_k . x - d_k >= (1 - gamma_r) * g0_k
	# while keeping 100% of tangential displacement unconstrained (zero artificial friction/deadlocks!)
	for _pass_i: int in range(2):
		var any_clip: bool = false
		for k: int in range(cnt):
			var idx: int = base + k
			var nrm: Vector3 = _dat_n[idx]
			var min_signed: float = _dat_d[idx] + keep_frac * _dat_g0[idx]
			var cur_signed: float = nrm.dot(x)
			if cur_signed < min_signed:
				x += nrm * (min_signed - cur_signed)
				any_clip = true
				last_dat_truncations += 1
		if not any_clip:
			break
	return x


func _polish_planar_dat_curved_contacts(
	col_a: PackedVector3Array,
	col_b: PackedVector3Array,
	col_r: PackedFloat32Array,
	body_margin: float,
	skirt_barrier: ContinuumClothLattice
) -> void:
	# Exact curved-manifold post-iteration verification: catches any vertex that slid tangentially
	# across a curved capsule or adjacent inner-skirt triangle during the linearized half-space iterations!
	var n_cols: int = col_a.size()
	var is_mounted_cols: bool = (n_cols > 14)
	var has_skirt_mesh: bool = (skirt_barrier != null and skirt_barrier.is_initialized and skirt_barrier != self)
	var sagitta_pad: float = 0.38 * (1.0 - cos(PI / float(maxi(12, nu)))) + (0.017 if is_mounted_cols else 0.011)
	var reach_p: float = 0.080

	# 1. Post-iteration FV polish FIRST: lifts outer-coat triangles over inner-skirt crests before final per-vertex VF polish!
	if has_skirt_mesh:
		_prepare_planar_dat_surface_cache()
		var p_fv_lift: PackedFloat32Array = PackedFloat32Array(); p_fv_lift.resize(n_pts)
		var p_fv_dir: PackedVector3Array = PackedVector3Array(); p_fv_dir.resize(n_pts)
		for si_p: int in range(0, skirt_barrier.n_pts):
			var sq_p: Vector3 = skirt_barrier.p_pos[si_p]
			var best_ot_p: int = -1
			var best_viol_od2: float = reach_p * reach_p
			var best_pen_fvp: float = 0.0
			var sx_p: int = int(floor(sq_p.x * DAT_TRI_INV_CELL))
			var sy_p: int = int(floor(sq_p.y * DAT_TRI_INV_CELL))
			var sz_p: int = int(floor(sq_p.z * DAT_TRI_INV_CELL))
			for dx_p: int in range(-1, 2):
				for dy_p: int in range(-1, 2):
					for dz_p: int in range(-1, 2):
						var hb_p: int = (((sx_p + dx_p) * 73856093) ^ ((sy_p + dy_p) * 19349663) ^ ((sz_p + dz_p) * 83492791)) & DAT_HASH_MASK
						var oti_p: int = _tri_hash_head[hb_p]
						while oti_p >= 0:
							var obmin_p: Vector3 = _tri_bmin[oti_p]
							var obmax_p: Vector3 = _tri_bmax[oti_p]
							if sq_p.x >= obmin_p.x - reach_p and sq_p.x <= obmax_p.x + reach_p \
								and sq_p.y >= obmin_p.y - reach_p and sq_p.y <= obmax_p.y + reach_p \
								and sq_p.z >= obmin_p.z - reach_p and sq_p.z <= obmax_p.z + reach_p:
								var oa_p: int = tri_a[oti_p]; var ob_p: int = tri_b[oti_p]; var oc_p: int = tri_c[oti_p]
								var ocp_p: Vector3 = _closest_point_on_tri(sq_p, p_pos[oa_p], p_pos[ob_p], p_pos[oc_p])
								var odf_p: Vector3 = ocp_p - sq_p
								var od2_p: float = odf_p.length_squared()
								if od2_p < best_viol_od2:
									var out_np_i: Vector3 = _tri_out_n[oti_p]
									var s_fvp: float = out_np_i.dot(odf_p)
									var tang2_fvp: float = maxf(0.0, od2_p - s_fvp * s_fvp)
									var d_fvp_i: float = skirt_barrier.max_outer_c0w[si_p] + _tri_in_thick[oti_p] + sagitta_pad
									if tang2_fvp < 0.024 * 0.024 and s_fvp > -0.068 and s_fvp < d_fvp_i:
										best_viol_od2 = od2_p
										best_pen_fvp = d_fvp_i - s_fvp
										best_ot_p = oti_p
							oti_p = _tri_hash_next[oti_p]
			if best_ot_p >= 0 and best_pen_fvp > 0.0:
				var oa2_p: int = tri_a[best_ot_p]; var ob2_p: int = tri_b[best_ot_p]; var oc2_p: int = tri_c[best_ot_p]
				var out_np: Vector3 = _tri_out_n[best_ot_p]
				var req_l: float = minf(0.045, best_pen_fvp)
				for ov_p: int in [oa2_p, ob2_p, oc2_p]:
					if p_inv_mass[ov_p] > 0.0 and req_l > p_fv_lift[ov_p]:
						p_fv_lift[ov_p] = req_l
						p_fv_dir[ov_p] = out_np
		for ov_ap: int in range(nu, n_pts):
			if p_fv_lift[ov_ap] > 0.0:
				p_pos[ov_ap] += p_fv_dir[ov_ap] * p_fv_lift[ov_ap]

	# 2. Final per-vertex Capsule + VF polish: guarantees exact outer vertex clearance!
	for pi: int in range(nu, n_pts):
		if p_inv_mass[pi] <= 0.0:
			continue
		var pt: Vector3 = p_pos[pi]
		var v_row_i: int = pi / nu
		var waist_col_scale: float = clampf(float(v_row_i) / 2.2, 0.62, 1.0)
		for ci: int in range(n_cols):
			var is_arm_col: bool = (ci >= 10 and ci < 14)
			if is_cylindrical and ((ci >= 2 and ci <= 4) or is_arm_col):
				continue
			var ca: Vector3 = col_a[ci]
			var cb: Vector3 = col_b[ci]
			var is_ext_col: bool = (ci >= 14)
			var is_mounted_thigh: bool = (is_mounted_cols and (ci == 6 or ci == 7))
			var is_mounted_calf: bool = (is_mounted_cols and (ci == 8 or ci == 9))
			var eff_rad_base: float = col_r[ci] * (lerpf(0.86, 1.0, waist_col_scale) if (is_ext_col and v_row_i <= 2) else 1.0)
			if is_mounted_thigh:
				eff_rad_base += 0.032
			elif is_mounted_calf:
				eff_rad_base += 0.022
			var cr: float = eff_rad_base + (body_margin + 0.026 if ((not is_cylindrical) and is_arm_col) else body_margin) * waist_col_scale
			var ab: Vector3 = cb - ca
			var ab2: float = ab.length_squared()
			var closest: Vector3 = ca + ab * (clampf((pt - ca).dot(ab) / ab2, 0.0, 1.0) if ab2 > 1e-6 else 0.0)
			var delta: Vector3 = pt - closest
			var d2: float = delta.length_squared()
			if d2 < cr * cr:
				var dist: float = sqrt(maxf(d2, 1e-10))
				var nrm: Vector3 = (delta / dist) if dist > 0.0001 else Vector3(0.0, 1.0, 0.0)
				if (not is_cylindrical) and is_arm_col:
					nrm.z = maxf(nrm.z, 0.55)
					nrm.y = maxf(nrm.y, -0.05)
					nrm = nrm.normalized()
				elif is_mounted_thigh and nrm.y > -0.25 and nrm.y < 0.30:
					nrm.y = 0.30
					nrm = nrm.normalized()
				elif ci == 17 and nrm.y > 0.08:
					nrm.y = 0.08
					if absf(nrm.x) < 0.20 and nrm.z < 0.25:
						nrm.z = 0.45
					nrm = nrm.normalized()
				pt = closest + nrm * cr

		if has_skirt_mesh:
			var coat_in_t: float = min_inner_c0w[pi]
			for _vp_pass: int in range(2):
				var best_viol_d2: float = reach_p * reach_p
				var best_pen_p: float = 0.0
				var best_tn_p: Vector3 = Vector3.ZERO
				var qx: int = int(floor(pt.x * DAT_TRI_INV_CELL))
				var qy: int = int(floor(pt.y * DAT_TRI_INV_CELL))
				var qz: int = int(floor(pt.z * DAT_TRI_INV_CELL))
				for dx: int in range(-1, 2):
					for dy: int in range(-1, 2):
						for dz: int in range(-1, 2):
							var hb: int = (((qx + dx) * 73856093) ^ ((qy + dy) * 19349663) ^ ((qz + dz) * 83492791)) & DAT_HASH_MASK
							var ti: int = skirt_barrier._tri_hash_head[hb]
							while ti >= 0:
								var bmin_p: Vector3 = skirt_barrier._tri_bmin[ti]
								var bmax_p: Vector3 = skirt_barrier._tri_bmax[ti]
								if pt.x >= bmin_p.x - reach_p and pt.x <= bmax_p.x + reach_p \
									and pt.y >= bmin_p.y - reach_p and pt.y <= bmax_p.y + reach_p \
									and pt.z >= bmin_p.z - reach_p and pt.z <= bmax_p.z + reach_p:
									var ia: int = skirt_barrier.tri_a[ti]
									var ib: int = skirt_barrier.tri_b[ti]
									var ic: int = skirt_barrier.tri_c[ti]
									var cp: Vector3 = _closest_point_on_tri(pt, skirt_barrier.p_pos[ia], skirt_barrier.p_pos[ib], skirt_barrier.p_pos[ic])
									var df_p: Vector3 = pt - cp
									var dd2: float = df_p.length_squared()
									if dd2 < best_viol_d2:
										var tri_n_i: Vector3 = skirt_barrier._tri_out_n[ti]
										var s_i: float = tri_n_i.dot(df_p)
										var tang2_i: float = maxf(0.0, dd2 - s_i * s_i)
										var d_req_i: float = skirt_barrier._tri_thick[ti] + coat_in_t + sagitta_pad
										if tang2_i < 0.024 * 0.024 and s_i > -0.068 and s_i < d_req_i:
											best_viol_d2 = dd2
											best_pen_p = d_req_i - s_i
											best_tn_p = tri_n_i
								ti = skirt_barrier._tri_hash_next[ti]
				if best_pen_p > 0.0:
					pt += best_tn_p * best_pen_p
				else:
					break
		p_pos[pi] = pt


func warm_start_mounted_drape(
	skel: Skeleton3D,
	col_a: PackedVector3Array,
	col_b: PackedVector3Array,
	col_r: PackedFloat32Array,
	mp: Dictionary,
	waist_y: float,
	skirt_barrier: ContinuumClothLattice = null
) -> void:
	if not is_initialized or skel == null:
		return
	var m_parent: Transform3D = Transform3D.IDENTITY
	if parent_bone_idx >= 0:
		m_parent = skel.get_bone_global_pose(parent_bone_idx) * parent_bind_inv
	if hips_bone_idx >= 0:
		var ho: Vector3 = skel.get_bone_global_pose(hips_bone_idx).origin
		hips_xz = Vector2(ho.x, ho.z)

	# Initialize in an equestrian straddle bell:
	# - If skirt_barrier is already settled (outer longcoat over mounted skirt!), drape directly +3.4 cm outside skirt_barrier's settled surface so 0 coat vertices ever start beneath the skirt!
	# - Otherwise, splay front/sides laterally (+/-X) over thighs & rear (+Z) high over the saddle cantle & croup so fabric settles cleanly downward from outside!
	var cloth_len: float = maxf(0.28, y_top - y_bot)
	var has_settled_skirt: bool = (is_cylindrical and skirt_barrier != null and skirt_barrier.is_initialized and skirt_barrier != self)
	var sk_len_ratio: float = 1.0
	if has_settled_skirt:
		skirt_barrier.sync_gpu_to_cpu_if_needed()
		sk_len_ratio = clampf(cloth_len / maxf(0.24, skirt_barrier.y_top - skirt_barrier.y_bot), 0.35, 1.0)
	for v: int in range(nv):
		var tv: float = float(v) / float(maxi(1, nv - 1))
		for u: int in range(nu):
			var idx: int = v * nu + u
			var wp: Vector3 = m_parent * p_rest[idx]
			if v > 0:
				if has_settled_skirt:
					var u_norm: float = (float(u) + (0.5 if has_open_front_split else 0.0)) / float(nu)
					var sk_uf: float = u_norm * float(skirt_barrier.nu) - (0.5 if skirt_barrier.has_open_front_split else 0.0)
					var sk_u0: int = posmod(int(floor(sk_uf)), skirt_barrier.nu)
					var sk_u1: int = (sk_u0 + 1) % skirt_barrier.nu
					var sk_fu: float = sk_uf - floor(sk_uf)
					if skirt_barrier.has_open_front_split and sk_u0 == skirt_barrier.u_cut_l:
						sk_fu = 0.0 if sk_fu < 0.5 else 1.0
					var sk_vf: float = clampf(tv * sk_len_ratio * float(skirt_barrier.nv - 1), 1.0, float(skirt_barrier.nv - 1) - 0.001)
					var sk_v0: int = int(floor(sk_vf))
					var sk_v1: int = mini(sk_v0 + 1, skirt_barrier.nv - 1)
					var sk_fv: float = sk_vf - float(sk_v0)
					var sp0: Vector3 = skirt_barrier.p_pos[sk_v0 * skirt_barrier.nu + sk_u0].lerp(skirt_barrier.p_pos[sk_v0 * skirt_barrier.nu + sk_u1], sk_fu)
					var sp1: Vector3 = skirt_barrier.p_pos[sk_v1 * skirt_barrier.nu + sk_u0].lerp(skirt_barrier.p_pos[sk_v1 * skirt_barrier.nu + sk_u1], sk_fu)
					var sk_pt: Vector3 = sp0.lerp(sp1, sk_fv)
					var rx_s: float = sk_pt.x - hips_xz.x
					var rz_s: float = sk_pt.z - hips_xz.y
					var out_d: Vector3 = Vector3(rx_s, maxf(0.08, clampf(rz_s, 0.0, 0.60) * 1.45), rz_s * 0.65).normalized()
					wp = sk_pt + out_d * 0.034
				elif is_cylindrical:
					var rel: Vector2 = Vector2(wp.x - hips_xz.x, wp.z - hips_xz.y)
					var rl: float = rel.length()
					var r_dir: Vector2 = (rel / rl) if rl > 0.001 else Vector2(0.0, 1.0)
					var is_front: float = clampf(-r_dir.y, 0.0, 1.0)
					var is_rear: float = clampf(r_dir.y, 0.0, 1.0)
					var lat_sign: float = 1.0 if r_dir.x >= 0.0 else -1.0
					var lat_push: float = (absf(r_dir.x) * 0.42 + is_front * 0.34) * tv * cloth_len * 1.15
					var z_push: float = (-is_front * 0.24 + is_rear * 0.78) * tv * cloth_len
					var y_drop: float = lerpf(0.58, 0.14, is_rear) * tv * cloth_len
					wp.x = hips_xz.x + r_dir.x * rl + lat_sign * lat_push
					wp.z = hips_xz.y + r_dir.y * rl + z_push
					wp.y = p_pos[u].y - y_drop
				else:
					wp.z += tv * cloth_len * 0.94
					wp.y = maxf(p_pos[u].y - tv * cloth_len * 0.28, waist_y - 0.08)
			p_pos[idx] = wp
			p_prev[idx] = wp
			p_vel[idx] = Vector3.ZERO

	# Settle downward under gravity with Planar-DAT. On the GPU where possible: the same 20 steps in GDScript
	# froze the game for 1.4 s. The GPU skips cloth self-collision below 3 substeps and then drapes differently.
	_last_n_cols = col_a.size()
	var prev_dat: bool = use_planar_dat
	var prev_iters: int = solver_iterations
	use_planar_dat = true
	solver_iterations = maxi(5, prev_iters)
	if gpu_active and gpu_solver != null and gpu_solver.is_ready:
		_compute_lattice_frames(p_pos, lat_tu, lat_tv, lat_n)
		gpu_solver.upload_live_state_from_cpu(n_pts, n_tris, is_cylindrical, _last_n_cols > 14, hips_xz, p_pos, p_vel, lat_n, max_outer_c0w, min_inner_c0w, tri_a, tri_b, tri_c)
		var m_inv_ws: Transform3D = m_parent.affine_inverse()
		gpu_solver.upload_frame_to_texture_only(nu, nv, m_inv_ws, m_inv_ws.basis.orthonormalized(), p_pos, lat_tu, lat_tv, lat_n)
		for _ws: int in range(20):
			step_xpbd(
				skel,
				1.0 / 60.0,
				Vector3.ZERO,
				0.0,
				mp,
				col_a,
				col_b,
				col_r,
				PackedFloat32Array(),
				0.0,
				1.0,
				1,
				1,
				waist_y,
				3,
				skirt_barrier
			)
			ContinuumClothGpuSolver.flush_pending_dispatches()
		gpu_solver.zero_velocities_on_gpu()
	else:
		for _ws: int in range(20):
			step_xpbd(
				skel,
				1.0 / 60.0,
				Vector3.ZERO,
				0.0,
				mp,
				col_a,
				col_b,
				col_r,
				PackedFloat32Array(),
				0.0,
				1.0,
				1,
				1,
				waist_y,
				2,
				skirt_barrier
			)
		for pi_z: int in range(n_pts):
			p_vel[pi_z] = Vector3.ZERO
			p_prev[pi_z] = p_pos[pi_z]
	use_planar_dat = prev_dat
	solver_iterations = prev_iters
	mounted_warm_started = true


func compute_contact_diagnostics(
	col_a: PackedVector3Array,
	col_b: PackedVector3Array,
	col_r: PackedFloat32Array,
	skirt_barrier: ContinuumClothLattice = null
) -> Dictionary:
	var body_pen_cnt: int = 0
	var max_body_pen_mm: float = 0.0
	var layer_pen_cnt: int = 0
	var max_layer_pen_mm: float = 0.0
	var self_pen_cnt: int = 0
	var windward_gap_sum_mm: float = 0.0
	var windward_gap_cnt: int = 0

	if not is_initialized:
		return {
			"body_pen_cnt": 0,
			"max_body_pen_mm": 0.0,
			"layer_pen_cnt": 0,
			"max_layer_pen_mm": 0.0,
			"self_pen_cnt": 0,
			"mean_windward_gap_mm": 0.0,
			"step_ms": 0.0,
		}
	sync_gpu_to_cpu_if_needed()
	if skirt_barrier != null and skirt_barrier.is_initialized and skirt_barrier != self:
		skirt_barrier.sync_gpu_to_cpu_if_needed()

	var n_cols: int = col_a.size()
	for pi: int in range(nu, n_pts):
		var pt: Vector3 = p_pos[pi]
		for ci: int in range(n_cols):
			if is_cylindrical and ((ci >= 2 and ci <= 4) or (ci >= 10 and ci < 14)):
				continue
			var ca: Vector3 = col_a[ci]
			var cb: Vector3 = col_b[ci]
			var cr: float = col_r[ci]
			var ab: Vector3 = cb - ca
			var ab2: float = ab.length_squared()
			var cl: Vector3 = ca + ab * (clampf((pt - ca).dot(ab) / ab2, 0.0, 1.0) if ab2 > 1e-6 else 0.0)
			var d: float = pt.distance_to(cl)
			if d < cr - 0.001:
				body_pen_cnt += 1
				max_body_pen_mm = maxf(max_body_pen_mm, (cr - d) * 1000.0)
			if (ci == 6 or ci == 7) and pt.z < hips_xz.y:
				windward_gap_sum_mm += maxf(0.0, (d - cr) * 1000.0)
				windward_gap_cnt += 1

	if skirt_barrier != null and skirt_barrier.is_initialized and skirt_barrier != self:
		skirt_barrier._prepare_planar_dat_surface_cache()
		var waist_seam_y: float = minf(y_top, skirt_barrier.y_top) - 0.055
		for pi2: int in range(nu, n_pts):
			var pt2: Vector3 = p_pos[pi2]
			if pt2.y >= waist_seam_y:
				continue
			var best_signed: float = 999.0
			var best_smooth_s: float = 999.0
			var best_dist: float = 999.0
			var qx2: int = int(floor(pt2.x * DAT_TRI_INV_CELL))
			var qy2: int = int(floor(pt2.y * DAT_TRI_INV_CELL))
			var qz2: int = int(floor(pt2.z * DAT_TRI_INV_CELL))
			for dx_d: int in range(-1, 2):
				for dy_d: int in range(-1, 2):
					for dz_d: int in range(-1, 2):
						var hb_d: int = (((qx2 + dx_d) * 73856093) ^ ((qy2 + dy_d) * 19349663) ^ ((qz2 + dz_d) * 83492791)) & DAT_HASH_MASK
						var ti: int = skirt_barrier._tri_hash_head[hb_d]
						while ti >= 0:
							var bmin_d: Vector3 = skirt_barrier._tri_bmin[ti]
							var bmax_d: Vector3 = skirt_barrier._tri_bmax[ti]
							if pt2.x >= bmin_d.x - 0.075 and pt2.x <= bmax_d.x + 0.075 \
								and pt2.y >= bmin_d.y - 0.075 and pt2.y <= bmax_d.y + 0.075 \
								and pt2.z >= bmin_d.z - 0.075 and pt2.z <= bmax_d.z + 0.075:
								var ia: int = skirt_barrier.tri_a[ti]
								var ib: int = skirt_barrier.tri_b[ti]
								var ic: int = skirt_barrier.tri_c[ti]
								var cp: Vector3 = _closest_point_on_tri(pt2, skirt_barrier.p_pos[ia], skirt_barrier.p_pos[ib], skirt_barrier.p_pos[ic])
								var df_d: Vector3 = pt2 - cp
								var dd2_d: float = df_d.length_squared()
								var s_d: float = skirt_barrier._tri_out_n[ti].dot(df_d)
								var tang2_d: float = maxf(0.0, dd2_d - s_d * s_d)
								if tang2_d < 0.014 * 0.014:
									var dd: float = sqrt(dd2_d)
									if dd < best_dist:
										best_dist = dd
										best_signed = s_d
										var sn_raw: Vector3 = skirt_barrier.lat_n[ia] + skirt_barrier.lat_n[ib] + skirt_barrier.lat_n[ic]
										best_smooth_s = (sn_raw.normalized() if sn_raw.length_squared() > 1e-6 else skirt_barrier._tri_out_n[ti]).dot(df_d)
							ti = skirt_barrier._tri_hash_next[ti]
			if best_dist < 0.070 and best_signed < -0.002 and best_smooth_s < -0.002 and best_signed > -0.065:
				layer_pen_cnt += 1
				max_layer_pen_mm = maxf(max_layer_pen_mm, (-best_signed) * 1000.0)

	var d_self_chk: float = clampf(minf(0.012, _avg_u_rest_edge * 0.50), 0.006, 0.012)
	for i: int in range(mini(n_pts, nu * 2), n_pts):
		var ui: int = i % nu; var vi: int = i / nu
		for j: int in range(i + 1, n_pts):
			var uj: int = j % nu; var vj: int = j / nu
			if not _are_u_cols_non_adjacent(ui, uj) and absi(vi - vj) <= 2:
				continue
			if p_pos[i].distance_to(p_pos[j]) < d_self_chk:
				self_pen_cnt += 1

	return {
		"body_pen_cnt": body_pen_cnt,
		"max_body_pen_mm": max_body_pen_mm,
		"layer_pen_cnt": layer_pen_cnt,
		"max_layer_pen_mm": max_layer_pen_mm,
		"self_pen_cnt": self_pen_cnt,
		"mean_windward_gap_mm": (windward_gap_sum_mm / float(windward_gap_cnt)) if windward_gap_cnt > 0 else 0.0,
		"step_ms": float(last_step_usec) / 1000.0,
	}
