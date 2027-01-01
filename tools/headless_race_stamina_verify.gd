extends SceneTree

## Headless verification for Race Sprint Stamina (Part 1):
## 1. Config loading, built-in fallback when missing, and per-mount overrides.
## 2. Exact stamina timing: 4.0 s drain, 14.0 s refill, 1.8x draft refill, 25% unlock lockout,
##    and RaceStamina.is_drafting boundary conditions.
## 3. Rival sprint judgement (pure function): contested sprint, reserve preservation,
##    final-stretch burn, full-meter dump, lockout respect, and hysteresis (no flickering).
## 4. GroundLocomotionController with race_stamina == null (legacy burst unchanged) and
##    with race_stamina assigned (hold-to-sprint, throttle/brake gating, short boost timer
##    preserving off-road/water penalties, no speed snap, external boost preserved,
##    single signature_burst_triggered per sprint start, reset_state preserves race_stamina).
## 5. RaceStaminaBar UI widget: non-mouse-catching, label, locked colour, unlock mark, draft hint.

var _failures: int = 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame

	_test_config_and_overrides()
	_test_stamina_timings_and_drafting()
	_test_rival_judgement()
	_test_ground_controller_without_stamina()
	_test_ground_controller_with_stamina()
	_test_stamina_bar_ui()

	if _failures > 0:
		print("FAIL: %d race stamina check(s) failed." % _failures)
		quit(1)
		return
	print("PASS: race stamina config, timings, drafting, rival judgement, ground locomotion hook, and stamina bar UI.")
	quit(0)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		print("FAIL: ", msg)


