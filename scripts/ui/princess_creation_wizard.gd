extends Node3D

const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
const CHARACTER_LIST_SCENE: String = "res://scenes/ui/character_list.tscn"
const CHARACTER_CREATOR_SCENE: String = "res://scenes/ui/character_creator.tscn"
const FONT_SERIF_PATH: String = "res://scenes/ui/fonts/Cinzel-Bold.ttf"
const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"

# Preload castle and starter mount textures so Godot includes them in exported builds.
const CASTLE_TEX_PALACE: Texture2D = preload("res://scenes/ui/art/castles/castle_palace.jpg")
const CASTLE_TEX_TOWER: Texture2D = preload("res://scenes/ui/art/castles/castle_tower.jpg")
const CASTLE_TEX_COTTAGE: Texture2D = preload("res://scenes/ui/art/castles/castle_cottage.jpg")

const MOUNT_TEX_PONY: Texture2D = preload("res://scenes/ui/art/cards/mount_pony.png")
const MOUNT_TEX_HORSE: Texture2D = preload("res://scenes/ui/art/cards/mount_horse.png")
const MOUNT_TEX_UNICORN: Texture2D = preload("res://scenes/ui/art/cards/mount_unicorn.png")
const MOUNT_TEX_KIRIN: Texture2D = preload("res://scenes/ui/art/cards/mount_kirin.png")
const MOUNT_TEX_LION: Texture2D = preload("res://scenes/ui/art/cards/mount_lion.png")
const MOUNT_TEX_PEGASUS: Texture2D = preload("res://scenes/ui/art/cards/mount_pegasus.png")
const MOUNT_TEX_GRIFFIN: Texture2D = preload("res://scenes/ui/art/cards/mount_griffin.png")
const MOUNT_TEX_WYVERN: Texture2D = preload("res://scenes/ui/art/cards/mount_wyvern.png")
const MOUNT_TEX_ALICORN: Texture2D = preload("res://scenes/ui/art/cards/mount_alicorn.png")
const MOUNT_TEX_DRAGON: Texture2D = preload("res://scenes/ui/art/cards/mount_dragon.png")

const COL_GOLD_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD
const COL_IVORY_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN
const COL_MUTED_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED
const COL_TEXT_SHADOW: Color = Color(0.06, 0.02, 0.05, 0.82)
const TOAST_DURATION_SEC: float = 3.6

const CASTLE_OPTIONS: Array[Dictionary] = [
	{"id": "palace", "title": "Royal Palace", "desc": "A formal garden with a great city behind.", "tex": CASTLE_TEX_PALACE},
	{"id": "tower", "title": "Starlight Tower", "desc": "A tall stone tower on a floating island.", "tex": CASTLE_TEX_TOWER},
	{"id": "cottage", "title": "Rose Cottage", "desc": "A cosy thatched home with a garden and a stable.", "tex": CASTLE_TEX_COTTAGE},
]

const GROUND_MOUNT_OPTIONS: Array[Dictionary] = [
	{"id": "mount_pony", "fallback": "Royal Pony", "desc": "Agile, quick-turning companion.", "tex": MOUNT_TEX_PONY},
	{"id": "mount_kirin", "fallback": "Celestial Kirin", "desc": "High-leaping, nimble dragon-stag.", "tex": MOUNT_TEX_KIRIN},
	{"id": "mount_unicorn", "fallback": "Starhorn Unicorn", "desc": "Balanced stride with arcane poise.", "tex": MOUNT_TEX_UNICORN},
	{"id": "mount_lion", "fallback": "Sun-Mane Royal Lion", "desc": "Powerful, steady feline runner.", "tex": MOUNT_TEX_LION},
	{"id": "mount_horse", "fallback": "Royal Courser", "desc": "Fastest top speed and longest sprint.", "tex": MOUNT_TEX_HORSE},
]

