class_name LanceAttackPose
extends RefCounted

## Pose layer for lance attacks on foot, and for the whirl with the sword, on top of the authored clips.
## In the hand the lance sits tilted, so that its butt clears capes. That tilt turns the point 16 degrees away from
## where the clips aim it. During an attack this layer owns the weapon: a thrust draws it back beside the hip and drives
## it along one line until the point meets the target, a sweep swings it once across the front, and in the wheel and the
## whirl the whole body goes round with it. Then it returns to the carry pose on the short way. It runs after the clip,
## once per frame.

const TAP_CLIP: StringName = &"anim_lance_thrust_combo"
const HEAVY_CLIP: StringName = &"anim_lance_charge_thrust"
const FENCING_CLIP: StringName = &"anim_sword_heavy_lunge"
const SWEEP_CLIP: StringName = &"anim_lance_sweep"
const WHEEL_CLIP: StringName = &"anim_lance_tempest_wheel"
const WHIRL_CLIP: StringName = &"anim_sword_whirl"
const AIR_CLIP: StringName = &"anim_jump_takeoff_apex"

## Attacks that have no authored clip, with their length in seconds.
const BUILT_CLIPS: Dictionary = {
	SWEEP_CLIP: 0.72,
	WHEEL_CLIP: 0.86,
	WHIRL_CLIP: 0.86,
}

## End of the wind-up as a fraction of each clip. A charged attack waits at this moment.
const WOUND_AT: Dictionary = {
	TAP_CLIP: 0.155,
	HEAVY_CLIP: 0.22,
	SWEEP_CLIP: 0.22,
	WHEEL_CLIP: 0.22,
	WHIRL_CLIP: 0.22,
}

## Where the clips reach the end of the wind-up and the full lunge, as fractions of their length.
const BODY_WOUND: float = 0.25
const BODY_LUNGED: float = 0.555
const BODY_SWEPT: float = 0.47

## From the middle of the grip to the point of the lance.
const LANCE_TIP_M: float = 1.96

## Where the lance points without a target, in the space of the skeleton.
const AIM_AHEAD: Vector3 = Vector3(0.0, 1.15, -3.4)
const AIM_YAW_LIMIT_RAD: float = 0.62
const AIM_PITCH_UP_RAD: float = 0.70
const AIM_PITCH_DOWN_RAD: float = 0.45
## More than this in one frame is another target.
const AIM_JUMP_RAD: float = 0.20
const LOOK_JUMP_RAD: float = 0.30

## Direction of the weapon in a sweep, seen from above and counted from the target. It strikes the flank of the target
## a little before it points at its middle. A full turn stops beside the target, not inside it.
const SWEEP_FROM_RAD: float = -2.20
const SWEEP_CONTACT_RAD: float = -0.11
const SWEEP_TO_RAD: float = 1.70
const TURN_TO_RAD: float = TAU - 0.45
const SWEEP_END: float = 0.66
const TURN_END: float = 0.95

## In a full turn both feet leave the ground for this part of the way, or they would slide around under her.
const TURN_IN_AIR: float = 0.85
const TURN_HOP_M: float = 0.09
const TURN_LEGS_IN_AIR: float = 0.70

## The circle of the sword leans, high in front of her and low behind her, so that the camera looks into it.
const WHIRL_LEAN: float = 0.20

## The long lance rises at the end of its circle. On the way back to the carry pose it goes over the target and sinks late.
const WHEEL_RISES_AFTER: float = 0.70
const WHEEL_RISE_RAD: float = 0.62
const WHEEL_RETURN_SEC: float = 0.42
const WHEEL_RETURN_LIFT_RAD: float = 0.42

const RETURN_SEC: float = 0.22
const FADE_SEC: float = 0.16
const DROP_SEC: float = 0.08

## Part of the turn of her hips that goes to her trunk while her legs run
const HIPS_LOOK_AHEAD: float = 0.70

