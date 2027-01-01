// Painted ground of the landscape: stone slabs, meadow, the shade of trees, and the light on all of it.
// A shader that includes this fills pic_sun, pic_shade and pic_light; light() then mixes them by the real shadows.
// Every colour is the colour on the finished picture (linear).

#include "res://shaders/painted_look.gdshaderinc"
#include "res://shaders/painted_noise.gdshaderinc"

uniform sampler2D painted_stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // eight courses of slabs
uniform sampler2D painted_meadow : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // brush strokes of a meadow
uniform sampler2D meadow_brush : filter_linear_mipmap_anisotropic, repeat_enable; // strokes from left to right: r broad, g thin
uniform sampler2D tuft_map : filter_linear, repeat_disable, hint_default_black; // r where dark, g where light tufts stand, 440 x 440 m
uniform bool has_real_canopy_mask = false;
uniform sampler2D real_canopy_mask_tex : filter_linear, repeat_disable, hint_default_black; // tree crowns, 440 x 440 m
uniform vec3 sun_dir_ws = vec3(-0.42, -0.56, -0.71);

const float TREE_SHADOWS_END_M = 150.0; // the light tree models cast shadows up to here, see PaintedFlora.LAYERS
const vec2 CLOUD_START = vec2(2.22, 0.61); // where the shadows of the clouds lie at the start

const vec3 STONE_MEAN = vec3(0.610, 0.505, 0.360);
const vec3 STONE_SHADE = vec3(0.225, 0.320, 0.620);
const vec3 MEADOW_SHADE = vec3(0.200, 0.360, 0.520);
const vec3 MEADOW_DARK = vec3(0.128, 0.300, 0.040);
const vec3 MEADOW_MID = vec3(0.200, 0.378, 0.046);
const vec3 MEADOW_LIGHT = vec3(0.330, 0.482, 0.047);
const vec3 MEADOW_BRIGHT = vec3(0.500, 0.610, 0.072);
const vec3 DIRT_SHADE = vec3(0.300, 0.300, 0.450);
const vec3 CLIFF_SHADE = vec3(0.260, 0.360, 0.560);
const vec3 MOSS = vec3(0.150, 0.235, 0.075);
const vec3 LUMA = vec3(0.3, 0.6, 0.1);

varying vec3 pic_sun;
varying vec3 pic_shade;
varying vec3 pic_light; // x sun dots that leaves let through, y how much slopes count, z painted shade

// Every course of the floor takes one of the eight painted courses at its own offset, so nothing repeats.
vec3 paint_slabs(vec2 m, float course_m, vec2 dx, vec2 dy) {
	float s = 1.0 / (course_m * 8.0);
	vec2 uv = m * s;
	float row = floor(uv.y * 8.0);
	float pick = floor(paint_hash(vec2(row, 3.7)) * 8.0);
	vec2 at = vec2(uv.x + paint_hash(vec2(row, 11.3)), (pick + fract(uv.y * 8.0)) / 8.0);
	return textureGrad(painted_stone, at, dx * s, dy * s).rgb;
}

// m: place in metres, dx and dy its change per pixel, calm: 1 leaves only the mean colour (for the distance)
vec3 paint_floor(vec2 m, float course_m, vec2 dx, vec2 dy, float calm) {
	vec3 c = STONE_MEAN + (paint_slabs(m, course_m, dx, dy) - STONE_MEAN) * 1.22;
	c = mix(max(c, vec3(0.02)), STONE_MEAN, calm);
	c *= mix(0.90, 1.08, paint_noise(m * 0.13 + 7.0)) * mix(0.95, 1.05, paint_noise(m * 0.42 + 2.0));
	float cool = smoothstep(0.35, 0.75, paint_noise(m * 0.085 - 4.0)) * 0.7;
	return c * mix(vec3(1.04, 0.99, 0.92), vec3(0.96, 1.00, 1.08), cool);
}

vec3 moss_in_joints(vec3 stone, float amount) {
	return mix(stone, MOSS, (1.0 - smoothstep(0.16, 0.30, dot(stone, LUMA))) * amount);
}

// One layer of the brush: uv in metres, which way it was turned and its size only choose another part of the paint.
vec2 brush_layer(vec2 uv, vec2 dx, vec2 dy, float direction, float size_step) {
	float s = exp2(-size_step);
	vec2 off = fract(vec2(0.37, 0.73) * (direction + 5.0 * size_step));
	return textureGrad(meadow_brush, uv * s + off, dx * s, dy * s).rg;
}

// On flat ground; seen at an angle the strokes keep their thickness.
vec2 flat_layer(vec2 xz, float direction, float size_step, vec2 dx, vec2 dy) {
	float d = mod(direction, 12.0);
	float a = d * PI / 12.0;
	mat2 turn = mat2(vec2(cos(a), -0.45 * sin(a)), vec2(sin(a), 0.45 * cos(a)));
	return brush_layer(turn * xz, turn * dx, turn * dy, d, size_step);
}

