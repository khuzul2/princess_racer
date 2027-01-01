shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

#include "res://shaders/anime_style_layers.gdshaderinc"
#include "res://shaders/cloth_arm_guard.gdshaderinc"
#include "res://shaders/mane_flow.gdshaderinc"

uniform vec4 outline_color : source_color = vec4(0.18, 0.11, 0.14, 1.0);
uniform float outline_width : hint_range(0.0, 0.02, 0.0002) = 0.0022;
uniform float trace_lift : hint_range(0.0, 1.0, 0.01) = 1.0; // how far the soft trace is lifted to rosewood; at 0 it keeps its own colour, for dark leather
uniform float set_back : hint_range(0.0, 0.05, 0.001) = 0.0; // metres that the line lies farther away than it is: it only shows in front of what lies at least that far behind, not as specks where locks of hair touch
uniform bool use_vertex_color_normal = true;
uniform float min_distance_scale : hint_range(0.2, 2.0, 0.05) = 0.65;
uniform float max_distance_scale : hint_range(0.5, 4.0, 0.05) = 2.0;

// Optional 7-zone body occlusion culling & V12 solid sub-garment micro-shrink to match base pass
uniform bool use_body_zone_mask = false;
uniform sampler2D body_zones_tex : filter_nearest, repeat_disable, hint_default_black;
uniform int hidden_body_zones : hint_range(0, 127, 1) = 0;
uniform int body_shrink_zones : hint_range(0, 127, 1) = 0;

// Matching 1.2 mm undergarment thickness offset
uniform bool use_undergarments = false;
uniform sampler2D under_tops_atlas : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D under_bottoms_atlas : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D under_bikini_atlas : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform int under_top_style : hint_range(-1, 8, 1) = 0;
uniform int under_bottom_style : hint_range(-1, 8, 1) = 0;

// Milestone 2: Matching GPU Aerodynamic Wind, Jump Billow & Hair-Under-Hat Crown Clamp
uniform bool is_hair = false;
uniform bool use_seamfree_fur_detail = false;
uniform bool is_sheer_fabric = false;
uniform float sheer_opacity : hint_range(0.05, 1.0, 0.01) = 0.58;
uniform float wind_flutter_strength : hint_range(0.0, 2.0, 0.01) = 0.0;
uniform float material_flutter_scale : hint_range(0.0, 2.0, 0.01) = 1.0;
uniform int garment_layer_tier : hint_range(0, 5, 1) = 0;
uniform vec4 occluded_mid_top_profile = vec4(0.0, 0.0, 0.0, 0.0);
uniform float occluded_mid_top_cup_arch = 0.0;
uniform float occluded_bottom_max_y = -1.0;
uniform bool invert_flutter_v = false;
uniform vec3 aero_wind_local = vec3(0.0, 0.0, 0.0);
uniform float aero_jump_billow : hint_range(-1.0, 2.0, 0.01) = 0.0;
uniform float hat_crown_compress : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float hat_brim_y_local : hint_range(-0.05, 0.25, 0.002) = 0.065;
uniform float hat_crown_radius : hint_range(0.05, 0.16, 0.002) = 0.098;
uniform float cloth_lattice_blend : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform sampler2D cloth_lattice_tex : filter_nearest, repeat_disable;
uniform vec4 cloth_lattice_dims = vec4(16.0, 10.0, 1.0, 0.0);
uniform bool use_outer_skirt_barrier = false;
uniform sampler2D outer_skirt_env_tex : filter_linear, repeat_enable;
uniform vec4 outer_skirt_env_bounds = vec4(0.0, 0.0, 0.05, 1.05);

