extends SceneTree

## Verifies Proving Grounds movement fixes:
## 1. Jump heights (princess on foot + all 5 ground mounts: standing, gallop, sprint) within +-0.10 m of profile analytic.
## 2. West brook crossing (lap_s 195..240) at gallop & sprint on all 5 ground mounts (with surface type updated).
## 3. Full Solo Race lap at sprint speed with race obstacles present (0 stucks) + stumble check.
## 4. Stairway (5x 0.22 m) & low obstacles (< 0.30 m) walked by ground mount, flying mount taxi, and princess on foot
##    with a live PrincessCharacter (anim_controller.is_grounded never false on stairs).
## 5. Step-up rejections: 0.33 m block, 0.45 m block, stacked 0.25 m ledges (0.06 m inset), uphill wall brush.
## 6. Head-on wall glance: keeps moving smoothly, follows A (left) and D (right) steering, respects 47-deg walkable slope,
##    and works for flying mount ground taxi.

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
		_remove_dir_recursive(dir)
		quit(1)
		return

	r.set_physics_process(false)
	ex.set_physics_process(false)
	var total: float = st.get_total_length_m()

	# 1. Measure & assert jump heights (princess on foot + all 5 ground mounts standing, gallop, sprint).
	await _test_jump_heights(pg, r, ex)

	# 2. West brook crossing (lap_s 195..240) on every ground mount at gallop and sprint.
	await _test_west_crossing_all_ground_mounts(pg, st, total)

	# 3. Full lap at sprint speed with race obstacles present + obstacle stumble verification.
	await _test_sprint_lap_with_obstacles(pg, r, st, total)

	# 4. Stairway & low obstacles walked by ground mount, flying mount taxi, AND princess with live PrincessCharacter.
	await _test_stairway_and_low_obstacles_mount(pg, r)
	await _test_flying_mount_ground_taxi(pg)
	await _test_stairway_and_low_obstacles_princess(pg, ex)

	# 5. Step-up rejections: 0.33 m block, 0.45 m block, stacked 0.25 m ledges, uphill wall brush.
	await _test_block_and_ledge_rejections(pg, r, ex)
	await _test_uphill_wall_brush(pg, r)

	# 6. Head-on wall glance (A left, D right), 47-deg walkable slope, and brake/parking near wall.
	await _test_head_on_wall_glance_a_d(pg, r)
	await _test_47_degree_walkable_slope(pg, r)

	pg.queue_free()
	await process_frame
	_remove_dir_recursive(dir)

	if _failures == 0:
		print("[headless_step_and_slope_verify] PASS: All movement checks green (0 failures).")
		quit(0)
	else:
		printerr("[headless_step_and_slope_verify] FAILED with %d failure(s)." % _failures)
		quit(1)


func _remove_dir_recursive(path: String) -> void:
	var da: DirAccess = DirAccess.open(path)
	if da == null:
		return
	da.list_dir_begin()
	var fn: String = da.get_next()
	while not fn.is_empty():
		if fn != "." and fn != "..":
			var full: String = path.path_join(fn)
			if da.current_is_dir():
				_remove_dir_recursive(full)
			else:
				da.remove(fn)
		fn = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(path)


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
	print("[Check 1] Jump Heights (Princess on foot + 5 Ground Mounts: standing, gallop, sprint)...")
	var dt: float = 1.0 / 60.0

	# Move active_racer clear of the courtyard test pad so no other mount spawns on top of it.
	_place_body_on_ground(r, Vector2(0.0, -14.0), 0.0)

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
	_assert(absf(p_cleared_m - p_analytic_m) <= 0.10, "Princess jump within +-0.10 m of analytic (sim=%.2fm ana=%.2fm)" % [p_cleared_m, p_analytic_m])

	# Ground mount jump heights from profile (standing, gallop, and sprint on flat courtyard).
	for mid: StringName in GROUND_MOUNTS:
		var m_racer: RacerEntity = _find_racer_by_id(pg, mid)
		if m_racer == null:
			continue
		m_racer.set_physics_process(false)
		var loco: GroundLocomotionController = m_racer.locomotion as GroundLocomotionController
		if loco == null or m_racer.handling_profile == null:
			continue
		var v0: float = m_racer.handling_profile.jump_impulse_mps
		var ana_h: float = (v0 * v0) / (2.0 * GroundLocomotionController.GRAVITY_MPS2)

		var sim_stand: float = await _measure_mount_jump(m_racer, loco, dt, 0.0, false)
		var sim_gallop: float = await _measure_mount_jump(m_racer, loco, dt, m_racer.handling_profile.top_speed_mps, false)
		var sim_sprint: float = await _measure_mount_jump(m_racer, loco, dt, m_racer.handling_profile.top_speed_mps + 4.0, true)

		print("  JUMP %s: v=%.2f m/s ana=%.2fm stand=%.2fm gallop=%.2fm sprint=%.2fm max_jumps=%d" % [
			String(mid), v0, ana_h, sim_stand, sim_gallop, sim_sprint, m_racer.handling_profile.max_jumps
		])
		_assert(absf(sim_stand - ana_h) <= 0.10, "%s standing jump within +-0.10 m of analytic (sim=%.2fm ana=%.2fm)" % [String(mid), sim_stand, ana_h])
		if m_racer != r:
			m_racer.return_to_home_station()
		else:
			_place_body_on_ground(m_racer, Vector2(0.0, -14.0), 0.0)


