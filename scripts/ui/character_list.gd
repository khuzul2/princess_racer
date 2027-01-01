extends Node3D

const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
const CREATION_WIZARD_SCENE: String = "res://scenes/ui/princess_creation_wizard.tscn"
const CHARACTER_CREATOR_SCENE: String = "res://scenes/ui/character_creator.tscn"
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

var _font_serif: Font = null
var _font_sans: Font = null
var _stage_backdrop: RoyalStageBackdrop = null

var _back_btn: Button = null
var _new_btn: Button = null
var _count_label: Label = null
var _scroll: ScrollContainer = null
var _cards_vbox: VBoxContainer = null
var _card_rows: Array[Dictionary] = []

var _new_modal: ColorRect = null
var _new_name_edit: LineEdit = null
var _new_error_label: Label = null
var _new_cancel_btn: Button = null
var _new_confirm_btn: Button = null

var _delete_modal: ColorRect = null
var _delete_msg_label: Label = null
var _delete_keep_btn: Button = null
var _delete_confirm_btn: Button = null
var _pending_delete_id: String = ""
var _pending_delete_name: String = ""

var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var loader: RoyalLoadingScreen = RoyalLoadingScreen.get_active(get_tree())
	if loader != null:
		loader.begin_scene_build(self)
		loader.set_stage("Opening Royal Roster...", 0.35, 0.90)

	_load_fonts()
	_setup_environment()
	_setup_stage_backdrop()
	_build_ui()
	_apply_active_atmosphere()
	_refresh_roster_cards()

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
	var modal_open: bool = (_delete_modal != null and _delete_modal.visible) or (_new_modal != null and _new_modal.visible)
	if not modal_open:
		return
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


func _handle_cancel() -> void:
	if _delete_modal != null and _delete_modal.visible:
		_close_delete_modal()
		return
	if _new_modal != null and _new_modal.visible:
		_close_new_modal()
		return
	_on_back_pressed()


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
	var sm: Node = get_node_or_null("/root/SaveManager")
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
	outer.add_theme_constant_override("margin_left", 160)
	outer.add_theme_constant_override("margin_right", 160)
	outer.add_theme_constant_override("margin_top", 56)
	outer.add_theme_constant_override("margin_bottom", 56)
	_root_control.add_child(outer)

	var main_panel: PanelContainer = PanelContainer.new()
	main_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_panel.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(24.0, 22.0, false))
	outer.add_child(main_panel)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 14)
	main_panel.add_child(root_vb)

	# Header bar: Back | Title + count | New princess
	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 14)
	top_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vb.add_child(top_hb)

	_back_btn = Button.new()
	_back_btn.text = "←  Back"
	_back_btn.custom_minimum_size = Vector2(116, 40)
	_back_btn.tooltip_text = "Return to Main Menu (Esc)"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_back_btn, false, _font_sans, 13)
	_back_btn.pressed.connect(_on_back_pressed)
	top_hb.add_child(_back_btn)

	var title_vb: VBoxContainer = VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 2)
	top_hb.add_child(title_vb)

	var title_lbl: Label = Label.new()
	title_lbl.text = "Princesses"
	_apply_serif(title_lbl, 22, COL_GOLD_TEXT)
	title_vb.add_child(title_lbl)

	_count_label = Label.new()
	_count_label.text = "Choose whose turn it is"
	_apply_sans(_count_label, 12, COL_MUTED_TEXT)
	title_vb.add_child(_count_label)

	_new_btn = Button.new()
	_new_btn.text = "+  New princess"
	_new_btn.custom_minimum_size = Vector2(168, 40)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_new_btn, _font_sans, 13)
	_new_btn.pressed.connect(_open_new_modal)
	top_hb.add_child(_new_btn)

	root_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# Scrollable princess cards list
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(_scroll)

	_cards_vbox = VBoxContainer.new()
	_cards_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_vbox.add_theme_constant_override("separation", 10)
	_scroll.add_child(_cards_vbox)

	root_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	var hint_lbl: Label = Label.new()
	hint_lbl.text = "Each princess keeps her own looks, atmosphere, name and mounts.  •  Esc / B to return"
	_apply_sans(hint_lbl, 11, COL_MUTED_TEXT)
	root_vb.add_child(hint_lbl)

	# Toast pill
	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -240.0
	_toast_panel.offset_top = -50.0
	_toast_panel.offset_right = 240.0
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

	_build_new_modal()
	_build_delete_modal()


