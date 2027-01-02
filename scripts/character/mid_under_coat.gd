extends RefCounted
## Cuts and tucks a mid top where a long open coat covers it.
##
## Long coats (`outer_01a`, `outer_04a`, `outer_07a`) leave only a front strip of the mid top in view; the sides, back,
## shoulders, hip pouches, cuirass hip guard, peplum frill and epaulettes lie behind the coat. Without cutting and tucking
## that covered part, bulky trim and back seams push through the coat across neutral, slender and fuller figures.
## Behind an opaque coat we keep a narrow tucked overlap strip behind the lapel edge (so no gap appears when looking
## sideways under the lapels) and clip the rest along a clean contour. Behind a sheer glass-organza coat we keep the whole
## mesh and tuck the covered region smoothly onto the body so it stays visible without poking through.

const GarmentBodyFit = preload("res://scripts/character/garment_body_fit.gd")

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
const BODY_CELL: float = 0.020
const MAX_SEARCH_RADIUS: int = 4

static var _meshes: Dictionary = {}
static var _bodies: Dictionary = {}


## New vertices on kept or split edges, mirroring `LegwearFoot.Corners`.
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


## Cached torso triangles of Princess_Body and their blend-shape vertex arrays.
class BodyTorso extends RefCounted:
	var pos: PackedVector3Array = PackedVector3Array()
	var tris: PackedInt32Array = PackedInt32Array()
	var tri_a: PackedVector3Array = PackedVector3Array()
	var tri_ab: PackedVector3Array = PackedVector3Array()
	var tri_ac: PackedVector3Array = PackedVector3Array()
	var tri_center: PackedVector3Array = PackedVector3Array()
	var tri_rad: PackedFloat32Array = PackedFloat32Array()
	var gx0: int = 0
	var gy0: int = 0
	var gz0: int = 0
	var nx: int = 0
	var ny: int = 0
	var nz: int = 0
	var cell_start: PackedInt32Array = PackedInt32Array()
	var cell_tris: PackedInt32Array = PackedInt32Array()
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

	var out_arr: Array = []
	var out_bs: Array = []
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
		out_arr.append(arrays)
		out_bs.append(shapes)
	GarmentBodyFit.cache_mesh_surfaces(out, out_arr, out_bs)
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
	corners.init_kept(pos.size())
	var kept: PackedInt32Array = PackedInt32Array()
	for i: int in range(0, idx.size(), 3):
		var part: PackedInt32Array = PackedInt32Array()
		for k: int in range(3):
			var v: int = idx[i + k]
			var w: int = idx[i + (k + 1) % 3]
			var here: bool = signed[v] <= 0.0
			if here:
				part.append(corners.add_kept(v))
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

	var orig_arrays: Array = arrays.duplicate()
	var base_fresh: Array = _interpolate_arrays(orig_arrays, corners)
	for k: int in range(Mesh.ARRAY_INDEX):
		arrays[k] = base_fresh[k]
	var n_shapes: int = shapes.size()
	if n_shapes > 1 and OS.get_processor_count() > 1:
		var fresh_shapes: Array = []
		fresh_shapes.resize(n_shapes)
		var tid: int = WorkerThreadPool.add_group_task(func(bi: int) -> void:
			fresh_shapes[bi] = _interpolate_arrays(shapes[bi] as Array, corners, orig_arrays, base_fresh)
		, n_shapes, -1, true)
		WorkerThreadPool.wait_for_group_task_completion(tid)
		for bi: int in range(n_shapes):
			var target: Array = shapes[bi] as Array
			var fresh: Array = fresh_shapes[bi] as Array
			for k: int in range(Mesh.ARRAY_INDEX):
				target[k] = fresh[k]
	else:
		for target: Array in shapes:
			var fresh: Array = _interpolate_arrays(target, corners, orig_arrays, base_fresh)
			for k: int in range(Mesh.ARRAY_INDEX):
				target[k] = fresh[k]
	arrays[Mesh.ARRAY_INDEX] = kept


