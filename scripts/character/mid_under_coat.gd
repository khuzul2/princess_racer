extends RefCounted
## Cuts and tucks a mid top where a long open coat covers it.
##
## Long coats (`outer_01a`, `outer_04a`, `outer_07a`) leave only a front strip of the mid top in view; the sides, back,
## shoulders, hip pouches, cuirass hip guard, peplum frill and epaulettes lie behind the coat. Without cutting and tucking
## that covered part, bulky trim and back seams push through the coat across neutral, slender and fuller figures.
## Behind an opaque coat we keep a narrow tucked overlap strip behind the lapel edge (so no gap appears when looking
## sideways under the lapels) and clip the rest along a clean contour. Behind a sheer glass-organza coat we keep the whole
## mesh and tuck the covered region smoothly onto the body so it stays visible without poking through.

## Front opening half-width |x| (metres) at rest heights y for each long coat, matching `tailored_coats.py`.
const OPENINGS: Dictionary[String, Array] = {
	"outer_01a": [
		Vector2(0.800, 0.072), Vector2(0.850, 0.063), Vector2(0.900, 0.054), Vector2(0.962, 0.060),
		Vector2(1.080, 0.066), Vector2(1.200, 0.072), Vector2(1.270, 0.061), Vector2(1.318, 0.050), Vector2(1.350, 0.060),
	],
	"outer_04a": [
		Vector2(0.800, 0.066), Vector2(0.850, 0.057), Vector2(0.900, 0.049), Vector2(0.962, 0.056),
		Vector2(1.080, 0.063), Vector2(1.200, 0.070), Vector2(1.270, 0.060), Vector2(1.318, 0.050), Vector2(1.350, 0.060),
	],
	"outer_07a": [
		Vector2(0.800, 0.072), Vector2(0.850, 0.062), Vector2(0.900, 0.048), Vector2(0.962, 0.056),
		Vector2(1.080, 0.066), Vector2(1.200, 0.068), Vector2(1.270, 0.052), Vector2(1.318, 0.042), Vector2(1.350, 0.054),
	],
}

## Width of the tucked overlap strip kept behind an opaque coat's front edge (narrower at the shoulder so epaulettes go).
const CUT_MARGIN_BODY: float = 0.028
const CUT_MARGIN_SHOULDER: float = 0.010
## Target clearance outside Princess_Body for tucked vertices (above tucked INNER_TOP at 2.5 mm, well inside 13.5+ mm coats).
const TUCK_OFF: float = 0.0042
## Width of the smooth tuck ramp behind the coat opening edge.
const TUCK_RAMP: float = 0.010
## Spatial hash cell size (metres) for fast nearest-triangle lookup on the body torso.
const BODY_CELL: float = 0.030

static var _meshes: Dictionary = {}
static var _bodies: Dictionary = {}


## New vertices on kept or split edges, mirroring `LegwearFoot.Corners`.
class Corners extends RefCounted:
	var a: PackedInt32Array = PackedInt32Array()
	var b: PackedInt32Array = PackedInt32Array()
	var share: PackedFloat32Array = PackedFloat32Array()
	var _number: Dictionary = {}

	func add(from: int, to: int, at: float) -> int:
		var key: Vector2i = Vector2i(from, to)
		if not _number.has(key):
			_number[key] = a.size()
			a.append(from)
			b.append(to)
			share.append(at)
		return int(_number[key])


## Cached torso triangles of Princess_Body and their blend-shape vertex arrays.
class BodyTorso extends RefCounted:
	var pos: PackedVector3Array = PackedVector3Array()
	var tris: PackedInt32Array = PackedInt32Array()
	var grid: Dictionary = {} # Vector3i -> PackedInt32Array (triangle indices)
	var shapes: Dictionary = {} # String -> PackedVector3Array


## Whether `outer_id` is one of the long open coats that covers the sides, back and waist of a mid top.
static func is_long_coat(outer_id: StringName) -> bool:
	return OPENINGS.has(String(outer_id).left(9))


## Returns a cached copy of `mid` clipped and/or tucked for `coat_id` against `body`.
static func under_coat(mid: ArrayMesh, coat_id: StringName, body: ArrayMesh, glass: bool = false) -> ArrayMesh:
	var prefix: String = String(coat_id).left(9)
	if not OPENINGS.has(prefix) or body == null:
		return mid
	var key: String = "%s|%s|%s|%s" % [_name_of(mid), prefix, _name_of(body), glass]
	if not _meshes.has(key):
		_meshes[key] = _build(mid, prefix, _body_of(body), glass)
	return _meshes[key] as ArrayMesh


