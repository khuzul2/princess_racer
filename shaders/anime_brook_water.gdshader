shader_type spatial;
render_mode blend_mix, depth_draw_always, diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://shaders/painted_noise.gdshaderinc"

// V9 Option W2 — Infinity Nikki Sunlit Crystal-Pebble & Water-Lily Brook Shader
// - ZERO 2.4m polygonal Voronoi giraffe-skin caustic webbing
// - Smooth world-space painted pebble & sandbar bed (eliminates 3.48m ValleyTerrainMesh SCREEN_TEXTURE polygon facets!)
// - Crystal-clear warm aquamarine pebble shallows deepening into glossy sapphire mirror pools
// - Aerial-visible painted sky & cumulus-cloud Fresnel sheen + organic wave-warped lace shoreline foam + focused sun-path diamond sparkles!

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D riverbed_pebble_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 shallow_turquoise : source_color = vec4(0.10, 0.80, 0.68, 1.0);
uniform vec4 deep_cerulean : source_color = vec4(0.04, 0.35, 0.68, 1.0);
uniform vec4 sky_reflection_tint : source_color = vec4(0.56, 0.85, 0.99, 1.0);
uniform vec4 foam_ivory : source_color = vec4(0.97, 0.99, 1.00, 1.0);
uniform vec4 sun_glint_gold : source_color = vec4(1.00, 0.96, 0.80, 1.0);
uniform vec3 sun_dir_ws = vec3(-0.42, -0.56, -0.71);
uniform float caustics_strength : hint_range(0.0, 1.5, 0.05) = 0.0;
uniform float sun_sparkle_strength : hint_range(0.0, 3.0, 0.05) = 1.45;
uniform vec2 flow_dir = vec2(0.88, 0.47);
uniform float flow_speed : hint_range(0.1, 4.0, 0.05) = 1.05;
uniform float refraction_strength : hint_range(0.0, 0.08, 0.002) = 0.018;
uniform float water_opacity : hint_range(0.4, 1.0, 0.01) = 0.92;

varying vec3 v_world_pos;
varying vec2 v_stream_uv;
varying float v_weir_mask;
varying float v_water_depth_m;