func _build_new_modal() -> void:
	_new_modal = ColorRect.new()
	_new_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_new_modal.color = Color(0.03, 0.02, 0.05, 0.66)
	_new_modal.visible = false
	_root_control.add_child(_new_modal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_new_modal.add_child(center)

	var dlg: PanelContainer = PanelContainer.new()
	dlg.custom_minimum_size = Vector2(460, 0)
	dlg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 14, 24.0, 22.0, 16)
	)
	center.add_child(dlg)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	dlg.add_child(vb)

	var ttl: Label = Label.new()
	ttl.text = "New Princess"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(ttl, 18, COL_GOLD_TEXT)
	vb.add_child(ttl)

	var msg: Label = Label.new()
	msg.text = "Choose a name for your new princess (Free mode, up to 24 characters)."
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(msg, 13, COL_IVORY_TEXT)
	vb.add_child(msg)

	_new_name_edit = LineEdit.new()
	_new_name_edit.placeholder_text = "Princess Name"
	_new_name_edit.max_length = CharacterRoster.MAX_NAME_LENGTH
	_new_name_edit.custom_minimum_size = Vector2(0, 40)
	if _font_sans != null:
		_new_name_edit.add_theme_font_override("font", _font_sans)
	_new_name_edit.add_theme_font_size_override("font_size", 14)
	_new_name_edit.add_theme_color_override("font_color", COL_IVORY_TEXT)
	_new_name_edit.add_theme_color_override("font_placeholder_color", COL_MUTED_TEXT)
	_new_name_edit.add_theme_stylebox_override(
		"normal",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 8, 12.0, 6.0)
	)
	_new_name_edit.add_theme_stylebox_override(
		"focus",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_HOVER_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 2, 8, 12.0, 6.0)
	)
	_new_name_edit.text_submitted.connect(func(_t: String) -> void: _on_confirm_new_princess())
	vb.add_child(_new_name_edit)

	_new_error_label = Label.new()
	_new_error_label.text = ""
	_new_error_label.visible = false
	_new_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_new_error_label, 12, Color(0.98, 0.56, 0.62, 1.0))
	vb.add_child(_new_error_label)

	var btn_hb: HBoxContainer = HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 10)
	vb.add_child(btn_hb)

	_new_cancel_btn = Button.new()
	_new_cancel_btn.text = "Cancel"
	_new_cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_new_cancel_btn.custom_minimum_size = Vector2(0, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_new_cancel_btn, false, _font_sans, 13)
	_new_cancel_btn.pressed.connect(_close_new_modal)
	btn_hb.add_child(_new_cancel_btn)

	_new_confirm_btn = Button.new()
	_new_confirm_btn.text = "Create"
	_new_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_new_confirm_btn.custom_minimum_size = Vector2(0, 38)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_new_confirm_btn, _font_sans, 13)
	_new_confirm_btn.pressed.connect(_on_confirm_new_princess)
	btn_hb.add_child(_new_confirm_btn)

	_new_name_edit.focus_neighbor_top = _new_name_edit.get_path_to(_new_name_edit)
	_new_name_edit.focus_neighbor_left = _new_name_edit.get_path_to(_new_name_edit)
	_new_name_edit.focus_neighbor_right = _new_name_edit.get_path_to(_new_name_edit)
	_new_name_edit.focus_neighbor_bottom = _new_name_edit.get_path_to(_new_confirm_btn)
	_new_name_edit.focus_next = _new_name_edit.get_path_to(_new_cancel_btn)
	_new_name_edit.focus_previous = _new_name_edit.get_path_to(_new_confirm_btn)

	_new_cancel_btn.focus_neighbor_top = _new_cancel_btn.get_path_to(_new_name_edit)
	_new_cancel_btn.focus_neighbor_bottom = _new_cancel_btn.get_path_to(_new_cancel_btn)
	_new_cancel_btn.focus_neighbor_left = _new_cancel_btn.get_path_to(_new_confirm_btn)
	_new_cancel_btn.focus_neighbor_right = _new_cancel_btn.get_path_to(_new_confirm_btn)
	_new_cancel_btn.focus_next = _new_cancel_btn.get_path_to(_new_confirm_btn)
	_new_cancel_btn.focus_previous = _new_cancel_btn.get_path_to(_new_name_edit)

	_new_confirm_btn.focus_neighbor_top = _new_confirm_btn.get_path_to(_new_name_edit)
	_new_confirm_btn.focus_neighbor_bottom = _new_confirm_btn.get_path_to(_new_confirm_btn)
	_new_confirm_btn.focus_neighbor_left = _new_confirm_btn.get_path_to(_new_cancel_btn)
	_new_confirm_btn.focus_neighbor_right = _new_confirm_btn.get_path_to(_new_cancel_btn)
	_new_confirm_btn.focus_next = _new_confirm_btn.get_path_to(_new_name_edit)
	_new_confirm_btn.focus_previous = _new_confirm_btn.get_path_to(_new_cancel_btn)


