extends SceneTree

# Headless validator for melee hits: attacks run to their hit, hits stop for a moment, and one blow gives one report.
# It plays with real button input in the Proving Grounds.
# Usage (the fixed frame rate matters, because the gates count frames):
#   godot --headless --fixed-fps 60 --script res://tools/headless_hit_feedback_verify.gd

const PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"
const PRIMARY: StringName = &"action_primary_attack"
const SECONDARY: StringName = &"action_secondary_aim_heavy"

var _failures: int = 0
var _checks: int = 0
var _pg: RoyalProvingGrounds = null
var _cc: PrincessCombatController = null
var _dummy: TrainingDummyTarget3D = null
var _hits: PackedStringArray = PackedStringArray()
var _impacts: int = 0
var _body_reports: int = 0
var _hit_frames: int = 0
var _swings: int = 0
var _prev_clip: StringName = &""
var _prev_time: float = 0.0


func _initialize() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("[headless_hit_feedback_verify] FAIL: %s" % msg)


func _run() -> void:
	await process_frame
	_pg = (ResourceLoader.load(PROVING_GROUNDS_SCENE) as PackedScene).instantiate() as RoyalProvingGrounds
	get_root().add_child(_pg)
	for _i: int in range(8):
		await physics_frame
		await process_frame
	_cc = _pg.combat_controller
	for cand: TrainingDummyTarget3D in _pg.dummy_targets:
		if not (cand is DynamicPatrolDummy3D):
			_dummy = cand
			break
	_assert(_cc != null and _dummy != null, "The Proving Grounds provide a combat controller and a standing dummy")
	if _cc == null or _dummy == null:
		quit(1)
		return
	_cc.combat_hit_scored.connect(func(_pos: Vector3, head: String, _sub: String, _crit: bool) -> void: _hits.append(head))
	_cc.melee_impact_landed.connect(func(_c: Vector3, _d: Vector3, _t: int, _h: bool, _n: int) -> void: _impacts += 1)
	_dummy.dummy_struck.connect(func(_d: TrainingDummyTarget3D, _s: float) -> void: _body_reports += 1)
	_pg.camera_rig.bind_explorer(_pg.explorer, true)
	_cc.equip_weapon(&"wooden_sword")

	await _gate_fast_clicks()
	await _gate_click_at_any_moment()
	await _gate_hold_during_swing()
	await _gate_dodge()
	await _gate_glow()
	await _gate_commitment()
	await _gate_freeze()
	await _gate_mounted_clicks()

	if _failures > 0:
		printerr("[headless_hit_feedback_verify] FAILED: %d of %d checks." % [_failures, _checks])
		quit(1)
		return
	print("[headless_hit_feedback_verify] PASS: %d checks." % _checks)
	quit(0)


# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------
func _reset_counters() -> void:
	_hits.clear()
	_impacts = 0
	_body_reports = 0
	_hit_frames = 0
	_swings = 0
	_prev_clip = &""
	_prev_time = 0.0


func _place_at_dummy(dist_m: float = 1.5) -> void:
	_release_all()
	var ex: OnFootExplorerController = _pg.explorer
	ex.velocity = Vector3.ZERO
	ex.global_position = _dummy.global_position + Vector3(0.0, 0.05, dist_m)
	ex.look_at(Vector3(_dummy.global_position.x, ex.global_position.y, _dummy.global_position.z), Vector3.UP)
	_pg.camera_rig._orbit_yaw_rad = ex.global_rotation.y
	await _frames(75)
	_reset_counters()


func _release_all() -> void:
	for a: StringName in [PRIMARY, SECONDARY, &"action_dodge_roll", &"action_jump_drift", &"move_forward"]:
		Input.action_release(a)


## Steps the game and counts the swings that start.
func _frames(n: int) -> void:
	for _i: int in range(n):
		await process_frame
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()
		if ac == null:
			continue
		var clip: StringName = &""
		var t: float = 0.0
		if ac.is_mounted_mode:
			clip = ac._mounted_clip
			t = ac._mounted_time_sec
		elif ac._base_state == PrincessAnimationController.BaseState.MELEE_ACTION:
			clip = ac._state_clip
			t = ac._state_time_sec
		if not clip.is_empty() and (clip != _prev_clip or t < _prev_time - 0.03):
			_swings += 1
		_prev_clip = clip
		_prev_time = t


