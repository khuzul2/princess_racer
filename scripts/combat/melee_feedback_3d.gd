class_name MeleeFeedback3D
extends Node3D

## What a melee blow shows: the light arc along the real path of the blade, the impact where the weapon meets
## the target, and the flash and shiver of the target while the blow is frozen.
## Damage, timing and reach stay in PrincessCombatController. This node only reads the final pose of each frame.

const HIT_FLASH_SHADER: Shader = preload("res://shaders/anime_hit_flash.gdshader")

## Start and end of the striking part, in metres from the grip along the weapon.
const BLADE_SPANS: Dictionary = {
	&"wooden_sword": Vector2(0.10, 0.79),
	&"wooden_lance": Vector2(0.60, 1.96),
}

## Part of each clip in which the edge cuts, as fractions of the clip.
const SLASH_WINDOWS: Dictionary = {
	&"anim_sword_slash_1": Vector2(0.34, 0.54),
	&"anim_sword_slash_2": Vector2(0.26, 0.54),
	&"anim_sword_slash_3": Vector2(0.31, 0.505),
	&"anim_lance_sweep": Vector2(0.25, 0.66),
	&"anim_lance_tempest_wheel": Vector2(0.24, 0.95),
	&"anim_sword_whirl": Vector2(0.24, 0.95),
	&"anim_mount_sword_sweep_R": Vector2(0.24, 0.60),
	&"anim_mount_sword_sweep_L": Vector2(0.25, 0.60),
	&"anim_sky_mount_sword_strike_R": Vector2(0.30, 0.62),
	&"anim_sky_mount_sword_strike_L": Vector2(0.30, 0.62),
}

## Part of each clip in which the point drives forward.
const THRUST_WINDOWS: Dictionary = {
	&"anim_sword_heavy_lunge": Vector2(0.33, 0.56),
	&"anim_lance_thrust_combo": Vector2(0.30, 0.55),
	&"anim_lance_charge_thrust": Vector2(0.40, 0.66),
	&"anim_mount_lance_jab": Vector2(0.24, 0.55),
}

const BODY_COLORS: Array[Color] = [
	Color(1.0, 0.66, 0.24),
	Color(1.0, 0.55, 0.10),
	Color(1.0, 0.26, 0.48),
]
const TRAIL_LIFE_SEC: Array[float] = [0.15, 0.19, 0.24]
const NARROWEST_ARC_M: float = 0.45
const SWEEP_TAIL_M: float = 2.0
const WHIRL_SEC: float = 0.20
const THRUST_FADE_SEC: float = 0.13
const SPIRAL_SEC: float = 0.13
const MAX_IMPACTS_PER_BLOW: int = 4

## The light of a full charge in the saddle, a band that leans outwards like the rim of a bowl and is higher in front of
## her than behind her. So the camera sees a wide arc and not only its edge.
const WHIRL_BAND_M: float = 0.85
const WHIRL_RISE_M: float = 0.70
const WHIRL_TILT: Vector2 = Vector2(0.14, -0.52)

## Time between two samples of the lights that are not drawn by the blade itself.
const WHIRL_SAMPLE_SEC: float = 0.0055
const SPIRAL_SAMPLE_SEC: float = 0.0033

## A target that is frozen jumps to the other side after this time, but not more often than once per frame, and a
## little less far every time.
const SHIVER_STEP_SEC: float = 1.0 / 60.0
const SHIVER_FADE_PER_SEC: float = 9.0
## Slower than this, a blade doesn't show where a cut goes.
const SLOWEST_CUT_MPS: float = 0.24

const WARM_UP_FRAMES: int = 8
const WARM_UP_DISTANCE_M: float = 3.0


class Reaction:
	extends RefCounted
	var pivot: Node3D = null
	var rest: Vector3 = Vector3.ZERO
	var is_shifted: bool = false
	var axis_local: Vector3 = Vector3.RIGHT
	var amplitude_m: float = 0.02
	var age: float = 0.0
	var flash_sec: float = 0.10
	var material: ShaderMaterial = null
	var meshes: Array[MeshInstance3D] = []
	var previous_overlays: Array[Material] = []
	var energy: float = 1.0
	var side: float = 1.0
	var hold_sec: float = 0.0
	var frozen_sec: float = 0.0