// V5 Mounted Concentric Garment Collision Envelope (4 World-Space Mount+Saddle Capsules)
uniform bool mounted_envelope_active = false;
uniform float mounted_tier_offset : hint_range(0.0, 0.08, 0.001) = 0.012;
uniform vec3 mount_env_a0 = vec3(0.0, 0.72, -0.25);
uniform vec3 mount_env_b0 = vec3(0.0, 0.74, 0.65);
uniform float mount_env_r0 = 0.255;
uniform vec3 mount_env_a1 = vec3(0.0, 0.80, 0.00);
uniform vec3 mount_env_b1 = vec3(0.0, 0.80, 0.24);
uniform float mount_env_r1 = 0.235;
uniform vec3 mount_env_a2 = vec3(-0.06, 0.96, 0.34);
uniform vec3 mount_env_b2 = vec3(0.06, 0.96, 0.34);
uniform float mount_env_r2 = 0.130;
uniform vec3 mount_env_a3 = vec3(0.0, 1.02, -0.08);
uniform vec3 mount_env_b3 = vec3(0.0, 1.24, -0.52);
uniform float mount_env_r3 = 0.250;
uniform float hair_wave_amp = 0.0;
uniform float hair_wave_k = 8.0;
uniform float hair_wave_omega = 11.0;
uniform float hair_wave_time = 0.0;
uniform vec3 hair_wind_local = vec3(0.0, 0.0, 0.0);

varying float v_zone_culled;
varying float v_outline_alpha;
varying vec3 v_local_pos;

vec2 atlas_tile_uv(vec2 base_uv, int idx) {
	int ci = clamp(idx, 0, 7);
	float col_f = float(ci % 4);
	float row_f = float(ci / 4);
	return vec2(col_f * 0.25, row_f * 0.5) + clamp(base_uv, vec2(0.001), vec2(0.999)) * vec2(0.25, 0.5);
}

vec2 bikini_tile_uv(vec2 base_uv, int half_idx) {
	float h_f = float(clamp(half_idx, 0, 1));
	return vec2(h_f * 0.5, 0.0) + clamp(base_uv, vec2(0.001), vec2(0.999)) * vec2(0.5, 1.0);
}

bool is_zone_hidden_at(vec2 uv) {
	int zone_id = int(round(textureLod(body_zones_tex, clamp(uv, vec2(0.0), vec2(1.0)), 0.0).r * 255.0 / 32.0));
	return zone_id >= 1 && zone_id <= 7 && ((hidden_body_zones >> (zone_id - 1)) & 1) == 1;
}

bool is_zone_hidden_5tap(vec2 uv) {
	vec2 texel = vec2(3.0) / vec2(textureSize(body_zones_tex, 0));
	return is_zone_hidden_at(uv)
		|| is_zone_hidden_at(uv + vec2(texel.x, 0.0))
		|| is_zone_hidden_at(uv - vec2(texel.x, 0.0))
		|| is_zone_hidden_at(uv + vec2(0.0, texel.y))
		|| is_zone_hidden_at(uv - vec2(0.0, texel.y));
}

