extends SceneTree

# Headless validator for holding a melee or bow charge through jumps, runs, sprints, and dodge rolls.
# Plays with real button input in the Proving Grounds and checks every state transition and edge case.
# Usage (fixed frame rate is required because gates count real frames):
#   godot --headless --fixed-fps 60 --script res://tools/headless_held_charge_verify.gd
#   godot --headless --fixed-fps 60 --script res://tools/headless_held_charge_verify.gd -- --only=hold,roll

const PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"
const PRIMARY: StringName = &"action_primary_attack"
const SECONDARY: StringName = &"action_secondary_aim_heavy"
const FRAME_SEC: float = 1.0 / 60.0
const TIER1_HOLD_FRAMES: int = 24
const TIER2_HOLD_FRAMES: int = 54

var _failures: int = 0
var _checks: int = 0
var _pg: RoyalProvingGrounds = null
var _ex: OnFootExplorerController = null
var _cc: PrincessCombatController = null
var _cm: ChargedMoves3D = null
var _dummy: TrainingDummyTarget3D = null

var _hud_charging: bool = false
var _hud_ratio: float = 0.0
var _hud_tier: int = 0
var _hud_secondary: bool = false
var _hud_label: String = ""
## How often the display of a charge went off. With it the chimes of its tiers start again.
var _times_gone_out: int = 0
var _is_aiming: bool = false
## How far the bow was up when the last arrow left it, from 0 to 1
var _bow_up: float = 0.0
var _blows: Array[MeleeBlow] = []
var _hits: PackedStringArray = PackedStringArray()
var _arrows: Array[BluntPracticeArrow3D] = []

# Her pose as it is drawn, in the space of her skeleton
var _posed_skel: Skeleton3D = null
var _tip: Vector3 = Vector3.ZERO
var _hips: Vector3 = Vector3.ZERO
var _foot: Vector3 = Vector3.ZERO
var _foot_r: Vector3 = Vector3.ZERO
var _head_yaw: float = 0.0


func _initialize() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("[headless_held_charge_verify] FAIL: %s" % msg)


func _run() -> void:
	await process_frame
	if not await _has_fixed_frame_rate():
		printerr("[headless_held_charge_verify] Start it with --fixed-fps 60. The gates count frames, so other results mean nothing.")
		quit(2)
		return
	var only: PackedStringArray = PackedStringArray()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7).split(",", false)

	var gates: Array[Callable] = _pick(only, [
		_gate_hold,
		_gate_jump,
		_gate_jump_release,
		_gate_roll,
		_gate_roll_release,
		_gate_late_press,
		_gate_queue,
		_gate_run,
		_gate_bow,
		_gate_ends,
		_gate_saddle,
		_gate_high_frame_rate,
		_gate_legs,
		_gate_past_targets,
		_gate_real_keys,
		_gate_landing,
		_gate_new_target,
	])
	_assert(not gates.is_empty(), "There is a gate with the name %s" % ", ".join(only))

	if not await _open_proving_grounds():
		printerr("[headless_held_charge_verify] FAILED: %d of %d checks." % [_failures, _checks])
		quit(1)
		return

	for gate: Callable in gates:
		print("[gate] %s" % String(gate.get_method()).trim_prefix("_gate_"))
		await _wait_targets_ready()
		await gate.call()

	_release_all()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	if _pg != null and is_instance_valid(_pg):
		_pg.queue_free()
		_pg = null
		await _frames(3)

	if _failures > 0:
		printerr("[headless_held_charge_verify] FAILED: %d of %d checks." % [_failures, _checks])
		quit(1)
		return
	print("[headless_held_charge_verify] PASS: %d checks." % _checks)
	quit(0)


func _pick(only: PackedStringArray, gates: Array[Callable]) -> Array[Callable]:
	return gates.filter(func(g: Callable) -> bool: return only.is_empty() or only.has(String(g.get_method()).trim_prefix("_gate_")))


func _has_fixed_frame_rate() -> bool:
	for _i: int in range(6):
		await process_frame
		if absf(get_root().get_process_delta_time() - FRAME_SEC) > 1e-5:
			return false
	return true


func _open_proving_grounds() -> bool:
	_pg = (ResourceLoader.load(PROVING_GROUNDS_SCENE) as PackedScene).instantiate() as RoyalProvingGrounds
	get_root().add_child(_pg)
	for _i: int in range(ChargedMoves3D.WARM_UP_FRAMES + 8):
		await physics_frame
		await process_frame
	_cc = _pg.combat_controller
	_ex = _pg.explorer
	_cm = _pg.charged_moves
	for cand: TrainingDummyTarget3D in _pg.dummy_targets:
		if cand.name == &"CourtyardSparringDummy_01":
			_dummy = cand
			break
	_assert(_cc != null and _ex != null and _cm != null and _dummy != null, "Proving Grounds provides combat controller, explorer, charged moves, and sparring dummy")
	if _cc == null or _ex == null or _cm == null or _dummy == null:
		return false
	_cc.charge_state_changed.connect(_on_charge_state_changed)
	_cc.melee_blow_finished.connect(_on_melee_blow_finished)
	_cc.combat_hit_scored.connect(_on_hit_scored)
	_cc.arrow_released.connect(_on_arrow_released)
	_cc.bow_aim_mode_changed.connect(func(is_aiming: bool, _draw_ratio: float) -> void: _is_aiming = is_aiming)
	_pg.camera_rig.bind_explorer(_ex, true)
	_cc.equip_weapon(&"wooden_sword")
	return true


func _on_charge_state_changed(is_charging: bool, charge_ratio: float, charge_tier: int, is_secondary: bool, label: String) -> void:
	if _hud_charging and not is_charging:
		_times_gone_out += 1
	_hud_charging = is_charging
	_hud_ratio = charge_ratio
	_hud_tier = charge_tier
	_hud_secondary = is_secondary
	_hud_label = label


func _on_melee_blow_finished(blow: MeleeBlow) -> void:
	_blows.append(blow)


func _on_hit_scored(_pos: Vector3, head: String, _sub: String, _crit: bool) -> void:
	if not head.begins_with("WAVE OF LIGHT"):
		_hits.append(head)


func _on_arrow_released(arrow: BluntPracticeArrow3D) -> void:
	_arrows.append(arrow)
	_bow_up = _cc.get_active_anim_controller()._bow_blend_w


# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------
func _reset_counters() -> void:
	_blows.clear()
	_hits.clear()
	_arrows.clear()


func _release_all() -> void:
	for a: StringName in [
		PRIMARY, SECONDARY, &"action_dodge_roll", &"action_jump_drift",
		&"move_forward", &"action_sprint_boost",
		&"action_weapon_1", &"action_weapon_2", &"action_weapon_3", &"action_weapon_4",
	]:
		Input.action_release(a)


func _frames(n: int) -> void:
	for _i: int in range(n):
		await process_frame


## An event as the keyboard sends it, with Shift and Alt as they are held at that moment.
func _send_key(key: Key, is_down: bool) -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = is_down
	_send_with_modifiers(ev)


func _send_mouse(button: MouseButton, is_down: bool) -> void:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = is_down
	ev.position = Vector2(get_root().size) * 0.5
	ev.global_position = ev.position
	_send_with_modifiers(ev)


func _send_with_modifiers(ev: InputEventWithModifiers) -> void:
	var key: InputEventKey = ev as InputEventKey
	ev.shift_pressed = key.pressed if key != null and key.keycode == KEY_SHIFT else Input.is_key_pressed(KEY_SHIFT)
	ev.alt_pressed = key.pressed if key != null and key.keycode == KEY_ALT else Input.is_key_pressed(KEY_ALT)
	Input.parse_input_event(ev)


