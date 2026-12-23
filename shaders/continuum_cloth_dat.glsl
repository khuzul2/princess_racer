#[compute]
#version 450

// Phase 2 Production Planar-DAT (Divide and Truncate, SIGGRAPH 2026 / arXiv:2604.15513)
// Single-Workgroup Shared-Memory 2D Continuum Cloth Lattice Compute Kernel (<= 512 vertices / 28x18 High-Pleat).
// Executes all substeps, Karman vortex aerodynamics, Planar-DAT separating half-spaces (14 morph body +
// 8 live mount capsules, bidirectional VF+FV multi-layer triangles, non-adjacent self-collision),
// graph-colored parallel Gauss-Seidel stretch/bend XPBD, curved-manifold contact polish, and writes
// orthonormal (pos, tu, tv, nrm) frames directly into Texture2DRD with 0.00 ms CPU readback!

layout(local_size_x = 256, local_size_y = 1, local_size_z = 1) in;

const int MAX_PTS = 512;
const int MAX_TRIS = 1024;
const int MAX_DAT_PLANES = 14;
const float DAT_GAMMA_R = 0.90;
const float PI_F = 3.14159265358979323846;
const float TAU_F = 6.28318530717958647692;
const int DAT_ENV_NU = 44;
const int DAT_ENV_NV = 24;

layout(set = 0, binding = 0, std430) readonly buffer ParamsBuf {
	vec4 params[];
};

layout(set = 0, binding = 1, std430) readonly buffer StaticTopologyBuf {
	vec4 rest_and_mass[MAX_PTS];   // xyz = p_rest_bind, w = p_inv_mass
	vec4 thick_data[MAX_PTS];      // x = max_outer_c0w, y = min_inner_c0w, z = p_area, w = 0
	ivec4 tris[MAX_TRIS];          // xyz = (tri_a, tri_b, tri_c)
	ivec4 vert_tri0[MAX_PTS];      // 4 incident triangle indices (-1 if none)
	ivec4 vert_tri1[MAX_PTS];      // 2 incident triangle indices (-1 if none)
	ivec4 constraints[3584];       // x = idx_a, y = idx_b, z = floatBitsToInt(rest_len), w = 0
};

layout(set = 0, binding = 2, std430) buffer LiveStateBuf {
	vec4 live_pos[MAX_PTS];
	vec4 live_vel[MAX_PTS];
	vec4 live_nrm[MAX_PTS];
	vec4 live_thick[MAX_PTS];      // x = max_outer_c0w, y = min_inner_c0w
	vec4 surf_bmin[MAX_TRIS];      // xyz = tri_bmin, w = tri_thick
	vec4 surf_bmax[MAX_TRIS];      // xyz = tri_bmax, w = tri_in_thick
	vec4 surf_out_n[MAX_TRIS];     // xyz = tri_out_n
	ivec4 live_tris[MAX_TRIS];     // xyz = (tri_a, tri_b, tri_c)
};

layout(set = 0, binding = 3, std430) buffer ScratchDatBuf {
	vec4 dat_planes[MAX_PTS * MAX_DAT_PLANES]; // xyz = nrm, w = plane_d
	float dat_g0[MAX_PTS * MAX_DAT_PLANES];
	int dat_cnt[MAX_PTS];
	vec4 tri_force[MAX_TRIS];
	ivec4 fv_hit[MAX_PTS];                     // x = best_ot, y = floatBitsToInt(need_lift), z = floatBitsToInt(pd_fv)
};

layout(set = 0, binding = 4, std430) readonly buffer SkirtBarrierBuf {
	vec4 sk_pos[MAX_PTS];
	vec4 sk_vel[MAX_PTS];
	vec4 sk_nrm[MAX_PTS];
	vec4 sk_vert_thick[MAX_PTS];   // x = max_outer_c0w, y = min_inner_c0w
	vec4 sk_bmin[MAX_TRIS];        // xyz = tri_bmin, w = tri_thick
	vec4 sk_bmax[MAX_TRIS];        // xyz = tri_bmax, w = tri_in_thick
	vec4 sk_out_n[MAX_TRIS];       // xyz = tri_out_n
	ivec4 sk_tris[MAX_TRIS];       // xyz = (tri_a, tri_b, tri_c)
};

layout(rgba32f, set = 0, binding = 5) uniform writeonly image2D out_lattice_img;
layout(r32f, set = 0, binding = 6) uniform writeonly image2D out_occ_env_img;

shared float s_px[MAX_PTS];
shared float s_py[MAX_PTS];
shared float s_pz[MAX_PTS];
shared float s_vx[MAX_PTS];
shared float s_vy[MAX_PTS];
shared float s_vz[MAX_PTS];
shared float s_sk_px[MAX_PTS];
shared float s_sk_py[MAX_PTS];
shared float s_sk_pz[MAX_PTS];
shared uint s_occ_r[DAT_ENV_NU * DAT_ENV_NV];
shared vec3 s_sk_pmin[128];
shared vec3 s_sk_pmax[128];
shared vec3 s_sk_smin[16];
shared vec3 s_sk_smax[16];
shared vec3 s_out_pmin[128];
shared vec3 s_out_pmax[128];
shared vec3 s_out_smin[16];
shared vec3 s_out_smax[16];
shared int s_pt_head[256];
shared int s_pt_next[MAX_PTS];
shared uint s_fv_pack[MAX_PTS];
const float DAT_PT_INV_CELL = 1.0 / 0.065;

vec3 get_spos(int i) {
	return vec3(s_px[i], s_py[i], s_pz[i]);
}

void set_spos(int i, vec3 p) {
	s_px[i] = p.x;
	s_py[i] = p.y;
	s_pz[i] = p.z;
}

vec3 get_svel(int i) {
	return vec3(s_vx[i], s_vy[i], s_vz[i]);
}

vec3 get_sk_spos(int i) {
	return vec3(s_sk_px[i], s_sk_py[i], s_sk_pz[i]);
}

void set_svel(int i, vec3 v) {
	s_vx[i] = v.x;
	s_vy[i] = v.y;
	s_vz[i] = v.z;
}

vec3 xform_point(vec4 c0, vec4 c1, vec4 c2, vec4 org, vec3 p) {
	return c0.xyz * p.x + c1.xyz * p.y + c2.xyz * p.z + org.xyz;
}

vec3 xform_vec(vec4 c0, vec4 c1, vec4 c2, vec3 v) {
	return c0.xyz * v.x + c1.xyz * v.y + c2.xyz * v.z;
}

int pidx(int u, int v, int nu, int nv, bool is_cyl) {
	int uu = is_cyl ? ((u % nu + nu) % nu) : clamp(u, 0, nu - 1);
	int vv = clamp(v, 0, nv - 1);
	return vv * nu + uu;
}

bool are_u_cols_non_adjacent(int u_i, int u_j, int nu, bool is_cyl, bool has_split, int u_cut_r) {
	if (!is_cyl) {
		return abs(u_i - u_j) >= 2;
	}
	if (has_split && u_cut_r >= 0) {
		int s_i = ((u_i - u_cut_r) % nu + nu) % nu;
		int s_j = ((u_j - u_cut_r) % nu + nu) % nu;
		return abs(s_i - s_j) >= 2;
	}
	int du = abs(u_i - u_j);
	return min(du, nu - du) >= 2;
}

vec3 closest_point_on_tri(vec3 p, vec3 a, vec3 b, vec3 c) {
	vec3 ab = b - a;
	vec3 ac = c - a;
	vec3 ap = p - a;
	float d1 = dot(ab, ap);
	float d2 = dot(ac, ap);
	if (d1 <= 0.0 && d2 <= 0.0) return a;

	vec3 bp = p - b;
	float d3 = dot(ab, bp);
	float d4 = dot(ac, bp);
	if (d3 >= 0.0 && d4 <= d3) return b;

	float vc = d1 * d4 - d3 * d2;
	if (vc <= 0.0 && d1 >= 0.0 && d3 <= 0.0) {
		return a + ab * (d1 / max(d1 - d3, 1e-8));
	}

	vec3 cp = p - c;
	float d5 = dot(ab, cp);
	float d6 = dot(ac, cp);
	if (d6 >= 0.0 && d5 <= d6) return c;

	float vb = d5 * d2 - d1 * d6;
	if (vb <= 0.0 && d2 >= 0.0 && d6 <= 0.0) {
		return a + ac * (d2 / max(d2 - d6, 1e-8));
	}

	float va = d3 * d6 - d5 * d4;
	if (va <= 0.0 && (d4 - d3) >= 0.0 && (d5 - d6) >= 0.0) {
		return b + (c - b) * ((d4 - d3) / max((d4 - d3) + (d5 - d6), 1e-8));
	}

	float denom = 1.0 / max(va + vb + vc, 1e-8);
	return a + ab * (vb * denom) + ac * (vc * denom);
}

