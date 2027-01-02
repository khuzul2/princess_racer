extends RefCounted
## Re-targets the body morphs of `inner_03a_pastoral_offshoulder`'s hanging flounce when tucked under a vest, jerkin,
## cuirass or sleeved coat.
##
## In the exported `.glb`, the off-shoulder flounce is rigged with `OVER_A_CORSET` outward morph growth so that it stays
## outside strapless corsets when untucked (`Tuck_Torso_Waist = 0`). Because Godot blend shapes add linearly, that large
## growth pushes the tucked flounce (`Tuck_Torso_Waist = 1`) back out through non-strapless mid tops on fuller shapes.
## When the flounce is tucked, this swaps its `Body_*`/`Height_*` deltas to follow `Princess_Body` with normal inner-top
## growth, keeping the blouse cleanly between the skin and the mid top across every shape.

const GarmentBodyFit = preload("res://scripts/character/garment_body_fit.gd")

const FLOUNCE_MIN_Y: float = 1.150
const FLOUNCE_MIN_TUCK: float = 0.012
const GROW_K: float = 0.030
const GROW_B: float = 0.0003
const BODY_CELL: float = 0.020
const MAX_SEARCH_RADIUS: int = 6
const SHAPE_PREFIXES: PackedStringArray = ["Body_", "Height_"]

static var _meshes: Dictionary = {}
static var _bodies: Dictionary = {}


class TriGrid extends RefCounted:
	var gx0: int = 0
	var gy0: int = 0
	var gz0: int = 0
	var nx: int = 0
	var ny: int = 0
	var nz: int = 0
	var cell_start: PackedInt32Array = PackedInt32Array()
	var cell_tris: PackedInt32Array = PackedInt32Array()


class BodyUpper extends RefCounted:
	var pos: PackedVector3Array = PackedVector3Array()
	var nrm: PackedVector3Array = PackedVector3Array()
	var tris: PackedInt32Array = PackedInt32Array()
	var tri_a: PackedVector3Array = PackedVector3Array()
	var tri_ab: PackedVector3Array = PackedVector3Array()
	var tri_ac: PackedVector3Array = PackedVector3Array()
	var tri_center: PackedVector3Array = PackedVector3Array()
	var tri_rad: PackedFloat32Array = PackedFloat32Array()
	var shapes: Dictionary = {} # String -> PackedVector3Array (deltas from rest pos)
	var torso_grid: TriGrid = TriGrid.new()
	var arm_l_grid: TriGrid = TriGrid.new()
	var arm_r_grid: TriGrid = TriGrid.new()


## Returns a cached copy of `blouse` whose hanging flounce follows `body` with inner-top morph growth.
static func tucked(blouse: ArrayMesh, blouse_skin: Skin, body: ArrayMesh, body_skin: Skin) -> ArrayMesh:
	if blouse == null or body == null:
		return blouse
	var key: String = "%s|%s" % [_name_of(blouse), _name_of(body)]
	if not _meshes.has(key):
		_meshes[key] = _build(blouse, blouse_skin, _body_of(body, body_skin))
	return _meshes[key] as ArrayMesh


static func _name_of(mesh: ArrayMesh) -> String:
	return mesh.resource_path if not mesh.resource_path.is_empty() else str(mesh.get_instance_id())


static func _is_shape_key(key: String) -> bool:
	for prefix: String in SHAPE_PREFIXES:
		if key.begins_with(prefix):
			return true
	return false


static func _arm_bind_flags(skin: Skin) -> PackedByteArray:
	var flags: PackedByteArray = PackedByteArray()
	if skin == null:
		return flags
	var n_binds: int = skin.get_bind_count()
	flags.resize(n_binds)
	for bi: int in range(n_binds):
		var bone: String = skin.get_bind_name(bi)
		if (
			bone.contains("Arm")
			or bone.contains("Hand")
			or bone.contains("Thumb")
			or bone.contains("Index")
			or bone.contains("Middle")
			or bone.contains("Ring")
			or bone.contains("Little")
		):
			flags[bi] = 1
	return flags


static func _root_of(part: PackedInt32Array, i: int) -> int:
	while part[i] != i:
		part[i] = part[part[i]]
		i = part[i]
	return i