func _wait_targets_ready() -> void:
	_release_all()
	_cc.input_blocked = false
	Engine.physics_ticks_per_second = 60
	if _cc != null and _cc.is_currently_mounted() and _pg.active_racer != null:
		_pg.active_racer.request_dismount(true)
		await _frames(25)
	if _ex != null and _dummy != null:
		var away: Vector3 = _dummy.global_position + Vector3(0.0, 0.0, 4.2)
		away.y = RoyalProvingGrounds.sample_terrain_height(away.x, away.z) + 0.05
		_ex.velocity = Vector3.ZERO
		_ex.global_position = away
		_ex._lunge_timer = 0.0
		_ex._roll_timer = 0.0
		_ex._roll_cooldown = 0.0
	for _f: int in range(900):
		var all_ready: bool = true
		for k: TargetKnockout3D in _cm._knockouts.values():
			if not k.is_ready():
				all_ready = false
				break
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()
		var settled: bool = ac != null and not ac.is_dodge_rolling() and ac.can_start_melee_attack() and _ex.is_on_floor()
		if all_ready and settled and is_equal_approx(Engine.time_scale, 1.0) and not _cm.get_slow_motion().is_on() and not _cm.get_cut_in().is_on() and not _cc.is_hit_frozen():
			return
		await _frames(1)
	_assert(false, "Targets ready and time_scale 1.0 within 15 s (time_scale=%.3f)" % Engine.time_scale)


func _place_at_dummy(dist_m: float = 1.8) -> void:
	await _wait_targets_ready()
	_ex.velocity = Vector3.ZERO
	var p: Vector3 = _dummy.global_position + Vector3(0.0, 0.0, dist_m)
	p.y = RoyalProvingGrounds.sample_terrain_height(p.x, p.z) + 0.05
	_ex.global_position = p
	_ex.look_at(Vector3(_dummy.global_position.x, _ex.global_position.y, _dummy.global_position.z), Vector3.UP)
	_pg.camera_rig._orbit_yaw_rad = _ex.global_rotation.y
	await _frames(10)
	_reset_counters()


func _place_open_spot() -> void:
	await _wait_targets_ready()
	var open_spot: Vector3 = Vector3(0.0, RoyalProvingGrounds.sample_terrain_height(0.0, -24.0) + 0.05, -24.0)
	_ex.velocity = Vector3.ZERO
	_ex.global_position = open_spot
	_ex.look_at(open_spot + Vector3(0.0, 0.0, -10.0), Vector3.UP)
	_pg.camera_rig._orbit_yaw_rad = _ex.global_rotation.y
	await _frames(10)
	_reset_counters()


func _read_glow() -> float:
	var p: PrincessCharacter = _cc.get_active_princess()
	if p == null or p._equipped_weapon_node == null:
		return -1.0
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


func _all_melee_buttons() -> Array:
	return [
		["sword LMB", &"wooden_sword", PRIMARY, 1.8],
		["sword RMB", &"wooden_sword", SECONDARY, 1.8],
		["lance LMB", &"wooden_lance", PRIMARY, 3.0],
		["lance RMB", &"wooden_lance", SECONDARY, 2.3],
	]


## Reads the pose after all modifiers. At any other moment the skeleton holds the pose without them.
func _watch_pose() -> void:
	var skel: Skeleton3D = _cc.get_active_anim_controller().get_skeleton()
	if skel != _posed_skel:
		_posed_skel = skel
		skel.skeleton_updated.connect(_on_posed)


func _on_posed() -> void:
	var weapon: Node3D = _cc.get_active_princess().get_equipped_training_weapon_node()
	var tip_m: float = (MeleeFeedback3D.BLADE_SPANS[_cc.active_weapon_id] as Vector2).y if MeleeFeedback3D.BLADE_SPANS.has(_cc.active_weapon_id) else 0.0
	_tip = _posed_skel.global_transform.affine_inverse() * (weapon.global_transform * Vector3(0.0, tip_m, 0.0)) if weapon != null else Vector3.ZERO
	_hips = _posed_skel.get_bone_global_pose(_posed_skel.find_bone("Hips")).origin
	_foot = _posed_skel.get_bone_global_pose(_posed_skel.find_bone("LeftFoot")).origin
	_foot_r = _posed_skel.get_bone_global_pose(_posed_skel.find_bone("RightFoot")).origin
	var head: int = _posed_skel.find_bone("Head")
	var turn: Basis = _posed_skel.get_bone_global_pose(head).basis.orthonormalized() * _posed_skel.get_bone_global_rest(head).basis.orthonormalized().inverse()
	var looks: Vector3 = turn * Vector3.FORWARD
	_head_yaw = atan2(-looks.x, -looks.z)


## How far her left foot swings forward and back in a run, and how high the point of the weapon is above her hips.
func _measure_run(frames: int) -> Dictionary:
	var back: float = -INF
	var front: float = INF
	var low: float = INF
	var high: float = -INF
	for _f: int in range(frames):
		await _frames(1)
		back = maxf(back, _foot.z)
		front = minf(front, _foot.z)
		low = minf(low, _tip.y - _hips.y)
		high = maxf(high, _tip.y - _hips.y)
	return {"stride": back - front, "low": low, "high": high}


## How far the faster one of her feet moves in the next frame, seen from her hips
func _step_of_feet() -> float:
	var left: Vector3 = _foot - _hips
	var right: Vector3 = _foot_r - _hips
	await _frames(1)
	return maxf((_foot - _hips).distance_to(left), (_foot_r - _hips).distance_to(right))


# -----------------------------------------------------------------------------
# Gates
# -----------------------------------------------------------------------------

## a. Sword and lance, both buttons, 240 frames on the spot: still tier 2 by HUD signal, glow > 1.5, no swing.
##    Release at a dummy gives one full blow.
func _gate_hold() -> void:
	for row: Array in _all_melee_buttons():
		var label: String = String(row[0])
		var weapon: StringName = row[1] as StringName
		var btn: StringName = row[2] as StringName
		var dist_m: float = float(row[3])
		_cc.equip_weapon(weapon)
		await _place_at_dummy(dist_m)
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()

		Input.action_press(btn)
		var swung_while_held: bool = false
		for _f: int in range(240):
			await _frames(1)
			if not ac.get_active_melee_clip().is_empty() or not _blows.is_empty():
				swung_while_held = true
		var glow_at_240: float = _read_glow()
		var hud_ok: bool = _hud_charging and _hud_tier == 2
		_assert(hud_ok, "hold %s: after 240 f HUD is charging tier 2 (charging=%s, tier=%d)" % [label, str(_hud_charging), _hud_tier])
		_assert(glow_at_240 > 1.5, "hold %s: after 240 f glow > 1.5 (measured %.2f)" % [label, glow_at_240])
		_assert(not swung_while_held, "hold %s: no swing during 240 f hold (blows=%d, clip=%s)" % [label, _blows.size(), String(ac.get_active_melee_clip())])

		Input.action_release(btn)
		var guard: int = 0
		while _blows.is_empty() and guard < 80:
			await _frames(1)
			guard += 1
		await _frames(10)
		var tier_out: int = _blows[0].charge_tier if not _blows.is_empty() else -1
		_assert(_blows.size() == 1 and tier_out == 2 and not _hits.is_empty(), "hold %s: release gives one full blow at dummy (blows=%d, tier=%d, hits=%d)" % [label, _blows.size(), tier_out, _hits.size()])


## b. Charge 54 frames, jump, hold until 20 frames after landing: every frame HUD tier 2, glow > 1.5,
##    _active_charge_tier_announced never falls. Release gives a full blow. All four buttons.
func _gate_jump() -> void:
	for row: Array in _all_melee_buttons():
		var label: String = String(row[0])
		var weapon: StringName = row[1] as StringName
		var btn: StringName = row[2] as StringName
		var dist_m: float = float(row[3])
		_cc.equip_weapon(weapon)
		await _place_at_dummy(dist_m)

		Input.action_press(btn)
		await _frames(TIER2_HOLD_FRAMES)

		Input.action_press(&"action_jump_drift")
		var left_floor: bool = false
		var landed: bool = false
		var after_land: int = 0
		var min_hud_tier: int = 9
		var hud_always_on: bool = true
		var min_glow: float = 9.0
		var min_announced: int = 9
		var f: int = 0
		while after_land < 20 and f < 160:
			await _frames(1)
			f += 1
			if f == 2:
				Input.action_release(&"action_jump_drift")
			if not _ex.is_on_floor():
				left_floor = true
			elif left_floor:
				landed = true
			if landed:
				after_land += 1
			hud_always_on = hud_always_on and _hud_charging
			min_hud_tier = mini(min_hud_tier, _hud_tier)
			min_glow = minf(min_glow, _read_glow())
			min_announced = mini(min_announced, _cc._active_charge_tier_announced)

		_assert(left_floor and landed, "jump %s: jumped and landed (left_floor=%s, landed=%s, frames=%d)" % [label, str(left_floor), str(landed), f])
		_assert(hud_always_on and min_hud_tier == 2, "jump %s: HUD stays tier 2 every frame (always_on=%s, min_tier=%d)" % [label, str(hud_always_on), min_hud_tier])
		_assert(min_glow > 1.5, "jump %s: glow stays > 1.5 every frame (min=%.2f)" % [label, min_glow])
		_assert(min_announced >= 2, "jump %s: _active_charge_tier_announced never falls (min=%d)" % [label, min_announced])

		Input.action_release(btn)
		var guard: int = 0
		while _blows.is_empty() and guard < 80:
			await _frames(1)
			guard += 1
		var tier_out: int = _blows[0].charge_tier if not _blows.is_empty() else -1
		_assert(_blows.size() == 1 and tier_out == 2, "jump %s: release after landing gives a full blow (blows=%d, tier=%d)" % [label, _blows.size(), tier_out])


