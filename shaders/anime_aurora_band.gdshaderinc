// Cloth and metal of the set Aurora. Both switches are off for every other garment.
// A point of the cloth lies somewhere in a band of light, in the colours the player picked:
//   UV2.x  0..1  how much light there is: from the primary to the secondary colour, as on every garment
//          1..2  the light turns on around the colour circle (with the default: mint, blue, violet, pink)
//   trim weight below 0: the light bleaches the cloth, down to white at -1
// The masks of the set add the curtains of light: green = bright and dark rays, alpha (from 0.1 up) = a further turn of the colour.
uniform float aurora_band : hint_range(0.0, 1.0) = 0.0;
// 1 = white metal: takes the golden tint out of the gleam on trims and embroidery.
uniform float white_metal : hint_range(0.0, 1.0) = 0.0;

vec3 aurora_colour(vec3 cloth, vec3 light, vec3 trim_rgb, float place, float trim, vec4 mask) {
	float turn = clamp(max(place - 1.0, 0.0) + clamp((mask.a - 0.1) / 0.9, 0.0, 1.0), 0.0, 1.0) * 2.1;
	vec3 axis = vec3(0.57735);
	vec3 turned = light * cos(turn) + cross(axis, light) * sin(turn) + axis * (dot(axis, light) * (1.0 - cos(turn)));
	float rays = mix(0.30 + 1.40 * mask.g, 1.0, smoothstep(0.80, 1.0, place));
	vec3 col = mix(cloth, max(turned, vec3(0.0)), clamp(place * rays, 0.0, 1.0));
	col = mix(col, trim_rgb, clamp(trim, 0.0, 1.0));
	return mix(col, vec3(1.0), clamp(-trim, 0.0, 1.0));
}

// The light from behind is blue on this cloth. A white one would bleach the night blue of a wide skirt.
vec3 aurora_rim(vec3 rim) {
	return mix(rim, rim * vec3(0.30, 0.44, 0.74), aurora_band);
}

vec3 metal_gleam(vec3 gold) {
	return mix(gold, vec3(0.94, 0.96, 1.0), white_metal);
}
