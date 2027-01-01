extends SceneTree

const MOUNT_CHAR_SCENE_PATH: String = "res://scenes/entities/mount_character.tscn"
const MOUNTS_UI_SCENE_PATH: String = "res://scenes/ui/mounts_configurator.tscn"
const CREATOR_UI_SCENE_PATH: String = "res://scenes/ui/character_creator.tscn"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/ui/main_menu.tscn"
const CARDS_OUT_DIR: String = "res://scenes/ui/art/cards"
const DEFAULT_OUT_DIR: String = "test_output"

const CARD_W: int = 528
const CARD_H: int = 456
const PANEL_W: int = 512
const PANEL_H: int = 512

var _relief_test: bool = false
# Packing one 1080p frame as PNG takes about a second, so all cores share the frames.
var _frame_jobs: Array[int] = []
# Filmstrips and films still being written while the next film is drawn.
var _film_jobs: Array[int] = []
# Set by a job that could not write its picture or film: no cut film is made then, and the tool ends with exit code 1.
var _job_failed: bool = false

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
	var with_rider: bool = true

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
		elif arg == "--with-rider=false":
			with_rider = false
		elif arg == "--relief-test":
			_relief_test = true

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
		await _render_all_mount_cards(mount_filter)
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
		_wait_for_jobs(_film_jobs)
		quit(1 if _job_failed else 0)
		return
	elif mode == "video-anims":
		await _render_video_anims(abs_out_dir, mount_filter, clip_filter, custom_frames, with_rider)
		_wait_for_jobs(_film_jobs)
		quit(1 if _job_failed else 0)
		return
	elif mode == "video-fur-physics":
		await _render_video_fur_physics_showcase(abs_out_dir, mount_filter, custom_frames)
		_wait_for_jobs(_film_jobs)
		quit(1 if _job_failed else 0)
		return
	elif mode == "macros":
		await _render_macros_only(abs_out_dir, mount_filter)
		quit(0)
		return
	elif mode == "textures_showcase":
		if _relief_test:
			await _render_relief_test(abs_out_dir, brain_dir)
		else:
			await _render_textures_patterns_showcase(abs_out_dir, brain_dir)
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
	RenderingServer.force_draw(false)
	return vp.get_texture().get_image()


func _grab_subvp_frame(vp: SubViewport) -> Image:
	await process_frame
	RenderingServer.force_draw(false)
	return vp.get_texture().get_image()


func _frame_mount(ctx: Dictionary, mount_char: Node3D, pitch_deg: float, fill_factor: float, aspect: float = 1.0, max_dist: float = 15.5) -> void:
	var cam: Camera3D = ctx["cam"] as Camera3D
	var backdrop: RoyalStageBackdrop = ctx.get("backdrop", null) as RoyalStageBackdrop
	var world_env: WorldEnvironment = ctx.get("world_env", null) as WorldEnvironment
	var key_light: DirectionalLight3D = ctx.get("key_light", null) as DirectionalLight3D
	var preset_id: String = String(ctx.get("preset_id", "meadowbrook_pavilion"))
	if backdrop != null and world_env != null and key_light != null:
		backdrop.apply_world(preset_id, world_env, key_light, null, mount_char)
	if mount_char != null and mount_char.has_method("set_dapple_intensity"):
		mount_char.call("set_dapple_intensity", 0.0)

	var aabb: AABB = AABB(Vector3(-0.9, 0.0, -1.2), Vector3(1.8, 1.9, 2.4))
	if mount_char != null and mount_char.has_method("get_visual_aabb"):
		var live_aabb: AABB = mount_char.call("get_visual_aabb") as AABB
		if live_aabb.size.length() > 0.1:
			aabb = live_aabb
	# Tight live-posed AABB for folded anim_idle portrait cards (prevents 5m wide rest-pose wing AABB from shrinking Wyvern/Dragon to 15% of frame!)
	if fill_factor <= 1.15 and mount_char != null:
		var skel_c: Skeleton3D = mount_char.find_child("Skeleton3D", true, false) as Skeleton3D
		if skel_c != null and skel_c.get_bone_count() > 8:
			skel_c.force_update_all_bone_transforms()
			var p_min: Vector3 = Vector3(1e9, 1e9, 1e9)
			var p_max: Vector3 = Vector3(-1e9, -1e9, -1e9)
			for bi: int in range(skel_c.get_bone_count()):
				var wp: Vector3 = skel_c.global_transform * skel_c.get_bone_global_pose(bi).origin
				p_min = p_min.min(wp)
				p_max = p_max.max(wp)
			if p_max.x > p_min.x:
				var pad_v: Vector3 = Vector3(0.32, 0.28, 0.36)
				p_min = Vector3(p_min.x - pad_v.x, maxf(0.0, p_min.y - 0.14), p_min.z - pad_v.z)
				p_max = p_max + pad_v
				var posed_aabb: AABB = AABB(p_min, p_max - p_min)
				if posed_aabb.size.length() > 0.8 and posed_aabb.size.length() < aabb.size.length() * 0.92:
					aabb = posed_aabb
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


func _render_all_mount_cards(mount_filter: String = "") -> void:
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

	var filter_tokens: PackedStringArray = mount_filter.split(",", false)
	for md: Resource in all_mounts:
		var mid: String = String(md.get("id"))
		if not filter_tokens.is_empty() and not filter_tokens.has(mid):
			continue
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
	if node == null or node.name == "MountedRiderRoot" or node.name == "MountedPrincess":
		return null
	if "_skeleton" in node and node.get("_skeleton") is Skeleton3D:
		return node.get("_skeleton") as Skeleton3D
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch: Node in node.get_children():
		var found: Skeleton3D = _find_skeleton(ch)
		if found != null:
			return found
	return null


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node == null or node.name == "MountedRiderRoot" or node.name == "MountedPrincess":
		return null
	if "_anim_player" in node and node.get("_anim_player") is AnimationPlayer:
		return node.get("_anim_player") as AnimationPlayer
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
		ap.stop()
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
	if mount_char != null and mount_char.has_method("set_dapple_intensity"):
		mount_char.call("set_dapple_intensity", 0.0)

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


func _pick_studio_garment_id(items: Array, preferred_ids: Array[String], preferred_keywords: Array[String], exclude_keywords: Array[String] = []) -> StringName:
	if items.is_empty():
		return &""
	for pid: String in preferred_ids:
		for gv: Variant in items:
			var gd: GarmentData = gv as GarmentData
			if gd != null and String(gd.id) == pid:
				return gd.id
	for kw: String in preferred_keywords:
		for gv: Variant in items:
			var gd: GarmentData = gv as GarmentData
			if gd == null:
				continue
			var gidl: String = String(gd.id).to_lower()
			var skip: bool = false
			for ex: String in exclude_keywords:
				if gidl.contains(ex):
					skip = true
					break
			if not skip and gidl.contains(kw):
				return gd.id
	for gv: Variant in items:
		var gd: GarmentData = gv as GarmentData
		if gd == null:
			continue
		var gidl: String = String(gd.id).to_lower()
		var skip: bool = false
		for ex: String in exclude_keywords:
			if gidl.contains(ex):
				skip = true
				break
		if not skip:
			return gd.id
	var first_gd: GarmentData = items[0] as GarmentData
	return first_gd.id if first_gd != null else &""


func _make_clothed_rider_profile(wdb: Node, height_m: float = 1.63) -> PrincessProfile:
	var prof: PrincessProfile = PrincessProfile.new()
	prof.height_meters = height_m
	if wdb != null and wdb.has_method("get_garments_by_slot"):
		var inners: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.INNER_TOP)
		var pick_in: StringName = _pick_studio_garment_id(inners, ["inner_01a_royal_jabot_poet"], ["poet", "jabot"])
		if not pick_in.is_empty():
			prof.set_equipped_item("INNER_TOP", pick_in)
		var mids: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.MID_TOP)
		var pick_mid: StringName = _pick_studio_garment_id(mids, ["mid_02a_courser_leather_vest"], ["vest", "courser"], ["corset"])
		if not pick_mid.is_empty():
			prof.set_equipped_item("MID_TOP", pick_mid)
			prof.set_item_palette(pick_mid, PackedColorArray([Color(0.125, 0.106, 0.176, 1.0), Color(0.215, 0.188, 0.286, 1.0), Color(0.902, 0.757, 0.353, 1.0)]))
		var outers: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.OUTER_COAT)
		var pick_out: StringName = _pick_studio_garment_id(outers, ["outer_03b_cropped_matador_bolero"], ["bolero", "cropped", "shrug"], ["longcoat", "cape", "cloak"])
		if not pick_out.is_empty():
			prof.set_equipped_item("OUTER_COAT", pick_out)
		var bottoms: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.BOTTOM)
		var pick_b: StringName = _pick_studio_garment_id(bottoms, ["bottom_12b_sleek_riding_leggings", "bottom_04b_aristocrat_knee_breeches"], ["leggings", "breeches", "trousers", "shorts", "skort"], ["ballgown", "gown", "train"])
		if not pick_b.is_empty():
			prof.set_equipped_item("BOTTOM", pick_b)
		var shoes: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.SHOES)
		var pick_sh: StringName = _pick_studio_garment_id(shoes, ["shoe_01a_courser_buckled_boots"], ["courser", "boots"])
		if not pick_sh.is_empty():
			prof.set_equipped_item("SHOES", pick_sh)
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
		if nl.contains("mount_mane") or nl.contains("furcollar") or nl.contains("collar") or nl.contains("fetlock") or nl.contains("mount_tack") or nl == "tack" or nl == "mountcatenaryreins":
			mi.visible = vis
	for ch: Node in node.get_children():
		_set_mount_modular_parts_visible(ch, vis)


func _save_frame(img: Image, path: String) -> void:
	while _frame_jobs.size() >= maxi(1, OS.get_processor_count() - 2):
		WorkerThreadPool.wait_for_task_completion(_frame_jobs.pop_front())
	_frame_jobs.append(WorkerThreadPool.add_task(func() -> void: _write_png(img, path), true))


