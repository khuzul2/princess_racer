shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled, alpha_to_coverage;

// Ivy, vines and wisteria on walls: the painted picture in its own colours, darker and bluer in the shade, never black.
#include "res://shaders/painted_look.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 part = vec4(0.5, 0.5, 0.5, 0.5); // place and size of the picture in the atlas

const float CUT = 0.38;

varying vec3 v_paint;

void vertex() {
	VERTEX.x += sin(TIME * 1.1 + MODEL_MATRIX[3].x * 1.7 + UV.y * 2.0) * 0.035 * UV.y * UV.y;
}

void fragment() {
	vec2 uv = part.xy + UV * part.zw;
	vec4 s = texture(atlas, uv);
	vec2 px = uv * vec2(textureSize(atlas, 0));
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	ALPHA = clamp(s.a * (1.0 + 0.22 * mip), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = CUT;
	ALPHA_ANTIALIASING_EDGE = CUT;
	ALPHA_TEXTURE_COORDINATE = px;
	// lift the dark leaves of this picture: it was painted for a much brighter light
	float l = max(dot(s.rgb, vec3(0.2126, 0.7152, 0.0722)), 0.0005);
	v_paint = s.rgb * pow(l, -0.38) * 0.92;
	ALBEDO = vec3(1.0);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = ATTENUATION * (0.55 + 0.45 * abs(dot(NORMAL, LIGHT)));
		vec3 c = mix(v_paint * vec3(0.40, 0.50, 0.70) * mood_shade, v_paint * 1.15 * mood_sun, lit);
		DIFFUSE_LIGHT += light_for_picture(c);
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * v_paint * 0.2;
	}
}
