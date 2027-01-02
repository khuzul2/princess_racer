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
const TUCKED_KEYS: PackedStringArray = ["Tuck_Sleeves", "Tuck_Torso_Waist", "Tuck_Waistband", "Tuck_Lower_Cuff"]
const TUCKED_CLEARANCE: float = 0.001
const LINING_MAX_M: float = 0.0045
const MIN_NEED_M: float = 0.0008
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
const MAX_BODY_SHAPES: int = 16
const MAX_SOUPS: int = 64
const MAX_FITTED_STATES: int = 64
const MAX_RAW_SURFACES: int = 24


## A mesh with its doubled seam vertices joined, and its body keys as offsets
class Welded:
	var pos: PackedVector3Array = PackedVector3Array()
	var tris: PackedInt32Array = PackedInt32Array()
	var arm: PackedFloat32Array = PackedFloat32Array() # share of the arm bones in each vertex
	var min_arm: float = 1.0
	var max_arm: float = 0.0
	var bounds: AABB = AABB()
	var keys: Dictionary = {} # name -> PackedVector3Array
	var ids: Array[PackedInt32Array] = [] # per surface: vertex -> welded vertex
	var dense: Welded = null # as a layer under another: its vertices and places between them
	var rest_n: PackedVector3Array = PackedVector3Array() # normals on the neutral shape
	var between_ready: bool = false
	var between_total: int = 0
	var between_tri_out: PackedInt32Array = PackedInt32Array()
	var between_edge_a: PackedInt32Array = PackedInt32Array()
	var between_edge_b: PackedInt32Array = PackedInt32Array()
	var between_edge_out: PackedInt32Array = PackedInt32Array()
	var tuck_dense: Dictionary = {} # tuck_id -> [u_pos, u_nrm, u_bounds]

	func rest_normals() -> PackedVector3Array:
		if rest_n.is_empty():
			rest_n = normals(pos)
		return rest_n

	func _ensure_between_plan() -> void:
		if between_ready:
			return
		between_ready = true
		var n_tris: int = tris.size() / 3
		between_tri_out.resize(n_tris)
		var seen: Dictionary = {}
		var cursor: int = pos.size()
		for t: int in range(n_tris):
			var i: int = t * 3
			between_tri_out[t] = cursor
			cursor += 1
			var i0: int = tris[i]
			var i1: int = tris[i + 1]
			var i2: int = tris[i + 2]
			var e0: int = (mini(i0, i1) << 20) | maxi(i0, i1)
			if not seen.has(e0):
				seen[e0] = true
				between_edge_a.append(i0)
				between_edge_b.append(i1)
				between_edge_out.append(cursor)
				cursor += 1
			var e1: int = (mini(i1, i2) << 20) | maxi(i1, i2)
			if not seen.has(e1):
				seen[e1] = true
				between_edge_a.append(i1)
				between_edge_b.append(i2)
				between_edge_out.append(cursor)
				cursor += 1
			var e2: int = (mini(i2, i0) << 20) | maxi(i2, i0)
			if not seen.has(e2):
				seen[e2] = true
				between_edge_a.append(i2)
				between_edge_b.append(i0)
				between_edge_out.append(cursor)
				cursor += 1
		between_total = cursor

	## `at` of the vertices, and of the middle of every edge and triangle behind them
	func between(at: PackedVector3Array) -> PackedVector3Array:
		_ensure_between_plan()
		var out: PackedVector3Array = at.duplicate()
		out.resize(between_total)
		var n_tris: int = between_tri_out.size()
		for t: int in range(n_tris):
			var i: int = t * 3
			out[between_tri_out[t]] = (at[tris[i]] + at[tris[i + 1]] + at[tris[i + 2]]) / 3.0
		var n_edges: int = between_edge_out.size()
		for e: int in range(n_edges):
			out[between_edge_out[e]] = (at[between_edge_a[e]] + at[between_edge_b[e]]) * 0.5
		return out

	func between_pair(a_in: PackedVector3Array, b_in: PackedVector3Array) -> Array:
		_ensure_between_plan()
		var out_a: PackedVector3Array = a_in.duplicate()
		var out_b: PackedVector3Array = b_in.duplicate()
		out_a.resize(between_total)
		out_b.resize(between_total)
		var n_tris: int = between_tri_out.size()
		for t: int in range(n_tris):
			var i: int = t * 3
			var i0: int = tris[i]
			var i1: int = tris[i + 1]
			var i2: int = tris[i + 2]
			var o: int = between_tri_out[t]
			out_a[o] = (a_in[i0] + a_in[i1] + a_in[i2]) / 3.0
			out_b[o] = (b_in[i0] + b_in[i1] + b_in[i2]) / 3.0
		var n_edges: int = between_edge_out.size()
		for e: int in range(n_edges):
			var ea: int = between_edge_a[e]
			var eb: int = between_edge_b[e]
			var o: int = between_edge_out[e]
			out_a[o] = (a_in[ea] + a_in[eb]) * 0.5
			out_b[o] = (b_in[ea] + b_in[eb]) * 0.5
		return [out_a, out_b]

	## The same places as points of their own, for what lies over this layer. A coarse layer shows between its vertices.
	func filled() -> Welded:
		if dense == null:
			_ensure_between_plan()
			var rn: PackedVector3Array = rest_normals()
			var out_p: PackedVector3Array = pos.duplicate()
			var out_n: PackedVector3Array = rn.duplicate()
			var out_a: PackedFloat32Array = arm.duplicate()
			out_p.resize(between_total)
			out_n.resize(between_total)
			out_a.resize(between_total)
			var n_tris: int = between_tri_out.size()
			for t: int in range(n_tris):
				var i: int = t * 3
				var i0: int = tris[i]
				var i1: int = tris[i + 1]
				var i2: int = tris[i + 2]
				var o: int = between_tri_out[t]
				out_p[o] = (pos[i0] + pos[i1] + pos[i2]) / 3.0
				out_n[o] = (rn[i0] + rn[i1] + rn[i2]) / 3.0
				out_a[o] = (arm[i0] + arm[i1] + arm[i2]) / 3.0
			var n_edges: int = between_edge_out.size()
			for e: int in range(n_edges):
				var ea: int = between_edge_a[e]
				var eb: int = between_edge_b[e]
				var o: int = between_edge_out[e]
				out_p[o] = (pos[ea] + pos[eb]) * 0.5
				out_n[o] = (rn[ea] + rn[eb]) * 0.5
				out_a[o] = (arm[ea] + arm[eb]) * 0.5
			dense = Welded.new()
			dense.pos = out_p
			dense.rest_n = out_n
			dense.arm = out_a
			dense.min_arm = min_arm
			dense.max_arm = max_arm
			dense.bounds = bounds
		return dense

	func filled_for_tuck(tucks: Dictionary, tuck_id: String) -> Array:
		if tucks.is_empty():
			var under: Welded = filled()
			return [under.pos, under.rest_normals(), under.bounds]
		if not tuck_dense.has(tuck_id):
			var u_base: PackedVector3Array = shaped(tucks)
			var pair: Array = between_pair(u_base, normals(u_base))
			var u_bounds: AABB = AABB()
			if not u_base.is_empty():
				var lo: Vector3 = u_base[0]
				var hi: Vector3 = lo
				for p: Vector3 in u_base:
					lo = lo.min(p)
					hi = hi.max(p)
				u_bounds = AABB(lo, hi - lo)
			tuck_dense[tuck_id] = [pair[0], pair[1], u_bounds]
		return tuck_dense[tuck_id] as Array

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


