shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_opaque, cull_disabled;

// Royal Stage Backdrop Shader — Supports:
//   backdrop_mode == 0 : Classic 2D Before (exact legacy uniform UV pan + 5-tap cross blur for honest F8 A/B comparison)
//   backdrop_mode == 1 : Option B1 — Depth-Stratified 2.5D Parallax + Depth-Driven Circular Bokeh DoF + Live Studio Sun Wash
//   backdrop_mode == 2 : Option B2 — Hybrid 2.5D Parallax + Bokeh + Live Sun Wash harmonized behind real sculpted 3D stage framing

uniform sampler2D bg_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : filter_linear_mipmap, repeat_disable;
uniform bool has_tex = false;
uniform bool has_depth = false;
uniform int backdrop_mode = 1;

uniform vec4 fallback_top : source_color = vec4(0.26, 0.46, 0.80, 1.0);
uniform vec4 fallback_hor : source_color = vec4(0.96, 0.82, 0.68, 1.0);

uniform vec2 uv_offset = vec2(0.0, 0.0);
uniform float uv_scale = 0.88;
uniform float macro_blur = 0.0;
uniform float brightness = 0.68;

// Option B1 / B2 Depth Parallax, Optical Circular Bokeh & Live Sun Atmospheric Wash
uniform vec2 parallax_vec = vec2(0.0, 0.0);
uniform float parallax_strength : hint_range(0.0, 0.08, 0.002) = 0.056;
uniform float bokeh_strength : hint_range(0.0, 1.2, 0.01) = 0.32;
uniform vec2 sun_screen_uv = vec2(0.68, 0.24);
uniform vec4 sun_wash_color : source_color = vec4(1.0, 0.94, 0.82, 1.0);
uniform vec4 shadow_tint_color : source_color = vec4(0.76, 0.60, 0.62, 1.0);
uniform float sun_wash_strength : hint_range(0.0, 0.6, 0.01) = 0.28;
uniform float sky_mist_boost : hint_range(0.0, 0.25, 0.005) = 0.0;
uniform float shimmer_time = 0.0;

// 16-tap golden-angle Vogel disk offsets (unit radius) for silky circular anime lens bokeh
const vec2 VOGEL_DISK[16] = vec2[16](
	vec2( 0.250,  0.000),
	vec2(-0.278,  0.254),
	vec2( 0.038, -0.458),
	vec2( 0.351,  0.402),
	vec2(-0.587, -0.072),
	vec2( 0.432, -0.491),
	vec2(-0.003,  0.707),
	vec2(-0.521, -0.546),
	vec2( 0.785,  0.145),
	vec2(-0.558,  0.605),
	vec2( 0.005, -0.866),
	vec2( 0.619,  0.663),
	vec2(-0.928, -0.172),
	vec2( 0.672, -0.715),
	vec2(-0.044,  0.980),
	vec2(-0.742, -0.670)
);

