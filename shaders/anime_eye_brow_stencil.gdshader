shader_type spatial;
// Godot 4.6/4.7 Forward+ Rule: Stencil READ must run in the transparent pass.
render_mode blend_mix, depth_draw_never, depth_test_disabled, unshaded, cull_back;
stencil_mode read, compare_equal, 1;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform bool use_brow_mask = false;
uniform sampler2D brow_styles_tex : filter_linear, repeat_disable, hint_default_black;
uniform int brow_style : hint_range(0, 3, 1) = 0;
uniform vec4 brow_tint : source_color = vec4(0.32, 0.20, 0.16, 1.0);
uniform float overlay_alpha : hint_range(0.0, 1.0, 0.01) = 0.30;
uniform float brow_arch : hint_range(-1.0, 1.0, 0.01) = 0.0;
uniform float brow_tilt : hint_range(-1.0, 1.0, 0.01) = 0.0;
uniform float brow_thick : hint_range(-1.0, 1.0, 0.01) = 0.0;
uniform float brow_pos_y : hint_range(-1.0, 1.0, 0.01) = 0.0;
// Widened central forehead/brow UV island bounds (u_min, v_min, u_max, v_max) so warped brows never clip.
uniform vec4 brow_uv_bounds = vec4(0.24, 0.29, 0.76, 0.53);

void fragment() {
	if (use_brow_mask) {
		if (UV.x < brow_uv_bounds.x || UV.x > brow_uv_bounds.z || UV.y < brow_uv_bounds.y || UV.y > brow_uv_bounds.w) {
			discard;
		}
		float b_uc = (UV.x >= 0.5) ? 0.61236 : 0.39008;
		float b_vc = 0.41549;
		float u_b = clamp((abs(UV.x - 0.5) - abs(b_uc - 0.5)) / 0.07303, -1.35, 1.35);
		float arch_bell = exp(-pow((u_b - 0.15) / 0.58, 2.0)) - 0.30;
		float dv = brow_arch * 0.026 * arch_bell + brow_tilt * 0.024 * u_b + brow_pos_y * 0.022;
		float t_scale = pow(1.85, brow_thick);
		vec2 warped_brow_uv = clamp(vec2(UV.x, b_vc + (UV.y - (b_vc - dv)) / t_scale), vec2(0.001), vec2(0.999));
		vec4 bm = texture(brow_styles_tex, warped_brow_uv);
		float brow_raw = (brow_style == 0) ? bm.r : ((brow_style == 1) ? bm.g : ((brow_style == 2) ? bm.b : bm.a));
		float sdf_lo = mix(0.38, 0.10, clamp(brow_thick * 0.5 + 0.5, 0.0, 1.0));
		float brow_a = smoothstep(sdf_lo, sdf_lo + 0.22, brow_raw);
		if (brow_a <= 0.02) {
			discard;
		}
		ALBEDO = brow_tint.rgb;
		ALPHA = brow_a * overlay_alpha;
	} else {
		vec4 tex = texture(albedo_tex, UV);
		if (tex.a <= 0.02) {
			discard;
		}
		ALBEDO = tex.rgb * brow_tint.rgb;
		ALPHA = tex.a * overlay_alpha;
	}
}
