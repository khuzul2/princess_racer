shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;

// Lays distant things down again in dabs of paint, as a painter does with a background. The dabs grow with the same
// curve as the lens blur: none on what is near, the largest at the end of the blur. (Anisotropic Kuwahara filter.)
// It is drawn right after the solid world and the sky, so sparks, trails and signs stay as sharp as they are. The sky is
// a painting already and stays as it is.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float blur_from = 24.0; // the lens blur starts here (m)
uniform float blur_over = 165.0; // and grows over this distance (m)
uniform float dab = 8.0; // radius of the largest dabs, in pixels of a picture that is 900 pixels high
uniform float detail = 0.20; // share of the fine detail that stays in the largest dabs

const float HARDNESS = 8000.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
	if (distance(NODE_POSITION_WORLD, CAMERA_POSITION_WORLD) > 1.5) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0); // other cameras than its own see nothing of it
	}
}

// Paint mixes by how bright it looks, not by the amount of light.
vec3 to_paint(vec3 light) {
	return (log2(max(light, vec3(0.0)) + 0.002) + 9.0) / 15.0;
}

vec3 from_paint(vec3 paint) {
	return max(exp2(paint * 15.0 - 9.0) - 0.002, vec3(0.0));
}

float metres(vec2 uv, vec2 lens) {
	return 1.0 / max(lens.x * textureLod(depth_tex, uv, 0.0).r + lens.y, 1e-6);
}

void fragment() {
	vec2 lens = vec2(INV_PROJECTION_MATRIX[2][3], INV_PROJECTION_MATRIX[3][3]);
	vec2 px = 1.0 / VIEWPORT_SIZE;
	if (textureLod(depth_tex, SCREEN_UV, 0.0).r <= 0.0) {
		discard; // the sky
	}
	float dist = metres(SCREEN_UV, lens);
	float amount = smoothstep(blur_from, blur_from + blur_over, dist);
	float beyond = smoothstep(blur_from + blur_over, 2.4 * (blur_from + blur_over), dist); // mountains a little bolder
	float radius = dab * amount * (1.0 + 0.35 * beyond) * VIEWPORT_SIZE.y / 900.0;
	if (radius < 0.75) {
		discard;
	}
	float before = dist * 0.72 - 1.0; // what is nearer than this stands in front and keeps its own paint
	for (int i = 0; i < 4; i++) {
		vec2 side = i < 2 ? vec2(float(i) * 2.0 - 1.0, 0.0) : vec2(0.0, float(i) * 2.0 - 5.0);
		if (metres(SCREEN_UV + side * px, lens) < before) {
			discard; // its soft edge stays as it is
		}
	}

	// the direction in which the picture changes least
	float soft = log2(max(radius * 0.36, 1.0));
	vec2 e = px * max(radius * 0.30, 1.0);
	vec3 t = vec3(0.0);
	vec3 g[9];
	for (int i = 0; i < 9; i++) {
		g[i] = to_paint(textureLod(screen_tex, SCREEN_UV + vec2(float(i % 3 - 1), float(i / 3 - 1)) * e, soft).rgb);
	}
	vec3 gx = g[2] + 2.0 * g[5] + g[8] - g[0] - 2.0 * g[3] - g[6];
	vec3 gy = g[6] + 2.0 * g[7] + g[8] - g[0] - 2.0 * g[1] - g[2];
	t = vec3(dot(gx, gx), dot(gx, gy), dot(gy, gy));
	float root = sqrt((t.x - t.z) * (t.x - t.z) + 4.0 * t.y * t.y);
	vec2 along = vec2(0.5 * (t.x + t.z + root) - t.x, -t.y);
	along = dot(along, along) > 1e-14 ? normalize(along) : vec2(1.0, 0.0);
	float narrow = 1.0 + 0.8 * root / max(t.x + t.z, 1e-6);

	// eight wedges around the pixel; the calmest one gives the colour
	int n = int(clamp(ceil(radius), 2.0, 4.0));
	vec2 step_a = along * px * radius * narrow / float(n);
	vec2 step_b = vec2(-along.y, along.x) * px * radius / narrow / float(n);
	float lod = max(log2(radius / float(n)) - 0.8, 0.0);
	float zeta = 2.0 / float(n + 1);
	const float SIN = 0.548; // sin(0.58)
	float eta = (zeta + 0.836) / (SIN * SIN);
	vec4 sum[8];
	vec3 square[8];
	for (int k = 0; k < 8; k++) {
		sum[k] = vec4(0.0);
		square[k] = vec3(0.0);
	}
	for (int y = -n; y <= n; y++) {
		for (int x = -n; x <= n; x++) {
			vec2 v = vec2(float(x), float(y)) / float(n);
			float vv = dot(v, v);
			if (vv > 1.05) {
				continue;
			}
			vec2 at = SCREEN_UV + step_a * float(x) + step_b * float(y);
			vec4 s = textureLod(screen_tex, at, lod);
			if (s.a < 0.95 || metres(at, lens) < before) {
				continue; // only solid things have alpha 1: not the sky, nor the holes behind plants with soft edges, which come later
			}
			vec3 c = to_paint(s.rgb);
			float w[8];
			w[0] = max(0.0, v.y + zeta - eta * v.x * v.x);
			w[2] = max(0.0, -v.x + zeta - eta * v.y * v.y);
			w[4] = max(0.0, -v.y + zeta - eta * v.x * v.x);
			w[6] = max(0.0, v.x + zeta - eta * v.y * v.y);
			vec2 r = 0.70710678 * vec2(v.x - v.y, v.x + v.y);
			w[1] = max(0.0, r.y + zeta - eta * r.x * r.x);
			w[3] = max(0.0, -r.x + zeta - eta * r.y * r.y);
			w[5] = max(0.0, -r.y + zeta - eta * r.x * r.x);
			w[7] = max(0.0, r.x + zeta - eta * r.y * r.y);
			float all = 1e-6;
			for (int k = 0; k < 8; k++) {
				w[k] *= w[k];
				all += w[k];
			}
			float near = exp(-0.8 * vv) / all;
			for (int k = 0; k < 8; k++) {
				float wk = w[k] * near;
				sum[k] += vec4(c * wk, wk);
				square[k] += c * c * wk;
			}
		}
	}
	vec4 mixed = vec4(0.0);
	for (int k = 0; k < 8; k++) {
		if (sum[k].w > 1e-6) {
			vec3 mean = sum[k].rgb / sum[k].w;
			vec3 spread = abs(square[k] / sum[k].w - mean * mean);
			float w = 1.0 / (1.0 + pow(HARDNESS * (spread.r + spread.g + spread.b), 4.0));
			mixed += vec4(mean * w, w);
		}
	}
	vec3 own = to_paint(textureLod(screen_tex, SCREEN_UV, 0.0).rgb);
	vec3 paint = mixed.w > 1e-12 ? mixed.rgb / mixed.w : own;
	ALBEDO = from_paint(mix(paint, own, mix(0.45, detail, amount)));
	ALPHA = clamp((radius - 0.75) / 0.75, 0.0, 1.0);
}
