shader_type spatial;
render_mode depth_draw_opaque, unshaded;

// Woods on the hills behind the valley, up to the foot of the painted mountains: tufts of crowns in three greens that
// turn bluer with the distance, or into the colour of the evening air.
#include "res://shaders/painted_look.gdshaderinc"
#include "res://shaders/painted_noise.gdshaderinc"

uniform vec3 air_color = vec3(0.319, 0.571, 0.888); // as in painted_mountains.gdshader
uniform float evening = 0.0;

varying vec3 v_place;

void vertex() {
	v_place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float away = distance(v_place, CAMERA_POSITION_WORLD);
	float tuft = paint_noise(v_place.xz * 0.10) * 0.6 + paint_noise(v_place.xz * 0.27 + vec2(4.0, 1.0)) * 0.4;
	// from near, undergrowth between the trunks: the trees up there have to stand on something
	tuft += (paint_noise(v_place.xz * 0.80 + vec2(2.0, 7.0)) - 0.5) * 0.40 * (1.0 - smoothstep(140.0, 300.0, away));
	vec3 woods = mix(vec3(0.036, 0.135, 0.085), vec3(0.120, 0.290, 0.090), smoothstep(0.34, 0.66, tuft));
	woods = mix(woods, vec3(0.250, 0.430, 0.130), smoothstep(0.62, 0.82, tuft) * 0.7);
	vec3 air = mix(vec3(0.30, 0.50, 0.66) * mood_sun, air_color, evening);
	ALBEDO = light_for_picture(mix(woods * mood_sun, air, smoothstep(230.0, 420.0, away) * (0.45 + 0.25 * evening)));
}
