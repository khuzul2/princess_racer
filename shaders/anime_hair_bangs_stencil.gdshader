shader_type spatial;
// Opaque Hair_Bangs pass: writes stencil reference 1 so anime_eye_brow_stencil.gdshader
// can reveal brows/lashes softly behind hair bangs in Forward+, while maintaining 100%
// pixel-for-pixel diffuse, rim, hat-clamp, Alt HR2 M-ridge fleck & accent-streak parity with anime_toon_uber.gdshader.
render_mode cull_disabled, depth_draw_opaque, diffuse_toon, specular_toon, ambient_light_disabled;
stencil_mode write, compare_always, 1;

#include "res://shaders/anime_style_layers.gdshaderinc"
#include "res://shaders/painted_hair.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform bool use_hair_flow = false;
uniform sampler2D hair_flow_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 hair_root_color : source_color = vec4(0.45, 0.25, 0.14, 1.0);
uniform vec4 hair_tip_color : source_color = vec4(0.86, 0.62, 0.34, 1.0);
uniform vec4 hair_trim_color : source_color = vec4(0.86, 0.22, 0.36, 1.0);
uniform int hair_accent_mode : hint_range(0, 3, 1) = 0;
uniform bool use_head_space_angel_ring = true;
uniform vec4 hair_sheen_color : source_color = vec4(1.0, 0.96, 0.90, 1.0);
uniform float hair_sheen_intensity : hint_range(0.0, 1.5, 0.01) = 0.28;
uniform float hair_sheen_band_v : hint_range(0.05, 0.85, 0.01) = 0.34;

uniform float hat_crown_compress : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float hat_brim_y_local : hint_range(-0.05, 0.25, 0.002) = 0.065;
uniform float hat_crown_radius : hint_range(0.05, 0.16, 0.002) = 0.098;

uniform float cel_threshold : hint_range(-0.5, 0.8, 0.01) = 0.06;
uniform float cel_softness : hint_range(0.001, 0.25, 0.005) = 0.022;
uniform vec4 shadow_color : source_color = vec4(0.76, 0.64, 0.72, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.96, 0.90, 1.0);
uniform float rim_power : hint_range(1.0, 12.0, 0.1) = 4.2;
uniform float rim_intensity : hint_range(0.0, 1.5, 0.01) = 0.22;
uniform float backlight_rim_intensity : hint_range(0.0, 2.0, 0.01) = 0.28;
uniform vec4 backlight_rim_color : source_color = vec4(1.0, 0.93, 0.82, 1.0);
uniform float shadow_depth : hint_range(0.2, 1.4, 0.01) = 1.0;
uniform float dapple_intensity : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float dapple_offset : hint_range(-1.0, 1.0, 0.01) = 0.0;
uniform bool theatrical_twilight_mode = false;
uniform float form_wrap_strength : hint_range(0.0, 1.0, 0.01) = 0.26;
uniform vec4 hemi_sky_color : source_color = vec4(0.82, 0.90, 1.0, 1.0);
uniform vec4 hemi_ground_color : source_color = vec4(0.42, 0.36, 0.62, 1.0);
uniform float hemi_strength : hint_range(0.0, 1.0, 0.01) = 0.28;

uniform float hair_wave_amp = 0.0;
uniform float hair_wave_k = 8.0;
uniform float hair_wave_omega = 11.0;
uniform float hair_wave_time = 0.0;
uniform vec3 hair_wind_local = vec3(0.0, 0.0, 0.0);

varying vec2 v_uv;
varying vec3 v_local_pos;
varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_hair_c0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-5;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

