shader_type spatial;
render_mode depth_draw_opaque, ambient_light_disabled, specular_disabled;

// Ground of the Proving Grounds in the look of a painted anime film: meadow, stone slabs, dirt and cliff.
// Vertex colour: r stone, g dirt, b rock, a wet. The colours and the light are in painted_ground.gdshaderinc.
#include "res://shaders/painted_ground.gdshaderinc"

uniform sampler2D dirt_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 eyrie_center_xz = vec2(64.0, -58.0); // the platform of the flying mounts
uniform vec4 ramp = vec4(17.0, -13.0, 47.0, -42.0); // x and z of its foot and of its top
uniform vec2 ramp_rise = vec2(0.55, 22.0); // the heights of both; the top is as high as the platform
uniform vec4 bridge = vec4(9999.0, 9999.0, 0.0, 1.0); // x and z of its middle, x and z of its direction

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying vec4 v_splat;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_splat = COLOR;
}

// stepping stones that lead through the garden north of the brook: 1 on a stone
float stepping_stones(vec2 xz) {
	if (xz.x < -55.0 || xz.x > 10.0 || xz.y < -122.0 || xz.y > -86.0) {
		return 0.0;
	}
	float path_z = -106.5 - 5.5 * sin(clamp((xz.x + 54.0) / 62.0, 0.0, 1.0) * PI) + 2.2 * sin(xz.x * 0.14);
	float brook_z = -54.0 + xz.x * 0.24 + sin(xz.x * 0.045) * 9.5 - smoothstep(8.0, 39.0, xz.x) * 22.5;
	float dry = smoothstep(8.5, 12.0, abs(xz.y - brook_z));
	if (abs(xz.y - path_z) > 2.2 || dry < 0.05) {
		return 0.0;
	}
	float s = xz.x * 1.03 / 1.52;
	float stone = floor(s);
	vec2 d = vec2((fract(s) - 0.5) * 1.52, xz.y - path_z + (mod(stone, 2.0) < 0.5 ? 0.24 : -0.24));
	float r = length(d / vec2(0.52, 0.66)) + (paint_noise(xz * 2.3 + vec2(stone * 0.7, 1.3)) - 0.5) * 0.18;
	return (1.0 - smoothstep(0.74, 0.98, r)) * dry;
}

// The courtyard: three rings of curved terracotta slabs, and wide courses that show from the air.
vec3 paint_courtyard(vec3 floor_paint, vec2 xz, float cam_dist, float calm, vec2 dx, vec2 dy) {
	float r = length(xz);
	float ring_r = r < 10.0 ? 6.4 : (r < 17.5 ? 13.6 : 21.4);
	float off = abs(r - ring_r);
	float band = 1.0 - smoothstep(0.42, 0.45, off);
	float line = 1.0 - smoothstep(0.012, 0.030, abs(off - 0.45));
	if (band > 0.0) {
		vec2 out_dir = xz / max(r, 0.01);
		vec2 along = vec2(-out_dir.y, out_dir.x);
		float stretch = ring_r / max(r, 0.01);
		vec2 m = vec2(atan(xz.y, xz.x) * ring_r, r - ring_r + 0.45 + ring_r * 8.1);
		vec2 ring_dx = vec2(dot(dx, along) * stretch, dot(dx, out_dir));
		vec2 ring_dy = vec2(dot(dy, along) * stretch, dot(dy, out_dir));
		vec3 ring = mix(paint_slabs(m, 0.45, ring_dx, ring_dy), STONE_MEAN, calm * 0.8);
		floor_paint = mix(floor_paint, ring * vec3(0.80, 0.62, 0.52), band);
	}
	floor_paint = mix(floor_paint, vec3(0.24, 0.165, 0.110), line * (1.0 - calm) * 0.85);
	float course = floor(r / 2.4);
	float slab = floor((atan(xz.y, xz.x) / TAU + 0.5) * floor(course * 5.0 + 9.0) + course * 0.37);
	float from_afar = smoothstep(24.0, 60.0, cam_dist) * (1.0 - band);
	return floor_paint * mix(1.0, mix(0.90, 1.08, paint_hash(vec2(slab, course))), from_afar);
}

