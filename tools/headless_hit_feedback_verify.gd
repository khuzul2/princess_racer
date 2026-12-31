extends SceneTree

# Headless validator for melee hits: attacks run to their hit, hits stop for a moment, and one blow gives one report.
# It plays with real button input, first in the Proving Grounds, then on an empty floor with one dummy, where every
# attack is measured: does the weapon touch the target, do the effects sit there, and does the arc follow the blade.
# Usage (the fixed frame rate matters, because the gates count frames):
#   godot --headless --fixed-fps 60 --script res://tools/headless_hit_feedback_verify.gd
#   godot --headless --fixed-fps 60 --script res://tools/headless_hit_feedback_verify.gd -- --only=freeze,lance_blows

const PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"
const EXPLORER_SCENE: String = "res://scenes/entities/player_explorer.tscn"
const PRIMARY: StringName = &"action_primary_attack"
const SECONDARY: StringName = &"action_secondary_aim_heavy"
const FRAME_SEC: float = 1.0 / 60.0

const DUMMY_RADIUS_M: float = 0.30
const COURTYARD_YAW_DEG: float = 238.0

# A roll or jump blends out of the pose before it for a third of a second and lasts for more than half a second.
const MOVE_SETTLED_FRAME: int = 22
const MOVE_COMPARED_FRAMES: int = 32

# Name, button, frames to hold it, distance at which she stands when the blow lands, whether an arc of light shows it
const SWORD_BLOWS: Array = [
	["cut", PRIMARY, 2, PrincessCombatController.SWORD_STANDOFF_M, true],
	["heavy cut", SECONDARY, 2, PrincessCombatController.SWORD_STANDOFF_M, false],
	["charged cut", PRIMARY, 24, PrincessCombatController.SWORD_STANDOFF_M, true],
	["fully charged cut", PRIMARY, 54, PrincessCombatController.SWORD_STANDOFF_M, true],
	["charged lunge", SECONDARY, 24, PrincessCombatController.SWORD_STANDOFF_M, false],
	["fully charged lunge", SECONDARY, 54, PrincessCombatController.SWORD_STANDOFF_M, false],
]
const LANCE_BLOWS: Array = [
	["thrust", PRIMARY, 2, PrincessCombatController.LANCE_STANDOFF_M, false],
	["heavy thrust", SECONDARY, 2, PrincessCombatController.LANCE_STANDOFF_M, false],
	["charged thrust", PRIMARY, 24, PrincessCombatController.LANCE_STANDOFF_M, false],
	["fully charged thrust", PRIMARY, 54, PrincessCombatController.LANCE_STANDOFF_M, false],
	["sweep", SECONDARY, 24, PrincessCombatController.LANCE_SWEEP_STANDOFF_M, true],
	["full circle", SECONDARY, 54, PrincessCombatController.LANCE_SWEEP_STANDOFF_M, true],
]


## What one blow did, measured in the frame in which it lands and until it is over.
class Blow:
	extends RefCounted
	var contact: Vector3 = Vector3.ZERO
	var grip: Vector3 = Vector3.ZERO
	var blade_dir: Vector3 = Vector3.FORWARD
	var distance_m: float = 0.0
	var arc_gap_m: float = -1.0
	var arc_gap_later_m: float = -1.0
	var shiver_m: float = 0.0
	var has_flash: bool = false
	var has_sparks: bool = false
	var is_light_drawn: bool = false
	var frozen_frames: int = 0


var _failures: int = 0
var _checks: int = 0
var _pg: RoyalProvingGrounds = null
var _ex: OnFootExplorerController = null
var _cc: PrincessCombatController = null
var _dummy: TrainingDummyTarget3D = null
var _contact: Vector3 = Vector3.ZERO
var _her_xf: Transform3D = Transform3D.IDENTITY
var _weapon_xf: Transform3D = Transform3D.IDENTITY
var _foot_ws: Vector3 = Vector3.ZERO
var _chest: Quaternion = Quaternion.IDENTITY
var _largest_turn_rad: float = 0.0
var _hits: PackedStringArray = PackedStringArray()
var _impacts: int = 0
var _targets_hit: int = 0
var _body_reports: int = 0
var _hit_frames: int = 0
var _swings: int = 0
var _prev_clip: StringName = &""
var _prev_time: float = 0.0
var _least_pace: float = INF


func _initialize() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("[headless_hit_feedback_verify] FAIL: %s" % msg)


func _run() -> void:
	await process_frame
	if not await _has_fixed_frame_rate():
		printerr("[headless_hit_feedback_verify] Start it with --fixed-fps 60. The gates count frames, so other results mean nothing.")
		quit(2)
		return
	var only: PackedStringArray = PackedStringArray()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7).split(",", false)
	var in_the_grounds: Array[Callable] = _pick(only, [
		_gate_fast_clicks, _gate_click_at_any_moment, _gate_hold_during_swing, _gate_dodge, _gate_glow,
		_gate_commitment, _gate_freeze, _gate_interrupted_freeze, _gate_mount_in_swing, _gate_mounted_clicks, _gate_mounted_freeze,
		_gate_ride_by, _gate_saddle_timing, _gate_other_side, _gate_saddle_charge, _gate_fly_by, _gate_camera_kick,
	])
	var on_the_floor: Array[Callable] = _pick(only, [
		_gate_sword_blows, _gate_lance_blows, _gate_still_blade, _gate_freeze_in_the_air, _gate_broken_off_thrust, _gate_broken_off_sweep, _gate_weapon_change, _gate_same_weapon_key, _gate_early_release,
		_gate_run_up_damage, _gate_out_of_reach, _gate_blocked_way, _gate_click_out_of_a_run, _gate_walking_knight, _gate_wall_in_the_way, _gate_full_turn, _gate_tilt,
		_gate_body_height, _gate_high_frame_rate, _gate_charge_at_high_frame_rate, _gate_arc_from_its_edge, _gate_long_frame, _gate_freed_in_freeze,
	])
	_assert(not in_the_grounds.is_empty() or not on_the_floor.is_empty(), "There is a gate with the name %s" % ", ".join(only))

	if not in_the_grounds.is_empty() and await _open_proving_grounds():
		for gate: Callable in in_the_grounds:
			await gate.call()
		_release_all()
		_pg.queue_free()
		_pg = null
		await _wait(3)
	if not on_the_floor.is_empty():
		await _open_empty_floor()
		for gate: Callable in on_the_floor:
			await gate.call()

	if _failures > 0:
		printerr("[headless_hit_feedback_verify] FAILED: %d of %d checks." % [_failures, _checks])
		quit(1)
		return
	print("[headless_hit_feedback_verify] PASS: %d checks." % _checks)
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
	for _i: int in range(8):
		await physics_frame
		await process_frame
	_cc = _pg.combat_controller
	_ex = _pg.explorer
	for cand: TrainingDummyTarget3D in _pg.dummy_targets:
		if not (cand is DynamicPatrolDummy3D):
			_dummy = cand
			break
	_assert(_cc != null and _dummy != null, "The Proving Grounds provide a combat controller and a standing dummy")
	if _cc == null or _dummy == null:
		return false
	_listen()
	_pg.camera_rig.bind_explorer(_ex, true)
	_cc.equip_weapon(&"wooden_sword")
	return true


func _open_empty_floor() -> void:
	var stage: Node3D = Node3D.new()
	get_root().add_child(stage)
	var floor_body: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(shape)
	stage.add_child(floor_body)
	_ex = (load(EXPLORER_SCENE) as PackedScene).instantiate() as OnFootExplorerController
	stage.add_child(_ex)
	_ex.global_position = Vector3(0.0, 0.05, 3.0)
	_ex.setup_princess_from_save()
	_dummy = TrainingDummyTarget3D.new()
	stage.add_child(_dummy)
	var cam: Camera3D = Camera3D.new()
	stage.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 2.0, 9.0), Vector3(0.0, 1.2, 0.0), Vector3.UP)
	cam.make_current()
	_cc = PrincessCombatController.new()
	_cc.explorer_ref = _ex
	_cc.camera_ref = cam
	_cc.projectile_parent = stage
	stage.add_child(_cc)
	_listen()
	await _wait(6)
	_cc.get_active_anim_controller().get_skeleton().skeleton_updated.connect(_read_pose)


func _listen() -> void:
	_cc.combat_hit_scored.connect(_on_hit_message)
	_cc.melee_impact_landed.connect(_on_impact)
	_dummy.dummy_struck.connect(func(_d: TrainingDummyTarget3D, _s: float) -> void: _body_reports += 1)


func _on_hit_message(_pos: Vector3, head: String, _sub: String, _crit: bool) -> void:
	# The light of a full charge tells later whom else it has reached.
	if not head.begins_with("WAVE OF LIGHT"):
		_hits.append(head)


func _on_impact(contact_ws: Vector3, _strike_dir_ws: Vector3, _charge_tier: int, _is_heavy: bool, target_count: int) -> void:
	_impacts += 1
	_targets_hit += target_count
	_contact = contact_ws


# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------
func _reset_counters() -> void:
	_hits.clear()
	_impacts = 0
	_targets_hit = 0
	_body_reports = 0
	_hit_frames = 0
	_swings = 0
	_prev_clip = &""
	_prev_time = 0.0


## In the Proving Grounds a full charge slows the time after its freeze. What is counted in frames begins after that.
func _wait_out_slow_motion() -> void:
	await _frames(2)
	var guard: int = 0
	while guard < 120 and (_cc.is_hit_frozen() or Engine.time_scale < 0.999):
		await _frames(1)
		guard += 1


## A charged blow knocks a target over there. Waits until time runs and the target stands again.
func _wait_until_it_stands(target: TrainingDummyTarget3D) -> void:
	if target.knockout == null:
		return
	var guard: int = 0
	while guard < 600 and (Engine.time_scale < 0.999 or not target.knockout.is_ready()):
		await _frames(1)
		guard += 1
	if guard >= 600:
		_assert(false, "%s stands again within 10 s" % target.name)


func _place_at_dummy(dist_m: float = 1.5) -> void:
	_release_all()
	await _wait_until_it_stands(_dummy)
	_ex.velocity = Vector3.ZERO
	_ex.global_position = _dummy.global_position + Vector3(0.0, 0.05, dist_m)
	_ex.look_at(Vector3(_dummy.global_position.x, _ex.global_position.y, _dummy.global_position.z), Vector3.UP)
	if _pg != null:
		_pg.camera_rig._orbit_yaw_rad = _ex.global_rotation.y
	await _frames(75)
	_reset_counters()


func _release_all() -> void:
	for a: StringName in [PRIMARY, SECONDARY, &"action_dodge_roll", &"action_jump_drift", &"move_forward", &"action_sprint_boost"]:
		Input.action_release(a)