func _click(action: StringName = PRIMARY) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)


func _read_glow() -> float:
	var p: PrincessCharacter = _cc.get_active_princess()
	var stack: Array[Node] = [p._equipped_weapon_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			for si: int in range(mi.get_surface_override_material_count()):
				var sm: ShaderMaterial = mi.get_active_material(si) as ShaderMaterial
				if sm != null and sm.get_shader_parameter("weapon_charge_glow") != null:
					return float(sm.get_shader_parameter("weapon_charge_glow"))
		stack.append_array(cur.get_children())
	return -1.0


# -----------------------------------------------------------------------------
# Gates
# -----------------------------------------------------------------------------
func _gate_fast_clicks() -> void:
	for gap: int in [6, 8, 10, 12, 20]:
		await _place_at_dummy()
		var f: int = 0
		while f < 150:
			await _click()
			await _frames(gap - 2)
			f += gap
		await _frames(70)
		print("  a click every %d frames: %d swings, %d hits" % [gap, _swings, _hits.size()])
		_assert(_swings >= 5, "A click every %d frames gives a combo (%d swings)" % [gap, _swings])
		_assert(_hits.size() == _swings, "With a click every %d frames every swing hits (%d swings, %d hits)" % [gap, _swings, _hits.size()])


func _gate_click_at_any_moment() -> void:
	for wait_f: int in range(1, 28, 2):
		await _place_at_dummy()
		await _click()
		await _frames(wait_f)
		await _click()
		await _frames(70)
		_assert(_hits.size() == 2 and _swings == 2, "A second click %d frames after the first gives one more swing and hit (%d swings, %d hits)" % [wait_f + 2, _swings, _hits.size()])


func _gate_hold_during_swing() -> void:
	await _place_at_dummy()
	await _click()
	await _frames(4)
	Input.action_press(PRIMARY)
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()
	var cut_short: bool = false
	for _i: int in range(60):
		if ac.is_melee_charging() and _hits.is_empty():
			cut_short = true
		await _frames(1)
	_assert(not cut_short, "Holding the button during a swing does not cut the swing before its hit")
	_assert(ac.is_melee_charging(), "Holding the button during a swing leads to the charge stance after it")
	Input.action_release(PRIMARY)
	await _frames(70)
	_assert(_hits.size() == 2, "The swing and the charged swing after it both hit (%d hits)" % _hits.size())
	_assert(_hits.size() == 2 and _hits[1].contains("ROYAL CRESCENT"), "The second one counts as fully charged (%s)" % ", ".join(_hits))


func _gate_dodge() -> void:
	# A stored click does not survive the start of a dodge roll.
	await _place_at_dummy()
	await _click()
	await _frames(1)
	await _click()
	Input.action_press(&"action_dodge_roll")
	await _frames(2)
	Input.action_release(&"action_dodge_roll")
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()
	_assert(ac.is_dodge_rolling(), "The dodge roll starts in the middle of a swing")
	await _frames(80)
	_assert(_hits.is_empty(), "Nothing strikes after a dodge roll has cancelled the swing (%d hits)" % _hits.size())
	# A click during the roll strikes after it.
	await _place_at_dummy()
	Input.action_press(&"action_dodge_roll")
	await _frames(2)
	Input.action_release(&"action_dodge_roll")
	await _frames(14)
	await _click()
	_assert(ac.is_dodge_rolling() and _swings == 0, "A click during the roll does not break the roll")
	await _frames(80)
	_assert(_swings == 1, "A click during the roll gives one swing after it (%d)" % _swings)


func _gate_glow() -> void:
	await _place_at_dummy()
	Input.action_press(PRIMARY)
	await _frames(54)
	_assert(_read_glow() > 1.5, "The fully charged blade glows (%.2f)" % _read_glow())
	Input.action_release(PRIMARY)
	var lowest: float = 9.0
	var guard: int = 0
	while _hits.is_empty() and guard < 40:
		await _frames(1)
		guard += 1
		lowest = minf(lowest, _read_glow())
	_assert(not _hits.is_empty() and lowest > 1.0, "The blade keeps its glow until the blow lands (lowest %.2f)" % lowest)
	await _frames(25)
	_assert(is_zero_approx(_read_glow()), "The glow is gone afterwards (%.2f)" % _read_glow())


func _gate_commitment() -> void:
	await _place_at_dummy(12.0)
	var ex: OnFootExplorerController = _pg.explorer
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()
	Input.action_press(&"move_forward")
	await _frames(30)
	var run_speed: float = Vector2(ex.velocity.x, ex.velocity.z).length()
	_assert(run_speed > 3.0, "She runs before the swing (%.1f m/s)" % run_speed)
	await _click()
	var len_sec: float = ac.get_clip_length(&"anim_sword_slash_1")
	var speed_at_hit: float = -1.0
	var frames_to_run: int = -1
	for f: int in range(50):
		await _frames(1)
		var spd: float = Vector2(ex.velocity.x, ex.velocity.z).length()
		if speed_at_hit < 0.0 and ac._melee_hit_emitted:
			speed_at_hit = spd
		if speed_at_hit >= 0.0 and frames_to_run < 0 and ac._base_state == PrincessAnimationController.BaseState.LOCOMOTION and spd > 1.0:
			frames_to_run = f
	_assert(speed_at_hit >= 0.0 and speed_at_hit < 0.4, "She stands still when the blow lands (%.2f m/s)" % speed_at_hit)
	_assert(frames_to_run >= 0 and frames_to_run < int(len_sec * 60.0), "Movement ends the recovery early (after %d of %d frames)" % [frames_to_run, int(len_sec * 60.0)])
	_release_all()


func _gate_freeze() -> void:
	var expected: Array[int] = [2, 3, 4]
	for tier: int in range(3):
		await _place_at_dummy()
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()
		if tier == 0:
			await _click()
		else:
			Input.action_press(PRIMARY)
			await _frames(24 if tier == 1 else 54)
			Input.action_release(PRIMARY)
		var guard: int = 0
		while _hits.is_empty() and guard < 60:
			await _frames(1)
			guard += 1
		var t_hit: float = ac._state_time_sec
		var held: int = 0
		while held < 12:
			await _frames(1)
			if not is_equal_approx(ac._state_time_sec, t_hit):
				break
			held += 1
		_assert(absi(held - expected[tier]) <= 1, "A tier %d hit holds the swing for about %d frames (%d)" % [tier, expected[tier], held])
		await _frames(50)
		_assert(_impacts == 1 and _hits.size() == 1, "A tier %d blow on one target is reported once (%d impacts, %d messages)" % [tier, _impacts, _hits.size()])
		_assert(_body_reports == 0, "A tier %d blow is not reported as a body contact too (%d)" % [tier, _body_reports])
		_assert(is_equal_approx(Engine.time_scale, 1.0) and _dummy.is_processing(), "Time and the dummy go on after a tier %d hit" % tier)


func _gate_mounted_clicks() -> void:
	_release_all()
	_pg.whistle_and_mount_by_id(&"mount_horse")
	await _frames(70)
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()
	_assert(_cc.is_currently_mounted() and ac != null, "She sits on the horse")
	if ac == null:
		return
	var counter: Callable = func(_c: StringName, _h: bool) -> void: _hit_frames += 1
	ac.melee_hit_frame_reached.connect(counter)
	for gap: int in [8, 12]:
		_reset_counters()
		await _frames(30)
		_reset_counters()
		var f: int = 0
		while f < 150:
			await _click()
			await _frames(gap - 2)
			f += gap
		await _frames(60)
		print("  mounted, a click every %d frames: %d swings, %d reach their hit" % [gap, _swings, _hit_frames])
		_assert(_swings >= 4 and _hit_frames == _swings, "Mounted, a click every %d frames: every swing reaches its hit (%d swings, %d hits)" % [gap, _swings, _hit_frames])
	ac.melee_hit_frame_reached.disconnect(counter)