class PendingImpact:
	extends RefCounted
	var target: Node3D = null
	var fallback_ws: Vector3 = Vector3.ZERO
	var strike_dir: Vector3 = Vector3.FORWARD
	var tier: int = 0
	var is_heavy: bool = false
	var is_thrust: bool = false


var _controller: PrincessCombatController = null
var _princess: PrincessCharacter = null
var _anim: PrincessAnimationController = null
var _skeleton: Skeleton3D = null
var _hand_bone: int = -1

# Weapon in the space of the wielder: grip and direction of the blade, now and one frame earlier
var _has_pose: bool = false
var _has_previous_pose: bool = false
var _grip: Vector3 = Vector3.ZERO
var _dir: Vector3 = Vector3.FORWARD
var _grip_before: Vector3 = Vector3.ZERO
var _dir_before: Vector3 = Vector3.FORWARD
var _weapon_scale: float = 1.0
var _wielder_xf: Transform3D = Transform3D.IDENTITY
var _frame_delta: float = 1.0 / 60.0
var _idle_frames: int = 0

var _trails: Array[WeaponTrail3D] = []
var _next_trail: int = 0
var _blade_trail: WeaponTrail3D = null
var _whirl_trail: WeaponTrail3D = null
var _whirl_age: float = -1.0
var _whirl_start_yaw: float = 0.0
var _whirl_sign: float = 1.0
var _whirl_reach: float = 3.0
var _spiral_trail: WeaponTrail3D = null
var _spiral_age: float = -1.0

var _swing_clip: StringName = &""
var _swing_fraction: float = 0.0
var _swing_tier: int = 0
var _was_frozen: bool = false

var _thrust_node: MeshInstance3D = null
var _thrust_mesh: ArrayMesh = null
var _thrust_mat: ShaderMaterial = null
var _thrust_strength: float = 0.0
var _thrust_tier: int = 0
var _thrust_grip: Vector3 = Vector3.ZERO
var _thrust_dir: Vector3 = Vector3.FORWARD

var _impact: MeleeImpactVfx3D = null
var _pending: Array[PendingImpact] = []
var _reactions: Array[Reaction] = []
var _warm_up_left: int = 0


func setup(controller: PrincessCombatController) -> void:
	_controller = controller


func _ready() -> void:
	for i: int in range(3):
		var trail: WeaponTrail3D = WeaponTrail3D.new()
		trail.name = "BladeTrail%d" % i
		add_child(trail)
		_trails.append(trail)
	_whirl_trail = WeaponTrail3D.new()
	_whirl_trail.name = "WhirlTrail"
	_whirl_trail.nose = 0.10
	add_child(_whirl_trail)
	_spiral_trail = WeaponTrail3D.new()
	_spiral_trail.name = "SpiralTrail"
	add_child(_spiral_trail)
	_impact = MeleeImpactVfx3D.new()
	_impact.name = "MeleeImpactVfx"
	add_child(_impact)
	_thrust_mat = ShaderMaterial.new()
	_thrust_mat.shader = MeleeImpactVfx3D.NEEDLE_SHADER
	_thrust_mat.set_shader_parameter("nose", 0.22)
	_thrust_mesh = ArrayMesh.new()
	_thrust_node = MeshInstance3D.new()
	_thrust_node.name = "ThrustFlash"
	_thrust_node.top_level = true
	_thrust_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_thrust_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_thrust_node.mesh = _thrust_mesh
	_thrust_node.visible = false
	add_child(_thrust_node)


func _exit_tree() -> void:
	_drop_princess()
	_end_all_reactions()


# =============================================================================
# Called by PrincessCombatController
# =============================================================================

## Best estimate of the contact point at the moment of the hit. The pose of this frame is not applied yet, so the
## blade is moved on by one frame.
func predict_contact_ws(target: Node3D, fallback_ws: Vector3) -> Vector3:
	if not _has_pose or target == null or not is_instance_valid(target):
		return fallback_ws
	var grip: Vector3 = _grip
	var dir: Vector3 = _dir
	if _has_previous_pose:
		grip += _grip - _grip_before
		dir = (_dir + (_dir - _dir_before)).normalized()
	return _find_contact(target, grip, dir)


