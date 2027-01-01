shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

// AAA 3D Parallax Anime Eye Iris Shader (6 Authentic Anime Eye Layers)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform sampler2D iris_mask_tex : filter_linear, repeat_disable, hint_default_black;

uniform vec4 iris_top_color : source_color = vec4(0.28, 0.14, 0.09, 1.0);
uniform vec4 iris_bottom_color : source_color = vec4(0.84, 0.56, 0.26, 1.0);
uniform vec4 pupil_color : source_color = vec4(0.07, 0.04, 0.06, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
// 0: Classic Royal, 1: Starry Sparkle, 2: Cat-Slit, 3: Soft Blossom, 4: Mystic Rings, 5: Retro Cel
uniform int iris_style : hint_range(0, 5, 1) = 0;

// Exact glTF UV centers & radii (cu, cv, ru, rv) synced from uv_masks_bake_report.json
uniform vec4 left_iris_uv = vec4(0.74972, 0.49268, 0.15365, 0.32062);
uniform vec4 right_iris_uv = vec4(0.25028, 0.49268, 0.15365, 0.32062);
uniform float parallax_depth : hint_range(0.0, 0.08, 0.002) = 0.010;
uniform float iris_radius_scale : hint_range(0.55, 1.35, 0.01) = 1.0;
// An animal's eye: an even iris that darkens towards its rim, without fibres and jewel ring (0 = the style as it is).
uniform float clean_iris : hint_range(0.0, 1.0, 0.01) = 0.0;
// Half width and half height of its pupil: equal = round, narrow = slit.
uniform vec2 clean_pupil = vec2(0.34, 0.34);
// Place (x, y) and size of the light in it: a low lid hides the usual one.
uniform vec3 clean_light = vec3(-0.32, -0.34, 0.27);
// How much the clean iris darkens from its lower rim up into the shade of a brow (0 = evenly towards its rim).
uniform float clean_shade : hint_range(0.0, 1.0, 0.01) = 0.0;
// The small lights at the lower and the rear rim (1 = as on the princess)
uniform float small_lights : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform vec3 white_color = vec3(0.93, 0.92, 0.95); // around the iris, linear; horses have it dark
uniform vec3 white_shade = vec3(0.70, 0.66, 0.78); // the same under the upper lid

float star4_shape(vec2 p, float size) {
	vec2 q = abs(p) / max(size, 0.001);
	float d = pow(q.x, 0.62) + pow(q.y, 0.62);
	return smoothstep(1.05, 0.65, d);
}

float heart_shape(vec2 p, float size) {
	vec2 q = p / max(size, 0.001);
	q.y = -q.y - 0.15;
	float a = q.x * q.x + q.y * q.y - 1.0;
	float f = a * a * a - q.x * q.x * q.y * q.y * q.y;
	return smoothstep(0.15, -0.15, f);
}

void fragment() {
	vec4 base_tex = texture(albedo_tex, UV);

	// Select left or right eye island parameters cleanly
	float d_left = length((UV - left_iris_uv.xy) / max(left_iris_uv.zw, vec2(0.01)));
	float d_right = length((UV - right_iris_uv.xy) / max(right_iris_uv.zw, vec2(0.01)));
	vec4 eye_uv = (d_left <= d_right) ? left_iris_uv : right_iris_uv;
	vec2 center = eye_uv.xy;
	vec2 radius = max(eye_uv.zw, vec2(0.01));

	// Cornea-surface normalized coordinates p in [-1..+1] scaled by iris_radius_scale (supports Fierce Sanpaku!)
	vec2 eff_radius = radius * clamp(iris_radius_scale, 0.55, 1.35);
	vec2 p_cornea = (UV - center) / eff_radius;
	// Subtle medial convergence (+3.2% toward nose bridge on each eye) for natural direct eye contact
	float eye_side = (d_left <= d_right) ? -1.0 : 1.0;
	vec2 medial_shift = vec2(eye_side * 0.032, 0.0);

	// Subtle tangent-space view parallax (~0.040 max) preserving glassy depth without wall-eye drift
	vec2 view_ts = vec2(dot(VIEW, TANGENT), dot(VIEW, BINORMAL));
	float r_cornea = length(p_cornea);
	if (r_cornea > 1.02 && clean_iris < 0.5) {
		// Outside scaled-down iris (e.g. Sanpaku): reveal clean ivory sclera with upper-lid cast shadow
		float sc_lid = smoothstep(-0.08, -0.58, (UV.y - center.y) / radius.y);
		ALBEDO = mix(white_color, white_shade, sc_lid * 0.85);
		ALPHA = base_tex.a;
		ALPHA_SCISSOR_THRESHOLD = 0.38;
	} else {
	float bowl_depth = clamp(1.0 - r_cornea * r_cornea, 0.0, 1.0);
	vec2 p_inner = (p_cornea - medial_shift) - view_ts * (parallax_depth * 4.0 * bowl_depth);
	vec2 uv_parallax = clamp(center + p_inner * radius, vec2(0.001), vec2(0.999));

	vec4 m = texture(iris_mask_tex, uv_parallax);
	float r = length(p_inner);
	float ang = atan(p_inner.y, p_inner.x);

	// Layer 2: Deep saturated upper iris hood vs luminous glowing lower U-crescent
	float vertical_t = clamp(p_inner.y * 0.5 + 0.5, 0.0, 1.0);
	float crescent_arc = smoothstep(0.12, 0.78, p_inner.y) * smoothstep(0.95, 0.45, r) * smoothstep(0.24, 0.52, r);
	float grad_w = clamp(mix(vertical_t, m.r, 0.45), 0.0, 1.0);

	vec3 deep_hood = iris_top_color.rgb * 0.28;
	vec3 mid_jewel = mix(iris_top_color.rgb * 0.85, iris_bottom_color.rgb, 0.54);
	vec3 glow_crescent = iris_bottom_color.rgb * 1.52 + vec3(0.08);

	vec3 col = mix(deep_hood, mid_jewel, smoothstep(0.12, 0.58, grad_w));
	col = mix(col, glow_crescent, clamp(smoothstep(0.50, 0.92, grad_w) * 0.65 + crescent_arc * 0.75, 0.0, 1.0));

	// Layer 3: Radial anime iris fibers + bright inner pupil-collar jewel ring
	float radial_fibers = 0.5 + 0.5 * sin(ang * 26.0 + sin(ang * 6.0) * 0.6);
	float fiber_band = smoothstep(0.26, 0.40, r) * smoothstep(0.86, 0.58, r);
	float inner_collar = smoothstep(0.42, 0.33, r) * smoothstep(0.24, 0.31, r);
	float fiber_signal = clamp(max(m.b, radial_fibers * fiber_band * 0.65), 0.0, 1.0);

	vec3 fiber_tint = mix(iris_bottom_color.rgb * 1.25, highlight_color.rgb, 0.25);
	col = mix(col, fiber_tint, fiber_signal * 0.38);
	col += iris_bottom_color.rgb * inner_collar * 0.42;

	// Style-specific pupil & crystalline iris motifs
	float pupil_mask = smoothstep(0.30, 0.23, r);
	if (iris_style == 2) {
		// Cat-Slit: sharp vertical elliptical slit pupil + intense lower jewel glow
		float slit_x = smoothstep(0.14, 0.06, abs(p_inner.x));
		float slit_y = smoothstep(0.64, 0.28, abs(p_inner.y));
		pupil_mask = max(slit_x * slit_y, smoothstep(0.16, 0.10, r));
		col += iris_bottom_color.rgb * crescent_arc * 0.32;
	} else if (iris_style == 1) {
		// Starry Sparkle: luminous crystalline ring around pupil
		float star_ring = smoothstep(0.56, 0.42, r) * smoothstep(0.30, 0.40, r) * (0.5 + 0.5 * cos(ang * 12.0));
		col = mix(col, mix(iris_bottom_color.rgb * 1.45, highlight_color.rgb, 0.50), star_ring * 0.55);
	} else if (iris_style == 3) {
		// Soft Blossom: dreamy pastel floral mid-glow & soft heart center tint
		vec3 petal_glow = mix(iris_bottom_color.rgb, vec3(1.0, 0.88, 0.94), 0.38);
		col = mix(col, petal_glow, inner_collar * 0.55 + crescent_arc * 0.25);
		pupil_mask *= 0.82;
	} else if (iris_style == 4) {
		// Mystic Concentric Rings: crisp glowing arcane rings radiating from pupil
		float ring1 = smoothstep(0.055, 0.015, abs(r - 0.46));
		float ring2 = smoothstep(0.048, 0.015, abs(r - 0.68));
		vec3 mystic_glow = mix(iris_bottom_color.rgb * 1.45, highlight_color.rgb, 0.45);
		col = mix(col, mystic_glow, clamp((ring1 + ring2) * 0.78, 0.0, 1.0));
	} else if (iris_style == 5) {
		// Clean Retro Cel: sharp 2-band classic 90s anime cel iris with bold dark pupil
		col = mix(iris_top_color.rgb * 0.52, iris_bottom_color.rgb * 1.15, step(0.08, p_inner.y));
		pupil_mask = smoothstep(0.36, 0.31, r);
	}

	if (clean_iris > 0.0) {
		float even_t = smoothstep(0.30, 0.82, r + 0.22 * smoothstep(0.10, -0.60, p_inner.y));
		even_t = mix(even_t, smoothstep(0.50, -0.62, p_inner.y), clean_shade);
		vec3 even = mix(iris_bottom_color.rgb, iris_top_color.rgb, even_t);
		col = mix(col, even, clean_iris);
		vec2 p_at = p_inner / clean_pupil;
		float slit = smoothstep(1.12, 0.84, abs(p_at.x) / max(1.0 - p_at.y * p_at.y, 0.02)); // runs out into a point above and below
		pupil_mask = mix(pupil_mask, clean_pupil.x < 0.5 * clean_pupil.y ? slit : smoothstep(1.10, 0.92, length(p_at)), clean_iris);
	}

	// Crisp dark center pupil (with subtle tinted depth)
	vec3 dark_pupil = mix(pupil_color.rgb, iris_top_color.rgb * 0.14, 0.25 * (1.0 - clean_iris));
	col = mix(col, dark_pupil, pupil_mask * mix(0.95, 1.0, clean_iris));

	// Layer 1: Thick crisp dark outer Limbal Ring (thickened toward top hood)
	float limbal_inner = mix(0.81, 0.72, smoothstep(0.15, -0.55, p_inner.y));
	float limbal_ring = smoothstep(limbal_inner - 0.04, limbal_inner + 0.05, r);
	float limbal_combined = clamp(max(limbal_ring, m.g * smoothstep(0.62, 0.82, r)), 0.0, 1.0);
	vec3 limbal_col = mix(pupil_color.rgb, iris_top_color.rgb * 0.18, 0.30 * (1.0 - clean_shade));
	col = mix(col, limbal_col, limbal_combined * mix(0.94, 1.0, clean_shade));

	// Layer 4: Upper Eyelid Cast Shadow across top 35% of iris
	float lid_shadow = smoothstep(-0.08, -0.56, p_cornea.y);
	col *= mix(vec3(1.0), vec3(0.46, 0.42, 0.56), lid_shadow * 0.78);

	// Layer 6: Subtle cornea fresnel gloss (before catchlights)
	float cornea_fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.2);
	col += highlight_color.rgb * cornea_fresnel * 0.16 * (1.0 - lid_shadow * 0.5) * (1.0 - clean_shade);

	// Layer 5: Razor-Sharp Analytical Vector Cornea Catchlights (UN-SHADOWED on top!)
	// Large glossy upper-left pure-white oval catchlight (~25% boosted) overlapping pupil/limbal edge
	vec2 hl1_p = (p_cornea - vec2(-0.32, -0.34)) / vec2(0.30, 0.24);
	float hl1 = smoothstep(1.08, 0.74, length(hl1_p));
	if (clean_iris > 0.0) {
		hl1 = mix(hl1, smoothstep(1.08, 0.74, length((p_cornea - clean_light.xy) / (clean_light.z * vec2(1.12, 0.88)))), clean_iris);
	}
	// Crisp lower-right counter-sparkle dot
	vec2 hl2_p = (p_cornea - vec2(0.36, 0.36)) / vec2(0.11, 0.11);
	float hl2 = smoothstep(1.08, 0.70, length(hl2_p));
	// Tiny secondary micro-pinpoint upper-right + 2 lower-rim micro-starlight pinpoints
	vec2 hl3_p = (p_cornea - vec2(0.28, -0.40)) / vec2(0.065, 0.065);
	float hl3 = smoothstep(1.08, 0.70, length(hl3_p));
	float hl_star_l = smoothstep(0.044, 0.022, length(p_cornea - vec2(-0.18, 0.54)));
	float hl_star_r = smoothstep(0.044, 0.022, length(p_cornea - vec2(0.15, 0.58)));

	float catchlight = max(hl1, max(max(hl2 * 0.92, hl3 * 0.78), max(hl_star_l, hl_star_r) * 0.96) * small_lights);
	catchlight = max(catchlight, m.a * 0.75 * (1.0 - clean_iris));

	// Style-specific signature catchlight motif
	if (iris_style == 1) {
		float star_hl = star4_shape(p_cornea - vec2(0.32, 0.34), 0.24);
		catchlight = max(catchlight, star_hl * 0.96);
	} else if (iris_style == 3) {
		float heart_hl = heart_shape(p_cornea - vec2(0.32, 0.30), 0.14);
		catchlight = max(catchlight, heart_hl * 0.92);
	}

	col = mix(col, highlight_color.rgb * 1.08, clamp(catchlight, 0.0, 1.0));

	ALBEDO = col;
	ALPHA = base_tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	}
}
