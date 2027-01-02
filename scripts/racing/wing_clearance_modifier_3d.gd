class_name WingClearanceModifier3D
extends SkeletonModifier3D

# Architecture §4.1: the wings of the flying mounts make room. Two light probes fold the wing on the side of a wall, a dive folds both.
# Both ways lead to one pose: the one in which the mount's own stoop (`anim_signature`) holds its wings closest to the body. It is read from the
# clip, so it fits every build of wing, feathered or bat, and lies as clear of rider, tack and body as the clip itself. On the way there the wing
# rises a little, over the knee of the rider.

const STOOP_CLIP: StringName = &"anim_signature"
const STOOP_SAMPLES: int = 48
const MAX_WALL_TUCK: float = 0.88
const DIVE_SHARE: float = 0.72
const ARCH_DEG: float = 10.0  # how far the shoulder rises half way

var host_body: CollisionObject3D = null
var wingspan_m: float = 4.4
var dive_fold_target: float = 0.0
var is_flying: bool = false

var _left_tuck: float = 0.0
var _right_tuck: float = 0.0
var _dive_fold: float = 0.0

var _cached_skel_id: int = 0
var _left: Wing = Wing.new()
var _right: Wing = Wing.new()


## One wing in the stoop: how its bones are turned there, and where and how long the ones lie that carry its skin (only they are moved and stretched).
class Wing:
	var turns: Dictionary[int, Quaternion] = {}
	var places: Dictionary[int, Vector3] = {}
	var sizes: Dictionary[int, Vector3] = {}
	var shoulder: int = -1
	var ahead: Vector3 = Vector3.FORWARD  # the way the mount looks, seen from the bone that holds the shoulder; its sign says to which side the wing rises


func update_wall_probes(delta: float) -> void:
	var target_l: float = 0.0
	var target_r: float = 0.0
	if is_flying and host_body != null and host_body.is_inside_tree() and host_body.get_world_3d() != null:
		var space: PhysicsDirectSpaceState3D = host_body.get_world_3d().direct_space_state
		if space != null:
			var half_span: float = maxf(1.8, wingspan_m * 0.52)
			var center_ws: Vector3 = host_body.global_position + Vector3(0.0, 1.15, 0.0)
			var right_ws: Vector3 = host_body.global_transform.basis.x.normalized()
			var ql: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(center_ws, center_ws - right_ws * half_span)
			ql.exclude = [host_body.get_rid()]
			var qr: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(center_ws, center_ws + right_ws * half_span)
			qr.exclude = [host_body.get_rid()]
			var hl: Dictionary = space.intersect_ray(ql)
			var hr: Dictionary = space.intersect_ray(qr)
			if not hl.is_empty():
				var dl: float = center_ws.distance_to(hl["position"] as Vector3)
				target_l = clampf(1.0 - (dl / half_span), 0.0, MAX_WALL_TUCK)
			if not hr.is_empty():
				var dr: float = center_ws.distance_to(hr["position"] as Vector3)
				target_r = clampf(1.0 - (dr / half_span), 0.0, MAX_WALL_TUCK)

	var l_rate: float = 11.8 if target_l > _left_tuck else 3.2
	var r_rate: float = 11.8 if target_r > _right_tuck else 3.2
	_left_tuck = lerpf(_left_tuck, target_l, minf(1.0, delta * l_rate))
	_right_tuck = lerpf(_right_tuck, target_r, minf(1.0, delta * r_rate))
	_dive_fold = lerpf(_dive_fold, clampf(dive_fold_target, 0.0, 1.0), minf(1.0, delta * 6.5))


func get_left_tuck_weight() -> float:
	return _left_tuck


func get_right_tuck_weight() -> float:
	return _right_tuck


func reset_state() -> void:
	_left_tuck = 0.0
	_right_tuck = 0.0
	_dive_fold = 0.0
	dive_fold_target = 0.0
	is_flying = false


