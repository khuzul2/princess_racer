// The princess's hair in the default drawing style, painted as in an anime film: the colours picked in the character creator
// arrive on the screen, and light from behind draws an edge in a lighter tone of the hair itself, not in white.
#include "res://shaders/film_curve.gdshaderinc"

uniform bool painted_hair = false;
uniform float painted_shine = 1.0; // shine on the locks; less on the scalp below them

const float CLEAR_DAY = 2.795; // how bright the sun of a clear day in the Proving Grounds is (LIGHT_COLOR)
const float DIMMEST_SUN = 0.5; // a dimmer directional light does not count, or it could take the sun's place
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
const vec3 HAIR_SHADE = vec3(0.33, 0.215, 0.27);
const vec3 STUBBLE_SHADE = vec3(0.42, 0.29, 0.28); // closer to the shade of her skin

// Every light between that warm sun and white counts as white, so the picked colours also arrive in the menus.
// Other lights tint the hair: moonlight, a sunset.
vec3 hair_mood(vec3 light) {
	float bright = dot(light, LUMA);
	vec3 tint = light / max(bright, 0.0001);
	tint /= clamp(tint, vec3(1.0, 0.99, 0.706), vec3(1.133, 1.0, 1.0));
	return min(tint * bright / CLEAR_DAY, vec3(1.5));
}

// Roots darker, tips and ridges lighter, each lock in a tone of its own and darker at its sides, where the next one begins.
// lock: CUSTOM0 of the hair, x differs from lock to lock, y grows from the root to the tip; across: 0 to 1 over a lock
float hair_depth(vec3 c, vec3 root, vec3 tip, vec4 lock, float across) {
	float light = clamp(dot(c, LUMA) / max(dot(mix(root, tip, 0.5), LUMA), 0.001), 0.3, 1.5);
	float side = smoothstep(0.24, 0.50, abs(across - 0.5)) * smoothstep(0.02, 0.25, lock.y);
	return pow(light, light < 1.0 ? 0.3 : 1.0) * (1.0 + 0.11 * sin(lock.x * 5.3)) * (1.0 - 0.20 * side);
}

// How much sun comes through the thin ends of her hair when one looks towards it
float hair_glow(float along, float ndotl, float against_sun) {
	return smoothstep(0.35, 1.0, along) * smoothstep(0.0, 0.8, against_sun) * (1.0 - smoothstep(-0.2, 0.4, ndotl));
}

// Bright hair keeps some room below white, so that its shine can still be seen.
vec3 below_white(vec3 c) {
	float top = max(c.r, max(c.g, c.b));
	return top > 0.72 ? c * (0.72 + 0.18 * (1.0 - exp((0.72 - top) / 0.18))) / top : c;
}

float hair_lit(float ndotl, float attenuation, float threshold) {
	return smoothstep(threshold - 0.10, threshold + 0.10, ndotl) * smoothstep(0.20, 0.74, attenuation);
}

vec3 hair_paint(vec3 picked, float depth, vec3 in_shade, float lit, float ndotl, float ndotv, float up, float edge, float glow, vec3 light) {
	picked = max(picked, vec3(0.008, 0.0075, 0.009)); // black hair, too, shows its locks
	vec3 mood = hair_mood(light);
	// in the shade the sky gives most of the light: it has less of the sun's tint and comes from above
	vec3 dim = mix(vec3(dot(mood, LUMA)), mood, 0.4) * mix(0.80, 1.16, smoothstep(-0.5, 0.8, up));
	vec3 shade = picked * depth * in_shade * dim;
	shade = max(mix(vec3(dot(shade, LUMA)), shade, 1.08), vec3(0.0)); // green meadows around it make a brown look grey
	vec3 sunny = picked * mix(1.0, min(depth, 1.05), 0.6) * mix(0.84, 1.12, smoothstep(0.1, 0.9, ndotl)) * mood;
	float behind = smoothstep(0.66, 0.84, 1.0 - clamp(ndotv, 0.0, 1.0)) * smoothstep(-0.2, 0.5, -ndotl) * edge;
	vec3 deep = picked * mix(vec3(1.0), picked / max(max(picked.r, max(picked.g, picked.b)), 0.001), 0.5); // light that went through hair
	vec3 c = mix(shade, sunny, lit) + (picked * 0.9 + vec3(0.070, 0.046, 0.020)) * mood * behind;
	return below_white(c + deep * mood * glow * min(edge, 0.9) * 0.20);
}

vec3 hair_shine(vec3 c, vec3 picked, vec3 light, float amount) {
	picked = max(picked, vec3(0.008, 0.0075, 0.009)); // as in hair_paint()
	vec3 tone = mix(vec3(1.0), picked / max(max(picked.r, max(picked.g, picked.b)), 0.001), 0.7);
	return mix(c, c * 1.3 + tone * 0.14 * hair_mood(light), smoothstep(0.22, 0.52, amount) * 0.85 * painted_shine);
}

// The colour of shaved hair: mixed as the eye sees it, so that black hair gives grey stubble and brown hair gives brown.
vec3 stubble_paint(vec3 skin, vec3 hair, float w) {
	vec3 c = mix(sqrt(skin), sqrt(hair), w * 0.72);
	return c * c;
}

// A lamp, a flash or a second sun only adds a glow: the painting above belongs to the first sun.
vec3 hair_lamp(vec3 picked, vec3 light, float attenuation, float ndotl) {
	vec3 g = light * attenuation * (0.5 + 0.5 * ndotl) * 0.35;
	return max(picked, vec3(0.02)) * g / (vec3(1.0) + 0.5 * g);
}