func _test_config_and_overrides() -> void:
	# Unspecified mount uses defaults from sprint_stamina.json (4.0 s / 14.0 s / null)
	var st_def: RaceStamina = RaceStamina.new(&"")
	_assert(is_equal_approx(st_def.sprint_seconds, 4.0), "default sprint_seconds == 4.0 (got %.3f)" % st_def.sprint_seconds)
	_assert(is_equal_approx(st_def.refill_seconds, 14.0), "default refill_seconds == 14.0 (got %.3f)" % st_def.refill_seconds)
	_assert(is_equal_approx(st_def.draft_refill_mult, 1.8), "default draft_refill_mult == 1.8 (got %.3f)" % st_def.draft_refill_mult)
	_assert(is_equal_approx(st_def.draft_range_m, 12.0), "default draft_range_m == 12.0 (got %.3f)" % st_def.draft_range_m)
	_assert(is_equal_approx(st_def.unlock_fraction, 0.25), "default unlock_fraction == 0.25 (got %.3f)" % st_def.unlock_fraction)
	_assert(st_def.sprint_speed == null, "default sprint_speed == null")
	_assert(is_equal_approx(st_def.get_sprint_bonus_mps(20.2, 7.2, 1.0), 7.2), "default sprint_speed null uses signature_burst_bonus_mps * tune_accel_surge")
	_assert(is_equal_approx(st_def.get_sprint_bonus_mps(20.2, 7.2, 1.25), 9.0), "default sprint_speed null scales by tune_accel_surge")

	# Per-mount stats loaded from data/mounts/mount_stats.json
	var st: RaceStamina = RaceStamina.new(&"mount_horse")
	_assert(is_equal_approx(st.sprint_seconds, 4.6), "mount_horse sprint_seconds == 4.6 (got %.3f)" % st.sprint_seconds)
	_assert(is_equal_approx(st.refill_seconds, 16.0), "mount_horse refill_seconds == 16.0 (got %.3f)" % st.refill_seconds)
	_assert(is_equal_approx(float(st.sprint_speed), 23.4), "mount_horse sprint_speed == 23.4 (got %s)" % str(st.sprint_speed))
	_assert(is_equal_approx(st.get_sprint_bonus_mps(20.2, 7.2, 1.0), 3.2), "mount_horse sprint bonus = 23.4 - 20.2 = 3.2")

	var st_pony_stats: RaceStamina = RaceStamina.new(&"mount_pony")
	_assert(is_equal_approx(st_pony_stats.sprint_seconds, 3.6) and is_equal_approx(st_pony_stats.refill_seconds, 12.0) and is_equal_approx(float(st_pony_stats.sprint_speed), 23.8), "mount_pony stamina loaded from mount_stats.json")

	# Reserved unused keys were removed from sprint_stamina.json
	var raw_cfg: Dictionary = RaceStamina.load_config(&"")
	for rk: String in ["run_speed", "acceleration", "jump_height", "agility", "weight"]:
		_assert(not raw_cfg.has(rk), "removed unused key '%s' is not in sprint_stamina.json" % rk)

	# Missing file falls back cleanly to built-in defaults (for unknown mount) and mount_stats.json (for known mount)
	var st_missing: RaceStamina = RaceStamina.new(&"", "res://data/racing/__missing_stamina__.json")
	_assert(is_equal_approx(st_missing.sprint_seconds, 4.0) and is_equal_approx(st_missing.refill_seconds, 14.0), "missing config falls back to built-in defaults")

	# Per-mount override from a temporary JSON file overrides mount_stats.json
	var tmp_path: String = "user://_test_sprint_stamina_ovr_%d.json" % OS.get_process_id()
	var ovr_json: Dictionary = {
		"defaults": {
			"sprint_seconds": 4.0,
			"refill_seconds": 14.0,
			"sprint_speed": null,
		},
		"mounts": {
			"mount_lion": {
				"sprint_seconds": 5.5,
				"sprint_speed": 26.0,
			},
			"mount_pony": {
				"sprint_speed": 15.0,
			}
		}
	}
	var wf: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	_assert(wf != null, "opened temporary override JSON for writing")
	if wf != null:
		wf.store_string(JSON.stringify(ovr_json))
		wf.close()

		var st_lion: RaceStamina = RaceStamina.new(&"mount_lion", tmp_path)
		var st_pony: RaceStamina = RaceStamina.new(&"mount_pony", tmp_path)
		var st_horse: RaceStamina = RaceStamina.new(&"mount_horse", tmp_path)
		_assert(is_equal_approx(st_lion.sprint_seconds, 5.5), "per-mount override sprint_seconds=5.5 applied to mount_lion (got %.3f)" % st_lion.sprint_seconds)
		_assert(is_equal_approx(float(st_lion.sprint_speed), 26.0), "per-mount override sprint_speed=26.0 applied to mount_lion")
		_assert(is_equal_approx(st_lion.get_sprint_bonus_mps(19.8, 8.2, 1.0), 6.2), "sprint_speed override bonus = sprint_speed - top_speed (26 - 19.8 = 6.2)")
		_assert(is_equal_approx(st_lion.refill_seconds, 15.0), "unoverridden key refill_seconds keeps mount_stats.json value (15.0) on mount_lion")
		_assert(is_equal_approx(st_pony.get_sprint_bonus_mps(18.4, 5.6, 1.0), 0.0), "sprint_speed below top_speed clamps bonus to 0.0")
		_assert(is_equal_approx(st_horse.sprint_seconds, 4.6) and is_equal_approx(float(st_horse.sprint_speed), 23.4), "mount without race override keeps mount_stats.json values")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))


