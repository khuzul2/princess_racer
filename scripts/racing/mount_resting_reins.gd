class_name MountRestingReins
extends RefCounted
## Reins of a mount that nobody holds, as the approved sheets show them: one closed loop that hangs from both bit
## rings, lies over mane and shoulder and ends on the saddle, in front of the pommel or behind its horn. Held up by its
## middle it is also what her left hand holds alone: both reins then wrap around the neck.

## loop, leave  middle of the loop and the point on the right where it leaves the saddle, from SaddleAnchor (metres)
## length       strap from the bit ring to `leave`
## ring         radius of the bit ring; the socket ReinBit_* is its point at the lower back
## middle, lean only where the socket lies elsewhere: middle of the right ring from its socket, and how far outward the ring
##              leans per metre up and back
## over, ridge  with wings: the strap passes `over` the withers in front of the wing's root, from SaddleAnchor, and lies on the
##              back from there to `leave`: its height above the straight line at equal steps
## rise         so much higher it lies there while the wings beat, because their roots swell up under it
## held         where it passes the withers in her hand, if the straight way there would lead through the wing's root
## breast       the lion wears no bridle: his rings hang on the breast strap, with the socket at the upper back. His sheet
##              shows no reins, so they are only there with a rider
const SPEC: Dictionary = {
	"mount_horse": {"loop": Vector3(0.0, -0.0026, -0.2235), "leave": Vector3(0.085, -0.0266, -0.231), "length": 0.87, "ring": 0.0369},
	"mount_unicorn": {"loop": Vector3(0.0, 0.0479, -0.1309), "leave": Vector3(0.062, 0.0379, -0.1809), "length": 0.85, "ring": 0.0363},
	"mount_kirin": {"loop": Vector3(0.0, 0.0455, -0.1179), "leave": Vector3(0.06, 0.031, -0.1599), "length": 0.765, "ring": 0.0328},
	"mount_pony": {"loop": Vector3(0.0, 0.04, -0.0919), "leave": Vector3(0.062, 0.0155, -0.1299), "length": 0.581, "ring": 0.0231},
	"mount_pegasus": {"loop": Vector3(0.0, 0.0432, -0.1197), "leave": Vector3(0.0597, 0.0431, -0.1647), "length": 0.832, "over": Vector3(0.1159, 0.0659, -0.396), "ridge": [0.010, 0.007, -0.004, -0.002, -0.017, 0.011, 0.002], "ring": 0.0314},
	"mount_alicorn": {"loop": Vector3(0.0, -0.003, -0.2391), "leave": Vector3(0.1178, -0.042, -0.3235), "length": 0.907, "over": Vector3(0.1946, -0.0309, -0.5228), "ridge": [0.012, 0.020, 0.009, 0.009, 0.006, -0.018, -0.007], "ring": 0.0308},
	"mount_griffin": {"loop": Vector3(0.0, -0.0462, -0.2078), "leave": Vector3(0.13, -0.0413, -0.2818), "length": 0.892, "over": Vector3(0.1854, 0.0553, -0.5365), "ridge": [0.020, 0.025, 0.035, 0.021, 0.015, 0.007, 0.0], "ring": 0.0215, "middle": Vector3(-0.0024, -0.0010, -0.0199), "lean": Vector2(0.161, 0.376)},
	"mount_dragon": {"loop": Vector3(0.0, -0.0475, -0.2213), "leave": Vector3(0.0537, -0.0416, -0.2662), "length": 0.901, "over": Vector3(0.1887, 0.124, -0.5767), "ridge": [0.004, 0.032, 0.045, 0.043, 0.033, 0.006, -0.006], "rise": 0.014, "held": Vector3(0.150, 0.190, -0.60), "ring": 0.0235, "middle": Vector3(0.0056, -0.0062, -0.0237), "lean": Vector2(0.917, 0.319)},
	"mount_wyvern": {"loop": Vector3(0.0, -0.0011, -0.2194), "leave": Vector3(0.05, 0.0174, -0.269), "length": 0.940, "over": Vector3(0.1262, 0.1251, -0.5427), "ridge": [0.013, 0.038, 0.056, 0.054, 0.062, 0.048, 0.015], "rise": 0.010, "held": Vector3(0.120, 0.190, -0.56), "ring": 0.0235, "middle": Vector3(0.0040, 0.0, -0.0219), "lean": Vector2(0.827, 0.307)},
	"mount_lion": {"loop": Vector3(0.0, 0.074, -0.144), "leave": Vector3(0.028, 0.070, -0.168), "length": 0.50, "ring": 0.0333, "breast": true},
}

