shader_type spatial;
render_mode world_vertex_coords, cull_disabled, ambient_light_disabled, specular_disabled, alpha_to_coverage;

// Rows of grass and lines of small flowers on the meadow as a painter sets them from afar: a few strokes on one card
// that turns to the camera. The foot has exactly the colour of the ground, so only the strokes show.
// The instance stands on its ground: its Y axis is the ground's normal, the length of its X axis the width in metres.
// Custom data: r cell of the picture / 16, g and b rows of the two petal colours / 32, a lightness of the strokes.
#include "res://shaders/painted_ground.gdshaderinc"

uniform sampler2D marks : filter_linear_mipmap_anisotropic, repeat_disable; // 2 x 8 cells: r tone, g petal, b second colour, a shape
uniform sampler2D flora_palette : source_color, filter_linear, repeat_disable;
uniform float show_from = 24.0; // closer to the camera real plants stand there
uniform float show_to = 240.0;

global uniform vec4 g_world_wind_vec;
global uniform vec4 g_world_wind_travel;
global uniform vec4 g_world_wind_gust;

const vec3 PETAL_SHADE = vec3(0.36, 0.45, 0.72);

varying vec3 v_ground;
varying vec2 v_card; // x height on the card, y shade of clouds and trees

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float cam_dist = distance(foot, CAMERA_POSITION_WORLD);
	float there = smoothstep(show_from, show_from + 9.0, cam_dist) * (1.0 - smoothstep(show_to - 50.0, show_to, cam_dist));
	float size = length(MODEL_MATRIX[0].xyz) * sqrt(max(cam_dist, 45.0) / 45.0) * there;
	float cell = floor(INSTANCE_CUSTOM.r * 16.0 + 0.01);
	vec2 at = vec2(UV.x, 1.0 - UV.y); // from the ground up
	// a row runs across the picture and a little uphill to the right, like the sweeps of the brush
	vec2 cam = vec2(cam_dist, CAMERA_POSITION_WORLD.y - foot.y);
	vec2 right = normalize(INV_VIEW_MATRIX[0].xz);
	float climb = (0.04 + 0.30 * fract(foot.x * 1.7 + foot.z * 2.3)) / max(clamp(cam.y / cam_dist, 0.0, 1.0), 0.25);
	vec3 row = vec3(right.x + right.y * climb, 0.0, right.y - right.x * climb);
	vec3 up = MODEL_MATRIX[1].xyz;
	row = normalize(row - up * dot(row, up));
	vec3 low = foot + row * (at.x - 0.5) * size / max(0.6, dot(row.xz, right));
	float windy = step(0.5, g_world_wind_gust.w);
	float speed = length(g_world_wind_vec.xz);
	vec2 dir = speed > 0.05 ? g_world_wind_vec.xz / speed : vec2(0.89, 0.45);
	float t = mix(TIME * 1.7, g_world_wind_travel.w * 1.1, windy);
	float gust = sin(dot(low.xz, dir) * 0.24 - t) * 0.6 + sin(dot(low.xz, vec2(-dir.y, dir.x)) * 0.31 + t * 0.7) * 0.25 + 0.25;
	VERTEX = low + vec3(dir.x * gust * 0.02, 0.25, dir.y * gust * 0.02) * at.y * size;
	NORMAL = vec3(0.0, 1.0, 0.0);
	UV = (vec2(mod(cell, 2.0), floor(cell / 2.0)) + UV) / vec2(2.0, 8.0);
	vec2 strokes = meadow_strokes(low, up, cam, right, vec3(0.0), vec3(0.0));
	v_ground = paint_meadow(low, up, cam, strokes);
	float trees = smoothstep(0.30, 0.55, tree_shade(low.xz)) * smoothstep(TREE_SHADOWS_END_M - 20.0, TREE_SHADOWS_END_M, cam_dist);
	v_card = vec2(at.y, max(cloud_shade(low.xz, strokes) * 0.86, trees));
	COLOR = INSTANCE_CUSTOM;
}

vec3 petal_color(float row, float tone) {
	return textureLod(flora_palette, vec2(tone, (floor(row * 32.0 + 0.01) + 0.5) / 32.0), 0.0).rgb;
}

void fragment() {
	vec4 s = texture(marks, UV);
	vec2 px = UV * vec2(textureSize(marks, 0));
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	ALPHA = clamp(s.a * (1.0 + 0.30 * mip), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALPHA_ANTIALIASING_EDGE = 0.42;
	ALPHA_TEXTURE_COORDINATE = px;
	vec3 grass = v_ground * mix(vec3(0.36, 0.44, 0.52), vec3(1.70, 1.40, 1.45), clamp(s.r + (COLOR.a - 0.5) * 0.9, 0.0, 1.0));
	grass = mix(v_ground, grass, smoothstep(0.0, 0.35, v_card.x + 0.12));
	float tone = mix(0.40, 0.95, s.r);
	vec3 petal = mix(petal_color(COLOR.g, tone), petal_color(COLOR.b, tone), smoothstep(0.35, 0.65, s.b));
	float flower = smoothstep(0.35, 0.65, s.g);
	pic_sun = mix(grass, petal, flower);
	pic_shade = pic_sun * mix(MEADOW_SHADE, PETAL_SHADE, flower);
	pic_light = vec3(0.0, 1.0, v_card.y);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = vec3(1.0);
	ROUGHNESS = 1.0;
}
