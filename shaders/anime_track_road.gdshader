shader_type spatial;
render_mode depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/anime_style_layers.gdshaderinc"

// V8 Option R1 — Perspective-Invariant Stylized Anime Stone Road, Dressed Ashlar Bridge Deck & Golden Dirt Track Shader
//   - 100% POM-FREE (`pom_depth_scale == 0.0` — eliminates curved-UV MikkTSpace BINORMAL/-UV.y parallax perspective inversion!)
//   - Isotropic 3.20m x 3.20m world-meter OpenGL (+Y) beveled normal maps + 2K chiseled travertine micro-grain (100% perspective-true across 360 deg!)
//   - Zero Curb Overflow (curbed segments terminate strictly at +-hw inside the stone curbs; uncurbed dirt segments blend dirt->turf only!)
//   - Warm Sunlit Honey-Cream / Golden-Buff / Pearl-Travertine Luminance Harmony matching Screenshot 3 & Dressed Limestone Curbs!

uniform sampler2D cobble_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_hao_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D dirt_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_hao_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D turf_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_hao_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D detail_stone_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_komorebi_gobo = false;
uniform sampler2D komorebi_gobo_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 sun_dir_ws = vec3(-0.42, -0.56, -0.71);

uniform float normal_depth : hint_range(0.0, 2.5, 0.05) = 1.18;
uniform float pom_depth_scale : hint_range(0.0, 0.04, 0.001) = 0.0;
uniform bool is_bridge_cobble_deck = false;
uniform bool is_segmented_curb = false;
uniform float komorebi_strength : hint_range(0.0, 0.8, 0.01) = 0.30;
uniform vec4 shadow_tint : source_color = vec4(0.74, 0.73, 0.88, 1.0);
uniform vec4 horizon_haze_color : source_color = vec4(0.78, 0.88, 0.98, 1.0);

varying vec3 v_world_pos;
varying vec4 v_road_col;

vec3 safe_n3(vec3 v, vec3 fb) {
	float l2 = dot(v, v);
	return (l2 > 1e-8) ? (v * inversesqrt(l2)) : fb;
}

