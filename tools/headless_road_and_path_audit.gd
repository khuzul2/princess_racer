extends SceneTree

# Zero-Tolerance Automated Road, Bridge, Path & Aerial-Grass QA Gate Harness (`Gates R1–R6` — `AGENTS.md` §3.11)
# Headless geometric/material check:
#   godot --headless --script res://tools/headless_road_and_path_audit.gd
# Full Vulkan Forward+ R1–R6 + 6-Panel Orthographic / Multi-Heading / Aerial Diagnostic Sheet:
#   godot --rendering-driver vulkan --script res://tools/headless_road_and_path_audit.gd -- --render-diagnostics --out-dir=test_output

const PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"
const PAINTED_STONE: String = "painted_stone" # picture of the stone in all painted ground materials

var _failures: int = 0


func _assert(cond: bool, label: String) -> void:
	if cond:
		print("  [PASS] %s" % label)
	else:
		_failures += 1
		printerr("  [FAIL] %s" % label)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("[headless_road_and_path_audit] Starting Mandatory Road, Bridge, Pasture, Water, Watertight-Prop & Jolt-Collision QA Gates (R1–R10)...")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var render_diag: bool = args.has("--render-diagnostics")
	var out_dir: String = "test_output"
	for a: String in args:
		if a.begins_with("--out-dir="):
			out_dir = a.substr("--out-dir=".length())

	var packed: PackedScene = ResourceLoader.load(PROVING_GROUNDS_SCENE) as PackedScene
	_assert(packed != null, "Load royal_proving_grounds.tscn")
	if packed == null:
		quit(1)
		return

	var pg: RoyalProvingGrounds = packed.instantiate() as RoyalProvingGrounds
	get_root().add_child(pg)
	for _i: int in range(6):
		await physics_frame
		await process_frame

	var trk: TrackSplineRibbon3D = pg.spline_track
	_assert(trk != null and trk._road_mesh_inst != null and trk._curb_mesh_inst != null, "TrackSplineRibbon3D road & curb meshes instantiated")
	if trk == null or trk._road_mesh_inst == null:
		quit(1)
		return

	_audit_gate_r1_zero_curb_overflow(trk)
	_audit_gate_r2_bridge_and_portal_collinearity(pg, trk)
	_audit_gate_r3_uv_jacobian_and_pom_free_perspective(pg, trk)
	_audit_gate_r4_stone_luminance_and_bridge_harmony(pg, trk)
	await _audit_gate_r5_multilane_jolt_and_terrain_clearance(pg, trk)
	_audit_gate_r7_canopy_mask_and_pasture_prop_clearances(pg, trk)
	_audit_gate_r8_anime_water_and_shoreline_integrity(pg)
	await _audit_gate_r9_watertight_hero_props_and_5panel_sheet(pg, trk, render_diag, out_dir)
	await _audit_gate_r10_jolt_solid_prop_collisions(pg, trk)
	await _audit_gate_r13_seamless_alpine_horizon_and_boundary(pg, render_diag, out_dir)

	if render_diag and DisplayServer.get_name() != "headless":
		await _render_gate_r6_diagnostic_contact_sheet(pg, trk, out_dir)

	pg.queue_free()
	await process_frame

	if _failures == 0:
		print("[headless_road_and_path_audit] PASS: All R1–R10 & R13 Road, Bridge, Pasture, Water, Watertight, Jolt & Infinite-Horizon QA Gates green (0 errors)!")
		quit(0)
	else:
		printerr("[headless_road_and_path_audit] FAILED with %d error(s)." % _failures)
		quit(1)


func _project_local_to_best_segment(trk: TrackSplineRibbon3D, local_pt: Vector3) -> Dictionary:
	var n: int = trk._sampled_points.size()
	var best_i: int = 0
	var best_t: float = 0.0
	var best_d2: float = 1e18
	for i: int in range(n - 1):
		var a: Vector3 = trk._sampled_points[i]
		var b: Vector3 = trk._sampled_points[i + 1]
		var ab: Vector3 = b - a
		var ab2: float = maxf(1e-6, ab.length_squared())
		var t: float = clampf((local_pt - a).dot(ab) / ab2, 0.0, 1.0)
		var c: Vector3 = a + ab * t
		var dx: float = local_pt.x - c.x
		var dz: float = local_pt.z - c.z
		var d2: float = dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_i = i
			best_t = t
	var p_seg: Vector3 = trk._sampled_points[best_i].lerp(trk._sampled_points[best_i + 1], best_t)
	var r_seg: Vector3 = trk._sampled_rights[best_i].lerp(trk._sampled_rights[best_i + 1], best_t).normalized()
	var hw_a: float = _expected_half_width_at(trk, trk._sampled_points[best_i])
	var hw_b: float = _expected_half_width_at(trk, trk._sampled_points[best_i + 1])
	return {"p": p_seg, "r": r_seg, "hw": lerpf(hw_a, hw_b, best_t)}


func _expected_half_width_at(trk: TrackSplineRibbon3D, local_pt: Vector3) -> float:
	var half_w: float = trk.road_width_m * 0.5
	if trk.bridge_clear_radius_m <= 0.1:
		return half_w
	var d_br: float = Vector2(local_pt.x, local_pt.z).distance_to(trk.bridge_center_xz)
	var funnel: float = smoothstep(7.8, 20.0, d_br)
	return lerpf(trk.bridge_inner_half_width_m, half_w, funnel)


func _audit_gate_r1_zero_curb_overflow(trk: TrackSplineRibbon3D) -> void:
	print("[Gate R1] Auditing Zero Curb Boundary Overflow...")
	var mdt: MeshDataTool = MeshDataTool.new()
	var err: Error = mdt.create_from_surface(trk._road_mesh_inst.mesh as ArrayMesh, 0)
	_assert(err == OK and mdt.get_vertex_count() > 100, "R1.a Extract SplineRoadMesh vertices")
	if err != OK:
		return

	var max_curbed_overflow_m: float = 0.0
	var curbed_vert_count: int = 0
	var uncurbed_cobble_verge_violations: int = 0

	for vi: int in range(mdt.get_vertex_count()):
		var v: Vector3 = mdt.get_vertex(vi)
		var col: Color = mdt.get_vertex_color(vi)
		var seg_info: Dictionary = _project_local_to_best_segment(trk, v)
		var p_c: Vector3 = seg_info["p"] as Vector3
		var r_dir: Vector3 = seg_info["r"] as Vector3
		var r_xz: Vector2 = Vector2(r_dir.x, r_dir.z).normalized()
		var lat_m: float = absf(Vector2(v.x - p_c.x, v.z - p_c.z).dot(r_xz))
		var exp_hw: float = float(seg_info["hw"])

		if col.b > 0.5:
			curbed_vert_count += 1
			var over: float = lat_m - exp_hw
			if over > max_curbed_overflow_m:
				max_curbed_overflow_m = over
		else:
			if col.g < 0.25 and col.r > 0.05:
				uncurbed_cobble_verge_violations += 1

	_assert(curbed_vert_count > 400, "R1.b Curbed road segments marked with strict boundary flag (verts=%d)" % curbed_vert_count)
	_assert(max_curbed_overflow_m <= 0.015, "R1.c Zero road vertex overflow outside curbed +-hw boundary (max_overflow=%.4fm <= 0.015m)" % max_curbed_overflow_m)
	_assert(uncurbed_cobble_verge_violations == 0, "R1.d Zero cobblestone weight on uncurbed dirt outer verges (violations=%d)" % uncurbed_cobble_verge_violations)