const HANG: int = 18 ## rows from the bit to `leave`, closer together at both ends and where the strap bends over the withers
const ROUND: float = 0.06 ## so far before and behind `over` it bends, as a share of the whole way
const HOOK: int = 5 ## rows from there to the middle of the loop
const SEG: int = 4 ## corners of the strap
const JOINTS: Array[String] = ["Spine_02", "Spine_03", "Chest", "Neck_01", "Neck_02", "Neck_03", "Head"]
const TRUNK: Array[String] = ["Spine_02", "Spine_03", "Spine_04", "Spine_05"] # the same for rings on the breast strap
const GAP: float = 0.007 ## from the middle of the strap to whatever it lies on
const HAIR: float = 0.004 ## more for hair
const SLACK: float = 0.02 ## share of its length that the strap always has to spare
const SLIDE_PER_SEC: float = 10.0 ## so fast the strap slides over an edge under it, instead of jumping
const YIELD: float = 0.005 ## so far leather or skin may move into the strap before it gives way at once

static var _reliefs: Dictionary[String, Array] = {} # of skin and tack, and of the hair, by mount
static var _index: PackedInt32Array = PackedInt32Array() # the same for every loop
static var _index_cut: PackedInt32Array = PackedInt32Array() # without the part between her hands

var hair_lift: float = 0.30 ## so far locks may lift the strap off the neck; what flies higher in the wind passes over it
var wing_beat: float = 0.0 ## 0 the wings rest, 1 they beat, 2 they are thrown up

var _share: PackedFloat32Array = PackedFloat32Array() # way from the bit to `leave`, for every row
var _skel: Skeleton3D
var _bits: Array[Node3D] # left, right
var _length: float
var _ring: float
var _ring_middle: Vector3 # of the right one, from its socket
var _ring_slope: Vector2 # way outward per metre up and back
var _over: Vector3 = Vector3.INF # on the resting mount, right side
var _held: Vector3 = Vector3.INF # the same point while she holds the loop
var _ridge: PackedFloat32Array
var _swell: float = 0.0 # rise
var _rise: float = 0.0 # follows wing_beat
var _chest: int
var _bones: PackedInt32Array = PackedInt32Array()
var _joints: PackedVector3Array = PackedVector3Array() # where they rest, and the end of the head
var _to_rest: Array[Transform3D] = []
var _from_rest: Array[Transform3D] = [] # inverse of the rest, for every bone
var _moves: Array[Transform3D] = [] # from rest to the pose, for every bone
var _loop: PackedVector3Array = PackedVector3Array() # on the resting saddle from `leave` to the middle, right side
var _loop_grip: Array[Dictionary] = [] # share of every bone in the leather under it
var _relief: Array = []
var _hands: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO] # left, right
var _lift: float = 0.0 # 1 = the loop is in her hands, 0 = on the saddle
var _hair: float = 0.30 # follows hair_lift
var _pushed: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()] # how far out every row lies, left and right

var _points: PackedVector3Array = PackedVector3Array()
var _faces: PackedVector3Array = PackedVector3Array() # where the broad side of the strap looks
var _drawn: PackedVector3Array = PackedVector3Array()
var _verts: PackedVector3Array = PackedVector3Array()
var _norms: PackedVector3Array = PackedVector3Array()