func _build_delete_modal() -> void:
	_delete_modal = ColorRect.new()
	_delete_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_delete_modal.color = Color(0.03, 0.02, 0.05, 0.66)
	_delete_modal.visible = false
	_root_control.add_child(_delete_modal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_delete_modal.add_child(center)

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
	ttl.text = "Delete Princess?"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(ttl, 18, COL_GOLD_TEXT)
	vb.add_child(ttl)

	_delete_msg_label = Label.new()
	_delete_msg_label.text = ""
	_delete_msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_delete_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_delete_msg_label, 13, COL_IVORY_TEXT)
	vb.add_child(_delete_msg_label)

	var btn_hb: HBoxContainer = HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 10)
	vb.add_child(btn_hb)

	_delete_keep_btn = Button.new()
	_delete_keep_btn.text = "Keep"
	_delete_keep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_delete_keep_btn.custom_minimum_size = Vector2(0, 40)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_delete_keep_btn, _font_sans, 13)
	_delete_keep_btn.pressed.connect(_close_delete_modal)
	btn_hb.add_child(_delete_keep_btn)

	_delete_confirm_btn = Button.new()
	_delete_confirm_btn.text = "Delete"
	_delete_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_delete_confirm_btn.custom_minimum_size = Vector2(0, 40)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_delete_confirm_btn, true, _font_sans, 13)
	_delete_confirm_btn.pressed.connect(_on_confirm_delete_princess)
	btn_hb.add_child(_delete_confirm_btn)

	_delete_keep_btn.focus_neighbor_left = _delete_keep_btn.get_path_to(_delete_confirm_btn)
	_delete_keep_btn.focus_neighbor_right = _delete_keep_btn.get_path_to(_delete_confirm_btn)
	_delete_keep_btn.focus_neighbor_top = _delete_keep_btn.get_path_to(_delete_keep_btn)
	_delete_keep_btn.focus_neighbor_bottom = _delete_keep_btn.get_path_to(_delete_keep_btn)
	_delete_keep_btn.focus_next = _delete_keep_btn.get_path_to(_delete_confirm_btn)
	_delete_keep_btn.focus_previous = _delete_keep_btn.get_path_to(_delete_confirm_btn)

	_delete_confirm_btn.focus_neighbor_left = _delete_confirm_btn.get_path_to(_delete_keep_btn)
	_delete_confirm_btn.focus_neighbor_right = _delete_confirm_btn.get_path_to(_delete_keep_btn)
	_delete_confirm_btn.focus_neighbor_top = _delete_confirm_btn.get_path_to(_delete_confirm_btn)
	_delete_confirm_btn.focus_neighbor_bottom = _delete_confirm_btn.get_path_to(_delete_confirm_btn)
	_delete_confirm_btn.focus_next = _delete_confirm_btn.get_path_to(_delete_keep_btn)
	_delete_confirm_btn.focus_previous = _delete_confirm_btn.get_path_to(_delete_keep_btn)


func _refresh_roster_cards() -> void:
	for ch: Node in _cards_vbox.get_children():
		_cards_vbox.remove_child(ch)
		ch.queue_free()
	_card_rows.clear()

	var sm: Node = get_node_or_null("/root/SaveManager")
	var entries: Array[Dictionary] = []
	if sm != null and sm.has_method("list_characters"):
		entries = sm.call("list_characters") as Array[Dictionary]

	var total: int = entries.size()
	var finished_count: int = 0
	for e: Dictionary in entries:
		if bool(e.get("finished", true)):
			finished_count += 1
	if _count_label != null:
		_count_label.text = "%d %s  •  Choose whose turn it is" % [total, "Princess" if total == 1 else "Princesses"]

	var active_play_btn: Button = null
	for entry: Dictionary in entries:
		var is_fin: bool = bool(entry.get("finished", true))
		var can_delete: bool = total > 1 and ((not is_fin) or finished_count > 1)
		var row: Dictionary = _create_princess_card(entry, can_delete)
		_card_rows.append(row)
		if bool(entry.get("is_active", false)):
			active_play_btn = row["play_btn"] as Button

	_wire_focus_chains()
	if active_play_btn != null:
		active_play_btn.grab_focus()
	elif not _card_rows.is_empty():
		(_card_rows[0]["play_btn"] as Button).grab_focus()
	elif _new_btn != null:
		_new_btn.grab_focus()


