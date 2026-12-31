shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert_wrap;

// Straw of a training dummy that bursts, falls down, and flies back together (straw_burst_3d.gd). Every stalk finds its
// own way from the random numbers in INSTANCE_CUSTOM, so nothing has to be moved on the processor.
// The space is that of the dummy's foot, with its axes along the world.

uniform float age_sec = 0.0;
uniform float gather : hint_range(0.0, 1.0, 0.001) = 0.0;
uniform vec3 push = vec3(0.0, 0.0, -1.0);
uniform float power : hint_range(0.0, 2.0, 0.01) = 1.0;
// Height of the ground around the foot: slope along x and z
uniform vec2 ground_slope = vec2(0.0);

varying flat vec3 v_color;

const float DRAG = 2.1;
const float FALL_MPS = 2.3;

vec3 turn_around(vec3 v, vec3 axis, float a) {
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

void vertex() {
	vec4 r = INSTANCE_CUSTOM;
	vec4 q = fract(r.yzwx * 7.13 + r.zxyw * 3.71);
	float a = r.x * TAU;
	// Where it was inside the dummy: in the body, or in one of the arms
	vec3 home = vec3(cos(a) * 0.24 * sqrt(r.y), 0.60 + 0.92 * r.z, sin(a) * 0.24 * sqrt(r.y));
	vec3 out_dir = normalize(vec3(cos(a), 0.55 + 1.25 * q.x, sin(a)) + (q.yzw - 0.5) * 0.9);
	vec3 speed = out_dir * mix(2.2, 7.4, r.w * r.w) * mix(0.55, 1.0, power) + push * mix(1.0, 6.5, q.y) * power;

	float slowed = (1.0 - exp(-DRAG * age_sec)) / DRAG;
	vec3 pos = home + speed * slowed;
	pos.y -= FALL_MPS * mix(0.75, 1.35, q.z) * (age_sec - slowed);
	// It flutters while it falls.
	pos.xz += vec2(sin(age_sec * 5.0 + r.x * 30.0), cos(age_sec * 4.3 + r.y * 30.0)) * 0.10 * smoothstep(0.35, 1.1, age_sec);
	float floor_y = dot(pos.xz, ground_slope) + 0.015 + 0.03 * q.w;
	float lies = 1.0 - smoothstep(floor_y, floor_y + 0.12, pos.y);
	pos.y = max(pos.y, floor_y);

	// Back into the dummy: up in a whirl, each stalk at its own moment
	float g = smoothstep(q.x * 0.38, q.x * 0.38 + 0.60, gather);
	vec3 whirl = mix(pos, home, g);
	float w = (1.0 - g) * g * 4.0;
	float turn = w * 1.9;
	whirl.xz = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * whirl.xz;
	whirl.y += w * mix(0.15, 0.75, q.y);
	pos = whirl;

	vec3 axis = normalize(q.xyz - 0.5 + vec3(0.01, 0.02, 0.0));
	float spin = mix(5.0, 17.0, q.w) * (slowed * 2.0 + gather * 0.8);
	vec3 along = turn_around(normalize(vec3(cos(q.z * TAU), 0.25, sin(q.z * TAU))), axis, spin);
	along = normalize(mix(along, normalize(vec3(along.x, dot(along.xz, ground_slope), along.z) + vec3(0.001, 0.0, 0.0)), lies * (1.0 - g)));
	vec3 across = normalize(cross(along, vec3(0.13, 1.0, 0.07)));
	vec3 flat_up = cross(across, along);
	float size = mix(0.65, 1.45, r.y) * (1.0 - smoothstep(0.86, 1.0, g));
	NORMAL = normalize(mix(flat_up, vec3(0.0, 1.0, 0.0), 0.55));
	VERTEX = pos + along * VERTEX.x * size + across * VERTEX.z * size + flat_up * VERTEX.y * size;
	v_color = mix(vec3(0.86, 0.62, 0.24), vec3(0.62, 0.40, 0.13), q.x) * mix(0.85, 1.15, r.z);
}

void fragment() {
	ALBEDO = v_color * mix(0.80, 1.12, UV.x);
	ROUGHNESS = 1.0;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
