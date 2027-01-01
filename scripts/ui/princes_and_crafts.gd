extends Node3D

const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
const FONT_SERIF_PATH: String = "res://scenes/ui/fonts/Cinzel-Bold.ttf"
const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"

const COL_GOLD_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD
const COL_IVORY_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN
const COL_MUTED_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED
const COL_TEXT_SHADOW: Color = Color(0.06, 0.02, 0.05, 0.82)
const TOAST_DURATION_SEC: float = 3.2

@onready var _world_env: WorldEnvironment = %WorldEnvironment
@onready var _key_light: DirectionalLight3D = %KeyLight
@onready var _rim_light: OmniLight3D = %StageRimGlow
@onready var _camera: Camera3D = %Camera3D
@onready var _root_control: Control = %RootControl

# Optional override for headless verification tests so they never touch user://
var save_manager_override: Node = null

var _font_serif: Font = null
var _font_sans: Font = null
var _stage_backdrop: RoyalStageBackdrop = null

var _back_btn: Button = null
var _subtitle_label: Label = null
var _ribbons_value_label: Label = null
var _scroll: ScrollContainer = null
var _content_vbox: VBoxContainer = null
var _craft_buttons: Array[Button] = []
var _collection_cards: Array[Control] = []
var _refresh_generation: int = 0

# Free-mode test tools (null and never built for Standard princesses)
var _test_tools_panel: PanelContainer = null
var _test_prince_index: int = 0
var _test_place: int = 1
var _test_prince_btn: Button = null
var _test_place_btn: Button = null
var _test_award_btn: Button = null
var _test_add_ribbons_btn: Button = null
var _test_reset_btn: Button = null
var _test_locks_btn: Button = null
var _reset_modal: ColorRect = null
var _reset_keep_btn: Button = null
var _reset_confirm_btn: Button = null

var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var loader: RoyalLoadingScreen = RoyalLoadingScreen.get_active(get_tree())
	if loader != null:
		loader.begin_scene_build(self)
		loader.set_stage("Opening Princes & Crafts...", 0.35, 0.90)

	_load_fonts()
	_setup_environment()
	_setup_stage_backdrop()
	_build_ui()
	_apply_active_atmosphere()
	_refresh_view()

	if loader != null:
		loader.finish_scene_build(false)


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_panel != null:
			_toast_panel.modulate.a = clampf(_toast_timer / 0.45, 0.0, 1.0)
			if _toast_timer <= 0.0:
				_toast_panel.visible = false
	if _stage_backdrop != null and _camera != null:
		var target: Vector3 = Vector3(0.0, 0.94, 0.55)
		var dist: float = _camera.global_position.distance_to(target)
		_stage_backdrop.update_camera_framing(_camera, dist, target.y, 194.0, Vector4(0.0, -99.0, 0.0, 0.0))


func _input(event: InputEvent) -> void:
	var modal_open: bool = _reset_modal != null and _reset_modal.visible
	if not modal_open:
		return
	if event.is_action_pressed("ui_cancel"):
		_close_reset_modal()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			_close_reset_modal()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed and jb.button_index == JOY_BUTTON_B:
			_close_reset_modal()
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_handle_cancel()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			_handle_cancel()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed and jb.button_index == JOY_BUTTON_B:
			_handle_cancel()
			get_viewport().set_input_as_handled()


func _handle_cancel() -> void:
	if _reset_modal != null and _reset_modal.visible:
		_close_reset_modal()
		return
	_on_back_pressed()


func _get_save_manager() -> Node:
	if save_manager_override != null:
		return save_manager_override
	return get_node_or_null("/root/SaveManager")


func _get_progression() -> Progression:
	var sm: Node = _get_save_manager()
	if sm != null:
		var p: Variant = sm.get("current_progression")
		if p is Progression:
			return p as Progression
		if sm.has_method("load_progression"):
			return sm.call("load_progression") as Progression
	return Progression.new()


func _is_standard_mode() -> bool:
	var sm: Node = _get_save_manager()
	if sm != null and sm.has_method("is_standard_mode"):
		return bool(sm.call("is_standard_mode"))
	return _get_progression().is_standard_mode()


func has_test_tools() -> bool:
	return _test_tools_panel != null and is_instance_valid(_test_tools_panel)


