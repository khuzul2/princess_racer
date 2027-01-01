extends Node3D

const CHARACTER_CREATOR_SCENE: String = "res://scenes/ui/character_creator.tscn"
const MOUNTS_CONFIGURATOR_SCENE: String = "res://scenes/ui/mounts_configurator.tscn"
const CHARACTER_LIST_SCENE: String = "res://scenes/ui/character_list.tscn"
const PRINCES_AND_CRAFTS_SCENE: String = "res://scenes/ui/princes_and_crafts.tscn"
const CASTLE_SCREEN_SCENE: String = "res://scenes/ui/castle_screen.tscn"
const ROYAL_PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"
const PRINCESS_CHAR_SCENE: PackedScene = preload("res://scenes/entities/princess_character.tscn")
const UI_ART_DIR: String = "res://scenes/ui/art"
const FONT_SERIF_PATH: String = "res://scenes/ui/fonts/Cinzel-Bold.ttf"
const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"

# Canonical Style 1 — Refined Royal Glass palette tokens (1:1 with Royal Persona & Royal Stables)
const COL_GOLD_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD
const COL_GOLD_ACCENT: Color = RoyalAtelierThemeBuilder.GLASS_GOLD_LINE
const COL_IVORY_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN
const COL_MUTED_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED
const COL_LOCKED_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_LOCKED
const COL_TEXT_SHADOW: Color = Color(0.06, 0.02, 0.05, 0.82)

const BLADE_PRIMARY_H: int = 62
const BLADE_SYSTEM_H: int = 50
const BLADE_SLIDE_PX: float = 8.0
const TOAST_DURATION_SEC: float = 3.4

@onready var _world_env: WorldEnvironment = %WorldEnvironment
@onready var _key_light: DirectionalLight3D = %KeyLight
@onready var _rim_light: OmniLight3D = %StageRimGlow
@onready var _camera: Camera3D = %Camera3D
@onready var _courtyard: Node3D = %CourtyardArchitecture
@onready var _princess_anchor: Node3D = %PrincessStageAnchor
@onready var _ground_mount_anchor: Node3D = %PreferredGroundMountAnchor
@onready var _sky_mount_anchor: Node3D = %PreferredSkyMountAnchor
@onready var _princess_ring: MeshInstance3D = %PrincessMagicRing
@onready var _ground_ring: MeshInstance3D = %GroundMountRing
@onready var _sky_ring: MeshInstance3D = %SkyMountRing
@onready var _root_control: Control = %RootControl

var princess: PrincessCharacter = null
var profile: PrincessProfile = null

var _font_serif: Font = null
var _font_sans: Font = null
var _art_cache: Dictionary = {}

var _stage_backdrop: RoyalStageBackdrop = null
var _mood_index: int = 0
var _time_acc: float = 0.0
var _toast_timer: float = 0.0
var _ui_hidden: bool = false

var _is_orbiting: bool = false
var _princess_yaw_deg: float = 194.0
var _princess_yaw_target: float = 194.0
var _inner_rings: Array[MeshInstance3D] = []

var _vignette_rect: TextureRect = null
var _left_col: VBoxContainer = null
var _stage_bar_panel: PanelContainer = null
var _atmo_pill_btn: Button = null
var _gfx_bar_btn: Button = null
var _unhide_btn: Button = null
var _atmo_popover: PanelContainer = null
var _gfx_popover: PanelContainer = null
var _atmo_popover_btns: Array[Button] = []
var _gfx_popover_btns: Array[Button] = []

var _ground_pill: Button = null
var _sky_pill: Button = null

var _blade_buttons: Array[Button] = []
var _blade_panels: Array[Panel] = []
var _blade_icon_boxes: Array[Panel] = []
var _blade_titles: Array[Label] = []
var _blade_subs: Array[Label] = []
var _blade_icons: Array[TextureRect] = []
var _blade_chevrons: Array[Label] = []
var _blade_slides: PackedFloat32Array = PackedFloat32Array()

var _style_blade_idle: StyleBoxFlat = null
var _style_blade_active: StyleBoxFlat = null
var _style_blade_pressed: StyleBoxFlat = null
var _style_icon_idle: StyleBoxFlat = null
var _style_icon_active: StyleBoxFlat = null

var _btn_creator: Button = null
var _btn_mounts: Button = null
var _btn_race: Button = null
var _btn_solo_race: Button = null
var _btn_tailor_race: Button = null
var _btn_graphics: Button = null
var _btn_quit: Button = null
var _btn_princesses: Button = null
var _btn_princes_crafts: Button = null
var _btn_castle_preview: Button = null
var _princesses_sub_label: Label = null

var _settings_open: bool = false
var _settings_panel: RoyalSettingsPanel = null
var _gfx_style_popover_btns: Array[Button] = []

var _nameplate_panel: PanelContainer = null
var _nameplate_label: Label = null
var _nameplate_sub: Label = null
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _is_ready_complete: bool = false


