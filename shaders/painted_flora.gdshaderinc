// Painted trees, bushes and flowers. A palette holds the colours: one row per plant, from deep shade on the left to
// highlight on the right. Sun, shadow, sky light and the painted leaf tone only choose the place in that row, so a
// plant never turns grey or pale. The mesh data is described in tools/blender_mcp/painted_flora/plant_mesh.py.
#include "res://shaders/painted_look.gdshaderinc"
#include "res://shaders/anime_sightline_cutaway.gdshaderinc"

uniform sampler2D flora_atlas : filter_linear_mipmap_anisotropic, repeat_disable; // r tone, g petal, b flower heart, a shape
uniform sampler2D flora_palette : source_color, filter_linear, repeat_disable;
uniform sampler2D bark_tone : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float leaf_row = 0.0;
uniform float leaf_row_b = 0.0; // second green, mixed in towards the top of the plant
uniform float petal_row = 6.0;
uniform float petal_rows = 1.0; // how many rows the instance may choose from
uniform float bark_row = 16.0;
uniform float tone_shift : hint_range(-0.5, 0.5) = 0.0;
uniform float shadow_take : hint_range(0.0, 1.0) = 0.92; // how dark the shadow of other things falls on the leaves
uniform float vary : hint_range(0.0, 1.0) = 0.0; // how much one plant differs from the next in warmth and lightness

// Distances to the camera in metres. The light version of a plant starts where the full one ends.
uniform float show_from = -100.0;
uniform float show_to = 100000.0;
uniform float change_m = 7.0; // width of the change; both versions share it pixel by pixel
uniform float cast_to = 100000.0; // up to this distance the plant casts a shadow, also where its full model is shown
uniform bool shrink_away = false; // small plants sink into the ground at the end of their distance

global uniform vec4 g_world_wind_vec;
global uniform vec4 g_world_wind_travel;
global uniform vec4 g_world_wind_gust;

const float HEART_ROW = 19.0;
const float CAST_FADE_M = 8.0; // over the last metres the shadow shrinks away instead of vanishing at once
const float CUT = 0.42;
const float SWAY = 0.06;

varying vec3 v_world_pos;
varying vec3 v_leaf; // r sky light, g chance, b wind
varying vec3 v_plant; // r petal colour, g warmth, b lightness of this plant
varying float v_kind; // 1 cut out leaf, 0 solid leaf or petal, -1 wood
varying float v_up;
varying float v_below; // 1 when the camera looks up at it against the sky
varying float v_cutaway; // 1 where leaves between the camera and the player open up; shadows stay whole
varying vec2 v_change; // the part of the dither pattern that shows this version
varying vec3 v_paint; // tone, petal, heart

vec3 from_row(float row, float t) {
	return textureLod(flora_palette, vec2((0.5 + clamp(t, 0.0, 1.0) * 255.0) / 256.0, (floor(row + 0.5) + 0.5) / 32.0), 0.0).rgb;
}

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	bool to_shadow = PROJECTION_MATRIX[3][3] > 0.5;
	float cam_dist = distance(foot, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	v_change = to_shadow ? vec2(0.0, 1.0) : clamp((cam_dist - vec2(show_to, show_from)) / change_m + 0.5, 0.0, 1.0);
	v_leaf = COLOR.rgb;
	v_plant = INSTANCE_CUSTOM.rgb;
	v_kind = UV2.x;
	v_cutaway = to_shadow ? 0.0 : 1.0;
	float there = to_shadow ? clamp((cast_to - cam_dist) / CAST_FADE_M, 0.0, 1.0) : 1.0;
	if (v_change.x >= 1.0 || v_change.y <= 0.0 || there <= 0.0) {
		VERTEX = foot; // this version is not wanted here: the whole plant shrinks to a point
	} else {
		vec3 to_cam = CAMERA_POSITION_WORLD - VERTEX;
		to_cam = to_shadow ? INV_VIEW_MATRIX[2].xyz : to_cam / max(length(to_cam), 0.001);
		if (CUSTOM0.w > 0.5) {
			// a leaf cluster turns to the camera like one dab of a brush, so the crown has a soft outline from every side
			vec3 to_middle = mat3(MODEL_MATRIX) * CUSTOM0.xyz;
			vec3 face = normalize(mix(to_cam, NORMAL, 0.30));
			vec3 side = normalize(cross(abs(face.y) > 0.96 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0), face));
			vec2 corner = sign(fract(UV * 4.0) - 0.5);
			float roll = UV2.y * TAU;
			corner = mat2(vec2(cos(roll), sin(roll)), vec2(-sin(roll), cos(roll))) * corner;
			vec3 way = side * corner.x + cross(face, side) * corner.y;
			VERTEX += to_middle + way * length(to_middle) * 0.70711;
			NORMAL = normalize(NORMAL + way * 0.42);
		} else if (CUSTOM0.w < -0.5) {
			VERTEX += to_cam * CUSTOM0.x * length(MODEL_MATRIX[0].xyz); // flowers of a bush stand in front of its leaves
		}
		float windy = step(0.5, g_world_wind_gust.w);
		float speed = length(g_world_wind_vec.xz);
		vec2 dir = speed > 0.05 ? g_world_wind_vec.xz / speed : vec2(0.89, 0.45);
		float force = mix(1.0, clamp(0.35 + speed / 7.5, 0.25, 2.2), windy);
		float t = mix(TIME * 1.7, g_world_wind_travel.w * 1.1, windy);
		float gust = sin(dot(foot.xz, dir) * 0.24 - t) * 0.6 + sin(dot(foot.xz, vec2(-dir.y, dir.x)) * 0.31 + t * 0.7) * 0.25 + 0.25;
		float flutter = sin(dot(VERTEX, vec3(2.9, 2.3, 2.6)) + t * 2.6) * 0.35;
		VERTEX += vec3(dir.x, -0.12, dir.y) * (gust + flutter) * SWAY * force * COLOR.b * COLOR.b;
		VERTEX = foot + (VERTEX - foot) * (shrink_away ? there * (1.0 - v_change.x) : there); // at last, with the wind in it
	}
	v_up = NORMAL.y;
	v_world_pos = VERTEX;
	vec3 seen = VERTEX - CAMERA_POSITION_WORLD;
	v_below = smoothstep(0.10, 0.55, seen.y / max(length(seen), 0.001));
}

