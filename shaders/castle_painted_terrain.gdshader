shader_type spatial;
render_mode depth_draw_opaque, ambient_light_disabled, specular_disabled;

// Painted English countryside ground for the Castle Screen: uses the exact meadow brush strokes,
// tuft map, cloud shade, canopy shade, and film-curve lighting of the Royal Proving Grounds
// (painted_ground.gdshaderinc), plus vertex-color splats for the dirt lane, ploughed rows,
// wheat stubble earth, vegetable garden loam, and distant rolling field patchwork.
// Vertex colour channels:
//   r = dirt lane & gate earth verge
//   g = ploughed earth rows
//   b = crop soil (wheat golden stubble when a < 0.5, dark garden loam when a >= 0.5)
//   a = pasture patchwork warmth (when b < 0.05) or garden-loam flag (when b >= 0.05)
#include "res://shaders/painted_ground.gdshaderinc"

uniform sampler2D dirt_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

const vec3 PLOUGH_CREST = vec3(0.41, 0.25, 0.13);
const vec3 PLOUGH_TROUGH = vec3(0.15, 0.095, 0.052);
const vec3 PLOUGH_SHADE = vec3(0.27, 0.31, 0.52);
const vec3 WHEAT_EARTH = vec3(0.56, 0.43, 0.15);
const vec3 GARDEN_LOAM = vec3(0.22, 0.14, 0.08);

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying vec4 v_splat;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_splat = COLOR;
}

