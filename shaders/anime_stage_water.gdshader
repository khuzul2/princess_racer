shader_type spatial;
render_mode blend_mix, depth_draw_opaque, unshaded, fog_disabled;

uniform vec4 deep_water_color : source_color = vec4(0.014, 0.032, 0.088, 1.0);
uniform vec4 shallow_water_color : source_color = vec4(0.038, 0.078, 0.168, 1.0);
uniform vec4 sky_reflect_color : source_color = vec4(0.20, 0.34, 0.56, 1.0);
uniform vec4 ripple_cyan_color : source_color = vec4(0.42, 0.82, 1.0, 1.0);
uniform vec4 ripple_gold_color : source_color = vec4(1.0, 0.80, 0.44, 1.0);
uniform float wave_speed = 0.85;
uniform float feather_inner_radius = 1.55;
uniform float feather_outer_radius = 3.80;
uniform vec2 floor_center_xz = vec2(0.0, -0.25);

// Pedestal stepping-island circles: xy = world XZ center, z = pedestal radius (<= 0 disables)
uniform vec3 pedestal_0 = vec3(0.0, 0.55, 0.80);
uniform vec3 pedestal_1 = vec3(-1.24, -1.25, 0.96);
uniform vec3 pedestal_2 = vec3(1.28, -1.42, 1.02);

varying vec3 v_world_pos;

float pedestal_ripple(vec2 xz, vec3 ped, float t) {
	if (ped.z <= 0.01) {
		return 0.0;
	}
	float d = length(xz - ped.xy);
	float dist_out = d - ped.z;
	if (dist_out < -0.05 || dist_out > 1.25) {
		return 0.0;
	}
	float env = smoothstep(-0.05, 0.03, dist_out) * (1.0 - smoothstep(0.10, 1.20, dist_out));
	// Delicate thin concentric rings radiating gently from each pedestal
	float wave = pow(0.5 + 0.5 * sin(dist_out * 22.0 - t * 2.4), 9.0);
	float rim_line = exp(-abs(dist_out) * 22.0) * 0.65;
	return env * wave * 0.72 + rim_line;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float r = length(xz - floor_center_xz);
	float radial_alpha = 1.0 - smoothstep(feather_inner_radius, feather_outer_radius, r);
	if (radial_alpha <= 0.004) {
		discard;
	}

	float t = TIME * wave_speed;
	float w1 = sin(xz.x * 4.6 + xz.y * 3.3 + t * 1.40);
	float w2 = cos(xz.x * 3.4 - xz.y * 5.4 - t * 1.12);
	float w3 = sin((xz.x - xz.y) * 8.2 + t * 1.95) * 0.42;
	vec2 n_off = vec2(w1 + w3, w2 - w3) * 0.048;
	vec3 n_world = normalize(vec3(n_off.x, 1.0, n_off.y));
	vec3 n_view = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	float fresnel = pow(1.0 - clamp(dot(n_view, VIEW), 0.0, 1.0), 3.2);
	float depth_mix = clamp(1.0 - r / max(0.01, feather_outer_radius), 0.0, 1.0);
	vec3 base_water = mix(deep_water_color.rgb, shallow_water_color.rgb, depth_mix * 0.62);

	// Subtle horizontal moonlit reflection band & gentle ripples in deep midnight-indigo lake
	float moon_path = exp(-abs(xz.x) * 0.75) * (0.55 + 0.45 * sin(xz.y * 7.5 + w1 * 1.6));
	vec3 col = mix(base_water, sky_reflect_color.rgb, clamp(fresnel * 0.52 + moon_path * 0.22, 0.0, 0.62));

	// Subtle silver-moon specular glints
	float glint = pow(clamp(0.5 + 0.5 * (w1 * w2), 0.0, 1.0), 14.0) * (0.28 + moon_path * 0.55);
	col += vec3(0.68, 0.84, 1.0) * glint * 0.48;

	// Delicate thin silver-cyan & warm-gold concentric pedestal ripples
	float rip0 = pedestal_ripple(xz, pedestal_0, t);
	float rip1 = pedestal_ripple(xz, pedestal_1, t + 1.1);
	float rip2 = pedestal_ripple(xz, pedestal_2, t + 2.2);
	col += ripple_gold_color.rgb * (rip0 * 0.52 + rip1 * 0.48) + ripple_cyan_color.rgb * (rip2 * 0.58 + (rip0 + rip1) * 0.26);

	ALBEDO = col;
	ALPHA = radial_alpha * 0.90;
}