## Horizontal push for the target: away from the attacker, and along the cut for a slash.
func get_push_dir_ws(away_ws: Vector3, clip_name: StringName) -> Vector3:
	var away: Vector3 = Vector3(away_ws.x, 0.0, away_ws.z)
	away = away.normalized() if away.length_squared() > 1e-6 else Vector3.FORWARD
	if not SLASH_WINDOWS.has(clip_name):
		return away
	var cut: Vector3 = _get_cut_dir_ws(false)
	cut.y = 0.0
	if cut.length_squared() < 0.04:
		return away
	var push: Vector3 = away * 0.65 + cut.normalized() * 0.75
	return push.normalized() if push.length_squared() > 1e-4 else away


## Reports a blow that landed. The effects start with the pose of this frame.
func report_blow(targets: Array[Node3D], fallback_ws: Vector3, strike_dir_ws: Vector3, tier: int, is_heavy: bool, clip_name: StringName) -> void:
	var is_thrust: bool = not SLASH_WINDOWS.has(clip_name)
	for target: Node3D in targets:
		if _pending.size() >= MAX_IMPACTS_PER_BLOW:
			break
		var p: PendingImpact = PendingImpact.new()
		p.target = target
		p.fallback_ws = fallback_ws
		p.strike_dir = strike_dir_ws
		p.tier = tier
		p.is_heavy = is_heavy
		p.is_thrust = is_thrust
		_pending.append(p)


## Light along the weapon without a swing, for the couched lance that runs into its target.
func flash_thrust(tier: int) -> void:
	if not _has_pose:
		return
	_thrust_strength = 1.0
	_thrust_tier = clampi(tier, 0, 2)
	_thrust_grip = _grip
	_thrust_dir = _dir


## Draws every effect for some frames, so that the first blow does not have to wait until the graphics card has prepared
## the shaders. The scene calls it behind its loading curtain.
func warm_up(targets: Array[Node3D]) -> void:
	_warm_up_left = WARM_UP_FRAMES
	for target: Node3D in targets:
		_begin_reaction(target, target.global_position, Vector3.RIGHT, 0, false)


## The first frames after loading are long, so nothing gets older here. The effects follow the camera, which looks
## around behind the curtain.
func _step_warm_up() -> void:
	_warm_up_left -= 1
	_impact.clear_all()
	_spiral_trail.clear_stroke()
	if _warm_up_left <= 0:
		_end_all_reactions()
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var view: Transform3D = cam.global_transform.orthonormalized().translated_local(Vector3(0.0, 0.0, -WARM_UP_DISTANCE_M))
	_impact.spawn_impact(view.origin, view.basis.z, view.basis.x, 2, true, false, MeleeImpactVfx3D.TargetKind.STRAW)
	_impact.rebuild(cam)
	_spiral_trail.begin_stroke(0.10, 0.40, 1.0, BODY_COLORS[0], 1.0, 1.0, 0.10)
	_spiral_trail.add_sample(Vector3.ZERO, Vector3.RIGHT, 1.0)
	_spiral_trail.add_sample(Vector3.ZERO, Vector3.UP, 1.0)
	_spiral_trail.rebuild(view)


func is_showing() -> bool:
	if _impact.is_alive() or _thrust_strength > 0.0:
		return true
	for trail: WeaponTrail3D in _trails:
		if trail.is_alive():
			return true
	return _whirl_trail.is_alive() or _spiral_trail.is_alive()


func get_active_trail() -> WeaponTrail3D:
	return _blade_trail


## Where the weapon ends now. The pose is the one of the last frame, carried on with the mount.
func get_weapon_tip_ws(fallback_ws: Vector3) -> Vector3:
	if not _has_pose or _princess == null or not is_instance_valid(_princess):
		return fallback_ws
	return Transform3D(_princess.global_basis.orthonormalized(), _princess.global_position) * (_grip + _dir * _get_blade_span().y)


## Size of the weapon in her hand. It grows and shrinks with her body height.
func get_weapon_scale() -> float:
	return _weapon_scale


