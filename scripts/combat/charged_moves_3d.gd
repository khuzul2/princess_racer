class_name ChargedMoves3D
extends Node3D

## What follows a blow that has landed. A charged one makes targets fly and break. A full charge slows the time for half a
## second, shows her face, and lets loose a wave, a ring, a comet, a falling star or star arrows. Every hit has its sound.
## Damage, reach and timing of the blow itself stay in PrincessCombatController, which only tells what happened.

const SLOW_SCALE: float = 0.15
const SLOW_HOLD_SEC: float = 0.40
const SLOW_BACK_SEC: float = 0.16
## A second full charge right after the first one gets a shorter stop and no close-up.
const CUT_IN_PAUSE_SEC: float = 2.4
const SHORT_HOLD_SEC: float = 0.16
## An arrow freezes nothing by itself, so time almost stops when a charged one hits.
const ARROW_FREEZE_SEC: Array[float] = [0.0, 0.045, 0.07]
const FARTHEST_SLOW_MOTION_M: float = 48.0

const WAVE_RUN_M: float = 19.0
## From the saddle the light runs further, because the mount runs after it.
const MOUNTED_RUN_M: float = 34.0
const WHEEL_RADIUS_M: float = 8.5
const COMET_RUN_M: float = 15.0
const SHOCK_RINGS: int = 5
const ERUPTIONS: int = 8
const STAR_ARROWS: int = 16
const STAR_ARROW_RANGE_M: float = 11.0
const STAR_ARROW_TARGETS: int = 3
const DASH_M: float = 3.4
const DASH_MPS: float = 14.0
## Light that reaches another target knocks it over like a light charge, with this part of the damage.
const SWEEP_DAMAGE: float = 0.5
const TARGET_RADIUS_M: float = 0.45
## A knight in flight knocks over whom he hits, from this speed on.
const BOWLING_MPS: float = 4.0
## Who flies straight away from the camera is hidden behind her, so he flies off at least at this angle.
const LEAST_SIDE_DEG: float = 40.0
const LEAST_SIDE_MOUNTED_DEG: float = 13.0
## From far away it takes more, or he only flies from behind her head to behind her shoulder.
const LEAST_SIDE_FAR_DEG: float = 62.0
const FAR_M: float = 9.0
## Up to this angle the blow itself has no side.
const STRAIGHT_RAD: float = 0.21
## The light tells once what it did, after the message of the blow itself.
const LIGHT_MESSAGE_SEC: float = 0.9
## Part of the way per second by which the camera looks after a locked knight who flies off
const LOOK_AFTER_RATE: float = 0.7
const WARM_UP_FRAMES: int = 9
const WORLD_MASK: int = 1


class Finisher:
	extends RefCounted
	var weapon_id: StringName = &""
	var is_secondary: bool = false
	var is_mounted: bool = false
	var is_joust: bool = false
	var is_hit: bool = false
	var contact_ws: Vector3 = Vector3.ZERO
	var foot_ws: Vector3 = Vector3.ZERO
	var forward: Vector3 = Vector3.FORWARD
	var damage: float = 0.0
	var speed_mps: float = 0.0
	var arrow_dir: Vector3 = Vector3.ZERO
	var struck: Dictionary = {}


## The camera keeps a locked target in the middle, where she hides it. While a knight flies, it follows this point instead,
## which comes after him slowly. So one sees him fly out of the middle of the picture.
class LookPoint:
	extends Node3D

	func get_target_lock_world_position() -> Vector3:
		return global_position


var _controller: PrincessCombatController = null
var _camera_rig: RacerChaseCamera3D = null
var _ground: Callable = Callable()
## By the instance id of the target, and all in a row
var _knockouts: Dictionary = {}
var _all_knockouts: Array[TargetKnockout3D] = []
var _slow: SlowMotion = null
var _sprites: CombatSprites3D = null
var _sounds: CombatSounds3D = null
var _vfx: FinisherVfx3D = null
var _cut_in: FinisherCutIn = null