func _test_stamina_timings_and_drafting() -> void:
	var dt: float = 1.0 / 60.0
	var st: RaceStamina = RaceStamina.new(&"mount_unicorn")

	# 1. Exact 4.0 s drain at 60 Hz
	var active_frames: int = 0
	for i: int in range(240):
		var sprinting_now: bool = st.step(dt, true)
		if i == 119:
			_assert(absf(st.fill - 0.5) < 0.005 and sprinting_now and not st.locked, "halfway through 4 s drain fill ~= 0.50 (got %.4f)" % st.fill)
		if sprinting_now:
			active_frames += 1
	_assert(is_equal_approx(st.fill, 0.0), "empty after 4.0 s of sprinting (got %.5f)" % st.fill)
	_assert(st.locked, "locked out when emptied")
	_assert(active_frames == 239, "sprinted through 4.0 s drain until empty (frames=%d)" % active_frames)

	# 2. Cannot sprint while locked; holding wants_sprint still refills
	var locked_try: bool = st.step(dt, true)
	_assert(not locked_try and st.locked and st.fill > 0.0, "holding sprint while locked does not sprint and refills")

	# 3. Lockout releases at exactly 25% (3.5 s of 14.0 s refill)
	st.reset()
	st.step(4.0, true) # empty & lock
	_assert(st.locked and is_equal_approx(st.fill, 0.0), "single-step 4.0 s empties and locks")
	st.step(3.4, true) # 3.4 / 14.0 = 0.242857 < 0.25
	_assert(st.locked and st.fill < 0.25, "still locked below 25%% (fill=%.4f)" % st.fill)
	st.step(0.1, true) # total 3.5 / 14.0 = 0.25 -> unlocks
	_assert(not st.locked and absf(st.fill - 0.25) < 0.001, "unlocks at 25%% (fill=%.4f, locked=%s)" % [st.fill, str(st.locked)])
	var resumed: bool = st.step(dt, true)
	_assert(resumed and st.sprinting, "can sprint again immediately after unlocking at 25%")

	# 4. Exact 14.0 s empty-to-full refill without drafting
	st.reset()
	st.step(4.0, true)
	for _i: int in range(840):
		st.step(dt, false)
	_assert(is_equal_approx(st.fill, 1.0) and not st.locked, "full after 14.0 s refill without draft (got %.5f)" % st.fill)

	# Verify slightly before 14.0 s it is not full yet
	st.reset()
	st.step(4.0, true)
	st.step(7.0, false)
	_assert(absf(st.fill - 0.5) < 0.001, "half full at 7.0 s without draft (got %.5f)" % st.fill)

	# 5. Exact 1.8x faster refill while drafting
	st.reset()
	st.step(4.0, true)
	st.drafting = true
	st.step(7.0, false) # 7.0 * 1.8 / 14.0 = 0.90
	_assert(absf(st.fill - 0.90) < 0.001, "drafting refill is 1.8x faster: 7.0 s -> 0.90 (got %.5f)" % st.fill)
	st.step(0.8, false) # 7.8 * 1.8 / 14.0 = 1.0028 -> clamped to 1.0
	_assert(is_equal_approx(st.fill, 1.0), "drafting reaches full by 7.8 s (got %.5f)" % st.fill)

	# 6. Static is_drafting boundary checks
	_assert(not RaceStamina.is_drafting(100.0, [100.0], 12.0), "is_drafting false when ahead == 0.0")
	_assert(not RaceStamina.is_drafting(100.0, [95.0], 12.0), "is_drafting false when other is behind")
	_assert(RaceStamina.is_drafting(100.0, [100.01], 12.0), "is_drafting true when other is 0.01 m ahead")
	_assert(RaceStamina.is_drafting(100.0, [112.0], 12.0), "is_drafting true at exact 12.0 m boundary")
	_assert(not RaceStamina.is_drafting(100.0, [112.01], 12.0), "is_drafting false just beyond 12.0 m")
	_assert(RaceStamina.is_drafting(100.0, [80.0, 125.0, 108.5], 12.0), "is_drafting true when any rival is within (0, 12]")


func _test_rival_judgement() -> void:
	var st: RaceStamina = RaceStamina.new(&"mount_unicorn")

	# Locked meter never sprints even on final stretch
	st.fill = 0.20
	st.locked = true
	_assert(not RaceStamina.decide_rival_sprint(st, false, 5.0, 5.0, 50.0), "locked rival never sprints")
	st.locked = false

	# Full meter with nobody around -> does not sit on full meter forever
	st.fill = 0.98
	_assert(RaceStamina.decide_rival_sprint(st, false, INF, INF, 400.0), "full meter triggers sprint even uncontested")

	# Uncontested hysteresis: mid-range stays off if off, stays on if on
	st.fill = 0.75
	_assert(not RaceStamina.decide_rival_sprint(st, false, INF, INF, 400.0), "uncontested 0.75 stays off when not sprinting")
	_assert(RaceStamina.decide_rival_sprint(st, true, INF, INF, 400.0), "uncontested 0.75 stays on when already sprinting")

	# Contested (close ahead or behind): engages when well filled, keeps small reserve
	st.fill = 0.65
	_assert(RaceStamina.decide_rival_sprint(st, false, 10.0, INF, 400.0), "contested ahead engages at 0.65")
	_assert(RaceStamina.decide_rival_sprint(st, false, INF, 8.0, 400.0), "contested behind engages at 0.65")
	st.fill = 0.35
	_assert(RaceStamina.decide_rival_sprint(st, true, 10.0, INF, 400.0), "contested continues sprinting at 0.35")
	_assert(not RaceStamina.decide_rival_sprint(st, false, 10.0, INF, 400.0), "contested does not re-engage at 0.35 (hysteresis)")
	st.fill = 0.27
	_assert(not RaceStamina.decide_rival_sprint(st, true, 10.0, INF, 400.0), "contested stops at 0.27 to keep small reserve above lockout")

	# Final stretch uses whatever is left down to empty
	st.fill = 0.35
	_assert(RaceStamina.decide_rival_sprint(st, false, INF, INF, 80.0), "final stretch engages at 0.35")
	st.fill = 0.05
	_assert(RaceStamina.decide_rival_sprint(st, true, INF, INF, 80.0), "final stretch keeps burning down to 0.05")

	# Multi-frame anti-flicker check over 20 s of simulated racing
	st.reset()
	var prev_sprint: bool = false
	var transitions: int = 0
	var dt: float = 1.0 / 60.0
	for _f: int in range(1200):
		var want: bool = RaceStamina.decide_rival_sprint(st, prev_sprint, 10.0, INF, 400.0)
		var active: bool = st.step(dt, want)
		if active != prev_sprint:
			transitions += 1
		prev_sprint = active
	_assert(transitions >= 2 and transitions <= 12, "rival sprint transitions cleanly without flickering (transitions=%d in 20s)" % transitions)