// On the side of a hill: along the slope and up, in one of 24 directions.
vec2 hill_layer(vec3 p, float direction, float size_step, vec3 dx, vec3 dy) {
	float a = direction * PI / 12.0;
	mat3 side = mat3(vec3(cos(a), 0.0, 0.0), vec3(0.0, -1.15, 0.0), vec3(sin(a), 0.0, 0.0));
	return brush_layer((side * p).xy, (side * dx).xy, (side * dy).xy, mod(direction, 24.0), size_step);
}

// The direction on the ground that runs across the view of a place. It follows from where the camera is and not from
// where it looks, so nothing on the meadow turns when the camera only turns. Straight below the camera there is none.
vec2 across_view(vec3 from_cam) {
	vec2 way = vec2(-from_cam.z, from_cam.x);
	float away = length(way);
	return away > 0.001 ? way / away : vec2(1.0, 0.0);
}

// Strokes of the brush on the meadow: x broad patches, y single blades, both with mean 0.5. Far strokes are larger, so
// on the picture all are about equally long. They run across the view and a little uphill to the right, in one of
// twelve directions on the ground; between two sizes and two directions the paint changes softly. On the side of a
// hill they follow the slope.
// p, n: place and normal of the ground; from_cam: way from the camera to it; dx and dy: change of p per pixel
vec2 meadow_strokes(vec3 p, vec3 n, vec3 from_cam, vec3 dx, vec3 dy) {
	float cam_dist = length(from_cam);
	float hill = 1.0 - smoothstep(0.80, 0.93, n.y);
	vec2 sum = vec2(0.0);
	float share = 0.0;
	for (int side = 0; side < 2; side++) {
		float part = side == 0 ? 1.0 - hill : hill;
		if (part < 0.01) {
			continue;
		}
		float size = max(cam_dist, 7.0) * 0.70;
		vec2 along = vec2(-n.z, n.x);
		if (side == 0) {
			vec2 right = across_view(from_cam);
			float steep = clamp(-from_cam.y / max(cam_dist, 0.1), 0.02, 1.0); // sine of the angle at which the camera sees the ground
			float climb = (0.17 + (paint_noise(p.xz * 0.021 + 9.0) - 0.4) * 0.5) / max(steep, 0.22);
			along = right + vec2(right.y, -right.x) * climb;
			size /= clamp(steep * 2.4, 0.16, 1.0);
		}
		float direction = atan(along.y, along.x) / PI * 12.0 + 24.0;
		float d = floor(direction);
		float s = floor(log2(size));
		float fd = smoothstep(0.15, 0.85, direction - d);
		float fs = smoothstep(0.15, 0.85, log2(size) - s);
		for (int i = 0; i < 4; i++) {
			vec2 step_at = vec2(float(i & 1), float(i >> 1));
			float w = part * mix(1.0 - fd, fd, step_at.x) * mix(1.0 - fs, fs, step_at.y);
			if (w > 0.004) {
				vec2 paint = side == 0 ? flat_layer(p.xz, d + step_at.x, s + step_at.y, dx.xz, dy.xz)
					: hill_layer(p, d + step_at.x, s + step_at.y, dx, dy);
				sum += (paint - 0.5) * w;
				share += w * w;
			}
		}
	}
	sum /= sqrt(max(share, 0.01)); // mixing makes paint pale, this brings it back
	float away = length(from_cam.xz) / max(cam_dist, 0.1); // 0 straight below the camera, where strokes would run in circles
	return sum * mix(smoothstep(0.10, 0.30, away), 1.0, hill) + 0.5;
}

// strokes: from meadow_strokes(), or 0.5 for their mean; dx and dy: change of p.xz per pixel
vec3 paint_meadow(vec3 p, vec3 n, float cam_dist, vec2 strokes, vec2 dx, vec2 dy) {
	float hill = 1.0 - smoothstep(0.80, 0.93, n.y);
	float big = paint_noise(p.xz * 0.021 + vec2(5.1, 2.3)) * 0.62;
	// on hills the patches do not stretch downwards
	big += mix(paint_noise(p.xz * 0.058 - vec2(1.4, 3.7)), paint_noise(vec2(dot(p.xz, vec2(0.71)), p.y * 1.5) * 0.058), hill) * 0.38;
	float far = smoothstep(9.0, 30.0, cam_dist);
	float drawn = max(far, hill); // the picture of the near meadow lies flat, so a hillside gets the strokes from near, too
	float near_tone = 1.0;
	if (drawn < 1.0) {
		near_tone = dot(textureGrad(painted_meadow, p.xz / 6.5, dx / 6.5, dy / 6.5).rgb, vec3(0.25, 0.65, 0.10)) / 0.265;
	}
	vec2 tufts = textureLod(tuft_map, clamp((p.xz + 220.0) / 440.0, vec2(0.002), vec2(0.998)), 0.0).rg;
	float t = 0.44 + (big - 0.5) * 2.10 + (smoothstep(25.0, 110.0, cam_dist) - 0.35) * 0.20; // the foreground is painted deeper
	t += mix((near_tone - 1.0) * 0.45, (strokes.x - 0.5) * 0.34 + (strokes.y - 0.5) * 0.62, drawn);
	t += (tufts.g * 0.30 - tufts.r * 0.34) * far;
	vec3 c = mix(MEADOW_DARK, MEADOW_MID, smoothstep(0.08, 0.44, t));
	c = mix(c, MEADOW_LIGHT, smoothstep(0.42, 0.76, t));
	c = mix(c, MEADOW_BRIGHT, smoothstep(0.74, 1.04, t));
	// hollows a little bluer, tops a little warmer
	return c * mix(vec3(0.90, 0.98, 1.10), vec3(1.04, 1.01, 0.94), smoothstep(-1.0, 9.0, p.y + (big - 0.5) * 6.0));
}