## The farthest points of some meshes to either side of the resting mount, on a grid over its side view. Every node knows
## the farthest one within a cell, so that nothing thin slips through, and the bones that carry it.
class Relief:
	const CELL: float = 0.02

	var low: Vector2 # z and y of the first node
	var size: Vector2i
	var place: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()] # left, right
	var owner: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()] # vertex, counted over all surfaces
	var bones: PackedInt32Array = PackedInt32Array() # of every vertex
	var weights: PackedFloat32Array = PackedFloat32Array()
	var stride: int = 4

	func _init(corner: Vector2, far_corner: Vector2) -> void:
		low = corner
		size = Vector2i(((far_corner - corner) / CELL).ceil()) + Vector2i.ONE
		for side: int in range(2):
			place[side].resize(size.x * size.y)
			owner[side].resize(size.x * size.y)

	## `wanted` decides by the middle of a face, mirrored to the right side, if it counts. `winged`: the reins run between
	## the wings, whose skin and claws move too far, and under the horns.
	func add(mi: MeshInstance3D, skel: Skeleton3D, wanted: Callable = func(_middle: Vector3) -> bool: return true, winged: bool = false) -> void:
		var left: PackedVector3Array = place[0]
		var right: PackedVector3Array = place[1]
		var left_owner: PackedInt32Array = owner[0]
		var right_owner: PackedInt32Array = owner[1]
		for s: int in range(mi.mesh.get_surface_count()):
			var skin_of: Material = mi.mesh.surface_get_material(s)
			if winged and skin_of != null and (skin_of.resource_name.contains("wings") or skin_of.resource_name.contains("accents")):
				continue
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var first: int = bones.size() / stride
			var own: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var names: PackedInt32Array = PackedInt32Array()
			for bind: int in range(mi.skin.get_bind_count()):
				names.append(mi.skin.get_bind_bone(bind) if mi.skin.get_bind_bone(bind) >= 0 else skel.find_bone(mi.skin.get_bind_name(bind)))
			for k: int in range(own.size()):
				own[k] = names[own[k]]
			bones.append_array(own)
			weights.append_array(arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array)
			for f: int in range(0, index.size(), 3):
				var a: Vector3 = verts[index[f]]
				var b: Vector3 = verts[index[f + 1]]
				var c: Vector3 = verts[index[f + 2]]
				var mid: Vector3 = (a + b + c) / 3.0
				var u: Vector2 = (Vector2(mid.z, mid.y) - low) / CELL
				if u.x < 0.0 or u.y < 0.0 or u.x > size.x or u.y > size.y or not wanted.call(Vector3(absf(mid.x), mid.y, mid.z)):
					continue
				var n: int = maxi(1, ceili(sqrt(maxf(a.distance_squared_to(b), maxf(b.distance_squared_to(c), c.distance_squared_to(a)))) / CELL))
				for i: int in range(n + 1):
					for k: int in range(n + 1 - i):
						var p: Vector3 = a + (b - a) * (float(i) / n) + (c - a) * (float(k) / n)
						var x: int = roundi((p.z - low.x) / CELL)
						var y: int = roundi((p.y - low.y) / CELL)
						if x < 0 or y < 0 or x >= size.x or y >= size.y:
							continue
						var at: int = y * size.x + x
						if p.x > right[at].x:
							right[at] = p
							right_owner[at] = first + index[f + (1 if 2 * i > n else (2 if 2 * k > n else 0))]
						elif p.x < left[at].x:
							left[at] = p
							left_owner[at] = first + index[f + (1 if 2 * i > n else (2 if 2 * k > n else 0))]

	func widen() -> void:
		for side: int in range(2):
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var old: PackedVector3Array = place[side].duplicate()
				var old_owner: PackedInt32Array = owner[side].duplicate()
				for y: int in range(step.y, size.y - step.y):
					for x: int in range(step.x, size.x - step.x):
						var at: int = y * size.x + x
						for other: int in [at - step.y * size.x - step.x, at + step.y * size.x + step.x]:
							if absf(old[other].x) > absf(place[side][at].x):
								place[side][at] = old[other]
								owner[side][at] = old_owner[other]

	## Where this one has nothing, the one below it lies open, as if it were `lower` than it is.
	func lay_over(below: Relief, lower: float) -> void:
		var first: int = bones.size() / stride
		bones.append_array(below.bones)
		weights.append_array(below.weights)
		for side: int in range(2):
			for at: int in range(size.x * size.y):
				if place[side][at].x == 0.0 and below.place[side][at].x != 0.0:
					place[side][at] = below.place[side][at] + Vector3(lower if side == 0 else -lower, 0.0, 0.0)
					owner[side][at] = first + below.owner[side][at]

	func _moved(side: int, at: int, moves: Array[Transform3D]) -> Vector3:
		var p: Vector3 = place[side][at]
		var out: Vector3 = Vector3.ZERO
		for k: int in range(owner[side][at] * stride, (owner[side][at] + 1) * stride):
			if weights[k] > 0.0:
				out += moves[bones[k]] * p * weights[k]
		return out

	## How far out to that side something lies beside `p` now, negative when the head has turned it past the middle, and
	## `none` where there is nothing. At an edge it runs out within one cell, so that the strap doesn't jump. `rest` is about
	## where that place is on the resting mount.
	func reach(side: int, p: Vector3, rest: Vector3, moves: Array[Transform3D], none: float) -> float:
		var q: Vector2 = Vector2(rest.z, rest.y)
		for turn: int in range(4):
			var u: Vector2i = Vector2i(((q - low) / CELL).round())
			if u.x < 0 or u.y < 0 or u.x >= size.x or u.y >= size.y:
				return none
			var at: int = u.y * size.x + u.x
			if place[side][at].x == 0.0:
				break
			var off: Vector3 = (p - _moved(side, at, moves)) * Vector3(0.0, 1.0, 1.0)
			var main: int = owner[side][at] * stride
			for k: int in range(main + 1, (owner[side][at] + 1) * stride):
				if weights[k] > weights[main]:
					main = k
			var back: Vector3 = moves[bones[main]].basis.inverse() * off
			q = Vector2(place[side][at].z + back.z, place[side][at].y + back.y)
		var f: Vector2 = (q - low) / CELL
		var x: int = clampi(floori(f.x), 0, size.x - 2)
		var y: int = clampi(floori(f.y), 0, size.y - 2)
		f = (f - Vector2(x, y)).clampf(0.0, 1.0)
		var far: float = 0.0
		for k: int in range(4):
			var at: int = (y + k / 2) * size.x + x + k % 2
			var here: float = none if place[side][at].x == 0.0 else _moved(side, at, moves).x * (1.0 if side == 1 else -1.0)
			far += here * (f.x if k % 2 == 1 else 1.0 - f.x) * (f.y if k > 1 else 1.0 - f.y)
		return far


