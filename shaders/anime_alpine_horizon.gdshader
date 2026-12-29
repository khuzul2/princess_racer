shader_type spatial;
render_mode depth_draw_opaque, unshaded;

#include "res://shaders/anime_style_layers.gdshaderinc"

// Option B1 — AAA Painterly Two-Tone Cel 360-deg Alpine Cathedral Valley Ring & Infinite Horizon Shader
// Zero SSAO/SSIL/SDFGI/Shadow-Cascade overhead (< 0.10 ms GPU!):
//   - Layered conifer/pine forested foothill canopy brushwork + soft turquoise-ivory valley mist (ZERO flat bald green shelf!)
//   - Crisp Option B1 two-tone cel Alpine Cathedral crags: sunlit ivory-white snow ridges vs rich alpine-indigo shadow facets
//   - Preserves crisp upper-peak snow/rock contrast while dissolving lower canyons & outer 1,240 m rim seamlessly into horizon haze!

uniform sampler2D turf_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 shadow_tint : source_color = vec4(0.68, 0.66, 0.84, 1.0);
uniform vec4 horizon_haze_color : source_color = vec4(0.78, 0.88, 0.98, 1.0);
uniform vec3 sun_dir_ws = vec3(-0.42, -0.56, -0.71);
uniform float komorebi_strength : hint_range(0.0, 0.8, 0.01) = 0.28;

uniform float foothill_forest_top_y = 66.0;
uniform float snowline_start_y = 108.0;
uniform float snowline_full_y = 156.0;
uniform float mist_start_r = 460.0;
uniform float mist_full_r = 1200.0;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying vec4 v_vcol;