## Waits for the end of the freeze of its blow
var _waiting: Finisher = null
## Holds the time. Breaks loose when time runs on.
var _holding: Finisher = null
var _since_cut_in_sec: float = 100.0
var _warm_up_left: int = 0
var _light_hits: int = 0
var _light_damage: float = 0.0
var _light_from_ws: Vector3 = Vector3.ZERO
var _light_message_sec: float = 0.0
var _look_point: LookPoint = null
var _look_from_her: Vector3 = Vector3.FORWARD
var _looks_after: TargetKnockout3D = null
var _is_over: bool = false


func _init() -> void:
	process_priority = 5


func setup(controller: PrincessCombatController, camera_rig: RacerChaseCamera3D, targets: Array[TrainingDummyTarget3D], ground: Callable) -> void:
	_controller = controller
	_camera_rig = camera_rig
	_ground = ground
	_slow = SlowMotion.new()
	_slow.name = "SlowMotion"
	add_child(_slow)
	_sprites = CombatSprites3D.new()
	_sprites.name = "CombatSprites"
	add_child(_sprites)
	_sounds = CombatSounds3D.new()
	_sounds.name = "CombatSounds"
	add_child(_sounds)
	_vfx = FinisherVfx3D.new()
	_vfx.name = "FinisherVfx"
	_vfx.setup(_sprites, ground)
	_vfx.star_landed.connect(_on_star_landed)
	_vfx.star_arrow_arrived.connect(_on_star_arrow_arrived)
	add_child(_vfx)
	_cut_in = FinisherCutIn.new()
	_cut_in.name = "FinisherCutIn"
	add_child(_cut_in)
	if camera_rig != null:
		_cut_in.keep_out_of_close_up([camera_rig._crease_quad, camera_rig._ambient_particles] as Array[Node])
	_cut_in.keep_out_of_close_up(controller.get_melee_feedback().find_children("*", "VisualInstance3D", true, false))
	_look_point = LookPoint.new()
	_look_point.name = "LookPoint"
	_look_point.top_level = true
	add_child(_look_point)
	_equip_targets(targets)
	controller.melee_blow_finished.connect(_on_melee_blow_finished)
	controller.arrow_released.connect(_on_arrow_released)


func _exit_tree() -> void:
	stop()


## Ends everything at once, for the way back to the menu. The scene lives on behind the loading screen without physics,
## so nothing may fly, sound or begin there any more.
func stop() -> void:
	_is_over = true
	_waiting = null
	_holding = null
	_light_hits = 0
	_light_damage = 0.0
	if _slow != null:
		_slow.stop()
	if _cut_in != null:
		_cut_in.stop()
	if _sounds != null:
		_sounds.fall_silent()
	if _vfx != null:
		_vfx.set_process(false)
	if _sprites != null:
		_sprites.set_process(false)
	for k: TargetKnockout3D in _all_knockouts:
		k.set_process(false)


func get_knockout(target: Node3D) -> TargetKnockout3D:
	return _knockouts.get(target.get_instance_id(), null) as TargetKnockout3D


func get_slow_motion() -> SlowMotion:
	return _slow


func get_sounds() -> CombatSounds3D:
	return _sounds


func get_vfx() -> FinisherVfx3D:
	return _vfx


func get_cut_in() -> FinisherCutIn:
	return _cut_in


func _equip_targets(targets: Array[TrainingDummyTarget3D]) -> void:
	var kits: Dictionary = {}
	var bodies: Array[RID] = []
	for t: TrainingDummyTarget3D in targets:
		for n: Node in t.find_children("*", "StaticBody3D", true, false):
			bodies.append((n as StaticBody3D).get_rid())
	for t: TrainingDummyTarget3D in targets:
		var path: String = DynamicPatrolDummy3D.PATROL_KNIGHT_GLB_PATH if t is DynamicPatrolDummy3D else TrackKitBuilder.DUMMY_SCARECROW_GLB
		if not kits.has(path):
			kits[path] = BreakawayKit.load_for_model(path)
		var k: TargetKnockout3D = TargetKnockout3D.new()
		k.name = "Knockout"
		t.add_child(k)
		k.setup(t, kits[path] as BreakawayKit, _sprites, _sounds, _ground, _controller.is_hit_frozen, bodies)
		k.is_place_free = _is_place_free
		t.knockout = k
		_knockouts[t.get_instance_id()] = k
		_all_knockouts.append(k)


