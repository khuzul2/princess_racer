shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled, skip_vertex_transform;

// Mist over the foam at the foot of a waterfall: round puffs of paint that swell and melt away. They are particles:
// INSTANCE_CUSTOM.x is the turn of a puff, .z its own number, COLOR.a how much of it is there.
#include "res://shaders/painted_look.gdshaderinc"
#include "res://shaders/painted_noise.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float dense : hint_range(0.0, 1.0) = 0.42;
uniform float water_y = 0.0; // depth_tex lacks the water, which would cut the puffs off in a straight line

const vec3 TOP = vec3(0.880, 0.940, 0.965); // colours on the finished picture (linear)
const vec3 BELOW = vec3(0.520, 0.700, 0.810);

varying float v_own;
varying vec2 v_corner; // from -1 to 1 as it stands on the picture, y up

void vertex() {
	vec2 wide = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	float c = cos(INSTANCE_CUSTOM.x);
	float s = sin(INSTANCE_CUSTOM.x);
	vec2 at = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
	v_corner = normalize(at) * length(UV * 2.0 - 1.0);
	v_own = INSTANCE_CUSTOM.z;
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(at * wide, 0.0);
}

void fragment() {
	float clumps = paint_noise(UV * 2.7 + v_own * 31.0) * 0.6 + paint_noise(UV * 6.3 - v_own * 17.0) * 0.4;
	float off = length(UV * 2.0 - 1.0);
	float there = smoothstep(0.06, 0.50, 1.0 - off + (clumps - 0.5) * 0.55) * (1.0 - smoothstep(0.7, 1.0, off)) * COLOR.a * dense;
	// it thins out where it touches water and rock, and where the camera flies through it
	float raw = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	there *= raw > 0.00001 ? clamp((VERTEX.z - behind.z / behind.w) / 0.8, 0.0, 1.0) : 1.0;
	there *= smoothstep(0.0, 0.7, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y - water_y);
	ALPHA = there * smoothstep(0.8, 3.0, -VERTEX.z);
	ALBEDO = light_for_picture(mix(BELOW, TOP, smoothstep(-0.55, 0.45, v_corner.y + clumps - 0.5)) * mix(mood_shade, mood_sun, 0.75));
}
