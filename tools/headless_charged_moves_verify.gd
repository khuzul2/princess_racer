extends SceneTree

# Headless validator for charged moves, target knockouts, slow motion, finisher cut-in, VFX, and combat sounds.
# Plays with real button input in the Proving Grounds and checks every state transition and edge case.
# Usage (fixed frame rate is required because gates count real frames):
#   godot --headless --fixed-fps 60 --script res://tools/headless_charged_moves_verify.gd
#   godot --headless --fixed-fps 60 --script res://tools/headless_charged_moves_verify.gd -- --only=dummy_light,knight

const PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"
const PRIMARY: StringName = &"action_primary_attack"
const SECONDARY: StringName = &"action_secondary_aim_heavy"
const FRAME_SEC: float = 1.0 / 60.0
## Long enough for a charged arrow and too short for a full draw
const LIGHT_ARROW_FRAMES: int = 34

var _failures: int = 0
var _checks: int = 0
var _pg: RoyalProvingGrounds = null
var _ex: OnFootExplorerController = null
var _cc: PrincessCombatController = null
var _cm: ChargedMoves3D = null
var _dummy: TrainingDummyTarget3D = null
var _dummy2: TrainingDummyTarget3D = null
var _knight: DynamicPatrolDummy3D = null
var _hits: PackedStringArray = PackedStringArray()
var _hit_positions: Array[Vector3] = []
var _arrows_released: Array[BluntPracticeArrow3D] = []
var _arrow_struck_counts: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("[headless_charged_moves_verify] FAIL: %s" % msg)


func _run() -> void:
	await process_frame
	if not await _has_fixed_frame_rate():
		printerr("[headless_charged_moves_verify] Start it with --fixed-fps 60. The gates count frames, so other results mean nothing.")
		quit(2)
		return
	var only: PackedStringArray = PackedStringArray()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7).split(",", false)

	var gates: Array[Callable] = _pick(only, [
		_gate_slow_motion,
		_gate_face,
		_gate_miss,
		_gate_dummy_light,
		_gate_dummy_full,
		_gate_dummy_waits,
		_gate_knight,
		_gate_look_after,
		_gate_knight_wall,
		_gate_full_charge_in_game,
		_gate_shake_off,
		_gate_sounds,
		_gate_arrows,
		_gate_light_arrow_after,
		_gate_joust_once,
		_gate_leaving,
	])
	_assert(not gates.is_empty(), "There is a gate with the name %s" % ", ".join(only))

	var needs_pg: bool = gates.any(func(g: Callable) -> bool: return g != _gate_slow_motion)
	if needs_pg:
		if not await _open_proving_grounds():
			printerr("[headless_charged_moves_verify] FAILED: %d of %d checks." % [_failures, _checks])
			quit(1)
			return

	for gate: Callable in gates:
		print("[gate] %s" % String(gate.get_method()).trim_prefix("_gate_"))
		if _pg != null and gate != _gate_slow_motion and gate != _gate_leaving:
			await _wait_targets_ready()
		await gate.call()

	_release_all()
	Engine.time_scale = 1.0
	paused = false
	if _pg != null and is_instance_valid(_pg):
		_pg.queue_free()
		_pg = null
		await _frames(3)

	if _failures > 0:
		printerr("[headless_charged_moves_verify] FAILED: %d of %d checks." % [_failures, _checks])
		quit(1)
		return
	print("[headless_charged_moves_verify] PASS: %d checks." % _checks)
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
		elif cand.name == &"CourtyardSparringDummy_02":
			_dummy2 = cand
		elif cand.name == &"CourtyardPatrolKnight_01":
			_knight = cand as DynamicPatrolDummy3D
	_assert(_cc != null and _cm != null and _dummy != null and _knight != null, "Proving Grounds has combat controller, charged moves, courtyard dummy and patrol knight")
	if _cc == null or _cm == null or _dummy == null or _knight == null:
		return false
	_cc.combat_hit_scored.connect(_on_hit_scored)
	_cc.arrow_released.connect(_on_arrow_released)
	_pg.camera_rig.bind_explorer(_ex, true)
	_cc.equip_weapon(&"wooden_sword")
	return true


func _on_hit_scored(pos: Vector3, head: String, _sub: String, _crit: bool) -> void:
	_hits.append(head)
	_hit_positions.append(pos)


func _on_arrow_released(a: BluntPracticeArrow3D) -> void:
	_arrows_released.append(a)
	var aid: int = a.get_instance_id()
	a.arrow_struck_target.connect(func(t: Node3D, _p: Vector3, _d: Vector3) -> void:
		var k: String = "%d:%d" % [aid, t.get_instance_id()]
		_arrow_struck_counts[k] = int(_arrow_struck_counts.get(k, 0)) + 1
	)


# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------
func _reset_counters() -> void:
	_hits.clear()
	_hit_positions.clear()
	_arrows_released.clear()
	_arrow_struck_counts.clear()


func _release_all() -> void:
	for a: StringName in [PRIMARY, SECONDARY, &"action_dodge_roll", &"action_jump_drift", &"move_forward", &"action_sprint_boost"]:
		Input.action_release(a)


func _frames(n: int) -> void:
	for _i: int in range(n):
		await process_frame


func _tier1_frames() -> int:
	return int(ceilf((PrincessCombatController.TIER_1_SEC + PrincessCombatController.TIER_2_SEC) * 0.5 * 60.0))


func _tier2_frames() -> int:
	return int(ceilf((PrincessCombatController.TIER_2_SEC + 0.14) * 60.0))


func _wait_targets_ready() -> void:
	_release_all()
	if _cc != null and _cc.is_currently_mounted() and _pg.active_racer != null:
		_pg.active_racer.request_dismount(true)
		await _frames(20)
	if _ex != null and _dummy != null:
		var away: Vector3 = _dummy.global_position + Vector3(0.0, 0.0, 3.6)
		away.y = RoyalProvingGrounds.sample_terrain_height(away.x, away.z) + 0.05
		_ex.velocity = Vector3.ZERO
		_ex.global_position = away
	for _f: int in range(600):
		var all_ready: bool = true
		for k: TargetKnockout3D in _cm._knockouts.values():
			if not k.is_ready():
				all_ready = false
				break
		if all_ready and not _cm.get_slow_motion().is_on() and not _cm.get_cut_in().is_on() and not _cc.is_hit_frozen():
			return
		await _frames(1)


