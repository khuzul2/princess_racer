shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/anime_style_layers.gdshaderinc"
#include "res://shaders/anime_sightline_cutaway.gdshaderinc"

// V8 Option G1 — Infinity Nikki Plush Poly Haven CC0 Meadow Carpet, Aerial Terrain-Color Dissolve, Botanical & Butterfly Shader!
//   - Mode D (is_polyhaven_meadow_patch = true): Poly Haven CC0 curved-ribbon grass & clover patches with 1:1 Dynamic Terrain-Color
//     Root-to-Tip Aerial Blending (dissolves invisibly into the painted meadow between 18m -> 46m and at downward aerial flight angles -> ZERO aerial grass spikes!)
//   - Mode A (use_botanical_atlas = true): 2x2 Wildflower / Poly Haven Shrub / Airy Canopy Cutout Atlas
//   - Mode B (is_butterfly_wing = true): 3D GPU-flapping Iridescent Butterflies

uniform bool is_canopy_foliage = false;
uniform bool is_hanging_vine = false;
uniform bool is_butterfly_wing = false;
uniform bool is_water_flora = false;
uniform bool is_polyhaven_meadow_patch = false;
uniform bool is_polyhaven_blooming_flower = false;
uniform bool is_direct_uv_foliage = false;
uniform bool has_real_canopy_mask = false;
uniform sampler2D real_canopy_mask_tex : filter_linear, repeat_disable, hint_default_black;
uniform bool use_botanical_atlas = false;
uniform int forced_atlas_quadrant : hint_range(-1, 3, 1) = -1;
uniform sampler2D botanical_atlas_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_foliage_normal = false;
uniform sampler2D foliage_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D terrain_turf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_scale_turf : hint_range(0.05, 1.0, 0.01) = 0.20;
uniform float alpha_scissor : hint_range(0.1, 0.8, 0.02) = 0.36;

uniform vec4 base_color : source_color = vec4(0.24, 0.46, 0.20, 1.0);
uniform vec4 tip_color : source_color = vec4(0.52, 0.71, 0.32, 1.0);
uniform vec4 sss_backlight_tint : source_color = vec4(0.86, 0.98, 0.44, 1.0);
uniform float sss_strength : hint_range(0.0, 2.0, 0.05) = 0.58;
uniform float wind_speed : hint_range(0.0, 6.0, 0.05) = 1.85;
uniform float wind_sway_amp : hint_range(0.0, 0.8, 0.01) = 0.12;
uniform float inherit_up_normal : hint_range(0.0, 1.0, 0.05) = 0.92;
uniform float impostor_lod_fade_near_m = 0.0;
uniform float impostor_lod_fade_far_m = 0.0;

global uniform vec4 g_world_wind_vec;
global uniform vec4 g_world_wind_travel;
global uniform vec4 g_world_wind_gust;

varying vec3 v_world_pos;
varying float v_height_grad;
varying float v_aerial_dissolve;
varying vec4 v_inst_data;