## c. Let go 12 frames into the jump: a swing with last_melee_charge_tier 2 runs within 2 frames and she is still in the air.
##    Also with a charge of 24 frames (tier 1).
func _gate_jump_release() -> void:
	_cc.equip_weapon(&"wooden_sword")
	for pair: Array in [[TIER2_HOLD_FRAMES, 2], [TIER1_HOLD_FRAMES, 1]]:
		var hold_f: int = int(pair[0])
		var want_tier: int = int(pair[1])
		await _place_open_spot()
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()

		Input.action_press(PRIMARY)
		await _frames(hold_f)
		Input.action_press(&"action_jump_drift")
		await _frames(2)
		Input.action_release(&"action_jump_drift")
		await _frames(10)
		var in_air_at_release: bool = not _ex.is_on_floor()
		Input.action_release(PRIMARY)

		var swing_frame: int = -1
		var tier_at_swing: int = -1
		var in_air_at_swing: bool = false
		for i: int in range(1, 5):
			await _frames(1)
			if swing_frame < 0 and not ac.get_active_melee_clip().is_empty():
				swing_frame = i
				tier_at_swing = ac.last_melee_charge_tier
				in_air_at_swing = not _ex.is_on_floor()
		_assert(in_air_at_release and swing_frame >= 1 and swing_frame <= 2 and tier_at_swing == want_tier and in_air_at_swing,
			"jump_release tier %d: swing starts within 2 f in air (air_rel=%s, swing_f=%d, tier=%d, air_swing=%s)" % [
				want_tier, str(in_air_at_release), swing_frame, tier_at_swing, str(in_air_at_swing),
			])
		await _frames(50)


## d. Charge 54 frames, roll, hold until 20 frames after the roll: every frame HUD tier 2, glow > 1.5,
##    _active_charge_tier_announced never falls. At most 12 frames after roll ac.is_melee_charging() is true. Release gives full blow.
func _gate_roll() -> void:
	for row: Array in _all_melee_buttons():
		var label: String = String(row[0])
		var weapon: StringName = row[1] as StringName
		var btn: StringName = row[2] as StringName
		_cc.equip_weapon(weapon)
		await _place_open_spot()
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()

		Input.action_press(btn)
		await _frames(TIER2_HOLD_FRAMES)

		Input.action_press(&"action_dodge_roll")
		var saw_roll: bool = false
		var roll_ended: bool = false
		var after_roll: int = 0
		var recharge_frame: int = -1
		var min_hud_tier: int = 9
		var hud_always_on: bool = true
		var min_glow: float = 9.0
		var min_announced: int = 9
		var f: int = 0
		while after_roll < 20 and f < 160:
			await _frames(1)
			f += 1
			if f == 2:
				Input.action_release(&"action_dodge_roll")
			if ac.is_dodge_rolling():
				saw_roll = true
			elif saw_roll:
				roll_ended = true
			if roll_ended:
				after_roll += 1
				if recharge_frame < 0 and ac.is_melee_charging():
					recharge_frame = after_roll
			hud_always_on = hud_always_on and _hud_charging
			min_hud_tier = mini(min_hud_tier, _hud_tier)
			min_glow = minf(min_glow, _read_glow())
			min_announced = mini(min_announced, _cc._active_charge_tier_announced)

		_assert(saw_roll and roll_ended, "roll %s: rolled and finished (saw=%s, ended=%s)" % [label, str(saw_roll), str(roll_ended)])
		_assert(hud_always_on and min_hud_tier == 2, "roll %s: HUD stays tier 2 every frame (always_on=%s, min_tier=%d)" % [label, str(hud_always_on), min_hud_tier])
		_assert(min_glow > 1.5, "roll %s: glow stays > 1.5 every frame (min=%.2f)" % [label, min_glow])
		_assert(min_announced >= 2, "roll %s: _active_charge_tier_announced never falls (min=%d)" % [label, min_announced])
		_assert(recharge_frame >= 1 and recharge_frame <= 12, "roll %s: ac.is_melee_charging() returns within 12 f after roll (frame=%d)" % [label, recharge_frame])

		Input.action_release(btn)
		var guard: int = 0
		while _blows.is_empty() and guard < 80:
			await _frames(1)
			guard += 1
		var tier_out: int = _blows[0].charge_tier if not _blows.is_empty() else -1
		_assert(_blows.size() == 1 and tier_out == 2, "roll %s: release after roll gives a full blow (blows=%d, tier=%d)" % [label, _blows.size(), tier_out])


## e. Let go 10 frames into the roll: no swing in the roll, glow and HUD signal stay, within 3 frames after the roll
##    the right clip runs with its tier. At a dummy in front of her after the roll it hits once.
func _gate_roll_release() -> void:
	var cases: Array = [
		["sword LMB t1", &"wooden_sword", PRIMARY, TIER1_HOLD_FRAMES, 1, &"anim_sword_slash_3", 5.5],
		["sword LMB t2", &"wooden_sword", PRIMARY, TIER2_HOLD_FRAMES, 2, LanceAttackPose.WHIRL_CLIP, 5.5],
		["sword RMB t2", &"wooden_sword", SECONDARY, TIER2_HOLD_FRAMES, 2, &"anim_sword_heavy_lunge", 5.5],
		["lance LMB t2", &"wooden_lance", PRIMARY, TIER2_HOLD_FRAMES, 2, LanceAttackPose.HEAVY_CLIP, 5.5],
		["lance RMB t1", &"wooden_lance", SECONDARY, TIER1_HOLD_FRAMES, 1, LanceAttackPose.SWEEP_CLIP, 5.5],
		["lance RMB t2", &"wooden_lance", SECONDARY, TIER2_HOLD_FRAMES, 2, LanceAttackPose.WHEEL_CLIP, 5.5],
	]
	for row: Array in cases:
		var label: String = String(row[0])
		var weapon: StringName = row[1] as StringName
		var btn: StringName = row[2] as StringName
		var hold_f: int = int(row[3])
		var want_tier: int = int(row[4])
		var want_clip: StringName = row[5] as StringName
		var start_dist_m: float = float(row[6])
		_cc.equip_weapon(weapon)
		await _place_at_dummy(start_dist_m)
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()

		Input.action_press(btn)
		await _frames(hold_f)
		Input.action_press(&"action_dodge_roll")
		await _frames(2)
		Input.action_release(&"action_dodge_roll")
		await _frames(8)
		var rolling_at_release: bool = ac.is_dodge_rolling()
		Input.action_release(btn)

		var swung_in_roll: bool = false
		var hud_stayed: bool = true
		var min_glow_in_roll: float = 9.0
		var roll_guard: int = 0
		while ac.is_dodge_rolling() and roll_guard < 80:
			await _frames(1)
			roll_guard += 1
			if not ac.is_dodge_rolling():
				break
			if not ac.get_active_melee_clip().is_empty() or not _blows.is_empty():
				swung_in_roll = true
			hud_stayed = hud_stayed and _hud_charging and _hud_tier == want_tier
			min_glow_in_roll = minf(min_glow_in_roll, _read_glow())

		var start_frame: int = -1
		var got_clip: StringName = &""
		var got_tier: int = -1
		if not ac.get_active_melee_clip().is_empty():
			start_frame = 0
			got_clip = ac.get_active_melee_clip()
			got_tier = ac.last_melee_charge_tier
		for i: int in range(1, 6):
			if start_frame >= 0:
				break
			await _frames(1)
			if not ac.get_active_melee_clip().is_empty():
				start_frame = i
				got_clip = ac.get_active_melee_clip()
				got_tier = ac.last_melee_charge_tier

		var wait_hit: int = 0
		while _blows.is_empty() and wait_hit < 80:
			await _frames(1)
			wait_hit += 1
		await _frames(10)

		var dummy_hits: int = 0
		for b: MeleeBlow in _blows:
			if b.targets.has(_dummy):
				dummy_hits += 1
		var dist_after_m: float = Vector2(_ex.global_position.x - _dummy.global_position.x, _ex.global_position.z - _dummy.global_position.z).length()
		var glow_min_req: float = 1.5 if want_tier >= 2 else 0.4
		_assert(rolling_at_release and not swung_in_roll, "roll_release %s: released in roll and no swing during roll (rolling=%s, swung=%s)" % [label, str(rolling_at_release), str(swung_in_roll)])
		_assert(hud_stayed and min_glow_in_roll > glow_min_req, "roll_release %s: HUD and glow stay during roll (hud=%s, min_glow=%.2f)" % [label, str(hud_stayed), min_glow_in_roll])
		_assert(start_frame >= 0 and start_frame <= 3 and got_clip == want_clip and got_tier == want_tier,
			"roll_release %s: right clip and tier within 3 f after roll (frame=%d, clip=%s want=%s, tier=%d want=%d)" % [
				label, start_frame, String(got_clip), String(want_clip), got_tier, want_tier,
			])
		_assert(_blows.size() == 1 and dummy_hits == 1, "roll_release %s: hits dummy in front once (blows=%d, dummy_hits=%d, dist=%.2f m, hits=%s)" % [label, _blows.size(), dummy_hits, dist_after_m, ", ".join(_hits)])


