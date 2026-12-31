extends RefCounted
## Gives legwear a foot.
##
## The legwear models end in a straight tube around the heel, without a foot. The tube sticks out of the sides of every
## fitted shoe, and in low shoes the instep is bare, or missing where the legwear hides the skin. Here the tube is cut off
## above the ankle. Where the foot can be seen, the stocking goes on from that edge as a copy of the body's own foot, moved
## outwards by a hair, so that it fits every pose and body shape. It wears the material and the main colour of the legwear.
## Body and garments share the same 99 bones in the same order, so both parts can live in one mesh.
## Trouser legs that are tucked into boots are cut at the same height, so that their hems do not show through the ankles.

## Height of the cut in the rest pose: above the straps and ribbons of the low shoes.
const CUT_Y: float = 0.165
## Distance of the stocking to the skin on the foot, thin enough for the straps of a shoe to lie on it.
const FOOT_GAP: float = 0.0012
## From this height up to the cut the stocking widens to meet the leg.
const FOOT_TOP_Y: float = 0.138
## Length that one UV unit covers on the foot. It is the width of one unit around the leg, so patterns keep their size.
const METRES_PER_UV: float = 0.25

static var _cache: Dictionary = {}


## `body` is the mesh of Princess_Body, or null to cut only, because closed boots hide the foot anyway.
static func fitted(legwear: ArrayMesh, body: ArrayMesh) -> ArrayMesh:
	var key: String = "%s|%s" % [legwear.resource_path if not legwear.resource_path.is_empty() else str(legwear.get_instance_id()), body != null]
	if not _cache.has(key):
		_cache[key] = _build(legwear, body)
	return _cache[key] as ArrayMesh


static func _build(legwear: ArrayMesh, body: ArrayMesh) -> ArrayMesh:
	var lowest: int = -1
	var low_y: float = CUT_Y
	for s: int in range(legwear.get_surface_count()):
		for p: Vector3 in legwear.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			if p.y < low_y:
				low_y = p.y
				lowest = s
	if lowest < 0:
		return legwear # a garter, or anything else that ends higher up the leg

	var out: ArrayMesh = ArrayMesh.new()
	out.blend_shape_mode = legwear.blend_shape_mode
	for b: int in range(legwear.get_blend_shape_count()):
		out.add_blend_shape(legwear.get_blend_shape_name(b))
	var leg: Array = []
	var hem: PackedInt32Array = PackedInt32Array()
	for s: int in range(legwear.get_surface_count()):
		var arrays: Array = legwear.surface_get_arrays(s)
		var shapes: Array[Array] = legwear.surface_get_blend_shape_arrays(s)
		var edge: PackedInt32Array = _cut(arrays, shapes, 1.0)
		if s == lowest:
			leg = arrays
			hem = edge
		if not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes)
			out.surface_set_material(out.get_surface_count() - 1, legwear.surface_get_material(s))
	if body != null and not hem.is_empty():
		_add_foot(out, leg, hem, body)
		out.surface_set_material(out.get_surface_count() - 1, legwear.surface_get_material(lowest))
	return out


## Cuts one surface at CUT_Y and keeps the part above it (`side` = 1) or below it (-1). Triangles and vertices on the other
## side go, and corners on the other side slide along the steepest edge to the cut. Returns the new edge as pairs of vertices.
static func _cut(arrays: Array, shapes: Array[Array], side: float) -> PackedInt32Array:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept: PackedInt32Array = PackedInt32Array()
	var edge: PackedInt32Array = PackedInt32Array()
	var partner: Dictionary = {} # corner on the other side -> the corner on this side that it slides towards
	for i: int in range(0, idx.size(), 3):
		var here: PackedInt32Array = PackedInt32Array()
		var there: PackedInt32Array = PackedInt32Array()
		for k: int in range(3):
			if (pos[idx[i + k]].y - CUT_Y) * side >= 0.0:
				here.append(idx[i + k])
			else:
				there.append(idx[i + k])
		if here.is_empty():
			continue
		kept.append_array(idx.slice(i, i + 3))
		if there.size() == 2:
			edge.append_array(there)
		for v: int in there:
			for h: int in here:
				if not partner.has(v) or _slant(pos[h] - pos[v]) < _slant(pos[int(partner[v])] - pos[v]):
					partner[v] = h

	var share: Dictionary = {}
	for v: int in partner:
		share[v] = (CUT_Y - pos[v].y) / (pos[int(partner[v])].y - pos[v].y)
	for set_i: int in range(shapes.size() + 1):
		var a: Array = arrays if set_i == 0 else shapes[set_i - 1]
		var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for v: int in partner:
			points[v] = points[v].lerp(points[int(partner[v])], float(share[v]))
		a[Mesh.ARRAY_VERTEX] = points
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for v: int in partner:
		uv[v] = uv[v].lerp(uv[int(partner[v])], float(share[v]))
		_mix_weights(arrays, v, arrays, v, int(partner[v]), float(share[v]))
	arrays[Mesh.ARRAY_TEX_UV] = uv

	var number: Dictionary = {} # old vertex -> new vertex
	var used: PackedInt32Array = PackedInt32Array()
	for i: int in range(kept.size()):
		if not number.has(kept[i]):
			number[kept[i]] = used.size()
			used.append(kept[i])
		kept[i] = int(number[kept[i]])
	for i: int in range(edge.size()):
		edge[i] = int(number[edge[i]])
	arrays[Mesh.ARRAY_INDEX] = kept
	for set_i: int in range(shapes.size() + 1):
		var a: Array = arrays if set_i == 0 else shapes[set_i - 1]
		var slim: Array = _picked(a, used)
		for k: int in range(Mesh.ARRAY_INDEX):
			a[k] = slim[k]
	return edge


