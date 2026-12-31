shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, ambient_light_disabled, specular_disabled;

// Stone of models in the painted light of the ground: warm in the sun, blue in the shade, moss where rain stays.
// Rocks get the painted cliff from all sides. A model that brings its own picture (the bridge) keeps it; plain walls
// (the castles) get painted courses of stone on it.
#include "res://shaders/painted_ground.gdshaderinc"

uniform sampler2D stone_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool from_all_sides = true;
uniform float tile_m = 13.7; // from all sides: one copy of the picture, with its eight ledges, covers this much
uniform float course_m = 0.0; // height of the courses of stone on plain walls, 0 for none
uniform float far_air : hint_range(0.0, 1.0) = 0.0; // how pale and blue it stands in the air from 170 m on
uniform vec3 tint : source_color = vec3(1.0);
uniform float grey : hint_range(0.0, 1.0) = 0.0;
uniform float moss : hint_range(0.0, 1.0) = 0.85;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

vec3 cliff(vec3 p, vec3 w) {
	return texture(stone_tex, p.zy * vec2(1.0, -1.0)).rgb * w.x + texture(stone_tex, p.xz + 0.37).rgb * w.y
		+ texture(stone_tex, p.xy * vec2(1.0, -1.0) + 0.61).rgb * w.z;
}

// Courses of stone around a wall, as a factor for its colour. Round towers change softly from one side to the next.
vec3 courses(vec3 p, vec3 n, vec3 dx, vec3 dy) {
	float side = smoothstep(0.40, 0.60, abs(n.x) / (abs(n.x) + abs(n.z) + 0.001));
	vec3 laid = mix(paint_slabs(p.xy, course_m, dx.xy, dy.xy), paint_slabs(p.zy, course_m, dx.zy, dy.zy), side);
	return mix(vec3(1.0), laid / STONE_MEAN, 0.85 * (1.0 - smoothstep(0.55, 0.75, abs(n.y))));
}

void fragment() {
	vec3 n = normalize(FRONT_FACING ? v_world_nrm : -v_world_nrm);
	float air = far_air * smoothstep(45.0, 170.0, distance(v_world_pos, CAMERA_POSITION_WORLD));
	vec3 stone;
	if (from_all_sides) {
		vec3 w = pow(abs(n), vec3(4.0));
		w /= w.x + w.y + w.z;
		vec3 p = v_world_pos / tile_m;
		p.y += (paint_noise(v_world_pos.xz * 0.9 / tile_m * 8.0) - 0.5) * 0.05; // ledges are not level all around
		stone = mix(cliff(p, w), cliff(p * 0.37 + 0.19, w), 0.35);
	} else {
		stone = texture(stone_tex, UV).rgb;
		if (course_m > 0.0) {
			float wall = smoothstep(-0.02, 0.04, stone.r - stone.b); // not on the blue roofs
			air *= mix(0.60, 1.0, wall);
			stone *= mix(vec3(1.0), courses(v_world_pos, n, dFdx(v_world_pos), dFdy(v_world_pos)), wall * (1.0 - air));
		}
	}
	stone = mix(stone, vec3(dot(stone, vec3(0.30, 0.55, 0.15))), grey) * tint;
	stone *= mix(vec3(0.86, 0.88, 0.93), vec3(1.06, 1.04, 1.00), smoothstep(-0.5, 0.8, n.y));
	float wet = 1.0 - smoothstep(-1.4, 0.4, v_world_pos.y);
	stone *= mix(vec3(1.0), vec3(0.66, 0.74, 0.76), wet * 0.8);
	pic_sun = stone;
	pic_shade = stone * CLIFF_SHADE * mix(0.88, 1.16, n.y * 0.5 + 0.5);

	float patch = paint_noise(v_world_pos.xz * 1.3 + v_world_pos.y * 0.6);
	float green = smoothstep(0.66, 0.84, n.y + (patch - 0.5) * 0.40) * moss;
	vec3 moss_paint = mix(MEADOW_DARK, MEADOW_LIGHT, patch) * vec3(1.05, 0.96, 1.10);
	pic_sun = mix(pic_sun, moss_paint, green);
	pic_shade = mix(pic_shade, moss_paint * MEADOW_SHADE, green);
	pic_sun = mix(pic_sun, vec3(0.700, 0.760, 0.820), air);
	pic_shade = mix(pic_shade, vec3(0.420, 0.530, 0.710), air);
	pic_light = vec3(0.0, 1.0, cloud_shade(v_world_pos.xz, vec2(0.5)) * 0.6 * (1.0 - air));

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = vec3(1.0);
	ROUGHNESS = 1.0;
}
