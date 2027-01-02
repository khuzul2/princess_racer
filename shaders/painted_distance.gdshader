shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;

// Lays distant things down again in dabs of paint, as a painter does with a background. The dabs grow with the distance
// as the blur of the lens does: none on what is near, the largest far away. (Anisotropic Kuwahara filter.)
// It is drawn right after the solid world and the sky, so sparks, trails and signs stay as sharp as they are. The sky is
// a painting already and stays as it is.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float from_m = 24.0; // the dabs begin at this distance
uniform float over_m = 165.0; // and are largest so much farther on
uniform float dab = 8.0; // radius of the largest dabs, in pixels of a picture that is 900 pixels high
uniform float bold = 0.0; // 0 as designed, 1 as bold as the slider goes

const float HARDNESS = 8000.0;
const float DETAIL = 0.20; // share of the fine detail that stays in the largest dabs
const float MIDDLE = 0.35; // how much the pixel itself, the outer ring and the wedge next to it count in a wedge
const float OUTER = 0.80;
const float BESIDE = 0.12;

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
	float amount = smoothstep(from_m, from_m + over_m, dist);
	amount = pow(amount, 1.0 - 0.65 * bold); // bold dabs are large nearer by
	float beyond = smoothstep(from_m + over_m, 2.4 * (from_m + over_m), dist); // mountains a little bolder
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

	// Sixteen places on two rings around the pixel. Eight wedges share them; the calmest wedge gives the colour.
	vec2 step_a = along * px * radius * narrow;
	vec2 step_b = vec2(-along.y, along.x) * px * radius / narrow;
	float lod = max(log2(radius) - 1.7, 0.0);
	vec2 place[16];
	vec4 paint_at[16];
	float bright_at[16];
	float all_solid = 1.0;
	for (int i = 0; i < 16; i++) {
		float turn = float(i) * PI / 8.0; // even places on the inner ring, odd ones between them on the outer ring
		float r = (i & 1) == 0 ? 0.48 : 0.92;
		place[i] = SCREEN_UV + step_a * (cos(turn) * r) + step_b * (sin(turn) * r);
		vec4 s = textureLod(screen_tex, place[i], lod);
		vec4 near = textureGather(depth_tex, place[i]); // four pixels at once, so that thin things do not slip through
		float solid = s.a < 0.95 || max(max(near.x, near.y), max(near.z, near.w)) > in_front ? 0.0 : 1.0; // only solid things have alpha 1
		vec3 c = to_paint(s.rgb);
		paint_at[i] = vec4(c, 1.0) * solid;
		bright_at[i] = dot(c, c) * solid;
		all_solid *= solid;
	}
	vec3 own = to_paint(here.rgb);
	vec3 middle = own;
	if (all_solid > 0.5) {
		middle = to_paint(textureLod(screen_tex, SCREEN_UV, lod).rgb);
	} else if (lod > 0.0) {
		// next to something in front the coarser picture holds some of its colour too
		for (int i = 0; i < 16; i++) {
			if (paint_at[i].a > 0.5) {
				vec3 c = to_paint(textureLod(screen_tex, place[i], 0.0).rgb);
				paint_at[i] = vec4(c, 1.0);
				bright_at[i] = dot(c, c);
			}
		}
	}
	vec4 mixed = vec4(0.0);
	for (int k = 0; k < 16; k += 2) {
		vec4 sum = vec4(middle, 1.0) * MIDDLE + paint_at[k] + (paint_at[(k + 1) & 15] + paint_at[(k + 15) & 15]) * OUTER
			+ (paint_at[(k + 2) & 15] + paint_at[(k + 14) & 15]) * BESIDE;
		if (sum.w < 1.0) {
			continue; // nearly all of this wedge lies on something in front
		}
		float square = dot(middle, middle) * MIDDLE + bright_at[k] + (bright_at[(k + 1) & 15] + bright_at[(k + 15) & 15]) * OUTER
			+ (bright_at[(k + 2) & 15] + bright_at[(k + 14) & 15]) * BESIDE;
		vec3 mean = sum.rgb / sum.w;
		float restless = HARDNESS * max(square / sum.w - dot(mean, mean), 0.0);
		restless *= restless;
		float w = 1.0 / (1.0 + restless * restless);
		mixed += vec4(mean * w, w);
	}
	vec3 paint = mixed.w > 1e-24 ? mixed.rgb / mixed.w : own;
	ALBEDO = from_paint(mix(paint, own, mix(0.45, DETAIL, amount) * (1.0 - 0.8 * bold)));
	ALPHA = clamp((radius - 0.75) / 0.75, 0.0, 1.0);
}