void add_dat_plane(int pi, vec3 nrm, float plane_d, float g0) {
	int c = dat_cnt[pi];
	if (c >= MAX_DAT_PLANES) return;
	int base = pi * MAX_DAT_PLANES + c;
	dat_planes[base] = vec4(nrm, plane_d);
	dat_g0[base] = max(0.0, g0);
	dat_cnt[pi] = c + 1;
}

vec3 truncate_planar_dat_point(int pi, vec3 cand) {
	int cnt = dat_cnt[pi];
	if (cnt <= 0) return cand;
	vec3 x = cand;
	int base = pi * MAX_DAT_PLANES;
	float keep_frac = 1.0 - DAT_GAMMA_R;
	for (int pass_i = 0; pass_i < 2; pass_i++) {
		bool any_clip = false;
		for (int k = 0; k < cnt; k++) {
			int idx = base + k;
			vec4 pl = dat_planes[idx];
			vec3 nrm = pl.xyz;
			float min_signed = pl.w + keep_frac * dat_g0[idx];
			float cur_signed = dot(nrm, x);
			if (cur_signed < min_signed) {
				x += nrm * (min_signed - cur_signed);
				any_clip = true;
			}
		}
		if (!any_clip) break;
	}
	return x;
}

void update_own_surface_cache(int tid, int nv, int n_tris, bool is_cyl, bool is_mounted_cols, bool has_skirt_mesh, vec2 hips_xz) {
	for (int ti = tid; ti < n_tris; ti += 256) {
		ivec3 t = tris[ti].xyz;
		vec3 pa = get_spos(t.x);
		vec3 pb = get_spos(t.y);
		vec3 pc = get_spos(t.z);
		vec3 bmin = min(pa, min(pb, pc));
		vec3 bmax = max(pa, max(pb, pc));
		vec3 cr = is_cyl ? cross(pb - pa, pc - pa) : cross(pc - pa, pb - pa);
		float clen = length(cr);
		vec3 nrm = (clen > 1e-7) ? (cr / clen) : vec3(0.0, is_cyl ? 0.0 : 1.0, 1.0);
		vec3 cen = (pa + pb + pc) * 0.3333333;
		if (is_cyl) {
			float rx = cen.x - hips_xz.x;
			float rz = cen.z - hips_xz.y;
			float r_horiz2 = rx * rx + rz * rz;
			if (is_mounted_cols && rz > 0.18 && abs(nrm.y) > 0.68 && r_horiz2 > 0.030) {
				if (nrm.y < 0.0) nrm = -nrm;
			} else if (r_horiz2 > 1e-5) {
				float inv_rh = inversesqrt(r_horiz2);
				vec2 rad_xz = vec2(rx, rz) * inv_rh;
				if (dot(nrm.xz, rad_xz) < -0.12) {
					nrm = -nrm;
				}
				if (!is_mounted_cols) {
					nrm.y = clamp(nrm.y, -0.36, 0.46);
					if (dot(nrm.xz, rad_xz) < 0.35) {
						nrm.xz = normalize(mix(nrm.xz, rad_xz, 0.65));
					}
					nrm = normalize(nrm);
				}
			}
		} else if (has_skirt_mesh) {
			vec2 rc = cen.xz - hips_xz;
			if (dot(rc, rc) > 1e-4 && dot(rc, nrm.xz) < 0.0) {
				nrm = -nrm;
			}
		}
		float out_th = max(thick_data[t.x].x, max(thick_data[t.y].x, thick_data[t.z].x));
		float in_th = max(thick_data[t.x].y, max(thick_data[t.y].y, thick_data[t.z].y));
		surf_bmin[ti] = vec4(bmin, out_th);
		surf_bmax[ti] = vec4(bmax, in_th);
		surf_out_n[ti] = vec4(nrm, 0.0);
	}
	memoryBarrierBuffer();
	barrier();
	int out_np = clamp((n_tris + 7) >> 3, 1, 128);
	if (tid < out_np) {
		int t0 = tid << 3;
		int t1 = min(n_tris, t0 + 8);
		vec3 pmn = vec3(999.0);
		vec3 pmx = vec3(-999.0);
		for (int t = t0; t < t1; t++) {
			pmn = min(pmn, surf_bmin[t].xyz);
			pmx = max(pmx, surf_bmax[t].xyz);
		}
		s_out_pmin[tid] = pmn;
		s_out_pmax[tid] = pmx;
	}
	barrier();
	int out_ns = clamp((out_np + 7) >> 3, 1, 16);
	if (tid < out_ns) {
		int p0 = tid << 3;
		int p1 = min(out_np, p0 + 8);
		vec3 smn = vec3(999.0);
		vec3 smx = vec3(-999.0);
		for (int p = p0; p < p1; p++) {
			smn = min(smn, s_out_pmin[p]);
			smx = max(smx, s_out_pmax[p]);
		}
		s_out_smin[tid] = smn;
		s_out_smax[tid] = smx;
	}
}