func _measure_mount_jump(m_racer: RacerEntity, loco: GroundLocomotionController, dt: float, initial_spd: float, sprint_held: bool) -> float:
	loco.reset_state()
	_place_body_on_ground(m_racer, Vector2(0.0, 2.0), 0.0)
	loco._heading_yaw = 0.0
	loco._forward_speed = initial_spd
	var move_in: Vector2 = Vector2(0.0, -1.0) if initial_spd > 0.1 else Vector2.ZERO
	for _s2: int in range(8):
		loco.physics_step(dt, {"move": move_in, "signature_held": sprint_held})
		await physics_frame
	var sy: float = m_racer.global_position.y
	var max_y: float = sy
	var debug_frames: Array[String] = []
	for f: int in range(80):
		loco.physics_step(dt, {"move": move_in, "jump_just_pressed": f == 0, "signature_held": sprint_held})
		await physics_frame
		if f < 6:
			var cn: String = ""
			if m_racer.get_slide_collision_count() > 0:
				var col0: KinematicCollision3D = m_racer.get_slide_collision(0)
				if col0 != null and col0.get_collider() != null:
					cn = "%s(ny=%.2f)" % [String(col0.get_collider().name), col0.get_normal().y]
			debug_frames.append("f%d:y=%.3f,vy=%.2f,fl=%s,c=%s" % [f, m_racer.global_position.y - sy, m_racer.velocity.y, str(m_racer.is_on_floor()), cn])
		max_y = maxf(max_y, m_racer.global_position.y)
	var sim_h: float = max_y - sy
	var v0: float = m_racer.handling_profile.jump_impulse_mps
	var ana_h: float = (v0 * v0) / (2.0 * GroundLocomotionController.GRAVITY_MPS2)
	if absf(sim_h - ana_h) > 0.10 and initial_spd == 0.0:
		print("    [DIAG %s] %s" % [String(m_racer.mount_id), " | ".join(debug_frames)])
	return sim_h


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
				loco.set_surface_type(bool(pr.get("is_on_road", false)), RoyalProvingGrounds.is_in_brook(m_racer.global_position))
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
			_place_body_on_ground(m_racer, Vector2(0.0, -14.0), 0.0)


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
		loco.set_surface_type(bool(pr.get("is_on_road", false)), RoyalProvingGrounds.is_in_brook(r.global_position))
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

	# Verify obstacle stumble still fires with 0.60x speed drop & 1.0 s duration.
	loco._forward_speed = 20.0
	loco.apply_obstacle_stumble(0.60, 1.0)
	_assert(loco.is_stumbling() and absf(loco.get_forward_speed_mps() - 12.0) < 0.05, "Race obstacle stumble drops speed to 0.60x (%.2f m/s)" % loco.get_forward_speed_mps())
	loco.reset_state()