func _wait_cut_in_cooldown() -> void:
	var guard: int = 0
	while _cm._since_cut_in_sec < ChargedMoves3D.CUT_IN_PAUSE_SEC + 0.05 and guard < 240:
		await _frames(1)
		guard += 1


func _place_at_target(target: Node3D, dist_m: float = PrincessCombatController.SWORD_STANDOFF_M, settle_frames: int = 4) -> void:
	_release_all()
	_ex.velocity = Vector3.ZERO
	var p: Vector3 = target.global_position + Vector3(0.0, 0.0, dist_m)
	p.y = RoyalProvingGrounds.sample_terrain_height(p.x, p.z) + 0.05
	_ex.global_position = p
	_ex.look_at(Vector3(target.global_position.x, _ex.global_position.y, target.global_position.z), Vector3.UP)
	if _pg != null:
		_pg.camera_rig._orbit_yaw_rad = _ex.global_rotation.y
	await _frames(settle_frames)
	_reset_counters()


func _hold_primary(frames_count: int) -> void:
	Input.action_press(PRIMARY)
	await _frames(frames_count)
	Input.action_release(PRIMARY)


func _distance_to_patrol_path(knight: DynamicPatrolDummy3D, pos: Vector3) -> float:
	var best_sq: float = INF
	var c_y: float = cos(knight.patrol_yaw_rad)
	var s_y: float = sin(knight.patrol_yaw_rad)
	for i: int in range(120):
		var t: float = TAU * float(i) / 120.0
		var lx: float = cos(t) * knight.patrol_radius_x_m
		var lz: float = (sin(t * 2.0) * 0.55 if knight.patrol_figure8 else sin(t)) * knight.patrol_radius_z_m
		var wx: float = knight.patrol_center_xz.x + lx * c_y - lz * s_y
		var wz: float = knight.patrol_center_xz.y + lx * s_y + lz * c_y
		var d_sq: float = Vector2(pos.x - wx, pos.z - wz).length_squared()
		if d_sq < best_sq:
			best_sq = d_sq
	return sqrt(best_sq)


func _snapshot_face(princess: PrincessCharacter) -> Dictionary:
	var morphs: Dictionary = {}
	for mi: MeshInstance3D in princess.appearance.get_mesh_instances():
		if mi == null or not is_instance_valid(mi) or mi.mesh == null:
			continue
		for m_name: String in FinisherCutIn.LOOK_MORPHS:
			var idx: int = mi.find_blend_shape_by_name(m_name)
			if idx >= 0:
				morphs["%d:%s" % [mi.get_instance_id(), m_name]] = mi.get_blend_shape_value(idx)
	var mats: Dictionary = {}
	for mat: ShaderMaterial in princess._face_mats + princess.get_stencil_brow_materials():
		mats[mat.get_instance_id()] = [
			mat.get_shader_parameter("brow_tilt"),
			mat.get_shader_parameter("brow_pos_y"),
		]
	return {"morphs": morphs, "mats": mats}


func _face_matches(a: Dictionary, b: Dictionary) -> bool:
	var ma: Dictionary = a["morphs"] as Dictionary
	var mb: Dictionary = b["morphs"] as Dictionary
	if ma.size() != mb.size():
		return false
	for k: String in ma:
		if not mb.has(k) or not is_equal_approx(float(ma[k]), float(mb[k])):
			return false
	var sa: Dictionary = a["mats"] as Dictionary
	var sb: Dictionary = b["mats"] as Dictionary
	if sa.size() != sb.size():
		return false
	for k: int in sa:
		if not sb.has(k):
			return false
		var va: Array = sa[k] as Array
		var vb: Array = sb[k] as Array
		if va[0] != vb[0] or va[1] != vb[1]:
			if not (va[0] is float and vb[0] is float and is_equal_approx(float(va[0]), float(vb[0]))):
				return false
			if not (va[1] is float and vb[1] is float and is_equal_approx(float(va[1]), float(vb[1]))):
				return false
	return true


# -----------------------------------------------------------------------------
# Gates
# -----------------------------------------------------------------------------
func _gate_dummy_light() -> void:
	var k: TargetKnockout3D = _cm.get_knockout(_dummy)
	_cc.equip_weapon(&"wooden_sword")
	await _place_at_target(_dummy)
	await _hold_primary(_tier1_frames())
	var wait_f: int = 0
	while k.get_state() != TargetKnockout3D.State.BROKEN and wait_f < 60:
		await _frames(1)
		wait_f += 1
	_assert(k.get_state() == TargetKnockout3D.State.BROKEN, "Light charge breaks dummy (state=%d after %d frames)" % [k.get_state(), wait_f])
	if k.get_state() != TargetKnockout3D.State.BROKEN:
		return

	var head_lp: TargetKnockout3D.LoosePiece = k._get_piece(&"Head")
	var shield_lp: TargetKnockout3D.LoosePiece = k._get_piece(&"Shield")
	_assert(head_lp != null and head_lp.body != null and shield_lp != null and shield_lp.body != null, "Dummy has loose Head and Shield bodies")
	var head_start: Vector3 = head_lp.attached.global_position
	var shield_start: Vector3 = shield_lp.attached.global_position
	var head_max_m: float = 0.0
	var shield_max_m: float = 0.0
	var in_group_while_broken: bool = _dummy.is_in_group(&"combat_targets")

	var broken_frames: int = 0
	while k.get_state() != TargetKnockout3D.State.READY and broken_frames < 260:
		await _frames(1)
		broken_frames += 1
		if k.get_state() == TargetKnockout3D.State.BROKEN:
			in_group_while_broken = in_group_while_broken and _dummy.is_in_group(&"combat_targets")
		head_max_m = maxf(head_max_m, head_lp.body.global_position.distance_to(head_start))
		shield_max_m = maxf(shield_max_m, shield_lp.body.global_position.distance_to(shield_start))

	var sec: float = float(broken_frames) * FRAME_SEC
	print("  dummy_light: head=%.2f m, shield=%.2f m, ready in %.2f s" % [head_max_m, shield_max_m, sec])
	_assert(head_max_m > 0.5, "Light charge throws off Head > 0.5 m (measured %.2f m)" % head_max_m)
	_assert(shield_max_m > 0.5, "Light charge throws off Shield > 0.5 m (measured %.2f m)" % shield_max_m)
	_assert(in_group_while_broken, "Dummy stays in combat_targets while broken")
	_assert(k.get_state() == TargetKnockout3D.State.READY and sec <= 4.0, "Dummy is READY within 4 s (state=%d, %.2f s)" % [k.get_state(), sec])
	_assert(k._model != null and k._model.visible, "Intact dummy model is visible when READY")