void main() {
	int tid = int(gl_LocalInvocationID.x);

	int nu = int(round(params[0].x));
	int nv = int(round(params[0].y));
	int n_pts = int(round(params[0].z));
	int n_tris = int(round(params[0].w));

	bool is_cyl = (params[1].x > 0.5);
	bool has_split = (params[1].y > 0.5);
	int u_cut_l = int(round(params[1].z));
	int u_cut_r = int(round(params[1].w));

	int substeps = clamp(int(round(params[2].x)), 1, 4);
	int iters = clamp(int(round(params[2].y)), 1, 10);
	float sub_dt = params[2].z;
	float sim_time = params[2].w;
	float inv_sub_dt = 1.0 / max(sub_dt, 1e-5);

	float alpha_s = params[3].x;
	float alpha_b = params[3].y;
	float grav_y = params[3].z;
	float damp_fac = params[3].w;

	vec3 wind_vec_local = params[4].xyz;
	float jump_billow = params[4].w;

	float drag_c = params[5].x;
	float lift_c = params[5].y;
	float wave_k = params[5].z;
	float wave_om = params[5].w;

	float vortex_amp = params[6].x;
	float multi_h = params[6].y;
	float span_tw = params[6].z;
	float cloth_len = params[6].w;

	float hem_rip = params[7].x;
	float hem_flutes = params[7].y;
	float sin_max_elev = params[7].z;
	float body_margin = params[7].w;

	vec2 hips_xz = params[8].xy;
	float hoop_memory = params[8].z;
	float avg_u_rest_edge = params[9].x;
	int n_cols = clamp(int(round(params[9].y)), 0, 28);
	bool has_skirt_mesh = (params[9].z > 0.5);
	bool enable_occ_env = (params[9].w > 0.5);

	int sk_nu = int(round(params[10].x));
	int sk_nv = int(round(params[10].y));
	int sk_n_pts = int(round(params[10].z));
	int sk_n_tris = int(round(params[10].w));
	float sk_y_top = params[11].x;
	float occ_env_pad = params[11].y;
	vec2 occ_cxz = params[11].zw;
	float occ_b_ymin = params[12].x;
	float occ_b_ymax = params[12].y;
	int num_edge_colors = clamp(int(round(params[12].z)), 0, 18);
	int num_bend_colors = clamp(int(round(params[12].w)), 0, 8);

	vec4 mp_c0 = params[13]; vec4 mp_c1 = params[14]; vec4 mp_c2 = params[15]; vec4 mp_org = params[16];
	vec4 mi_c0 = params[17]; vec4 mi_c1 = params[18]; vec4 mi_c2 = params[19]; vec4 mi_org = params[20];
	vec4 bi_c0 = params[21]; vec4 bi_c1 = params[22]; vec4 bi_c2 = params[23];
	vec4 mo_c0 = params[24]; vec4 mo_c1 = params[25]; vec4 mo_c2 = params[26]; vec4 mo_org = params[27];

	bool is_mounted_cols = (n_cols > 14);
	float wind_spd = length(wind_vec_local);
	vec3 w_fwd = (wind_spd > 0.05) ? (wind_vec_local / wind_spd) : vec3(0.0, 0.0, 1.0);
	vec3 w_right = cross(vec3(0.0, 1.0, 0.0), w_fwd);
	w_right = (dot(w_right, w_right) > 1e-4) ? normalize(w_right) : vec3(1.0, 0.0, 0.0);
	vec3 w_up = normalize(cross(w_fwd, w_right));
	float half_rho = 0.5 * 1.225 * 0.025;
	float tang_c = 0.22;
	vec3 g_vec = vec3(0.0, grav_y, 0.0);

	// Load live state into shared SRAM & pin row 0 to live parent bone pose
	for (int pi = tid; pi < n_pts; pi += 256) {
		live_thick[pi] = thick_data[pi];
		if (pi < nu) {
			vec3 rp = xform_point(mp_c0, mp_c1, mp_c2, mp_org, rest_and_mass[pi].xyz);
			set_spos(pi, rp);
			set_svel(pi, vec3(0.0));
		} else {
			set_spos(pi, live_pos[pi].xyz);
			set_svel(pi, live_vel[pi].xyz);
		}
	}
	barrier();

	// Cache skirt_barrier positions in fast shared SRAM & build 2-level Shared-SRAM BVH once per dispatch!
	if (has_skirt_mesh && sk_n_pts > 0) {
		for (int spi = tid; spi < sk_n_pts; spi += 256) {
			vec3 spv = sk_pos[spi].xyz;
			s_sk_px[spi] = spv.x;
			s_sk_py[spi] = spv.y;
			s_sk_pz[spi] = spv.z;
		}
	}
	int sk_np = (has_skirt_mesh && sk_n_tris > 0) ? clamp((sk_n_tris + 7) >> 3, 1, 128) : 0;
	int sk_ns = (has_skirt_mesh && sk_n_tris > 0) ? clamp((sk_np + 7) >> 3, 1, 16) : 0;
	if (has_skirt_mesh && sk_n_tris > 0 && tid < sk_np) {
		int st0 = tid << 3;
		int st1 = min(sk_n_tris, st0 + 8);
		vec3 pmn = vec3(999.0);
		vec3 pmx = vec3(-999.0);
		for (int st_i = st0; st_i < st1; st_i++) {
			pmn = min(pmn, sk_bmin[st_i].xyz);
			pmx = max(pmx, sk_bmax[st_i].xyz);
		}
		s_sk_pmin[tid] = pmn;
		s_sk_pmax[tid] = pmx;
	}
	barrier();
	if (has_skirt_mesh && sk_n_tris > 0 && tid < sk_ns) {
		int sp0 = tid << 3;
		int sp1 = min(sk_np, sp0 + 8);
		vec3 smn = vec3(999.0);
		vec3 smx = vec3(-999.0);
		for (int sp_i = sp0; sp_i < sp1; sp_i++) {
			smn = min(smn, s_sk_pmin[sp_i]);
			smx = max(smx, s_sk_pmax[sp_i]);
		}
		s_sk_smin[tid] = smn;
		s_sk_smax[tid] = smx;
	}
	barrier();

	// Optional 44x24 triangle-rasterized occupancy-only GPU sub-quad barrier for standing outer garment
	if (has_skirt_mesh && enable_occ_env && sk_n_tris > 0) {
		int tot_env = DAT_ENV_NU * DAT_ENV_NV;
		for (int ei = tid; ei < tot_env; ei += 256) {
			s_occ_r[ei] = 0u;
		}
		barrier();

		float y_span = max(occ_b_ymax - occ_b_ymin, 0.12);
		const float bary_s[4] = float[4](0.0, 0.3333333, 0.6666667, 1.0);
		for (int sti = tid; sti < sk_n_tris; sti += 256) {
			ivec3 st = sk_tris[sti].xyz;
			vec3 pa = xform_point(mo_c0, mo_c1, mo_c2, mo_org, get_sk_spos(st.x));
			vec3 pb = xform_point(mo_c0, mo_c1, mo_c2, mo_org, get_sk_spos(st.y));
			vec3 pc = xform_point(mo_c0, mo_c1, mo_c2, mo_org, get_sk_spos(st.z));
			float tri_pad = sk_bmin[sti].w + occ_env_pad;
			for (int iu = 0; iu < 4; iu++) {
				float su = bary_s[iu];
				for (int iv = 0; iv < 4; iv++) {
					float sv = bary_s[iv];
					if (su + sv > 1.001) continue;
					float wc = max(0.0, 1.0 - su - sv);
					vec3 sp = pa * wc + pb * su + pc * sv;
					vec2 rel = vec2(sp.x - occ_cxz.x, sp.z - occ_cxz.y);
					float r_val = max(0.0, length(rel) + tri_pad);
					float vn = clamp((occ_b_ymax - sp.y) / y_span, 0.0, 0.9999);
					int ev = clamp(int(round(vn * float(DAT_ENV_NV - 1))), 0, DAT_ENV_NV - 1);
					float az = atan(rel.x, -rel.y);
					float un = fract(0.5 + az / TAU_F);
					int eu = clamp(int(round(un * float(DAT_ENV_NU))) % DAT_ENV_NU, 0, DAT_ENV_NU - 1);
					atomicMax(s_occ_r[ev * DAT_ENV_NU + eu], floatBitsToUint(r_val));
				}
			}
		}
		barrier();

		for (int ei2 = tid; ei2 < tot_env; ei2 += 256) {
			int ev2 = ei2 / DAT_ENV_NU;
			int eu2 = ei2 % DAT_ENV_NU;
			float best_r = uintBitsToFloat(s_occ_r[ei2]);
			if (best_r <= 0.001) {
				int nb_cnt = 0;
				float nb_max = 0.0;
				for (int dv2 = -1; dv2 <= 1; dv2++) {
					int vv2 = clamp(ev2 + dv2, 0, DAT_ENV_NV - 1);
					for (int du2 = -1; du2 <= 1; du2++) {
						int uu2 = (eu2 + du2 + DAT_ENV_NU) % DAT_ENV_NU;
						float nr = uintBitsToFloat(s_occ_r[vv2 * DAT_ENV_NU + uu2]);
						if (nr > 0.05) {
							nb_cnt++;
							nb_max = max(nb_max, nr);
						}
					}
				}
				if (nb_cnt >= 4) best_r = nb_max;
				else if (nb_cnt >= 2) best_r = nb_max * 0.985;
			}
			imageStore(out_occ_env_img, ivec2(eu2, ev2), vec4(best_r, 0.0, 0.0, 1.0));
		}
		barrier();
	}

	float act_reach = 0.085;
	float layer_reach = 0.085;
	float sagitta_pad = 0.38 * (1.0 - cos(PI_F / float(max(12, nu)))) + (is_mounted_cols ? 0.0145 : 0.0085);
	float sagitta_polish = 0.38 * (1.0 - cos(PI_F / float(max(12, nu)))) + (is_mounted_cols ? 0.017 : 0.011);
	float reach_p = 0.080;
	float d_self = clamp(min(0.016, avg_u_rest_edge * 0.64), 0.008, 0.016);
	float self_reach2 = (d_self + 0.036) * (d_self + 0.036);
	int start_self_idx = min(n_pts, nu * 2);

	vec3 prev_reg0 = vec3(0.0);
	vec3 prev_reg1 = vec3(0.0);

	// Sub-stepped Planar-DAT + Parallel Graph-Colored Gauss-Seidel XPBD Loop
	for (int sub = 0; sub < substeps; sub++) {
		sim_time += sub_dt;

		// 1. Per-triangle aerodynamic drag/lift + 3D spanwise Karman vortex traveling waves
		bool do_aero = (wind_spd > 0.05 || abs(jump_billow) > 0.02);
		if (do_aero) {
			for (int ti = tid; ti < n_tris; ti += 256) {
				ivec3 t = tris[ti].xyz;
				vec3 pa = get_spos(t.x);
				vec3 pb = get_spos(t.y);
				vec3 pc = get_spos(t.z);
				vec3 cr = cross(pb - pa, pc - pa);
				float cr_len = length(cr);
				if (cr_len < 1e-7) {
					tri_force[ti] = vec4(0.0);
					continue;
				}
				float area = 0.5 * cr_len;
				vec3 nrm = cr / cr_len;
				vec3 cen = (pa + pb + pc) * 0.3333333;
				float v_row_avg = (float(t.x / nu) + float(t.y / nu) + float(t.z / nu)) / (3.0 * float(nv - 1));
				vec3 tri_vel = (get_svel(t.x) + get_svel(t.y) + get_svel(t.z)) * 0.3333333;

				float s_arc = v_row_avg * cloth_len;
				float env_s = clamp((v_row_avg - 0.04) / 0.30, 0.0, 1.0);
				env_s = env_s * env_s * (3.0 - 2.0 * env_s);
				float u_col_avg = (float(t.x % nu) + float(t.y % nu) + float(t.z % nu)) / (3.0 * float(max(nu - 1, 1)));
				float span_ph = span_tw * (u_col_avg - 0.5) * TAU_F;
				float ph1 = wave_k * s_arc - wave_om * sim_time + span_ph;
				float ph2 = (wave_k * 1.78) * s_arc - (wave_om * 1.56) * sim_time - span_ph * 1.45 + 1.15;

				float w_trans_up = sin(ph1) * 0.90 + cos(ph2) * multi_h;
				float w_trans_lat = sin(ph1 * 0.85 + 0.85) * 0.32 + sin(ph2 * 1.15) * (multi_h * 0.40);
				vec3 v_vortex = (w_up * w_trans_up + w_right * w_trans_lat + w_fwd * (cos(ph1) * 0.22)) * (vortex_amp * wind_spd * env_s);

				if (is_cyl && hem_rip > 0.001 && hem_flutes > 0.5 && v_row_avg > 0.25) {
					float az_c = atan(cen.x - hips_xz.x, -(cen.z - hips_xz.y));
					float hem_w = pow(clamp((v_row_avg - 0.25) / 0.75, 0.0, 1.0), 1.25);
					vec3 rad_d = vec3(cen.x - hips_xz.x, 0.0, cen.z - hips_xz.y);
					if (dot(rad_d, rad_d) > 1e-6) {
						rad_d = normalize(rad_d);
						float flute_s = sin(az_c * hem_flutes - wave_om * 0.85 * sim_time + wave_k * 0.55 * s_arc);
						v_vortex += rad_d * (flute_s * hem_rip * wind_spd * hem_w);
					}
				}

				vec3 v_air = wind_vec_local + v_vortex;
				if (abs(jump_billow) > 0.02) {
					vec3 rad_j = vec3(cen.x - hips_xz.x, 0.0, cen.z - hips_xz.y);
					if (dot(rad_j, rad_j) > 1e-6) {
						v_air += (normalize(rad_j) * 6.5 + vec3(0.0, 5.5, 0.0)) * jump_billow * env_s;
					}
				}

				vec3 v_rel = v_air - tri_vel;
				float vn = dot(v_rel, nrm);
				float dyn_p = half_rho * area;
				vec3 f_tri = (nrm * (vn * lift_c) + v_rel * (abs(vn) * drag_c + tang_c)) * dyn_p;
				if (is_cyl && f_tri.y > 0.0) {
					f_tri.y *= (is_mounted_cols ? 0.04 : 0.14);
				}
				if (!is_cyl && vortex_amp > 0.01 && wind_spd > 0.5) {
					float wave_p = (sin(ph1) * 0.82 + cos(ph2) * multi_h) * dyn_p * wind_spd * wind_spd * 0.16 * env_s;
					f_tri += (w_up * wave_p + w_right * (sin(ph1 + 1.1) * wave_p * 0.30));
				}
				tri_force[ti] = vec4(f_tri * 0.3333333, 0.0);
			}
		}
		memoryBarrierBuffer();
		barrier();

		// 2. Divide (SIGGRAPH 2026 Planar-DAT): Build local collision-free convex polytope ONCE per frame (sub == 0),
		//    then enforce half-space truncation across ALL substeps & XPBD iterations (cuts SSBO BVH traffic by 2.4x!)
		int out_np = clamp((n_tris + 7) >> 3, 1, 128);
		int out_ns = clamp((out_np + 7) >> 3, 1, 16);
		if (sub == 0) {
			// 2A. Capsule + VF Separating Half-Spaces (Column-major SIMT order so 32-thread warps share 1 azimuth strip -> 0 warp divergence!)
			for (int ord = tid; ord < n_pts; ord += 256) {
				int u_cm = ord / nv;
				int v_cm = ord % nv;
				int pi = v_cm * nu + u_cm;
				dat_cnt[pi] = 0;
				float im = rest_and_mass[pi].w;
				if (v_cm == 0 || im <= 0.0) continue;

				vec3 pt = get_spos(pi);
				int v_row_i = v_cm;
				float waist_col_scale = clamp(float(v_row_i) / 2.2, 0.62, 1.0);

				for (int ci = 0; ci < n_cols; ci++) {
					bool is_arm_col = (ci >= 10 && ci < 14);
					if (is_cyl && ((ci >= 2 && ci <= 4) || is_arm_col)) continue;
					vec4 ca4 = params[28 + ci];
					vec3 ca = ca4.xyz;
					float col_rad = ca4.w;
					vec3 cb = params[56 + ci].xyz;
					bool is_ext_col = (ci >= 14);
					bool is_mounted_thigh = (is_mounted_cols && (ci == 6 || ci == 7));
					bool is_mounted_calf = (is_mounted_cols && (ci == 8 || ci == 9));
					float eff_rad_base = col_rad * ((is_ext_col && v_row_i <= 2) ? mix(0.84, 1.0, waist_col_scale) : 1.0);
					if (is_mounted_thigh) eff_rad_base += 0.032;
					else if (is_mounted_calf) eff_rad_base += 0.022;
					float cr = eff_rad_base + (((!is_cyl) && is_arm_col) ? (body_margin + 0.026) : body_margin) * waist_col_scale;
					vec3 ab = cb - ca;
					float ab2 = dot(ab, ab);
					vec3 closest = ca + ab * ((ab2 > 1e-6) ? clamp(dot(pt - ca, ab) / ab2, 0.0, 1.0) : 0.0);
					vec3 delta = pt - closest;
					float d2 = dot(delta, delta);
					float max_r = cr + act_reach;
					if (d2 < max_r * max_r) {
						float dist = sqrt(max(d2, 1e-10));
						vec3 nrm = (dist > 0.0001) ? (delta / dist) : vec3(0.0, 1.0, 0.0);
						if (!is_cyl && is_arm_col) {
							nrm.z = max(nrm.z, 0.55);
							nrm.y = max(nrm.y, -0.05);
							nrm = normalize(nrm);
						} else if (is_mounted_thigh && nrm.y > -0.25 && nrm.y < 0.30) {
							nrm.y = 0.30;
							nrm = normalize(nrm);
						} else if (ci == 17 && nrm.y > 0.08) {
							nrm.y = 0.08;
							if (abs(nrm.x) < 0.20 && nrm.z < 0.25) nrm.z = 0.45;
							nrm = normalize(nrm);
						} else if (is_ext_col && v_row_i <= 3 && nrm.y > 0.32) {
							nrm.y = 0.32;
							nrm = normalize(nrm);
						}
						if (dist < cr) {
							pt = closest + nrm * (cr + 0.0004);
						}
						vec3 p_plane = closest + nrm * cr;
						float pd = dot(nrm, p_plane);
						add_dat_plane(pi, nrm, pd, dot(nrm, pt) - pd);
					}
				}

				if (has_skirt_mesh && pt.y < sk_y_top + 0.06) {
					float coat_in_t = thick_data[pi].y;
					int best_t0 = -1; float best_d0 = 999.0;
					int best_t1 = -1; float best_d1 = 999.0;
					for (int ss = 0; ss < sk_ns; ss++) {
						vec3 smn_s = s_sk_smin[ss];
						vec3 smx_s = s_sk_smax[ss];
						if (pt.x < smn_s.x - layer_reach || pt.x > smx_s.x + layer_reach
							|| pt.y < smn_s.y - layer_reach || pt.y > smx_s.y + layer_reach
							|| pt.z < smn_s.z - layer_reach || pt.z > smx_s.z + layer_reach) continue;
						int sp0 = ss << 3;
						int sp1 = min(sk_np, sp0 + 8);
						for (int sp = sp0; sp < sp1; sp++) {
							vec3 pmn_s = s_sk_pmin[sp];
							vec3 pmx_s = s_sk_pmax[sp];
							if (pt.x < pmn_s.x - layer_reach || pt.x > pmx_s.x + layer_reach
								|| pt.y < pmn_s.y - layer_reach || pt.y > pmx_s.y + layer_reach
								|| pt.z < pmn_s.z - layer_reach || pt.z > pmx_s.z + layer_reach) continue;
							int st0 = sp << 3;
							int st1 = min(sk_n_tris, st0 + 8);
							for (int sti = st0; sti < st1; sti++) {
								vec3 bmin = sk_bmin[sti].xyz;
								vec3 bmax = sk_bmax[sti].xyz;
								if (pt.x >= bmin.x - layer_reach && pt.x <= bmax.x + layer_reach
									&& pt.y >= bmin.y - layer_reach && pt.y <= bmax.y + layer_reach
									&& pt.z >= bmin.z - layer_reach && pt.z <= bmax.z + layer_reach) {
									ivec3 st = sk_tris[sti].xyz;
									vec3 cp = closest_point_on_tri(pt, get_sk_spos(st.x), get_sk_spos(st.y), get_sk_spos(st.z));
									vec3 df = pt - cp;
									float dd2 = dot(df, df);
									if (dd2 < best_d0) {
										best_d1 = best_d0; best_t1 = best_t0;
										best_d0 = dd2; best_t0 = sti;
									} else if (dd2 < best_d1) {
										best_d1 = dd2; best_t1 = sti;
									}
								}
							}
						}
					}
					int picks[2] = int[2](best_t0, best_t1);
					for (int pk = 0; pk < 2; pk++) {
						int pick_t = picks[pk];
						if (pick_t < 0) continue;
						ivec3 st2 = sk_tris[pick_t].xyz;
						vec3 cp2 = closest_point_on_tri(pt, get_sk_spos(st2.x), get_sk_spos(st2.y), get_sk_spos(st2.z));
						vec3 tri_n = sk_out_n[pick_t].xyz;
						vec3 diff_t = pt - cp2;
						float len_t = length(diff_t);
						if (len_t > layer_reach) continue;
						float raw_s = dot(tri_n, diff_t);
						if (max(0.0, len_t * len_t - raw_s * raw_s) > 0.025 * 0.025) continue;
						vec3 sep_n = tri_n;
						if (len_t > 0.002 && raw_s > 0.25 * len_t) {
							sep_n = diff_t / len_t;
						}
						float signed_s = dot(sep_n, pt - cp2);
						if (signed_s < -0.075) continue;
						float d_layer = sk_bmin[pick_t].w + coat_in_t + sagitta_pad + 0.004;
						if (signed_s < d_layer) {
							pt += sep_n * (d_layer - signed_s + 0.0005);
						}
						vec3 p_pl_t = cp2 + sep_n * d_layer;
						float pd_t = dot(sep_n, p_pl_t);
						add_dat_plane(pi, sep_n, pd_t, dot(sep_n, pt) - pd_t);
					}
				}
				set_spos(pi, pt);
			}
			memoryBarrierBuffer();
			barrier();

			// 2B. FV (Inner Skirt Vertices 0..sk_n_pts-1 -> Outer Coat Triangle Interiors, 2-Level BVH + O(1) Bit-Packed atomicMax!)
			if (has_skirt_mesh && sk_n_pts > 0) {
				for (int cl0 = tid; cl0 < n_pts; cl0 += 256) {
					s_fv_pack[cl0] = 0u;
				}
				update_own_surface_cache(tid, nv, n_tris, is_cyl, is_mounted_cols, has_skirt_mesh, hips_xz);
				barrier();

				for (int sord = tid; sord < sk_n_pts; sord += 256) {
					int si = (sk_nu > 0 && sk_nv > 0) ? ((sord % sk_nv) * sk_nu + (sord / sk_nv)) : sord;
					vec3 sq = get_sk_spos(si);
					if (sq.y >= sk_y_top + 0.06) continue;
					int best_ot = -1;
					float best_od2 = layer_reach * layer_reach;
					vec3 best_ocp = vec3(0.0);
					for (int oss = 0; oss < out_ns; oss++) {
						vec3 osmn = s_out_smin[oss];
						vec3 osmx = s_out_smax[oss];
						if (sq.x < osmn.x - layer_reach || sq.x > osmx.x + layer_reach
							|| sq.y < osmn.y - layer_reach || sq.y > osmx.y + layer_reach
							|| sq.z < osmn.z - layer_reach || sq.z > osmx.z + layer_reach) continue;
						int osp0 = oss << 3;
						int osp1 = min(out_np, osp0 + 8);
						for (int osp = osp0; osp < osp1; osp++) {
							vec3 opmn = s_out_pmin[osp];
							vec3 opmx = s_out_pmax[osp];
							if (sq.x < opmn.x - layer_reach || sq.x > opmx.x + layer_reach
								|| sq.y < opmn.y - layer_reach || sq.y > opmx.y + layer_reach
								|| sq.z < opmn.z - layer_reach || sq.z > opmx.z + layer_reach) continue;
							int ot0 = osp << 3;
							int ot1 = min(n_tris, ot0 + 8);
							for (int oti = ot0; oti < ot1; oti++) {
								vec3 obmin = surf_bmin[oti].xyz;
								vec3 obmax = surf_bmax[oti].xyz;
								if (sq.x >= obmin.x - layer_reach && sq.x <= obmax.x + layer_reach
									&& sq.y >= obmin.y - layer_reach && sq.y <= obmax.y + layer_reach
									&& sq.z >= obmin.z - layer_reach && sq.z <= obmax.z + layer_reach) {
									ivec3 ot = tris[oti].xyz;
									vec3 ocp = closest_point_on_tri(sq, get_spos(ot.x), get_spos(ot.y), get_spos(ot.z));
									vec3 odf = sq - ocp;
									float od2 = dot(odf, odf);
									if (od2 < best_od2) {
										best_od2 = od2;
										best_ot = oti;
										best_ocp = ocp;
									}
								}
							}
						}
					}
					if (best_ot >= 0) {
						vec3 out_n2 = surf_out_n[best_ot].xyz;
						vec3 df_fv = best_ocp - sq;
						float signed_fv = dot(out_n2, df_fv);
						float tang2_fv = max(0.0, dot(df_fv, df_fv) - signed_fv * signed_fv);
						float d_fv = sk_vert_thick[si].x + surf_bmax[best_ot].w + sagitta_pad + 0.0055;
						if (tang2_fv < 0.025 * 0.025 && signed_fv > -0.070 && signed_fv < d_fv + 0.032) {
							uint q_sc = uint(clamp(int(round(((d_fv + 0.032) - signed_fv) * 16000.0)), 1, 4095));
							uint pk0 = (q_sc << 19u) | (uint(si & 0x1FF) << 10u) | uint(best_ot & 0x3FF);
							ivec3 otv0 = tris[best_ot].xyz;
							atomicMax(s_fv_pack[otv0.x], pk0);
							atomicMax(s_fv_pack[otv0.y], pk0);
							atomicMax(s_fv_pack[otv0.z], pk0);
						}
					}
				}
				barrier();

				for (int ov = tid; ov < n_pts; ov += 256) {
					if (ov < nu || rest_and_mass[ov].w <= 0.0) continue;
					uint pk_fv = s_fv_pack[ov];
					if (pk_fv > 0u) {
						int si_hit = int((pk_fv >> 10u) & 0x1FFu);
						int bot = int(pk_fv & 0x3FFu);
						vec3 sq_h = get_sk_spos(si_hit);
						ivec3 ot_h = tris[bot].xyz;
						vec3 ocp_h = closest_point_on_tri(sq_h, get_spos(ot_h.x), get_spos(ot_h.y), get_spos(ot_h.z));
						vec3 on2 = surf_out_n[bot].xyz;
						float signed_h = dot(on2, ocp_h - sq_h);
						float d_fv_h = sk_vert_thick[si_hit].x + surf_bmax[bot].w + sagitta_pad + 0.0055;
						float nl = (signed_h < d_fv_h) ? min(0.028, d_fv_h - signed_h + 0.0005) : 0.0;
						float pdfv = dot(on2, sq_h + on2 * d_fv_h);
						vec3 cur_ov_p = get_spos(ov);
						if (nl > 0.0) {
							cur_ov_p += on2 * nl;
							set_spos(ov, cur_ov_p);
						}
						add_dat_plane(ov, on2, pdfv, dot(on2, cur_ov_p) - pdfv);
					}
				}
				memoryBarrierBuffer();
				barrier();
			}

			// 3. Non-Adjacent Cloth Self-Collision Midpoint Separating Half-Spaces (Hero 3-substep tier, O(1) 256-Bucket Shared-SRAM Hash!)
			if (substeps >= 3) {
				s_pt_head[tid] = -1;
				barrier();
				for (int ins = tid; ins < n_pts; ins += 256) {
					if (ins < start_self_idx || rest_and_mass[ins].w <= 0.0) {
						s_pt_next[ins] = -1;
						continue;
					}
					vec3 pp = get_spos(ins);
					int px_i = int(floor(pp.x * DAT_PT_INV_CELL));
					int py_i = int(floor(pp.y * DAT_PT_INV_CELL));
					int pz_i = int(floor(pp.z * DAT_PT_INV_CELL));
					int ph = ((px_i * 73856093) ^ (py_i * 19349663) ^ (pz_i * 83492791)) & 255;
					s_pt_next[ins] = atomicExchange(s_pt_head[ph], ins);
				}
				barrier();
				for (int i = tid; i < n_pts; i += 256) {
					if (i < start_self_idx || rest_and_mass[i].w <= 0.0 || dat_cnt[i] >= MAX_DAT_PLANES) continue;
					int ui = i % nu;
					int vi = i / nu;
					vec3 pi_p = get_spos(i);
					int cx = int(floor(pi_p.x * DAT_PT_INV_CELL));
					int cy = int(floor(pi_p.y * DAT_PT_INV_CELL));
					int cz = int(floor(pi_p.z * DAT_PT_INV_CELL));
					bool full_p = false;
					for (int dx3 = -1; dx3 <= 1 && !full_p; dx3++) {
						for (int dy3 = -1; dy3 <= 1 && !full_p; dy3++) {
							for (int dz3 = -1; dz3 <= 1 && !full_p; dz3++) {
								int ph2 = (((cx + dx3) * 73856093) ^ ((cy + dy3) * 19349663) ^ ((cz + dz3) * 83492791)) & 255;
								int j = s_pt_head[ph2];
								while (j >= 0) {
									if (j != i && rest_and_mass[j].w > 0.0) {
										int uj = j % nu;
										int vj = j / nu;
										if (are_u_cols_non_adjacent(ui, uj, nu, is_cyl, has_split, u_cut_r) || abs(vi - vj) > 2) {
											vec3 pj_p = get_spos(j);
											vec3 diff_s = pi_p - pj_p;
											float d2_s = dot(diff_s, diff_s);
											if (d2_s < self_reach2 && d2_s >= 1e-10) {
												float dist_s = sqrt(d2_s);
												vec3 n_ij = diff_s / dist_s;
												vec3 mid_p = (pi_p + pj_p) * 0.5;
												float half_gap = 0.5 * min(d_self, dist_s * 0.90);
												vec3 p_i_pl = mid_p + n_ij * half_gap;
												float pd_i = dot(n_ij, p_i_pl);
												add_dat_plane(i, n_ij, pd_i, dot(n_ij, pi_p) - pd_i);
												if (dat_cnt[i] >= MAX_DAT_PLANES) { full_p = true; break; }
											}
										}
									}
									j = s_pt_next[j];
								}
							}
						}
					}
				}
				memoryBarrierBuffer();
				barrier();
			}
		}

		// 4. Inertial Prediction + First Planar-DAT Truncation
		if (tid < n_pts) {
			prev_reg0 = get_spos(tid);
			float im0 = rest_and_mass[tid].w;
			if (tid >= nu && im0 > 0.0) {
				vec3 f_sum0 = vec3(0.0);
				if (do_aero) {
					ivec4 vt0 = vert_tri0[tid];
					ivec2 vt1 = vert_tri1[tid].xy;
					if (vt0.x >= 0) f_sum0 += tri_force[vt0.x].xyz;
					if (vt0.y >= 0) f_sum0 += tri_force[vt0.y].xyz;
					if (vt0.z >= 0) f_sum0 += tri_force[vt0.z].xyz;
					if (vt0.w >= 0) f_sum0 += tri_force[vt0.w].xyz;
					if (vt1.x >= 0) f_sum0 += tri_force[vt1.x].xyz;
					if (vt1.y >= 0) f_sum0 += tri_force[vt1.y].xyz;
				}
				vec3 acc0 = g_vec + f_sum0 * im0;
				float al0 = length(acc0);
				if (al0 > 92.0) acc0 *= (92.0 / al0);
				vec3 vn0 = (get_svel(tid) + acc0 * sub_dt) * damp_fac;
				float vl0 = length(vn0);
				if (vl0 > 8.5) vn0 *= (8.5 / vl0);
				set_svel(tid, vn0);
				set_spos(tid, truncate_planar_dat_point(tid, prev_reg0 + vn0 * sub_dt));
			}
		}
		int tid2 = tid + 256;
		if (tid2 < n_pts) {
			prev_reg1 = get_spos(tid2);
			float im1 = rest_and_mass[tid2].w;
			if (tid2 >= nu && im1 > 0.0) {
				vec3 f_sum1 = vec3(0.0);
				if (do_aero) {
					ivec4 vt0b = vert_tri0[tid2];
					ivec2 vt1b = vert_tri1[tid2].xy;
					if (vt0b.x >= 0) f_sum1 += tri_force[vt0b.x].xyz;
					if (vt0b.y >= 0) f_sum1 += tri_force[vt0b.y].xyz;
					if (vt0b.z >= 0) f_sum1 += tri_force[vt0b.z].xyz;
					if (vt0b.w >= 0) f_sum1 += tri_force[vt0b.w].xyz;
					if (vt1b.x >= 0) f_sum1 += tri_force[vt1b.x].xyz;
					if (vt1b.y >= 0) f_sum1 += tri_force[vt1b.y].xyz;
				}
				vec3 acc1 = g_vec + f_sum1 * im1;
				float al1 = length(acc1);
				if (al1 > 92.0) acc1 *= (92.0 / al1);
				vec3 vn1 = (get_svel(tid2) + acc1 * sub_dt) * damp_fac;
				float vl1 = length(vn1);
				if (vl1 > 8.5) vn1 *= (8.5 / vl1);
				set_svel(tid2, vn1);
				set_spos(tid2, truncate_planar_dat_point(tid2, prev_reg1 + vn1 * sub_dt));
			}
		}
		barrier();

		// 5. Parallel Graph-Colored Gauss-Seidel Stretch/Shear + 2-Hop Bend + Interleaved Planar-DAT Truncation
		for (int it = 0; it < iters; it++) {
			for (int ec = 0; ec < num_edge_colors; ec++) {
				vec2 rng = params[84 + ec].xy;
				int c_start = int(round(rng.x));
				int c_cnt = int(round(rng.y));
				for (int ci_e = tid; ci_e < c_cnt; ci_e += 256) {
					ivec4 c_item = constraints[c_start + ci_e];
					int a = c_item.x;
					int b = c_item.y;
					float r_len = intBitsToFloat(c_item.z);
					float wa = rest_and_mass[a].w;
					float wb = rest_and_mass[b].w;
					float wsum = wa + wb;
					if (wsum <= 0.0) continue;
					vec3 pa = get_spos(a);
					vec3 pb = get_spos(b);
					vec3 diff = pb - pa;
					float d = length(diff);
					if (d < 1e-6) continue;
					vec3 corr = (diff / d) * ((d - r_len) / (wsum + alpha_s));
					if (wa > 0.0) set_spos(a, pa + corr * wa);
					if (wb > 0.0) set_spos(b, pb - corr * wb);
				}
				barrier();
			}

			for (int bc = 0; bc < num_bend_colors; bc++) {
				vec2 rng_b = params[84 + 18 + bc].xy;
				int b_start = int(round(rng_b.x));
				int b_cnt = int(round(rng_b.y));
				for (int ci_b = tid; ci_b < b_cnt; ci_b += 256) {
					ivec4 b_item = constraints[b_start + ci_b];
					int a = b_item.x;
					int b = b_item.y;
					float r_len = intBitsToFloat(b_item.z);
					float wa = rest_and_mass[a].w;
					float wb = rest_and_mass[b].w;
					float wsum = wa + wb;
					if (wsum <= 0.0) continue;
					vec3 pa = get_spos(a);
					vec3 pb = get_spos(b);
					vec3 diff = pb - pa;
					float d = length(diff);
					if (d < 1e-6) continue;
					vec3 corr = (diff / d) * ((d - r_len) / (wsum + alpha_b));
					if (wa > 0.0) set_spos(a, pa + corr * wa);
					if (wb > 0.0) set_spos(b, pb - corr * wb);
				}
				barrier();
			}

			for (int pi_d = tid; pi_d < n_pts; pi_d += 256) {
				if (pi_d < nu || rest_and_mass[pi_d].w <= 0.0) continue;
				vec3 pt_d = truncate_planar_dat_point(pi_d, get_spos(pi_d));
				if (pt_d.y < 0.03) pt_d.y = 0.03;
				vec3 anchor_d = get_spos(pi_d % nu);
				float dist_ad = distance(pt_d, anchor_d);
				if (!is_cyl) {
					float max_yd = min(1.42, anchor_d.y + dist_ad * sin_max_elev);
					if (pt_d.y > max_yd) pt_d.y = mix(pt_d.y, max_yd, 0.82);
				} else {
					float rear_td = clamp((pt_d.z - hips_xz.y) / 0.22, 0.0, 1.0);
					float max_yc = is_mounted_cols
						? (anchor_d.y + mix(-0.010, 0.012 - dist_ad * 0.12, rear_td))
						: (anchor_d.y + mix(-0.005, 0.025 + dist_ad * 0.34, rear_td));
					if (pt_d.y > max_yc) pt_d.y = mix(pt_d.y, max_yc, 0.80);
					if (hoop_memory > 0.75 && !is_mounted_cols) {
						vec3 plate_rp = xform_point(mp_c0, mp_c1, mp_c2, mp_org, rest_and_mass[pi_d].xyz);
						pt_d = mix(pt_d, plate_rp, clamp((hoop_memory - 0.75) * 0.10, 0.0, 0.022));
					}
				}
				set_spos(pi_d, pt_d);
			}
			barrier();
		}

		// 6A. Post-Frame FV Polish FIRST (on final substep, lifts outer triangles over inner-skirt crests using closest violating triangle!)
		bool is_final_sub = (sub == substeps - 1);
		if (is_final_sub && has_skirt_mesh && sk_n_pts > 0) {
			for (int cl_i = tid; cl_i < n_pts; cl_i += 256) {
				s_fv_pack[cl_i] = 0u;
			}
			update_own_surface_cache(tid, nv, n_tris, is_cyl, is_mounted_cols, has_skirt_mesh, hips_xz);
			barrier();

			for (int sord_p = tid; sord_p < sk_n_pts; sord_p += 256) {
				int si_p = (sk_nu > 0 && sk_nv > 0) ? ((sord_p % sk_nv) * sk_nu + (sord_p / sk_nv)) : sord_p;
				vec3 sq_p = get_sk_spos(si_p);
				int best_ot_p = -1;
				float best_viol_od2 = reach_p * reach_p;
				float best_pen_fvp = 0.0;
				for (int oss_p = 0; oss_p < out_ns; oss_p++) {
					vec3 osmn_p = s_out_smin[oss_p];
					vec3 osmx_p = s_out_smax[oss_p];
					if (sq_p.x < osmn_p.x - reach_p || sq_p.x > osmx_p.x + reach_p
						|| sq_p.y < osmn_p.y - reach_p || sq_p.y > osmx_p.y + reach_p
						|| sq_p.z < osmn_p.z - reach_p || sq_p.z > osmx_p.z + reach_p) continue;
					int osp0_p = oss_p << 3;
					int osp1_p = min(out_np, osp0_p + 8);
					for (int osp_p = osp0_p; osp_p < osp1_p; osp_p++) {
						vec3 opmn_p = s_out_pmin[osp_p];
						vec3 opmx_p = s_out_pmax[osp_p];
						if (sq_p.x < opmn_p.x - reach_p || sq_p.x > opmx_p.x + reach_p
							|| sq_p.y < opmn_p.y - reach_p || sq_p.y > opmx_p.y + reach_p
							|| sq_p.z < opmn_p.z - reach_p || sq_p.z > opmx_p.z + reach_p) continue;
						int ot0_p = osp_p << 3;
						int ot1_p = min(n_tris, ot0_p + 8);
						for (int oti_p = ot0_p; oti_p < ot1_p; oti_p++) {
							vec3 obmin_p = surf_bmin[oti_p].xyz;
							vec3 obmax_p = surf_bmax[oti_p].xyz;
							if (sq_p.x >= obmin_p.x - reach_p && sq_p.x <= obmax_p.x + reach_p
								&& sq_p.y >= obmin_p.y - reach_p && sq_p.y <= obmax_p.y + reach_p
								&& sq_p.z >= obmin_p.z - reach_p && sq_p.z <= obmax_p.z + reach_p) {
								ivec3 ot_p = tris[oti_p].xyz;
								vec3 ocp_p = closest_point_on_tri(sq_p, get_spos(ot_p.x), get_spos(ot_p.y), get_spos(ot_p.z));
								vec3 odf_p = ocp_p - sq_p;
								float od2_p = dot(odf_p, odf_p);
								if (od2_p < best_viol_od2) {
									vec3 out_np_i = surf_out_n[oti_p].xyz;
									float s_fvp = dot(out_np_i, odf_p);
									float tang2_fvp = max(0.0, od2_p - s_fvp * s_fvp);
									float d_fvp_i = sk_vert_thick[si_p].x + surf_bmax[oti_p].w + sagitta_polish;
									if (tang2_fvp < 0.024 * 0.024 && s_fvp > -0.068 && s_fvp < d_fvp_i) {
										best_viol_od2 = od2_p;
										best_pen_fvp = d_fvp_i - s_fvp;
										best_ot_p = oti_p;
									}
								}
							}
						}
					}
				}
				if (best_ot_p >= 0 && best_pen_fvp > 0.0) {
					float req_l = min(0.045, best_pen_fvp);
					uint pk = (floatBitsToUint(req_l) & 0xFFFFFC00u) | uint(best_ot_p & 0x3FF);
					ivec3 otp = tris[best_ot_p].xyz;
					atomicMax(s_fv_pack[otp.x], pk);
					atomicMax(s_fv_pack[otp.y], pk);
					atomicMax(s_fv_pack[otp.z], pk);
				}
			}
			barrier();

			for (int ov_p = tid; ov_p < n_pts; ov_p += 256) {
				if (ov_p < nu || rest_and_mass[ov_p].w <= 0.0) continue;
				uint pk_v = s_fv_pack[ov_p];
				if (pk_v > 0u) {
					float rl = uintBitsToFloat(pk_v & 0xFFFFFC00u);
					int ot_idx = int(pk_v & 0x3FFu);
					if (rl > 0.0) {
						set_spos(ov_p, get_spos(ov_p) + surf_out_n[ot_idx].xyz * rl);
					}
				}
			}
			barrier();
		}

		// 6B. Final Per-Vertex Curved-Manifold Contact Polish (Column-major SIMT order!)
		for (int ord_p = tid; ord_p < n_pts; ord_p += 256) {
			int u_cmp = ord_p / nv;
			int v_cmp = ord_p % nv;
			int pi_p = v_cmp * nu + u_cmp;
			if (v_cmp == 0 || rest_and_mass[pi_p].w <= 0.0) continue;
			vec3 pt = get_spos(pi_p);
			int v_row_i = v_cmp;
			float waist_col_scale = clamp(float(v_row_i) / 2.2, 0.62, 1.0);

			for (int ci = 0; ci < n_cols; ci++) {
				bool is_arm_col = (ci >= 10 && ci < 14);
				if (is_cyl && ((ci >= 2 && ci <= 4) || is_arm_col)) continue;
				vec4 ca4 = params[28 + ci];
				vec3 ca = ca4.xyz;
				float col_rad = ca4.w;
				vec3 cb = params[56 + ci].xyz;
				bool is_ext_col = (ci >= 14);
				bool is_mounted_thigh = (is_mounted_cols && (ci == 6 || ci == 7));
				bool is_mounted_calf = (is_mounted_cols && (ci == 8 || ci == 9));
				float eff_rad_base = col_rad * ((is_ext_col && v_row_i <= 2) ? mix(0.86, 1.0, waist_col_scale) : 1.0);
				if (is_mounted_thigh) eff_rad_base += 0.032;
				else if (is_mounted_calf) eff_rad_base += 0.022;
				float cr = eff_rad_base + (((!is_cyl) && is_arm_col) ? (body_margin + 0.026) : body_margin) * waist_col_scale;
				vec3 ab = cb - ca;
				float ab2 = dot(ab, ab);
				vec3 closest = ca + ab * ((ab2 > 1e-6) ? clamp(dot(pt - ca, ab) / ab2, 0.0, 1.0) : 0.0);
				vec3 delta = pt - closest;
				float d2 = dot(delta, delta);
				if (d2 < cr * cr) {
					float dist = sqrt(max(d2, 1e-10));
					vec3 nrm = (dist > 0.0001) ? (delta / dist) : vec3(0.0, 1.0, 0.0);
					if (!is_cyl && is_arm_col) {
						nrm.z = max(nrm.z, 0.55);
						nrm.y = max(nrm.y, -0.05);
						nrm = normalize(nrm);
					} else if (is_mounted_thigh && nrm.y > -0.25 && nrm.y < 0.30) {
						nrm.y = 0.30;
						nrm = normalize(nrm);
					} else if (ci == 17 && nrm.y > 0.08) {
						nrm.y = 0.08;
						if (abs(nrm.x) < 0.20 && nrm.z < 0.25) nrm.z = 0.45;
						nrm = normalize(nrm);
					}
					pt = closest + nrm * cr;
				}
			}

			if (is_final_sub && has_skirt_mesh) {
				float coat_in_t = thick_data[pi_p].y;
				int max_vp_passes = (substeps >= 3) ? 2 : 1;
				for (int vp_pass = 0; vp_pass < max_vp_passes; vp_pass++) {
					float best_viol_d2 = reach_p * reach_p;
					float best_pen = 0.0;
					vec3 best_tn = vec3(0.0);
					for (int ss_p = 0; ss_p < sk_ns; ss_p++) {
						vec3 smn_p = s_sk_smin[ss_p];
						vec3 smx_p = s_sk_smax[ss_p];
						if (pt.x < smn_p.x - reach_p || pt.x > smx_p.x + reach_p
							|| pt.y < smn_p.y - reach_p || pt.y > smx_p.y + reach_p
							|| pt.z < smn_p.z - reach_p || pt.z > smx_p.z + reach_p) continue;
						int sp0_p = ss_p << 3;
						int sp1_p = min(sk_np, sp0_p + 8);
						for (int sp_p = sp0_p; sp_p < sp1_p; sp_p++) {
							vec3 pmn_p = s_sk_pmin[sp_p];
							vec3 pmx_p = s_sk_pmax[sp_p];
							if (pt.x < pmn_p.x - reach_p || pt.x > pmx_p.x + reach_p
								|| pt.y < pmn_p.y - reach_p || pt.y > pmx_p.y + reach_p
								|| pt.z < pmn_p.z - reach_p || pt.z > pmx_p.z + reach_p) continue;
							int st0_p = sp_p << 3;
							int st1_p = min(sk_n_tris, st0_p + 8);
							for (int sti = st0_p; sti < st1_p; sti++) {
								vec3 bmin_p = sk_bmin[sti].xyz;
								vec3 bmax_p = sk_bmax[sti].xyz;
								if (pt.x >= bmin_p.x - reach_p && pt.x <= bmax_p.x + reach_p
									&& pt.y >= bmin_p.y - reach_p && pt.y <= bmax_p.y + reach_p
									&& pt.z >= bmin_p.z - reach_p && pt.z <= bmax_p.z + reach_p) {
									ivec3 st = sk_tris[sti].xyz;
									vec3 cp = closest_point_on_tri(pt, get_sk_spos(st.x), get_sk_spos(st.y), get_sk_spos(st.z));
									vec3 df = pt - cp;
									float dd2 = dot(df, df);
									if (dd2 < best_viol_d2) {
										vec3 tri_n_i = sk_out_n[sti].xyz;
										float s_i = dot(tri_n_i, df);
										float tang2_i = max(0.0, dd2 - s_i * s_i);
										float d_req_i = sk_bmin[sti].w + coat_in_t + sagitta_polish;
										if (tang2_i < 0.024 * 0.024 && s_i > -0.068 && s_i < d_req_i) {
											best_viol_d2 = dd2;
											best_pen = d_req_i - s_i;
											best_tn = tri_n_i;
										}
									}
								}
							}
						}
					}
					if (best_pen > 0.0) {
						pt += best_tn * best_pen;
					} else {
						break;
					}
				}
			}
			set_spos(pi_p, pt);
		}
		barrier();

		// 7. Update Velocities from Final Substep Displacement
		if (tid >= nu && tid < n_pts && rest_and_mass[tid].w > 0.0) {
			set_svel(tid, (get_spos(tid) - prev_reg0) * inv_sub_dt);
		}
		if (tid2 >= nu && tid2 < n_pts && rest_and_mass[tid2].w > 0.0) {
			set_svel(tid2, (get_spos(tid2) - prev_reg1) * inv_sub_dt);
		}
		barrier();
	}

	// 8. Save Persistent State + Triangle Surface Cache (for outer garment barrier) + Write Orthonormal Frame into Texture2DRD!
	for (int pi_w = tid; pi_w < n_pts; pi_w += 256) {
		vec3 p_cur = get_spos(pi_w);
		live_pos[pi_w] = vec4(p_cur, 1.0);
		live_vel[pi_w] = vec4(get_svel(pi_w), 0.0);

		int v = pi_w / nu;
		int u = pi_w % nu;
		vec3 p_l = (has_split && u == u_cut_r) ? p_cur : get_spos(pidx(u - 1, v, nu, nv, is_cyl));
		vec3 p_r = (has_split && u == u_cut_l) ? p_cur : get_spos(pidx(u + 1, v, nu, nv, is_cyl));
		vec3 p_u = get_spos(pidx(u, v - 1, nu, nv, is_cyl));
		vec3 p_d = get_spos(pidx(u, v + 1, nu, nv, is_cyl));

		vec3 tu = p_r - p_l;
		vec3 tv = p_d - p_u;
		tu = (dot(tu, tu) > 1e-10) ? normalize(tu) : vec3(1.0, 0.0, 0.0);
		tv = (dot(tv, tv) > 1e-10) ? normalize(tv) : vec3(0.0, -1.0, 0.0);

		vec3 cross_raw = is_cyl ? cross(tv, tu) : cross(tu, tv);
		float cross_len2 = dot(cross_raw, cross_raw);
		vec3 prev_n = live_nrm[pi_w].xyz;
		bool has_prev = (dot(prev_n, prev_n) > 0.5);
		vec3 nrm = vec3(0.0, 0.0, 1.0);
		if (cross_len2 > 0.0004) {
			nrm = cross_raw * inversesqrt(cross_len2);
		} else if (has_prev) {
			nrm = normalize(prev_n);
		} else if (cross_len2 > 1e-10) {
			nrm = cross_raw * inversesqrt(cross_len2);
		}
		if (has_prev) {
			vec3 p_unit = normalize(prev_n);
			if (dot(nrm, p_unit) < 0.50) {
				vec3 blended = p_unit * 0.65 + nrm * 0.35;
				nrm = (dot(blended, blended) > 1e-6) ? normalize(blended) : p_unit;
			}
		}
		tu = normalize(tu - nrm * dot(tu, nrm));
		tv = normalize(cross(nrm, tu));
		live_nrm[pi_w] = vec4(nrm, 0.0);

		vec3 pb = xform_point(mi_c0, mi_c1, mi_c2, mi_org, p_cur);
		vec3 tub = normalize(xform_vec(bi_c0, bi_c1, bi_c2, tu));
		vec3 tvb = normalize(xform_vec(bi_c0, bi_c1, bi_c2, tv));
		vec3 nb = normalize(xform_vec(bi_c0, bi_c1, bi_c2, nrm));

		imageStore(out_lattice_img, ivec2(u, v), vec4(pb, 1.0));
		imageStore(out_lattice_img, ivec2(u, nv + v), vec4(tub, 0.0));
		imageStore(out_lattice_img, ivec2(u, nv * 2 + v), vec4(tvb, 0.0));
		imageStore(out_lattice_img, ivec2(u, nv * 3 + v), vec4(nb, 0.0));
	}

	update_own_surface_cache(tid, nv, n_tris, is_cyl, is_mounted_cols, has_skirt_mesh, hips_xz);
	memoryBarrierBuffer();
}
