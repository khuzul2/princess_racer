shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, ambient_light_disabled, specular_disabled;

// The brook of the painted landscape: blue water in broad strokes that drift with the stream, light where it mirrors the
// sky, clear at its shores, with a white line of foam that swells and breaks off. It takes the colours of the light mood.
// UV.x runs across the brook and UV.y along it in metres. COLOR.g is the wake of the water mill, COLOR.b how deep the bed
// lies.
#include "res://shaders/painted_look.gdshaderinc"
#include "res://shaders/painted_noise.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 sun_dir_ws = vec3(-0.42, -0.56, -0.71); // the way of the sunlight
uniform float wide_m = 22.4;
uniform float caustics_strength = 0.0; // Gate R8: this water has no web of light on its bed

const vec3 CLEAR = vec3(0.300, 0.520, 0.560); // colours on the finished picture (linear)
const vec3 BLUE = vec3(0.118, 0.285, 0.480);
const vec3 DEEP = vec3(0.052, 0.180, 0.385);
const vec3 SKY = vec3(0.560, 0.700, 0.820);
const vec3 DUSK = vec3(0.800, 0.660, 0.740); // the mirrored sky when the sun is low and warm
const vec3 FOAM = vec3(0.860, 0.925, 0.955);
const vec3 SHADE = vec3(0.620, 0.720, 0.860);

varying vec3 v_place;
varying float v_depth;
varying vec3 pic;
varying vec4 sky; // the mirrored sky, and how much of it shows

