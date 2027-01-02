class_name PrincessAppearance
extends Node

const CANONICAL_HEIGHT_M: float = 1.63
const MIN_HEIGHT_M: float = 1.48
const MAX_HEIGHT_M: float = 1.78

const SPINE_STRETCH_BONES: PackedStringArray = [
	"Spine", "Chest", "UpperChest", "Neck", "Head",
]

const LEG_STRETCH_BONES: PackedStringArray = [
	"LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot",
]

const ARM_STRETCH_BONES: PackedStringArray = [
	"LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand",
]

## From the foot to the head, for get_shaped_height.
const HEIGHT_BONES: PackedStringArray = [
	"LeftFoot", "LeftLowerLeg", "LeftUpperLeg", "Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
]

const JAW_MORPH_MAP: Dictionary = {
	&"pointy": "",
	&"round": "Face_Round",
	&"square": "Face_Square",
	&"heart": "Face_Heart",
	&"oval": "Face_Oval",
}

var _rig_root: Node3D = null
var _skeleton: Skeleton3D = null
var _mesh_instances: Array[MeshInstance3D] = []
var _canonical_local_rest: Array[Transform3D] = []
var _canonical_global_rest: Array[Transform3D] = []
var _topo_order: PackedInt32Array = PackedInt32Array()

var _hips_idx: int = -1
var _head_idx: int = -1
var _left_foot_idx: int = -1
var _left_shoulder_idx: int = -1
var _right_shoulder_idx: int = -1
var _left_upper_arm_idx: int = -1
var _right_upper_arm_idx: int = -1
var _left_upper_leg_idx: int = -1
var _right_upper_leg_idx: int = -1

var _hips_y0: float = 0.90
var _foot_y0: float = 0.08
var _head_y0: float = 1.45


func bind_rig(rig_root: Node3D) -> bool:
	if rig_root == null:
		return false
	_rig_root = rig_root
	_skeleton = _find_skeleton(rig_root)
	if _skeleton == null:
		return false

	_mesh_instances.clear()
	_collect_mesh_instances(rig_root, _mesh_instances)

	# Mandatory instance-local Skin duplication (AGENTS.md §3 #5)
	for mi: MeshInstance3D in _mesh_instances:
		if mi.skin != null:
			mi.skin = mi.skin.duplicate() as Skin

	var bone_count: int = _skeleton.get_bone_count()
	_canonical_local_rest.clear()
	_canonical_global_rest.clear()
	_canonical_local_rest.resize(bone_count)
	_canonical_global_rest.resize(bone_count)
	for i: int in range(bone_count):
		_canonical_local_rest[i] = _skeleton.get_bone_rest(i)
		_canonical_global_rest[i] = _skeleton.get_bone_global_rest(i)

	_topo_order = _build_topological_order(_skeleton)

	_hips_idx = _skeleton.find_bone("Hips")
	_head_idx = _skeleton.find_bone("Head")
	_left_foot_idx = _skeleton.find_bone("LeftFoot")
	_left_shoulder_idx = _skeleton.find_bone("LeftShoulder")
	_right_shoulder_idx = _skeleton.find_bone("RightShoulder")
	_left_upper_arm_idx = _skeleton.find_bone("LeftUpperArm")
	_right_upper_arm_idx = _skeleton.find_bone("RightUpperArm")
	_left_upper_leg_idx = _skeleton.find_bone("LeftUpperLeg")
	_right_upper_leg_idx = _skeleton.find_bone("RightUpperLeg")

	if _hips_idx >= 0:
		_hips_y0 = _canonical_global_rest[_hips_idx].origin.y
	if _left_foot_idx >= 0:
		_foot_y0 = _canonical_global_rest[_left_foot_idx].origin.y
	if _head_idx >= 0:
		_head_y0 = _canonical_global_rest[_head_idx].origin.y

	return true


func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_mesh_instances() -> Array[MeshInstance3D]:
	return _mesh_instances


func register_garment_mesh(mi: MeshInstance3D) -> void:
	if mi == null:
		return
	if mi.skin != null:
		mi.skin = mi.skin.duplicate() as Skin
	if not _mesh_instances.has(mi):
		_mesh_instances.append(mi)


