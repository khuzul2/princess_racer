shader_type spatial;
render_mode blend_add, depth_draw_never, depth_test_disabled, unshaded, shadows_disabled, cull_disabled;

// The warm light that a lotus lantern lays on the water around it, stronger the darker the evening. UV runs from -1 to 1.
// It lies so low that waves rise above it: only what is solid hides it, such as the leaf of the lantern.
#include "res://shaders/painted_noise.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float evening = 0.0; // 0 by day to 1 at night

const vec3 WARM = vec3(1.000, 0.430, 0.110);

varying vec2 v_place;

void vertex() {
	v_place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float raw = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	if (raw > 0.00001 && behind.z / behind.w > VERTEX.z) {
		discard;
	}
	float ripple = paint_noise(v_place * vec2(2.3, 5.0) + vec2(TIME * 0.5, TIME * 0.3)) - 0.5;
	float near = clamp(1.0 - length(UV) - ripple * 0.22, 0.0, 1.0);
	ALBEDO = WARM * (near * near * 0.34 + smoothstep(0.55, 0.75, near) * 0.10) * evening;
}