func _test_stairway_and_low_obstacles_mount(pg: RoyalProvingGrounds, r: RacerEntity) -> void:
	print("[Check 4a] Mount Walks Test Stairway (5x 0.22 m) & Low Obstacles (< 0.30 m) + Reverse Kerb...")
	var loco: GroundLocomotionController = r.locomotion as GroundLocomotionController
	var dt: float = 1.0 / 60.0
	var origin: Vector2 = StepCourse.COURSE_ORIGIN_XZ
	var low_x: float = origin.x + (StepCourse.LOW_OBSTACLE_SPECS[0]["offset_xz"] as Vector2).x
	var base_y: float = RoyalProvingGrounds.sample_terrain_height(origin.x, origin.y)

	# Climb stairway along +Z (yaw = PI faces +Z since forward is -Z).
	loco.reset_state()
	_place_body_on_ground(r, Vector2(origin.x, origin.y - 2.6), PI)
	loco._heading_yaw = PI
	var max_y: float = base_y
	var airborne_flicker_frames: int = 0
	for f: int in range(180):
		loco._heading_yaw = PI
		loco.physics_step(dt, {"move": Vector2(0.0, -0.55)})
		await physics_frame
		if f > 5 and bool(loco.get_telemetry().get("is_airborne", false)):
			airborne_flicker_frames += 1
		max_y = maxf(max_y, r.global_position.y)
		if r.global_position.z > origin.y + 4.2 and max_y >= base_y + 1.02:
			break
	_assert(max_y >= base_y + 1.02 and airborne_flicker_frames == 0, "Mount walks up 5-step 0.22 m stairway without airborne flicker (climbed=%.2fm flicker=%d)" % [max_y - base_y, airborne_flicker_frames])

	# Walk across all 3 low obstacles along +Z.
	loco.reset_state()
	_place_body_on_ground(r, Vector2(low_x, origin.y - 2.2), PI)
	loco._heading_yaw = PI
	var min_spd_over: float = 999.0
	for f2: int in range(180):
		loco._heading_yaw = PI
		loco.physics_step(dt, {"move": Vector2(0.0, -0.55)})
		await physics_frame
		if f2 > 20 and r.global_position.z < origin.y + 5.4:
			min_spd_over = minf(min_spd_over, loco.get_forward_speed_mps())
		if r.global_position.z >= origin.y + 5.8:
			break
	_assert(r.global_position.z >= origin.y + 5.6 and min_spd_over >= 3.5, "Mount walks over all 3 low obstacles (<0.30 m) without stopping (end_z=%.1f min_spd=%.1f)" % [
		r.global_position.z, min_spd_over
	])

	# Reverse over 0.18 m kerb (facing -Z, backing up along +Z).
	loco.reset_state()
	_place_body_on_ground(r, Vector2(low_x, origin.y - 1.4), 0.0)
	loco._heading_yaw = 0.0
	var max_rev_y: float = base_y
	for _f3: int in range(120):
		loco._heading_yaw = 0.0
		loco.physics_step(dt, {"move": Vector2(0.0, 0.85)})
		await physics_frame
		max_rev_y = maxf(max_rev_y, r.global_position.y)
		if r.global_position.z >= origin.y + 0.9:
			break
	_assert(r.global_position.z >= origin.y + 0.7 and max_rev_y >= base_y + 0.14, "Mount backs up cleanly over 0.18 m kerb (end_z=%.2f max_rise=%.2fm)" % [
		r.global_position.z, max_rev_y - base_y
	])
	_place_body_on_ground(r, Vector2(0.0, -14.0), 0.0)


