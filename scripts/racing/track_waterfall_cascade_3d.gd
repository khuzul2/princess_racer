class_name TrackWaterfallCascade3D
extends Node3D

# A waterfall with its boulders, the foam on the pool and the mist above it, painted by painted_waterfall.gdshader.
# Down a hill it is one broad curtain that follows the drawn ground. Elsewhere two streams fall from the crest onto a
# shelf of rock, and three from there into the pool.

const WATERFALL_SHADER: String = "painted_waterfall.gdshader"

var in_front_m: float = 0.0 # so much farther in front of a hill, if this water meets another waterfall there
var _waterfall_mat: ShaderMaterial = null
var _sheet_mesh_inst: MeshInstance3D = null

const HILL_PLACES: int = 12 # across a stream, where the hill is measured
const HILL_STEP_M: float = 0.1
const FOOT_FADE_M: float = 0.5 # so far above the pool a stream that runs down a hill begins to fade out
const SPRING_M: float = 0.9 # so far behind its crest it comes out of the dark
const ROUND_M: float = 0.6 # over edges of the hill the water bends in a curve, about so far above and below them
var _hill: Callable = Callable() # the height of the ground at (x, z), if the water runs down over a hill
var _streams: int = 0


## How far in front of the crest the water runs down the hill: one line for each height, with some places across the stream.
func _front_of_hill(
	rel_crest: Vector3, fwd_dir: Vector3, right_dir: Vector3, lat: float, widths: PackedFloat32Array, heights: PackedFloat32Array
) -> Array[PackedFloat32Array]:
	var lines: Array[PackedFloat32Array] = []
	for r: int in heights.size():
		var line: PackedFloat32Array = PackedFloat32Array()
		line.resize(HILL_PLACES)
		lines.append(line)
	for i: int in HILL_PLACES:
		var hill: PackedFloat32Array = PackedFloat32Array()
		var ahead_m: float = -3.0
		for r: int in heights.size():
			var side: Vector3 = global_position + rel_crest + right_dir * (lat + (float(i) / (HILL_PLACES - 1) - 0.5) * widths[r])
			var high: float = _hill_over_pool(side + fwd_dir * (ahead_m - HILL_STEP_M))
			var low: float = _hill_over_pool(side + fwd_dir * ahead_m)
			while low > heights[r] and ahead_m < 16.0:
				ahead_m += HILL_STEP_M
				high = low
				low = _hill_over_pool(side + fwd_dir * ahead_m)
			hill.append(ahead_m - HILL_STEP_M * clampf((heights[r] - low) / maxf(high - low, 0.001), 0.0, 1.0)) # between the last two
		var curve: PackedFloat32Array = _smooth(hill, heights)
		var inside: PackedFloat32Array = PackedFloat32Array() # how deep in the hill the curve would run there or close by
		for r: int in heights.size():
			var deepest: float = 0.0
			for k: int in heights.size():
				if absf(heights[k] - heights[r]) < ROUND_M * 1.5:
					deepest = maxf(deepest, hill[k] - curve[k])
			inside.append(deepest)
		inside = _smooth(inside, heights)
		for r: int in heights.size(): # at the crest it still lies on the ground
			lines[r][i] = lerpf(hill[r], maxf(curve[r] + inside[r], hill[r]), smoothstep(0.0, 0.12, heights[0] - heights[r]))
	return lines


func _hill_over_pool(place: Vector3) -> float:
	return float(_hill.call(place.x, place.z)) - global_position.y