func _gate_dummy_full() -> void:
	var k: TargetKnockout3D = _cm.get_knockout(_dummy)
	_cc.equip_weapon(&"wooden_sword")
	await _place_at_target(_dummy)
	await _hold_primary(_tier2_frames())
	var wait_f: int = 0
	while k.get_state() != TargetKnockout3D.State.BURST and wait_f < 90:
		await _frames(1)
		wait_f += 1
	_assert(k.get_state() == TargetKnockout3D.State.BURST, "Full charge bursts dummy (state=%d after %d frames)" % [k.get_state(), wait_f])
	if k.get_state() != TargetKnockout3D.State.BURST:
		return

	var out_of_group: bool = not _dummy.is_in_group(&"combat_targets")
	var layers_zero: bool = not k._solid_bodies.is_empty()
	var burst_layer: int = -1
	for sb: StaticBody3D in k._solid_bodies:
		burst_layer = sb.collision_layer
		if sb.collision_layer != 0:
			layers_zero = false
	var torso_lp: TargetKnockout3D.LoosePiece = k._get_piece(&"Torso")
	var torso_hidden: bool = (torso_lp != null and not torso_lp.attached.visible) or (torso_lp == null and not k._model.visible)
	var straw_visible: bool = k._straw != null and k._straw.visible

	_assert(out_of_group, "Burst dummy is out of combat_targets (in_group=%s)" % str(_dummy.is_in_group(&"combat_targets")))
	_assert(layers_zero, "Burst dummy StaticBody3D has collision_layer 0 (layer=%d, bodies=%d)" % [burst_layer, k._solid_bodies.size()])
	_assert(torso_hidden, "Burst dummy torso is hidden")
	_assert(straw_visible, "Burst dummy straw is visible")

	var burst_frames: int = 0
	while k.get_state() != TargetKnockout3D.State.READY and burst_frames < 400:
		await _frames(1)
		burst_frames += 1

	var sec: float = float(burst_frames) * FRAME_SEC
	var layers_one: bool = not k._solid_bodies.is_empty()
	var ready_layer: int = -1
	for sb: StaticBody3D in k._solid_bodies:
		ready_layer = sb.collision_layer
		if sb.collision_layer != TargetKnockout3D.WORLD_MASK:
			layers_one = false
	var pivot_id: bool = _dummy.get_spring_pivot().transform.is_equal_approx(Transform3D.IDENTITY)
	print("  dummy_full: ready in %.2f s, layer=%d, in_group=%s" % [sec, ready_layer, str(_dummy.is_in_group(&"combat_targets"))])
	_assert(k.get_state() == TargetKnockout3D.State.READY and sec <= 6.0, "Burst dummy is READY within 6 s (state=%d, %.2f s)" % [k.get_state(), sec])
	_assert(_dummy.is_in_group(&"combat_targets"), "Reformed dummy is back in combat_targets")
	_assert(layers_one, "Reformed dummy StaticBody3D has collision_layer %d (measured %d)" % [TargetKnockout3D.WORLD_MASK, ready_layer])
	_assert(pivot_id, "Reformed dummy pivot is at identity (origin=%s)" % str(_dummy.get_spring_pivot().transform.origin))
	_assert(k._model != null and k._model.visible, "Reformed dummy intact model is visible")


func _gate_dummy_waits() -> void:
	var k: TargetKnockout3D = _cm.get_knockout(_dummy)
	k.strike(Vector3.BACK, 2, 0.0)
	await _frames(2)
	_assert(k.get_state() == TargetKnockout3D.State.BURST, "Dummy burst started (state=%d)" % k.get_state())

	# Stand right on the dummy's spot past BURST_SEC.
	var spot: Vector3 = _dummy.global_position
	spot.y = RoyalProvingGrounds.sample_terrain_height(spot.x, spot.z) + 0.05
	var hold_frames: int = int(ceilf((TargetKnockout3D.BURST_SEC + 1.0) * 60.0))
	for _i: int in range(hold_frames):
		_ex.velocity = Vector3.ZERO
		_ex.global_position = spot
		await _frames(1)
	var state_while_on_spot: int = k.get_state()
	_assert(state_while_on_spot == TargetKnockout3D.State.BURST, "Dummy does not come back while she stands on its place (state=%d after %.2f s)" % [state_while_on_spot, float(hold_frames) * FRAME_SEC])

	# Step 3 m away and wait for it to reform.
	var away: Vector3 = _dummy.global_position + Vector3(0.0, 0.0, 3.0)
	away.y = RoyalProvingGrounds.sample_terrain_height(away.x, away.z) + 0.05
	_ex.velocity = Vector3.ZERO
	_ex.global_position = away
	var max_reform_frames: int = int(ceilf((TargetKnockout3D.REFORM_SEC + TargetKnockout3D.POP_SEC + 2.0) * 60.0))
	var f: int = 0
	while k.get_state() != TargetKnockout3D.State.READY and f < max_reform_frames:
		await _frames(1)
		f += 1
	var sec: float = float(f) * FRAME_SEC
	print("  dummy_waits: held %.2f s in BURST, reformed in %.2f s after stepping 3 m away" % [float(hold_frames) * FRAME_SEC, sec])
	_assert(k.get_state() == TargetKnockout3D.State.READY, "Dummy comes back after she steps 3 m away (state=%d, %.2f s)" % [k.get_state(), sec])


