extends RefCounted
## Re-targets the body morphs of `inner_03a_pastoral_offshoulder`'s hanging flounce when tucked under a vest, jerkin,
## cuirass or sleeved coat.
##
## In the exported `.glb`, the off-shoulder flounce is rigged with `OVER_A_CORSET` outward morph growth so that it stays
## outside strapless corsets when untucked (`Tuck_Torso_Waist = 0`). Because Godot blend shapes add linearly, that large
## growth pushes the tucked flounce (`Tuck_Torso_Waist = 1`) back out through non-strapless mid tops on fuller shapes.
## When the flounce is tucked, this swaps its `Body_*`/`Height_*` deltas to follow `Princess_Body` with normal inner-top
## growth, keeping the blouse cleanly between the skin and the mid top across every shape.

const FLOUNCE_MIN_Y: float = 1.150
const FLOUNCE_MIN_TUCK: float = 0.012
const GROW_K: float = 0.030
const GROW_B: float = 0.0003
const BODY_CELL: float = 0.030
const SHAPE_PREFIXES: PackedStringArray = ["Body_", "Height_"]

static var _meshes: Dictionary = {}
static var _bodies: Dictionary = {}


class BodyUpper extends RefCounted:
	var pos: PackedVector3Array = PackedVector3Array()
	var nrm: PackedVector3Array = PackedVector3Array()
	var tris: PackedInt32Array = PackedInt32Array()
	var shapes: Dictionary = {} # String -> PackedVector3Array (deltas from rest pos)
	var torso_grid: Dictionary = {} # Vector3i -> Array[int] (first index into tris)
	var arm_l_grid: Dictionary = {}
	var arm_r_grid: Dictionary = {}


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


