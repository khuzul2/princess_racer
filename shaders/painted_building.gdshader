shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, ambient_light_disabled, specular_disabled;

// Castles and the aqueduct in the painted light of the ground: warm in the sun, blue in the shade and in every corner.
// The paint is in the model, see tools/blender_mcp/painted_flora/building_parts.py:
//   COLOR  r g b the paint          UV     metres along a wall and up
//   UV2.x  0 smooth, 1 courses of stone, 2 rows of slates, 3 a window       UV2.y  open sky, 0 in a corner to 1
#include "res://shaders/painted_ground.gdshaderinc"

uniform float far_air : hint_range(0.0, 1.0) = 0.4; // how pale and blue it stands in the air from 170 m on
uniform vec3 tint : source_color = vec3(1.0); // for the walls
uniform float evening = 0.0; // 0 by day to 1 at night, when the windows are lit
uniform float ivy : hint_range(0.0, 1.0) = 0.6; // how much of the walls it has climbed, 0 for none
uniform float moss : hint_range(0.0, 1.0) = 0.45; // on all that is level

const float STONE_M = 0.62; // height of a course of stone
const float SLATE_M = 0.36; // and of a row of slates
const float LEAF_M = 0.24; // an ivy leaf

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying float v_high; // above the foot of the building, because UV starts anew on every wall