## A dummy doesn't come back together around her.
func _is_place_free(at: Vector3) -> bool:
	var her: Vector3 = _controller.get_carrier_world_position()
	return Vector2(her.x - at.x, her.z - at.z).length() > (2.2 if _controller.is_currently_mounted() else 1.1)


# =============================================================================
# Loading curtain
# =============================================================================

## Draws every effect for some frames behind the loading curtain, so that the first full charge doesn't stutter.
func warm_up() -> void:
	_warm_up_left = WARM_UP_FRAMES
	for k: TargetKnockout3D in _all_knockouts:
		k.prepare()
	_cut_in.warm_up(_controller.get_active_princess(), WARM_UP_FRAMES)


func _step_warm_up() -> void:
	_warm_up_left -= 1
	_vfx.clear_all()
	_sprites.clear_all()
	var cam: Camera3D = get_viewport().get_camera_3d()
	var is_last: bool = _warm_up_left <= 0 or cam == null
	for k: TargetKnockout3D in _all_knockouts:
		k.show_for_warm_up(cam, not is_last)
	if is_last:
		return
	var at: Vector3 = cam.global_transform * Vector3(0.0, -0.6, -6.0)
	var ahead: Vector3 = -cam.global_transform.basis.z
	for g: FinisherVfx3D.Glow in [
		_vfx.add_wave(at, ahead, 6.0, 0.6, &"wooden_sword", false),
		_vfx.add_ring(at, 2.0, 1.0, 1.0, &"wooden_lance"),
		_vfx.add_comet(at, cam.global_transform.basis.x, 6.0, 0.6, 2.0, &"wooden_bow"),
	]:
		g.age = g.life * 0.3
	_vfx.burst_star_arrows(at, ahead, 3, [] as Array[Node3D], &"wooden_bow")
	_vfx.add_light(at, Color.WHITE, 0.4, 5.0, 0.4)
	_sprites.add_dust(at, Vector3.ZERO, 3, 0.5)
	_sprites.add_sparkles(at, 0.5, 3, Color.WHITE)
	_sprites.add_pop_stars(at, 3, 0.3)


# =============================================================================
# What the controller tells
# =============================================================================
func _on_melee_blow_finished(blow: MeleeBlow) -> void:
	if _is_over:
		return
	var is_hit: bool = not blow.targets.is_empty()
	var tier: int = blow.charge_tier
	var her: Vector3 = _controller.get_carrier_world_position()
	if tier >= 1 and blow.clip_name != &"couched_joust":
		_sounds.play(&"whoosh_big", her + Vector3(0.0, 1.2, 0.0), -3.0 if tier >= 2 else -8.0, 0.95 if tier >= 2 else 1.12)
	if is_hit:
		_play_hit(blow.contact_ws, tier, blow.is_heavy, blow.targets[0] is DynamicPatrolDummy3D)
	for i: int in range(blow.targets.size()):
		_strike(blow.targets[i], _get_visible_push(blow.pushes[i], blow.targets[i]), tier, blow.speed_mps)
	if tier < 2:
		return
	var f: Finisher = Finisher.new()
	f.weapon_id = _controller.active_weapon_id
	f.is_secondary = blow.is_secondary
	f.is_mounted = _controller.is_currently_mounted()
	f.is_joust = blow.clip_name == &"couched_joust"
	f.is_hit = is_hit
	f.contact_ws = blow.contact_ws
	f.foot_ws = her
	f.forward = _controller.get_carrier_forward_world()
	f.damage = blow.damage
	f.speed_mps = blow.speed_mps if f.is_mounted else 0.0
	for t: Node3D in blow.targets:
		f.struck[t.get_instance_id()] = true
	if is_hit:
		_waiting = f
	else:
		_let_loose(f)