func _create_princess_card(entry: Dictionary, can_delete: bool) -> Dictionary:
	var char_id: String = String(entry.get("id", ""))
	var pname: String = String(entry.get("name", "Princess Aurelia"))
	var mode_raw: String = String(entry.get("mode", "free"))
	var mode_label: String = "Free" if mode_raw.to_lower() == "free" else mode_raw.capitalize()
	var is_finished: bool = bool(entry.get("finished", true))
	var creation_step: int = clampi(int(entry.get("creation_step", 1)), 1, 6)
	var is_active: bool = bool(entry.get("is_active", false)) and is_finished
	var ground_name: String = _resolve_mount_name(String(entry.get("ground_mount_id", "mount_horse")), "Royal Courser")
	var sky_name: String = _resolve_mount_name(String(entry.get("flying_mount_id", "mount_pegasus")), "Celestial Pegasus")

	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card_bg: Color = RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BG if is_active else RoyalAtelierThemeBuilder.GLASS_CARD_BG
	var card_border: Color = RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BORDER if is_active else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER
	var border_w: int = 2 if is_active else 1
	card.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(card_bg, card_border, border_w, 11, 18.0, 14.0, 6 if is_active else 0)
	)
	_cards_vbox.add_child(card)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(hb)

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 4)
	hb.add_child(info_vb)

	var title_hb: HBoxContainer = HBoxContainer.new()
	title_hb.add_theme_constant_override("separation", 8)
	info_vb.add_child(title_hb)

	var name_lbl: Label = Label.new()
	name_lbl.text = pname
	_apply_serif(name_lbl, 17, COL_GOLD_TEXT if is_active else COL_IVORY_TEXT)
	title_hb.add_child(name_lbl)

	if is_active:
		title_hb.add_child(_make_badge("Active", Color(0.58, 0.16, 0.30, 0.94), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, COL_GOLD_TEXT))
	elif not is_finished:
		title_hb.add_child(_make_badge("Unfinished  •  Step %d of 6" % creation_step, Color(0.36, 0.22, 0.12, 0.92), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, COL_GOLD_TEXT))

	title_hb.add_child(_make_badge(mode_label, Color(0.14, 0.10, 0.18, 0.86), RoyalAtelierThemeBuilder.GLASS_DIVIDER, COL_MUTED_TEXT))

	var mounts_lbl: Label = Label.new()
	if is_finished:
		mounts_lbl.text = "Ground: %s  •  Sky: %s" % [ground_name, sky_name]
	else:
		mounts_lbl.text = "Creation in progress — continue to finish her setup"
	_apply_sans(mounts_lbl, 12, COL_IVORY_TEXT if is_active else COL_MUTED_TEXT)
	info_vb.add_child(mounts_lbl)

	var actions_hb: HBoxContainer = HBoxContainer.new()
	actions_hb.add_theme_constant_override("separation", 8)
	actions_hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(actions_hb)

	var play_btn: Button = Button.new()
	play_btn.text = "Play" if is_finished else "Continue"
	play_btn.custom_minimum_size = Vector2(104, 38)
	if is_active or not is_finished:
		RoyalAtelierThemeBuilder.apply_emerald_cta_button(play_btn, _font_sans, 13)
	else:
		RoyalAtelierThemeBuilder.apply_glass_pill_button(play_btn, false, _font_sans, 13)
	if is_finished:
		play_btn.pressed.connect(func() -> void: _on_play_pressed(char_id))
	else:
		play_btn.pressed.connect(func() -> void: _on_continue_unfinished_pressed(char_id, creation_step))
	actions_hb.add_child(play_btn)

	var del_btn: Button = Button.new()
	del_btn.text = "Delete"
	del_btn.custom_minimum_size = Vector2(96, 38)
	del_btn.disabled = not can_delete
	del_btn.focus_mode = Control.FOCUS_ALL if can_delete else Control.FOCUS_NONE
	if not can_delete:
		del_btn.tooltip_text = "The last remaining princess cannot be deleted."
	RoyalAtelierThemeBuilder.apply_glass_pill_button(del_btn, false, _font_sans, 12)
	if not can_delete:
		del_btn.add_theme_color_override("font_disabled_color", RoyalAtelierThemeBuilder.GLASS_TEXT_LOCKED)
	del_btn.pressed.connect(func() -> void: _open_delete_modal(char_id, pname))
	actions_hb.add_child(del_btn)

	return {
		"id": char_id,
		"name": pname,
		"play_btn": play_btn,
		"delete_btn": del_btn,
	}


