shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Infinity Nikki-Grade Stylized Disney-PBR Architecture, Masonry, Timber & Prop Shader
// Full Godot 4.7 Forward+ GI compatibility (SSAO, SSIL, SDFGI, ReflectionProbes, VolumetricFog — NO ambient_light_disabled, NO cartoon world outlines!)
// Pairs asset macro baseColor/normal/ORM with triplanar 2K micro-detail normal & roughness overlays (700-950 px/m) so close-up columns, beams,
// bridges, cottages, and balustrades exhibit tactile chiseled limestone pores and fibrous aged-oak grain instead of ~40 px/m baked UV blur.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform bool has_base_normal = false;
uniform sampler2D base_normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform bool has_base_orm = false;
uniform sampler2D base_orm_tex : filter_linear_mipmap_anisotropic, hint_default_white;

uniform vec4 base_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float delight_shadow_lift : hint_range(0.0, 0.5, 0.01) = 0.22;
uniform float palette_pastel_harmony : hint_range(0.0, 1.0, 0.02) = 0.65;
uniform bool is_metallic_accent = false;
uniform float emissive_lantern_boost : hint_range(0.0, 4.0, 0.05) = 0.0;

// 2K Triplanar Micro-Detail Library (0=Auto Classify Stone vs Wood/Tile, 1=Limestone/Plaster, 2=Oak/Ceramic, 3=Botanical/Foliage Soft, 4=Chiseled Stratified Cliff Rock)
uniform int detail_material_mode : hint_range(0, 4, 1) = 0;
uniform sampler2D detail_stone_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_stone_orm_tex : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D detail_wood_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_wood_orm_tex : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float detail_scale_stone : hint_range(0.2, 4.0, 0.05) = 1.35;
uniform float detail_scale_wood : hint_range(0.2, 4.0, 0.05) = 1.85;
uniform float detail_normal_strength : hint_range(0.0, 1.5, 0.02) = 0.62;

// World-Space Komorebi Canopy Dapple & Atmospheric Aerial Perspective
uniform bool use_komorebi_gobo = false;
uniform sampler2D komorebi_gobo_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float komorebi_strength : hint_range(0.0, 0.7, 0.01) = 0.24;
uniform vec3 sun_dir_ws = vec3(-0.42, -0.56, -0.71);
uniform vec4 shadow_chroma_floor : source_color = vec4(0.70, 0.68, 0.84, 1.0);
uniform vec4 aerial_mist_color : source_color = vec4(0.80, 0.89, 0.98, 1.0);
uniform float aerial_mist_amount : hint_range(0.0, 0.8, 0.01) = 0.0;
uniform float impostor_lod_fade_near_m = 0.0;
uniform float impostor_lod_fade_far_m = 0.0;
uniform bool enable_silk_ribbon_wind = false;
uniform float ribbon_pin_y = 3.55;

global uniform vec4 g_world_wind_vec;
global uniform vec4 g_world_wind_travel;
global uniform vec4 g_world_wind_gust;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying vec3 v_local_pos;

vec3 safe_norm3(vec3 v, vec3 fb) {
	float l2 = dot(v, v);
	return (l2 > 1e-8) ? (v * inversesqrt(l2)) : fb;
}

vec3 unpack_detail_nrm(vec3 enc, float str) {
	vec2 xy = (enc.xy * 2.0 - vec2(1.0)) * str;
	float z = max(0.08, enc.z * 2.0 - 1.0);
	return normalize(vec3(xy, z));
}

