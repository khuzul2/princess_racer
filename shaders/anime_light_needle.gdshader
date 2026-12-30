shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Pointed streak of light: the flash of a thrust and the sparks of an impact.
// UV.x = along the streak, 0 at the front and 1 at the tail. UV.y = across it.
// COLOR.rgb = tint (linear), COLOR.a = strength.

uniform float core_energy : hint_range(0.0, 8.0, 0.05) = 2.8;
uniform float cover : hint_range(0.0, 1.0, 0.01) = 0.45;
uniform float nose : hint_range(0.01, 0.6, 0.01) = 0.10;

void fragment() {
	float u = clamp(UV.x, 0.0, 1.0);
	float s = abs(UV.y * 2.0 - 1.0);
	float half_w = max(smoothstep(0.0, nose, u) * pow(1.0 - u, 0.8), 0.001);
	float q = s / half_w;
	float body = 1.0 - smoothstep(0.45, 1.0, q);
	float core = 1.0 - smoothstep(0.08, 0.50, q);
	vec3 col = mix(COLOR.rgb, vec3(1.0, 0.985, 0.95), core * 0.85) * mix(1.15, core_energy, core);
	float a = body * COLOR.a;
	ALBEDO = col * a;
	ALPHA = a * cover;
}