# =============================================================================
# Frame
# =============================================================================
func _process(delta: float) -> void:
	if _controller == null:
		return
	_frame_delta = maxf(delta, 0.0005)
	_bind_active_princess()
	if _warm_up_left > 0:
		_step_warm_up()
		return
	var is_frozen: bool = _controller.is_hit_frozen()
	if not is_frozen:
		for trail: WeaponTrail3D in _trails:
			trail.advance(delta)
		_whirl_trail.advance(delta)
		_spiral_trail.advance(delta)
		if _thrust_strength > 0.0:
			_thrust_strength = maxf(0.0, _thrust_strength - delta / THRUST_FADE_SEC)
	_impact.advance(delta, is_frozen)
	_step_reactions(delta, is_frozen)
	_idle_frames += 1
	if _idle_frames > 2:
		# No pose came in (the princess is hidden or gone): finish what is still showing.
		_resolve_pending_impacts()
		_rebuild_effects()


func _on_skeleton_updated() -> void:
	if _controller == null or _princess == null or not is_instance_valid(_princess) or _warm_up_left > 0:
		return
	_idle_frames = 0
	if not _read_weapon_pose():
		_finish_swing()
		_resolve_pending_impacts()
		_rebuild_effects()
		return
	_step_swing(_controller.is_hit_frozen())
	_resolve_pending_impacts()
	_rebuild_effects()


func _bind_active_princess() -> void:
	var p: PrincessCharacter = _controller.get_active_princess()
	if p != null and not is_instance_valid(p):
		p = null
	var ac: PrincessAnimationController = p.get_animation_controller() if p != null else null
	var skel: Skeleton3D = ac.get_skeleton() if (ac != null and is_instance_valid(ac)) else null
	if p == _princess and ac == _anim and skel == _skeleton and (skel == null or is_instance_valid(skel)):
		return
	_drop_princess()
	if p == null or ac == null or skel == null:
		return
	_princess = p
	_anim = ac
	_skeleton = skel
	_hand_bone = skel.find_bone("RightHand")
	skel.skeleton_updated.connect(_on_skeleton_updated)


func _drop_princess() -> void:
	if _skeleton != null and is_instance_valid(_skeleton) and _skeleton.skeleton_updated.is_connected(_on_skeleton_updated):
		_skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
	_princess = null
	_anim = null
	_skeleton = null
	_hand_bone = -1
	_has_pose = false
	_has_previous_pose = false
	_finish_swing()


## The attachment nodes follow one step later than the skeleton, so the pose is taken from the bone itself.
func _read_weapon_pose() -> bool:
	var weapon: Node3D = _princess.get_equipped_training_weapon_node()
	if weapon == null or not is_instance_valid(weapon) or _hand_bone < 0 or not BLADE_SPANS.has(_princess.get_equipped_training_weapon_id()):
		_has_pose = false
		_has_previous_pose = false
		return false
	var root_xf: Transform3D = _princess.global_transform
	_wielder_xf = Transform3D(root_xf.basis.orthonormalized(), root_xf.origin)
	var weapon_xf: Transform3D = _skeleton.global_transform * _skeleton.get_bone_global_pose(_hand_bone) * weapon.transform
	var local_xf: Transform3D = _wielder_xf.affine_inverse() * weapon_xf
	_has_previous_pose = _has_pose
	_grip_before = _grip
	_dir_before = _dir
	_grip = local_xf.origin
	_dir = local_xf.basis.y.normalized()
	_weapon_scale = local_xf.basis.y.length()
	_has_pose = true
	return true


## Start and end of the striking part of the weapon in her hand.
func _get_blade_span() -> Vector2:
	return (BLADE_SPANS.get(_controller.active_weapon_id, BLADE_SPANS[&"wooden_sword"]) as Vector2) * _weapon_scale


