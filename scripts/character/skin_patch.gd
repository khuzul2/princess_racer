extends RefCounted
## Part of the body or of a garment, kept in memory: where its points lie on her figure, without a pose.
##
## Jewellery is laid on her with it (wrist_fit.gd, neck_fit.gd). Reading a mesh back from the graphics card makes the game wait
## for the picture, so every part is read once and then only calculated.

const SkinPatch = preload("res://scripts/character/skin_patch.gd")

## Points of the mesh on the standard figure, in the space of the bone the patch was made for
var standard: PackedVector3Array = PackedVector3Array()
var tris: PackedInt32Array = PackedInt32Array()
var _bone: int = -1
var _points: PackedVector3Array = PackedVector3Array()
## For every point `_influences` binds of the skin and their weights
var _influences: int = 4
var _binds: PackedInt32Array = PackedInt32Array()
var _weights: PackedFloat32Array = PackedFloat32Array()
## Blend shape -> how far it moves each point. Those that leave the patch alone are not here.
var _moves: Dictionary = {}

static var _kept: Dictionary = {}


## The points of `cloth` for which `inside` says yes. It is asked for places on the standard figure in the space of `bone`.
## The patch is kept under `spot`.
static func of(cloth: MeshInstance3D, skel: Skeleton3D, bone: int, spot: String, inside: Callable) -> SkinPatch:
	var mesh: ArrayMesh = cloth.mesh as ArrayMesh
	var key: String = "%s %s" % [mesh.resource_path if not mesh.resource_path.is_empty() else str(mesh.get_instance_id()), spot]
	if _kept.has(key):
		return _kept[key] as SkinPatch
	var patch: SkinPatch = SkinPatch.new()
	patch._bone = bone
	var to_bone: Transform3D = standard_place(cloth, skel, bone).affine_inverse()
	for s: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		var all: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		patch._influences = bones.size() / all.size()
		var number: PackedInt32Array = PackedInt32Array()
		number.resize(all.size())
		number.fill(-1)
		var kept: PackedInt32Array = PackedInt32Array()
		for i: int in range(all.size()):
			var p: Vector3 = to_bone * all[i]
			if inside.call(p):
				number[i] = patch._points.size()
				patch._points.append(all[i])
				patch.standard.append(p)
				patch._binds.append_array(bones.slice(i * patch._influences, (i + 1) * patch._influences))
				patch._weights.append_array(weights.slice(i * patch._influences, (i + 1) * patch._influences))
				kept.append(i)
		if kept.is_empty():
			continue
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t: int in range(0, index.size(), 3):
			if number[index[t]] >= 0 and number[index[t + 1]] >= 0 and number[index[t + 2]] >= 0:
				patch.tris.append_array([number[index[t]], number[index[t + 1]], number[index[t + 2]]])
		var shapes: Array = mesh.surface_get_blend_shape_arrays(s)
		for b: int in range(shapes.size()):
			var moved: PackedVector3Array = shapes[b][Mesh.ARRAY_VERTEX]
			var moves: PackedVector3Array = patch._moves.get(mesh.get_blend_shape_name(b), PackedVector3Array())
			for i: int in kept:
				moves.append(moved[i] - (all[i] if mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED else Vector3.ZERO))
			patch._moves[mesh.get_blend_shape_name(b)] = moves
	for shape: StringName in patch._moves.keys():
		var most: float = 0.0
		for move: Vector3 in patch._moves[shape] as PackedVector3Array:
			most = maxf(most, move.length_squared())
		if most < 1e-10:
			patch._moves.erase(shape)
	_kept[key] = patch
	return patch


## Only the points with these numbers, in this order and without triangles
func only(numbers: PackedInt32Array) -> SkinPatch:
	var part: SkinPatch = SkinPatch.new()
	part._bone = _bone
	part._influences = _influences
	for i: int in numbers:
		part.standard.append(standard[i])
		part._points.append(_points[i])
		part._binds.append_array(_binds.slice(i * _influences, (i + 1) * _influences))
		part._weights.append_array(_weights.slice(i * _influences, (i + 1) * _influences))
	for shape: StringName in _moves:
		var moves: PackedVector3Array = PackedVector3Array()
		for i: int in numbers:
			moves.append((_moves[shape] as PackedVector3Array)[i])
		part._moves[shape] = moves
	return part


## The points with her own proportions, in the space of the bone
func worn(cloth: MeshInstance3D, skel: Skeleton3D) -> PackedVector3Array:
	var out: PackedVector3Array = _points.duplicate()
	for shape: StringName in _moves:
		var w: float = cloth.get_blend_shape_value(cloth.find_blend_shape_by_name(shape))
		if absf(w) > 0.0001:
			var moves: PackedVector3Array = _moves[shape]
			for i: int in range(out.size()):
				out[i] += moves[i] * w
	var to_bone: Array[Transform3D] = []
	var from_rest: Transform3D = skel.get_bone_global_rest(_bone).affine_inverse()
	for i: int in range(cloth.skin.get_bind_count()):
		var bone: int = bone_of_bind(cloth.skin, i, skel)
		to_bone.append(from_rest * skel.get_bone_global_rest(bone) * cloth.skin.get_bind_pose(i) if bone >= 0 else Transform3D.IDENTITY)
	for i: int in range(out.size()):
		var p: Vector3 = Vector3.ZERO
		for j: int in range(i * _influences, (i + 1) * _influences):
			if _weights[j] > 0.0:
				p += (to_bone[_binds[j]] * out[i]) * _weights[j]
		out[i] = p
	return out


## Where a bone is on the standard figure, in the space of the mesh
static func standard_place(cloth: MeshInstance3D, skel: Skeleton3D, bone: int) -> Transform3D:
	for i: int in range(cloth.skin.get_bind_count()):
		if bone_of_bind(cloth.skin, i, skel) == bone:
			return cloth.skin.get_bind_pose(i).affine_inverse()
	return Transform3D.IDENTITY


static func bone_of_bind(skin: Skin, i: int, skel: Skeleton3D) -> int:
	var bone_name: StringName = skin.get_bind_name(i)
	return skel.find_bone(bone_name) if not bone_name.is_empty() else skin.get_bind_bone(i)


## What a fit depends on: the same numbers mean that nothing has to be done again.
static func figure(cloth: MeshInstance3D) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array([float(cloth.mesh.get_instance_id() % 1000003)])
	for b: int in range(cloth.get_blend_shape_count()):
		out.append(cloth.get_blend_shape_value(b))
	return out