func _on_arrow_released(arrow: BluntPracticeArrow3D) -> void:
	# The dictionary keeps whom this arrow has struck.
	arrow.arrow_struck_target.connect(_on_arrow_struck_target.bind(arrow, {}))
	if arrow.charge_tier >= 2:
		_vfx.add_following_comet(arrow, Vector3(0.0, 0.0, 0.1), 0.7, 0.30, 3.4, &"wooden_bow")


func _on_arrow_struck_target(target: Node3D, hit_ws: Vector3, dir_ws: Vector3, arrow: BluntPracticeArrow3D, struck: Dictionary) -> void:
	# A full draw goes through its target and meets it a second time on the way out.
	if _is_over or struck.has(target.get_instance_id()):
		return
	var is_first: bool = struck.is_empty()
	struck[target.get_instance_id()] = true
	var tier: int = arrow.charge_tier
	_play_hit(hit_ws, tier, tier >= 1, target is DynamicPatrolDummy3D)
	_strike(target, _get_visible_push(dir_ws, target), tier, 0.0)
	if tier <= 0 or not is_first:
		return
	if tier == 1:
		var size: float = _get_far_size(hit_ws)
		_vfx.add_shock_rings(hit_ws, dir_ws, 1, 0.0, 1.0 * size, &"wooden_bow")
		_sprites.add_pop_stars(hit_ws, 6, 0.24 * size)
		if not _slow.is_on():
			_slow.start(ARROW_FREEZE_SEC[1], 0.0, 0.05, 1.0)
		return
	var f: Finisher = Finisher.new()
	f.weapon_id = &"wooden_bow"
	f.is_mounted = _controller.is_currently_mounted()
	f.is_hit = true
	f.contact_ws = hit_ws
	f.foot_ws = target.global_position
	f.forward = Vector3(dir_ws.x, 0.0, dir_ws.z).normalized()
	f.arrow_dir = dir_ws
	f.damage = arrow.base_damage
	f.struck[target.get_instance_id()] = true
	_begin(f, ARROW_FREEZE_SEC[2])


func _play_hit(at: Vector3, tier: int, is_heavy: bool, is_metal: bool) -> void:
	if is_heavy:
		_sounds.play(&"hit_heavy", at, [-7.0, -3.0, 0.0][tier], [1.10, 1.0, 0.90][tier])
	else:
		_sounds.play(&"hit_light", at, -2.0)
	if is_metal:
		_sounds.play(&"armor_clatter", at, [-14.0, -9.0, -6.0][tier], 1.15)


func _get_visible_push(push_ws: Vector3, target: Node3D) -> Vector3:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var flat: Vector3 = Vector3(push_ws.x, 0.0, push_ws.z)
	if cam == null or flat.length() < 0.01:
		return push_ws
	var view: Vector3 = target.global_position - cam.global_position
	var is_far: bool = view.length() > FAR_M
	view = Vector3(view.x, 0.0, view.z).normalized()
	var angle: float = view.signed_angle_to(flat, Vector3.UP)
	var least: float = deg_to_rad(LEAST_SIDE_FAR_DEG if is_far else (LEAST_SIDE_MOUNTED_DEG if _controller.is_currently_mounted() else LEAST_SIDE_DEG))
	if absf(angle) >= least:
		return push_ws
	var side: float = signf(angle)
	if absf(angle) < STRAIGHT_RAD:
		# To the side on which one sees him beside her, or to the one with more room
		var her: Vector3 = _controller.get_carrier_world_position() - cam.global_position
		var beside: float = Vector3(her.x, 0.0, her.z).signed_angle_to(view, Vector3.UP)
		var from: Vector3 = target.global_position
		if absf(beside) > 0.02:
			side = signf(beside)
		else:
			side = 1.0 if _get_free_way(from, view.rotated(Vector3.UP, least), 9.0) >= _get_free_way(from, view.rotated(Vector3.UP, -least), 9.0) else -1.0
	return view.rotated(Vector3.UP, side * least)