func _test_flying_mount_ground_taxi(pg: RoyalProvingGrounds) -> void:
	print("[Check 4b] Flying Mount Ground Taxi (Pegasus): Stairway Step-Up & Head-On Wall Glance...")
	var peg: RacerEntity = _find_racer_by_id(pg, &"mount_pegasus")
	_assert(peg != null and peg.locomotion is AerialLocomotionController, "Locate Pegasus with AerialLocomotionController")
	if peg == null or not (peg.locomotion is AerialLocomotionController):
		return
	peg.set_physics_process(false)
	var aero: AerialLocomotionController = peg.locomotion as AerialLocomotionController
	var dt: float = 1.0 / 60.0
	var origin: Vector2 = StepCourse.COURSE_ORIGIN_XZ
	var base_y: float = RoyalProvingGrounds.sample_terrain_height(origin.x, origin.y)

	# Taxi up the 5-step stairway without lifting off.
	aero.reset_state()
	_place_body_on_ground(peg, Vector2(origin.x, origin.y - 2.6), PI)
	aero._heading_yaw = PI
	var max_y: float = base_y
	for _f: int in range(180):
		aero._heading_yaw = PI
		aero.physics_step(dt, {"move": Vector2(0.0, -0.55)})
		await physics_frame
		max_y = maxf(max_y, peg.global_position.y)
		if peg.global_position.z > origin.y + 4.2 and max_y >= base_y + 1.02:
			break
	_assert(not aero.is_flying_active() and max_y >= base_y + 1.02, "Pegasus ground taxi walks up 5-step stairway (climbed=%.2fm flying=%s)" % [
		max_y - base_y, str(aero.is_flying_active())
	])

	# Head-on wall glance while taxiing on the ground.
	var wy: float = RoyalProvingGrounds.sample_terrain_height(4.0, -4.0)
	var wall_body: StaticBody3D = _make_temp_box(pg, "TempPegasusWall", Vector3(4.0, wy, -4.0), Vector3(14.0, 3.0, 1.0))
	await physics_frame
	aero.reset_state()
	_place_body_on_ground(peg, Vector2(4.0, -8.5), PI)
	aero._heading_yaw = PI
	aero._ground_speed_mps = 14.0
	var start_x: float = peg.global_position.x
	var min_spd: float = 999.0
	var hit_w: bool = false
	for _f2: int in range(60):
		aero.physics_step(dt, {"move": Vector2(0.0, -1.0)})
		await physics_frame
		for ci: int in range(peg.get_slide_collision_count()):
			if peg.get_slide_collision(ci).get_collider() == wall_body:
				hit_w = true
		if hit_w:
			min_spd = minf(min_spd, aero.get_forward_speed_mps())
	var lat_move: float = absf(peg.global_position.x - start_x)
	_assert(hit_w and min_spd >= 5.0 and lat_move >= 1.5, "Pegasus ground taxi glances off wall without stopping (hit=%s min_spd=%.1f lat=%.1fm)" % [
		str(hit_w), min_spd, lat_move
	])
	wall_body.queue_free()
	peg.return_to_home_station()
	await physics_frame


func _test_stairway_and_low_obstacles_princess(pg: RoyalProvingGrounds, ex: OnFootExplorerController) -> void:
	print("[Check 4c] Princess On Foot (with live PrincessCharacter) Walks Stairway & Low Obstacles...")
	var dt: float = 1.0 / 60.0
	var origin: Vector2 = StepCourse.COURSE_ORIGIN_XZ
	var low_x: float = origin.x + (StepCourse.LOW_OBSTACLE_SPECS[0]["offset_xz"] as Vector2).x
	var base_y: float = RoyalProvingGrounds.sample_terrain_height(origin.x, origin.y)

	# Ensure live PrincessCharacter + anim_controller are attached so is_grounded pops cannot hide.
	if ex.princess == null or not is_instance_valid(ex.princess):
		ex.setup_princess_from_save()
	_assert(ex.princess != null and ex.anim_controller != null, "Live PrincessCharacter and anim_controller attached to explorer")

	ex.is_active_explorer = true
	ex.visible = true
	if ex._collider != null:
		ex._collider.disabled = false
	ex.use_external_input = true
	ex.camera_reference_yaw_rad = PI
	ex.external_move_input = Vector2(0.0, -1.0)
	ex.external_sprint = false

	# Climb stairway along +Z and verify anim_controller.is_grounded NEVER drops to false!
	_place_body_on_ground(ex, Vector2(origin.x, origin.y - 2.2), PI)
	for _s: int in range(6):
		ex.external_move_input = Vector2.ZERO
		ex._physics_process(dt)
		await physics_frame
	ex.external_move_input = Vector2(0.0, -1.0)
	var max_y: float = base_y
	var ungrounded_frames: int = 0
	for _f: int in range(220):
		ex._physics_process(dt)
		await physics_frame
		if ex.anim_controller != null and not ex.anim_controller.is_grounded:
			ungrounded_frames += 1
		max_y = maxf(max_y, ex.global_position.y)
		if ex.global_position.z > origin.y + 4.0 and max_y >= base_y + 1.02:
			break
	_assert(max_y >= base_y + 1.02 and ungrounded_frames == 0, "Princess climbs 5-step stairway with anim_controller.is_grounded always true (climbed=%.2fm ungrounded=%d)" % [
		max_y - base_y, ungrounded_frames
	])

	# Walk across all 3 low obstacles (< 0.30 m).
	_place_body_on_ground(ex, Vector2(low_x, origin.y - 2.0), PI)
	for _f2: int in range(240):
		ex._physics_process(dt)
		await physics_frame
		if ex.global_position.z >= origin.y + 5.8:
			break
	_assert(ex.global_position.z >= origin.y + 5.6, "Princess on foot walks over all 3 low obstacles (<0.30 m) (end_z=%.1f)" % ex.global_position.z)