func _wait(n: int) -> void:
	for _i: int in range(n):
		await process_frame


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
	# A full circle can reach a second target that walks by.
	_assert(_impacts == 2, "The swing and the charged swing after it both hit (%d blows)" % _impacts)
	_assert(_impacts == 2 and _hits[1].contains("ROYAL CRESCENT"), "The second one counts as fully charged (%s)" % ", ".join(_hits))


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
	await _wait_out_slow_motion()
	await _frames(25)
	_assert(is_zero_approx(_read_glow()), "The glow is gone afterwards (%.2f)" % _read_glow())


func _gate_commitment() -> void:
	await _place_at_dummy(12.0)
	var ex: OnFootExplorerController = _ex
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
		# A full circle can reach a second target that walks by.
		_assert(_impacts == 1 and _hits.size() == _targets_hit, "A tier %d blow is reported once per target (%d impacts, %d targets, %d messages)" % [tier, _impacts, _targets_hit, _hits.size()])
		_assert(_body_reports == 0, "A tier %d blow is not reported as a body contact too (%d)" % [tier, _body_reports])
		_assert(is_equal_approx(Engine.time_scale, 1.0) and _dummy.is_processing(), "Time and the dummy go on after a tier %d hit" % tier)


## Whatever she does while a blow is frozen: nobody stays frozen, and the target gets its place and colours back.
func _gate_interrupted_freeze() -> void:
	var on_foot: PrincessAnimationController = _cc.get_active_anim_controller()
	var interruptions: Dictionary = {
		"Taking another weapon": func() -> void: _cc.equip_weapon(&"wooden_lance"),
		"Opening a menu": func() -> void: _cc.input_blocked = true,
		"Mounting": func() -> void: _pg.whistle_and_mount_by_id(&"mount_horse"),
	}
	for what: String in interruptions:
		_cc.equip_weapon(&"wooden_sword")
		var is_hit: bool = await _strike_until_frozen()
		(interruptions[what] as Callable).call()
		await _frames(2)
		_assert(is_hit and not _cc.is_hit_frozen() and not on_foot.attack_hitstop_active and _dummy.is_processing(), "%s ends the freeze" % what)
		await _wait_out_slow_motion()
		await _frames(60)
		var is_clean: bool = _count_overlays() == 0 and not _cc.get_melee_feedback().is_showing()
		if _cc.is_currently_mounted():
			# A dummy doesn't come back together right beside a mount.
			_place_on_mount(-1.55, 6.0)
		await _wait_until_it_stands(_dummy)
		_assert(is_clean and _is_target_at_rest(), "%s leaves nothing of the blow behind" % what)
		_cc.input_blocked = false
	_pg.active_racer.request_dismount(true)
	await _frames(30)
	_assert(not _cc.is_currently_mounted(), "She stands on her own feet again")


## Nothing of an attack that she broke off by mounting comes back when she gets off again.
func _gate_mount_in_swing() -> void:
	var on_foot: PrincessAnimationController = _cc.get_active_anim_controller()
	_cc.equip_weapon(&"wooden_lance")
	await _place_at_dummy(4.6)
	await _click()
	await _frames(5)
	var is_in_step: bool = on_foot.is_melee_attacking() and _ex._lunge_timer > 0.0
	_pg.whistle_and_mount_by_id(&"mount_horse")
	await _frames(40)
	_pg.active_racer.request_dismount(true)
	await _frames(2)
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()
	_assert(is_in_step and not _cc.is_currently_mounted(), "She mounts in the middle of a step and gets off again")
	_assert(not ac.is_melee_attacking() and not ac._lance_pose.is_active() and is_zero_approx(_ex._lunge_timer), "Getting off doesn't bring back the thrust or the step")
	await _frames(60)
	_assert(_hits.is_empty(), "A thrust that mounting broke off doesn't hit (%s)" % ", ".join(_hits))


## Lands a fully charged cut, which freezes for the longest time, and stops in the frame after the hit.
func _strike_until_frozen() -> bool:
	await _place_at_dummy()
	Input.action_press(PRIMARY)
	await _frames(54)
	Input.action_release(PRIMARY)
	var guard: int = 0
	while _hits.is_empty() and guard < 60:
		await _frames(1)
		guard += 1
	return _cc.is_hit_frozen()


func _is_target_at_rest() -> bool:
	return _dummy.get_spring_pivot().position == Vector3.ZERO and _count_overlays() == 0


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


## At a gallop only her swing stands still, the horse runs on. Getting off in that moment ends it.
func _gate_mounted_freeze() -> void:
	_release_all()
	_cc.equip_weapon(&"wooden_sword")
	_pg.whistle_and_mount_by_id(&"mount_horse")
	await _frames(70)
	var racer: RacerEntity = _pg.active_racer
	var rider: PrincessAnimationController = _cc.get_active_anim_controller()
	var before: TrainingDummyTarget3D = _dummy
	_dummy = _pg.dummy_targets.filter(func(d: Node) -> bool: return d.name == &"CourtyardSparringDummy_01").front()
	_place_on_mount(-1.5, 16.0)
	_reset_counters()
	Input.action_press(&"move_forward")
	var f: int = 0
	while _hits.is_empty() and f < 240:
		if f % 10 == 0:
			Input.action_press(PRIMARY)
		elif f % 10 == 2:
			Input.action_release(PRIMARY)
		await _frames(1)
		f += 1
	Input.action_release(PRIMARY)
	_assert(not _hits.is_empty() and _cc.is_hit_frozen(), "She hits the dummy while she rides past")
	var held_at: float = rider._mounted_time_sec
	var ridden_from: Vector3 = racer.global_position
	await _frames(1)
	_assert(is_equal_approx(rider._mounted_time_sec, held_at), "Her swing stands still after a hit from the saddle")
	_assert(racer.global_position.distance_to(ridden_from) > 0.05, "The horse runs on during the freeze (%.2f m in a frame)" % racer.global_position.distance_to(ridden_from))
	racer.request_dismount(true)
	await _frames(2)
	_assert(not _cc.is_hit_frozen() and not rider.attack_hitstop_active and _dummy.is_processing(), "Getting off the horse ends the freeze")
	await _frames(60)
	_assert(_is_target_at_rest() and not _cc.get_melee_feedback().is_showing(), "Getting off the horse leaves nothing of the blow behind")
	_dummy = before
	_release_all()


## Puts her mount in front of the dummy in the courtyard, which is flat and has a free run-up from this side.
func _place_on_mount(lane_m: float, from_m: float) -> void:
	var racer: RacerEntity = _pg.active_racer
	var yaw: float = deg_to_rad(COURTYARD_YAW_DEG)
	var start: Vector3 = _dummy.global_position + Basis(Vector3.UP, yaw) * Vector3(lane_m, 0.0, from_m)
	start.y = _pg.sample_terrain_height(start.x, start.z) + 0.05
	racer.velocity = Vector3.ZERO
	racer.global_position = start
	racer.global_rotation = Vector3(0.0, yaw, 0.0)
	racer.locomotion.sync_heading_from_racer()
	_pg.camera_rig.bind_racer(racer, true)
	_pg.camera_rig._orbit_yaw_rad = yaw


## At full gallop a target is beside her for a tenth of a second only. The blow lands in the moment in which the weapon is
## near it, wherever she clicked, and the couched lance hits with its point.
func _gate_ride_by() -> void:
	_release_all()
	_pg.whistle_and_mount_by_id(&"mount_horse")
	await _frames(70)
	var before: TrainingDummyTarget3D = _dummy
	var hidden: Array[Node3D] = _use_only_the_courtyard_dummy()
	var skel: Skeleton3D = _cc.get_active_anim_controller().get_skeleton()
	skel.skeleton_updated.connect(_read_pose)
	for row: Array in [
		["cut to the right", &"wooden_sword", PRIMARY, -1.55, 9.0, 0.50], ["cut to the right", &"wooden_sword", PRIMARY, -1.55, 4.6, 0.50],
		["cut to the left", &"wooden_sword", PRIMARY, 1.55, 6.0, 0.60], ["jab", &"wooden_lance", PRIMARY, -0.75, 6.0, 0.70],
		["couched lance", &"wooden_lance", SECONDARY, -0.75, 24.0, 0.60],
	]:
		_cc.equip_weapon(row[1] as StringName)
		_place_on_mount(float(row[3]), 24.0)
		await _frames(30)
		_reset_counters()
		Input.action_press(&"move_forward")
		var racer: RacerEntity = _pg.active_racer
		var left_m: float = 24.0
		var pressed: int = 0
		while _hits.is_empty() and left_m > -5.0:
			if left_m <= float(row[4]) or pressed > 0:
				pressed += 1
				if pressed == 1:
					Input.action_press(row[2] as StringName)
				elif pressed == 3 and row[2] == PRIMARY:
					Input.action_release(PRIMARY)
			await _frames(1)
			left_m = (racer.global_position - _dummy.global_position).dot(Basis(Vector3.UP, deg_to_rad(COURTYARD_YAW_DEG)) * Vector3.BACK)
		# She rides a third of a metre in one frame, so the next one counts as well.
		var gap_m: float = _get_weapon_gap_now_m() if not _hits.is_empty() else INF
		var speed: float = racer.velocity.length()
		await _frames(1)
		if not _hits.is_empty():
			gap_m = minf(gap_m, _get_weapon_gap_now_m())
		print("  %s, pressed %.1f m before the target at %.1f m/s: weapon %.2f m from its middle" % [row[0], float(row[4]), speed, gap_m])
		_assert(speed > 12.0 and gap_m < float(row[5]), "A %s at %.1f m/s lands when the weapon is there (%.2f m from the middle of the target)" % [row[0], speed, gap_m])
		_release_all()
		await _frames(60)
	# Beside a target she doesn't wait for anything.
	_cc.equip_weapon(&"wooden_sword")
	await _wait_until_it_stands(_dummy)
	_place_on_mount(-1.55, 0.8)
	await _frames(60)
	_reset_counters()
	var frames: int = 0
	Input.action_press(PRIMARY)
	while _hits.is_empty() and frames < 60:
		frames += 1
		if frames == 3:
			Input.action_release(PRIMARY)
		await _frames(1)
	_assert(not _hits.is_empty() and frames < 20, "From a standing horse a cut lands at once (after %d frames)" % frames)
	_release_all()
	skel.skeleton_updated.disconnect(_read_pose)
	for d: Node3D in hidden:
		d.visible = true
	_dummy = before
	_pg.active_racer.request_dismount(true)
	await _frames(30)


func _use_only_the_courtyard_dummy() -> Array[Node3D]:
	var hidden: Array[Node3D] = []
	for d: Node3D in _cc._gather_combat_targets():
		if d.name == &"CourtyardSparringDummy_01":
			_dummy = d as TrainingDummyTarget3D
		else:
			d.visible = false
			hidden.append(d)
	return hidden