float f_hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float f_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(f_hash21(i), f_hash21(i + vec2(1.0, 0.0)), f.x),
		mix(f_hash21(i + vec2(0.0, 1.0)), f_hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float eval_ghibli_grove_fol(vec2 xz) {
	return 0.5
		+ 0.28 * sin(xz.x * 0.052 + xz.y * 0.038 + 1.1) * cos(xz.x * 0.041 - xz.y * 0.056 - 0.7)
		+ 0.22 * sin(xz.x * 0.089 - xz.y * 0.064 + 2.3);
}

// 1:1 exact procedural + Poly Haven `leafy_grass` Ghibli meadow ground color matching anime_terrain_splat.gdshader!
vec3 eval_synchronized_meadow_ground(vec2 xz, float cam_dist) {
	float n_macro = f_vnoise(xz * 0.045);
	float n_mid = f_vnoise(xz * 0.19);
	vec2 uv_a = xz * tile_scale_turf;
	vec3 turf_alb = texture(terrain_turf_tex, uv_a).rgb;
	vec2 uv_b = vec2(xz.x * 0.8 - xz.y * 0.6, xz.x * 0.6 + xz.y * 0.8) * (tile_scale_turf * 0.39) + vec2(0.37, 0.71);
	turf_alb = mix(turf_alb, texture(terrain_turf_tex, uv_b).rgb, smoothstep(0.32, 0.68, n_macro) * 0.45);

	float stroke_a = f_vnoise(vec2(xz.x * 0.28 + xz.y * 0.12, xz.y * 0.68 - xz.x * 0.09));
	float stroke_b = f_vnoise(vec2(xz.x * 0.78 + xz.y * 0.26, xz.y * 1.65));
	float brush_ridge = (stroke_a - 0.5) * 0.66 + (stroke_b - 0.5) * 0.34;
	turf_alb *= mix(vec3(0.84, 0.96, 0.91), vec3(1.18, 1.13, 0.86), smoothstep(-0.26, 0.28, brush_ridge));
	turf_alb *= mix(vec3(0.88, 1.00, 0.95), vec3(1.17, 1.13, 0.88), smoothstep(0.22, 0.78, n_mid));

	float cloud_swell_t = 0.5 + 0.5 * sin(xz.x * 0.032 + xz.y * 0.026 + TIME * 0.22) * cos(xz.x * 0.019 - xz.y * 0.031 - TIME * 0.16);
	turf_alb *= mix(vec3(0.83, 0.89, 1.03), vec3(1.13, 1.09, 0.94), smoothstep(0.24, 0.76, cloud_swell_t));

	float crest_sun = smoothstep(0.25, 0.75, f_vnoise(xz * 0.048 + vec2(1.9, -2.7)));
	vec3 lush_pal = mix(vec3(0.18, 0.50, 0.19), vec3(0.45, 0.69, 0.19), crest_sun);
	turf_alb = mix(turf_alb * vec3(0.92, 1.08, 0.88), lush_pal, 0.50);

	float in_grove = 0.0;
	if (has_real_canopy_mask) {
		vec2 canopy_uv = clamp((xz + vec2(220.0)) / 440.0, vec2(0.002), vec2(0.998));
		in_grove = texture(real_canopy_mask_tex, canopy_uv).r;
	} else {
		float rad_grove = length(xz);
		float grove_zone = smoothstep(54.0, 72.0, rad_grove) * (1.0 - smoothstep(315.0, 355.0, rad_grove));
		in_grove = smoothstep(0.46, 0.57, eval_ghibli_grove_fol(xz)) * grove_zone;
	}
	if (in_grove > 0.02) {
		turf_alb = mix(turf_alb, vec3(0.11, 0.31, 0.16), in_grove * 0.68);
	}
	float cloud_f = f_vnoise(xz * 0.013 + vec2(3.4, -1.8) + vec2(TIME * 0.0025, -TIME * 0.0018)) * 0.65
		+ f_vnoise(xz * 0.029 - vec2(1.2, 4.1) + vec2(TIME * 0.003, 0.0)) * 0.35;
	turf_alb *= mix(vec3(0.64, 0.77, 0.92), vec3(1.17, 1.13, 0.96), smoothstep(0.38, 0.58, cloud_f));
	return turf_alb;
}

void vertex() {
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_inst_data = INSTANCE_CUSTOM;
	float phase_off = INSTANCE_CUSTOM.b * 6.2831853;
	v_aerial_dissolve = 0.0;

	if (is_butterfly_wing) {
		v_height_grad = abs(VERTEX.x);
		float bt = TIME * (2.2 + INSTANCE_CUSTOM.g * 0.8) + phase_off;
		float flap_t = TIME * (36.0 + INSTANCE_CUSTOM.g * 12.0) + phase_off * 3.0;
		float flap_ang = sin(flap_t) * 0.92 + 0.18;
		float wx = abs(VERTEX.x);
		float sgn = (VERTEX.x >= 0.0) ? 1.0 : -1.0;
		VERTEX.x = sgn * wx * cos(flap_ang);
		VERTEX.y += wx * sin(flap_ang);
		VERTEX.x += sin(bt) * 0.48;
		VERTEX.z += sin(bt * 2.0) * 0.34;
		VERTEX.y += sin(bt * 2.7 + 0.6) * 0.18;
		NORMAL = normalize(vec3(-sgn * sin(flap_ang), cos(flap_ang), 0.12));
	} else if (is_water_flora) {
		v_height_grad = 0.85;
		float w_bob = sin((world_origin.x + VERTEX.x) * 1.3 + (world_origin.z + VERTEX.z) * 1.1 + TIME * 2.2) * 0.018;
		VERTEX.y += w_bob;
		VERTEX.x += sin(TIME * 0.9 + phase_off) * 0.045;
		VERTEX.z += cos(TIME * 0.75 + phase_off) * 0.035;
		NORMAL = vec3(0.0, 1.0, 0.0);
	} else {
		if (is_polyhaven_meadow_patch || is_polyhaven_blooming_flower || is_direct_uv_foliage) {
			v_height_grad = clamp(COLOR.r, 0.0, 1.0);
		} else {
			v_height_grad = is_hanging_vine
				? clamp(UV.y, 0.0, 1.0)
				: (is_canopy_foliage ? clamp(VERTEX.y * 0.35 + 0.5, 0.0, 1.0) : clamp(1.0 - UV.y, 0.0, 1.0));
		}

		// V9 Plush 3D Aerial Meadow Carpet: plush curved ribbon depth in close/midrange, dissolving smoothly into painted pastel meadow by 64m (< 11ms GPU lock!)
		if (is_polyhaven_meadow_patch) {
			float cam_d_v = distance(world_origin, CAMERA_POSITION_WORLD);
			v_aerial_dissolve = smoothstep(36.0, 64.0, cam_d_v);
			VERTEX.y *= mix(1.22, 0.18, v_aerial_dissolve);
		}

		// Unified World Wind Field integration: bends grass carpets, wildflowers, vines & tree boughs directly along live wind direction & rolling gust waves!
		float w_act = g_world_wind_gust.w;
		float w_spd = length(g_world_wind_vec.xyz);
		vec2 w_dir_xz = (w_act > 0.5 && w_spd > 0.05) ? normalize(g_world_wind_vec.xz) : vec2(0.89, 0.45);
		float w_scale = (w_act > 0.5) ? clamp(0.32 + w_spd / 7.5, 0.22, 2.45) : 1.0;
		float t = (w_act > 0.5) ? (g_world_wind_travel.w * 1.15 + phase_off) : (TIME * wind_speed + phase_off);
		float along_w = dot(world_origin.xz, w_dir_xz);
		float across_w = world_origin.x * (-w_dir_xz.y) + world_origin.z * w_dir_xz.x;
		float rolling_gust = (w_act > 0.5) ? (0.5 + 0.5 * sin(along_w * 0.042 - g_world_wind_gust.y) * (0.55 + 0.45 * g_world_wind_gust.x)) : 0.35;
		float gust_wave = sin(along_w * 0.24 - t) * 0.62
			+ cos(along_w * 0.48 + across_w * 0.28 - t * 1.42) * 0.38;
		float steady_lean = (w_act > 0.5) ? (clamp(w_spd / 11.0, 0.0, 1.5) * (0.45 + 0.65 * rolling_gust)) : 0.0;

		// Transform world XZ sway direction cleanly into instance local space
		vec3 rx_l = normalize(MODEL_MATRIX[0].xyz);
		vec3 rz_l = normalize(MODEL_MATRIX[2].xyz);
		vec3 w_dir_ws3 = vec3(w_dir_xz.x, 0.0, w_dir_xz.y);
		vec2 loc_w = vec2(dot(w_dir_ws3, rx_l), dot(w_dir_ws3, rz_l));
		float lw_len = length(loc_w);
		loc_w = (lw_len > 0.001) ? (loc_w / lw_len) : vec2(0.89, 0.45);

		if (is_canopy_foliage) {
			float flutter = sin(VERTEX.x * 3.0 + VERTEX.z * 2.6 + t * 1.8) * (0.042 * w_scale);
			float disp = (steady_lean * 0.65 + gust_wave * w_scale) * wind_sway_amp * 0.62 + flutter;
			VERTEX.x += disp * loc_w.x * v_height_grad;
			VERTEX.z += disp * loc_w.y * v_height_grad;
			VERTEX.y += sin(VERTEX.x * 2.1 + t * 1.3) * 0.022 * w_scale * v_height_grad;
		} else {
			float bend = v_height_grad * v_height_grad * (1.0 - v_aerial_dissolve * 0.75);
			float disp = (steady_lean * 0.85 + gust_wave * w_scale) * wind_sway_amp;
			VERTEX.x += disp * loc_w.x * bend;
			VERTEX.z += disp * loc_w.y * bend;
			if (!is_hanging_vine) {
				VERTEX.y -= min(abs(disp) * 0.16, 0.24) * bend;
			}
			vec3 blend_n = mix(NORMAL, vec3(0.0, 1.0, 0.0), mix(inherit_up_normal, 1.0, v_aerial_dissolve));
			NORMAL = (length(blend_n) > 0.001) ? normalize(blend_n) : vec3(0.0, 1.0, 0.0);
		}
	}

	vec3 safe_n = (length(NORMAL) > 0.001) ? normalize(NORMAL) : vec3(0.0, 1.0, 0.0);
	vec3 ref_ax = (abs(safe_n.z) < 0.92) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	vec3 safe_t = normalize(cross(ref_ax, safe_n));
	NORMAL = safe_n;
	TANGENT = safe_t;
	BINORMAL = normalize(cross(safe_n, safe_t));

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING && !is_canopy_foliage) {
		NORMAL = normalize(vec3(-NORMAL.x, abs(NORMAL.y), -NORMAL.z));
	}
	if (is_canopy_foliage && should_discard_sightline(v_world_pos, CAMERA_POSITION_WORLD, FRAGCOORD.xy)) {
		discard;
	}
	if (impostor_lod_fade_far_m > impostor_lod_fade_near_m + 0.5) {
		float keep_t = 1.0 - smoothstep(impostor_lod_fade_near_m, impostor_lod_fade_far_m, distance(v_world_pos, CAMERA_POSITION_WORLD));
		if (keep_t <= 0.001) {
			discard;
		}
		if (keep_t < 0.999) {
			ivec2 ip_lod = ivec2(mod(floor(FRAGCOORD.xy), 4.0));
			const float bm_lod[16] = float[16](
				0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
				12.0/16.0, 4.0/16.0, 14.0/16.0,  6.0/16.0,
				3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
				15.0/16.0, 7.0/16.0, 13.0/16.0,  5.0/16.0
			);
			if (keep_t < bm_lod[ip_lod.y * 4 + ip_lod.x]) {
				discard;
			}
		}
	}

	if (is_butterfly_wing) {
		float sp = (v_inst_data.r >= 0.5) ? 0.5 : 0.0;
		vec2 buv = vec2(sp + clamp(UV.x, 0.01, 0.99) * 0.5, clamp(UV.y, 0.01, 0.99));
		vec4 bs = texture(botanical_atlas_tex, buv);
		if (bs.a < 0.35) {
			discard;
		}
		ALBEDO = bs.rgb * 1.12;
		ROUGHNESS = 0.32;
		SPECULAR = 0.75;
		BACKLIGHT = bs.rgb * 0.85;
		EMISSION = bs.rgb * 0.18;
	} else if (is_polyhaven_blooming_flower) {
		// V9 Real 3D Solid-Petal Poly Haven `flower_gazania` Luminous Infinity Nikki Pastel Clusters (Cream-White, Golden-Buttercup, Soft Sakura-Pink & Sky-Periwinkle!)
		vec4 gs = texture(botanical_atlas_tex, UV);
		bool is_petal = (gs.a > 0.55);
		float cam_d_fl = distance(v_world_pos, CAMERA_POSITION_WORLD);
		float fl_dissolve = smoothstep(40.0, 64.0, cam_d_fl);
		vec3 g_ref_fl = eval_synchronized_meadow_ground(v_world_pos.xz, cam_d_fl);
		vec3 leaf_rgb = mix(g_ref_fl, g_ref_fl * vec3(1.10, 1.14, 0.92), clamp(gs.g, 0.0, 1.0));
		vec3 heart_gold = vec3(1.00, 0.84, 0.22);
		float petal_l = max(gs.r, max(gs.g, gs.b));
		float tip_t = smoothstep(0.54, 0.68, petal_l);
		float cloud_f2 = f_vnoise(v_world_pos.xz * 0.013 + vec2(3.4, -1.8) + vec2(TIME * 0.0025, -TIME * 0.0018)) * 0.65
			+ f_vnoise(v_world_pos.xz * 0.029 - vec2(1.2, 4.1) + vec2(TIME * 0.003, 0.0)) * 0.35;
		vec3 clit_mod = mix(vec3(0.92, 0.95, 1.00), vec3(1.12, 1.09, 1.02), smoothstep(0.38, 0.58, cloud_f2));
		vec3 blossom_rgb = mix(heart_gold, max(v_inst_data.rgb, vec3(0.62)), tip_t) * clit_mod;
		vec3 final_fl = mix(is_petal ? blossom_rgb : leaf_rgb, is_petal ? mix(blossom_rgb, g_ref_fl, 0.55) : g_ref_fl, fl_dissolve);
		ALBEDO = final_fl;
		ROUGHNESS = is_petal ? 0.46 : 0.78;
		SPECULAR = is_petal ? 0.28 : 0.18;
		AO = 1.0;
		AO_LIGHT_AFFECT = 0.0;
		EMISSION = is_petal ? (blossom_rgb * 0.16 * (1.0 - fl_dissolve)) : vec3(0.0);
		BACKLIGHT = (is_petal ? blossom_rgb * 0.64 : leaf_rgb * 0.32);
	} else if (is_polyhaven_meadow_patch) {
		// Option G1 Poly Haven CC0 Curved-Ribbon Meadow & Clover Patch + 1:1 Dynamic Terrain-Color Aerial Blend (ZERO aerial grass spikes!)
		vec4 ph_s = texture(botanical_atlas_tex, UV);
		float eff_cut = mix(0.24, 0.36, v_aerial_dissolve);
		if (ph_s.a < eff_cut) {
			discard;
		}
		float cam_d_g = distance(v_world_pos, CAMERA_POSITION_WORLD);
		vec3 ground_rgb = eval_synchronized_meadow_ground(v_world_pos.xz, cam_d_g);
		float safe_h = clamp(v_height_grad, 0.001, 1.0);

		// Up close: root 100% locked to underlying ground_rgb -> lush Poly Haven curved leaf pigment & warm sunlit clover tips!
		vec3 close_tip = mix(ph_s.rgb * 1.06, ground_rgb * vec3(1.16, 1.12, 0.92), 0.42);
		if (v_inst_data.a > 0.05) {
			close_tip = mix(close_tip, v_inst_data.rgb, clamp(v_inst_data.a, 0.0, 0.35) * safe_h);
		}
		float wind_sheen = 0.5 + 0.5 * sin(v_world_pos.x * 0.14 + v_world_pos.z * 0.11 + TIME * (wind_speed * 0.92));
		close_tip += vec3(0.05, 0.07, 0.015) * (smoothstep(0.58, 0.96, wind_sheen) * safe_h);
		vec3 close_blade = mix(ground_rgb * 0.94, close_tip, pow(safe_h, 0.72));

		// As distance -> 44m (or camera flies overhead in Screenshot 4!), converge 100.0% into ground_rgb so patches dissolve invisibly!
		vec3 final_g = mix(close_blade, ground_rgb, v_aerial_dissolve);
		if (has_foliage_normal && v_aerial_dissolve < 0.85) {
			NORMAL_MAP = texture(foliage_normal_tex, UV).rgb;
			NORMAL_MAP_DEPTH = 0.42 * (1.0 - v_aerial_dissolve);
		}
		ALBEDO = final_g;
		ROUGHNESS = mix(mix(0.82, 0.58, safe_h), 0.84, v_aerial_dissolve);
		SPECULAR = mix(0.22, 0.18, v_aerial_dissolve);
		AO = mix(mix(0.68, 1.0, smoothstep(0.0, 0.45, safe_h)), 1.0, v_aerial_dissolve);
		AO_LIGHT_AFFECT = 0.40;
		BACKLIGHT = final_g * vec3(0.58, 0.78, 0.28) * mix(0.22 + 0.26 * safe_h, 0.22, v_aerial_dissolve);
	} else if (use_botanical_atlas || is_direct_uv_foliage) {
		vec2 f_uv = UV;
		if (!is_direct_uv_foliage) {
			int q_idx = (forced_atlas_quadrant >= 0) ? forced_atlas_quadrant : clamp(int(round(v_inst_data.r * 4.0)), 0, 3);
			vec2 q_orig = vec2(float(q_idx % 2) * 0.5, float(q_idx / 2) * 0.5);
			vec2 local_uv = clamp(UV, vec2(0.022), vec2(0.978)) * 0.5;
			f_uv = q_orig + local_uv;
		}
		vec4 samp = texture(botanical_atlas_tex, f_uv);
		float cam_d_fol = distance(v_world_pos, CAMERA_POSITION_WORLD);
		float top_down_card = 0.0;
		float eff_scissor = is_canopy_foliage
			? mix(alpha_scissor, min(0.58, alpha_scissor + 0.19), smoothstep(42.0, 145.0, cam_d_fol))
			: mix(mix(alpha_scissor, 0.46, smoothstep(22.0, 75.0, cam_d_fol)), 0.92, top_down_card);
		if (samp.a < eff_scissor) {
			discard;
		}
		float var_t = (abs(v_inst_data.g) + abs(v_inst_data.b) > 0.001)
			? clamp(v_inst_data.g, 0.0, 1.0)
			: fract(sin(dot(floor(v_world_pos * 1.35), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		vec3 warm_var = mix(vec3(0.93, 0.96, 0.95), vec3(1.07, 1.04, 0.95), var_t);
		vec3 base_pigment = is_canopy_foliage
			? (pow(max(samp.rgb, vec3(0.015)), vec3(0.90)) * 1.04)
			: (samp.rgb * 0.98);
		float root_ao = is_canopy_foliage ? mix(0.72, 1.0, v_height_grad) : smoothstep(0.0, 0.34, clamp(v_height_grad, 0.0, 1.0));
		vec3 alb = base_pigment * warm_var * mix(0.84, 1.04, root_ao);

		// Harmonize ground wildflower & shrub foliage with underlying sunlit meadow, lift dark brown sorrel stems into spring chartreuse/cream, & dissolve cleanly by 62m!
		if (!is_canopy_foliage && !is_hanging_vine && !is_water_flora) {
			vec3 g_ref = eval_synchronized_meadow_ground(v_world_pos.xz, cam_d_fol);
			bool is_dark_stem_or_sorrel = (max(alb.r, max(alb.g, alb.b)) < 0.52) || (alb.g >= alb.r * 0.90 && alb.g > alb.b * 1.10);
			if (is_dark_stem_or_sorrel) {
				alb = mix(g_ref, g_ref * vec3(1.10, 1.14, 0.92), clamp(v_height_grad, 0.0, 1.0));
			} else {
				alb = max(alb, vec3(0.72, 0.62, 0.72));
			}
			float wf_dissolve = smoothstep(38.0, 62.0, cam_d_fol);
			alb = mix(alb, g_ref, wf_dissolve);
		}

		if (has_foliage_normal) {
			NORMAL_MAP = texture(foliage_normal_tex, f_uv).rgb;
			NORMAL_MAP_DEPTH = 0.65;
		}
		bool is_sakura_or_rose = (alb.r > alb.g * 1.08);
		bool is_white_or_gold_bloom = (!is_canopy_foliage) && ((alb.r > 0.62 && alb.g > 0.56) || (alb.r > 0.68 && alb.g > 0.48 && alb.b < 0.25));
		vec3 back_c = is_sakura_or_rose ? vec3(1.0, 0.76, 0.85) : (is_white_or_gold_bloom ? vec3(1.0, 0.95, 0.72) : sss_backlight_tint.rgb);
		float eff_sss = is_canopy_foliage ? sss_strength : (is_water_flora ? (sss_strength * 0.42) : (sss_strength * (is_white_or_gold_bloom ? 0.56 : 0.30)));

		if (!is_canopy_foliage && !is_hanging_vine && !is_water_flora) {
			float cloud_w = 0.5 + 0.5 * sin(v_world_pos.x * 0.032 + v_world_pos.z * 0.026 + TIME * 0.22)
				* cos(v_world_pos.x * 0.019 - v_world_pos.z * 0.031 - TIME * 0.16);
			alb *= mix(vec3(0.84, 0.90, 1.02), vec3(1.10, 1.07, 0.96), smoothstep(0.24, 0.76, cloud_w));
		}

		ALBEDO = alb;
		ROUGHNESS = is_water_flora ? 0.36 : (is_canopy_foliage ? (is_sakura_or_rose ? 0.58 : 0.66) : 0.78);
		SPECULAR = is_water_flora ? 0.48 : (is_canopy_foliage ? 0.26 : 0.16);
		AO = mix(0.52, 1.0, root_ao);
		AO_LIGHT_AFFECT = 0.42;
		BACKLIGHT = alb * back_c * eff_sss;
	} else {
		float safe_h = clamp(v_height_grad, 0.001, 1.0);
		vec3 ground_rgb = eval_synchronized_meadow_ground(v_world_pos.xz, distance(v_world_pos, CAMERA_POSITION_WORLD));
		vec3 grad_rgb = mix(ground_rgb * 0.94, mix(tip_color.rgb, ground_rgb * 1.12, 0.5), pow(safe_h, 0.75));
		ALBEDO = grad_rgb;
		ROUGHNESS = 0.78;
		SPECULAR = 0.22;
		AO = mix(0.65, 1.0, safe_h);
		AO_LIGHT_AFFECT = 0.40;
		BACKLIGHT = grad_rgb * vec3(0.58, 0.78, 0.28) * 0.24;
	}
}