static func fits(mount_id: String, ridden: bool = false) -> bool:
	return SPEC.has(mount_id) and (ridden or not SPEC[mount_id].has("breast"))


func _init(mount_id: String, skel: Skeleton3D, meshes: Array[MeshInstance3D], saddle: Node3D, bit_l: Node3D, bit_r: Node3D) -> void:
	_skel = skel
	_bits = [bit_l, bit_r]
	_length = float(SPEC[mount_id]["length"])
	_ring = float(SPEC[mount_id]["ring"])
	var bit: Vector3 = _at_rest(bit_r).origin
	for joint: String in (TRUNK if SPEC[mount_id].has("breast") else JOINTS):
		_bones.append(skel.find_bone(joint))
		_joints.append(skel.get_bone_global_rest(_bones[-1]).origin)
	_joints.append(bit * Vector3(0.0, 1.0, 1.0))
	_to_rest.resize(_bones.size())
	_moves.resize(skel.get_bone_count())
	for bone: int in range(_moves.size()):
		_from_rest.append(skel.get_bone_global_rest(bone).affine_inverse())
	var anchor: Transform3D = _at_rest(saddle)
	var leave: Vector3 = anchor * (SPEC[mount_id]["leave"] as Vector3)
	var middle: Vector3 = anchor * (SPEC[mount_id]["loop"] as Vector3)
	if SPEC[mount_id].has("over"):
		_over = anchor * (SPEC[mount_id]["over"] as Vector3)
		_ridge = PackedFloat32Array([0.0] + (SPEC[mount_id]["ridge"] as Array) + [0.0])
		_chest = skel.find_bone("Chest")
		_swell = float(SPEC[mount_id].get("rise", 0.0))
		if SPEC[mount_id].has("held"):
			_held = anchor * (SPEC[mount_id]["held"] as Vector3)
	_share_out(bit, leave)
	for i: int in range(HOOK + 1):
		var c: float = cos(float(i) / float(HOOK) * PI * 0.5)
		_loop.append(middle + (leave - middle) * Vector3(c, c * c, c * c))
	if not _reliefs.has(mount_id):
		var low: Vector2 = Vector2(minf(bit.z, leave.z) - 0.05, minf(bit.y, leave.y) - 0.45)
		var high: Vector2 = Vector2(maxf(bit.z, leave.z) + 0.35, maxf(bit.y, leave.y) + 0.25)
		var firm: Relief = Relief.new(low, high)
		var hair: Relief = Relief.new(low, high)
		for mi: MeshInstance3D in meshes:
			if String(mi.name).contains("Body"):
				firm.add(mi, skel, func(_middle: Vector3) -> bool: return true, _over.is_finite())
			elif String(mi.name).contains("Tack"):
				firm.add(mi, skel, func(middle: Vector3) -> bool: return middle.distance_to(bit) > 2.2 * _ring)
			elif String(mi.name).contains("Mane") or String(mi.name).contains("Collar"):
				hair.add(mi, skel)
		firm.widen()
		hair.widen()
		hair.widen() # the tip of a lock fits between two rows
		hair.lay_over(firm, HAIR)
		_reliefs[mount_id] = [firm, hair]
	_relief = _reliefs[mount_id]
	_hold_to_leather(meshes)
	if SPEC[mount_id].has("middle"):
		_ring_middle = SPEC[mount_id]["middle"]
		_ring_slope = SPEC[mount_id]["lean"]
	else:
		_find_ring(meshes, _at_rest(bit_r).affine_inverse(), Vector3(0.0, -0.68, -0.68) if SPEC[mount_id].has("breast") else Vector3(0.0, 0.50, -0.86))
	_points.resize(2 * (HANG + HOOK) - 1)
	_faces.resize(_points.size())
	_verts.resize(_points.size() * SEG)
	_norms.resize(_verts.size())


