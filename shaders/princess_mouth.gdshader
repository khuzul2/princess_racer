shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

// The inside of the princess's mouth as it is drawn in an anime: clean teeth, dark red behind them, a soft tongue.
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_disable; // base_princess_F00_000_00_FaceMouth_00.png
uniform vec3 teeth : source_color = vec3(1.0, 0.985, 0.97);
uniform vec3 deep_red : source_color = vec3(0.36, 0.13, 0.14);
uniform vec3 tongue : source_color = vec3(0.90, 0.46, 0.45);
uniform float gritted : hint_range(0.0, 1.0) = 0.0; // fine lines between the teeth

void fragment() {
	vec3 col = texture(paint, UV).rgb;
	if (UV.x < 0.42 && UV.y < 0.5) {
		// U runs along the teeth from the middle to the back, V around the row: root 0.02 or 0.48, biting edge 0.117 or 0.38
		float from_root = UV.y < 0.25 ? smoothstep(0.02, 0.075, UV.y) : 1.0 - smoothstep(0.425, 0.48, UV.y);
		col = teeth * mix(vec3(0.70, 0.66, 0.72), vec3(1.0), from_root) * mix(1.7, 1.15, smoothstep(0.05, 0.30, UV.x));
		float tooth = (UV.x - 0.018) / 0.046;
		float beside = abs(tooth - round(tooth));
		float soft = clamp(fwidth(tooth), 0.02, 0.5);
		col *= mix(1.0, mix(0.52, 1.0, smoothstep(0.045, 0.045 + soft, beside)), gritted * (1.0 - smoothstep(0.25, 0.6, soft)));
	} else if (UV.y < 0.5) {
		col = mix(deep_red, tongue, smoothstep(0.02, 0.60, dot(col, vec3(0.5, 0.35, 0.15))));
	} else {
		col = deep_red * mix(0.55, 1.15, smoothstep(0.62, 0.95, UV.y));
	}
	ALBEDO = col;
}