## The timing of a blow in the saddle does nothing for a target that she can't reach any more, waits only for a moment when
## a target never comes nearer, and ends when the target is gone or when she couches the lance.
func _gate_saddle_timing() -> void:
	_release_all()
	_pg.whistle_and_mount_by_id(&"mount_horse")
	await _frames(70)
	var before: TrainingDummyTarget3D = _dummy
	var hidden: Array[Node3D] = _use_only_the_courtyard_dummy()
	var home: Vector3 = _dummy.global_position
	var racer: RacerEntity = _pg.active_racer
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()
	var counter: Callable = func(_c: StringName, _h: bool) -> void: _hit_frames += 1
	ac.melee_hit_frame_reached.connect(counter)
	var ahead: Vector3 = Basis(Vector3.UP, deg_to_rad(COURTYARD_YAW_DEG)) * Vector3.FORWARD
	var side: Vector3 = ahead.cross(Vector3.UP)
	var far_away: Vector3 = home - ahead * 300.0
	var second: Node3D = hidden.filter(func(d: Node3D) -> bool: return d is TrainingDummyTarget3D and not d is DynamicPatrolDummy3D)[0]
	var second_home: Vector3 = second.global_position
	var needed: Dictionary = {}
	var saddle_m: float = (racer.mount_character.get_saddle_anchor_world_position() - racer.global_position).dot(ahead)
	var own_pace: Vector2 = Vector2.ONE
	var fast: Vector2 = Vector2(2.0, 2.3)
	# Case, weapon, speed at the click, place of the target then (to her right, ahead of her), whether the blow hits, and
	# the least and the highest pace that it may reach
	for row: Array in [
		["alone", &"wooden_sword", 12.0, Vector2.INF, false, own_pace], ["behind her", &"wooden_sword", 12.0, Vector2(1.55, -12.0), false, own_pace],
		["behind her, out of a walk", &"wooden_sword", 3.0, Vector2(1.55, -4.0), false, own_pace],
		["stays ahead", &"wooden_sword", 12.0, Vector2(1.55, 7.0), false, own_pace], ["stays ahead, second cut", &"wooden_sword", 12.0, Vector2(1.55, 7.0), false, own_pace],
		["gets away", &"wooden_sword", 12.0, Vector2(1.55, 7.0), false, own_pace], ["level with her", &"wooden_sword", 15.0, Vector2(1.55, 0.5), true, fast],
		["level with her, thrust", &"wooden_lance", 15.0, Vector2(1.20, 0.5), false, own_pace],
		["one too close and one ahead, thrust", &"wooden_lance", 15.0, Vector2(1.20, 1.7), true, Vector2(1.0, 1.8)],
		["close ahead at a trot, thrust", &"wooden_lance", 5.0, Vector2(1.20, 1.2), true, fast],
	]:
		var case: String = row[0]
		var at: Vector2 = row[3]
		var has_second: bool = case.begins_with("one too close")
		if not case.ends_with("second cut"):
			_release_all()
			_cc.equip_weapon(row[1] as StringName)
			_dummy.global_position = home
			_place_on_mount(-1.55, 24.0)
			_dummy.global_position = far_away
			await _frames(60)
			Input.action_press(&"move_forward")
			var guard: int = 0
			while racer.velocity.length() < float(row[2]) and guard < 200:
				await _frames(1)
				guard += 1
		_reset_counters()
		var frames: int = 0
		var pace: float = 1.0
		var kept: bool = true
		while _hit_frames == 0 and frames < 120:
			if case.begins_with("stays ahead") or (case == "gets away" and frames < 14):
				at.y = saddle_m + 0.55 + racer.velocity.length() * 0.50
				_dummy.global_position = racer.global_position + side * at.x + ahead * at.y
			elif case == "gets away":
				_dummy.global_position = far_away
			elif frames == 0 and at != Vector2.INF:
				_dummy.global_position = racer.global_position + side * at.x + ahead * at.y
			if frames == 0:
				_cc._locked_target = null if at == Vector2.INF or has_second else _dummy
				second.visible = has_second
				second.global_position = racer.global_position + side * at.x + ahead * (3.3 + racer.velocity.length() * 0.50)
				Input.action_press(PRIMARY)
			elif frames == 3:
				Input.action_release(PRIMARY)
			await _frames(1)
			frames += 1
			pace = maxf(pace, ac._mounted_rate)
			kept = kept and (_cc._locked_target == _dummy or not case.begins_with("stays ahead"))
		needed[case] = frames
		_assert(kept, "She keeps her eye on the target (%s)" % case)
		var paces: Vector2 = row[5]
		_assert(_hits.is_empty() != bool(row[4]) and pace >= paces.x and pace <= paces.y, "A blow in the saddle hurries only for a target that it still reaches (%s: %.2f times as fast, %d hits, %.1f m/s)" % [case, pace, _hits.size(), racer.velocity.length()])
		var rest: int = 0
		while not ac.get_active_melee_clip().is_empty() and rest < 60:
			await _frames(1)
			rest += 1
		_cc._locked_target = null
		second.visible = false
	second.global_position = second_home
	print("  frames until a blow in the saddle lands: %s" % str(needed))
	var alone: int = needed["alone"]
	var longest: int = alone + int(PrincessAnimationController.MOUNTED_LONGEST_WAIT_SEC * 60.0) + 2
	for case: String in ["behind her", "behind her, out of a walk"]:
		_assert(absi(int(needed[case]) - alone) <= 1, "A target behind her doesn't change the pace of a cut (%s: %d frames, %d without a target)" % [case, int(needed[case]), alone])
	for case: String in ["stays ahead", "stays ahead, second cut"]:
		_assert(int(needed[case]) > alone + 20 and int(needed[case]) <= longest, "She waits only for a moment for a target that stays ahead (%s: %d frames, %d without a target)" % [case, int(needed[case]), alone])
	_assert(int(needed["gets away"]) > alone + 2 and int(needed["gets away"]) < alone + 10, "She stops waiting when the target is gone (%d frames, %d without a target)" % [int(needed["gets away"]), alone])

	# A hurried jab, and then the couched lance
	_release_all()
	_cc.equip_weapon(&"wooden_lance")
	_dummy.global_position = home
	_place_on_mount(-0.75, 24.0)
	await _frames(30)
	Input.action_press(&"move_forward")
	var guard_j: int = 0
	while (_dummy.global_position - racer.global_position).dot(ahead) > 4.4 and guard_j < 240:
		await _frames(1)
		guard_j += 1
	await _click()
	await _frames(1)
	var hurry: float = ac._mounted_rate
	Input.action_press(SECONDARY)
	await _frames(2)
	_assert(hurry > 1.2, "A jab right in front of the target is a fast one (%.2f times)" % hurry)
	_assert(ac._mounted_clip == &"anim_mount_lance_couched_charge" and ac._mounted_rate == 1.0 and ac._mounted_wait_sec == 0.0, "The couched lance keeps its own pace after a fast jab (%.2f times, %.2f s to wait)" % [ac._mounted_rate, ac._mounted_wait_sec])
	Input.action_release(SECONDARY)
	await _frames(2)
	_assert(_cc._ride_by_target == null and ac._mounted_rate == 1.0 and ac._mounted_wait_sec == 0.0, "Let go, it waits for nothing either (%.2f times, %.2f s to wait)" % [ac._mounted_rate, ac._mounted_wait_sec])
	_release_all()
	await _frames(60)
	# In a dive the mount flies steeper than it faces, and the target lies far below it.
	racer.velocity = ahead * 16.0 + Vector3.DOWN * 12.0
	_dummy.global_position = racer.global_position + racer.velocity * 0.5 + ahead * 1.75 - Vector3.UP * 1.18
	var dive_sec: float = _cc._get_sec_to_pass(_dummy, 1.75)
	_assert(absf(dive_sec - 0.5) < 0.01, "In a dive a blow is timed for a target far below (%.2f s of 0.50 s)" % dive_sec)
	racer.velocity = Vector3.ZERO
	# A mount that tips over carries saddle, rider and sword forward or back.
	var skel: Skeleton3D = ac.get_skeleton()
	for tip_deg: float in [-35.0, 0.0, 35.0]:
		racer._visual_pivot.rotation.x = deg_to_rad(tip_deg)
		var hips_m: float = (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hips")).origin - racer.global_position).dot(ahead)
		var counted_m: float = _cc._get_saddle_ahead_m()
		_assert(absf(counted_m - hips_m) < 0.12, "A blow counts from where she sits, also with the mount at %.0f degrees (%.2f m ahead of its middle, her hips %.2f m)" % [tip_deg, counted_m, hips_m])
	_dummy.global_position = home
	ac.melee_hit_frame_reached.disconnect(counter)
	for d: Node3D in hidden:
		d.visible = true
	_dummy = before
	_cc.equip_weapon(&"wooden_sword")
	racer.request_dismount(true)
	await _frames(30)


## A blow in the saddle goes past on one side of the mount, so it doesn't hit a second target on the other side. Her own
## target counts there too, and so does a target when nothing else is in reach. The full charge goes all around her.
func _gate_other_side() -> void:
	_release_all()
	_pg.whistle_and_mount_by_id(&"mount_horse")
	await _frames(70)
	var before: TrainingDummyTarget3D = _dummy
	var hidden: Array[Node3D] = _use_only_the_courtyard_dummy()
	var second: TrainingDummyTarget3D = hidden.filter(func(d: Node3D) -> bool: return d is TrainingDummyTarget3D and not d is DynamicPatrolDummy3D)[0]
	var home: Vector3 = _dummy.global_position
	var second_home: Vector3 = second.global_position
	var ahead: Vector3 = Basis(Vector3.UP, deg_to_rad(COURTYARD_YAW_DEG)) * Vector3.FORWARD
	var side: Vector3 = ahead.cross(Vector3.UP)
	var racer: RacerEntity = _pg.active_racer
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()
	var struck: Array[Vector3] = []
	var listener: Callable = func(pos: Vector3, _head: String, _sub: String, _crit: bool) -> void: struck.append(pos)
	_cc.combat_hit_scored.connect(listener)
	second.visible = true
	# Case, clip, charge, places of both targets (to her right, ahead of her), whether the second one is her own, whether
	# each of them is hit
	for row: Array in [
		["cut to the right", &"anim_mount_sword_sweep_R", 0, Vector2(1.55, 1.1), Vector2(-2.45, 2.2), false, true, false],
		["cut to the left", &"anim_mount_sword_sweep_L", 0, Vector2(-1.55, 1.1), Vector2(2.45, 2.2), false, true, false],
		["charged cut to the right", &"anim_mount_sword_sweep_R", 1, Vector2(1.55, 1.1), Vector2(-2.45, 2.2), false, true, false],
		["jab", &"anim_mount_lance_jab", 0, Vector2(0.75, 3.3), Vector2(-2.45, 2.6), false, true, false],
		["cut with one right in front", &"anim_mount_sword_sweep_R", 0, Vector2(1.55, 1.1), Vector2(-0.2, 2.2), false, true, true],
		["cut with her own target on the other side", &"anim_mount_sword_sweep_R", 0, Vector2(1.55, 1.1), Vector2(-2.0, 2.2), true, true, true],
		["cut with nothing else in reach", &"anim_mount_sword_sweep_R", 0, Vector2(1.55, -40.0), Vector2(-2.0, 2.2), false, false, true],
		["full charge", &"anim_mount_sword_sweep_R", 2, Vector2(1.55, 1.1), Vector2(-2.45, 2.2), false, true, true],
	]:
		_cc.equip_weapon(&"wooden_lance" if String(row[1]).contains("lance") else &"wooden_sword")
		_dummy.global_position = home
		_place_on_mount(-1.55, 24.0)
		await _frames(30)
		await _wait_until_it_stands(_dummy)
		await _wait_until_it_stands(second)
		var places: Array[Vector2] = [row[3], row[4]]
		_dummy.global_position = racer.global_position + side * places[0].x + ahead * places[0].y
		second.global_position = racer.global_position + side * places[1].x + ahead * places[1].y
		_cc._ride_by_target = second if row[5] else _dummy
		ac.last_melee_charge_tier = row[2]
		ac.last_melee_is_secondary = false
		struck.clear()
		_cc._on_melee_hit_frame(row[1] as StringName, false)
		var is_struck: Array[bool] = []
		for d: Node3D in [_dummy, second]:
			is_struck.append(struck.any(func(pos: Vector3) -> bool: return pos.distance_to(_cc._get_target_aim_point(d)) < 0.5))
		_assert(is_struck[0] == row[6] and is_struck[1] == row[7], "A blow in the saddle hits what the weapon passes (%s: first target %s, second target %s)" % [row[0], is_struck[0], is_struck[1]])
		await _frames(40)
	ac.last_melee_charge_tier = 0
	# The full charge has burst both, and they don't come back together right beside a mount.
	_place_on_mount(-1.55, 8.0)
	await _wait_until_it_stands(_dummy)
	await _wait_until_it_stands(second)

	# At a gallop between two targets: weapon, button, her way beside the first target, place of the second one from there
	for row: Array in [
		["cut", &"wooden_sword", PRIMARY, -1.55, Vector2(-4.0, 1.1)], ["joust", &"wooden_lance", SECONDARY, -0.75, Vector2(-2.75, 0.0)],
	]:
		_release_all()
		_cc.equip_weapon(row[1] as StringName)
		_dummy.global_position = home
		var place: Vector2 = row[4]
		second.global_position = home + side * place.x + ahead * place.y
		_place_on_mount(float(row[3]), 24.0)
		await _frames(60)
		await _wait_until_it_stands(_dummy)
		await _wait_until_it_stands(second)
		struck.clear()
		Input.action_press(&"move_forward")
		if row[2] == SECONDARY:
			Input.action_press(SECONDARY)
		var guard: int = 0
		while (home - racer.global_position).dot(ahead) > 4.6 and guard < 240:
			await _frames(1)
			guard += 1
		if row[2] == PRIMARY:
			await _click()
		await _frames(30)
		_assert(struck.size() == 1 and struck[0].distance_to(home) < 2.0, "A %s between two targets hits the one on the side of the weapon (%d hits at %.1f m/s)" % [row[0], struck.size(), racer.velocity.length()])
	_release_all()
	_cc.equip_weapon(&"wooden_sword")
	_cc.combat_hit_scored.disconnect(listener)
	second.global_position = second_home
	for d: Node3D in hidden:
		d.visible = true
	_dummy = before
	racer.request_dismount(true)
	await _frames(30)


## In the saddle the full charge of the sword is a cut of its own, with a ring of light all around her.
func _gate_saddle_charge() -> void:
	_release_all()
	_cc.equip_weapon(&"wooden_sword")
	_pg.whistle_and_mount_by_id(&"mount_horse")
	await _frames(70)
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()
	var ring: WeaponTrail3D = _cc.get_melee_feedback()._whirl_trail
	for held: int in [24, 54]:
		_reset_counters()
		Input.action_press(PRIMARY)
		await _frames(held)
		Input.action_release(PRIMARY)
		var clips: Dictionary = {}
		var ring_frames: int = 0
		for _i: int in range(70):
			await _frames(1)
			if not ac.get_active_melee_clip().is_empty():
				clips[ac.get_active_melee_clip()] = true
			ring_frames += int(ring.visible and ring.mesh.get_surface_count() > 0)
		_assert(clips.size() == 1 and String(clips.keys()[0]).begins_with("anim_mount_sword_sweep"), "A charge of %d frames in the saddle is a cut (%s)" % [held, str(clips.keys())])
		_assert(ring_frames >= 10 if held == 54 else ring_frames == 0, "Only the full charge in the saddle has a ring of light (%d frames of it after a charge of %d)" % [ring_frames, held])
	_pg.active_racer.request_dismount(true)
	await _frames(30)


## A mount that carries her through a flying target right after her blow doesn't hit it a second time.
func _gate_fly_by() -> void:
	_pg.whistle_and_mount_by_id(&"mount_horse")
	await _frames(20)
	var drone: AerialSkyTargetDrone3D = _pg.find_children("*", "AerialSkyTargetDrone3D", true, false).front() as AerialSkyTargetDrone3D
	var reports: PackedStringArray = PackedStringArray()
	drone.sky_drone_struck.connect(func(_d: AerialSkyTargetDrone3D, _dmg: float, _spd: float, label: String) -> void: reports.append(label))
	drone.receive_weapon_strike(drone.global_position, Vector3.FORWARD, 50.0, 12.0, "blow", false)
	await _frames(6)
	drone._on_body_entered(_pg.active_racer)
	_assert(reports.size() == 1, "A blow and the flight through the target count once (%s)" % ", ".join(reports))
	await _frames(40)
	drone._on_body_entered(_pg.active_racer)
	_assert(reports.size() == 2, "Flying into the target later counts again (%s)" % ", ".join(reports))
	_pg.active_racer.request_dismount(true)
	await _frames(30)


## The push of the camera is small, and the camera comes back to its place.
func _gate_camera_kick() -> void:
	await _place_at_dummy()
	var rig: RacerChaseCamera3D = _pg.camera_rig
	await _frames(60)
	var at: Transform3D = rig.global_transform
	for strength: float in [0.25, 1.0]:
		rig.trigger_hit_kick(at.basis.x, strength)
		var push_m: float = 0.0
		var turn_deg: float = 0.0
		for _i: int in range(30):
			await _frames(1)
			push_m = maxf(push_m, rig.global_position.distance_to(at.origin))
			turn_deg = maxf(turn_deg, rad_to_deg(rig.global_basis.get_rotation_quaternion().angle_to(at.basis.get_rotation_quaternion())))
		_assert(push_m > 0.004 and push_m < 0.035 and turn_deg > 0.08 and turn_deg < 0.8, "A blow of strength %.2f pushes the camera by %.3f m and turns it by %.2f degrees" % [strength, push_m, turn_deg])
		_assert(rig.global_position.distance_to(at.origin) < 0.001, "The camera comes back after the push")


## The pose of her bones is final only while the skeleton reports it.
func _read_pose() -> void:
	var skel: Skeleton3D = _cc.get_active_anim_controller().get_skeleton()
	var weapon: Node3D = _cc.get_active_princess().get_equipped_training_weapon_node()
	_her_xf = _cc.get_active_princess().global_transform.orthonormalized()
	_foot_ws = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("LeftFoot")).origin
	var chest: Quaternion = skel.get_bone_global_pose(skel.find_bone("UpperChest")).basis.get_rotation_quaternion()
	_largest_turn_rad = maxf(_largest_turn_rad, chest.angle_to(_chest))
	_chest = chest
	if weapon != null:
		_weapon_xf = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("RightHand")) * weapon.transform


