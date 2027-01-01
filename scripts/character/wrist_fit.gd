extends RefCounted
## Fits a bracelet to the wrist it lies on.
##
## The bracelets are modelled for the wrist of the standard figure. Other figures have a wrist up to twice as thick, and it
## gets thicker quickly towards the elbow: a ring that is only made larger stands off at one end and sinks in at the other.
## Here the glove or the bare arm is measured all around the place of the bracelet, once as it is worn and once on the
## standard figure, and every point of the bracelet goes out or in by the difference. Where its bands would lie in the cloth
## of a glove, they come out of it. Crystals, roses and other solid parts keep their shape and only move and lean with the arm.

## The arm is measured in rings with this distance, this many to each side of the middle of the bracelet, in sectors.
const ROW: float = 0.005
const ROWS_EACH_SIDE: int = 5
const ROWS: int = 2 * ROWS_EACH_SIDE + 1
const SECTORS: int = 16
## The part of a mesh around the wrist that is kept for it: along the arm and around its axis. A stocky figure has a shorter arm
## and wears the bracelet up to 25 mm further up on it.
const KEPT_ALONG: float = 0.055
const KEPT_AROUND: float = 0.080
## A part this thick that covers no more than this angle of the arm is solid.
const SOLID_THICKNESS: float = 0.0035
const SOLID_WIDTH: float = 1.35
## A band deeper in the cloth than this is meant to be under it, as under the ruffles of a glove.
const MOST_OUT: float = 0.0065
const AS_MADE: StringName = &"wrist_fit_as_made"
const DONE_FOR: StringName = &"wrist_fit_done_for"

static var _limbs: Dictionary = {}
static var _bracelets: Dictionary = {}


## What a glove or the body has around one wrist.
class Limb extends RefCounted:
	var points: PackedVector3Array = PackedVector3Array()
	var tris: PackedInt32Array = PackedInt32Array()
	## For every point `influences` binds of the skin and their weights.
	var influences: int = 4
	var binds: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat32Array = PackedFloat32Array()
	## Blend shape -> how far it moves each point. Those that leave the wrist alone are not here.
	var moves: Dictionary = {}
	## Measures of the standard figure by the place of the bracelet
	var standard: Dictionary = {}
	## From the mesh into the space of the lower arm, and the way from elbow to wrist there, on the standard figure
	var to_arm: Transform3D = Transform3D.IDENTITY
	var arm: Vector3 = Vector3.ZERO


## A bracelet as it was modelled. Kept, because reading a mesh back from the graphics card makes the game wait for the picture.
class Made extends RefCounted:
	## For every surface its arrays, and the number of the solid part of every point or -1
	var surfaces: Array[Array] = []
	var part_of: Array[PackedInt32Array] = []
	## The middle of each solid part
	var middles: PackedVector3Array = PackedVector3Array()


## bracelet: as mounted, already mirrored for her left arm. place: where it sits in the space of the lower arm.
static func fit(bracelet: Node3D, place: Transform3D, cloth: MeshInstance3D, skel: Skeleton3D, side: String) -> void:
	var lower: int = skel.find_bone(side + "LowerArm")
	var hand: int = skel.find_bone(side + "Hand")
	if cloth == null or cloth.skin == null or not (cloth.mesh is ArrayMesh) or lower < 0 or hand < 0:
		return
	var done_for: PackedFloat32Array = PackedFloat32Array([place.origin.length(), place.basis.x.length(), float(cloth.mesh.get_instance_id() % 1000003)])
	for b: int in range(cloth.get_blend_shape_count()):
		done_for.append(cloth.get_blend_shape_value(b))
	if bracelet.has_meta(DONE_FOR) and bracelet.get_meta(DONE_FOR) == done_for:
		return
	bracelet.set_meta(DONE_FOR, done_for)
	var limb: Limb = _limb_of(cloth, skel, side, lower, hand)
	var rings: Array[PackedFloat32Array] = _growth(limb, cloth, skel, lower, hand, place)
	for n: Node in bracelet.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if not mi.has_meta(AS_MADE):
			mi.set_meta(AS_MADE, mi.mesh)
		var to_bracelet: Transform3D = Transform3D.IDENTITY
		var up: Node = mi
		while up != bracelet and up is Node3D:
			to_bracelet = (up as Node3D).transform * to_bracelet
			up = up.get_parent()
		mi.mesh = _moulded(mi.get_meta(AS_MADE) as ArrayMesh, Transform3D(Basis.from_scale(place.basis.get_scale()), Vector3.ZERO) * to_bracelet, rings[0], rings[1])


