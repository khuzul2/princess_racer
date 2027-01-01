extends SceneTree

## Verifies Proving Grounds movement fixes:
## 1. West brook crossing (lap_s 200-235) at gallop & sprint on all 5 ground mounts.
## 2. Full Solo Race lap at sprint speed with race obstacles present (0 stucks).
## 3. Stairway (5x 0.22 m) & low obstacles (< 0.30 m) walked by mount and princess on foot.
## 4. 0.45 m block NOT walked up by mount or princess on foot.
## 5. Head-on wall hit glances off and keeps moving.
## 6. Measures and reports princess on-foot jump height and each ground mount's jump height.

const PG_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"
const StepCourse = preload("res://scripts/racing/proving_grounds_step_course.gd")
const GROUND_MOUNTS: Array[StringName] = [
	&"mount_pony",
	&"mount_horse",
	&"mount_unicorn",
	&"mount_kirin",
	&"mount_lion",
]

var _failures: int = 0


func _assert(cond: bool, label: String) -> void:
	if cond:
		print("  [PASS] %s" % label)
	else:
		_failures += 1
		printerr("  [FAIL] %s" % label)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var sm: Node = root.get_node("SaveManager")
	var dir: String = OS.get_temp_dir().path_join("step_slope_verify_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	sm.call("set_roster_base_dir", dir)
	sm.call("create_character", "StepVerify", CharacterRoster.MODE_STANDARD)
	sm.call("finish_character_creation", String(sm.call("get_active_character_id")), "palace", "mount_horse", "mount_pegasus")

	SoloRace.request_next_proving_grounds_as_solo_race()
	var pg: RoyalProvingGrounds = (load(PG_SCENE) as PackedScene).instantiate() as RoyalProvingGrounds
	root.add_child(pg)
	for _i: int in range(260):
		await physics_frame

	var r: RacerEntity = pg.active_racer
	var st: TrackSplineRibbon3D = pg.spline_track
	var ex: OnFootExplorerController = pg.explorer
	_assert(r != null and st != null and ex != null, "Proving Grounds, active_racer, spline_track, and explorer ready")
	if r == null or st == null or ex == null:
		quit(1)
		return

	r.set_physics_process(false)
	ex.set_physics_process(false)
	var total: float = st.get_total_length_m()

	# 1. Measure & report jump heights (princess on foot + all 5 ground mounts).
	await _test_jump_heights(pg, r, ex)

	# 2. West brook crossing (lap_s 195..238) on every ground mount at gallop and sprint.
	await _test_west_crossing_all_ground_mounts(pg, st, total)

	# 3. Full lap at sprint speed with race obstacles present.
	await _test_sprint_lap_with_obstacles(pg, r, st, total)

	# 4. Stairway & low obstacles walked by mount AND princess on foot.
	await _test_stairway_and_low_obstacles_mount(pg, r)
	await _test_stairway_and_low_obstacles_princess(pg, ex)

	# 5. 0.45 m block NOT climbed by mount or princess on foot.
	await _test_tall_block_rejected(pg, r, ex)

	# 6. Head-on wall hit glances off and keeps moving.
	await _test_head_on_wall_glance(pg, r)

	pg.queue_free()
	await process_frame

	if _failures == 0:
		print("[headless_step_and_slope_verify] PASS: All movement checks green (0 failures).")
		quit(0)
	else:
		printerr("[headless_step_and_slope_verify] FAILED with %d failure(s)." % _failures)
		quit(1)


func _at(st: TrackSplineRibbon3D, total: float, s: float, lat: float) -> Dictionary:
	var d: float = fposmod(s, total)
	var p: Vector3 = st.curve.sample_baked(d, true)
	var a: Vector3 = st.curve.sample_baked(fposmod(d + 1.0, total), true)
	var t: Vector3 = Vector3(a.x - p.x, 0.0, a.z - p.z).normalized()
	var right: Vector3 = t.cross(Vector3.UP)
	return {"pos": p + right * lat, "tan": t}


func _place_body_on_ground(body: CharacterBody3D, xz: Vector2, yaw_rad: float) -> float:
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var ty: float = RoyalProvingGrounds.sample_terrain_height(xz.x, xz.y)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		Vector3(xz.x, ty + 4.0, xz.y),
		Vector3(xz.x, ty - 4.0, xz.y)
	)
	ray.exclude = [body.get_rid()]
	var h: Dictionary = space.intersect_ray(ray)
	var y: float = (h["position"] as Vector3).y if not h.is_empty() else ty
	body.global_position = Vector3(xz.x, y + 0.05, xz.y)
	body.velocity = Vector3.ZERO
	body.global_rotation = Vector3(0.0, yaw_rad, 0.0)
	return y