func _load_fonts() -> void:
	if ResourceLoader.exists(FONT_SERIF_PATH):
		_font_serif = ResourceLoader.load(FONT_SERIF_PATH) as Font
	if ResourceLoader.exists(FONT_SANS_PATH):
		_font_sans = ResourceLoader.load(FONT_SANS_PATH) as Font


func _setup_environment() -> void:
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


func _apply_active_atmosphere() -> void:
	var world_id: String = "royal_rose_garden"
	var sm: Node = _get_save_manager()
	if sm != null:
		var aid: String = str(sm.get("active_atmosphere_id")).strip_edges()
		if not aid.is_empty():
			world_id = aid
	if _stage_backdrop != null:
		_stage_backdrop.apply_world(world_id, _world_env, _key_light, _rim_light, null)


func _build_ui() -> void:
	var dimmer: ColorRect = ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.05, 0.02, 0.08, 0.52)
	dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(dimmer)

	var outer: MarginContainer = MarginContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("margin_left", 120)
	outer.add_theme_constant_override("margin_right", 120)
	outer.add_theme_constant_override("margin_top", 44)
	outer.add_theme_constant_override("margin_bottom", 44)
	_root_control.add_child(outer)

	var main_panel: PanelContainer = PanelContainer.new()
	main_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_panel.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(24.0, 20.0, false))
	outer.add_child(main_panel)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 12)
	main_panel.add_child(root_vb)

	# Header bar: Back | Title + subtitle | Royal Ribbons badge
	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 14)
	top_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vb.add_child(top_hb)

	_back_btn = Button.new()
	_back_btn.text = "←  Back"
	_back_btn.custom_minimum_size = Vector2(116, 40)
	_back_btn.tooltip_text = "Return to Main Menu (Esc / B)"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_back_btn, false, _font_sans, 13)
	_back_btn.pressed.connect(_on_back_pressed)
	top_hb.add_child(_back_btn)

	var title_vb: VBoxContainer = VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 2)
	top_hb.add_child(title_vb)

	var title_lbl: Label = Label.new()
	title_lbl.text = "Princes & Crafts"
	_apply_serif(title_lbl, 22, COL_GOLD_TEXT)
	title_vb.add_child(title_lbl)

	_subtitle_label = Label.new()
	_subtitle_label.text = "Royal Ribbons, craft levels & collected princes"
	_apply_sans(_subtitle_label, 12, COL_MUTED_TEXT)
	title_vb.add_child(_subtitle_label)

	var ribbon_box: PanelContainer = PanelContainer.new()
	ribbon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ribbon_box.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(
			Color(0.36, 0.14, 0.24, 0.90),
			RoyalAtelierThemeBuilder.GLASS_GOLD_LINE,
			1,
			10,
			14.0,
			8.0,
			6
		)
	)
	top_hb.add_child(ribbon_box)

	var ribbon_hb: HBoxContainer = HBoxContainer.new()
	ribbon_hb.add_theme_constant_override("separation", 8)
	ribbon_box.add_child(ribbon_hb)

	var ribbon_tag: Label = Label.new()
	ribbon_tag.text = "Royal Ribbons"
	_apply_sans(ribbon_tag, 12, COL_MUTED_TEXT)
	ribbon_hb.add_child(ribbon_tag)

	_ribbons_value_label = Label.new()
	_ribbons_value_label.text = "0"
	_apply_serif(_ribbons_value_label, 18, COL_GOLD_TEXT)
	ribbon_hb.add_child(_ribbons_value_label)

	root_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# Scrollable content area
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(_scroll)

	_content_vbox = VBoxContainer.new()
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_theme_constant_override("separation", 12)
	_scroll.add_child(_content_vbox)

	root_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	var hint_lbl: Label = Label.new()
	hint_lbl.text = "Win 1st place to recruit a track's prince; princes are never consumed when leveling up.  •  Esc / B to return"
	_apply_sans(hint_lbl, 11, COL_MUTED_TEXT)
	root_vb.add_child(hint_lbl)

	# Toast pill
	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -260.0
	_toast_panel.offset_top = -50.0
	_toast_panel.offset_right = 260.0
	_toast_panel.offset_bottom = -16.0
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

	# Reset confirmation modal is ONLY built for Free princesses
	if not _is_standard_mode():
		_build_reset_modal()