## Cached BVH and triangle normals/arm shares for one garment rest/tuck pose
class GarmentSoup:
	var soup: TriangleMesh = null
	var bounds: AABB = AABB()
	var tri_norm: PackedVector3Array = PackedVector3Array()
	var tri_arm: PackedFloat32Array = PackedFloat32Array()


## Places of the skin or of a lower layer that one garment covers
class Cover:
	var vert: PackedInt32Array = PackedInt32Array() # welded vertex of what is covered
	var ia: PackedInt32Array = PackedInt32Array()
	var ib: PackedInt32Array = PackedInt32Array()
	var ic: PackedInt32Array = PackedInt32Array()
	var bary: PackedVector3Array = PackedVector3Array()
	var w2: PackedFloat32Array = PackedFloat32Array()
	var need: PackedFloat32Array = PackedFloat32Array()
	var thigh_sign: PackedFloat32Array = PackedFloat32Array()


static var _welded: Dictionary = {} # mesh name -> Welded
static var _covers: Dictionary = {} # "garment|g_tuck|underneath|u_tuck" -> Cover
static var _soups: Dictionary = {} # "garment|g_tuck" -> GarmentSoup
static var _body_shapes: Dictionary = {} # body + weights -> [positions, normals]
static var _fitted_cache: Dictionary = {} # full fit state -> [ArrayMesh, PackedVector3Array]
static var _body_raw_surfaces: Dictionary = {} # body mesh name -> [arrays_per_surf, shapes_per_surf]
static var _garment_raw_surfaces: Dictionary = {} # garment mesh name -> [arrays_per_surf, shapes_per_surf]


## Returns cached `[arrays_per_surf, shapes_per_surf]` for Princess_Body (read-only).
static func get_body_surfaces(body: ArrayMesh) -> Array:
	var id: String = _name_of(body)
	if not _body_raw_surfaces.has(id):
		var sc: int = body.get_surface_count()
		var all_arr: Array = []
		var all_bs: Array = []
		all_arr.resize(sc)
		all_bs.resize(sc)
		for s: int in range(sc):
			all_arr[s] = body.surface_get_arrays(s)
			all_bs[s] = body.surface_get_blend_shape_arrays(s)
		_body_raw_surfaces[id] = [all_arr, all_bs]
	return _body_raw_surfaces[id] as Array


