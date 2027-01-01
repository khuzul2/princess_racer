extends SceneTree

## Headless verification for Race Obstacles (Solo Race & Tailor Race on Proving Grounds):
## 1. data/racing/obstacles.json validity, count (8-12), mix of low + blocker, kit props only.
## 2. Spacing & clearance rules on the real Proving Grounds track:
##    - >= 3.5 m continuous free road width at every obstacle,
##    - >= 25 m from arches, start/finish, and jump ramps,
##    - none on the bridge or bridge corridor,
##    - zero solid colliders on obstacle props.
## 3. Free riding has zero obstacles; leaving a race removes obstacles.
## 4. Hit slows speed by ~40%, blocks sprint/accel for ~1 s, recovers normally,
##    triggers once per pass (no repeat while standing in it), resets on restart,
##    and does not advance while paused or during countdown.
## 5. Every ground mount (pony, horse, unicorn, kirin, lion) clears every low obstacle
##    with its normal jump with a fair timing window at sprint speed (~27 m/s).
## 6. Tailor Race rivals smoothly steer around blockers, jump low obstacles (leap visuals),
##    and deterministically fail some obstacles and stumble the same way.

const PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"
const ALLOWED_PROPS: Array[String] = [
	"res://assets/tracks/kit/kit_split_rail_fence.glb",
	"res://assets/tracks/kit/kit_ph_moss_limestone_boulder_a.glb",
	"res://assets/tracks/kit/kit_ph_moss_limestone_boulder_b.glb",
	"res://assets/tracks/kit/kit_trackside_cluster.glb",
]

