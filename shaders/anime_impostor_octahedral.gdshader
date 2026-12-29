shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

// Multi-Angle Upper-Hemisphere Octahedral Stylized Forest Impostor Shader
// 2 triangles per tree/shrub (4,416x geometry reduction vs 8,832-tri oak .glb!)
// Features:
//   - Exact Hemi-Octahedron 3-cell barycentric view blending (zero billboard snapping in flight or ground orbit!)
//   - Full Godot 4.7 Forward+ Burley PBR + Schlick-GGX + Sky IBL + VolumetricFog + live DirectionalLight3D relighting
//   - 1:1 Botanical SSS BACKLIGHT, gentle crown emission, synchronized cloud-shadow swell & aerial_mist_amount
//   - Opaque alpha_scissor + smooth dithered cross-fade matching LOD0 handoff (100% 4x MSAA & Early-Z safe!)

uniform sampler2D impostor_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D impostor_normal_tex : filter_linear_mipmap_anisotropic, repeat_disable;

uniform float grid_n = 8.0;
uniform vec3 impostor_center_ls = vec3(0.0, 2.5, 0.0);
uniform float impostor_radius = 3.2;
uniform float alpha_scissor_threshold : hint_range(0.15, 0.85, 0.02) = 0.44;
uniform bool is_sakura_species = false;

// Live Dynamic Lighting & Atmospheric Perspective (synced with RoyalProvingGrounds.apply_lighting_preset)
uniform vec4 aerial_mist_color : source_color = vec4(0.80, 0.89, 0.98, 1.0);
uniform float aerial_mist_amount : hint_range(0.0, 0.75, 0.01) = 0.0;
uniform float fade_in_near_m : hint_range(20.0, 250.0, 1.0) = 112.0;
uniform float fade_in_far_m : hint_range(30.0, 280.0, 1.0) = 134.0;
uniform bool always_visible_mode = false;

global uniform vec4 g_world_wind_vec;
global uniform vec4 g_world_wind_travel;
global uniform vec4 g_world_wind_gust;

varying vec3 v_world_pos;
varying mat3 v_obj_to_world;
varying vec2 v_cell0;
varying vec2 v_cell1;
varying vec2 v_cell2;
varying vec3 v_weights;
varying float v_cam_dist;
varying float v_local_v;

vec2 dir_to_hemi_oct(vec3 dir) {
	vec3 d = normalize(vec3(dir.x, max(dir.y, 0.0005), dir.z));
	vec2 p = d.xz / (abs(d.x) + abs(d.y) + abs(d.z));
	vec2 uv = vec2(p.x + p.y, p.x - p.y) * 0.5 + vec2(0.5);
	return clamp(uv, vec2(0.0), vec2(1.0));
}

float bayer4(vec2 p) {
	ivec2 ip = ivec2(mod(floor(p), 4.0));
	int idx = ip.y * 4 + ip.x;
	const float m[16] = float[16](
		0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
		12.0/16.0, 4.0/16.0, 14.0/16.0,  6.0/16.0,
		3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
		15.0/16.0, 7.0/16.0, 13.0/16.0,  5.0/16.0
	);
	return m[idx];
}

void vertex() {
	// Extract exact instance scale and orthonormal object rotation basis from MODEL_MATRIX
	vec3 c0 = MODEL_MATRIX[0].xyz;
	vec3 c1 = MODEL_MATRIX[1].xyz;
	vec3 c2 = MODEL_MATRIX[2].xyz;
	float sx = max(0.001, length(c0));
	float sy = max(0.001, length(c1));
	float sz = max(0.001, length(c2));
	vec3 rx = c0 / sx;
	vec3 ry = c1 / sy;
	vec3 rz = c2 / sz;
	mat3 rot_o2w = mat3(rx, ry, rz);
	v_obj_to_world = rot_o2w;

	// Tree bounding-sphere center in world space (exact match to baked orthographic camera target!)
	vec3 center_ws = (MODEL_MATRIX * vec4(impostor_center_ls, 1.0)).xyz;
	vec3 to_cam_ws = CAMERA_POSITION_WORLD - center_ws;
	v_cam_dist = length(to_cam_ws);
	vec3 view_dir_ws = (v_cam_dist > 0.001) ? (to_cam_ws / v_cam_dist) : vec3(0.0, 0.0, 1.0);

	// Transform view vector into tree-local object space for exact octahedral lookup!
	vec3 view_dir_ls = transpose(rot_o2w) * view_dir_ws;
	vec2 oct_uv = dir_to_hemi_oct(view_dir_ls);

	// Compute enclosing triangle & exact 3-tap barycentric weights on the (grid_n - 1) cell grid
	float max_cell = grid_n - 1.0;
	vec2 grid_pos = oct_uv * max_cell;
	vec2 f_cell = floor(min(grid_pos, vec2(max_cell - 0.0001)));
	vec2 frac = grid_pos - f_cell;

	v_cell0 = f_cell;
	if (frac.x >= frac.y) {
		v_cell1 = f_cell + vec2(1.0, 0.0);
		v_cell2 = f_cell + vec2(1.0, 1.0);
		v_weights = vec3(1.0 - frac.x, frac.x - frac.y, frac.y);
	} else {
		v_cell1 = f_cell + vec2(0.0, 1.0);
		v_cell2 = f_cell + vec2(1.0, 1.0);
		v_weights = vec3(1.0 - frac.y, frac.y - frac.x, frac.x);
	}

	// Build exact spherical billboard axes matching baker's look_at(center, up)
	vec3 up_ref = (abs(dot(view_dir_ws, ry)) > 0.996) ? -rz : ry;
	vec3 b_right = normalize(cross(up_ref, view_dir_ws));
	vec3 b_up = normalize(cross(view_dir_ws, b_right));

	// Scale quad by exact bounding-sphere radius * instance scale + subtle upper-crown world wind sway matching near .glb trees!
	float sc_horiz = (sx + sz) * 0.5;
	vec3 world_p = center_ws
		+ b_right * (VERTEX.x * impostor_radius * sc_horiz)
		+ b_up * (VERTEX.y * impostor_radius * sy);
	float crown_t = clamp(1.0 - UV.y, 0.0, 1.0);
	if (g_world_wind_gust.w > 0.5 && crown_t > 0.15) {
		float w_xz_i = length(g_world_wind_vec.xz);
		if (w_xz_i > 0.05) {
			vec2 w_dir_i = g_world_wind_vec.xz / w_xz_i;
			float w_ph_i = dot(center_ws.xz, w_dir_i) * 0.08 - g_world_wind_travel.w * 1.15;
			float sway_m = (0.045 + 0.032 * min(w_xz_i, 18.0)) * (0.45 + 0.55 * sin(w_ph_i)) * crown_t * crown_t * sc_horiz;
			world_p.xz += w_dir_i * sway_m;
		}
	}

	v_world_pos = world_p;
	v_local_v = clamp(1.0 - UV.y, 0.0, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(world_p, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(view_dir_ws, 0.0)).xyz);
}

