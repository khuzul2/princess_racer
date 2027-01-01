shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, ambient_light_disabled, specular_disabled;

// The brook of the painted landscape: blue water in broad strokes that drift with the stream, and the sky, the trees and the
// mill mirrored in them. It is clear at its shores, with a white line of foam that swells and breaks off.
// UV.x runs across the brook and UV.y along it in metres. COLOR.g is the wake of the water mill, COLOR.b how deep the bed
// lies.
#include "res://shaders/painted_look.gdshaderinc"
#include "res://shaders/painted_noise.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D crown_rows : filter_nearest, repeat_disable, hint_default_black; // the palette row of every tree from above, 440 x 440 m
uniform sampler2D flora_palette : source_color, filter_linear, repeat_disable;
uniform vec3 sun_dir_ws = vec3(-0.42, -0.56, -0.71); // the way of the sunlight
uniform vec3 air_color = vec3(0.319, 0.571, 0.888);
uniform float evening = 0.0; // 0 by day to 1 at night
uniform float wide_m = 22.4;
uniform float caustics_strength = 0.0; // Gate R8: this water has no web of light on its bed

const vec3 CLEAR = vec3(0.230, 0.530, 0.545); // colours on the finished picture (linear)
const vec3 BLUE = vec3(0.075, 0.275, 0.490);
const vec3 DEEP = vec3(0.026, 0.150, 0.365);
const vec3 SKY = vec3(0.430, 0.630, 0.830);
const vec3 SUN = vec3(1.000, 0.960, 0.840);
const vec3 FOAM = vec3(0.860, 0.925, 0.955);
const vec3 SHADE = vec3(0.620, 0.720, 0.860);
const float BARK_ROW = 16.0;

varying vec3 v_place;
varying float v_depth;
varying vec3 pic;
varying vec4 sky; // the sky in the water where the mirrored picture ends, and how much of it shows
varying float mirror; // how much shows of the mirrored picture

float z_of(vec2 uv, vec2 lens) {
	return -1.0 / (textureLod(depth_tex, uv, 0.0).r * lens.x + lens.y);
}

vec2 on_screen(vec3 spot, mat4 proj) {
	vec4 s = proj * vec4(spot, 1.0);
	return s.xy / max(s.w, 0.001) * 0.5 + 0.5;
}