## f. Button goes down 10 frames into a roll, and into a jump: tier 1 and tier 2 come after the same hold time
##    as on the spot (one frame tolerance).
func _gate_late_press() -> void:
	_cc.equip_weapon(&"wooden_sword")
	var spot_times: Vector2i = await _measure_tier_frames(&"")
	var roll_times: Vector2i = await _measure_tier_frames(&"action_dodge_roll")
	var jump_times: Vector2i = await _measure_tier_frames(&"action_jump_drift")
	print("  late_press frames (t1, t2): spot=%s, roll=%s, jump=%s" % [str(spot_times), str(roll_times), str(jump_times)])
	_assert(spot_times.x > 0 and spot_times.y > spot_times.x, "late_press spot: reached tier 1 (%d f) and tier 2 (%d f)" % [spot_times.x, spot_times.y])
	_assert(absi(roll_times.x - spot_times.x) <= 1 and absi(roll_times.y - spot_times.y) <= 1,
		"late_press roll: tier 1/2 within 1 f of spot (roll=%s, spot=%s)" % [str(roll_times), str(spot_times)])
	_assert(absi(jump_times.x - spot_times.x) <= 1 and absi(jump_times.y - spot_times.y) <= 1,
		"late_press jump: tier 1/2 within 1 f of spot (jump=%s, spot=%s)" % [str(jump_times), str(spot_times)])


func _measure_tier_frames(move: StringName) -> Vector2i:
	await _place_open_spot()
	if not move.is_empty():
		Input.action_press(move)
		await _frames(2)
		Input.action_release(move)
		await _frames(8)
	Input.action_press(PRIMARY)
	var t1: int = -1
	var t2: int = -1
	for f: int in range(1, 90):
		await _frames(1)
		if t1 < 0 and _hud_charging and _hud_tier >= 1:
			t1 = f
		if t2 < 0 and _hud_charging and _hud_tier >= 2:
			t2 = f
			break
	Input.action_release(PRIMARY)
	await _frames(50)
	return Vector2i(t1, t2)


## g. After e: a quick click in the same roll changes nothing, and a second long press in the same roll
##    becomes a new charge after the blow.
func _gate_queue() -> void:
	_cc.equip_weapon(&"wooden_sword")
	# Part 1: quick click in the same roll does not replace the waiting tier 2 blow.
	await _place_open_spot()
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()
	Input.action_press(PRIMARY)
	await _frames(TIER2_HOLD_FRAMES)
	Input.action_press(&"action_dodge_roll")
	await _frames(2)
	Input.action_release(&"action_dodge_roll")
	await _frames(8)
	Input.action_release(PRIMARY)
	await _frames(3)
	# Quick click while still rolling.
	var still_rolling_click: bool = ac.is_dodge_rolling()
	Input.action_press(PRIMARY)
	await _frames(2)
	Input.action_release(PRIMARY)
	while ac.is_dodge_rolling():
		await _frames(1)
	var clip_after: StringName = &""
	var tier_after: int = -1
	for _i: int in range(6):
		if not ac.get_active_melee_clip().is_empty():
			clip_after = ac.get_active_melee_clip()
			tier_after = ac.last_melee_charge_tier
			break
		await _frames(1)
	await _frames(70)
	_assert(still_rolling_click and clip_after == LanceAttackPose.WHIRL_CLIP and tier_after == 2 and _blows.size() == 1,
		"queue quick click: waiting tier 2 blow unchanged (rolling=%s, clip=%s, tier=%d, blows=%d)" % [
			str(still_rolling_click), String(clip_after), tier_after, _blows.size(),
		])

	# Part 2: a second long press in the same roll becomes a new charge after the blow.
	await _place_open_spot()
	Input.action_press(PRIMARY)
	await _frames(TIER2_HOLD_FRAMES)
	Input.action_press(&"action_dodge_roll")
	await _frames(2)
	Input.action_release(&"action_dodge_roll")
	await _frames(8)
	Input.action_release(PRIMARY)
	await _frames(3)
	var still_rolling_hold: bool = ac.is_dodge_rolling()
	Input.action_press(PRIMARY)
	var saw_first_blow: bool = false
	var entered_new_charge: bool = false
	for _i: int in range(150):
		await _frames(1)
		if _blows.size() >= 1:
			saw_first_blow = true
		if saw_first_blow and ac.is_melee_charging() and _hud_charging and _hud_tier >= 1:
			entered_new_charge = true
			break
	Input.action_release(PRIMARY)
	var guard: int = 0
	while _blows.size() < 2 and guard < 80:
		await _frames(1)
		guard += 1
	var second_tier: int = _blows[1].charge_tier if _blows.size() >= 2 else -1
	_assert(still_rolling_hold and saw_first_blow and entered_new_charge and second_tier >= 1,
		"queue second long press: becomes new charge after first blow (rolling=%s, first_blow=%s, new_charge=%s, second_tier=%d)" % [
			str(still_rolling_hold), str(saw_first_blow), str(entered_new_charge), second_tier,
		])

	# Part 3: a quick click in a roll and then a long press in the same roll. The quick blow comes after the roll, and the
	# charge stays lit through it, also in the frame in which it hits. It isn't announced a second time.
	_release_all()
	await _place_open_spot()
	Input.action_press(&"action_dodge_roll")
	await _frames(3)
	Input.action_release(&"action_dodge_roll")
	await _frames(10)
	Input.action_press(PRIMARY)
	await _frames(2)
	Input.action_release(PRIMARY)
	await _frames(2)
	Input.action_press(PRIMARY)
	var is_lit: bool = false
	var darkest: float = INF
	_times_gone_out = 0
	for _i: int in range(70):
		await _frames(1)
		is_lit = is_lit or _hud_charging
		if is_lit:
			darkest = minf(darkest, _read_glow())
	var gone_out: int = _times_gone_out
	var quick_blows: int = _blows.size()
	var quick_tier: int = _blows[0].charge_tier if quick_blows > 0 else -1
	Input.action_release(PRIMARY)
	await _frames(70)
	_assert(quick_blows == 1 and quick_tier == 0 and is_lit and darkest > 0.3,
		"queue click before a long press: the charge stays lit through the quick blow (blows=%d, tier=%d, lit=%s, darkest=%.2f)" % [
			quick_blows, quick_tier, str(is_lit), darkest,
		])
	_assert(is_lit and gone_out == 0, "queue click before a long press: the charge is announced once (it went out %d times)" % gone_out)