func _make_test_controller() -> Dictionary:
	var body: CharacterBody3D = CharacterBody3D.new()
	root.add_child(body)
	var prof: MountHandlingProfile = MountHandlingProfile.new()
	prof.mount_id = &"mount_horse"
	prof.top_speed_mps = 20.2
	prof.accel_mps2 = 16.5
	prof.offroad_speed_mult = 0.85
	prof.signature_burst_bonus_mps = 7.2
	prof.signature_cooldown_sec = 4.5
	var ctrl: GroundLocomotionController = GroundLocomotionController.new()
	body.add_child(ctrl)
	ctrl.setup_controller(body, prof)
	return {"body": body, "profile": prof, "ctrl": ctrl}


func _test_ground_controller_without_stamina() -> void:
	var ctx: Dictionary = _make_test_controller()
	var body: CharacterBody3D = ctx["body"] as CharacterBody3D
	var prof: MountHandlingProfile = ctx["profile"] as MountHandlingProfile
	var ctrl: GroundLocomotionController = ctx["ctrl"] as GroundLocomotionController
	var dt: float = 1.0 / 60.0

	var burst_count: Array[int] = [0]
	ctrl.signature_burst_triggered.connect(func(_mid: StringName) -> void: burst_count[0] += 1)

	# With race_stamina == null, holding signature_held does nothing extra
	for _i: int in range(90):
		ctrl.physics_step(dt, {
			"move": Vector2(0.0, -1.0),
			"signature_held": true,
			"signature_just_pressed": false,
		})
	var spd_hold: float = ctrl.get_forward_speed_mps()
	var tele_hold: Dictionary = ctrl.get_telemetry()
	_assert(spd_hold <= prof.top_speed_mps + 0.05, "null race_stamina: holding shift does not exceed top_speed (got %.2f)" % spd_hold)
	_assert(not bool(tele_hold["is_signature_active"]), "null race_stamina: is_signature_active stays false on hold")
	_assert(burst_count[0] == 0, "null race_stamina: signature_burst_triggered not emitted on hold")

	# Pressing signature_just_pressed still triggers the legacy 1.25 s burst
	ctrl.physics_step(dt, {
		"move": Vector2(0.0, -1.0),
		"signature_held": false,
		"signature_just_pressed": true,
	})
	var tele_burst: Dictionary = ctrl.get_telemetry()
	_assert(burst_count[0] == 1, "null race_stamina: just_pressed emits signature_burst_triggered once")
	_assert(bool(tele_burst["is_signature_active"]), "null race_stamina: just_pressed activates legacy burst")
	_assert(ctrl.get_forward_speed_mps() > prof.top_speed_mps, "null race_stamina: legacy burst boosts speed above top_speed (got %.2f)" % ctrl.get_forward_speed_mps())

	body.queue_free()