const TORSO: Array[StringName] = [&"Spine", &"Chest", &"UpperChest"]
const TORSO_SHARE: Array[float] = [0.25, 0.40, 0.35]
const HAND_CHAIN: Array[StringName] = [
	&"Hips", &"Spine", &"Chest", &"UpperChest", &"RightShoulder", &"RightUpperArm", &"RightLowerArm", &"RightHand",
]

## Every bone that this layer turns.
const MOVED_BONES: Array[StringName] = [
	&"Hips", &"Spine", &"Chest", &"UpperChest", &"Neck", &"Head", &"RightShoulder", &"RightUpperArm", &"RightLowerArm", &"RightHand",
]


## One attack, split into its parts. Most values run from 0 to 1, `drive` goes a little beyond.
class Timeline:
	extends RefCounted
	var wind: float = 0.0
	var drive: float = 0.0
	var back: float = 0.0
	var body: float = 0.0
	var turn: float = 0.0


## Takes the jump out of a direction while she holds the weapon raised, for example when she runs past one target and the
## next one is on her other side. The rest of the way goes by like on a damped spring, in about 0.4 s, and in a strike
## twice as fast.
class SoftTurn:
	const HELD_RATE: float = 11.0
	const STRIKE_RATE: float = 22.0
	var _last: Vector3 = Vector3.ZERO
	var _rest: Vector3 = Vector3.ZERO
	var _speed: Vector3 = Vector3.ZERO
	var _starts: bool = true

	## The next direction is the first one of a new blow.
	func restart() -> void:
		_starts = true

	func follow(to: Vector3, jump: float, is_held: bool, delta: float) -> Vector3:
		if _starts:
			_starts = false
			_last = to
			_rest = Vector3.ZERO
			_speed = Vector3.ZERO
		if is_held and to.distance_to(_last) > jump:
			_rest += _last - to
		_last = to
		var rate: float = HELD_RATE if is_held else STRIKE_RATE
		var pull: Vector3 = _speed + _rest * rate
		var left: float = exp(-rate * delta)
		_rest = (_rest + pull * delta) * left
		_speed = (_speed - pull * rate * delta) * left
		return to + _rest


var _bones: Dictionary = {}
var _left_arm: PackedInt32Array = PackedInt32Array()
var _right_arm: PackedInt32Array = PackedInt32Array()
var _skeleton_id: int = 0

## How far her legs belong to another movement. Hips that carry running legs look ahead, so her trunk turns for them.
var legs_weight: float = 0.0

var _weight: float = 0.0
var _is_attacking: bool = false
var _goes_on: bool = false
var _is_dropped: bool = false
var _clip: StringName = &""
var _fraction: float = 0.0
var _time: Timeline = Timeline.new()
var _leave_age: float = 0.0
var _is_lance_up: bool = false

# Palm and direction of the lance in the space of the skeleton
var _palm: Vector3 = Vector3.ZERO
var _axis: Vector3 = Vector3.FORWARD
var _from_palm: Vector3 = Vector3.ZERO
var _from_axis: Vector3 = Vector3.FORWARD
var _carry_palm: Vector3 = Vector3.ZERO
var _carry_axis: Vector3 = Vector3.FORWARD
var _has_carry: bool = false

var _delta: float = 0.0
var _aim_turn: SoftTurn = SoftTurn.new()
var _look_turn: SoftTurn = SoftTurn.new()


static func handles(clip: StringName) -> bool:
	return WOUND_AT.has(clip)


static func is_sweep(clip: StringName) -> bool:
	return clip == SWEEP_CLIP or is_full_turn(clip)


static func is_full_turn(clip: StringName) -> bool:
	return clip == WHEEL_CLIP or clip == WHIRL_CLIP


## End of the wind-up of any swing on foot, as a fraction of its clip.
static func get_wound_fraction(clip: StringName) -> float:
	return float(WOUND_AT.get(clip, 0.22))


func is_active() -> bool:
	return _is_attacking or _weight > 0.001


func is_attacking() -> bool:
	return _is_attacking


## True if the attack of this frame is the same one as in the frame before.
func goes_on() -> bool:
	return _goes_on


