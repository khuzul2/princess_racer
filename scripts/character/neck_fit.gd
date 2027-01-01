extends RefCounted
## Lays a necklace on her own neck and shoulders.
##
## The necklaces are modelled on the skin of the standard figure. Strong shoulders rise along the neck, narrow ones fall away
## from it, and the chain would sink in or hang in the air. Here every link goes straight out or in until it has the same
## distance to her skin as on the standard figure. Pearls, stones and clasps keep their shape, and a pendant goes with the end
## of the chain it hangs on.

const SkinPatch = preload("res://scripts/character/skin_patch.gd")

## Skin up to this far from a link says which way is out.
const REACH: float = 0.020
## Her skin is looked for from this far outside a link to this far inside.
const OUTSIDE: float = 0.050
const INSIDE: float = 0.060
## A separate part no longer than this keeps its shape. Longer ones, such as a cord, are moved in pieces of CORD.
const SOLID: float = 0.022
const CORD: float = 0.006
## The skin that is kept for a necklace: this far around it, but not up to the chin.
const KEPT: float = 0.050
const KEPT_ABOVE: float = 0.035
const AS_MADE: StringName = &"neck_fit_as_made"
const DONE_FOR: StringName = &"neck_fit_done_for"

static var _necklaces: Dictionary = {}


## One mesh of a necklace as it was modelled, and how it follows the skin.
class Made extends RefCounted:
	## For every surface its arrays, and the number of the part each point belongs to
	var surfaces: Array[Array] = []
	var part_of: Array[PackedInt32Array] = []
	var skin: SkinPatch = null
	## For every part its place on the standard figure, which way is out, and how far it is from the skin (NAN: no skin there)
	var places: PackedVector3Array = PackedVector3Array()
	var outwards: PackedVector3Array = PackedVector3Array()
	var heights: PackedFloat32Array = PackedFloat32Array()
	## Bone at the top of a pendant -> [the part where it hangs, the part in its middle, its rest]
	var hanging: Dictionary = {}


## place: where the necklace sits on the standard figure, in the space of `bone`.
static func fit(necklace: Node3D, place: Transform3D, body: MeshInstance3D, skel: Skeleton3D, bone: int) -> void:
	if body == null or body.skin == null or not (body.mesh is ArrayMesh) or bone < 0:
		return
	var done_for: PackedFloat32Array = SkinPatch.figure(body)
	for axis: Vector3 in [place.origin, place.basis.x, place.basis.y, skel.get_bone_global_rest(bone).origin]:
		done_for.append_array([axis.x, axis.y, axis.z])
	if necklace.has_meta(DONE_FOR) and necklace.get_meta(DONE_FOR) == done_for:
		return
	necklace.set_meta(DONE_FOR, done_for)
	for n: Node in necklace.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if not mi.has_meta(AS_MADE):
			mi.set_meta(AS_MADE, [mi.mesh, mi.skin])
		var mesh: ArrayMesh = mi.get_meta(AS_MADE)[0] as ArrayMesh
		if mesh == null:
			continue
		var to_bone: Transform3D = place
		var chain: Array[Node3D] = []
		var up: Node = mi
		while up != necklace and up is Node3D:
			chain.push_front(up as Node3D)
			up = up.get_parent()
		for node: Node3D in chain:
			to_bone = to_bone * node.transform
		var bones: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D
		_put_back(bones)
		var made: Made = _made_of(mesh, to_bone, bones, body, skel, bone)
		_lay(mi, made, to_bone, bones, body, skel)


