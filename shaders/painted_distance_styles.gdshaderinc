// Shared by the further styles of the paint strokes on distant things, painted_distance_brush and painted_distance_patches:
// where they may paint, how large a dab is there, what is a surface and what leaves, and how colours mix. The first style,
// painted_distance.gdshader, has its own copy of the first two rules.
// All styles are drawn right after the solid world and the sky. The sky is a painting already and stays as it is.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float from_m = 24.0; // the strokes begin at this distance
uniform float over_m = 165.0; // and are largest so much farther on
uniform float dab = 8.0; // radius of the largest dabs, in pixels of a picture that is 900 pixels high
uniform float bold = 0.0; // 0 as designed, 1 as bold as the slider goes

const vec3 BRIGHTNESS = vec3(0.3, 0.55, 0.15); // how much red, green and blue count

// What a pixel shows, and how it is to be painted.
struct Place {
	float radius; // of a dab here, in pixels; 0 where nothing is painted
	float fade; // how much the paint covers; less where the strokes begin
	float depth; // 1 near, 0 far away
	float metres; // from the camera
	float in_front; // what has a larger depth stands in front and keeps its own paint
	float focal; // pixels to a metre, one metre away
	vec3 eye; // where it lies before the camera
	vec2 slant; // how the depth of its surface changes by the pixel, to the right and downwards
	float steep; // turns such a change into a slope; less so on what is seen from the side, where a small bend changes a lot
	vec3 own; // its own paint
};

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

Place look_at(vec2 uv, vec2 size, mat4 inv_projection) {
	Place p;
	p.radius = 0.0;
	p.fade = 0.0;
	p.metres = 0.0;
	p.in_front = 1.0;
	p.focal = 0.5 * size.y / abs(inv_projection[1][1]);
	p.eye = vec3(0.0);
	p.slant = vec2(0.0);
	p.steep = 0.0;
	p.depth = textureLod(depth_tex, uv, 0.0).r;
	vec4 here = textureLod(screen_tex, uv, 0.0);
	p.own = to_paint(here.rgb);
	if (p.depth <= 0.0 || here.a < 0.95) {
		return p; // the sky, edges against it, and the holes behind plants with soft edges, which are drawn later
	}
	vec2 lens = vec2(inv_projection[2][3], inv_projection[3][3]);
	vec4 eye = inv_projection * vec4(uv * 2.0 - 1.0, p.depth, 1.0);
	p.eye = eye.xyz / eye.w;
	p.metres = length(p.eye);
	float amount = pow(smoothstep(from_m, from_m + over_m, p.metres), 1.0 - 0.65 * bold); // bold dabs are large nearer by
	float beyond = smoothstep(from_m + over_m, 2.4 * (from_m + over_m), p.metres); // mountains a little bolder
	float radius = dab * amount * (1.0 + 0.35 * beyond) * size.y / 900.0;
	if (radius < 0.75) {
		return p;
	}
	// what is more than a quarter nearer than this stands in front
	p.in_front = (1.0 / max(-p.eye.z * 0.72 - 1.0, 0.01) - lens.y) / lens.x;
	float left = textureLod(depth_tex, uv + vec2(-1.0, 0.0) / size, 0.0).r;
	float right = textureLod(depth_tex, uv + vec2(1.0, 0.0) / size, 0.0).r;
	float above = textureLod(depth_tex, uv + vec2(0.0, -1.0) / size, 0.0).r;
	float below = textureLod(depth_tex, uv + vec2(0.0, 1.0) / size, 0.0).r;
	if (max(max(left, right), max(above, below)) > p.in_front) {
		return p; // the soft edge of something in front stays as it is
	}
	left = p.depth - left;
	right -= p.depth;
	above = p.depth - above;
	below -= p.depth;
	p.slant = vec2(abs(left) < abs(right) ? left : right, abs(above) < abs(below) ? above : below); // not across an edge
	p.steep = -p.eye.z / p.metres * p.focal / p.depth;
	p.steep /= 1.0 + 0.3 * length(p.slant) * p.steep;
	p.radius = radius;
	p.fade = clamp((radius - 0.75) / 0.75, 0.0, 1.0);
	return p;
}

// On a surface the depth changes evenly over the picture, in leaves it does not. 1 if a place so many pixels away, with this
// depth, lies on the surface that p shows.
float on_surface(Place p, vec2 way, float depth_there) {
	return 1.0 - smoothstep(0.06, 0.25, abs(depth_there - p.depth - dot(p.slant, way)) * p.steep / length(way));
}

// even: how much of what lies around is on the same surface. At an edge that is still half of it, in leaves hardly anything.
float leaves_by(float even) {
	return 1.0 - smoothstep(0.31, 0.5, even);
}