static func _limb_of(cloth: MeshInstance3D, skel: Skeleton3D, side: String, lower: int, hand: int) -> Limb:
	var mesh: ArrayMesh = cloth.mesh as ArrayMesh
	var key: String = "%s %s" % [mesh.resource_path if not mesh.resource_path.is_empty() else str(mesh.get_instance_id()), side]
	if _limbs.has(key):
		return _limbs[key] as Limb
	var limb: Limb = Limb.new()
	var from_hand: Transform3D = Transform3D.IDENTITY
	for i: int in range(cloth.skin.get_bind_count()):
		var bone: int = _bone_of_bind(cloth.skin, i, skel)
		if bone == lower:
			limb.to_arm = cloth.skin.get_bind_pose(i)
		elif bone == hand:
			from_hand = cloth.skin.get_bind_pose(i).affine_inverse()
	limb.arm = limb.to_arm * from_hand.origin
	var axis: Vector3 = limb.arm.normalized()
	for s: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		var all: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		limb.influences = bones.size() / all.size()
		var number: PackedInt32Array = PackedInt32Array()
		number.resize(all.size())
		var kept: PackedInt32Array = PackedInt32Array()
		for i: int in range(all.size()):
			var p: Vector3 = limb.to_arm * all[i]
			var along: float = p.dot(axis)
			number[i] = -1
			if absf(along - 0.85 * limb.arm.length()) < KEPT_ALONG and (p - axis * along).length() < KEPT_AROUND:
				number[i] = limb.points.size()
				limb.points.append(all[i])
				limb.binds.append_array(bones.slice(i * limb.influences, (i + 1) * limb.influences))
				limb.weights.append_array(weights.slice(i * limb.influences, (i + 1) * limb.influences))
				kept.append(i)
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t: int in range(0, index.size(), 3):
			if number[index[t]] >= 0 and number[index[t + 1]] >= 0 and number[index[t + 2]] >= 0:
				limb.tris.append_array([number[index[t]], number[index[t + 1]], number[index[t + 2]]])
		if kept.is_empty():
			continue
		var shapes: Array = mesh.surface_get_blend_shape_arrays(s)
		for b: int in range(shapes.size()):
			var moved: PackedVector3Array = shapes[b][Mesh.ARRAY_VERTEX]
			var moves: PackedVector3Array = limb.moves.get(mesh.get_blend_shape_name(b), PackedVector3Array())
			for i: int in kept:
				moves.append(moved[i] - (all[i] if mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED else Vector3.ZERO))
			limb.moves[mesh.get_blend_shape_name(b)] = moves
	for shape: StringName in limb.moves.keys():
		var most: float = 0.0
		for move: Vector3 in limb.moves[shape] as PackedVector3Array:
			most = maxf(most, move.length_squared())
		if most < 1e-10:
			limb.moves.erase(shape)
	_limbs[key] = limb
	return limb


static func _bone_of_bind(skin: Skin, i: int, skel: Skeleton3D) -> int:
	return skel.find_bone(skin.get_bind_name(i)) if not skin.get_bind_name(i).is_empty() else skin.get_bind_bone(i)


