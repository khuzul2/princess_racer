class_name StepUpHelper
extends RefCounted

## Shared step-up helper for GroundLocomotionController (mounts) and OnFootExplorerController (princess).
## Walks smoothly over steps, kerbs, road edges, and low obstacles up to MAX_STEP_HEIGHT_M (0.30 m)
## without losing horizontal speed, while rejecting anything taller.

const MAX_STEP_HEIGHT_M: float = 0.30
const STEP_HEIGHT_EPS_M: float = 0.015
const STEP_CLEARANCE_M: float = 0.02
const MIN_FLOOR_NORMAL_Y: float = 0.70
const WALL_NORMAL_Y_THRESHOLD: float = 0.68
const MIN_FORWARD_PROBE_M: float = 0.08
const MIN_STEP_ADVANCE_M: float = 0.035


static func try_step_up(
	body: CharacterBody3D,
	start_xf: Transform3D,
	planar_vel: Vector3,
	delta: float,
	max_step_height: float = MAX_STEP_HEIGHT_M
) -> bool:
	if body == null or not body.is_inside_tree() or body.get_world_3d() == null:
		return false

	var horz_vel: Vector3 = Vector3(planar_vel.x, 0.0, planar_vel.z)
	var speed: float = horz_vel.length()
	if speed < 0.05:
		return false

	var has_blocking_hit: bool = false
	for i: int in range(body.get_slide_collision_count()):
		var col: KinematicCollision3D = body.get_slide_collision(i)
		if col != null and col.get_normal().y < WALL_NORMAL_Y_THRESHOLD:
			has_blocking_hit = true
			break
	if not has_blocking_hit:
		return false

	var horz_dir: Vector3 = horz_vel / speed
	var horz_dist: float = speed * delta
	var rid: RID = body.get_rid()

	# 1. Test moving straight up by max_step_height + clearance.
	var lift_h: float = max_step_height + STEP_CLEARANCE_M
	var up_params: PhysicsTestMotionParameters3D = PhysicsTestMotionParameters3D.new()
	up_params.from = start_xf
	up_params.motion = Vector3(0.0, lift_h, 0.0)
	var up_res: PhysicsTestMotionResult3D = PhysicsTestMotionResult3D.new()
	var up_hit: bool = PhysicsServer3D.body_test_motion(rid, up_params, up_res)
	var actual_up: float = up_res.get_travel().y if up_hit else lift_h
	if actual_up < 0.02:
		return false

	var lifted_xf: Transform3D = start_xf
	lifted_xf.origin.y += actual_up

	# 2. Test moving forward from the lifted position.
	var probe_dist: float = maxf(horz_dist, MIN_FORWARD_PROBE_M)
	var fwd_params: PhysicsTestMotionParameters3D = PhysicsTestMotionParameters3D.new()
	fwd_params.from = lifted_xf
	fwd_params.motion = horz_dir * probe_dist
	var fwd_res: PhysicsTestMotionResult3D = PhysicsTestMotionResult3D.new()
	var fwd_hit: bool = PhysicsServer3D.body_test_motion(rid, fwd_params, fwd_res)
	var avail_fwd: float = fwd_res.get_travel().length() if fwd_hit else probe_dist
	if avail_fwd < 0.005:
		return false

	var slide_fwd: float = (body.global_position - start_xf.origin).dot(horz_dir)
	var move_fwd: float = minf(avail_fwd, maxf(horz_dist, MIN_STEP_ADVANCE_M))
	var fwd_xf: Transform3D = lifted_xf
	fwd_xf.origin += horz_dir * move_fwd

	# 3. Snap straight down onto the top of the step.
	var down_params: PhysicsTestMotionParameters3D = PhysicsTestMotionParameters3D.new()
	down_params.from = fwd_xf
	down_params.motion = Vector3(0.0, -(actual_up + 0.05), 0.0)
	var down_res: PhysicsTestMotionResult3D = PhysicsTestMotionResult3D.new()
	if not PhysicsServer3D.body_test_motion(rid, down_params, down_res):
		return false

	# Capsule bottom hemisphere hitting a sharp 90-deg step edge has a tilted contact normal even on a flat tread;
	# require upward contact here and verify the true tread slope & height via downward raycast just inside the lip.
	if down_res.get_collision_normal().y < 0.20:
		return false

	var landing_pos: Vector3 = fwd_xf.origin + down_res.get_travel()
	var body_rise: float = landing_pos.y - start_xf.origin.y
	var contact_rise: float = down_res.get_collision_point().y - start_xf.origin.y
	if body_rise <= 0.005 or body_rise > max_step_height + STEP_HEIGHT_EPS_M:
		return false
	if contact_rise > max_step_height + STEP_HEIGHT_EPS_M:
		return false

	# Verify the surface just inside the step lip is a walkable floor <= max_step_height (guards wide capsules against 0.45 m blocks).
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	if space != null:
		var cp: Vector3 = down_res.get_collision_point()
		var probe_xz: Vector3 = cp + horz_dir * 0.04
		var ray_from: Vector3 = Vector3(probe_xz.x, start_xf.origin.y + max_step_height + 0.30, probe_xz.z)
		var ray_to: Vector3 = Vector3(probe_xz.x, start_xf.origin.y - 0.05, probe_xz.z)
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_from, ray_to)
		q.exclude = [rid]
		q.collide_with_areas = false
		var rhit: Dictionary = space.intersect_ray(q)
		if rhit.is_empty():
			return false
		var top_y: float = (rhit["position"] as Vector3).y
		var top_n: Vector3 = rhit["normal"] as Vector3
		if top_y - start_xf.origin.y > max_step_height + STEP_HEIGHT_EPS_M:
			return false
		if top_n.y < MIN_FLOOR_NORMAL_Y:
			return false

	# Ensure stepping up makes real forward progress compared to the blocked slide.
	if move_fwd <= slide_fwd + 0.001 and body_rise < 0.02:
		return false

	body.global_position = landing_pos
	body.velocity.x = horz_vel.x
	body.velocity.z = horz_vel.z
	body.velocity.y = -0.20
	return true