func _test_ground_controller_with_stamina() -> void:
	var ctx: Dictionary = _make_test_controller()
	var body: CharacterBody3D = ctx["body"] as CharacterBody3D
	var prof: MountHandlingProfile = ctx["profile"] as MountHandlingProfile
	var ctrl: GroundLocomotionController = ctx["ctrl"] as GroundLocomotionController
	var st: RaceStamina = RaceStamina.new(&"mount_horse")
	ctrl.race_stamina = st
	var dt: float = 1.0 / 60.0

	var burst_count: Array[int] = [0]
	ctrl.signature_burst_triggered.connect(func(_mid: StringName) -> void: burst_count[0] += 1)

	# 1. signature_just_pressed alone is ignored when race_stamina is set
	ctrl.physics_step(dt, {
		"move": Vector2(0.0, -1.0),
		"signature_just_pressed": true,
		"signature_held": false,
	})
	_assert(burst_count[0] == 0 and is_equal_approx(st.fill, 1.0), "race_stamina set: signature_just_pressed is ignored")

	# 2. Held without forward throttle or while braking does not drain (and refills)
	st.fill = 0.5
	for _i: int in range(30):
		ctrl.physics_step(dt, {"move": Vector2.ZERO, "signature_held": true})
	_assert(st.fill > 0.5 and burst_count[0] == 0, "race_stamina: holding shift with no throttle refills instead of draining")
	var fill_after_idle: float = st.fill
	for _i: int in range(30):
		ctrl.physics_step(dt, {"move": Vector2(0.0, -1.0), "brake_held": true, "signature_held": true})
	_assert(st.fill > fill_after_idle and burst_count[0] == 0, "race_stamina: holding shift while braking refills instead of draining")

	# 3. Sprint accelerates smoothly (no snap) above top speed, emits once, keeps _boost_timer <= 0.05
	st.reset()
	ctrl.reset_state()
	_assert(ctrl.race_stamina == st, "reset_state() keeps race_stamina assigned")

	# Accelerate to cruise speed first (without sprint)
	for _i: int in range(120):
		ctrl.physics_step(dt, {"move": Vector2(0.0, -1.0), "signature_held": false})
	var cruise_spd: float = ctrl.get_forward_speed_mps()
	_assert(absf(cruise_spd - prof.top_speed_mps) < 0.25, "cruises at top_speed before sprint (got %.2f)" % cruise_spd)

	# First frame of sprint: no snap, emits once, is_race_sprinting true, is_signature_active false, _boost_timer stays 0
	ctrl.physics_step(dt, {"move": Vector2(0.0, -1.0), "signature_held": true})
	var spd_frame1: float = ctrl.get_forward_speed_mps()
	var tele_sprint: Dictionary = ctrl.get_telemetry()
	_assert(spd_frame1 - cruise_spd < 1.0, "sprint does not snap speed up on frame 1 (delta=%.2f)" % (spd_frame1 - cruise_spd))
	_assert(burst_count[0] == 1, "sprint emits signature_burst_triggered once on start")
	_assert(bool(tele_sprint["is_race_sprinting"]), "is_race_sprinting true while sprinting")
	_assert(not bool(tele_sprint["is_signature_active"]), "is_signature_active stays false during race sprint")
	_assert(String(tele_sprint["gait_label"]) == "SPRINT", "HUD gait_label reads 'SPRINT' while sprinting (got '%s')" % String(tele_sprint["gait_label"]))
	_assert(is_equal_approx(float(ctrl.get("_boost_timer")), 0.0), "sprint does not write _boost_timer (got %.3f)" % float(ctrl.get("_boost_timer")))

	# Hold for 45 more frames (0.75 s): reaches exact mount_stats sprint speed (23.4 m/s), still only 1 signal
	for _i: int in range(45):
		ctrl.physics_step(dt, {"move": Vector2(0.0, -1.0), "signature_held": true})
	var sprint_spd: float = ctrl.get_forward_speed_mps()
	var expected_sprint_bonus: float = st.get_sprint_bonus_mps(prof.top_speed_mps, prof.signature_burst_bonus_mps, prof.tune_accel_surge)
	_assert(burst_count[0] == 1, "holding sprint does not re-emit signature_burst_triggered (count=%d)" % burst_count[0])
	_assert(absf(sprint_spd - float(st.sprint_speed)) < 0.15, "sprint reaches exact mount_stats sprint_mps (got %.2f, want %.2f)" % [sprint_spd, float(st.sprint_speed)])
	_assert(st.fill < 0.85, "stamina drained during sprint (fill=%.3f)" % st.fill)

	# 4. Off-road penalty still applies while sprinting (because _boost_timer <= 0.05)
	ctrl.set_surface_type(false, false)
	for _i: int in range(60):
		ctrl.physics_step(dt, {"move": Vector2(0.0, -1.0), "signature_held": true})
	var offroad_sprint_spd: float = ctrl.get_forward_speed_mps()
	var expected_offroad_cap: float = prof.top_speed_mps * prof.offroad_speed_mult + expected_sprint_bonus
	_assert(offroad_sprint_spd < prof.top_speed_mps + expected_sprint_bonus - 1.0, "off-road penalty applies during sprint (got %.2f, cap %.2f)" % [offroad_sprint_spd, expected_offroad_cap])
	ctrl.set_surface_type(true, false)

	# 5. External boost (ramp/arch/drift) is NOT lowered by sprinting
	st.reset()
	ctrl.apply_external_boost(9.8, 1.5)
	ctrl.physics_step(dt, {"move": Vector2(0.0, -1.0), "signature_held": true})
	_assert(float(ctrl.get("_boost_bonus_mps")) >= 9.79, "sprinting does not lower active external boost bonus (got %.2f)" % float(ctrl.get("_boost_bonus_mps")))
	_assert(float(ctrl.get("_boost_timer")) >= 1.40, "sprinting does not lower active external boost timer (got %.2f)" % float(ctrl.get("_boost_timer")))

	# 6. Tapping Shift before an arch boost does NOT raise the arch boost for its duration
	st.reset()
	st.drafting = true
	ctrl.reset_state()
	_assert(is_equal_approx(float(ctrl.get("_sprint_bonus_mps")), 0.0) and not st.sprinting and not st.drafting, "reset_state() zeroes _sprint_bonus_mps and clears sprinting/drafting")
	ctrl.physics_step(dt, {"move": Vector2(0.0, -1.0), "signature_held": true})
	_assert(is_equal_approx(float(ctrl.get("_sprint_bonus_mps")), expected_sprint_bonus) and is_equal_approx(float(ctrl.get("_boost_bonus_mps")), 0.0), "Shift tap sets _sprint_bonus_mps without touching _boost_bonus_mps")
	ctrl.apply_external_boost(4.0, 1.2)
	_assert(is_equal_approx(float(ctrl.get("_boost_bonus_mps")), 4.0), "Shift tap before arch boost does not raise _boost_bonus_mps (got %.2f)" % float(ctrl.get("_boost_bonus_mps")))
	for _i: int in range(36):
		ctrl.physics_step(dt, {"move": Vector2(0.0, -1.0), "signature_held": false})
	_assert(is_equal_approx(float(ctrl.get("_sprint_bonus_mps")), 0.0), "sprint bonus decays to 0 after releasing Shift (got %.2f)" % float(ctrl.get("_sprint_bonus_mps")))
	_assert(is_equal_approx(float(ctrl.get("_boost_bonus_mps")), 4.0), "arch boost stays at 4.0 and was not upgraded by prior Shift tap (got %.2f)" % float(ctrl.get("_boost_bonus_mps")))

	body.queue_free()