func _process_modification_with_delta(_delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return
	if skel.get_instance_id() != _cached_skel_id:
		_learn_stoop(skel)
	_fold(skel, _left, maxf(_left_tuck, _dive_fold * DIVE_SHARE))
	_fold(skel, _right, maxf(_right_tuck, _dive_fold * DIVE_SHARE))


## Brings every bone of one wing by the share `weight` of the way to its place in the stoop.
func _fold(skel: Skeleton3D, wing: Wing, weight: float) -> void:
	if weight <= 0.004:
		return
	var share: float = minf(weight, 1.0)
	for bone: int in wing.turns:
		skel.set_bone_pose_rotation(bone, skel.get_bone_pose_rotation(bone).slerp(wing.turns[bone], share).normalized())
	for bone: int in wing.places:
		skel.set_bone_pose_position(bone, skel.get_bone_pose_position(bone).lerp(wing.places[bone], share))
	for bone: int in wing.sizes:
		skel.set_bone_pose_scale(bone, skel.get_bone_pose_scale(bone).lerp(wing.sizes[bone], share))
	if wing.shoulder >= 0:
		var rise: float = deg_to_rad(ARCH_DEG) * 4.0 * share * (1.0 - share)
		skel.set_bone_pose_rotation(wing.shoulder, (Quaternion(wing.ahead, rise) * skel.get_bone_pose_rotation(wing.shoulder)).normalized())


## Reads turns, places and stretches of all wing bones at the moment of the stoop at which the wing tips are closest to the middle of the body.
func _learn_stoop(skel: Skeleton3D) -> void:
	_cached_skel_id = skel.get_instance_id()
	_left = Wing.new()
	_right = Wing.new()
	var clip: Animation = _find_stoop_clip(skel)
	if clip == null:
		return
	var tracks: Dictionary[int, int] = {}
	var other: PackedInt32Array = PackedInt32Array()
	for t: int in range(clip.get_track_count()):
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			var bone: int = _wing_bone(skel, clip, t)
			if bone >= 0:
				tracks[bone] = t
		elif clip.track_get_type(t) == Animation.TYPE_POSITION_3D or clip.track_get_type(t) == Animation.TYPE_SCALE_3D:
			if _wing_bone(skel, clip, t) >= 0:
				other.append(t)
	var closest: float = INF
	var moment: float = 0.0
	for k: int in range(STOOP_SAMPLES):
		var time: float = clip.length * float(k) / float(STOOP_SAMPLES)
		var reach: float = maxf(_tip_reach(skel, clip, tracks, "L", time), _tip_reach(skel, clip, tracks, "R", time))
		if reach < closest:
			closest = reach
			moment = time
	for bone: int in range(skel.get_bone_count()):
		var bone_name: String = skel.get_bone_name(bone)
		if not bone_name.begins_with("Wing"):
			continue
		var wing: Wing = _wing_of(bone_name)
		if wing == null:
			continue
		# a bone that never turns in the clip has no track
		wing.turns[bone] = clip.rotation_track_interpolate(tracks[bone], moment) if tracks.has(bone) else skel.get_bone_rest(bone).basis.get_rotation_quaternion()
		if bone_name.begins_with("WingShoulder") and skel.get_bone_parent(bone) >= 0:
			wing.shoulder = bone
			wing.ahead = (skel.get_bone_global_rest(skel.get_bone_parent(bone)).basis.orthonormalized().inverse() * Vector3.FORWARD).normalized() * (1.0 if wing == _left else -1.0)
	for t: int in other:
		var bone: int = _wing_bone(skel, clip, t)
		var wing: Wing = _wing_of(skel.get_bone_name(bone))
		if wing == null:
			continue
		if clip.track_get_type(t) == Animation.TYPE_POSITION_3D:
			wing.places[bone] = clip.position_track_interpolate(t, moment)
		else:
			wing.sizes[bone] = clip.scale_track_interpolate(t, moment)


func _wing_of(bone_name: String) -> Wing:
	return _left if bone_name.ends_with("_L") else (_right if bone_name.ends_with("_R") else null)


## The wing bone that a track of the clip moves, or -1.
func _wing_bone(skel: Skeleton3D, clip: Animation, track: int) -> int:
	var bone_name: String = String(clip.track_get_path(track).get_concatenated_subnames())
	return skel.find_bone(bone_name) if bone_name.begins_with("Wing") else -1


## Distance of the wing tip from the middle of the body at one moment of the clip, with all other bones at rest.
func _tip_reach(skel: Skeleton3D, clip: Animation, tracks: Dictionary[int, int], side: String, time: float) -> float:
	var chain: PackedInt32Array = PackedInt32Array()
	var bone: int = skel.find_bone("WingTip_" + side)
	if bone < 0:
		bone = skel.find_bone("WingWrist_" + side)
	while bone >= 0 and skel.get_bone_name(bone).begins_with("Wing"):
		chain.append(bone)
		bone = skel.get_bone_parent(bone)
	var place: Transform3D = skel.get_bone_global_rest(bone) if bone >= 0 else Transform3D.IDENTITY
	for i: int in range(chain.size() - 1, -1, -1):
		var local: Transform3D = skel.get_bone_rest(chain[i])
		if tracks.has(chain[i]):
			local.basis = Basis(clip.rotation_track_interpolate(tracks[chain[i]], time))
		place = place * local
	return absf(place.origin.x)


func _find_stoop_clip(skel: Skeleton3D) -> Animation:
	var node: Node = skel
	while node != null and node != host_body:
		for player: Node in node.find_children("*", "AnimationPlayer", true, false):
			if (player as AnimationPlayer).has_animation(STOOP_CLIP):
				return (player as AnimationPlayer).get_animation(STOOP_CLIP)
		node = node.get_parent()
	return null
