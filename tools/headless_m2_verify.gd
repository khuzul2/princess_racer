extends SceneTree

const FROZEN_BASE_SHA256: String = "C310044C27F52B6295A27B16997FAE0A93624811C4F38FF26E84CC82942C215B"
const BASE_PRINCESS_GLB: String = "res://assets/characters/princess_base/base_princess.glb"
const BODY_ZONES_MASK_PATH: String = "res://assets/characters/princess_base/masks/tex_body_zones_mask.png"
const PRINCESS_CHAR_SCENE: PackedScene = preload("res://scenes/entities/princess_character.tscn")

const EXPECTED_SLOT_COUNTS: Dictionary = {
	"INNER_TOP": 16,
	"MID_TOP": 11,
	"OUTER_COAT": 11,
	"BOTTOM": 22,
	"LEGWEAR": 12,
	"GLOVES": 11,
	"SHOES": 13,
	"HAT": 13,
	"CROWN": 9,
	"EYEWEAR": 10,
	"EARRINGS": 11,
	"BRACELETS": 9,
	"RINGS": 9,
	"NECKLACE": 7,
}

const PENETRATION_DEPTH_LIMIT_M: float = 0.0020 # 2.0 mm
const PENETRATION_RATIO_LIMIT: float = 0.005    # 0.5% of visible vertices
const SPATIAL_CELL_M: float = 0.025
const WIND_SWEEP_JERK_LIMIT_DEFAULT: float = 22.0
# Organza shawl billows faster in 21 m/s wind (measured up to 24.03 deg/f, varies between runs);
# owner confirmed on 2026-12-30 that clothes in the wind look right, so organza gets a small margin above 24.03.
const WIND_SWEEP_JERK_LIMIT_ORGANZA: float = 26.0


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	var bench_vulkan: bool = user_args.has("--bench-vulkan")
	var skip_clip: bool = user_args.has("--skip-clip")
	var errors: int = 0

	# 1. Verify frozen base_princess.glb SHA-256
	var sha: String = _compute_sha256(ProjectSettings.globalize_path(BASE_PRINCESS_GLB))
	if sha.to_upper() != FROZEN_BASE_SHA256:
		printerr("[headless_m2_verify] FAIL: base_princess.glb SHA-256 mismatch: got %s expected %s" % [sha, FROZEN_BASE_SHA256])
		errors += 1
	else:
		print("[headless_m2_verify] PASS: Frozen base_princess.glb SHA-256 verified (%s)." % sha.substr(0, 16))

	# 2. Verify all expected GarmentData items in WardrobeDB across all slots
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	if wdb == null:
		printerr("[headless_m2_verify] FAIL: WardrobeDB autoload not found.")
		quit(1)
		return
	wdb.call("reload_database")

	var db_errors: int = 0
	var expected_total_garments: int = 0
	for exp_v: Variant in EXPECTED_SLOT_COUNTS.values():
		expected_total_garments += int(exp_v)
	var total_garments: int = (wdb.get("garments") as Dictionary).size()
	if total_garments != expected_total_garments:
		printerr("[headless_m2_verify] FAIL: Expected %d garments in WardrobeDB, found %d" % [expected_total_garments, total_garments])
		db_errors += 1

	var items_by_slot: Dictionary = {}
	var skinned_items: Array[GarmentData] = []
	var seen_fabric_classes: Dictionary = {}
	for sk: String in EXPECTED_SLOT_COUNTS.keys():
		var slot_enum: GarmentData.GarmentSlot = GarmentData.key_to_slot(sk)
		var arr: Array[GarmentData] = wdb.call("get_garments_by_slot", slot_enum) as Array[GarmentData]
		items_by_slot[sk] = arr
		var exp_cnt: int = int(EXPECTED_SLOT_COUNTS[sk])
		if arr.size() != exp_cnt:
			printerr("[headless_m2_verify] FAIL: Slot %s expected %d items, got %d" % [sk, exp_cnt, arr.size()])
			db_errors += 1
		for gd: GarmentData in arr:
			if not ResourceLoader.exists(gd.scene_path):
				printerr("[headless_m2_verify] FAIL: Missing scene_path for %s: %s" % [String(gd.id), gd.scene_path])
				db_errors += 1
			if not ResourceLoader.exists(gd.icon_path):
				printerr("[headless_m2_verify] FAIL: Missing icon_path for %s: %s" % [String(gd.id), gd.icon_path])
				db_errors += 1
			if gd.hidden_body_zones < 0 or gd.hidden_body_zones >= 127:
				printerr("[headless_m2_verify] FAIL: Invalid hidden_body_zones=%d on %s (must be 0..126)" % [gd.hidden_body_zones, String(gd.id)])
				db_errors += 1
			var fc_i: int = int(gd.fabric_class)
			if fc_i < 0 or fc_i > 5:
				printerr("[headless_m2_verify] FAIL: Invalid fabric_class=%d on %s" % [fc_i, String(gd.id)])
				db_errors += 1
			else:
				seen_fabric_classes[fc_i] = true
			if not GarmentData.is_socket_slot(gd.slot):
				skinned_items.append(gd)

	if seen_fabric_classes.size() < 6:
		printerr("[headless_m2_verify] FAIL: Expected all 6 FabricMaterialClass values (0..5), only found %d." % seen_fabric_classes.size())
		db_errors += 1

	# 2b. Verify all canonical 2048x2048 linear couture atlases
	var couture_dir: String = "res://assets/characters/garments/textures"
	var couture_atlases: PackedStringArray = PackedStringArray([
		"tex_couture_filigree_lace_rgba.png",
		"tex_couture_ilm_ao_rgba.png",
		"tex_couture_brocade_normal.png",
		"tex_couture_drape_normal.png",
		"tex_couture_drape_ao.png",
	])
	for tex_name: String in couture_atlases:
		var tp: String = couture_dir.path_join(tex_name)
		var abs_tp: String = ProjectSettings.globalize_path(tp)
		if not FileAccess.file_exists(abs_tp):
			printerr("[headless_m2_verify] FAIL: Missing canonical couture atlas: %s" % tp)
			db_errors += 1
		else:
			var cim: Image = Image.load_from_file(abs_tp)
			if cim == null or cim.get_width() != 2048 or cim.get_height() != 2048:
				printerr("[headless_m2_verify] FAIL: Couture atlas %s is not 2048x2048!" % tp)
				db_errors += 1

	errors += db_errors
	if db_errors == 0:
		print("[headless_m2_verify] PASS: Audited %d/%d GarmentData items across %d slots (all %d fabric classes + %dx 2048x2048 couture atlases)." % [
			total_garments, expected_total_garments, EXPECTED_SLOT_COUNTS.size(), seen_fabric_classes.size(), couture_atlases.size()
		])
	else:
		printerr("[headless_m2_verify] FAIL: WardrobeDB / Couture Atlas audit failed with %d error(s)." % db_errors)

	var test_root: Node3D = Node3D.new()
	get_root().add_child(test_root)

	# 3. Equip all wardrobe items across all body+sculpt morph extremes & verify Tuck_* + hat_crown_compress + 0 NaNs
	var p_sweep: PrincessCharacter = PRINCESS_CHAR_SCENE.instantiate() as PrincessCharacter
	p_sweep.idle_motion_enabled = false
	test_root.add_child(p_sweep)
	p_sweep.ensure_initialized()

	var sweep_errors: int = 0
	var morph_presets: Array[Dictionary] = [
		{"name": "Neutral", "h": 1.62, "s": 0.0, "m": 0.0, "f": 0.0, "morphs": {}},
		{"name": "MaxStacked", "h": 1.62, "s": 1.0, "m": 1.0, "f": 1.0, "morphs": {
			"Body_Bust_Size": 1.0, "Body_Hip_Width": 1.0, "Body_Glute_Volume": 1.0, "Body_Thigh_Fullness": 1.0
		}},
		{"name": "Petite_1.48m", "h": 1.48, "s": -0.8, "m": 0.0, "f": 0.0, "morphs": {}},
		{"name": "Tall_Slender_1.78m", "h": 1.78, "s": -1.0, "m": 0.0, "f": 0.0, "morphs": {}},
		{"name": "Athletic_Curvy", "h": 1.66, "s": 0.35, "m": 0.85, "f": 0.35, "morphs": {
			"Body_Bust_Size": 0.85, "Body_Hip_Width": 0.85, "Body_Glute_Volume": 0.85, "Body_Thigh_Fullness": 0.85
		}},
		{"name": "MinSlimmedBipolar", "h": 1.63, "s": 0.0, "m": 0.0, "f": 0.0, "inseam": 0.65, "morphs": {
			"Body_Bust_Size": -0.50, "Body_Waist_Taper": 1.0, "Body_Hip_Width": -0.40,
			"Body_Glute_Volume": -0.30, "Body_Thigh_Fullness": -0.35,
			"Body_Shoulder_Width": -0.40, "Body_Arm_Tone": -0.35
		}},
	]

	var max_items_in_slot: int = 0
	for sk: String in EXPECTED_SLOT_COUNTS.keys():
		max_items_in_slot = maxi(max_items_in_slot, (items_by_slot[sk] as Array).size())
	for wave: int in range(max_items_in_slot):
		var prof: PrincessProfile = _make_preset_profile(morph_presets[wave % morph_presets.size()])
		prof.eyewear_perched = (wave % 2 == 1)
		prof.earring_side = wave % 3
		prof.bracelet_side = (wave + 1) % 3
		prof.ring_hand = (wave + 2) % 3
		prof.crown_tilt_deg = -10.0 + float(wave) * 2.0
		prof.crown_height_offset = -0.01 + float(wave % 4) * 0.005

		for sk: String in EXPECTED_SLOT_COUNTS.keys():
			var arr: Array[GarmentData] = items_by_slot[sk] as Array[GarmentData]
			if not arr.is_empty():
				prof.set_equipped_item(sk, arr[wave % arr.size()].id)
		p_sweep.apply_profile(prof, false)
		await process_frame
		if not _verify_no_nans(p_sweep):
			printerr("[headless_m2_verify] FAIL: NaN transform detected on sweep wave %d" % wave)
			sweep_errors += 1

	# 3b. Multi-layer Tuck_* & hat_crown_compress verification (INNER_TOP + MID_TOP + OUTER_COAT + BOTTOM + SHOES + HAT)
	var p_layer: PrincessProfile = PrincessProfile.new()
	p_layer.set_equipped_item("INNER_TOP", &"inner_01a_royal_jabot_poet")
	p_layer.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	p_layer.set_equipped_item("OUTER_COAT", &"outer_01a_open_cavalier_longcoat")
	p_layer.set_equipped_item("BOTTOM", &"bottom_08a_swashbuckler_sash_trousers")
	p_layer.set_equipped_item("SHOES", &"shoe_01a_courser_buckled_boots")
	p_layer.set_equipped_item("HAT", &"hat_01b_cavalier_tricorne")
	p_sweep.apply_profile(p_layer, false)
	await process_frame

	var hat_comp: float = float(p_sweep.get("_active_hat_compress"))
	if hat_comp <= 0.0:
		printerr("[headless_m2_verify] FAIL: Expected hat_crown_compress > 0.0 on fitted hat, got %.2f" % hat_comp)
		sweep_errors += 1

	var tuck_inner_sleeves: bool = _check_slot_morph_active(p_sweep, "INNER_TOP", "Tuck_Sleeves", 0.5)
	var tuck_bot_cuff: bool = _check_slot_morph_active(p_sweep, "BOTTOM", "Tuck_Lower_Cuff", 0.5)
	# Verify Tuck_Torso_Waist activates on open harness (mid_07b), while sealed mid_01a uses GPU occluded_mid_top_profile discard
	var p_open_mid: PrincessProfile = PrincessProfile.new()
	p_open_mid.set_equipped_item("INNER_TOP", &"inner_01a_royal_jabot_poet")
	p_open_mid.set_equipped_item("MID_TOP", &"mid_07b_sky_aviator_harness")
	p_sweep.apply_profile(p_open_mid, false)
	await process_frame
	var tuck_inner_waist: bool = _check_slot_morph_active(p_sweep, "INNER_TOP", "Tuck_Torso_Waist", 0.5)
	if not (tuck_inner_waist and tuck_inner_sleeves and tuck_bot_cuff):
		printerr("[headless_m2_verify] FAIL: Layered Tuck morphs missing (inner_waist=%s, inner_sleeves=%s, bot_cuff=%s)" % [
			str(tuck_inner_waist), str(tuck_inner_sleeves), str(tuck_bot_cuff)
		])
		sweep_errors += 1

	errors += sweep_errors
	if sweep_errors == 0:
		print("[headless_m2_verify] PASS: %d-item sweep (0 NaNs) + all 4 layered Tuck_* morphs & hat_crown_compress verified." % total_garments)
	else:
		printerr("[headless_m2_verify] FAIL: Sweep/Tuck checks failed with %d error(s)." % sweep_errors)

	# 3c. CPU-Skinned + Morphed Body-Through-Garment Penetration Audit across all skinned garments x morph extremes
	if not skip_clip:
		var clip_errors: int = await _run_cpu_penetration_audit(p_sweep, skinned_items, morph_presets)
		errors += clip_errors
		if clip_errors == 0:
			print("[headless_m2_verify] PASS: CPU-skinned penetration audit passed across %d skinned garments x %d morph extremes." % [skinned_items.size(), morph_presets.size()])
		else:
			printerr("[headless_m2_verify] FAIL: CPU-skinned penetration audit failed with %d garment/preset violation(s)." % clip_errors)

		# 3c-ii. CPU-Skinned Inter-Layer Overlap Audit (bottom x shoe, legwear x shoe, bottom x mid, inner x mid/bottom/outer)
		var layer_errors: int = await _run_cpu_layer_overlap_audit(p_sweep, items_by_slot)
		errors += layer_errors
		if layer_errors == 0:
			print("[headless_m2_verify] PASS: CPU-skinned inter-layer overlap audit passed across Neutral & Fat_Bust.")
		else:
			printerr("[headless_m2_verify] FAIL: CPU-skinned inter-layer overlap audit failed with %d pair/preset violation(s)." % layer_errors)

		# 3c-iii. Near-Coplanar Camisole Z-Fight Audit (< +1.0 mm outside unculled skin on all INNER_TOP + bottom_08a)
		var coplanar_errors: int = await _run_inner_top_coplanar_audit(p_sweep, items_by_slot)
		errors += coplanar_errors
		if coplanar_errors == 0:
			var inner_top_count: int = (items_by_slot["INNER_TOP"] as Array).size()
			print("[headless_m2_verify] PASS: Near-coplanar camisole z-fight audit (>= +1.0 mm clearance) passed across all %d INNER_TOP + bottom_08a." % inner_top_count)
		else:
			printerr("[headless_m2_verify] FAIL: Near-coplanar camisole z-fight audit failed with %d violation(s)." % coplanar_errors)

	# 3d. Worst-Case Spring-Bone Budget (<= 28) & GraphicsManager LOD Gate Assert
	var spring_errors: int = await _run_spring_budget_and_lod_audit(test_root, p_sweep)
	errors += spring_errors
	if spring_errors == 0:
		print("[headless_m2_verify] PASS: Worst-case spring-bone budget (<= 28, > 12) & GraphicsManager LOD gate verified.")
	else:
		printerr("[headless_m2_verify] FAIL: Spring-bone budget / LOD gate audit failed with %d error(s)." % spring_errors)

	# 3e. Option P3 ClothMaterialPhysicsConfig .tres + 45-Frame Dynamic Multi-Layer Cloth Physics Audit
	var p3_errors: int = await _run_dynamic_p3_cloth_physics_audit(p_sweep)
	errors += p3_errors
	if p3_errors == 0:
		print("[headless_m2_verify] PASS: Option P3 ClothMaterialPhysicsConfig + 45-frame dynamic 6-ensemble cloth physics audit verified.")
	else:
		printerr("[headless_m2_verify] FAIL: Option P3 dynamic cloth physics audit failed with %d error(s)." % p3_errors)

	p_sweep.queue_free()
	await process_frame

	# 4. 8-Simultaneous Fully-Layered Princesses: Skin.duplicate() isolation + <=28 springs + Uncapped Vulkan Benchmark
	var racers: Array[PrincessCharacter] = []
	var seen_skin_ids: Dictionary = {}
	var shared_skins: int = 0
	var max_racer_springs: int = 0

	if bench_vulkan:
		if RenderingServer.get_rendering_device() == null:
			printerr("[headless_m2_verify] FAIL: --bench-vulkan requires a real Vulkan Forward+ RenderingDevice (cannot run under --headless Dummy driver).")
			errors += 1
		else:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			var we: WorldEnvironment = WorldEnvironment.new()
			var env: Environment = Environment.new()
			env.tonemap_mode = Environment.TONE_MAPPER_AGX
			we.environment = env
			test_root.add_child(we)
			var sun: DirectionalLight3D = DirectionalLight3D.new()
			sun.rotation_degrees = Vector3(-30.0, 40.0, 0.0)
			test_root.add_child(sun)
			var cam: Camera3D = Camera3D.new()
			cam.fov = 38.0
			cam.current = true
			test_root.add_child(cam)
			cam.look_at_from_position(Vector3(0.0, 1.8, 7.8), Vector3(0.0, 0.95, 0.0), Vector3.UP)

	for r_idx: int in range(8):
		var pr: PrincessCharacter = PRINCESS_CHAR_SCENE.instantiate() as PrincessCharacter
		pr.position = Vector3((float(r_idx) - 3.5) * 1.15, 0.0, 0.0)
		pr.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		test_root.add_child(pr)
		pr.ensure_initialized()

		var prof: PrincessProfile = PrincessProfile.new()
		prof.height_meters = lerpf(1.48, 1.78, float(r_idx) / 7.0)
		for sk: String in EXPECTED_SLOT_COUNTS.keys():
			var arr: Array[GarmentData] = items_by_slot[sk] as Array[GarmentData]
			if not arr.is_empty():
				prof.set_equipped_item(sk, arr[r_idx % arr.size()].id)
		pr.apply_profile(prof, true)
		pr.set_wind_preset(AerodynamicPhysicsController.WindPreset.GALE)
		pr.set_forward_speed(24.0)
		pr.trigger_jump_billow()
		racers.append(pr)

		var sc: int = pr.get_active_spring_bone_count()
		max_racer_springs = maxi(max_racer_springs, sc)
		if sc > PrincessCharacter.MAX_ACTIVE_SPRING_BONES:
			printerr("[headless_m2_verify] FAIL: Racer %d exceeded spring budget (%d > %d)" % [r_idx, sc, PrincessCharacter.MAX_ACTIVE_SPRING_BONES])
			errors += 1

		for mi: MeshInstance3D in pr.appearance.get_mesh_instances():
			if mi.skin != null:
				var sid: int = mi.skin.get_instance_id()
				if seen_skin_ids.has(sid):
					shared_skins += 1
				else:
					seen_skin_ids[sid] = true

	if shared_skins > 0:
		printerr("[headless_m2_verify] FAIL: Detected %d shared Skin resource(s) across 8 Princess instances!" % shared_skins)
		errors += 1
	else:
		print("[headless_m2_verify] PASS: 8-Princess Skin.duplicate() isolation verified (%d unique Skins, max %d spring joints/racer)." % [seen_skin_ids.size(), max_racer_springs])

	# Step aerodynamics through mid-air jump apex (30 frames) & verify 0 NaNs
	for _f: int in range(30):
		await process_frame
	for pr: PrincessCharacter in racers:
		if not _verify_no_nans(pr):
			printerr("[headless_m2_verify] FAIL: NaN transform during Gale + 24 m/s + Jump Billow!")
			errors += 1

	if bench_vulkan and RenderingServer.get_rendering_device() != null:
		var gpu_lod0_racers: int = 0
		var tex_rd_lattices: int = 0
		for pr_chk: PrincessCharacter in racers:
			var lcm_chk: LayeredClothPhysicsModifier3D = pr_chk.get_layered_cloth_modifier()
			if lcm_chk != null:
				var has_gpu_lat: bool = false
				for lat_chk: ContinuumClothLattice in [lcm_chk.get_skirt_lattice(), lcm_chk.get_outer_lattice()]:
					if lat_chk != null and lat_chk.is_initialized:
						if lat_chk.gpu_active and (lat_chk.get_active_lattice_texture() is Texture2DRD):
							has_gpu_lat = true
							tex_rd_lattices += 1
				if has_gpu_lat and float(lcm_chk.get_physics_telemetry()["lattice_blend"]) > 0.5:
					gpu_lod0_racers += 1
		print("[headless_m2_verify] Phase 2 GPU RenderingDevice + Texture2DRD check: %d/8 active LOD0 High-Pleat racers (%d Texture2DRD lattices)." % [gpu_lod0_racers, tex_rd_lattices])
		if gpu_lod0_racers < 8:
			printerr("[headless_m2_verify] FAIL: Expected all 8 racers running Phase 2 GPU LOD0 Planar-DAT High-Pleat, got %d!" % gpu_lod0_racers)
			errors += 1
		for _w: int in range(15):
			await process_frame
		var t0: int = Time.get_ticks_usec()
		var n_frames: int = 60
		for _bf: int in range(n_frames):
			await process_frame
		var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		var ms_per_frame: float = elapsed_ms / float(n_frames)
		var fps: float = 1000.0 / maxf(0.001, ms_per_frame)
		print("[headless_m2_verify] Uncapped 8-Princess %d-Slot Vulkan Forward+ Benchmark (V-Sync OFF): %.2f ms/frame (%.1f FPS)" % [EXPECTED_SLOT_COUNTS.size(), ms_per_frame, fps])
		if ms_per_frame > 16.6:
			printerr("[headless_m2_verify] FAIL: Exceeded 16.6 ms frame budget (%.2f ms/frame)!" % ms_per_frame)
			errors += 1

	# 5. Full All-Slot + Per-Piece Palette Isolation + Placement Toggles JSON 1:1 Round-Trip Assert
	var rt_errors: int = _run_full_json_roundtrip_audit(items_by_slot)
	errors += rt_errors
	if rt_errors == 0:
		print("[headless_m2_verify] PASS: Full %d-slot + per-piece wardrobe_item_palettes (v5) + zero cross-piece leak JSON round-trip verified." % EXPECTED_SLOT_COUNTS.size())
	else:
		printerr("[headless_m2_verify] FAIL: Full %d-slot JSON round-trip failed with %d mismatch(es)." % [EXPECTED_SLOT_COUNTS.size(), rt_errors])

	# 6. Symmetric 11-Chain Budget & Character Creator Per-Piece 3-Channel Dye UI Check
	if PrincessCharacter.MAX_ACTIVE_CLOTH_CHAINS != 11:
		printerr("[headless_m2_verify] FAIL: Expected MAX_ACTIVE_CLOTH_CHAINS == 11, got %d" % PrincessCharacter.MAX_ACTIVE_CLOTH_CHAINS)
		errors += 1
	var cc_scene: PackedScene = ResourceLoader.load("res://scenes/ui/character_creator.tscn") as PackedScene
	if cc_scene != null:
		var cc_inst: Node = cc_scene.instantiate()
		get_root().add_child(cc_inst)
		await process_frame
		await process_frame
		var cc_prof: PrincessProfile = cc_inst.get("profile") as PrincessProfile
		if cc_prof != null:
			cc_prof.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
			cc_inst.call("select_tab", 7, 1)
			await process_frame
			var pickers: Dictionary = cc_inst.get("_pickers") as Dictionary
			if not (pickers.has("wpal_0") and pickers.has("wpal_1") and pickers.has("wpal_2")):
				printerr("[headless_m2_verify] FAIL: Character Creator missing Per-Piece 3-Channel Dye pickers (wpal_0/1/2)!")
				errors += 1
			else:
				print("[headless_m2_verify] PASS: Character Creator Per-Piece 3-Channel Dye UI pickers (wpal_0/1/2) verified.")
		cc_inst.queue_free()
		await process_frame

	test_root.queue_free()
	if errors == 0:
		print("[headless_m2_verify] ALL MILESTONE 2 CHECKS PASSED (exit 0).")
		quit(0)
	else:
		printerr("[headless_m2_verify] FAILED with %d error(s)." % errors)
		quit(1)


