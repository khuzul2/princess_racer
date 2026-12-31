shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_disabled, diffuse_lambert_wrap;

// Drawn dust clouds and stars that always face the camera (combat_sprites_3d.gd).
// INSTANCE_CUSTOM: x = age from 0 to 1, y = random seed, z = roll in radians, w = kind (0 dust, 1 star, 2 sparkle)
// COLOR = tint, its alpha is the strength

varying flat vec4 v_data;
varying flat vec4 v_tint;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y);
}

// Distance to a star with five rounded points
float star_distance(vec2 p, float r, float inner) {
	float a = atan(p.x, p.y);
	float seg = TAU / 5.0;
	a = abs(mod(a + seg * 0.5, seg) - seg * 0.5);
	vec2 q = length(p) * vec2(cos(a), sin(a));
	vec2 tip = vec2(r, 0.0);
	vec2 dent = r * inner * vec2(cos(seg * 0.5), sin(seg * 0.5));
	vec2 e = dent - tip;
	vec2 w = q - tip;
	vec2 b = w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0);
	float side = e.x * w.y - e.y * w.x;
	return length(b) * (side < 0.0 ? 1.0 : -1.0);
}

void vertex() {
	v_data = INSTANCE_CUSTOM;
	v_tint = COLOR;
	float size = length(MODEL_MATRIX[0].xyz);
	float c = cos(INSTANCE_CUSTOM.z);
	float s = sin(INSTANCE_CUSTOM.z);
	VERTEX.xy = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float age = v_data.x;
	float seed = v_data.y;
	// Lit like the ground on which the cloud lies
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	// Nothing hangs right in front of the camera.
	float near = smoothstep(1.4, 3.8, -VERTEX.z);
	if (v_data.w < 0.5) {
		float cloud = 1.0 - length(p) / 0.52;
		for (int i = 0; i < 6; i++) {
			float h = hash11(float(i) * 7.3 + seed * 51.0);
			float a = (float(i) + h * 0.8) / 6.0 * TAU;
			vec2 c = vec2(cos(a), sin(a) * 0.82) * mix(0.36, 0.52, h);
			cloud = max(cloud, 1.0 - length(p - c) / mix(0.26, 0.40, fract(h * 7.7)));
		}
		float n = value_noise(p * 3.2 + seed * 17.0) * 0.65 + value_noise(p * 8.0 - seed * 9.0) * 0.35;
		// It is eaten away from its middle, as in a drawn film.
		float gone = smoothstep(0.30, 1.0, age);
		float body = smoothstep(0.02, 0.12, cloud - gone * (0.35 + n * 0.95));
		float light = smoothstep(-0.10, 0.02, p.y * cos(v_data.z) - p.x * sin(v_data.z) + (n - 0.5) * 0.7 + cloud * 0.25);
		vec3 col = v_tint.rgb * mix(vec3(0.62, 0.50, 0.55), vec3(1.0), light);
		ALBEDO = col * 0.70;
		EMISSION = col * 0.34;
		ALPHA = body * v_tint.a * near;
	} else if (v_data.w < 1.5) {
		float d = star_distance(p, 0.92, 0.50);
		float fill = 1.0 - smoothstep(-0.02, 0.02, d);
		float inside = 1.0 - smoothstep(-0.15, -0.10, d);
		float glint = 1.0 - smoothstep(0.11, 0.16, length(p - vec2(-0.16, 0.20)));
		ALBEDO = vec3(0.0);
		EMISSION = mix(v_tint.rgb * vec3(0.52, 0.26, 0.22), mix(v_tint.rgb, vec3(1.0, 0.97, 0.86), glint), inside) * mix(1.0, 2.1, inside);
		ALPHA = fill * v_tint.a * near;
	} else {
		// Four thin rays that twinkle
		vec2 q = abs(p);
		float ray = max(0.0, 1.0 - q.x) * max(0.0, 1.0 - q.y);
		vec2 width = max(0.10 * (1.0 - q.yx), vec2(0.001));
		float cross_light = 1.0 - min(smoothstep(0.0, width.x, q.x), smoothstep(0.0, width.y, q.y));
		float twinkle = 0.55 + 0.45 * sin(age * 26.0 + seed * 40.0);
		float a = clamp(cross_light * ray + 1.0 - smoothstep(0.0, 0.24, length(p)), 0.0, 1.0) * twinkle * (1.0 - age * age);
		ALBEDO = vec3(0.0);
		EMISSION = mix(vec3(1.0), v_tint.rgb, smoothstep(0.0, 0.35, length(p))) * 2.2;
		ALPHA = a * v_tint.a * near;
	}
}
