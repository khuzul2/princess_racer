shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;

// Second style of the paint strokes on distant things: single strokes of a flat brush, laid over each other. In leaves they go
// upwards to the right, on slopes and walls they run down, and on meadows they lie level. Leaves are painted boldly, smooth
// things calmly. Every stroke belongs to a place in the world, so that it stays there when the camera moves.

#include "res://shaders/painted_distance_styles.gdshaderinc"

const float WIDTH = 0.95; // half the width of a stroke, in radii of a dab
const float LENGTH = 3.2; // of a stroke, in its widths
const float LEAST = 3.6; // half the width of the smallest strokes, in pixels of a picture that is 900 pixels high
const float LEAN = 0.8; // how far strokes lie apart from their common direction
const float VARIETY = 0.18; // how much the strokes differ in brightness, and in warmth
const float WARMTH = 0.015;
const float SIDES = 0.13; // how much lighter than its middle one long side of a stroke is, and how much darker the other
const float BRISTLES = 0.08; // how much the brush leaves lines
const float FOREIGN = 0.03; // a hue that differs more than this belongs to something else
const uvec3 PRIMES = uvec3(73856093u, 19349663u, 83492791u); // give every cell of a grid its own number

// Numbers that look random but are the same on every graphics card.
uint dice(uint v) {
	v ^= v >> 16u;
	v *= 0x21f0aaadu;
	v ^= v >> 15u;
	v *= 0xd35a2d97u;
	return v ^ (v >> 15u);
}

vec3 three(uint v) { // from one throw of the dice, each from 0 to 1
	return vec3(uvec3(v, v >> 10u, v >> 20u) & uvec3(1023u)) / 1023.0;
}