static func _lay(mi: MeshInstance3D, made: Made, to_bone: Transform3D, bones: Skeleton3D, body: MeshInstance3D, skel: Skeleton3D) -> void:
	var surface: TriangleMesh = _surface(made.skin.worn(body, skel), made.skin.tris)
	var moves: PackedVector3Array = PackedVector3Array()
	for part: int in range(made.places.size()):
		var height: float = _height(surface, made.places[part], made.outwards[part])
		moves.append(Vector3.ZERO if is_nan(height) or is_nan(made.heights[part]) else made.outwards[part] * (made.heights[part] - height))
	for top: int in made.hanging:
		# A pendant follows its chain, and comes out further where her chest does
		var hook: int = made.hanging[top][0]
		var middle: int = made.hanging[top][1]
		moves[hook] += made.outwards[middle] * maxf(0.0, (moves[middle] - moves[hook]).dot(made.outwards[middle]))
	var back: Basis = to_bone.basis.inverse()
	for part: int in range(moves.size()):
		moves[part] = back * moves[part]
	var as_made: ArrayMesh = mi.get_meta(AS_MADE)[0] as ArrayMesh
	var mesh: ArrayMesh = ArrayMesh.new()
	for s: int in range(made.surfaces.size()):
		var arrays: Array = made.surfaces[s].duplicate()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
		var part_of: PackedInt32Array = made.part_of[s]
		for i: int in range(points.size()):
			points[i] += moves[part_of[i]]
		arrays[Mesh.ARRAY_VERTEX] = points
		var wide: bool = arrays[Mesh.ARRAY_BONES] is PackedInt32Array and (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size() == 8 * points.size()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if wide else 0)
		mesh.surface_set_name(s, as_made.surface_get_name(s))
		mesh.surface_set_material(s, as_made.surface_get_material(s))
	mi.mesh = mesh
	# A pendant swings around the place where it hangs now
	var skin_as_made: Skin = mi.get_meta(AS_MADE)[1] as Skin
	if bones == null or skin_as_made == null or made.hanging.is_empty():
		return
	var skin: Skin = skin_as_made.duplicate() as Skin
	for top: int in made.hanging:
		var move: Vector3 = moves[int(made.hanging[top][0])]
		var rest: Transform3D = made.hanging[top][2]
		var parent: int = bones.get_bone_parent(top)
		rest.origin += bones.get_bone_global_rest(parent).basis.inverse() * move if parent >= 0 else move
		bones.set_bone_rest(top, rest)
		bones.set_bone_pose_position(top, rest.origin)
		for i: int in range(skin.get_bind_count()):
			if _top_of(bones, SkinPatch.bone_of_bind(skin, i, bones)) == top:
				skin.set_bind_pose(i, skin_as_made.get_bind_pose(i) * Transform3D(Basis.IDENTITY, -move))
	mi.skin = skin


static func _made_of(mesh: ArrayMesh, to_bone: Transform3D, bones: Skeleton3D, body: MeshInstance3D, skel: Skeleton3D, bone: int) -> Made:
	var key: String = "%s %.3v %.3v" % [mesh.resource_path if not mesh.resource_path.is_empty() else str(mesh.get_instance_id()), to_bone.origin, to_bone.basis.get_scale()]
	if _necklaces.has(key):
		return _necklaces[key] as Made
	var made: Made = Made.new()
	_find_parts(made, mesh, to_bone, bones)
	var box: AABB = AABB(made.places[0], Vector3.ZERO)
	for p: Vector3 in made.places:
		box = box.expand(p)
	box = box.grow(KEPT)
	box.size.y -= KEPT - KEPT_ABOVE
	made.skin = SkinPatch.of(body, skel, bone, "under " + key, func(p: Vector3) -> bool: return box.has_point(p))
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(made.skin.standard.size())
	for t: int in range(0, made.skin.tris.size(), 3):
		var a: Vector3 = made.skin.standard[made.skin.tris[t]]
		var n: Vector3 = (made.skin.standard[made.skin.tris[t + 2]] - a).cross(made.skin.standard[made.skin.tris[t + 1]] - a)
		for k: int in range(3):
			normals[made.skin.tris[t + k]] += n
	var surface: TriangleMesh = _surface(made.skin.standard, made.skin.tris)
	for p: Vector3 in made.places:
		var out: Vector3 = Vector3.ZERO
		var nearest: int = 0
		for i: int in range(made.skin.standard.size()):
			var away: float = p.distance_squared_to(made.skin.standard[i])
			if away < REACH * REACH:
				out += normals[i].normalized() * (1.0 - away / (REACH * REACH))
			if away < p.distance_squared_to(made.skin.standard[nearest]):
				nearest = i
		made.outwards.append((out if out.length_squared() > 0.01 else normals[nearest]).normalized())
		made.heights.append(_height(surface, p, made.outwards[-1]))
	_necklaces[key] = made
	return made


## In centimetres: in metres the engine takes small triangles for parallel to a short ray and misses them.
static func _surface(points: PackedVector3Array, tris: PackedInt32Array) -> TriangleMesh:
	var corners: PackedVector3Array = PackedVector3Array()
	corners.resize(tris.size())
	for i: int in range(tris.size()):
		corners[i] = points[tris[i]] * 100.0
	var surface: TriangleMesh = TriangleMesh.new()
	surface.create_from_faces(corners)
	return surface


## How far `p` is outside the surface, in the direction `out`. NAN where there is none.
static func _height(surface: TriangleMesh, p: Vector3, out: Vector3) -> float:
	var hit: Dictionary = surface.intersect_segment((p + out * OUTSIDE) * 100.0, (p - out * INSIDE) * 100.0)
	return (p - (hit["position"] as Vector3) * 0.01).dot(out) if not hit.is_empty() else NAN


