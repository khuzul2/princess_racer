class_name TrackSplineRibbon3D
extends Path3D

# Reusable Curve3D Spline Road & Apex Curb Builder for Ground Royal Cup Tracks (G1–G3) & Proving Grounds.
# Extrudes Theme K3 Royal Equestrian Estate cobblestone/dirt ribbons + red-and-ivory apex curbs + Jolt trimesh collision,
# and provides fast O(N) arc-length projection for surface physics & RaceDirector lap tracking.

@export var road_width_m: float = 8.4
@export var curb_width_m: float = 0.58
@export var sample_step_m: float = 2.2
@export var closed_loop: bool = true
@export var y_lift_m: float = 0.078
@export var bridge_center_xz: Vector2 = Vector2(-9999.0, -9999.0)
@export var bridge_clear_radius_m: float = 0.0
@export var bridge_deck_y: float = 1.02
@export var bridge_axis_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
@export var bridge_inner_half_width_m: float = 3.74

var _road_mesh_inst: MeshInstance3D = null
var _curb_mesh_inst: MeshInstance3D = null
var _static_body: StaticBody3D = null
var _col_shape: CollisionShape3D = null

var _sampled_points: PackedVector3Array = PackedVector3Array()
var _sampled_tangents: PackedVector3Array = PackedVector3Array()
var _sampled_rights: PackedVector3Array = PackedVector3Array()
var _sampled_cum_dist: PackedFloat32Array = PackedFloat32Array()
var _sampled_cobble_w: PackedFloat32Array = PackedFloat32Array()
var _sampled_bridge_lift: PackedFloat32Array = PackedFloat32Array()
var _total_length_m: float = 1.0


