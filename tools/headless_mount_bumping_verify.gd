extends SceneTree

## Headless verification for MountBumping (ground-race mount collisions,
## pair safety cooldown, Lion pounce 1.8x weight, slowdown scaling, and live
## Tailor Race forced-overlap behavior).

const PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"

var _failures: int = 0
var _tmp_root: String = ""


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_tmp_root = ProjectSettings.globalize_path("user://_mount_bumping_verify_tmp_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_tmp_root)

	_test_pure_math_and_rules()
	await _test_live_tailor_race_overlap()

	_remove_dir_recursive(_tmp_root)

	if _failures > 0:
		print("FAIL: %d mount bumping check(s) failed." % _failures)
		quit(1)
		return
	print("PASS: mount bumping math, 2s pair safety, Lion pounce, slowdown scaling, and live Tailor Race overlap.")
	quit(0)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		print("FAIL: ", msg)


func _test_pure_math_and_rules() -> void:
	MountStats.reload()

	# 1. Pony (250 kg) vs Horse (600 kg) shares, speed losses, and lateral pushes
	var resp: Dictionary = MountBumping.compute_mount_bump(
		&"mount_pony", Vector3(0.0, 0.0, 0.0), false, 0.0,
		&"mount_horse", Vector3(0.5, 0.0, 0.0), false, 0.0
	)
	var expected_pony_share: float = 600.0 / 850.0
	var expected_horse_share: float = 250.0 / 850.0
	_assert(absf(float(resp["share_a"]) - expected_pony_share) < 1e-4, "pony vs horse: pony share ~= 0.7059 (got %.4f)" % float(resp["share_a"]))
	_assert(absf(float(resp["share_b"]) - expected_horse_share) < 1e-4, "pony vs horse: horse share ~= 0.2941 (got %.4f)" % float(resp["share_b"]))
	_assert(absf(float(resp["speed_loss_a"]) - 0.35 * expected_pony_share) < 1e-4, "pony speed loss = 0.35 * share_pony")
	_assert(absf(float(resp["speed_loss_b"]) - 0.35 * expected_horse_share) < 1e-4, "horse speed loss = 0.35 * share_horse")
	_assert(absf(float(resp["push_speed_a"]) - 7.0 * expected_pony_share) < 1e-4, "pony lateral push = 7.0 * share_pony")
	_assert(absf(float(resp["push_speed_b"]) - 7.0 * expected_horse_share) < 1e-4, "horse lateral push = 7.0 * share_horse")

	var push_a: Vector3 = resp["push_vel_a"] as Vector3
	var push_b: Vector3 = resp["push_vel_b"] as Vector3
	_assert(push_a.x < 0.0 and push_b.x > 0.0 and is_equal_approx(push_a.y, 0.0) and is_equal_approx(push_b.y, 0.0), "push vectors point horizontally away from each other")

	# Speed loss never exceeds 0.35 even under extreme weight disparity
	var extreme: Dictionary = MountBumping.compute_bump_response(1.0, 100000.0, Vector3.ZERO, Vector3(0.2, 0.0, 0.0))
	_assert(float(extreme["speed_loss_a"]) <= 0.35 + 1e-6, "speed loss never exceeds 0.35 (got %.4f)" % float(extreme["speed_loss_a"]))

	# Overlap check uses half sum of widths and height difference
	var w_pony: float = MountBumping.get_mount_width_m(&"mount_pony")
	var w_horse: float = MountBumping.get_mount_width_m(&"mount_horse")
	var half_sum: float = 0.5 * (w_pony + w_horse)
	_assert(MountBumping.is_overlapping(Vector3.ZERO, w_pony, Vector3(half_sum - 0.05, 0.0, 0.0), w_horse), "horizontal distance < half sum overlaps")
	_assert(not MountBumping.is_overlapping(Vector3.ZERO, w_pony, Vector3(half_sum + 0.05, 0.0, 0.0), w_horse), "horizontal distance > half sum does not overlap")
	_assert(not MountBumping.is_overlapping(Vector3.ZERO, w_pony, Vector3(0.1, MountBumping.MAX_HEIGHT_DIFF_M + 0.5, 0.0), w_horse), "large height difference does not overlap")

	# 2. Pair safety 2 s
	var mb: MountBumping = MountBumping.new()
	_assert(not mb.is_pair_safe("player", "rival_0"), "pair starts unsafe (can bump)")
	mb.mark_pair_hit("player", "rival_0")
	_assert(mb.is_pair_safe("player", "rival_0"), "pair is safe right after hit")
	_assert(mb.is_pair_safe("rival_0", "player"), "pair safety is symmetric")
	_assert(not mb.is_pair_safe("player", "rival_1"), "unrelated pair is not safe")
	mb.step_cooldowns(1.9)
	_assert(mb.is_pair_safe("player", "rival_0"), "pair still safe at 1.9s")
	mb.step_cooldowns(0.15)
	_assert(not mb.is_pair_safe("player", "rival_0"), "pair no longer safe past 2.0s")
	mb.mark_pair_hit("player", "rival_0")
	mb.reset()
	_assert(not mb.is_pair_safe("player", "rival_0"), "reset clears pair safety")

	# 3. Lion pounce: airborne and falling counts as 1.8x weight (player or rival)
	var lion_ground: Dictionary = MountBumping.compute_mount_bump(
		&"mount_lion", Vector3.ZERO, false, 0.0,
		&"mount_horse", Vector3(0.4, 0.0, 0.0), false, 0.0
	)
	_assert(not bool(lion_ground["pounce_a"]) and is_equal_approx(float(lion_ground["weight_a_kg"]), 500.0), "grounded lion uses base 500 kg")

	var lion_ground_tick: Dictionary = MountBumping.compute_mount_bump(
		&"mount_lion", Vector3.ZERO, true, -0.45,
		&"mount_horse", Vector3(0.4, 0.0, 0.0), false, 0.0
	)
	_assert(not bool(lion_ground_tick["pounce_a"]) and is_equal_approx(float(lion_ground_tick["weight_a_kg"]), 500.0), "lion with vy=-0.45 does not pounce")

	var lion_small_drop: Dictionary = MountBumping.compute_mount_bump(
		&"mount_lion", Vector3(0.0, 0.1, 0.0), true, -0.8,
		&"mount_horse", Vector3(0.4, 0.0, 0.0), false, 0.0
	)
	_assert(not bool(lion_small_drop["pounce_a"]) and is_equal_approx(float(lion_small_drop["weight_a_kg"]), 500.0), "lion with vy=-0.8 does not pounce")

	var lion_rising: Dictionary = MountBumping.compute_mount_bump(
		&"mount_lion", Vector3(0.0, 0.8, 0.0), true, 3.0,
		&"mount_horse", Vector3(0.4, 0.0, 0.0), false, 0.0
	)
	_assert(not bool(lion_rising["pounce_a"]) and is_equal_approx(float(lion_rising["weight_a_kg"]), 500.0), "airborne rising lion does not pounce")

	var lion_pounce_a: Dictionary = MountBumping.compute_mount_bump(
		&"mount_lion", Vector3(0.0, 0.8, 0.0), true, -2.5,
		&"mount_horse", Vector3(0.4, 0.0, 0.0), false, 0.0
	)
	_assert(bool(lion_pounce_a["pounce_a"]) and is_equal_approx(float(lion_pounce_a["weight_a_kg"]), 900.0), "falling lion A counts as 1.8x weight (900 kg)")
	_assert(absf(float(lion_pounce_a["share_a"]) - (600.0 / 1500.0)) < 1e-4, "pouncing lion share = 0.40 vs horse")
	_assert(absf(float(lion_pounce_a["share_b"]) - (900.0 / 1500.0)) < 1e-4, "horse hit by pouncing lion share = 0.60")

	var lion_pounce_b: Dictionary = MountBumping.compute_mount_bump(
		&"mount_horse", Vector3.ZERO, false, 0.0,
		&"mount_lion", Vector3(0.4, 0.8, 0.0), true, -2.5
	)
	_assert(bool(lion_pounce_b["pounce_b"]) and is_equal_approx(float(lion_pounce_b["weight_b_kg"]), 900.0), "falling rival lion B counts as 1.8x weight (900 kg)")

	var pony_falling: Dictionary = MountBumping.compute_mount_bump(
		&"mount_pony", Vector3(0.0, 0.8, 0.0), true, -2.5,
		&"mount_horse", Vector3(0.4, 0.0, 0.0), false, 0.0
	)
	_assert(not bool(pony_falling["pounce_a"]) and is_equal_approx(float(pony_falling["weight_a_kg"]), 250.0), "non-lion falling mount does not get 1.8x weight")

	# 4. Shared slowdown scaling for mobs/obstacles
	var sd_500: float = MountBumping.scaled_slowdown(0.20, 500.0)
	var sd_250: float = MountBumping.scaled_slowdown(0.20, 250.0)
	var sd_600: float = MountBumping.scaled_slowdown(0.20, 600.0)
	var sd_cap_light: float = MountBumping.scaled_slowdown(0.30, 100.0)
	var sd_cap_heavy: float = MountBumping.scaled_slowdown(0.50, 500.0)
	_assert(is_equal_approx(sd_500, 0.20), "scaled_slowdown at 500 kg returns exact base_fraction (got %.4f)" % sd_500)
	_assert(sd_250 > sd_500 and sd_250 <= 0.35, "lighter mount gets more slowdown (got %.4f)" % sd_250)
	_assert(sd_600 < sd_500 and sd_600 > 0.0, "heavier mount gets less slowdown (got %.4f)" % sd_600)
	_assert(sd_cap_light <= 0.35 + 1e-6 and is_equal_approx(sd_cap_light, 0.35), "light extreme slowdown caps at 0.35 (got %.4f)" % sd_cap_light)
	_assert(is_equal_approx(sd_cap_heavy, 0.35), "base_fraction > 0.35 caps at 0.35 (got %.4f)" % sd_cap_heavy)
	_assert(is_equal_approx(MountBumping.scaled_slowdown(0.0, 250.0), 0.0), "zero base_fraction stays zero")

	# 4b. Obstacle slowdown weight scaling (cap 0.60, 500 kg unchanged)
	var obs_500: float = RaceObstacles.scaled_keep_factor(0.60, &"mount_lion")
	var obs_250: float = RaceObstacles.scaled_keep_factor(0.60, &"mount_pony")
	var obs_600: float = RaceObstacles.scaled_keep_factor(0.60, &"mount_horse")
	var obs_cap: float = 1.0 - MountBumping.scaled_slowdown(0.40, 100.0, RaceObstacles.MAX_OBSTACLE_SLOWDOWN_FRACTION)
	_assert(is_equal_approx(obs_500, 0.60), "obstacle keep factor at 500 kg unchanged (got %.4f)" % obs_500)
	_assert(obs_250 < obs_500 and obs_250 >= 0.40 - 1e-4, "lighter pony keeps less speed on obstacle (got %.4f)" % obs_250)
	_assert(obs_600 > obs_500 and obs_600 < 0.95, "heavier horse keeps more speed on obstacle (got %.4f)" % obs_600)
	_assert(is_equal_approx(obs_cap, 0.40), "extreme light obstacle slowdown caps at 0.60 loss -> 0.40 keep (got %.4f)" % obs_cap)

	# 5. Nose-to-tail bump: MountBumping decides opposite sideways kicks once per pair;
	#    GroundLocomotionController stays purely lateral, never reverses/boosts or exceeds loss.
	var nt_resp: Dictionary = MountBumping.compute_bump_response(
		500.0, 500.0, Vector3(0.0, 0.0, 0.4), Vector3(0.0, 0.0, 0.0), Vector3.RIGHT
	)
	var nt_push_a: Vector3 = nt_resp["push_vel_a"] as Vector3
	var nt_push_b: Vector3 = nt_resp["push_vel_b"] as Vector3
	var nt_spd_a: float = float(nt_resp["push_speed_a"])
	var nt_spd_b: float = float(nt_resp["push_speed_b"])
	_assert(nt_push_a.x * nt_push_b.x < 0.0, "nose-to-tail bump pushes pair to opposite sides (a=%s b=%s)" % [str(nt_push_a), str(nt_push_b)])
	_assert(absf(nt_push_a.x) >= MountBumping.MIN_LATERAL_FRACTION * nt_spd_a - 1e-3 and absf(nt_push_b.x) >= MountBumping.MIN_LATERAL_FRACTION * nt_spd_b - 1e-3, "nose-to-tail bump gives both riders >= 25%% sideways kick")

	var rear_body: CharacterBody3D = CharacterBody3D.new()
	root.add_child(rear_body)
	var rear_prof: MountHandlingProfile = MountHandlingProfile.new()
	rear_prof.mount_id = &"mount_horse"
	rear_prof.top_speed_mps = 19.6
	rear_prof.accel_mps2 = 17.2
	var rear_ctrl: GroundLocomotionController = GroundLocomotionController.new()
	rear_body.add_child(rear_ctrl)
	rear_ctrl.setup_controller(rear_body, rear_prof)
	var front_body: CharacterBody3D = CharacterBody3D.new()
	root.add_child(front_body)
	var front_ctrl: GroundLocomotionController = GroundLocomotionController.new()
	front_body.add_child(front_ctrl)
	front_ctrl.setup_controller(front_body, rear_prof)
	var dt_r: float = 1.0 / 60.0
	for _rf: int in range(90):
		rear_ctrl.physics_step(dt_r, {"move": Vector2(0.0, -1.0)})
		front_ctrl.physics_step(dt_r, {"move": Vector2(0.0, -1.0)})
	var spd_pre_rear: float = rear_ctrl.get_forward_speed_mps()
	_assert(spd_pre_rear > 15.0, "rear-end test reached speed (%.2f)" % spd_pre_rear)
	rear_ctrl.apply_bump(0.18, nt_push_a, 0.4)
	front_ctrl.apply_bump(0.18, nt_push_b, 0.4)
	var expected_after_rear: float = spd_pre_rear * (1.0 - 0.18)
	var bump_v_rear: Vector3 = rear_ctrl.get("_bump_push_vel") as Vector3
	var bump_v_front: Vector3 = front_ctrl.get("_bump_push_vel") as Vector3
	_assert(absf(bump_v_rear.z) < 1e-4 and absf(bump_v_rear.x) >= MountBumping.MIN_LATERAL_FRACTION * nt_spd_a - 1e-3, "rear-end bump push is purely lateral with minimum sideways kick (got %s)" % str(bump_v_rear))
	_assert(bump_v_rear.x * bump_v_front.x < 0.0, "nose-to-tail pair pushed to opposite sides after apply_bump (rear=%s front=%s)" % [str(bump_v_rear), str(bump_v_front)])
	rear_ctrl.physics_step(dt_r, {"move": Vector2(0.0, -1.0)})
	var spd_post_rear: float = rear_ctrl.get_forward_speed_mps()
	_assert(spd_post_rear >= expected_after_rear - 0.05 and spd_post_rear <= spd_pre_rear, "rear-end bump never pushes backwards, boosts, or loses more than intended (pre=%.2f exp=%.2f post=%.2f)" % [spd_pre_rear, expected_after_rear, spd_post_rear])
	# Push straight forwards (-Z when facing -Z) must not boost player either
	rear_ctrl.apply_bump(0.15, Vector3(0.0, 0.0, -6.0), 0.4)
	var spd_post_fwd_push: float = rear_ctrl.get_forward_speed_mps()
	_assert(spd_post_fwd_push <= spd_post_rear * (1.0 - 0.15) + 0.05, "front-directed bump never boosts forward speed (%.2f vs %.2f)" % [spd_post_fwd_push, spd_post_rear])
	rear_body.queue_free()
	front_body.queue_free()


func _test_live_tailor_race_overlap() -> void:
	var sm: Node = root.get_node_or_null("SaveManager")
	_assert(sm != null, "SaveManager autoload present")
	if sm == null:
		return

	var case_dir: String = _tmp_root.path_join("live_overlap")
	DirAccess.make_dir_recursive_absolute(case_dir)
	sm.call("set_roster_base_dir", case_dir)

	var std_res: Dictionary = sm.call("create_character", "Princess Bumper", CharacterRoster.MODE_STANDARD) as Dictionary
	_assert(bool(std_res.get("ok", false)), "created Standard princess in throwaway save folder")
	var active_id: String = String(sm.call("get_active_character_id"))
	_assert(sm.call("finish_character_creation", active_id, "palace", "mount_horse", "mount_pegasus") == OK, "finished Standard princess creation")

	var pg_packed: PackedScene = ResourceLoader.load(PROVING_GROUNDS_SCENE) as PackedScene
	_assert(pg_packed != null, "Loaded royal_proving_grounds.tscn")
	if pg_packed == null:
		return

	SoloRace.request_next_proving_grounds_as_tailor_race()
	var pg: RoyalProvingGrounds = pg_packed.instantiate() as RoyalProvingGrounds
	root.add_child(pg)
	for _i: int in range(6):
		await physics_frame
		await process_frame

	var sr: SoloRace = pg.solo_race
	_assert(sr != null and sr.is_tailor_race() and sr.mount_bumping != null, "Tailor Race active with MountBumping")
	if sr == null or sr.rivals.is_empty() or pg.active_racer == null:
		pg.queue_free()
		return

	# Advance past 3s countdown into RACING
	for _c: int in range(200):
		await physics_frame
		await process_frame
		if sr.rules.is_racing():
			break
	_assert(sr.rules.is_racing(), "race reached RACING state")

	var player: RacerEntity = pg.active_racer
	var gloco: GroundLocomotionController = player.locomotion as GroundLocomotionController
	var rv: TailorRaceRival = sr.rivals[0]
	_assert(gloco != null, "player uses GroundLocomotionController")
	if gloco == null:
		pg.queue_free()
		return

	# Drive player forward for ~45 frames so both player and rival are moving at speed
	player.use_external_input = true
	player.external_input_state = {"move": Vector2(0.0, -1.0)}
	for _m: int in range(45):
		await physics_frame
		await process_frame

	var p_spd_before: float = gloco.get_forward_speed_mps()
	var r_spd_before: float = rv.current_speed_mps
	_assert(p_spd_before > 8.0 and r_spd_before > 8.0, "both player (%.2f) and rival (%.2f) moving before forced overlap" % [p_spd_before, r_spd_before])

	# Force a side-by-side overlap: place player 0.30m to the left of rival 0, aligned with rival heading
	var rv_right: Vector3 = rv.global_transform.basis.x
	rv_right.y = 0.0
	rv_right = rv_right.normalized() if rv_right.length_squared() > 1e-5 else Vector3.RIGHT
	var rv_fwd: Vector3 = -rv.global_transform.basis.z
	rv_fwd.y = 0.0
	rv_fwd = rv_fwd.normalized() if rv_fwd.length_squared() > 1e-5 else Vector3.FORWARD

	player.global_position = rv.global_position - rv_right * 0.30
	player.global_rotation = Vector3(0.0, atan2(-rv_fwd.x, -rv_fwd.z), 0.0)
	gloco.sync_heading_from_racer()
	player.velocity = rv_fwd * p_spd_before

	var initial_sep_xz: float = Vector2(player.global_position.x - rv.global_position.x, player.global_position.z - rv.global_position.z).length()
	var bumps_before: int = sr.mount_bumping.total_bumps
	var prev_rv_lap_s: float = rv.lap_s
	var rv_went_backwards: bool = false

	# Step 1 physics + process frame so _physics_process (MountBumping.step_race) completes,
	# then 1 more physics_frame so _process (rv.step_rival) completes with the new speed penalty.
	await physics_frame
	await process_frame
	var p_spd_after_bump: float = gloco.get_forward_speed_mps()
	await physics_frame
	var r_spd_after_bump: float = rv.current_speed_mps
	if rv.lap_s < prev_rv_lap_s - 1e-5:
		rv_went_backwards = true
	prev_rv_lap_s = rv.lap_s

	_assert(sr.mount_bumping.total_bumps > bumps_before, "forced overlap triggered a bump")
	_assert(sr.mount_bumping.is_pair_safe("player", "rival_%d" % rv.rival_index), "player-rival pair is now safe for 2s")
	_assert(p_spd_after_bump < p_spd_before * 0.95, "player slowed on bump (before=%.2f, after=%.2f)" % [p_spd_before, p_spd_after_bump])
	_assert(r_spd_after_bump < r_spd_before * 0.95, "rival slowed on bump (before=%.2f, after=%.2f)" % [r_spd_before, r_spd_after_bump])

	# Step ~18 frames (~0.30s) and verify they moved apart and rival never went backwards
	var max_sep_xz: float = initial_sep_xz
	for _s: int in range(18):
		await physics_frame
		await process_frame
		if rv.lap_s < prev_rv_lap_s - 1e-5:
			rv_went_backwards = true
		prev_rv_lap_s = rv.lap_s
		var sep_xz: float = Vector2(player.global_position.x - rv.global_position.x, player.global_position.z - rv.global_position.z).length()
		max_sep_xz = maxf(max_sep_xz, sep_xz)

	_assert(max_sep_xz > initial_sep_xz + 0.45, "bump moved player and rival apart (start=%.2fm, max=%.2fm)" % [initial_sep_xz, max_sep_xz])
	_assert(not rv_went_backwards, "rival lap_s never went backwards after bump")

	# 6. Rival combined lane offset (lane + bump) stays clamped inside bridge parapet and road width
	var st_trk: TrackSplineRibbon3D = pg.spline_track
	var tlen: float = st_trk.get_total_length_m()
	var a0_s: float = float(sr.get("_arch0_spline_s"))
	var br_proj: Dictionary = st_trk.project_world_point(Vector3(st_trk.bridge_center_xz.x, 0.0, st_trk.bridge_center_xz.y))
	var br_lap_s: float = fposmod(float(br_proj["progress_01"]) * tlen - a0_s, tlen)
	rv.set("_current_lane_m", 3.5)
	rv.set("_bump_lateral_offset_m", 4.0)
	rv.call("_place_on_spline", br_lap_s, st_trk, a0_s, tlen, 0.0)
	var br_coords: Dictionary = RaceObstacles.compute_road_coords(st_trk, a0_s, tlen, rv.global_position, br_lap_s)
	var max_br_lat: float = st_trk.bridge_inner_half_width_m - 0.75
	_assert(absf(float(br_coords["lateral_m"])) <= max_br_lat + 0.06, "rival lateral offset on bridge clamped <= %.2fm (got %.2fm)" % [max_br_lat, absf(float(br_coords["lateral_m"]))])

	var road_lap_s: float = fposmod(br_lap_s + 120.0, tlen)
	rv.set("_current_lane_m", -3.5)
	rv.set("_bump_lateral_offset_m", -4.0)
	rv.call("_place_on_spline", road_lap_s, st_trk, a0_s, tlen, 0.0)
	var rd_coords: Dictionary = RaceObstacles.compute_road_coords(st_trk, a0_s, tlen, rv.global_position, road_lap_s)
	var max_rd_lat: float = st_trk.road_width_m * 0.5 - 0.7
	_assert(absf(float(rd_coords["lateral_m"])) <= max_rd_lat + 0.06, "rival lateral offset on road clamped <= %.2fm (got %.2fm)" % [max_rd_lat, absf(float(rd_coords["lateral_m"]))])

	# 7. Bumped rival obstacle hit & jump avoidance use effective (drawn) lane, not raw _current_lane_m
	if sr.obstacles != null:
		var blk_idx: int = -1
		var low_idx: int = -1
		for oi: int in range(sr.obstacles.entries.size()):
			var k: String = String(sr.obstacles.entries[oi]["kind"])
			if blk_idx < 0 and k == RaceObstacles.KIND_BLOCKER:
				blk_idx = oi
			elif low_idx < 0 and k == RaceObstacles.KIND_LOW:
				low_idx = oi
		var saved_lane_off: float = rv.lane_offset_m
		if blk_idx >= 0:
			var blk: Dictionary = sr.obstacles.entries[blk_idx]
			var blk_s: float = float(blk["lap_s"])
			var blk_lat: float = float(blk["lateral_m"])
			var clear_lane: float = -2.2 if blk_lat >= 0.0 else 2.2
			sr.obstacles.reset_hit_state()
			rv.reset_to_start(blk_s - 0.4, st_trk, a0_s, tlen)
			rv.lane_offset_m = clear_lane
			rv.set("_current_lane_m", clear_lane)
			rv.set("_bump_lateral_offset_m", blk_lat - clear_lane)
			rv.call("_place_on_spline", blk_s - 0.4, st_trk, a0_s, tlen, 0.0)
			for _bs: int in range(6):
				rv.step_rival(1.0 / 60.0, true, false, 10.0, 19.6, st_trk, a0_s, tlen, [], sr.obstacles)
			_assert(sr.obstacles.has_triggered("rival_%d" % rv.rival_index, blk_idx) and rv.is_stumbling(), "rival bumped into blocker lane triggers obstacle hit via effective lane")
		if low_idx >= 0:
			var low_o: Dictionary = sr.obstacles.entries[low_idx]
			var low_s: float = float(low_o["lap_s"])
			var low_lat: float = float(low_o["lateral_m"])
			var clear_low: float = -2.4 if low_lat >= 0.0 else 2.4
			var saved_fail_low: float = sr.obstacles.rival_fail_chance_low
			sr.obstacles.rival_fail_chance_low = 0.0
			sr.obstacles.reset_hit_state()
			rv.reset_to_start(low_s - 3.5, st_trk, a0_s, tlen)
			rv.lane_offset_m = clear_low
			rv.set("_current_lane_m", clear_low)
			rv.set("_bump_lateral_offset_m", low_lat - clear_low)
			rv.call("_place_on_spline", low_s - 3.5, st_trk, a0_s, tlen, 0.0)
			rv.step_rival(1.0 / 60.0, true, false, 10.0, 19.6, st_trk, a0_s, tlen, [], sr.obstacles)
			_assert(rv.is_airborne(), "rival bumped into low fence lane jumps via effective lane avoidance")
			sr.obstacles.rival_fail_chance_low = saved_fail_low
		rv.lane_offset_m = saved_lane_off

	# Restart clears bump state
	sr.restart_race(false)
	_assert(sr.mount_bumping.total_bumps == 0 and not sr.mount_bumping.is_pair_safe("player", "rival_%d" % rv.rival_index), "restart_race resets MountBumping state")

	player.use_external_input = false
	pg.queue_free()
	await process_frame


func _remove_dir_recursive(path: String) -> void:
	if path.is_empty() or not DirAccess.dir_exists_absolute(path):
		return
	var d: DirAccess = DirAccess.open(path)
	if d == null:
		return
	d.list_dir_begin()
	var nm: String = d.get_next()
	while not nm.is_empty():
		if nm != "." and nm != "..":
			var full: String = path.path_join(nm)
			if d.current_is_dir():
				_remove_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		nm = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(path)
