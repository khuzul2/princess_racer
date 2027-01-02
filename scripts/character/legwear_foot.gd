extends RefCounted
## Gives legwear a foot.
##
## The legwear models end in a straight tube at the ankle, without a foot. The tube sticks out of the sides of every
## fitted shoe, and in low shoes the instep is bare, or missing where the legwear hides the skin. Here the tube is cut off
## above the ankle. Where the foot can be seen, the stocking goes on from that edge as a sock: rings of points around the
## body's own foot, over heel and instep to the toes, which it covers as one closed shape. The columns, the knit and the
## colours of the leg run on in it without a break, and it moves with the bones and body shapes of the skin beneath.
## Body and garments share the same 99 bones in the same order, so leg and foot can live in one mesh.
## In closed boots, legwear and trouser legs end a little below the rim, where nobody sees the edge. Three layers do not fit
## into the shaft, and the inner ones would show through the calf.

const GarmentBodyFit = preload("res://scripts/character/garment_body_fit.gd")

## Height of the cut in the rest pose: above the straps and ribbons of the low shoes.
const CUT_Y: float = 0.165
## Height of the cut inside a closed boot, 1.5 to 5 cm below the lowest point of the rim, and the height up to which its wall
## lies close to the leg. Without an entry the cut is at CUT_Y.
const CUT_IN_BOOTS: Dictionary[String, Vector2] = {
	"shoe_01a": Vector2(0.410, 0.460), "shoe_01b": Vector2(0.425, 0.469), "shoe_02a": Vector2(0.498, 0.520), "shoe_02b": Vector2(0.358, 0.390),
	"shoe_04a": Vector2(0.185, 0.228), "shoe_04b": Vector2(0.195, 0.244), "shoe_05b": Vector2(0.518, 0.584), "shoe_06b": Vector2(0.145, 0.168),
}
## Boots with a rigid front knee cop reaching higher than the back greave wall: trousers narrow up to this height.
const KNEE_COP_TOP: Dictionary[String, float] = {"shoe_02a": 0.560}
## Shape key that lays trousers flat for boots. What it leaves in its place hangs over the boots and is not cut.
const BOOT_TUCK: StringName = &"Tuck_Lower_Cuff"
## A trouser leg narrows into a boot from this height above the wall on, and its cut edge goes this much further inwards.
const NARROWS_FROM: float = 0.035
const EDGE_TAPER: float = 0.0020
## In boots below the knee the tuck ends between these heights above the wall. From there on trousers are as wide as over low
## shoes, which leaves a bent knee and a stocking their room.
const LOOSE_ABOVE: Vector2 = Vector2(0.02, 0.05)
const KNEE_Y: float = 0.500
## Distance of the sock to the skin, thin enough for the straps of a shoe to lie on it.
const GAP: float = 0.0010
## What has to be left of it over every point of the skin.
const LEAST_GAP: float = 0.0005
## How much further off both are around the ankle, where a bent foot moves the skin between the rows of the sock outwards.
const ANKLE_GAP: float = 0.0009
## The skin is tested at its vertices, and along its edges in steps no longer than this.
const STEP: float = 0.0045
## Between the cut and this height the sock narrows from the leg tube to the foot.
const FITTED_Y: float = 0.146
## Columns around the foot. They begin at the left of her (+x) and run over the front, as the UVs of her left leg do.
const COLUMNS: int = 32
## The columns of the tubes stand at even angles around the shin. At the cut it lies this far inwards and in front of the
## middle of the leg.
const SHIN: Vector2 = Vector2(0.0020, 0.0119)
## How much closer the columns stand where the skin is bent.
const BENDS: float = 0.6
## The planes of the rings, from the cut to the toes. Each contains the sideways axis, a point in front of or above the foot
## (x forward, y up) and a point behind or under it (z forward, w up), in metres. Around the ankle they follow the rows of
## points of the skin. Skin from a row that they leave out comes through the sock when she runs, because it bends there.
const PLANES: Array[Vector4] = [
	Vector4(0.0000, 0.1650, -0.0668, 0.1650), Vector4(0.0000, 0.1605, -0.0667, 0.1595), Vector4(0.0000, 0.1550, -0.0665, 0.1525), Vector4(0.0000, 0.1498, -0.0660, 0.1451),
	Vector4(0.0010, 0.1360, -0.0650, 0.1308), Vector4(0.0010, 0.1313, -0.0650, 0.1260), Vector4(0.0016, 0.1270, -0.0648, 0.1212), Vector4(0.0038, 0.1222, -0.0643, 0.1156),
	Vector4(0.0060, 0.1173, -0.0646, 0.1099), Vector4(0.0096, 0.1070, -0.0648, 0.1046), Vector4(0.0103, 0.1043, -0.0655, 0.0945),
	Vector4(0.0110, 0.1015, -0.0675, 0.0830), Vector4(0.0170, 0.0930, -0.0702, 0.0690), Vector4(0.0230, 0.0840, -0.0732, 0.0560), Vector4(0.0290, 0.0755, -0.0742, 0.0440),
	Vector4(0.0340, 0.0675, -0.0705, 0.0335), Vector4(0.0390, 0.0605, -0.0625, 0.0265), Vector4(0.0445, 0.0557, -0.0500, 0.0243), Vector4(0.0500, 0.0510, -0.0345, 0.0240),
	Vector4(0.0555, 0.0463, -0.0180, 0.0247), Vector4(0.0610, 0.0415, -0.0010, 0.0245), Vector4(0.0665, 0.0370, 0.0160, 0.0185), Vector4(0.0720, 0.0330, 0.0330, 0.0100),
	Vector4(0.0775, 0.0290, 0.0495, 0.0052), Vector4(0.0825, 0.0256, 0.0640, 0.0022), Vector4(0.0880, 0.0235, 0.0755, 0.0010), Vector4(0.0945, 0.0232, 0.0860, 0.0040),
	Vector4(0.1015, 0.0225, 0.0965, 0.0035), Vector4(0.1085, 0.0200, 0.1068, 0.0015), Vector4(0.1145, 0.0183, 0.1135, 0.0040), Vector4(0.1185, 0.0170, 0.1180, 0.0075),
]
## From this ring on the sock bridges the gaps between the toes.
const TOES_FROM: int = 25
## An ankle warmer ends with this ring, on the instep and above the heel, and lies this far outside the sock.
const WARMER_RINGS: int = 12
const WARMER_GAP: float = 0.0020

static var _meshes: Dictionary = {}
static var _feet: Dictionary = {}


## New vertices, each at `share` on the way from an old vertex `a` to an old vertex `b`.
class Corners extends RefCounted:
	var a: PackedInt32Array = PackedInt32Array()
	var b: PackedInt32Array = PackedInt32Array()
	var share: PackedFloat32Array = PackedFloat32Array()
	var split_idx: PackedInt32Array = PackedInt32Array()
	var _kept: PackedInt32Array = PackedInt32Array()
	var _number: Dictionary = {}

	func init_kept(n_verts: int) -> void:
		_kept.resize(n_verts)
		_kept.fill(-1)

	func add_kept(v: int) -> int:
		var idx: int = _kept[v]
		if idx < 0:
			idx = a.size()
			_kept[v] = idx
			a.append(v)
			b.append(v)
			share.append(0.0)
		return idx

	func add(from: int, to: int, at: float) -> int:
		if from == to and at == 0.0:
			return add_kept(from)
		var key: int = (from << 24) | to
		var idx: int = int(_number.get(key, -1))
		if idx < 0:
			idx = a.size()
			_number[key] = idx
			a.append(from)
			b.append(to)
			share.append(at)
			if at != 0.0:
				split_idx.append(idx)
		return idx


## The edge that the cut leaves on one tube.
class Hem extends RefCounted:
	var surface: int = 0
	## Pairs of vertices, once around the leg in the direction of the columns. Empty if the edge is not closed.
	var line: PackedInt32Array = PackedInt32Array()
	## Length of the line.
	var girth: float = INF
	## Whether u runs against the columns: on both legs of the models it begins at the inner side and goes over the front.
	var mirrored: bool = false
	## How far around the leg each pair begins, and one turn after the first, where the last one ends.
	var turns: PackedFloat32Array = PackedFloat32Array()
	## The pairs where another colour begins, and the end of the line.
	var colours: PackedInt32Array = PackedInt32Array()
	## The columns of the sock that go on from there. They count on after a full turn.
	var columns: PackedInt32Array = PackedInt32Array()
	var side: float = 1.0
	## Whether the tube goes on above the cut. If not, all of it was cut off.
	var goes_on: bool = false
	## Growth of v for each metre further down.
	var knit: float = 0.0
	## Lower end, upper end and palette entry of the triangles that were cut off, one after the other.
	var bands: PackedVector4Array = PackedVector4Array()
	## The vertices on the edge of a cord, which lies along a stocking and does not go around the leg.
	var end: PackedInt32Array = PackedInt32Array()
	## The column of the sock that carries on such a cord, or -1, how far both its sides stand beside their places, in turns,
	## and its palette entry.
	var stripe: int = -1
	var stripe_aside: Vector2 = Vector2.ZERO
	var stripe_tint: Vector2 = Vector2.ZERO

	## Turns around the leg from u, and u from turns.
	func turned(at: float) -> float:
		return 1.5 - at if mirrored else at


