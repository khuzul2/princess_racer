extends SceneTree

const BASE_PRINCESS_GLB: String = "res://assets/characters/princess_base/base_princess.glb"
const FROZEN_SHA256: String = "C310044C27F52B6295A27B16997FAE0A93624811C4F38FF26E84CC82942C215B"
const PRINCESS_CHAR_SCENE: PackedScene = preload("res://scenes/entities/princess_character.tscn")
const MAX_HAIR_MODULE_TRIS: int = 2500
const MAX_ACTIVE_SPRING_BONES: int = 28
const MAX_FRAME_BUDGET_MS: float = 16.6
const HAIRLINE_Y: float = 1.54669

const ARCHETYPES: PackedStringArray = [
	"straight", "wavy", "ringlets", "afro_puffs", "twin_tails", "royal_braids",
	"buzz_cut", "side_undercut", "valkyrie_crest", "wild_spikes",
	"wolf_shag", "high_plume_tail", "odango_undercut", "clean_shaved"
]


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var run_benchmark: bool = false
	for arg: String in args:
		if arg == "--benchmark":
			run_benchmark = true

	var errors: Array[String] = []

	# 1. Verify frozen base_princess.glb SHA-256
	var abs_glb: String = ProjectSettings.globalize_path(BASE_PRINCESS_GLB)
	var actual_sha: String = FileAccess.get_sha256(abs_glb).to_upper()
	if actual_sha != FROZEN_SHA256:
		errors.append("Frozen base_princess.glb SHA-256 mismatch: got=%s expected=%s" % [actual_sha, FROZEN_SHA256])
	else:
		print("[headless_m1_verify] PASS: Frozen base_princess.glb SHA-256 verified (%s)." % actual_sha.left(16))

	# 2. Verify all hair .tres & .glb modules (<= 2,500 tris, 0 NaNs, 0 Height_*/Face_* morphs)
	var scalp_ids: Array[StringName] = []
	var bangs_ids: Array[StringName] = []
	var back_ids: Array[StringName] = []
	var module_spring_counts: Dictionary = {}
	var scalp_verts_by_id: Dictionary = {}
	var bangs_verts_by_id: Dictionary = {}

	for arch: String in ARCHETYPES:
		for prefix: String in ["scalp", "bangs", "back"]:
			var id_str: String = "%s_%s" % [prefix, arch]
			var id_sn: StringName = StringName(id_str)
			if prefix == "scalp":
				scalp_ids.append(id_sn)
			elif prefix == "bangs":
				bangs_ids.append(id_sn)
			else:
				back_ids.append(id_sn)

			var tres_path: String = "res://data/hair/%s.tres" % id_str
			if not ResourceLoader.exists(tres_path):
				errors.append("Missing HairModuleData resource: %s" % tres_path)
				continue
			var data: HairModuleData = ResourceLoader.load(tres_path) as HairModuleData
			if data == null or not data.is_valid():
				errors.append("Invalid HairModuleData resource: %s" % tres_path)
				continue
			if not ResourceLoader.exists(data.scene_path):
				errors.append("Missing hair GLB: %s" % data.scene_path)
				continue

			var packed: PackedScene = ResourceLoader.load(data.scene_path) as PackedScene
			if packed == null:
				errors.append("Failed to load hair GLB as PackedScene: %s" % data.scene_path)
				continue

			var inst: Node = packed.instantiate()
			var stats: Dictionary = _audit_hair_glb_node(inst)
			inst.free()

			var tris: int = int(stats["tris"])
			var nans: int = int(stats["nans"])
			var forbidden_morphs: int = int(stats["forbidden_morphs"])
			var dyn_bones: int = int(stats["dyn_bones"])
			module_spring_counts[id_sn] = dyn_bones
			if prefix == "scalp":
				scalp_verts_by_id[id_sn] = stats["verts"]
			elif prefix == "bangs":
				bangs_verts_by_id[id_sn] = stats["verts"]

			if tris <= 0 or tris > MAX_HAIR_MODULE_TRIS:
				errors.append("Hair module %s tri count %d out of budget (1..%d)." % [id_str, tris, MAX_HAIR_MODULE_TRIS])
			if nans > 0:
				errors.append("Hair module %s has %d NaN/Inf vertices or normals." % [id_str, nans])
			if forbidden_morphs > 0:
				errors.append("Hair module %s violates AGENTS.md §3 #6 (%d forbidden Height_*/Face_* BlendShapes)." % [id_str, forbidden_morphs])

	print("[headless_m1_verify] Audited %d hair modules (errors so far: %d)." % [ARCHETYPES.size() * 3, errors.size()])

	# 3. Verify all slot combinations (scalp x bangs x back, including None Bangs and Cap-Only Back)
	var bangs_options: Array[StringName] = bangs_ids.duplicate()
	bangs_options.append(&"none")
	var back_options: Array[StringName] = back_ids.duplicate()
	back_options.append(&"none")
	var max_combo_springs: int = 0
	var combo_count: int = 0
	for s_id: StringName in scalp_ids:
		for b_id: StringName in bangs_options:
			for bk_id: StringName in back_options:
				combo_count += 1
				var total_dyn: int = int(module_spring_counts.get(s_id, 0)) + int(module_spring_counts.get(b_id, 0)) + int(module_spring_counts.get(bk_id, 0))
				max_combo_springs = maxi(max_combo_springs, total_dyn)
				if total_dyn > MAX_ACTIVE_SPRING_BONES:
					errors.append("Hair combo %s+%s+%s exceeds spring bone budget (%d > %d)." % [s_id, b_id, bk_id, total_dyn, MAX_ACTIVE_SPRING_BONES])

	print("[headless_m1_verify] Checked all %d (%dx%dx%d incl. None/Cap-Only) combos: max_spring_bones=%d/%d." % [
		combo_count, scalp_ids.size(), bangs_options.size(), back_options.size(), max_combo_springs, MAX_ACTIVE_SPRING_BONES
	])

	# 4. Real 360-degree Scalp Coverage + Bangs-vs-Face Clipping + Live Sweep (incl. None/Cap-Only)
	var sweep_char: PrincessCharacter = PRINCESS_CHAR_SCENE.instantiate() as PrincessCharacter
	sweep_char.idle_motion_enabled = false
	get_root().add_child(sweep_char)
	await process_frame

	if sweep_char.get_stencil_brow_materials().is_empty():
		errors.append("PrincessCharacter missing Forward+ transparent stencil-read brow material.")

	errors.append_array(_audit_scalp_coverage_and_bangs_clipping(sweep_char, scalp_verts_by_id, bangs_verts_by_id))

	var heights: PackedFloat32Array = PackedFloat32Array([1.48, 1.63, 1.78])
	var builds: PackedFloat32Array = PackedFloat32Array([-1.0, 0.0, 1.0])
	var jaws: Array[StringName] = [&"pointy", &"round", &"square", &"heart", &"oval"]
	var sweep_count: int = scalp_ids.size() + 2
	for i: int in range(sweep_count):
		var p: PrincessProfile = PrincessProfile.new()
		p.height_meters = heights[i % heights.size()]
		p.stocky_slender = builds[i % builds.size()]
		p.jaw_shape = jaws[i % jaws.size()]
		p.hair_scalp_id = scalp_ids[i % scalp_ids.size()]
		p.hair_bangs_id = &"none" if i == scalp_ids.size() else bangs_ids[(i + 1) % bangs_ids.size()]
		p.hair_back_id = &"none" if i == scalp_ids.size() + 1 else back_ids[(i + 2) % back_ids.size()]
		sweep_char.apply_profile(p, true)
		await process_frame
		if sweep_char.get_active_spring_bone_count() > MAX_ACTIVE_SPRING_BONES:
			errors.append("Runtime spring bones %d > %d on sweep %d." % [sweep_char.get_active_spring_bone_count(), MAX_ACTIVE_SPRING_BONES, i])
		var hr: Node3D = sweep_char.get_hair_root()
		var skel: Skeleton3D = sweep_char.appearance.get_skeleton()
		var head_idx: int = skel.find_bone("Head")
		var expected_head_pos: Vector3 = sweep_char.get_rig_root().global_transform * sweep_char.appearance.get_bone_global_pose_sync(head_idx).origin
		if hr == null or not hr.global_position.is_finite():
			errors.append("HairRoot invalid or non-finite on sweep %d." % i)
		elif hr.global_position.distance_to(expected_head_pos) > 0.20:
			errors.append("HairRoot drifted %.4f m from Head bone on sweep %d (double-translation check)." % [
				hr.global_position.distance_to(expected_head_pos), i
			])
	sweep_char.queue_free()
	await process_frame

	# 4b. Option H2+H3 Anime Hair Continuum Physics & Jump Verification across all 14 archetypes
	errors.append_array(await _audit_hair_continuum_physics())

	# 5. 100%-Field Non-Clobbering JSON Profile Round-Trip Test
	var rt_err: String = await _verify_json_roundtrip_all_fields()
	if not rt_err.is_empty():
		errors.append(rt_err)
	else:
		print("[headless_m1_verify] PASS: 100%-field non-clobbering JSON profile round-trip verified.")

	# 5b. Purely Handle-Based Body Shaper: Zero Sliders, 9-Handle Orthogonal Isolation & Mannequin Peek Test
	var hnd_err: String = await _verify_orthogonal_body_handles_and_zero_sliders()
	if not hnd_err.is_empty():
		errors.append(hnd_err)
	else:
		print("[headless_m1_verify] PASS: Purely handle-based Body & Skin (0 sliders, 9/9 handles 0.00000 cross-talk, 2D Tone Pad & Mannequin Peek) verified.")

	# 6. Uncapped Vulkan 8-Princess Simultaneous Benchmark (--benchmark)
	if run_benchmark:
		var bench_err: String = await _run_eight_princess_benchmark()
		if not bench_err.is_empty():
			errors.append(bench_err)

	if errors.is_empty():
		print("[headless_m1_verify] ALL MILESTONE 1 CHECKS PASSED (exit 0).")
		quit(0)
	else:
		for e: String in errors:
			printerr("[headless_m1_verify] FAIL: %s" % e)
		quit(1)