func _ready() -> void:
	SoloRace.clear_pending_solo_race_launch()
	CastleNav.clear_return_hub()
	CastleNav.clear_pending_requests()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var loader: RoyalLoadingScreen = RoyalLoadingScreen.get_active(get_tree())
	var is_boot_loader: bool = false
	if loader == null and DisplayServer.get_name() != "headless" and get_tree().current_scene == self:
		# The root is still adding this scene: it takes no further child until the next frame.
		get_viewport().disable_3d = true # no flash of the unbuilt stage
		await get_tree().process_frame
		loader = RoyalLoadingScreen.attach_for_boot(get_tree(), "res://scenes/ui/main_menu.tscn", self)
		is_boot_loader = (loader != null)
	elif loader != null:
		loader.begin_scene_build(self)
	if is_boot_loader and loader != null:
		await loader.present_first_frame()

	if loader != null:
		loader.set_stage("Preparing royal courtyard...", 0.25, 0.35)
	_load_fonts()
	_init_blade_styles()
	_setup_courtyard_environment()
	_build_inner_pedestal_rings()
	if loader != null:
		loader.set_stage("Setting stage atmosphere...", 0.35, 0.48)
		if loader.should_yield():
			await loader.yield_frame()
	_setup_stage_backdrop()
	if loader != null:
		loader.set_stage("Summoning Royal Champion...", 0.48, 0.78)
		if loader.should_yield():
			await loader.yield_frame()
		await _spawn_princess(loader)
	else:
		_spawn_princess()
	if loader != null:
		loader.set_stage("Building menu interface...", 0.78, 0.90)
		if loader.should_yield():
			await loader.yield_frame()
	_build_hud()
	if loader != null:
		loader.set_stage("Applying lighting preset...", 0.90, 0.96)
		if loader.should_yield():
			await loader.yield_frame()

	var initial_atmo: String = "royal_rose_garden"
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null:
		var active_id: String = str(sm.get("active_atmosphere_id")).strip_edges()
		if not active_id.is_empty():
			initial_atmo = active_id
	elif profile != null and not profile.preferred_atmosphere_id.is_empty():
		initial_atmo = profile.preferred_atmosphere_id

	apply_atmosphere_preset(initial_atmo)
	_update_camera_framing()
	_refresh_mount_bay_labels()
	_update_mount_pill_positions()

	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null:
		if gm.has_signal("preset_changed"):
			gm.connect("preset_changed", _on_preset_changed)
		if gm.has_signal("graphics_settings_changed"):
			gm.connect("graphics_settings_changed", _update_graphics_button_text)
	_update_graphics_button_text()

	if _btn_creator != null:
		_btn_creator.grab_focus()
		_refresh_blade_visuals(true)

	_is_ready_complete = true
	if loader != null:
		loader.finish_scene_build(is_boot_loader)

	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	if user_args.has("--start-training"):
		print("[main_menu] CLI --start-training -> opening Royal Proving Grounds")
		if loader != null and is_instance_valid(loader) and RoyalLoadingScreen.is_active(get_tree()):
			await loader.finished
		call_deferred("_on_race_pressed")
		return
	if user_args.has("--start-mounts"):
		print("[main_menu] CLI --start-mounts -> opening Royal Stables Mounts Configurator")
		if loader != null and is_instance_valid(loader) and RoyalLoadingScreen.is_active(get_tree()):
			await loader.finished
		call_deferred("_on_mounts_pressed")
		return

	if user_args.has("--start-creator"):
		var wdb: Node = get_node_or_null("/root/WardrobeDB")
		var hair_count: int = (wdb.get("hair_modules") as Dictionary).size() if wdb != null else 0
		var garment_count: int = (wdb.get("garments") as Dictionary).size() if wdb != null else 0
		var mask_names: PackedStringArray = PackedStringArray([
			"tex_face_sdf.png", "tex_face_makeup_rgba.png", "tex_lip_detail_rgba.png",
			"tex_face_features_atlas.png", "tex_hair_strand_flow_rgba.png",
			"tex_body_zones_mask.png", "tex_body_skin_mask.png", "tex_body_clean_skin.png",
			"tex_under_tops_atlas.png", "tex_under_bottoms_atlas.png",
			"tex_iris_mask_rgba.png", "tex_brow_styles_rgba.png"
		])
		var masks_ok: int = 0
		for mn: String in mask_names:
			if ResourceLoader.exists("res://assets/characters/princess_base/masks/" + mn):
				masks_ok += 1
		var ui_kit_paths: PackedStringArray = PackedStringArray([
			"res://scenes/ui/art/panel_royal_frame.png",
			"res://scenes/ui/art/logo_winged_royal_crest.png",
			"res://scenes/ui/art/cards/eye_0.png",
			"res://scenes/ui/fonts/Cinzel-Bold.ttf"
		])
		var ui_ok: int = 0
		for up: String in ui_kit_paths:
			if ResourceLoader.exists(up):
				ui_ok += 1
		var stages_ok: int = 0
		for pr: Dictionary in RoyalStageBackdrop.WORLD_PRESETS:
			var spath: String = RoyalStageBackdrop.STAGES_ART_DIR.path_join(String(pr["bg"]))
			if ResourceLoader.exists(spath):
				stages_ok += 1
		print("[pck_smoke] WardrobeDB hair_modules=%d/42 garments_loaded=%d/107 masks_and_atlases=%d/12 ui_kit=%d/3 stages=%d/%d -> opening Character Creator" % [hair_count, garment_count, masks_ok, mini(ui_ok, 3), stages_ok, RoyalStageBackdrop.get_preset_count()])
		if loader != null and is_instance_valid(loader) and RoyalLoadingScreen.is_active(get_tree()):
			await loader.finished
		call_deferred("_on_creator_pressed")
		return

	if user_args.has("--quit"):
		if loader != null and is_instance_valid(loader) and RoyalLoadingScreen.is_active(get_tree()):
			await loader.finished
		call_deferred("_on_quit_pressed")


func _process(delta: float) -> void:
	if not _is_ready_complete:
		return
	_time_acc += delta
	_princess_yaw_deg = lerpf(_princess_yaw_deg, _princess_yaw_target, minf(1.0, delta * 9.0))
	if _princess_anchor != null:
		_princess_anchor.rotation_degrees.y = _princess_yaw_deg
	if _princess_ring != null:
		_princess_ring.rotation.y = _time_acc * 0.25
	if _ground_ring != null:
		_ground_ring.rotation.y = -_time_acc * 0.18
	if _sky_ring != null:
		_sky_ring.rotation.y = _time_acc * 0.22
	for i: int in range(_inner_rings.size()):
		var dir_sign: float = -1.0 if (i % 2 == 0) else 1.0
		_inner_rings[i].rotation.y = _time_acc * 0.34 * dir_sign

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_panel != null:
			_toast_panel.modulate.a = clampf(_toast_timer / 0.45, 0.0, 1.0)
			if _toast_timer <= 0.0:
				_toast_panel.visible = false

	_update_camera_framing()
	_update_mount_pill_positions()
	_animate_blade_slides(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_ready_complete:
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_F8 and _stage_backdrop != null:
			var mode_lbl: String = _stage_backdrop.cycle_backdrop_mode()
			_update_camera_framing()
			print("[MainMenu] Backdrop Mode (F8): %s" % mode_lbl)
			get_viewport().set_input_as_handled()
			return
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			if _ui_hidden:
				_set_ui_hidden(false)
				get_viewport().set_input_as_handled()
				return
			if _has_open_popover():
				_close_popovers()
				get_viewport().set_input_as_handled()
				return
			if _settings_open:
				set_settings_open(false)
				get_viewport().set_input_as_handled()
				return
			set_settings_open(true, 0)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var vp_w: float = get_viewport().get_visible_rect().size.x
			var stage_x_start: float = vp_w * (0.395 if _settings_open else 0.34)
			if mb.pressed and mb.position.x >= stage_x_start:
				if _has_open_popover():
					_close_popovers()
				if _settings_panel != null and _settings_panel.has_open_dropdown():
					_settings_panel.close_dropdown()
				_is_orbiting = true
			elif not mb.pressed:
				_is_orbiting = false
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _is_orbiting:
			_princess_yaw_target += mm.relative.x * 0.45
			_princess_yaw_deg = _princess_yaw_target
			if _princess_anchor != null:
				_princess_anchor.rotation_degrees.y = _princess_yaw_deg
			_sync_sun_to_princess()


func _load_fonts() -> void:
	if ResourceLoader.exists(FONT_SERIF_PATH):
		_font_serif = ResourceLoader.load(FONT_SERIF_PATH) as Font
	if ResourceLoader.exists(FONT_SANS_PATH):
		_font_sans = ResourceLoader.load(FONT_SANS_PATH) as Font


func _art(fname: String) -> Texture2D:
	if _art_cache.has(fname):
		return _art_cache[fname] as Texture2D
	var path: String = UI_ART_DIR.path_join(fname)
	var tex: Texture2D = ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null
	_art_cache[fname] = tex
	return tex


func _init_blade_styles() -> void:
	_style_blade_idle = StyleBoxFlat.new()
	_style_blade_idle.bg_color = RoyalAtelierThemeBuilder.GLASS_CARD_BG
	_style_blade_idle.border_color = RoyalAtelierThemeBuilder.GLASS_CARD_BORDER
	_style_blade_idle.set_border_width_all(1)
	_style_blade_idle.border_width_left = 2
	_style_blade_idle.set_corner_radius_all(10)

	_style_blade_active = StyleBoxFlat.new()
	_style_blade_active.bg_color = Color(0.44, 0.13, 0.25, 0.90)
	_style_blade_active.border_color = RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BORDER
	_style_blade_active.set_border_width_all(1)
	_style_blade_active.border_width_left = 4
	_style_blade_active.set_corner_radius_all(10)
	_style_blade_active.shadow_color = Color(0.03, 0.01, 0.05, 0.36)
	_style_blade_active.shadow_size = 6
	_style_blade_active.shadow_offset = Vector2(0, 2)

	_style_blade_pressed = StyleBoxFlat.new()
	_style_blade_pressed.bg_color = Color(0.33, 0.10, 0.20, 0.94)
	_style_blade_pressed.border_color = RoyalAtelierThemeBuilder.GLASS_GOLD_LINE
	_style_blade_pressed.set_border_width_all(1)
	_style_blade_pressed.border_width_left = 4
	_style_blade_pressed.set_corner_radius_all(10)

	_style_icon_idle = RoyalAtelierThemeBuilder.make_glass_box(
		Color(0.22, 0.15, 0.26, 0.84),
		RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
		1,
		8,
		0.0,
		0.0
	)
	_style_icon_active = RoyalAtelierThemeBuilder.make_glass_box(
		Color(0.60, 0.18, 0.31, 0.92),
		RoyalAtelierThemeBuilder.GLASS_GOLD_LINE,
		1,
		8,
		0.0,
		0.0
	)


# =============================================================================
# Hybrid 2.5D/3D Stage Environment & Courtyard Pedestals
# =============================================================================
func _setup_courtyard_environment() -> void:
	var env: Environment = Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.98
	env.tonemap_white = 6.0

	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.14, 0.09, 0.16, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.96, 0.90, 0.90, 1.0)
	env.ambient_light_energy = 0.09

	env.glow_enabled = true
	env.glow_intensity = 0.24
	env.glow_strength = 0.70
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.42
	env.fog_enabled = false

	_world_env.environment = env