func _test_stamina_bar_ui() -> void:
	var bar: RaceStaminaBar = RaceStaminaBar.new()
	root.add_child(bar)

	# Must not catch the mouse anywhere in its subtree
	var queue: Array[Node] = [bar]
	while not queue.is_empty():
		var n: Node = queue.pop_back()
		if n is Control:
			_assert((n as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "RaceStaminaBar node '%s' ignores mouse" % n.name)
		for ch: Node in n.get_children():
			queue.append(ch)

	var title_lbl: Label = bar.find_child("SprintLabel", true, false) as Label
	var draft_lbl: Label = bar.find_child("DraftHintLabel", true, false) as Label
	var tick: ColorRect = bar.find_child("UnlockThresholdTick", true, false) as ColorRect
	_assert(title_lbl != null and title_lbl.text == "SPRINT  [Shift]", "stamina bar labelled 'SPRINT  [Shift]'")
	_assert(tick != null and is_equal_approx(tick.anchor_left, 0.25), "unlock tick mark positioned at 0.25")

	bar.set_state(0.8, false, false, false)
	var col_ready: Color = bar.get_fill_color()
	_assert(draft_lbl != null and not draft_lbl.visible, "draft hint hidden when not drafting")

	bar.set_state(0.6, false, true, false)
	var col_sprint: Color = bar.get_fill_color()
	_assert(col_sprint != col_ready, "sprinting colour differs from ready colour")

	bar.set_state(0.15, true, false, true)
	var col_locked: Color = bar.get_fill_color()
	_assert(col_locked != col_ready and col_locked != col_sprint, "locked colour differs from ready and sprinting colours")
	_assert(draft_lbl != null and draft_lbl.visible, "draft hint visible when drafting")

	bar.queue_free()