func _strike(target: Node3D, push_ws: Vector3, tier: int, speed_mps: float) -> void:
	var k: TargetKnockout3D = get_knockout(target)
	if k != null:
		k.strike(push_ws, tier, speed_mps)


# =============================================================================
# Full charge
# =============================================================================
func _process(delta: float) -> void:
	if _controller == null or _is_over:
		return
	if _warm_up_left > 0:
		_step_warm_up()
		return
	_since_cut_in_sec += SlowMotion.to_real_sec(delta)
	if _light_hits > 0:
		_light_message_sec -= SlowMotion.to_real_sec(delta)
		if _light_message_sec <= 0.0:
			_controller.combat_hit_scored.emit(_light_from_ws, "WAVE OF LIGHT! %d DMG" % int(_light_damage), "1 more target" if _light_hits == 1 else "%d more targets" % _light_hits, true)
			_light_hits = 0
			_light_damage = 0.0
	if _holding != null and not _slow.is_holding():
		_let_time_run()
	if _waiting != null and not _controller.is_hit_frozen():
		var f: Finisher = _waiting
		_waiting = null
		_begin(f, 0.0)
	_sweep()
	_bowl()
	_look_after(delta)


func _look_after(delta: float) -> void:
	if _camera_rig == null:
		return
	var locked: Node3D = _controller.get_locked_target()
	var k: TargetKnockout3D = get_knockout(locked) if locked != null else null
	var flies: bool = k != null and k.is_knight() and k.is_down()
	var her: Vector3 = _controller.get_carrier_world_position()
	if flies and k != _looks_after:
		_looks_after = k
		# It starts where the camera has looked so far, also if she locks him only now or strikes him a second time.
		_look_from_her = (locked as DynamicPatrolDummy3D).get_target_lock_world_position() - her
		_camera_rig.set_combat_lock_target(_look_point)
	elif not flies and _looks_after != null:
		_looks_after = null
		_camera_rig.set_combat_lock_target(locked)
	if _looks_after == null:
		return
	# Only the direction from her to him changes slowly, so that she can dash on without turning the picture.
	var way: Vector3 = _looks_after.get_body_center() - her
	var step: float = 1.0 - exp(-LOOK_AFTER_RATE * delta)
	var yaw: float = lerp_angle(atan2(_look_from_her.x, _look_from_her.z), atan2(way.x, way.z), step)
	var flat_m: float = maxf(2.0, Vector2(way.x, way.z).length())
	_look_from_her = Vector3(sin(yaw) * flat_m, lerpf(_look_from_her.y, way.y, step), cos(yaw) * flat_m)
	_look_point.global_position = her + _look_from_her


## Time slows down. What the charge lets loose starts now, too, but it hardly moves until time runs on.
func _begin(f: Finisher, freeze_sec: float) -> void:
	# Whoever has opened a menu in the meantime sees no slow motion behind it.
	var is_near: bool = not _controller.input_blocked and f.contact_ws.distance_to(_controller.get_carrier_world_position()) < FARTHEST_SLOW_MOTION_M
	var is_new: bool = _since_cut_in_sec >= CUT_IN_PAUSE_SEC
	_sounds.play(&"finisher_start", _get_ear(f.contact_ws), 0.0 if is_new else -5.0)
	if not is_near:
		# Another one that holds the time right now goes on holding it.
		_let_loose(f, 0.05)
		_break_loose(f)
		return
	if _holding != null:
		# An arrow that arrives while a blow still holds the time, or the other way round
		_let_time_run()
	var hold_sec: float = SLOW_HOLD_SEC if is_new else SHORT_HOLD_SEC
	if is_new:
		_since_cut_in_sec = 0.0
	var p: PrincessCharacter = _controller.get_active_princess()
	var sees_her_face: bool = is_new and p != null and not _is_first_person()
	_cut_in.play(p, f.contact_ws, freeze_sec + hold_sec, sees_her_face, _may_shake(), f.weapon_id == &"wooden_bow")
	if _cut_in.shows_her_face():
		# The label of the charge would lie over her face.
		_controller.charge_state_changed.emit(false, 0.0, 0, f.is_secondary, "")
	_let_loose(f, hold_sec + freeze_sec)
	_holding = f
	_slow.start(freeze_sec, hold_sec, SLOW_BACK_SEC, SLOW_SCALE)


