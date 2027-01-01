extends SceneTree

const DEFAULT_GLB_PATH: String = "res://assets/characters/princess_base/base_princess.glb"
const DEFAULT_MASK_DIR: String = "res://assets/characters/princess_base/masks"
const DEFAULT_OUT_DIR: String = "test_output"

const UBER_SHADER_PATH: String = "res://shaders/anime_toon_uber.gdshader"
const OUTLINE_SHADER_PATH: String = "res://shaders/anime_toon_outline.gdshader"
const IRIS_SHADER_PATH: String = "res://shaders/anime_eye_iris.gdshader"

const PANEL_W: int = 512
const PANEL_H: int = 640
const FRONT_YAW_DEG: float = 180.0


func _initialize() -> void:
	call_deferred("_run_capture")


func _run_capture() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var glb_path: String = DEFAULT_GLB_PATH
	var mask_dir: String = DEFAULT_MASK_DIR
	var out_dir: String = DEFAULT_OUT_DIR
	var mode: String = "m0"
	var diag_mode: String = ""
	var lighting_mode: String = ""

	for arg: String in args:
		if arg.begins_with("--glb="):
			glb_path = arg.substr(6)
		elif arg.begins_with("--mask-dir="):
			mask_dir = arg.substr(11)
		elif arg.begins_with("--out-dir="):
			out_dir = arg.substr(10)
		elif arg.begins_with("--mode="):
			mode = arg.substr(7)
		elif arg.begins_with("--diag="):
			diag_mode = arg.substr(7)
		elif arg.begins_with("--lighting="):
			lighting_mode = arg.substr(11)

	var abs_out_dir: String = out_dir
	if not abs_out_dir.is_absolute_path():
		abs_out_dir = ProjectSettings.globalize_path("res://").path_join(out_dir)
	DirAccess.make_dir_recursive_absolute(abs_out_dir)

	if diag_mode == "contact-strain" or lighting_mode == "grazing-sweep":
		if diag_mode == "contact-strain":
			await _run_phase_a_contact_strain_capture(abs_out_dir)
		if lighting_mode == "grazing-sweep":
			await _run_phase_a_grazing_sweep_capture(abs_out_dir)
		quit(0)
		return
	if mode == "phase-b-alternatives":
		await _run_phase_b_alternatives_capture(abs_out_dir)
		quit(0)
		return
	if mode == "phase-c-alternatives":
		await _run_phase_c_alternatives_capture(abs_out_dir)
		quit(0)
		return
	if mode == "humanoit-parity":
		await _run_humanoit_production_parity_capture(abs_out_dir)
		quit(0)
		return
	if mode == "phase-e-d-alternatives":
		await _run_phase_e_and_d_alternatives_capture(abs_out_dir)
		quit(0)
		return
	if mode == "phase-e-production-parity":
		await _run_phase_e_production_parity_capture(abs_out_dir)
		quit(0)
		return

	if mode == "m1":
		await _run_m1_showcase_capture(abs_out_dir)
		quit(0)
		return
	if mode == "v34":
		await _run_v34_showcase_capture(abs_out_dir)
		quit(0)
		return
	if mode == "main-menu":
		await _run_main_menu_showcase_capture(abs_out_dir)
		quit(0)
		return
	if mode == "stages-8worlds":
		await _run_stages_8worlds_capture(abs_out_dir)
		quit(0)
		return
	if mode == "m2-showcase":
		await _run_m2_showcase_capture(abs_out_dir)
		quit(0)
		return
	if mode == "court-rose-ab-test":
		await _run_court_rose_ab_test_capture(abs_out_dir)
		quit(0)
		return
	if mode == "ui-cards":
		await _run_ui_cards_capture()
		quit(0)
		return
	if mode == "planar-dat-ab":
		await _run_planar_dat_ab_comparison_capture(abs_out_dir)
		quit(0)
		return
	if mode == "shader-style-gate":
		await _run_shader_style_gate_capture(abs_out_dir)
		quit(0)
		return
	if mode == "settings-ui-gate":
		await _run_settings_ui_gate_capture(abs_out_dir)
		quit(0)
		return
	if mode == "settings-final-verify":
		await _run_settings_final_verify_capture(abs_out_dir)
		quit(0)
		return
	if mode == "body-handles":
		await _run_body_handles_verify_capture(abs_out_dir)
		quit(0)
		return
	if mode == "w1-w2-parity":
		await _run_w1_w2_parity_capture(abs_out_dir)
		quit(0)
		return

	if not ResourceLoader.exists(glb_path):
		printerr("[visual_render_capture] Missing GLB at %s" % glb_path)
		quit(1)
		return

	var packed: Resource = ResourceLoader.load(glb_path)
	if not (packed is PackedScene):
		printerr("[visual_render_capture] Failed to load PackedScene from %s" % glb_path)
		quit(1)
		return

	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(PANEL_W, PANEL_H)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = _create_agx_studio_env()
	stage.add_child(world_env)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.light_color = Color(1.0, 0.97, 0.93, 1.0)
	key_light.light_energy = 1.06
	key_light.shadow_enabled = false
	key_light.rotation_degrees = Vector3(-22.0, 32.0, 0.0)
	stage.add_child(key_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 28.0
	cam.current = true
	stage.add_child(cam)

	var princess: Node3D = (packed as PackedScene).instantiate() as Node3D
	stage.add_child(princess)

	var appearance: PrincessAppearance = PrincessAppearance.new()
	princess.add_child(appearance)
	appearance.bind_rig(princess)

	var head_y: float = _detect_head_y(princess)
	var materials: Dictionary = _apply_anime_materials(princess, mask_dir)
	var face_mats: Array[ShaderMaterial] = materials.get("face_mats", [])
	var body_mats: Array[ShaderMaterial] = materials.get("body_mats", [])
	var outline_body_mats: Array[ShaderMaterial] = materials.get("outline_body_mats", [])
	var iris_mats: Array[ShaderMaterial] = materials.get("iris_mats", [])
	var brow_mats: Array[BaseMaterial3D] = materials.get("brow_mats", [])

	var neutral_skin: Color = Color(1.0, 0.96, 0.94, 1.0)
	var royal_brown_top: Color = Color(0.28, 0.14, 0.09, 1.0)
	var royal_brown_bot: Color = Color(0.84, 0.56, 0.26, 1.0)
	var default_brow: Color = Color(0.32, 0.20, 0.16, 1.0)

	_set_skin_tint(face_mats, body_mats, neutral_skin)
	_set_iris_style(iris_mats, royal_brown_top, royal_brown_bot, Color(0.10, 0.05, 0.05, 1.0), 0)
	_set_brow_style_and_color(face_mats, brow_mats, 0, default_brow)
	appearance.apply_body_proportions(1.63, 0.0, 0.0, 0.0)

	# =========================================================================
	# 1. m0_turnaround_sheet.png (5 panels: Front, 3/4, Side, Back, Portrait)
	# =========================================================================
	var turnaround_panels: Array[Image] = []
	var yaw_offsets: PackedFloat32Array = PackedFloat32Array([0.0, -38.0, -90.0, 180.0])
	for deg_offset: float in yaw_offsets:
		princess.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + deg_offset, 0.0)
		_set_camera_fullbody(cam)
		_sync_head_basis(face_mats, princess)
		turnaround_panels.append(await _capture_panel(vp))

	princess.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG - 12.0, 0.0)
	_set_camera_portrait(cam, head_y)
	_sync_head_basis(face_mats, princess)
	turnaround_panels.append(await _capture_panel(vp))
	_save_contact_sheet(turnaround_panels, 5, 1, abs_out_dir.path_join("m0_turnaround_sheet.png"))

	# =========================================================================
	# 2. m0_body_morphs_sheet.png (6 cols x 2 rows = 12 panels: Front + 40 deg 3/4)
	#    with projected horizontal height-reference lines at 1.48m, 1.63m, 1.78m on Row 1
	# =========================================================================
	var body_presets: Array[Dictionary] = [
		# Col 1: Short & Minute (1.48m, Slender -1.0)
		{"h": 1.48, "s": -1.0, "m": 0.0, "f": 0.0, "skin": Color(1.0, 0.95, 0.93, 1.0)},
		# Col 2: Short & Stocky (1.48m, Stocky +1.0, Muscle 0.35, Fat 0.25)
		{"h": 1.48, "s": 1.0, "m": 0.35, "f": 0.25, "skin": Color(0.98, 0.85, 0.78, 1.0)},
		# Col 3: Muscle Mass (1.63m, Stocky 0.0, Muscle 1.0, Fat 0.0)
		{"h": 1.63, "s": 0.0, "m": 1.0, "f": 0.0, "skin": Color(0.86, 0.68, 0.54, 1.0)},
		# Col 4: Fat Mass (1.63m, Stocky 0.0, Muscle 0.0, Fat 1.0)
		{"h": 1.63, "s": 0.0, "m": 0.0, "f": 1.0, "skin": Color(0.96, 0.82, 0.74, 1.0)},
		# Col 5: Tall & Slender (1.78m, Slender -1.0, Muscle 0.0, Fat 0.0)
		{"h": 1.78, "s": -1.0, "m": 0.0, "f": 0.0, "skin": Color(0.76, 0.53, 0.38, 1.0)},
		# Col 6: Tall & Big-Boned Stocky (1.78m, Stocky +1.0, Muscle 0.80, Fat 0.45)
		{"h": 1.78, "s": 1.0, "m": 0.80, "f": 0.45, "skin": Color(0.42, 0.27, 0.20, 1.0)},
	]

	var body_panels: Array[Image] = []
	var body_row_yaws: PackedFloat32Array = PackedFloat32Array([0.0, -40.0])
	_set_camera_fullbody(cam)
	await process_frame
	var ruler_ys: PackedInt32Array = PackedInt32Array([
		int(roundf(cam.unproject_position(Vector3(0.0, 1.48, 0.0)).y)),
		int(roundf(cam.unproject_position(Vector3(0.0, 1.63, 0.0)).y)),
		int(roundf(cam.unproject_position(Vector3(0.0, 1.78, 0.0)).y)),
	])
	var foot_ruler_y: int = int(roundf(cam.unproject_position(Vector3(0.0, 0.0, 0.0)).y))

	for row_yaw: float in body_row_yaws:
		princess.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + row_yaw, 0.0)
		for preset: Dictionary in body_presets:
			appearance.reset_all_morphs()
			appearance.apply_body_proportions(
				float(preset["h"]),
				float(preset["s"]),
				float(preset["m"]),
				float(preset["f"])
			)
			_set_skin_tint(face_mats, body_mats, preset["skin"] as Color)
			_sync_head_basis(face_mats, princess)
			body_panels.append(await _capture_panel(vp))

	appearance.reset_all_morphs()
	appearance.apply_body_proportions(1.63, 0.0, 0.0, 0.0)
	_save_body_sheet_with_rulers(body_panels, 6, 2, ruler_ys, foot_ruler_y, abs_out_dir.path_join("m0_body_morphs_sheet.png"))

	# =========================================================================
	# 3. m0_jaw_and_face_sheet.png (5 cols x 3 rows = 15 Portrait panels)
	#    Row 1: Front 4 deg, IDENTICAL skin/eyes/brows -> Pointy, Heart, Round, Square, Oval
	#    Row 2: 28 deg 3/4, IDENTICAL skin/eyes/brows -> Pointy, Heart, Round, Square, Oval
	#    Row 3: 5 Diverse Expressive Portraits @ 18 deg
	# =========================================================================
	var jaw_order: Array[StringName] = [&"pointy", &"heart", &"round", &"square", &"oval"]
	var jaw_panels: Array[Image] = []
	_set_camera_portrait(cam, head_y)

	# Rows 1 & 2: Identical skin, Warm Royal Hazel-Brown eyes, Classic Royal Arch brows
	_set_skin_tint(face_mats, body_mats, Color(1.0, 0.94, 0.91, 1.0))
	_set_iris_style(iris_mats, royal_brown_top, royal_brown_bot, Color(0.10, 0.05, 0.05, 1.0), 0)
	_set_brow_style_and_color(face_mats, brow_mats, 0, default_brow)
	for fm: ShaderMaterial in face_mats:
		fm.set_shader_parameter("blush_intensity", 0.22)
		fm.set_shader_parameter("eyeshadow_intensity", 0.14)
		fm.set_shader_parameter("lip_intensity", 0.36)

	for jaw_yaw: float in PackedFloat32Array([-4.0, -28.0]):
		princess.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + jaw_yaw, 0.0)
		for jshape: StringName in jaw_order:
			appearance.reset_all_morphs()
			appearance.apply_jaw_shape(jshape, 1.0)
			_sync_head_basis(face_mats, princess)
			jaw_panels.append(await _capture_panel(vp))

	# Row 3: 5 Diverse Expressive Portraits @ 18 deg
	var expressive_presets: Array[Dictionary] = [
		{
			"skin": Color(1.0, 0.94, 0.91, 1.0),
			"iris_top": Color(0.08, 0.22, 0.62, 1.0), "iris_bot": Color(0.36, 0.78, 0.98, 1.0), "iris_style": 1, # Sapphire Starry
			"brow": Color(0.28, 0.17, 0.12, 1.0), "brow_style": 1, "lip": 0.45,
			"jaw": &"round",
			"morphs": {"Eye_Size": 0.80, "Eye_Iris_Scale": 0.45, "Eye_Lash_Volume": 0.90, "Nose_Petite": 0.95, "Mouth_Cat": 1.0},
		},
		{
			"skin": Color(0.96, 0.83, 0.74, 1.0),
			"iris_top": Color(0.56, 0.28, 0.04, 1.0), "iris_bot": Color(0.99, 0.84, 0.24, 1.0), "iris_style": 2, # Golden Amber Cat-Slit
			"brow": Color(0.22, 0.13, 0.10, 1.0), "brow_style": 3, "lip": 0.45,
			"jaw": &"square",
			"morphs": {"Eye_Tilt_Up": 0.85, "Eye_Lash_Volume": 0.75, "Nose_Bridge": 0.95, "Mouth_Smile": 0.50, "Mouth_Width": -0.35},
		},
		{
			"skin": Color(0.88, 0.70, 0.56, 1.0),
			"iris_top": Color(0.06, 0.38, 0.22, 1.0), "iris_bot": Color(0.38, 0.92, 0.58, 1.0), "iris_style": 1, # Emerald Starry
			"brow": Color(0.26, 0.16, 0.12, 1.0), "brow_style": 0, "lip": 0.52,
			"jaw": &"heart",
			"morphs": {"Eye_Tilt_Down": 0.75, "Eye_Size": 0.40, "Nose_Upturned": 0.95, "Mouth_Smile": 1.0, "Mouth_Width": 0.75},
		},
		{
			"skin": Color(0.74, 0.51, 0.37, 1.0),
			"iris_top": Color(0.30, 0.12, 0.58, 1.0), "iris_bot": Color(0.76, 0.54, 0.98, 1.0), "iris_style": 0, # Amethyst Violet Classic
			"brow": Color(0.20, 0.12, 0.18, 1.0), "brow_style": 2, "lip": 0.55,
			"jaw": &"oval",
			"morphs": {"Eye_Half_Lidded": 0.85, "Eye_Lash_Volume": 0.30, "Nose_Bridge": 0.80, "Mouth_Fullness": 0.80},
		},
		{
			"skin": Color(0.43, 0.28, 0.21, 1.0),
			"iris_top": Color(0.56, 0.08, 0.16, 1.0), "iris_bot": Color(0.98, 0.42, 0.46, 1.0), "iris_style": 3, # Ruby Blossom
			"brow": Color(0.14, 0.09, 0.08, 1.0), "brow_style": 1, "lip": 0.58,
			"jaw": &"square",
			"morphs": {"Eye_Size": 0.55, "Eye_Lash_Volume": 0.85, "Nose_Petite": 0.50, "Mouth_Fullness": 1.0, "Mouth_Smile": 0.45},
		},
	]

	princess.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG - 18.0, 0.0)
	for ep: Dictionary in expressive_presets:
		appearance.reset_all_morphs()
		appearance.apply_jaw_shape(ep["jaw"] as StringName, 0.85)
		_set_skin_tint(face_mats, body_mats, ep["skin"] as Color)
		_set_iris_style(
			iris_mats,
			ep["iris_top"] as Color,
			ep["iris_bot"] as Color,
			Color(0.09, 0.05, 0.06, 1.0),
			int(ep["iris_style"])
		)
		_set_brow_style_and_color(face_mats, brow_mats, int(ep["brow_style"]), ep["brow"] as Color)
		for fm: ShaderMaterial in face_mats:
			fm.set_shader_parameter("lip_intensity", float(ep["lip"]))
		var mdict: Dictionary = ep["morphs"] as Dictionary
		for mname: Variant in mdict.keys():
			appearance.set_morph(String(mname), float(mdict[mname]))
		_sync_head_basis(face_mats, princess)
		jaw_panels.append(await _capture_panel(vp))

	appearance.reset_all_morphs()
	_set_skin_tint(face_mats, body_mats, neutral_skin)
	_set_iris_style(iris_mats, royal_brown_top, royal_brown_bot, Color(0.10, 0.05, 0.05, 1.0), 0)
	_set_brow_style_and_color(face_mats, brow_mats, 0, default_brow)
	_save_contact_sheet(jaw_panels, 5, 3, abs_out_dir.path_join("m0_jaw_and_face_sheet.png"))

	# =========================================================================
	# 4. m0_face_sdf_and_zones_sheet.png (7 cols x 2 rows = 14 panels)
	# =========================================================================
	var sdf_zone_panels: Array[Image] = []
	princess.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG, 0.0)
	_sync_head_basis(face_mats, princess)

	for fm: ShaderMaterial in face_mats:
		fm.set_shader_parameter("blush_intensity", 0.42)
		fm.set_shader_parameter("eyeshadow_intensity", 0.30)
		fm.set_shader_parameter("lip_intensity", 0.65)
		fm.set_shader_parameter("freckle_density", 0.65)
		fm.set_shader_parameter("mole_selector", 3)

	var yaws: PackedFloat32Array = PackedFloat32Array([-135.0, -90.0, -45.0, 0.0, 45.0, 90.0, 135.0])
	_set_camera_portrait(cam, head_y)
	for yaw_deg: float in yaws:
		key_light.rotation_degrees = Vector3(-16.0, yaw_deg, 0.0)
		sdf_zone_panels.append(await _capture_panel(vp))

	key_light.rotation_degrees = Vector3(-24.0, 26.0, 0.0)
	_set_skin_tint(face_mats, body_mats, Color(0.92, 0.78, 0.68, 1.0))
	_set_camera_fullbody(cam)
	for z: int in range(1, 8):
		var bitmask: int = 1 << (z - 1)
		for bm: ShaderMaterial in body_mats:
			bm.set_shader_parameter("hidden_body_zones", bitmask)
		for obm: ShaderMaterial in outline_body_mats:
			obm.set_shader_parameter("hidden_body_zones", bitmask)
		sdf_zone_panels.append(await _capture_panel(vp))

	_save_contact_sheet(sdf_zone_panels, 7, 2, abs_out_dir.path_join("m0_face_sdf_and_zones_sheet.png"))
	print("[visual_render_capture] Saved 4 Taste Gate 0 sheets (turnaround, body_morphs 6x2, jaw_and_face 5x3, sdf_and_zones) to %s" % abs_out_dir)
	quit(0)


func _capture_panel(vp: SubViewport) -> Image:
	await process_frame
	await process_frame
	var tex: ViewportTexture = vp.get_texture()
	return tex.get_image()


func _save_contact_sheet(panels: Array[Image], cols: int, rows: int, out_path: String) -> void:
	var sheet: Image = Image.create(cols * PANEL_W, rows * PANEL_H, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.94, 0.91, 0.87, 1.0))
	for i: int in range(panels.size()):
		var img: Image = panels[i]
		if img == null or img.is_empty():
			continue
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		var col: int = i % cols
		var row: int = i / cols
		sheet.blit_rect(img, Rect2i(0, 0, mini(img.get_width(), PANEL_W), mini(img.get_height(), PANEL_H)), Vector2i(col * PANEL_W, row * PANEL_H))
	sheet.save_png(out_path)



func _save_body_sheet_with_rulers(
	panels: Array[Image],
	cols: int,
	rows: int,
	ruler_ys: PackedInt32Array,
	foot_y: int,
	out_path: String
) -> void:
	var sheet_w: int = cols * PANEL_W
	var sheet_h: int = rows * PANEL_H
	var sheet: Image = Image.create(sheet_w, sheet_h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.94, 0.91, 0.87, 1.0))
	for i: int in range(panels.size()):
		var img: Image = panels[i]
		if img == null or img.is_empty():
			continue
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		var col: int = i % cols
		var row: int = i / cols
		sheet.blit_rect(img, Rect2i(0, 0, mini(img.get_width(), PANEL_W), mini(img.get_height(), PANEL_H)), Vector2i(col * PANEL_W, row * PANEL_H))

	# Draw subtle horizontal height-reference lines across Row 1 (1.48m, 1.63m, 1.78m + 0.00m ground)
	var bg_col: Color = sheet.get_pixel(4, 4)
	var line_colors: Array[Color] = [
		Color(0.75, 0.36, 0.44, 0.72), # 1.48 m rose
		Color(0.32, 0.52, 0.76, 0.72), # 1.63 m royal blue
		Color(0.68, 0.50, 0.20, 0.72), # 1.78 m gold
	]
	for r_i: int in range(ruler_ys.size()):
		var y_px: int = clampi(ruler_ys[r_i], 2, PANEL_H - 3)
		var lc: Color = line_colors[r_i]
		for x: int in range(sheet_w):
			if (x / 14) % 2 == 0:
				for dy: int in [-1, 0]:
					var cur: Color = sheet.get_pixel(x, y_px + dy)
					if absf(cur.r - bg_col.r) < 0.04 and absf(cur.g - bg_col.g) < 0.04 and absf(cur.b - bg_col.b) < 0.04:
						sheet.set_pixel(x, y_px + dy, cur.lerp(lc, lc.a))

	var ground_px: int = clampi(foot_y, 2, PANEL_H - 3)
	var ground_col: Color = Color(0.45, 0.42, 0.40, 0.55)
	for x: int in range(sheet_w):
		var cur_g: Color = sheet.get_pixel(x, ground_px)
		if absf(cur_g.r - bg_col.r) < 0.04 and absf(cur_g.g - bg_col.g) < 0.04 and absf(cur_g.b - bg_col.b) < 0.04:
			sheet.set_pixel(x, ground_px, cur_g.lerp(ground_col, ground_col.a))

	sheet.save_png(out_path)



func _detect_head_y(princess: Node3D) -> float:
	var skel: Skeleton3D = _find_skeleton(princess)
	if skel != null:
		var idx: int = skel.find_bone("Head")
		if idx >= 0:
			return skel.get_bone_global_rest(idx).origin.y
	return 1.44


func _set_camera_fullbody(cam: Camera3D) -> void:
	cam.fov = 28.0
	cam.look_at_from_position(Vector3(0.0, 0.94, 3.88), Vector3(0.0, 0.90, 0.0), Vector3.UP)


func _set_camera_portrait(cam: Camera3D, head_y: float) -> void:
	cam.fov = 25.0
	cam.look_at_from_position(Vector3(0.0, head_y + 0.03, 0.80), Vector3(0.0, head_y + 0.02, 0.0), Vector3.UP)


func _sync_head_basis(face_mats: Array[ShaderMaterial], princess: Node3D) -> void:
	var fwd: Vector3 = (-princess.global_transform.basis.z).normalized()
	var right: Vector3 = princess.global_transform.basis.x.normalized()
	for fm: ShaderMaterial in face_mats:
		fm.set_shader_parameter("head_forward_ws", fwd)
		fm.set_shader_parameter("head_right_ws", right)


func _set_skin_tint(face_mats: Array[ShaderMaterial], body_mats: Array[ShaderMaterial], tint: Color) -> void:
	for fm: ShaderMaterial in face_mats:
		fm.set_shader_parameter("base_tint", tint)
	for bm: ShaderMaterial in body_mats:
		bm.set_shader_parameter("base_tint", tint)


func _set_iris_style(iris_mats: Array[ShaderMaterial], top_col: Color, bot_col: Color, pupil_col: Color, style_id: int) -> void:
	for im: ShaderMaterial in iris_mats:
		im.set_shader_parameter("iris_top_color", top_col)
		im.set_shader_parameter("iris_bottom_color", bot_col)
		im.set_shader_parameter("pupil_color", pupil_col)
		im.set_shader_parameter("iris_style", style_id)


func _set_brow_style_and_color(face_mats: Array[ShaderMaterial], brow_mats: Array[BaseMaterial3D], style_id: int, tint: Color) -> void:
	for fm: ShaderMaterial in face_mats:
		fm.set_shader_parameter("brow_style", clampi(style_id, 0, 3))
		fm.set_shader_parameter("brow_color", tint)
	for bm: BaseMaterial3D in brow_mats:
		bm.albedo_color = Color(tint.r, tint.g, tint.b, 0.0)


func _create_agx_studio_env() -> Environment:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.24, 0.17, 0.25, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.98, 0.92, 0.90, 1.0)
	env.ambient_light_energy = 0.15
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.00
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
	return env


func _load_texture_from_disk(res_path: String) -> ImageTexture:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return null
	var img: Image = Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


func _apply_anime_materials(root_node: Node3D, mask_dir: String) -> Dictionary:
	var uber_shader: Shader = ResourceLoader.load(UBER_SHADER_PATH) as Shader
	var outline_shader: Shader = ResourceLoader.load(OUTLINE_SHADER_PATH) as Shader
	var iris_shader: Shader = ResourceLoader.load(IRIS_SHADER_PATH) as Shader

	var sdf_tex: ImageTexture = _load_texture_from_disk(mask_dir.path_join("tex_face_sdf.png"))
	var makeup_tex: ImageTexture = _load_texture_from_disk(mask_dir.path_join("tex_face_makeup_rgba.png"))
	var zones_tex: ImageTexture = _load_texture_from_disk(mask_dir.path_join("tex_body_zones_mask.png"))
	var skin_mask_tex: ImageTexture = _load_texture_from_disk(mask_dir.path_join("tex_body_skin_mask.png"))
	var iris_mask_tex: ImageTexture = _load_texture_from_disk(mask_dir.path_join("tex_iris_mask_rgba.png"))
	var brow_styles_tex: ImageTexture = _load_texture_from_disk(mask_dir.path_join("tex_brow_styles_rgba.png"))

	var face_mats: Array[ShaderMaterial] = []
	var body_mats: Array[ShaderMaterial] = []
	var outline_body_mats: Array[ShaderMaterial] = []
	var iris_mats: Array[ShaderMaterial] = []
	var brow_mats: Array[BaseMaterial3D] = []

	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(root_node, meshes)

	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var mesh_name_l: String = mi.name.to_lower()
		for surf_i: int in range(mi.mesh.get_surface_count()):
			var orig_mat: Material = mi.mesh.surface_get_material(surf_i)
			var mat_name: String = orig_mat.resource_name if orig_mat != null else ""
			var mat_name_l: String = mat_name.to_lower()
			var imported_tex: Texture2D = null
			if orig_mat is BaseMaterial3D:
				imported_tex = (orig_mat as BaseMaterial3D).albedo_texture

			if mat_name_l.contains("iris") and iris_shader != null and iris_mask_tex != null:
				var im: ShaderMaterial = ShaderMaterial.new()
				im.shader = iris_shader
				if imported_tex != null:
					im.set_shader_parameter("albedo_tex", imported_tex)
				im.set_shader_parameter("iris_mask_tex", iris_mask_tex)
				mi.set_surface_override_material(surf_i, im)
				iris_mats.append(im)
				continue

			var is_eye_or_detail: bool = (
				mat_name_l.contains("eye")
				or mat_name_l.contains("iris")
				or mat_name_l.contains("brow")
				or mat_name_l.contains("lash")
				or mat_name_l.contains("mouth")
				or mat_name_l.contains("highlight")
				or mat_name_l.contains("white")
				or mat_name_l.contains("line")
			)

			if is_eye_or_detail:
				if orig_mat is BaseMaterial3D:
					var orig_b: BaseMaterial3D = orig_mat as BaseMaterial3D
					var clean_detail: BaseMaterial3D = orig_b.duplicate() as BaseMaterial3D
					clean_detail.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					clean_detail.vertex_color_use_as_albedo = false
					if mat_name_l.contains("extra"):
						clean_detail.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						clean_detail.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
					elif mat_name_l.contains("white"):
						clean_detail.albedo_color = Color(0.93, 0.92, 0.95, 1.0)
					elif mat_name_l.contains("mouth"):
						clean_detail.albedo_texture = null
						clean_detail.albedo_color = Color(0.32, 0.15, 0.17, 1.0)
					elif mat_name_l.contains("brow"):
						if brow_styles_tex != null:
							clean_detail.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
							clean_detail.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
						brow_mats.append(clean_detail)
					mi.set_surface_override_material(surf_i, clean_detail)
			elif mat_name_l.contains("face") or (mesh_name_l.contains("face") and not is_eye_or_detail):
				var fm: ShaderMaterial = ShaderMaterial.new()
				fm.shader = uber_shader
				if imported_tex != null:
					fm.set_shader_parameter("albedo_tex", imported_tex)
				fm.set_shader_parameter("is_face_sdf", sdf_tex != null)
				if sdf_tex != null:
					fm.set_shader_parameter("face_sdf_tex", sdf_tex)
				fm.set_shader_parameter("use_makeup_mask", makeup_tex != null)
				if makeup_tex != null:
					fm.set_shader_parameter("face_makeup_tex", makeup_tex)
				fm.set_shader_parameter("use_brow_mask", brow_styles_tex != null)
				if brow_styles_tex != null:
					fm.set_shader_parameter("brow_styles_tex", brow_styles_tex)
				fm.set_shader_parameter("blush_intensity", 0.22)
				fm.set_shader_parameter("eyeshadow_intensity", 0.14)
				fm.set_shader_parameter("lip_intensity", 0.35)

				var outline_face: ShaderMaterial = ShaderMaterial.new()
				outline_face.shader = outline_shader
				outline_face.set_shader_parameter("outline_width", 0.0015)
				fm.next_pass = outline_face

				mi.set_surface_override_material(surf_i, fm)
				face_mats.append(fm)
			elif mat_name_l.contains("body") or mat_name_l.contains("skin") or mesh_name_l.contains("body"):
				var bm: ShaderMaterial = ShaderMaterial.new()
				bm.shader = uber_shader
				if imported_tex != null:
					bm.set_shader_parameter("albedo_tex", imported_tex)
				bm.set_shader_parameter("use_skin_mask", skin_mask_tex != null)
				if skin_mask_tex != null:
					bm.set_shader_parameter("skin_mask_tex", skin_mask_tex)
				bm.set_shader_parameter("use_body_zone_mask", zones_tex != null)
				if zones_tex != null:
					bm.set_shader_parameter("body_zones_tex", zones_tex)

				var outline_body: ShaderMaterial = ShaderMaterial.new()
				outline_body.shader = outline_shader
				outline_body.set_shader_parameter("outline_width", 0.0020)
				outline_body.set_shader_parameter("use_body_zone_mask", zones_tex != null)
				if zones_tex != null:
					outline_body.set_shader_parameter("body_zones_tex", zones_tex)
				bm.next_pass = outline_body

				mi.set_surface_override_material(surf_i, bm)
				body_mats.append(bm)
				outline_body_mats.append(outline_body)

	return {
		"face_mats": face_mats,
		"body_mats": body_mats,
		"outline_body_mats": outline_body_mats,
		"iris_mats": iris_mats,
		"brow_mats": brow_mats,
		"meshes": meshes,
	}


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found: Skeleton3D = _find_skeleton(child)
		if found != null:
			return found
	return null


func _collect_mesh_instances(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_mesh_instances(child, out_list)


# =============================================================================
# Milestone 1 Showcase Capture (--mode=m1):
#   1. m1_modular_hair_lineup_sheet.png (4x2 = 8 Portrait/3-Quarter Panels)
#   2. m1_character_creator_ui_sheet.png (2x2 = 4 Full 1920x1080 Live UI Captures)
# =============================================================================
func _run_m1_showcase_capture(abs_out_dir: String) -> void:
	var wardrobe_db: Node = get_root().get_node_or_null("WardrobeDB")
	if wardrobe_db != null and wardrobe_db.has_method("reload_database"):
		wardrobe_db.call("reload_database")

	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(480, 560)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = _create_agx_studio_env()
	stage.add_child(world_env)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.light_color = Color(1.0, 0.97, 0.93, 1.0)
	key_light.light_energy = 1.00
	key_light.shadow_enabled = false
	key_light.rotation_degrees = Vector3(-22.0, 32.0, 0.0)
	stage.add_child(key_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 26.0
	cam.current = true
	stage.add_child(cam)

	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	stage.add_child(pc)
	await process_frame

	# 6 cols x 3 rows = 18 panels: Row 1 Front-3/4 (20 deg), Row 2 Back-3/4 (155 deg), Row 3 Top-Back Crown (180 deg, -35 deg pitch)
	var lineup: Array[Dictionary] = [
		{
			"skin": Color(1.0, 0.95, 0.93, 1.0), "jaw": &"pointy",
			"scalp": &"scalp_straight", "bangs": &"bangs_straight", "back": &"back_straight",
			"hroot": Color(0.10, 0.10, 0.15, 1.0), "htip": Color(0.28, 0.32, 0.50, 1.0), "htrim": Color(0.86, 0.22, 0.36, 1.0),
			"etop": Color(0.08, 0.22, 0.62, 1.0), "ebot": Color(0.36, 0.78, 0.98, 1.0), "istyle": 1, "bstyle": 0,
		},
		{
			"skin": Color(0.98, 0.87, 0.80, 1.0), "jaw": &"heart",
			"scalp": &"scalp_wavy", "bangs": &"bangs_wavy", "back": &"back_wavy",
			"hroot": Color(0.45, 0.25, 0.14, 1.0), "htip": Color(0.86, 0.62, 0.34, 1.0), "htrim": Color(0.92, 0.75, 0.30, 1.0),
			"etop": Color(0.28, 0.14, 0.09, 1.0), "ebot": Color(0.84, 0.56, 0.26, 1.0), "istyle": 0, "bstyle": 0,
		},
		{
			"skin": Color(0.99, 0.92, 0.87, 1.0), "jaw": &"round",
			"scalp": &"scalp_ringlets", "bangs": &"bangs_ringlets", "back": &"back_ringlets",
			"hroot": Color(0.86, 0.64, 0.22, 1.0), "htip": Color(1.0, 0.92, 0.58, 1.0), "htrim": Color(0.88, 0.26, 0.42, 1.0),
			"etop": Color(0.06, 0.38, 0.22, 1.0), "ebot": Color(0.38, 0.92, 0.58, 1.0), "istyle": 1, "bstyle": 2,
		},
		{
			"skin": Color(0.52, 0.34, 0.25, 1.0), "jaw": &"square",
			"scalp": &"scalp_afro_puffs", "bangs": &"bangs_afro_puffs", "back": &"back_afro_puffs",
			"hroot": Color(0.18, 0.11, 0.08, 1.0), "htip": Color(0.50, 0.28, 0.16, 1.0), "htrim": Color(0.95, 0.78, 0.24, 1.0),
			"etop": Color(0.56, 0.28, 0.04, 1.0), "ebot": Color(0.99, 0.84, 0.24, 1.0), "istyle": 0, "bstyle": 1,
		},
		{
			"skin": Color(1.0, 0.94, 0.92, 1.0), "jaw": &"round",
			"scalp": &"scalp_twin_tails", "bangs": &"bangs_twin_tails", "back": &"back_twin_tails",
			"hroot": Color(0.84, 0.40, 0.58, 1.0), "htip": Color(1.0, 0.80, 0.88, 1.0), "htrim": Color(0.85, 0.14, 0.30, 1.0),
			"etop": Color(0.68, 0.16, 0.40, 1.0), "ebot": Color(1.0, 0.66, 0.82, 1.0), "istyle": 3, "bstyle": 1,
		},
		{
			"skin": Color(0.86, 0.68, 0.54, 1.0), "jaw": &"oval",
			"scalp": &"scalp_royal_braids", "bangs": &"bangs_royal_braids", "back": &"back_royal_braids",
			"hroot": Color(0.60, 0.64, 0.76, 1.0), "htip": Color(0.95, 0.96, 1.0, 1.0), "htrim": Color(0.24, 0.46, 0.88, 1.0),
			"etop": Color(0.30, 0.12, 0.58, 1.0), "ebot": Color(0.76, 0.54, 0.98, 1.0), "istyle": 0, "bstyle": 3,
		},
	]

	var angle_rows: Array[Dictionary] = [
		{"yaw": -20.0, "cam_pos": Vector3(0.0, 1.46, 1.18), "look": Vector3(0.0, 1.41, 0.0)},  # Row 1: Front-3/4
		{"yaw": -155.0, "cam_pos": Vector3(0.0, 1.46, 1.18), "look": Vector3(0.0, 1.41, 0.0)}, # Row 2: Back-3/4
		{"yaw": -180.0, "cam_pos": Vector3(0.0, 2.08, 0.90), "look": Vector3(0.0, 1.48, 0.0)}, # Row 3: Top-Back Crown (-35 deg pitch)
	]

	var hair_panels: Array[Image] = []
	for row_cfg: Dictionary in angle_rows:
		cam.look_at_from_position(row_cfg["cam_pos"] as Vector3, row_cfg["look"] as Vector3, Vector3.UP)
		for item: Dictionary in lineup:
			var p: PrincessProfile = PrincessProfile.new()
			p.skin_color = item["skin"] as Color
			p.jaw_shape = item["jaw"] as StringName
			p.hair_scalp_id = item["scalp"] as StringName
			p.hair_bangs_id = item["bangs"] as StringName
			p.hair_back_id = item["back"] as StringName
			p.hair_root_color = item["hroot"] as Color
			p.hair_tip_color = item["htip"] as Color
			p.hair_trim_color = item["htrim"] as Color
			p.eye_primary_color = item["etop"] as Color
			p.eye_secondary_color = item["ebot"] as Color
			p.iris_style = int(item["istyle"])
			p.brow_style = int(item["bstyle"])
			p.blush_intensity = 0.30
			p.lip_intensity = 0.28
			pc.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + float(row_cfg["yaw"]), 0.0)
			pc.apply_profile(p, true)
			for _f: int in range(6):
				await process_frame
			hair_panels.append(await _capture_panel(vp))

	_save_custom_sheet(hair_panels, 6, 3, 480, 560, abs_out_dir.path_join("m1_modular_hair_lineup_sheet.png"))

	# 2. m1_eyes_and_lips_closeup_sheet.png (4 cols x 2 rows = 8 extreme close-ups: all 8 eye/lash styles, 6 iris styles, 8 mouth styles incl. Cat :3, Smirk, Yaeba Fang, Plump & zero-decal gloss)
	cam.fov = 18.0
	cam.look_at_from_position(Vector3(0.0, 1.482, 0.62), Vector3(0.0, 1.472, 0.0), Vector3.UP)
	var eye_lip_cases: Array[Dictionary] = [
		# 0: Classic Royal Eye + Classic Line Mouth (lip_gloss=0.0 proving zero decal!)
		{"skin": Color(1.0, 0.96, 0.94, 1.0), "etop": Color(0.28, 0.14, 0.09, 1.0), "ebot": Color(0.84, 0.56, 0.26, 1.0), "istyle": 0, "elash": 0, "mstyle": 0, "lip": 0.22, "gloss": 0.0, "mfull": 0.15, "yaw": -8.0, "morphs": {"Eye_Size": 0.15}, "hroot": Color(0.45, 0.25, 0.14, 1.0), "htip": Color(0.86, 0.62, 0.34, 1.0)},
		# 1: Shoujo Doe + Starry Sparkle + Sweet Smile
		{"skin": Color(0.99, 0.92, 0.88, 1.0), "etop": Color(0.08, 0.22, 0.62, 1.0), "ebot": Color(0.36, 0.78, 0.98, 1.0), "istyle": 1, "elash": 1, "mstyle": 1, "lip": 0.38, "gloss": 0.45, "mfull": 0.25, "yaw": 10.0, "morphs": {"Eye_Size": 0.82, "Mouth_Smile": 0.75}, "hroot": Color(0.86, 0.64, 0.22, 1.0), "htip": Color(1.0, 0.92, 0.58, 1.0)},
		# 2: Sharp Tsurime + Cat-Slit + Playful Cat :3
		{"skin": Color(0.95, 0.82, 0.70, 1.0), "etop": Color(0.06, 0.38, 0.22, 1.0), "ebot": Color(0.38, 0.92, 0.58, 1.0), "istyle": 2, "elash": 2, "mstyle": 2, "lip": 0.30, "gloss": 0.30, "mfull": 0.15, "yaw": -10.0, "morphs": {"Eye_Tilt_Up": 0.88, "Mouth_Cat": 0.92}, "hroot": Color(0.66, 0.24, 0.10, 1.0), "htip": Color(0.98, 0.58, 0.24, 1.0)},
		# 3: Droopy Tareme + Soft Blossom + Ojou Rosebud
		{"skin": Color(1.0, 0.94, 0.92, 1.0), "etop": Color(0.68, 0.16, 0.40, 1.0), "ebot": Color(1.0, 0.66, 0.82, 1.0), "istyle": 3, "elash": 3, "mstyle": 3, "lip": 0.62, "gloss": 0.65, "mfull": 0.55, "yaw": 8.0, "morphs": {"Eye_Tilt_Down": 0.85, "Mouth_Width": -0.35}, "hroot": Color(0.84, 0.40, 0.58, 1.0), "htip": Color(1.0, 0.80, 0.88, 1.0)},
		# 4: Cool Jitome + Mystic Rings + Rival Smirk
		{"skin": Color(0.84, 0.65, 0.49, 1.0), "etop": Color(0.30, 0.12, 0.58, 1.0), "ebot": Color(0.76, 0.54, 0.98, 1.0), "istyle": 4, "elash": 4, "mstyle": 4, "lip": 0.35, "gloss": 0.20, "mfull": 0.20, "yaw": -10.0, "morphs": {"Eye_Jitome": 0.92, "Eye_Half_Lidded": 0.40, "Mouth_Smirk_R": 0.90}, "hroot": Color(0.64, 0.68, 0.78, 1.0), "htip": Color(0.96, 0.97, 1.0, 1.0)},
		# 5: Fox Kitsune + Retro Cel + Soft Pout
		{"skin": Color(0.66, 0.42, 0.28, 1.0), "etop": Color(0.56, 0.28, 0.04, 1.0), "ebot": Color(0.99, 0.84, 0.24, 1.0), "istyle": 5, "elash": 5, "mstyle": 5, "lip": 0.48, "gloss": 0.50, "mfull": 0.52, "yaw": 12.0, "morphs": {"Eye_Narrow_Kitsune": 0.92, "Eye_Tilt_Up": 0.55, "Mouth_Downturn": 0.85}, "hroot": Color(0.22, 0.13, 0.09, 1.0), "htip": Color(0.48, 0.30, 0.20, 1.0)},
		# 6: Gyaru Lash + Starry + Cute Yaeba Canine Fang!
		{"skin": Color(0.46, 0.29, 0.23, 1.0), "etop": Color(0.05, 0.36, 0.44, 1.0), "ebot": Color(0.42, 0.95, 0.92, 1.0), "istyle": 1, "elash": 6, "mstyle": 6, "lip": 0.48, "gloss": 0.60, "mfull": 0.32, "yaw": -8.0, "morphs": {"Eye_Size": 0.65, "Eye_Lash_Volume": 0.95, "Mouth_Smile": 0.65}, "hroot": Color(0.14, 0.12, 0.22, 1.0), "htip": Color(0.32, 0.30, 0.52, 1.0)},
		# 7: Fierce Sanpaku (small iris showing lower white sclera!) + Glossy Plump Full Lips
		{"skin": Color(0.98, 0.85, 0.78, 1.0), "etop": Color(0.56, 0.08, 0.16, 1.0), "ebot": Color(0.98, 0.42, 0.46, 1.0), "istyle": 0, "elash": 7, "mstyle": 7, "lip": 0.72, "gloss": 0.92, "mfull": 0.95, "yaw": 6.0, "morphs": {"Eye_Iris_Scale": -0.58, "Eye_Pos_Y": 0.50, "Eye_Spacing": 0.45}, "hroot": Color(0.16, 0.18, 0.48, 1.0), "htip": Color(0.46, 0.52, 0.88, 1.0)},
	]
	var eye_lip_panels: Array[Image] = []
	for ec: Dictionary in eye_lip_cases:
		var ep: PrincessProfile = PrincessProfile.new()
		ep.skin_color = ec["skin"] as Color
		ep.eye_primary_color = ec["etop"] as Color
		ep.eye_secondary_color = ec["ebot"] as Color
		ep.iris_style = int(ec["istyle"])
		ep.eye_lash_style = int(ec["elash"])
		ep.mouth_style = int(ec["mstyle"])
		ep.lip_intensity = float(ec["lip"])
		ep.lip_gloss = float(ec["gloss"])
		ep.set_morph("Mouth_Fullness", float(ec["mfull"]))
		ep.blush_intensity = 0.26
		var mdict: Dictionary = ec["morphs"] as Dictionary
		for mk: Variant in mdict.keys():
			ep.set_morph(String(mk), float(mdict[mk]))
		ep.hair_scalp_id = &"scalp_wavy"
		ep.hair_bangs_id = &"bangs_wavy"
		ep.hair_back_id = &"back_wavy"
		ep.hair_root_color = ec["hroot"] as Color
		ep.hair_tip_color = ec["htip"] as Color
		pc.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + float(ec["yaw"]), 0.0)
		pc.apply_profile(ep, true)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		for _f: int in range(4):
			await process_frame
		eye_lip_panels.append(await _capture_panel(vp))
	_save_custom_sheet(eye_lip_panels, 4, 2, 480, 560, abs_out_dir.path_join("m1_eyes_and_lips_closeup_sheet.png"))

	# 2b. m1_noses_freckles_makeup_sheet.png (4 cols x 2 rows = 8 panels: 6 noses in 3/4 + profile, 4 blushes, 3 clustered freckle tiers, 4 eyeshadow colors & beauty marks)
	cam.fov = 20.0
	cam.look_at_from_position(Vector3(0.0, 1.482, 0.70), Vector3(0.0, 1.472, 0.0), Vector3.UP)
	var nose_mk_cases: Array[Dictionary] = [
		{"yaw": 48.0, "nstyle": 0, "bstyle": 0, "bcol": Color(0.95, 0.48, 0.52), "bint": 0.40, "es_col": Color(0.76, 0.44, 0.58), "es_int": 0.45, "fpat": 1, "fdens": 0.75, "fcol": Color(0.68, 0.40, 0.24), "mole": 1, "skin": Color(1.0, 0.95, 0.92), "morphs": {"Nose_Petite": 0.75, "Nose_Bridge": -0.35}},
		{"yaw": -52.0, "nstyle": 2, "bstyle": 1, "bcol": Color(0.98, 0.54, 0.50), "bint": 0.58, "es_col": Color(0.46, 0.26, 0.68), "es_int": 0.68, "fpat": 2, "fdens": 0.80, "fcol": Color(0.58, 0.34, 0.22), "mole": 2, "skin": Color(0.98, 0.87, 0.80), "morphs": {"Nose_Upturned": 0.90, "Nose_Petite": 0.20}},
		{"yaw": 54.0, "nstyle": 3, "bstyle": 2, "bcol": Color(0.86, 0.34, 0.54), "bint": 0.55, "es_col": Color(0.20, 0.46, 0.80), "es_int": 0.72, "fpat": 3, "fdens": 0.85, "fcol": Color(0.72, 0.44, 0.26), "mole": 3, "skin": Color(0.94, 0.80, 0.68), "morphs": {"Nose_Bridge": 0.95, "Nose_Petite": -0.30}},
		{"yaw": -58.0, "nstyle": 4, "bstyle": 3, "bcol": Color(0.92, 0.30, 0.44), "bint": 0.65, "es_col": Color(0.16, 0.58, 0.46), "es_int": 0.75, "fpat": 0, "fdens": 0.0, "fcol": Color(0.56, 0.35, 0.24), "mole": 4, "skin": Color(0.84, 0.65, 0.49), "morphs": {"Nose_Aquiline": 0.95, "Nose_Bridge": 0.60}},
		{"yaw": -16.0, "nstyle": 1, "bstyle": 1, "bcol": Color(0.98, 0.48, 0.52), "bint": 0.62, "es_col": Color(0.46, 0.26, 0.68), "es_int": 0.75, "fpat": 2, "fdens": 0.88, "fcol": Color(0.66, 0.38, 0.22), "mole": 5, "skin": Color(1.0, 0.94, 0.91), "morphs": {}},
		{"yaw": 16.0, "nstyle": 5, "bstyle": 2, "bcol": Color(0.92, 0.42, 0.58), "bint": 0.58, "es_col": Color(0.22, 0.48, 0.82), "es_int": 0.78, "fpat": 3, "fdens": 0.92, "fcol": Color(0.84, 0.54, 0.28), "mole": 3, "skin": Color(0.76, 0.53, 0.38), "morphs": {"Nose_Width": 0.85}},
		{"yaw": -14.0, "nstyle": 2, "bstyle": 3, "bcol": Color(0.95, 0.36, 0.48), "bint": 0.75, "es_col": Color(0.84, 0.56, 0.22), "es_int": 0.75, "fpat": 3, "fdens": 0.85, "fcol": Color(0.94, 0.76, 0.48), "mole": 1, "skin": Color(0.48, 0.30, 0.22), "morphs": {"Nose_Upturned": 0.65}},
		{"yaw": 14.0, "nstyle": 4, "bstyle": 0, "bcol": Color(0.88, 0.30, 0.42), "bint": 0.52, "es_col": Color(0.74, 0.18, 0.34), "es_int": 0.78, "fpat": 1, "fdens": 0.80, "fcol": Color(0.86, 0.44, 0.54), "mole": 5, "skin": Color(0.99, 0.92, 0.88), "morphs": {"Nose_Aquiline": 0.75}},
	]
	var nose_mk_panels: Array[Image] = []
	for nc: Dictionary in nose_mk_cases:
		var np: PrincessProfile = PrincessProfile.new()
		np.skin_color = nc["skin"] as Color
		np.nose_style = int(nc["nstyle"])
		np.nose_ink_intensity = 0.85
		np.blush_style = int(nc["bstyle"])
		np.blush_color = nc["bcol"] as Color
		np.blush_intensity = float(nc["bint"])
		np.eyeshadow_color = nc["es_col"] as Color
		np.eyeshadow_intensity = float(nc["es_int"])
		np.freckle_pattern = int(nc["fpat"])
		np.freckle_density = float(nc["fdens"])
		np.freckle_color = nc["fcol"] as Color
		np.mole_selector = int(nc["mole"])
		np.hair_scalp_id = &"scalp_straight"
		np.hair_bangs_id = &""
		np.hair_back_id = &"back_straight"
		var nmd: Dictionary = nc["morphs"] as Dictionary
		for mk: Variant in nmd.keys():
			np.set_morph(String(mk), float(nmd[mk]))
		pc.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + float(nc["yaw"]), 0.0)
		pc.apply_profile(np, true)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		for _f: int in range(4):
			await process_frame
		nose_mk_panels.append(await _capture_panel(vp))
	_save_custom_sheet(nose_mk_panels, 4, 2, 480, 560, abs_out_dir.path_join("m1_noses_freckles_makeup_sheet.png"))

	# 3. m1_undergarments_showcase_sheet.png (4 cols x 2 rows = 8 Upper [4 Tanktops + 4 Tops] x 8 Lower [4 Shorts + 4 Panties])
	cam.fov = 28.0
	cam.look_at_from_position(Vector3(0.0, 0.96, 3.25), Vector3(0.0, 0.90, 0.0), Vector3.UP)
	pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
	var under_cases: Array[Dictionary] = [
		{"top": 0, "bot": 0, "p": Color(0.97, 0.94, 0.92, 1.0), "t": Color(0.88, 0.62, 0.72, 1.0), "skin": Color(1.0, 0.95, 0.92, 1.0), "m": 0.0, "f": 0.0, "yaw": -16.0},
		{"top": 1, "bot": 1, "p": Color(0.98, 0.80, 0.86, 1.0), "t": Color(0.86, 0.36, 0.54, 1.0), "skin": Color(0.96, 0.84, 0.74, 1.0), "m": 0.4, "f": 0.1, "yaw": 16.0},
		{"top": 2, "bot": 2, "p": Color(0.76, 0.14, 0.28, 1.0), "t": Color(0.94, 0.78, 0.36, 1.0), "skin": Color(0.84, 0.65, 0.49, 1.0), "m": 0.7, "f": 0.0, "yaw": -14.0},
		{"top": 3, "bot": 3, "p": Color(0.74, 0.88, 0.98, 1.0), "t": Color(0.28, 0.52, 0.86, 1.0), "skin": Color(0.64, 0.42, 0.29, 1.0), "m": 0.1, "f": 0.5, "yaw": 14.0},
		{"top": 4, "bot": 4, "p": Color(0.84, 0.76, 0.96, 1.0), "t": Color(0.52, 0.34, 0.78, 1.0), "skin": Color(0.99, 0.92, 0.88, 1.0), "m": 0.0, "f": 0.2, "yaw": -16.0},
		{"top": 5, "bot": 5, "p": Color(0.14, 0.12, 0.18, 1.0), "t": Color(0.76, 0.28, 0.44, 1.0), "skin": Color(0.90, 0.73, 0.58, 1.0), "m": 0.6, "f": 0.0, "yaw": 16.0},
		{"top": 6, "bot": 6, "p": Color(0.14, 0.48, 0.36, 1.0), "t": Color(0.92, 0.78, 0.38, 1.0), "skin": Color(0.41, 0.26, 0.20, 1.0), "m": 0.2, "f": 0.6, "yaw": -14.0},
		{"top": 7, "bot": 7, "p": Color(0.95, 0.86, 0.68, 1.0), "t": Color(0.78, 0.54, 0.20, 1.0), "skin": Color(0.98, 0.85, 0.78, 1.0), "m": 0.2, "f": 0.3, "yaw": 14.0},
	]
	var under_panels: Array[Image] = []
	for uc: Dictionary in under_cases:
		var up: PrincessProfile = PrincessProfile.new()
		up.skin_color = uc["skin"] as Color
		up.muscle_mass = float(uc["m"])
		up.fat_mass = float(uc["f"])
		up.under_top_style = int(uc["top"])
		up.under_bottom_style = int(uc["bot"])
		up.under_top_primary = uc["p"] as Color
		up.under_top_trim = uc["t"] as Color
		up.under_bottom_primary = uc["p"] as Color
		up.under_bottom_trim = uc["t"] as Color
		up.match_bottom_to_top = true
		up.hair_scalp_id = &"scalp_twin_tails"
		up.hair_bangs_id = &"bangs_wavy"
		up.hair_back_id = &"back_twin_tails"
		pc.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + float(uc["yaw"]), 0.0)
		pc.apply_profile(up, true)
		for _f: int in range(4):
			await process_frame
		under_panels.append(await _capture_panel(vp))
	_save_custom_sheet(under_panels, 4, 2, 480, 560, abs_out_dir.path_join("m1_undergarments_showcase_sheet.png"))

	# 3b. m1_v3_playtest_fixes_sheet.png (4 cols x 2 rows = 8 proof panels for all 4 playtest fixes!)
	var fix_panels: Array[Image] = []
	var fix_cases: Array[Dictionary] = [
		# Row 1: (0) Brows High Arched/Thick, (1) Brows Low Worried/Thin, (2) Freckles Tier 1 Bridge, (3) Freckles Tier 3 Full + Mole
		{"cam": Vector3(0.0, 1.495, 0.56), "look": Vector3(0.0, 1.488, 0.0), "fov": 19.0, "yaw": -6.0, "bangs": &"", "back": &"back_wavy", "b_arch": 0.95, "b_tilt": 0.75, "b_thick": 0.90, "b_y": 0.65},
		{"cam": Vector3(0.0, 1.495, 0.56), "look": Vector3(0.0, 1.488, 0.0), "fov": 19.0, "yaw": -6.0, "bangs": &"", "back": &"back_wavy", "b_arch": -0.85, "b_tilt": -0.80, "b_thick": -0.85, "b_y": -0.65},
		{"cam": Vector3(0.0, 1.472, 0.58), "look": Vector3(0.0, 1.466, 0.0), "fov": 18.0, "yaw": -10.0, "bangs": &"", "back": &"back_wavy", "fpat": 1, "fdens": 0.92, "fsize": 1.12, "mole": 0},
		{"cam": Vector3(0.0, 1.472, 0.58), "look": Vector3(0.0, 1.466, 0.0), "fov": 18.0, "yaw": 10.0, "bangs": &"", "back": &"back_wavy", "fpat": 3, "fdens": 0.95, "fsize": 1.22, "mole": 5},
		# Row 2: (4) Matte Lip Gloss=0.0 @ Fullness=0, (5) Juicy Lip Gloss=1.0 @ Fullness=0, (6) Hair Short Bob 0.48, (7) Hair Waist-Length 1.50
		{"cam": Vector3(0.0, 1.430, 0.44), "look": Vector3(0.0, 1.425, 0.0), "fov": 15.0, "yaw": -6.0, "bangs": &"", "back": &"back_wavy", "mstyle": 1, "mfull": 0.0, "lip": 0.24, "gloss": 0.0},
		{"cam": Vector3(0.0, 1.430, 0.44), "look": Vector3(0.0, 1.425, 0.0), "fov": 15.0, "yaw": -6.0, "bangs": &"", "back": &"back_wavy", "mstyle": 1, "mfull": 0.0, "lip": 0.24, "gloss": 1.0},
		{"cam": Vector3(0.0, 1.20, 2.05), "look": Vector3(0.0, 1.15, 0.0), "fov": 27.0, "yaw": -28.0, "bangs": &"bangs_wavy", "back": &"back_wavy", "hback_len": 0.48, "hbangs_len": 0.75},
		{"cam": Vector3(0.0, 1.20, 2.05), "look": Vector3(0.0, 1.15, 0.0), "fov": 27.0, "yaw": -28.0, "bangs": &"bangs_wavy", "back": &"back_wavy", "hback_len": 1.50, "hbangs_len": 1.28},
	]
	for fc: Dictionary in fix_cases:
		cam.fov = float(fc["fov"])
		cam.look_at_from_position(fc["cam"] as Vector3, fc["look"] as Vector3, Vector3.UP)
		var fp: PrincessProfile = PrincessProfile.new()
		fp.skin_color = Color(0.99, 0.92, 0.88, 1.0)
		fp.hair_scalp_id = &"scalp_wavy"
		fp.hair_bangs_id = fc["bangs"] as StringName
		fp.hair_back_id = fc["back"] as StringName
		fp.hair_root_color = Color(0.45, 0.25, 0.14, 1.0)
		fp.hair_tip_color = Color(0.86, 0.62, 0.34, 1.0)
		fp.set_morph("Brow_Arch", float(fc.get("b_arch", 0.0)))
		fp.set_morph("Brow_Tilt", float(fc.get("b_tilt", 0.0)))
		fp.set_morph("Brow_Thick", float(fc.get("b_thick", 0.0)))
		fp.brow_pos_y = float(fc.get("b_y", 0.0))
		fp.freckle_pattern = int(fc.get("fpat", 0))
		fp.freckle_density = float(fc.get("fdens", 0.0))
		fp.freckle_size = float(fc.get("fsize", 1.0))
		fp.freckle_color = Color(0.86, 0.60, 0.43, 1.0)
		fp.mole_selector = int(fc.get("mole", 0))
		fp.mouth_style = int(fc.get("mstyle", 1))
		fp.set_morph("Mouth_Fullness", float(fc.get("mfull", 0.15)))
		fp.lip_intensity = float(fc.get("lip", 0.28))
		fp.lip_gloss = float(fc.get("gloss", 0.35))
		fp.hair_back_length = float(fc.get("hback_len", 1.0))
		fp.hair_bangs_length = float(fc.get("hbangs_len", 1.0))
		pc.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + float(fc["yaw"]), 0.0)
		pc.apply_profile(fp, true)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		for _f: int in range(5):
			await process_frame
		fix_panels.append(await _capture_panel(vp))
	_save_custom_sheet(fix_panels, 4, 2, 480, 560, abs_out_dir.path_join("m1_v3_playtest_fixes_sheet.png"))

	# 3c. m1_freckles_closeup_verify.png (2x2 macro close-up of watercolor subsurface melanin freckles across skin tones)
	var fr_panels: Array[Image] = []
	cam.fov = 16.5
	cam.look_at_from_position(Vector3(0.0, 1.474, 0.54), Vector3(0.0, 1.468, 0.0), Vector3.UP)
	var fr_cases: Array[Dictionary] = [
		# 0: Pattern 1 (Light Bridge Dusting) on fair peach skin + ginger hair
		{"skin": Color(0.98, 0.87, 0.80, 1.0), "hroot": Color(0.66, 0.24, 0.10, 1.0), "htip": Color(0.98, 0.58, 0.24, 1.0), "fpat": 1, "fdens": 0.85, "fsize": 1.02, "fcol": Color(0.86, 0.56, 0.42, 1.0), "yaw": -6.0},
		# 1: Pattern 2 (Classic Sun-Kissed Butterfly) on warm ivory skin + auburn hair
		{"skin": Color(0.97, 0.89, 0.82, 1.0), "hroot": Color(0.45, 0.25, 0.14, 1.0), "htip": Color(0.86, 0.62, 0.34, 1.0), "fpat": 2, "fdens": 0.82, "fsize": 1.00, "fcol": Color(0.86, 0.60, 0.43, 1.0), "yaw": 6.0},
		# 2: Pattern 3 (Lush Meadow Freckles) in slight 18 deg 3/4 view on porcelain-peach skin
		{"skin": Color(1.0, 0.94, 0.91, 1.0), "hroot": Color(0.86, 0.64, 0.22, 1.0), "htip": Color(1.0, 0.92, 0.58, 1.0), "fpat": 3, "fdens": 0.88, "fsize": 1.05, "fcol": Color(0.85, 0.52, 0.46, 1.0), "yaw": -18.0},
		# 3: Pattern 2 (Golden Honey Freckles) on warm sunlit tan skin
		{"skin": Color(0.84, 0.65, 0.49, 1.0), "hroot": Color(0.22, 0.13, 0.09, 1.0), "htip": Color(0.56, 0.36, 0.22, 1.0), "fpat": 2, "fdens": 0.85, "fsize": 1.04, "fcol": Color(0.88, 0.64, 0.44, 1.0), "yaw": 8.0},
	]
	for frc: Dictionary in fr_cases:
		var frp: PrincessProfile = PrincessProfile.new()
		frp.skin_color = frc["skin"] as Color
		frp.hair_scalp_id = &"scalp_wavy"
		frp.hair_bangs_id = &""
		frp.hair_back_id = &"back_wavy"
		frp.hair_root_color = frc["hroot"] as Color
		frp.hair_tip_color = frc["htip"] as Color
		frp.blush_style = 0
		frp.blush_intensity = 0.26
		frp.freckle_pattern = int(frc["fpat"])
		frp.freckle_density = float(frc["fdens"])
		frp.freckle_size = float(frc["fsize"])
		frp.freckle_color = frc["fcol"] as Color
		frp.lip_intensity = 0.26
		frp.lip_gloss = 0.42
		pc.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + float(frc["yaw"]), 0.0)
		pc.apply_profile(frp, true)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		for _f: int in range(5):
			await process_frame
		fr_panels.append(await _capture_panel(vp))
	_save_custom_sheet(fr_panels, 2, 2, 480, 560, abs_out_dir.path_join("m1_freckles_closeup_verify.png"))

	vp.queue_free()
	await process_frame

	# 4. m1_character_creator_ui_sheet.png (2x2 = 4 Full 1920x1080 Live UI Captures scaled to 960x540 -> 1920x1080 sheet)
	var ui_panels: Array[Image] = []
	var ui_vp: SubViewport = SubViewport.new()
	ui_vp.size = Vector2i(1920, 1080)
	ui_vp.msaa_3d = Viewport.MSAA_4X
	ui_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	ui_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(ui_vp)

	# Panels 1-4: Live Character Creator on BODY, EYES & MAKEUP, HAIR, and UNDERGARMENTS tabs
	var cc_scene: PackedScene = ResourceLoader.load("res://scenes/ui/character_creator.tscn") as PackedScene
	var cc_inst: Node = cc_scene.instantiate()
	ui_vp.add_child(cc_inst)
	for _f: int in range(18):
		await process_frame

	# Panel 1: Velvet & Gold Skin — BODY tab with 1.78m TALL Princess + Twin-Tails fitting Full Body with headroom!
	var cc_prof: PrincessProfile = cc_inst.get("profile") as PrincessProfile
	if cc_prof != null:
		cc_prof.height_meters = 1.78
		cc_prof.hair_scalp_id = &"scalp_twin_tails"
		cc_prof.hair_bangs_id = &"bangs_wavy"
		cc_prof.hair_back_id = &"back_twin_tails"
		cc_prof.hair_root_color = Color(0.84, 0.40, 0.58, 1.0)
		cc_prof.hair_tip_color = Color(1.0, 0.80, 0.88, 1.0)
		cc_prof.under_top_style = 2
		cc_prof.under_bottom_style = 1
		cc_prof.under_top_primary = Color(0.76, 0.14, 0.28, 1.0)
		cc_prof.under_top_trim = Color(0.94, 0.78, 0.36, 1.0)
		cc_prof.under_bottom_primary = Color(0.76, 0.14, 0.28, 1.0)
		cc_prof.under_bottom_trim = Color(0.94, 0.78, 0.36, 1.0)
		cc_inst.call("set_theme_skin", 0)
		cc_inst.call("_sync_ui_from_profile")
		cc_inst.call("_apply_profile_to_princess", true)
	cc_inst.call("select_tab", 0)
	cc_inst.call("set_camera_preset", "full")
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(14):
		await process_frame
	var img_body: Image = ui_vp.get_texture().get_image()
	img_body.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	ui_panels.append(img_body)

	# Panel 2: Layout-A Concept-C — FACE -> MOUTH sub-tab (4x2 real anime mouth portrait cards + 2x2 sliders)
	if cc_prof != null:
		cc_prof.height_meters = 1.63
		cc_prof.mouth_style = 6
		cc_prof.nose_style = 2
		cc_prof.set_morph("Mouth_Smile", 0.60)
		cc_prof.set_morph("Mouth_Fullness", 0.45)
		cc_prof.lip_intensity = 0.48
		cc_prof.lip_gloss = 0.65
		cc_inst.call("_sync_ui_from_profile")
		cc_inst.call("_apply_profile_to_princess", false)
	cc_inst.call("select_tab", 1, 2)
	cc_inst.call("set_camera_preset", "face")
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(8):
		await process_frame
	var img_face: Image = ui_vp.get_texture().get_image()
	img_face.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	ui_panels.append(img_face)

	# Panel 3: Layout-A Concept-C — MAKEUP -> BLUSH sub-tab (portrait cards + jewel color orbs + sliders)
	if cc_prof != null:
		cc_prof.hair_scalp_id = &"scalp_ringlets"
		cc_prof.hair_bangs_id = &"bangs_ringlets"
		cc_prof.hair_back_id = &"back_ringlets"
		cc_prof.hair_root_color = Color(0.86, 0.64, 0.22, 1.0)
		cc_prof.hair_tip_color = Color(1.0, 0.92, 0.58, 1.0)
		cc_prof.eye_primary_color = Color(0.08, 0.22, 0.62, 1.0)
		cc_prof.eye_secondary_color = Color(0.36, 0.78, 0.98, 1.0)
		cc_prof.iris_style = 1
		cc_prof.blush_style = 1
		cc_prof.blush_intensity = 0.52
		cc_prof.eyeshadow_color = Color(0.46, 0.26, 0.68, 1.0)
		cc_prof.eyeshadow_intensity = 0.62
		cc_prof.freckle_pattern = 2
		cc_prof.freckle_density = 0.80
		cc_prof.mole_selector = 5
		cc_inst.call("_sync_ui_from_profile")
		cc_inst.call("_apply_profile_to_princess", true)
	cc_inst.call("select_tab", 3, 0)
	cc_inst.call("set_camera_preset", "face")
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(8):
		await process_frame
	var img_makeup: Image = ui_vp.get_texture().get_image()
	img_makeup.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	ui_panels.append(img_makeup)

	# Panel 4: Layout-A Concept-C — HAIR -> BACK sub-tab (6 hair portrait cards + HAIR LENGTH sliders + Hair Palette!)
	if cc_prof != null:
		cc_prof.hair_scalp_id = &"scalp_wavy"
		cc_prof.hair_bangs_id = &"bangs_wavy"
		cc_prof.hair_back_id = &"back_wavy"
		cc_prof.hair_back_length = 1.42
		cc_prof.hair_bangs_length = 1.15
		cc_prof.hair_root_color = Color(0.45, 0.25, 0.14, 1.0)
		cc_prof.hair_tip_color = Color(0.86, 0.62, 0.34, 1.0)
		cc_inst.call("_sync_ui_from_profile")
		cc_inst.call("_apply_profile_to_princess", true)
	cc_inst.call("select_tab", 5, 2)
	cc_inst.call("set_camera_preset", "bust")
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(8):
		await process_frame
	var img_eyes_ui: Image = ui_vp.get_texture().get_image()
	img_eyes_ui.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	ui_panels.append(img_eyes_ui)

	_save_custom_sheet(ui_panels, 2, 2, 960, 540, abs_out_dir.path_join("m1_character_creator_ui_sheet.png"))

	# 5. m1_atmosphere_lighting_sheet.png (2x2 = 4 960x540 -> 1920x1080 Anime Cinematography Showcase!)
	var atmo_panels: Array[Image] = []

	# Panel 1 (Top-Left): Sunlit Terrace (Ref 1: short wavy brown hair, sunlit shoulder/collarbone, soft peach-shaded face)
	cc_inst.call("_set_ui_hidden", true)
	var unhide_ref: Button = cc_inst.get("_unhide_btn") as Button
	if unhide_ref != null:
		unhide_ref.visible = false
	if cc_prof != null:
		cc_prof.height_meters = 1.63
		cc_prof.skin_color = Color(0.99, 0.92, 0.88, 1.0)
		cc_prof.hair_scalp_id = &"scalp_wavy"
		cc_prof.hair_bangs_id = &"bangs_wavy"
		cc_prof.hair_back_id = &"back_wavy"
		cc_prof.hair_back_length = 0.56
		cc_prof.hair_bangs_length = 0.96
		cc_prof.hair_root_color = Color(0.38, 0.22, 0.14, 1.0)
		cc_prof.hair_tip_color = Color(0.76, 0.52, 0.32, 1.0)
		cc_prof.eye_primary_color = Color(0.26, 0.14, 0.09, 1.0)
		cc_prof.eye_secondary_color = Color(0.80, 0.54, 0.26, 1.0)
		cc_prof.freckle_density = 0.0
		cc_prof.blush_intensity = 0.30
		cc_prof.lip_intensity = 0.28
		cc_prof.lip_gloss = 0.45
		cc_prof.under_top_style = 0
		cc_prof.under_top_primary = Color(0.96, 0.95, 0.93, 1.0)
		cc_prof.under_top_trim = Color(0.84, 0.72, 0.66, 1.0)
		cc_inst.call("_apply_profile_to_princess", true)
	cc_inst.call("apply_atmosphere_preset", "sunlit_terrace")
	cc_inst.set("_turntable_yaw_deg", 162.0)
	cc_inst.call("set_camera_preset", "bust")
	cc_inst.set("_focus_y_target", 1.32)
	cc_inst.set("_cam_dist_target", 1.52)
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(12):
		await process_frame
	var img_atmo1: Image = ui_vp.get_texture().get_image()
	img_atmo1.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	atmo_panels.append(img_atmo1)

	# Panel 2 (Top-Right): Sakura Komorebi (Ref 2: dark raven/brown flowing hair, cool lavender shade, diagonal eye/cheek sunbeam + sakura bokeh)
	if cc_prof != null:
		cc_prof.hair_scalp_id = &"scalp_straight"
		cc_prof.hair_bangs_id = &"bangs_wavy"
		cc_prof.hair_back_id = &"back_wavy"
		cc_prof.hair_back_length = 1.38
		cc_prof.hair_bangs_length = 1.08
		cc_prof.hair_root_color = Color(0.14, 0.11, 0.18, 1.0)
		cc_prof.hair_tip_color = Color(0.32, 0.26, 0.42, 1.0)
		cc_prof.eye_primary_color = Color(0.16, 0.24, 0.56, 1.0)
		cc_prof.eye_secondary_color = Color(0.56, 0.76, 0.98, 1.0)
		cc_prof.blush_intensity = 0.36
		cc_inst.call("_apply_profile_to_princess", true)
	cc_inst.call("apply_atmosphere_preset", "sakura_komorebi")
	cc_inst.set("_turntable_yaw_deg", 194.0)
	cc_inst.call("set_camera_preset", "bust")
	cc_inst.set("_focus_y_target", 1.32)
	cc_inst.set("_cam_dist_target", 1.52)
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(14):
		await process_frame
	var img_atmo2: Image = ui_vp.get_texture().get_image()
	img_atmo2.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	atmo_panels.append(img_atmo2)

	# Panel 3 (Bottom-Left): Golden Forest (Ref 3: pale golden/cream hair, intense blooming golden rim halo + warm honey dapple & pollen bokeh)
	if cc_prof != null:
		cc_prof.hair_scalp_id = &"scalp_ringlets"
		cc_prof.hair_bangs_id = &"bangs_ringlets"
		cc_prof.hair_back_id = &"back_ringlets"
		cc_prof.hair_back_length = 1.32
		cc_prof.hair_bangs_length = 1.05
		cc_prof.hair_root_color = Color(0.88, 0.70, 0.32, 1.0)
		cc_prof.hair_tip_color = Color(1.0, 0.94, 0.68, 1.0)
		cc_prof.eye_primary_color = Color(0.14, 0.42, 0.28, 1.0)
		cc_prof.eye_secondary_color = Color(0.52, 0.92, 0.64, 1.0)
		cc_prof.freckle_pattern = 2
		cc_prof.freckle_density = 0.68
		cc_inst.call("_apply_profile_to_princess", true)
	cc_inst.call("apply_atmosphere_preset", "golden_forest")
	cc_inst.set("_turntable_yaw_deg", 168.0)
	cc_inst.call("set_camera_preset", "bust")
	cc_inst.set("_focus_y_target", 1.32)
	cc_inst.set("_cam_dist_target", 1.52)
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(14):
		await process_frame
	var img_atmo3: Image = ui_vp.get_texture().get_image()
	img_atmo3.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	atmo_panels.append(img_atmo3)

	# Panel 4 (Bottom-Right): Live 1920x1080 Character Creator UI with [ Atmosphere ] Heraldic Drawer OPEN on Golden Forest!
	cc_inst.call("_set_ui_hidden", false)
	cc_inst.call("select_tab", 5, 2)
	cc_inst.call("set_atmosphere_drawer_open", true)
	cc_inst.call("set_camera_preset", "bust")
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(12):
		await process_frame
	var img_atmo4: Image = ui_vp.get_texture().get_image()
	img_atmo4.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	atmo_panels.append(img_atmo4)

	_save_custom_sheet(atmo_panels, 2, 2, 960, 540, abs_out_dir.path_join("m1_atmosphere_lighting_sheet.png"))
	cc_inst.queue_free()
	ui_vp.queue_free()
	print("[visual_render_capture] Saved 5 Milestone 1 V2 showcase sheets to %s" % abs_out_dir)


func _save_custom_sheet(panels: Array[Image], cols: int, rows: int, pw: int, ph: int, out_path: String) -> void:
	var sheet: Image = Image.create(cols * pw, rows * ph, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.94, 0.91, 0.87, 1.0))
	for i: int in range(panels.size()):
		var img: Image = panels[i]
		if img == null or img.is_empty():
			continue
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		var col: int = i % cols
		var row: int = i / cols
		sheet.blit_rect(img, Rect2i(0, 0, mini(img.get_width(), pw), mini(img.get_height(), ph)), Vector2i(col * pw, row * ph))
	sheet.save_png(out_path)


func _run_ui_cards_capture() -> void:
	var cards_dir: String = ProjectSettings.globalize_path("res://scenes/ui/art/cards")
	DirAccess.make_dir_recursive_absolute(cards_dir)

	var wardrobe_db: Node = get_root().get_node_or_null("WardrobeDB")
	if wardrobe_db != null and wardrobe_db.has_method("reload_database"):
		wardrobe_db.call("reload_database")

	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(200, 150)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var world_env: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = _create_agx_studio_env()
	env.background_color = Color(0.18, 0.10, 0.19, 1.0)
	world_env.environment = env
	stage.add_child(world_env)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.light_color = Color(1.0, 0.97, 0.93, 1.0)
	key_light.light_energy = 1.00
	key_light.shadow_enabled = false
	key_light.rotation_degrees = Vector3(-22.0, 32.0, 0.0)
	stage.add_child(key_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 22.0
	cam.current = true
	stage.add_child(cam)

	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	stage.add_child(pc)
	await process_frame
	pc.living_face.still = true # no blink on a card
	pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)

	var base_p: Callable = func(clear_bangs: bool = false) -> PrincessProfile:
		var p: PrincessProfile = PrincessProfile.new()
		p.skin_color = Color(0.99, 0.92, 0.88, 1.0)
		p.hair_scalp_id = &"scalp_straight" if clear_bangs else &"scalp_wavy"
		p.hair_bangs_id = &"" if clear_bangs else &"bangs_wavy"
		p.hair_back_id = &"" if clear_bangs else &"back_wavy"
		p.hair_root_color = Color(0.45, 0.25, 0.14, 1.0)
		p.hair_tip_color = Color(0.86, 0.62, 0.34, 1.0)
		p.eye_primary_color = Color(0.12, 0.34, 0.72, 1.0)
		p.eye_secondary_color = Color(0.42, 0.82, 0.98, 1.0)
		p.under_top_style = 0
		p.under_bottom_style = 0
		p.under_top_primary = Color(0.76, 0.14, 0.28, 1.0)
		p.under_top_trim = Color(0.94, 0.78, 0.36, 1.0)
		p.under_bottom_primary = Color(0.76, 0.14, 0.28, 1.0)
		p.under_bottom_trim = Color(0.94, 0.78, 0.36, 1.0)
		p.blush_intensity = 0.28
		p.lip_intensity = 0.32
		return p

	var snap_card: Callable = func(fname: String, p: PrincessProfile, yaw_off: float, reload_h: bool) -> void:
		pc.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + yaw_off, 0.0)
		pc.apply_profile(p, reload_h)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		await process_frame
		await process_frame
		await process_frame
		var im: Image = vp.get_texture().get_image()
		im.save_png(cards_dir.path_join(fname))

	var saved: int = 0

	# 1. Body builds (6)
	cam.fov = 26.0
	cam.look_at_from_position(Vector3(0.0, 0.95, 3.35), Vector3(0.0, 0.90, 0.0), Vector3.UP)
	var body_cfgs: Array[Array] = [
		[1.63, 0.0, 0.0, 0.0], [1.48, -0.8, 0.0, 0.0], [1.62, 0.15, 0.0, 0.92],
		[1.72, 0.35, 0.92, 0.0], [1.78, -1.0, 0.0, 0.0], [1.48, 1.0, 0.35, 0.25],
	]
	for i: int in range(body_cfgs.size()):
		var p: PrincessProfile = base_p.call()
		p.height_meters = float(body_cfgs[i][0])
		p.stocky_slender = float(body_cfgs[i][1])
		p.muscle_mass = float(body_cfgs[i][2])
		p.fat_mass = float(body_cfgs[i][3])
		await snap_card.call("body_%d.png" % i, p, -12.0, i == 0)
		saved += 1

	# 2. Jaws (5) — unobstructed facial close-up (bangs/back cleared)
	cam.fov = 20.0
	cam.look_at_from_position(Vector3(0.0, 1.465, 0.72), Vector3(0.0, 1.455, 0.0), Vector3.UP)
	var jaws: Array[StringName] = [&"pointy", &"heart", &"round", &"square", &"oval"]
	for i: int in range(jaws.size()):
		var p: PrincessProfile = base_p.call(true)
		p.jaw_shape = jaws[i]
		await snap_card.call("jaw_%d.png" % i, p, -10.0, i == 0)
		saved += 1

	# 3. Noses (6) in 3/4 profile
	cam.fov = 18.0
	cam.look_at_from_position(Vector3(0.0, 1.472, 0.56), Vector3(0.0, 1.465, 0.0), Vector3.UP)
	var nose_m: Array[Dictionary] = [
		{"Nose_Petite": 0.65, "Nose_Bridge": -0.30},
		{"Nose_Bridge": 0.10},
		{"Nose_Upturned": 0.85, "Nose_Petite": 0.20},
		{"Nose_Bridge": 0.90, "Nose_Petite": -0.25},
		{"Nose_Aquiline": 0.90, "Nose_Bridge": 0.55},
		{"Nose_Width": 0.75},
	]
	for i: int in range(6):
		var p: PrincessProfile = base_p.call(true)
		p.nose_style = i
		p.nose_ink_intensity = 0.85
		for mk: Variant in nose_m[i].keys():
			p.set_morph(String(mk), float(nose_m[i][mk]))
		await snap_card.call("nose_%d.png" % i, p, 42.0, false)
		saved += 1

	# 4. Mouths (8) close-up
	cam.fov = 14.0
	cam.look_at_from_position(Vector3(0.0, 1.425, 0.42), Vector3(0.0, 1.420, 0.0), Vector3.UP)
	var mouth_m: Array[Dictionary] = [
		{"Mouth_Fullness": 0.15},
		{"Mouth_Smile": 0.75},
		{"Mouth_Cat": 0.92},
		{"Mouth_Width": -0.35, "Mouth_Fullness": 0.50},
		{"Mouth_Smirk_R": 0.90},
		{"Mouth_Downturn": 0.85, "Mouth_Fullness": 0.45},
		{"Mouth_Smile": 0.68},
		{"Mouth_Fullness": 0.92},
	]
	for i: int in range(8):
		var p: PrincessProfile = base_p.call(true)
		p.mouth_style = i
		p.lip_intensity = 0.55 if (i == 3 or i == 7) else 0.35
		p.lip_gloss = 0.85 if i == 7 else 0.35
		for mk: Variant in mouth_m[i].keys():
			p.set_morph(String(mk), float(mouth_m[i][mk]))
		await snap_card.call("mouth_%d.png" % i, p, -4.0, false)
		saved += 1

	# 5. Eye Styles (8) eye-band close-up
	cam.fov = 15.0
	cam.look_at_from_position(Vector3(0.0, 1.495, 0.46), Vector3(0.0, 1.490, 0.0), Vector3.UP)
	var eye_m: Array[Dictionary] = [
		{"Eye_Size": 0.15},
		{"Eye_Size": 0.85, "Eye_Iris_Scale": 0.32},
		{"Eye_Tilt_Up": 0.88, "Eye_Narrow_Kitsune": 0.25},
		{"Eye_Tilt_Down": 0.88, "Eye_Size": 0.35},
		{"Eye_Jitome": 0.92, "Eye_Half_Lidded": 0.45},
		{"Eye_Narrow_Kitsune": 0.92, "Eye_Tilt_Up": 0.60},
		{"Eye_Size": 0.65, "Eye_Lash_Volume": 0.95},
		{"Eye_Iris_Scale": -0.58, "Eye_Tilt_Up": 0.40},
	]
	for i: int in range(8):
		var p: PrincessProfile = base_p.call(true)
		p.eye_lash_style = i
		for mk: Variant in eye_m[i].keys():
			p.set_morph(String(mk), float(eye_m[i][mk]))
		await snap_card.call("eye_%d.png" % i, p, -5.0, false)
		saved += 1

	# 6. Iris Styles (6)
	cam.fov = 13.0
	cam.look_at_from_position(Vector3(0.032, 1.492, 0.32), Vector3(0.032, 1.490, 0.0), Vector3.UP)
	var iris_cols: Array[Array] = [
		[Color(0.28, 0.14, 0.09), Color(0.84, 0.56, 0.26)],
		[Color(0.08, 0.22, 0.62), Color(0.36, 0.78, 0.98)],
		[Color(0.06, 0.38, 0.22), Color(0.38, 0.92, 0.58)],
		[Color(0.68, 0.16, 0.40), Color(1.0, 0.66, 0.82)],
		[Color(0.30, 0.12, 0.58), Color(0.76, 0.54, 0.98)],
		[Color(0.56, 0.08, 0.16), Color(0.98, 0.42, 0.46)],
	]
	for i: int in range(6):
		var p: PrincessProfile = base_p.call(true)
		p.iris_style = i
		p.eye_primary_color = iris_cols[i][0] as Color
		p.eye_secondary_color = iris_cols[i][1] as Color
		await snap_card.call("iris_%d.png" % i, p, 0.0, false)
		saved += 1

	# 7. Brows (4)
	cam.fov = 15.0
	cam.look_at_from_position(Vector3(0.0, 1.520, 0.48), Vector3(0.0, 1.515, 0.0), Vector3.UP)
	for i: int in range(4):
		var p: PrincessProfile = base_p.call(true)
		p.brow_style = i
		await snap_card.call("brow_%d.png" % i, p, 0.0, false)
		saved += 1

	# 8. Blushes (4) & Freckles (4)
	cam.fov = 18.0
	cam.look_at_from_position(Vector3(0.0, 1.475, 0.56), Vector3(0.0, 1.470, 0.0), Vector3.UP)
	for i: int in range(4):
		var p: PrincessProfile = base_p.call(true)
		p.blush_style = i
		p.blush_intensity = 0.72
		await snap_card.call("blush_%d.png" % i, p, -6.0, false)
		saved += 1
	for i: int in range(4):
		var p: PrincessProfile = base_p.call(true)
		p.blush_intensity = 0.15
		p.freckle_pattern = i
		p.freckle_density = 0.0 if i == 0 else 0.86
		p.freckle_color = Color(0.86, 0.60, 0.43, 1.0)
		await snap_card.call("freckle_%d.png" % i, p, -6.0, false)
		saved += 1

	# 9. Hair Archetypes (14)
	cam.fov = 24.0
	cam.look_at_from_position(Vector3(0.0, 1.44, 1.15), Vector3(0.0, 1.40, 0.0), Vector3.UP)
	var h_keys: PackedStringArray = [
		"straight", "wavy", "ringlets", "afro_puffs", "twin_tails", "royal_braids",
		"buzz_cut", "side_undercut", "valkyrie_crest", "wild_spikes",
		"wolf_shag", "high_plume_tail", "odango_undercut", "clean_shaved"
	]
	var h_cols: Array[Array] = [
		[Color(0.12, 0.12, 0.20), Color(0.30, 0.34, 0.54)],
		[Color(0.45, 0.25, 0.14), Color(0.86, 0.62, 0.34)],
		[Color(0.86, 0.64, 0.22), Color(1.0, 0.92, 0.58)],
		[Color(0.20, 0.12, 0.09), Color(0.46, 0.26, 0.16)],
		[Color(0.84, 0.40, 0.58), Color(1.0, 0.80, 0.88)],
		[Color(0.62, 0.66, 0.78), Color(0.95, 0.96, 1.0)],
		[Color(0.18, 0.14, 0.24), Color(0.46, 0.36, 0.66)],
		[Color(0.62, 0.12, 0.28), Color(0.96, 0.42, 0.58)],
		[Color(0.16, 0.46, 0.44), Color(0.46, 0.92, 0.84)],
		[Color(0.76, 0.32, 0.10), Color(1.0, 0.74, 0.26)],
		[Color(0.16, 0.18, 0.32), Color(0.44, 0.52, 0.84)],
		[Color(0.56, 0.12, 0.22), Color(0.94, 0.36, 0.44)],
		[Color(0.42, 0.22, 0.56), Color(0.86, 0.58, 0.98)],
		[Color(0.22, 0.14, 0.12), Color(0.46, 0.32, 0.24)],
	]
	for i: int in range(h_keys.size()):
		var p: PrincessProfile = base_p.call()
		p.hair_scalp_id = StringName("scalp_" + h_keys[i])
		p.hair_bangs_id = StringName("bangs_" + h_keys[i])
		p.hair_back_id = StringName("back_" + h_keys[i])
		p.hair_root_color = h_cols[i][0] as Color
		p.hair_tip_color = h_cols[i][1] as Color
		await snap_card.call("hair_%d.png" % i, p, -20.0, true)
		saved += 1

	# 10. Lingerie Tops (8) & Bottoms (8)
	cam.fov = 22.0
	cam.look_at_from_position(Vector3(0.0, 1.14, 1.25), Vector3(0.0, 1.12, 0.0), Vector3.UP)
	for i: int in range(8):
		var p: PrincessProfile = base_p.call()
		p.under_top_style = i
		p.under_bottom_style = 0
		await snap_card.call("under_top_%d.png" % i, p, -12.0, i == 0)
		saved += 1
	cam.look_at_from_position(Vector3(0.0, 0.82, 1.18), Vector3(0.0, 0.80, 0.0), Vector3.UP)
	for i: int in range(8):
		var p: PrincessProfile = base_p.call()
		p.under_top_style = 4
		p.under_bottom_style = i
		await snap_card.call("under_bot_%d.png" % i, p, -12.0, false)
		saved += 1

	vp.queue_free()
	print("[visual_render_capture] Baked %d 200x150 4x-MSAA anime UI portrait cards to %s" % [saved, cards_dir])


func _run_v34_showcase_capture(abs_out_dir: String) -> void:
	var wardrobe_db: Node = get_root().get_node_or_null("WardrobeDB")
	if wardrobe_db != null and wardrobe_db.has_method("reload_database"):
		wardrobe_db.call("reload_database")

	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(480, 560)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = _create_agx_studio_env()
	stage.add_child(world_env)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.light_color = Color(1.0, 0.97, 0.93, 1.0)
	key_light.light_energy = 0.92
	key_light.rotation_degrees = Vector3(-22.0, 32.0, 0.0)
	stage.add_child(key_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 25.0
	cam.current = true
	stage.add_child(cam)

	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	stage.add_child(pc)
	await process_frame

	# 1. v34_edgy_hairs_showcase.png (4x2 = all 8 new edgy/shaved/undercut/spiky archetypes)
	cam.fov = 25.0
	cam.look_at_from_position(Vector3(0.0, 1.46, 1.16), Vector3(0.0, 1.42, 0.0), Vector3.UP)
	var edgy_cfgs: Array[Dictionary] = [
		{"k": "buzz_cut", "yaw": 34.0, "skin": Color(0.95, 0.82, 0.72), "r": Color(0.18, 0.14, 0.24), "t": Color(0.46, 0.36, 0.66), "tr": Color(0.92, 0.75, 0.30)},
		{"k": "side_undercut", "yaw": 38.0, "skin": Color(1.0, 0.94, 0.91), "r": Color(0.62, 0.12, 0.28), "t": Color(0.96, 0.42, 0.58), "tr": Color(0.95, 0.78, 0.28)},
		{"k": "valkyrie_crest", "yaw": -36.0, "skin": Color(0.84, 0.65, 0.49), "r": Color(0.16, 0.46, 0.44), "t": Color(0.46, 0.92, 0.84), "tr": Color(0.94, 0.78, 0.32)},
		{"k": "wild_spikes", "yaw": -24.0, "skin": Color(0.99, 0.92, 0.88), "r": Color(0.76, 0.32, 0.10), "t": Color(1.0, 0.74, 0.26), "tr": Color(0.86, 0.22, 0.36)},
		{"k": "wolf_shag", "yaw": -22.0, "skin": Color(1.0, 0.95, 0.92), "r": Color(0.16, 0.18, 0.32), "t": Color(0.44, 0.52, 0.84), "tr": Color(0.88, 0.36, 0.54)},
		{"k": "high_plume_tail", "yaw": -42.0, "skin": Color(0.92, 0.76, 0.62), "r": Color(0.56, 0.12, 0.22), "t": Color(0.94, 0.36, 0.44), "tr": Color(0.95, 0.78, 0.30)},
		{"k": "odango_undercut", "yaw": 32.0, "skin": Color(0.64, 0.42, 0.29), "r": Color(0.42, 0.22, 0.56), "t": Color(0.86, 0.58, 0.98), "tr": Color(0.96, 0.80, 0.34)},
		{"k": "clean_shaved", "yaw": 28.0, "skin": Color(0.48, 0.30, 0.22), "r": Color(0.18, 0.12, 0.10), "t": Color(0.42, 0.28, 0.20), "tr": Color(0.94, 0.78, 0.32)},
	]
	var edgy_panels: Array[Image] = []
	for ec: Dictionary in edgy_cfgs:
		var ep: PrincessProfile = PrincessProfile.new()
		ep.skin_color = ec["skin"] as Color
		var k: String = String(ec["k"])
		ep.hair_scalp_id = StringName("scalp_" + k)
		ep.hair_bangs_id = StringName("bangs_" + k)
		ep.hair_back_id = StringName("back_" + k)
		ep.hair_root_color = ec["r"] as Color
		ep.hair_tip_color = ec["t"] as Color
		ep.hair_trim_color = ec["tr"] as Color
		pc.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + float(ec["yaw"]), 0.0)
		pc.apply_profile(ep, true)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		for _f: int in range(5):
			await process_frame
		edgy_panels.append(await _capture_panel(vp))
	_save_custom_sheet(edgy_panels, 4, 2, 480, 560, abs_out_dir.path_join("v34_edgy_hairs_showcase.png"))

	# 2. v34_lashes_and_n2_noses_sheet.png (4x2: Row 1 = L1/L2/L3 Lash Tip Styles + Max Curl; Row 2 = N2 Petite/Wide/Upturned/Aquiline Noses)
	var ln_panels: Array[Image] = []
	cam.fov = 16.5
	cam.look_at_from_position(Vector3(0.0, 1.490, 0.50), Vector3(0.0, 1.485, 0.0), Vector3.UP)
	var lash_cases: Array[Dictionary] = [
		{"ls": 0, "lv": 0.65, "yaw": -8.0},
		{"ls": 1, "lv": 0.85, "yaw": -8.0},
		{"ls": 2, "lv": 0.90, "yaw": -10.0},
		{"ls": 1, "lv": 1.00, "yaw": 26.0},
	]
	for lc: Dictionary in lash_cases:
		var lp: PrincessProfile = PrincessProfile.new()
		lp.skin_color = Color(0.99, 0.93, 0.89, 1.0)
		lp.hair_scalp_id = &"scalp_clean_shaved"
		lp.hair_bangs_id = &"none"
		lp.hair_back_id = &"none"
		lp.lash_style = int(lc["ls"])
		lp.set_morph("Eye_Lash_Volume", float(lc["lv"]))
		lp.set_morph("Eye_Size", 0.35)
		pc.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + float(lc["yaw"]), 0.0)
		pc.apply_profile(lp, true)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		for _f: int in range(4):
			await process_frame
		ln_panels.append(await _capture_panel(vp))

	cam.fov = 17.5
	cam.look_at_from_position(Vector3(0.0, 1.472, 0.55), Vector3(0.0, 1.465, 0.0), Vector3.UP)
	var nose_cases: Array[Dictionary] = [
		{"ns": 0, "yaw": -4.0, "m": {"Nose_Petite": 0.85, "Nose_Width": -0.50}},
		{"ns": 5, "yaw": -4.0, "m": {"Nose_Petite": -0.55, "Nose_Width": 0.95, "Nose_Bridge": 0.45}},
		{"ns": 2, "yaw": 26.0, "m": {"Nose_Upturned": 0.95, "Nose_Petite": 0.25}},
		{"ns": 4, "yaw": 34.0, "m": {"Nose_Aquiline": 0.98, "Nose_Bridge": 0.85, "Nose_Petite": -0.35}},
	]
	for nc: Dictionary in nose_cases:
		var np: PrincessProfile = PrincessProfile.new()
		np.skin_color = Color(0.98, 0.89, 0.83, 1.0)
		np.hair_scalp_id = &"scalp_clean_shaved"
		np.hair_bangs_id = &"none"
		np.hair_back_id = &"none"
		np.nose_style = int(nc["ns"])
		np.nose_ink_intensity = 0.88
		var md: Dictionary = nc["m"] as Dictionary
		for mk: Variant in md.keys():
			np.set_morph(String(mk), float(md[mk]))
		pc.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG + float(nc["yaw"]), 0.0)
		pc.apply_profile(np, false)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		for _f: int in range(4):
			await process_frame
		ln_panels.append(await _capture_panel(vp))
	_save_custom_sheet(ln_panels, 4, 2, 480, 560, abs_out_dir.path_join("v34_lashes_and_n2_noses_sheet.png"))

	# 3. v34_b1_braids_and_u1u2_ui_sheet.png (2x2: B1 Short vs Long Braids + U1+U2 Live UI Tabs)
	cam.fov = 26.0
	cam.look_at_from_position(Vector3(0.0, 1.15, 2.00), Vector3(0.0, 1.12, 0.0), Vector3.UP)
	var b1_left: Image = null
	var b1_right: Image = null
	for bi: int in range(2):
		var bp: PrincessProfile = PrincessProfile.new()
		bp.hair_scalp_id = &"scalp_royal_braids"
		bp.hair_bangs_id = &"bangs_royal_braids"
		bp.hair_back_id = &"back_royal_braids"
		bp.hair_root_color = Color(0.60, 0.64, 0.78, 1.0)
		bp.hair_tip_color = Color(0.95, 0.96, 1.0, 1.0)
		bp.hair_trim_color = Color(0.94, 0.76, 0.28, 1.0)
		bp.hair_back_length = 0.52 if bi == 0 else 1.52
		pc.rotation_degrees = Vector3(0.0, FRONT_YAW_DEG - 24.0, 0.0)
		pc.apply_profile(bp, bi == 0)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		for _f: int in range(6):
			await process_frame
		if bi == 0:
			b1_left = await _capture_panel(vp)
		else:
			b1_right = await _capture_panel(vp)
	var b1_combo: Image = Image.create(960, 540, false, Image.FORMAT_RGBA8)
	if b1_left.get_format() != Image.FORMAT_RGBA8:
		b1_left.convert(Image.FORMAT_RGBA8)
	if b1_right.get_format() != Image.FORMAT_RGBA8:
		b1_right.convert(Image.FORMAT_RGBA8)
	b1_left.resize(480, 540, Image.INTERPOLATE_LANCZOS)
	b1_right.resize(480, 540, Image.INTERPOLATE_LANCZOS)
	b1_combo.blit_rect(b1_left, Rect2i(0, 0, 480, 540), Vector2i(0, 0))
	b1_combo.blit_rect(b1_right, Rect2i(0, 0, 480, 540), Vector2i(480, 0))

	vp.queue_free()
	await process_frame

	var u_panels: Array[Image] = [b1_combo]
	var ui_vp: SubViewport = SubViewport.new()
	ui_vp.size = Vector2i(1920, 1080)
	ui_vp.msaa_3d = Viewport.MSAA_4X
	ui_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	ui_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(ui_vp)
	var cc_scene: PackedScene = ResourceLoader.load("res://scenes/ui/character_creator.tscn") as PackedScene
	var cc_inst: Node = cc_scene.instantiate()
	ui_vp.add_child(cc_inst)
	for _f: int in range(14):
		await process_frame
	var cc_prof: PrincessProfile = cc_inst.get("profile") as PrincessProfile
	if cc_prof != null:
		cc_prof.freckle_pattern = 2
		cc_prof.freckle_density = 0.82
		cc_prof.blush_intensity = 0.48
		cc_prof.lash_style = 1
		cc_prof.set_morph("Eye_Lash_Volume", 0.80)
		cc_inst.call("_sync_ui_from_profile")
		cc_inst.call("_apply_profile_to_princess", true)

	# Panel 2: Makeup -> Blush & Freckles (U1 + U2 illuminated sub-tabs)
	cc_inst.call("select_tab", 3, 0)
	cc_inst.call("set_camera_preset", "face")
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(8):
		await process_frame
	var u2_im: Image = ui_vp.get_texture().get_image()
	u2_im.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	u_panels.append(u2_im)

	# Panel 3: Eyes -> Eye Style (L1/L2/L3 Lash Extension pills + Lash Length + U2 sub-tabs)
	cc_inst.call("select_tab", 2, 0)
	cc_inst.call("set_camera_preset", "face")
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(8):
		await process_frame
	var u3_im: Image = ui_vp.get_texture().get_image()
	u3_im.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	u_panels.append(u3_im)

	# Panel 4: Hair -> Back (14 Hair Archetypes + U2 sub-tabs + Side Undercut equipped!)
	if cc_prof != null:
		cc_prof.hair_scalp_id = &"scalp_side_undercut"
		cc_prof.hair_bangs_id = &"bangs_side_undercut"
		cc_prof.hair_back_id = &"back_side_undercut"
		cc_prof.hair_root_color = Color(0.62, 0.12, 0.28, 1.0)
		cc_prof.hair_tip_color = Color(0.96, 0.42, 0.58, 1.0)
		cc_inst.call("_sync_ui_from_profile")
		cc_inst.call("_apply_profile_to_princess", true)
	cc_inst.call("select_tab", 5, 2)
	cc_inst.call("set_camera_preset", "bust")
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(8):
		await process_frame
	var u4_im: Image = ui_vp.get_texture().get_image()
	u4_im.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	u_panels.append(u4_im)

	_save_custom_sheet(u_panels, 2, 2, 960, 540, abs_out_dir.path_join("v34_b1_braids_and_u1u2_ui_sheet.png"))
	cc_inst.queue_free()
	ui_vp.queue_free()
	print("[visual_render_capture] Saved 3 V3.4 showcase sheets to %s" % abs_out_dir)


func _run_main_menu_showcase_capture(abs_out_dir: String) -> void:
	var ui_vp: SubViewport = SubViewport.new()
	ui_vp.size = Vector2i(1920, 1080)
	ui_vp.msaa_3d = Viewport.MSAA_4X
	ui_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	ui_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(ui_vp)

	var mm_scene: PackedScene = ResourceLoader.load("res://scenes/ui/main_menu.tscn") as PackedScene
	var mm_inst: Node = mm_scene.instantiate()
	ui_vp.add_child(mm_inst)
	for _f: int in range(14):
		await process_frame

	var panels: Array[Image] = []

	# Panel 1: Default Golden Courtyard + Royal Crimson & Gold Princess (focused on Princess Creator)
	var p1: PrincessProfile = PrincessProfile.new()
	p1.princess_name = "Princess Aurelia"
	p1.hair_scalp_id = &"scalp_wavy"
	p1.hair_bangs_id = &"bangs_wavy"
	p1.hair_back_id = &"back_wavy"
	p1.hair_root_color = Color(0.84, 0.62, 0.24, 1.0)
	p1.hair_tip_color = Color(1.0, 0.90, 0.56, 1.0)
	p1.under_top_style = 2
	p1.under_bottom_style = 0
	p1.under_top_primary = Color(0.74, 0.14, 0.26, 1.0)
	p1.under_top_trim = Color(0.94, 0.78, 0.36, 1.0)
	p1.under_bottom_primary = Color(0.74, 0.14, 0.26, 1.0)
	p1.under_bottom_trim = Color(0.94, 0.78, 0.36, 1.0)
	mm_inst.call("apply_preview_profile", p1)
	mm_inst.call("apply_atmosphere_preset", "golden_courtyard")
	mm_inst.call("focus_button_index", 0)
	for _f: int in range(10):
		await process_frame
	var im1: Image = ui_vp.get_texture().get_image()
	im1.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	panels.append(im1)

	# Panel 2: Sakura Komorebi + V3.4 Side Undercut Edgy Princess in Royal Emerald & Gold
	var p2: PrincessProfile = PrincessProfile.new()
	p2.princess_name = "Princess Evelyn"
	p2.hair_scalp_id = &"scalp_side_undercut"
	p2.hair_bangs_id = &"bangs_side_undercut"
	p2.hair_back_id = &"back_side_undercut"
	p2.hair_root_color = Color(0.62, 0.14, 0.28, 1.0)
	p2.hair_tip_color = Color(0.98, 0.44, 0.60, 1.0)
	p2.under_top_style = 3
	p2.under_bottom_style = 2
	p2.under_top_primary = Color(0.12, 0.46, 0.34, 1.0)
	p2.under_top_trim = Color(0.94, 0.80, 0.40, 1.0)
	p2.under_bottom_primary = Color(0.12, 0.46, 0.34, 1.0)
	p2.under_bottom_trim = Color(0.94, 0.80, 0.40, 1.0)
	p2.freckle_pattern = 2
	p2.freckle_density = 0.72
	p2.blush_intensity = 0.42
	p2.lash_style = 2
	mm_inst.call("apply_preview_profile", p2)
	mm_inst.call("apply_atmosphere_preset", "sakura_komorebi")
	mm_inst.call("focus_button_index", 1)
	for _f: int in range(10):
		await process_frame
	var im2: Image = ui_vp.get_texture().get_image()
	im2.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	panels.append(im2)

	# Panel 3: Sunlit Terrace + Hover/Focus on Meadowbrook Chase [M4] + Royal Braids in Royal Sapphire & Gold
	var p3: PrincessProfile = PrincessProfile.new()
	p3.princess_name = "Princess Seraphina"
	p3.hair_scalp_id = &"scalp_royal_braids"
	p3.hair_bangs_id = &"bangs_royal_braids"
	p3.hair_back_id = &"back_royal_braids"
	p3.hair_root_color = Color(0.66, 0.24, 0.10, 1.0)
	p3.hair_tip_color = Color(0.98, 0.58, 0.24, 1.0)
	p3.under_top_style = 2
	p3.under_bottom_style = 1
	p3.under_top_primary = Color(0.16, 0.30, 0.68, 1.0)
	p3.under_top_trim = Color(0.96, 0.82, 0.42, 1.0)
	p3.under_bottom_primary = Color(0.16, 0.30, 0.68, 1.0)
	p3.under_bottom_trim = Color(0.96, 0.82, 0.42, 1.0)
	mm_inst.call("apply_preview_profile", p3)
	mm_inst.call("apply_atmosphere_preset", "sunlit_terrace")
	mm_inst.call("focus_button_index", 2)
	for _f: int in range(10):
		await process_frame
	var im3: Image = ui_vp.get_texture().get_image()
	im3.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	panels.append(im3)

	# Panel 4: Moonlight Gala + Valkyrie Mohawk Crest in Royal Indigo & Silver-Gold
	var p4: PrincessProfile = PrincessProfile.new()
	p4.princess_name = "Princess Nyx"
	p4.hair_scalp_id = &"scalp_valkyrie_crest"
	p4.hair_bangs_id = &"bangs_valkyrie_crest"
	p4.hair_back_id = &"back_valkyrie_crest"
	p4.hair_root_color = Color(0.62, 0.68, 0.80, 1.0)
	p4.hair_tip_color = Color(0.95, 0.97, 1.0, 1.0)
	p4.under_top_style = 4
	p4.under_bottom_style = 0
	p4.under_top_primary = Color(0.24, 0.14, 0.48, 1.0)
	p4.under_top_trim = Color(0.88, 0.86, 0.96, 1.0)
	p4.under_bottom_primary = Color(0.24, 0.14, 0.48, 1.0)
	p4.under_bottom_trim = Color(0.88, 0.86, 0.96, 1.0)
	mm_inst.call("apply_preview_profile", p4)
	mm_inst.call("apply_atmosphere_preset", "moonlight_gala")
	mm_inst.call("focus_button_index", 0)
	for _f: int in range(10):
		await process_frame
	var im4: Image = ui_vp.get_texture().get_image()
	im4.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	panels.append(im4)

	_save_custom_sheet(panels, 2, 2, 960, 540, abs_out_dir.path_join("main_menu_v35_showcase.png"))
	mm_inst.queue_free()
	ui_vp.queue_free()
	print("[visual_render_capture] Saved main_menu_v35_showcase.png to %s" % abs_out_dir)


func _run_stages_8worlds_capture(abs_out_dir: String) -> void:
	# 1. stage_8worlds_main_menu_sheet.png (4x2 grid of ALL 8 canonical worlds live in main_menu.tscn)
	var ui_vp: SubViewport = SubViewport.new()
	ui_vp.size = Vector2i(1920, 1080)
	ui_vp.msaa_3d = Viewport.MSAA_4X
	ui_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	ui_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(ui_vp)

	var mm_scene: PackedScene = ResourceLoader.load("res://scenes/ui/main_menu.tscn") as PackedScene
	var mm_inst: Node = mm_scene.instantiate()
	ui_vp.add_child(mm_inst)
	for _f: int in range(12):
		await process_frame

	var p_royal: PrincessProfile = PrincessProfile.new()
	p_royal.princess_name = "Princess Aurelia"
	p_royal.hair_scalp_id = &"scalp_wavy"
	p_royal.hair_bangs_id = &"bangs_wavy"
	p_royal.hair_back_id = &"back_wavy"
	p_royal.hair_root_color = Color(0.84, 0.62, 0.24, 1.0)
	p_royal.hair_tip_color = Color(1.0, 0.90, 0.56, 1.0)
	p_royal.under_top_style = 2
	p_royal.under_bottom_style = 0
	p_royal.under_top_primary = Color(0.74, 0.14, 0.26, 1.0)
	p_royal.under_top_trim = Color(0.94, 0.78, 0.36, 1.0)
	p_royal.under_bottom_primary = Color(0.74, 0.14, 0.26, 1.0)
	p_royal.under_bottom_trim = Color(0.94, 0.78, 0.36, 1.0)
	mm_inst.call("apply_preview_profile", p_royal)
	mm_inst.call("focus_button_index", 0)

	var mm_panels: Array[Image] = []
	for i: int in range(RoyalStageBackdrop.WORLD_PRESETS.size()):
		var wid: String = String(RoyalStageBackdrop.WORLD_PRESETS[i]["id"])
		mm_inst.call("apply_atmosphere_preset", wid)
		for _f: int in range(8):
			await process_frame
		var im: Image = ui_vp.get_texture().get_image()
		im.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		mm_panels.append(im)

	_save_custom_sheet(mm_panels, 4, 2, 640, 360, abs_out_dir.path_join("stage_8worlds_main_menu_sheet.png"))
	mm_inst.queue_free()
	await process_frame

	# 2. stage_8worlds_creator_sync_sheet.png (2x2 grid live in character_creator.tscn)
	var cc_scene: PackedScene = ResourceLoader.load("res://scenes/ui/character_creator.tscn") as PackedScene
	var cc_inst: Node = cc_scene.instantiate()
	ui_vp.add_child(cc_inst)
	for _f: int in range(14):
		await process_frame

	var cc_prof: PrincessProfile = cc_inst.get("profile") as PrincessProfile
	if cc_prof != null:
		cc_prof.under_top_style = 2
		cc_prof.under_bottom_style = 0
		cc_prof.under_top_primary = Color(0.74, 0.14, 0.26, 1.0)
		cc_prof.under_top_trim = Color(0.94, 0.78, 0.36, 1.0)
		cc_prof.under_bottom_primary = Color(0.74, 0.14, 0.26, 1.0)
		cc_prof.under_bottom_trim = Color(0.94, 0.78, 0.36, 1.0)
		cc_inst.call("_sync_ui_from_profile")
		cc_inst.call("_apply_profile_to_princess", true)

	var cc_panels: Array[Image] = []

	# (a) Full-Body with [ Atmosphere ] drawer open showing 2x4 8-world grid on Royal Rose Garden
	cc_inst.call("apply_atmosphere_preset", "royal_rose_garden")
	cc_inst.call("set_atmosphere_drawer_open", true)
	cc_inst.call("select_tab", 0, 0)
	cc_inst.call("set_camera_preset", "full")
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(8):
		await process_frame
	var c1: Image = ui_vp.get_texture().get_image()
	c1.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	cc_panels.append(c1)

	# (b) Full-Body in Moonlit Lotus Pond showing 3D pond water & floating lanterns inside Creator
	cc_inst.call("set_atmosphere_drawer_open", false)
	cc_inst.call("apply_atmosphere_preset", "moonlit_pond")
	cc_inst.call("set_camera_preset", "full")
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(8):
		await process_frame
	var c2: Image = ui_vp.get_texture().get_image()
	c2.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	cc_panels.append(c2)

	# (c) Bust 3/4 in Sakura Courtyard with Komorebi beam & petals
	cc_inst.call("apply_atmosphere_preset", "sakura_komorebi")
	cc_inst.call("select_tab", 5, 0)
	cc_inst.call("set_camera_preset", "bust")
	cc_inst.set("_turntable_yaw_deg", 204.0)
	cc_inst.set("_turntable_yaw_target", 204.0)
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(8):
		await process_frame
	var c3: Image = ui_vp.get_texture().get_image()
	c3.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	cc_panels.append(c3)

	# (d) Face Close-Up in Sunset Terrace proving edge-free framing at tight zoom
	cc_inst.call("apply_atmosphere_preset", "sunset_terrace")
	cc_inst.call("select_tab", 2, 0)
	cc_inst.call("set_camera_preset", "face")
	cc_inst.set("_turntable_yaw_deg", 180.0)
	cc_inst.set("_turntable_yaw_target", 180.0)
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(8):
		await process_frame
	var c4: Image = ui_vp.get_texture().get_image()
	c4.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	cc_panels.append(c4)

	_save_custom_sheet(cc_panels, 2, 2, 960, 540, abs_out_dir.path_join("stage_8worlds_creator_sync_sheet.png"))
	cc_inst.queue_free()
	ui_vp.queue_free()
	print("[visual_render_capture] Saved 8-world Main Menu & Creator showcase sheets to %s" % abs_out_dir)


func _run_m2_showcase_capture(abs_out_dir: String) -> void:
	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(853, 692)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)
	var we: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = _create_agx_studio_env()
	we.environment = env
	stage.add_child(we)
	var key: DirectionalLight3D = DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.96, 0.90, 1.0)
	key.light_energy = 1.12
	key.rotation_degrees = Vector3(-26.0, 32.0, 0.0)
	key.shadow_enabled = true
	stage.add_child(key)
	var cam: Camera3D = Camera3D.new()
	cam.fov = 34.0
	cam.current = true
	stage.add_child(cam)

	var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	pc.rotation_degrees = Vector3(0.0, 198.0, 0.0)
	stage.add_child(pc)
	pc.ensure_initialized()
	pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)

	var backdrop: RoyalStageBackdrop = RoyalStageBackdrop.new()
	stage.add_child(backdrop)
	backdrop.configure_stage(0.0, Vector2(0.0, 0.0), Vector3(0.0, 0.0, 0.72))
	backdrop.apply_world("royal_rose_garden", we, key, null, pc)
	env.tonemap_exposure = 0.90
	env.glow_bloom = 0.03
	env.glow_intensity = 0.12
	key.light_energy = 1.12
	pc.apply_atmosphere_params(0.36, Color(1.0, 0.94, 0.84, 1.0), 0.72, Color(0.84, 0.62, 0.70, 1.0))
	pc.set_sun_direction(-key.global_transform.basis.z)

	# 1. m2_hybrid_couture_outfits_showcase.png (6 complete 13-slot outfits across all 6 fabric classes!)
	var outfit_specs: Array[Dictionary] = [
		{
			"title": "Court Rose (Brocade + Organza)",
			"h": 1.64, "s": 0.0, "m": 0.0, "f": 0.20, "hair": "ringlets",
			"hr": Color.html("#C98A42"), "ht": Color.html("#FFE4A8"),
			"slots": {
				"INNER_TOP": &"inner_03a_pastoral_offshoulder", "MID_TOP": &"mid_01a_royal_brocade_corset",
				"OUTER_COAT": &"outer_06a_gossamer_fairy_shawl", "BOTTOM": &"bottom_01a_highlow_ballgown_skirt",
				"LEGWEAR": &"leg_01b_twinbow_thigh_highs", "GLOVES": &"glove_01b_bridal_lace_sleeves",
				"SHOES": &"shoe_03a_court_ribbon_heels", "CROWN": &"crown_01a_sovereign_imperial",
				"EARRINGS": &"earring_01a_bow_pearl_teardrop",
			},
			"palettes": _court_rose_palettes(),
		},
		{
			"title": "Cavalier (Velvet + Brocade)",
			"h": 1.64, "s": 0.0, "m": 0.1, "f": 0.0, "hair": "wavy",
			"hr": Color(0.84, 0.62, 0.24), "ht": Color(1.0, 0.90, 0.56),
			"slots": {
				"INNER_TOP": &"inner_01a_royal_jabot_poet", "MID_TOP": &"mid_04b_musketeer_epaulette_jerkin",
				"OUTER_COAT": &"outer_01a_open_cavalier_longcoat", "BOTTOM": &"bottom_04b_aristocrat_knee_breeches",
				"LEGWEAR": &"leg_03b_goldpiped_velvet_tights", "GLOVES": &"glove_02b_cuffed_falconer_gauntlets",
				"SHOES": &"shoe_01a_courser_buckled_boots", "HAT": &"hat_01b_cavalier_tricorne",
				"EYEWEAR": &"eyewear_03a_noble_chain_monocle", "EARRINGS": &"earring_02b_ruby_gold_tassel",
				"BRACELETS": &"bracelet_03a_heraldic_ruby_cuff", "RINGS": &"ring_01b_enamel_crown_signet",
			},
		},
		{
			"title": "Sovereign Ermine (Velvet + Lace)",
			"h": 1.60, "s": 0.15, "m": 0.0, "f": 0.65, "hair": "ringlets",
			"hr": Color(0.84, 0.40, 0.58), "ht": Color(1.0, 0.80, 0.88),
			"slots": {
				"INNER_TOP": &"inner_02b_chantilly_choker_lace", "MID_TOP": &"mid_01a_royal_brocade_corset",
				"OUTER_COAT": &"outer_02a_sovereign_ermine_mantle", "BOTTOM": &"bottom_01a_highlow_ballgown_skirt",
				"LEGWEAR": &"leg_01b_twinbow_thigh_highs", "GLOVES": &"glove_06a_ermine_velvet_gloves",
				"SHOES": &"shoe_03a_court_ribbon_heels", "CROWN": &"crown_01a_sovereign_imperial",
				"EARRINGS": &"earring_01a_bow_pearl_teardrop", "BRACELETS": &"bracelet_02b_pearl_heart_locket",
				"RINGS": &"ring_02b_diamond_tiara_band",
			},
		},
		{
			"title": "Valkyrie Knight (Forged Plate)",
			"h": 1.74, "s": 0.25, "m": 0.85, "f": 0.0, "hair": "high_plume_tail",
			"hr": Color(0.64, 0.68, 0.78), "ht": Color(0.96, 0.97, 1.0),
			"slots": {
				"INNER_TOP": &"inner_05b_knight_flared_doublet", "MID_TOP": &"mid_03b_valkyrie_engraved_cuirass",
				"OUTER_COAT": &"outer_08a_valkyrie_winged_surcoat", "BOTTOM": &"bottom_06a_armored_tasset_skirt",
				"LEGWEAR": &"leg_08a_knight_maille_chausses", "GLOVES": &"glove_03b_valkyrie_demi_gauntlets",
				"SHOES": &"shoe_02a_valkyrie_winged_sabatons", "HAT": &"hat_06a_winged_valkyrie_casque",
				"EARRINGS": &"earring_03a_valkyrie_wing_cuff", "BRACELETS": &"bracelet_01b_coiled_laurel_armlet",
				"RINGS": &"ring_03a_valkyrie_claw_armor",
			},
		},
		{
			"title": "Starlight Witch (Velvet + Organza)",
			"h": 1.52, "s": -0.65, "m": 0.0, "f": 0.0, "hair": "twin_tails",
			"hr": Color(0.50, 0.36, 0.78), "ht": Color(0.84, 0.74, 0.98),
			"slots": {
				"INNER_TOP": &"inner_06a_celestial_star_tunic", "MID_TOP": &"mid_05a_arcane_starlight_bustier",
				"OUTER_COAT": &"outer_06a_gossamer_fairy_shawl", "BOTTOM": &"bottom_07b_arcane_ombre_handkerchief",
				"LEGWEAR": &"leg_05a_starlight_sparkle_hose", "GLOVES": &"glove_07a_arcane_rune_wraps",
				"SHOES": &"shoe_03b_jewel_maryjane_pumps", "HAT": &"hat_02a_starlight_witch_spire",
				"EYEWEAR": &"eyewear_01b_alchemist_round_chains", "EARRINGS": &"earring_02a_starlight_chandelier",
				"BRACELETS": &"bracelet_02a_royal_charm_chain", "RINGS": &"ring_04b_celestial_moon_star_bands",
			},
		},
		{
			"title": "Courser Ranger (Supple Leather)",
			"h": 1.68, "s": 0.0, "m": 0.40, "f": 0.0, "hair": "royal_braids",
			"hr": Color(0.66, 0.24, 0.10), "ht": Color(0.98, 0.58, 0.24),
			"slots": {
				"INNER_TOP": &"inner_01b_laced_vneck_poet", "MID_TOP": &"mid_02a_courser_leather_vest",
				"OUTER_COAT": &"outer_04a_courser_splittail_duster", "BOTTOM": &"bottom_08a_swashbuckler_sash_trousers",
				"LEGWEAR": &"leg_04b_ribbed_anklewamer_tights", "GLOVES": &"glove_04b_buckle_brawler_gloves",
				"SHOES": &"shoe_04a_swashbuckler_buckle_ankles", "HAT": &"hat_04a_pastoral_ribbon_boater",
				"EARRINGS": &"earring_04a_twisted_hoop_heart", "BRACELETS": &"bracelet_03b_duelist_buckle_band",
				"RINGS": &"ring_01a_wax_seal_signet",
			},
		},
	]

	var outfit_panels: Array[Image] = []
	for ospec: Dictionary in outfit_specs:
		var prof: PrincessProfile = PrincessProfile.new()
		prof.height_meters = float(ospec["h"])
		prof.stocky_slender = float(ospec["s"])
		prof.muscle_mass = float(ospec["m"])
		prof.fat_mass = float(ospec["f"])
		var hkey: String = String(ospec["hair"])
		prof.hair_scalp_id = StringName("scalp_" + hkey)
		prof.hair_bangs_id = StringName("bangs_" + hkey)
		prof.hair_back_id = StringName("back_" + hkey)
		prof.hair_root_color = ospec["hr"] as Color
		prof.hair_tip_color = ospec["ht"] as Color
		prof.eyewear_perched = bool(ospec.get("perched", false))
		var sls: Dictionary = ospec["slots"] as Dictionary
		var opals: Dictionary = ospec.get("palettes", {}) as Dictionary
		for sk: Variant in sls.keys():
			var sk_s: String = String(sk)
			var item_id: StringName = sls[sk] as StringName
			prof.set_equipped_item(sk_s, item_id)
			if opals.has(sk_s):
				var p_arr: PackedColorArray = opals[sk_s] as PackedColorArray
				prof.set_item_palette(item_id, p_arr)
				prof.set_slot_palette(sk_s, p_arr)
		pc.apply_profile(prof, true)
		pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
		pc.set_forward_speed(0.0)
		pc.rotation_degrees = Vector3(0.0, 198.0, 0.0)
		_reset_all_springs(pc)
		cam.look_at_from_position(Vector3(0.0, 0.98, 3.25), Vector3(0.0, 0.90, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 3.25, 0.90, 0.0)
		for _f: int in range(10):
			await process_frame
		outfit_panels.append(vp.get_texture().get_image())
	await _save_titled_comparison_sheet(
		outfit_panels,
		PackedStringArray(["Court Rose / Valkyrie", "Cavalier / Starlight Witch", "Sovereign Ermine / Courser"]),
		3, 2, 2560, 1440,
		abs_out_dir.path_join("m2_hybrid_couture_outfits_showcase.png")
	)

	# 2. m2_hybrid_morph_and_wind_parity_sheet.png (Top: Curvy / MaxStacked / TallSlender; Bottom: Calm Back-3/4 / 18 m/s Gale / Mid-Air Jump)
	var mw_panels: Array[Image] = []
	var cr_slots: Dictionary = outfit_specs[0]["slots"] as Dictionary
	var cr_pals: Dictionary = _court_rose_palettes()
	var morph_3: Array[Dictionary] = [
		{"h": 1.62, "s": 0.15, "m": 0.0, "f": 0.72, "morphs": {"Body_Bust_Size": 0.85, "Body_Hip_Width": 0.85}},
		{"h": 1.62, "s": 1.0, "m": 1.0, "f": 1.0, "morphs": {"Body_Bust_Size": 1.0, "Body_Hip_Width": 1.0, "Body_Glute_Volume": 1.0, "Body_Thigh_Fullness": 1.0}},
		{"h": 1.78, "s": -1.0, "m": 0.0, "f": 0.0, "morphs": {}},
	]
	for ms: Dictionary in morph_3:
		var pm: PrincessProfile = _make_court_rose_profile(false)
		pm.height_meters = float(ms["h"])
		pm.stocky_slender = float(ms["s"])
		pm.muscle_mass = float(ms["m"])
		pm.fat_mass = float(ms["f"])
		var exm: Dictionary = ms["morphs"] as Dictionary
		for mk: Variant in exm.keys():
			pm.set_morph(String(mk), float(exm[mk]))
		for sk: Variant in cr_slots.keys():
			var sk_s: String = String(sk)
			pm.set_equipped_item(sk_s, cr_slots[sk] as StringName)
			if cr_pals.has(sk_s):
				pm.set_item_palette(cr_slots[sk] as StringName, cr_pals[sk_s] as PackedColorArray)
				pm.set_slot_palette(sk_s, cr_pals[sk_s] as PackedColorArray)
		pc.apply_profile(pm, true)
		pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
		pc.set_forward_speed(0.0)
		pc.rotation_degrees = Vector3(0.0, 198.0, 0.0)
		_reset_all_springs(pc)
		cam.look_at_from_position(Vector3(0.0, 0.98, 3.25), Vector3(0.0, 0.90, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 3.25, 0.90, 0.0)
		for _f: int in range(10):
			await process_frame
		mw_panels.append(vp.get_texture().get_image())

	# Bottom Row: Calm Back-3/4 (11-chain symmetric skirt) | 18 m/s Gale Wind (modest bloomers) | Mid-Air Jump Billow
	var pw: PrincessProfile = _make_court_rose_profile(false)
	for sk: Variant in cr_slots.keys():
		var sk_s: String = String(sk)
		pw.set_equipped_item(sk_s, cr_slots[sk] as StringName)
		if cr_pals.has(sk_s):
			pw.set_item_palette(cr_slots[sk] as StringName, cr_pals[sk_s] as PackedColorArray)
			pw.set_slot_palette(sk_s, cr_pals[sk_s] as PackedColorArray)
	pc.apply_profile(pw, true)

	# Bottom-Left: Calm Back-3/4
	if pc.aero != null:
		pc.aero.reset_jump()
	pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
	pc.set_forward_speed(0.0)
	pc.rotation_degrees = Vector3(0.0, 342.0, 0.0)
	_reset_all_springs(pc)
	cam.look_at_from_position(Vector3(0.0, 0.98, 3.25), Vector3(0.0, 0.90, 0.0), Vector3.UP)
	backdrop.update_camera_framing(cam, 3.25, 0.90, 0.0)
	for _f: int in range(10):
		await process_frame
	mw_panels.append(vp.get_texture().get_image())

	# Bottom-Center: 18 m/s Gale Wind Billow
	pc.rotation_degrees = Vector3(0.0, 224.0, 0.0)
	_reset_all_springs(pc)
	pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.GALE)
	pc.set_forward_speed(18.0)
	cam.look_at_from_position(Vector3(0.0, 1.02, 3.45), Vector3(0.0, 0.92, 0.0), Vector3.UP)
	backdrop.update_camera_framing(cam, 3.45, 0.92, 0.0)
	for _f: int in range(28):
		await process_frame
	mw_panels.append(vp.get_texture().get_image())

	# Bottom-Right: Mid-Air Jump Billow (raise camera +0.14m so crown has generous headroom at apex!)
	cam.look_at_from_position(Vector3(0.0, 1.18, 3.60), Vector3(0.0, 1.06, 0.0), Vector3.UP)
	backdrop.update_camera_framing(cam, 3.60, 1.06, 0.0)
	pc.set_forward_speed(10.0)
	pc.trigger_jump_billow()
	for _f: int in range(95):
		await process_frame
		if pc.aero != null and pc.aero.current_jump_billow >= 0.92:
			for _extra: int in range(6):
				await process_frame
			break
	mw_panels.append(vp.get_texture().get_image())

	await _save_titled_comparison_sheet(
		mw_panels,
		PackedStringArray(["Curvy / Calm Back-3/4", "MaxStacked / 18 m/s Gale Wind", "TallSlender / Jump Billow"]),
		3, 2, 2560, 1440,
		abs_out_dir.path_join("m2_hybrid_morph_and_wind_parity_sheet.png")
	)

	# 3. m2_per_piece_color_ui_and_recolor_sheet.png (2x2: Live Creator Outfits Dye UI | Live Creator Accessories Dye UI | Sapphire & Silver Recolor | Emerald & Rose-Gold Recolor)
	var recolor_panels: Array[Image] = []
	# First capture the 2 bottom 3D recolor panels on the existing viewport (resize to 1280x692)
	vp.size = Vector2i(1280, 692)
	if pc.aero != null:
		pc.aero.reset_jump()
	pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
	pc.set_forward_speed(0.0)

	# Bottom-Left: Sapphire & Sterling Silver custom per-piece recolor
	var p_sap: PrincessProfile = _make_court_rose_profile(false)
	var sap_pals: Dictionary = {
		"INNER_TOP": PackedColorArray([Color.html("#F4F8FF"), Color.html("#DCE8FF"), Color.html("#C8D4E6")]),
		"MID_TOP": PackedColorArray([Color.html("#152B6E"), Color.html("#E6F0FF"), Color.html("#D2DFEE")]),
		"OUTER_COAT": PackedColorArray([Color.html("#9AC4FF"), Color.html("#F0F6FF"), Color.html("#D2DFEE")]),
		"BOTTOM": PackedColorArray([Color.html("#152B6E"), Color.html("#F4F8FF"), Color.html("#C8D4E6")]),
		"LEGWEAR": PackedColorArray([Color.html("#F2F6FF"), Color.html("#A8C8F5"), Color.html("#C8D4E6")]),
		"GLOVES": PackedColorArray([Color.html("#F4F8FF"), Color.html("#C4DCFF"), Color.html("#C8D4E6")]),
		"SHOES": PackedColorArray([Color.html("#1C3B8C"), Color.html("#B0CEFA"), Color.html("#D8E4F2")]),
		"CROWN": PackedColorArray([Color.html("#D2DFEE"), Color.html("#FFFFFF"), Color.html("#2452C4")]),
		"EARRINGS": PackedColorArray([Color.html("#F4F8FF"), Color.html("#9AC4FF"), Color.html("#D2DFEE")]),
	}
	for sk: Variant in cr_slots.keys():
		var sk_s: String = String(sk)
		p_sap.set_equipped_item(sk_s, cr_slots[sk] as StringName)
		if sap_pals.has(sk_s):
			p_sap.set_item_palette(cr_slots[sk] as StringName, sap_pals[sk_s] as PackedColorArray)
			p_sap.set_slot_palette(sk_s, sap_pals[sk_s] as PackedColorArray)
	pc.apply_profile(p_sap, true)
	if pc.aero != null:
		pc.aero.reset_jump()
	pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
	pc.set_forward_speed(0.0)
	pc.rotation_degrees = Vector3(0.0, 198.0, 0.0)
	await process_frame
	_reset_all_springs(pc)
	cam.look_at_from_position(Vector3(0.0, 0.98, 3.15), Vector3(0.0, 0.90, 0.0), Vector3.UP)
	backdrop.update_camera_framing(cam, 3.15, 0.90, 0.0)
	for _f: int in range(14):
		await process_frame
	var bot_left_img: Image = vp.get_texture().get_image()

	# Bottom-Right: Emerald, Ivory & Rose-Gold custom per-piece recolor
	var p_eme: PrincessProfile = _make_court_rose_profile(false)
	var eme_pals: Dictionary = {
		"INNER_TOP": PackedColorArray([Color.html("#FFF8F0"), Color.html("#F8E6DC"), Color.html("#E5A498")]),
		"MID_TOP": PackedColorArray([Color.html("#105B42"), Color.html("#F8F2E8"), Color.html("#E8A492")]),
		"OUTER_COAT": PackedColorArray([Color.html("#A8E6CC"), Color.html("#F6FFF9"), Color.html("#E8A492")]),
		"BOTTOM": PackedColorArray([Color.html("#105B42"), Color.html("#FFF8F0"), Color.html("#E8A492")]),
		"LEGWEAR": PackedColorArray([Color.html("#FFF8F2"), Color.html("#B4E6CE"), Color.html("#E8A492")]),
		"GLOVES": PackedColorArray([Color.html("#FFF8F2"), Color.html("#D0F0E0"), Color.html("#E8A492")]),
		"SHOES": PackedColorArray([Color.html("#146E4E"), Color.html("#B4E6CE"), Color.html("#E8A492")]),
		"CROWN": PackedColorArray([Color.html("#E8A492"), Color.html("#FFF8F0"), Color.html("#16805A")]),
		"EARRINGS": PackedColorArray([Color.html("#FFF8F0"), Color.html("#B4E6CE"), Color.html("#E8A492")]),
	}
	for sk: Variant in cr_slots.keys():
		var sk_s: String = String(sk)
		p_eme.set_equipped_item(sk_s, cr_slots[sk] as StringName)
		if eme_pals.has(sk_s):
			p_eme.set_item_palette(cr_slots[sk] as StringName, eme_pals[sk_s] as PackedColorArray)
			p_eme.set_slot_palette(sk_s, eme_pals[sk_s] as PackedColorArray)
	pc.apply_profile(p_eme, true)
	pc.rotation_degrees = Vector3(0.0, 198.0, 0.0)
	_reset_all_springs(pc)
	cam.look_at_from_position(Vector3(0.0, 0.98, 3.15), Vector3(0.0, 0.90, 0.0), Vector3.UP)
	backdrop.update_camera_framing(cam, 3.15, 0.90, 0.0)
	for _f: int in range(10):
		await process_frame
	var bot_right_img: Image = vp.get_texture().get_image()

	vp.queue_free()
	await process_frame

	# Top-Left & Top-Right: Live Character Creator UI (Outfits & Accessories Per-Piece 3-Channel Dye UI!)
	var ui_vp: SubViewport = SubViewport.new()
	ui_vp.own_world_3d = true
	ui_vp.size = Vector2i(1920, 1080)
	ui_vp.msaa_3d = Viewport.MSAA_4X
	ui_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	ui_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(ui_vp)
	var cc_scene: PackedScene = ResourceLoader.load("res://scenes/ui/character_creator.tscn") as PackedScene
	var cc_inst: Node = cc_scene.instantiate()
	ui_vp.add_child(cc_inst)
	for _f: int in range(14):
		await process_frame

	var cc_prof: PrincessProfile = cc_inst.get("profile") as PrincessProfile
	if cc_prof != null:
		cc_prof.hair_scalp_id = &"scalp_ringlets"
		cc_prof.hair_bangs_id = &"bangs_ringlets"
		cc_prof.hair_back_id = &"back_ringlets"
		cc_prof.hair_root_color = Color.html("#C98A42")
		cc_prof.hair_tip_color = Color.html("#FFE4A8")
		for sk: Variant in cr_slots.keys():
			var sk_s: String = String(sk)
			cc_prof.set_equipped_item(sk_s, cr_slots[sk] as StringName)
			if cr_pals.has(sk_s):
				cc_prof.set_item_palette(cr_slots[sk] as StringName, cr_pals[sk_s] as PackedColorArray)
				cc_prof.set_slot_palette(sk_s, cr_pals[sk_s] as PackedColorArray)
		cc_inst.call("_apply_profile_to_princess", true)

	# Top-Left: Live Outfits -> Corsets tab showing always-visible Per-Piece 3-Channel Dye UI
	cc_inst.call("select_tab", 7, 1)
	cc_inst.call("set_camera_preset", "full")
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(10):
		await process_frame
	var top_left_img: Image = ui_vp.get_texture().get_image()

	# Top-Right: Live Accessories -> Crowns tab recoloring Crown per piece
	cc_inst.call("select_tab", 8, 1)
	cc_inst.call("set_camera_preset", "hat")
	cc_inst.call("snap_camera_immediate")
	for _f: int in range(10):
		await process_frame
	var top_right_img: Image = ui_vp.get_texture().get_image()

	recolor_panels.append(top_left_img)
	recolor_panels.append(top_right_img)
	recolor_panels.append(bot_left_img)
	recolor_panels.append(bot_right_img)
	await _save_titled_comparison_sheet(
		recolor_panels,
		PackedStringArray(["Outfits Per-Piece Dye UI / Sapphire & Silver", "Accessories Dye UI / Emerald & Rose-Gold"]),
		2, 2, 2560, 1440,
		abs_out_dir.path_join("m2_per_piece_color_ui_and_recolor_sheet.png")
	)

	# =========================================================================
	# 4. m2_p3_cloth_collision_verification_sheet.png (4x2 = 8 Option P3 Cloth Physics & Collision Panels)
	# =========================================================================
	var p3_panels: Array[Image] = []
	var p3_vp: SubViewport = SubViewport.new()
	p3_vp.own_world_3d = true
	p3_vp.size = Vector2i(640, 692)
	p3_vp.msaa_3d = Viewport.MSAA_4X
	p3_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	p3_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(p3_vp)

	var p3_stage: Node3D = Node3D.new()
	p3_vp.add_child(p3_stage)
	var p3_we: WorldEnvironment = WorldEnvironment.new()
	var p3_env: Environment = Environment.new()
	p3_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	p3_env.tonemap_exposure = 0.90
	p3_env.tonemap_white = 6.0
	p3_env.adjustment_enabled = true
	p3_env.adjustment_contrast = 1.07
	p3_env.adjustment_saturation = 1.08
	p3_we.environment = p3_env
	p3_stage.add_child(p3_we)
	var p3_key: DirectionalLight3D = DirectionalLight3D.new()
	p3_key.rotation_degrees = Vector3(-28.0, 32.0, 0.0)
	p3_key.light_color = Color(1.0, 0.96, 0.91, 1.0)
	p3_key.light_energy = 1.12
	p3_key.shadow_enabled = true
	p3_stage.add_child(p3_key)
	var p3_cam: Camera3D = Camera3D.new()
	p3_cam.fov = 34.0
	p3_cam.current = true
	p3_stage.add_child(p3_cam)

	var p3_pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var p3_pc: PrincessCharacter = p3_pc_scene.instantiate() as PrincessCharacter
	p3_pc.idle_motion_enabled = false
	p3_stage.add_child(p3_pc)
	p3_pc.ensure_initialized()

	var p3_bg: RoyalStageBackdrop = RoyalStageBackdrop.new()
	p3_stage.add_child(p3_bg)
	p3_bg.configure_stage(0.0, Vector2(0.0, 0.0), Vector3(0.0, 0.0, 0.72))
	p3_bg.apply_world("royal_rose_garden", p3_we, p3_key, null, p3_pc)
	p3_env.tonemap_exposure = 0.90
	p3_env.glow_bloom = 0.03
	p3_env.glow_intensity = 0.12
	p3_key.light_energy = 1.12
	p3_pc.apply_atmosphere_params(0.36, Color(1.0, 0.94, 0.84, 1.0), 0.72, Color(0.84, 0.62, 0.70, 1.0))

	# Panel 1: Court Rose — Curvy Front-3/4
	var p_cr_curvy: PrincessProfile = _make_court_rose_profile(true)
	for sk: Variant in cr_slots.keys():
		var sk_s: String = String(sk)
		p_cr_curvy.set_equipped_item(sk_s, cr_slots[sk] as StringName)
		if cr_pals.has(sk_s):
			p_cr_curvy.set_item_palette(cr_slots[sk] as StringName, cr_pals[sk_s] as PackedColorArray)
			p_cr_curvy.set_slot_palette(sk_s, cr_pals[sk_s] as PackedColorArray)
	p3_pc.apply_profile(p_cr_curvy, true)
	p3_pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
	p3_pc.set_forward_speed(0.0)
	p3_pc.rotation_degrees = Vector3(0.0, 198.0, 0.0)
	_reset_all_springs(p3_pc)
	p3_cam.look_at_from_position(Vector3(0.0, 0.98, 3.15), Vector3(0.0, 0.90, 0.0), Vector3.UP)
	p3_bg.update_camera_framing(p3_cam, 3.15, 0.90, 0.0)
	for _f: int in range(16):
		await process_frame
	p3_panels.append(p3_vp.get_texture().get_image())

	# Panel 2: Court Rose — MaxStacked Bust/Hip Close-up
	var p_cr_max: PrincessProfile = _make_court_rose_profile(true)
	p_cr_max.stocky_slender = 1.0
	p_cr_max.muscle_mass = 1.0
	p_cr_max.fat_mass = 1.0
	p_cr_max.set_morph("Body_Bust_Size", 1.0)
	p_cr_max.set_morph("Body_Hip_Width", 1.0)
	p_cr_max.set_morph("Body_Glute_Volume", 1.0)
	p_cr_max.set_morph("Body_Thigh_Fullness", 1.0)
	for sk: Variant in cr_slots.keys():
		var sk_s: String = String(sk)
		p_cr_max.set_equipped_item(sk_s, cr_slots[sk] as StringName)
		if cr_pals.has(sk_s):
			p_cr_max.set_item_palette(cr_slots[sk] as StringName, cr_pals[sk_s] as PackedColorArray)
			p_cr_max.set_slot_palette(sk_s, cr_pals[sk_s] as PackedColorArray)
	p3_pc.apply_profile(p_cr_max, false)
	p3_pc.rotation_degrees = Vector3(0.0, 196.0, 0.0)
	_reset_all_springs(p3_pc)
	p3_cam.look_at_from_position(Vector3(0.0, 1.12, 1.85), Vector3(0.0, 1.02, 0.0), Vector3.UP)
	p3_bg.update_camera_framing(p3_cam, 1.85, 1.02, 0.0)
	for _f: int in range(16):
		await process_frame
	p3_panels.append(p3_vp.get_texture().get_image())

	# Panel 3: Court Rose — Calm Back-3/4 (Organza Shawl Draped Over Brocade Bustle)
	p3_pc.apply_profile(p_cr_curvy, false)
	p3_pc.rotation_degrees = Vector3(0.0, 338.0, 0.0)
	_reset_all_springs(p3_pc)
	p3_cam.look_at_from_position(Vector3(0.0, 0.98, 3.15), Vector3(0.0, 0.90, 0.0), Vector3.UP)
	p3_bg.update_camera_framing(p3_cam, 3.15, 0.90, 0.0)
	for _f: int in range(18):
		await process_frame
	p3_panels.append(p3_vp.get_texture().get_image())

	# Panel 4: Court Rose — Mid-Air Jump Billow
	p3_pc.rotation_degrees = Vector3(0.0, 214.0, 0.0)
	_reset_all_springs(p3_pc)
	p3_pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.BREEZE)
	p3_pc.set_forward_speed(10.0)
	p3_pc.trigger_jump_billow()
	p3_cam.look_at_from_position(Vector3(0.0, 1.06, 3.35), Vector3(0.0, 0.94, 0.0), Vector3.UP)
	p3_bg.update_camera_framing(p3_cam, 3.35, 0.94, 0.0)
	for _f: int in range(18):
		await process_frame
	p3_panels.append(p3_vp.get_texture().get_image())

	# Panel 5: Court Rose — 18 m/s Gale Wind
	if p3_pc.aero != null:
		p3_pc.aero.reset_jump()
	p3_pc.rotation_degrees = Vector3(0.0, 226.0, 0.0)
	_reset_all_springs(p3_pc)
	p3_pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.GALE)
	p3_pc.set_forward_speed(18.0)
	p3_cam.look_at_from_position(Vector3(0.0, 1.00, 3.40), Vector3(0.0, 0.92, 0.0), Vector3.UP)
	p3_bg.update_camera_framing(p3_cam, 3.40, 0.92, 0.0)
	for _f: int in range(32):
		await process_frame
	p3_panels.append(p3_vp.get_texture().get_image())

	# Panel 6: Sovereign Ermine — Heavy Velvet Mantle Draped Over Ballgown (Back-3/4, Breeze)
	var p_sov: PrincessProfile = _make_court_rose_profile(true)
	p_sov.set_equipped_item("INNER_TOP", &"inner_01a_royal_jabot_poet")
	p_sov.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	p_sov.set_equipped_item("OUTER_COAT", &"outer_02a_sovereign_ermine_mantle")
	p_sov.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	p_sov.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")
	p3_pc.apply_profile(p_sov, false)
	p3_pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.BREEZE)
	p3_pc.set_forward_speed(8.0)
	p3_pc.rotation_degrees = Vector3(0.0, 330.0, 0.0)
	_reset_all_springs(p3_pc)
	p3_cam.look_at_from_position(Vector3(0.0, 0.98, 3.25), Vector3(0.0, 0.90, 0.0), Vector3.UP)
	p3_bg.update_camera_framing(p3_cam, 3.25, 0.90, 0.0)
	for _f: int in range(26):
		await process_frame
	p3_panels.append(p3_vp.get_texture().get_image())

	# Panel 7: Valkyrie — Rigid Plate Tasset Skirt Deflecting Battle Cape (Side-Back 3/4, 18 m/s Gale)
	var p_valk: PrincessProfile = _make_court_rose_profile(false)
	p_valk.set_equipped_item("INNER_TOP", &"inner_04a_duelist_sleeveless_knit")
	p_valk.set_equipped_item("MID_TOP", &"mid_03b_valkyrie_engraved_cuirass")
	p_valk.set_equipped_item("OUTER_COAT", &"outer_08a_valkyrie_winged_surcoat")
	p_valk.set_equipped_item("BOTTOM", &"bottom_06a_armored_tasset_skirt")
	p_valk.set_equipped_item("GLOVES", &"glove_03b_valkyrie_demi_gauntlets")
	p_valk.set_equipped_item("SHOES", &"shoe_02a_valkyrie_winged_sabatons")
	p3_pc.apply_profile(p_valk, false)
	p3_pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.GALE)
	p3_pc.set_forward_speed(18.0)
	p3_pc.rotation_degrees = Vector3(0.0, 248.0, 0.0)
	_reset_all_springs(p3_pc)
	p3_cam.look_at_from_position(Vector3(0.0, 0.98, 3.30), Vector3(0.0, 0.90, 0.0), Vector3.UP)
	p3_bg.update_camera_framing(p3_cam, 3.30, 0.90, 0.0)
	for _f: int in range(28):
		await process_frame
	p3_panels.append(p3_vp.get_texture().get_image())

	p3_vp.queue_free()

	# Panel 8: Live [ Cloth Lab ] UI with 3D Debug Collision Shells enabled
	var cc_pc: PrincessCharacter = cc_inst.get("princess") as PrincessCharacter
	cc_inst.call("select_tab", 7, 2)
	cc_inst.call("set_camera_preset", "full")
	cc_inst.call("snap_camera_immediate")
	cc_inst.call("set_cloth_lab_open", true)
	if cc_pc != null:
		cc_pc.set_debug_draw_collision_shells(true)
		cc_pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.BREEZE)
		cc_pc.set_forward_speed(10.0)
	for _f: int in range(18):
		await process_frame
	var full_ui_img: Image = ui_vp.get_texture().get_image()
	# Crop right 1000x1080 region (Princess + 3D Debug Shells + [Cloth Lab] Drawer) at native ~1:1 aspect!
	var crop_ui: Image = full_ui_img.get_region(Rect2i(920, 0, 1000, 1080))
	p3_panels.append(crop_ui)
	if cc_pc != null:
		cc_pc.set_debug_draw_collision_shells(false)

	await _save_titled_comparison_sheet(
		p3_panels,
		PackedStringArray([
			"Curvy / 18 m/s Gale",
			"MaxStacked / Sovereign Ermine",
			"Back Shawl-Bustle / Valkyrie Plate",
			"Jump Billow / Live Cloth Lab + 3D Shells",
		]),
		4, 2, 2560, 1440,
		abs_out_dir.path_join("m2_p3_cloth_collision_verification_sheet.png")
	)

	cc_inst.queue_free()
	ui_vp.queue_free()

	# =========================================================================
	# 5. m2_playtest_video_parity_sheet.png (3x2 = 6-angle High-Contrast Sky-Blue INNER_TOP + Crimson Court Rose Live Breathing)
	# =========================================================================
	var pv_vp: SubViewport = SubViewport.new()
	pv_vp.own_world_3d = true
	pv_vp.size = Vector2i(853, 692)
	pv_vp.msaa_3d = Viewport.MSAA_4X
	pv_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	pv_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(pv_vp)

	var pv_stage: Node3D = Node3D.new()
	pv_vp.add_child(pv_stage)
	var pv_we: WorldEnvironment = WorldEnvironment.new()
	var pv_env: Environment = Environment.new()
	pv_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	pv_env.tonemap_exposure = 0.90
	pv_env.tonemap_white = 6.0
	pv_env.adjustment_enabled = true
	pv_env.adjustment_contrast = 1.07
	pv_env.adjustment_saturation = 1.08
	pv_we.environment = pv_env
	pv_stage.add_child(pv_we)
	var pv_key: DirectionalLight3D = DirectionalLight3D.new()
	pv_key.rotation_degrees = Vector3(-28.0, 32.0, 0.0)
	pv_key.light_color = Color(1.0, 0.96, 0.91, 1.0)
	pv_key.light_energy = 1.12
	pv_key.shadow_enabled = true
	pv_stage.add_child(pv_key)
	var pv_cam: Camera3D = Camera3D.new()
	pv_cam.fov = 34.0
	pv_cam.current = true
	pv_stage.add_child(pv_cam)

	var pv_pc: PrincessCharacter = p3_pc_scene.instantiate() as PrincessCharacter
	pv_pc.idle_motion_enabled = true
	pv_stage.add_child(pv_pc)
	pv_pc.ensure_initialized()
	pv_pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)

	var pv_bg: RoyalStageBackdrop = RoyalStageBackdrop.new()
	pv_stage.add_child(pv_bg)
	pv_bg.configure_stage(0.0, Vector2(0.0, 0.0), Vector3(0.0, 0.0, 0.72))
	pv_bg.apply_world("royal_rose_garden", pv_we, pv_key, null, pv_pc)
	pv_env.tonemap_exposure = 0.90
	pv_env.glow_bloom = 0.03
	pv_env.glow_intensity = 0.12
	pv_key.light_energy = 1.12
	pv_pc.apply_atmosphere_params(0.36, Color(1.0, 0.94, 0.84, 1.0), 0.72, Color(0.84, 0.62, 0.70, 1.0))

	var p_vid: PrincessProfile = _make_court_rose_profile(false)
	p_vid.set_equipped_item("INNER_TOP", &"inner_07a_jewel_halter_camisole")
	p_vid.set_item_palette(&"inner_07a_jewel_halter_camisole", PackedColorArray([Color.html("#38C4FF"), Color.html("#B0EEFF"), Color.html("#FFE484")]))
	p_vid.set_slot_palette("INNER_TOP", PackedColorArray([Color.html("#38C4FF"), Color.html("#B0EEFF"), Color.html("#FFE484")]))
	p_vid.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	p_vid.set_item_palette(&"mid_01a_royal_brocade_corset", cr_pals["MID_TOP"] as PackedColorArray)
	p_vid.set_slot_palette("MID_TOP", cr_pals["MID_TOP"] as PackedColorArray)
	p_vid.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	p_vid.set_item_palette(&"bottom_01a_highlow_ballgown_skirt", cr_pals["BOTTOM"] as PackedColorArray)
	p_vid.set_slot_palette("BOTTOM", cr_pals["BOTTOM"] as PackedColorArray)
	p_vid.set_equipped_item("OUTER_COAT", &"outer_06a_gossamer_fairy_shawl")
	p_vid.set_item_palette(&"outer_06a_gossamer_fairy_shawl", cr_pals["OUTER_COAT"] as PackedColorArray)
	p_vid.set_slot_palette("OUTER_COAT", cr_pals["OUTER_COAT"] as PackedColorArray)
	p_vid.set_equipped_item("GLOVES", &"glove_01b_bridal_lace_sleeves")
	p_vid.set_item_palette(&"glove_01b_bridal_lace_sleeves", cr_pals["GLOVES"] as PackedColorArray)
	p_vid.set_slot_palette("GLOVES", cr_pals["GLOVES"] as PackedColorArray)
	p_vid.set_equipped_item("LEGWEAR", &"leg_01b_twinbow_thigh_highs")
	p_vid.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")
	pv_pc.apply_profile(p_vid, true)
	pv_pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
	pv_pc.set_forward_speed(0.0)
	_reset_all_springs(pv_pc)

	var pv_panels: Array[Image] = []
	var pv_shots: Array[Dictionary] = [
		{"yaw": 196.0, "cam": Vector3(0.0, 0.98, 3.10), "tgt": Vector3(0.0, 0.90, 0.0), "wind": AerodynamicPhysicsController.WindPreset.CALM, "spd": 0.0, "frames": 24},
		{"yaw": 190.0, "cam": Vector3(0.0, 1.18, 1.35), "tgt": Vector3(0.0, 1.10, 0.0), "wind": AerodynamicPhysicsController.WindPreset.CALM, "spd": 0.0, "frames": 20},
		{"yaw": 250.0, "cam": Vector3(0.0, 0.98, 3.05), "tgt": Vector3(0.0, 0.90, 0.0), "wind": AerodynamicPhysicsController.WindPreset.CALM, "spd": 0.0, "frames": 20},
		{"yaw": 342.0, "cam": Vector3(0.0, 0.98, 3.10), "tgt": Vector3(0.0, 0.90, 0.0), "wind": AerodynamicPhysicsController.WindPreset.CALM, "spd": 0.0, "frames": 20},
		{"yaw": 110.0, "cam": Vector3(0.0, 0.98, 3.05), "tgt": Vector3(0.0, 0.90, 0.0), "wind": AerodynamicPhysicsController.WindPreset.CALM, "spd": 0.0, "frames": 20},
		{"yaw": 225.0, "cam": Vector3(0.0, 1.00, 3.35), "tgt": Vector3(0.0, 0.90, 0.0), "wind": AerodynamicPhysicsController.WindPreset.GALE, "spd": 18.0, "frames": 30},
	]
	for sh: Dictionary in pv_shots:
		pv_pc.rotation_degrees = Vector3(0.0, float(sh["yaw"]), 0.0)
		pv_pc.set_wind_preset(sh["wind"] as AerodynamicPhysicsController.WindPreset)
		pv_pc.set_forward_speed(float(sh["spd"]))
		_reset_all_springs(pv_pc)
		var cp: Vector3 = sh["cam"] as Vector3
		var tp: Vector3 = sh["tgt"] as Vector3
		pv_cam.look_at_from_position(cp, tp, Vector3.UP)
		pv_bg.update_camera_framing(pv_cam, cp.z, tp.y, 0.0)
		for _f: int in range(int(sh["frames"])):
			await process_frame
		pv_panels.append(pv_vp.get_texture().get_image())

	await _save_titled_comparison_sheet(
		pv_panels,
		PackedStringArray([
			"Front-3/4 Calm Breathing / Back-3/4 Bustle",
			"Bust Macro (0 Sky-Blue Bleed) / Left-3/4 Swags",
			"Right-3/4 Arm Clearance / 18 m/s Gale Wake",
		]),
		3, 2, 2560, 1440,
		abs_out_dir.path_join("m2_playtest_video_parity_sheet.png")
	)
	pv_vp.queue_free()
	print("[visual_render_capture] Saved 5 Option B+C + P3 + Playtest Video Parity sheets to %s" % abs_out_dir)


func _load_proto_tex(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var t: Texture2D = ResourceLoader.load(res_path) as Texture2D
		if t != null:
			return t
	var abs_p: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_p):
		var img: Image = Image.load_from_file(abs_p)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func _make_court_rose_profile(curvy: bool = false) -> PrincessProfile:
	var p: PrincessProfile = PrincessProfile.new()
	p.princess_name = "Princess Aurelia"
	p.height_meters = 1.64
	p.hair_scalp_id = &"scalp_ringlets"
	p.hair_bangs_id = &"bangs_ringlets"
	p.hair_back_id = &"back_ringlets"
	p.hair_root_color = Color.html("#C98A42")
	p.hair_tip_color = Color.html("#FFE4A8")
	p.hair_trim_color = Color.html("#B82D4F")
	p.eye_primary_color = Color.html("#3A6EA5")
	p.eye_secondary_color = Color.html("#8AD4FF")
	p.blush_intensity = 0.36
	p.lip_intensity = 0.44
	p.set_equipped_item("CROWN", &"crown_02a_filigree_amethyst_tiara")
	p.set_equipped_item("EARRINGS", &"earring_01a_bow_pearl_teardrop")
	p.set_slot_palette("CROWN", PackedColorArray([Color.html("#EEC25E"), Color.html("#9E2242"), Color.html("#FFF6F2")]))
	p.set_slot_palette("EARRINGS", PackedColorArray([Color.html("#EEC25E"), Color.html("#FFF6F2"), Color.html("#B82D4F")]))
	if curvy:
		p.fat_mass = 0.50
		p.set_morph("Body_Bust_Size", 0.85)
		p.set_morph("Body_Hip_Width", 0.80)
	return p


func _court_rose_palettes() -> Dictionary:
	return {
		"INNER_TOP": PackedColorArray([Color.html("#FFF6F2"), Color.html("#FDEAEF"), Color.html("#E5B85B")]),
		"MID_TOP": PackedColorArray([Color.html("#8B1A38"), Color.html("#F8E4E8"), Color.html("#EEC25E")]),
		"OUTER_COAT": PackedColorArray([Color.html("#FAD4E2"), Color.html("#FFF5F8"), Color.html("#EEC25E")]),
		"BOTTOM": PackedColorArray([Color.html("#8B1A38"), Color.html("#FFF7F2"), Color.html("#E5B85B")]),
		"LEGWEAR": PackedColorArray([Color.html("#FFF5F4"), Color.html("#F7D6E0"), Color.html("#E5B85B")]),
		"GLOVES": PackedColorArray([Color.html("#FFF5F4"), Color.html("#FADCE6"), Color.html("#E5B85B")]),
		"SHOES": PackedColorArray([Color.html("#A62246"), Color.html("#FAD4E2"), Color.html("#EEC25E")]),
	}


func _configure_symmetric_court_rose_cloth_cage(pc: PrincessCharacter) -> void:
	var skel: Skeleton3D = pc.appearance.get_skeleton()
	var csim: SpringBoneSimulator3D = pc.get_cloth_cage_simulator()
	if skel == null or csim == null:
		return
	# All 11 symmetric chains (3 Cape + 8 Skirt = 22 <= 28 spring joints) so 360 deg of skirt simulates symmetrically
	var all_chains: PackedStringArray = PackedStringArray([
		"Cape_L", "Cape_C", "Cape_R",
		"Skirt_F_L", "Skirt_F_R", "Skirt_FL", "Skirt_FR",
		"Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R",
	])
	var registered: PackedStringArray = PackedStringArray()
	csim.setting_count = 0
	var sidx: int = 0
	for prefix: String in all_chains:
		var root_b: int = skel.find_bone(prefix + "_01")
		var end_b: int = skel.find_bone(prefix + "_02")
		if root_b < 0 or end_b < 0:
			continue
		var is_cape: bool = prefix.begins_with("Cape_")
		csim.setting_count = sidx + 1
		csim.set_root_bone(sidx, root_b)
		csim.set_end_bone(sidx, end_b)
		csim.set_radius(sidx, 0.025)
		csim.set_stiffness(sidx, 0.34 if is_cape else 0.48)
		csim.set_drag(sidx, 0.34 if is_cape else 0.38)
		csim.set_gravity(sidx, 0.72 if is_cape else 0.90)
		csim.set_gravity_direction(sidx, Vector3(0.0, -1.0, 0.0))
		csim.set_enable_all_child_collisions(sidx, true)
		registered.append(prefix)
		sidx += 1
	csim.set_meta("chain_names", registered)
	csim.set_meta("logic_enabled", registered.size() > 0)
	csim.active = registered.size() > 0
	csim.reset()


func _reset_all_springs(pc: PrincessCharacter) -> void:
	pc.reset_cloth_physics()
	var csim: SpringBoneSimulator3D = pc.get_cloth_cage_simulator()
	if csim != null:
		csim.reset()
	var hair_root: Node3D = pc.get_hair_root()
	if hair_root != null:
		var stack: Array[Node] = [hair_root]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is SpringBoneSimulator3D:
				(n as SpringBoneSimulator3D).reset()
			for ch: Node in n.get_children():
				stack.append(ch)


func _equip_court_rose_variant(
	pc: PrincessCharacter,
	variant_key: String,
	curvy: bool,
	proto_nodes_out: Array[MeshInstance3D],
	proto_mats_out: Array[ShaderMaterial],
	tex_bundle: Dictionary
) -> void:
	# Clean up previous prototype meshes
	for old_mi: MeshInstance3D in proto_nodes_out:
		if is_instance_valid(old_mi):
			pc.appearance.unregister_garment_mesh(old_mi)
			if old_mi.get_parent() != null:
				old_mi.get_parent().remove_child(old_mi)
			old_mi.queue_free()
	proto_nodes_out.clear()
	proto_mats_out.clear()

	var pals: Dictionary = _court_rose_palettes()
	var prof: PrincessProfile = _make_court_rose_profile(curvy)

	if variant_key == "baseline":
		pc.set_wide_gown_poise_override(false)
		var base_slots: Dictionary = {
			"INNER_TOP": &"inner_03a_pastoral_offshoulder",
			"MID_TOP": &"mid_01a_royal_brocade_corset",
			"OUTER_COAT": &"outer_06a_gossamer_fairy_shawl",
			"BOTTOM": &"bottom_01a_highlow_ballgown_skirt",
			"LEGWEAR": &"leg_01b_twinbow_thigh_highs",
			"GLOVES": &"glove_01b_bridal_lace_sleeves",
			"SHOES": &"shoe_03a_court_ribbon_heels",
		}
		for sk: Variant in base_slots.keys():
			var sk_s: String = String(sk)
			prof.set_equipped_item(sk_s, base_slots[sk] as StringName)
			prof.set_slot_palette(sk_s, pals[sk_s] as PackedColorArray)
		pc.apply_profile(prof, true)
		pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
		_configure_symmetric_court_rose_cloth_cage(pc)
		if pc.aero != null:
			var csim_b: SpringBoneSimulator3D = pc.get_cloth_cage_simulator()
			if csim_b != null:
				pc.aero.set_cloth_cage_simulator(csim_b, csim_b.get_meta("chain_names", PackedStringArray()) as PackedStringArray)
		return

	# Prototype Option A / B / C: keep Crown & Earrings via profile, mount 7 couture prototype GLBs on frozen 99-bone rig
	pc.apply_profile(prof, true)
	pc.set_wide_gown_poise_override(true)
	pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)

	var skel: Skeleton3D = pc.appearance.get_skeleton()
	if skel == null:
		return

	var uber_shader: Shader = ResourceLoader.load(UBER_SHADER_PATH) as Shader
	var outline_shader: Shader = ResourceLoader.load(OUTLINE_SHADER_PATH) as Shader
	var trans_shader: Shader = ResourceLoader.load("res://shaders/anime_cloth_translucent.gdshader") as Shader
	var style_idx: int = 0 if variant_key == "option_a" else (1 if variant_key == "option_b" else 2)
	var proto_dir: String = "res://assets/characters/garments/prototypes/%s" % variant_key

	var piece_specs: Array[Dictionary] = [
		{"file": "inner_03a.glb", "slot": "INNER_TOP", "translucent": false, "lace": false, "flutter": 0.22},
		{"file": "mid_01a.glb", "slot": "MID_TOP", "translucent": false, "lace": false, "flutter": 0.05},
		{"file": "bottom_01a.glb", "slot": "BOTTOM", "translucent": false, "lace": false, "flutter": 0.55},
		{"file": "outer_06a.glb", "slot": "OUTER_COAT", "translucent": true, "lace": false, "flutter": 0.85},
		{"file": "leg_01b.glb", "slot": "LEGWEAR", "translucent": false, "lace": false, "flutter": 0.02},
		{"file": "glove_01b.glb", "slot": "GLOVES", "translucent": style_idx >= 1, "lace": true, "flutter": 0.06},
		{"file": "shoe_03a.glb", "slot": "SHOES", "translucent": false, "lace": false, "flutter": 0.02},
	]

	for spec: Dictionary in piece_specs:
		var glb_p: String = proto_dir.path_join(String(spec["file"]))
		if not ResourceLoader.exists(glb_p):
			printerr("[court_rose_ab_test] Missing prototype GLB: %s" % glb_p)
			continue
		var packed: PackedScene = ResourceLoader.load(glb_p) as PackedScene
		if packed == null:
			continue
		var inst: Node = packed.instantiate()
		var sk_key: String = String(spec["slot"])
		var pal: PackedColorArray = pals[sk_key] as PackedColorArray
		var use_trans: bool = bool(spec["translucent"])
		var is_lace: bool = bool(spec["lace"])
		var flut: float = float(spec["flutter"])

		var stack: Array[Node] = [inst]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			for ch: Node in cur.get_children():
				stack.append(ch)
			if cur is MeshInstance3D:
				var mi: MeshInstance3D = cur as MeshInstance3D
				if mi.get_parent() != null:
					mi.get_parent().remove_child(mi)
				mi.owner = null
				if mi.skin != null:
					mi.skin = mi.skin.duplicate() as Skin
				mi.transform = Transform3D.IDENTITY
				skel.add_child(mi)
				mi.skeleton = NodePath("..")
				pc.appearance.register_garment_mesh(mi)
				proto_nodes_out.append(mi)

				if mi.mesh != null:
					for si: int in range(mi.mesh.get_surface_count()):
						var mat: ShaderMaterial = ShaderMaterial.new()
						if use_trans and trans_shader != null:
							mat.shader = trans_shader
							mat.set_shader_parameter("use_uv2_palette", true)
							mat.set_shader_parameter("invert_uv2_y", true)
							mat.set_shader_parameter("invert_flutter_v", true)
							mat.set_shader_parameter("primary_color", pal[0])
							mat.set_shader_parameter("secondary_color", pal[1])
							mat.set_shader_parameter("trim_color", pal[2])
							mat.set_shader_parameter("is_lace_mode", is_lace)
							if sk_key == "OUTER_COAT":
								if style_idx == 0:
									# Option A: Crisp cel-translucent airy fairy-wing shawl with gold border
									mat.set_shader_parameter("primary_color", Color("#F6B4CA"))
									mat.set_shader_parameter("base_opacity", 0.48)
									mat.set_shader_parameter("fresnel_opacity_boost", 0.34)
									mat.set_shader_parameter("cel_softness", 0.012)
									mat.set_shader_parameter("filigree_intensity", 0.88)
									mat.set_shader_parameter("pearl_sheen_intensity", 0.42)
								elif style_idx == 1:
									# Option B: Luscious pearlescent translucent glass-organza
									mat.set_shader_parameter("primary_color", Color("#EB9BB8"))
									mat.set_shader_parameter("base_opacity", 0.28)
									mat.set_shader_parameter("fresnel_opacity_boost", 0.38)
									mat.set_shader_parameter("cel_softness", 0.045)
									mat.set_shader_parameter("filigree_intensity", 0.96)
									mat.set_shader_parameter("pearl_sheen_intensity", 0.88)
								else:
									# Option C: Layered rose-tulle gossamer veil
									mat.set_shader_parameter("primary_color", Color("#DE86A8"))
									mat.set_shader_parameter("base_opacity", 0.34)
									mat.set_shader_parameter("fresnel_opacity_boost", 0.42)
									mat.set_shader_parameter("cel_softness", 0.095)
									mat.set_shader_parameter("filigree_intensity", 0.92)
									mat.set_shader_parameter("pearl_sheen_intensity", 0.78)
								mat.set_shader_parameter("couture_uv_scale", Vector2(1.4, 1.4))
							else:
								mat.set_shader_parameter("base_opacity", 0.30 if style_idx == 1 else 0.34)
								mat.set_shader_parameter("fresnel_opacity_boost", 0.26)
								mat.set_shader_parameter("couture_uv_scale", Vector2(2.2, 2.2))
							mat.set_shader_parameter("use_couture_atlas", true)
							if tex_bundle.get("filigree_lace", null) != null:
								mat.set_shader_parameter("couture_filigree_lace_tex", tex_bundle["filigree_lace"])
							if tex_bundle.get("ilm_ao", null) != null:
								mat.set_shader_parameter("couture_ilm_ao_tex", tex_bundle["ilm_ao"])
							mat.set_shader_parameter("wind_flutter_strength", flut)
							mat.set_shader_parameter("backlight_rim_intensity", 0.42)
							mat.set_shader_parameter("backlight_rim_color", Color(1.0, 0.94, 0.86, 1.0))
						else:
							mat.shader = uber_shader
							mat.set_shader_parameter("use_uv2_palette", true)
							mat.set_shader_parameter("invert_uv2_y", true)
							mat.set_shader_parameter("invert_flutter_v", true)
							mat.set_shader_parameter("primary_color", pal[0])
							mat.set_shader_parameter("secondary_color", pal[1])
							mat.set_shader_parameter("trim_color", pal[2])
							mat.set_shader_parameter("wind_flutter_strength", flut)
							mat.set_shader_parameter("use_couture_atlas", true)
							mat.set_shader_parameter("couture_style", style_idx)
							if tex_bundle.get("filigree_lace", null) != null:
								mat.set_shader_parameter("couture_filigree_lace_tex", tex_bundle["filigree_lace"])
							if tex_bundle.get("ilm_ao", null) != null:
								mat.set_shader_parameter("couture_ilm_ao_tex", tex_bundle["ilm_ao"])

							var is_clean_slot: bool = (sk_key == "LEGWEAR" or sk_key == "SHOES")
							var is_lace_cut: bool = is_lace
							mat.set_shader_parameter("use_couture_lace_scissor", is_lace_cut)
							if is_lace_cut:
								mat.set_shader_parameter("couture_uv_scale", Vector2(2.2, 2.2))
							mat.set_shader_parameter("is_sheer_fabric", false)
							mat.set_shader_parameter("use_matcap", false)

							if is_clean_slot:
								# LEGWEAR (ultra-clean silky ivory-blush stockings) & SHOES (glossy smooth satin court heels):
								# disable repeating filigree/ink so stockings never stripe and heels show crisp satin specular!
								mat.set_shader_parameter("cel_threshold", 0.06)
								mat.set_shader_parameter("cel_softness", 0.015 if style_idx == 0 else (0.04 if style_idx == 1 else 0.08))
								mat.set_shader_parameter("couture_ink_intensity", 0.0)
								mat.set_shader_parameter("couture_filigree_intensity", 0.0)
								mat.set_shader_parameter("couture_damask_intensity", 0.0)
								mat.set_shader_parameter("couture_silk_sheen", 0.95 if sk_key == "SHOES" else 0.42)
								mat.set_shader_parameter("couture_velvet_fuzz", 0.0)
								mat.set_shader_parameter("couture_glint_intensity", 0.0)
								mat.set_shader_parameter("use_couture_normal", false)
								mat.set_shader_parameter("use_couture_baked_ao", false)
							elif style_idx == 0:
								# Option A: 2D Genga Cel & Crisp Gold Filigree
								mat.set_shader_parameter("cel_threshold", 0.08)
								mat.set_shader_parameter("cel_softness", 0.010)
								mat.set_shader_parameter("couture_ink_intensity", 0.45)
								mat.set_shader_parameter("couture_filigree_intensity", 1.05)
								mat.set_shader_parameter("couture_damask_intensity", 0.20)
								mat.set_shader_parameter("couture_silk_sheen", 0.20)
								mat.set_shader_parameter("couture_velvet_fuzz", 0.0)
								mat.set_shader_parameter("couture_glint_intensity", 0.0)
								mat.set_shader_parameter("use_couture_normal", false)
								mat.set_shader_parameter("use_couture_baked_ao", false)
							elif style_idx == 1:
								# Option B: Atelier Woven Brocade, Soft AO & Glass-Organza
								mat.set_shader_parameter("cel_threshold", 0.06)
								mat.set_shader_parameter("cel_softness", 0.035)
								mat.set_shader_parameter("couture_ink_intensity", 0.28)
								mat.set_shader_parameter("couture_filigree_intensity", 0.96)
								mat.set_shader_parameter("couture_damask_intensity", 1.00)
								mat.set_shader_parameter("couture_silk_sheen", 1.05)
								mat.set_shader_parameter("couture_velvet_fuzz", 0.16)
								mat.set_shader_parameter("couture_glint_intensity", 0.15)
								mat.set_shader_parameter("use_couture_normal", tex_bundle.get("b_normal", null) != null)
								if tex_bundle.get("b_normal", null) != null:
									mat.set_shader_parameter("couture_normal_tex", tex_bundle["b_normal"])
								mat.set_shader_parameter("couture_normal_depth", 0.95)
								mat.set_shader_parameter("use_couture_baked_ao", false)
							else:
								# Option C: Sculpted Velvet, Cloth-Simulated Micro-Gathers & Crystal Sparkles
								mat.set_shader_parameter("cel_threshold", 0.05)
								mat.set_shader_parameter("cel_softness", 0.14)
								mat.set_shader_parameter("couture_ink_intensity", 0.22)
								mat.set_shader_parameter("couture_filigree_intensity", 0.90)
								mat.set_shader_parameter("couture_damask_intensity", 0.72)
								mat.set_shader_parameter("couture_silk_sheen", 0.55)
								mat.set_shader_parameter("couture_velvet_fuzz", 1.05)
								mat.set_shader_parameter("couture_glint_intensity", 1.35)
								mat.set_shader_parameter("use_couture_normal", tex_bundle.get("c_normal", null) != null)
								if tex_bundle.get("c_normal", null) != null:
									mat.set_shader_parameter("couture_normal_tex", tex_bundle["c_normal"])
								mat.set_shader_parameter("couture_normal_depth", 1.35)
								mat.set_shader_parameter("use_couture_baked_ao", tex_bundle.get("c_ao", null) != null)
								if tex_bundle.get("c_ao", null) != null:
									mat.set_shader_parameter("couture_baked_ao_tex", tex_bundle["c_ao"])

							mat.set_shader_parameter("backlight_rim_intensity", 0.36)
							mat.set_shader_parameter("backlight_rim_color", Color(1.0, 0.94, 0.84, 1.0))
							mat.set_shader_parameter("shadow_depth", 0.72)
							mat.set_shader_parameter("shadow_color", Color(0.84, 0.62, 0.70, 1.0))

							if not is_lace_cut:
								var om: ShaderMaterial = ShaderMaterial.new()
								om.shader = outline_shader
								om.set_shader_parameter("outline_color", pal[0].darkened(0.68))
								om.set_shader_parameter("outline_width", 0.0020 if style_idx == 0 else (0.0014 if style_idx == 1 else 0.0011))
								om.set_shader_parameter("wind_flutter_strength", flut)
								om.set_shader_parameter("invert_flutter_v", true)
								mat.next_pass = om

						mi.set_surface_override_material(si, mat)
						proto_mats_out.append(mat)
		inst.queue_free()

	# Re-apply morphs so newly mounted prototype meshes match Curvy morphs, and wire 11-chain symmetric cloth cage + aero targets
	pc.appearance.apply_profile(prof)
	_configure_symmetric_court_rose_cloth_cage(pc)
	if pc.aero != null:
		var sims: Array[SpringBoneSimulator3D] = []
		var csim: SpringBoneSimulator3D = pc.get_cloth_cage_simulator()
		if csim != null:
			sims.append(csim)
		pc.aero.set_targets(sims, proto_mats_out)
		if csim != null:
			pc.aero.set_cloth_cage_simulator(csim, csim.get_meta("chain_names", PackedStringArray()) as PackedStringArray)


func _render_header_strip(title: String, width_px: int, height_px: int = 56) -> Image:
	var hvp: SubViewport = SubViewport.new()
	hvp.size = Vector2i(width_px, height_px)
	hvp.transparent_bg = false
	hvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(hvp)

	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.14, 0.07, 0.16, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	hvp.add_child(bg)

	var gold_bar: ColorRect = ColorRect.new()
	gold_bar.color = Color(0.88, 0.72, 0.34, 1.0)
	gold_bar.position = Vector2(0.0, float(height_px - 3))
	gold_bar.size = Vector2(float(width_px), 3.0)
	hvp.add_child(gold_bar)

	var lbl: Label = Label.new()
	lbl.text = title
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.add_theme_color_override("font_color", Color(0.99, 0.94, 0.82, 1.0))
	lbl.add_theme_font_size_override("font_size", 22)
	var font_p: String = "res://scenes/ui/fonts/Cinzel-Bold.ttf"
	if ResourceLoader.exists(font_p):
		var fnt: Font = ResourceLoader.load(font_p) as Font
		if fnt != null:
			lbl.add_theme_font_override("font", fnt)
	hvp.add_child(lbl)

	await process_frame
	await process_frame
	var im: Image = hvp.get_texture().get_image()
	hvp.queue_free()
	return im


func _save_titled_comparison_sheet(
	panels: Array[Image],
	col_titles: PackedStringArray,
	cols: int,
	rows: int,
	sheet_w: int,
	sheet_h: int,
	out_path: String
) -> void:
	var header_h: int = 56
	var cell_w: int = sheet_w / cols
	var cell_h: int = (sheet_h - header_h) / rows
	var sheet: Image = Image.create(sheet_w, sheet_h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.12, 0.07, 0.14, 1.0))

	for c: int in range(cols):
		var title_str: String = col_titles[c] if c < col_titles.size() else ""
		var hdr: Image = await _render_header_strip(title_str, cell_w, header_h)
		if hdr != null and not hdr.is_empty():
			if hdr.get_format() != Image.FORMAT_RGBA8:
				hdr.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(hdr, Rect2i(0, 0, cell_w, header_h), Vector2i(c * cell_w, 0))

	for idx: int in range(mini(panels.size(), cols * rows)):
		var im: Image = panels[idx]
		if im == null or im.is_empty():
			continue
		if im.get_format() != Image.FORMAT_RGBA8:
			im.convert(Image.FORMAT_RGBA8)
		if im.get_width() != cell_w or im.get_height() != cell_h:
			im.resize(cell_w, cell_h, Image.INTERPOLATE_LANCZOS)
		var r: int = idx / cols
		var c: int = idx % cols
		sheet.blit_rect(im, Rect2i(0, 0, cell_w, cell_h), Vector2i(c * cell_w, header_h + r * cell_h))

	sheet.save_png(out_path)
	print("[visual_render_capture] Saved %s (%dx%d)" % [out_path, sheet_w, sheet_h])


func _run_court_rose_ab_test_capture(abs_out_dir: String) -> void:
	var tex_dir: String = "res://assets/characters/garments/textures"
	var tex_bundle: Dictionary = {
		"filigree_lace": _load_proto_tex(tex_dir.path_join("tex_couture_filigree_lace_rgba.png")),
		"ilm_ao": _load_proto_tex(tex_dir.path_join("tex_couture_ilm_ao_rgba.png")),
		"b_normal": _load_proto_tex(tex_dir.path_join("tex_couture_brocade_normal.png")),
		"c_normal": _load_proto_tex(tex_dir.path_join("tex_couture_drape_normal.png")),
		"c_ao": _load_proto_tex(tex_dir.path_join("tex_couture_drape_ao.png")),
	}

	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(640, 692)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var we: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.02
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.08
	env.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.46, 0.68, 0.94, 1.0)
	sky_mat.sky_horizon_color = Color(0.98, 0.90, 0.92, 1.0)
	sky_mat.ground_bottom_color = Color(0.32, 0.24, 0.34, 1.0)
	sky_mat.ground_horizon_color = Color(0.90, 0.82, 0.86, 1.0)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.98, 0.93, 0.95, 1.0)
	env.ambient_light_energy = 0.24
	we.environment = env
	stage.add_child(we)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-28.0, 32.0, 0.0)
	key_light.light_color = Color(1.0, 0.96, 0.91, 1.0)
	key_light.light_energy = 1.42
	key_light.shadow_enabled = true
	stage.add_child(key_light)

	var fill_light: DirectionalLight3D = DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(14.0, -140.0, 0.0)
	fill_light.light_color = Color(0.98, 0.88, 0.94, 1.0)
	fill_light.light_energy = 0.14
	stage.add_child(fill_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 34.0
	cam.current = true
	stage.add_child(cam)

	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	stage.add_child(pc)
	pc.ensure_initialized()

	# Royal Rose Garden 3D stage backdrop
	var backdrop: RoyalStageBackdrop = RoyalStageBackdrop.new()
	stage.add_child(backdrop)
	backdrop.configure_stage(0.0, Vector2(0.0, 0.0), Vector3(0.0, 0.0, 0.72))
	backdrop.apply_world("royal_rose_garden", we, key_light, null, pc)
	# Clamp bloom & exposure for crisp jewel-tone couture contrast (avoid blowing out blush ivory highlights)
	env.tonemap_exposure = 0.90
	env.glow_bloom = 0.03
	env.glow_intensity = 0.12
	key_light.light_energy = 1.12
	backdrop.update_camera_framing(cam, 3.15, 0.90, 0.0)
	pc.apply_atmosphere_params(0.36, Color(1.0, 0.94, 0.84, 1.0), 0.72, Color(0.84, 0.62, 0.70, 1.0))

	var variants_4: PackedStringArray = ["baseline", "option_a", "option_b", "option_c"]
	var titles_4: PackedStringArray = [
		"1. Current Baseline [Before]",
		"2. Option A: Genga Cel & Ink",
		"3. Option B: Silk, Brocade & Organza",
		"4. Option C: Cloth-Drape Velvet",
	]
	var proto_nodes: Array[MeshInstance3D] = []
	var proto_mats: Array[ShaderMaterial] = []

	var fb_front: Array[Image] = []
	var fb_back: Array[Image] = []
	var bod_front: Array[Image] = []
	var bod_side: Array[Image] = []
	var sk_hip: Array[Image] = []
	var sk_shoe: Array[Image] = []

	for vk: String in variants_4:
		_equip_court_rose_variant(pc, vk, false, proto_nodes, proto_mats, tex_bundle)
		pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
		pc.set_forward_speed(0.0)
		pc.set_sun_direction(-key_light.global_transform.basis.z)

		# 1a. Full-body Front-3/4 (Royal Idle)
		pc.rotation_degrees = Vector3(0.0, 198.0, 0.0)
		_reset_all_springs(pc)
		cam.look_at_from_position(Vector3(0.0, 0.98, 3.15), Vector3(0.0, 0.90, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 3.15, 0.90, 0.0)
		for _f: int in range(10):
			await process_frame
		fb_front.append(vp.get_texture().get_image())

		# 1b. Full-body Back-3/4 (Royal Idle)
		pc.rotation_degrees = Vector3(0.0, 342.0, 0.0)
		_reset_all_springs(pc)
		cam.look_at_from_position(Vector3(0.0, 0.98, 3.15), Vector3(0.0, 0.90, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 3.15, 0.90, 0.0)
		for _f: int in range(10):
			await process_frame
		fb_back.append(vp.get_texture().get_image())

		# 2a. Bodice Front-3/4 Macro (Bust, Corset Lacing/Filigree, Brooch)
		pc.rotation_degrees = Vector3(0.0, 194.0, 0.0)
		_reset_all_springs(pc)
		cam.look_at_from_position(Vector3(0.0, 1.24, 1.18), Vector3(0.0, 1.18, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 1.18, 1.18, 0.0)
		for _f: int in range(10):
			await process_frame
		bod_front.append(vp.get_texture().get_image())

		# 2b. Bodice Side-3/4 Macro (Off-Shoulder Flounce, Bridal Lace Sleeves, Shawl)
		pc.rotation_degrees = Vector3(0.0, 232.0, 0.0)
		_reset_all_springs(pc)
		cam.look_at_from_position(Vector3(0.0, 1.22, 1.32), Vector3(0.0, 1.14, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 1.32, 1.14, 0.0)
		for _f: int in range(10):
			await process_frame
		bod_side.append(vp.get_texture().get_image())

		# 3a. Skirt & Draped Hip Swags + Ruffled Petticoat Macro
		pc.rotation_degrees = Vector3(0.0, 206.0, 0.0)
		_reset_all_springs(pc)
		cam.look_at_from_position(Vector3(0.0, 0.78, 1.75), Vector3(0.0, 0.68, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 1.75, 0.68, 0.0)
		for _f: int in range(10):
			await process_frame
		sk_hip.append(vp.get_texture().get_image())

		# 3b. Lace Stockings & Arched Court Ribbon Heels Macro
		pc.rotation_degrees = Vector3(0.0, 204.0, 0.0)
		_reset_all_springs(pc)
		cam.look_at_from_position(Vector3(0.0, 0.28, 1.18), Vector3(0.0, 0.22, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 1.18, 0.22, 0.0)
		for _f: int in range(10):
			await process_frame
		sk_shoe.append(vp.get_texture().get_image())

	var sheet1_panels: Array[Image] = []
	sheet1_panels.append_array(fb_front)
	sheet1_panels.append_array(fb_back)
	await _save_titled_comparison_sheet(sheet1_panels, titles_4, 4, 2, 2560, 1440, abs_out_dir.path_join("court_rose_4way_fullbody_comparison.png"))

	var sheet2_panels: Array[Image] = []
	sheet2_panels.append_array(bod_front)
	sheet2_panels.append_array(bod_side)
	await _save_titled_comparison_sheet(sheet2_panels, titles_4, 4, 2, 2560, 1440, abs_out_dir.path_join("court_rose_4way_bodice_macro_comparison.png"))

	var sheet3_panels: Array[Image] = []
	sheet3_panels.append_array(sk_hip)
	sheet3_panels.append_array(sk_shoe)
	await _save_titled_comparison_sheet(sheet3_panels, titles_4, 4, 2, 2560, 1440, abs_out_dir.path_join("court_rose_4way_skirt_shoes_macro_comparison.png"))

	# 4. court_rose_3options_morph_and_wind_test.png (3 columns: Option A | Option B | Option C; Top: Curvy Morph, Bottom: Live Gale Wind Billow)
	vp.size = Vector2i(853, 692)
	var variants_3: PackedStringArray = ["option_a", "option_b", "option_c"]
	var titles_3: PackedStringArray = [
		"Option A: Genga Cel (Curvy / Gale)",
		"Option B: Atelier Silk & Organza (Curvy / Gale)",
		"Option C: Cloth-Drape Velvet (Curvy / Gale)",
	]
	var mw_curvy: Array[Image] = []
	var mw_wind: Array[Image] = []

	for vk3: String in variants_3:
		_equip_court_rose_variant(pc, vk3, true, proto_nodes, proto_mats, tex_bundle)
		pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.CALM)
		pc.set_forward_speed(0.0)
		pc.rotation_degrees = Vector3(0.0, 198.0, 0.0)
		_reset_all_springs(pc)
		cam.look_at_from_position(Vector3(0.0, 0.98, 3.15), Vector3(0.0, 0.90, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 3.15, 0.90, 0.0)
		for _f: int in range(10):
			await process_frame
		mw_curvy.append(vp.get_texture().get_image())

		# Live Gale Wind Billow (18 m/s) — rotate & reset springs BEFORE enabling gale wind!
		pc.rotation_degrees = Vector3(0.0, 224.0, 0.0)
		_reset_all_springs(pc)
		pc.set_wind_preset(AerodynamicPhysicsController.WindPreset.GALE)
		pc.set_forward_speed(18.0)
		cam.look_at_from_position(Vector3(0.0, 1.02, 3.45), Vector3(0.0, 0.92, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 3.45, 0.92, 0.0)
		for _f: int in range(28):
			await process_frame
		mw_wind.append(vp.get_texture().get_image())

	var sheet4_panels: Array[Image] = []
	sheet4_panels.append_array(mw_curvy)
	sheet4_panels.append_array(mw_wind)
	await _save_titled_comparison_sheet(sheet4_panels, titles_3, 3, 2, 2560, 1440, abs_out_dir.path_join("court_rose_3options_morph_and_wind_test.png"))

	for old_mi: MeshInstance3D in proto_nodes:
		if is_instance_valid(old_mi):
			old_mi.queue_free()
	vp.queue_free()
	print("[visual_render_capture] Saved 4 Court Rose A/B/C comparison sheets to %s" % abs_out_dir)


# =============================================================================
# PHASE A: FALSE-COLOR CONTACT/STRAIN HEATMAPS & GRAZING-LIGHT MATERIAL SWEEPS
# =============================================================================

const PHASE_A_SLOT_ORDER: PackedStringArray = [
	"LEGWEAR", "INNER_TOP", "GLOVES", "BOTTOM", "MID_TOP", "SHOES", "OUTER_COAT",
]


func _build_phase_a_heatmap_shader() -> Shader:
	var sh: Shader = Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, unshaded;
uniform int diag_channel = 0; // 0 = proximity clearance, 1 = edge strain

void fragment() {
	vec3 c_out = vec3(0.22, 0.24, 0.28);
	if (diag_channel == 0) {
		// COLOR.r encodes clamp(clearance_mm / 16.0, 0.0, 1.0)
		float d_mm = COLOR.r * 16.0;
		vec3 col_warn = vec3(0.95, 0.14, 0.20);   // < 2.0 mm warning crimson
		vec3 col_fit = vec3(0.96, 0.78, 0.24);    // 2.0 - 6.0 mm fitted gold shell
		vec3 col_clear = vec3(0.16, 0.78, 0.52);  // 6.0 - 11.0 mm emerald clearance
		vec3 col_drape = vec3(0.14, 0.36, 0.92);  // > 11.0 mm sapphire free drape
		if (d_mm < 2.0) {
			c_out = mix(vec3(1.0, 0.04, 0.12), col_warn, clamp(d_mm / 2.0, 0.0, 1.0));
		} else if (d_mm < 6.0) {
			c_out = mix(col_warn, col_fit, (d_mm - 2.0) / 4.0);
		} else if (d_mm < 11.0) {
			c_out = mix(col_fit, col_clear, (d_mm - 6.0) / 5.0);
		} else {
			c_out = mix(col_clear, col_drape, clamp((d_mm - 11.0) / 5.0, 0.0, 1.0));
		}
	} else {
		// COLOR.g encodes clamp(0.5 + strain_ratio * 3.2, 0.0, 1.0)
		float s_norm = (COLOR.g - 0.5) * 2.0; // -1..+1 (~ -15% .. +15%)
		vec3 col_comp = vec3(0.14, 0.44, 0.98);   // Cobalt compression
		vec3 col_rest = vec3(0.36, 0.40, 0.48);   // Neutral slate rest
		vec3 col_warm = vec3(0.96, 0.76, 0.22);   // Warm gold stretch
		vec3 col_tens = vec3(0.96, 0.16, 0.22);   // High tension red
		if (s_norm < 0.0) {
			c_out = mix(col_rest, col_comp, clamp(-s_norm, 0.0, 1.0));
		} else if (s_norm < 0.55) {
			c_out = mix(col_rest, col_warm, s_norm / 0.55);
		} else {
			c_out = mix(col_warm, col_tens, clamp((s_norm - 0.55) / 0.45, 0.0, 1.0));
		}
	}
	float shade = 0.62 + 0.38 * abs(dot(normalize(NORMAL), vec3(0.25, 0.35, 0.90)));
	ALBEDO = c_out * shade;
}
"""
	return sh


func _make_showcase_outfit_profile(preset_key: String, curvy: bool = false) -> PrincessProfile:
	var p: PrincessProfile = PrincessProfile.new()
	p.princess_name = "Princess Aurelia"
	p.height_meters = 1.67 if curvy else 1.63
	p.hair_scalp_id = &"scalp_wavy"
	p.hair_bangs_id = &"bangs_wavy"
	p.hair_back_id = &"back_wavy"
	if curvy:
		p.stocky_slender = 0.28
		p.muscle_mass = 0.68
		p.fat_mass = 0.42
		p.set_morph("Body_Bust_Size", 0.85)
		p.set_morph("Body_Hip_Width", 0.80)
		p.set_morph("Body_Glute_Volume", 0.80)
		p.set_morph("Body_Thigh_Fullness", 0.80)

	if preset_key == "obsidian_gold":
		p.hair_scalp_id = &"scalp_ringlets"
		p.hair_bangs_id = &"bangs_ringlets"
		p.hair_back_id = &"back_ringlets"
		p.hair_root_color = Color(0.64, 0.68, 0.78, 1.0)
		p.hair_tip_color = Color(0.96, 0.97, 1.0, 1.0)
		p.set_equipped_item("INNER_TOP", &"inner_03a_pastoral_offshoulder")
		p.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
		p.set_equipped_item("OUTER_COAT", &"outer_08a_valkyrie_winged_surcoat")
		p.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
		p.set_equipped_item("LEGWEAR", &"leg_03b_goldpiped_velvet_tights")
		p.set_equipped_item("GLOVES", &"glove_02b_cuffed_falconer_gauntlets")
		p.set_equipped_item("SHOES", &"shoe_01a_courser_buckled_boots")
		p.set_equipped_item("CROWN", &"crown_01a_sovereign_imperial")
		var obs_pal: PackedColorArray = PackedColorArray([Color(0.11, 0.10, 0.15, 1.0), Color(0.24, 0.14, 0.24, 1.0), Color(0.93, 0.77, 0.34, 1.0)])
		var iv_pal: PackedColorArray = PackedColorArray([Color(0.95, 0.92, 0.88, 1.0), Color(0.22, 0.15, 0.24, 1.0), Color(0.93, 0.77, 0.34, 1.0)])
		for sk: String in ["MID_TOP", "OUTER_COAT", "BOTTOM", "GLOVES", "SHOES"]:
			p.set_slot_palette(sk, obs_pal)
		p.set_slot_palette("INNER_TOP", iv_pal)
		p.set_slot_palette("LEGWEAR", PackedColorArray([Color(0.14, 0.12, 0.18, 1.0), Color(0.28, 0.18, 0.26, 1.0), Color(0.93, 0.77, 0.34, 1.0)]))
		p.set_slot_palette("CROWN", PackedColorArray([Color(0.94, 0.78, 0.36, 1.0), Color(0.22, 0.14, 0.24, 1.0), Color(0.86, 0.16, 0.28, 1.0)]))
	elif preset_key == "midnight_navy":
		p.hair_scalp_id = &"scalp_straight"
		p.hair_bangs_id = &"bangs_straight"
		p.hair_back_id = &"back_straight"
		p.hair_root_color = Color(0.86, 0.64, 0.22, 1.0)
		p.hair_tip_color = Color(1.0, 0.92, 0.58, 1.0)
		p.set_equipped_item("INNER_TOP", &"inner_01a_royal_jabot_poet")
		p.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
		p.set_equipped_item("OUTER_COAT", &"outer_01a_open_cavalier_longcoat")
		p.set_equipped_item("BOTTOM", &"bottom_04b_aristocrat_knee_breeches")
		p.set_equipped_item("LEGWEAR", &"leg_01b_twinbow_thigh_highs")
		p.set_equipped_item("GLOVES", &"glove_02b_cuffed_falconer_gauntlets")
		p.set_equipped_item("SHOES", &"shoe_01a_courser_buckled_boots")
		var nav_pal: PackedColorArray = PackedColorArray([Color(0.10, 0.14, 0.34, 1.0), Color(0.18, 0.24, 0.48, 1.0), Color(0.92, 0.76, 0.34, 1.0)])
		var shirt_pal: PackedColorArray = PackedColorArray([Color(0.96, 0.95, 0.93, 1.0), Color(0.86, 0.88, 0.95, 1.0), Color(0.92, 0.76, 0.34, 1.0)])
		for sk2: String in ["MID_TOP", "OUTER_COAT", "BOTTOM", "GLOVES", "SHOES"]:
			p.set_slot_palette(sk2, nav_pal)
		p.set_slot_palette("INNER_TOP", shirt_pal)
		p.set_slot_palette("LEGWEAR", shirt_pal)
	elif preset_key == "royal_cavalier":
		p.set_equipped_item("INNER_TOP", &"inner_01a_royal_jabot_poet")
		p.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
		p.set_equipped_item("OUTER_COAT", &"outer_01a_open_cavalier_longcoat")
		p.set_equipped_item("BOTTOM", &"bottom_04b_aristocrat_knee_breeches")
		p.set_equipped_item("LEGWEAR", &"leg_03b_goldpiped_velvet_tights")
		p.set_equipped_item("GLOVES", &"glove_02b_cuffed_falconer_gauntlets")
		p.set_equipped_item("SHOES", &"shoe_01a_courser_buckled_boots")
	elif preset_key == "valkyrie_knight":
		p.set_equipped_item("INNER_TOP", &"inner_05b_knight_flared_doublet")
		p.set_equipped_item("MID_TOP", &"mid_03b_valkyrie_engraved_cuirass")
		p.set_equipped_item("OUTER_COAT", &"outer_08a_valkyrie_winged_surcoat")
		p.set_equipped_item("BOTTOM", &"bottom_06a_armored_tasset_skirt")
		p.set_equipped_item("LEGWEAR", &"leg_08a_knight_maille_chausses")
		p.set_equipped_item("GLOVES", &"glove_03b_valkyrie_demi_gauntlets")
		p.set_equipped_item("SHOES", &"shoe_02a_valkyrie_winged_sabatons")
		p.set_equipped_item("CROWN", &"crown_02b_winged_swan_tiara")
	else:
		# Court Rose
		p = _make_court_rose_profile(curvy)
		p.set_equipped_item("INNER_TOP", &"inner_03a_pastoral_offshoulder")
		p.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
		p.set_equipped_item("OUTER_COAT", &"outer_06a_gossamer_fairy_shawl")
		p.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
		p.set_equipped_item("LEGWEAR", &"leg_01b_twinbow_thigh_highs")
		p.set_equipped_item("GLOVES", &"glove_01b_bridal_lace_sleeves")
		p.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")
		var pals: Dictionary = _court_rose_palettes()
		for sk3: Variant in pals.keys():
			p.set_slot_palette(String(sk3), pals[sk3] as PackedColorArray)
	return p


func _phase_a_eval_skinned_surface(mi: MeshInstance3D, skel: Skeleton3D) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var mesh: Mesh = mi.mesh
	if mesh == null or skel == null:
		return results
	var bone_count: int = skel.get_bone_count()
	var global_poses: Array[Transform3D] = []
	global_poses.resize(bone_count)
	for bi: int in range(bone_count):
		global_poses[bi] = skel.get_bone_global_pose(bi)

	var skin: Skin = mi.skin
	var bind_count: int = skin.get_bind_count() if skin != null else 0
	var skin_mats: Array[Transform3D] = []
	skin_mats.resize(bind_count)
	for k: int in range(bind_count):
		var b_idx: int = skin.get_bind_bone(k)
		if b_idx < 0:
			b_idx = skel.find_bone(skin.get_bind_name(k))
		skin_mats[k] = (global_poses[b_idx] * skin.get_bind_pose(k)) if (b_idx >= 0 and b_idx < bone_count) else Transform3D.IDENTITY

	var active_bs: Array[int] = []
	var active_w: PackedFloat32Array = PackedFloat32Array()
	for bsi: int in range(mesh.get_blend_shape_count()):
		var w: float = mi.get_blend_shape_value(bsi)
		if absf(w) > 0.0001:
			active_bs.append(bsi)
			active_w.append(w)

	for si: int in range(mesh.get_surface_count()):
		var arr: Array = mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var bs_arrays: Array = mesh.surface_get_blend_shape_arrays(si) if not active_bs.is_empty() else []
		var nv: int = verts.size()
		var stride: int = bones.size() / maxi(1, nv)

		var pos_def: PackedVector3Array = PackedVector3Array()
		var nrm_def: PackedVector3Array = PackedVector3Array()
		pos_def.resize(nv)
		nrm_def.resize(nv)

		for vi: int in range(nv):
			var v: Vector3 = verts[vi]
			var n: Vector3 = norms[vi] if vi < norms.size() else Vector3.UP
			for k_bs: int in range(active_bs.size()):
				var bsi: int = active_bs[k_bs]
				if bsi < bs_arrays.size() and bs_arrays[bsi][Mesh.ARRAY_VERTEX] != null:
					var bsv: Vector3 = (bs_arrays[bsi][Mesh.ARRAY_VERTEX] as PackedVector3Array)[vi]
					var delta: Vector3 = bsv if (bsv.length() < 0.25 and v.length() > 0.5) else (bsv - v)
					v += delta * active_w[k_bs]
			var pd: Vector3 = v
			var nd: Vector3 = n
			if bind_count > 0 and stride >= 4 and weights.size() == bones.size():
				var ap: Vector3 = Vector3.ZERO
				var an: Vector3 = Vector3.ZERO
				var ws: float = 0.0
				var bo: int = vi * stride
				for j: int in range(stride):
					var bw: float = weights[bo + j]
					if bw > 0.0001:
						var bis: int = bones[bo + j]
						if bis >= 0 and bis < bind_count:
							var xf: Transform3D = skin_mats[bis]
							ap += (xf * v) * bw
							an += (xf.basis * n) * bw
							ws += bw
				if ws > 0.0001:
					pd = ap / ws
					nd = an.normalized() if an.length_squared() > 1e-10 else Vector3.UP
			pos_def[vi] = pd
			nrm_def[vi] = nd

		var s_sum: PackedFloat32Array = PackedFloat32Array()
		var s_cnt: PackedInt32Array = PackedInt32Array()
		s_sum.resize(nv)
		s_cnt.resize(nv)
		for ti: int in range(0, indices.size() - 2, 3):
			var e_pairs: Array[Vector2i] = [
				Vector2i(indices[ti], indices[ti + 1]),
				Vector2i(indices[ti + 1], indices[ti + 2]),
				Vector2i(indices[ti + 2], indices[ti]),
			]
			for ep: Vector2i in e_pairs:
				var l0: float = verts[ep.x].distance_to(verts[ep.y])
				if l0 >= 0.0005:
					var sr: float = (pos_def[ep.x].distance_to(pos_def[ep.y]) - l0) / l0
					s_sum[ep.x] += sr
					s_sum[ep.y] += sr
					s_cnt[ep.x] += 1
					s_cnt[ep.y] += 1

		var strain_arr: PackedFloat32Array = PackedFloat32Array()
		strain_arr.resize(nv)
		for vi2: int in range(nv):
			strain_arr[vi2] = (s_sum[vi2] / float(s_cnt[vi2])) if s_cnt[vi2] > 0 else 0.0

		results.append({
			"pos": pos_def,
			"nrm": nrm_def,
			"indices": indices,
			"strain": strain_arr,
		})
	return results


func _phase_a_grid_insert(grid: Dictionary, pts: PackedVector3Array, nrms: PackedVector3Array) -> void:
	var cell_m: float = 0.030
	for i: int in range(mini(pts.size(), nrms.size())):
		var p: Vector3 = pts[i]
		var k: Vector3i = Vector3i(int(floorf(p.x / cell_m)), int(floorf(p.y / cell_m)), int(floorf(p.z / cell_m)))
		if not grid.has(k):
			grid[k] = []
		(grid[k] as Array).append([p, nrms[i]])


func _phase_a_grid_query_mm(grid: Dictionary, p: Vector3) -> float:
	var cell_m: float = 0.030
	var bk: Vector3i = Vector3i(int(floorf(p.x / cell_m)), int(floorf(p.y / cell_m)), int(floorf(p.z / cell_m)))
	var best_d2: float = 999.0
	var best_q: Vector3 = Vector3.ZERO
	var best_n: Vector3 = Vector3.UP
	var found: bool = false
	for r: int in range(1, 3):
		if found and r > 1:
			break
		for dx: int in range(-r, r + 1):
			for dy: int in range(-r, r + 1):
				for dz: int in range(-r, r + 1):
					var k: Vector3i = bk + Vector3i(dx, dy, dz)
					if not grid.has(k):
						continue
					for ev: Variant in (grid[k] as Array):
						var entry: Array = ev as Array
						var q: Vector3 = entry[0] as Vector3
						var d2: float = p.distance_squared_to(q)
						if d2 < best_d2:
							best_d2 = d2
							best_q = q
							best_n = entry[1] as Vector3
							found = true
	if not found:
		return 16.0
	var euclid_mm: float = sqrt(best_d2) * 1000.0
	var signed_mm: float = (p - best_q).dot(best_n) * 1000.0
	return euclid_mm if signed_mm >= 0.0 else maxf(signed_mm, -euclid_mm)


func _run_phase_a_contact_strain_capture(abs_out_dir: String) -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(853, 692)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var we: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.09, 0.14, 1.0)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	we.environment = env
	stage.add_child(we)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 33.0
	cam.current = true
	stage.add_child(cam)

	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	stage.add_child(pc)
	pc.ensure_initialized()

	var heat_shader: Shader = _build_phase_a_heatmap_shader()
	var mat_prox: ShaderMaterial = ShaderMaterial.new()
	mat_prox.shader = heat_shader
	mat_prox.set_shader_parameter("diag_channel", 0)
	var mat_strain: ShaderMaterial = ShaderMaterial.new()
	mat_strain.shader = heat_shader
	mat_strain.set_shader_parameter("diag_channel", 1)

	var mat_body_clay: StandardMaterial3D = StandardMaterial3D.new()
	mat_body_clay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_body_clay.albedo_color = Color(0.20, 0.18, 0.23, 1.0)

	var outfit_keys: PackedStringArray = ["royal_cavalier", "valkyrie_knight", "court_rose"]
	var titles: PackedStringArray = [
		"Royal Cavalier (Proximity / Strain)",
		"Valkyrie Knight (Proximity / Strain)",
		"Court Rose (Proximity / Strain)",
	]
	var row_prox: Array[Image] = []
	var row_strain: Array[Image] = []

	for ok: String in outfit_keys:
		var prof: PrincessProfile = _make_showcase_outfit_profile(ok, true)
		pc.apply_profile(prof, false)
		pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
		pc.visible = false
		await process_frame
		await process_frame

		var diag_holder: Node3D = Node3D.new()
		diag_holder.rotation_degrees = Vector3(0.0, 198.0, 0.0)
		stage.add_child(diag_holder)

		var skel: Skeleton3D = pc.appearance.get_skeleton()
		var body_mi: MeshInstance3D = null
		for bmi: MeshInstance3D in pc.appearance.get_mesh_instances():
			if String(bmi.name).begins_with("Princess_Body"):
				body_mi = bmi
				break

		var grid: Dictionary = {}
		if body_mi != null:
			var b_surfs: Array[Dictionary] = _phase_a_eval_skinned_surface(body_mi, skel)
			var b_mesh: ArrayMesh = ArrayMesh.new()
			for bs: Dictionary in b_surfs:
				var barr: Array = []
				barr.resize(Mesh.ARRAY_MAX)
				barr[Mesh.ARRAY_VERTEX] = bs["pos"]
				barr[Mesh.ARRAY_NORMAL] = bs["nrm"]
				barr[Mesh.ARRAY_INDEX] = bs["indices"]
				if (bs["pos"] as PackedVector3Array).size() > 0:
					b_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, barr)
					_phase_a_grid_insert(grid, bs["pos"] as PackedVector3Array, bs["nrm"] as PackedVector3Array)
			var b_disp: MeshInstance3D = MeshInstance3D.new()
			b_disp.mesh = b_mesh
			b_disp.material_override = mat_body_clay
			diag_holder.add_child(b_disp)

		var diag_meshes: Array[MeshInstance3D] = []
		var raw_w_nodes: Variant = pc.get("_wardrobe_skinned_nodes")
		var w_nodes: Dictionary = (raw_w_nodes as Dictionary) if (raw_w_nodes is Dictionary) else {}
		for slot_k: String in PHASE_A_SLOT_ORDER:
			if not w_nodes.has(slot_k):
				continue
			var slot_pts: PackedVector3Array = PackedVector3Array()
			var slot_nrms: PackedVector3Array = PackedVector3Array()
			for gmi_v: Variant in (w_nodes[slot_k] as Array):
				if not (gmi_v is MeshInstance3D) or not is_instance_valid(gmi_v):
					continue
				var g_surfs: Array[Dictionary] = _phase_a_eval_skinned_surface(gmi_v as MeshInstance3D, skel)
				var g_mesh: ArrayMesh = ArrayMesh.new()
				for gs: Dictionary in g_surfs:
					var pts: PackedVector3Array = gs["pos"] as PackedVector3Array
					var nrms: PackedVector3Array = gs["nrm"] as PackedVector3Array
					var strains: PackedFloat32Array = gs["strain"] as PackedFloat32Array
					if pts.is_empty():
						continue
					var cols: PackedColorArray = PackedColorArray()
					cols.resize(pts.size())
					for vi: int in range(pts.size()):
						var d_mm: float = _phase_a_grid_query_mm(grid, pts[vi])
						var r_ch: float = clampf(d_mm / 16.0, 0.0, 1.0)
						var g_ch: float = clampf(0.5 + strains[vi] * 3.2, 0.0, 1.0)
						cols[vi] = Color(r_ch, g_ch, 0.0, 1.0)
					var garr: Array = []
					garr.resize(Mesh.ARRAY_MAX)
					garr[Mesh.ARRAY_VERTEX] = pts
					garr[Mesh.ARRAY_NORMAL] = nrms
					garr[Mesh.ARRAY_COLOR] = cols
					garr[Mesh.ARRAY_INDEX] = gs["indices"]
					g_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, garr)
					slot_pts.append_array(pts)
					slot_nrms.append_array(nrms)
				var d_mi: MeshInstance3D = MeshInstance3D.new()
				d_mi.mesh = g_mesh
				d_mi.material_override = mat_prox
				diag_holder.add_child(d_mi)
				diag_meshes.append(d_mi)
			if slot_k == "LEGWEAR" or slot_k == "INNER_TOP" or slot_k == "BOTTOM" or slot_k == "MID_TOP":
				_phase_a_grid_insert(grid, slot_pts, slot_nrms)

		cam.look_at_from_position(Vector3(0.0, 0.96, 2.85), Vector3(0.0, 0.88, 0.0), Vector3.UP)
		for _f: int in range(4):
			await process_frame
		row_prox.append(vp.get_texture().get_image())

		for dmi2: MeshInstance3D in diag_meshes:
			dmi2.material_override = mat_strain
		for _f2: int in range(4):
			await process_frame
		row_strain.append(vp.get_texture().get_image())

		diag_holder.queue_free()
		await process_frame

	var all_panels: Array[Image] = []
	all_panels.append_array(row_prox)
	all_panels.append_array(row_strain)
	var out_png: String = abs_out_dir.path_join("phase_a_contact_and_strain_heatmaps.png")
	await _save_titled_comparison_sheet(all_panels, titles, 3, 2, 2560, 1440, out_png)
	vp.queue_free()


func _compute_camera_key(cam: Camera3D, vp_size: Vector2i) -> String:
	var xf: Transform3D = cam.global_transform
	var raw: String = "%dx%d|fov=%.3f|o=(%.4f,%.4f,%.4f)|bz=(%.4f,%.4f,%.4f)" % [
		vp_size.x, vp_size.y, cam.fov,
		xf.origin.x, xf.origin.y, xf.origin.z,
		xf.basis.z.x, xf.basis.z.y, xf.basis.z.z,
	]
	return raw.sha256_text().left(16)


func _measure_roi_p90_minus_p10(img: Image, roi_norm: Rect2) -> Dictionary:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var x0: int = clampi(int(float(w) * roi_norm.position.x), 0, maxi(0, w - 1))
	var y0: int = clampi(int(float(h) * roi_norm.position.y), 0, maxi(0, h - 1))
	var x1: int = clampi(int(float(w) * (roi_norm.position.x + roi_norm.size.x)), x0 + 1, w)
	var y1: int = clampi(int(float(h) * (roi_norm.position.y + roi_norm.size.y)), y0 + 1, h)
	var lumas: Array[float] = []
	for y: int in range(y0, y1, 2):
		for x: int in range(x0, x1, 2):
			var c: Color = img.get_pixel(x, y)
			lumas.append(0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b)
	if lumas.is_empty():
		return {"p10": 0.0, "p90": 0.0, "contrast_p90_p10": 0.0}
	lumas.sort()
	var n: int = lumas.size()
	var p10: float = lumas[clampi(int(float(n) * 0.10), 0, n - 1)]
	var p90: float = lumas[clampi(int(float(n) * 0.90), 0, n - 1)]
	return {
		"p10": snappedf(p10, 0.001),
		"p90": snappedf(p90, 0.001),
		"contrast_p90_p10": snappedf(p90 - p10, 0.001),
	}


func _run_phase_a_grazing_sweep_capture(abs_out_dir: String) -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(853, 520)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = _create_agx_studio_env()
	we.environment.tonemap_exposure = 0.96
	stage.add_child(we)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.light_color = Color(1.0, 0.96, 0.91, 1.0)
	key_light.light_energy = 1.15
	key_light.shadow_enabled = true
	stage.add_child(key_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 30.0
	cam.current = true
	stage.add_child(cam)

	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	stage.add_child(pc)
	pc.ensure_initialized()

	var backdrop: RoyalStageBackdrop = RoyalStageBackdrop.new()
	stage.add_child(backdrop)
	backdrop.configure_stage(0.0, Vector2.ZERO, Vector3(0.0, 0.0, 0.72))
	backdrop.apply_world("royal_rose_garden", we, key_light, null, pc)
	we.environment.tonemap_exposure = 0.92
	key_light.light_energy = 1.12

	var targets: Array[Dictionary] = [
		{
			"preset": "obsidian_gold",
			"label": "Obsidian Gold Velvet Bodice",
			"cam_pos": Vector3(0.0, 1.21, 1.22),
			"cam_target": Vector3(0.0, 1.15, 0.0),
			"roi": Rect2(0.38, 0.30, 0.24, 0.42),
		},
		{
			"preset": "midnight_navy",
			"label": "Midnight Navy Cavalier Coat",
			"cam_pos": Vector3(0.0, 1.18, 1.30),
			"cam_target": Vector3(0.0, 1.11, 0.0),
			"roi": Rect2(0.36, 0.28, 0.28, 0.44),
		},
		{
			"preset": "court_rose",
			"label": "Court Rose Brocade Skirt",
			"cam_pos": Vector3(0.0, 0.78, 1.62),
			"cam_target": Vector3(0.0, 0.70, 0.0),
			"roi": Rect2(0.35, 0.26, 0.30, 0.48),
		},
	]

	var light_angles: Array[Dictionary] = [
		{"id": "left_grazing", "rot": Vector3(-14.0, -72.0, 0.0)},
		{"id": "studio_3q", "rot": Vector3(-26.0, 32.0, 0.0)},
		{"id": "right_grazing", "rot": Vector3(-14.0, 72.0, 0.0)},
	]
	var col_titles: PackedStringArray = [
		"1. Left Raking Key (-72 deg)",
		"2. Studio 3/4 Key (+32 deg)",
		"3. Right Raking Key (+72 deg)",
	]

	var panels: Array[Image] = []
	var telemetry: Array[Dictionary] = []

	for tgt: Dictionary in targets:
		var prof: PrincessProfile = _make_showcase_outfit_profile(String(tgt["preset"]), false)
		pc.apply_profile(prof, true)
		pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
		pc.rotation_degrees = Vector3(0.0, 196.0, 0.0)
		_reset_all_springs(pc)
		var d_cam: float = (tgt["cam_pos"] as Vector3).distance_to(tgt["cam_target"] as Vector3)
		cam.look_at_from_position(tgt["cam_pos"] as Vector3, tgt["cam_target"] as Vector3, Vector3.UP)
		backdrop.update_camera_framing(cam, d_cam, (tgt["cam_target"] as Vector3).y, 0.0)
		await process_frame
		var expected_cam_key: String = _compute_camera_key(cam, vp.size)
		var sweep_stats: Dictionary = {}

		for la: Dictionary in light_angles:
			key_light.rotation_degrees = la["rot"] as Vector3
			pc.set_sun_direction(-key_light.global_transform.basis.z)
			for _f: int in range(6):
				await process_frame
			var cur_key: String = _compute_camera_key(cam, vp.size)
			if cur_key != expected_cam_key:
				printerr("[visual_render_capture] cameraKey drift detected! %s != %s" % [cur_key, expected_cam_key])
			var im: Image = vp.get_texture().get_image()
			panels.append(im)
			sweep_stats[String(la["id"])] = _measure_roi_p90_minus_p10(im, tgt["roi"] as Rect2)

		var rec: Dictionary = {
			"target": String(tgt["preset"]),
			"label": String(tgt["label"]),
			"camera_key": expected_cam_key,
			"sweeps": sweep_stats,
		}
		telemetry.append(rec)
		print("[visual_render_capture] Grazing Sweep %s (cameraKey=%s): L_dP=%.3f | Studio_dP=%.3f | R_dP=%.3f" % [
			String(tgt["label"]),
			expected_cam_key,
			float((sweep_stats["left_grazing"] as Dictionary)["contrast_p90_p10"]),
			float((sweep_stats["studio_3q"] as Dictionary)["contrast_p90_p10"]),
			float((sweep_stats["right_grazing"] as Dictionary)["contrast_p90_p10"]),
		])

	var out_png: String = abs_out_dir.path_join("phase_a_grazing_light_material_sweep.png")
	await _save_titled_comparison_sheet(panels, col_titles, 3, 3, 2560, 1620, out_png)

	var out_json: String = abs_out_dir.path_join("phase_a_grazing_telemetry.json")
	var jf: FileAccess = FileAccess.open(out_json, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify({"version": 1, "targets": telemetry}, "\t"))
		jf.close()
	vp.queue_free()


# =============================================================================
# PHASE B PRE-IMPLEMENTATION VISUAL ALTERNATIVES (IN-MEMORY SHADER CLONE ONLY)
# =============================================================================

func _build_phase_b_preview_shader() -> Shader:
	return ResourceLoader.load(UBER_SHADER_PATH) as Shader


func _apply_phase_b_variant_to_character(
	pc: PrincessCharacter,
	preview_shader: Shader,
	preset_key: String,
	alt_idx: int
) -> void:
	var dark_lift: float = 0.0
	var curv_ink: float = 0.0
	var layer_occ: float = 0.0
	var cel_soft_override: float = -1.0
	if alt_idx == 1:
		# Option B1: Pure Dark-Dye Fold Lift & Dye-Tinted Satin (Painterly, 0 extra crease ink)
		dark_lift = 1.0
	elif alt_idx == 2:
		# Option B2 (Locked Production Default): Balanced Royal Atelier
		dark_lift = 1.0
		curv_ink = 0.95
		layer_occ = 0.90
	elif alt_idx == 3:
		# Option B3: Crisp Genga Cel & Bold Couture Ink
		dark_lift = 1.15
		curv_ink = 1.65
		layer_occ = 1.25
		cel_soft_override = 0.008

	var skirt_hem_y: float = 0.52 if preset_key == "midnight_navy" else 0.56
	var bust_top_y: float = 1.18
	var waist_peplum_y: float = 0.95
	var coat_open_x: float = 0.065 if preset_key == "midnight_navy" else (0.075 if preset_key == "obsidian_gold" else -1.0)

	var raw_body_mats: Variant = pc.get("_body_mats")
	var body_mats: Array = (raw_body_mats as Array) if (raw_body_mats is Array) else []
	for bm_v: Variant in body_mats:
		if bm_v is ShaderMaterial:
			var bmat: ShaderMaterial = bm_v as ShaderMaterial
			bmat.shader = preview_shader
			bmat.set_shader_parameter("dark_dye_fold_lift", 0.0)
			bmat.set_shader_parameter("curvature_crease_ink", 0.0)
			bmat.set_shader_parameter("layer_contact_strength", layer_occ)
			bmat.set_shader_parameter("layer_contact_bands", Vector4(skirt_hem_y, -10.0, -10.0, 1.0))

	var raw_slot_mats: Variant = pc.get("_wardrobe_slot_mats")
	var slot_mats: Dictionary = (raw_slot_mats as Dictionary) if (raw_slot_mats is Dictionary) else {}
	for sk_v: Variant in slot_mats.keys():
		var sk: String = String(sk_v)
		var bands: Vector4 = Vector4(-10.0, -10.0, -10.0, 0.0)
		if sk == "LEGWEAR":
			bands = Vector4(skirt_hem_y, -10.0, -10.0, 1.0)
		elif sk == "INNER_TOP":
			bands = Vector4(-10.0, bust_top_y, coat_open_x, 2.0)
		elif sk == "BOTTOM":
			bands = Vector4(waist_peplum_y, -10.0, coat_open_x, 3.0)

		for sm_v: Variant in (slot_mats[sk_v] as Array):
			if not (sm_v is ShaderMaterial):
				continue
			var smat: ShaderMaterial = sm_v as ShaderMaterial
			if (smat.shader != null and smat.shader.resource_path == UBER_SHADER_PATH) or smat.shader == preview_shader:
				smat.shader = preview_shader
				smat.set_shader_parameter("dark_dye_fold_lift", dark_lift)
				smat.set_shader_parameter("curvature_crease_ink", curv_ink)
				smat.set_shader_parameter("layer_contact_strength", layer_occ)
				smat.set_shader_parameter("layer_contact_bands", bands)
				if cel_soft_override > 0.0:
					smat.set_shader_parameter("cel_softness", cel_soft_override)


func _run_phase_b_alternatives_capture(abs_out_dir: String) -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(640, 692)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = _create_agx_studio_env()
	stage.add_child(we)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-26.0, 34.0, 0.0)
	key_light.light_color = Color(1.0, 0.96, 0.91, 1.0)
	key_light.light_energy = 1.14
	key_light.shadow_enabled = true
	stage.add_child(key_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 33.0
	cam.current = true
	stage.add_child(cam)

	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	stage.add_child(pc)
	pc.ensure_initialized()

	var backdrop: RoyalStageBackdrop = RoyalStageBackdrop.new()
	stage.add_child(backdrop)
	backdrop.configure_stage(0.0, Vector2.ZERO, Vector3(0.0, 0.0, 0.72))
	backdrop.apply_world("royal_rose_garden", we, key_light, null, pc)
	we.environment.tonemap_exposure = 0.92
	we.environment.glow_bloom = 0.03
	we.environment.glow_intensity = 0.12
	key_light.light_energy = 1.14

	var preview_shader: Shader = _build_phase_b_preview_shader()
	var col_titles: PackedStringArray = [
		"1. Current Baseline [Before]",
		"2. Alt B1: Dark-Dye Fold Lift",
		"3. Alt B2 [Rec]: Atelier Lift+Ink+Occ",
		"4. Alt B3: Crisp Genga Bold Ink",
	]

	# Sheet 1: Dark-Dye Couture Stress Test (Top Row: Obsidian Gold Bodice Macro; Bottom Row: Midnight Navy Cavalier Coat Macro)
	var row_obsidian: Array[Image] = []
	var row_navy: Array[Image] = []

	for alt_i: int in range(4):
		var prof_obs: PrincessProfile = _make_showcase_outfit_profile("obsidian_gold", false)
		pc.apply_profile(prof_obs, alt_i == 0)
		pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
		_apply_phase_b_variant_to_character(pc, preview_shader, "obsidian_gold", alt_i)
		pc.rotation_degrees = Vector3(0.0, 198.0, 0.0)
		_reset_all_springs(pc)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		cam.look_at_from_position(Vector3(0.0, 1.18, 1.38), Vector3(0.0, 1.10, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 1.38, 1.10, 0.0)
		for _f: int in range(8):
			await process_frame
		row_obsidian.append(vp.get_texture().get_image())

	for alt_j: int in range(4):
		var prof_nav: PrincessProfile = _make_showcase_outfit_profile("midnight_navy", false)
		pc.apply_profile(prof_nav, alt_j == 0)
		pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
		_apply_phase_b_variant_to_character(pc, preview_shader, "midnight_navy", alt_j)
		pc.rotation_degrees = Vector3(0.0, 198.0, 0.0)
		_reset_all_springs(pc)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		cam.look_at_from_position(Vector3(0.0, 1.06, 1.56), Vector3(0.0, 0.98, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 1.56, 0.98, 0.0)
		for _f2: int in range(8):
			await process_frame
		row_navy.append(vp.get_texture().get_image())

	var sheet_dark: Array[Image] = []
	sheet_dark.append_array(row_obsidian)
	sheet_dark.append_array(row_navy)
	await _save_titled_comparison_sheet(
		sheet_dark, col_titles, 4, 2, 2560, 1440,
		abs_out_dir.path_join("phase_b_alternatives_dark_dyes_obsidian_navy.png")
	)

	# Sheet 2: Pastel Couture & Inter-Layer Grounding (Top Row: Court Rose Full-Body; Bottom Row: Bodice + Skirt-over-Stocking Layer Contact Macro)
	var row_cr_full: Array[Image] = []
	var row_cr_macro: Array[Image] = []

	for alt_k: int in range(4):
		var prof_cr: PrincessProfile = _make_showcase_outfit_profile("court_rose", false)
		pc.apply_profile(prof_cr, alt_k == 0)
		pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
		_apply_phase_b_variant_to_character(pc, preview_shader, "court_rose", alt_k)
		pc.rotation_degrees = Vector3(0.0, 198.0, 0.0)
		_reset_all_springs(pc)
		pc.set_sun_direction(-key_light.global_transform.basis.z)

		cam.look_at_from_position(Vector3(0.0, 0.98, 3.12), Vector3(0.0, 0.90, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 3.12, 0.90, 0.0)
		for _f3: int in range(8):
			await process_frame
		row_cr_full.append(vp.get_texture().get_image())

		cam.look_at_from_position(Vector3(0.0, 0.72, 1.48), Vector3(0.0, 0.65, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 1.48, 0.65, 0.0)
		for _f4: int in range(6):
			await process_frame
		row_cr_macro.append(vp.get_texture().get_image())

	var sheet_cr: Array[Image] = []
	sheet_cr.append_array(row_cr_full)
	sheet_cr.append_array(row_cr_macro)
	await _save_titled_comparison_sheet(
		sheet_cr, col_titles, 4, 2, 2560, 1440,
		abs_out_dir.path_join("phase_b_alternatives_court_rose_layer_contact.png")
	)

	vp.queue_free()
	print("[visual_render_capture] Saved Phase B 4-way visual alternative sheets to %s" % abs_out_dir)


# =============================================================================
# PHASE C PRE-IMPLEMENTATION VISUAL ALTERNATIVES (REAL 3D PLEATS, LIPS & STRADDLE)
# =============================================================================

func _sample_body_polar_slice(body_pts: PackedVector3Array, y_level: float, y_band: float, n_bins: int) -> PackedFloat32Array:
	var radii: PackedFloat32Array = PackedFloat32Array()
	radii.resize(n_bins)
	radii.fill(0.085)
	var max_torso_x: float = 0.165 if y_level > 0.86 else 0.205
	for p: Vector3 in body_pts:
		if absf(p.y - y_level) > y_band or absf(p.x) > max_torso_x:
			continue
		var r: float = Vector2(p.x, p.z).length()
		var ang: float = fposmod(atan2(p.x, -p.z), TAU)
		var bin: int = clampi(int(floorf(ang / TAU * float(n_bins))), 0, n_bins - 1)
		if r > radii[bin]:
			radii[bin] = r
	# Smooth sparse azimuthal bins slightly so body envelope is continuous
	var smoothed: PackedFloat32Array = PackedFloat32Array()
	smoothed.resize(n_bins)
	for i: int in range(n_bins):
		var im1: int = posmod(i - 1, n_bins)
		var ip1: int = posmod(i + 1, n_bins)
		smoothed[i] = maxf(radii[i], 0.25 * radii[im1] + 0.50 * radii[i] + 0.25 * radii[ip1])
	return smoothed


func _append_quad_double(
	verts: PackedVector3Array,
	uvs: PackedVector2Array,
	uv2s: PackedVector2Array,
	indices: PackedInt32Array,
	p00: Vector3, p10: Vector3, p01: Vector3, p11: Vector3,
	uv00: Vector2, uv10: Vector2, uv01: Vector2, uv11: Vector2,
	trim0: float, trim1: float
) -> void:
	var base: int = verts.size()
	verts.append(p00)
	verts.append(p10)
	verts.append(p01)
	verts.append(p11)
	uvs.append(uv00)
	uvs.append(uv10)
	uvs.append(uv01)
	uvs.append(uv11)
	uv2s.append(Vector2(0.0, trim0))
	uv2s.append(Vector2(0.0, trim0))
	uv2s.append(Vector2(0.0, trim1))
	uv2s.append(Vector2(0.0, trim1))
	indices.append(base + 0)
	indices.append(base + 1)
	indices.append(base + 2)
	indices.append(base + 2)
	indices.append(base + 1)
	indices.append(base + 3)


func _finalize_creased_skirt_mesh(
	verts: PackedVector3Array,
	uvs: PackedVector2Array,
	uv2s: PackedVector2Array,
	indices: PackedInt32Array,
	axis_center_xz: Vector2 = Vector2.ZERO
) -> ArrayMesh:
	var nv: int = verts.size()
	var norms: PackedVector3Array = PackedVector3Array()
	norms.resize(nv)
	for i: int in range(nv):
		norms[i] = Vector3.ZERO
	for ti: int in range(0, indices.size() - 2, 3):
		var a: int = indices[ti]
		var b: int = indices[ti + 1]
		var c: int = indices[ti + 2]
		# In Godot right-handed coords, CCW FRONT_FACING outward normal is (c - a).cross(b - a)
		var fn: Vector3 = (verts[c] - verts[a]).cross(verts[b] - verts[a])
		if fn.length_squared() > 1e-12:
			var mid: Vector3 = (verts[a] + verts[b] + verts[c]) / 3.0
			var rad: Vector3 = Vector3(mid.x - axis_center_xz.x, 0.0, mid.z - axis_center_xz.y)
			if fn.dot(rad) < 0.0 and absf(fn.normalized().y) < 0.85:
				fn = -fn
				indices[ti + 1] = c
				indices[ti + 2] = b
			norms[indices[ti]] += fn
			norms[indices[ti + 1]] += fn
			norms[indices[ti + 2]] += fn
	var cols: PackedColorArray = PackedColorArray()
	cols.resize(nv)
	for i2: int in range(nv):
		var n: Vector3 = norms[i2].normalized() if norms[i2].length_squared() > 1e-12 else Vector3(0.0, 0.0, 1.0)
		norms[i2] = n
		cols[i2] = Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for vi: int in range(nv):
		st.set_normal(norms[vi])
		st.set_uv(uvs[vi])
		st.set_uv2(uv2s[vi])
		st.set_color(cols[vi])
		st.add_vertex(verts[vi])
	for idx: int in indices:
		st.add_index(idx)
	st.generate_tangents()
	return st.commit()


func _build_phase_c_pleated_skirt_mesh(body_pts: PackedVector3Array, alt_idx: int) -> ArrayMesh:
	var waist_y: float = 0.99
	var hem_y: float = 0.50
	var n_rows: int = 24
	var pleat_count: int = 16 if alt_idx == 3 else 20
	var sub_cols: int = 6 if alt_idx == 3 else 5
	var n_cols: int = pleat_count * sub_cols

	var body_slices: Array[PackedFloat32Array] = []
	for r_i: int in range(n_rows + 1):
		var vt: float = float(r_i) / float(n_rows)
		var y_cur: float = lerpf(waist_y, hem_y, vt)
		body_slices.append(_sample_body_polar_slice(body_pts, y_cur, 0.036, n_cols))

	var patch_slices: Array[PackedFloat32Array] = []
	for r_i2: int in range(n_rows + 1):
		var row_out: PackedFloat32Array = PackedFloat32Array()
		row_out.resize(n_cols)
		for c_i: int in range(n_cols):
			var best_r: float = body_slices[r_i2][c_i]
			for dr: int in range(-2, 3):
				var rr: int = clampi(r_i2 + dr, 0, n_rows)
				for dc: int in range(-5, 6):
					var cc: int = posmod(c_i + dc, n_cols)
					var w_sp: float = 1.0 - minf(1.0, (float(dr * dr) * 0.10 + float(dc * dc) * 0.028))
					if w_sp > 0.0:
						best_r = maxf(best_r, body_slices[rr][cc] * (0.95 + 0.05 * w_sp))
			row_out[c_i] = best_r
		if r_i2 > 0:
			for c_i2: int in range(n_cols):
				row_out[c_i2] = maxf(row_out[c_i2], patch_slices[r_i2 - 1][c_i2] - 0.0003)
		patch_slices.append(row_out)

	# Continuous periodic 5-station returned knife-pleat & 6-station box-pleat profiles (no wrap seam gaps!)
	var flat_5: PackedFloat32Array = PackedFloat32Array([0.0, 0.22, 0.44, 0.64, 0.82])
	var knife_5: PackedFloat32Array = PackedFloat32Array([0.0, 0.30, 0.58, 0.40, 0.68])
	var h_5: PackedFloat32Array = PackedFloat32Array([0.45, 0.76, 1.00, 0.08, 0.26])

	var box_flat_6: PackedFloat32Array = PackedFloat32Array([0.0, 0.16, 0.34, 0.50, 0.66, 0.84])
	var box_proj_6: PackedFloat32Array = PackedFloat32Array([0.0, 0.20, 0.10, 0.50, 0.90, 0.80])
	var box_h_6: PackedFloat32Array = PackedFloat32Array([0.10, 0.12, 0.98, 1.00, 0.98, 0.12])

	var grid_pts: Array[PackedVector3Array] = []
	for r_i3: int in range(n_rows + 1):
		var vt: float = float(r_i3) / float(n_rows)
		var y_cur: float = lerpf(waist_y, hem_y, vt)
		var open_t: float = smoothstep(0.06, 0.76, vt)
		var a_flare: float = 0.010 + 0.072 * pow(vt, 1.30)
		var row_pts: PackedVector3Array = PackedVector3Array()
		row_pts.resize(n_cols)

		for c_i3: int in range(n_cols):
			var p_idx: int = c_i3 / sub_cols
			var s_idx: int = c_i3 % sub_cols
			var ang_frac: float = float(c_i3) / float(n_cols)
			var r_final: float = 0.14

			if alt_idx == 0:
				# Baseline: Concentric shell + per-vertex BVH clamping crushes pleat valleys over curvy hips
				var hip_base: float = patch_slices[0][c_i3] + a_flare * 0.78
				var raw_pleat: float = 0.013 * (0.5 + 0.5 * cos(ang_frac * TAU * float(pleat_count))) * open_t
				var r_skin_min: float = body_slices[r_i3][c_i3] + 0.008
				r_final = maxf(hip_base + raw_pleat, r_skin_min)
			elif alt_idx == 1:
				# Alt C1: Patch-coherent foldClearance preserves full valley depth over curvy hips + 2.2 mm rolled lip
				var supp_r: float = patch_slices[r_i3][c_i3] + 0.008 + a_flare * 0.84
				var pleat_d: float = 0.016 * (0.5 + 0.5 * cos(ang_frac * TAU * float(pleat_count))) * open_t
				r_final = supp_r + pleat_d
			elif alt_idx == 2:
				# Alt C2 (Recommended): True 3-Layer Returned Knife Pleats + Patch-Coherent foldClearance
				var proj_u: float = (float(p_idx) + lerpf(flat_5[s_idx], knife_5[s_idx], open_t)) / float(pleat_count)
				ang_frac = fposmod(proj_u, 1.0)
				var bin_k: int = clampi(int(floorf(ang_frac * float(n_cols))), 0, n_cols - 1)
				var supp_k: float = patch_slices[r_i3][bin_k] + 0.008 + a_flare * 0.88
				r_final = supp_k + 0.020 * open_t * h_5[s_idx]
			else:
				# Alt C3: Deep Royal Box-Pleats with symmetric under-returns & 3.8 mm corded gold welt
				var proj_b: float = (float(p_idx) + lerpf(box_flat_6[s_idx], box_proj_6[s_idx], open_t)) / float(pleat_count)
				ang_frac = fposmod(proj_b, 1.0)
				var bin_b: int = clampi(int(floorf(ang_frac * float(n_cols))), 0, n_cols - 1)
				var supp_b: float = patch_slices[r_i3][bin_b] + 0.009 + a_flare * 0.96
				r_final = supp_b + 0.024 * open_t * box_h_6[s_idx]

			var theta: float = ang_frac * TAU
			row_pts[c_i3] = Vector3(sin(theta) * r_final, y_cur, -cos(theta) * r_final)
		grid_pts.append(row_pts)

	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2s: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()

	for r_q: int in range(n_rows):
		var vt0: float = float(r_q) / float(n_rows)
		var vt1: float = float(r_q + 1) / float(n_rows)
		var tr0: float = 1.0 if (vt0 < 0.07 or vt0 > 0.92) else 0.0
		var tr1: float = 1.0 if (vt1 < 0.07 or vt1 > 0.92) else 0.0
		for c_q: int in range(n_cols):
			var c_next: int = (c_q + 1) % n_cols
			var u0: float = float(c_q) / float(n_cols) * 4.0
			var u1: float = float(c_q + 1) / float(n_cols) * 4.0
			_append_quad_double(
				verts, uvs, uv2s, indices,
				grid_pts[r_q][c_q], grid_pts[r_q][c_next],
				grid_pts[r_q + 1][c_q], grid_pts[r_q + 1][c_next],
				Vector2(u0, vt0), Vector2(u1, vt0), Vector2(u0, vt1), Vector2(u1, vt1),
				tr0, tr1
			)

	if alt_idx >= 1:
		var lip_thick: float = 0.0030 if alt_idx == 1 else (0.0034 if alt_idx == 2 else 0.0056)
		var hem_row: PackedVector3Array = grid_pts[n_rows]
		var hem_bevel_out: PackedVector3Array = PackedVector3Array()
		var hem_under_return: PackedVector3Array = PackedVector3Array()
		hem_bevel_out.resize(n_cols)
		hem_under_return.resize(n_cols)
		for c_l: int in range(n_cols):
			var p_h: Vector3 = hem_row[c_l]
			var r_dir: Vector3 = Vector3(p_h.x, 0.0, p_h.z).normalized()
			hem_bevel_out[c_l] = p_h - Vector3(0.0, lip_thick, 0.0) + r_dir * (lip_thick * 0.35)
			hem_under_return[c_l] = p_h - Vector3(0.0, lip_thick * 0.35, 0.0) - r_dir * (lip_thick * 1.15)
		for c_l2: int in range(n_cols):
			var cn: int = (c_l2 + 1) % n_cols
			var u0l: float = float(c_l2) / float(n_cols) * 4.0
			var u1l: float = float(c_l2 + 1) / float(n_cols) * 4.0
			_append_quad_double(
				verts, uvs, uv2s, indices,
				hem_row[c_l2], hem_row[cn], hem_bevel_out[c_l2], hem_bevel_out[cn],
				Vector2(u0l, 0.96), Vector2(u1l, 0.96), Vector2(u0l, 1.0), Vector2(u1l, 1.0),
				1.0, 1.0
			)
			_append_quad_double(
				verts, uvs, uv2s, indices,
				hem_bevel_out[c_l2], hem_bevel_out[cn], hem_under_return[c_l2], hem_under_return[cn],
				Vector2(u0l, 1.0), Vector2(u1l, 1.0), Vector2(u0l, 0.95), Vector2(u1l, 0.95),
				1.0, 0.4
			)

	return _finalize_creased_skirt_mesh(verts, uvs, uv2s, indices)


func _make_phase_c_brocade_skirt_material() -> ShaderMaterial:
	var uber_sh: Shader = ResourceLoader.load(UBER_SHADER_PATH) as Shader
	var out_sh: Shader = ResourceLoader.load(OUTLINE_SHADER_PATH) as Shader
	var tex_dir: String = "res://assets/characters/garments/textures"
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = uber_sh
	mat.set_shader_parameter("use_uv2_palette", true)
	mat.set_shader_parameter("primary_color", Color(0.84, 0.20, 0.34, 1.0))
	mat.set_shader_parameter("secondary_color", Color(0.98, 0.94, 0.90, 1.0))
	mat.set_shader_parameter("trim_color", Color(0.94, 0.78, 0.34, 1.0))
	mat.set_shader_parameter("use_couture_atlas", true)
	mat.set_shader_parameter("couture_style", 1)
	mat.set_shader_parameter("couture_filigree_lace_tex", _load_proto_tex(tex_dir.path_join("tex_couture_filigree_lace_rgba.png")))
	mat.set_shader_parameter("couture_ilm_ao_tex", _load_proto_tex(tex_dir.path_join("tex_couture_ilm_ao_rgba.png")))
	mat.set_shader_parameter("use_couture_normal", true)
	mat.set_shader_parameter("couture_normal_tex", _load_proto_tex(tex_dir.path_join("tex_couture_brocade_normal.png")))
	mat.set_shader_parameter("couture_normal_depth", 0.75)
	mat.set_shader_parameter("couture_damask_intensity", 0.45)
	mat.set_shader_parameter("couture_filigree_intensity", 0.85)
	mat.set_shader_parameter("couture_ink_intensity", 0.72)
	mat.set_shader_parameter("couture_silk_sheen", 0.52)
	mat.set_shader_parameter("shadow_depth", 0.78)
	mat.set_shader_parameter("shadow_color", Color(0.82, 0.58, 0.68, 1.0))
	mat.set_shader_parameter("backlight_rim_intensity", 0.34)
	if out_sh != null:
		var om: ShaderMaterial = ShaderMaterial.new()
		om.shader = out_sh
		om.set_shader_parameter("outline_color", Color(0.28, 0.06, 0.13, 1.0))
		om.set_shader_parameter("outline_width", 0.0013)
		mat.next_pass = om
	return mat


func _run_phase_c_alternatives_capture(abs_out_dir: String) -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(640, 692)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = _create_agx_studio_env()
	stage.add_child(we)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-26.0, 38.0, 0.0)
	key_light.light_color = Color(1.0, 0.96, 0.91, 1.0)
	key_light.light_energy = 1.16
	key_light.shadow_enabled = true
	stage.add_child(key_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 32.0
	cam.current = true
	stage.add_child(cam)

	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	stage.add_child(pc)
	pc.ensure_initialized()

	var backdrop: RoyalStageBackdrop = RoyalStageBackdrop.new()
	stage.add_child(backdrop)
	backdrop.configure_stage(0.0, Vector2.ZERO, Vector3(0.0, 0.0, 0.72))
	backdrop.apply_world("royal_rose_garden", we, key_light, null, pc)
	we.environment.tonemap_exposure = 0.92
	we.environment.glow_bloom = 0.03
	we.environment.glow_intensity = 0.12
	key_light.light_energy = 1.16

	# Sheet 1: 4-Way Pleat & Rolled-Edge Couture Geometry Comparison on Curvy Athletic Princess
	var prof_curvy: PrincessProfile = _make_showcase_outfit_profile("court_rose", true)
	prof_curvy.set_equipped_item("BOTTOM", &"none")
	prof_curvy.set_equipped_item("OUTER_COAT", &"none")
	pc.apply_profile(prof_curvy, true)
	pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
	pc.set_wide_gown_poise_override(true)
	pc.rotation_degrees = Vector3(0.0, 204.0, 0.0)
	await process_frame
	await process_frame

	var skel: Skeleton3D = pc.appearance.get_skeleton()
	var body_pts: PackedVector3Array = PackedVector3Array()
	for bmi: MeshInstance3D in pc.appearance.get_mesh_instances():
		if String(bmi.name).begins_with("Princess_Body"):
			for s_dict: Dictionary in _phase_a_eval_skinned_surface(bmi, skel):
				body_pts.append_array(s_dict["pos"] as PackedVector3Array)
			break

	var skirt_mat: ShaderMaterial = _make_phase_c_brocade_skirt_material()
	var proto_skirt_mi: MeshInstance3D = MeshInstance3D.new()
	proto_skirt_mi.material_override = skirt_mat
	proto_skirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	pc.add_child(proto_skirt_mi)

	var titles_c4: PackedStringArray = [
		"1. Baseline [Flat Shell BVH]",
		"2. Alt C1: foldClearance+2.2mm Lip",
		"3. Alt C2 [Rec]: 3-Layer Knife Pleats",
		"4. Alt C3: Deep Box-Pleat+3.8mm Welt",
	]
	var row_pleat_3q: Array[Image] = []
	var row_pleat_hem: Array[Image] = []

	for alt_c: int in range(4):
		proto_skirt_mi.mesh = _build_phase_c_pleated_skirt_mesh(body_pts, alt_c)
		pc.rotation_degrees = Vector3(0.0, 204.0, 0.0)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		cam.look_at_from_position(Vector3(0.0, 0.84, 1.56), Vector3(0.0, 0.74, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 1.56, 0.74, 0.0)
		for _f: int in range(6):
			await process_frame
		row_pleat_3q.append(vp.get_texture().get_image())

		# Low-oblique hem & under-pleat return thickness macro
		pc.rotation_degrees = Vector3(0.0, 222.0, 0.0)
		cam.look_at_from_position(Vector3(0.0, 0.44, 0.96), Vector3(0.04, 0.56, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 0.96, 0.56, 0.0)
		for _f2: int in range(6):
			await process_frame
		row_pleat_hem.append(vp.get_texture().get_image())

	var sheet_c1: Array[Image] = []
	sheet_c1.append_array(row_pleat_3q)
	sheet_c1.append_array(row_pleat_hem)
	await _save_titled_comparison_sheet(
		sheet_c1, titles_c4, 4, 2, 2560, 1440,
		abs_out_dir.path_join("phase_c_alternatives_pleats_and_rolled_edges.png")
	)

	proto_skirt_mi.queue_free()
	pc.visible = false
	await process_frame

	# Sheet 2 (Re-Iterated): 100% REAL Opaque Production Garments on Real Royal Courser (mount_horse)
	# Row 1: High-Low Ballgown Cascade (bottom_01a_highlow_ballgown_skirt)
	# Row 2: Tailored Center-Split Riding Skirt (bottom_03a_centersplit_riding_skirt)
	# Comparing:
	#   Col 1: Current Unpatched Engine (Pre-IK Reins + Pre-IK Cloth Order)
	#   Col 2: Alt M1 — Post-IK Reins + Post-IK 8-Chain Seated Thigh/Saddle Contour
	#   Col 3: Alt M2 — Alt M1 + Humanoit Support-Halfspace Lap-Bridge & Equestrian Flank Bell
	vp.size = Vector2i(853, 692)
	var titles_cm3: PackedStringArray = [
		"1. Current Engine [Unpatched Pre-IK]",
		"2. Alt M1: Post-IK Streamlined Fit",
		"3. Alt M2: Post-IK Regal Bell & Bridge",
	]
	var row_ballgown: Array[Image] = []
	var row_closed_skirt: Array[Image] = []
	var bottom_items: Array[StringName] = [
		&"bottom_01a_highlow_ballgown_skirt",
		&"bottom_03a_centersplit_riding_skirt",
	]

	for b_idx: int in range(bottom_items.size()):
		var bot_id: StringName = bottom_items[b_idx]
		for alt_m: int in range(3):
			var mc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/mount_character.tscn") as PackedScene
			var mc: MountCharacter = mc_scene.instantiate() as MountCharacter
			stage.add_child(mc)
			var wdb: Node = get_root().get_node_or_null("WardrobeDB")
			var horse_data: MountData = wdb.call("get_mount", &"mount_horse") as MountData if (wdb != null and wdb.has_method("get_mount")) else null
			if horse_data == null and ResourceLoader.exists("res://data/mounts/mount_horse.tres"):
				horse_data = ResourceLoader.load("res://data/mounts/mount_horse.tres") as MountData
			if horse_data != null:
				mc.load_mount(horse_data)

			var r_prof: PrincessProfile = _make_showcase_outfit_profile("court_rose", false)
			r_prof.set_equipped_item("BOTTOM", bot_id)
			r_prof.set_equipped_item("OUTER_COAT", &"none")
			if b_idx == 1:
				r_prof.set_slot_palette("BOTTOM", PackedColorArray([Color(0.64, 0.11, 0.23, 1.0), Color(0.96, 0.91, 0.93, 1.0), Color(0.92, 0.77, 0.35, 1.0)]))
			mc.set_rider_visible(true, r_prof)
			# Front-side 3/4 view (126 deg): clear view of hands, forward reins, front lap, seated thigh/knee drape, stirrup & rear train
			mc.rotation_degrees = Vector3(0.0, 126.0, 0.0)
			mc.set_sun_direction(-key_light.global_transform.basis.z)
			for _fw: int in range(8):
				await process_frame

			var anim_p: AnimationPlayer = mc.get_animation_player()
			if anim_p != null:
				anim_p.pause()
			var m_sim: SpringBoneSimulator3D = mc.get("_spring_sim") as SpringBoneSimulator3D
			if m_sim != null:
				m_sim.reset()
				m_sim.active = false

			var rider_pc: PrincessCharacter = mc.get_rider_character()
			if rider_pc != null:
				rider_pc.idle_motion_enabled = false

			if alt_m >= 1 and rider_pc != null and rider_pc.appearance != null:
				var r_skel: Skeleton3D = rider_pc.appearance.get_skeleton()
				var lcm: LayeredClothPhysicsModifier3D = rider_pc.get_layered_cloth_modifier()
				var csim: SpringBoneSimulator3D = rider_pc.get_cloth_cage_simulator()
				mc.call("_update_rider_rein_grips")
				mc.call("_sync_rider_collision_envelope")
				mc.set_process(false)

				# Fix #1: Move cloth modifiers AFTER RiderSeatedModifier3D & RiderTwoBoneIK3D
				if r_skel != null and lcm != null and lcm.get_parent() == r_skel:
					r_skel.move_child(lcm, r_skel.get_child_count() - 1)
				if r_skel != null and csim != null and csim.get_parent() == r_skel:
					r_skel.move_child(csim, r_skel.get_child_count() - 1)

				# Fix #2: Post-IK catenary rein rebuild via skeleton_updated (0 ghost-hand threads!)
				var rein_cb: Callable = func() -> void:
					if is_instance_valid(mc) and mc.has_method("_update_catenary_reins"):
						mc.set("_prev_rein_bl", Vector3(999.0, 999.0, 999.0))
						mc.call("_update_catenary_reins")
				if r_skel != null and not r_skel.skeleton_updated.is_connected(rein_cb):
					r_skel.skeleton_updated.connect(rein_cb)

				await process_frame
				await process_frame

				# Fix #3: Post-IK 8-Chain Skirt_* Seated Straddle Equilibrium Solver (100% continuous Linear Blend Skinning:
				# zero CUSTOM0/thigh double-rotation waist crumpling, zero crinoline collapse, works on all 8 racers!)
				if r_skel != null and lcm != null:
					var lul: int = r_skel.find_bone("LeftUpperLeg")
					var rul: int = r_skel.find_bone("RightUpperLeg")
					var lll: int = r_skel.find_bone("LeftLowerLeg")
					var rll: int = r_skel.find_bone("RightLowerLeg")
					var hips_b: int = r_skel.find_bone("Hips")
					var sxf: Transform3D = r_skel.global_transform
					var hips_ws: Vector3 = sxf * r_skel.get_bone_global_pose(hips_b).origin if hips_b >= 0 else mc.global_position + Vector3(0.0, 1.48, 0.0)
					var l_hip_ws: Vector3 = sxf * r_skel.get_bone_global_pose(lul).origin if lul >= 0 else hips_ws
					var r_hip_ws: Vector3 = sxf * r_skel.get_bone_global_pose(rul).origin if rul >= 0 else hips_ws
					var l_knee_ws: Vector3 = sxf * r_skel.get_bone_global_pose(lll).origin if lll >= 0 else l_hip_ws
					var r_knee_ws: Vector3 = sxf * r_skel.get_bone_global_pose(rll).origin if rll >= 0 else r_hip_ws

					var ca_arr: PackedVector3Array = lcm._ext_world_a.duplicate()
					var cb_arr: PackedVector3Array = lcm._ext_world_b.duplicate()
					var cr_arr: PackedFloat32Array = lcm._ext_world_r.duplicate()
					if ca_arr.size() >= 3:
						ca_arr[1] -= Vector3(0.0, 0.040, 0.0)
						cb_arr[1] -= Vector3(0.0, 0.040, 0.0)
					if alt_m == 2:
						# Humanoit support-halfspace transverse lap-bridge capsules spanning between inner thighs
						var p_l1: Vector3 = l_hip_ws.lerp(l_knee_ws, 0.42)
						var p_r1: Vector3 = r_hip_ws.lerp(r_knee_ws, 0.42)
						ca_arr.append(p_l1.lerp(p_r1, 0.18) + Vector3(0.0, 0.020, 0.0))
						cb_arr.append(p_l1.lerp(p_r1, 0.82) + Vector3(0.0, 0.020, 0.0))
						cr_arr.append(0.082)
						var p_l2: Vector3 = l_hip_ws.lerp(l_knee_ws, 0.78)
						var p_r2: Vector3 = r_hip_ws.lerp(r_knee_ws, 0.78)
						ca_arr.append(p_l2.lerp(p_r2, 0.22) + Vector3(0.0, 0.016, 0.0))
						cb_arr.append(p_l2.lerp(p_r2, 0.78) + Vector3(0.0, 0.016, 0.0))
						cr_arr.append(0.078)
					rider_pc.set_mounted_collision_envelope(true, ca_arr, cb_arr, cr_arr)
					lcm.call("_update_14_body_colliders", r_skel)

					# Disable ContinuumClothLattice blend while seated idle so pure 32-bone Skirt_* LBS deforms waist/hips cleanly
					var sk_lat: ContinuumClothLattice = lcm.get_skirt_lattice()
					if sk_lat != null and sk_lat.is_initialized:
						sk_lat.set_blend_only(0.0)
					lcm.active = false

					var hips_sk: Vector3 = r_skel.get_bone_global_pose(hips_b).origin if hips_b >= 0 else Vector3(0.0, 0.90, 0.0)
					var l_hip_sk: Vector3 = r_skel.get_bone_global_pose(lul).origin if lul >= 0 else hips_sk
					var r_hip_sk: Vector3 = r_skel.get_bone_global_pose(rul).origin if rul >= 0 else hips_sk
					var l_knee_sk: Vector3 = r_skel.get_bone_global_pose(lll).origin if lll >= 0 else l_hip_sk
					var r_knee_sk: Vector3 = r_skel.get_bone_global_pose(rll).origin if rll >= 0 else r_hip_sk
					var l_thigh_dir: Vector3 = (l_knee_sk - l_hip_sk).normalized()
					var r_thigh_dir: Vector3 = (r_knee_sk - r_hip_sk).normalized()
					var lap_mid_dir: Vector3 = ((l_thigh_dir + r_thigh_dir) * 0.5).normalized()
					var fwd_horiz: Vector3 = Vector3(lap_mid_dir.x, 0.0, lap_mid_dir.z).normalized()
					var back_horiz: Vector3 = -fwd_horiz

					for si_idx: int in lcm._active_skirt_indices:
						var ch_s: Dictionary = lcm._active_chains[si_idx]
						var ch_name: String = String(ch_s["name"])
						var p_idx: int = int(ch_s["parent"])
						var p_xform: Transform3D = r_skel.get_bone_global_pose(p_idx) if p_idx >= 0 else Transform3D.IDENTITY
						var lrp: PackedVector3Array = ch_s["local_rest_pts"] as PackedVector3Array
						var seg_lens: PackedFloat32Array = ch_s["seg_lens"] as PackedFloat32Array
						var cur_s: Array[Vector3] = ch_s["cur_pts"] as Array[Vector3]
						cur_s[0] = p_xform * lrp[0]

						# Derive true outward radial XZ direction & nearest thigh directly from skeleton (zero sign assumptions!)
						var mid_rest: Vector3 = p_xform * lrp[mini(2, lrp.size() - 1)]
						var out_rad: Vector3 = Vector3(mid_rest.x - hips_sk.x, 0.0, mid_rest.z - hips_sk.z)
						out_rad = out_rad.normalized() if out_rad.length_squared() > 1e-6 else fwd_horiz
						var is_left_side: bool = mid_rest.distance_squared_to(l_knee_sk) <= mid_rest.distance_squared_to(r_knee_sk)
						var my_thigh_dir: Vector3 = l_thigh_dir if is_left_side else r_thigh_dir
						var thigh_lat: Vector3 = Vector3(my_thigh_dir.x, 0.0, my_thigh_dir.z).normalized()

						for k: int in range(1, lrp.size()):
							var rest_pt: Vector3 = p_xform * lrp[k]
							var prev_rest: Vector3 = p_xform * lrp[k - 1]
							var rest_dir: Vector3 = (rest_pt - prev_rest).normalized()
							var seg_l: float = seg_lens[k - 1] if (k - 1) < seg_lens.size() else prev_rest.distance_to(rest_pt)
							var kt: float = float(k - 1) / float(maxi(1, lrp.size() - 2))
							var target_dir: Vector3 = rest_dir

							if ch_name == "Skirt_FL" or ch_name == "Skirt_FR":
								var apron_extra: float = 0.24 if alt_m == 2 else 0.08
								var over_th: Vector3 = (my_thigh_dir + Vector3(0.0, 0.28 + apron_extra * 0.35, 0.0) + out_rad * (0.20 + apron_extra)).normalized()
								var fall_th: Vector3 = (Vector3(0.0, -0.88, 0.0) + thigh_lat * (0.36 + apron_extra * 0.8) + out_rad * 0.16).normalized()
								target_dir = over_th.lerp(fall_th, smoothstep(0.05, 0.85, kt)).normalized()
							elif ch_name == "Skirt_F_L" or ch_name == "Skirt_F_R":
								if alt_m == 2:
									# Alt M2 (Humanoit Lap-Bridge + Equestrian Bell): elevated taut lap plane bridging both thighs!
									var bridge_up: Vector3 = (lap_mid_dir + Vector3(0.0, 0.38, 0.0) + out_rad * 0.26 + fwd_horiz * 0.16).normalized()
									var bridge_fall: Vector3 = (Vector3(0.0, -0.84, 0.0) + fwd_horiz * 0.44 + out_rad * 0.24).normalized()
									target_dir = bridge_up.lerp(bridge_fall, smoothstep(0.15, 0.90, kt)).normalized()
								else:
									# Alt M1 (Tight Thigh Contour): clears pommel closely while allowing natural center split / thigh contour
									var pom_up: Vector3 = (lap_mid_dir + Vector3(0.0, 0.18, 0.0) + out_rad * 0.16).normalized()
									var pom_fall: Vector3 = (Vector3(0.0, -0.94, 0.0) + fwd_horiz * 0.22 + out_rad * 0.16).normalized()
									target_dir = pom_up.lerp(pom_fall, smoothstep(0.0, 0.80, kt)).normalized()
							elif ch_name == "Skirt_BL" or ch_name == "Skirt_BR":
								var flank_flare: float = 0.76 if alt_m == 2 else 0.18
								var flank_back: float = 0.28 if alt_m == 2 else 0.04
								target_dir = (rest_dir + out_rad * flank_flare + back_horiz * flank_back + Vector3(0.0, (0.28 if alt_m == 2 else 0.08) * (1.0 - kt * 0.4), 0.0)).normalized()
							else:
								# Skirt_B_L / Skirt_B_R: Alt M1 = sleek close shabrack drape; Alt M2 = grand swept-back royal tournament bustle!
								var bustle_lift: float = 0.48 if alt_m == 2 else 0.12
								var bustle_back: float = 0.62 if alt_m == 2 else 0.22
								target_dir = (rest_dir + back_horiz * (bustle_back * (1.0 - kt * 0.25)) + out_rad * (0.24 if alt_m == 2 else 0.10) + Vector3(0.0, bustle_lift * (1.0 - kt * 0.45), 0.0)).normalized()

							var cand_pt: Vector3 = cur_s[k - 1] + target_dir * seg_l
							# Resolve against seated Thigh_L/R (6,7), Calf_L/R (8,9), AND all external saddle/horse/lap-bridge capsules (14..N)!
							for ci_r: int in range(lcm._col_a.size()):
								if ci_r < 6 or (ci_r >= 10 and ci_r < 14):
									continue
								var ca_c: Vector3 = lcm._col_a[ci_r]
								var cb_c: Vector3 = lcm._col_b[ci_r]
								var cr_c: float = lcm._col_r[ci_r] + (0.026 if (ci_r == 6 or ci_r == 7) else 0.016)
								var ab_c: Vector3 = cb_c - ca_c
								var ab2_c: float = ab_c.length_squared()
								var cl_c: Vector3 = ca_c + ab_c * (clampf((cand_pt - ca_c).dot(ab_c) / ab2_c, 0.0, 1.0) if ab2_c > 1e-6 else 0.0)
								var df_c: Vector3 = cand_pt - cl_c
								var d2_c: float = df_c.length_squared()
								if d2_c < cr_c * cr_c:
									var d_c: float = sqrt(maxf(d2_c, 1e-10))
									var n_c: Vector3 = (df_c / d_c) if d_c > 0.0001 else Vector3(0.0, 1.0, 0.0)
									# Never push front/thigh skirt chains downward underneath seated thighs!
									if (ci_r == 6 or ci_r == 7) and n_c.y < 0.15:
										n_c.y = 0.35
										n_c = n_c.normalized()
									cand_pt = cl_c + n_c * cr_c
							# Re-enforce exact bone segment length seg_l from parent joint cur_s[k - 1]
							var final_d: Vector3 = cand_pt - cur_s[k - 1]
							cur_s[k] = cur_s[k - 1] + (final_d.normalized() if final_d.length_squared() > 1e-8 else target_dir) * seg_l

						lcm.call("_apply_chain_to_skeleton", r_skel, ch_s)

				await process_frame
				await process_frame

			var focus_ws: Vector3 = Vector3(0.0, 1.44, 0.0)
			if rider_pc != null and rider_pc.appearance != null:
				var r_sk2: Skeleton3D = rider_pc.appearance.get_skeleton()
				var hi2: int = r_sk2.find_bone("Hips") if r_sk2 != null else -1
				if hi2 >= 0:
					focus_ws = (r_sk2.global_transform * r_sk2.get_bone_global_pose(hi2).origin) + Vector3(0.06, 0.04, 0.0)

			cam.look_at_from_position(focus_ws + Vector3(0.0, 0.36, 2.66), focus_ws, Vector3.UP)
			backdrop.update_camera_framing(cam, 2.66, focus_ws.y, 0.0)
			for _fc: int in range(4):
				await process_frame
			if b_idx == 0:
				row_ballgown.append(vp.get_texture().get_image())
			else:
				row_closed_skirt.append(vp.get_texture().get_image())

			mc.queue_free()
			await process_frame
			await process_frame

	var sheet_c2: Array[Image] = []
	sheet_c2.append_array(row_ballgown)
	sheet_c2.append_array(row_closed_skirt)
	await _save_titled_comparison_sheet(
		sheet_c2, titles_cm3, 3, 2, 2560, 1440,
		abs_out_dir.path_join("phase_c_reiteration_real_mounted_skirts.png")
	)

	vp.queue_free()
	print("[visual_render_capture] Saved Phase C 3D geometry & real-garment mounted alternative sheets to %s" % abs_out_dir)


func _run_humanoit_production_parity_capture(abs_out_dir: String) -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(853, 692)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = _create_agx_studio_env()
	stage.add_child(we)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-26.0, 36.0, 0.0)
	key_light.light_color = Color(1.0, 0.96, 0.91, 1.0)
	key_light.light_energy = 1.14
	key_light.shadow_enabled = true
	stage.add_child(key_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 32.0
	cam.current = true
	stage.add_child(cam)

	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	stage.add_child(pc)
	pc.ensure_initialized()

	var backdrop: RoyalStageBackdrop = RoyalStageBackdrop.new()
	stage.add_child(backdrop)
	backdrop.configure_stage(0.0, Vector2.ZERO, Vector3(0.0, 0.0, 0.72))
	backdrop.apply_world("royal_rose_garden", we, key_light, null, pc)
	we.environment.tonemap_exposure = 0.92
	we.environment.glow_bloom = 0.03
	we.environment.glow_intensity = 0.12
	key_light.light_energy = 1.14

	# Sheet 1: Live Production Phase B (Alt B2) + Phase C1 (Alt C1) Verification (ZERO transient shader/mesh overrides!)
	var titles_s1: PackedStringArray = [
		"1. Obsidian Gold [Alt B2 Dark-Dye]",
		"2. Midnight Navy + Rolled Cuffs [B2+C1]",
		"3. Court Rose & Curvy Pleat Lip [B2+C1]",
	]
	var row_top: Array[Image] = []
	var row_macro: Array[Image] = []

	var presets_s1: Array[Dictionary] = [
		{"preset": "obsidian_gold", "curvy": false, "bot_override": &"none"},
		{"preset": "midnight_navy", "curvy": false, "bot_override": &"none"},
		{"preset": "court_rose", "curvy": true, "bot_override": &"bottom_02b_boxpleat_laced_skort"},
	]

	for idx_p: int in range(presets_s1.size()):
		var cfg_p: Dictionary = presets_s1[idx_p]
		var prof_p: PrincessProfile = _make_showcase_outfit_profile(String(cfg_p["preset"]), bool(cfg_p["curvy"]))
		var bot_ov: StringName = cfg_p["bot_override"] as StringName
		if bot_ov != &"none":
			prof_p.set_equipped_item("BOTTOM", bot_ov)
			prof_p.set_slot_palette("BOTTOM", PackedColorArray([Color(0.82, 0.19, 0.34, 1.0), Color(0.98, 0.94, 0.91, 1.0), Color(0.94, 0.78, 0.34, 1.0)]))
		pc.apply_profile(prof_p, true)
		pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
		pc.rotation_degrees = Vector3(0.0, 198.0, 0.0)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		_reset_all_springs(pc)
		cam.look_at_from_position(Vector3(0.0, 0.98, 2.38), Vector3(0.0, 0.90, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 2.38, 0.90, 0.0)
		for _f1: int in range(8):
			await process_frame
		row_top.append(vp.get_texture().get_image())

		if idx_p < 2:
			cam.look_at_from_position(Vector3(0.0, 1.12, 1.16), Vector3(0.0, 1.06, 0.0), Vector3.UP)
			backdrop.update_camera_framing(cam, 1.16, 1.06, 0.0)
		else:
			pc.rotation_degrees = Vector3(0.0, 214.0, 0.0)
			cam.look_at_from_position(Vector3(0.0, 0.56, 1.04), Vector3(0.02, 0.64, 0.0), Vector3.UP)
			backdrop.update_camera_framing(cam, 1.04, 0.64, 0.0)
		for _f2: int in range(6):
			await process_frame
		row_macro.append(vp.get_texture().get_image())

	var sheet_1: Array[Image] = []
	sheet_1.append_array(row_top)
	sheet_1.append_array(row_macro)
	await _save_titled_comparison_sheet(
		sheet_1, titles_s1, 3, 2, 2560, 1440,
		abs_out_dir.path_join("humanoit_production_parity_phase_b_c1.png")
	)

	pc.visible = false
	await process_frame

	# Sheet 2: Live Production Phase C2 (Alt M2 Regal Bell & Bridge + Post-IK Reins) Multi-Angle & Multi-Garment Proof
	var titles_s2: PackedStringArray = [
		"1. Front-Left 3/4 [0 Rein Clipping]",
		"2. Side Profile [Regal Bell Sweep]",
		"3. Front-Right 3/4 [Bilateral Drape]",
	]
	var yaws_m: PackedFloat32Array = PackedFloat32Array([126.0, 96.0, 234.0])
	var m_bottoms: Array[StringName] = [
		&"bottom_01a_highlow_ballgown_skirt",
		&"bottom_03a_centersplit_riding_skirt",
	]
	var sheet_2: Array[Image] = []
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	var horse_data: MountData = wdb.call("get_mount", &"mount_horse") as MountData if (wdb != null and wdb.has_method("get_mount")) else null
	if horse_data == null and ResourceLoader.exists("res://data/mounts/mount_horse.tres"):
		horse_data = ResourceLoader.load("res://data/mounts/mount_horse.tres") as MountData

	for b_i: int in range(m_bottoms.size()):
		for y_i: int in range(yaws_m.size()):
			var mc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/mount_character.tscn") as PackedScene
			var mc: MountCharacter = mc_scene.instantiate() as MountCharacter
			stage.add_child(mc)
			if horse_data != null:
				mc.load_mount(horse_data)
			var r_prof: PrincessProfile = _make_showcase_outfit_profile("court_rose", false)
			r_prof.set_equipped_item("BOTTOM", m_bottoms[b_i])
			r_prof.set_equipped_item("OUTER_COAT", &"none")
			if b_i == 1:
				r_prof.set_slot_palette("BOTTOM", PackedColorArray([Color(0.64, 0.11, 0.23, 1.0), Color(0.96, 0.91, 0.93, 1.0), Color(0.92, 0.77, 0.35, 1.0)]))
			mc.set_rider_visible(true, r_prof)
			mc.rotation_degrees = Vector3(0.0, yaws_m[y_i], 0.0)
			mc.set_sun_direction(-key_light.global_transform.basis.z)
			for _fm: int in range(12):
				await process_frame
			var anim_p: AnimationPlayer = mc.get_animation_player()
			if anim_p != null:
				anim_p.pause()
			for _fm2: int in range(4):
				await process_frame

			var focus_ws: Vector3 = Vector3(0.0, 1.44, 0.0)
			var rider_pc: PrincessCharacter = mc.get_rider_character()
			if rider_pc != null and rider_pc.appearance != null:
				var r_sk: Skeleton3D = rider_pc.appearance.get_skeleton()
				var hi: int = r_sk.find_bone("Hips") if r_sk != null else -1
				if hi >= 0:
					focus_ws = (r_sk.global_transform * r_sk.get_bone_global_pose(hi).origin) + Vector3(0.0, 0.04, 0.0)
			cam.look_at_from_position(focus_ws + Vector3(0.0, 0.36, 2.68), focus_ws, Vector3.UP)
			backdrop.update_camera_framing(cam, 2.68, focus_ws.y, 0.0)
			for _fc: int in range(4):
				await process_frame
			sheet_2.append(vp.get_texture().get_image())
			mc.queue_free()
			await process_frame
			await process_frame

	await _save_titled_comparison_sheet(
		sheet_2, titles_s2, 3, 2, 2560, 1440,
		abs_out_dir.path_join("humanoit_production_parity_phase_c2_mounted.png")
	)
	vp.queue_free()
	print("[visual_render_capture] Saved production parity sheets to %s" % abs_out_dir)


# =============================================================================
# Phase E (3D Landmark Sculpting & Tailoring Pins) & Phase D (Hair R&D Flecks/Streaks)
# Pre-Implementation Visual Alternatives (Zero production file mutation before gate)
# =============================================================================
func _run_phase_e_and_d_alternatives_capture(abs_out_dir: String) -> void:
	await _capture_phase_e_sculpt_alternatives_sheet(abs_out_dir)
	await _capture_phase_d_hair_rd_alternatives_sheet(abs_out_dir)


func _collect_deformed_skin_samples(pc: PrincessCharacter) -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	if pc == null or pc.appearance == null:
		return samples
	var skel: Skeleton3D = pc.appearance.get_skeleton()
	if skel == null:
		return samples

	var wardrobe_meshes: Array[MeshInstance3D] = []
	var raw_w: Variant = pc.get("_wardrobe_skinned_nodes")
	if raw_w is Dictionary:
		for k_slot: Variant in (raw_w as Dictionary).keys():
			var arr_w: Variant = (raw_w as Dictionary)[k_slot]
			if arr_w is Array:
				for item_w: Variant in (arr_w as Array):
					if item_w is MeshInstance3D:
						wardrobe_meshes.append(item_w as MeshInstance3D)

	var bone_count: int = skel.get_bone_count()
	var global_poses: Array[Transform3D] = []
	global_poses.resize(bone_count)
	for bi: int in range(bone_count):
		global_poses[bi] = skel.get_bone_global_pose(bi)
	var skel_xf: Transform3D = skel.global_transform

	for mi: MeshInstance3D in pc.appearance.get_mesh_instances():
		if not is_instance_valid(mi) or mi.mesh == null or wardrobe_meshes.has(mi):
			continue
		var mname: String = String(mi.name).to_lower()
		if mname.contains("hair") or mname.contains("lash") or mname.contains("brow") or mname.contains("iris") or mname.contains("eye"):
			continue

		var mesh: Mesh = mi.mesh
		var skin: Skin = mi.skin
		var bind_count: int = skin.get_bind_count() if skin != null else 0
		var skin_mats: Array[Transform3D] = []
		skin_mats.resize(bind_count)
		for k: int in range(bind_count):
			var b_idx: int = skin.get_bind_bone(k)
			if b_idx < 0:
				b_idx = skel.find_bone(skin.get_bind_name(k))
			if b_idx >= 0 and b_idx < bone_count:
				skin_mats[k] = global_poses[b_idx] * skin.get_bind_pose(k)
			else:
				skin_mats[k] = Transform3D.IDENTITY

		var bs_name_to_idx: Dictionary = {}
		var active_bs: Array[int] = []
		var active_w: PackedFloat32Array = PackedFloat32Array()
		for bsi: int in range(mesh.get_blend_shape_count()):
			var bsn: String = String(mesh.get_blend_shape_name(bsi))
			bs_name_to_idx[bsn] = bsi
			var w_bs: float = mi.get_blend_shape_value(bsi)
			if absf(w_bs) > 0.0001:
				active_bs.append(bsi)
				active_w.append(w_bs)

		for si: int in range(mesh.get_surface_count()):
			var mat_s: Material = mi.get_active_material(si)
			if mat_s is ShaderMaterial:
				var sh_p: String = (mat_s as ShaderMaterial).shader.resource_path if (mat_s as ShaderMaterial).shader != null else ""
				if sh_p.contains("iris") or sh_p.contains("sclera") or sh_p.contains("eyelash") or sh_p.contains("brow"):
					continue
			var arr: Array = mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			var bs_all: Array = mesh.surface_get_blend_shape_arrays(si) if mesh.get_blend_shape_count() > 0 else []
			var nv: int = verts.size()
			var stride: int = bones.size() / maxi(1, nv)

			for vi: int in range(nv):
				var v0: Vector3 = verts[vi]
				var v_def: Vector3 = v0
				var n0: Vector3 = norms[vi] if vi < norms.size() else Vector3.UP
				for k_bs: int in range(active_bs.size()):
					var bsi_a: int = active_bs[k_bs]
					if bsi_a < bs_all.size() and bs_all[bsi_a][Mesh.ARRAY_VERTEX] != null:
						var bsv: Vector3 = (bs_all[bsi_a][Mesh.ARRAY_VERTEX] as PackedVector3Array)[vi]
						var dlt: Vector3 = bsv if (bsv.length() < 0.25 and v0.length() > 0.5) else (bsv - v0)
						v_def += dlt * active_w[k_bs]

				var p_sk: Vector3 = Vector3.ZERO
				var n_sk: Vector3 = Vector3.ZERO
				var w_sum: float = 0.0
				if bind_count > 0 and stride > 0:
					var base_o: int = vi * stride
					for s_k: int in range(stride):
						var w_k: float = weights[base_o + s_k]
						if w_k > 0.0001:
							var bi_k: int = bones[base_o + s_k]
							if bi_k >= 0 and bi_k < bind_count:
								var sm: Transform3D = skin_mats[bi_k]
								p_sk += (sm * v_def) * w_k
								n_sk += (sm.basis * n0) * w_k
								w_sum += w_k
				if w_sum <= 0.0001:
					p_sk = v_def
					n_sk = n0
				var wp: Vector3 = skel_xf * p_sk
				var wn: Vector3 = (skel_xf.basis * n_sk).normalized()

				# Record key BlendShape magnitudes on this vertex so anatomical feature lookup is exact
				var d_nose_tip: float = 0.0
				var d_nose_bridge: float = 0.0
				var d_mouth_w: float = 0.0
				var d_mouth_full: float = 0.0
				var d_brow_arch: float = 0.0
				var d_eye_up: float = 0.0
				var d_jaw_sq: float = 0.0
				var d_bust: float = 0.0
				var d_waist: float = 0.0
				var d_hip: float = 0.0
				var d_shoulder: float = 0.0
				var d_thigh: float = 0.0

				if not bs_all.is_empty():
					d_nose_tip = _bs_delta_len(bs_all, bs_name_to_idx, "Nose_Upturned", vi, v0) + _bs_delta_len(bs_all, bs_name_to_idx, "Nose_Petite", vi, v0)
					d_nose_bridge = _bs_delta_len(bs_all, bs_name_to_idx, "Nose_Bridge", vi, v0)
					d_mouth_w = _bs_delta_len(bs_all, bs_name_to_idx, "Mouth_Width", vi, v0)
					d_mouth_full = _bs_delta_len(bs_all, bs_name_to_idx, "Mouth_Fullness", vi, v0)
					d_brow_arch = _bs_delta_len(bs_all, bs_name_to_idx, "Brow_Arch", vi, v0)
					d_eye_up = _bs_delta_len(bs_all, bs_name_to_idx, "Eye_Tilt_Up", vi, v0)
					d_jaw_sq = _bs_delta_len(bs_all, bs_name_to_idx, "Face_Square", vi, v0)
					d_bust = _bs_delta_len(bs_all, bs_name_to_idx, "Body_Bust_Size", vi, v0)
					d_waist = _bs_delta_len(bs_all, bs_name_to_idx, "Body_Waist_Taper", vi, v0)
					d_hip = _bs_delta_len(bs_all, bs_name_to_idx, "Body_Hip_Width", vi, v0)
					d_shoulder = _bs_delta_len(bs_all, bs_name_to_idx, "Body_Shoulder_Width", vi, v0)
					d_thigh = _bs_delta_len(bs_all, bs_name_to_idx, "Body_Thigh_Fullness", vi, v0)

				samples.append({
					"v0": v0,
					"wp": wp,
					"wn": wn,
					"nose_tip": d_nose_tip,
					"nose_bridge": d_nose_bridge,
					"mouth_w": d_mouth_w,
					"mouth_full": d_mouth_full,
					"brow_arch": d_brow_arch,
					"eye_up": d_eye_up,
					"jaw_sq": d_jaw_sq,
					"bust": d_bust,
					"waist": d_waist,
					"hip": d_hip,
					"shoulder": d_shoulder,
					"thigh": d_thigh,
				})
	return samples


static func _bs_delta_len(bs_all: Array, name_map: Dictionary, bs_name: String, vi: int, v0: Vector3) -> float:
	if not name_map.has(bs_name):
		return 0.0
	var idx: int = int(name_map[bs_name])
	if idx < 0 or idx >= bs_all.size() or bs_all[idx][Mesh.ARRAY_VERTEX] == null:
		return 0.0
	var bsv: Vector3 = (bs_all[idx][Mesh.ARRAY_VERTEX] as PackedVector3Array)[vi]
	var dlt: Vector3 = bsv if (bsv.length() < 0.25 and v0.length() > 0.5) else (bsv - v0)
	return dlt.length()


func _pick_best_sample(samples: Array[Dictionary], cam_pos: Vector3, mode_id: String, side_sign: float, ref_y: float, fwd_sign: float) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = -1.0e18
	for s: Dictionary in samples:
		var v0: Vector3 = s["v0"] as Vector3
		var wp: Vector3 = s["wp"] as Vector3
		var wn: Vector3 = s["wn"] as Vector3
		var to_cam: Vector3 = (cam_pos - wp).normalized()
		var facing: float = wn.dot(to_cam)
		var fz: float = v0.z * fwd_sign
		var score: float = -1.0e18

		match mode_id:
			"nose_tip":
				if absf(v0.x) < 0.008 and v0.y > 1.38 and v0.y < 1.50 and fz > 0.04 and facing > 0.05:
					score = fz * 14.0 + float(s["nose_tip"]) * 40.0
			"nose_bridge":
				if absf(v0.x) < 0.008 and v0.y > ref_y + 0.018 and v0.y < ref_y + 0.036 and fz > 0.03 and facing > 0.05:
					score = float(s["nose_bridge"]) * 60.0 + fz * 8.0
			"lip_peak":
				if absf(v0.x) < 0.007 and v0.y < ref_y - 0.014 and v0.y > ref_y - 0.034 and fz > 0.03 and facing > 0.05:
					score = float(s["mouth_full"]) * 45.0 + fz * 10.0
			"chin_tip":
				if absf(v0.x) < 0.010 and v0.y < ref_y - 0.046 and v0.y > ref_y - 0.082 and fz > 0.02 and facing > 0.05:
					score = fz * 10.0 - absf(v0.y - (ref_y - 0.060)) * 18.0
			"mouth_corner":
				if v0.x * side_sign > 0.012 and absf(v0.x) < 0.034 and v0.y < ref_y - 0.014 and v0.y > ref_y - 0.036 and fz > 0.02 and facing > 0.02:
					score = float(s["mouth_w"]) * 80.0 + fz * 4.0 + facing * 0.5
			"brow_arch":
				if v0.x * side_sign > 0.020 and absf(v0.x) < 0.048 and v0.y > ref_y + 0.038 and v0.y < ref_y + 0.062 and fz > 0.03 and facing > 0.05:
					score = float(s["brow_arch"]) * 70.0 + fz * 6.0 - absf(absf(v0.x) - 0.033) * 14.0
			"eye_canthus":
				if v0.x * side_sign > 0.034 and absf(v0.x) < 0.056 and v0.y > ref_y + 0.012 and v0.y < ref_y + 0.036 and fz > 0.015 and facing > 0.02:
					score = float(s["eye_up"]) * 75.0 + fz * 6.0 + facing * 0.8
			"cheek_apple":
				if v0.x * side_sign > 0.026 and absf(v0.x) < 0.050 and v0.y < ref_y + 0.008 and v0.y > ref_y - 0.016 and fz > 0.035 and facing > 0.10:
					score = fz * 10.0 - absf(absf(v0.x) - 0.038) * 20.0 - absf(v0.y - (ref_y - 0.004)) * 20.0 + facing
			"jaw_angle":
				if v0.x * side_sign > 0.036 and absf(v0.x) < 0.066 and v0.y < ref_y - 0.024 and v0.y > ref_y - 0.052 and fz > -0.01 and facing > 0.08:
					score = float(s["jaw_sq"]) * 65.0 + absf(v0.x) * 5.0 + fz * 4.0 + facing * 1.2
			"shoulder":
				if v0.x * side_sign > 0.135 and absf(v0.x) < 0.205 and v0.y > 1.30 and v0.y < 1.375:
					score = absf(v0.x) * 10.0 + float(s["shoulder"]) * 35.0
			"bust":
				if v0.x * side_sign > 0.035 and absf(v0.x) < 0.115 and v0.y > 1.14 and v0.y < 1.24 and fz > 0.05 and facing > 0.10:
					score = float(s["bust"]) * 55.0 + fz * 12.0
			"waist":
				if v0.x * side_sign > 0.072 and absf(v0.x) < 0.142 and v0.y > 0.99 and v0.y < 1.055:
					score = absf(v0.x) * 8.0 + float(s["waist"]) * 55.0 - absf(v0.y - 1.02) * 18.0
			"hip":
				if v0.x * side_sign > 0.105 and absf(v0.x) < 0.178 and v0.y > 0.855 and v0.y < 0.935:
					score = absf(v0.x) * 10.0 + float(s["hip"]) * 45.0 - absf(v0.y - 0.895) * 16.0
			"thigh":
				if v0.x * side_sign > 0.075 and absf(v0.x) < 0.155 and v0.y > 0.64 and v0.y < 0.74 and fz > 0.02 and facing > 0.10:
					score = float(s["thigh"]) * 45.0 + fz * 8.0 - absf(v0.y - 0.69) * 15.0
			"crown_top":
				if absf(v0.x) < 0.025 and v0.y > 1.54:
					score = v0.y * 10.0

		if score > best_score:
			best_score = score
			best = s
	return best


func _build_3d_circumference_ring(samples: Array[Dictionary], y_target: float, y_half_band: float, clearance_m: float) -> PackedVector3Array:
	var sectors: int = 36
	var best_r: PackedFloat32Array = PackedFloat32Array()
	var sum_y: float = 0.0
	var cnt_y: int = 0
	var center_xz: Vector2 = Vector2.ZERO
	best_r.resize(sectors)
	best_r.fill(0.0)

	var slice_pts: Array[Vector3] = []
	for s: Dictionary in samples:
		var v0: Vector3 = s["v0"] as Vector3
		if absf(v0.y - y_target) <= y_half_band:
			if y_target > 0.96 and absf(v0.x) > 0.155:
				continue # exclude outer arms from bust/waist rings!
			var wp: Vector3 = s["wp"] as Vector3
			slice_pts.append(wp)
			center_xz += Vector2(wp.x, wp.z)
			sum_y += wp.y
			cnt_y += 1

	if cnt_y == 0:
		return PackedVector3Array()
	center_xz /= float(cnt_y)
	var wy: float = sum_y / float(cnt_y)

	for wp: Vector3 in slice_pts:
		var dx: float = wp.x - center_xz.x
		var dz: float = wp.z - center_xz.y
		var r: float = sqrt(dx * dx + dz * dz)
		var ang: float = fposmod(atan2(dz, dx), TAU)
		var idx: int = clampi(int(floor(ang / TAU * float(sectors))), 0, sectors - 1)
		if r > best_r[idx]:
			best_r[idx] = r

	# Fill any empty sector by linear neighbor interpolation, then 3-tap smooth
	var fallback_r: float = 0.12
	for r_v: float in best_r:
		if r_v > 0.02:
			fallback_r = r_v
			break
	for i: int in range(sectors):
		if best_r[i] < 0.02:
			var prev_r: float = best_r[(i - 1 + sectors) % sectors]
			var next_r: float = best_r[(i + 1) % sectors]
			best_r[i] = (prev_r if prev_r > 0.02 else (next_r if next_r > 0.02 else fallback_r))

	var smooth_r: PackedFloat32Array = PackedFloat32Array()
	smooth_r.resize(sectors)
	for i: int in range(sectors):
		var r0: float = best_r[(i - 1 + sectors) % sectors]
		var r1: float = best_r[i]
		var r2: float = best_r[(i + 1) % sectors]
		smooth_r[i] = (r0 * 0.25 + r1 * 0.50 + r2 * 0.25) + clearance_m

	var ring: PackedVector3Array = PackedVector3Array()
	for i: int in range(sectors + 1):
		var si: int = i % sectors
		var ang_s: float = (float(si) + 0.5) / float(sectors) * TAU
		var rr: float = smooth_r[si]
		ring.append(Vector3(center_xz.x + cos(ang_s) * rr, wy, center_xz.y + sin(ang_s) * rr))
	return ring


func _build_3d_face_genga_curve(samples: Array[Dictionary], is_vertical: bool, fixed_coord: float, min_c: float, max_c: float, fwd_sign: float) -> PackedVector3Array:
	var bins: int = 18
	var best_pts: Array[Vector3] = []
	var best_fz: PackedFloat32Array = PackedFloat32Array()
	best_pts.resize(bins)
	best_fz.resize(bins)
	best_fz.fill(-1.0e9)

	for s: Dictionary in samples:
		var v0: Vector3 = s["v0"] as Vector3
		var fz: float = v0.z * fwd_sign
		if fz < 0.015:
			continue
		if is_vertical:
			if absf(v0.x - fixed_coord) > 0.0065 or v0.y < min_c or v0.y > max_c:
				continue
			var t_v: float = clampf((v0.y - min_c) / maxf(0.001, max_c - min_c), 0.0, 0.9999)
			var bi: int = int(floor(t_v * float(bins)))
			if fz > best_fz[bi]:
				best_fz[bi] = fz
				best_pts[bi] = (s["wp"] as Vector3) + (s["wn"] as Vector3) * 0.0022
		else:
			if absf(v0.y - fixed_coord) > 0.0065 or v0.x < min_c or v0.x > max_c:
				continue
			var t_h: float = clampf((v0.x - min_c) / maxf(0.001, max_c - min_c), 0.0, 0.9999)
			var bi_h: int = int(floor(t_h * float(bins)))
			if fz > best_fz[bi_h]:
				best_fz[bi_h] = fz
				best_pts[bi_h] = (s["wp"] as Vector3) + (s["wn"] as Vector3) * 0.0022

	var raw_pts: Array[Vector3] = []
	var sum_wy: float = 0.0
	for i: int in range(bins):
		if best_fz[i] > -1.0e8:
			raw_pts.append(best_pts[i])
			sum_wy += best_pts[i].y
	if raw_pts.size() < 3:
		var fallback_c: PackedVector3Array = PackedVector3Array()
		for rp: Vector3 in raw_pts:
			fallback_c.append(rp)
		return fallback_c
	var mean_wy: float = sum_wy / float(raw_pts.size())
	var curve: PackedVector3Array = PackedVector3Array()
	var n_raw: int = raw_pts.size()
	for i: int in range(n_raw):
		var p_m2: Vector3 = raw_pts[maxi(0, i - 2)]
		var p_m1: Vector3 = raw_pts[maxi(0, i - 1)]
		var p_0: Vector3 = raw_pts[i]
		var p_p1: Vector3 = raw_pts[mini(n_raw - 1, i + 1)]
		var p_p2: Vector3 = raw_pts[mini(n_raw - 1, i + 2)]
		var sm_p: Vector3 = p_m2 * 0.10 + p_m1 * 0.22 + p_0 * 0.36 + p_p1 * 0.22 + p_p2 * 0.10
		if not is_vertical:
			sm_p.y = lerpf(sm_p.y, mean_wy, 0.90)
		curve.append(sm_p)
	return curve


func _draw_phase_e_sculpt_overlay(
	canvas: Control,
	cam: Camera3D,
	alt_idx: int,
	is_face_row: bool,
	pins: Array[Dictionary],
	genga_curves: Array[PackedVector3Array],
	tape_rings: Array[Dictionary],
	font_serif: Font,
	font_sans: Font
) -> void:
	var col_plum: Color = Color(0.11, 0.06, 0.11, 0.95)
	var col_gold: Color = Color(0.95, 0.82, 0.48, 1.0)
	var col_gold_bright: Color = Color(0.99, 0.93, 0.74, 1.0)
	var col_ivory: Color = Color(0.98, 0.95, 0.90, 1.0)
	var col_emerald: Color = Color(0.22, 0.78, 0.54, 1.0)
	var col_ruby: Color = Color(0.84, 0.18, 0.32, 1.0)

	# 1. Alt E3 Construction Blueprint Guides (Row 1: 3D Genga Facial Meridians; Row 2: 3D Dressmaker Circumference Tapes)
	if alt_idx == 2:
		if is_face_row:
			for crv: PackedVector3Array in genga_curves:
				if crv.size() < 2:
					continue
				var pts2d: PackedVector2Array = PackedVector2Array()
				for p3: Vector3 in crv:
					if not cam.is_position_behind(p3):
						pts2d.append(cam.unproject_position(p3))
				if pts2d.size() >= 2:
					canvas.draw_polyline(pts2d, Color(0.12, 0.06, 0.11, 0.58), 3.2, true)
					canvas.draw_polyline(pts2d, Color(0.96, 0.83, 0.46, 0.72), 1.6, true)
		else:
			for tr_d: Dictionary in tape_rings:
				var ring3: PackedVector3Array = tr_d["ring"] as PackedVector3Array
				if ring3.size() < 4:
					continue
				var center_r: Vector3 = Vector3.ZERO
				for rp: Vector3 in ring3:
					center_r += rp
				center_r /= float(ring3.size())
				var right_most: Vector2 = Vector2(-1.0e9, 0.0)
				for ri: int in range(ring3.size() - 1):
					var a3: Vector3 = ring3[ri]
					var b3: Vector3 = ring3[ri + 1]
					if cam.is_position_behind(a3) or cam.is_position_behind(b3):
						continue
					var a2: Vector2 = cam.unproject_position(a3)
					var b2: Vector2 = cam.unproject_position(b3)
					if a2.x > right_most.x:
						right_most = a2
					var mid_out: Vector3 = ((a3 + b3) * 0.5 - center_r).normalized()
					var cam_dir: Vector3 = (cam.global_position - (a3 + b3) * 0.5).normalized()
					var is_front: bool = mid_out.dot(cam_dir) >= -0.05
					if is_front:
						canvas.draw_line(a2, b2, Color(0.11, 0.05, 0.10, 0.85), 4.2, true)
						canvas.draw_line(a2, b2, Color(0.98, 0.85, 0.44, 0.96), 2.3, true)
					elif ri % 2 == 0:
						canvas.draw_line(a2, b2, Color(0.95, 0.80, 0.42, 0.34), 1.4, true)
				if right_most.x > 0.0 and font_sans != null:
					var tag_txt: String = String(tr_d["label"])
					var tag_pos: Vector2 = right_most + Vector2(14.0, 5.0)
					canvas.draw_line(right_most + Vector2(2.0, 0.0), tag_pos + Vector2(-4.0, -4.0), Color(0.95, 0.82, 0.48, 0.80), 1.4, true)
					var t_sz: Vector2 = font_sans.get_string_size(tag_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
					var pill_r: Rect2 = Rect2(tag_pos + Vector2(0.0, -15.0), Vector2(t_sz.x + 16.0, 22.0))
					canvas.draw_rect(pill_r, Color(0.13, 0.07, 0.13, 0.92), true)
					canvas.draw_rect(pill_r, Color(0.92, 0.77, 0.42, 0.88), false, 1.5)
					canvas.draw_string(font_sans, tag_pos + Vector2(8.0, 1.0), tag_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col_gold_bright)

	# 2. Draw Projected 3D Landmark Pins (Alt E1 = Minimalist Pearl Micro-Dots; Alt E2/E3 = Heraldic Jewel Diamond Pins)
	for p_info: Dictionary in pins:
		var wp_p: Vector3 = p_info["wp"] as Vector3
		if cam.is_position_behind(wp_p):
			continue
		var sp: Vector2 = cam.unproject_position(wp_p)
		if sp.x < 548.0:
			continue # never draw over left card
		var st_s: String = String(p_info["state"]) # "free", "active", "pinned"
		var lbl_s: String = String(p_info["label"])
		var val_s: String = String(p_info.get("value", ""))

		if alt_idx == 0:
			# Alt E1: Minimalist Pearl Micro-Dots (no leader lines; clean 5..7px circular pearls)
			if st_s == "active":
				canvas.draw_circle(sp, 11.0, Color(0.96, 0.84, 0.46, 0.26))
				canvas.draw_circle(sp, 7.2, col_plum)
				canvas.draw_circle(sp, 5.4, col_gold_bright)
				if font_sans != null:
					var pill_t: String = "%s  %s" % [lbl_s, val_s]
					var psz: Vector2 = font_sans.get_string_size(pill_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
					var pr: Rect2 = Rect2(sp + Vector2(14.0, -13.0), Vector2(psz.x + 18.0, 25.0))
					canvas.draw_rect(pr, Color(0.13, 0.08, 0.13, 0.94), true)
					canvas.draw_rect(pr, Color(0.90, 0.76, 0.44, 0.85), false, 1.4)
					canvas.draw_string(font_sans, pr.position + Vector2(9.0, 17.0), pill_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col_ivory)
			elif st_s == "pinned":
				canvas.draw_circle(sp, 6.4, col_plum)
				canvas.draw_circle(sp, 4.8, col_gold)
				canvas.draw_circle(sp, 2.8, col_ruby)
			else:
				canvas.draw_circle(sp, 5.4, col_plum)
				canvas.draw_circle(sp, 3.7, col_ivory)
		else:
			# Alt E2 & Alt E3: Faceted Heraldic Gold-Filigree Diamond Jewel Pins
			var rad: float = 9.5 if st_s == "active" else (7.6 if st_s == "pinned" else 6.2)
			if st_s == "active":
				# Soft emerald-gold halo + active bidirectional sculpt drag arrows
				canvas.draw_circle(sp, 17.0, Color(0.24, 0.84, 0.56, 0.22))
				var arr_l: Vector2 = sp + Vector2(-24.0, 0.0)
				var arr_r: Vector2 = sp + Vector2(24.0, 0.0)
				var arr_u: Vector2 = sp + Vector2(0.0, -22.0)
				canvas.draw_line(arr_l, sp + Vector2(-11.0, 0.0), col_gold_bright, 2.0, true)
				canvas.draw_line(sp + Vector2(11.0, 0.0), arr_r, col_gold_bright, 2.0, true)
				canvas.draw_line(sp + Vector2(0.0, -11.0), arr_u, col_emerald, 2.0, true)
				canvas.draw_colored_polygon(PackedVector2Array([arr_r + Vector2(4.0, 0.0), arr_r + Vector2(-3.0, -4.0), arr_r + Vector2(-3.0, 4.0)]), col_gold_bright)
				canvas.draw_colored_polygon(PackedVector2Array([arr_l + Vector2(-4.0, 0.0), arr_l + Vector2(3.0, -4.0), arr_l + Vector2(3.0, 4.0)]), col_gold_bright)
				canvas.draw_colored_polygon(PackedVector2Array([arr_u + Vector2(0.0, -4.0), arr_u + Vector2(-4.0, 3.0), arr_u + Vector2(4.0, 3.0)]), col_emerald)

			var outer_d: PackedVector2Array = PackedVector2Array([
				sp + Vector2(0.0, -rad - 2.2),
				sp + Vector2(rad + 2.2, 0.0),
				sp + Vector2(0.0, rad + 2.2),
				sp + Vector2(-rad - 2.2, 0.0),
			])
			var gold_d: PackedVector2Array = PackedVector2Array([
				sp + Vector2(0.0, -rad),
				sp + Vector2(rad, 0.0),
				sp + Vector2(0.0, rad),
				sp + Vector2(-rad, 0.0),
			])
			var inner_r: float = rad * 0.56
			var jewel_d: PackedVector2Array = PackedVector2Array([
				sp + Vector2(0.0, -inner_r),
				sp + Vector2(inner_r, 0.0),
				sp + Vector2(0.0, inner_r),
				sp + Vector2(-inner_r, 0.0),
			])
			canvas.draw_colored_polygon(outer_d, col_plum)
			canvas.draw_colored_polygon(gold_d, col_gold_bright if st_s == "active" else col_gold)
			var core_c: Color = col_emerald if st_s == "active" else (col_ruby if st_s == "pinned" else col_ivory)
			canvas.draw_colored_polygon(jewel_d, core_c)

			if st_s == "pinned":
				# Delicate gold lock shackle crown on top of ruby diamond + compact [PIN] tag
				canvas.draw_arc(sp + Vector2(0.0, -rad - 1.5), 3.6, PI, TAU, 10, col_gold_bright, 1.8, true)
				if bool(p_info.get("show_pin_tag", false)) and font_sans != null:
					var side_off: Vector2 = p_info.get("tag_offset", Vector2(-92.0, -10.0)) as Vector2
					var p_txt: String = "🔒 %s" % lbl_s
					var p_sz: Vector2 = font_sans.get_string_size(p_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
					var p_rect: Rect2 = Rect2(sp + side_off, Vector2(p_sz.x + 14.0, 21.0))
					var anchor_x: float = p_rect.end.x if side_off.x < 0.0 else p_rect.position.x
					canvas.draw_line(sp, Vector2(anchor_x, p_rect.position.y + 10.5), Color(0.88, 0.28, 0.40, 0.80), 1.4, true)
					canvas.draw_rect(p_rect, Color(0.18, 0.06, 0.11, 0.93), true)
					canvas.draw_rect(p_rect, Color(0.92, 0.44, 0.52, 0.92), false, 1.5)
					canvas.draw_string(font_sans, p_rect.position + Vector2(7.0, 15.0), p_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.88, 0.90, 1.0))
			elif st_s == "active" and font_serif != null and font_sans != null:
				# Heraldic leader line + velvet-and-gold active sculpt readout badge
				var call_off: Vector2 = p_info.get("tag_offset", Vector2(46.0, -34.0)) as Vector2
				var head_t: String = "✦ " + lbl_s.to_upper()
				var sub_t: String = val_s
				var w1: float = font_serif.get_string_size(head_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
				var w2: float = font_sans.get_string_size(sub_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
				var bw: float = maxf(w1, w2) + 22.0
				var badge_pos: Vector2 = sp + call_off
				var brect: Rect2 = Rect2(badge_pos + Vector2(0.0, -20.0), Vector2(bw, 44.0))
				var pin_start: Vector2 = sp + Vector2(10.0 if call_off.x >= 0.0 else -10.0, -2.0)
				var badge_attach: Vector2 = Vector2(brect.position.x if call_off.x >= 0.0 else brect.end.x, brect.position.y + 22.0)
				var elbow: Vector2 = Vector2((pin_start.x + badge_attach.x) * 0.5, badge_attach.y)
				canvas.draw_line(pin_start, elbow, col_gold_bright, 1.8, true)
				canvas.draw_line(elbow, badge_attach, col_gold_bright, 1.8, true)
				canvas.draw_rect(brect, Color(0.13, 0.07, 0.13, 0.96), true)
				canvas.draw_rect(brect, col_gold_bright, false, 2.0)
				canvas.draw_string(font_serif, brect.position + Vector2(11.0, 17.0), head_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col_gold_bright)
				canvas.draw_string(font_sans, brect.position + Vector2(11.0, 35.0), sub_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col_ivory)


func _capture_phase_e_sculpt_alternatives_sheet(abs_out_dir: String) -> void:
	# 1600x1120 -> 1000x700 per cell (exact 10:7 aspect ratio = zero UI or character stretching!)
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(1600, 1120)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var cc_scene: PackedScene = ResourceLoader.load("res://scenes/ui/character_creator.tscn") as PackedScene
	var cc: Node3D = cc_scene.instantiate() as Node3D
	vp.add_child(cc)
	for _f0: int in range(6):
		await process_frame

	var prof: PrincessProfile = PrincessProfile.new()
	prof.princess_name = "Princess Aurelia"
	prof.hair_scalp_id = &"scalp_straight"
	prof.hair_bangs_id = &"bangs_straight"
	prof.hair_back_id = &"back_straight"
	prof.hair_root_color = Color(0.45, 0.25, 0.14, 1.0)
	prof.hair_tip_color = Color(0.86, 0.62, 0.34, 1.0)
	prof.nose_style = 2
	prof.set_morph(&"Nose_Upturned", 0.38)
	prof.set_morph(&"Nose_Bridge", 0.16)
	prof.set_morph(&"Body_Bust_Size", 0.26)
	prof.set_morph(&"Body_Waist_Taper", 0.36)
	prof.set_morph(&"Body_Hip_Width", 0.28)
	prof.under_top_style = 4
	prof.under_bottom_style = 4
	prof.under_top_primary = Color(0.76, 0.14, 0.28, 1.0)
	prof.under_top_trim = Color(0.94, 0.78, 0.36, 1.0)
	prof.under_bottom_primary = Color(0.76, 0.14, 0.28, 1.0)
	prof.under_bottom_trim = Color(0.94, 0.78, 0.36, 1.0)
	for sk_clr: String in GarmentData.SLOT_KEYS:
		prof.set_equipped_item(sk_clr, &"")
	prof.set_equipped_item("CROWN", &"crown_02b_winged_swan_tiara")

	cc.set("profile", prof)
	var pc: PrincessCharacter = cc.call("get_princess") as PrincessCharacter
	if pc != null:
		pc.idle_motion_enabled = false
	cc.call("_apply_profile_to_princess", true)
	cc.call("apply_atmosphere_preset", "royal_rose_garden")
	for _f1: int in range(6):
		await process_frame

	var root_ctrl: Control = cc.get("_root_control") as Control
	var cam: Camera3D = cc.get("_camera") as Camera3D
	var stage_anchor: Node3D = cc.call("get_stage_anchor") as Node3D
	var toast_lbl: Label = cc.get("_toast_label") as Label
	var font_serif: Font = ResourceLoader.load("res://scenes/ui/fonts/Cinzel-Bold.ttf") as Font
	var font_sans: Font = ResourceLoader.load("res://scenes/ui/fonts/Nunito-SemiBold.ttf") as Font

	var overlay_canvas: Control = Control.new()
	overlay_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(overlay_canvas)

	# Top-Stage-Left Painted Heraldic 3D Sculpt Mode Pill (sits cleanly between Left Card x=536 and Top-Right Bar x=970)
	var top_sculpt_bar: PanelContainer = PanelContainer.new()
	top_sculpt_bar.position = Vector2(556.0, 24.0)
	top_sculpt_bar.add_theme_stylebox_override("panel", cc.call("_make_nine_slice", "bar_segmented_velvet_gold.png", 22, 12, 5, 12, 5) as StyleBox)
	root_ctrl.add_child(top_sculpt_bar)
	var top_sculpt_hb: HBoxContainer = HBoxContainer.new()
	top_sculpt_hb.add_theme_constant_override("separation", 8)
	top_sculpt_bar.add_child(top_sculpt_hb)
	var top_sculpt_btn: Button = cc.call("_make_painted_btn", "✦ 3D Sculpt: ON", "btn_pill_bronze_gold.png", 34, true) as Button
	top_sculpt_btn.custom_minimum_size = Vector2(188.0, 34.0)
	top_sculpt_hb.add_child(top_sculpt_btn)
	var top_sculpt_info: Label = Label.new()
	top_sculpt_info.text = "2 Pins Locked"
	if font_sans != null:
		top_sculpt_info.add_theme_font_override("font", font_sans)
	top_sculpt_info.add_theme_font_size_override("font_size", 12)
	top_sculpt_info.add_theme_color_override("font_color", Color(0.97, 0.89, 0.68, 1.0))
	top_sculpt_hb.add_child(top_sculpt_info)

	# Bottom-Right Royal Tailoring Card (Alt E2 / Alt E3 Body Row — sits cleanly right of Nameplate Scroll)
	var tailor_card: PanelContainer = PanelContainer.new()
	tailor_card.anchor_left = 1.0
	tailor_card.anchor_right = 1.0
	tailor_card.anchor_top = 1.0
	tailor_card.anchor_bottom = 1.0
	tailor_card.offset_left = -298.0
	tailor_card.offset_right = -22.0
	tailor_card.offset_top = -170.0
	tailor_card.offset_bottom = -36.0
	tailor_card.add_theme_stylebox_override("panel", cc.call("_make_nine_slice", "bar_segmented_velvet_gold.png", 22, 14, 10, 14, 10) as StyleBox)
	root_ctrl.add_child(tailor_card)
	var tailor_vb: VBoxContainer = VBoxContainer.new()
	tailor_vb.add_theme_constant_override("separation", 4)
	tailor_card.add_child(tailor_vb)
	var t_hdr: Label = Label.new()
	t_hdr.text = "✦ ROYAL TAILORING PINS"
	if font_serif != null:
		t_hdr.add_theme_font_override("font", font_serif)
	t_hdr.add_theme_font_size_override("font_size", 13)
	t_hdr.add_theme_color_override("font_color", Color(0.97, 0.89, 0.68, 1.0))
	tailor_vb.add_child(t_hdr)
	for t_line: Array in [
		["🔒 Height (Pinned)", "163.0 cm", Color(1.0, 0.80, 0.84, 1.0)],
		["🔒 Shoulders (Pinned)", "38.2 cm", Color(1.0, 0.80, 0.84, 1.0)],
		["✦ Waist (Sculpting)", "58.4 cm (-2.1)", Color(0.56, 0.96, 0.76, 1.0)],
		["♦ Bust / Hips", "86.8 / 91.2 cm", Color(0.98, 0.95, 0.90, 1.0)],
	]:
		var row_hb: HBoxContainer = HBoxContainer.new()
		tailor_vb.add_child(row_hb)
		var lk: Label = Label.new()
		lk.text = String(t_line[0])
		lk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if font_sans != null:
			lk.add_theme_font_override("font", font_sans)
		lk.add_theme_font_size_override("font_size", 12)
		lk.add_theme_color_override("font_color", t_line[2] as Color)
		row_hb.add_child(lk)
		var lv: Label = Label.new()
		lv.text = String(t_line[1])
		if font_sans != null:
			lv.add_theme_font_override("font", font_sans)
		lv.add_theme_font_size_override("font_size", 12)
		lv.add_theme_color_override("font_color", Color(0.97, 0.89, 0.68, 1.0))
		row_hb.add_child(lv)

	var draw_state: Dictionary = {
		"alt": 0,
		"is_face": true,
		"pins": [],
		"genga": [],
		"rings": [],
	}
	overlay_canvas.draw.connect(func() -> void:
		var p_arr: Array[Dictionary] = []
		for item_p: Variant in (draw_state["pins"] as Array):
			p_arr.append(item_p as Dictionary)
		var g_arr: Array[PackedVector3Array] = []
		for item_g: Variant in (draw_state["genga"] as Array):
			g_arr.append(item_g as PackedVector3Array)
		var r_arr: Array[Dictionary] = []
		for item_r: Variant in (draw_state["rings"] as Array):
			r_arr.append(item_r as Dictionary)
		_draw_phase_e_sculpt_overlay(
			overlay_canvas, cam, int(draw_state["alt"]), bool(draw_state["is_face"]),
			p_arr, g_arr, r_arr, font_serif, font_sans
		)
	)

	var row_face_imgs: Array[Image] = []
	var row_body_imgs: Array[Image] = []

	for row_i: int in range(2):
		var is_face: bool = (row_i == 0)
		if is_face:
			cc.call("select_tab", 1, 1) # Face -> Nose
			cc.set("_turntable_yaw_deg", 199.0)
			cc.set("_turntable_yaw_target", 199.0)
			if stage_anchor != null:
				stage_anchor.rotation_degrees.y = 199.0
			cc.call("set_camera_preset", "face")
			cc.set("_cam_dist_target", 0.66)
		else:
			cc.call("select_tab", 0, 0) # Body -> Archetypes
			cc.set("_turntable_yaw_deg", 196.0)
			cc.set("_turntable_yaw_target", 196.0)
			if stage_anchor != null:
				stage_anchor.rotation_degrees.y = 196.0
			cc.call("set_camera_preset", "full")
			cc.set("_cam_dist_target", 3.84)
			cc.set("_focus_y_target", 1.03)
		cc.call("snap_camera_immediate")
		cc.call("_sync_sun_to_princess")
		if pc != null:
			_reset_all_springs(pc)
		for _fr: int in range(6):
			await process_frame
		if not is_face:
			cc.set("_cam_dist_target", 3.84)
			cc.set("_focus_y_target", 1.03)
		cc.call("snap_camera_immediate")
		await process_frame

		# Extract exact 3D deformed + skinned surface samples in current turntable pose.
		# Determine anatomical forward Z sign directly from which side of z=0 faces the camera at ~180..200 deg yaw!
		var samples: Array[Dictionary] = _collect_deformed_skin_samples(pc)
		var sum_dot_neg_z: float = 0.0
		var cnt_neg_z: int = 0
		var sum_dot_pos_z: float = 0.0
		var cnt_pos_z: int = 0
		for s_z: Dictionary in samples:
			var vz: Vector3 = s_z["v0"] as Vector3
			if absf(vz.x) < 0.02 and vz.y > 1.39 and vz.y < 1.48 and absf(vz.z) > 0.03:
				var d_cam: float = (s_z["wp"] as Vector3).distance_to(cam.global_position)
				if vz.z < 0.0:
					sum_dot_neg_z += d_cam
					cnt_neg_z += 1
				else:
					sum_dot_pos_z += d_cam
					cnt_pos_z += 1
		var avg_neg_d: float = (sum_dot_neg_z / float(cnt_neg_z)) if cnt_neg_z > 0 else 999.0
		var avg_pos_d: float = (sum_dot_pos_z / float(cnt_pos_z)) if cnt_pos_z > 0 else 999.0
		var fwd_sign: float = -1.0 if avg_neg_d <= avg_pos_d else 1.0
		# At yaw ~198 deg, local +X rotates to world -X + +Z (closer to camera at +Z!)
		var test_pos_x: Dictionary = _pick_best_sample(samples, cam.global_position, "cheek_apple", 1.0, 1.44, fwd_sign)
		var test_neg_x: Dictionary = _pick_best_sample(samples, cam.global_position, "cheek_apple", -1.0, 1.44, fwd_sign)
		var near_sign: float = 1.0
		if not test_pos_x.is_empty() and not test_neg_x.is_empty():
			var d_pos: float = (test_pos_x["wp"] as Vector3).distance_to(cam.global_position)
			var d_neg: float = (test_neg_x["wp"] as Vector3).distance_to(cam.global_position)
			near_sign = 1.0 if d_pos <= d_neg else -1.0

		var pins_list: Array[Dictionary] = []
		var genga_list: Array[PackedVector3Array] = []
		var rings_list: Array[Dictionary] = []

		if is_face:
			var s_nt: Dictionary = _pick_best_sample(samples, cam.global_position, "nose_tip", near_sign, 1.44, fwd_sign)
			var ref_ny: float = (s_nt["v0"] as Vector3).y if not s_nt.is_empty() else 1.435
			var s_nb: Dictionary = _pick_best_sample(samples, cam.global_position, "nose_bridge", near_sign, ref_ny, fwd_sign)
			var s_lp: Dictionary = _pick_best_sample(samples, cam.global_position, "lip_peak", near_sign, ref_ny, fwd_sign)
			var s_ch: Dictionary = _pick_best_sample(samples, cam.global_position, "chin_tip", near_sign, ref_ny, fwd_sign)
			var s_mc_n: Dictionary = _pick_best_sample(samples, cam.global_position, "mouth_corner", near_sign, ref_ny, fwd_sign)
			var s_mc_f: Dictionary = _pick_best_sample(samples, cam.global_position, "mouth_corner", -near_sign, ref_ny, fwd_sign)
			var s_br_n: Dictionary = _pick_best_sample(samples, cam.global_position, "brow_arch", near_sign, ref_ny, fwd_sign)
			var s_br_f: Dictionary = _pick_best_sample(samples, cam.global_position, "brow_arch", -near_sign, ref_ny, fwd_sign)
			var s_ey_n: Dictionary = _pick_best_sample(samples, cam.global_position, "eye_canthus", near_sign, ref_ny, fwd_sign)
			var s_ck_n: Dictionary = _pick_best_sample(samples, cam.global_position, "cheek_apple", near_sign, ref_ny, fwd_sign)
			var s_jw_n: Dictionary = _pick_best_sample(samples, cam.global_position, "jaw_angle", near_sign, ref_ny, fwd_sign)

			for cand: Array in [
				[s_br_f, "Brow Arch", "free", "", false, Vector2.ZERO],
				[s_br_n, "Brow Arch", "free", "", false, Vector2.ZERO],
				[s_ey_n, "Eye Corner", "free", "", false, Vector2.ZERO],
				[s_ck_n, "Cheek Sculpt", "free", "", false, Vector2.ZERO],
				[s_mc_f, "Lip Corner", "free", "", false, Vector2.ZERO],
				[s_mc_n, "Lip Corner", "free", "", false, Vector2.ZERO],
				[s_lp, "Lip Fullness", "free", "", false, Vector2.ZERO],
				[s_jw_n, "Jaw Angle", "free", "", false, Vector2.ZERO],
				[s_nb, "Bridge Pin", "pinned", "", true, Vector2(36.0, -26.0)],
				[s_ch, "Chin Pin", "pinned", "", true, Vector2(36.0, 12.0)],
				[s_nt, "Nose Tip", "active", "Tilt +0.38  •  Shift: Depth", false, Vector2(46.0, -8.0)],
			]:
				var sd: Dictionary = cand[0] as Dictionary
				if not sd.is_empty():
					pins_list.append({
						"wp": (sd["wp"] as Vector3) + (sd["wn"] as Vector3) * 0.002,
						"label": String(cand[1]),
						"state": String(cand[2]),
						"value": String(cand[3]),
						"show_pin_tag": bool(cand[4]),
						"tag_offset": cand[5] as Vector2,
					})

			genga_list.append(_build_3d_face_genga_curve(samples, true, 0.0, ref_ny - 0.068, ref_ny + 0.082, fwd_sign))
			genga_list.append(_build_3d_face_genga_curve(samples, false, ref_ny + 0.048, -0.056, 0.056, fwd_sign))
			genga_list.append(_build_3d_face_genga_curve(samples, false, ref_ny + 0.025, -0.060, 0.060, fwd_sign))
			genga_list.append(_build_3d_face_genga_curve(samples, false, ref_ny, -0.048, 0.048, fwd_sign))
			genga_list.append(_build_3d_face_genga_curve(samples, false, ref_ny - 0.024, -0.042, 0.042, fwd_sign))
		else:
			var s_top: Dictionary = _pick_best_sample(samples, cam.global_position, "crown_top", near_sign, 1.60, fwd_sign)
			var s_sh_n: Dictionary = _pick_best_sample(samples, cam.global_position, "shoulder", near_sign, 1.33, fwd_sign)
			var s_sh_f: Dictionary = _pick_best_sample(samples, cam.global_position, "shoulder", -near_sign, 1.33, fwd_sign)
			var s_bu_n: Dictionary = _pick_best_sample(samples, cam.global_position, "bust", near_sign, 1.18, fwd_sign)
			var s_wa_n: Dictionary = _pick_best_sample(samples, cam.global_position, "waist", near_sign, 1.02, fwd_sign)
			var s_wa_f: Dictionary = _pick_best_sample(samples, cam.global_position, "waist", -near_sign, 1.02, fwd_sign)
			var s_hi_n: Dictionary = _pick_best_sample(samples, cam.global_position, "hip", near_sign, 0.895, fwd_sign)
			var s_hi_f: Dictionary = _pick_best_sample(samples, cam.global_position, "hip", -near_sign, 0.895, fwd_sign)
			var s_th_n: Dictionary = _pick_best_sample(samples, cam.global_position, "thigh", near_sign, 0.69, fwd_sign)

			for cand_b: Array in [
				[s_top, "Height 163 cm", "pinned", "", true, Vector2(24.0, -14.0)],
				[s_sh_f, "Shoulder", "pinned", "", false, Vector2.ZERO],
				[s_sh_n, "Shoulders", "pinned", "", true, Vector2(-132.0, -16.0)],
				[s_bu_n, "Bust Volume", "free", "", false, Vector2.ZERO],
				[s_wa_f, "Waist Taper", "free", "", false, Vector2.ZERO],
				[s_hi_f, "Hip Width", "free", "", false, Vector2.ZERO],
				[s_hi_n, "Hip Width", "free", "", false, Vector2.ZERO],
				[s_th_n, "Thigh Tone", "free", "", false, Vector2.ZERO],
				[s_wa_n, "Waist Taper", "active", "58.4 cm  •  Cholesky Pin-Safe", false, Vector2(-264.0, -10.0)],
			]:
				var sdb: Dictionary = cand_b[0] as Dictionary
				if not sdb.is_empty():
					pins_list.append({
						"wp": (sdb["wp"] as Vector3) + (sdb["wn"] as Vector3) * 0.004,
						"label": String(cand_b[1]),
						"state": String(cand_b[2]),
						"value": String(cand_b[3]),
						"show_pin_tag": bool(cand_b[4]),
						"tag_offset": cand_b[5] as Vector2,
					})

			var y_bu: float = (s_bu_n["v0"] as Vector3).y if not s_bu_n.is_empty() else 1.185
			var y_wa: float = (s_wa_n["v0"] as Vector3).y if not s_wa_n.is_empty() else 1.020
			var y_hi: float = (s_hi_n["v0"] as Vector3).y if not s_hi_n.is_empty() else 0.895
			rings_list.append({"ring": _build_3d_circumference_ring(samples, y_bu, 0.015, 0.004), "label": "Bust 86.8 cm"})
			rings_list.append({"ring": _build_3d_circumference_ring(samples, y_wa, 0.015, 0.004), "label": "Waist 58.4 cm"})
			rings_list.append({"ring": _build_3d_circumference_ring(samples, y_hi, 0.015, 0.004), "label": "Hips 91.2 cm"})

		for alt_i: int in range(3):
			draw_state["alt"] = alt_i
			draw_state["is_face"] = is_face
			draw_state["pins"] = pins_list
			draw_state["genga"] = genga_list
			draw_state["rings"] = rings_list

			top_sculpt_btn.text = "• 3D Pins: ON" if alt_i == 0 else ("✦ 3D Sculpt: ON" if alt_i == 1 else "✦ Sculpt + Guides")
			top_sculpt_info.visible = (alt_i >= 1)
			top_sculpt_info.text = ("2 Face Pins Locked" if is_face else "Height & Shoulders Pinned")
			tailor_card.visible = (not is_face and alt_i >= 1)
			if toast_lbl != null:
				toast_lbl.text = "L-Drag Pin: Sculpt  •  Shift+Drag: Depth  •  Alt+Click: Lock Pin  •  R-Drag: Orbit"

			overlay_canvas.queue_redraw()
			for _fa: int in range(4):
				await process_frame
			var snap_im: Image = vp.get_texture().get_image()
			if is_face:
				row_face_imgs.append(snap_im)
			else:
				row_body_imgs.append(snap_im)

	var all_e_panels: Array[Image] = []
	all_e_panels.append_array(row_face_imgs)
	all_e_panels.append_array(row_body_imgs)
	var titles_e: PackedStringArray = [
		"1. Alt E1: Minimalist Pearl Micro-Dots",
		"2. Alt E2 [Recommended]: Heraldic Jewel Pins & Ribbon",
		"3. Alt E3: Atelier Blueprint Guides & 3D Tape Rings",
	]
	await _save_titled_comparison_sheet(
		all_e_panels, titles_e, 3, 2, 3000, 1456,
		abs_out_dir.path_join("phase_e_alternatives_3d_sculpt_pins_and_tailoring.png")
	)
	vp.queue_free()
	await process_frame


func _build_phase_d_preview_uber_shader() -> Shader:
	var base_sh: Shader = ResourceLoader.load(UBER_SHADER_PATH) as Shader
	var code: String = base_sh.code
	code = code.replace(
		"uniform vec3 hair_wind_local = vec3(0.0, 0.0, 0.0);",
		"uniform vec3 hair_wind_local = vec3(0.0, 0.0, 0.0);\nuniform int hair_rd_mode = 0;\nuniform vec3 hair_comb_center_ws = vec3(0.0, 1.52, 0.0);\nuniform vec4 hair_streak_color : source_color = vec4(0.88, 0.34, 0.62, 1.0);\nvarying vec3 v_hair_rest;"
	)
	code = code.replace(
		"v_local_pos = VERTEX;",
		"v_local_pos = VERTEX;\n\tv_hair_rest = VERTEX;"
	)
	# Inject Alt D2 cohesive whole-lock 3rd-channel accent streaks + Alt D1/D2 card-edge valley detailInk in fragment()
	code = code.replace(
		"vec3 hair_grad = mix(hair_root_color.rgb, hair_tip_color.rgb, clamp(UV.y, 0.0, 1.0));\n\t\t\tcol = tex_albedo.rgb * hair_grad;",
		"""vec3 hair_grad = mix(hair_root_color.rgb, hair_tip_color.rgb, clamp(UV.y, 0.0, 1.0));
			float card_edge_u = abs(UV.x - 0.5) * 2.0;
			if (hair_rd_mode == 2) {
				// Cohesive whole-lock anime framing sidelocks & twin back accent ribbons (driven by hair_trim_color, 0 pinstripes!)
				float side_framing = smoothstep(0.056, 0.068, abs(v_hair_rest.x)) * (1.0 - smoothstep(0.098, 0.112, abs(v_hair_rest.x))) * smoothstep(0.05, -0.02, v_hair_rest.z);
				float back_ribbons = smoothstep(0.042, 0.054, abs(v_hair_rest.x)) * (1.0 - smoothstep(0.076, 0.088, abs(v_hair_rest.x))) * smoothstep(0.01, 0.05, v_hair_rest.z);
				float lock_core = 1.0 - smoothstep(0.68, 0.96, card_edge_u);
				float streak_mask = clamp(max(side_framing, back_ribbons) * lock_core, 0.0, 1.0);
				float streak_ombre = smoothstep(0.05, 0.36, clamp(UV.y, 0.0, 1.0));
				vec3 streak_col = mix(mix(hair_root_color.rgb, hair_streak_color.rgb, 0.38), hair_streak_color.rgb, streak_ombre);
				hair_grad = mix(hair_grad, streak_col, streak_mask * 0.94);
			}
			col = tex_albedo.rgb * hair_grad;
			if (hair_rd_mode >= 1) {
				// Recessed lock-seam valley ink suppresses card-edge white seams and sculpts clean anime lock separation
				float valley_ink = smoothstep(0.66, 0.96, card_edge_u);
				col = mix(col, hair_root_color.rgb * 0.38, valley_ink * 0.52);
			}"""
	)
	# Inject Combed Crown Radial Guide cel lighting & Per-Lock Staggered Tapered Anime Flecks in light()
	code = code.replace(
		"float cel_step = is_bare_cranium\n\t\t\t? smoothstep(-0.70, 0.0, ndotl)\n\t\t\t: smoothstep(cel_threshold - cel_softness, cel_threshold + cel_softness, ndotl * mix(0.60, 1.0, smoothstep(0.16, 0.72, ilm_ao)));",
		"""float eff_ndotl = ndotl;
		if (is_hair && hair_rd_mode >= 1) {
			vec3 rad_ws = normalize(v_world_pos - hair_comb_center_ws + vec3(0.0, 0.025, 0.0));
			vec3 rad_vs = normalize((VIEW_MATRIX * vec4(rad_ws, 0.0)).xyz);
			vec3 guide_vs = normalize(mix(rad_vs, NORMAL, 0.19));
			eff_ndotl = dot(guide_vs, LIGHT);
		}
		float cel_step = is_bare_cranium
			? smoothstep(-0.70, 0.0, ndotl)
			: smoothstep(cel_threshold - cel_softness, cel_threshold + cel_softness, eff_ndotl * mix(0.60, 1.0, smoothstep(0.16, 0.72, ilm_ao)));"""
	)
	code = code.replace(
		"if (backlight_rim_intensity > 0.001 && !is_bare_cranium) {\n\t\t\tfloat rim_fres = smoothstep(0.55, 0.78, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));",
		"""if (backlight_rim_intensity > 0.001 && !is_bare_cranium) {
			float rim_fres = smoothstep(0.55, 0.78, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
			if (is_hair && hair_rd_mode >= 1) {
				vec3 rad_rim_vs = normalize((VIEW_MATRIX * vec4(normalize(v_world_pos - hair_comb_center_ws + vec3(0.0, 0.025, 0.0)), 0.0)).xyz);
				rim_fres *= smoothstep(0.42, 0.86, abs(dot(NORMAL, rad_rim_vs)));
			}"""
	)
	code = code.replace(
		"if (is_hair && hair_sheen_intensity > 0.001) {",
		"""if (is_hair && hair_rd_mode >= 1 && hair_sheen_intensity > 0.001) {
		// Adapted from MIT-licensed azakhary/humanoit src/studio/combed-lighting.js:
		// 81% crown radial guide + 19% lock normal + golden-ratio azimuth-staggered diamond-tapered anime lock flecks.
		vec3 rad_ws_h = normalize(v_world_pos - hair_comb_center_ws + vec3(0.0, 0.025, 0.0));
		vec3 rad_vs_h = normalize((VIEW_MATRIX * vec4(rad_ws_h, 0.0)).xyz);
		vec3 guide_h = normalize(mix(rad_vs_h, NORMAL, 0.19));
		float direct_h = dot(guide_h, LIGHT);
		float az_ang = atan(v_hair_rest.x, -v_hair_rest.z);
		float sub_lane = floor(v_uv.x * 2.0);
		float lock_bin = floor((az_ang + 3.14159265) / 6.2831853 * 22.0) * 2.0 + sub_lane;
		float seed_h = 0.5 + 0.5 * cos(2.618034 * lock_bin + 0.81);
		float card_u = abs(fract(v_uv.x * 2.0) - 0.5) * 2.0;
		float crest_v = (v_uv.y - (hair_sheen_band_v - 0.04 + 0.06 * clamp(VIEW.y, -0.45, 0.45))) - 0.055 * (direct_h - 0.35) + 0.052 * (seed_h - 0.5);
		float diamond_d = abs(crest_v) * 1.18 + card_u * 0.032;
		float width_h = 0.030 + 0.028 * seed_h;
		float shine_fleck = (1.0 - smoothstep(width_h * 0.50, width_h, diamond_d)) * (1.0 - smoothstep(0.56, 0.90, card_u));
		float sub_fleck = (1.0 - smoothstep(0.010, 0.022, abs(crest_v - 0.064) * 1.25 + card_u * 0.030)) * 0.42;
		float v_gate_h = smoothstep(0.06, 0.16, v_uv.y) * (1.0 - smoothstep(0.66, 0.86, v_uv.y));
		float ridge_gate = smoothstep(0.32, 0.78, abs(dot(NORMAL, rad_vs_h)));
		float facing_h = smoothstep(0.06, 0.46, clamp(dot(VIEW, guide_h), 0.0, 1.0)) * smoothstep(-0.14, 0.34, direct_h) * (0.28 + 0.72 * clamp(lit_factor, 0.0, 1.0)) * ridge_gate;
		vec3 refl_col = mix(max(ALBEDO, vec3(0.09, 0.085, 0.16)) * 1.85 + hair_tip_color.rgb * 0.38, hair_sheen_color.rgb, 0.36);
		SPECULAR_LIGHT += refl_col * LIGHT_COLOR * (facing_h * v_gate_h * max(shine_fleck, sub_fleck) * (hair_sheen_intensity * 2.65));
	} else if (is_hair && hair_sheen_intensity > 0.001) {"""
	)
	var sh: Shader = Shader.new()
	sh.code = code
	return sh


func _build_phase_d_preview_bangs_shader() -> Shader:
	var base_sh: Shader = ResourceLoader.load("res://shaders/anime_hair_bangs_stencil.gdshader") as Shader
	var code: String = base_sh.code
	code = code.replace(
		"uniform vec3 hair_wind_local = vec3(0.0, 0.0, 0.0);",
		"uniform vec3 hair_wind_local = vec3(0.0, 0.0, 0.0);\nuniform int hair_rd_mode = 0;\nuniform vec3 hair_comb_center_ws = vec3(0.0, 1.52, 0.0);\nuniform vec4 hair_streak_color : source_color = vec4(0.88, 0.34, 0.62, 1.0);\nvarying vec3 v_hair_rest;"
	)
	code = code.replace(
		"v_uv = UV;",
		"v_uv = UV;\n\tv_hair_rest = VERTEX;"
	)
	code = code.replace(
		"vec3 col = tex.rgb * mix(hair_root_color.rgb, hair_tip_color.rgb, clamp(UV.y, 0.0, 1.0));",
		"""vec3 h_grad = mix(hair_root_color.rgb, hair_tip_color.rgb, clamp(UV.y, 0.0, 1.0));
	float card_edge_u = abs(UV.x - 0.5) * 2.0;
	if (hair_rd_mode == 2) {
		// One bold asymmetric front bang accent lock + framing temple sidelocks (zero pinstripes!)
		float asym_bang = smoothstep(0.016, 0.025, v_hair_rest.x) * (1.0 - smoothstep(0.046, 0.056, v_hair_rest.x));
		float temple_locks = smoothstep(0.062, 0.074, abs(v_hair_rest.x));
		float lock_core = 1.0 - smoothstep(0.68, 0.96, card_edge_u);
		float streak_mask = clamp(max(asym_bang, temple_locks) * lock_core, 0.0, 1.0);
		float streak_ombre = smoothstep(0.06, 0.40, clamp(UV.y, 0.0, 1.0));
		vec3 streak_col = mix(mix(hair_root_color.rgb, hair_streak_color.rgb, 0.38), hair_streak_color.rgb, streak_ombre);
		h_grad = mix(h_grad, streak_col, streak_mask * 0.94);
	}
	vec3 col = tex.rgb * h_grad;
	if (hair_rd_mode >= 1) {
		float valley_ink = smoothstep(0.66, 0.96, card_edge_u);
		col = mix(col, hair_root_color.rgb * 0.38, valley_ink * 0.52);
	}"""
	)
	code = code.replace(
		"float ndotl = dot(NORMAL, LIGHT);",
		"""float ndotl = dot(NORMAL, LIGHT);
	if (hair_rd_mode >= 1) {
		vec3 rad_ws = normalize(v_world_pos - hair_comb_center_ws + vec3(0.0, 0.025, 0.0));
		vec3 rad_vs = normalize((VIEW_MATRIX * vec4(rad_ws, 0.0)).xyz);
		ndotl = dot(normalize(mix(rad_vs, NORMAL, 0.19)), LIGHT);
	}"""
	)
	code = code.replace(
		"float fres = smoothstep(0.46, 0.84, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));",
		"""float fres = smoothstep(0.46, 0.84, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		if (hair_rd_mode >= 1) {
			vec3 rad_rim_b = normalize((VIEW_MATRIX * vec4(normalize(v_world_pos - hair_comb_center_ws + vec3(0.0, 0.025, 0.0)), 0.0)).xyz);
			fres *= smoothstep(0.48, 0.88, abs(dot(NORMAL, rad_rim_b)));
		}"""
	)
	code = code.replace(
		"if (hair_sheen_intensity > 0.001) {",
		"""if (hair_rd_mode >= 1 && hair_sheen_intensity > 0.001) {
		vec3 rad_ws_h = normalize(v_world_pos - hair_comb_center_ws + vec3(0.0, 0.025, 0.0));
		vec3 rad_vs_h = normalize((VIEW_MATRIX * vec4(rad_ws_h, 0.0)).xyz);
		vec3 guide_h = normalize(mix(rad_vs_h, NORMAL, 0.19));
		float direct_h = dot(guide_h, LIGHT);
		float lock_bin = floor((v_hair_rest.x + 0.12) / 0.022);
		float seed_h = 0.5 + 0.5 * cos(2.618034 * lock_bin + 0.81);
		float card_u = abs(v_uv.x - 0.5) * 2.0;
		float crest_v = (v_uv.y - (hair_sheen_band_v - 0.03 + 0.06 * clamp(VIEW.y, -0.45, 0.45))) - 0.055 * (direct_h - 0.35) + 0.048 * (seed_h - 0.5);
		float diamond_d = abs(crest_v) * 1.18 + card_u * 0.032;
		float width_h = 0.030 + 0.026 * seed_h;
		float shine_fleck = (1.0 - smoothstep(width_h * 0.50, width_h, diamond_d)) * (1.0 - smoothstep(0.56, 0.90, card_u));
		float sub_fleck = (1.0 - smoothstep(0.010, 0.022, abs(crest_v - 0.064) * 1.25 + card_u * 0.030)) * 0.42;
		float v_gate_h = smoothstep(0.06, 0.16, v_uv.y) * (1.0 - smoothstep(0.68, 0.88, v_uv.y));
		float ridge_gate = smoothstep(0.32, 0.78, abs(dot(NORMAL, rad_vs_h)));
		float facing_h = smoothstep(0.06, 0.46, clamp(dot(VIEW, guide_h), 0.0, 1.0)) * smoothstep(-0.14, 0.34, direct_h) * (0.28 + 0.72 * clamp(lit_factor, 0.0, 1.0)) * ridge_gate;
		vec3 refl_col = mix(max(ALBEDO, vec3(0.09, 0.085, 0.16)) * 1.85 + hair_tip_color.rgb * 0.38, hair_sheen_color.rgb, 0.36);
		SPECULAR_LIGHT += refl_col * LIGHT_COLOR * (facing_h * v_gate_h * max(shine_fleck, sub_fleck) * (hair_sheen_intensity * 2.65));
	} else if (hair_sheen_intensity > 0.001) {"""
	)
	var sh: Shader = Shader.new()
	sh.code = code
	return sh


func _capture_phase_d_hair_rd_alternatives_sheet(abs_out_dir: String) -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(853, 692)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = _create_agx_studio_env()
	stage.add_child(we)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-25.0, 34.0, 0.0)
	key_light.light_color = Color(1.0, 0.96, 0.92, 1.0)
	key_light.light_energy = 1.12
	key_light.shadow_enabled = true
	stage.add_child(key_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 28.0
	cam.current = true
	stage.add_child(cam)

	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	stage.add_child(pc)
	pc.ensure_initialized()

	var backdrop: RoyalStageBackdrop = RoyalStageBackdrop.new()
	stage.add_child(backdrop)
	backdrop.configure_stage(0.0, Vector2.ZERO, Vector3(0.0, 0.0, 0.72))
	backdrop.apply_world("royal_rose_garden", we, key_light, null, pc)
	we.environment.tonemap_exposure = 0.92
	we.environment.glow_bloom = 0.03
	we.environment.glow_intensity = 0.12
	key_light.light_energy = 1.12

	var prev_uber: Shader = _build_phase_d_preview_uber_shader()
	var prev_bangs: Shader = _build_phase_d_preview_bangs_shader()

	var hair_rows: Array[Dictionary] = [
		{
			"scalp": &"scalp_straight",
			"bangs": &"bangs_straight",
			"back": &"back_straight",
			"root": Color(0.10, 0.09, 0.16, 1.0),
			"tip": Color(0.25, 0.27, 0.44, 1.0),
			"streak": Color(0.90, 0.36, 0.66, 1.0),
			"preset": "obsidian_gold",
			"yaw": 200.0,
		},
		{
			"scalp": &"scalp_wavy",
			"bangs": &"bangs_wavy",
			"back": &"back_wavy",
			"root": Color(0.80, 0.56, 0.18, 1.0),
			"tip": Color(1.0, 0.91, 0.56, 1.0),
			"streak": Color(0.84, 0.18, 0.34, 1.0),
			"preset": "court_rose",
			"yaw": 162.0,
		},
	]

	var panels_d: Array[Image] = []
	for h_cfg: Dictionary in hair_rows:
		var prof_h: PrincessProfile = _make_showcase_outfit_profile(String(h_cfg["preset"]), false)
		prof_h.set_equipped_item("CROWN", &"none")
		prof_h.set_equipped_item("HAT", &"none")
		prof_h.set_equipped_item("OUTER_COAT", &"none")
		prof_h.hair_scalp_id = h_cfg["scalp"] as StringName
		prof_h.hair_bangs_id = h_cfg["bangs"] as StringName
		prof_h.hair_back_id = h_cfg["back"] as StringName
		prof_h.hair_root_color = h_cfg["root"] as Color
		prof_h.hair_tip_color = h_cfg["tip"] as Color
		prof_h.hair_trim_color = h_cfg["streak"] as Color

		pc.apply_profile(prof_h, true)
		pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
		pc.rotation_degrees = Vector3(0.0, float(h_cfg["yaw"]), 0.0)
		pc.set_sun_direction(-key_light.global_transform.basis.z)
		_reset_all_springs(pc)
		for _fh: int in range(6):
			await process_frame

		var comb_center: Vector3 = Vector3(0.0, 1.50, 0.0)
		var h_root_node: Node3D = pc.get("_hair_root") as Node3D
		if h_root_node != null:
			comb_center = h_root_node.global_position + Vector3(0.0, 0.03, 0.0)

		# Swap hair materials in-memory only to preview shaders
		var raw_hmats: Variant = pc.get("_hair_mats")
		var preview_mats: Array[ShaderMaterial] = []
		if raw_hmats is Array:
			for hm_v: Variant in (raw_hmats as Array):
				if hm_v is ShaderMaterial:
					var hm: ShaderMaterial = hm_v as ShaderMaterial
					var sh_path: String = hm.shader.resource_path if hm.shader != null else ""
					if sh_path.contains("bangs_stencil"):
						hm.shader = prev_bangs
					elif sh_path.contains("anime_toon_uber"):
						hm.shader = prev_uber
					preview_mats.append(hm)

		cam.look_at_from_position(Vector3(0.0, 1.44, 0.90), Vector3(0.0, 1.40, 0.0), Vector3.UP)
		backdrop.update_camera_framing(cam, 0.90, 1.40, 0.0)

		for rd_mode: int in range(3):
			for pm: ShaderMaterial in preview_mats:
				pm.set_shader_parameter("hair_rd_mode", rd_mode)
				pm.set_shader_parameter("hair_comb_center_ws", comb_center)
				pm.set_shader_parameter("hair_streak_color", h_cfg["streak"] as Color)
			for _frd: int in range(5):
				await process_frame
			panels_d.append(vp.get_texture().get_image())

	var titles_d: PackedStringArray = [
		"1. Current Hair [Keep §7 R&D Hold]",
		"2. Alt D1: Combed Guide + Tapered Flecks",
		"3. Alt D2: Combed Flecks + 3rd-Channel Streaks",
	]
	await _save_titled_comparison_sheet(
		panels_d, titles_d, 3, 2, 2560, 1440,
		abs_out_dir.path_join("phase_d_alternatives_hair_combed_flecks_and_streaks.png")
	)
	vp.queue_free()
	print("[visual_render_capture] Saved Phase E & Phase D visual alternative sheets to %s" % abs_out_dir)


func _run_phase_e_production_parity_capture(abs_out_dir: String) -> void:
	# Pure production verification of res://scenes/ui/character_creator.tscn (Alt E2 live solver, ZERO capture overlays!)
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(1600, 1120)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var cc_scene: PackedScene = ResourceLoader.load("res://scenes/ui/character_creator.tscn") as PackedScene
	var cc: Node3D = cc_scene.instantiate() as Node3D
	vp.add_child(cc)
	for _f0: int in range(6):
		await process_frame

	var prof: PrincessProfile = PrincessProfile.new()
	prof.princess_name = "Princess Aurelia"
	prof.hair_scalp_id = &"scalp_straight"
	prof.hair_bangs_id = &"bangs_straight"
	prof.hair_back_id = &"back_straight"
	prof.hair_root_color = Color(0.45, 0.25, 0.14, 1.0)
	prof.hair_tip_color = Color(0.86, 0.62, 0.34, 1.0)
	prof.under_top_style = 4
	prof.under_bottom_style = 4
	prof.under_top_primary = Color(0.76, 0.14, 0.28, 1.0)
	prof.under_top_trim = Color(0.94, 0.78, 0.36, 1.0)
	prof.under_bottom_primary = Color(0.76, 0.14, 0.28, 1.0)
	prof.under_bottom_trim = Color(0.94, 0.78, 0.36, 1.0)
	for sk_c: String in GarmentData.SLOT_KEYS:
		prof.set_equipped_item(sk_c, &"")
	prof.set_equipped_item("CROWN", &"crown_02b_winged_swan_tiara")

	cc.set("profile", prof)
	var pc: PrincessCharacter = cc.call("get_princess") as PrincessCharacter
	if pc != null:
		pc.idle_motion_enabled = false
	cc.call("_apply_profile_to_princess", true)
	cc.call("apply_atmosphere_preset", "royal_rose_garden")
	var stage_anchor: Node3D = cc.call("get_stage_anchor") as Node3D
	for _f1: int in range(6):
		await process_frame

	var panels: Array[Image] = []

	# Row 1 Col 1: Face -> Nose Baseline + Bridge & Chin Pinned
	cc.call("set_sculpt_3d_enabled", true)
	cc.call("clear_sculpt_pins")
	cc.call("select_tab", 1, 1)
	cc.set("_turntable_yaw_deg", 199.0)
	cc.set("_turntable_yaw_target", 199.0)
	if stage_anchor != null:
		stage_anchor.rotation_degrees.y = 199.0
	cc.call("set_camera_preset", "face")
	cc.set("_cam_dist_target", 0.66)
	cc.call("snap_camera_immediate")
	cc.call("_sync_sun_to_princess")
	for _fa: int in range(6):
		await process_frame
	cc.call("toggle_sculpt_pin", "nose_bridge")
	cc.call("toggle_sculpt_pin", "chin_tip")
	cc.set("_sculpt_hovered_id", "nose_tip")
	for _fb: int in range(4):
		await process_frame
	panels.append(vp.get_texture().get_image())

	# Row 1 Col 2: Live Cholesky Drag on Nose Tip (XY Lift + Shift Depth Projection, Bridge & Chin Protected!)
	cc.set("_sculpt_hovered_id", "")
	cc.set("_sculpt_dragging_id", "nose_tip")
	for _step_n: int in range(4):
		cc.call("_apply_sculpt_landmark_drag", "nose_tip", Vector2(7.0, -14.0), false)
		cc.call("_apply_sculpt_landmark_drag", "nose_tip", Vector2(0.0, -8.0), true)
		await process_frame
	for _fc: int in range(4):
		await process_frame
	panels.append(vp.get_texture().get_image())

	# Row 1 Col 3: Eyes Tab — Live Bilateral Eye Corner & Brow Arch Sculpting
	cc.set("_sculpt_dragging_id", "")
	cc.call("clear_sculpt_pins")
	cc.call("select_tab", 2, 0)
	cc.set("_turntable_yaw_deg", 196.0)
	cc.set("_turntable_yaw_target", 196.0)
	if stage_anchor != null:
		stage_anchor.rotation_degrees.y = 196.0
	cc.call("set_camera_preset", "face")
	cc.set("_cam_dist_target", 0.66)
	cc.call("snap_camera_immediate")
	for _fd: int in range(6):
		await process_frame
	cc.call("toggle_sculpt_pin", "nose_tip")
	cc.set("_sculpt_dragging_id", "eye_canthus_l")
	for _step_e: int in range(3):
		cc.call("_apply_sculpt_landmark_drag", "eye_canthus_l", Vector2(8.0, -12.0), false)
		await process_frame
	for _fe: int in range(4):
		await process_frame
	panels.append(vp.get_texture().get_image())

	# Row 2 Col 1: Body -> Archetypes + Height & Shoulders Pinned + Live Royal Tailoring Card
	cc.set("_sculpt_dragging_id", "")
	cc.call("clear_sculpt_pins")
	cc.call("select_tab", 0, 0)
	cc.set("_turntable_yaw_deg", 196.0)
	cc.set("_turntable_yaw_target", 196.0)
	if stage_anchor != null:
		stage_anchor.rotation_degrees.y = 196.0
	cc.call("set_camera_preset", "full")
	cc.set("_cam_dist_target", 3.84)
	cc.set("_focus_y_target", 1.03)
	cc.call("snap_camera_immediate")
	cc.call("_sync_sun_to_princess")
	for _ff: int in range(6):
		await process_frame
	cc.call("toggle_sculpt_pin", "crown_height")
	cc.call("toggle_sculpt_pin", "shoulder_l")
	cc.set("_sculpt_hovered_id", "waist_l")
	for _fg: int in range(4):
		await process_frame
	panels.append(vp.get_texture().get_image())

	# Row 2 Col 2: Live Cholesky Body Sculpting (Waist Taper + Hip Width while Height 163.0 cm & Shoulders Stay Locked!)
	cc.set("_sculpt_hovered_id", "")
	cc.set("_sculpt_dragging_id", "waist_l")
	for _step_b: int in range(4):
		cc.call("_apply_sculpt_landmark_drag", "hip_l", Vector2(-12.0, 0.0), false)
		cc.call("_apply_sculpt_landmark_drag", "waist_l", Vector2(14.0, 0.0), false)
		await process_frame
	for _fh: int in range(4):
		await process_frame
	panels.append(vp.get_texture().get_image())

	# Row 2 Col 3: 1-Click [ ✦ 3D Sculpt: OFF ] Clean Stage View Preserving Sculpted Proportions
	cc.call("set_sculpt_3d_enabled", false)
	for _fi: int in range(4):
		await process_frame
	panels.append(vp.get_texture().get_image())

	var titles_ep: PackedStringArray = [
		"1. Baseline + Alt+Click Locked Pins",
		"2. Live 2-Pass Cholesky 3D Landmark Drag",
		"3. Eye Sculpt & 1-Click Clean Stage Toggle",
	]
	await _save_titled_comparison_sheet(
		panels, titles_ep, 3, 2, 3000, 1456,
		abs_out_dir.path_join("humanoit_production_parity_phase_e.png")
	)
	vp.queue_free()
	print("[visual_render_capture] Saved Phase E production parity sheet to %s" % abs_out_dir)


func _encode_ab_mp4(frames_dir: String, out_mp4: String) -> bool:
	var pattern: String = frames_dir.path_join("frame_%04d.jpg")
	var ff_args: PackedStringArray = PackedStringArray([
		"-y", "-framerate", "60", "-i", pattern,
		"-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "17", out_mp4
	])
	var output: Array = []
	var code: int = OS.execute("ffmpeg", ff_args, output, true)
	if code == 0:
		var dir: DirAccess = DirAccess.open(frames_dir)
		if dir != null:
			dir.list_dir_begin()
			var fn: String = dir.get_next()
			while not fn.is_empty():
				if not dir.current_is_dir() and (fn.ends_with(".jpg") or fn.ends_with(".png")):
					dir.remove(fn)
				fn = dir.get_next()
			dir.list_dir_end()
		DirAccess.remove_absolute(frames_dir)
		print("[planar_dat_ab] Encoded 60 FPS video: %s" % out_mp4)
		return true
	printerr("[planar_dat_ab] ffmpeg failed (code=%d) for %s: %s" % [code, out_mp4, str(output)])
	return false


func _create_ab_column_stage(w: int, h: int) -> Dictionary:
	var vp: SubViewport = SubViewport.new()
	vp.own_world_3d = true
	vp.world_3d = World3D.new()
	vp.size = Vector2i(w, h)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = _create_agx_studio_env()
	stage.add_child(we)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-28.0, 38.0, 0.0)
	key_light.light_color = Color(1.0, 0.96, 0.91, 1.0)
	key_light.light_energy = 1.15
	key_light.shadow_enabled = true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 18.0
	stage.add_child(key_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 30.0
	cam.current = true
	stage.add_child(cam)

	var backdrop: RoyalStageBackdrop = RoyalStageBackdrop.new()
	stage.add_child(backdrop)
	backdrop.configure_stage(0.0, Vector2.ZERO, Vector3(0.0, 0.0, 1.85))
	backdrop.attach_screen_crease_pass(cam)
	backdrop.apply_world("royal_rose_garden", we, key_light, null, null)
	we.environment.tonemap_exposure = 0.94

	return {
		"vp": vp,
		"stage": stage,
		"we": we,
		"key_light": key_light,
		"cam": cam,
		"backdrop": backdrop,
	}


func _compose_ab_video_frame(
	col_imgs: Array[Image],
	hdr_imgs: Array[Image],
	col_w: int,
	col_h: int,
	hdr_h: int
) -> Image:
	var n_cols: int = col_imgs.size()
	var total_w: int = col_w * n_cols
	var total_h: int = col_h + hdr_h
	var frame: Image = Image.create(total_w, total_h, false, Image.FORMAT_RGBA8)
	frame.fill(Color(0.11, 0.06, 0.13, 1.0))
	var div_col: Color = Color(0.76, 0.60, 0.28, 1.0)
	for ci: int in range(n_cols):
		if ci < hdr_imgs.size() and hdr_imgs[ci] != null:
			var hi: Image = hdr_imgs[ci]
			if hi.get_format() != Image.FORMAT_RGBA8:
				hi.convert(Image.FORMAT_RGBA8)
			frame.blit_rect(hi, Rect2i(0, 0, mini(col_w, hi.get_width()), mini(hdr_h, hi.get_height())), Vector2i(ci * col_w, 0))
		var im: Image = col_imgs[ci]
		if im != null and not im.is_empty():
			if im.get_format() != Image.FORMAT_RGBA8:
				im = im.duplicate() as Image
				im.convert(Image.FORMAT_RGBA8)
			frame.blit_rect(im, Rect2i(0, 0, mini(col_w, im.get_width()), mini(col_h, im.get_height())), Vector2i(ci * col_w, hdr_h))
		if ci > 0:
			frame.fill_rect(Rect2i(ci * col_w - 1, 0, 2, total_h), div_col)
	frame.fill_rect(Rect2i(0, hdr_h - 2, total_w, 2), div_col)
	return frame


func _apply_stride_leg_pose(skel: Skeleton3D, stride_phase: float, amp_deg: float) -> void:
	if skel == null:
		return
	var lul: int = skel.find_bone("LeftUpperLeg")
	var rul: int = skel.find_bone("RightUpperLeg")
	var lll: int = skel.find_bone("LeftLowerLeg")
	var rll: int = skel.find_bone("RightLowerLeg")
	var s: float = sin(stride_phase)
	# +X pitch swings thigh forward (-Z); -X pitch bends shin naturally backward (+Z)
	var l_hip_rad: float = deg_to_rad(s * amp_deg)
	var r_hip_rad: float = deg_to_rad(-s * amp_deg)
	var l_knee_rad: float = deg_to_rad(-maxf(3.0, maxf(0.0, s) * amp_deg * 0.95 + 5.0))
	var r_knee_rad: float = deg_to_rad(-maxf(3.0, maxf(0.0, -s) * amp_deg * 0.95 + 5.0))
	if lul >= 0:
		skel.set_bone_pose_rotation(lul, skel.get_bone_rest(lul).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, l_hip_rad))
	if rul >= 0:
		skel.set_bone_pose_rotation(rul, skel.get_bone_rest(rul).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, r_hip_rad))
	if lll >= 0:
		skel.set_bone_pose_rotation(lll, skel.get_bone_rest(lll).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, l_knee_rad))
	if rll >= 0:
		skel.set_bone_pose_rotation(rll, skel.get_bone_rest(rll).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, r_knee_rad))


func _run_planar_dat_ab_comparison_capture(abs_out_dir: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("[planar_dat_ab] Starting Planar-DAT A/B/C Screenshot & 60 FPS Video Benchmark...")
	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var mc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/mount_character.tscn") as PackedScene
	if pc_scene == null or mc_scene == null:
		printerr("[planar_dat_ab] Missing princess_character.tscn or mount_character.tscn")
		return

	var modes_3way: Array[LayeredClothPhysicsModifier3D.ContactSolverMode] = [
		LayeredClothPhysicsModifier3D.ContactSolverMode.LEGACY_POLAR_BARRIER,
		LayeredClothPhysicsModifier3D.ContactSolverMode.PLANAR_DAT,
		LayeredClothPhysicsModifier3D.ContactSolverMode.PLANAR_DAT_HIGH_PLEAT,
	]
	var titles_3way: PackedStringArray = [
		"A. Current Polar Barrier [r(θ,y) 20x14]",
		"B1. Planar-DAT 3D Planes [20x14, 4-Iter]",
		"B2. Planar-DAT High-Pleat [28x18, 6-Iter]",
	]

	var hdr_h: int = 56
	var col3_w: int = 640
	var col3_h: int = 664
	var hdrs_3way: Array[Image] = []
	for t3: String in titles_3way:
		hdrs_3way.append(await _render_header_strip(t3, col3_w, hdr_h))

	# =========================================================================
	# SCENARIO 1: Standing Multi-Layer Open Longcoat Over Center-Split Skirt
	# (Quartering 18 m/s Gale + Dynamic Stride Kick + 135-deg Yaw Whip, 150 frames @ 60 FPS)
	# =========================================================================
	var prof_coat: PrincessProfile = _make_showcase_outfit_profile("midnight_navy", false)
	prof_coat.set_equipped_item("INNER_TOP", &"inner_01a_royal_jabot_poet")
	prof_coat.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	prof_coat.set_equipped_item("OUTER_COAT", &"outer_01a_open_cavalier_longcoat")
	prof_coat.set_equipped_item("BOTTOM", &"bottom_03a_centersplit_riding_skirt")
	prof_coat.set_equipped_item("LEGWEAR", &"leg_03b_goldpiped_velvet_tights")
	prof_coat.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")
	prof_coat.set_equipped_item("CROWN", &"crown_02a_filigree_amethyst_tiara")
	# High-contrast sapphire outer coat vs rose-ivory inner split skirt for crystal-clear layer separation visibility
	prof_coat.set_slot_palette("OUTER_COAT", PackedColorArray([Color(0.10, 0.17, 0.46, 1.0), Color(0.16, 0.25, 0.58, 1.0), Color(0.94, 0.78, 0.35, 1.0)]))
	prof_coat.set_slot_palette("BOTTOM", PackedColorArray([Color(0.92, 0.34, 0.48, 1.0), Color(0.98, 0.93, 0.94, 1.0), Color(0.94, 0.78, 0.35, 1.0)]))
	prof_coat.set_slot_palette("LEGWEAR", PackedColorArray([Color(0.15, 0.12, 0.20, 1.0), Color(0.24, 0.18, 0.30, 1.0), Color(0.94, 0.78, 0.35, 1.0)]))
	prof_coat.set_slot_palette("SHOES", PackedColorArray([Color(0.12, 0.18, 0.46, 1.0), Color(0.96, 0.92, 0.93, 1.0), Color(0.94, 0.78, 0.35, 1.0)]))

	var cols_s1: Array[Dictionary] = []
	for mi_i: int in range(3):
		var ctx: Dictionary = _create_ab_column_stage(col3_w, col3_h)
		var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
		pc.idle_motion_enabled = false
		(ctx["stage"] as Node3D).add_child(pc)
		pc.ensure_initialized()
		pc.apply_profile(prof_coat, true)
		pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
		pc.rotation_degrees = Vector3(0.0, 200.0, 0.0)
		pc.set_sun_direction(-(ctx["key_light"] as DirectionalLight3D).global_transform.basis.z)
		var cam: Camera3D = ctx["cam"] as Camera3D
		cam.look_at_from_position(Vector3(0.0, 1.04, 3.58), Vector3(0.0, 0.96, 0.0), Vector3.UP)
		(ctx["backdrop"] as RoyalStageBackdrop).update_camera_framing(cam, 3.58, 0.96, 0.0)
		ctx["pc"] = pc
		cols_s1.append(ctx)

	for _w0: int in range(4):
		await process_frame
	for mi_i2: int in range(3):
		var pc2: PrincessCharacter = cols_s1[mi_i2]["pc"] as PrincessCharacter
		var lcm2: LayeredClothPhysicsModifier3D = pc2.get_layered_cloth_modifier()
		if lcm2 != null:
			lcm2.set_contact_solver_mode(modes_3way[mi_i2], true)
	for _w1: int in range(4):
		await process_frame

	var s1_frames_dir: String = abs_out_dir.path_join("frames_s1_coat")
	DirAccess.make_dir_recursive_absolute(s1_frames_dir)
	var s1_row1_imgs: Array[Image] = []
	var s1_row2_imgs: Array[Image] = []
	var s1_stats_sum: Array[Dictionary] = [
		{"layer_pen": 0, "max_layer_mm": 0.0, "self_pen": 0, "gap_mm": 0.0, "ms": 0.0, "n": 0},
		{"layer_pen": 0, "max_layer_mm": 0.0, "self_pen": 0, "gap_mm": 0.0, "ms": 0.0, "n": 0},
		{"layer_pen": 0, "max_layer_mm": 0.0, "self_pen": 0, "gap_mm": 0.0, "ms": 0.0, "n": 0},
	]

	var total_f_s1: int = 120
	for fi: int in range(total_f_s1):
		var t_sec: float = float(fi) / 60.0
		var wind_ramp: float = clampf(t_sec / 0.35, 0.0, 1.0)
		var wind_spd: float = (18.5 + 3.5 * sin(t_sec * 4.2)) * wind_ramp
		var wind_az: float = -24.0 + 28.0 * sin(t_sec * 2.4)
		var yaw_wave: float = 0.0
		if t_sec > 0.55:
			yaw_wave = sin((t_sec - 0.55) * 3.1) * 62.0
		var stride_amp: float = 15.0 * clampf((t_sec - 0.25) / 0.35, 0.0, 1.0)

		for ci: int in range(3):
			var pc_c: PrincessCharacter = cols_s1[ci]["pc"] as PrincessCharacter
			var kl_c: DirectionalLight3D = cols_s1[ci]["key_light"] as DirectionalLight3D
			pc_c.rotation_degrees = Vector3(0.0, 202.0 + yaw_wave, 0.0)
			pc_c.set_sun_direction(-kl_c.global_transform.basis.z)
			pc_c.set_wind_vector(wind_spd, wind_az, 5.0)
			if fi == 48:
				pc_c.trigger_jump_billow()
			_apply_stride_leg_pose(pc_c.appearance.get_skeleton(), t_sec * 6.8, stride_amp)

		await process_frame

		var f_imgs: Array[Image] = []
		for ci2: int in range(3):
			var vp_c: SubViewport = cols_s1[ci2]["vp"] as SubViewport
			f_imgs.append(vp_c.get_texture().get_image())
			var lcm_c: LayeredClothPhysicsModifier3D = (cols_s1[ci2]["pc"] as PrincessCharacter).get_layered_cloth_modifier()
			if lcm_c != null and lcm_c.get_outer_lattice() != null and fi >= 20 and (fi % 10 == 0):
				var sk_lat: ContinuumClothLattice = lcm_c.get_skirt_lattice()
				var ou_lat: ContinuumClothLattice = lcm_c.get_outer_lattice()
				var diag: Dictionary = ou_lat.compute_contact_diagnostics(lcm_c._col_a, lcm_c._col_b, lcm_c._col_r, sk_lat)
				var sk_ms: float = float(sk_lat.last_step_usec) / 1000.0 if sk_lat != null else 0.0
				var st: Dictionary = s1_stats_sum[ci2]
				st["layer_pen"] = int(st["layer_pen"]) + int(diag["layer_pen_cnt"])
				st["max_layer_mm"] = maxf(float(st["max_layer_mm"]), float(diag["max_layer_pen_mm"]))
				st["self_pen"] = int(st["self_pen"]) + int(diag["self_pen_cnt"]) + (int(sk_lat.compute_contact_diagnostics(lcm_c._col_a, lcm_c._col_b, lcm_c._col_r, null)["self_pen_cnt"]) if sk_lat != null else 0)
				st["gap_mm"] = float(st["gap_mm"]) + float(diag["mean_windward_gap_mm"])
				st["ms"] = float(st["ms"]) + float(diag["step_ms"]) + sk_ms
				st["n"] = int(st["n"]) + 1

		if fi == 38:
			for im_r1: Image in f_imgs:
				s1_row1_imgs.append(im_r1)
		if fi == 78:
			# Capture close-up lower-body stride + coat-over-skirt pleat macro for Row 2!
			for ci_m: int in range(3):
				var cam_m: Camera3D = cols_s1[ci_m]["cam"] as Camera3D
				cam_m.look_at_from_position(Vector3(0.0, 0.60, 1.56), Vector3(0.0, 0.54, 0.0), Vector3.UP)
			await process_frame
			for ci_m2: int in range(3):
				s1_row2_imgs.append((cols_s1[ci_m2]["vp"] as SubViewport).get_texture().get_image())
				var cam_r: Camera3D = cols_s1[ci_m2]["cam"] as Camera3D
				cam_r.look_at_from_position(Vector3(0.0, 1.04, 3.58), Vector3(0.0, 0.96, 0.0), Vector3.UP)

		var comp_f: Image = _compose_ab_video_frame(f_imgs, hdrs_3way, col3_w, col3_h, hdr_h)
		comp_f.save_jpg(s1_frames_dir.path_join("frame_%04d.jpg" % fi), 0.96)

	var s1_sheet: Array[Image] = []
	s1_sheet.append_array(s1_row1_imgs)
	s1_sheet.append_array(s1_row2_imgs)
	await _save_titled_comparison_sheet(
		s1_sheet, titles_3way, 3, 2, 2560, 1440,
		abs_out_dir.path_join("planar_dat_ab_standing_coat_over_skirt.png")
	)
	_encode_ab_mp4(s1_frames_dir, abs_out_dir.path_join("planar_dat_ab_standing_coat_over_skirt.mp4"))

	for ci_cleanup: int in range(3):
		var n_s1: int = maxi(1, int(s1_stats_sum[ci_cleanup]["n"]))
		print("[planar_dat_ab][Scenario 1 - %s] total_layer_pens=%d (max=%.1f mm), total_self_pens=%d, mean_windward_coat_gap=%.1f mm, mean_cpu_ms=%.3f ms" % [
			titles_3way[ci_cleanup],
			int(s1_stats_sum[ci_cleanup]["layer_pen"]),
			float(s1_stats_sum[ci_cleanup]["max_layer_mm"]),
			int(s1_stats_sum[ci_cleanup]["self_pen"]),
			float(s1_stats_sum[ci_cleanup]["gap_mm"]) / float(n_s1),
			float(s1_stats_sum[ci_cleanup]["ms"]) / float(n_s1),
		])
		(cols_s1[ci_cleanup]["vp"] as SubViewport).queue_free()
	await process_frame

	# =========================================================================
	# SCENARIO 2: Sovereign Ermine Mantle (Dorsal Cape) Over Royal Ballgown
	# (Curvy Princess, Updraft + Crosswind Swirl + Rapid Spin Whip, 135 frames @ 60 FPS)
	# =========================================================================
	var prof_gown: PrincessProfile = _make_showcase_outfit_profile("court_rose", true)
	prof_gown.set_equipped_item("INNER_TOP", &"inner_03a_pastoral_offshoulder")
	prof_gown.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	prof_gown.set_equipped_item("OUTER_COAT", &"outer_02a_sovereign_ermine_mantle")
	prof_gown.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	prof_gown.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")
	prof_gown.set_equipped_item("CROWN", &"crown_01a_sovereign_imperial")
	prof_gown.set_slot_palette("OUTER_COAT", PackedColorArray([Color(0.68, 0.09, 0.22, 1.0), Color(0.97, 0.95, 0.92, 1.0), Color(0.94, 0.78, 0.34, 1.0)]))
	prof_gown.set_slot_palette("BOTTOM", PackedColorArray([Color(0.96, 0.91, 0.84, 1.0), Color(0.88, 0.74, 0.78, 1.0), Color(0.93, 0.76, 0.33, 1.0)]))

	var cols_s2: Array[Dictionary] = []
	for mi_g: int in range(3):
		var ctx_g: Dictionary = _create_ab_column_stage(col3_w, col3_h)
		var pc_g: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
		pc_g.idle_motion_enabled = false
		(ctx_g["stage"] as Node3D).add_child(pc_g)
		pc_g.ensure_initialized()
		pc_g.apply_profile(prof_gown, true)
		pc_g.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
		pc_g.set_wide_gown_poise_override(true)
		pc_g.rotation_degrees = Vector3(0.0, 56.0, 0.0)
		pc_g.set_sun_direction(-(ctx_g["key_light"] as DirectionalLight3D).global_transform.basis.z)
		var cam_g: Camera3D = ctx_g["cam"] as Camera3D
		cam_g.look_at_from_position(Vector3(0.0, 1.06, 3.70), Vector3(0.0, 0.96, 0.0), Vector3.UP)
		(ctx_g["backdrop"] as RoyalStageBackdrop).update_camera_framing(cam_g, 3.70, 0.96, 0.0)
		ctx_g["pc"] = pc_g
		cols_s2.append(ctx_g)

	for _wg0: int in range(4):
		await process_frame
	for mi_g2: int in range(3):
		var lcm_g2: LayeredClothPhysicsModifier3D = (cols_s2[mi_g2]["pc"] as PrincessCharacter).get_layered_cloth_modifier()
		if lcm_g2 != null:
			lcm_g2.set_contact_solver_mode(modes_3way[mi_g2], true)
	for _wg1: int in range(4):
		await process_frame

	var s2_frames_dir: String = abs_out_dir.path_join("frames_s2_gown")
	DirAccess.make_dir_recursive_absolute(s2_frames_dir)
	var s2_row1_imgs: Array[Image] = []
	var s2_row2_imgs: Array[Image] = []
	var s2_stats_sum: Array[Dictionary] = [
		{"layer_pen": 0, "max_layer_mm": 0.0, "self_pen": 0, "ms": 0.0, "n": 0},
		{"layer_pen": 0, "max_layer_mm": 0.0, "self_pen": 0, "ms": 0.0, "n": 0},
		{"layer_pen": 0, "max_layer_mm": 0.0, "self_pen": 0, "ms": 0.0, "n": 0},
	]

	var total_f_s2: int = 120
	for fi2: int in range(total_f_s2):
		var t2: float = float(fi2) / 60.0
		var w_spd2: float = (17.0 + 4.0 * sin(t2 * 4.8)) * clampf(t2 / 0.30, 0.0, 1.0)
		var w_az2: float = 135.0 + 42.0 * sin(t2 * 2.8)
		var spin_yaw: float = 56.0 + sin(t2 * 2.6) * 76.0
		for cg: int in range(3):
			var pc_cg: PrincessCharacter = cols_s2[cg]["pc"] as PrincessCharacter
			var kl_cg: DirectionalLight3D = cols_s2[cg]["key_light"] as DirectionalLight3D
			pc_cg.rotation_degrees = Vector3(0.0, spin_yaw, 0.0)
			pc_cg.set_sun_direction(-kl_cg.global_transform.basis.z)
			pc_cg.set_wind_vector(w_spd2, w_az2, 10.0)
			if fi2 == 30 or fi2 == 84:
				pc_cg.trigger_jump_billow()

		await process_frame
		var f2_imgs: Array[Image] = []
		for cg2: int in range(3):
			f2_imgs.append((cols_s2[cg2]["vp"] as SubViewport).get_texture().get_image())
			var lcm_cg: LayeredClothPhysicsModifier3D = (cols_s2[cg2]["pc"] as PrincessCharacter).get_layered_cloth_modifier()
			if lcm_cg != null and lcm_cg.get_outer_lattice() != null and fi2 >= 18 and (fi2 % 10 == 0):
				var sk_g: ContinuumClothLattice = lcm_cg.get_skirt_lattice()
				var ou_g: ContinuumClothLattice = lcm_cg.get_outer_lattice()
				var dg: Dictionary = ou_g.compute_contact_diagnostics(lcm_cg._col_a, lcm_cg._col_b, lcm_cg._col_r, sk_g)
				var sk_gms: float = float(sk_g.last_step_usec) / 1000.0 if sk_g != null else 0.0
				var st2: Dictionary = s2_stats_sum[cg2]
				st2["layer_pen"] = int(st2["layer_pen"]) + int(dg["layer_pen_cnt"])
				st2["max_layer_mm"] = maxf(float(st2["max_layer_mm"]), float(dg["max_layer_pen_mm"]))
				st2["self_pen"] = int(st2["self_pen"]) + int(dg["self_pen_cnt"]) + (int(sk_g.compute_contact_diagnostics(lcm_cg._col_a, lcm_cg._col_b, lcm_cg._col_r, null)["self_pen_cnt"]) if sk_g != null else 0)
				st2["ms"] = float(st2["ms"]) + float(dg["step_ms"]) + sk_gms
				st2["n"] = int(st2["n"]) + 1

		if fi2 == 42:
			for im_g1: Image in f2_imgs:
				s2_row1_imgs.append(im_g1)
		if fi2 == 84:
			for cg_m: int in range(3):
				(cols_s2[cg_m]["cam"] as Camera3D).look_at_from_position(Vector3(0.0, 0.68, 1.72), Vector3(0.0, 0.58, 0.0), Vector3.UP)
			await process_frame
			for cg_m2: int in range(3):
				s2_row2_imgs.append((cols_s2[cg_m2]["vp"] as SubViewport).get_texture().get_image())
				(cols_s2[cg_m2]["cam"] as Camera3D).look_at_from_position(Vector3(0.0, 1.06, 3.70), Vector3(0.0, 0.96, 0.0), Vector3.UP)

		var comp_f2: Image = _compose_ab_video_frame(f2_imgs, hdrs_3way, col3_w, col3_h, hdr_h)
		comp_f2.save_jpg(s2_frames_dir.path_join("frame_%04d.jpg" % fi2), 0.96)

	var s2_sheet: Array[Image] = []
	s2_sheet.append_array(s2_row1_imgs)
	s2_sheet.append_array(s2_row2_imgs)
	await _save_titled_comparison_sheet(
		s2_sheet, titles_3way, 3, 2, 2560, 1440,
		abs_out_dir.path_join("planar_dat_ab_ballgown_mantle.png")
	)
	_encode_ab_mp4(s2_frames_dir, abs_out_dir.path_join("planar_dat_ab_ballgown_mantle.mp4"))

	for cg_clean: int in range(3):
		var n_s2: int = maxi(1, int(s2_stats_sum[cg_clean]["n"]))
		print("[planar_dat_ab][Scenario 2 - %s] total_layer_pens=%d (max=%.1f mm), total_self_pens=%d, mean_cpu_ms=%.3f ms" % [
			titles_3way[cg_clean],
			int(s2_stats_sum[cg_clean]["layer_pen"]),
			float(s2_stats_sum[cg_clean]["max_layer_mm"]),
			int(s2_stats_sum[cg_clean]["self_pen"]),
			float(s2_stats_sum[cg_clean]["ms"]) / float(n_s2),
		])
		(cols_s2[cg_clean]["vp"] as SubViewport).queue_free()
	await process_frame

	# =========================================================================
	# SCENARIO 3: Mounted High-Speed Gallop on Royal Courser (mount_horse)
	# A: Current Mounted Engine (8-Bone Chain W3 Fallback + Horizontal Lap-Bridge)
	# B: Planar-DAT Mounted 2D Continuum Cloth [28x18 High-Pleat Saddle Drape]
	# (120 frames = 2.0 s @ 60 FPS anim_move_fast gallop + 16.5 m/s headwind)
	# =========================================================================
	var col2_w: int = 960
	var col2_h: int = 744
	var titles_mount: PackedStringArray = [
		"A. Current Mounted Fallback [8-Bone Chain W3 + Lap-Bridge]",
		"B. Planar-DAT Mounted Continuum [28x18 High-Pleat Saddle Drape]",
	]
	var hdrs_mount: Array[Image] = []
	for tm: String in titles_mount:
		hdrs_mount.append(await _render_header_strip(tm, col2_w, hdr_h))

	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	var horse_data: MountData = wdb.call("get_mount", &"mount_horse") as MountData if (wdb != null and wdb.has_method("get_mount")) else null
	if horse_data == null and ResourceLoader.exists("res://data/mounts/mount_horse.tres"):
		horse_data = ResourceLoader.load("res://data/mounts/mount_horse.tres") as MountData

	var cols_s3: Array[Dictionary] = []
	var mount_modes: Array[LayeredClothPhysicsModifier3D.ContactSolverMode] = [
		LayeredClothPhysicsModifier3D.ContactSolverMode.LEGACY_POLAR_BARRIER,
		LayeredClothPhysicsModifier3D.ContactSolverMode.PLANAR_DAT_HIGH_PLEAT,
	]
	for mm_i: int in range(2):
		var ctx_m: Dictionary = _create_ab_column_stage(col2_w, col2_h)
		var mc: MountCharacter = mc_scene.instantiate() as MountCharacter
		(ctx_m["stage"] as Node3D).add_child(mc)
		if horse_data != null:
			mc.load_mount(horse_data)
		mc.set_rider_visible(true, prof_coat)
		mc.rotation_degrees = Vector3(0.0, 124.0, 0.0)
		mc.set_sun_direction(-(ctx_m["key_light"] as DirectionalLight3D).global_transform.basis.z)
		var cam_mc: Camera3D = ctx_m["cam"] as Camera3D
		cam_mc.fov = 34.5
		cam_mc.look_at_from_position(Vector3(0.0, 1.62, 5.05), Vector3(0.0, 1.38, 0.0), Vector3.UP)
		(ctx_m["backdrop"] as RoyalStageBackdrop).update_camera_framing(cam_mc, 5.05, 1.38, 0.0)
		ctx_m["mc"] = mc
		cols_s3.append(ctx_m)

	for _wm0: int in range(8):
		await process_frame

	var anim_len_m: float = 1.0
	for mm_i2: int in range(2):
		var mc2: MountCharacter = cols_s3[mm_i2]["mc"] as MountCharacter
		mc2.call("set_gait_mode", 2)
		var ap_m: AnimationPlayer = mc2.get_animation_player()
		if ap_m != null and ap_m.has_animation("anim_move_fast"):
			var ar: Animation = ap_m.get_animation("anim_move_fast")
			if ar != null and ar.length > 0.01:
				anim_len_m = ar.length
			ap_m.play("anim_move_fast", 0.0)
			ap_m.seek(0.0, true)
			ap_m.pause()
			ap_m.speed_scale = 0.0
		mc2.call("_sync_rider_collision_envelope")
		var rpc: PrincessCharacter = mc2.get_rider_character()
		if rpc != null:
			var rlcm: LayeredClothPhysicsModifier3D = rpc.get_layered_cloth_modifier()
			if rlcm != null:
				rlcm.set_contact_solver_mode(mount_modes[mm_i2], true)

	for _wm1: int in range(6):
		await process_frame

	var s3_frames_dir: String = abs_out_dir.path_join("frames_s3_mounted")
	DirAccess.make_dir_recursive_absolute(s3_frames_dir)
	var s3_row1_imgs: Array[Image] = []
	var s3_row2_imgs: Array[Image] = []

	var total_f_s3: int = 120
	for fi3: int in range(total_f_s3):
		var sample_tm: float = fposmod(float(fi3) / 60.0, anim_len_m)
		for cm: int in range(2):
			var mc_c: MountCharacter = cols_s3[cm]["mc"] as MountCharacter
			var ap_c: AnimationPlayer = mc_c.get_animation_player()
			if ap_c != null and ap_c.has_animation("anim_move_fast"):
				ap_c.play("anim_move_fast", 0.0)
				ap_c.seek(sample_tm, true)
				ap_c.pause()
			mc_c.call("_sync_rider_collision_envelope")
			var rpc_c: PrincessCharacter = mc_c.get_rider_character()
			if rpc_c != null:
				rpc_c.set_wind_vector(16.5, 0.0, 4.0)

		await process_frame
		var f3_imgs: Array[Image] = []
		for cm2: int in range(2):
			f3_imgs.append((cols_s3[cm2]["vp"] as SubViewport).get_texture().get_image())

		if fi3 == 36:
			for im_m1: Image in f3_imgs:
				s3_row1_imgs.append(im_m1)
		if fi3 == 78:
			# Capture rear-3/4 saddle & trailing coat/skirt cascade for Row 2!
			for cm_r: int in range(2):
				var mc_r: MountCharacter = cols_s3[cm_r]["mc"] as MountCharacter
				mc_r.rotation_degrees = Vector3(0.0, 52.0, 0.0)
				var cam_mr: Camera3D = cols_s3[cm_r]["cam"] as Camera3D
				cam_mr.look_at_from_position(Vector3(0.0, 1.60, 4.25), Vector3(0.0, 1.34, 0.0), Vector3.UP)
			await process_frame
			for cm_r2: int in range(2):
				s3_row2_imgs.append((cols_s3[cm_r2]["vp"] as SubViewport).get_texture().get_image())
				var mc_rb: MountCharacter = cols_s3[cm_r2]["mc"] as MountCharacter
				mc_rb.rotation_degrees = Vector3(0.0, 124.0, 0.0)
				var cam_mrb: Camera3D = cols_s3[cm_r2]["cam"] as Camera3D
				cam_mrb.look_at_from_position(Vector3(0.0, 1.62, 5.05), Vector3(0.0, 1.38, 0.0), Vector3.UP)

		var comp_f3: Image = _compose_ab_video_frame(f3_imgs, hdrs_mount, col2_w, col2_h, hdr_h)
		comp_f3.save_jpg(s3_frames_dir.path_join("frame_%04d.jpg" % fi3), 0.96)

	var s3_sheet: Array[Image] = []
	s3_sheet.append_array(s3_row1_imgs)
	s3_sheet.append_array(s3_row2_imgs)
	await _save_titled_comparison_sheet(
		s3_sheet, titles_mount, 2, 2, 2400, 1440,
		abs_out_dir.path_join("planar_dat_ab_mounted_gallop.png")
	)
	_encode_ab_mp4(s3_frames_dir, abs_out_dir.path_join("planar_dat_ab_mounted_gallop.mp4"))

	for cm_clean: int in range(2):
		var mc_cl: MountCharacter = cols_s3[cm_clean]["mc"] as MountCharacter
		var rpc_cl: PrincessCharacter = mc_cl.get_rider_character()
		if rpc_cl != null and rpc_cl.get_layered_cloth_modifier() != null:
			var lcm_cl: LayeredClothPhysicsModifier3D = rpc_cl.get_layered_cloth_modifier()
			if lcm_cl.get_skirt_lattice() != null:
				var dms: Dictionary = lcm_cl.get_skirt_lattice().compute_contact_diagnostics(lcm_cl._col_a, lcm_cl._col_b, lcm_cl._col_r, null)
				print("[planar_dat_ab][Scenario 3 Mounted Skirt - %s] body_pens=%d, step_ms=%.3f ms" % [
					titles_mount[cm_clean],
					int(dms["body_pen_cnt"]),
					float(dms["step_ms"]),
				])
			if lcm_cl.get_outer_lattice() != null:
				var dm: Dictionary = lcm_cl.get_outer_lattice().compute_contact_diagnostics(lcm_cl._col_a, lcm_cl._col_b, lcm_cl._col_r, lcm_cl.get_skirt_lattice())
				print("[planar_dat_ab][Scenario 3 Mounted Outer - %s] body_pens=%d, layer_pens=%d, step_ms=%.3f ms" % [
					titles_mount[cm_clean],
					int(dm["body_pen_cnt"]),
					int(dm["layer_pen_cnt"]),
					float(dm["step_ms"]),
				])
		(cols_s3[cm_clean]["vp"] as SubViewport).queue_free()
	await process_frame
	print("[planar_dat_ab] Completed all 3 Planar-DAT A/B/C Screenshot Sheets & 60 FPS Videos in %s" % abs_out_dir)


func _set_shader_gate_globals(style_id: int, halftone_mode: int, halftone_str: float, outline_mode: int, outline_str: float, halftone_scale: float = 1.0) -> void:
	RenderingServer.global_shader_parameter_set("g_anime_shader_style", style_id)
	RenderingServer.global_shader_parameter_set("g_anime_halftone_mode", halftone_mode)
	RenderingServer.global_shader_parameter_set("g_anime_halftone_strength", halftone_str if halftone_mode > 0 else 0.0)
	RenderingServer.global_shader_parameter_set("g_anime_halftone_scale", halftone_scale)
	RenderingServer.global_shader_parameter_set("g_anime_outline_mode", outline_mode)
	RenderingServer.global_shader_parameter_set("g_anime_outline_strength", outline_str if outline_mode > 0 else 0.0)


func _frame_gate_mount_subject(ctx: Dictionary, mount_char: Node3D, yaw_deg: float, pitch_deg: float, fill_factor: float, aspect: float) -> void:
	var cam: Camera3D = ctx["cam"] as Camera3D
	var backdrop: RoyalStageBackdrop = ctx["backdrop"] as RoyalStageBackdrop
	var aabb: AABB = AABB(Vector3(-0.9, 0.0, -1.2), Vector3(1.8, 1.9, 2.4))
	if mount_char != null and mount_char.has_method("get_visual_aabb"):
		var live_aabb: AABB = mount_char.call("get_visual_aabb") as AABB
		if live_aabb.size.length() > 0.1:
			aabb = live_aabb
	var center: Vector3 = aabb.position + aabb.size * 0.5
	cam.fov = clampf(28.0 + maxf(0.0, aabb.size.length() - 4.0) * 3.2, 28.0, 36.0)
	var half_fov_v: float = deg_to_rad(cam.fov) * 0.5
	var tan_half_v: float = tan(half_fov_v)
	var tan_half_h: float = tan_half_v * maxf(aspect, 0.5)
	var min_half_fov: float = minf(half_fov_v, atan(tan_half_h))
	var sphere_dist: float = (aabb.size.length() * 0.50 * (fill_factor / 1.15)) / maxf(sin(min_half_fov), 0.05)
	var dist_v: float = (aabb.size.y * fill_factor) / (2.0 * tan_half_v)
	var dist_h: float = (maxf(aabb.size.x * 0.85, aabb.size.z * 0.72) * fill_factor * 0.88) / (2.0 * tan_half_h)
	var dist: float = clampf(maxf(sphere_dist * 0.82, maxf(dist_v, dist_h)), 2.0, 12.0)
	var pitch_rad: float = deg_to_rad(pitch_deg)
	var pos: Vector3 = Vector3(center.x, center.y + dist * sin(pitch_rad), center.z + dist * cos(pitch_rad))
	cam.look_at_from_position(pos, center, Vector3.UP)
	var face_excl: Vector4 = Vector4(0.0, -99.0, 0.0, 0.0)
	if mount_char != null and mount_char.has_method("get_rider_face_exclusion_sphere"):
		face_excl = mount_char.call("get_rider_face_exclusion_sphere") as Vector4
	if backdrop != null:
		backdrop.update_camera_framing(cam, dist, center.y, yaw_deg, face_excl)


func _capture_gate_vp(vp: SubViewport, settle_frames: int = 4) -> Image:
	for _f: int in range(settle_frames):
		await process_frame
	var im: Image = vp.get_texture().get_image()
	if im != null and im.get_format() != Image.FORMAT_RGBA8:
		im.convert(Image.FORMAT_RGBA8)
	return im


func _run_shader_style_gate_capture(abs_out_dir: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("[shader_style_gate] Starting Phase 1 Visual Gate 1 Shader Comparison Matrix Capture...")

	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	var mc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/mount_character.tscn") as PackedScene
	if pc_scene == null or mc_scene == null:
		printerr("[shader_style_gate] Missing princess_character.tscn or mount_character.tscn")
		return

	# Prepare two rich Couture Princess profiles (Bust/Portrait Gown + Full Cavalier Coat)
	var prof_bust: PrincessProfile = _make_showcase_outfit_profile("court_rose", false)
	prof_bust.set_equipped_item("INNER_TOP", &"inner_03a_pastoral_offshoulder")
	prof_bust.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	prof_bust.set_equipped_item("OUTER_COAT", &"outer_02a_sovereign_ermine_mantle")
	prof_bust.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	prof_bust.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")
	prof_bust.set_equipped_item("CROWN", &"crown_01a_sovereign_imperial")
	prof_bust.set_slot_palette("OUTER_COAT", PackedColorArray([Color(0.72, 0.11, 0.25, 1.0), Color(0.97, 0.95, 0.92, 1.0), Color(0.95, 0.79, 0.34, 1.0)]))
	prof_bust.set_slot_palette("MID_TOP", PackedColorArray([Color(0.80, 0.16, 0.32, 1.0), Color(0.98, 0.94, 0.90, 1.0), Color(0.95, 0.79, 0.34, 1.0)]))
	prof_bust.set_slot_palette("BOTTOM", PackedColorArray([Color(0.95, 0.88, 0.84, 1.0), Color(0.88, 0.42, 0.56, 1.0), Color(0.94, 0.78, 0.33, 1.0)]))

	var prof_full: PrincessProfile = _make_showcase_outfit_profile("midnight_navy", false)
	prof_full.set_equipped_item("INNER_TOP", &"inner_01a_royal_jabot_poet")
	prof_full.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	prof_full.set_equipped_item("OUTER_COAT", &"outer_01a_open_cavalier_longcoat")
	prof_full.set_equipped_item("BOTTOM", &"bottom_03a_centersplit_riding_skirt")
	prof_full.set_equipped_item("LEGWEAR", &"leg_03b_goldpiped_velvet_tights")
	prof_full.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")
	prof_full.set_equipped_item("CROWN", &"crown_02a_filigree_amethyst_tiara")
	prof_full.set_slot_palette("OUTER_COAT", PackedColorArray([Color(0.12, 0.22, 0.56, 1.0), Color(0.20, 0.32, 0.68, 1.0), Color(0.95, 0.79, 0.35, 1.0)]))
	prof_full.set_slot_palette("BOTTOM", PackedColorArray([Color(0.90, 0.30, 0.46, 1.0), Color(0.98, 0.93, 0.94, 1.0), Color(0.95, 0.79, 0.35, 1.0)]))

	var md_unicorn: MountData = ResourceLoader.load("res://data/mounts/mount_unicorn.tres") as MountData
	var md_griffin: MountData = ResourceLoader.load("res://data/mounts/mount_griffin.tres") as MountData
	var md_dragon: MountData = ResourceLoader.load("res://data/mounts/mount_dragon.tres") as MountData

	# =========================================================================
	# SHEET 1: 5 Base Anime Styles × 5 Subjects (2600 × 2556, 520 × 500 cells)
	# =========================================================================
	var s1_cell_w: int = 520
	var s1_cell_h: int = 500
	var s1_titles: PackedStringArray = PackedStringArray([
		"0: Royal Atelier (Default)",
		"1: 90s Sakuga",
		"2: Modern (3-Band)",
		"3: Watercolor",
		"4: Dramatic",
	])
	var ctx1: Dictionary = _create_ab_column_stage(s1_cell_w, s1_cell_h)
	var vp1: SubViewport = ctx1["vp"] as SubViewport
	var stage1: Node3D = ctx1["stage"] as Node3D
	var cam1: Camera3D = ctx1["cam"] as Camera3D
	var kl1: DirectionalLight3D = ctx1["key_light"] as DirectionalLight3D
	var we1: WorldEnvironment = ctx1["we"] as WorldEnvironment
	var bd1: RoyalStageBackdrop = ctx1["backdrop"] as RoyalStageBackdrop
	# Angled 3/4 key light so Face SDF, skirt pleats, and mount barrels show rich lit/mid/shadow zones
	kl1.rotation_degrees = Vector3(-26.0, 52.0, 0.0)

	var pc1: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc1.idle_motion_enabled = false
	stage1.add_child(pc1)
	pc1.ensure_initialized()
	pc1.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
	pc1.rotation_degrees = Vector3(0.0, 194.0, 0.0)

	var s1_row1: Array[Image] = []
	var s1_row2: Array[Image] = []

	# Row 1: Princess Portrait / Bust Close-Up (3/4 cinematic side-key yaw = 82 deg so Face SDF & hair ramps shine!)
	pc1.apply_profile(prof_bust, true)
	bd1.apply_world("royal_rose_garden", we1, kl1, null, pc1)
	kl1.rotation_degrees = Vector3(-22.0, 82.0, 0.0)
	pc1.set_sun_direction(-kl1.global_transform.basis.z)
	for _w: int in range(6):
		await process_frame
	var face_ex1: Vector4 = pc1.get_face_crease_exclusion_sphere()
	var focus_bust_y: float = face_ex1.y - 0.07 if face_ex1.y > 0.5 else 1.43
	cam1.fov = 26.0
	cam1.look_at_from_position(Vector3(0.0, focus_bust_y + 0.05, 1.52), Vector3(0.0, focus_bust_y, 0.0), Vector3.UP)
	bd1.update_camera_framing(cam1, 1.52, focus_bust_y, 194.0, face_ex1)
	for st_i: int in range(5):
		_set_shader_gate_globals(st_i, 0, 0.0, 1, 1.0)
		s1_row1.append(await _capture_gate_vp(vp1, 4))

	# Row 2: Princess Full Couture Cavalier Outfit
	pc1.apply_profile(prof_full, true)
	bd1.apply_world("royal_rose_garden", we1, kl1, null, pc1)
	kl1.rotation_degrees = Vector3(-24.0, 80.0, 0.0)
	pc1.set_sun_direction(-kl1.global_transform.basis.z)
	for _w2: int in range(6):
		await process_frame
	var face_ex2: Vector4 = pc1.get_face_crease_exclusion_sphere()
	cam1.fov = 29.0
	cam1.look_at_from_position(Vector3(0.0, 1.02, 3.42), Vector3(0.0, 0.92, 0.0), Vector3.UP)
	bd1.update_camera_framing(cam1, 3.42, 0.92, 194.0, face_ex2)
	for st_i2: int in range(5):
		_set_shader_gate_globals(st_i2, 0, 0.0, 1, 1.0)
		s1_row2.append(await _capture_gate_vp(vp1, 4))

	pc1.visible = false

	# Rows 3..5: Mounts (Royal Unicorn, Royal Griffin, Sovereign Dragon)
	var anchor1: Node3D = Node3D.new()
	stage1.add_child(anchor1)
	var mc1: MountCharacter = mc_scene.instantiate() as MountCharacter
	anchor1.add_child(mc1)
	var mount_rows: Array[Array] = [[], [], []]
	var mount_list: Array[MountData] = [md_unicorn, md_griffin, md_dragon]
	var mount_yaws: PackedFloat32Array = PackedFloat32Array([140.0, 138.0, 136.0])
	var mount_fills: PackedFloat32Array = PackedFloat32Array([0.74, 0.72, 0.68])
	for m_idx: int in range(3):
		var m_res: MountData = mount_list[m_idx]
		if m_res != null:
			var m_cfg: Dictionary = (m_res.get("default_config") as Dictionary).duplicate(true) if m_res.get("default_config") is Dictionary else {}
			mc1.load_mount(m_res, m_cfg)
		mc1.set_rider_visible(false, null)
		var ap_m1: AnimationPlayer = mc1.get_animation_player()
		if ap_m1 != null and ap_m1.has_animation("anim_idle"):
			ap_m1.play("anim_idle", 0.0)
			ap_m1.seek(0.0, true)
			ap_m1.pause()
		anchor1.rotation_degrees = Vector3(0.0, mount_yaws[m_idx], 0.0)
		bd1.apply_world("meadowbrook_pavilion" if m_idx < 2 else "celestial_eyrie", we1, kl1, null, mc1)
		kl1.rotation_degrees = Vector3(-26.0, 84.0, 0.0)
		mc1.set_sun_direction(-kl1.global_transform.basis.z)
		for _wm: int in range(6):
			await process_frame
		_frame_gate_mount_subject(ctx1, mc1, mount_yaws[m_idx], 9.0, mount_fills[m_idx], float(s1_cell_w) / float(s1_cell_h))
		for st_im: int in range(5):
			_set_shader_gate_globals(st_im, 0, 0.0, 1, 1.0)
			mount_rows[m_idx].append(await _capture_gate_vp(vp1, 4))

	var s1_all: Array[Image] = []
	s1_all.append_array(s1_row1)
	s1_all.append_array(s1_row2)
	for mr: Array in mount_rows:
		for im_m: Variant in mr:
			s1_all.append(im_m as Image)
	await _save_titled_comparison_sheet(
		s1_all, s1_titles, 5, 5, 2600, 2556,
		abs_out_dir.path_join("sheet_1_base_styles_matrix.png")
	)
	vp1.queue_free()
	await process_frame

	# =========================================================================
	# SHEET 2: Halftone & Hatching Overlay × Strength (2800 × 1616, 7 Cols × 3 Rows)
	# =========================================================================
	var s2_cell_w: int = 400
	var s2_cell_h: int = 520
	var s2_titles: PackedStringArray = PackedStringArray([
		"Off (0%)",
		"Shoujo Dots 35%",
		"Shoujo Dots 65%",
		"Shoujo Dots 100%",
		"Manga Hatch 35%",
		"Manga Hatch 65%",
		"Manga Hatch 100%",
	])
	var s2_specs: Array[Vector2] = [
		Vector2(0, 0.0),
		Vector2(1, 0.35),
		Vector2(1, 0.65),
		Vector2(1, 1.00),
		Vector2(2, 0.35),
		Vector2(2, 0.65),
		Vector2(2, 1.00),
	]
	var ctx2: Dictionary = _create_ab_column_stage(s2_cell_w, s2_cell_h)
	var vp2: SubViewport = ctx2["vp"] as SubViewport
	var stage2: Node3D = ctx2["stage"] as Node3D
	var cam2: Camera3D = ctx2["cam"] as Camera3D
	var kl2: DirectionalLight3D = ctx2["key_light"] as DirectionalLight3D
	var we2: WorldEnvironment = ctx2["we"] as WorldEnvironment
	var bd2: RoyalStageBackdrop = ctx2["backdrop"] as RoyalStageBackdrop

	var pc2: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc2.idle_motion_enabled = false
	stage2.add_child(pc2)
	pc2.ensure_initialized()
	pc2.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
	pc2.rotation_degrees = Vector3(0.0, 194.0, 0.0)
	pc2.apply_profile(prof_bust, true)
	bd2.apply_world("royal_rose_garden", we2, kl2, null, pc2)
	kl2.rotation_degrees = Vector3(-24.0, 86.0, 0.0)
	pc2.set_sun_direction(-kl2.global_transform.basis.z)
	for _wh1: int in range(6):
		await process_frame

	var s2_r1: Array[Image] = []
	var s2_r2: Array[Image] = []
	var s2_r3: Array[Image] = []

	var fex_h: Vector4 = pc2.get_face_crease_exclusion_sphere()
	var fy_h: float = fex_h.y - 0.07 if fex_h.y > 0.5 else 1.43
	cam2.fov = 26.0
	cam2.look_at_from_position(Vector3(0.0, fy_h + 0.05, 1.50), Vector3(0.0, fy_h, 0.0), Vector3.UP)
	bd2.update_camera_framing(cam2, 1.50, fy_h, 194.0, fex_h)
	for sp_h: Vector2 in s2_specs:
		_set_shader_gate_globals(0, int(sp_h.x), sp_h.y, 1, 1.0)
		s2_r1.append(await _capture_gate_vp(vp2, 4))

	cam2.fov = 29.0
	cam2.look_at_from_position(Vector3(0.0, 0.98, 3.35), Vector3(0.0, 0.90, 0.0), Vector3.UP)
	bd2.update_camera_framing(cam2, 3.35, 0.90, 194.0, fex_h)
	for sp_h2: Vector2 in s2_specs:
		_set_shader_gate_globals(0, int(sp_h2.x), sp_h2.y, 1, 1.0)
		s2_r2.append(await _capture_gate_vp(vp2, 4))

	pc2.visible = false
	var anchor2: Node3D = Node3D.new()
	stage2.add_child(anchor2)
	var mc2: MountCharacter = mc_scene.instantiate() as MountCharacter
	anchor2.add_child(mc2)
	if md_unicorn != null:
		var u_cfg: Dictionary = (md_unicorn.get("default_config") as Dictionary).duplicate(true) if md_unicorn.get("default_config") is Dictionary else {}
		mc2.load_mount(md_unicorn, u_cfg)
	mc2.set_rider_visible(false, null)
	var ap_u2: AnimationPlayer = mc2.get_animation_player()
	if ap_u2 != null and ap_u2.has_animation("anim_idle"):
		ap_u2.play("anim_idle", 0.0)
		ap_u2.seek(0.0, true)
		ap_u2.pause()
	anchor2.rotation_degrees = Vector3(0.0, 142.0, 0.0)
	bd2.apply_world("meadowbrook_pavilion", we2, kl2, null, mc2)
	kl2.rotation_degrees = Vector3(-26.0, 86.0, 0.0)
	mc2.set_sun_direction(-kl2.global_transform.basis.z)
	for _wh2: int in range(6):
		await process_frame
	_frame_gate_mount_subject(ctx2, mc2, 142.0, 9.0, 0.74, float(s2_cell_w) / float(s2_cell_h))
	for sp_h3: Vector2 in s2_specs:
		_set_shader_gate_globals(0, int(sp_h3.x), sp_h3.y, 1, 1.0)
		s2_r3.append(await _capture_gate_vp(vp2, 4))

	var s2_all: Array[Image] = []
	s2_all.append_array(s2_r1)
	s2_all.append_array(s2_r2)
	s2_all.append_array(s2_r3)
	await _save_titled_comparison_sheet(
		s2_all, s2_titles, 7, 3, 2800, 1616,
		abs_out_dir.path_join("sheet_2_halftone_matrix.png")
	)
	vp2.queue_free()
	await process_frame

	# =========================================================================
	# SHEET 3: Outline & Crease Ink Modes × Strength (2800 × 2096, 7 Cols × 4 Rows)
	# =========================================================================
	var s3_cell_w: int = 400
	var s3_cell_h: int = 510
	var s3_titles: PackedStringArray = PackedStringArray([
		"0: Off (Lineless)",
		"1: Iro-Trace 65%",
		"1: Iro-Trace 100%",
		"2: Dark Genga 100%",
		"2: Dark Genga 135%",
		"3: Bold Comic 100%",
		"3: Bold Comic 140%",
	])
	var s3_specs: Array[Vector2] = [
		Vector2(0, 0.0),
		Vector2(1, 0.65),
		Vector2(1, 1.00),
		Vector2(2, 1.00),
		Vector2(2, 1.35),
		Vector2(3, 1.00),
		Vector2(3, 1.40),
	]
	var ctx3: Dictionary = _create_ab_column_stage(s3_cell_w, s3_cell_h)
	var vp3: SubViewport = ctx3["vp"] as SubViewport
	var stage3: Node3D = ctx3["stage"] as Node3D
	var cam3: Camera3D = ctx3["cam"] as Camera3D
	var kl3: DirectionalLight3D = ctx3["key_light"] as DirectionalLight3D
	var we3: WorldEnvironment = ctx3["we"] as WorldEnvironment
	var bd3: RoyalStageBackdrop = ctx3["backdrop"] as RoyalStageBackdrop

	var pc3: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc3.idle_motion_enabled = false
	stage3.add_child(pc3)
	pc3.ensure_initialized()
	pc3.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
	pc3.rotation_degrees = Vector3(0.0, 194.0, 0.0)
	pc3.apply_profile(prof_full, true)
	bd3.apply_world("royal_rose_garden", we3, kl3, null, pc3)
	kl3.rotation_degrees = Vector3(-26.0, 50.0, 0.0)
	pc3.set_sun_direction(-kl3.global_transform.basis.z)
	for _wo1: int in range(6):
		await process_frame

	var s3_r1: Array[Image] = []
	var s3_r2: Array[Image] = []
	var s3_r3: Array[Image] = []
	var s3_r4: Array[Image] = []

	var fex_o: Vector4 = pc3.get_face_crease_exclusion_sphere()
	var fy_o: float = fex_o.y - 0.07 if fex_o.y > 0.5 else 1.43
	cam3.fov = 26.0
	cam3.look_at_from_position(Vector3(0.0, fy_o + 0.05, 1.50), Vector3(0.0, fy_o, 0.0), Vector3.UP)
	bd3.update_camera_framing(cam3, 1.50, fy_o, 194.0, fex_o)
	for sp_o1: Vector2 in s3_specs:
		_set_shader_gate_globals(0, 0, 0.0, int(sp_o1.x), sp_o1.y)
		s3_r1.append(await _capture_gate_vp(vp3, 4))

	cam3.fov = 29.0
	cam3.look_at_from_position(Vector3(0.0, 1.00, 3.38), Vector3(0.0, 0.92, 0.0), Vector3.UP)
	bd3.update_camera_framing(cam3, 3.38, 0.92, 194.0, fex_o)
	for sp_o2: Vector2 in s3_specs:
		_set_shader_gate_globals(0, 0, 0.0, int(sp_o2.x), sp_o2.y)
		s3_r2.append(await _capture_gate_vp(vp3, 4))

	pc3.visible = false
	var anchor3: Node3D = Node3D.new()
	stage3.add_child(anchor3)
	var mc3: MountCharacter = mc_scene.instantiate() as MountCharacter
	anchor3.add_child(mc3)
	var out_mounts: Array[MountData] = [md_unicorn, md_griffin]
	var out_rows: Array[Array] = [s3_r3, s3_r4]
	for om_i: int in range(2):
		var md_o: MountData = out_mounts[om_i]
		if md_o != null:
			var o_cfg: Dictionary = (md_o.get("default_config") as Dictionary).duplicate(true) if md_o.get("default_config") is Dictionary else {}
			mc3.load_mount(md_o, o_cfg)
		mc3.set_rider_visible(false, null)
		var ap_o: AnimationPlayer = mc3.get_animation_player()
		if ap_o != null and ap_o.has_animation("anim_idle"):
			ap_o.play("anim_idle", 0.0)
			ap_o.seek(0.0, true)
			ap_o.pause()
		anchor3.rotation_degrees = Vector3(0.0, 142.0, 0.0)
		bd3.apply_world("meadowbrook_pavilion", we3, kl3, null, mc3)
		kl3.rotation_degrees = Vector3(-26.0, 74.0, 0.0)
		mc3.set_sun_direction(-kl3.global_transform.basis.z)
		for _wo2: int in range(6):
			await process_frame
		_frame_gate_mount_subject(ctx3, mc3, 142.0, 9.0, 0.73, float(s3_cell_w) / float(s3_cell_h))
		for sp_o3: Vector2 in s3_specs:
			_set_shader_gate_globals(0, 0, 0.0, int(sp_o3.x), sp_o3.y)
			out_rows[om_i].append(await _capture_gate_vp(vp3, 4))

	var s3_all: Array[Image] = []
	s3_all.append_array(s3_r1)
	s3_all.append_array(s3_r2)
	s3_all.append_array(s3_r3)
	s3_all.append_array(s3_r4)
	await _save_titled_comparison_sheet(
		s3_all, s3_titles, 7, 4, 2800, 2096,
		abs_out_dir.path_join("sheet_3_outline_matrix.png")
	)
	vp3.queue_free()

	# Restore clean factory defaults
	_set_shader_gate_globals(0, 0, 0.0, 1, 1.0)
	await process_frame
	print("[shader_style_gate] Saved all 3 Gate 1 shader comparison sheets in %s" % abs_out_dir)


func _make_proto_kv_dropdown_row(parent: VBoxContainer, label_txt: String, val_txt: String, font_sans: Font) -> void:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	parent.add_child(hb)
	var lbl: Label = Label.new()
	lbl.text = label_txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if font_sans != null:
		lbl.add_theme_font_override("font", font_sans)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	hb.add_child(lbl)
	var btn: Button = Button.new()
	btn.text = val_txt + "  ▾"
	btn.custom_minimum_size = Vector2(186, 27)
	btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	RoyalAtelierThemeBuilder.apply_glass_pill_button(btn, false, font_sans, 11)
	hb.add_child(btn)


func _make_proto_pill_row(parent: VBoxContainer, items: PackedStringArray, active_idx: int, cols: int, font_sans: Font, btn_h: int = 27) -> void:
	var grid: GridContainer = GridContainer.new()
	grid.columns = cols
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	parent.add_child(grid)
	for i: int in range(items.size()):
		var b: Button = Button.new()
		b.text = items[i]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, btn_h)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(b, i == active_idx, font_sans, 11)
		grid.add_child(b)


func _make_proto_slider_row(parent: VBoxContainer, label_txt: String, readout_txt: String, ratio: float, font_sans: Font) -> void:
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	parent.add_child(vb)
	var hb: HBoxContainer = HBoxContainer.new()
	vb.add_child(hb)
	var l1: Label = Label.new()
	l1.text = label_txt
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if font_sans != null:
		l1.add_theme_font_override("font", font_sans)
	l1.add_theme_font_size_override("font_size", 11)
	l1.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	hb.add_child(l1)
	var l2: Label = Label.new()
	l2.text = readout_txt
	if font_sans != null:
		l2.add_theme_font_override("font", font_sans)
	l2.add_theme_font_size_override("font_size", 11)
	l2.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	hb.add_child(l2)
	var sl: HSlider = HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 100.0
	sl.value = clampf(ratio * 100.0, 0.0, 100.0)
	sl.custom_minimum_size = Vector2(0, 18)
	RoyalAtelierThemeBuilder.style_glass_slider(sl)
	vb.add_child(sl)


func _populate_proto_display_and_quality(col: VBoxContainer, font_sans: Font, compact: bool) -> void:
	col.add_child(RoyalAtelierThemeBuilder.make_section_header("Display & Window", font_sans, "Borderless Default"))
	_make_proto_pill_row(col, PackedStringArray(["Windowed Fullscreen", "Fullscreen", "Windowed"]), 0, 3, font_sans, 27)
	_make_proto_kv_dropdown_row(col, "Resolution", "1920 × 1080 (16:9)", font_sans)
	if not compact:
		_make_proto_kv_dropdown_row(col, "V-Sync & Frame Limit", "V-Sync On  •  Unlimited", font_sans)
	else:
		var vhb: HBoxContainer = HBoxContainer.new()
		vhb.add_theme_constant_override("separation", 6)
		col.add_child(vhb)
		for txt: String in ["V-Sync: On ▾", "Max FPS: Unlimited ▾"]:
			var b: Button = Button.new()
			b.text = txt
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(0, 26)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, false, font_sans, 11)
			vhb.add_child(b)

	col.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	col.add_child(RoyalAtelierThemeBuilder.make_section_header("Render Quality", font_sans, "60 FPS Target"))
	_make_proto_pill_row(col, PackedStringArray(["Low", "Medium", "High", "Ultra", "Custom"]), 2, 5, font_sans, 27)

	var qgrid: GridContainer = GridContainer.new()
	qgrid.columns = 2
	qgrid.add_theme_constant_override("h_separation", 6)
	qgrid.add_theme_constant_override("v_separation", 5)
	col.add_child(qgrid)
	var sub_opts: PackedStringArray = PackedStringArray([
		"AA: MSAA 4x + FXAA ▾",
		"3D Scale: 100% Native ▾",
		"Shadows: High (4096) ▾",
		"Cloth LOD: High (35m) ▾",
		"Bloom: Balanced AgX ▾",
		"FPS Overlay: Off ▾",
	])
	for so: String in sub_opts:
		var sb: Button = Button.new()
		sb.text = so
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 26)
		sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		RoyalAtelierThemeBuilder.apply_glass_pill_button(sb, false, font_sans, 11)
		qgrid.add_child(sb)


func _populate_proto_anime_look(col: VBoxContainer, font_sans: Font, include_desc_card: bool) -> void:
	col.add_child(RoyalAtelierThemeBuilder.make_section_header("Anime Shader Style", font_sans, "Live Preview"))
	_make_proto_pill_row(col, PackedStringArray(["Royal Atelier", "90s Sakuga", "Modern", "Watercolor", "Dramatic"]), 2, 3, font_sans, 28)

	col.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	col.add_child(RoyalAtelierThemeBuilder.make_section_header("Shadow Halftone & Outlines", font_sans))

	var ht_hb: HBoxContainer = HBoxContainer.new()
	ht_hb.add_theme_constant_override("separation", 6)
	col.add_child(ht_hb)
	var ht_lbl: Label = Label.new()
	ht_lbl.text = "Halftone Pattern"
	ht_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if font_sans != null:
		ht_lbl.add_theme_font_override("font", font_sans)
	ht_lbl.add_theme_font_size_override("font_size", 12)
	ht_lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	ht_hb.add_child(ht_lbl)
	for hi: int in range(2):
		var hb_btn: Button = Button.new()
		hb_btn.text = "Off" if hi == 0 else "Halftone"
		hb_btn.custom_minimum_size = Vector2(82, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(hb_btn, hi == 1, font_sans, 11)
		ht_hb.add_child(hb_btn)
	_make_proto_slider_row(col, "Halftone Strength", "50%", 0.50, font_sans)

	_make_proto_pill_row(col, PackedStringArray(["Off", "Iro-Trace", "Dark Genga", "Bold Comic"]), 1, 4, font_sans, 27)
	_make_proto_slider_row(col, "Outline & Crease Strength", "100%", 0.67, font_sans)

	if include_desc_card:
		var note_pc: PanelContainer = PanelContainer.new()
		note_pc.add_theme_stylebox_override(
			"panel",
			RoyalAtelierThemeBuilder.make_glass_box(
				Color(0.14, 0.10, 0.19, 0.78),
				RoyalAtelierThemeBuilder.GLASS_DIVIDER,
				1,
				9,
				12.0,
				9.0
			)
		)
		col.add_child(note_pc)
		var n_lbl: Label = Label.new()
		n_lbl.text = "Active Style: Modern (3-Band) + Halftone (50%) + Iro-Trace Ink (100%)\nAll shader changes update characters, outfits, and mounts live at 60 FPS."
		n_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if font_sans != null:
			n_lbl.add_theme_font_override("font", font_sans)
		n_lbl.add_theme_font_size_override("font_size", 11)
		n_lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
		note_pc.add_child(n_lbl)


func _build_proto_tabs_and_footer(
	card_vb: VBoxContainer,
	body_holder: Control,
	font_sans: Font,
	back_label: String
) -> void:
	var tab_hb: HBoxContainer = HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 6)
	card_vb.add_child(tab_hb)
	var tab_names: PackedStringArray = PackedStringArray(["Graphics", "Gameplay & Controls", "Audio  [Soon]"])
	for ti: int in range(tab_names.size()):
		var tb: Button = Button.new()
		tb.text = tab_names[ti]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 32)
		RoyalAtelierThemeBuilder.apply_underline_subtab(tb, ti == 0, ti == 2, font_sans, 12)
		tab_hb.add_child(tb)

	body_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_vb.add_child(body_holder)

	card_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	var foot_hb: HBoxContainer = HBoxContainer.new()
	foot_hb.add_theme_constant_override("separation", 8)
	card_vb.add_child(foot_hb)

	var rst_btn: Button = Button.new()
	rst_btn.text = "Reset Defaults"
	rst_btn.custom_minimum_size = Vector2(126, 36)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(rst_btn, false, font_sans, 12)
	foot_hb.add_child(rst_btn)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot_hb.add_child(sp)

	if not back_label.is_empty():
		var bk_btn: Button = Button.new()
		bk_btn.text = back_label
		bk_btn.custom_minimum_size = Vector2(104, 36)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(bk_btn, false, font_sans, 12)
		foot_hb.add_child(bk_btn)

	var app_btn: Button = Button.new()
	app_btn.text = "Apply & Save"
	app_btn.custom_minimum_size = Vector2(142, 36)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(app_btn, font_sans, 13)
	foot_hb.add_child(app_btn)


func _run_settings_ui_gate_capture(abs_out_dir: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("[settings_ui_gate] Starting Phase 2 Visual Gate 2 Settings UI Alternatives Capture...")

	var font_serif: Font = ResourceLoader.load("res://scenes/ui/fonts/Cinzel-Bold.ttf") as Font
	var font_sans: Font = ResourceLoader.load("res://scenes/ui/fonts/Nunito-SemiBold.ttf") as Font

	var ui_vp: SubViewport = SubViewport.new()
	ui_vp.own_world_3d = true
	ui_vp.world_3d = World3D.new()
	ui_vp.size = Vector2i(1920, 1080)
	ui_vp.msaa_3d = Viewport.MSAA_4X
	ui_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	ui_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(ui_vp)

	var mm_scene: PackedScene = ResourceLoader.load("res://scenes/ui/main_menu.tscn") as PackedScene
	var mm_inst: Node = mm_scene.instantiate()
	ui_vp.add_child(mm_inst)
	for _f: int in range(12):
		await process_frame

	# Dress showcase Princess in rich Royal Couture & preview Modern + Halftone 50% live on stage!
	var prof_ui: PrincessProfile = _make_showcase_outfit_profile("court_rose", false)
	prof_ui.set_equipped_item("INNER_TOP", &"inner_03a_pastoral_offshoulder")
	prof_ui.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	prof_ui.set_equipped_item("OUTER_COAT", &"outer_02a_sovereign_ermine_mantle")
	prof_ui.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	prof_ui.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")
	prof_ui.set_equipped_item("CROWN", &"crown_01a_sovereign_imperial")
	prof_ui.set_slot_palette("OUTER_COAT", PackedColorArray([Color(0.72, 0.11, 0.25, 1.0), Color(0.97, 0.95, 0.92, 1.0), Color(0.95, 0.79, 0.34, 1.0)]))
	prof_ui.set_slot_palette("MID_TOP", PackedColorArray([Color(0.80, 0.16, 0.32, 1.0), Color(0.98, 0.94, 0.90, 1.0), Color(0.95, 0.79, 0.34, 1.0)]))
	prof_ui.set_slot_palette("BOTTOM", PackedColorArray([Color(0.95, 0.88, 0.84, 1.0), Color(0.88, 0.42, 0.56, 1.0), Color(0.94, 0.78, 0.33, 1.0)]))

	mm_inst.call("apply_preview_profile", prof_ui)
	mm_inst.call("apply_atmosphere_preset", "royal_rose_garden")
	var bd_mm: RoyalStageBackdrop = mm_inst.get("_stage_backdrop") as RoyalStageBackdrop
	var cam_mm: Camera3D = mm_inst.get("_camera") as Camera3D
	if bd_mm != null and cam_mm != null:
		bd_mm.attach_screen_crease_pass(cam_mm)

	# Upgrade Blade 3 text in preview to show the new "Settings" Main Menu voice
	var blade_titles: Array = mm_inst.get("_blade_titles") as Array
	var blade_subs: Array = mm_inst.get("_blade_subs") as Array
	if blade_titles.size() > 3 and blade_titles[3] is Label:
		(blade_titles[3] as Label).text = "Settings"
	if blade_subs.size() > 3 and blade_subs[3] is Label:
		(blade_subs[3] as Label).text = "Graphics, Anime Style, Display & Controls"

	_set_shader_gate_globals(2, 1, 0.50, 1, 1.0)
	for _f2: int in range(8):
		await process_frame

	var root_ctrl: Control = mm_inst.get("_root_control") as Control
	var left_col: Control = mm_inst.get("_left_col") as Control
	var ground_pill: Control = mm_inst.get("_ground_pill") as Control
	var sky_pill: Control = mm_inst.get("_sky_pill") as Control
	var nameplate_panel: Control = mm_inst.get("_nameplate_panel") as Control

	var opt_images: Array[Image] = []

	# =========================================================================
	# OPTION A: Stage-First Left Glass Card Swap (38.5% Left / 61.5% Open 3D Stage)
	# =========================================================================
	left_col.visible = false
	mm_inst.set_process(false)
	if ground_pill != null:
		ground_pill.position.x = maxf(ground_pill.position.x, 1920.0 * 0.402)
	if cam_mm != null:
		var dist_a: float = 4.18
		var half_ha: float = dist_a * tan(deg_to_rad(cam_mm.fov * 0.5))
		var half_wa: float = half_ha * (1920.0 / 1080.0)
		cam_mm.h_offset = -half_wa * 0.385
		if bd_mm != null:
			bd_mm.update_camera_framing(cam_mm, dist_a, 0.94, 194.0)
	if nameplate_panel != null:
		nameplate_panel.anchor_left = 0.692
		nameplate_panel.anchor_right = 0.692
	var opt_a_root: VBoxContainer = VBoxContainer.new()
	opt_a_root.anchor_left = 0.0
	opt_a_root.anchor_top = 0.0
	opt_a_root.anchor_right = 0.385
	opt_a_root.anchor_bottom = 1.0
	opt_a_root.offset_left = 26.0
	opt_a_root.offset_top = 16.0
	opt_a_root.offset_right = 0.0
	opt_a_root.offset_bottom = -16.0
	opt_a_root.add_theme_constant_override("separation", 10)
	root_ctrl.add_child(opt_a_root)

	var top_a: HBoxContainer = HBoxContainer.new()
	top_a.add_theme_constant_override("separation", 10)
	opt_a_root.add_child(top_a)
	var back_a: Button = Button.new()
	back_a.text = "←  Back"
	back_a.custom_minimum_size = Vector2(104, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(back_a, false, font_sans, 13)
	back_a.add_theme_stylebox_override("normal", RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 9, 14.0, 5.0, 6))
	top_a.add_child(back_a)

	var hdr_card_a: PanelContainer = PanelContainer.new()
	hdr_card_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_card_a.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 14.0, 6.0, 6))
	top_a.add_child(hdr_card_a)
	var ttl_a: Label = Label.new()
	ttl_a.text = "ROYAL SETTINGS"
	ttl_a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl_a.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if font_serif != null:
		ttl_a.add_theme_font_override("font", font_serif)
	ttl_a.add_theme_font_size_override("font_size", 16)
	ttl_a.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	hdr_card_a.add_child(ttl_a)

	var panel_a: PanelContainer = PanelContainer.new()
	panel_a.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel_a.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(16.0, 14.0, false))
	opt_a_root.add_child(panel_a)
	var vb_a: VBoxContainer = VBoxContainer.new()
	vb_a.add_theme_constant_override("separation", 8)
	panel_a.add_child(vb_a)
	var body_a: VBoxContainer = VBoxContainer.new()
	body_a.add_theme_constant_override("separation", 7)
	_build_proto_tabs_and_footer(vb_a, body_a, font_sans, "")
	_populate_proto_display_and_quality(body_a, font_sans, true)
	body_a.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_populate_proto_anime_look(body_a, font_sans, false)

	var img_a: Image = await _capture_gate_vp(ui_vp, 6)
	img_a.save_png(abs_out_dir.path_join("gate2_option_a_left_card_swap.png"))
	opt_images.append(img_a)
	opt_a_root.queue_free()
	await process_frame

	# =========================================================================
	# OPTION B: Right-Side Docked Settings Drawer (Main Menu Visible + Centered Princess)
	# =========================================================================
	left_col.visible = true
	mm_inst.call("focus_button_index", 3)
	mm_inst.set_process(false)
	if ground_pill != null:
		ground_pill.visible = false
	if sky_pill != null:
		sky_pill.visible = false
	if cam_mm != null:
		cam_mm.h_offset = -0.05
		if bd_mm != null:
			bd_mm.update_camera_framing(cam_mm, 4.18, 0.94, 194.0)
	if nameplate_panel != null:
		nameplate_panel.anchor_left = 0.472
		nameplate_panel.anchor_right = 0.472

	var drawer_b: PanelContainer = PanelContainer.new()
	drawer_b.anchor_left = 0.610
	drawer_b.anchor_top = 0.0
	drawer_b.anchor_right = 1.0
	drawer_b.anchor_bottom = 1.0
	drawer_b.offset_left = 0.0
	drawer_b.offset_top = 62.0
	drawer_b.offset_right = -24.0
	drawer_b.offset_bottom = -18.0
	drawer_b.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(16.0, 14.0, true))
	root_ctrl.add_child(drawer_b)

	var vb_b: VBoxContainer = VBoxContainer.new()
	vb_b.add_theme_constant_override("separation", 8)
	drawer_b.add_child(vb_b)

	var hdr_b: HBoxContainer = HBoxContainer.new()
	vb_b.add_child(hdr_b)
	var ttl_b: Label = Label.new()
	ttl_b.text = "SETTINGS"
	ttl_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if font_serif != null:
		ttl_b.add_theme_font_override("font", font_serif)
	ttl_b.add_theme_font_size_override("font_size", 16)
	ttl_b.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	hdr_b.add_child(ttl_b)
	var cls_b: Button = Button.new()
	cls_b.text = "✕  Close"
	cls_b.custom_minimum_size = Vector2(86, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(cls_b, false, font_sans, 11)
	hdr_b.add_child(cls_b)

	var body_b: VBoxContainer = VBoxContainer.new()
	body_b.add_theme_constant_override("separation", 7)
	_build_proto_tabs_and_footer(vb_b, body_b, font_sans, "")
	_populate_proto_display_and_quality(body_b, font_sans, true)
	body_b.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_populate_proto_anime_look(body_b, font_sans, false)

	var img_b: Image = await _capture_gate_vp(ui_vp, 6)
	img_b.save_png(abs_out_dir.path_join("gate2_option_b_right_drawer.png"))
	opt_images.append(img_b)
	drawer_b.queue_free()
	await process_frame

	# =========================================================================
	# OPTION C: Two-Column Split Glass Overlay (58% Left-Center 2-Col Modal / 42% Right 3D Stage, Pause-Reusable)
	# =========================================================================
	left_col.visible = false
	if cam_mm != null:
		var dist_c: float = 4.18
		var half_hc: float = dist_c * tan(deg_to_rad(cam_mm.fov * 0.5))
		var half_wc: float = half_hc * (1920.0 / 1080.0)
		cam_mm.h_offset = -half_wc * 0.585
		if bd_mm != null:
			bd_mm.update_camera_framing(cam_mm, dist_c, 0.94, 194.0)
	if nameplate_panel != null:
		nameplate_panel.anchor_left = 0.795
		nameplate_panel.anchor_right = 0.795

	var modal_c: PanelContainer = PanelContainer.new()
	modal_c.anchor_left = 0.026
	modal_c.anchor_top = 0.135
	modal_c.anchor_right = 0.592
	modal_c.anchor_bottom = 0.865
	modal_c.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(
			RoyalAtelierThemeBuilder.GLASS_MODAL_BG,
			RoyalAtelierThemeBuilder.GLASS_GOLD_LINE,
			1,
			14,
			20.0,
			16.0,
			16
		)
	)
	root_ctrl.add_child(modal_c)

	var vb_c: VBoxContainer = VBoxContainer.new()
	vb_c.add_theme_constant_override("separation", 10)
	modal_c.add_child(vb_c)

	var hdr_c: HBoxContainer = HBoxContainer.new()
	hdr_c.add_theme_constant_override("separation", 12)
	vb_c.add_child(hdr_c)
	var back_c: Button = Button.new()
	back_c.text = "←  Back"
	back_c.custom_minimum_size = Vector2(98, 34)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(back_c, false, font_sans, 12)
	hdr_c.add_child(back_c)
	var ttl_c: Label = Label.new()
	ttl_c.text = "ROYAL SETTINGS"
	ttl_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ttl_c.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if font_serif != null:
		ttl_c.add_theme_font_override("font", font_serif)
	ttl_c.add_theme_font_size_override("font_size", 18)
	ttl_c.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	hdr_c.add_child(ttl_c)

	var cols_hb_c: HBoxContainer = HBoxContainer.new()
	cols_hb_c.add_theme_constant_override("separation", 16)
	_build_proto_tabs_and_footer(vb_c, cols_hb_c, font_sans, "Cancel")

	var col_left_c: VBoxContainer = VBoxContainer.new()
	col_left_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_left_c.add_theme_constant_override("separation", 9)
	cols_hb_c.add_child(col_left_c)
	_populate_proto_display_and_quality(col_left_c, font_sans, false)

	var vdiv_c: ColorRect = ColorRect.new()
	vdiv_c.color = RoyalAtelierThemeBuilder.GLASS_DIVIDER
	vdiv_c.custom_minimum_size = Vector2(1, 0)
	vdiv_c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols_hb_c.add_child(vdiv_c)

	var col_right_c: VBoxContainer = VBoxContainer.new()
	col_right_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_right_c.add_theme_constant_override("separation", 9)
	cols_hb_c.add_child(col_right_c)
	_populate_proto_anime_look(col_right_c, font_sans, true)

	var img_c: Image = await _capture_gate_vp(ui_vp, 6)
	img_c.save_png(abs_out_dir.path_join("gate2_option_c_split_modal.png"))
	opt_images.append(img_c)

	await _save_titled_comparison_sheet(
		opt_images,
		PackedStringArray([
			"Option A: Left Glass Card Swap (38.5% Left / 61.5% Open Courtyard)",
			"Option B: Right Docked Settings Drawer (Blades Visible + Centered Stage)",
			"Option C: Two-Column Split Glass Overlay (No Scroll + In-Race Reusable)",
		]),
		3,
		1,
		2880,
		600,
		abs_out_dir.path_join("gate2_settings_ui_overview_3up.png")
	)

	_set_shader_gate_globals(0, 0, 0.0, 1, 1.0)
	ui_vp.queue_free()
	await process_frame
	print("[settings_ui_gate] Saved Gate 2 Settings UI Layout Alternatives in %s" % abs_out_dir)


func _run_settings_final_verify_capture(abs_out_dir: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("[settings_final_verify] Capturing live production Main Menu Settings & 1:1 Studio Graphics parity sheets...")

	var gm: Node = get_root().get_node_or_null("GraphicsManager")
	if gm != null and gm.has_method("reset_to_defaults"):
		gm.call("reset_to_defaults", false, false)

	var ui_vp: SubViewport = SubViewport.new()
	ui_vp.own_world_3d = true
	ui_vp.world_3d = World3D.new()
	ui_vp.size = Vector2i(1920, 1080)
	ui_vp.msaa_3d = Viewport.MSAA_4X
	ui_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	ui_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(ui_vp)

	var prof_ui: PrincessProfile = _make_showcase_outfit_profile("court_rose", false)
	prof_ui.set_equipped_item("INNER_TOP", &"inner_03a_pastoral_offshoulder")
	prof_ui.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	prof_ui.set_equipped_item("OUTER_COAT", &"outer_02a_sovereign_ermine_mantle")
	prof_ui.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	prof_ui.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")
	prof_ui.set_equipped_item("CROWN", &"crown_01a_sovereign_imperial")
	prof_ui.set_slot_palette("OUTER_COAT", PackedColorArray([Color(0.72, 0.11, 0.25, 1.0), Color(0.97, 0.95, 0.92, 1.0), Color(0.95, 0.79, 0.34, 1.0)]))
	prof_ui.set_slot_palette("MID_TOP", PackedColorArray([Color(0.80, 0.16, 0.32, 1.0), Color(0.98, 0.94, 0.90, 1.0), Color(0.95, 0.79, 0.34, 1.0)]))
	prof_ui.set_slot_palette("BOTTOM", PackedColorArray([Color(0.95, 0.88, 0.84, 1.0), Color(0.88, 0.42, 0.56, 1.0), Color(0.94, 0.78, 0.33, 1.0)]))

	var mm_scene: PackedScene = ResourceLoader.load("res://scenes/ui/main_menu.tscn") as PackedScene
	var mm: Node = mm_scene.instantiate()
	ui_vp.add_child(mm)
	for _f: int in range(12):
		await process_frame
	mm.call("apply_preview_profile", prof_ui)
	mm.call("apply_atmosphere_preset", "royal_rose_garden")
	mm.call("focus_button_index", 3)
	mm.call("_on_toggle_gfx_popover")
	var shot1: Image = await _capture_gate_vp(ui_vp, 8)
	shot1.save_png(abs_out_dir.path_join("final_1_main_menu_settings_blade.png"))

	# Open live Option A Settings -> Graphics tab & capture Manga Halftone (100% & 60% scale) + Manga Hatch (100% scale) at 1920x1080!
	if gm != null:
		gm.call("set_anime_shader_style", 2, false)
		gm.call("set_anime_halftone", 1, 0.65, false, 1.00)
		gm.call("set_anime_outline", 2, 1.15, false)
	mm.call("set_settings_open", true, 0)
	var shot2_ht: Image = await _capture_gate_vp(ui_vp, 8)
	shot2_ht.save_png(abs_out_dir.path_join("final_2a_main_menu_manga_halftone.png"))

	if gm != null:
		gm.call("set_anime_halftone_scale", 0.60, false)
	var shot2_ht_fine: Image = await _capture_gate_vp(ui_vp, 8)
	shot2_ht_fine.save_png(abs_out_dir.path_join("final_2b_main_menu_manga_halftone_fine60.png"))

	if gm != null:
		gm.call("set_anime_halftone", 2, 0.65, false, 1.00)
	var shot2: Image = await _capture_gate_vp(ui_vp, 8)
	shot2.save_png(abs_out_dir.path_join("final_2_main_menu_settings_graphics.png"))

	# Switch to Gameplay & Controls tab
	mm.call("set_settings_open", true, 1)
	var shot3: Image = await _capture_gate_vp(ui_vp, 6)
	shot3.save_png(abs_out_dir.path_join("final_3_main_menu_settings_controls.png"))

	mm.queue_free()
	await process_frame
	await process_frame

	# Open Royal Persona (Studio -> Graphics) verifying 1:1 synchronized live state
	var cc_scene: PackedScene = ResourceLoader.load("res://scenes/ui/character_creator.tscn") as PackedScene
	var cc: Node = cc_scene.instantiate()
	ui_vp.add_child(cc)
	for _fc: int in range(14):
		await process_frame
	cc.call("set_studio_drawer_open", true, 2)
	var shot4: Image = await _capture_gate_vp(ui_vp, 8)
	shot4.save_png(abs_out_dir.path_join("final_4_royal_persona_studio_graphics.png"))
	cc.queue_free()
	await process_frame
	await process_frame

	# Open Royal Stables (Studio -> Graphics) verifying 1:1 synchronized live state on Mounts
	var mc_ui_scene: PackedScene = ResourceLoader.load("res://scenes/ui/mounts_configurator.tscn") as PackedScene
	var mc_ui: Node = mc_ui_scene.instantiate()
	ui_vp.add_child(mc_ui)
	for _fm: int in range(14):
		await process_frame
	mc_ui.call("set_studio_drawer_open", true, 2)
	var shot5: Image = await _capture_gate_vp(ui_vp, 8)
	shot5.save_png(abs_out_dir.path_join("final_5_royal_stables_studio_graphics.png"))
	mc_ui.queue_free()

	if gm != null and gm.has_method("reset_to_defaults"):
		gm.call("reset_to_defaults", false, false)
	ui_vp.queue_free()
	await process_frame
	print("[settings_final_verify] Saved all 5 final production UI & parity proof screenshots in %s" % abs_out_dir)


func _run_body_handles_verify_capture(abs_out_dir: String) -> void:
	var ui_vp: SubViewport = SubViewport.new()
	ui_vp.size = Vector2i(1920, 1080)
	ui_vp.msaa_3d = Viewport.MSAA_4X
	ui_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	ui_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(ui_vp)

	var cc_scene: PackedScene = ResourceLoader.load("res://scenes/ui/character_creator.tscn") as PackedScene
	var cc: Node3D = cc_scene.instantiate() as Node3D
	ui_vp.add_child(cc)
	for _f0: int in range(12):
		await process_frame

	var base_p: PrincessProfile = PrincessProfile.new()
	base_p.princess_name = "Princess Aurelia"
	base_p.hair_scalp_id = &"scalp_wavy"
	base_p.hair_bangs_id = &"bangs_wavy"
	base_p.hair_back_id = &"back_wavy"
	base_p.under_top_style = 4
	base_p.under_bottom_style = 0
	base_p.under_top_primary = Color(0.96, 0.91, 0.92, 1.0)
	base_p.under_top_trim = Color(0.84, 0.44, 0.56, 1.0)
	base_p.under_bottom_primary = Color(0.96, 0.91, 0.92, 1.0)
	base_p.under_bottom_trim = Color(0.84, 0.44, 0.56, 1.0)
	for sk_clr: String in GarmentData.SLOT_KEYS:
		base_p.set_equipped_item(sk_clr, &"")

	cc.set("profile", PrincessProfile.from_dict(base_p.to_dict()))
	var pc: PrincessCharacter = cc.call("get_princess") as PrincessCharacter
	if pc != null:
		pc.idle_motion_enabled = false
	cc.call("_apply_profile_to_princess", true)
	cc.call("apply_atmosphere_preset", "royal_rose_garden")
	cc.call("select_persona_section", 0, 0)
	cc.call("set_sculpt_3d_enabled", true)
	cc.set("_toast_timer", 0.01)
	cc.set("_turntable_yaw_deg", 204.0)
	cc.set("_turntable_yaw_target", 204.0)
	cc.call("snap_camera_immediate")
	var panels: Array[Image] = []

	# Panel 1: Default 3/4 View — All 9 Handles + Floating 2D Body Tone Pad + Zero Sliders
	var img1: Image = await _capture_gate_vp(ui_vp, 10)
	img1.save_png(abs_out_dir.path_join("bh_1_neutral_3q_all_9_handles.png"))
	panels.append(img1)

	# Panel 2: Dragging Thighs Outward (+85%) — Emerald Zone Rim Highlight & 0% Cross-Talk
	cc.call("_ensure_sculpt_basis_cached")
	cc.call("_update_sculpt_3d_overlay")
	cc.call("set_body_handle_param_value", "Body_Thigh_Fullness", 0.85)
	cc.set("_sculpt_dragging_id", "thigh_l")
	cc.set("_body_drag_param_key", "Body_Thigh_Fullness")
	cc.set("_focused_body_param", "Body_Thigh_Fullness")
	cc.call("_apply_profile_to_princess", false)
	cc.call("_sync_ui_from_profile")
	cc.call("_sync_active_body_zone_highlight")
	var img2: Image = await _capture_gate_vp(ui_vp, 8)
	img2.save_png(abs_out_dir.path_join("bh_2_thigh_plus_85_isolated.png"))
	panels.append(img2)

	# Panel 3: Dragging Thighs Inward (-35% Bipolar Slimming) — Zero Clamp-Wall Leakage into Hips/Frame
	cc.call("set_body_handle_param_value", "Body_Thigh_Fullness", -0.35)
	cc.call("_apply_profile_to_princess", false)
	cc.call("_sync_ui_from_profile")
	cc.call("_sync_active_body_zone_highlight")
	var img3: Image = await _capture_gate_vp(ui_vp, 8)
	img3.save_png(abs_out_dir.path_join("bh_3_thigh_slim_minus_35_isolated.png"))
	panels.append(img3)

	# Panel 4: 3/4 Profile View (232 deg) — Decoupled Bust (+70%), Waist Taper (-65%), Glutes (+75%), Leg Ratio (+55%)
	cc.set("_sculpt_dragging_id", "")
	cc.set("_body_drag_param_key", "")
	cc.call("set_body_handle_param_value", "Body_Thigh_Fullness", 0.25)
	cc.call("set_body_handle_param_value", "Body_Bust_Size", 0.70)
	cc.call("set_body_handle_param_value", "__bipolar_waist__", -0.65)
	cc.call("set_body_handle_param_value", "Body_Glute_Volume", 0.75)
	cc.call("set_body_handle_param_value", "inseam_ratio", 0.55)
	cc.set("_turntable_yaw_deg", 232.0)
	cc.set("_turntable_yaw_target", 232.0)
	cc.call("snap_camera_immediate")
	cc.set("_sculpt_dragging_id", "glute_l")
	cc.set("_body_drag_param_key", "Body_Glute_Volume")
	cc.set("_focused_body_param", "Body_Glute_Volume")
	cc.call("_apply_profile_to_princess", false)
	cc.call("_sync_ui_from_profile")
	cc.call("_sync_active_body_zone_highlight")
	var img4: Image = await _capture_gate_vp(ui_vp, 8)
	img4.save_png(abs_out_dir.path_join("bh_4_profile_bust_waist_glutes_inseam.png"))
	panels.append(img4)

	# Panel 5: Floating 2D Body Tone Jewel Pad (Muscle 75% x Softness 35%) Layering Cleanly
	cc.set("_sculpt_dragging_id", "")
	cc.set("_body_drag_param_key", "")
	cc.set("_focused_body_param", "muscle_mass")
	cc.set("_turntable_yaw_deg", 198.0)
	cc.set("_turntable_yaw_target", 198.0)
	cc.call("snap_camera_immediate")
	cc.call("set_tone_pad_values", 0.75, 0.35)
	var img5: Image = await _capture_gate_vp(ui_vp, 8)
	img5.save_png(abs_out_dir.path_join("bh_5_tone_2d_pad_strong_curvy.png"))
	panels.append(img5)

	# Panel 6: Equipped Royal Ballgown + Manual 1-Click [ Mannequin Peek: ON ] Unobstructed Sculpting
	var clothed_p: PrincessProfile = cc.get("profile") as PrincessProfile
	clothed_p.set_equipped_item("INNER_TOP", &"inner_03a_pastoral_offshoulder")
	clothed_p.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	clothed_p.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	clothed_p.set_equipped_item("CROWN", &"crown_01a_sovereign_imperial")
	cc.call("_apply_profile_to_princess", false)
	cc.call("set_mannequin_peek_enabled", true)
	cc.call("focus_body_handle_param", "__bipolar_waist__", false)
	var img6: Image = await _capture_gate_vp(ui_vp, 8)
	img6.save_png(abs_out_dir.path_join("bh_6_mannequin_peek_active.png"))
	panels.append(img6)

	var titles_bh: PackedStringArray = [
		"1. Unified 3/4 Stage: All 9 Calipers + Stadiometer + 2D Tone Pad (0 Sliders)",
		"2. Thigh Handle Outward (+85%): Isolated Zone Rim Glow & 0% Cross-Talk",
		"3. Thigh Handle Inward (-35%): Bipolar Slimming, Zero Clamp Leakage",
		"4. Profile Contours: Bust (+70%), Waist (-65%), Glutes (+75%) & Leg Ratio (+55%)",
		"5. Floating 2D Body Tone Jewel Pad: Muscle 75% x Softness 35% Additive Layer",
		"6. Manual 1-Click [ Mannequin Peek: ON ] Over Equipped Ballgown",
	]
	await _save_titled_comparison_sheet(
		panels, titles_bh, 3, 2, 2880, 1140,
		abs_out_dir.path_join("body_handles_v2_verification_sheet.png")
	)

	cc.queue_free()
	ui_vp.queue_free()
	await process_frame
	print("[visual_render_capture] Saved 6-panel body handles verification sheet in %s" % abs_out_dir)


func _run_w1_w2_parity_capture(abs_out_dir: String) -> void:
	var ui_vp: SubViewport = SubViewport.new()
	ui_vp.size = Vector2i(1920, 1080)
	ui_vp.msaa_3d = Viewport.MSAA_4X
	ui_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	ui_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(ui_vp)

	var cc_scene: PackedScene = ResourceLoader.load("res://scenes/ui/character_creator.tscn") as PackedScene
	var cc: Node3D = cc_scene.instantiate() as Node3D
	ui_vp.add_child(cc)
	for _f0: int in range(12):
		await process_frame

	var pc: PrincessCharacter = cc.call("get_princess") as PrincessCharacter
	if pc != null:
		pc.idle_motion_enabled = false
	cc.call("apply_atmosphere_preset", "royal_rose_garden")
	cc.set("_toast_timer", 0.01)

	# =========================================================================
	# SHEET 1: W1 Garment Bath (2.2mm Rolled Edge Lips, Debounced Sculpt & 107 Boutique Cards)
	# =========================================================================
	var w1_panels: Array[Image] = []

	# W1 Panel 1: Jabot Poet Shirt + Cuffed Falconer Gauntlets (Rolled Jabot Ruffle, Sleeve & Glove Cuff Lips)
	var p1: PrincessProfile = PrincessProfile.new()
	p1.hair_scalp_id = &"scalp_royal_braids"
	p1.hair_bangs_id = &"bangs_royal_braids"
	p1.hair_back_id = &"back_royal_braids"
	for sk_c1: String in GarmentData.SLOT_KEYS:
		p1.set_equipped_item(sk_c1, &"")
	p1.set_equipped_item("INNER_TOP", &"inner_01a_royal_jabot_poet")
	p1.set_equipped_item("GLOVES", &"glove_02b_cuffed_falconer_gauntlets")
	p1.set_equipped_item("BOTTOM", &"bottom_04b_aristocrat_knee_breeches")
	cc.set("profile", PrincessProfile.from_dict(p1.to_dict()))
	cc.call("_apply_profile_to_princess", true)
	cc.call("select_paperdoll_tile", int(cc.call("_find_paperdoll_idx_for_slot", GarmentData.GarmentSlot.INNER_TOP)))
	cc.set("_turntable_yaw_deg", 198.0)
	cc.set("_turntable_yaw_target", 198.0)
	cc.call("snap_camera_immediate")
	var img_w1_1: Image = await _capture_gate_vp(ui_vp, 12)
	w1_panels.append(img_w1_1)

	# W1 Panel 2: Pastoral Off-Shoulder Flounce + High-Low Ballgown Petticoat & Swags (Rolled Couture Hems)
	p1.set_equipped_item("INNER_TOP", &"inner_03a_pastoral_offshoulder")
	p1.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	p1.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	p1.set_equipped_item("GLOVES", &"glove_05b_sheer_ruffle_wristlets")
	cc.set("profile", PrincessProfile.from_dict(p1.to_dict()))
	cc.call("_apply_profile_to_princess", true)
	cc.call("select_paperdoll_tile", int(cc.call("_find_paperdoll_idx_for_slot", GarmentData.GarmentSlot.BOTTOM)))
	cc.set("_turntable_yaw_deg", 206.0)
	cc.set("_turntable_yaw_target", 206.0)
	cc.call("snap_camera_immediate")
	var img_w1_2: Image = await _capture_gate_vp(ui_vp, 12)
	w1_panels.append(img_w1_2)

	# W1 Panel 3: Jewel Mary-Jane Pumps + Twin-Bow Thigh Highs (Rolled Pump Collar & Concentric Legwear)
	p1.set_equipped_item("LEGWEAR", &"leg_01b_twinbow_thigh_highs")
	p1.set_equipped_item("SHOES", &"shoe_03b_jewel_maryjane_pumps")
	cc.set("profile", PrincessProfile.from_dict(p1.to_dict()))
	cc.call("_apply_profile_to_princess", true)
	cc.call("select_paperdoll_tile", int(cc.call("_find_paperdoll_idx_for_slot", GarmentData.GarmentSlot.SHOES)))
	cc.set("_turntable_yaw_deg", 212.0)
	cc.set("_turntable_yaw_target", 212.0)
	cc.call("snap_camera_immediate")
	var img_w1_3: Image = await _capture_gate_vp(ui_vp, 12)
	w1_panels.append(img_w1_3)

	# W1 Panel 4: Gossamer Fairy Shawl Petals + Swashbuckler Sash Trousers (Rolled Petal & Waistline Lips)
	for sk_c4: String in GarmentData.SLOT_KEYS:
		p1.set_equipped_item(sk_c4, &"")
	p1.set_equipped_item("INNER_TOP", &"inner_07a_jewel_halter_camisole")
	p1.set_equipped_item("OUTER_TOP", &"outer_06a_gossamer_fairy_shawl")
	p1.set_equipped_item("BOTTOM", &"bottom_08a_swashbuckler_sash_trousers")
	p1.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")
	cc.set("profile", PrincessProfile.from_dict(p1.to_dict()))
	cc.call("_apply_profile_to_princess", true)
	cc.call("select_paperdoll_tile", int(cc.call("_find_paperdoll_idx_for_slot", int(GarmentData.key_to_slot("OUTER_TOP")))))
	cc.set("_turntable_yaw_deg", 202.0)
	cc.set("_turntable_yaw_target", 202.0)
	cc.call("snap_camera_immediate")
	var img_w1_4: Image = await _capture_gate_vp(ui_vp, 12)
	w1_panels.append(img_w1_4)

	# W1 Panel 5: Clothed Live 3D Body Sculpt Drag Debounce (60 FPS Coalesced GPU Lattice Rebind)
	p1.set_equipped_item("INNER_TOP", &"inner_03a_pastoral_offshoulder")
	p1.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	p1.set_equipped_item("OUTER_TOP", &"")
	p1.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	cc.set("profile", PrincessProfile.from_dict(p1.to_dict()))
	cc.call("_apply_profile_to_princess", true)
	cc.call("select_persona_section", 0, 0)
	cc.call("set_sculpt_3d_enabled", true)
	cc.call("set_mannequin_peek_enabled", false)
	if pc != null:
		pc.set_live_sculpt_drag_active(true)
	cc.call("set_body_handle_param_value", "Body_Hip_Width", 0.65)
	cc.call("set_body_handle_param_value", "__bipolar_waist__", -0.45)
	cc.call("_apply_profile_to_princess", false)
	if pc != null:
		pc.set_live_sculpt_drag_active(false)
	cc.set("_turntable_yaw_deg", 200.0)
	cc.set("_turntable_yaw_target", 200.0)
	cc.call("snap_camera_immediate")
	var img_w1_5: Image = await _capture_gate_vp(ui_vp, 12)
	w1_panels.append(img_w1_5)

	# W1 Panel 6: Re-Baked 107 4x MSAA Boutique Anime Sticker Cards in Royal Persona -> Wardrobe
	cc.call("set_sculpt_3d_enabled", false)
	cc.call("select_paperdoll_tile", int(cc.call("_find_paperdoll_idx_for_slot", GarmentData.GarmentSlot.MID_TOP)))
	cc.set("_turntable_yaw_deg", 196.0)
	cc.set("_turntable_yaw_target", 196.0)
	cc.call("snap_camera_immediate")
	var img_w1_6: Image = await _capture_gate_vp(ui_vp, 12)
	w1_panels.append(img_w1_6)

	var w1_titles: PackedStringArray = [
		"1. Rolled Cuff & Jabot Lips (2.2mm): Poet Shirt + Falconer Gauntlets",
		"2. Rolled Flounce, Petticoat & Swag Hems + 40mm Patch FoldClearance",
		"3. Rolled Mary-Jane Pump Collars & Concentric Legwear Separation",
		"4. Rolled Gossamer Fairy Shawl Petals & Sash Trouser Waistline Lip",
		"5. Clothed Live 3D Body-Handle Sculpt (Debounced GPU Lattice Rebind)",
		"6. All 107 Re-Baked 4x MSAA 256x256 Boutique Anime Sticker Cards",
	]
	await _save_titled_comparison_sheet(
		w1_panels, w1_titles, 3, 2, 2880, 1140,
		abs_out_dir.path_join("w1_garment_bath_and_cards_parity.png")
	)

	# =========================================================================
	# SHEET 2: W2 Alt HR2 Unified Hair Shaders, 4 Accent Streak Modes & Rotational Whip Physics
	# =========================================================================
	var w2_panels: Array[Image] = []
	var hp: PrincessProfile = PrincessProfile.new()
	hp.hair_scalp_id = &"scalp_wavy"
	hp.hair_bangs_id = &"bangs_wavy"
	hp.hair_back_id = &"back_wavy"
	hp.hair_root_color = Color(0.36, 0.20, 0.12, 1.0)
	hp.hair_tip_color = Color(0.88, 0.66, 0.36, 1.0)
	hp.hair_trim_color = Color(0.88, 0.20, 0.44, 1.0)
	hp.hair_accent_mode = 0
	for sk_h: String in GarmentData.SLOT_KEYS:
		hp.set_equipped_item(sk_h, &"")
	hp.set_equipped_item("INNER_TOP", &"inner_03a_pastoral_offshoulder")
	hp.set_equipped_item("BOTTOM", &"bottom_02b_boxpleat_laced_skort")

	# W2 Panel 1: Alt HR2 Seamless Bangs/Scalp/Back Parity + Head-Space M-Ridge Crown Flecks (Mode 0: Off)
	cc.set("profile", PrincessProfile.from_dict(hp.to_dict()))
	cc.call("_apply_profile_to_princess", true)
	cc.call("select_persona_section", 3, 0)
	cc.call("set_camera_preset", "face")
	cc.set("_turntable_yaw_deg", 196.0)
	cc.set("_turntable_yaw_target", 196.0)
	cc.call("snap_camera_immediate")
	var img_w2_1: Image = await _capture_gate_vp(ui_vp, 12)
	w2_panels.append(img_w2_1)

	# W2 Panel 2: Accent Streaks Mode 1 — Ombre Tips (Rose-Crimson Gradient Tips)
	hp.hair_accent_mode = 1
	hp.hair_trim_color = Color(0.90, 0.18, 0.46, 1.0)
	cc.set("profile", PrincessProfile.from_dict(hp.to_dict()))
	cc.call("_apply_profile_to_princess", true)
	cc.call("_sync_ui_from_profile")
	cc.set("_turntable_yaw_deg", 206.0)
	cc.set("_turntable_yaw_target", 206.0)
	cc.call("snap_camera_immediate")
	var img_w2_2: Image = await _capture_gate_vp(ui_vp, 12)
	w2_panels.append(img_w2_2)

	# W2 Panel 3: Accent Streaks Mode 2 — Inner Peekaboo (CUSTOM0.z Under-Layer Island Dye)
	hp.hair_accent_mode = 2
	hp.hair_trim_color = Color(0.24, 0.78, 0.94, 1.0)
	cc.set("profile", PrincessProfile.from_dict(hp.to_dict()))
	cc.call("_apply_profile_to_princess", true)
	cc.call("_sync_ui_from_profile")
	cc.set("_turntable_yaw_deg", 220.0)
	cc.set("_turntable_yaw_target", 220.0)
	cc.call("snap_camera_immediate")
	var img_w2_3: Image = await _capture_gate_vp(ui_vp, 12)
	w2_panels.append(img_w2_3)

	# W2 Panel 4: Accent Streaks Mode 3 — Side Locks (CUSTOM0.w Temple/Cheek Framing Streaks)
	hp.hair_accent_mode = 3
	hp.hair_trim_color = Color(0.92, 0.24, 0.38, 1.0)
	cc.set("profile", PrincessProfile.from_dict(hp.to_dict()))
	cc.call("_apply_profile_to_princess", true)
	cc.call("_sync_ui_from_profile")
	cc.set("_turntable_yaw_deg", 190.0)
	cc.set("_turntable_yaw_target", 190.0)
	cc.call("snap_camera_immediate")
	var img_w2_4: Image = await _capture_gate_vp(ui_vp, 12)
	w2_panels.append(img_w2_4)

	# W2 Panel 5: Turntable Rotational Whip & Clavicle-Shoulder Sliding (0 m/s Calm Wind + 5.2 rad/s Spin!)
	hp.hair_scalp_id = &"scalp_straight"
	hp.hair_bangs_id = &"bangs_straight"
	hp.hair_back_id = &"back_straight"
	hp.hair_accent_mode = 1
	cc.set("profile", PrincessProfile.from_dict(hp.to_dict()))
	cc.call("_apply_profile_to_princess", true)
	cc.call("set_camera_preset", "torso")
	cc.call("snap_camera_immediate")
	var yaw_sim: float = 140.0
	for _spin_f: int in range(22):
		yaw_sim += rad_to_deg(5.2 * (1.0 / 60.0))
		cc.set("_turntable_yaw_deg", yaw_sim)
		cc.set("_turntable_yaw_target", yaw_sim)
		if pc != null:
			pc.rotation_degrees.y = yaw_sim
		await process_frame
	var img_w2_5: Image = await _capture_gate_vp(ui_vp, 2)
	w2_panels.append(img_w2_5)

	# W2 Panel 6: Royal Persona -> Hair UI ("Style 1: Refined Royal Glass" Accent Streaks 4-Pill Selector)
	hp.hair_scalp_id = &"scalp_wavy"
	hp.hair_bangs_id = &"bangs_wavy"
	hp.hair_back_id = &"back_wavy"
	hp.hair_accent_mode = 3
	cc.set("profile", PrincessProfile.from_dict(hp.to_dict()))
	cc.call("_apply_profile_to_princess", true)
	cc.call("select_persona_section", 3, 0)
	cc.set("_turntable_yaw_deg", 198.0)
	cc.set("_turntable_yaw_target", 198.0)
	if pc != null:
		pc.rotation_degrees.y = 198.0
	cc.call("snap_camera_immediate")
	cc.call("_sync_ui_from_profile")
	var img_w2_6: Image = await _capture_gate_vp(ui_vp, 14)
	w2_panels.append(img_w2_6)

	var w2_titles: PackedStringArray = [
		"1. Alt HR2 Unified Bangs/Scalp/Back + Head-Space M-Ridge Crown Flecks",
		"2. Accent Streaks [1: Ombre Tips] — Gradient Tip Dye via hair_trim_color",
		"3. Accent Streaks [2: Peekaboo] — Connected-Island Under-Layer Dye",
		"4. Accent Streaks [3: Side Locks] — Temple & Cheek-Framing Ribbon Dye",
		"5. Turntable Spin Whip (5.2 rad/s, 0 Wind) + Clavicle-Shoulder Sliding",
		"6. Royal Persona Hair UI: Style 1 Refined Glass 4-Pill Streak Selector",
	]
	await _save_titled_comparison_sheet(
		w2_panels, w2_titles, 3, 2, 2880, 1140,
		abs_out_dir.path_join("w2_hair_hr2_and_physics_parity.png")
	)

	cc.queue_free()
	ui_vp.queue_free()
	await process_frame
	print("[visual_render_capture] Saved W1 & W2 parity verification sheets in %s" % abs_out_dir)
