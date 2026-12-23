extends SceneTree

const MOUNT_CHAR_SCENE_PATH: String = "res://scenes/entities/mount_character.tscn"
const MOUNTS_UI_SCENE_PATH: String = "res://scenes/ui/mounts_configurator.tscn"
const CREATOR_UI_SCENE_PATH: String = "res://scenes/ui/character_creator.tscn"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/ui/main_menu.tscn"
const CARDS_OUT_DIR: String = "res://scenes/ui/art/cards"
const DEFAULT_OUT_DIR: String = "test_output"

const CARD_W: int = 264
const CARD_H: int = 228
const PANEL_W: int = 512
const PANEL_H: int = 512


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var mode: String = "cards"
	var out_dir: String = DEFAULT_OUT_DIR
	var brain_dir: String = ""
	var mount_filter: String = ""
	var clip_filter: String = ""
	var custom_frames: int = 0
	var with_rider: bool = false

	for arg: String in args:
		if arg.begins_with("--mode="):
			mode = arg.substr(7)
		elif arg.begins_with("--out-dir="):
			out_dir = arg.substr(10)
		elif arg.begins_with("--brain-dir="):
			brain_dir = arg.substr(12)
		elif arg.begins_with("--mount="):
			mount_filter = arg.substr(8)
		elif arg.begins_with("--clip="):
			clip_filter = arg.substr(7)
		elif arg.begins_with("--frames="):
			custom_frames = int(arg.substr(9))
		elif arg == "--with-rider=true" or arg == "--with-rider":
			with_rider = true

	var abs_out_dir: String = out_dir
	if not abs_out_dir.is_absolute_path():
		abs_out_dir = ProjectSettings.globalize_path("res://").path_join(out_dir)
	DirAccess.make_dir_recursive_absolute(abs_out_dir)
	if not brain_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(brain_dir)

	# Let autoloads initialize
	await process_frame
	await process_frame

	if mode == "cards":
		await _render_all_mount_cards()
		quit(0)
		return
	elif mode == "sheets":
		await _render_mount_sheets(abs_out_dir)
		await _render_6species_anatomy_sheet(abs_out_dir, brain_dir)
		await _render_ui_screenshots(abs_out_dir, brain_dir)
		await _render_creator_parity_sheet(abs_out_dir, brain_dir)
		quit(0)
		return
	elif mode == "parity":
		await _render_creator_parity_sheet(abs_out_dir, brain_dir)
		quit(0)
		return
	elif mode == "playtest_verify":
		await _render_playtest_8panel_verify(abs_out_dir, brain_dir)
		quit(0)
		return
	elif mode == "v2_macro":
		await _render_v2_12panel_macro_proof(abs_out_dir, brain_dir)
		quit(0)
		return
	elif mode == "v5_macro":
		await _render_v5_10mount_macro_proof(abs_out_dir, brain_dir)
		quit(0)
		return
	elif mode == "bench8":
		await _run_vulkan_8racer_benchmark()
		quit(0)
		return
	elif mode == "video-models":
		await _render_video_models(abs_out_dir, mount_filter, custom_frames)
		quit(0)
		return
	elif mode == "video-anims":
		await _render_video_anims(abs_out_dir, mount_filter, clip_filter, custom_frames, with_rider)
		quit(0)
		return
	elif mode == "macros":
		await _render_macros_only(abs_out_dir, mount_filter)
		quit(0)
		return
	elif mode == "all":
		await _render_all_mount_cards()
		await _render_mount_sheets(abs_out_dir, brain_dir)
		await _render_6species_anatomy_sheet(abs_out_dir, brain_dir)
		await _render_ui_screenshots(abs_out_dir, brain_dir)
		await _render_creator_parity_sheet(abs_out_dir, brain_dir)
		await _render_playtest_8panel_verify(abs_out_dir, brain_dir)
		await _render_v2_12panel_macro_proof(abs_out_dir, brain_dir)
		await _render_v5_10mount_macro_proof(abs_out_dir, brain_dir)
		quit(0)
		return

	printerr("[render_mount_cards_and_sheets] Unknown mode: %s" % mode)
	quit(1)


func _create_studio_env() -> Environment:
	var env: Environment = Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.98
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.09, 0.17, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.98, 0.92, 0.90, 1.0)
	env.ambient_light_energy = 0.20
	return env