## Pulls covered vertices smoothly onto `body + TUCK_OFF` and replaces inflated mid-top morphs with body morph deltas.
static func _tuck_surface(arrays: Array, shapes: Array, shape_names: PackedStringArray, prefix: String, torso: BodyTorso) -> void:
	var old_pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var pos: PackedVector3Array = old_pos.duplicate()
	var n_verts: int = pos.size()

	var cand_vi: PackedInt32Array = PackedInt32Array()
	var cand_s: PackedFloat32Array = PackedFloat32Array()
	var cand_qi: PackedInt32Array = PackedInt32Array()
	var q_cache: Dictionary = {}
	var q_pos: PackedVector3Array = PackedVector3Array()

	for vi: int in range(n_verts):
		var p: Vector3 = old_pos[vi]
		var s: float = _under_distance(p, prefix)
		if s <= -0.012:
			continue
		var qi: int = int(q_cache.get(p, -1))
		if qi < 0:
			qi = q_pos.size()
			q_cache[p] = qi
			q_pos.append(p)
		cand_vi.append(vi)
		cand_s.append(s)
		cand_qi.append(qi)

	var n_q: int = q_pos.size()
	if n_q == 0:
		return

	var c_ti: PackedInt32Array = PackedInt32Array()
	var c_pt: PackedVector3Array = PackedVector3Array()
	var c_bc: PackedVector3Array = PackedVector3Array()
	var n_chunks: int = clampi(OS.get_processor_count(), 1, 16) if n_q >= 64 else 1
	if n_chunks <= 1:
		var part: Array = _nearest_chunk(torso, q_pos, 0, n_q)
		c_ti = part[0]; c_pt = part[1]; c_bc = part[2]
	else:
		var parts: Array = []
		parts.resize(n_chunks)
		var tid: int = WorkerThreadPool.add_group_task(func(ci: int) -> void:
			var s_i: int = (n_q * ci) / n_chunks
			var e_i: int = (n_q * (ci + 1)) / n_chunks
			parts[ci] = _nearest_chunk(torso, q_pos, s_i, e_i)
		, n_chunks, -1, true)
		WorkerThreadPool.wait_for_group_task_completion(tid)
		for ci: int in range(n_chunks):
			var part: Array = parts[ci] as Array
			c_ti.append_array(part[0] as PackedInt32Array)
			c_pt.append_array(part[1] as PackedVector3Array)
			c_bc.append_array(part[2] as PackedVector3Array)

	var tuck_vi: PackedInt32Array = PackedInt32Array()
	var tuck_w: PackedFloat32Array = PackedFloat32Array()
	var tuck_i0: PackedInt32Array = PackedInt32Array()
	var tuck_i1: PackedInt32Array = PackedInt32Array()
	var tuck_i2: PackedInt32Array = PackedInt32Array()
	var tuck_bc: PackedVector3Array = PackedVector3Array()
	var b_tris: PackedInt32Array = torso.tris

	for ci: int in range(cand_vi.size()):
		var qi: int = cand_qi[ci]
		var ti: int = c_ti[qi]
		if ti < 0:
			continue
		var vi: int = cand_vi[ci]
		var p: Vector3 = old_pos[vi]
		var q: Vector3 = c_pt[qi]
		var off_vec: Vector3 = p - q
		var d: float = off_vec.length()
		var lead: float = clampf((d - 0.014) * 0.8, 0.0, 0.012)
		var w: float = smoothstep(-lead, TUCK_RAMP, cand_s[ci])
		if w <= 0.0:
			continue
		var ti3: int = ti * 3
		tuck_vi.append(vi)
		tuck_w.append(w)
		tuck_i0.append(b_tris[ti3])
		tuck_i1.append(b_tris[ti3 + 1])
		tuck_i2.append(b_tris[ti3 + 2])
		tuck_bc.append(c_bc[qi])
		if d > TUCK_OFF:
			var p_flat: Vector3 = q + off_vec * (TUCK_OFF / d)
			pos[vi] = p.lerp(p_flat, w)

	var n_tuck: int = tuck_vi.size()
	if n_tuck == 0:
		return
	arrays[Mesh.ARRAY_VERTEX] = pos

	var b_pos: PackedVector3Array = torso.pos
	for b: int in range(shapes.size()):
		var sname: String = shape_names[b]
		var s_verts: PackedVector3Array = (shapes[b][Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		var has_body_shape: bool = torso.shapes.has(sname)
		if has_body_shape:
			var b_sh: PackedVector3Array = torso.shapes[sname] as PackedVector3Array
			for k: int in range(n_tuck):
				var vi: int = tuck_vi[k]
				var w: float = tuck_w[k]
				var mid_delta: Vector3 = s_verts[vi] - old_pos[vi]
				var bc: Vector3 = tuck_bc[k]
				var i0: int = tuck_i0[k]
				var i1: int = tuck_i1[k]
				var i2: int = tuck_i2[k]
				var body_delta: Vector3 = (b_sh[i0] - b_pos[i0]) * bc.x + (b_sh[i1] - b_pos[i1]) * bc.y + (b_sh[i2] - b_pos[i2]) * bc.z
				s_verts[vi] = pos[vi] + mid_delta.lerp(body_delta, w)
		else:
			for k: int in range(n_tuck):
				var vi: int = tuck_vi[k]
				var mid_delta: Vector3 = s_verts[vi] - old_pos[vi]
				s_verts[vi] = pos[vi] + mid_delta * (1.0 - tuck_w[k])
		shapes[b][Mesh.ARRAY_VERTEX] = s_verts


## Builds and caches the spatial hash of torso triangles for `Princess_Body`.
static func _body_of(body: ArrayMesh) -> BodyTorso:
	var key: String = _name_of(body)
	if _bodies.has(key):
		return _bodies[key] as BodyTorso
	var torso: BodyTorso = BodyTorso.new()
	var b_surfs: Array = GarmentBodyFit.get_body_surfaces(body)
	var arrays: Array = (b_surfs[0] as Array)[0] as Array
	var b_shapes: Array = (b_surfs[1] as Array)[0] as Array
	torso.pos = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	for b: int in range(body.get_blend_shape_count()):
		torso.shapes[body.get_blend_shape_name(b)] = b_shapes[b][Mesh.ARRAY_VERTEX] as PackedVector3Array

	var pos: PackedVector3Array = torso.pos
	var inv_cell: float = 1.0 / BODY_CELL
	var tri_c0x: PackedInt32Array = PackedInt32Array()
	var tri_c0y: PackedInt32Array = PackedInt32Array()
	var tri_c0z: PackedInt32Array = PackedInt32Array()
	var tri_c1x: PackedInt32Array = PackedInt32Array()
	var tri_c1y: PackedInt32Array = PackedInt32Array()
	var tri_c1z: PackedInt32Array = PackedInt32Array()
	var min_gx: int = 1000000
	var min_gy: int = 1000000
	var min_gz: int = 1000000
	var max_gx: int = -1000000
	var max_gy: int = -1000000
	var max_gz: int = -1000000

	for i: int in range(0, idx.size(), 3):
		var i0: int = idx[i]
		var i1: int = idx[i + 1]
		var i2: int = idx[i + 2]
		var a: Vector3 = pos[i0]
		var b_v: Vector3 = pos[i1]
		var c: Vector3 = pos[i2]
		var lo: Vector3 = a.min(b_v).min(c)
		var hi: Vector3 = a.max(b_v).max(c)
		if hi.y < 0.72 or lo.y > 1.42 or lo.x > 0.24 or hi.x < -0.24:
			continue
		torso.tris.append(i0)
		torso.tris.append(i1)
		torso.tris.append(i2)
		torso.tri_a.append(a)
		torso.tri_ab.append(b_v - a)
		torso.tri_ac.append(c - a)
		var center: Vector3 = (a + b_v + c) * (1.0 / 3.0)
		torso.tri_center.append(center)
		torso.tri_rad.append(sqrt(maxf(center.distance_squared_to(a), maxf(center.distance_squared_to(b_v), center.distance_squared_to(c)))) + 1e-6)
		var c0x: int = floori(lo.x * inv_cell)
		var c0y: int = floori(lo.y * inv_cell)
		var c0z: int = floori(lo.z * inv_cell)
		var c1x: int = floori(hi.x * inv_cell)
		var c1y: int = floori(hi.y * inv_cell)
		var c1z: int = floori(hi.z * inv_cell)
		tri_c0x.append(c0x); tri_c0y.append(c0y); tri_c0z.append(c0z)
		tri_c1x.append(c1x); tri_c1y.append(c1y); tri_c1z.append(c1z)
		if c0x < min_gx: min_gx = c0x
		if c0y < min_gy: min_gy = c0y
		if c0z < min_gz: min_gz = c0z
		if c1x > max_gx: max_gx = c1x
		if c1y > max_gy: max_gy = c1y
		if c1z > max_gz: max_gz = c1z

	var n_tris: int = torso.tri_a.size()
	if n_tris > 0:
		var nx: int = max_gx - min_gx + 1
		var ny: int = max_gy - min_gy + 1
		var nz: int = max_gz - min_gz + 1
		torso.gx0 = min_gx; torso.gy0 = min_gy; torso.gz0 = min_gz
		torso.nx = nx; torso.ny = ny; torso.nz = nz
		var n_cells: int = nx * ny * nz
		var counts: PackedInt32Array = PackedInt32Array()
		counts.resize(n_cells)
		for t: int in range(n_tris):
			for gx: int in range(tri_c0x[t] - min_gx, tri_c1x[t] - min_gx + 1):
				var bx: int = gx * ny
				for gy: int in range(tri_c0y[t] - min_gy, tri_c1y[t] - min_gy + 1):
					var bxy: int = (bx + gy) * nz
					for gz: int in range(tri_c0z[t] - min_gz, tri_c1z[t] - min_gz + 1):
						counts[bxy + gz] += 1
		var cell_start: PackedInt32Array = PackedInt32Array()
		cell_start.resize(n_cells + 1)
		var total: int = 0
		for ci: int in range(n_cells):
			cell_start[ci] = total
			total += counts[ci]
		cell_start[n_cells] = total
		var cursor: PackedInt32Array = cell_start.duplicate()
		var cell_tris: PackedInt32Array = PackedInt32Array()
		cell_tris.resize(total)
		for t: int in range(n_tris):
			for gx: int in range(tri_c0x[t] - min_gx, tri_c1x[t] - min_gx + 1):
				var bx: int = gx * ny
				for gy: int in range(tri_c0y[t] - min_gy, tri_c1y[t] - min_gy + 1):
					var bxy: int = (bx + gy) * nz
					for gz: int in range(tri_c0z[t] - min_gz, tri_c1z[t] - min_gz + 1):
						var ci: int = bxy + gz
						cell_tris[cursor[ci]] = t
						cursor[ci] += 1
		torso.cell_start = cell_start
		torso.cell_tris = cell_tris
	_bodies[key] = torso
	return torso


static func _nearest_chunk(torso: BodyTorso, q_pos: PackedVector3Array, start: int, stop: int) -> Array:
	var n: int = stop - start
	var out_ti: PackedInt32Array = PackedInt32Array()
	var out_pt: PackedVector3Array = PackedVector3Array()
	var out_bc: PackedVector3Array = PackedVector3Array()
	out_ti.resize(n); out_ti.fill(-1)
	out_pt.resize(n)
	out_bc.resize(n)
	if torso.nx == 0:
		return [out_ti, out_pt, out_bc]

	var tri_a: PackedVector3Array = torso.tri_a
	var tri_ab: PackedVector3Array = torso.tri_ab
	var tri_ac: PackedVector3Array = torso.tri_ac
	var tri_center: PackedVector3Array = torso.tri_center
	var tri_rad: PackedFloat32Array = torso.tri_rad
	var cell_start: PackedInt32Array = torso.cell_start
	var cell_tris: PackedInt32Array = torso.cell_tris
	var seen: PackedInt32Array = PackedInt32Array()
	seen.resize(tri_a.size())
	var stamp: int = 0
	var gx0: int = torso.gx0; var gy0: int = torso.gy0; var gz0: int = torso.gz0
	var gx_max: int = gx0 + torso.nx - 1
	var gy_max: int = gy0 + torso.ny - 1
	var gz_max: int = gz0 + torso.nz - 1
	var ny: int = torso.ny; var nz: int = torso.nz
	var inv_cell: float = 1.0 / BODY_CELL
	var max_reach_sq: float = (BODY_CELL * float(MAX_SEARCH_RADIUS)) * (BODY_CELL * float(MAX_SEARCH_RADIUS))
	var prev_t: int = -1
	var prev_p: Vector3 = Vector3(1e9, 1e9, 1e9)

	for i: int in range(n):
		var p: Vector3 = q_pos[start + i]
		stamp += 1
		var best_sq: float = 1e12
		var best_d: float = 1e6
		var best_ti: int = -1
		var best_pt: Vector3 = Vector3.ZERO
		var best_bc: Vector3 = Vector3(1.0, 0.0, 0.0)

		if prev_t >= 0 and p.distance_squared_to(prev_p) < 0.0009:
			seen[prev_t] = stamp
			var a0: Vector3 = tri_a[prev_t]
			var ab0: Vector3 = tri_ab[prev_t]
			var ac0: Vector3 = tri_ac[prev_t]
			var bc0: Vector3 = _closest_bary(p, a0, ab0, ac0)
			var pt0: Vector3 = a0 + ab0 * bc0.y + ac0 * bc0.z
			var sq0: float = p.distance_squared_to(pt0)
			if sq0 <= max_reach_sq:
				best_sq = sq0
				best_d = sqrt(sq0)
				best_ti = prev_t
				best_pt = pt0
				best_bc = bc0

		var cx: int = floori(p.x * inv_cell)
		var cy: int = floori(p.y * inv_cell)
		var cz: int = floori(p.z * inv_cell)
		var ox0: float = p.x - float(cx) * BODY_CELL
		var ox1: float = BODY_CELL - ox0
		var oy0: float = p.y - float(cy) * BODY_CELL
		var oy1: float = BODY_CELL - oy0
		var oz0: float = p.z - float(cz) * BODY_CELL
		var oz1: float = BODY_CELL - oz0
		var d_margin: float = minf(minf(ox0, ox1), minf(minf(oy0, oy1), minf(oz0, oz1)))

		for radius: int in range(MAX_SEARCH_RADIUS + 1):
			if radius > 0 and best_ti >= 0:
				var d_shell: float = d_margin + float(radius - 1) * BODY_CELL
				if best_d <= d_shell:
					break
			var x_lo: int = maxi(cx - radius, gx0)
			var x_hi: int = mini(cx + radius, gx_max)
			var y_lo: int = maxi(cy - radius, gy0)
			var y_hi: int = mini(cy + radius, gy_max)
			var z_lo: int = maxi(cz - radius, gz0)
			var z_hi: int = mini(cz + radius, gz_max)
			for gx: int in range(x_lo, x_hi + 1):
				var dx: int = gx - cx
				var ddx: float = 0.0 if dx == 0 else ((ox0 + float(-dx - 1) * BODY_CELL) if dx < 0 else (ox1 + float(dx - 1) * BODY_CELL))
				var ddx2: float = ddx * ddx
				if ddx2 >= best_sq:
					continue
				var bx: int = (gx - gx0) * ny
				var adx: int = absi(dx)
				for gy: int in range(y_lo, y_hi + 1):
					var dy: int = gy - cy
					var ddy: float = 0.0 if dy == 0 else ((oy0 + float(-dy - 1) * BODY_CELL) if dy < 0 else (oy1 + float(dy - 1) * BODY_CELL))
					var dxy2: float = ddx2 + ddy * ddy
					if dxy2 >= best_sq:
						continue
					var bxy: int = (bx + (gy - gy0)) * nz
					var adxy: int = maxi(adx, absi(dy))
					for gz: int in range(z_lo, z_hi + 1):
						var dz: int = gz - cz
						if radius > 0 and maxi(adxy, absi(dz)) < radius:
							continue
						var ddz: float = 0.0 if dz == 0 else ((oz0 + float(-dz - 1) * BODY_CELL) if dz < 0 else (oz1 + float(dz - 1) * BODY_CELL))
						if dxy2 + ddz * ddz >= best_sq:
							continue
						var ci: int = bxy + (gz - gz0)
						var s_i: int = cell_start[ci]
						var e_i: int = cell_start[ci + 1]
						for k: int in range(s_i, e_i):
							var t: int = cell_tris[k]
							if seen[t] == stamp:
								continue
							seen[t] = stamp
							var lim: float = best_d + tri_rad[t]
							if p.distance_squared_to(tri_center[t]) >= lim * lim:
								continue
							var a: Vector3 = tri_a[t]
							var ab: Vector3 = tri_ab[t]
							var ac: Vector3 = tri_ac[t]
							var bc: Vector3 = _closest_bary(p, a, ab, ac)
							var pt: Vector3 = a + ab * bc.y + ac * bc.z
							var sq: float = p.distance_squared_to(pt)
							if sq < best_sq:
								best_sq = sq
								best_d = sqrt(sq)
								best_ti = t
								best_pt = pt
								best_bc = bc
		out_ti[i] = best_ti
		out_pt[i] = best_pt
		out_bc[i] = best_bc
		if best_ti >= 0:
			prev_t = best_ti
			prev_p = p
	return [out_ti, out_pt, out_bc]


static func _closest_bary(p: Vector3, a: Vector3, ab: Vector3, ac: Vector3) -> Vector3:
	var ap: Vector3 = p - a
	var d1: float = ab.dot(ap)
	var d2: float = ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return Vector3(1.0, 0.0, 0.0)

	var bp: Vector3 = ap - ab
	var d3: float = ab.dot(bp)
	var d4: float = ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return Vector3(0.0, 1.0, 0.0)

	var vc: float = d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var v: float = d1 / maxf(d1 - d3, 1e-12)
		return Vector3(1.0 - v, v, 0.0)

	var cp: Vector3 = ap - ac
	var d5: float = ab.dot(cp)
	var d6: float = ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return Vector3(0.0, 0.0, 1.0)

	var vb: float = d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var w: float = d2 / maxf(d2 - d6, 1e-12)
		return Vector3(1.0 - w, 0.0, w)

	var va: float = d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var w2: float = (d4 - d3) / maxf((d4 - d3) + (d5 - d6), 1e-12)
		return Vector3(0.0, 1.0 - w2, w2)

	var denom: float = 1.0 / maxf(va + vb + vc, 1e-12)
	var v_b: float = vb * denom
	var w_b: float = vc * denom
	return Vector3(1.0 - v_b - w_b, v_b, w_b)


## Interpolates all vertex arrays (including bone weights and custom attributes) for `corners`.
static func _interpolate_arrays(from: Array, corners: Corners, base_from: Array = [], base_out: Array = []) -> Array:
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
		else:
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
