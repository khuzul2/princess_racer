extends RefCounted

## Keeps every garment outside her body for every body shape, and outer layers outside the layers under them.
## A garment's own body keys follow the skin only roughly, and their sums drift when several sliders are far out.
## At the neutral shape this notes which places of her body (and of the layers below) each garment covers; for the
## current shape it pushes the garment outward wherever one of them would come through. New garments need nothing:
## model them to fit at the neutral shape, with the body keys of the others.

## Room between skin (or the layer below) and garment in metres. Less if it was modelled closer.
const CLEARANCE: float = 0.004
const LAYER_CLEARANCE: float = 0.0015
## How far out from the skin a garment still counts as covering it
const REACH: float = 0.05
## A garment may be modelled this far under the skin and still counts as covering it
const SUNK: float = 0.006
const MAX_PUSH: float = 0.05
## Godot's TriangleMesh misses hits on small triangles with short rays, so the rays are cast on a scaled-up copy
const RAY_SCALE: float = 100.0
## Shoes that reach higher than this are boots, which the legwear stays inside
const BOOT_RIM_Y: float = 0.2
const PASSES: int = 8
## Inside out. Shoes are left alone: her feet don't change with the body shape.
const LAYERS: PackedStringArray = ["LEGWEAR", "INNER_TOP", "GLOVES", "BOTTOM", "MID_TOP", "OUTER_COAT"]
## Body keys the fit looks at; the tuck keys of the garments stay as they are on top of the fit
const SHAPE_PREFIXES: PackedStringArray = ["Body_", "Height_"]
## A sleeve tucked under a glove or a coat stays this close to the skin, so it does not sink into a bigger arm
const TUCKED_KEY: String = "Tuck_Sleeves"
const TUCKED_CLEARANCE: float = 0.001
const CROTCH_Y: float = 0.86
const THIGHS_TOUCH: float = 0.018
const ARMPIT: Vector2 = Vector2(1.17, 1.27)
## Below this height the armpit reaches a little farther out, to the rim of the armholes
const ARMHOLE_LOW: float = 1.248
const DRAWN_IN: float = 0.008
const INNER_THIGH: float = 0.075
const HEM_MARGIN: float = 0.012
const SOURCE_META: StringName = &"body_fit_source"
const STATE_META: StringName = &"body_fit_state"
const LATTICE_META: StringName = &"orig_lattice_mesh"


## A mesh with its doubled seam vertices joined, and its body keys as offsets
class Welded:
	var pos: PackedVector3Array = PackedVector3Array()
	var tris: PackedInt32Array = PackedInt32Array()
	var arm: PackedFloat32Array = PackedFloat32Array() # share of the arm bones in each vertex
	var keys: Dictionary = {} # name -> PackedVector3Array
	var ids: Array[PackedInt32Array] = [] # per surface: vertex -> welded vertex
	var dense: Welded = null # as a layer under another: its vertices and places between them
	var rest_n: PackedVector3Array = PackedVector3Array() # normals on the neutral shape

	func rest_normals() -> PackedVector3Array:
		if rest_n.is_empty():
			rest_n = normals(pos)
		return rest_n

	## `at` of the vertices, and of the middle of every edge and triangle behind them
	func between(at: PackedVector3Array) -> PackedVector3Array:
		var out: PackedVector3Array = at.duplicate()
		var seen: Dictionary = {}
		for i: int in range(0, tris.size(), 3):
			out.append((at[tris[i]] + at[tris[i + 1]] + at[tris[i + 2]]) / 3.0)
			for k: int in range(3):
				var a: int = tris[i + k]
				var b: int = tris[i + (k + 1) % 3]
				var edge: Vector2i = Vector2i(mini(a, b), maxi(a, b))
				if not seen.has(edge):
					seen[edge] = true
					out.append((at[a] + at[b]) * 0.5)
		return out

	## The same places as points of their own, for what lies over this layer. A coarse layer shows between its vertices.
	func filled() -> Welded:
		if dense == null:
			dense = Welded.new()
			dense.pos = between(pos)
			dense.rest_n = between(rest_normals())
			var as_points: PackedVector3Array = PackedVector3Array()
			for share: float in arm:
				as_points.append(Vector3(share, 0.0, 0.0))
			for point: Vector3 in between(as_points):
				dense.arm.append(point.x)
		return dense

	func shaped(weights: Dictionary) -> PackedVector3Array:
		var out: PackedVector3Array = pos.duplicate()
		for key: String in weights:
			if not keys.has(key):
				continue
			var w: float = weights[key]
			var d: PackedVector3Array = keys[key]
			for i: int in range(out.size()):
				out[i] += d[i] * w
		return out

	func normals(at: PackedVector3Array) -> PackedVector3Array:
		var out: PackedVector3Array = PackedVector3Array()
		out.resize(at.size())
		for i: int in range(0, tris.size(), 3):
			# Godot's front faces are clockwise
			var n: Vector3 = (at[tris[i + 2]] - at[tris[i]]).cross(at[tris[i + 1]] - at[tris[i]])
			out[tris[i]] += n
			out[tris[i + 1]] += n
			out[tris[i + 2]] += n
		for i: int in range(out.size()):
			out[i] = out[i].normalized()
		return out


