// Architecture §3.2: Opaque-Pass Screen-Space IGN Sightline Cutaway
// Dissolves overhead gate lintels, paddock roof eaves, stone arches & tree crowns cleanly
// inside the tapered capsule between CAMERA_POSITION_WORLD and the active player focus
// without transparent-pass sorting overhead or stencil conflicts.

uniform bool enable_sightline_cutaway = true;
uniform vec3 sightline_focus_ws = vec3(0.0, -999.0, 0.0);
uniform float sightline_capsule_radius : hint_range(0.25, 2.80, 0.05) = 1.05;
uniform float sightline_near_cam_fade : hint_range(0.40, 3.00, 0.05) = 1.55;

float eval_ign_dither(vec2 frag_xy) {
	return fract(52.9829189 * fract(dot(frag_xy, vec2(0.06711056, 0.00583715))));
}

bool should_discard_sightline(vec3 world_pos, vec3 cam_pos_ws, vec2 frag_xy) {
	if (!enable_sightline_cutaway) {
		return false;
	}
	float cam_dist = distance(world_pos, cam_pos_ws);
	float near_alpha = smoothstep(0.45, sightline_near_cam_fade, cam_dist);

	float cap_alpha = 1.0;
	if (sightline_focus_ws.y > -500.0) {
		vec3 ab = sightline_focus_ws - cam_pos_ws;
		float ab_len = length(ab);
		if (ab_len > 0.35) {
			vec3 ab_dir = ab / ab_len;
			float proj = dot(world_pos - cam_pos_ws, ab_dir);
			if (proj > 0.25 && proj < ab_len - 0.55) {
				vec3 closest = cam_pos_ws + ab_dir * proj;
				float radial_d = distance(world_pos, closest);
				float t_along = clamp(proj / ab_len, 0.0, 1.0);
				float eff_r = sightline_capsule_radius * mix(0.65, 1.0, t_along);
				cap_alpha = smoothstep(eff_r * 0.42, eff_r, radial_d);
			}
		}
	}

	float vis = min(near_alpha, cap_alpha);
	if (vis >= 0.995) {
		return false;
	}
	return vis < eval_ign_dither(frag_xy);
}