## Stores already-built `[arrays_per_surf, shapes_per_surf]` for a freshly constructed garment mesh.
static func cache_mesh_surfaces(mesh: ArrayMesh, all_arr: Array, all_bs: Array) -> void:
	var id: String = _name_of(mesh)
	if _garment_raw_surfaces.size() >= MAX_RAW_SURFACES and not _garment_raw_surfaces.has(id):
		_garment_raw_surfaces.erase(_garment_raw_surfaces.keys()[0])
	_garment_raw_surfaces[id] = [all_arr, all_bs]


static func _get_mesh_surfaces(mesh: ArrayMesh, is_body: bool) -> Array:
	if is_body:
		return get_body_surfaces(mesh)
	var id: String = _name_of(mesh)
	if not _garment_raw_surfaces.has(id):
		var sc: int = mesh.get_surface_count()
		var all_arr: Array = []
		var all_bs: Array = []
		all_arr.resize(sc)
		all_bs.resize(sc)
		for s: int in range(sc):
			all_arr[s] = mesh.surface_get_arrays(s)
			all_bs[s] = mesh.surface_get_blend_shape_arrays(s)
		cache_mesh_surfaces(mesh, all_arr, all_bs)
	return _garment_raw_surfaces[id] as Array


## `worn`: slot -> meshes on her skeleton. `body` is Princess_Body. `snug_bottom`: shorts or trousers, not a skirt.
static func fit(body: MeshInstance3D, worn: Dictionary, snug_bottom: bool = false) -> void:
	if body == null or not (body.mesh is ArrayMesh):
		return
	var skin_mesh: Welded = _weld(body.mesh as ArrayMesh, body.skin, true)
	var weights: Dictionary = {}
	for i: int in range(body.mesh.get_blend_shape_count()):
		var key: String = String((body.mesh as ArrayMesh).get_blend_shape_name(i))
		var value: float = body.get_blend_shape_value(i)
		if absf(value) > 0.0005 and _is_shape_key(key):
			weights[key] = snappedf(value, 0.001)

	var weights_empty: bool = weights.is_empty()
	var shape_id: String = "%s|%s" % [_name_of(body.mesh as ArrayMesh), "" if weights_empty else var_to_str(weights)]
	if not _body_shapes.has(shape_id):
		if _body_shapes.size() >= MAX_BODY_SHAPES:
			_body_shapes.erase(_body_shapes.keys()[0])
		var at: PackedVector3Array = skin_mesh.pos if weights_empty else skin_mesh.shaped(weights)
		var nrm: PackedVector3Array = skin_mesh.rest_normals() if weights_empty else skin_mesh.normals(at)
		_body_shapes[shape_id] = [at, nrm]
	var body_now: Array = _body_shapes[shape_id]

	var below: Array[Dictionary] = [] # fitted lower layers: {mesh: Welded, name, at, normals}
	var below_id: String = ""
	var cached_rim: float = -INF
	var rim_computed: bool = false
	for slot: String in LAYERS:
		for entry: Variant in worn.get(slot, []):
			var mi: MeshInstance3D = entry as MeshInstance3D
			if mi == null or not is_instance_valid(mi) or not (mi.mesh is ArrayMesh):
				continue
			var source: ArrayMesh = _source_of(mi)
			if source.get_surface_count() == 0:
				continue
			var src_name: String = _name_of(source)
			var garment: Welded = _weld(source, mi.skin, false)
			var own: Dictionary = weights.duplicate()
			var tucks: Dictionary = {}
			var has_tuck_sleeves: bool = false
			var has_tuck_cuff: bool = false
			for tkey: String in TUCKED_KEYS:
				var key_at: int = mi.find_blend_shape_by_name(tkey)
				var tval: float = mi.get_blend_shape_value(key_at) if key_at >= 0 else 0.0
				if tval > 0.0005:
					if tkey == TUCKED_KEY:
						has_tuck_sleeves = true
					elif tkey == "Tuck_Lower_Cuff":
						has_tuck_cuff = true
					if garment.keys.has(tkey):
						var stval: float = snappedf(tval, 0.001)
						tucks[tkey] = stval
						own[tkey] = stval
			var tuck_id: String = "" if tucks.is_empty() else var_to_str(tucks)
			var over_legs: MeshInstance3D = null
			if slot == "LEGWEAR" and snug_bottom and _thighs_swell(weights) and not (worn.get("BOTTOM", []) as Array).is_empty():
				over_legs = worn["BOTTOM"][0] as MeshInstance3D
			var rim: float = -INF
			if slot == "LEGWEAR" or (slot == "BOTTOM" and has_tuck_cuff):
				if not rim_computed:
					cached_rim = _boot_rim(worn)
					rim_computed = true
				rim = cached_rim
			var over_name: String = _name_of(_source_of(over_legs)) if over_legs != null else ""
			var state: String = "%s|%s|%s|%s|%d|%s|%.3f" % [src_name, shape_id, below_id, tuck_id, 1 if has_tuck_sleeves else 0, over_name, rim]
			if String(mi.get_meta(STATE_META, "")) != state:
				if _fitted_cache.has(state):
					var cached_fit: Array = _fitted_cache[state] as Array
					_apply_cached(mi, cached_fit[0] as ArrayMesh, cached_fit[1] as PackedVector3Array)
					mi.set_meta(STATE_META, state)
				else:
					var now: PackedVector3Array = garment.pos if own.is_empty() else garment.shaped(own)
					var fitted: PackedVector3Array = now.duplicate()
					var g_rest: PackedVector3Array = garment.pos if tucks.is_empty() else (now if weights_empty else garment.shaped(tucks))
					var skin_cover: Cover = _cover_of(garment, g_rest, src_name, tuck_id, skin_mesh, skin_mesh.pos, skin_mesh.rest_normals(), skin_mesh.bounds, "skin", "", CLEARANCE)
					for lower: Dictionary in below:
						var lmesh: Welded = lower.mesh as Welded
						var under: Welded = lmesh.filled()
						var u_tuck_id: String = lower.tuck_id
						var cover_key: String = "%s|%s|%s|%s" % [src_name, tuck_id, lower.name, u_tuck_id]
						var over: Cover
						if _covers.has(cover_key):
							over = _covers[cover_key] as Cover
						else:
							var ud: Array = lmesh.filled_for_tuck(lower.tucks as Dictionary, u_tuck_id)
							over = _cover_of(garment, g_rest, src_name, tuck_id, under, ud[0] as PackedVector3Array, ud[1] as PackedVector3Array, ud[2] as AABB, lower.name, u_tuck_id, LAYER_CLEARANCE)
						if not over.vert.is_empty():
							_place(lower)
							_push_out(fitted, over, lower.at, lower.normals, INF)
					if not skin_cover.vert.is_empty():
						_push_out(fitted, skin_cover, body_now[0], body_now[1], TUCKED_CLEARANCE if has_tuck_sleeves else INF)
					if over_legs != null:
						var normals: PackedVector3Array = garment.rest_normals() if own.is_empty() else garment.normals(now)
						_draw_in(fitted, normals, garment, _weld(_source_of(over_legs), over_legs.skin, false))
					_stay_on_own_side(fitted, now)
					if rim > -1e10:
						for i: int in range(fitted.size()):
							if garment.pos[i].y < rim:
								fitted[i] = now[i]
					var applied: Array = _apply(mi, source, garment, now, fitted)
					if _fitted_cache.size() >= MAX_FITTED_STATES:
						_fitted_cache.erase(_fitted_cache.keys()[0])
					_fitted_cache[state] = applied
					mi.set_meta(STATE_META, state)
			below.append({"mesh": garment, "name": src_name, "node": mi, "own": own, "tucks": tucks, "tuck_id": tuck_id, "weights_empty": weights_empty})
			if rim > -1e10 or not over_name.is_empty() or has_tuck_sleeves:
				below_id += "%s:%s:%d:%s:%.3f;" % [src_name, tuck_id, 1 if has_tuck_sleeves else 0, over_name, rim]
			else:
				below_id += "%s:%s;" % [src_name, tuck_id]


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
	var mi: MeshInstance3D = lower.node
	var has_off: bool = mi.has_meta(&"body_fit_offsets")
	if bool(lower.get("weights_empty", false)) and not has_off:
		var ud: Array = garment.filled_for_tuck(lower.tucks as Dictionary, lower.tuck_id)
		lower["at"] = ud[0]
		lower["normals"] = ud[1]
		return
	var own: Dictionary = lower.own as Dictionary
	var now: PackedVector3Array = garment.pos.duplicate() if own.is_empty() else garment.shaped(own)
	if has_off:
		var offsets: PackedVector3Array = mi.get_meta(&"body_fit_offsets")
		for i: int in range(now.size()):
			now[i] += offsets[i]
	var normals: PackedVector3Array = garment.normals(now)
	var pair: Array = garment.between_pair(now, normals)
	lower["at"] = pair[0]
	lower["normals"] = pair[1]


