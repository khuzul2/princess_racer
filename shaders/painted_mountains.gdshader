shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_opaque, shadows_disabled;

// A painted mountain range on a ring around the valley, mirrored from piece to piece so that it has no seam.
// Its hard edge belongs to the solid world, so the paint strokes of the distance reach it and soften it.
#include "res://shaders/painted_look.gdshaderinc"

uniform sampler2D range_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float copies = 8.0; // an even number closes the ring
uniform float turn = 0.0;
uniform vec3 air_color = vec3(0.319, 0.571, 0.888); // the colour of the air in front of it on the picture, linear
uniform float air_amount = 0.0;
uniform float air_foot = 0.0; // more air at the foot
uniform float evening = 0.0; // 0 by day to 1 at night, when the air hides more of the range

void fragment() {
	float phase = fract(UV.x + turn) * copies;
	vec2 at = vec2(clamp(1.0 - abs(mod(phase, 2.0) - 1.0), 0.002, 0.998), UV.y);
	vec2 dx = dFdx(UV) * vec2(copies, 1.0);
	vec2 dy = dFdy(UV) * vec2(copies, 1.0);
	vec4 p = textureGrad(range_tex, at, dx, dy);
	ALPHA = step(0.5, p.a); // nothing in between: the paint strokes take only what has alpha 1
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec3 rock = mix(p.rgb, vec3(dot(p.rgb, vec3(0.3, 0.6, 0.1))), 0.6 * evening) * mood_sun; // the paint is blue for a clear day
	float air = air_amount + 0.45 * evening + air_foot * smoothstep(0.35, 0.95, UV.y);
	ALBEDO = light_for_picture(mix(rock, air_color, clamp(air, 0.0, 1.0)));
}