## Places of the skin or of a lower layer that one garment covers
class Cover:
	var vert: PackedInt32Array = PackedInt32Array() # welded vertex of what is covered
	var tri: PackedInt32Array = PackedInt32Array() # first index of the garment triangle over it
	var bary: PackedVector3Array = PackedVector3Array()
	var need: PackedFloat32Array = PackedFloat32Array()


static var _welded: Dictionary = {} # mesh name -> Welded
static var _covers: Dictionary = {} # "garment|underneath" -> Cover
static var _body_shapes: Dictionary = {} # body + weights -> [positions, normals]


## `worn`: slot -> meshes on her skeleton. `body` is Princess_Body. `snug_bottom`: shorts or trousers, not a skirt.
static func fit(body: MeshInstance3D, worn: Dictionary, snug_bottom: bool = false) -> void:
	if body == null or not (body.mesh is ArrayMesh):
		return
	var skin_mesh: Welded = _weld(body.mesh as ArrayMesh, body.skin)
	var weights: Dictionary = {}
	for i: int in range(body.mesh.get_blend_shape_count()):
		var key: String = String((body.mesh as ArrayMesh).get_blend_shape_name(i))
		var value: float = body.get_blend_shape_value(i)
		if absf(value) > 0.0005 and _is_shape_key(key):
			weights[key] = snappedf(value, 0.001)

	var shape_id: String = "%s|%s" % [_name_of(body.mesh as ArrayMesh), var_to_str(weights)]
	if not _body_shapes.has(shape_id):
		if _body_shapes.size() > 8:
			_body_shapes.clear()
		var at: PackedVector3Array = skin_mesh.shaped(weights)
		_body_shapes[shape_id] = [at, skin_mesh.normals(at)]
	var body_now: Array = _body_shapes[shape_id]

	var below: Array[Dictionary] = [] # fitted lower layers: {mesh: Welded, name, at, normals}
	var below_id: String = ""
	for slot: String in LAYERS:
		for entry: Variant in worn.get(slot, []):
			var mi: MeshInstance3D = entry as MeshInstance3D
			if mi == null or not is_instance_valid(mi) or not (mi.mesh is ArrayMesh):
				continue
			var source: ArrayMesh = _source_of(mi)
			if source.get_surface_count() == 0:
				continue
			var garment: Welded = _weld(source, mi.skin)
			var own: Dictionary = weights.duplicate()
			var key_at: int = mi.find_blend_shape_by_name(TUCKED_KEY)
			var tucked: float = mi.get_blend_shape_value(key_at) if key_at >= 0 else 0.0
			if tucked > 0.0005:
				own[TUCKED_KEY] = tucked
			var over_legs: MeshInstance3D = null
			if slot == "LEGWEAR" and snug_bottom and not weights.is_empty() and not (worn.get("BOTTOM", []) as Array).is_empty():
				over_legs = worn["BOTTOM"][0] as MeshInstance3D
			var rim: float = _boot_rim(worn) if slot == "LEGWEAR" else -INF
			var state: String = "%s|%s|%s|%.2f|%s|%.3f" % [_name_of(source), shape_id, below_id, tucked, _name_of(_source_of(over_legs)) if over_legs != null else "", rim]
			if String(mi.get_meta(STATE_META, "")) != state:
				var now: PackedVector3Array = garment.shaped(own)
				var normals: PackedVector3Array = garment.normals(now)
				var fitted: PackedVector3Array = now.duplicate()
				var skin_cover: Cover = _cover_of(garment, _name_of(source), skin_mesh, "skin", CLEARANCE)
				for lower: Dictionary in below:
					var under: Welded = (lower.mesh as Welded).filled()
					var over: Cover = _cover_of(garment, _name_of(source), under, lower.name, LAYER_CLEARANCE)
					_place(lower)
					_push_out(fitted, garment.tris, over, under.pos, lower.at, lower.normals, INF)
				_push_out(fitted, garment.tris, skin_cover, skin_mesh.pos, body_now[0], body_now[1], TUCKED_CLEARANCE if tucked > 0.0005 else INF)
				if over_legs != null:
					_draw_in(fitted, normals, garment, _weld(_source_of(over_legs), over_legs.skin))
				_stay_on_own_side(fitted, now)
				for i: int in range(fitted.size()):
					if garment.pos[i].y < rim:
						fitted[i] = now[i]
				_apply(mi, source, garment, now, fitted)
				mi.set_meta(STATE_META, state)
			below.append({"mesh": garment, "name": _name_of(source), "node": mi, "own": own})
			below_id += _name_of(source) + ";"