func unregister_garment_mesh(mi: MeshInstance3D) -> void:
	if mi == null:
		return
	var idx: int = _mesh_instances.find(mi)
	if idx >= 0:
		_mesh_instances.remove_at(idx)


func reset_all_morphs() -> void:
	for mi: MeshInstance3D in _mesh_instances:
		if mi.mesh == null:
			continue
		for i: int in range(mi.mesh.get_blend_shape_count()):
			mi.set_blend_shape_value(i, 0.0)


func set_morph(morph_name: String, weight: float) -> void:
	for mi: MeshInstance3D in _mesh_instances:
		var idx: int = mi.find_blend_shape_by_name(morph_name)
		if idx >= 0:
			mi.set_blend_shape_value(idx, weight)


func apply_jaw_shape(jaw_shape: StringName, strength: float = 1.0) -> void:
	for key: Variant in JAW_MORPH_MAP.keys():
		var mname: String = String(JAW_MORPH_MAP[key])
		if not mname.is_empty():
			set_morph(mname, 0.0)
	var active_morph: String = String(JAW_MORPH_MAP.get(jaw_shape, ""))
	if not active_morph.is_empty():
		set_morph(active_morph, clampf(strength, 0.0, 1.0))


func apply_body_proportions(
	height_m: float = CANONICAL_HEIGHT_M,
	stocky_slender: float = 0.0,
	muscle_mass: float = 0.0,
	fat_mass: float = 0.0,
	inseam_ratio: float = 0.0
) -> void:
	if _skeleton == null or _rig_root == null:
		return

	var h: float = clampf(height_m, MIN_HEIGHT_M, MAX_HEIGHT_M)
	var s: float = clampf(stocky_slender, -1.0, 1.0)
	var m: float = clampf(muscle_mass, 0.0, 1.0)
	var f: float = clampf(fat_mass, 0.0, 1.0)
	var inseam: float = clampf(inseam_ratio, -1.0, 1.0)

	# 1. Orthogonal macro BlendShapes
	set_morph("Body_Muscle_Mass", m)
	set_morph("Body_Fat_Mass", f)
	set_morph("Body_Frame_Stocky", maxf(0.0, s))
	set_morph("Body_Frame_Slender", maxf(0.0, -s))
	set_morph("Height_Short", clampf((CANONICAL_HEIGHT_M - h) / 0.15, 0.0, 1.0))
	set_morph("Height_Tall", clampf((h - CANONICAL_HEIGHT_M) / 0.15, 0.0, 1.0))

	# 2. Constant-Height Skeletal Proportion Solver (inseam_ratio adjusts pure leg/torso ratio with 0 width bleed)
	var leg_factor: float = clampf(1.0 - 0.095 * s + 0.095 * inseam, 0.84, 1.16)
	var arm_factor: float = clampf(1.0 - 0.090 * s + 0.040 * inseam, 0.85, 1.14)
	var leg_span0: float = maxf(0.1, _hips_y0 - _foot_y0)
	var torso_span0: float = maxf(0.1, _head_y0 - _hips_y0)
	var delta_hips_y: float = (leg_factor - 1.0) * leg_span0
	var torso_factor: float = 1.0 - (delta_hips_y / torso_span0)

	var h_t: float = clampf((h - MIN_HEIGHT_M) / (MAX_HEIGHT_M - MIN_HEIGHT_M), 0.0, 1.0)
	var head_scale: float = lerpf(1.045, 0.97, h_t)

	var bone_count: int = _skeleton.get_bone_count()
	var target_global_origins: PackedVector3Array = PackedVector3Array()
	target_global_origins.resize(bone_count)

	for i: int in _topo_order:
		var bone_name: String = _skeleton.get_bone_name(i)
		var parent_idx: int = _skeleton.get_bone_parent(i)
		var orig_global_pos: Vector3 = _canonical_global_rest[i].origin

		if parent_idx < 0:
			var root_pos: Vector3 = orig_global_pos
			if i == _hips_idx:
				root_pos.y += delta_hips_y
			target_global_origins[i] = root_pos
			_skeleton.set_bone_rest(i, Transform3D(_canonical_local_rest[i].basis, root_pos))
			continue

		var parent_orig_pos: Vector3 = _canonical_global_rest[parent_idx].origin
		var orig_delta: Vector3 = orig_global_pos - parent_orig_pos

		if i == _hips_idx:
			orig_delta.y += delta_hips_y
		elif SPINE_STRETCH_BONES.has(bone_name):
			orig_delta.y *= torso_factor
		elif i == _left_upper_leg_idx or i == _right_upper_leg_idx:
			var side_sign: float = 1.0 if orig_global_pos.x >= 0.0 else -1.0
			orig_delta.x += side_sign * 0.007 * s
			orig_delta.y *= leg_factor
		elif LEG_STRETCH_BONES.has(bone_name):
			orig_delta *= leg_factor
		elif i == _left_shoulder_idx or i == _right_shoulder_idx:
			var side_sign: float = 1.0 if orig_global_pos.x >= 0.0 else -1.0
			orig_delta.x += side_sign * 0.010 * s
		elif i == _left_upper_arm_idx or i == _right_upper_arm_idx:
			var side_sign: float = 1.0 if orig_global_pos.x >= 0.0 else -1.0
			orig_delta.x += side_sign * 0.008 * s
		elif ARM_STRETCH_BONES.has(bone_name):
			orig_delta *= arm_factor

		var new_global_pos: Vector3 = target_global_origins[parent_idx] + orig_delta
		target_global_origins[i] = new_global_pos

		var parent_global_new: Transform3D = Transform3D(
			_canonical_global_rest[parent_idx].basis,
			target_global_origins[parent_idx]
		)
		var local_pos: Vector3 = parent_global_new.affine_inverse() * new_global_pos
		var rest_basis: Basis = _canonical_local_rest[i].basis
		if i == _head_idx:
			rest_basis = rest_basis.scaled(Vector3.ONE * head_scale)
		_skeleton.set_bone_rest(i, Transform3D(rest_basis, local_pos))

	# Reset poses to the new instance-local bone rests (keeping canonical Skin inverse bind poses)
	# so BoneAttachment3D (HairRoot), SpringBoneSimulator3D, and animations inherit exact proportions.
	_skeleton.reset_bone_poses()
	_skeleton.force_update_all_bone_transforms()
	_skeleton.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)

	# 3. Overall height scaling keeping exact crown height == height_m
	var crown_offset_above_head: float = maxf(0.05, CANONICAL_HEIGHT_M - _head_y0)
	var canonical_crown_y: float = _head_y0 + crown_offset_above_head * head_scale
	var height_scale: float = h / canonical_crown_y
	_rig_root.scale = Vector3.ONE * height_scale


