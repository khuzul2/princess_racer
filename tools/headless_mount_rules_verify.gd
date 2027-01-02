extends SceneTree

## Headless verification for MountRules:
## 1. Real StaticBody3D wall (0.4 m thick) vs real RacerEntity capsule (r=0.56, h=1.92)
##    driven by GroundLocomotionController at run speed: for every ground mount, a wall
##    0.05 m below max_clear_height_m is cleared and one 0.20 m above is not (single jump
##    for all 5 ground mounts, plus double jump for pony).
## 2. Course-design cases: 1.0 m cleared by all ground mounts; 1.4 m blocks horse,
##    requires pony double jump, and is cleared on single jump by kirin, unicorn, and lion.
## 3. Bump outcome levels ("none", "stumble", "fall"), Lion pounce 1.8x weight integration,
##    and single-source-of-truth parity with MountBumping response fields.

const GROUND_MOUNTS: Array[StringName] = [
	&"mount_horse",
	&"mount_pony",
	&"mount_unicorn",
	&"mount_lion",
	&"mount_kirin",
]

const WALL_THICKNESS_M: float = 0.4
const WALL_Z: float = -40.0

var _failures: int = 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	MountStats.reload()

	_test_rules_api_and_course_design()
	_test_bump_outcomes_and_bumping_response()
	await _test_rival_sideways_velocity_bumping()
	await _test_double_jump_profile_and_physics()
	await _test_real_wall_clearances()

	if _failures > 0:
		print("FAIL: %d mount rules check(s) failed." % _failures)
		quit(1)
		return
	print("PASS: mount rules wall clearance, course-design cases, and bump outcomes.")
	quit(0)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		print("FAIL: ", msg)


func _test_rules_api_and_course_design() -> void:
	_assert(not MountStats.has_mount(&"bump_rules"), "bump_rules section is not treated as a mount")
	_assert(not MountRules.can_clear(&"mount_pegasus", 1.0), "flying mount returns false for ground can_clear")
	_assert(is_equal_approx(MountRules.max_clear_height_m(&"mount_pegasus"), 0.0), "flying mount max_clear_height_m is 0.0")
	_assert(not MountRules.needs_double_jump(&"mount_pegasus", 1.0), "flying mount needs_double_jump is false")
	_assert(not MountRules.can_clear(&"mount_unknown", 1.0), "unknown mount returns false for can_clear")

	# Expected table single-jump heights
	_assert(is_equal_approx(MountRules.max_clear_height_m(&"mount_horse", false), 1.2), "horse single max clear = 1.2 m")
	_assert(is_equal_approx(MountRules.max_clear_height_m(&"mount_pony", false), 1.3), "pony single max clear = 1.3 m")
	_assert(MountRules.max_clear_height_m(&"mount_pony", true) >= 2.35 and MountRules.max_clear_height_m(&"mount_pony", true) <= 2.45, "pony double max clear ~= 2.4 m (got %.2f)" % MountRules.max_clear_height_m(&"mount_pony", true))
	_assert(is_equal_approx(MountRules.max_clear_height_m(&"mount_unicorn", false), 1.7), "unicorn single max clear = 1.7 m")
	_assert(is_equal_approx(MountRules.max_clear_height_m(&"mount_lion", false), 1.7), "lion single max clear = 1.7 m")
	_assert(is_equal_approx(MountRules.max_clear_height_m(&"mount_kirin", false), 2.1), "kirin single max clear = 2.1 m")

	# Course design: 1.0 m cleared by every ground mount without double jump
	for mid: StringName in GROUND_MOUNTS:
		_assert(MountRules.can_clear(mid, 1.0), "%s can_clear(1.0) == true" % String(mid))
		_assert(not MountRules.needs_double_jump(mid, 1.0), "%s needs_double_jump(1.0) == false" % String(mid))

	# Course design: 1.4 m blocks horse, needs double jump for pony, single jump for kirin/unicorn/lion
	_assert(not MountRules.can_clear(&"mount_horse", 1.4), "horse cannot clear 1.4 m")
	_assert(not MountRules.needs_double_jump(&"mount_horse", 1.4), "horse needs_double_jump(1.4) == false")
	_assert(MountRules.can_clear(&"mount_pony", 1.4), "pony can clear 1.4 m (via double jump)")
	_assert(MountRules.needs_double_jump(&"mount_pony", 1.4), "pony needs_double_jump(1.4) == true")
	_assert(not MountRules.needs_double_jump(&"mount_pony", 2.6), "pony needs_double_jump(2.6) == false (unclearable)")
	for high_mid: StringName in [&"mount_kirin", &"mount_unicorn", &"mount_lion"]:
		_assert(MountRules.can_clear(high_mid, 1.4), "%s can_clear(1.4) == true" % String(high_mid))
		_assert(not MountRules.needs_double_jump(high_mid, 1.4), "%s needs_double_jump(1.4) == false" % String(high_mid))


