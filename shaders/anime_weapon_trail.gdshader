shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Light arc behind a swung weapon (built by weapon_trail_3d.gd from the real path of the blade).
// UV.x  = age, 0 at the blade and 1 where the arc has faded
// UV.y  = position along the blade, 0 at the inner end and 1 at the tip
// UV2.x = distance that the tip has travelled in metres, so that brush marks stay where they were drawn
// UV2.y = strength of the swing at that moment

uniform vec4 core_color : source_color = vec4(1.0, 0.98, 0.93, 1.0);
uniform vec4 body_color : source_color = vec4(1.0, 0.66, 0.24, 1.0);
uniform float core_energy : hint_range(0.0, 8.0, 0.05) = 2.4;
uniform float body_energy : hint_range(0.0, 4.0, 0.05) = 1.45;
uniform float opacity : hint_range(0.0, 1.0, 0.01) = 1.0;
// How much of the arc covers what is behind it. The rest only adds light, which gets lost on a bright sky.
uniform float cover : hint_range(0.0, 1.0, 0.01) = 0.86;
// Widest point of the crescent: how far down the blade it reaches there.
uniform float inner_reach : hint_range(0.0, 0.95, 0.01) = 0.20;
// Where the real blade ends. The light starts there and spreads outwards behind the blade.
uniform float blade_end : hint_range(0.1, 1.0, 0.01) = 1.0;
// Where the white edge begins.
uniform float rim_start : hint_range(0.5, 0.99, 0.005) = 0.84;
uniform float seed = 0.0;
// Fades out in front of the lens, so that a wide swing never covers the screen.
uniform float near_fade_begin_m = 1.0;
uniform float near_fade_end_m = 2.8;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y);
}

void fragment() {
	float age = clamp(UV.x, 0.0, 1.0);
	float v = UV.y / mix(blade_end, 1.0, smoothstep(0.0, 0.30, age));

	// Crescent: pointed at the blade, widest just behind it, then only the path of the tip.
	float swell = mix(0.38, 1.0, smoothstep(0.0, 0.20, age));
	float width = (1.0 - inner_reach) * swell * (1.0 - pow(age, 0.62)) + 0.085;
	float across = clamp((v - (1.0 - width)) / width, 0.0, 1.0);
	float shape = smoothstep(0.0, 0.62, across) * (1.0 - smoothstep(0.975, 1.0, v));

	// Brush marks along the motion. They open into gaps as the arc gets older.
	float brush = value_noise(vec2(v * 30.0 + seed, UV2.x * 0.55)) * 0.62 + value_noise(vec2(v * 84.0 - seed, UV2.x * 1.3)) * 0.38;
	float gaps = smoothstep(age * 1.12 - 0.16, age * 1.12 + 0.12, brush);

	float rim = smoothstep(rim_start, mix(rim_start, 1.0, 0.78), v) * (1.0 - age * 0.65);
	float head = pow(1.0 - age, 6.0) * smoothstep(0.35, 0.95, across);
	float hot = clamp(rim * 0.95 + head * 0.55, 0.0, 1.0);
	hot *= hot;

	vec3 col = mix(body_color.rgb * body_energy, core_color.rgb * core_energy, hot);
	float a = shape * gaps * mix(0.62, 1.0, hot) * (1.0 - smoothstep(0.78, 1.0, age)) * clamp(UV2.y, 0.0, 1.0) * opacity;
	a *= smoothstep(near_fade_begin_m, near_fade_end_m, -VERTEX.z);

	ALBEDO = col * a;
	ALPHA = a * cover;
}