void fragment() {
	vec3 dx = dFdx(v_world_pos);
	vec3 dy = dFdy(v_world_pos);
	vec2 xz = v_world_pos.xz;
	vec3 from_cam = v_world_pos - CAMERA_POSITION_WORLD;
	float cam_dist = length(from_cam);

	float n_macro = paint_noise(xz * 0.045);
	float n_mid = paint_noise(xz * 0.19);
	float n_edge = (paint_noise(xz * 0.85) - 0.5) * 0.24;

	float w_dirt = clamp(v_splat.r + n_edge * v_splat.r * (1.0 - v_splat.r), 0.0, 1.0);
	float w_plough = clamp(v_splat.g + n_edge * 0.45 * v_splat.g * (1.0 - v_splat.g), 0.0, 1.0) * (1.0 - w_dirt * 0.85);
	float w_crop = clamp(v_splat.b + n_edge * 0.45 * v_splat.b * (1.0 - v_splat.b), 0.0, 1.0) * (1.0 - max(w_dirt, w_plough) * 0.85);
	float w_meadow = clamp(1.0 - clamp(w_dirt + w_plough + w_crop, 0.0, 1.0), 0.0, 1.0);

	vec2 strokes = meadow_strokes(v_world_pos, v_world_nrm, from_cam, dx, dy);
	vec3 meadow = paint_meadow(v_world_pos, v_world_nrm, cam_dist, strokes, dx.xz, dy.xz);
	meadow *= mix(vec3(1.0), vec3(0.55, 0.72, 0.80), tree_cover(xz) * 0.45);

	// Distant rolling Cotswold field patchwork variation (warm clover hay vs deeper emerald pasture)
	if (v_splat.b < 0.05 && v_splat.a > 0.01) {
		float patch_t = clamp(v_splat.a, 0.0, 1.0);
		vec3 hay_tint = mix(vec3(0.86, 0.94, 0.80), vec3(1.18, 1.06, 0.72), patch_t);
		meadow *= mix(vec3(1.0), hay_tint, smoothstep(26.0, 62.0, cam_dist) * 0.55);
	}

	vec3 dirt_tex = textureGrad(dirt_albedo_tex, xz * 0.24, dx.xz * 0.24, dy.xz * 0.24).rgb;
	vec3 dirt = dirt_tex * mix(0.92, 1.08, n_macro) * vec3(1.20, 1.08, 0.90);

	// Ploughed rows angled softly across the left hillside (parallel sculpted ridges & deep moist furrows)
	vec3 plough = PLOUGH_CREST;
	vec3 furrow_nrm_off = vec3(0.0);
	if (w_plough > 0.005) {
		// Rotate ~20 deg so furrows run gracefully along the hillside contours
		vec2 f_dir = vec2(0.9397, 0.3420);
		vec2 f_perp = vec2(-0.3420, 0.9397);
		float across = dot(xz, f_perp);
		float along = dot(xz, f_dir);
		float wobble = (paint_noise(vec2(along * 0.16, across * 0.12)) - 0.5) * 0.24;
		float phase = (across * 1.18 + wobble) * TAU;
		float ridge = 0.5 + 0.5 * sin(phase);
		float slope_cos = cos(phase);
		float clod = paint_noise(xz * 2.4) * 0.55 + paint_noise(xz * 5.8) * 0.45;
		plough = mix(PLOUGH_TROUGH, PLOUGH_CREST, smoothstep(0.08, 0.92, ridge));
		plough *= mix(0.84, 1.16, clod) * mix(vec3(0.92), dirt_tex * 1.32, 0.42);
		furrow_nrm_off = vec3(f_perp.x, 0.0, f_perp.y) * (slope_cos * 0.44 * w_plough);
	}

	// Crop earth: golden wheat field floor or dark kitchen-garden loam
	vec3 crop_soil = WHEAT_EARTH;
	if (w_crop > 0.005) {
		bool is_garden = (v_splat.a >= 0.45);
		if (is_garden) {
			crop_soil = GARDEN_LOAM * mix(0.82, 1.18, n_mid) * mix(vec3(0.88), dirt_tex * 1.25, 0.35);
		} else {
			float row_w = 0.5 + 0.5 * sin((xz.x * 0.95 + xz.y * 0.35) * 4.5);
			crop_soil = WHEAT_EARTH * mix(0.86, 1.12, row_w * 0.55 + n_mid * 0.45) * mix(vec3(0.92), dirt_tex * 1.22, 0.38);
		}
	}

	float total_w = max(w_meadow + w_dirt + w_plough + w_crop, 0.0001);
	vec4 b = vec4(w_meadow, w_dirt, w_plough, w_crop) / total_w;

	pic_sun = meadow * b.x + dirt * b.y + plough * b.z + crop_soil * b.w;

	float hillside = 1.0 - smoothstep(0.80, 0.93, v_world_nrm.y);
	vec3 meadow_shade = MEADOW_SHADE * clamp(1.0 + hillside * ((strokes.x - 0.5) * 0.55 + (strokes.y - 0.5) * 1.10), 0.45, 1.55);
	pic_shade = meadow * meadow_shade * b.x + dirt * DIRT_SHADE * b.y + plough * PLOUGH_SHADE * b.z + crop_soil * DIRT_SHADE * b.w;

	float clouds = cloud_shade(xz, strokes);
	float leaves = tree_shade(xz);
	float close = 1.0 - smoothstep(10.0, 32.0, cam_dist);
	vec2 ray = sun_ray_xz(v_world_pos);
	float dots = 0.0;
	if (leaves > 0.02) {
		dots = sun_dots(ray) * mix(0.12, 1.0, close) * smoothstep(0.02, 0.25, leaves);
	}
	float far_shade = smoothstep(0.30, 0.55, leaves + (n_edge + 0.02) * 0.5) * smoothstep(TREE_SHADOWS_END_M - 20.0, TREE_SHADOWS_END_M, cam_dist);
	pic_light = vec3(dots * 0.80, 1.0, max(far_shade, clouds * mix(0.45, 0.82, b.x)));

	// Painterly slope normal strokes + ploughed furrow ridges
	float stroke = (paint_noise(vec2(xz.x * 0.28 + xz.y * 0.12, xz.y * 0.68 - xz.x * 0.09)) - 0.5) * 0.66
		+ (paint_noise(vec2(xz.x * 0.78 + xz.y * 0.26, xz.y * 1.65)) - 0.5) * 0.34;
	vec3 n = normalize(v_world_nrm + vec3(0.10, 0.0, 0.07) * stroke * b.x + furrow_nrm_off);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = vec3(1.0);
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
}