func _at_rest(node: Node3D) -> Transform3D:
	return _skel.get_bone_global_rest(_skel.find_bone((node.get_parent() as BoneAttachment3D).bone_name)) * node.transform


## Bones and weights of the leather next to every point of the loop, so that both move together.
func _hold_to_leather(meshes: Array[MeshInstance3D]) -> void:
	var near: PackedFloat32Array = PackedFloat32Array()
	near.resize(_loop.size())
	near.fill(INF)
	_loop_grip.resize(_loop.size())
	for mi: MeshInstance3D in meshes:
		if not String(mi.name).contains("Tack"):
			continue
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride: int = bones.size() / verts.size()
		for v: int in range(verts.size()):
			if verts[v].distance_squared_to(_loop[0]) > 0.04:
				continue
			for i: int in range(_loop.size()):
				if verts[v].distance_squared_to(_loop[i]) < near[i]:
					near[i] = verts[v].distance_squared_to(_loop[i])
					_loop_grip[i] = {}
					for k: int in range(v * stride, (v + 1) * stride):
						if weights[k] > 0.0:
							var bone: int = mi.skin.get_bind_bone(bones[k])
							_loop_grip[i][bone if bone >= 0 else _skel.find_bone(mi.skin.get_bind_name(bones[k]))] = weights[k]


## The bit ring leans with the horse's jaw. Its socket is the point at the lower back, where the reins hang while the mount stands.
func _find_ring(meshes: Array[MeshInstance3D], to_socket: Transform3D, middle: Vector3) -> void:
	_ring_middle = middle * _ring
	var wire: PackedVector3Array = PackedVector3Array()
	for mi: MeshInstance3D in meshes:
		if String(mi.name).contains("Tack"):
			for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
				var p: Vector3 = to_socket * v - _ring_middle
				if absf(p.x) < _ring and absf(Vector2(p.y, p.z).length() / _ring - 1.0) < 0.25:
					wire.append(p)
	var sums: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	for p: Vector3 in wire:
		sums[0] += p.x / wire.size()
		sums[1] += p.x * p.y
		sums[2] += p.y * p.y
		sums[3] += p.x * p.z
		sums[4] += p.z * p.z
	_ring_middle.x = sums[0]
	_ring_slope = Vector2(sums[1] / sums[2], sums[3] / sums[4])


## To call when something else has been drawn into the mesh: the loop is then laid anew, and at once where it belongs.
func forget() -> void:
	_drawn.clear()
	for side: int in range(2):
		_pushed[side].clear()