func _strike(button: StringName, hold_frames: int, from_m: float) -> Blow:
	await _place_at_dummy(from_m)
	Input.action_press(button)
	await _frames(hold_frames)
	Input.action_release(button)
	var guard: int = 0
	while _impacts == 0 and guard < 80:
		await _frames(1)
		guard += 1
	if _impacts == 0:
		return null
	var blow: Blow = Blow.new()
	blow.contact = _contact
	blow.grip = _weapon_xf.origin
	blow.blade_dir = _weapon_xf.basis.y.normalized()
	blow.distance_m = Vector2(_ex.global_position.x - _dummy.global_position.x, _ex.global_position.z - _dummy.global_position.z).length()
	blow.arc_gap_m = _get_arc_gap_m()
	while _cc.is_hit_frozen() and blow.frozen_frames < 20:
		blow.arc_gap_later_m = _get_arc_gap_m()
		blow.shiver_m = maxf(blow.shiver_m, _dummy.get_spring_pivot().position.length())
		blow.has_flash = blow.has_flash or _count_overlays() > 0
		blow.has_sparks = blow.has_sparks or _cc.get_melee_feedback()._impact.get_live_count() > 5
		blow.is_light_drawn = blow.is_light_drawn or _is_light_drawn()
		blow.frozen_frames += 1
		await _frames(1)
	await _frames(80)
	return blow


## Distance between the newest edge of the light arc and the tip of the weapon. Below zero without an arc.
func _get_arc_gap_m() -> float:
	var trail: WeaponTrail3D = _cc.get_melee_feedback().get_active_trail()
	if trail == null or trail.get_sample_count() < 2:
		return -1.0
	var length_m: float = (MeleeFeedback3D.BLADE_SPANS[_cc.active_weapon_id] as Vector2).y
	var last: int = trail.get_sample_count() - 1
	var edge: Vector3 = _her_xf * (trail._sample_hub[last] + trail._sample_dir[last] * length_m * _weapon_xf.basis.y.length())
	return edge.distance_to(_weapon_xf * Vector3(0.0, length_m, 0.0))


## The arc of a slash or the streak of a thrust, as a mesh that can be seen.
func _is_light_drawn() -> bool:
	var feedback: MeleeFeedback3D = _cc.get_melee_feedback()
	var trail: WeaponTrail3D = feedback.get_active_trail()
	var light: MeshInstance3D = feedback._thrust_node if trail == null or trail.get_sample_count() < 2 else trail
	return light.visible and light.mesh.get_surface_count() > 0


func _count_overlays() -> int:
	var found: int = 0
	for n: Node in _dummy.get_spring_pivot().find_children("*", "MeshInstance3D", true, false):
		if (n as MeshInstance3D).material_overlay != null:
			found += 1
	return found


# -----------------------------------------------------------------------------
# Gates on the empty floor
# -----------------------------------------------------------------------------
func _gate_sword_blows() -> void:
	await _check_blows(&"wooden_sword", SWORD_BLOWS, [1.0, 1.6, 4.4])


func _gate_lance_blows() -> void:
	await _check_blows(&"wooden_lance", LANCE_BLOWS, [1.6, 3.0, 4.5, 6.0])