func _gate_knight() -> void:
	var k: TargetKnockout3D = _cm.get_knockout(_knight)
	var push_dir: Vector3 = Vector3(1.0, 0.0, 0.0)
	var heights: Dictionary = {}
	var ways: Dictionary = {}
	var weak_kept_vel: bool = true
	var weak_dv_xz: float = 0.0

	for tier: int in [1, 2]:
		await _wait_targets_ready()
		var start_pos: Vector3 = _knight.global_position
		k.strike(push_dir, tier, 0.0)
		await _frames(2)

		var max_h: float = 0.0
		var max_way: float = 0.0
		var min_clear: float = INF
		var landings: int = 0
		var dizzy_frames: int = 0
		var total_frames: int = 2
		var tested_weak: bool = false

		while k.get_state() != TargetKnockout3D.State.READY and total_frames < 600:
			var c: Vector3 = k.get_body_center()
			var ty: float = RoyalProvingGrounds.sample_terrain_height(c.x, c.z)
			max_h = maxf(max_h, c.y - ty)
			min_clear = minf(min_clear, c.y - ty)
			if k.get_state() in [TargetKnockout3D.State.FLYING, TargetKnockout3D.State.DIZZY]:
				max_way = maxf(max_way, Vector2(c.x - start_pos.x, c.z - start_pos.z).length())
			landings = maxi(landings, k._bounces)
			if k.get_state() == TargetKnockout3D.State.DIZZY:
				dizzy_frames += 1

			# While flying from tier 2 before landing, tier 0 and tier 1 must leave velocity unchanged.
			if tier == 2 and not tested_weak and k.get_state() == TargetKnockout3D.State.FLYING and k._bounces == 0 and total_frames >= 6:
				tested_weak = true
				var vel_before: Vector3 = k.get_flight_velocity()
				k.strike(-push_dir, 0, 0.0)
				k.strike(-push_dir, 1, 0.0)
				if k._has_next:
					weak_kept_vel = false
				await _frames(1)
				total_frames += 1
				var vel_after: Vector3 = k.get_flight_velocity()
				weak_dv_xz = Vector2(vel_after.x - vel_before.x, vel_after.z - vel_before.z).length()
				if weak_dv_xz > 0.05 or absf((vel_after.y - vel_before.y) + TargetKnockout3D.GRAVITY_MPS2 * FRAME_SEC) > 0.25:
					weak_kept_vel = false
				continue

			await _frames(1)
			total_frames += 1

		var ready_sec: float = float(total_frames) * FRAME_SEC
		var dizzy_sec: float = float(dizzy_frames) * FRAME_SEC
		var path_err: float = _distance_to_patrol_path(_knight, _knight.global_position)
		heights[tier] = max_h
		ways[tier] = max_way

		var pos_ready: Vector3 = _knight.global_position
		await _frames(60)
		var patrol_move_m: float = _knight.global_position.distance_to(pos_ready)

		print("  knight tier %d: height=%.2f m, way=%.2f m, landings=%d, dizzy=%.2f s, ready=%.2f s, path_err=%.3f m, patrol_1s=%.2f m" % [
			tier, max_h, max_way, landings, dizzy_sec, ready_sec, path_err, patrol_move_m,
		])
		_assert(min_clear >= -0.05, "Knight tier %d never > 0.05 m under terrain (min clearance %.3f m)" % [tier, min_clear])
		_assert(landings >= 1, "Knight tier %d lands at least once (%d landings)" % [tier, landings])
		_assert(dizzy_sec >= TargetKnockout3D.DIZZY_SEC[tier] - 0.15, "Knight tier %d lies DIZZY (%.2f s, expected ~%.2f s)" % [tier, dizzy_sec, TargetKnockout3D.DIZZY_SEC[tier]])
		_assert(k.get_state() == TargetKnockout3D.State.READY and ready_sec <= 9.0, "Knight tier %d is READY within 9 s (state=%d, %.2f s)" % [tier, k.get_state(), ready_sec])
		_assert(path_err <= 0.3, "Knight tier %d returns within 0.3 m of patrol path (%.3f m)" % [tier, path_err])
		_assert(patrol_move_m > 0.5, "Knight tier %d patrol resumes > 0.5 m in 1 s (%.2f m)" % [tier, patrol_move_m])

	_assert(float(heights[2]) > float(heights[1]) + 0.5, "Tier 2 height (%.2f m) is clearly higher than tier 1 (%.2f m)" % [float(heights[2]), float(heights[1])])
	_assert(float(ways[2]) > float(ways[1]) + 0.5, "Tier 2 way (%.2f m) is clearly further than tier 1 (%.2f m)" % [float(ways[2]), float(ways[1])])
	_assert(weak_kept_vel, "Tier 0/1 blow while flying from tier 2 before landing leaves velocity unchanged (dv_xz=%.3f m/s)" % weak_dv_xz)


func _gate_knight_wall() -> void:
	var k: TargetKnockout3D = _cm.get_knockout(_knight)
	var push_dir: Vector3 = Vector3(1.0, 0.0, 0.0)
	var start_pos: Vector3 = _knight.global_position
	var wall_dist_m: float = 2.0
	var wall: StaticBody3D = StaticBody3D.new()
	wall.name = "TestWall"
	wall.collision_layer = TargetKnockout3D.WORLD_MASK
	wall.collision_mask = 0
	var cs: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(0.4, 8.0, 14.0)
	cs.shape = box
	wall.add_child(cs)
	_pg.add_child(wall)
	var wy: float = RoyalProvingGrounds.sample_terrain_height(start_pos.x + wall_dist_m, start_pos.z)
	wall.global_position = Vector3(start_pos.x + wall_dist_m + 0.2, wy + 3.0, start_pos.z)
	await physics_frame
	await physics_frame

	k.strike(push_dir, 2, 0.0)
	await _frames(2)
	var max_proj_m: float = -INF
	var guard: int = 0
	while k.get_state() == TargetKnockout3D.State.FLYING and guard < 300:
		var proj: float = (k.get_body_center() - start_pos).dot(push_dir)
		max_proj_m = maxf(max_proj_m, proj)
		await _frames(1)
		guard += 1
	max_proj_m = maxf(max_proj_m, (k.get_body_center() - start_pos).dot(push_dir))
	wall.queue_free()
	print("  knight_wall: max projection=%.2f m (wall at %.2f m)" % [max_proj_m, wall_dist_m])
	_assert(max_proj_m <= wall_dist_m, "Knight never gets past wall at %.2f m (max %.2f m)" % [wall_dist_m, max_proj_m])