## True when any lower-body morph actually swells the thighs.
static func _thighs_swell(weights: Dictionary) -> bool:
	for key: String in ["Body_Thigh_Fullness", "Body_Hip_Width", "Body_Glute_Volume", "Body_Fat_Mass", "Body_Muscle_Mass", "Body_Frame_Stocky"]:
		if float(weights.get(key, 0.0)) > 0.05:
			return true
	return false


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
			var horiz: Vector3 = Vector3(normals[v].x, 0.0, normals[v].z)
			var inward: Vector3 = -horiz.normalized() if horiz.length_squared() > 0.01 else Vector3(signf(p.x), 0.0, 0.0)
			verts[v] += inward * DRAWN_IN * clampf((p.y - hem - HEM_MARGIN) / HEM_MARGIN, 0.0, 1.0)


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


static func _weld(mesh: ArrayMesh, skin: Skin, is_body: bool = false) -> Welded:
	var id: String = _name_of(mesh)
	if _welded.has(id):
		return _welded[id]
	var out: Welded = Welded.new()
	var arm_flags: PackedByteArray = PackedByteArray()
	if skin != null:
		var n_binds: int = skin.get_bind_count()
		arm_flags.resize(n_binds)
		for bi: int in range(n_binds):
			var bone: String = skin.get_bind_name(bi)
			if bone.contains("Arm") or bone.contains("Hand") or bone.contains("Thumb") or bone.contains("Index") or bone.contains("Middle") or bone.contains("Ring") or bone.contains("Little"):
				arm_flags[bi] = 1
	var n_arm_flags: int = arm_flags.size()

	var kept_b: PackedInt32Array = PackedInt32Array()
	var kept_names: PackedStringArray = PackedStringArray()
	for b: int in range(mesh.get_blend_shape_count()):
		var sname: String = String(mesh.get_blend_shape_name(b))
		if _is_shape_key(sname) or sname in TUCKED_KEYS:
			kept_b.append(b)
			kept_names.append(sname)
	var n_kept: int = kept_b.size()
	var keys: Array[PackedVector3Array] = []
	for _k: int in range(n_kept):
		keys.append(PackedVector3Array())

	var absolute: bool = mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var number: Dictionary = {}
	var has_bounds: bool = false
	var b_lo: Vector3 = Vector3.ZERO
	var b_hi: Vector3 = Vector3.ZERO
	var min_arm: float = 1.0
	var max_arm: float = 0.0
	var raw_surfs: Array = _get_mesh_surfaces(mesh, is_body)
	var all_arr: Array = raw_surfs[0] as Array
	var all_bs: Array = raw_surfs[1] as Array

	for s: int in range(all_arr.size()):
		var arrays: Array = all_arr[s] as Array
		var shapes: Array = all_bs[s] as Array if n_kept > 0 else []
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var shares: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var n_verts: int = verts.size()
		var per_vert: int = bones.size() / maxi(1, n_verts)
		var ids: PackedInt32Array = PackedInt32Array()
		ids.resize(n_verts)
		var old_count: int = out.pos.size()
		var first_v: PackedInt32Array = PackedInt32Array()

		for v: int in range(n_verts):
			var p: Vector3 = verts[v]
			# vertices at one place that move alike are one
			var place: int = (roundi(p.x * 20000.0) + 131072) | ((roundi(p.y * 20000.0) + 131072) << 18) | ((roundi(p.z * 20000.0) + 131072) << 36)
			var wi: int = int(number.get(place, -1))
			if wi < 0:
				wi = out.pos.size()
				number[place] = wi
				out.pos.append(p)
				first_v.append(v)
				if not has_bounds:
					b_lo = p
					b_hi = p
					has_bounds = true
				else:
					b_lo = b_lo.min(p)
					b_hi = b_hi.max(p)
				var on_arm: float = 0.0
				var b0: int = v * per_vert
				for k: int in range(b0, b0 + per_vert):
					var bi: int = bones[k]
					if bi >= 0 and bi < n_arm_flags and arm_flags[bi] != 0:
						on_arm += shares[k]
				out.arm.append(on_arm)
				if on_arm < min_arm:
					min_arm = on_arm
				if on_arm > max_arm:
					max_arm = on_arm
			ids[v] = wi

		var new_count: int = out.pos.size()
		var added: int = new_count - old_count
		if added > 0 and n_kept > 0:
			for ki: int in range(n_kept):
				var shape: PackedVector3Array = (shapes[kept_b[ki]] as Array)[Mesh.ARRAY_VERTEX]
				var dst: PackedVector3Array = keys[ki]
				dst.resize(new_count)
				if absolute:
					for ai: int in range(added):
						var sv: int = first_v[ai]
						dst[old_count + ai] = shape[sv] - verts[sv]
				else:
					for ai: int in range(added):
						dst[old_count + ai] = shape[first_v[ai]]
				keys[ki] = dst

		out.ids.append(ids)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var old_t: int = out.tris.size()
		out.tris.resize(old_t + idx.size())
		for i: int in range(idx.size()):
			out.tris[old_t + i] = ids[idx[i]]

	out.min_arm = min_arm
	out.max_arm = max_arm
	out.bounds = AABB(b_lo, b_hi - b_lo) if has_bounds else AABB()
	for ki: int in range(n_kept):
		var d_arr: PackedVector3Array = keys[ki]
		var any_d: bool = false
		for d: Vector3 in d_arr:
			if d != Vector3.ZERO:
				any_d = true
				break
		if any_d:
			out.keys[kept_names[ki]] = d_arr
	_welded[id] = out
	return out