func _create_stage_vp(w: int, h: int, preset_id: String = "meadowbrook_pavilion") -> Dictionary:
	var vp: SubViewport = SubViewport.new()
	vp.own_world_3d = true
	vp.world_3d = World3D.new()
	vp.size = Vector2i(w, h)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = _create_studio_env()
	stage.add_child(world_env)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.light_color = Color(1.0, 0.97, 0.93, 1.0)
	key_light.light_energy = 1.05
	key_light.shadow_enabled = true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 22.0
	key_light.shadow_bias = 0.025
	key_light.shadow_normal_bias = 1.8
	key_light.shadow_blur = 0.45
	key_light.rotation_degrees = Vector3(-34.0, 44.0, 0.0)
	stage.add_child(key_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 28.0
	cam.current = true
	stage.add_child(cam)

	var backdrop: RoyalStageBackdrop = RoyalStageBackdrop.new()
	backdrop.name = "RoyalStageBackdrop"
	stage.add_child(backdrop)
	backdrop.configure_stage(-0.02, Vector2(0.0, 0.0), Vector3(0.0, 0.0, 3.40))
	backdrop.attach_screen_crease_pass(cam)
	backdrop.apply_world(preset_id, world_env, key_light, null, null)

	var anchor: Node3D = Node3D.new()
	stage.add_child(anchor)

	return {
		"vp": vp,
		"stage": stage,
		"cam": cam,
		"anchor": anchor,
		"world_env": world_env,
		"key_light": key_light,
		"backdrop": backdrop,
		"preset_id": preset_id,
	}


func _capture_vp(vp: SubViewport, frames: int = 5) -> Image:
	for _i: int in range(frames):
		await process_frame
	return vp.get_texture().get_image()


func _frame_mount(ctx: Dictionary, mount_char: Node3D, pitch_deg: float, fill_factor: float, aspect: float = 1.0, max_dist: float = 15.5) -> void:
	var cam: Camera3D = ctx["cam"] as Camera3D
	var backdrop: RoyalStageBackdrop = ctx.get("backdrop", null) as RoyalStageBackdrop
	var world_env: WorldEnvironment = ctx.get("world_env", null) as WorldEnvironment
	var key_light: DirectionalLight3D = ctx.get("key_light", null) as DirectionalLight3D
	var preset_id: String = String(ctx.get("preset_id", "meadowbrook_pavilion"))
	if backdrop != null and world_env != null and key_light != null:
		backdrop.apply_world(preset_id, world_env, key_light, null, mount_char)

	var aabb: AABB = AABB(Vector3(-0.9, 0.0, -1.2), Vector3(1.8, 1.9, 2.4))
	if mount_char != null and mount_char.has_method("get_visual_aabb"):
		var live_aabb: AABB = mount_char.call("get_visual_aabb") as AABB
		if live_aabb.size.length() > 0.1:
			aabb = live_aabb
	if max_dist <= 8.0 and aabb.size.z > 3.8:
		var excess_z: float = aabb.size.z - 3.6
		aabb.position.z += excess_z * 0.5
		aabb.size.z = 3.6
	var center: Vector3 = aabb.position + aabb.size * 0.5
	cam.fov = clampf(28.0 + maxf(0.0, aabb.size.length() - 4.0) * 3.5, 28.0, 38.0)
	var fov_rad: float = deg_to_rad(cam.fov)
	var half_fov_v: float = fov_rad * 0.5
	var tan_half_v: float = tan(half_fov_v)
	var tan_half_h: float = tan_half_v * maxf(aspect, 0.5)
	var half_fov_h: float = atan(tan_half_h)
	var min_half_fov: float = minf(half_fov_v, half_fov_h)
	var sphere_dist: float = (aabb.size.length() * 0.50 * (fill_factor / 1.15)) / maxf(sin(min_half_fov), 0.05)
	var span_v: float = aabb.size.y * fill_factor
	var span_h: float = maxf(aabb.size.x * 0.88, aabb.size.z * 0.78) * fill_factor * 0.92
	var dist_v: float = span_v / (2.0 * tan_half_v)
	var dist_h: float = span_h / (2.0 * tan_half_h)
	var dist: float = clampf(maxf(sphere_dist, maxf(dist_v, dist_h)), 2.4, max_dist)
	var pitch_rad: float = deg_to_rad(pitch_deg)
	var pos: Vector3 = Vector3(center.x, center.y + dist * sin(pitch_rad), center.z + dist * cos(pitch_rad))
	cam.look_at_from_position(pos, center, Vector3.UP)
	if backdrop != null:
		var anchor: Node3D = ctx.get("anchor", null) as Node3D
		var yaw_deg: float = anchor.rotation_degrees.y if anchor != null else 145.0
		var face_excl: Vector4 = Vector4(0.0, -99.0, 0.0, 0.0)
		if mount_char != null and mount_char.has_method("get_rider_face_exclusion_sphere"):
			face_excl = mount_char.call("get_rider_face_exclusion_sphere") as Vector4
		backdrop.update_camera_framing(cam, dist, center.y, yaw_deg, face_excl)


func _render_all_mount_cards() -> void:
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	if wdb == null or not wdb.has_method("get_mounts_by_domain"):
		printerr("[render_mount_cards_and_sheets] WardrobeDB missing mount API")
		return
	if not ResourceLoader.exists(MOUNT_CHAR_SCENE_PATH):
		printerr("[render_mount_cards_and_sheets] Missing %s" % MOUNT_CHAR_SCENE_PATH)
		return

	var abs_cards_dir: String = ProjectSettings.globalize_path(CARDS_OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_cards_dir)

	var ctx: Dictionary = _create_stage_vp(CARD_W, CARD_H, "royal_atelier")
	var vp: SubViewport = ctx["vp"] as SubViewport
	var anchor: Node3D = ctx["anchor"] as Node3D

	var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	var mount_char: Node3D = packed.instantiate() as Node3D
	anchor.add_child(mount_char)

	var all_mounts: Array[Resource] = []
	for dom: int in [0, 1]:
		var arr: Variant = wdb.call("get_mounts_by_domain", dom)
		if arr is Array:
			for m: Variant in arr as Array:
				if m is Resource:
					all_mounts.append(m as Resource)

	for md: Resource in all_mounts:
		var mid: String = String(md.get("id"))
		var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
		mount_char.call("load_mount", md, cfg)
		_snap_mount_gait_immediate(mount_char, 0)
		anchor.rotation_degrees = Vector3(0.0, 146.0, 0.0)
		await process_frame
		await process_frame
		_frame_mount(ctx, mount_char, 8.0, 1.12, float(CARD_W) / float(CARD_H))
		var img: Image = await _capture_vp(vp, 6)
		var out_path: String = abs_cards_dir.path_join("%s.png" % mid)
		var err: Error = img.save_png(out_path)
		print("[render_cards] Saved %s (err=%d)" % [out_path, err])

	vp.queue_free()


func _render_mount_sheets(abs_out_dir: String, brain_dir: String = "") -> void:
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	if wdb == null or not wdb.has_method("get_mounts_by_domain"):
		return
	var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	if packed == null:
		return

	var ctx: Dictionary = _create_stage_vp(PANEL_W, PANEL_H, "meadowbrook_pavilion")
	var vp: SubViewport = ctx["vp"] as SubViewport
	var anchor: Node3D = ctx["anchor"] as Node3D
	var mount_char: Node3D = packed.instantiate() as Node3D
	anchor.add_child(mount_char)

	var princess_prof: PrincessProfile = _make_clothed_rider_profile(wdb, 1.63)

	for dom: int in [0, 1]:
		var arr: Variant = wdb.call("get_mounts_by_domain", dom)
		if not (arr is Array) or (arr as Array).is_empty():
			continue
		var list: Array = arr as Array
		var panels: Array[Image] = []

		# Row 1: 3/4 Heroic Idle View
		for m: Variant in list:
			var md: Resource = m as Resource
			var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
			mount_char.call("load_mount", md, cfg)
			if mount_char.has_method("set_rider_visible"):
				mount_char.call("set_rider_visible", false, null)
			_snap_mount_gait_immediate(mount_char, 0)
			anchor.rotation_degrees = Vector3(0.0, 145.0, 0.0)
			await process_frame
			await process_frame
			_frame_mount(ctx, mount_char, 8.0, 1.24)
			panels.append(await _capture_vp(vp, 6))

		# Row 2: Dynamic Gait + Princess Rider Preview
		for m: Variant in list:
			var md: Resource = m as Resource
			var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
			mount_char.call("load_mount", md, cfg)
			_snap_mount_gait_immediate(mount_char, 2) # Gallop / Soar
			if mount_char.has_method("set_rider_visible"):
				mount_char.call("set_rider_visible", true, princess_prof)
			anchor.rotation_degrees = Vector3(0.0, 118.0, 0.0)
			await process_frame
			await process_frame
			_frame_mount(ctx, mount_char, 10.0, 1.32)
			panels.append(await _capture_vp(vp, 12))

		var fname: String = "m3_terrestrial_mounts_sheet.png" if dom == 0 else "m3_flying_mounts_sheet.png"
		var sheet_path: String = abs_out_dir.path_join(fname)
		_save_contact_sheet(panels, list.size(), 2, sheet_path)
		print("[render_sheets] Saved %s" % sheet_path)
		if not brain_dir.is_empty():
			var bpath: String = brain_dir.path_join(fname)
			_save_contact_sheet(panels, list.size(), 2, bpath)
			print("[render_sheets] Saved %s" % bpath)

	vp.queue_free()


func _render_6species_anatomy_sheet(abs_out_dir: String, brain_dir: String) -> void:
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	if wdb == null or not wdb.has_method("get_mount"):
		return
	var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	if packed == null:
		return

	var ctx: Dictionary = _create_stage_vp(PANEL_W, PANEL_H, "meadowbrook_pavilion")
	var vp: SubViewport = ctx["vp"] as SubViewport
	var anchor: Node3D = ctx["anchor"] as Node3D
	var mount_char: Node3D = packed.instantiate() as Node3D
	anchor.add_child(mount_char)

	var species_ids: Array[StringName] = [
		&"mount_horse", &"mount_kirin", &"mount_lion",
		&"mount_griffin", &"mount_wyvern", &"mount_dragon"
	]
	var panels: Array[Image] = []

	# Row 1: Close-up 3/4 heroic view of each of the 6 distinct species families
	for sid: StringName in species_ids:
		var md: Resource = wdb.call("get_mount", sid) as Resource
		if md == null:
			continue
		var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
		mount_char.call("load_mount", md, cfg)
		if mount_char.has_method("set_rider_visible"):
			mount_char.call("set_rider_visible", false, null)
		_snap_mount_gait_immediate(mount_char, 0)
		anchor.rotation_degrees = Vector3(0.0, 144.0, 0.0)
		await process_frame
		await process_frame
		_frame_mount(ctx, mount_char, 7.0, 1.12, 1.0)
		panels.append(await _capture_vp(vp, 6))

	# Row 2: Crisp Side Silhouette in dynamic action gait (Gallop / Soar)
	for sid: StringName in species_ids:
		var md: Resource = wdb.call("get_mount", sid) as Resource
		if md == null:
			continue
		var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
		mount_char.call("load_mount", md, cfg)
		if mount_char.has_method("set_rider_visible"):
			mount_char.call("set_rider_visible", false, null)
		_snap_mount_gait_immediate(mount_char, 2)
		anchor.rotation_degrees = Vector3(0.0, 96.0, 0.0)
		await process_frame
		await process_frame
		_frame_mount(ctx, mount_char, 4.0, 1.18, 1.0)
		panels.append(await _capture_vp(vp, 8))

	var out_path: String = abs_out_dir.path_join("m3_6species_anatomy_sheet.png")
	_save_contact_sheet(panels, species_ids.size(), 2, out_path)
	print("[render_sheets] Saved %s" % out_path)
	if not brain_dir.is_empty():
		var bpath: String = brain_dir.path_join("m3_6species_anatomy_sheet.png")
		_save_contact_sheet(panels, species_ids.size(), 2, bpath)
		print("[render_sheets] Saved %s" % bpath)
	vp.queue_free()


func _render_ui_screenshots(abs_out_dir: String, brain_dir: String) -> void:
	if not ResourceLoader.exists(MOUNTS_UI_SCENE_PATH):
		printerr("[render_ui] Missing %s" % MOUNTS_UI_SCENE_PATH)
		return

	var win: Window = get_root()
	win.size = Vector2i(1920, 1080)
	win.msaa_3d = Viewport.MSAA_4X
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	var packed: PackedScene = ResourceLoader.load(MOUNTS_UI_SCENE_PATH) as PackedScene
	var ui_stage: Node3D = packed.instantiate() as Node3D
	win.add_child(ui_stage)
	await process_frame
	await process_frame
	await process_frame

	var shots: Array[Dictionary] = [
		{"name": "m3_ui_tab0_terrestrial.png", "domain": 0, "mount": &"mount_kirin", "tab": 0, "gait": 0, "rider": true, "yaw": 148.0, "cam": "full"},
		{"name": "m3_ui_tab0_flying.png", "domain": 1, "mount": &"mount_dragon", "tab": 0, "gait": 1, "rider": false, "yaw": 148.0, "cam": "wingspan"},
		{"name": "m3_ui_tab1_coat_wings.png", "domain": 1, "mount": &"mount_alicorn", "tab": 1, "gait": 0, "rider": false, "yaw": 146.0, "cam": "wingspan"},
		{"name": "m3_ui_tab2_mane_eyes_tack.png", "domain": 0, "mount": &"mount_unicorn", "tab": 2, "gait": 0, "rider": false, "yaw": 158.0, "cam": "head"},
	]

	var ui_panels: Array[Image] = []
	for sh: Dictionary in shots:
		ui_stage.call("select_domain", int(sh["domain"]))
		ui_stage.call("select_mount_by_id", sh["mount"] as StringName)
		ui_stage.call("select_tab", int(sh["tab"]))
		ui_stage.call("set_rider_preview", bool(sh["rider"]))
		ui_stage.call("set_camera_preset", String(sh["cam"]))
		ui_stage.call("set_gait_mode", int(sh["gait"]))
		_snap_mount_gait_immediate(_find_mount_character(ui_stage), int(sh["gait"]))
		ui_stage.call("set_turntable_yaw", float(sh["yaw"]))
		ui_stage.call("snap_camera_immediate")
		ui_stage.call("hide_toast_immediate")
		for _f: int in range(10):
			await process_frame
		var img: Image = win.get_texture().get_image()
		if not brain_dir.is_empty():
			var bpath: String = brain_dir.path_join(String(sh["name"]))
			img.save_png(bpath)
			print("[render_ui] Saved %s" % bpath)
		var scaled: Image = img.duplicate() as Image
		scaled.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		ui_panels.append(scaled)

	var sheet_path: String = abs_out_dir.path_join("m3_mounts_configurator_ui_sheet.png")
	_save_contact_sheet(ui_panels, 2, 2, sheet_path)
	print("[render_ui] Saved %s" % sheet_path)
	ui_stage.queue_free()
	await process_frame

	if not brain_dir.is_empty() and ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		var mm_packed: PackedScene = ResourceLoader.load(MAIN_MENU_SCENE_PATH) as PackedScene
		if mm_packed != null:
			var mm_node: Node = mm_packed.instantiate()
			win.add_child(mm_node)
			for _f: int in range(12):
				await process_frame
			var mm_img: Image = win.get_texture().get_image()
			var mm_path: String = brain_dir.path_join("m3_main_menu.png")
			mm_img.save_png(mm_path)
			print("[render_ui] Saved %s" % mm_path)
			mm_node.queue_free()


func _render_creator_parity_sheet(abs_out_dir: String, brain_dir: String) -> void:
	if not ResourceLoader.exists(CREATOR_UI_SCENE_PATH) or not ResourceLoader.exists(MOUNTS_UI_SCENE_PATH):
		printerr("[render_parity] Missing creator or mounts UI scene")
		return

	var win: Window = get_root()
	win.size = Vector2i(1920, 1080)
	win.msaa_3d = Viewport.MSAA_4X
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	var panels: Array[Image] = []

	# 1) Princess Creator: Meadowbrook Pavilion & Twilight Cinema
	var cc_packed: PackedScene = ResourceLoader.load(CREATOR_UI_SCENE_PATH) as PackedScene
	var cc_node: Node3D = cc_packed.instantiate() as Node3D
	win.add_child(cc_node)
	for _f: int in range(6):
		await process_frame

	cc_node.call("apply_atmosphere_preset", "meadowbrook_pavilion")
	if cc_node.has_method("set_camera_preset"):
		cc_node.call("set_camera_preset", "full")
	for _f: int in range(12):
		await process_frame
	var cc_meadow: Image = win.get_texture().get_image()
	if not brain_dir.is_empty():
		cc_meadow.save_png(brain_dir.path_join("m3_parity_princess_meadow.png"))

	cc_node.call("apply_atmosphere_preset", "twilight_cinema")
	for _f: int in range(12):
		await process_frame
	var cc_twilight: Image = win.get_texture().get_image()
	if not brain_dir.is_empty():
		cc_twilight.save_png(brain_dir.path_join("m3_parity_princess_twilight.png"))

	cc_node.queue_free()
	await process_frame
	await process_frame

	# 2) Mounts Configurator: Meadowbrook Pavilion & Twilight Cinema
	var mc_packed: PackedScene = ResourceLoader.load(MOUNTS_UI_SCENE_PATH) as PackedScene
	var mc_node: Node3D = mc_packed.instantiate() as Node3D
	win.add_child(mc_node)
	for _f: int in range(6):
		await process_frame

	mc_node.call("select_domain", 0)
	mc_node.call("select_mount_by_id", &"mount_kirin")
	mc_node.call("select_tab", 0)
	mc_node.call("set_rider_preview", true)
	mc_node.call("set_camera_preset", "full")
	mc_node.call("set_gait_mode", 0)
	_snap_mount_gait_immediate(_find_mount_character(mc_node), 0)
	mc_node.call("set_turntable_yaw", 148.0)
	mc_node.call("apply_atmosphere_preset", "meadowbrook_pavilion")
	mc_node.call("snap_camera_immediate")
	mc_node.call("hide_toast_immediate")
	for _f: int in range(12):
		await process_frame
	var mc_meadow: Image = win.get_texture().get_image()
	if not brain_dir.is_empty():
		mc_meadow.save_png(brain_dir.path_join("m3_parity_mounts_meadow.png"))

	mc_node.call("select_domain", 1)
	mc_node.call("select_mount_by_id", &"mount_alicorn")
	mc_node.call("select_tab", 0)
	mc_node.call("set_rider_preview", false)
	mc_node.call("set_camera_preset", "wingspan")
	mc_node.call("set_gait_mode", 1)
	_snap_mount_gait_immediate(_find_mount_character(mc_node), 1)
	mc_node.call("set_turntable_yaw", 148.0)
	mc_node.call("apply_atmosphere_preset", "twilight_cinema")
	mc_node.call("snap_camera_immediate")
	mc_node.call("hide_toast_immediate")
	for _f: int in range(12):
		await process_frame
	var mc_twilight: Image = win.get_texture().get_image()
	if not brain_dir.is_empty():
		mc_twilight.save_png(brain_dir.path_join("m3_parity_mounts_twilight.png"))

	mc_node.queue_free()
	await process_frame

	# Compose 2x2 Parity Sheet: Row 1 = Meadowbrook (Princess | Mounts), Row 2 = Twilight Cinema (Princess | Mounts)
	for raw_img: Image in [cc_meadow, mc_meadow, cc_twilight, mc_twilight]:
		var scaled: Image = raw_img.duplicate() as Image
		scaled.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		panels.append(scaled)

	var parity_path: String = abs_out_dir.path_join("m3_creator_parity_sheet.png")
	_save_contact_sheet(panels, 2, 2, parity_path)
	print("[render_parity] Saved %s" % parity_path)
	if not brain_dir.is_empty():
		var bpath: String = brain_dir.path_join("m3_creator_parity_sheet.png")
		_save_contact_sheet(panels, 2, 2, bpath)
		print("[render_parity] Saved %s" % bpath)


func _find_mount_character(node: Node) -> Node3D:
	if node == null:
		return null
	if node is MountCharacter:
		return node as Node3D
	for ch: Node in node.get_children():
		var found: Node3D = _find_mount_character(ch)
		if found != null:
			return found
	return node.find_child("MountCharacter", true, false) as Node3D


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch: Node in node.get_children():
		var found: Skeleton3D = _find_skeleton(ch)
		if found != null:
			return found
	return null


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch: Node in node.get_children():
		var found: AnimationPlayer = _find_anim_player(ch)
		if found != null:
			return found
	return null


func _snap_mount_gait_immediate(mount_char: Node3D, gait: int) -> void:
	if mount_char == null:
		return
	if mount_char.has_method("set_gait_mode"):
		mount_char.call("set_gait_mode", gait)
	var ap: AnimationPlayer = _find_anim_player(mount_char)
	if ap != null and not String(ap.current_animation).is_empty():
		var cur_anim: StringName = ap.current_animation
		ap.play(cur_anim, 0.0)
		var anim_res: Animation = ap.get_animation(cur_anim)
		var adv_t: float = 0.5
		if anim_res != null and anim_res.length > 0.05:
			if gait == 2:
				# Quarter-cycle peak airborne stride extension (phase = pi/2, sin = 1.0!)
				adv_t = anim_res.length * 0.25
			elif gait == 3:
				adv_t = anim_res.length * 0.50
			else:
				adv_t = anim_res.length * 0.20
		ap.advance(adv_t)
	var skel: Skeleton3D = _find_skeleton(mount_char)
	if skel != null:
		skel.force_update_all_bone_transforms()


func _bone_world_pos(mount_char: Node3D, bone_name: String, fallback: Vector3) -> Vector3:
	if mount_char == null:
		return fallback
	var skel: Skeleton3D = _find_skeleton(mount_char)
	if skel == null:
		return fallback
	var idx: int = skel.find_bone(bone_name)
	if idx < 0:
		return fallback
	return skel.global_transform * skel.get_bone_global_pose(idx).origin


func _frame_mount_macro(
	ctx: Dictionary,
	mount_char: Node3D,
	focus_world: Vector3,
	dist: float,
	pitch_deg: float,
	preset_override: String = ""
) -> void:
	var cam: Camera3D = ctx["cam"] as Camera3D
	var backdrop: RoyalStageBackdrop = ctx.get("backdrop", null) as RoyalStageBackdrop
	var world_env: WorldEnvironment = ctx.get("world_env", null) as WorldEnvironment
	var key_light: DirectionalLight3D = ctx.get("key_light", null) as DirectionalLight3D
	var preset_id: String = preset_override if not preset_override.is_empty() else String(ctx.get("preset_id", "royal_rose_garden"))
	if backdrop != null and world_env != null and key_light != null:
		backdrop.apply_world(preset_id, world_env, key_light, null, mount_char)

	var pitch_rad: float = deg_to_rad(pitch_deg)
	var pos: Vector3 = Vector3(
		focus_world.x,
		focus_world.y + dist * sin(pitch_rad),
		focus_world.z + dist * cos(pitch_rad)
	)
	cam.look_at_from_position(pos, focus_world, Vector3.UP)
	if backdrop != null:
		var anchor: Node3D = ctx.get("anchor", null) as Node3D
		var yaw_deg: float = anchor.rotation_degrees.y if anchor != null else 180.0
		var face_excl: Vector4 = Vector4(0.0, -99.0, 0.0, 0.0)
		if mount_char != null and mount_char.has_method("get_rider_face_exclusion_sphere"):
			face_excl = mount_char.call("get_rider_face_exclusion_sphere") as Vector4
		backdrop.update_camera_framing(cam, dist, focus_world.y, yaw_deg, face_excl)


func _render_playtest_8panel_verify(abs_out_dir: String, brain_dir: String) -> void:
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	if wdb == null or not wdb.has_method("get_mount"):
		printerr("[render_playtest] WardrobeDB missing get_mount")
		return
	var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	if packed == null:
		printerr("[render_playtest] Missing %s" % MOUNT_CHAR_SCENE_PATH)
		return

	var cell_sz: int = 700
	var ctx: Dictionary = _create_stage_vp(cell_sz, cell_sz, "royal_rose_garden")
	var vp: SubViewport = ctx["vp"] as SubViewport
	var anchor: Node3D = ctx["anchor"] as Node3D
	var mount_char: Node3D = packed.instantiate() as Node3D
	anchor.add_child(mount_char)

	var specs: Array[Dictionary] = [
		# 1. Screenshot 1: Horse 3/4 Front-Left (Head, Neck, Saddle, Stirrup, Legs)
		{"id": &"mount_horse", "yaw": 238.0, "pitch": 7.0, "dist": 5.10, "mode": "torso", "offset": Vector3(0.0, 0.04, 0.0)},
		# 2. Screenshot 2: Horse Rear-3/4 Tail (Croup, Saddle Cantle, Tail, Hind Legs)
		{"id": &"mount_horse", "yaw": 18.0, "pitch": 10.0, "dist": 4.85, "mode": "hips", "offset": Vector3(0.0, -0.04, 0.0)},
		# 3. Screenshot 3: Dragon Front-3/4 Head, Eyes, Horns & Chest
		{"id": &"mount_dragon", "yaw": 196.0, "pitch": 6.0, "dist": 4.40, "mode": "head_chest", "offset": Vector3(0.0, 0.0, 0.0)},
		# 4. Screenshot 4: Dragon Pure Left Side Profile (Torso, Saddle & 4 Watertight Legs)
		{"id": &"mount_dragon", "yaw": 270.0, "pitch": 5.0, "dist": 9.40, "mode": "torso", "offset": Vector3(0.0, 0.0, 0.0)},
		# 5. Screenshot 5: Dragon Rear-3/4 Wing Arm, Finger Spars, Membrane & Saddle
		{"id": &"mount_dragon", "yaw": 22.0, "pitch": 12.0, "dist": 8.40, "mode": "hips", "offset": Vector3(0.0, 0.12, 0.0)},
		# 6. Screenshot 6: Alicorn Rear-3/4 Folded Feathered Wings & Tail
		{"id": &"mount_alicorn", "yaw": 20.0, "pitch": 13.0, "dist": 5.10, "mode": "hips", "offset": Vector3(0.0, 0.08, 0.0)},
		# 7. Screenshot 7: Wyvern Left-3/4 Head, Eyes, Saddle & Ground Wing-Perch
		{"id": &"mount_wyvern", "yaw": 242.0, "pitch": 8.0, "dist": 7.60, "mode": "torso", "offset": Vector3(0.0, 0.04, 0.0)},
		# 8. Griffin Cross-Check: Rear-3/4 Folded Wings & Saddle Close-Up
		{"id": &"mount_griffin", "yaw": 32.0, "pitch": 12.0, "dist": 4.85, "mode": "hips", "offset": Vector3(0.0, 0.04, 0.0)},
	]

	var panels: Array[Image] = []
	for sp: Dictionary in specs:
		var sid: StringName = sp["id"] as StringName
		var md: Resource = wdb.call("get_mount", sid) as Resource
		if md == null:
			continue
		var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
		cfg["show_tack"] = true
		mount_char.call("load_mount", md, cfg)
		if mount_char.has_method("set_rider_visible"):
			mount_char.call("set_rider_visible", false, null)
		_snap_mount_gait_immediate(mount_char, 0)
		anchor.rotation_degrees = Vector3(0.0, float(sp["yaw"]), 0.0)
		await process_frame
		await process_frame

		var fmode: String = String(sp.get("mode", "world"))
		var focus_w: Vector3 = Vector3(0.0, 0.95, 0.0)
		if fmode == "head_chest":
			var head_p: Vector3 = _bone_world_pos(mount_char, "Head", Vector3(0.0, 1.15, 0.90))
			var chest_p: Vector3 = _bone_world_pos(mount_char, "Chest", Vector3(0.0, 0.85, 0.30))
			focus_w = head_p.lerp(chest_p, 0.35)
		elif fmode == "torso":
			var chest_p: Vector3 = _bone_world_pos(mount_char, "Chest", Vector3(0.0, 1.05, 0.15))
			var pelvis_p: Vector3 = _bone_world_pos(mount_char, "Pelvis", Vector3(0.0, 1.00, -0.25))
			focus_w = chest_p.lerp(pelvis_p, 0.45) + (sp.get("offset", Vector3.ZERO) as Vector3)
		elif fmode == "hips":
			var pelvis_p: Vector3 = _bone_world_pos(mount_char, "Pelvis", Vector3(0.0, 1.00, -0.20))
			var chest_p: Vector3 = _bone_world_pos(mount_char, "Chest", Vector3(0.0, 1.05, 0.15))
			focus_w = pelvis_p.lerp(chest_p, 0.25) + (sp.get("offset", Vector3.ZERO) as Vector3)
		else:
			focus_w = sp.get("focus", Vector3(0.0, 0.95, 0.0)) as Vector3

		_frame_mount_macro(ctx, mount_char, focus_w, float(sp["dist"]), float(sp["pitch"]))
		panels.append(await _capture_vp(vp, 7))

	var out_path: String = abs_out_dir.path_join("m3_playtest_8panel_verify.png")
	_save_contact_sheet(panels, 4, 2, out_path)
	print("[render_playtest] Saved %s" % out_path)
	if not brain_dir.is_empty():
		var bpath: String = brain_dir.path_join("m3_playtest_8panel_verify.png")
		_save_contact_sheet(panels, 4, 2, bpath)
		print("[render_playtest] Saved %s" % bpath)
	vp.queue_free()


func _render_v2_12panel_macro_proof(abs_out_dir: String, brain_dir: String) -> void:
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	if wdb == null or not wdb.has_method("get_mount"):
		printerr("[render_v2_macro] WardrobeDB missing get_mount")
		return
	var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	if packed == null:
		printerr("[render_v2_macro] Missing %s" % MOUNT_CHAR_SCENE_PATH)
		return

	var cell_sz: int = 600
	var ctx: Dictionary = _create_stage_vp(cell_sz, cell_sz, "royal_rose_garden")
	var vp: SubViewport = ctx["vp"] as SubViewport
	var anchor: Node3D = ctx["anchor"] as Node3D
	var mount_char: Node3D = packed.instantiate() as Node3D
	anchor.add_child(mount_char)

	var specs: Array[Dictionary] = [
		# Row 1: Head / Orbital Eyes / Option H2 Diadem + Low Pectoral Collar close-ups
		{"id": &"mount_horse", "gait": 0, "yaw": 146.0, "pitch": 6.0, "dist": 2.30, "mode": "head", "offset": Vector3(0.0, -0.10, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_kirin", "gait": 0, "yaw": 148.0, "pitch": 6.0, "dist": 2.65, "mode": "head", "offset": Vector3(0.0, 0.02, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_unicorn", "gait": 0, "yaw": 146.0, "pitch": 6.0, "dist": 2.40, "mode": "head", "offset": Vector3(0.0, -0.04, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_dragon", "gait": 0, "yaw": 158.0, "pitch": 5.0, "dist": 2.80, "mode": "head", "offset": Vector3(0.0, -0.05, 0.0), "preset": "royal_rose_garden"},
		# Row 2: 4-Tier Shingled Avian Wings close-ups
		{"id": &"mount_pegasus", "gait": 2, "yaw": 132.0, "pitch": 12.0, "dist": 6.80, "mode": "torso", "offset": Vector3(0.0, 0.16, 0.0), "preset": "sunset_terrace"},
		{"id": &"mount_pegasus", "gait": 0, "yaw": 242.0, "pitch": 8.0, "dist": 4.95, "mode": "torso", "offset": Vector3(0.0, 0.10, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_alicorn", "gait": 0, "yaw": 22.0, "pitch": 12.0, "dist": 4.95, "mode": "pelvis", "offset": Vector3(0.0, 0.12, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_griffin", "gait": 0, "yaw": 138.0, "pitch": 8.0, "dist": 4.25, "mode": "torso", "offset": Vector3(0.0, 0.10, 0.0), "preset": "royal_rose_garden"},
		# Row 3: Option D1 Bat-Wings & Saddle close-ups
		{"id": &"mount_dragon", "gait": 0, "yaw": 242.0, "pitch": 9.0, "dist": 7.60, "mode": "torso", "offset": Vector3(0.0, 0.08, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_dragon", "gait": 2, "yaw": 136.0, "pitch": 14.0, "dist": 8.80, "mode": "torso", "offset": Vector3(0.0, 0.12, 0.0), "preset": "sunset_terrace"},
		{"id": &"mount_wyvern", "gait": 0, "yaw": 238.0, "pitch": 8.0, "dist": 6.20, "mode": "torso", "offset": Vector3(0.0, 0.06, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_lion", "gait": 0, "yaw": 142.0, "pitch": 8.0, "dist": 4.20, "mode": "torso", "offset": Vector3(0.0, 0.06, 0.0), "preset": "royal_rose_garden"},
	]

	var panels: Array[Image] = []
	for sp: Dictionary in specs:
		var sid: StringName = sp["id"] as StringName
		var md: Resource = wdb.call("get_mount", sid) as Resource
		if md == null:
			continue
		var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
		cfg["show_tack"] = true
		mount_char.call("load_mount", md, cfg)
		if mount_char.has_method("set_rider_visible"):
			mount_char.call("set_rider_visible", false, null)
		_snap_mount_gait_immediate(mount_char, int(sp["gait"]))
		anchor.rotation_degrees = Vector3(0.0, float(sp["yaw"]), 0.0)
		await process_frame
		await process_frame

		var fmode: String = String(sp["mode"])
		var off: Vector3 = sp["offset"] as Vector3
		var focus_w: Vector3 = Vector3(0.0, 0.95, 0.0)
		if fmode == "head":
			var head_p: Vector3 = _bone_world_pos(mount_char, "Head", Vector3(0.0, 1.35, 0.65))
			var chest_p: Vector3 = _bone_world_pos(mount_char, "Chest", Vector3(0.0, 1.05, 0.15))
			focus_w = head_p.lerp(chest_p, 0.22) + off
		elif fmode == "torso":
			var chest_p: Vector3 = _bone_world_pos(mount_char, "Chest", Vector3(0.0, 1.05, 0.15))
			var pelvis_p: Vector3 = _bone_world_pos(mount_char, "Pelvis", Vector3(0.0, 1.00, -0.25))
			focus_w = chest_p.lerp(pelvis_p, 0.45) + off
		elif fmode == "pelvis":
			var pelvis_p: Vector3 = _bone_world_pos(mount_char, "Pelvis", Vector3(0.0, 1.00, -0.20))
			var chest_p: Vector3 = _bone_world_pos(mount_char, "Chest", Vector3(0.0, 1.05, 0.15))
			focus_w = pelvis_p.lerp(chest_p, 0.25) + off

		_frame_mount_macro(ctx, mount_char, focus_w, float(sp["dist"]), float(sp["pitch"]), String(sp["preset"]))
		panels.append(await _capture_vp(vp, 12 if bool(sp.get("rider", false)) else 7))

	var out_path: String = abs_out_dir.path_join("v2_12panel_macro_proof.png")
	_save_contact_sheet(panels, 4, 3, out_path)
	print("[render_v2_macro] Saved %s" % out_path)
	if not brain_dir.is_empty():
		var bpath: String = brain_dir.path_join("v2_12panel_macro_proof.png")
		_save_contact_sheet(panels, 4, 3, bpath)
		print("[render_v2_macro] Saved %s" % bpath)
	vp.queue_free()


func _make_clothed_rider_profile(wdb: Node, height_m: float = 1.63) -> PrincessProfile:
	var prof: PrincessProfile = PrincessProfile.new()
	prof.height_meters = height_m
	if wdb != null and wdb.has_method("get_garments_by_slot"):
		var inners: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.INNER_TOP)
		if not inners.is_empty():
			prof.set_equipped_item("INNER_TOP", (inners[0] as GarmentData).id)
		var mids: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.MID_TOP)
		if not mids.is_empty():
			prof.set_equipped_item("MID_TOP", (mids[0] as GarmentData).id)
		var outers: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.OUTER_COAT)
		if not outers.is_empty():
			prof.set_equipped_item("OUTER_COAT", (outers[0] as GarmentData).id)
		var bottoms: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.BOTTOM)
		if not bottoms.is_empty():
			var pick_b: StringName = (bottoms[0] as GarmentData).id
			var best_rank: int = -1
			for gv: Variant in bottoms:
				var gd: GarmentData = gv as GarmentData
				if gd == null:
					continue
				var bid: String = String(gd.id).to_lower()
				if bid.contains("ballgown") or bid.contains("gown") or bid.contains("train"):
					continue
				var rank: int = 1
				if bid.contains("skort"):
					rank = 5
				elif bid.contains("breeches") or bid.contains("riding"):
					rank = 4
				elif bid.contains("shorts"):
					rank = 3
				elif bid.contains("pleated"):
					rank = 2
				if rank > best_rank:
					best_rank = rank
					pick_b = gd.id
			prof.set_equipped_item("BOTTOM", pick_b)
		var shoes: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.SHOES)
		if not shoes.is_empty():
			prof.set_equipped_item("SHOES", (shoes[0] as GarmentData).id)
	return prof


func _render_v5_10mount_macro_proof(abs_out_dir: String, brain_dir: String) -> void:
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	if wdb == null or not wdb.has_method("get_mount"):
		printerr("[render_v5_macro] WardrobeDB missing get_mount")
		return
	var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	if packed == null:
		printerr("[render_v5_macro] Missing %s" % MOUNT_CHAR_SCENE_PATH)
		return

	var cell_sz: int = 600
	var ctx: Dictionary = _create_stage_vp(cell_sz, cell_sz, "royal_rose_garden")
	var vp: SubViewport = ctx["vp"] as SubViewport
	var anchor: Node3D = ctx["anchor"] as Node3D
	var mount_char: Node3D = packed.instantiate() as Node3D
	anchor.add_child(mount_char)
	var clothed_prof: PrincessProfile = _make_clothed_rider_profile(wdb, 1.63)

	var specs: Array[Dictionary] = [
		# Row 1: V5 Modular Lion + Clothed Rider + Reins, Bay Courser, White Unicorn, Celestial Pegasus
		{"id": &"mount_lion", "gait": 0, "rider": true, "yaw": 146.0, "pitch": 8.0, "dist": 4.55, "mode": "torso", "offset": Vector3(0.0, 0.24, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_horse", "gait": 0, "rider": true, "yaw": 144.0, "pitch": 8.0, "dist": 4.95, "mode": "torso", "offset": Vector3(0.0, 0.24, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_unicorn", "gait": 0, "rider": false, "yaw": 146.0, "pitch": 7.0, "dist": 4.55, "mode": "torso", "offset": Vector3(0.0, 0.14, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_pegasus", "gait": 0, "rider": false, "yaw": 142.0, "pitch": 8.0, "dist": 4.85, "mode": "torso", "offset": Vector3(0.0, 0.14, 0.0), "preset": "royal_rose_garden"},
		# Row 2: Astral Alicorn, Spiky-Cape Griffin, Kirin, Pony
		{"id": &"mount_alicorn", "gait": 0, "rider": true, "yaw": 142.0, "pitch": 9.0, "dist": 5.10, "mode": "torso", "offset": Vector3(0.0, 0.24, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_griffin", "gait": 0, "rider": false, "yaw": 140.0, "pitch": 8.0, "dist": 4.75, "mode": "torso", "offset": Vector3(0.0, 0.12, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_kirin", "gait": 0, "rider": false, "yaw": 146.0, "pitch": 7.0, "dist": 4.65, "mode": "torso", "offset": Vector3(0.0, 0.18, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_pony", "gait": 0, "rider": false, "yaw": 144.0, "pitch": 8.0, "dist": 3.85, "mode": "torso", "offset": Vector3(0.0, 0.10, 0.0), "preset": "royal_rose_garden"},
		# Row 3: Wyvern, Dragon, Lion Head+Mane Close-Up, Lion Rear Tail+Saddle Close-Up
		{"id": &"mount_wyvern", "gait": 0, "rider": false, "yaw": 226.0, "pitch": 9.0, "dist": 7.10, "mode": "torso", "offset": Vector3(0.0, 0.08, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_dragon", "gait": 0, "rider": true, "yaw": 138.0, "pitch": 10.0, "dist": 9.60, "mode": "head", "offset": Vector3(0.45, -0.10, 0.0), "preset": "sunset_terrace"},
		{"id": &"mount_lion", "gait": 0, "rider": false, "yaw": 152.0, "pitch": 6.0, "dist": 2.45, "mode": "head", "offset": Vector3(0.0, -0.06, 0.0), "preset": "royal_rose_garden"},
		{"id": &"mount_lion", "gait": 0, "rider": false, "yaw": 22.0, "pitch": 11.0, "dist": 4.10, "mode": "pelvis", "offset": Vector3(0.0, 0.06, 0.0), "preset": "royal_rose_garden"},
	]

	var panels: Array[Image] = []
	for sp: Dictionary in specs:
		var sid: StringName = sp["id"] as StringName
		var md: Resource = wdb.call("get_mount", sid) as Resource
		if md == null:
			continue
		var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
		cfg["show_tack"] = true
		mount_char.call("load_mount", md, cfg)
		if mount_char.has_method("set_rider_visible"):
			if bool(sp["rider"]):
				mount_char.call("set_rider_visible", true, clothed_prof)
			else:
				mount_char.call("set_rider_visible", false, null)
		_snap_mount_gait_immediate(mount_char, int(sp["gait"]))
		anchor.rotation_degrees = Vector3(0.0, float(sp["yaw"]), 0.0)
		await process_frame
		await process_frame
		await process_frame

		var fmode: String = String(sp["mode"])
		var off: Vector3 = sp["offset"] as Vector3
		var focus_w: Vector3 = Vector3(0.0, 0.95, 0.0)
		if fmode == "head":
			var head_p: Vector3 = _bone_world_pos(mount_char, "Head", Vector3(0.0, 1.25, 0.65))
			var chest_p: Vector3 = _bone_world_pos(mount_char, "Chest", Vector3(0.0, 1.00, 0.15))
			focus_w = head_p.lerp(chest_p, 0.25) + off
		elif fmode == "torso":
			var chest_p: Vector3 = _bone_world_pos(mount_char, "Chest", Vector3(0.0, 1.00, 0.15))
			var pelvis_p: Vector3 = _bone_world_pos(mount_char, "Pelvis", Vector3(0.0, 0.95, -0.25))
			focus_w = chest_p.lerp(pelvis_p, 0.45) + off
		elif fmode == "pelvis":
			var pelvis_p: Vector3 = _bone_world_pos(mount_char, "Pelvis", Vector3(0.0, 0.95, -0.20))
			var chest_p: Vector3 = _bone_world_pos(mount_char, "Chest", Vector3(0.0, 1.00, 0.15))
			focus_w = pelvis_p.lerp(chest_p, 0.25) + off

		_frame_mount_macro(ctx, mount_char, focus_w, float(sp["dist"]), float(sp["pitch"]), String(sp["preset"]))
		panels.append(await _capture_vp(vp, 12 if bool(sp.get("rider", false)) else 7))

	var out_path: String = abs_out_dir.path_join("v5_production_10mount_macro_proof.png")
	_save_contact_sheet(panels, 4, 3, out_path)
	print("[render_v5_macro] Saved %s" % out_path)
	if not brain_dir.is_empty():
		var bpath: String = brain_dir.path_join("v5_production_10mount_macro_proof.png")
		_save_contact_sheet(panels, 4, 3, bpath)
		print("[render_v5_macro] Saved %s" % bpath)
	vp.queue_free()


func _run_vulkan_8racer_benchmark() -> void:
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	if wdb == null or packed == null:
		printerr("[bench8] Missing WardrobeDB or mount_character.tscn")
		return

	var win: Window = get_root()
	var vp: SubViewport = SubViewport.new()
	vp.own_world_3d = true
	vp.world_3d = World3D.new()
	vp.size = Vector2i(1920, 1080)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	win.add_child(vp)
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = _create_studio_env()
	stage.add_child(world_env)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.light_energy = 1.05
	key_light.shadow_enabled = true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 18.0
	key_light.rotation_degrees = Vector3(-34.0, 44.0, 0.0)
	stage.add_child(key_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 38.0
	cam.current = true
	stage.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 4.6, 13.5), Vector3(0.0, 1.2, 0.0), Vector3.UP)

	var backdrop: RoyalStageBackdrop = RoyalStageBackdrop.new()
	stage.add_child(backdrop)
	backdrop.configure_stage(-0.02, Vector2.ZERO, Vector3(0.0, 0.0, 1.92))
	backdrop.attach_screen_crease_pass(cam)
	backdrop.apply_world("meadowbrook_pavilion", world_env, key_light, null, null)
	backdrop.update_camera_framing(cam, 14.0, 1.2, 180.0)

	var bench_ids: Array[StringName] = [
		&"mount_lion", &"mount_horse", &"mount_unicorn", &"mount_kirin",
		&"mount_pegasus", &"mount_griffin", &"mount_alicorn", &"mount_dragon",
	]
	var clothed_prof: PrincessProfile = _make_clothed_rider_profile(wdb, 1.63)
	for i: int in range(bench_ids.size()):
		var md: Resource = wdb.call("get_mount", bench_ids[i]) as Resource
		if md == null:
			continue
		var mc: Node3D = packed.instantiate() as Node3D
		var col: int = i % 4
		var row: int = i / 4
		mc.position = Vector3((float(col) - 1.5) * 3.1, 0.0, (float(row) - 0.5) * 3.8)
		mc.rotation_degrees = Vector3(0.0, 160.0, 0.0)
		stage.add_child(mc)
		var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
		cfg["show_tack"] = true
		mc.call("load_mount", md, cfg)
		mc.call("set_rider_visible", true, clothed_prof)
		mc.call("set_gait_mode", 2)

	# Warmup 20 frames
	for _w: int in range(20):
		await process_frame

	# Measure 60 frames
	var times_ms: Array[float] = []
	var vp_rid: RID = vp.get_viewport_rid()
	for _f: int in range(60):
		await process_frame
		var cpu_ms: float = RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.get_frame_setup_time_cpu()
		var gpu_ms: float = RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		times_ms.append(maxf(cpu_ms, gpu_ms))

	times_ms.sort()
	var sum_ms: float = 0.0
	for t: float in times_ms:
		sum_ms += t
	var avg_ms: float = sum_ms / float(times_ms.size())
	var p95_ms: float = times_ms[int(float(times_ms.size() - 1) * 0.95)]
	var max_ms: float = times_ms[times_ms.size() - 1]
	print("[bench8] 8 V6 Mounts + 8 Clothed Riders (1920x1080 MSAA 4x Forward+ GPU/CPU): avg=%.2f ms, p95=%.2f ms, max=%.2f ms (budget < 16.60 ms)" % [avg_ms, p95_ms, max_ms])
	vp.queue_free()


func _collect_video_mounts(wdb: Node, mount_filter: String) -> Array[Resource]:
	var out: Array[Resource] = []
	var filter_set: Dictionary = {}
	if not mount_filter.is_empty():
		for tok: String in mount_filter.split(",", false):
			filter_set[tok.strip_edges()] = true
	for dom: int in [0, 1]:
		var arr: Variant = wdb.call("get_mounts_by_domain", dom)
		if arr is Array:
			for m: Variant in arr as Array:
				if m is Resource:
					var md: Resource = m as Resource
					var mid: String = String(md.get("id"))
					if filter_set.is_empty() or filter_set.has(mid):
						out.append(md)
	return out


func _set_mount_modular_parts_visible(node: Node, vis: bool) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var nl: String = mi.name.to_lower()
		if nl.contains("mount_mane") or nl.contains("furcollar") or nl.contains("collar") or nl.contains("mount_tack") or nl == "tack" or nl == "mountcatenaryreins":
			mi.visible = vis
	for ch: Node in node.get_children():
		_set_mount_modular_parts_visible(ch, vis)


func _cleanup_frame_dir(frames_dir: String) -> void:
	var dir: DirAccess = DirAccess.open(frames_dir)
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir() and fname.ends_with(".png"):
				dir.remove(fname)
			fname = dir.get_next()
		dir.list_dir_end()
	DirAccess.remove_absolute(frames_dir)


func _encode_video_ffmpeg(frames_dir: String, out_mp4: String) -> bool:
	var pattern: String = frames_dir.path_join("frame_%04d.png")
	var ff_args: PackedStringArray = PackedStringArray([
		"-y", "-framerate", "60", "-i", pattern,
		"-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "17", out_mp4
	])
	var output: Array = []
	var code: int = OS.execute("ffmpeg", ff_args, output, true)
	if code == 0:
		_cleanup_frame_dir(frames_dir)
		print("[video] Encoded %s (EXIT 0)" % out_mp4)
		return true
	printerr("[video] ffmpeg failed (code=%d) for %s: %s" % [code, out_mp4, str(output)])
	return false


func _blit_quad_cell(dst: Image, src: Image, col: int, row: int) -> void:
	var s_img: Image = src
	if s_img.get_format() != Image.FORMAT_RGBA8:
		s_img = src.duplicate() as Image
		s_img.convert(Image.FORMAT_RGBA8)
	dst.blit_rect(s_img, Rect2i(0, 0, s_img.get_width(), s_img.get_height()), Vector2i(col * 960, row * 540))


func _draw_quad_dividers(dst: Image) -> void:
	var grid_col: Color = Color(0.11, 0.06, 0.13, 1.0)
	var w: int = dst.get_width()
	var h: int = dst.get_height()
	dst.fill_rect(Rect2i(w / 2 - 1, 0, 2, h), grid_col)
	dst.fill_rect(Rect2i(0, h / 2 - 1, w, 2), grid_col)


func _set_procedural_modifiers_active(node: Node, is_active: bool, freeze_springs: bool) -> void:
	if node is SpringBoneSimulator3D:
		if freeze_springs:
			(node as SpringBoneSimulator3D).active = is_active
	elif node is SkeletonModifier3D:
		var sm: SkeletonModifier3D = node as SkeletonModifier3D
		sm.active = is_active
		if "frozen_for_turntable" in sm:
			sm.set("frozen_for_turntable", not is_active)
	for ch: Node in node.get_children():
		_set_procedural_modifiers_active(ch, is_active, freeze_springs)


func _freeze_mount_for_turntable(mount_char: Node3D) -> void:
	if mount_char == null:
		return
	var ap: AnimationPlayer = _find_anim_player(mount_char)
	if ap != null:
		if ap.has_animation("anim_idle"):
			ap.play("anim_idle", 0.0)
			ap.seek(0.0, true)
		ap.pause()
		ap.speed_scale = 0.0
	_set_procedural_modifiers_active(mount_char, false, true)
	var skel: Skeleton3D = _find_skeleton(mount_char)
	if skel != null:
		skel.force_update_all_bone_transforms()


func _compute_union_aabb_turntable(anchor: Node3D, mount_char: Node3D) -> AABB:
	var union_box: AABB = AABB()
	var has_box: bool = false
	var saved_rot: Vector3 = anchor.rotation_degrees
	for k: int in range(8):
		anchor.rotation_degrees = Vector3(0.0, float(k) * 45.0, 0.0)
		var b: AABB = mount_char.call("get_visual_aabb") as AABB if mount_char.has_method("get_visual_aabb") else AABB(Vector3(-0.9, 0.0, -1.2), Vector3(1.8, 1.9, 2.4))
		if b.size.length() > 0.1:
			union_box = union_box.merge(b) if has_box else b
			has_box = true
	anchor.rotation_degrees = saved_rot
	if not has_box:
		union_box = AABB(Vector3(-0.9, 0.0, -1.2), Vector3(1.8, 1.9, 2.4))
	return union_box


func _compute_union_aabb_clip(mount_char: Node3D, ap: AnimationPlayer, skel: Skeleton3D, cname: String, anim_len: float) -> AABB:
	var union_box: AABB = AABB()
	var has_box: bool = false
	for k: int in range(16):
		var st: float = (float(k) / 16.0) * anim_len
		if ap != null and ap.has_animation(cname):
			ap.play(cname, 0.0)
			ap.seek(st, true)
			ap.pause()
		if skel != null:
			skel.force_update_all_bone_transforms()
		var b: AABB = mount_char.call("get_visual_aabb") as AABB if mount_char.has_method("get_visual_aabb") else AABB(Vector3(-0.9, 0.0, -1.2), Vector3(1.8, 1.9, 2.4))
		if b.size.length() > 0.1:
			union_box = union_box.merge(b) if has_box else b
			has_box = true
	if not has_box:
		union_box = AABB(Vector3(-0.9, 0.0, -1.2), Vector3(1.8, 1.9, 2.4))
	return union_box


func _lock_camera_from_aabb(
	ctx: Dictionary,
	mount_char: Node3D,
	aabb_in: AABB,
	pitch_deg: float,
	fill_factor: float,
	aspect: float,
	max_dist: float = 15.5,
	lock_pivot_xz: bool = true,
	fov_override: float = -1.0
) -> Dictionary:
	var cam: Camera3D = ctx["cam"] as Camera3D
	var backdrop: RoyalStageBackdrop = ctx.get("backdrop", null) as RoyalStageBackdrop
	var world_env: WorldEnvironment = ctx.get("world_env", null) as WorldEnvironment
	var key_light: DirectionalLight3D = ctx.get("key_light", null) as DirectionalLight3D
	var preset_id: String = String(ctx.get("preset_id", "royal_rose_garden"))
	if backdrop != null and world_env != null and key_light != null:
		backdrop.apply_world(preset_id, world_env, key_light, null, mount_char)

	var aabb: AABB = aabb_in
	if max_dist <= 8.0 and aabb.size.z > 3.8:
		var excess_z: float = aabb.size.z - 3.6
		aabb.position.z += excess_z * 0.5
		aabb.size.z = 3.6
	var center: Vector3 = aabb.position + aabb.size * 0.5
	if lock_pivot_xz:
		center.x = 0.0
		center.z = 0.0
	cam.fov = fov_override if fov_override > 1.0 else clampf(28.0 + maxf(0.0, aabb.size.length() - 4.0) * 3.5, 28.0, 38.0)
	var fov_rad: float = deg_to_rad(cam.fov)
	var half_fov_v: float = fov_rad * 0.5
	var tan_half_v: float = tan(half_fov_v)
	var tan_half_h: float = tan_half_v * maxf(aspect, 0.5)
	var half_fov_h: float = atan(tan_half_h)
	var min_half_fov: float = minf(half_fov_v, half_fov_h)
	var sphere_dist: float = (aabb.size.length() * 0.50 * (fill_factor / 1.15)) / maxf(sin(min_half_fov), 0.05)
	var span_v: float = aabb.size.y * fill_factor
	var span_h: float = maxf(aabb.size.x * 0.88, aabb.size.z * 0.78) * fill_factor * 0.92
	var dist_v: float = span_v / (2.0 * tan_half_v)
	var dist_h: float = span_h / (2.0 * tan_half_h)
	var dist: float = clampf(maxf(sphere_dist, maxf(dist_v, dist_h)), 2.4, max_dist)
	var pitch_rad: float = deg_to_rad(pitch_deg)
	var pos: Vector3 = Vector3(center.x, center.y + dist * sin(pitch_rad), center.z + dist * cos(pitch_rad))
	cam.look_at_from_position(pos, center, Vector3.UP)
	if backdrop != null:
		backdrop.update_camera_framing(cam, dist, center.y, 145.0, Vector4(0.0, -99.0, 0.0, 0.0))
	return {
		"transform": cam.global_transform,
		"fov": cam.fov,
		"dist": dist,
		"center_y": center.y,
		"ground_y_frac": _project_y_frac(cam, Vector3(0.0, aabb.position.y, 0.0)),
		"crown_y_frac": _project_y_frac(cam, Vector3(0.0, aabb.position.y + aabb.size.y, 0.0)),
	}


func _project_y_frac(cam: Camera3D, world_pt: Vector3) -> float:
	var local_pt: Vector3 = cam.global_transform.affine_inverse() * world_pt
	if local_pt.z >= -0.05:
		return 0.5
	var tan_half_v: float = tan(deg_to_rad(cam.fov) * 0.5)
	var ndc_y: float = local_pt.y / (-local_pt.z * tan_half_v)
	return clampf(0.5 - ndc_y * 0.5, 0.04, 0.96)


func _draw_tiny_glyph(img: Image, ch: String, ox: int, oy: int, scale: int, col: Color) -> void:
	const GLYPHS: Dictionary = {
		"0": ["111", "101", "101", "101", "111"],
		"1": ["010", "110", "010", "010", "111"],
		"2": ["111", "001", "111", "100", "111"],
		"3": ["111", "001", "111", "001", "111"],
		"4": ["101", "101", "111", "001", "001"],
		"5": ["111", "100", "111", "001", "111"],
		"6": ["111", "100", "111", "101", "111"],
		"7": ["111", "001", "001", "010", "010"],
		"8": ["111", "101", "111", "101", "111"],
		"9": ["111", "101", "111", "001", "111"],
		"F": ["111", "100", "110", "100", "100"],
	}
	if not GLYPHS.has(ch):
		return
	var rows: Array = GLYPHS[ch] as Array
	for r: int in range(rows.size()):
		var line: String = String(rows[r])
		for c: int in range(line.length()):
			if line.substr(c, 1) == "1":
				img.fill_rect(Rect2i(ox + c * scale, oy + r * scale, scale, scale), col)


func _stamp_frame_label(img: Image, text: String, x0: int, y0: int) -> void:
	var pad: int = 6
	var scale: int = 4
	var box_w: int = text.length() * (4 * scale) + pad * 2
	var box_h: int = 5 * scale + pad * 2
	img.fill_rect(Rect2i(x0, y0, box_w, box_h), Color(0.08, 0.04, 0.10, 0.88))
	var cx: int = x0 + pad
	for i: int in range(text.length()):
		_draw_tiny_glyph(img, text.substr(i, 1), cx, y0 + pad, scale, Color(1.0, 0.92, 0.62, 1.0))
		cx += 4 * scale


func _save_filmstrip_16f(frames_dir: String, total_frames: int, out_png: String, ground_y_frac: float, crown_y_frac: float) -> void:
	if total_frames <= 0:
		return
	const CELL_W: int = 960
	const CELL_H: int = 540
	var strip: Image = Image.create(CELL_W * 4, CELL_H * 4, false, Image.FORMAT_RGBA8)
	strip.fill(Color(0.08, 0.04, 0.10, 1.0))
	var ground_col: Color = Color(0.05, 0.92, 0.95, 0.85)
	var crown_col: Color = Color(1.0, 0.84, 0.18, 0.85)
	var border_col: Color = Color(0.14, 0.07, 0.18, 1.0)
	var gy_px: int = clampi(int(round(ground_y_frac * float(CELL_H))), 4, CELL_H - 4)
	var cy_px: int = clampi(int(round(crown_y_frac * float(CELL_H))), 4, CELL_H - 4)
	for k: int in range(16):
		var fi: int = int(round((float(k) * float(maxi(0, total_frames - 1))) / 15.0))
		var fpath: String = frames_dir.path_join("frame_%04d.png" % fi)
		var src: Image = Image.load_from_file(fpath)
		if src == null:
			continue
		if src.get_format() != Image.FORMAT_RGBA8:
			src.convert(Image.FORMAT_RGBA8)
		src.resize(CELL_W, CELL_H, Image.INTERPOLATE_LANCZOS)
		var col: int = k % 4
		var row: int = k / 4
		var dx: int = col * CELL_W
		var dy: int = row * CELL_H
		strip.blit_rect(src, Rect2i(0, 0, CELL_W, CELL_H), Vector2i(dx, dy))
		strip.fill_rect(Rect2i(dx, dy + gy_px, CELL_W, 2), ground_col)
		strip.fill_rect(Rect2i(dx, dy + cy_px, CELL_W, 2), crown_col)
		_stamp_frame_label(strip, "F%03d" % fi, dx + 10, dy + 10)
	for c: int in range(1, 4):
		strip.fill_rect(Rect2i(c * CELL_W - 1, 0, 2, CELL_H * 4), border_col)
	for r: int in range(1, 4):
		strip.fill_rect(Rect2i(0, r * CELL_H - 1, CELL_W * 4, 2), border_col)
	strip.save_png(out_png)
	print("[video] Saved 16-frame filmstrip %s" % out_png)


func _find_peak_foreleg_fold_time(mount_char: Node3D, ap: AnimationPlayer, skel: Skeleton3D) -> float:
	if ap == null or skel == null or not ap.has_animation("anim_move_fast"):
		return 0.25
	var anim_res: Animation = ap.get_animation("anim_move_fast")
	var anim_len: float = anim_res.length if anim_res != null and anim_res.length > 0.01 else 1.0
	var pelv_i: int = skel.find_bone("Pelvis")
	var chest_i: int = skel.find_bone("Chest")
	var shin_i: int = skel.find_bone("FrontShin_L")
	if shin_i < 0:
		shin_i = skel.find_bone("FrontFoot_L")
	if shin_i < 0:
		shin_i = skel.find_bone("RearShin_L")
	if pelv_i < 0 or chest_i < 0 or shin_i < 0:
		return anim_len * 0.25
	var best_t: float = anim_len * 0.25
	var best_dist: float = 999.0
	for k: int in range(24):
		var st: float = (float(k) / 24.0) * anim_len
		ap.play("anim_move_fast", 0.0)
		ap.seek(st, true)
		ap.pause()
		skel.force_update_all_bone_transforms()
		var p_mid: Vector3 = skel.get_bone_global_pose(pelv_i).origin.lerp(skel.get_bone_global_pose(chest_i).origin, 0.55)
		var p_sh: Vector3 = skel.get_bone_global_pose(shin_i).origin
		var d: float = p_sh.distance_to(p_mid)
		if d < best_dist:
			best_dist = d
			best_t = st
	return best_t


func _set_wings_visible_for_macro(node: Node, vis: bool, saved_overrides: Array[Dictionary]) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var nl: String = mi.name.to_lower()
		if nl.contains("wing"):
			mi.visible = vis
		elif mi.mesh != null:
			if not vis:
				var hide_mat: StandardMaterial3D = StandardMaterial3D.new()
				hide_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				hide_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
				hide_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				hide_mat.no_depth_test = false
				hide_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
				for s: int in range(mi.mesh.get_surface_count()):
					var mat: Material = mi.mesh.surface_get_material(s)
					var mname: String = mat.resource_name.to_lower() if mat != null else ""
					if mname.contains("wing"):
						saved_overrides.append({"mi": mi, "s": s, "mat": mi.get_surface_override_material(s)})
						mi.set_surface_override_material(s, hide_mat)
	for ch: Node in node.get_children():
		_set_wings_visible_for_macro(ch, vis, saved_overrides)


func _restore_wings_visible_for_macro(node: Node, saved_overrides: Array[Dictionary]) -> void:
	for entry: Dictionary in saved_overrides:
		var mi: MeshInstance3D = entry["mi"] as MeshInstance3D
		if is_instance_valid(mi):
			mi.set_surface_override_material(int(entry["s"]), entry["mat"] as Material)
	saved_overrides.clear()
	_set_wings_visible_for_macro(node, true, saved_overrides)


func _compute_world_visual_aabb(mount_char: Node3D) -> AABB:
	var local_b: AABB = mount_char.call("get_visual_aabb") as AABB if mount_char.has_method("get_visual_aabb") else AABB(Vector3(-0.9, 0.0, -1.2), Vector3(1.8, 1.9, 2.4))
	var xf: Transform3D = mount_char.global_transform
	var mn: Vector3 = Vector3(1e9, 1e9, 1e9)
	var mx: Vector3 = Vector3(-1e9, -1e9, -1e9)
	for ci: int in range(8):
		var p: Vector3 = xf * local_b.get_endpoint(ci)
		mn = mn.min(p)
		mx = mx.max(p)
	# Ensure ground plane (y=0) and seated rider crown (+0.26m above rider Head bone) are always inside the union AABB
	mn.y = minf(mn.y, 0.0)
	if mount_char.has_method("get_rider_character"):
		var r_char: Node = mount_char.call("get_rider_character") as Node
		if r_char != null and is_instance_valid(r_char):
			var r_skel: Skeleton3D = _find_skeleton(r_char)
			if r_skel != null and r_skel.is_inside_tree():
				var rh_i: int = r_skel.find_bone("Head")
				if rh_i >= 0:
					var crown_p: Vector3 = r_skel.global_transform * r_skel.get_bone_global_pose(rh_i).origin + Vector3(0.0, 0.26, 0.0)
					mn = mn.min(crown_p)
					mx = mx.max(crown_p)
	return AABB(mn, mx - mn)


func _render_min_clearance_macro(abs_out_dir: String, md: Resource, wdb: Node, packed: PackedScene) -> void:
	var mid: String = String(md.get("id"))
	var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
	cfg["show_tack"] = true
	var has_jaw_macro: bool = (mid == "mount_dragon" or mid == "mount_wyvern" or mid == "mount_griffin")
	var is_flyer: bool = bool(md.get("has_wings")) or int(md.get("domain")) == 1

	var ctx: Dictionary = _create_stage_vp(1280, 720, "royal_rose_garden")
	var vp: SubViewport = ctx["vp"] as SubViewport
	var anchor: Node3D = ctx["anchor"] as Node3D
	var cam: Camera3D = ctx["cam"] as Camera3D
	var mc: Node3D = packed.instantiate() as Node3D
	anchor.add_child(mc)
	mc.call("load_mount", md, cfg)
	if mc.has_method("set_rider_visible"):
		mc.call("set_rider_visible", false, null)
	await process_frame
	await process_frame
	_freeze_mount_for_turntable(mc)
	await process_frame

	var macro_img: Image = Image.create(2560, 1440, false, Image.FORMAT_RGBA8)
	var skel: Skeleton3D = _find_skeleton(mc)
	var ap: AnimationPlayer = _find_anim_player(mc)

	# TL (0,0): True Profile / 3/4 Head Macro (Closed Mouth — includes full horn/antler top on Unicorn/Alicorn/Kirin)
	var has_tall_horn: bool = (mid == "mount_unicorn" or mid == "mount_alicorn" or mid == "mount_kirin")
	var mc_aabb_h: AABB = _compute_world_visual_aabb(mc)
	var horn_top_y: float = mc_aabb_h.position.y + mc_aabb_h.size.y
	anchor.rotation_degrees = Vector3(0.0, 248.0, 0.0)
	await process_frame
	var head_p: Vector3 = _bone_world_pos(mc, "Head", Vector3(0.0, 1.35, 0.55))
	var neck_p: Vector3 = _bone_world_pos(mc, "Neck_02", head_p - Vector3(0.0, 0.14, 0.0))
	var tl_focus: Vector3 = head_p.lerp(neck_p, 0.15)
	if has_tall_horn:
		tl_focus.y = lerpf(head_p.y, horn_top_y, 0.42)
		cam.fov = 26.0
		_frame_mount_macro(ctx, mc, tl_focus, 2.35, 4.0)
	else:
		cam.fov = 24.0
		_frame_mount_macro(ctx, mc, tl_focus, 1.85, 4.0)
	var tl_img: Image = await _capture_vp(vp, 4)
	if tl_img.get_format() != Image.FORMAT_RGBA8:
		tl_img.convert(Image.FORMAT_RGBA8)
	macro_img.blit_rect(tl_img, Rect2i(0, 0, 1280, 720), Vector2i(0, 0))

	# TR (1,0): +20 deg Open-Jaw Articulation (Dragon/Wyvern/Griffin) or Front X=0 Symmetry (other 7)
	var saved_jaw_rot: Quaternion = Quaternion.IDENTITY
	var jaw_i: int = skel.find_bone("Jaw") if skel != null else -1
	if has_jaw_macro and skel != null and jaw_i >= 0:
		saved_jaw_rot = skel.get_bone_pose_rotation(jaw_i)
		skel.set_bone_pose_rotation(jaw_i, saved_jaw_rot * Quaternion(Vector3.RIGHT, deg_to_rad(20.0)))
		skel.force_update_all_bone_transforms()
		var tip_pos_y: float = (skel.global_transform * (skel.get_bone_global_pose(jaw_i) * Vector3(0.0, 0.22, 0.0))).y
		skel.set_bone_pose_rotation(jaw_i, saved_jaw_rot * Quaternion(Vector3.RIGHT, deg_to_rad(-20.0)))
		skel.force_update_all_bone_transforms()
		var tip_neg_y: float = (skel.global_transform * (skel.get_bone_global_pose(jaw_i) * Vector3(0.0, 0.22, 0.0))).y
		var open_deg: float = -20.0 if tip_neg_y <= tip_pos_y else 20.0
		skel.set_bone_pose_rotation(jaw_i, saved_jaw_rot * Quaternion(Vector3.RIGHT, deg_to_rad(open_deg)))
		skel.force_update_all_bone_transforms()
		anchor.rotation_degrees = Vector3(0.0, 236.0, 0.0)
		await process_frame
		var head_jaw_p: Vector3 = _bone_world_pos(mc, "Head", Vector3(0.0, 1.35, 0.55))
		cam.fov = 24.0
		_frame_mount_macro(ctx, mc, head_jaw_p - Vector3(0.0, 0.04, 0.0), 1.75, 2.0)
	else:
		anchor.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		await process_frame
		var head_f: Vector3 = _bone_world_pos(mc, "Head", Vector3(0.0, 1.35, 0.55))
		if has_tall_horn:
			head_f.y = lerpf(head_f.y, horn_top_y, 0.42)
			cam.fov = 25.0
			_frame_mount_macro(ctx, mc, head_f, 2.40, 2.0)
		else:
			cam.fov = 22.0
			_frame_mount_macro(ctx, mc, head_f, 1.95, 2.0)
	var tr_img: Image = await _capture_vp(vp, 4)
	if tr_img.get_format() != Image.FORMAT_RGBA8:
		tr_img.convert(Image.FORMAT_RGBA8)
	macro_img.blit_rect(tr_img, Rect2i(0, 0, 1280, 720), Vector2i(1280, 0))
	if has_jaw_macro and skel != null and jaw_i >= 0:
		skel.set_bone_pose_rotation(jaw_i, saved_jaw_rot)
		skel.force_update_all_bone_transforms()

	# BL (0,1): Underbelly Aft Heart-Girth & Full 3D Dorsal Saddle vs Peak Folded Foreleg Macro (anim_move_fast)
	var is_draconic_flyer: bool = (mid == "mount_dragon" or mid == "mount_wyvern")
	var hide_flyer_wings: bool = is_flyer and not is_draconic_flyer
	var saved_wing_ov: Array[Dictionary] = []
	if hide_flyer_wings:
		_set_wings_visible_for_macro(mc, false, saved_wing_ov)
	var peak_t: float = _find_peak_foreleg_fold_time(mc, ap, skel)
	if ap != null and ap.has_animation("anim_move_fast"):
		ap.play("anim_move_fast", 0.0)
		ap.seek(peak_t, true)
		ap.pause()
	if skel != null:
		skel.force_update_all_bone_transforms()
	anchor.rotation_degrees = Vector3(0.0, 252.0 if is_draconic_flyer else 256.0, 0.0)
	await process_frame
	var chest_bl: Vector3 = _bone_world_pos(mc, "Chest", Vector3(0.0, 0.95, 0.15))
	var pelv_bl: Vector3 = _bone_world_pos(mc, "Pelvis", Vector3(0.0, 0.92, -0.25))
	cam.fov = 26.0
	_frame_mount_macro(ctx, mc, chest_bl.lerp(pelv_bl, 0.45) - Vector3(0.0, 0.06, 0.0), 2.55 if is_draconic_flyer else 2.42, 5.0)
	var bl_img: Image = await _capture_vp(vp, 4)
	if bl_img.get_format() != Image.FORMAT_RGBA8:
		bl_img.convert(Image.FORMAT_RGBA8)
	macro_img.blit_rect(bl_img, Rect2i(0, 0, 1280, 720), Vector2i(0, 720))
	if hide_flyer_wings:
		_restore_wings_visible_for_macro(mc, saved_wing_ov)

	# BR (1,1): Mounted Clothed Rider + Live Reins + Wing/Saddle Clearance (ALL 10 MOUNTS)
	_freeze_mount_for_turntable(mc)
	if mc.has_method("set_frozen_for_turntable"):
		mc.call("set_frozen_for_turntable", true)
	mc.set_process(true)
	var clothed_prof: PrincessProfile = _make_clothed_rider_profile(wdb, 1.63)
	if mc.has_method("set_rider_visible"):
		mc.call("set_rider_visible", true, clothed_prof)
	if is_flyer:
		anchor.rotation_degrees = Vector3(0.0, 222.0, 0.0)
	else:
		anchor.rotation_degrees = Vector3(0.0, 236.0, 0.0)
	for _w: int in range(12):
		await process_frame
	if mc.has_method("refresh_mounted_rider_and_reins"):
		mc.call("refresh_mounted_rider_and_reins")
	var br_union: AABB = _compute_world_visual_aabb(mc)
	_lock_camera_from_aabb(ctx, mc, br_union, 8.0, 1.15, 16.0 / 9.0, 15.5, false, 26.0)
	var br_img: Image = await _capture_vp(vp, 2)
	if br_img.get_format() != Image.FORMAT_RGBA8:
		br_img.convert(Image.FORMAT_RGBA8)
	macro_img.blit_rect(br_img, Rect2i(0, 0, 1280, 720), Vector2i(1280, 720))

	_draw_quad_dividers(macro_img)
	var out_macro: String = abs_out_dir.path_join("%s_min_clearance_macro.png" % mid)
	macro_img.save_png(out_macro)
	print("[video] Saved min-clearance macro %s" % out_macro)
	vp.queue_free()
	await process_frame


func _render_macros_only(abs_out_dir: String, mount_filter: String) -> void:
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	if wdb == null or packed == null:
		printerr("[macros] Missing WardrobeDB or mount_character.tscn")
		return
	var mounts: Array[Resource] = _collect_video_mounts(wdb, mount_filter)
	for md: Resource in mounts:
		await _render_min_clearance_macro(abs_out_dir, md, wdb, packed)


func _render_video_models(abs_out_dir: String, mount_filter: String, custom_frames: int) -> void:
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	if wdb == null or packed == null:
		printerr("[video-models] Missing WardrobeDB or mount_character.tscn")
		return

	var mounts: Array[Resource] = _collect_video_mounts(wdb, mount_filter)
	var total_frames: int = custom_frames if custom_frames > 0 else 180

	for md: Resource in mounts:
		var mid: String = String(md.get("id"))
		var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
		cfg["show_tack"] = true

		# 1. Bare Body 360 Turntable (1920x1080 @ 60 FPS) — frozen t=0.0 pose & locked camera!
		var ctx_full: Dictionary = _create_stage_vp(1920, 1080, "royal_rose_garden")
		var vp_full: SubViewport = ctx_full["vp"] as SubViewport
		var anchor_full: Node3D = ctx_full["anchor"] as Node3D
		var cam_full: Camera3D = ctx_full["cam"] as Camera3D
		var mc_full: Node3D = packed.instantiate() as Node3D
		anchor_full.add_child(mc_full)

		var bare_dir: String = abs_out_dir.path_join("video_frames").path_join("%s_bare" % mid)
		DirAccess.make_dir_recursive_absolute(bare_dir)
		mc_full.call("load_mount", md, cfg)
		if mc_full.has_method("set_rider_visible"):
			mc_full.call("set_rider_visible", false, null)
		_set_mount_modular_parts_visible(mc_full, false)
		await process_frame
		await process_frame
		_freeze_mount_for_turntable(mc_full)
		await process_frame
		var bare_union: AABB = _compute_union_aabb_turntable(anchor_full, mc_full)
		var bare_lock: Dictionary = _lock_camera_from_aabb(ctx_full, mc_full, bare_union, 8.0, 0.96, 16.0 / 9.0, 7.8, true)
		var bare_xform: Transform3D = bare_lock["transform"] as Transform3D
		var bare_fov: float = float(bare_lock["fov"])
		for fi: int in range(total_frames):
			var yaw_deg: float = (360.0 * float(fi)) / float(maxi(1, total_frames))
			anchor_full.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
			cam_full.global_transform = bare_xform
			cam_full.fov = bare_fov
			await process_frame
			var img: Image = vp_full.get_texture().get_image()
			img.save_png(bare_dir.path_join("frame_%04d.png" % fi))
		vp_full.queue_free()
		await process_frame
		var bare_stem: String = abs_out_dir.path_join("%s_bare_body_turntable_1080p60" % mid)
		_save_filmstrip_16f(bare_dir, total_frames, bare_stem + "_filmstrip_16f.png", float(bare_lock["ground_y_frac"]), float(bare_lock["crown_y_frac"]))
		_encode_video_ffmpeg(bare_dir, bare_stem + ".mp4")

		# 2. Assembled 2x2 Synchronized Quad-View Turntable (1920x1080 @ 60 FPS) — frozen t=0.0 pose & 4 locked cameras!
		var ctx_quad: Dictionary = _create_stage_vp(960, 540, "royal_rose_garden")
		var vp_quad: SubViewport = ctx_quad["vp"] as SubViewport
		var anchor_quad: Node3D = ctx_quad["anchor"] as Node3D
		var cam_quad: Camera3D = ctx_quad["cam"] as Camera3D
		var mc_quad: Node3D = packed.instantiate() as Node3D
		anchor_quad.add_child(mc_quad)

		var quad_dir: String = abs_out_dir.path_join("video_frames").path_join("%s_quad" % mid)
		DirAccess.make_dir_recursive_absolute(quad_dir)
		mc_quad.call("load_mount", md, cfg)
		if mc_quad.has_method("set_rider_visible"):
			mc_quad.call("set_rider_visible", false, null)
		_set_mount_modular_parts_visible(mc_quad, true)
		await process_frame
		await process_frame
		_freeze_mount_for_turntable(mc_quad)
		await process_frame
		var quad_union: AABB = _compute_union_aabb_turntable(anchor_quad, mc_quad)
		var lock_tl: Dictionary = _lock_camera_from_aabb(ctx_quad, mc_quad, quad_union, 6.0, 1.04, 16.0 / 9.0, 15.5, true, 22.0)
		var lock_tr: Dictionary = _lock_camera_from_aabb(ctx_quad, mc_quad, quad_union, 8.0, 1.04, 16.0 / 9.0, 15.5, true, 22.0)
		var lock_bl: Dictionary = _lock_camera_from_aabb(ctx_quad, mc_quad, quad_union, 10.0, 1.04, 16.0 / 9.0, 15.5, true, 22.0)
		var head_0: Vector3 = _bone_world_pos(mc_quad, "Head", Vector3(0.0, 1.25, 0.55))
		var chest_0: Vector3 = _bone_world_pos(mc_quad, "Chest", Vector3(0.0, 1.00, 0.15))
		var macro_y: float = head_0.lerp(chest_0, 0.45).y
		var br_dist: float = maxf(3.20, quad_union.size.length() * 0.62)
		var backdrop_quad: RoyalStageBackdrop = ctx_quad.get("backdrop", null) as RoyalStageBackdrop
		cam_quad.fov = 28.0
		_frame_mount_macro(ctx_quad, mc_quad, Vector3(0.0, macro_y, 0.0), br_dist, 8.0)
		var lock_br_xform: Transform3D = cam_quad.global_transform
		var lock_br_fov: float = cam_quad.fov
		for fi: int in range(total_frames):
			var base_yaw: float = (360.0 * float(fi)) / float(maxi(1, total_frames))
			var quad_img: Image = Image.create(1920, 1080, false, Image.FORMAT_RGBA8)
			# TL: Side Profile + Turntable
			anchor_quad.rotation_degrees = Vector3(0.0, 270.0 + base_yaw, 0.0)
			cam_quad.global_transform = lock_tl["transform"] as Transform3D
			cam_quad.fov = float(lock_tl["fov"])
			if backdrop_quad != null:
				backdrop_quad.update_camera_framing(cam_quad, float(lock_tl["dist"]), float(lock_tl["center_y"]), 145.0)
			await process_frame
			_blit_quad_cell(quad_img, vp_quad.get_texture().get_image(), 0, 0)
			# TR: Front 3/4
			anchor_quad.rotation_degrees = Vector3(0.0, 145.0 + base_yaw, 0.0)
			cam_quad.global_transform = lock_tr["transform"] as Transform3D
			cam_quad.fov = float(lock_tr["fov"])
			if backdrop_quad != null:
				backdrop_quad.update_camera_framing(cam_quad, float(lock_tr["dist"]), float(lock_tr["center_y"]), 145.0)
			await process_frame
			_blit_quad_cell(quad_img, vp_quad.get_texture().get_image(), 1, 0)
			# BL: Rear 3/4
			anchor_quad.rotation_degrees = Vector3(0.0, 25.0 + base_yaw, 0.0)
			cam_quad.global_transform = lock_bl["transform"] as Transform3D
			cam_quad.fov = float(lock_bl["fov"])
			if backdrop_quad != null:
				backdrop_quad.update_camera_framing(cam_quad, float(lock_bl["dist"]), float(lock_bl["center_y"]), 145.0)
			await process_frame
			_blit_quad_cell(quad_img, vp_quad.get_texture().get_image(), 0, 1)
			# BR: Macro Head/Saddle/Wing-Root Close-Up
			anchor_quad.rotation_degrees = Vector3(0.0, 148.0 + base_yaw, 0.0)
			cam_quad.global_transform = lock_br_xform
			cam_quad.fov = lock_br_fov
			if backdrop_quad != null:
				backdrop_quad.update_camera_framing(cam_quad, br_dist, macro_y, 145.0)
			await process_frame
			_blit_quad_cell(quad_img, vp_quad.get_texture().get_image(), 1, 1)
			_draw_quad_dividers(quad_img)
			quad_img.save_png(quad_dir.path_join("frame_%04d.png" % fi))
		vp_quad.queue_free()
		await process_frame
		var quad_stem: String = abs_out_dir.path_join("%s_assembled_quad_1080p60" % mid)
		_save_filmstrip_16f(quad_dir, total_frames, quad_stem + "_filmstrip_16f.png", float(lock_tl["ground_y_frac"]) * 0.5, float(lock_tl["crown_y_frac"]) * 0.5)
		_encode_video_ffmpeg(quad_dir, quad_stem + ".mp4")

		# 3. Mandatory 2560x1440 2x2 Min-Clearance & Jaw Macro Diagnostic Sheet
		await _render_min_clearance_macro(abs_out_dir, md, wdb, packed)


func _render_video_anims(abs_out_dir: String, mount_filter: String, clip_filter: String, custom_frames: int, with_rider: bool) -> void:
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	if wdb == null or packed == null:
		printerr("[video-anims] Missing WardrobeDB or mount_character.tscn")
		return

	var mounts: Array[Resource] = _collect_video_mounts(wdb, mount_filter)
	var total_frames: int = custom_frames if custom_frames > 0 else 120
	var clothed_prof: PrincessProfile = _make_clothed_rider_profile(wdb, 1.63) if with_rider else null
	var clips: Array[Dictionary] = [
		{"name": "anim_idle", "gait": 0},
		{"name": "anim_move_slow", "gait": 1},
		{"name": "anim_move_fast", "gait": 2},
		{"name": "anim_signature", "gait": 3},
	]

	for md: Resource in mounts:
		var mid: String = String(md.get("id"))
		var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
		cfg["show_tack"] = true

		for cl: Dictionary in clips:
			var cname: String = String(cl["name"])
			if not clip_filter.is_empty() and cname != clip_filter:
				continue
			var gait_i: int = int(cl["gait"])

			# Pass A: Hero 1920x1080 Side-3/4 — fixed 60 Hz seek + locked camera!
			var ctx_full: Dictionary = _create_stage_vp(1920, 1080, "royal_rose_garden")
			var vp_full: SubViewport = ctx_full["vp"] as SubViewport
			var anchor_full: Node3D = ctx_full["anchor"] as Node3D
			var cam_full: Camera3D = ctx_full["cam"] as Camera3D
			var mc_full: Node3D = packed.instantiate() as Node3D
			anchor_full.add_child(mc_full)
			mc_full.call("load_mount", md, cfg)
			if mc_full.has_method("set_rider_visible"):
				mc_full.call("set_rider_visible", with_rider, clothed_prof)
			await process_frame
			await process_frame
			var ap_full: AnimationPlayer = _find_anim_player(mc_full)
			var sk_full: Skeleton3D = _find_skeleton(mc_full)
			mc_full.call("set_gait_mode", gait_i)
			_set_procedural_modifiers_active(mc_full, false, false)
			var anim_len: float = 1.0
			if ap_full != null and ap_full.has_animation(cname):
				var anim_res: Animation = ap_full.get_animation(cname)
				if anim_res != null and anim_res.length > 0.01:
					anim_len = anim_res.length
				ap_full.speed_scale = 0.0

			anchor_full.rotation_degrees = Vector3(0.0, 238.0, 0.0)
			var clip_union_full: AABB = _compute_union_aabb_clip(mc_full, ap_full, sk_full, cname, anim_len)
			var hero_lock: Dictionary = _lock_camera_from_aabb(ctx_full, mc_full, clip_union_full, 8.0, 1.18, 16.0 / 9.0, 15.5, false)
			var hero_xform: Transform3D = hero_lock["transform"] as Transform3D
			var hero_fov: float = float(hero_lock["fov"])

			var hero_dir: String = abs_out_dir.path_join("video_frames").path_join("%s_%s_hero" % [mid, cname])
			DirAccess.make_dir_recursive_absolute(hero_dir)
			for fi: int in range(total_frames):
				var sample_t: float = fposmod(float(fi) / 60.0, anim_len)
				if ap_full != null and ap_full.has_animation(cname):
					ap_full.play(cname, 0.0)
					ap_full.seek(sample_t, true)
					ap_full.pause()
				if sk_full != null:
					sk_full.force_update_all_bone_transforms()
				cam_full.global_transform = hero_xform
				cam_full.fov = hero_fov
				await process_frame
				vp_full.get_texture().get_image().save_png(hero_dir.path_join("frame_%04d.png" % fi))
			vp_full.queue_free()
			await process_frame
			var hero_stem: String = abs_out_dir.path_join("%s_%s_hero_1080p60" % [mid, cname])
			_save_filmstrip_16f(hero_dir, total_frames, hero_stem + "_filmstrip_16f.png", float(hero_lock["ground_y_frac"]), float(hero_lock["crown_y_frac"]))
			_encode_video_ffmpeg(hero_dir, hero_stem + ".mp4")

			# Pass B: 2x2 Synchronized Quad-View — fixed 60 Hz seek + 4 locked cameras!
			var ctx_quad: Dictionary = _create_stage_vp(960, 540, "royal_rose_garden")
			var vp_quad: SubViewport = ctx_quad["vp"] as SubViewport
			var anchor_quad: Node3D = ctx_quad["anchor"] as Node3D
			var cam_quad: Camera3D = ctx_quad["cam"] as Camera3D
			var mc_quad: Node3D = packed.instantiate() as Node3D
			anchor_quad.add_child(mc_quad)
			mc_quad.call("load_mount", md, cfg)
			if mc_quad.has_method("set_rider_visible"):
				mc_quad.call("set_rider_visible", with_rider, clothed_prof)
			await process_frame
			await process_frame
			var ap_quad: AnimationPlayer = _find_anim_player(mc_quad)
			var sk_quad: Skeleton3D = _find_skeleton(mc_quad)
			mc_quad.call("set_gait_mode", gait_i)
			_set_procedural_modifiers_active(mc_quad, false, false)
			if ap_quad != null:
				ap_quad.speed_scale = 0.0

			anchor_quad.rotation_degrees = Vector3(0.0, 270.0, 0.0)
			var clip_union_q: AABB = _compute_union_aabb_clip(mc_quad, ap_quad, sk_quad, cname, anim_len)
			var qlock_tl: Dictionary = _lock_camera_from_aabb(ctx_quad, mc_quad, clip_union_q, 5.0, 1.18, 16.0 / 9.0, 15.5, true)
			var qlock_tr: Dictionary = _lock_camera_from_aabb(ctx_quad, mc_quad, clip_union_q, 8.0, 1.18, 16.0 / 9.0, 15.5, true)
			var qlock_bl: Dictionary = _lock_camera_from_aabb(ctx_quad, mc_quad, clip_union_q, 10.0, 1.18, 16.0 / 9.0, 15.5, true)
			anchor_quad.rotation_degrees = Vector3(0.0, 245.0, 0.0)
			if ap_quad != null and ap_quad.has_animation(cname):
				ap_quad.play(cname, 0.0)
				ap_quad.seek(0.0, true)
				ap_quad.pause()
			if sk_quad != null:
				sk_quad.force_update_all_bone_transforms()
			var backdrop_qa: RoyalStageBackdrop = ctx_quad.get("backdrop", null) as RoyalStageBackdrop
			var br_anim_union: AABB = _compute_world_visual_aabb(mc_quad)
			var qlock_br: Dictionary = _lock_camera_from_aabb(ctx_quad, mc_quad, br_anim_union, 8.0, 1.15, 16.0 / 9.0, 15.5, false, 26.0)
			var qlock_br_xform: Transform3D = qlock_br["transform"] as Transform3D
			var qlock_br_fov: float = float(qlock_br["fov"])

			var quad_dir: String = abs_out_dir.path_join("video_frames").path_join("%s_%s_quad" % [mid, cname])
			DirAccess.make_dir_recursive_absolute(quad_dir)
			for fi: int in range(total_frames):
				var sample_t: float = fposmod(float(fi) / 60.0, anim_len)
				if ap_quad != null and ap_quad.has_animation(cname):
					ap_quad.play(cname, 0.0)
					ap_quad.seek(sample_t, true)
					ap_quad.pause()
				if sk_quad != null:
					sk_quad.force_update_all_bone_transforms()

				var quad_img: Image = Image.create(1920, 1080, false, Image.FORMAT_RGBA8)
				# TL: True Left Side Profile
				anchor_quad.rotation_degrees = Vector3(0.0, 270.0, 0.0)
				cam_quad.global_transform = qlock_tl["transform"] as Transform3D
				cam_quad.fov = float(qlock_tl["fov"])
				if backdrop_qa != null:
					backdrop_qa.update_camera_framing(cam_quad, float(qlock_tl["dist"]), float(qlock_tl["center_y"]), 145.0)
				await process_frame
				_blit_quad_cell(quad_img, vp_quad.get_texture().get_image(), 0, 0)
				# TR: Front 3/4
				anchor_quad.rotation_degrees = Vector3(0.0, 145.0, 0.0)
				cam_quad.global_transform = qlock_tr["transform"] as Transform3D
				cam_quad.fov = float(qlock_tr["fov"])
				if backdrop_qa != null:
					backdrop_qa.update_camera_framing(cam_quad, float(qlock_tr["dist"]), float(qlock_tr["center_y"]), 145.0)
				await process_frame
				_blit_quad_cell(quad_img, vp_quad.get_texture().get_image(), 1, 0)
				# BL: Rear 3/4
				anchor_quad.rotation_degrees = Vector3(0.0, 25.0, 0.0)
				cam_quad.global_transform = qlock_bl["transform"] as Transform3D
				cam_quad.fov = float(qlock_bl["fov"])
				if backdrop_qa != null:
					backdrop_qa.update_camera_framing(cam_quad, float(qlock_bl["dist"]), float(qlock_bl["center_y"]), 145.0)
				await process_frame
				_blit_quad_cell(quad_img, vp_quad.get_texture().get_image(), 0, 1)
				# BR: Full Combined Mount + Rider Crown-to-Hoof Framing
				anchor_quad.rotation_degrees = Vector3(0.0, 245.0, 0.0)
				cam_quad.global_transform = qlock_br_xform
				cam_quad.fov = qlock_br_fov
				if backdrop_qa != null:
					backdrop_qa.update_camera_framing(cam_quad, float(qlock_br["dist"]), float(qlock_br["center_y"]), 145.0)
				await process_frame
				_blit_quad_cell(quad_img, vp_quad.get_texture().get_image(), 1, 1)
				_draw_quad_dividers(quad_img)
				quad_img.save_png(quad_dir.path_join("frame_%04d.png" % fi))
			vp_quad.queue_free()
			await process_frame
			var quad_stem: String = abs_out_dir.path_join("%s_%s_quad_1080p60" % [mid, cname])
			_save_filmstrip_16f(quad_dir, total_frames, quad_stem + "_filmstrip_16f.png", float(qlock_tl["ground_y_frac"]) * 0.5, float(qlock_tl["crown_y_frac"]) * 0.5)
			_encode_video_ffmpeg(quad_dir, quad_stem + ".mp4")


func _save_contact_sheet(panels: Array[Image], cols: int, rows: int, out_path: String) -> void:
	if panels.is_empty():
		return
	var pw: int = panels[0].get_width()
	var ph: int = panels[0].get_height()
	var pad: int = 8
	var sheet_w: int = cols * pw + (cols + 1) * pad
	var sheet_h: int = rows * ph + (rows + 1) * pad
	var sheet: Image = Image.create(sheet_w, sheet_h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.10, 0.05, 0.11, 1.0))
	for i: int in range(mini(panels.size(), cols * rows)):
		var r: int = i / cols
		var c: int = i % cols
		var dx: int = pad + c * (pw + pad)
		var dy: int = pad + r * (ph + pad)
		var src: Image = panels[i]
		if src.get_format() != Image.FORMAT_RGBA8:
			src.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(src, Rect2i(0, 0, src.get_width(), src.get_height()), Vector2i(dx, dy))
	sheet.save_png(out_path)