func _write_png(img: Image, path: String) -> bool:
	var err: Error = img.save_png(path)
	if err != OK:
		printerr("[video] Cannot write %s (%s)" % [path, error_string(err)])
		_job_failed = true
	return err == OK


func _wait_for_jobs(jobs: Array[int]) -> void:
	for id: int in jobs:
		WorkerThreadPool.wait_for_task_completion(id)
	jobs.clear()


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


func _encode_video_ffmpeg(frames_dir: String, out_mp4: String) -> void:
	_wait_for_jobs(_frame_jobs)
	if not _job_failed:
		_film_jobs.append(WorkerThreadPool.add_task(func() -> void: _run_ffmpeg(frames_dir, out_mp4), true))


func _run_ffmpeg(frames_dir: String, out_mp4: String) -> void:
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
	else:
		printerr("[video] ffmpeg failed (code=%d) for %s: %s" % [code, out_mp4, str(output)])
		_job_failed = true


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
		var keep_for_anim: bool = (not freeze_springs) and (
			(sm is MountCharacter.RiderSeatedModifier3D)
			or (sm is MountCharacter.MountJumpBasculeModifier3D)
			or (sm is MountFurPhysicsModifier3D)
			or (sm is AnimeHairPhysicsModifier3D)
			or (sm is LayeredClothPhysicsModifier3D)
		)
		if not keep_for_anim:
			sm.active = is_active
			if "frozen_for_turntable" in sm:
				sm.set("frozen_for_turntable", not is_active)
		else:
			sm.active = true
			if "frozen_for_turntable" in sm:
				sm.set("frozen_for_turntable", false)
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
	if mount_char != null and mount_char.has_method("set_dapple_intensity"):
		mount_char.call("set_dapple_intensity", 0.0)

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


func _stamp_frame_label(img: Image, text: String, x0: int, y0: int, scale: int = 4) -> void:
	var pad: int = maxi(4, int(round(float(scale) * 1.5)))
	var box_w: int = text.length() * (4 * scale) + pad * 2
	var box_h: int = 5 * scale + pad * 2
	img.fill_rect(Rect2i(x0, y0, box_w, box_h), Color(0.08, 0.04, 0.10, 0.88))
	var cx: int = x0 + pad
	for i: int in range(text.length()):
		_draw_tiny_glyph(img, text.substr(i, 1), cx, y0 + pad, scale, Color(1.0, 0.92, 0.62, 1.0))
		cx += 4 * scale


# Sixteen pictures of a film on one sheet. A gait that repeats within the film is shown as one whole stride, its last,
# because sixteen pictures spread over the film would show the same few poses again and again.
func _save_filmstrip_16f(frames_dir: String, total_frames: int, out_png: String, ground_y_frac: float, crown_y_frac: float, cell_w: int = 960, cell_h: int = 540, loop_frames: int = 0) -> void:
	if total_frames <= 0:
		return
	var one_stride: bool = loop_frames >= 16 and loop_frames < total_frames
	var stride_start: int = (total_frames / loop_frames - 1) * loop_frames if one_stride else 0
	_wait_for_jobs(_frame_jobs)
	var strip: Image = Image.create(cell_w * 4, cell_h * 4, false, Image.FORMAT_RGBA8)
	strip.fill(Color(0.08, 0.04, 0.10, 1.0))
	var ground_col: Color = Color(0.05, 0.92, 0.95, 0.85)
	var crown_col: Color = Color(1.0, 0.84, 0.18, 0.85)
	var border_col: Color = Color(0.14, 0.07, 0.18, 1.0)
	var line_h: int = maxi(2, int(round(float(cell_h) / 270.0)))
	var glyph_scale: int = maxi(4, int(round(float(cell_w) / 240.0)))
	var label_off: int = maxi(10, int(round(float(cell_w) / 96.0)))
	var gy_px: int = clampi(int(round(ground_y_frac * float(cell_h))), 4, cell_h - 4)
	var cy_px: int = clampi(int(round(crown_y_frac * float(cell_h))), 4, cell_h - 4)
	for k: int in range(16):
		var fi: int = stride_start + k * loop_frames / 16 if one_stride else int(round((float(k) * float(maxi(0, total_frames - 1))) / 15.0))
		var fpath: String = frames_dir.path_join("frame_%04d.png" % fi)
		var src: Image = Image.load_from_file(fpath)
		if src == null:
			continue
		if src.get_format() != Image.FORMAT_RGBA8:
			src.convert(Image.FORMAT_RGBA8)
		if src.get_width() != cell_w or src.get_height() != cell_h:
			src.resize(cell_w, cell_h, Image.INTERPOLATE_LANCZOS)
		var col: int = k % 4
		var row: int = k / 4
		var dx: int = col * cell_w
		var dy: int = row * cell_h
		strip.blit_rect(src, Rect2i(0, 0, cell_w, cell_h), Vector2i(dx, dy))
		strip.fill_rect(Rect2i(dx, dy + gy_px, cell_w, line_h), ground_col)
		strip.fill_rect(Rect2i(dx, dy + cy_px, cell_w, line_h), crown_col)
		_stamp_frame_label(strip, "F%03d" % fi, dx + label_off, dy + label_off, glyph_scale)
	for c: int in range(1, 4):
		strip.fill_rect(Rect2i(c * cell_w - line_h / 2, 0, line_h, cell_h * 4), border_col)
	for r: int in range(1, 4):
		strip.fill_rect(Rect2i(0, r * cell_h - line_h / 2, cell_w * 4, line_h), border_col)
	_film_jobs.append(WorkerThreadPool.add_task(func() -> void:
		if _write_png(strip, out_png):
			print("[video] Saved 16-frame filmstrip %s (%dx%d)" % [out_png, cell_w * 4, cell_h * 4]), true))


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


func _compute_rider_macro_aabb(mount_char: Node3D) -> AABB:
	var local_b: AABB = mount_char.call("get_visual_aabb") as AABB if mount_char.has_method("get_visual_aabb") else AABB(Vector3(-0.72, 0.0, -1.2), Vector3(1.44, 1.9, 2.4))
	# Clamp mount local lateral X (outer 5m wingtips) & extended aft tail so flyer BR fills ~78% height with seated rider, boots, reins & inner wing arch!
	var c_mn: Vector3 = local_b.position
	var c_mx: Vector3 = local_b.position + local_b.size
	c_mn.x = maxf(c_mn.x, -0.72)
	c_mx.x = minf(c_mx.x, 0.72)
	c_mn.z = maxf(c_mn.z, -1.35)
	c_mx.z = minf(c_mx.z, 1.35)
	var clamped_local: AABB = AABB(c_mn, (c_mx - c_mn).max(Vector3(0.4, 0.8, 0.8)))
	var xf: Transform3D = mount_char.global_transform
	var mn: Vector3 = Vector3(1e9, 1e9, 1e9)
	var mx: Vector3 = Vector3(-1e9, -1e9, -1e9)
	for ci: int in range(8):
		var p: Vector3 = xf * clamped_local.get_endpoint(ci)
		mn = mn.min(p)
		mx = mx.max(p)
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


func _compute_head_macro_aabb(mount_char: Node3D, head_p: Vector3, neck_p: Vector3) -> AABB:
	var mn: Vector3 = head_p - Vector3(0.20, 0.20, 0.20)
	var mx: Vector3 = head_p + Vector3(0.20, 0.22, 0.20)
	var y_floor: float = minf(head_p.y, neck_p.y) - 0.22
	var stack: Array[Node] = [mount_char]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n as MeshInstance3D
			if mi.visible and mi.mesh != null and not mi.name.to_lower().contains("wing"):
				var xf: Transform3D = mi.global_transform
				for s: int in range(mi.mesh.get_surface_count()):
					var arr: Array = mi.mesh.surface_get_arrays(s)
					if arr.is_empty():
						continue
					var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
					for v: Vector3 in verts:
						var pw: Vector3 = xf * v
						if pw.y >= y_floor and pw.distance_to(head_p) <= 0.92:
							mn = mn.min(pw)
							mx = mx.max(pw)
		for ch: Node in n.get_children():
			stack.append(ch)
	var h_span: float = maxf(0.32, mx.y - mn.y)
	mx.y += h_span * 0.18
	mn.y -= h_span * 0.08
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

	# TL (0,0): True Profile / 3/4 Head Macro (Closed Mouth — 100% uncropped horn/antler/ear/plume tips with +18% headroom)
	anchor.rotation_degrees = Vector3(0.0, 248.0, 0.0)
	await process_frame
	var head_p: Vector3 = _bone_world_pos(mc, "Head", Vector3(0.0, 1.35, 0.55))
	var neck_p: Vector3 = _bone_world_pos(mc, "Neck_02", head_p - Vector3(0.0, 0.14, 0.0))
	var head_box_tl: AABB = _compute_head_macro_aabb(mc, head_p, neck_p)
	cam.fov = 24.0
	var tan_v_tl: float = tan(deg_to_rad(cam.fov * 0.5))
	var tan_h_tl: float = tan_v_tl * (16.0 / 9.0)
	var dist_tl: float = clampf(maxf((head_box_tl.size.y * 1.12) / (2.0 * tan_v_tl), (maxf(head_box_tl.size.x, head_box_tl.size.z) * 1.12) / (2.0 * tan_h_tl)), 1.85, 3.25)
	_frame_mount_macro(ctx, mc, head_box_tl.position + head_box_tl.size * 0.5, dist_tl, 3.0)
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
		var neck_jaw_p: Vector3 = _bone_world_pos(mc, "Neck_02", head_jaw_p - Vector3(0.0, 0.14, 0.0))
		var head_box_tr: AABB = _compute_head_macro_aabb(mc, head_jaw_p, neck_jaw_p)
		cam.fov = 24.0
		var tan_v_tr: float = tan(deg_to_rad(cam.fov * 0.5))
		var tan_h_tr: float = tan_v_tr * (16.0 / 9.0)
		var dist_tr: float = clampf(maxf((head_box_tr.size.y * 1.14) / (2.0 * tan_v_tr), (maxf(head_box_tr.size.x, head_box_tr.size.z) * 1.14) / (2.0 * tan_h_tr)), 1.85, 3.25)
		_frame_mount_macro(ctx, mc, head_box_tr.position + head_box_tr.size * 0.5 - Vector3(0.0, 0.02, 0.0), dist_tr, 2.0)
	else:
		anchor.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		await process_frame
		var head_f: Vector3 = _bone_world_pos(mc, "Head", Vector3(0.0, 1.35, 0.55))
		var neck_f: Vector3 = _bone_world_pos(mc, "Neck_02", head_f - Vector3(0.0, 0.14, 0.0))
		var head_box_tr2: AABB = _compute_head_macro_aabb(mc, head_f, neck_f)
		cam.fov = 24.0
		var tan_v_tr2: float = tan(deg_to_rad(cam.fov * 0.5))
		var tan_h_tr2: float = tan_v_tr2 * (16.0 / 9.0)
		var dist_tr2: float = clampf(maxf((head_box_tr2.size.y * 1.14) / (2.0 * tan_v_tr2), (maxf(head_box_tr2.size.x, head_box_tr2.size.z) * 1.14) / (2.0 * tan_h_tr2)), 1.95, 3.30)
		_frame_mount_macro(ctx, mc, head_box_tr2.position + head_box_tr2.size * 0.5, dist_tr2, 2.0)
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
		anchor.rotation_degrees = Vector3(0.0, 232.0, 0.0)
	else:
		anchor.rotation_degrees = Vector3(0.0, 236.0, 0.0)
	for _w: int in range(12):
		await process_frame
	if mc.has_method("refresh_mounted_rider_and_reins"):
		mc.call("refresh_mounted_rider_and_reins")
	var br_union: AABB = _compute_rider_macro_aabb(mc)
	_lock_camera_from_aabb(ctx, mc, br_union, 8.0, 1.10, 16.0 / 9.0, 15.5, false, 25.0)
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