## h. W for 120 frames and W + Shift for 120 frames with a full charge: at least 4.4 and 7.3 m/s, charge still on.
##    Release out of the sprint gives a full blow.
func _gate_run() -> void:
	_cc.equip_weapon(&"wooden_sword")
	await _place_open_spot()
	Input.action_press(PRIMARY)
	await _frames(TIER2_HOLD_FRAMES)

	Input.action_press(&"move_forward")
	var max_run_spd: float = 0.0
	var run_charge_ok: bool = true
	for _f: int in range(120):
		await _frames(1)
		max_run_spd = maxf(max_run_spd, Vector2(_ex.velocity.x, _ex.velocity.z).length())
		run_charge_ok = run_charge_ok and _hud_charging and _hud_tier == 2

	Input.action_press(&"action_sprint_boost")
	var max_sprint_spd: float = 0.0
	var sprint_charge_ok: bool = true
	for _f: int in range(120):
		await _frames(1)
		max_sprint_spd = maxf(max_sprint_spd, Vector2(_ex.velocity.x, _ex.velocity.z).length())
		sprint_charge_ok = sprint_charge_ok and _hud_charging and _hud_tier == 2

	Input.action_release(PRIMARY)
	var guard: int = 0
	while _blows.is_empty() and guard < 80:
		await _frames(1)
		guard += 1
	_release_all()
	var tier_out: int = _blows[0].charge_tier if not _blows.is_empty() else -1
	print("  run speeds: run=%.2f m/s, sprint=%.2f m/s, tier_out=%d" % [max_run_spd, max_sprint_spd, tier_out])
	_assert(max_run_spd >= 4.4 and run_charge_ok, "run with full charge: >= 4.4 m/s and charge stays (spd=%.2f, charge_ok=%s)" % [max_run_spd, str(run_charge_ok)])
	_assert(max_sprint_spd >= 7.3 and sprint_charge_ok, "sprint with full charge: >= 7.3 m/s and charge stays (spd=%.2f, charge_ok=%s)" % [max_sprint_spd, str(sprint_charge_ok)])
	_assert(_blows.size() == 1 and tier_out == 2, "release out of sprint gives full blow (blows=%d, tier=%d)" % [_blows.size(), tier_out])


## i. Bow: LMB 54 frames, then jump, roll, run: hold time never falls. After roll bow is drawn again.
##    Release in roll: no arrow in roll, then one arrow of tier 2. Release in jump: arrow of tier 2 at once.
func _gate_bow() -> void:
	_cc.equip_weapon(&"wooden_bow")
	await _place_open_spot()
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()

	# Hold through jump, roll, run
	Input.action_press(PRIMARY)
	await _frames(TIER2_HOLD_FRAMES)
	var prev_hold: float = _cc._bow_lmb_hold_sec
	var ever_fell: bool = false

	# Jump
	Input.action_press(&"action_jump_drift")
	for f: int in range(65):
		await _frames(1)
		if f == 2:
			Input.action_release(&"action_jump_drift")
		if _cc._bow_lmb_hold_sec < prev_hold - 1e-4:
			ever_fell = true
		prev_hold = _cc._bow_lmb_hold_sec

	# Roll
	Input.action_press(&"action_dodge_roll")
	var saw_roll: bool = false
	var redrawn_after_roll: bool = false
	for f: int in range(70):
		await _frames(1)
		if f == 2:
			Input.action_release(&"action_dodge_roll")
		if ac.is_dodge_rolling():
			saw_roll = true
		elif saw_roll and ac.is_bow_aiming_or_drawing():
			redrawn_after_roll = true
		if _cc._bow_lmb_hold_sec < prev_hold - 1e-4:
			ever_fell = true
		prev_hold = _cc._bow_lmb_hold_sec

	# Run
	Input.action_press(&"move_forward")
	for _f: int in range(40):
		await _frames(1)
		if _cc._bow_lmb_hold_sec < prev_hold - 1e-4:
			ever_fell = true
		prev_hold = _cc._bow_lmb_hold_sec
	_release_all()
	await _frames(20)
	_assert(not ever_fell and prev_hold > 2.5, "bow hold through jump/roll/run: hold_sec never falls (fell=%s, final=%.2f s)" % [str(ever_fell), prev_hold])
	_assert(saw_roll and redrawn_after_roll, "bow after roll: bow is drawn again (saw_roll=%s, redrawn=%s)" % [str(saw_roll), str(redrawn_after_roll)])

	# Release in roll: no arrow in roll, then one arrow of tier 2 after roll.
	await _place_open_spot()
	Input.action_press(PRIMARY)
	await _frames(TIER2_HOLD_FRAMES)
	Input.action_press(&"action_dodge_roll")
	await _frames(2)
	Input.action_release(&"action_dodge_roll")
	await _frames(8)
	Input.action_release(PRIMARY)
	var arrow_in_roll: bool = false
	var guard: int = 0
	while ac.is_dodge_rolling() and guard < 80:
		await _frames(1)
		guard += 1
		if ac.is_dodge_rolling() and not _arrows.is_empty():
			arrow_in_roll = true
	var post_guard: int = 0
	while _arrows.is_empty() and post_guard < 40:
		await _frames(1)
		post_guard += 1
	var roll_arrow_tier: int = _arrows[0].charge_tier if not _arrows.is_empty() else -1
	_assert(not arrow_in_roll and _arrows.size() == 1 and roll_arrow_tier == 2,
		"bow release in roll: no arrow in roll, then 1 tier 2 arrow after (in_roll=%s, count=%d, tier=%d, post_f=%d)" % [
			str(arrow_in_roll), _arrows.size(), roll_arrow_tier, post_guard,
		])

	# Release in jump: arrow of tier 2 at once.
	await _place_open_spot()
	Input.action_press(PRIMARY)
	await _frames(TIER2_HOLD_FRAMES)
	Input.action_press(&"action_jump_drift")
	await _frames(2)
	Input.action_release(&"action_jump_drift")
	await _frames(8)
	var air_before: bool = not _ex.is_on_floor()
	Input.action_release(PRIMARY)
	var jump_arrow_f: int = -1
	for i: int in range(1, 6):
		await _frames(1)
		if jump_arrow_f < 0 and not _arrows.is_empty():
			jump_arrow_f = i
	var jump_arrow_tier: int = _arrows[0].charge_tier if not _arrows.is_empty() else -1
	_assert(air_before and jump_arrow_f >= 1 and jump_arrow_f <= 2 and jump_arrow_tier == 2,
		"bow release in jump: tier 2 arrow at once (in_air=%s, frame=%d, tier=%d)" % [str(air_before), jump_arrow_f, jump_arrow_tier])

	# Full charge let go 10 frames into a roll, then a short click (2 frames) in the same roll:
	# one tier 2 arrow after the roll, HUD tier 2 and glow > 1.5 in every frame until it leaves.
	await _place_open_spot()
	Input.action_press(PRIMARY)
	await _frames(TIER2_HOLD_FRAMES)
	Input.action_press(&"action_dodge_roll")
	await _frames(2)
	Input.action_release(&"action_dodge_roll")
	await _frames(8)
	var rolling_at_rel_click: bool = ac.is_dodge_rolling()
	Input.action_release(PRIMARY)
	var click_arrow_in_roll: bool = false
	var click_hud_always_t2: bool = true
	var click_min_hud_tier: int = 9
	var click_min_glow: float = 9.0
	var click_still_rolling: bool = false
	var click_wait_f: int = 0
	for step_f: int in range(1, 121):
		if step_f == 4:
			click_still_rolling = ac.is_dodge_rolling()
			Input.action_press(PRIMARY)
		elif step_f == 6:
			Input.action_release(PRIMARY)
		await _frames(1)
		if not _arrows.is_empty():
			click_arrow_in_roll = ac.is_dodge_rolling()
			click_wait_f = step_f
			break
		click_hud_always_t2 = click_hud_always_t2 and _hud_charging and _hud_tier == 2
		click_min_hud_tier = mini(click_min_hud_tier, _hud_tier if _hud_charging else 0)
		click_min_glow = minf(click_min_glow, _read_glow())
	Input.action_release(PRIMARY)
	await _frames(30)
	var click_arrow_tier: int = _arrows[0].charge_tier if not _arrows.is_empty() else -1
	_assert(rolling_at_rel_click and click_still_rolling and not click_arrow_in_roll and _arrows.size() == 1 and click_arrow_tier == 2,
		"bow roll release + short click: 1 tier 2 arrow after roll (rel_roll=%s, click_roll=%s, in_roll=%s, count=%d, tier=%d, wait_f=%d)" % [
			str(rolling_at_rel_click), str(click_still_rolling), str(click_arrow_in_roll), _arrows.size(), click_arrow_tier, click_wait_f,
		])
	_assert(click_hud_always_t2 and click_min_glow > 1.5,
		"bow roll release + short click: HUD tier 2 and glow > 1.5 until arrow leaves (hud_t2=%s, min_tier=%d, min_glow=%.2f)" % [
			str(click_hud_always_t2), click_min_hud_tier, click_min_glow,
		])

	# Full charge let go 10 frames into a roll, then LMB held again in the same roll for 90 frames:
	# first one tier 2 arrow, then after letting go a second tier 2 arrow, and no third.
	await _place_open_spot()
	Input.action_press(PRIMARY)
	await _frames(TIER2_HOLD_FRAMES)
	Input.action_press(&"action_dodge_roll")
	await _frames(2)
	Input.action_release(&"action_dodge_roll")
	await _frames(8)
	var rolling_at_rel_hold: bool = ac.is_dodge_rolling()
	Input.action_release(PRIMARY)
	await _frames(3)
	var hold_still_rolling: bool = ac.is_dodge_rolling()
	Input.action_press(PRIMARY)
	await _frames(90)
	var count_before_second_rel: int = _arrows.size()
	Input.action_release(PRIMARY)
	await _frames(60)
	var first_t: int = _arrows[0].charge_tier if _arrows.size() >= 1 else -1
	var second_t: int = _arrows[1].charge_tier if _arrows.size() >= 2 else -1
	_assert(rolling_at_rel_hold and hold_still_rolling and count_before_second_rel == 1 and _arrows.size() == 2 and first_t == 2 and second_t == 2,
		"bow roll release + 90f LMB hold: two tier 2 arrows and no third (rel_roll=%s, hold_roll=%s, before_rel=%d, total=%d, t1=%d, t2=%d)" % [
			str(rolling_at_rel_hold), str(hold_still_rolling), count_before_second_rel, _arrows.size(), first_t, second_t,
		])

	# Charged with LMB, aimed with RMB, and LMB let go right after a roll: the bow comes up before the arrow leaves. When
	# RMB is let go as well, she no longer aims.
	await _place_open_spot()
	Input.action_press(PRIMARY)
	await _frames(10)
	Input.action_press(SECONDARY)
	await _frames(TIER2_HOLD_FRAMES)
	Input.action_press(&"action_dodge_roll")
	await _frames(2)
	Input.action_release(&"action_dodge_roll")
	var both_rolled: bool = ac.is_dodge_rolling()
	while ac.is_dodge_rolling():
		await _frames(1)
	Input.action_release(PRIMARY)
	await _frames(20)
	var both_tier: int = _arrows[0].charge_tier if not _arrows.is_empty() else -1
	_assert(both_rolled and _arrows.size() == 1 and both_tier == 2 and _bow_up > 0.75,
		"bow with both buttons: after a roll the bow comes up before the arrow leaves (rolled=%s, count=%d, tier=%d, up=%.2f)" % [
			str(both_rolled), _arrows.size(), both_tier, _bow_up,
		])
	Input.action_release(SECONDARY)
	await _frames(40)
	_assert(not _is_aiming and _arrows.size() == 1, "bow with both buttons: she stops aiming when both are let go (aims=%s, arrows=%d)" % [str(_is_aiming), _arrows.size()])

	# The same on the spot, where the bow is up and the arrow leaves at once.
	await _place_open_spot()
	Input.action_press(PRIMARY)
	await _frames(20)
	Input.action_press(SECONDARY)
	await _frames(TIER2_HOLD_FRAMES)
	Input.action_release(PRIMARY)
	await _frames(20)
	var aims_on: bool = _is_aiming and _arrows.size() == 1
	Input.action_release(SECONDARY)
	await _frames(40)
	_assert(aims_on and not _is_aiming and _arrows.size() == 1, "bow with both buttons on the spot: she aims until both are let go (before=%s, after=%s, arrows=%d)" % [str(aims_on), str(_is_aiming), _arrows.size()])

	# A quick click soon after a roll: the bow comes up first.
	for wait_f: int in [2, 5, 8, 10]:
		await _place_open_spot()
		Input.action_press(&"action_dodge_roll")
		await _frames(2)
		Input.action_release(&"action_dodge_roll")
		var has_rolled: bool = ac.is_dodge_rolling()
		while ac.is_dodge_rolling():
			await _frames(1)
		await _frames(wait_f)
		Input.action_press(PRIMARY)
		await _frames(1)
		Input.action_release(PRIMARY)
		await _frames(24)
		_assert(has_rolled and _arrows.size() == 1 and _bow_up > 0.75, "bow, a click %d frames after a roll: the bow comes up before the arrow leaves (rolled=%s, count=%d, up=%.2f)" % [wait_f, str(has_rolled), _arrows.size(), _bow_up])

	# Full charge let go in a roll, then weapon key 1 pressed in the same roll: no arrow in next 60 frames.
	await _place_open_spot()
	Input.action_press(PRIMARY)
	await _frames(TIER2_HOLD_FRAMES)
	Input.action_press(&"action_dodge_roll")
	await _frames(2)
	Input.action_release(&"action_dodge_roll")
	await _frames(8)
	var rolling_at_rel_swap: bool = ac.is_dodge_rolling()
	Input.action_release(PRIMARY)
	await _frames(3)
	var swap_still_rolling: bool = ac.is_dodge_rolling()
	Input.action_press(&"action_weapon_1")
	await _frames(2)
	Input.action_release(&"action_weapon_1")
	await _frames(60)
	_assert(rolling_at_rel_swap and swap_still_rolling and _cc.active_weapon_id == &"wooden_sword" and _arrows.is_empty(),
		"bow roll release + weapon key 1: no arrow in next 60 f (rel_roll=%s, swap_roll=%s, weapon=%s, arrows=%d)" % [
			str(rolling_at_rel_swap), str(swap_still_rolling), String(_cc.active_weapon_id), _arrows.size(),
		])

	_cc.equip_weapon(&"wooden_sword")