func _build_reset_modal() -> void:
	_reset_modal = ColorRect.new()
	_reset_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reset_modal.color = Color(0.03, 0.02, 0.05, 0.66)
	_reset_modal.visible = false
	_root_control.add_child(_reset_modal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reset_modal.add_child(center)

	var dlg: PanelContainer = PanelContainer.new()
	dlg.custom_minimum_size = Vector2(460, 0)
	dlg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 14, 24.0, 22.0, 16)
	)
	center.add_child(dlg)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	dlg.add_child(vb)

	var ttl: Label = Label.new()
	ttl.text = "Reset Progress?"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(ttl, 18, COL_GOLD_TEXT)
	vb.add_child(ttl)

	var msg: Label = Label.new()
	msg.text = "Reset this princess's Royal Ribbons, collected princes, craft levels, and lock preview switch back to zero?"
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(msg, 13, COL_IVORY_TEXT)
	vb.add_child(msg)

	var btn_hb: HBoxContainer = HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 10)
	vb.add_child(btn_hb)

	_reset_keep_btn = Button.new()
	_reset_keep_btn.text = "Cancel"
	_reset_keep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reset_keep_btn.custom_minimum_size = Vector2(0, 40)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_reset_keep_btn, _font_sans, 13)
	_reset_keep_btn.pressed.connect(_close_reset_modal)
	btn_hb.add_child(_reset_keep_btn)

	_reset_confirm_btn = Button.new()
	_reset_confirm_btn.text = "Reset"
	_reset_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reset_confirm_btn.custom_minimum_size = Vector2(0, 40)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_reset_confirm_btn, true, _font_sans, 13)
	_reset_confirm_btn.pressed.connect(_on_confirm_reset_progress)
	btn_hb.add_child(_reset_confirm_btn)

	_reset_keep_btn.focus_neighbor_left = _reset_keep_btn.get_path_to(_reset_confirm_btn)
	_reset_keep_btn.focus_neighbor_right = _reset_keep_btn.get_path_to(_reset_confirm_btn)
	_reset_keep_btn.focus_neighbor_top = _reset_keep_btn.get_path_to(_reset_keep_btn)
	_reset_keep_btn.focus_neighbor_bottom = _reset_keep_btn.get_path_to(_reset_keep_btn)
	_reset_keep_btn.focus_next = _reset_keep_btn.get_path_to(_reset_confirm_btn)
	_reset_keep_btn.focus_previous = _reset_keep_btn.get_path_to(_reset_confirm_btn)

	_reset_confirm_btn.focus_neighbor_left = _reset_confirm_btn.get_path_to(_reset_keep_btn)
	_reset_confirm_btn.focus_neighbor_right = _reset_confirm_btn.get_path_to(_reset_keep_btn)
	_reset_confirm_btn.focus_neighbor_top = _reset_confirm_btn.get_path_to(_reset_confirm_btn)
	_reset_confirm_btn.focus_neighbor_bottom = _reset_confirm_btn.get_path_to(_reset_confirm_btn)
	_reset_confirm_btn.focus_next = _reset_confirm_btn.get_path_to(_reset_keep_btn)
	_reset_confirm_btn.focus_previous = _reset_confirm_btn.get_path_to(_reset_keep_btn)


func _refresh_view(focus_target_name: String = "") -> void:
	var saved_scroll: int = _scroll.scroll_vertical if _scroll != null else 0
	_refresh_generation += 1
	var gen: int = _refresh_generation

	for ch: Node in _content_vbox.get_children():
		_content_vbox.remove_child(ch)
		ch.queue_free()
	_craft_buttons.clear()
	_collection_cards.clear()
	_test_tools_panel = null
	_test_prince_btn = null
	_test_place_btn = null
	_test_award_btn = null
	_test_add_ribbons_btn = null
	_test_reset_btn = null
	_test_locks_btn = null

	var sm: Node = _get_save_manager()
	var prog: Progression = _get_progression()
	var is_std: bool = _is_standard_mode()
	var pname: String = "Princess Aurelia"
	if sm != null:
		var prof: Variant = sm.get("current_profile")
		if prof is PrincessProfile and not (prof as PrincessProfile).princess_name.strip_edges().is_empty():
			pname = (prof as PrincessProfile).princess_name.strip_edges()

	if _subtitle_label != null:
		_subtitle_label.text = "%s  •  %s Mode" % [pname, "Standard" if is_std else "Free"]
	if _ribbons_value_label != null:
		_ribbons_value_label.text = str(prog.ribbons)

	# 1. Royal Crafts section
	_content_vbox.add_child(RoyalAtelierThemeBuilder.make_section_header("Royal Crafts", _font_sans, "6 castle crafts"))
	var crafts: Array[Dictionary] = Progression.get_craft_definitions()
	for craft_def: Dictionary in crafts:
		var card_btn: Button = _build_craft_card(craft_def, prog)
		_craft_buttons.append(card_btn)

	# 2. Collection Princes Album
	_content_vbox.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_content_vbox.add_child(RoyalAtelierThemeBuilder.make_section_header("Collection Princes", _font_sans, "Castle album"))
	var album_grid: GridContainer = GridContainer.new()
	album_grid.columns = 2
	album_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	album_grid.add_theme_constant_override("h_separation", 10)
	album_grid.add_theme_constant_override("v_separation", 10)
	_content_vbox.add_child(album_grid)

	var collections: Array[Dictionary] = Progression.get_collection_definitions()
	for col_def: Dictionary in collections:
		var col_card: PanelContainer = _build_collection_card(col_def, prog)
		album_grid.add_child(col_card)
		_collection_cards.append(col_card)

	# 3. Free-Mode Test Tools (NEVER built for Standard princesses)
	if not is_std:
		_content_vbox.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		_build_test_tools_section(prog)

	_wire_focus_chains()
	_restore_scroll_and_focus_after_layout(gen, saved_scroll, focus_target_name)