func _find_max_foreleg_backward_fold_time(ap: AnimationPlayer, skel: Skeleton3D) -> float:
	if ap == null or skel == null or not ap.has_animation("anim_move_fast"):
		return 0.25
	var anim_res: Animation = ap.get_animation("anim_move_fast")
	var anim_len: float = anim_res.length if anim_res != null and anim_res.length > 0.01 else 1.0
	var head_i: int = skel.find_bone("Head")
	var pelv_i: int = skel.find_bone("Pelvis")
	var chest_i: int = skel.find_bone("Chest")
	var ref_i: int = chest_i if chest_i >= 0 else pelv_i
	var foot_indices: Array[int] = []
	for bn: String in ["FrontFoot_R", "FrontFoot_L"]:
		var bi: int = skel.find_bone(bn)
		if bi >= 0:
			foot_indices.append(bi)
	if foot_indices.is_empty():
		for bn: String in ["FrontShin_R", "FrontShin_L", "RearFoot_R", "RearFoot_L"]:
			var bi: int = skel.find_bone(bn)
			if bi >= 0:
				foot_indices.append(bi)
	if ref_i < 0 or foot_indices.is_empty():
		return anim_len * 0.25
	var fwd_xz: Vector3 = Vector3(0.0, 0.0, 1.0)
	if head_i >= 0 and pelv_i >= 0:
		var hd_p: Vector3 = skel.get_bone_global_rest(head_i).origin
		var pv_p: Vector3 = skel.get_bone_global_rest(pelv_i).origin
		var dv: Vector3 = Vector3(hd_p.x - pv_p.x, 0.0, hd_p.z - pv_p.z)
		if dv.length() > 0.01:
			fwd_xz = dv.normalized()
	var best_t: float = anim_len * 0.25
	var min_fwd_off: float = 999.0
	for k: int in range(24):
		var st: float = (float(k) / 24.0) * anim_len
		ap.play("anim_move_fast", 0.0)
		ap.seek(st, true)
		ap.pause()
		skel.force_update_all_bone_transforms()
		var ref_p: Vector3 = skel.get_bone_global_pose(ref_i).origin
		for fi: int in foot_indices:
			var fp: Vector3 = skel.get_bone_global_pose(fi).origin
			var off: float = (fp - ref_p).dot(fwd_xz)
			if off < min_fwd_off:
				min_fwd_off = off
				best_t = st
	return best_t


func _find_node3d_by_name(node: Node, target_name: String) -> Node3D:
	if node is Node3D and node.name == target_name:
		return node as Node3D
	for ch: Node in node.get_children():
		var found: Node3D = _find_node3d_by_name(ch, target_name)
		if found != null:
			return found
	return null


func _socket_world_pos(mount_char: Node3D, socket_name: String, fallback: Vector3) -> Vector3:
	var n: Node3D = _find_node3d_by_name(mount_char, socket_name)
	if n != null and n.is_inside_tree():
		return n.global_position
	return _bone_world_pos(mount_char, socket_name, fallback)


func _find_wing_rider_worst_frame(mc: Node3D, ap: AnimationPlayer, skel: Skeleton3D) -> Dictionary:
	var best_clip: String = "anim_move_slow"
	var best_t: float = 0.0
	var best_dist: float = 999.0
	if ap == null or skel == null:
		return {"clip": best_clip, "time": best_t}
	var wing_bones: Array[int] = []
	for wn: String in ["WingShoulder_R", "WingElbow_R", "WingWrist_R", "WingShoulder_L", "WingElbow_L"]:
		var wi: int = skel.find_bone(wn)
		if wi >= 0:
			wing_bones.append(wi)
	if wing_bones.is_empty():
		return {"clip": best_clip, "time": best_t}
	var clips_to_check: PackedStringArray = PackedStringArray(["anim_idle", "anim_move_slow", "anim_move_fast", "anim_signature"])
	for cname: String in clips_to_check:
		if not ap.has_animation(cname):
			continue
		var anim_res: Animation = ap.get_animation(cname)
		var anim_len: float = anim_res.length if anim_res != null and anim_res.length > 0.01 else 1.0
		for k: int in range(24):
			var st: float = (float(k) / 24.0) * anim_len
			ap.play(cname, 0.0)
			ap.seek(st, true)
			ap.pause()
			skel.force_update_all_bone_transforms()
			if mc.has_method("refresh_mounted_rider_and_reins"):
				mc.call("refresh_mounted_rider_and_reins")
			var saddle_p: Vector3 = _socket_world_pos(mc, "SaddleAnchor", _bone_world_pos(mc, "Spine_02", Vector3(0.0, 1.15, 0.0)))
			var thigh_l: Vector3 = saddle_p + Vector3(-0.22, -0.10, 0.05)
			var thigh_r: Vector3 = saddle_p + Vector3(0.22, -0.10, 0.05)
			for wi: int in wing_bones:
				var wp: Vector3 = skel.global_transform * skel.get_bone_global_pose(wi).origin
				var d: float = minf(wp.distance_to(thigh_l), wp.distance_to(thigh_r))
				if d < best_dist:
					best_dist = d
					best_clip = cname
					best_t = st
	return {"clip": best_clip, "time": best_t}