func _check_blows(weapon: StringName, blows: Array, distances_m: Array) -> void:
	_cc.equip_weapon(weapon)
	var farthest_m: float = 0.0
	var damages: Dictionary = {}
	for from_m: float in distances_m:
		for row: Array in blows:
			var blow: Blow = await _strike(row[1] as StringName, int(row[2]), from_m)
			var faults: PackedStringArray = PackedStringArray(["it doesn't hit"])
			if blow != null:
				farthest_m = maxf(farthest_m, _get_weapon_gap_m(blow))
				faults = _find_faults(blow, from_m, float(row[3]), bool(row[4]))
				(damages.get_or_add(row[0], []) as Array).append(_read_damage())
			_assert(faults.is_empty(), "%s, %s from %.1f m: %s" % [weapon, row[0], from_m, "; ".join(faults)])
	# Up close there is no run-up. From afar a charged blow gains the most from it.
	for row: Array in blows:
		var points: Array = damages.get(row[0], [0]) as Array
		var gain: float = float(points[points.size() - 1]) / maxf(1.0, float(points[0]))
		_assert(gain > (1.6 if int(row[2]) > 2 else 1.2), "%s, %s: a long run-up makes the blow harder (damage %s)" % [weapon, row[0], str(points)])
	print("  %s: %d blows, the weapon stops at most %.2f m from the middle of the target" % [weapon, blows.size() * distances_m.size(), farthest_m])


func _find_faults(blow: Blow, from_m: float, standoff_m: float, has_arc: bool) -> PackedStringArray:
	var faults: PackedStringArray = PackedStringArray()
	if _impacts != 1 or _hits.size() != 1:
		faults.append("%d impacts and %d messages for one blow" % [_impacts, _hits.size()])
	# A tall princess holds a longer weapon further out.
	var size: float = _weapon_xf.basis.y.length()
	standoff_m = DUMMY_RADIUS_M + (standoff_m - DUMMY_RADIUS_M) * size
	var gap_m: float = _get_weapon_gap_m(blow)
	if gap_m > DUMMY_RADIUS_M + 0.02:
		faults.append("the weapon stops %.2f m from the middle of the target" % gap_m)
	var out: Vector3 = blow.contact - _dummy.global_position
	var out_m: float = Vector2(out.x, out.z).length()
	if absf(out_m - DUMMY_RADIUS_M) > 0.02 or out.y < 0.8 or out.y > 1.5 or out.z < 0.0:
		faults.append("the sparks fly at %s, not on her side of the target" % str(out))
	var gap_to_close_m: float = from_m - standoff_m
	var longest_back_m: float = PrincessCombatController.LANCE_STEP_BACK_M if _cc.active_weapon_id == &"wooden_lance" else 0.0
	if gap_to_close_m >= -longest_back_m and gap_to_close_m <= PrincessCombatController.LONGEST_STEP_M and absf(blow.distance_m - standoff_m) > 0.05:
		faults.append("she stands %.2f m away instead of %.2f m" % [blow.distance_m, standoff_m])
	if has_arc and (minf(blow.arc_gap_m, blow.arc_gap_later_m) < 0.0 or maxf(blow.arc_gap_m, blow.arc_gap_later_m) > 0.05):
		faults.append("the arc of light ends %.2f m from the blade, and %.2f m at the end of the freeze" % [blow.arc_gap_m, blow.arc_gap_later_m])
	if not has_arc and blow.arc_gap_m >= 0.0:
		faults.append("a thrust draws an arc")
	if blow.shiver_m < 0.01 or not blow.has_flash:
		faults.append("the target doesn't react during the freeze (shiver %.3f m, flash %s)" % [blow.shiver_m, blow.has_flash])
	if not blow.has_sparks or not blow.is_light_drawn:
		faults.append("an effect is missing during the freeze (sparks %s, light of the weapon %s)" % [blow.has_sparks, blow.is_light_drawn])
	if _dummy.get_spring_pivot().position != Vector3.ZERO or _count_overlays() > 0:
		faults.append("the shiver or the flash of the target stays")
	if _cc.get_melee_feedback().is_showing():
		faults.append("the effects don't end")
	return faults


## In a row of fast clicks, where one swing blends into the next, the blade stands still during every freeze.
func _gate_still_blade() -> void:
	for weapon: StringName in [&"wooden_sword", &"wooden_lance"]:
		_cc.equip_weapon(weapon)
		await _place_at_dummy(1.5 if weapon == &"wooden_sword" else 3.2)
		var tip_m: float = (MeleeFeedback3D.BLADE_SPANS[weapon] as Vector2).y
		var drift_m: float = 0.0
		var frozen: int = 0
		var tip: Vector3 = Vector3.ZERO
		var was_frozen: bool = false
		for f: int in range(110):
			if f % 12 == 0 and f < 72:
				Input.action_press(PRIMARY)
			elif f % 12 == 2:
				Input.action_release(PRIMARY)
			await _frames(1)
			var now: Vector3 = _weapon_xf * Vector3(0.0, tip_m, 0.0)
			if was_frozen and _cc.is_hit_frozen():
				frozen += 1
				drift_m = maxf(drift_m, now.distance_to(tip))
			was_frozen = _cc.is_hit_frozen()
			tip = now
		_assert(_impacts >= 4 and frozen >= 2 * _impacts, "%s: every one of %d blows stands still for two more frames (%d in all)" % [weapon, _impacts, frozen])
		_assert(drift_m < 0.01, "%s: the point of the weapon moves %.3f m during a freeze" % [weapon, drift_m])


## A blow out of a jump holds her in the air for the freeze. After it she falls on and lands.
func _gate_freeze_in_the_air() -> void:
	_cc.equip_weapon(&"wooden_sword")
	await _place_at_dummy(1.5)
	Input.action_press(&"action_jump_drift")
	await _frames(2)
	Input.action_release(&"action_jump_drift")
	await _frames(8)
	await _click()
	var guard: int = 0
	while _hits.is_empty() and guard < 60:
		await _frames(1)
		guard += 1
	var is_in_the_air: bool = not _hits.is_empty() and not _ex.is_on_floor()
	var fall_mps: float = _ex.velocity.y
	var body: Node3D = _cc.get_active_anim_controller().get_skeleton()
	var at: Vector3 = body.global_position
	var moved_m: float = 0.0
	var frozen: int = 0
	while _cc.is_hit_frozen():
		await _frames(1)
		if _cc.is_hit_frozen():
			frozen += 1
			moved_m = maxf(moved_m, body.global_position.distance_to(at))
	_assert(is_in_the_air and frozen >= 1 and moved_m < 0.001, "A blow in the air holds her for %d frames, she moves %.3f m" % [frozen, moved_m])
	_assert(absf(_ex.velocity.y - fall_mps) < 1.0, "She falls on with the speed that she had (%.1f and %.1f m/s)" % [fall_mps, _ex.velocity.y])
	await _frames(60)
	_assert(_ex.is_on_floor() and not _cc.get_active_anim_controller().is_melee_attacking(), "After a blow in the air she lands")


## The number in the message of the last hit, such as "ROYAL CRESCENT! 53 DMG".
func _read_damage() -> int:
	var words: PackedStringArray = _hits[_hits.size() - 1].split(" ") if not _hits.is_empty() else PackedStringArray()
	return int(words[words.size() - 2]) if words.size() >= 2 else 0


## The same distance for the pose of the last frame.
func _get_weapon_gap_now_m() -> float:
	var now: Blow = Blow.new()
	now.grip = _weapon_xf.origin
	now.blade_dir = _weapon_xf.basis.y.normalized()
	return _get_weapon_gap_m(now)


## Distance between the striking part of the weapon and the middle line of the dummy.
func _get_weapon_gap_m(blow: Blow) -> float:
	var span: Vector2 = (MeleeFeedback3D.BLADE_SPANS[_cc.active_weapon_id] as Vector2) * _weapon_xf.basis.y.length()
	var foot: Vector3 = _dummy.global_position
	var closest: PackedVector3Array = Geometry3D.get_closest_points_between_segments(
		blow.grip + blow.blade_dir * span.x, blow.grip + blow.blade_dir * span.y, foot + Vector3(0.0, 0.5, 0.0), foot + Vector3(0.0, 1.7, 0.0)
	)
	return closest[0].distance_to(closest[1])


## The smallest and the tallest princess stand where their weapon reaches the target, too.
func _gate_body_height() -> void:
	var looks: PrincessAppearance = _cc.get_active_princess().appearance
	var heights: Array[float] = [PrincessAppearance.MIN_HEIGHT_M, PrincessAppearance.MAX_HEIGHT_M]
	for height_m: float in heights:
		looks.apply_body_proportions(height_m)
		for weapon: StringName in [&"wooden_sword", &"wooden_lance"]:
			_cc.equip_weapon(weapon)
			for row: Array in (SWORD_BLOWS if weapon == &"wooden_sword" else LANCE_BLOWS):
				if int(row[2]) == 54:
					continue
				var from_m: float = 3.6
				var blow: Blow = await _strike(row[1] as StringName, int(row[2]), from_m)
				var faults: PackedStringArray = PackedStringArray(["it doesn't hit"]) if blow == null else _find_faults(blow, from_m, float(row[3]), bool(row[4]))
				_assert(faults.is_empty(), "%s of a princess of %.2f m: %s" % [row[0], height_m, "; ".join(faults)])
	looks.apply_body_proportions()
	await _frames(5)


## Many short frames: the arc of a long swing keeps its front edge at the blade, and the target shivers at the same pace.
func _gate_high_frame_rate() -> void:
	const FPS: float = 480.0
	var trail: WeaponTrail3D = WeaponTrail3D.new()
	_dummy.get_parent().add_child(trail)
	trail.begin_stroke(0.1, 0.8, 0.24, Color.WHITE, 1.0, 1.0, 0.2)
	var is_complete: bool = true
	for i: int in range(int(FPS * 0.6)):
		var ang: float = float(i) / FPS * 9.0
		var dir: Vector3 = Vector3(sin(ang), 0.0, cos(ang))
		trail.advance(1.0 / FPS)
		trail.add_sample(Vector3.UP, dir, 1.0)
		trail.rebuild(Transform3D.IDENTITY)
		var last: int = trail.get_sample_count() - 1
		is_complete = is_complete and trail._sample_dir[last].is_equal_approx(dir) and (i == 0 or trail.visible)
	_assert(is_complete, "The arc follows the blade at %d frames per second" % int(FPS))
	_assert(trail._clock_sec - trail._sample_time[0] > 0.18, "The arc keeps its length at a high frame rate (%.2f s)" % (trail._clock_sec - trail._sample_time[0]))
	trail.queue_free()

	var feedback: MeleeFeedback3D = _cc.get_melee_feedback()
	for fps: float in [30.0, 60.0, 144.0, FPS]:
		feedback._begin_reaction(_dummy, _dummy.global_position + Vector3.UP, Vector3.RIGHT, 2, false)
		var jumps: int = 0
		var x: float = 0.0
		for _i: int in range(int(fps * 0.2)):
			feedback._step_reactions(1.0 / fps, true)
			jumps += int(signf(_dummy.get_spring_pivot().position.x) != signf(x))
			x = _dummy.get_spring_pivot().position.x
		feedback._end_all_reactions()
		var expected: float = 0.2 * minf(fps, 1.0 / MeleeFeedback3D.SHIVER_STEP_SEC)
		_assert(jumps <= expected + 1.0 and jumps >= expected * 0.7, "At %d frames per second the target jumps from side to side %d times in 0.2 s" % [int(fps), jumps])
	_assert(_is_target_at_rest(), "The shiver leaves the target at its place")