func _setup_stage_backdrop() -> void:
	_stage_backdrop = RoyalStageBackdrop.new()
	_stage_backdrop.name = "RoyalStageBackdrop"
	add_child(_stage_backdrop)
	_stage_backdrop.configure_stage(
		0.0,
		Vector2(0.0, -0.35),
		Vector3(0.0, 0.55, 0.80),
		Vector3(-1.24, -1.25, 0.96),
		Vector3(1.28, -1.42, 1.02)
	)
	if _camera != null:
		_stage_backdrop.attach_screen_crease_pass(_camera)


func _build_inner_pedestal_rings() -> void:
	if _courtyard == null:
		return
	_inner_rings.clear()
	var ring_specs: Array[Dictionary] = [
		{"pos": Vector3(0.0, 0.088, 0.55), "r_in": 0.44, "r_out": 0.48, "col": Color(1.0, 0.84, 0.46, 1.0), "e": 1.65},
		{"pos": Vector3(-1.24, 0.066, -1.25), "r_in": 0.58, "r_out": 0.63, "col": Color(1.0, 0.72, 0.26, 1.0), "e": 1.55},
		{"pos": Vector3(1.28, 0.226, -1.42), "r_in": 0.60, "r_out": 0.66, "col": Color(0.42, 0.86, 1.0, 1.0), "e": 1.75},
	]
	for rs: Dictionary in ring_specs:
		var tm: TorusMesh = TorusMesh.new()
		tm.inner_radius = float(rs["r_in"])
		tm.outer_radius = float(rs["r_out"])
		tm.rings = 40
		tm.ring_segments = 12
		var rm: StandardMaterial3D = StandardMaterial3D.new()
		var rc: Color = rs["col"] as Color
		rm.albedo_color = rc
		rm.emission_enabled = true
		rm.emission = rc
		rm.emission_energy_multiplier = float(rs["e"])
		rm.roughness = 0.22
		var ri: MeshInstance3D = MeshInstance3D.new()
		ri.mesh = tm
		ri.material_override = rm
		ri.position = rs["pos"] as Vector3
		_courtyard.add_child(ri)
		_inner_rings.append(ri)


func _spawn_princess(loader: RoyalLoadingScreen = null) -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	var has_save: bool = false
	if sm != null and sm.has_method("has_saved_profile"):
		has_save = bool(sm.call("has_saved_profile"))
	if has_save and sm != null and sm.has_method("load_profile"):
		profile = sm.call("load_profile") as PrincessProfile
	else:
		profile = PrincessProfile.new()
		# Vibrant Royal Crimson & Gold first-boot showcase attire (never overwrites saved user profiles)
		profile.under_top_style = 2
		profile.under_bottom_style = 0
		profile.under_top_primary = Color(0.74, 0.14, 0.26, 1.0)
		profile.under_top_trim = Color(0.94, 0.78, 0.36, 1.0)
		profile.under_bottom_primary = Color(0.74, 0.14, 0.26, 1.0)
		profile.under_bottom_trim = Color(0.94, 0.78, 0.36, 1.0)
	if profile == null:
		profile = PrincessProfile.new()

	princess = PRINCESS_CHAR_SCENE.instantiate() as PrincessCharacter
	_princess_anchor.add_child(princess)
	_princess_anchor.rotation_degrees = Vector3(0.0, _princess_yaw_deg, 0.0)
	princess.ensure_initialized()
	if loader != null:
		loader.set_stage_fraction(0.45)
		if loader.should_yield():
			await loader.yield_frame()
	princess.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
	princess.living_face.smiles_at_camera = true
	princess.apply_profile(profile, true)
	_sync_sun_to_princess()


func _sync_sun_to_princess() -> void:
	if princess != null and _key_light != null:
		princess.set_sun_direction(-_key_light.global_transform.basis.z)


func _update_camera_framing() -> void:
	if _camera == null:
		return
	var target: Vector3 = Vector3(0.0, 0.94, 0.55)
	var cam_pos: Vector3 = Vector3(0.0, 1.26, 4.72)
	_camera.global_position = cam_pos
	_camera.look_at(target, Vector3.UP)

	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = vp_sz.x / maxf(1.0, vp_sz.y)
	var dist: float = cam_pos.distance_to(target)
	var half_h: float = dist * tan(deg_to_rad(_camera.fov * 0.5))
	var half_w: float = half_h * aspect
	var left_frac: float = 0.385 if _settings_open else 0.335
	_camera.h_offset = 0.0 if _ui_hidden else (-half_w * left_frac)

	if _stage_backdrop != null:
		var face_excl: Vector4 = princess.get_face_crease_exclusion_sphere() if (princess != null and princess.has_method("get_face_crease_exclusion_sphere")) else Vector4(0.0, -99.0, 0.0, 0.0)
		_stage_backdrop.update_camera_framing(_camera, dist, target.y, _princess_yaw_deg, face_excl)


func _apply_mood_by_index(idx: int) -> void:
	var count: int = RoyalStageBackdrop.get_preset_count()
	_mood_index = posmod(idx, count)
	var preset: Dictionary = RoyalStageBackdrop.get_preset_by_index(_mood_index)
	var world_id: String = String(preset["id"])
	if _stage_backdrop != null:
		preset = _stage_backdrop.apply_world(world_id, _world_env, _key_light, _rim_light, princess)
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("set_active_atmosphere_id"):
		sm.call("set_active_atmosphere_id", world_id)
	if profile != null:
		profile.preferred_atmosphere_id = world_id
	var short_lbl: String = String(preset.get("short_label", preset.get("label", "Rose Garden")))
	if _atmo_pill_btn != null:
		_atmo_pill_btn.text = "World: %s ▾" % short_lbl
	_refresh_atmo_popover_styles()
	_update_nameplate_text()