func _test_bump_outcomes_and_bumping_response() -> void:
	# 1. Parity with MountBumping push & speed_loss
	var out_pony: Dictionary = MountRules.bump_outcome(250.0, 600.0, 5.0)
	var expected_share: float = 600.0 / 850.0
	_assert(absf(float(out_pony["push_mps"]) - 7.0 * expected_share) < 1e-4, "bump_outcome push_mps matches MountBumping")
	_assert(absf(float(out_pony["speed_loss"]) - 0.35 * expected_share) < 1e-4, "bump_outcome speed_loss matches MountBumping")
	_assert(String(out_pony["level"]) == MountRules.LEVEL_STUMBLE, "pony vs horse at 5 m/s -> stumble (got %s)" % String(out_pony["level"]))

	# 2. Threshold edges: stumble (ratio >= 1.3, closing >= 4.0), fall (ratio >= 2.0, closing >= 9.0)
	_assert(String(MountRules.bump_outcome(500.0, 600.0, 15.0)["level"]) == MountRules.LEVEL_NONE, "ratio 1.2 < 1.3 is always none")
	_assert(String(MountRules.bump_outcome(420.0, 600.0, 3.9)["level"]) == MountRules.LEVEL_NONE, "ratio 1.43 at 3.9 m/s is none")
	_assert(String(MountRules.bump_outcome(420.0, 600.0, 4.0)["level"]) == MountRules.LEVEL_STUMBLE, "ratio 1.43 at 4.0 m/s is stumble")
	_assert(String(MountRules.bump_outcome(420.0, 600.0, 12.0)["level"]) == MountRules.LEVEL_STUMBLE, "ratio 1.43 at 12.0 m/s stays stumble (ratio < 2.0)")
	_assert(String(MountRules.bump_outcome(250.0, 600.0, 3.9)["level"]) == MountRules.LEVEL_NONE, "ratio 2.4 at 3.9 m/s is none")
	_assert(String(MountRules.bump_outcome(250.0, 600.0, 4.0)["level"]) == MountRules.LEVEL_STUMBLE, "ratio 2.4 at 4.0 m/s is stumble")
	_assert(String(MountRules.bump_outcome(250.0, 600.0, 8.9)["level"]) == MountRules.LEVEL_STUMBLE, "ratio 2.4 at 8.9 m/s is stumble")
	_assert(String(MountRules.bump_outcome(250.0, 600.0, 9.0)["level"]) == MountRules.LEVEL_FALL, "ratio 2.4 at 9.0 m/s is fall")

	# 3. MountBumping response includes closing_speed_mps, level_a, level_b and applies Lion pounce 1.8x weight
	var grounded_lh: Dictionary = MountBumping.compute_mount_bump(
		&"mount_lion", Vector3(0.0, 0.0, 0.0), false, 0.0,
		&"mount_horse", Vector3(0.4, 0.0, 0.0), false, 0.0,
		Vector3.RIGHT,
		Vector3(5.0, 0.0, -18.0), Vector3(-5.0, 0.0, -18.0)
	)
	_assert(absf(float(grounded_lh["closing_speed_mps"]) - 10.0) < 1e-4, "closing_speed_mps computed as 10.0 m/s (got %.3f)" % float(grounded_lh["closing_speed_mps"]))
	_assert(String(grounded_lh["level_a"]) == MountRules.LEVEL_NONE and String(grounded_lh["level_b"]) == MountRules.LEVEL_NONE, "grounded lion (500) vs horse (600) -> both none")

	# Pouncing lion (900 kg) vs horse (600 kg) -> ratio 1.5 -> horse stumbles at 5 m/s closing
	var pounce_lh: Dictionary = MountBumping.compute_mount_bump(
		&"mount_lion", Vector3(0.0, 0.0, 0.0), true, -2.5,
		&"mount_horse", Vector3(0.4, 0.0, 0.0), false, 0.0,
		Vector3.RIGHT,
		Vector3(5.0, 0.0, -18.0), Vector3(0.0, 0.0, -18.0)
	)
	_assert(absf(float(pounce_lh["closing_speed_mps"]) - 5.0) < 1e-4, "pouncing lion vs horse closing = 5.0 m/s (got %.3f)" % float(pounce_lh["closing_speed_mps"]))
	_assert(String(pounce_lh["level_a"]) == MountRules.LEVEL_NONE, "pouncing lion level_a == none")
	_assert(String(pounce_lh["level_b"]) == MountRules.LEVEL_STUMBLE, "horse hit by pouncing lion at 5 m/s -> stumble (got %s)" % String(pounce_lh["level_b"]))

	# Pouncing lion (900 kg) vs pony (250 kg) -> ratio 3.6 -> pony falls at 10 m/s closing
	var pounce_lp: Dictionary = MountBumping.compute_mount_bump(
		&"mount_lion", Vector3(0.0, 0.0, 0.0), true, -2.5,
		&"mount_pony", Vector3(0.4, 0.0, 0.0), false, 0.0,
		Vector3.RIGHT,
		Vector3(6.0, 0.0, -18.0), Vector3(-4.0, 0.0, -18.0)
	)
	_assert(absf(float(pounce_lp["closing_speed_mps"]) - 10.0) < 1e-4, "pouncing lion vs pony closing = 10.0 m/s (got %.3f)" % float(pounce_lp["closing_speed_mps"]))
	_assert(String(pounce_lp["level_a"]) == MountRules.LEVEL_NONE, "pouncing lion vs pony level_a == none")
	_assert(String(pounce_lp["level_b"]) == MountRules.LEVEL_FALL, "pony hit by pouncing lion at 10 m/s -> fall (got %s)" % String(pounce_lp["level_b"]))