## Starts the effect that belongs to the move. `star_sec` is the time that a falling star has.
func _let_loose(f: Finisher, star_sec: float = 0.24) -> void:
	var her: Vector3 = f.foot_ws
	var is_grounded: bool = her.y - _ground_y(her) < 2.5
	var tint: Color = FinisherVfx3D.get_tint(f.weapon_id)
	if f.weapon_id == &"wooden_bow":
		var others: Array[Node3D] = _find_other_targets(f)
		var size: float = _get_far_size(f.contact_ws)
		_vfx.burst_star_arrows(f.contact_ws, f.forward, STAR_ARROWS, others, f.weapon_id, size, f)
		_vfx.add_shock_rings(f.contact_ws, f.arrow_dir, 3, 0.9, 1.9 * size, f.weapon_id)
		var ring: FinisherVfx3D.Glow = _vfx.add_ring(Vector3(f.foot_ws.x, _ground_y(f.foot_ws), f.foot_ws.z), 5.2, 1.0, 0.50, f.weapon_id)
		ring.is_on_ground = true
	elif f.is_joust:
		var mount: Node3D = _controller.active_racer_ref
		# She may have got off since the blow.
		if mount != null and is_instance_valid(mount):
			_vfx.add_following_comet(mount, Vector3(0.0, 1.35, -3.6), 0.62, 1.55, 7.5, f.weapon_id)
		# She rides through one ring after the other.
		var gap_m: float = maxf(2.6, f.speed_mps * 0.15)
		_vfx.add_shock_rings(her + Vector3(0.0, 1.35, 0.0) + f.forward * 3.4, f.forward, SHOCK_RINGS, gap_m, 2.9, f.weapon_id, gap_m / maxf(6.0, f.speed_mps))
		var ring: FinisherVfx3D.Glow = _vfx.add_ring(Vector3(f.contact_ws.x, _ground_y(f.contact_ws), f.contact_ws.z), 5.5, 1.1, 0.42, f.weapon_id)
		if is_grounded:
			ring.source = f
	elif f.weapon_id == &"wooden_lance" and f.is_secondary and not f.is_mounted:
		var ring: FinisherVfx3D.Glow = _vfx.add_ring(her, WHEEL_RADIUS_M, 1.4, 0.50, f.weapon_id)
		ring.source = f
	elif f.weapon_id == &"wooden_lance":
		var from: Vector3 = _controller.get_melee_feedback().get_weapon_tip_ws(f.contact_ws)
		var comet: FinisherVfx3D.Glow = _vfx.add_comet(from + f.forward * 0.5, f.forward, _get_free_way(from, f.forward, MOUNTED_RUN_M if f.is_mounted else COMET_RUN_M), 0.95, 5.2, f.weapon_id, f.speed_mps)
		comet.source = f
		_vfx.add_shock_rings(her + Vector3(0.0, 1.15, 0.0) + f.forward * 1.3, f.forward, SHOCK_RINGS, 1.7, 2.3, f.weapon_id)
	elif f.is_secondary and not f.is_mounted:
		var at: Vector3 = f.contact_ws if f.is_hit else her + f.forward * 2.2
		at.y = _ground_y(at) + 0.2
		_vfx.drop_star(at, f.forward, star_sec, 1.0, f.weapon_id, f)
	else:
		var from: Vector3 = her + f.forward * 0.6
		if not is_grounded:
			from.y += 0.6
		var wave: FinisherVfx3D.Glow = _vfx.add_wave(from, f.forward, _get_free_way(from, f.forward, MOUNTED_RUN_M if f.is_mounted else WAVE_RUN_M), 1.25 if f.is_mounted else 1.0, f.weapon_id, is_grounded, f.speed_mps)
		wave.source = f
	_vfx.add_light(f.contact_ws + Vector3(0.0, 0.8, 0.0) - f.forward * 0.6, tint.lerp(Color.WHITE, 0.3), 1.5, 7.0, 0.42)


