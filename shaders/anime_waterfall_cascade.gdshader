shader_type spatial;
render_mode blend_mix, depth_draw_always, diffuse_burley, specular_schlick_ggx, cull_disabled;

// V6 Option W1 — Rock-Split Multi-Ribbon Studio Ghibli / Granblue Relink Anime Cliffside Waterfall & Plunge Ripples Shader
//   - Rich opaque-core frothy white anime foam & luminous cel-shaded jade-turquoise streams (occludes background rock cleanly — ZERO ghost rock stripes!)
//   - Protruding central rock-splitter crags & mossy shelves physically divide the streams in 3D depth
//   - Crisp hand-painted concentric white anime foam ripple rings on the turquoise plunge pool!

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 core_aqua_color : source_color = vec4(0.18, 0.70, 0.74, 1.0);
uniform vec4 deep_teal_color : source_color = vec4(0.08, 0.48, 0.60, 1.0);
uniform vec4 foam_ivory_color : source_color = vec4(0.98, 0.99, 1.00, 1.0);
uniform vec4 mist_backlight_color : source_color = vec4(0.92, 0.98, 1.00, 1.0);
uniform float cascade_speed : hint_range(0.4, 5.0, 0.05) = 2.15;
uniform float foam_density : hint_range(0.2, 1.8, 0.05) = 1.22;
uniform float opacity_scale : hint_range(0.3, 1.0, 0.02) = 0.98;
uniform float streaks_along : hint_range(1.0, 4.0, 0.1) = 1.0; // more for a stream that falls farther than about 11 m
uniform float foot_fade : hint_range(0.001, 0.3, 0.001) = 0.12; // share of the stream that fades out at its foot, less for a longer stream

varying vec3 v_world_pos;
varying vec4 v_vert_col;

float wf_hash(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.45);
	return fract(p.x * p.y);
}