func _test_rival_sideways_velocity_bumping() -> void:
	# 1. Rival bump sideways velocity is included in MountBumping._rival_velocity and step_race closing_speed_mps
	var ra: TailorRaceRival = TailorRaceRival.new()
	ra.rival_index = 0
	ra.mount_id = &"mount_horse"
	root.add_child(ra)
	var rb: TailorRaceRival = TailorRaceRival.new()
	rb.rival_index = 1
	rb.mount_id = &"mount_pony"
	root.add_child(rb)
	await physics_frame

	ra.global_position = Vector3(0.0, 0.0, 0.0)
	ra.global_rotation = Vector3.ZERO
	ra.current_speed_mps = 18.0
	rb.global_position = Vector3(0.4, 0.0, 0.0)
	rb.global_rotation = Vector3.ZERO
	rb.current_speed_mps = 18.0
	ra.apply_bump(0.0, Vector3(5.0, 0.0, 0.0), 0.4)
	rb.apply_bump(0.0, Vector3(-4.5, 0.0, 0.0), 0.4)

	var vel_a: Vector3 = MountBumping._rival_velocity(ra)
	var vel_b: Vector3 = MountBumping._rival_velocity(rb)
	_assert(absf(vel_a.x - 5.0) < 1e-3 and absf(vel_a.z + 18.0) < 1e-3, "rival A velocity includes +5.0 m/s bump sideways speed (got %s)" % str(vel_a))
	_assert(absf(vel_b.x + 4.5) < 1e-3 and absf(vel_b.z + 18.0) < 1e-3, "rival B velocity includes -4.5 m/s bump sideways speed (got %s)" % str(vel_b))

	var mb: MountBumping = MountBumping.new()
	var hits_fall: int = mb.step_race(1.0 / 60.0, true, null, [ra, rb])
	_assert(hits_fall == 1 and mb.last_step_bumps.size() == 1, "rival-vs-rival bump triggered with sideways bump velocities")
	if not mb.last_step_bumps.is_empty():
		var b_fall: Dictionary = mb.last_step_bumps[0]
		_assert(absf(float(b_fall["closing_speed_mps"]) - 9.5) < 1e-2, "rival bump closing_speed_mps includes sideways bump speed (expected 9.5, got %.3f)" % float(b_fall["closing_speed_mps"]))
		_assert(String(b_fall["level_b"]) == MountRules.LEVEL_FALL, "pony bumped by horse at 9.5 m/s sideways closing -> fall (got %s)" % String(b_fall["level_b"]))

	# 2. Rival lane-change sideways velocity is included in MountBumping._rival_velocity and step_race
	var trk: TrackSplineRibbon3D = TrackSplineRibbon3D.new()
	var curve: Curve3D = Curve3D.new()
	curve.add_point(Vector3(0.0, 0.0, 0.0))
	curve.add_point(Vector3(0.0, 0.0, -200.0))
	trk.curve = curve
	trk.road_width_m = 12.0
	trk.bridge_clear_radius_m = 0.0
	root.add_child(trk)
	await physics_frame

	ra.reset_to_start(10.0, trk, 0.0, 200.0)
	ra.lane_offset_m = 2.0
	ra.set("_current_lane_m", 0.0)
	ra.set("_effective_lane_m", 0.0)
	rb.reset_to_start(10.0, trk, 0.0, 200.0)
	rb.lane_offset_m = -2.0
	rb.set("_current_lane_m", 0.5)
	rb.set("_effective_lane_m", 0.5)

	var dt: float = 1.0 / 60.0
	ra.step_rival(dt, true, false, 5.0, 19.6, trk, 0.0, 200.0)
	rb.step_rival(dt, true, false, 5.0, 18.4, trk, 0.0, 200.0)
	var lat_a: float = ra.get_lateral_velocity_mps()
	var lat_b: float = rb.get_lateral_velocity_mps()
	_assert(lat_a >= 3.9, "rival A lane-change lateral speed >= 3.9 m/s (got %.3f)" % lat_a)
	_assert(lat_b <= -3.9, "rival B lane-change lateral speed <= -3.9 m/s (got %.3f)" % lat_b)
	var lc_vel_a: Vector3 = MountBumping._rival_velocity(ra)
	var lc_vel_b: Vector3 = MountBumping._rival_velocity(rb)
	_assert(lc_vel_a.x >= 3.9 and lc_vel_b.x <= -3.9, "MountBumping._rival_velocity includes lane-change sideways speed (a=%s b=%s)" % [str(lc_vel_a), str(lc_vel_b)])

	rb.global_position = ra.global_position + Vector3(0.4, 0.0, 0.0)
	rb.current_speed_mps = ra.current_speed_mps
	mb.reset()
	var hits_lc: int = mb.step_race(dt, true, null, [ra, rb])
	_assert(hits_lc == 1 and mb.last_step_bumps.size() == 1, "rival-vs-rival lane-change overlap triggered bump")
	if not mb.last_step_bumps.is_empty():
		var b_lc: Dictionary = mb.last_step_bumps[0]
		_assert(float(b_lc["closing_speed_mps"]) >= 7.8, "lane-change closing_speed_mps includes sideways speeds (got %.3f)" % float(b_lc["closing_speed_mps"]))
		_assert(String(b_lc["level_b"]) == MountRules.LEVEL_STUMBLE, "pony hit by lane-changing horse at ~8 m/s closing -> stumble (got %s)" % String(b_lc["level_b"]))

	ra.queue_free()
	rb.queue_free()
	trk.queue_free()
	await physics_frame