void eval_cloth_lattice(vec4 c0, vec4 c1, out vec3 out_p, out vec3 out_n) {
	int nu_i = max(2, int(round(cloth_lattice_dims.x)));
	int nv_i = max(2, int(round(cloth_lattice_dims.y)));
	bool is_cyl = (cloth_lattice_dims.z > 0.5);
	float uu = is_cyl ? mod(c0.x, float(nu_i)) : clamp(c0.x, 0.0, float(nu_i - 1) - 0.0001);
	float vv = clamp(c0.y, 0.0, float(nv_i - 1) - 0.0001);
	int u0 = int(floor(uu));
	int v0 = int(floor(vv));
	int u1 = is_cyl ? ((u0 + 1) % nu_i) : min(u0 + 1, nu_i - 1);
	int v1 = min(v0 + 1, nv_i - 1);
	float fu = uu - float(u0);
	float fv = vv - float(v0);
	float w00 = (1.0 - fu) * (1.0 - fv);
	float w10 = fu * (1.0 - fv);
	float w01 = (1.0 - fu) * fv;
	float w11 = fu * fv;

	vec3 lp = texelFetch(cloth_lattice_tex, ivec2(u0, v0), 0).xyz * w00
		+ texelFetch(cloth_lattice_tex, ivec2(u1, v0), 0).xyz * w10
		+ texelFetch(cloth_lattice_tex, ivec2(u0, v1), 0).xyz * w01
		+ texelFetch(cloth_lattice_tex, ivec2(u1, v1), 0).xyz * w11;
	vec3 tu = normalize(
		texelFetch(cloth_lattice_tex, ivec2(u0, nv_i + v0), 0).xyz * w00
		+ texelFetch(cloth_lattice_tex, ivec2(u1, nv_i + v0), 0).xyz * w10
		+ texelFetch(cloth_lattice_tex, ivec2(u0, nv_i + v1), 0).xyz * w01
		+ texelFetch(cloth_lattice_tex, ivec2(u1, nv_i + v1), 0).xyz * w11
	);
	vec3 n00 = texelFetch(cloth_lattice_tex, ivec2(u0, nv_i * 3 + v0), 0).xyz;
	vec3 n10 = texelFetch(cloth_lattice_tex, ivec2(u1, nv_i * 3 + v0), 0).xyz;
	vec3 n01 = texelFetch(cloth_lattice_tex, ivec2(u0, nv_i * 3 + v1), 0).xyz;
	vec3 n11 = texelFetch(cloth_lattice_tex, ivec2(u1, nv_i * 3 + v1), 0).xyz;
	vec3 nrm = normalize(n00 * w00 + n10 * w10 + n01 * w01 + n11 * w11);
	tu = normalize(tu - nrm * dot(tu, nrm));
	vec3 tv = normalize(cross(nrm, tu));

	float kap = 1.0 - min(dot(normalize(n00), normalize(n10)), dot(normalize(n00), normalize(n01)));
	float curv_comp = mix(1.0, 0.25, clamp(kap * 2.2, 0.0, 1.0));
	float safe_dn = (c0.w < 0.0) ? (c0.w * curv_comp) : c0.w;
	float safe_sh = mix(1.0, 0.55, clamp(kap * 2.0, 0.0, 1.0));
	out_p = lp + tu * (c1.x * safe_sh) + tv * (c1.y * safe_sh) + nrm * safe_dn;
	float n_sign = (c0.z >= 0.0) ? 1.0 : -1.0;
	float n_n = sqrt(max(0.0001, 1.0 - c1.z * c1.z - c1.w * c1.w)) * n_sign;
	out_n = normalize(tu * c1.z + tv * c1.w + nrm * n_n);
}

vec3 _push_out_capsule(vec3 wp, vec3 ca, vec3 cb, float rad) {
	vec3 ab = cb - ca;
	float ab2 = dot(ab, ab);
	float t = (ab2 > 1e-6) ? clamp(dot(wp - ca, ab) / ab2, 0.0, 1.0) : 0.0;
	vec3 cl = ca + ab * t;
	vec3 d = wp - cl;
	float dist = length(d);
	if (dist < rad) {
		float pen = 1.0 - (dist / max(rad, 1e-4));
		vec3 d_biased = vec3(d.x, d.y + pen * rad * 0.45, d.z);
		float bl = length(d_biased);
		vec3 nrm = (bl > 1e-5) ? (d_biased / bl) : vec3(0.0, 1.0, 0.0);
		return mix(wp, cl + nrm * rad, smoothstep(0.0, 0.18, pen));
	}
	return wp;
}

