shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Royal storybook floating road-guide chevron:
// - Bright glowing incandescent contour line
// - Rich semi-transparent solid azure fill inside (readable on bright sunlit cobbles & blue water)
// - Soft self-drawn outer halo glow (works even when environment bloom is OFF)
// - Gentle traveling pulse & forward shimmer along the race direction (-Z)

uniform vec2 quad_half_size_m = vec2(2.35, 2.15);
uniform float chevron_half_width_m = 1.48;
uniform float chevron_half_length_m = 1.28;
uniform float chevron_arm_length_m = 1.05;
uniform float corner_radius_m = 0.07;

uniform float contour_half_width_m = 0.105;
uniform float halo_outer_falloff = 3.6;
uniform float halo_wide_falloff = 1.65;

// Rich royal azure interior so it stays unmistakable on bright sunlit cream cobbles under AgX
uniform vec3 fill_color_tail : source_color = vec3(0.00, 0.22, 0.62);
uniform vec3 fill_color_tip : source_color = vec3(0.00, 0.58, 0.86);
uniform float fill_alpha = 0.62;

// Bright glowing champagne-gold contour line
uniform vec3 contour_color : source_color = vec3(0.45, 0.97, 1.00);
uniform float contour_hdr_boost = 1.55;
uniform float contour_alpha = 0.99;

// Warm luminous azure halo glow (self-drawn so bloom OFF still glows richly)
uniform vec3 halo_color : source_color = vec3(0.00, 0.62, 1.00);
uniform float halo_hdr_boost = 1.25;
uniform float halo_alpha = 0.82;

uniform float anim_time = 0.0;
uniform float pulse_speed_hz = 1.35;
uniform float phase_step_rad = 0.78;

instance uniform float arrow_index = 0.0;

float sd_segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(1e-5, dot(ba, ba)), 0.0, 1.0);
	return length(pa - ba * h);
}

float cross2(vec2 a, vec2 b) {
	return a.x * b.y - a.y * b.x;
}

// Exact signed distance (in meters) to a clean symmetrical chevron facing +Y (world -Z).
float sd_chevron(vec2 p_raw, float hw, float hl, float arm_len, float corner_r) {
	vec2 p = vec2(abs(p_raw.x), p_raw.y);
	float notch_y = hl - arm_len;
	float inner_x = hw * clamp((notch_y + hl) / max(0.05, 2.0 * hl), 0.15, 0.85);

	vec2 v0 = vec2(0.0, hl);
	vec2 v1 = vec2(hw, -hl);
	vec2 v2 = vec2(inner_x, -hl);
	vec2 v3 = vec2(0.0, notch_y);

	float d0 = sd_segment(p, v0, v1);
	float d1 = sd_segment(p, v1, v2);
	float d2 = sd_segment(p, v2, v3);
	float d = min(d0, min(d1, d2));

	bool in0 = cross2(v1 - v0, p - v0) <= 0.0;
	bool in1 = cross2(v2 - v1, p - v1) <= 0.0;
	bool in2 = cross2(v3 - v2, p - v2) <= 0.0;
	float sgn = (in0 && in1 && in2) ? -1.0 : 1.0;

	return sgn * d - corner_r;
}

void fragment() {
	// Map UV [0..1] to local meters: +Y points forward (-Z in Godot).
	vec2 p = vec2((UV.x * 2.0 - 1.0) * quad_half_size_m.x, -(UV.y * 2.0 - 1.0) * quad_half_size_m.y);

	float d = sd_chevron(p, chevron_half_width_m, chevron_half_length_m, chevron_arm_length_m, corner_radius_m);
	float aa = max(fwidth(d), 0.008);

	// Traveling forward pulse across the sequence of arrows in the race direction.
	float wave_phase = anim_time * pulse_speed_hz * 6.2831853 - arrow_index * phase_step_rad;
	float wave = 0.5 + 0.5 * sin(wave_phase);
	float pulse_bright = mix(0.88, 1.18, wave);

	// Forward-sweeping luminous sheen inside each chevron from tail (-hl) toward tip (+hl).
	float fwd_t = clamp((p.y + chevron_half_length_m) / max(0.1, 2.0 * chevron_half_length_m), 0.0, 1.0);
	float flow_band = 0.5 + 0.5 * sin(fwd_t * 5.2 - anim_time * pulse_speed_hz * 6.2831853 + arrow_index * phase_step_rad);
	float flow_sheen = pow(flow_band, 2.6) * 0.28;

	// 1. Semi-transparent solid fill inside the chevron (d < 0)
	float inside_mask = 1.0 - smoothstep(-aa, aa, d);
	vec3 fill_rgb = mix(fill_color_tail, fill_color_tip, fwd_t) * (0.94 + flow_sheen) * pulse_bright;
	// Soft inner glow near the contour so the solid interior feels lit by its glowing rim
	float inner_rim = exp(-max(0.0, -d) * 5.0) * inside_mask;
	fill_rgb = mix(fill_rgb, contour_color * 1.10, inner_rim * 0.34);
	float a_fill = inside_mask * fill_alpha * mix(0.94, 1.06, wave);

	// 2. Bright glowing contour line centered on d = 0
	float contour_mask = 1.0 - smoothstep(contour_half_width_m - aa, contour_half_width_m + aa, abs(d));
	float contour_core = 1.0 - smoothstep(contour_half_width_m * 0.28, contour_half_width_m * 0.68 + aa, abs(d));
	vec3 contour_rgb = contour_color * contour_hdr_boost * mix(0.92, 1.16, wave) * (1.0 + contour_core * 0.25);
	float a_contour = contour_mask * contour_alpha;

	// 3. Soft self-drawn halo glow outside the chevron (works with environment bloom OFF)
	float d_out = max(0.0, d);
	vec2 edge_dist = quad_half_size_m - abs(p);
	float border_fade = smoothstep(0.0, 0.26, min(edge_dist.x, edge_dist.y));
	float halo_tight = exp(-d_out * halo_outer_falloff);
	float halo_wide = exp(-d_out * halo_wide_falloff) * 0.45;
	float halo_mask = clamp(halo_tight + halo_wide, 0.0, 1.0) * (1.0 - inside_mask) * border_fade;
	vec3 halo_rgb = halo_color * halo_hdr_boost * mix(0.86, 1.18, wave);
	float a_halo = halo_mask * halo_alpha * mix(0.88, 1.14, wave);

	// Composite cleanly: halo behind, semi-transparent fill inside, bright glowing contour on top
	float total_a = clamp(max(a_halo, a_fill), 0.0, 1.0);
	vec3 col = mix(halo_rgb, fill_rgb, inside_mask);
	// Thin deep-blue keyline outside the glowing contour: keeps the shape crisp on pale sunlit cobbles.
	float key_d = abs(d - (contour_half_width_m + 0.055));
	float a_key = (1.0 - smoothstep(0.045 - aa, 0.045 + aa, key_d)) * 0.88;
	col = mix(col, vec3(0.005, 0.035, 0.14), a_key);
	total_a = max(total_a, a_key);
	float c_blend = clamp(a_contour, 0.0, 1.0);
	col = mix(col, contour_rgb, c_blend);
	total_a = clamp(max(total_a, a_contour), 0.0, 1.0);

	if (total_a < 0.004) {
		discard;
	}

	ALBEDO = col;
	ALPHA = total_a;
}
