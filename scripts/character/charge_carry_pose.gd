class_name ChargeCarryPose
extends RefCounted

## Pose of a charged blow on foot until she lets it go. On the spot she has the whole stance of its clip. When she walks,
## runs or jumps, her legs belong to that movement, while her upper body keeps the weapon raised and leans with it.
## After the release her legs pass over into the swing.

## How long her legs take to pass from the stance to a movement and back, and from a movement into the swing
const LEGS_SEC: float = 0.14
const INTO_SWING_SEC: float = 0.12

## Her legs follow a movement from the first speed on, and all the way from the second.
const SLOWEST_MPS: float = 0.15
const WALKS_MPS: float = 0.80

## How much of the lean and of the sway of a runner she takes over. Her head stays upright.
const LEAN_SHARE: float = 0.72
const SWAY_SHARE: float = 0.35
const TRUNK: Array[StringName] = [&"Spine", &"Chest", &"UpperChest", &"Neck", &"Head"]
const TRUNK_SHARE: Array[float] = [0.45, 0.80, 1.0, 0.5, 0.0]

var clip: StringName = &""
var time_sec: float = 0.0

var _tremor_clock_sec: float = 0.0
var _tremor_sec: float = 0.0
var _legs: float = 0.0
var _jump_clip: StringName = &""
var _jump_sec: float = 0.0
var _jump_weight: float = 0.0


func begin(anim: PrincessAnimationController, new_clip: StringName) -> void:
	clip = new_clip
	time_sec = 0.0
	_tremor_clock_sec = 0.0
	_tremor_sec = 0.0
	_jump_clip = &""
	_legs = _get_legs_goal(anim)


func change_clip(new_clip: StringName, new_time_sec: float) -> void:
	clip = new_clip
	time_sec = new_time_sec
	_tremor_sec = 0.0


func stop() -> void:
	clip = &""
	_legs = 0.0
	_jump_clip = &""


## The swing takes over. A jump ends with it, so its last pose is kept for the way of her legs into the swing. At the end
## of a landing a part of that pose is already her run.
func let_go(jump_clip: StringName, jump_sec: float, jump_weight: float) -> void:
	_jump_clip = jump_clip
	_jump_sec = jump_sec
	_jump_weight = jump_weight


## How far her legs belong to a movement, from 0 to 1
func get_legs_weight() -> float:
	return _legs


## Winds up and then holds the end of the wind-up with a subtle, taut tremor.
func hold(anim: PrincessAnimationController, delta: float, charge_ratio: float) -> void:
	_tremor_clock_sec += delta
	var wound_sec: float = minf(anim.get_clip_length(clip) * LanceAttackPose.get_wound_fraction(clip), time_sec + delta - _tremor_sec)
	_tremor_sec = maxf(-wound_sec, sin(_tremor_clock_sec * 22.0) * 0.008 * charge_ratio)
	time_sec = wound_sec + _tremor_sec
	_legs = move_toward(_legs, _get_legs_goal(anim), delta / LEGS_SEC)


func pass_into_swing(delta: float) -> void:
	_legs = move_toward(_legs, 0.0, delta / INTO_SWING_SEC)
	_jump_sec += delta


func _get_legs_goal(anim: PrincessAnimationController) -> float:
	var walks: float = smoothstep(SLOWEST_MPS, WALKS_MPS, anim._smoothed_speed_mps)
	match anim._base_state:
		PrincessAnimationController.BaseState.JUMP_ANTICIPATION, PrincessAnimationController.BaseState.JUMP_AIR:
			return 1.0
		PrincessAnimationController.BaseState.JUMP_LAND:
			return maxf(walks, anim._state_blend_w)
	return walks


## Lays the pose of the blow over the movement below it. `rot` and `hips` are that movement. `rot` then holds the result,
## and the position of the hips comes back.
func apply(
	anim: PrincessAnimationController, skel: Skeleton3D, rot: Dictionary, hips: Vector3, blow: Dictionary, blow_hips: Vector3
) -> Vector3:
	var weight: float = smoothstep(0.0, 1.0, _legs)
	var moves: Dictionary = rot.duplicate()
	var moves_hips: Array[Vector3] = [hips]
	if not _jump_clip.is_empty():
		anim._sample_clip_pose(skel, String(_jump_clip), _jump_sec, moves, moves_hips)
		for bone: int in rot:
			moves[bone] = (rot[bone] as Quaternion).slerp(moves[bone] as Quaternion, _jump_weight).normalized()
		moves_hips[0] = hips.lerp(moves_hips[0], _jump_weight)
	rot.merge(blow, true)
	var hips_bone: int = skel.find_bone("Hips")
	if weight <= 0.001 or not moves.has(hips_bone) or not blow.has(hips_bone):
		return blow_hips
	for bone: StringName in CombatFootworkPose.LEGS:
		var leg: int = skel.find_bone(bone)
		if moves.has(leg) and blow.has(leg):
			rot[leg] = (blow[leg] as Quaternion).slerp(moves[leg] as Quaternion, weight).normalized()

	# The movement leans her trunk and sways it from side to side.
	var chest: Quaternion = moves[hips_bone] as Quaternion
	for i: int in range(3):
		chest = chest * (moves[skel.find_bone(TRUNK[i])] as Quaternion)
	chest = chest * skel.get_bone_global_rest(skel.find_bone(TRUNK[2])).basis.get_rotation_quaternion().inverse()
	var lean: Quaternion = Quaternion(Vector3.UP, (chest * Vector3.UP).normalized())
	var ahead: Vector3 = (lean.inverse() * chest) * Vector3.FORWARD
	var sway: float = atan2(-ahead.x, -ahead.z)

	# The hips go with the legs. The trunk turns back, so that the weapon stays where the blow has it.
	var hips_now: Quaternion = (blow[hips_bone] as Quaternion).slerp(moves[hips_bone] as Quaternion, weight).normalized()
	rot[hips_bone] = hips_now
	var above: Quaternion = blow[hips_bone] as Quaternion
	var above_now: Quaternion = hips_now
	for i: int in range(TRUNK.size()):
		var bone: int = skel.find_bone(TRUNK[i])
		above = above * (blow[bone] as Quaternion)
		var share: float = TRUNK_SHARE[i] * weight
		var turn: Quaternion = Quaternion(Vector3.UP, sway * SWAY_SHARE * share) * Quaternion.IDENTITY.slerp(lean, LEAN_SHARE * share)
		var wanted: Quaternion = (turn * above).normalized()
		rot[bone] = (above_now.inverse() * wanted).normalized()
		above_now = wanted
	return blow_hips.lerp(moves_hips[0], weight)
