extends SceneTree

## Headless verification for Race Guidance & Rail Assist (Solo Race & Tailor Race):
## 1. Settings default OFF and persist in gameplay_settings.json without altering auto_gallop or mouse_steers_mount.
## 2. Free riding is completely unaffected (no guide visuals, no rail assist).
## 3. In Solo Race & Tailor Race:
##    - Arrows, gate beam, minimap appear only when race_guide_enabled is ON.
##    - Off-screen gate edge marker appears with accurate distance in metres when gate is off-screen.
##    - Wrong-way warning waits ~1.5 s before showing and clears when facing forward.
##    - Rail assist does nothing when OFF, when braking, stopped, airborne high, or facing backwards.
##    - Rail assist yields immediately to a held player turn (so shortcuts remain reachable).
##    - Rail assist keeps a hands-off mount on the road for a full lap in Solo Race.

const PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"

var _failures: int = 0
var _tmp_dir: String = ""


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_tmp_dir = ProjectSettings.globalize_path("user://_race_guidance_verify_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_tmp_dir)

	var sm: Node = root.get_node_or_null("SaveManager")
	var saved_guide: bool = bool(sm.get("race_guide_enabled")) if sm != null else false
	var saved_rail: bool = bool(sm.get("race_rail_assist_enabled")) if sm != null else false
	var saved_auto: bool = bool(sm.get("auto_gallop_assist")) if sm != null else false
	var saved_mouse: bool = bool(sm.get("mouse_steers_mount")) if sm != null else false

	# Isolate SaveManager roster & progression so tests never touch the player's real save
	if sm != null:
		var roster_dir: String = _tmp_dir.path_join("roster")
		DirAccess.make_dir_recursive_absolute(roster_dir)
		sm.call("set_roster_base_dir", roster_dir)
		var c_res: Dictionary = sm.call("create_character", "Princess GuideVerify", CharacterRoster.MODE_STANDARD) as Dictionary
		_assert(bool(c_res.get("ok", false)), "created isolated Standard princess for guidance verify")
		var cid: String = String(sm.call("get_active_character_id"))
		_assert(sm.call("finish_character_creation", cid, "palace", "mount_horse", "mount_pegasus") == OK, "finished isolated princess creation")

	_test_config_and_settings_persistence(sm)
	await _test_free_riding_unaffected(sm)
	await _test_solo_race_guide_and_rail_assist(sm)
	await _test_tailor_race_minimap_rivals(sm)

	if sm != null:
		sm.set("race_guide_enabled", saved_guide)
		sm.set("race_rail_assist_enabled", saved_rail)
		sm.set("auto_gallop_assist", saved_auto)
		sm.set("mouse_steers_mount", saved_mouse)

	_remove_dir_recursive(_tmp_dir)

	if _failures > 0:
		print("FAIL: %d race guidance/rail assist check(s) failed." % _failures)
		quit(1)
		return
	print("PASS: race guidance switches, persistence, arrows/beam/minimap, edge marker, wrong-way timing, rail assist hands-off lap, turn override, and free-ride isolation.")
	quit(0)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		print("FAIL: ", msg)


func _test_config_and_settings_persistence(sm: Node) -> void:
	var cfg: Dictionary = RaceGuide.load_config()
	_assert(not cfg.is_empty(), "data/racing/race_guidance.json loads as Dictionary")
	_assert(cfg.has("guide") and cfg.has("rail_assist"), "race_guidance.json has guide and rail_assist sections")

	if sm == null:
		_assert(false, "SaveManager autoload present")
		return

	var tmp_settings: String = _tmp_dir.path_join("gameplay_settings.json")
	sm.call("reset_gameplay_settings", false, tmp_settings)
	_assert(bool(sm.get("race_guide_enabled")) == false, "race_guide_enabled defaults to false")
	_assert(bool(sm.get("race_rail_assist_enabled")) == false, "race_rail_assist_enabled defaults to false")

	# Preserve auto_gallop & mouse_steers_mount preferences when toggling guide/rail assist
	sm.set("auto_gallop_assist", true)
	sm.set("mouse_steers_mount", true)
	sm.set("race_guide_enabled", true)
	sm.set("race_rail_assist_enabled", true)
	var err_s: int = int(sm.call("save_gameplay_settings", tmp_settings))
	_assert(err_s == OK, "save_gameplay_settings succeeded (err=%d)" % err_s)

	sm.call("reset_gameplay_settings", false, tmp_settings)
	_assert(bool(sm.get("race_guide_enabled")) == false, "reset_gameplay_settings resets race_guide_enabled to false")
	_assert(bool(sm.get("race_rail_assist_enabled")) == false, "reset_gameplay_settings resets race_rail_assist_enabled to false")

	var err_l: int = int(sm.call("load_gameplay_settings", tmp_settings))
	_assert(err_l == OK, "load_gameplay_settings succeeded (err=%d)" % err_l)
	_assert(bool(sm.get("race_guide_enabled")) == true, "race_guide_enabled persisted across save/load")
	_assert(bool(sm.get("race_rail_assist_enabled")) == true, "race_rail_assist_enabled persisted across save/load")
	_assert(bool(sm.get("auto_gallop_assist")) == true, "auto_gallop_assist preference preserved")
	_assert(bool(sm.get("mouse_steers_mount")) == true, "mouse_steers_mount preference preserved")

	sm.call("reset_gameplay_settings", false, tmp_settings)


func _test_free_riding_unaffected(sm: Node) -> void:
	SoloRace.clear_pending_solo_race_launch()
	if sm != null:
		sm.set("race_guide_enabled", true)
		sm.set("race_rail_assist_enabled", true)

	var packed: PackedScene = ResourceLoader.load(PROVING_GROUNDS_SCENE) as PackedScene
	var pg: RoyalProvingGrounds = packed.instantiate() as RoyalProvingGrounds
	root.add_child(pg)
	for _i: int in range(12):
		await physics_frame
		await process_frame

	_assert(pg.solo_race == null, "Free riding has solo_race == null")
	_assert(pg.find_child("RaceGuide", true, false) == null, "Free riding has no RaceGuide node")

	# Verify UI toggles exist in HUD ESC menu and RoyalSettingsPanel
	_assert(pg.hud != null, "TrainingGroundHud present in Proving Grounds")
	if pg.hud != null:
		var btn_rg: Button = pg.hud.get("_esc_race_guide_btn") as Button
		var btn_ra: Button = pg.hud.get("_esc_rail_assist_btn") as Button
		_assert(btn_rg != null and btn_ra != null, "ESC menu has Race Guide and Rail Assist quick switches")
		var sp: RoyalSettingsPanel = pg.hud.get("_settings_panel") as RoyalSettingsPanel
		_assert(sp != null, "RoyalSettingsPanel present in HUD")
		if sp != null:
			_assert(sp.get("_cb_race_guide") != null and sp.get("_cb_rail_assist") != null, "RoyalSettingsPanel has Race Guide and Rail Assist switches")

	# Mount horse in free riding, compare identical 30-frame run with rail assist OFF vs ON
	var mounted_ok: bool = pg.whistle_and_mount_by_id(&"mount_horse")
	_assert(mounted_ok and pg.active_racer != null, "Mounted horse in free riding")
	if pg.active_racer != null and pg.spline_track != null:
		var r: RacerEntity = pg.active_racer
		r.use_external_input = true
		r.external_input_state = {"move": Vector2(0.0, -1.0)}
		var total_len: float = pg.spline_track.get_total_length_m()
		var sample: Dictionary = TailorRaceRival.sample_road_frame(pg.spline_track, 100.0, total_len)
		var c: Vector3 = sample["center_ws"] as Vector3
		var t: Vector3 = sample["tangent_ws"] as Vector3
		var right: Vector3 = sample["right_ws"] as Vector3
		var pos_edge: Vector3 = c + right * 2.8
		pos_edge.y = RoyalProvingGrounds.sample_terrain_height(pos_edge.x, pos_edge.z) + 0.12
		var start_yaw: float = atan2(-t.x, -t.z)

		var yaw_results: Array[float] = []
		for assist_flag: bool in [false, true]:
			if sm != null:
				sm.set("race_rail_assist_enabled", assist_flag)
			r.global_position = pos_edge
			r.global_rotation = Vector3(0.0, start_yaw, 0.0)
			if r.locomotion != null:
				r.locomotion.reset_state()
			for _f: int in range(30):
				await physics_frame
			yaw_results.append(r.global_rotation.y)
		var yaw_diff: float = absf(angle_difference(yaw_results[0], yaw_results[1]))
		_assert(yaw_diff < 0.005, "Free riding yaw unaffected by rail assist even when setting is ON (diff=%.4f rad)" % yaw_diff)

	pg.queue_free()
	for _k: int in range(4):
		await process_frame


func _test_solo_race_guide_and_rail_assist(sm: Node) -> void:
	if sm != null:
		sm.set("race_guide_enabled", false)
		sm.set("race_rail_assist_enabled", false)
		sm.set("auto_gallop_assist", false)
		sm.set("mouse_steers_mount", false)

	SoloRace.request_next_proving_grounds_as_solo_race()
	var packed: PackedScene = ResourceLoader.load(PROVING_GROUNDS_SCENE) as PackedScene
	var pg: RoyalProvingGrounds = packed.instantiate() as RoyalProvingGrounds
	root.add_child(pg)
	for _i: int in range(15):
		await physics_frame
		await process_frame

	var sr: SoloRace = pg.solo_race
	_assert(sr != null and sr.race_guide != null and sr.rail_assist != null, "SoloRace created RaceGuide and RaceRailAssist")
	if sr == null or sr.race_guide == null or pg.active_racer == null:
		pg.queue_free()
		return

	# Skip countdown to RACING
	sr._waiting_for_ready = false
	sr.rules.start_countdown(0.0)
	pg.active_racer.input_blocked = false
	pg.active_racer.physics_frozen = false
	pg.active_racer.use_external_input = true
	pg.active_racer.external_input_state = {"move": Vector2.ZERO}
	await process_frame
	await physics_frame

	# 1. With race_guide_enabled == false: arrows, beam, minimap, edge marker all hidden
	_assert(not sr.race_guide.is_guide_visible(), "Guide hidden when race_guide_enabled is OFF")
	_assert(sr.race_guide.get_visible_chevron_count() == 0, "0 visible chevrons when OFF")
	_assert(not sr.race_guide.is_beam_visible(), "Gate beam hidden when OFF")
	_assert(not sr.race_guide.is_minimap_visible(), "Minimap hidden when OFF")

	# 2. Turn race_guide_enabled == true: arrows, beam, minimap appear
	if sm != null:
		sm.set("race_guide_enabled", true)
	await process_frame
	await process_frame
	_assert(sr.race_guide.is_guide_visible(), "Guide visible when race_guide_enabled is ON")
	_assert(sr.race_guide.get_visible_chevron_count() == sr.race_guide.chevron_count, "All %d chevrons visible when ON" % sr.race_guide.chevron_count)
	_assert(sr.race_guide.is_beam_visible(), "Gate light beam visible when ON")
	_assert(sr.race_guide.is_minimap_visible(), "Minimap visible when ON")
	_assert(sr.race_guide.minimap.get_road_point_count() > 20, "Minimap road outline populated")

	# 2b. Verify road arrows float 0.20 m above the road/bridge/water surface at several places (straight, bridge slope, brook crossing)
	_assert(absf(sr.race_guide.chevron_height_offset_m - 0.20) < 0.005, "chevron_height_offset_m configured to 0.20 m (got %.3f)" % sr.race_guide.chevron_height_offset_m)
	_verify_chevron_heights_across_track(pg, sr)

	# 3. Off-screen gate edge marker: distance, behind-left, behind-right, straight-behind, and HUD avoidance
	var arch1: TrackSpeedArch3D = sr._arches_by_cp.get(1, null) as TrackSpeedArch3D
	var cam: Camera3D = pg.camera_rig.camera if pg.camera_rig != null else null
	if arch1 != null and cam != null:
		var expected_dist: float = pg.active_racer.global_position.distance_to(arch1.global_position)
		var vp_sz: Vector2 = cam.get_viewport().get_visible_rect().size if cam.get_viewport() != null else Vector2(1920.0, 1080.0)
		var away_dir: Vector3 = (pg.active_racer.global_position - arch1.global_position)
		away_dir.y = 0.0
		away_dir = away_dir.normalized() if away_dir.length_squared() > 0.01 else Vector3.BACK
		cam.global_position = pg.active_racer.global_position + Vector3(0.0, 2.5, 0.0)

		# 3a. Gate directly behind camera -> bottom of screen, never pointing UP, clear of top-center race clock
		cam.look_at(cam.global_position + away_dir * 20.0 + Vector3(0.0, -3.5, 0.0), Vector3.UP)
		sr._update_race_guide(1.0 / 60.0, false)
		_assert(sr.race_guide.is_edge_marker_visible(), "Edge marker appears when next gate is behind camera")
		var got_dist: float = sr.race_guide.get_edge_marker_distance_m()
		_assert(absf(got_dist - expected_dist) < 2.0, "Edge marker distance matches gate distance (got=%.1fm expected=%.1fm)" % [got_dist, expected_dist])
		var pos_behind: Vector2 = sr.race_guide.get_edge_marker_screen_pos()
		var dir_behind: Vector2 = sr.race_guide.get_edge_marker_dir()
		_assert(dir_behind.y > 0.5 and pos_behind.y > vp_sz.y * 0.5, "Behind-camera edge marker points down to bottom half (pos=%s dir=%s)" % [str(pos_behind), str(dir_behind)])

		# 3b. Gate behind-left (camera turned +135 deg right of gate) -> marker on LEFT side, not pointing UP
		var to_gate_flat: Vector3 = -away_dir
		var look_right_of_gate: Vector3 = to_gate_flat.rotated(Vector3.UP, deg_to_rad(-135.0))
		cam.look_at(cam.global_position + look_right_of_gate * 20.0 + Vector3(0.0, -3.5, 0.0), Vector3.UP)
		sr._update_race_guide(1.0 / 60.0, false)
		var pos_bl: Vector2 = sr.race_guide.get_edge_marker_screen_pos()
		var dir_bl: Vector2 = sr.race_guide.get_edge_marker_dir()
		_assert(sr.race_guide.is_edge_marker_visible() and pos_bl.x < vp_sz.x * 0.5 and dir_bl.x < 0.0 and dir_bl.y >= 0.0, "Behind-left gate places marker on left side without pointing UP (pos=%s dir=%s)" % [str(pos_bl), str(dir_bl)])

		# 3c. Gate behind-right (camera turned +135 deg left of gate) -> marker on RIGHT side, not pointing UP, clear of minimap
		var look_left_of_gate: Vector3 = to_gate_flat.rotated(Vector3.UP, deg_to_rad(135.0))
		cam.look_at(cam.global_position + look_left_of_gate * 20.0 + Vector3(0.0, -3.5, 0.0), Vector3.UP)
		sr._update_race_guide(1.0 / 60.0, false)
		var pos_br: Vector2 = sr.race_guide.get_edge_marker_screen_pos()
		var dir_br: Vector2 = sr.race_guide.get_edge_marker_dir()
		_assert(sr.race_guide.is_edge_marker_visible() and pos_br.x > vp_sz.x * 0.5 and dir_br.x > 0.0 and dir_br.y >= 0.0, "Behind-right gate places marker on right side without pointing UP (pos=%s dir=%s)" % [str(pos_br), str(dir_br)])
		if sr.race_guide.minimap != null:
			var mm_rect: Rect2 = sr.race_guide.minimap.get_rect()
			var badge_rect_br: Rect2 = Rect2(pos_br - Vector2(63.0, 21.0), Vector2(126.0, 42.0))
			_assert(not badge_rect_br.intersects(mm_rect), "Edge marker never overlaps minimap (badge=%s minimap=%s)" % [str(badge_rect_br), str(mm_rect)])

		# Point camera directly AT Gate 1 -> edge marker hides
		cam.look_at(arch1.global_position + Vector3(0.0, 4.5, 0.0), Vector3.UP)
		sr._update_race_guide(1.0 / 60.0, false)
		_assert(not sr.race_guide.is_edge_marker_visible(), "Edge marker hides when next gate is on screen")

	# 4. Wrong-way timing: ~1.5 s delay before showing, clears on turning forward
	var orig_yaw: float = pg.active_racer.global_rotation.y
	pg.active_racer.global_rotation.y = wrapf(orig_yaw + PI, -PI, PI)
	if pg.active_racer.locomotion != null:
		pg.active_racer.locomotion.sync_heading_from_racer()
	sr.race_guide.reset_state()
	for _w1: int in range(48): # 0.80 s
		sr._update_race_guide(1.0 / 60.0, false)
	_assert(not sr.race_guide.is_wrong_way_active(), "Wrong-way does NOT trigger after 0.8s (timer=%.2f)" % sr.race_guide.get_wrong_way_timer())
	for _w2: int in range(54): # +0.90 s = 1.70 s total
		sr._update_race_guide(1.0 / 60.0, false)
	_assert(sr.race_guide.is_wrong_way_active(), "Wrong-way triggers after >1.5s (timer=%.2f)" % sr.race_guide.get_wrong_way_timer())
	# Turn back forward -> clears immediately
	pg.active_racer.global_rotation.y = orig_yaw
	if pg.active_racer.locomotion != null:
		pg.active_racer.locomotion.sync_heading_from_racer()
	sr._update_race_guide(1.0 / 60.0, false)
	_assert(not sr.race_guide.is_wrong_way_active(), "Wrong-way clears when facing forward again")

	# 5. Rail assist edge-case guards (OFF, braking, stopped, airborne high, held turn override)
	var r: RacerEntity = pg.active_racer
	var st: TrackSplineRibbon3D = pg.spline_track
	var total_len: float = sr._spline_total_len
	var sample_mid: Dictionary = TailorRaceRival.sample_road_frame(st, fposmod(sr._arch0_spline_s + 80.0, total_len), total_len)
	var c_mid: Vector3 = sample_mid["center_ws"] as Vector3
	var t_mid: Vector3 = sample_mid["tangent_ws"] as Vector3
	var r_mid: Vector3 = sample_mid["right_ws"] as Vector3
	var edge_p: Vector3 = c_mid + r_mid * 3.5
	edge_p.y = RoyalProvingGrounds.sample_terrain_height(edge_p.x, edge_p.z) + 0.12
	var fwd_yaw: float = atan2(-t_mid.x, -t_mid.z)

	r.global_position = edge_p
	r.global_rotation = Vector3(0.0, fwd_yaw, 0.0)
	if r.locomotion != null:
		r.locomotion.reset_state()
		(r.locomotion as GroundLocomotionController)._forward_speed = 14.0
	r.velocity = Vector3(-sin(fwd_yaw), 0.0, -cos(fwd_yaw)) * 14.0
	sr.rail_assist.reset()

	# 5a. Disabled -> does nothing
	var res_off: Dictionary = sr.rail_assist.step_assist(1.0 / 60.0, false, true, false, r, st, sr._arch0_spline_s, total_len, {"move": Vector2(0.0, -1.0)})
	_assert(not bool(res_off["active"]), "Rail assist does nothing when OFF")

	# 5b. Braking -> does nothing
	var res_brk: Dictionary = sr.rail_assist.step_assist(1.0 / 60.0, true, true, false, r, st, sr._arch0_spline_s, total_len, {"move": Vector2(0.0, -1.0), "brake_held": true})
	_assert(not bool(res_brk["active"]) and String(res_brk["reason"]) == "braking", "Rail assist does not act when braking")

	# 5c. Held turn -> yields immediately
	var res_turn: Dictionary = sr.rail_assist.step_assist(1.0 / 60.0, true, true, false, r, st, sr._arch0_spline_s, total_len, {"move": Vector2(1.0, -1.0)})
	_assert(not bool(res_turn["active"]) and String(res_turn["reason"]) == "player_steer_override", "Rail assist yields immediately to held turn")

	# 5d. Stopped -> does nothing
	sr.rail_assist.reset()
	(r.locomotion as GroundLocomotionController)._forward_speed = 0.0
	var res_stop: Dictionary = sr.rail_assist.step_assist(1.0 / 60.0, true, true, false, r, st, sr._arch0_spline_s, total_len, {"move": Vector2.ZERO})
	_assert(not bool(res_stop["active"]) and String(res_stop["reason"]) == "stopped", "Rail assist does not act when stopped")

	# 5e. Airborne (normal ground jump < 2.2 m AGL) -> does nothing
	sr.rail_assist.reset()
	r.global_position = edge_p + Vector3(0.0, 0.25, 0.0)
	r.global_rotation = Vector3(0.0, fwd_yaw, 0.0)
	if r.locomotion != null:
		r.locomotion.reset_state()
		(r.locomotion as GroundLocomotionController)._forward_speed = 14.0
	r.velocity = Vector3(-sin(fwd_yaw), 0.0, -cos(fwd_yaw)) * 14.0
	r.external_input_state = {"move": Vector2(0.0, -1.0)}
	for _settle: int in range(6):
		await physics_frame
	r.external_input_state = {"move": Vector2(0.0, -1.0), "jump_just_pressed": true, "jump_held": true}
	await physics_frame
	await process_frame
	r.external_input_state = {"move": Vector2(0.0, -1.0), "jump_just_pressed": false, "jump_held": false}
	var saw_airborne_jump: bool = false
	var assist_during_jump: bool = false
	for _jf: int in range(20):
		await physics_frame
		var j_tele: Dictionary = r.locomotion.get_telemetry()
		if bool(j_tele.get("is_airborne", false)):
			saw_airborne_jump = true
			var res_jmp: Dictionary = sr.rail_assist.step_assist(1.0 / 60.0, true, true, false, r, st, sr._arch0_spline_s, total_len, {"move": Vector2(0.0, -1.0)})
			if bool(res_jmp["active"]) or String(res_jmp["reason"]) != "airborne":
				assist_during_jump = true
	_assert(saw_airborne_jump, "Ground mount became airborne during real jump test (vel_y=%.2f on_floor=%s)" % [r.velocity.y, str(r.is_on_floor())])
	_assert(not assist_during_jump, "Rail assist does nothing while airborne on a normal ground jump")

	# 5e2. High airborne fallback -> does nothing
	sr.rail_assist.reset()
	(r.locomotion as GroundLocomotionController)._forward_speed = 14.0
	r.global_position = edge_p + Vector3(0.0, 4.5, 0.0)
	var res_air: Dictionary = sr.rail_assist.step_assist(1.0 / 60.0, true, true, false, r, st, sr._arch0_spline_s, total_len, {"move": Vector2(0.0, -1.0)})
	_assert(not bool(res_air["active"]) and String(res_air["reason"]) == "airborne", "Rail assist does not act when airborne high (reason=%s)" % String(res_air["reason"]))

	# 5e3. Drifting -> does nothing even when steer_in == 0
	sr.rail_assist.reset()
	r.global_position = edge_p
	r.global_rotation = Vector3(0.0, fwd_yaw, 0.0)
	(r.locomotion as GroundLocomotionController)._forward_speed = 14.0
	(r.locomotion as GroundLocomotionController).set("_is_drifting", true)
	var res_drift: Dictionary = sr.rail_assist.step_assist(1.0 / 60.0, true, true, false, r, st, sr._arch0_spline_s, total_len, {"move": Vector2(0.0, -1.0)})
	(r.locomotion as GroundLocomotionController).set("_is_drifting", false)
	_assert(not bool(res_drift["active"]) and String(res_drift["reason"]) == "drifting", "Rail assist does nothing during a drift (reason=%s)" % String(res_drift["reason"]))

	# 5e4. Mouse Steers Mount -> yields whenever camera heading differs from mount heading (even with move.x == 0)
	sr.rail_assist.reset()
	r.global_position = edge_p
	r.global_rotation = Vector3(0.0, fwd_yaw, 0.0)
	(r.locomotion as GroundLocomotionController)._forward_speed = 14.0
	var res_mouse: Dictionary = sr.rail_assist.step_assist(
		1.0 / 60.0, true, true, false, r, st, sr._arch0_spline_s, total_len,
		{"move": Vector2(0.0, -1.0), "mouse_steers_mount": true, "camera_yaw_rad": wrapf(fwd_yaw + 0.35, -PI, PI)}
	)
	_assert(not bool(res_mouse["active"]) and String(res_mouse["reason"]) == "mouse_steer_override", "Rail assist yields to Mouse Steers Mount when camera heading differs (reason=%s)" % String(res_mouse["reason"]))

	# 5f. Held turn actually steers the mount off the road (for future shortcuts)
	sr.restart_race(false)
	sr._waiting_for_ready = false
	sr.rules.start_countdown(0.0)
	r.input_blocked = false
	r.physics_frozen = false
	if sm != null:
		sm.set("race_rail_assist_enabled", true)
	r.global_position = Vector3(c_mid.x, RoyalProvingGrounds.sample_terrain_height(c_mid.x, c_mid.z) + 0.12, c_mid.z)
	r.global_rotation = Vector3(0.0, fwd_yaw, 0.0)
	if r.locomotion != null:
		r.locomotion.reset_state()
	r.use_external_input = true
	var max_lat_held_turn: float = 0.0
	var assist_fought_turn: bool = false
	for ht: int in range(120): # 2.0 s
		r.external_input_state = {"move": Vector2(-0.55 if ht < 40 else -0.32, -1.0)} # Held turn > override_steer_threshold
		await physics_frame
		if bool(sr.rail_assist.last_result.get("active", false)):
			assist_fought_turn = true
		var c_ht: Dictionary = RaceObstacles.compute_road_coords(st, sr._arch0_spline_s, total_len, r.global_position, 80.0)
		max_lat_held_turn = maxf(max_lat_held_turn, absf(float(c_ht["lateral_m"])))
	_assert(not assist_fought_turn, "Rail assist never activates while player holds a turn")
	_assert(max_lat_held_turn > 7.5, "Held turn overrides rail assist and cleanly leaves the road (max_lat=%.2fm)" % max_lat_held_turn)

	# 6. Full hands-off lap with rail assist ON: stays on road and finishes the lap!
	sr.restart_race(false)
	sr._waiting_for_ready = false
	sr.rules.start_countdown(0.0)
	r.input_blocked = false
	r.physics_frozen = false
	if sm != null:
		sm.set("race_rail_assist_enabled", true)
		sm.set("race_guide_enabled", true)
	r.use_external_input = true
	r.external_input_state = {"move": Vector2(0.0, -1.0)} # Pure forward throttle, zero steering

	var max_lat_hands_off: float = 0.0
	var max_lat_grounded: float = 0.0
	var post_air_frames: int = 0
	var finished_lap: bool = false
	var prev_s_lap: float = -6.0
	for step_i: int in range(4200): # up to 70 s at 60 Hz
		await physics_frame
		if step_i % 6 == 0:
			await process_frame
		var c_lo: Dictionary = RaceObstacles.compute_road_coords(st, sr._arch0_spline_s, total_len, r.global_position, prev_s_lap)
		prev_s_lap = float(c_lo["lap_s"])
		var lat_now: float = absf(float(c_lo["lateral_m"]))
		max_lat_hands_off = maxf(max_lat_hands_off, lat_now)
		var tele_lo: Dictionary = r.locomotion.get_telemetry() if r.locomotion != null else {}
		if bool(tele_lo.get("is_airborne", false)):
			post_air_frames = 75 # ~1.25 s recovery window after launching off a track jump ramp
		elif post_air_frames > 0:
			post_air_frames -= 1
		else:
			max_lat_grounded = maxf(max_lat_grounded, lat_now)
		if sr.rules.is_finished():
			finished_lap = true
			break
	_assert(finished_lap, "Hands-off mount with rail assist completed a full lap (gate_step=%d, lap_s=%.1f/%.1f)" % [sr.rules.gate_step, prev_s_lap, total_len])
	_assert(max_lat_grounded <= 4.8, "Hands-off mount stayed on the road while grounded for the entire lap (grounded_max=%.2fm, overall_max=%.2fm)" % [max_lat_grounded, max_lat_hands_off])
	_assert(max_lat_hands_off <= 7.0, "Hands-off mount stayed within ramp-landing corridor (overall_max=%.2fm)" % max_lat_hands_off)

	pg.queue_free()
	for _k: int in range(4):
		await process_frame


func _test_tailor_race_minimap_rivals(sm: Node) -> void:
	if sm != null:
		sm.set("race_guide_enabled", true)
		sm.set("race_rail_assist_enabled", false)
	SoloRace.request_next_proving_grounds_as_tailor_race()
	var packed: PackedScene = ResourceLoader.load(PROVING_GROUNDS_SCENE) as PackedScene
	var pg: RoyalProvingGrounds = packed.instantiate() as RoyalProvingGrounds
	root.add_child(pg)
	for _i: int in range(15):
		await physics_frame
		await process_frame

	var sr: SoloRace = pg.solo_race
	_assert(sr != null and sr.is_tailor_race(), "Tailor Race launched")
	if sr != null and sr.race_guide != null:
		sr._waiting_for_ready = false
		sr.rules.start_countdown(0.0)
		await process_frame
		await process_frame
		_assert(sr.race_guide.is_minimap_visible(), "Minimap visible in Tailor Race when guide ON")
		_assert(sr.race_guide.minimap.get_rival_marker_count() == sr.rivals.size() and sr.rivals.size() == 3, "Minimap tracks all 3 Tailor Race rivals (got %d)" % sr.race_guide.minimap.get_rival_marker_count())

	pg.queue_free()
	for _k: int in range(4):
		await process_frame


func _verify_chevron_heights_across_track(pg: RoyalProvingGrounds, sr: SoloRace) -> void:
	var st: TrackSplineRibbon3D = pg.spline_track
	var total_len: float = sr._spline_total_len
	if st == null or total_len <= 1.0:
		_assert(false, "TrackSplineRibbon3D available for arrow height verification")
		return

	# Locate bridge center and west brook ford crossing along lap_s
	var bridge_center_s: float = 120.0
	var best_br_d: float = 1e9
	var brook_center_s: float = 215.0
	var deepest_brook_y: float = 999.0
	var steps: int = int(total_len / 2.0)
	for i: int in range(steps):
		var ls: float = float(i) * 2.0
		var d_sp: float = fposmod(sr._arch0_spline_s + ls, total_len)
		var samp: Dictionary = TailorRaceRival.sample_road_frame(st, d_sp, total_len)
		var c: Vector3 = samp["center_ws"] as Vector3
		var d_br: float = Vector2(c.x, c.z).distance_to(st.bridge_center_xz)
		if d_br < best_br_d:
			best_br_d = d_br
			bridge_center_s = ls
		if d_br > 25.0 and c.x < RoyalProvingGrounds.BROOK_EAST_X and absf(c.z - RoyalProvingGrounds.sample_brook_center_z(c.x)) < RoyalProvingGrounds.BROOK_HALF_M:
			var ty: float = RoyalProvingGrounds.sample_terrain_height(c.x, c.z)
			if ty < deepest_brook_y:
				deepest_brook_y = ty
				brook_center_s = ls

	var probe_places: Array[Dictionary] = [
		{"name": "straight", "lap_s": 60.0},
		{"name": "bridge", "lap_s": fposmod(bridge_center_s - 26.0, total_len)},
		{"name": "brook", "lap_s": fposmod(brook_center_s - 24.0, total_len)},
	]

	var w3d: World3D = pg.get_world_3d()
	var space_state: PhysicsDirectSpaceState3D = w3d.direct_space_state if w3d != null else null
	var bridge_checked: int = 0
	var brook_water_checked: int = 0
	var total_checked: int = 0

	for place: Dictionary in probe_places:
		var pname: String = String(place["name"])
		var ls: float = float(place["lap_s"])
		sr.race_guide.update_guide(
			1.0 / 60.0, true, true, true, false,
			pg.active_racer, pg.camera_rig.camera if pg.camera_rig != null else null,
			st, sr._arch0_spline_s, total_len, ls,
			sr._arches_by_cp.get(1, null) as TrackSpeedArch3D, "GATE 1", [], false
		)
		for ch: MeshInstance3D in sr.race_guide.chevron_nodes:
			if ch == null or not ch.visible:
				continue
			total_checked += 1
			var pos: Vector3 = ch.global_position
			var terrain_y: float = RoyalProvingGrounds.sample_terrain_height(pos.x, pos.z)
			var surf_y: float = terrain_y
			if space_state != null:
				var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
					Vector3(pos.x, pos.y + 4.0, pos.z),
					Vector3(pos.x, pos.y - 4.0, pos.z),
					PaintedLandscape.GROUND_LAYER
				)
				var hit: Dictionary = space_state.intersect_ray(q)
				if not hit.is_empty():
					surf_y = (hit["position"] as Vector3).y

			var in_brook_band: bool = pos.x < RoyalProvingGrounds.BROOK_EAST_X and absf(pos.z - RoyalProvingGrounds.sample_brook_center_z(pos.x)) < RoyalProvingGrounds.BROOK_HALF_M
			var over_water: bool = in_brook_band and surf_y < RoyalProvingGrounds.WATER_SURFACE_Y
			var expected_surf_y: float = RoyalProvingGrounds.WATER_SURFACE_Y if over_water else surf_y
			var clearance: float = pos.y - expected_surf_y

			if Vector2(pos.x, pos.z).distance_to(st.bridge_center_xz) < 10.5:
				bridge_checked += 1
			if over_water:
				brook_water_checked += 1

			_assert(
				clearance >= 0.17 and clearance <= 0.30,
				"Arrow at %s (%s) floats ~0.20 m above %s (clearance=%.3f m, arrow_y=%.3f, surf_y=%.3f)" % [
					pname, ch.name, "water" if over_water else "road", clearance, pos.y, expected_surf_y
				]
			)

	_assert(total_checked >= 18, "Checked chevron heights across straight, bridge, and brook (checked=%d)" % total_checked)
	_assert(bridge_checked >= 1, "At least one chevron verified on the bridge slope/deck (got %d)" % bridge_checked)
	_assert(brook_water_checked >= 1, "At least one chevron verified floating above brook crossing water (got %d)" % brook_water_checked)


func _remove_dir_recursive(abs_dir: String) -> void:
	var da: DirAccess = DirAccess.open(abs_dir)
	if da == null:
		return
	da.list_dir_begin()
	var fn: String = da.get_next()
	while not fn.is_empty():
		if fn != "." and fn != "..":
			var child_p: String = abs_dir.path_join(fn)
			if da.current_is_dir():
				_remove_dir_recursive(child_p)
			else:
				DirAccess.remove_absolute(child_p)
		fn = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(abs_dir)