## [How much thicker than on the standard figure her arm is, how thick it is there], for every ring and sector
static func _growth(limb: Limb, cloth: MeshInstance3D, skel: Skeleton3D, lower: int, hand: int, place: Transform3D) -> Array[PackedFloat32Array]:
	var axes: Basis = place.basis.orthonormalized()
	var share: float = place.origin.length() / maxf(0.01, skel.get_bone_rest(hand).origin.length())
	var spot: String = "%.3f %.2v %.2v" % [share, axes.y, axes.z]
	if not limb.standard.has(spot):
		limb.standard[spot] = _rings(limb.to_arm * limb.points, limb.tris, Transform3D(axes, limb.arm * share))
	var before: PackedFloat32Array = (limb.standard[spot] as PackedFloat32Array).duplicate()

	var worn: PackedVector3Array = limb.points.duplicate()
	for shape: StringName in limb.moves:
		var w: float = cloth.get_blend_shape_value(cloth.find_blend_shape_by_name(shape))
		if absf(w) > 0.0001:
			var moves: PackedVector3Array = limb.moves[shape]
			for i: int in range(worn.size()):
				worn[i] += moves[i] * w
	# With her own proportions and without a pose
	var to_arm: Array[Transform3D] = []
	var from_rest: Transform3D = skel.get_bone_global_rest(lower).affine_inverse()
	for i: int in range(cloth.skin.get_bind_count()):
		var bone: int = _bone_of_bind(cloth.skin, i, skel)
		to_arm.append(from_rest * skel.get_bone_global_rest(bone) * cloth.skin.get_bind_pose(i) if bone >= 0 else limb.to_arm)
	for i: int in range(worn.size()):
		var p: Vector3 = Vector3.ZERO
		for j: int in range(i * limb.influences, (i + 1) * limb.influences):
			if limb.weights[j] > 0.0:
				p += (to_arm[limb.binds[j]] * worn[i]) * limb.weights[j]
		worn[i] = p
	var now: PackedFloat32Array = _rings(worn, limb.tris, Transform3D(axes, place.origin))
	var growth: PackedFloat32Array = PackedFloat32Array()
	growth.resize(ROWS * SECTORS)
	for i: int in range(growth.size()):
		growth[i] = now[i] - before[i] if now[i] > 0.0 and before[i] > 0.0 else NAN
		before[i] = before[i] if before[i] > 0.0 else NAN
	return [_smooth(_filled(growth), 4), _filled(before)]


static func _turn(a: int, b: int) -> int:
	return mini(posmod(a - b, SECTORS), posmod(b - a, SECTORS))


## A sector without a measure (NAN) takes it from the next one in its ring, and an empty ring from the next ring.
static func _filled(rings: PackedFloat32Array) -> PackedFloat32Array:
	var out: PackedFloat32Array = rings.duplicate()
	for r: int in range(ROWS):
		for k: int in range(SECTORS):
			var nearest: int = -1
			for other: int in range(SECTORS):
				if not is_nan(rings[r * SECTORS + other]) and (nearest < 0 or _turn(other, k) < _turn(nearest, k)):
					nearest = other
			if nearest >= 0:
				out[r * SECTORS + k] = rings[r * SECTORS + nearest]
	for step: int in [1, -1]:
		for n: int in range(1, ROWS):
			var r: int = n if step == 1 else ROWS - 1 - n
			if is_nan(out[r * SECTORS]) and not is_nan(out[(r - step) * SECTORS]):
				for k: int in range(SECTORS):
					out[r * SECTORS + k] = out[(r - step) * SECTORS + k]
	return out


## The largest distance from the axis of `frame` in every ring and sector, 0 where there is nothing. Sector 0 is the back of
## the hand.
static func _rings(points: PackedVector3Array, tris: PackedInt32Array, frame: Transform3D) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(ROWS * SECTORS)
	var into: Transform3D = frame.affine_inverse()
	var local: PackedVector3Array = into * points
	for t: int in range(0, tris.size(), 3):
		var a: Vector3 = local[tris[t]]
		var b: Vector3 = local[tris[t + 1]]
		var c: Vector3 = local[tris[t + 2]]
		var first: int = maxi(0, ceili(minf(a.y, minf(b.y, c.y)) / ROW) + ROWS_EACH_SIDE)
		var last: int = mini(ROWS - 1, floori(maxf(a.y, maxf(b.y, c.y)) / ROW) + ROWS_EACH_SIDE)
		for r: int in range(first, last + 1):
			var y: float = (r - ROWS_EACH_SIDE) * ROW
			# The ring cuts two of the three edges: measured are both cuts and the middle between them
			var cuts: PackedVector3Array = PackedVector3Array()
			if (a.y - y) * (b.y - y) < 0.0:
				cuts.append(a.lerp(b, (y - a.y) / (b.y - a.y)))
			if (b.y - y) * (c.y - y) < 0.0:
				cuts.append(b.lerp(c, (y - b.y) / (c.y - b.y)))
			if (c.y - y) * (a.y - y) < 0.0:
				cuts.append(c.lerp(a, (y - c.y) / (a.y - c.y)))
			if cuts.size() == 2:
				cuts.append((cuts[0] + cuts[1]) * 0.5)
			for p: Vector3 in cuts:
				var at: int = r * SECTORS + posmod(roundi(atan2(p.x, -p.z) * SECTORS / TAU), SECTORS)
				out[at] = maxf(out[at], sqrt(p.x * p.x + p.z * p.z))
	return out