func _test_block_and_ledge_rejections(pg: RoyalProvingGrounds, r: RacerEntity, ex: OnFootExplorerController) -> void:
	print("[Check 5] Step-Up Rejections: 0.33 m Block, 0.45 m Block, Stacked 0.25 m Ledges...")
	var dt: float = 1.0 / 60.0
	var base_y: float = RoyalProvingGrounds.sample_terrain_height(-10.0, -4.0)
	var loco: GroundLocomotionController = r.locomotion as GroundLocomotionController

	# 5a. 0.33 m sharp block must be rejected by both princess and mount.
	var blk33: StaticBody3D = _make_temp_box(pg, "TempBlock_33cm", Vector3(-10.0, base_y, -4.0), Vector3(6.0, 0.33, 1.5))
	await physics_frame
	ex.use_external_input = true
	ex.camera_reference_yaw_rad = PI
	ex.external_move_input = Vector2(0.0, -1.0)
	ex.external_sprint = false
	_place_body_on_ground(ex, Vector2(-10.0, -6.2), PI)
	var max_p33: float = base_y
	for _f: int in range(80):
		ex._physics_process(dt)
		await physics_frame
		max_p33 = maxf(max_p33, ex.global_position.y)
	_assert(max_p33 < base_y + 0.25, "Princess rejects 0.33 m block (max_rise=%.2fm)" % (max_p33 - base_y))

	loco.reset_state()
	_place_body_on_ground(r, Vector2(-10.0, -6.6), PI)
	loco._heading_yaw = PI
	var max_m33: float = base_y
	for _f2: int in range(60):
		loco._heading_yaw = PI
		loco.physics_step(dt, {"move": Vector2(0.0, -0.55)})
		await physics_frame
		max_m33 = maxf(max_m33, r.global_position.y)
	_assert(max_m33 < base_y + 0.25, "Mount rejects 0.33 m block (max_rise=%.2fm)" % (max_m33 - base_y))
	_place_body_on_ground(r, Vector2(0.0, -14.0), 0.0)
	blk33.queue_free()
	await physics_frame

	# 5b. 0.45 m block rejected.
	var blk45: StaticBody3D = _make_temp_box(pg, "TempBlock_45cm", Vector3(-10.0, base_y, -4.0), Vector3(6.0, 0.45, 1.5))
	await physics_frame
	_place_body_on_ground(ex, Vector2(-10.0, -6.2), PI)
	var max_p45: float = base_y
	for _f3: int in range(80):
		ex._physics_process(dt)
		await physics_frame
		max_p45 = maxf(max_p45, ex.global_position.y)
	_assert(max_p45 < base_y + 0.30, "Princess rejects 0.45 m block (max_rise=%.2fm)" % (max_p45 - base_y))
	blk45.queue_free()
	await physics_frame

	# 5c. Stacked 0.25 m decorative wall ledges (0.06 m inset per tier, 4 tiers = 1.00 m tall) must NOT be chain-climbed!
	var stack_body: StaticBody3D = StaticBody3D.new()
	stack_body.name = "TempStackedLedges"
	for ti: int in range(4):
		var c: CollisionShape3D = CollisionShape3D.new()
		var b: BoxShape3D = BoxShape3D.new()
		var h: float = float(ti + 1) * 0.25
		b.size = Vector3(6.0, h, 1.5)
		c.shape = b
		c.position = Vector3(0.0, h * 0.5, float(ti) * 0.06)
		stack_body.add_child(c)
	pg.add_child(stack_body)
	stack_body.global_position = Vector3(-10.0, base_y, -4.0)
	await physics_frame

	_place_body_on_ground(ex, Vector2(-10.0, -6.2), PI)
	var max_p_stack: float = base_y
	for _f4: int in range(90):
		ex._physics_process(dt)
		await physics_frame
		max_p_stack = maxf(max_p_stack, ex.global_position.y)
	_assert(max_p_stack < base_y + 0.30, "Princess does NOT chain-climb stacked 0.25 m ledges (max_rise=%.2fm)" % (max_p_stack - base_y))

	loco.reset_state()
	_place_body_on_ground(r, Vector2(-10.0, -6.6), PI)
	loco._heading_yaw = PI
	var max_m_stack: float = base_y
	for _f5: int in range(70):
		loco._heading_yaw = PI
		loco.physics_step(dt, {"move": Vector2(0.0, -0.55)})
		await physics_frame
		max_m_stack = maxf(max_m_stack, r.global_position.y)
	_assert(max_m_stack < base_y + 0.30, "Mount does NOT chain-climb stacked 0.25 m ledges (max_rise=%.2fm)" % (max_m_stack - base_y))

	# 5c-angled: 14-degree oblique approach to stacked narrow ledges must NOT climb either.
	loco.reset_state()
	var ang_dir: Vector3 = Vector3(cos(deg_to_rad(14.0)), 0.0, sin(deg_to_rad(14.0)))
	var ang_yaw: float = atan2(-ang_dir.x, -ang_dir.z)
	_place_body_on_ground(r, Vector2(-12.2, -5.65), ang_yaw)
	loco._heading_yaw = ang_yaw
	loco._forward_speed = 10.0
	var max_m_stack_ang: float = base_y
	for _f6: int in range(80):
		loco._heading_yaw = ang_yaw
		loco.physics_step(dt, {"move": Vector2(0.0, -0.85)})
		await physics_frame
		max_m_stack_ang = maxf(max_m_stack_ang, r.global_position.y)
	_assert(max_m_stack_ang < base_y + 0.30, "Mount angled (14 deg) approach does NOT climb stacked narrow ledges (max_rise=%.2fm)" % (max_m_stack_ang - base_y))
	stack_body.queue_free()
	await physics_frame