func _restore_scroll_and_focus_after_layout(gen: int, saved_scroll: int, focus_target_name: String) -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	await tree.process_frame
	if not is_instance_valid(self) or is_queued_for_deletion() or not is_inside_tree():
		return
	if gen != _refresh_generation:
		return
	if _scroll != null and is_instance_valid(_scroll):
		_scroll.scroll_vertical = saved_scroll
	if _reset_modal != null and is_instance_valid(_reset_modal) and _reset_modal.visible:
		return
	var target: Control = null
	if not focus_target_name.is_empty():
		target = _find_focus_control_by_name(focus_target_name)
	if target == null or target.focus_mode == Control.FOCUS_NONE:
		for b: Button in _craft_buttons:
			if is_instance_valid(b) and not b.disabled:
				target = b
				break
	if target == null and _back_btn != null and is_instance_valid(_back_btn):
		target = _back_btn
	if target != null and is_instance_valid(target) and target.is_inside_tree() and target.is_visible_in_tree() and target.focus_mode != Control.FOCUS_NONE:
		target.grab_focus()


func _build_craft_card(craft_def: Dictionary, prog: Progression) -> Button:
	var craft_id: String = String(craft_def.get("id", ""))
	var display_name: String = String(craft_def.get("display_name", craft_id.capitalize()))
	var place_name: String = String(craft_def.get("place", ""))
	var gives_text: String = String(craft_def.get("gives", ""))
	var check: Dictionary = prog.can_level_up(craft_id)
	var cur_lvl: int = int(check.get("current_level", 0))
	var max_lvl: int = Progression.get_max_craft_level()
	var cur_tier: String = Progression.tier_for_level(cur_lvl)
	var held: int = int(check.get("princes_held", 0))
	var can_up: bool = bool(check.get("ok", false))
	var next_tier: String = String(check.get("next_tier", ""))
	var next_cost: int = int(check.get("cost", 0))
	var reason: String = String(check.get("reason", ""))

	var card: PanelContainer = PanelContainer.new()
	card.name = "CraftCard_%s" % craft_id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card_bg: Color = RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BG if can_up else RoyalAtelierThemeBuilder.GLASS_CARD_BG
	var card_bd: Color = RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BORDER if can_up else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER
	card.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(card_bg, card_bd, 1, 11, 16.0, 12.0, 4 if can_up else 0)
	)
	_content_vbox.add_child(card)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(hb)

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 4)
	hb.add_child(info_vb)

	var hdr_hb: HBoxContainer = HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 8)
	info_vb.add_child(hdr_hb)

	var name_lbl: Label = Label.new()
	name_lbl.text = display_name
	_apply_serif(name_lbl, 16, COL_GOLD_TEXT if can_up else COL_IVORY_TEXT)
	hdr_hb.add_child(name_lbl)

	var tier_col: Color = OutfitTiers.tier_color(cur_tier)
	var tier_lbl: String = OutfitTiers.display_label(cur_tier)
	hdr_hb.add_child(_make_badge(
		"%s (Lv %d/%d)" % [tier_lbl, cur_lvl, max_lvl],
		Color(tier_col.r * 0.24, tier_col.g * 0.24, tier_col.b * 0.24, 0.90),
		Color(tier_col.r, tier_col.g, tier_col.b, 0.88),
		tier_col.lerp(Color.WHITE, 0.22)
	))

	if not place_name.is_empty():
		hdr_hb.add_child(_make_badge(place_name, Color(0.14, 0.10, 0.18, 0.86), RoyalAtelierThemeBuilder.GLASS_DIVIDER, COL_MUTED_TEXT))

	var gives_lbl: Label = Label.new()
	gives_lbl.text = gives_text
	_apply_sans(gives_lbl, 12, COL_IVORY_TEXT)
	info_vb.add_child(gives_lbl)

	var stats_lbl: Label = Label.new()
	var next_str: String = "Max level reached" if cur_lvl >= max_lvl else "Next (%s): %d Ribbons" % [OutfitTiers.display_label(next_tier), next_cost]
	stats_lbl.text = "Princes held: %d / %d  •  %s" % [held, max_lvl, next_str]
	_apply_sans(stats_lbl, 12, COL_MUTED_TEXT)
	info_vb.add_child(stats_lbl)

	if craft_id == "tailor":
		var open_list: PackedStringArray = prog.open_tiers()
		var open_names: Array[String] = []
		for t: String in open_list:
			open_names.append(OutfitTiers.display_label(t))
		var tiers_lbl: Label = Label.new()
		tiers_lbl.name = "TailorOpenTiersLabel"
		tiers_lbl.text = "Open outfit tiers: %s" % ", ".join(open_names)
		_apply_sans(tiers_lbl, 12, COL_GOLD_TEXT)
		info_vb.add_child(tiers_lbl)

	# Right side: Level up button + reason if not possible
	var act_vb: VBoxContainer = VBoxContainer.new()
	act_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act_vb.custom_minimum_size = Vector2(210, 0)
	act_vb.add_theme_constant_override("separation", 4)
	hb.add_child(act_vb)

	var lvl_btn: Button = Button.new()
	lvl_btn.name = "LevelUpBtn_%s" % craft_id
	lvl_btn.text = "Max Level" if cur_lvl >= max_lvl else ("Level up to %s" % OutfitTiers.display_label(next_tier))
	lvl_btn.custom_minimum_size = Vector2(210, 38)
	lvl_btn.disabled = not can_up
	lvl_btn.focus_mode = Control.FOCUS_ALL
	if can_up:
		RoyalAtelierThemeBuilder.apply_emerald_cta_button(lvl_btn, _font_sans, 12)
	else:
		RoyalAtelierThemeBuilder.apply_glass_pill_button(lvl_btn, false, _font_sans, 12)
		lvl_btn.add_theme_color_override("font_disabled_color", RoyalAtelierThemeBuilder.GLASS_TEXT_LOCKED)
	var cap_id: String = craft_id
	lvl_btn.pressed.connect(func() -> void: _on_level_up_pressed(cap_id))
	act_vb.add_child(lvl_btn)

	if not can_up and not reason.is_empty():
		var reason_lbl: Label = Label.new()
		reason_lbl.text = reason
		reason_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_apply_sans(reason_lbl, 11, COL_MUTED_TEXT)
		act_vb.add_child(reason_lbl)

	return lvl_btn