func _render_min_clearance_macro_b(abs_out_dir: String, md: Resource, wdb: Node, packed: PackedScene) -> void:
	const PW: int = 1000
	const PH: int = 562
	var mid: String = String(md.get("id"))
	var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
	cfg["show_tack"] = true
	var is_flyer: bool = bool(md.get("has_wings")) or int(md.get("domain")) == 1
	var is_draconic_flyer: bool = (mid == "mount_dragon" or mid == "mount_wyvern")
	var hide_flyer_wings: bool = is_flyer and not is_draconic_flyer

	var ctx: Dictionary = _create_stage_vp(PW, PH, "royal_rose_garden")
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

	var macro_b: Image = Image.create(PW * 2, PH * 2, false, Image.FORMAT_RGBA8)
	var skel: Skeleton3D = _find_skeleton(mc)
	var ap: AnimationPlayer = _find_anim_player(mc)

	# Panel 1 (TL 0,0): Underbelly girth vs forelegs at REST, low 3/4 camera
	var saved_wing_ov: Array[Dictionary] = []
	if hide_flyer_wings:
		_set_wings_visible_for_macro(mc, false, saved_wing_ov)
	anchor.rotation_degrees = Vector3(0.0, 232.0, 0.0)
	await process_frame
	var chest_p1: Vector3 = _bone_world_pos(mc, "Chest", Vector3(0.0, 0.95, 0.15))
	var pelv_p1: Vector3 = _bone_world_pos(mc, "Pelvis", Vector3(0.0, 0.92, -0.25))
	var girth_target_1: Vector3 = chest_p1.lerp(pelv_p1, 0.35) - Vector3(0.0, 0.22, 0.0)
	cam.fov = 26.0
	_frame_mount_macro(ctx, mc, girth_target_1, 2.25 if is_draconic_flyer else 2.10, -10.0)
	var p1_img: Image = await _capture_vp(vp, 4)
	if p1_img.get_format() != Image.FORMAT_RGBA8:
		p1_img.convert(Image.FORMAT_RGBA8)
	macro_b.blit_rect(p1_img, Rect2i(0, 0, PW, PH), Vector2i(0, 0))

	# Panel 2 (TR 1,0): Underbelly girth vs forelegs at anim_move_fast MAX foreleg backward fold
	var max_back_t: float = _find_max_foreleg_backward_fold_time(ap, skel)
	if ap != null and ap.has_animation("anim_move_fast"):
		ap.play("anim_move_fast", 0.0)
		ap.seek(max_back_t, true)
		ap.pause()
	if skel != null:
		skel.force_update_all_bone_transforms()
	anchor.rotation_degrees = Vector3(0.0, 232.0, 0.0)
	await process_frame
	var chest_p2: Vector3 = _bone_world_pos(mc, "Chest", Vector3(0.0, 0.95, 0.15))
	var pelv_p2: Vector3 = _bone_world_pos(mc, "Pelvis", Vector3(0.0, 0.92, -0.25))
	var girth_target_2: Vector3 = chest_p2.lerp(pelv_p2, 0.35) - Vector3(0.0, 0.22, 0.0)
	cam.fov = 26.0
	_frame_mount_macro(ctx, mc, girth_target_2, 2.25 if is_draconic_flyer else 2.10, -10.0)
	var p2_img: Image = await _capture_vp(vp, 4)
	if p2_img.get_format() != Image.FORMAT_RGBA8:
		p2_img.convert(Image.FORMAT_RGBA8)
	macro_b.blit_rect(p2_img, Rect2i(0, 0, PW, PH), Vector2i(PW, 0))
	if hide_flyer_wings:
		_restore_wings_visible_for_macro(mc, saved_wing_ov)

	# Panel 3 (BL 0,1): Rider boot in stirrup iron, tight close-up
	_freeze_mount_for_turntable(mc)
	if mc.has_method("set_frozen_for_turntable"):
		mc.call("set_frozen_for_turntable", true)
	mc.set_process(true)
	var clothed_prof: PrincessProfile = _make_clothed_rider_profile(wdb, 1.63)
	if mc.has_method("set_rider_visible"):
		mc.call("set_rider_visible", true, clothed_prof)
	anchor.rotation_degrees = Vector3(0.0, 218.0, 0.0)
	for _w: int in range(12):
		await process_frame
	if mc.has_method("refresh_mounted_rider_and_reins"):
		mc.call("refresh_mounted_rider_and_reins")
	await process_frame
	var stirrup_p: Vector3 = _socket_world_pos(mc, "Stirrup_R", _bone_world_pos(mc, "Spine_02", Vector3(0.0, 1.0, 0.0)) - Vector3(0.0, 0.24, 0.0))
	cam.fov = 20.0
	_frame_mount_macro(ctx, mc, stirrup_p + Vector3(0.0, 0.10, 0.0), 1.86, 2.0)
	var p3_img: Image = await _capture_vp(vp, 4)
	if p3_img.get_format() != Image.FORMAT_RGBA8:
		p3_img.convert(Image.FORMAT_RGBA8)
	macro_b.blit_rect(p3_img, Rect2i(0, 0, PW, PH), Vector2i(0, PH))

	# Panel 4 (BR 1,1): Wing root vs rider thigh/skirt at G23 worst frame (winged) OR rider skirt vs croup/cantle rear 3/4 (ground)
	if is_flyer:
		var worst: Dictionary = _find_wing_rider_worst_frame(mc, ap, skel)
		var worst_clip: String = String(worst.get("clip", "anim_move_slow"))
		var worst_t: float = float(worst.get("time", 0.0))
		if ap != null and ap.has_animation(worst_clip):
			ap.play(worst_clip, 0.0)
			ap.seek(worst_t, true)
			ap.pause()
		if skel != null:
			skel.force_update_all_bone_transforms()
		anchor.rotation_degrees = Vector3(0.0, 224.0, 0.0)
		await process_frame
		if mc.has_method("refresh_mounted_rider_and_reins"):
			mc.call("refresh_mounted_rider_and_reins")
		await process_frame
		var wing_sh_p: Vector3 = _bone_world_pos(mc, "WingShoulder_R", _bone_world_pos(mc, "Chest", Vector3(0.0, 1.25, 0.1)))
		var saddle_w: Vector3 = _socket_world_pos(mc, "SaddleAnchor", _bone_world_pos(mc, "Spine_02", Vector3(0.0, 1.15, 0.0)))
		cam.fov = 22.0
		_frame_mount_macro(ctx, mc, wing_sh_p.lerp(saddle_w, 0.50), 1.85, 12.0)
	else:
		anchor.rotation_degrees = Vector3(0.0, 38.0, 0.0)
		await process_frame
		if mc.has_method("refresh_mounted_rider_and_reins"):
			mc.call("refresh_mounted_rider_and_reins")
		await process_frame
		var saddle_g: Vector3 = _socket_world_pos(mc, "SaddleAnchor", _bone_world_pos(mc, "Spine_02", Vector3(0.0, 1.15, 0.0)))
		var pelv_g: Vector3 = _bone_world_pos(mc, "Pelvis", saddle_g - Vector3(0.0, 0.10, 0.25))
		cam.fov = 22.0
		_frame_mount_macro(ctx, mc, saddle_g.lerp(pelv_g, 0.35) + Vector3(0.0, 0.06, 0.0), 1.75, 10.0)
	var p4_img: Image = await _capture_vp(vp, 4)
	if p4_img.get_format() != Image.FORMAT_RGBA8:
		p4_img.convert(Image.FORMAT_RGBA8)
	macro_b.blit_rect(p4_img, Rect2i(0, 0, PW, PH), Vector2i(PW, PH))

	_draw_quad_dividers(macro_b)
	var out_macro_b: String = abs_out_dir.path_join("%s_min_clearance_macro_b.png" % mid)
	macro_b.save_png(out_macro_b)
	print("[video] Saved min-clearance macro B %s" % out_macro_b)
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
		await _render_min_clearance_macro_b(abs_out_dir, md, wdb, packed)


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
		var winged: bool = bool(md.get("has_wings"))
		var bare_lock: Dictionary = _lock_camera_from_aabb(ctx_full, mc_full, bare_union, 8.0, 0.96 if winged else 1.05, 16.0 / 9.0, 7.8 if winged else 8.6, true) # on foot the hooves nearest to the camera need room below
		var bare_xform: Transform3D = bare_lock["transform"] as Transform3D
		var bare_fov: float = float(bare_lock["fov"])
		for fi: int in range(total_frames):
			var yaw_deg: float = (360.0 * float(fi)) / float(maxi(1, total_frames))
			anchor_full.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
			cam_full.global_transform = bare_xform
			cam_full.fov = bare_fov
			var img: Image = await _grab_subvp_frame(vp_full)
			_save_frame(img, bare_dir.path_join("frame_%04d.png" % fi))
		vp_full.queue_free()
		await process_frame
		var bare_stem: String = abs_out_dir.path_join("%s_bare_body_turntable_1080p60" % mid)
		_save_filmstrip_16f(bare_dir, total_frames, bare_stem + "_filmstrip_16f.png", float(bare_lock["ground_y_frac"]), float(bare_lock["crown_y_frac"]))
		_save_filmstrip_16f(bare_dir, total_frames, bare_stem + "_filmstrip_16f_4k.png", float(bare_lock["ground_y_frac"]), float(bare_lock["crown_y_frac"]), 1920, 1080)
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
			_blit_quad_cell(quad_img, await _grab_subvp_frame(vp_quad), 0, 0)
			# TR: Front 3/4
			anchor_quad.rotation_degrees = Vector3(0.0, 145.0 + base_yaw, 0.0)
			cam_quad.global_transform = lock_tr["transform"] as Transform3D
			cam_quad.fov = float(lock_tr["fov"])
			if backdrop_quad != null:
				backdrop_quad.update_camera_framing(cam_quad, float(lock_tr["dist"]), float(lock_tr["center_y"]), 145.0)
			_blit_quad_cell(quad_img, await _grab_subvp_frame(vp_quad), 1, 0)
			# BL: Rear 3/4
			anchor_quad.rotation_degrees = Vector3(0.0, 25.0 + base_yaw, 0.0)
			cam_quad.global_transform = lock_bl["transform"] as Transform3D
			cam_quad.fov = float(lock_bl["fov"])
			if backdrop_quad != null:
				backdrop_quad.update_camera_framing(cam_quad, float(lock_bl["dist"]), float(lock_bl["center_y"]), 145.0)
			_blit_quad_cell(quad_img, await _grab_subvp_frame(vp_quad), 0, 1)
			# BR: Macro Head/Saddle/Wing-Root Close-Up
			anchor_quad.rotation_degrees = Vector3(0.0, 148.0 + base_yaw, 0.0)
			cam_quad.global_transform = lock_br_xform
			cam_quad.fov = lock_br_fov
			if backdrop_quad != null:
				backdrop_quad.update_camera_framing(cam_quad, br_dist, macro_y, 145.0)
			_blit_quad_cell(quad_img, await _grab_subvp_frame(vp_quad), 1, 1)
			_draw_quad_dividers(quad_img)
			_save_frame(quad_img, quad_dir.path_join("frame_%04d.png" % fi))
		vp_quad.queue_free()
		await process_frame
		var quad_stem: String = abs_out_dir.path_join("%s_assembled_quad_1080p60" % mid)
		_save_filmstrip_16f(quad_dir, total_frames, quad_stem + "_filmstrip_16f.png", float(lock_tl["ground_y_frac"]) * 0.5, float(lock_tl["crown_y_frac"]) * 0.5)
		_save_filmstrip_16f(quad_dir, total_frames, quad_stem + "_filmstrip_16f_4k.png", float(lock_tl["ground_y_frac"]) * 0.5, float(lock_tl["crown_y_frac"]) * 0.5, 1920, 1080)
		_encode_video_ffmpeg(quad_dir, quad_stem + ".mp4")

		# 3. Mandatory 2560x1440 2x2 Min-Clearance & Jaw Macro Diagnostic Sheet + 2000x1124 Macro B
		await _render_min_clearance_macro(abs_out_dir, md, wdb, packed)
		await _render_min_clearance_macro_b(abs_out_dir, md, wdb, packed)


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
			if with_rider and mc_full.has_method("refresh_mounted_rider_and_reins"):
				mc_full.call("refresh_mounted_rider_and_reins")
			var ap_full: AnimationPlayer = _find_anim_player(mc_full)
			var sk_full: Skeleton3D = _find_skeleton(mc_full)
			mc_full.call("set_gait_mode", gait_i)
			_set_procedural_modifiers_active(mc_full, false, false)
			var anim_len: float = 1.0
			var resolved_full: String = cname
			if mc_full.has_method("_resolve_animation_name"):
				var rn_f: String = String(mc_full.call("_resolve_animation_name", cname))
				if not rn_f.is_empty():
					resolved_full = rn_f
			if ap_full != null and ap_full.has_animation(resolved_full):
				ap_full.stop()
				ap_full.speed_scale = 0.0
				var anim_res: Animation = ap_full.get_animation(resolved_full)
				if anim_res != null and anim_res.length > 0.01:
					anim_len = anim_res.length
				ap_full.play(resolved_full, 0.0)
				ap_full.seek(0.0, true)
				ap_full.advance(0.0)

			anchor_full.rotation_degrees = Vector3(0.0, 238.0, 0.0)
			var clip_union_full: AABB = _compute_union_aabb_clip(mc_full, ap_full, sk_full, resolved_full, anim_len)
			var hero_lock: Dictionary = _lock_camera_from_aabb(ctx_full, mc_full, clip_union_full, 8.0, 1.18, 16.0 / 9.0, 15.5, false)
			var hero_xform: Transform3D = hero_lock["transform"] as Transform3D
			var hero_fov: float = float(hero_lock["fov"])

			if mc_full.has_method("set_fur_manual_step_mode"):
				mc_full.call("set_fur_manual_step_mode", true)
			mc_full.set_process(false)
			_prepare_seated_rider_deterministic(mc_full)
			var warm_frames_full: int = maxi(60, int(round(anim_len * 60.0)))
			for wi: int in range(warm_frames_full):
				var wt: float = fposmod(float(wi - warm_frames_full) / 60.0, anim_len)
				if ap_full != null and ap_full.has_animation(resolved_full):
					ap_full.play(resolved_full, 0.0)
					ap_full.seek(wt, true)
					ap_full.advance(0.0)
				if sk_full != null:
					sk_full.force_update_all_bone_transforms()
				if mc_full.has_method("step_fur_physics_deterministic"):
					mc_full.call("step_fur_physics_deterministic", 1.0 / 60.0)
				_step_seated_rider_aero(mc_full, 1.0 / 60.0)
				await process_frame # saddle and hair of the rider only move on when a frame has passed

			var hero_dir: String = abs_out_dir.path_join("video_frames").path_join("%s_%s_hero" % [mid, cname])
			DirAccess.make_dir_recursive_absolute(hero_dir)
			for fi: int in range(total_frames):
				var sample_t: float = fposmod(float(fi) / 60.0, anim_len)
				if ap_full != null and ap_full.has_animation(resolved_full):
					ap_full.play(resolved_full, 0.0)
					ap_full.seek(sample_t, true)
					ap_full.advance(0.0)
				if sk_full != null:
					sk_full.force_update_all_bone_transforms()
				if mc_full.has_method("step_fur_physics_deterministic"):
					mc_full.call("step_fur_physics_deterministic", 1.0 / 60.0)
				elif with_rider and mc_full.has_method("refresh_mounted_rider_and_reins"):
					mc_full.call("refresh_mounted_rider_and_reins")
				_step_seated_rider_aero(mc_full, 1.0 / 60.0)
				cam_full.global_transform = hero_xform
				cam_full.fov = hero_fov
				_save_frame(await _grab_subvp_frame(vp_full), hero_dir.path_join("frame_%04d.png" % fi))
			vp_full.queue_free()
			await process_frame
			var hero_stem: String = abs_out_dir.path_join("%s_%s_hero_1080p60" % [mid, cname])
			_save_filmstrip_16f(hero_dir, total_frames, hero_stem + "_filmstrip_16f.png", float(hero_lock["ground_y_frac"]), float(hero_lock["crown_y_frac"]), 960, 540, int(round(anim_len * 60.0)))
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
			if with_rider and mc_quad.has_method("refresh_mounted_rider_and_reins"):
				mc_quad.call("refresh_mounted_rider_and_reins")
			var ap_quad: AnimationPlayer = _find_anim_player(mc_quad)
			var sk_quad: Skeleton3D = _find_skeleton(mc_quad)
			mc_quad.call("set_gait_mode", gait_i)
			_set_procedural_modifiers_active(mc_quad, false, false)
			var resolved_quad: String = cname
			if mc_quad.has_method("_resolve_animation_name"):
				var rn_q: String = String(mc_quad.call("_resolve_animation_name", cname))
				if not rn_q.is_empty():
					resolved_quad = rn_q
			if ap_quad != null and ap_quad.has_animation(resolved_quad):
				ap_quad.stop()
				ap_quad.speed_scale = 0.0
				ap_quad.play(resolved_quad, 0.0)
				ap_quad.seek(0.0, true)
				ap_quad.advance(0.0)

			anchor_quad.rotation_degrees = Vector3(0.0, 270.0, 0.0)
			var clip_union_q: AABB = _compute_union_aabb_clip(mc_quad, ap_quad, sk_quad, resolved_quad, anim_len)
			var qlock_tl: Dictionary = _lock_camera_from_aabb(ctx_quad, mc_quad, clip_union_q, 5.0, 1.18, 16.0 / 9.0, 15.5, true)
			var qlock_tr: Dictionary = _lock_camera_from_aabb(ctx_quad, mc_quad, clip_union_q, 8.0, 1.18, 16.0 / 9.0, 15.5, true)
			var qlock_bl: Dictionary = _lock_camera_from_aabb(ctx_quad, mc_quad, clip_union_q, 10.0, 1.18, 16.0 / 9.0, 15.5, true)
			anchor_quad.rotation_degrees = Vector3(0.0, 245.0, 0.0)
			if ap_quad != null and ap_quad.has_animation(resolved_quad):
				ap_quad.play(resolved_quad, 0.0)
				ap_quad.seek(0.0, true)
				ap_quad.advance(0.0)
			if sk_quad != null:
				sk_quad.force_update_all_bone_transforms()
			var backdrop_qa: RoyalStageBackdrop = ctx_quad.get("backdrop", null) as RoyalStageBackdrop
			var key_light_qa: DirectionalLight3D = ctx_quad.get("key_light", null) as DirectionalLight3D
			var br_anim_union: AABB = _compute_world_visual_aabb(mc_quad)
			var qlock_br: Dictionary = _lock_camera_from_aabb(ctx_quad, mc_quad, br_anim_union, 8.0, 1.15, 16.0 / 9.0, 15.5, false, 26.0)
			var base_key_rot_qa: Vector3 = key_light_qa.rotation_degrees if key_light_qa != null else Vector3(-34.0, 32.0, 0.0)
			# Pre-orbit all 4 locked cameras around stationary anchor_quad (270 deg) so mount & rider experience 0.000 m/s & 0.000 rad/s world-space teleportation across sub-panels!
			var xform_tl_orb: Transform3D = qlock_tl["transform"] as Transform3D
			var xform_tr_orb: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(270.0 - 145.0)), Vector3.ZERO) * (qlock_tr["transform"] as Transform3D)
			var xform_bl_orb: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(270.0 - 25.0)), Vector3.ZERO) * (qlock_bl["transform"] as Transform3D)
			var xform_br_orb: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(270.0 - 245.0)), Vector3.ZERO) * (qlock_br["transform"] as Transform3D)
			var qlock_br_fov: float = float(qlock_br["fov"])

			var quad_dir: String = abs_out_dir.path_join("video_frames").path_join("%s_%s_quad" % [mid, cname])
			DirAccess.make_dir_recursive_absolute(quad_dir)
			if mc_quad.has_method("set_fur_manual_step_mode"):
				mc_quad.call("set_fur_manual_step_mode", true)
			mc_quad.set_process(false)
			_prepare_seated_rider_deterministic(mc_quad)
			anchor_quad.rotation_degrees = Vector3(0.0, 270.0, 0.0)
			await process_frame
			var warm_frames_q: int = maxi(60, int(round(anim_len * 60.0)))
			for wi_q: int in range(warm_frames_q):
				var wt_q: float = fposmod(float(wi_q - warm_frames_q) / 60.0, anim_len)
				if ap_quad != null and ap_quad.has_animation(resolved_quad):
					ap_quad.play(resolved_quad, 0.0)
					ap_quad.seek(wt_q, true)
					ap_quad.advance(0.0)
				if sk_quad != null:
					sk_quad.force_update_all_bone_transforms()
				if mc_quad.has_method("step_fur_physics_deterministic"):
					mc_quad.call("step_fur_physics_deterministic", 1.0 / 60.0)
				_step_seated_rider_aero(mc_quad, 1.0 / 60.0)
				await process_frame

			for fi: int in range(total_frames):
				var sample_t: float = fposmod(float(fi) / 60.0, anim_len)
				if ap_quad != null and ap_quad.has_animation(resolved_quad):
					ap_quad.play(resolved_quad, 0.0)
					ap_quad.seek(sample_t, true)
					ap_quad.advance(0.0)
				if sk_quad != null:
					sk_quad.force_update_all_bone_transforms()
				if mc_quad.has_method("step_fur_physics_deterministic"):
					mc_quad.call("step_fur_physics_deterministic", 1.0 / 60.0)
				elif with_rider and mc_quad.has_method("refresh_mounted_rider_and_reins"):
					mc_quad.call("refresh_mounted_rider_and_reins")
				_step_seated_rider_aero(mc_quad, 1.0 / 60.0)

				var quad_img: Image = Image.create(1920, 1080, false, Image.FORMAT_RGBA8)
				# TL: True Left Side Profile (anchor_quad stays stationary at 270 deg across all 4 panels!)
				cam_quad.global_transform = xform_tl_orb
				cam_quad.fov = float(qlock_tl["fov"])
				if key_light_qa != null:
					key_light_qa.rotation_degrees = base_key_rot_qa
					if mc_quad.has_method("set_sun_direction"):
						mc_quad.call("set_sun_direction", -key_light_qa.global_transform.basis.z)
				if backdrop_qa != null:
					backdrop_qa.update_camera_framing(cam_quad, float(qlock_tl["dist"]), float(qlock_tl["center_y"]), 145.0)
				_blit_quad_cell(quad_img, await _grab_subvp_frame(vp_quad), 0, 0)
				# TR: Front 3/4 (orbit camera +125 deg around stationary mount)
				cam_quad.global_transform = xform_tr_orb
				cam_quad.fov = float(qlock_tr["fov"])
				if key_light_qa != null:
					key_light_qa.rotation_degrees = Vector3(base_key_rot_qa.x, base_key_rot_qa.y + (270.0 - 145.0), base_key_rot_qa.z)
					if mc_quad.has_method("set_sun_direction"):
						mc_quad.call("set_sun_direction", -key_light_qa.global_transform.basis.z)
				if backdrop_qa != null:
					backdrop_qa.update_camera_framing(cam_quad, float(qlock_tr["dist"]), float(qlock_tr["center_y"]), 145.0)
				_blit_quad_cell(quad_img, await _grab_subvp_frame(vp_quad), 1, 0)
				# BL: Rear 3/4 (orbit camera +245 deg around stationary mount)
				cam_quad.global_transform = xform_bl_orb
				cam_quad.fov = float(qlock_bl["fov"])
				if key_light_qa != null:
					key_light_qa.rotation_degrees = Vector3(base_key_rot_qa.x, base_key_rot_qa.y + (270.0 - 25.0), base_key_rot_qa.z)
					if mc_quad.has_method("set_sun_direction"):
						mc_quad.call("set_sun_direction", -key_light_qa.global_transform.basis.z)
				if backdrop_qa != null:
					backdrop_qa.update_camera_framing(cam_quad, float(qlock_bl["dist"]), float(qlock_bl["center_y"]), 145.0)
				_blit_quad_cell(quad_img, await _grab_subvp_frame(vp_quad), 0, 1)
				# BR: Full Combined Mount + Rider Crown-to-Hoof Framing (orbit camera +25 deg around stationary mount)
				cam_quad.global_transform = xform_br_orb
				cam_quad.fov = qlock_br_fov
				if key_light_qa != null:
					key_light_qa.rotation_degrees = Vector3(base_key_rot_qa.x, base_key_rot_qa.y + (270.0 - 245.0), base_key_rot_qa.z)
					if mc_quad.has_method("set_sun_direction"):
						mc_quad.call("set_sun_direction", -key_light_qa.global_transform.basis.z)
				if backdrop_qa != null:
					backdrop_qa.update_camera_framing(cam_quad, float(qlock_br["dist"]), float(qlock_br["center_y"]), 145.0)
				_blit_quad_cell(quad_img, await _grab_subvp_frame(vp_quad), 1, 1)
				_draw_quad_dividers(quad_img)
				_save_frame(quad_img, quad_dir.path_join("frame_%04d.png" % fi))
			vp_quad.queue_free()
			await process_frame
			var quad_stem: String = abs_out_dir.path_join("%s_%s_quad_1080p60" % [mid, cname])
			_save_filmstrip_16f(quad_dir, total_frames, quad_stem + "_filmstrip_16f.png", float(qlock_tl["ground_y_frac"]) * 0.5, float(qlock_tl["crown_y_frac"]) * 0.5, 960, 540, int(round(anim_len * 60.0)))
			_encode_video_ffmpeg(quad_dir, quad_stem + ".mp4")


