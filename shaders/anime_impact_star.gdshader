shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Drawn impact of a blow: a jagged star that flares up and flies apart into shards, or a thin shock ring.
// UV = the square, its x axis lies along the cut. COLOR.rgb = tint (linear), COLOR.a = strength
// UV2.x = progress from 0 to 1, UV2.y = random seed of the star, below 0 for the ring

uniform float core_energy : hint_range(0.0, 8.0, 0.05) = 3.0;
uniform float cover : hint_range(0.0, 1.0, 0.01) = 0.70;
uniform float ray_count : hint_range(5.0, 24.0, 1.0) = 15.0;
uniform float ray_width : hint_range(0.01, 0.3, 0.005) = 0.085;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

// Noise that closes on itself after a whole turn is not needed: the seam lies under the star.
float ring_noise(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(hash11(i + 17.0), hash11(i + 18.0), f * f * (3.0 - 2.0 * f));
}

// One spike with straight edges, from the middle outwards. Above 0 inside it.
// When it opens (0 to 1) it lets go of the middle and becomes a shard that shrinks towards its tip.
float spike(vec2 p, float ang, float reach, float width, float open) {
	vec2 d = vec2(cos(ang), sin(ang));
	float along = dot(p, d);
	float across = abs(p.x * d.y - p.y * d.x);
	float start = reach * open;
	float inner = mix(1.0, (along - start) / (0.35 * (reach - start) + 0.001), smoothstep(0.0, 0.12, open));
	return along > 0.0 ? width * min(1.0 - along / reach, inner) - across : -1.0;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float turn = r > 1e-5 ? atan(p.y, p.x) / TAU + 0.5 : 0.5;
	float t = clamp(UV2.x, 0.0, 1.0);
	float a = 0.0;
	float hot = 0.0;
	if (UV2.y < 0.0) {
		// Ring: runs outwards, gets thinner and breaks into brush strokes.
		float swirl = ring_noise(turn * 9.0 - UV2.y * 7.0) * 0.6 + ring_noise(turn * 23.0 + UV2.y * 3.0) * 0.4;
		float radius = mix(0.22, 0.93, 1.0 - pow(1.0 - t, 2.4)) * mix(0.955, 1.0, swirl);
		float thick = mix(0.085, 0.012, pow(t, 0.6)) * mix(0.35, 1.25, swirl);
		float d = (radius - r) / thick;
		// Sharp on the outside, soft on the inside
		float band = smoothstep(-0.25, 0.10, d) * (1.0 - smoothstep(0.35, 2.4, d));
		float torn = smoothstep(t * 0.95 - 0.10, t * 0.95 + 0.12, swirl);
		a = band * torn * (1.0 - t) * 0.85;
		hot = smoothstep(-0.10, 0.10, d) * (1.0 - smoothstep(0.15, 0.80, d)) * (1.0 - t);
	} else {
		float grow = mix(0.70, 1.0, smoothstep(0.0, 0.40, t));
		float thin = mix(1.0, 0.55, smoothstep(0.20, 1.0, t));
		// Every ray lets go at its own moment, so the hole in the middle never looks like a disc.
		float open = smoothstep(0.16, 1.0, t);
		float cell = floor(turn * ray_count);
		float best = -1.0;
		for (int i = -1; i <= 1; i++) {
			float id = mod(cell + float(i), ray_count);
			float h1 = hash11(id * 3.7 + UV2.y * 91.7 + 1.3);
			float h2 = hash11(id * 9.1 + UV2.y * 47.3 + 5.9);
			float ray_ang = ((id + 0.5 + (h1 - 0.5) * 0.7) / ray_count - 0.5) * TAU;
			best = max(best, spike(p, ray_ang, mix(0.30, 0.78, h2 * h2) * grow, ray_width * mix(0.55, 1.15, h1) * thin, pow(open, mix(0.55, 1.2, h1))));
		}
		// Two long blades of light along the cut
		best = max(best, spike(p, 0.0, 0.98 * grow, ray_width * 1.15 * thin, open));
		best = max(best, spike(p, PI, 0.90 * grow, ray_width * 1.15 * thin, open));
		float edge = best / ray_width;
		a = smoothstep(0.0, 0.16, edge);
		hot = smoothstep(0.14, 0.42, edge) * (1.0 - t * 0.5);
		float heart = (1.0 - smoothstep(0.09, 0.16, r)) * (1.0 - smoothstep(0.08, 0.26, t));
		a = max(a, heart);
		hot = max(hot, heart);
		a *= 1.0 - smoothstep(0.80, 1.0, t);
	}
	a *= COLOR.a;
	vec3 col = mix(COLOR.rgb * 1.35, mix(COLOR.rgb, vec3(1.0, 0.985, 0.95), 0.9) * core_energy, hot);
	ALBEDO = col * a;
	ALPHA = a * cover;
}