func _build_collection_card(col_def: Dictionary, prog: Progression) -> PanelContainer:
	var pid: String = String(col_def.get("id", ""))
	var display_name: String = String(col_def.get("display_name", pid.capitalize()))
	var place_name: String = String(col_def.get("place", ""))
	var gives_text: String = String(col_def.get("gives", ""))
	var count: int = prog.get_prince_count(pid)

	var card: PanelContainer = PanelContainer.new()
	card.name = "CollectionCard_%s" % pid
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.focus_mode = Control.FOCUS_ALL
	var normal_style: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(
		RoyalAtelierThemeBuilder.GLASS_CARD_BG,
		RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
		1,
		10,
		14.0,
		10.0
	)
	var focus_style: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(
		RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BG,
		RoyalAtelierThemeBuilder.GLASS_GOLD_LINE,
		2,
		10,
		14.0,
		10.0,
		4
	)
	card.add_theme_stylebox_override("panel", normal_style)
	card.focus_entered.connect(func() -> void: card.add_theme_stylebox_override("panel", focus_style))
	card.focus_exited.connect(func() -> void: card.add_theme_stylebox_override("panel", normal_style))

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(hb)

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 2)
	hb.add_child(info_vb)

	var title_hb: HBoxContainer = HBoxContainer.new()
	title_hb.add_theme_constant_override("separation", 8)
	info_vb.add_child(title_hb)

	var name_lbl: Label = Label.new()
	name_lbl.text = display_name
	_apply_serif(name_lbl, 15, COL_GOLD_TEXT if count > 0 else COL_IVORY_TEXT)
	title_hb.add_child(name_lbl)

	if not place_name.is_empty():
		title_hb.add_child(_make_badge(place_name, Color(0.14, 0.10, 0.18, 0.86), RoyalAtelierThemeBuilder.GLASS_DIVIDER, COL_MUTED_TEXT))

	var desc_lbl: Label = Label.new()
	desc_lbl.text = gives_text
	_apply_sans(desc_lbl, 11, COL_MUTED_TEXT)
	info_vb.add_child(desc_lbl)

	var count_badge: PanelContainer = _make_badge(
		"x%d" % count,
		Color(0.32, 0.16, 0.28, 0.90) if count > 0 else Color(0.14, 0.10, 0.18, 0.82),
		RoyalAtelierThemeBuilder.GLASS_GOLD_LINE if count > 0 else RoyalAtelierThemeBuilder.GLASS_DIVIDER,
		COL_GOLD_TEXT if count > 0 else COL_MUTED_TEXT
	)
	hb.add_child(count_badge)

	return card