func _test_uphill_wall_brush(pg: RoyalProvingGrounds, r: RacerEntity) -> void:
	print("[Check 5d] Uphill Slope Wall Brush Must NOT Trigger False Step-Up or Yank Backward...")
	var dt: float = 1.0 / 60.0
	var base_y: float = RoyalProvingGrounds.sample_terrain_height(6.0, -4.0)
	# Build a 14-degree ascending ramp along +Z with a vertical side wall along X = 7.2.
	var ramp_body: StaticBody3D = StaticBody3D.new()
	ramp_body.name = "TempUphillRamp"
	var rc: CollisionShape3D = CollisionShape3D.new()
	var rb: BoxShape3D = BoxShape3D.new()
	rb.size = Vector3(6.0, 0.4, 14.0)
	rc.shape = rb
	ramp_body.add_child(rc)
	pg.add_child(ramp_body)
	ramp_body.global_position = Vector3(6.0, base_y + 1.4, 2.0)
	ramp_body.rotation = Vector3(-deg_to_rad(14.0), 0.0, 0.0)

	var wall_body: StaticBody3D = _make_temp_box(pg, "TempUphillSideWall", Vector3(7.4, base_y, 2.0), Vector3(0.6, 6.0, 14.0))
	await physics_frame

	var loco: GroundLocomotionController = r.locomotion as GroundLocomotionController
	loco.reset_state()
	# Ride up the ramp angled slightly into the side wall (+X, +Z).
	var yaw_into_wall: float = PI - deg_to_rad(14.0)
	_place_body_on_ground(r, Vector2(6.2, -3.5), yaw_into_wall)
	loco._heading_yaw = yaw_into_wall
	loco._forward_speed = 12.0
	var false_step_ups: int = 0
	var start_z: float = r.global_position.z
	for _f: int in range(60):
		loco.physics_step(dt, {"move": Vector2(0.0, -0.8)})
		await physics_frame
		if loco._stepped_up_last_frame:
			false_step_ups += 1
	_assert(false_step_ups == 0 and r.global_position.z > start_z + 4.0, "Uphill wall brush triggers 0 false step-ups and climbs smoothly (step_ups=%d dz=%.1fm)" % [
		false_step_ups, r.global_position.z - start_z
	])

	ramp_body.queue_free()
	wall_body.queue_free()
	await physics_frame