func _test_double_jump_profile_and_physics() -> void:
	var pony_md: MountData = ResourceLoader.load("res://data/mounts/mount_pony.tres") as MountData
	var pony_prof: MountHandlingProfile = MountHandlingProfile.create_for_mount(pony_md)
	var expected_dbl_imp: float = MountStats.jump_impulse_for_height(2.4 - 1.3)
	_assert(pony_prof.max_jumps == 2, "mount_pony profile max_jumps == 2 (got %d)" % pony_prof.max_jumps)
	_assert(absf(pony_prof.double_jump_impulse_mps - expected_dbl_imp) < 1e-4, "mount_pony double_jump_impulse_mps derived from double_jump_m - jump_m (expected %.4f, got %.4f)" % [expected_dbl_imp, pony_prof.double_jump_impulse_mps])

	var horse_md: MountData = ResourceLoader.load("res://data/mounts/mount_horse.tres") as MountData
	var horse_prof: MountHandlingProfile = MountHandlingProfile.create_for_mount(horse_md)
	_assert(horse_prof.max_jumps == 1, "mount_horse profile max_jumps == 1 (got %d)" % horse_prof.max_jumps)
	_assert(is_equal_approx(horse_prof.double_jump_impulse_mps, 0.0), "mount_horse double_jump_impulse_mps == 0.0 (got %.4f)" % horse_prof.double_jump_impulse_mps)

	# Verify changing double_jump_m in JSON directly drives physics apex (not hardcoded jump_impulse_mps * 0.92)
	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var floor_box: BoxShape3D = BoxShape3D.new()
	floor_box.size = Vector3(20.0, 2.0, 60.0)
	floor_shape.shape = floor_box
	floor_shape.position = Vector3(0.0, -1.0, 0.0)
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	await physics_frame

	var pony_default_apex: float = await _measure_free_jump_apex(&"mount_pony", true)
	print("INFO: mount_pony default double_jump apex = %.3fm (target 2.400m)" % pony_default_apex)
	_assert(absf(pony_default_apex - 2.4) < 0.06, "mount_pony default double jump apex ~= 2.4 m (got %.3f)" % pony_default_apex)

	var saved_dbl: Variant = (MountStats._cache["mount_pony"] as Dictionary).get("double_jump_m", 2.4)
	(MountStats._cache["mount_pony"] as Dictionary)["double_jump_m"] = 3.1
	var mod_prof: MountHandlingProfile = MountHandlingProfile.create_for_mount(pony_md)
	var expected_mod_imp: float = MountStats.jump_impulse_for_height(3.1 - 1.3)
	_assert(absf(mod_prof.double_jump_impulse_mps - expected_mod_imp) < 1e-4, "modified double_jump_m=3.1 updates double_jump_impulse_mps (expected %.4f, got %.4f)" % [expected_mod_imp, mod_prof.double_jump_impulse_mps])
	var pony_mod_apex: float = await _measure_free_jump_apex(&"mount_pony", true)
	print("INFO: mount_pony double_jump_m=3.1 apex = %.3fm (target 3.100m)" % pony_mod_apex)
	_assert(absf(pony_mod_apex - 3.1) < 0.08, "mount_pony double_jump_m=3.1 physics apex ~= 3.1 m (got %.3f)" % pony_mod_apex)

	(MountStats._cache["mount_pony"] as Dictionary)["double_jump_m"] = saved_dbl
	floor_body.queue_free()
	await physics_frame