func _make_left_vignette_tex() -> GradientTexture2D:
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.22, 0.42, 1.0])
	grad.colors = PackedColorArray([
		Color(0.06, 0.03, 0.09, 0.72),
		Color(0.08, 0.04, 0.11, 0.44),
		Color(0.08, 0.04, 0.11, 0.0),
		Color(0.08, 0.04, 0.11, 0.0),
	])
	var gt: GradientTexture2D = GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 512
	gt.height = 16
	gt.fill_from = Vector2(0.0, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	return gt


# =============================================================================
# Style 1 — Refined Royal Glass Main Menu HUD
# =============================================================================
func _build_hud() -> void:
	for ch: Node in _root_control.get_children():
		_root_control.remove_child(ch)
		ch.queue_free()

	_blade_buttons.clear()
	_blade_panels.clear()
	_blade_icon_boxes.clear()
	_blade_titles.clear()
	_blade_subs.clear()
	_blade_icons.clear()
	_blade_chevrons.clear()
	_blade_slides = PackedFloat32Array()
	_atmo_popover_btns.clear()
	_gfx_popover_btns.clear()
	_gfx_style_popover_btns.clear()
	_settings_open = false
	_settings_panel = null

	# 1. Soft atmospheric left vignette for crisp crest contrast over bright sunlit stages
	_vignette_rect = TextureRect.new()
	_vignette_rect.texture = _make_left_vignette_tex()
	_vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(_vignette_rect)

	# 2. Left 33.5% Refined Royal Glass Navigation Column (aligned 1:1 with Royal Persona & Royal Stables)
	_left_col = VBoxContainer.new()
	_left_col.anchor_left = 0.0
	_left_col.anchor_top = 0.0
	_left_col.anchor_right = 0.335
	_left_col.anchor_bottom = 1.0
	_left_col.offset_left = 26.0
	_left_col.offset_top = 18.0
	_left_col.offset_right = 0.0
	_left_col.offset_bottom = -18.0
	_left_col.add_theme_constant_override("separation", 10)
	_left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(_left_col)

	var logo_rect: TextureRect = TextureRect.new()
	logo_rect.texture = _art("logo_winged_royal_crest.png")
	logo_rect.custom_minimum_size = Vector2(0, 206)
	logo_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_col.add_child(logo_rect)

	var menu_card: PanelContainer = PanelContainer.new()
	menu_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_card.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(16.0, 16.0, false))
	_left_col.add_child(menu_card)

	var card_vb: VBoxContainer = VBoxContainer.new()
	card_vb.add_theme_constant_override("separation", 9)
	menu_card.add_child(card_vb)

	card_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Royal Courtyard", _font_sans, "Tournament Edition"))
	card_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	_btn_castle_preview = Button.new()
	_btn_castle_preview.name = "MyCastlePreviewBtn"
	_btn_castle_preview.text = "My Castle (preview)"
	_btn_castle_preview.icon = _art("icon_menu_crown.png")
	_btn_castle_preview.expand_icon = true
	_btn_castle_preview.add_theme_constant_override("icon_max_width", 20)
	_btn_castle_preview.add_theme_constant_override("h_separation", 8)
	_btn_castle_preview.custom_minimum_size = Vector2(0, 38)
	_btn_castle_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_castle_preview.focus_mode = Control.FOCUS_ALL
	_btn_castle_preview.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_btn_castle_preview, _font_sans, 13)
	_btn_castle_preview.pressed.connect(_on_castle_preview_pressed)
	card_vb.add_child(_btn_castle_preview)

	var roster_slot: VBoxContainer = VBoxContainer.new()
	roster_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vb.add_child(roster_slot)

	var primary_stack: VBoxContainer = VBoxContainer.new()
	primary_stack.add_theme_constant_override("separation", 8)
	primary_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vb.add_child(primary_stack)

	# Keep button indices 0..4 stable for automated capture & focus tests
	_btn_creator = _add_glass_blade(
		primary_stack,
		"Royal Persona",
		"Princess, Hair & 107-Piece Wardrobe",
		"icon_menu_crown.png",
		BLADE_PRIMARY_H,
		"",
		_on_creator_pressed
	)
	_btn_mounts = _add_glass_blade(
		primary_stack,
		"Royal Stables",
		"Terrestrial & Flying Mounts",
		"icon_menu_steed.png",
		BLADE_PRIMARY_H,
		"",
		_on_mounts_pressed
	)
	_btn_race = _add_glass_blade(
		primary_stack,
		"Royal Proving Grounds",
		"Free Ride, Sky Flight & Track Feel Lab",
		"icon_menu_wing.png",
		BLADE_PRIMARY_H,
		"Play",
		_on_race_pressed
	)

	var solo_race_slot: VBoxContainer = VBoxContainer.new()
	solo_race_slot.add_theme_constant_override("separation", 8)
	solo_race_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	primary_stack.add_child(solo_race_slot)

	var progression_slot: VBoxContainer = VBoxContainer.new()
	progression_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vb.add_child(progression_slot)

	card_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	var sys_stack: VBoxContainer = VBoxContainer.new()
	sys_stack.add_theme_constant_override("separation", 7)
	sys_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vb.add_child(sys_stack)

	_btn_graphics = _add_glass_blade(
		sys_stack,
		"Settings",
		"Graphics, Anime Style, Display & Controls",
		"icon_menu_sparkle.png",
		BLADE_SYSTEM_H,
		"",
		_on_graphics_pressed
	)
	_btn_quit = _add_glass_blade(
		sys_stack,
		"Quit Game",
		"Exit to Desktop",
		"icon_menu_close.png",
		BLADE_SYSTEM_H,
		"",
		_on_quit_pressed
	)
	_btn_princesses = _add_glass_blade(
		roster_slot,
		"Princesses",
		"Playing as Princess Aurelia",
		"icon_menu_crown.png",
		BLADE_SYSTEM_H,
		"Switch",
		_on_princesses_pressed
	)
	_princesses_sub_label = _blade_subs[_blade_subs.size() - 1]
	_btn_princes_crafts = _add_glass_blade(
		progression_slot,
		"Princes & Crafts",
		"Royal Ribbons, Craft Levels & Princes",
		"icon_menu_crown.png",
		BLADE_SYSTEM_H,
		"",
		_on_princes_crafts_pressed
	)
	_btn_solo_race = _add_glass_blade(
		solo_race_slot,
		"Solo Race",
		"1-Lap Ground Time Trial  •  Earn Royal Ribbons",
		"icon_menu_steed.png",
		BLADE_PRIMARY_H,
		"Race",
		_on_solo_race_pressed
	)
	_btn_tailor_race = _add_glass_blade(
		solo_race_slot,
		"Tailor Race",
		"4-Racer Lap  •  Win 1st for the Tailor Prince",
		"icon_menu_steed.png",
		BLADE_PRIMARY_H,
		"Race",
		_on_tailor_race_pressed
	)
	_setup_focus_chain()

	card_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	var footer_vb: VBoxContainer = VBoxContainer.new()
	footer_vb.add_theme_constant_override("separation", 2)
	footer_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vb.add_child(footer_vb)

	var hint_lbl: Label = Label.new()
	hint_lbl.text = "Drag right stage to orbit  •  Click mount bays to open Stables"
	_apply_sans(hint_lbl, 11, COL_MUTED_TEXT)
	footer_vb.add_child(hint_lbl)

	var engine_lbl: Label = Label.new()
	engine_lbl.text = "Godot 4.7 Forward+ AgX  •  Jolt Physics 3D"
	_apply_sans(engine_lbl, 10, COL_LOCKED_TEXT)
	footer_vb.add_child(engine_lbl)

	var spacer_bot: Control = Control.new()
	spacer_bot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_col.add_child(spacer_bot)

	# 3. Single-Row Quiet Top-Right Stage Bar (1:1 with Royal Persona & Royal Stables)
	_build_quiet_stage_bar()

	# 4. Flanking Courtyard Companion Mount Bay Glass Badges
	_ground_pill = _make_mount_bay_pill(
		"Ground Steed  •  Royal Courser",
		"icon_menu_steed.png",
		_on_mounts_pressed
	)
	_root_control.add_child(_ground_pill)

	_sky_pill = _make_mount_bay_pill(
		"Sky-Wing  •  Celestial Pegasus",
		"icon_menu_wing.png",
		_on_sky_bay_pressed
	)
	_root_control.add_child(_sky_pill)

	# 5. Bottom-Center Glass Nameplate Capsule & Auto-Fading Floating Toast (1:1 with Configurators)
	_nameplate_panel = PanelContainer.new()
	_nameplate_panel.anchor_left = 0.667
	_nameplate_panel.anchor_top = 1.0
	_nameplate_panel.anchor_right = 0.667
	_nameplate_panel.anchor_bottom = 1.0
	_nameplate_panel.offset_left = -180.0
	_nameplate_panel.offset_top = -68.0
	_nameplate_panel.offset_right = 180.0
	_nameplate_panel.offset_bottom = -18.0
	_nameplate_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nameplate_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 11, 16.0, 6.0, 8)
	)
	_root_control.add_child(_nameplate_panel)

	var np_vb: VBoxContainer = VBoxContainer.new()
	np_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	np_vb.add_theme_constant_override("separation", 1)
	_nameplate_panel.add_child(np_vb)

	_nameplate_label = Label.new()
	_nameplate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(_nameplate_label, 16, COL_GOLD_TEXT)
	np_vb.add_child(_nameplate_label)

	_nameplate_sub = Label.new()
	_nameplate_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_nameplate_sub, 11, COL_MUTED_TEXT)
	np_vb.add_child(_nameplate_sub)
	_update_nameplate_text()

	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.667
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_right = 0.667
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -235.0
	_toast_panel.offset_top = -106.0
	_toast_panel.offset_right = 235.0
	_toast_panel.offset_bottom = -74.0
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_DRAWER_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 14.0, 4.0, 6)
	)
	_toast_panel.visible = false
	_root_control.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_sans(_toast_label, 12, COL_GOLD_TEXT)
	_toast_panel.add_child(_toast_label)

	# 6. Floating Show UI Pill (visible only when UI is hidden) & Stage Popovers
	_unhide_btn = Button.new()
	_unhide_btn.text = "Show UI"
	_unhide_btn.anchor_left = 1.0
	_unhide_btn.anchor_top = 0.0
	_unhide_btn.anchor_right = 1.0
	_unhide_btn.anchor_bottom = 0.0
	_unhide_btn.offset_left = -124.0
	_unhide_btn.offset_top = 16.0
	_unhide_btn.offset_right = -24.0
	_unhide_btn.offset_bottom = 54.0
	_unhide_btn.visible = false
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_unhide_btn, false, _font_sans, 12)
	_unhide_btn.add_theme_stylebox_override(
		"normal",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 9, 14.0, 5.0, 6)
	)
	_unhide_btn.pressed.connect(_on_show_ui_pressed)
	_root_control.add_child(_unhide_btn)

	_build_stage_popovers()

	# 7. Option A Stage-First Left Glass Settings View (swaps cleanly with _left_col)
	_settings_panel = RoyalSettingsPanel.new()
	_settings_panel.name = "RoyalSettingsPanel"
	_settings_panel.visible = false
	_root_control.add_child(_settings_panel)
	_settings_panel.setup_full_option_a(_font_serif, _font_sans)
	_settings_panel.back_requested.connect(func() -> void: set_settings_open(false))
	_settings_panel.toast_requested.connect(_show_toast)


