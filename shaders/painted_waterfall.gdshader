shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, ambient_light_disabled, specular_disabled;

// The waterfalls of the painted landscape: a curtain of water in white and pale blue strokes. They grow longer the
// farther they fall, single strands come loose at its sides and below, and all of it ends in white foam at the pool.
// UV.x runs across a stream and UV.y down. COLOR.g is 1 on the discs of foam that lie on the pool, COLOR.a differs from
// stream to stream.
#include "res://shaders/painted_look.gdshaderinc"
#include "res://shaders/painted_noise.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float wide_m = 8.0; // how wide a stream is halfway down
uniform float fall_s = 2.1; // how many seconds the water falls
uniform float pace = 0.55; // large waterfalls look larger when they fall slowly
uniform float foot_fade = 0.03; // share of a stream that fades out at its foot
uniform float water_y = 0.0; // height of the pool
uniform float down_a_hill = 0.0; // 1: a hill carries it, and with the sun behind that hill the whole stream has one light

const vec3 FOAM = vec3(0.860, 0.925, 0.955); // colours on the finished picture (linear)
const vec3 PALE = vec3(0.450, 0.680, 0.790);
const vec3 DEEP = vec3(0.170, 0.400, 0.550);
const vec3 SHADE = vec3(0.680, 0.770, 0.900);

varying vec3 pic;
varying float v_across; // metres across, with a start of its own for every stream
varying vec3 v_place; // in the world
varying vec3 v_front; // the way the stream faces, in view space

void vertex() {
	v_across = UV.x * wide_m + COLOR.a * 40.0 + fract(NODE_POSITION_WORLD.z * 0.37) * 50.0;
	float ripple = sin(UV.y * 16.0 - TIME * 6.0 + UV.x * 23.0) * 0.03 * sin(clamp(UV.y, 0.0, 1.0) * PI);
	VERTEX += NORMAL * ripple * (1.0 - COLOR.g);
	v_place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_front = MODELVIEW_NORMAL_MATRIX * NORMAL;
}

// Strokes that run down with the water. x: metres across, fall: seconds since the crest, cells: strokes per metre,
// rate: strokes per second of falling
float strokes(float x, float fall, float cells, float rate, float seed) {
	return paint_noise(vec2(x * cells + seed * 7.3, (fall - TIME * pace) * rate + seed * 3.1));
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float pixel_m = fwidth(v_across); // so many metres of water lie behind one pixel: finer strokes would only flicker
	if (COLOR.g > 0.5) {
		// Foam in flakes that drift away with the brook. All discs share one pattern, so two that overlap become one patch.
		float dense = 1.0 - smoothstep(0.05, 1.00, length(UV * 2.0 - 1.0));
		vec2 p = v_place.xz + vec2(TIME * 0.45, 0.0);
		float n = paint_noise(p * 0.85 + vec2(0.0, TIME * 0.06)) * 0.44 + paint_noise(p * 2.3 - vec2(TIME * 0.25, 3.0)) * 0.34;
		n += paint_noise(p * 6.1 + vec2(5.0, TIME * 0.30)) * 0.22;
		float flakes = n + dense * 0.72 - 0.74;
		float foam = smoothstep(0.0, clamp(pixel_m, 0.02, 0.10), flakes);
		float raw = textureLod(depth_tex, SCREEN_UV, 0.0).r;
		vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
		if (raw > 0.00001) {
			behind.xyz /= behind.w;
			foam *= smoothstep(0.02, 0.34, VERTEX.z - behind.z);
			if (v_place.y < water_y + 0.5) { // none on the bank of the pool; a disc higher up lies on a step of the rock
				foam *= 1.0 - smoothstep(water_y - 0.10, water_y - 0.04, (INV_VIEW_MATRIX * vec4(behind.xyz, 1.0)).y);
			}
		}
		ALPHA = foam * 0.92;
		pic = mix(PALE, FOAM, smoothstep(0.02, 0.15, flakes));
	} else {
		float v = clamp(UV.y, 0.0, 1.0);
		float x = v_across;
		float fall = fall_s * pow(v, 0.76);
		float broad = strokes(x, fall, 0.9, 1.3, 1.0);
		float middle = strokes(x, fall, 2.7, 2.1, 2.0);
		float thin = mix(strokes(x, fall, 8.5, 1.5, 3.0), 0.5, smoothstep(0.06, 0.16, pixel_m));
		float threads = mix(strokes(x, fall, 21.0, 1.2, 7.0), 0.5, smoothstep(0.012, 0.045, pixel_m)); // only from near
		float clumps = strokes(x + broad * 0.5, fall, 1.7, 4.2, 4.0) * smoothstep(0.0, 0.25, v);

		// how white the water is
		float s = broad * 0.36 + middle * 0.32 + thin * 0.32 + (clumps - 0.5) * 0.24 + smoothstep(0.70, 1.0, v) * 0.05 - 0.01;
		s += (1.0 - smoothstep(0.0, 0.10, v)) * 0.16 + (threads - 0.5) * 0.10; // white where it breaks over the edge
		float soft = min(pixel_m, 0.07);
		pic = mix(DEEP * (0.72 + 0.56 * threads), PALE, smoothstep(0.34 - soft, 0.45 + soft, s));
		pic = mix(pic, FOAM, smoothstep(0.47 - soft, 0.60 + soft, s));

		// where there is water: full in the middle, single strands at the sides, and gaps behind stones that part it
		float side = abs(UV.x * 2.0 - 1.0) + (middle - 0.5) * 0.26 + (broad - 0.5) * 0.16;
		float parted = smoothstep(0.24, 0.44, paint_noise(vec2(x * 0.62 + 2.7, v * 1.9 + 0.4)));
		float spread = smoothstep(0.70, 0.95, v); // at the foot it closes again
		float body = (1.0 - smoothstep(mix(0.55, 0.80, spread), 1.00, side)) * mix(0.35, 1.0, max(parted, spread));
		float water = strokes(x, fall, 3.4, 1.1, 5.0) * 0.55 + strokes(x, fall, 9.5, 1.3, 6.0) * 0.45;
		water += body * 0.42 - 0.06 * v + clamp(pixel_m * 2.0 - 0.08, 0.0, 0.3); // seen along the curtain, one strand hides the gap behind it
		float here = smoothstep(0.50 - soft, 0.60 + soft, water) * (1.0 - smoothstep(0.90, 1.0, side));

		float foam = smoothstep(0.90, 0.99, v + (clumps - 0.5) * 0.16 + (middle - 0.5) * 0.10);
		pic = mix(pic, FOAM, foam * 0.85);
		here = max(here, foam * (1.0 - smoothstep(0.86, 1.0, side)));
		here *= smoothstep(0.0, 0.012, v) * (1.0 - smoothstep(1.0 - foot_fade, 1.0, v));
		ALPHA = here * 0.97;
	}
	if (ALPHA < 0.03) {
		discard;
	}
	ALBEDO = vec3(1.0);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = ATTENUATION * (0.60 + 0.40 * abs(dot(NORMAL, LIGHT))); // light shines through it from behind
		lit = mix(lit, 0.45, down_a_hill * (1.0 - smoothstep(0.0, 0.35, dot(normalize(v_front), LIGHT)))); // the hill itself casts no shadow
		DIFFUSE_LIGHT += light_for_picture(mix(pic * SHADE * mood_shade, pic * mood_sun, lit));
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * pic * 0.25;
	}
}
