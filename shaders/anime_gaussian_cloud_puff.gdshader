shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// v8 Diverse 4x4 (16-Tile) Painterly Stylized Gaussian Cloud Puff Shader (Hybrid A+C)
// - Single-tap 4x4 (2048x2048) asymmetric Makoto Shinkai / Ghibli cloud brush atlas (Turrets, Wind Shelves, Stratus Ribbons, Valley Waves)
// - Per-puff artistic roll rotation with sun-consistent rotated normal lighting
// - Luminous Sunset Underlight bounce (eliminates muddy gray undersides in Amber Sunset!)
// - 1:1 palette sync with anime_sky_panorama.gdshader across Daylight, Amber Sunset, Golden, Rose, Moonlit & Twilight

uniform sampler2D puff_atlas_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

global uniform vec4 g_world_wind_vec;
global uniform vec4 g_world_wind_travel;
global uniform vec4 g_world_wind_gust;

uniform vec3 sun_dir_ws = vec3(0.45, 0.56, -0.69); // Points TOWARD sun/moon
uniform vec4 crown_peak_color : source_color = vec4(1.38, 1.37, 1.34, 1.0);
uniform vec4 warm_lit_color : source_color = vec4(1.06, 1.12, 1.20, 1.0);
uniform vec4 mid_pocket_color : source_color = vec4(0.64, 0.78, 0.96, 1.0);
uniform vec4 shadow_base_color : source_color = vec4(0.42, 0.58, 0.84, 1.0);
uniform vec4 rim_silver_color : source_color = vec4(1.48, 1.40, 1.16, 1.0);
uniform vec4 horizon_haze_color : source_color = vec4(0.76, 0.89, 0.99, 1.0);

uniform float cloud_opacity_scale : hint_range(0.0, 1.5, 0.02) = 0.96;
uniform float silver_lining_strength : hint_range(0.0, 2.0, 0.02) = 0.98;
uniform float sunset_underlight : hint_range(0.0, 1.0, 0.02) = 0.0;
uniform float wind_drift_speed : hint_range(0.0, 2.0, 0.02) = 0.20;
uniform float soft_depth_cumulus_m : hint_range(1.0, 30.0, 0.5) = 12.0;
uniform float soft_depth_strata_m : hint_range(2.0, 40.0, 0.5) = 14.0;
uniform float cam_fade_near_m : hint_range(0.5, 12.0, 0.25) = 2.5;
uniform float cam_fade_far_m : hint_range(4.0, 28.0, 0.5) = 13.0;
uniform float night_mode_factor : hint_range(0.0, 1.0, 0.02) = 0.0;
uniform float painted : hint_range(0.0, 1.0) = 0.0; // 1: white in the light and blue underneath, as in a painted film

#include "res://shaders/painted_look.gdshaderinc"