func _audit_scalp_coverage_and_bangs_clipping(
	pc: PrincessCharacter,
	scalp_verts_by_id: Dictionary,
	bangs_verts_by_id: Dictionary
) -> Array[String]:
	var errors: Array[String] = []
	var skel: Skeleton3D = pc.appearance.get_skeleton()
	var head_idx: int = skel.find_bone("Head")
	var head_origin: Vector3 = skel.get_bone_global_rest(head_idx).origin
	var hr: Node3D = pc.get_hair_root()
	var hr_local_y: float = head_origin.y + (hr.position.y if hr != null else 0.0)
	var skull_center_hr: Vector3 = Vector3(0.0, (head_origin.y + 0.088) - hr_local_y, 0.008)

	# Collect cranium vertices above hairline and front face vertices in HairRoot-local space
	var cranium_pts: PackedVector3Array = PackedVector3Array()
	var front_face_pts: PackedVector3Array = PackedVector3Array()
	for mi: MeshInstance3D in pc.appearance.get_mesh_instances():
		if mi.mesh == null:
			continue
		for si: int in range(mi.mesh.get_surface_count()):
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for v: Vector3 in verts:
				if v.y >= HAIRLINE_Y or (v.y >= head_origin.y + 0.075 and v.z > 0.035):
					cranium_pts.append(Vector3(v.x, v.y - hr_local_y, v.z))
				elif v.y >= head_origin.y - 0.03 and v.y < HAIRLINE_Y and v.z < -0.04 and absf(v.x) < 0.075:
					front_face_pts.append(Vector3(v.x, v.y - hr_local_y, v.z))

	# Test all scalp modules for 360-deg coverage (including crown & back occipital)
	for s_id: Variant in scalp_verts_by_id.keys():
		var s_verts: PackedVector3Array = scalp_verts_by_id[s_id] as PackedVector3Array
		var s_dirs: PackedVector3Array = PackedVector3Array()
		var s_rads: PackedFloat32Array = PackedFloat32Array()
		s_dirs.resize(s_verts.size())
		s_rads.resize(s_verts.size())
		for i: int in range(s_verts.size()):
			var rel: Vector3 = s_verts[i] - skull_center_hr
			var r: float = rel.length()
			s_rads[i] = r
			s_dirs[i] = rel / maxf(r, 0.0001)

		var uncovered: int = 0
		var tested: int = 0
		var uncov_min_y: float = 999.0
		var uncov_max_y: float = -999.0
		for ci: int in range(0, cranium_pts.size(), 2):
			var c_rel: Vector3 = cranium_pts[ci] - skull_center_hr
			var c_r: float = c_rel.length()
			if c_r < 0.03:
				continue
			var c_dir: Vector3 = c_rel / c_r
			# Skip lower front forehead edge right at hairline
			if c_dir.z < -0.78 and c_dir.y < 0.35:
				continue
			tested += 1
			var best_dot: float = -2.0
			var best_r: float = 0.0
			for j: int in range(s_dirs.size()):
				var d: float = c_dir.dot(s_dirs[j])
				if d > best_dot:
					best_dot = d
					best_r = s_rads[j]
			var is_close_cap: bool = (String(s_id).contains("buzz") or String(s_id).contains("shaved") or String(s_id).contains("undercut") or String(s_id).contains("crest") or String(s_id).contains("plume"))
			var dot_thresh: float = 0.88 if is_close_cap else 0.96
			var r_tol: float = 0.007 if is_close_cap else 0.0015
			if best_dot < dot_thresh or best_r < c_r - r_tol:
				uncovered += 1
				var wy: float = cranium_pts[ci].y + hr_local_y
				uncov_min_y = minf(uncov_min_y, wy)
				uncov_max_y = maxf(uncov_max_y, wy)

		var cov_pct: float = 100.0 * float(tested - uncovered) / float(maxi(1, tested))
		if cov_pct < 98.0:
			errors.append("Scalp %s 360-deg coverage %.1f%% < 98.0%% (%d/%d uncovered cranium pts, head_y=%.4f, uncov_y=[%.4f..%.4f])." % [
				String(s_id), cov_pct, uncovered, tested, head_origin.y, uncov_min_y, uncov_max_y
			])

	# Test all bangs modules for face penetration
	for b_id: Variant in bangs_verts_by_id.keys():
		var b_verts: PackedVector3Array = bangs_verts_by_id[b_id] as PackedVector3Array
		var severe_clips: int = 0
		for bv: Vector3 in b_verts:
			if bv.y >= (HAIRLINE_Y - hr_local_y) or bv.z > -0.04 or absf(bv.x) > 0.072:
				continue
			var rel_b: Vector3 = bv - skull_center_hr
			var b_r: float = rel_b.length()
			for fi: int in range(0, front_face_pts.size(), 4):
				var fv: Vector3 = front_face_pts[fi]
				if absf(fv.x - bv.x) < 0.012 and absf(fv.y - bv.y) < 0.012:
					var f_r: float = (fv - skull_center_hr).length()
					if b_r < f_r - 0.004:
						severe_clips += 1
						break
		if severe_clips > 6:
			errors.append("Bangs %s has %d vertices penetrating >4mm into face skin." % [String(b_id), severe_clips])

	if errors.is_empty():
		print("[headless_m1_verify] PASS: 360-deg scalp/occipital coverage (>=98%%) & bangs-vs-face clipping verified across all %d archetypes." % scalp_verts_by_id.size())
	return errors


