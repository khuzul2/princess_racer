class_name StepUpHelper
extends RefCounted

## Shared step-up helper for GroundLocomotionController, AerialLocomotionController (ground taxi),
## and OnFootExplorerController (princess).
## Walks smoothly over steps, kerbs, road edges, and low obstacles up to MAX_STEP_HEIGHT_M (0.30 m)
## without losing horizontal speed, while rejecting anything taller or lacking a genuine walkable tread.

const MAX_STEP_HEIGHT_M: float = 0.30
const STEP_HEIGHT_EPS_M: float = 0.005
const STEP_CLEARANCE_M: float = 0.02
const MIN_FORWARD_PROBE_M: float = 0.08
const MIN_STEP_ADVANCE_M: float = 0.035
const TREAD_LIP_OFFSET_M: float = 0.04
const TREAD_DEEP_OFFSET_M: float = 0.22
const TREAD_MAX_DELTA_Y_M: float = 0.08
const RAY_START_ABOVE_FEET_M: float = 1.25

static var _up_params: PhysicsTestMotionParameters3D = null
static var _up_res: PhysicsTestMotionResult3D = null
static var _fwd_params: PhysicsTestMotionParameters3D = null
static var _fwd_res: PhysicsTestMotionResult3D = null
static var _down_params: PhysicsTestMotionParameters3D = null
static var _down_res: PhysicsTestMotionResult3D = null


static func _ensure_cached_params() -> void:
	if _up_params == null:
		_up_params = PhysicsTestMotionParameters3D.new()
		_up_res = PhysicsTestMotionResult3D.new()
		_fwd_params = PhysicsTestMotionParameters3D.new()
		_fwd_res = PhysicsTestMotionResult3D.new()
		_down_params = PhysicsTestMotionParameters3D.new()
		_down_res = PhysicsTestMotionResult3D.new()


static func try_step_up(
	body: CharacterBody3D,
	start_xf: Transform3D,
	planar_vel: Vector3,
	delta: float,
	max_step_height: float = MAX_STEP_HEIGHT_M,
	floor_base_y: float = NAN
) -> bool:
	if body == null or not body.is_inside_tree() or body.get_world_3d() == null:
		return false

	var horz_vel: Vector3 = Vector3(planar_vel.x, 0.0, planar_vel.z)
	var speed: float = horz_vel.length()
	if speed < 0.05:
		return false

	# Derive floor/wall normal cutoffs from body.floor_max_angle with zero dead zone against move_and_slide().
	var min_floor_ny: float = cos(body.floor_max_angle)
	var wall_ny_thresh: float = min_floor_ny
	var max_low_hit_y: float = start_xf.origin.y + max_step_height + 0.05

	var horz_dir: Vector3 = horz_vel / speed
	var has_blocking_hit: bool = false
	var has_inward: bool = false
	var inward_dir: Vector3 = Vector3.ZERO
	var best_block_dot: float = 1.0
	for i: int in range(body.get_slide_collision_count()):
		var col: KinematicCollision3D = body.get_slide_collision(i)
		if col == null:
			continue
		if col.get_collider() is CharacterBody3D:
			continue
		var n: Vector3 = col.get_normal()
		if n.y >= wall_ny_thresh:
			continue
		# Tall vertical walls contact the capsule cylinder well above max_step_height; skip casts early.
		if col.get_position().y > max_low_hit_y:
			continue
		has_blocking_hit = true
		var hn: Vector3 = Vector3(n.x, 0.0, n.z)
		if hn.length_squared() > 1e-4:
			hn = hn.normalized()
			var d: float = horz_dir.dot(hn)
			if d < best_block_dot:
				best_block_dot = d
				inward_dir = -hn
				has_inward = true
	if not has_blocking_hit:
		return false

	_ensure_cached_params()
	var horz_dist: float = speed * delta
	var rid: RID = body.get_rid()

	# 1. Test moving straight up by max_step_height + clearance.
	var lift_h: float = max_step_height + STEP_CLEARANCE_M
	_up_params.from = start_xf
	_up_params.motion = Vector3(0.0, lift_h, 0.0)
	_up_params.recovery_as_collision = false
	var up_hit: bool = PhysicsServer3D.body_test_motion(rid, _up_params, _up_res)
	var actual_up: float = clampf(_up_res.get_travel().y, 0.0, lift_h) if up_hit else lift_h
	if actual_up < 0.02:
		return false

	var lifted_xf: Transform3D = start_xf
	lifted_xf.origin.y += actual_up

	# 2. Test moving forward from the lifted position using projected forward progress (never raw travel length).
	var probe_dist: float = maxf(horz_dist, MIN_FORWARD_PROBE_M)
	_fwd_params.from = lifted_xf
	_fwd_params.motion = horz_dir * probe_dist
	_fwd_params.recovery_as_collision = true
	var fwd_hit: bool = PhysicsServer3D.body_test_motion(rid, _fwd_params, _fwd_res)
	var avail_fwd: float = probe_dist
	if fwd_hit:
		var fwd_dot: float = _fwd_res.get_travel().dot(horz_dir)
		if fwd_dot < 0.005:
			return false
		avail_fwd = clampf(fwd_dot, 0.0, probe_dist)
	if avail_fwd < 0.005:
		return false

	var slide_fwd: float = (body.global_position - start_xf.origin).dot(horz_dir)
	var min_adv: float = minf(MIN_STEP_ADVANCE_M, horz_dist * 2.5)
	var move_fwd: float = minf(avail_fwd, maxf(horz_dist, min_adv))
	# Must strictly beat move_and_slide()'s forward progress (prevents false step-up on uphill wall scrapes).
	if move_fwd <= slide_fwd + 0.005:
		return false

	var fwd_xf: Transform3D = lifted_xf
	fwd_xf.origin += horz_dir * move_fwd

	# 3. Snap straight down onto the top of the step.
	_down_params.from = fwd_xf
	_down_params.motion = Vector3(0.0, -(actual_up + 0.05), 0.0)
	_down_params.recovery_as_collision = true
	if not PhysicsServer3D.body_test_motion(rid, _down_params, _down_res):
		return false

	if _down_res.get_collider() is CharacterBody3D:
		return false
	# Capsule bottom hemisphere hitting a sharp 90-deg step edge has a tilted contact normal even on a flat tread;
	# require upward contact here and verify the true tread slope & depth via 2-point downward raycasts.
	if _down_res.get_collision_normal().y < 0.20:
		return false

	var down_travel: Vector3 = _down_res.get_travel()
	# Guard against Jolt depenetration ejecting the body sideways or upward through thin walls.
	if down_travel.y > 0.01 or Vector2(down_travel.x, down_travel.z).length() > 0.03:
		return false

	var ref_base_y: float = start_xf.origin.y if is_nan(floor_base_y) else minf(start_xf.origin.y, floor_base_y)
	var max_allowed_y: float = ref_base_y + max_step_height + STEP_HEIGHT_EPS_M

	var landing_pos: Vector3 = fwd_xf.origin + down_travel
	var body_rise: float = landing_pos.y - start_xf.origin.y
	var contact_rise: float = _down_res.get_collision_point().y - start_xf.origin.y
	if body_rise <= 0.005 or landing_pos.y > max_allowed_y:
		return false
	if _down_res.get_collision_point().y > max_allowed_y or contact_rise > max_step_height + STEP_HEIGHT_EPS_M:
		return false
	if landing_pos.y <= body.global_position.y + 0.005:
		return false

	# 4. Verify a genuine walkable tread at both lip (+0.04 m) and deep (+0.22 m) points from body height,
	#    respecting body.collision_mask. Rejects narrow mouldings, stacked ledges, and convex dome shoulders.
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	if space == null:
		return false
	var cp: Vector3 = _down_res.get_collision_point()
	var ray_top_y: float = start_xf.origin.y + RAY_START_ABOVE_FEET_M
	var ray_bot_y: float = ref_base_y - 0.05

	if not _verify_tread_along_dir(space, rid, body.collision_mask, cp, horz_dir, ray_top_y, ray_bot_y, start_xf.origin.y, max_allowed_y, min_floor_ny):
		return false
	# Also verify perpendicular into the blocking obstacle so angled approaches cannot chain-climb stacked narrow ledges.
	if has_inward and inward_dir.dot(horz_dir) < 0.98:
		if not _verify_tread_along_dir(space, rid, body.collision_mask, cp, inward_dir, ray_top_y, ray_bot_y, start_xf.origin.y, max_allowed_y, min_floor_ny):
			return false

	body.global_position = landing_pos
	body.velocity.x = horz_vel.x
	body.velocity.z = horz_vel.z
	body.velocity.y = -0.20
	return true