static func _name_of(mesh: ArrayMesh) -> String:
	return mesh.resource_path if not mesh.resource_path.is_empty() else str(mesh.get_instance_id())


## Torso centre z (Godot axes: -z front, +z back) in the rest pose.
static func _center_z(y: float) -> float:
	if y <= 0.90:
		return lerpf(0.002, 0.004, clampf((y - 0.80) / 0.10, 0.0, 1.0))
	if y <= 1.00:
		return lerpf(0.004, -0.026, (y - 0.90) / 0.10)
	if y <= 1.10:
		return lerpf(-0.026, -0.040, (y - 1.00) / 0.10)
	if y <= 1.22:
		return lerpf(-0.040, -0.026, (y - 1.10) / 0.12)
	if y <= 1.32:
		return lerpf(-0.026, 0.006, (y - 1.22) / 0.10)
	return lerpf(0.006, 0.012, clampf((y - 1.32) / 0.04, 0.0, 1.0))


static func _opening_x(prefix: String, y: float) -> float:
	var pts: Array = OPENINGS[prefix] as Array
	var first: Vector2 = pts[0] as Vector2
	if y <= first.x:
		return first.y
	for i: int in range(pts.size() - 1):
		var a: Vector2 = pts[i] as Vector2
		var b: Vector2 = pts[i + 1] as Vector2
		if y <= b.x:
			return lerpf(a.y, b.y, (y - a.x) / maxf(b.x - a.x, 1e-6))
	return (pts[pts.size() - 1] as Vector2).y


## Signed distance (metres) a rest-pose point lies behind the coat's front opening (> 0 covered, <= 0 open front).
static func _under_distance(p: Vector3, prefix: String) -> float:
	var dx: float = absf(p.x)
	var fwd: float = -(p.z - _center_z(p.y))
	var back_add: float = maxf(0.0, -fwd) * 2.5
	var reach: float = dx if back_add == 0.0 else sqrt(dx * dx + back_add * back_add)
	return reach - _opening_x(prefix, p.y)


static func _cut_margin(y: float) -> float:
	return lerpf(CUT_MARGIN_BODY, CUT_MARGIN_SHOULDER, smoothstep(1.270, 1.315, y))


static func _build(mid: ArrayMesh, prefix: String, torso: BodyTorso, glass: bool) -> ArrayMesh:
	var shape_names: PackedStringArray = PackedStringArray()
	for b: int in range(mid.get_blend_shape_count()):
		shape_names.append(mid.get_blend_shape_name(b))

	var out: ArrayMesh = ArrayMesh.new()
	out.blend_shape_mode = mid.blend_shape_mode
	for shape_name: String in shape_names:
		out.add_blend_shape(shape_name)

	var kept_flags: int = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	for shift: int in [Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT]:
		kept_flags |= Mesh.ARRAY_FORMAT_CUSTOM_MASK << shift

	for s: int in range(mid.get_surface_count()):
		var arrays: Array = mid.surface_get_arrays(s)
		var shapes: Array = mid.surface_get_blend_shape_arrays(s)
		if not glass:
			_clip_surface(arrays, shapes, prefix)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		if idx.is_empty():
			continue
		_tuck_surface(arrays, shapes, shape_names, prefix, torso)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, {}, int(mid.surface_get_format(s)) & kept_flags)
		out.surface_set_material(out.get_surface_count() - 1, mid.surface_get_material(s))
		out.surface_set_name(out.get_surface_count() - 1, mid.surface_get_name(s))
	return out


