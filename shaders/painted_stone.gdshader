shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, ambient_light_disabled, specular_disabled;

// Stone of models in the painted light of the ground: warm in the sun, blue in the shade, moss where rain stays.
// Rocks get the painted cliff from all sides. A model that brings its own picture (the bridge) keeps it.
#include "res://shaders/painted_ground.gdshaderinc"

uniform sampler2D stone_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool from_all_sides = true;
uniform float tile_m = 13.7; // from all sides: one copy of the picture, with its eight ledges, covers this much
uniform vec3 tint : source_color = vec3(1.0);
uniform float grey : hint_range(0.0, 1.0) = 0.0;
uniform float moss : hint_range(0.0, 1.0) = 0.85;
uniform float moss_from : hint_range(0.0, 1.0) = 0.66; // from this slope on moss grows; 1 is level
uniform float moss_soft : hint_range(0.01, 0.5) = 0.18; // how softly it begins
uniform float side_edge : hint_range(1.0, 16.0) = 4.0; // from all sides: how sharply the pictures of two sides meet on an edge
// The model brings its own shade (tools/blender_mcp/painted_flora/build_rocks.py): lighter worn edges in COLOR, in
// UV2.y how much of the sky it sees, from 0 in a corner to 1, and in UV2.x how bare of moss it stays.
uniform bool own_shade = false;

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

void fragment() {
	vec3 n = normalize(FRONT_FACING ? v_world_nrm : -v_world_nrm);
	vec3 stone;
	if (from_all_sides) {
		vec3 w = pow(abs(n), vec3(side_edge));
		w /= w.x + w.y + w.z;
		vec3 p = v_world_pos / tile_m;
		p.y += (paint_noise(v_world_pos.xz * 0.9 / tile_m * 8.0) - 0.5) * 0.05; // ledges are not level all around
		stone = mix(cliff(p, w), cliff(p * 0.37 + 0.19, w), 0.35);
	} else {
		stone = texture(stone_tex, UV).rgb;
	}
	stone = mix(stone, vec3(dot(stone, vec3(0.30, 0.55, 0.15))), grey) * tint;
	stone *= mix(vec3(0.86, 0.88, 0.93), vec3(1.06, 1.04, 1.00), smoothstep(-0.5, 0.8, n.y));
	float wet = 1.0 - smoothstep(-1.4, 0.4, v_world_pos.y);
	stone *= mix(vec3(1.0), vec3(0.66, 0.74, 0.76), wet * 0.8);
	if (own_shade) {
		stone *= COLOR.rgb * 1.25;
	}
	pic_sun = stone;
	pic_shade = stone * CLIFF_SHADE * mix(0.88, 1.16, n.y * 0.5 + 0.5);

	float patch = paint_noise(v_world_pos.xz * 1.3 + v_world_pos.y * 0.6);
	float green = smoothstep(moss_from, moss_from + moss_soft, n.y + (patch - 0.5) * 0.40) * moss;
	vec3 moss_paint = mix(MEADOW_DARK, MEADOW_LIGHT, patch) * vec3(1.05, 0.96, 1.10);
	vec3 dx = dFdx(v_world_pos);
	vec3 dy = dFdy(v_world_pos);
	if (own_shade && green > 0.004) { // a piece of the meadow lies on these rocks
		const vec3 up = vec3(0.0, 1.0, 0.0);
		vec3 from_cam = v_world_pos - CAMERA_POSITION_WORLD;
		vec2 strokes = meadow_strokes(v_world_pos, up, from_cam, dx, dy);
		moss_paint = paint_meadow(v_world_pos, up, max(length(from_cam), 28.0), strokes, dx.xz, dy.xz); // with strokes from near, too
	}
	if (own_shade) {
		pic_sun *= mix(vec3(0.62, 0.64, 0.70), vec3(1.0), smoothstep(0.10, 0.72, UV2.y));
		pic_shade *= mix(vec3(0.50, 0.55, 0.66), vec3(1.12), smoothstep(0.05, 0.85, UV2.y));
		moss_paint *= mix(vec3(0.62, 0.72, 0.85), vec3(1.0), smoothstep(0.05, 0.60, UV2.y));
		green *= 1.0 - UV2.x;
	}
	pic_sun = mix(pic_sun, moss_paint, green);
	pic_shade = mix(pic_shade, moss_paint * MEADOW_SHADE, green);
	pic_light = vec3(0.0, 1.0, cloud_shade(v_world_pos.xz, vec2(0.5)) * 0.6);

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = vec3(1.0);
	ROUGHNESS = 1.0;
}