func reset() -> void:
	_weight = 0.0
	_is_attacking = false
	_goes_on = false
	_clip = &""
	_has_carry = false


## Tells the layer which attack runs in this frame, empty for none. Call it before the body is sampled.
## `is_dropped` ends the way back early, because another movement such as a roll has taken over.
func set_attack(clip: StringName, fraction: float, contact: float, delta: float, is_dropped: bool) -> void:
	var is_same_swing: bool = clip == _clip or (is_sweep(clip) and is_sweep(_clip))
	var starts: bool = not clip.is_empty() and (not _is_attacking or not is_same_swing or fraction < _fraction - 0.02)
	var ends: bool = clip.is_empty() and _is_attacking
	if starts or ends:
		_from_palm = _palm if _weight > 0.001 else Vector3.INF
		_from_axis = _axis
		_leave_age = 0.0
		_is_lance_up = ends and _clip == WHEEL_CLIP and _fraction > TURN_END - 0.10
	if starts:
		_aim_turn.restart()
		_look_turn.restart()
	_is_attacking = not clip.is_empty()
	_goes_on = _is_attacking and not starts
	_is_dropped = is_dropped
	# A blow that is frozen in its hit doesn't go on, so nothing of it may move.
	_delta = 0.0 if _goes_on and fraction == _fraction and not _is_held() else delta
	_clip = clip
	_fraction = fraction
	if _is_attacking:
		_weight = 1.0
		_step_timeline(fraction, contact, get_wound_fraction(clip))
	else:
		_leave_age += delta
		if _is_dropped:
			_weight = move_toward(_weight, 0.0, delta / DROP_SEC)
		elif _leave_age > _get_return_sec():
			_weight = move_toward(_weight, 0.0, delta / FADE_SEC)


func _get_return_sec() -> float:
	return WHEEL_RETURN_SEC if _is_lance_up else RETURN_SEC


func _step_timeline(f: float, contact: float, wound_at: float) -> void:
	_time.wind = smoothstep(0.0, wound_at, f)
	var x: float = clampf((f - wound_at) / maxf(0.01, contact - wound_at), 0.0, 1.0)
	if is_sweep(_clip):
		var is_turn: bool = is_full_turn(_clip)
		var end: float = TURN_END if is_turn else SWEEP_END
		var rest: float = 1.0 - clampf((f - contact) / (end - contact), 0.0, 1.0)
		_time.drive = x
		_time.turn = lerpf(SWEEP_FROM_RAD, SWEEP_CONTACT_RAD, pow(x, 1.4))
		_time.turn += ((TURN_TO_RAD if is_turn else SWEEP_TO_RAD) - SWEEP_CONTACT_RAD) * (1.0 - pow(rest, 1.5 if is_turn else 1.65))
		_time.back = 0.0 if is_turn else smoothstep(end, 0.97, f)
		_time.body = BODY_WOUND * _time.wind + (BODY_SWEPT - BODY_WOUND) * pow(x, 0.70)
		_time.body += (1.0 - BODY_SWEPT) * smoothstep(end - 0.06, 0.99, f)
		return
	_time.turn = 0.0
	_time.drive = pow(x, 1.6) + 0.07 * smoothstep(contact, contact + 0.09, f)
	_time.back = smoothstep(contact + 0.13, 0.94, f)
	# The hips lead and the arm follows, so the body is ahead of the lance during the strike.
	_time.body = BODY_WOUND * _time.wind + (BODY_LUNGED - BODY_WOUND) * pow(x, 0.70)
	_time.body += 0.05 * smoothstep(contact, contact + 0.13, f) + (0.395 * smoothstep(contact + 0.13, 0.96, f))


