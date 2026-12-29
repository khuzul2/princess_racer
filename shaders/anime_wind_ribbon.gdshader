shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, cull_disabled;

// Gossamer Infinity Nikki / Granblue Relink Golden & Sakura Wind-Road Airflow Streamer Shader
// Renders feather-soft braided starlight-gold & sakura-rose slipstream calligraphy linking aerial Sky-Wing rings.

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 gold_core_color : source_color = vec4(1.42, 1.02, 0.32, 1.0);
uniform vec4 sakura_edge_color : source_color = vec4(1.18, 0.80, 0.36, 1.0);
uniform float flow_speed : hint_range(0.2, 4.0, 0.05) = 1.35;
uniform float ribbon_intensity : hint_range(0.0, 2.5, 0.02) = 1.25;
uniform float thread_width_scale : hint_range(0.5, 8.0, 0.05) = 1.0;
uniform float max_visible_dist : hint_range(80.0, 400.0, 5.0) = 210.0;

varying vec3 v_world_pos;

void vertex() {
	// Gentle 3D sinusoidal breathing wave along the spline ribbon
	float breath = sin(UV.x * 16.0 - TIME * flow_speed * 2.4) * 0.18 + cos(UV.x * 9.0 - TIME * flow_speed * 1.6) * 0.12;
	float end_pin = sin(clamp(UV.x, 0.0, 1.0) * 3.14159265);
	VERTEX.y += breath * end_pin;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float u = UV.x;
	float v = UV.y * 2.0 - 1.0; // -1..+1 across slender ribbon width
	float t = TIME * flow_speed;

	// 3 razor-crisp slender 24k champagne-gold calligraphic filigree threads (ZERO wide blurry milky-grey smoke tube!)
	float c1 = sin(u * 18.84955 - t * 2.6) * 0.52;
	float c2 = sin(u * 25.13274 - t * 3.4 + 2.1) * 0.42;
	float c3 = -cos(u * 12.56637 - t * 2.0 + 1.1) * 0.46;
	float d1 = (v - c1) / (0.032 * thread_width_scale);
	float d2 = (v - c2) / (0.024 * thread_width_scale);
	float d3 = (v - c3) / (0.028 * thread_width_scale);
	float s1 = exp(-(d1 * d1));
	float s2 = exp(-(d2 * d2)) * 0.85;
	float s3 = exp(-(d3 * d3)) * 0.72;

	// Twinkling golden starlight motes dancing along the calligraphic threads!
	float mote_u = fract(u * 22.0 - t * 1.8);
	float dm_u = (mote_u - 0.5) / 0.085;
	float dm_v = (v - c1 * 0.85) / 0.055;
	float star_mote = exp(-(dm_u * dm_u + dm_v * dm_v)) * 1.35;

	// Traveling luminous airflow packets gliding forward along the sky path
	float packet1 = pow(max(0.0001, 0.5 + 0.5 * sin(u * 12.56637 - t * 3.8)), 2.4);
	float packet2 = pow(max(0.0001, 0.5 + 0.5 * sin(u * 25.13274 - t * 5.2 + 1.7)), 3.2);
	float pulse = 0.42 + 0.58 * max(packet1, packet2 * 0.85);

	// Smooth taper near ring portals & distance fade so threads never clutter close camera or far horizon
	float end_fade = smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.88, 1.0, u));
	float lat_fade = 1.0 - smoothstep(0.82, 1.0, abs(v));
	float cam_d = distance(v_world_pos, CAMERA_POSITION_WORLD);
	float dist_fade = smoothstep(4.2, 12.5, cam_d) * (1.0 - smoothstep(max_visible_dist * 0.62, max_visible_dist, cam_d));

	// Soft depth proximity fade against terrain, rings, and Dragon wings
	float raw_d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	float prox_fade = 1.0;
	if (raw_d > 0.00001) {
		vec4 view_bg = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
		float inv_w_bg = (abs(view_bg.w) > 1e-5) ? (1.0 / view_bg.w) : 0.0;
		view_bg.xyz *= inv_w_bg;
		prox_fade = clamp(((-view_bg.z) - (-VERTEX.z)) / 1.8, 0.0, 1.0);
	}

	float filament = clamp(((s1 + s2 + s3) * pulse + star_mote) * end_fade * lat_fade * dist_fade * prox_fade, 0.0, 1.8);
	if (filament <= 0.015 || ribbon_intensity <= 0.001) {
		discard;
	}

	vec3 col = mix(sakura_edge_color.rgb, gold_core_color.rgb, clamp(s1 * 0.80 + star_mote * 0.65, 0.0, 1.0));
	ALBEDO = col * (filament * ribbon_intensity);
	ALPHA = clamp(filament * ribbon_intensity, 0.0, 1.0);
}
