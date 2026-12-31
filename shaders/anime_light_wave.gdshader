shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Wave, ring or comet of light for a full charge (finisher_vfx_3d.gd). The mesh is a plain grid, its shape comes from the
// uniforms. UV.x = along the crest, UV.y = 0 at the torn tail and 1 at the crest or the nose.
// The wave runs towards -Z, the middle of its crest and the nose of the comet lie in the origin.

uniform int shape : hint_range(0, 2) = 0; // 0 = wave, 1 = ring, 2 = comet
uniform vec4 crest_color : source_color = vec4(1.0, 0.97, 0.90, 1.0);
uniform vec4 body_color : source_color = vec4(1.0, 0.26, 0.48, 1.0);
uniform vec4 tail_color : source_color = vec4(0.46, 0.22, 0.95, 1.0);
uniform float crest_energy : hint_range(0.0, 8.0, 0.05) = 3.2;
uniform float body_energy : hint_range(0.0, 4.0, 0.05) = 1.15;
uniform float cover : hint_range(0.0, 1.0, 0.01) = 0.90;
uniform float strength : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float radius_m = 3.0;
uniform float spread_rad = 2.1;
uniform float height_m = 1.5;
uniform float length_m = 2.6;
// 0 when it starts, 1 when it has faded
uniform float age : hint_range(0.0, 1.0, 0.001) = 0.0;
// Way that it has gone, so that the brush marks stay behind it.
uniform float travelled_m = 0.0;
uniform float seed = 0.0;
uniform float near_fade_begin_m = 0.7;
uniform float near_fade_end_m = 2.4;

varying float v_taper;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Closes on itself after `period` cells along x, so that a ring has no seam.
float wrapped_noise(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, period);
	float x1 = mod(i.x + 1.0, period);
	return mix(
		mix(hash21(vec2(x0, i.y)), hash21(vec2(x1, i.y)), f.x),
		mix(hash21(vec2(x0, i.y + 1.0)), hash21(vec2(x1, i.y + 1.0)), f.x),
		f.y);
}

void vertex() {
	float u = UV.x;
	float back = 1.0 - UV.y;
	v_taper = 1.0;
	if (shape == 2) {
		float a = u * TAU;
		float r = radius_m * pow(back, 0.52) * (1.0 - 0.45 * back * back);
		VERTEX = vec3(cos(a) * r, sin(a) * r, back * length_m);
		float widens = radius_m / max(length_m, 0.01) * (0.52 * pow(max(back, 0.004), -0.48) * (1.0 - 0.45 * back * back) - 0.9 * pow(back, 1.52));
		NORMAL = normalize(vec3(cos(a), sin(a), -widens));
	} else {
		float a = (u - 0.5) * spread_rad;
		if (shape == 0) {
			v_taper = pow(max(cos((u - 0.5) * PI), 0.0), 0.62);
		}
		// Hollow like a breaking wave: flat at the tail, steep below the crest, which leans forward.
		float r = radius_m - length_m * v_taper * (pow(back, 0.85) - 0.10 * smoothstep(0.80, 1.0, UV.y));
		float h = height_m * v_taper * pow(UV.y, 2.1) + 0.05;
		VERTEX = vec3(sin(a) * r, h, -cos(a) * r);
		if (shape == 0) {
			VERTEX.z += radius_m;
		}
	}
}

void fragment() {
	float v = UV.y;
	float back = 1.0 - v;
	float cells = shape == 1 ? 40.0 : (shape == 2 ? 14.0 : 26.0);
	float flow = travelled_m * (shape == 2 ? 0.55 : 0.30);
	// Long strokes that start at the crest and are torn at the tail
	float broad = wrapped_noise(vec2(UV.x * cells + seed, back * 2.0 - flow), cells);
	float fine = wrapped_noise(vec2(UV.x * cells * 3.0 + seed * 3.1, back * 4.5 - flow * 2.2), cells * 3.0);
	float brush = broad * 0.60 + fine * 0.40;
	float worn = back * 0.80 + age * 0.75 - 0.12;
	float torn = smoothstep(worn - 0.10, worn + 0.13, brush);

	float crest = smoothstep(0.90, 0.98, v + (brush - 0.5) * 0.09);
	float line = (1.0 - smoothstep(0.0, 0.055, abs(v - 0.74 - (broad - 0.5) * 0.10))) * 0.65;
	float hot = clamp(crest + line, 0.0, 1.0) * (1.0 - age * 0.55);
	if (shape == 2) {
		// The outline of the comet is bright and one looks through its middle.
		float rim = pow(max(1.0 - abs(dot(normalize(NORMAL), VIEW)), 0.0), 1.6);
		torn *= mix(0.30, 1.0, rim) + crest * 0.6;
		hot = clamp(hot + rim * 0.30 * v, 0.0, 1.0);
	}

	// Bright and dark strokes side by side make it look painted.
	float stroke = smoothstep(0.30, 0.72, fine * 0.55 + broad * 0.45);
	vec3 body = mix(tail_color.rgb, body_color.rgb, smoothstep(0.05, 0.60, v) * mix(0.45, 1.0, stroke)) * body_energy * mix(0.80, 1.35, stroke);
	vec3 col = mix(body, crest_color.rgb * crest_energy, hot * hot);
	float a = clamp(torn, 0.0, 1.0) * mix(0.72, 1.0, hot) * strength * (1.0 - smoothstep(0.62, 1.0, age));
	a *= smoothstep(0.0, 0.10, v) * smoothstep(0.02, 0.22, v_taper);
	a *= smoothstep(near_fade_begin_m, near_fade_end_m, -VERTEX.z);
	ALBEDO = col * a;
	ALPHA = a * cover;
}