// one copy of the picture per 1 / scale metres, laid on from the three sides with the weights w
vec3 cliff_from_sides(float scale, vec2 shift, vec3 w, vec3 dx, vec3 dy) {
	vec3 p = v_world_pos * scale;
	dx *= scale;
	dy *= scale;
	return textureGrad(cliff_albedo_tex, p.zy + shift, dx.zy, dy.zy).rgb * w.x
		+ textureGrad(cliff_albedo_tex, p.xz + shift, dx.xz, dy.xz).rgb * w.y
		+ textureGrad(cliff_albedo_tex, p.xy + shift, dx.xy, dy.xy).rgb * w.z;
}

void fragment() {
	vec3 dx = dFdx(v_world_pos);
	vec3 dy = dFdy(v_world_pos);
	vec2 xz = v_world_pos.xz;
	float r = length(xz);
	vec3 from_cam = v_world_pos - CAMERA_POSITION_WORLD;
	float cam_dist = length(from_cam);
	float n_macro = paint_noise(xz * 0.045);
	float n_mid = paint_noise(xz * 0.19);
	float n_edge = (paint_noise(xz * 0.85) - 0.5) * 0.26;

	// bare rock on steep slopes only at the eyrie, there down to the foot on the side of the river, and at the waterfall
	float to_platform = distance(xz, eyrie_center_xz);
	float new_rocks = 1.0 - smoothstep(40.0, 46.0, to_platform); // around them rock, grass and moss meet in painted lines, not at the brook and the mill
	float river_side = (1.0 - smoothstep(48.0, 56.0, xz.x)) * (1.0 - smoothstep(-40.0, -32.0, xz.y));
	float cliffs = max(
		1.0 - smoothstep(mix(24.0, 26.0, river_side), mix(30.0, 38.0, river_side), to_platform),
		1.0 - smoothstep(14.0, 25.0, distance(xz, vec2(-46.0, -64.0)))
	);
	// at the edge of the platform the smoothed normal is still level where the triangle itself already falls down the cliff
	vec3 side = cross(dx, dy);
	side *= (side.y < 0.0 ? -1.0 : 1.0) / max(length(side), 1e-9);
	float own_level = side.y;
	float level = v_world_nrm.y - max(v_world_nrm.y - 0.12 - own_level, 0.0) * cliffs * smoothstep(11.0, 15.0, v_world_pos.y);
	// The paving of the platform and its ramp ends below the balustrades, and sooner where the ground falls. Its corners
	// lie too far apart for that line, so it is drawn here; only the courtyard takes its paving from its corners.
	vec2 way = ramp.zw - ramp.xy;
	float along = clamp(dot(xz - ramp.xy, way) / dot(way, way), 0.0, 1.0);
	float ramp_y = mix(ramp_rise.x, ramp_rise.y, along * along * (3.0 - 2.0 * along));
	float off_ramp = distance(xz, ramp.xy + way * along) + max(ramp_y - v_world_pos.y - 0.3, 0.0) * 4.0;
	float off_platform = to_platform - 14.1 + max(ramp_rise.y - v_world_pos.y - 0.3, 0.0) * 4.0;
	float w_stone = clamp(v_splat.r + n_edge * v_splat.r * (1.0 - v_splat.r), 0.0, 1.0);
	w_stone = max(w_stone, 1.0 - smoothstep(5.0, 5.3, min(off_ramp, off_platform) + n_edge * 0.8));
	float line_noise = (n_mid - 0.5) * 0.30 + n_edge * 0.6;
	float rocky = cliffs * (1.0 - smoothstep(0.56, 0.79, level));
	rocky = mix(rocky, smoothstep(0.46, 0.54, rocky + line_noise), new_rocks) * (1.0 - w_stone);
	// the ground shows in the gap between the bridge and the road: stone there, no strip of grass
	vec2 off_bridge = abs(vec2(dot(xz - bridge.xy, bridge.zw), dot(xz - bridge.xy, vec2(-bridge.w, bridge.z))));
	w_stone = max(w_stone, step(6.0, off_bridge.x) * step(off_bridge.x, 12.0) * step(off_bridge.y, 3.9));
	float w_dirt = clamp(v_splat.g + n_edge * v_splat.g * (1.0 - v_splat.g), 0.0, 1.0) * (1.0 - w_stone * 0.85);
	// a steep bank below the cliff is bare rock, no mud
	float bank = new_rocks * (1.0 - smoothstep(0.80, 0.93, own_level)) * smoothstep(0.15, 0.40, w_dirt);
	rocky = max(rocky, bank);
	w_dirt *= 1.0 - rocky * new_rocks;
	float bed = mix(v_splat.b, smoothstep(0.47, 0.53, v_splat.b + line_noise), 1.0 - smoothstep(26.0, 38.0, to_platform));
	float w_cliff = clamp(max(bed, rocky) + n_edge * 0.35 * rocky, 0.0, 1.0);
	float w_meadow = 1.0 - clamp(max(w_stone + w_cliff, w_dirt), 0.0, 1.0); // no grass between paving and bare rock

	vec2 strokes = vec2(0.5);
	vec3 meadow = MEADOW_MID;
	if (max(w_meadow, w_cliff) > 0.005) {
		strokes = meadow_strokes(v_world_pos, v_world_nrm, from_cam, dx, dy);
		meadow = paint_meadow(v_world_pos, v_world_nrm, cam_dist, strokes, dx.xz, dy.xz);
		meadow *= mix(vec3(1.0), vec3(0.55, 0.72, 0.80), tree_cover(xz) * 0.45);
		float stepping = stepping_stones(xz) * (1.0 - smoothstep(40.0, 80.0, cam_dist)); // from afar only a dotted line
		if (stepping > 0.01) {
			meadow = mix(meadow, paint_floor(xz, 0.42, dx.xz, dy.xz, 0.1), stepping);
		}
	}

	vec3 stone = STONE_MEAN;
	if (w_stone > 0.005) {
		float calm = smoothstep(16.0, 46.0, cam_dist) * 0.72;
		stone = paint_floor(xz, 0.46, dx.xz, dy.xz, calm);
		if (r < 26.2) {
			stone = paint_courtyard(stone, xz, cam_dist, calm, dx.xz, dy.xz);
		}
		stone = moss_in_joints(stone, smoothstep(0.56, 0.80, n_mid) * 0.45 * (1.0 - calm));
	}
	vec3 dirt = meadow;
	if (w_dirt > 0.005) {
		dirt = textureGrad(dirt_albedo_tex, xz * 0.26, dx.xz * 0.26, dy.xz * 0.26).rgb * mix(0.94, 1.05, n_macro) * vec3(1.22, 1.10, 0.92);
	}
	vec3 cliff = meadow;
	if (w_cliff > 0.005) {
		vec3 w = pow(abs(mix(v_world_nrm, side, bank)), vec3(5.0)) + vec3(0.0001); // almost always one side alone: two pictures on top of each other blur
		w /= w.x + w.y + w.z;
		vec2 warp = (vec2(n_mid, n_macro) - 0.5) * 0.16;
		cliff = cliff_from_sides(0.0728, warp, w, dx, dy);
		cliff = mix(cliff, cliff_from_sides(0.0728 * 0.37, warp * 0.37 + vec2(0.41, 0.19), w, dx, dy), 0.35);
		cliff *= mix(vec3(0.94, 0.93, 0.91), vec3(1.04, 1.02, 0.98), n_macro) * vec3(1.02, 0.97, 0.92);
		float rain = min(level, own_level + 0.06) + (n_mid - 0.5) * 0.22 + n_edge * 0.4;
		float moss = mix(smoothstep(0.32, 0.66, level + (n_mid - 0.5) * 0.28) * 0.58, smoothstep(0.62, 0.66, rain) * 0.80, new_rocks);
		cliff = mix(cliff, meadow * 0.90, moss); // moss only where rain stays
	}

	// Light parts of a layer stand higher, so one ground runs out into the joints and hollows of the next.
	vec4 high = vec4(0.286, 0.10 + dot(dirt, LUMA) * 0.30, dot(stone, LUMA) * 0.62, dot(cliff, LUMA) * 0.60);
	vec4 w = vec4(w_meadow, w_dirt, w_stone, w_cliff);
	vec4 b = mix(vec4(-2.0), w + high, step(vec4(0.005), w));
	b = max(b - max(max(b.x, b.y), max(b.z, b.w)) + 0.24, 0.0);
	b *= b;
	b /= b.x + b.y + b.z + b.w;

	float wet = clamp(v_splat.a, 0.0, 1.0) * 0.5;
	pic_sun = (meadow * b.x + dirt * b.y + stone * b.z + cliff * b.w) * mix(vec3(1.0), vec3(0.62, 0.70, 0.72), wet);
	// on a hillside that lies in the shade only the light of the sky shows the strokes
	float hillside = 1.0 - smoothstep(0.80, 0.93, v_world_nrm.y);
	vec3 meadow_shade = MEADOW_SHADE * clamp(1.0 + hillside * ((strokes.x - 0.5) * 0.55 + (strokes.y - 0.5) * 1.10), 0.45, 1.55);
	pic_shade = meadow * meadow_shade * b.x + dirt * DIRT_SHADE * b.y + stone * STONE_SHADE * b.z + cliff * CLIFF_SHADE * b.w;
	pic_shade *= mix(vec3(1.0), vec3(0.70, 0.78, 0.84), wet);
	float clouds = cloud_shade(xz, strokes);
	// Near the camera the shadows of the trees come from their models. Farther away, where the light tree models
	// cast none, the crowns in the canopy mask paint one calm shape of shade.
	float leaves = tree_shade(xz);
	float close = 1.0 - smoothstep(9.0, 26.0, cam_dist);
	float rim = 0.0;
	vec2 ray = sun_ray_xz(v_world_pos);
	if (r < 27.0) {
		// the shade of the trees around the courtyard reaches in from its rim
		float big = paint_noise(ray * 0.17 + 3.0) * 0.62 + paint_noise(ray * 0.39 + 8.0) * 0.38;
		float leaf = paint_noise(ray * 1.9) * 0.6 + paint_noise(ray * 4.4) * 0.4;
		float reach = smoothstep(-6.0, 25.0, r + (big - 0.5) * 9.0);
		rim = smoothstep(0.50, 0.57, big * 0.55 + reach * 0.50 + (leaf - 0.5) * mix(0.05, 0.26, close) - 0.06) * b.z;
		rim *= 1.0 - smoothstep(9.0, 22.0, -from_cam.y);
	}
	float dots = 0.0;
	if (max(leaves - 0.02, rim) > 0.01) {
		dots = sun_dots(ray) * mix(0.10, 1.0, close) * max(smoothstep(0.02, 0.25, leaves), step(0.01, rim));
	}
	float far_shade = smoothstep(0.30, 0.55, leaves + (n_edge + 0.02) * 0.5) * smoothstep(TREE_SHADOWS_END_M - 20.0, TREE_SHADOWS_END_M, cam_dist) * step(27.0, r);
	pic_light = vec3(dots * 0.85, 1.0 - b.z, max(max(rim, far_shade), clouds * mix(0.45, 0.86, b.x)));

	// broad brush strokes on the slopes of the meadow
	float stroke = (paint_noise(vec2(xz.x * 0.28 + xz.y * 0.12, xz.y * 0.68 - xz.x * 0.09)) - 0.5) * 0.66
		+ (paint_noise(vec2(xz.x * 0.78 + xz.y * 0.26, xz.y * 1.65)) - 0.5) * 0.34;
	vec3 n = normalize(v_world_nrm + vec3(0.10, 0.0, 0.07) * stroke * b.x);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = vec3(1.0);
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
}