varying vec4 v_custom;
varying vec2 v_atlas_uv;
varying vec3 v_world_pos;
varying vec3 v_cam_right;
varying vec3 v_cam_up;
varying vec2 v_roll_cs;
varying float v_view_z;
varying float v_flip_x;
varying float v_is_wisp;
varying float v_wrap_fade;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	bool is_strata = (INSTANCE_CUSTOM.a < 0.5);

	// Unpack explicit 4x4 tile index (0..15) + per-puff deterministic seed (0..1) from INSTANCE_CUSTOM.g
	float packed_g = clamp(INSTANCE_CUSTOM.g, 0.0, 0.9999);
	float tile_idx = floor(packed_g * 16.0);
	float seed = fract(packed_g * 16.0);
	bool is_wisp = (tile_idx >= 7.5 && tile_idx < 11.5);
	v_is_wisp = is_wisp ? 1.0 : 0.0;

	vec3 center_ws = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float rad_x = max(0.25, (length(MODEL_MATRIX[0].xyz) + length(MODEL_MATRIX[2].xyz)) * 0.5);
	float rad_y = max(0.25, length(MODEL_MATRIX[1].xyz));

	// Unified World Wind Advection + Atmospheric Altitude Wind-Shear + Seamless Periodic Sky Domain Wrapping!
	float wind_act = g_world_wind_gust.w;
	float gust_env = g_world_wind_gust.x;
	float wind_spd = length(g_world_wind_vec.xyz);
	v_wrap_fade = 1.0;

	float base_r_xz = length(center_ws.xz);
	bool is_fly_gate = (!is_strata && base_r_xz < 165.0 && center_ws.y < 42.0);

	if (wind_act > 0.5 && (length(g_world_wind_travel.xz) > 0.001 || wind_spd > 0.05)) {
		if (is_strata) {
			// The valley's banks of cloud lie on the ground beside the road. They sway where they are, or the wind would
			// carry them over the road and into the trees. (The phase starts anew after 1024 turns, so the factors are 1/8 and 1/4.)
			float sway = sin(g_world_wind_travel.w * 0.125 + seed * 6.2831853) * min(1.5 + wind_spd * 0.35, 5.0);
			center_ws.xz += vec2(sin(g_world_wind_gust.z), cos(g_world_wind_gust.z)) * sway;
			center_ws.y += cos(g_world_wind_travel.w * 0.25 + seed * 6.2831853) * 0.38 * (0.5 + gust_env);
		} else if (is_fly_gate) {
			// Keep Fly-Through Sky-Ring veils anchored to the flight corridor while streaming & billowing downwind!
			float w_xz_c = length(g_world_wind_vec.xz);
			vec2 wdir_xz = (w_xz_c > 0.05) ? (g_world_wind_vec.xz / w_xz_c) : vec2(0.92, -0.38);
			float local_ph = g_world_wind_travel.w * 0.45 + seed * 6.2831853;
			float stream_off = sin(local_ph) * (1.8 + min(wind_spd, 18.0) * 0.22);
			center_ws.xz += wdir_xz * stream_off;
			center_ws.y += cos(local_ph * 1.3 + seed * 4.0) * (0.35 + gust_env * 0.55);
		} else {
			// Authentic atmospheric altitude shear: high cirrus wisps sail 1.35x, skyline cumulus 0.95x!
			float shear_mul = is_wisp ? 1.35 : 0.95;
			float box_half = 410.0;
			vec2 drifted_xz = center_ws.xz + g_world_wind_travel.xz * shear_mul;
			// Seamless toroidal periodic wrap inside [-box_half .. +box_half] so clouds sail infinitely without ever emptying the sky!
			vec2 wrapped_xz = mod(drifted_xz + vec2(box_half), vec2(box_half * 2.0)) - vec2(box_half);
			// Prevent wrapped outer skyline towers from drifting directly across the central courtyard/viaduct (keeps valley center crisp!)
			float wrapped_r = length(wrapped_xz);
			float min_r = 196.0;
			if (wrapped_r < min_r) {
				float push_t = 1.0 - smoothstep(min_r * 0.45, min_r, wrapped_r);
				// Smoothly lift & thin clouds passing near center rather than hard clipping
				center_ws.y += push_t * 34.0;
				v_wrap_fade *= (1.0 - push_t * 0.35);
			}
			center_ws.xz = wrapped_xz;
			// Smooth fade near wrap box perimeter so entering/exiting clouds materialize invisibly on the far horizon!
			float edge_m = max(abs(wrapped_xz.x), abs(wrapped_xz.y));
			v_wrap_fade *= 1.0 - smoothstep(box_half * 0.78, box_half * 0.98, edge_m);
			// Subtle billowing vertical heave on rolling gusts
			float billow_t = g_world_wind_travel.w * 0.35 + seed * 6.2831853;
			center_ws.y += cos(billow_t) * 0.65 * (0.5 + gust_env);
		}
	} else {
		float drift_t = TIME * wind_drift_speed + seed * 6.2831853;
		center_ws += vec3(
			sin(drift_t * 0.26) * (is_strata ? 1.50 : (is_wisp ? 1.15 : 0.65)),
			cos(drift_t * 0.38 + seed * 3.1) * (is_strata ? 0.16 : 0.22),
			cos(drift_t * 0.22) * (is_strata ? 1.15 : 0.52)
		);
	}

	vec3 cam_z = normalize(INV_VIEW_MATRIX[2].xyz);
	vec3 cam_u_raw = normalize(INV_VIEW_MATRIX[1].xyz);
	vec3 cam_u = is_strata ? normalize(mix(cam_u_raw, vec3(0.0, 1.0, 0.0), 0.54)) : normalize(mix(cam_u_raw, vec3(0.0, 1.0, 0.0), 0.30));
	vec3 cam_r = normalize(cross(cam_u, cam_z));
	v_cam_right = cam_r;
	v_cam_up = cam_u;

	// Strict horizon-level flat condensation bases: ZERO roll on shelves/decks/strata (tile >= 4) and tiny +/-3.5 deg on upper turrets ONLY!
	float roll_amp = (tile_idx < 3.5) ? 0.06 : 0.0;
	float roll_ang = (fract(seed * 13.71) * 2.0 - 1.0) * roll_amp;
	float cr = cos(roll_ang);
	float sr = sin(roll_ang);
	v_roll_cs = vec2(cr, sr);

	vec2 q_orig = vec2(mod(tile_idx, 4.0), floor(tile_idx * 0.25)) * 0.25;
	v_flip_x = (fract(seed * 19.37) > 0.5) ? -1.0 : 1.0;
	vec2 local_uv = vec2((v_flip_x < 0.0) ? (1.0 - UV.x) : UV.x, UV.y);
	v_atlas_uv = q_orig + clamp(local_uv, vec2(0.012), vec2(0.988)) * 0.25;

	// Apply billboard-plane roll before non-uniform aspect scaling so ribbons tilt smoothly without shearing
	vec2 v_local = vec2(VERTEX.x * rad_x, VERTEX.y * rad_y);
	vec2 v_rot = vec2(v_local.x * cr - v_local.y * sr, v_local.x * sr + v_local.y * cr);
	vec3 world_p = center_ws + cam_r * v_rot.x + cam_u * v_rot.y;
	v_world_pos = world_p;

	vec4 view_p = VIEW_MATRIX * vec4(world_p, 1.0);
	v_view_z = max(0.01, -view_p.z);
	POSITION = PROJECTION_MATRIX * view_p;
}

