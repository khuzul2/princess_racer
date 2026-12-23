shader_type spatial;
render_mode blend_mix, depth_draw_opaque, diffuse_toon, specular_toon, fog_disabled;

uniform vec4 floor_tint : source_color = vec4(0.88, 0.83, 0.76, 1.0);
uniform vec4 accent_tint : source_color = vec4(0.76, 0.66, 0.54, 1.0);
uniform float tile_scale = 2.4;
uniform float roughness_val : hint_range(0.05, 1.0) = 0.56;
uniform float specular_val : hint_range(0.0, 1.0) = 0.36;
uniform float feather_inner_radius = 1.85;
uniform float feather_outer_radius = 3.55;
uniform vec2 floor_center_xz = vec2(0.0, -0.25);

// Pedestal contact-shadow circles: xy = world XZ center, z = pedestal radius (<= 0 disables)
uniform vec3 pedestal_0 = vec3(0.0, 0.55, 0.80);
uniform vec3 pedestal_1 = vec3(-1.24, -1.25, 0.96);
uniform vec3 pedestal_2 = vec3(1.28, -1.42, 1.02);

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float pedestal_ao(vec2 xz, vec3 ped) {
	if (ped.z <= 0.01) {
		return 1.0;
	}
	float d = length(xz - ped.xy);
	float t = smoothstep(ped.z * 0.72, ped.z + 0.52, d);
	return mix(0.56, 1.0, t);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float r = length(xz - floor_center_xz);
	float radial_alpha = 1.0 - smoothstep(feather_inner_radius, feather_outer_radius, r);
	if (radial_alpha <= 0.004) {
		discard;
	}

	// Rotated 45-deg diamond marble flagstone grid + soft stone grain
	vec2 rot_p = vec2(xz.x + xz.y, xz.x - xz.y) * 0.7071 * tile_scale;
	vec2 cell_id = floor(rot_p);
	vec2 cell_uv = fract(rot_p);
	float edge_dist = min(min(cell_uv.x, 1.0 - cell_uv.x), min(cell_uv.y, 1.0 - cell_uv.y));
	float grout = 1.0 - smoothstep(0.018, 0.048, edge_dist);

	float cell_var = (hash21(cell_id) - 0.5) * 0.075;
	float fine_grain = (sin(xz.x * 9.5 + xz.y * 7.2) * cos(xz.y * 8.1 - xz.x * 5.4)) * 0.02;

	// Subtle inlaid concentric courtyard ring motif
	float ring_band = 1.0 - smoothstep(0.02, 0.065, abs(r - 1.72));

	vec3 col = floor_tint.rgb * (1.0 + cell_var + fine_grain);
	col = mix(col, accent_tint.rgb * 0.88, grout * 0.55);
	col = mix(col, accent_tint.rgb * 1.12, ring_band * 0.35);

	float ao = pedestal_ao(xz, pedestal_0) * pedestal_ao(xz, pedestal_1) * pedestal_ao(xz, pedestal_2);
	col *= ao;

	ALBEDO = col;
	ROUGHNESS = clamp(roughness_val + grout * 0.18 - ring_band * 0.14, 0.12, 0.96);
	SPECULAR = specular_val * (1.0 - grout * 0.45);
	METALLIC = ring_band * 0.25;
	ALPHA = radial_alpha;
}