const FLYING_MOUNT_OPTIONS: Array[Dictionary] = [
	{"id": "mount_pegasus", "fallback": "Celestial Pegasus", "desc": "Fastest climb and tightest bank turns.", "tex": MOUNT_TEX_PEGASUS},
	{"id": "mount_griffin", "fallback": "Suncrest Griffin", "desc": "Agile diver with crisp sky-drift control.", "tex": MOUNT_TEX_GRIFFIN},
	{"id": "mount_alicorn", "fallback": "Astral Alicorn", "desc": "Balanced winged steed for any sky course.", "tex": MOUNT_TEX_ALICORN},
	{"id": "mount_wyvern", "fallback": "Stormscale Wyvern", "desc": "Heavy drake built for sustained speed.", "tex": MOUNT_TEX_WYVERN},
	{"id": "mount_dragon", "fallback": "Sovereign Dragon", "desc": "Top cruise speed and longest sprint.", "tex": MOUNT_TEX_DRAGON},
]

@onready var _world_env: WorldEnvironment = %WorldEnvironment
@onready var _key_light: DirectionalLight3D = %KeyLight
@onready var _rim_light: OmniLight3D = %StageRimGlow
@onready var _camera: Camera3D = %Camera3D
@onready var _root_control: Control = %RootControl

var _font_serif: Font = null
var _font_sans: Font = null
var _stage_backdrop: RoyalStageBackdrop = null

var _step: int = 1
var _char_id: String = ""
var _previous_active_id: String = ""
var _draft_name: String = ""
var _selected_mode: String = CharacterRoster.MODE_STANDARD
var _selected_castle: String = "palace"
var _selected_ground_mount: String = "mount_horse"
var _selected_flying_mount: String = "mount_pegasus"

var _step_badge_lbl: Label = null
var _title_lbl: Label = null
var _subtitle_lbl: Label = null
var _cancel_btn: Button = null
var _back_btn: Button = null
var _next_btn: Button = null
var _body_host: VBoxContainer = null

var _name_edit: LineEdit = null
var _error_lbl: Label = null
var _option_btns: Array[Button] = []
var _selected_option_idx: int = 0

var _cancel_modal: ColorRect = null
var _cancel_keep_btn: Button = null
var _cancel_confirm_btn: Button = null

var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var loader: RoyalLoadingScreen = RoyalLoadingScreen.get_active(get_tree())
	if loader != null:
		loader.begin_scene_build(self)
		loader.set_stage("Preparing Princess Creation...", 0.35, 0.90)

	_load_fonts()
	_setup_environment()
	_setup_stage_backdrop()
	_load_wizard_state()
	_build_ui()
	_apply_active_atmosphere()
	_render_current_step()
	_consume_pending_toast()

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
	if _cancel_modal != null and _cancel_modal.visible:
		if _is_cancel_input(event):
			_close_cancel_modal()
			get_viewport().set_input_as_handled()
		return
	if _is_cancel_input(event):
		_on_back_pressed()
		get_viewport().set_input_as_handled()


func _is_cancel_input(event: InputEvent) -> bool:
	if event.is_action_pressed("ui_cancel"):
		return true
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			return true
	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed and jb.button_index == JOY_BUTTON_B:
			return true
	return false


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