func _render_video_fur_physics_showcase(abs_out_dir: String, mount_filter: String, custom_frames: int) -> void:
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	if wdb == null or packed == null:
		printerr("[video-fur-physics] Missing WardrobeDB or mount_character.tscn")
		return

	var mounts: Array[Resource] = _collect_video_mounts(wdb, mount_filter if not mount_filter.is_empty() else "mount_lion")
	var total_frames: int = custom_frames if custom_frames > 0 else 180
	var clothed_prof: PrincessProfile = _make_clothed_rider_profile(wdb, 1.63)

	for md: Resource in mounts:
		var mid: String = String(md.get("id"))
		var cfg: Dictionary = (md.get("default_config") as Dictionary).duplicate(true) if md.get("default_config") is Dictionary else {}
		cfg["show_tack"] = true

		# Render two 180-frame (3.0s @ 60 FPS) 4-view 1080p60 Quad Showcases:
		#   0 -> "jump_and_landing": Gallop approach -> High Feline Leap (+0.52m) -> Airborne Apex Fur Halo Billow -> Touchdown Slam & Settle
		#   1 -> "high_wind_and_gusts": Calm (0 m/s) -> Gale (16 m/s cross-headwind) -> Royal Storm + Gust Surge (26 m/s) -> Damped Settle
		for showcase_idx: int in range(2):
			var is_jump_case: bool = (showcase_idx == 0)
			var tag: String = "jump_and_landing" if is_jump_case else "high_wind_and_gusts"
			var clip_name: String = "anim_move_fast" if is_jump_case else "anim_idle"
			var gait_i: int = 2 if is_jump_case else 0

			var ctx: Dictionary = _create_stage_vp(960, 540, "royal_rose_garden")
			var vp: SubViewport = ctx["vp"] as SubViewport
			var anchor: Node3D = ctx["anchor"] as Node3D
			var cam: Camera3D = ctx["cam"] as Camera3D
			var backdrop: RoyalStageBackdrop = ctx.get("backdrop", null) as RoyalStageBackdrop
			var mc: Node3D = packed.instantiate() as Node3D
			anchor.add_child(mc)
			mc.call("load_mount", md, cfg)
			mc.call("set_rider_visible", true, clothed_prof)
			await process_frame
			await process_frame
			mc.call("refresh_mounted_rider_and_reins")
			var ap: AnimationPlayer = _find_anim_player(mc)
			var sk: Skeleton3D = _find_skeleton(mc)
			mc.call("set_gait_mode", gait_i)
			_set_procedural_modifiers_active(mc, false, false)
			var anim_len: float = 1.0
			if ap != null and ap.has_animation(clip_name):
				ap.stop()
				var ares: Animation = ap.get_animation(clip_name)
				if ares != null and ares.length > 0.01:
					anim_len = ares.length
				ap.speed_scale = 0.0

			# Lock cameras at Frame 0 (with generous +0.72m vertical jump headroom so rider crown is never cropped at peak leap!)
			anchor.rotation_degrees = Vector3(0.0, 270.0, 0.0)
			var base_union: AABB = _compute_union_aabb_clip(mc, ap, sk, clip_name, anim_len)
			if is_jump_case:
				base_union.size.y += 0.62
			var lock_tl: Dictionary = _lock_camera_from_aabb(ctx, mc, base_union, 5.0, 1.16, 16.0 / 9.0, 15.5, true)
			var lock_tr: Dictionary = _lock_camera_from_aabb(ctx, mc, base_union, 8.0, 1.16, 16.0 / 9.0, 15.5, true)
			# BL: True Tight Close-Up on Mount Head, Crown, Cheek/Shoulder Ruffs & Brisket Mane (rider hidden in BL so mane fills frame!)
			var rider_for_aabb: Node3D = mc.call("get_rider_character") as Node3D if mc.has_method("get_rider_character") else null
			if rider_for_aabb != null:
				rider_for_aabb.visible = false
			var bl_yaw_deg: float = 232.0 if is_jump_case else 214.0
			anchor.rotation_degrees = Vector3(0.0, bl_yaw_deg, 0.0)
			var head_p0: Vector3 = _bone_world_pos(mc, "Head", Vector3(0.0, 1.28, 0.55))
			var neck_p0: Vector3 = _bone_world_pos(mc, "Chest", head_p0 - Vector3(0.0, 0.34, 0.0))
			var head_macro_box: AABB = _compute_head_macro_aabb(mc, head_p0, neck_p0)
			if is_jump_case:
				head_macro_box.position.x -= 0.16
				head_macro_box.size.x += 0.32
				head_macro_box.position.y -= 0.34
				head_macro_box.size.y += 0.48
			else:
				head_macro_box.position.x -= 0.16
				head_macro_box.size.x += 0.32
				head_macro_box.position.y -= 0.28
				head_macro_box.size.y += 0.34
			var lock_bl: Dictionary = _lock_camera_from_aabb(ctx, mc, head_macro_box, 3.0, 1.42 if is_jump_case else 1.24, 16.0 / 9.0, 5.2, false, 24.0)
			var base_neck_y0: float = 0.5 * (_bone_world_pos(mc, "Head", Vector3(0.0, 1.24, 0.0)).y + _bone_world_pos(mc, "Chest", Vector3(0.0, 0.94, 0.0)).y)
			if rider_for_aabb != null:
				rider_for_aabb.visible = true
			anchor.rotation_degrees = Vector3(0.0, 245.0, 0.0)
			var br_box: AABB = _compute_world_visual_aabb(mc)
			if is_jump_case:
				br_box.size.y += 0.74
			var lock_br: Dictionary = _lock_camera_from_aabb(ctx, mc, br_box, 8.0, 1.16, 16.0 / 9.0, 15.5, false, 26.0)

			var key_light_fp: DirectionalLight3D = ctx.get("key_light", null) as DirectionalLight3D
			var base_key_rot_fp: Vector3 = key_light_fp.rotation_degrees if key_light_fp != null else Vector3(-34.0, 44.0, 0.0)
			# Pre-orbit all 4 locked cameras around stationary anchor (270 deg) so mount & rider NEVER suffer +/-25 deg camera-panel head-whip!
			var xform_tl_fp: Transform3D = lock_tl["transform"] as Transform3D
			var xform_tr_fp: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(270.0 - 152.0)), Vector3.ZERO) * (lock_tr["transform"] as Transform3D)
			var xform_bl_fp: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(270.0 - bl_yaw_deg)), Vector3.ZERO) * (lock_bl["transform"] as Transform3D)
			var xform_br_fp: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(270.0 - 245.0)), Vector3.ZERO) * (lock_br["transform"] as Transform3D)

			if mc.has_method("set_fur_manual_step_mode"):
				mc.call("set_fur_manual_step_mode", true)
			mc.set_process(false)
			_prepare_seated_rider_deterministic(mc)
			anchor.rotation_degrees = Vector3(0.0, 270.0, 0.0)
			await process_frame

			# Pre-warm 24 frames so initial frame starts smoothly settled
			mc.call("set_wind_vector", 3.0 if is_jump_case else 0.0, 8.0, 0.0)
			for wi: int in range(24):
				var wt: float = fposmod(float(wi) / 60.0, anim_len)
				if ap != null and ap.has_animation(clip_name):
					ap.play(clip_name, 0.0)
					ap.seek(wt, true)
					ap.pause()
				if sk != null:
					sk.force_update_all_bone_transforms()
				mc.call("step_fur_physics_deterministic", 1.0 / 60.0)
				_step_seated_rider_aero(mc, 1.0 / 60.0)
				await process_frame

			var out_frames_dir: String = abs_out_dir.path_join("video_frames").path_join("%s_%s_quad" % [mid, tag])
			DirAccess.make_dir_recursive_absolute(out_frames_dir)
			for fi: int in range(total_frames):
				var t_sec: float = float(fi) / 60.0
				var sample_t: float = fposmod(t_sec, anim_len)

				if is_jump_case:
					# Trigger two heroic leaps (first at 0.30s, second with 14 m/s cross-headwind at 1.65s!)
					if fi == 18:
						mc.call("set_wind_vector", 4.0, 10.0, 0.0)
						mc.call("trigger_jump_billow")
					elif fi == 99:
						mc.call("set_wind_vector", 14.5, 22.0, 4.0)
						mc.call("trigger_jump_billow")
				else:
					# Progressive Wind & Gust Ramp:
					# 0.00-0.40s: Calm (0 m/s) -> 0.40-1.25s: Strong Front-Cross Gale (17.5 m/s, +28 deg)
					# -> 1.25-2.35s: Royal Storm + Sweeping Cross-Headwind Gusts (26.5 m/s, +28 -> -34 deg + 2.5x Gusts!) -> 2.35-3.00s: Damped Settle to Calm (0 m/s)
					if fi < 24:
						mc.call("set_wind_vector", 0.0, 0.0, 0.0)
					elif fi < 75:
						var u1: float = float(fi - 24) / 51.0
						mc.call("set_wind_vector", lerpf(3.0, 17.5, minf(1.0, u1 * 1.6)), 26.0, 5.0)
						if fi == 32:
							mc.call("trigger_wind_gust", 1.6)
					elif fi < 141:
						var h_sweep: float = lerpf(26.0, -34.0, float(fi - 75) / 66.0)
						mc.call("set_wind_vector", 26.5, h_sweep, 8.0)
						if fi == 76 or fi == 108:
							mc.call("trigger_wind_gust", 2.5)
					else:
						var u3: float = float(fi - 141) / 39.0
						mc.call("set_wind_vector", lerpf(13.0, 0.0, minf(1.0, u3 * 1.5)), 0.0, 0.0)

				if ap != null and ap.has_animation(clip_name):
					ap.play(clip_name, 0.0)
					ap.seek(sample_t, true)
					ap.pause()
				if sk != null:
					sk.force_update_all_bone_transforms()
				mc.call("step_fur_physics_deterministic", 1.0 / 60.0)
				_step_seated_rider_aero(mc, 1.0 / 60.0)
				var rider_c: Node = mc.call("get_rider_character") as Node if mc.has_method("get_rider_character") else null

				var quad_img: Image = Image.create(1920, 1080, false, Image.FORMAT_RGBA8)
				# TL (0,0): Bare Mount Left Profile (stationary anchor at 270 deg; rider & reins hidden)
				if rider_c is Node3D:
					(rider_c as Node3D).visible = false
				mc.call("refresh_mounted_rider_and_reins")
				cam.global_transform = xform_tl_fp
				cam.fov = float(lock_tl["fov"])
				if key_light_fp != null:
					key_light_fp.rotation_degrees = base_key_rot_fp
					if mc.has_method("set_sun_direction"):
						mc.call("set_sun_direction", -key_light_fp.global_transform.basis.z)
				if backdrop != null:
					backdrop.update_camera_framing(cam, float(lock_tl["dist"]), float(lock_tl["center_y"]), 145.0)
				_blit_quad_cell(quad_img, await _grab_subvp_frame(vp), 0, 0)

				# TR (1,0): Bare Mount Front 3/4 (orbit camera +118 deg around stationary mount)
				cam.global_transform = xform_tr_fp
				cam.fov = float(lock_tr["fov"])
				if key_light_fp != null:
					key_light_fp.rotation_degrees = Vector3(base_key_rot_fp.x, base_key_rot_fp.y + (270.0 - 152.0), base_key_rot_fp.z)
					if mc.has_method("set_sun_direction"):
						mc.call("set_sun_direction", -key_light_fp.global_transform.basis.z)
				if backdrop != null:
					backdrop.update_camera_framing(cam, float(lock_tr["dist"]), float(lock_tr["center_y"]), 145.0)
				_blit_quad_cell(quad_img, await _grab_subvp_frame(vp), 1, 0)

				# BL (0,1): Tight Close-Up Head, Crown, Cheek/Shoulder Ruffs & Brisket Fur Macro
				var bl_xf: Transform3D = xform_bl_fp
				var bl_cy: float = float(lock_bl["center_y"])
				if is_jump_case:
					var cur_neck_y: float = 0.5 * (_bone_world_pos(mc, "Head", Vector3(0.0, base_neck_y0, 0.0)).y + _bone_world_pos(mc, "Chest", Vector3(0.0, base_neck_y0, 0.0)).y)
					var dy_track: float = cur_neck_y - base_neck_y0
					bl_xf.origin.y += dy_track
					bl_cy += dy_track
				cam.global_transform = bl_xf
				cam.fov = float(lock_bl["fov"])
				if key_light_fp != null:
					key_light_fp.rotation_degrees = Vector3(base_key_rot_fp.x, base_key_rot_fp.y + (270.0 - bl_yaw_deg), base_key_rot_fp.z)
					if mc.has_method("set_sun_direction"):
						mc.call("set_sun_direction", -key_light_fp.global_transform.basis.z)
				if backdrop != null:
					backdrop.update_camera_framing(cam, float(lock_bl["dist"]), bl_cy, 145.0)
				_blit_quad_cell(quad_img, await _grab_subvp_frame(vp), 0, 1)

				# BR (1,1): Full Combined Mount + Clothed Princess Rider + Live Reins Crown-to-Hoof Framing
				if rider_c is Node3D:
					(rider_c as Node3D).visible = true
				mc.call("refresh_mounted_rider_and_reins")
				cam.global_transform = xform_br_fp
				cam.fov = float(lock_br["fov"])
				if key_light_fp != null:
					key_light_fp.rotation_degrees = Vector3(base_key_rot_fp.x, base_key_rot_fp.y + (270.0 - 245.0), base_key_rot_fp.z)
					if mc.has_method("set_sun_direction"):
						mc.call("set_sun_direction", -key_light_fp.global_transform.basis.z)
				if backdrop != null:
					backdrop.update_camera_framing(cam, float(lock_br["dist"]), float(lock_br["center_y"]), 145.0)
				_blit_quad_cell(quad_img, await _grab_subvp_frame(vp), 1, 1)

				_draw_quad_dividers(quad_img)
				_save_frame(quad_img, out_frames_dir.path_join("frame_%04d.png" % fi))

			vp.queue_free()
			await process_frame
			var stem: String = abs_out_dir.path_join("%s_%s_quad_1080p60" % [mid, tag])
			_save_filmstrip_16f(out_frames_dir, total_frames, stem + "_filmstrip_16f.png", float(lock_tl["ground_y_frac"]) * 0.5, float(lock_tl["crown_y_frac"]) * 0.5)
			_encode_video_ffmpeg(out_frames_dir, stem + ".mp4")