func _test_jump_heights(pg: RoyalProvingGrounds, r: RacerEntity, ex: OnFootExplorerController) -> void:
	print("[Check 1] Jump Heights (Princess on foot + 5 Ground Mounts)...")
	var dt: float = 1.0 / 60.0

	# Princess on foot jump height on flat courtyard.
	ex.is_active_explorer = true
	ex.visible = true
	if ex._collider != null:
		ex._collider.disabled = false
	ex.use_external_input = true
	ex.external_move_input = Vector2.ZERO
	ex.external_sprint = false
	var start_y_p: float = _place_body_on_ground(ex, Vector2(-2.0, 4.0), 0.0)
	for _s: int in range(10):
		ex._physics_process(dt)
		await physics_frame
	start_y_p = ex.global_position.y
	ex.external_jump_just_pressed = true
	var max_y_p: float = start_y_p
	for _f: int in range(70):
		ex._physics_process(dt)
		await physics_frame
		max_y_p = maxf(max_y_p, ex.global_position.y)
	var p_cleared_m: float = max_y_p - start_y_p
	var p_analytic_m: float = (ex.jump_velocity_mps * ex.jump_velocity_mps) / (2.0 * ex.gravity_mps2)
	print("  JUMP princess: v=%.2f m/s g=%.2f m/s^2 analytic=%.2fm simulated=%.2fm" % [
		ex.jump_velocity_mps, ex.gravity_mps2, p_analytic_m, p_cleared_m
	])
	_assert(p_cleared_m >= 0.90, "Princess on foot clears >= 0.90 m jump height (simulated=%.2fm)" % p_cleared_m)

	# Ground mount jump heights from profile (simulated on flat courtyard).
	for mid: StringName in GROUND_MOUNTS:
		var m_racer: RacerEntity = _find_racer_by_id(pg, mid)
		if m_racer == null:
			continue
		m_racer.set_physics_process(false)
		var loco: GroundLocomotionController = m_racer.locomotion as GroundLocomotionController
		if loco == null or m_racer.handling_profile == null:
			continue
		loco.reset_state()
		var sy: float = _place_body_on_ground(m_racer, Vector2(0.0, -2.0), 0.0)
		loco._heading_yaw = 0.0
		for _s2: int in range(8):
			loco.physics_step(dt, {"move": Vector2.ZERO})
			await physics_frame
		sy = m_racer.global_position.y
		var max_y: float = sy
		for f: int in range(80):
			loco.physics_step(dt, {"move": Vector2.ZERO, "jump_just_pressed": f == 0})
			await physics_frame
			max_y = maxf(max_y, m_racer.global_position.y)
		var sim_h: float = max_y - sy
		var v0: float = m_racer.handling_profile.jump_impulse_mps
		var ana_h: float = (v0 * v0) / (2.0 * GroundLocomotionController.GRAVITY_MPS2)
		print("  JUMP %s: v=%.2f m/s g=%.2f m/s^2 analytic=%.2fm simulated=%.2fm max_jumps=%d" % [
			String(mid), v0, GroundLocomotionController.GRAVITY_MPS2, ana_h, sim_h, m_racer.handling_profile.max_jumps
		])
		_assert(sim_h >= 1.0, "%s clears >= 1.0 m jump height (simulated=%.2fm)" % [String(mid), sim_h])
		if m_racer != r:
			m_racer.return_to_home_station()


func _find_racer_by_id(pg: RoyalProvingGrounds, mid: StringName) -> RacerEntity:
	if pg.active_racer != null and pg.active_racer.mount_id == mid:
		return pg.active_racer
	for rr: RacerEntity in pg.all_racers:
		if rr != null and rr.mount_id == mid:
			return rr
	return null