var _failures: int = 0
var _tmp_root: String = ""


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_tmp_root = ProjectSettings.globalize_path("user://_race_obstacles_verify_tmp_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_tmp_root)

	_test_data_valid_and_deterministic_ai()
	_test_all_ground_mounts_clear_low_obstacles()
	_test_ground_controller_stumble_and_recovery()
	await _test_scene_obstacles_rules_free_roam_and_rivals()

	_remove_dir_recursive(_tmp_root)

	if _failures > 0:
		print("FAIL: %d race obstacle check(s) failed." % _failures)
		quit(1)
		return
	print("PASS: race obstacles data, spacing/clearance, free-roam absence, stumble/recovery, all ground mount jumps, and rival avoidance/failure.")
	quit(0)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		print("FAIL: ", msg)


func _test_data_valid_and_deterministic_ai() -> void:
	var cfg: Dictionary = RaceObstacles.load_config()
	_assert(not cfg.is_empty(), "data/racing/obstacles.json loaded and parsed as Dictionary")
	var obs_node: RaceObstacles = RaceObstacles.new()
	obs_node.apply_config(cfg)

	var count: int = obs_node.entries.size()
	_assert(count >= 8 and count <= 12, "obstacle count is 8..12 (got %d)" % count)
	_assert(absf(obs_node.stumble_speed_keep_factor - 0.60) <= 0.08, "stumble speed_keep_factor ~= 0.60 (got %.2f)" % obs_node.stumble_speed_keep_factor)
	_assert(absf(obs_node.stumble_duration_sec - 1.0) <= 0.25, "stumble duration_sec ~= 1.0s (got %.2f)" % obs_node.stumble_duration_sec)
	_assert(obs_node.rival_fail_chance_low > 0.0 and obs_node.rival_fail_chance_low < 1.0, "rival_fail_chance_low in (0, 1)")
	_assert(obs_node.rival_fail_chance_blocker > 0.0 and obs_node.rival_fail_chance_blocker < 1.0, "rival_fail_chance_blocker in (0, 1)")

	var low_count: int = 0
	var blocker_count: int = 0
	for i: int in range(count):
		var e: Dictionary = obs_node.entries[i]
		var kind: String = String(e["kind"])
		var prop: String = String(e["prop"])
		if kind == RaceObstacles.KIND_LOW:
			low_count += 1
		elif kind == RaceObstacles.KIND_BLOCKER:
			blocker_count += 1
		else:
			_assert(false, "obstacle %d has unknown kind '%s'" % [i, kind])
		_assert(ALLOWED_PROPS.has(prop), "obstacle %d uses allowed kit prop (%s)" % [i, prop])
		_assert(ResourceLoader.exists(prop), "obstacle %d prop exists: %s" % [i, prop])

	_assert(low_count >= 3 and blocker_count >= 3, "mix of low (%d) and blocker (%d) obstacles" % [low_count, blocker_count])

	# Deterministic per fixed seed, and fresh seed per race run
	obs_node.prepare_race_run(obs_node.rival_seed)
	var seq_a: Array[bool] = []
	var seq_b: Array[bool] = []
	for rv_i: int in range(3):
		for oi: int in range(count):
			var k: String = String(obs_node.entries[oi]["kind"])
			seq_a.append(obs_node.should_rival_fail(rv_i, oi, k))
			seq_b.append(obs_node.should_rival_fail(rv_i, oi, k))
	_assert(seq_a == seq_b, "rival obstacle failure decisions are deterministic per seed")
	obs_node.prepare_race_run()
	var run_seed_1: int = obs_node.get_run_seed()
	obs_node.prepare_race_run()
	var run_seed_2: int = obs_node.get_run_seed()
	_assert(run_seed_1 != run_seed_2, "prepare_race_run() chooses a different run seed per race (%d vs %d)" % [run_seed_1, run_seed_2])

	# Blockers are never cleared by height (even at +5.0 m)
	var blocker_idx: int = -1
	var low_idx: int = -1
	for i: int in range(count):
		var k: String = String(obs_node.entries[i]["kind"])
		if blocker_idx < 0 and k == RaceObstacles.KIND_BLOCKER:
			blocker_idx = i
		elif low_idx < 0 and k == RaceObstacles.KIND_LOW:
			low_idx = i
	if blocker_idx >= 0:
		obs_node.reset_hit_state()
		var b_obs: Dictionary = obs_node.entries[blocker_idx]
		var b_s: float = float(b_obs["lap_s"])
		var b_lat: float = float(b_obs["lateral_m"])
		var b_gnd: float = float(b_obs["ground_y"])
		var b_hit: Dictionary = obs_node.check_racer_hit("high_flyer", b_s - 0.5, b_s + 0.5, b_lat, b_gnd + 5.0, b_lat, b_gnd + 5.0)
		_assert(bool(b_hit.get("hit", false)), "blocker obstacle is never cleared by height (+5.0 m still hits)")

	# No retroactive hit after landing: cleared throughout overlapping sub-segment, landed after trailing edge
	if low_idx >= 0:
		obs_node.reset_hit_state()
		var l_obs: Dictionary = obs_node.entries[low_idx]
		var l_s: float = float(l_obs["lap_s"])
		var l_lat: float = float(l_obs["lateral_m"])
		var l_gnd: float = float(l_obs["ground_y"])
		var l_hl: float = float(l_obs["half_length_m"]) + RaceObstacles.RACER_HALF_LENGTH_M
		var retro_hit: Dictionary = obs_node.check_racer_hit("retro_land", l_s + l_hl - 0.10, l_s + l_hl + 0.50, l_lat, l_gnd, l_lat, l_gnd + 1.25)
		_assert(not bool(retro_hit.get("hit", false)), "no retroactive hit when landing after trailing edge of low obstacle")

		# Rival does not jump beside a fence they would miss (no extra 0.25m margin)
		var miss_lat: float = l_lat + float(l_obs["half_width_m"]) + RaceObstacles.RACER_HALF_WIDTH_M + 0.10
		var miss_plan: Dictionary = obs_node.compute_rival_plan(0, l_s - 4.0, miss_lat, miss_lat, false, 18.0)
		_assert(not bool(miss_plan.get("should_jump", false)), "rival does not jump beside a fence outside lateral hitbox")
	obs_node.free()


func _test_all_ground_mounts_clear_low_obstacles() -> void:
	var cfg: Dictionary = RaceObstacles.load_config()
	var obs_node: RaceObstacles = RaceObstacles.new()
	obs_node.apply_config(cfg)

	var max_low_clear_h: float = 0.0
	var max_low_half_len: float = 0.0
	var sample_low_idx: int = -1
	for i: int in range(obs_node.entries.size()):
		var e: Dictionary = obs_node.entries[i]
		if String(e["kind"]) == RaceObstacles.KIND_LOW:
			max_low_clear_h = maxf(max_low_clear_h, float(e["clearance_height_m"]))
			max_low_half_len = maxf(max_low_half_len, float(e["half_length_m"]))
			if sample_low_idx < 0:
				sample_low_idx = i

	_assert(sample_low_idx >= 0 and max_low_clear_h > 0.3, "found low obstacles with valid clearance_height_m (%.2f)" % max_low_clear_h)

	var g: float = GroundLocomotionController.GRAVITY_MPS2
	var sprint_spd: float = 27.0
	var obs_span_m: float = 2.0 * (max_low_half_len + RaceObstacles.RACER_HALF_LENGTH_M)

	for mid: StringName in RoyalProvingGrounds.GROUND_MOUNT_IDS:
		var md: MountData = ResourceLoader.load("res://data/mounts/%s.tres" % String(mid)) as MountData
		_assert(md != null, "loaded MountData for %s" % String(mid))
		if md == null:
			continue
		var prof: MountHandlingProfile = MountHandlingProfile.create_for_mount(md)
		prof.reset_tuning_multipliers()
		var v0: float = prof.jump_impulse_mps
		var peak_h: float = (v0 * v0) / (2.0 * g)
		_assert(peak_h > max_low_clear_h + 0.35, "%s normal jump peak %.2fm cleanly exceeds low clearance %.2fm" % [String(mid), peak_h, max_low_clear_h])

		var disc: float = v0 * v0 - 2.0 * g * max_low_clear_h
		var time_above_s: float = (2.0 * sqrt(maxf(0.0, disc))) / g
		var horiz_above_m: float = time_above_s * sprint_spd
		var timing_window_s: float = (horiz_above_m - obs_span_m) / sprint_spd
		_assert(timing_window_s >= 0.30, "%s has fair jump timing window at 27 m/s (window=%.3fs, horiz_above=%.2fm)" % [String(mid), timing_window_s, horiz_above_m])

		# Discrete 60 Hz ballistic simulation over the low obstacle at 27 m/s:
		# jump 5.5 m before obstacle center -> must clear with hit == false
		obs_node.reset_hit_state()
		var test_obs: Dictionary = obs_node.entries[sample_low_idx]
		var obs_s: float = float(test_obs["lap_s"])
		var obs_lat: float = float(test_obs["lateral_m"])
		var ground_y: float = float(test_obs["ground_y"])
		var dt: float = 1.0 / 60.0
		var s: float = obs_s - 5.5
		var y: float = ground_y
		var vy: float = v0
		var hit_any: bool = false
		while s < obs_s + 5.5:
			var prev_s: float = s
			s += sprint_spd * dt
			vy -= g * dt
			y = maxf(ground_y, y + vy * dt)
			var res: Dictionary = obs_node.check_racer_hit("jump_%s" % String(mid), prev_s, s, obs_lat, y)
			if bool(res.get("hit", false)):
				hit_any = true
				break
		_assert(not hit_any, "%s clears low obstacle at 27 m/s when jumping 5.5 m ahead" % String(mid))

	obs_node.free()


func _test_ground_controller_stumble_and_recovery() -> void:
	var body: CharacterBody3D = CharacterBody3D.new()
	root.add_child(body)
	var prof: MountHandlingProfile = MountHandlingProfile.new()
	prof.mount_id = &"mount_horse"
	prof.top_speed_mps = 19.6
	prof.accel_mps2 = 17.2
	prof.signature_burst_bonus_mps = 7.2
	var ctrl: GroundLocomotionController = GroundLocomotionController.new()
	body.add_child(ctrl)
	ctrl.setup_controller(body, prof)
	ctrl.race_stamina = RaceStamina.new(&"mount_horse")

	var dt: float = 1.0 / 60.0
	# Accelerate to full sprint speed
	for _i: int in range(120):
		ctrl.physics_step(dt, {"move": Vector2(0.0, -1.0), "signature_held": true})
	var spd_before: float = ctrl.get_forward_speed_mps()
	_assert(spd_before > 22.0, "reached sprint speed before stumble (%.2f m/s)" % spd_before)

	# Trigger stumble
	ctrl.apply_obstacle_stumble(0.60, 1.0)
	var spd_after: float = ctrl.get_forward_speed_mps()
	_assert(absf(spd_after / spd_before - 0.60) < 0.03, "stumble dropped speed by ~40%% (before=%.2f after=%.2f)" % [spd_before, spd_after])
	_assert(ctrl.is_stumbling(), "controller reports is_stumbling() == true")

	# During 1.0 s stumble: no sprint, no upward acceleration, no SIGNATURE gait, no drift entry/boost
	var max_spd_during: float = spd_after
	var any_sprint_during: bool = false
	var any_sig_during: bool = false
	var any_drift_during: bool = false
	for _j: int in range(54): # 0.9 s
		ctrl.physics_step(dt, {"move": Vector2(-0.6, -1.0), "signature_held": true, "jump_held": true})
		var tele: Dictionary = ctrl.get_telemetry()
		max_spd_during = maxf(max_spd_during, float(tele["speed_mps"]))
		if bool(tele["is_race_sprinting"]):
			any_sprint_during = true
		if bool(tele["is_signature_active"]):
			any_sig_during = true
		if bool(tele["is_drifting"]):
			any_drift_during = true
	_assert(max_spd_during <= spd_after + 0.05, "no acceleration during stumble (max=%.2f vs initial=%.2f)" % [max_spd_during, spd_after])
	_assert(not any_sprint_during, "no sprinting during stumble")
	_assert(not any_sig_during, "no signature rearing animation during stumble")
	_assert(not any_drift_during, "no drift entry while stumbling")

	# After 1.0 s stumble expires: recovers and accelerates + sprints normally
	for _k: int in range(75): # +1.25 s
		ctrl.physics_step(dt, {"move": Vector2(0.0, -1.0), "signature_held": true})
	var spd_recovered: float = ctrl.get_forward_speed_mps()
	_assert(not ctrl.is_stumbling(), "stumble ended after ~1.0 s")
	_assert(spd_recovered > spd_after + 6.0, "mount recovered and accelerated normally after stumble (%.2f m/s)" % spd_recovered)

	# From very low speed, player can still accelerate up to the stumbled speed cap
	ctrl.reset_state()
	for _m: int in range(8):
		ctrl.physics_step(dt, {"move": Vector2(0.0, -1.0)})
	ctrl.apply_obstacle_stumble(0.60, 1.0)
	var low_spd_start: float = ctrl.get_forward_speed_mps()
	var stumble_cap: float = prof.top_speed_mps * 0.60
	for _n: int in range(45): # 0.75 s still stumbling
		ctrl.physics_step(dt, {"move": Vector2(0.0, -1.0)})
	var low_spd_after: float = ctrl.get_forward_speed_mps()
	_assert(ctrl.is_stumbling(), "still stumbling during low-speed recovery check")
	_assert(low_spd_after > low_spd_start + 3.0 and low_spd_after <= stumble_cap + 0.05, "low-speed stumble still accelerates up to stumbled cap (start=%.2f after=%.2f cap=%.2f)" % [low_spd_start, low_spd_after, stumble_cap])

	body.queue_free()


func _test_scene_obstacles_rules_free_roam_and_rivals() -> void:
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm != null:
		var case_dir: String = _tmp_root.path_join("scene_obs")
		DirAccess.make_dir_recursive_absolute(case_dir)
		sm.call("set_roster_base_dir", case_dir)

	var pg_packed: PackedScene = ResourceLoader.load(PROVING_GROUNDS_SCENE) as PackedScene
	_assert(pg_packed != null, "loaded royal_proving_grounds.tscn")
	if pg_packed == null:
		return

	# 1. Free riding must have ZERO obstacles
	SoloRace.clear_pending_solo_race_launch()
	var pg_free: RoyalProvingGrounds = pg_packed.instantiate() as RoyalProvingGrounds
	root.add_child(pg_free)
	for _f: int in range(5):
		await physics_frame
		await process_frame
	_assert(pg_free.solo_race == null, "free riding has solo_race == null")
	_assert(not _tree_has_race_obstacles(pg_free), "free riding has zero RaceObstacles nodes")
	pg_free.queue_free()
	await process_frame
	await process_frame

	# 1b. Solo Race mode spawns obstacles, freezes during countdown/pause, and real player driving
	#     through a fence triggers stumble without a jump and clears it with a jump.
	SoloRace.request_next_proving_grounds_as_solo_race()
	var pg_solo: RoyalProvingGrounds = pg_packed.instantiate() as RoyalProvingGrounds
	root.add_child(pg_solo)
	for _fs: int in range(6):
		await physics_frame
		await process_frame
	var sr_solo: SoloRace = pg_solo.solo_race
	_assert(sr_solo != null and sr_solo.obstacles != null and not sr_solo.is_tailor_race(), "Solo Race mode spawns RaceObstacles")
	if sr_solo != null and sr_solo.obstacles != null and pg_solo.active_racer != null and pg_solo.spline_track != null:
		_assert(sr_solo.rivals.is_empty(), "Solo Race mode has no rivals")
		_assert(sr_solo.obstacles.spawned_nodes.size() == sr_solo.obstacles.entries.size(), "Solo Race spawned all obstacle props")
		# Countdown freeze check
		_assert(sr_solo.rules.state == SoloRace.SoloRaceRules.State.COUNTDOWN, "Solo Race starts in COUNTDOWN")
		_assert(sr_solo.should_freeze_racer() and pg_solo.active_racer.physics_frozen, "player frozen during countdown")
		for _cd_s: int in range(195):
			await physics_frame
			await process_frame
			if sr_solo.rules.is_racing():
				break
		_assert(sr_solo.rules.is_racing(), "Solo Race reached RACING")

		var low_idx_solo: int = -1
		for oi_s: int in range(sr_solo.obstacles.entries.size()):
			if String(sr_solo.obstacles.entries[oi_s]["kind"]) == RaceObstacles.KIND_LOW:
				low_idx_solo = oi_s
				break
		if low_idx_solo >= 0:
			var low_e: Dictionary = sr_solo.obstacles.entries[low_idx_solo]
			var st_s: TrackSplineRibbon3D = pg_solo.spline_track
			var tlen_s: float = st_s.get_total_length_m()
			var a0_s: float = float(sr_solo.get("_arch0_spline_s"))
			var r_solo: RacerEntity = pg_solo.active_racer
			var gloco_solo: GroundLocomotionController = r_solo.locomotion as GroundLocomotionController

			# Drive real player through fence WITHOUT jumping
			_place_player_before_obstacle(r_solo, sr_solo, st_s, a0_s, tlen_s, low_e, 14.0)
			r_solo.use_external_input = true
			r_solo.external_input_state = {"move": Vector2(0.0, -1.0)}
			var hit_detected: bool = false
			for _df: int in range(120):
				await physics_frame
				if sr_solo.obstacles.has_triggered("player", low_idx_solo):
					hit_detected = true
					break
			_assert(hit_detected and gloco_solo != null and gloco_solo.is_stumbling(), "driving real player through fence without jump triggers stumble via SoloRace")

			# Pause freeze check: stumble timer must not tick while paused
			if gloco_solo != null and gloco_solo.is_stumbling():
				pg_solo.hud.set_game_menu_open(true)
				await physics_frame
				var st_at_pause: float = float(gloco_solo.get("_stumble_timer"))
				for _pf: int in range(20):
					await physics_frame
					await process_frame
				_assert(is_equal_approx(float(gloco_solo.get("_stumble_timer")), st_at_pause), "player stumble timer frozen while paused (%.3f vs %.3f)" % [float(gloco_solo.get("_stumble_timer")), st_at_pause])
				pg_solo.hud.set_game_menu_open(false)
				await physics_frame

			# Drive real player through fence WITH a jump (real SoloRace path)
			var seed_before_restart: int = sr_solo.obstacles.get_run_seed()
			sr_solo.restart_race(false)
			_assert(sr_solo.obstacles.get_run_seed() != seed_before_restart, "restart_race chooses a new rival run seed")
			for _cd_s2: int in range(195):
				await physics_frame
				await process_frame
				if sr_solo.rules.is_racing():
					break
			_place_player_before_obstacle(r_solo, sr_solo, st_s, a0_s, tlen_s, low_e, 22.0)
			r_solo.use_external_input = true
			var jumped_once: bool = false
			var passed_fence: bool = false
			for _dj: int in range(180):
				var cur_c: Dictionary = RaceObstacles.compute_road_coords(st_s, a0_s, tlen_s, r_solo.global_position, float(low_e["lap_s"]) - 10.0)
				var ahead_m: float = float(low_e["lap_s"]) - float(cur_c["lap_s"])
				var do_jump: bool = (not jumped_once) and ahead_m <= 5.5 and ahead_m >= 2.0
				if do_jump:
					jumped_once = true
				r_solo.external_input_state = {"move": Vector2(0.0, -1.0), "jump_just_pressed": do_jump, "jump_held": false}
				await physics_frame
				if ahead_m < -6.0 and r_solo.is_on_floor():
					passed_fence = true
					break
			r_solo.use_external_input = false
			r_solo.external_input_state = {}
			_assert(jumped_once and passed_fence, "real player jumped and landed past fence (jumped=%s passed=%s)" % [str(jumped_once), str(passed_fence)])
			_assert(not sr_solo.obstacles.has_triggered("player", low_idx_solo) and (gloco_solo == null or not gloco_solo.is_stumbling()), "jumping over fence clears it without stumble or retroactive landing hit")
	pg_solo.queue_free()
	await process_frame
	await process_frame

	# 2. Tailor Race spawns obstacles, satisfies all spacing/clearance/collider rules,
	#    handles player hit/single-trigger/restart/pause, and rivals avoid + sometimes fail.
	SoloRace.request_next_proving_grounds_as_tailor_race()
	var pg: RoyalProvingGrounds = pg_packed.instantiate() as RoyalProvingGrounds
	root.add_child(pg)
	for _i: int in range(6):
		await physics_frame
		await process_frame

	var sr: SoloRace = pg.solo_race
	_assert(sr != null and sr.obstacles != null, "Tailor Race spawned RaceObstacles")
	if sr == null or sr.obstacles == null:
		pg.queue_free()
		return

	var obs: RaceObstacles = sr.obstacles
	var st: TrackSplineRibbon3D = pg.spline_track
	var total_len: float = st.get_total_length_m()
	var arch0_s: float = float(sr.get("_arch0_spline_s"))
	var rw: float = st.road_width_m
	_assert(obs.spawned_nodes.size() == obs.entries.size(), "every obstacle spawned its visual prop (%d/%d)" % [obs.spawned_nodes.size(), obs.entries.size()])

	# Zero solid colliders on obstacle props
	for n: Node3D in obs.spawned_nodes:
		_assert(not _has_collision_nodes(n), "obstacle prop '%s' has zero solid colliders" % n.name)

	# Collect arch lap_s and ramp lap_s
	var forbidden_s: Array[Dictionary] = []
	for ar: TrackSpeedArch3D in pg.checkpoint_arches:
		var pr: Dictionary = st.project_world_point(ar.global_position)
		var ls: float = fposmod(float(pr["progress_01"]) * total_len - arch0_s, total_len)
		forbidden_s.append({"label": "arch_%d" % ar.checkpoint_index, "s": ls})
	var kit_c: Node = pg.get("_kit_container") as Node
	if kit_c != null:
		for ch: Node in kit_c.get_children():
			if ch is TrackJumpRamp3D:
				var rn: Node3D = ch as Node3D
				var pr: Dictionary = st.project_world_point(rn.global_position)
				var ls: float = fposmod(float(pr["progress_01"]) * total_len - arch0_s, total_len)
				forbidden_s.append({"label": rn.name, "s": ls})

	# Check spacing, clearance, bridge avoidance, and on-road placement
	for i: int in range(obs.entries.size()):
		var e: Dictionary = obs.entries[i]
		var eid: String = String(e["id"])
		var es: float = float(e["lap_s"])
		var elat: float = float(e["lateral_m"])
		var ehw: float = float(e["half_width_m"])
		var free_w: float = RaceObstacles.get_free_road_width_m(e, rw)
		_assert(free_w >= 3.5, "obstacle %s leaves >= 3.5m free road width (got %.2fm)" % [eid, free_w])
		_assert(absf(elat) + ehw <= rw * 0.5 + 0.15, "obstacle %s stays within road width (edge=%.2fm vs half_road=%.2fm)" % [eid, absf(elat) + ehw, rw * 0.5])

		for fb: Dictionary in forbidden_s:
			var fs: float = float(fb["s"])
			var d_circ: float = minf(absf(es - fs), total_len - absf(es - fs))
			_assert(d_circ >= 25.0, "obstacle %s (s=%.1f) is >= 25m from %s (s=%.1f, dist=%.1fm)" % [eid, es, String(fb["label"]), fs, d_circ])

		var wp: Vector3 = e["world_pos"] as Vector3
		var d_br: float = Vector2(wp.x, wp.z).distance_to(st.bridge_center_xz)
		_assert(d_br >= 22.0, "obstacle %s is clear of bridge corridor (d_br=%.1fm)" % [eid, d_br])

		for j: int in range(i + 1, obs.entries.size()):
			var os: float = float(obs.entries[j]["lap_s"])
			var d_pair: float = minf(absf(es - os), total_len - absf(es - os))
			_assert(d_pair >= 30.0, "obstacles %s and %s are well spaced (%.1fm)" % [eid, String(obs.entries[j]["id"]), d_pair])

	# Single-hit-per-pass check (standing in obstacle does not re-trigger) & restart resets hit state
	var e0: Dictionary = obs.entries[0]
	var e0_s: float = float(e0["lap_s"])
	var e0_lat: float = float(e0["lateral_m"])
	var e0_y: float = float(e0["ground_y"])
	var hit1: Dictionary = obs.check_racer_hit("player", e0_s - 0.5, e0_s + 0.2, e0_lat, e0_y)
	_assert(bool(hit1.get("hit", false)), "first pass through obstacle triggers hit")
	var hit2: Dictionary = obs.check_racer_hit("player", e0_s, e0_s + 0.1, e0_lat, e0_y)
	_assert(not bool(hit2.get("hit", false)), "standing inside obstacle does NOT trigger a second hit")
	sr.restart_race(false)
	_assert(not obs.has_triggered("player", 0), "restart_race resets all obstacle hit state")

	# Countdown: rivals do not stumble or change lane
	for _cd: int in range(195):
		await physics_frame
		await process_frame
		if sr.rules.is_racing():
			break
	_assert(sr.rules.is_racing(), "Tailor Race reached RACING")

	# Simulate rivals across a full lap to verify smooth lane avoidance, jumping over low obstacles,
	# leap animation activation, smooth speed recovery, and deterministic failure + stumble
	obs.prepare_race_run(obs.rival_seed)
	var dt: float = 1.0 / 60.0
	var max_lane_delta_step: float = 0.0
	var rival_jumped_low: bool = false
	var rival_leap_anim_active: bool = false
	var rival_dodged_blocker: bool = false
	var rival_stumbled_count: int = 0
	var max_recovery_speed_jump: float = 0.0
	var prev_stumbling: Array[bool] = [false, false, false]
	var prev_speeds: Array[float] = [0.0, 0.0, 0.0]
	var prev_lanes: Array[float] = []
	for rv: TailorRaceRival in sr.rivals:
		prev_lanes.append(float(rv.get("_current_lane_m")))

	var sim_elapsed: float = 0.0
	var base_top: float = 19.6
	for _step_i: int in range(3600): # up to 60 s simulated
		sim_elapsed += dt
		var all_fin: bool = true
		for idx: int in range(sr.rivals.size()):
			var rv: TailorRaceRival = sr.rivals[idx]
			if rv.finished:
				continue
			all_fin = false
			rv.step_rival(dt, true, false, sim_elapsed, base_top, st, arch0_s, total_len, [], obs)
			var cur_lane: float = float(rv.get("_current_lane_m"))
			var dl: float = absf(cur_lane - prev_lanes[idx])
			max_lane_delta_step = maxf(max_lane_delta_step, dl)
			prev_lanes[idx] = cur_lane
			if absf(cur_lane - rv.lane_offset_m) > 0.65:
				rival_dodged_blocker = true
			if bool(rv.get("_is_airborne")):
				# Check if near a low obstacle (not a ramp)
				for oe: Dictionary in obs.entries:
					if String(oe["kind"]) == RaceObstacles.KIND_LOW and absf(rv.lap_s - float(oe["lap_s"])) < 10.0:
						rival_jumped_low = true
						if rv.mount_character != null and bool(rv.mount_character.get("_leaping")):
							rival_leap_anim_active = true
			var is_st: bool = rv.is_stumbling()
			if is_st and not prev_stumbling[idx]:
				rival_stumbled_count += 1
			if prev_stumbling[idx] and not is_st:
				max_recovery_speed_jump = maxf(max_recovery_speed_jump, rv.current_speed_mps - prev_speeds[idx])
			prev_stumbling[idx] = is_st
			prev_speeds[idx] = rv.current_speed_mps
		if all_fin:
			break

	var max_allowed_step: float = obs.rival_lane_change_rate_mps * dt + 0.02
	_assert(max_lane_delta_step <= max_allowed_step, "rival lane changes are smooth (max_step=%.4fm <= %.4fm)" % [max_lane_delta_step, max_allowed_step])
	_assert(rival_dodged_blocker, "rivals steer smoothly around blockers")
	_assert(rival_jumped_low, "rivals jump over low obstacles with leap physics/visuals")
	_assert(rival_leap_anim_active, "rivals trigger mount_character.leap() animation when jumping fences")
	_assert(rival_stumbled_count >= 1, "rivals deterministically fail and stumble on some obstacles (stumbles=%d)" % rival_stumbled_count)
	_assert(max_recovery_speed_jump < 2.0, "rival speed ramps back smoothly after stumble (max_step_jump=%.2f m/s)" % max_recovery_speed_jump)

	# Leaving race cleans up obstacles
	sr.queue_free()
	await process_frame
	await process_frame
	_assert(not _tree_has_race_obstacles(pg), "leaving race removes all RaceObstacles nodes")

	pg.queue_free()
	await process_frame


func _place_player_before_obstacle(
	r: RacerEntity,
	sr: SoloRace,
	st: TrackSplineRibbon3D,
	arch0_s: float,
	total_len: float,
	obs: Dictionary,
	back_m: float
) -> void:
	var start_s: float = float(obs["lap_s"]) - back_m
	var d_sp: float = fposmod(arch0_s + start_s, total_len)
	var sample: Dictionary = TailorRaceRival.sample_road_frame(st, d_sp, total_len)
	var center_ws: Vector3 = sample["center_ws"] as Vector3
	var tang_ws: Vector3 = sample["tangent_ws"] as Vector3
	var right_ws: Vector3 = sample["right_ws"] as Vector3
	var tang_flat: Vector3 = Vector3(tang_ws.x, 0.0, tang_ws.z).normalized()
	var pos_ws: Vector3 = center_ws + right_ws * float(obs["lateral_m"])
	pos_ws.y = maxf(RoyalProvingGrounds.sample_terrain_height(pos_ws.x, pos_ws.z) + 0.08, pos_ws.y + 0.08)
	r.global_position = pos_ws
	r.global_rotation = Vector3(0.0, atan2(-tang_flat.x, -tang_flat.z), 0.0)
	r.velocity = Vector3.ZERO
	if r.locomotion != null:
		r.locomotion.reset_state()
		if r.locomotion is GroundLocomotionController:
			(r.locomotion as GroundLocomotionController).sync_heading_from_racer()
	sr.set("_has_prev_player_obstacle_s", false)


func _tree_has_race_obstacles(node: Node) -> bool:
	if node is RaceObstacles:
		return true
	for ch: Node in node.get_children():
		if _tree_has_race_obstacles(ch):
			return true
	return false


func _has_collision_nodes(node: Node) -> bool:
	if node is CollisionObject3D or node is CollisionShape3D:
		return true
	for ch: Node in node.get_children():
		if _has_collision_nodes(ch):
			return true
	return false


func _remove_dir_recursive(path: String) -> void:
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if fname != "." and fname != "..":
			var full: String = path.path_join(fname)
			if dir.current_is_dir():
				_remove_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		fname = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)
