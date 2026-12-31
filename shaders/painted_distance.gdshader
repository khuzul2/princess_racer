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

const float HARDNESS = 8000.0;
const float DETAIL = 0.20; // share of the fine detail that stays in the largest dabs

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

void fragment() {
	float raw = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 here = textureLod(screen_tex, SCREEN_UV, 0.0);
	if (raw <= 0.0 || here.a < 0.95) {
		discard; // the sky, edges against it, and the holes behind plants with soft edges, which are drawn later
	}
	vec2 lens = vec2(INV_PROJECTION_MATRIX[2][3], INV_PROJECTION_MATRIX[3][3]);
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float dist = 1.0 / max(lens.x * raw + lens.y, 1e-6); // metres
	float amount = smoothstep(blur_from, blur_from + blur_over, dist);
	float beyond = smoothstep(blur_from + blur_over, 2.4 * (blur_from + blur_over), dist); // mountains a little bolder
	float radius = dab * amount * (1.0 + 0.35 * beyond) * VIEWPORT_SIZE.y / 900.0;
	if (radius < 0.75) {
		discard;
	}
	// what is more than a quarter nearer than this stands in front and keeps its own paint
	float in_front = (1.0 / max(dist * 0.72 - 1.0, 0.01) - lens.y) / lens.x;
	for (int i = 0; i < 4; i++) {
		vec2 side = i < 2 ? vec2(float(i) * 2.0 - 1.0, 0.0) : vec2(0.0, float(i) * 2.0 - 5.0);
		if (textureLod(depth_tex, SCREEN_UV + side * px, 0.0).r > in_front) {
			discard; // its soft edge stays as it is
		}
	}

	// the direction in which the picture changes least
	float soft = log2(max(radius * 0.36, 1.0));
	vec2 e = px * max(radius * 0.36, 1.0);
	vec3 gx = to_paint(textureLod(screen_tex, SCREEN_UV + vec2(e.x, 0.0), soft).rgb) - to_paint(textureLod(screen_tex, SCREEN_UV - vec2(e.x, 0.0), soft).rgb);
	vec3 gy = to_paint(textureLod(screen_tex, SCREEN_UV + vec2(0.0, e.y), soft).rgb) - to_paint(textureLod(screen_tex, SCREEN_UV - vec2(0.0, e.y), soft).rgb);
	vec3 t = vec3(dot(gx, gx), dot(gx, gy), dot(gy, gy));
	float root = sqrt((t.x - t.z) * (t.x - t.z) + 4.0 * t.y * t.y);
	float most = 0.5 * (t.x + t.z + root);
	vec2 along = t.x >= t.z ? vec2(-t.y, most - t.z) : vec2(most - t.x, -t.y);
	along = dot(along, along) > 1e-14 ? normalize(along) : vec2(1.0, 0.0);
	float narrow = 1.0 + 0.8 * root / max(t.x + t.z, 1e-6);

	// eight wedges around the pixel; the calmest one gives the colour
	int n = radius <= 2.0 ? 2 : 3;
	vec2 step_a = along * px * radius * narrow / float(n);
	vec2 step_b = vec2(-along.y, along.x) * px * radius / narrow / float(n);
	float lod = max(log2(radius / float(n)) - 0.8, 0.0);
	float zeta = 2.0 / float(n + 1);
	const float SIN = 0.548; // sin(0.58)
	float eta = (zeta + 0.836) / (SIN * SIN);
	vec4 sum[8];
	float square[8];
	for (int k = 0; k < 8; k++) {
		sum[k] = vec4(0.0);
		square[k] = 0.0;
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
			if (s.a < 0.95 || textureLod(depth_tex, at, 0.0).r > in_front) {
				continue; // only solid things have alpha 1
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
			float bright = dot(c, c);
			for (int k = 0; k < 8; k++) {
				float wk = w[k] * near;
				sum[k] += vec4(c * wk, wk);
				square[k] += bright * wk;
			}
		}
	}
	vec4 mixed = vec4(0.0);
	for (int k = 0; k < 8; k++) {
		if (sum[k].w > 1e-6) {
			vec3 mean = sum[k].rgb / sum[k].w;
			float restless = HARDNESS * max(square[k] / sum[k].w - dot(mean, mean), 0.0);
			restless *= restless;
			float w = 1.0 / (1.0 + restless * restless);
			mixed += vec4(mean * w, w);
		}
	}
	vec3 own = to_paint(here.rgb);
	vec3 paint = mixed.w > 1e-24 ? mixed.rgb / mixed.w : own;
	ALBEDO = from_paint(mix(paint, own, mix(0.45, DETAIL, amount)));
	ALPHA = clamp((radius - 0.75) / 0.75, 0.0, 1.0);
}