## Each measure and its eight neighbours in their order: takes the one with the number `pick` (4 is the middle one, 8 the
## largest), and then blurs a little. Folds and the rows of points make the measures jump.
static func _smooth(rings: PackedFloat32Array, pick: int) -> PackedFloat32Array:
	var calm: PackedFloat32Array = rings.duplicate()
	var out: PackedFloat32Array = rings.duplicate()
	for pass_on: int in range(2):
		for r: int in range(ROWS):
			for k: int in range(SECTORS):
				var near: PackedFloat32Array = PackedFloat32Array()
				var sum: float = 0.0
				for dr: int in range(-1, 2):
					for dk: int in range(-1, 2):
						var at: int = clampi(r + dr, 0, ROWS - 1) * SECTORS + posmod(k + dk, SECTORS)
						near.append(rings[at])
						sum += calm[at] * (2 - absi(dr)) * (2 - absi(dk)) / 16.0
				near.sort()
				if pass_on == 0:
					calm[r * SECTORS + k] = 0.0 if is_nan(near[pick]) else near[pick]
				else:
					out[r * SECTORS + k] = sum
	return out


## How far the bands of the bracelet have to come out of the cloth, for every ring and sector.
static func _way_out(made: Made, to_wrist: Transform3D, cloth: PackedFloat32Array) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(ROWS * SECTORS)
	out.fill(NAN)
	for s: int in range(made.surfaces.size()):
		var points: PackedVector3Array = made.surfaces[s][Mesh.ARRAY_VERTEX]
		for i: int in range(points.size()):
			var p: Vector3 = to_wrist * points[i]
			if made.part_of[s][i] >= 0 or absf(p.y) > ROW * (ROWS_EACH_SIDE + 0.5):
				continue
			var turn: float = atan2(p.x, -p.z)
			var at: int = (roundi(p.y / ROW) + ROWS_EACH_SIDE) * SECTORS + posmod(roundi(turn * SECTORS / TAU), SECTORS)
			var way: float = _at(cloth, turn, p.y) - Vector2(p.x, p.z).length()
			if way < MOST_OUT:
				out[at] = maxf(maxf(way, 0.0), 0.0 if is_nan(out[at]) else out[at])
	return _smooth(_filled(out), 8)


## The growth at the angle `turn` and the height `y`.
static func _at(growth: PackedFloat32Array, turn: float, y: float) -> float:
	var k: float = fposmod(turn * SECTORS / TAU, SECTORS)
	var r: float = clampf(y / ROW + ROWS_EACH_SIDE, 0.0, ROWS - 1.0)
	var k0: int = int(k) % SECTORS
	var r0: int = mini(int(r), ROWS - 2)
	var k1: int = (k0 + 1) % SECTORS
	return lerpf(lerpf(growth[r0 * SECTORS + k0], growth[r0 * SECTORS + k1], k - int(k)),
			lerpf(growth[(r0 + 1) * SECTORS + k0], growth[(r0 + 1) * SECTORS + k1], k - int(k)), r - r0)


