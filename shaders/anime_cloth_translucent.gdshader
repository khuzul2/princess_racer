shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_toon, specular_toon, ambient_light_disabled;

#include "res://shaders/anime_style_layers.gdshaderinc"

// 100% Noise-Free Silky Translucent Pearl-Rose Glass-Organza & Delicate Chantilly Floral Lace Shader
// Supports 3-channel UV2 palette recoloring, Fresnel silk-organza edge glow, gold filigree MatCap,
// and clamped <= 3.2 cm GPU aerodynamic wind flutter.

group_uniforms BasePalette;
uniform bool use_uv2_palette = true;
uniform bool invert_uv2_y = true;
uniform bool invert_flutter_v = true;
uniform vec4 primary_color : source_color = vec4(0.98, 0.83, 0.89, 1.0);
uniform vec4 secondary_color : source_color = vec4(1.0, 0.96, 0.95, 1.0);
uniform vec4 trim_color : source_color = vec4(0.93, 0.76, 0.37, 1.0);
uniform float base_opacity : hint_range(0.08, 0.95, 0.01) = 0.44;
uniform float fresnel_opacity_boost : hint_range(0.0, 0.85, 0.01) = 0.42;

group_uniforms CoutureAtlas;
uniform bool use_couture_atlas = true;
uniform sampler2D couture_filigree_lace_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform sampler2D couture_ilm_ao_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform bool is_lace_mode = false;
uniform float filigree_intensity : hint_range(0.0, 1.5, 0.02) = 0.95;
uniform vec2 couture_uv_scale = vec2(1.0, 1.0);

group_uniforms LightingAndRim;
uniform float cel_threshold : hint_range(-0.4, 0.6, 0.01) = 0.04;
uniform float cel_softness : hint_range(0.01, 0.25, 0.005) = 0.055;
uniform vec4 shadow_color : source_color = vec4(0.86, 0.68, 0.76, 1.0);
uniform float shadow_depth : hint_range(0.2, 1.4, 0.01) = 0.72;
uniform float backlight_rim_intensity : hint_range(0.0, 2.0, 0.01) = 0.42;
uniform vec4 backlight_rim_color : source_color = vec4(1.0, 0.94, 0.88, 1.0);
uniform float pearl_sheen_intensity : hint_range(0.0, 1.5, 0.02) = 0.68;
// Phase B (Alt B2 — adapted from MIT-licensed azakhary/humanoit anime-materials & layer-light):
uniform float dark_dye_fold_lift : hint_range(0.0, 1.5, 0.01) = 1.0;
uniform float layer_contact_strength : hint_range(0.0, 1.5, 0.01) = 0.90;
uniform vec4 layer_contact_bands = vec4(-10.0, -10.0, -10.0, 0.0);

group_uniforms AeroWind;
uniform float wind_flutter_strength : hint_range(0.0, 2.0, 0.01) = 0.0;
uniform float material_flutter_scale : hint_range(0.0, 2.0, 0.01) = 1.0;
uniform int garment_layer_tier : hint_range(0, 5, 1) = 5;
uniform vec4 occluded_mid_top_profile = vec4(0.0, 0.0, 0.0, 0.0);
uniform float occluded_mid_top_cup_arch = 0.0;
uniform vec3 aero_wind_local = vec3(0.0, 0.0, 0.0);
uniform float aero_jump_billow : hint_range(-1.0, 2.0, 0.01) = 0.0;
uniform float cloth_lattice_blend : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform sampler2D cloth_lattice_tex : filter_nearest, repeat_disable;
uniform vec4 cloth_lattice_dims = vec4(16.0, 10.0, 1.0, 0.0);
uniform bool use_outer_skirt_barrier = false;
uniform sampler2D outer_skirt_env_tex : filter_linear, repeat_enable;
uniform vec4 outer_skirt_env_bounds = vec4(0.0, 0.0, 0.05, 1.05);