void vertex() {
	v_local_pos = VERTEX;
	if (enable_silk_ribbon_wind && VERTEX.y < ribbon_pin_y) {
		// Detect crimson silk ribbon vertices on Golden Wind-Bell Sky Rings while keeping golden metal & bronze bells 100% rigid!
		vec3 v_alb = textureLod(albedo_tex, UV, 2.0).rgb;
		if ((v_alb.r - v_alb.g) > 0.20 && (v_alb.g - v_alb.b) < 0.09) {
			float flex = clamp((ribbon_pin_y - VERTEX.y) / max(0.35, ribbon_pin_y), 0.0, 1.0);
			float flex2 = flex * flex;
			vec3 world_o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
			vec3 wind_ws = (g_world_wind_gust.w > 0.5) ? g_world_wind_vec.xyz : vec3(2.8, 0.0, 1.1);
			float w_spd = length(wind_ws);
			float w_norm = clamp(w_spd / 11.0, 0.0, 1.75);
			mat3 inv_m = transpose(mat3(
				normalize(MODEL_MATRIX[0].xyz),
				normalize(MODEL_MATRIX[1].xyz),
				normalize(MODEL_MATRIX[2].xyz)
			));
			vec3 wind_ls = inv_m * wind_ws;
			vec3 blow_d = (length(wind_ls) > 0.05) ? normalize(wind_ls) : vec3(1.0, 0.0, 0.0);
			float ph = g_world_wind_travel.w * 2.5 + world_o.x * 0.13 + world_o.z * 0.11 + VERTEX.z * 1.4;
			float wave = sin(flex * 6.8 - ph) * 0.68 + cos(flex * 11.5 - ph * 1.55) * 0.32;
			float gust_b = 1.0 + g_world_wind_gust.x * 0.65;
			// Smooth downwind silk trail + lively harmonic silk flutter at free tassel tips!
			VERTEX += blow_d * ((0.52 * w_norm * gust_b) * flex2 + wave * (0.14 + 0.22 * w_norm) * flex2);
			VERTEX.y += (0.18 * w_norm) * flex2;
			VERTEX.z += cos(flex * 5.2 - ph * 1.15) * (0.06 + 0.10 * w_norm) * flex2;
		}
	}
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = safe_norm3(MODEL_NORMAL_MATRIX * NORMAL, vec3(0.0, 1.0, 0.0));
}

