shader_type spatial;
render_mode depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/anime_style_layers.gdshaderinc"

// Infinity Nikki-Grade 5-Layer Height-Crevice Stylized-PBR Terrain Shader
// Native Godot 4.7 Forward+ Burley + Schlick-GGX + SSAO + SSIL + SDFGI/ReflectionProbes:
//   - Restores 100% 3D stone/cobble normal-map bevel relief in direct sunlight (no flat cel=1.0 clamping!)
//   - Grazing Schlick-GGX stone & morning-dew specular sheen on rounded stone crowns
//   - World-space projected Komorebi blossom/oak canopy dappled shadows + fallen blush sakura petals in stone joints!

uniform sampler2D flagstone_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D flagstone_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D flagstone_hao_tex : filter_linear_mipmap, repeat_enable;

uniform sampler2D cobble_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_hao_tex : filter_linear_mipmap, repeat_enable;

uniform sampler2D dirt_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_hao_tex : filter_linear_mipmap, repeat_enable;

uniform sampler2D turf_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_hao_tex : filter_linear_mipmap, repeat_enable;

uniform sampler2D cliff_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_hao_tex : filter_linear_mipmap, repeat_enable;

uniform sampler2D detail_stone_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_komorebi_gobo = false;
uniform sampler2D komorebi_gobo_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 sun_dir_ws = vec3(-0.42, -0.56, -0.71);

uniform float tile_scale_turf : hint_range(0.05, 1.0, 0.01) = 0.20;
uniform float tile_scale_stone : hint_range(0.05, 1.0, 0.01) = 0.28;
uniform float tile_scale_dirt : hint_range(0.05, 1.0, 0.01) = 0.26;
uniform float tile_scale_cliff : hint_range(0.04, 0.6, 0.01) = 0.14;
uniform float normal_depth : hint_range(0.0, 2.5, 0.05) = 1.25;

uniform vec4 shadow_tint : source_color = vec4(0.68, 0.66, 0.84, 1.0);
uniform vec4 horizon_haze_color : source_color = vec4(0.78, 0.88, 0.98, 1.0);
uniform float horizon_haze_start_m = 105.0;
uniform float horizon_haze_end_m = 225.0;
uniform float komorebi_strength : hint_range(0.0, 0.8, 0.01) = 0.34;
uniform vec2 eyrie_center_xz = vec2(64.0, -58.0);
uniform bool has_real_canopy_mask = false;
uniform sampler2D real_canopy_mask_tex : filter_linear, repeat_disable, hint_default_black;
uniform bool enable_florawish_garden_paths = true;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying vec4 v_splat;