# =============================================================================
# Arc of the blade, whirl and thrust
# =============================================================================
func _step_swing(is_frozen: bool) -> void:
	var clip: StringName = _anim.get_active_melee_clip()
	var fraction: float = _anim.get_active_melee_fraction()
	if clip != _swing_clip or fraction < _swing_fraction - 0.02:
		_finish_swing()
		_swing_clip = clip
		_swing_tier = clampi(_anim.last_melee_charge_tier, 0, 2)
	_swing_fraction = fraction
	# The weapon still moves in the frame of the hit, so that the arc ends at the blade while both stand still.
	var stands_still: bool = is_frozen and _was_frozen
	_was_frozen = is_frozen
	if clip.is_empty() or stands_still or not _has_previous_pose:
		return
	var span: Vector2 = _get_blade_span()
	var tip_speed: float = ((_grip + _dir * span.y) - (_grip_before + _dir_before * span.y)).length() / _frame_delta
	if SLASH_WINDOWS.has(clip):
		var cut: Vector2 = SLASH_WINDOWS[clip]
		if fraction >= cut.x and fraction <= cut.y:
			if _blade_trail == null:
				_begin_blade_trail(span)
			_blade_trail.add_sample(_grip, _dir, smoothstep(4.0, 17.0, tip_speed))
		else:
			_blade_trail = null
	elif THRUST_WINDOWS.has(clip):
		var push: Vector2 = THRUST_WINDOWS[clip]
		if fraction >= push.x and fraction <= push.y:
			if _swing_tier >= 2 and _spiral_age < 0.0 and _controller.active_weapon_id == &"wooden_lance":
				_begin_spiral()
			_thrust_strength = maxf(_thrust_strength, smoothstep(1.5, 8.0, tip_speed))
			_thrust_tier = _swing_tier
			_thrust_grip = _grip
			_thrust_dir = _dir
	if _whirl_age >= 0.0:
		_step_whirl()
	if _spiral_age >= 0.0:
		_step_spiral(span)


func _finish_swing() -> void:
	_blade_trail = null
	_whirl_age = -1.0
	_spiral_age = -1.0
	_swing_clip = &""
	_swing_fraction = 0.0


func _begin_blade_trail(span: Vector2) -> void:
	_blade_trail = _trails[_next_trail]
	_next_trail = (_next_trail + 1) % _trails.size()
	# The camera looks into the wide circle of a sweep anyway.
	var is_sweep: bool = LanceAttackPose.is_sweep(_swing_clip)
	_blade_trail.narrowest_m = 0.0 if is_sweep else NARROWEST_ARC_M
	_blade_trail.tail_m = SWEEP_TAIL_M if is_sweep else 0.0
	var extra_m: float = [0.30, 0.55, 0.90][_swing_tier]
	if is_sweep:
		extra_m += 0.45
	if _controller.is_currently_mounted():
		extra_m += 0.85
	_blade_trail.begin_stroke(
		span.x,
		span.y + extra_m,
		TRAIL_LIFE_SEC[_swing_tier],
		BODY_COLORS[_swing_tier],
		[1.30, 1.45, 1.55][_swing_tier],
		[2.4, 2.9, 3.4][_swing_tier],
		0.20,
		0.84,
		(span.y - span.x) / (span.y + extra_m - span.x)
	)
	# On foot she goes round with her weapon. In the saddle she can't, so the light does it alone.
	if _controller.is_whirl_attack(_swing_tier, _anim.last_melee_is_secondary) and not LanceAttackPose.is_full_turn(_swing_clip):
		_begin_whirl()


## The full charge in the saddle hits all around her, so its light runs once around at the real reach.
func _begin_whirl() -> void:
	var reach: float = _controller.get_melee_reach_m(_controller.active_weapon_id == &"wooden_lance", _anim.last_melee_is_secondary, true, _swing_tier)
	_whirl_age = 0.0
	_whirl_start_yaw = atan2(_dir.x, _dir.z)
	var before: float = atan2(_dir_before.x, _dir_before.z)
	_whirl_sign = 1.0 if angle_difference(before, _whirl_start_yaw) >= 0.0 else -1.0
	_whirl_reach = reach
	_whirl_trail.begin_stroke(0.0, Vector2(WHIRL_BAND_M, WHIRL_RISE_M).length(), 0.27, BODY_COLORS[_swing_tier], 1.55, 3.0, 0.10, 0.90)
	_add_whirl_sample(0.0, _frame_delta)


func _step_whirl() -> void:
	var before: float = _whirl_age
	_whirl_age += _frame_delta
	var steps: int = maxi(1, roundi(_frame_delta / WHIRL_SAMPLE_SEC))
	for i: int in range(1, steps + 1):
		var t: float = lerpf(before, _whirl_age, float(i) / float(steps))
		_add_whirl_sample(minf(t, WHIRL_SEC), _whirl_age - minf(t, WHIRL_SEC))
		if t >= WHIRL_SEC:
			_whirl_age = -1.0
			return


