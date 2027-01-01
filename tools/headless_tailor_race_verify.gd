extends SceneTree

## Headless verification for the Royal Proving Grounds Tailor Race:
## 1. economy.json "tailor_race" config numbers and pure place/payout rules.
## 2. Full Proving Grounds scene test in Tailor Race mode using a throwaway save folder:
##    - 3 rivals spawn with differing mounts, outfits, colours and zero collision bodies,
##    - Prince billboard banner post spawns near the finish arch,
##    - Rivals stay frozen during countdown and pause, move along the spline while racing,
##      follow terrain height, stop after finish, and never trigger arches,
##    - HUD displays live place (1st..4th of 4),
##    - 2nd place pays 75 ribbons once and awards NO Tailor Prince (result says 1st place needed),
##    - 1st place pays 100 ribbons + 1 Tailor Prince once (result shows "You snatched the Tailor Prince!",
##      count, "Level up in Princes & Crafts", and Race again / Princes & Crafts / Main menu buttons),
##    - Standard princess can then level the Tailor to Bronze (level 1, bronze tier open),
##    - Bonus when 4 Tailor Princes are already held (+100 bonus ribbons, count stays 4),
##    - Race mode does not stick on next normal entry.

const PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"

var _failures: int = 0
var _tmp_root: String = ""


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_tmp_root = ProjectSettings.globalize_path("user://_tailor_race_verify_tmp_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_tmp_root)

	_test_economy_and_pure_rules()
	await _test_scene_tailor_race_flow()

	_remove_dir_recursive(_tmp_root)

	if _failures > 0:
		print("FAIL: %d tailor race check(s) failed." % _failures)
		quit(1)
		return
	print("PASS: tailor race rivals, pause/countdown freeze, place computation, prize rules, and Bronze level-up.")
	quit(0)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		print("FAIL: ", msg)


func _test_economy_and_pure_rules() -> void:
	Progression.reload_economy()
	var cfg: Dictionary = Progression.get_tailor_race_config()
	var factors: Variant = cfg.get("rival_speed_factors", [])
	_assert(factors is Array and (factors as Array).size() == 3, "economy.json tailor_race has 3 rival_speed_factors")
	if factors is Array and (factors as Array).size() == 3:
		_assert(is_equal_approx(float((factors as Array)[0]), 0.95), "rival 0 speed factor is 0.95")
		_assert(is_equal_approx(float((factors as Array)[1]), 0.86), "rival 1 speed factor is 0.86")
		_assert(is_equal_approx(float((factors as Array)[2]), 0.76), "rival 2 speed factor is 0.76")

	# Place computation: live & final
	_assert(SoloRace.SoloRaceRules.format_place(1, 4) == "1st of 4", "format_place(1, 4) == '1st of 4'")
	_assert(SoloRace.SoloRaceRules.format_place(2, 4) == "2nd of 4", "format_place(2, 4) == '2nd of 4'")
	_assert(SoloRace.SoloRaceRules.format_place(3, 4) == "3rd of 4", "format_place(3, 4) == '3rd of 4'")
	_assert(SoloRace.SoloRaceRules.format_place(4, 4) == "4th of 4", "format_place(4, 4) == '4th of 4'")

	_assert(SoloRace.SoloRaceRules.compute_live_place(250.0, [200.0, 180.0, 150.0], [false, false, false]) == 1, "ahead of all rivals -> 1st")
	_assert(SoloRace.SoloRaceRules.compute_live_place(190.0, [200.0, 180.0, 150.0], [false, false, false]) == 2, "behind 1 rival -> 2nd")
	_assert(SoloRace.SoloRaceRules.compute_live_place(160.0, [200.0, 180.0, 150.0], [false, false, false]) == 3, "behind 2 rivals -> 3rd")
	_assert(SoloRace.SoloRaceRules.compute_live_place(100.0, [200.0, 180.0, 150.0], [false, false, false]) == 4, "behind 3 rivals -> 4th")
	_assert(SoloRace.SoloRaceRules.compute_live_place(500.0, [10.0, 10.0, 10.0], [true, true, false]) == 3, "2 finished rivals always rank ahead -> 3rd")

	_assert(SoloRace.SoloRaceRules.compute_final_place(0, 3) == 1, "0 rivals finished before player -> 1st")
	_assert(SoloRace.SoloRaceRules.compute_final_place(1, 3) == 2, "1 rival finished before player -> 2nd")
	_assert(SoloRace.SoloRaceRules.compute_final_place(2, 3) == 3, "2 rivals finished before player -> 3rd")
	_assert(SoloRace.SoloRaceRules.compute_final_place(3, 3) == 4, "3 rivals finished before player -> 4th")

	# Item 1: finish order by road progress (rival ahead finishes before player even if not yet over end point)
	_assert(SoloRace.SoloRaceRules.compute_final_place_by_progress(898.0, [899.2, 850.0, 800.0], [false, false, false]) == 2, "unfinished rival ahead by progress finishes before player -> 2nd")
	_assert(SoloRace.SoloRaceRules.compute_final_place_by_progress(898.0, [899.5, 898.4, 800.0], [false, false, false]) == 3, "2 unfinished rivals ahead by progress -> 3rd")
	_assert(SoloRace.SoloRaceRules.compute_final_place_by_progress(899.5, [899.0, 850.0, 800.0], [false, false, false]) == 1, "player ahead of all unfinished rivals -> 1st")
	_assert(SoloRace.SoloRaceRules.compute_final_place_by_progress(900.0, [890.0, 850.0, 800.0], [true, false, false]) == 2, "already-finished rival still ranks ahead -> 2nd")

	# Item 3: live place hysteresis avoids flicker around ties
	_assert(SoloRace.SoloRaceRules.compute_live_place(100.2, [100.0, 80.0, 60.0], [false, false, false], 2, 0.75) == 2, "0.2m lead stays 2nd inside hysteresis band")
	_assert(SoloRace.SoloRaceRules.compute_live_place(100.9, [100.0, 80.0, 60.0], [false, false, false], 2, 0.75) == 1, "0.9m lead promotes to 1st past hysteresis band")
	_assert(SoloRace.SoloRaceRules.compute_live_place(99.8, [100.0, 80.0, 60.0], [false, false, false], 1, 0.75) == 1, "0.2m deficit stays 1st inside hysteresis band")
	_assert(SoloRace.SoloRaceRules.compute_live_place(99.1, [100.0, 80.0, 60.0], [false, false, false], 1, 0.75) == 2, "0.9m deficit drops to 2nd past hysteresis band")

	# Payout rules by place (paid once, prince only for 1st, bonus at 4 held)
	var expected_ribbons: Dictionary = {1: 100, 2: 75, 3: 60, 4: 45}
	for pl: int in [4, 3, 2, 1]:
		var prog: Progression = Progression.new(CharacterRoster.MODE_STANDARD)
		var r: SoloRace.SoloRaceRules = SoloRace.SoloRaceRules.new()
		r.configure_mode(SoloRace.RACE_MODE_TAILOR, 4, "tailor")
		r.start_countdown(0.0)
		r.on_arch_crossed(1, true)
		r.on_arch_crossed(2, true)
		r.on_arch_crossed(0, true)
		var p1: Dictionary = r.settle_finish_payout(prog, pl)
		_assert(bool(p1["paid"]), "place %d paid" % pl)
		_assert(int(p1["ribbons_earned"]) == int(expected_ribbons[pl]), "place %d earns %d ribbons (got %d)" % [pl, int(expected_ribbons[pl]), int(p1["ribbons_earned"])])
		_assert(bool(p1["prince_awarded"]) == (pl == 1), "place %d prince_awarded == %s" % [pl, str(pl == 1)])
		_assert(prog.get_prince_count("tailor") == (1 if pl == 1 else 0), "place %d tailor prince count == %d" % [pl, 1 if pl == 1 else 0])
		var p2: Dictionary = r.settle_finish_payout(prog, pl)
		_assert(not bool(p2["paid"]) and prog.ribbons == int(expected_ribbons[pl]), "place %d refuses double payout" % pl)

	# 4 Tailor Princes already held -> 1st place pays +100 bonus ribbons (200 total) and stays at 4
	var prog_cap: Progression = Progression.new(CharacterRoster.MODE_STANDARD)
	for _i: int in range(4):
		prog_cap.award_finish(1, "tailor")
	_assert(prog_cap.get_prince_count("tailor") == 4, "setup reached 4 Tailor Princes")
	var ribbons_before_cap: int = prog_cap.ribbons
	var r_cap: SoloRace.SoloRaceRules = SoloRace.SoloRaceRules.new()
	r_cap.configure_mode(SoloRace.RACE_MODE_TAILOR, 4, "tailor")
	r_cap.start_countdown(0.0)
	r_cap.on_arch_crossed(1, true)
	r_cap.on_arch_crossed(2, true)
	r_cap.on_arch_crossed(0, true)
	var p_cap: Dictionary = r_cap.settle_finish_payout(prog_cap, 1)
	_assert(bool(p_cap["paid"]) and int(p_cap["bonus_ribbons"]) == 100 and int(p_cap["ribbons_earned"]) == 200, "extra tailor prince at 4 held pays +100 bonus ribbons (200 total)")
	_assert(prog_cap.get_prince_count("tailor") == 4 and prog_cap.ribbons == ribbons_before_cap + 200, "tailor prince count stays capped at 4")


func _test_scene_tailor_race_flow() -> void:
	var sm: Node = root.get_node_or_null("SaveManager")
	_assert(sm != null, "SaveManager autoload present")
	if sm == null:
		return

	var case_dir: String = _tmp_root.path_join("scene_flow")
	DirAccess.make_dir_recursive_absolute(case_dir)
	sm.call("set_roster_base_dir", case_dir)

	var std_res: Dictionary = sm.call("create_character", "Princess TailorRunner", CharacterRoster.MODE_STANDARD) as Dictionary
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

	_assert(pg.solo_race != null and pg.solo_race.is_tailor_race(), "RoyalProvingGrounds initialized SoloRace in Tailor Race mode")
	if pg.solo_race == null:
		pg.queue_free()
		return

	var sr: SoloRace = pg.solo_race
	_assert(sr.rivals.size() == 3, "Tailor Race spawned 3 rivals (got %d)" % sr.rivals.size())
	_assert(sr.prince_banner_post != null and is_instance_valid(sr.prince_banner_post), "Prince billboard banner post spawned near finish arch")
	var player_gloco: GroundLocomotionController = pg.active_racer.locomotion as GroundLocomotionController
	_assert(player_gloco != null and player_gloco.race_stamina != null and player_gloco.race_stamina == sr.player_stamina, "Tailor Race attaches RaceStamina to player ground controller")
	_assert(sr.stamina_bar != null and sr.stamina_bar.visible, "Tailor Race shows RaceStaminaBar during countdown")
	for rv_init: TailorRaceRival in sr.rivals:
		_assert(rv_init.race_stamina != null and is_equal_approx(rv_init.race_stamina.fill, 1.0), "rival %d starts with full RaceStamina" % rv_init.rival_index)

	# Verify differing mounts, differing outfits, and zero collision shapes on rivals
	var mount_ids: Dictionary = {}
	var outfits: Dictionary = {}
	for rv: TailorRaceRival in sr.rivals:
		mount_ids[rv.mount_id] = true
		_assert(rv.mount_character != null and rv.mount_character.is_rider_visible(), "rival %d has visible princess rider" % rv.rival_index)
		if rv.mount_character != null:
			var prof: PrincessProfile = rv.mount_character.get("_rider_profile") as PrincessProfile
			if prof != null:
				outfits[prof.get_equipped_item("BOTTOM")] = true
				_assert(not prof.get_equipped_item("SHOES").is_empty(), "rival %d rider wears shoes" % rv.rival_index)
		_assert(not _has_collision_nodes(rv), "rival %d has zero physics/collision bodies" % rv.rival_index)
	_assert(mount_ids.size() == 3, "all 3 rivals use differing mounts (got %d unique)" % mount_ids.size())
	_assert(outfits.size() == 3, "all 3 rivals wear differing outfits (got %d unique)" % outfits.size())

	# Item 8: Esc menu wording fits Tailor Race mode
	var esc_resume: Button = pg.hud.get("_esc_menu_resume_btn") as Button
	var esc_reset: Button = pg.hud.get("_esc_reset_btn") as Button
	_assert(esc_resume != null and esc_resume.text == "Resume Tailor Race", "Esc menu resume says 'Resume Tailor Race' (got '%s')" % (esc_resume.text if esc_resume != null else "null"))
	_assert(esc_reset != null and esc_reset.text.begins_with("Restart Tailor Race"), "Esc menu restart says 'Restart Tailor Race...' (got '%s')" % (esc_reset.text if esc_reset != null else "null"))

	# Item 2: Start grid — same spline-based heading, >= 1.6m sideways spacing, rivals ahead of player
	var start_frame: Dictionary = TailorRaceRival.sample_road_frame(
		pg.spline_track,
		fposmod(float(sr.get("_arch0_spline_s")), float(sr.get("_spline_total_len"))),
		float(sr.get("_spline_total_len"))
	)
	var grid_fwd: Vector3 = start_frame["tangent_ws"] as Vector3
	grid_fwd.y = 0.0
	grid_fwd = grid_fwd.normalized()
	var grid_right: Vector3 = start_frame["right_ws"] as Vector3
	grid_right.y = 0.0
	grid_right = grid_right.normalized()

	var player_pos: Vector3 = pg.active_racer.global_position
	var player_fwd: Vector3 = -pg.active_racer.global_transform.basis.z
	player_fwd.y = 0.0
	player_fwd = player_fwd.normalized()
	_assert(player_fwd.dot(grid_fwd) > 0.98, "player faces spline road heading at start (dot=%.3f)" % player_fwd.dot(grid_fwd))

	var all_grid_positions: Array[Vector3] = [player_pos]
	for rv: TailorRaceRival in sr.rivals:
		var rv_fwd: Vector3 = -rv.global_transform.basis.z
		rv_fwd.y = 0.0
		rv_fwd = rv_fwd.normalized()
		_assert(rv_fwd.dot(grid_fwd) > 0.98, "rival %d faces spline road heading at start (dot=%.3f)" % [rv.rival_index, rv_fwd.dot(grid_fwd)])
		var rel_from_player: Vector3 = rv.global_position - player_pos
		rel_from_player.y = 0.0
		var ahead_m: float = rel_from_player.dot(grid_fwd)
		_assert(ahead_m > 0.5 and rv.lap_s < 0.0, "rival %d starts ahead of player and behind Arch 0 (ahead=%.2fm, lap_s=%.2fm)" % [rv.rival_index, ahead_m, rv.lap_s])
		all_grid_positions.append(rv.global_position)

	var min_sideways_m: float = 999.0
	for a_i: int in range(all_grid_positions.size()):
		for b_i: int in range(a_i + 1, all_grid_positions.size()):
			var diff: Vector3 = all_grid_positions[b_i] - all_grid_positions[a_i]
			diff.y = 0.0
			var side_m: float = absf(diff.dot(grid_right))
			min_sideways_m = minf(min_sideways_m, side_m)
	_assert(min_sideways_m >= 1.6, "start grid has >= 1.6m sideways spacing between centres (min=%.2fm)" % min_sideways_m)

	# Item 3: Countdown shows no misleading "4th of 4"
	var place_lbl_cd: Label = sr.get("_place_lbl") as Label
	_assert(place_lbl_cd != null and (not place_lbl_cd.visible or place_lbl_cd.text != "4th of 4"), "countdown does not show misleading '4th of 4'")

	# Rivals must NOT move during countdown
	var countdown_s_before: Array[float] = []
	for rv: TailorRaceRival in sr.rivals:
		countdown_s_before.append(rv.lap_s)
	var countdown_frames_checked: int = 0
	for _cd: int in range(30):
		if sr.rules.state != SoloRace.SoloRaceRules.State.COUNTDOWN or sr.rules.countdown_remaining_sec <= 0.25:
			break
		await physics_frame
		await process_frame
		if sr.rules.state == SoloRace.SoloRaceRules.State.COUNTDOWN:
			countdown_frames_checked += 1
			for i: int in range(sr.rivals.size()):
				_assert(is_equal_approx(sr.rivals[i].lap_s, countdown_s_before[i]), "rival %d did not move during countdown" % i)
	_assert(countdown_frames_checked >= 1, "checked at least one countdown frame (checked=%d)" % countdown_frames_checked)

	# Advance past countdown -> RACING
	for _c: int in range(175):
		await physics_frame
		await process_frame
		if sr.rules.is_racing():
			break
	_assert(sr.rules.is_racing(), "Tailor Race transitioned to RACING after countdown")

	# Rivals move while racing & follow spline/terrain height, and sprint/drain their stamina meters
	var any_rival_sprinted: bool = false
	var any_rival_signature_gait: bool = false
	for _m: int in range(60):
		await physics_frame
		await process_frame
		for rv_chk: TailorRaceRival in sr.rivals:
			if rv_chk.race_stamina != null and rv_chk.race_stamina.sprinting:
				any_rival_sprinted = true
				if rv_chk.mount_character != null and rv_chk.mount_character.get_gait_mode() == MountCharacter.GaitMode.SIGNATURE:
					any_rival_signature_gait = true
	var any_rival_drained: bool = false
	for i: int in range(sr.rivals.size()):
		_assert(sr.rivals[i].lap_s > countdown_s_before[i] + 3.0, "rival %d advanced along spline while racing (lap_s=%.2f)" % [i, sr.rivals[i].lap_s])
		if sr.rivals[i].race_stamina != null and sr.rivals[i].race_stamina.fill < 0.99:
			any_rival_drained = true
	_assert(any_rival_sprinted and any_rival_drained, "Tailor Race rivals sprint and drain their stamina meters (sprinted=%s, drained=%s)" % [str(any_rival_sprinted), str(any_rival_drained)])
	_assert(not any_rival_signature_gait, "Tailor Race rivals never enter SIGNATURE gait while sprinting")
	_assert(sr.stamina_bar != null and sr.stamina_bar.visible, "Tailor Race shows RaceStaminaBar while racing")
	# Rivals launch with their own mount's acceleration, so compare cruise speeds once the ramps are over.
	var cruise: Array[float] = []
	for rv_cr: TailorRaceRival in sr.rivals:
		cruise.append(rv_cr.compute_target_speed_mps(0.0, 10.0, 0.0))
	_assert(cruise[0] > cruise[1] and cruise[1] > cruise[2], "harder rivals cruise faster (%s)" % str(cruise))
	_assert(sr.rules.get_expected_arch_index() == 1, "rivals crossing Arch 0 do NOT trigger player arch progression")

	# HUD place label shows 1st..4th of 4 (player stayed at start so should be 4th of 4)
	var place_lbl: Label = sr.get("_place_lbl") as Label
	_assert(place_lbl != null and place_lbl.visible and place_lbl.text == "4th of 4", "HUD shows '4th of 4' when behind all 3 rivals (got '%s')" % (place_lbl.text if place_lbl != null else "null"))

	# Rivals freeze completely during pause
	pg.hud.set_game_menu_open(true)
	await physics_frame
	await process_frame
	var pause_s: Array[float] = []
	for rv: TailorRaceRival in sr.rivals:
		pause_s.append(rv.lap_s)
	for _p: int in range(25):
		await physics_frame
		await process_frame
	for i: int in range(sr.rivals.size()):
		_assert(is_equal_approx(sr.rivals[i].lap_s, pause_s[i]), "rival %d stayed frozen during pause" % i)
	_assert(sr.stamina_bar != null and not sr.stamina_bar.visible, "Tailor Race hides RaceStaminaBar while paused")
	pg.hud.set_game_menu_open(false)
	await physics_frame
	await process_frame

	# --- Run 1: Finish in 2nd place (Item 1: rival 0 is ahead of player by road progress, NOT yet marked finished) ---
	var arch_by_cp: Dictionary = {}
	for ar: TrackSpeedArch3D in pg.checkpoint_arches:
		arch_by_cp[ar.checkpoint_index] = ar
	var arch0: TrackSpeedArch3D = arch_by_cp.get(0) as TrackSpeedArch3D
	var arch1: TrackSpeedArch3D = arch_by_cp.get(1) as TrackSpeedArch3D
	var arch2: TrackSpeedArch3D = arch_by_cp.get(2) as TrackSpeedArch3D

	var total_len: float = float(sr.get("_spline_total_len"))
	await _ride_segment_waypoints(pg, pg.active_racer, 0)
	await _pass_racer_through_arch(pg.active_racer, arch1, true)
	await _ride_segment_waypoints(pg, pg.active_racer, 1)
	await _pass_racer_through_arch(pg.active_racer, arch2, true)
	await _ride_segment_waypoints(pg, pg.active_racer, 2)

	# Place rival 0 just short of the end point (finished == false), ahead of the player at finish trigger
	sr.rivals[0].lap_s = total_len - 0.15
	sr.rivals[0].finished = false
	sr.rivals[1].lap_s = total_len * 0.5
	sr.rivals[1].finished = false
	sr.rivals[2].lap_s = total_len * 0.4
	sr.rivals[2].finished = false

	# Trigger finish arch from slightly before Arch 0 center so player progress < rival 0 progress
	await _pass_racer_through_arch(pg.active_racer, arch0, true, sr)
	_assert(sr.rules.is_finished() and sr.is_result_open(), "Run 1 finished and opened result screen")
	_assert(sr.stamina_bar != null and not sr.stamina_bar.visible, "Tailor Race hides RaceStaminaBar on result overlay")
	var prog_after_2nd: Progression = sm.get("current_progression") as Progression
	_assert(prog_after_2nd.ribbons == 75, "2nd place paid 75 ribbons when unfinished rival was ahead at finish trigger (got %d)" % prog_after_2nd.ribbons)
	_assert(prog_after_2nd.get_prince_count("tailor") == 0, "2nd place awarded 0 Tailor Princes (got %d)" % prog_after_2nd.get_prince_count("tailor"))
	var headline_lbl: Label = sr.get("_result_prince_headline_lbl") as Label
	_assert(headline_lbl != null and headline_lbl.text.contains("1st place"), "2nd place result explains 1st place is needed (got '%s')" % (headline_lbl.text if headline_lbl != null else "null"))

	# Item 5: Rivals fully reset on finish (anim speed_scale == 1.0, steady wind == 0.0)
	for rv: TailorRaceRival in sr.rivals:
		if rv.mount_character != null:
			var ap: AnimationPlayer = rv.mount_character.get_animation_player()
			if ap != null:
				_assert(is_equal_approx(ap.speed_scale, 1.0), "rival %d anim speed_scale reset to 1.0 on finish (got %.2f)" % [rv.rival_index, ap.speed_scale])
			_assert(is_equal_approx(float(rv.mount_character.get("_steady_wind_mps")), 0.0), "rival %d wind reset to 0 on finish" % rv.rival_index)

	# Double arch crossing does not double-pay
	await _pass_racer_through_arch(pg.active_racer, arch0, true)
	_assert(prog_after_2nd.ribbons == 75, "crossing finish arch again does not double-pay")

	# --- Run 2: Restart and finish in 1st place (0 rivals finished) ---
	sr.restart_race(false)
	for rv_rst: TailorRaceRival in sr.rivals:
		_assert(rv_rst.race_stamina != null and is_equal_approx(rv_rst.race_stamina.fill, 1.0), "restart reset rival %d stamina meter to 1.0" % rv_rst.rival_index)
	for _c2: int in range(195):
		await physics_frame
		await process_frame
		if sr.rules.is_racing():
			break
	_assert(sr.rules.is_racing(), "Run 2 started racing after restart")
	for rv: TailorRaceRival in sr.rivals:
		_assert(not rv.finished, "restart reset rival finished flag")

	await _complete_lap(pg, pg.active_racer, arch1, arch2, arch0)
	_assert(sr.rules.is_finished() and sr.is_result_open(), "Run 2 finished in 1st place")
	var prog_after_1st: Progression = sm.get("current_progression") as Progression
	_assert(prog_after_1st.ribbons == 175, "1st place added 100 ribbons (total 175, got %d)" % prog_after_1st.ribbons)
	_assert(prog_after_1st.get_prince_count("tailor") == 1, "1st place awarded 1 Tailor Prince (got %d)" % prog_after_1st.get_prince_count("tailor"))
	_assert(headline_lbl != null and headline_lbl.text.contains("You snatched the Tailor Prince!"), "1st place result shows 'You snatched the Tailor Prince!'")
	var lvl_lbl: Label = sr.get("_result_prince_level_lbl") as Label
	_assert(lvl_lbl != null and lvl_lbl.visible and lvl_lbl.text.contains("Princes & Crafts"), "1st place result shows 'Level up in Princes & Crafts' hint when possible")
	var btn_pc: Button = sr.get("_btn_princes_crafts") as Button
	_assert(btn_pc != null and btn_pc.visible, "Tailor Race result screen shows 'Princes & Crafts' button")

	# Standard princess can now level the Tailor to Bronze!
	var can_lvl: Dictionary = prog_after_1st.can_level_up("tailor")
	_assert(bool(can_lvl.get("ok", false)), "Standard princess can level Tailor to Bronze after winning Tailor Race")
	var lvl_res: Dictionary = prog_after_1st.level_up("tailor")
	_assert(bool(lvl_res.get("ok", false)) and prog_after_1st.get_craft_level("tailor") == 1, "Standard princess leveled Tailor to level 1 (Bronze)")
	_assert(prog_after_1st.is_tier_open("bronze"), "Bronze wardrobe tier is now open for Standard princess")
	sm.call("save_progression", prog_after_1st)

	var roster: CharacterRoster = sm.get("character_roster") as CharacterRoster
	var reloaded: Progression = Progression.load_from_file(roster.get_progression_path_for(active_id), CharacterRoster.MODE_STANDARD)
	_assert(reloaded.get_craft_level("tailor") == 1 and reloaded.get_prince_count("tailor") == 1 and reloaded.ribbons == 75, "Bronze tailor level, 1 prince, and 75 remaining ribbons persisted to progression.json")

	# Clean exit -> next normal entry is free roam (does not stick)
	pg.queue_free()
	await process_frame
	await process_frame

	var pg_free: RoyalProvingGrounds = pg_packed.instantiate() as RoyalProvingGrounds
	root.add_child(pg_free)
	for _j: int in range(4):
		await physics_frame
		await process_frame
	_assert(pg_free.solo_race == null, "normal entry after Tailor Race is free roam (does not stick)")
	pg_free.queue_free()
	await process_frame


func _has_collision_nodes(node: Node) -> bool:
	if node is CollisionObject3D or node is CollisionShape3D:
		return true
	for ch: Node in node.get_children():
		if _has_collision_nodes(ch):
			return true
	return false


func _complete_lap(pg: RoyalProvingGrounds, racer: RacerEntity, arch1: TrackSpeedArch3D, arch2: TrackSpeedArch3D, arch0: TrackSpeedArch3D) -> void:
	await _ride_segment_waypoints(pg, racer, 0)
	await _pass_racer_through_arch(racer, arch1, true)
	await _ride_segment_waypoints(pg, racer, 1)
	await _pass_racer_through_arch(racer, arch2, true)
	await _ride_segment_waypoints(pg, racer, 2)
	await _pass_racer_through_arch(racer, arch0, true)


func _ride_segment_waypoints(pg: RoyalProvingGrounds, racer: RacerEntity, seg_idx: int) -> void:
	var wps: Array[Dictionary] = pg.solo_race.rules.waypoints
	for i: int in range(wps.size()):
		if int(wps[i]["segment"]) != seg_idx:
			continue
		var p_ws: Vector3 = wps[i]["pos_ws"] as Vector3
		var look_ws: Vector3 = wps[i + 1]["pos_ws"] as Vector3 if (i + 1 < wps.size()) else p_ws
		var fwd_dir: Vector3 = Vector3(look_ws.x - p_ws.x, 0.0, look_ws.z - p_ws.z)
		if fwd_dir.length_squared() > 0.01:
			fwd_dir = fwd_dir.normalized()
			racer.global_rotation = Vector3(0.0, atan2(-fwd_dir.x, -fwd_dir.z), 0.0)
		racer.global_position = Vector3(p_ws.x, RoyalProvingGrounds.sample_terrain_height(p_ws.x, p_ws.z) + 0.35, p_ws.z)
		racer.velocity = Vector3.ZERO
		await physics_frame
		await process_frame


func _pass_racer_through_arch(racer: RacerEntity, arch: TrackSpeedArch3D, forward: bool = true, stop_when_finished_sr: SoloRace = null) -> void:
	if racer == null or arch == null:
		return
	var fwd: Vector3 = -arch.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var travel: Vector3 = fwd if forward else -fwd
	racer.global_rotation = Vector3(0.0, atan2(-travel.x, -travel.z), 0.0)
	var steps: Array[float] = [-3.5, -1.6, -0.8, 0.0, 3.5]
	for d: float in steps:
		var p: Vector3 = arch.global_position + travel * d
		racer.global_position = Vector3(p.x, RoyalProvingGrounds.sample_terrain_height(p.x, p.z) + 0.35, p.z)
		racer.velocity = Vector3.ZERO
		await physics_frame
		await physics_frame
		await process_frame
		if stop_when_finished_sr != null and stop_when_finished_sr.rules.is_finished():
			return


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
