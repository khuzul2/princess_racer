// Cloth threads and sequins of the couture garments. The thread size is set in metres, not in UV units, so a bodice,
// a stocking and a strap show the same fine weave, however their UVs are laid out.

// Call these functions only where all pixels of a part run the same way (fragment(), behind uniforms): they compare neighbours.

const float COUTURE_THREADS_PER_METRE = 620.0;
const float COUTURE_SEQUINS_PER_METRE = 95.0;

// How far both UV axes run per metre of surface.
vec2 couture_uv_per_metre(vec2 uv, vec3 pos) {
	vec3 px = dFdx(pos);
	vec3 py = dFdy(pos);
	vec2 ux = dFdx(uv);
	vec2 uy = dFdy(uv);
	float a = dot(px, px);
	float b = dot(px, py);
	float c = dot(py, py);
	vec2 g = (ux * ux * c - 2.0 * ux * uy * b + uy * uy * a) / max(a * c - b * b, 1e-18);
	return sqrt(max(g, vec2(1e-4)));
}

// xy = tilt of the normal in tangent space, z = brightness of the thread, all zero once a thread is
// smaller than a few pixels. Between two thread counts the pattern blends, so no seams show.
vec3 couture_weave(vec2 uv, vec3 pos) {
	vec2 density = couture_uv_per_metre(uv, pos);
	float fade = 1.0 - smoothstep(0.14, 0.50, max(length(dFdx(pos)), length(dFdy(pos))) * COUTURE_THREADS_PER_METRE);
	if (fade < 0.01) {
		return vec3(0.0);
	}
	vec2 octave = log2(COUTURE_THREADS_PER_METRE / density);
	vec2 phase = uv * exp2(floor(octave)) * 6.2831853;
	vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(octave));
	vec2 thread = mix(sin(phase), sin(phase * 2.0), blend);
	return vec3(thread, thread.x * thread.y) * fade;
}

// Sequins of the starlight fabrics: one small round point at a random place in every cell of the cloth,
// each catching the light from its own side. 0..1.
float couture_sequins(vec2 uv, vec3 pos, vec3 view) {
	vec2 density = couture_uv_per_metre(uv, pos);
	vec2 cells = exp2(round(log2(COUTURE_SEQUINS_PER_METRE / density)));
	vec2 id = floor(uv * cells);
	vec3 rnd = fract(sin(vec3(dot(id, vec2(127.1, 311.7)), dot(id, vec2(269.5, 183.3)), dot(id, vec2(419.2, 371.9)))) * 43758.5453);
	vec2 off = (fract(uv * cells) - 0.22 - 0.56 * rnd.xy) / (cells * density);
	float size = mix(0.0005, 0.0012, rnd.z);
	float pixel = max(max(length(dFdx(pos)), length(dFdy(pos))), 1e-6);
	float disc = (1.0 - smoothstep(size, size + pixel, length(off))) * min(1.0, 1.6 * size / pixel);
	float turn = 0.5 + 0.5 * sin(rnd.z * 40.0 + dot(view.xy, rnd.xy * 2.0 - 1.0) * 42.0);
	return disc * smoothstep(0.30, 0.90, turn);
}