func _add_whirl_sample(t: float, back_sec: float) -> void:
	var u: float = t / WHIRL_SEC
	var yaw: float = _whirl_start_yaw + _whirl_sign * TAU * 1.02 * (1.0 - pow(1.0 - u, 1.5))
	var out: Vector3 = Vector3(sin(yaw), 0.0, cos(yaw))
	var foot: Vector3 = out * (_whirl_reach - WHIRL_BAND_M) + Vector3.UP * (0.68 + WHIRL_TILT.dot(Vector2(out.x, out.z)))
	var strength: float = smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.86, 1.0, u))
	_whirl_trail.add_sample(foot, out * WHIRL_BAND_M + Vector3.UP * WHIRL_RISE_M, strength, back_sec)


## Light that winds around the lance of a full-charge thrust.
func _begin_spiral() -> void:
	_spiral_age = 0.0
	_spiral_trail.begin_stroke(0.13, 0.40, 0.20, BODY_COLORS[2], 1.4, 3.2, 0.10)


func _step_spiral(span: Vector2) -> void:
	var before: float = _spiral_age
	_spiral_age += _frame_delta
	var side: Vector3 = _dir.cross(Vector3.UP).normalized() if absf(_dir.y) < 0.95 else Vector3.RIGHT
	var steps: int = maxi(1, roundi(_frame_delta / SPIRAL_SAMPLE_SEC))
	for i: int in range(1, steps + 1):
		var t: float = lerpf(before, _spiral_age, float(i) / float(steps))
		var u: float = minf(t / SPIRAL_SEC, 1.0)
		var hub: Vector3 = _grip + _dir * lerpf(span.x, span.y + 1.05, u)
		var dir: Vector3 = Basis(_dir, u * TAU * 2.4) * side
		_spiral_trail.add_sample(hub, dir, smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.82, 1.0, u)), _spiral_age - t)
		if t >= SPIRAL_SEC:
			_spiral_age = -1.0
			return


# =============================================================================
# Impact and target
# =============================================================================
func _resolve_pending_impacts() -> void:
	if _pending.is_empty():
		return
	var amount: float = 1.0 / sqrt(float(_pending.size()))
	for p: PendingImpact in _pending:
		if p.target == null or not is_instance_valid(p.target) or not p.target.is_inside_tree():
			continue
		var contact: Vector3 = _find_contact(p.target, _grip, _dir) if _has_pose else p.fallback_ws
		var cut: Vector3 = _get_cut_dir_ws(p.is_thrust) if _has_previous_pose else p.strike_dir
		if cut.length_squared() < 0.01:
			cut = p.strike_dir
		var out_dir: Vector3 = _wielder_xf.origin + Vector3(0.0, 1.1, 0.0) - contact if _has_pose else -p.strike_dir
		out_dir.y *= 0.4
		_impact.spawn_impact(contact, out_dir, cut, p.tier, p.is_heavy, p.is_thrust, _get_target_kind(p.target), amount)
		_begin_reaction(p.target, contact, cut, p.tier, p.is_heavy)
	_pending.clear()


## Direction in which the outer part of the blade moves, or the weapon points for a thrust.
func _get_cut_dir_ws(is_thrust: bool) -> Vector3:
	if not _has_pose:
		return Vector3.ZERO
	if is_thrust or not _has_previous_pose:
		return _wielder_xf.basis * _dir
	var tip_m: float = _get_blade_span().y
	var moved: Vector3 = (_grip + _dir * tip_m) - (_grip_before + _dir_before * tip_m)
	return (_wielder_xf.basis * moved).normalized() if moved.length() > SLOWEST_CUT_MPS * _frame_delta else Vector3.ZERO