## The sock on one foot of the body, before it is joined to a leg.
class Foot extends RefCounted:
	## COLUMNS points in each row: the rings, a cap in front of the toes, and its middle.
	var points: PackedVector3Array = PackedVector3Array()
	## Four of each for every point.
	var bones: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat32Array = PackedFloat32Array()
	## Name of a blend shape that reaches down to the foot -> how far it moves each point.
	var moves: Dictionary = {}


## The outline of the skin in one plane, counted around from the side where the UVs begin.
class Ring extends RefCounted:
	## Edges of the skin that go through the plane, as pairs of vertices, where they do, and that place in the plane.
	var ends: PackedInt32Array = PackedInt32Array()
	var share: PackedFloat32Array = PackedFloat32Array()
	var flat: PackedVector2Array = PackedVector2Array()
	var seen: Dictionary = {}
	## The corners of the outline: the numbers of their edges, and their places around the middle.
	var line: PackedInt32Array = PackedInt32Array()
	var points: PackedVector2Array = PackedVector2Array()
	## Way along the outline to each corner, and once around.
	var way: PackedFloat32Array = PackedFloat32Array([0.0])
	## Ways to the four places beside, before and behind the middle, and to the first again.
	var quarters: PackedFloat32Array = PackedFloat32Array()
	## Where each column stands, as a share of its quarter.
	var marks: PackedFloat32Array = PackedFloat32Array()


## Places on the skin that the sock must cover, and the triangles of the sock over them.
class Cover extends RefCounted:
	## Each place is at `share` on the way from vertex `a` of the skin to vertex `b`.
	var a: PackedInt32Array = PackedInt32Array()
	var b: PackedInt32Array = PackedInt32Array()
	var share: PackedFloat32Array = PackedFloat32Array()
	## Three points of the sock for each place.
	var corners: PackedInt32Array = PackedInt32Array()

	func add(from: int, to: int, at: float) -> void:
		a.append(from)
		b.append(to)
		share.append(at)

	func places(skin: PackedVector3Array) -> PackedVector3Array:
		var out: PackedVector3Array = PackedVector3Array()
		for i: int in range(a.size()):
			out.append(skin[a[i]].lerp(skin[b[i]], share[i]))
		return out


## The triangles and vertices of a new foot, numbered on from the vertices of the leg.
class Sheet extends RefCounted:
	var first: int = 0
	## Row and column on the sock, and the palette entry of each vertex.
	var rows: PackedInt32Array = PackedInt32Array()
	var columns: PackedInt32Array = PackedInt32Array()
	var tints: PackedVector2Array = PackedVector2Array()
	var triangles: PackedInt32Array = PackedInt32Array()
	var _number: Dictionary = {}

	func vertex(row: int, column: int, tint: Vector2) -> int:
		var key: Vector4 = Vector4(row, column, tint.x, tint.y)
		if not _number.has(key):
			_number[key] = first + rows.size()
			rows.append(row)
			columns.append(column)
			tints.append(tint)
		return int(_number[key])

	func triangle(a: int, b: int, c: int) -> void:
		triangles.append(a)
		triangles.append(b)
		triangles.append(c)


## `body` is the mesh of Princess_Body, or null to cut only, because closed boots hide the foot anyway.
## With `warmers`, tubes around the stocking go on over the ankle, which needs one without straps or a collar around it.
## Without `toes`, the sock ends before them, under plates that leave no room for it there.
static func fitted(legwear: ArrayMesh, body: ArrayMesh, cut_y: float = CUT_Y, warmers: bool = false, toes: bool = true) -> ArrayMesh:
	var key: String = "%s|%s|%.3f|%s|%s" % [_name_of(legwear), _name_of(body) if body != null else "", cut_y, warmers, toes]
	if not _meshes.has(key):
		_meshes[key] = _build(legwear, body, cut_y, warmers, toes)
	return _meshes[key] as ArrayMesh


## The part of a stocking or of a pair of trousers that can be seen above the closed boots `shoe_id`.
## `narrower` is for trousers only: how far the leg goes inwards where it goes into the boot. Boots of `glass` show the leg down
## to the ankle.
static func above_boots(cloth: ArrayMesh, shoe_id: StringName, narrower: float = -1.0, glass: bool = false) -> ArrayMesh:
	var prefix: String = String(shoe_id).left(8)
	var boot: Vector2 = CUT_IN_BOOTS.get(prefix, Vector2(CUT_Y, CUT_Y))
	if glass:
		boot.x = minf(boot.x, CUT_Y)
	var narrow_y: float = maxf(boot.y, KNEE_COP_TOP.get(prefix, 0.0)) if narrower > 0.0 else boot.y
	var key: String = "%s|%s|%.3f|%.4f" % [_name_of(cloth), boot, narrow_y, narrower]
	if not _meshes.has(key):
		# of a sock that ends inside the boot nothing is left, or its frills and bows would come through the wall
		var hidden: bool = narrower < 0.0 and cloth.get_aabb().end.y < boot.y
		_meshes[key] = ArrayMesh.new() if hidden else _build(cloth, null, boot.x, false, true, boot.y, narrower, narrow_y)
	return _meshes[key] as ArrayMesh


## Whether the closed boots `shoe_id` reach over the hem of knee breeches, so that nothing of a stocking shows in between.
static func reaches_breeches(shoe_id: StringName) -> bool:
	return CUT_IN_BOOTS.get(String(shoe_id).left(8), Vector2.ZERO).x > 0.480


static func _name_of(mesh: ArrayMesh) -> String:
	return mesh.resource_path if not mesh.resource_path.is_empty() else str(mesh.get_instance_id())


