// A skirt of several layers on the saddle. Without this the horse pushes all of them onto one surface, and they flicker.

group_uniforms MountedLayers;
// How far the layers keep their order: 0 = off
uniform float mounted_layer_share : hint_range(0.0, 1.0, 0.01) = 0.0;
group_uniforms;

// How much further out a point has to lie. depth: below the cloth grid (CUSTOM0.w). a, b: the middle line of the horse's body.
// Both sides of a thin cloth have nearly the same depth, so the inner one goes a little lower.
float mounted_layer_offset(float depth, vec3 world_pos, vec3 world_normal, vec3 a, vec3 b) {
	if (mounted_layer_share <= 0.0) {
		return 0.0;
	}
	vec3 ab = b - a;
	vec3 outwards = world_pos - a - ab * clamp(dot(world_pos - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
	float inner_side = step(dot(world_normal, outwards), 0.0);
	return mounted_layer_share * (clamp(0.018 - 0.4 * depth, 0.002, 0.048) - 0.002 * inner_side);
}