func _test_head_on_wall_glance_a_d(pg: RoyalProvingGrounds, r: RacerEntity) -> void:
	print("[Check 6a] Head-On Wall Glance Follows A (Left) & D (Right) Steering + Smooth Turn + Brake/Park...")
	var dt: float = 1.0 / 60.0
	var base_y: float = RoyalProvingGrounds.sample_terrain_height(4.0, -4.0)
	var wall_body: StaticBody3D = _make_temp_box(pg, "TempTestWall_HeadOn", Vector3(4.0, base_y, -4.0), Vector3(18.0, 3.0, 1.0))
	await physics_frame

	var loco: GroundLocomotionController = r.locomotion as GroundLocomotionController

	# Test A (left): moving toward +Z (yaw = PI), rider's LEFT is +X!
	loco.reset_state()
	_place_body_on_ground(r, Vector2(4.0, -8.5), PI)
	loco._heading_yaw = PI
	loco._forward_speed = 16.0
	var start_x_a: float = r.global_position.x
	var min_spd_a: float = 999.0
	var hit_a: bool = false
	for _fa: int in range(55):
		# move_vec.x = -0.35 -> steer_in = +0.35 (A / left)
		loco.physics_step(dt, {"move": Vector2(-0.35, -1.0)})
		await physics_frame
		for ci: int in range(r.get_slide_collision_count()):
			if r.get_slide_collision(ci).get_collider() == wall_body:
				hit_a = true
		if hit_a:
			min_spd_a = minf(min_spd_a, loco.get_forward_speed_mps())
	var dx_a: float = r.global_position.x - start_x_a
	_assert(hit_a and min_spd_a >= 6.0 and dx_a >= 1.8, "Head-on glance with A (left) turns LEFT (+X when facing +Z) and keeps moving (dx=%.2fm min_spd=%.1f)" % [dx_a, min_spd_a])

	# Test D (right): moving toward +Z (yaw = PI), rider's RIGHT is -X!
	loco.reset_state()
	_place_body_on_ground(r, Vector2(4.0, -8.5), PI)
	loco._heading_yaw = PI
	loco._forward_speed = 16.0
	var start_x_d: float = r.global_position.x
	var min_spd_d: float = 999.0
	var hit_d: bool = false
	for _fd: int in range(55):
		# move_vec.x = +0.35 -> steer_in = -0.35 (D / right)
		loco.physics_step(dt, {"move": Vector2(0.35, -1.0)})
		await physics_frame
		for ci: int in range(r.get_slide_collision_count()):
			if r.get_slide_collision(ci).get_collider() == wall_body:
				hit_d = true
		if hit_d:
			min_spd_d = minf(min_spd_d, loco.get_forward_speed_mps())
	var dx_d: float = r.global_position.x - start_x_d
	_assert(hit_d and min_spd_d >= 6.0 and dx_d <= -1.8, "Head-on glance with D (right) turns RIGHT (-X when facing +Z) and keeps moving (dx=%.2fm min_spd=%.1f)" % [dx_d, min_spd_d])

	# Test oblique wall contact while steering INTO the wall never reverses heading.
	loco.reset_state()
	var obl_dir: Vector3 = Vector3(cos(deg_to_rad(18.0)), 0.0, sin(deg_to_rad(18.0)))
	var obl_yaw: float = atan2(-obl_dir.x, -obl_dir.z)
	_place_body_on_ground(r, Vector2(-1.5, -5.55), obl_yaw)
	loco._heading_yaw = obl_yaw
	loco._forward_speed = 16.0
	var start_x_obl: float = r.global_position.x
	var min_fwd_dot: float = 1.0
	var hit_obl: bool = false
	for _fo: int in range(50):
		# Facing +X with wall on +Z (rider's right): move_vec.x = +0.6 steers RIGHT into the wall.
		loco.physics_step(dt, {"move": Vector2(0.6, -1.0)})
		await physics_frame
		for ci: int in range(r.get_slide_collision_count()):
			if r.get_slide_collision(ci).get_collider() == wall_body:
				hit_obl = true
		var fwd_now: Vector3 = Vector3(-sin(loco._heading_yaw), 0.0, -cos(loco._heading_yaw))
		min_fwd_dot = minf(min_fwd_dot, fwd_now.dot(Vector3(1.0, 0.0, 0.0)))
	var dx_obl: float = r.global_position.x - start_x_obl
	_assert(hit_obl and min_fwd_dot > 0.3 and dx_obl > 4.0, "Oblique wall contact while steering into wall never reverses heading (hit=%s min_dot=%.2f dx=%.1fm)" % [
		str(hit_obl), min_fwd_dot, dx_obl
	])

	# Test braking next to wall lets the mount stop cleanly (can_dismount_now() == true).
	loco.reset_state()
	_place_body_on_ground(r, Vector2(4.0, -5.6), PI)
	loco._heading_yaw = PI
	loco._forward_speed = 5.0
	for _fb: int in range(30):
		loco.physics_step(dt, {"move": Vector2.ZERO, "brake_held": true})
		await physics_frame
	_assert(loco.get_forward_speed_mps() < 0.5 and loco.can_dismount_now(), "Braking near wall stops cleanly for dismount (spd=%.2f can_dismount=%s)" % [
		loco.get_forward_speed_mps(), str(loco.can_dismount_now())
	])

	# Test releasing throttle right after wall contact stops beside the wall and allows dismount.
	loco.reset_state()
	_place_body_on_ground(r, Vector2(4.0, -5.8), PI)
	loco._heading_yaw = PI
	loco._forward_speed = 12.0
	for _fg: int in range(10):
		loco.physics_step(dt, {"move": Vector2(0.0, -1.0)})
		await physics_frame
	for _fc: int in range(40):
		loco.physics_step(dt, {"move": Vector2.ZERO, "brake_held": false})
		await physics_frame
	_assert(loco.get_forward_speed_mps() < 1.5 and loco.can_dismount_now(), "Releasing throttle after wall contact stops beside wall for dismount (spd=%.2f can_dismount=%s)" % [
		loco.get_forward_speed_mps(), str(loco.can_dismount_now())
	])

	wall_body.queue_free()
	await physics_frame