func _load_wizard_state() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null:
		return
	var st: Dictionary = sm.get("creation_wizard_state") as Dictionary
	if st.is_empty():
		_step = 1
		_char_id = ""
		_previous_active_id = String(sm.call("get_active_character_id")) if sm.has_method("get_active_character_id") else ""
		st = {
			"active": true,
			"char_id": "",
			"step": 1,
			"previous_active_id": _previous_active_id,
		}
		sm.set("creation_wizard_state", st)
		return

	_step = clampi(int(st.get("step", 1)), 1, 6)
	_char_id = String(st.get("char_id", "")).strip_edges()
	_previous_active_id = String(st.get("previous_active_id", "")).strip_edges()
	if not _char_id.is_empty():
		var roster: CharacterRoster = sm.get("character_roster") as CharacterRoster
		if roster != null:
			var meta: Dictionary = roster.get_character_meta(_char_id)
			var m_mode: String = String(meta.get("mode", CharacterRoster.MODE_STANDARD)).strip_edges().to_lower()
			_selected_mode = CharacterRoster.MODE_STANDARD if m_mode == CharacterRoster.MODE_STANDARD else CharacterRoster.MODE_FREE
			var m_castle: String = String(meta.get("castle", "")).strip_edges().to_lower()
			if CharacterRoster.VALID_CASTLES.has(m_castle):
				_selected_castle = m_castle
			var m_ground: String = String(meta.get("draft_ground_mount", "")).strip_edges()
			if CharacterRoster.STARTER_GROUND_MOUNTS.has(m_ground):
				_selected_ground_mount = m_ground
			var m_fly: String = String(meta.get("draft_flying_mount", "")).strip_edges()
			if CharacterRoster.STARTER_FLYING_MOUNTS.has(m_fly):
				_selected_flying_mount = m_fly
		var prof: PrincessProfile = sm.get("current_profile") as PrincessProfile
		if prof != null and not prof.princess_name.strip_edges().is_empty():
			_draft_name = prof.princess_name.strip_edges()


func _consume_pending_toast() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null:
		return
	var st: Dictionary = sm.get("creation_wizard_state") as Dictionary
	var msg: String = String(st.get("pending_toast", "")).strip_edges()
	if not msg.is_empty():
		st.erase("pending_toast")
		sm.set("creation_wizard_state", st)
		_show_toast(msg)


func _build_ui() -> void:
	var dimmer: ColorRect = ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.05, 0.02, 0.08, 0.56)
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
	main_panel.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(26.0, 22.0, false))
	outer.add_child(main_panel)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 14)
	main_panel.add_child(root_vb)

	# Header: Step badge + Title | Cancel
	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 14)
	top_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vb.add_child(top_hb)

	var badge_panel: PanelContainer = PanelContainer.new()
	badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(Color(0.58, 0.16, 0.30, 0.94), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 8, 12.0, 5.0)
	)
	top_hb.add_child(badge_panel)

	_step_badge_lbl = Label.new()
	_step_badge_lbl.text = "Step 1 of 6"
	_apply_sans(_step_badge_lbl, 12, COL_GOLD_TEXT)
	badge_panel.add_child(_step_badge_lbl)

	var title_vb: VBoxContainer = VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 2)
	top_hb.add_child(title_vb)

	_title_lbl = Label.new()
	_title_lbl.text = "New Princess"
	_apply_serif(_title_lbl, 22, COL_GOLD_TEXT)
	title_vb.add_child(_title_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.text = ""
	_apply_sans(_subtitle_lbl, 12, COL_MUTED_TEXT)
	title_vb.add_child(_subtitle_lbl)

	_cancel_btn = Button.new()
	_cancel_btn.text = "Cancel"
	_cancel_btn.custom_minimum_size = Vector2(108, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_cancel_btn, false, _font_sans, 12)
	_cancel_btn.pressed.connect(_open_cancel_modal)
	top_hb.add_child(_cancel_btn)

	root_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	_body_host = VBoxContainer.new()
	_body_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_host.add_theme_constant_override("separation", 14)
	_body_host.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vb.add_child(_body_host)

	root_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# Footer: Back | Hint | Next / Finish
	var foot_hb: HBoxContainer = HBoxContainer.new()
	foot_hb.add_theme_constant_override("separation", 12)
	foot_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vb.add_child(foot_hb)

	_back_btn = Button.new()
	_back_btn.text = "←  Back"
	_back_btn.custom_minimum_size = Vector2(132, 42)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_back_btn, false, _font_sans, 13)
	_back_btn.pressed.connect(_on_back_pressed)
	foot_hb.add_child(_back_btn)

	var foot_hint: Label = Label.new()
	foot_hint.text = "Esc / B for Back  •  Arrow Keys / D-Pad to choose"
	foot_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(foot_hint, 11, COL_MUTED_TEXT)
	foot_hb.add_child(foot_hint)

	_next_btn = Button.new()
	_next_btn.text = "Next  →"
	_next_btn.custom_minimum_size = Vector2(148, 42)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_next_btn, _font_sans, 13)
	_next_btn.pressed.connect(_on_next_pressed)
	foot_hb.add_child(_next_btn)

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

	_build_cancel_modal()