func _measure_free_jump_apex(mid: StringName, use_double: bool) -> float:
	var r: RacerEntity = _make_racer(mid)
	r.global_rotation = Vector3.ZERO
	r.global_position = Vector3(0.0, 0.05, 0.0)
	var gloco: GroundLocomotionController = r.locomotion as GroundLocomotionController
	gloco.reset_state()
	for _s: int in range(6):
		r.external_input_state = {"move": Vector2.ZERO}
		await physics_frame
	var base_y: float = r.global_position.y
	var peak_y: float = base_y
	var jumped1: bool = false
	var jumped2: bool = false
	for _f: int in range(180):
		var do_j: bool = false
		if not jumped1:
			do_j = true
			jumped1 = true
		elif use_double and jumped1 and not jumped2 and r.velocity.y <= 0.15:
			do_j = true
			jumped2 = true
		r.external_input_state = {"move": Vector2.ZERO, "jump_just_pressed": do_j}
		await physics_frame
		peak_y = maxf(peak_y, r.global_position.y)
		if jumped1 and (not use_double or jumped2) and r.is_on_floor():
			break
	r.queue_free()
	await physics_frame
	return peak_y - base_y


func _test_real_wall_clearances() -> void:
	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var floor_box: BoxShape3D = BoxShape3D.new()
	floor_box.size = Vector3(20.0, 2.0, 200.0)
	floor_shape.shape = floor_box
	floor_shape.position = Vector3(0.0, -1.0, -50.0)
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)

	var wall_body: StaticBody3D = StaticBody3D.new()
	var wall_shape: CollisionShape3D = CollisionShape3D.new()
	var wall_box: BoxShape3D = BoxShape3D.new()
	wall_box.size = Vector3(12.0, 1.0, WALL_THICKNESS_M)
	wall_shape.shape = wall_box
	wall_body.add_child(wall_shape)
	root.add_child(wall_body)

	await physics_frame

	# For every ground mount: max - 0.05 m cleared, max + 0.20 m not cleared
	for mid: StringName in GROUND_MOUNTS:
		var single_max: float = MountRules.max_clear_height_m(mid, false)
		var below_single: bool = await _try_clear_wall(mid, wall_body, wall_box, single_max - 0.05, false)
		var above_single: bool = await _try_clear_wall(mid, wall_body, wall_box, single_max + 0.20, false)
		_assert(below_single, "%s clears real %.2fm wall (0.05m below single max %.2fm)" % [String(mid), single_max - 0.05, single_max])
		_assert(not above_single, "%s does NOT clear real %.2fm wall (0.20m above single max %.2fm)" % [String(mid), single_max + 0.20, single_max])

		if mid == &"mount_pony":
			var dbl_max: float = MountRules.max_clear_height_m(mid, true)
			var below_dbl: bool = await _try_clear_wall(mid, wall_body, wall_box, dbl_max - 0.05, true)
			var above_dbl: bool = await _try_clear_wall(mid, wall_body, wall_box, dbl_max + 0.20, true)
			_assert(below_dbl, "mount_pony clears real %.2fm wall with double jump (0.05m below %.2fm)" % [dbl_max - 0.05, dbl_max])
			_assert(not above_dbl, "mount_pony does NOT clear real %.2fm wall with double jump (0.20m above %.2fm)" % [dbl_max + 0.20, dbl_max])

	# Course-design real-wall checks: 1.0 m wall cleared by all, 1.4 m cases
	for mid: StringName in GROUND_MOUNTS:
		var clr_10: bool = await _try_clear_wall(mid, wall_body, wall_box, 1.0, false)
		_assert(clr_10, "%s clears real 1.0 m wall on single jump" % String(mid))

	_assert(not (await _try_clear_wall(&"mount_horse", wall_body, wall_box, 1.4, false)), "horse does NOT clear real 1.4 m wall")
	_assert(not (await _try_clear_wall(&"mount_pony", wall_body, wall_box, 1.4, false)), "pony does NOT clear real 1.4 m wall on single jump")
	_assert(await _try_clear_wall(&"mount_pony", wall_body, wall_box, 1.4, true), "pony clears real 1.4 m wall on double jump")
	for high_mid: StringName in [&"mount_kirin", &"mount_unicorn", &"mount_lion"]:
		_assert(await _try_clear_wall(high_mid, wall_body, wall_box, 1.4, false), "%s clears real 1.4 m wall on single jump" % String(high_mid))

	wall_body.queue_free()
	floor_body.queue_free()
	await physics_frame