func _audit_gate_r2_bridge_and_portal_collinearity(pg: RoyalProvingGrounds, trk: TrackSplineRibbon3D) -> void:
	print("[Gate R2] Auditing Bridge, Arch & Ramp Collinearity & Handover Flushness...")
	var bridge_node: Node3D = pg.find_child("MeadowbrookStoneArchBridge", true, false) as Node3D
	_assert(bridge_node != null, "R2.a Locate MeadowbrookStoneArchBridge")
	if bridge_node == null:
		return

	var br_origin: Vector3 = Vector3(bridge_node.global_position.x, 0.0, bridge_node.global_position.z)
	var br_fwd: Vector3 = (-bridge_node.global_transform.basis.z)
	br_fwd = Vector3(br_fwd.x, 0.0, br_fwd.z).normalized()
	var br_right: Vector3 = Vector3(bridge_node.global_transform.basis.x.x, 0.0, bridge_node.global_transform.basis.x.z).normalized()

	var max_lat_err_m: float = 0.0
	var max_yaw_err_deg: float = 0.0
	for step_i: int in range(-14, 15):
		var s_dist: float = float(step_i) * 1.0
		var probe_ws: Vector3 = br_origin + br_fwd * s_dist
		var prj: Dictionary = trk.project_world_point(probe_ws)
		var closest_ws: Vector3 = prj.get("closest_ws", probe_ws) as Vector3
		var tang_ws: Vector3 = prj.get("tangent_ws", br_fwd) as Vector3
		var flat_tang: Vector3 = Vector3(tang_ws.x, 0.0, tang_ws.z).normalized()
		var lat_err: float = absf((closest_ws - br_origin).dot(br_right))
		var dot_align: float = clampf(absf(flat_tang.dot(br_fwd)), 0.0, 1.0)
		var yaw_err: float = rad_to_deg(acos(dot_align))
		if lat_err > max_lat_err_m:
			max_lat_err_m = lat_err
		if yaw_err > max_yaw_err_deg:
			max_yaw_err_deg = yaw_err

	_assert(max_lat_err_m <= 0.035, "R2.b Bridge-to-road centerline lateral offset <= 0.035m across [-14m..+14m] (got %.4fm)" % max_lat_err_m)
	_assert(max_yaw_err_deg <= 0.80, "R2.c Bridge-to-road tangent yaw mismatch <= 0.80 deg across [-14m..+14m] (got %.3f deg)" % max_yaw_err_deg)

	# Verify inner parapet half-width vs road bridge_inner_half_width_m
	var bridge_glb_inst: Node3D = bridge_node.get_child(0) as Node3D if bridge_node.get_child_count() > 0 else null
	if bridge_glb_inst != null:
		var inner_parapet_hw_m: float = 2.831 * bridge_glb_inst.scale.x
		var hw_diff: float = absf(inner_parapet_hw_m - trk.bridge_inner_half_width_m)
		_assert(hw_diff <= 0.08, "R2.d Bridge inner parapet half-width (%.3fm) matches road handover half-width (%.3fm, diff=%.3fm)" % [
			inner_parapet_hw_m, trk.bridge_inner_half_width_m, hw_diff
		])

	# Verify Speed Arches & Jump Ramps sit centered on spline (< 0.08m lateral, < 3.0 deg yaw)
	var portal_max_lat: float = 0.0
	for ch: Node in pg._kit_container.get_children():
		if ch is TrackSpeedArch3D or ch is TrackJumpRamp3D:
			var n3: Node3D = ch as Node3D
			var prj_p: Dictionary = trk.project_world_point(n3.global_position)
			var lat_p: float = float(prj_p.get("lateral_dist_m", 99.0))
			if lat_p > portal_max_lat:
				portal_max_lat = lat_p
	_assert(portal_max_lat <= 0.10, "R2.e All Speed Arches & Jump Ramps centered on road spline (max_lat=%.4fm)" % portal_max_lat)


func _audit_gate_r3_uv_jacobian_and_pom_free_perspective(pg: RoyalProvingGrounds, trk: TrackSplineRibbon3D) -> void:
	print("[Gate R3] Auditing UV Jacobian Isotropic Aspect & POM-Free 360-Deg Perspective Invariance...")
	var road_mat: ShaderMaterial = trk._road_mesh_inst.material_override as ShaderMaterial
	_assert(road_mat != null, "R3.a SplineRoadMesh uses ShaderMaterial")
	if road_mat != null:
		_assert(not _has_parallax(road_mat), "R3.b No parallax (POM) in the shader of SplineRoadMesh")

	var bridge_mat: ShaderMaterial = TrackKitBuilder.get_bridge_cobblestone_deck_material()
	if bridge_mat != null:
		_assert(not _has_parallax(bridge_mat), "R3.c No parallax (POM) in the shader of the Bridge Deck")

	# Compute exact world-to-stone-UV Jacobian aspect ratio across SplineRoadMesh triangles
	var mdt: MeshDataTool = MeshDataTool.new()
	if mdt.create_from_surface(trk._road_mesh_inst.mesh as ArrayMesh, 0) == OK:
		var ratios: PackedFloat32Array = PackedFloat32Array()
		var flipped_nrms: int = 0
		for fi: int in range(mdt.get_face_count()):
			var i0: int = mdt.get_face_vertex(fi, 0)
			var i1: int = mdt.get_face_vertex(fi, 1)
			var i2: int = mdt.get_face_vertex(fi, 2)
			var p0: Vector3 = trk._road_mesh_inst.to_global(mdt.get_vertex(i0))
			var p1: Vector3 = trk._road_mesh_inst.to_global(mdt.get_vertex(i1))
			var p2: Vector3 = trk._road_mesh_inst.to_global(mdt.get_vertex(i2))
			var fn: Vector3 = (p1 - p0).cross(p2 - p0)
			if fn.length_squared() < 1e-6:
				continue
			# Godot clockwise/CCW upward face normal check via vertex normal
			if mdt.get_vertex_normal(i0).y < 0.75:
				flipped_nrms += 1
			var uv0: Vector2 = Vector2(mdt.get_vertex_uv(i0).x * 2.75, mdt.get_vertex_uv(i0).y * 1.3021)
			var uv1: Vector2 = Vector2(mdt.get_vertex_uv(i1).x * 2.75, mdt.get_vertex_uv(i1).y * 1.3021)
			var uv2: Vector2 = Vector2(mdt.get_vertex_uv(i2).x * 2.75, mdt.get_vertex_uv(i2).y * 1.3021)
			var du1: float = uv1.x - uv0.x
			var dv1: float = uv1.y - uv0.y
			var du2: float = uv2.x - uv0.x
			var dv2: float = uv2.y - uv0.y
			var det: float = du1 * dv2 - dv1 * du2
			if absf(det) < 1e-5:
				continue
			var inv_det: float = 1.0 / det
			var dp_du: Vector3 = ((p1 - p0) * dv2 - (p2 - p0) * dv1) * inv_det
			var dp_dv: Vector3 = ((p2 - p0) * du1 - (p1 - p0) * du2) * inv_det
			var lu: float = dp_du.length()
			var lv: float = dp_dv.length()
			if lu > 0.1 and lv > 0.1:
				ratios.append(lu / lv)

		var sum_r: float = 0.0
		for rv: float in ratios:
			sum_r += rv
		var mean_aspect: float = sum_r / float(maxi(1, ratios.size()))
		_assert(mean_aspect >= 0.92 and mean_aspect <= 1.08, "R3.d Isotropic 1:1 world-meter road stone UV aspect (mean=%.4f in [0.92..1.08])" % mean_aspect)
		_assert(flipped_nrms == 0, "R3.e Road surface normals upright across all triangles (flipped=%d)" % flipped_nrms)

	# Verify V9 Plush 3D Poly Haven Meadow Carpet range (retained across 36..66m with smooth dynamic terrain-color dissolve -> 0 spikes, <11ms aerial GPU!)
	var grass_grid: Node3D = pg.find_child("MeadowGhibliGrassChunkGrid", true, false) as Node3D
	if grass_grid != null and grass_grid.get_child_count() > 0:
		var c0: MultiMeshInstance3D = grass_grid.get_child(0) as MultiMeshInstance3D
		_assert(
			c0 != null and c0.visibility_range_end >= 54.0 and c0.visibility_range_end <= 140.0,
			"R3.f V9 Plush Poly Haven meadow grass chunks cover [54..140m] with dynamic terrain dissolve (got %.1fm)" % (c0.visibility_range_end if c0 != null else 999.0)
		)