func _prepare_seated_rider_deterministic(mc: Node3D) -> void:
	if mc == null or not mc.has_method("get_rider_character"):
		return
	var rider_c: Node = mc.call("get_rider_character") as Node
	if rider_c == null or not is_instance_valid(rider_c):
		return
	rider_c.set_process(false)
	var r_aero: Variant = rider_c.get("aero")
	if r_aero is Node:
		(r_aero as Node).set_process(false)
	if rider_c.has_method("get_hair_physics_modifiers"):
		var hmods: Array = rider_c.call("get_hair_physics_modifiers") as Array
		for hm: Variant in hmods:
			if hm is SkeletonModifier3D and "manual_step_mode" in hm:
				hm.set("manual_step_mode", true)


func _step_seated_rider_aero(mc: Node3D, dt: float) -> void:
	if mc == null or not mc.has_method("get_rider_character"):
		return
	var rider_c: Node = mc.call("get_rider_character") as Node
	if rider_c == null or not is_instance_valid(rider_c):
		return
	var r_aero: Variant = rider_c.get("aero")
	if r_aero is Node and (r_aero as Node).has_method("step_aerodynamics"):
		(r_aero as Node).call("step_aerodynamics", dt)
	if rider_c.has_method("get_hair_physics_modifiers"):
		var hmods: Array = rider_c.call("get_hair_physics_modifiers") as Array
		for hm: Variant in hmods:
			if hm is SkeletonModifier3D:
				var sm_h: SkeletonModifier3D = hm as SkeletonModifier3D
				if sm_h.active and sm_h.has_method("_step_hair_solver"):
					sm_h.call("_step_hair_solver", dt)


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


