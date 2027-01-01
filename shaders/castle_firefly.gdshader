shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled, shadows_disabled;

// Softly drifting, warmly pulsing storybook fireflies for Castle Screen dusk & moonlit night.
// INSTANCE_CUSTOM: r = phase [0..TAU], g = drift speed, b = bob radius, a = warm/lime hue tint.

uniform float firefly_intensity : hint_range(0.0, 3.0, 0.05) = 0.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.62, 1.0);
uniform vec4 halo_color : source_color = vec4(0.92, 0.88, 0.28, 1.0);

varying float v_pulse;
varying float v_warmth;

void vertex() {
	float ph = INSTANCE_CUSTOM.r;
	float spd = max(0.25, INSTANCE_CUSTOM.g);
	float rad = max(0.15, INSTANCE_CUSTOM.b);
	v_warmth = clamp(INSTANCE_CUSTOM.a, 0.0, 1.0);

	float t = TIME * spd + ph;
	v_pulse = 0.42 + 0.58 * pow(0.5 + 0.5 * sin(TIME * (1.8 + spd * 0.9) + ph * 2.3), 1.6);

	vec3 center_ws = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	center_ws += vec3(
		sin(t * 0.72) * rad,
		sin(t * 1.15 + 0.8) * (rad * 0.48),
		cos(t * 0.64 + 1.3) * rad
	);

	float sz = length(MODEL_MATRIX[0].xyz) * mix(0.75, 1.25, v_pulse) * step(0.01, firefly_intensity);
	vec3 cam_r = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 cam_u = normalize(INV_VIEW_MATRIX[1].xyz);
	vec3 wp = center_ws + cam_r * (VERTEX.x * sz) + cam_u * (VERTEX.y * sz);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(wp, 1.0));
}

void fragment() {
	if (firefly_intensity <= 0.01) {
		discard;
	}
	vec2 d = UV * 2.0 - vec2(1.0);
	float r = length(d);
	if (r >= 1.0) {
		discard;
	}
	float core = exp(-r * r * 14.0);
	float halo = pow(max(0.0, 1.0 - r), 2.4) * 0.68;
	vec3 tint = mix(halo_color.rgb, core_color.rgb, clamp(core * 1.4 + v_warmth * 0.25, 0.0, 1.0));
	ALBEDO = tint * firefly_intensity * (1.35 + 1.15 * v_pulse);
	ALPHA = clamp((core + halo) * v_pulse * min(1.0, firefly_intensity), 0.0, 1.0);
}
