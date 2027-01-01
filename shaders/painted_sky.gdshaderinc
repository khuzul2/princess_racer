// The sky of the track as a colour of light for every direction, for the sky itself and for water that mirrors it.
#include "res://shaders/painted_look.gdshaderinc"

uniform bool use_vista_panorama = true;
uniform bool is_twilight_sky = false;
uniform sampler2D vista_panorama_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float vista_yaw_offset : hint_range(-1.0, 1.0, 0.005) = 0.825;
uniform float vista_repeat_count : hint_range(1.0, 4.0, 1.0) = 2.0;

uniform vec4 sky_zenith : source_color = vec4(0.06, 0.36, 0.88, 1.0);
uniform vec4 sky_mid : source_color = vec4(0.18, 0.54, 0.96, 1.0);
uniform vec4 sky_horizon : source_color = vec4(0.72, 0.88, 0.99, 1.0);
uniform vec4 cloud_lit : source_color = vec4(1.36, 1.35, 1.32, 1.0);
uniform vec4 cloud_shadow : source_color = vec4(0.56, 0.70, 0.92, 1.0);
uniform float mood_grade_strength : hint_range(0.0, 1.0, 0.02) = 0.0;
uniform float sky_cloud_recede : hint_range(0.0, 1.0, 0.02) = 0.0;
uniform vec3 sun_direction = vec3(0.45, 0.56, -0.69);
uniform bool painted_sky = false; // true: by day the painting keeps its own colours

// the sky in the colours of the light mood. blur: the mip level of the painting, or -1 for the sky itself, where the graphics
// card chooses it. Only there the sun is a round disc: water breaks it up into the glitter that it has of its own
vec3 graded_sky(vec3 dir, float sun_dot, float blur) {
	float y = clamp(dir.y, 0.0, 1.0);

	vec3 proc_sky = mix(sky_horizon.rgb, sky_mid.rgb, smoothstep(0.0, 0.22, y));
	proc_sky = mix(proc_sky, sky_zenith.rgb, pow(max(0.001, smoothstep(0.08, 0.76, y)), 0.78));
	if (dir.y < 0.0) {
		proc_sky = mix(sky_horizon.rgb, mix(vec3(0.42, 0.64, 0.62) * mix(vec3(1.0), sky_horizon.rgb, mood_grade_strength), sky_horizon.rgb, 0.74), smoothstep(0.0, -0.09, dir.y));
	}

	vec3 col = proc_sky;
	if (use_vista_panorama && dir.y > -0.15 && dir.y < 0.78) {
		float az = atan(dir.x, dir.z);
		float raw_phase = fract((az / 6.2831853) + vista_yaw_offset) * max(1.0, vista_repeat_count);
		float tri_u = 1.0 - abs(mod(raw_phase, 2.0) - 1.0);
		float u = clamp(tri_u, 0.004, 0.996);
		float y_curve = pow(max(0.0001, clamp((dir.y + 0.088) / 0.80, 0.0, 1.0)), 0.82);
		float v = clamp(0.935 - y_curve * 0.915, 0.015, 0.968);
		vec3 vista_rgb = (blur < 0.0 ? texture(vista_panorama_tex, vec2(u, v)) : textureLod(vista_panorama_tex, vec2(u, v), blur)).rgb;
		float luma_v = dot(vista_rgb, vec3(0.299, 0.587, 0.114));
		float blue_sky_dom = clamp((vista_rgb.b - vista_rgb.r) * 2.4, 0.0, 1.0);

		// Extract clean cloud mask & internal shadow-to-lit luminance from painted panorama
		float cloud_billow = smoothstep(0.46, 0.78, luma_v) * (1.0 - blue_sky_dom * 0.86);
		float cloud_lit_t = smoothstep(0.44, 0.88, luma_v);
		float cloud_core = smoothstep(0.70, 0.92, luma_v) * (1.0 - blue_sky_dom);

		// Daylight canonical sky vs Mood-Synchronized sky (Amber Sunset, Golden, Rose, Moonlit, Twilight!)
		vec3 day_sky = mix(vec3(luma_v), vista_rgb, 1.32) * vec3(0.86, 1.00, 1.20);
		// In non-daylight moods (Sunset/Twilight/Moonlit), drive sky backdrop cleanly from proc_sky (zenith->mid->horizon) so sky NEVER stays cyan-blue during Amber Sunset!
		vec3 eff_sky = mix(day_sky, proc_sky * mix(0.88, 1.12, luma_v), clamp(mood_grade_strength, 0.0, 1.0));

		// Drive painted skybox clouds from the EXACT SAME cloud_shadow -> cloud_lit palette as our 3D Gaussian Clouds!
		vec3 day_cloud = mix(vec3(0.62, 0.76, 0.94), vec3(1.38, 1.37, 1.34), cloud_lit_t);
		vec3 mood_cloud = mix(cloud_shadow.rgb, cloud_lit.rgb, cloud_lit_t);
		vec3 eff_cloud = mix(day_cloud, mood_cloud, max(0.55, mood_grade_strength));
		eff_cloud += cloud_lit.rgb * 0.10 * cloud_core;

		// When 3D Volumetric Gaussian Clouds are ON, softly recede low-horizon wallpaper clouds (y < 0.24)
		// so 3D clouds sit cleanly in spacious sky without colliding against busy 2D cloud wallpaper behind them!
		float low_band = 1.0 - smoothstep(0.06, 0.26, dir.y);
		float eff_billow = cloud_billow * (1.0 - sky_cloud_recede * low_band * 0.58);

		vec3 composed = mix(eff_sky, eff_cloud, eff_billow);
		composed = clamp(composed, vec3(0.0), vec3(1.58));

		if (is_twilight_sky) {
			composed = mix(composed, composed * sky_horizon.rgb * 1.15, 0.25);
		}

		float top_fade = 1.0 - smoothstep(0.54, 0.76, dir.y);
		float bot_fade = smoothstep(-0.145, -0.055, dir.y);
		col = mix(proc_sky, composed, top_fade * bot_fade);
	}

	vec3 sun_halo_col = mix(sky_horizon.rgb, vec3(1.0, 0.88, 0.64), 0.55);
	col += sun_halo_col * pow(sun_dot, 8.0) * mix(0.24, 0.44, mood_grade_strength);
	col += mix(vec3(1.0, 0.95, 0.82), cloud_lit.rgb, 0.45) * pow(sun_dot, 52.0) * 0.36;
	col += vec3(1.0, 0.98, 0.90) * smoothstep(0.9980, 0.9995, sun_dot) * 1.25 * step(blur, -0.5);
	return col;
}