func _build_quiet_stage_bar() -> void:
	_stage_bar_panel = PanelContainer.new()
	_stage_bar_panel.anchor_left = 1.0
	_stage_bar_panel.anchor_top = 0.0
	_stage_bar_panel.anchor_right = 1.0
	_stage_bar_panel.anchor_bottom = 0.0
	_stage_bar_panel.offset_top = 16.0
	_stage_bar_panel.offset_right = -24.0
	_stage_bar_panel.offset_bottom = 54.0
	_stage_bar_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_stage_bar_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 8.0, 4.0, 6)
	)
	_root_control.add_child(_stage_bar_panel)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	_stage_bar_panel.add_child(hb)

	_atmo_pill_btn = Button.new()
	_atmo_pill_btn.text = "World: Rose Garden ▾"
	_atmo_pill_btn.custom_minimum_size = Vector2(154, 28)
	_atmo_pill_btn.tooltip_text = "Select Royal World & Lighting Atmosphere"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_atmo_pill_btn, false, _font_sans, 12, true)
	_atmo_pill_btn.pressed.connect(_on_toggle_atmo_popover)
	hb.add_child(_atmo_pill_btn)

	hb.add_child(_make_v_divider())

	_gfx_bar_btn = Button.new()
	_gfx_bar_btn.text = "Graphics: High ▾"
	_gfx_bar_btn.custom_minimum_size = Vector2(124, 28)
	_gfx_bar_btn.tooltip_text = "Select Render Quality Preset"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_gfx_bar_btn, false, _font_sans, 12, true)
	_gfx_bar_btn.pressed.connect(_on_toggle_gfx_popover)
	hb.add_child(_gfx_bar_btn)

	hb.add_child(_make_v_divider())

	var hide_btn: Button = Button.new()
	hide_btn.text = "Hide"
	hide_btn.custom_minimum_size = Vector2(52, 28)
	hide_btn.tooltip_text = "Hide UI Chrome (Esc to restore)"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(hide_btn, false, _font_sans, 12, true)
	hide_btn.pressed.connect(_on_hide_ui_pressed)
	hb.add_child(hide_btn)


func _build_stage_popovers() -> void:
	_atmo_popover = PanelContainer.new()
	_atmo_popover.anchor_left = 1.0
	_atmo_popover.anchor_top = 0.0
	_atmo_popover.anchor_right = 1.0
	_atmo_popover.anchor_bottom = 0.0
	_atmo_popover.offset_left = -384.0
	_atmo_popover.offset_top = 60.0
	_atmo_popover.offset_right = -164.0
	_atmo_popover.visible = false
	_atmo_popover.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 10.0, 10.0, 12)
	)
	_root_control.add_child(_atmo_popover)

	var avb: VBoxContainer = VBoxContainer.new()
	avb.add_theme_constant_override("separation", 4)
	_atmo_popover.add_child(avb)
	avb.add_child(RoyalAtelierThemeBuilder.make_section_header("Royal World Stage", _font_sans))

	for i: int in range(RoyalStageBackdrop.get_preset_count()):
		var pr: Dictionary = RoyalStageBackdrop.get_preset_by_index(i)
		var b: Button = Button.new()
		b.text = String(pr.get("label", "World"))
		b.custom_minimum_size = Vector2(198, 28)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		RoyalAtelierThemeBuilder.apply_glass_pill_button(b, i == _mood_index, _font_sans, 12)
		var idx_cap: int = i
		b.pressed.connect(func() -> void: _on_select_world_from_popover(idx_cap))
		avb.add_child(b)
		_atmo_popover_btns.append(b)

	_gfx_popover = PanelContainer.new()
	_gfx_popover.anchor_left = 1.0
	_gfx_popover.anchor_top = 0.0
	_gfx_popover.anchor_right = 1.0
	_gfx_popover.anchor_bottom = 0.0
	_gfx_popover.offset_left = -238.0
	_gfx_popover.offset_top = 60.0
	_gfx_popover.offset_right = -24.0
	_gfx_popover.visible = false
	_gfx_popover.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 10.0, 10.0, 12)
	)
	_root_control.add_child(_gfx_popover)

	var gvb: VBoxContainer = VBoxContainer.new()
	gvb.add_theme_constant_override("separation", 4)
	_gfx_popover.add_child(gvb)
	gvb.add_child(RoyalAtelierThemeBuilder.make_section_header("Render Quality", _font_sans))

	var preset_labels: PackedStringArray = PackedStringArray([
		"Low (FXAA)",
		"Medium (MSAA 2x)",
		"High (MSAA 4x)",
		"Ultra (MSAA 4x + Glow)",
	])
	for p_idx: int in range(preset_labels.size()):
		var gb: Button = Button.new()
		gb.text = preset_labels[p_idx]
		gb.custom_minimum_size = Vector2(190, 28)
		gb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		RoyalAtelierThemeBuilder.apply_glass_pill_button(gb, p_idx == 2, _font_sans, 12)
		var pid: int = p_idx
		gb.pressed.connect(func() -> void: _on_select_gfx_from_popover(pid))
		gvb.add_child(gb)
		_gfx_popover_btns.append(gb)

	gvb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	gvb.add_child(RoyalAtelierThemeBuilder.make_section_header("Anime Shader Style", _font_sans))
	var style_names: PackedStringArray = PackedStringArray(["Royal Atelier", "90s Sakuga", "Modern", "Watercolor", "Dramatic"])
	for s_idx: int in range(style_names.size()):
		var sb: Button = Button.new()
		sb.text = style_names[s_idx]
		sb.custom_minimum_size = Vector2(190, 26)
		sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		RoyalAtelierThemeBuilder.apply_glass_pill_button(sb, s_idx == 0, _font_sans, 11)
		var sid: int = s_idx
		sb.pressed.connect(func() -> void: _on_select_style_from_popover(sid))
		gvb.add_child(sb)
		_gfx_style_popover_btns.append(sb)

	gvb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	var open_full_btn: Button = Button.new()
	open_full_btn.text = "Open Full Settings…"
	open_full_btn.custom_minimum_size = Vector2(190, 28)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(open_full_btn, _font_sans, 12)
	open_full_btn.pressed.connect(func() -> void:
		_close_popovers()
		set_settings_open(true)
	)
	gvb.add_child(open_full_btn)