## Gives vertex `v` of `arrays` the bone weights of the point that lies at `share` on the line from `a` to `b` in `from`.
static func _mix_weights(arrays: Array, v: int, from: Array, a: int, b: int, share: float) -> void:
	var from_bones: PackedInt32Array = from[Mesh.ARRAY_BONES]
	var from_weights: PackedFloat32Array = from[Mesh.ARRAY_WEIGHTS]
	var width: int = from_weights.size() / (from[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var mix: Dictionary = {}
	for k: int in range(width):
		mix[from_bones[a * width + k]] = float(mix.get(from_bones[a * width + k], 0.0)) + from_weights[a * width + k] * (1.0 - share)
		mix[from_bones[b * width + k]] = float(mix.get(from_bones[b * width + k], 0.0)) + from_weights[b * width + k] * share
	var strongest: Array = mix.keys()
	strongest.sort_custom(func(x: int, y: int) -> bool: return float(mix[x]) > float(mix[y]))
	strongest = strongest.slice(0, width)
	var total: float = 0.0
	for bone: int in strongest:
		total += float(mix[bone])
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	for k: int in range(width):
		bones[v * width + k] = int(strongest[k]) if k < strongest.size() else 0
		weights[v * width + k] = float(mix[strongest[k]]) / total if k < strongest.size() else 0.0
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights


static func _slant(line: Vector3) -> float:
	return Vector2(line.x, line.z).length() / maxf(absf(line.y), 0.00001)


## Adds the foot as one more surface. `leg` holds the arrays of the cut tube and `hem` its edge, where the foot begins.
static func _add_foot(out: ArrayMesh, leg: Array, hem: PackedInt32Array, body: ArrayMesh) -> void:
	var from: Array = body.surface_get_arrays(0)
	var body_pos: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
	var body_idx: PackedInt32Array = from[Mesh.ARRAY_INDEX]
	var number: Dictionary = {} # vertex of the body -> vertex of the stocking
	var used: PackedInt32Array = PackedInt32Array()
	var tris: PackedInt32Array = PackedInt32Array()
	for i: int in range(0, body_idx.size(), 3):
		if minf(body_pos[body_idx[i]].y, minf(body_pos[body_idx[i + 1]].y, body_pos[body_idx[i + 2]].y)) >= CUT_Y:
			continue
		for k: int in range(3):
			var v: int = body_idx[i + k]
			if not number.has(v):
				number[v] = used.size()
				used.append(v)
			tris.append(int(number[v]))
	var arrays: Array = _picked(from, used)
	arrays[Mesh.ARRAY_INDEX] = tris
	var shapes: Array[Array] = []
	var body_shapes: Array[Array] = body.surface_get_blend_shape_arrays(0)
	for b: int in range(out.get_blend_shape_count()):
		var at: int = -1
		for k: int in range(body.get_blend_shape_count()):
			if body.get_blend_shape_name(k) == out.get_blend_shape_name(b):
				at = k
		var shape: Array = _picked(body_shapes[at] if at >= 0 else from, used)
		shape.resize(Mesh.ARRAY_TANGENT + 1)
		shape.resize(Mesh.ARRAY_MAX)
		shapes.append(shape)
	var top: Dictionary = {}
	for v: int in _cut(arrays, shapes, -1.0):
		top[v] = 0.0

	# At the top the stocking begins on the edge of the leg. Lower down it follows the skin.
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var leg_pos: PackedVector3Array = leg[Mesh.ARRAY_VERTEX]
	var leg_nrm: PackedVector3Array = leg[Mesh.ARRAY_NORMAL]
	var lift: PackedVector3Array = PackedVector3Array()
	lift.resize(pos.size())
	# corners that share a place move in one direction, or the stocking opens along the seams of the body's mesh
	var shared: Dictionary = {}
	for v: int in range(pos.size()):
		var place: Vector3 = pos[v].snappedf(0.00001)
		shared[place] = (shared.get(place, Vector3.ZERO) as Vector3) + nrm[v]
	for v: int in range(pos.size()):
		var mean: Vector3 = (shared[pos[v].snappedf(0.00001)] as Vector3).normalized()
		if mean.dot(nrm[v]) > 0.2: # not so on the two sides of a toenail
			nrm[v] = mean
	for v: int in top:
		var best: Vector3 = Vector3.INF
		var at: int = 0
		for i: int in range(0, hem.size(), 2):
			var p: Vector3 = Geometry3D.get_closest_point_to_segment(pos[v], leg_pos[hem[i]], leg_pos[hem[i + 1]])
			if p.distance_squared_to(pos[v]) < best.distance_squared_to(pos[v]):
				best = p
				at = i
		var a: int = hem[at]
		var b: int = hem[at + 1]
		var share: float = leg_pos[a].distance_to(best) / maxf(leg_pos[a].distance_to(leg_pos[b]), 0.00001)
		nrm[v] = leg_nrm[a].lerp(leg_nrm[b], share).normalized()
		_mix_weights(arrays, v, leg, a, b, share) # so that the seam stays closed when the ankle bends
		lift[v] = best - pos[v]
		top[v] = lift[v].dot(nrm[v])
	for v: int in range(pos.size()):
		if top.has(v):
			continue
		var gap: float = FOOT_GAP
		if pos[v].y > FOOT_TOP_Y:
			var near: float = INF
			for t: int in top:
				if pos[t].distance_squared_to(pos[v]) < near:
					near = pos[t].distance_squared_to(pos[v])
					gap = float(top[t])
		lift[v] = nrm[v] * lerpf(FOOT_GAP, gap, smoothstep(FOOT_TOP_Y, CUT_Y, pos[v].y))
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var scale: float = _metres_per_uv(arrays) / METRES_PER_UV
	for v: int in range(uv.size()):
		uv[v] *= scale
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	# one colour: the palette entry that most of the leg's edge has
	var leg_uv2: PackedVector2Array = leg[Mesh.ARRAY_TEX_UV2]
	var votes: Dictionary = {}
	var main: Vector2 = leg_uv2[hem[0]]
	for v: int in hem:
		votes[leg_uv2[v]] = int(votes.get(leg_uv2[v], 0)) + 1
		if int(votes[leg_uv2[v]]) > int(votes[main]):
			main = leg_uv2[v]
	var uv2: PackedVector2Array = PackedVector2Array()
	uv2.resize(uv.size())
	uv2.fill(main)
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	for set_i: int in range(shapes.size() + 1):
		var target: Array = arrays if set_i == 0 else shapes[set_i - 1]
		var points: PackedVector3Array = target[Mesh.ARRAY_VERTEX]
		for v: int in range(points.size()):
			points[v] += lift[v]
		target[Mesh.ARRAY_VERTEX] = points
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes)


## The same vertex arrays with only the vertices in `used`.
static func _picked(arrays: Array, used: PackedInt32Array) -> Array:
	var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	for a: int in range(Mesh.ARRAY_INDEX):
		if arrays[a] == null:
			continue
		var src: Variant = arrays[a]
		var width: int = int(src.size()) / count
		var dst: Variant = src.slice(0, 0)
		dst.resize(used.size() * width)
		for k: int in range(width):
			for i: int in range(used.size()):
				dst[i * width + k] = src[used[i] * width + k]
		out[a] = dst
	return out


## Average length that one UV unit covers.
static func _metres_per_uv(arrays: Array) -> float:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var area: float = 0.0
	var uv_area: float = 0.0
	for i: int in range(0, idx.size(), 3):
		area += (pos[idx[i + 1]] - pos[idx[i]]).cross(pos[idx[i + 2]] - pos[idx[i]]).length()
		uv_area += absf((uv[idx[i + 1]] - uv[idx[i]]).cross(uv[idx[i + 2]] - uv[idx[i]]))
	return sqrt(area / maxf(uv_area, 0.0000001))