func _build_cancel_modal() -> void:
	_cancel_modal = ColorRect.new()
	_cancel_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cancel_modal.color = Color(0.03, 0.02, 0.05, 0.68)
	_cancel_modal.visible = false
	_root_control.add_child(_cancel_modal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cancel_modal.add_child(center)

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
	ttl.text = "Cancel New Princess?"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(ttl, 18, COL_GOLD_TEXT)
	vb.add_child(ttl)

	var msg: Label = Label.new()
	msg.text = "Stop creating this princess? Her unfinished save will be removed and your previous princess will remain active."
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(msg, 13, COL_IVORY_TEXT)
	vb.add_child(msg)

	var btn_hb: HBoxContainer = HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 10)
	vb.add_child(btn_hb)

	_cancel_keep_btn = Button.new()
	_cancel_keep_btn.text = "Keep Creating"
	_cancel_keep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel_keep_btn.custom_minimum_size = Vector2(0, 40)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_cancel_keep_btn, _font_sans, 13)
	_cancel_keep_btn.pressed.connect(_close_cancel_modal)
	btn_hb.add_child(_cancel_keep_btn)

	_cancel_confirm_btn = Button.new()
	_cancel_confirm_btn.text = "Cancel & Remove"
	_cancel_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel_confirm_btn.custom_minimum_size = Vector2(0, 40)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_cancel_confirm_btn, true, _font_sans, 13)
	_cancel_confirm_btn.pressed.connect(_on_confirm_cancel)
	btn_hb.add_child(_cancel_confirm_btn)

	_cancel_keep_btn.focus_neighbor_left = _cancel_keep_btn.get_path_to(_cancel_confirm_btn)
	_cancel_keep_btn.focus_neighbor_right = _cancel_keep_btn.get_path_to(_cancel_confirm_btn)
	_cancel_keep_btn.focus_neighbor_top = _cancel_keep_btn.get_path_to(_cancel_keep_btn)
	_cancel_keep_btn.focus_neighbor_bottom = _cancel_keep_btn.get_path_to(_cancel_keep_btn)
	_cancel_confirm_btn.focus_neighbor_left = _cancel_confirm_btn.get_path_to(_cancel_keep_btn)
	_cancel_confirm_btn.focus_neighbor_right = _cancel_confirm_btn.get_path_to(_cancel_keep_btn)
	_cancel_confirm_btn.focus_neighbor_top = _cancel_confirm_btn.get_path_to(_cancel_confirm_btn)
	_cancel_confirm_btn.focus_neighbor_bottom = _cancel_confirm_btn.get_path_to(_cancel_confirm_btn)


func _render_current_step() -> void:
	for ch: Node in _body_host.get_children():
		_body_host.remove_child(ch)
		ch.queue_free()
	_option_btns.clear()
	_selected_option_idx = 0
	_name_edit = null
	_error_lbl = null

	_step_badge_lbl.text = "Step %d of 6" % _step
	_next_btn.text = "Finish" if _step == 6 else "Next  →"

	match _step:
		1:
			_title_lbl.text = "Name & Mode"
			_subtitle_lbl.text = "Give your princess a name and choose how you want to play."
			_build_step_1_name_and_mode()
		4:
			_title_lbl.text = "Choose Her Castle"
			_subtitle_lbl.text = "Pick her royal home."
			_build_step_4_castle()
		5:
			_title_lbl.text = "Choose One Ground Mount"
			_subtitle_lbl.text = "Pick her starting terrestrial companion."
			_build_step_mount_cards(GROUND_MOUNT_OPTIONS, _selected_ground_mount, func(mid: String) -> void:
				_selected_ground_mount = mid
				_render_current_step()
			)
		6:
			_title_lbl.text = "Choose One Flying Mount"
			_subtitle_lbl.text = "Pick her starting sky-wing companion."
			_build_step_mount_cards(FLYING_MOUNT_OPTIONS, _selected_flying_mount, func(mid: String) -> void:
				_selected_flying_mount = mid
				_render_current_step()
			)
		_:
			_step = 1
			_render_current_step()
			return

	_wire_step_focus()