## Point on the surface of the target that faces the attacker, on the side from which the blade comes.
func _find_contact(target: Node3D, grip: Vector3, dir: Vector3) -> Vector3:
	var span: Vector2 = _get_blade_span()
	var blade_a: Vector3 = _wielder_xf * (grip + dir * span.x)
	var blade_b: Vector3 = _wielder_xf * (grip + dir * span.y)
	var core_a: Vector3 = target.global_position + Vector3(0.0, 0.50, 0.0)
	var core_b: Vector3 = target.global_position + Vector3(0.0, 1.70, 0.0)
	var radius: float = get_target_radius_m(target)
	if target.has_method("is_aerial_target") and target.has_method("get_target_lock_world_position"):
		var c: Vector3 = target.call("get_target_lock_world_position") as Vector3
		core_a = c - Vector3(0.0, 0.30, 0.0)
		core_b = c + Vector3(0.0, 0.30, 0.0)
	elif target is ArcheryBullseyeTarget3D:
		var b: Vector3 = (target as ArcheryBullseyeTarget3D).get_bullseye_center_world()
		core_a = b - Vector3(0.0, 0.35, 0.0)
		core_b = b + Vector3(0.0, 0.35, 0.0)
	var pair: PackedVector3Array = Geometry3D.get_closest_points_between_segments(blade_a, blade_b, core_a, core_b)
	var on_blade: Vector3 = pair[0]
	var on_core: Vector3 = pair[1]
	var to_attacker: Vector3 = _wielder_xf.origin - on_core
	to_attacker.y = 0.0
	to_attacker = to_attacker.normalized() if to_attacker.length_squared() > 1e-6 else Vector3.BACK
	var to_blade: Vector3 = on_blade - on_core
	to_blade.y = 0.0
	var side: Vector3 = to_attacker * 0.75 + to_blade.limit_length(radius) / radius
	side = side.normalized() if side.length_squared() > 1e-4 else to_attacker
	var contact: Vector3 = on_core + side * radius
	contact.y = clampf(lerpf(on_core.y, on_blade.y, 0.6), core_a.y - 0.1, core_b.y + 0.1)
	return contact


## Distance from the middle of a target to its surface.
static func get_target_radius_m(target: Node3D) -> float:
	if target.has_method("is_aerial_target"):
		return 0.55
	return 0.22 if target is ArcheryBullseyeTarget3D else 0.30


static func _get_target_kind(target: Node3D) -> int:
	if target is DynamicPatrolDummy3D:
		return MeleeImpactVfx3D.TargetKind.METAL
	if target.has_method("is_aerial_target"):
		return MeleeImpactVfx3D.TargetKind.WOOD
	return MeleeImpactVfx3D.TargetKind.STRAW


static func _get_target_pivot(target: Node3D) -> Node3D:
	if target.has_method("get_spring_pivot"):
		return target.call("get_spring_pivot") as Node3D
	if target.has_method("get_target_attach_pivot"):
		return target.call("get_target_attach_pivot") as Node3D
	return null


func _begin_reaction(target: Node3D, contact: Vector3, cut: Vector3, tier: int, is_heavy: bool) -> void:
	var pivot: Node3D = _get_target_pivot(target)
	if pivot == null or pivot == target:
		return
	for old: Reaction in _reactions:
		if old.pivot == pivot:
			_end_reaction(old)
			_reactions.erase(old)
			break
	var r: Reaction = Reaction.new()
	r.pivot = pivot
	var parent: Node3D = pivot.get_parent_node_3d()
	var flat: Vector3 = Vector3(cut.x, 0.0, cut.z)
	if flat.length_squared() < 0.01:
		flat = Vector3.RIGHT
	r.axis_local = (parent.global_transform.basis.inverse() * flat.normalized()).normalized() if parent != null else flat.normalized()
	r.axis_local.y = 0.0
	r.amplitude_m = [0.020, 0.028, 0.040][clampi(tier, 0, 2)] + (0.006 if is_heavy else 0.0)
	r.flash_sec = [0.055, 0.070, 0.090][clampi(tier, 0, 2)]
	r.energy = [0.55, 0.80, 1.15][clampi(tier, 0, 2)]
	r.material = ShaderMaterial.new()
	r.material.shader = HIT_FLASH_SHADER
	r.material.set_shader_parameter("flash_color", MeleeImpactVfx3D.TINTS[clampi(tier, 0, 2)].lerp(Color.WHITE, 0.55))
	r.material.set_shader_parameter("contact_ws", contact)
	r.material.set_shader_parameter("strength", r.energy)
	for n: Node in pivot.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		r.meshes.append(mi)
		r.previous_overlays.append(mi.material_overlay)
		mi.material_overlay = r.material
	_reactions.append(r)