## Clips one surface along `_under_distance(p) == _cut_margin(p.y)`, splitting triangles across the contour.
static func _clip_surface(arrays: Array, shapes: Array, prefix: String) -> void:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var signed: PackedFloat32Array = PackedFloat32Array()
	signed.resize(pos.size())
	var any_cut: bool = false
	for v: int in range(pos.size()):
		var d: float = _under_distance(pos[v], prefix) - _cut_margin(pos[v].y)
		signed[v] = d
		if d > 0.0:
			any_cut = true
	if not any_cut:
		return

	var corners: Corners = Corners.new()
	var kept: PackedInt32Array = PackedInt32Array()
	for i: int in range(0, idx.size(), 3):
		var part: PackedInt32Array = PackedInt32Array()
		for k: int in range(3):
			var v: int = idx[i + k]
			var w: int = idx[i + (k + 1) % 3]
			var here: bool = signed[v] <= 0.0
			if here:
				part.append(corners.add(v, v, 0.0))
			if here == (signed[w] <= 0.0):
				continue
			if here:
				var at: float = signed[v] / (signed[v] - signed[w])
				part.append(corners.add(v, w, clampf(at, 0.0, 1.0)))
			else:
				var at2: float = signed[w] / (signed[w] - signed[v])
				part.append(corners.add(w, v, clampf(at2, 0.0, 1.0)))
		for k: int in range(1, part.size() - 1):
			kept.append(part[0])
			kept.append(part[k])
			kept.append(part[k + 1])

	if kept.is_empty():
		arrays[Mesh.ARRAY_INDEX] = kept
		return

	for target: Array in [arrays] + shapes:
		var fresh: Array = _interpolate_arrays(target, corners)
		for k: int in range(Mesh.ARRAY_INDEX):
			target[k] = fresh[k]
	arrays[Mesh.ARRAY_INDEX] = kept


