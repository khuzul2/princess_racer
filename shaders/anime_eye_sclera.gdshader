shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

// Spotless ivory anime sclera with crisp cool lavender-grey upper-eyelid cel cast shadow.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 sclera_color : source_color = vec4(0.99, 0.98, 0.98, 1.0);
uniform vec4 upper_shadow_color : source_color = vec4(0.78, 0.75, 0.84, 1.0);
uniform float shadow_band_height : hint_range(0.10, 0.65, 0.01) = 0.36;
uniform float shadow_softness : hint_range(0.02, 0.30, 0.01) = 0.06;

varying vec3 v_normal_ls;

void vertex() {
	v_normal_ls = normalize(NORMAL);
}

void fragment() {
	vec4 base_tex = texture(albedo_tex, UV);
	float top_uv = 1.0 - smoothstep(shadow_band_height - shadow_softness, shadow_band_height + shadow_softness, UV.y);
	float top_n = smoothstep(0.02, 0.24, v_normal_ls.y);
	float lid_shadow = clamp(max(top_uv, top_n * 0.78), 0.0, 1.0);

	ALBEDO = mix(sclera_color.rgb, upper_shadow_color.rgb, lid_shadow);
	ALPHA = base_tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
}