func _test_west_crossing_all_ground_mounts(pg: RoyalProvingGrounds, st: TrackSplineRibbon3D, total: float) -> void:
	print("[Check 2] West Brook Crossing (s=195..240) on all 5 Ground Mounts (gallop & sprint)...")
	var dt: float = 1.0 / 60.0
	for mid: StringName in GROUND_MOUNTS:
		var m_racer: RacerEntity = _find_racer_by_id(pg, mid)
		_assert(m_racer != null, "Locate ground mount %s" % String(mid))
		if m_racer == null:
			continue
		m_racer.set_physics_process(false)
		var loco: GroundLocomotionController = m_racer.locomotion as GroundLocomotionController
		for sprint_mode: bool in [false, true]:
			loco.reset_state()
			var start_a: Dictionary = _at(st, total, 195.0, 0.0)
			var start_p: Vector3 = start_a["pos"] as Vector3
			var start_t: Vector3 = start_a["tan"] as Vector3
			var yaw0: float = atan2(-start_t.x, -start_t.z)
			_place_body_on_ground(m_racer, Vector2(start_p.x, start_p.z), yaw0)
			loco._heading_yaw = yaw0
			loco._forward_speed = m_racer.handling_profile.top_speed_mps
			var s: float = 195.0
			var min_v: float = 999.0
			var frames: int = 0
			while s < 240.0 and frames < 60 * 12:
				await physics_frame
				frames += 1
				var pr: Dictionary = st.project_world_point(m_racer.global_position)
				var ns: float = float(pr.get("progress_01", 0.0)) * total
				if absf(ns - s) < 25.0:
					s = maxf(s, ns)
				var tgt: Vector3 = (_at(st, total, s + 9.0, 0.0)["pos"] as Vector3)
				var to: Vector3 = tgt - m_racer.global_position
				loco._heading_yaw = atan2(-to.x, -to.z)
				loco.physics_step(dt, {"move": Vector2(0.0, -1.0), "signature_held": sprint_mode})
				if frames > 15:
					min_v = minf(min_v, loco.get_forward_speed_mps())
			var mode_lbl: String = "sprint" if sprint_mode else "gallop"
			_assert(s >= 239.0 and min_v >= 8.0, "%s crosses west brook at %s (s=%.1f min_v=%.1f m/s time=%.2fs)" % [
				String(mid), mode_lbl, s, min_v, float(frames) / 60.0
			])
		if m_racer != pg.active_racer:
			m_racer.return_to_home_station()
		else:
			_place_body_on_ground(m_racer, Vector2(0.0, 0.0), 0.0)


func _test_sprint_lap_with_obstacles(pg: RoyalProvingGrounds, r: RacerEntity, st: TrackSplineRibbon3D, total: float) -> void:
	print("[Check 3] Full Solo Race Lap at Sprint Speed with Race Obstacles Present...")
	var loco: GroundLocomotionController = r.locomotion as GroundLocomotionController
	var dt: float = 1.0 / 60.0
	var s: float = 2.0
	loco.reset_state()
	var a0: Dictionary = _at(st, total, s, 0.0)
	var p0: Vector3 = a0["pos"] as Vector3
	var t0: Vector3 = a0["tan"] as Vector3
	var yaw0: float = atan2(-t0.x, -t0.z)
	_place_body_on_ground(r, Vector2(p0.x, p0.z), yaw0)
	loco._heading_yaw = yaw0

	var frames: int = 0
	var slow_frames: int = 0
	var stucks: int = 0
	var peak_v: float = 0.0
	while s < total - 2.0 and frames < 60 * 90:
		await physics_frame
		frames += 1
		var pr: Dictionary = st.project_world_point(r.global_position)
		var ns: float = float(pr.get("progress_01", 0.0)) * total
		if absf(ns - s) < 30.0:
			s = maxf(s, ns)
		var tgt: Vector3 = (_at(st, total, s + 9.0, 0.0)["pos"] as Vector3)
		var to: Vector3 = tgt - r.global_position
		loco._heading_yaw = atan2(-to.x, -to.z)
		loco.physics_step(dt, {"move": Vector2(0.0, -1.0), "signature_held": true})
		var v: float = loco.get_forward_speed_mps()
		peak_v = maxf(peak_v, v)
		if v < 4.0 and frames > 120:
			slow_frames += 1
		else:
			slow_frames = 0
		if slow_frames > 60:
			stucks += 1
			break
	var obs_cnt: int = pg.solo_race.obstacles.entries.size() if (pg.solo_race != null and pg.solo_race.obstacles != null) else 0
	_assert(obs_cnt > 0 and stucks == 0 and s >= total - 3.0, "Sprint lap with %d race obstacles completed cleanly (s=%.1f/%.1f peak_v=%.1f stucks=%d)" % [
		obs_cnt, s, total, peak_v, stucks
	])


