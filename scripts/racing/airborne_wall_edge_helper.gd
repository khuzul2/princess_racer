class_name AirborneWallEdgeHelper
extends RefCounted

## Prevents an airborne CharacterBody3D capsule's lower hemisphere from riding up
## over or snagging as a false floor on the sharp top edge of a vertical wall face
## when its feet are still below the wall top. Walkable ramps, slopes, terrain, and
## landings where the feet are already at or above the edge are left untouched.

const FEET_CLEAR_EPS_M: float = 0.015
const LOWER_HEMI_MAX_M: float = 0.62
const FACE_PROBE_DROP_M: float = 0.05
const FACE_PROBE_OUT_M: float = 0.30
const FACE_PROBE_IN_M: float = 0.20
const CAPSULE_CLEAR_RADIUS_M: float = 0.57
const MIN_SEPARATE_PUSH_M: float = 0.02
const MAX_SEPARATE_PUSH_M: float = 0.08


## Inspects slide collisions right after move_and_slide() while airborne.
## If a lower-hemisphere contact lifted the body or snagged on a vertical wall's
## top edge above the feet, undoes the lift, separates slightly from the wall face,
## strips into-wall planar velocity, and re-slides cleanly under gravity (with
## floor_snap_length temporarily disabled so a false on_floor flag cannot re-snap).
## Returns the horizontal wall normal when moving into the wall so wall-glance can
## deflect the mount; otherwise returns Vector3.ZERO.
static func resolve_wall_edge_contact(
	body: CharacterBody3D,
	pre_xf: Transform3D,
	pre_vel: Vector3,
	delta: float
) -> Vector3:
	if body == null or not body.is_inside_tree() or body.get_world_3d() == null:
		return Vector3.ZERO
	var col_count: int = body.get_slide_collision_count()
	if col_count == 0:
		return Vector3.ZERO

	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	if space == null:
		return Vector3.ZERO

	var pre_planar: Vector3 = Vector3(pre_vel.x, 0.0, pre_vel.z)
	var planar_len_sq: float = pre_planar.length_squared()
	var move_dir: Vector3 = (pre_planar / sqrt(planar_len_sq)) if planar_len_sq >= 1e-4 else Vector3.ZERO

	var wall_ny_thresh: float = cos(body.floor_max_angle) - 0.02
	var max_ballistic_y: float = pre_xf.origin.y + maxf(0.0, pre_vel.y) * delta
	var rid: RID = body.get_rid()
	var mask: int = body.collision_mask

	var blocked_normals: Array[Vector3] = []
	var push_normal: Vector3 = Vector3.ZERO
	var max_push_needed: float = 0.0
	var glance_wall_n: Vector3 = Vector3.ZERO
	var worst_dot: float = -0.05

	for i: int in range(col_count):
		var col: KinematicCollision3D = body.get_slide_collision(i)
		if col == null or (col.get_collider() is CharacterBody3D):
			continue
		var n: Vector3 = col.get_normal()
		# Pure vertical walls (n.y <= 0.05) and ceilings (n.y < 0) do not lift the capsule.
		if n.y <= 0.05:
			continue

		var cp: Vector3 = col.get_position()
		# Feet already at or above the edge (clearing wall or landing on platform): pass normally.
		if cp.y <= max_ballistic_y + FEET_CLEAR_EPS_M:
			continue
		if cp.y > max_ballistic_y + LOWER_HEMI_MAX_M:
			continue

		var hn: Vector3 = Vector3(n.x, 0.0, n.z)
		var has_hn: bool = hn.length_squared() >= 1e-4
		if has_hn:
			hn = hn.normalized()

		# Probe horizontally just below the contact edge to confirm a steep vertical wall face.
		# Walkable ramps, jump ramps, brook slopes, and terrain have face_n.y >= wall_ny_thresh.
		var probe_y: float = cp.y - FACE_PROBE_DROP_M
		var ray_from: Vector3
		var ray_to: Vector3
		if has_hn:
			ray_from = Vector3(cp.x, probe_y, cp.z) + hn * FACE_PROBE_OUT_M
			ray_to = Vector3(cp.x, probe_y, cp.z) - hn * FACE_PROBE_IN_M
		elif move_dir.length_squared() > 0.5:
			ray_from = Vector3(pre_xf.origin.x, probe_y, pre_xf.origin.z)
			ray_to = Vector3(cp.x, probe_y, cp.z) + move_dir * FACE_PROBE_IN_M
		else:
			continue

		if ray_from.distance_squared_to(ray_to) < 1e-6:
			continue

		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_from, ray_to)
		q.exclude = [rid]
		q.collision_mask = mask
		q.collide_with_areas = false
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty() or (hit.get("collider") is CharacterBody3D):
			continue

		var face_n: Vector3 = hit["normal"] as Vector3
		if face_n.y >= wall_ny_thresh:
			continue

		var face_hn: Vector3 = Vector3(face_n.x, 0.0, face_n.z)
		if face_hn.length_squared() < 1e-4:
			continue
		face_hn = face_hn.normalized()

		var hit_pos: Vector3 = hit["position"] as Vector3
		var dist_from_wall: float = (pre_xf.origin - hit_pos).dot(face_hn)
		var push_needed: float = clampf(CAPSULE_CLEAR_RADIUS_M - dist_from_wall, MIN_SEPARATE_PUSH_M, MAX_SEPARATE_PUSH_M)
		if push_needed > max_push_needed:
			max_push_needed = push_needed
			push_normal = face_hn

		blocked_normals.append(face_hn)
		var d: float = pre_planar.dot(face_hn)
		if d < worst_dot:
			worst_dot = d
			glance_wall_n = face_hn

	if blocked_normals.is_empty():
		return Vector3.ZERO

	# Undo the bogus upward edge-ride, glide outward off the wall top edge so the widening
	# lower hemisphere cannot snag as a false floor while descending, and re-slide under gravity.
	body.global_transform = pre_xf
	if push_normal.length_squared() > 0.5 and max_push_needed > 0.0:
		body.move_and_collide(push_normal * max_push_needed)

	var blocked_planar: Vector3 = pre_planar
	for wn: Vector3 in blocked_normals:
		var into: float = blocked_planar.dot(wn)
		if into < 0.0:
			blocked_planar -= wn * into

	var saved_snap: float = body.floor_snap_length
	body.floor_snap_length = 0.0
	body.velocity = Vector3(blocked_planar.x, pre_vel.y, blocked_planar.z)
	body.move_and_slide()
	body.floor_snap_length = saved_snap

	if body.global_position.y > max_ballistic_y + 0.005:
		body.global_position.y = max_ballistic_y
		body.velocity.y = minf(body.velocity.y, pre_vel.y)

	return glance_wall_n
