class_name TrackWaterfallCascade3D
extends Node3D

# V6 Option W1 — Rock-Split Multi-Ribbon Studio Ghibli / Granblue Relink Cliffside Waterfall & Plunge Pool Kit Piece
# Reusable across Royal Proving Grounds (+22m High Eyrie Twin Cascade & North-Gorge Mill Waterfall) and Tracks G1-G3 / S1-S3.
#   - Replaces single bloated blue dome with 3 sheer, rock-split gravity-draped translucent water ribbons
#   - Dark wet mossy limestone divider boulders at crest lip, stepped mid-cliff rock shelf, and unobstructed rocky plunge pool
#   - Delicate alpha-eroded concentric plunge ripple lace + billowing sunlit rising anime spray mist!

const WATERFALL_SHADER_PATH: String = "res://shaders/anime_waterfall_cascade.gdshader"

var _waterfall_mat: ShaderMaterial = null
var _sheet_mesh_inst: MeshInstance3D = null
var _mist_particles: CPUParticles3D = null
var _mist_mat: StandardMaterial3D = null

const HILL_PLACES: int = 6 # across a stream, where the hill is measured
var _hill: Callable = Callable() # the height of the ground at (x, z), if the water runs down over a hill
var _streams: int = 0


## How far in front of the crest the hill is as low as y, at some places across a stream. before: the same for the row above.
func _hill_front(rel_crest: Vector3, fwd_dir: Vector3, right_dir: Vector3, lat: float, width: float, y: float, before: PackedFloat32Array) -> PackedFloat32Array:
	for i: int in HILL_PLACES:
		var side: Vector3 = global_position + rel_crest + right_dir * (lat + (float(i) / (HILL_PLACES - 1) - 0.5) * width)
		while before[i] < 16.0 and float(_hill.call(side.x + fwd_dir.x * before[i], side.z + fwd_dir.z * before[i])) > global_position.y + y:
			before[i] += 0.1
	return before