group_uniforms RoyalCouturierCustom;
uniform bool use_parametric_cut = false;
uniform float cut_hem_v_max : hint_range(0.15, 1.05, 0.01) = 1.0;
uniform float cut_neckline_v_min : hint_range(0.0, 0.65, 0.01) = 0.0;
uniform float cut_slit_depth_l : hint_range(0.0, 0.80, 0.01) = 0.0;
uniform float cut_slit_depth_r : hint_range(0.0, 0.80, 0.01) = 0.0;
uniform float cut_slit_angle_u : hint_range(0.05, 0.45, 0.01) = 0.20;
uniform float cut_asymmetry : hint_range(-0.45, 0.45, 0.01) = 0.0;
uniform float cut_scallop_amp : hint_range(0.0, 0.15, 0.005) = 0.0;
uniform float cut_scallop_freq : hint_range(2.0, 24.0, 1.0) = 10.0;
uniform float cut_edge_trim_width : hint_range(0.0, 0.09, 0.002) = 0.026;
uniform float custom_shape_flare : hint_range(-0.40, 0.80, 0.01) = 0.0;

uniform bool use_custom_uploaded_tex = false;
uniform sampler2D custom_uploaded_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec2 custom_uv_scale = vec2(1.0, 1.0);
uniform vec2 custom_uv_offset = vec2(0.0, 0.0);
uniform float custom_uv_rot : hint_range(-3.14159, 3.14159, 0.01) = 0.0;
uniform bool custom_uploaded_as_dye_mask = false;
uniform float custom_uploaded_blend : hint_range(0.0, 1.0, 0.01) = 1.0;

uniform bool use_custom_paint_overlay = false;
uniform sampler2D custom_paint_rgba_tex : source_color, filter_linear_mipmap, repeat_disable, hint_default_transparent;
uniform sampler2D custom_cutout_border_tex : filter_linear, repeat_disable, hint_default_white;

varying vec2 v_uv;
varying vec3 v_local_pos;
varying float v_uv2_trim;
varying float v_filigree;

vec2 transform_custom_uv(vec2 base_uv, vec2 sc, vec2 off, float rot_rad) {
	vec2 centered = base_uv - vec2(0.5);
	float cr = cos(rot_rad);
	float sr = sin(rot_rad);
	vec2 rot_p = vec2(centered.x * cr - centered.y * sr, centered.x * sr + centered.y * cr);
	return (rot_p + vec2(0.5)) * sc + off;
}