## Fills the pose of the whole body for this frame from the clips that fit the attack.
func sample_body(anim: PrincessAnimationController, skel: Skeleton3D, out_rot: Dictionary, out_hips: Array[Vector3]) -> bool:
	_cache_bones(skel)
	var fencing: Dictionary = {}
	var fencing_hips: Array[Vector3] = [Vector3.ZERO]
	if not anim._sample_clip_pose(skel, String(HEAVY_CLIP), _time.body * anim.get_clip_length(HEAVY_CLIP), out_rot, out_hips):
		return false
	if not anim._sample_clip_pose(skel, String(FENCING_CLIP), _time.body * anim.get_clip_length(FENCING_CLIP), fencing, fencing_hips):
		return true
	if _clip == TAP_CLIP:
		# A quick fencing lunge with the right foot in front. The arm that holds the lance keeps its own pose.
		for key: Variant in fencing.keys():
			var bi: int = int(key)
			if not _right_arm.has(bi) and not _left_arm.has(bi):
				out_rot[bi] = fencing[bi]
		out_hips[0] = fencing_hips[0]
	# The free hand guides the lance in the wind-up and swings back as a counterweight.
	var arm_back: float = _time.wind if is_sweep(_clip) else smoothstep(0.05, 0.75, _time.drive)
	for bi: int in _left_arm:
		if out_rot.has(bi) and fencing.has(bi):
			out_rot[bi] = (out_rot[bi] as Quaternion).slerp(fencing[bi] as Quaternion, arm_back).normalized()
	if is_full_turn(_clip):
		_leap_around(anim, skel, out_rot, out_hips)
	return true


func _leap_around(anim: PrincessAnimationController, skel: Skeleton3D, out_rot: Dictionary, out_hips: Array[Vector3]) -> void:
	var turned: float = (_time.turn - SWEEP_CONTACT_RAD) / (TURN_TO_RAD - SWEEP_CONTACT_RAD)
	var air: float = sin(PI * clampf(turned / TURN_IN_AIR, 0.0, 1.0))
	var jump: Dictionary = {}
	var jump_hips: Array[Vector3] = [Vector3.ZERO]
	if air <= 0.001 or not anim._sample_clip_pose(skel, String(AIR_CLIP), 0.5 * anim.get_clip_length(AIR_CLIP), jump, jump_hips):
		return
	for bone: StringName in CombatFootworkPose.LEGS:
		var bi: int = _bone(bone)
		if out_rot.has(bi) and jump.has(bi):
			out_rot[bi] = (out_rot[bi] as Quaternion).slerp(jump[bi] as Quaternion, air * TURN_LEGS_IN_AIR).normalized()
	out_hips[0].y += TURN_HOP_M * air


## Remembers where the lance would be without an attack. The way back ends there.
func capture_carry(skel: Skeleton3D, rot: Dictionary, hips: Vector3, weapon_xf: Transform3D, palm_in_hand: Vector3) -> void:
	_cache_bones(skel)
	var xf: Transform3D = Transform3D.IDENTITY
	for bone: StringName in HAND_CHAIN:
		var bi: int = _bone(bone)
		if bi < 0 or not rot.has(bi):
			_has_carry = false
			return
		var at: Vector3 = hips if bone == &"Hips" else skel.get_bone_pose_position(bi)
		xf = xf * Transform3D(Basis(rot[bi] as Quaternion).scaled_local(skel.get_bone_pose_scale(bi)), at)
	_carry_palm = xf * palm_in_hand
	_carry_axis = (xf.basis * weapon_xf.basis.y).normalized()
	_has_carry = true


