shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// Picture effects of a full charge that landed (finisher_cut_in.gd): focus lines around the blow, one flash, and a slanted
// strip with a close-up of her eyes.

uniform sampler2D face : source_color, filter_linear, repeat_disable;
uniform vec2 screen_px = vec2(1920.0, 1080.0);
uniform vec4 tint_a : source_color = vec4(0.98, 0.32, 0.52, 1.0);
uniform vec4 tint_b : source_color = vec4(0.30, 0.09, 0.30, 1.0);
uniform vec4 line_color : source_color = vec4(1.0, 0.90, 0.62, 1.0);
uniform float flash : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float focus : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform vec2 focus_center = vec2(0.5, 0.45);
// 0 = closed, 1 = open. The strip opens from its middle line.
uniform float open : hint_range(0.0, 1.0, 0.01) = 0.0;
// Moves from the left (-1) over the middle (0) to the right (1).
uniform float slide = 0.0;
uniform float strip_y = 0.70;
uniform float strip_half_height = 0.135;
uniform float slant = -0.10;
uniform float face_height = 1.0;
uniform float time_sec = 0.0;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void fragment() {
	float aspect = screen_px.x / screen_px.y;
	vec3 col = vec3(0.0);
	float alpha = 0.0;

	// Focus lines: thin wedges from the edge of the picture towards the blow. They change twelve times a second.
	vec2 d = (UV - focus_center) * vec2(aspect, 1.0);
	float r = length(d);
	float turn = atan(d.y, d.x) / TAU + 0.5;
	float cell = floor(turn * 150.0);
	float beat = floor(time_sec * 14.0);
	float h = hash11(cell + beat * 37.0);
	float in_cell = abs(fract(turn * 150.0) - 0.5) * 2.0;
	float start = mix(0.46, 0.95, hash11(cell * 3.1 + beat * 11.0));
	float wedge = smoothstep(start, start + 0.55, r);
	float ray = step(0.52, h) * (1.0 - smoothstep(wedge * 0.55, wedge, in_cell)) * step(0.001, wedge);
	float lines = ray * focus * 0.80;
	col = mix(col, vec3(1.0, 0.985, 0.95) * lines, 1.0);
	alpha = lines;

	// Strip
	float y = UV.y - strip_y - (UV.x - 0.5) * slant;
	float half_h = strip_half_height * open;
	float px = 1.0 / screen_px.y;
	float inside = 1.0 - smoothstep(half_h - px, half_h + px, abs(y));
	if (open > 0.001) {
		// Fast streaks behind her
		float row = floor((y / strip_half_height * 0.5 + 0.5) * 34.0);
		float speed = mix(2.2, 5.0, hash11(row * 5.3));
		float streak = fract(UV.x * mix(0.5, 1.2, hash11(row * 1.7)) - time_sec * speed + hash11(row) * 9.0);
		float bright = smoothstep(0.55, 1.0, streak) * step(0.45, hash11(row * 2.9));
		vec3 back = mix(tint_b.rgb, tint_a.rgb, smoothstep(-0.9, 0.9, y / strip_half_height + (UV.x - 0.5) * 0.9));
		back = mix(back, vec3(1.0, 0.93, 0.90), bright * 0.55);
		vec2 f_size = vec2(face_height * strip_half_height * 2.0 * float(textureSize(face, 0).x) / float(textureSize(face, 0).y) / aspect, face_height * strip_half_height * 2.0);
		vec2 f = vec2((UV.x - 0.5 - slide * 0.75) / f_size.x + 0.5, y / f_size.y + 0.5);
		vec4 her = vec4(0.0);
		if (f.x > 0.0 && f.x < 1.0 && f.y > 0.0 && f.y < 1.0) {
			her = texture(face, f);
			// Her hair flies out of the picture without a hard edge.
			her.a *= smoothstep(0.0, 0.16, f.x) * (1.0 - smoothstep(0.84, 1.0, f.x));
		}
		vec3 strip = mix(back, her.rgb, clamp(her.a, 0.0, 1.0));
		// Bright edges, the upper one thicker towards the right and the lower one towards the left
		float edge_w = mix(3.0, 9.0, y < 0.0 ? UV.x : 1.0 - UV.x) * px;
		float edge = smoothstep(half_h - edge_w - px, half_h - edge_w + px, abs(y));
		strip = mix(strip, line_color.rgb, edge);
		col = mix(col, strip, inside);
		alpha = mix(alpha, 1.0, inside);
		// Soft dark seam outside, so that the strip stands out from a bright yard
		float seam = (1.0 - smoothstep(half_h, half_h + 0.022, abs(y))) * (1.0 - inside) * 0.45 * open;
		col *= 1.0 - seam;
		alpha = alpha + seam * (1.0 - alpha);
	}
	col = mix(col, vec3(1.0, 0.96, 0.95), flash);
	alpha = mix(alpha, 1.0, flash);
	COLOR = vec4(col, alpha);
}