func _render_relief_test(abs_out_dir: String, brain_dir: String) -> void:
	# --mode=textures_showcase --relief-test : mount_horse default coat at texture_relief 0.0 / 0.35 / 0.70 (cols), two yaws (rows).
	# Isolates shader terminator grain / normal-map relief (0.0 = off) from baked-normal / AO banding.
	if not ResourceLoader.exists(MOUNTS_UI_SCENE_PATH):
		printerr("[render_relief_test] Missing %s" % MOUNTS_UI_SCENE_PATH)
		return
	var win: Window = get_root()
	win.size = Vector2i(1920, 1080)
	win.msaa_3d = Viewport.MSAA_4X
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var mc_packed: PackedScene = ResourceLoader.load(MOUNTS_UI_SCENE_PATH) as PackedScene
	var mc_node: Node3D = mc_packed.instantiate() as Node3D
	win.add_child(mc_node)
	for _f: int in range(6):
		await process_frame

	var reliefs: Array[float] = [0.0, 0.35, 0.70]
	var yaws: Array[float] = [236.0, 56.0]
	var panels: Array[Image] = []
	for yaw: float in yaws:
		for relief: float in reliefs:
			mc_node.call("select_domain", 0)
			mc_node.call("select_mount_by_id", &"mount_horse")
			mc_node.call("select_tab", 0)
			if mc_node.has_method("select_mount_section"):
				mc_node.call("select_mount_section", 1)
			mc_node.call("set_rider_preview", false)
			mc_node.call("set_camera_preset", "full")
			mc_node.call("set_gait_mode", 0)
			var cur_cfg: Variant = mc_node.get("_active_config")
			if cur_cfg is Dictionary:
				var d_cfg: Dictionary = cur_cfg as Dictionary
				d_cfg["texture_relief"] = relief
				d_cfg["pattern_style"] = 0
				d_cfg["pattern_intensity"] = 0.0
				if mc_node.has_method("_populate_active_content"):
					mc_node.call("_populate_active_content")
				if mc_node.has_method("_sync_ui_from_config"):
					mc_node.call("_sync_ui_from_config")
				if mc_node.has_method("_apply_mount_to_stage"):
					mc_node.call("_apply_mount_to_stage", false)
			_snap_mount_gait_immediate(_find_mount_character(mc_node), 0)
			mc_node.call("set_turntable_yaw", yaw)
			mc_node.call("apply_atmosphere_preset", "royal_rose_garden")
			mc_node.call("snap_camera_immediate")
			mc_node.call("hide_toast_immediate")
			for _f: int in range(12):
				await process_frame
			var raw_img: Image = win.get_texture().get_image()
			var scaled: Image = raw_img.duplicate() as Image
			scaled.resize(960, 540, Image.INTERPOLATE_LANCZOS)
			panels.append(scaled)
	mc_node.queue_free()
	await process_frame

	var out_p: String = abs_out_dir.path_join("m3_horse_relief_test_0.00_0.35_0.70.png")
	_save_contact_sheet(panels, 3, 2, out_p)
	print("[render_relief_test] Saved %s" % out_p)
	if not brain_dir.is_empty():
		var bp: String = brain_dir.path_join("m3_horse_relief_test_0.00_0.35_0.70.png")
		_save_contact_sheet(panels, 3, 2, bp)
		print("[render_relief_test] Saved %s" % bp)