## Moves torso, right arm and head of the finished clip pose. `aim` is the point to hit, in the space of the skeleton,
## and `aim_radius` the distance from it at which the point of the lance meets the target. INF means that nothing is in the way.
func apply(skel: Skeleton3D, weapon_xf: Transform3D, palm_in_hand: Vector3, aim: Vector3, aim_radius: float) -> void:
	_cache_bones(skel)
	if not is_active() or not _has_carry or _bone(&"RightHand") < 0:
		return
	var hand: int = _bone(&"RightHand")
	var axis_in_hand: Vector3 = weapon_xf.basis.y.normalized()
	if not _from_palm.is_finite():
		var now: Transform3D = skel.get_bone_global_pose(hand)
		_from_palm = now * palm_in_hand
		_from_axis = (now.basis * axis_in_hand).normalized()
	var elbow: Vector3 = Vector3.ZERO
	if not _is_attacking:
		var u: float = smoothstep(0.0, _get_return_sec(), _leave_age)
		_palm = _from_palm.lerp(_carry_palm, u)
		_axis = _turn_towards(_from_axis, _carry_axis, u)
		if _is_lance_up:
			_axis = Basis(_axis.cross(Vector3.UP).normalized(), WHEEL_RETURN_LIFT_RAD * sin(PI * pow(u, 1.6))) * _axis
	elif is_sweep(_clip):
		elbow = _pose_sweep(skel, _soften_aim(skel, aim))
	else:
		elbow = _pose_thrust(skel, _soften_aim(skel, aim), aim_radius, palm_in_hand, axis_in_hand, LANCE_TIP_M + weapon_xf.origin.distance_to(palm_in_hand))
	_place_right_arm(skel, hand, palm_in_hand, axis_in_hand, elbow)
	if _is_attacking:
		_look_at_aim(skel, aim, _time.wind * (1.0 - _time.back))


## Before the strike. The tremor of a held weapon already reaches a little way into it.
func _is_held() -> bool:
	return _time.drive < 0.06


## The point to aim at, within the limits of her turn.
func _soften_aim(skel: Skeleton3D, aim: Vector3) -> Vector3:
	var hips: Vector3 = skel.get_bone_global_pose(_bone(&"Hips")).origin
	var way: Vector3 = aim - hips
	var pitch: float = atan2(way.y, Vector2(way.x, way.z).length())
	var to: Vector3 = Vector3(clampf(atan2(-way.x, -way.z), -AIM_YAW_LIMIT_RAD, AIM_YAW_LIMIT_RAD), pitch, 0.0)
	to = _aim_turn.follow(to, AIM_JUMP_RAD, _is_held(), _delta)
	return hips + Basis(Vector3.UP, to.x) * Basis(Vector3.RIGHT, to.y) * Vector3(0.0, 0.0, -way.length())


# =============================================================================
# Attacks. Each sets the palm and the direction of the lance and returns where the elbow should point.
# =============================================================================
func _pose_thrust(
	skel: Skeleton3D, aim: Vector3, aim_radius: float, palm_in_hand: Vector3, axis_in_hand: Vector3, tip_from_palm: float
) -> Vector3:
	var hold: float = 1.0 - _time.back
	var strike: float = clampf(_time.drive, 0.0, 1.0)
	_turn_torso(skel, lerpf(-0.24 * _time.wind, 0.20, strike) * hold, -0.10 * strike * hold)
	# The shoulder blade goes back with the wind-up and forward with the thrust.
	_turn_bone(skel, _bone(&"RightShoulder"), Basis(Vector3.UP, lerpf(-0.20 * _time.wind, 0.30, strike) * hold))
	var hips: Vector3 = skel.get_bone_global_pose(_bone(&"Hips")).origin
	var shoulder: Vector3 = skel.get_bone_global_pose(_bone(&"RightUpperArm")).origin
	var wound: Vector3 = Vector3(0.235, hips.y + 0.17, hips.z + 0.14)
	var line_from: Vector3 = Vector3(0.12, shoulder.y - 0.13, shoulder.z)
	var line: Vector3 = _limit_aim((aim - line_from).normalized())
	var farthest: float = _reach_along(skel, line_from, line, shoulder, palm_in_hand, axis_in_hand)
	if is_finite(aim_radius):
		farthest = clampf(line_from.distance_to(aim) - aim_radius - tip_from_palm, minf(0.10, farthest), farthest)
	_palm = _from_palm.lerp(wound, _time.wind) if _time.drive <= 0.0 else wound.lerp(line_from + line * farthest, _time.drive)
	_palm = _palm.lerp(_carry_palm, _time.back)
	_axis = _turn_towards(_from_axis, _limit_aim((aim - _palm).normalized()), _time.wind)
	_axis = _turn_towards(_axis, _carry_axis, _time.back)
	# The elbow stays behind and outside of the hand while the lance is drawn back, and drops under it in the thrust.
	return Vector3(0.55, -0.55, 0.65).lerp(Vector3(0.50, -0.85, 0.0), strike) * (_time.wind * hold)