func _make_v_divider() -> ColorRect:
	var cr: ColorRect = ColorRect.new()
	cr.color = RoyalAtelierThemeBuilder.GLASS_DIVIDER
	cr.custom_minimum_size = Vector2(1, 18)
	cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return cr


func _add_glass_blade(
	parent: VBoxContainer,
	title_text: String,
	sub_text: String,
	icon_name: String,
	blade_h: int,
	badge_text: String,
	callback: Callable
) -> Button:
	var holder: Control = Control.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.custom_minimum_size = Vector2(0, blade_h)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)

	var btn: Button = Button.new()
	btn.anchor_left = 0.0
	btn.anchor_top = 0.0
	btn.anchor_right = 1.0
	btn.anchor_bottom = 1.0
	btn.offset_left = 0.0
	btn.offset_top = 0.0
	btn.offset_right = -BLADE_SLIDE_PX
	btn.offset_bottom = 0.0
	btn.flat = true
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty_sb: StyleBoxEmpty = StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty_sb)
	btn.add_theme_stylebox_override("hover", empty_sb)
	btn.add_theme_stylebox_override("pressed", empty_sb)
	btn.add_theme_stylebox_override("focus", empty_sb)
	holder.add_child(btn)

	var bg_panel: Panel = Panel.new()
	bg_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_panel.add_theme_stylebox_override("panel", _style_blade_idle)
	btn.add_child(bg_panel)

	var row_margin: MarginContainer = MarginContainer.new()
	row_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	row_margin.add_theme_constant_override("margin_left", 14)
	row_margin.add_theme_constant_override("margin_right", 14)
	row_margin.add_theme_constant_override("margin_top", 6)
	row_margin.add_theme_constant_override("margin_bottom", 6)
	row_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(row_margin)

	var row_hb: HBoxContainer = HBoxContainer.new()
	row_hb.add_theme_constant_override("separation", 12)
	row_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	row_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_margin.add_child(row_hb)

	var icon_sz: float = 36.0 if blade_h >= BLADE_PRIMARY_H else 32.0
	var icon_box: Panel = Panel.new()
	icon_box.custom_minimum_size = Vector2(icon_sz, icon_sz)
	icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_theme_stylebox_override("panel", _style_icon_idle)
	row_hb.add_child(icon_box)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon_rect.offset_left = 6.0
	icon_rect.offset_top = 6.0
	icon_rect.offset_right = -6.0
	icon_rect.offset_bottom = -6.0
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture = _art(icon_name)
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_child(icon_rect)

	var text_vb: VBoxContainer = VBoxContainer.new()
	text_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	text_vb.add_theme_constant_override("separation", 1)
	text_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_hb.add_child(text_vb)

	var title_lbl: Label = Label.new()
	title_lbl.text = title_text
	_apply_serif(title_lbl, 16 if blade_h >= BLADE_PRIMARY_H else 14, COL_IVORY_TEXT)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_vb.add_child(title_lbl)

	var sub_lbl: Label = Label.new()
	sub_lbl.text = sub_text
	_apply_sans(sub_lbl, 11, COL_MUTED_TEXT)
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_vb.add_child(sub_lbl)

	if not badge_text.is_empty():
		var badge_pc: PanelContainer = PanelContainer.new()
		badge_pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge_pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_pc.add_theme_stylebox_override(
			"panel",
			RoyalAtelierThemeBuilder.make_glass_box(
				Color(0.14, 0.10, 0.18, 0.86),
				RoyalAtelierThemeBuilder.GLASS_DIVIDER,
				1,
				6,
				8.0,
				2.0
			)
		)
		row_hb.add_child(badge_pc)
		var b_lbl: Label = Label.new()
		b_lbl.text = badge_text
		_apply_sans(b_lbl, 10, COL_LOCKED_TEXT)
		b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_pc.add_child(b_lbl)

	var chev_lbl: Label = Label.new()
	chev_lbl.text = "›"
	chev_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_apply_sans(chev_lbl, 18, COL_MUTED_TEXT)
	chev_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_hb.add_child(chev_lbl)

	btn.pressed.connect(callback)
	btn.mouse_entered.connect(func() -> void: _refresh_blade_visuals(false))
	btn.mouse_exited.connect(func() -> void: _refresh_blade_visuals(false))
	btn.focus_entered.connect(func() -> void: _refresh_blade_visuals(false))
	btn.focus_exited.connect(func() -> void: _refresh_blade_visuals(false))
	btn.button_down.connect(func() -> void: _refresh_blade_visuals(false))
	btn.button_up.connect(func() -> void: _refresh_blade_visuals(false))

	_blade_buttons.append(btn)
	_blade_panels.append(bg_panel)
	_blade_icon_boxes.append(icon_box)
	_blade_titles.append(title_lbl)
	_blade_subs.append(sub_lbl)
	_blade_icons.append(icon_rect)
	_blade_chevrons.append(chev_lbl)
	_blade_slides.append(0.0)
	return btn


func _make_mount_bay_pill(text_str: String, icon_name: String, cb: Callable) -> Button:
	var btn: Button = Button.new()
	btn.custom_minimum_size = Vector2(246.0, 38.0)
	btn.text = text_str
	btn.icon = _art(icon_name)
	btn.expand_icon = true
	btn.add_theme_constant_override("icon_max_width", 20)
	btn.add_theme_constant_override("h_separation", 8)
	btn.tooltip_text = "Open Royal Stables Mounts Configurator"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(btn, false, _font_sans, 12)
	btn.add_theme_stylebox_override(
		"normal",
		RoyalAtelierThemeBuilder.make_glass_box(
			RoyalAtelierThemeBuilder.GLASS_PANEL_BG,
			RoyalAtelierThemeBuilder.GLASS_BORDER,
			1,
			10,
			14.0,
			7.0,
			6
		)
	)
	btn.add_theme_stylebox_override(
		"hover",
		RoyalAtelierThemeBuilder.make_glass_box(
			RoyalAtelierThemeBuilder.GLASS_PILL_HOVER_BG,
			RoyalAtelierThemeBuilder.GLASS_GOLD_LINE,
			1,
			10,
			14.0,
			7.0,
			8
		)
	)
	btn.pressed.connect(cb)
	btn.reset_size()
	return btn


