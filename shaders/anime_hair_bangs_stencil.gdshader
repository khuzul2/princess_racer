shader_type spatial;
// Opaque Hair_Bangs pass: writes stencil reference 1 so anime_eye_brow_stencil.gdshader
// can reveal brows/lashes softly behind hair bangs in Forward+.
render_mode cull_disabled, depth_draw_opaque, diffuse_toon, specular_toon;
stencil_mode write, compare_always, 1;

#include "res://shaders/anime_style_layers.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform bool use_hair_flow = false;
uniform sampler2D hair_flow_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 hair_root_color : source_color = vec4(0.45, 0.25, 0.14, 1.0);
uniform vec4 hair_tip_color : source_color = vec4(0.86, 0.62, 0.34, 1.0);
uniform vec4 hair_sheen_color : source_color = vec4(1.0, 0.96, 0.90, 1.0);
uniform float hair_sheen_intensity : hint_range(0.0, 1.5, 0.01) = 0.28;
uniform float hair_sheen_band_v : hint_range(0.05, 0.85, 0.01) = 0.34;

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
uniform float hair_wave_amp = 0.0;
uniform float hair_wave_k = 8.0;
uniform float hair_wave_omega = 11.0;
uniform float hair_wave_time = 0.0;
uniform vec3 hair_wind_local = vec3(0.0, 0.0, 0.0);

varying vec2 v_uv;
varying vec3 v_world_pos;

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
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	vec3 col = tex.rgb * mix(hair_root_color.rgb, hair_tip_color.rgb, clamp(UV.y, 0.0, 1.0));
	if (use_hair_flow) {
		vec4 hflow = texture(hair_flow_tex, vec2(fract(UV.x * 0.42), clamp(UV.y, 0.0, 1.0)));
		col *= mix(0.90, 1.03, hflow.r);
		col *= mix(0.84, 1.0, hflow.b);
		col = mix(col, hair_root_color.rgb * 0.48, clamp(hflow.a * 0.12, 0.0, 0.16));
	}
	ALBEDO = col * (FRONT_FACING ? 1.0 : 0.72);
	ROUGHNESS = 0.85;
	METALLIC = 0.0;
	SPECULAR = 0.04;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float eff_thresh = (g_anime_shader_style == 4) ? (cel_threshold + 0.28) : cel_threshold;
	float eff_soft = (g_anime_shader_style == 1 || g_anime_shader_style == 4) ? 0.005 : ((g_anime_shader_style == 3) ? 0.11 : cel_softness);
	float cel_lit = smoothstep(eff_thresh - eff_soft, eff_thresh + eff_soft, ndotl);
	if (dapple_intensity > 0.001) {
		vec2 gobo = eval_komorebi_gobo(v_world_pos, dapple_offset);
		float front_side = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
		float dapple_lit = clamp(cel_lit * gobo.x + gobo.y * (1.0 - cel_lit) * 0.96 * front_side, 0.0, 1.0);
		cel_lit = mix(cel_lit, dapple_lit, dapple_intensity);
	}
	float lit_factor = cel_lit * smoothstep(0.25, 0.75, ATTENUATION);
	vec3 env_sh = (g_anime_shader_style == 4) ? vec3(0.38, 0.32, 0.68) : ((g_anime_shader_style == 3) ? mix(shadow_color.rgb, vec3(0.86, 0.88, 0.96), 0.35) : shadow_color.rgb);
	vec3 adj_shadow = clamp(mix(vec3(1.0), env_sh, shadow_depth * ((g_anime_shader_style == 4) ? 1.25 : 1.0)), vec3(0.12), vec3(1.0));
	vec3 hair_diff = ALBEDO * mix(adj_shadow, vec3(1.0), lit_factor);
	if (g_anime_shader_style == 2) {
		float mid_h = smoothstep(cel_threshold - 0.16 - 0.018, cel_threshold - 0.16 + 0.018, ndotl) * smoothstep(0.25, 0.75, ATTENUATION);
		hair_diff = mix(ALBEDO * adj_shadow, ALBEDO * mix(adj_shadow, vec3(1.06, 0.85, 0.84), 0.52), mid_h);
		hair_diff = mix(hair_diff, ALBEDO * 1.04, lit_factor);
	}
	hair_diff = apply_anime_halftone_shadow(hair_diff, ALBEDO * adj_shadow, lit_factor, 1.0, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
	DIFFUSE_LIGHT += hair_diff * LIGHT_COLOR * 0.86;

	if (backlight_rim_intensity > 0.001) {
		bool crisp_h = (g_anime_shader_style == 1 || g_anime_shader_style == 4);
		float fres = crisp_h
			? smoothstep(0.66, 0.70, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0))
			: smoothstep(0.46, 0.84, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		float back_gate = clamp(max(lit_factor, smoothstep(-0.35, 0.45, -dot(VIEW, LIGHT)) * smoothstep(-0.65, 0.35, dot(NORMAL, LIGHT))), 0.0, 1.0);
		float rim_m = (g_anime_shader_style == 4) ? 1.85 : ((g_anime_shader_style == 3) ? 0.65 : 1.35);
		SPECULAR_LIGHT += mix(ALBEDO * 1.35 + vec3(0.12), backlight_rim_color.rgb, 0.72) * LIGHT_COLOR * (fres * back_gate * backlight_rim_intensity * rim_m);
	}

	if (hair_sheen_intensity > 0.001) {
		vec4 hflow = use_hair_flow ? texture(hair_flow_tex, vec2(fract(v_uv.x * 0.42), clamp(v_uv.y, 0.0, 1.0))) : vec4(0.85, 0.5, 1.0, 0.0);
		float view_elev = clamp(VIEW.y, -0.45, 0.45);
		float ring_y = hair_sheen_band_v + (hflow.g - 0.5) * 0.032 + 0.08 * view_elev;
		float tip_fade = 1.0 - smoothstep(0.62, 0.80, v_uv.y);
		bool crisp_hs = (g_anime_shader_style == 1 || g_anime_shader_style == 4);
		float main_hl = crisp_hs
			? (smoothstep(0.024, 0.020, abs(v_uv.y - ring_y)) * step(0.26, hflow.r))
			: (smoothstep(0.038, 0.014, abs(v_uv.y - ring_y)) * smoothstep(0.20, 0.42, hflow.r));
		float sub_hl = crisp_hs
			? (smoothstep(0.010, 0.007, abs(v_uv.y - (ring_y + 0.052))) * 0.65)
			: (smoothstep(0.018, 0.006, abs(v_uv.y - (ring_y + 0.056))) * 0.24);
		float hl_band = clamp(max(main_hl, sub_hl), 0.0, 1.0) * tip_fade;
		vec3 half_vec = normalize(LIGHT + VIEW);
		float spec_gate = crisp_hs
			? smoothstep(0.68, 0.72, clamp(dot(NORMAL, half_vec), 0.0, 1.0))
			: smoothstep(0.55, 0.86, clamp(dot(NORMAL, half_vec), 0.0, 1.0));
		float style_hm = (g_anime_shader_style == 3) ? 0.50 : (crisp_hs ? 1.35 : 1.0);
		vec3 tinted_sheen = mix(max(ALBEDO, vec3(0.10, 0.09, 0.16)) * 1.38 + hair_tip_color.rgb * 0.22, hair_sheen_color.rgb, crisp_hs ? 0.42 : 0.16);
		SPECULAR_LIGHT += tinted_sheen * LIGHT_COLOR * (hl_band * spec_gate * lit_factor * hair_sheen_intensity * style_hm);
	}
}