func _build_step_1_name_and_mode() -> void:
	var name_box: VBoxContainer = VBoxContainer.new()
	name_box.custom_minimum_size = Vector2(540, 0)
	name_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	name_box.add_theme_constant_override("separation", 6)
	_body_host.add_child(name_box)

	var name_hdr: Label = Label.new()
	name_hdr.text = "Princess Name"
	_apply_sans(name_hdr, 13, COL_GOLD_TEXT)
	name_box.add_child(name_hdr)

	_name_edit = LineEdit.new()
	_name_edit.text = _draft_name
	_name_edit.placeholder_text = "Enter Princess Name (up to 24 characters)"
	_name_edit.max_length = CharacterRoster.MAX_NAME_LENGTH
	_name_edit.custom_minimum_size = Vector2(540, 44)
	if _font_sans != null:
		_name_edit.add_theme_font_override("font", _font_sans)
	_name_edit.add_theme_font_size_override("font_size", 15)
	_name_edit.add_theme_color_override("font_color", COL_IVORY_TEXT)
	_name_edit.add_theme_color_override("font_placeholder_color", COL_MUTED_TEXT)
	_name_edit.add_theme_stylebox_override(
		"normal",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 14.0, 8.0)
	)
	_name_edit.add_theme_stylebox_override(
		"focus",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_HOVER_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 2, 10, 14.0, 8.0)
	)
	_name_edit.text_changed.connect(func(t: String) -> void:
		_draft_name = t
		if _error_lbl != null:
			_error_lbl.visible = false
	)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _on_next_pressed())
	name_box.add_child(_name_edit)

	_error_lbl = Label.new()
	_error_lbl.text = ""
	_error_lbl.visible = false
	_error_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_error_lbl, 12, Color(0.98, 0.56, 0.62, 1.0))
	name_box.add_child(_error_lbl)

	var mode_hb: HBoxContainer = HBoxContainer.new()
	mode_hb.add_theme_constant_override("separation", 18)
	mode_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_host.add_child(mode_hb)

	var modes: Array[Dictionary] = [
		{
			"id": CharacterRoster.MODE_STANDARD,
			"title": "Standard",
			"desc": "You start with base pieces and two mounts and unlock the rest by playing.",
		},
		{
			"id": CharacterRoster.MODE_FREE,
			"title": "Free",
			"desc": "Everything open, for trying things out.",
		},
	]
	for m: Dictionary in modes:
		var mid: String = String(m["id"])
		var selected: bool = (_selected_mode == mid)
		var card_btn: Button = _make_mode_card(String(m["title"]), String(m["desc"]), selected, func() -> void:
			_selected_mode = mid
			_render_current_step()
		)
		mode_hb.add_child(card_btn)
		_option_btns.append(card_btn)


func _make_mode_card(title_str: String, desc_str: String, selected: bool, on_click: Callable) -> Button:
	var btn: Button = Button.new()
	btn.custom_minimum_size = Vector2(340, 146)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_choice_card_button(btn, selected)
	btn.pressed.connect(on_click)

	var mc: MarginContainer = MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	mc.add_theme_constant_override("margin_left", 18)
	mc.add_theme_constant_override("margin_right", 18)
	mc.add_theme_constant_override("margin_top", 16)
	mc.add_theme_constant_override("margin_bottom", 16)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(mc)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_child(vb)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top_row)

	var ttl: Label = Label.new()
	ttl.text = title_str
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ttl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_serif(ttl, 19, COL_GOLD_TEXT if selected else COL_IVORY_TEXT)
	top_row.add_child(ttl)

	if selected:
		var sel_lbl: Label = Label.new()
		sel_lbl.text = "✦ Selected"
		sel_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_sans(sel_lbl, 11, COL_GOLD_TEXT)
		top_row.add_child(sel_lbl)

	var desc: Label = Label.new()
	desc.text = desc_str
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_sans(desc, 13, COL_IVORY_TEXT if selected else COL_MUTED_TEXT)
	vb.add_child(desc)

	return btn