## j. A weapon key, input_blocked, and mounting with a full charge: charge off, glow 0, nothing strikes on release.
func _gate_ends() -> void:
	for label: String in ["weapon key", "input_blocked", "mounting"]:
		_cc.equip_weapon(&"wooden_sword")
		await _place_open_spot()
		Input.action_press(PRIMARY)
		await _frames(TIER2_HOLD_FRAMES)
		if label == "weapon key":
			Input.action_press(&"action_weapon_2")
			await _frames(2)
			Input.action_release(&"action_weapon_2")
		elif label == "input_blocked":
			_cc.input_blocked = true
			await _frames(2)
		else:
			_pg.whistle_and_mount_by_id(&"mount_horse")
			await _frames(10)
		var hud_off: bool = not _hud_charging
		var glow_zero: float = _read_glow()
		Input.action_release(PRIMARY)
		await _frames(30)
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()
		var clip_now: StringName = ac.get_active_melee_clip() if ac != null else &""
		_assert(hud_off and glow_zero < 0.01 and _blows.is_empty() and clip_now.is_empty(),
			"ends %s: charge off, glow 0, nothing strikes (hud_off=%s, glow=%.2f, blows=%d, clip=%s)" % [
				label, str(hud_off), glow_zero, _blows.size(), String(clip_now),
			])
		_cc.input_blocked = false
		if _cc.is_currently_mounted() and _pg.active_racer != null:
			_pg.active_racer.request_dismount(true)
			await _frames(25)
			_pg.recall_all_unmounted_steeds()

	# In a roll the bow isn't raised, and a menu must end the aiming all the same.
	_cc.equip_weapon(&"wooden_bow")
	await _place_open_spot()
	Input.action_press(PRIMARY)
	await _frames(TIER2_HOLD_FRAMES)
	Input.action_press(&"action_dodge_roll")
	await _frames(2)
	Input.action_release(&"action_dodge_roll")
	await _frames(8)
	var aimed: bool = _is_aiming and _cc.get_active_anim_controller().is_dodge_rolling()
	_cc.input_blocked = true
	await _frames(2)
	_assert(aimed and not _is_aiming and not _hud_charging, "ends input_blocked in a roll with the bow: charge and aiming off (aimed=%s, aims=%s, hud=%s)" % [str(aimed), str(_is_aiming), str(_hud_charging)])
	Input.action_release(PRIMARY)
	await _frames(40)
	_cc.input_blocked = false
	await _frames(30)
	_assert(_arrows.is_empty(), "ends input_blocked in a roll with the bow: no arrow leaves (%d)" % _arrows.size())