void vertex() {
	v_zone_culled = 0.0;
	v_outline_alpha = COLOR.a;
	v_local_pos = VERTEX;
	if (g_anime_outline_mode <= 0 || g_anime_outline_strength <= 0.001 || (use_body_zone_mask && hidden_body_zones > 0 && is_zone_hidden_5tap(UV))) {
		v_zone_culled = 1.0;
		// Collapse culled hull vertices (or lineless Mode 0) to prevent dark shards peeking through
		VERTEX = vec3(0.0);
	} else {
		vec3 smooth_n = NORMAL;
		if (cloth_lattice_blend > 0.001 && abs(CUSTOM0.z) > 0.001) {
			vec3 lat_p;
			vec3 lat_n;
			eval_cloth_lattice(CUSTOM0, CUSTOM1, lat_p, lat_n);
			float bw = clamp(abs(CUSTOM0.z) * cloth_lattice_blend, 0.0, 1.0);
			VERTEX = mix(VERTEX, lat_p, bw);
			NORMAL = normalize(mix(NORMAL, lat_n, bw));
			smooth_n = NORMAL;
		} else if (use_vertex_color_normal) {
			vec3 decoded = COLOR.rgb * 2.0 - vec3(1.0);
			if (dot(decoded, decoded) > 0.04) {
				vec3 tbn_n = TANGENT * decoded.x + BINORMAL * decoded.y + NORMAL * decoded.z;
				// Guard against MikkTSpace importer tangent regeneration mismatch on Voronoi-packed UV islands:
				// never allow a mismatched TBN vector to point opposite the geometric normal and extrude backfaces through front faces!
				if (dot(tbn_n, tbn_n) > 0.0001) {
					vec3 cand_n = normalize(tbn_n);
					if (dot(cand_n, NORMAL) > 0.22) {
						smooth_n = cand_n;
					}
				}
			}
		}

		vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float cam_dist = distance(CAMERA_POSITION_WORLD, world_pos);
		float dist_scale = clamp(cam_dist * 0.45, min_distance_scale, max_distance_scale);
		// Style 0 + Mode 1 (Iro-Trace): Whisper-delicate Infinity Nikki couture edge trace (zero thick black cartoon marker outlines on horses/characters!)
		float nikki_trace_scale = (g_anime_shader_style == 0 && g_anime_outline_mode == 1) ? 0.36 : 1.0;
		float mode_width_mult = (g_anime_outline_mode == 3) ? 1.32 : ((g_anime_outline_mode == 2) ? 1.12 : nikki_trace_scale);
		float thickness = outline_width * COLOR.a * dist_scale * clamp(g_anime_outline_strength, 0.0, 1.6) * mode_width_mult;

		if (use_body_zone_mask && body_shrink_zones > 0) {
			int z_vo = int(round(textureLod(body_zones_tex, UV, 0.0).r * 255.0 / 32.0));
			if (z_vo >= 1 && z_vo <= 6 && ((body_shrink_zones >> (z_vo - 1)) & 1) == 1) {
				float neck_gate_o = 1.0 - smoothstep(1.29, 1.36, v_local_pos.y);
				float armpit_band_o = smoothstep(1.08, 1.16, v_local_pos.y) * (1.0 - smoothstep(1.32, 1.38, v_local_pos.y));
				float armpit_lat_o = smoothstep(0.088, 0.142, abs(v_local_pos.x));
				float armpit_safe_o = 1.0 - 0.85 * armpit_band_o * armpit_lat_o;
				VERTEX -= NORMAL * (0.0030 * neck_gate_o * armpit_safe_o);
			}
		}
		if (use_undergarments) {
			float bot_a = (under_bottom_style == 8)
				? textureLod(under_bikini_atlas, bikini_tile_uv(UV, 1), 0.0).a
				: ((under_bottom_style >= 0) ? textureLod(under_bottoms_atlas, atlas_tile_uv(UV, under_bottom_style), 0.0).a : 0.0);
			float top_a = (under_top_style == 8)
				? textureLod(under_bikini_atlas, bikini_tile_uv(UV, 0), 0.0).a
				: ((under_top_style >= 0) ? textureLod(under_tops_atlas, atlas_tile_uv(UV, under_top_style), 0.0).a : 0.0);
			VERTEX += NORMAL * (clamp(max(bot_a, top_a), 0.0, 1.0) * 0.0012);
		}
		if (is_hair && hat_crown_compress > 0.001) {
			float above_t = smoothstep(hat_brim_y_local, hat_brim_y_local + 0.036, VERTEX.y);
			if (above_t > 0.001) {
				vec2 xz = VERTEX.xz;
				float r_xz = length(xz);
				float y_excess = max(0.0, VERTEX.y - hat_brim_y_local);
				float dome_r = max(0.025, hat_crown_radius * sqrt(clamp(1.0 - pow(y_excess / 0.135, 2.0), 0.08, 1.0)));
				vec3 clamped_v = VERTEX;
				if (r_xz > dome_r) {
					clamped_v.xz = xz * (dome_r / max(r_xz, 0.0001));
				}
				clamped_v.y = min(clamped_v.y, hat_brim_y_local + 0.112);
				VERTEX = mix(VERTEX, clamped_v, above_t * hat_crown_compress);
			}
		}
		if (occluded_mid_top_profile.y > occluded_mid_top_profile.x) {
			float h_sc_occ = clamp(occluded_mid_top_profile.z / 1.116, 0.85, 1.16);
			float y_span_occ = max(0.035, max(occluded_mid_top_profile.y, occluded_mid_top_profile.w) - occluded_mid_top_profile.z);
			float above_arm = clamp((v_local_pos.y - occluded_mid_top_profile.z) / y_span_occ, 0.0, 1.0);
			float max_occ_x = mix(0.102, 0.064, pow(above_arm, 0.60)) * h_sc_occ;
			if (abs(v_local_pos.x) < max_occ_x) {
				float rad_xz = max(length(v_local_pos.xz), 0.001);
				float cos_az = v_local_pos.x / rad_xz;
				float front_w = clamp(-v_local_pos.z / rad_xz, -1.0, 1.0);
				float az_blend = front_w * front_w;
				float y_top_az = (front_w >= 0.0)
					? mix(occluded_mid_top_profile.z, occluded_mid_top_profile.y, az_blend)
					: mix(occluded_mid_top_profile.z, occluded_mid_top_profile.w, az_blend);
				y_top_az += occluded_mid_top_cup_arch * exp(-pow((abs(cos_az) - 0.42) / 0.25, 2.0)) * max(0.0, front_w);
				if (v_local_pos.y >= y_top_az - 0.008 && v_local_pos.y <= y_top_az + 0.005) {
					float rim_t = smoothstep(y_top_az + 0.005, y_top_az - 0.006, v_local_pos.y);
					VERTEX -= NORMAL * (0.0070 * rim_t);
				}
			}
		}
		float lat_gate = 1.0 - clamp(abs(CUSTOM0.z) * cloth_lattice_blend, 0.0, 1.0);
		float eff_flutter = min(wind_flutter_strength, 1.5) * material_flutter_scale * lat_gate;
		float wind_mag = min(length(aero_wind_local), 4.0);
		float active_aero = smoothstep(0.02, 0.25, wind_mag + abs(aero_jump_billow) * 2.5);
		if (eff_flutter > 0.001 && active_aero > 0.001) {
			float flut_v = invert_flutter_v ? (1.0 - clamp(UV.y, 0.0, 1.0)) : clamp(UV.y, 0.0, 1.0);
			float w_flut = eff_flutter * pow(flut_v, 1.5);
			float s_down = clamp(1.38 - VERTEX.y, 0.0, 1.25);
			float conv_ph = 7.4 * s_down - TIME * (8.5 + wind_mag * 1.6) + VERTEX.x * 2.8;
			float ripple = sin(conv_ph) * 0.72 + cos(conv_ph * 1.65 - VERTEX.x * 4.2) * 0.28;
			if (garment_layer_tier >= 3 && aero_jump_billow > 0.05) {
				ripple = 0.15 + 0.85 * (0.5 + 0.5 * ripple);
			}
			vec3 rad_out = normalize(vec3(VERTEX.x, 0.0, VERTEX.z) + vec3(0.0001, 0.0, 0.0));
			vec3 flut_disp = NORMAL * (ripple * 0.0062 * (min(wind_mag, 3.0) * 0.55) * w_flut);
			flut_disp += (aero_wind_local / max(length(aero_wind_local), 1.0)) * (min(wind_mag, 3.0) * 0.0042 * w_flut);
			if (garment_layer_tier > 0) {
				float tier_guard = float(garment_layer_tier) * 0.0012 * clamp(wind_mag * 0.35 + abs(aero_jump_billow), 0.0, 1.5);
				flut_disp += rad_out * (tier_guard * flut_v);
			}
			if (abs(aero_jump_billow) > 0.001) {
				flut_disp += (rad_out * 0.016 + vec3(0.0, 0.010, 0.0)) * clamp(aero_jump_billow, -1.0, 1.2) * w_flut;
			}
			flut_disp *= active_aero;
			float disp_len = length(flut_disp);
			if (disp_len > 0.032) {
				flut_disp *= (0.032 / disp_len);
			}
			VERTEX += flut_disp;
		}
		if (use_outer_skirt_barrier && abs(CUSTOM0.z) > 0.01 && VERTEX.y < outer_skirt_env_bounds.w) {
			vec2 d_xz = VERTEX.xz - outer_skirt_env_bounds.xy;
			float r_cur = length(d_xz);
			if (r_cur > 0.001) {
				vec2 r_dir = d_xz / r_cur;
				float az_b = atan(d_xz.x, -d_xz.y);
				float u_b = fract(0.5 + az_b / 6.2831853);
				float v_b = clamp((outer_skirt_env_bounds.w - VERTEX.y) / max(outer_skirt_env_bounds.w - outer_skirt_env_bounds.z, 0.1), 0.0, 1.0);
				float r_env = textureLod(outer_skirt_env_tex, vec2(u_b, v_b), 0.0).r;
				float layer_thick = clamp(CUSTOM0.w, -0.002, 0.025) + ((dot(NORMAL.xz, r_dir) >= 0.0) ? 0.0055 : 0.0010);
				float r_min_shell = r_env + layer_thick;
				float y_gate = smoothstep(outer_skirt_env_bounds.w, outer_skirt_env_bounds.w - 0.04, VERTEX.y);
				float r_target = mix(r_cur, max(r_cur, r_min_shell), y_gate);
				if (r_target > r_cur) {
					VERTEX.xz = outer_skirt_env_bounds.xy + r_dir * r_target;
				}
			}
		}
		if (arm_guard_elbow_l.w > 0.0) {
			vec3 arm_pos = VERTEX;
			vec3 arm_nrm = NORMAL;
			lay_over_arms(arm_pos, arm_nrm, 1.0 - lat_gate);
			VERTEX = arm_pos;
			smooth_n = normalize(smooth_n + arm_nrm - NORMAL);
		}
		if (mounted_envelope_active) {
			float hangs = clamp(abs(CUSTOM0.z), 0.0, 1.0); // see anime_toon_uber.gdshader
			vec3 wp_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
			float toff = mounted_tier_offset;
			for (int iter_m = 0; iter_m < 2; iter_m++) {
				wp_m = _push_out_capsule(wp_m, mount_env_a0, mount_env_b0, mount_env_r0 + toff);
				wp_m = _push_out_capsule(wp_m, mount_env_a1, mount_env_b1, mount_env_r1 + toff);
				wp_m = _push_out_capsule(wp_m, mount_env_a2, mount_env_b2, mount_env_r2 + toff);
				wp_m = mix(wp_m, _push_out_capsule(wp_m, mount_env_a3, mount_env_b3, mount_env_r3 + toff), hangs);
			}
			VERTEX = mix(VERTEX, (inverse(MODEL_MATRIX) * vec4(wp_m, 1.0)).xyz, hangs);
		}
		if (mane_flow > 0.0) {
			VERTEX += mane_flow_offset(v_local_pos, CUSTOM0.y);
		} else if (is_hair && CUSTOM0.y > 0.001 && (hair_wave_amp > 0.0001 || (use_seamfree_fur_detail && abs(aero_jump_billow) > 0.001))) {
			float hw_flex = clamp(CUSTOM0.y, 0.0, 1.0);
			float hw_wmag = length(hair_wind_local);
			float hw_env = clamp(hw_wmag / 14.0, 0.0, 1.35) * hw_flex;
			vec3 hw_disp = vec3(0.0);
			if (use_seamfree_fur_detail) {
				vec3 fur_rad = normalize(vec3(v_local_pos.x * 1.35, max(0.08, v_local_pos.y - 0.86) * 0.72, 0.0) + vec3(0.0001, 0.0001, 0.0));
				vec3 fur_lat = normalize(vec3(-fur_rad.y * 0.45, fur_rad.x * 0.45, 0.85));
				float ph1 = hair_wave_k * (v_local_pos.z * 1.30 - v_local_pos.y * 0.85) - hair_wave_omega * hair_wave_time + v_local_pos.x * 3.8;
				float ph2 = hair_wave_k * (v_local_pos.y * 1.40 + v_local_pos.z * 0.70) - hair_wave_omega * 1.22 * hair_wave_time - v_local_pos.x * 4.6;
				float tip_w = smoothstep(0.04, 0.78, hw_flex);
				hw_disp = (fur_rad * (0.24 + 0.76 * sin(ph1)) * 0.70 + vec3(0.0, sin(ph2), 0.0) * 0.78 + fur_lat * cos(ph2) * 0.50) * (min(hair_wave_amp, 0.042) * clamp(hw_wmag / 12.0, 0.0, 1.35) * tip_w);
				if (hw_wmag > 0.05) {
					vec3 hw_wdir = hair_wind_local / max(hw_wmag, 0.001);
					vec3 fur_bend = hw_wdir * (clamp(hw_wmag / 19.0, 0.0, 1.25) * 0.024 * tip_w);
					float in_r = dot(fur_bend, fur_rad);
					if (in_r < 0.0) {
						fur_bend -= fur_rad * in_r;
					}
					fur_bend += fur_rad * (clamp(hw_wmag / 20.0, 0.0, 1.0) * 0.010 * tip_w);
					hw_disp += fur_bend;
				}
				if (abs(aero_jump_billow) > 0.001) {
					float jb = clamp(aero_jump_billow, -1.05, 1.40);
					float tier_lag = clamp((1.30 - v_local_pos.y) / 0.85, 0.0, 1.0);
					float cascade = (hair_wave_time > 0.0001) ? (0.38 * sin(hair_wave_omega * hair_wave_time - tier_lag * 2.15) * abs(jb)) : 0.0;
					float jb_eff = jb + cascade;
					vec3 out_lift = (jb_eff >= 0.0)
						? (fur_rad * 0.024 + vec3(0.0, 0.038, 0.0)) * jb_eff
						: (fur_rad * 0.006 + vec3(0.0, 0.032, 0.012)) * jb_eff;
					hw_disp += out_lift * tip_w;
				}
				float is_clump = clamp(CUSTOM0.w, 0.0, 1.0);
				if (is_clump > 0.5) {
					float cl_phi = CUSTOM0.x;
					float act_cl = clamp(hw_wmag / 10.5 + abs(aero_jump_billow) * 0.92, 0.0, 1.40);
					float cl_s1 = sin(hair_wave_omega * hair_wave_time - cl_phi);
					float cl_s2 = cos(hair_wave_omega * 2.0 * hair_wave_time - cl_phi * 1.37);
					vec3 peel_dir = normalize(fur_rad * 0.84 + vec3(0.0, 0.42, 0.0));
					vec3 clump_peel = peel_dir * ((0.012 + 0.024 * max(0.0, cl_s1)) * act_cl);
					vec3 clump_whip = (fur_rad * (cl_s1 * 0.014) + vec3(0.0, cl_s1 * 0.026, 0.0) + fur_lat * (cl_s2 * 0.016)) * act_cl;
					hw_disp += (clump_peel + clump_whip) * tip_w;
				}
				float rad_proj = dot(hw_disp, fur_rad);
				if (rad_proj < -0.0020 * tip_w) {
					hw_disp -= fur_rad * (rad_proj + 0.0020 * tip_w);
				}
				float max_d = 0.064;
				float d_len = length(hw_disp);
				if (d_len > max_d) {
					hw_disp *= (max_d / d_len);
				}
			} else {
				float hw_phi = CUSTOM0.x;
				float hw_v = clamp(UV.y, 0.0, 1.0);
				float hw_ph = hair_wave_k * hw_v - hair_wave_omega * hair_wave_time + hw_phi;
				float hw_s1 = sin(hw_ph);
				float hw_s2 = cos(hw_ph * 1.55 + hw_phi * 1.7);
				vec3 hw_lat = normalize(cross(NORMAL, vec3(0.0, 1.0, 0.0)) + vec3(0.0001, 0.0, 0.0));
				hw_disp = (NORMAL * hw_s1 * 0.68 + hw_lat * hw_s2 * 0.58) * (hair_wave_amp * hw_env);
			}
			VERTEX += hw_disp;
		}
		VERTEX += smooth_n * thickness;
		if (set_back > 0.0) {
			vec3 sight = PROJECTION_MATRIX[3][3] > 0.5 ? -INV_VIEW_MATRIX[2].xyz : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
			vec3 away = transpose(mat3(MODEL_MATRIX)) * sight;
			VERTEX += away * (set_back / max(length(away), 0.001));
		}
	}
}