func _gate_slow_motion() -> void:
	var sm: SlowMotion = SlowMotion.new()
	get_root().add_child(sm)
	Engine.time_scale = 1.0
	paused = false
	await _frames(1)

	# 1. Duration check: 0.4 + 0.16 = 0.56 s -> 34 frames (+/- 2).
	var expected_f: int = roundi(0.56 * 60.0)
	sm.start(0.0, 0.4, 0.16, 0.15)
	var f: int = 0
	while sm.is_on() and f < 80:
		await _frames(1)
		f += 1
	_assert(absi(f - expected_f) <= 2, "SlowMotion ends after ~%d frames (measured %d)" % [expected_f, f])
	_assert(is_equal_approx(Engine.time_scale, 1.0), "SlowMotion restores time_scale to 1.0 after finish (%.3f)" % Engine.time_scale)

	# 2. Stopped early.
	sm.start(0.0, 0.4, 0.16, 0.15)
	await _frames(5)
	var scale_mid: float = Engine.time_scale
	sm.stop()
	_assert(scale_mid < 0.5 and not sm.is_on() and is_equal_approx(Engine.time_scale, 1.0), "SlowMotion.stop() restores time_scale (mid=%.2f, after=%.3f)" % [scale_mid, Engine.time_scale])

	# 3. Freed in the middle.
	var sm_free: SlowMotion = SlowMotion.new()
	get_root().add_child(sm_free)
	sm_free.start(0.0, 0.4, 0.16, 0.15)
	await _frames(5)
	sm_free.free()
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Freeing SlowMotion in the middle restores time_scale (%.3f)" % Engine.time_scale)

	# 4. While tree is paused.
	paused = true
	await _frames(1)
	sm.start(0.0, 0.4, 0.16, 0.15)
	var fp: int = 0
	while sm.is_on() and fp < 80:
		await _frames(1)
		fp += 1
	paused = false
	_assert(absi(fp - expected_f) <= 2 and is_equal_approx(Engine.time_scale, 1.0), "SlowMotion finishes while paused (%d frames, time_scale=%.3f)" % [fp, Engine.time_scale])

	# 5. Started twice in a row.
	sm.start(0.0, 0.4, 0.16, 0.15)
	await _frames(10)
	sm.start(0.0, 0.2, 0.1, 0.2)
	var f2: int = 0
	while sm.is_on() and f2 < 60:
		await _frames(1)
		f2 += 1
	_assert(not sm.is_on() and is_equal_approx(Engine.time_scale, 1.0), "SlowMotion started twice still restores 1.0 (%.3f after %d frames)" % [Engine.time_scale, f2])

	# 6. Pre-existing Engine.time_scale = 0.5.
	Engine.time_scale = 0.5
	await _frames(1)
	sm.start(0.0, 0.2, 0.1, 0.15)
	var f3: int = 0
	while sm.is_on() and f3 < 60:
		await _frames(1)
		f3 += 1
	var restored_half: float = Engine.time_scale
	Engine.time_scale = 1.0
	_assert(is_equal_approx(restored_half, 0.5), "SlowMotion restores pre-existing time_scale 0.5 (measured %.3f)" % restored_half)

	# 7. External time_scale override in the middle.
	await _frames(1)
	sm.start(0.0, 0.4, 0.16, 0.15)
	await _frames(5)
	Engine.time_scale = 0.7
	await _frames(5)
	var kept_ext: float = Engine.time_scale
	var ext_stopped: bool = not sm.is_on()
	Engine.time_scale = 1.0
	_assert(ext_stopped and is_equal_approx(kept_ext, 0.7), "External time_scale 0.7 stays and stops SlowMotion (on=%s, scale=%.3f)" % [str(not ext_stopped), kept_ext])

	sm.queue_free()
	await _frames(2)
	print("  slow_motion: normal=%d f, paused=%d f, restored_0.5=%.2f, external=%.2f" % [f, fp, restored_half, kept_ext])


func _gate_full_charge_in_game() -> void:
	await _wait_cut_in_cooldown()
	_cc.equip_weapon(&"wooden_sword")
	await _place_at_target(_dummy)
	await _hold_primary(_tier2_frames())
	var guard: int = 0
	while _hits.is_empty() and guard < 60:
		await _frames(1)
		guard += 1
	_assert(not _hits.is_empty(), "First full charge hits dummy")
	if _hits.is_empty():
		return

	var min_scale: float = 1.0
	var saw_cut_in: bool = false
	var saw_face: bool = false
	for _i: int in range(60):
		await _frames(1)
		if not _cc.is_hit_frozen():
			min_scale = minf(min_scale, Engine.time_scale)
		if _cm.get_cut_in().is_on():
			saw_cut_in = true
			if _cm.get_cut_in()._with_face:
				saw_face = true
	var scale_after: float = Engine.time_scale
	var cut_in_after: bool = _cm.get_cut_in().is_on()
	print("  full_charge_in_game (1st): min_scale=%.2f, cut_in=%s, face=%s, at_60f_scale=%.2f, at_60f_cut_in=%s" % [
		min_scale, str(saw_cut_in), str(saw_face), scale_after, str(cut_in_after),
	])
	_assert(min_scale < 0.5, "Time slows down after freeze (min_scale=%.3f, SLOW_SCALE=%.2f)" % [min_scale, ChargedMoves3D.SLOW_SCALE])
	_assert(saw_cut_in and saw_face, "First full charge shows cut-in with close-up (on=%s, face=%s)" % [str(saw_cut_in), str(saw_face)])
	_assert(is_equal_approx(scale_after, 1.0) and not cut_in_after, "60 frames after hit time_scale is 1.0 (%.3f) and cut-in is off (%s)" % [scale_after, str(cut_in_after)])

	# Second full charge within CUT_IN_PAUSE_SEC on CourtyardPatrolKnight_01 (well outside the 1st whirl's reach).
	await _place_at_target(_knight, PrincessCombatController.SWORD_STANDOFF_M, 2)
	var ac: PrincessAnimationController = _cc.get_active_anim_controller()
	var recover_f: int = 0
	while ac != null and not ac.can_start_melee_attack() and recover_f < 20:
		await _frames(1)
		recover_f += 1
	await _hold_primary(int(ceilf((PrincessCombatController.TIER_2_SEC + 0.04) * 60.0)))
	guard = 0
	while _hits.is_empty() and guard < 60:
		await _frames(1)
		guard += 1
	var since_at_hit: float = _cm._since_cut_in_sec
	var second_face: bool = false
	var max_open: float = 0.0
	for _i: int in range(30):
		await _frames(1)
		var ci2: FinisherCutIn = _cm.get_cut_in()
		if ci2.is_on():
			if ci2._with_face:
				second_face = true
			max_open = maxf(max_open, float(ci2._mat.get_shader_parameter("open")))
	print("  full_charge_in_game (2nd): since=%.2f s (< %.2f s), hits=%d, recover=%d f, face=%s, max_open=%.2f" % [
		since_at_hit, ChargedMoves3D.CUT_IN_PAUSE_SEC, _hits.size(), recover_f, str(second_face), max_open,
	])
	_assert(not _hits.is_empty() and since_at_hit < ChargedMoves3D.CUT_IN_PAUSE_SEC, "Second full charge lands within %.1f s (%.2f s, hits=%d)" % [ChargedMoves3D.CUT_IN_PAUSE_SEC, since_at_hit, _hits.size()])
	_assert(not second_face and is_zero_approx(max_open), "Second full charge within pause shows no close-up (face=%s, open=%.2f)" % [str(second_face), max_open])