## k. On mount_horse and on a flying mount: sword LMB 240 frames with jump in the middle -> charge stays, no swing,
##    release gives swing of tier 2. Lance RMB: couched lance stays at tier 2.
func _gate_saddle() -> void:
	for mount_id: StringName in [&"mount_horse", &"mount_pegasus"]:
		await _place_open_spot()
		_cc.equip_weapon(&"wooden_sword")
		_pg.whistle_and_mount_by_id(mount_id)
		var m_guard: int = 0
		while not _cc.is_currently_mounted() and m_guard < 40:
			await _frames(1)
			m_guard += 1
		await _frames(20)
		_reset_counters()
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()

		Input.action_press(PRIMARY)
		var swung_while_held: bool = false
		for f: int in range(240):
			if f == 60:
				Input.action_press(&"move_forward")
			elif f == 100:
				Input.action_press(&"action_jump_drift")
			elif f == 104:
				Input.action_release(&"action_jump_drift")
			await _frames(1)
			if not ac.get_active_melee_clip().is_empty() or not _blows.is_empty():
				swung_while_held = true
		var hud_ok: bool = _hud_charging and _hud_tier == 2
		var glow_ok: float = _read_glow()
		# Out of a trot the key of the jump is the take-off of a mount with wings.
		var is_flying: bool = bool(_pg.active_racer.get_telemetry().get("is_flying", false))
		var speed_mps: float = _cc.get_carrier_speed_mps()
		Input.action_release(PRIMARY)
		var guard: int = 0
		while _blows.is_empty() and guard < 80:
			await _frames(1)
			guard += 1
		Input.action_release(&"move_forward")
		var tier_out: int = _blows[0].charge_tier if not _blows.is_empty() else -1
		_assert(is_flying == (mount_id == &"mount_pegasus") and speed_mps > 5.0, "saddle %s sword: she rides or flies with the charge (flying=%s, %.1f m/s)" % [String(mount_id), str(is_flying), speed_mps])
		_assert(hud_ok and glow_ok > 1.5 and not swung_while_held and tier_out == 2,
			"saddle %s sword: charge stays through gallop and jump or flight, no swing, release tier 2 (hud=%s, glow=%.2f, swung=%s, tier=%d)" % [
				String(mount_id), str(hud_ok), glow_ok, str(swung_while_held), tier_out,
			])
		print("  saddle %s: flying=%s, %.1f m/s, glow=%.2f, tier_out=%d" % [String(mount_id), str(is_flying), speed_mps, glow_ok, tier_out])

		# Lance RMB couched lance stays at tier 2
		await _frames(30)
		_cc.equip_weapon(&"wooden_lance")
		await _frames(5)
		Input.action_press(SECONDARY)
		await _frames(240)
		var couched_ok: bool = ac.is_couched_lance_active() and _hud_charging and _hud_tier == 2
		Input.action_release(SECONDARY)
		await _frames(10)
		_assert(couched_ok, "saddle %s lance RMB: couched lance stays at tier 2 (couched=%s, hud=%s, tier=%d)" % [
			String(mount_id), str(ac.is_couched_lance_active()), str(_hud_charging), _hud_tier,
		])

		_pg.active_racer.request_dismount(true)
		await _frames(25)
		_pg.recall_all_unmounted_steeds()


## l. High frame rate (15 physics ticks): let go of a full charge right after the key of a jump and of a roll:
##    the blow comes with tier 2, in the air and after the roll.
func _gate_high_frame_rate() -> void:
	_cc.equip_weapon(&"wooden_sword")
	for move: StringName in [&"action_jump_drift", &"action_dodge_roll"]:
		await _place_open_spot()
		Engine.physics_ticks_per_second = 15
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()
		Input.action_press(PRIMARY)
		await _frames(TIER2_HOLD_FRAMES)
		await physics_frame
		await _frames(1)
		Input.action_press(move)
		await _frames(1)
		Input.action_release(PRIMARY)

		var saw_move: bool = false
		var swung_in_roll: bool = false
		var swing_tier: int = -1
		var swing_in_air: bool = false
		var swing_after_roll: bool = false
		for f: int in range(1, 90):
			if f == 6:
				Input.action_release(move)
			await _frames(1)
			if move == &"action_dodge_roll":
				if ac.is_dodge_rolling():
					saw_move = true
					if not ac.get_active_melee_clip().is_empty():
						swung_in_roll = true
				elif saw_move and swing_tier < 0 and not ac.get_active_melee_clip().is_empty():
					swing_tier = ac.last_melee_charge_tier
					swing_after_roll = true
			else:
				if not _ex.is_on_floor():
					saw_move = true
				if swing_tier < 0 and not ac.get_active_melee_clip().is_empty():
					swing_tier = ac.last_melee_charge_tier
					swing_in_air = not _ex.is_on_floor()

		Engine.physics_ticks_per_second = 60
		Input.action_release(move)
		await _frames(30)
		if move == &"action_jump_drift":
			_assert(saw_move and swing_tier == 2 and swing_in_air,
				"high_frame_rate jump: tier 2 blow runs in air (saw_air=%s, tier=%d, in_air=%s)" % [str(saw_move), swing_tier, str(swing_in_air)])
		else:
			_assert(saw_move and not swung_in_roll and swing_tier == 2 and swing_after_roll,
				"high_frame_rate roll: tier 2 blow runs after roll (saw_roll=%s, swung_in_roll=%s, tier=%d, after_roll=%s)" % [
					str(saw_move), str(swung_in_roll), swing_tier, str(swing_after_roll),
				])


## m. With a charge her legs run, sprint and jump as without one, and the weapon stays as high as on the spot.
func _gate_legs() -> void:
	_watch_pose()
	_cc.equip_weapon(&"wooden_sword")
	await _place_open_spot()
	Input.action_press(&"move_forward")
	await _frames(30)
	var free: Dictionary = await _measure_run(50)
	_release_all()
	for row: Array in _all_melee_buttons():
		var label: String = String(row[0])
		_cc.equip_weapon(row[1] as StringName)
		await _place_open_spot()
		Input.action_press(row[2] as StringName)
		await _frames(TIER2_HOLD_FRAMES)
		var still: Dictionary = await _measure_run(20)
		Input.action_press(&"move_forward")
		await _frames(30)
		var run: Dictionary = await _measure_run(50)
		Input.action_release(&"move_forward")
		await _frames(25)
		Input.action_press(&"action_jump_drift")
		await _frames(2)
		Input.action_release(&"action_jump_drift")
		var jump: Dictionary = await _measure_run(50)
		_release_all()
		await _frames(50)
		print("  legs %s: stride run=%.2f m (without a charge %.2f m), still=%.2f m, tip above hips still=%.2f, run=%.2f to %.2f, jump=%.2f to %.2f" % [
			label, run["stride"], free["stride"], still["stride"], still["low"], run["low"], run["high"], jump["low"], jump["high"],
		])
		_assert(still["stride"] < 0.03, "legs %s: on the spot her feet stand still (%.2f m)" % [label, still["stride"]])
		_assert(run["stride"] > 0.8 * float(free["stride"]), "legs %s: she runs with a charge (foot swings %.2f m, without a charge %.2f m)" % [label, run["stride"], free["stride"]])
		for move: Dictionary in [run, jump]:
			_assert(move["low"] > float(still["low"]) - 0.45 and move["high"] < float(still["low"]) + 0.45,
				"legs %s: the weapon stays raised (point %.2f to %.2f m above her hips, %.2f m on the spot)" % [label, move["low"], move["high"], still["low"]])