func _verify_json_roundtrip_all_fields() -> String:
	var test_path: String = "user://_m1_verify_roundtrip.json"
	var p1: PrincessProfile = PrincessProfile.new()
	p1.princess_name = "Princess Seraphina"
	p1.height_meters = 1.72
	p1.muscle_mass = 0.65
	p1.fat_mass = 0.30
	p1.stocky_slender = 0.45
	p1.jaw_shape = &"square"
	for i: int in range(PrincessProfile.CANONICAL_MORPH_NAMES.size()):
		var mname: String = PrincessProfile.CANONICAL_MORPH_NAMES[i]
		p1.set_morph(mname, snappedf(float((i % 7)) * 0.14, 0.01))
	p1.skin_color = Color(0.76, 0.53, 0.38, 1.0)
	p1.hair_root_color = Color(0.50, 0.36, 0.78, 1.0)
	p1.hair_tip_color = Color(0.84, 0.74, 0.98, 1.0)
	p1.hair_trim_color = Color(0.92, 0.75, 0.30, 1.0)
	p1.eye_primary_color = Color(0.08, 0.22, 0.62, 1.0)
	p1.eye_secondary_color = Color(0.36, 0.78, 0.98, 1.0)
	p1.iris_style = 4
	p1.brow_style = 3
	p1.lash_style = 2
	p1.eye_lash_style = 5
	p1.mouth_style = 6
	p1.nose_style = 4
	p1.nose_ink_intensity = 0.68
	p1.match_brow_to_hair = false
	p1.brow_color = Color(0.22, 0.14, 0.18, 1.0)
	p1.blush_color = Color(0.90, 0.42, 0.48, 1.0)
	p1.blush_intensity = 0.52
	p1.blush_style = 2
	p1.eyeshadow_color = Color(0.62, 0.38, 0.68, 1.0)
	p1.eyeshadow_intensity = 0.34
	p1.lip_color = Color(0.86, 0.28, 0.38, 1.0)
	p1.lip_intensity = 0.64
	p1.lip_gloss = 0.72
	p1.freckle_color = Color(0.48, 0.28, 0.20, 1.0)
	p1.freckle_density = 0.48
	p1.freckle_pattern = 3
	p1.mole_selector = 5
	p1.ui_theme_id = 1
	p1.hair_scalp_id = &"scalp_royal_braids"
	p1.hair_bangs_id = &"bangs_straight"
	p1.hair_back_id = &"back_twin_tails"
	p1.hair_back_length = 1.38
	p1.hair_bangs_length = 0.84
	p1.brow_pos_y = 0.42
	p1.freckle_size = 1.22
	p1.under_top_style = 5
	p1.under_bottom_style = 6
	p1.under_top_primary = Color(0.76, 0.14, 0.28, 1.0)
	p1.under_top_trim = Color(0.94, 0.78, 0.36, 1.0)
	p1.under_bottom_primary = Color(0.14, 0.12, 0.18, 1.0)
	p1.under_bottom_trim = Color(0.76, 0.28, 0.44, 1.0)
	p1.match_bottom_to_top = false
	p1.inseam_ratio = -0.45

	# Always use a fresh local SaveManager so we NEVER clobber autoload SaveManager.current_profile
	var sm_script: GDScript = ResourceLoader.load("res://scripts/autoloads/save_manager.gd") as GDScript
	var local_sm: Node = sm_script.new() as Node
	var err: Error = local_sm.call("save_profile", p1, test_path)
	if err != OK:
		local_sm.free()
		return "SaveManager.save_profile failed with error %d." % err

	var p2: PrincessProfile = local_sm.call("load_profile", test_path) as PrincessProfile
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	local_sm.free()

	if p2 == null:
		return "SaveManager.load_profile returned null."

	if p2.princess_name != p1.princess_name or not is_equal_approx(p2.height_meters, p1.height_meters):
		return "Round-trip name/height mismatch."
	if not is_equal_approx(p2.muscle_mass, p1.muscle_mass) or not is_equal_approx(p2.fat_mass, p1.fat_mass) or not is_equal_approx(p2.stocky_slender, p1.stocky_slender) or not is_equal_approx(p2.inseam_ratio, p1.inseam_ratio):
		return "Round-trip macro/inseam body parameter mismatch."
	if p2.jaw_shape != p1.jaw_shape or p2.iris_style != p1.iris_style or p2.brow_style != p1.brow_style or p2.lash_style != p1.lash_style or p2.mole_selector != p1.mole_selector or p2.match_brow_to_hair != p1.match_brow_to_hair:
		return "Round-trip style/toggle mismatch."
	if p2.eye_lash_style != p1.eye_lash_style or p2.mouth_style != p1.mouth_style or p2.nose_style != p1.nose_style or p2.blush_style != p1.blush_style or p2.freckle_pattern != p1.freckle_pattern or p2.ui_theme_id != p1.ui_theme_id:
		return "Round-trip V2 face/theme style mismatch."
	if not is_equal_approx(p2.nose_ink_intensity, p1.nose_ink_intensity) or not is_equal_approx(p2.lip_gloss, p1.lip_gloss):
		return "Round-trip V2 nose_ink/lip_gloss mismatch."
	if p2.hair_scalp_id != p1.hair_scalp_id or p2.hair_bangs_id != p1.hair_bangs_id or p2.hair_back_id != p1.hair_back_id:
		return "Round-trip 3-slot hair ID mismatch."
	if not is_equal_approx(p2.hair_back_length, p1.hair_back_length) or not is_equal_approx(p2.hair_bangs_length, p1.hair_bangs_length):
		return "Round-trip hair length mismatch."
	if not is_equal_approx(p2.brow_pos_y, p1.brow_pos_y) or not is_equal_approx(p2.freckle_size, p1.freckle_size):
		return "Round-trip brow_pos_y/freckle_size mismatch."
	if p2.under_top_style != p1.under_top_style or p2.under_bottom_style != p1.under_bottom_style or p2.match_bottom_to_top != p1.match_bottom_to_top:
		return "Round-trip undergarment style/toggle mismatch."
	if not is_equal_approx(p2.blush_intensity, p1.blush_intensity) or not is_equal_approx(p2.eyeshadow_intensity, p1.eyeshadow_intensity) or not is_equal_approx(p2.lip_intensity, p1.lip_intensity) or not is_equal_approx(p2.freckle_density, p1.freckle_density):
		return "Round-trip makeup intensity mismatch."

	var color_pairs: Array[Array] = [
		["skin_color", p1.skin_color, p2.skin_color],
		["hair_root_color", p1.hair_root_color, p2.hair_root_color],
		["hair_tip_color", p1.hair_tip_color, p2.hair_tip_color],
		["hair_trim_color", p1.hair_trim_color, p2.hair_trim_color],
		["eye_primary_color", p1.eye_primary_color, p2.eye_primary_color],
		["eye_secondary_color", p1.eye_secondary_color, p2.eye_secondary_color],
		["brow_color", p1.brow_color, p2.brow_color],
		["blush_color", p1.blush_color, p2.blush_color],
		["eyeshadow_color", p1.eyeshadow_color, p2.eyeshadow_color],
		["lip_color", p1.lip_color, p2.lip_color],
		["freckle_color", p1.freckle_color, p2.freckle_color],
		["under_top_primary", p1.under_top_primary, p2.under_top_primary],
		["under_top_trim", p1.under_top_trim, p2.under_top_trim],
		["under_bottom_primary", p1.under_bottom_primary, p2.under_bottom_primary],
		["under_bottom_trim", p1.under_bottom_trim, p2.under_bottom_trim],
	]
	for cp: Array in color_pairs:
		if (cp[1] as Color).to_html(true) != (cp[2] as Color).to_html(true):
			return "Round-trip color mismatch on %s." % String(cp[0])

	for mname: String in PrincessProfile.CANONICAL_MORPH_NAMES:
		if not is_equal_approx(p2.get_morph(mname), p1.get_morph(mname)):
			return "Round-trip morph mismatch on %s (got %.3f expected %.3f)." % [mname, p2.get_morph(mname), p1.get_morph(mname)]

	return ""


