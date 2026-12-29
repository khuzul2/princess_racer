class_name FlightCamera3D
extends RefCounted

# Architecture §6: Wingspan-aware 8-extremity framing helper for Flying Mounts (4.2m Pegasus .. 5.4m Sovereign Dragon).
# Uses flattering anime medium-telephoto FOV (46..57 deg) matching Princess Creator & Royal Stables cinematography.

static func compute_wingspan_dolly_and_fov(
	extremity_points_ws: PackedVector3Array,
	focus_ws: Vector3,
	base_dist_m: float,
	airspeed_mps: float,
	max_speed_mps: float,
	fov_surge_mult: float
) -> Vector2:
	var max_span_radius: float = 1.8
	for pt: Vector3 in extremity_points_ws:
		max_span_radius = maxf(max_span_radius, focus_ws.distance_to(pt))

	var spd_t: float = clampf(airspeed_mps / maxf(1.0, max_speed_mps), 0.0, 1.35)
	var target_fov: float = clampf(46.0 + spd_t * 9.5 * fov_surge_mult, 44.0, 57.5)

	# Ensure full wingspan subtends <= 68% of horizontal viewport width
	var half_fov_rad: float = deg_to_rad(target_fov * 0.5)
	var min_span_dist: float = (max_span_radius * 1.18) / maxf(0.25, tan(half_fov_rad) * 1.55)
	var target_dist: float = maxf(base_dist_m + spd_t * 0.85, min_span_dist)
	return Vector2(target_dist, target_fov)