## Takes the mesh apart: which points move together, and where the middle of each part is.
## The bones of the pendants were moved for the figure before: everything is measured from where they were modelled.
static func _put_back(bones: Skeleton3D) -> void:
	if bones == null:
		return
	if not bones.has_meta(AS_MADE):
		var rests: Array[Transform3D] = []
		for b: int in range(bones.get_bone_count()):
			rests.append(bones.get_bone_rest(b))
		bones.set_meta(AS_MADE, rests)
	var as_made: Array[Transform3D] = bones.get_meta(AS_MADE)
	for b: int in range(as_made.size()):
		if bones.get_bone_rest(b) != as_made[b]:
			bones.set_bone_rest(b, as_made[b])


static func _find_parts(made: Made, mesh: ArrayMesh, to_bone: Transform3D, bones: Skeleton3D) -> void:
	var top_of: PackedInt32Array = PackedInt32Array()
	if bones != null:
		for b: int in range(bones.get_bone_count()):
			top_of.append(_top_of(bones, b))
			if top_of[b] == b:
				made.hanging[b] = [made.places.size(), made.places.size() + 1, bones.get_bone_rest(b)]
				made.places.append(to_bone * bones.get_bone_global_rest(b).origin)
				made.places.append(Vector3.ZERO)
	# Points at the same place are one, and points that hang together are one piece
	var number: Dictionary = {}
	var welded: Array[PackedInt32Array] = []
	var spots: PackedVector3Array = PackedVector3Array()
	var hangs: PackedInt32Array = PackedInt32Array()
	var parent: PackedInt32Array = PackedInt32Array()
	for s: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		made.surfaces.append(arrays)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var influences: int = (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size() / points.size() if arrays[Mesh.ARRAY_BONES] is PackedInt32Array else 0
		var mine: PackedInt32Array = PackedInt32Array()
		for i: int in range(points.size()):
			var top: int = -1
			var most: float = 0.0
			for j: int in range(i * influences, (i + 1) * influences):
				if arrays[Mesh.ARRAY_WEIGHTS][j] > most:
					most = arrays[Mesh.ARRAY_WEIGHTS][j]
					var bone: int = arrays[Mesh.ARRAY_BONES][j]
					top = top_of[bone] if bone < top_of.size() else -1
			var spot: Vector4i = Vector4i(roundi(points[i].x * 50000.0), roundi(points[i].y * 50000.0), roundi(points[i].z * 50000.0), top)
			if not number.has(spot):
				number[spot] = spots.size()
				parent.append(spots.size())
				spots.append(to_bone * points[i])
				hangs.append(top)
			mine.append(int(number[spot]))
		welded.append(mine)
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t: int in range(0, index.size(), 3):
			for k: int in [1, 2]:
				parent[_root(parent, mine[index[t + k]])] = _root(parent, mine[index[t]])
	var members: Dictionary = {}
	for i: int in range(spots.size()):
		var root: int = _root(parent, i)
		if not members.has(root):
			members[root] = PackedInt32Array()
		members[root].append(i)
	var part: PackedInt32Array = PackedInt32Array()
	part.resize(spots.size())
	var ends: Dictionary = {}                      # top of a pendant -> the space it takes
	for root: int in members:
		var box: AABB = AABB(spots[root], Vector3.ZERO)
		for i: int in members[root] as PackedInt32Array:
			box = box.expand(spots[i])
		if hangs[root] >= 0:
			ends[hangs[root]] = box.merge(ends[hangs[root]] as AABB) if ends.has(hangs[root]) else box
			for i: int in members[root] as PackedInt32Array:
				part[i] = int(made.hanging[hangs[root]][0])
			continue
		var pieces: Dictionary = {}                # cell of a cord -> its part
		for i: int in members[root] as PackedInt32Array:
			var cell: Vector3i = Vector3i((spots[i] / CORD).floor()) if box.get_longest_axis_size() > SOLID else Vector3i.ZERO
			if not pieces.has(cell):
				pieces[cell] = made.places.size()
				made.places.append(box.get_center() if box.get_longest_axis_size() <= SOLID else spots[i])
			part[i] = int(pieces[cell])
	for top: int in made.hanging:
		made.places[int(made.hanging[top][1])] = (ends[top] as AABB).get_center() if ends.has(top) else made.places[int(made.hanging[top][0])]
	for mine: PackedInt32Array in welded:
		var line: PackedInt32Array = PackedInt32Array()
		for i: int in mine:
			line.append(part[i])
		made.part_of.append(line)


## The first bone of the pendant that `bone` belongs to, or -1 for the chain around the neck
static func _top_of(bones: Skeleton3D, bone: int) -> int:
	var top: int = -1
	while bone >= 0:
		if bones.get_bone_name(bone).contains("Dyn_"):
			top = bone
		bone = bones.get_bone_parent(bone)
	return top


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		i = parent[i]
	return i