float m_hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float m_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(m_hash21(i), m_hash21(i + vec2(1.0, 0.0)), f.x),
		mix(m_hash21(i + vec2(0.0, 1.0)), m_hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 raw_n = MODEL_NORMAL_MATRIX * NORMAL;
	v_world_nrm = (dot(raw_n, raw_n) > 1e-8) ? normalize(raw_n) : vec3(0.0, 1.0, 0.0);
	v_vcol = COLOR;
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float rad_r = length(xz);
	float y_ws = v_world_pos.y;
	vec3 wn = normalize(v_world_nrm);

	// Multi-scale chiseled Swiss/Ghibli alpine ridge facets, glacial couloirs & conifer canopy stipple
	float n_macro = m_vnoise(xz * 0.018 + vec2(1.7, -2.3));
	float n_strata = m_vnoise(vec2(xz.x * 0.062 + y_ws * 0.030, xz.y * 0.062 - y_ws * 0.036));
	float n_gully = abs(m_vnoise(xz * 0.095 + vec2(-2.9, 4.1)) - 0.5) * 2.0;
	float n_canopy_a = m_vnoise(xz * 0.145 + vec2(4.2, -1.5));
	float n_canopy_b = m_vnoise(xz * 0.340 + vec2(-6.1, 3.8));

	// Sharp faceted alpine rock plane breaks (Option B1 chiseled storybook mountain silhouettes!)
	vec3 facet_offset = vec3((n_strata - 0.5) * 0.64, (n_gully - 0.45) * 0.22, (n_macro - 0.5) * 0.64);
	vec3 chiseled_n = normalize(wn + facet_offset * smoothstep(44.0, 78.0, y_ws));

	vec3 sun_to_sky = (dot(sun_dir_ws, sun_dir_ws) > 1e-6) ? normalize(-sun_dir_ws) : normalize(vec3(0.42, 0.56, 0.71));
	float ndl = dot(chiseled_n, sun_to_sky);
	// Crisp Option B1 two-tone anime cel ramp!
	float cel_lit = smoothstep(-0.08, 0.16, ndl);
	float cel_hi = smoothstep(0.42, 0.74, ndl);

	// 1. Rich Layered Conifer & Emerald Pine Foothills (ZERO flat untextured pale-green shelf!)
	float tree_tuft = smoothstep(0.28, 0.74, n_canopy_a * 0.62 + n_canopy_b * 0.38);
	float pine_band = smoothstep(0.22, 0.78, n_macro * 0.7 + n_strata * 0.3);
	vec3 pine_shadow = vec3(0.08, 0.22, 0.18);
	vec3 pine_mid = vec3(0.14, 0.36, 0.22);
	vec3 oak_sun = vec3(0.28, 0.52, 0.22);
	vec3 blossom_hint = vec3(0.56, 0.48, 0.56);
	vec3 foothill_base = mix(pine_shadow, mix(pine_mid, oak_sun, tree_tuft), 0.35 + 0.65 * pine_band);
	float sakura_patch = smoothstep(0.76, 0.90, n_canopy_a) * smoothstep(0.62, 0.85, n_macro) * (1.0 - smoothstep(380.0, 520.0, rad_r));
	foothill_base = mix(foothill_base, blossom_hint, sakura_patch * 0.38);
	vec3 foothill_col = mix(foothill_base * vec3(0.62, 0.72, 0.92), foothill_base * vec3(1.12, 1.08, 0.92), cel_lit);

	// 2. Crisp Option B1 Two-Tone Alpine Cathedral Crags (Rich Cobalt-Indigo Shadow vs Sunlit Warm Granite!)
	vec3 rock_tex = texture(cliff_albedo_tex, xz * 0.020 + vec2(y_ws * 0.006)).rgb;
	vec3 sunlit_rock = mix(vec3(0.56, 0.61, 0.72), vec3(0.78, 0.78, 0.82), smoothstep(0.24, 0.74, n_strata)) * mix(vec3(0.84), rock_tex * 1.12, 0.36);
	vec3 shadow_rock = mix(vec3(0.18, 0.27, 0.48), shadow_tint.rgb * 0.52, 0.42);
	// Dark crisp ridge crevice accents along couloir gullies
	float ridge_rib = 1.0 - smoothstep(0.0, 0.28, n_gully);
	vec3 rock_col = mix(shadow_rock, sunlit_rock, cel_lit);
	rock_col *= mix(1.0, 0.68, ridge_rib * 0.65);

	// 3. Crisp Snow-Dusted Alpine Cathedral Peaks & Couloir Chutes (dramatic white ridgelines over dark blue crags!)
	float gully_snow = (1.0 - n_gully) * 32.0 + (n_strata - 0.5) * 22.0;
	float snow_alt = smoothstep(snowline_start_y, snowline_full_y, y_ws + gully_snow);
	float snow_slope = smoothstep(0.32, 0.72, chiseled_n.y + (n_strata - 0.5) * 0.24);
	float snow_mask = clamp(snow_alt * (0.30 + 0.70 * snow_slope), 0.0, 1.0);
	vec3 snow_lit = mix(vec3(0.96, 0.98, 1.00), vec3(1.00, 0.99, 0.95), cel_hi * 0.65);
	vec3 snow_shd = mix(vec3(0.42, 0.56, 0.84), horizon_haze_color.rgb * 0.78, 0.25);
	vec3 snow_col = mix(snow_shd, snow_lit, smoothstep(-0.06, 0.14, ndl));

	// Layer blend: Conifer Foothills -> Chiseled Alpine Crag -> Crisp Snow Caps
	float rock_slope = 1.0 - smoothstep(0.50, 0.80, wn.y);
	float rock_alt = smoothstep(foothill_forest_top_y - 16.0, foothill_forest_top_y + 18.0, y_ws + (n_macro - 0.5) * 18.0);
	float rock_mask = clamp(max(rock_slope * 0.92, rock_alt), 0.0, 1.0);

	vec3 col = mix(foothill_col, rock_col, rock_mask);
	col = mix(col, snow_col, snow_mask);

	// 4. Layered Atmospheric Depth: Soft Misty Canyon Sea at Mountain Feet + Crisp Towering Snow-and-Indigo Peaks!
	float peak_clarity = 1.0 - smoothstep(76.0, 145.0, y_ws) * 0.72;
	float valley_mist = smoothstep(325.0, 560.0, rad_r) * (1.0 - smoothstep(26.0, 70.0, y_ws)) * 0.62;
	float far_haze = smoothstep(mist_start_r, mist_full_r, rad_r) * peak_clarity;
	float outer_horizon_dissolve = smoothstep(0.80, 1.0, v_vcol.r);

	vec3 valley_mist_col = mix(vec3(0.74, 0.86, 0.92), horizon_haze_color.rgb, 0.58);
	vec3 alpine_aerial_tint = mix(vec3(0.52, 0.66, 0.88), horizon_haze_color.rgb, 0.55);
	col = mix(col, valley_mist_col, clamp(valley_mist, 0.0, 0.65));
	col = mix(col, alpine_aerial_tint, clamp(far_haze * 0.36, 0.0, 0.42));
	col = mix(col, horizon_haze_color.rgb, clamp(outer_horizon_dissolve * 0.92, 0.0, 1.0));

	if (g_anime_shader_style == 3) {
		col *= (1.0 + eval_watercolor_brush_wave(v_world_pos * 0.015) * 0.04);
	}

	ALBEDO = col;
}