float r_hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float r_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(r_hash21(i), r_hash21(i + vec2(1.0, 0.0)), f.x),
		mix(r_hash21(i + vec2(0.0, 1.0)), r_hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

vec3 unpack_road_normal(vec3 enc, float strength) {
	vec2 xy = (enc.xy * 2.0 - vec2(1.0)) * strength;
	float z = max(0.15, enc.z * 2.0 - 1.0);
	return normalize(vec3(xy, z));
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_road_col = COLOR;
}

void fragment() {
	float cam_dist = distance(v_world_pos, CAMERA_POSITION_WORLD);
	float detail_fade = 1.0 - smoothstep(45.0, 150.0, cam_dist);
	float micro_fade = 1.0 - smoothstep(16.0, 38.0, cam_dist);
	vec2 xz = v_world_pos.xz;

	// Localized canopy shade mask (ONLY near real overhanging avenue/courtyard trees — keeps open bridge & sunlit village avenue bright like Screenshot 3!)
	float tree_canopy_mask = max(
		1.0 - smoothstep(22.0, 36.0, length(xz)),
		1.0 - smoothstep(16.0, 34.0, distance(xz, vec2(14.0, 33.0))) * 0.65
	);

	if (is_segmented_curb) {
		// Segmented Dressed-Limestone Curb Blocks (~0.90m block cadence with warm taupe mortar joints & warm cream/ivory stone variation!)
		float block_coord = UV.y * 4.65;
		float block_id = floor(block_coord);
		float joint_f = abs(fract(block_coord) - 0.5) * 2.0;
		float joint_groove = smoothstep(0.88, 0.985, joint_f);
		float b_hash = r_hash21(vec2(block_id, floor(UV.x * 2.0)));
		vec3 stone_base = mix(vec3(0.86, 0.81, 0.72), vec3(0.94, 0.90, 0.81), b_hash) * v_road_col.rgb;
		float top_chamfer = exp(-pow((UV.x - 0.24) / 0.08, 2.0)) * 0.055 + exp(-pow((UV.x - 0.76) / 0.08, 2.0)) * 0.045;
		vec3 curb_rgb = mix(stone_base + vec3(top_chamfer), vec3(0.58, 0.53, 0.45), joint_groove * 0.72);
		float d_joint = (fract(block_coord) > 0.5 ? 1.0 : -1.0) * smoothstep(0.82, 0.96, joint_f) * 0.58;
		vec3 micro_cn = unpack_road_normal(texture(detail_stone_normal_tex, xz * 1.45).rgb, 0.38 * detail_fade);
		vec3 curb_nrm = normalize(vec3(micro_cn.x, micro_cn.y + d_joint * detail_fade, micro_cn.z));
		if (use_komorebi_gobo && tree_canopy_mask > 0.01) {
			vec3 sdir_c = safe_n3(sun_dir_ws, vec3(-0.42, -0.56, -0.71));
			vec2 proj_c = xz - sdir_c.xz * (v_world_pos.y / min(-0.25, sdir_c.y));
			vec3 gobo_c = texture(komorebi_gobo_tex, proj_c * 0.074 + vec2(TIME * 0.006, -TIME * 0.004)).rgb;
			float dap_c = smoothstep(0.28, 0.62, gobo_c.r * mix(0.74, 1.0, gobo_c.g));
			vec3 shade_c = mix(vec3(1.0), vec3(0.78, 0.80, 0.93), clamp(komorebi_strength * tree_canopy_mask, 0.0, 0.48));
			curb_rgb *= mix(shade_c, vec3(1.06, 1.03, 0.98), dap_c);
		}
		ALBEDO = mix(curb_rgb, horizon_haze_color.rgb, smoothstep(145.0, 270.0, cam_dist) * 0.22);
		NORMAL_MAP = curb_nrm * 0.5 + vec3(0.5);
		NORMAL_MAP_DEPTH = 1.0;
		ROUGHNESS = mix(0.58, 0.86, joint_groove);
		SPECULAR = 0.34;
		AO = mix(1.0, 0.62, joint_groove * detail_fade);
		AO_LIGHT_AFFECT = 0.55;
	} else {
		float n_macro = r_vnoise(xz * 0.05);
		float n_mid = r_vnoise(xz * 0.19);

		// Exact 1:1 Isotropic World-Meter Tiling (1.0 UV.x = 8.80m / 2.75 = 3.20m; 1.0 UV.y = 4.1667m / 1.3021 = 3.20m -> 1.000:1 isotropic aspect!)
		// On BridgeCobblestoneDeck, uses 3.55m dressed ashlar limestone flagstone courses matching Screenshot 3 & carved bridge parapets!
		vec2 cob_uv = is_bridge_cobble_deck
			? vec2(UV.x * 2.816, UV.y * 1.174)
			: vec2(UV.x * 2.75, UV.y * 1.3021);
		vec2 dirt_uv = vec2(UV.x * 2.20, UV.y * 0.86);
		vec2 turf_uv = xz * 0.20;

		vec3 cob_alb = texture(cobble_albedo_tex, cob_uv).rgb;
		vec3 cob_hao = texture(cobble_hao_tex, cob_uv).rgb;
		vec3 cob_nrm = unpack_road_normal(texture(cobble_normal_tex, cob_uv).rgb, normal_depth * (is_bridge_cobble_deck ? 1.12 : 1.06) * detail_fade);

		if (micro_fade > 0.02) {
			vec3 micro_n = unpack_road_normal(texture(detail_stone_normal_tex, xz * 1.45).rgb, 0.38 * micro_fade);
			cob_nrm = normalize(vec3(cob_nrm.xy + micro_n.xy, cob_nrm.z * micro_n.z));
		}

		// Screenshot 3 Warm Honey-Cream, Travertine & Soft Pearl Per-Stone Mineral Harmony (keeps both Village Setts & Ashlar Bridge airy & sunlit!)
		float stone_crown = smoothstep(0.26, 0.54, cob_hao.r);
		float stone_id = clamp(r_vnoise(floor(cob_uv * (is_bridge_cobble_deck ? 4.0 : 8.0)) * 0.73) * 0.62 + n_mid * 0.38, 0.0, 1.0);
		vec3 mineral_tint = mix(
			vec3(0.95, 0.96, 1.01),
			mix(vec3(1.03, 1.00, 0.95), vec3(1.08, 1.02, 0.90), smoothstep(0.45, 0.86, stone_id)),
			smoothstep(0.18, 0.60, stone_id)
		);
		cob_alb *= mix(vec3(0.98, 0.96, 0.93), mineral_tint, stone_crown);

		// Whisper-delicate mossy mortar & fallen sakura petals (strictly light & painterly like Screenshot 3 — ZERO dark green/black joint grime!)
		float in_joint = 1.0 - smoothstep(0.16, 0.42, cob_hao.r);
		float joint_moss = in_joint * smoothstep(0.62, 0.86, n_macro) * 0.22;
		cob_alb = mix(cob_alb, vec3(0.44, 0.58, 0.38), joint_moss);
		float fallen_petal = in_joint * smoothstep(0.86, 0.94, r_vnoise(xz * 3.6 + vec2(11.3, 5.7)));
		cob_alb = mix(cob_alb, vec3(0.98, 0.77, 0.85), fallen_petal * 0.68);

		vec3 dirt_alb = texture(dirt_albedo_tex, dirt_uv).rgb;
		vec3 dirt_hao = texture(dirt_hao_tex, dirt_uv).rgb;
		vec3 dirt_nrm = unpack_road_normal(texture(dirt_normal_tex, dirt_uv).rgb, normal_depth * 0.90 * detail_fade);

		vec3 turf_alb = texture(turf_albedo_tex, turf_uv).rgb;
		vec2 uv_turf_b = vec2(xz.x * 0.8 - xz.y * 0.6, xz.x * 0.6 + xz.y * 0.8) * (0.20 * 0.39) + vec2(0.37, 0.71);
		turf_alb = mix(turf_alb, texture(turf_albedo_tex, uv_turf_b).rgb, smoothstep(0.32, 0.68, n_macro) * 0.45);
		turf_alb *= mix(vec3(0.90, 0.98, 0.94), vec3(1.12, 1.08, 0.90), smoothstep(0.24, 0.78, n_mid));
		float turf_h = texture(turf_hao_tex, turf_uv).r;
		vec3 turf_nrm = unpack_road_normal(texture(turf_normal_tex, turf_uv).rgb, normal_depth * 0.62 * detail_fade);

		float dl_rut = (UV.x - 0.31) / 0.11;
		float dr_rut = (UV.x - 0.69) / 0.11;
		float rut_m = clamp(exp(-(dl_rut * dl_rut)) + exp(-(dr_rut * dr_rut)), 0.0, 1.0);
		dirt_alb *= mix(1.02, 0.94, rut_m * 0.45);

		bool is_curbed_road = is_bridge_cobble_deck || (v_road_col.b > 0.5);
		float verge_in = is_curbed_road ? 1.0 : clamp(v_road_col.g, 0.0, 1.0);

		// Gate R1: Cobblestones exist ONLY inside curbed roadways (0.000m exterior cobble overflow!). Uncurbed country dirt shoulders blend dirt->turf only!
		float raw_cob_w = is_bridge_cobble_deck ? 1.0 : (is_curbed_road ? clamp(v_road_col.r, 0.0, 1.0) : (clamp(v_road_col.r, 0.0, 1.0) * smoothstep(0.72, 0.96, verge_in)));
		float w_cob = clamp(raw_cob_w + (r_vnoise(xz * 0.55) - 0.5) * 0.24 * raw_cob_w * (1.0 - raw_cob_w), 0.0, 1.0);
		float cob_mix = is_bridge_cobble_deck ? 1.0 : smoothstep(-0.16, 0.16, (w_cob + cob_hao.r * 0.40) - ((1.0 - w_cob) + dirt_hao.r * 0.36));

		vec3 road_alb = mix(dirt_alb, cob_alb, cob_mix);
		float road_h = mix(dirt_hao.r, cob_hao.r, cob_mix);
		float road_ao = mix(dirt_hao.g, cob_hao.g, cob_mix);
		float road_rough = mix(dirt_hao.b, cob_hao.b, cob_mix);
		vec3 road_nrm = normalize(mix(dirt_nrm, cob_nrm, cob_mix));

		float stone_poke = 1.0;
		if (!is_curbed_road) {
			float verge_noise = (r_vnoise(xz * 1.25) - 0.5) * 0.32;
			stone_poke = smoothstep(0.28, 0.76, verge_in + (road_h - turf_h) * 0.32 + verge_noise * (1.0 - verge_in));
			road_alb = mix(turf_alb, road_alb, stone_poke);
			road_nrm = normalize(mix(turf_nrm, road_nrm, stone_poke));
		}

		// Gentle Pastel Komorebi Canopy Dapple (strictly localized to tree-lined zones so open bridge & street match Screenshot 3's sunlit stone brightness!)
		float komo_ao = 1.0;
		if (use_komorebi_gobo && tree_canopy_mask > 0.01) {
			vec3 sdir_ws = safe_n3(sun_dir_ws, vec3(-0.42, -0.56, -0.71));
			vec2 proj_xz = xz - sdir_ws.xz * (v_world_pos.y / min(-0.25, sdir_ws.y));
			vec3 gobo = texture(komorebi_gobo_tex, proj_xz * 0.074 + vec2(TIME * 0.006, -TIME * 0.004)).rgb;
			float dapple = smoothstep(0.28, 0.62, gobo.r * mix(0.74, 1.0, gobo.g));
			float eff_k = clamp(komorebi_strength * tree_canopy_mask, 0.0, 0.45);
			vec3 cool_canopy = mix(vec3(1.0), vec3(0.76, 0.79, 0.93), eff_k);
			road_alb *= mix(cool_canopy, vec3(1.07, 1.04, 0.98), dapple);
			komo_ao = mix(1.0 - eff_k * 0.42, 1.0, dapple);
		}

		float haze_t = smoothstep(145.0, 270.0, cam_dist);
		road_alb = mix(road_alb, horizon_haze_color.rgb, haze_t * 0.22);

		ALBEDO = road_alb;
		NORMAL_MAP = road_nrm * 0.5 + vec3(0.5);
		NORMAL_MAP_DEPTH = 1.0;
		float crown_mask = smoothstep(0.35, 0.75, road_h);
		ROUGHNESS = clamp(mix(road_rough, road_rough * 0.80, (0.30 + 0.55 * rut_m) * cob_mix * crown_mask), 0.28, 0.94);
		SPECULAR = clamp(0.20 + cob_mix * crown_mask * 0.36, 0.16, 0.78);
		AO = clamp(mix(1.0, road_ao, 0.68 * detail_fade * stone_poke) * komo_ao, 0.32, 1.0);
		AO_LIGHT_AFFECT = 0.58;
	}
}