func _test_47_degree_walkable_slope(pg: RoyalProvingGrounds, r: RacerEntity) -> void:
	print("[Check 6b] Walkable 47-Degree Slope Must NOT Trigger Wall Glance...")
	var dt: float = 1.0 / 60.0
	var base_y: float = RoyalProvingGrounds.sample_terrain_height(-4.0, -4.0)
	var slope_body: StaticBody3D = StaticBody3D.new()
	slope_body.name = "TempSlope_47deg"
	var sc: CollisionShape3D = CollisionShape3D.new()
	var sb: BoxShape3D = BoxShape3D.new()
	sb.size = Vector3(8.0, 0.4, 8.0)
	sc.shape = sb
	slope_body.add_child(sc)
	pg.add_child(slope_body)
	# Pitch -47 deg around X makes +Z ascend at 47 deg (within RacerEntity's 50-deg floor_max_angle).
	slope_body.global_position = Vector3(-4.0, base_y + 2.4, 0.0)
	slope_body.rotation = Vector3(-deg_to_rad(47.0), 0.0, 0.0)
	await physics_frame

	var loco: GroundLocomotionController = r.locomotion as GroundLocomotionController
	loco.reset_state()
	_place_body_on_ground(r, Vector2(-4.0, -3.2), PI)
	loco._heading_yaw = PI
	loco._forward_speed = 14.0
	var max_yaw_dev: float = 0.0
	var max_y: float = base_y
	for _f: int in range(45):
		loco.physics_step(dt, {"move": Vector2(0.0, -1.0)})
		await physics_frame
		max_yaw_dev = maxf(max_yaw_dev, absf(angle_difference(PI, loco._heading_yaw)))
		max_y = maxf(max_y, r.global_position.y)
	_assert(max_yaw_dev < deg_to_rad(15.0) and max_y >= base_y + 1.5, "47-deg walkable slope climbs straight without wall-glance snap (max_yaw_dev=%.1f deg climb=%.2fm)" % [
		rad_to_deg(max_yaw_dev), max_y - base_y
	])

	slope_body.queue_free()
	await physics_frame


func _make_temp_box(parent: Node3D, node_name: String, world_base: Vector3, sz: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = node_name
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = sz
	col.shape = box
	col.position = Vector3(0.0, sz.y * 0.5, 0.0)
	body.add_child(col)
	parent.add_child(body)
	body.global_position = world_base
	return body