func _make_badge(text_str: String, bg_col: Color, border_col: Color, text_col: Color) -> PanelContainer:
	var pc: PanelContainer = PanelContainer.new()
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_box(bg_col, border_col, 1, 6, 8.0, 2.0))
	var lbl: Label = Label.new()
	lbl.text = text_str
	_apply_sans(lbl, 11, text_col)
	pc.add_child(lbl)
	return pc


func _wire_focus_chains() -> void:
	if _back_btn != null and _new_btn != null:
		_back_btn.focus_neighbor_right = _back_btn.get_path_to(_new_btn)
		_new_btn.focus_neighbor_left = _new_btn.get_path_to(_back_btn)

	var count: int = _card_rows.size()
	if count == 0:
		return

	var first_play: Button = _card_rows[0]["play_btn"] as Button
	if _back_btn != null:
		_back_btn.focus_neighbor_bottom = _back_btn.get_path_to(first_play)
	if _new_btn != null:
		_new_btn.focus_neighbor_bottom = _new_btn.get_path_to(first_play)

	for i: int in range(count):
		var play_b: Button = _card_rows[i]["play_btn"] as Button
		var del_b: Button = _card_rows[i]["delete_btn"] as Button
		var del_enabled: bool = not del_b.disabled

		if del_enabled:
			play_b.focus_neighbor_right = play_b.get_path_to(del_b)
			del_b.focus_neighbor_left = del_b.get_path_to(play_b)

		if i == 0:
			if _back_btn != null:
				play_b.focus_neighbor_top = play_b.get_path_to(_back_btn)
			if del_enabled and _new_btn != null:
				del_b.focus_neighbor_top = del_b.get_path_to(_new_btn)
		else:
			var prev_play: Button = _card_rows[i - 1]["play_btn"] as Button
			var prev_del: Button = _card_rows[i - 1]["delete_btn"] as Button
			play_b.focus_neighbor_top = play_b.get_path_to(prev_play)
			if del_enabled:
				del_b.focus_neighbor_top = del_b.get_path_to(prev_del if not prev_del.disabled else prev_play)

		if i < count - 1:
			var next_play: Button = _card_rows[i + 1]["play_btn"] as Button
			var next_del: Button = _card_rows[i + 1]["delete_btn"] as Button
			play_b.focus_neighbor_bottom = play_b.get_path_to(next_play)
			if del_enabled:
				del_b.focus_neighbor_bottom = del_b.get_path_to(next_del if not next_del.disabled else next_play)


func _resolve_mount_name(mount_id: String, fallback: String) -> String:
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb != null and wdb.has_method("get_mount") and not mount_id.is_empty():
		var res: Variant = wdb.call("get_mount", StringName(mount_id))
		if res is Resource and (res as Resource).get("display_name") != null:
			var dn: String = str((res as Resource).get("display_name")).strip_edges()
			if not dn.is_empty():
				return dn
	return fallback if mount_id.is_empty() else mount_id


func _open_new_modal() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	var prev_id: String = String(sm.call("get_active_character_id")) if (sm != null and sm.has_method("get_active_character_id")) else ""
	if sm != null:
		sm.set("creation_wizard_state", {
			"active": true,
			"char_id": "",
			"step": 1,
			"previous_active_id": prev_id,
		})
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), CREATION_WIZARD_SCENE)
	if err != OK:
		get_tree().change_scene_to_file(CREATION_WIZARD_SCENE)


