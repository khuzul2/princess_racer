// Random numbers for paint. The soft noise takes the values at its grid points from a small picture: calculated ones came
// out differently on both sides of a grid line on some graphics cards, and straight edges ran across the meadow.

uniform sampler2D paint_grid : filter_nearest, repeat_enable, hint_default_black; // 64 x 64 random values

// One random number for a place. The same place has to reach it in the same way in every pixel: whole cells as ivec2.
float paint_hash(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

// Soft random patches between 0 and 1, one per unit.
float paint_noise(vec2 p) {
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 corners = textureGather(paint_grid, (floor(p) + 1.0) / 64.0); // (0,1), (1,1), (1,0), (0,0)
	vec2 row = mix(corners.wx, corners.zy, f.x);
	return mix(row.x, row.y, f.y);
}