static func _arm_bind_set(skin: Skin) -> Dictionary:
	var binds: Dictionary = {}
	if skin == null:
		return binds
	for bi: int in range(skin.get_bind_count()):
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
			binds[bi] = true
	return binds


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
	var arm_binds: Dictionary = _arm_bind_set(blouse_skin)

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
			part[vi] = int(first_at.get_or_add(Vector3i((pos[vi] * 20000.0).round()), vi))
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

		var is_flounce: PackedByteArray = PackedByteArray()
		is_flounce.resize(n_verts)
		var flounce_count: int = 0
		for vi: int in range(n_verts):
			var r: int = _root_of(part, vi)
			if float(min_y[r]) >= FLOUNCE_MIN_Y and float(max_tuck[r]) > FLOUNCE_MIN_TUCK:
				is_flounce[vi] = 1
				flounce_count += 1

		if flounce_count > 0:
			any_changed = true
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] as PackedInt32Array if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			var stride: int = bones.size() / maxi(1, n_verts)

			var tri_t: PackedInt32Array = PackedInt32Array()
			var bary_t: PackedVector3Array = PackedVector3Array()
			var tri_a: PackedInt32Array = PackedInt32Array()
			var bary_a: PackedVector3Array = PackedVector3Array()
			var arm_mix: PackedFloat32Array = PackedFloat32Array()
			var out_n: PackedVector3Array = PackedVector3Array()
			tri_t.resize(n_verts); tri_t.fill(-1)
			bary_t.resize(n_verts)
			tri_a.resize(n_verts); tri_a.fill(-1)
			bary_a.resize(n_verts)
			arm_mix.resize(n_verts)
			out_n.resize(n_verts)

			for vi: int in range(n_verts):
				if is_flounce[vi] == 0:
					continue
				var p_tuck: Vector3 = pos[vi] + tuck_delta[vi]
				var v_arm: float = 0.0
				for k: int in range(vi * stride, (vi + 1) * stride):
					if arm_binds.has(bones[k]):
						v_arm += weights[k]
				var t_arm: float = smoothstep(0.35, 0.65, v_arm)
				var nt: Vector3 = Vector3.ZERO
				var na: Vector3 = Vector3.ZERO
				if t_arm < 1.0:
					var ht: Dictionary = _nearest_in_grid(upper, upper.torso_grid, p_tuck)
					tri_t[vi] = int(ht["tri"])
					bary_t[vi] = ht["bary"] as Vector3
					if tri_t[vi] >= 0:
						nt = _interp_vec(upper.nrm, upper.tris, tri_t[vi], bary_t[vi])
				if t_arm > 0.0:
					var agrid: Dictionary = upper.arm_l_grid if p_tuck.x < 0.0 else upper.arm_r_grid
					var ha: Dictionary = _nearest_in_grid(upper, agrid, p_tuck)
					tri_a[vi] = int(ha["tri"])
					bary_a[vi] = ha["bary"] as Vector3
					if tri_a[vi] >= 0:
						na = _interp_vec(upper.nrm, upper.tris, tri_a[vi], bary_a[vi])
				if tri_t[vi] < 0 and tri_a[vi] >= 0:
					t_arm = 1.0
				elif tri_a[vi] < 0 and tri_t[vi] >= 0:
					t_arm = 0.0
				arm_mix[vi] = t_arm
				var n_blend: Vector3 = nt * (1.0 - t_arm) + na * t_arm
				out_n[vi] = n_blend.normalized() if n_blend.length_squared() > 1e-8 else Vector3.UP

			for b: int in range(shapes.size()):
				var sname: String = shape_names[b]
				if not _is_shape_key(sname) or not upper.shapes.has(sname):
					continue
				var b_deltas: PackedVector3Array = upper.shapes[sname] as PackedVector3Array
				var s_verts: PackedVector3Array = ((shapes[b] as Array)[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
				for vi: int in range(n_verts):
					if is_flounce[vi] == 0:
						continue
					if tri_t[vi] < 0 and tri_a[vi] < 0:
						continue
					var t_arm: float = arm_mix[vi]
					var bd: Vector3 = Vector3.ZERO
					if t_arm < 1.0 and tri_t[vi] >= 0:
						bd += _interp_vec(b_deltas, upper.tris, tri_t[vi], bary_t[vi]) * (1.0 - t_arm)
					if t_arm > 0.0 and tri_a[vi] >= 0:
						bd += _interp_vec(b_deltas, upper.tris, tri_a[vi], bary_a[vi]) * t_arm
					var n: Vector3 = out_n[vi]
					var up: float = maxf(bd.dot(n), 0.0)
					var new_delta: Vector3 = bd + n * (GROW_K * up + GROW_B * smoothstep(0.0, 0.002, up))
					s_verts[vi] = (pos[vi] + new_delta) if absolute else new_delta
				(shapes[b] as Array)[Mesh.ARRAY_VERTEX] = s_verts

		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, {}, int(blouse.surface_get_format(s)) & kept_flags)
		out.surface_set_material(s, blouse.surface_get_material(s))
		out.surface_set_name(s, blouse.surface_get_name(s))

	return out if any_changed else blouse


static func _interp_vec(arr: PackedVector3Array, tris: PackedInt32Array, ti: int, bc: Vector3) -> Vector3:
	return arr[tris[ti]] * bc.x + arr[tris[ti + 1]] * bc.y + arr[tris[ti + 2]] * bc.z


static func _body_of(body: ArrayMesh, body_skin: Skin) -> BodyUpper:
	var key: String = _name_of(body)
	if _bodies.has(key):
		return _bodies[key] as BodyUpper
	var upper: BodyUpper = BodyUpper.new()
	var arrays: Array = body.surface_get_arrays(0)
	var b_shapes: Array = body.surface_get_blend_shape_arrays(0)
	var absolute: bool = body.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] as PackedInt32Array if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var n_verts: int = pos.size()
	var stride: int = bones.size() / maxi(1, n_verts)
	var arm_binds: Dictionary = _arm_bind_set(body_skin)

	var v_arm: PackedFloat32Array = PackedFloat32Array()
	v_arm.resize(n_verts)
	for vi: int in range(n_verts):
		var aw: float = 0.0
		for k: int in range(vi * stride, (vi + 1) * stride):
			if arm_binds.has(bones[k]):
				aw += weights[k]
		v_arm[vi] = aw

	var nrm: PackedVector3Array = PackedVector3Array()
	nrm.resize(n_verts)
	for i: int in range(0, idx.size(), 3):
		var i0: int = idx[i]
		var i1: int = idx[i + 1]
		var i2: int = idx[i + 2]
		var fn: Vector3 = (pos[i2] - pos[i0]).cross(pos[i1] - pos[i0])
		nrm[i0] += fn
		nrm[i1] += fn
		nrm[i2] += fn
	for vi: int in range(n_verts):
		nrm[vi] = nrm[vi].normalized() if nrm[vi].length_squared() > 1e-12 else Vector3.UP

	upper.pos = pos
	upper.nrm = nrm
	for b: int in range(body.get_blend_shape_count()):
		var sname: String = String(body.get_blend_shape_name(b))
		if not _is_shape_key(sname):
			continue
		var raw: PackedVector3Array = (b_shapes[b] as Array)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var deltas: PackedVector3Array = PackedVector3Array()
		deltas.resize(n_verts)
		if absolute:
			for vi: int in range(n_verts):
				deltas[vi] = raw[vi] - pos[vi]
		else:
			deltas = raw
		upper.shapes[sname] = deltas

	for i: int in range(0, idx.size(), 3):
		var i0: int = idx[i]
		var i1: int = idx[i + 1]
		var i2: int = idx[i + 2]
		var a: Vector3 = pos[i0]
		var b_v: Vector3 = pos[i1]
		var c: Vector3 = pos[i2]
		var lo: Vector3 = a.min(b_v).min(c)
		var hi: Vector3 = a.max(b_v).max(c)
		if hi.y < 1.02 or lo.y > 1.40:
			continue
		var ti: int = upper.tris.size()
		upper.tris.append(i0)
		upper.tris.append(i1)
		upper.tris.append(i2)
		var tri_arm: float = (v_arm[i0] + v_arm[i1] + v_arm[i2]) / 3.0
		var grid: Dictionary = upper.torso_grid
		if tri_arm >= 0.5:
			var cx: float = (a.x + b_v.x + c.x) / 3.0
			grid = upper.arm_l_grid if cx < 0.0 else upper.arm_r_grid
		var c0: Vector3i = Vector3i(floori(lo.x / BODY_CELL), floori(lo.y / BODY_CELL), floori(lo.z / BODY_CELL))
		var c1: Vector3i = Vector3i(floori(hi.x / BODY_CELL), floori(hi.y / BODY_CELL), floori(hi.z / BODY_CELL))
		for gx: int in range(c0.x, c1.x + 1):
			for gy: int in range(c0.y, c1.y + 1):
				for gz: int in range(c0.z, c1.z + 1):
					var ck: Vector3i = Vector3i(gx, gy, gz)
					if not grid.has(ck):
						grid[ck] = []
					(grid[ck] as Array).append(ti)

	_bodies[key] = upper
	return upper