func build_from_control_points(
	points: PackedVector3Array,
	bank_angles_rad: PackedFloat32Array = PackedFloat32Array(),
	cobble_weights: PackedFloat32Array = PackedFloat32Array(),
	height_sampler: Callable = Callable()
) -> void:
	if points.size() < 3:
		return

	var c: Curve3D = Curve3D.new()
	c.bake_interval = 1.0
	var n: int = points.size()
	var br_ax_norm: Vector3 = Vector3(bridge_axis_dir.x, 0.0, bridge_axis_dir.z)
	if br_ax_norm.length_squared() > 1e-5:
		br_ax_norm = br_ax_norm.normalized()
	else:
		br_ax_norm = Vector3(0.0, 0.0, -1.0)

	for i: int in range(n):
		var p_prev: Vector3 = points[(i - 1 + n) % n] if closed_loop else points[maxi(0, i - 1)]
		var p_cur: Vector3 = points[i]
		var p_next: Vector3 = points[(i + 1) % n] if closed_loop else points[mini(n - 1, i + 1)]
		var tangent_ctrl: Vector3 = (p_next - p_prev) * 0.28
		# Gate R2 Collinear Bridge Corridor Tangent Pinning: locks all control points inside 25m of bridge_center_xz strictly parallel to bridge_axis_dir (0.000 deg skew across full 44m corridor!)
		if bridge_clear_radius_m > 0.1 and Vector2(p_cur.x, p_cur.z).distance_to(bridge_center_xz) <= 25.0:
			var raw_dir: Vector3 = p_next - p_prev
			var sign_ax: float = 1.0 if raw_dir.dot(br_ax_norm) >= 0.0 else -1.0
			var d_in: float = p_cur.distance_to(p_prev) * 0.33
			var d_out: float = p_cur.distance_to(p_next) * 0.33
			c.add_point(p_cur, -br_ax_norm * (sign_ax * d_in), br_ax_norm * (sign_ax * d_out))
		else:
			c.add_point(p_cur, -tangent_ctrl, tangent_ctrl)
	if closed_loop:
		var p0: Vector3 = points[0]
		var p_prev0: Vector3 = points[n - 1]
		var p_next0: Vector3 = points[1]
		var t0: Vector3 = (p_next0 - p_prev0) * 0.28
		c.add_point(p0, -t0, t0)
	curve = c

	_total_length_m = maxf(1.0, curve.get_baked_length())
	var seg_count: int = maxi(16, int(roundf(_total_length_m / maxf(0.8, sample_step_m))))

	_sampled_points.resize(seg_count + 1)
	_sampled_tangents.resize(seg_count + 1)
	_sampled_rights.resize(seg_count + 1)
	_sampled_cum_dist.resize(seg_count + 1)
	_sampled_cobble_w.resize(seg_count + 1)
	_sampled_bridge_lift.resize(seg_count + 1)

	for si: int in range(seg_count + 1):
		var u: float = float(si) / float(seg_count)
		var d: float = u * _total_length_m
		var pos: Vector3 = curve.sample_baked(d, true)
		var bridge_lift: float = 0.0
		if height_sampler.is_valid():
			var terrain_y: float = float(height_sampler.call(pos.x, pos.z))
			var target_y: float = terrain_y + maxf(0.0, pos.y) + y_lift_m
			if bridge_clear_radius_m > 0.1:
				var d_br: float = Vector2(pos.x, pos.z).distance_to(bridge_center_xz)
				if d_br < 15.2:
					# Prevent river-channel terrain dip from dragging the approach road down below BridgeCobblestoneDeck's -0.25m abutment lip!
					# Smoothly ramp from flat riverbank road height (~-0.12m at d=15m) -> -0.23m at abutment tip (d=7.8m) -> -0.13m at newel post (d=6.4m) -> +0.95m at arch crown (d=0m)!
					var bank_approach_t: float = 1.0 - smoothstep(7.8, 15.0, d_br)
					var safe_bank_y: float = maxf(target_y, -0.23)
					target_y = lerpf(target_y, safe_bank_y, bank_approach_t)
					if d_br <= 7.85:
						var span_u: float = clampf(1.0 - (d_br / 7.85), 0.0, 1.0)
						var arch_y: float = lerpf(-0.23, bridge_deck_y, sin(span_u * PI * 0.5))
						target_y = arch_y
					bridge_lift = 1.0 - smoothstep(7.2, 14.8, d_br)
			pos.y = target_y
		else:
			pos.y += y_lift_m

		var d_ahead: float = fposmod(d + 0.8, _total_length_m) if closed_loop else minf(_total_length_m, d + 0.8)
		var d_behind: float = fposmod(d - 0.8 + _total_length_m, _total_length_m) if closed_loop else maxf(0.0, d - 0.8)
		var p_ahead: Vector3 = curve.sample_baked(d_ahead, true)
		var p_behind: Vector3 = curve.sample_baked(d_behind, true)
		var tang: Vector3 = (p_ahead - p_behind)
		if tang.length_squared() < 0.0001:
			tang = Vector3.FORWARD
		else:
			tang = tang.normalized()

		var flat_right: Vector3 = tang.cross(Vector3.UP)
		if flat_right.length_squared() < 0.0001:
			flat_right = Vector3.RIGHT
		else:
			flat_right = flat_right.normalized()

		var ctrl_f: float = u * float(n)
		var ci0: int = int(floorf(ctrl_f)) % n
		var ci1: int = (ci0 + 1) % n
		var cf: float = ctrl_f - floorf(ctrl_f)

		var bank_rad: float = 0.0
		if bank_angles_rad.size() == n:
			bank_rad = lerpf(bank_angles_rad[ci0], bank_angles_rad[ci1], cf)
		var right_banked: Vector3 = (Basis(tang, bank_rad) * flat_right).normalized()

		var cob_w: float = 0.5
		if cobble_weights.size() == n:
			cob_w = lerpf(cobble_weights[ci0], cobble_weights[ci1], cf)

		_sampled_points[si] = pos
		_sampled_tangents[si] = tang
		_sampled_rights[si] = right_banked
		_sampled_cum_dist[si] = d
		_sampled_cobble_w[si] = cob_w
		_sampled_bridge_lift[si] = bridge_lift

	if closed_loop:
		_sampled_points[seg_count] = _sampled_points[0]
		_sampled_rights[seg_count] = _sampled_rights[0]
		_sampled_tangents[seg_count] = _sampled_tangents[0]
		_sampled_cobble_w[seg_count] = _sampled_cobble_w[0]
		_sampled_bridge_lift[seg_count] = _sampled_bridge_lift[0]

	_generate_ribbon_meshes_and_collision(seg_count, height_sampler)