void fragment() {
	float pattern = eval_ign_dither(FRAGCOORD.xy);
	if ((!shrink_away && pattern < v_change.x) || pattern >= v_change.y
			|| (v_cutaway > 0.5 && should_discard_sightline(v_world_pos, CAMERA_POSITION_WORLD, FRAGCOORD.xy))) {
		discard;
	}
	ALPHA = 1.0;
	ALPHA_SCISSOR_THRESHOLD = CUT;
	if (v_kind < -0.5) {
		v_paint = vec3(mix(0.5, texture(bark_tone, UV).r, 0.45), 0.0, 0.0);
	} else {
		vec4 s = texture(flora_atlas, UV);
		v_paint = s.rgb;
		if (v_kind > 0.5) {
			// keep the shapes full from far away, where the mipmaps get thin
			vec2 px = UV * vec2(textureSize(flora_atlas, 0));
			float mip = 0.5 * log2(max(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px))), 1.0));
			float leaf = clamp(s.a * (1.0 + 0.22 * mip), 0.0, 1.0);
#ifdef SOFT_EDGES
			ALPHA = leaf;
			ALPHA_ANTIALIASING_EDGE = CUT;
			ALPHA_TEXTURE_COORDINATE = px;
#else
			ALPHA = step(CUT, leaf); // nothing in between: the paint strokes take only what has alpha 1
#endif
		}
	}
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL; // the shading follows the round clump, not the single card
	ALBEDO = vec3(1.0);
	ROUGHNESS = 1.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		bool wood = v_kind < -0.5;
		float sky = v_leaf.r * (0.62 + 0.38 * v_up);
		float lit = smoothstep(-0.30, 0.80, dot(NORMAL, LIGHT)) * mix(1.0, ATTENUATION, wood ? 0.92 : shadow_take);
		float through = pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 4.0) * 0.16 * v_leaf.r;
		float t = 0.02 + 0.30 * sky + 0.50 * lit * (0.40 + 0.60 * v_leaf.r) + through;
		t += (v_leaf.g - 0.5) * 0.07 + (v_plant.b - 0.5) * 0.10 * vary;
		vec3 c;
		if (wood) {
			c = from_row(bark_row, max(t + 0.06, 0.21) + (v_paint.r - 0.5) * 0.62); // boughs inside the crown stay brown, never black
		} else if (v_paint.b > 0.5) {
			c = from_row(HEART_ROW, t + tone_shift + (v_paint.r - 0.5) * 0.50 + 0.1);
		} else if (v_paint.g > 0.5) {
			// petals let light through: never as dark as leaves, and glowing against the sky
			float glow = 0.38 * mix(0.42, 1.0, v_below);
			float row = petal_row + floor(clamp(v_plant.r, 0.0, 0.999) * petal_rows);
			c = from_row(row, mix(t + tone_shift, 0.62, glow) + through * 1.2 + (v_paint.r - 0.5) * 0.72 + 0.10);
		} else {
			float leaf_t = t + tone_shift + (v_paint.r - 0.5) * 0.62;
			c = from_row(leaf_row, leaf_t);
			if (leaf_row_b != leaf_row) {
				c = mix(c, from_row(leaf_row_b, leaf_t), smoothstep(0.35, 0.95, v_leaf.b * 0.7 + v_leaf.g * 0.5));
			}
		}
		vec3 own = mix(vec3(0.90, 1.0, 1.08), vec3(1.10, 1.01, 0.88), v_plant.g);
		c *= mix(vec3(1.0), own, vary * (1.0 - 0.55 * step(0.5, v_paint.g)));
		DIFFUSE_LIGHT += light_for_picture(c * mix(mood_shade, mood_sun, lit));
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.04;
	}
}