## Pulls covered vertices smoothly onto `body + TUCK_OFF` and replaces inflated mid-top morphs with body morph deltas.
static func _tuck_surface(arrays: Array, shapes: Array, shape_names: PackedStringArray, prefix: String, torso: BodyTorso) -> void:
	var pos: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var n_verts: int = pos.size()
	var old_pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var blend_w: PackedFloat32Array = PackedFloat32Array()
	blend_w.resize(n_verts)
	var tri_idx: PackedInt32Array = PackedInt32Array()
	tri_idx.resize(n_verts)
	tri_idx.fill(-1)
	var bary: PackedVector3Array = PackedVector3Array()
	bary.resize(n_verts)

	var any_tuck: bool = false
	for vi: int in range(n_verts):
		var p: Vector3 = old_pos[vi]
		var s: float = _under_distance(p, prefix)
		if s <= -0.012:
			continue
		var hit: Dictionary = _nearest_body_point(torso, p)
		var ti: int = int(hit["tri"])
		if ti < 0:
			continue
		var q: Vector3 = hit["point"] as Vector3
		var off_vec: Vector3 = p - q
		var d: float = off_vec.length()
		var lead: float = clampf((d - 0.014) * 0.8, 0.0, 0.012)
		var w: float = smoothstep(-lead, TUCK_RAMP, s)
		if w <= 0.0:
			continue
		any_tuck = true
		blend_w[vi] = w
		tri_idx[vi] = ti
		bary[vi] = hit["bary"] as Vector3
		if d > TUCK_OFF:
			var p_flat: Vector3 = q + off_vec * (TUCK_OFF / d)
			pos[vi] = p.lerp(p_flat, w)

	if not any_tuck:
		return
	arrays[Mesh.ARRAY_VERTEX] = pos

	var b_pos: PackedVector3Array = torso.pos
	var b_tris: PackedInt32Array = torso.tris
	for b: int in range(shapes.size()):
		var sname: String = shape_names[b]
		var s_verts: PackedVector3Array = (shapes[b][Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		var has_body_shape: bool = torso.shapes.has(sname)
		var b_sh: PackedVector3Array = torso.shapes[sname] as PackedVector3Array if has_body_shape else PackedVector3Array()
		for vi: int in range(n_verts):
			var w: float = blend_w[vi]
			if w <= 0.0:
				continue
			var mid_delta: Vector3 = s_verts[vi] - old_pos[vi]
			var new_delta: Vector3
			if has_body_shape:
				var ti: int = tri_idx[vi]
				var bc: Vector3 = bary[vi]
				var i0: int = b_tris[ti]
				var i1: int = b_tris[ti + 1]
				var i2: int = b_tris[ti + 2]
				var body_delta: Vector3 = (b_sh[i0] - b_pos[i0]) * bc.x + (b_sh[i1] - b_pos[i1]) * bc.y + (b_sh[i2] - b_pos[i2]) * bc.z
				new_delta = mid_delta.lerp(body_delta, w)
			else:
				new_delta = mid_delta * (1.0 - w)
			s_verts[vi] = pos[vi] + new_delta
		shapes[b][Mesh.ARRAY_VERTEX] = s_verts


## Builds and caches the spatial hash of torso triangles for `Princess_Body`.
static func _body_of(body: ArrayMesh) -> BodyTorso:
	var key: String = _name_of(body)
	if _bodies.has(key):
		return _bodies[key] as BodyTorso
	var torso: BodyTorso = BodyTorso.new()
	var arrays: Array = body.surface_get_arrays(0)
	var b_shapes: Array = body.surface_get_blend_shape_arrays(0)
	torso.pos = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	for b: int in range(body.get_blend_shape_count()):
		torso.shapes[body.get_blend_shape_name(b)] = b_shapes[b][Mesh.ARRAY_VERTEX] as PackedVector3Array

	var pos: PackedVector3Array = torso.pos
	for i: int in range(0, idx.size(), 3):
		var a: Vector3 = pos[idx[i]]
		var b_v: Vector3 = pos[idx[i + 1]]
		var c: Vector3 = pos[idx[i + 2]]
		var lo: Vector3 = a.min(b_v).min(c)
		var hi: Vector3 = a.max(b_v).max(c)
		if hi.y < 0.72 or lo.y > 1.42 or lo.x > 0.24 or hi.x < -0.24:
			continue
		var ti: int = torso.tris.size()
		torso.tris.append(idx[i])
		torso.tris.append(idx[i + 1])
		torso.tris.append(idx[i + 2])
		var c0: Vector3i = Vector3i(floori(lo.x / BODY_CELL), floori(lo.y / BODY_CELL), floori(lo.z / BODY_CELL))
		var c1: Vector3i = Vector3i(floori(hi.x / BODY_CELL), floori(hi.y / BODY_CELL), floori(hi.z / BODY_CELL))
		for gx: int in range(c0.x, c1.x + 1):
			for gy: int in range(c0.y, c1.y + 1):
				for gz: int in range(c0.z, c1.z + 1):
					var ck: Vector3i = Vector3i(gx, gy, gz)
					if not torso.grid.has(ck):
						torso.grid[ck] = []
					(torso.grid[ck] as Array).append(ti)
	_bodies[key] = torso
	return torso


static func _nearest_body_point(torso: BodyTorso, p: Vector3) -> Dictionary:
	var best_sq: float = INF
	var best_ti: int = -1
	var best_pt: Vector3 = Vector3.ZERO
	var best_bc: Vector3 = Vector3(1.0, 0.0, 0.0)
	var pos: PackedVector3Array = torso.pos
	var tris: PackedInt32Array = torso.tris
	var cx: int = floori(p.x / BODY_CELL)
	var cy: int = floori(p.y / BODY_CELL)
	var cz: int = floori(p.z / BODY_CELL)

	for radius: int in [1, 2]:
		for dx: int in range(-radius, radius + 1):
			for dy: int in range(-radius, radius + 1):
				for dz: int in range(-radius, radius + 1):
					if radius == 2 and maxi(maxi(absi(dx), absi(dy)), absi(dz)) < 2:
						continue
					var ck: Vector3i = Vector3i(cx + dx, cy + dy, cz + dz)
					if not torso.grid.has(ck):
						continue
					var bucket: Array = torso.grid[ck] as Array
					for ti_v: Variant in bucket:
						var ti: int = int(ti_v)
						var a: Vector3 = pos[tris[ti]]
						var b: Vector3 = pos[tris[ti + 1]]
						var c: Vector3 = pos[tris[ti + 2]]
						var res: Dictionary = _closest_on_triangle(p, a, b, c)
						var pt: Vector3 = res["point"] as Vector3
						var sq: float = p.distance_squared_to(pt)
						if sq < best_sq:
							best_sq = sq
							best_ti = ti
							best_pt = pt
							best_bc = res["bary"] as Vector3
		if best_ti >= 0 and best_sq <= (BODY_CELL * BODY_CELL):
			break
	return {"tri": best_ti, "point": best_pt, "bary": best_bc}


static func _closest_on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Dictionary:
	var ab: Vector3 = b - a
	var ac: Vector3 = c - a
	var ap: Vector3 = p - a
	var d1: float = ab.dot(ap)
	var d2: float = ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return {"point": a, "bary": Vector3(1.0, 0.0, 0.0)}

	var bp: Vector3 = p - b
	var d3: float = ab.dot(bp)
	var d4: float = ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return {"point": b, "bary": Vector3(0.0, 1.0, 0.0)}

	var vc: float = d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var v: float = d1 / maxf(d1 - d3, 1e-12)
		return {"point": a + ab * v, "bary": Vector3(1.0 - v, v, 0.0)}

	var cp: Vector3 = p - c
	var d5: float = ab.dot(cp)
	var d6: float = ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return {"point": c, "bary": Vector3(0.0, 0.0, 1.0)}

	var vb: float = d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var w: float = d2 / maxf(d2 - d6, 1e-12)
		return {"point": a + ac * w, "bary": Vector3(1.0 - w, 0.0, w)}

	var va: float = d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var w2: float = (d4 - d3) / maxf((d4 - d3) + (d5 - d6), 1e-12)
		return {"point": b + (c - b) * w2, "bary": Vector3(0.0, 1.0 - w2, w2)}

	var denom: float = 1.0 / maxf(va + vb + vc, 1e-12)
	var v_b: float = vb * denom
	var w_b: float = vc * denom
	return {"point": a + ab * v_b + ac * w_b, "bary": Vector3(1.0 - v_b - w_b, v_b, w_b)}


## Interpolates all vertex arrays (including bone weights and custom attributes) for `corners`.
static func _interpolate_arrays(from: Array, corners: Corners) -> Array:
	var a: PackedInt32Array = corners.a
	var b: PackedInt32Array = corners.b
	var share: PackedFloat32Array = corners.share
	var old: int = (from[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	for kind: int in range(Mesh.ARRAY_INDEX):
		if from[kind] == null or kind == Mesh.ARRAY_BONES:
			continue
		if from[kind] is PackedVector3Array:
			var src: PackedVector3Array = from[kind] as PackedVector3Array
			var dst: PackedVector3Array = PackedVector3Array()
			dst.resize(a.size())
			for i: int in range(a.size()):
				dst[i] = src[a[i]] if share[i] == 0.0 else src[a[i]].lerp(src[b[i]], share[i])
				if kind == Mesh.ARRAY_NORMAL:
					dst[i] = dst[i].normalized()
			out[kind] = dst
		elif from[kind] is PackedVector2Array:
			var src2: PackedVector2Array = from[kind] as PackedVector2Array
			var dst2: PackedVector2Array = PackedVector2Array()
			dst2.resize(a.size())
			for i: int in range(a.size()):
				dst2[i] = src2[a[i]].lerp(src2[b[i]], share[i])
			out[kind] = dst2
		elif from[kind] is PackedColorArray:
			var srcc: PackedColorArray = from[kind] as PackedColorArray
			var dstc: PackedColorArray = PackedColorArray()
			dstc.resize(a.size())
			for i: int in range(a.size()):
				dstc[i] = srcc[a[i]].lerp(srcc[b[i]], share[i])
			out[kind] = dstc
		elif kind == Mesh.ARRAY_WEIGHTS:
			var from_weights: PackedFloat32Array = from[kind] as PackedFloat32Array
			var from_bones: PackedInt32Array = from[Mesh.ARRAY_BONES] as PackedInt32Array
			var width: int = from_weights.size() / old
			var bones: PackedInt32Array = PackedInt32Array()
			var weights: PackedFloat32Array = PackedFloat32Array()
			for i: int in range(a.size()):
				_mix_bones(from_bones, from_weights, width, a[i], b[i], share[i], bones, weights)
			out[Mesh.ARRAY_BONES] = bones
			out[kind] = weights
		else:
			var width2: int = int(from[kind].size()) / old
			var dst_any: Variant = from[kind].slice(0, 0)
			dst_any.resize(a.size() * width2)
			for i: int in range(a.size()):
				for k: int in range(width2):
					dst_any[i * width2 + k] = from[kind][a[i] * width2 + k]
			out[kind] = dst_any
	return out


static func _mix_bones(from_bones: PackedInt32Array, from_weights: PackedFloat32Array, width: int, va: int, vb: int, t: float, bones: PackedInt32Array, weights: PackedFloat32Array) -> void:
	if t == 0.0:
		for k: int in range(width):
			bones.append(from_bones[va * width + k])
			weights.append(from_weights[va * width + k])
		return
	var mix: Dictionary = {}
	for pair: Array in [[va, 1.0 - t], [vb, t]]:
		var vi: int = int(pair[0])
		var part: float = float(pair[1])
		for k: int in range(width):
			var w: float = from_weights[vi * width + k] * part
			if w > 0.0:
				var bone: int = from_bones[vi * width + k]
				mix[bone] = float(mix.get(bone, 0.0)) + w
	var strongest: Array = mix.keys()
	if strongest.size() > 1:
		strongest.sort_custom(func(x: int, y: int) -> bool: return float(mix[x]) > float(mix[y]))
	var total: float = 0.0
	for bone: int in strongest.slice(0, width):
		total += float(mix[bone])
	for k: int in range(width):
		bones.append(int(strongest[k]) if k < strongest.size() else 0)
		weights.append(float(mix[strongest[k]]) / total if (k < strongest.size() and total > 0.0) else 0.0)