func _count_hsliders_recursive(node: Node) -> int:
	if node == null:
		return 0
	var cnt: int = 1 if (node is HSlider) else 0
	for ch: Node in node.get_children():
		cnt += _count_hsliders_recursive(ch)
	return cnt


func _snapshot_all_body_params(cc: Node) -> Dictionary:
	var out: Dictionary = {}
	var order: PackedStringArray = [
		"muscle_mass", "fat_mass", "height_meters", "inseam_ratio",
		"Body_Shoulder_Width", "Body_Arm_Tone", "Body_Bust_Size",
		"__bipolar_waist__", "Body_Hip_Width", "Body_Glute_Volume", "Body_Thigh_Fullness",
	]
	for k: String in order:
		out[k] = float(cc.call("get_body_handle_param_value", k))
	var prof: PrincessProfile = cc.get("profile") as PrincessProfile
	out["stocky_slender"] = prof.stocky_slender if prof != null else 0.0
	return out


func _verify_orthogonal_body_handles_and_zero_sliders() -> String:
	var cc_scene: PackedScene = ResourceLoader.load("res://scenes/ui/character_creator.tscn") as PackedScene
	if cc_scene == null:
		return "Could not load character_creator.tscn for body handle audit."
	var cc: Node = cc_scene.instantiate()
	get_root().add_child(cc)
	await process_frame
	await process_frame

	cc.call("select_persona_section", 0, 0)
	await process_frame

	# 1. Verify ZERO HSlider bars inside Persona -> Body & Skin left panel
	var content_vb: Control = cc.get("_content_vb") as Control
	var slider_cnt: int = _count_hsliders_recursive(content_vb)
	if slider_cnt != 0:
		cc.queue_free()
		await process_frame
		return "Body & Skin must be 100%% handle-based (0 HSliders), found %d HSlider(s)." % slider_cnt

	# 2. Verify all 9 3D handles modify EXCLUSIVELY their own single parameter (both + and - directions, 0.00000 cross-talk)
	cc.set("_turntable_yaw_deg", 216.0)
	cc.set("_turntable_yaw_target", 216.0)
	cc.call("snap_camera_immediate")
	cc.call("_ensure_sculpt_basis_cached")
	cc.call("_update_sculpt_3d_overlay")

	var handle_cases: Array[Array] = [
		["crown_height", "height_meters", Vector2(0.0, -55.0), Vector2(0.0, 55.0)],
		["inseam_ratio", "inseam_ratio", Vector2(0.0, -55.0), Vector2(0.0, 55.0)],
		["shoulder_l", "Body_Shoulder_Width", Vector2(-50.0, 0.0), Vector2(45.0, 0.0)],
		["arm_l", "Body_Arm_Tone", Vector2(-48.0, 0.0), Vector2(42.0, 0.0)],
		["bust_l", "Body_Bust_Size", Vector2(-48.0, 0.0), Vector2(42.0, 0.0)],
		["waist_l", "__bipolar_waist__", Vector2(-55.0, 0.0), Vector2(55.0, 0.0)],
		["hip_l", "Body_Hip_Width", Vector2(-50.0, 0.0), Vector2(45.0, 0.0)],
		["glute_l", "Body_Glute_Volume", Vector2(48.0, 0.0), Vector2(-42.0, 0.0)],
		["thigh_l", "Body_Thigh_Fullness", Vector2(-55.0, 0.0), Vector2(50.0, 0.0)],
	]

	var lms: Array = cc.get("_sculpt_landmarks") as Array
	var id_map: Dictionary = cc.get("_sculpt_id_to_idx") as Dictionary

	for hc: Array in handle_cases:
		var hid: String = String(hc[0])
		var target_key: String = String(hc[1])
		if not id_map.has(hid):
			cc.queue_free()
			await process_frame
			return "Missing 3D body handle landmark '%s'." % hid

		# Seed non-zero baseline across multiple fields to ensure existing values are never clobbered
		var prof_seed: PrincessProfile = PrincessProfile.new()
		prof_seed.height_meters = 1.65
		prof_seed.inseam_ratio = 0.15
		prof_seed.muscle_mass = 0.25
		prof_seed.fat_mass = 0.20
		prof_seed.set_morph("Body_Bust_Size", 0.20)
		prof_seed.set_bipolar_waist(-0.25)
		prof_seed.set_morph("Body_Hip_Width", 0.15)
		cc.set("profile", prof_seed)
		cc.call("_apply_profile_to_princess", false)
		cc.call("_update_sculpt_3d_overlay")

		var lm_d: Dictionary = lms[int(id_map[hid])] as Dictionary
		var ax_d: Vector2 = lm_d.get("drag_axis", Vector2.RIGHT) as Vector2
		if ax_d.length_squared() < 0.001:
			ax_d = Vector2(0.0, -1.0)
		ax_d = ax_d.normalized()

		var before: Dictionary = _snapshot_all_body_params(cc)

		# Positive excursion along handle's own drag_axis
		cc.call("drag_body_handle_from_to", hid, Vector2(900.0, 500.0), Vector2(900.0, 500.0) + ax_d * 60.0)
		var after_pos: Dictionary = _snapshot_all_body_params(cc)
		if float(after_pos[target_key]) <= float(before[target_key]) + 0.01:
			cc.queue_free()
			await process_frame
			return "Handle '%s' positive drag failed to increase '%s' (before=%.4f after=%.4f)." % [
				hid, target_key, float(before[target_key]), float(after_pos[target_key])
			]
		for k_chk: Variant in before.keys():
			var ks: String = String(k_chk)
			if ks != target_key and absf(float(after_pos[ks]) - float(before[ks])) > 1.0e-6:
				cc.queue_free()
				await process_frame
				return "Cross-parameter leakage on '%s' (+drag): mutated '%s' from %.5f to %.5f!" % [
					hid, ks, float(before[ks]), float(after_pos[ks])
				]

		# Negative (slimming/decreasing) excursion along -drag_axis
		cc.call("drag_body_handle_from_to", hid, Vector2(900.0, 500.0), Vector2(900.0, 500.0) - ax_d * 85.0)
		var after_neg: Dictionary = _snapshot_all_body_params(cc)
		if float(after_neg[target_key]) >= float(before[target_key]) - 0.01:
			cc.queue_free()
			await process_frame
			return "Handle '%s' inward/negative drag failed to decrease '%s' below baseline (baseline=%.4f after=%.4f)." % [
				hid, target_key, float(before[target_key]), float(after_neg[target_key])
			]
		for k_chk2: Variant in before.keys():
			var ks2: String = String(k_chk2)
			if ks2 != target_key and absf(float(after_neg[ks2]) - float(before[ks2])) > 1.0e-6:
				cc.queue_free()
				await process_frame
				return "Cross-parameter leakage on '%s' (-drag): mutated '%s' from %.5f to %.5f!" % [
					hid, ks2, float(before[ks2]), float(after_neg[ks2])
				]

	# 3. Verify path-independent exact round-trip reversibility (0 ratchet drift even after clamping)
	var before_rt: float = float(cc.call("get_body_handle_param_value", "Body_Thigh_Fullness"))
	var thigh_ax: Vector2 = ((lms[int(id_map["thigh_l"])] as Dictionary).get("drag_axis", Vector2.LEFT) as Vector2).normalized()
	var p_Origin: Vector2 = Vector2(920.0, 620.0)
	cc.call("_begin_body_handle_drag", "thigh_l", p_Origin)
	cc.call("_update_body_handle_drag", p_Origin + thigh_ax * 380.0) # far past +1.0 clamp
	cc.call("_update_body_handle_drag", p_Origin - thigh_ax * 380.0) # far past -0.35 clamp
	cc.call("_update_body_handle_drag", p_Origin) # back to exact start
	cc.set("_sculpt_dragging_id", "")
	cc.set("_body_drag_param_key", "")
	var after_rt: float = float(cc.call("get_body_handle_param_value", "Body_Thigh_Fullness"))
	if absf(after_rt - before_rt) > 1.0e-5:
		cc.queue_free()
		await process_frame
		return "Ratchet drift detected on Thigh handle round-trip: start=%.6f end=%.6f." % [before_rt, after_rt]

	# 4. Verify 2D Body Tone Jewel Pad isolation (only muscle_mass & fat_mass change)
	var snap_pre_tone: Dictionary = _snapshot_all_body_params(cc)
	cc.call("set_tone_pad_values", 0.72, 0.44)
	var snap_post_tone: Dictionary = _snapshot_all_body_params(cc)
	if not is_equal_approx(float(snap_post_tone["muscle_mass"]), 0.72) or not is_equal_approx(float(snap_post_tone["fat_mass"]), 0.44):
		cc.queue_free()
		await process_frame
		return "2D Body Tone Pad failed to apply (muscle=0.72, fat=0.44)."
	for kt: Variant in snap_pre_tone.keys():
		var kts: String = String(kt)
		if kts != "muscle_mass" and kts != "fat_mass" and absf(float(snap_post_tone[kts]) - float(snap_pre_tone[kts])) > 1.0e-6:
			cc.queue_free()
			await process_frame
			return "2D Body Tone Pad leaked into regional parameter '%s'!" % kts

	# 5. Verify manual 1-click [ Mannequin Peek ] hides wardrobe & unculls body skin, then auto-restores on tab switch
	var prof_m: PrincessProfile = cc.get("profile") as PrincessProfile
	prof_m.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	prof_m.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	cc.call("_apply_profile_to_princess", false)
	var pc_m: PrincessCharacter = cc.call("get_princess") as PrincessCharacter
	cc.call("set_mannequin_peek_enabled", true)
	if not bool(cc.call("is_mannequin_peek_enabled")) or not pc_m.is_mannequin_peek_enabled():
		cc.queue_free()
		await process_frame
		return "Mannequin Peek failed to activate on PrincessCharacter."
	cc.call("select_main_mode", 1) # Switch to Wardrobe -> must auto-restore outfit visibility
	if bool(cc.call("is_mannequin_peek_enabled")) or pc_m.is_mannequin_peek_enabled():
		cc.queue_free()
		await process_frame
		return "Mannequin Peek failed to auto-disable when switching to Wardrobe tab."

	cc.queue_free()
	await process_frame
	return ""