void fragment() {
	bool is_strata = (v_custom.a < 0.5);
	float h_norm = clamp(v_custom.r, 0.0, 1.0);
	float exposure = clamp(v_custom.b, 0.0, 1.0);
	float class_dens = is_strata ? clamp(v_custom.a * 2.0, 0.42, 0.90) : clamp((v_custom.a - 0.5) * 2.0, 0.40, 1.0);

	vec4 samp = texture(puff_atlas_tex, v_atlas_uv);
	float raw_a = samp.a;
	// Soft gossamer opacity on wispy high tufts so they feather softly into the sky (zero dark surfboard bars!)
	float wisp_alpha_mul = mix(1.0, 0.68, v_is_wisp);
	float alpha = raw_a * class_dens * cloud_opacity_scale * wisp_alpha_mul * v_wrap_fade;
	if (alpha < 0.012) {
		discard;
	}

	// Smooth Linear Depth-Buffer Contact Fade
	float raw_scene_d = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	if (raw_scene_d > 0.00001) {
		vec4 ndc_s = vec4(SCREEN_UV * 2.0 - 1.0, raw_scene_d, 1.0);
		vec4 vp_s = INV_PROJECTION_MATRIX * ndc_s;
		float scene_z = -(vp_s.z / max(abs(vp_s.w), 0.00001));
		float soft_range = is_strata ? soft_depth_strata_m : soft_depth_cumulus_m;
		alpha *= smoothstep(-0.25, soft_range, scene_z - v_view_z);
	}

	alpha *= smoothstep(cam_fade_near_m, cam_fade_far_m, v_view_z) * (1.0 - smoothstep(580.0, 900.0, v_view_z));
	if (alpha < 0.008) {
		discard;
	}

	// Sculpted 3D Normal rotated by exact billboard roll angle so sun lighting stays 100% physically coherent
	vec3 s_dir = (length(sun_dir_ws) > 0.001) ? normalize(sun_dir_ws) : vec3(0.45, 0.56, -0.69);
	vec3 cam_fwd = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float nx0 = (samp.r * 2.0 - 1.0) * v_flip_x;
	float ny0 = (samp.g * 2.0 - 1.0);
	float nx = nx0 * v_roll_cs.x - ny0 * v_roll_cs.y;
	float ny = nx0 * v_roll_cs.y + ny0 * v_roll_cs.x;
	float nz = sqrt(max(0.06, 1.0 - clamp(nx * nx + ny * ny, 0.0, 0.94)));
	vec3 local_n = normalize(v_cam_right * nx + v_cam_up * ny + cam_fwd * nz);

	vec3 macro_n = normalize(vec3(local_n.x * 0.40, mix(-0.62, 0.96, h_norm), local_n.z * 0.40));
	vec3 n_eff = normalize(mix(local_n, macro_n, is_strata ? 0.56 : 0.42));

	float ndl = dot(n_eff, s_dir);
	float pocket_relief = samp.b;

	// Balanced 4-Zone Shinkai Lighting Drive (preserves full 3D top-to-bottom sculptural volume in BOTH Daylight & Amber Sunset!)
	float wisp_lift = v_is_wisp * 0.30;
	float light_drive = (pocket_relief * 2.0 - 1.0) * 0.48
		+ (h_norm * 2.0 - 1.0) * mix(0.42, 0.38, sunset_underlight)
		+ ndl * 0.25
		+ (exposure * 2.0 - 1.0) * 0.16
		+ wisp_lift;

	float z_pocket = smoothstep(-0.52, -0.02, light_drive);
	float z_warm   = smoothstep(0.06, 0.48, light_drive);
	float z_crown  = smoothstep(0.44, 0.84, light_drive);

	vec3 cloud_col = mix(shadow_base_color.rgb, mid_pocket_color.rgb, z_pocket);
	cloud_col = mix(cloud_col, warm_lit_color.rgb, z_warm);
	cloud_col = mix(cloud_col, crown_peak_color.rgb, z_crown);

	// Subtle warm horizon bounce on lower sunset cloud edges (weighted by outer shell exposure so interior overlapping puffs never show rim rings!)
	float fringe = clamp(1.0 - smoothstep(0.16, 0.84, raw_a), 0.0, 1.0);
	if (sunset_underlight > 0.01) {
		float outer_shell = smoothstep(0.38, 0.82, exposure);
		float rim_lip = fringe * (1.0 - smoothstep(0.0, 0.42, h_norm)) * outer_shell;
		vec3 glow_rim = mix(mid_pocket_color.rgb, warm_lit_color.rgb, 0.48) * 1.06;
		cloud_col = mix(cloud_col, max(cloud_col, glow_rim), clamp(rim_lip, 0.0, 1.0) * sunset_underlight * 0.28);
	}

	// Beer-Powder Edge Blending (softens overlapping puff edges while preserving cool blue/warm coral shadow chroma!)
	float cos_sun = max(0.0001, dot(-cam_fwd, s_dir));
	float hg = pow(cos_sun, 7.0) * 0.90 + pow(cos_sun, 2.2) * 0.32;
	vec3 local_powder = mix(mid_pocket_color.rgb, warm_lit_color.rgb, z_warm) * 1.06;
	cloud_col = mix(cloud_col, max(cloud_col, local_powder), fringe * 0.28);

	// Crisp Mie Silver-Lining Halo along backlit rims, stratus wisps & upper sun-kissed crowns
	float silver_mask = (hg * (0.28 + 0.72 * fringe) + (z_crown + v_is_wisp * 0.35) * fringe * 0.36) * (0.35 + 0.65 * exposure);
	cloud_col += rim_silver_color.rgb * silver_mask * silver_lining_strength * (is_strata ? 0.38 : 0.62);

	if (is_strata) {
		cloud_col = mix(cloud_col, mix(horizon_haze_color.rgb, warm_lit_color.rgb, 0.55), 0.24 * (1.0 - h_norm));
	}

	// Atmospheric horizon integration matching anime_sky_panorama's horizon haze
	float aerial_t = smoothstep(210.0, 580.0, v_view_z) * mix(0.32, 0.20, night_mode_factor);
	cloud_col = mix(cloud_col, horizon_haze_color.rgb, aerial_t);

	ALBEDO = clamp(cloud_col, vec3(0.04), vec3(1.58));
	ALPHA = clamp(alpha, 0.0, is_strata ? 0.86 : (v_is_wisp > 0.5 ? 0.88 : 0.95));
	if (painted > 0.0) {
		vec3 way = v_world_pos - CAMERA_POSITION_WORLD;
		float near = 1.0 - smoothstep(130.0, 230.0, length(way));
		float bright = dot(cloud_col, vec3(0.2126, 0.7152, 0.0722));
		float t = smoothstep(0.58, 1.34, bright) * (1.0 - 0.75 * fringe * near); // from near every puff would have a white outline
		vec3 shade = mix(vec3(0.385, 0.520, 0.760), vec3(0.580, 0.700, 0.870), smoothstep(0.30, 0.80, bright));
		vec3 paint = mix(mix(vec3(0.500, 0.630, 0.830), shade, near), vec3(0.720, 0.800, 0.900), smoothstep(0.0, 0.40, t));
		paint = mix(paint, vec3(0.880, 0.895, 0.905), smoothstep(0.30, 0.66, t));
		paint = mix(paint, vec3(0.955, 0.930, 0.880), smoothstep(0.70, 0.98, t));
		ALBEDO = mix(ALBEDO, light_for_picture(paint * mood_sun), painted);
		float thin = (is_strata ? 0.44 : 0.80) * mix(mix(0.42, 1.0, near), 1.0, smoothstep(0.05, 0.50, t));
		// far off and low over the hills only the sunny parts stay, so that the painted mountains show between the clouds
		thin *= mix(max(smoothstep(0.10, 0.30, normalize(way).y), near), 1.0, smoothstep(0.35, 0.80, t));
		ALPHA *= mix(1.0, thin, painted);
	}
}