func _build_test_tools_section(prog: Progression) -> void:
	_test_tools_panel = PanelContainer.new()
	_test_tools_panel.name = "FreeTestToolsPanel"
	_test_tools_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_test_tools_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(
			Color(0.16, 0.10, 0.22, 0.86),
			RoyalAtelierThemeBuilder.GLASS_GOLD_LINE,
			1,
			11,
			16.0,
			14.0
		)
	)
	_content_vbox.add_child(_test_tools_panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_test_tools_panel.add_child(vb)

	vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Test Tools", _font_sans, "Free mode only"))

	var all_princes: Array[Dictionary] = Progression.get_all_princes()
	if not all_princes.is_empty():
		_test_prince_index = posmod(_test_prince_index, all_princes.size())
	_test_place = clampi(_test_place, 1, 8)

	# Row 1: Simulate race finish (pick prince type and place)
	var race_hb: HBoxContainer = HBoxContainer.new()
	race_hb.add_theme_constant_override("separation", 8)
	vb.add_child(race_hb)

	var cur_p_name: String = String(all_princes[_test_prince_index].get("display_name", "Tailor")) if not all_princes.is_empty() else "Tailor"
	_test_prince_btn = Button.new()
	_test_prince_btn.name = "TestPrinceBtn"
	_test_prince_btn.text = "Prince: %s  ▸" % cur_p_name
	_test_prince_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_test_prince_btn.custom_minimum_size = Vector2(0, 36)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_test_prince_btn, false, _font_sans, 12)
	_test_prince_btn.pressed.connect(_on_cycle_test_prince)
	race_hb.add_child(_test_prince_btn)

	_test_place_btn = Button.new()
	_test_place_btn.name = "TestPlaceBtn"
	_test_place_btn.text = "Place: %s (%d Ribbons)  ▸" % [_ordinal(_test_place), Progression.get_ribbons_for_place(_test_place)]
	_test_place_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_test_place_btn.custom_minimum_size = Vector2(0, 36)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_test_place_btn, false, _font_sans, 12)
	_test_place_btn.pressed.connect(_on_cycle_test_place)
	race_hb.add_child(_test_place_btn)

	_test_award_btn = Button.new()
	_test_award_btn.name = "TestAwardFinishBtn"
	_test_award_btn.text = "Finish Race"
	_test_award_btn.custom_minimum_size = Vector2(148, 36)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_test_award_btn, _font_sans, 12)
	_test_award_btn.pressed.connect(_on_test_award_finish)
	race_hb.add_child(_test_award_btn)

	# Row 2: +100 Ribbons | Show Standard locks switch | Reset Progress
	var util_hb: HBoxContainer = HBoxContainer.new()
	util_hb.add_theme_constant_override("separation", 8)
	vb.add_child(util_hb)

	_test_add_ribbons_btn = Button.new()
	_test_add_ribbons_btn.name = "TestAddRibbonsBtn"
	_test_add_ribbons_btn.text = "+100 Ribbons"
	_test_add_ribbons_btn.custom_minimum_size = Vector2(148, 36)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_test_add_ribbons_btn, false, _font_sans, 12)
	_test_add_ribbons_btn.pressed.connect(_on_test_add_ribbons)
	util_hb.add_child(_test_add_ribbons_btn)

	_test_locks_btn = Button.new()
	_test_locks_btn.name = "TestShowLocksBtn"
	_test_locks_btn.text = "Show Standard locks in wardrobe: %s" % ("ON" if prog.show_standard_locks else "OFF")
	_test_locks_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_test_locks_btn.custom_minimum_size = Vector2(0, 36)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_test_locks_btn, prog.show_standard_locks, _font_sans, 12)
	_test_locks_btn.pressed.connect(_on_test_toggle_locks)
	util_hb.add_child(_test_locks_btn)

	_test_reset_btn = Button.new()
	_test_reset_btn.name = "TestResetProgressBtn"
	_test_reset_btn.text = "Reset Progress"
	_test_reset_btn.custom_minimum_size = Vector2(148, 36)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_test_reset_btn, false, _font_sans, 12)
	_test_reset_btn.pressed.connect(_open_reset_modal)
	util_hb.add_child(_test_reset_btn)


