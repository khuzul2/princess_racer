shader_type spatial;
render_mode world_vertex_coords, cull_disabled, ambient_light_disabled, specular_disabled;

// Swaying golden wheat field in the painted film look of the Royal Proving Grounds.
// Vertex color: r = height (0 root -> 1 tip), g = grain head mask, b = per-stalk warmth variation.
// INSTANCE_CUSTOM: r = phase offset, g = height scale, b = warm/cool straw tint, a = sway strength.
#include "res://shaders/painted_look.gdshaderinc"
#include "res://shaders/painted_noise.gdshaderinc"

global uniform vec4 g_world_wind_vec;
global uniform vec4 g_world_wind_travel;
global uniform vec4 g_world_wind_gust;

const vec3 WHEAT_ROOT = vec3(0.26, 0.30, 0.08);
const vec3 WHEAT_STEM = vec3(0.68, 0.49, 0.11);
const vec3 WHEAT_HEAD = vec3(0.94, 0.72, 0.18);
const vec3 WHEAT_CREST = vec3(1.00, 0.86, 0.38);
const vec3 WHEAT_SHADE = vec3(0.24, 0.33, 0.58);

varying float v_height;
varying float v_head;
varying float v_var;
varying float v_wave;
varying vec3 v_wheat_col;

void vertex() {
	v_height = clamp(COLOR.r, 0.0, 1.0);
	v_head = clamp(COLOR.g, 0.0, 1.0);
	v_var = clamp(COLOR.b * 0.5 + INSTANCE_CUSTOM.b * 0.5, 0.0, 1.0);

	vec3 foot = MODEL_MATRIX[3].xyz;
	float windy = step(0.5, g_world_wind_gust.w);
	float speed = length(g_world_wind_vec.xz);
	vec2 dir = speed > 0.05 ? g_world_wind_vec.xz / speed : vec2(0.89, 0.45);
	vec2 perp = vec2(-dir.y, dir.x);
	float force = mix(0.85, clamp(0.45 + speed / 6.5, 0.35, 2.0), windy);
	float t = mix(TIME * 1.65, g_world_wind_travel.w * 1.05, windy);

	float phase_a = dot(foot.xz, dir) * 0.34 - t * 1.35 + INSTANCE_CUSTOM.r * 0.7;
	float phase_b = dot(foot.xz, perp) * 0.22 - t * 0.82 + INSTANCE_CUSTOM.r * 2.1;
	float wave = sin(phase_a) * 0.65 + sin(phase_b) * 0.35;
	float gust_push = 0.32 + 0.68 * (0.5 + 0.5 * wave);
	v_wave = clamp(0.5 + 0.5 * wave, 0.0, 1.0);

	float bend = v_height * v_height * force * max(0.35, INSTANCE_CUSTOM.a);
	vec3 sway_off = vec3(dir.x, -0.26 * gust_push, dir.y) * (0.24 * gust_push * bend)
		+ vec3(perp.x, 0.0, perp.y) * (sin(phase_b * 1.4) * 0.06 * bend);
	VERTEX += sway_off;
	NORMAL = normalize(vec3(dir.x * 0.25 * gust_push, 0.96, dir.y * 0.25 * gust_push));
}

void fragment() {
	vec3 stalk_c = mix(WHEAT_ROOT, WHEAT_STEM, smoothstep(0.0, 0.52, v_height));
	vec3 tip_c = mix(WHEAT_HEAD, WHEAT_CREST, v_wave * 0.55);
	vec3 col = mix(stalk_c, tip_c, smoothstep(0.46, 0.88, v_height) * (0.45 + 0.55 * v_head));
	col *= mix(vec3(0.92, 0.94, 0.86), vec3(1.08, 1.02, 0.88), v_var);
	v_wheat_col = col;
	ALBEDO = vec3(1.0);
	ROUGHNESS = 1.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float slope = smoothstep(-0.15, 0.72, dot(NORMAL, LIGHT));
		float lit = clamp(ATTENUATION * mix(0.45, 1.0, slope), 0.0, 1.0);
		vec3 sun_c = v_wheat_col * mood_sun * mix(0.92, 1.12, v_wave * v_height);
		vec3 shd_c = v_wheat_col * WHEAT_SHADE * mood_shade;
		vec3 c = mix(shd_c, sun_c, lit);
		DIFFUSE_LIGHT += light_for_picture(c);
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * v_wheat_col * 0.40;
	}
}
