class_name CombatFootworkPose
extends RefCounted

## Legs for melee attacks on foot. When an attack carries her over a distance, she leaps in the sprint stride instead of
## gliding in her attack stance, and lands in a deep lunge just before the hit. Sword cuts also get this lunge without
## a leap, a small one for a normal cut and a deep one for a charged cut, because their clips keep the feet close.

const STRIDE_CLIP: StringName = &"anim_sprint"

## Part of the stride in which the left foot swings to the front. The right foot follows half a stride later.
const LEAP_FROM: float = 0.64
const LEAP_TO: float = 0.97

## A step shorter than the first value has no leap, one longer than the second has all of it.
const SHORTEST_M: float = 0.45
const FULL_LEAP_M: float = 1.70
const HOP_M: float = 0.06
const LEAN_RAD: float = 0.24

const RIGHT_FOOT_LEADS: Array[StringName] = [
	&"anim_sword_slash_2", &"anim_sword_heavy_lunge", LanceAttackPose.TAP_CLIP,
]

## The clip and the fraction of it whose legs a sword cut borrows for its lunge. The same foot leads in both.
const LUNGES: Dictionary = {
	&"anim_sword_slash_1": [LanceAttackPose.HEAVY_CLIP, 0.58],
	&"anim_sword_slash_2": [LanceAttackPose.FENCING_CLIP, 0.55],
	&"anim_sword_slash_3": [LanceAttackPose.HEAVY_CLIP, 0.58],
}
const LUNGE_LIGHT: float = 0.35
const LUNGE_HEAVY: float = 0.85

const LEGS: Array[StringName] = [
	&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"LeftToes",
	&"RightUpperLeg", &"RightLowerLeg", &"RightFoot", &"RightToes",
]

var _clip: StringName = &""
var _age_sec: float = 0.0
var _duration_sec: float = 0.0
var _leap: float = 0.0
var _is_back_step: bool = false


## Starts a step towards the target after `wait_sec`, or away from it with a negative distance.
func begin_step(clip: StringName, distance_m: float, duration_sec: float, wait_sec: float = 0.0) -> void:
	_clip = clip
	_age_sec = -wait_sec
	_duration_sec = duration_sec
	_is_back_step = distance_m < 0.0
	_leap = smoothstep(SHORTEST_M, FULL_LEAP_M, absf(distance_m)) * (0.8 if _is_back_step else 1.0)


func stop() -> void:
	_clip = &""
	_leap = 0.0


## Changes the pose of this frame and returns the new position of the hips. `fraction` and `contact` are the moment in
## the running clip and the moment of its hit.
func apply(
	anim: PrincessAnimationController, skel: Skeleton3D, delta: float, clip: StringName,
	fraction: float, contact: float, is_heavy: bool, rot: Dictionary, hips: Vector3
) -> Vector3:
	if clip != _clip:
		begin_step(clip, 0.0, 0.0)
	_age_sec += delta
	var u: float = clampf(_age_sec / _duration_sec, 0.0, 1.0) if _duration_sec > 0.0 else 1.0
	var out: Vector3 = hips
	if LUNGES.has(clip):
		var lands: float = smoothstep(0.30, 0.78, u) if _leap > 0.05 else smoothstep(0.20, contact, fraction)
		var depth: float = maxf(_leap, LUNGE_HEAVY if is_heavy else LUNGE_LIGHT)
		var lunge: Array = LUNGES[clip] as Array
		out = _blend_legs(anim, skel, lunge[0] as StringName, float(lunge[1]), depth * lands * (1.0 - smoothstep(0.64, 0.94, fraction)), rot, out, true)
	var leap: float = _leap * smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.64, 1.0, u))
	if leap > 0.001:
		var stride: float = lerpf(LEAP_FROM, LEAP_TO, 1.0 - u if _is_back_step else u) + (0.5 if RIGHT_FOOT_LEADS.has(clip) else 0.0)
		out = _blend_legs(anim, skel, STRIDE_CLIP, stride, leap, rot, out, false)
		out.y += HOP_M * sin(PI * u) * leap
		var hips_bone: int = skel.find_bone("Hips")
		if not _is_back_step and rot.has(hips_bone):
			rot[hips_bone] = (Quaternion(Vector3.RIGHT, -LEAN_RAD * leap) * (rot[hips_bone] as Quaternion)).normalized()
	return out


## Takes the legs of another clip. With `keeps_feet` the hips turn and move with them, so that the feet stay on the
## ground, and the spine turns back, so that the swing itself doesn't change.
func _blend_legs(
	anim: PrincessAnimationController, skel: Skeleton3D, clip: StringName, fraction: float,
	weight: float, rot: Dictionary, hips: Vector3, keeps_feet: bool
) -> Vector3:
	var from_rot: Dictionary = {}
	var from_hips: Array[Vector3] = [hips]
	if weight <= 0.001 or not anim._sample_clip_pose(skel, String(clip), fraction * anim.get_clip_length(clip), from_rot, from_hips):
		return hips
	for bone: StringName in LEGS:
		var bi: int = skel.find_bone(bone)
		if rot.has(bi) and from_rot.has(bi):
			rot[bi] = (rot[bi] as Quaternion).slerp(from_rot[bi] as Quaternion, weight).normalized()
	if not keeps_feet:
		return Vector3(hips.x, lerpf(hips.y, from_hips[0].y, weight), hips.z)
	var hips_bone: int = skel.find_bone("Hips")
	var spine: int = skel.find_bone("Spine")
	if rot.has(hips_bone) and rot.has(spine):
		var before: Quaternion = rot[hips_bone] as Quaternion
		var after: Quaternion = before.slerp(from_rot[hips_bone] as Quaternion, weight).normalized()
		rot[hips_bone] = after
		rot[spine] = (after.inverse() * before * (rot[spine] as Quaternion)).normalized()
	return hips.lerp(from_hips[0], weight)