float b_hash(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float b_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(b_hash(i), b_hash(i + vec2(1.0, 0.0)), f.x),
		mix(b_hash(i + vec2(0.0, 1.0)), b_hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm_silk(vec2 p) {
	mat2 rot1 = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	float v = 0.58 * b_noise(p);
	p = rot1 * p * 2.07 + vec2(4.3, -2.8);
	v += 0.28 * b_noise(p);
	p = rot1 * p * 2.11 + vec2(-1.9, 6.4);
	v += 0.14 * b_noise(p);
	return v;
}

void vertex() {
	v_weir_mask = COLOR.g;
	v_water_depth_m = COLOR.b * 2.5 - 0.5;
	v_stream_uv = UV;
	float depth_gate = clamp(v_water_depth_m / 0.35, 0.0, 1.0);
	VERTEX.y += sin(VERTEX.x * 1.1 + VERTEX.z * 0.9 + TIME * 2.0) * 0.016 * depth_gate;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t_flow = TIME * flow_speed;
	float cam_dist = distance(v_world_pos, CAMERA_POSITION_WORLD);

	// Reconstruct exact submerged riverbed world Y from DEPTH_TEXTURE (0 hard polygon scissor edge!)
	float raw_d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 ndc_bg = vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
	vec4 view_bg = INV_PROJECTION_MATRIX * ndc_bg;
	float inv_w = (abs(view_bg.w) > 1e-5) ? (1.0 / view_bg.w) : 1e5;
	view_bg.xyz *= inv_w;
	vec3 bg_world = (INV_VIEW_MATRIX * vec4(view_bg.xyz, 1.0)).xyz;
	bool valid_bg = (raw_d > 0.00001) && ((-view_bg.z) > (-VERTEX.z));
	float raw_depth_y = valid_bg ? clamp(v_world_pos.y - bg_world.y, 0.0, 2.4) : max(0.0, v_water_depth_m);
	// The drawn ground is coarser than the real bank: the brook ends at a wavy shore even where that lies a little too low,
	// and no film of water a few centimetres deep covers flat grass. Piers and stones in deep water keep their waterline.
	float wave = paint_noise(v_world_pos.xz * 0.45);
	float bank = abs(v_stream_uv.x * 2.0 - 1.0) + (wave - 0.5) * 0.16;
	float film = (0.05 + 0.06 * wave) * (1.0 - smoothstep(0.15, 0.40, v_water_depth_m));
	raw_depth_y = min(raw_depth_y - film, (0.90 - bank) * 2.6);
	float edge = clamp(fwidth(raw_depth_y) * 1.5, 0.004, 0.02); // a clear line, not a mist over the grass
	if (raw_depth_y <= 0.004) {
		discard;
	}

	// Organic shoreline depth modulation dissolves coarse 3.48m terrain-grid linear slope edges into natural wavy water coves!
	float shore_warp = (fbm_silk(v_world_pos.xz * 0.65 + vec2(TIME * 0.12, -TIME * 0.09)) - 0.5) * 0.20 * smoothstep(0.02, 0.42, raw_depth_y);
	float real_depth_y = max(0.005, raw_depth_y + shore_warp);
	float depth_norm = clamp(real_depth_y / 1.05, 0.0, 1.0);

	float u_cross = v_stream_uv.x;
	float s_arc = v_stream_uv.y;
	vec2 ripple_p = vec2(u_cross * 7.5, s_arc * 0.24 - t_flow * 0.85);
	float rip_a = fbm_silk(ripple_p);
	float rip_b = fbm_silk(vec2(u_cross * 13.0 + 3.1, s_arc * 0.42 - t_flow * 1.25));
	float eps = 0.14;
	float wave_atten = mix(1.0, 0.32, smoothstep(35.0, 125.0, cam_dist));
	float nx = (fbm_silk(ripple_p + vec2(eps, 0.0)) - rip_a) * wave_atten;
	float nz = (fbm_silk(ripple_p + vec2(0.0, eps)) - rip_a) * wave_atten;
	vec3 wave_nrm = normalize(vec3(-nx * 0.78, -nz * 0.78, 1.0));

	// Foreground-safe screen-space refraction (used strictly in 0..18cm shore rim for wet boulder/root contact!)
	vec2 cand_uv = clamp(SCREEN_UV + wave_nrm.xy * refraction_strength * clamp(real_depth_y * 1.3, 0.0, 1.0), vec2(0.002), vec2(0.998));
	float ref_d = textureLod(depth_tex, cand_uv, 0.0).r;
	vec4 view_ref = INV_PROJECTION_MATRIX * vec4(cand_uv * 2.0 - 1.0, ref_d, 1.0);
	view_ref.xyz *= ((abs(view_ref.w) > 1e-5) ? (1.0 / view_ref.w) : 1e5);
	vec2 ref_uv = ((-view_ref.z) > (-VERTEX.z)) ? cand_uv : SCREEN_UV;
	vec3 raw_bed = textureLod(screen_tex, ref_uv, 0.0).rgb;

	// Smooth world-space procedural rounded anime river pebbles & warm golden sandbars (ZERO rectangular street-brick mortar strips & ZERO 3.48m terrain facets!)
	vec2 bed_xz = valid_bg ? bg_world.xz : v_world_pos.xz;
	vec2 p_uv1 = bed_xz * 2.6 + wave_nrm.xy * 0.16;
	vec2 p_uv2 = vec2(bed_xz.x * 0.8 - bed_xz.y * 0.6, bed_xz.x * 0.6 + bed_xz.y * 0.8) * 4.4 + vec2(1.7, -3.1);
	vec2 cell1 = floor(p_uv1);
	vec2 f1 = fract(p_uv1) - vec2(0.5) - (vec2(b_hash(cell1), b_hash(cell1 + vec2(7.3, 2.9))) - vec2(0.5)) * 0.36;
	float peb1 = 1.0 - smoothstep(0.20, 0.44, length(f1 * vec2(1.0, 1.25)));
	vec2 cell2 = floor(p_uv2);
	vec2 f2 = fract(p_uv2) - vec2(0.5) - (vec2(b_hash(cell2 + vec2(3.1, 5.7)), b_hash(cell2 + vec2(9.2, 1.4))) - vec2(0.5)) * 0.36;
	float peb2 = 1.0 - smoothstep(0.18, 0.42, length(f2 * vec2(1.2, 0.95)));
	float peb_tint_h = b_hash(cell1 + vec2(11.4, 4.8));
	vec3 stone_warm = mix(vec3(0.62, 0.60, 0.52), vec3(0.84, 0.79, 0.66), peb_tint_h);
	vec3 stone_jade = mix(vec3(0.46, 0.60, 0.56), vec3(0.74, 0.76, 0.68), b_hash(cell2));
	vec3 sand_base = mix(vec3(0.66, 0.64, 0.52), vec3(0.82, 0.77, 0.62), smoothstep(0.30, 0.74, fbm_silk(bed_xz * 0.22 + vec2(2.1, -4.3))));
	vec3 sculpted_bed = mix(sand_base, stone_warm, peb1 * 0.68);
	sculpted_bed = mix(sculpted_bed, stone_jade, peb2 * 0.42);
	// Subtle fine <25cm close-range-only sun-dapple shimmer on shallow pebbles (< 28m camera distance only!)
	float close_dapple = smoothstep(0.60, 0.84, b_noise(bed_xz * 3.8 + vec2(-t_flow * 0.9, t_flow * 0.6)) * b_noise(bed_xz * 4.5 - vec2(t_flow * 0.7, 1.4)));
	sculpted_bed += vec3(0.30, 0.27, 0.13) * close_dapple * (1.0 - smoothstep(14.0, 32.0, cam_dist)) * (1.0 - depth_norm);
	vec3 clean_bed = mix(raw_bed, sculpted_bed, smoothstep(0.02, 0.14, raw_depth_y));

	vec3 cam_vec = CAMERA_POSITION_WORLD - v_world_pos;
	vec3 view_dir = (length(cam_vec) > 1e-4) ? normalize(cam_vec) : vec3(0.0, 1.0, 0.0);
	vec3 sdir_w = (dot(sun_dir_ws, sun_dir_ws) > 1e-6) ? normalize(sun_dir_ws) : vec3(-0.42, -0.56, -0.71);
	vec3 ws_n = normalize(vec3(wave_nrm.x * 1.30, 1.0, wave_nrm.y * 1.30));
	vec3 refl_dir = reflect(-view_dir, ws_n);

	// Option W2 Crystal-Pebble Aquamarine Shallows -> Glossy Sapphire Mirror Pools
	vec3 clear_pebbles = clean_bed * mix(vec3(1.06, 1.02, 0.88), vec3(0.56, 0.88, 0.84), depth_norm * 0.72);
	vec3 nikki_vol = mix(shallow_turquoise.rgb, deep_cerulean.rgb, smoothstep(0.15, 0.86, depth_norm));
	vec3 water_rgb = mix(clear_pebbles, nikki_vol, clamp(smoothstep(0.04, 0.76, real_depth_y) * 0.78, 0.0, 0.82));

	// Aerial & Ground Sky + Cumulus-Cloud Mirror Sheen + Shaded Emerald Bank Reflection
	vec2 sky_uv = v_world_pos.xz * 0.025 + wave_nrm.xy * 0.25 + vec2(TIME * 0.01, -TIME * 0.008);
	float cloud_s = smoothstep(0.56, 0.68, fbm_silk(sky_uv * 2.0));
	vec3 sky_col = mix(sky_reflection_tint.rgb, vec3(0.96, 0.98, 1.00), cloud_s * 0.65);
	float fres = clamp(0.20 + 0.62 * pow(1.0 - clamp(view_dir.y, 0.0, 1.0), 2.4), 0.20, 0.78);
	water_rgb = mix(water_rgb, sky_col, fres * smoothstep(0.16, 0.56, depth_norm) * 0.46);

	float bank_refl = smoothstep(0.04, 0.16, real_depth_y) * (1.0 - smoothstep(0.20, 0.48, real_depth_y));
	float leaf_rip = smoothstep(0.42, 0.66, b_noise(vec2(s_arc * 0.45, u_cross * 16.0) + wave_nrm.xy * 1.4));
	water_rgb = mix(water_rgb, vec3(0.08, 0.36, 0.25), bank_refl * leaf_rip * 0.36);

	// Delicate Lace Shoreline Foam & Watermill Weir Wake
	float lip_foam = (1.0 - smoothstep(0.034, 0.052, raw_depth_y + (rip_b - 0.5) * 0.04)) * smoothstep(0.004, 0.004 + edge, raw_depth_y) * 0.88;
	float weir_foam = smoothstep(0.32, 0.62, v_weir_mask + (rip_a - 0.42) * 0.5) * 0.86;
	float foam_m = clamp(max(lip_foam, weir_foam), 0.0, 1.0);
	water_rgb = mix(water_rgb, foam_ivory.rgb, foam_m);

	// Focused Sun-Path Diamond Sparkle Lane (clustered gracefully along sunlit wave crests)
	vec3 emi = vec3(0.0);
	if (sun_sparkle_strength > 0.01 && foam_m < 0.55) {
		float sun_align = max(0.001, dot(refl_dir, -sdir_w));
		float crest_mask = smoothstep(0.56, 0.76, rip_a);
		float diamond = smoothstep(0.52, 0.72, b_noise(v_world_pos.xz * 3.8 + vec2(t_flow * 1.1, -t_flow * 0.7))) * crest_mask;
		float dist_sp = 1.0 - smoothstep(32.0, 155.0, cam_dist);
		emi = sun_glint_gold.rgb * ((diamond * pow(sun_align, 10.0) * 1.05 + pow(sun_align, 36.0) * 0.85) * sun_sparkle_strength * dist_sp * (1.0 - foam_m) * smoothstep(0.18, 0.45, real_depth_y));
	}

	ALBEDO = water_rgb;
	EMISSION = emi;
	ROUGHNESS = mix(0.12, 0.62, foam_m);
	SPECULAR = mix(0.90, 0.25, foam_m);
	NORMAL_MAP = wave_nrm * 0.5 + vec3(0.5);
	NORMAL_MAP_DEPTH = 0.75;
	float shore_alpha = mix(0.45, 1.0, smoothstep(0.02, 0.20, raw_depth_y)) * smoothstep(0.004, 0.004 + edge, raw_depth_y);
	ALPHA = clamp(max(shore_alpha * mix(0.76, 0.97, depth_norm), foam_m * 0.96) * water_opacity / 0.92, 0.0, 0.98);
}