vec3 compute_anime_chromatic_shadow(vec3 alb, vec3 env_shadow_tint, float sat_boost, float val_scale) {
	vec3 hsv = rgb2hsv(max(alb, vec3(0.002)));
	vec3 env_hsv = rgb2hsv(max(env_shadow_tint, vec3(0.01)));
	float target_cool_h = (env_hsv.y > 0.08) ? env_hsv.x : 0.64;
	float dh_c = fract(target_cool_h - hsv.x + 0.5) - 0.5;
	if (hsv.y < 0.14) {
		hsv.x = target_cool_h;
		hsv.y = clamp(hsv.y + sat_boost * 1.15, 0.16, 0.42);
	} else {
		float max_shift = 0.055;
		hsv.x = fract(hsv.x + clamp(dh_c, -max_shift, max_shift));
		hsv.y = clamp(hsv.y + sat_boost, 0.0, 0.92);
	}
	float v_floor = min(0.08, hsv.z * 0.58);
	hsv.z = clamp(hsv.z * val_scale, max(0.0025, v_floor), 0.94);
	return hsv2rgb(hsv);
}

vec2 eval_komorebi_gobo(vec3 wp, float d_off) {
	vec2 p = vec2(wp.x, wp.y - 1.44 + d_off * 0.35);
	float ca = 0.848048;
	float sa = 0.529919;
	vec2 d = vec2(p.x * ca - p.y * sa, p.x * sa + p.y * ca);
	float main_beam = 1.0 - smoothstep(0.042, 0.068, abs(d.y - 0.015));
	float sec_beam = 1.0 - smoothstep(0.048, 0.078, abs(d.y + 0.235));
	float hi_beam = 1.0 - smoothstep(0.036, 0.064, abs(d.y - 0.275));
	float leaf_wave = 0.5 + 0.30 * sin(d.x * 11.5 + d.y * 4.5) + 0.20 * cos(d.x * 21.0 - d.y * 15.0);
	float leaf_dapple = smoothstep(0.36, 0.56, leaf_wave);
	float beam_mask = smoothstep(0.38, 0.52, max(main_beam * (0.78 + 0.22 * leaf_wave), max(sec_beam * 0.88, hi_beam * 0.82) * (0.65 + 0.35 * leaf_wave)));
	return vec2(leaf_dapple, beam_mask);
}