## The top of her boots, -INF in shoes or barefoot
static func _boot_rim(worn: Dictionary) -> float:
	var rim: float = -INF
	for entry: Variant in worn.get("SHOES", []):
		var mi: MeshInstance3D = entry as MeshInstance3D
		if mi != null and is_instance_valid(mi) and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			rim = maxf(rim, mi.mesh.get_aabb().end.y)
	return rim if rim > BOOT_RIM_Y else -INF


## A skirt without cloth chains (the pencil skirt) joins across her legs; trousers and shorts don't below the crotch
static func _joins_legs(garment: Welded) -> bool:
	for i: int in range(0, garment.tris.size(), 3):
		var a: Vector3 = garment.pos[garment.tris[i]]
		var b: Vector3 = garment.pos[garment.tris[i + 1]]
		var c: Vector3 = garment.pos[garment.tris[i + 2]]
		if maxf(a.y, maxf(b.y, c.y)) < CROTCH_Y - 0.08 and minf(a.x, minf(b.x, c.x)) < -0.004 and maxf(a.x, maxf(b.x, c.x)) > 0.004:
			return true
	return false


## Where a fitted lower layer is now, worked out only when a garment over it has to be fitted
static func _place(lower: Dictionary) -> void:
	if lower.has("at"):
		return
	var garment: Welded = lower.mesh
	var now: PackedVector3Array = garment.shaped(lower.own)
	var normals: PackedVector3Array = garment.normals(now)
	var mi: MeshInstance3D = lower.node
	if mi.has_meta(&"body_fit_offsets"):
		var offsets: PackedVector3Array = mi.get_meta(&"body_fit_offsets")
		for i: int in range(now.size()):
			now[i] += offsets[i]
	lower["at"] = garment.between(now)
	lower["normals"] = garment.between(normals)