static func _soup_of(garment: Welded, garment_pos: PackedVector3Array, garment_name: String, g_tuck_id: String) -> GarmentSoup:
	var sid: String = "%s|%s" % [garment_name, g_tuck_id]
	if _soups.has(sid):
		return _soups[sid] as GarmentSoup
	var gs: GarmentSoup = GarmentSoup.new()
	var tris: PackedInt32Array = garment.tris
	var n_idx: int = tris.size()
	var n_tris: int = n_idx / 3
	var faces: PackedVector3Array = PackedVector3Array()
	faces.resize(n_idx)
	var tri_norm: PackedVector3Array = PackedVector3Array()
	tri_norm.resize(n_tris)
	var tri_arm: PackedFloat32Array = PackedFloat32Array()
	tri_arm.resize(n_tris)
	var g_arm: PackedFloat32Array = garment.arm

	var lo: Vector3 = garment_pos[0]
	var hi: Vector3 = lo
	for p: Vector3 in garment_pos:
		lo = lo.min(p)
		hi = hi.max(p)
	gs.bounds = AABB(lo, hi - lo).grow(REACH)

	for t: int in range(n_tris):
		var t3: int = t * 3
		var i0: int = tris[t3]
		var i1: int = tris[t3 + 1]
		var i2: int = tris[t3 + 2]
		var a: Vector3 = garment_pos[i0]
		var b: Vector3 = garment_pos[i1]
		var c: Vector3 = garment_pos[i2]
		faces[t3] = a * RAY_SCALE
		faces[t3 + 1] = b * RAY_SCALE
		faces[t3 + 2] = c * RAY_SCALE
		# Godot's front faces are clockwise: (c - a).cross(b - a) points outward
		tri_norm[t] = (c - a).cross(b - a).normalized()
		tri_arm[t] = (g_arm[i0] + g_arm[i1] + g_arm[i2]) / 3.0

	var soup: TriangleMesh = TriangleMesh.new()
	soup.create_from_faces(faces)
	gs.soup = soup
	gs.tri_norm = tri_norm
	gs.tri_arm = tri_arm
	if _soups.size() >= MAX_SOUPS:
		_soups.erase(_soups.keys()[0])
	_soups[sid] = gs
	return gs