func _step_reactions(delta: float, is_frozen: bool) -> void:
	for i: int in range(_reactions.size() - 1, -1, -1):
		var r: Reaction = _reactions[i]
		if r.pivot == null or not is_instance_valid(r.pivot):
			_reactions.remove_at(i)
			continue
		# A target that has already been let go stays calm when the next blow freezes another one.
		if is_frozen and r.age <= 0.0:
			if not r.is_shifted:
				r.rest = r.pivot.position
				r.is_shifted = true
			r.hold_sec -= delta
			if r.hold_sec <= 0.001:
				r.pivot.position = r.rest + r.axis_local * r.side * r.amplitude_m * exp(-SHIVER_FADE_PER_SEC * r.frozen_sec)
				r.side = -r.side
				r.hold_sec = maxf(0.0, r.hold_sec + SHIVER_STEP_SEC)
			r.frozen_sec += delta
		else:
			_put_back(r)
			r.age += delta
		var k: float = clampf(1.0 - r.age / r.flash_sec, 0.0, 1.0)
		r.material.set_shader_parameter("strength", r.energy * k * k)
		if r.age >= r.flash_sec:
			_end_reaction(r)
			_reactions.remove_at(i)


func _put_back(r: Reaction) -> void:
	if r.is_shifted and r.pivot != null and is_instance_valid(r.pivot):
		r.pivot.position = r.rest
	r.is_shifted = false


func _end_reaction(r: Reaction) -> void:
	_put_back(r)
	for i: int in range(r.meshes.size()):
		var mi: MeshInstance3D = r.meshes[i]
		if mi != null and is_instance_valid(mi) and mi.material_overlay == r.material:
			mi.material_overlay = r.previous_overlays[i]


func _end_all_reactions() -> void:
	for r: Reaction in _reactions:
		_end_reaction(r)
	_reactions.clear()


# =============================================================================
# Drawing
# =============================================================================
func _rebuild_effects() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	for trail: WeaponTrail3D in _trails:
		trail.rebuild(_wielder_xf, cam)
	_whirl_trail.rebuild(_wielder_xf)
	_spiral_trail.rebuild(_wielder_xf)
	_impact.rebuild(cam)
	_rebuild_thrust(cam)


func _rebuild_thrust(cam: Camera3D) -> void:
	if _thrust_strength <= 0.01 or cam == null:
		if _thrust_node.visible:
			_thrust_mesh.clear_surfaces()
			_thrust_node.visible = false
		return
	var span: Vector2 = _get_blade_span()
	var s: float = _thrust_strength
	var reach: float = [0.30, 0.70, 1.25][_thrust_tier]
	var grip: Vector3 = _wielder_xf * _thrust_grip
	var dir: Vector3 = (_wielder_xf.basis * _thrust_dir).normalized()
	var tip: Vector3 = grip + dir * span.y
	var to_cam: Vector3 = (cam.global_position - tip).normalized()
	var side: Vector3 = dir.cross(to_cam)
	if side.length_squared() < 1e-5:
		side = cam.global_transform.basis.x
	side = side.normalized()
	var tint: Color = BODY_COLORS[_thrust_tier].srgb_to_linear()
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	var width: float = [0.060, 0.085, 0.125][_thrust_tier]
	MeleeImpactVfx3D.append_needle(
		verts, uvs, cols,
		tip + dir * reach * s,
		grip + dir * lerpf(span.y * 0.7, span.x, s),
		side * width * s,
		Color(tint.r, tint.g, tint.b, s)
	)
	# Thin lines beside the shaft, as if the air was torn along with it
	var line_count: int = [3, 5, 7][_thrust_tier]
	for i: int in range(line_count):
		var ang: float = TAU * float(i) / float(line_count) + 0.7
		var radial: Vector3 = Basis(dir, ang) * side
		var h: float = fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)
		var front: Vector3 = tip + dir * (reach * 0.45 * h * s - 0.25) + radial * lerpf(0.07, 0.17, h)
		MeleeImpactVfx3D.append_needle(
			verts, uvs, cols,
			front,
			front - dir * lerpf(0.55, 1.15, h) * s,
			side * lerpf(0.010, 0.018, h),
			Color(tint.r, tint.g, tint.b, s * 0.85)
		)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	_thrust_mesh.clear_surfaces()
	_thrust_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_thrust_mesh.surface_set_material(0, _thrust_mat)
	_thrust_node.global_transform = Transform3D.IDENTITY
	_thrust_node.visible = true