// by day: the painting in its own colours
vec3 sky_painting(vec3 dir, float sun_dot, float blur) {
	float phase = fract(atan(dir.x, dir.z) / TAU + vista_yaw_offset) * max(1.0, vista_repeat_count);
	float across = clamp(1.0 - abs(mod(phase, 2.0) - 1.0), 0.002, 0.998);
	float up = pow(clamp((dir.y + 0.088) / 0.80, 0.0001, 1.0), 0.82);
	vec3 paint = textureLod(vista_panorama_tex, vec2(across, clamp(0.935 - up * 0.915, 0.012, 0.968)), max(blur, 0.0)).rgb;
	paint = mix(paint, vec3(0.018, 0.115, 0.440), smoothstep(0.60, 0.80, dir.y)); // its own deep blue at the top
	paint = clamp(mix(vec3(dot(paint, vec3(0.2126, 0.7152, 0.0722))), paint, 1.16), vec3(0.0), vec3(1.0));
	vec3 light = light_for_picture(paint);
	light += vec3(1.0, 0.90, 0.70) * pow(sun_dot, 30.0) * 0.55;
	light += vec3(1.0, 0.97, 0.88) * smoothstep(0.9975, 0.9993, sun_dot) * 5.0 * step(blur, -0.5);
	return light;
}

// painted: by day the painting as it is, and the later the hour the more of the graded sky
vec3 sky_light(vec3 dir, bool painted, float blur) {
	vec3 s_dir = (length(sun_direction) > 0.001) ? normalize(sun_direction) : vec3(0.0, 0.7071, -0.7071);
	float sun_dot = max(0.0001, dot(dir, s_dir));
	vec3 col = vec3(0.0);
	if (!painted || mood_grade_strength > 0.001) {
		col = graded_sky(dir, sun_dot, blur);
	}
	if (painted) {
		col = mix(col, sky_painting(dir, sun_dot, blur), 1.0 - clamp(mood_grade_strength, 0.0, 1.0));
	}
	return col;
}