static func _build(blouse: ArrayMesh, blouse_skin: Skin, upper: BodyUpper) -> ArrayMesh:
	var tuck_idx: int = -1
	var shape_names: PackedStringArray = PackedStringArray()
	for b: int in range(blouse.get_blend_shape_count()):
		var sname: String = String(blouse.get_blend_shape_name(b))
		shape_names.append(sname)
		if sname == "Tuck_Torso_Waist":
			tuck_idx = b
	if tuck_idx < 0:
		return blouse

	var absolute: bool = blouse.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var arm_flags: PackedByteArray = _arm_bind_flags(blouse_skin)
	var n_arm_flags: int = arm_flags.size()

	var out: ArrayMesh = ArrayMesh.new()
	out.blend_shape_mode = blouse.blend_shape_mode
	for sname: String in shape_names:
		out.add_blend_shape(sname)

	var kept_flags: int = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	for shift: int in [
		Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT,
		Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT,
		Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT,
		Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT,
	]:
		kept_flags |= Mesh.ARRAY_FORMAT_CUSTOM_MASK << shift

	var any_changed: bool = false
	var out_arr: Array = []
	var out_bs: Array = []
	for s: int in range(blouse.get_surface_count()):
		var arrays: Array = blouse.surface_get_arrays(s)
		var shapes: Array = blouse.surface_get_blend_shape_arrays(s)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		var n_verts: int = pos.size()
		if n_verts == 0 or idx.is_empty():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, {}, int(blouse.surface_get_format(s)) & kept_flags)
			out.surface_set_material(s, blouse.surface_get_material(s))
			out.surface_set_name(s, blouse.surface_get_name(s))
			out_arr.append(arrays)
			out_bs.append(shapes)
			continue

		var tuck_verts: PackedVector3Array = (shapes[tuck_idx] as Array)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var tuck_delta: PackedVector3Array = PackedVector3Array()
		tuck_delta.resize(n_verts)
		for vi: int in range(n_verts):
			tuck_delta[vi] = tuck_verts[vi] - (pos[vi] if absolute else Vector3.ZERO)

		# Connected components welded by position; only the hanging flounce starts above FLOUNCE_MIN_Y with large tuck.
		var part: PackedInt32Array = PackedInt32Array()
		part.resize(n_verts)
		var first_at: Dictionary = {}
		for vi: int in range(n_verts):
			var pv: Vector3 = pos[vi]
			var pkey: int = (roundi(pv.x * 20000.0) + 131072) | ((roundi(pv.y * 20000.0) + 131072) << 18) | ((roundi(pv.z * 20000.0) + 131072) << 36)
			part[vi] = int(first_at.get_or_add(pkey, vi))
		for ti: int in range(0, idx.size(), 3):
			var r0: int = _root_of(part, idx[ti])
			part[_root_of(part, idx[ti + 1])] = r0
			part[_root_of(part, idx[ti + 2])] = r0

		var min_y: Dictionary = {}
		var max_tuck: Dictionary = {}
		for vi: int in range(n_verts):
			var r: int = _root_of(part, vi)
			min_y[r] = minf(float(min_y.get(r, INF)), pos[vi].y)
			max_tuck[r] = maxf(float(max_tuck.get(r, 0.0)), tuck_delta[vi].length())

		var fl_verts: PackedInt32Array = PackedInt32Array()
		for vi: int in range(n_verts):
			var r: int = _root_of(part, vi)
			if float(min_y[r]) >= FLOUNCE_MIN_Y and float(max_tuck[r]) > FLOUNCE_MIN_TUCK:
				fl_verts.append(vi)

		if not fl_verts.is_empty():
			any_changed = true
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] as PackedInt32Array if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			var stride: int = bones.size() / maxi(1, n_verts)

			var n_fl: int = fl_verts.size()
			var fl_tarm: PackedFloat32Array = PackedFloat32Array()
			var fl_qt: PackedInt32Array = PackedInt32Array()
			var fl_qa: PackedInt32Array = PackedInt32Array()
			var fl_qa_side: PackedByteArray = PackedByteArray()
			fl_tarm.resize(n_fl)
			fl_qt.resize(n_fl); fl_qt.fill(-1)
			fl_qa.resize(n_fl); fl_qa.fill(-1)
			fl_qa_side.resize(n_fl)

			var q_torso_map: Dictionary = {}
			var q_torso_pos: PackedVector3Array = PackedVector3Array()
			var q_al_map: Dictionary = {}
			var q_al_pos: PackedVector3Array = PackedVector3Array()
			var q_ar_map: Dictionary = {}
			var q_ar_pos: PackedVector3Array = PackedVector3Array()

			for fi: int in range(n_fl):
				var vi: int = fl_verts[fi]
				var p_tuck: Vector3 = pos[vi] + tuck_delta[vi]
				var v_arm: float = 0.0
				var b0: int = vi * stride
				for k: int in range(b0, b0 + stride):
					var bi: int = bones[k]
					if bi >= 0 and bi < n_arm_flags and arm_flags[bi] != 0:
						v_arm += weights[k]
				var t_arm: float = smoothstep(0.35, 0.65, v_arm)
				fl_tarm[fi] = t_arm
				if t_arm < 1.0:
					var qt: int = int(q_torso_map.get(p_tuck, -1))
					if qt < 0:
						qt = q_torso_pos.size()
						q_torso_map[p_tuck] = qt
						q_torso_pos.append(p_tuck)
					fl_qt[fi] = qt
				if t_arm > 0.0:
					if p_tuck.x < 0.0:
						fl_qa_side[fi] = 1
						var qal: int = int(q_al_map.get(p_tuck, -1))
						if qal < 0:
							qal = q_al_pos.size()
							q_al_map[p_tuck] = qal
							q_al_pos.append(p_tuck)
						fl_qa[fi] = qal
					else:
						fl_qa_side[fi] = 2
						var qar: int = int(q_ar_map.get(p_tuck, -1))
						if qar < 0:
							qar = q_ar_pos.size()
							q_ar_map[p_tuck] = qar
							q_ar_pos.append(p_tuck)
						fl_qa[fi] = qar

			var res_t: Array = _nearest_grid_parallel(upper, upper.torso_grid, q_torso_pos)
			var res_al: Array = _nearest_grid_parallel(upper, upper.arm_l_grid, q_al_pos)
			var res_ar: Array = _nearest_grid_parallel(upper, upper.arm_r_grid, q_ar_pos)
			var qt_tri: PackedInt32Array = res_t[0]; var qt_bc: PackedVector3Array = res_t[1]
			var qal_tri: PackedInt32Array = res_al[0]; var qal_bc: PackedVector3Array = res_al[1]
			var qar_tri: PackedInt32Array = res_ar[0]; var qar_bc: PackedVector3Array = res_ar[1]

			var act_vi: PackedInt32Array = PackedInt32Array()
			var act_ti0: PackedInt32Array = PackedInt32Array()
			var act_ti1: PackedInt32Array = PackedInt32Array()
			var act_ti2: PackedInt32Array = PackedInt32Array()
			var act_bt: PackedVector3Array = PackedVector3Array()
			var act_ai0: PackedInt32Array = PackedInt32Array()
			var act_ai1: PackedInt32Array = PackedInt32Array()
			var act_ai2: PackedInt32Array = PackedInt32Array()
			var act_ba: PackedVector3Array = PackedVector3Array()
			var act_tarm: PackedFloat32Array = PackedFloat32Array()
			var act_outn: PackedVector3Array = PackedVector3Array()
			var u_tris: PackedInt32Array = upper.tris
			var u_nrm: PackedVector3Array = upper.nrm

			for fi: int in range(n_fl):
				var vi: int = fl_verts[fi]
				var t_arm: float = fl_tarm[fi]
				var nt: Vector3 = Vector3.ZERO
				var na: Vector3 = Vector3.ZERO
				var tt: int = -1
				var bt: Vector3 = Vector3.ZERO
				var ta: int = -1
				var ba: Vector3 = Vector3.ZERO
				if fl_qt[fi] >= 0:
					tt = qt_tri[fl_qt[fi]]
					bt = qt_bc[fl_qt[fi]]
					if tt >= 0:
						var tt3: int = tt * 3
						nt = u_nrm[u_tris[tt3]] * bt.x + u_nrm[u_tris[tt3 + 1]] * bt.y + u_nrm[u_tris[tt3 + 2]] * bt.z
				if fl_qa[fi] >= 0:
					if fl_qa_side[fi] == 1:
						ta = qal_tri[fl_qa[fi]]
						ba = qal_bc[fl_qa[fi]]
					else:
						ta = qar_tri[fl_qa[fi]]
						ba = qar_bc[fl_qa[fi]]
					if ta >= 0:
						var ta3: int = ta * 3
						na = u_nrm[u_tris[ta3]] * ba.x + u_nrm[u_tris[ta3 + 1]] * ba.y + u_nrm[u_tris[ta3 + 2]] * ba.z
				if tt < 0 and ta < 0:
					continue
				if tt < 0 and ta >= 0:
					t_arm = 1.0
				elif ta < 0 and tt >= 0:
					t_arm = 0.0
				var n_blend: Vector3 = nt * (1.0 - t_arm) + na * t_arm
				var out_n: Vector3 = n_blend.normalized() if n_blend.length_squared() > 1e-8 else Vector3.UP
				act_vi.append(vi)
				act_tarm.append(t_arm)
				act_outn.append(out_n)
				if tt >= 0:
					var tt3b: int = tt * 3
					act_ti0.append(u_tris[tt3b]); act_ti1.append(u_tris[tt3b + 1]); act_ti2.append(u_tris[tt3b + 2])
				else:
					act_ti0.append(-1); act_ti1.append(-1); act_ti2.append(-1)
				act_bt.append(bt)
				if ta >= 0:
					var ta3b: int = ta * 3
					act_ai0.append(u_tris[ta3b]); act_ai1.append(u_tris[ta3b + 1]); act_ai2.append(u_tris[ta3b + 2])
				else:
					act_ai0.append(-1); act_ai1.append(-1); act_ai2.append(-1)
				act_ba.append(ba)

			var n_act: int = act_vi.size()
			for b: int in range(shapes.size()):
				var sname: String = shape_names[b]
				if not _is_shape_key(sname) or not upper.shapes.has(sname):
					continue
				var b_deltas: PackedVector3Array = upper.shapes[sname] as PackedVector3Array
				var s_verts: PackedVector3Array = ((shapes[b] as Array)[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
				for k: int in range(n_act):
					var vi: int = act_vi[k]
					var t_arm: float = act_tarm[k]
					var bd: Vector3 = Vector3.ZERO
					var ti0: int = act_ti0[k]
					if t_arm < 1.0 and ti0 >= 0:
						var bt_k: Vector3 = act_bt[k]
						bd += (b_deltas[ti0] * bt_k.x + b_deltas[act_ti1[k]] * bt_k.y + b_deltas[act_ti2[k]] * bt_k.z) * (1.0 - t_arm)
					var ai0: int = act_ai0[k]
					if t_arm > 0.0 and ai0 >= 0:
						var ba_k: Vector3 = act_ba[k]
						bd += (b_deltas[ai0] * ba_k.x + b_deltas[act_ai1[k]] * ba_k.y + b_deltas[act_ai2[k]] * ba_k.z) * t_arm
					var n: Vector3 = act_outn[k]
					var up: float = maxf(bd.dot(n), 0.0)
					var new_delta: Vector3 = bd + n * (GROW_K * up + GROW_B * smoothstep(0.0, 0.002, up))
					s_verts[vi] = (pos[vi] + new_delta) if absolute else new_delta
				(shapes[b] as Array)[Mesh.ARRAY_VERTEX] = s_verts

		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, {}, int(blouse.surface_get_format(s)) & kept_flags)
		out.surface_set_material(s, blouse.surface_get_material(s))
		out.surface_set_name(s, blouse.surface_get_name(s))
		out_arr.append(arrays)
		out_bs.append(shapes)

	if any_changed:
		GarmentBodyFit.cache_mesh_surfaces(out, out_arr, out_bs)
		return out
	return blouse


static func _build_grid(tri_ids: PackedInt32Array, tri_c0x: PackedInt32Array, tri_c0y: PackedInt32Array, tri_c0z: PackedInt32Array, tri_c1x: PackedInt32Array, tri_c1y: PackedInt32Array, tri_c1z: PackedInt32Array) -> TriGrid:
	var g: TriGrid = TriGrid.new()
	if tri_ids.is_empty():
		return g
	var min_gx: int = 1000000; var min_gy: int = 1000000; var min_gz: int = 1000000
	var max_gx: int = -1000000; var max_gy: int = -1000000; var max_gz: int = -1000000
	for t: int in tri_ids:
		if tri_c0x[t] < min_gx: min_gx = tri_c0x[t]
		if tri_c0y[t] < min_gy: min_gy = tri_c0y[t]
		if tri_c0z[t] < min_gz: min_gz = tri_c0z[t]
		if tri_c1x[t] > max_gx: max_gx = tri_c1x[t]
		if tri_c1y[t] > max_gy: max_gy = tri_c1y[t]
		if tri_c1z[t] > max_gz: max_gz = tri_c1z[t]
	var nx: int = max_gx - min_gx + 1
	var ny: int = max_gy - min_gy + 1
	var nz: int = max_gz - min_gz + 1
	g.gx0 = min_gx; g.gy0 = min_gy; g.gz0 = min_gz
	g.nx = nx; g.ny = ny; g.nz = nz
	var n_cells: int = nx * ny * nz
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(n_cells)
	for t: int in tri_ids:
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
	for t: int in tri_ids:
		for gx: int in range(tri_c0x[t] - min_gx, tri_c1x[t] - min_gx + 1):
			var bx: int = gx * ny
			for gy: int in range(tri_c0y[t] - min_gy, tri_c1y[t] - min_gy + 1):
				var bxy: int = (bx + gy) * nz
				for gz: int in range(tri_c0z[t] - min_gz, tri_c1z[t] - min_gz + 1):
					var ci: int = bxy + gz
					cell_tris[cursor[ci]] = t
					cursor[ci] += 1
	g.cell_start = cell_start
	g.cell_tris = cell_tris
	return g


static func _body_of(body: ArrayMesh, body_skin: Skin) -> BodyUpper:
	var key: String = _name_of(body)
	if _bodies.has(key):
		return _bodies[key] as BodyUpper
	var upper: BodyUpper = BodyUpper.new()
	var b_surfs: Array = GarmentBodyFit.get_body_surfaces(body)
	var arrays: Array = (b_surfs[0] as Array)[0] as Array
	var b_shapes: Array = (b_surfs[1] as Array)[0] as Array
	var absolute: bool = body.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] as PackedInt32Array if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var n_verts: int = pos.size()
	var stride: int = bones.size() / maxi(1, n_verts)
	var arm_flags: PackedByteArray = _arm_bind_flags(body_skin)
	var n_arm_flags: int = arm_flags.size()

	var used_mark: PackedByteArray = PackedByteArray()
	used_mark.resize(n_verts)
	var nrm: PackedVector3Array = PackedVector3Array()
	nrm.resize(n_verts)
	var inv_cell: float = 1.0 / BODY_CELL
	var tri_c0x: PackedInt32Array = PackedInt32Array()
	var tri_c0y: PackedInt32Array = PackedInt32Array()
	var tri_c0z: PackedInt32Array = PackedInt32Array()
	var tri_c1x: PackedInt32Array = PackedInt32Array()
	var tri_c1y: PackedInt32Array = PackedInt32Array()
	var tri_c1z: PackedInt32Array = PackedInt32Array()

	for i: int in range(0, idx.size(), 3):
		var i0: int = idx[i]
		var i1: int = idx[i + 1]
		var i2: int = idx[i + 2]
		var a: Vector3 = pos[i0]
		var b_v: Vector3 = pos[i1]
		var c: Vector3 = pos[i2]
		var lo_y: float = minf(a.y, minf(b_v.y, c.y))
		var hi_y: float = maxf(a.y, maxf(b_v.y, c.y))
		if hi_y < 0.96 or lo_y > 1.46:
			continue
		var fn: Vector3 = (c - a).cross(b_v - a)
		nrm[i0] += fn
		nrm[i1] += fn
		nrm[i2] += fn
		if hi_y < 1.02 or lo_y > 1.40:
			continue
		used_mark[i0] = 1
		used_mark[i1] = 1
		used_mark[i2] = 1
		upper.tris.append(i0)
		upper.tris.append(i1)
		upper.tris.append(i2)
		upper.tri_a.append(a)
		upper.tri_ab.append(b_v - a)
		upper.tri_ac.append(c - a)
		var center: Vector3 = (a + b_v + c) * (1.0 / 3.0)
		upper.tri_center.append(center)
		upper.tri_rad.append(sqrt(maxf(center.distance_squared_to(a), maxf(center.distance_squared_to(b_v), center.distance_squared_to(c)))) + 1e-6)
		var lo: Vector3 = a.min(b_v).min(c)
		var hi: Vector3 = a.max(b_v).max(c)
		tri_c0x.append(floori(lo.x * inv_cell))
		tri_c0y.append(floori(lo.y * inv_cell))
		tri_c0z.append(floori(lo.z * inv_cell))
		tri_c1x.append(floori(hi.x * inv_cell))
		tri_c1y.append(floori(hi.y * inv_cell))
		tri_c1z.append(floori(hi.z * inv_cell))

	var used_list: PackedInt32Array = PackedInt32Array()
	var v_arm: PackedFloat32Array = PackedFloat32Array()
	v_arm.resize(n_verts)
	for vi: int in range(n_verts):
		if used_mark[vi] == 0:
			continue
		used_list.append(vi)
		var aw: float = 0.0
		var b0: int = vi * stride
		for k: int in range(b0, b0 + stride):
			var bi: int = bones[k]
			if bi >= 0 and bi < n_arm_flags and arm_flags[bi] != 0:
				aw += weights[k]
		v_arm[vi] = aw
		nrm[vi] = nrm[vi].normalized() if nrm[vi].length_squared() > 1e-12 else Vector3.UP

	upper.pos = pos
	upper.nrm = nrm
	for b: int in range(body.get_blend_shape_count()):
		var sname: String = String(body.get_blend_shape_name(b))
		if not _is_shape_key(sname):
			continue
		var raw: PackedVector3Array = (b_shapes[b] as Array)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		if absolute:
			var deltas: PackedVector3Array = PackedVector3Array()
			deltas.resize(n_verts)
			for vi: int in used_list:
				deltas[vi] = raw[vi] - pos[vi]
			upper.shapes[sname] = deltas
		else:
			upper.shapes[sname] = raw

	var n_tris: int = upper.tri_a.size()
	var torso_ids: PackedInt32Array = PackedInt32Array()
	var arm_l_ids: PackedInt32Array = PackedInt32Array()
	var arm_r_ids: PackedInt32Array = PackedInt32Array()
	var u_tris: PackedInt32Array = upper.tris
	var u_centers: PackedVector3Array = upper.tri_center
	for t: int in range(n_tris):
		var t3: int = t * 3
		var tri_arm: float = (v_arm[u_tris[t3]] + v_arm[u_tris[t3 + 1]] + v_arm[u_tris[t3 + 2]]) / 3.0
		if tri_arm >= 0.5:
			if u_centers[t].x < 0.0:
				arm_l_ids.append(t)
			else:
				arm_r_ids.append(t)
		else:
			torso_ids.append(t)

	upper.torso_grid = _build_grid(torso_ids, tri_c0x, tri_c0y, tri_c0z, tri_c1x, tri_c1y, tri_c1z)
	upper.arm_l_grid = _build_grid(arm_l_ids, tri_c0x, tri_c0y, tri_c0z, tri_c1x, tri_c1y, tri_c1z)
	upper.arm_r_grid = _build_grid(arm_r_ids, tri_c0x, tri_c0y, tri_c0z, tri_c1x, tri_c1y, tri_c1z)
	_bodies[key] = upper
	return upper


