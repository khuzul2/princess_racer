extends SceneTree

const GfxMgr = preload("res://scripts/autoloads/graphics_manager.gd")
const TEST_GFX_CFG: String = "user://_test_graphics_settings_verify.cfg"
const TEST_GAMEPLAY_JSON: String = "user://_test_gameplay_settings_verify.json"


func _initialize() -> void:
	call_deferred("_run_tests")


func _assert_cond(cond: bool, msg: String, failures: Array[String]) -> void:
	if not cond:
		printerr("[headless_settings_shader_verify] FAIL: %s" % msg)
		failures.append(msg)


# the three buttons for the style of the paint strokes, in the settings or in the quick panel
func _press_strokes_styles(panel: Control, gm: Node, failures: Array[String]) -> void:
	var btns: Array = panel.get("_strokes_style_btns") as Array
	_assert_cond(btns.size() == 3, "%s has three buttons for the style of the paint strokes" % (panel.get_script() as Script).get_global_name(), failures)
	for i: int in range(btns.size()):
		(btns[i] as Button).pressed.emit()
		_assert_cond(int(gm.get("paint_strokes_style")) == i, "Button %d sets the style of the paint strokes" % i, failures)


func _run_tests() -> void:
	await process_frame
	await process_frame

	var failures: Array[String] = []
	var gm: Node = get_root().get_node_or_null("GraphicsManager")
	var sm: Node = get_root().get_node_or_null("SaveManager")

	_assert_cond(gm != null, "GraphicsManager autoload exists", failures)
	_assert_cond(sm != null, "SaveManager autoload exists", failures)
	if gm == null or sm == null:
		quit(1)
		return

	# 1. Verify CLI automated guard & factory defaults
	_assert_cond(bool(gm.call("is_automated_cli_session")), "CLI automated session guard is active", failures)
	gm.call("reset_to_defaults", false, false, TEST_GFX_CFG)
	_assert_cond(int(gm.get("window_mode")) == GfxMgr.WindowMode.WINDOWED_FULLSCREEN, "Default WindowMode is WINDOWED_FULLSCREEN", failures)
	_assert_cond(int(gm.get("current_preset")) == GfxMgr.QualityPreset.HIGH, "Default QualityPreset is HIGH", failures)
	_assert_cond(int(gm.get("anime_shader_style")) == GfxMgr.AnimeShaderStyle.ROYAL_ATELIER, "Default AnimeShaderStyle is ROYAL_ATELIER", failures)
	_assert_cond(int(gm.get("anime_halftone_mode")) == GfxMgr.HalftoneMode.OFF, "Default HalftoneMode is OFF", failures)
	_assert_cond(is_equal_approx(float(gm.get("anime_halftone_scale")), 1.0), "Default anime_halftone_scale is 1.0", failures)
	_assert_cond(int(gm.get("anime_outline_mode")) == GfxMgr.OutlineMode.IRO_TRACE, "Default OutlineMode is IRO_TRACE", failures)
	_assert_cond(is_equal_approx(float(gm.get("anime_outline_strength")), 1.0), "Default outline strength is 1.0", failures)
	_assert_cond(int(gm.get("optical_profile")) == GfxMgr.OpticalProfile.NIKKI_DREAM, "Default OpticalProfile is NIKKI_DREAM (Option B)", failures)
	_assert_cond(is_equal_approx(float(gm.get("soft_glow_strength")), 1.0), "Default soft_glow_strength is 1.0", failures)
	_assert_cond(is_equal_approx(float(gm.get("atmospheric_haze_strength")), 1.0), "Default atmospheric_haze_strength is 1.0", failures)
	_assert_cond(is_equal_approx(float(gm.get("dof_blur_strength")), 1.0), "Default dof_blur_strength is 1.0", failures)
	_assert_cond(is_equal_approx(float(gm.get("dof_focus_distance_m")), 24.0), "Default dof_focus_distance_m is 24.0 m", failures)
	_assert_cond(is_equal_approx(float(gm.get("dof_transition_span_m")), 165.0), "Default dof_transition_span_m is 165.0 m", failures)
	_assert_cond(is_equal_approx(float(gm.get("paint_strokes_strength")), 1.0), "Default paint_strokes_strength is 1.0", failures)
	_assert_cond((gm.call("get_paint_strokes") as Vector3).is_equal_approx(Vector3(1.0, 24.0, 165.0)), "By default the paint strokes begin at 24 m and grow over 165 m, like the blur", failures)
	_assert_cond(int(gm.get("paint_strokes_style")) == GfxMgr.PaintStrokesStyle.SOFT_DABS, "Default paint_strokes_style is SOFT_DABS", failures)
	_assert_cond(bool(gm.get("volumetric_clouds_enabled")) == true, "Default volumetric_clouds_enabled is true", failures)
	_assert_cond(int(gm.get("distant_forest_mode")) == GfxMgr.DistantForestMode.VALLEY_AND_HILLS, "Default distant_forest_mode is VALLEY_AND_HILLS", failures)
	_assert_cond(int(gm.get("stage_backdrop_mode")) == GfxMgr.StageBackdropMode.DEPTH_PARALLAX_B1, "Default stage_backdrop_mode is DEPTH_PARALLAX_B1 (Option B1)", failures)

	# 2. Verify Preset -> Custom transition & Cloth LOD distances
	gm.call("set_cloth_lod_tier", GfxMgr.ClothLodTier.ULTRA_45M, false)
	_assert_cond(int(gm.get("current_preset")) == GfxMgr.QualityPreset.CUSTOM, "Modifying sub-setting flips preset to CUSTOM", failures)
	_assert_cond(is_equal_approx(float(gm.call("get_active_cloth_lod_distance_m")), 45.0), "ULTRA_45M cloth LOD distance is 45.0 m", failures)

	gm.call("cycle_preset")
	_assert_cond(int(gm.get("current_preset")) == GfxMgr.QualityPreset.LOW, "cycle_preset from CUSTOM wraps cleanly to LOW", failures)
	_assert_cond(is_equal_approx(float(gm.call("get_active_cloth_lod_distance_m")), 18.0), "LOW cloth LOD distance is 18.0 m", failures)

	# 3. Verify [shader_globals] synchronization & Halftone Off=0.0 memory retention across both Manga Halftone & Manga Hatch
	gm.call("set_anime_shader_style", GfxMgr.AnimeShaderStyle.MODERN, false)
	gm.call("set_anime_halftone", GfxMgr.HalftoneMode.MANGA_HALFTONE, 0.62, false)
	gm.call("set_anime_halftone_scale", 0.65, false)
	_assert_cond(int(gm.get("anime_halftone_mode")) == GfxMgr.HalftoneMode.MANGA_HALFTONE, "HalftoneMode updated to MANGA_HALFTONE (1)", failures)
	_assert_cond(absf(float(gm.get("anime_halftone_scale")) - 0.65) < 0.005, "anime_halftone_scale updated to 0.65", failures)
	_assert_cond(String(gm.call("get_halftone_mode_label", 0)) == "No Halftone", "Label 0 is 'No Halftone'", failures)
	_assert_cond(String(gm.call("get_halftone_mode_label", 1)) == "Manga Halftone", "Label 1 is 'Manga Halftone'", failures)
	_assert_cond(String(gm.call("get_halftone_mode_label", 2)) == "Manga Hatch", "Label 2 is 'Manga Hatch'", failures)

	gm.call("set_anime_halftone", GfxMgr.HalftoneMode.MANGA_HATCH, 0.68, false)
	gm.call("set_anime_outline", GfxMgr.OutlineMode.DARK_GENGA, 1.25, false)
	_assert_cond(int(gm.get("anime_shader_style")) == GfxMgr.AnimeShaderStyle.MODERN, "AnimeShaderStyle updated to MODERN", failures)
	_assert_cond(int(gm.get("anime_halftone_mode")) == GfxMgr.HalftoneMode.MANGA_HATCH, "HalftoneMode updated to MANGA_HATCH (2)", failures)
	_assert_cond(int(gm.get("anime_outline_mode")) == GfxMgr.OutlineMode.DARK_GENGA, "OutlineMode updated to DARK_GENGA", failures)

	gm.call("set_anime_halftone", GfxMgr.HalftoneMode.OFF, -1.0, false)
	_assert_cond(int(gm.get("anime_halftone_mode")) == GfxMgr.HalftoneMode.OFF, "HalftoneMode toggled to OFF", failures)
	_assert_cond(absf(float(gm.get("anime_halftone_strength")) - 0.68) < 0.005, "Saved anime_halftone_strength (0.68) retained when toggled OFF", failures)

	# 4. Verify ConfigFile persistence round-trip
	gm.set("window_mode", GfxMgr.WindowMode.WINDOWED)
	gm.set("resolution", Vector2i(1600, 900))
	gm.call("set_vsync_and_fps", GfxMgr.VSyncOption.ADAPTIVE, 120, false)
	gm.call("set_anime_halftone", GfxMgr.HalftoneMode.MANGA_HATCH, 0.72, false)
	gm.call("set_anime_halftone_scale", 0.75, false)
	gm.call("set_paint_strokes_style", GfxMgr.PaintStrokesStyle.BRUSH_STROKES, false)
	gm.call("set_optical_profile", GfxMgr.OpticalProfile.SHINKAI_CINEMA, false)
	_assert_cond(int(gm.get("optical_profile")) == GfxMgr.OpticalProfile.SHINKAI_CINEMA, "set_optical_profile updated to SHINKAI_CINEMA", failures)
	_assert_cond(int(gm.get("paint_strokes_style")) == GfxMgr.PaintStrokesStyle.BRUSH_STROKES, "A new optical profile keeps the style of the paint strokes", failures)
	gm.call("set_paint_strokes_style", GfxMgr.PaintStrokesStyle.CRISP_PATCHES, false)
	_assert_cond(int(gm.get("optical_profile")) == GfxMgr.OpticalProfile.SHINKAI_CINEMA, "A new style of the paint strokes keeps the optical profile", failures)
	gm.call("set_soft_glow_strength", 1.24, false)
	gm.call("set_atmospheric_haze_strength", 1.16, false)
	gm.call("set_dof_blur_strength", 0.88, false)
	gm.call("set_dof_focus_distance_m", 32.0, false)
	gm.call("set_dof_transition_span_m", 195.0, false)
	gm.call("set_paint_strokes_strength", 0.64, false)
	gm.call("set_paint_strokes_from_m", 57.0, false)
	gm.call("set_paint_strokes_span_m", 90.0, false)
	_assert_cond(int(gm.get("optical_profile")) == GfxMgr.OpticalProfile.CUSTOM, "Tweaking optical slider flips OpticalProfile to CUSTOM", failures)
	gm.call("set_volumetric_clouds_enabled", false, false)
	gm.call("set_distant_forest_mode", GfxMgr.DistantForestMode.VALLEY_ONLY, false)
	gm.call("set_stage_backdrop_mode", GfxMgr.StageBackdropMode.HYBRID_3D_B2, false)
	var save_err: Error = gm.call("save_settings", TEST_GFX_CFG) as Error
	_assert_cond(save_err == OK, "save_settings(TEST_GFX_CFG) returned OK", failures)

	gm.call("reset_to_defaults", false, false, TEST_GFX_CFG)
	_assert_cond(int(gm.get("anime_shader_style")) == 0, "reset_to_defaults reset style to 0", failures)
	_assert_cond(int(gm.get("paint_strokes_style")) == GfxMgr.PaintStrokesStyle.SOFT_DABS, "reset_to_defaults reset the paint strokes to SOFT_DABS", failures)

	var load_err: Error = gm.call("load_settings", TEST_GFX_CFG, false) as Error
	_assert_cond(load_err == OK, "load_settings(TEST_GFX_CFG) returned OK", failures)
	_assert_cond(int(gm.get("window_mode")) == GfxMgr.WindowMode.WINDOWED, "Restored window_mode == WINDOWED", failures)
	_assert_cond((gm.get("resolution") as Vector2i) == Vector2i(1600, 900), "Restored resolution == 1600x900", failures)
	_assert_cond(int(gm.get("vsync_option")) == GfxMgr.VSyncOption.ADAPTIVE, "Restored vsync_option == ADAPTIVE", failures)
	_assert_cond(int(gm.get("max_fps")) == 120, "Restored max_fps == 120", failures)
	_assert_cond(int(gm.get("anime_shader_style")) == GfxMgr.AnimeShaderStyle.MODERN, "Restored anime_shader_style == MODERN", failures)
	_assert_cond(int(gm.get("anime_halftone_mode")) == GfxMgr.HalftoneMode.MANGA_HATCH, "Restored anime_halftone_mode == MANGA_HATCH", failures)
	_assert_cond(absf(float(gm.get("anime_halftone_strength")) - 0.72) < 0.005, "Restored anime_halftone_strength == 0.72", failures)
	_assert_cond(absf(float(gm.get("anime_halftone_scale")) - 0.75) < 0.005, "Restored anime_halftone_scale == 0.75", failures)
	_assert_cond(int(gm.get("anime_outline_mode")) == GfxMgr.OutlineMode.DARK_GENGA, "Restored anime_outline_mode == DARK_GENGA", failures)
	_assert_cond(absf(float(gm.get("anime_outline_strength")) - 1.25) < 0.005, "Restored anime_outline_strength == 1.25", failures)
	_assert_cond(int(gm.get("optical_profile")) == GfxMgr.OpticalProfile.CUSTOM, "Restored optical_profile == CUSTOM", failures)
	_assert_cond(absf(float(gm.get("soft_glow_strength")) - 1.24) < 0.005, "Restored soft_glow_strength == 1.24", failures)
	_assert_cond(absf(float(gm.get("atmospheric_haze_strength")) - 1.16) < 0.005, "Restored atmospheric_haze_strength == 1.16", failures)
	_assert_cond(absf(float(gm.get("dof_blur_strength")) - 0.88) < 0.005, "Restored dof_blur_strength == 0.88", failures)
	_assert_cond(absf(float(gm.get("dof_focus_distance_m")) - 32.0) < 0.05, "Restored dof_focus_distance_m == 32.0", failures)
	_assert_cond(absf(float(gm.get("dof_transition_span_m")) - 195.0) < 0.05, "Restored dof_transition_span_m == 195.0", failures)
	_assert_cond(absf(float(gm.get("paint_strokes_strength")) - 0.64) < 0.005, "Restored paint_strokes_strength == 0.64", failures)
	_assert_cond((gm.call("get_paint_strokes") as Vector3).is_equal_approx(Vector3(0.64, 57.0, 90.0)), "Restored the distances of the paint strokes, 57 m and 90 m, apart from the blur", failures)
	_assert_cond(int(gm.get("paint_strokes_style")) == GfxMgr.PaintStrokesStyle.CRISP_PATCHES, "Restored paint_strokes_style == CRISP_PATCHES", failures)
	_assert_cond(bool(gm.get("volumetric_clouds_enabled")) == false, "Restored volumetric_clouds_enabled == false", failures)
	_assert_cond(int(gm.get("distant_forest_mode")) == GfxMgr.DistantForestMode.VALLEY_ONLY, "Restored distant_forest_mode == VALLEY_ONLY", failures)
	_assert_cond(int(gm.get("stage_backdrop_mode")) == GfxMgr.StageBackdropMode.HYBRID_3D_B2, "Restored stage_backdrop_mode == HYBRID_3D_B2", failures)

	# Every style of the paint strokes has its own shader, and all take the same strength and distances
	var strokes: PaintStrokes3D = PaintStrokes3D.new()
	var strokes_mat: ShaderMaterial = strokes.material_override as ShaderMaterial
	var strokes_shaders: Dictionary = {}
	for strokes_style: int in GfxMgr.PaintStrokesStyle.values():
		strokes.apply(Vector3(0.64, 57.0, 90.0), strokes_style)
		strokes_shaders[strokes_mat.shader] = true
		var takes: Array = strokes_mat.shader.get_shader_uniform_list().map(func(u: Dictionary) -> String: return String(u["name"]))
		for value_name: String in ["dab", "bold", "from_m", "over_m"]:
			_assert_cond(takes.has(value_name), "Paint strokes style %d takes the value %s" % [strokes_style, value_name], failures)
		_assert_cond(is_equal_approx(float(strokes_mat.get_shader_parameter("from_m")), 57.0), "Paint strokes style %d begins at 57 m" % strokes_style, failures)
	_assert_cond(strokes_shaders.size() == 3, "The three styles of the paint strokes have three shaders", failures)
	strokes.free()

	# 5. Verify SaveManager Gameplay & Controls round-trip
	sm.set("flight_wind_assist", false)
	sm.set("flight_steady_camera", true)
	sm.set("flight_invert_pitch", true)
	sm.set("auto_gallop_assist", true)
	sm.set("camera_shake_enabled", false)
	var gp_save_err: Error = sm.call("save_gameplay_settings", TEST_GAMEPLAY_JSON) as Error
	_assert_cond(gp_save_err == OK, "save_gameplay_settings returned OK", failures)
	sm.call("reset_gameplay_settings", false, TEST_GAMEPLAY_JSON)
	_assert_cond(bool(sm.get("flight_wind_assist")) == true, "reset_gameplay_settings reset flight_wind_assist to true", failures)
	var gp_load_err: Error = sm.call("load_gameplay_settings", TEST_GAMEPLAY_JSON) as Error
	_assert_cond(gp_load_err == OK, "load_gameplay_settings returned OK", failures)
	_assert_cond(bool(sm.get("flight_wind_assist")) == false, "Restored flight_wind_assist == false", failures)
	_assert_cond(bool(sm.get("flight_steady_camera")) == true, "Restored flight_steady_camera == true", failures)
	_assert_cond(bool(sm.get("flight_invert_pitch")) == true, "Restored flight_invert_pitch == true", failures)
	_assert_cond(bool(sm.get("auto_gallop_assist")) == true, "Restored auto_gallop_assist == true", failures)
	_assert_cond(bool(sm.get("camera_shake_enabled")) == false, "Restored camera_shake_enabled == false", failures)

	# 6. Verify Main Menu Option A Settings UI & Configurator 1:1 Studio Graphics instantiation
	var mm_packed: PackedScene = ResourceLoader.load("res://scenes/ui/main_menu.tscn") as PackedScene
	_assert_cond(mm_packed != null, "Loaded main_menu.tscn", failures)
	if mm_packed != null:
		var mm: Node = mm_packed.instantiate()
		get_root().add_child(mm)
		await process_frame
		await process_frame
		var b_titles: Array = mm.get("_blade_titles") as Array
		_assert_cond(b_titles.size() == 9 and (b_titles[3] as Label).text == "Settings" and (b_titles[5] as Label).text == "Princesses" and (b_titles[6] as Label).text == "Princes & Crafts" and (b_titles[7] as Label).text == "Solo Race" and (b_titles[8] as Label).text == "Tailor Race", "Main Menu has 9 blades with Blade 3 'Settings', Blade 5 'Princesses', Blade 6 'Princes & Crafts', Blade 7 'Solo Race', and Blade 8 'Tailor Race'", failures)
		mm.call("set_settings_open", true, 0)
		await process_frame
		_assert_cond(bool(mm.get("_settings_open")) == true, "Main Menu set_settings_open(true) opened Option A Settings", failures)
		var sp: RoyalSettingsPanel = mm.get("_settings_panel") as RoyalSettingsPanel
		_assert_cond(sp != null and sp.visible, "RoyalSettingsPanel is instantiated and visible", failures)
		if sp != null:
			sp.select_tab(1)
			await process_frame
			sp.select_tab(2)
			await process_frame
			sp.select_tab(0)
			await process_frame
			_press_strokes_styles(sp, gm, failures)
		mm.call("set_settings_open", false)
		await process_frame
		_assert_cond(bool(mm.get("_settings_open")) == false and (mm.get("_left_col") as Control).visible, "Closing Settings restores Main Menu blades", failures)
		mm.queue_free()
		await process_frame

	for cfg_scene_path: String in ["res://scenes/ui/character_creator.tscn", "res://scenes/ui/mounts_configurator.tscn"]:
		var sc_packed: PackedScene = ResourceLoader.load(cfg_scene_path) as PackedScene
		_assert_cond(sc_packed != null, "Loaded %s" % cfg_scene_path, failures)
		if sc_packed != null:
			var inst: Node = sc_packed.instantiate()
			get_root().add_child(inst)
			await process_frame
			await process_frame
			inst.call("set_studio_drawer_open", true, 2)
			await process_frame
			var studio_sp: RoyalSettingsPanel = inst.get("_studio_settings_panel") as RoyalSettingsPanel
			_assert_cond(studio_sp != null, "%s has shared StudioGraphicsPanel (RoyalSettingsPanel)" % cfg_scene_path, failures)
			inst.queue_free()
			await process_frame

	# 7. Verify In-Game Proving Grounds ESC Game Menu & Shared RoyalSettingsPanel overlay
	var tg_hud: TrainingGroundHud = TrainingGroundHud.new()
	get_root().add_child(tg_hud)
	await process_frame
	tg_hud.set_game_menu_open(true)
	await process_frame
	_assert_cond(tg_hud.is_game_menu_or_settings_open(), "TrainingGroundHud ESC Royal Game Menu opens cleanly", failures)
	tg_hud.set_settings_open(true, 0)
	await process_frame
	var pg_sp: RoyalSettingsPanel = tg_hud.get("_settings_panel") as RoyalSettingsPanel
	_assert_cond(pg_sp != null and pg_sp.visible, "TrainingGroundHud ESC menu opens shared RoyalSettingsPanel (Graphics tab)", failures)
	tg_hud.set_settings_open(false)
	_press_strokes_styles(tg_hud, gm, failures)
	tg_hud.queue_free()
	await process_frame

	# Clean up temp test files & restore clean runtime defaults
	if FileAccess.file_exists(TEST_GFX_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_GFX_CFG))
	if FileAccess.file_exists(TEST_GAMEPLAY_JSON):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_GAMEPLAY_JSON))
	gm.call("reset_to_defaults", false, false, TEST_GFX_CFG)
	sm.call("reset_gameplay_settings", false, TEST_GAMEPLAY_JSON)
	Engine.max_fps = 0

	if failures.is_empty():
		print("[headless_settings_shader_verify] PASS: All settings, persistence, [shader_globals], Main Menu Option A, and 1:1 Studio drawer tests passed!")
		quit(0)
	else:
		printerr("[headless_settings_shader_verify] FAILED %d check(s)." % failures.size())
		quit(1)