func _append_ribbon_curtain(
	st: SurfaceTool,
	rel_crest: Vector3,
	fwd_dir: Vector3,
	right_dir: Vector3,
	horiz_span: float,
	lat_offset_m: float,
	top_w: float,
	bot_w: float,
	crest_y_drop: float,
	mid_shelf_v: float,
	mid_shelf_out: float,
	cols: int = 20,
	rows: int = 42
) -> void:
	var grid_p: Array[PackedVector3Array] = []
	var grid_n: Array[PackedVector3Array] = []
	var grid_c: Array[PackedColorArray] = []

	var on_hill: bool = _hill.is_valid()
	var hill: PackedFloat32Array = PackedFloat32Array()
	hill.resize(HILL_PLACES)
	hill.fill(-3.0)
	var gap: float = 0.24 + 0.07 * float(_streams) # so that two streams that cross do not lie in the same plane
	_streams += 1

	var eff_crest_y: float = maxf(1.5, rel_crest.y - crest_y_drop)
	for r: int in range(rows + 1):
		var v: float = float(r) / float(rows)
		# Natural horizontal-to-vertical rollover lip at top 18% (tucks back into the rock gorge notch so ribbons NEVER look stuck flat onto a rock wall!)
		var lip_tuck: float = -pow(1.0 - clampf(v / 0.18, 0.0, 1.0), 2.0) * 0.95
		var upper_fall: float = smoothstep(0.0, mid_shelf_v, v) * (horiz_span * 0.44)
		var lower_fall: float = smoothstep(mid_shelf_v, 1.0, v) * (horiz_span * 0.56)
		var dv_shelf: float = (v - mid_shelf_v) / 0.10
		var shelf_step: float = exp(-(dv_shelf * dv_shelf)) * mid_shelf_out
		var fwd_t: float = lip_tuck + upper_fall + lower_fall + shelf_step

		# Smooth parabolic crest rollover curve + gravity acceleration + mid-cliff rock shelf deflection
		var lip_flat: float = (1.0 - pow(1.0 - clampf(v / 0.16, 0.0, 1.0), 2.2))
		var y_t: float = eff_crest_y * (1.0 - pow(v, 1.52) * lip_flat) + shelf_step * 0.26 - 0.08 * v
		var w_cur: float = lerpf(top_w, bot_w, smoothstep(0.05, 0.95, v))

		var row_p: PackedVector3Array = PackedVector3Array()
		var row_n: PackedVector3Array = PackedVector3Array()
		var row_c: PackedColorArray = PackedColorArray()
		row_p.resize(cols + 1)
		row_n.resize(cols + 1)
		row_c.resize(cols + 1)

		if on_hill:
			hill = _hill_front(rel_crest, fwd_dir, right_dir, lat_offset_m, w_cur, y_t, hill)
			fwd_t = shelf_step + lerpf(-0.15, gap, smoothstep(0.0, 0.10, v))

		var splash_boost: float = clampf(exp(-(dv_shelf * dv_shelf)) * 1.15, 0.0, 1.0)
		for c: int in range(cols + 1):
			var u: float = float(c) / float(cols)
			var s_lat: float = (u - 0.5) * 2.0
			# Gently recessed rock-channel trough (-0.18m center) + fine vertical liquid stream flutings (NO +1.6m convex dome!)
			var channel_cup: float = -(1.0 - s_lat * s_lat) * 0.16 + 0.22
			var fluting: float = sin(u * PI * 4.0 + v * 2.4) * 0.08 * (1.0 - absf(s_lat))
			var out: float = fwd_t + channel_cup + fluting
			if on_hill:
				var place: int = mini(int(u * (HILL_PLACES - 1)), HILL_PLACES - 2)
				out += lerpf(hill[place], hill[place + 1], u * (HILL_PLACES - 1) - place)
			var pt: Vector3 = rel_crest + fwd_dir * out
			pt.y = y_t
			pt += right_dir * (lat_offset_m + s_lat * w_cur * 0.5)
			row_p[c] = pt

			var nrm: Vector3 = (fwd_dir * 0.90 + Vector3.UP * (0.28 + splash_boost * 0.25) + right_dir * (s_lat * 0.16)).normalized()
			row_n[c] = nrm
			var edge_f: float = smoothstep(0.0, 0.22, u) * (1.0 - smoothstep(0.78, 1.0, u))
			row_c[c] = Color(edge_f, 0.0, splash_boost, 1.0)
		grid_p.append(row_p)
		grid_n.append(row_n)
		grid_c.append(row_c)

	for r: int in range(rows):
		var v0: float = float(r) / float(rows)
		var v1: float = float(r + 1) / float(rows)
		for c: int in range(cols):
			var u0: float = float(c) / float(cols)
			var u1: float = float(c + 1) / float(cols)
			var p00: Vector3 = grid_p[r][c]
			var p10: Vector3 = grid_p[r][c + 1]
			var p01: Vector3 = grid_p[r + 1][c]
			var p11: Vector3 = grid_p[r + 1][c + 1]
			st.set_color(grid_c[r][c]); st.set_normal(grid_n[r][c]); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_color(grid_c[r][c + 1]); st.set_normal(grid_n[r][c + 1]); st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_color(grid_c[r + 1][c + 1]); st.set_normal(grid_n[r + 1][c + 1]); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)

			st.set_color(grid_c[r][c]); st.set_normal(grid_n[r][c]); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_color(grid_c[r + 1][c + 1]); st.set_normal(grid_n[r + 1][c + 1]); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_color(grid_c[r + 1][c]); st.set_normal(grid_n[r + 1][c]); st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)