## Where a point of the legs or the trunk that lies at the height `y` in the model lies with the current proportions:
## a slender frame or a longer inseam raises the trunk. Before the rig is scaled to the body height.
func get_shaped_height(y: float) -> float:
	var knot: Vector2 = Vector2(_foot_y0, 0.0)      # height in the middle of a bone, and how far that bone rose
	if _skeleton == null or _canonical_global_rest.is_empty() or y <= knot.x:
		return y
	for i: int in range(HEIGHT_BONES.size() - 1):
		var a: int = _skeleton.find_bone(HEIGHT_BONES[i])
		var b: int = _skeleton.find_bone(HEIGHT_BONES[i + 1])
		if a < 0 or b < 0:
			continue
		var bone: int = b if HEIGHT_BONES[i + 1].begins_with("Left") else a   # the bones of a leg point down
		var next: Vector2 = Vector2(0.5 * (_canonical_global_rest[a].origin.y + _canonical_global_rest[b].origin.y),
				_skeleton.get_bone_global_rest(bone).origin.y - _canonical_global_rest[bone].origin.y)
		if y < next.x:
			return y + lerpf(knot.y, next.y, inverse_lerp(knot.x, next.x, y))
		knot = next
	return y + knot.y


## How far apart the arms start with the current frame, as a share of the model's shoulders.
func get_shoulder_share() -> float:
	if _skeleton == null or _canonical_global_rest.is_empty() or _left_upper_arm_idx < 0:
		return 1.0
	return _skeleton.get_bone_global_rest(_left_upper_arm_idx).origin.x / _canonical_global_rest[_left_upper_arm_idx].origin.x