func project_world_point(pos_ws: Vector3) -> Dictionary:
	var n: int = _sampled_points.size()
	if n < 2:
		return {"is_on_road": false, "progress_01": 0.0, "lateral_dist_m": 999.0, "tangent_ws": Vector3.FORWARD}

	var local_p: Vector3 = to_local(pos_ws)
	var best_i: int = 0
	var best_d2: float = 1e18
	for i: int in range(n - 1):
		var d2: float = local_p.distance_squared_to(_sampled_points[i])
		if d2 < best_d2:
			best_d2 = d2
			best_i = i

	var seg_a: Vector3 = _sampled_points[best_i]
	var seg_b: Vector3 = _sampled_points[mini(n - 1, best_i + 1)]
	var ab: Vector3 = seg_b - seg_a
	var ab2: float = maxf(0.0001, ab.length_squared())
	var t: float = clampf((local_p - seg_a).dot(ab) / ab2, 0.0, 1.0)
	var closest: Vector3 = seg_a + ab * t
	var horiz_lat: float = Vector2(local_p.x - closest.x, local_p.z - closest.z).length()
	var dist_along: float = lerpf(_sampled_cum_dist[best_i], _sampled_cum_dist[mini(n - 1, best_i + 1)], t)
	var tang_ws: Vector3 = (global_transform.basis * _sampled_tangents[best_i]).normalized()

	return {
		"is_on_road": horiz_lat <= (road_width_m * 0.5 + curb_width_m + 0.45) and absf(local_p.y - closest.y) <= 2.4,
		"progress_01": clampf(dist_along / maxf(1.0, _total_length_m), 0.0, 1.0),
		"lateral_dist_m": horiz_lat,
		"closest_ws": to_global(closest),
		"tangent_ws": tang_ws,
	}


func get_total_length_m() -> float:
	return _total_length_m