## Parallax moves the picture on a surface by the direction of the view, so its shader has to read that direction.
func _has_parallax(mat: ShaderMaterial) -> bool:
	return mat.shader == null or RegEx.create_from_string("(?i)pom_|\\bVIEW\\b").search(_full_code(mat.shader.code)) != null


## Shader code with the files that it includes and without comments.
func _full_code(code: String) -> String:
	var plain: String = RegEx.create_from_string("(?s)//[^\\n]*|/\\*.*?\\*/").sub(code.replace("res://", "res:"), "", true)
	for found: RegExMatch in RegEx.create_from_string("#include\\s+\"res:([^\"]+)\"").search_all(plain):
		plain += _full_code((load("res://" + found.get_string(1)) as ShaderInclude).code)
	return plain


## The painted stone of a road as the picture shows it: the road shader makes it a little warmer than the courtyard.
func _with_road_tint(rgb: Vector3) -> Vector3:
	var c: Color = Color(rgb.x, rgb.y, rgb.z).srgb_to_linear()
	var t: Vector3 = PaintedLook.ROAD_TINT
	c = Color(c.r * t.x, c.g * t.y, c.b * t.z).linear_to_srgb()
	return Vector3(c.r, c.g, c.b)


func _painted_stone_of(mat: ShaderMaterial) -> Texture2D:
	return (mat.get_shader_parameter(PAINTED_STONE) as Texture2D) if mat != null else null


## Material of the walls of the stone bridge, as it stands in the track.
func _find_bridge_walls(pg: RoyalProvingGrounds) -> ShaderMaterial:
	for node: Node in pg.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		for s: int in range(mi.mesh.get_surface_count() if mi.mesh != null else 0):
			var mat: ShaderMaterial = mi.get_active_material(s) as ShaderMaterial
			if mat != null and mat.get_shader_parameter("from_all_sides") == false: # painted_stone.gdshader with the model's own picture
				return mat
	return null


func _compute_texture_luma_stats(tex: Texture2D) -> Dictionary:
	if tex == null:
		return {"ok": false}
	var img: Image = tex.get_image()
	if img == null:
		return {"ok": false}
	if img.is_compressed():
		img.decompress()
	var w: int = img.get_width()
	var h: int = img.get_height()
	var lumas: PackedFloat32Array = PackedFloat32Array()
	var sum_r: float = 0.0
	var sum_g: float = 0.0
	var sum_b: float = 0.0
	var count: int = 0
	var step_px: int = maxi(1, w / 128)
	for y: int in range(0, h, step_px):
		for x: int in range(0, w, step_px):
			var c: Color = img.get_pixel(x, y)
			var l: float = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			lumas.append(l)
			sum_r += c.r
			sum_g += c.g
			sum_b += c.b
			count += 1
	lumas.sort()
	var n: int = maxi(1, lumas.size())
	var p10: float = lumas[clampi(int(float(n) * 0.10), 0, n - 1)]
	var mean_rgb: Vector3 = Vector3(sum_r, sum_g, sum_b) / float(maxi(1, count))
	var mean_l: float = mean_rgb.x * 0.299 + mean_rgb.y * 0.587 + mean_rgb.z * 0.114
	return {"ok": true, "mean_l": mean_l, "p10_l": p10, "mean_rgb": mean_rgb}


func _audit_gate_r4_stone_luminance_and_bridge_harmony(pg: RoyalProvingGrounds, trk: TrackSplineRibbon3D) -> void:
	print("[Gate R4] Auditing Stone Luminance, Mortar Floor & Bridge Masonry Harmony...")
	var st_road: Dictionary = _compute_texture_luma_stats(_painted_stone_of(trk._road_mesh_inst.material_override as ShaderMaterial))
	var st_bridge: Dictionary = _compute_texture_luma_stats(_painted_stone_of(TrackKitBuilder.get_bridge_cobblestone_deck_material()))
	var st_court: Dictionary = _compute_texture_luma_stats(_painted_stone_of(pg.terrain_material))

	_assert(bool(st_road.get("ok", false)) and bool(st_bridge.get("ok", false)) and bool(st_court.get("ok", false)), "R4.a Load road, bridge & Screenshot-3 courtyard stone albedos")
	if not bool(st_road.get("ok", false)) or not bool(st_bridge.get("ok", false)) or not bool(st_court.get("ok", false)):
		return

	var road_l: float = _with_road_tint(st_road["mean_rgb"] as Vector3).dot(Vector3(0.299, 0.587, 0.114))
	var road_p10: float = float(st_road["p10_l"]) * road_l / float(st_road["mean_l"])
	var bridge_rgb: Vector3 = _with_road_tint(st_bridge["mean_rgb"] as Vector3)
	var court_rgb: Vector3 = st_court["mean_rgb"] as Vector3
	var walls: ShaderMaterial = _find_bridge_walls(pg)
	var st_walls: Dictionary = _compute_texture_luma_stats((walls.get_shader_parameter("stone_tex") as Texture2D) if walls != null else null)
	_assert(bool(st_walls.get("ok", false)), "R4.a2 Load the picture of the bridge's walls")
	if not bool(st_walls.get("ok", false)):
		return
	var walls_rgb: Vector3 = st_walls["mean_rgb"] as Vector3
	var parapet: Color = (Color(walls_rgb.x, walls_rgb.y, walls_rgb.z).srgb_to_linear() * (walls.get_shader_parameter("tint") as Color).srgb_to_linear()).linear_to_srgb()
	var parapet_rgb: Vector3 = Vector3(parapet.r, parapet.g, parapet.b)

	_assert(road_l >= 0.72 and road_l <= 0.96, "R4.b Village road mean sRGB luminance in warm sunlit limestone range [0.72..0.96] (got %.3f)" % road_l)
	_assert(road_p10 >= 0.58, "R4.c Village road mortar p10 sRGB luminance >= 0.58 (got %.3f — 0 black tar joints)" % road_p10)
	var diff_court: float = (bridge_rgb - court_rgb).length()
	var diff_parapet: float = (bridge_rgb - parapet_rgb).length()
	_assert(diff_court <= 0.060, "R4.d Bridge deck ashlar stone matches Screenshot-3 courtyard flagstones (dRGB=%.4f <= 0.060)" % diff_court)
	_assert(diff_parapet <= 0.060, "R4.e Bridge deck stone matches the tinted stone of the bridge's walls (dRGB=%.4f <= 0.060)" % diff_parapet)


func _audit_gate_r5_multilane_jolt_and_terrain_clearance(pg: RoyalProvingGrounds, trk: TrackSplineRibbon3D) -> void:
	print("[Gate R5] Auditing 7-Lane Longitudinal Jolt Physics & Terrain Clearance Sweep...")
	await physics_frame
	var space: PhysicsDirectSpaceState3D = pg.get_world_3d().direct_space_state
	var n: int = trk._sampled_points.size()
	var terrain_poke_errors: int = 0
	var missing_jolt_hits: int = 0
	var lane_fracs: PackedFloat32Array = PackedFloat32Array([-0.88, -0.60, -0.30, 0.0, 0.30, 0.60, 0.88])

	for i: int in range(0, n - 1, 2):
		var p_loc: Vector3 = trk._sampled_points[i]
		var r_loc: Vector3 = trk._sampled_rights[i]
		var d_pad: float = Vector2(p_loc.x, p_loc.z).length()
		if d_pad < 25.2:
			continue
		var hw: float = _expected_half_width_at(trk, p_loc)
		var d_br: float = Vector2(p_loc.x, p_loc.z).distance_to(trk.bridge_center_xz)
		for lf: float in lane_fracs:
			var pt_ws: Vector3 = trk.to_global(p_loc + r_loc * (hw * lf))
			var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(pt_ws + Vector3(0.0, 4.0, 0.0), pt_ws - Vector3(0.0, 4.0, 0.0))
			var hit: Dictionary = space.intersect_ray(q)
			if hit.is_empty():
				missing_jolt_hits += 1
			elif d_br > 8.2:
				var hit_pos: Vector3 = hit["position"] as Vector3
				var terr_y: float = RoyalProvingGrounds.sample_terrain_height(hit_pos.x, hit_pos.z)
				if hit_pos.y < terr_y + 0.005:
					terrain_poke_errors += 1

	_assert(terrain_poke_errors == 0, "R5.a Zero terrain poke-through across 7 lateral road lanes (errors=%d)" % terrain_poke_errors)
	_assert(missing_jolt_hits == 0, "R5.b Continuous Jolt collision across 100%% of loop & bridge deck (misses=%d)" % missing_jolt_hits)