func _build_step_4_castle() -> void:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	_body_host.add_child(hb)

	for opt: Dictionary in CASTLE_OPTIONS:
		var cid: String = String(opt["id"])
		var selected: bool = (_selected_castle == cid)
		var card: Button = _make_picture_card(
			String(opt["title"]),
			String(opt["desc"]),
			opt["tex"] as Texture2D,
			selected,
			func() -> void:
				_selected_castle = cid
				_render_current_step()
		)
		if selected:
			_selected_option_idx = _option_btns.size()
		hb.add_child(card)
		_option_btns.append(card)


func _build_step_mount_cards(options: Array[Dictionary], selected_id: String, on_select: Callable) -> void:
	if options.size() > 3:
		var grid_vb: VBoxContainer = VBoxContainer.new()
		grid_vb.add_theme_constant_override("separation", 14)
		grid_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid_vb.alignment = BoxContainer.ALIGNMENT_CENTER
		_body_host.add_child(grid_vb)

		var row_counts: Array[int] = [3, options.size() - 3]
		var idx: int = 0
		for row_n: int in row_counts:
			if row_n <= 0:
				continue
			var row_hb: HBoxContainer = HBoxContainer.new()
			row_hb.add_theme_constant_override("separation", 16)
			row_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row_hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row_hb.alignment = BoxContainer.ALIGNMENT_CENTER
			grid_vb.add_child(row_hb)
			for _k: int in range(row_n):
				if idx >= options.size():
					break
				var opt: Dictionary = options[idx]
				idx += 1
				var mid: String = String(opt["id"])
				var disp_name: String = _resolve_mount_name(mid, String(opt["fallback"]))
				var selected: bool = (selected_id == mid)
				var card: Button = _make_picture_card(
					disp_name,
					String(opt["desc"]),
					opt["tex"] as Texture2D,
					selected,
					func() -> void: on_select.call(mid),
					true
				)
				if selected:
					_selected_option_idx = _option_btns.size()
				row_hb.add_child(card)
				_option_btns.append(card)
		return

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	_body_host.add_child(hb)

	for opt: Dictionary in options:
		var mid: String = String(opt["id"])
		var disp_name: String = _resolve_mount_name(mid, String(opt["fallback"]))
		var selected: bool = (selected_id == mid)
		var card: Button = _make_picture_card(
			disp_name,
			String(opt["desc"]),
			opt["tex"] as Texture2D,
			selected,
			func() -> void: on_select.call(mid),
			false
		)
		if selected:
			_selected_option_idx = _option_btns.size()
		hb.add_child(card)
		_option_btns.append(card)


func _make_picture_card(title_str: String, desc_str: String, tex: Texture2D, selected: bool, on_click: Callable, compact: bool = false) -> Button:
	var btn: Button = Button.new()
	if compact:
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.custom_minimum_size = Vector2(336, 336)
	else:
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(220, 290)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_choice_card_button(btn, selected)
	btn.pressed.connect(on_click)

	var mc: MarginContainer = MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	mc.add_theme_constant_override("margin_left", 10)
	mc.add_theme_constant_override("margin_right", 10)
	mc.add_theme_constant_override("margin_top", 10)
	mc.add_theme_constant_override("margin_bottom", 10 if compact else 12)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(mc)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6 if compact else 8)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_child(vb)

	var img_rect: TextureRect = TextureRect.new()
	img_rect.texture = tex
	img_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	img_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	img_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(img_rect)

	var ttl_hb: HBoxContainer = HBoxContainer.new()
	ttl_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(ttl_hb)

	var ttl: Label = Label.new()
	ttl.text = title_str
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ttl.clip_text = true
	ttl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ttl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_serif(ttl, 15 if compact else 16, COL_GOLD_TEXT if selected else COL_IVORY_TEXT)
	ttl_hb.add_child(ttl)

	if selected:
		var sel_lbl: Label = Label.new()
		sel_lbl.text = "✦"
		sel_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_sans(sel_lbl, 13 if compact else 14, COL_GOLD_TEXT)
		ttl_hb.add_child(sel_lbl)

	var desc: Label = Label.new()
	desc.text = desc_str
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_sans(desc, 11 if compact else 12, COL_IVORY_TEXT if selected else COL_MUTED_TEXT)
	vb.add_child(desc)

	return btn