void fragment() {
	if (g_anime_outline_mode <= 0 || g_anime_outline_strength <= 0.001 || v_outline_alpha < 0.12) {
		discard;
	}
	if (is_sheer_fabric) {
		float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (ign > sheer_opacity * 0.75) {
			discard;
		}
	}
	if (occluded_bottom_max_y > 0.0 && v_local_pos.y < occluded_bottom_max_y) {
		discard;
	}
	if (occluded_mid_top_profile.y > occluded_mid_top_profile.x) {
		float h_sc_occ = clamp(occluded_mid_top_profile.z / 1.116, 0.85, 1.16);
		float y_span_occ = max(0.035, max(occluded_mid_top_profile.y, occluded_mid_top_profile.w) - occluded_mid_top_profile.z);
		float above_arm = clamp((v_local_pos.y - occluded_mid_top_profile.z) / y_span_occ, 0.0, 1.0);
		float max_occ_x = mix(0.102, 0.064, pow(above_arm, 0.60)) * h_sc_occ;
		if (abs(v_local_pos.x) < max_occ_x) {
			float rad_xz = max(length(v_local_pos.xz), 0.001);
			float cos_az = v_local_pos.x / rad_xz;
			float front_w = clamp(-v_local_pos.z / rad_xz, -1.0, 1.0);
			float az_blend = front_w * front_w;
			float y_top_az = (front_w >= 0.0)
				? mix(occluded_mid_top_profile.z, occluded_mid_top_profile.y, az_blend)
				: mix(occluded_mid_top_profile.z, occluded_mid_top_profile.w, az_blend);
			y_top_az += occluded_mid_top_cup_arch * exp(-pow((abs(cos_az) - 0.42) / 0.25, 2.0)) * max(0.0, front_w);
			if (v_local_pos.y >= occluded_mid_top_profile.x && v_local_pos.y <= y_top_az - 0.006) {
				discard;
			}
		}
	}
	if (use_body_zone_mask && hidden_body_zones > 0) {
		if (v_zone_culled > 0.01 || is_zone_hidden_5tap(UV)) {
			discard;
		}
	}
	vec3 out_ink = outline_color.rgb;
	if (g_anime_shader_style == 0 && g_anime_outline_mode == 1) {
		// Soft warm rosewood-sepia couture dye trace instead of dark black marker line
		out_ink = mix(outline_color.rgb, mix(outline_color.rgb * 1.45 + vec3(0.14, 0.10, 0.12), vec3(0.38, 0.28, 0.30), 0.35), trace_lift);
	} else if (g_anime_outline_mode == 2) {
		// Mode 2: Classic Dark Genga Ink (crisp warm espresso-charcoal cel animation ink)
		out_ink = mix(outline_color.rgb * 0.36, vec3(0.062, 0.040, 0.052), 0.78);
	} else if (g_anime_outline_mode == 3) {
		// Mode 3: Bold Comic / Sobel Ink (deep high-contrast raven-plum graphic ink)
		out_ink = mix(outline_color.rgb * 0.20, vec3(0.022, 0.014, 0.026), 0.90);
	}
	ALBEDO = out_ink;
}
