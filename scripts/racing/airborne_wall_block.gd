extends RefCounted

## Keeps an airborne mount off a wall whose top is above its feet. The rounded
## capsule would otherwise roll up over the edge and clear walls taller than the
## mount can jump (MountRules.can_clear). It acts before move_and_slide() and only
## removes speed into the wall, so slopes, stairs and landings are untouched.

const CAPSULE_RADIUS_M: float = 0.56
const GAP_M: float = 0.01
## Anything up to the walk-over height above the take-off floor is left to the capsule.
const STEP_HEIGHT_M: float = 0.33
## Faces flatter than this (ramps, banks) are not walls.
const WALL_MAX_NORMAL_Y: float = 0.35
const SIDE_OFFSETS_M: Array[float] = [0.0, -0.3, 0.3, -0.54, 0.54]


## Trims body.velocity and returns the flat normal of the blocking wall, or ZERO.
static func apply(body: CharacterBody3D, floor_y: float, delta: float) -> Vector3:
	var planar: Vector3 = Vector3(body.velocity.x, 0.0, body.velocity.z)
	if delta <= 0.0 or planar.length_squared() < 0.04 or not body.is_inside_tree():
		return Vector3.ZERO
	var dir: Vector3 = planar.normalized()
	var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
	var pos: Vector3 = body.global_position
	var probe_y: float = pos.y + 0.005
	if not is_nan(floor_y):
		# Never above the mount's own step height: it may have dropped below the take-off floor.
		probe_y = maxf(probe_y, minf(floor_y, pos.y) + STEP_HEIGHT_M)
	var reach: float = CAPSULE_RADIUS_M * 2.0 + planar.length() * delta
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var blocking: Vector3 = Vector3.ZERO
	for offset: float in SIDE_OFFSETS_M:
		var from: Vector3 = Vector3(pos.x, probe_y, pos.z) + side * offset
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * reach, body.collision_mask, [body.get_rid()])
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty() or hit["collider"] is CharacterBody3D:
			continue
		var normal: Vector3 = hit["normal"]
		if normal.y > WALL_MAX_NORMAL_Y or normal.y < -0.1:
			continue
		# Only what the capsule really reaches in this tick, not a grazed face further on.
		var along: float = ((hit["position"] as Vector3) - from).dot(dir)
		var half_chord: float = sqrt(maxf(0.0, CAPSULE_RADIUS_M * CAPSULE_RADIUS_M - offset * offset))
		if along - half_chord > planar.length() * delta + 0.1:
			continue
		var flat: Vector3 = Vector3(normal.x, 0.0, normal.z).normalized()
		var distance: float = (from - side * offset - (hit["position"] as Vector3)).dot(flat)
		var allowed: float = maxf(0.0, distance - CAPSULE_RADIUS_M - GAP_M) / delta
		var into: float = -planar.dot(flat)
		if into > allowed:
			planar += flat * (into - allowed)
			blocking = flat
	if blocking != Vector3.ZERO:
		body.velocity.x = planar.x
		body.velocity.z = planar.z
	return blocking