## The mean of the values around each height, near ones more than far ones.
func _smooth(values: PackedFloat32Array, heights: PackedFloat32Array) -> PackedFloat32Array:
	var smooth: PackedFloat32Array = PackedFloat32Array()
	for r: int in values.size():
		var total: float = 0.0
		var weights: float = 0.0
		for k: int in values.size():
			var away: float = (heights[k] - heights[r]) / ROUND_M
			if absf(away) < 2.5:
				var share: float = (heights[maxi(k - 1, 0)] - heights[mini(k + 1, heights.size() - 1)] + 0.001) * exp(-away * away)
				total += values[k] * share
				weights += share
		smooth.append(total / weights)
	return smooth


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
	var gap: float = 0.24 + in_front_m
	var stream_no: float = fmod(float(_streams) * 0.13, 1.0) # so that every stream is painted differently
	_streams += 1

	var eff_crest_y: float = maxf(1.5, rel_crest.y - crest_y_drop)
	var heights: PackedFloat32Array = PackedFloat32Array()
	var widths: PackedFloat32Array = PackedFloat32Array()
	for r: int in range(rows + 1):
		var v: float = float(r) / float(rows)
		# Smooth parabolic crest rollover curve + gravity acceleration + mid-cliff rock shelf deflection
		var lip_flat: float = (1.0 - pow(1.0 - clampf(v / 0.16, 0.0, 1.0), 2.2))
		var dv_shelf: float = (v - mid_shelf_v) / 0.10
		heights.append(eff_crest_y * (1.0 - pow(v, 1.52) * lip_flat) + exp(-(dv_shelf * dv_shelf)) * mid_shelf_out * 0.26 - 0.08 * v)
		widths.append(lerpf(top_w, bot_w, smoothstep(0.05, 0.95, v)))
	var hill: Array[PackedFloat32Array] = []
	if on_hill:
		hill = _front_of_hill(rel_crest, fwd_dir, right_dir, lat_offset_m, widths, heights)
	for r: int in range(rows + 1):
		var v: float = float(r) / float(rows)
		# Natural horizontal-to-vertical rollover lip at top 18% (tucks back into the rock gorge notch so ribbons NEVER look stuck flat onto a rock wall!)
		var lip_tuck: float = -pow(1.0 - clampf(v / 0.18, 0.0, 1.0), 2.0) * 0.95
		var upper_fall: float = smoothstep(0.0, mid_shelf_v, v) * (horiz_span * 0.44)
		var lower_fall: float = smoothstep(mid_shelf_v, 1.0, v) * (horiz_span * 0.56)
		var dv_shelf: float = (v - mid_shelf_v) / 0.10
		var shelf_step: float = exp(-(dv_shelf * dv_shelf)) * mid_shelf_out
		var fwd_t: float = lip_tuck + upper_fall + lower_fall + shelf_step
		if on_hill:
			fwd_t = shelf_step + lerpf(-0.15, gap, smoothstep(0.0, 0.10, v))

		var row_p: PackedVector3Array = PackedVector3Array()
		var row_n: PackedVector3Array = PackedVector3Array()
		var row_c: PackedColorArray = PackedColorArray()
		row_p.resize(cols + 1)
		row_n.resize(cols + 1)
		row_c.resize(cols + 1)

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
				out += lerpf(hill[r][place], hill[r][place + 1], u * (HILL_PLACES - 1) - place) - (SPRING_M if r == 0 else 0.0)
			var pt: Vector3 = rel_crest + fwd_dir * out
			pt.y = heights[r]
			pt += right_dir * (lat_offset_m + s_lat * widths[r] * 0.5)
			row_p[c] = pt

			var nrm: Vector3 = (fwd_dir * 0.90 + Vector3.UP * (0.28 + splash_boost * 0.25) + right_dir * (s_lat * 0.16)).normalized()
			row_n[c] = nrm
			row_c[c] = Color(0.0, 0.0, 0.0, stream_no)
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
	var col_boil: Color = Color(0.0, 1.0, 0.0, 1.0)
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


## Down a hill there is no shelf: one broad curtain runs in one go from the crest to the pool.
func _append_curtain_on_hill(
	st: SurfaceTool, rel_crest: Vector3, fwd_dir: Vector3, right_dir: Vector3, horiz_span: float, top_width_m: float, bottom_width_m: float
) -> void:
	var fade: float = FOOT_FADE_M / (1.52 * maxf(0.5, rel_crest.y)) # 1.52: how fast the water falls at the foot
	_say_to_shader((top_width_m + bottom_width_m) * 0.5, rel_crest.y, minf(0.12, fade))
	_append_ribbon_curtain(st, rel_crest, fwd_dir, right_dir, horiz_span, 0.0, top_width_m, bottom_width_m, 0.0, 0.45, 0.25, 32, 84)


## wide_m: how wide one stream is halfway down, high_m: how far it falls, foot_fade: share that fades out at its foot.
func _say_to_shader(wide_m: float, high_m: float, foot_fade: float) -> void:
	_waterfall_mat.set_shader_parameter("wide_m", wide_m)
	_waterfall_mat.set_shader_parameter("fall_s", sqrt(high_m / 4.9))
	_waterfall_mat.set_shader_parameter("foot_fade", foot_fade)


