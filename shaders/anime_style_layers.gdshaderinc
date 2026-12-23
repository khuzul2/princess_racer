// Shared 3-Layer Composable Anime Shading Globals & Helpers
// Layer 1: g_anime_shader_style  (0=Royal Atelier, 1=90s Sakuga, 2=Modern, 3=Watercolor, 4=Dramatic)
// Layer 2: g_anime_halftone_mode (0=No Halftone, 1=Manga Halftone, 2=Manga Hatch) + g_anime_halftone_strength (0.0..1.0) + g_anime_halftone_scale (0.25..2.0)
// Layer 3: g_anime_outline_mode  (0=Off, 1=Iro-Trace Colored Ink, 2=Classic Dark Genga Ink, 3=Bold Comic Sobel Ink) + g_anime_outline_strength

global uniform int g_anime_shader_style;
global uniform int g_anime_halftone_mode;
global uniform float g_anime_halftone_strength;
global uniform float g_anime_halftone_scale;
global uniform int g_anime_outline_mode;
global uniform float g_anime_outline_strength;

// Object-local multi-octave organic brush breakup for Style 3 (Watercolor) — zero world-space swimming!
float eval_watercolor_brush_wave(vec3 local_pos) {
	vec3 p1 = local_pos * 17.0;
	vec3 p2 = local_pos * 39.0;
	float w1 = sin(p1.x + p1.y * 1.35 + cos(p1.z * 1.2)) * 0.56;
	float w2 = cos(p2.y - p2.x * 0.85 + sin(p2.z * 1.4)) * 0.29;
	float w3 = sin((local_pos.x + local_pos.y + local_pos.z) * 74.0) * 0.15;
	return (w1 + w2 + w3);
}

// Style 1 (90s Sakuga): Classic Saint Seiya / 90s OVA multi-band reflection-vector metallic cel stripes
vec3 eval_sakuga_metal_bands(vec3 normal_vs, vec3 view_vs, vec3 base_metal_rgb) {
	vec3 refl_v = reflect(-view_vs, normal_vs);
	float diag = refl_v.x * 0.56 + refl_v.y * 0.83;
	float bar_core = smoothstep(0.62, 0.65, diag) * (1.0 - smoothstep(0.84, 0.87, diag));
	float bar_sec = smoothstep(0.18, 0.21, diag) * (1.0 - smoothstep(0.40, 0.43, diag));
	float bar_dark = smoothstep(-0.38, -0.34, diag) * (1.0 - smoothstep(-0.04, 0.00, diag));
	vec3 c = base_metal_rgb * (1.0 - bar_dark * 0.48);
	c = mix(c, base_metal_rgb * 1.48 + vec3(0.20, 0.15, 0.06), bar_sec);
	c = mix(c, vec3(1.0, 0.99, 0.92), bar_core);
	return c * (0.38 + bar_sec * 0.72 + bar_core * 1.25);
}

// Loop-safe analytic screen-space anti-aliased Manga Halftone (dots) & Manga Hatch (cross-hatching).
// Preserves 100% of vibrant player dye chroma and automatically protects inner Face SDF features (eyes, nose, lips).
vec3 apply_anime_halftone_shadow(
	vec3 shaded_rgb,
	vec3 deep_shadow_rgb,
	float lit_factor,
	float ao_factor,
	vec2 frag_xy,
	vec2 vp_size,
	bool is_face,
	vec2 face_uv
) {
	if (g_anime_halftone_mode <= 0 || g_anime_halftone_strength <= 0.001) {
		return shaded_rgb;
	}
	// Allow tapered dots/strokes to feather gracefully across the shadow terminator (lit_factor < 0.70)
	float tone_w = clamp(1.0 - (lit_factor / 0.70), 0.0, 1.0);
	float ao_boost = clamp((0.84 - ao_factor) * 0.60, 0.0, 0.35);
	float shadow_w = clamp(tone_w + ao_boost * (1.0 - lit_factor), 0.0, 1.0);
	if (shadow_w <= 0.015) {
		return shaded_rgb;
	}
	// Protect central face features (eyes/nose/mouth) while allowing subtle outer-jaw/temple framing
	float face_gate = is_face ? (smoothstep(0.18, 0.28, abs(face_uv.x - 0.5)) * 0.34) : 1.0;
	float eff_str = clamp(g_anime_halftone_strength, 0.0, 1.0) * face_gate;
	if (eff_str <= 0.002) {
		return shaded_rgb;
	}

	float scale_ref = clamp(vp_size.y / 900.0, 0.65, 2.40);
	float pat_scale = clamp(g_anime_halftone_scale, 0.25, 2.50);
	vec2 norm_px = frag_xy / scale_ref;
	float pattern_mask = 0.0;

	if (g_anime_halftone_mode == 1) {
		// Mode 1: Manga Halftone — 22.5-deg rotated circular screentone dot matrix (fine 5.2 px base @ 900p * pat_scale)
		float pitch = max(5.2 * pat_scale, 2.4 / scale_ref);
		vec2 r_px = vec2(norm_px.x * 0.92388 - norm_px.y * 0.38268, norm_px.x * 0.38268 + norm_px.y * 0.92388);
		vec2 cell = fract(r_px / pitch) - vec2(0.5);
		float d = length(cell);
		float radius = clamp(pow(shadow_w, 0.70) * 0.53, 0.0, 0.56);
		float aa = clamp(0.80 / (pitch * scale_ref), 0.03, 0.24);
		pattern_mask = 1.0 - smoothstep(radius - aa, radius + aa, d);
	} else {
		// Mode 2: Manga Hatch — Dual-angle diagonal pen cross-hatching (-52 deg primary + +38 deg deep cross-hatch)
		float pitch1 = max(4.5 * pat_scale, 2.3 / scale_ref);
		float u1 = (norm_px.x * 0.61566 - norm_px.y * 0.78801) / pitch1;
		float d1 = abs(fract(u1) - 0.5);
		float half_w1 = clamp(pow(shadow_w, 0.80) * 0.28, 0.0, 0.35);
		float aa1 = clamp(0.80 / (pitch1 * scale_ref), 0.03, 0.22);
		float h1 = 1.0 - smoothstep(half_w1 - aa1, half_w1 + aa1, d1);

		float deep_gate = smoothstep(0.42, 0.78, shadow_w);
		float pitch2 = max(4.8 * pat_scale, 2.4 / scale_ref);
		float u2 = (norm_px.x * 0.78801 + norm_px.y * 0.61566) / pitch2;
		float d2 = abs(fract(u2) - 0.5);
		float half_w2 = 0.16 * deep_gate;
		float aa2 = clamp(0.80 / (pitch2 * scale_ref), 0.03, 0.22);
		float h2 = (1.0 - smoothstep(half_w2 - aa2, half_w2 + aa2, d2)) * deep_gate;
		pattern_mask = max(h1, h2);
	}

	// Lift base shadow wash slightly so chromatic halftone dots & pen hatching pop cleanly
	vec3 lifted_base = mix(shaded_rgb, shaded_rgb * 1.18 + vec3(0.022), clamp(shadow_w * eff_str * 0.55, 0.0, 0.42));
	vec3 rich_tone_ink = deep_shadow_rgb * vec3(0.42, 0.38, 0.54);
	return mix(lifted_base, rich_tone_ink, clamp(pattern_mask * smoothstep(0.03, 0.32, shadow_w) * eff_str * 0.92, 0.0, 0.92));
}