// Follows the look that the water throws back until it meets something in the picture drawn so far. xy: where in the picture,
// z: how far away in metres, w: 1, but 0 where the picture ends or something close to the camera hides the rest of the way.
vec4 mirrored(vec3 from, vec3 way, mat4 proj, vec2 lens) {
	float was = 0.0;
	float now = 0.35;
	vec2 uv = vec2(0.0);
	float over = 0.0; // how far the look is behind what is drawn there
	bool met = false;
	for (int i = 0; i < 16; i++) {
		uv = on_screen(from + way * now, proj);
		over = z_of(uv, lens) - from.z - way.z * now;
		met = over > 0.0 && over < (now - was) * 1.2 + 0.4;
		if (met || uv != clamp(uv, vec2(0.0), vec2(1.0))) {
			break;
		}
		was = now;
		now *= 1.5;
	}
	for (int i = 0; i < 4 && met; i++) {
		float mid = (was + now) * 0.5;
		vec2 at = on_screen(from + way * mid, proj);
		if (z_of(at, lens) > from.z + way.z * mid) {
			now = mid;
			uv = at;
		} else {
			was = mid;
		}
	}
	vec2 rim = smoothstep(vec2(0.0), vec2(0.10), min(uv, 1.0 - uv));
	return vec4(uv, now, (met || over <= 0.0) ? rim.x * rim.y : 0.0);
}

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

	// Small waves: thin strokes across the stream that taper off, light ones on their crests and dark ones between them
	float arc = along * 2.3 + sin(across * 0.9 + bend * 9.0) * 0.45 + (fine - 0.5) * 0.9;
	float wavelet = paint_noise(vec2(across * 0.34 + bend * 3.0, arc)) * 0.72 + stroke * 0.28;
	float near = 1.0 - smoothstep(0.08, 0.26, pixel_m);
	float crests = smoothstep(0.64, 0.74, wavelet) * near;
	pic *= 1.0 - 0.16 * (1.0 - smoothstep(0.26, 0.38, wavelet)) * near;

	// What the water mirrors: more of it the flatter one looks
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - v_place);
	float shows = (0.06 + 0.86 * pow(1.0 - clamp(to_eye.y, 0.0, 1.0), 2.6)) * smoothstep(0.05, 0.40, depth);
	vec3 thrown = reflect(-to_eye, normalize(vec3((stroke - 0.5) * 0.08, 1.0, (wavelet - 0.5) * 0.08)));
	thrown = normalize(vec3(thrown.x, max(thrown.y, 0.02), thrown.z));
	vec4 around = mirrored(VERTEX, mat3(VIEW_MATRIX) * thrown, PROJECTION_MATRIX, vec2(INV_PROJECTION_MATRIX[2].w, INV_PROJECTION_MATRIX[3].w));
	vec4 seen = textureLod(screen_tex, around.xy, 1.5);
	if (textureLod(screen_tex, around.xy, 0.0).a < 0.5 && textureLod(depth_tex, around.xy, 0.0).r > 0.0) {
		// Plants close to the camera are drawn later and have left a hole. They get dabs of paint from their palette.
		vec3 spot = v_place + thrown * around.z;
		float dab = paint_noise(spot.xz * 1.1 + spot.y * vec2(0.9, 1.3)) * 0.6 + paint_noise(spot.xz * 2.7 - spot.y * vec2(2.1, 2.9)) * 0.4;
		float row = floor(textureLod(crown_rows, (spot.xz + (dab - 0.5) * 3.0) / 440.0 + 0.5, 0.0).r * 255.0 + 0.5);
		float crown = smoothstep(2.4, 3.4, spot.y + dab * 0.8);
		vec2 paint = vec2(mix(0.16, 0.32, crown) + 0.45 * dab, ((row > 0.5 && crown < 0.5) ? BARK_ROW : row) / 32.0 + 1.0 / 64.0);
		seen.rgb += (1.0 - seen.a) * light_for_picture(textureLod(flora_palette, paint, 0.0).rgb * mix(mood_shade, mood_sun, dab));
	}
	mirror = shows * around.w;
	// beyond the edge of the picture there is only sky, in patches like clouds
	float cloud = paint_noise(p * vec2(0.21, 0.30) + vec2(TIME * 0.02, bend * 1.5)) * 0.55 + stroke * 0.27 + fine * 0.18;
	sky.a = clamp(shows * (1.0 - around.w) * (0.62 + 0.58 * smoothstep(0.47, 0.60, cloud)) + 0.24 * crests, 0.0, 0.85);
	sky.rgb = mix(SKY * mood_sun, air_color, evening);

	// Foam: a line along the shore, a thinner one that follows it, and the wake of the mill
	float swell = paint_noise(p * 0.8 + vec2(TIME * 0.11, 4.0));
	float foam = 1.0 - smoothstep(0.0, edge, depth - mix(0.006, 0.070, smoothstep(0.35, 0.85, swell)));
	float second = abs(depth - 0.145 - 0.035 * sin(TIME * 0.8 + wave * 9.0));
	foam = max(foam, (1.0 - smoothstep(0.006, 0.006 + edge, second)) * smoothstep(0.52, 0.64, swell) * gentle * 0.8);
	foam = max(foam, smoothstep(0.32, 0.46, COLOR.g + (stroke * 0.5 + fine * 0.5 - 0.42) * 0.5) * 0.9);

	// Glitter on the crests, towards the sun or the moon: short strokes across its path
	vec3 crest = normalize(vec3((stroke - 0.5) * 0.45, 1.0, (fine - 0.5) * 0.45));
	float glint = pow(max(dot(reflect(-to_eye, crest), -normalize(sun_dir_ws)), 0.0), 20.0);
	vec2 to_sun = normalize(-sun_dir_ws.xz);
	vec2 dabs = vec2(dot(p, vec2(-to_sun.y, to_sun.x)) * 1.9 + TIME * 0.25, dot(p, to_sun) * 8.5 + fine * 1.5 + TIME * 0.9);
	glint *= smoothstep(0.68, 0.76, paint_noise(dabs)) * smoothstep(0.44, 0.60, stroke) * smoothstep(0.18, 0.45, depth);
	glint *= 1.0 - smoothstep(40.0, 150.0, distance(v_place, CAMERA_POSITION_WORLD));
	sky = mix(sky, vec4(SUN * mood_sun, 1.0), glint);

	pic = mix(pic, FOAM, foam);
	sky.a *= 1.0 - foam;
	mirror *= (1.0 - foam) * (1.0 - glint);
	EMISSION = min(seen.rgb, vec3(4.0)) * mirror;
	ALPHA = smoothstep(0.003, 0.003 + edge, depth) * max(foam, mix(0.60, 1.0, smoothstep(0.0, 0.26, depth)));
	ALBEDO = vec3(1.0);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 c = mix(pic * SHADE * mood_shade, pic * mix(mood_sun, mood_shade, 0.75 * evening), ATTENUATION);
		DIFFUSE_LIGHT += light_for_picture(mix(c, sky.rgb * mix(0.82, 1.0, ATTENUATION), sky.a)) * (1.0 - mirror);
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * pic * 0.25;
	}
}