func _gate_miss() -> void:
	_cc.equip_weapon(&"wooden_sword")
	_release_all()
	var open_spot: Vector3 = Vector3(0.0, RoyalProvingGrounds.sample_terrain_height(0.0, -24.0) + 0.05, -24.0)
	_ex.velocity = Vector3.ZERO
	_ex.global_position = open_spot
	_ex.look_at(open_spot + Vector3(0.0, 0.0, -5.0), Vector3.UP)
	_pg.camera_rig._orbit_yaw_rad = _ex.global_rotation.y
	await _frames(10)
	_reset_counters()

	await _hold_primary(_tier2_frames())
	var min_scale: float = 1.0
	var max_scale: float = 1.0
	var cut_in_ever: bool = false
	var vfx_shown: bool = false
	for _i: int in range(60):
		await _frames(1)
		min_scale = minf(min_scale, Engine.time_scale)
		max_scale = maxf(max_scale, Engine.time_scale)
		cut_in_ever = cut_in_ever or _cm.get_cut_in().is_on()
		vfx_shown = vfx_shown or _cm.get_vfx().is_showing()
	print("  miss: hits=%d, scale=[%.2f, %.2f], cut_in=%s, vfx=%s" % [_hits.size(), min_scale, max_scale, str(cut_in_ever), str(vfx_shown)])
	_assert(_hits.is_empty(), "Full charge into air hits nothing (%d hits)" % _hits.size())
	_assert(is_equal_approx(min_scale, 1.0) and is_equal_approx(max_scale, 1.0), "Miss keeps time_scale at 1.0 every frame ([%.3f, %.3f])" % [min_scale, max_scale])
	_assert(not cut_in_ever, "Miss never shows cut-in")
	_assert(vfx_shown, "Miss still shows finisher VFX")


func _gate_face() -> void:
	var p: PrincessCharacter = _cc.get_active_princess()
	var cut_in: FinisherCutIn = _cm.get_cut_in()
	_assert(p != null and cut_in != null, "Princess and FinisherCutIn exist")
	if p == null or cut_in == null:
		return

	var before: Dictionary = _snapshot_face(p)
	cut_in.play(p, _dummy.global_position, 0.25, true, true)
	var played_with_face: bool = cut_in.is_on() and cut_in._with_face
	var guard: int = 0
	while cut_in.is_on() and guard < 60:
		await _frames(1)
		guard += 1
	var after_full: Dictionary = _snapshot_face(p)
	var full_ok: bool = _face_matches(before, after_full)

	var before2: Dictionary = _snapshot_face(p)
	cut_in.play(p, _dummy.global_position, 0.50, true, true)
	await _frames(6)
	var mid_on: bool = cut_in.is_on()
	cut_in.stop()
	var after_stop: Dictionary = _snapshot_face(p)
	var stop_ok: bool = _face_matches(before2, after_stop)
	print("  face: played=%s, full_restored=%s (%d frames), mid_stop_restored=%s" % [str(played_with_face), str(full_ok), guard, str(stop_ok)])
	_assert(played_with_face, "Cut-in took her face")
	_assert(full_ok, "Face morphs and brow shader params match before and after cut-in")
	_assert(mid_on and stop_ok, "Face morphs and brow shader params match after FinisherCutIn.stop() in the middle")


func _gate_shake_off() -> void:
	var sm: Node = get_root().get_node_or_null("SaveManager")
	_assert(sm != null, "SaveManager autoload exists")
	if sm == null:
		return
	var was_shake: bool = bool(sm.get("camera_shake_enabled"))
	sm.set("camera_shake_enabled", false)
	await _wait_cut_in_cooldown()
	_cc.equip_weapon(&"wooden_sword")
	await _place_at_target(_dummy)
	await _hold_primary(_tier2_frames())
	var guard: int = 0
	while _hits.is_empty() and guard < 60:
		await _frames(1)
		guard += 1
	var max_focus: float = 0.0
	var max_flash: float = 0.0
	var cut_in_on: bool = false
	for _i: int in range(60):
		await _frames(1)
		var ci: FinisherCutIn = _cm.get_cut_in()
		if ci.is_on():
			cut_in_on = true
			max_focus = maxf(max_focus, float(ci._mat.get_shader_parameter("focus")))
			max_flash = maxf(max_flash, float(ci._mat.get_shader_parameter("flash")))
	sm.set("camera_shake_enabled", was_shake)
	print("  shake_off: cut_in=%s, max_focus=%.3f, max_flash=%.3f (restored=%s)" % [str(cut_in_on), max_focus, max_flash, str(was_shake)])
	_assert(not _hits.is_empty() and cut_in_on, "Full charge landed and ran cut-in with shake off")
	_assert(is_zero_approx(max_focus) and is_zero_approx(max_flash), "Focus (%.3f) and flash (%.3f) stay 0 with camera_shake_enabled=false" % [max_focus, max_flash])