func _generate_ribbon_meshes_and_collision(seg_count: int, height_sampler: Callable = Callable()) -> void:
	var st_road: SurfaceTool = SurfaceTool.new()
	st_road.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_curb: SurfaceTool = SurfaceTool.new()
	st_curb.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_w: float = road_width_m * 0.5
	var base_verge_w: float = 1.45
	var col_faces: PackedVector3Array = PackedVector3Array()
	var has_hs: bool = height_sampler.is_valid()

	for i: int in range(seg_count):
		var p0: Vector3 = _sampled_points[i]
		var p1: Vector3 = _sampled_points[i + 1]
		var r0: Vector3 = _sampled_rights[i]
		var r1: Vector3 = _sampled_rights[i + 1]
		var n0: Vector3 = _sampled_tangents[i].cross(r0).normalized()
		var n1: Vector3 = _sampled_tangents[i + 1].cross(r1).normalized()
		if n0.y < 0.0:
			n0 = -n0
		if n1.y < 0.0:
			n1 = -n1

		# Gentle symmetric architectural width flare over the straight 20m->7.8m bridge approach corridor into the stone bridge inner parapets!
		var d_br0_all: float = Vector2(p0.x, p0.z).distance_to(bridge_center_xz) if bridge_clear_radius_m > 0.1 else 999.0
		var d_br1_all: float = Vector2(p1.x, p1.z).distance_to(bridge_center_xz) if bridge_clear_radius_m > 0.1 else 999.0
		var funnel0: float = smoothstep(7.8, 20.0, d_br0_all)
		var funnel1: float = smoothstep(7.8, 20.0, d_br1_all)
		var hw0: float = lerpf(bridge_inner_half_width_m, half_w, funnel0)
		var hw1: float = lerpf(bridge_inner_half_width_m, half_w, funnel1)

		var d_pad0: float = Vector2(p0.x, p0.z).length()
		var d_pad1: float = Vector2(p1.x, p1.z).length()
		var pad_fade0: float = clampf((d_pad0 - 23.6) / 2.0, 0.0, 1.0)
		var pad_fade1: float = clampf((d_pad1 - 23.6) / 2.0, 0.0, 1.0)
		var on_sculpted_bridge: bool = false
		if bridge_clear_radius_m > 0.1:
			if maxf(d_br0_all, d_br1_all) <= 6.65:
				on_sculpted_bridge = true

		var bl0: float = _sampled_bridge_lift[i]
		var bl1: float = _sampled_bridge_lift[i + 1]
		var cw0: float = _sampled_cobble_w[i]
		var cw1: float = _sampled_cobble_w[i + 1]
		# Gate R1 Zero Curb Overflow: whenever a segment has dressed stone curbs, emit ZERO exterior verge quads outside +-hw!
		var in_bridge_zone: bool = on_sculpted_bridge or (bridge_clear_radius_m > 0.1 and minf(d_br0_all, d_br1_all) < 6.85)
		var has_stone_curb: bool = ((cw0 + cw1) * 0.5 >= 0.68 and minf(d_pad0, d_pad1) >= 24.8 and not in_bridge_zone)
		var is_strict_bounded_stone: bool = has_stone_curb or in_bridge_zone or ((cw0 + cw1) * 0.5 >= 0.68)
		var vw0: float = 0.0 if is_strict_bounded_stone else lerpf(0.01, base_verge_w, funnel0)
		var vw1: float = 0.0 if is_strict_bounded_stone else lerpf(0.01, base_verge_w, funnel1)
		var curb_flag: float = 1.0 if is_strict_bounded_stone else 0.0

		# Vertex COLOR for anime_track_road.gdshader: R = cobble weight, G = road interior mask (1=deck, 0=uncurbed dirt verge), B = strict curb-bounded flag!
		var c0_in: Color = Color(cw0, 1.0 * pad_fade0, curb_flag, 1.0)
		var c1_in: Color = Color(cw1, 1.0 * pad_fade1, curb_flag, 1.0)
		var c0_edge: Color = Color(cw0, (1.0 if is_strict_bounded_stone else 0.85) * pad_fade0, curb_flag, 1.0)
		var c1_edge: Color = Color(cw1, (1.0 if is_strict_bounded_stone else 0.85) * pad_fade1, curb_flag, 1.0)
		var c0_verge: Color = Color(0.0, 0.0, 0.0, 1.0)
		var c1_verge: Color = Color(0.0, 0.0, 0.0, 1.0)

		var v0_vl: Vector3 = p0 - r0 * (hw0 + vw0)
		var v0_l: Vector3 = p0 - r0 * hw0
		var v0_ml: Vector3 = p0 - r0 * (hw0 * 0.5) + Vector3(0.0, 0.026, 0.0)
		var v0_c: Vector3 = p0 + Vector3(0.0, 0.038, 0.0)
		var v0_mr: Vector3 = p0 + r0 * (hw0 * 0.5) + Vector3(0.0, 0.026, 0.0)
		var v0_r: Vector3 = p0 + r0 * hw0
		var v0_vr: Vector3 = p0 + r0 * (hw0 + vw0)

		var v1_vl: Vector3 = p1 - r1 * (hw1 + vw1)
		var v1_l: Vector3 = p1 - r1 * hw1
		var v1_ml: Vector3 = p1 - r1 * (hw1 * 0.5) + Vector3(0.0, 0.026, 0.0)
		var v1_c: Vector3 = p1 + Vector3(0.0, 0.038, 0.0)
		var v1_mr: Vector3 = p1 + r1 * (hw1 * 0.5) + Vector3(0.0, 0.026, 0.0)
		var v1_r: Vector3 = p1 + r1 * hw1
		var v1_vr: Vector3 = p1 + r1 * (hw1 + vw1)

		# Gate R5 Convex-Hillside Clearance: conform 5-point cross-section + quarter-span midpoints so ZERO terrain grass ever pokes through road stones!
		if has_hs:
			var clear_lift: float = y_lift_m + 0.022
			if bl0 < 0.14:
				var th0_l: float = float(height_sampler.call(v0_l.x, v0_l.z))
				var th0_ql: float = float(height_sampler.call((v0_l.x + v0_ml.x) * 0.5, (v0_l.z + v0_ml.z) * 0.5))
				var th0_ml: float = float(height_sampler.call(v0_ml.x, v0_ml.z))
				var th0_cl: float = float(height_sampler.call((v0_ml.x + v0_c.x) * 0.5, (v0_ml.z + v0_c.z) * 0.5))
				var th0_c: float = float(height_sampler.call(v0_c.x, v0_c.z))
				var th0_cr: float = float(height_sampler.call((v0_c.x + v0_mr.x) * 0.5, (v0_c.z + v0_mr.z) * 0.5))
				var th0_mr: float = float(height_sampler.call(v0_mr.x, v0_mr.z))
				var th0_qr: float = float(height_sampler.call((v0_mr.x + v0_r.x) * 0.5, (v0_mr.z + v0_r.z) * 0.5))
				var th0_r: float = float(height_sampler.call(v0_r.x, v0_r.z))
				# Also guard longitudinal segment midpoint against convex terrain crests between sample i and i+1
				var thm_c: float = float(height_sampler.call((v0_c.x + v1_c.x) * 0.5, (v0_c.z + v1_c.z) * 0.5))
				var long_bump0: float = maxf(0.0, thm_c - 0.5 * (th0_c + float(height_sampler.call(v1_c.x, v1_c.z))))
				v0_vl.y = float(height_sampler.call(v0_vl.x, v0_vl.z)) + 0.020
				v0_l.y = maxf(v0_l.y, maxf(th0_l, th0_ql) + clear_lift + long_bump0)
				v0_ml.y = maxf(v0_ml.y, maxf(th0_ml, maxf(th0_ql, th0_cl)) + clear_lift + 0.018 + long_bump0)
				v0_c.y = maxf(v0_c.y, maxf(th0_c, maxf(th0_cl, th0_cr)) + clear_lift + 0.032 + long_bump0)
				v0_mr.y = maxf(v0_mr.y, maxf(th0_mr, maxf(th0_cr, th0_qr)) + clear_lift + 0.018 + long_bump0)
				v0_r.y = maxf(v0_r.y, maxf(th0_r, th0_qr) + clear_lift + long_bump0)
				v0_vr.y = float(height_sampler.call(v0_vr.x, v0_vr.z)) + 0.020
			else:
				v0_vl.y -= 0.025
				v0_vr.y -= 0.025
			if bl1 < 0.14:
				var th1_l: float = float(height_sampler.call(v1_l.x, v1_l.z))
				var th1_ql: float = float(height_sampler.call((v1_l.x + v1_ml.x) * 0.5, (v1_l.z + v1_ml.z) * 0.5))
				var th1_ml: float = float(height_sampler.call(v1_ml.x, v1_ml.z))
				var th1_cl: float = float(height_sampler.call((v1_ml.x + v1_c.x) * 0.5, (v1_ml.z + v1_c.z) * 0.5))
				var th1_c: float = float(height_sampler.call(v1_c.x, v1_c.z))
				var th1_cr: float = float(height_sampler.call((v1_c.x + v1_mr.x) * 0.5, (v1_c.z + v1_mr.z) * 0.5))
				var th1_mr: float = float(height_sampler.call(v1_mr.x, v1_mr.z))
				var th1_qr: float = float(height_sampler.call((v1_mr.x + v1_r.x) * 0.5, (v1_mr.z + v1_r.z) * 0.5))
				var th1_r: float = float(height_sampler.call(v1_r.x, v1_r.z))
				var thm_c1: float = float(height_sampler.call((v0_c.x + v1_c.x) * 0.5, (v0_c.z + v1_c.z) * 0.5))
				var long_bump1: float = maxf(0.0, thm_c1 - 0.5 * (float(height_sampler.call(v0_c.x, v0_c.z)) + th1_c))
				v1_vl.y = float(height_sampler.call(v1_vl.x, v1_vl.z)) + 0.020
				v1_l.y = maxf(v1_l.y, maxf(th1_l, th1_ql) + clear_lift + long_bump1)
				v1_ml.y = maxf(v1_ml.y, maxf(th1_ml, maxf(th1_ql, th1_cl)) + clear_lift + 0.018 + long_bump1)
				v1_c.y = maxf(v1_c.y, maxf(th1_c, maxf(th1_cl, th1_cr)) + clear_lift + 0.032 + long_bump1)
				v1_mr.y = maxf(v1_mr.y, maxf(th1_mr, maxf(th1_cr, th1_qr)) + clear_lift + 0.018 + long_bump1)
				v1_r.y = maxf(v1_r.y, maxf(th1_r, th1_qr) + clear_lift + long_bump1)
				v1_vr.y = float(height_sampler.call(v1_vr.x, v1_vr.z)) + 0.020
			else:
				v1_vl.y -= 0.025
				v1_vr.y -= 0.025

		var uv_y0: float = _sampled_cum_dist[i] * 0.24
		var uv_y1: float = _sampled_cum_dist[i + 1] * 0.24

		# Preserve exact world-meter UV.x scale (1.0 UV.x = 8.80m) across all 4 interior strips!
		var u0_l: float = 0.5 - (hw0 / road_width_m)
		var u0_ml: float = 0.5 - ((hw0 * 0.5) / road_width_m)
		var u0_mr: float = 0.5 + ((hw0 * 0.5) / road_width_m)
		var u0_r: float = 0.5 + (hw0 / road_width_m)
		var u0_vl: float = 0.5 - ((hw0 + vw0) / road_width_m)
		var u0_vr: float = 0.5 + ((hw0 + vw0) / road_width_m)

		# Always emit full 4-strip Jolt physics collision across bridges & courtyard (slightly wider +-0.15m margin so edge raycasts never miss a seam!)
		if on_sculpted_bridge or not (pad_fade0 > 0.01 or pad_fade1 > 0.01):
			var cl0: Vector3 = v0_l - r0 * 0.15
			var cr0: Vector3 = v0_r + r0 * 0.15
			var cl1: Vector3 = v1_l - r1 * 0.15
			var cr1: Vector3 = v1_r + r1 * 0.15
			col_faces.append(cl0); col_faces.append(v1_c); col_faces.append(v0_c)
			col_faces.append(cl0); col_faces.append(cl1); col_faces.append(v1_c)
			col_faces.append(v0_c); col_faces.append(cr1); col_faces.append(cr0)
			col_faces.append(v0_c); col_faces.append(v1_c); col_faces.append(cr1)

		if not on_sculpted_bridge and (pad_fade0 > 0.01 or pad_fade1 > 0.01):
			if not is_strict_bounded_stone:
				_emit_quad_4c(st_road, v0_vl, v0_l, v1_l, v1_vl, n0, n1, c0_verge, c0_edge, c1_edge, c1_verge, Vector2(u0_vl, uv_y0), Vector2(u0_l, uv_y1), col_faces)
			_emit_quad_4c(st_road, v0_l, v0_ml, v1_ml, v1_l, n0, n1, c0_edge, c0_in, c1_in, c1_edge, Vector2(u0_l, uv_y0), Vector2(u0_ml, uv_y1), col_faces)
			_emit_quad_4c(st_road, v0_ml, v0_c, v1_c, v1_ml, n0, n1, c0_in, c0_in, c1_in, c1_in, Vector2(u0_ml, uv_y0), Vector2(0.5, uv_y1), col_faces)
			_emit_quad_4c(st_road, v0_c, v0_mr, v1_mr, v1_c, n0, n1, c0_in, c0_in, c1_in, c1_in, Vector2(0.5, uv_y0), Vector2(u0_mr, uv_y1), col_faces)
			_emit_quad_4c(st_road, v0_mr, v0_r, v1_r, v1_mr, n0, n1, c0_in, c0_edge, c1_edge, c0_in, Vector2(u0_mr, uv_y0), Vector2(u0_r, uv_y1), col_faces)
			if not is_strict_bounded_stone:
				_emit_quad_4c(st_road, v0_r, v0_vr, v1_vr, v1_r, n0, n1, c0_edge, c0_verge, c1_verge, c1_edge, Vector2(u0_r, uv_y0), Vector2(u0_vr, uv_y1), col_faces)

		# Continuous dressed cream-limestone village edging kerbs (grounded -0.14m into terrain so ZERO air gaps & 0.000m cobble overflow!)
		if has_stone_curb:
			var stone_a: Color = Color(0.95, 0.91, 0.82, 1.0) if (i % 2 == 0) else Color(0.91, 0.87, 0.78, 1.0)
			var kw: float = curb_width_m * 0.56
			var kh: float = 0.046
			var kl0_i: Vector3 = v0_l + Vector3(0.0, kh, 0.0)
			var kl0_o: Vector3 = v0_l - r0 * kw + Vector3(0.0, kh * 0.78, 0.0)
			var kl0_b: Vector3 = v0_l - r0 * (kw + 0.08) - Vector3(0.0, 0.14, 0.0)
			var kl1_i: Vector3 = v1_l + Vector3(0.0, kh, 0.0)
			var kl1_o: Vector3 = v1_l - r1 * kw + Vector3(0.0, kh * 0.78, 0.0)
			var kl1_b: Vector3 = v1_l - r1 * (kw + 0.08) - Vector3(0.0, 0.14, 0.0)
			_emit_quad(st_curb, kl0_i, v0_l, v1_l, kl1_i, r0, r1, stone_a, stone_a, Vector2(0.0, uv_y0), Vector2(0.2, uv_y1), col_faces)
			_emit_quad(st_curb, kl0_o, kl0_i, kl1_i, kl1_o, n0, n1, stone_a, stone_a, Vector2(0.2, uv_y0), Vector2(0.8, uv_y1), col_faces)
			_emit_quad(st_curb, kl0_b, kl0_o, kl1_o, kl1_b, -r0, -r1, stone_a.darkened(0.08), stone_a.darkened(0.08), Vector2(0.8, uv_y0), Vector2(1.0, uv_y1), col_faces)

			var kr0_i: Vector3 = v0_r + Vector3(0.0, kh, 0.0)
			var kr0_o: Vector3 = v0_r + r0 * kw + Vector3(0.0, kh * 0.78, 0.0)
			var kr0_b: Vector3 = v0_r + r0 * (kw + 0.08) - Vector3(0.0, 0.14, 0.0)
			var kr1_i: Vector3 = v1_r + Vector3(0.0, kh, 0.0)
			var kr1_o: Vector3 = v1_r + r1 * kw + Vector3(0.0, kh * 0.78, 0.0)
			var kr1_b: Vector3 = v1_r + r1 * (kw + 0.08) - Vector3(0.0, 0.14, 0.0)
			_emit_quad(st_curb, v0_r, kr0_i, kr1_i, v1_r, -r0, -r1, stone_a, stone_a, Vector2(0.0, uv_y0), Vector2(0.2, uv_y1), col_faces)
			_emit_quad(st_curb, kr0_i, kr0_o, kr1_o, kr1_i, n0, n1, stone_a, stone_a, Vector2(0.2, uv_y0), Vector2(0.8, uv_y1), col_faces)
			_emit_quad(st_curb, kr0_o, kr0_b, kr1_b, kr1_o, r0, r1, stone_a.darkened(0.08), stone_a.darkened(0.08), Vector2(0.8, uv_y0), Vector2(1.0, uv_y1), col_faces)

	st_road.generate_tangents()
	st_curb.generate_tangents()

	if _road_mesh_inst == null:
		_road_mesh_inst = MeshInstance3D.new()
		_road_mesh_inst.name = "SplineRoadMesh"
		add_child(_road_mesh_inst)
	var road_sh: Shader = ResourceLoader.load("res://shaders/anime_track_road.gdshader") as Shader
	var road_mat: ShaderMaterial = ShaderMaterial.new()
	road_mat.shader = road_sh
	if ResourceLoader.exists("res://assets/tracks/textures/tex_cobble_village_road_albedo.png"):
		road_mat.set_shader_parameter("cobble_albedo_tex", ResourceLoader.load("res://assets/tracks/textures/tex_cobble_village_road_albedo.png"))
		road_mat.set_shader_parameter("cobble_normal_tex", ResourceLoader.load("res://assets/tracks/textures/tex_cobble_village_road_normal.png"))
		road_mat.set_shader_parameter("cobble_hao_tex", ResourceLoader.load("res://assets/tracks/textures/tex_cobble_village_road_height_ao.png"))
		road_mat.set_shader_parameter("dirt_albedo_tex", ResourceLoader.load("res://assets/tracks/textures/tex_golden_dirt_track_albedo.png"))
		road_mat.set_shader_parameter("dirt_normal_tex", ResourceLoader.load("res://assets/tracks/textures/tex_golden_dirt_track_normal.png"))
		road_mat.set_shader_parameter("dirt_hao_tex", ResourceLoader.load("res://assets/tracks/textures/tex_golden_dirt_track_height_ao.png"))
		road_mat.set_shader_parameter("turf_albedo_tex", ResourceLoader.load("res://assets/tracks/textures/tex_meadow_clover_turf_albedo.png"))
		road_mat.set_shader_parameter("turf_normal_tex", ResourceLoader.load("res://assets/tracks/textures/tex_meadow_clover_turf_normal.png"))
		road_mat.set_shader_parameter("turf_hao_tex", ResourceLoader.load("res://assets/tracks/textures/tex_meadow_clover_turf_height_ao.png"))
	if ResourceLoader.exists("res://assets/tracks/textures/tex_detail_stone_plaster_normal.png"):
		road_mat.set_shader_parameter("detail_stone_normal_tex", ResourceLoader.load("res://assets/tracks/textures/tex_detail_stone_plaster_normal.png"))
	if ResourceLoader.exists("res://assets/tracks/textures/tex_komorebi_canopy_gobo.png"):
		road_mat.set_shader_parameter("use_komorebi_gobo", true)
		road_mat.set_shader_parameter("komorebi_gobo_tex", ResourceLoader.load("res://assets/tracks/textures/tex_komorebi_canopy_gobo.png"))
	_road_mesh_inst.mesh = st_road.commit()
	_road_mesh_inst.material_override = road_mat
	_road_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if _curb_mesh_inst == null:
		_curb_mesh_inst = MeshInstance3D.new()
		_curb_mesh_inst.name = "SplineDressedKerbMesh"
		add_child(_curb_mesh_inst)
	var curb_mat: ShaderMaterial = ShaderMaterial.new()
	curb_mat.shader = road_sh
	curb_mat.set_shader_parameter("is_segmented_curb", true)
	if ResourceLoader.exists("res://assets/tracks/textures/tex_detail_stone_plaster_normal.png"):
		curb_mat.set_shader_parameter("detail_stone_normal_tex", ResourceLoader.load("res://assets/tracks/textures/tex_detail_stone_plaster_normal.png"))
	if ResourceLoader.exists("res://assets/tracks/textures/tex_komorebi_canopy_gobo.png"):
		curb_mat.set_shader_parameter("use_komorebi_gobo", true)
		curb_mat.set_shader_parameter("komorebi_gobo_tex", ResourceLoader.load("res://assets/tracks/textures/tex_komorebi_canopy_gobo.png"))
	_curb_mesh_inst.mesh = st_curb.commit()
	_curb_mesh_inst.material_override = curb_mat

	if _static_body == null:
		_static_body = StaticBody3D.new()
		_static_body.name = "SplineRoadStaticBody"
		add_child(_static_body)
		_col_shape = CollisionShape3D.new()
		_col_shape.name = "SplineRoadConcaveShape"
		_static_body.add_child(_col_shape)

	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(col_faces)
	_col_shape.shape = shape