func _pose_sweep(skel: Skeleton3D, aim: Vector3) -> Vector3:
	var hold: float = 1.0 - _time.back
	var is_turn: bool = is_full_turn(_clip)
	var hips: Vector3 = skel.get_bone_global_pose(_bone(&"Hips")).origin
	var to_aim: Vector3 = aim - hips
	var aim_yaw: float = clampf(atan2(-to_aim.x, -to_aim.z), -AIM_YAW_LIMIT_RAD, AIM_YAW_LIMIT_RAD)
	# The hips run ahead of the weapon and pull it along. In a full turn they go all the way round.
	var past: float = maxf(0.0, _time.turn - SWEEP_CONTACT_RAD)
	var hips_yaw: float = lerpf(-0.45 * _time.wind, 0.18, _time.drive)
	hips_yaw += past * ((TAU - 0.18) / (TURN_TO_RAD - SWEEP_CONTACT_RAD) if is_turn else 0.30 / (SWEEP_TO_RAD - SWEEP_CONTACT_RAD))
	var for_trunk: float = hips_yaw * HIPS_LOOK_AHEAD * legs_weight
	hips_yaw -= for_trunk
	_turn_bone(skel, _bone(&"Hips"), Basis(Vector3.UP, hips_yaw * hold))
	hold *= 1.0 - (smoothstep(TURN_END - 0.12, TURN_END, _fraction) if is_turn else 0.0)
	var chest_yaw: float = lerpf(-0.55 * _time.wind, 0.05, _time.drive) + (0.10 if is_turn else 0.30) * minf(past, 1.0) + for_trunk
	_turn_torso(skel, chest_yaw * hold, -0.12 * _time.drive * hold)
	var faces: Vector3 = _get_turn(skel, &"UpperChest") * Vector3.FORWARD
	var body_yaw: float = atan2(-faces.x, -faces.z)
	var yaw: float = aim_yaw + _time.turn
	# Across the body the arm is shorter than straight to the side.
	var reach: float = lerpf(0.42, 0.52, _time.drive) - 0.13 * smoothstep(0.0, 1.1, angle_difference(body_yaw, yaw))
	var rise: float = -0.16 * (1.0 - _time.drive) + (0.05 * sin(past) if is_turn else 0.10 * minf(past, 1.2))
	var height: float = 0.17
	var lead: float = 0.10
	if _clip == WHIRL_CLIP:
		# The hand goes ahead with a long arm, and the light sword follows it.
		reach += 0.10
		rise = WHIRL_LEAN * cos(_time.turn)
		height = 0.20 + reach * rise
		lead += 0.40 * (1.0 - _time.drive)
	elif is_turn:
		rise += WHEEL_RISE_RAD * smoothstep(WHEEL_RISES_AFTER, 1.0, past / (TURN_TO_RAD - SWEEP_CONTACT_RAD))
	var at: Vector3 = Vector3(hips.x, 0.0, hips.z) + Basis(Vector3.UP, yaw + lead) * Vector3(0.0, hips.y + height, -reach)
	var points: Vector3 = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, rise) * Vector3.FORWARD
	_palm = at if _time.drive > 0.0 else _from_palm.lerp(at, _time.wind)
	_palm = _palm.lerp(_carry_palm, _time.back)
	_axis = points if _time.drive > 0.0 else _turn_towards(_from_axis, points, _time.wind)
	_axis = _turn_towards(_axis, _carry_axis, _time.back)
	return Basis(Vector3.UP, body_yaw) * Vector3(0.60, -0.80, 0.25) * (_time.wind * (1.0 - _time.back))