func _append_stepped_streams(
	st: SurfaceTool, rel_crest: Vector3, mid_origin: Vector3, fwd_dir: Vector3, right_dir: Vector3,
	horiz_span: float, sep: float, top_width_m: float, bottom_width_m: float
) -> void:
	# Option W1 Two-Stage Stepped Gorge Layout (matching Option W1 painting 1:1!):
	#   - Stage 1 (Upper Gorge -> Mid-Cliff Rock Shelf Pool, y = 100% -> 46%): 2 recessed upper streams cradled BELOW towering flanking & central cliff crags,
	#     breaking cleanly onto the mossy mid-cliff rock shelf pool!
	#   - Stage 2 (Mid-Cliff Shelf -> River Plunge Pool, y = 48% -> 0%): 3 rock-split lower streams spilling off the shelf around grounded lower splitter crags!
	_say_to_shader((top_width_m * 0.37 + bottom_width_m * 0.35) * 0.5, rel_crest.y * 0.5, 0.12)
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

	_waterfall_mat = PaintedLook.make(
		WATERFALL_SHADER, {"pace": cascade_speed * 0.25, "water_y": global_position.y, "down_a_hill": 1.0 if _hill.is_valid() else 0.0}
	)
	_waterfall_mat.render_priority = 0 # sorted by distance with the brook and the mist

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var sep: float = top_width_m * 0.42
	var mid_origin: Vector3 = Vector3(rel_crest.x, rel_crest.y * 0.46 + 0.08, rel_crest.z) + fwd_dir * (horiz_span * 0.46 * 0.94)
	if _hill.is_valid():
		_append_curtain_on_hill(st, rel_crest, fwd_dir, right_dir, horiz_span, top_width_m * 0.92, bottom_width_m * 0.82)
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
	_sheet_mesh_inst.sorting_offset = -30.0 if in_front_m == 0.0 else -20.0 # before the mist, and the one in front as the last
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
		# Seated strictly IN the turquoise river water (y = -0.38m) flanking left/right so ZERO boulders float in midair in front of white water AND central concentric plunge rings gleam openly!
		var boulder_placements: Array[Dictionary] = [
			{"model": 0, "pos": -right_dir * (bottom_width_m * 0.62) + fwd_dir * 0.65 + Vector3(0.0, -0.38, 0.0), "yaw": 35.0, "sc": Vector3(1.24, 0.96, 1.24)},
			{"model": 2, "pos": right_dir * (bottom_width_m * 0.62) + fwd_dir * 0.85 + Vector3(0.0, -0.38, 0.0), "yaw": 145.0, "sc": Vector3(1.20, 0.94, 1.20)},
		]
		for bp: Dictionary in boulder_placements:
			TrackKitBuilder.instantiate_glb_prop(
				self,
				TrackKitBuilder.RIVER_BOULDERS[int(bp["model"])],
				bp["pos"] as Vector3,
				Vector3(0.0, float(bp["yaw"]), 0.0),
				bp["sc"] as Vector3,
				0.0,
				false,
				true,
				340.0
			)
		if _hill.is_valid():
			_build_rising_plunge_mist(fwd_dir, bottom_width_m, drop_h)
			return # no shrubs and no ivy: there is no ledge that carries them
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


func _build_rising_plunge_mist(fwd_dir: Vector3, bottom_width_m: float, drop_h: float) -> void:
	var size: float = clampf(drop_h / 14.0, 0.5, 1.6)
	var puff: QuadMesh = QuadMesh.new()
	puff.size = Vector2(3.4, 2.5) * size
	puff.material = PaintedLook.make("painted_mist.gdshader", {"dense": 0.30 + 0.19 * size, "water_y": global_position.y})
	puff.material.render_priority = 0

	var mist: CPUParticles3D = CPUParticles3D.new()
	mist.name = "WaterfallPlungeMist"
	mist.mesh = puff
	mist.amount = 22
	mist.lifetime = 3.2
	mist.preprocess = 3.2
	mist.transform = Transform3D(Basis(Vector3.UP.cross(fwd_dir), Vector3.UP, fwd_dir), fwd_dir * 0.9 + Vector3.UP * 0.45 * size)
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(bottom_width_m * 0.34, 0.20 * size, 0.7 * size) # puffs beside the water would hang loose
	mist.direction = Vector3(0.0, 1.0, 0.8)
	mist.spread = 24.0
	mist.gravity = Vector3(0.0, 0.10, 0.0)
	mist.initial_velocity_min = 0.35 * size
	mist.initial_velocity_max = 1.10 * size
	mist.damping_min = 0.15
	mist.damping_max = 0.35
	mist.angle_min = -180.0
	mist.angle_max = 180.0
	mist.angular_velocity_min = -14.0
	mist.angular_velocity_max = 14.0
	mist.anim_offset_min = 0.0 # the shader takes this as the number of a puff
	mist.anim_offset_max = 1.0
	mist.scale_amount_min = 0.7
	mist.scale_amount_max = 1.3
	var swell: Curve = Curve.new()
	swell.add_point(Vector2(0.0, 0.45))
	swell.add_point(Vector2(1.0, 1.0))
	mist.scale_amount_curve = swell
	var fading: Gradient = Gradient.new()
	fading.offsets = PackedFloat32Array([0.0, 0.22, 0.60, 1.0])
	fading.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.0), Color.WHITE, Color(1.0, 1.0, 1.0, 0.6), Color(1.0, 1.0, 1.0, 0.0)])
	mist.color_ramp = fading
	mist.visibility_range_end = 260.0
	add_child(mist)