float wf_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(wf_hash(i), wf_hash(i + vec2(1.0, 0.0)), f.x),
		mix(wf_hash(i + vec2(0.0, 1.0)), wf_hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float wf_fbm(vec2 p) {
	float v = 0.54 * wf_noise(p);
	p = p * 2.08 + vec2(3.7, -1.9);
	v += 0.30 * wf_noise(p);
	p = p * 2.14 + vec2(-2.3, 5.1);
	v += 0.16 * wf_noise(p);
	return v;
}

void vertex() {
	v_vert_col = COLOR;
	float mid_flex = sin(clamp(UV.y, 0.0, 1.0) * 3.14159265);
	float flutter = sin(UV.y * 16.0 - TIME * cascade_speed * 5.0 + UV.x * 11.0) * 0.035 * mid_flex * (1.0 - COLOR.g);
	VERTEX += NORMAL * flutter;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float is_plunge_ring = v_vert_col.g;
	float edge_feather = v_vert_col.r;
	float ledge_splash_boost = v_vert_col.b;
	float t = TIME * cascade_speed;

	if (is_plunge_ring > 0.5) {
		// Crisp Studio Ghibli Concentric White Anime Plunge-Pool Foam Rings & Frothy Impact Boil on Turquoise River!
		vec2 centered = UV * 2.0 - vec2(1.0);
		float r = length(centered);
		float ang = atan(centered.y, centered.x);
		float n_ang = wf_fbm(vec2(ang * 3.0 + 1.4, r * 3.8 - t * 1.05));
		float n_fine = wf_fbm(vec2(ang * 6.5 - 0.8, r * 6.8 - t * 1.40));

		float core_impact = (1.0 - smoothstep(0.08, 0.32, r + (n_ang - 0.5) * 0.14)) * smoothstep(0.20, 0.54, n_ang * 0.58 + n_fine * 0.42);
		float ring_wave = sin(r * 22.0 - t * 3.8 + (n_ang - 0.5) * 2.4);
		float concentric_rings = smoothstep(0.46, 0.82, ring_wave) * smoothstep(0.22, 0.34, r) * (1.0 - smoothstep(0.58, 0.90, r)) * smoothstep(0.22, 0.58, n_ang);
		float foam_tot = clamp((core_impact * 1.05 + concentric_rings * 0.96) * foam_density, 0.0, 1.0);
		// Soft depth-buffer proximity feathering so plunge-foam rings never show hard angular polygon notches against boulders or riverbanks!
		float raw_bg_d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
		float bank_feather = 1.0;
		if (raw_bg_d > 0.00001) {
			vec4 view_bg = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_bg_d, 1.0);
			view_bg.xyz *= ((abs(view_bg.w) > 1e-5) ? (1.0 / view_bg.w) : 1e5);
			float dz_bg = (-view_bg.z) - (-VERTEX.z);
			bank_feather = smoothstep(0.02, 0.34, dz_bg);
		}
		float radial_alpha = smoothstep(0.14, 0.42, foam_tot) * (1.0 - smoothstep(0.62, 0.94, r)) * bank_feather * 0.90;
		if (radial_alpha <= 0.02) {
			discard;
		}
		ALBEDO = mix(core_aqua_color.rgb, foam_ivory_color.rgb, clamp(0.72 + foam_tot * 0.28, 0.0, 1.0));
		ROUGHNESS = 0.32;
		SPECULAR = 0.70;
		EMISSION = foam_ivory_color.rgb * (foam_tot * 0.38);
		BACKLIGHT = mist_backlight_color.rgb * 0.38;
		ALPHA = clamp(radial_alpha * opacity_scale, 0.0, 0.94);
	} else {
		// Option W1: Silky Vertical Studio Ghibli Cascade Threads, Aerated White Foam Crests/Shelf-Splash, & Organic Noise-Feathered Spray Edges!
		float v_grav = (UV.y + 0.48 * UV.y * UV.y) * streaks_along;
		float domain_warp = (wf_noise(vec2(UV.x * 3.8, v_grav * 0.85 - t * 0.90)) - 0.5) * 0.18;
		// High-aspect vertical liquid filaments (UV.x * 16..30 vs v_grav * 0.6..1.2 -> long silky falling water threads, ZERO boxy horizontal camo blotches!)
		vec2 uv_ribbon_macro = vec2(UV.x * 15.5 + domain_warp, v_grav * 0.62 - t * 1.45);
		vec2 uv_ribbon_silk = vec2(UV.x * 29.0 - domain_warp * 0.65, v_grav * 1.15 - t * 2.05);
		vec2 uv_splash_froth = vec2(UV.x * 9.5 + domain_warp * 0.45, v_grav * 2.6 - t * 2.25);

		float f_macro = wf_fbm(uv_ribbon_macro);
		float f_silk = wf_fbm(uv_ribbon_silk);
		float f_froth = wf_fbm(uv_splash_froth);

		float silk_strands = smoothstep(0.24, 0.74, f_macro * 0.54 + f_silk * 0.46);
		float highlight_ribbons = smoothstep(0.46, 0.76, f_macro * 0.46 + f_silk * 0.54);

		float u_norm = abs(UV.x * 2.0 - 1.0);
		float crest_notch_curve = pow(u_norm, 1.6) * 0.14 + (f_froth - 0.5) * 0.08;
		float crest_rollover = (1.0 - smoothstep(0.04, 0.27, UV.y - crest_notch_curve)) * smoothstep(0.18, 0.52, f_macro * 0.52 + f_froth * 0.48);
		float shelf_bounce = ledge_splash_boost * smoothstep(0.20, 0.56, f_froth * 0.58 + f_macro * 0.42);
		float plunge_plume = smoothstep(0.62, 0.94, UV.y + (f_froth - 0.5) * 0.14) * smoothstep(0.18, 0.52, f_froth * 0.64 + f_silk * 0.36);
		float internal_foam = highlight_ribbons * (0.48 + 0.52 * smoothstep(0.32, 0.80, f_froth));

		float foam_m = clamp(max(max(crest_rollover * 1.12, shelf_bounce * 1.08), max(plunge_plume * 1.14, internal_foam * 0.88)) * foam_density, 0.0, 1.0);
		float anime_foam = smoothstep(0.20, 0.50, foam_m) * 0.64 + smoothstep(0.54, 0.80, foam_m) * 0.36;

		// Organic noise-eroded wispy spray borders (breaks up ruler-straight ribbon sides!)
		float edge_wisps = (f_froth - 0.5) * 0.20 + (f_macro - 0.5) * 0.10;
		float side_mask = smoothstep(0.02, 0.30, UV.x + edge_wisps) * (1.0 - smoothstep(0.70, 0.98, UV.x - edge_wisps)) * mix(0.45, 1.0, edge_feather);
		float top_feather = smoothstep(crest_notch_curve, crest_notch_curve + 0.10, UV.y);
		float bot_feather = 1.0 - smoothstep(1.0 - foot_fade, 1.0, UV.y);

		float water_core_alpha = 0.78 + 0.16 * silk_strands;
		float raw_alpha = side_mask * top_feather * bot_feather * mix(water_core_alpha, 0.98, anime_foam);
		if (raw_alpha <= 0.04) {
			discard;
		}

		float eps = 0.03;
		float sx = wf_fbm(uv_ribbon_macro + vec2(eps, 0.0)) - f_macro;
		float sy = wf_fbm(uv_ribbon_macro + vec2(0.0, eps)) - f_macro;
		vec3 wf_nrm = normalize(vec3(-sx * 1.15, -sy * 0.36, 1.0));

		// Harmonious 3-tone Studio Ghibli cel-aqua -> sky-aqua -> ivory-foam water gradient
		vec3 soft_sky_aqua = vec3(0.54, 0.86, 0.90);
		vec3 water_core = mix(core_aqua_color.rgb, soft_sky_aqua, clamp(0.24 + silk_strands * 0.76, 0.0, 1.0));
		vec3 col = mix(water_core, foam_ivory_color.rgb, anime_foam);

		ALBEDO = col;
		ROUGHNESS = mix(0.16, 0.46, anime_foam);
		SPECULAR = mix(0.88, 0.42, anime_foam);
		EMISSION = mix(core_aqua_color.rgb * 0.14, foam_ivory_color.rgb * 0.40, anime_foam);
		NORMAL_MAP = wf_nrm * 0.5 + vec3(0.5);
		NORMAL_MAP_DEPTH = 0.80;
		BACKLIGHT = mist_backlight_color.rgb * (0.34 + 0.34 * anime_foam);
		ALPHA = clamp(raw_alpha * opacity_scale, 0.0, 0.98);
	}
}