## With many short frames a full charge winds up as fast as with few, and stays wound up until she lets the button go.
func _gate_charge_at_high_frame_rate() -> void:
	const FASTER: int = 4
	_cc.equip_weapon(&"wooden_sword")
	await _place_at_dummy(1.6)
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()
	var wound_sec: float = ac.get_clip_length(LanceAttackPose.WHIRL_CLIP) * 0.22
	Engine.time_scale = 1.0 / float(FASTER)
	@warning_ignore("integer_division")
	Engine.physics_ticks_per_second = 60 / FASTER
	Input.action_press(PRIMARY)
	var least: float = INF
	var in_whirl: int = 0
	for _i: int in range(100 * FASTER):
		await _frames(1)
		in_whirl += int(ac._state_clip == LanceAttackPose.WHIRL_CLIP)
		if in_whirl > 14 * FASTER:
			least = minf(least, ac._state_time_sec / wound_sec)
	Input.action_release(PRIMARY)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	await _frames(80)
	_assert(in_whirl > 0 and least > 0.94 and least < 1.1, "At %d frames per second a full charge stays wound up (down to %.2f of its pose)" % [60 * FASTER, least])


## A cut that the camera sees from its edge opens to one side, the same one at every frame rate, and stays wide enough.
func _gate_arc_from_its_edge() -> void:
	const NARROWEST_M: float = 0.45
	var cam: Camera3D = _cc.camera_ref
	var cam_at: Transform3D = cam.global_transform
	cam.look_at_from_position(Vector3(1.5, 1.35, 5.0), Vector3(0.0, 1.2, 0.0), Vector3.UP)
	var sides: Dictionary = {}
	var narrowest_m: float = INF
	for fps: int in [30, 60, 144, 240, 480]:
		var trail: WeaponTrail3D = WeaponTrail3D.new()
		trail.narrowest_m = NARROWEST_M
		_dummy.get_parent().add_child(trail)
		trail.begin_stroke(0.1, 1.1, 0.24, Color.WHITE, 1.0, 1.0, 0.2)
		for i: int in range(int(float(fps) * 0.2)):
			# The hand rises only for a moment and then sinks, so the very first part of the arc is bent the other way.
			var t: float = float(i) / float(fps)
			var ang: float = lerpf(-1.2, 1.4, smoothstep(0.0, 0.2, t))
			var grip: Vector3 = Vector3(sin(ang) * 0.4, 1.3 + 0.10 * sin(t * 120.0), cos(ang) * 0.4)
			if i > 0:
				trail.advance(1.0 / float(fps))
			trail.add_sample(grip, Vector3(sin(ang), 0.05 * sin(t * 25.0) - 0.05, cos(ang)), 1.0)
			trail.rebuild(Transform3D.IDENTITY, cam)
		sides[fps] = trail._open_side
		var drawn: Array = trail.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = drawn[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var uvs: PackedVector2Array = drawn[Mesh.ARRAY_TEX_UV] as PackedVector2Array
		@warning_ignore("integer_division")
		for r: int in range(verts.size() / 2):
			if uvs[r * 2].x > 0.26:
				narrowest_m = minf(narrowest_m, (verts[r * 2] - verts[r * 2 + 1]).slide(cam.global_basis.z).length())
		trail.queue_free()
	cam.global_transform = cam_at
	_assert(sides.values().all(func(s: float) -> bool: return s == float(sides[60])), "The arc opens to the same side at every frame rate (%s)" % str(sides))
	_assert(narrowest_m > NARROWEST_M * 0.9, "Seen from its edge the arc is %.2f m wide" % narrowest_m)
	await _frames(2)


## A frame of half a second, as after loading, must not throw the dummy over.
func _gate_long_frame() -> void:
	_dummy.receive_weapon_strike(_dummy.global_position + Vector3(0.0, 1.2, 0.3), Vector3.FORWARD, 95.0, 12.0, "")
	var largest_rad: float = 0.0
	for _i: int in range(30):
		_dummy._process(0.5)
		largest_rad = maxf(largest_rad, _dummy._tilt_vec.length())
	_assert(largest_rad < 1.3 and _dummy._tilt_vec.length() < 0.2, "The dummy swings out after long frames (%.2f rad at most, %.2f at the end)" % [largest_rad, _dummy._tilt_vec.length()])
	await _frames(120)


## The target or the princess can disappear while a blow is frozen, for example when the scene changes.
func _gate_freed_in_freeze() -> void:
	_cc.equip_weapon(&"wooden_sword")
	var is_hit: bool = await _strike_until_frozen()
	var stage: Node = _dummy.get_parent()
	_dummy.queue_free()
	await _frames(60)
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()
	_assert(is_hit and not _cc.is_hit_frozen() and not ac.attack_hitstop_active and not _cc.get_melee_feedback().is_showing(), "A target that disappears ends the freeze and the effects")
	_dummy = TrainingDummyTarget3D.new()
	stage.add_child(_dummy)
	# Only the princess goes, in a long step with a stored click. The one who comes after her starts afresh.
	await _place_at_dummy(4.6)
	await _click()
	await _frames(2)
	await _click()
	_cc.get_active_princess().queue_free()
	await _wait(2)
	_assert(_ex._lunge_timer <= 0.0 and not _cc._queued_melee_valid, "Without a princess her step and her stored click end")
	_ex.setup_princess_from_save()
	_cc.equip_weapon(&"wooden_sword")
	_reset_counters()
	await _frames(60)
	_assert(_swings == 0 and _hits.is_empty(), "The next princess doesn't go on with the attack of the one before (%d swings)" % _swings)
	is_hit = await _strike_until_frozen()
	_ex.queue_free()
	await _wait(60)
	_assert(is_hit and not _cc.is_hit_frozen() and _dummy.is_processing(), "A princess who disappears doesn't leave the target frozen")
	_assert(_is_target_at_rest() and not _cc.get_melee_feedback().is_showing(), "A princess who disappears leaves nothing of the blow behind")


## A roll or a jump ends a running thrust. After a short blend it must look like the same move without a thrust.
func _gate_broken_off_thrust() -> void:
	_cc.equip_weapon(&"wooden_lance")
	for move: StringName in [&"action_dodge_roll", &"action_jump_drift"]:
		var clean: PackedVector3Array = await _record_move(move, 0)
		for swing_frames: int in [5, 12]:
			var broken_off: PackedVector3Array = await _record_move(move, swing_frames)
			var worst_m: float = 0.0
			for i: int in range(2 * MOVE_SETTLED_FRAME, clean.size()):
				worst_m = maxf(worst_m, clean[i].distance_to(broken_off[i]))
			_assert(_hits.is_empty(), "A thrust that %s breaks off after %d frames doesn't hit (%d hits)" % [move, swing_frames, _hits.size()])
			_assert(worst_m < 0.05, "Nothing of the thrust is left in %s (%.3f m off)" % [move, worst_m])


## A sweep or full turn moves her whole body. Ending it early must not throw her upper body around in a single frame.
func _gate_broken_off_sweep() -> void:
	for weapon: StringName in [&"wooden_lance", &"wooden_sword"]:
		_cc.equip_weapon(weapon)
		var circle: float = await _measure_turn(54, &"", 0)
		_assert(circle < 30.0, "%s: a full turn moves her chest smoothly (%.0f degrees in a frame)" % [weapon, circle])
		for row: Array in [
			["walking on after a sweep", 24, &"move_forward", 1], ["a roll out of a full turn", 54, &"action_dodge_roll", 9],
			["a jump out of a full turn", 54, &"action_jump_drift", 9], ["a jump early in a full turn", 54, &"action_jump_drift", 4],
		]:
			if weapon == &"wooden_sword" and int(row[1]) == 24:
				continue
			var turn: float = await _measure_turn(int(row[1]), row[2] as StringName, int(row[3]))
			print("  %s, %s: up to %.0f degrees in a frame" % [weapon, row[0], turn])
			_assert(turn < circle * 1.25, "%s, %s: her chest turns smoothly (%.0f degrees in a frame, in a full turn %.0f)" % [weapon, row[0], turn, circle])


## Largest turn of her chest in one frame, in degrees, from the hit of a sweep on. `key` is pressed `after` frames later.
func _measure_turn(hold_frames: int, key: StringName, after: int) -> float:
	var button: StringName = SECONDARY if _cc.active_weapon_id == &"wooden_lance" else PRIMARY
	await _place_at_dummy(2.4)
	Input.action_press(button)
	await _frames(hold_frames)
	Input.action_release(button)
	var guard: int = 0
	while _impacts == 0 and guard < 60:
		await _frames(1)
		guard += 1
	_largest_turn_rad = 0.0
	for f: int in range(70):
		if not key.is_empty() and f == after:
			Input.action_press(key)
		await _frames(1)
	_release_all()
	return rad_to_deg(_largest_turn_rad)


## Another weapon in the middle of a swing ends the swing: no hit, no slide, and the new weapon can strike at once.
func _gate_weapon_change() -> void:
	for row: Array in [["thrust", PRIMARY, 2, 4], ["sweep", SECONDARY, 24, 3], ["full circle", SECONDARY, 54, 3], ["full circle", SECONDARY, 54, 9], ["whirl", PRIMARY, 54, 3], ["whirl", PRIMARY, 54, 9]]:
		var is_whirl: bool = row[0] == "whirl"
		_cc.equip_weapon(&"wooden_sword" if is_whirl else &"wooden_lance")
		await _place_at_dummy(4.6)
		Input.action_press(row[1])
		await _frames(int(row[2]))
		Input.action_release(row[1])
		await _frames(int(row[3]))
		_largest_turn_rad = 0.0
		_cc.equip_weapon(&"wooden_lance" if is_whirl else &"wooden_sword")
		await _frames(1)
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()
		_assert(ac.can_start_melee_attack() and not ac.is_melee_attacking(), "Taking another weapon ends a %s" % row[0])
		var speed_at_once: float = Vector2(_ex.velocity.x, _ex.velocity.z).length()
		await _frames(12)
		var speed: float = Vector2(_ex.velocity.x, _ex.velocity.z).length()
		_assert(speed_at_once <= _ex.run_speed_mps + 0.1 and speed < 0.5, "She doesn't slide on after changing the weapon in a %s (%.1f and %.1f m/s)" % [row[0], speed_at_once, speed])
		await _frames(40)
		_assert(_hits.is_empty(), "A %s that a weapon change broke off doesn't hit (%s)" % [row[0], ", ".join(_hits)])
		_assert(rad_to_deg(_largest_turn_rad) < 20.0, "Her chest turns smoothly after a weapon change in a %s (%.0f degrees in a frame)" % [row[0], rad_to_deg(_largest_turn_rad)])


## The key of the weapon that she already holds changes nothing: a swing, a stored click and a charge go on.
func _gate_same_weapon_key() -> void:
	_cc.equip_weapon(&"wooden_sword")
	await _place_at_dummy()
	var blade: Node3D = _cc.get_active_princess().get_equipped_training_weapon_node()
	await _click()
	await _frames(3)
	await _click()
	await _click(&"action_weapon_1")
	await _frames(70)
	_assert(_hits.size() == 2, "The key of the sword in her hand doesn't drop a stored click (%d hits)" % _hits.size())
	await _place_at_dummy()
	Input.action_press(PRIMARY)
	await _frames(40)
	await _click(&"action_weapon_1")
	await _frames(14)
	Input.action_release(PRIMARY)
	await _frames(70)
	_assert(_hits.size() == 1 and _hits[0].contains("ROYAL CRESCENT"), "It doesn't end a charge either (%s)" % ", ".join(_hits))
	_assert(blade == _cc.get_active_princess().get_equipped_training_weapon_node(), "She keeps the sword in her hand")


## A target that is locked but out of reach: she takes no long way to it, and it makes no blow harder that hits another one.
func _gate_out_of_reach() -> void:
	_cc.equip_weapon(&"wooden_sword")
	var there: TrainingDummyTarget3D = TrainingDummyTarget3D.new()
	_dummy.get_parent().add_child(there)
	for row: Array in [["15 m away", Vector3(0.0, 0.0, -13.5), PrincessCombatController.FAR_TARGET_STEP_M, 27], ["5 m up", Vector3(0.0, 5.0, -1.5), 0.0, 22]]:
		there.global_position = _dummy.global_position + (row[1] as Vector3)
		await _place_at_dummy(1.5)
		_ex.global_position.x = 0.9
		_cc._locked_target = there
		var from: Vector3 = _ex.global_position
		await _click()
		await _frames(50)
		var way: Vector3 = _ex.global_position - from
		var way_m: float = Vector2(way.x, way.z).length()
		_assert(way_m <= float(row[2]) + 0.1, "She goes %.2f m towards a target that is %s" % [way_m, row[0]])
		_assert(_hits.size() == 1 and _read_damage() <= int(row[3]), "Only her own way makes a blow harder, not a locked target that is %s (%s)" % [row[0], ", ".join(_hits)])
		_cc._locked_target = null
	# Below a target high up a run goes on for its last steps, and one that flies around doesn't drag her along.
	there.global_position = _dummy.global_position + Vector3(0.0, 6.0, -6.0)
	await _place_at_dummy(9.0)
	_cc._locked_target = there
	Input.action_press(&"move_forward")
	await _frames(30)
	var clicked: Vector3 = _ex.global_position
	await _click()
	await _frames(20)
	_release_all()
	_assert(clicked.distance_to(_ex.global_position) > 0.38, "A cut below a target high up doesn't stop her dead (%.2f m)" % clicked.distance_to(_ex.global_position))
	there.queue_free()
	var flyer: DynamicPatrolDummy3D = DynamicPatrolDummy3D.new()
	flyer.patrol_center_xz = Vector2(0.0, 5.0)
	flyer.patrol_radius_x_m = 3.0
	flyer.patrol_radius_z_m = 3.0
	flyer.patrol_speed_mps = 11.5
	flyer.height_sampler = func(_x: float, _z: float) -> float: return 7.0
	_dummy.get_parent().add_child(flyer)
	var dragged_m: float = 0.0
	for wait: int in [0, 23, 41]:
		await _place_at_dummy(8.0)
		await _frames(wait)
		_cc._locked_target = flyer
		var stood: Vector3 = _ex.global_position
		await _click()
		await _frames(40)
		dragged_m = maxf(dragged_m, stood.distance_to(_ex.global_position))
	_assert(dragged_m < 0.1, "A target that flies high above her doesn't drag her along (%.2f m)" % dragged_m)
	_cc._locked_target = null
	flyer.queue_free()
	await _frames(5)


## Another target stands in her way to the locked one. It stops her, so the blow gets no harder than the way she went.
func _gate_blocked_way() -> void:
	_cc.equip_weapon(&"wooden_sword")
	var there: TrainingDummyTarget3D = TrainingDummyTarget3D.new()
	_dummy.get_parent().add_child(there)
	there.global_position = _dummy.global_position + Vector3(0.0, 0.0, -5.0)
	await _place_at_dummy(1.6)
	_cc._locked_target = there
	Input.action_press(PRIMARY)
	await _frames(54)
	Input.action_release(PRIMARY)
	await _frames(60)
	_assert(_hits.size() == 1 and _read_damage() >= 53 and _read_damage() <= 75, "A target that stops her on her way takes no full run-up (%s)" % ", ".join(_hits))
	# The speed of a sprint counts all the same.
	await _place_at_dummy(9.0)
	_cc._locked_target = there
	Input.action_press(&"move_forward")
	Input.action_press(&"action_sprint_boost")
	while _ex.global_position.z - _dummy.global_position.z > 1.3:
		await _frames(1)
	await _click()
	await _frames(30)
	_release_all()
	_assert(_hits.size() == 1 and _read_damage() >= 33, "A cut out of a sprint keeps its damage when something stops her step (%s)" % ", ".join(_hits))
	_cc._locked_target = null
	there.queue_free()
	await _frames(5)


## Something stands between her and a knight who walks. It holds her up, and she must not shoot along it afterwards.
func _gate_wall_in_the_way() -> void:
	_cc.equip_weapon(&"wooden_sword")
	var standing: TrainingDummyTarget3D = _dummy
	var cam: Camera3D = _cc.camera_ref
	var cam_at: Transform3D = cam.global_transform
	standing.global_position.x = 60.0
	var knight: DynamicPatrolDummy3D = DynamicPatrolDummy3D.new()
	knight.patrol_radius_x_m = 4.8
	knight.patrol_radius_z_m = 2.4
	knight.patrol_speed_mps = 2.8
	standing.get_parent().add_child(knight)
	var wall: StaticBody3D = StaticBody3D.new()
	var box: CollisionShape3D = CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	(box.shape as BoxShape3D).size = Vector3(1.2, 2.0, 0.3)
	wall.add_child(box)
	standing.get_parent().add_child(wall)
	await _frames(3)
	var largest_m: float = 0.0
	for side_deg: float in [0.0, 90.0, 180.0]:
		for turned_deg: float in [30.0, 55.0]:
			wall.global_position = Vector3(0.0, -50.0, 0.0)
			var toward: Vector3 = await _stand_beside(knight, 3.0, side_deg)
			wall.global_transform = Transform3D(Basis(Vector3.UP, atan2(toward.x, toward.z) + deg_to_rad(turned_deg)), _ex.global_position + toward * 0.9 + Vector3.UP)
			await _click()
			knight.set_physics_process(true)
			var last: Vector3 = _ex.global_position
			for _i: int in range(45):
				await _frames(1)
				largest_m = maxf(largest_m, (_ex.global_position - last).length())
				last = _ex.global_position
	_assert(largest_m < 0.42, "A wall between her and a walking knight doesn't make her shoot along it (%.2f m in a frame)" % largest_m)
	wall.queue_free()
	knight.queue_free()
	standing.global_position.x = 0.0
	cam.global_transform = cam_at
	await _frames(5)


## A click close to the target stops her there. The speed of a run or sprint must not carry her on into it, but it still
## makes the blow harder.
func _gate_click_out_of_a_run() -> void:
	for weapon: StringName in [&"wooden_sword", &"wooden_lance"]:
		_cc.equip_weapon(weapon)
		var distances_m: Array[float] = [1.75, 1.4]
		if weapon == &"wooden_lance":
			distances_m.push_front(3.4)
		for is_sprint: bool in [false, true]:
			for from_m: float in distances_m:
				await _place_at_dummy(9.0)
				Input.action_press(&"move_forward")
				if is_sprint:
					Input.action_press(&"action_sprint_boost")
				while _ex.global_position.z - _dummy.global_position.z > from_m:
					await _frames(1)
				var clicked_m: float = _ex.global_position.z - _dummy.global_position.z
				await _click()
				var guard: int = 0
				while _hits.is_empty() and guard < 50:
					await _frames(1)
					guard += 1
				var stands_m: float = _ex.global_position.z - _dummy.global_position.z
				_assert(not _hits.is_empty() and stands_m > clicked_m - 0.32, "%s: a click %.2f m before the target out of a %s stops her (%.2f m at the hit)" % [weapon, clicked_m, "sprint" if is_sprint else "run", stands_m])
				_assert(_read_damage() >= (33 if is_sprint else 29), "%s: a blow out of a %s keeps its speed as damage (%s)" % [weapon, "sprint" if is_sprint else "run", ", ".join(_hits)])
				_release_all()
				await _frames(40)


## A knight on patrol walks on while she strikes. She steps to the place where he is when the weapon lands.
func _gate_walking_knight() -> void:
	var standing: TrainingDummyTarget3D = _dummy
	var stage: Node = _dummy.get_parent()
	var cam: Camera3D = _cc.camera_ref
	var cam_at: Transform3D = cam.global_transform
	standing.global_position.x = 60.0
	for speed: float in [2.8, 4.8]:
		var knight: DynamicPatrolDummy3D = DynamicPatrolDummy3D.new()
		knight.patrol_radius_x_m = 4.8 if speed < 4.0 else 9.5
		knight.patrol_radius_z_m = 2.4 if speed < 4.0 else 3.4
		knight.patrol_speed_mps = speed
		stage.add_child(knight)
		_dummy = knight
		await _frames(3)
		for row: Array in [["cut", &"wooden_sword", 2, 1, [2.2, 4.2]], ["cut at 240 frames a second", &"wooden_sword", 2, 4, [3.4]], ["whirl", &"wooden_sword", 54, 1, [3.4, 4.7]], ["thrust", &"wooden_lance", 2, 1, [2.4, 4.2]]]:
			_cc.equip_weapon(row[1] as StringName)
			var gaps: PackedStringArray = PackedStringArray()
			var largest_m: float = 0.0
			for from_m: float in row[4] as Array:
				for side_deg: float in [0.0, 90.0, 180.0, 270.0]:
					var gap_m: float = await _strike_walking(knight, int(row[2]), from_m, side_deg, int(row[3]))
					largest_m = maxf(largest_m, gap_m)
					gaps.append("%.2f" % gap_m)
			_assert(_least_pace > 0.4, "The knight walks before the blow (%.2f of his pace)" % _least_pace)
			_assert(largest_m < DUMMY_RADIUS_M + 0.06, "A %s meets a knight who walks at %.1f m/s, in front of him, beside and behind him (weapon %s m from his middle)" % [row[0], speed, ", ".join(gaps)])
		knight.queue_free()
		await _frames(3)
	_dummy = standing
	_dummy.global_position.x = 0.0
	cam.global_transform = cam_at
	await _frames(5)


## One blow at a knight who walks already when she strikes. `side_deg` counts from the way he goes. Returns the distance
## between the weapon and his middle when the blow lands. `frame_rate` counts the frames for each step of the physics.
func _strike_walking(knight: DynamicPatrolDummy3D, hold_frames: int, from_m: float, side_deg: float, frame_rate: int) -> float:
	await _stand_beside(knight, from_m, side_deg)
	Engine.time_scale = 1.0 / float(frame_rate)
	@warning_ignore("integer_division")
	Engine.physics_ticks_per_second = 60 / frame_rate
	# He starts to walk just before she lets the button go, so that he is still at this distance.
	var wait: int = 4
	if hold_frames > wait:
		Input.action_press(PRIMARY)
		await _frames((hold_frames - wait) * frame_rate)
	knight.set_physics_process(true)
	await _frames(wait * frame_rate)
	if hold_frames <= wait:
		Input.action_press(PRIMARY)
		await _frames(hold_frames * frame_rate)
	_least_pace = minf(_least_pace, knight.get_velocity_world().length() / knight.patrol_speed_mps)
	Input.action_release(PRIMARY)
	var guard: int = 0
	while _impacts == 0 and guard < 60 * frame_rate:
		await _frames(1)
		guard += 1
	var gap_m: float = _get_weapon_gap_now_m() if _impacts > 0 else INF
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	await _frames(40)
	return gap_m


## The full charge of the sword and the charged right button of the lance: she goes once around with the weapon, and it
## stops beside the target, not inside it.
func _gate_full_turn() -> void:
	for row: Array in [["whirl with the sword", &"wooden_sword", PRIMARY], ["full circle with the lance", &"wooden_lance", SECONDARY]]:
		_cc.equip_weapon(row[1] as StringName)
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()
		await _place_at_dummy(2.4)
		Input.action_press(row[2] as StringName)
		await _frames(54)
		Input.action_release(row[2] as StringName)
		var turned: float = 0.0
		var facing: float = _get_chest_yaw()
		var closest_m: float = INF
		for _i: int in range(90):
			await _frames(1)
			turned += angle_difference(facing, _get_chest_yaw())
			facing = _get_chest_yaw()
			if not _hits.is_empty() and (ac.get_active_melee_fraction() > 0.8 or not ac.is_melee_attacking()):
				closest_m = minf(closest_m, _get_weapon_gap_now_m())
		_assert(rad_to_deg(turned) > 330.0 and rad_to_deg(turned) < 450.0, "In a %s she goes once around (%.0f degrees)" % [row[0], rad_to_deg(turned)])
		_assert(closest_m > DUMMY_RADIUS_M + 0.05, "After a %s the weapon stays out of the target (%.2f m from its middle)" % [row[0], closest_m])


## Stops the knight and puts her beside him, looking at him with the camera behind her. Returns the way to him.
func _stand_beside(knight: DynamicPatrolDummy3D, from_m: float, side_deg: float) -> Vector3:
	knight.set_physics_process(false)
	knight._stagger_pause_sec = 0.0
	var ahead: Vector3 = -knight.global_basis.z
	ahead.y = 0.0
	var away: Vector3 = Basis(Vector3.UP, deg_to_rad(side_deg)) * ahead.normalized()
	_ex.velocity = Vector3.ZERO
	_ex.global_position = knight.global_position + away * from_m + Vector3.UP * 0.05
	_ex.look_at(knight.global_position + Vector3.UP * 0.05, Vector3.UP)
	_cc.camera_ref.look_at_from_position(_ex.global_position + away * 4.0 + Vector3.UP * 2.0, knight.global_position + Vector3.UP, Vector3.UP)
	await _frames(40)
	_reset_counters()
	return -away


func _get_chest_yaw() -> float:
	var skel: Skeleton3D = _cc.get_active_anim_controller().get_skeleton()
	var rest: Quaternion = skel.get_bone_global_rest(skel.find_bone("UpperChest")).basis.get_rotation_quaternion()
	var faces: Vector3 = _chest * rest.inverse() * Vector3.FORWARD
	return atan2(-faces.x, -faces.z)


## How far each blow and arrow tilts the target. The values are those of the game before the blows got their freeze.
func _gate_tilt() -> void:
	var tilts: Dictionary = {}
	for row: Array in [
		["arrow", &"wooden_bow", &"", 0, 36.5], ["charged arrow", &"wooden_bow", &"", 1, 39.4], ["fully charged arrow", &"wooden_bow", &"", 2, 48.5],
		["cut", &"wooden_sword", PRIMARY, 2, 31.9], ["charged cut", &"wooden_sword", PRIMARY, 24, 34.7], ["whirl", &"wooden_sword", PRIMARY, 54, 46.0],
		["heavy cut", &"wooden_sword", SECONDARY, 2, 34.0], ["thrust", &"wooden_lance", PRIMARY, 2, 32.4],
	]:
		_cc.equip_weapon(row[1] as StringName)
		await _place_at_dummy(3.2 if row[1] == &"wooden_lance" else 1.6)
		if row[1] == &"wooden_bow":
			_ex.global_position.z = 8.0
			_cc.trigger_converged_bow_shot_at_point(_dummy.global_position + Vector3(0.0, 1.2, 0.0), int(row[3]), false)
		else:
			Input.action_press(row[2] as StringName)
			await _frames(int(row[3]))
			Input.action_release(row[2] as StringName)
		var largest: float = 0.0
		for _i: int in range(90):
			await _frames(1)
			largest = maxf(largest, rad_to_deg(_dummy.get_spring_pivot().basis.y.angle_to(Vector3.UP)))
		tilts[row[0]] = largest
		_assert(largest > float(row[4]) * 0.96 and largest < 75.0, "The target tilts by %.1f degrees after this blow: %s (before: %.1f)" % [largest, row[0], float(row[4])])
		await _frames(90)
	print("  tilt of the target: %s" % str(tilts))
	_assert(float(tilts["cut"]) + 2.0 < float(tilts["charged cut"]) and float(tilts["charged cut"]) + 5.0 < float(tilts["whirl"]), "A charge tilts the target further")


## Buttons that are let go at an odd moment: after a roll or jump, or during a swing before the charge has begun.
func _gate_early_release() -> void:
	_cc.equip_weapon(&"wooden_sword")
	for move: StringName in [&"action_dodge_roll", &"action_jump_drift"]:
		for hold_frames: int in [4, 40]:
			await _place_at_dummy(3.0)
			Input.action_press(PRIMARY)
			await _frames(hold_frames)
			Input.action_press(move)
			await _frames(3)
			var ac: PrincessAnimationController = _cc.get_active_anim_controller()
			_assert(not ac.is_melee_charging() and _read_glow() < 0.01, "%s ends a charge of %d frames (glow %.2f)" % [move, hold_frames, _read_glow()])
			await _frames(20)
			Input.action_release(move)
			Input.action_release(PRIMARY)
			await _frames(70)
			# The charge stance of the long press counts as a swing.
			_assert(_swings == (1 if hold_frames > 11 else 0) and _hits.is_empty(), "Letting go of the button after %s doesn't strike (%d swings, held for %d frames before it)" % [move, _swings, hold_frames])
	# At a high frame rate a roll or a jump starts some frames after its key. Letting go in between doesn't strike either.
	Engine.physics_ticks_per_second = 15
	for move: StringName in [&"action_dodge_roll", &"action_jump_drift"]:
		await _place_at_dummy(3.0)
		Input.action_press(PRIMARY)
		await _frames(4)
		await physics_frame
		await _frames(1)
		Input.action_press(move)
		await _frames(1)
		Input.action_release(PRIMARY)
		await _frames(12)
		var ac: PrincessAnimationController = _cc.get_active_anim_controller()
		var is_moving: bool = ac.is_dodge_rolling() if move == &"action_dodge_roll" else not _ex.is_on_floor()
		Input.action_release(move)
		await _frames(70)
		_assert(is_moving and _swings == 0 and _hits.is_empty(), "Letting go of the button right after the key of %s doesn't strike (%d swings)" % [move, _swings])
	Engine.physics_ticks_per_second = 60
	# She holds the button during a swing and lets it go before the charge stance: a quick cut, and no charged one.
	await _place_at_dummy()
	await _click()
	await _frames(2)
	Input.action_press(PRIMARY)
	await _frames(12)
	Input.action_release(PRIMARY)
	await _frames(70)
	_assert(_hits.size() == 2 and not "".join(_hits).contains("SUNLIT"), "A press that ends before the charge stance gives a quick cut (%s)" % ", ".join(_hits))
	# A jump in the middle of a long step ends the step.
	await _place_at_dummy(4.6)
	await _click()
	await _frames(5)
	Input.action_press(&"action_jump_drift")
	await _frames(3)
	Input.action_release(&"action_jump_drift")
	var speed: float = Vector2(_ex.velocity.x, _ex.velocity.z).length()
	_assert(speed <= _ex.run_speed_mps + 0.1, "A jump out of a step takes no more speed along than she can run (%.1f m/s)" % speed)


## Damage from every distance and gait. The values are those of the game before the weapons got their exact steps.
func _gate_run_up_damage() -> void:
	var least: Dictionary = {
		&"wooden_sword": [[PRIMARY, 2, [22, 24, 25, 28, 29]], [PRIMARY, 54, [53, 66, 69, 85, 104]], [SECONDARY, 54, [77, 96, 100, 124, 151]]],
		&"wooden_lance": [[PRIMARY, 2, [22, 22, 22, 23, 27]], [PRIMARY, 54, [53, 53, 53, 71, 92]]],
	}
	var from: Array[float] = [1.6, 1.7, 2.2, 3.0, 4.0]
	for weapon: StringName in least:
		_cc.equip_weapon(weapon)
		for row: Array in least[weapon] as Array:
			var got: Array[int] = []
			for from_m: float in from:
				var blow: Blow = await _strike(row[0] as StringName, int(row[1]), from_m)
				got.append(_read_damage() if blow != null else 0)
			var is_enough: bool = true
			for i: int in range(from.size()):
				is_enough = is_enough and got[i] >= int((row[2] as Array)[i])
			_assert(is_enough, "%s, %s for %d frames from %s m: damage %s, at least %s" % [weapon, row[0], row[1], str(from), str(got), str(row[2])])
	# Out of a run, also right in front of the target
	_cc.equip_weapon(&"wooden_sword")
	await _place_at_dummy(6.0)
	Input.action_press(&"move_forward")
	var guard: int = 0
	while _ex.global_position.z - _dummy.global_position.z > 1.7 and guard < 120:
		await _frames(1)
		guard += 1
	await _click()
	await _frames(30)
	_release_all()
	_assert(_read_damage() >= 29, "A cut out of a run hits harder (%s)" % ", ".join(_hits))


## Path of her right hand and left foot, seen from herself, for a move that starts after `swing_frames` of a thrust.
func _record_move(move: StringName, swing_frames: int) -> PackedVector3Array:
	await _place_at_dummy(4.5)
	if swing_frames > 0:
		await _click()
		await _frames(swing_frames - 2)
	var path: PackedVector3Array = PackedVector3Array()
	Input.action_press(move)
	for f: int in range(MOVE_COMPARED_FRAMES):
		await _frames(1)
		if f == 1:
			Input.action_release(move)
		path.append(_her_xf.affine_inverse() * _weapon_xf.origin)
		path.append(_her_xf.affine_inverse() * _foot_ws)
	return path
