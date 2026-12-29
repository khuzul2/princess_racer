shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded, cull_disabled;

// Option B1 — Seamless C-infinity 360-deg Champagne-Ivory Wind-Current Ribbons & Crisp Sakura Petals
// Computes ALL wave harmonics strictly from world azimuth theta = atan(z, x) with INTEGER frequencies,
// mathematically guaranteeing ZERO wrap seam or V-kink across the full 360-deg valley perimeter!

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 gold_core_color : source_color = vec4(1.26, 1.18, 0.86, 1.0);
uniform vec4 silk_veil_color : source_color = vec4(1.08, 1.02, 0.86, 1.0);
uniform vec4 petal_color : source_color = vec4(1.18, 0.76, 0.86, 1.0);
uniform float flow_speed : hint_range(0.2, 4.0, 0.05) = 1.25;
uniform float ribbon_intensity : hint_range(0.0, 2.0, 0.02) = 0.0;

varying vec3 v_world_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float theta_v = atan(wp.z, wp.x);
	float t_v = TIME * flow_speed;
	// Strictly integer azimuth harmonics (6 & 11) -> 100% C-infinity seamless across theta = +-PI!
	float breath = sin(6.0 * theta_v - t_v * 1.4) * 1.15 + cos(11.0 * theta_v + t_v * 0.9) * 0.55;
	VERTEX.y += breath;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (ribbon_intensity <= 0.005) {
		discard;
	}
	float theta = atan(v_world_pos.z, v_world_pos.x); // Seamless world azimuth in [-PI..+PI]
	float v = UV.y * 2.0 - 1.0;                       // -1..+1 across airy vertical ribbon height
	float t = TIME * flow_speed;

	// 2 airy intertwining champagne-ivory calligraphic silk streams (strict integer azimuth frequencies!)
	float c1 = sin(8.0 * theta - t * 1.55) * 0.42 + cos(5.0 * theta + t * 0.65) * 0.14;
	float c2 = sin(13.0 * theta - t * 2.05 + 1.8) * 0.34 - sin(7.0 * theta - t * 1.1) * 0.12;

	float s1 = exp(-pow((v - c1) / 0.058, 2.0));
	float s2 = exp(-pow((v - c2) / 0.044, 2.0)) * 0.78;
	float veil = exp(-pow((v - c1 * 0.75) / 0.30, 2.0)) * 0.16;

	// Gentle traveling sunlit breeze swells (integer frequency 4 around 360 deg!)
	float swell = 0.48 + 0.52 * (0.5 + 0.5 * sin(4.0 * theta - t * 1.85));

	// Crisp notched pink cherry-blossom petals drifting along the slipstream (integer 144 cells -> 1:1 square world aspect ratio!)
	float cell_u = (theta + 3.14159265) / 6.28318530 * 144.0 - t * 1.45;
	float cell_id = floor(cell_u);
	float pu = (fract(cell_u) - 0.5) * 4.2;
	float pv_center = sin(cell_id * 2.71 + 0.5) * 0.48;
	float pv = (v - pv_center) / 0.145;
	// Rotated heart-notched sakura petal silhouette with crisp smoothstep edges (true petal proportions!)
	float ang_p = sin(cell_id * 4.3) * 0.85 + t * 0.55;
	float cp = cos(ang_p);
	float sp = sin(ang_p);
	vec2 rp = vec2(pu * cp - pv * sp, pu * sp + pv * cp);
	float notch = max(0.0, -rp.y - 0.25) * 0.50;
	float petal_d = length(vec2(rp.x * 1.35, rp.y * 0.95)) + notch;
	float petal_mask = (1.0 - smoothstep(0.46, 0.66, petal_d)) * step(0.68, fract(sin(cell_id * 19.7 + 3.1) * 43758.5));

	float lat_fade = 1.0 - smoothstep(0.80, 1.0, abs(v));
	float cam_d = distance(v_world_pos, CAMERA_POSITION_WORLD);
	float dist_fade = smoothstep(3.5, 11.0, cam_d) * (1.0 - smoothstep(135.0, 225.0, cam_d));

	float raw_d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	float prox_fade = 1.0;
	if (raw_d > 0.00001) {
		vec4 view_bg = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
		float inv_w_bg = (abs(view_bg.w) > 1e-5) ? (1.0 / view_bg.w) : 0.0;
		view_bg.xyz *= inv_w_bg;
		prox_fade = clamp(((-view_bg.z) - (-VERTEX.z)) / 1.8, 0.0, 1.0);
	}

	float stream_w = clamp((s1 + s2) * swell, 0.0, 1.25);
	float alpha_stream = (stream_w * 0.54 + veil * swell) * lat_fade;
	float alpha_petal = petal_mask * 0.86 * lat_fade;
	float alpha_raw = clamp(max(alpha_stream, alpha_petal) * dist_fade * prox_fade * ribbon_intensity, 0.0, 0.78);
	if (alpha_raw <= 0.015) {
		discard;
	}

	vec3 col = mix(silk_veil_color.rgb, gold_core_color.rgb, clamp(stream_w * 0.82, 0.0, 1.0));
	col = mix(col, petal_color.rgb, clamp(petal_mask * 0.95, 0.0, 1.0));
	ALBEDO = col;
	ALPHA = alpha_raw;
}