# =============================================================================
# Parts of the pose
# =============================================================================
func _turn_torso(skel: Skeleton3D, yaw: float, pitch: float) -> void:
	var side: Vector3 = _get_turn(skel, &"Hips") * Vector3.RIGHT if is_sweep(_clip) else Vector3.RIGHT
	side = Vector3(side.x, 0.0, side.z).normalized()
	for i: int in range(TORSO.size()):
		_turn_bone(skel, _bone(TORSO[i]), Basis(Vector3.UP, yaw * TORSO_SHARE[i]) * Basis(side, pitch * TORSO_SHARE[i]))


## How a bone is turned away from its rest, in the space of the skeleton.
func _get_turn(skel: Skeleton3D, bone_name: StringName) -> Basis:
	var bi: int = _bone(bone_name)
	return skel.get_bone_global_pose(bi).basis.orthonormalized() * skel.get_bone_global_rest(bi).basis.orthonormalized().inverse()


## How far along the line the palm gets with a nearly straight arm.
func _reach_along(skel: Skeleton3D, from: Vector3, line: Vector3, shoulder: Vector3, palm_in_hand: Vector3, axis_in_hand: Vector3) -> float:
	var elbow_at: Vector3 = skel.get_bone_global_pose(_bone(&"RightLowerArm")).origin
	var hand_xf: Transform3D = skel.get_bone_global_pose(_bone(&"RightHand"))
	var arm: float = shoulder.distance_to(elbow_at) + elbow_at.distance_to(hand_xf.origin)
	var wrist_from: Vector3 = from - _aim_hand(hand_xf.basis, axis_in_hand, line) * palm_in_hand - shoulder
	var b: float = wrist_from.dot(line)
	var c: float = wrist_from.length_squared() - pow(arm * 0.965, 2.0)
	var disc: float = b * b - c
	return -b + sqrt(disc) if disc > 0.0 else -b


