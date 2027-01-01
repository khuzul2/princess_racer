shader_type spatial;
render_mode world_vertex_coords, cull_disabled, ambient_light_disabled, specular_disabled;

// Grass blades in the colours of the painted meadow: dark at the root, exactly the ground's colour in the middle,
// light at the tip. In the distance they sink into the ground, which has the same colour there.
// The instance stands on its ground: the X and Z axes lie along the slope, the Y axis points straight up.
#include "res://shaders/painted_ground.gdshaderinc"

uniform sampler2D blades : filter_linear_mipmap_anisotropic, repeat_disable;

global uniform vec4 g_world_wind_vec;
global uniform vec4 g_world_wind_travel;
global uniform vec4 g_world_wind_gust;

const float TALL = 1.35;

varying float v_height; // 0 root, 1 tip
varying float v_chance;
varying vec3 v_ground;
varying float v_cloud;

void vertex() {
	v_height = clamp(COLOR.r, 0.0, 1.0);
	v_chance = INSTANCE_CUSTOM.a;
	vec3 foot = MODEL_MATRIX[3].xyz;
	float cam_dist = distance(foot, CAMERA_POSITION_WORLD);
	float show = 1.0 - smoothstep(40.0, 64.0, cam_dist); // GRASS_TO_M in PaintedMeadow
	vec3 slope = cross(MODEL_MATRIX[2].xyz, MODEL_MATRIX[0].xyz);
	float ground = foot.y - dot(slope.xz, VERTEX.xz - foot.xz) / slope.y;
	VERTEX.y = ground + (VERTEX.y - ground) * TALL * show - 0.12 * (1.0 - show);
	vec3 p = VERTEX;
	float windy = step(0.5, g_world_wind_gust.w);
	float speed = length(g_world_wind_vec.xz);
	vec2 dir = speed > 0.05 ? g_world_wind_vec.xz / speed : vec2(0.89, 0.45);
	float force = mix(1.0, clamp(0.35 + speed / 7.5, 0.25, 2.2), windy);
	float t = mix(TIME * 1.7, g_world_wind_travel.w * 1.1, windy);
	float wave = sin(dot(p.xz, dir) * 0.55 - t * 1.2) * 0.6 + sin(dot(p.xz, vec2(1.9, 2.3)) + t * 2.1) * 0.25 + 0.3;
	VERTEX += vec3(dir.x, -0.25, dir.y) * wave * 0.10 * force * v_height * v_height * show;
	VERTEX = show > 0.0 ? VERTEX : foot;
	NORMAL = vec3(0.0, 1.0, 0.0);
	v_ground = paint_meadow(p, vec3(0.0, 1.0, 0.0), cam_dist, vec2(0.5), vec2(0.0), vec2(0.0));
	v_cloud = cloud_shade(p.xz, vec2(0.5)) * 0.86;
}

void fragment() {
	vec4 s = texture(blades, UV);
	ALPHA = step(0.42, s.a); // nothing in between: the paint strokes take only what has alpha 1
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 tip = mix(v_ground * 1.35, vec3(0.600, 0.735, 0.235), 0.42 + 0.25 * fract(v_chance * 37.0));
	vec3 c = mix(v_ground * 0.62, v_ground, smoothstep(0.0, 0.45, v_height));
	c = mix(c, tip, smoothstep(0.35, 1.0, v_height) * 0.85);
	pic_sun = c * mix(0.86, 1.10, smoothstep(0.5, 1.1, dot(s.rgb, LUMA) * 2.2));
	pic_shade = pic_sun * MEADOW_SHADE;
	pic_light = vec3(0.0, 0.0, v_cloud);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = vec3(1.0);
	ROUGHNESS = 1.0;
}