## Draws the loop into `mesh`, in the space of the mount. `half` holds half the strap's thickness and width, `sec` the time
## since the last call: without it the strap lies at once where it belongs. `hands`, the ends of the left and the right
## rein in the same space, and `lift` are for a rider: 1 is in her hands, 0 on the saddle. Nothing is drawn between her hands.
## With `free` 1 both reins run along `curves` instead, as while she holds one in each hand: four points of a Bézier curve from
## bit to hand for the left one, then four for the right one.
func lay(mesh: ArrayMesh, to_mount: Transform3D, half: Vector2, sec: float = INF, hands: PackedVector3Array = [], lift: float = 0.0, curves: PackedVector3Array = [], free: float = 0.0) -> void:
	_lift = lift if hands.size() == 2 else 0.0
	if _lift > 0.0:
		_hands = to_mount.affine_inverse() * hands
	_hair = hair_lift if _drawn.is_empty() else move_toward(_hair, hair_lift, 0.5 * sec)
	_rise = _swell * wing_beat if _drawn.is_empty() else move_toward(_rise, _swell * wing_beat, 0.08 * sec)
	for bone: int in range(_moves.size()):
		_moves[bone] = _skel.get_bone_global_pose(bone) * _from_rest[bone]
	for i: int in range(_bones.size()):
		_to_rest[i] = _moves[_bones[i]].affine_inverse()
	var share: float = 1.0 - exp(-SLIDE_PER_SEC * sec)
	_lay_side(1.0, share)
	_lay_side(-1.0, share)
	var rows: int = _points.size()
	var still: bool = _drawn.size() == rows and mesh.get_surface_count() > 0
	for i: int in range(rows):
		_points[i] = to_mount * _points[i]
		if free > 0.0 and (i < HANG or i >= rows - HANG):
			var c: int = 4 if i < HANG else 0
			_points[i] = _points[i].lerp(curves[c].bezier_interpolate(curves[c + 1], curves[c + 2], curves[c + 3], _share[mini(i, rows - 1 - i)]), free)
		still = still and _points[i].distance_squared_to(_drawn[i]) < 1.0e-6
	if still:
		return
	_drawn = _points.duplicate()
	for i: int in range(rows):
		var along: Vector3 = (_points[mini(i + 1, rows - 1)] - _points[maxi(i - 1, 0)]).normalized()
		var out: Vector3 = to_mount.basis * _faces[i]
		out = (out - along * out.dot(along)).normalized()
		var edge: Vector3 = out.cross(along)
		var size: Vector2 = half if i < HANG or i >= rows - HANG else half * smoothstep(0.5, 0.2, _lift)
		for k: int in range(SEG):
			var to_out: float = 1.0 if k == 0 or k == 3 else -1.0
			var to_edge: float = 1.0 if k < 2 else -1.0
			_norms[i * SEG + k] = (out * to_out + edge * to_edge) * sqrt(0.5)
			_verts[i * SEG + k] = _points[i] + out * (to_out * size.x) + edge * (to_edge * size.y)
	if _index.is_empty():
		for i: int in range(rows - 1):
			for k: int in range(SEG):
				var a: int = i * SEG + k
				var b: int = i * SEG + (k + 1) % SEG
				var quad: PackedInt32Array = [a, b, b + SEG, a, b + SEG, a + SEG]
				_index.append_array(quad)
				if i < HANG - 1 or i >= rows - HANG:
					_index_cut.append_array(quad)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _norms
	arrays[Mesh.ARRAY_INDEX] = _index_cut if _lift > 0.5 else _index
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## One side from the bit ring to the middle of the loop. The strap keeps its length, so it hangs lower when the head comes
## closer. Seen from above it runs straight, except where neck, mane or shoulder push it outward.
func _lay_side(side: float, share: float) -> void:
	var number: int = 1 if side > 0.0 else 0
	var leave: Vector3 = _loop_place(0, side)
	var socket: Transform3D = _skel.global_transform.affine_inverse() * _bits[number].global_transform
	var middle: Vector3 = _ring_middle * Vector3(side, 1.0, 1.0)
	var sag: float = _sag(socket * middle, leave)
	var pull: Vector3 = socket.basis.inverse() * (leave - socket * middle + Vector3(0.0, -4.0 * sag, 0.0))
	pull = Vector3(0.0, pull.y, pull.z).normalized() * _ring
	pull.x = side * (pull.y * _ring_slope.x + pull.z * _ring_slope.y)
	if _over.is_finite(): # on these mounts the rings lean so far that the strap would come off the wire
		pull = pull.normalized() * _ring
	var bit: Vector3 = socket * (middle + pull) # the strap slides along the ring
	sag = _sag(bit, leave)
	var spots: PackedVector3Array = PackedVector3Array()
	var least: PackedFloat32Array = PackedFloat32Array()
	var hard: PackedFloat32Array = PackedFloat32Array()
	var over: Vector3 = Vector3.INF
	var past: float = 1.0
	var bump: Vector3 = Vector3.ZERO
	if _over.is_finite() and (_lift < 1.0 or _held.is_finite()):
		over = _moves[_chest] * (_over * Vector3(side, 1.0, 1.0))
		past = bit.distance_to(over) / (bit.distance_to(over) + over.distance_to(leave))
		if _held.is_finite():
			var high: Vector3 = _moves[_chest] * (_held * Vector3(side, 1.0, 1.0))
			var here: Vector3 = bit.lerp(leave, past) - Vector3(0.0, sag * 4.0 * past * (1.0 - past), 0.0)
			bump = Vector3(high.x, maxf(high.y, here.y), high.z) - here
	for i: int in range(HANG):
		var t: float = _share[i]
		var p: Vector3 = bit.lerp(leave, t) - Vector3(0.0, sag * 4.0 * t * (1.0 - t), 0.0)
		if past < 1.0:
			var s: float = t / past if t < past else (1.0 - t) / (1.0 - past)
			p = _over_withers(t, past, bit, over, leave).lerp(p + bump * s * (2.0 - s), _lift)
		spots.append(p)
		var free: float = smoothstep(0.0, 0.03, p.distance_to(bit)) if i < HANG - 1 else 0.0
		if t > past: # it lies on top, where nothing pushes it outward
			free *= 0.0 if _held.is_finite() else _lift
		if free == 0.0:
			least.append(0.0)
			hard.append(0.0)
			continue
		var rest: Vector3 = _back_to_rest(p)
		var none: float = side * p.x - GAP
		var firm: float = (_relief[0] as Relief).reach(number, p, rest, _moves, none)
		var far: float = maxf(firm, minf((_relief[1] as Relief).reach(number, p, rest, _moves, none - HAIR) + HAIR, firm + _hair))
		least.append(maxf(0.0, far + GAP - side * p.x) * free)
		hard.append((firm + GAP - side * p.x) * free)
	var out: PackedFloat32Array = _stretch(least)
	for i: int in range(HANG):
		if _pushed[number].size() == HANG:
			out[i] = maxf(lerpf(_pushed[number][i], out[i], share), hard[i] - YIELD)
		var lies: float = smoothstep(0.78, 1.0, _share[i]) if past == 1.0 else smoothstep(past - 0.05, past + 0.20, _share[i])
		_set_row(side, i, spots[i] + Vector3(side * out[i], 0.0, 0.0), 1.1 * lies * (1.0 - _lift))
	_pushed[number] = out
	for i: int in range(1, HOOK + 1):
		_set_row(side, HANG - 1 + i, _loop_place(i, side), lerpf(1.1, PI * 0.5, float(i) / float(HOOK)))