func _render_textures_patterns_showcase(abs_out_dir: String, brain_dir: String) -> void:
	if not ResourceLoader.exists(MOUNTS_UI_SCENE_PATH):
		printerr("[render_textures_showcase] Missing %s" % MOUNTS_UI_SCENE_PATH)
		return
	var win: Window = get_root()
	win.size = Vector2i(1920, 1080)
	win.msaa_3d = Viewport.MSAA_4X
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	var mc_packed: PackedScene = ResourceLoader.load(MOUNTS_UI_SCENE_PATH) as PackedScene
	var mc_node: Node3D = mc_packed.instantiate() as Node3D
	win.add_child(mc_node)
	for _f: int in range(6):
		await process_frame

	var cases: Array[Dictionary] = [
		{
			"domain": 0, "id": &"mount_horse", "yaw": 236.0, "cam": "full", "gait": 0, "atmo": "royal_rose_garden",
			"cfg": {
				"surface_texture": 1, "texture_relief": 0.78, "pattern_style": 1, "pattern_intensity": 0.62, "pattern_scale": 1.05,
				"body_primary": Color(0.56, 0.24, 0.14), "body_secondary": Color(0.88, 0.74, 0.58),
				"muzzle_color": Color(0.24, 0.14, 0.12), "paw_tips_color": Color(0.95, 0.92, 0.86), "stocking_height": 0.52,
				"body_trim": Color(0.38, 0.16, 0.10), "pattern_color": Color(0.94, 0.86, 0.74), "show_tack": true,
			},
		},
		{
			"domain": 0, "id": &"mount_unicorn", "yaw": 238.0, "cam": "full", "gait": 1, "atmo": "sakura_promenade",
			"cfg": {
				"surface_texture": 2, "texture_relief": 0.72, "pattern_style": 3, "pattern_intensity": 0.56, "pattern_scale": 1.10,
				"body_primary": Color(0.95, 0.93, 0.98), "body_secondary": Color(0.99, 0.97, 1.0),
				"muzzle_color": Color(0.96, 0.82, 0.88), "paw_tips_color": Color(0.72, 0.64, 0.94), "stocking_height": 0.45,
				"body_trim": Color(0.84, 0.76, 0.96), "pattern_color": Color(0.78, 0.70, 0.96), "show_tack": true,
			},
		},
		{
			"domain": 0, "id": &"mount_lion", "yaw": 232.0, "cam": "full", "gait": 0, "atmo": "golden_sunset",
			"cfg": {
				"surface_texture": 2, "texture_relief": 0.85, "pattern_style": 7, "pattern_intensity": 0.52, "pattern_scale": 0.95,
				"body_primary": Color(0.86, 0.54, 0.22), "body_secondary": Color(0.97, 0.91, 0.78),
				"muzzle_color": Color(0.98, 0.93, 0.82), "paw_tips_color": Color(0.42, 0.22, 0.10), "stocking_height": 0.36,
				"body_trim": Color(0.58, 0.30, 0.10), "pattern_color": Color(0.44, 0.22, 0.08), "show_tack": true,
			},
		},
		{
			"domain": 1, "id": &"mount_alicorn", "yaw": 222.0, "cam": "wingspan", "gait": 1, "atmo": "moonlit_courtyard",
			"cfg": {
				"surface_texture": 1, "wing_surface_texture": 3, "texture_relief": 0.76,
				"pattern_style": 6, "pattern_intensity": 0.64, "pattern_scale": 1.0, "wing_pattern_enabled": true,
				"body_primary": Color(0.92, 0.90, 0.98), "body_secondary": Color(0.98, 0.97, 1.0),
				"muzzle_color": Color(0.86, 0.78, 0.95), "paw_tips_color": Color(0.96, 0.82, 0.42), "stocking_height": 0.48,
				"wing_primary": Color(0.94, 0.92, 0.99), "wing_secondary": Color(0.62, 0.54, 0.94), "wing_tips": Color(0.98, 0.84, 0.44),
				"pattern_color": Color(0.54, 0.42, 0.88), "show_tack": true,
			},
		},
		{
			"domain": 1, "id": &"mount_griffin", "yaw": 228.0, "cam": "wingspan", "gait": 0, "atmo": "meadowbrook_pavilion",
			"cfg": {
				"surface_texture": 2, "wing_surface_texture": 2, "texture_relief": 0.80,
				"pattern_style": 4, "pattern_intensity": 0.58, "pattern_scale": 0.95, "wing_pattern_enabled": true,
				"body_primary": Color(0.76, 0.48, 0.22), "body_secondary": Color(0.96, 0.92, 0.84),
				"muzzle_color": Color(0.96, 0.92, 0.84), "paw_tips_color": Color(0.28, 0.16, 0.10), "stocking_height": 0.42,
				"wing_primary": Color(0.82, 0.54, 0.24), "wing_secondary": Color(0.96, 0.92, 0.84), "wing_tips": Color(0.32, 0.18, 0.10),
				"pattern_color": Color(0.97, 0.94, 0.88), "show_tack": true,
			},
		},
		{
			"domain": 1, "id": &"mount_dragon", "yaw": 226.0, "cam": "wingspan", "gait": 0, "atmo": "twilight_cinema",
			"cfg": {
				"surface_texture": 5, "wing_surface_texture": 4, "texture_relief": 0.92,
				"pattern_style": 9, "pattern_intensity": 0.68, "pattern_scale": 1.08, "wing_pattern_enabled": true,
				"body_primary": Color(0.18, 0.22, 0.34), "body_secondary": Color(0.86, 0.72, 0.44),
				"muzzle_color": Color(0.28, 0.34, 0.50), "paw_tips_color": Color(0.92, 0.76, 0.34), "stocking_height": 0.40,
				"wing_primary": Color(0.20, 0.24, 0.38), "wing_secondary": Color(0.66, 0.18, 0.28), "wing_tips": Color(0.96, 0.78, 0.34),
				"pattern_color": Color(0.94, 0.76, 0.34), "show_tack": true,
			},
		},
	]

	var panels: Array[Image] = []
	for ci: int in range(cases.size()):
		var cs: Dictionary = cases[ci]
		mc_node.call("select_domain", int(cs["domain"]))
		mc_node.call("select_mount_by_id", cs["id"] as StringName)
		mc_node.call("select_tab", 0)
		if mc_node.has_method("select_mount_section"):
			mc_node.call("select_mount_section", 1)
		mc_node.call("set_rider_preview", false)
		mc_node.call("set_camera_preset", String(cs["cam"]))
		mc_node.call("set_gait_mode", int(cs["gait"]))
		var cur_cfg: Variant = mc_node.get("_active_config")
		if cur_cfg is Dictionary:
			var d_cfg: Dictionary = cur_cfg as Dictionary
			var ov: Dictionary = cs["cfg"] as Dictionary
			for k: Variant in ov.keys():
				d_cfg[k] = ov[k]
			if mc_node.has_method("_populate_active_content"):
				mc_node.call("_populate_active_content")
			if mc_node.has_method("_sync_ui_from_config"):
				mc_node.call("_sync_ui_from_config")
			if mc_node.has_method("_apply_mount_to_stage"):
				mc_node.call("_apply_mount_to_stage", false)
		_snap_mount_gait_immediate(_find_mount_character(mc_node), int(cs["gait"]))
		mc_node.call("set_turntable_yaw", float(cs["yaw"]))
		mc_node.call("apply_atmosphere_preset", String(cs["atmo"]))
		mc_node.call("snap_camera_immediate")
		mc_node.call("hide_toast_immediate")
		for _f: int in range(12):
			await process_frame
		var raw_img: Image = win.get_texture().get_image()
		if ci == 0 and not brain_dir.is_empty():
			raw_img.save_png(brain_dir.path_join("royal_stables_live_textures_patterns_ui.png"))
		var scaled: Image = raw_img.duplicate() as Image
		scaled.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		panels.append(scaled)

	mc_node.queue_free()
	await process_frame

	var out_p: String = abs_out_dir.path_join("m3_textures_patterns_zones_showcase.png")
	_save_contact_sheet(panels, 2, 3, out_p)
	print("[render_textures_showcase] Saved %s" % out_p)
	if not brain_dir.is_empty():
		var bp: String = brain_dir.path_join("m3_textures_patterns_zones_showcase.png")
		_save_contact_sheet(panels, 2, 3, bp)
		print("[render_textures_showcase] Saved %s" % bp)