func _style_choice_card_button(btn: Button, selected: bool) -> void:
	var bg_norm: Color = RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BG if selected else RoyalAtelierThemeBuilder.GLASS_CARD_BG
	var bd_norm: Color = RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BORDER if selected else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER
	var w_norm: int = 2 if selected else 1
	btn.add_theme_stylebox_override("normal", RoyalAtelierThemeBuilder.make_glass_box(bg_norm, bd_norm, w_norm, 12, 0.0, 0.0, 8 if selected else 0))
	btn.add_theme_stylebox_override("hover", RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_HOVER_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 2, 12, 0.0, 0.0, 6))
	btn.add_theme_stylebox_override("pressed", RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 2, 12, 0.0, 0.0, 6))
	btn.add_theme_stylebox_override("focus", RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_HOVER_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 2, 12, 0.0, 0.0, 8))


func _wire_step_focus() -> void:
	_back_btn.focus_neighbor_right = _back_btn.get_path_to(_next_btn)
	_next_btn.focus_neighbor_left = _next_btn.get_path_to(_back_btn)

	var opt_count: int = _option_btns.size()
	for i: int in range(opt_count):
		var b: Button = _option_btns[i]
		b.focus_neighbor_left = b.get_path_to(_option_btns[(i + opt_count - 1) % opt_count])
		b.focus_neighbor_right = b.get_path_to(_option_btns[(i + 1) % opt_count])
		if opt_count == 5:
			if i < 3:
				b.focus_neighbor_top = b.get_path_to(_cancel_btn)
				b.focus_neighbor_bottom = b.get_path_to(_option_btns[3 if i <= 1 else 4])
			else:
				b.focus_neighbor_top = b.get_path_to(_option_btns[0 if i == 3 else 2])
				b.focus_neighbor_bottom = b.get_path_to(_back_btn if i == 3 else _next_btn)
		else:
			b.focus_neighbor_bottom = b.get_path_to(_next_btn if i == opt_count - 1 else _back_btn)
			if _name_edit != null:
				b.focus_neighbor_top = b.get_path_to(_name_edit)
			else:
				b.focus_neighbor_top = b.get_path_to(_cancel_btn)

	if _name_edit != null:
		_name_edit.focus_neighbor_top = _name_edit.get_path_to(_cancel_btn)
		if opt_count > 0:
			_name_edit.focus_neighbor_bottom = _name_edit.get_path_to(_option_btns[0])
		else:
			_name_edit.focus_neighbor_bottom = _name_edit.get_path_to(_next_btn)
		_cancel_btn.focus_neighbor_bottom = _cancel_btn.get_path_to(_name_edit)
	elif opt_count > 0:
		_cancel_btn.focus_neighbor_bottom = _cancel_btn.get_path_to(_option_btns[2 if opt_count == 5 else opt_count - 1])

	if opt_count > 0:
		_back_btn.focus_neighbor_top = _back_btn.get_path_to(_option_btns[3 if opt_count == 5 else 0])
		_next_btn.focus_neighbor_top = _next_btn.get_path_to(_option_btns[opt_count - 1])

	if _name_edit != null:
		_name_edit.grab_focus()
	elif opt_count > 0:
		_option_btns[clampi(_selected_option_idx, 0, opt_count - 1)].grab_focus()
	else:
		_next_btn.grab_focus()