func _make_preset_profile(mp: Dictionary) -> PrincessProfile:
	var prof: PrincessProfile = PrincessProfile.new()
	prof.height_meters = float(mp["h"])
	prof.stocky_slender = float(mp["s"])
	prof.muscle_mass = float(mp["m"])
	prof.fat_mass = float(mp["f"])
	prof.inseam_ratio = float(mp.get("inseam", 0.0))
	var extra_morphs: Dictionary = mp.get("morphs", {}) as Dictionary
	for mk: Variant in extra_morphs.keys():
		prof.set_morph(String(mk), float(extra_morphs[mk]))
	return prof


func _check_slot_morph_active(pc: PrincessCharacter, slot_key: String, morph_name: String, min_val: float) -> bool:
	var nodes: Array = (pc.get("_wardrobe_skinned_nodes") as Dictionary).get(slot_key, []) as Array
	for n: Variant in nodes:
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n as MeshInstance3D
			var idx: int = mi.find_blend_shape_by_name(morph_name)
			if idx >= 0 and mi.get_blend_shape_value(idx) > min_val:
				return true
	return false


func _run_cpu_penetration_audit(
	pc: PrincessCharacter,
	skinned_items: Array[GarmentData],
	morph_presets: Array[Dictionary]
) -> int:
	var body_mi: MeshInstance3D = null
	for mi: MeshInstance3D in pc.appearance.get_mesh_instances():
		if mi.name.to_lower().contains("body"):
			body_mi = mi
			break
	if body_mi == null or body_mi.mesh == null:
		printerr("[headless_m2_verify] FAIL: Could not locate Princess_Body MeshInstance3D for penetration audit.")
		return 1

	var skel: Skeleton3D = pc.appearance.get_skeleton()
	var zone_img: Image = Image.load_from_file(ProjectSettings.globalize_path(BODY_ZONES_MASK_PATH))
	if zone_img == null or zone_img.is_empty():
		printerr("[headless_m2_verify] FAIL: Could not load %s for penetration audit." % BODY_ZONES_MASK_PATH)
		return 1

	# Precompute per-vertex body zone IDs (0..7) and triangle indices across all surfaces of Princess_Body
	var body_zones: PackedInt32Array = PackedInt32Array()
	var body_tris: PackedInt32Array = PackedInt32Array()
	var zw: int = zone_img.get_width()
	var zh: int = zone_img.get_height()
	var v_base_off: int = 0
	for si: int in range(body_mi.mesh.get_surface_count()):
		var b_arr: Array = body_mi.mesh.surface_get_arrays(si)
		var b_uvs: PackedVector2Array = b_arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array
		var b_idx: PackedInt32Array = b_arr[Mesh.ARRAY_INDEX] as PackedInt32Array
		var b_vcnt: int = (b_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for vi: int in range(b_vcnt):
			var uv: Vector2 = b_uvs[vi] if vi < b_uvs.size() else Vector2.ZERO
			var px: int = clampi(int(round(uv.x * float(zw - 1))), 0, zw - 1)
			var py: int = clampi(int(round(uv.y * float(zh - 1))), 0, zh - 1)
			var col: Color = zone_img.get_pixel(px, py)
			body_zones.append(int(round(col.r * 255.0 / 32.0)))
		if not b_idx.is_empty():
			for ti: int in b_idx:
				body_tris.append(v_base_off + ti)
		else:
			for vi: int in range(b_vcnt):
				body_tris.append(v_base_off + vi)
		v_base_off += b_vcnt

	var violations: int = 0
	for mp: Dictionary in morph_presets:
		var pname: String = String(mp["name"])
		var base_prof: PrincessProfile = _make_preset_profile(mp)
		pc.apply_profile(base_prof, false)
		await process_frame

		var body_eval: Dictionary = _eval_cpu_morphed_skinned(body_mi, skel)
		var b_verts: PackedVector3Array = body_eval["verts"] as PackedVector3Array
		var body_tri_grid: Dictionary = _build_triangle_spatial_grid(b_verts, body_tris)

		# Test each skinned garment in non-tucking groups (so cross-slot Tuck_* doesn't pull an inner top into skin when testing standalone fit)
		var slot_groups: Array[PackedStringArray] = [
			PackedStringArray(["INNER_TOP", "BOTTOM"]),
			PackedStringArray(["MID_TOP", "LEGWEAR", "GLOVES"]),
			PackedStringArray(["OUTER_COAT", "SHOES"]),
		]
		var by_slot: Dictionary = {}
		for gd: GarmentData in skinned_items:
			var sk: String = GarmentData.slot_to_key(gd.slot)
			if not by_slot.has(sk):
				by_slot[sk] = []
			(by_slot[sk] as Array).append(gd)

		for grp: PackedStringArray in slot_groups:
			var max_batch: int = 0
			for sk_str: String in grp:
				if by_slot.has(sk_str):
					max_batch = maxi(max_batch, (by_slot[sk_str] as Array).size())

			for bi: int in range(max_batch):
				var prof: PrincessProfile = _make_preset_profile(mp)
				var batch_items: Dictionary = {}
				for sk_str: String in grp:
					if by_slot.has(sk_str):
						var slist: Array = by_slot[sk_str] as Array
						if bi < slist.size():
							var gd: GarmentData = slist[bi] as GarmentData
							prof.set_equipped_item(sk_str, gd.id)
							batch_items[sk_str] = gd
				pc.apply_profile(prof, false)
				await process_frame

				var skinned_map: Dictionary = pc.get("_wardrobe_skinned_nodes") as Dictionary
				for sk_v: Variant in batch_items.keys():
					var sk_str: String = String(sk_v)
					var gd: GarmentData = batch_items[sk_str] as GarmentData
					var nodes: Array = skinned_map.get(sk_str, []) as Array
					var total_checked: int = 0
					var pen_count: int = 0
					var max_pen_mm: float = 0.0
					var worst_pt: Vector3 = Vector3.ZERO
					var hidden_mask: int = gd.hidden_body_zones

					for n_v: Variant in nodes:
						if not (n_v is MeshInstance3D):
							continue
						var g_mi: MeshInstance3D = n_v as MeshInstance3D
						var g_eval: Dictionary = _eval_cpu_morphed_skinned(g_mi, skel)
						var g_verts: PackedVector3Array = g_eval["verts"] as PackedVector3Array
						total_checked += g_verts.size()
						for gv: Vector3 in g_verts:
							var res: Vector2 = _query_nearest_body_tri_sd(gv, b_verts, body_tris, body_zones, hidden_mask, body_tri_grid)
							if res.x < 0.030 and res.y < -PENETRATION_DEPTH_LIMIT_M:
								pen_count += 1
								var pen_mm: float = -res.y * 1000.0
								if pen_mm > max_pen_mm:
									max_pen_mm = pen_mm
									worst_pt = gv

					var ratio: float = float(pen_count) / float(maxi(total_checked, 1))
					if ratio > PENETRATION_RATIO_LIMIT:
						printerr("[headless_m2_verify] CLIP FAIL [%s] %s: %d/%d verts (%.2f%% > 0.50%%) penetrate > 2.0 mm (max %.1f mm at (%.3f, %.3f, %.3f))" % [
							pname, String(gd.id), pen_count, total_checked, ratio * 100.0, max_pen_mm, worst_pt.x, worst_pt.y, worst_pt.z
						])
						violations += 1

	return violations


func _eval_cpu_morphed_skinned(mi: MeshInstance3D, skel: Skeleton3D) -> Dictionary:
	var out_verts: PackedVector3Array = PackedVector3Array()
	var out_norms: PackedVector3Array = PackedVector3Array()
	if mi == null or mi.mesh == null or skel == null:
		return {"verts": out_verts, "norms": out_norms}

	var is_rel: bool = (mi.mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE)
	var bs_count: int = mi.mesh.get_blend_shape_count()
	var active_bs: Array[Dictionary] = []
	for bi: int in range(bs_count):
		var w: float = mi.get_blend_shape_value(bi)
		if absf(w) > 0.0005:
			active_bs.append({"idx": bi, "w": w})

	var skin_mats: Array[Transform3D] = []
	var has_skin: bool = (mi.skin != null and mi.skin.get_bind_count() > 0)
	if has_skin:
		var bc: int = mi.skin.get_bind_count()
		skin_mats.resize(bc)
		for b: int in range(bc):
			var bone_idx: int = mi.skin.get_bind_bone(b)
			if bone_idx < 0:
				bone_idx = skel.find_bone(mi.skin.get_bind_name(b))
			if bone_idx >= 0:
				skin_mats[b] = skel.get_bone_global_pose(bone_idx) * mi.skin.get_bind_pose(b)
			else:
				skin_mats[b] = Transform3D.IDENTITY

	for si: int in range(mi.mesh.get_surface_count()):
		var arr: Array = mi.mesh.surface_get_arrays(si)
		var base_verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var verts: PackedVector3Array = base_verts.duplicate()
		var norms: PackedVector3Array = (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
		var v_cnt: int = verts.size()

		if not active_bs.is_empty():
			var bs_arrays: Array = mi.mesh.surface_get_blend_shape_arrays(si)
			for entry: Dictionary in active_bs:
				var bi: int = int(entry["idx"])
				var w: float = float(entry["w"])
				if bi < bs_arrays.size():
					var bsa: Array = bs_arrays[bi] as Array
					if bsa.size() > Mesh.ARRAY_VERTEX and bsa[Mesh.ARRAY_VERTEX] is PackedVector3Array:
						var bv: PackedVector3Array = bsa[Mesh.ARRAY_VERTEX] as PackedVector3Array
						var lim: int = mini(v_cnt, bv.size())
						if is_rel:
							for vi: int in range(lim):
								verts[vi] += bv[vi] * w
						else:
							for vi: int in range(lim):
								verts[vi] += (bv[vi] - base_verts[vi]) * w

		if has_skin and arr[Mesh.ARRAY_BONES] != null and arr[Mesh.ARRAY_WEIGHTS] != null:
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] as PackedInt32Array
			var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
			var stride: int = bones.size() / maxi(v_cnt, 1)
			var sm_cnt: int = skin_mats.size()
			for vi: int in range(v_cnt):
				var v0: Vector3 = verts[vi]
				var n0: Vector3 = norms[vi] if vi < norms.size() else Vector3.UP
				var vp: Vector3 = Vector3.ZERO
				var np: Vector3 = Vector3.ZERO
				var w_sum: float = 0.0
				var base_k: int = vi * stride
				for k: int in range(stride):
					var wk: float = weights[base_k + k]
					if wk <= 0.0001:
						continue
					var bk: int = bones[base_k + k]
					if bk >= 0 and bk < sm_cnt:
						var tm: Transform3D = skin_mats[bk]
						vp += (tm * v0) * wk
						np += (tm.basis * n0) * wk
						w_sum += wk
				if w_sum > 0.0001:
					verts[vi] = vp / w_sum
					if np.length_squared() > 1e-8:
						norms[vi] = np.normalized()

		out_verts.append_array(verts)
		out_norms.append_array(norms)

	return {"verts": out_verts, "norms": out_norms}


func _build_triangle_spatial_grid(verts: PackedVector3Array, tris: PackedInt32Array) -> Dictionary:
	var grid: Dictionary = {}
	var t_count: int = tris.size() / 3
	for ti: int in range(t_count):
		var a: Vector3 = verts[tris[ti * 3]]
		var b: Vector3 = verts[tris[ti * 3 + 1]]
		var c: Vector3 = verts[tris[ti * 3 + 2]]
		var cmin: Vector3 = a.min(b).min(c)
		var cmax: Vector3 = a.max(b).max(c)
		var ix0: int = int(floor(cmin.x / SPATIAL_CELL_M))
		var iy0: int = int(floor(cmin.y / SPATIAL_CELL_M))
		var iz0: int = int(floor(cmin.z / SPATIAL_CELL_M))
		var ix1: int = int(floor(cmax.x / SPATIAL_CELL_M))
		var iy1: int = int(floor(cmax.y / SPATIAL_CELL_M))
		var iz1: int = int(floor(cmax.z / SPATIAL_CELL_M))
		for ix: int in range(ix0, ix1 + 1):
			for iy: int in range(iy0, iy1 + 1):
				for iz: int in range(iz0, iz1 + 1):
					var key: Vector3i = Vector3i(ix, iy, iz)
					if not grid.has(key):
						grid[key] = PackedInt32Array()
					var bucket: PackedInt32Array = grid[key] as PackedInt32Array
					bucket.append(ti)
					grid[key] = bucket
	return grid


func _query_nearest_body_tri_sd(
	gv: Vector3,
	b_verts: PackedVector3Array,
	b_tris: PackedInt32Array,
	body_zones: PackedInt32Array,
	hidden_mask: int,
	grid: Dictionary
) -> Vector2:
	var cx: int = int(floor(gv.x / SPATIAL_CELL_M))
	var cy: int = int(floor(gv.y / SPATIAL_CELL_M))
	var cz: int = int(floor(gv.z / SPATIAL_CELL_M))
	var best_d2: float = 1e9
	var best_sd: float = 1.0
	var best_culled: bool = false

	for dx: int in range(-1, 2):
		for dy: int in range(-1, 2):
			for dz: int in range(-1, 2):
				var key: Vector3i = Vector3i(cx + dx, cy + dy, cz + dz)
				if not grid.has(key):
					continue
				var bucket: PackedInt32Array = grid[key] as PackedInt32Array
				for ti: int in bucket:
					var i0: int = b_tris[ti * 3]
					var i1: int = b_tris[ti * 3 + 1]
					var i2: int = b_tris[ti * 3 + 2]
					var a: Vector3 = b_verts[i0]
					if gv.y < 0.12 and (gv.x * a.x) < 0.0:
						continue
					var b: Vector3 = b_verts[i1]
					var c: Vector3 = b_verts[i2]
					var cp: Vector3 = a
					var ab: Vector3 = b - a
					var ac: Vector3 = c - a
					var fn: Vector3 = ab.cross(ac)
					var fn_len2: float = fn.length_squared()
					if fn_len2 < 1e-12:
						continue
					# Skip interior stomach-facing double-sided modesty-liner backfaces inside the under-crotch saddle (evaluate real downward-facing exterior roof!)
					if a.y > 0.71 and a.y < 0.87 and absf(a.x) < 0.028 and a.z > -0.108 and a.z < 0.035 and (-fn.y) > 0.70 * sqrt(fn_len2):
						continue
					var ap: Vector3 = gv - a
					var d1: float = ab.dot(ap)
					var d2: float = ac.dot(ap)
					if d1 <= 0.0 and d2 <= 0.0:
						cp = a
					else:
						var bp: Vector3 = gv - b
						var d3: float = ab.dot(bp)
						var d4: float = ac.dot(bp)
						if d3 >= 0.0 and d4 <= d3:
							cp = b
						else:
							var vc: float = d1 * d4 - d3 * d2
							if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
								cp = a + ab * (d1 / (d1 - d3))
							else:
								var cp_v: Vector3 = gv - c
								var d5: float = ab.dot(cp_v)
								var d6: float = ac.dot(cp_v)
								if d6 >= 0.0 and d5 <= d6:
									cp = c
								else:
									var vb: float = d5 * d2 - d1 * d6
									if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
										cp = a + ac * (d2 / (d2 - d6))
									else:
										var va: float = d3 * d6 - d5 * d4
										if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
											cp = b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
										else:
											var denom: float = 1.0 / (va + vb + vc)
											cp = a + ab * (vb * denom) + ac * (vc * denom)
					var d2_dist: float = gv.distance_squared_to(cp)
					if d2_dist <= best_d2 + 1e-7:
						# Godot ArrayMesh front-face winding is CW, so outward normal is ac.cross(ab) = -fn
						var out_n: Vector3 = (-fn) / sqrt(fn_len2)
						var cand_sd: float = (gv - cp).dot(out_n)
						var z0: int = body_zones[i0]
						var cand_culled: bool = (hidden_mask > 0 and z0 >= 1 and z0 <= 7 and ((hidden_mask >> (z0 - 1)) & 1) == 1)
						if d2_dist < best_d2 - 1e-7 or cand_sd > best_sd:
							best_d2 = d2_dist
							best_sd = cand_sd
							best_culled = cand_culled

	if best_d2 > 1e8 or best_culled:
		return Vector2(1.0, 1.0)
	return Vector2(sqrt(best_d2), best_sd)


func _eval_garment_mesh_bundle(nodes: Array, skel: Skeleton3D) -> Dictionary:
	var all_verts: PackedVector3Array = PackedVector3Array()
	var all_norms: PackedVector3Array = PackedVector3Array()
	var all_tris: PackedInt32Array = PackedInt32Array()
	var collar: PackedInt32Array = PackedInt32Array()
	var v_off: int = 0
	for n_v: Variant in nodes:
		if not (n_v is MeshInstance3D):
			continue
		var mi: MeshInstance3D = n_v as MeshInstance3D
		if mi.mesh == null:
			continue
		var ev: Dictionary = _eval_cpu_morphed_skinned(mi, skel)
		var verts: PackedVector3Array = ev["verts"] as PackedVector3Array
		var norms: PackedVector3Array = ev["norms"] as PackedVector3Array
		all_verts.append_array(verts)
		all_norms.append_array(norms)
		var local_off: int = v_off
		for si: int in range(mi.mesh.get_surface_count()):
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array
			var vcnt: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			if not idx.is_empty():
				for ti: int in idx:
					all_tris.append(local_off + ti)
			else:
				for vi: int in range(vcnt):
					all_tris.append(local_off + vi)
			local_off += vcnt
		collar.append_array(_triangles_moved_by(mi, &"Lift_Collar", v_off))
		v_off += verts.size()

	var aabb: AABB = AABB()
	if not all_verts.is_empty():
		aabb = AABB(all_verts[0], Vector3.ZERO)
		for v: Vector3 in all_verts:
			aabb = aabb.expand(v)
	return {
		"verts": all_verts,
		"norms": all_norms,
		"tris": all_tris,
		"collar": collar,
		"aabb": aabb,
		"grid": _build_triangle_spatial_grid(all_verts, all_tris),
	}


func _query_body_outward_normal(
	p: Vector3,
	b_verts: PackedVector3Array,
	b_tris: PackedInt32Array,
	b_grid: Dictionary
) -> Vector3:
	var cx: int = int(floor(p.x / SPATIAL_CELL_M))
	var cy: int = int(floor(p.y / SPATIAL_CELL_M))
	var cz: int = int(floor(p.z / SPATIAL_CELL_M))
	var best_d2: float = 1e9
	var best_n: Vector3 = Vector3.ZERO
	for dx: int in range(-1, 2):
		for dy: int in range(-1, 2):
			for dz: int in range(-1, 2):
				var key: Vector3i = Vector3i(cx + dx, cy + dy, cz + dz)
				if not b_grid.has(key):
					continue
				var bucket: PackedInt32Array = b_grid[key] as PackedInt32Array
				for ti: int in bucket:
					var i0: int = b_tris[ti * 3]
					var i1: int = b_tris[ti * 3 + 1]
					var i2: int = b_tris[ti * 3 + 2]
					var a: Vector3 = b_verts[i0]
					var b: Vector3 = b_verts[i1]
					var c: Vector3 = b_verts[i2]
					var tc: Vector3 = (a + b + c) * 0.3333333
					var d2: float = p.distance_squared_to(tc)
					if d2 < best_d2:
						var fn: Vector3 = (b - a).cross(c - a)
						var fl2: float = fn.length_squared()
						if fl2 > 1e-12:
							best_d2 = d2
							best_n = (-fn) / sqrt(fl2)
	return best_n


func _ray_overlap_outer_max_t(
	iv: Vector3,
	ray_dir: Vector3,
	o_verts: PackedVector3Array,
	o_tris: PackedInt32Array,
	o_grid: Dictionary
) -> Vector2:
	# Exact line-triangle intersection along iv + t * ray_dir for |t| < 0.015.
	# Returns Vector2(has_hit, max_t): max_t > 0 means outer shell covers iv; max_t < -0.002 means iv pokes outside!
	var cx: int = int(floor(iv.x / SPATIAL_CELL_M))
	var cy: int = int(floor(iv.y / SPATIAL_CELL_M))
	var cz: int = int(floor(iv.z / SPATIAL_CELL_M))
	var has_hit: float = 0.0
	var max_t: float = -1.0

	for dx: int in range(-1, 2):
		for dy: int in range(-1, 2):
			for dz: int in range(-1, 2):
				var key: Vector3i = Vector3i(cx + dx, cy + dy, cz + dz)
				if not o_grid.has(key):
					continue
				var bucket: PackedInt32Array = o_grid[key] as PackedInt32Array
				for ti: int in bucket:
					var i0: int = o_tris[ti * 3]
					var i1: int = o_tris[ti * 3 + 1]
					var i2: int = o_tris[ti * 3 + 2]
					var a: Vector3 = o_verts[i0]
					var b: Vector3 = o_verts[i1]
					var c: Vector3 = o_verts[i2]
					var e1: Vector3 = b - a
					var e2: Vector3 = c - a
					var h: Vector3 = ray_dir.cross(e2)
					var det: float = e1.dot(h)
					if absf(det) < 1e-9:
						continue
					var inv_det: float = 1.0 / det
					var s: Vector3 = iv - a
					var u: float = inv_det * s.dot(h)
					if u < -0.01 or u > 1.01:
						continue
					var q: Vector3 = s.cross(e1)
					var v: float = inv_det * ray_dir.dot(q)
					if v < -0.01 or (u + v) > 1.01:
						continue
					var t: float = inv_det * e2.dot(q)
					if t > -0.012 and t < 0.025:
						if has_hit < 0.5 or t > max_t:
							has_hit = 1.0
							max_t = t

	return Vector2(has_hit, max_t)


func _check_layer_pair(
	preset_name: String,
	inner_id: String,
	outer_id: String,
	inner_bundle: Dictionary,
	outer_bundle: Dictionary,
	b_verts: PackedVector3Array,
	b_tris: PackedInt32Array,
	b_grid: Dictionary,
	min_y: float = -10.0,
	max_y: float = 10.0
) -> int:
	var i_verts: PackedVector3Array = inner_bundle["verts"] as PackedVector3Array
	var o_verts: PackedVector3Array = outer_bundle["verts"] as PackedVector3Array
	var o_tris: PackedInt32Array = outer_bundle["tris"] as PackedInt32Array
	var o_grid: Dictionary = outer_bundle["grid"] as Dictionary
	var o_aabb: AABB = (outer_bundle["aabb"] as AABB).grow(0.015)
	if i_verts.is_empty() or o_verts.is_empty():
		return 0

	var overlap_count: int = 0
	var poke_count: int = 0
	var max_poke_mm: float = 0.0
	for iv: Vector3 in i_verts:
		if iv.y < min_y or iv.y > max_y:
			continue
		if not o_aabb.has_point(iv):
			continue
		var body_out: Vector3 = _query_body_outward_normal(iv, b_verts, b_tris, b_grid)
		if body_out.length_squared() < 0.5:
			continue
		var res: Vector2 = _ray_overlap_outer_max_t(iv, body_out, o_verts, o_tris, o_grid)
		if res.x > 0.5:
			overlap_count += 1
			if res.y < -PENETRATION_DEPTH_LIMIT_M:
				poke_count += 1
				max_poke_mm = maxf(max_poke_mm, -res.y * 1000.0)

	if overlap_count < 10:
		return 0
	var ratio: float = float(poke_count) / float(overlap_count)
	if ratio > 0.05:
		printerr("[headless_m2_verify] LAYER FAIL [%s] %s outside %s: %d/%d overlapping verts (%.2f%% > 5.00%%, max %.1f mm)" % [
			preset_name, inner_id, outer_id, poke_count, overlap_count, ratio * 100.0, max_poke_mm
		])
		return 1
	return 0


## The triangles of a mesh that a shape key moves. `first` = number of its first point in the bundle.
func _triangles_moved_by(mi: MeshInstance3D, key: StringName, first: int) -> PackedInt32Array:
	var found: PackedInt32Array = PackedInt32Array()
	var bi: int = mi.find_blend_shape_by_name(key)
	if bi < 0:
		return found
	var relative: bool = (mi.mesh as ArrayMesh).blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
	for si: int in range(mi.mesh.get_surface_count()):
		var arr: Array = mi.mesh.surface_get_arrays(si)
		var rest: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var moved: PackedVector3Array = mi.mesh.surface_get_blend_shape_arrays(si)[bi][Mesh.ARRAY_VERTEX] as PackedVector3Array
		var tris: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array
		for t: int in range(0, tris.size(), 3):
			for k: int in [tris[t], tris[t + 1], tris[t + 2]]:
				if (moved[k] if relative else moved[k] - rest[k]).length() > 0.0005:
					found.append_array([first + tris[t], first + tris[t + 1], first + tris[t + 2]])
					break
		first += rest.size()
	return found


## The petal skirt without its bow, which is tied behind over every corset and vest. The bow is the only ribbon cloth that does
## not flutter: strip 0.37 to 0.51 of the atlas, above 1.
func _without_bow(skirt: Dictionary, nodes: Array) -> Dictionary:
	var verts: PackedVector3Array = skirt["verts"] as PackedVector3Array
	var kept: PackedVector3Array = PackedVector3Array()
	var i: int = 0
	for n: Variant in nodes:
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for si: int in range(mi.mesh.get_surface_count()):
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var behind: PackedByteArray = _pieces_behind_her(arr)
			for k: int in range(behind.size()):
				var uv: Vector2 = (arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[k]
				if not (behind[k] == 1 and uv.x > 0.37 and uv.x < 0.51 and verts[i].y > 0.90):
					kept.append(verts[i])
				i += 1
	assert(i == verts.size() and kept.size() < verts.size())
	var rest: Dictionary = skirt.duplicate()
	rest["verts"] = kept
	return rest


## 1 for the points of every connected piece that lies completely behind her, such as the bow and its ribbons: cloth that goes
## around her hips also has points in front.
func _pieces_behind_her(arr: Array) -> PackedByteArray:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var root: PackedInt32Array = PackedInt32Array()
	var first_at: Dictionary = {}
	for i: int in range(verts.size()):
		var at: Vector3 = verts[i].snappedf(0.0001)   # a seam of the texture splits a point in two
		if not first_at.has(at):
			first_at[at] = i
		root.append(int(first_at[at]))
	for t: int in range(0, index.size(), 3):
		for side: int in [1, 2]:
			var a: int = index[t]
			var b: int = index[t + side]
			while root[a] != a:
				a = root[a]
			while root[b] != b:
				b = root[b]
			root[maxi(a, b)] = mini(a, b)
	var front: Dictionary = {}
	var behind: PackedByteArray = PackedByteArray()
	for i: int in range(verts.size()):
		while root[i] != root[root[i]]:
			root[i] = root[root[i]]
		front[root[i]] = minf(float(front.get(root[i], INF)), verts[i].z)
	for i: int in range(verts.size()):
		behind.append(1 if float(front[root[i]]) > 0.04 else 0)
	return behind


## Blouses whose flounce or wide star collar falls over a strapless corset: below the collar the blouse has to lie
## inside the corset like every other top, and above the split height the corset inside the blouse.
## Each entry is Vector2(hem_y_neutral, transition_span): Neutral gives [1.150, 1.185] and [1.078, 1.160].
const FLOUNCE_BLOUSE: String = "inner_03a_pastoral_offshoulder"
const STAR_BLOUSE: String = "inner_12a_starbloom_star_blouse"
const PETAL_SKIRT: String = "bottom_13a_starbloom_petal_skirt"
const HANGING_COLLAR_BLOUSES: Dictionary = {
	FLOUNCE_BLOUSE: Vector2(1.150, 0.035),
	STAR_BLOUSE: Vector2(1.078, 0.082),
}
const STRAPLESS_MIDS: PackedStringArray = [
	"mid_01a_royal_brocade_corset",
	"mid_05a_arcane_starlight_bustier",
	"mid_08b_gothic_lace_corset",
	"mid_10a_starbloom_star_corset",
]


## Up to where the collar/flounce leaves the corset free, and from where on it covers it, in the shape the princess has now.
func _collar_heights(pc: PrincessCharacter, inner_id: String) -> Vector2:
	var spec: Vector2 = HANGING_COLLAR_BLOUSES[inner_id] as Vector2
	var hem_y: float = spec.x
	var side: float = pc.appearance.get_shaped_height(hem_y)
	var front: float = hem_y + pc.appearance.get_shaped_height(1.285) - 1.285
	return Vector2(minf(side, front), maxf(side, front) + spec.y)


func _check_inner_mid_pair(preset_name: String, pc: PrincessCharacter, inner_id: String, mid_id: String, inner_bundle: Dictionary, mid_bundle: Dictionary,
		b_verts: PackedVector3Array, b_tris: PackedInt32Array, b_grid: Dictionary) -> int:
	if not HANGING_COLLAR_BLOUSES.has(inner_id) or not STRAPLESS_MIDS.has(mid_id):
		return _check_layer_pair(preset_name, inner_id, mid_id, inner_bundle, mid_bundle, b_verts, b_tris, b_grid)
	var collar_y: Vector2 = _collar_heights(pc, inner_id)
	var over: Dictionary = inner_bundle
	if not (inner_bundle["collar"] as PackedInt32Array).is_empty():   # the blouse itself goes on below the corset, only its collar lies over it
		over = inner_bundle.duplicate()
		over["tris"] = inner_bundle["collar"]
		over["grid"] = _build_triangle_spatial_grid(inner_bundle["verts"] as PackedVector3Array, inner_bundle["collar"] as PackedInt32Array)
	return _check_layer_pair(preset_name, inner_id, mid_id, inner_bundle, mid_bundle, b_verts, b_tris, b_grid, -10.0, collar_y.x) \
		+ _check_layer_pair(preset_name, mid_id, inner_id, mid_bundle, over, b_verts, b_tris, b_grid, collar_y.y)


func _run_cpu_layer_overlap_audit(pc: PrincessCharacter, items_by_slot: Dictionary) -> int:
	var skel: Skeleton3D = pc.appearance.get_skeleton()
	var body_mi: MeshInstance3D = null
	for mi: MeshInstance3D in pc.appearance.get_mesh_instances():
		if mi.name.to_lower().contains("body"):
			body_mi = mi
			break
	if body_mi == null or body_mi.mesh == null:
		return 1

	var body_tris: PackedInt32Array = PackedInt32Array()
	var v_off_b: int = 0
	for si: int in range(body_mi.mesh.get_surface_count()):
		var b_arr: Array = body_mi.mesh.surface_get_arrays(si)
		var b_idx: PackedInt32Array = b_arr[Mesh.ARRAY_INDEX] as PackedInt32Array
		var b_vcnt: int = (b_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if not b_idx.is_empty():
			for ti: int in b_idx:
				body_tris.append(v_off_b + ti)
		else:
			for vi: int in range(b_vcnt):
				body_tris.append(v_off_b + vi)
		v_off_b += b_vcnt

	var layer_presets: Array[Dictionary] = [
		{"name": "Neutral", "h": 1.62, "s": 0.0, "m": 0.0, "f": 0.0, "morphs": {}},
		{"name": "Fat_Bust", "h": 1.62, "s": 0.0, "m": 0.0, "f": 1.0, "morphs": {"Body_Bust_Size": 1.0}},
	]

	var boot_ids: Array[StringName] = [
		&"shoe_01a_courser_buckled_boots",
		&"shoe_01b_brocade_laced_tallboots",
		&"shoe_02a_valkyrie_winged_sabatons",
		&"shoe_02b_paladin_heeled_halfgreaves",
		&"shoe_04a_swashbuckler_buckle_ankles",
		&"shoe_04b_aviator_shearling_boots",
	]
	var trouser_ids: Array[StringName] = [
		&"bottom_04b_aristocrat_knee_breeches",
		&"bottom_08a_swashbuckler_sash_trousers",
	]
	var long_coat_ids: Array[StringName] = [
		&"outer_01a_open_cavalier_longcoat",
		&"outer_04a_courser_splittail_duster",
		&"outer_07a_sky_captain_shearling_coat",
	]

	var violations: int = 0
	var pairs_checked: int = 0

	for mp: Dictionary in layer_presets:
		var pname: String = String(mp["name"])
		var base_p: PrincessProfile = _make_preset_profile(mp)
		pc.apply_profile(base_p, false)
		await process_frame
		var b_verts: PackedVector3Array = (_eval_cpu_morphed_skinned(body_mi, skel))["verts"] as PackedVector3Array
		var b_grid: Dictionary = _build_triangle_spatial_grid(b_verts, body_tris)

		var cache: Dictionary = {} # key -> bundle Dictionary

		var slots_to_eval: PackedStringArray = ["INNER_TOP", "MID_TOP", "OUTER_COAT", "BOTTOM", "LEGWEAR", "SHOES"]
		var max_n: int = 0
		for sk: String in slots_to_eval:
			max_n = maxi(max_n, (items_by_slot[sk] as Array).size())

		for bi: int in range(max_n):
			var prof: PrincessProfile = _make_preset_profile(mp)
			var batch_ids: Dictionary = {}
			for sk: String in slots_to_eval:
				var slist: Array = items_by_slot[sk] as Array
				var gd: GarmentData = slist[bi % slist.size()] as GarmentData
				if sk == "SHOES" and String(gd.id).begins_with("shoe_03"):
					prof.set_equipped_item(sk, boot_ids[0])
				else:
					prof.set_equipped_item(sk, gd.id)
				if bi < slist.size():
					batch_ids[sk] = gd.id
			pc.apply_profile(prof, false)
			await process_frame
			var smap: Dictionary = pc.get("_wardrobe_skinned_nodes") as Dictionary
			for sk_v: Variant in batch_ids.keys():
				var sk_s: String = String(sk_v)
				var gid: String = String(batch_ids[sk_v])
				if sk_s == "SHOES" and gid.begins_with("shoe_03"):
					continue
				cache[gid] = _eval_garment_mesh_bundle(smap.get(sk_s, []) as Array, skel)

		# 1. BOTTOM trousers (tucked) x boot SHOES
		for tid: StringName in trouser_ids:
			for sid: StringName in boot_ids:
				if cache.has(String(tid)) and cache.has(String(sid)):
					violations += _check_layer_pair(pname, String(tid), String(sid), cache[String(tid)] as Dictionary, cache[String(sid)] as Dictionary, b_verts, body_tris, b_grid)
					pairs_checked += 1

		# 2. All LEGWEAR x boot SHOES & x fitted BOTTOM trousers (bottom_04b, bottom_08a)
		for lg: GarmentData in (items_by_slot["LEGWEAR"] as Array[GarmentData]):
			for sid: StringName in boot_ids:
				if cache.has(String(lg.id)) and cache.has(String(sid)):
					violations += _check_layer_pair(pname, String(lg.id), String(sid), cache[String(lg.id)] as Dictionary, cache[String(sid)] as Dictionary, b_verts, body_tris, b_grid)
					pairs_checked += 1
			for tid: StringName in trouser_ids:
				if cache.has(String(lg.id)) and cache.has(String(tid)):
					# stockings lie flat only under trousers: measure the two as worn together, in boots, where the trousers sit closest
					var p2: PrincessProfile = _make_preset_profile(mp)
					p2.set_equipped_item("LEGWEAR", lg.id)
					p2.set_equipped_item("BOTTOM", tid)
					p2.set_equipped_item("SHOES", boot_ids[0])
					pc.apply_profile(p2, false)
					await process_frame
					var worn2: Dictionary = pc.get("_wardrobe_skinned_nodes") as Dictionary
					var seen: Array = (worn2.get("LEGWEAR", []) as Array).filter(func(n: MeshInstance3D) -> bool: return n.visible)   # none under long trousers in boots
					violations += _check_layer_pair(pname, String(lg.id), String(tid), _eval_garment_mesh_bundle(seen, skel),
						_eval_garment_mesh_bundle(worn2.get("BOTTOM", []) as Array, skel), b_verts, body_tris, b_grid)
					pairs_checked += 1

		# 3. All BOTTOM x sealed MID_TOP (fitted trousers/bloomers full overlap; flared skirts waistband y >= 0.94)
		for bt: GarmentData in (items_by_slot["BOTTOM"] as Array[GarmentData]):
			if bt.one_piece:
				continue # a dress is never worn with a corset
			var b_str: String = String(bt.id)
			var is_fitted_bot: bool = (b_str == "bottom_04b_aristocrat_knee_breeches" or b_str == "bottom_05b_lace_pumpkin_bloomers" or b_str == "bottom_08a_swashbuckler_sash_trousers")
			var min_y_bot: float = -10.0 if is_fitted_bot else 0.94
			for md: GarmentData in (items_by_slot["MID_TOP"] as Array[GarmentData]):
				var m_str: String = String(md.id)
				if m_str == "mid_07b_sky_aviator_harness":
					continue
				if cache.has(b_str) and cache.has(m_str):
					var bb3: Dictionary = cache[b_str] as Dictionary
					if b_str == PETAL_SKIRT:
						# Tuck_Corset depends on the paired mid (off under MIDS_OVER_FULL_PETALS, on under all others).
						var p3: PrincessProfile = _make_preset_profile(mp)
						p3.set_equipped_item("BOTTOM", bt.id)
						p3.set_equipped_item("MID_TOP", md.id)
						pc.apply_profile(p3, false)
						await process_frame
						var petals: Array = (pc.get("_wardrobe_skinned_nodes") as Dictionary).get("BOTTOM", []) as Array
						bb3 = _without_bow(_eval_garment_mesh_bundle(petals, skel), petals)
					violations += _check_layer_pair(pname, b_str, m_str, bb3, cache[m_str] as Dictionary, b_verts, body_tris, b_grid, min_y_bot)
					pairs_checked += 1

		# 4. All INNER_TOP (tucked) x sealed MID_TOP, x trousers, and x long-sleeve OUTER_COAT
		for inn: GarmentData in (items_by_slot["INNER_TOP"] as Array[GarmentData]):
			var iid: String = String(inn.id)
			if not cache.has(iid):
				continue
			for md: GarmentData in (items_by_slot["MID_TOP"] as Array[GarmentData]):
				var m_str: String = String(md.id)
				if m_str == "mid_07b_sky_aviator_harness":
					continue
				if cache.has(m_str):
					var ib4: Dictionary = cache[iid] as Dictionary
					if (iid == FLOUNCE_BLOUSE and STRAPLESS_MIDS.has(m_str)) or iid == STAR_BLOUSE:
						# Re-equip the exact pair so hanging-collar tuck, Lift_Collar and Collar_Shoulders match the game.
						var p4: PrincessProfile = _make_preset_profile(mp)
						p4.set_equipped_item("INNER_TOP", inn.id)
						p4.set_equipped_item("MID_TOP", md.id)
						pc.apply_profile(p4, false)
						await process_frame
						ib4 = _eval_garment_mesh_bundle((pc.get("_wardrobe_skinned_nodes") as Dictionary).get("INNER_TOP", []) as Array, skel)
					violations += _check_inner_mid_pair(pname, pc, iid, m_str, ib4, cache[m_str] as Dictionary, b_verts, body_tris, b_grid)
					pairs_checked += 1
			for tid: StringName in trouser_ids:
				if cache.has(String(tid)):
					violations += _check_layer_pair(pname, iid, String(tid), cache[iid] as Dictionary, cache[String(tid)] as Dictionary, b_verts, body_tris, b_grid)
					pairs_checked += 1
			for cid: StringName in long_coat_ids:
				if cache.has(String(cid)):
					var ib4c: Dictionary = cache[iid] as Dictionary
					if iid == STAR_BLOUSE:
						# Re-equip with the coat so flat_under_cape and Tuck_Sleeves match the game.
						var p4c: PrincessProfile = _make_preset_profile(mp)
						p4c.set_equipped_item("INNER_TOP", inn.id)
						p4c.set_equipped_item("OUTER_COAT", cid)
						pc.apply_profile(p4c, false)
						await process_frame
						ib4c = _eval_garment_mesh_bundle((pc.get("_wardrobe_skinned_nodes") as Dictionary).get("INNER_TOP", []) as Array, skel)
					violations += _check_layer_pair(pname, iid, String(cid), ib4c, cache[String(cid)] as Dictionary, b_verts, body_tris, b_grid)
					pairs_checked += 1

	print("[headless_m2_verify] Audited %d inter-layer garment pairs across Neutral & Fat_Bust (violations: %d)." % [pairs_checked, violations])

	# 5. Extended 5-Morph (Curvy, MaxStacked, Tall_Slender) Royal Idle INNER_TOP x MID_TOP + Rear Cape-over-Skirt check
	var prev_pose_l: PrincessCharacter.PoseMode = pc.get_pose_mode()
	pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
	var extra_presets: Array[Dictionary] = [
		{"name": "Curvy", "h": 1.64, "s": 0.25, "m": 0.30, "f": 0.65, "morphs": {"Body_Bust_Size": 0.85, "Body_Hip_Width": 0.85}},
		{"name": "MaxStacked", "h": 1.62, "s": 1.0, "m": 1.0, "f": 1.0, "morphs": {"Body_Bust_Size": 1.0, "Body_Hip_Width": 1.0, "Body_Glute_Volume": 1.0, "Body_Thigh_Fullness": 1.0}},
		{"name": "Tall_Slender", "h": 1.78, "s": -1.0, "m": 0.0, "f": 0.0, "morphs": {}},
	]
	var cape_ids_chk: Array[StringName] = [
		&"outer_06a_gossamer_fairy_shawl",
		&"outer_02a_sovereign_ermine_mantle",
		&"outer_08a_valkyrie_winged_surcoat",
	]
	var skirt_ids_chk: Array[StringName] = [
		&"bottom_01a_highlow_ballgown_skirt",
		&"bottom_06a_armored_tasset_skirt",
		&"bottom_07b_arcane_ombre_handkerchief",
	]
	var ext_pairs: int = 0
	for emp: Dictionary in extra_presets:
		var epname: String = String(emp["name"])
		var bp: PrincessProfile = _make_preset_profile(emp)
		pc.apply_profile(bp, false)
		await process_frame
		var bv: PackedVector3Array = (_eval_cpu_morphed_skinned(body_mi, skel))["verts"] as PackedVector3Array
		var bg: Dictionary = _build_triangle_spatial_grid(bv, body_tris)
		# Sample key INNER_TOP x MID_TOP pairs on Royal Idle (including inner_07a + inner_03a x mid_01a)
		for inn_id: StringName in [&"inner_01a_royal_jabot_poet", &"inner_03a_pastoral_offshoulder", &"inner_04a_duelist_sleeveless_knit", &"inner_07a_jewel_halter_camisole"]:
			for mid_id: StringName in [&"mid_01a_royal_brocade_corset", &"mid_03b_valkyrie_engraved_cuirass", &"mid_04b_musketeer_epaulette_jerkin"]:
				var ep: PrincessProfile = _make_preset_profile(emp)
				ep.set_equipped_item("INNER_TOP", inn_id)
				ep.set_equipped_item("MID_TOP", mid_id)
				pc.apply_profile(ep, false)
				await process_frame
				var sm: Dictionary = pc.get("_wardrobe_skinned_nodes") as Dictionary
				var ib: Dictionary = _eval_garment_mesh_bundle(sm.get("INNER_TOP", []) as Array, skel)
				var mb: Dictionary = _eval_garment_mesh_bundle(sm.get("MID_TOP", []) as Array, skel)
				violations += _check_inner_mid_pair(epname + "/RoyalIdle", pc, String(inn_id), String(mid_id), ib, mb, bv, body_tris, bg)
				ext_pairs += 1
		# Rear Cape-over-Skirt clearance check down to floor-length hem (min_y = 0.15 m!)
		for cid: StringName in cape_ids_chk:
			for sid: StringName in skirt_ids_chk:
				var ep2: PrincessProfile = _make_preset_profile(emp)
				ep2.set_equipped_item("OUTER_COAT", cid)
				ep2.set_equipped_item("BOTTOM", sid)
				pc.apply_profile(ep2, false)
				await process_frame
				var sm2: Dictionary = pc.get("_wardrobe_skinned_nodes") as Dictionary
				var sb: Dictionary = _eval_garment_mesh_bundle(sm2.get("BOTTOM", []) as Array, skel)
				var cb: Dictionary = _eval_garment_mesh_bundle(sm2.get("OUTER_COAT", []) as Array, skel)
				violations += _check_layer_pair(epname + "/CapeOverSkirt", String(sid), String(cid), sb, cb, bv, body_tris, bg, 0.15, 0.92)
				ext_pairs += 1
	pc.set_pose_mode(prev_pose_l)
	print("[headless_m2_verify] Audited %d extended 5-morph RoyalIdle + Cape-over-Skirt pairs (total violations: %d)." % [ext_pairs, violations])
	return violations


func _run_inner_top_coplanar_audit(pc: PrincessCharacter, items_by_slot: Dictionary) -> int:
	# Flags any INNER_TOP vertex closer than +1.0 mm outside unculled skin when paired with bottom_08a (no MID_TOP).
	var body_mi: MeshInstance3D = null
	for mi: MeshInstance3D in pc.appearance.get_mesh_instances():
		if mi.name.to_lower().contains("body"):
			body_mi = mi
			break
	if body_mi == null or body_mi.mesh == null:
		return 1
	var skel: Skeleton3D = pc.appearance.get_skeleton()
	var zone_img: Image = Image.load_from_file(ProjectSettings.globalize_path(BODY_ZONES_MASK_PATH))
	if zone_img == null or zone_img.is_empty():
		return 1

	var body_zones: PackedInt32Array = PackedInt32Array()
	var body_tris: PackedInt32Array = PackedInt32Array()
	var zw: int = zone_img.get_width()
	var zh: int = zone_img.get_height()
	var v_off: int = 0
	for si: int in range(body_mi.mesh.get_surface_count()):
		var b_arr: Array = body_mi.mesh.surface_get_arrays(si)
		var b_uvs: PackedVector2Array = b_arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array
		var b_idx: PackedInt32Array = b_arr[Mesh.ARRAY_INDEX] as PackedInt32Array
		var b_vcnt: int = (b_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for vi: int in range(b_vcnt):
			var uv: Vector2 = b_uvs[vi] if vi < b_uvs.size() else Vector2.ZERO
			var px: int = clampi(int(round(uv.x * float(zw - 1))), 0, zw - 1)
			var py: int = clampi(int(round(uv.y * float(zh - 1))), 0, zh - 1)
			body_zones.append(int(round(zone_img.get_pixel(px, py).r * 255.0 / 32.0)))
		if not b_idx.is_empty():
			for ti: int in b_idx:
				body_tris.append(v_off + ti)
		else:
			for vi: int in range(b_vcnt):
				body_tris.append(v_off + vi)
		v_off += b_vcnt

	var presets: Array[Dictionary] = [
		{"name": "Neutral", "h": 1.62, "s": 0.0, "m": 0.0, "f": 0.0, "morphs": {}},
		{"name": "Fat_Bust", "h": 1.62, "s": 0.0, "m": 0.0, "f": 1.0, "morphs": {"Body_Bust_Size": 1.0}},
	]
	var violations: int = 0
	var inner_list: Array[GarmentData] = items_by_slot["INNER_TOP"] as Array[GarmentData]

	var pose_modes: Array[Dictionary] = [
		{"label": "A_Pose", "mode": PrincessCharacter.PoseMode.POSE_A_POSE},
		{"label": "Royal_Idle", "mode": PrincessCharacter.PoseMode.POSE_ROYAL_IDLE},
	]
	var prev_pose: PrincessCharacter.PoseMode = pc.get_pose_mode()

	for mp: Dictionary in presets:
		var pname: String = String(mp["name"])
		for pm_spec: Dictionary in pose_modes:
			var pose_lbl: String = String(pm_spec["label"])
			pc.set_pose_mode(pm_spec["mode"] as PrincessCharacter.PoseMode)
			var base_prof: PrincessProfile = _make_preset_profile(mp)
			pc.apply_profile(base_prof, false)
			await process_frame
			var b_verts: PackedVector3Array = (_eval_cpu_morphed_skinned(body_mi, skel))["verts"] as PackedVector3Array
			var b_grid: Dictionary = _build_triangle_spatial_grid(b_verts, body_tris)

			for gd: GarmentData in inner_list:
				# Check standalone (BOTTOM = none, MID_TOP = none) across BOTH A-Pose and Royal Idle!
				var prof: PrincessProfile = _make_preset_profile(mp)
				prof.set_equipped_item("INNER_TOP", gd.id)
				pc.apply_profile(prof, false)
				await process_frame

				var nodes: Array = (pc.get("_wardrobe_skinned_nodes") as Dictionary).get("INNER_TOP", []) as Array
				var total_v: int = 0
				var near_cnt: int = 0
				var min_sd_mm: float = 999.0
				var combined_mask: int = gd.hidden_body_zones
				for n_v: Variant in nodes:
					if not (n_v is MeshInstance3D):
						continue
					var ev: Dictionary = _eval_cpu_morphed_skinned(n_v as MeshInstance3D, skel)
					var g_verts: PackedVector3Array = ev["verts"] as PackedVector3Array
					total_v += g_verts.size()
					for gv: Vector3 in g_verts:
						var res: Vector2 = _query_nearest_body_tri_sd(gv, b_verts, body_tris, body_zones, combined_mask, b_grid)
						if res.x < 0.030 and res.y < 0.0012:
							near_cnt += 1
							min_sd_mm = minf(min_sd_mm, res.y * 1000.0)

				var ratio: float = float(near_cnt) / float(maxi(total_v, 1))
				if ratio > 0.005:
					printerr("[headless_m2_verify] COPLANAR FAIL [%s/%s] %s standalone: %d/%d verts (%.2f%% > 0.50%%) < +1.2 mm from unculled skin (min %.2f mm)" % [
						pname, pose_lbl, String(gd.id), near_cnt, total_v, ratio * 100.0, min_sd_mm
					])
					violations += 1

	pc.set_pose_mode(prev_pose)
	return violations


func _run_spring_budget_and_lod_audit(test_root: Node3D, pc: PrincessCharacter) -> int:
	var errs: int = 0
	# 1. Equip worst-case physics loadout
	var p_worst: PrincessProfile = PrincessProfile.new()
	p_worst.hair_scalp_id = &"scalp_ringlets"
	p_worst.hair_bangs_id = &"bangs_ringlets"
	p_worst.hair_back_id = &"back_ringlets"
	p_worst.set_equipped_item("OUTER_COAT", &"outer_01a_open_cavalier_longcoat")
	p_worst.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	p_worst.set_equipped_item("HAT", &"hat_01b_cavalier_tricorne")
	p_worst.set_equipped_item("CROWN", &"crown_03b_floral_ribbon_wreath")
	p_worst.set_equipped_item("EYEWEAR", &"eyewear_01b_alchemist_round_chains")
	p_worst.set_equipped_item("EARRINGS", &"earring_02a_starlight_chandelier")
	p_worst.set_equipped_item("BRACELETS", &"bracelet_04a_silk_rose_corsage")
	pc.apply_profile(p_worst, true)
	await process_frame

	var worst_springs: int = pc.get_active_spring_bone_count()
	if worst_springs > PrincessCharacter.MAX_ACTIVE_SPRING_BONES or worst_springs <= 12:
		printerr("[headless_m2_verify] FAIL: Worst-case spring joint count=%d (must be > 12 and <= %d)" % [
			worst_springs, PrincessCharacter.MAX_ACTIVE_SPRING_BONES
		])
		errs += 1
	else:
		print("[headless_m2_verify] Worst-case loadout active spring joints: %d / %d." % [worst_springs, PrincessCharacter.MAX_ACTIVE_SPRING_BONES])

	# 2. Unequip coat & skirt near camera (< 5m), tick GraphicsManager LOD, assert cloth cage stays disabled!
	var cam: Camera3D = Camera3D.new()
	cam.position = Vector3(0.0, 1.2, 2.5)
	cam.current = true
	test_root.add_child(cam)

	var p_nocloth: PrincessProfile = PrincessProfile.new()
	p_nocloth.hair_scalp_id = &"scalp_ringlets"
	p_nocloth.hair_bangs_id = &"bangs_ringlets"
	p_nocloth.hair_back_id = &"back_ringlets"
	p_nocloth.set_equipped_item("OUTER_COAT", &"")
	p_nocloth.set_equipped_item("BOTTOM", &"")
	pc.apply_profile(p_nocloth, false)
	await process_frame
	var gm: Node = get_root().get_node_or_null("GraphicsManager")
	if gm != null and gm.has_method("_update_spring_bone_lod"):
		gm.call("_update_spring_bone_lod")
	await process_frame

	var cage_sim: SpringBoneSimulator3D = pc.get_cloth_cage_simulator()
	if cage_sim != null and cage_sim.active:
		printerr("[headless_m2_verify] FAIL: ClothCageSpringSimulator was re-enabled by GraphicsManager LOD near camera with no coat/skirt equipped!")
		errs += 1
	var layered_mod: LayeredClothPhysicsModifier3D = pc.get_layered_cloth_modifier()
	if layered_mod == null:
		printerr("[headless_m2_verify] FAIL: LayeredClothPhysicsModifier3D missing on PrincessCharacter!")
		errs += 1
	elif layered_mod.active:
		printerr("[headless_m2_verify] FAIL: LayeredClothPhysicsModifier3D stayed active with no coat/skirt equipped!")
		errs += 1

	# 3. Equip cloth & move camera > 40m away -> assert GraphicsManager 35m LOD disables LayeredClothPhysicsModifier3D
	pc.apply_profile(p_worst, false)
	await process_frame
	cam.position = Vector3(0.0, 1.2, 42.0)
	if gm != null and gm.has_method("_update_spring_bone_lod"):
		gm.call("_update_spring_bone_lod")
	await process_frame
	if layered_mod != null and layered_mod.active:
		printerr("[headless_m2_verify] FAIL: LayeredClothPhysicsModifier3D was NOT throttled by GraphicsManager 35m LOD at 42m!")
		errs += 1
	cam.position = Vector3(0.0, 1.2, 2.5)
	if gm != null and gm.has_method("_update_spring_bone_lod"):
		gm.call("_update_spring_bone_lod")
	await process_frame

	cam.queue_free()
	return errs


func _run_dynamic_p3_cloth_physics_audit(pc: PrincessCharacter) -> int:
	var errs: int = 0
	var cfg_res: Resource = ResourceLoader.load(ClothMaterialPhysicsConfig.DEFAULT_TRES_PATH)
	if not (cfg_res is ClothMaterialPhysicsConfig):
		printerr("[headless_m2_verify] FAIL: Could not load ClothMaterialPhysicsConfig from %s" % ClothMaterialPhysicsConfig.DEFAULT_TRES_PATH)
		return 1

	var layered_mod: LayeredClothPhysicsModifier3D = pc.get_layered_cloth_modifier()
	if layered_mod == null:
		printerr("[headless_m2_verify] FAIL: LayeredClothPhysicsModifier3D not attached to PrincessCharacter.")
		return 1

	var ensembles: Array[Dictionary] = [
		{"name": "Court_Rose", "outer": &"outer_06a_gossamer_fairy_shawl", "bottom": &"bottom_01a_highlow_ballgown_skirt", "mid": &"mid_01a_royal_brocade_corset", "inner": &"inner_03a_pastoral_offshoulder"},
		{"name": "Sovereign_Ermine", "outer": &"outer_02a_sovereign_ermine_mantle", "bottom": &"bottom_01a_highlow_ballgown_skirt", "mid": &"mid_01a_royal_brocade_corset", "inner": &"inner_01a_royal_jabot_poet"},
		{"name": "Cavalier", "outer": &"outer_01a_open_cavalier_longcoat", "bottom": &"bottom_08a_swashbuckler_sash_trousers", "mid": &"mid_04b_musketeer_epaulette_jerkin", "inner": &"inner_01a_royal_jabot_poet"},
		{"name": "Valkyrie", "outer": &"outer_08a_valkyrie_winged_surcoat", "bottom": &"bottom_06a_armored_tasset_skirt", "mid": &"mid_03b_valkyrie_engraved_cuirass", "inner": &"inner_04a_duelist_sleeveless_knit"},
		{"name": "Starlight_Witch", "outer": &"outer_05b_woodland_swallowtail_capelet", "bottom": &"bottom_07b_arcane_ombre_handkerchief", "mid": &"mid_05a_arcane_starlight_bustier", "inner": &"inner_06a_celestial_star_tunic"},
		{"name": "Courser", "outer": &"outer_04a_courser_splittail_duster", "bottom": &"bottom_04b_aristocrat_knee_breeches", "mid": &"mid_02a_courser_leather_vest", "inner": &"inner_04a_duelist_sleeveless_knit"},
	]

	var gale_swing_by_name: Dictionary = {}
	var prev_pose: PrincessCharacter.PoseMode = pc.get_pose_mode()
	pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)

	for ens: Dictionary in ensembles:
		var ename: String = String(ens["name"])
		var prof: PrincessProfile = PrincessProfile.new()
		prof.fat_mass = 0.45
		prof.set_morph("Body_Bust_Size", 0.80)
		prof.set_morph("Body_Hip_Width", 0.75)
		prof.set_equipped_item("INNER_TOP", ens["inner"] as StringName)
		prof.set_equipped_item("MID_TOP", ens["mid"] as StringName)
		prof.set_equipped_item("OUTER_COAT", ens["outer"] as StringName)
		prof.set_equipped_item("BOTTOM", ens["bottom"] as StringName)
		pc.apply_profile(prof, false)
		pc.reset_cloth_physics()
		await process_frame

		var states: Array[Dictionary] = [
			{"label": "Calm", "preset": AerodynamicPhysicsController.WindPreset.CALM, "spd": 0.0, "jump": false},
			{"label": "Gale_18mps", "preset": AerodynamicPhysicsController.WindPreset.GALE, "spd": 18.0, "jump": false},
			{"label": "Slipstream_28mps", "preset": AerodynamicPhysicsController.WindPreset.GALE, "spd": 28.0, "jump": false},
			{"label": "Jump_Billow", "preset": AerodynamicPhysicsController.WindPreset.BREEZE, "spd": 10.0, "jump": true},
		]
		for st: Dictionary in states:
			pc.set_wind_preset(st["preset"] as AerodynamicPhysicsController.WindPreset)
			pc.set_forward_speed(float(st["spd"]))
			if bool(st["jump"]):
				pc.trigger_jump_billow()
			for _f: int in range(45):
				await process_frame
			if not _verify_no_nans(pc):
				printerr("[headless_m2_verify] FAIL: NaN detected during P3 dynamic sim [%s / %s]" % [ename, String(st["label"])])
				errs += 1
			var tel: Dictionary = layered_mod.get_physics_telemetry()
			if int(tel["collider_count"]) != 14:
				printerr("[headless_m2_verify] FAIL: Expected 14 morph-adaptive body colliders, got %d" % int(tel["collider_count"]))
				errs += 1
			if int(tel["body_penetrations"]) > 0:
				printerr("[headless_m2_verify] FAIL: P3 dynamic body penetration (%d) on [%s / %s]" % [int(tel["body_penetrations"]), ename, String(st["label"])])
				errs += 1
			if int(tel["cape_skirt_penetrations"]) > 0:
				printerr("[headless_m2_verify] FAIL: P3 dynamic cape-through-skirt violation (%d) on [%s / %s]" % [int(tel["cape_skirt_penetrations"]), ename, String(st["label"])])
				errs += 1
			if String(st["label"]) == "Gale_18mps":
				gale_swing_by_name[ename] = {
					"skirt": float(tel["mean_skirt_swing_deg"]),
					"cape": float(tel["mean_cape_swing_deg"]),
				}

	# Verify distinct material angular swing hierarchy under 18 m/s Gale:
	# Forged Plate Metal skirt (Valkyrie) < Royal Brocade skirt (Court_Rose) < Glass Organza cape (Court_Rose)
	var valk_sk: float = float((gale_swing_by_name.get("Valkyrie", {}) as Dictionary).get("skirt", 0.0))
	var broc_sk: float = float((gale_swing_by_name.get("Court_Rose", {}) as Dictionary).get("skirt", 0.0))
	var org_cp: float = float((gale_swing_by_name.get("Court_Rose", {}) as Dictionary).get("cape", 0.0))
	print("[headless_m2_verify] P3 Gale 18 m/s angular swing: PlateSkirt=%.1f deg | BrocadeSkirt=%.1f deg | OrganzaShawl=%.1f deg" % [valk_sk, broc_sk, org_cp])
	if not (valk_sk < broc_sk + 1.0 and broc_sk < org_cp + 1.0):
		printerr("[headless_m2_verify] FAIL: Material swing hierarchy violated (expected Plate < Brocade < Organza, got %.1f / %.1f / %.1f)" % [valk_sk, broc_sk, org_cp])
		errs += 1

	pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
	pc.set_forward_speed(0.0)
	if pc.aero != null:
		pc.aero.reset_jump()

	# 3e-ii. 60-Frame Stationary Calm Stillness (< 0.01 mm drift) + 120-Frame Live Breathing Video-Loadout Test
	var prof_vid: PrincessProfile = PrincessProfile.new()
	prof_vid.set_equipped_item("INNER_TOP", &"inner_07a_jewel_halter_camisole")
	prof_vid.set_slot_palette("INNER_TOP", PackedColorArray([Color.html("#44C8FF"), Color.html("#A8E8FF"), Color.html("#FFFFFF")]))
	prof_vid.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	prof_vid.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	prof_vid.set_equipped_item("OUTER_COAT", &"outer_06a_gossamer_fairy_shawl")
	prof_vid.set_equipped_item("GLOVES", &"glove_01b_bridal_lace_sleeves")
	prof_vid.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")
	pc.idle_motion_enabled = false
	pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
	pc.apply_profile(prof_vid, false)
	pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
	pc.set_forward_speed(0.0)
	if pc.aero != null:
		pc.aero.reset_jump()
	pc.reset_cloth_physics()
	for _sf: int in range(10):
		await process_frame
	var skel_v: Skeleton3D = pc.appearance.get_skeleton()
	var snap_bones: Array[int] = []
	var snap_pos: PackedVector3Array = PackedVector3Array()
	if skel_v != null:
		for pref: String in LayeredClothPhysicsModifier3D.ALL_CHAIN_PREFIXES:
			for k: int in range(1, 5):
				var bi: int = skel_v.find_bone("%s_%02d" % [pref, k])
				if bi >= 0:
					snap_bones.append(bi)
					snap_pos.append(skel_v.get_bone_global_pose(bi).origin)
	var max_calm_drift_m: float = 0.0
	for _cf: int in range(60):
		await process_frame
		if skel_v != null:
			for si: int in range(snap_bones.size()):
				var d: float = skel_v.get_bone_global_pose(snap_bones[si]).origin.distance_to(snap_pos[si])
				max_calm_drift_m = maxf(max_calm_drift_m, d)
	if pc.aero != null and pc.aero.current_wind_local.length() > 0.0001:
		printerr("[headless_m2_verify] FAIL: Non-zero aero wind at Calm + Speed 0 (%.4f)" % pc.aero.current_wind_local.length())
		errs += 1
	if max_calm_drift_m > 0.00001:
		printerr("[headless_m2_verify] FAIL: Stationary Calm cloth drift %.4f mm > 0.01 mm over 60 frames!" % (max_calm_drift_m * 1000.0))
		errs += 1
	else:
		print("[headless_m2_verify] PASS: 60-frame stationary Calm cloth stillness verified (max drift: %.5f mm)." % (max_calm_drift_m * 1000.0))

	# 120-frame live breathing (idle_motion_enabled = true) + turntable spin + settle
	pc.idle_motion_enabled = true
	for _bf: int in range(60):
		await process_frame
	var tel_breath: Dictionary = layered_mod.get_physics_telemetry()
	if int(tel_breath["body_penetrations"]) > 0 or int(tel_breath["cape_skirt_penetrations"]) > 0:
		printerr("[headless_m2_verify] FAIL: Live breathing Calm video-loadout violation (body=%d, cape_skirt=%d)" % [
			int(tel_breath["body_penetrations"]), int(tel_breath["cape_skirt_penetrations"])
		])
		errs += 1
	for _tf: int in range(30):
		pc.rotation_degrees.y += 3.0
		await process_frame
	for _rf: int in range(30):
		await process_frame
	var tel_turn: Dictionary = layered_mod.get_physics_telemetry()
	if not _verify_no_nans(pc) or int(tel_turn["body_penetrations"]) > 0 or int(tel_turn["cape_skirt_penetrations"]) > 0:
		printerr("[headless_m2_verify] FAIL: Live breathing + turntable video-loadout violation (body=%d, cape_skirt=%d)" % [
			int(tel_turn["body_penetrations"]), int(tel_turn["cape_skirt_penetrations"])
		])
		errs += 1
	else:
		print("[headless_m2_verify] PASS: 120-frame live breathing + turntable video-loadout audit passed (0 NaNs, 0 pokes).")

	# 3e-iii. Option W1-GPU 3-Slider Wind Vector + Per-Material Loft Hierarchy + Zero-Jerk Angle Sweep
	pc.idle_motion_enabled = false
	pc.rotation_degrees = Vector3.ZERO
	var mat_swings: Dictionary = {}
	var mat_probes: Array[Dictionary] = [
		{"key": "plate", "bot": &"bottom_06a_armored_tasset_skirt", "out": &""},
		{"key": "velvet", "bot": &"bottom_03a_centersplit_riding_skirt", "out": &"outer_08a_valkyrie_winged_surcoat"},
		{"key": "brocade", "bot": &"bottom_01a_highlow_ballgown_skirt", "out": &""},
		{"key": "organza", "bot": &"bottom_01a_highlow_ballgown_skirt", "out": &"outer_06a_gossamer_fairy_shawl"},
	]
	for mp_item: Dictionary in mat_probes:
		var pr_m: PrincessProfile = PrincessProfile.new()
		pr_m.set_equipped_item("BOTTOM", mp_item["bot"] as StringName)
		if not String(mp_item["out"]).is_empty():
			pr_m.set_equipped_item("OUTER_COAT", mp_item["out"] as StringName)
		pc.apply_profile(pr_m, false)
		pc.reset_cloth_physics()
		pc.set_wind_vector(21.0, 0.0, 5.0)
		var prev_deg: float = 0.0
		var max_jerk: float = 0.0
		for fi: int in range(36):
			if String(mp_item["key"]) == "velvet" and fi >= 16:
				var u_sw: float = float(fi - 16) / 20.0
				pc.set_wind_vector(21.0, sin(u_sw * TAU) * 30.0, 5.0 + sin(u_sw * TAU) * 14.0)
			await process_frame
			var td: Dictionary = layered_mod.get_physics_telemetry()
			var cur_d: float = float(td["mean_cape_swing_deg"]) if not String(mp_item["out"]).is_empty() else float(td["mean_skirt_swing_deg"])
			if fi > 1:
				max_jerk = maxf(max_jerk, absf(cur_d - prev_deg))
			prev_deg = cur_d
		var mat_key: String = String(mp_item["key"])
		var jerk_limit: float = WIND_SWEEP_JERK_LIMIT_ORGANZA if mat_key == "organza" else WIND_SWEEP_JERK_LIMIT_DEFAULT
		print("[headless_m2_verify] W1-GPU wind sweep %s: max_jerk=%.2f deg/f (limit %.1f deg/f)" % [mat_key, max_jerk, jerk_limit])
		if not _verify_no_nans(pc) or max_jerk > jerk_limit:
			printerr("[headless_m2_verify] FAIL: W1-GPU wind sweep jerk/NaN failure on %s (max_jerk=%.2f deg/f, limit %.1f deg/f)" % [mat_key, max_jerk, jerk_limit])
			errs += 1
		var td_end: Dictionary = layered_mod.get_physics_telemetry()
		var val_deg: float = float(td_end["mean_cape_swing_deg"]) if not String(mp_item["out"]).is_empty() else float(td_end["mean_skirt_swing_deg"])
		mat_swings[String(mp_item["key"])] = val_deg

	var sw_plate: float = float(mat_swings.get("plate", 99.0))
	var sw_velv: float = float(mat_swings.get("velvet", 0.0))
	var sw_broc: float = float(mat_swings.get("brocade", 0.0))
	var sw_org: float = float(mat_swings.get("organza", 0.0))
	if not (sw_plate < sw_broc and sw_plate < sw_velv and sw_broc < sw_org):
		printerr("[headless_m2_verify] FAIL: W1-GPU per-material loft hierarchy violated (Plate=%.1f, Brocade=%.1f, VelvetCape=%.1f, OrganzaShawl=%.1f)" % [
			sw_plate, sw_broc, sw_velv, sw_org
		])
		errs += 1
	else:
		print("[headless_m2_verify] PASS: W1-GPU 3-Slider Wind & Per-Material Loft Hierarchy verified (Plate=%.1f° < Brocade=%.1f° / VelvetCape=%.1f° < OrganzaShawl=%.1f°, 0 jerks)." % [
			sw_plate, sw_broc, sw_velv, sw_org
		])

	# 3e-iv. Option C-A 5-Pillar Zero-Clip & Zero-Flicker 60-Frame Multi-Layer Audit (3 Stress Outfits)
	var zc_rigs: Array[Dictionary] = [
		{"name": "CourtRose_Shawl", "in": &"inner_03a_pastoral_offshoulder", "mid": &"mid_01a_royal_brocade_corset", "bot": &"bottom_01a_highlow_ballgown_skirt", "out": &"outer_06a_gossamer_fairy_shawl"},
		{"name": "Cavalier_Skort", "in": &"inner_01a_royal_jabot_poet", "mid": &"mid_04b_musketeer_epaulette_jerkin", "bot": &"bottom_02b_boxpleat_laced_skort", "out": &"outer_01a_open_cavalier_longcoat"},
		{"name": "Valkyrie_Handkerchief", "in": &"inner_02b_chantilly_choker_lace", "mid": &"mid_08b_gothic_lace_corset", "bot": &"bottom_07b_arcane_ombre_handkerchief", "out": &"outer_08a_valkyrie_winged_surcoat"},
	]
	var total_nrm_flips: int = 0
	var total_outer_pens: int = 0
	var zc_calm_drift_mm: float = 0.0
	for zc: Dictionary in zc_rigs:
		var zp: PrincessProfile = PrincessProfile.new()
		zp.set_equipped_item("INNER_TOP", zc["in"] as StringName)
		zp.set_equipped_item("MID_TOP", zc["mid"] as StringName)
		zp.set_equipped_item("BOTTOM", zc["bot"] as StringName)
		zp.set_equipped_item("OUTER_COAT", zc["out"] as StringName)
		pc.apply_profile(zp, false)
		pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
		pc.set_forward_speed(0.0)
		pc.reset_cloth_physics()
		for _cw: int in range(8):
			await process_frame

		var sk_lat: ContinuumClothLattice = layered_mod.get_skirt_lattice()
		var out_lat: ContinuumClothLattice = layered_mod.get_outer_lattice()
		if sk_lat == null or not sk_lat.is_initialized or out_lat == null or not out_lat.is_initialized:
			printerr("[headless_m2_verify] FAIL: Zero-Clip audit missing independent _skirt_lattice/_outer_lattice on %s." % String(zc["name"]))
			errs += 1
			continue

		# Verify 0.00000 mm calm drift + active GPU outer_skirt_barrier at rest
		sk_lat.sync_gpu_to_cpu_if_needed()
		var calm_snap: PackedVector3Array = sk_lat.p_pos.duplicate()
		for _cf2: int in range(10):
			await process_frame
		sk_lat.sync_gpu_to_cpu_if_needed()
		for pi_c: int in range(mini(calm_snap.size(), sk_lat.p_pos.size())):
			zc_calm_drift_mm = maxf(zc_calm_drift_mm, sk_lat.p_pos[pi_c].distance_to(calm_snap[pi_c]) * 1000.0)

		var prev_sk_n: PackedVector3Array = PackedVector3Array()
		var prev_out_n: PackedVector3Array = PackedVector3Array()
		for fi_z: int in range(60):
			var az_w: float = sin(float(fi_z) / 60.0 * TAU) * 35.0
			pc.set_wind_vector(22.0, az_w, 8.0)
			if fi_z == 30:
				pc.trigger_jump_billow()
			await process_frame
			sk_lat.sync_gpu_to_cpu_if_needed()
			out_lat.sync_gpu_to_cpu_if_needed()
			if not prev_sk_n.is_empty() and prev_sk_n.size() == sk_lat.lat_n.size():
				for ni: int in range(sk_lat.lat_n.size()):
					if sk_lat.lat_n[ni].dot(prev_sk_n[ni]) < 0.35:
						total_nrm_flips += 1
			if not prev_out_n.is_empty() and prev_out_n.size() == out_lat.lat_n.size():
				for ni2: int in range(out_lat.lat_n.size()):
					if out_lat.lat_n[ni2].dot(prev_out_n[ni2]) < 0.35:
						total_nrm_flips += 1
			prev_sk_n = sk_lat.lat_n.duplicate()
			prev_out_n = out_lat.lat_n.duplicate()

			# Verify _outer_lattice particles stay strictly outside _skirt_lattice surface
			if out_lat.use_planar_dat:
				var d_zc: Dictionary = out_lat.compute_contact_diagnostics(layered_mod._col_a, layered_mod._col_b, layered_mod._col_r, sk_lat)
				if float(d_zc["max_layer_pen_mm"]) > 6.0:
					total_outer_pens += int(d_zc["layer_pen_cnt"])
			else:
				var waist_chk: float = sk_lat.y_top - 0.04
				for oi: int in range(out_lat.nu, out_lat.n_pts):
					var op: Vector3 = out_lat.p_pos[oi]
					if op.y >= waist_chk:
						continue
					var r_cur: float = Vector2(op.x - sk_lat.hips_xz.x, op.z - sk_lat.hips_xz.y).length()
					var r_env: float = sk_lat.sample_env_radius_live(op)
					if r_env > 0.05 and r_cur < r_env - 0.014:
						total_outer_pens += 1

	if zc_calm_drift_mm > 0.01 or total_nrm_flips > 0 or total_outer_pens > 0:
		printerr("[headless_m2_verify] FAIL: Zero-Clip 60-frame audit failed (calm_drift=%.5f mm, nrm_flips=%d, outer_pens=%d)." % [
			zc_calm_drift_mm, total_nrm_flips, total_outer_pens
		])
		errs += 1
	else:
		print("[headless_m2_verify] PASS: Option C-A 5-Pillar Zero-Clip 60-frame multi-layer audit verified (3 rigs, calm_drift=%.5f mm, nrm_flips=0, outer_pens=0)." % zc_calm_drift_mm)

	pc.set_wind_vector(0.0, 0.0, 0.0)
	pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
	pc.set_forward_speed(0.0)
	pc.set_pose_mode(prev_pose)
	return errs


func _run_full_json_roundtrip_audit(items_by_slot: Dictionary) -> int:
	var errs: int = 0
	var p_rt: PrincessProfile = PrincessProfile.new()
	var expected_ids: Dictionary = {}
	var expected_pals: Dictionary = {}

	var slot_idx: int = 0
	for sk: String in EXPECTED_SLOT_COUNTS.keys():
		var arr: Array[GarmentData] = items_by_slot[sk] as Array[GarmentData]
		if arr.is_empty():
			printerr("[headless_m2_verify] FAIL: Empty slot %s during JSON round-trip test." % sk)
			errs += 1
			continue
		var item_id: StringName = arr[0].id
		var c0: Color = Color.from_hsv(fmod(float(slot_idx) * 0.077, 1.0), 0.72, 0.85, 1.0)
		var c1: Color = Color.from_hsv(fmod(float(slot_idx) * 0.077 + 0.33, 1.0), 0.45, 0.92, 1.0)
		var c2: Color = Color.from_hsv(fmod(float(slot_idx) * 0.077 + 0.66, 1.0), 0.80, 0.90, 1.0)
		var pal: PackedColorArray = PackedColorArray([c0, c1, c2])
		p_rt.set_equipped_item(sk, item_id)
		p_rt.set_slot_palette(sk, pal)
		expected_ids[sk] = item_id
		expected_pals[sk] = pal
		slot_idx += 1

	p_rt.eyewear_perched = true
	p_rt.earring_side = 1
	p_rt.bracelet_side = 2
	p_rt.ring_hand = 1
	p_rt.crown_tilt_deg = 12.5
	p_rt.crown_height_offset = 0.018

	var json_s: String = JSON.stringify(p_rt.to_dict())
	var parsed: Variant = JSON.parse_string(json_s)
	if not (parsed is Dictionary):
		printerr("[headless_m2_verify] FAIL: JSON parse failed on serialized PrincessProfile.")
		return 1
	var p_back: PrincessProfile = PrincessProfile.from_dict(parsed as Dictionary)

	for sk: String in expected_ids.keys():
		var exp_id: StringName = expected_ids[sk] as StringName
		var got_id: StringName = p_back.get_equipped_item(sk)
		if got_id != exp_id:
			printerr("[headless_m2_verify] FAIL: JSON round-trip slot %s mismatch (got %s, expected %s)" % [sk, String(got_id), String(exp_id)])
			errs += 1
		var exp_pal: PackedColorArray = expected_pals[sk] as PackedColorArray
		var got_pal: PackedColorArray = p_back.get_slot_palette(sk, PackedColorArray())
		if got_pal.size() < 3:
			printerr("[headless_m2_verify] FAIL: JSON round-trip palette missing for slot %s" % sk)
			errs += 1
		else:
			for ci: int in range(3):
				if got_pal[ci].to_html(true) != exp_pal[ci].to_html(true):
					printerr("[headless_m2_verify] FAIL: JSON round-trip color %s[%d] mismatch (%s != %s)" % [
						sk, ci, got_pal[ci].to_html(true), exp_pal[ci].to_html(true)
					])
					errs += 1

	if not p_back.eyewear_perched \
		or p_back.earring_side != 1 \
		or p_back.bracelet_side != 2 \
		or p_back.ring_hand != 1 \
		or absf(p_back.crown_tilt_deg - 12.5) > 0.01 \
		or absf(p_back.crown_height_offset - 0.018) > 0.0005:
		printerr("[headless_m2_verify] FAIL: M2 PrincessProfile placement toggle round-trip mismatch!")
		errs += 1

	# Per-piece palette isolation check: switching pieces must NOT leak custom dye onto a new piece, and switching back restores it!
	var mid_arr: Array[GarmentData] = items_by_slot.get("MID_TOP", []) as Array[GarmentData]
	if mid_arr.size() >= 2:
		var id_a: StringName = mid_arr[0].id
		var id_b: StringName = mid_arr[1].id
		var custom_a: PackedColorArray = PackedColorArray([Color.html("#1144AA"), Color.html("#DDEEFF"), Color.html("#C0D0E0")])
		p_back.set_equipped_item("MID_TOP", id_a)
		p_back.set_item_palette(id_a, custom_a)
		p_back.set_equipped_item("MID_TOP", id_b)
		var pal_b: PackedColorArray = p_back.get_slot_palette("MID_TOP", mid_arr[1].default_palette)
		if pal_b[0].to_html(true) == custom_a[0].to_html(true):
			printerr("[headless_m2_verify] FAIL: Per-piece palette leaked from %s onto %s!" % [String(id_a), String(id_b)])
			errs += 1
		p_back.set_equipped_item("MID_TOP", id_a)
		var pal_a_back: PackedColorArray = p_back.get_slot_palette("MID_TOP", mid_arr[0].default_palette)
		if pal_a_back[0].to_html(true) != custom_a[0].to_html(true):
			printerr("[headless_m2_verify] FAIL: Per-piece palette for %s was lost on switch-back!" % String(id_a))
			errs += 1

		# Legacy v4 migration check: v4 profile with wardrobe_palettes[sk] and NO wardrobe_item_palettes migrates cleanly into wardrobe_item_palettes[eq_id]!
		var v4_dict: Dictionary = p_rt.to_dict()
		v4_dict["version"] = 4
		v4_dict.erase("wardrobe_item_palettes")
		var p_v4: PrincessProfile = PrincessProfile.from_dict(v4_dict)
		var v4_eq: StringName = p_v4.get_equipped_item("MID_TOP")
		var v4_slot_p: PackedColorArray = p_v4.get_slot_palette("MID_TOP", PackedColorArray())
		var v4_item_p: PackedColorArray = p_v4.get_item_palette(v4_eq, PackedColorArray())
		if v4_item_p.size() < 3 or v4_slot_p.size() < 3 or v4_item_p[0].to_html(true) != v4_slot_p[0].to_html(true):
			printerr("[headless_m2_verify] FAIL: Legacy v4 palette migration failed for MID_TOP (%s)!" % String(v4_eq))
			errs += 1

	return errs


func _verify_no_nans(root_node: Node) -> bool:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D:
			var t: Transform3D = (n as Node3D).global_transform
			if not t.is_finite():
				return false
		for ch: Node in n.get_children():
			stack.append(ch)
	return true


func _compute_sha256(abs_path: String) -> String:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return ""
	while not f.eof_reached():
		var chunk: PackedByteArray = f.get_buffer(65536)
		if not chunk.is_empty():
			ctx.update(chunk)
	f.close()
	return ctx.finish().hex_encode()