static func _nearest_in_grid(upper: BodyUpper, grid: Dictionary, p: Vector3) -> Dictionary:
	var c: Vector3i = Vector3i(floori(p.x / BODY_CELL), floori(p.y / BODY_CELL), floori(p.z / BODY_CELL))
	var best_d2: float = INF
	var best_ti: int = -1
	var best_bary: Vector3 = Vector3(1.0, 0.0, 0.0)
	var pos: PackedVector3Array = upper.pos
	var tris: PackedInt32Array = upper.tris

	for radius: int in [1, 2, 3, 4]:
		for dx: int in range(-radius, radius + 1):
			for dy: int in range(-radius, radius + 1):
				for dz: int in range(-radius, radius + 1):
					if radius > 1 and maxi(absi(dx), maxi(absi(dy), absi(dz))) < radius:
						continue
					var bucket: Variant = grid.get(Vector3i(c.x + dx, c.y + dy, c.z + dz))
					if bucket == null:
						continue
					for ti: int in (bucket as Array):
						var a: Vector3 = pos[tris[ti]]
						var b: Vector3 = pos[tris[ti + 1]]
						var cv: Vector3 = pos[tris[ti + 2]]
						var bc: Vector3 = _closest_bary(p, a, b, cv)
						var q: Vector3 = a * bc.x + b * bc.y + cv * bc.z
						var d2: float = p.distance_squared_to(q)
						if d2 < best_d2:
							best_d2 = d2
							best_ti = ti
							best_bary = bc
		if best_ti >= 0:
			break

	return {"tri": best_ti, "bary": best_bary}


static func _closest_bary(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab: Vector3 = b - a
	var ac: Vector3 = c - a
	var ap: Vector3 = p - a
	var d1: float = ab.dot(ap)
	var d2: float = ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return Vector3(1.0, 0.0, 0.0)
	var bp: Vector3 = p - b
	var d3: float = ab.dot(bp)
	var d4: float = ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return Vector3(0.0, 1.0, 0.0)
	var vc: float = d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var v: float = d1 / maxf(d1 - d3, 1e-12)
		return Vector3(1.0 - v, v, 0.0)
	var cp: Vector3 = p - c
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