static func _cover_chunk(
	start: int,
	stop: int,
	bounds: AABB,
	soup: TriangleMesh,
	tri_norm: PackedVector3Array,
	tri_arm: PackedFloat32Array,
	garment_pos: PackedVector3Array,
	tris: PackedInt32Array,
	under_pos: PackedVector3Array,
	under_normals: PackedVector3Array,
	u_arm: PackedFloat32Array,
	u_rest: PackedVector3Array,
	is_skin: bool,
	skip_arm: bool,
	skip_body: bool,
	clearance: float
) -> Array:
	var c_vert: PackedInt32Array = PackedInt32Array()
	var c_ia: PackedInt32Array = PackedInt32Array()
	var c_ib: PackedInt32Array = PackedInt32Array()
	var c_ic: PackedInt32Array = PackedInt32Array()
	var c_bary: PackedVector3Array = PackedVector3Array()
	var c_w2: PackedFloat32Array = PackedFloat32Array()
	var c_need: PackedFloat32Array = PackedFloat32Array()
	var c_ts: PackedFloat32Array = PackedFloat32Array()
	for v: int in range(start, stop):
		var p: Vector3 = under_pos[v]
		if not bounds.has_point(p):
			continue
		var ua: float = u_arm[v]
		if (skip_arm and ua > 0.6) or (skip_body and ua < 0.2):
			continue
		var n: Vector3 = under_normals[v]
		var p_s: Vector3 = p * RAY_SCALE
		# outward first: between her legs, something else lies just behind
		var hit: Dictionary = soup.intersect_segment(p_s, (p + n * REACH) * RAY_SCALE)
		var matched: bool = false
		var at: Vector3 = Vector3.ZERO
		var fi: int = -1
		if not hit.is_empty():
			at = (hit.position as Vector3) / RAY_SCALE
			fi = int(hit.face_index)
			var dot1: float = tri_norm[fi].dot(n)
			if dot1 >= 0.3:
				matched = true
			elif dot1 <= -0.3:
				# Ray may have entered a thin double-sided hem/cuff lining; step through up to LINING_MAX_M
				var hit2: Dictionary = soup.intersect_segment((at + n * 0.0002) * RAY_SCALE, (at + n * LINING_MAX_M) * RAY_SCALE)
				if not hit2.is_empty():
					var fi2: int = int(hit2.face_index)
					if tri_norm[fi2].dot(n) >= 0.3:
						at = (hit2.position as Vector3) / RAY_SCALE
						fi = fi2
						matched = true
		# a lower layer that sticks out of this one at neutral is left so
		if not matched and is_skin:
			var back_hit: Dictionary = soup.intersect_segment(p_s, (p - n * SUNK) * RAY_SCALE)
			if not back_hit.is_empty():
				var fi_b: int = int(back_hit.face_index)
				if tri_norm[fi_b].dot(n) >= 0.3:
					at = (back_hit.position as Vector3) / RAY_SCALE
					fi = fi_b
					matched = true
		if not matched:
			continue
		# an arm is not covered by the bodice it hangs beside, and a sleeve does not cover her side
		var over_arm: float = tri_arm[fi]
		if (ua > 0.6 and over_arm < 0.2) or (ua < 0.2 and over_arm > 0.6):
			continue
		var t: int = fi * 3
		var ia: int = tris[t]
		var ib: int = tris[t + 1]
		var ic: int = tris[t + 2]
		var a: Vector3 = garment_pos[ia]
		var v0: Vector3 = garment_pos[ib] - a
		var v1: Vector3 = garment_pos[ic] - a
		var v2: Vector3 = at - a
		var d00: float = v0.dot(v0)
		var d01: float = v0.dot(v1)
		var d11: float = v1.dot(v1)
		var d20: float = v2.dot(v0)
		var d21: float = v2.dot(v1)
		var den: float = d00 * d11 - d01 * d01
		var bary: Vector3
		if absf(den) < 1e-14:
			bary = Vector3(1.0, 0.0, 0.0)
		else:
			var bv: float = (d11 * d20 - d01 * d21) / den
			var bw: float = (d00 * d21 - d01 * d20) / den
			bary = Vector3(1.0 - bv - bw, bv, bw)
		c_vert.append(v)
		c_ia.append(ia)
		c_ib.append(ib)
		c_ic.append(ic)
		c_bary.append(bary)
		c_w2.append(maxf(bary.length_squared(), 0.34))
		c_need.append(minf(clearance, maxf((at - p).dot(n), MIN_NEED_M)))
		var rv: Vector3 = u_rest[v]
		c_ts.append(signf(rv.x) if (rv.y < CROTCH_Y and absf(rv.x) < INNER_THIGH) else 0.0)
	return [c_vert, c_ia, c_ib, c_ic, c_bary, c_w2, c_need, c_ts]