## Where her thighs press together, a stocking under shorts or trousers goes under her skin: it came through them
static func _draw_in(verts: PackedVector3Array, normals: PackedVector3Array, garment: Welded, trousers: Welded) -> void:
	if _joins_legs(trousers):
		return
	var hem: float = INF
	for p: Vector3 in trousers.pos:
		if absf(p.x) < INNER_THIGH:
			hem = minf(hem, p.y)
	for v: int in range(verts.size()):
		var p: Vector3 = garment.pos[v]
		if absf(p.x) < INNER_THIGH and p.y > hem + HEM_MARGIN and p.y < CROTCH_Y:
			verts[v] -= normals[v] * DRAWN_IN * clampf((p.y - hem - HEM_MARGIN) / HEM_MARGIN, 0.0, 1.0)


## Thick thighs run into each other, and her arms into her sides. A push off one must not carry the cloth into the other.
static func _stay_on_own_side(verts: PackedVector3Array, before: PackedVector3Array) -> void:
	for i: int in range(verts.size()):
		var side: float = signf(before[i].x)
		# her arm hangs close beside her side under the shoulder: cloth pushed out there would stand in it
		var p: Vector3 = before[i]
		if p.y > ARMPIT.x and p.y < ARMPIT.y and absf(p.x) > 0.085 and absf(p.x) < (0.14 if p.y < ARMHOLE_LOW else 0.125) and absf(p.z) < 0.045:
			verts[i] = p
		if before[i].y < CROTCH_Y and absf(before[i].x) < INNER_THIGH:
			var least: float = minf(before[i].x * side, 0.001)
			if verts[i].x * side < least:
				verts[i].x = least * side


static func _is_shape_key(key: String) -> bool:
	for prefix: String in SHAPE_PREFIXES:
		if key.begins_with(prefix):
			return true
	return false


## The mesh as it was before any fit
static func _source_of(mi: MeshInstance3D) -> ArrayMesh:
	if not mi.has_meta(SOURCE_META):
		var original: ArrayMesh = mi.get_meta(LATTICE_META) if mi.has_meta(LATTICE_META) else mi.mesh as ArrayMesh
		mi.set_meta(SOURCE_META, original)
	return mi.get_meta(SOURCE_META) as ArrayMesh


static func _name_of(mesh: ArrayMesh) -> String:
	return mesh.resource_path if not mesh.resource_path.is_empty() else str(mesh.get_instance_id())


static func _weld(mesh: ArrayMesh, skin: Skin) -> Welded:
	var id: String = _name_of(mesh)
	if _welded.has(id):
		return _welded[id]
	var out: Welded = Welded.new()
	var arm_binds: Dictionary = {}
	if skin != null:
		for bi: int in range(skin.get_bind_count()):
			var bone: String = skin.get_bind_name(bi)
			if bone.contains("Arm") or bone.contains("Hand") or bone.contains("Thumb") or bone.contains("Index") or bone.contains("Middle") or bone.contains("Ring") or bone.contains("Little"):
				arm_binds[bi] = true
	var names: PackedStringArray = PackedStringArray()
	for b: int in range(mesh.get_blend_shape_count()):
		names.append(mesh.get_blend_shape_name(b))
	var keys: Array[PackedVector3Array] = []
	for b: int in range(names.size()):
		keys.append(PackedVector3Array())
	var absolute: bool = mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var number: Dictionary = {}
	for s: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		var shapes: Array = mesh.surface_get_blend_shape_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var shares: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var per_vert: int = bones.size() / maxi(1, verts.size())
		var ids: PackedInt32Array = PackedInt32Array()
		ids.resize(verts.size())
		for v: int in range(verts.size()):
			# vertices at one place that move alike are one
			var place: Vector3i = Vector3i((verts[v] * 20000.0).round())
			if not number.has(place):
				number[place] = out.pos.size()
				out.pos.append(verts[v])
				var on_arm: float = 0.0
				for k: int in range(v * per_vert, (v + 1) * per_vert):
					if arm_binds.has(bones[k]):
						on_arm += shares[k]
				out.arm.append(on_arm)
				for b: int in range(names.size()):
					var shape: PackedVector3Array = (shapes[b] as Array)[Mesh.ARRAY_VERTEX]
					keys[b].append(shape[v] - (verts[v] if absolute else Vector3.ZERO))
			ids[v] = number[place]
		out.ids.append(ids)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i: int in range(idx.size()):
			out.tris.append(ids[idx[i]])
	for b: int in range(names.size()):
		if _is_shape_key(names[b]) or names[b] == TUCKED_KEY:
			out.keys[names[b]] = keys[b]
	_welded[id] = out
	return out