static func _nearest_grid_parallel(upper: BodyUpper, grid: TriGrid, q_pos: PackedVector3Array) -> Array:
	var n_q: int = q_pos.size()
	if n_q == 0:
		return [PackedInt32Array(), PackedVector3Array()]
	var n_chunks: int = clampi(OS.get_processor_count(), 1, 16) if n_q >= 64 else 1
	if n_chunks <= 1:
		return _nearest_grid_chunk(upper, grid, q_pos, 0, n_q)
	var parts: Array = []
	parts.resize(n_chunks)
	var tid: int = WorkerThreadPool.add_group_task(func(ci: int) -> void:
		var s_i: int = (n_q * ci) / n_chunks
		var e_i: int = (n_q * (ci + 1)) / n_chunks
		parts[ci] = _nearest_grid_chunk(upper, grid, q_pos, s_i, e_i)
	, n_chunks, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(tid)
	var out_ti: PackedInt32Array = PackedInt32Array()
	var out_bc: PackedVector3Array = PackedVector3Array()
	for ci: int in range(n_chunks):
		var part: Array = parts[ci] as Array
		out_ti.append_array(part[0] as PackedInt32Array)
		out_bc.append_array(part[1] as PackedVector3Array)
	return [out_ti, out_bc]


static func _nearest_grid_chunk(upper: BodyUpper, grid: TriGrid, q_pos: PackedVector3Array, start: int, stop: int) -> Array:
	var n: int = stop - start
	var out_ti: PackedInt32Array = PackedInt32Array()
	var out_bc: PackedVector3Array = PackedVector3Array()
	out_ti.resize(n); out_ti.fill(-1)
	out_bc.resize(n)
	if grid.nx == 0:
		return [out_ti, out_bc]
	var tri_a: PackedVector3Array = upper.tri_a
	var tri_ab: PackedVector3Array = upper.tri_ab
	var tri_ac: PackedVector3Array = upper.tri_ac
	var tri_center: PackedVector3Array = upper.tri_center
	var tri_rad: PackedFloat32Array = upper.tri_rad
	var cell_start: PackedInt32Array = grid.cell_start
	var cell_tris: PackedInt32Array = grid.cell_tris
	var seen: PackedInt32Array = PackedInt32Array()
	seen.resize(tri_a.size())
	var stamp: int = 0
	var gx0: int = grid.gx0; var gy0: int = grid.gy0; var gz0: int = grid.gz0
	var gx_max: int = gx0 + grid.nx - 1
	var gy_max: int = gy0 + grid.ny - 1
	var gz_max: int = gz0 + grid.nz - 1
	var ny: int = grid.ny; var nz: int = grid.nz
	var inv_cell: float = 1.0 / BODY_CELL
	var prev_t: int = -1
	var prev_p: Vector3 = Vector3(1e9, 1e9, 1e9)

	for i: int in range(n):
		var p: Vector3 = q_pos[start + i]
		stamp += 1
		var best_d2: float = 1e12
		var best_d: float = 1e6
		var best_ti: int = -1
		var best_bary: Vector3 = Vector3(1.0, 0.0, 0.0)

		if prev_t >= 0 and p.distance_squared_to(prev_p) < 0.0009:
			seen[prev_t] = stamp
			var a0: Vector3 = tri_a[prev_t]
			var ab0: Vector3 = tri_ab[prev_t]
			var ac0: Vector3 = tri_ac[prev_t]
			var bc0: Vector3 = _closest_bary(p, a0, ab0, ac0)
			var q0: Vector3 = a0 + ab0 * bc0.y + ac0 * bc0.z
			var d20: float = p.distance_squared_to(q0)
			best_d2 = d20
			best_d = sqrt(d20)
			best_ti = prev_t
			best_bary = bc0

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
				if ddx2 >= best_d2:
					continue
				var bx: int = (gx - gx0) * ny
				var adx: int = absi(dx)
				for gy: int in range(y_lo, y_hi + 1):
					var dy: int = gy - cy
					var ddy: float = 0.0 if dy == 0 else ((oy0 + float(-dy - 1) * BODY_CELL) if dy < 0 else (oy1 + float(dy - 1) * BODY_CELL))
					var dxy2: float = ddx2 + ddy * ddy
					if dxy2 >= best_d2:
						continue
					var bxy: int = (bx + (gy - gy0)) * nz
					var adxy: int = maxi(adx, absi(dy))
					for gz: int in range(z_lo, z_hi + 1):
						var dz: int = gz - cz
						if radius > 0 and maxi(adxy, absi(dz)) < radius:
							continue
						var ddz: float = 0.0 if dz == 0 else ((oz0 + float(-dz - 1) * BODY_CELL) if dz < 0 else (oz1 + float(dz - 1) * BODY_CELL))
						if dxy2 + ddz * ddz >= best_d2:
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
							var q: Vector3 = a + ab * bc.y + ac * bc.z
							var d2: float = p.distance_squared_to(q)
							if d2 < best_d2:
								best_d2 = d2
								best_d = sqrt(d2)
								best_ti = t
								best_bary = bc
		out_ti[i] = best_ti
		out_bc[i] = best_bary
		if best_ti >= 0:
			prev_t = best_ti
			prev_p = p
	return [out_ti, out_bc]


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
	var v2: float = vb * denom
	var w3: float = vc * denom
	return Vector3(1.0 - v2 - w3, v2, w3)