// Shadows of large clouds that wander over the fields, not over the courtyard. Their edges end in strokes.
float cloud_shade(vec2 xz, vec2 strokes) {
	vec2 wind = CLOUD_START + vec2(0.0140, -0.0100) * TIME;
	float n = paint_noise(xz * 0.0165 + wind) * 0.72 + paint_noise(xz * 0.040 + wind * 2.7) * 0.28;
	n += (strokes.x - 0.5) * 0.05 + (strokes.y - 0.5) * 0.12;
	return (1.0 - smoothstep(0.300, 0.385, n)) * smoothstep(34.0, 52.0, length(xz));
}

vec3 sun_way() {
	return dot(sun_dir_ws, sun_dir_ws) > 1e-6 ? normalize(sun_dir_ws) : vec3(-0.42, -0.56, -0.71);
}

float tree_cover(vec2 xz) {
	return has_real_canopy_mask ? textureLod(real_canopy_mask_tex, clamp((xz + 220.0) / 440.0, vec2(0.002), vec2(0.998)), 0.0).r : 0.0;
}

// the crowns, 6 m above the ground, that stand between this place and the sun
float tree_shade(vec2 xz) {
	vec3 way = sun_way();
	return tree_cover(xz + way.xz * (6.0 / min(-0.25, way.y)));
}

// where a ray of sun that reaches this place crosses the height 0, swaying with the leaves
vec2 sun_ray_xz(vec3 p) {
	vec3 way = sun_way();
	return p.xz - way.xz * (p.y / min(-0.25, way.y)) + vec2(sin(TIME * 0.35), cos(TIME * 0.27)) * 0.12;
}

// round spots of sun that fall through leaves
float sun_dots(vec2 p) {
	float sum = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		vec2 q = p / (layer == 0 ? 0.95 : 0.52) + float(layer) * vec2(3.3, 7.1);
		ivec2 cell = ivec2(floor(q));
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 c = vec2(cell + ivec2(x, y));
				if (paint_hash(c + 0.5) > (layer == 0 ? 0.50 : 0.42)) {
					continue;
				}
				vec2 at = c + 0.5 + (vec2(paint_hash(c + 17.3), paint_hash(c + 41.9)) - 0.5) * 0.7;
				float r = mix(0.16, 0.40, paint_hash(c + 5.1));
				vec2 d = q - at;
				d = vec2(d.x * 0.8 + d.y * 0.6, (d.y * 0.8 - d.x * 0.6) * 1.25);
				float e = length(d) + (paint_noise(q * 3.1) - 0.5) * 0.10;
				sum = max(sum, 1.0 - smoothstep(r - 0.07, r + 0.07, e));
			}
		}
	}
	return sum;
}

// The shade of the trees around the courtyard: it reaches in from the rim, and a little way out where a road leaves. ray:
// sun_ray_xz(p), close: 1 near the camera, above: how far the camera is above p
float court_shade(vec3 p, vec2 ray, float close, float above) {
	float r = length(p.xz);
	if (r > 32.0) {
		return 0.0;
	}
	float big = paint_noise(ray * 0.17 + 3.0) * 0.62 + paint_noise(ray * 0.39 + 8.0) * 0.38;
	float leaf = paint_noise(ray * 1.9) * 0.6 + paint_noise(ray * 4.4) * 0.4;
	float reach = smoothstep(-6.0, 25.0, r + (big - 0.5) * 9.0) - 1.5 * smoothstep(25.0, 31.5, r + (big - 0.5) * 7.0 + (leaf - 0.5) * 3.0);
	float shade = smoothstep(0.50, 0.57, big * 0.55 + reach * 0.50 + (leaf - 0.5) * mix(0.05, 0.26, close) - 0.06);
	return shade * (1.0 - smoothstep(9.0, 22.0, above));
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float slope = smoothstep(0.02, 0.62, dot(NORMAL, LIGHT));
		float sun = min(ATTENUATION, 1.0 - pic_light.z);
		float lit = clamp(sun + pic_light.x * (1.0 - sun), 0.0, 1.0) * mix(1.0, slope, pic_light.y);
		vec3 c = mix(pic_shade * mood_shade, pic_sun * mood_sun, lit);
		// a warm rim where light turns into shade, as in painted film backgrounds
		c *= mix(vec3(1.0), vec3(1.13, 0.99, 0.86), 4.0 * lit * (1.0 - lit) * 0.55);
		DIFFUSE_LIGHT += light_for_picture(c);
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * pic_sun * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * 0.45;
	}
}
