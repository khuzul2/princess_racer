shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled, world_vertex_coords;

// Lotus flowers of paper with a candle inside, see scripts/racing/lotus_lanterns.gd. By day they are cream and rose, in
// the evening the candle shines through the petals.
// UV: across a petal, and from its foot to its tip. COLOR.r: 0 outer petals to 1 inner ones. COLOR.g: 1 the leaf that
// carries them. COLOR.b: 1 the flame.
#include "res://shaders/painted_look.gdshaderinc"

uniform float evening = 0.0; // 0 by day to 1 at night

const vec3 CREAM = vec3(0.930, 0.800, 0.580); // colours on the finished picture (linear)
const vec3 PEACH = vec3(0.900, 0.560, 0.470);
const vec3 ROSE = vec3(0.780, 0.235, 0.330);
const vec3 LEAF = vec3(0.090, 0.250, 0.085);
const vec3 LEAF_RIM = vec3(0.200, 0.400, 0.110);
const vec3 CANDLE = vec3(0.970, 0.690, 0.270);
const vec3 FLAME = vec3(0.970, 0.930, 0.720);

varying vec3 pic;
varying float glow;
varying vec3 v_from_flame;

void vertex() {
	vec3 middle = MODEL_MATRIX[3].xyz;
	vec3 p = VERTEX - middle;
	v_from_flame = p - vec3(0.0, 0.15, 0.0);
	float own = middle.x * 3.1 + middle.z;
	float turn = sin(TIME * 0.17 + own) * 0.7;
	mat3 turned = mat3(vec3(cos(turn), 0.0, sin(turn)), vec3(0.0, 1.0, 0.0), vec3(-sin(turn), 0.0, cos(turn)));
	p = turned * p;
	NORMAL = turned * NORMAL;
	float phase = middle.x * 1.1 + middle.z * 0.9 + TIME * 2.0; // the waves of anime_brook_water.gdshader
	p.y += sin(phase) * 0.016 + dot(p.xz, vec2(1.1, 0.9)) * cos(phase) * 0.05;
	VERTEX = middle + p;
	float flicker = 0.93 + 0.05 * sin(TIME * 7.3 + own) + 0.03 * sin(TIME * 12.7 + own * 2.0);
	glow = mix(0.20, 1.0, evening) * flicker;
}

void fragment() {
	float rim = smoothstep(0.72, 0.98, abs(UV.x * 2.0 - 1.0));
	float veins = 0.5 + 0.5 * sin(UV.x * 34.0);
	pic = mix(CREAM, PEACH, smoothstep(0.05, 0.60, UV.y));
	pic = mix(pic, ROSE, smoothstep(0.50, 1.02, UV.y + 0.10 * veins) * mix(1.0, 0.72, COLOR.r));
	pic *= 1.0 - 0.09 * veins * (1.0 - rim);
	pic = mix(pic, CREAM, rim * 0.45);
	float through = exp(-length(v_from_flame) * mix(9.0, 4.4, evening)) * 1.9;
	if (COLOR.g > 0.5) {
		pic = mix(LEAF, LEAF_RIM, smoothstep(0.55, 1.0, UV.y) + 0.35 * step(0.86, fract(UV.x * 9.0)));
		through *= 0.5;
	}
	through = clamp(through * glow, 0.0, 0.92);
	vec3 shine = mix(pic * vec3(1.05, 0.62, 0.34), CANDLE, smoothstep(0.15, 0.80, through));
	if (COLOR.b > 0.5) {
		through = 1.0;
		shine = FLAME;
	}
	EMISSION = light_for_picture(shine) * through * (1.0 + 0.8 * COLOR.b);
	pic *= 1.0 - through;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = vec3(1.0);
	ROUGHNESS = 1.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = ATTENUATION * smoothstep(-0.45, 0.75, dot(NORMAL, LIGHT)); // paper lets some light through
		DIFFUSE_LIGHT += light_for_picture(pic * mix(mood_shade * vec3(0.52, 0.58, 0.78), mood_sun, lit));
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * pic * 0.20;
	}
}
