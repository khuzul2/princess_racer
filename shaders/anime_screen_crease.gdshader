shader_type spatial;
render_mode cull_disabled, unshaded, depth_test_disabled, depth_draw_never, blend_mix;

#include "res://shaders/anime_style_layers.gdshaderinc"

// Forward+-Safe Screen-Space Iro-Trace Inner Crease Calligraphy Post-Pass
// Discards all non-edge pixels so transparent floor/beams/stencil-brows are NEVER overwritten!
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D normal_roughness_texture : hint_normal_roughness_texture, filter_linear;

uniform float line_opacity : hint_range(0.0, 1.0, 0.01) = 0.62;
uniform float depth_threshold : hint_range(0.005, 0.25, 0.002) = 0.040;
uniform float normal_threshold : hint_range(0.10, 1.50, 0.02) = 0.44;
uniform float max_subject_depth : hint_range(2.0, 45.0, 0.2) = 7.2;
uniform float min_world_y : hint_range(-50.0, 10.0, 0.005) = 0.035;
uniform float edge_thickness_px : hint_range(0.5, 2.5, 0.1) = 1.0;
uniform vec3 ink_tint : source_color = vec3(0.32, 0.22, 0.28);
uniform vec3 exclude_sphere_ws = vec3(0.0, -99.0, 0.0);
uniform float exclude_radius : hint_range(0.0, 1.0, 0.005) = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec3 reconstruct_view_pos(vec2 uv, float raw_d, mat4 inv_proj) {
	vec4 ndc = vec4(uv * 2.0 - 1.0, raw_d, 1.0);
	vec4 vp = inv_proj * ndc;
	return vp.xyz / max(abs(vp.w), 0.00001);
}

vec3 decode_view_normal(vec2 uv) {
	vec3 nr = textureLod(normal_roughness_texture, uv, 0.0).xyz;
	return normalize(nr * 2.0 - 1.0);
}

void fragment() {
	if (g_anime_outline_mode <= 0 || g_anime_outline_strength <= 0.001 || line_opacity <= 0.001) {
		discard;
	}

	float raw_d = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	// Reverse-Z in Godot 4 Forward+: far plane is near 0.0
	if (raw_d <= 0.00001) {
		discard;
	}

	vec3 view_pos = reconstruct_view_pos(SCREEN_UV, raw_d, INV_PROJECTION_MATRIX);
	float linear_z = -view_pos.z;
	// Hard-gate to foreground subject ONLY so RoyalStageBackdrop (>= 10.5m) gets 0.0% outlines
	if (linear_z >= max_subject_depth || linear_z <= 0.05) {
		discard;
	}

	// Exclude stage floor tiles cleanly using reconstructed world Y
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(view_pos, 1.0)).xyz;
	if (world_pos.y < min_world_y) {
		discard;
	}
	// Exclude Princess inner face features (lips/eyes already have crisp 4K painted calligraphy)
	if (exclude_radius > 0.001 && distance(world_pos, exclude_sphere_ws) < exclude_radius) {
		discard;
	}

	float eff_str = clamp(g_anime_outline_strength, 0.0, 1.6);
	float mode_thick = (g_anime_outline_mode == 3) ? 1.48 : ((g_anime_outline_mode == 2) ? 1.12 : 1.0);
	vec2 px = (1.0 / vec2(textureSize(depth_texture, 0))) * edge_thickness_px * mode_thick * mix(0.72, 1.28, clamp(eff_str / 1.5, 0.0, 1.0));
	vec2 uv_l = clamp(SCREEN_UV + vec2(-px.x, 0.0), vec2(0.001), vec2(0.999));
	vec2 uv_r = clamp(SCREEN_UV + vec2(px.x, 0.0), vec2(0.001), vec2(0.999));
	vec2 uv_u = clamp(SCREEN_UV + vec2(0.0, -px.y), vec2(0.001), vec2(0.999));
	vec2 uv_d = clamp(SCREEN_UV + vec2(0.0, px.y), vec2(0.001), vec2(0.999));

	float z_l = -reconstruct_view_pos(uv_l, textureLod(depth_texture, uv_l, 0.0).r, INV_PROJECTION_MATRIX).z;
	float z_r = -reconstruct_view_pos(uv_r, textureLod(depth_texture, uv_r, 0.0).r, INV_PROJECTION_MATRIX).z;
	float z_u = -reconstruct_view_pos(uv_u, textureLod(depth_texture, uv_u, 0.0).r, INV_PROJECTION_MATRIX).z;
	float z_d = -reconstruct_view_pos(uv_d, textureLod(depth_texture, uv_d, 0.0).r, INV_PROJECTION_MATRIX).z;

	float z_scale = max(linear_z, 0.8);
	float depth_diff = max(
		max(abs(linear_z - z_l), abs(linear_z - z_r)),
		max(abs(linear_z - z_u), abs(linear_z - z_d))
	) / z_scale;
	float eff_depth_th = (g_anime_outline_mode == 3) ? (depth_threshold * 0.62) : depth_threshold;
	float depth_edge = smoothstep(eff_depth_th * 0.65, eff_depth_th * 1.45, depth_diff);

	vec3 n_c = decode_view_normal(SCREEN_UV);
	vec3 n_l = decode_view_normal(uv_l);
	vec3 n_r = decode_view_normal(uv_r);
	vec3 n_u = decode_view_normal(uv_u);
	vec3 n_d = decode_view_normal(uv_d);
	float norm_diff = max(
		max(length(n_c - n_l), length(n_c - n_r)),
		max(length(n_c - n_u), length(n_c - n_d))
	);
	// Exclude flat upward-facing ground/road/terrace surfaces at any elevation so road verges never draw 1px depth lines!
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(n_c, 0.0)).xyz);
	if (world_n.y > 0.82 && norm_diff < 0.38) {
		discard;
	}
	// Suppress normal crease noise on grazing silhouette edges where depth_edge handles it
	float grazing = clamp(abs(n_c.z), 0.0, 1.0);
	float eff_norm_th = (g_anime_outline_mode == 3) ? (normal_threshold * 0.66) : ((g_anime_outline_mode == 2) ? (normal_threshold * 0.88) : normal_threshold);
	float norm_edge = smoothstep(eff_norm_th * 0.72, eff_norm_th * 1.35, norm_diff) * smoothstep(0.18, 0.45, grazing);

	float edge_strength = clamp(max(depth_edge, norm_edge * ((g_anime_outline_mode == 3) ? 1.0 : 0.85)), 0.0, 1.0);
	if (edge_strength <= 0.04) {
		discard;
	}

	vec3 base_c = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
	vec3 crease_rgb = base_c * ink_tint;
	float mode_op_mult = 1.0;
	if (g_anime_outline_mode == 2) {
		crease_rgb = mix(base_c * 0.20, vec3(0.068, 0.044, 0.058), 0.76);
		mode_op_mult = 1.22;
	} else if (g_anime_outline_mode == 3) {
		crease_rgb = mix(base_c * 0.12, vec3(0.025, 0.015, 0.030), 0.88);
		mode_op_mult = 1.48;
	}
	ALBEDO = crease_rgb;
	ALPHA = clamp(edge_strength * line_opacity * eff_str * mode_op_mult, 0.0, 0.96);
}