func _gate_sounds() -> void:
	var sounds: CombatSounds3D = _cm.get_sounds()
	var missing: PackedStringArray = PackedStringArray()
	for sound_name: StringName in CombatSounds3D.LEVEL_DB:
		var path: String = CombatSounds3D.FOLDER + String(sound_name) + ".mp3"
		if not ResourceLoader.exists(path) or not sounds.has_sound(sound_name):
			missing.append(String(sound_name))
	_assert(CombatSounds3D.LEVEL_DB.size() == 9 and missing.is_empty(), "All %d sounds in LEVEL_DB exist and load (missing: %s)" % [CombatSounds3D.LEVEL_DB.size(), ", ".join(missing)])

	_cc.equip_weapon(&"wooden_sword")
	var cases: Array = [
		["normal hit", 2, _dummy],
		["light charge", _tier1_frames(), _dummy],
		["full charge", _tier2_frames(), _dummy2 if _dummy2 != null else _dummy],
	]
	var counts: Dictionary = {}
	for row: Array in cases:
		sounds.stop_all()
		await _frames(4)
		var tgt: Node3D = row[2] as Node3D
		await _place_at_target(tgt)
		await _hold_primary(int(row[1]))
		var max_playing: int = 0
		var guard: int = 0
		while _hits.is_empty() and guard < 60:
			await _frames(1)
			guard += 1
			max_playing = maxi(max_playing, sounds.get_playing_count())
		for _i: int in range(6):
			await _frames(1)
			max_playing = maxi(max_playing, sounds.get_playing_count())
		counts[row[0]] = max_playing
		_assert(not _hits.is_empty() and max_playing >= 1, "Sound plays on %s (hits=%d, max_playing=%d)" % [row[0], _hits.size(), max_playing])
	print("  sounds: files=%d/9, playing=%s" % [CombatSounds3D.LEVEL_DB.size() - missing.size(), str(counts)])


func _gate_arrows() -> void:
	var k: TargetKnockout3D = _cm.get_knockout(_knight)
	_cc.equip_weapon(&"wooden_bow")
	await _place_at_target(_knight, 7.0, 6)
	_cc._locked_target = _knight
	_cc.target_lock_changed.emit(_knight)
	await _frames(4)
	_reset_counters()

	await _hold_primary(_tier2_frames())
	var guard: int = 0
	while _arrows_released.is_empty() and guard < 40:
		await _frames(1)
		guard += 1
	_assert(not _arrows_released.is_empty(), "Fully charged bow releases an arrow")
	var arrow: BluntPracticeArrow3D = _arrows_released[0] if not _arrows_released.is_empty() else null
	var hit_count: int = 0
	var flew: bool = false
	for _i: int in range(80):
		await _frames(1)
		if k.get_state() == TargetKnockout3D.State.FLYING:
			flew = true
			break
	# A full draw can meet the same target twice. The second time must change nothing.
	var struck_key: String = "%d:%d" % [arrow.get_instance_id(), _knight.get_instance_id()] if arrow != null else ""
	var struck_count: int = int(_arrow_struck_counts.get(struck_key, 0))
	var dup_ignored: bool = false
	if arrow != null and flew:
		var vel_before: Vector3 = k.get_flight_velocity()
		var slow_before: bool = _cm.get_slow_motion().is_on()
		arrow.arrow_struck_target.emit(_knight, _knight.global_position + Vector3(0.0, 1.0, 0.0), -Vector3.FORWARD)
		dup_ignored = not k._has_next and k.get_flight_velocity().is_equal_approx(vel_before) and _cm.get_slow_motion().is_on() == slow_before
	hit_count = _hits.size()

	_cc._locked_target = null
	_cc.target_lock_changed.emit(null)
	_cc.equip_weapon(&"wooden_sword")
	print("  arrows: tier=%d, flew=%s, struck_signals=%d, hit_msgs=%d, dup_ignored=%s" % [
		arrow.charge_tier if arrow != null else -1, str(flew), struck_count, hit_count, str(dup_ignored),
	])
	_assert(arrow != null and arrow.charge_tier == 2, "Arrow is fully charged (tier=%d)" % (arrow.charge_tier if arrow != null else -1))
	_assert(flew, "Fully charged arrow throws knight (state=%d)" % k.get_state())
	_assert(struck_count >= 1 and dup_ignored and hit_count == 1, "Same arrow counts one target only once (dup_ignored=%s, signals=%d, hits=%d)" % [str(dup_ignored), struck_count, hit_count])


## A light arrow stops the time for a moment, too. That must not let the full charge before it loose a second time: after
## a lance she would dash forward again.
func _gate_light_arrow_after() -> void:
	var sounds: CombatSounds3D = _cm.get_sounds()
	_cc.equip_weapon(&"wooden_lance")
	await _place_at_target(_knight, 2.0)
	await _hold_primary(_tier2_frames())
	var guard: int = 0
	while _hits.is_empty() and guard < 60:
		await _frames(1)
		guard += 1
	var dashed: bool = false
	for _i: int in range(90):
		await _frames(1)
		dashed = dashed or _ex._lunge_timer > 0.0
	var boom_sec: float = float(sounds._last_played_sec.get(&"finisher_boom", -1.0))
	_assert(not _hits.is_empty() and dashed and boom_sec > 0.0, "A full charge of the lance hits, booms and makes her dash (hits=%d, dash=%s)" % [_hits.size(), str(dashed)])

	await _wait_targets_ready()
	_cc.equip_weapon(&"wooden_bow")
	await _place_at_target(_knight, 7.0, 6)
	_cc._locked_target = _knight
	_cc.target_lock_changed.emit(_knight)
	await _frames(4)
	_reset_counters()
	await _hold_primary(LIGHT_ARROW_FRAMES)
	var stopped: bool = false
	var dashed_again: bool = false
	for _i: int in range(90):
		await _frames(1)
		stopped = stopped or _cm.get_slow_motion().is_on()
		dashed_again = dashed_again or _ex._lunge_timer > 0.0
	var tier: int = _arrows_released[0].charge_tier if not _arrows_released.is_empty() and is_instance_valid(_arrows_released[0]) else -1
	_cc._locked_target = null
	_cc.target_lock_changed.emit(null)
	_cc.equip_weapon(&"wooden_sword")
	print("  light_arrow_after: tier=%d, hits=%d, stopped=%s, dashed_again=%s" % [tier, _hits.size(), str(stopped), str(dashed_again)])
	_assert(_hits.size() == 1 and stopped, "A light arrow hits and stops the time for a moment (hits=%d, stopped=%s)" % [_hits.size(), str(stopped)])
	_assert(not dashed_again and is_equal_approx(float(sounds._last_played_sec.get(&"finisher_boom", -1.0)), boom_sec), "A light arrow doesn't let the full charge before it loose again (dash=%s)" % str(dashed_again))