func _let_time_run() -> void:
	var f: Finisher = _holding
	_holding = null
	_break_loose(f)


## The hold is over: everything breaks loose at once.
func _break_loose(f: Finisher) -> void:
	_sounds.play(&"finisher_boom", _get_ear(f.contact_ws), 0.0, 1.0)
	_vfx.add_light(f.contact_ws + Vector3(0.0, 1.0, 0.0), FinisherVfx3D.get_tint(f.weapon_id).lerp(Color.WHITE, 0.3), 2.0, 9.0, 0.35)
	if _camera_rig != null:
		_camera_rig.trigger_boost_shake(0.55)
	if f.weapon_id == &"wooden_lance" and not f.is_secondary and not f.is_mounted:
		_dash(f)


## She rushes through the place where her target stood.
func _dash(f: Finisher) -> void:
	var ex: OnFootExplorerController = _controller.explorer_ref
	# If she has mounted since the blow, the dash would wait until she gets off again.
	if ex == null or not is_instance_valid(ex) or not ex.is_on_floor() or _controller.is_currently_mounted() or _controller.input_blocked:
		return
	var way: float = _get_free_way(ex.global_position + Vector3(0.0, 0.6, 0.0), f.forward, DASH_M + 0.6) - 0.6
	if way > 0.8 and absf(_ground_y(ex.global_position + f.forward * way) - ex.global_position.y) < 0.8:
		ex.apply_combat_lunge(f.forward, DASH_MPS, way / DASH_MPS)
		_vfx.add_following_comet(ex, Vector3(0.0, 1.05, -1.5), way / DASH_MPS + 0.12, 1.05, 4.2, f.weapon_id)


func _on_star_landed(at: Vector3, source: RefCounted) -> void:
	var f: Finisher = source as Finisher
	if f == null:
		return
	for g: FinisherVfx3D.Glow in _vfx.add_eruptions(at, f.forward, ERUPTIONS, 1.9, 4.2, f.weapon_id):
		g.source = f
	_vfx.add_ring(Vector3(at.x, _ground_y(at), at.z), 4.6, 0.6, 0.40, f.weapon_id)
	_sprites.add_pop_stars(at + Vector3(0.0, 0.4, 0.0), 8, 0.34)
	if not f.is_hit:
		_sounds.play(&"finisher_boom", at, -7.0, 1.08)


func _on_star_arrow_arrived(target: Node3D, at: Vector3, dir_ws: Vector3, source: RefCounted) -> void:
	var f: Finisher = source as Finisher
	var k: TargetKnockout3D = get_knockout(target)
	# The arrow that sent it may have gone on and struck this one, too.
	if f != null and k != null and k.is_there() and not k.is_down():
		_hit_by_light(f, target, at, dir_ws)


# =============================================================================
# Light and flying knights knock over others
# =============================================================================
func _sweep() -> void:
	for g: FinisherVfx3D.Glow in _vfx.get_glows():
		if g.source == null or not g.is_on:
			continue
		var f: Finisher = g.source as Finisher
		for k: TargetKnockout3D in _all_knockouts:
			var t: TrainingDummyTarget3D = k.get_target()
			var id: int = t.get_instance_id()
			if f.struck.has(id) or k.is_down() or not k.is_there() or not _vfx.has_reached(g, t.global_position, TARGET_RADIUS_M):
				continue
			f.struck[id] = true
			var push: Vector3 = g.dir if g.kind == FinisherVfx3D.Shape.WAVE else (t.global_position - f.foot_ws)
			_hit_by_light(f, t, t.global_position + Vector3(0.0, 1.0, 0.0), push)