static func _cover_of(
	garment: Welded,
	garment_pos: PackedVector3Array,
	garment_name: String,
	g_tuck_id: String,
	under: Welded,
	under_pos: PackedVector3Array,
	under_normals: PackedVector3Array,
	under_bounds: AABB,
	under_name: String,
	u_tuck_id: String,
	clearance: float
) -> Cover:
	var id: String = "%s|%s|%s|%s" % [garment_name, g_tuck_id, under_name, u_tuck_id]
	if _covers.has(id):
		return _covers[id]
	var cover: Cover = Cover.new()
	var gs: GarmentSoup = _soup_of(garment, garment_pos, garment_name, g_tuck_id)
	var bounds: AABB = gs.bounds
	if under_bounds.size != Vector3.ZERO and not bounds.intersects(under_bounds):
		_covers[id] = cover
		return cover

	var soup: TriangleMesh = gs.soup
	var tri_norm: PackedVector3Array = gs.tri_norm
	var tri_arm: PackedFloat32Array = gs.tri_arm
	var is_skin: bool = under_name == "skin"
	var tris: PackedInt32Array = garment.tris
	var u_arm: PackedFloat32Array = under.arm
	var u_rest: PackedVector3Array = under.pos
	var skip_arm: bool = garment.max_arm < 0.2
	var skip_body: bool = garment.min_arm > 0.6
	var n_under: int = under_pos.size()
	var n_chunks: int = clampi(OS.get_processor_count(), 1, 16) if n_under >= 1024 else 1

	if n_chunks <= 1:
		var part: Array = _cover_chunk(0, n_under, bounds, soup, tri_norm, tri_arm, garment_pos, tris, under_pos, under_normals, u_arm, u_rest, is_skin, skip_arm, skip_body, clearance)
		cover.vert = part[0]
		cover.ia = part[1]
		cover.ib = part[2]
		cover.ic = part[3]
		cover.bary = part[4]
		cover.w2 = part[5]
		cover.need = part[6]
		cover.thigh_sign = part[7]
	else:
		var parts: Array = []
		parts.resize(n_chunks)
		var tid: int = WorkerThreadPool.add_group_task(func(ci: int) -> void:
			var s_i: int = (n_under * ci) / n_chunks
			var e_i: int = (n_under * (ci + 1)) / n_chunks
			parts[ci] = _cover_chunk(s_i, e_i, bounds, soup, tri_norm, tri_arm, garment_pos, tris, under_pos, under_normals, u_arm, u_rest, is_skin, skip_arm, skip_body, clearance)
		, n_chunks, -1, true)
		WorkerThreadPool.wait_for_group_task_completion(tid)
		for ci: int in range(n_chunks):
			var part: Array = parts[ci] as Array
			if (part[0] as PackedInt32Array).is_empty():
				continue
			cover.vert.append_array(part[0] as PackedInt32Array)
			cover.ia.append_array(part[1] as PackedInt32Array)
			cover.ib.append_array(part[2] as PackedInt32Array)
			cover.ic.append_array(part[3] as PackedInt32Array)
			cover.bary.append_array(part[4] as PackedVector3Array)
			cover.w2.append_array(part[5] as PackedFloat32Array)
			cover.need.append_array(part[6] as PackedFloat32Array)
			cover.thigh_sign.append_array(part[7] as PackedFloat32Array)

	_covers[id] = cover
	return cover