float calc_luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 base_uv = (UV - vec2(0.5)) * uv_scale + vec2(0.5);

	// Mode 0: Exact legacy flat 2D backdrop behavior for truthful live F8 Before/After comparison
	if (backdrop_mode <= 0) {
		vec2 uv = clamp(base_uv + uv_offset, vec2(0.002), vec2(0.998));
		vec3 col;
		if (has_tex) {
			if (macro_blur > 0.02) {
				float r = macro_blur * 0.0055;
				vec3 c0 = texture(bg_tex, uv).rgb * 0.36;
				vec3 c1 = texture(bg_tex, clamp(uv + vec2(r, 0.0), vec2(0.002), vec2(0.998))).rgb * 0.16;
				vec3 c2 = texture(bg_tex, clamp(uv - vec2(r, 0.0), vec2(0.002), vec2(0.998))).rgb * 0.16;
				vec3 c3 = texture(bg_tex, clamp(uv + vec2(0.0, r), vec2(0.002), vec2(0.998))).rgb * 0.16;
				vec3 c4 = texture(bg_tex, clamp(uv - vec2(0.0, r), vec2(0.002), vec2(0.998))).rgb * 0.16;
				col = c0 + c1 + c2 + c3 + c4;
			} else {
				col = texture(bg_tex, uv).rgb;
			}
		} else {
			float t = clamp(1.0 - uv.y, 0.0, 1.0);
			col = mix(fallback_hor.rgb, fallback_top.rgb, pow(t, 0.72));
		}
		ALBEDO = col * brightness;
	} else {
		// Modes 1 & 2 (Option B1 & Option B2):
		// 1. Two-step depth-refined 2.5D spatial parallax (zero border clamping, zero depth-cliff tearing)
		vec2 uv_clamped = clamp(base_uv, vec2(0.008), vec2(0.992));
		float d0 = has_depth ? texture(depth_tex, uv_clamped).r : clamp(base_uv.y * 0.85, 0.0, 1.0);
		vec2 shift0 = parallax_vec * ((d0 - 0.34) * parallax_strength);
		vec2 uv1 = clamp(base_uv + shift0, vec2(0.004), vec2(0.996));
		float d1 = has_depth ? texture(depth_tex, uv1).r : d0;
		float d_eff = mix(d0, max(d0, d1), 0.52);

		vec2 final_uv = clamp(
			base_uv + parallax_vec * ((d_eff - 0.32) * parallax_strength) + uv_offset * 0.28,
			vec2(0.004),
			vec2(0.996)
		);

		vec3 col;
		if (has_tex) {
			// 2. Depth-driven optical circular bokeh (Vogel-disk 16-tap Poisson spiral)
			// Far sky/castles/pagodas (d_eff near 0) melt into creamy circular bokeh; foreground pillars/balustrade stay crisp & grounded
			float far_factor = 1.0 - smoothstep(0.06, 0.84, d_eff);
			float mode2_lift = (backdrop_mode >= 2) ? 0.10 : 0.0;
			float coc = clamp((far_factor * 0.92 + 0.08) * bokeh_strength + far_factor * mode2_lift, 0.0, 1.15);

			if (coc > 0.03) {
				// Aspect-corrected circular bokeh radius (16:9 canvas -> X scaled by 9/16 so bokeh orbs are perfectly round)
				vec2 rad_uv = vec2(0.5625, 1.0) * (coc * 0.0115);
				float mip_bias = coc * 1.15;
				vec3 center_c = textureLod(bg_tex, final_uv, mip_bias * 0.45).rgb;
				float center_l = calc_luma(center_c);
				float w_center = 1.10 + smoothstep(0.62, 0.96, center_l) * 0.95 * coc;
				vec3 acc = center_c * w_center;
				float w_sum = w_center;

				for (int i = 0; i < 16; i++) {
					vec2 tap_uv = clamp(final_uv + VOGEL_DISK[i] * rad_uv, vec2(0.003), vec2(0.997));
					float d_tap = has_depth ? textureLod(depth_tex, tap_uv, 1.0).r : d_eff;
					// Prevent crisp foreground columns from smearing over far sky and vice versa
					float depth_compat = 1.0 - smoothstep(0.18, 0.56, abs(d_tap - d_eff));
					vec3 tap_c = textureLod(bg_tex, tap_uv, mip_bias).rgb;
					float tap_l = calc_luma(tap_c);
					// Highlight bokeh energy boost makes sunlit clouds, lanterns & water glints bloom into painterly anime bokeh orbs
					float hi_boost = 1.0 + smoothstep(0.58, 0.96, tap_l) * (1.75 * coc * far_factor);
					float w = mix(0.22, 1.0, depth_compat) * hi_boost;
					acc += tap_c * w;
					w_sum += w;
				}
				col = acc / max(w_sum, 0.0001);
			} else {
				col = texture(bg_tex, final_uv).rgb;
			}
		} else {
			float t = clamp(1.0 - final_uv.y, 0.0, 1.0);
			col = mix(fallback_hor.rgb, fallback_top.rgb, pow(t, 0.72));
		}

		// 3. Live Studio Sun Yaw / Pitch / Tint Directional Atmospheric Wash & Depth Grading
		float far_sky = 1.0 - smoothstep(0.04, 0.72, d_eff);
		float mid_far = 1.0 - smoothstep(0.28, 0.88, d_eff);
		vec2 sun_delta = (final_uv - sun_screen_uv) * vec2(1.778, 1.0);
		float sun_dist = length(sun_delta);

		// Soft broad directional sun-bloom + gentle diagonal sunlit god-ray veil responsive to Studio Sun Angle & Elevation
		float breath = 1.0 + sin(shimmer_time * 0.85 + final_uv.x * 3.2) * 0.04;
		float sun_halo = exp(-sun_dist * sun_dist * 2.15) * far_sky * breath;
		float sun_wide = exp(-sun_dist * 1.35) * mid_far * 0.42;
		vec3 warm_wash = sun_wash_color.rgb * (sun_halo * 0.62 + sun_wide * 0.34) * sun_wash_strength;

		// Subtle opposite-horizon shadow mood tinting (keeps palette harmonized when dragging Shadow Tint swatches in Studio!)
		float opp_side = clamp(sun_dist * 0.52, 0.0, 1.0) * far_sky;
		vec3 moody_col = mix(col, col * mix(vec3(1.0), shadow_tint_color.rgb * 1.18, 0.38), opp_side * 0.32);

		// Gentle aerial depth veil (stronger slightly in Mode 2 so 3D sculpted balustrade/urns separate crisply in foreground)
		float mist_amt = (0.04 + sky_mist_boost) * far_sky;
		moody_col = mix(moody_col, mix(fallback_hor.rgb, sun_wash_color.rgb, 0.45), mist_amt);

		// Soft additive-screen blend of live sun bloom so bright clouds never clip harshly under AgX
		vec3 lit = moody_col + warm_wash * (1.0 - moody_col * 0.55);

		// Crisp subtle micro-contrast on near foreground columns/terrace so figure-ground depth sings
		float near_ground = smoothstep(0.68, 0.96, d_eff);
		lit = mix(lit, lit * (0.97 + 0.06 * smoothstep(0.15, 0.85, calc_luma(lit))), near_ground * 0.45);

		ALBEDO = clamp(lit * brightness, vec3(0.0), vec3(1.45));
	}
}