void fragment() {
	// Complementary Bayer dither cross-fade in [fade_in_near_m .. fade_in_far_m] interlocking 1:1 with full .glb LOD0!
	if (!always_visible_mode) {
		float lod_t = smoothstep(fade_in_near_m, fade_in_far_m, v_cam_dist);
		if (lod_t <= 0.001 || (lod_t < 0.999 && lod_t < (1.0 - bayer4(FRAGCOORD.xy)))) {
			discard;
		}
	}

	float inv_g = 1.0 / grid_n;
	vec2 inner_uv = clamp(UV, vec2(0.004), vec2(0.996));
	vec2 uv0 = (v_cell0 + inner_uv) * inv_g;
	vec2 uv1 = (v_cell1 + inner_uv) * inv_g;
	vec2 uv2 = (v_cell2 + inner_uv) * inv_g;

	// 3-Tap Barycentric Octahedral Blend (smooth continuous parallax while flying or orbiting!)
	vec4 a0 = texture(impostor_albedo_tex, uv0);
	vec4 a1 = texture(impostor_albedo_tex, uv1);
	vec4 a2 = texture(impostor_albedo_tex, uv2);

	float alpha_blend = a0.a * v_weights.x + a1.a * v_weights.y + a2.a * v_weights.z;
	if (alpha_blend < alpha_scissor_threshold) {
		discard;
	}

	// Alpha-weighted RGB & Normal blending prevents empty neighbor pixels from darkening leaf silhouettes
	float w0 = v_weights.x * a0.a + 0.0001;
	float w1 = v_weights.y * a1.a + 0.0001;
	float w2 = v_weights.z * a2.a + 0.0001;
	float w_sum = w0 + w1 + w2;

	vec3 rgb = (a0.rgb * w0 + a1.rgb * w1 + a2.rgb * w2) / w_sum;

	vec3 n0 = texture(impostor_normal_tex, uv0).rgb;
	vec3 n1 = texture(impostor_normal_tex, uv1).rgb;
	vec3 n2 = texture(impostor_normal_tex, uv2).rgb;
	vec3 n_enc = (n0 * w0 + n1 * w1 + n2 * w2) / w_sum;
	vec3 obj_nrm = normalize(n_enc * 2.0 - vec3(1.0));
	vec3 world_nrm = normalize(v_obj_to_world * obj_nrm);
	vec3 view_nrm = normalize((VIEW_MATRIX * vec4(world_nrm, 0.0)).xyz);

	// Synchronized Ghibli scrolling cloud-shadow swell across distant valley slopes
	float cloud_w = 0.5 + 0.5 * sin(v_world_pos.x * 0.032 + v_world_pos.z * 0.026 + TIME * 0.22)
		* cos(v_world_pos.x * 0.019 - v_world_pos.z * 0.031 - TIME * 0.16);
	rgb *= mix(vec3(0.88, 0.92, 1.00), vec3(1.08, 1.06, 0.97), smoothstep(0.24, 0.76, cloud_w));

	// 1:1 Botanical Subsurface Backlight & Soft Canopy Bounce matching stylized_pbr_environment.gdshader!
	bool is_pink = is_sakura_species && (rgb.r > rgb.g * 1.04);
	bool is_foliage = is_pink || (rgb.g > rgb.r + 0.025 && rgb.g > rgb.b + 0.03);
	if (is_foliage) {
		vec3 sss_tint = is_pink ? vec3(1.0, 0.74, 0.84) : vec3(0.46, 0.68, 0.28);
		BACKLIGHT = rgb * sss_tint * (is_pink ? 0.58 : 0.30);
		EMISSION = rgb * (is_pink ? 0.14 : 0.05);
	}

	// Aerial Perspective Horizon Mist Integration
	if (aerial_mist_amount > 0.005) {
		rgb = mix(rgb, aerial_mist_color.rgb, clamp(aerial_mist_amount, 0.0, 0.75));
	}

	ALBEDO = rgb;
	NORMAL = view_nrm;
	ROUGHNESS = is_foliage ? 0.72 : 0.80;
	SPECULAR = is_foliage ? 0.28 : 0.38;
	METALLIC = 0.0;
	AO = mix(0.68, 1.0, v_local_v);
	AO_LIGHT_AFFECT = 0.48;
}