func _append_plunge_ripple_disc(
	st: SurfaceTool,
	center_local: Vector3,
	fwd_dir: Vector3,
	right_dir: Vector3,
	rx: float,
	rz: float
) -> void:
	var ring_segs: int = 48
	var rad_rings: int = 5
	var col_boil: Color = Color(1.0, 1.0, 0.0, 1.0)
	for ri: int in range(rad_rings):
		var f0: float = float(ri) / float(rad_rings)
		var f1: float = float(ri + 1) / float(rad_rings)
		for s: int in range(ring_segs):
			var a0: float = (float(s) / float(ring_segs)) * TAU
			var a1: float = (float(s + 1) / float(ring_segs)) * TAU
			var c0: float = cos(a0)
			var s0: float = sin(a0)
			var c1: float = cos(a1)
			var s1: float = sin(a1)
			var p00: Vector3 = center_local + right_dir * (c0 * rx * f0) + fwd_dir * (s0 * rz * f0) + Vector3(0.0, 0.025 * (1.0 - f0), 0.0)
			var p10: Vector3 = center_local + right_dir * (c1 * rx * f0) + fwd_dir * (s1 * rz * f0) + Vector3(0.0, 0.025 * (1.0 - f0), 0.0)
			var p11: Vector3 = center_local + right_dir * (c1 * rx * f1) + fwd_dir * (s1 * rz * f1) + Vector3(0.0, 0.025 * (1.0 - f1), 0.0)
			var p01: Vector3 = center_local + right_dir * (c0 * rx * f1) + fwd_dir * (s0 * rz * f1) + Vector3(0.0, 0.025 * (1.0 - f1), 0.0)
			var uv00: Vector2 = Vector2(0.5 + c0 * 0.5 * f0, 0.5 + s0 * 0.5 * f0)
			var uv10: Vector2 = Vector2(0.5 + c1 * 0.5 * f0, 0.5 + s1 * 0.5 * f0)
			var uv11: Vector2 = Vector2(0.5 + c1 * 0.5 * f1, 0.5 + s1 * 0.5 * f1)
			var uv01: Vector2 = Vector2(0.5 + c0 * 0.5 * f1, 0.5 + s0 * 0.5 * f1)
			st.set_color(col_boil); st.set_normal(Vector3.UP); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(col_boil); st.set_normal(Vector3.UP); st.set_uv(uv10); st.add_vertex(p10)
			st.set_color(col_boil); st.set_normal(Vector3.UP); st.set_uv(uv11); st.add_vertex(p11)
			st.set_color(col_boil); st.set_normal(Vector3.UP); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(col_boil); st.set_normal(Vector3.UP); st.set_uv(uv11); st.add_vertex(p11)
			st.set_color(col_boil); st.set_normal(Vector3.UP); st.set_uv(uv01); st.add_vertex(p01)


## Down a hill there is no shelf: each stream runs in one go from the crest to the pool.
func _append_streams_on_hill(
	st: SurfaceTool, rel_crest: Vector3, fwd_dir: Vector3, right_dir: Vector3, horiz_span: float, sep: float, top_width_m: float, bottom_width_m: float
) -> void:
	_waterfall_mat.set_shader_parameter("streaks_along", maxf(1.0, rel_crest.y / 11.0))
	for stream: Array in [ # beside the middle, width at the crest and at the pool, crest lower by, where it leaps over a ledge
		[-0.96, 0.40, 0.36, 0.0, 0.40],
		[-0.04, 0.36, 0.38, 0.15, 0.58],
		[0.93, 0.30, 0.30, 0.25, 0.33],
	]:
		_append_ribbon_curtain(
			st, rel_crest, fwd_dir, right_dir, horiz_span,
			sep * float(stream[0]), top_width_m * float(stream[1]), bottom_width_m * float(stream[2]),
			float(stream[3]), float(stream[4]), 0.25, 20, 84
		)