func _hit_by_light(f: Finisher, target: Node3D, at: Vector3, push_ws: Vector3) -> void:
	var damage: float = roundf(f.damage * SWEEP_DAMAGE)
	var push: Vector3 = Vector3(push_ws.x, 0.0, push_ws.z).normalized()
	if target is TrainingDummyTarget3D:
		(target as TrainingDummyTarget3D).receive_weapon_strike(at, push, damage, 8.0, "Wave of Light", true)
	_strike(target, push, 1, 0.0)
	_play_hit(at, 1, true, target is DynamicPatrolDummy3D)
	_vfx.add_light(at, FinisherVfx3D.get_tint(f.weapon_id), 1.6, 5.0, 0.25)
	_light_from_ws = f.contact_ws
	if _light_hits == 0:
		_light_message_sec = LIGHT_MESSAGE_SEC
	_light_hits += 1
	_light_damage += damage


func _bowl() -> void:
	for k: TargetKnockout3D in _all_knockouts:
		if k.get_state() != TargetKnockout3D.State.FLYING or k.get_flight_velocity().length() < BOWLING_MPS:
			continue
		for other: TargetKnockout3D in _all_knockouts:
			if other == k or not other.is_ready():
				continue
			var way: Vector3 = other.get_target().global_position + Vector3(0.0, 1.0, 0.0) - k.get_body_center()
			if way.length() < 1.05 and way.dot(k.get_flight_velocity()) > 0.0:
				other.strike(k.get_flight_velocity(), 1, 0.0)
				_play_hit(other.get_target().global_position + Vector3(0.0, 1.0, 0.0), 1, true, true)


# =============================================================================
# Helpers
# =============================================================================
func _find_other_targets(f: Finisher) -> Array[Node3D]:
	var near: Array[Node3D] = []
	for k: TargetKnockout3D in _all_knockouts:
		var t: TrainingDummyTarget3D = k.get_target()
		if f.struck.has(t.get_instance_id()) or not k.is_ready():
			continue
		if t.global_position.distance_to(f.foot_ws) < STAR_ARROW_RANGE_M:
			near.append(t)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(f.foot_ws) < b.global_position.distance_squared_to(f.foot_ws))
	if near.size() > STAR_ARROW_TARGETS:
		near.resize(STAR_ARROW_TARGETS)
	return near


## What happens far away is drawn larger: 1 up to 6 m from the camera, at most 2.
func _get_far_size(at: Vector3) -> float:
	var cam: Camera3D = get_viewport().get_camera_3d()
	return clampf(cam.global_position.distance_to(at) / 6.0, 1.0, 2.0) if cam != null else 1.0


## Way over the ground until the next wall.
func _get_free_way(from_ws: Vector3, dir_ws: Vector3, longest_m: float) -> float:
	if not is_inside_tree() or get_world_3d() == null or get_world_3d().direct_space_state == null:
		return longest_m
	var a: Vector3 = from_ws
	a.y = maxf(from_ws.y, _ground_y(from_ws) + 0.9)
	var ignored: Array[RID] = _controller._collect_self_rids()
	for _try: int in range(6):
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(a, a + dir_ws * longest_m, WORLD_MASK, ignored)
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			return longest_m
		if hit["collider"] is StaticBody3D and not _belongs_to_target(hit["collider"] as Node):
			return maxf(1.0, a.distance_to(hit["position"] as Vector3))
		ignored.append(hit["rid"] as RID)
	return longest_m


static func _belongs_to_target(n: Node) -> bool:
	while n != null:
		if n is TrainingDummyTarget3D:
			return true
		n = n.get_parent()
	return false


func _ground_y(at: Vector3) -> float:
	return float(_ground.call(at.x, at.z)) if _ground.is_valid() else at.y


## The sound of a full charge belongs to her as much as to the target, so it comes from between them.
func _get_ear(at: Vector3) -> Vector3:
	var cam: Camera3D = get_viewport().get_camera_3d()
	return at.lerp(cam.global_position, 0.6) if cam != null else at


func _is_first_person() -> bool:
	return _camera_rig != null and _camera_rig._fp_head_hidden_princess != null


func _may_shake() -> bool:
	var sm: Node = get_node_or_null("/root/SaveManager")
	return sm == null or bool(sm.get("camera_shake_enabled"))
