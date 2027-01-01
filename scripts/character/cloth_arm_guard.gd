@tool
extends RefCounted

## Tells the cloth shaders where her upper arms are and how thick her sleeves are, so that an open cape lies over them
## when an elbow swings back (shaders/cloth_arm_guard.gdshaderinc). Used by LayeredClothPhysicsModifier3D.

## Room between sleeve and cape in metres. The panels of a cape are long, and when an arm swings, the elbow would stick out
## through the middle of one with less. While the arms hang down, the cape hangs as modelled.
const ROOM: float = 0.005
const ELBOW_ROOM: float = 0.020
## Half the width of the tent in the shader, in radii, squared
const TENT_WIDTH_SQ: float = 3.0625
const SIDES: PackedStringArray = ["Left", "Right"]

var _sleeve_meshes: Array[MeshInstance3D] = []
var _sleeve_radius: Vector2 = Vector2.ZERO
var _has_to_measure: bool = true


## What she wears on her arms under the cape
func set_sleeve_meshes(meshes: Array[MeshInstance3D]) -> void:
	_sleeve_meshes = meshes
	_has_to_measure = true


## The sleeves are measured with the next update, because their fitting morphs may still change in this frame.
func measure_again() -> void:
	_has_to_measure = true


## arm_radius: her bare arm
func update(skel: Skeleton3D, cape: ContinuumClothLattice, arm_radius: float) -> void:
	if _has_to_measure:
		_has_to_measure = false
		_sleeve_radius = _measure_sleeves(skel)
	var chest: Basis = (skel.get_bone_global_pose(cape.parent_bone_idx) * cape.parent_bind_inv).basis.orthonormalized()
	var shoulders: PackedVector4Array = PackedVector4Array()
	var elbows: PackedVector4Array = PackedVector4Array()
	for side: String in SIDES:
		var upper: int = skel.find_bone(side + "UpperArm")
		var lower: int = skel.find_bone(side + "LowerArm")
		if upper < 0 or lower < 0:
			return
		var shoulder: Vector3 = skel.get_bone_global_pose(upper).origin
		var elbow: Vector3 = skel.get_bone_global_pose(lower).origin
		var away_from_hanging: float = smoothstep(0.10, 0.30, 1.0 + shoulder.direction_to(elbow).dot(chest.y))
		shoulders.append(_with_radius(shoulder, maxf(_sleeve_radius.x, arm_radius) + ROOM))
		elbows.append(_with_radius(elbow, maxf(_sleeve_radius.y, arm_radius) + lerpf(ROOM, ELBOW_ROOM, away_from_hanging)))
	for sm: ShaderMaterial in cape.bound_materials:
		if is_instance_valid(sm):
			sm.set_shader_parameter("arm_guard_shoulder_l", shoulders[0])
			sm.set_shader_parameter("arm_guard_elbow_l", elbows[0])
			sm.set_shader_parameter("arm_guard_shoulder_r", shoulders[1])
			sm.set_shader_parameter("arm_guard_elbow_r", elbows[1])
			sm.set_shader_parameter("arm_guard_back", chest.z)
			sm.set_shader_parameter("arm_guard_up", chest.y)


func release(cape: ContinuumClothLattice) -> void:
	for sm: ShaderMaterial in cape.bound_materials:
		if is_instance_valid(sm):
			sm.set_shader_parameter("arm_guard_elbow_l", Vector4.ZERO)


static func _with_radius(point: Vector3, radius: float) -> Vector4:
	return Vector4(point.x, point.y, point.z, radius)


## How far the tent of the shader has to stand off her upper arm to cover all sleeves: x at the shoulder, y at the elbow
func _measure_sleeves(skel: Skeleton3D) -> Vector2:
	var widest: Vector2 = Vector2.ZERO
	for mi: MeshInstance3D in _sleeve_meshes:
		if not is_instance_valid(mi) or mi.skin == null or not (mi.mesh is ArrayMesh):
			continue
		for side: String in SIDES:
			var lower: int = skel.find_bone(side + "LowerArm")
			if lower < 0:
				continue
			var elbow: Vector3 = skel.get_bone_rest(lower).origin # seen from the upper arm
			var upper_bind: int = -1
			var is_arm: PackedByteArray = PackedByteArray()
			is_arm.resize(mi.skin.get_bind_count())
			for bi: int in range(mi.skin.get_bind_count()):
				var bone_name: String = mi.skin.get_bind_name(bi)
				if bone_name == side + "UpperArm":
					upper_bind = bi
				is_arm[bi] = 1 if bone_name == side + "UpperArm" or bone_name == side + "LowerArm" else 0
			if upper_bind < 0:
				continue
			var to_arm: Transform3D = mi.skin.get_bind_pose(upper_bind)
			for si: int in range((mi.mesh as ArrayMesh).get_surface_count()):
				widest = widest.max(_measure_surface(mi, si, is_arm, to_arm, elbow))
	return widest


static func _measure_surface(mi: MeshInstance3D, surface: int, is_arm: PackedByteArray, to_arm: Transform3D, elbow: Vector3) -> Vector2:
	var mesh: ArrayMesh = mi.mesh as ArrayMesh
	var arrays: Array = mesh.surface_get_arrays(surface)
	if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
		return Vector2.ZERO
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] as PackedInt32Array
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
	var per_vert: int = bones.size() / maxi(1, verts.size())
	var on_arm: PackedInt32Array = PackedInt32Array()
	for vi: int in range(verts.size()):
		var w: float = 0.0
		for k: int in range(vi * per_vert, (vi + 1) * per_vert):
			if bones[k] < is_arm.size() and is_arm[bones[k]] == 1:
				w += weights[k]
		if w > 0.5:
			on_arm.append(vi)
	if on_arm.is_empty():
		return Vector2.ZERO

	var pts: PackedVector3Array = PackedVector3Array()
	for vi: int in on_arm:
		pts.append(verts[vi])
	var shapes: Array = mesh.surface_get_blend_shape_arrays(surface) if mesh.get_blend_shape_count() > 0 else []
	for bi: int in range(shapes.size()):
		var value: float = mi.get_blend_shape_value(bi)
		if absf(value) <= 0.0005:
			continue
		var shape: PackedVector3Array = (shapes[bi] as Array)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var is_offset: bool = mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
		for i: int in range(on_arm.size()):
			pts[i] += (shape[on_arm[i]] - (Vector3.ZERO if is_offset else verts[on_arm[i]])) * value

	# The side of the sleeve that the cape lies on: her back in the rest pose. An arm also turns around itself, so look to both sides of it, too.
	var axis: Vector3 = elbow.normalized()
	var to_back: Vector3 = (to_arm.basis * Vector3.BACK).slide(axis).normalized()
	var lifts: PackedVector3Array = PackedVector3Array([to_back, to_back.rotated(axis, PI / 4.0), to_back.rotated(axis, -PI / 4.0)])
	var widest: Vector2 = Vector2.ZERO
	for p: Vector3 in pts:
		var rel: Vector3 = to_arm * p
		var along: float = rel.dot(axis) / elbow.length()
		if along < 0.0 or along > 1.15:
			continue
		var off: Vector3 = rel.slide(axis)
		var radius: float = 0.0
		for lift: Vector3 in lifts:
			var height: float = off.dot(lift)
			var beside_sq: float = maxf(0.0, off.length_squared() - height * height)
			radius = maxf(radius, 0.5 * (height + sqrt(height * height + 4.0 * beside_sq / TENT_WIDTH_SQ)))
		if along < 0.5:
			widest.x = maxf(widest.x, radius)
		else:
			widest.y = maxf(widest.y, radius)
	return widest