static func _cover_of(garment: Welded, garment_name: String, under: Welded, under_name: String, clearance: float) -> Cover:
	var id: String = "%s|%s" % [garment_name, under_name]
	if _covers.has(id):
		return _covers[id]
	var cover: Cover = Cover.new()
	var under_normals: PackedVector3Array = under.rest_normals()
	var faces: PackedVector3Array = PackedVector3Array()
	faces.resize(garment.tris.size())
	var bounds: AABB = AABB(garment.pos[0], Vector3.ZERO)
	for i: int in range(garment.tris.size()):
		faces[i] = garment.pos[garment.tris[i]] * RAY_SCALE
		bounds = bounds.expand(garment.pos[garment.tris[i]])
	bounds = bounds.grow(REACH)
	var soup: TriangleMesh = TriangleMesh.new()
	soup.create_from_faces(faces)
	for v: int in range(under.pos.size()):
		var p: Vector3 = under.pos[v]
		if not bounds.has_point(p):
			continue
		var n: Vector3 = under_normals[v]
		# outward first: between her legs, something else lies just behind
		var hit: Dictionary = soup.intersect_segment(p * RAY_SCALE, (p + n * REACH) * RAY_SCALE)
		# a lower layer that sticks out of this one at neutral is left so
		if hit.is_empty() and under_name == "skin":
			hit = soup.intersect_segment(p * RAY_SCALE, (p - n * SUNK) * RAY_SCALE)
		if hit.is_empty():
			continue
		var at: Vector3 = (hit.position as Vector3) / RAY_SCALE
		var t: int = int(hit.face_index) * 3
		var a: Vector3 = garment.pos[garment.tris[t]]
		var b: Vector3 = garment.pos[garment.tris[t + 1]]
		var c: Vector3 = garment.pos[garment.tris[t + 2]]
		var face_normal: Vector3 = (b - a).cross(c - a).normalized()
		if absf(face_normal.dot(n)) < 0.3:
			continue
		# an arm is not covered by the bodice it hangs beside, and a sleeve does not cover her side
		var over_arm: float = (garment.arm[garment.tris[t]] + garment.arm[garment.tris[t + 1]] + garment.arm[garment.tris[t + 2]]) / 3.0
		if (under.arm[v] > 0.6 and over_arm < 0.2) or (under.arm[v] < 0.2 and over_arm > 0.6):
			continue
		var bary: Vector3 = _barycentric(at, a, b, c)
		cover.vert.append(v)
		cover.tri.append(t)
		cover.bary.append(bary)
		cover.need.append(minf(clearance, maxf((at - p).dot(n), clearance * 0.5)))
	_covers[id] = cover
	return cover