func _refresh_mount_bay_labels() -> void:
	var ground_name: String = "Royal Courser"
	var sky_name: String = "Celestial Pegasus"
	var sm: Node = get_node_or_null("/root/SaveManager")
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if sm != null:
		var mp: Variant = sm.get("current_mounts_profile")
		if mp == null and sm.has_method("load_mounts_profile"):
			mp = sm.call("load_mounts_profile")
		if mp is Object:
			var mp_obj: Object = mp as Object
			var g_id: Variant = mp_obj.get("equipped_ground_mount_id")
			var s_id: Variant = mp_obj.get("equipped_flying_mount_id")
			if wdb != null and wdb.has_method("get_mount"):
				if g_id != null:
					var g_res: Variant = wdb.call("get_mount", StringName(str(g_id)))
					if g_res is Resource and (g_res as Resource).get("display_name") != null:
						var gn: String = str((g_res as Resource).get("display_name")).strip_edges()
						if not gn.is_empty():
							ground_name = gn
				if s_id != null:
					var s_res: Variant = wdb.call("get_mount", StringName(str(s_id)))
					if s_res is Resource and (s_res as Resource).get("display_name") != null:
						var sn: String = str((s_res as Resource).get("display_name")).strip_edges()
						if not sn.is_empty():
							sky_name = sn

	if _ground_pill != null:
		_ground_pill.text = "Ground Bay  •  %s" % ground_name
		_ground_pill.reset_size()
	if _sky_pill != null:
		_sky_pill.text = "Sky Bay  •  %s" % sky_name
		_sky_pill.reset_size()


func _update_mount_pill_positions() -> void:
	if _camera == null:
		return
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	if vp_sz.x < 10.0 or vp_sz.y < 10.0:
		return
	if _ground_pill != null and _ground_mount_anchor != null:
		var g_world: Vector3 = _ground_mount_anchor.global_position + Vector3(0.0, 0.42, 0.0)
		var g_scr: Vector2 = _camera.unproject_position(g_world)
		var min_gx: float = 20.0 if _ui_hidden else (vp_sz.x * (0.402 if _settings_open else 0.355))
		var gx: float = clampf(g_scr.x - _ground_pill.size.x * 0.5, min_gx, vp_sz.x - _ground_pill.size.x - 16.0)
		var gy: float = clampf(g_scr.y - _ground_pill.size.y * 0.5, vp_sz.y * 0.48, vp_sz.y * 0.68)
		_ground_pill.position = Vector2(gx, gy)
	if _sky_pill != null and _sky_mount_anchor != null:
		var s_world: Vector3 = _sky_mount_anchor.global_position + Vector3(0.0, 0.42, 0.0)
		var s_scr: Vector2 = _camera.unproject_position(s_world)
		var sx: float = clampf(s_scr.x - _sky_pill.size.x * 0.5, vp_sz.x * 0.68, vp_sz.x - _sky_pill.size.x - 20.0)
		var sy: float = clampf(s_scr.y - _sky_pill.size.y * 0.5, vp_sz.y * 0.48, vp_sz.y * 0.68)
		_sky_pill.position = Vector2(sx, sy)


func _setup_focus_chain() -> void:
	var ordered: Array[Button] = []
	for b: Button in [_btn_castle_preview, _btn_princesses, _btn_creator, _btn_mounts, _btn_race, _btn_solo_race, _btn_tailor_race, _btn_princes_crafts, _btn_graphics, _btn_quit]:
		if b != null:
			ordered.append(b)
	for b: Button in _blade_buttons:
		if not ordered.has(b):
			ordered.append(b)
	var n: int = ordered.size()
	for i: int in range(n):
		var prev_idx: int = (i - 1 + n) % n
		var next_idx: int = (i + 1) % n
		ordered[i].focus_neighbor_top = ordered[i].get_path_to(ordered[prev_idx])
		ordered[i].focus_neighbor_bottom = ordered[i].get_path_to(ordered[next_idx])


func _is_blade_active(i: int) -> bool:
	var btn: Button = _blade_buttons[i]
	return btn.has_focus() or btn.is_hovered() or btn.button_pressed


func _refresh_blade_visuals(immediate_slide: bool) -> void:
	for i: int in range(_blade_buttons.size()):
		var active: bool = _is_blade_active(i)
		var pressed: bool = _blade_buttons[i].button_pressed
		var st: StyleBoxFlat = _style_blade_pressed if pressed else (_style_blade_active if active else _style_blade_idle)
		_blade_panels[i].add_theme_stylebox_override("panel", st)
		_blade_icon_boxes[i].add_theme_stylebox_override("panel", _style_icon_active if active else _style_icon_idle)
		_blade_titles[i].add_theme_color_override("font_color", COL_GOLD_TEXT if active else COL_IVORY_TEXT)
		_blade_subs[i].add_theme_color_override("font_color", Color(0.94, 0.89, 0.84, 0.96) if active else COL_MUTED_TEXT)
		_blade_icons[i].modulate = Color(1.08, 1.04, 0.96, 1.0) if active else Color(0.94, 0.88, 0.80, 0.95)
		_blade_chevrons[i].add_theme_color_override("font_color", COL_GOLD_TEXT if active else COL_MUTED_TEXT)
		if immediate_slide:
			var target_x: float = BLADE_SLIDE_PX if active else 0.0
			_blade_slides[i] = target_x
			_blade_buttons[i].offset_left = target_x
			_blade_buttons[i].offset_right = target_x - BLADE_SLIDE_PX


func _animate_blade_slides(delta: float) -> void:
	for i: int in range(_blade_buttons.size()):
		var target_x: float = BLADE_SLIDE_PX if _is_blade_active(i) else 0.0
		_blade_slides[i] = lerpf(_blade_slides[i], target_x, minf(1.0, delta * 14.0))
		_blade_buttons[i].offset_left = _blade_slides[i]
		_blade_buttons[i].offset_right = _blade_slides[i] - BLADE_SLIDE_PX


func _apply_serif(lbl: Label, sz: int, col: Color) -> void:
	if _font_serif != null:
		lbl.add_theme_font_override("font", _font_serif)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", COL_TEXT_SHADOW)
	lbl.add_theme_constant_override("shadow_offset_y", 2)


func _apply_sans(lbl: Label, sz: int, col: Color) -> void:
	if _font_sans != null:
		lbl.add_theme_font_override("font", _font_sans)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)


func _show_toast(msg: String) -> void:
	if _toast_label == null or _toast_panel == null:
		return
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_panel.modulate.a = 1.0
	_toast_timer = TOAST_DURATION_SEC


func _has_open_popover() -> bool:
	return (_atmo_popover != null and _atmo_popover.visible) or (_gfx_popover != null and _gfx_popover.visible)


func _close_popovers() -> void:
	if _atmo_popover != null:
		_atmo_popover.visible = false
	if _gfx_popover != null:
		_gfx_popover.visible = false


func _set_ui_hidden(hidden: bool) -> void:
	_ui_hidden = hidden
	_close_popovers()
	if _vignette_rect != null:
		_vignette_rect.visible = not hidden
	if _left_col != null:
		_left_col.visible = (not hidden) and (not _settings_open)
	if _settings_panel != null:
		_settings_panel.visible = (not hidden) and _settings_open
	if _stage_bar_panel != null:
		_stage_bar_panel.visible = not hidden
	if _ground_pill != null:
		_ground_pill.visible = not hidden
	if _sky_pill != null:
		_sky_pill.visible = not hidden
	if _nameplate_panel != null:
		_nameplate_panel.visible = not hidden
	if _unhide_btn != null:
		_unhide_btn.visible = hidden
	_update_camera_framing()