void fragment() {
	vec3 eff_world_nrm = FRONT_FACING ? v_world_nrm : -v_world_nrm;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float cam_dist = distance(v_world_pos, CAMERA_POSITION_WORLD);
	if (impostor_lod_fade_far_m > impostor_lod_fade_near_m + 0.5) {
		float keep_t = 1.0 - smoothstep(impostor_lod_fade_near_m, impostor_lod_fade_far_m, cam_dist);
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
	float detail_fade = (detail_material_mode == 4)
		? (1.0 - smoothstep(55.0, 135.0, cam_dist))
		: (1.0 - smoothstep(26.0, 72.0, cam_dist));

	vec4 alb_s = texture(albedo_tex, UV);
	vec3 rgb = alb_s.rgb * base_tint.rgb;

	// 1. Soft De-Lighting & Infinity Nikki Pastel-Naturalistic Palette Harmonization:
	// Lifts crushed black AI crevices (RGB < 0.12) so real SSAO/SSIL/shadows sculpt depth, and softens harsh toy-plastic primary reds into dusty rosewood-terracotta!
	float luma = dot(rgb, vec3(0.299, 0.587, 0.114));
	if (delight_shadow_lift > 0.001) {
		float crush = 1.0 - smoothstep(0.02, 0.28, luma);
		vec3 lifted_floor = mix(vec3(0.21, 0.22, 0.25), rgb + vec3(0.15, 0.15, 0.17), 0.55);
		rgb = mix(rgb, max(rgb, lifted_floor), crush * max(delight_shadow_lift, 0.64));
	}
	// Classify crimson silk ribbons on metallic accent props BEFORE pastel harmony (gold has R > G >> B, whereas crimson silk has R >> G and G <= B + 0.06!)
	bool is_silk_ribbon = is_metallic_accent && ((rgb.r - rgb.g) > 0.24 && (rgb.g - rgb.b) < 0.06);
	bool eff_metal = is_metallic_accent && !is_silk_ribbon;

	if (palette_pastel_harmony > 0.01 && !is_metallic_accent) {
		float red_excess = clamp((rgb.r - max(rgb.g, rgb.b) - 0.18) / 0.42, 0.0, 1.0);
		vec3 rosewood = mix(vec3(luma), rgb * vec3(0.92, 1.06, 1.08) + vec3(0.02, 0.03, 0.03), 0.78);
		rgb = mix(rgb, rosewood, red_excess * palette_pastel_harmony * 0.72);

		float green_excess = clamp((rgb.g - max(rgb.r, rgb.b) - 0.06) / 0.30, 0.0, 1.0);
		vec3 olive_moss = mix(vec3(luma * 0.88), vec3(rgb.r * 0.95 + 0.03, rgb.g * 0.80, rgb.b * 0.92 + 0.02), 0.76);
		rgb = mix(rgb, olive_moss, green_excess * max(palette_pastel_harmony, 0.75) * 0.82);
	}

	// 2. Classify surface material for Dominant-Material Triplanar 2K Micro-Detail Overlay (cuts 50% of 2K texture taps!)
	bool is_green_foliage = (rgb.g > rgb.r + 0.035 && rgb.g > rgb.b + 0.04);
	bool is_pink_blossom = (rgb.r > 0.48 && rgb.b > 0.36 && (rgb.r - rgb.g) > 0.07 && (rgb.b - rgb.g * 0.82) > 0.02);
	bool is_botanical = (detail_material_mode == 3) || (detail_material_mode == 0 && (is_green_foliage || is_pink_blossom));
	float wood_weight = 0.0;
	if (detail_material_mode == 2) {
		wood_weight = 1.0;
	} else if (detail_material_mode == 0 && !is_botanical) {
		wood_weight = smoothstep(0.09, 0.22, rgb.r - rgb.b) * (1.0 - smoothstep(0.56, 0.76, luma));
	}

	// 3. Fast Dominant-Material Triplanar 2K Micro-Detail Normal + Cavity-AO + Roughness
	vec3 det_nrm = vec3(0.0, 0.0, 1.0);
	float det_ao = 1.0;
	float det_rough = 0.74;
	float det_spec = 0.42;

	if (detail_fade > 0.01 && !is_botanical) {
		vec3 tri_w = abs(eff_world_nrm);
		tri_w = max(tri_w - vec3(0.22), vec3(0.001));
		tri_w /= (tri_w.x + tri_w.y + tri_w.z);

		bool use_wood_set = (!is_metallic_accent) && (wood_weight > 0.48);
		float sc = is_metallic_accent ? 2.4 : (use_wood_set ? detail_scale_wood : detail_scale_stone);
		vec2 ux = v_world_pos.zy * sc;
		vec2 uy = v_world_pos.xz * sc;
		vec2 uz = v_world_pos.xy * sc;

		vec3 sn_raw;
		vec3 so_raw;
		if (use_wood_set) {
			sn_raw = texture(detail_wood_normal_tex, ux).rgb * tri_w.x
				+ texture(detail_wood_normal_tex, uy).rgb * tri_w.y
				+ texture(detail_wood_normal_tex, uz).rgb * tri_w.z;
			so_raw = texture(detail_wood_orm_tex, ux).rgb * tri_w.x
				+ texture(detail_wood_orm_tex, uy).rgb * tri_w.y
				+ texture(detail_wood_orm_tex, uz).rgb * tri_w.z;
		} else {
			sn_raw = texture(detail_stone_normal_tex, ux).rgb * tri_w.x
				+ texture(detail_stone_normal_tex, uy).rgb * tri_w.y
				+ texture(detail_stone_normal_tex, uz).rgb * tri_w.z;
			so_raw = texture(detail_stone_orm_tex, ux).rgb * tri_w.x
				+ texture(detail_stone_orm_tex, uy).rgb * tri_w.y
				+ texture(detail_stone_orm_tex, uz).rgb * tri_w.z;
		}

		float eff_n_str = is_metallic_accent ? (0.18 * detail_fade) : (detail_normal_strength * detail_fade);
		det_nrm = unpack_detail_nrm(sn_raw, eff_n_str);
		if (!is_metallic_accent) {
			det_ao = mix(1.0, so_raw.r, 0.55 * detail_fade);
			det_rough = mix(0.74, so_raw.g, 0.75 * detail_fade);
			det_spec = mix(0.42, so_raw.b, 0.65 * detail_fade);
		}
	}

	// Combine with asset's own PBR normal / ORM when present (Tripo HD v3.5 PBR models!)
	vec3 final_nrm = det_nrm;
	if (has_base_normal) {
		vec3 bn = unpack_detail_nrm(texture(base_normal_tex, UV).rgb, 0.92);
		final_nrm = normalize(vec3(bn.xy + det_nrm.xy, bn.z * det_nrm.z));
	}
	float final_ao = det_ao;
	float final_rough = det_rough;
	float final_metal = eff_metal ? 0.78 : 0.0;
	float ao_affect = 0.52;
	if (has_base_orm) {
		vec3 b_orm = texture(base_orm_tex, UV).rgb;
		if (b_orm.r > 0.02) {
			final_ao *= mix(1.0, b_orm.r, 0.68);
		}
		final_rough = clamp(mix(b_orm.g, det_rough, 0.38 * detail_fade), 0.16, 0.95);
		if (!is_metallic_accent) {
			final_metal = is_botanical ? 0.0 : clamp(b_orm.b * 0.32, 0.0, 0.35);
		}
	}
	if (!is_metallic_accent) {
		// Warm sunlit Disney-PBR masonry/timber balance matching single-KeyLight exposure
		rgb = clamp(rgb * vec3(1.14, 1.12, 1.08), vec3(0.0), vec3(0.94));
	}
	vec3 sdir_norm = safe_norm3(sun_dir_ws, vec3(-0.42, -0.56, -0.71));
	if (eff_metal) {
		// Rich 24k Amber-Gold calibrated against blue Sky IBL (R >> G >> B even under cyan sky reflection -> deep antique bronze shadows + blazing 24k gold crests!)
		vec3 wn = safe_norm3(eff_world_nrm, vec3(0.0, 1.0, 0.0));
		vec3 vd = safe_norm3(CAMERA_POSITION_WORLD - v_world_pos, vec3(0.0, 1.0, 0.0));
		vec3 refl = reflect(-vd, wn);
		float up_gold = smoothstep(-0.55, 0.55, wn.y);
		float sun_face = smoothstep(-0.25, 0.75, dot(wn, -sdir_norm));
		rgb = mix(vec3(0.38, 0.17, 0.02), vec3(1.00, 0.56, 0.08), clamp(0.25 + 0.45 * up_gold + 0.40 * sun_face, 0.0, 1.0));
		final_rough = 0.19;
		det_spec = 1.0;
		final_ao = mix(0.22, 1.0, 0.5 * up_gold + 0.5 * sun_face);
		ao_affect = 0.90;
		float sun_glint = pow(max(0.0001, dot(refl, -sdir_norm)), 12.0);
		float hor_band = smoothstep(0.02, 0.30, refl.y) * (1.0 - smoothstep(0.46, 0.80, refl.y));
		float fres_gold = pow(max(0.0001, 1.0 - clamp(dot(wn, vd), 0.0, 1.0)), 3.0);
		EMISSION += vec3(1.12, 0.68, 0.11) * (sun_glint * 1.10 + hor_band * 0.44 + fres_gold * sun_face * 0.28);
	} else if (is_silk_ribbon) {
		// Deep Sumptuous Royal Crimson Silk (low white-sky Fresnel so ribbons stay rich ruby-crimson, zero pastel pink!)
		rgb = vec3(0.34, 0.014, 0.036);
		final_metal = 0.0;
		final_rough = 0.50;
		det_spec = 0.24;
		BACKLIGHT = vec3(0.40, 0.018, 0.045);
	}

	// 4. Subtle Ground-Plinth Contact Weathering, Chiseled Cliff Strata, & High-Contrast Walnut/Emerald Tree-Root Moss!
	float plinth_ao = is_metallic_accent ? 1.0 : mix(0.84, 1.0, smoothstep(0.0, 0.55, v_local_pos.y));
	final_ao *= plinth_ao;
	if (detail_material_mode == 4 && !is_metallic_accent) {
		// High-Craft Studio Ghibli Chiseled Angular Warm-Umber & Sunlit Honey-Buff Crag Planes + Deep Crevice Calligraphy & Emerald Shelf Moss (ZERO putty-grey clay blobs!)
		vec3 p_crag = v_world_pos * 0.34;
		float block_a = sin(p_crag.x * 1.95 + p_crag.z * 1.45 + sin(p_crag.y * 0.95) * 1.35);
		float block_b = cos(p_crag.x * 1.25 - p_crag.z * 2.15 + cos(p_crag.y * 1.30) * 1.15);
		float diag_fissure = 1.0 - smoothstep(0.02, 0.17, abs(block_a * 0.62 + block_b * 0.38));
		float vert_joint = 1.0 - smoothstep(0.02, 0.15, abs(sin(p_crag.x * 2.6 - p_crag.z * 1.9 + block_b * 0.7)));
		float terrace_shelf = 1.0 - smoothstep(0.03, 0.16, abs(sin(p_crag.y * 1.05 + block_a * 0.85)));
		float rock_crevice = clamp(max(diag_fissure * 0.88, vert_joint * 0.76) + terrace_shelf * 0.38, 0.0, 1.0);

		// Planar Ghibli rock-facet normal quantization + sky/valley-bounce + sun contrast (warm honey-buff & ochre-umber sandstone even on North/South gorge walls!)
		vec3 wn_quant = safe_norm3(floor(eff_world_nrm * 4.5 + vec3(0.5)) / 4.5, vec3(0.0, 1.0, 0.0));
		float rock_ndl = dot(wn_quant, -sdir_norm);
		float sky_facet = smoothstep(-0.25, 0.72, wn_quant.y * 0.72 + abs(wn_quant.x) * 0.28);
		float sun_facet = clamp(0.42 * smoothstep(-0.32, 0.58, rock_ndl) + 0.58 * sky_facet, 0.0, 1.0);
		float rim_facet = smoothstep(0.54, 0.88, sun_facet);
		vec3 shadow_plane = vec3(0.56, 0.50, 0.45);
		vec3 mid_umber = vec3(0.80, 0.72, 0.61);
		vec3 sun_buff = vec3(0.96, 0.90, 0.79);
		vec3 ghibli_rock = mix(shadow_plane, mix(mid_umber, sun_buff, rim_facet), sun_facet);
		rgb = mix(rgb * ghibli_rock * 1.24, ghibli_rock, 0.82);
		// Soft warm sandstone strata crevices (no harsh black razor stripes!)
		rgb = mix(rgb, vec3(0.38, 0.33, 0.29), rock_crevice * 0.42);
		final_ao *= (1.0 - rock_crevice * 0.36);
		ao_affect = 0.68;

		float d_fx = cos(p_crag.x * 3.4 + p_crag.z * 2.5) * 0.46;
		float d_fy = sin(p_crag.y * 2.1 + block_a) * 0.34;
		final_nrm = normalize(vec3(final_nrm.x + d_fx, final_nrm.y + d_fy, final_nrm.z));

		float wet_gorge = 1.0 - smoothstep(-1.4, 1.15, v_world_pos.y);
		rgb *= mix(vec3(1.0), vec3(0.54, 0.58, 0.62), wet_gorge * 0.72);
		final_rough = mix(final_rough, 0.22, wet_gorge * 0.70);
		float ledge_moss = smoothstep(0.42, 0.78, eff_world_nrm.y) * smoothstep(0.18, 0.66, 0.5 + 0.5 * sin(v_world_pos.x * 0.52 + v_world_pos.z * 0.58));
		vec3 moss_col = mix(vec3(0.16, 0.38, 0.15), vec3(0.36, 0.58, 0.22), sun_facet);
		rgb = mix(rgb, moss_col, ledge_moss * 0.84);
		// Warm Studio Ghibli golden valley-bounce light so shaded South-facing sandstone gorge walls retain rich warm ochre-buff pigment instead of turning cold sky-blue!
		float dry_crag = (1.0 - rock_crevice * 0.85) * (1.0 - ledge_moss * 0.70);
		BACKLIGHT = ghibli_rock * vec3(0.46, 0.34, 0.18) * (0.45 + 0.55 * sun_facet) * dry_crag;
		EMISSION += ghibli_rock * vec3(0.22, 0.15, 0.06) * (0.35 + 0.65 * sun_facet) * dry_crag;
	} else if (detail_material_mode == 1 && !is_metallic_accent) {
		// Warm sunlit carved travertine-ivory limestone grain (keeps classical pergola columns & carved plinths creamy ivory even in canopy shade!)
		rgb *= mix(vec3(0.92, 0.87, 0.78), vec3(1.07, 1.03, 0.96), clamp(det_ao, 0.0, 1.0));
	} else if (!is_metallic_accent && (detail_material_mode == 2 || wood_weight > 0.22) && v_local_pos.y < 1.55) {
		// High-contrast rich walnut bark ridges vs velvety emerald moss tucked strictly into concave root hollows & bases (V4 Pillar 2!)
		float root_moss_h = (1.0 - smoothstep(0.15, 1.35, v_local_pos.y)) * smoothstep(0.05, 0.72, eff_world_nrm.y);
		float hollow_mask = smoothstep(0.42, 0.78, (1.0 - det_ao) * 0.85 + 0.5 * sin(v_world_pos.x * 4.2 + v_world_pos.z * 4.6));
		float root_moss_w = clamp(root_moss_h * hollow_mask, 0.0, 0.82);
		vec3 warm_walnut = mix(vec3(0.34, 0.20, 0.13), vec3(0.58, 0.38, 0.24), clamp(det_ao, 0.0, 1.0));
		rgb = mix(mix(rgb, warm_walnut, 0.55), vec3(0.20, 0.48, 0.17), root_moss_w);
		final_rough = mix(final_rough, 0.84, root_moss_w);
	}

	if (use_komorebi_gobo && komorebi_strength > 0.005 && !is_metallic_accent) {
		float sy = min(-0.25, sdir_norm.y);
		vec2 proj_xz = v_world_pos.xz - sdir_norm.xz * (v_world_pos.y / sy);
		vec3 gobo = texture(komorebi_gobo_tex, proj_xz * 0.068 + vec2(TIME * 0.006, -TIME * 0.004)).rgb;
		float dapple = smoothstep(0.28, 0.62, gobo.r * mix(0.74, 1.0, gobo.g));
		vec3 cool_shade = (detail_material_mode == 1 || detail_material_mode == 4) ? vec3(0.84, 0.82, 0.90) : vec3(0.52, 0.59, 0.88);
		vec3 shade_tint = mix(vec3(1.0), cool_shade, clamp(komorebi_strength * 1.15, 0.0, 0.76));
		vec3 sun_tint = vec3(1.10, 1.05, 0.97);
		rgb *= mix(shade_tint, sun_tint, dapple);
		final_ao *= mix(1.0 - komorebi_strength * 0.54, 1.0, dapple);
	}

	// 5. Botanical Subsurface Leaf / Blossom Translucency on Prop Hedges, Rose Vines & Sakura Boughs (tamed on rock moss so zero neon-chartreuse glow!)
	if (is_botanical) {
		final_rough = 0.72;
		vec3 sss_tint = is_pink_blossom ? vec3(1.0, 0.72, 0.82) : vec3(0.46, 0.68, 0.28);
		BACKLIGHT = rgb * sss_tint * (is_pink_blossom ? 0.58 : 0.28);
		EMISSION += rgb * (is_pink_blossom ? 0.14 : 0.05);
	}

	// 6. Optional Warm Lantern Glass Glow (Floral Streetlamps & Cottage Windows!)
	if (emissive_lantern_boost > 0.01) {
		float warm_glass = smoothstep(0.70, 0.92, rgb.r) * smoothstep(0.52, 0.82, rgb.g) * (1.0 - smoothstep(0.55, 0.85, rgb.b));
		EMISSION += vec3(1.0, 0.82, 0.52) * (warm_glass * emissive_lantern_boost);
	}

	// 7. Aerial Perspective Horizon Mist Integration
	if (aerial_mist_amount > 0.005) {
		rgb = mix(rgb, aerial_mist_color.rgb, clamp(aerial_mist_amount, 0.0, 0.75));
	}

	ALBEDO = rgb;
	METALLIC = final_metal;
	ROUGHNESS = clamp(final_rough, 0.14, 0.96);
	SPECULAR = clamp(det_spec, 0.18, 1.0);
	AO = clamp(final_ao, 0.15, 1.0);
	AO_LIGHT_AFFECT = ao_affect;
	NORMAL_MAP = final_nrm * 0.5 + vec3(0.5);
	NORMAL_MAP_DEPTH = 1.0;
}