static func _push_out(verts: PackedVector3Array, cover: Cover, under: PackedVector3Array, normals: PackedVector3Array, most: float) -> void:
	var c_vert: PackedInt32Array = cover.vert
	var c_ia: PackedInt32Array = cover.ia
	var c_ib: PackedInt32Array = cover.ib
	var c_ic: PackedInt32Array = cover.ic
	var c_bary: PackedVector3Array = cover.bary
	var c_w2: PackedFloat32Array = cover.w2
	var c_need: PackedFloat32Array = cover.need
	var c_ts: PackedFloat32Array = cover.thigh_sign
	var count: int = c_vert.size()
	var clamp_need: bool = most < 1e6
	for _pass: int in range(PASSES):
		var moved: bool = false
		for i: int in range(count):
			var v: int = c_vert[i]
			var ts: float = c_ts[i]
			# where her thighs have run into each other nothing shows, and a push would carry the cloth into the other one
			if ts != 0.0 and under[v].x * ts < THIGHS_TOUCH:
				continue
			var ia: int = c_ia[i]
			var ib: int = c_ib[i]
			var ic: int = c_ic[i]
			var w: Vector3 = c_bary[i]
			var n: Vector3 = normals[v]
			var need: float = minf(c_need[i], most) if clamp_need else c_need[i]
			var short: float = need - (verts[ia] * w.x + verts[ib] * w.y + verts[ic] * w.z - under[v]).dot(n)
			# far behind is the other side of a fold, not a hole
			if short <= 0.0002 or short > MAX_PUSH:
				continue
			moved = true
			var push: Vector3 = n * (short / c_w2[i])
			verts[ia] += push * w.x
			verts[ib] += push * w.y
			verts[ic] += push * w.z
		if not moved:
			return


static func _apply_cached(mi: MeshInstance3D, mesh: ArrayMesh, offsets: PackedVector3Array) -> void:
	if offsets.is_empty():
		mi.remove_meta(&"body_fit_offsets")
	else:
		mi.set_meta(&"body_fit_offsets", offsets)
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


static func _apply(mi: MeshInstance3D, source: ArrayMesh, garment: Welded, before: PackedVector3Array, after: PackedVector3Array) -> Array:
	var offsets: PackedVector3Array = PackedVector3Array()
	offsets.resize(after.size())
	var changed: bool = false
	for i: int in range(after.size()):
		offsets[i] = after[i] - before[i]
		changed = changed or offsets[i].length_squared() > 1e-8
	var mesh: ArrayMesh = source
	var saved_offsets: PackedVector3Array = PackedVector3Array()
	if changed:
		mesh = _offset_mesh(source, garment, offsets)
		saved_offsets = offsets
	_apply_cached(mi, mesh, saved_offsets)
	return [mesh, saved_offsets]


static func _offset_mesh(source: ArrayMesh, garment: Welded, offsets: PackedVector3Array) -> ArrayMesh:
	var out: ArrayMesh = ArrayMesh.new()
	out.blend_shape_mode = source.blend_shape_mode
	for b: int in range(source.get_blend_shape_count()):
		out.add_blend_shape(source.get_blend_shape_name(b))
	var absolute: bool = source.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var kept: int = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	for shift: int in [Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT]:
		kept |= Mesh.ARRAY_FORMAT_CUSTOM_MASK << shift
	var raw_surfs: Array = _get_mesh_surfaces(source, false)
	var all_arr: Array = raw_surfs[0] as Array
	var all_bs: Array = raw_surfs[1] as Array
	for s: int in range(all_arr.size()):
		var arrays: Array = (all_arr[s] as Array).duplicate()
		var orig_shapes: Array = all_bs[s] as Array
		var ids: PackedInt32Array = garment.ids[s]
		var verts: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		var mv_idx: PackedInt32Array = PackedInt32Array()
		var mv_off: PackedVector3Array = PackedVector3Array()
		for v: int in range(verts.size()):
			var off: Vector3 = offsets[ids[v]]
			if off != Vector3.ZERO:
				verts[v] += off
				mv_idx.append(v)
				mv_off.append(off)
		arrays[Mesh.ARRAY_VERTEX] = verts
		var shapes: Array = orig_shapes
		if absolute and not mv_idx.is_empty():
			var n_mv: int = mv_idx.size()
			shapes = []
			shapes.resize(orig_shapes.size())
			for b: int in range(orig_shapes.size()):
				var sh: Array = (orig_shapes[b] as Array).duplicate()
				var moved: PackedVector3Array = (sh[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
				for k: int in range(n_mv):
					moved[mv_idx[k]] += mv_off[k]
				sh[Mesh.ARRAY_VERTEX] = moved
				shapes[b] = sh
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, {}, int(source.surface_get_format(s)) & kept)
		out.surface_set_material(s, source.surface_get_material(s))
		out.surface_set_name(s, source.surface_get_name(s))
	return out