func _append_stepped_streams(
	st: SurfaceTool, rel_crest: Vector3, mid_origin: Vector3, fwd_dir: Vector3, right_dir: Vector3,
	horiz_span: float, sep: float, top_width_m: float, bottom_width_m: float
) -> void:
	# Option W1 Two-Stage Stepped Gorge Layout (matching Option W1 painting 1:1!):
	#   - Stage 1 (Upper Gorge -> Mid-Cliff Rock Shelf Pool, y = 100% -> 46%): 2 recessed upper streams cradled BELOW towering flanking & central cliff crags,
	#     breaking cleanly onto the mossy mid-cliff rock shelf pool!
	#   - Stage 2 (Mid-Cliff Shelf -> River Plunge Pool, y = 48% -> 0%): 3 rock-split lower streams spilling off the shelf around grounded lower splitter crags!
	var shelf_y: float = rel_crest.y * 0.46
	var shelf_fwd: float = horiz_span * 0.46
	var upper_crest_rel: Vector3 = Vector3(rel_crest.x, rel_crest.y - shelf_y, rel_crest.z)
	var st_upper: SurfaceTool = SurfaceTool.new()
	st_upper.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_ribbon_curtain(
		st_upper, upper_crest_rel, fwd_dir, right_dir, shelf_fwd,
		-sep * 0.88, top_width_m * 0.42, top_width_m * 0.48,
		0.0, 0.52, 0.22
	)
	_append_ribbon_curtain(
		st_upper, upper_crest_rel, fwd_dir, right_dir, shelf_fwd * 1.02,
		sep * 0.92, top_width_m * 0.32, top_width_m * 0.36,
		0.22, 0.50, 0.20
	)
	# Shift Stage 1 upper streams onto the mid-cliff shelf elevation (y = shelf_y) + frothy mid-shelf pool boil!
	var upper_arr: ArrayMesh = st_upper.commit()
	if upper_arr.get_surface_count() > 0:
		var mdt: MeshDataTool = MeshDataTool.new()
		if mdt.create_from_surface(upper_arr, 0) == OK:
			for fi_u: int in range(mdt.get_face_count()):
				for fv_i: int in range(3):
					var vi_u: int = mdt.get_face_vertex(fi_u, fv_i)
					st.set_color(mdt.get_vertex_color(vi_u))
					st.set_normal(mdt.get_vertex_normal(vi_u))
					st.set_uv(mdt.get_vertex_uv(vi_u))
					st.add_vertex(mdt.get_vertex(vi_u) + Vector3(0.0, shelf_y, 0.0))
	_append_plunge_ripple_disc(st, rel_crest + fwd_dir * (shelf_fwd * 0.92) + Vector3(0.0, -rel_crest.y + shelf_y + 0.06, 0.0), fwd_dir, right_dir, top_width_m * 0.62, 1.25)

	# Stage 2: 3 Lower Stepped Streams spilling off the mossy mid-cliff shelf around grounded lower splitter crags into the open river plunge pool!
	var rem_span: float = horiz_span - shelf_fwd * 0.88
	_append_ribbon_curtain(
		st, mid_origin, fwd_dir, right_dir, rem_span,
		-sep * 0.98, top_width_m * 0.36, bottom_width_m * 0.34,
		0.0, 0.48, 0.24
	)
	_append_ribbon_curtain(
		st, mid_origin, fwd_dir, right_dir, rem_span * 1.04,
		-sep * 0.04, top_width_m * 0.38, bottom_width_m * 0.40,
		0.08, 0.46, 0.28
	)
	_append_ribbon_curtain(
		st, mid_origin, fwd_dir, right_dir, rem_span * 0.98,
		sep * 0.94, top_width_m * 0.28, bottom_width_m * 0.30,
		0.14, 0.45, 0.22
	)