float eval_couture_parametric_cut(vec2 uv, bool flip_v, out float out_trim_band) {
	out_trim_band = 0.0;
	if (!use_parametric_cut) {
		return 1.0;
	}
	float v_norm = flip_v ? (1.0 - clamp(uv.y, 0.0, 1.0)) : clamp(uv.y, 0.0, 1.0);
	float sc_wave = (cut_scallop_amp > 0.0005) ? (cut_scallop_amp * abs(sin(uv.x * 3.14159265 * cut_scallop_freq))) : 0.0;
	float asym_off = cut_asymmetry * cos((uv.x - 0.5) * 6.2831853);
	float eff_max = clamp(cut_hem_v_max + asym_off - sc_wave, 0.14, 1.05);
	float eff_min = clamp(cut_neckline_v_min + sc_wave * 0.45, -0.05, 0.78);
	if (v_norm > eff_max || v_norm < eff_min) {
		return -1.0;
	}
	float edge_dist = min(
		(cut_hem_v_max < 0.995 || cut_scallop_amp > 0.001 || abs(cut_asymmetry) > 0.005) ? (eff_max - v_norm) : 9.0,
		(cut_neckline_v_min > 0.005) ? (v_norm - eff_min) : 9.0
	);
	if (cut_slit_depth_l > 0.005) {
		float top_l = eff_max - cut_slit_depth_l;
		if (v_norm > top_l) {
			float t_l = clamp((v_norm - top_l) / max(cut_slit_depth_l, 0.01), 0.0, 1.0);
			float hw_l = mix(0.003, 0.048, t_l);
			float du_l = abs(uv.x - cut_slit_angle_u);
			if (du_l < hw_l) return -1.0;
			edge_dist = min(edge_dist, (du_l - hw_l) * 1.45);
		}
	}
	if (cut_slit_depth_r > 0.005) {
		float top_r = eff_max - cut_slit_depth_r;
		if (v_norm > top_r) {
			float t_r = clamp((v_norm - top_r) / max(cut_slit_depth_r, 0.01), 0.0, 1.0);
			float hw_r = mix(0.003, 0.048, t_r);
			float du_r = abs(uv.x - (1.0 - cut_slit_angle_u));
			if (du_r < hw_r) return -1.0;
			edge_dist = min(edge_dist, (du_r - hw_r) * 1.45);
		}
	}
	if (cut_edge_trim_width > 0.001 && edge_dist < cut_edge_trim_width) {
		out_trim_band = 1.0 - smoothstep(cut_edge_trim_width * 0.45, cut_edge_trim_width, edge_dist);
	}
	return 1.0;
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

void vertex() {
	v_uv = UV;
	v_local_pos = VERTEX;
	v_uv2_trim = invert_uv2_y ? (1.0 - clamp(UV2.y, 0.0, 1.0)) : clamp(UV2.y, 0.0, 1.0);
	if (cloth_lattice_blend > 0.001 && abs(CUSTOM0.z) > 0.001) {
		vec3 lat_p;
		vec3 lat_n;
		eval_cloth_lattice(CUSTOM0, CUSTOM1, lat_p, lat_n);
		float bw = clamp(abs(CUSTOM0.z) * cloth_lattice_blend, 0.0, 1.0);
		VERTEX = mix(VERTEX, lat_p, bw);
		NORMAL = normalize(mix(NORMAL, lat_n, bw));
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
	if (abs(custom_shape_flare) > 0.001) {
		float fl_v = invert_flutter_v ? (1.0 - clamp(UV.y, 0.0, 1.0)) : clamp(UV.y, 0.0, 1.0);
		vec2 r_xz = VERTEX.xz;
		float r_len = length(r_xz);
		if (r_len > 0.002) {
			VERTEX.xz += (r_xz / r_len) * (pow(fl_v, 1.25) * custom_shape_flare * 0.14);
		}
	}
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float param_cut_trim = 0.0;
	if (use_parametric_cut) {
		if (eval_couture_parametric_cut(UV, invert_flutter_v, param_cut_trim) < 0.0) {
			discard;
		}
	}
	vec4 custom_cut_b = vec4(1.0, 0.0, 0.0, 0.0);
	if (use_custom_paint_overlay) {
		custom_cut_b = texture(custom_cutout_border_tex, UV);
		if (custom_cut_b.r < 0.45) {
			discard;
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
			if (v_local_pos.y >= occluded_mid_top_profile.x && v_local_pos.y <= y_top_az - 0.006) {
				discard;
			}
		}
	}
	vec3 col = primary_color.rgb;
	if (use_uv2_palette) {
		col = mix(primary_color.rgb, secondary_color.rgb, clamp(UV2.x, 0.0, 1.0));
		col = mix(col, trim_color.rgb, v_uv2_trim);
	}

	float fil_m = 0.0;
	float lace_a = 1.0;
	if (use_couture_atlas) {
		vec4 c_fl = texture(couture_filigree_lace_tex, UV * couture_uv_scale);
		fil_m = clamp(c_fl.r * filigree_intensity, 0.0, 1.0);
		if (fil_m > 0.01) {
			col = mix(col, trim_color.rgb * 1.08, fil_m);
		}
		if (is_lace_mode) {
			// Silky translucent tulle mesh (0.28) + crisp opaque floral Chantilly lace motifs (0.94)
			lace_a = mix(0.24, 0.94, smoothstep(0.28, 0.72, c_fl.b));
		} else {
			// Delicate rose-damask pearlescent veil sheen
			col = mix(col, col * 1.12 + vec3(0.05, 0.03, 0.04), c_fl.g * 0.45);
		}
	}
	v_filigree = fil_m;

	if (use_custom_uploaded_tex && custom_uploaded_blend > 0.001) {
		vec2 uuv = transform_custom_uv(UV, custom_uv_scale, custom_uv_offset, custom_uv_rot);
		vec4 up_s = texture(custom_uploaded_tex, uuv);
		vec3 up_col = up_s.rgb;
		if (custom_uploaded_as_dye_mask) {
			float lum_u = dot(up_s.rgb, vec3(0.299, 0.587, 0.114));
			up_col = mix(primary_color.rgb, mix(secondary_color.rgb, trim_color.rgb, smoothstep(0.55, 0.88, lum_u)), smoothstep(0.18, 0.55, lum_u));
		}
		col = mix(col, up_col, clamp(up_s.a * custom_uploaded_blend, 0.0, 1.0));
	}
	float extra_trim_a = max(param_cut_trim, custom_cut_b.g);
	if (use_custom_paint_overlay) {
		vec4 pt_s = texture(custom_paint_rgba_tex, UV);
		if (pt_s.a > 0.004) {
			col = mix(col, pt_s.rgb, clamp(pt_s.a, 0.0, 1.0));
			extra_trim_a = max(extra_trim_a, pt_s.a * 0.65);
		}
		if (custom_cut_b.g > 0.01) {
			col = mix(col, trim_color.rgb * 1.08, clamp(custom_cut_b.g, 0.0, 1.0));
		}
	}
	if (param_cut_trim > 0.005) {
		col = mix(col, trim_color.rgb * 1.06, clamp(param_cut_trim, 0.0, 1.0));
	}

	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.85);
	float alpha_out = is_lace_mode
		? clamp(max(lace_a, max(max(v_uv2_trim, extra_trim_a), fil_m)), 0.16, 1.0)
		: clamp(base_opacity + fres * fresnel_opacity_boost + max(v_uv2_trim, extra_trim_a) * 0.55 + fil_m * 0.55, 0.15, 0.98);

	// Soft pearlescent rim lift on translucent organza folds
	col = mix(col, mix(col * 1.25 + vec3(0.08), backlight_rim_color.rgb, 0.45), fres * 0.52);

	if (layer_contact_strength > 0.001 && layer_contact_bands.w > 0.5) {
		float c_occ = 0.0;
		if (layer_contact_bands.w < 1.5) {
			if (layer_contact_bands.x > 0.01) {
				float dy_sk = layer_contact_bands.x - v_local_pos.y;
				c_occ = max(c_occ, smoothstep(-0.014, 0.008, dy_sk) * (1.0 - smoothstep(0.012, 0.058, dy_sk)) * 0.56);
			}
		} else if (layer_contact_bands.w < 2.5) {
			if (layer_contact_bands.y > 0.01) {
				float dy_top = v_local_pos.y - layer_contact_bands.y;
				c_occ = max(c_occ, smoothstep(-0.008, 0.004, dy_top) * (1.0 - smoothstep(0.006, 0.036, dy_top)) * 0.52);
			}
			if (layer_contact_bands.z > 0.001) {
				float dx_lap = abs(v_local_pos.x) - layer_contact_bands.z;
				c_occ = max(c_occ, smoothstep(-0.026, 0.004, dx_lap) * (1.0 - smoothstep(0.010, 0.042, dx_lap)) * smoothstep(0.92, 1.02, v_local_pos.y) * 0.48);
			}
		} else {
			if (layer_contact_bands.x > 0.01) {
				float dy_waist = layer_contact_bands.x - v_local_pos.y;
				c_occ = max(c_occ, smoothstep(-0.010, 0.006, dy_waist) * (1.0 - smoothstep(0.008, 0.044, dy_waist)) * 0.54);
			}
			if (layer_contact_bands.z > 0.001) {
				float coat_flank = smoothstep(layer_contact_bands.z - 0.015, layer_contact_bands.z + 0.028, abs(v_local_pos.x)) * smoothstep(-0.08, 0.03, v_local_pos.z);
				c_occ = max(c_occ, coat_flank * 0.36);
			}
		}
		col = mix(col, col * vec3(0.42, 0.34, 0.54), clamp(c_occ * layer_contact_strength, 0.0, 0.72));
	}

	ALBEDO = col;
	ALPHA = alpha_out;
	ROUGHNESS = 0.42;
	METALLIC = 0.0;
}

void light() {
	vec3 n_side = NORMAL;
	float ndotl = dot(n_side, LIGHT);
	float eff_thresh = (g_anime_shader_style == 4) ? (cel_threshold + 0.26) : cel_threshold;
	float eff_soft = (g_anime_shader_style == 1 || g_anime_shader_style == 4) ? 0.006 : ((g_anime_shader_style == 3) ? 0.12 : cel_softness);
	if (g_anime_shader_style == 3) {
		ndotl += eval_watercolor_brush_wave(v_local_pos) * 0.12;
	}
	float cel = smoothstep(eff_thresh - eff_soft, eff_thresh + eff_soft, ndotl);
	float lit = cel * smoothstep(0.15, 0.80, ATTENUATION);
	vec3 sh_tint = (g_anime_shader_style == 4) ? vec3(0.32, 0.26, 0.72) : shadow_color.rgb;
	float sh_scale = (g_anime_shader_style == 4) ? 0.56 : ((g_anime_shader_style == 3) ? 0.88 : 0.78);
	vec3 sh_col = ALBEDO * mix(vec3(1.0), sh_tint * sh_scale, clamp(shadow_depth, 0.2, 1.2));
	float alb_luma_tr = dot(ALBEDO, vec3(0.2126, 0.7152, 0.0722));
	float dark_tr = (1.0 - smoothstep(0.006, 0.095, alb_luma_tr)) * dark_dye_fold_lift;
	vec3 lit_tr = ALBEDO * (1.06 + 0.26 * dark_tr) + vec3(0.014, 0.012, 0.022) * dark_tr;
	vec3 final_tr = mix(sh_col, lit_tr, lit);
	if (g_anime_shader_style == 2) {
		float mid_tr = smoothstep(cel_threshold - 0.16 - 0.02, cel_threshold - 0.16 + 0.02, ndotl);
		final_tr = mix(sh_col, mix(sh_col, ALBEDO * vec3(1.06, 0.84, 0.86), 0.55), mid_tr);
		final_tr = mix(final_tr, lit_tr, lit);
	}
	final_tr = apply_anime_halftone_shadow(final_tr, sh_col, lit, 1.0, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
	// Translucent forward-scattered backlight glow through gossamer organza
	float back_trans = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 2.2) * 0.35;
	DIFFUSE_LIGHT += (final_tr + ALBEDO * back_trans) * LIGHT_COLOR;

	// Dual-band Gold MatCap on brooch/trim/filigree OR pearlescent silk sheen on organza
	if (v_uv2_trim > 0.45 || v_filigree > 0.35) {
		if (g_anime_shader_style == 1 || g_anime_shader_style == 4) {
			SPECULAR_LIGHT += eval_sakuga_metal_bands(n_side, VIEW, trim_color.rgb * 1.15) * LIGHT_COLOR;
		} else {
			float g1 = smoothstep(0.42, 0.54, n_side.x * 0.42 + n_side.y * 0.78);
			float g2 = smoothstep(0.72, 0.84, n_side.x * 0.32 + n_side.y * 0.88);
			vec3 gold_c = mix(trim_color.rgb * 1.15, vec3(1.0, 0.98, 0.90), g2);
			SPECULAR_LIGHT += gold_c * LIGHT_COLOR * (g1 * 0.48 + g2 * 0.88);
		}
	} else {
		float rim_f = pow(1.0 - clamp(dot(n_side, VIEW), 0.0, 1.0), 2.4);
		float rim_mult = (g_anime_shader_style == 4) ? 1.45 : ((g_anime_shader_style == 3) ? 0.65 : 1.0);
		SPECULAR_LIGHT += backlight_rim_color.rgb * LIGHT_COLOR * (rim_f * (backlight_rim_intensity + pearl_sheen_intensity * 0.55) * rim_mult);
	}
}