func _refresh_atmo_popover_styles() -> void:
	for i: int in range(_atmo_popover_btns.size()):
		var b: Button = _atmo_popover_btns[i]
		if is_instance_valid(b):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, i == _mood_index, _font_sans, 12)


func _refresh_gfx_popover_styles(active_preset_idx: int, active_style_idx: int = 0) -> void:
	for i: int in range(_gfx_popover_btns.size()):
		var b: Button = _gfx_popover_btns[i]
		if is_instance_valid(b):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, i == active_preset_idx, _font_sans, 12)
	for si: int in range(_gfx_style_popover_btns.size()):
		var sb: Button = _gfx_style_popover_btns[si]
		if is_instance_valid(sb):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(sb, si == active_style_idx, _font_sans, 11)


func _update_nameplate_text() -> void:
	if _nameplate_label == null:
		return
	var pname: String = profile.princess_name.strip_edges() if profile != null else "Princess Aurelia"
	if pname.is_empty():
		pname = "Princess Aurelia"
	_nameplate_label.text = pname
	if _princesses_sub_label != null:
		_princesses_sub_label.text = "Playing as %s" % pname
	if _nameplate_sub != null:
		var preset: Dictionary = RoyalStageBackdrop.get_preset_by_index(_mood_index)
		var world_lbl: String = String(preset.get("label", "Royal Rose Garden"))
		_nameplate_sub.text = "Active Royal Champion  •  %s" % world_lbl


func _update_graphics_button_text() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	var preset_idx: int = int(gm.get("current_preset")) if (gm != null and gm.get("current_preset") != null) else 2
	var style_idx: int = int(gm.get("anime_shader_style")) if (gm != null and gm.get("anime_shader_style") != null) else 0
	var short_str: String = String(gm.call("get_preset_short_label", preset_idx)) if (gm != null and gm.has_method("get_preset_short_label")) else "High"
	var style_str: String = String(gm.call("get_anime_style_label", style_idx)) if (gm != null and gm.has_method("get_anime_style_label")) else "Royal Atelier"
	if _blade_subs.size() > 3:
		_blade_subs[3].text = "%s  •  %s  •  Display & Controls" % [short_str, style_str]
	if _gfx_bar_btn != null:
		_gfx_bar_btn.text = "Graphics: %s ▾" % short_str
	_refresh_gfx_popover_styles(preset_idx, style_idx)


func set_settings_open(open: bool, tab_idx: int = 0) -> void:
	_close_popovers()
	_settings_open = open
	if _left_col != null:
		_left_col.visible = (not _ui_hidden) and (not open)
	if _settings_panel != null:
		_settings_panel.visible = (not _ui_hidden) and open
		if open:
			_settings_panel.select_tab(tab_idx)
			_settings_panel.grab_initial_focus()
	if _nameplate_panel != null:
		var np_anchor: float = 0.692 if open else 0.667
		_nameplate_panel.anchor_left = np_anchor
		_nameplate_panel.anchor_right = np_anchor
	if not open and _btn_graphics != null and not _ui_hidden:
		_btn_graphics.grab_focus()
		_refresh_blade_visuals(true)
	_update_camera_framing()
	_update_mount_pill_positions()


# =============================================================================
# Public Capture / Test Helpers (for --mode=main-menu & visual_render_capture.gd)
# =============================================================================
func apply_atmosphere_preset(preset_id: String) -> void:
	_apply_mood_by_index(RoyalStageBackdrop.find_preset_index(preset_id))


func focus_button_index(idx: int) -> void:
	if idx >= 0 and idx < _blade_buttons.size():
		_blade_buttons[idx].grab_focus()
		_refresh_blade_visuals(true)


func apply_preview_profile(p: PrincessProfile) -> void:
	if p == null:
		return
	profile = p
	if princess != null:
		princess.apply_profile(profile, true)
		_sync_sun_to_princess()
	_update_nameplate_text()


# =============================================================================
# Callbacks
# =============================================================================
func _on_preset_changed(_preset: int) -> void:
	_update_graphics_button_text()


func _on_toggle_atmo_popover() -> void:
	if _atmo_popover == null:
		return
	var show_now: bool = not _atmo_popover.visible
	_close_popovers()
	_atmo_popover.visible = show_now


func _on_toggle_gfx_popover() -> void:
	if _gfx_popover == null:
		return
	var show_now: bool = not _gfx_popover.visible
	_close_popovers()
	_gfx_popover.visible = show_now


func _on_select_world_from_popover(idx: int) -> void:
	_close_popovers()
	_apply_mood_by_index(idx)
	var preset: Dictionary = RoyalStageBackdrop.get_preset_by_index(_mood_index)
	_show_toast("Stage shifted to %s" % String(preset.get("label", "Royal Rose Garden")))


func _on_select_gfx_from_popover(preset_idx: int) -> void:
	_close_popovers()
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("apply_preset"):
		gm.call("apply_preset", preset_idx)
		_show_toast("Graphics set to %s" % String(gm.call("get_preset_label")))


func _on_select_style_from_popover(style_idx: int) -> void:
	_close_popovers()
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("set_anime_shader_style"):
		gm.call("set_anime_shader_style", style_idx)
		_show_toast("Anime Style: %s" % String(gm.call("get_anime_style_label", style_idx)))


func _on_hide_ui_pressed() -> void:
	_set_ui_hidden(true)


func _on_show_ui_pressed() -> void:
	_set_ui_hidden(false)


func _on_creator_pressed() -> void:
	_close_popovers()
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), CHARACTER_CREATOR_SCENE)
	if err != OK:
		_show_toast("Failed to open Royal Persona (error %d)" % err)


func _on_princesses_pressed() -> void:
	_close_popovers()
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), CHARACTER_LIST_SCENE)
	if err != OK:
		_show_toast("Failed to open Princesses (error %d)" % err)


func _on_princes_crafts_pressed() -> void:
	_close_popovers()
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), PRINCES_AND_CRAFTS_SCENE)
	if err != OK:
		_show_toast("Failed to open Princes & Crafts (error %d)" % err)


func _on_castle_preview_pressed() -> void:
	_close_popovers()
	SoloRace.clear_pending_solo_race_launch()
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), CASTLE_SCREEN_SCENE)
	if err != OK:
		_show_toast("Failed to open My Castle (error %d)" % err)


func _on_mounts_pressed() -> void:
	_close_popovers()
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), MOUNTS_CONFIGURATOR_SCENE)
	if err != OK:
		_show_toast("Failed to open Royal Stables (error %d)" % err)


func _on_sky_bay_pressed() -> void:
	_on_mounts_pressed()


func _on_race_pressed() -> void:
	_close_popovers()
	SoloRace.clear_pending_solo_race_launch()
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), ROYAL_PROVING_GROUNDS_SCENE)
	if err != OK:
		_show_toast("Failed to open Royal Proving Grounds (error %d)" % err)


func _on_solo_race_pressed() -> void:
	_close_popovers()
	SoloRace.request_next_proving_grounds_as_solo_race()
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), ROYAL_PROVING_GROUNDS_SCENE)
	if err != OK:
		SoloRace.clear_pending_solo_race_launch()
		_show_toast("Failed to open Solo Race (error %d)" % err)


func _on_tailor_race_pressed() -> void:
	_close_popovers()
	SoloRace.request_next_proving_grounds_as_tailor_race()
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), ROYAL_PROVING_GROUNDS_SCENE)
	if err != OK:
		SoloRace.clear_pending_solo_race_launch()
		_show_toast("Failed to open Tailor Race (error %d)" % err)


func _on_graphics_pressed() -> void:
	_close_popovers()
	set_settings_open(true, 0)


func _on_quit_pressed() -> void:
	get_tree().quit()