static func _verify_tread_along_dir(
	space: PhysicsDirectSpaceState3D,
	rid: RID,
	mask: int,
	cp: Vector3,
	dir: Vector3,
	ray_top_y: float,
	ray_bot_y: float,
	start_y: float,
	max_allowed_y: float,
	min_floor_ny: float
) -> bool:
	var lip_xz: Vector3 = cp + dir * TREAD_LIP_OFFSET_M
	var q1: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		Vector3(lip_xz.x, ray_top_y, lip_xz.z),
		Vector3(lip_xz.x, ray_bot_y, lip_xz.z)
	)
	q1.exclude = [rid]
	q1.collision_mask = mask
	q1.collide_with_areas = false
	var rhit1: Dictionary = space.intersect_ray(q1)
	if rhit1.is_empty() or (rhit1.get("collider") is CharacterBody3D):
		return false
	var top_y1: float = (rhit1["position"] as Vector3).y
	var top_n1: Vector3 = rhit1["normal"] as Vector3
	if top_y1 < start_y + 0.005 or top_y1 > max_allowed_y:
		return false
	if top_n1.y < min_floor_ny:
		return false

	var deep_xz: Vector3 = cp + dir * TREAD_DEEP_OFFSET_M
	var q2: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		Vector3(deep_xz.x, ray_top_y, deep_xz.z),
		Vector3(deep_xz.x, ray_bot_y, deep_xz.z)
	)
	q2.exclude = [rid]
	q2.collision_mask = mask
	q2.collide_with_areas = false
	var rhit2: Dictionary = space.intersect_ray(q2)
	if rhit2.is_empty() or (rhit2.get("collider") is CharacterBody3D):
		return false
	var top_y2: float = (rhit2["position"] as Vector3).y
	var top_n2: Vector3 = rhit2["normal"] as Vector3
	if top_y2 > max_allowed_y:
		return false
	if top_n2.y < min_floor_ny:
		return false
	if absf(top_y2 - top_y1) > TREAD_MAX_DELTA_Y_M:
		return false
	return true
