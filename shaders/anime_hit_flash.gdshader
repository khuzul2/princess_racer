shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

// Laid over the target for a moment when a blow lands. Brightest where the weapon hit, then along the outline.

uniform vec4 flash_color : source_color = vec4(1.0, 0.92, 0.74, 1.0);
uniform vec3 contact_ws = vec3(0.0);
uniform float strength : hint_range(0.0, 4.0, 0.01) = 0.0;
uniform float radius_m : hint_range(0.05, 3.0, 0.01) = 0.42;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = distance(v_world_pos, contact_ws) / radius_m;
	float near = exp(-d * d);
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	ALBEDO = flash_color.rgb * strength * (near * 0.90 + rim * 0.30);
}
