extends SceneTree

## Headless verification for the Royal Proving Grounds Solo Race:
## 1. Pure SoloRaceRules unit tests (countdown, clock, gate order 1->2->0, waypoints,
##    forward-only arch crossing, pay once, best time persistence, ground mount selection,
##    non-sticky launch flag).
## 2. Full Proving Grounds scene test in race mode using a throwaway save folder:
##    - starts mounted on owned ground mount behind Arch 0 with default handling,
##    - blocks dismount, mount switching, Feel Lab, sky-lift, and combat during countdown/result,
##    - toasts do not overlap race clock panel,
##    - game menu pause freezes mount completely (no coasting, no drift release, no arch crossing)
##      and resumes with same speed,
##    - straight cut skipping road waypoints does NOT finish, shows return-to-road warning,
##    - backward crossing through an arch does NOT count,
##    - full ride along the road spline through all waypoints finishes, pays 60 ribbons once,
##      keeps mount stopped with reset locomotion, saves best time, and opens result screen,
##    - no owned ground mount aborts cleanly with message and returns to main menu,
##    - race mode does NOT stick on next normal entry (free roam unchanged).

const PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"
const SAVE_MANAGER_SCRIPT: Script = preload("res://scripts/autoloads/save_manager.gd")

var _failures: int = 0
var _tmp_root: String = ""


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_tmp_root = ProjectSettings.globalize_path("user://_solo_race_verify_tmp_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_tmp_root)

	_test_pure_rules_countdown_order_clock_and_payout()
	_test_pure_rules_waypoints_and_direction()
	_test_ground_mount_resolution_standard_vs_free()
	_test_non_sticky_launch_flag()
	await _test_scene_solo_race_full_flow()
	await _test_scene_no_owned_ground_mount_aborts()

	_remove_dir_recursive(_tmp_root)

	if _failures > 0:
		print("FAIL: %d solo race check(s) failed." % _failures)
		quit(1)
		return
	print("PASS: solo race rules, pause freeze, road waypoints, no-mount fallback, and scene flow.")
	quit(0)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		print("FAIL: ", msg)


func _test_pure_rules_countdown_order_clock_and_payout() -> void:
	Progression.reload_economy()
	var solo_place: int = Progression.get_solo_race_place()
	_assert(solo_place == 1, "economy.json solo_race_place is 1 (got %d)" % solo_place)
	_assert(SoloRace.SoloRaceRules.format_place(solo_place) == "1st of 1", "format_place(1) == '1st of 1'")
	_assert(SoloRace.SoloRaceRules.format_time(0.0) == "--:--.--", "format_time(0) == '--:--.--'")
	_assert(SoloRace.SoloRaceRules.format_time(65.25) == "01:05.25", "format_time(65.25) == '01:05.25'")

	var r: SoloRace.SoloRaceRules = SoloRace.SoloRaceRules.new()
	r.start_countdown(3.0)
	_assert(r.is_input_blocked(), "input blocked during countdown")
	_assert(r.get_countdown_display_number() == 3, "countdown starts at 3")
	_assert(r.get_expected_arch_index() == 1, "first expected arch is 1")

	var early_hit: Dictionary = r.on_arch_crossed(1)
	_assert(not bool(early_hit["accepted"]), "arch crossing ignored during countdown")

	r.step(1.0, true)
	_assert(is_equal_approx(r.countdown_remaining_sec, 3.0), "paused countdown does not tick")

	r.step(1.2, false)
	_assert(r.get_countdown_display_number() == 2 and r.is_input_blocked(), "countdown ticks to 2")
	r.step(1.2, false)
	_assert(r.get_countdown_display_number() == 1 and r.is_input_blocked(), "countdown ticks to 1")
	var go_res: Dictionary = r.step(0.7, false)
	_assert(bool(go_res["started_racing"]) and r.is_racing() and not r.is_input_blocked(), "countdown transitions to RACING and unblocks input")

	r.step(2.5, false)
	r.step(5.0, true)
	_assert(is_equal_approx(r.elapsed_sec, 2.5), "clock advances only while unpaused (got %.3f)" % r.elapsed_sec)

	_assert(not bool(r.on_arch_crossed(0)["accepted"]), "arch 0 at start does not count")
	_assert(not bool(r.on_arch_crossed(2)["accepted"]), "arch 2 before arch 1 does not count")
	_assert(r.get_expected_arch_index() == 1, "still expecting arch 1 after out-of-order crossings")

	var hit1: Dictionary = r.on_arch_crossed(1)
	_assert(bool(hit1["accepted"]) and not bool(hit1["finished"]) and r.get_expected_arch_index() == 2, "arch 1 advances expected gate to 2")
	r.step(10.0, false)

	_assert(not bool(r.on_arch_crossed(0)["accepted"]), "arch 0 before arch 2 does not count")
	_assert(not bool(r.on_arch_crossed(1)["accepted"]), "duplicate arch 1 does not count")

	var hit2: Dictionary = r.on_arch_crossed(2)
	_assert(bool(hit2["accepted"]) and not bool(hit2["finished"]) and r.get_expected_arch_index() == 0, "arch 2 advances expected gate to 0 (Finish)")
	r.step(12.0, false)

	var hit0: Dictionary = r.on_arch_crossed(0)
	_assert(bool(hit0["accepted"]) and bool(hit0["finished"]) and r.is_finished(), "arch 0 finishes the lap")
	_assert(r.is_input_blocked(), "input blocked once finished")
	var finish_time: float = r.elapsed_sec
	r.step(5.0, false)
	_assert(is_equal_approx(r.elapsed_sec, finish_time), "clock stops after finish")

	var prog_std: Progression = Progression.new(CharacterRoster.MODE_STANDARD)
	var pay1: Dictionary = r.settle_finish_payout(prog_std)
	_assert(bool(pay1["paid"]) and int(pay1["ribbons_earned"]) == 60 and prog_std.ribbons == 60, "Standard princess earns 60 ribbons on finish")
	_assert(not bool(pay1["prince_awarded"]), "solo race awards no prince")
	_assert(bool(pay1["is_new_best"]) and is_equal_approx(prog_std.solo_race_best_time_sec, finish_time), "first finish sets best time and flags new best")

	var pay2: Dictionary = r.settle_finish_payout(prog_std)
	_assert(not bool(pay2["paid"]) and prog_std.ribbons == 60, "settle_finish_payout refuses double payment")

	_assert(not prog_std.record_solo_race_time(finish_time + 5.0), "slower time is not a new best")
	_assert(is_equal_approx(prog_std.solo_race_best_time_sec, finish_time), "best time unchanged after slower run")
	_assert(prog_std.record_solo_race_time(finish_time - 1.5), "faster time is a new best")
	_assert(is_equal_approx(prog_std.solo_race_best_time_sec, finish_time - 1.5), "best time updated after faster run")

	var roundtrip: Progression = Progression.from_dict(prog_std.to_dict(), CharacterRoster.MODE_STANDARD)
	_assert(is_equal_approx(roundtrip.solo_race_best_time_sec, finish_time - 1.5), "solo_race_best_time_sec survives to_dict/from_dict")


func _test_pure_rules_waypoints_and_direction() -> void:
	var r: SoloRace.SoloRaceRules = SoloRace.SoloRaceRules.new()
	var wps: Array[Dictionary] = [
		{"pos_xz": Vector2(0.0, 50.0), "pos_ws": Vector3(0.0, 0.0, 50.0), "lap_s": 50.0, "segment": 0},
		{"pos_xz": Vector2(50.0, 50.0), "pos_ws": Vector3(50.0, 0.0, 50.0), "lap_s": 100.0, "segment": 0},
		{"pos_xz": Vector2(100.0, 0.0), "pos_ws": Vector3(100.0, 0.0, 0.0), "lap_s": 200.0, "segment": 1},
		{"pos_xz": Vector2(50.0, -50.0), "pos_ws": Vector3(50.0, 0.0, -50.0), "lap_s": 300.0, "segment": 2},
	]
	r.configure_waypoints(wps, [2, 3, 4])
	r.start_countdown(0.0)

	# Skipping waypoints rejects arch 1
	var skip_res: Dictionary = r.on_arch_crossed(1, true)
	_assert(not bool(skip_res["accepted"]) and String(skip_res.get("reason", "")) == "missed_waypoints", "arch 1 rejected when segment 0 waypoints missed")

	# Hitting second waypoint before first does NOT advance
	_assert(r.update_position_xz(Vector2(50.0, 50.0), Vector2(50.0, 50.0)) == 0, "out-of-order waypoint ignored")

	# Hit waypoints 0 and 1 in order
	_assert(r.update_position_xz(Vector2(0.0, 45.0), Vector2(0.0, 55.0)) == 1, "waypoint 0 hit")
	_assert(r.update_position_xz(Vector2(45.0, 50.0), Vector2(55.0, 50.0)) == 1, "waypoint 1 hit")
	_assert(r.has_completed_segment_waypoints(), "segment 0 waypoints complete")

	# Backward crossing through arch 1 rejected
	var back_res: Dictionary = r.on_arch_crossed(1, false)
	_assert(not bool(back_res["accepted"]) and String(back_res.get("reason", "")) == "wrong_direction", "backward crossing of arch 1 rejected")

	# Forward crossing through arch 1 accepted
	_assert(bool(r.on_arch_crossed(1, true)["accepted"]), "forward crossing of arch 1 accepted after waypoints")


func _test_ground_mount_resolution_standard_vs_free() -> void:
	var case_dir: String = _tmp_root.path_join("mount_resolve")
	DirAccess.make_dir_recursive_absolute(case_dir)
	var sm: Node = SAVE_MANAGER_SCRIPT.new()
	sm.call("set_roster_base_dir", case_dir)

	var ground_ids: Array[StringName] = RoyalProvingGrounds.GROUND_MOUNT_IDS.duplicate()

	var mp_free: MountsProfile = sm.get("current_mounts_profile") as MountsProfile
	mp_free.equipped_ground_mount_id = &"mount_lion"
	var chosen_free: StringName = SoloRace.SoloRaceRules.resolve_ground_mount_id(sm, ground_ids)
	_assert(chosen_free == &"mount_lion", "Free mode uses selected ground mount mount_lion (got %s)" % String(chosen_free))

	var std_res: Dictionary = sm.call("create_character", "Princess Racer", CharacterRoster.MODE_STANDARD) as Dictionary
	_assert(bool(std_res.get("ok", false)), "created Standard princess for mount resolution")
	var std_id: String = String(std_res.get("id", ""))
	_assert(sm.call("finish_character_creation", std_id, "palace", "mount_horse", "mount_pegasus") == OK, "finished Standard princess creation with mount_horse")
	var mp_std: MountsProfile = sm.get("current_mounts_profile") as MountsProfile
	mp_std.equipped_ground_mount_id = &"mount_lion"
	var chosen_std: StringName = SoloRace.SoloRaceRules.resolve_ground_mount_id(sm, ground_ids)
	_assert(chosen_std == &"mount_horse" and bool(sm.call("is_mount_owned", chosen_std)), "Standard mode resolves unowned mount_lion to owned mount_horse (got %s)" % String(chosen_std))

	# Standard mode with zero owned ground mounts returns empty StringName
	var roster_m: CharacterRoster = sm.get("character_roster") as CharacterRoster
	roster_m.update_character_meta(std_id, {"owned_mounts": ["mount_pegasus"]})
	var chosen_none: StringName = SoloRace.SoloRaceRules.resolve_ground_mount_id(sm, ground_ids)
	_assert(chosen_none.is_empty(), "Standard mode with no owned ground mounts returns empty ID (got %s)" % String(chosen_none))
	sm.free()


func _test_non_sticky_launch_flag() -> void:
	SoloRace.clear_pending_solo_race_launch()
	_assert(not SoloRace.consume_pending_solo_race_launch(), "flag starts false")
	SoloRace.request_next_proving_grounds_as_solo_race()
	_assert(SoloRace.consume_pending_solo_race_launch(), "flag consumes true once")
	_assert(not SoloRace.consume_pending_solo_race_launch(), "flag is false immediately after consume")


func _test_scene_solo_race_full_flow() -> void:
	var sm: Node = root.get_node_or_null("SaveManager")
	_assert(sm != null, "SaveManager autoload present")
	if sm == null:
		return

	var case_dir: String = _tmp_root.path_join("scene_flow")
	DirAccess.make_dir_recursive_absolute(case_dir)
	sm.call("set_roster_base_dir", case_dir)

	var std_res: Dictionary = sm.call("create_character", "Princess SoloRunner", CharacterRoster.MODE_STANDARD) as Dictionary
	_assert(bool(std_res.get("ok", false)), "created Standard princess in throwaway save folder")
	var active_id: String = String(sm.call("get_active_character_id"))
	_assert(sm.call("finish_character_creation", active_id, "palace", "mount_horse", "mount_pegasus") == OK, "finished Standard princess creation with starter mount_horse")
	var prog_before: Progression = sm.get("current_progression") as Progression
	_assert(prog_before != null and prog_before.ribbons == 0, "Standard princess starts at 0 ribbons")

	var pg_packed: PackedScene = ResourceLoader.load(PROVING_GROUNDS_SCENE) as PackedScene
	_assert(pg_packed != null, "Loaded royal_proving_grounds.tscn")
	if pg_packed == null:
		return

	SoloRace.request_next_proving_grounds_as_solo_race()
	var pg: RoyalProvingGrounds = pg_packed.instantiate() as RoyalProvingGrounds
	root.add_child(pg)
	for _i: int in range(6):
		await physics_frame
		await process_frame

	_assert(pg.solo_race != null and not pg.solo_race.aborted_no_mount, "RoyalProvingGrounds initialized SoloRace controller in race mode")
	if pg.solo_race == null:
		pg.queue_free()
		return

	_assert(pg.checkpoint_arches.size() == 3, "3 checkpoint Rose Arches registered (got %d)" % pg.checkpoint_arches.size())
	_assert(pg.solo_race.rules.waypoints.size() >= 6, "hidden road waypoints sampled from spline (got %d)" % pg.solo_race.rules.waypoints.size())
	_assert(pg.active_racer != null and pg.active_racer.is_player_controlled, "princess is already mounted on entry")
	_assert(RoyalProvingGrounds.GROUND_MOUNT_IDS.has(pg.active_racer.mount_id), "mounted on a GROUND mount (got %s)" % String(pg.active_racer.mount_id))
	_assert(bool(sm.call("is_mount_owned", pg.active_racer.mount_id)), "mounted ground mount is owned in Standard mode")
	_assert(pg.solo_race.is_input_blocked() and pg.active_racer.input_blocked, "input blocked during countdown")
	_assert(pg.combat_controller != null and pg.combat_controller.input_blocked, "combat blocked during countdown")
	_assert(is_equal_approx(pg.active_racer.handling_profile.tune_turn_authority, 1.0) and is_equal_approx(pg.active_racer.handling_profile.tune_accel_surge, 1.0), "default handling multipliers enforced in solo race")
	_assert(pg.courtyard_sky_lift == null or not pg.courtyard_sky_lift.lift_enabled, "golden sky-lift disabled during solo race")

	# Verify RaceStamina attached to ground controller and RaceStaminaBar visible during countdown
	var init_gloco: GroundLocomotionController = pg.active_racer.locomotion as GroundLocomotionController
	_assert(init_gloco != null and init_gloco.race_stamina != null and init_gloco.race_stamina == pg.solo_race.player_stamina, "RaceStamina attached to player ground controller in solo race")
	_assert(pg.solo_race.stamina_bar != null and pg.solo_race.stamina_bar.visible, "RaceStaminaBar exists and is visible during countdown")
	# Verify controller rebuild preserves race_stamina
	pg.active_racer.call("_rebuild_locomotion_controller")
	var rebuilt_gloco: GroundLocomotionController = pg.active_racer.locomotion as GroundLocomotionController
	_assert(rebuilt_gloco != null and rebuilt_gloco.race_stamina == pg.solo_race.player_stamina, "RaceStamina stays attached after _rebuild_locomotion_controller")

	# Verify Feel Lab cannot open during solo race & toast does not overlap race clock
	pg.hud.set_feel_drawer_open(true)
	_assert(not pg.hud.is_feel_drawer_open(), "Feel Lab stays unavailable during solo race")
	var toast_panel: PanelContainer = pg.hud.get("_toast_panel") as PanelContainer
	_assert(toast_panel != null and toast_panel.offset_top >= 140.0, "toasts positioned below race clock panel (offset_top=%.1f)" % (toast_panel.offset_top if toast_panel != null else -1.0))

	# Verify positioned behind Arch 0 facing along the road
	var arch_by_cp: Dictionary = {}
	for ar: TrackSpeedArch3D in pg.checkpoint_arches:
		arch_by_cp[ar.checkpoint_index] = ar
	var arch0: TrackSpeedArch3D = arch_by_cp.get(0) as TrackSpeedArch3D
	var arch1: TrackSpeedArch3D = arch_by_cp.get(1) as TrackSpeedArch3D
	var arch2: TrackSpeedArch3D = arch_by_cp.get(2) as TrackSpeedArch3D
	_assert(arch0 != null and arch1 != null and arch2 != null, "arches 0, 1, 2 all present")
	if arch0 != null:
		var arch0_fwd: Vector3 = -arch0.global_transform.basis.z
		arch0_fwd.y = 0.0
		arch0_fwd = arch0_fwd.normalized()
		var offset_from_arch0: Vector3 = pg.active_racer.global_position - arch0.global_position
		offset_from_arch0.y = 0.0
		var signed_along: float = offset_from_arch0.dot(arch0_fwd)
		_assert(signed_along < -3.0 and signed_along > -10.0, "princess starts behind Arch 0 (along=%.2fm)" % signed_along)
		var racer_fwd: Vector3 = -pg.active_racer.global_transform.basis.z
		racer_fwd.y = 0.0
		racer_fwd = racer_fwd.normalized()
		_assert(racer_fwd.dot(arch0_fwd) > 0.95, "princess faces along the road through Arch 0 (dot=%.3f)" % racer_fwd.dot(arch0_fwd))

	# Verify dismount and mount switching are blocked during race
	var orig_racer: RacerEntity = pg.active_racer
	pg.call("_handle_central_interact_pressed")
	await physics_frame
	_assert(pg.active_racer == orig_racer, "dismount blocked during solo race")
	var other_mount_id: StringName = &"mount_horse" if orig_racer.mount_id != &"mount_horse" else &"mount_pony"
	_assert(not pg.whistle_and_mount_by_id(other_mount_id), "mount switching blocked during solo race")
	_assert(pg.active_racer == orig_racer, "active racer unchanged after blocked switch")

	# Advance past 3s countdown (fixed 60fps -> ~190 frames)
	for _c: int in range(195):
		await physics_frame
		await process_frame
		if pg.solo_race.rules.is_racing():
			break
	_assert(pg.solo_race.rules.is_racing(), "race transitioned from countdown to RACING")
	_assert(not pg.solo_race.is_input_blocked() and not pg.active_racer.input_blocked, "input unblocked after GO")
	_assert(pg.solo_race.stamina_bar != null and pg.solo_race.stamina_bar.visible, "RaceStaminaBar visible during RACING")

	# --- Real-input 12 s driving test holding Shift: (1) race_stamina = null vs (2) with meter ---
	await _run_real_input_sprint_comparison(pg)

	# --- Check 1: Game menu pause freezes mount completely (no coasting, no drift release, no arch crossing) ---
	var r: RacerEntity = pg.active_racer
	r.use_external_input = true
	r.external_input_state = {"move": Vector2(0.0, -1.0), "jump_held": false}
	for _a: int in range(45):
		await physics_frame
		await process_frame
	var speed_before_pause: float = r.locomotion.get_forward_speed_mps()
	_assert(speed_before_pause > 5.0, "mount accelerated to moving speed before pause (%.2f m/s)" % speed_before_pause)
	# Engage drift before pausing to verify pause does not release drift!
	var gloco: GroundLocomotionController = r.locomotion as GroundLocomotionController
	if gloco != null:
		gloco.set("_is_drifting", true)
		gloco.set("_drift_tier", 2)

	pg.hud.set_game_menu_open(true)
	await physics_frame
	var pos_at_pause: Vector3 = r.global_position
	var clock_at_pause: float = pg.solo_race.rules.elapsed_sec
	for _p: int in range(25):
		await physics_frame
		await process_frame
	_assert(r.global_position.distance_to(pos_at_pause) < 0.001, "mount did NOT move/coast while game menu paused (moved %.4fm)" % r.global_position.distance_to(pos_at_pause))
	_assert(is_equal_approx(pg.solo_race.rules.elapsed_sec, clock_at_pause), "race clock did NOT advance while paused")
	_assert(pg.solo_race.stamina_bar != null and not pg.solo_race.stamina_bar.visible, "RaceStaminaBar hidden while paused")
	if gloco != null:
		_assert(bool(gloco.get("_is_drifting")) and int(gloco.get("_drift_tier")) == 2, "drift was NOT released while paused")
		_assert(is_equal_approx(gloco.get_forward_speed_mps(), speed_before_pause), "forward speed preserved while paused (before=%.3f after=%.3f)" % [speed_before_pause, gloco.get_forward_speed_mps()])
		gloco.set("_is_drifting", false)
		gloco.set("_drift_tier", 0)
	# Arch crossing while paused must not count
	pg.solo_race.handle_arch_crossed(r, 1)
	_assert(pg.solo_race.rules.get_expected_arch_index() == 1, "arch crossing ignored while paused")

	pg.hud.set_game_menu_open(false)
	r.use_external_input = false
	r.external_input_state = {}
	await physics_frame
	await process_frame
	_assert(not r.physics_frozen, "mount unfroze after closing game menu")

	# --- Check 3a: Straight cut skipping road waypoints does NOT finish ---
	var pivot: Node3D = r.get_node("MountVisualPivot") as Node3D
	pivot.rotation = Vector3(0.3, 0.2, 0.1)
	r.mount_character.set_gait_mode(MountCharacter.GaitMode.MOVE_FAST)
	pg.solo_race.restart_race(false)
	_assert(pivot.rotation == Vector3.ZERO, "restart levels the mount")
	_assert(r.mount_character.get("_gait_mode") == MountCharacter.GaitMode.IDLE, "restart stands the mount idle")
	await physics_frame
	_assert((sm.get("current_progression") as Progression).ribbons == 0, "restart pays 0 ribbons")
	_assert(pg.solo_race.rules.state == SoloRace.SoloRaceRules.State.COUNTDOWN, "restart returns to countdown")
	for _c2: int in range(195):
		await physics_frame
		await process_frame
		if pg.solo_race.rules.is_racing():
			break
	_assert(pg.solo_race.rules.is_racing(), "race active after restart")

	await _pass_racer_through_arch(r, arch1, true)
	await _pass_racer_through_arch(r, arch2, true)
	await _pass_racer_through_arch(r, arch0, true)
	_assert(pg.solo_race.rules.get_expected_arch_index() == 1 and not pg.solo_race.rules.is_finished(), "straight cut through arches 1->2->0 without road waypoints does NOT advance or finish")
	_assert((sm.get("current_progression") as Progression).ribbons == 0, "straight cut pays 0 ribbons")
	_assert(bool(pg.solo_race.get("_is_off_course")), "off-course warning active after missing waypoints")

	# --- Check 3b: Ride along the road spline through all waypoints finishes ---
	pg.solo_race.restart_race(false)
	for _c3: int in range(195):
		await physics_frame
		await process_frame
		if pg.solo_race.rules.is_racing():
			break

	# Ride segment 0 waypoints -> verify HUD nav never says BEHIND -> test backward Arch 1 rejection -> pass Arch 1 forward
	await _ride_segment_waypoints(pg, r, 0)
	_assert(pg.solo_race.rules.has_completed_segment_waypoints(), "all segment 0 road waypoints cleared")
	await _pass_racer_through_arch(r, arch1, false)
	_assert(pg.solo_race.rules.get_expected_arch_index() == 1, "backward crossing of Arch 1 rejected even after waypoints")
	await _pass_racer_through_arch(r, arch1, true)
	_assert(pg.solo_race.rules.get_expected_arch_index() == 2, "forward crossing of Arch 1 accepted -> expecting Arch 2")

	# Ride segment 1 waypoints -> pass Arch 2 forward
	await _ride_segment_waypoints(pg, r, 1)
	await _pass_racer_through_arch(r, arch2, true)
	_assert(pg.solo_race.rules.get_expected_arch_index() == 0, "forward crossing of Arch 2 accepted -> expecting Arch 0 (Finish)")

	# Ride segment 2 waypoints -> pass Arch 0 forward -> FINISH!
	await _ride_segment_waypoints(pg, r, 2)
	await _pass_racer_through_arch(r, arch0, true)

	_assert(pg.solo_race.rules.is_finished(), "full road ride through all waypoints and arches finished the solo race")
	_assert(pg.solo_race.is_result_open(), "result screen opened on finish")
	_assert(pg.solo_race.stamina_bar != null and not pg.solo_race.stamina_bar.visible, "RaceStaminaBar hidden on result overlay")
	_assert(pg.solo_race.is_input_blocked() and r.input_blocked, "input stopped on finish")
	_assert(pg.combat_controller != null and pg.combat_controller.input_blocked, "combat blocked on result screen")
	var btn_again: Button = pg.solo_race.get("_btn_race_again") as Button
	_assert(btn_again != null and btn_again.has_focus(), "result screen focuses 'Race again' button")

	# Check 1 (post-finish): mount stays completely put with reset locomotion
	var finish_pos: Vector3 = r.global_position
	for _f: int in range(15):
		await physics_frame
		await process_frame
	_assert(r.global_position.distance_to(finish_pos) < 0.001, "mount stays put after finish (drifted %.4fm)" % r.global_position.distance_to(finish_pos))
	_assert(is_equal_approx(r.locomotion.get_forward_speed_mps(), 0.0), "locomotion speed reset to 0 after finish")

	var prog_after: Progression = sm.get("current_progression") as Progression
	_assert(prog_after.ribbons == 60, "Standard princess paid 60 ribbons on finish (got %d)" % prog_after.ribbons)
	_assert(prog_after.solo_race_best_time_sec > 0.0, "best time recorded in progression (%.3fs)" % prog_after.solo_race_best_time_sec)
	var total_princes: int = 0
	for p_cnt: Variant in prog_after.princes.values():
		total_princes += int(p_cnt)
	_assert(total_princes == 0, "no prince awarded in solo race (got %d)" % total_princes)

	await _pass_racer_through_arch(r, arch0, true)
	_assert(prog_after.ribbons == 60, "crossing finish arch again does NOT pay twice (got %d)" % prog_after.ribbons)

	var roster: CharacterRoster = sm.get("character_roster") as CharacterRoster
	var prog_path: String = roster.get_progression_path_for(active_id)
	var reloaded: Progression = Progression.load_from_file(prog_path, CharacterRoster.MODE_STANDARD)
	_assert(reloaded.ribbons == 60, "progression.json persisted 60 ribbons (got %d)" % reloaded.ribbons)
	_assert(reloaded.solo_race_best_time_sec > 0.0, "progression.json persisted solo_race_best_time_sec (%.3fs)" % reloaded.solo_race_best_time_sec)

	# Leave scene and re-enter normally -> must be free roam (race mode never sticks!)
	pg.queue_free()
	await process_frame
	await process_frame

	var pg_free: RoyalProvingGrounds = pg_packed.instantiate() as RoyalProvingGrounds
	root.add_child(pg_free)
	for _j: int in range(4):
		await physics_frame
		await process_frame
	_assert(pg_free.solo_race == null, "normal entry after solo race is free roam (race mode did not stick)")
	_assert(pg_free.active_racer == null and pg_free.explorer != null and pg_free.explorer.is_active_explorer, "normal entry starts on foot in free roam")
	for fr: RacerEntity in pg_free.all_racers:
		if fr != null and fr.locomotion is GroundLocomotionController:
			_assert((fr.locomotion as GroundLocomotionController).race_stamina == null, "free roam mount %s has race_stamina == null" % String(fr.mount_id))
	_assert(pg_free.courtyard_sky_lift == null or pg_free.courtyard_sky_lift.lift_enabled, "golden sky-lift remains enabled in free roam")
	pg_free.queue_free()
	await process_frame


func _test_scene_no_owned_ground_mount_aborts() -> void:
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		return
	var case_dir: String = _tmp_root.path_join("no_mount_abort")
	DirAccess.make_dir_recursive_absolute(case_dir)
	sm.call("set_roster_base_dir", case_dir)

	var std_res: Dictionary = sm.call("create_character", "Princess NoGround", CharacterRoster.MODE_STANDARD) as Dictionary
	_assert(bool(std_res.get("ok", false)), "created Standard princess for no-ground-mount test")
	var active_id: String = String(sm.call("get_active_character_id"))
	_assert(sm.call("finish_character_creation", active_id, "palace", "mount_horse", "mount_pegasus") == OK, "finished creation for no-ground-mount test")

	# Remove all owned ground mounts so no ground mount can be used
	var roster_nm: CharacterRoster = sm.get("character_roster") as CharacterRoster
	roster_nm.update_character_meta(active_id, {"owned_mounts": ["mount_pegasus"]})

	var pg_packed: PackedScene = ResourceLoader.load(PROVING_GROUNDS_SCENE) as PackedScene
	if pg_packed == null:
		return
	SoloRace.request_next_proving_grounds_as_solo_race()
	var pg: RoyalProvingGrounds = pg_packed.instantiate() as RoyalProvingGrounds
	root.add_child(pg)
	for _k: int in range(6):
		await physics_frame
		await process_frame

	_assert(pg.solo_race != null and pg.solo_race.aborted_no_mount, "solo race aborts cleanly when no owned ground mount exists")
	_assert(pg.solo_race != null and not pg.solo_race.abort_message.is_empty(), "abort shows a message when no ground mount exists")
	_assert(pg.solo_race != null and not pg.solo_race.rules.is_racing(), "does not start a stuck race when no ground mount exists")
	_assert(pg._is_exiting_to_menu, "returns to main menu when no ground mount exists")

	if is_instance_valid(pg):
		pg.queue_free()
	if current_scene != null and is_instance_valid(current_scene):
		current_scene.queue_free()
	await process_frame


func _run_real_input_sprint_comparison(pg: RoyalProvingGrounds) -> void:
	var r: RacerEntity = pg.active_racer
	var gloco: GroundLocomotionController = r.locomotion as GroundLocomotionController
	if r == null or gloco == null:
		_assert(false, "real-input sprint test requires active ground racer")
		return

	# Pass 1: race_stamina = null (old behaviour)
	pg.solo_race.restart_race(false)
	for _c1: int in range(195):
		await physics_frame
		await process_frame
		if pg.solo_race.rules.is_racing():
			break
	gloco = r.locomotion as GroundLocomotionController
	gloco.race_stamina = null
	var series_null: Dictionary = await _drive_road_holding_shift_real_input(pg, r, 12.0, "race_stamina=null")

	# Pass 2: with RaceStamina meter
	pg.solo_race.restart_race(false)
	for _c2: int in range(195):
		await physics_frame
		await process_frame
		if pg.solo_race.rules.is_racing():
			break
	gloco = r.locomotion as GroundLocomotionController
	_assert(gloco.race_stamina != null and is_equal_approx(gloco.race_stamina.fill, 1.0), "RaceStamina reset to 1.0 on restart before pass 2")
	var series_meter: Dictionary = await _drive_road_holding_shift_real_input(pg, r, 12.0, "with_meter")

	var top_spd: float = r.handling_profile.top_speed_mps
	var meter_speeds: Array[float] = series_meter["speeds"] as Array[float]
	var sprint_end_sec: float = float(series_meter["sprint_end_sec"])
	var peak_first_4s: float = 0.0
	for idx: int in range(mini(8, meter_speeds.size())):
		peak_first_4s = maxf(peak_first_4s, meter_speeds[idx])
	_assert(peak_first_4s > top_spd + 3.0, "with meter: speed rises above top_speed during sprint (peak=%.2f, top=%.2f)" % [peak_first_4s, top_spd])
	_assert(not bool(series_meter["saw_signature_gait"]), "with meter: player mount gait is never SIGNATURE while race sprinting")
	var expected_sprint_s: float = gloco.race_stamina.sprint_seconds if gloco.race_stamina != null else 4.0
	_assert(sprint_end_sec >= expected_sprint_s - 0.2 and sprint_end_sec <= expected_sprint_s + 0.3, "with meter: sprint ends after about %.1f s (ended at %.2fs)" % [expected_sprint_s, sprint_end_sec])
	if meter_speeds.size() >= 12:
		_assert(meter_speeds[10] <= top_spd + 1.5, "with meter: speed dropped back near top_speed after sprint ended at 5.5s (got %.2f, top=%.2f)" % [meter_speeds[10], top_spd])

	# Restore clean racing state at start line for subsequent checks
	pg.solo_race.restart_race(false)
	for _c3: int in range(195):
		await physics_frame
		await process_frame
		if pg.solo_race.rules.is_racing():
			break
	var _unused_null_count: int = (series_null["speeds"] as Array).size()


func _drive_road_holding_shift_real_input(pg: RoyalProvingGrounds, r: RacerEntity, duration_sec: float, label: String) -> Dictionary:
	r.use_external_input = false
	r.external_input_state = {}
	Input.action_press(&"move_forward")
	Input.action_press(&"action_sprint_boost")

	var speeds: Array[float] = []
	var parts: PackedStringArray = PackedStringArray()
	var total_frames: int = int(roundf(duration_sec * 60.0))
	var sprint_end_sec: float = -1.0
	var was_sprinting: bool = false
	var saw_signature_gait: bool = false
	var gloco: GroundLocomotionController = r.locomotion as GroundLocomotionController

	var total_len: float = float(pg.solo_race.get("_spline_total_len"))
	var arch0_s: float = float(pg.solo_race.get("_arch0_spline_s"))
	for frame_i: int in range(1, total_frames + 1):
		# Gently steer along the road centerline using real move_left / move_right input
		if pg.spline_track != null and total_len > 1.0:
			var proj: Dictionary = pg.spline_track.project_world_point(r.global_position)
			var cur_d: float = float(proj.get("progress_01", 0.0)) * total_len
			var look_d: float = fposmod(cur_d + 10.0, total_len)
			var sample: Dictionary = TailorRaceRival.sample_road_frame(pg.spline_track, look_d, total_len)
			var target_ws: Vector3 = sample["center_ws"] as Vector3
			if pg.solo_race.obstacles != null:
				var cur_lap_s: float = fposmod(cur_d - arch0_s, total_len)
				var obs_list: Array[Dictionary] = pg.solo_race.obstacles.entries
				for oe: Dictionary in obs_list:
					var ahead_m: float = float(oe["lap_s"]) - cur_lap_s
					if ahead_m >= -2.0 and ahead_m <= 26.0:
						var safe_lat: float = pg.solo_race.obstacles.compute_safe_lane_around(oe)
						var right_ws_s: Vector3 = sample["right_ws"] as Vector3
						var r_flat_s: Vector3 = Vector3(right_ws_s.x, 0.0, right_ws_s.z)
						if r_flat_s.length_squared() > 1e-5:
							target_ws += r_flat_s.normalized() * safe_lat
						break
			var to_target: Vector2 = Vector2(target_ws.x - r.global_position.x, target_ws.z - r.global_position.z)
			if to_target.length_squared() > 0.25:
				to_target = to_target.normalized()
				var right3: Vector3 = r.global_transform.basis.x
				var right2: Vector2 = Vector2(right3.x, right3.z).normalized()
				var steer_err: float = right2.dot(to_target)
				if steer_err > 0.02:
					Input.action_press(&"move_right", clampf(steer_err * 2.5, 0.05, 1.0))
					Input.action_release(&"move_left")
				elif steer_err < -0.02:
					Input.action_press(&"move_left", clampf(-steer_err * 2.5, 0.05, 1.0))
					Input.action_release(&"move_right")
				else:
					Input.action_release(&"move_left")
					Input.action_release(&"move_right")

		await physics_frame

		if gloco != null and gloco.race_stamina != null:
			if gloco.race_stamina.sprinting:
				was_sprinting = true
				if r.mount_character != null and r.mount_character.get_gait_mode() == MountCharacter.GaitMode.SIGNATURE:
					saw_signature_gait = true
			elif was_sprinting and sprint_end_sec < 0.0 and gloco.race_stamina.locked:
				sprint_end_sec = float(frame_i) / 60.0

		if frame_i % 30 == 0:
			var t_sec: float = float(frame_i) / 60.0
			var spd: float = r.locomotion.get_forward_speed_mps()
			speeds.append(spd)
			parts.append("%.1fs:%.2f" % [t_sec, spd])
	var _unused_arch0: float = arch0_s

	Input.action_release(&"move_forward")
	Input.action_release(&"action_sprint_boost")
	Input.action_release(&"move_left")
	Input.action_release(&"move_right")
	print("SPEED_SERIES [%s]: %s" % [label, ", ".join(parts)])
	return {"speeds": speeds, "sprint_end_sec": sprint_end_sec, "saw_signature_gait": saw_signature_gait}


func _ride_segment_waypoints(pg: RoyalProvingGrounds, racer: RacerEntity, seg_idx: int) -> void:
	var wps: Array[Dictionary] = pg.solo_race.rules.waypoints
	var nav_lbl: Label = pg.solo_race.get("_nav_lbl") as Label
	var saw_behind: bool = false
	for i: int in range(wps.size()):
		if int(wps[i]["segment"]) != seg_idx:
			continue
		var p_ws: Vector3 = wps[i]["pos_ws"] as Vector3
		var look_ws: Vector3 = p_ws
		if i + 1 < wps.size():
			look_ws = wps[i + 1]["pos_ws"] as Vector3
		var fwd_dir: Vector3 = Vector3(look_ws.x - p_ws.x, 0.0, look_ws.z - p_ws.z)
		if fwd_dir.length_squared() > 0.01:
			fwd_dir = fwd_dir.normalized()
			racer.global_rotation = Vector3(0.0, atan2(-fwd_dir.x, -fwd_dir.z), 0.0)
		racer.global_position = Vector3(p_ws.x, RoyalProvingGrounds.sample_terrain_height(p_ws.x, p_ws.z) + 0.35, p_ws.z)
		racer.velocity = Vector3.ZERO
		if pg.camera_rig != null:
			pg.camera_rig.bind_racer(racer, true)
		await physics_frame
		await process_frame
		if nav_lbl != null and nav_lbl.text.contains("BEHIND"):
			saw_behind = true
	_assert(not saw_behind, "HUD road direction never read BEHIND while riding forward along segment %d" % seg_idx)


func _pass_racer_through_arch(racer: RacerEntity, arch: TrackSpeedArch3D, forward: bool = true) -> void:
	if racer == null or arch == null:
		return
	var fwd: Vector3 = -arch.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var travel: Vector3 = fwd if forward else -fwd
	racer.global_rotation = Vector3(0.0, atan2(-travel.x, -travel.z), 0.0)

	var p_start: Vector3 = arch.global_position - travel * 3.5
	var p_mid: Vector3 = arch.global_position
	var p_end: Vector3 = arch.global_position + travel * 3.5
	for p: Vector3 in [p_start, p_mid, p_end]:
		racer.global_position = Vector3(p.x, RoyalProvingGrounds.sample_terrain_height(p.x, p.z) + 0.35, p.z)
		racer.velocity = Vector3.ZERO
		await physics_frame
		await physics_frame
		await process_frame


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
