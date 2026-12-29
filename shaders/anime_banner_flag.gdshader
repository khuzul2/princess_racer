shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Royal Heraldic Silk Pennant & Tournament Banner Cloth Shader
// Driven 100% by the Unified Global World Wind Field (g_world_wind_vec, g_world_wind_travel, g_world_wind_gust):
//   - UV.x = 0.0 pinned edge (stone architrave / wooden gable / castle finial) -> UV.x = 1.0 free swallowtail tip
//   - UV.y = 0.0 top edge -> UV.y = 1.0 bottom edge
//   - Smooth wind-vane alignment + gravity droop in Calm -> billowing silk snap waves in Breeze / Highland / Gale!

global uniform vec4 g_world_wind_vec;
global uniform vec4 g_world_wind_travel;
global uniform vec4 g_world_wind_gust;

uniform vec4 primary_color : source_color = vec4(0.76, 0.13, 0.22, 1.0);
uniform vec4 trim_gold_color : source_color = vec4(0.95, 0.78, 0.34, 1.0);
uniform vec4 accent_stripe_color : source_color = vec4(0.96, 0.92, 0.84, 1.0);
uniform float flag_length_m : hint_range(0.4, 8.0, 0.05) = 2.2;
uniform float flag_height_m : hint_range(0.2, 4.0, 0.05) = 0.85;
uniform bool is_vertical_banner = false;
uniform float swallowtail_cut : hint_range(0.0, 0.45, 0.02) = 0.24;
uniform float phase_seed = 0.0;

varying vec2 v_uv;
varying float v_ripple;

void vertex() {
	v_uv = UV;
	if (UV.x < -0.5) {
		v_ripple = 0.0;
	} else {
		vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		vec3 wind_ws = g_world_wind_vec.xyz;
		float wind_spd = length(wind_ws);
		float wind_act = g_world_wind_gust.w;
		float gust_env = g_world_wind_gust.x;

		// Fallback subtle breeze when wind_manager is inactive (e.g. standalone shader test)
		if (wind_act < 0.5) {
			wind_ws = vec3(1.8, 0.0, 0.6);
			wind_spd = 1.9;
		}

		// Transform world wind direction into banner local space
		mat3 inv_rot = transpose(mat3(
			normalize(MODEL_MATRIX[0].xyz),
			normalize(MODEL_MATRIX[1].xyz),
			normalize(MODEL_MATRIX[2].xyz)
		));
		vec3 wind_ls = inv_rot * wind_ws;
		float w_norm = clamp(wind_spd / 12.0, 0.0, 1.65);

		float along_t = is_vertical_banner ? clamp(UV.y, 0.0, 1.0) : clamp(UV.x, 0.0, 1.0);
		float cross_t = is_vertical_banner ? (UV.x - 0.5) * 2.0 : (UV.y - 0.5) * 2.0;
		float flex = along_t * along_t;

		// Spatial traveling gust phase matching foliage, grass, and clouds!
		vec3 wdir_ws = (wind_spd > 0.05) ? (wind_ws / wind_spd) : vec3(1.0, 0.0, 0.0);
		float spatial_ph = dot(world_origin.xz, wdir_ws.xz) * 0.035;
		float phase = g_world_wind_travel.w * 2.35 + phase_seed * 6.2831853 - spatial_ph;

		// Traveling multi-harmonic silk cloth wave (snaps faster & tighter during strong gusts!)
		float k_wave = mix(5.2, 8.8, clamp(w_norm, 0.0, 1.0));
		float w1 = sin(along_t * k_wave - phase);
		float w2 = cos(along_t * (k_wave * 1.85) - phase * 1.48 + cross_t * 1.6);
		float ripple = w1 * 0.70 + w2 * 0.30;
		v_ripple = ripple * flex;

		if (is_vertical_banner) {
			vec3 w_horiz = vec3(wind_ls.x, 0.0, wind_ls.z);
			float wh_len = length(w_horiz);
			vec3 blow_dir = (wh_len > 0.05) ? (w_horiz / wh_len) : vec3(0.0, 0.0, 1.0);
			float billow_m = clamp(w_norm * 0.52, 0.0, 0.92) * flag_length_m * 0.34;
			float wave_amp = (0.04 + 0.14 * w_norm + 0.07 * gust_env) * flag_length_m * 0.25;
			VERTEX += blow_dir * (flex * billow_m + ripple * wave_amp * along_t);
			VERTEX.y += flex * billow_m * 0.28;
			VERTEX.x += sin(phase * 1.15 + UV.y * 4.5) * wave_amp * 0.32 * flex;
			vec3 n_pert = normalize(NORMAL + blow_dir * (cos(along_t * k_wave - phase) * 0.45 * flex));
			NORMAL = n_pert;
		} else {
			vec2 wind_xz = vec2(wind_ls.x, wind_ls.z);
			float wxz_len = length(wind_xz);
			vec2 w_dir2 = (wxz_len > 0.05) ? (wind_xz / wxz_len) : vec2(1.0, 0.0);
			vec2 w_perp2 = vec2(-w_dir2.y, w_dir2.x);

			float lift_t = smoothstep(0.4, 5.5, wind_spd);
			float reach = along_t * flag_length_m * mix(0.28, 1.0, lift_t);
			float droop_y = -pow(along_t, 1.35) * flag_length_m * mix(0.72, 0.06, lift_t);
			float wave_amp = (0.025 + 0.14 * clamp(w_norm, 0.0, 1.4) + 0.06 * gust_env) * flag_length_m * 0.18;
			float lat_disp = ripple * wave_amp * (0.25 + 0.75 * flex);
			float vert_flutter = cos(along_t * 6.5 - phase * 1.25) * wave_amp * 0.35 * flex;

			vec3 p_new = vec3(
				w_dir2.x * reach + w_perp2.x * lat_disp,
				VERTEX.y + droop_y + vert_flutter,
				w_dir2.y * reach + w_perp2.y * lat_disp
			);
			VERTEX = p_new;
			float slope = cos(along_t * k_wave - phase) * (0.55 * clamp(w_norm, 0.25, 1.2)) * flex;
			NORMAL = normalize(vec3(w_perp2.x - w_dir2.x * slope, 0.12, w_perp2.y - w_dir2.y * slope));
		}
	}
}