void vertex() {
	v_uv = UV;
	v_local_pos = VERTEX;
	v_hair_c0 = CUSTOM0;
	if (hat_crown_compress > 0.001) {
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
	if (hair_wave_amp > 0.0001 && CUSTOM0.y > 0.001) {
		float hw_flex = clamp(CUSTOM0.y, 0.0, 1.0);
		float hw_phi = CUSTOM0.x;
		float hw_v = clamp(UV.y, 0.0, 1.0);
		float hw_ph = hair_wave_k * hw_v - hair_wave_omega * hair_wave_time + hw_phi;
		float hw_s1 = sin(hw_ph);
		float hw_s2 = cos(hw_ph * 1.55 + hw_phi * 1.7);
		float hw_wmag = length(hair_wind_local);
		float hw_env = clamp(hw_wmag / 14.0, 0.0, 1.35) * hw_flex;
		vec3 hw_lat = normalize(cross(NORMAL, vec3(0.0, 1.0, 0.0)) + vec3(0.0001, 0.0, 0.0));
		VERTEX += (NORMAL * hw_s1 * 0.68 + hw_lat * hw_s2 * 0.58) * (hair_wave_amp * hw_env);
	}
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec4 tex = texture(albedo_tex, UV);
	vec3 col = tex.rgb * mix(hair_root_color.rgb, hair_tip_color.rgb, clamp(UV.y, 0.0, 1.0));
	if (hair_accent_mode > 0) {
		float streak_w = 0.0;
		if (hair_accent_mode == 1) {
			streak_w = smoothstep(0.44, 0.86, UV.y) * smoothstep(0.095, -0.025, v_local_pos.y);
		} else if (hair_accent_mode == 2) {
			streak_w = clamp(v_hair_c0.z, 0.0, 1.0) * smoothstep(0.06, 0.28, UV.y);
		} else if (hair_accent_mode == 3) {
			float temple_x = smoothstep(0.050, 0.068, abs(v_local_pos.x));
			float front_z = smoothstep(0.032, -0.012, v_local_pos.z);
			float below_crown = smoothstep(0.072, 0.015, v_local_pos.y);
			streak_w = temple_x * front_z * below_crown * smoothstep(0.05, 0.24, UV.y);
		}
		vec3 streak_rgb = tex.rgb * hair_trim_color.rgb * mix(0.88, 1.06, clamp(UV.y, 0.0, 1.0));
		col = mix(col, streak_rgb, clamp(streak_w * 0.92, 0.0, 0.94));
	}
	if (use_hair_flow) {
		vec4 hflow = texture(hair_flow_tex, vec2(fract(UV.x * 0.42), clamp(UV.y, 0.0, 1.0)));
		col *= mix(0.90, 1.03, hflow.r);
		col *= mix(0.84, 1.0, hflow.b);
		float v_groove = 1.0 - smoothstep(0.015, 0.085, abs(abs(UV.x - 0.5) - 0.16));
		col *= (1.0 - 0.055 * v_groove * smoothstep(0.05, 0.35, UV.y));
		col = mix(col, hair_root_color.rgb * 0.48, clamp(hflow.a * 0.12, 0.0, 0.16));
	}
	if (!FRONT_FACING) {
		col *= 0.72;
	}
	if (theatrical_twilight_mode) {
		float luma_tw = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(luma_tw), col, 0.85);
	}
	ALBEDO = col;
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
	SPECULAR = 0.04;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	vec3 hair_c = vec3(0.0); // the painted colour of her hair, see painted_hair.gdshaderinc
	bool hair_sun = painted_hair && g_anime_shader_style == 0 && LIGHT_IS_DIRECTIONAL && dot(LIGHT_COLOR, LUMA) > 0.001 && SPECULAR_LIGHT == vec3(0.0);
	float lit_factor = 0.0;
	float atten_band = 1.0;
	vec3 w_norm = normalize(v_world_normal);
	if (dot((VIEW_MATRIX * vec4(w_norm, 0.0)).xyz, NORMAL) < 0.0) {
		w_norm = -w_norm;
	}

	if (painted_hair && g_anime_shader_style == 0) {
		// into SPECULAR_LIGHT, because Godot multiplies DIFFUSE_LIGHT by ALBEDO once more
		if (hair_sun) {
			lit_factor = hair_lit(ndotl, ATTENUATION, cel_threshold);
			vec3 in_shade = mix(vec3(1.0), HAIR_SHADE, clamp(shadow_depth, 0.0, 1.1));
			float depth = hair_depth(ALBEDO, hair_root_color.rgb, hair_tip_color.rgb, v_hair_c0, v_uv.x);
			float glow = hair_glow(v_hair_c0.y, ndotl, dot(-LIGHT, VIEW));
			hair_c = hair_paint(ALBEDO, depth, in_shade, lit_factor, ndotl, dot(NORMAL, VIEW), w_norm.y, backlight_rim_intensity * (theatrical_twilight_mode ? 2.4 : 1.5), glow, LIGHT_COLOR);
			hair_c = apply_anime_halftone_shadow(hair_c, hair_c * mix(1.0, 0.4, lit_factor), lit_factor, 1.0, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
			SPECULAR_LIGHT += light_for_picture(hair_c);
		} else if (dot(LIGHT_COLOR, LUMA) > 0.001) { // a light too dim for a sun must not take its place, a negative one is left out
			SPECULAR_LIGHT += hair_lamp(ALBEDO, LIGHT_COLOR, ATTENUATION, ndotl);
		}
	} else if (g_anime_shader_style == 1) {
		atten_band = smoothstep(0.40, 0.46, ATTENUATION);
		float cut_s1 = cel_threshold + 0.06;
		float cel_s1 = smoothstep(cut_s1 - 0.003, cut_s1 + 0.003, ndotl);
		if (dapple_intensity > 0.001) {
			vec2 gobo1 = eval_komorebi_gobo(v_world_pos, dapple_offset);
			float front1 = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
			cel_s1 = mix(cel_s1, clamp(cel_s1 * gobo1.x + gobo1.y * (1.0 - cel_s1) * 0.96 * front1, 0.0, 1.0), dapple_intensity);
		}
		lit_factor = cel_s1 * atten_band;
		float val_s1 = clamp(mix(0.88, 0.31, shadow_depth), 0.12, 0.90);
		vec3 sh_s1 = compute_anime_chromatic_shadow(ALBEDO, vec3(0.52, 0.38, 0.68), 0.36, val_s1);
		vec3 lit_s1 = ALBEDO * vec3(1.05, 1.01, 0.93);
		vec3 final_s1 = apply_anime_halftone_shadow(mix(sh_s1, lit_s1, lit_factor), sh_s1, lit_factor, 1.0, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
		DIFFUSE_LIGHT += final_s1 * LIGHT_COLOR * 0.97;
		if (backlight_rim_intensity > 0.001) {
			float rim_s1 = smoothstep(0.66, 0.685, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
			float opp_s1 = smoothstep(-0.10, 0.35, dot(NORMAL, -LIGHT));
			float sh_g1 = clamp(1.0 - lit_factor * 0.82, 0.0, 1.0);
			SPECULAR_LIGHT += vec3(1.0, 0.96, 0.82) * LIGHT_COLOR * (rim_s1 * opp_s1 * sh_g1 * backlight_rim_intensity * 1.45);
		}
	} else if (g_anime_shader_style == 2) {
		atten_band = smoothstep(0.20, 0.76, ATTENUATION);
		float t_mid2 = cel_threshold - 0.22;
		float t_hi2 = cel_threshold + 0.22;
		float band_mid2 = smoothstep(t_mid2 - 0.015, t_mid2 + 0.015, ndotl) * atten_band;
		float band_lit2 = smoothstep(t_hi2 - 0.015, t_hi2 + 0.015, ndotl) * atten_band;
		if (dapple_intensity > 0.001) {
			vec2 gobo2 = eval_komorebi_gobo(v_world_pos, dapple_offset);
			float front2 = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
			band_lit2 = mix(band_lit2, clamp(band_lit2 * gobo2.x + gobo2.y * (1.0 - band_lit2) * 0.96 * front2, 0.0, 1.0), dapple_intensity);
			band_mid2 = max(band_mid2, band_lit2);
		}
		lit_factor = mix(band_mid2 * 0.50, 1.0, band_lit2);
		float up_t2 = clamp(w_norm.y * 0.5 + 0.5, 0.0, 1.0);
		float core_val2 = clamp(mix(0.90, 0.44, shadow_depth), 0.16, 0.94);
		vec3 sh_cool2 = compute_anime_chromatic_shadow(ALBEDO, vec3(0.38, 0.52, 0.98), 0.34, core_val2);
		vec3 warm_mid2 = mix(
			compute_anime_chromatic_shadow(ALBEDO, vec3(1.0, 0.42, 0.44), 0.36, clamp(core_val2 + 0.24, 0.34, 0.94)),
			ALBEDO * vec3(1.10, 0.78, 0.76),
			0.52
		);
		vec3 lit_s2 = ALBEDO * vec3(1.06, 1.06, 1.09) * mix(vec3(1.0), hemi_sky_color.rgb, hemi_strength * 0.20 * up_t2);
		vec3 final_s2 = mix(sh_cool2, warm_mid2, band_mid2);
		final_s2 = mix(final_s2, lit_s2, band_lit2);
		final_s2 = apply_anime_halftone_shadow(final_s2, sh_cool2, lit_factor, 1.0, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
		DIFFUSE_LIGHT += final_s2 * LIGHT_COLOR * 0.97;
		if (backlight_rim_intensity > 0.001) {
			float fres_j = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.8);
			float rim_j = smoothstep(0.28, 0.68, fres_j);
			float side_w = mix(0.42, 1.45, clamp(1.0 - band_lit2 * 0.75, 0.0, 1.0));
			vec3 jewel_rim = mix(ALBEDO * 1.25 + vec3(0.22, 0.38, 0.62), backlight_rim_color.rgb, 0.48);
			SPECULAR_LIGHT += jewel_rim * LIGHT_COLOR * (rim_j * side_w * backlight_rim_intensity * 1.40);
		}
	} else if (g_anime_shader_style == 3) {
		atten_band = smoothstep(0.05, 0.92, ATTENUATION);
		float brush_w = eval_watercolor_brush_wave(v_local_pos);
		float ndotl_wc = ndotl + brush_w * 0.22;
		float wc_soft = max(cel_softness, 0.145);
		float cel_wc = smoothstep(cel_threshold - 0.02 - wc_soft, cel_threshold - 0.02 + wc_soft, ndotl_wc);
		if (dapple_intensity > 0.001) {
			vec2 gobo3 = eval_komorebi_gobo(v_world_pos, dapple_offset);
			float front3 = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
			cel_wc = mix(cel_wc, clamp(cel_wc * gobo3.x + gobo3.y * (1.0 - cel_wc) * 0.96 * front3, 0.0, 1.0), dapple_intensity);
		}
		lit_factor = cel_wc * atten_band;
		float up_t3 = clamp(w_norm.y * 0.5 + 0.5, 0.0, 1.0);
		float half_wc = clamp(ndotl * 0.5 + 0.5, 0.0, 1.0);
		float d_val3 = clamp(mix(0.94, 0.64, shadow_depth), 0.30, 0.96);
		float v_val3 = clamp(mix(0.90, 0.54, shadow_depth), 0.26, 0.93);
		vec3 sh_d3 = compute_anime_chromatic_shadow(ALBEDO, vec3(0.56, 0.78, 0.96), 0.20, d_val3);
		vec3 sh_v3 = compute_anime_chromatic_shadow(ALBEDO, vec3(0.58, 0.74, 0.62), 0.22, v_val3);
		vec3 sh_wc = mix(sh_v3, sh_d3, smoothstep(0.10, 0.90, up_t3)) * (0.94 + brush_w * 0.11);
		sh_wc = mix(sh_wc, vec3(0.95, 0.93, 0.88), 0.14);
		vec3 lit_wc = (ALBEDO * mix(0.94, 1.04, half_wc)) * vec3(1.03, 0.99, 0.92) + vec3(0.024, 0.018, 0.010);
		vec3 final_wc = mix(sh_wc, lit_wc, lit_factor);
		float pigment_fringe = pow(clamp(lit_factor * (1.0 - lit_factor) * 4.0, 0.0, 1.0), 1.35);
		vec3 fringe_col = compute_anime_chromatic_shadow(ALBEDO, vec3(0.78, 0.40, 0.66), 0.34, d_val3 * 0.76);
		final_wc = mix(final_wc, fringe_col, clamp(pigment_fringe * 0.64, 0.0, 0.64));
		final_wc = apply_anime_halftone_shadow(final_wc, sh_wc, lit_factor, 1.0, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
		DIFFUSE_LIGHT += final_wc * LIGHT_COLOR * 0.98;
		if (backlight_rim_intensity > 0.001) {
			float rim_wc = smoothstep(0.42, 0.90, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
			float sh_g3 = clamp(1.0 - lit_factor * 0.60, 0.0, 1.0);
			SPECULAR_LIGHT += vec3(1.0, 0.96, 0.88) * LIGHT_COLOR * (rim_wc * sh_g3 * backlight_rim_intensity * 0.45);
		}
	} else if (g_anime_shader_style == 4) {
		atten_band = smoothstep(0.30, 0.58, ATTENUATION);
		float cut_s4 = cel_threshold + 0.32;
		float cel_s4 = smoothstep(cut_s4 - 0.006, cut_s4 + 0.006, ndotl);
		if (dapple_intensity > 0.001) {
			vec2 gobo4 = eval_komorebi_gobo(v_world_pos, dapple_offset);
			float front4 = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
			cel_s4 = mix(cel_s4, clamp(cel_s4 * gobo4.x + gobo4.y * (1.0 - cel_s4) * 0.96 * front4, 0.0, 1.0), dapple_intensity);
		}
		lit_factor = cel_s4 * atten_band;
		vec3 drama_env = vec3(0.22, 0.18, 0.74);
		float val_s4 = clamp(mix(0.80, 0.22, clamp(shadow_depth, 0.2, 1.15)), 0.08, 0.86);
		vec3 sh_s4 = compute_anime_chromatic_shadow(ALBEDO, drama_env, 0.46, val_s4);
		vec3 final_s4 = mix(sh_s4, ALBEDO * 1.11, lit_factor);
		final_s4 = apply_anime_halftone_shadow(final_s4, sh_s4, lit_factor, 1.0, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
		DIFFUSE_LIGHT += final_s4 * LIGHT_COLOR * 0.96;
		if (backlight_rim_intensity > 0.001) {
			float rim_s4 = smoothstep(0.56, 0.595, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
			float opp_s4 = smoothstep(-0.28, 0.42, dot(NORMAL, -LIGHT));
			float sh_g4 = clamp(1.0 - lit_factor * 0.65, 0.0, 1.0);
			vec3 hdr_rim4 = mix(backlight_rim_color.rgb, vec3(1.0, 0.82, 0.40), 0.52) * 1.60;
			SPECULAR_LIGHT += hdr_rim4 * LIGHT_COLOR * (rim_s4 * opp_s4 * sh_g4 * backlight_rim_intensity * 1.90);
		}
	} else if (!theatrical_twilight_mode) {
		atten_band = smoothstep(0.20, 0.74, ATTENUATION);
		float cel_step = smoothstep(cel_threshold - cel_softness, cel_threshold + cel_softness, ndotl);
		if (dapple_intensity > 0.001) {
			vec2 gobo = eval_komorebi_gobo(v_world_pos, dapple_offset);
			float front_side = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
			cel_step = mix(cel_step, clamp(cel_step * gobo.x + gobo.y * (1.0 - cel_step) * 0.96 * front_side, 0.0, 1.0), dapple_intensity);
		}
		float half_lam = clamp(ndotl * 0.5 + 0.5, 0.0, 1.0);
		float up_t = clamp(w_norm.y * 0.5 + 0.5, 0.0, 1.0);
		lit_factor = cel_step * atten_band;
		float lit_sculpt = mix(1.0, mix(0.82, 1.08, smoothstep(0.32, 0.96, half_lam)), clamp(form_wrap_strength / 0.28, 0.0, 1.0));
		vec3 lit_rgb = ALBEDO * lit_sculpt * mix(vec3(1.0), hemi_sky_color.rgb, hemi_strength * 0.16 * up_t);
		float dorsal_val = clamp(mix(0.92, 0.48, shadow_depth), 0.16, 0.94);
		float ventral_val = clamp(mix(0.88, 0.34, shadow_depth), 0.12, 0.90);
		vec3 sh_dorsal = compute_anime_chromatic_shadow(ALBEDO, shadow_color.rgb, 0.24, dorsal_val);
		vec3 sh_ventral = compute_anime_chromatic_shadow(ALBEDO, hemi_ground_color.rgb, 0.28, ventral_val);
		vec3 sh_rgb = mix(sh_ventral, sh_dorsal, smoothstep(0.14, 0.86, up_t)) * mix(0.76, 1.0, atten_band);
		vec3 final_c = apply_anime_halftone_shadow(mix(sh_rgb, lit_rgb, lit_factor), sh_rgb, lit_factor, 1.0, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
		DIFFUSE_LIGHT += final_c * LIGHT_COLOR * 0.97;
		if (backlight_rim_intensity > 0.001) {
			float rim_fres = smoothstep(0.55, 0.78, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
			float opp_side = smoothstep(-0.22, 0.50, dot(NORMAL, -LIGHT));
			float up_gate = smoothstep(-0.35, 0.35, w_norm.y + 0.25);
			float sh_gate = clamp(1.0 - lit_factor * 0.72, 0.0, 1.0);
			SPECULAR_LIGHT += mix(ALBEDO * 1.25 + vec3(0.14), backlight_rim_color.rgb, 0.78) * LIGHT_COLOR * (rim_fres * opp_side * up_gate * sh_gate * backlight_rim_intensity * 1.35 * 1.28);
		}
	} else {
		atten_band = smoothstep(0.22, 0.72, ATTENUATION);
		float cel_step = smoothstep(0.28 - 0.025, 0.28 + 0.025, ndotl);
		if (dapple_intensity > 0.001) {
			vec2 gobo = eval_komorebi_gobo(v_world_pos, dapple_offset);
			float front_side = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
			cel_step = mix(cel_step, clamp(cel_step * gobo.x + gobo.y * (1.0 - cel_step) * 0.96 * front_side, 0.0, 1.0), dapple_intensity);
		}
		lit_factor = cel_step * atten_band;
		vec3 indigo_env = vec3(0.24, 0.28, 0.72);
		float tw_val = clamp(mix(0.86, 0.38, clamp(shadow_depth, 0.0, 1.08)), 0.32, 0.90);
		vec3 sh_col = compute_anime_chromatic_shadow(ALBEDO, indigo_env, 0.32, tw_val);
		vec3 base_hsv = rgb2hsv(max(ALBEDO, vec3(0.002)));
		if (base_hsv.y < 0.15) {
			vec3 sh_hsv = rgb2hsv(max(sh_col, vec3(0.002)));
			sh_hsv.x = rgb2hsv(indigo_env).x;
			sh_hsv.y = max(sh_hsv.y, 0.32);
			sh_hsv.z = max(sh_hsv.z, min(0.36, max(0.006, base_hsv.z * 0.72)));
			sh_col = hsv2rgb(sh_hsv);
		}
		sh_col *= mix(0.80, 1.0, atten_band);
		vec3 final_c = apply_anime_halftone_shadow(mix(sh_col, ALBEDO * 1.04, lit_factor), sh_col, lit_factor, 1.0, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
		DIFFUSE_LIGHT += final_c * LIGHT_COLOR * 0.94;
		if (backlight_rim_intensity > 0.001) {
			float rim_fres = smoothstep(0.48, 0.74, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
			float opp_side = smoothstep(-0.30, 0.45, dot(NORMAL, -LIGHT));
			float sh_gate = clamp(1.0 - lit_factor * 0.64, 0.0, 1.0);
			vec3 hdr_rim = mix(backlight_rim_color.rgb, vec3(1.0, 0.82, 0.46), 0.45) * 1.45;
			SPECULAR_LIGHT += hdr_rim * LIGHT_COLOR * (rim_fres * opp_side * sh_gate * backlight_rim_intensity * 1.75);
		}
	}

	if (hair_sheen_intensity > 0.001) {
		vec4 hflow = use_hair_flow ? texture(hair_flow_tex, vec2(fract(v_uv.x * 0.42), clamp(v_uv.y, 0.0, 1.0))) : vec4(0.85, 0.5, 1.0, 0.0);
		float view_elev = clamp(VIEW.y, -0.45, 0.45);
		bool crisp_hs = (g_anime_shader_style == 1 || g_anime_shader_style == 4);
		float hl_band = 0.0;
		if (use_head_space_angel_ring) {
			float lock_stagger = sin(v_hair_c0.x * 1.7 + 0.6) * 0.011;
			float ax_u = abs(v_uv.x - 0.5);
			float m_crest = 1.0 - smoothstep(0.02, 0.24, ax_u);
			float m_lobe = 1.0 - smoothstep(0.02, 0.16, abs(ax_u - 0.31));
			float m_groove = 1.0 - smoothstep(0.01, 0.075, abs(ax_u - 0.16));
			float ridge_mask = clamp(max(m_crest, m_lobe * 0.88) * (1.0 - 0.72 * m_groove), 0.0, 1.0);
			float crown_y = 0.076 - 0.038 * view_elev + lock_stagger + (hflow.g - 0.5) * 0.014 + (m_crest - 0.45 * m_groove) * 0.009;
			float crown_gate = smoothstep(-0.045, 0.012, v_local_pos.y) * (1.0 - smoothstep(0.142, 0.182, v_local_pos.y));
			float dy_c = abs(v_local_pos.y - crown_y);
			float main_c = crisp_hs
				? (smoothstep(0.016, 0.012, dy_c) * step(0.24, hflow.r * (0.55 + 0.55 * ridge_mask)))
				: (smoothstep(0.026, 0.008, dy_c) * smoothstep(0.14, 0.42, hflow.r) * mix(0.42, 1.08, ridge_mask));
			float sub_c = crisp_hs
				? (smoothstep(0.008, 0.005, abs(v_local_pos.y - (crown_y - 0.028))) * 0.62 * ridge_mask)
				: (smoothstep(0.014, 0.004, abs(v_local_pos.y - (crown_y - 0.030))) * 0.28 * ridge_mask);
			float lower_flow = (1.0 - smoothstep(-0.035, 0.025, v_local_pos.y)) * (1.0 - smoothstep(0.76, 0.94, v_uv.y));
			float lower_crest = ridge_mask * smoothstep(0.26, 0.58, hflow.r) * 0.24 * lower_flow;
			hl_band = clamp(max(main_c, sub_c) * crown_gate + lower_crest, 0.0, 1.0);
		} else {
			float ring_y = hair_sheen_band_v + (hflow.g - 0.5) * 0.032 + 0.08 * view_elev;
			float tip_fade = 1.0 - smoothstep(0.62, 0.80, v_uv.y);
			float main_hl = crisp_hs
				? (smoothstep(0.024, 0.020, abs(v_uv.y - ring_y)) * step(0.26, hflow.r))
				: (smoothstep(0.038, 0.014, abs(v_uv.y - ring_y)) * smoothstep(0.20, 0.42, hflow.r));
			float sub_hl = crisp_hs
				? (smoothstep(0.010, 0.007, abs(v_uv.y - (ring_y + 0.052))) * 0.65)
				: (smoothstep(0.018, 0.006, abs(v_uv.y - (ring_y + 0.056))) * 0.24);
			hl_band = clamp(max(main_hl, sub_hl), 0.0, 1.0) * tip_fade;
		}
		vec3 half_vec = LIGHT + VIEW;
		half_vec = dot(half_vec, half_vec) > 0.000001 ? normalize(half_vec) : vec3(0.0); // no shine when the sun stands exactly behind her
		float spec_gate = crisp_hs
			? smoothstep(0.66, 0.71, clamp(dot(NORMAL, half_vec), 0.0, 1.0))
			: smoothstep(0.50, 0.84, clamp(dot(NORMAL, half_vec), 0.0, 1.0));
		float style_hm = (g_anime_shader_style == 3) ? 0.50 : (crisp_hs ? 1.35 : 1.05);
		if (painted_hair && g_anime_shader_style == 0) {
			if (hair_sun) {
				float shine = hl_band * mix(0.5 * smoothstep(0.5, 0.9, dot(NORMAL, VIEW)), spec_gate, lit_factor);
				SPECULAR_LIGHT += light_for_picture(hair_shine(hair_c, ALBEDO, LIGHT_COLOR * mix(0.25, 1.0, lit_factor), shine)) - light_for_picture(hair_c);
			}
			hl_band = 0.0;
		}
		vec3 tinted_sheen = mix(max(ALBEDO, vec3(0.10, 0.09, 0.16)) * 1.38 + hair_tip_color.rgb * 0.22, hair_sheen_color.rgb, crisp_hs ? 0.42 : 0.18);
		SPECULAR_LIGHT += tinted_sheen * LIGHT_COLOR * (hl_band * spec_gate * clamp(lit_factor, 0.0, 1.0) * hair_sheen_intensity * style_hm);
	}
}