## The same with a wing in the way: down in a bow to the withers in front of its root, at `past` of the way, and over them
## in a round bend.
func _over_withers(t: float, past: float, bit: Vector3, over: Vector3, leave: Vector3) -> Vector3:
	var u: float = (t - past + ROUND) / (2.0 * ROUND)
	if u <= 0.0 or u >= 1.0:
		return _with_corner(t, past, bit, over, leave)
	return _with_corner(past - ROUND, past, bit, over, leave).bezier_interpolate(over, over, _with_corner(past + ROUND, past, bit, over, leave), u)


func _with_corner(t: float, past: float, bit: Vector3, over: Vector3, leave: Vector3) -> Vector3:
	var up: float = _rise * smoothstep(0.5 * past, past, t) * smoothstep(1.0, lerpf(past, 1.0, 0.4), t)
	if t < past:
		var ahead: float = bit.distance_to(over)
		var spare: float = maxf(_length - ahead - over.distance_to(leave), SLACK * ahead)
		t /= past
		return bit.lerp(over, t) + Vector3(0.0, up - sqrt(0.375 * ahead * spare) * 4.0 * t * (1.0 - t), 0.0)
	t = (t - past) / (1.0 - past)
	var last: int = _ridge.size() - 1
	var at: int = mini(floori(t * last), last - 1)
	return over.lerp(leave, t) + Vector3(0.0, up + cubic_interpolate(_ridge[at], _ridge[at + 1], _ridge[maxi(at - 1, 0)], _ridge[mini(at + 2, last)], t * last - at), 0.0)