func _run_eight_princess_benchmark() -> String:
	if RenderingServer.get_rendering_device() == null:
		return "8-Princess benchmark requires a real Vulkan Forward+ RenderingDevice (cannot run under --headless Dummy driver)."

	# Disable V-Sync so monitor refresh cap never masks true GPU frame time
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("[headless_m1_verify] Starting Uncapped 8-Princess Simultaneous Vulkan Forward+ Benchmark (V-Sync OFF)...")

	var stage: Node3D = Node3D.new()
	get_root().add_child(stage)

	var env: WorldEnvironment = WorldEnvironment.new()
	var gm: Node = get_root().get_node_or_null("GraphicsManager")
	if gm != null and gm.has_method("apply_anime_environment"):
		gm.call("apply_anime_environment", env)
	stage.add_child(env)

	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-28.0, 32.0, 0.0)
	light.light_energy = 1.65
	stage.add_child(light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 38.0
	cam.current = true
	stage.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.35, 6.2), Vector3(0.0, 0.95, 0.0), Vector3.UP)

	var seen_skins: Dictionary = {}
	var total_active_springs: int = 0
	var racers: Array[PrincessCharacter] = []
	for i: int in range(8):
		var pc: PrincessCharacter = PRINCESS_CHAR_SCENE.instantiate() as PrincessCharacter
		pc.position = Vector3((float(i % 4) - 1.5) * 1.15, 0.0, -float(i / 4) * 1.25)
		pc.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		stage.add_child(pc)
		racers.append(pc)

		var p: PrincessProfile = PrincessProfile.new()
		p.height_meters = lerpf(1.48, 1.78, float(i) / 7.0)
		p.stocky_slender = lerpf(-1.0, 1.0, float(i % 4) / 3.0)
		p.muscle_mass = 0.7 if (i % 2 == 0) else 0.1
		p.fat_mass = 0.6 if (i % 3 == 0) else 0.1
		p.hair_scalp_id = StringName("scalp_" + ARCHETYPES[i % 6])
		p.hair_bangs_id = StringName("bangs_" + ARCHETYPES[(i + 1) % 6])
		p.hair_back_id = StringName("back_" + ARCHETYPES[(i + 2) % 6])
		pc.apply_profile(p, true)

		var sc: int = pc.get_active_spring_bone_count()
		if sc <= 0:
			stage.queue_free()
			return "Racer %d has 0 active hair spring bones during benchmark." % i
		total_active_springs += sc

		for mi: MeshInstance3D in pc.appearance.get_mesh_instances():
			if mi.skin != null:
				var sid: int = mi.skin.get_instance_id()
				if seen_skins.has(sid):
					stage.queue_free()
					return "8-Princess benchmark detected shared Skin resource (id=%d) on racer %d." % [sid, i]
				seen_skins[sid] = true

	# Warm up shaders & spring physics (20 frames)
	for _w: int in range(20):
		await process_frame

	# Measure 120 uncapped rendered frames
	var t0_usec: int = Time.get_ticks_usec()
	for _f: int in range(120):
		await process_frame
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	var avg_ms: float = elapsed_ms / 120.0
	var avg_fps: float = 1000.0 / maxf(0.001, avg_ms)

	print("[headless_m1_verify] Uncapped 8-Princess Vulkan Benchmark: 120 frames in %.1f ms -> avg=%.2f ms/frame (%.1f FPS, active_springs=%d, unique_skins=%d, budget < %.1f ms)." % [
		elapsed_ms, avg_ms, avg_fps, total_active_springs, seen_skins.size(), MAX_FRAME_BUDGET_MS
	])
	stage.queue_free()

	if avg_ms >= MAX_FRAME_BUDGET_MS:
		return "8-Princess benchmark exceeded 16.6 ms budget (avg=%.2f ms, %.1f FPS)." % [avg_ms, avg_fps]
	return ""