func _wire_focus_chains() -> void:
	var vertical_rows: Array[Array] = []
	if _back_btn != null:
		vertical_rows.append([_back_btn])
	for b: Button in _craft_buttons:
		vertical_rows.append([b])
	for i: int in range(0, _collection_cards.size(), 2):
		var col_row: Array = [_collection_cards[i]]
		if i + 1 < _collection_cards.size():
			col_row.append(_collection_cards[i + 1])
		vertical_rows.append(col_row)
	if _test_prince_btn != null and _test_place_btn != null and _test_award_btn != null:
		vertical_rows.append([_test_prince_btn, _test_place_btn, _test_award_btn])
	if _test_add_ribbons_btn != null and _test_locks_btn != null and _test_reset_btn != null:
		vertical_rows.append([_test_add_ribbons_btn, _test_locks_btn, _test_reset_btn])

	var row_count: int = vertical_rows.size()
	for r: int in range(row_count):
		var row: Array = vertical_rows[r]
		var prev_row: Array = vertical_rows[(r - 1 + row_count) % row_count]
		var next_row: Array = vertical_rows[(r + 1) % row_count]
		for c: int in range(row.size()):
			var ctrl: Control = row[c] as Control
			if row.size() > 1:
				var left_c: Control = row[(c - 1 + row.size()) % row.size()] as Control
				var right_c: Control = row[(c + 1) % row.size()] as Control
				ctrl.focus_neighbor_left = ctrl.get_path_to(left_c)
				ctrl.focus_neighbor_right = ctrl.get_path_to(right_c)
			var up_c: Control = prev_row[mini(c, prev_row.size() - 1)] as Control
			var down_c: Control = next_row[mini(c, next_row.size() - 1)] as Control
			ctrl.focus_neighbor_top = ctrl.get_path_to(up_c)
			ctrl.focus_neighbor_bottom = ctrl.get_path_to(down_c)


func _find_focus_control_by_name(target_name: String) -> Control:
	var candidates: Array[Control] = []
	if _back_btn != null:
		candidates.append(_back_btn)
	for b: Button in _craft_buttons:
		candidates.append(b)
	for cc: Control in _collection_cards:
		candidates.append(cc)
	for tb: Control in [_test_prince_btn, _test_place_btn, _test_award_btn, _test_add_ribbons_btn, _test_locks_btn, _test_reset_btn]:
		if tb != null:
			candidates.append(tb)
	for c: Control in candidates:
		if is_instance_valid(c) and c.name == target_name:
			return c
	return null


func _make_badge(text_str: String, bg_col: Color, border_col: Color, text_col: Color) -> PanelContainer:
	var pc: PanelContainer = PanelContainer.new()
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_box(bg_col, border_col, 1, 6, 8.0, 2.0))
	var lbl: Label = Label.new()
	lbl.text = text_str
	_apply_sans(lbl, 11, text_col)
	pc.add_child(lbl)
	return pc


func _ordinal(place: int) -> String:
	match place:
		1:
			return "1st"
		2:
			return "2nd"
		3:
			return "3rd"
		_:
			return "%dth" % place


func _save_current_progression(prog: Progression) -> void:
	var sm: Node = _get_save_manager()
	if sm != null and sm.has_method("save_progression"):
		sm.call("save_progression", prog)
	else:
		prog.save_to_file()