void vertex() {
	v_high = VERTEX.y;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

// Leaves of ivy that lie over each other. grown: how far it covers this place, below 0 not at all, from 1 on fully.
// Gives the paint of the leaf on top, and in a whether there is one.
vec4 ivy_leaves(vec2 m, float grown, float blurred) {
	vec2 q = m / LEAF_M;
	ivec2 cell = ivec2(floor(q));
	float top = -1.0;
	vec3 seen = vec3(0.0); // the leaf's own number, its light half, its rim; where thick ivy shows no leaf it is dark
	for (int i = 0; i < 9; i++) {
		vec2 c = vec2(cell + ivec2(i % 3 - 1, i / 3 - 1));
		float own = paint_hash(c + 5.1);
		if (own <= top || paint_hash(c + 23.7) > grown) {
			continue; // lies below another one, or has not grown
		}
		vec2 d = q - c - 0.5 - (vec2(paint_hash(c + 17.3), paint_hash(c + 41.9)) - 0.5) * 0.9;
		float turn = (own - 0.5) * 1.8;
		d = vec2(d.x * cos(turn) - d.y * sin(turn), d.x * sin(turn) + d.y * cos(turn));
		float reach = length(vec2(d.x * mix(1.75, 1.05, smoothstep(-0.60, 0.35, d.y)), d.y * 0.92)); // it ends in a point below
		if (reach < 0.66) {
			top = own;
			seen = vec3(own, smoothstep(-0.10, 0.10, d.x + d.y * 0.4), smoothstep(0.42, 0.64, reach));
		}
	}
	float there = max(step(0.0, top), max(smoothstep(0.80, 1.30, grown), blurred * smoothstep(0.15, 0.75, grown)));
	vec3 leaf = mix(MEADOW_DARK * vec3(0.62, 0.74, 1.10), MEADOW_LIGHT * vec3(0.72, 0.80, 1.0), smoothstep(0.30, 1.0, seen.x));
	leaf *= mix(0.80, 1.16, seen.y) * mix(1.0, 0.70, seen.z);
	return vec4(mix(leaf, mix(MEADOW_DARK, MEADOW_MID, 0.45) * vec3(0.85, 0.88, 1.1), blurred), there);
}

void fragment() {
	vec3 n = normalize(FRONT_FACING ? v_world_nrm : -v_world_nrm);
	float stone = step(0.5, UV2.x) * step(UV2.x, 1.5);
	float slate = step(1.5, UV2.x) * step(UV2.x, 2.5);
	float glass = step(2.5, UV2.x);
	float air = far_air * smoothstep(45.0, 170.0, distance(v_world_pos, CAMERA_POSITION_WORLD));
	air *= mix(1.0, 0.60, slate);
	float open = UV2.y;
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	float pixel_m = max(length(dx), length(dy));
	float broad = paint_noise(UV * 0.23 + 3.0);

	vec3 paint = COLOR.rgb * mix(tint, vec3(1.0), max(slate, glass));
	if (stone > 0.5) {
		// here the courses show, there the painter left them out; from far away a few large stones stand for many
		vec3 laid = mix(paint_slabs(UV, STONE_M, dx, dy), paint_slabs(UV + 3.7, STONE_M * 3.4, dx, dy), smoothstep(0.03, 0.11, pixel_m)) / STONE_MEAN;
		paint *= mix(vec3(1.0), laid, mix(0.25, 0.90, smoothstep(0.36, 0.62, broad)) * (1.0 - air));
		paint *= mix(vec3(0.90, 0.93, 0.98), vec3(1.06, 1.02, 0.96), paint_noise(UV * vec2(1.1, 0.16) + 9.0)); // rain
	} else if (slate > 0.5) {
		float laid = dot(paint_slabs(UV, SLATE_M, dx, dy) / STONE_MEAN, LUMA);
		paint *= mix(1.0, laid * laid, 0.8 * (1.0 - air));
		paint *= mix(vec3(0.82, 0.90, 0.96), vec3(1.40, 1.22, 1.06), broad);
	}
	pic_sun = paint * mix(0.74, 1.0, smoothstep(0.10, 0.75, open));
	pic_shade = paint * CLIFF_SHADE * mix(vec3(0.52, 0.56, 0.66), vec3(1.12), smoothstep(0.05, 0.85, open));

	// moss lies where rain stays, ivy climbs up from the ground
	float leaf = paint_noise(UV * 2.6 + 5.0) * 0.6 + paint_noise(UV * 6.3) * 0.4;
	float mossy = smoothstep(0.66, 0.84, n.y + (leaf - 0.5) * 0.40) * moss * (1.0 - slate) * (1.0 - glass);
	vec4 green = vec4(mix(MEADOW_DARK * 0.80, MEADOW_LIGHT, smoothstep(0.35, 0.75, leaf)) * vec3(0.95, 0.94, 1.15), mossy);
	if (stone > 0.5 && ivy > 0.0) {
		float high = (paint_noise(vec2(UV.x * 0.16 + v_world_pos.z * 0.05, 1.5)) - 0.62 + 0.30 * ivy) * 26.0;
		high -= v_high;
		float grown = min(high * 0.6 + 0.5, high * 0.24 + (broad - 0.5) * 2.4 + (leaf - 0.5) * 1.1);
		if (grown > 0.0) {
			float blurred = smoothstep(0.25, 0.75, pixel_m / LEAF_M);
			vec4 leaves = ivy_leaves(UV, grown, blurred);
			// every stem throws a soft shadow on the wall beside it
			pic_sun *= mix(vec3(1.0), vec3(0.74, 0.78, 0.86), smoothstep(0.0, 0.5, grown));
			green = leaves.a > green.a ? leaves : green;
		}
	}
	pic_sun = mix(pic_sun, green.rgb, green.a);
	pic_shade = mix(pic_shade, green.rgb * MEADOW_SHADE, green.a);

	pic_sun = mix(pic_sun, vec3(0.640, 0.710, 0.790), air);
	pic_shade = mix(pic_shade, vec3(0.330, 0.450, 0.650), air);
	pic_light = vec3(0.0, 1.0, cloud_shade(v_world_pos.xz, vec2(0.5)) * 0.6 * (1.0 - air));

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = vec3(1.0);
	ROUGHNESS = 1.0;
	EMISSION = light_for_picture(vec3(1.0, 0.66, 0.26)) * glass * smoothstep(0.35, 1.0, evening);
}