## to_wrist: from the mesh to metres around the middle of the bracelet, y towards the fingers, -z to the back of the hand
static func _moulded(mesh: ArrayMesh, to_wrist: Transform3D, growth: PackedFloat32Array, cloth: PackedFloat32Array) -> ArrayMesh:
	if mesh == null:
		return null
	var made: Made = _made_of(mesh, to_wrist)
	var way_out: PackedFloat32Array = _way_out(made, to_wrist, cloth)
	var slopes: PackedFloat32Array = growth.duplicate()
	for i: int in range(growth.size()):
		growth[i] += way_out[i]
	for i: int in range(growth.size()):
		var up: int = i + SECTORS if i + SECTORS < growth.size() else i
		var down: int = i - SECTORS if i >= SECTORS else i
		slopes[i] = (growth[up] - growth[down]) * SECTORS / (ROW * (up - down))
	var back: Transform3D = to_wrist.affine_inverse()
	var out: ArrayMesh = ArrayMesh.new()
	for s: int in range(made.surfaces.size()):
		var arrays: Array = made.surfaces[s].duplicate()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var part_of: PackedInt32Array = made.part_of[s]
		for i: int in range(points.size()):
			var p: Vector3 = to_wrist * points[i]
			var n: Vector3 = normals[i]
			if part_of[i] >= 0:
				var middle: Vector3 = made.middles[part_of[i]]
				var turn: float = atan2(middle.x, -middle.z)
				var outwards: Vector3 = Vector3(sin(turn), 0.0, -cos(turn))
				var lean: Basis = Basis(outwards.cross(Vector3.UP), -atan(_at(slopes, turn, middle.y)))
				p = middle + outwards * _at(growth, turn, middle.y) + lean * (p - middle)
				n = lean * n
			else:
				var r: float = Vector2(p.x, p.z).length()
				if r < 0.001:
					continue
				var turn: float = atan2(p.x, -p.z)
				var outwards: Vector3 = Vector3(p.x / r, 0.0, p.z / r)
				n.y -= n.dot(outwards) * _at(slopes, turn, p.y)
				p += outwards * _at(growth, turn, p.y)
			points[i] = back * p
			normals[i] = n.normalized()
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		var format: int = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if (arrays[Mesh.ARRAY_BONES] is PackedInt32Array and (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size() == 8 * points.size()) else 0
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
		out.surface_set_name(s, mesh.surface_get_name(s))
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out


static func _made_of(mesh: ArrayMesh, to_wrist: Transform3D) -> Made:
	var key: String = "%s %.4f" % [mesh.resource_path if not mesh.resource_path.is_empty() else str(mesh.get_instance_id()), to_wrist.basis.x.length()]
	if _bracelets.has(key):
		return _bracelets[key] as Made
	var made: Made = Made.new()
	var number: Dictionary = {}                    # place -> number of the welded point
	var welded: Array[PackedInt32Array] = []
	var places: PackedVector3Array = PackedVector3Array()
	var parent: PackedInt32Array = PackedInt32Array()
	for s: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		made.surfaces.append(arrays)
		var mine: PackedInt32Array = PackedInt32Array()
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			var spot: Vector3i = Vector3i((v * 50000.0).round())
			if not number.has(spot):
				number[spot] = places.size()
				parent.append(places.size())
				places.append(to_wrist * v)
			mine.append(int(number[spot]))
		welded.append(mine)
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t: int in range(0, index.size(), 3):
			var root: int = _root(parent, mine[index[t]])
			parent[_root(parent, mine[index[t + 1]])] = root
			parent[_root(parent, mine[index[t + 2]])] = root
	var members: Dictionary = {}
	for i: int in range(places.size()):
		var root: int = _root(parent, i)
		if not members.has(root):
			members[root] = PackedInt32Array()
		(members[root] as PackedInt32Array).append(i)
	var part_of: PackedInt32Array = PackedInt32Array()
	part_of.resize(places.size())
	part_of.fill(-1)
	for root: int in members:
		var middle: Vector3 = Vector3.ZERO
		for i: int in members[root] as PackedInt32Array:
			middle += places[i] / (members[root] as PackedInt32Array).size()
		var near: float = INF
		var far: float = 0.0
		var width: float = 0.0
		for i: int in members[root] as PackedInt32Array:
			var r: float = Vector2(places[i].x, places[i].z).length()
			near = minf(near, r)
			far = maxf(far, r)
			width = maxf(width, 2.0 * absf(angle_difference(atan2(middle.x, -middle.z), atan2(places[i].x, -places[i].z))))
		if far - near > SOLID_THICKNESS and width < SOLID_WIDTH:
			for i: int in members[root] as PackedInt32Array:
				part_of[i] = made.middles.size()
			made.middles.append(middle)
	for mine: PackedInt32Array in welded:
		var line: PackedInt32Array = PackedInt32Array()
		for i: int in mine:
			line.append(part_of[i])
		made.part_of.append(line)
	_bracelets[key] = made
	return made


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		i = parent[i]
	return i