func _on_level_up_pressed(craft_id: String) -> void:
	var prog: Progression = _get_progression()
	var res: Dictionary = prog.level_up(craft_id)
	if not bool(res.get("ok", false)):
		_show_toast(String(res.get("reason", "Cannot level up yet.")))
		return
	_save_current_progression(prog)
	var def: Dictionary = Progression.get_prince_definition(craft_id)
	var cname: String = String(def.get("display_name", craft_id.capitalize()))
	var tier_name: String = OutfitTiers.display_label(String(res.get("tier", "")))
	_refresh_view("LevelUpBtn_%s" % craft_id)
	_show_toast("%s leveled up to %s!" % [cname, tier_name])


func _on_cycle_test_prince() -> void:
	var all_princes: Array[Dictionary] = Progression.get_all_princes()
	if all_princes.is_empty():
		return
	_test_prince_index = (_test_prince_index + 1) % all_princes.size()
	_refresh_view("TestPrinceBtn")


func _on_cycle_test_place() -> void:
	_test_place = (_test_place % 8) + 1
	_refresh_view("TestPlaceBtn")


func _on_test_award_finish() -> void:
	var prog: Progression = _get_progression()
	var all_princes: Array[Dictionary] = Progression.get_all_princes()
	var pid: String = String(all_princes[_test_prince_index].get("id", "tailor")) if not all_princes.is_empty() else "tailor"
	var res: Dictionary = prog.debug_award_finish(_test_place, pid)
	if not bool(res.get("ok", false)):
		_show_toast(String(res.get("error", "Not available in Standard mode.")))
		return
	_save_current_progression(prog)
	var total_r: int = int(res.get("total_ribbons_awarded", 0))
	var bonus_r: int = int(res.get("bonus_ribbons", 0))
	var msg: String = "%s place: +%d Ribbons" % [_ordinal(_test_place), total_r]
	if bool(res.get("prince_awarded", false)):
		var pname: String = String(Progression.get_prince_definition(pid).get("display_name", pid))
		msg += ", +1 %s" % pname
	elif bonus_r > 0:
		msg += " (incl. +%d extra-prince bonus)" % bonus_r
	_refresh_view("TestAwardFinishBtn")
	_show_toast(msg)


func _on_test_add_ribbons() -> void:
	var prog: Progression = _get_progression()
	var res: Dictionary = prog.debug_add_ribbons(100)
	if not bool(res.get("ok", false)):
		_show_toast(String(res.get("error", "Not available in Standard mode.")))
		return
	_save_current_progression(prog)
	_refresh_view("TestAddRibbonsBtn")
	_show_toast("+100 Royal Ribbons")


func _on_test_toggle_locks() -> void:
	var prog: Progression = _get_progression()
	var res: Dictionary = prog.debug_set_show_standard_locks(not prog.show_standard_locks)
	if not bool(res.get("ok", false)):
		_show_toast(String(res.get("error", "Not available in Standard mode.")))
		return
	_save_current_progression(prog)
	_refresh_view("TestShowLocksBtn")
	_show_toast("Wardrobe Standard locks: %s" % ("ON" if prog.show_standard_locks else "OFF"))


func _open_reset_modal() -> void:
	if _reset_modal == null:
		return
	_reset_modal.visible = true
	if _reset_keep_btn != null:
		_reset_keep_btn.grab_focus()


func _close_reset_modal() -> void:
	if _reset_modal != null:
		_reset_modal.visible = false
	if _test_reset_btn != null and _test_reset_btn.is_visible_in_tree():
		_test_reset_btn.grab_focus()


func _on_confirm_reset_progress() -> void:
	if _reset_modal != null:
		_reset_modal.visible = false
	var prog: Progression = _get_progression()
	var res: Dictionary = prog.debug_reset()
	if not bool(res.get("ok", false)):
		_show_toast(String(res.get("error", "Not available in Standard mode.")))
		return
	_save_current_progression(prog)
	_refresh_view("TestResetProgressBtn")
	_show_toast("Progress reset to zero")


func _on_back_pressed() -> void:
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), MAIN_MENU_SCENE)
	if err != OK:
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _show_toast(msg: String) -> void:
	if _toast_label == null or _toast_panel == null:
		return
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_panel.modulate.a = 1.0
	_toast_timer = TOAST_DURATION_SEC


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