## n. When she sprints past targets with a raised weapon, it turns to the next one softly, never in a single frame.
func _gate_past_targets() -> void:
	_watch_pose()
	# Behind her on the left and on the right, so the weapon swings all the way from one side to the other.
	var sides: Array[Node3D] = []
	for dummy_name: StringName in [&"TrainingDummy_00", &"TrainingDummy_04"]:
		for cand: TrainingDummyTarget3D in _pg.dummy_targets:
			if cand.name == dummy_name:
				sides.append(cand)
	_assert(sides.size() == 2, "past_targets: there is a dummy on each side (%d)" % sides.size())
	if sides.size() < 2:
		return
	for row: Array in _all_melee_buttons():
		var label: String = String(row[0])
		_cc.equip_weapon(row[1] as StringName)
		await _place_open_spot()
		_cc._locked_target = sides[0]
		Input.action_press(row[2] as StringName)
		await _frames(TIER2_HOLD_FRAMES)
		Input.action_press(&"move_forward")
		Input.action_press(&"action_sprint_boost")
		await _frames(20)
		var farthest_m: float = 0.0
		var widest_m: float = 0.0
		for side: Node3D in [sides[1], sides[0], sides[1]]:
			_cc._locked_target = side
			var from: Vector3 = _tip - _hips
			var tip: Vector3 = from
			for _f: int in range(30):
				await _frames(1)
				farthest_m = maxf(farthest_m, (_tip - _hips).distance_to(tip))
				tip = _tip - _hips
				widest_m = maxf(widest_m, tip.distance_to(from))
		_cc._locked_target = null
		_release_all()
		await _frames(60)
		print("  past_targets %s: the point swings %.2f m wide, %.2f m at most in one frame" % [label, widest_m, farthest_m])
		_assert(farthest_m < 0.32, "past_targets %s: the point moves %.2f m at most in one frame" % [label, farthest_m])
		if row[1] == &"wooden_lance":
			_assert(widest_m > 1.0, "past_targets %s: the lance follows the change of target (%.2f m)" % [label, widest_m])


## o. The other gates press the actions of the game. This one sends keys and mouse buttons, so that a key with a second
##    use, for example one that frees the mouse cursor, can't take the charge away.
func _gate_real_keys() -> void:
	for row: Array in [["sword LMB", &"wooden_sword", MOUSE_BUTTON_LEFT], ["lance RMB", &"wooden_lance", MOUSE_BUTTON_RIGHT], ["bow LMB", &"wooden_bow", MOUSE_BUTTON_LEFT]]:
		var label: String = String(row[0])
		var button: MouseButton = row[2] as MouseButton
		_cc.equip_weapon(row[1] as StringName)
		await _place_open_spot()
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()
		var has_jumped: bool = false
		var has_rolled: bool = false
		var top_mps: float = 0.0
		var lost_at: int = -1
		var freed_at: int = -1
		_send_mouse(button, true)
		for f: int in range(210):
			match f:
				50:
					_send_key(KEY_W, true)
				60:
					_send_key(KEY_SHIFT, true)
				90:
					_send_key(KEY_SPACE, true)
				96:
					_send_key(KEY_SPACE, false)
				155:
					_send_key(KEY_ALT, true)
				161:
					_send_key(KEY_ALT, false)
			await _frames(1)
			has_jumped = has_jumped or not _ex.is_on_floor()
			has_rolled = has_rolled or ac.is_dodge_rolling()
			if not has_jumped and not has_rolled:
				top_mps = maxf(top_mps, Vector2(_ex.velocity.x, _ex.velocity.z).length())
			if f > 15 and lost_at < 0 and (not _hud_charging or _read_glow() < 0.05):
				lost_at = f
			if freed_at < 0 and _pg._should_release_cursor_for_ui():
				freed_at = f
		_assert(has_jumped and has_rolled and top_mps > 2.0, "real_keys %s: Space jumps, Alt rolls and W runs (%s, %s, %.1f m/s)" % [label, str(has_jumped), str(has_rolled), top_mps])
		_assert(lost_at < 0 and freed_at < 0, "real_keys %s: the charge stays and the cursor isn't freed (lost in frame %d, freed in frame %d)" % [label, lost_at, freed_at])
		_send_mouse(button, false)
		for _f: int in range(80):
			await _frames(1)
			if not _blows.is_empty() or not _arrows.is_empty():
				break
		for key: Key in [KEY_W, KEY_SHIFT]:
			_send_key(key, false)
		var tier_out: int = _blows[0].charge_tier if not _blows.is_empty() else (_arrows[0].charge_tier if not _arrows.is_empty() else -1)
		print("  real_keys %s: %.1f m/s, lost in frame %d, tier %d" % [label, top_mps, lost_at, tier_out])
		_assert(tier_out == 2, "real_keys %s: letting the button go gives the full charge (tier %d)" % [label, tier_out])


## p. She lets go at the end of a landing out of a sprint, when she is already running again: her feet go on from there
##    into the swing and don't jump back to the landing. In a sprint they move about 0.11 m in one frame, and up to 0.17 m
##    when she lets go there without a jump. A jump back to the landing would be 0.25 to 0.51 m.
func _gate_landing() -> void:
	_watch_pose()
	for row: Array in _all_melee_buttons():
		var label: String = String(row[0])
		for rest_sec: float in [0.10, 0.06, 0.03]:
			_cc.equip_weapon(row[1] as StringName)
			await _place_open_spot()
			var ac: PrincessAnimationController = _cc.get_active_anim_controller()
			Input.action_press(row[2] as StringName)
			await _frames(TIER2_HOLD_FRAMES)
			Input.action_press(&"move_forward")
			Input.action_press(&"action_sprint_boost")
			await _frames(20)
			var usual_m: float = 0.0
			for _f: int in range(30):
				usual_m = maxf(usual_m, await _step_of_feet())
			Input.action_press(&"action_jump_drift")
			await _frames(2)
			Input.action_release(&"action_jump_drift")
			var is_landing: bool = false
			for _f: int in range(120):
				await _frames(1)
				is_landing = ac._base_state == PrincessAnimationController.BaseState.JUMP_LAND and ac.get_clip_length(ac._state_clip) - ac._state_time_sec <= rest_sec
				if is_landing:
					break
			Input.action_release(row[2] as StringName)
			var then_m: float = 0.0
			for _f: int in range(4):
				then_m = maxf(then_m, await _step_of_feet())
			_release_all()
			await _frames(60)
			print("  landing %s %.2f s before its end: her feet move %.2f m at most in one frame, in the sprint %.2f m" % [label, rest_sec, then_m, usual_m])
			_assert(is_landing and then_m < usual_m * 1.75, "landing %s %.2f s before its end: her feet don't jump (%.2f m in one frame, in the sprint %.2f m)" % [label, rest_sec, then_m, usual_m])


## q. Her head turns to the target of a new charge in the same way, whatever she looked at in the charge before. At a high
##    frame rate the first frames of a charge hardly turn it yet.
func _gate_new_target() -> void:
	_watch_pose()
	_cc.equip_weapon(&"wooden_lance")
	await _place_at_dummy(3.0)
	_ex.set_physics_process(false)
	Engine.time_scale = 0.25
	Engine.physics_ticks_per_second = 15
	var ahead: float = _ex.global_rotation.y
	var ways: Array[PackedFloat32Array] = []
	# The target is on her left, then on her right, and once more on her right.
	for side: float in [-1.0, 1.0, 1.0]:
		_ex.global_rotation.y = ahead + side * 0.9
		_cc._locked_target = _dummy
		await _frames(40)
		Input.action_press(PRIMARY)
		var way: PackedFloat32Array = PackedFloat32Array()
		for _f: int in range(160):
			await _frames(1)
			if _hud_charging:
				way.append(_head_yaw)
		ways.append(way)
		_cc.input_blocked = true
		await _frames(4)
		Input.action_release(PRIMARY)
		await _frames(200)
		_cc.input_blocked = false
	_cc._locked_target = null
	_ex.set_physics_process(true)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	var count: int = mini(ways[1].size(), ways[2].size())
	var apart: float = 0.0
	for i: int in range(count):
		apart = maxf(apart, absf(angle_difference(ways[1][i], ways[2][i])))
	var sides_apart: float = absf(angle_difference(ways[0][ways[0].size() - 1], ways[1][count - 1])) if count > 0 and not ways[0].is_empty() else 0.0
	print("  new_target: her head turns %.2f rad from side to side, and %.3f rad apart to the same side" % [sides_apart, apart])
	_assert(count > 60 and sides_apart > 0.5, "new_target: her head follows the target (%d frames, %.2f rad)" % [count, sides_apart])
	_assert(apart < 0.06, "new_target: the charge before leaves no trace in the turn of her head (%.3f rad)" % apart)