func _test_stairway_and_low_obstacles_mount(pg: RoyalProvingGrounds, r: RacerEntity) -> void:
	print("[Check 4a] Mount Walks Test Stairway (5x 0.22 m) & Low Obstacles (< 0.30 m)...")
	var loco: GroundLocomotionController = r.locomotion as GroundLocomotionController
	var dt: float = 1.0 / 60.0
	var origin: Vector2 = StepCourse.COURSE_ORIGIN_XZ
	var base_y: float = RoyalProvingGrounds.sample_terrain_height(origin.x, origin.y)

	# Climb stairway along +Z (yaw = PI faces +Z since forward is -Z).
	loco.reset_state()
	_place_body_on_ground(r, Vector2(origin.x, origin.y - 2.6), PI)
	loco._heading_yaw = PI
	var max_y: float = base_y
	for _f: int in range(180):
		loco._heading_yaw = PI
		loco.physics_step(dt, {"move": Vector2(0.0, -0.55)})
		await physics_frame
		max_y = maxf(max_y, r.global_position.y)
		if r.global_position.z > origin.y + 4.2 and max_y >= base_y + 1.02:
			break
	_assert(max_y >= base_y + 1.02, "Mount walks up 5-step 0.22 m stairway (climbed %.2fm >= 1.02m)" % (max_y - base_y))

	# Walk across all 3 low obstacles along +Z at x = origin.x - 4.4.
	loco.reset_state()
	_place_body_on_ground(r, Vector2(origin.x - 4.4, origin.y - 2.2), PI)
	loco._heading_yaw = PI
	var min_spd_over: float = 999.0
	for f2: int in range(180):
		loco._heading_yaw = PI
		loco.physics_step(dt, {"move": Vector2(0.0, -0.55)})
		await physics_frame
		if f2 > 20 and r.global_position.z < origin.y + 5.6:
			min_spd_over = minf(min_spd_over, loco.get_forward_speed_mps())
		if r.global_position.z >= origin.y + 6.0:
			break
	_assert(r.global_position.z >= origin.y + 5.8 and min_spd_over >= 3.5, "Mount walks over all 3 low obstacles (<0.30 m) without stopping (end_z=%.1f min_spd=%.1f)" % [
		r.global_position.z, min_spd_over
	])


func _test_stairway_and_low_obstacles_princess(pg: RoyalProvingGrounds, ex: OnFootExplorerController) -> void:
	print("[Check 4b] Princess On Foot Walks Test Stairway (5x 0.22 m) & Low Obstacles (< 0.30 m)...")
	var dt: float = 1.0 / 60.0
	var origin: Vector2 = StepCourse.COURSE_ORIGIN_XZ
	var base_y: float = RoyalProvingGrounds.sample_terrain_height(origin.x, origin.y)
	ex.is_active_explorer = true
	ex.visible = true
	if ex._collider != null:
		ex._collider.disabled = false
	ex.use_external_input = true
	ex.camera_reference_yaw_rad = PI
	ex.external_move_input = Vector2(0.0, -1.0)
	ex.external_sprint = false

	# Climb stairway along +Z.
	_place_body_on_ground(ex, Vector2(origin.x, origin.y - 2.2), PI)
	var max_y: float = base_y
	for _f: int in range(220):
		ex._physics_process(dt)
		await physics_frame
		max_y = maxf(max_y, ex.global_position.y)
		if ex.global_position.z > origin.y + 4.0 and max_y >= base_y + 1.02:
			break
	_assert(max_y >= base_y + 1.02, "Princess on foot walks up 5-step 0.22 m stairway (climbed %.2fm >= 1.02m)" % (max_y - base_y))

	# Walk across all 3 low obstacles (< 0.30 m).
	_place_body_on_ground(ex, Vector2(origin.x - 4.4, origin.y - 2.0), PI)
	for _f2: int in range(240):
		ex._physics_process(dt)
		await physics_frame
		if ex.global_position.z >= origin.y + 5.8:
			break
	_assert(ex.global_position.z >= origin.y + 5.6, "Princess on foot walks over all 3 low obstacles (<0.30 m) (end_z=%.1f)" % ex.global_position.z)