func _on_continue_unfinished_pressed(char_id: String, saved_step: int) -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null or not sm.has_method("resume_unfinished_character"):
		return
	var prev_id: String = String(sm.call("get_active_character_id")) if sm.has_method("get_active_character_id") else ""
	var res: Dictionary = sm.call("resume_unfinished_character", char_id) as Dictionary
	if not bool(res.get("ok", false)):
		_show_toast(String(res.get("error", "Could not resume princess.")))
		return
	var entry: Dictionary = res.get("entry", {}) as Dictionary
	var step_num: int = clampi(int(entry.get("creation_step", saved_step)), 1, 6)
	sm.set("creation_wizard_state", {
		"active": true,
		"char_id": char_id,
		"step": step_num,
		"previous_active_id": prev_id,
	})
	var target_scene: String = CHARACTER_CREATOR_SCENE if (step_num == 2 or step_num == 3) else CREATION_WIZARD_SCENE
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), target_scene)
	if err != OK:
		get_tree().change_scene_to_file(target_scene)


func _close_new_modal() -> void:
	if _new_modal != null:
		_new_modal.visible = false
	if _new_btn != null:
		_new_btn.grab_focus()


func _on_confirm_new_princess() -> void:
	var raw: String = _new_name_edit.text if _new_name_edit != null else ""
	var check: Dictionary = CharacterRoster.validate_name(raw)
	if not bool(check["ok"]):
		_new_error_label.text = String(check["error"])
		_new_error_label.visible = true
		_new_name_edit.grab_focus()
		return

	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null or not sm.has_method("create_character"):
		_new_error_label.text = "Save system unavailable."
		_new_error_label.visible = true
		return

	var res: Dictionary = sm.call("create_character", String(check["name"]), CharacterRoster.DEFAULT_MODE) as Dictionary
	if not bool(res.get("ok", false)):
		_new_error_label.text = String(res.get("error", "Could not create princess."))
		_new_error_label.visible = true
		return

	_new_modal.visible = false
	_apply_active_atmosphere()
	_refresh_roster_cards()
	_show_toast("Created %s (Active)" % String(res.get("name", "")))


func _open_delete_modal(char_id: String, pname: String) -> void:
	_pending_delete_id = char_id
	_pending_delete_name = pname
	_delete_msg_label.text = "Remove %s from your princess list?\nHer files will be safely moved to the deleted archive." % pname
	_delete_modal.visible = true
	_delete_keep_btn.grab_focus()


func _restore_list_focus(preferred_id: String = "") -> void:
	if not preferred_id.is_empty():
		for row: Dictionary in _card_rows:
			if String(row.get("id", "")) == preferred_id:
				var btn: Button = row.get("play_btn") as Button
				if btn != null and btn.is_visible_in_tree():
					btn.grab_focus()
					return
	if not _card_rows.is_empty():
		var first_btn: Button = _card_rows[0].get("play_btn") as Button
		if first_btn != null and first_btn.is_visible_in_tree():
			first_btn.grab_focus()
			return
	if _back_btn != null and _back_btn.is_visible_in_tree():
		_back_btn.grab_focus()


func _close_delete_modal() -> void:
	var prev_id: String = _pending_delete_id
	_pending_delete_id = ""
	_pending_delete_name = ""
	if _delete_modal != null:
		_delete_modal.visible = false
	_restore_list_focus(prev_id)


func _on_confirm_delete_princess() -> void:
	var target_id: String = _pending_delete_id
	var target_name: String = _pending_delete_name
	_pending_delete_id = ""
	_pending_delete_name = ""
	_delete_modal.visible = false

	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null or not sm.has_method("delete_character"):
		_restore_list_focus(target_id)
		return
	var res: Dictionary = sm.call("delete_character", target_id) as Dictionary
	if not bool(res.get("ok", false)):
		_show_toast(String(res.get("error", "Could not delete princess.")))
		_restore_list_focus(target_id)
		return

	_apply_active_atmosphere()
	_refresh_roster_cards()
	_show_toast("Moved %s to deleted archive" % target_name)


func _on_play_pressed(char_id: String) -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("switch_character"):
		var current_id: String = String(sm.call("get_active_character_id")) if sm.has_method("get_active_character_id") else ""
		if char_id != current_id:
			var err: Error = sm.call("switch_character", char_id) as Error
			if err != OK:
				_show_toast("Could not switch princess (error %d)" % err)
				return
	_on_back_pressed()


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