static func _build(legwear: ArrayMesh, body: ArrayMesh, cut_y: float, warmers: bool, toes: bool, wall_y: float = 0.0, narrower: float = -1.0, narrow_y: float = -1.0) -> ArrayMesh:
	var surfaces: Array[Array] = []
	var shapes: Array[Array] = []
	var hems: Array[Hem] = []
	var loose: bool = narrower >= 0.0 and wall_y > CUT_Y + 0.001 and wall_y < KNEE_Y # CUT_Y stands for a boot without an entry
	var ny: float = narrow_y if narrow_y > 0.0 else wall_y
	var need_hems: bool = body != null
	for s: int in range(legwear.get_surface_count()):
		surfaces.append(legwear.surface_get_arrays(s))
		shapes.append(legwear.surface_get_blend_shape_arrays(s))
		var hangs: PackedByteArray = _hanging(legwear, surfaces[s], shapes[s]) if narrower >= 0.0 else PackedByteArray()
		for hem: Hem in _cut(surfaces[s], shapes[s], cut_y, hangs, ny, narrower, need_hems):
			hem.surface = s
			hems.append(hem)
		if loose:
			_loosen(legwear, surfaces[s], shapes[s], wall_y)
	if hems.is_empty() and not loose:
		return legwear # a garter, or anything else that ends higher up the leg

	var names: PackedStringArray = PackedStringArray()
	for b: int in range(legwear.get_blend_shape_count()):
		names.append(legwear.get_blend_shape_name(b))
	if body != null:
		var feet: Dictionary = _feet_of(body)
		for side: float in feet:
			# the stocking is the tightest tube, whatever else is worn around it
			var stocking: Hem = null
			for hem: Hem in hems:
				if hem.side != side or not hem.goes_on:
					continue
				_follow_skin(surfaces[hem.surface], shapes[hem.surface], names, hem, feet[side] as Foot)
				if stocking == null or hem.girth < stocking.girth:
					stocking = hem
			if stocking == null:
				continue
			if stocking.line.is_empty():
				push_warning("LegwearFoot: a leg of %s is not closed at the ankle and stays without a foot." % _name_of(legwear))
				continue
			for hem: Hem in hems:
				if hem.side == side and hem.goes_on and hem.line.is_empty():
					_carry_on(hem, surfaces[hem.surface], shapes[hem.surface], stocking, surfaces[stocking.surface])
			_add_foot(surfaces[stocking.surface], shapes[stocking.surface], names, stocking, feet[side] as Foot, 0 if toes else TOES_FROM)
			for hem: Hem in hems:
				if warmers and hem.side == side and hem != stocking and not hem.line.is_empty():
					_add_foot(surfaces[hem.surface], shapes[hem.surface], names, hem, feet[side] as Foot, WARMER_RINGS, WARMER_GAP)

	var out: ArrayMesh = ArrayMesh.new()
	out.blend_shape_mode = legwear.blend_shape_mode
	for shape_name: String in names:
		out.add_blend_shape(shape_name)
	var kept: int = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	for shift: int in [Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT]:
		kept |= Mesh.ARRAY_FORMAT_CUSTOM_MASK << shift
	var out_arr: Array = []
	var out_bs: Array = []
	for s: int in range(surfaces.size()):
		if (surfaces[s][Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surfaces[s], shapes[s], {}, int(legwear.surface_get_format(s)) & kept)
		out.surface_set_material(out.get_surface_count() - 1, legwear.surface_get_material(s))
		out.surface_set_name(out.get_surface_count() - 1, legwear.surface_get_name(s))
		out_arr.append(surfaces[s])
		out_bs.append(shapes[s])
	GarmentBodyFit.cache_mesh_surfaces(out, out_arr, out_bs)
	return out


# -- cutting the tubes -------------------------------------------------------


## Marks the vertices of a pair of trousers that BOOT_TUCK does not move.
static func _hanging(cloth: ArrayMesh, arrays: Array, shapes: Array) -> PackedByteArray:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var out: PackedByteArray = PackedByteArray()
	out.resize(pos.size())
	for b: int in range(cloth.get_blend_shape_count()):
		if cloth.get_blend_shape_name(b) == BOOT_TUCK:
			var tucked: PackedVector3Array = shapes[b][Mesh.ARRAY_VERTEX]
			for v: int in range(pos.size()):
				out[v] = 1 if tucked[v].distance_to(pos[v]) < 0.00005 else 0
	return out


## Lets BOOT_TUCK end above the wall of the boot.
static func _loosen(cloth: ArrayMesh, arrays: Array, shapes: Array, wall_y: float) -> void:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for b: int in range(cloth.get_blend_shape_count()):
		if cloth.get_blend_shape_name(b) != BOOT_TUCK:
			continue
		for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
			var free: PackedVector3Array = arrays[k]
			var tucked: PackedVector3Array = shapes[b][k]
			for v: int in range(pos.size()):
				tucked[v] = tucked[v].lerp(free[v], smoothstep(wall_y + LOOSE_ABOVE.x, wall_y + LOOSE_ABOVE.y, pos[v].y))
			shapes[b][k] = tucked


## Cuts one surface at `cut_y` and keeps the part above. Triangles across the cut are divided, so the leg keeps its shape.
## The rest is for trousers: triangles with all corners marked in `hangs` stay whole, and the leg gets `narrower`.
static func _cut(arrays: Array, shapes: Array, cut_y: float, hangs: PackedByteArray = PackedByteArray(), wall_y: float = 0.0, narrower: float = -1.0, need_hems: bool = true) -> Array[Hem]:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var corners: Corners = Corners.new()
	corners.init_kept(pos.size())
	var kept: PackedInt32Array = PackedInt32Array()
	var edge: PackedInt32Array = PackedInt32Array()
	var removed: PackedInt32Array = PackedInt32Array()
	var any_removed: bool = false
	var has_hangs: bool = not hangs.is_empty()
	for i: int in range(0, idx.size(), 3):
		var part: PackedInt32Array = PackedInt32Array() # what is left of the triangle, corner by corner
		var leaves: int = -1
		var returns: int = -1
		var whole: bool = has_hangs and hangs[idx[i]] + hangs[idx[i + 1]] + hangs[idx[i + 2]] == 3
		for k: int in range(3):
			var v: int = idx[i + k]
			var w: int = idx[i + (k + 1) % 3]
			var here: bool = whole or pos[v].y >= cut_y
			if here:
				part.append(corners.add_kept(v))
			if whole or here == (pos[w].y >= cut_y):
				continue
			if here:
				leaves = corners.add(v, w, (pos[v].y - cut_y) / (pos[v].y - pos[w].y))
				part.append(leaves)
			else:
				returns = corners.add(w, v, (pos[w].y - cut_y) / (pos[w].y - pos[v].y))
				part.append(returns)
		for k: int in range(1, part.size() - 1):
			kept.append(part[0])
			kept.append(part[k])
			kept.append(part[k + 1])
		if leaves >= 0 and need_hems:
			edge.append(leaves)
			edge.append(returns)
		if part.is_empty() or leaves >= 0:
			any_removed = true
			if need_hems:
				removed.append(idx[i])
				removed.append(idx[i + 1])
				removed.append(idx[i + 2])
	if not any_removed and narrower <= 0.0:
		return [] # trousers that end above the cut still narrow into the boot
	var old: Array = arrays.duplicate()
	var inwards: PackedVector3Array = _narrowing(pos, corners, hangs, cut_y, wall_y, narrower) if narrower > 0.0 else PackedVector3Array()
	var inward_idx: PackedInt32Array = PackedInt32Array()
	for i: int in range(inwards.size()):
		if inwards[i] != Vector3.ZERO:
			inward_idx.append(i)
	var base_raw: Array = _between(old, corners)
	var base_fresh: Array = base_raw.duplicate()
	if not inward_idx.is_empty():
		var moved0: PackedVector3Array = (base_fresh[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		for i: int in inward_idx:
			moved0[i] += inwards[i]
		base_fresh[Mesh.ARRAY_VERTEX] = moved0
	for k: int in range(Mesh.ARRAY_INDEX):
		arrays[k] = base_fresh[k]
	var n_shapes: int = shapes.size()
	if n_shapes > 1 and OS.get_processor_count() > 1:
		var fresh_shapes: Array = []
		fresh_shapes.resize(n_shapes)
		var tid: int = WorkerThreadPool.add_group_task(func(bi: int) -> void:
			var fresh: Array = _between(shapes[bi] as Array, corners, old, base_raw)
			if not inward_idx.is_empty():
				var moved: PackedVector3Array = fresh[Mesh.ARRAY_VERTEX] as PackedVector3Array
				for ii: int in inward_idx:
					moved[ii] += inwards[ii]
				fresh[Mesh.ARRAY_VERTEX] = moved
			fresh_shapes[bi] = fresh
		, n_shapes, -1, true)
		WorkerThreadPool.wait_for_group_task_completion(tid)
		for bi: int in range(n_shapes):
			var target: Array = shapes[bi] as Array
			var fresh: Array = fresh_shapes[bi] as Array
			for k: int in range(Mesh.ARRAY_INDEX):
				target[k] = fresh[k]
	else:
		for target: Array in shapes:
			var fresh: Array = _between(target, corners, old, base_raw)
			if not inward_idx.is_empty():
				var moved: PackedVector3Array = fresh[Mesh.ARRAY_VERTEX] as PackedVector3Array
				for ii: int in inward_idx:
					moved[ii] += inwards[ii]
				fresh[Mesh.ARRAY_VERTEX] = moved
			for k: int in range(Mesh.ARRAY_INDEX):
				target[k] = fresh[k]
	arrays[Mesh.ARRAY_INDEX] = kept
	if not need_hems:
		return [Hem.new()]
	return _hems(old, removed, arrays, edge, corners)


## How far each vertex of a trouser leg goes towards the middle of the leg, so that cloth, bands and cords keep their order.
static func _narrowing(pos: PackedVector3Array, corners: Corners, hangs: PackedByteArray, cut_y: float, wall_y: float, narrower: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	out.resize(corners.a.size())
	for i: int in range(out.size()):
		var at: Vector3 = pos[corners.a[i]].lerp(pos[corners.b[i]], corners.share[i])
		var deep: float = narrower * smoothstep(wall_y + NARROWS_FROM, wall_y, at.y) + EDGE_TAPER * smoothstep(cut_y + 0.015, cut_y, at.y)
		if deep > 0.0 and hangs[corners.a[i]] == 0:
			var middle: Vector3 = Vector3(0.059 * signf(at.x), at.y, lerpf(0.040, 0.003, smoothstep(0.42, 0.56, at.y)))
			out[i] = (middle - at).normalized() * deep
	return out


## Sorts the edges of the cut into one line for each tube.
static func _hems(old: Array, removed: PackedInt32Array, arrays: Array, edge: PackedInt32Array, corners: Corners) -> Array[Hem]:
	var pos: PackedVector3Array = old[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = old[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = old[Mesh.ARRAY_TEX_UV2]
	# which of the removed triangles hang together
	var places: Dictionary = {}
	var place: Dictionary = {} # vertex -> number of its place, because vertices are doubled along the seams
	var root: PackedInt32Array = PackedInt32Array()
	for v: int in removed:
		if place.has(v):
			continue
		var spot: Vector3 = pos[v].snappedf(0.00001)
		if not places.has(spot):
			places[spot] = root.size()
			root.append(root.size())
		place[v] = places[spot]
	for i: int in range(0, removed.size(), 3):
		for k: int in [1, 2]:
			root[_root_of(root, int(place[removed[i + k]]))] = _root_of(root, int(place[removed[i]]))
	var tubes: Dictionary = {}
	var slopes: Dictionary = {} # sums for the growth of v
	for i: int in range(0, removed.size(), 3):
		var r: int = _root_of(root, int(place[removed[i]]))
		if not tubes.has(r):
			tubes[r] = Hem.new()
			slopes[r] = Vector2.ZERO
		var hem: Hem = tubes[r]
		var low: float = INF
		var high: float = -INF
		for k: int in range(3):
			var v: int = removed[i + k]
			var w: int = removed[i + (k + 1) % 3]
			low = minf(low, pos[v].y)
			high = maxf(high, pos[v].y)
			slopes[r] += Vector2((pos[v].y - pos[w].y) * (uv[w].y - uv[v].y), (pos[v].y - pos[w].y) ** 2.0)
		hem.side = signf(pos[removed[i]].x)
		hem.bands.append(Vector4(low, high, uv2[removed[i]].x, uv2[removed[i]].y))
	for i: int in range(0, edge.size(), 2):
		var hem: Hem = tubes[_root_of(root, int(place[corners.b[edge[i]]]))]
		hem.line.append(edge[i])
		hem.line.append(edge[i + 1])
	var out: Array[Hem] = []
	for r: int in tubes:
		var hem: Hem = tubes[r]
		hem.knit = slopes[r].x / maxf(slopes[r].y, 0.0000001)
		hem.goes_on = not hem.line.is_empty()
		if hem.goes_on:
			hem.end = hem.line
			hem.line = _once_around(hem, arrays)
			_find_colours(hem, arrays)
		out.append(hem)
	return out


static func _find_colours(hem: Hem, arrays: Array) -> void:
	if hem.line.is_empty():
		return
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	for i: int in range(0, hem.line.size(), 2):
		var turn: float = hem.turned(uv[hem.line[i]].x)
		hem.turns.append(turn)
		if i == 0 or not uv2[hem.line[i]].is_equal_approx(uv2[hem.line[i - 2]]):
			hem.colours.append(i / 2)
			hem.columns.append(roundi(turn * COLUMNS))
	hem.turns.append(hem.turns[0] + 1.0)
	hem.colours.append(hem.line.size() / 2)
	hem.columns.append(hem.columns[0] + COLUMNS)


static func _root_of(root: PackedInt32Array, i: int) -> int:
	while root[i] != i:
		i = root[i]
	return i


## Brings the pairs of vertices of an edge into one line around the leg, from the seam in the UVs until it comes back there.
static func _once_around(hem: Hem, arrays: Array) -> PackedInt32Array:
	var pairs: PackedInt32Array = hem.line
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var middle: Vector3 = Vector3.ZERO
	for v: int in pairs:
		middle += pos[v] / pairs.size()
	var growth: float = 0.0
	var around: float = 0.0 # above zero if the pairs run like the columns
	for i: int in range(0, pairs.size(), 2):
		growth += uv[pairs[i + 1]].x - uv[pairs[i]].x
		around += (pos[pairs[i]] - middle).cross(pos[pairs[i + 1]] - middle).y
	hem.mirrored = growth * around < 0.0
	if around < 0.0:
		pairs.reverse()
	var after: Dictionary = {} # place -> the pair that begins there
	var first: int = -1
	for i: int in range(0, pairs.size(), 2):
		var place: Vector3 = pos[pairs[i]].snappedf(0.00001)
		if place == pos[pairs[i + 1]].snappedf(0.00001):
			continue # the cut only touches a corner of that triangle
		after[place] = i
		if first < 0 or hem.turned(uv[pairs[i]].x) < hem.turned(uv[pairs[first]].x):
			first = i
	if first < 0:
		return PackedInt32Array()
	var line: PackedInt32Array = PackedInt32Array()
	var length: float = 0.0
	var at: int = first
	while true:
		line.append(pairs[at])
		line.append(pairs[at + 1])
		length += pos[pairs[at]].distance_to(pos[pairs[at + 1]])
		var next: Vector3 = pos[pairs[at + 1]].snappedf(0.00001)
		if not after.has(next) or line.size() > pairs.size():
			return PackedInt32Array()
		at = int(after[next])
		if at == first:
			hem.girth = length
			return line
	return line


## The vertex arrays of the new vertices in `corners`.
static func _between(from: Array, corners: Corners, base_from: Array = [], base_out: Array = []) -> Array:
	var a: PackedInt32Array = corners.a
	var b: PackedInt32Array = corners.b
	var share: PackedFloat32Array = corners.share
	var split_idx: PackedInt32Array = corners.split_idx
	var n_new: int = a.size()
	var old: int = (from[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var has_base: bool = not base_from.is_empty()
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	for kind: int in range(Mesh.ARRAY_INDEX):
		if from[kind] == null or kind == Mesh.ARRAY_BONES:
			continue
		if has_base and base_from[kind] != null and base_out[kind] != null and from[kind] == base_from[kind]:
			out[kind] = base_out[kind].duplicate()
			continue
		if from[kind] is PackedVector3Array:
			var src: PackedVector3Array = from[kind] as PackedVector3Array
			var dst: PackedVector3Array = PackedVector3Array()
			dst.resize(n_new)
			for i: int in range(n_new):
				dst[i] = src[a[i]]
			if kind == Mesh.ARRAY_NORMAL:
				for i: int in split_idx:
					dst[i] = src[a[i]].lerp(src[b[i]], share[i]).normalized()
			else:
				for i: int in split_idx:
					dst[i] = src[a[i]].lerp(src[b[i]], share[i])
			out[kind] = dst
		elif from[kind] is PackedVector2Array:
			var src2: PackedVector2Array = from[kind] as PackedVector2Array
			var dst2: PackedVector2Array = PackedVector2Array()
			dst2.resize(n_new)
			for i: int in range(n_new):
				dst2[i] = src2[a[i]]
			for i: int in split_idx:
				dst2[i] = src2[a[i]].lerp(src2[b[i]], share[i])
			out[kind] = dst2
		elif from[kind] is PackedColorArray:
			var srcc: PackedColorArray = from[kind] as PackedColorArray
			var dstc: PackedColorArray = PackedColorArray()
			dstc.resize(n_new)
			for i: int in range(n_new):
				dstc[i] = srcc[a[i]]
			for i: int in split_idx:
				dstc[i] = srcc[a[i]].lerp(srcc[b[i]], share[i])
			out[kind] = dstc
		elif kind == Mesh.ARRAY_WEIGHTS:
			var from_weights: PackedFloat32Array = from[kind] as PackedFloat32Array
			var from_bones: PackedInt32Array = from[Mesh.ARRAY_BONES] as PackedInt32Array
			var width: int = from_weights.size() / old
			var bones: PackedInt32Array = PackedInt32Array()
			var weights: PackedFloat32Array = PackedFloat32Array()
			bones.resize(n_new * width)
			weights.resize(n_new * width)
			for i: int in range(n_new):
				var s0: int = a[i] * width
				var d0: int = i * width
				for k: int in range(width):
					bones[d0 + k] = from_bones[s0 + k]
					weights[d0 + k] = from_weights[s0 + k]
			for i: int in split_idx:
				_mix_bones_at(from_bones, from_weights, width, a[i], b[i], share[i], bones, weights, i * width)
			out[Mesh.ARRAY_BONES] = bones
			out[kind] = weights
		elif from[kind] is PackedFloat32Array:
			var srcf: PackedFloat32Array = from[kind] as PackedFloat32Array
			var width2: int = srcf.size() / old
			var dstf: PackedFloat32Array = PackedFloat32Array()
			dstf.resize(n_new * width2)
			if width2 == 4:
				for i: int in range(n_new):
					var s0: int = a[i] * 4
					var d0: int = i * 4
					dstf[d0] = srcf[s0]
					dstf[d0 + 1] = srcf[s0 + 1]
					dstf[d0 + 2] = srcf[s0 + 2]
					dstf[d0 + 3] = srcf[s0 + 3]
			else:
				for i: int in range(n_new):
					var s0: int = a[i] * width2
					var d0: int = i * width2
					for k: int in range(width2):
						dstf[d0 + k] = srcf[s0 + k]
			out[kind] = dstf
		else: # tangents, and custom data that does not blend
			var width3: int = int(from[kind].size()) / old
			var dst_any: Variant = from[kind].slice(0, 0)
			dst_any.resize(n_new * width3)
			for i: int in range(n_new):
				var s0: int = a[i] * width3
				var d0: int = i * width3
				for k: int in range(width3):
					dst_any[d0 + k] = from[kind][s0 + k]
			out[kind] = dst_any
	return out


static func _mix_bones_at(from_bones: PackedInt32Array, from_weights: PackedFloat32Array, width: int, va: int, vb: int, t: float, bones: PackedInt32Array, weights: PackedFloat32Array, dst0: int) -> void:
	var mix: Dictionary = {}
	var wa0: float = 1.0 - t
	var sa: int = va * width
	for k: int in range(width):
		var w: float = from_weights[sa + k] * wa0
		if w > 0.0:
			var bone: int = from_bones[sa + k]
			mix[bone] = float(mix.get(bone, 0.0)) + w
	var sb: int = vb * width
	for k: int in range(width):
		var w: float = from_weights[sb + k] * t
		if w > 0.0:
			var bone: int = from_bones[sb + k]
			mix[bone] = float(mix.get(bone, 0.0)) + w
	var strongest: Array = mix.keys()
	if strongest.size() > 1:
		strongest.sort_custom(func(x: int, y: int) -> bool: return float(mix[x]) > float(mix[y]))
	var total: float = 0.0
	var take: int = mini(strongest.size(), width)
	for k: int in range(take):
		total += float(mix[strongest[k]])
	for k: int in range(width):
		bones[dst0 + k] = int(strongest[k]) if k < take else 0
		weights[dst0 + k] = float(mix[strongest[k]]) / total if (k < take and total > 0.0) else 0.0


## Appends the mixed bone weights of the vertices `of`, which count as much as `parts` says.
static func _mix_bones(from_bones: PackedInt32Array, from_weights: PackedFloat32Array, width: int, of: PackedInt32Array, parts: PackedFloat32Array, bones: PackedInt32Array, weights: PackedFloat32Array) -> void:
	var mix: Dictionary = {}
	for i: int in range(of.size()):
		for k: int in range(width):
			var weight: float = from_weights[of[i] * width + k] * parts[i]
			if weight > 0.0:
				var bone: int = from_bones[of[i] * width + k]
				mix[bone] = float(mix.get(bone, 0.0)) + weight
	var strongest: Array = mix.keys()
	if strongest.size() > 1:
		strongest.sort_custom(func(x: int, y: int) -> bool: return float(mix[x]) > float(mix[y]))
	var total: float = 0.0
	for bone: int in strongest.slice(0, width):
		total += float(mix[bone])
	for k: int in range(width):
		bones.append(int(strongest[k]) if k < strongest.size() else 0)
		weights.append(float(mix[strongest[k]]) / total if k < strongest.size() else 0.0)


# -- the sock ----------------------------------------------------------------


## Both feet of the body: -1.0 (left) and 1.0 (right) -> Foot.
static func _feet_of(body: ArrayMesh) -> Dictionary:
	var key: String = _name_of(body)
	if not _feet.has(key):
		var b_surfs: Array = GarmentBodyFit.get_body_surfaces(body)
		var arrays: Array = (b_surfs[0] as Array)[0] as Array
		var shapes: Array = (b_surfs[1] as Array)[0] as Array
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var left: PackedInt32Array = PackedInt32Array()
		var right: PackedInt32Array = PackedInt32Array()
		for i: int in range(0, idx.size(), 3):
			var p: Vector3 = pos[idx[i]]
			if p.y > CUT_Y + 0.05 or minf(p.y, minf(pos[idx[i + 1]].y, pos[idx[i + 2]].y)) > CUT_Y:
				continue
			if p.x < 0.0:
				left.append_array(idx.slice(i, i + 3))
			else:
				right.append_array(idx.slice(i, i + 3))
		var names: PackedStringArray = PackedStringArray()
		for b: int in range(body.get_blend_shape_count()):
			names.append(body.get_blend_shape_name(b))
		_feet[key] = {-1.0: _foot(arrays, left, shapes, names), 1.0: _foot(arrays, right, shapes, names)}
	return _feet[key] as Dictionary


static func _foot(arrays: Array, tris: PackedInt32Array, shapes: Array, names: PackedStringArray) -> Foot:
	# a small mesh of its own, without the doubled vertices along the seams, is quicker to walk through
	var body_pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var number: Dictionary = {}
	var ids: PackedInt32Array = PackedInt32Array()
	var pos: PackedVector3Array = PackedVector3Array()
	var tip: float = 0.0
	for i: int in range(tris.size()):
		var p: Vector3 = body_pos[tris[i]]
		if not number.has(p):
			number[p] = ids.size()
			ids.append(tris[i])
			pos.append(p)
			tip = minf(tip, p.z)
		tris[i] = int(number[p])
	var probes: Cover = Cover.new() # places that the sock must cover: the vertices, and more along the edges
	for v: int in range(pos.size()):
		probes.add(v, v, 0.0)
	for i: int in range(tris.size()):
		var a: int = tris[i]
		var b: int = tris[i + 1 if i % 3 < 2 else i - 2]
		var steps: int = ceili(pos[a].distance_to(pos[b]) / STEP) if a < b else 0
		for k: int in range(1, steps):
			probes.add(a, b, float(k) / steps)

	var planes: Array[Plane] = [] # they look forward
	var rings: Array[Ring] = []
	for at: Vector4 in PLANES:
		var upper: Vector3 = Vector3(0.0, at.y, -at.x)
		planes.append(Plane((upper - Vector3(0.0, at.w, -at.z)).normalized().cross(Vector3.RIGHT), upper))
		rings.append(Ring.new())
	planes.append(Plane(Vector3.FORWARD, -tip + 0.00001)) # touches the longest toe
	var passed: PackedInt32Array = PackedInt32Array() # the number of planes behind each of them
	for p: Vector3 in probes.places(pos):
		var low: int = 0
		var high: int = planes.size() - 1
		while low < high:
			var r: int = (low + high) / 2
			if planes[r].distance_to(p) > 0.0:
				low = r + 1
			else:
				high = r
		passed.append(low)
	for i: int in range(0, tris.size(), 3):
		var a: int = passed[tris[i]]
		var b: int = passed[tris[i + 1]]
		var c: int = passed[tris[i + 2]]
		for r: int in range(mini(a, mini(b, c)), maxi(a, maxi(b, c))):
			_cross(rings[r], planes[r], pos, tris[i], tris[i + 1], tris[i + 2])
	for r: int in range(rings.size()):
		_outline(rings[r], r)
	_straighten(rings)

	var skin: PackedVector3Array = PackedVector3Array()
	var of: PackedInt32Array = PackedInt32Array() # four vertices of the skin for each point of the sock
	var parts: PackedFloat32Array = PackedFloat32Array() # and how much of each
	var cover: Cover = Cover.new()
	for ring: Ring in rings:
		_place_columns(ring, pos, skin, of, parts, cover)
	# the longest toe touches a flat cap in front of the last ring
	var last: int = skin.size() - COLUMNS
	var middle: Vector3 = Vector3.ZERO
	for j: int in range(COLUMNS):
		middle += skin[last + j] / COLUMNS
	for size: float in [0.72, 0.0]:
		for j: int in range(COLUMNS):
			var p: Vector3 = middle.lerp(skin[last + j], size)
			skin.append(Vector3(p.x, p.y, tip))
			of.append_array(of.slice((last + j) * 4, (last + j) * 4 + 4))
			parts.append_array(parts.slice((last + j) * 4, (last + j) * 4 + 4))

	var foot: Foot = Foot.new()
	var normals: PackedVector3Array = _normals(skin)
	for i: int in range(skin.size()):
		foot.points.append(skin[i] + normals[i] * (GAP + _looser(skin[i].y)))
	_find_triangles(cover, probes, pos, foot.points, planes, passed)
	_clear_of_skin(foot.points, normals, cover, pos, PackedInt32Array(range(cover.a.size())))

	# the body shapes that reach down to the foot, and the places where one of them moves the skin or the sock over it
	var reach: Dictionary = {}
	var skin_moves: PackedByteArray = PackedByteArray()
	skin_moves.resize(pos.size())
	for b: int in range(names.size()):
		var whole: PackedVector3Array = shapes[b][Mesh.ARRAY_VERTEX]
		var moved: PackedVector3Array = PackedVector3Array()
		var reaches: bool = false
		for v: int in range(ids.size()):
			moved.append(whole[ids[v]])
			if not moved[v].is_equal_approx(pos[v]):
				skin_moves[v] = 1
				reaches = true
		if reaches:
			reach[names[b]] = moved
	var sock_moves: PackedByteArray = PackedByteArray()
	sock_moves.resize(skin.size())
	for k: int in range(of.size()):
		if skin_moves[of[k]] > 0:
			sock_moves[k / 4] = 1
	var moving: PackedInt32Array = PackedInt32Array()
	for i: int in range(cover.a.size()):
		if skin_moves[cover.a[i]] + skin_moves[cover.b[i]] + sock_moves[cover.corners[i * 3]] + sock_moves[cover.corners[i * 3 + 1]] + sock_moves[cover.corners[i * 3 + 2]] > 0:
			moving.append(i)
	for shape_name: String in reach:
		var moved: PackedVector3Array = reach[shape_name]
		var points: PackedVector3Array = foot.points.duplicate()
		for k: int in range((sock_moves.rfind(1) + 1) * 4):
			points[k / 4] += (moved[of[k]] - pos[of[k]]) * parts[k]
		_clear_of_skin(points, normals, cover, moved, moving)
		for i: int in range(points.size()):
			points[i] -= foot.points[i]
		foot.moves[shape_name] = points

	var width: int = (arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).size() / body_pos.size()
	for k: int in range(of.size()):
		of[k] = ids[of[k]]
	for i: int in range(skin.size()):
		_mix_bones(arrays[Mesh.ARRAY_BONES], arrays[Mesh.ARRAY_WEIGHTS], width, of.slice(i * 4, i * 4 + 4), parts.slice(i * 4, i * 4 + 4), foot.bones, foot.weights)
	return foot


## Adds the places where the edges of a triangle go through the plane of a ring.
static func _cross(ring: Ring, plane: Plane, pos: PackedVector3Array, a: int, b: int, c: int) -> void:
	var up: Vector3 = Vector3.RIGHT.cross(plane.normal)
	for edge: Vector2i in [Vector2i(mini(a, b), maxi(a, b)), Vector2i(mini(b, c), maxi(b, c)), Vector2i(mini(c, a), maxi(c, a))]:
		var from: float = plane.distance_to(pos[edge.x])
		var to: float = plane.distance_to(pos[edge.y])
		if (from > 0.0) == (to > 0.0) or ring.seen.has(edge):
			continue
		ring.seen[edge] = true
		var at: float = from / (from - to)
		var p: Vector3 = pos[edge.x].lerp(pos[edge.y], at)
		ring.ends.append(edge.x)
		ring.ends.append(edge.y)
		ring.share.append(at)
		ring.flat.append(Vector2(p.x, p.dot(up)))


## Brings the places on ring number `r` into one line, and spreads the columns along it.
static func _outline(ring: Ring, r: int) -> void:
	var flat: PackedVector2Array = ring.flat
	var used: PackedInt32Array = PackedInt32Array(range(flat.size()))
	if r >= TOES_FROM:
		var spots: Dictionary = {}
		for i: int in used:
			spots[flat[i]] = i
		used.clear()
		var hull: PackedVector2Array = Geometry2D.convex_hull(flat)
		for i: int in range(hull.size() - 1):
			used.append(int(spots[hull[i]]))

	# the corners in the order of the angle around the middle
	var low: Vector2 = Vector2.INF
	var high: Vector2 = -Vector2.INF
	for i: int in used:
		low = low.min(flat[i])
		high = high.max(flat[i])
	# At the ankle the columns stand at even angles, as on the leg. On the foot they are spread along the skin.
	var spread: float = smoothstep(0.0, 1.0, r / 10.0)
	var middle: Vector2 = 0.5 * (low + high)
	middle += Vector2(-signf(middle.x) * SHIN.x, SHIN.y) * (1.0 - spread)
	var order: PackedInt64Array = PackedInt64Array()
	for i: int in used:
		order.append((int(fposmod((flat[i] - middle).angle() / TAU, 1.0) * 1.0e9) << 16) | i)
	order.sort()
	var turns: PackedFloat32Array = PackedFloat32Array()
	for key: int in order:
		var i: int = key & 0xffff
		if ring.points.is_empty() or ring.points[ring.points.size() - 1].distance_squared_to(flat[i] - middle) > 1.0e-8:
			ring.line.append(i)
			ring.points.append(flat[i] - middle)
			turns.append(float(key >> 16) * 1.0e-9)
	var count: int = ring.points.size()
	var bends: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(count):
		var step: Vector2 = ring.points[(i + 1) % count] - ring.points[i]
		bends.append(absf((ring.points[i] - ring.points[posmod(i - 1, count)]).angle_to(step)))
		ring.way.append(ring.way[i] + step.length())
	var total: float = ring.way[count]
	var wide: PackedFloat32Array = PackedFloat32Array([0.0]) # the way again, where bends count as extra length
	for i: int in range(count):
		wide.append(wide[i] + ring.way[i + 1] - ring.way[i] + BENDS * total / TAU * 0.5 * (bends[i] + bends[(i + 1) % count]))

	for q: int in range(4):
		ring.quarters.append(_way_at(0.25 * q, ring.points, turns, ring.way))
	ring.quarters.append(ring.quarters[0] + total)
	for j: int in range(COLUMNS):
		var q: int = j * 4 / COLUMNS
		var from: float = ring.quarters[q]
		var length: float = fposmod(ring.quarters[q + 1] - from, total)
		var from_wide: float = _exchange(from, ring.way, wide)
		var length_wide: float = fposmod(_exchange(from + length, ring.way, wide) - from_wide, wide[count])
		var even: float = _exchange(from_wide + length_wide * fmod(j * 4.0 / COLUMNS, 1.0), wide, ring.way) - from
		var straight: float = _way_at(float(j) / COLUMNS, ring.points, turns, ring.way) - from
		ring.marks.append(lerpf(fposmod(straight + 1.0e-6, total), fposmod(even + 1.0e-6, total), spread) / length)


## Where a ray from the middle meets the outline: `turn` is its direction in turns, the result a way along the outline.
static func _way_at(turn: float, points: PackedVector2Array, turns: PackedFloat32Array, way: PackedFloat32Array) -> float:
	var i: int = posmod(turns.bsearch(turn, false) - 1, points.size())
	var a: Vector2 = points[i]
	var line: Vector2 = points[(i + 1) % points.size()] - a
	var ray: Vector2 = Vector2.from_angle(turn * TAU)
	var share: float = -a.cross(ray) / line.cross(ray) if absf(line.cross(ray)) > 1.0e-12 else 0.0
	return lerpf(way[i], way[i + 1], clampf(share, 0.0, 1.0))


## The place `at` on one scale of the outline, on the other.
static func _exchange(at: float, scale: PackedFloat32Array, other: PackedFloat32Array) -> float:
	at = fposmod(at, scale[scale.size() - 1])
	var i: int = clampi(scale.bsearch(at, false) - 1, 0, scale.size() - 2)
	return lerpf(other[i], other[i + 1], (at - scale[i]) / maxf(scale[i + 1] - scale[i], 1.0e-9))


## Lets every column run smoothly from ring to ring, because the knit follows it.
static func _straighten(rings: Array[Ring]) -> void:
	for _round: int in range(3):
		var before: PackedFloat32Array = rings[0].marks
		for r: int in range(1, rings.size() - 1):
			var here: PackedFloat32Array = rings[r].marks.duplicate()
			for j: int in range(COLUMNS):
				rings[r].marks[j] = 0.25 * before[j] + 0.5 * here[j] + 0.25 * rings[r + 1].marks[j]
			before = here


## Adds the points of the columns on one ring, and to `cover` the corners of the skin that stick out between them.
static func _place_columns(ring: Ring, pos: PackedVector3Array, skin: PackedVector3Array, of: PackedInt32Array, parts: PackedFloat32Array, cover: Cover) -> void:
	var first: int = skin.size()
	var count: int = ring.points.size()
	var segments: PackedInt32Array = PackedInt32Array()
	var flat: PackedVector2Array = PackedVector2Array()
	for j: int in range(COLUMNS):
		var q: int = j * 4 / COLUMNS
		var at: float = fposmod(ring.quarters[q] + ring.marks[j] * fposmod(ring.quarters[q + 1] - ring.quarters[q], ring.way[count]), ring.way[count])
		var i: int = clampi(ring.way.bsearch(at, false) - 1, 0, count - 1)
		var t: float = (at - ring.way[i]) / maxf(ring.way[i + 1] - ring.way[i], 1.0e-9)
		var place: Vector3 = Vector3.ZERO
		for half: int in range(2):
			var edge: int = ring.line[(i + half) % count]
			for k: int in range(2):
				var part: float = (t if half == 1 else 1.0 - t) * (ring.share[edge] if k == 1 else 1.0 - ring.share[edge])
				of.append(ring.ends[edge * 2 + k])
				parts.append(part)
				place += pos[ring.ends[edge * 2 + k]] * part
		skin.append(place)
		segments.append(i)
		flat.append(ring.points[i].lerp(ring.points[(i + 1) % count], t))
	for j: int in range(COLUMNS):
		var chord: Vector2 = (flat[(j + 1) % COLUMNS] - flat[j]).normalized()
		var i: int = segments[j]
		while i != segments[(j + 1) % COLUMNS]:
			i = (i + 1) % count
			if (ring.points[i] - flat[j]).cross(chord) > GAP - LEAST_GAP:
				var edge: int = ring.line[i]
				cover.add(ring.ends[edge * 2], ring.ends[edge * 2 + 1], ring.share[edge])
				cover.corners.append_array(PackedInt32Array([first + j, first + (j + 1) % COLUMNS, first + j + COLUMNS]))


## Adds the probes to `cover`, each with the triangle over it: in the cell between two rings that is nearest, or beside it.
static func _find_triangles(cover: Cover, probes: Cover, pos: PackedVector3Array, sock: PackedVector3Array, planes: Array[Plane], passed: PackedInt32Array) -> void:
	var spots: PackedVector3Array = probes.places(pos)
	for v: int in range(spots.size()):
		var r: int = passed[v] - 1
		if r < 0 or spots[v].y > PLANES[1].y:
			continue
		var behind: float = planes[r].distance_to(spots[v])
		var t: float = behind / (behind - planes[r + 1].distance_to(spots[v]))
		var near: float = INF
		var column: int = 0
		for j: int in range(COLUMNS):
			var away: float = sock[r * COLUMNS + j].lerp(sock[(r + 1) * COLUMNS + j], t).distance_squared_to(spots[v])
			if away < near:
				near = away
				column = j
		var best: float = -INF
		var found: PackedInt32Array = PackedInt32Array()
		for j: int in [column + COLUMNS - 1, column, column + COLUMNS - 2, column + 1]:
			var a: int = r * COLUMNS + j % COLUMNS
			var b: int = r * COLUMNS + (j + 1) % COLUMNS
			for three: PackedInt32Array in [PackedInt32Array([a, b, a + COLUMNS]), PackedInt32Array([b + COLUMNS, a + COLUMNS, b])]:
				var parts: Vector3 = _parts(spots[v], sock[three[0]], sock[three[1]], sock[three[2]])
				var inside: float = minf(parts.x, minf(parts.y, parts.z))
				if inside > best:
					best = inside
					found = three
			if best >= 0.0:
				break
		cover.add(probes.a[v], probes.b[v], probes.share[v])
		cover.corners.append_array(found)


static func _looser(y: float) -> float:
	return ANKLE_GAP * smoothstep(0.050, 0.070, y) * (1.0 - smoothstep(0.130, 0.150, y))


## Moves the sock further out where the places `which` of the skin would come through.
static func _clear_of_skin(sock: PackedVector3Array, normals: PackedVector3Array, cover: Cover, pos: PackedVector3Array, which: PackedInt32Array) -> void:
	var spots: PackedVector3Array = PackedVector3Array()
	for i: int in which:
		spots.append(pos[cover.a[i]].lerp(pos[cover.b[i]], cover.share[i]))
	var corners: PackedInt32Array = cover.corners
	for _round: int in range(4):
		var push: PackedFloat32Array = PackedFloat32Array()
		push.resize(sock.size())
		for n: int in range(which.size()):
			var i: int = which[n]
			var a: Vector3 = sock[corners[i * 3]]
			var b: Vector3 = sock[corners[i * 3 + 1]]
			var c: Vector3 = sock[corners[i * 3 + 2]]
			var missing: float = LEAST_GAP + _looser(spots[n].y) + (spots[n] - a).dot((c - a).cross(b - a).normalized())
			if missing <= 0.0:
				continue
			var parts: Vector3 = _parts(spots[n], a, b, c).clampf(0.0, 1.0)
			for k: int in range(3):
				var corner: int = corners[i * 3 + k]
				push[corner] = maxf(push[corner], missing * parts[k] / parts.length_squared())
		for i: int in range(sock.size()):
			sock[i] += normals[i] * push[i]


## The shares of the corners in the place of a triangle that is nearest to `p`. One of them is negative outside.
static func _parts(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var across: Vector3 = (b - a).cross(c - a)
	var size: float = maxf(across.length_squared(), 1.0e-18)
	var part_b: float = (p - a).cross(c - a).dot(across) / size
	var part_c: float = (b - a).cross(p - a).dot(across) / size
	return Vector3(1.0 - part_b - part_c, part_b, part_c)


## Smooth normals of rows of COLUMNS points. The last row is the middle of the cap.
static func _normals(points: PackedVector3Array) -> PackedVector3Array:
	var rows: int = points.size() / COLUMNS
	var out: PackedVector3Array = PackedVector3Array()
	for r: int in range(rows - 1):
		for j: int in range(COLUMNS):
			var along: Vector3 = points[(r + 1) * COLUMNS + j] - points[maxi(r - 1, 0) * COLUMNS + j]
			var around: Vector3 = points[r * COLUMNS + (j + 1) % COLUMNS] - points[r * COLUMNS + posmod(j - 1, COLUMNS)]
			out.append(along.cross(around).normalized())
	for j: int in range(COLUMNS):
		out.append(Vector3.FORWARD)
	return out


# -- joining both ------------------------------------------------------------


## Lets the bones and body shapes move the edge of a tube as far as the skin inside it. The edge lies between two rows of the
## model that are far apart, and would come to lie inside a bent or a fuller ankle.
static func _follow_skin(arrays: Array, shapes: Array, names: PackedStringArray, hem: Hem, foot: Foot) -> void:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var width: int = weights.size() / pos.size()
	for i: int in range(hem.line.size()):
		var column: float = hem.turns[(i + 1) / 2] * COLUMNS
		var j: int = floori(column)
		var near: PackedInt32Array = PackedInt32Array([posmod(j, COLUMNS), posmod(j + 1, COLUMNS)])
		var own_bones: PackedInt32Array = PackedInt32Array()
		var own_weights: PackedFloat32Array = PackedFloat32Array()
		_mix_bones(foot.bones, foot.weights, 4, near, PackedFloat32Array([1.0 - column + j, column - j]), own_bones, own_weights)
		for k: int in range(width):
			bones[hem.line[i] * width + k] = own_bones[k] if k < 4 else 0
			weights[hem.line[i] * width + k] = own_weights[k] if k < 4 else 0.0
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	for s: int in range(shapes.size()):
		if not foot.moves.has(names[s]):
			continue
		var move: PackedVector3Array = foot.moves[names[s]]
		var moved: PackedVector3Array = shapes[s][Mesh.ARRAY_VERTEX]
		for i: int in range(hem.line.size()):
			var column: float = hem.turns[(i + 1) / 2] * COLUMNS
			var j: int = floori(column)
			moved[hem.line[i]] = pos[hem.line[i]] + move[posmod(j, COLUMNS)].lerp(move[posmod(j + 1, COLUMNS)], column - j)
		shapes[s][Mesh.ARRAY_VERTEX] = moved


## Lets the sock carry on a cord as a stripe, one column wide. The cord itself ends on the first ring.
static func _carry_on(cord: Hem, arrays: Array, shapes: Array, stocking: Hem, leg: Array) -> void:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var edge: PackedVector3Array = leg[Mesh.ARRAY_VERTEX]
	var sides: Vector2 = Vector2(INF, -INF) # where it lies on the edge of the stocking, in turns
	var ends: Dictionary = {}
	for v: int in cord.end:
		ends[v] = true
		var least: float = INF
		var turn: float = 0.0
		for i: int in range(stocking.turns.size() - 1):
			var a: Vector3 = edge[stocking.line[i * 2]]
			var along: Vector3 = edge[stocking.line[i * 2 + 1]] - a
			var share: float = clampf((pos[v] - a).dot(along) / along.length_squared(), 0.0, 1.0)
			if pos[v].distance_squared_to(a + along * share) < least:
				least = pos[v].distance_squared_to(a + along * share)
				turn = lerpf(stocking.turns[i], stocking.turns[i + 1], share)
		sides = Vector2(minf(sides.x, turn), maxf(sides.y, turn))
	if sides.y - sides.x > 2.0 / COLUMNS:
		return # too wide for a cord
	var column: int = roundi((sides.x + sides.y) * 0.5 * COLUMNS - 0.5)
	stocking.stripe = posmod(column, COLUMNS)
	stocking.stripe_aside = sides - Vector2(column, column + 1) / COLUMNS
	stocking.stripe_tint = (arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)[cord.end[0]]
	for target: Array in [arrays] + shapes:
		var moved: PackedVector3Array = target[Mesh.ARRAY_VERTEX]
		for v: int in ends:
			moved[v].y -= PLANES[0].y - PLANES[1].y
		target[Mesh.ARRAY_VERTEX] = moved


## Lets the sock grow out of the edge `hem` of a leg, or only its first `rings`, as an open cuff `off` outside of it.
static func _add_foot(arrays: Array, shapes: Array, names: PackedStringArray, hem: Hem, foot: Foot, rings: int = 0, off: float = 0.0) -> void:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var rows: int = rings if rings > 0 else foot.points.size() / COLUMNS

	# At the top the sock is as wide as the leg. The first ring lies on the edge of the leg itself, and its columns stand
	# where the colours of the leg meet. From there they move to their places on the foot. The normals go from those of the
	# leg to those of the foot and leave out the slope between both, or the light on the leg would end in a jump.
	var leg_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var normals: PackedVector3Array = _normals(foot.points)
	var fade: PackedFloat32Array = PackedFloat32Array()
	for plane: Vector4 in PLANES:
		fade.append(smoothstep(FITTED_Y, CUT_Y, 0.5 * (plane.y + plane.w)))
	fade.resize(rows)
	var aside: PackedFloat32Array = _columns_aside(hem)
	var slip: PackedFloat32Array = PackedFloat32Array() # how far u of the leg is from that of each column there
	var points: PackedVector3Array = foot.points.duplicate()
	for i: int in range(points.size()):
		points[i] += normals[i] * off
	for column: int in range(hem.columns[0], hem.columns[0] + COLUMNS + 1):
		var j: int = column % COLUMNS
		var turn: float = float(column) / COLUMNS + aside[j]
		var i: int = clampi(hem.turns.bsearch(turn, false) - 1, 0, hem.turns.size() - 2)
		var share: float = clampf((turn - hem.turns[i]) / maxf(hem.turns[i + 1] - hem.turns[i], 0.00001), 0.0, 1.0)
		slip.append(lerpf(uv[hem.line[i * 2]].x, uv[hem.line[i * 2 + 1]].x, share) - hem.turned(float(column) / COLUMNS))
		if column == hem.columns[0]:
			continue # the last column has the same place, on the other side of the seam
		var stands_off: Vector3 = pos[hem.line[i * 2]].lerp(pos[hem.line[i * 2 + 1]], share) - points[j]
		var leg_normal: Vector3 = leg_normals[hem.line[i * 2]].lerp(leg_normals[hem.line[i * 2 + 1]], share)
		for r: int in range(rows):
			if fade[r] == 0.0:
				break
			points[r * COLUMNS + j] += stands_off * fade[r]
			normals[r * COLUMNS + j] = normals[r * COLUMNS + j].lerp(leg_normal, fade[r]).normalized()
	var way: PackedFloat32Array = PackedFloat32Array([0.0]) # of each row from the cut
	for r: int in range(1, rows):
		var step: float = 0.0
		for j: int in range(COLUMNS):
			step += points[r * COLUMNS + j].distance_to(points[(r - 1) * COLUMNS + j]) / COLUMNS
		way.append(way[r - 1] + step)

	var sheet: Sheet = Sheet.new()
	sheet.first = pos.size()
	_weave(sheet, hem, arrays[Mesh.ARRAY_TEX_UV2], way, rings > 0)

	var fresh_pos: PackedVector3Array = PackedVector3Array()
	var fresh_normals: PackedVector3Array = PackedVector3Array()
	var fresh_tangents: PackedFloat32Array = PackedFloat32Array()
	var fresh_uv: PackedVector2Array = PackedVector2Array()
	var fresh_bones: PackedInt32Array = PackedInt32Array()
	var fresh_weights: PackedFloat32Array = PackedFloat32Array()
	var width: int = (arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).size() / sheet.first
	var flip: float = (arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array)[hem.line[0] * 4 + 3] if arrays[Mesh.ARRAY_TANGENT] != null else 1.0
	for v: int in range(sheet.rows.size()):
		var r: int = sheet.rows[v]
		var j: int = sheet.columns[v] % COLUMNS
		var i: int = r * COLUMNS + j
		var ring: int = mini(r, foot.points.size() / COLUMNS - 2) * COLUMNS # the last row of the foot is a single point
		var around: Vector3 = points[ring + (j + 1) % COLUMNS] - points[ring + posmod(j - 1, COLUMNS)]
		around = (around - normals[i] * normals[i].dot(around)).normalized() * (-1.0 if hem.mirrored else 1.0)
		fresh_pos.append(points[i])
		fresh_normals.append(normals[i])
		for part: float in [around.x, around.y, around.z, flip]:
			fresh_tangents.append(part)
		var u: float = hem.turned(float(sheet.columns[v]) / COLUMNS) + slip[sheet.columns[v] - hem.columns[0]] * fade[r]
		fresh_uv.append(Vector2(u, uv[hem.line[0]].y + hem.knit * way[r]))
		for k: int in range(width):
			fresh_bones.append(foot.bones[i * 4 + k] if k < 4 else 0)
			fresh_weights.append(foot.weights[i * 4 + k] if k < 4 else 0.0)

	for s: int in range(-1, shapes.size()):
		var target: Array = arrays if s < 0 else shapes[s]
		var moved: PackedVector3Array = fresh_pos
		if s >= 0 and foot.moves.has(names[s]):
			var move: PackedVector3Array = foot.moves[names[s]]
			moved = fresh_pos.duplicate()
			for v: int in range(moved.size()):
				moved[v] += move[sheet.rows[v] * COLUMNS + sheet.columns[v] % COLUMNS]
		_grow(target, Mesh.ARRAY_VERTEX, moved)
		_grow(target, Mesh.ARRAY_NORMAL, fresh_normals)
		_grow(target, Mesh.ARRAY_TANGENT, fresh_tangents)
	if arrays[Mesh.ARRAY_COLOR] != null: # for the outline: the plain normal, and lines as strong as on the leg
		var fresh_colours: PackedColorArray = PackedColorArray()
		fresh_colours.resize(sheet.rows.size())
		fresh_colours.fill(Color(0.5, 0.5, 1.0, (arrays[Mesh.ARRAY_COLOR] as PackedColorArray)[hem.line[0]].a))
		_grow(arrays, Mesh.ARRAY_COLOR, fresh_colours)
	_grow(arrays, Mesh.ARRAY_TEX_UV, fresh_uv)
	_grow(arrays, Mesh.ARRAY_TEX_UV2, sheet.tints)
	_grow(arrays, Mesh.ARRAY_BONES, fresh_bones)
	_grow(arrays, Mesh.ARRAY_WEIGHTS, fresh_weights)
	_grow(arrays, Mesh.ARRAY_INDEX, sheet.triangles)


static func _grow(arrays: Array, kind: int, more: Variant) -> void:
	if arrays[kind] != null:
		var whole: Variant = arrays[kind]
		whole.append_array(more)
		arrays[kind] = whole


## How far each column stands beside its place, in turns, so that the sock begins with stripes as wide as those of the leg.
static func _columns_aside(hem: Hem) -> PackedFloat32Array:
	var aside: PackedFloat32Array = PackedFloat32Array()
	aside.resize(COLUMNS)
	if hem.stripe >= 0:
		for k: int in range(COLUMNS): # from the right side of the stripe around the leg to its left side
			aside[(hem.stripe + 1 + k) % COLUMNS] = lerpf(hem.stripe_aside.y, hem.stripe_aside.x, float(k) / (COLUMNS - 1))
	if hem.colours.size() == 2:
		return aside # a single colour
	for c: int in range(hem.colours.size() - 1):
		var first: int = hem.columns[c]
		var last: int = hem.columns[c + 1]
		var from: float = hem.turns[hem.colours[c]] - float(first) / COLUMNS
		var to: float = hem.turns[hem.colours[c + 1]] - float(last) / COLUMNS
		for j: int in range(first, last):
			aside[j % COLUMNS] = lerpf(from, to, float(j - first) / (last - first))
	return aside


## Makes the triangles between the edge of the leg and the rows of the sock. The last row is a single point, unless it is `open`.
static func _weave(sheet: Sheet, hem: Hem, uv2: PackedVector2Array, way: PackedFloat32Array, open: bool) -> void:
	for c: int in range(hem.colours.size() - 1):
		var tint: Vector2 = uv2[hem.line[hem.colours[c] * 2]]
		var end: int = hem.colours[c + 1]
		var last: int = hem.columns[c + 1]
		# The leg has fewer vertices there than the first ring, and in other places. Whichever side is behind takes a step.
		var i: int = hem.colours[c]
		var j: int = hem.columns[c]
		while i < end or j < last:
			var next_i: float = (hem.turns[i + 1] - hem.turns[hem.colours[c]]) / maxf(hem.turns[end] - hem.turns[hem.colours[c]], 0.00001) if i < end else INF
			var next_j: float = float(j + 1 - hem.columns[c]) / (last - hem.columns[c]) if j < last else INF
			if next_i <= next_j:
				sheet.triangle(hem.line[i * 2], hem.line[i * 2 + 1], sheet.vertex(1, j, tint))
				i += 1
			else:
				sheet.triangle(hem.line[i * 2] if i < end else hem.line[end * 2 - 1], sheet.vertex(1, j + 1, tint), sheet.vertex(1, j, tint))
				j += 1
		for r: int in range(1, way.size() - 1):
			# Stripes along the leg run on to the toes. Rings around it follow at the distance they had on the tube.
			var shade: Vector2 = _band_at(hem.bands, CUT_Y - 0.5 * (way[r] + way[r + 1])) if hem.colours.size() == 2 else tint
			for column: int in range(hem.columns[c], last):
				var own: Vector2 = hem.stripe_tint if column % COLUMNS == hem.stripe else shade
				sheet.triangle(sheet.vertex(r, column, own), sheet.vertex(r, column + 1, own), sheet.vertex(r + 1, column, own))
				if open or r < way.size() - 2:
					sheet.triangle(sheet.vertex(r, column + 1, own), sheet.vertex(r + 1, column + 1, own), sheet.vertex(r + 1, column, own))


## The palette entry that the tube had at the height `y`, or at its lower end.
static func _band_at(bands: PackedVector4Array, y: float) -> Vector2:
	var best: Vector4 = bands[0]
	var least: float = INF
	for band: Vector4 in bands:
		# inside a triangle the one that reaches furthest around the place counts, outside the nearest
		var miss: float = maxf(band.x - y, y - band.y)
		if miss < least:
			least = miss
			best = band
	return Vector2(best.z, best.w)