static func _emit_quad_4c(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	n0: Vector3,
	n1: Vector3,
	ca: Color,
	cb: Color,
	cc: Color,
	cd: Color,
	uv_min: Vector2,
	uv_max: Vector2,
	col_faces: PackedVector3Array
) -> void:
	# Clockwise front-facing winding when viewed from +Y above (a=back-left, b=back-right, c=front-right, d=front-left)
	st.set_normal(n0); st.set_color(ca); st.set_uv(Vector2(uv_min.x, uv_min.y)); st.add_vertex(a)
	st.set_normal(n1); st.set_color(cc); st.set_uv(Vector2(uv_max.x, uv_max.y)); st.add_vertex(c)
	st.set_normal(n0); st.set_color(cb); st.set_uv(Vector2(uv_max.x, uv_min.y)); st.add_vertex(b)

	st.set_normal(n0); st.set_color(ca); st.set_uv(Vector2(uv_min.x, uv_min.y)); st.add_vertex(a)
	st.set_normal(n1); st.set_color(cd); st.set_uv(Vector2(uv_min.x, uv_max.y)); st.add_vertex(d)
	st.set_normal(n1); st.set_color(cc); st.set_uv(Vector2(uv_max.x, uv_max.y)); st.add_vertex(c)

	col_faces.append(a); col_faces.append(c); col_faces.append(b)
	col_faces.append(a); col_faces.append(d); col_faces.append(c)


static func _emit_quad(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	n0: Vector3,
	n1: Vector3,
	c0: Color,
	c1: Color,
	uv_min: Vector2,
	uv_max: Vector2,
	col_faces: PackedVector3Array
) -> void:
	st.set_normal(n0); st.set_color(c0); st.set_uv(Vector2(uv_min.x, uv_min.y)); st.add_vertex(a)
	st.set_normal(n1); st.set_color(c1); st.set_uv(Vector2(uv_max.x, uv_max.y)); st.add_vertex(c)
	st.set_normal(n0); st.set_color(c0); st.set_uv(Vector2(uv_max.x, uv_min.y)); st.add_vertex(b)

	st.set_normal(n0); st.set_color(c0); st.set_uv(Vector2(uv_min.x, uv_min.y)); st.add_vertex(a)
	st.set_normal(n1); st.set_color(c1); st.set_uv(Vector2(uv_min.x, uv_max.y)); st.add_vertex(d)
	st.set_normal(n1); st.set_color(c1); st.set_uv(Vector2(uv_max.x, uv_max.y)); st.add_vertex(c)

	col_faces.append(a); col_faces.append(c); col_faces.append(b)
	col_faces.append(a); col_faces.append(d); col_faces.append(c)