void vertex() {
	v_depth = COLOR.b * 2.5 - 0.5;
	VERTEX.y += sin(VERTEX.x * 1.1 + VERTEX.z * 0.9 + TIME * 2.0) * 0.016 * clamp(v_depth / 0.35, 0.0, 1.0);
	v_place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// How deep the water is over what is drawn below it
	float raw = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	behind.xyz /= behind.w;
	float depth = max(v_depth, 0.0);
	if (raw > 0.00001 && behind.z < VERTEX.z) {
		depth = clamp(v_place.y - (INV_VIEW_MATRIX * vec4(behind.xyz, 1.0)).y, 0.0, 2.4);
	}

	// The drawn ground is coarser than the real bank, with straight edges. Where the water is shallow its edge wanders up
	// and down the bank, and no film of water covers flat grass. In the deep brook legs, piers and stones keep their waterline.
	vec2 p = v_place.xz;
	float wave = paint_noise(p * 0.45);
	float ripple = paint_noise(p * 1.7 + vec2(3.0, 8.0));
	float bank = abs(UV.x * 2.0 - 1.0) + (wave - 0.5) * 0.16;
	float gentle = 1.0 - smoothstep(0.15, 0.40, v_depth);
	depth -= (0.03 + 0.14 * wave + 0.07 * ripple) * (1.0 - smoothstep(0.15, 0.50, depth)) * (1.0 - smoothstep(0.45, 0.95, v_depth));
	depth = min(depth, (0.90 - bank) * 2.6);
	float edge = clamp(fwidth(depth) * 1.5, 0.004, 0.03);
	if (depth <= 0.003 || CAMERA_POSITION_WORLD.y < v_place.y) { // from below there is no water to see: the camera may dip into it
		discard;
	}

	// Strokes along the stream. It runs from the waterfalls to the west.
	float across = UV.x * wide_m;
	float along = UV.y + TIME * 0.6;
	float pixel_m = fwidth(across) + fwidth(UV.y);
	float bend = paint_noise(vec2(across * 0.16, along * 0.07 + 5.0)) - 0.5;
	float broad = paint_noise(vec2(across * 0.42 + bend * 2.4, along * 0.11));
	float stroke = mix(paint_noise(vec2(across * 1.25 + bend * 5.0, along * 0.30 + 2.0)), 0.5, smoothstep(0.40, 1.20, pixel_m));
	float fine = mix(paint_noise(vec2(across * 3.6 + bend * 9.0, along * 0.85 + 7.0)), 0.5, smoothstep(0.12, 0.40, pixel_m));

	float tone = max(depth, v_depth * 0.85) / 1.15 + (broad - 0.5) * 0.50 + (stroke - 0.5) * 0.24;
	pic = mix(CLEAR, BLUE, smoothstep(0.04, 0.40, tone));
	pic = mix(pic, DEEP, smoothstep(0.52, 0.98, tone));

	// The sky in the water: more of it the flatter one looks, in patches like clouds
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - v_place);
	float flat_look = 1.0 - clamp(to_eye.y, 0.0, 1.0);
	float cloud = paint_noise(p * vec2(0.21, 0.30) + vec2(TIME * 0.02, bend * 1.5)) * 0.55 + stroke * 0.27 + fine * 0.18;
	float patches = smoothstep(0.47, 0.60, cloud);
	// small waves: thin strokes across the stream that taper off, light ones on their crests and dark ones between them
	float arc = along * 2.3 + sin(across * 0.9 + bend * 9.0) * 0.45 + (fine - 0.5) * 0.9;
	float wavelet = paint_noise(vec2(across * 0.34 + bend * 3.0, arc)) * 0.72 + stroke * 0.28;
	float near = 1.0 - smoothstep(0.08, 0.26, pixel_m);
	float crests = smoothstep(0.64, 0.74, wavelet) * near;
	pic *= 1.0 - 0.16 * (1.0 - smoothstep(0.26, 0.38, wavelet)) * near;
	sky.a = clamp((0.08 + 0.50 * pow(flat_look, 2.4)) * (0.62 + 0.58 * patches) + 0.24 * crests, 0.0, 0.85) * smoothstep(0.05, 0.40, depth);
	sky.rgb = mix(SKY, DUSK, clamp((mood_sun.r - mood_sun.b) * 1.8, 0.0, 1.0)) * mood_sun;

	// Foam: a line along the shore, a thinner one that follows it, and the wake of the mill
	float swell = paint_noise(p * 0.8 + vec2(TIME * 0.11, 4.0));
	float foam = 1.0 - smoothstep(0.0, edge, depth - mix(0.006, 0.070, smoothstep(0.35, 0.85, swell)));
	float second = abs(depth - 0.145 - 0.035 * sin(TIME * 0.8 + wave * 9.0));
	foam = max(foam, (1.0 - smoothstep(0.006, 0.006 + edge, second)) * smoothstep(0.52, 0.64, swell) * gentle * 0.8);
	foam = max(foam, smoothstep(0.32, 0.46, COLOR.g + (stroke * 0.5 + fine * 0.5 - 0.42) * 0.5) * 0.9);

	// Dabs of sunlight on the crests, towards the sun
	vec3 crest = normalize(vec3((stroke - 0.5) * 0.45, 1.0, (fine - 0.5) * 0.45));
	float glint = pow(max(dot(reflect(-to_eye, crest), -normalize(sun_dir_ws)), 0.0), 20.0);
	float dabs = smoothstep(0.70, 0.78, paint_noise(p * 3.8 + vec2(TIME * 1.1, -TIME * 0.7))) * smoothstep(0.46, 0.62, stroke);
	foam = max(foam, glint * dabs * (1.0 - smoothstep(40.0, 150.0, distance(v_place, CAMERA_POSITION_WORLD))) * smoothstep(0.18, 0.45, depth));

	pic = mix(pic, FOAM, foam);
	sky.a *= 1.0 - foam;
	ALPHA = smoothstep(0.003, 0.003 + edge, depth) * max(foam, mix(0.60, 1.0, smoothstep(0.0, 0.26, depth)));
	ALBEDO = vec3(1.0);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 c = mix(pic * SHADE * mood_shade, pic * mood_sun, ATTENUATION);
		DIFFUSE_LIGHT += light_for_picture(mix(c, sky.rgb * mix(0.82, 1.0, ATTENUATION), sky.a));
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * pic * 0.25;
	}
}
