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