func apply_morphs_only(profile: PrincessProfile) -> void:
	if profile == null:
		return
	reset_all_morphs()
	for morph_name: String in PrincessProfile.CANONICAL_MORPH_NAMES:
		var w: float = profile.get_morph(morph_name)
		if absf(w) > 0.0001:
			set_morph(morph_name, w)
	if not profile.jaw_shape.is_empty() and profile.jaw_shape != &"pointy":
		apply_jaw_shape(profile.jaw_shape, 1.0)
	var h: float = clampf(profile.height_meters, MIN_HEIGHT_M, MAX_HEIGHT_M)
	var s: float = clampf(profile.stocky_slender, -1.0, 1.0)
	var m: float = clampf(profile.muscle_mass, 0.0, 1.0)
	var f: float = clampf(profile.fat_mass, 0.0, 1.0)
	set_morph("Body_Muscle_Mass", m)
	set_morph("Body_Fat_Mass", f)
	set_morph("Body_Frame_Stocky", maxf(0.0, s))
	set_morph("Body_Frame_Slender", maxf(0.0, -s))
	set_morph("Height_Short", clampf((CANONICAL_HEIGHT_M - h) / 0.15, 0.0, 1.0))
	set_morph("Height_Tall", clampf((h - CANONICAL_HEIGHT_M) / 0.15, 0.0, 1.0))


func apply_profile(profile: PrincessProfile) -> void:
	if profile == null:
		return
	reset_all_morphs()
	for morph_name: String in PrincessProfile.CANONICAL_MORPH_NAMES:
		var w: float = profile.get_morph(morph_name)
		if absf(w) > 0.0001:
			set_morph(morph_name, w)
	if not profile.jaw_shape.is_empty() and profile.jaw_shape != &"pointy":
		apply_jaw_shape(profile.jaw_shape, 1.0)
	apply_body_proportions(
		profile.height_meters,
		profile.stocky_slender,
		profile.muscle_mass,
		profile.fat_mass,
		profile.inseam_ratio
	)


func get_bone_global_pose_sync(bone_idx: int) -> Transform3D:
	if _skeleton == null or bone_idx < 0 or bone_idx >= _skeleton.get_bone_count():
		return Transform3D.IDENTITY
	var chain: PackedInt32Array = PackedInt32Array()
	var cur: int = bone_idx
	while cur >= 0:
		chain.append(cur)
		cur = _skeleton.get_bone_parent(cur)
	var global_xform: Transform3D = Transform3D.IDENTITY
	for k: int in range(chain.size() - 1, -1, -1):
		global_xform = global_xform * _skeleton.get_bone_pose(chain[k])
	return global_xform


func get_predicted_crown_height_m() -> float:
	if _skeleton == null or _rig_root == null or _head_idx < 0:
		return CANONICAL_HEIGHT_M
	var head_global_y: float = get_bone_global_pose_sync(_head_idx).origin.y
	var head_sc: float = _skeleton.get_bone_pose_scale(_head_idx).y
	var crown_local_y: float = head_global_y + (CANONICAL_HEIGHT_M - _head_y0) * head_sc
	return crown_local_y * _rig_root.scale.y


func get_predicted_foot_sole_y_m() -> float:
	if _skeleton == null or _rig_root == null or _left_foot_idx < 0:
		return 0.0
	var foot_global_y: float = get_bone_global_pose_sync(_left_foot_idx).origin.y
	return (foot_global_y - _foot_y0) * _rig_root.scale.y


func _build_topological_order(skel: Skeleton3D) -> PackedInt32Array:
	var n: int = skel.get_bone_count()
	var visited: Array[bool] = []
	visited.resize(n)
	visited.fill(false)
	var order: PackedInt32Array = PackedInt32Array()
	for i: int in range(n):
		_visit_bone(skel, i, visited, order)
	return order


func _visit_bone(skel: Skeleton3D, idx: int, visited: Array[bool], order: PackedInt32Array) -> void:
	if idx < 0 or visited[idx]:
		return
	var parent_idx: int = skel.get_bone_parent(idx)
	if parent_idx >= 0 and not visited[parent_idx]:
		_visit_bone(skel, parent_idx, visited, order)
	visited[idx] = true
	order.append(idx)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found: Skeleton3D = _find_skeleton(child)
		if found != null:
			return found
	return null


func _collect_mesh_instances(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_mesh_instances(child, out_list)