func _gate_look_after() -> void:
	var k: TargetKnockout3D = _cm.get_knockout(_knight)
	await _place_at_target(_knight, 3.0, 6)
	_cc._locked_target = _knight
	_cc.target_lock_changed.emit(_knight)
	await _frames(3)
	_assert(_cc.get_locked_target() == _knight and _pg.camera_rig._combat_lock_target == _knight, "Hard lock starts on knight")

	k.strike(Vector3(1.0, 0.0, 0.0), 2, 0.0)
	await _frames(2)

	var saw_down: bool = false
	var look_point_while_down: bool = true
	var locked_always_knight: bool = true
	var guard: int = 0
	while k.get_state() != TargetKnockout3D.State.READY and guard < 600:
		if _cc.get_locked_target() != _knight:
			locked_always_knight = false
		if k.is_down():
			saw_down = true
			if _pg.camera_rig._combat_lock_target != _cm._look_point:
				look_point_while_down = false
		await _frames(1)
		guard += 1
	await _frames(2)
	var after_is_knight: bool = _pg.camera_rig._combat_lock_target == _knight
	if _cc.get_locked_target() != _knight:
		locked_always_knight = false

	_cc._locked_target = null
	_cc.target_lock_changed.emit(null)
	print("  look_after: saw_down=%s, look_point_while_down=%s, after_is_knight=%s, locked_always=%s" % [
		str(saw_down), str(look_point_while_down), str(after_is_knight), str(locked_always_knight),
	])
	_assert(saw_down and look_point_while_down, "While knight is down, camera _combat_lock_target is LookPoint")
	_assert(after_is_knight, "After knight is up, camera _combat_lock_target is knight again")
	_assert(locked_always_knight, "PrincessCombatController.get_locked_target() stays knight the whole time")


func _gate_joust_once() -> void:
	_release_all()
	_pg.whistle_and_mount_by_id(&"mount_horse")
	var m_guard: int = 0
	while not _cc.is_currently_mounted() and m_guard < 40:
		await _frames(1)
		m_guard += 1
	await _frames(8)
	_cc.equip_weapon(&"wooden_lance")

	# Hide other targets so only CourtyardPatrolKnight_01 can be hit.
	var hidden: Array[Node3D] = []
	for d: Node3D in _cc._gather_combat_targets():
		if d != _knight:
			d.visible = false
			hidden.append(d)

	var racer: RacerEntity = _pg.active_racer
	var k: TargetKnockout3D = _cm.get_knockout(_knight)
	# Approach from the open east side of the courtyard heading west (-X) toward CourtyardPatrolKnight_01.
	var yaw: float = PI * 0.5
	var start: Vector3 = _knight.global_position + Vector3(22.0, 0.0, 0.75)
	start.y = RoyalProvingGrounds.sample_terrain_height(start.x, start.z) + 0.05
	racer.velocity = Vector3.ZERO
	racer.global_position = start
	racer.global_rotation = Vector3(0.0, yaw, 0.0)
	racer.locomotion.sync_heading_from_racer()
	_pg.camera_rig.bind_racer(racer, true)
	_pg.camera_rig._orbit_yaw_rad = yaw
	await _frames(10)
	_reset_counters()

	Input.action_press(&"move_forward")
	Input.action_press(SECONDARY)
	var hit_frame: int = -1
	var mount_speed_at_hit: float = 0.0
	var knight_max_horiz_mps: float = 0.0
	var f: int = 0
	while f < 240:
		# Steer gently toward the patrolling knight's left flank until close, so the right-side lance connects cleanly.
		if hit_frame < 0:
			var to_k: Vector3 = _knight.global_position - racer.global_position
			var flat_dist: float = Vector2(to_k.x, to_k.z).length()
			if flat_dist > 3.5:
				var aim_dir: Vector3 = Vector3(to_k.x, 0.0, to_k.z).normalized()
				var side_r: Vector3 = aim_dir.cross(Vector3.UP).normalized()
				var aim_pt: Vector3 = _knight.global_position - side_r * 0.75
				var d_aim: Vector3 = aim_pt - racer.global_position
				var want_yaw: float = atan2(-d_aim.x, -d_aim.z)
				racer.global_rotation.y = want_yaw
				racer.locomotion.sync_heading_from_racer()
				_pg.camera_rig._orbit_yaw_rad = want_yaw
		await _frames(1)
		f += 1
		if hit_frame < 0 and not _hits.is_empty():
			hit_frame = f
			mount_speed_at_hit = racer.locomotion.get_forward_speed_mps()
		if hit_frame >= 0 and f == hit_frame + 10:
			Input.action_release(SECONDARY)
		if k.get_state() == TargetKnockout3D.State.FLYING:
			var fv: Vector3 = k.get_flight_velocity()
			knight_max_horiz_mps = maxf(knight_max_horiz_mps, Vector2(fv.x, fv.z).length())
		if hit_frame >= 0 and f >= hit_frame + 40:
			break

	_release_all()
	for d: Node3D in hidden:
		d.visible = true
	_cc.equip_weapon(&"wooden_sword")
	racer.request_dismount(true)
	await _frames(6)

	print("  joust_once: hits=%d, mount=%.2f m/s, knight_horiz=%.2f m/s" % [_hits.size(), mount_speed_at_hit, knight_max_horiz_mps])
	_assert(hit_frame >= 0, "Couched lance at gallop hit knight")
	_assert(_hits.size() == 1, "combat_hit_scored came once for knight (%d: %s)" % [_hits.size(), ", ".join(_hits)])
	_assert(mount_speed_at_hit > 10.0 and knight_max_horiz_mps > mount_speed_at_hit, "Knight flies faster over ground (%.2f m/s) than mount runs (%.2f m/s)" % [knight_max_horiz_mps, mount_speed_at_hit])


func _gate_leaving() -> void:
	var sm: SlowMotion = _cm.get_slow_motion()
	sm.start(0.0, 0.5, 0.2, ChargedMoves3D.SLOW_SCALE)
	await _frames(3)
	var scale_before: float = Engine.time_scale
	_pg.free()
	_pg = null
	_cc = null
	_ex = null
	_cm = null
	await _frames(1)
	var scale_after: float = Engine.time_scale
	print("  leaving: scale_before=%.3f, scale_after=%.3f" % [scale_before, scale_after])
	_assert(scale_before < 0.5, "Slow motion was running before freeing Proving Grounds (%.3f)" % scale_before)
	_assert(is_equal_approx(scale_after, 1.0), "Freeing Proving Grounds restores Engine.time_scale to 1.0 (%.3f)" % scale_after)