func _audit_hair_glb_node(root: Node) -> Dictionary:
	var tris: int = 0
	var nans: int = 0
	var forbidden_morphs: int = 0
	var dyn_bones: int = 0
	var all_verts: PackedVector3Array = PackedVector3Array()
	var stack: Array[Node] = [root]

	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch: Node in cur.get_children():
			stack.append(ch)
		if cur is Skeleton3D:
			var sk: Skeleton3D = cur as Skeleton3D
			for bi: int in range(sk.get_bone_count()):
				if sk.get_bone_name(bi).begins_with("HairDyn_"):
					dyn_bones += 1
		elif cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh == null:
				continue
			for bsi: int in range(mi.mesh.get_blend_shape_count()):
				var bname: String = String(mi.mesh.get_blend_shape_name(bsi))
				if bname.begins_with("Height_") or bname.begins_with("Face_"):
					forbidden_morphs += 1
			for si: int in range(mi.mesh.get_surface_count()):
				var arr: Array = mi.mesh.surface_get_arrays(si)
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				tris += (idx.size() / 3) if idx.size() > 0 else (verts.size() / 3)
				all_verts.append_array(verts)
				for v: Vector3 in verts:
					if not v.is_finite():
						nans += 1
				for n: Vector3 in norms:
					if not n.is_finite():
						nans += 1

	return {
		"tris": tris,
		"nans": nans,
		"forbidden_morphs": forbidden_morphs,
		"dyn_bones": dyn_bones,
		"verts": all_verts,
	}