func build_cascade(
	crest_ws: Vector3,
	plunge_ws: Vector3,
	top_width_m: float = 8.5,
	bottom_width_m: float = 12.8,
	cascade_speed: float = 2.15,
	dress_boulders: bool = true,
	hill_height_at: Callable = Callable()
) -> void:
	global_position = Vector3(plunge_ws.x, plunge_ws.y, plunge_ws.z)
	_hill = hill_height_at
	var rel_crest: Vector3 = crest_ws - global_position
	var drop_h: float = maxf(2.0, rel_crest.y)
	var horiz_vec: Vector3 = Vector3(-rel_crest.x, 0.0, -rel_crest.z)
	var fwd_dir: Vector3 = horiz_vec.normalized() if horiz_vec.length_squared() > 0.01 else Vector3(0.0, 0.0, 1.0)
	var right_dir: Vector3 = Vector3.UP.cross(fwd_dir).normalized()
	var horiz_span: float = maxf(1.8, horiz_vec.length())

	var sh: Shader = ResourceLoader.load(WATERFALL_SHADER_PATH) as Shader
	_waterfall_mat = ShaderMaterial.new()
	_waterfall_mat.shader = sh
	_waterfall_mat.set_shader_parameter("cascade_speed", cascade_speed)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var sep: float = top_width_m * 0.42
	var mid_origin: Vector3 = Vector3(rel_crest.x, rel_crest.y * 0.46 + 0.08, rel_crest.z) + fwd_dir * (horiz_span * 0.46 * 0.94)
	if _hill.is_valid():
		_append_streams_on_hill(st, rel_crest, fwd_dir, right_dir, horiz_span, sep, top_width_m, bottom_width_m)
	else:
		_append_stepped_streams(st, rel_crest, mid_origin, fwd_dir, right_dir, horiz_span, sep, top_width_m, bottom_width_m)

	# Prominent concentric white anime plunge-pool ripple rings expanding forward across the open turquoise river!
	_append_plunge_ripple_disc(st, fwd_dir * 1.15 - right_dir * (sep * 0.36) + Vector3(0.0, 0.045, 0.0), fwd_dir, right_dir, bottom_width_m * 0.66, bottom_width_m * 0.58)
	_append_plunge_ripple_disc(st, fwd_dir * 1.45 + right_dir * (sep * 0.42) + Vector3(0.0, 0.045, 0.0), fwd_dir, right_dir, bottom_width_m * 0.56, bottom_width_m * 0.50)

	st.generate_tangents()
	var arr_mesh: ArrayMesh = st.commit()
	_sheet_mesh_inst = MeshInstance3D.new()
	_sheet_mesh_inst.name = "WaterfallCascadeSheet"
	_sheet_mesh_inst.mesh = arr_mesh
	_sheet_mesh_inst.material_override = _waterfall_mat
	_sheet_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet_mesh_inst.visibility_range_end = 420.0
	_sheet_mesh_inst.visibility_range_end_margin = 35.0
	_sheet_mesh_inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(_sheet_mesh_inst)

	# Option W1 Solid Grounded Cliff Architecture & Plunge Boulders:
	# Uses deep riverbed-grounded KIT_CLIFF_BUTTRESS_GLB for the stepped mid-cliff rock shelf & rock-split divider pillar (ZERO floating midair boulders!)
	if dress_boulders:
		if not _hill.is_valid() and ResourceLoader.exists(TrackKitBuilder.KIT_CLIFF_BUTTRESS_GLB):
			var shelf_sc_y: float = clampf(drop_h * 0.046, 0.32, 0.78)
			var shelf_sc_xz: float = clampf(bottom_width_m * 0.056, 0.30, 0.76)
			for butt_spec: Array in [
				# Towering central & flanking gorge crags rising +2.5m HIGHER than the upper waterfall crests so water spills from deep recessed stone notches (ZERO waterslide tube crests!)
				[rel_crest - fwd_dir * 0.45 + right_dir * (sep * 0.04), 8.0, Vector3(shelf_sc_xz * 0.48, shelf_sc_y * 1.30, shelf_sc_xz * 0.56), -1.55],
				[rel_crest - fwd_dir * 0.55 - right_dir * (bottom_width_m * 0.44), 64.0, Vector3(shelf_sc_xz * 0.60, shelf_sc_y * 1.36, shelf_sc_xz * 0.60), -1.55],
				[rel_crest - fwd_dir * 0.55 + right_dir * (bottom_width_m * 0.44), -52.0, Vector3(shelf_sc_xz * 0.60, shelf_sc_y * 1.32, shelf_sc_xz * 0.60), -1.55],
				# Prominent grounded mid-cliff sandstone rock shelf & two lower splitter crags rising cleanly above shelf_y (+3.5m) to physically support the mid-cliff shrubs & split the 3 lower streams!
				[mid_origin - right_dir * (sep * 0.54) + fwd_dir * 0.32, 32.0, Vector3(shelf_sc_xz * 0.42, shelf_sc_y * 0.82, shelf_sc_xz * 0.46), -1.55],
				[mid_origin + right_dir * (sep * 0.50) + fwd_dir * 0.32, -28.0, Vector3(shelf_sc_xz * 0.42, shelf_sc_y * 0.80, shelf_sc_xz * 0.46), -1.55],
				[mid_origin - right_dir * (bottom_width_m * 0.42) + fwd_dir * 0.22, 74.0, Vector3(shelf_sc_xz * 0.44, shelf_sc_y * 0.78, shelf_sc_xz * 0.44), -1.55],
			]:
				var bpos: Vector3 = butt_spec[0] as Vector3
				bpos.y = float(butt_spec[3])
				TrackKitBuilder.instantiate_glb_prop(
					self,
					TrackKitBuilder.KIT_CLIFF_BUTTRESS_GLB,
					bpos,
					Vector3(0.0, float(butt_spec[1]), 0.0),
					butt_spec[2] as Vector3,
					0.0,
					false,
					true,
					380.0
				)
		if ResourceLoader.exists(TrackKitBuilder.KIT_RIVER_BOULDERS_GLB):
			# Seated strictly IN the turquoise river water (y = -0.38m) flanking left/right so ZERO boulders float in midair in front of white water AND central concentric plunge rings gleam openly!
			var boulder_placements: Array[Dictionary] = [
				{"pos": -right_dir * (bottom_width_m * 0.62) + fwd_dir * 0.65 + Vector3(0.0, -0.38, 0.0), "yaw": 35.0, "sc": Vector3(1.24, 0.96, 1.24)},
				{"pos": right_dir * (bottom_width_m * 0.62) + fwd_dir * 0.85 + Vector3(0.0, -0.38, 0.0), "yaw": 145.0, "sc": Vector3(1.20, 0.94, 1.20)},
			]
			for bp: Dictionary in boulder_placements:
				TrackKitBuilder.instantiate_glb_prop(
					self,
					TrackKitBuilder.KIT_RIVER_BOULDERS_GLB,
					bp["pos"] as Vector3,
					Vector3(0.0, float(bp["yaw"]), 0.0),
					bp["sc"] as Vector3,
					0.0,
					false,
					true,
					340.0
				)
		if _hill.is_valid():
			_plant_rim(rel_crest, fwd_dir, right_dir, top_width_m)
			_build_rising_plunge_mist(fwd_dir, bottom_width_m, drop_h)
			return
		# Lush Studio Ghibli mossy cliff shrubs crowning BOTH the high gorge rim (+1.2m above water crests!) AND the stepped mid-cliff rock shelf!
		if ResourceLoader.exists(TrackKitBuilder.KIT_OAK_TREE_GLB):
			for shrub_spec: Array in [
				[rel_crest - right_dir * (top_width_m * 0.62) - fwd_dir * 0.35 + Vector3(0.0, -0.35, 0.0), 18.0, Vector3(0.58, 0.42, 0.58)],
				[rel_crest + right_dir * (sep * 0.04) - fwd_dir * 0.20 + Vector3(0.0, -0.45, 0.0), 94.0, Vector3(0.50, 0.38, 0.50)],
				[rel_crest + right_dir * (top_width_m * 0.62) - fwd_dir * 0.35 + Vector3(0.0, -0.40, 0.0), -42.0, Vector3(0.56, 0.40, 0.56)],
				# Mid-cliff rock shelf 3D emerald moss & fern cushions!
				[mid_origin - right_dir * (sep * 0.52) + fwd_dir * 0.25 + Vector3(0.0, -1.05, 0.0), 52.0, Vector3(0.36, 0.26, 0.36)],
				[mid_origin + right_dir * (sep * 0.48) + fwd_dir * 0.25 + Vector3(0.0, -1.05, 0.0), -64.0, Vector3(0.36, 0.26, 0.36)],
			]:
				TrackKitBuilder.instantiate_glb_prop(
					self,
					TrackKitBuilder.KIT_OAK_TREE_GLB,
					shrub_spec[0] as Vector3,
					Vector3(0.0, float(shrub_spec[1]), 0.0),
					shrub_spec[2] as Vector3,
					0.0,
					false,
					false,
					320.0
				)
		if ResourceLoader.exists(TrackKitBuilder.TEX_CANOPY_ATLAS):
			var vine_mat: ShaderMaterial = TrackKitBuilder.get_pergola_wisteria_garland_material()
			var v_st: SurfaceTool = SurfaceTool.new()
			v_st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for v_anchor: Vector3 in [
				rel_crest - right_dir * (top_width_m * 0.56) + fwd_dir * 0.55 + Vector3(0.0, -0.45, 0.0),
				rel_crest + right_dir * (sep * 0.08) + fwd_dir * 0.92 + Vector3(0.0, -0.55, 0.0),
				rel_crest + right_dir * (top_width_m * 0.56) + fwd_dir * 0.52 + Vector3(0.0, -0.55, 0.0),
				mid_origin - right_dir * (bottom_width_m * 0.46) + fwd_dir * 0.52 + Vector3(0.0, -0.25, 0.0),
				mid_origin + right_dir * (sep * 0.45) + fwd_dir * 0.65 + Vector3(0.0, -0.20, 0.0),
			]:
				var vw: float = 1.15
				var vh: float = 2.05
				var tl: Vector3 = v_anchor - right_dir * vw
				var tr: Vector3 = v_anchor + right_dir * vw
				var bl: Vector3 = tl - Vector3(0.0, vh, 0.0) + fwd_dir * 0.25
				var br: Vector3 = tr - Vector3(0.0, vh, 0.0) + fwd_dir * 0.25
				v_st.set_normal(fwd_dir); v_st.set_uv(Vector2(0.0, 0.0)); v_st.add_vertex(tl)
				v_st.set_normal(fwd_dir); v_st.set_uv(Vector2(1.0, 0.0)); v_st.add_vertex(tr)
				v_st.set_normal(fwd_dir); v_st.set_uv(Vector2(1.0, 1.0)); v_st.add_vertex(br)
				v_st.set_normal(fwd_dir); v_st.set_uv(Vector2(0.0, 0.0)); v_st.add_vertex(tl)
				v_st.set_normal(fwd_dir); v_st.set_uv(Vector2(1.0, 1.0)); v_st.add_vertex(br)
				v_st.set_normal(fwd_dir); v_st.set_uv(Vector2(0.0, 1.0)); v_st.add_vertex(bl)
			v_st.generate_tangents()
			var vine_mi: MeshInstance3D = MeshInstance3D.new()
			vine_mi.name = "WaterfallCliffDrapingVines"
			vine_mi.mesh = v_st.commit()
			vine_mi.material_override = vine_mat
			vine_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vine_mi.visibility_range_end = 220.0
			add_child(vine_mi)

	_build_rising_plunge_mist(fwd_dir, bottom_width_m, drop_h)