void fragment() {
	if (v_uv.x < -0.5) {
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}
		ALBEDO = trim_gold_color.rgb * 0.94;
		METALLIC = 0.80;
		ROUGHNESS = 0.24;
		SPECULAR = 0.92;
	} else {
		float along_t = is_vertical_banner ? v_uv.y : v_uv.x;
		float edge_d = is_vertical_banner ? abs(v_uv.x - 0.5) * 2.0 : abs(v_uv.y - 0.5) * 2.0;

		if (swallowtail_cut > 0.01) {
			float notch_start = 1.0 - swallowtail_cut;
			float notch_mask = (along_t - notch_start) / max(0.001, swallowtail_cut);
			if (notch_mask > 0.0 && edge_d < notch_mask * 0.92) {
				discard;
			}
		}

		vec3 col = primary_color.rgb;
		float gold_border = smoothstep(0.80, 0.87, edge_d) + smoothstep(0.92, 0.97, along_t) * 0.6;
		float center_stripe = 1.0 - smoothstep(0.11, 0.16, edge_d);
		float diamond = 1.0 - smoothstep(0.18, 0.23, abs(along_t - 0.34) * 1.4 + edge_d * 0.65);

		col = mix(col, accent_stripe_color.rgb, center_stripe * 0.35);
		col = mix(col, trim_gold_color.rgb, clamp(gold_border + diamond * 0.92, 0.0, 1.0));

		float weave = 0.95 + 0.05 * sin(v_uv.x * 160.0) * cos(v_uv.y * 160.0);
		col *= weave * (0.94 + 0.12 * v_ripple);

		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}

		ALBEDO = col;
		ROUGHNESS = mix(0.62, 0.32, clamp(gold_border + diamond, 0.0, 1.0));
		METALLIC = clamp((gold_border + diamond) * 0.55, 0.0, 0.55);
		SPECULAR = 0.45;
		BACKLIGHT = col * vec3(0.65, 0.52, 0.40);
	}
}