## Bends the right arm so that the palm lies at `_palm` and the lance points along `_axis`.
## `elbow_goal` pulls the elbow to one side, a zero vector leaves it where the clip has it.
func _place_right_arm(skel: Skeleton3D, hand: int, palm_in_hand: Vector3, axis_in_hand: Vector3, elbow_goal: Vector3) -> void:
	var upper: int = _bone(&"RightUpperArm")
	var lower: int = _bone(&"RightLowerArm")
	var upper_xf: Transform3D = skel.get_bone_global_pose(upper)
	var lower_xf: Transform3D = skel.get_bone_global_pose(lower)
	var hand_xf: Transform3D = skel.get_bone_global_pose(hand)
	var hand_basis: Basis = _aim_hand(hand_xf.basis, axis_in_hand, _axis)
	var s: Vector3 = upper_xf.origin
	var l1: float = s.distance_to(lower_xf.origin)
	var l2: float = lower_xf.origin.distance_to(hand_xf.origin)
	var to_wrist: Vector3 = _palm - hand_basis * palm_in_hand - s
	var d: float = clampf(to_wrist.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.992)
	var dir: Vector3 = to_wrist.normalized()
	var along: float = (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var out: float = sqrt(maxf(0.0, l1 * l1 - along * along))
	var bend: Vector3 = (lower_xf.origin - s).lerp(elbow_goal.normalized() * l1, minf(elbow_goal.length(), 1.0))
	bend -= dir * bend.dot(dir)
	bend = bend.normalized() if bend.length_squared() > 1e-6 else Vector3.DOWN
	var elbow: Vector3 = s + dir * along + bend * out
	var upper_turn: Basis = _arc(lower_xf.origin - s, elbow - s)
	var fore_now: Vector3 = upper_turn * (hand_xf.origin - lower_xf.origin)
	var lower_basis: Basis = _arc(fore_now, s + dir * d - elbow) * upper_turn * lower_xf.basis
	_set_global_basis(skel, upper, upper_turn * upper_xf.basis, _weight)
	_set_global_basis(skel, lower, lower_basis, _weight)
	_set_global_basis(skel, hand, hand_basis, _weight)


func _look_at_aim(skel: Skeleton3D, aim: Vector3, weight: float) -> void:
	var head: int = _bone(&"Head")
	if head < 0 or weight <= 0.01:
		return
	var head_xf: Transform3D = skel.get_bone_global_pose(head)
	var rest: Basis = skel.get_bone_global_rest(head).basis.orthonormalized()
	var looks: Vector3 = (head_xf.basis.orthonormalized() * rest.inverse()) * Vector3.FORWARD
	var wants: Vector3 = (aim + Vector3(0.0, 0.10, 0.0) - head_xf.origin).normalized()
	# With the target behind her she looks where the body turns, and finds it again early.
	var turn: Quaternion = Quaternion(looks, wants)
	var wanted: Vector3 = turn.get_axis().normalized() * minf(turn.get_angle(), 1.05) * smoothstep(-0.55, 0.30, looks.dot(wants))
	wanted = _look_turn.follow(wanted, LOOK_JUMP_RAD, _is_held(), _delta)
	var angle: float = wanted.length() * weight
	if angle < 0.01:
		return
	var axis: Vector3 = wanted.normalized()
	_turn_bone(skel, _bone(&"Neck"), Basis(axis, angle * 0.40))
	_turn_bone(skel, head, Basis(axis, angle * 0.55))


# =============================================================================
# Small helpers
# =============================================================================
static func _limit_aim(dir: Vector3) -> Vector3:
	var yaw: float = clampf(atan2(-dir.x, -dir.z), -AIM_YAW_LIMIT_RAD, AIM_YAW_LIMIT_RAD)
	var pitch: float = clampf(asin(clampf(dir.y, -1.0, 1.0)), -AIM_PITCH_DOWN_RAD, AIM_PITCH_UP_RAD)
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD


static func _turn_towards(from: Vector3, to: Vector3, u: float) -> Vector3:
	if from.dot(to) < -0.995:
		return to if u > 0.5 else from
	return from.slerp(to, clampf(u, 0.0, 1.0)).normalized()


static func _arc(from: Vector3, to: Vector3) -> Basis:
	var a: Vector3 = from.normalized()
	var b: Vector3 = to.normalized()
	return Basis(Quaternion(a, b)) if a.dot(b) < 0.99999 else Basis.IDENTITY


## Turns the hand on the shortest way until the shaft in it points along `axis`.
static func _aim_hand(hand: Basis, axis_in_hand: Vector3, axis: Vector3) -> Basis:
	return _arc(hand * axis_in_hand, axis) * hand


static func _turn_bone(skel: Skeleton3D, bone: int, turn: Basis) -> void:
	if bone >= 0:
		_set_global_basis(skel, bone, turn * skel.get_bone_global_pose(bone).basis, 1.0)


static func _set_global_basis(skel: Skeleton3D, bone: int, basis: Basis, weight: float) -> void:
	var parent: int = skel.get_bone_parent(bone)
	var parent_basis: Basis = skel.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var local: Quaternion = (parent_basis.inverse() * basis.orthonormalized()).orthonormalized().get_rotation_quaternion()
	skel.set_bone_pose_rotation(bone, skel.get_bone_pose_rotation(bone).slerp(local, weight).normalized() if weight < 0.999 else local.normalized())


func _bone(bone_name: StringName) -> int:
	return int(_bones.get(bone_name, -1))


func _cache_bones(skel: Skeleton3D) -> void:
	if skel.get_instance_id() == _skeleton_id:
		return
	_skeleton_id = skel.get_instance_id()
	_bones.clear()
	_left_arm.clear()
	_right_arm.clear()
	for bi: int in range(skel.get_bone_count()):
		_bones[StringName(skel.get_bone_name(bi))] = bi
		if _is_below(skel, bi, "LeftShoulder"):
			_left_arm.append(bi)
		elif _is_below(skel, bi, "RightShoulder"):
			_right_arm.append(bi)


static func _is_below(skel: Skeleton3D, bone: int, ancestor: String) -> bool:
	var bi: int = bone
	while bi >= 0:
		if skel.get_bone_name(bi) == ancestor:
			return true
		bi = skel.get_bone_parent(bi)
	return false
