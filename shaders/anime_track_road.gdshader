shader_type spatial;
render_mode depth_draw_opaque, ambient_light_disabled, specular_disabled;

// The race road in the look of a painted anime film: stone slabs in the village and on bridges, a golden dirt track
// in the country, and kerb stones. The colours and the light are in painted_ground.gdshaderinc.
// Vertex colour: r stone, g how far inside the edge of a country road, b 1 where kerbs hold the road.
// UV.x 1 = 8.80 m across, UV.y 1 = 4.1667 m along the road. No parallax: curved roads would shear it.
#include "res://shaders/painted_ground.gdshaderinc"

uniform sampler2D dirt_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 road_tint = vec3(1.0);
uniform bool is_bridge_cobble_deck = false;
uniform bool is_segmented_curb = false;

varying vec3 v_world_pos;
varying vec4 v_road_col;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_road_col = COLOR;
}

// one kerb stone every 0.90 m, with a light worn edge and dark joints
vec3 paint_kerb(vec2 uv, vec2 xz) {
	float block = uv.y * 4.65;
	float joint = abs(fract(block) - 0.5) * 2.0;
	float groove = smoothstep(0.88, 0.985, joint);
	vec2 d = (vec2(uv.x) - vec2(0.24, 0.76)) / 0.08;
	float edge = exp(-d.x * d.x) * 0.385 + exp(-d.y * d.y) * 0.315;
	vec3 c = mix(vec3(0.66, 0.545, 0.375), vec3(0.82, 0.690, 0.490), paint_hash(vec2(floor(block), floor(uv.x * 2.0))));
	c *= mix(0.93, 1.06, paint_noise(xz * vec2(1.9, 2.3)));
	float stroke = dot(texture(painted_meadow, xz / 2.6).rgb, vec3(0.25, 0.65, 0.10)) / 0.265;
	c *= clamp(1.0 + (stroke - 1.0) * 0.55, 0.80, 1.18);
	c = mix(c, vec3(0.93, 0.84, 0.66), min(edge, 0.5));
	c = mix(c, vec3(0.95, 0.87, 0.70), smoothstep(0.70, 0.86, joint) * (1.0 - groove) * 0.45);
	return mix(c, vec3(0.27, 0.190, 0.125), groove * 0.8);
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	vec3 dx = dFdx(v_world_pos);
	vec3 dy = dFdy(v_world_pos);
	vec3 from_cam = v_world_pos - CAMERA_POSITION_WORLD;
	float cam_dist = length(from_cam);
	ALBEDO = vec3(1.0);
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
	if (is_segmented_curb) {
		pic_sun = paint_kerb(UV, xz);
		pic_shade = pic_sun * STONE_SHADE;
		pic_light = vec3(0.0, 0.75, 0.0);
	} else {
		float calm = smoothstep(16.0, 46.0, cam_dist) * 0.62;
		vec2 m = vec2(UV.y * 4.1667, UV.x * 8.80); // metres along and across the road
		vec3 stone = paint_floor(m, is_bridge_cobble_deck ? 0.44 : 0.36, dFdx(m), dFdy(m), calm) * road_tint;
		stone = moss_in_joints(stone, smoothstep(0.62, 0.86, paint_noise(xz * 0.05)) * 0.35 * (1.0 - calm));
		vec3 dirt = texture(dirt_albedo_tex, vec2(UV.x * 2.20, UV.y * 0.86)).rgb;
		vec2 rut = (vec2(UV.x) - vec2(0.31, 0.69)) / 0.11;
		dirt *= mix(1.02, 0.94, clamp(exp(-rut.x * rut.x) + exp(-rut.y * rut.y), 0.0, 1.0) * 0.45) * vec3(1.22, 1.10, 0.92);

		// Stone lies only where kerbs or the bridge hold it. Country roads run from dirt into the meadow.
		bool has_kerb = is_bridge_cobble_deck || v_road_col.b > 0.5;
		float inside = has_kerb ? 1.0 : clamp(v_road_col.g, 0.0, 1.0);
		float stone_w = 1.0;
		if (!is_bridge_cobble_deck) {
			float w = clamp(v_road_col.r, 0.0, 1.0) * (has_kerb ? 1.0 : smoothstep(0.72, 0.96, inside));
			w = clamp(w + (paint_noise(xz * 0.55) - 0.5) * 0.24 * w * (1.0 - w), 0.0, 1.0);
			stone_w = smoothstep(-0.16, 0.16, 2.0 * w - 1.0 + dot(stone, LUMA) * 0.46 - dot(dirt, LUMA) * 0.36);
		}
		pic_sun = mix(dirt, stone, stone_w);
		pic_shade = mix(dirt * DIRT_SHADE, stone * STONE_SHADE, stone_w);
		if (!has_kerb) {
			vec2 strokes = meadow_strokes(v_world_pos, vec3(0.0, 1.0, 0.0), from_cam, dx, dy);
			vec3 meadow = paint_meadow(v_world_pos, vec3(0.0, 1.0, 0.0), cam_dist, strokes, dx.xz, dy.xz);
			float ragged = (paint_noise(xz * 1.25) - 0.5) * 0.32 * (1.0 - inside);
			float road_w = smoothstep(0.28, 0.76, inside + (dot(pic_sun, LUMA) - dot(meadow, LUMA)) * 0.32 + ragged);
			pic_sun = mix(meadow, pic_sun, road_w);
			pic_shade = mix(meadow * MEADOW_SHADE, pic_shade, road_w);
		}
		float leaves = tree_shade(xz);
		vec2 ray = sun_ray_xz(v_world_pos);
		float close = 1.0 - smoothstep(9.0, 26.0, cam_dist);
		float court = court_shade(v_world_pos, ray, close, -from_cam.y) * stone_w; // the same as on the floor beside it
		float dots = max(smoothstep(0.02, 0.25, leaves) * mix(1.0, 0.35, smoothstep(16.0, 44.0, cam_dist)), step(0.01, court) * mix(0.10, 1.0, close));
		if (dots > 0.001) {
			dots *= sun_dots(ray);
		}
		float far_shade = smoothstep(0.30, 0.55, leaves + (paint_noise(xz * 0.85) - 0.42) * 0.13) * smoothstep(TREE_SHADOWS_END_M - 20.0, TREE_SHADOWS_END_M, cam_dist);
		pic_light = vec3(dots * 0.85, 0.0, max(max(far_shade, court), cloud_shade(xz, vec2(paint_noise(xz * 0.5), 0.5)) * 0.45));
	}
}