## Two bushes beside the crest, as far back as the ground is level enough to stand on
func _plant_rim(rel_crest: Vector3, fwd_dir: Vector3, right_dir: Vector3, top_width_m: float) -> void:
	for side: float in [-1.0, 1.0]:
		var at: Vector3 = rel_crest + right_dir * (side * top_width_m * 0.74)
		for _step: int in 30:
			at.y = _ground_at(at)
			if at.y - _ground_at(at + fwd_dir) < 0.35:
				break
			at -= fwd_dir * 0.2
		var bush: Node3D = TrackKitBuilder.instantiate_glb_prop(
			self, TrackKitBuilder.KIT_OAK_TREE_GLB, at - Vector3(0.0, 0.12, 0.0), Vector3(0.0, 18.0 + 60.0 * side, 0.0), Vector3(0.56, 0.41, 0.56), 0.0, false, false, 320.0
		)
		if bush != null:
			bush.set_meta(&"on_ground", true)


func _ground_at(at: Vector3) -> float:
	return float(_hill.call(global_position.x + at.x, global_position.z + at.z)) - global_position.y


func _build_rising_plunge_mist(fwd_dir: Vector3, bottom_width_m: float, drop_h: float) -> void:
	var img: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y: int in range(64):
		var dy: float = (float(y) / 63.0) * 2.0 - 1.0
		for x: int in range(64):
			var dx: float = (float(x) / 63.0) * 2.0 - 1.0
			var r2: float = dx * dx + dy * dy
			var a: float = pow(maxf(0.0, 1.0 - r2), 2.1)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	var mist_tex: ImageTexture = ImageTexture.create_from_image(img)

	_mist_mat = StandardMaterial3D.new()
	_mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mist_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mist_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mist_mat.billboard_keep_scale = true
	_mist_mat.vertex_color_use_as_albedo = true
	_mist_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mist_mat.proximity_fade_enabled = true
	_mist_mat.proximity_fade_distance = 3.1
	_mist_mat.albedo_texture = mist_tex
	_mist_mat.albedo_color = Color(0.95, 0.99, 1.0, 0.16)

	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2(2.65, 1.95)
	qm.material = _mist_mat

	_mist_particles = CPUParticles3D.new()
	_mist_particles.name = "WaterfallPlungeMist"
	_mist_particles.mesh = qm
	_mist_particles.amount = 24
	_mist_particles.lifetime = 2.6
	_mist_particles.preprocess = 1.4
	_mist_particles.position = fwd_dir * 0.95 + Vector3(0.0, 0.65, 0.0)
	_mist_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_mist_particles.emission_box_extents = Vector3(bottom_width_m * 0.48, 0.75, bottom_width_m * 0.34)
	_mist_particles.direction = Vector3(fwd_dir.x * 0.40, 1.0, fwd_dir.z * 0.40).normalized()
	_mist_particles.spread = 38.0
	_mist_particles.gravity = Vector3(0.0, 0.22, 0.0)
	_mist_particles.initial_velocity_min = 0.65
	_mist_particles.initial_velocity_max = minf(2.2, 0.95 + drop_h * 0.04)
	_mist_particles.damping_min = 0.35
	_mist_particles.damping_max = 0.65
	_mist_particles.scale_amount_min = 0.85
	_mist_particles.scale_amount_max = 1.75

	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.24, 0.68, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.88),
		Color(0.96, 0.99, 1.0, 0.46),
		Color(0.94, 0.98, 1.0, 0.0),
	])
	_mist_particles.color_ramp = grad
	_mist_particles.visibility_range_end = 260.0
	_mist_particles.visibility_range_end_margin = 30.0
	_mist_particles.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(_mist_particles)


func apply_atmosphere_tint(sky_horizon: Color, is_twilight: bool) -> void:
	if _mist_mat != null:
		var m_col: Color = sky_horizon.lerp(Color.WHITE, 0.74) if not is_twilight else sky_horizon.lerp(Color(0.76, 0.84, 1.0, 1.0), 0.45)
		_mist_mat.albedo_color = Color(m_col.r, m_col.g, m_col.b, 0.16 if is_twilight else 0.24)
	if _waterfall_mat != null:
		var f_col: Color = Color(0.68, 0.78, 0.96, 1.0) if is_twilight else Color(0.97, 0.99, 1.00, 1.0)
		_waterfall_mat.set_shader_parameter("foam_ivory_color", f_col)