## Depth of the parabola from `bit` to `leave` that is as long as the strap. Where the neck stretches farther than that, the
## strap gives a little, so that it still hangs in a bow and not like a wire.
func _sag(bit: Vector3, leave: Vector3) -> float:
	var chord: float = maxf(bit.distance_to(leave), 0.001)
	var spare: float = lerpf(_length - chord, 0.0, _lift)
	var least: float = SLACK * chord
	if spare < 2.0 * least:
		spare = least + pow(maxf(0.0, spare), 2.0) / (4.0 * least)
	return sqrt(0.375 * chord * spare)


## Row `i` counted from the bit of that side. The broad side looks outward along the neck and up on the saddle.
func _set_row(side: float, i: int, p: Vector3, up: float) -> void:
	var row: int = i if side > 0.0 else _points.size() - 1 - i
	_points[row] = p
	_faces[row] = Vector3(side * cos(up), sin(up), 0.0)


## Where the rows lie: closer together at both ends, and before and behind the withers.
func _share_out(bit: Vector3, leave: Vector3) -> void:
	var past: float = bit.distance_to(_over) / (bit.distance_to(_over) + _over.distance_to(leave)) if _over.is_finite() else 1.0
	var ahead: int = HANG - 1 if past == 1.0 else roundi((HANG - 1) * lerpf(past, 0.5, 0.3))
	_share.clear()
	for i: int in range(HANG):
		var t: float = 2.0 * (float(i) / ahead if i <= ahead else float(i - ahead) / (HANG - 1 - ahead)) - 1.0
		t = 0.5 + 0.5 * (1.15 * t - 0.15 * pow(t, 5.0))
		_share.append(past * t if i <= ahead else lerpf(past, 1.0, t))


## The shortest way past all points that lie at least so far out; both ends are held at 0.
func _stretch(least: PackedFloat32Array) -> PackedFloat32Array:
	var last: int = least.size() - 1
	var held: PackedInt32Array = PackedInt32Array([0])
	for i: int in range(1, last + 1):
		if i < last and least[i] <= 0.0:
			continue
		while held.size() > 1:
			var a: int = held[-2]
			var b: int = held[-1]
			if least[b] > lerpf(least[a], least[i], (_share[b] - _share[a]) / (_share[i] - _share[a])):
				break
			held.remove_at(held.size() - 1)
		held.append(i)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(last + 1)
	for k: int in range(1, held.size()):
		var a: int = held[k - 1]
		var b: int = held[k]
		for i: int in range(a, b + 1):
			out[i] = lerpf(least[a], least[b], (_share[i] - _share[a]) / (_share[b] - _share[a]))
	for turn: int in range(3): # leather doesn't bend sharply
		var old: PackedFloat32Array = out.duplicate()
		for i: int in range(1, last):
			out[i] = maxf(least[i], 0.25 * old[i - 1] + 0.5 * old[i] + 0.25 * old[i + 1])
	return out


## About where a point beside neck or trunk would be on the resting mount.
func _back_to_rest(p: Vector3) -> Vector3:
	var place: Vector3 = Vector3.ZERO
	var total: float = 0.0
	for i: int in range(_bones.size()):
		var q: Vector3 = _to_rest[i] * p
		var d: float = q.distance_squared_to(Geometry3D.get_closest_point_to_segment(q, _joints[i], _joints[i + 1]))
		var w: float = 1.0 / (d * d + 1.0e-7)
		place += q * w
		total += w
	return place / total


func _loop_place(i: int, side: float) -> Vector3:
	var p: Vector3 = _on_leather(i, side)
	if _lift <= 0.0:
		return p
	return p.lerp(_hands[1 if side > 0.0 else 0] if i < HOOK else (_hands[0] + _hands[1]) * 0.5, _lift)


func _on_leather(i: int, side: float) -> Vector3:
	var p: Vector3 = _loop[i] * Vector3(side, 1.0, 1.0)
	var out: Vector3 = Vector3.ZERO
	for bone: int in _loop_grip[i]:
		out += _moves[bone] * p * float(_loop_grip[i][bone])
	return out