float t_hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float t_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(t_hash21(i), t_hash21(i + vec2(1.0, 0.0)), f.x),
		mix(t_hash21(i + vec2(0.0, 1.0)), t_hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

// Synchronized closed-form Studio Ghibli Woodland Grove Density Field (1:1 identical with royal_proving_grounds.gd!)
float eval_ghibli_grove_field(vec2 xz) {
	return 0.5
		+ 0.28 * sin(xz.x * 0.052 + xz.y * 0.038 + 1.1) * cos(xz.x * 0.041 - xz.y * 0.056 - 0.7)
		+ 0.22 * sin(xz.x * 0.089 - xz.y * 0.064 + 2.3);
}

vec3 unpack_ts_normal(vec3 enc, float strength) {
	vec2 xy = (enc.xy * 2.0 - vec2(1.0)) * strength;
	float z = max(0.08, enc.z * 2.0 - 1.0);
	return normalize(vec3(xy, z));
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 raw_wn = MODEL_NORMAL_MATRIX * NORMAL;
	v_world_nrm = (dot(raw_wn, raw_wn) > 1e-8) ? normalize(raw_wn) : vec3(0.0, 1.0, 0.0);
	v_splat = COLOR;
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float cam_dist = distance(v_world_pos, CAMERA_POSITION_WORLD);
	float detail_fade = 1.0 - smoothstep(38.0, 125.0, cam_dist);
	float micro_fade = 1.0 - smoothstep(14.0, 34.0, cam_dist);

	float n_macro = t_vnoise(xz * 0.045);
	float n_mid = t_vnoise(xz * 0.19);
	float n_edge = (t_vnoise(xz * 0.85) - 0.5) * 0.26;

	// Gate automatic slope-rock strictly to High Eyrie cliff & Bridge-Mill Waterfall Gorge so grassy pasture hills stay 100% lush green meadow!
	float inner_cliff_zone = max(
		1.0 - smoothstep(26.0, 38.0, distance(xz, eyrie_center_xz)),
		1.0 - smoothstep(14.0, 25.0, distance(xz, vec2(-46.0, -64.0)))
	);
	float slope_rock = (1.0 - smoothstep(0.56, 0.79, v_world_nrm.y)) * inner_cliff_zone;
	float w_stone_in = clamp(v_splat.r + n_edge * v_splat.r * (1.0 - v_splat.r), 0.0, 1.0);
	float w_dirt_in = clamp(v_splat.g + n_edge * v_splat.g * (1.0 - v_splat.g), 0.0, 1.0) * (1.0 - w_stone_in * 0.85);
	float w_cliff_in = clamp(max(v_splat.b, slope_rock) + n_edge * 0.35 * slope_rock, 0.0, 1.0);
	float w_turf_in = clamp(1.0 - max(max(w_stone_in, w_dirt_in), w_cliff_in), 0.0, 1.0);
	float w_wet = clamp(v_splat.a, 0.0, 1.0);

	// 1. Naturalistic Infinity Nikki Sage-Olive & Warm Sunlit Clover Turf
	vec3 turf_alb = vec3(0.28, 0.52, 0.24);
	vec3 turf_hao = vec3(0.52, 0.92, 0.84);
	vec3 turf_nrm = vec3(0.0, 0.0, 1.0);
	float grove_ao = 1.0;
	if (w_turf_in > 0.005) {
		vec2 uv_turf_a = xz * tile_scale_turf;
		turf_alb = texture(turf_albedo_tex, uv_turf_a).rgb;
		if (detail_fade > 0.05) {
			vec2 uv_turf_b = vec2(xz.x * 0.8 - xz.y * 0.6, xz.x * 0.6 + xz.y * 0.8) * (tile_scale_turf * 0.39) + vec2(0.37, 0.71);
			turf_alb = mix(turf_alb, texture(turf_albedo_tex, uv_turf_b).rgb, smoothstep(0.32, 0.68, n_macro) * 0.45);
			turf_hao = texture(turf_hao_tex, uv_turf_a).rgb;
			turf_nrm = unpack_ts_normal(texture(turf_normal_tex, uv_turf_a).rgb, normal_depth * 0.88 * detail_fade);
		}
		// Directional wind-combed Ghibli gouache brushstroke meadow relief (stays crisp across midrange & distant hills out to 360m!)
		float stroke_a = t_vnoise(vec2(xz.x * 0.28 + xz.y * 0.12, xz.y * 0.68 - xz.x * 0.09));
		float stroke_b = t_vnoise(vec2(xz.x * 0.78 + xz.y * 0.26, xz.y * 1.65));
		float brush_ridge = (stroke_a - 0.5) * 0.66 + (stroke_b - 0.5) * 0.34;
		float hill_relief_fade = 1.0 - smoothstep(220.0, 380.0, cam_dist);
		turf_nrm = normalize(vec3(turf_nrm.x + brush_ridge * 0.46 * hill_relief_fade, turf_nrm.y + brush_ridge * 0.32 * hill_relief_fade, turf_nrm.z));
		turf_alb *= mix(vec3(0.84, 0.96, 0.91), vec3(1.18, 1.13, 0.86), smoothstep(-0.26, 0.28, brush_ridge));

		// Subtle warm golden-olive sunlit patches, cool celadon-sage shade patches & synchronized scrolling cloud-wave swells!
		turf_alb *= mix(vec3(0.88, 1.00, 0.95), vec3(1.17, 1.13, 0.88), smoothstep(0.22, 0.78, n_mid));
		float cloud_swell_t = 0.5 + 0.5 * sin(xz.x * 0.032 + xz.y * 0.026 + TIME * 0.22) * cos(xz.x * 0.019 - xz.y * 0.031 - TIME * 0.16);
		float wind_wave_t = 0.5 + 0.5 * sin(xz.x * 0.14 + xz.y * 0.11 + TIME * 1.70);
		turf_alb *= mix(vec3(0.83, 0.89, 1.03), vec3(1.13, 1.09, 0.94), smoothstep(0.24, 0.76, cloud_swell_t));
		turf_alb += vec3(0.045, 0.065, 0.012) * (smoothstep(0.58, 0.96, wind_wave_t) * smoothstep(0.30, 0.80, cloud_swell_t));

		// V9 Option P1-B + P1-C: Exact Placed-Tree Canopy Shadow Synchronization (ZERO dark swamp blotches on treeless hills!)
		float in_grove = 0.0;
		if (has_real_canopy_mask) {
			vec2 canopy_uv = clamp((xz + vec2(220.0)) / 440.0, vec2(0.002), vec2(0.998));
			float real_tree_cov = texture(real_canopy_mask_tex, canopy_uv).r;
			float outer_ridge_cov = smoothstep(210.0, 250.0, length(xz)) * smoothstep(0.52, 0.64, eval_ghibli_grove_field(xz));
			in_grove = clamp(max(real_tree_cov, outer_ridge_cov), 0.0, 1.0);
		} else {
			float rad_grove = length(xz);
			float grove_zone = smoothstep(54.0, 72.0, rad_grove) * (1.0 - smoothstep(315.0, 355.0, rad_grove));
			in_grove = smoothstep(0.46, 0.57, eval_ghibli_grove_field(xz)) * grove_zone;
		}

		// Pure High-Chroma Analogous Infinity Nikki Meadow Palette (Viridian Swales -> Vibrant Spring-Emerald -> Sunlit Golden-Chartreuse Crests; ZERO grey wash!)
		float crest_sun = smoothstep(-1.5, 9.5, v_world_pos.y) * 0.55 + smoothstep(0.25, 0.75, t_vnoise(xz * 0.048 + vec2(1.9, -2.7))) * 0.45;
		vec3 nikki_viridian = vec3(0.14, 0.44, 0.21);
		vec3 nikki_emerald = vec3(0.24, 0.58, 0.19);
		vec3 nikki_chartreuse = vec3(0.47, 0.71, 0.19);
		vec3 lush_palette = (crest_sun < 0.5)
			? mix(nikki_viridian, nikki_emerald, crest_sun * 2.0)
			: mix(nikki_emerald, nikki_chartreuse, (crest_sun - 0.5) * 2.0);
		turf_alb = mix(turf_alb * vec3(0.92, 1.08, 0.88), lush_palette, 0.52);

		float wind_ribbon = 0.5 + 0.5 * sin(xz.x * 0.13 + xz.y * 0.09 + (t_vnoise(xz * 0.06) - 0.5) * 3.0);
		turf_alb *= mix(vec3(0.91, 0.98, 0.94), vec3(1.13, 1.11, 0.93), smoothstep(0.30, 0.78, wind_ribbon));

		if (in_grove > 0.02) {
			vec3 forest_moss = vec3(0.11, 0.31, 0.16);
			turf_alb = mix(turf_alb, forest_moss, in_grove * 0.68);
			grove_ao = mix(1.0, 0.58, in_grove * w_turf_in);
		}

		// Dramatic Sweeping Cumulus-Cloud Shadow Chiaroscuro Across the Entire 400m Valley!
		float cloud_field = t_vnoise(xz * 0.013 + vec2(3.4, -1.8) + vec2(TIME * 0.0025, -TIME * 0.0018)) * 0.65
			+ t_vnoise(xz * 0.029 - vec2(1.2, 4.1) + vec2(TIME * 0.003, 0.0)) * 0.35;
		float cloud_lit = smoothstep(0.38, 0.58, cloud_field);
		turf_alb *= mix(vec3(0.64, 0.77, 0.92), vec3(1.17, 1.13, 0.96), cloud_lit);
		grove_ao *= mix(0.80, 1.0, cloud_lit);

		// Crisp Multi-Species Luminous Infinity Nikki Pastel Meadow Flower Drifts (>26m aerial distance: Sunlit Cream-White, Golden-Buttercup, Soft Sakura-Pink & Sky-Periwinkle!)
		float far_bloom_fade = smoothstep(26.0, 58.0, cam_dist) * (1.0 - smoothstep(245.0, 305.0, cam_dist)) * (1.0 - in_grove * 0.92);
		if (far_bloom_fade > 0.01) {
			float f_u = xz.x * 0.16 + xz.y * 0.12 + sin(xz.y * 0.09 - xz.x * 0.08) * 1.6;
			float micro_dot = smoothstep(0.54, 0.80, t_vnoise(xz * 1.65) * 0.60 + t_vnoise(xz * 3.9 + vec2(2.7, -5.1)) * 0.40);
			int d_sp = int(floor(mod(f_u / 1.5707963, 4.0)));
			if (abs(sin(f_u * 2.0)) > 0.26) {
				vec3 f_col = (d_sp == 0)
					? vec3(1.00, 0.99, 0.92)
					: ((d_sp == 1) ? vec3(1.00, 0.88, 0.26) : ((d_sp == 2) ? vec3(1.00, 0.74, 0.86) : vec3(0.70, 0.85, 1.00)));
				turf_alb = mix(turf_alb, f_col, micro_dot * far_bloom_fade * 0.78);
			}
		}

		// Option P1-B: Florawish Individual Staggered Warm Honey-Cream Stepping Stones with Lush Emerald Grass Gaps (never a continuous grey concrete strip!)
		if (enable_florawish_garden_paths && length(xz) > 27.5) {
			if (xz.x >= -55.0 && xz.x <= 10.0 && xz.y >= -122.0 && xz.y <= -86.0) {
				float pz1 = -106.5 - 5.5 * sin(clamp((xz.x - (-54.0)) / 62.0, 0.0, 1.0) * 3.14159265) + 2.2 * sin(xz.x * 0.14);
				float d_gp = abs(xz.y - pz1);
				float brook_c_z = -54.0 + xz.x * 0.24 + sin(xz.x * 0.045) * 9.5 - smoothstep(8.0, 39.0, xz.x) * 22.5;
				float brook_safe = smoothstep(8.5, 12.0, abs(xz.y - brook_c_z));
				if (d_gp < 2.2 && brook_safe > 0.05) {
					float cell_pitch = 1.52;
					float s_gp = xz.x * 1.03;
					float stone_idx = floor(s_gp / cell_pitch);
					float u_st = (fract(s_gp / cell_pitch) - 0.5) * cell_pitch;
					float lat_stag = (mod(stone_idx, 2.0) < 0.5) ? -0.24 : 0.24;
					float v_st = (xz.y - pz1) - lat_stag;
					float edge_j = (t_vnoise(xz * 2.3 + vec2(stone_idx * 0.7, 1.3)) - 0.5) * 0.18;
					float r_oval = length(vec2(u_st / 0.52, v_st / 0.66)) + edge_j;
					float stone_m = (1.0 - smoothstep(0.74, 0.98, r_oval)) * brook_safe;
					if (stone_m > 0.01) {
						vec3 flag_tex = texture(flagstone_albedo_tex, xz * 0.42).rgb;
						vec3 honey_stone = mix(vec3(0.96, 0.90, 0.76), flag_tex * vec3(1.14, 1.07, 0.90), 0.58);
						float rim_bevel = smoothstep(0.56, 0.90, r_oval);
						honey_stone = mix(honey_stone, vec3(0.78, 0.73, 0.58), rim_bevel * 0.32);
						vec3 path_nrm = unpack_ts_normal(texture(flagstone_normal_tex, xz * 0.42).rgb, 1.05 * detail_fade);
						turf_alb = mix(turf_alb, honey_stone, stone_m * 0.95);
						turf_nrm = normalize(mix(turf_nrm, path_nrm, stone_m * 0.80));
					}
				}
			}
		}
	}

	// 2. Royal Courtyard Ashlar / Pearl-Dove European Setts + Micro-Chiseled Grain
	vec3 stone_alb = turf_alb;
	vec3 stone_hao = vec3(0.5, 1.0, 0.62);
	vec3 stone_nrm = vec3(0.0, 0.0, 1.0);
	if (w_stone_in > 0.005) {
		float terrace_mask = max(
			1.0 - smoothstep(24.6, 26.2, length(xz)),
			1.0 - smoothstep(17.8, 19.6, distance(xz, eyrie_center_xz))
		);
		if (terrace_mask > 0.95) {
			vec2 uv_flag = xz * tile_scale_stone;
			stone_alb = texture(flagstone_albedo_tex, uv_flag).rgb * mix(vec3(0.94, 0.94, 0.96), vec3(1.03, 1.01, 0.98), n_macro);
			stone_hao = texture(flagstone_hao_tex, uv_flag).rgb;
			stone_nrm = unpack_ts_normal(texture(flagstone_normal_tex, uv_flag).rgb, normal_depth * 1.15 * detail_fade);
		} else if (terrace_mask < 0.05) {
			vec2 uv_cob = xz * (tile_scale_stone * 1.25);
			stone_alb = texture(cobble_albedo_tex, uv_cob).rgb;
			stone_hao = texture(cobble_hao_tex, uv_cob).rgb;
			stone_nrm = unpack_ts_normal(texture(cobble_normal_tex, uv_cob).rgb, normal_depth * 1.35 * detail_fade);
		} else {
			vec2 uv_flag = xz * tile_scale_stone;
			vec2 uv_cob = xz * (tile_scale_stone * 1.25);
			stone_alb = mix(texture(cobble_albedo_tex, uv_cob).rgb, texture(flagstone_albedo_tex, uv_flag).rgb, terrace_mask);
			stone_hao = mix(texture(cobble_hao_tex, uv_cob).rgb, texture(flagstone_hao_tex, uv_flag).rgb, terrace_mask);
			stone_nrm = unpack_ts_normal(
				mix(texture(cobble_normal_tex, uv_cob).rgb, texture(flagstone_normal_tex, uv_flag).rgb, terrace_mask),
				normal_depth * 1.25 * detail_fade
			);
		}
		// High-frequency 2K chiseled travertine micro-detail normal up close (~750 px/m!)
		if (micro_fade > 0.02) {
			vec3 micro_n = unpack_ts_normal(texture(detail_stone_normal_tex, xz * 1.45).rgb, 0.44 * micro_fade);
			stone_nrm = normalize(vec3(stone_nrm.xy + micro_n.xy, stone_nrm.z * micro_n.z));
		}
		// Warm Honey-Sandstone, Cream Travertine & Cool Blue-Slate Per-Stone Mineral Mosaic (matching Calibration A/B & Infinity Nikki Ref 1!)
		float stone_crown = smoothstep(0.28, 0.50, stone_hao.r);
		vec2 st_cell = floor(xz * (tile_scale_stone * 4.2));
		float st_h1 = t_vnoise(st_cell * 0.73 + floor(stone_hao.gb * 3.0));
		float st_h2 = t_vnoise(xz * 1.9 + vec2(2.7, -6.3));
		float stone_id = clamp(st_h1 * 0.58 + st_h2 * 0.42, 0.0, 1.0);
		vec3 mineral_tint = mix(
			vec3(0.86, 0.91, 1.06),
			mix(vec3(1.08, 1.02, 0.90), vec3(1.24, 1.06, 0.78), smoothstep(0.42, 0.84, stone_id)),
			smoothstep(0.16, 0.58, stone_id)
		);
		stone_alb *= mix(vec3(0.96, 0.93, 0.88), mineral_tint, stone_crown);
		// Delicate mossy mortar accents & fallen blush-pink sakura petals tucked in stone crevices (Infinity Nikki Ref 1!)
		float in_mortar = 1.0 - smoothstep(0.24, 0.48, stone_hao.r);
		float moss_crevice = in_mortar * smoothstep(0.54, 0.80, n_mid);
		stone_alb = mix(stone_alb, vec3(0.38, 0.54, 0.34), moss_crevice * 0.42);
		float petal_scatter = in_mortar * smoothstep(0.84, 0.93, t_vnoise(xz * 3.8 + vec2(4.2, 9.1))) * (1.0 - smoothstep(22.0, 32.0, length(xz)));
		stone_alb = mix(stone_alb, vec3(0.98, 0.76, 0.84), petal_scatter * 0.78);
	}

	// 3. Golden Sandy Dirt Track
	vec3 dirt_alb = turf_alb;
	vec3 dirt_hao = vec3(0.45, 0.95, 0.86);
	vec3 dirt_nrm = vec3(0.0, 0.0, 1.0);
	if (w_dirt_in > 0.005) {
		vec2 uv_dirt = xz * tile_scale_dirt;
		dirt_alb = texture(dirt_albedo_tex, uv_dirt).rgb * mix(0.94, 1.05, n_macro);
		dirt_hao = texture(dirt_hao_tex, uv_dirt).rgb;
		if (detail_fade > 0.05) {
			dirt_nrm = unpack_ts_normal(texture(dirt_normal_tex, uv_dirt).rgb, normal_depth * 0.92 * detail_fade);
		}
	}

	// 4. Multi-Scale Organic Chalk-Limestone Crags & Mossy Cliff Shelves
	vec3 cliff_alb = turf_alb;
	vec3 cliff_hao = vec3(0.5, 0.95, 0.76);
	vec3 cliff_nrm = vec3(0.0, 0.0, 1.0);
	if (w_cliff_in > 0.005) {
		vec3 tri_w = abs(v_world_nrm);
		tri_w = max(tri_w - vec3(0.2), vec3(0.001));
		tri_w /= (tri_w.x + tri_w.y + tri_w.z);
		vec2 warp_c = vec2(n_mid - 0.5, n_macro - 0.5) * 0.42;
		vec2 uv_cx = v_world_pos.zy * (tile_scale_cliff * 0.52) + warp_c;
		vec2 uv_cy = v_world_pos.xz * (tile_scale_cliff * 0.52) + warp_c;
		vec2 uv_cz = v_world_pos.xy * (tile_scale_cliff * 0.52) + warp_c;
		vec3 c_fine = texture(cliff_albedo_tex, uv_cx).rgb * tri_w.x
			+ texture(cliff_albedo_tex, uv_cy).rgb * tri_w.y
			+ texture(cliff_albedo_tex, uv_cz).rgb * tri_w.z;
		vec3 c_macro = texture(cliff_albedo_tex, uv_cx * 0.37 + vec2(0.41, 0.19)).rgb * tri_w.x
			+ texture(cliff_albedo_tex, uv_cy * 0.37 + vec2(0.41, 0.19)).rgb * tri_w.y
			+ texture(cliff_albedo_tex, uv_cz * 0.37 + vec2(0.41, 0.19)).rgb * tri_w.z;
		cliff_alb = mix(c_fine, c_macro, 0.55) * mix(vec3(0.94, 0.93, 0.91), vec3(1.04, 1.02, 0.98), n_macro);
		float shelf_moss = smoothstep(0.32, 0.66, v_world_nrm.y + (n_mid - 0.5) * 0.28);
		cliff_alb = mix(cliff_alb, turf_alb * 0.95, shelf_moss * 0.58);
		cliff_hao = texture(cliff_hao_tex, uv_cx).rgb * tri_w.x
			+ texture(cliff_hao_tex, uv_cy).rgb * tri_w.y
			+ texture(cliff_hao_tex, uv_cz).rgb * tri_w.z;
		if (detail_fade > 0.05) {
			cliff_nrm = unpack_ts_normal(
				texture(cliff_normal_tex, uv_cx).rgb * tri_w.x
				+ texture(cliff_normal_tex, uv_cy).rgb * tri_w.y
				+ texture(cliff_normal_tex, uv_cz).rgb * tri_w.z,
				normal_depth * 0.95 * detail_fade
			);
		}
	}

	// Height-Map Crevice Splat Blending
	float s_turf = (w_turf_in > 0.005) ? (w_turf_in + (0.52 + turf_hao.r * 0.25) * 0.44) : -2.0;
	float s_dirt = (w_dirt_in > 0.005) ? (w_dirt_in + dirt_hao.r * 0.40) : -2.0;
	float s_stone = (w_stone_in > 0.005) ? (w_stone_in + stone_hao.r * 0.54) : -2.0;
	float s_cliff = (w_cliff_in > 0.005) ? (w_cliff_in + cliff_hao.r * 0.48) : -2.0;

	float max_s = max(max(s_turf, s_dirt), max(s_stone, s_cliff));
	float depth_band = 0.24;
	float b_turf = max(0.0, s_turf - max_s + depth_band);
	float b_dirt = max(0.0, s_dirt - max_s + depth_band);
	float b_stone = max(0.0, s_stone - max_s + depth_band);
	float b_cliff = max(0.0, s_cliff - max_s + depth_band);
	b_turf *= b_turf; b_dirt *= b_dirt; b_stone *= b_stone; b_cliff *= b_cliff;
	float b_sum = max(0.0001, b_turf + b_dirt + b_stone + b_cliff);
	b_turf /= b_sum; b_dirt /= b_sum; b_stone /= b_sum; b_cliff /= b_sum;

	vec3 surface_rgb = turf_alb * b_turf + dirt_alb * b_dirt + stone_alb * b_stone + cliff_alb * b_cliff;
	float cavity_ao = turf_hao.g * b_turf + dirt_hao.g * b_dirt + stone_hao.g * b_stone + cliff_hao.g * b_cliff;
	float rough_val = turf_hao.b * b_turf + dirt_hao.b * b_dirt + stone_hao.b * b_stone + cliff_hao.b * b_cliff;
	vec3 ts_nrm = normalize(turf_nrm * b_turf + dirt_nrm * b_dirt + stone_nrm * b_stone + cliff_nrm * b_cliff);

	if (g_anime_shader_style == 3) {
		surface_rgb *= (1.0 + eval_watercolor_brush_wave(v_world_pos * 0.06) * 0.05);
	}

	surface_rgb = mix(surface_rgb, surface_rgb * vec3(0.68, 0.73, 0.70), w_wet * 0.44);

	// World-Space Projected Komorebi Blossom & Oak Canopy Shadows + Cloud Dapple (Rich Infinity Nikki Periwinkle Canopy Shade vs Warm Golden Sun Pools!)
	float komo_ao = 1.0;
	if (use_komorebi_gobo) {
		vec3 sdir = (dot(sun_dir_ws, sun_dir_ws) > 1e-6) ? normalize(sun_dir_ws) : vec3(-0.42, -0.56, -0.71);
		float sy = min(-0.25, sdir.y);
		vec2 proj_xz = xz - sdir.xz * (v_world_pos.y / sy);
		vec3 gobo = texture(komorebi_gobo_tex, proj_xz * 0.072 + vec2(TIME * 0.006, -TIME * 0.004)).rgb;
		// Crisp High-Contrast Infinity Nikki Ref 1 Chiaroscuro across Courtyard, Bridge/Watermill Grove & Tudor Hamlet!
		float canopy_zone = max(
			max(
				1.0 - smoothstep(22.0, 42.0, length(xz)),
				1.0 - smoothstep(22.0, 54.0, distance(xz, vec2(12.0, 34.0)))
			),
			1.0 - smoothstep(16.0, 38.0, distance(xz, vec2(-58.0, -64.0)))
		);
		float raw_dap = mix(gobo.g, gobo.r * mix(0.72, 1.0, gobo.g), 0.42 + 0.58 * canopy_zone);
		float dapple = smoothstep(0.28, 0.62, raw_dap);
		vec3 cool_canopy_shade = mix(vec3(1.0), vec3(0.46, 0.54, 0.86), clamp(komorebi_strength * (0.65 + 0.82 * canopy_zone), 0.0, 0.84));
		surface_rgb *= mix(cool_canopy_shade, vec3(1.20, 1.12, 0.96), dapple);
		komo_ao = mix(1.0 - clamp(komorebi_strength * (0.52 + 0.52 * canopy_zone), 0.0, 0.70), 1.0, dapple);
	} else {
		float komo = smoothstep(0.36, 0.66, t_vnoise(xz * 0.075 + vec2(TIME * 0.012, -TIME * 0.008)));
		surface_rgb *= mix(1.0 - komorebi_strength * 0.45, 1.0 + komorebi_strength * 0.14, komo);
	}

	// Horizon Mist Integration (preserves rich Ghibli brushstroke meadow vs deep forest-grove tapestry all the way across the valley hills!)
	float rad_xz = length(xz);
	float horizon_dissolve = smoothstep(350.0, 384.0, rad_xz) * 0.58;
	float dist_mist = smoothstep(310.0, 480.0, cam_dist) * 0.16;
	surface_rgb = mix(surface_rgb, mix(vec3(0.42, 0.62, 0.52), horizon_haze_color.rgb, 0.56), clamp(max(horizon_dissolve, dist_mist), 0.0, 1.0));

	ALBEDO = surface_rgb;
	NORMAL_MAP = ts_nrm * 0.5 + vec3(0.5);
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = clamp(mix(rough_val, 0.24, w_wet * 0.65), 0.20, 0.95);
	SPECULAR = clamp(0.18 + b_stone * 0.36 + w_wet * 0.35, 0.15, 0.88);
	AO = clamp(mix(1.0, cavity_ao, 0.68 * detail_fade) * komo_ao * grove_ao, 0.16, 1.0);
	AO_LIGHT_AFFECT = 0.62;
	// Subtle meadow turf grass-fuzz backlight glow when looking toward the sun!
	BACKLIGHT = surface_rgb * vec3(0.58, 0.78, 0.28) * (b_turf * 0.22);
}