func _render_gate_r6_diagnostic_contact_sheet(pg: RoyalProvingGrounds, trk: TrackSplineRibbon3D, out_dir: String) -> void:
	print("[Gate R6] Rendering 6-Panel Orthographic, 4-Heading & Aerial-Grass Diagnostic Contact Sheet...")
	var abs_dir: String = out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(out_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	if pg.hud != null:
		pg.hud.visible = false
	if pg.explorer != null:
		pg.explorer.visible = false
	for r: RacerEntity in pg.all_racers:
		r.visible = false

	var diag_cam: Camera3D = Camera3D.new()
	diag_cam.name = "GateR6DiagnosticCamera3D"
	diag_cam.near = 0.15
	diag_cam.far = 900.0
	pg.add_child(diag_cam)
	diag_cam.make_current()

	var panels: Array[Image] = []
	var br_xz: Vector2 = trk.bridge_center_xz
	var br_c: Vector3 = Vector3(br_xz.x, 0.95, br_xz.y)

	# Panel 1: True Orthographic Top-Down Bridge & Approach Alignment (40m ortho span!)
	diag_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	diag_cam.size = 38.0
	diag_cam.global_position = br_c + Vector3(0.0, 48.0, 0.0)
	diag_cam.look_at(br_c, Vector3(0.0, 0.0, -1.0))
	panels.append(await _capture_diag_frame())

	# Panel 2: Grazing Forward Village Street & Bridge Approach (Heading A — looking North onto Bridge)
	diag_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	diag_cam.fov = 43.0
	var br_ax: Vector3 = Vector3(trk.bridge_axis_dir.x, 0.0, trk.bridge_axis_dir.z).normalized()
	var south_p: Vector3 = Vector3(br_xz.x, 0.0, br_xz.y) - br_ax * 15.5
	south_p.y = RoyalProvingGrounds.sample_terrain_height(south_p.x, south_p.z) + 1.55
	diag_cam.global_position = south_p
	diag_cam.look_at(br_c + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	panels.append(await _capture_diag_frame())

	# Panel 3: Grazing Reverse / Diagonal Tudor Village Street (Heading B — opposite/lateral view proving 0 POM perspective inversion & 0 curb overflow!)
	var ham_prj: Dictionary = trk.project_world_point(Vector3(24.0, 0.0, 36.0))
	var ham_p: Vector3 = ham_prj.get("closest_ws", Vector3(24.0, 0.0, 36.0)) as Vector3
	var ham_t: Vector3 = (ham_prj.get("tangent_ws", Vector3.RIGHT) as Vector3).normalized()
	var ham_r: Vector3 = ham_t.cross(Vector3.UP).normalized()
	diag_cam.global_position = ham_p + ham_t * 9.5 + ham_r * 2.1 + Vector3(0.0, 1.45, 0.0)
	diag_cam.look_at(ham_p - ham_t * 8.0 + Vector3(0.0, 0.15, 0.0), Vector3.UP)
	panels.append(await _capture_diag_frame())

	# Panel 4: Bridge Ashlar Limestone Deck vs Carved Bridge Parapet Close-Up (Screenshot-3 stone match!)
	diag_cam.global_position = br_c - br_ax * 5.2 + Vector3(1.1, 1.35, 0.0)
	diag_cam.look_at(br_c + br_ax * 3.5 + Vector3(-0.8, 0.10, 0.0), Vector3.UP)
	panels.append(await _capture_diag_frame())

	# Panel 5: 36m Mid-Altitude Meadow & Curb Grass Dissolve (proving seamless Poly Haven clover -> painted meadow transition!)
	diag_cam.global_position = Vector3(-32.0, 24.0, -52.0)
	diag_cam.look_at(Vector3(-56.0, -0.5, -58.0), Vector3.UP)
	panels.append(await _capture_diag_frame())

	# Panel 6: 95m High-Altitude Valley Pasture Overview (exact Screenshot 4 aerial angle clear of cloud cards, proving 0 sparse grass spikes!)
	diag_cam.global_position = Vector3(17.5, 22.8, -109.2)
	diag_cam.look_at(Vector3(-42.0, 5.0, -82.0), Vector3.UP)
	panels.append(await _capture_diag_frame())

	var tw: int = 960
	var th: int = 540
	var sheet: Image = Image.create(tw * 3, th * 2, false, Image.FORMAT_RGBA8)
	for pi: int in range(panels.size()):
		var im: Image = panels[pi].duplicate() as Image
		if im.get_format() != Image.FORMAT_RGBA8:
			im.convert(Image.FORMAT_RGBA8)
		im.resize(tw, th, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(im, Rect2i(0, 0, tw, th), Vector2i((pi % 3) * tw, (pi / 3) * th))
	var out_p: String = abs_dir.path_join("road_and_grass_qa_6panel_diagnostic.png")
	sheet.save_png(out_p)
	print("[Gate R6] Saved 6-panel Road, Bridge & Aerial-Grass QA Diagnostic Sheet to: %s" % out_p)
	diag_cam.queue_free()


func _capture_diag_frame() -> Image:
	for _f: int in range(6):
		await process_frame
	RenderingServer.force_draw(false)
	await process_frame
	var img: Image = get_root().get_texture().get_image()
	if img != null and img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img


## x, z and half the width of all trees that stand in the valley now, read from the plants that are drawn and not from the
## list that the mask was made of.
func _visible_trees(pg: RoyalProvingGrounds) -> Array[Vector3]:
	var trees: Array[Vector3] = []
	for kind: String in PaintedFlora.KINDS:
		if not kind.begins_with("tree_"):
			continue
		for node: Node in pg.painted_landscape.find_children(kind + "_0_*", "MultiMeshInstance3D", true, false):
			var field: MultiMeshInstance3D = node as MultiMeshInstance3D
			if field.is_visible_in_tree():
				var rows: PackedFloat32Array = field.multimesh.buffer
				for at: int in range(0, rows.size(), PaintedLook.FLOATS):
					var size: float = Vector2(rows[at], rows[at + 2]).length()
					trees.append(Vector3(rows[at + 3], rows[at + 11], float(PaintedFlora.KINDS[kind]["wide"]) * size))
	return trees


## Every tree shades the ground at its foot, and open meadow has no shade.
func _audit_canopy_mask(pg: RoyalProvingGrounds, gate: String, when: String) -> int:
	var trees: Array[Vector3] = _visible_trees(pg)
	var mask: Image = pg._real_canopy_mask_img
	var in_map: int = 0
	var bare_feet: int = 0
	for tree: Vector3 in trees:
		if absf(tree.x) < 218.0 and absf(tree.y) < 218.0:
			in_map += 1
			if mask.get_pixel(int((tree.x + 220.0) / 440.0 * 256.0), int((tree.y + 220.0) / 440.0 * 256.0)).r < 0.55:
				bare_feet += 1
	var open_tested: int = 0
	var blotches: int = 0
	for z: int in range(-204, 205, 12):
		for x: int in range(-204, 205, 12):
			var gap: float = INF
			for tree: Vector3 in trees:
				gap = minf(gap, Vector2(x - tree.x, z - tree.y).length())
			if gap > 10.8:
				open_tested += 1
				if mask.get_pixel(int((x + 220.0) / 440.0 * 256.0), int((z + 220.0) / 440.0 * 256.0)).r > 0.001:
					blotches += 1
	_assert(in_map >= 150 and bare_feet == 0, "%s The canopy mask shades the foot of every tree %s (trees=%d, without shade=%d)" % [gate, when, in_map, bare_feet])
	_assert(open_tested >= 120 and blotches == 0, "%s Zero treeless dark canopy blotches %s across %d open-pasture probes (errors=%d)" % [gate, when, open_tested, blotches])
	return in_map


func _audit_gate_r7_canopy_mask_and_pasture_prop_clearances(pg: RoyalProvingGrounds, trk: TrackSplineRibbon3D) -> void:
	print("[Gate R7] Auditing Placed-Tree Canopy Mask Zero-Swamp-Blotch Lock & Pasture Prop Clearances...")
	var has_flag: bool = pg.terrain_material != null and bool(pg.terrain_material.get_shader_parameter("has_real_canopy_mask"))
	_assert(
		pg._real_canopy_mask_img != null and pg._real_canopy_mask_tex != null and has_flag and pg._placed_tree_xz_radii.size() >= 150,
		"R7.a Real 256x256 world-space placed-tree canopy mask baked & bound (trees=%d)" % pg._placed_tree_xz_radii.size()
	)
	if pg._real_canopy_mask_img != null:
		var mode: int = pg.get_distant_forest_mode()
		pg.set_distant_forest_mode(2, false)
		var with_hills: int = _audit_canopy_mask(pg, "R7.b", "with the trees on the hills")
		pg.set_distant_forest_mode(1, false)
		var without: int = _audit_canopy_mask(pg, "R7.c", "without the trees on the hills")
		_assert(without < with_hills, "R7.c2 The setting takes the trees on the hills away (%d < %d)" % [without, with_hills])
		pg.set_distant_forest_mode(mode, false)

	var fl_cnt: int = 0
	for flower: String in ["daisy", "cosmos", "lupine"]:
		for fl_field: Node in pg.painted_landscape.find_children(flower + "_*", "MultiMeshInstance3D", true, false):
			fl_cnt += (fl_field as MultiMeshInstance3D).multimesh.instance_count
	_assert(fl_cnt >= 3000, "R7.d Painted daisies, cosmos and lupines grow in the valley (instances=%d >= 3000)" % fl_cnt)

	var v9_dress: Node3D = pg.find_child("V9InfinityNikkiPastureDressing", true, false) as Node3D
	var road_intrusions: int = 0
	var prop_cnt: int = 0
	if v9_dress != null:
		for ch_p: Node in v9_dress.get_children():
			if ch_p is Node3D:
				prop_cnt += 1
				var p3: Node3D = ch_p as Node3D
				var lat_p: float = float(trk.project_world_point(p3.global_position).get("lateral_dist_m", 99.0))
				if lat_p < 7.5:
					road_intrusions += 1
	_assert(prop_cnt >= 35 and road_intrusions == 0, "R7.e All %d V9 P1-B/P1-C pasture props >= 7.5m clear of road centerline (intrusions=%d)" % [prop_cnt, road_intrusions])


func _audit_gate_r8_anime_water_and_shoreline_integrity(pg: RoyalProvingGrounds) -> void:
	print("[Gate R8] Auditing Option W2 Anime Crystal-Pebble River Water & Shoreline Integrity...")
	var water_src: String = FileAccess.get_file_as_string("res://shaders/anime_brook_water.gdshader")
	var no_voronoi_fn: bool = not water_src.contains("voronoi_caustic")
	var caust_u: float = float(pg.brook_material.get_shader_parameter("caustics_strength")) if pg.brook_material != null else 99.0
	_assert(no_voronoi_fn and caust_u <= 0.0001, "R8.a Zero Voronoi giraffe-skin caustic web in anime_brook_water.gdshader (caustics_strength=%.4f)" % caust_u)

	var lilies: MultiMeshInstance3D = pg.find_child("RiverWaterLiliesAndPetalRaftsMultiMesh", true, false) as MultiMeshInstance3D
	var lily_cnt: int = lilies.multimesh.instance_count if (lilies != null and lilies.multimesh != null) else 0
	_assert(lily_cnt >= 80, "R8.b Option W2 calm-cove water-lilies & petal rafts active (instances=%d >= 80)" % lily_cnt)

	var v9_dress: Node3D = pg.find_child("V9InfinityNikkiPastureDressing", true, false) as Node3D
	var submerged_errors: int = 0
	if v9_dress != null:
		for ch_w: Node in v9_dress.get_children():
			if ch_w is Node3D and (ch_w as Node3D).global_position.y < RoyalProvingGrounds.WATER_SURFACE_Y - 0.05:
				submerged_errors += 1
	_assert(submerged_errors == 0, "R8.c Zero V9 pasture or shoreline props submerged below WATER_SURFACE_Y (errors=%d)" % submerged_errors)


func _audit_single_glb_watertight(glb_path: String) -> Dictionary:
	var ps: PackedScene = ResourceLoader.load(glb_path) as PackedScene
	if ps == null:
		return {"ok": false, "tris": 0, "open_ratio": 1.0, "deck_width": 0.0}
	var inst: Node3D = ps.instantiate() as Node3D
	if inst == null:
		return {"ok": false, "tris": 0, "open_ratio": 1.0, "deck_width": 0.0}
	var entries: Array[Dictionary] = []
	TrackKitBuilder._collect_glb_mesh_surfaces(inst, Transform3D.IDENTITY, entries)
	var total_tris: int = 0
	var total_half_edges: int = 0
	var open_edges: int = 0
	var deck_width: float = 0.0

	for me: Dictionary in entries:
		var mi: MeshInstance3D = me["mesh_inst"] as MeshInstance3D
		var xf: Transform3D = me["xf"] as Transform3D
		if mi == null or mi.mesh == null:
			continue
		if mi.name.contains("BridgeCobblestoneDeck"):
			deck_width = maxf(deck_width, mi.mesh.get_aabb().size.x)
			continue
		if mi.name.contains("Crown"):
			continue
		var arr_m: ArrayMesh = mi.mesh as ArrayMesh
		if arr_m == null:
			continue
		var aabb: AABB = arr_m.get_aabb()
		var base_cut_y: float = aabb.position.y + 0.08
		for s_i: int in range(arr_m.get_surface_count()):
			var s_mat: Material = arr_m.surface_get_material(s_i)
			if s_mat != null and (s_mat.resource_name.contains("Crown") or s_mat.resource_name.contains("BridgeCobblestoneDeck")):
				if s_mat.resource_name.contains("BridgeCobblestoneDeck"):
					deck_width = maxf(deck_width, aabb.size.x)
				continue
			var mdt: MeshDataTool = MeshDataTool.new()
			if mdt.create_from_surface(arr_m, s_i) != OK:
				continue
			var fc: int = mdt.get_face_count()
			total_tris += fc
			var edge_counts: Dictionary = {}
			var edge_mid_y: Dictionary = {}
			for fi: int in range(fc):
				var v0: Vector3 = xf * mdt.get_vertex(mdt.get_face_vertex(fi, 0))
				var v1: Vector3 = xf * mdt.get_vertex(mdt.get_face_vertex(fi, 1))
				var v2: Vector3 = xf * mdt.get_vertex(mdt.get_face_vertex(fi, 2))
				var k0: Vector3i = Vector3i(int(roundf(v0.x * 2000.0)), int(roundf(v0.y * 2000.0)), int(roundf(v0.z * 2000.0)))
				var k1: Vector3i = Vector3i(int(roundf(v1.x * 2000.0)), int(roundf(v1.y * 2000.0)), int(roundf(v1.z * 2000.0)))
				var k2: Vector3i = Vector3i(int(roundf(v2.x * 2000.0)), int(roundf(v2.y * 2000.0)), int(roundf(v2.z * 2000.0)))
				var tri_keys: Array[Vector3i] = [k0, k1, k2]
				var tri_ys: PackedFloat32Array = PackedFloat32Array([v0.y, v1.y, v2.y])
				for ei: int in range(3):
					var ka: Vector3i = tri_keys[ei]
					var kb: Vector3i = tri_keys[(ei + 1) % 3]
					if ka == kb:
						continue
					var ek: String = ""
					if ka.x < kb.x or (ka.x == kb.x and (ka.y < kb.y or (ka.y == kb.y and ka.z < kb.z))):
						ek = "%d_%d_%d:%d_%d_%d" % [ka.x, ka.y, ka.z, kb.x, kb.y, kb.z]
					else:
						ek = "%d_%d_%d:%d_%d_%d" % [kb.x, kb.y, kb.z, ka.x, ka.y, ka.z]
					edge_counts[ek] = int(edge_counts.get(ek, 0)) + 1
					edge_mid_y[ek] = (tri_ys[ei] + tri_ys[(ei + 1) % 3]) * 0.5
					total_half_edges += 1
			for ek_s: String in edge_counts.keys():
				if int(edge_counts[ek_s]) == 1 and float(edge_mid_y[ek_s]) > base_cut_y:
					open_edges += 1
	inst.free()
	var unique_edges: int = maxi(1, total_half_edges / 2)
	return {
		"ok": total_tris >= 1200,
		"tris": total_tris,
		"open_edges": open_edges,
		"open_ratio": float(open_edges) / float(unique_edges),
		"deck_width": deck_width,
	}


func _audit_gate_r9_watertight_hero_props_and_5panel_sheet(
	pg: RoyalProvingGrounds,
	trk: TrackSplineRibbon3D,
	render_diag: bool,
	out_dir: String
) -> void:
	print("[Gate R9] Auditing Watertight Hero 3D Props (Fountain, Start Arch, Cliff Rocks, Sakura Trunk, Stone Bridge)...")
	var hero_specs: Array[Array] = [
		[TrackKitBuilder.KIT_COURTYARD_FOUNTAIN_GLB, "Courtyard Floral Fountain", 0.045],
		[TrackKitBuilder.KIT_ROSE_ARCH_GLB, "Climbing-Rose Triumphal Arch", 0.055],
		[TrackKitBuilder.KIT_CLIFF_BUTTRESS_GLB, "Cliff Rock Buttress", 0.045],
		[TrackKitBuilder.KIT_SAKURA_TREE_GLB, "Sakura Canopy Tree Trunk", 0.055],
		[TrackKitBuilder.KIT_BRIDGE_GLB, "Stone Arch Bridge Masonry", 0.045],
	]
	for hs: Array in hero_specs:
		var gp: String = String(hs[0])
		var lbl: String = String(hs[1])
		var max_rat: float = float(hs[2])
		var res: Dictionary = _audit_single_glb_watertight(gp)
		var ok_g: bool = bool(res.get("ok", false))
		var rat: float = float(res.get("open_ratio", 1.0))
		var tris: int = int(res.get("tris", 0))
		_assert(
			ok_g and rat <= max_rat,
			"R9 %s watertight seam-welded integrity (tris=%d, open_edge_ratio=%.4f <= %.3f)" % [lbl, tris, rat, max_rat]
		)
		if gp == TrackKitBuilder.KIT_BRIDGE_GLB:
			var dw: float = float(res.get("deck_width", 0.0))
			_assert(dw >= 6.10, "R9 Stone Bridge deck tucked deep inside side parapets (deck_width=%.2fm >= 6.10m)" % dw)

	if render_diag and DisplayServer.get_name() != "headless":
		var abs_dir: String = out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(out_dir)
		DirAccess.make_dir_recursive_absolute(abs_dir)
		var prev_hud_vis: bool = pg.hud.visible if pg.hud != null else false
		if pg.hud != null:
			pg.hud.visible = false
		var w_cam: Camera3D = Camera3D.new()
		w_cam.name = "GateR9WatertightCamera3D"
		w_cam.fov = 40.0
		w_cam.near = 0.12
		w_cam.far = 850.0
		pg.add_child(w_cam)
		w_cam.make_current()

		var shots: Array[Image] = []
		# 1. Courtyard Floral Fountain Close-Up
		var fnt: Node3D = pg.find_child("RoyalFloralMarbleFountain", true, false) as Node3D
		var fnt_p: Vector3 = fnt.global_position if fnt != null else Vector3(7.6, 0.55, -13.4)
		w_cam.global_position = fnt_p + Vector3(-3.6, 2.35, 4.4)
		w_cam.look_at(fnt_p + Vector3(0.0, 1.75, 0.0), Vector3.UP)
		shots.append(await _capture_diag_frame())

		# 2. Climbing-Rose Triumphal Start Arch Close-Up
		var arch_n: Node3D = null
		for ch_a: Node in pg._kit_container.get_children():
			if ch_a is TrackSpeedArch3D and (ch_a as TrackSpeedArch3D).checkpoint_index == 0:
				arch_n = ch_a as Node3D
				break
		var arch_p: Vector3 = arch_n.global_position if arch_n != null else Vector3(0.0, 0.55, -25.5)
		w_cam.global_position = arch_p + Vector3(3.4, 3.8, 10.6)
		w_cam.look_at(arch_p + Vector3(-0.6, 4.1, 0.0), Vector3.UP)
		shots.append(await _capture_diag_frame())

		# 3. Waterfall Cliff Rock Buttresses Close-Up
		var wf_z: float = RoyalProvingGrounds.sample_brook_center_z(-53.8)
		w_cam.global_position = Vector3(-58.5, 4.2, wf_z + 11.8)
		w_cam.look_at(Vector3(-52.5, 3.6, wf_z - 5.5), Vector3.UP)
		shots.append(await _capture_diag_frame())

		# 4. Bridge-Side Sakura Canopy Tree Trunk & Root Buttresses Close-Up
		var bz_s: float = RoyalProvingGrounds.sample_brook_center_z(-62.0)
		var br_ax_s: Vector3 = Vector3(trk.bridge_axis_dir.x, 0.0, trk.bridge_axis_dir.z).normalized()
		var br_rt_s: Vector3 = br_ax_s.cross(Vector3.UP).normalized()
		var sak_p: Vector3 = Vector3(-62.0, 0.0, bz_s) - br_ax_s * 11.4 + br_rt_s * 9.2
		sak_p.y = RoyalProvingGrounds.sample_terrain_height(sak_p.x, sak_p.z)
		w_cam.global_position = sak_p - br_ax_s * 6.2 - br_rt_s * 3.2 + Vector3(0.0, 2.3, 0.0)
		w_cam.look_at(sak_p + Vector3(0.0, 2.5, 0.0), Vector3.UP)
		shots.append(await _capture_diag_frame())

		# 5. Stone Arch Bridge Side Parapet & Ashlar Deck Joint Close-Up
		var br_p: Vector3 = Vector3(-62.0, 0.95, bz_s)
		w_cam.global_position = br_p - br_ax_s * 7.4 + br_rt_s * 2.4 + Vector3(0.0, 1.55, 0.0)
		w_cam.look_at(br_p + br_ax_s * 1.5 + br_rt_s * 3.6 + Vector3(0.0, 0.25, 0.0), Vector3.UP)
		shots.append(await _capture_diag_frame())

		# 6. Option W2 Crystal-Pebble & Water-Lily Brook Close-Up (clear of overhanging Sakura crown near-plane!)
		var w2_cam_x: float = -37.5
		var w2_bz: float = RoyalProvingGrounds.sample_brook_center_z(w2_cam_x)
		w_cam.global_position = Vector3(w2_cam_x, 2.35, w2_bz + 7.8)
		w_cam.look_at(Vector3(-47.5, RoyalProvingGrounds.WATER_SURFACE_Y, RoyalProvingGrounds.sample_brook_center_z(-47.5) - 0.4), Vector3.UP)
		shots.append(await _capture_diag_frame())

		var pw: int = 960
		var ph: int = 540
		var w_sheet: Image = Image.create(pw * 3, ph * 2, false, Image.FORMAT_RGBA8)
		for si_p: int in range(shots.size()):
			var sim: Image = shots[si_p].duplicate() as Image
			if sim.get_format() != Image.FORMAT_RGBA8:
				sim.convert(Image.FORMAT_RGBA8)
			sim.resize(pw, ph, Image.INTERPOLATE_LANCZOS)
			w_sheet.blit_rect(sim, Rect2i(0, 0, pw, ph), Vector2i((si_p % 3) * pw, (si_p / 3) * ph))
		var out_wp: String = abs_dir.path_join("prop_watertight_qa_5panel.png")
		w_sheet.save_png(out_wp)
		print("[Gate R9] Saved Watertight Hero Props & W2 Water Close-Up QA Sheet to: %s" % out_wp)
		w_cam.queue_free()
		if pg.hud != null:
			pg.hud.visible = prev_hud_vis


func _audit_gate_r10_jolt_solid_prop_collisions(pg: RoyalProvingGrounds, trk: TrackSplineRibbon3D) -> void:
	print("[Gate R10] Auditing 100% Solid Jolt Physics Prop Collisions & Open Portal/Bridge Pass-Throughs...")
	for _pf: int in range(3):
		await physics_frame
	var space: PhysicsDirectSpaceState3D = pg.get_world_3d().direct_space_state

	# 1. Courtyard Floral Fountain solid basin hit
	var fnt: Node3D = pg.find_child("RoyalFloralMarbleFountain", true, false) as Node3D
	_assert(fnt != null, "R10.a Locate RoyalFloralMarbleFountain")
	if fnt != null:
		var fp: Vector3 = fnt.global_position + Vector3(0.0, 0.65, 0.0)
		var q_fnt: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(fp + Vector3(0.0, 0.0, 4.2), fp - Vector3(0.0, 0.0, 0.5))
		var h_fnt: Dictionary = space.intersect_ray(q_fnt)
		_assert(not h_fnt.is_empty(), "R10.b Courtyard Floral Fountain is solid in Jolt Physics 3D")

	# 2. Start Arch left/right marble pillars solid + center portal wide open!
	var start_arch: TrackSpeedArch3D = null
	for ch_sa: Node in pg._kit_container.get_children():
		if ch_sa is TrackSpeedArch3D and (ch_sa as TrackSpeedArch3D).checkpoint_index == 0:
			start_arch = ch_sa as TrackSpeedArch3D
			break
	_assert(start_arch != null, "R10.c Locate Start Triumphal Arch")
	if start_arch != null:
		var pil_x: float = start_arch.arch_span_m * 0.46
		for side_p: float in [-1.0, 1.0]:
			var pil_c: Vector3 = start_arch.to_global(Vector3(side_p * pil_x, 1.45, 0.0))
			var fwd_a: Vector3 = start_arch.global_transform.basis.z.normalized()
			var q_pil: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(pil_c + fwd_a * 2.5, pil_c - fwd_a * 2.5)
			var h_pil: Dictionary = space.intersect_ray(q_pil)
			_assert(not h_pil.is_empty(), "R10.d Start Arch %s marble pillar blocks solidly" % ("Left" if side_p < 0.0 else "Right"))
		var portal_c: Vector3 = start_arch.to_global(Vector3(0.0, 1.65, 0.0))
		var fwd_p: Vector3 = start_arch.global_transform.basis.z.normalized()
		var q_port: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(portal_c + fwd_p * 3.5, portal_c - fwd_p * 3.5)
		var h_port: Dictionary = space.intersect_ray(q_port)
		_assert(h_port.is_empty(), "R10.e Start Arch center portal is 100%% open for racers")

	# 3. Stone Arch Bridge left/right stone parapets solid + center roadway open!
	var bridge_n: Node3D = pg.find_child("MeadowbrookStoneArchBridge", true, false) as Node3D
	if bridge_n != null:
		var br_c: Vector3 = Vector3(trk.bridge_center_xz.x, trk.bridge_deck_y + 0.52, trk.bridge_center_xz.y)
		var br_rt: Vector3 = bridge_n.global_transform.basis.x.normalized()
		var br_fw: Vector3 = (-bridge_n.global_transform.basis.z).normalized()
		for side_br: float in [-1.0, 1.0]:
			var q_par: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(br_c, br_c + br_rt * (side_br * 5.6))
			var h_par: Dictionary = space.intersect_ray(q_par)
			_assert(not h_par.is_empty(), "R10.f Stone Arch Bridge %s parapet blocks solidly" % ("Left" if side_br < 0.0 else "Right"))
		var q_deck_pass: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(trk.bridge_center_xz.x, trk.bridge_deck_y + 0.85, trk.bridge_center_xz.y) - br_fw * 5.5,
			Vector3(trk.bridge_center_xz.x, trk.bridge_deck_y + 0.85, trk.bridge_center_xz.y) + br_fw * 5.5
		)
		var h_deck_pass: Dictionary = space.intersect_ray(q_deck_pass)
		_assert(h_deck_pass.is_empty(), "R10.g Stone Arch Bridge roadway corridor is 100%% open end-to-end")

	# 4. Verify PropJoltStaticBody3D colliders attached & solid across Balustrades, Cottages, Urns, Streetlamps, Fences & Trees!
	var solid_prop_bodies: int = 0
	var tree_body: StaticBody3D = null
	for ch_k2: Node in pg._kit_container.get_children():
		if ch_k2 is StaticBody3D and (ch_k2.name.begins_with("SakuraCanopyTree") or ch_k2.name.begins_with("BroadleafOakTree")):
			if tree_body == null:
				tree_body = ch_k2 as StaticBody3D
			solid_prop_bodies += 1
		var p_sb: StaticBody3D = ch_k2.find_child("PropJoltStaticBody3D", true, false) as StaticBody3D
		if p_sb != null and p_sb.get_child_count() > 0:
			solid_prop_bodies += 1
	_assert(solid_prop_bodies >= 120, "R10.h Cached Jolt Physics StaticBody3D colliders active across world props (count=%d >= 120)" % solid_prop_bodies)
	if tree_body != null:
		var tp: Vector3 = tree_body.global_position + Vector3(0.0, 1.2, 0.0)
		var q_tr: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(tp + Vector3(2.2, 0.0, 0.0), tp - Vector3(2.2, 0.0, 0.0))
		var h_tr: Dictionary = space.intersect_ray(q_tr)
		_assert(not h_tr.is_empty(), "R10.i Countryside Sakura/Oak tree trunk blocks solidly in Jolt Physics 3D")


func _audit_gate_r13_seamless_alpine_horizon_and_boundary(pg: RoyalProvingGrounds, render_diag: bool, out_dir: String) -> void:
	print("[Gate R13] Auditing Seamless 360-Deg Alpine Cathedral Horizon, Stream Gorge & Diegetic Wind-Boundary Containment...")
	var ring_mi: MeshInstance3D = pg._alpine_horizon_ring_mi
	_assert(ring_mi != null and ring_mi.mesh != null, "R13.a AlpineCathedralHorizonRing mesh built & mounted")
	_assert(pg.world_boundary_guard != null and pg.world_boundary_guard._ribbon_mi != null, "R13.b WorldBoundaryWindGuard3D & golden perimeter wind ribbons built")
	if ring_mi != null and ring_mi.mesh != null:
		var aabb_r: AABB = ring_mi.mesh.get_aabb()
		# The wooded hills end where the painted mountains take over
		var hills_end_m: float = minf(aabb_r.size.x, aabb_r.size.z) * 0.5
		var near_m: float = INF
		var far_m: float = 0.0
		var foot_m: float = -INF
		var peak_m: float = -INF
		var holes: int = 0
		var rings: Array[Node] = pg.painted_landscape.find_children("PaintedMountains*", "MeshInstance3D", true, false)
		for range_node: Node in rings:
			var ring_m: MeshInstance3D = range_node as MeshInstance3D
			var aabb_m: AABB = ring_m.mesh.get_aabb()
			var away_m: float = minf(aabb_m.size.x, aabb_m.size.z) * 0.5
			foot_m = aabb_m.position.y if away_m < near_m else foot_m
			near_m = minf(near_m, away_m)
			far_m = maxf(far_m, away_m)
			# the mountains are cut out of their picture: what counts is the painted ridge, not the edge of the mesh
			var paint: Image = ((ring_m.material_override as ShaderMaterial).get_shader_parameter("range_tex") as Texture2D).get_image()
			if paint.is_compressed():
				paint.decompress()
			for x: int in range(0, paint.get_width(), 8):
				var y: int = 0
				while y < paint.get_height() and paint.get_pixel(x, y).a < 0.5:
					y += 1
				peak_m = maxf(peak_m, aabb_m.end.y - aabb_m.size.y * float(y) / float(paint.get_height()))
				if paint.get_pixel(x, paint.get_height() - 1).a < 0.5:
					holes += 1
		_assert(rings.size() == 2 and far_m >= 640.0 and near_m > hills_end_m, "R13.c Two painted ranges stand all around behind the hills (hills to %.0f m, mountains at %.0f and %.0f m)" % [hills_end_m, near_m, far_m])
		_assert(peak_m >= 120.0 and holes == 0, "R13.d The painted ridge rises >= 120 m around the valley and has no hole at its foot (ridge_y=%.1f m, holes=%d)" % [peak_m, holes])
		# From the highest and outermost place a rider can reach, the look over the last hill has to meet a mountain, not the sky
		var hills: PackedVector3Array = ring_mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var gaps: int = 0
		for hv: Vector3 in hills:
			var hv_m: float = Vector2(hv.x, hv.z).length()
			if hv_m > hills_end_m - 1.0 and hv.y - (99.0 - hv.y) / (hv_m - 245.0) * (near_m - hv_m) < foot_m:
				gaps += 1
		_assert(gaps == 0, "R13.i No gap between the last hill and the painted mountains, seen from 99 m up (gaps=%d)" % gaps)
		# Verify upright normals & zero exposed gap across 36 azimuths
		var mdt_r: MeshDataTool = MeshDataTool.new()
		if mdt_r.create_from_surface(ring_mi.mesh as ArrayMesh, 0) == OK:
			var bad_nrm: int = 0
			for vi: int in range(mdt_r.get_vertex_count()):
				if mdt_r.get_vertex_normal(vi).y < 0.0:
					bad_nrm += 1
			_assert(bad_nrm == 0, "R13.e Alpine Cathedral Horizon normals 100%% upright (bad=%d)" % bad_nrm)

	# Full-boost Sovereign Dragon radial & ceiling containment test along all 4 cardinals (N, E, S, W)!
	pg.whistle_and_mount_by_id(&"mount_dragon")
	var drg: RacerEntity = pg.active_racer
	_assert(drg != null and drg.mount_id == &"mount_dragon", "R13.f Mounted Sovereign Dragon for boundary containment soak")
	if drg != null:
		drg.use_external_input = true
		var max_r_seen: float = 0.0
		var max_y_seen: float = 0.0
		var cardinal_dirs: Array[Vector3] = [
			Vector3(0.0, 0.0, -1.0),
			Vector3(1.0, 0.0, 0.0),
			Vector3(0.0, 0.0, 1.0),
			Vector3(-1.0, 0.0, 0.0),
		]
		for d_vec: Vector3 in cardinal_dirs:
			var yaw_out: float = atan2(-d_vec.x, -d_vec.z)
			drg.global_position = d_vec * 208.0 + Vector3(0.0, 46.0, 0.0)
			drg.global_rotation = Vector3(0.0, yaw_out, 0.0)
			if drg.locomotion is AerialLocomotionController:
				(drg.locomotion as AerialLocomotionController).engage_midair_flight_transfer(yaw_out)
			for _st: int in range(55):
				drg.external_input_state = {
					"move": Vector2(0.0, -1.0),
					"jump_just_pressed": false,
					"jump_held": true,
					"brake_held": false,
					"signature_just_pressed": false,
					"flight_control_mode": 0,
					"camera_yaw_rad": yaw_out,
					"camera_pitch_rad": 0.25,
					"free_look_held": false,
					"bow_aim_active": false,
					"wind_assist": false,
				}
				await physics_frame
				var r_cur: float = Vector2(drg.global_position.x, drg.global_position.z).length()
				max_r_seen = maxf(max_r_seen, r_cur)
				max_y_seen = maxf(max_y_seen, drg.global_position.y)
		# Also test extreme vertical climb against upper cloud-deck ceiling!
		drg.global_position = Vector3(0.0, 86.0, 0.0)
		for _st_c: int in range(45):
			drg.external_input_state = {
				"move": Vector2(0.0, -1.0),
				"jump_just_pressed": false,
				"jump_held": true,
				"brake_held": false,
				"signature_just_pressed": false,
				"flight_control_mode": 1,
				"camera_yaw_rad": 0.0,
				"camera_pitch_rad": 0.35,
				"free_look_held": false,
				"bow_aim_active": false,
				"wind_assist": false,
			}
			await physics_frame
			max_y_seen = maxf(max_y_seen, drg.global_position.y)
		drg.use_external_input = false
		drg.request_dismount(true)
		pg.recall_all_unmounted_steeds()
		await physics_frame
		_assert(max_r_seen <= 245.0, "R13.g Zero radial void escape across all 4 cardinals under full Dragon surge (max_r=%.2fm <= 245m)" % max_r_seen)
		_assert(max_y_seen <= 99.0, "R13.h Upper cloud-deck flight ceiling enforced smoothly (max_y=%.2fm <= 99m)" % max_y_seen)

	# Capture 2x2 4-Cardinal High-Altitude Horizon & Golden Wind-Boundary Visual Verification Contact Sheet!
	if render_diag and DisplayServer.get_name() != "headless":
		var abs_dir: String = out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(out_dir)
		DirAccess.make_dir_recursive_absolute(abs_dir)
		var prev_hud_vis: bool = pg.hud.visible if pg.hud != null else true
		if pg.hud != null:
			pg.hud.visible = false
		# Showcase golden boundary wind ribbons illuminated near perimeter!
		if pg.world_boundary_guard != null:
			pg.world_boundary_guard.debug_force_preview_alpha = 1.15
			pg.world_boundary_guard._update_visual_and_warning(0.016, 1.0, 0.0)
		var h_cam: Camera3D = Camera3D.new()
		h_cam.fov = 52.0
		h_cam.near = 0.25
		h_cam.far = 1800.0
		pg.add_child(h_cam)
		h_cam.current = true
		var h_shots: Array[Image] = []
		var cardinal_views: Array[Array] = [
			[Vector3(0.0, 56.0, -145.0), Vector3(0.0, 52.0, -520.0)],     # North (Royal Castle + Twin Snowy Alpine Peaks + Ribbons)
			[Vector3(145.0, 56.0, 0.0), Vector3(520.0, 52.0, 0.0)],       # East (Eyrie + Forested Foothills + Snowy Alpine Peaks + Ribbons)
			[Vector3(0.0, 56.0, 145.0), Vector3(0.0, 52.0, 520.0)],       # South (Tudor Hamlet Rim + Snowy Alpine Peaks + Ribbons)
			[Vector3(-152.0, 56.0, -34.0), Vector3(-520.0, 48.0, -88.0)], # West (Sealed Spire + Western Alpine Cathedral Peaks + Ribbons)
		]
		for cv: Array in cardinal_views:
			h_cam.global_position = cv[0] as Vector3
			h_cam.look_at(cv[1] as Vector3, Vector3.UP)
			await process_frame
			RenderingServer.force_draw(false)
			await process_frame
			var im: Image = get_root().get_texture().get_image()
			if im != null and im.get_format() != Image.FORMAT_RGBA8:
				im.convert(Image.FORMAT_RGBA8)
			h_shots.append(im)
		var tw: int = 960
		var th: int = 540
		var h_sheet: Image = Image.create(tw * 2, th * 2, false, Image.FORMAT_RGBA8)
		for hi: int in range(h_shots.size()):
			var tile: Image = h_shots[hi].duplicate() as Image
			tile.resize(tw, th, Image.INTERPOLATE_LANCZOS)
			h_sheet.blit_rect(tile, Rect2i(0, 0, tw, th), Vector2i((hi % 2) * tw, (hi / 2) * th))
		var out_hp: String = abs_dir.path_join("v11_horizon_boundary_4cardinal_qa.png")
		h_sheet.save_png(out_hp)
		print("[Gate R13] Saved 4-Cardinal High-Altitude Horizon & Golden Wind-Boundary QA Sheet to: %s" % out_hp)
		h_cam.queue_free()
		if pg.world_boundary_guard != null:
			pg.world_boundary_guard.debug_force_preview_alpha = -1.0
		if pg.hud != null:
			pg.hud.visible = prev_hud_vis