func _make_racer(mid: StringName) -> RacerEntity:
	var r: RacerEntity = RacerEntity.new()
	r.mount_id = mid
	root.add_child(r)
	var md: MountData = ResourceLoader.load("res://data/mounts/%s.tres" % String(mid)) as MountData
	r.mount_data = md
	r.handling_profile = MountHandlingProfile.create_for_mount(md)
	r.handling_profile.reset_tuning_multipliers()
	r.call("_rebuild_locomotion_controller")
	r.is_player_controlled = true
	r.use_external_input = true
	return r


func _try_clear_wall(mid: StringName, wall_body: StaticBody3D, wall_box: BoxShape3D, wall_h: float, use_double: bool) -> bool:
	wall_box.size = Vector3(12.0, wall_h, WALL_THICKNESS_M)
	wall_body.global_position = Vector3(0.0, wall_h * 0.5, WALL_Z)

	var md: MountData = ResourceLoader.load("res://data/mounts/%s.tres" % String(mid)) as MountData
	var prof: MountHandlingProfile = MountHandlingProfile.create_for_mount(md)
	prof.reset_tuning_multipliers()
	var v0: float = prof.jump_impulse_mps
	var run_spd: float = prof.top_speed_mps
	var t_apex: float = v0 / GroundLocomotionController.GRAVITY_MPS2
	if use_double:
		var v2: float = prof.double_jump_impulse_mps if prof.double_jump_impulse_mps > 0.0 else v0 * 0.92
		t_apex += v2 / GroundLocomotionController.GRAVITY_MPS2
	var ideal_lead: float = run_spd * t_apex

	var offsets: Array[float] = [-0.6, -0.2, 0.0, 0.2, 0.6]
	var best_max_y: float = 0.0
	for off: float in offsets:
		var lead_m: float = ideal_lead + off
		var r: RacerEntity = _make_racer(mid)
		r.global_rotation = Vector3.ZERO
		var gloco: GroundLocomotionController = r.locomotion as GroundLocomotionController
		gloco.reset_state()

		var jump_z: float = WALL_Z + lead_m
		r.global_position = Vector3(0.0, 0.05, jump_z + 25.0)
		r.external_input_state = {"move": Vector2(0.0, -1.0)}
		var jumped1: bool = false
		var jumped2: bool = false
		var cleared: bool = false
		for _f: int in range(240):
			var do_j: bool = false
			if not jumped1 and r.global_position.z <= jump_z:
				do_j = true
				jumped1 = true
			elif use_double and jumped1 and not jumped2 and r.velocity.y <= 0.15:
				do_j = true
				jumped2 = true
			r.external_input_state = {"move": Vector2(0.0, -1.0), "jump_just_pressed": do_j}
			await physics_frame
			best_max_y = maxf(best_max_y, r.global_position.y)
			if jumped1 and r.is_on_floor() and r.global_position.y < 0.15:
				if r.global_position.z < WALL_Z - 1.5:
					cleared = true
					break
				if r.global_position.z > WALL_Z:
					break
		r.queue_free()
		await physics_frame
		if cleared:
			print("INFO: %s (%s) cleared %.2fm wall (measured max_y=%.3fm)" % [String(mid), "double" if use_double else "single", wall_h, best_max_y])
			return true
	print("INFO: %s (%s) blocked by %.2fm wall (measured max_y=%.3fm)" % [String(mid), "double" if use_double else "single", wall_h, best_max_y])
	return false