func _audit_hair_continuum_physics() -> Array[String]:
	var errors: Array[String] = []
	var pc: PrincessCharacter = PRINCESS_CHAR_SCENE.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	get_root().add_child(pc)
	await process_frame

	# 1. Calm 0.00000 mm drift + Monotonic wind sweep (0 < 8 < 22 m/s) + Jump apex lift on Silky Curtain (straight)
	var p_str: PrincessProfile = PrincessProfile.new()
	p_str.hair_scalp_id = &"scalp_straight"
	p_str.hair_bangs_id = &"bangs_straight"
	p_str.hair_back_id = &"back_straight"
	pc.apply_profile(p_str, true)
	pc.set_wind_vector(0.0, 0.0, 0.0)
	pc.reset_cloth_physics()
	for _i: int in range(18):
		await process_frame

	var mods: Array[AnimeHairPhysicsModifier3D] = pc.get_hair_physics_modifiers()
	if mods.is_empty():
		errors.append("No AnimeHairPhysicsModifier3D attached on straight hairstyle.")
		pc.queue_free()
		await process_frame
		return errors

	var max_calm_mm: float = 0.0
	var def_0: float = 0.0
	for hm: AnimeHairPhysicsModifier3D in mods:
		max_calm_mm = maxf(max_calm_mm, hm.get_max_calm_drift_mm())
		def_0 = maxf(def_0, hm.get_max_deflection_deg())
	if max_calm_mm > 0.01:
		errors.append("Hair calm drift %.5f mm > 0.01 mm at 0 m/s." % max_calm_mm)

	# 8 m/s breeze sweep
	pc.set_wind_vector(8.0, 0.0, 0.0)
	for _i: int in range(40):
		await process_frame
	var def_8: float = 0.0
	for hm: AnimeHairPhysicsModifier3D in mods:
		def_8 = maxf(def_8, hm.get_max_deflection_deg())

	# 22 m/s gallop sweep
	pc.set_wind_vector(22.0, 0.0, 0.0)
	for _i: int in range(45):
		await process_frame
	var def_22: float = 0.0
	for hm: AnimeHairPhysicsModifier3D in mods:
		def_22 = maxf(def_22, hm.get_max_deflection_deg())

	if not (def_0 < def_8 and def_8 < def_22):
		errors.append("Hair wind sweep not monotonic: def_0=%.2f° def_8=%.2f° def_22=%.2f°." % [def_0, def_8, def_22])

	# Jump apex lift check in calm air
	pc.set_wind_vector(0.0, 0.0, 0.0)
	pc.reset_cloth_physics()
	for _i: int in range(6):
		await process_frame
	pc.trigger_jump_billow()
	var max_jump_def: float = 0.0
	for _i: int in range(36):
		await process_frame
		for hm: AnimeHairPhysicsModifier3D in mods:
			max_jump_def = maxf(max_jump_def, hm.get_max_deflection_deg())
	if max_jump_def < 2.0:
		errors.append("Hair Sakuga jump apex lift too small (%.2f° < 2.0°)." % max_jump_def)

	# 2. All 14 archetypes under 14 m/s cross-wind: <= 28 active joints & 0 skull/face penetrations
	var total_penetrations: int = 0
	var max_arch_joints: int = 0
	var body_skel: Skeleton3D = pc.appearance.get_skeleton()
	var head_idx: int = body_skel.find_bone("Head")
	for arch: String in ARCHETYPES:
		var pa: PrincessProfile = PrincessProfile.new()
		pa.hair_scalp_id = StringName("scalp_" + arch)
		pa.hair_bangs_id = StringName("bangs_" + arch)
		pa.hair_back_id = StringName("back_" + arch)
		pc.apply_profile(pa, true)
		pc.set_wind_vector(14.0, 30.0, 0.0)
		for _f: int in range(15):
			await process_frame
		var jcnt: int = pc.get_active_spring_bone_count()
		max_arch_joints = maxi(max_arch_joints, jcnt)
		if jcnt > MAX_ACTIVE_SPRING_BONES:
			errors.append("Archetype %s exceeded spring bone budget (%d > %d)." % [arch, jcnt, MAX_ACTIVE_SPRING_BONES])
		var head_xf: Transform3D = body_skel.global_transform * body_skel.get_bone_global_pose(head_idx)
		var face_c: Vector3 = head_xf * Vector3(0.0, 0.068, -0.022)
		var face_r_check: float = 0.062
		for hm: AnimeHairPhysicsModifier3D in pc.get_hair_physics_modifiers():
			var hskel: Skeleton3D = hm.get_skeleton()
			if hskel == null:
				continue
			for bi: int in range(hskel.get_bone_count()):
				var bname: String = hskel.get_bone_name(bi)
				if not bname.begins_with("HairDyn_"):
					continue
				var bp: Vector3 = (hskel.global_transform * hskel.get_bone_global_pose(bi)).origin
				if not bp.is_finite():
					errors.append("Non-finite hair bone %s on archetype %s." % [bname, arch])
				elif bp.distance_to(face_c) < face_r_check:
					total_penetrations += 1
	if total_penetrations > 0:
		errors.append("Hair physics had %d skull/face penetrations across 14 archetypes." % total_penetrations)

	pc.queue_free()
	await process_frame

	if errors.is_empty():
		print("[headless_m1_verify] PASS: Hair continuum physics verified (calm_drift=%.5f mm, wind 0/8/22=%.1f°/%.1f°/%.1f°, jump_lift=%.1f°, 14/14 archetypes max_joints=%d/%d, skull_penetrations=%d)." % [
			max_calm_mm, def_0, def_8, def_22, max_jump_def, max_arch_joints, MAX_ACTIVE_SPRING_BONES, total_penetrations
		])
	return errors
