shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;

// Third style of the paint strokes on distant things: crisp patches of light and shade with ragged borders, as in the
// backgrounds of an anime film. The dabs of the first style (painted_distance.gdshader), somewhat larger, are painted in few
// tones: light patches lighter and warmer, dark ones deeper and cooler. Smooth things such as walls, roofs and mountains get
// no steps, and fine things such as windows, spires and blossoms come back from the picture itself.

#include "res://shaders/painted_distance_styles.gdshaderinc"

const float LARGER = 1.3; // than the dabs of the first style
const float HARDNESS = 8000.0;
const float MIDDLE = 0.35; // how much the pixel itself, the outer ring and the wedge next to it count in a wedge
const float OUTER = 0.80;
const float BESIDE = 0.12;
const float TONE = 0.07; // from one tone to the next
const float CRISP = 3.0; // how hard the border between two tones is
const float CONTRAST = 0.035; // how much patches lighter and darker than what lies around move apart
const vec3 WARMER = vec3(0.012, 0.006, -0.010);
const float COLOURFUL = 1.2;

void fragment() {
	Place p = look_at(SCREEN_UV, VIEWPORT_SIZE, INV_PROJECTION_MATRIX);
	if (p.radius <= 0.0) {
		discard;
	}
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float radius = p.radius * mix(LARGER, 1.0, bold);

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
	vec2 step_a = along * radius * narrow;
	vec2 step_b = vec2(-along.y, along.x) * radius / narrow;
	float lod = max(log2(radius) - 1.7, 0.0);
	vec2 place[16];
	vec4 paint_at[16];
	float all_solid = 1.0;
	float even = 0.0;
	for (int i = 0; i < 16; i++) {
		float turn = float(i) * PI / 8.0; // even places on the inner ring, odd ones between them on the outer ring
		float r = (i & 1) == 0 ? 0.48 : 0.92;
		vec2 way = step_a * (cos(turn) * r) + step_b * (sin(turn) * r);
		place[i] = SCREEN_UV + way * px;
		vec4 s = textureLod(screen_tex, place[i], lod);
		vec4 near = textureGather(depth_tex, place[i]); // four pixels at once, so that thin things do not slip through
		float solid = s.a < 0.95 || max(max(near.x, near.y), max(near.z, near.w)) > p.in_front ? 0.0 : 1.0; // only solid things have alpha 1
		paint_at[i] = vec4(to_paint(s.rgb), 1.0) * solid;
		all_solid *= solid;
		if ((i & 1) == 1) {
			even += on_surface(p, way, dot(near, vec4(0.25))) / 8.0;
		}
	}
	vec3 middle = p.own;
	if (all_solid > 0.5) {
		middle = to_paint(textureLod(screen_tex, SCREEN_UV, lod).rgb);
	} else if (lod > 0.0) {
		// next to something in front the coarser picture holds some of its colour too
		for (int i = 0; i < 16; i++) {
			if (paint_at[i].a > 0.5) {
				paint_at[i].rgb = to_paint(textureLod(screen_tex, place[i], 0.0).rgb);
			}
		}
	}
	vec4 all = vec4(middle, 1.0);
	vec4 inner = all;
	float all_sq = dot(middle, middle);
	float bright_at[16];
	for (int i = 0; i < 16; i++) {
		bright_at[i] = dot(paint_at[i].rgb, paint_at[i].rgb);
		all += paint_at[i];
		all_sq += bright_at[i];
		inner += (i & 1) == 0 ? paint_at[i] : vec4(0.0);
	}
	vec3 mean = all.rgb / all.w;
	float variety = sqrt(max(all_sq / all.w - dot(mean, mean), 0.0)); // how much the colours differ here
	vec4 mixed = vec4(0.0);
	for (int k = 0; k < 16; k += 2) {
		vec4 sum = vec4(middle, 1.0) * MIDDLE + paint_at[k] + (paint_at[(k + 1) & 15] + paint_at[(k + 15) & 15]) * OUTER
			+ (paint_at[(k + 2) & 15] + paint_at[(k + 14) & 15]) * BESIDE;
		if (sum.w < 1.0) {
			continue; // nearly all of this wedge lies on something in front
		}
		float square = dot(middle, middle) * MIDDLE + bright_at[k] + (bright_at[(k + 1) & 15] + bright_at[(k + 15) & 15]) * OUTER
			+ (bright_at[(k + 2) & 15] + bright_at[(k + 14) & 15]) * BESIDE;
		vec3 wedge = sum.rgb / sum.w;
		float restless = HARDNESS * max(square / sum.w - dot(wedge, wedge), 0.0);
		restless *= restless;
		float weight = 1.0 / (1.0 + restless * restless);
		mixed += vec4(wedge * weight, weight);
	}
	vec3 paint = mixed.w > 1e-24 ? mixed.rgb / mixed.w : p.own;

	// What the dabs would swallow comes back
	vec3 picture = to_paint(textureLod(screen_tex, SCREEN_UV, 0.6).rgb);
	float fine = smoothstep(0.05, 0.10, length(picture - paint)) * (1.0 - 0.5 * bold);
	paint = mix(paint, picture, fine);

	// Few tones, where the colours differ but not as much as at the edge of a thing
	float light = dot(paint, BRIGHTNESS);
	float tone = floor(light / TONE) + 0.5;
	tone = (tone + 0.5 * tanh((light / TONE - tone) * 2.0 * CRISP) / tanh(CRISP)) * TONE;
	float steps = smoothstep(0.016, 0.045, variety) * (1.0 - smoothstep(0.07, 0.12, variety)) * (1.0 - fine) * leaves_by(even);
	float change = (tone - light) * steps;
	paint += change;
	light += change;
	float lighter = clamp((mix(light, dot(inner.rgb / inner.w, BRIGHTNESS), 0.35) - dot(mean, BRIGHTNESS)) / 0.06, -1.0, 1.0); // than what lies around
	paint = mix(vec3(light), paint, COLOURFUL) + lighter * (WARMER + CONTRAST);
	ALBEDO = from_paint(paint);
	ALPHA = p.fade;
}