void fragment() {
	Place p = look_at(SCREEN_UV, VIEWPORT_SIZE, INV_PROJECTION_MATRIX);
	if (p.radius <= 0.0) {
		discard;
	}
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float unit = VIEWPORT_SIZE.y / 900.0;

	// The ground under the strokes: small dabs, each pixel with the calmest of the eight wedges around it
	float ring = max(p.radius, 1.0);
	vec2 way[8]; // to eight places around, in pixels
	float depth_at[8];
	float nearest = 0.0;
	for (int i = 0; i < 8; i++) {
		float turn = (float(i) + 0.5) * PI / 4.0;
		way[i] = vec2(cos(turn), sin(turn)) * ring;
		depth_at[i] = textureLod(depth_tex, SCREEN_UV + way[i] * px, 0.0).r;
		nearest = max(nearest, depth_at[i]);
	}
	float ring_lod = nearest > p.in_front ? 0.0 : max(log2(ring) - 1.0, 0.0); // next to something in front the coarser picture holds some of its colour
	vec4 paint_at[8];
	vec4 all = vec4(p.own, 1.0);
	float all_sq = dot(p.own, p.own);
	for (int i = 0; i < 8; i++) {
		vec4 s = textureLod(screen_tex, SCREEN_UV + way[i] * px, ring_lod);
		paint_at[i] = vec4(0.0);
		if (s.a > 0.98 && depth_at[i] <= p.in_front) { // only solid things have alpha 1
			paint_at[i] = vec4(to_paint(s.rgb), 1.0);
			all += paint_at[i];
			all_sq += dot(paint_at[i].rgb, paint_at[i].rgb);
		}
	}
	vec3 mean = all.rgb / all.w;
	float variety = sqrt(max(all_sq / all.w - dot(mean, mean), 0.0)); // how much the colours differ here
	vec4 calmest = vec4(p.own, 1.0) * 1e-6;
	for (int i = 0; i < 8; i++) {
		vec4 a = paint_at[i];
		vec4 b = paint_at[(i + 1) & 7];
		vec4 c = paint_at[(i + 2) & 7];
		float n = a.a + b.a + c.a;
		vec3 wedge = (p.own + a.rgb + b.rgb + c.rgb) / (1.0 + n);
		float square = (dot(p.own, p.own) + dot(a.rgb, a.rgb) + dot(b.rgb, b.rgb) + dot(c.rgb, c.rgb)) / (1.0 + n);
		float restless = max(square - dot(wedge, wedge), 0.0) * 8000.0;
		restless *= restless;
		calmest += vec4(wedge, 1.0) * (n / (1e-3 + restless * restless));
	}
	vec3 ground = calmest.rgb / calmest.w;

	// Leaves, or something smooth?
	float even = 0.0;
	for (int i = 0; i < 8; i++) {
		even += on_surface(p, way[i], depth_at[i]) / 8.0;
	}
	float leaves = leaves_by(even);
	leaves *= smoothstep(0.035, 0.06, max(max(ground.r, ground.g), ground.b) - min(min(ground.r, ground.g), ground.b)); // battlements are as bumpy as leaves, but grey

	// The direction of the strokes, mixed as vectors of twice the angle, for which up and down are the same
	vec2 tilt = 0.5 * p.slant * INV_PROJECTION_MATRIX[2][3] * VIEWPORT_SIZE / vec2(INV_PROJECTION_MATRIX[0][0], INV_PROJECTION_MATRIX[1][1]);
	vec3 face = normalize(vec3(tilt, (dot(tilt, p.eye.xy) - 1.0) / -p.eye.z)); // which way the surface looks, before the camera
	vec3 up = VIEW_MATRIX[1].xyz;
	float level = abs(dot(up, face)); // 0 walls, 1 meadows
	vec3 fall = up - face * dot(up, face);
	vec2 down = (fall.xy - p.eye.xy / p.eye.z * fall.z) * vec2(1.0, -1.0); // as it is seen in the picture
	vec2 twice = vec2(down.x * down.x - down.y * down.y, 2.0 * down.x * down.y) / max(dot(down, down), 1e-9);
	twice = mix(twice, vec2(1.0, 0.0), smoothstep(0.8, 0.95, level));
	twice = mix(twice, vec2(0.0, -1.0), leaves);
	float cosine = clamp(twice.x / max(length(twice), 1e-9), -1.0, 1.0);
	vec2 usual = vec2(sqrt(0.5 + 0.5 * cosine), sqrt(0.5 - 0.5 * cosine) * (twice.y < 0.0 ? -1.0 : 1.0));
	if (dot(usual, vec2(0.31, -0.95)) < 0.0) {
		usual = -usual; // they are drawn upwards, or to the right
	}

	// How freely they are painted, and how much their brightness may differ from the ground: less where fine things would drown
	float lying = smoothstep(0.15, 0.5, level);
	float free = mix(mix(0.1, 0.35, lying), 1.0, leaves);
	free *= mix(1.0, 0.6, smoothstep(180.0, 450.0, p.metres)); // haze softens all contrasts
	float keep = clamp(variety * 4.5, 0.03, 0.17) * (1.0 - 0.5 * smoothstep(0.07, 0.13, variety)) * mix(mix(0.35, 0.5, lying), 1.0, leaves);

	// Above the strength as designed the strokes differ less from each other, or the largest would look like stray slabs. Very
	// bold painting is done with more strokes of about the same size.
	float calmer = smoothstep(8.0, 12.0, dab) * (1.0 - 0.6 * bold);
	keep *= mix(1.0, 0.6, calmer);
	float width = max(p.radius * WIDTH * (1.0 - 0.7 * bold), LEAST * unit); // half the width of a stroke in pixels
	float reach = width * LENGTH; // half its length
	float reach_m = reach * p.metres / p.focal;
	float lod = max(log2(width) - 2.25, 0.0);

	// Two sets of strokes. The middles of a set lie in the cells of a grid in the world, one in each. The cells double in size
	// with the distance. There the strokes of this set shrink to nothing, and the other set is complete.
	vec3 world = (INV_VIEW_MATRIX * vec4(p.eye, 1.0)).xyz;
	vec4 sum = vec4(ground, 1.0);
	for (int set = 0; set < 2; set++) {
		float octave = log2(reach_m) + 1.0 + 0.5 * float(set);
		float grow = fract(octave);
		octave -= grow;
		float cell = exp2(octave);
		grow = smoothstep(0.0, 0.12, grow) * (1.0 - smoothstep(0.88, 1.0, grow)) * sqrt(cell / reach_m) * (set == 0 ? 1.0 : 0.84);
		if (grow < 0.1) {
			continue;
		}
		float half_length = reach * grow;
		float half_width = width * grow;
		float ball = min(reach_m * grow / cell * 1.25, 1.0); // how far from its middle a stroke paints, in cells
		vec3 in_cell = world / cell;
		vec3 corner = floor(in_cell);
		in_cell -= corner;
		uvec3 key = uvec3(ivec3(corner)) * PRIMES; // most cells are too far away: only their place is thrown, and the rest later
		key.x += uint(int(octave) * 2 + set) * 2654435769u;
		for (int i = 0; i < 27; i++) {
			ivec3 next = ivec3(i - i / 3 * 3, i / 3 - i / 9 * 3, i / 9) - 1;
			uvec3 keys = key + uvec3(next) * PRIMES;
			uint thrown = dice(keys.x ^ keys.y ^ keys.z);
			vec3 middle = vec3(next) + three(thrown) - in_cell; // from here to the middle of the stroke, in cells
			if (dot(middle, middle) > ball * ball) {
				continue;
			}
			vec3 luck = three(dice(thrown + 1u));
			vec3 more_luck = three(dice(thrown + 2u));
			middle = (VIEW_MATRIX * vec4(middle, 0.0)).xyz;
			float size = sqrt(max(1.0 - middle.z * middle.z / (ball * ball), 1e-4)); // a stroke grows and goes with the depth, it does not pop up
			middle = p.eye + middle * cell;
			vec2 off = (middle.xy / max(-middle.z, 0.1) + p.eye.xy / p.eye.z) * vec2(p.focal, -p.focal); // from here to its middle, in pixels

			// Its shape: a little bent, with a ragged end where the brush leaves the picture
			vec2 along = normalize(usual + vec2(-usual.y, usual.x) * (luck.x - 0.5) * LEAN);
			float u = -dot(off, along) / (half_length * size);
			float w = -dot(off, vec2(-along.y, along.x)) / (half_width * size) + (u * u - 0.3) * (luck.y - 0.5);
			if (max(abs(u), abs(w)) > 1.0) {
				continue;
			}
			float hair = 0.5 + 0.25 * sin(w * 6.0 + more_luck.x * 50.0) + 0.25 * sin(w * 10.4 + more_luck.y * 50.0);
			float from_end = (1.0 - 0.45 * hair - 0.25 * w * w - u) * half_length;
			float from_start = (1.0 - 0.12 * hair - 0.3 * w * w + u) * half_length;
			float cover = clamp(min(min(from_end, from_start), (1.0 - abs(w)) * half_width) * size + 0.5, 0.0, 1.0);
			if (cover <= 0.0) {
				continue;
			}
			vec2 uv = SCREEN_UV + off * px;
			vec4 near = textureGather(depth_tex, uv); // four pixels at once, so that thin things do not slip through
			if (max(max(near.x, near.y), max(near.z, near.w)) > p.in_front) {
				continue;
			}
			vec4 s = textureLod(screen_tex, uv, lod);
			cover *= smoothstep(0.91, 0.95, s.a); // only solid things have alpha 1

			// Its paint, as a difference to the ground. It brings the colour from under its middle. Where that is foreign, such as
			// on a trunk below the leaves, it brings nothing, and only the brush is to be seen.
			vec3 hue = to_paint(s.rgb) - ground;
			float light = dot(hue, BRIGHTNESS);
			hue -= light;
			float foreign = dot(hue, hue) / (FOREIGN * FOREIGN);
			vec3 paint = (hue + clamp(light, -keep, keep)) * exp2(-foreign * foreign);
			float brush = (luck.z - 0.5) * VARIETY * mix(1.0, 0.5, calmer) + w * SIDES * mix(0.15, 1.0, leaves) + (hair - 0.5) * BRISTLES * smoothstep(2.0, 6.0, width / unit);
			paint += (brush + (more_luck.z - 0.5) * WARMTH * vec3(1.0, 0.1, -1.0)) * free;
			float rank = fract(luck.x * 7.0 + luck.y) * 0.55 + light; // light paint lies on dark paint
			sum += vec4(ground + paint, 1.0) * (cover * exp2(rank * 50.0));
		}
	}
	float strength = smoothstep(0.75, 3.2, p.radius / unit); // nearer by the strokes are faint, not tiny
	vec3 painted = mix(ground, sum.rgb / sum.w, strength);
	painted = mix(painted, p.own, smoothstep(0.14, 0.24, length(p.own - painted))); // a fine thing under paint of quite another colour shows through
	ALBEDO = from_paint(painted);
	ALPHA = p.fade;
}