func _test_tall_block_rejected(pg: RoyalProvingGrounds, r: RacerEntity, ex: OnFootExplorerController) -> void:
	print("[Check 5] 0.45 m Block Must NOT Be Walked Up (Mount & Princess)...")
	var dt: float = 1.0 / 60.0
	var base_y: float = RoyalProvingGrounds.sample_terrain_height(-10.0, -4.0)
	var block_body: StaticBody3D = StaticBody3D.new()
	block_body.name = "TempTestBlock_45cm"
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(6.0, 0.45, 1.5)
	col.shape = box
	col.position = Vector3(0.0, 0.225, 0.0)
	block_body.add_child(col)
	pg.add_child(block_body)
	block_body.global_position = Vector3(-10.0, base_y, -4.0)
	await physics_frame

	# Princess on foot must NOT walk up 0.45 m block.
	ex.use_external_input = true
	ex.camera_reference_yaw_rad = PI
	ex.external_move_input = Vector2(0.0, -1.0)
	ex.external_sprint = false
	_place_body_on_ground(ex, Vector2(-10.0, -6.2), PI)
	var max_y_p: float = base_y
	for _f: int in range(90):
		ex._physics_process(dt)
		await physics_frame
		max_y_p = maxf(max_y_p, ex.global_position.y)
	_assert(max_y_p < base_y + 0.35, "Princess on foot does NOT step up 0.45 m block (max_rise=%.2fm)" % (max_y_p - base_y))

	# Mount must NOT walk up 0.45 m block.
	var loco: GroundLocomotionController = r.locomotion as GroundLocomotionController
	loco.reset_state()
	_place_body_on_ground(r, Vector2(-10.0, -6.6), PI)
	loco._heading_yaw = PI
	var max_y_m: float = base_y
	for _f2: int in range(60):
		loco._heading_yaw = PI
		loco.physics_step(dt, {"move": Vector2(0.0, -0.55)})
		await physics_frame
		max_y_m = maxf(max_y_m, r.global_position.y)
	_assert(max_y_m < base_y + 0.35, "Mount does NOT step up 0.45 m block (max_rise=%.2fm)" % (max_y_m - base_y))

	block_body.queue_free()
	await physics_frame


func _test_head_on_wall_glance(pg: RoyalProvingGrounds, r: RacerEntity) -> void:
	print("[Check 6] Head-On Wall Hit Glances Off & Keeps Moving...")
	var dt: float = 1.0 / 60.0
	var base_y: float = RoyalProvingGrounds.sample_terrain_height(4.0, -4.0)
	var wall_body: StaticBody3D = StaticBody3D.new()
	wall_body.name = "TempTestWall_HeadOn"
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(16.0, 3.0, 1.0)
	col.shape = box
	col.position = Vector3(0.0, 1.5, 0.0)
	wall_body.add_child(col)
	pg.add_child(wall_body)
	wall_body.global_position = Vector3(4.0, base_y, -4.0)
	await physics_frame

	var loco: GroundLocomotionController = r.locomotion as GroundLocomotionController
	loco.reset_state()
	_place_body_on_ground(r, Vector2(4.0, -8.5), PI)
	loco._heading_yaw = PI
	loco._forward_speed = 16.0
	var start_x: float = r.global_position.x
	var min_spd_after_hit: float = 999.0
	var hit_wall: bool = false
	for _f: int in range(60):
		loco.physics_step(dt, {"move": Vector2(0.0, -1.0)})
		await physics_frame
		if r.get_slide_collision_count() > 0:
			for ci: int in range(r.get_slide_collision_count()):
				if r.get_slide_collision(ci).get_collider() == wall_body:
					hit_wall = true
		if hit_wall:
			min_spd_after_hit = minf(min_spd_after_hit, loco.get_forward_speed_mps())

	var lateral_travel: float = absf(r.global_position.x - start_x)
	_assert(hit_wall and min_spd_after_hit >= 6.0 and lateral_travel >= 2.0, "Head-on wall hit glances off and keeps moving (hit=%s min_spd=%.1f m/s lateral=%.1fm)" % [
		str(hit_wall), min_spd_after_hit, lateral_travel
	])

	wall_body.queue_free()
	await physics_frame