func _resolve_mount_name(mount_id: String, fallback: String) -> String:
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb != null and wdb.has_method("get_mount"):
		var res: Variant = wdb.call("get_mount", StringName(mount_id))
		if res is Resource and (res as Resource).get("display_name") != null:
			var dn: String = str((res as Resource).get("display_name")).strip_edges()
			if not dn.is_empty():
				return dn
	return fallback


func _on_back_pressed() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	match _step:
		1:
			if sm != null:
				sm.call("exit_creation_wizard", _previous_active_id)
			_goto_scene(CHARACTER_LIST_SCENE)
		4:
			_persist_draft_choices(3)
			_set_wizard_state_step(3)
			_goto_scene(CHARACTER_CREATOR_SCENE)
		5:
			_persist_draft_choices(4)
			_step = 4
			_set_wizard_state_step(4)
			_render_current_step()
		6:
			_persist_draft_choices(5)
			_step = 5
			_set_wizard_state_step(5)
			_render_current_step()


func _on_next_pressed() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null:
		return
	match _step:
		1:
			var check: Dictionary = CharacterRoster.validate_name(_draft_name)
			if not bool(check["ok"]):
				if _error_lbl != null:
					_error_lbl.text = String(check["error"])
					_error_lbl.visible = true
				if _name_edit != null:
					_name_edit.grab_focus()
				return
			var clean_name: String = String(check["name"])
			if _char_id.is_empty():
				var res: Dictionary = sm.call("begin_new_character_creation", clean_name, _selected_mode, _previous_active_id) as Dictionary
				if not bool(res.get("ok", false)):
					if _error_lbl != null:
						_error_lbl.text = String(res.get("error", "Could not create princess."))
						_error_lbl.visible = true
					return
				_char_id = String(res.get("id", ""))
			else:
				sm.call("update_character_meta", _char_id, {"mode": _selected_mode, "creation_step": 2})
				var prof: PrincessProfile = sm.get("current_profile") as PrincessProfile
				if prof != null:
					prof.princess_name = clean_name
					sm.call("save_profile", prof)
			_set_wizard_state_step(2)
			_goto_scene(CHARACTER_CREATOR_SCENE)
		4:
			_persist_draft_choices(5)
			_step = 5
			_set_wizard_state_step(5)
			_render_current_step()
		5:
			_persist_draft_choices(6)
			_step = 6
			_set_wizard_state_step(6)
			_render_current_step()
		6:
			var fin_err: Error = sm.call("finish_character_creation", _char_id, _selected_castle, _selected_ground_mount, _selected_flying_mount) as Error
			if fin_err != OK:
				_show_toast("Could not finish princess (error %d)." % fin_err)
				return
			_goto_scene(MAIN_MENU_SCENE)


func _persist_draft_choices(next_step: int) -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null or _char_id.is_empty():
		return
	sm.call("update_character_meta", _char_id, {
		"castle": _selected_castle,
		"draft_ground_mount": _selected_ground_mount,
		"draft_flying_mount": _selected_flying_mount,
		"creation_step": next_step,
	})


func _set_wizard_state_step(step_num: int) -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null:
		return
	sm.set("creation_wizard_state", {
		"active": true,
		"char_id": _char_id,
		"step": step_num,
		"previous_active_id": _previous_active_id,
	})


func _open_cancel_modal() -> void:
	if _cancel_modal != null:
		_cancel_modal.visible = true
		if _cancel_keep_btn != null:
			_cancel_keep_btn.grab_focus()


func _close_cancel_modal() -> void:
	if _cancel_modal != null:
		_cancel_modal.visible = false
	_wire_step_focus()


func _on_confirm_cancel() -> void:
	if _cancel_modal != null:
		_cancel_modal.visible = false
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null:
		if not _char_id.is_empty():
			sm.call("cancel_unfinished_character", _char_id, _previous_active_id)
		else:
			sm.call("exit_creation_wizard", _previous_active_id)
	_goto_scene(CHARACTER_LIST_SCENE)


func _goto_scene(scene_path: String) -> void:
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), scene_path)
	if err != OK:
		get_tree().change_scene_to_file(scene_path)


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