static func _barycentric(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var v0: Vector3 = b - a
	var v1: Vector3 = c - a
	var v2: Vector3 = p - a
	var d00: float = v0.dot(v0)
	var d01: float = v0.dot(v1)
	var d11: float = v1.dot(v1)
	var d20: float = v2.dot(v0)
	var d21: float = v2.dot(v1)
	var den: float = d00 * d11 - d01 * d01
	if absf(den) < 1e-14:
		return Vector3(1.0, 0.0, 0.0)
	var v: float = (d11 * d20 - d01 * d21) / den
	var w: float = (d00 * d21 - d01 * d20) / den
	return Vector3(1.0 - v - w, v, w)


static func _push_out(verts: PackedVector3Array, tris: PackedInt32Array, cover: Cover, rest: PackedVector3Array, under: PackedVector3Array, normals: PackedVector3Array, most: float) -> void:
	for _pass: int in range(PASSES):
		var moved: bool = false
		for i: int in range(cover.vert.size()):
			var t: int = cover.tri[i]
			var ia: int = tris[t]
			var ib: int = tris[t + 1]
			var ic: int = tris[t + 2]
			var w: Vector3 = cover.bary[i]
			var v: int = cover.vert[i]
			# where her thighs have run into each other nothing shows, and a push would carry the cloth into the other one
			var at_rest: Vector3 = rest[v]
			if at_rest.y < CROTCH_Y and absf(at_rest.x) < INNER_THIGH and under[v].x * signf(at_rest.x) < THIGHS_TOUCH:
				continue
			var n: Vector3 = normals[v]
			var short: float = minf(cover.need[i], most) - (verts[ia] * w.x + verts[ib] * w.y + verts[ic] * w.z - under[v]).dot(n)
			# far behind is the other side of a fold, not a hole
			if short <= 0.0002 or short > MAX_PUSH:
				continue
			moved = true
			var push: Vector3 = n * (short / maxf(w.length_squared(), 0.34))
			verts[ia] += push * w.x
			verts[ib] += push * w.y
			verts[ic] += push * w.z
		if not moved:
			return


static func _apply(mi: MeshInstance3D, source: ArrayMesh, garment: Welded, before: PackedVector3Array, after: PackedVector3Array) -> void:
	var offsets: PackedVector3Array = PackedVector3Array()
	offsets.resize(after.size())
	var changed: bool = false
	for i: int in range(after.size()):
		offsets[i] = after[i] - before[i]
		changed = changed or offsets[i].length_squared() > 1e-8
	var mesh: ArrayMesh = source
	if changed:
		mesh = _offset_mesh(source, garment, offsets)
		mi.set_meta(&"body_fit_offsets", offsets)
	else:
		mi.remove_meta(&"body_fit_offsets")
	if mi.has_meta(LATTICE_META):
		mi.set_meta(LATTICE_META, mesh)
	if mi.mesh == mesh:
		return
	var values: Dictionary = {}
	for b: int in range(mi.mesh.get_blend_shape_count()):
		values[String((mi.mesh as ArrayMesh).get_blend_shape_name(b))] = mi.get_blend_shape_value(b)
	mi.mesh = mesh
	for key: String in values:
		var at: int = mi.find_blend_shape_by_name(key)
		if at >= 0:
			mi.set_blend_shape_value(at, values[key])


static func _offset_mesh(source: ArrayMesh, garment: Welded, offsets: PackedVector3Array) -> ArrayMesh:
	var out: ArrayMesh = ArrayMesh.new()
	out.blend_shape_mode = source.blend_shape_mode
	for b: int in range(source.get_blend_shape_count()):
		out.add_blend_shape(source.get_blend_shape_name(b))
	var absolute: bool = source.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var kept: int = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	for shift: int in [Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT]:
		kept |= Mesh.ARRAY_FORMAT_CUSTOM_MASK << shift
	for s: int in range(source.get_surface_count()):
		var arrays: Array = source.surface_get_arrays(s)
		var shapes: Array = source.surface_get_blend_shape_arrays(s)
		var ids: PackedInt32Array = garment.ids[s]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for v: int in range(verts.size()):
			verts[v] += offsets[ids[v]]
		arrays[Mesh.ARRAY_VERTEX] = verts
		if absolute:
			for shape: Array in shapes:
				var moved: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
				for v: int in range(moved.size()):
					moved[v] += offsets[ids[v]]
				shape[Mesh.ARRAY_VERTEX] = moved
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, {}, int(source.surface_get_format(s)) & kept)
		out.surface_set_material(s, source.surface_get_material(s))
		out.surface_set_name(s, source.surface_get_name(s))
	return out
