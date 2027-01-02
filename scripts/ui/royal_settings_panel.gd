class_name RoyalSettingsPanel
extends Control

signal back_requested()
signal toast_requested(message: String)

var _font_serif: Font = null
var _font_sans: Font = null
var _is_compact_studio: bool = false
var _active_tab: int = 0
var _suppress_sync: bool = false

# Tab containers & buttons (Full Option A view)
var _back_btn: Button = null
var _tab_btns: Array[Button] = []
var _tab_graphics_box: Control = null
var _tab_controls_box: Control = null
var _tab_audio_box: Control = null

# Graphics controls
var _win_mode_btns: Array[Button] = []
var _res_dropdown_btn: Button = null
var _mon_row: HBoxContainer = null
var _mon_dropdown_btn: Button = null
var _vsync_dropdown_btn: Button = null
var _fps_cap_dropdown_btn: Button = null

var _preset_btns: Array[Button] = []
var _aa_btn: Button = null
var _scale_btn: Button = null
var _shadow_btn: Button = null
var _cloth_lod_btn: Button = null
var _bloom_btn: Button = null
var _perf_btn: Button = null

var _style_btns: Array[Button] = []
var _halftone_btns: Array[Button] = []
var _halftone_slider: HSlider = null
var _halftone_val_lbl: Label = null
var _halftone_scale_slider: HSlider = null
var _halftone_scale_val_lbl: Label = null
var _outline_btns: Array[Button] = []
var _outline_slider: HSlider = null
var _outline_val_lbl: Label = null

# V5.1 Optical Lens, Soft Glow, Haze & Gradual Camera-Lens DoF Controls
var _optical_profile_btns: Array[Button] = []
var _soft_glow_slider: HSlider = null
var _soft_glow_val_lbl: Label = null
var _haze_slider: HSlider = null
var _haze_val_lbl: Label = null
var _dof_blur_slider: HSlider = null
var _dof_blur_val_lbl: Label = null
var _dof_focus_slider: HSlider = null
var _dof_focus_val_lbl: Label = null
var _dof_trans_slider: HSlider = null
var _dof_trans_val_lbl: Label = null
var _strokes_style_btns: Array[Button] = []
var _paint_strokes_slider: HSlider = null
var _paint_strokes_val_lbl: Label = null
var _strokes_from_slider: HSlider = null
var _strokes_from_val_lbl: Label = null
var _strokes_span_slider: HSlider = null
var _strokes_span_val_lbl: Label = null

# World & Stage Rendering Controls (Clouds [F6], Distant Forests [F7], Stage Backdrop [F8])
var _clouds_btns: Array[Button] = []
var _forest_btns: Array[Button] = []
var _backdrop_btns: Array[Button] = []

# Gameplay & Controls checkboxes
var _flight_mode_btns: Array[Button] = []
var _cb_wind_assist: Button = null
var _cb_steady_cam: Button = null
var _cb_invert_pitch: Button = null
var _cb_auto_gallop: Button = null
var _cb_race_guide: Button = null
var _cb_rail_assist: Button = null
var _cb_cam_shake: Button = null
var _race_mode_restricted: bool = false

# Custom Refined Royal Glass Floating Dropdown Popover
var _dropdown_backdrop: Control = null
var _dropdown_panel: PanelContainer = null
var _dropdown_vb: VBoxContainer = null

# 15-Second Display Revert Safety Modal
var _revert_modal: ColorRect = null
var _revert_msg_lbl: Label = null


func _fill_parent_rect(c: Control) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0


func setup_full_option_a(font_serif: Font, font_sans: Font) -> void:
	_font_serif = font_serif
	_font_sans = font_sans
	_is_compact_studio = false
	_fill_parent_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_option_a_hierarchy()
	_connect_autoload_signals()
	sync_from_managers()


func setup_compact_studio_tab(font_sans: Font) -> void:
	_font_sans = font_sans
	_is_compact_studio = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_compact_studio_hierarchy()
	_connect_autoload_signals()
	sync_from_managers()


func set_race_mode_restrictions(restricted: bool) -> void:
	_race_mode_restricted = restricted
	for fmb: Button in _flight_mode_btns:
		if fmb != null and is_instance_valid(fmb):
			fmb.disabled = restricted
	for cb: Button in [_cb_wind_assist, _cb_invert_pitch]:
		if cb != null and is_instance_valid(cb):
			cb.disabled = restricted


func grab_initial_focus() -> void:
	if _active_tab == 1 and _flight_mode_btns.size() > 0 and is_instance_valid(_flight_mode_btns[0]):
		_flight_mode_btns[0].grab_focus()
	elif _win_mode_btns.size() > 0 and is_instance_valid(_win_mode_btns[0]):
		_win_mode_btns[0].grab_focus()
	elif _back_btn != null and is_instance_valid(_back_btn):
		_back_btn.grab_focus()


func has_open_dropdown() -> bool:
	return _dropdown_backdrop != null and _dropdown_backdrop.visible


func close_dropdown() -> void:
	if _dropdown_backdrop != null:
		_dropdown_backdrop.visible = false


func select_tab(idx: int) -> void:
	_active_tab = clampi(idx, 0, 2)
	close_dropdown()
	for i: int in range(_tab_btns.size()):
		RoyalAtelierThemeBuilder.apply_underline_subtab(_tab_btns[i], i == _active_tab, i == 2, _font_sans, 12)
	if _tab_graphics_box != null:
		_tab_graphics_box.visible = (_active_tab == 0)
	if _tab_controls_box != null:
		_tab_controls_box.visible = (_active_tab == 1)
	if _tab_audio_box != null:
		_tab_audio_box.visible = (_active_tab == 2)
	sync_from_managers()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if _is_compact_studio:
		if event is InputEventKey:
			var ke_c: InputEventKey = event as InputEventKey
			if ke_c.pressed and not ke_c.echo and ke_c.keycode == KEY_ESCAPE and has_open_dropdown():
				close_dropdown()
				get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_ESCAPE:
				if _revert_modal != null and _revert_modal.visible:
					_on_revert_now_pressed()
					get_viewport().set_input_as_handled()
					return
				if has_open_dropdown():
					close_dropdown()
					get_viewport().set_input_as_handled()
					return
				back_requested.emit()
				get_viewport().set_input_as_handled()
			elif ke.keycode == KEY_Q:
				select_tab(posmod(_active_tab - 1, 3))
				get_viewport().set_input_as_handled()
			elif ke.keycode == KEY_E:
				select_tab(posmod(_active_tab + 1, 3))
				get_viewport().set_input_as_handled()


func _connect_autoload_signals() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null:
		if gm.has_signal("graphics_settings_changed") and not gm.is_connected("graphics_settings_changed", sync_from_managers):
			gm.connect("graphics_settings_changed", sync_from_managers)
		if not _is_compact_studio:
			if gm.has_signal("display_revert_tick") and not gm.is_connected("display_revert_tick", _on_display_revert_tick):
				gm.connect("display_revert_tick", _on_display_revert_tick)
			if gm.has_signal("display_revert_resolved") and not gm.is_connected("display_revert_resolved", _on_display_revert_resolved):
				gm.connect("display_revert_resolved", _on_display_revert_resolved)
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_signal("gameplay_settings_changed") and not sm.is_connected("gameplay_settings_changed", sync_from_managers):
		sm.connect("gameplay_settings_changed", sync_from_managers)


# =============================================================================
# Option A Hierarchy (Left 38.5% Glass Column / 61.5% Live 3D Courtyard)
# =============================================================================
func _build_option_a_hierarchy() -> void:
	var left_root: VBoxContainer = VBoxContainer.new()
	left_root.anchor_left = 0.0
	left_root.anchor_top = 0.0
	left_root.anchor_right = 0.385
	left_root.anchor_bottom = 1.0
	left_root.offset_left = 26.0
	left_root.offset_top = 16.0
	left_root.offset_right = 0.0
	left_root.offset_bottom = -16.0
	left_root.add_theme_constant_override("separation", 10)
	add_child(left_root)

	# 1. Top Navigation Row ([ <- Back ] + [ ROYAL SETTINGS ])
	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 10)
	left_root.add_child(top_hb)

	_back_btn = Button.new()
	_back_btn.text = "←  Back"
	_back_btn.custom_minimum_size = Vector2(104, 38)
	_back_btn.tooltip_text = "Return to Main Menu (Esc)"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_back_btn, false, _font_sans, 13)
	_back_btn.add_theme_stylebox_override(
		"normal",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 9, 14.0, 5.0, 6)
	)
	_back_btn.pressed.connect(func() -> void:
		close_dropdown()
		back_requested.emit()
	)
	top_hb.add_child(_back_btn)

	var hdr_card: PanelContainer = PanelContainer.new()
	hdr_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_card.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 14.0, 6.0, 6)
	)
	top_hb.add_child(hdr_card)

	var ttl: Label = Label.new()
	ttl.text = "ROYAL SETTINGS"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font_serif != null:
		ttl.add_theme_font_override("font", _font_serif)
	ttl.add_theme_font_size_override("font_size", 16)
	ttl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	hdr_card.add_child(ttl)

	# 2. Main Frosted Obsidian-Plum Glass Card
	var main_card: PanelContainer = PanelContainer.new()
	main_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_card.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(16.0, 14.0, false))
	left_root.add_child(main_card)

	var card_vb: VBoxContainer = VBoxContainer.new()
	card_vb.add_theme_constant_override("separation", 8)
	main_card.add_child(card_vb)

	# 3 Gold-Underline Sub-Tabs (Graphics | Gameplay & Controls | Audio [Soon])
	var tab_hb: HBoxContainer = HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 6)
	card_vb.add_child(tab_hb)
	_tab_btns.clear()
	var tab_titles: PackedStringArray = PackedStringArray(["Graphics", "Gameplay & Controls", "Audio  [Soon]"])
	for ti: int in range(tab_titles.size()):
		var cap_ti: int = ti
		var tb: Button = Button.new()
		tb.text = tab_titles[ti]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 32)
		RoyalAtelierThemeBuilder.apply_underline_subtab(tb, ti == 0, ti == 2, _font_sans, 12)
		tb.pressed.connect(func() -> void: select_tab(cap_ti))
		tab_hb.add_child(tb)
		_tab_btns.append(tb)

	# Explicit gamepad / keyboard focus neighbors across header & sub-tabs
	if _back_btn != null and _tab_btns.size() == 3:
		_back_btn.focus_neighbor_bottom = _back_btn.get_path_to(_tab_btns[0])
		for ti_f: int in range(3):
			_tab_btns[ti_f].focus_neighbor_top = _tab_btns[ti_f].get_path_to(_back_btn)
			_tab_btns[ti_f].focus_neighbor_left = _tab_btns[ti_f].get_path_to(_tab_btns[(ti_f + 2) % 3])
			_tab_btns[ti_f].focus_neighbor_right = _tab_btns[ti_f].get_path_to(_tab_btns[(ti_f + 1) % 3])

	# Scroll-safe tab body container
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card_vb.add_child(scroll)

	var body_stack: VBoxContainer = VBoxContainer.new()
	body_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(body_stack)

	var gfx_vb: VBoxContainer = VBoxContainer.new()
	gfx_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gfx_vb.add_theme_constant_override("separation", 7)
	body_stack.add_child(gfx_vb)
	_tab_graphics_box = gfx_vb
	_populate_graphics_controls(gfx_vb, true)

	var ctrl_vb: VBoxContainer = VBoxContainer.new()
	ctrl_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_vb.add_theme_constant_override("separation", 10)
	ctrl_vb.visible = false
	body_stack.add_child(ctrl_vb)
	_tab_controls_box = ctrl_vb
	_populate_gameplay_controls_tab(ctrl_vb)

	var aud_vb: VBoxContainer = VBoxContainer.new()
	aud_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aud_vb.add_theme_constant_override("separation", 10)
	aud_vb.visible = false
	body_stack.add_child(aud_vb)
	_tab_audio_box = aud_vb
	_populate_audio_soon_tab(aud_vb)

	# 4. Sticky Footer ([ Reset Defaults ] + [ Apply & Save ])
	card_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	var foot_hb: HBoxContainer = HBoxContainer.new()
	foot_hb.add_theme_constant_override("separation", 8)
	card_vb.add_child(foot_hb)

	var rst_btn: Button = Button.new()
	rst_btn.text = "Reset Defaults"
	rst_btn.custom_minimum_size = Vector2(128, 36)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(rst_btn, false, _font_sans, 12)
	rst_btn.pressed.connect(_on_reset_defaults_pressed)
	foot_hb.add_child(rst_btn)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot_hb.add_child(sp)

	var save_btn: Button = Button.new()
	save_btn.text = "Apply & Save"
	save_btn.custom_minimum_size = Vector2(146, 36)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(save_btn, _font_sans, 13)
	save_btn.pressed.connect(_on_apply_and_save_pressed)
	foot_hb.add_child(save_btn)

	_build_dropdown_overlay()
	_build_revert_safety_modal()


# =============================================================================
# Compact Studio -> Graphics Hierarchy (Royal Persona & Royal Stables 1:1)
# =============================================================================
func _build_compact_studio_hierarchy() -> void:
	var vb: VBoxContainer = VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	add_child(vb)
	_populate_graphics_controls(vb, false)
	# As tall as its content, or the page around it could not scroll down to the last rows.
	var fit: Callable = func() -> void: custom_minimum_size = Vector2(0.0, maxf(620.0, vb.get_combined_minimum_size().y))
	vb.minimum_size_changed.connect(fit)
	fit.call()
	_build_dropdown_overlay()


# =============================================================================
# Shared Graphics & Composable Anime Shader Controls
# =============================================================================
func _populate_graphics_controls(col: VBoxContainer, include_display_section: bool) -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")

	if include_display_section:
		col.add_child(RoyalAtelierThemeBuilder.make_section_header("Display & Window", _font_sans, "Borderless Default"))
		var wm_grid: GridContainer = GridContainer.new()
		wm_grid.columns = 3
		wm_grid.add_theme_constant_override("h_separation", 5)
		col.add_child(wm_grid)
		_win_mode_btns.clear()
		var wm_defs: Array[Dictionary] = [
			{"label": "Windowed Fullscreen", "mode": 1},
			{"label": "Fullscreen", "mode": 0},
			{"label": "Windowed", "mode": 2},
		]
		for wd: Dictionary in wm_defs:
			var wm_val: int = int(wd["mode"])
			var wb: Button = Button.new()
			wb.text = String(wd["label"])
			wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			wb.custom_minimum_size = Vector2(0, 27)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(wb, false, _font_sans, 11)
			wb.pressed.connect(func() -> void: _on_select_window_mode(wm_val))
			wm_grid.add_child(wb)
			_win_mode_btns.append(wb)

		# Resolution Row
		var res_hb: HBoxContainer = HBoxContainer.new()
		res_hb.add_theme_constant_override("separation", 8)
		col.add_child(res_hb)
		res_hb.add_child(_make_row_label("Resolution"))
		_res_dropdown_btn = _make_dropdown_trigger(Vector2(186, 27), HORIZONTAL_ALIGNMENT_RIGHT)
		_res_dropdown_btn.pressed.connect(_on_open_resolution_dropdown)
		res_hb.add_child(_res_dropdown_btn)

		# Optional Multi-Monitor Row
		_mon_row = HBoxContainer.new()
		_mon_row.add_theme_constant_override("separation", 8)
		var mon_cnt: int = int(gm.call("get_monitor_count")) if (gm != null and gm.has_method("get_monitor_count")) else 1
		_mon_row.visible = mon_cnt > 1
		col.add_child(_mon_row)
		_mon_row.add_child(_make_row_label("Target Display"))
		_mon_dropdown_btn = _make_dropdown_trigger(Vector2(186, 27), HORIZONTAL_ALIGNMENT_RIGHT)
		_mon_dropdown_btn.pressed.connect(_on_open_monitor_dropdown)
		_mon_row.add_child(_mon_dropdown_btn)

		# V-Sync & Frame Rate Cap Row
		var vf_hb: HBoxContainer = HBoxContainer.new()
		vf_hb.add_theme_constant_override("separation", 6)
		col.add_child(vf_hb)
		_vsync_dropdown_btn = _make_dropdown_trigger(Vector2(0, 26), HORIZONTAL_ALIGNMENT_CENTER)
		_vsync_dropdown_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_vsync_dropdown_btn.pressed.connect(_on_open_vsync_dropdown)
		vf_hb.add_child(_vsync_dropdown_btn)

		_fps_cap_dropdown_btn = _make_dropdown_trigger(Vector2(0, 26), HORIZONTAL_ALIGNMENT_CENTER)
		_fps_cap_dropdown_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_fps_cap_dropdown_btn.pressed.connect(_on_open_fps_cap_dropdown)
		vf_hb.add_child(_fps_cap_dropdown_btn)

		col.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# Render Quality Section
	col.add_child(RoyalAtelierThemeBuilder.make_section_header("Render Quality", _font_sans, "60 FPS Target"))
	var p_grid: GridContainer = GridContainer.new()
	p_grid.columns = 5
	p_grid.add_theme_constant_override("h_separation", 5)
	col.add_child(p_grid)
	_preset_btns.clear()
	var p_names: PackedStringArray = PackedStringArray(["Low", "Medium", "High", "Ultra", "Custom"])
	for pi: int in range(p_names.size()):
		var cap_pi: int = pi
		var pb: Button = Button.new()
		pb.text = p_names[pi]
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(0, 27)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(pb, false, _font_sans, 11)
		if pi < 4:
			pb.pressed.connect(func() -> void: _on_select_quality_preset(cap_pi))
		else:
			pb.disabled = true
			pb.focus_mode = Control.FOCUS_NONE
		p_grid.add_child(pb)
		_preset_btns.append(pb)

	var sub_grid: GridContainer = GridContainer.new()
	sub_grid.columns = 2
	sub_grid.add_theme_constant_override("h_separation", 6)
	sub_grid.add_theme_constant_override("v_separation", 5)
	col.add_child(sub_grid)

	_aa_btn = _make_dropdown_trigger(Vector2(0, 26), HORIZONTAL_ALIGNMENT_LEFT)
	_aa_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aa_btn.pressed.connect(_on_open_aa_dropdown)
	sub_grid.add_child(_aa_btn)

	_scale_btn = _make_dropdown_trigger(Vector2(0, 26), HORIZONTAL_ALIGNMENT_LEFT)
	_scale_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_btn.pressed.connect(_on_open_scale_dropdown)
	sub_grid.add_child(_scale_btn)

	_shadow_btn = _make_dropdown_trigger(Vector2(0, 26), HORIZONTAL_ALIGNMENT_LEFT)
	_shadow_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shadow_btn.pressed.connect(_on_open_shadow_dropdown)
	sub_grid.add_child(_shadow_btn)

	_cloth_lod_btn = _make_dropdown_trigger(Vector2(0, 26), HORIZONTAL_ALIGNMENT_LEFT)
	_cloth_lod_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cloth_lod_btn.pressed.connect(_on_open_cloth_lod_dropdown)
	sub_grid.add_child(_cloth_lod_btn)

	_bloom_btn = _make_dropdown_trigger(Vector2(0, 26), HORIZONTAL_ALIGNMENT_LEFT)
	_bloom_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bloom_btn.pressed.connect(_on_open_bloom_dropdown)
	sub_grid.add_child(_bloom_btn)

	_perf_btn = _make_dropdown_trigger(Vector2(0, 26), HORIZONTAL_ALIGNMENT_LEFT)
	_perf_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_perf_btn.pressed.connect(_on_open_perf_dropdown)
	sub_grid.add_child(_perf_btn)

	col.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# V5.1 Optical Lens, Pro-Mist Soft Glow, Aerial Haze & Gradual Camera-Lens Blur
	col.add_child(RoyalAtelierThemeBuilder.make_section_header("Optical Lens & Atmosphere", _font_sans, "Nikki Dream"))
	var op_note: Label = _make_row_label("Changes show at once. Haze and paint strokes are seen in the Proving Grounds and races, not on menu screens.")
	op_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(op_note)
	var op_grid: GridContainer = GridContainer.new()
	op_grid.columns = 3
	op_grid.add_theme_constant_override("h_separation", 5)
	col.add_child(op_grid)
	_optical_profile_btns.clear()
	var op_names: PackedStringArray = PackedStringArray(["Crisp Atelier", "Nikki Dream", "Shinkai Cinema"])
	for opi: int in range(op_names.size()):
		var cap_op: int = opi
		var opb: Button = Button.new()
		opb.text = op_names[opi]
		opb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opb.custom_minimum_size = Vector2(0, 27)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(opb, opi == 1, _font_sans, 11)
		opb.pressed.connect(func() -> void: _on_select_optical_profile(cap_op))
		op_grid.add_child(opb)
		_optical_profile_btns.append(opb)

	var gl_sl: Dictionary = _make_labeled_slider(col, "Soft Glow & Halation", 0.0, 200.0, 2.0, _on_soft_glow_changed)
	_soft_glow_slider = gl_sl["slider"] as HSlider
	_soft_glow_val_lbl = gl_sl["value_label"] as Label

	var hz_sl: Dictionary = _make_labeled_slider(col, "Atmospheric Haze", 0.0, 200.0, 2.0, _on_haze_changed)
	_haze_slider = hz_sl["slider"] as HSlider
	_haze_val_lbl = hz_sl["value_label"] as Label

	var db_sl: Dictionary = _make_labeled_slider(col, "Distant Lens Blur (DoF)", 0.0, 200.0, 2.0, _on_dof_blur_changed)
	_dof_blur_slider = db_sl["slider"] as HSlider
	_dof_blur_val_lbl = db_sl["value_label"] as Label

	var df_sl: Dictionary = _make_labeled_slider(col, "Lens Focus Distance", 12.0, 160.0, 1.0, _on_dof_focus_changed)
	_dof_focus_slider = df_sl["slider"] as HSlider
	_dof_focus_val_lbl = df_sl["value_label"] as Label

	var dt_sl: Dictionary = _make_labeled_slider(col, "Blur Transition Span", 80.0, 320.0, 5.0, _on_dof_trans_changed)
	_dof_trans_slider = dt_sl["slider"] as HSlider
	_dof_trans_val_lbl = dt_sl["value_label"] as Label

	col.add_child(_make_row_label("Paint Strokes Style"))
	var ss_grid: GridContainer = GridContainer.new()
	ss_grid.columns = 3
	ss_grid.add_theme_constant_override("h_separation", 5)
	col.add_child(ss_grid)
	_strokes_style_btns.clear()
	var ss_names: PackedStringArray = PackedStringArray(["Soft Dabs", "Brush Strokes", "Crisp Patches"])
	for ssi: int in range(ss_names.size()):
		var cap_ss: int = ssi
		var ssb: Button = Button.new()
		ssb.text = ss_names[ssi]
		ssb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ssb.custom_minimum_size = Vector2(0, 27)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(ssb, ssi == 0, _font_sans, 11)
		ssb.pressed.connect(func() -> void: _on_select_strokes_style(cap_ss))
		ss_grid.add_child(ssb)
		_strokes_style_btns.append(ssb)

	var ps_sl: Dictionary = _make_labeled_slider(col, "Distant Paint Strokes", 0.0, 200.0, 2.0, _on_paint_strokes_changed)
	_paint_strokes_slider = ps_sl["slider"] as HSlider
	_paint_strokes_val_lbl = ps_sl["value_label"] as Label

	var pf_sl: Dictionary = _make_labeled_slider(col, "Paint Strokes Distance", 12.0, 160.0, 1.0, _on_strokes_from_changed)
	_strokes_from_slider = pf_sl["slider"] as HSlider
	_strokes_from_val_lbl = pf_sl["value_label"] as Label

	var pt_sl: Dictionary = _make_labeled_slider(col, "Paint Strokes Span", 40.0, 320.0, 5.0, _on_strokes_span_changed)
	_strokes_span_slider = pt_sl["slider"] as HSlider
	_strokes_span_val_lbl = pt_sl["value_label"] as Label

	col.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# World & Stage Rendering (Sky Clouds [F6], Distant Forests [F7], Stage Backdrop [F8])
	col.add_child(RoyalAtelierThemeBuilder.make_section_header("World & Stage Rendering", _font_sans, "F6 / F7 / F8"))

	col.add_child(_make_row_label("Sky Clouds  [F6]"))
	var cld_grid: GridContainer = GridContainer.new()
	cld_grid.columns = 2
	cld_grid.add_theme_constant_override("h_separation", 5)
	col.add_child(cld_grid)
	_clouds_btns.clear()
	var cld_names: PackedStringArray = PackedStringArray(["Off (2D Sky)", "3D Shinkai Clouds"])
	for ci_c: int in range(cld_names.size()):
		var cap_c_on: bool = (ci_c == 1)
		var cb: Button = Button.new()
		cb.text = cld_names[ci_c]
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 27)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(cb, cap_c_on, _font_sans, 11)
		cb.pressed.connect(func() -> void: _on_select_volumetric_clouds(cap_c_on))
		cld_grid.add_child(cb)
		_clouds_btns.append(cb)

	col.add_child(_make_row_label("Distant Forests  [F7]"))
	var for_grid: GridContainer = GridContainer.new()
	for_grid.columns = 3
	for_grid.add_theme_constant_override("h_separation", 5)
	col.add_child(for_grid)
	_forest_btns.clear()
	var for_names: PackedStringArray = PackedStringArray(["Full Detail", "Valley Only", "Valley + Hills"])
	for fi_m: int in range(for_names.size()):
		var cap_fm: int = fi_m
		var fb: Button = Button.new()
		fb.text = for_names[fi_m]
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.custom_minimum_size = Vector2(0, 27)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(fb, fi_m == 2, _font_sans, 11)
		fb.pressed.connect(func() -> void: _on_select_distant_forest_mode(cap_fm))
		for_grid.add_child(fb)
		_forest_btns.append(fb)

	col.add_child(_make_row_label("Stage Backdrop  [F8]"))
	var bd_grid: GridContainer = GridContainer.new()
	bd_grid.columns = 3
	bd_grid.add_theme_constant_override("h_separation", 5)
	col.add_child(bd_grid)
	_backdrop_btns.clear()
	var bd_names: PackedStringArray = PackedStringArray(["Classic 2D", "2.5D Bokeh (B1)", "Hybrid 3D (B2)"])
	for bi_m: int in range(bd_names.size()):
		var cap_bm: int = bi_m
		var bdb: Button = Button.new()
		bdb.text = bd_names[bi_m]
		bdb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bdb.custom_minimum_size = Vector2(0, 27)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(bdb, bi_m == 1, _font_sans, 11)
		bdb.pressed.connect(func() -> void: _on_select_stage_backdrop_mode(cap_bm))
		bd_grid.add_child(bdb)
		_backdrop_btns.append(bdb)

	col.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# Layer 1: Base Anime Shader Style
	col.add_child(RoyalAtelierThemeBuilder.make_section_header("Anime Shader Style", _font_sans, "Live Preview"))
	var st_grid: GridContainer = GridContainer.new()
	st_grid.columns = 3
	st_grid.add_theme_constant_override("h_separation", 5)
	st_grid.add_theme_constant_override("v_separation", 5)
	col.add_child(st_grid)
	_style_btns.clear()
	var st_names: PackedStringArray = PackedStringArray(["Royal Atelier", "90s Sakuga", "Modern", "Watercolor", "Dramatic"])
	for si: int in range(st_names.size()):
		var cap_si: int = si
		var sb: Button = Button.new()
		sb.text = st_names[si]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(sb, false, _font_sans, 11)
		sb.pressed.connect(func() -> void: _on_select_anime_style(cap_si))
		st_grid.add_child(sb)
		_style_btns.append(sb)

	col.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# Layer 2 & 3: Shadow Halftone & Outlines + Strength Sliders
	col.add_child(RoyalAtelierThemeBuilder.make_section_header("Shadow Halftone & Outlines", _font_sans))

	var ht_grid: GridContainer = GridContainer.new()
	ht_grid.columns = 3
	ht_grid.add_theme_constant_override("h_separation", 5)
	col.add_child(ht_grid)
	_halftone_btns.clear()
	var ht_names: PackedStringArray = PackedStringArray(["No Halftone", "Manga Halftone", "Manga Hatch"])
	for hi: int in range(ht_names.size()):
		var cap_hi: int = hi
		var hbtn: Button = Button.new()
		hbtn.text = ht_names[hi]
		hbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbtn.custom_minimum_size = Vector2(0, 27)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(hbtn, false, _font_sans, 11)
		hbtn.pressed.connect(func() -> void: _on_select_halftone_mode(cap_hi))
		ht_grid.add_child(hbtn)
		_halftone_btns.append(hbtn)

	var ht_sl_dict: Dictionary = _make_labeled_slider(col, "Halftone Strength", 0.0, 100.0, 1.0, _on_halftone_strength_changed)
	_halftone_slider = ht_sl_dict["slider"] as HSlider
	_halftone_val_lbl = ht_sl_dict["value_label"] as Label

	var ht_sc_dict: Dictionary = _make_labeled_slider(col, "Halftone Scale", 25.0, 200.0, 5.0, _on_halftone_scale_changed)
	_halftone_scale_slider = ht_sc_dict["slider"] as HSlider
	_halftone_scale_val_lbl = ht_sc_dict["value_label"] as Label

	var ol_grid: GridContainer = GridContainer.new()
	ol_grid.columns = 4
	ol_grid.add_theme_constant_override("h_separation", 5)
	col.add_child(ol_grid)
	_outline_btns.clear()
	var ol_names: PackedStringArray = PackedStringArray(["Off", "Iro-Trace", "Dark Genga", "Bold Comic"])
	for oi: int in range(ol_names.size()):
		var cap_oi: int = oi
		var ob: Button = Button.new()
		ob.text = ol_names[oi]
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.custom_minimum_size = Vector2(0, 27)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(ob, false, _font_sans, 11)
		ob.pressed.connect(func() -> void: _on_select_outline_mode(cap_oi))
		ol_grid.add_child(ob)
		_outline_btns.append(ob)

	var ol_sl_dict: Dictionary = _make_labeled_slider(col, "Outline & Crease Strength", 0.0, 150.0, 1.0, _on_outline_strength_changed)
	_outline_slider = ol_sl_dict["slider"] as HSlider
	_outline_val_lbl = ol_sl_dict["value_label"] as Label


# =============================================================================
# Tab 2: Gameplay & Controls (Wired to SaveManager) & Tab 3: Audio [Soon]
# =============================================================================
func _populate_gameplay_controls_tab(col: VBoxContainer) -> void:
	col.add_child(RoyalAtelierThemeBuilder.make_section_header("Sky-Wing Flight Control Style", _font_sans, "Option F1 Default"))
	var fm_grid: GridContainer = GridContainer.new()
	fm_grid.columns = 3
	fm_grid.add_theme_constant_override("h_separation", 6)
	col.add_child(fm_grid)
	_flight_mode_btns.clear()
	var fm_labels: PackedStringArray = PackedStringArray(["Skyriding", "Arcade", "Hybrid"])
	for fmi: int in range(fm_labels.size()):
		var cap_fm: int = fmi
		var fmb: Button = Button.new()
		fmb.text = fm_labels[fmi]
		fmb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fmb.custom_minimum_size = Vector2(0, 29)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(fmb, fmi == 0, _font_sans, 11)
		fmb.pressed.connect(func() -> void:
			var sm_f: Node = get_node_or_null("/root/SaveManager")
			if sm_f != null:
				sm_f.set("flight_control_mode", cap_fm)
				if sm_f.has_method("save_gameplay_settings"):
					sm_f.call("save_gameplay_settings")
			sync_from_managers()
			toast_requested.emit("Sky-Wing Flight Style: %s" % fm_labels[cap_fm])
		)
		fm_grid.add_child(fmb)
		_flight_mode_btns.append(fmb)

	var fm_hint: Label = Label.new()
	fm_hint.text = "Skyriding (Default): Mouse guides mount heading & pitch cleanly behind wings (Hold Alt for Free-Look). Arcade: Horizon-locked level flight (Space/Ctrl up/down). Hybrid: Skyriding Cruise + 360° Hover Aim."
	fm_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _font_sans != null:
		fm_hint.add_theme_font_override("font", _font_sans)
	fm_hint.add_theme_font_size_override("font_size", 10)
	fm_hint.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	col.add_child(fm_hint)

	col.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	col.add_child(RoyalAtelierThemeBuilder.make_section_header("Sky-Wing Flight & Camera Accessibility", _font_sans))
	_cb_wind_assist = _make_toggle_card(
		col,
		"Wind-Road Flight Corridor Assist",
		"Gently trims aerial trajectory toward Sky-Cup wind rings while yielding 100% authority on manual input.",
		func(on: bool) -> void: _set_gameplay_flag("flight_wind_assist", on, "Wind-Road Assist")
	)
	_cb_steady_cam = _make_toggle_card(
		col,
		"Steady Horizon Flight Camera",
		"Keeps the Sky-Wing horizon level during tight banked canyon turns and dive-drifts.",
		func(on: bool) -> void: _set_gameplay_flag("flight_steady_camera", on, "Steady Horizon Camera")
	)
	_cb_invert_pitch = _make_toggle_card(
		col,
		"Invert Aerial Flight Pitch",
		"Reverses vertical mouse/stick flight pitch direction during Skyriding and Hybrid Cruise.",
		func(on: bool) -> void: _set_gameplay_flag("flight_invert_pitch", on, "Invert Flight Pitch")
	)

	col.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	col.add_child(RoyalAtelierThemeBuilder.make_section_header("Ground Racing & Presentation", _font_sans))
	_cb_auto_gallop = _make_toggle_card(
		col,
		"Kid-Friendly Auto-Gallop Assist",
		"Maintains cruising gallop throttle automatically so younger players can focus on steering and combat.",
		func(on: bool) -> void: _set_gameplay_flag("auto_gallop_assist", on, "Auto-Gallop Assist")
	)
	_cb_race_guide = _make_toggle_card(
		col,
		"Race Guide (Arrows, Gate Beam & Minimap)",
		"Shows road chevrons, a light beam over the next gate, off-screen distance marker, course minimap, and wrong-way warning during races.",
		func(on: bool) -> void: _set_gameplay_flag("race_guide_enabled", on, "Race Guide")
	)
	_cb_rail_assist = _make_toggle_card(
		col,
		"Race Track Rail Assist",
		"Gently steers your mount back before leaving the road or riding into water beside it. Yields immediately to any held turn.",
		func(on: bool) -> void: _set_gameplay_flag("race_rail_assist_enabled", on, "Race Track Rail Assist")
	)
	_cb_cam_shake = _make_toggle_card(
		col,
		"Combat & Boost Camera Impulse",
		"Subtle cinematic camera punch on Tier-3 Sovereign Gold drift bursts and lance parries.",
		func(on: bool) -> void: _set_gameplay_flag("camera_shake_enabled", on, "Camera Impulse")
	)


func _populate_audio_soon_tab(col: VBoxContainer) -> void:
	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 16.0, 18.0)
	)
	col.add_child(card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var ttl: Label = Label.new()
	ttl.text = "Royal Soundstage & Voice Mixer — Coming Soon"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font_serif != null:
		ttl.add_theme_font_override("font", _font_serif)
	ttl.add_theme_font_size_override("font_size", 15)
	ttl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	vb.add_child(ttl)

	var desc: Label = Label.new()
	desc.text = "Dedicated AudioServer mixer buses for Master Volume, Orchestral Tournament Music, Mounted Combat & Drift SFX, and Princess Voice Lines unlock in the Audio & Fanfare milestone."
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font_sans != null:
		desc.add_theme_font_override("font", _font_sans)
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	vb.add_child(desc)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)
	for bus_name: String in ["Master Soundstage", "Orchestral Music", "Combat & Drift SFX", "Princess & Rival Voice"]:
		var sp: PanelContainer = PanelContainer.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.custom_minimum_size = Vector2(0, 56)
		sp.add_theme_stylebox_override(
			"panel",
			RoyalAtelierThemeBuilder.make_glass_box(Color(0.13, 0.09, 0.17, 0.72), RoyalAtelierThemeBuilder.GLASS_DIVIDER, 1, 8, 10.0, 8.0)
		)
		grid.add_child(sp)
		var svb: VBoxContainer = VBoxContainer.new()
		svb.alignment = BoxContainer.ALIGNMENT_CENTER
		sp.add_child(svb)
		var l1: Label = Label.new()
		l1.text = bus_name
		l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if _font_sans != null:
			l1.add_theme_font_override("font", _font_sans)
		l1.add_theme_font_size_override("font_size", 12)
		l1.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
		svb.add_child(l1)
		var l2: Label = Label.new()
		l2.text = "Audio Milestone"
		l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if _font_sans != null:
			l2.add_theme_font_override("font", _font_sans)
		l2.add_theme_font_size_override("font_size", 10)
		l2.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_LOCKED)
		svb.add_child(l2)


# =============================================================================
# UI Widget Helpers & Floating Glass Dropdown / 15s Revert Modal
# =============================================================================
func _make_row_label(txt: String) -> Label:
	var lbl: Label = Label.new()
	lbl.text = txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _font_sans != null:
		lbl.add_theme_font_override("font", _font_sans)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	return lbl


func _make_dropdown_trigger(min_sz: Vector2, align: HorizontalAlignment) -> Button:
	var btn: Button = Button.new()
	btn.custom_minimum_size = min_sz
	btn.alignment = align
	RoyalAtelierThemeBuilder.apply_glass_pill_button(btn, false, _font_sans, 11)
	return btn


func _make_labeled_slider(parent: VBoxContainer, title: String, min_v: float, max_v: float, step_v: float, cb: Callable) -> Dictionary:
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	parent.add_child(vb)
	var hb: HBoxContainer = HBoxContainer.new()
	vb.add_child(hb)
	var l1: Label = Label.new()
	l1.text = title
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _font_sans != null:
		l1.add_theme_font_override("font", _font_sans)
	l1.add_theme_font_size_override("font_size", 11)
	l1.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	hb.add_child(l1)
	var l2: Label = Label.new()
	l2.text = "100%"
	if _font_sans != null:
		l2.add_theme_font_override("font", _font_sans)
	l2.add_theme_font_size_override("font_size", 11)
	l2.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	hb.add_child(l2)
	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.custom_minimum_size = Vector2(0, 18)
	RoyalAtelierThemeBuilder.style_glass_slider(sl)
	sl.value_changed.connect(cb)
	vb.add_child(sl)
	return {"slider": sl, "value_label": l2}


func _make_toggle_card(parent: VBoxContainer, title: String, subtitle: String, on_toggle: Callable) -> Button:
	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_BG, RoyalAtelierThemeBuilder.GLASS_CARD_BORDER, 1, 9, 12.0, 8.0)
	)
	parent.add_child(card)
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)
	var tvb: VBoxContainer = VBoxContainer.new()
	tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tvb.add_theme_constant_override("separation", 2)
	hb.add_child(tvb)
	var l1: Label = Label.new()
	l1.text = title
	if _font_sans != null:
		l1.add_theme_font_override("font", _font_sans)
	l1.add_theme_font_size_override("font_size", 12)
	l1.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	tvb.add_child(l1)
	var l2: Label = Label.new()
	l2.text = subtitle
	l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _font_sans != null:
		l2.add_theme_font_override("font", _font_sans)
	l2.add_theme_font_size_override("font_size", 10)
	l2.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	tvb.add_child(l2)

	var btn: Button = Button.new()
	btn.toggle_mode = true
	btn.custom_minimum_size = Vector2(74, 30)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	RoyalAtelierThemeBuilder.apply_glass_pill_button(btn, false, _font_sans, 12)
	btn.toggled.connect(func(pressed: bool) -> void:
		btn.text = "ON" if pressed else "OFF"
		RoyalAtelierThemeBuilder.apply_glass_pill_button(btn, pressed, _font_sans, 12)
		if not _suppress_sync:
			on_toggle.call(pressed)
	)
	hb.add_child(btn)
	return btn


func _build_dropdown_overlay() -> void:
	_dropdown_backdrop = Button.new()
	_dropdown_backdrop.flat = true
	_dropdown_backdrop.text = ""
	_dropdown_backdrop.focus_mode = Control.FOCUS_NONE
	_fill_parent_rect(_dropdown_backdrop)
	var empty_sb: StyleBoxEmpty = StyleBoxEmpty.new()
	_dropdown_backdrop.add_theme_stylebox_override("normal", empty_sb)
	_dropdown_backdrop.add_theme_stylebox_override("hover", empty_sb)
	_dropdown_backdrop.add_theme_stylebox_override("pressed", empty_sb)
	_dropdown_backdrop.visible = false
	_dropdown_backdrop.z_index = 40
	_dropdown_backdrop.pressed.connect(close_dropdown)
	add_child(_dropdown_backdrop)

	_dropdown_panel = PanelContainer.new()
	_dropdown_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 10.0, 10.0, 14)
	)
	_dropdown_backdrop.add_child(_dropdown_panel)

	_dropdown_vb = VBoxContainer.new()
	_dropdown_vb.add_theme_constant_override("separation", 4)
	_dropdown_panel.add_child(_dropdown_vb)


func _open_dropdown_near(anchor_btn: Control, section_title: String, options: Array[Dictionary]) -> void:
	if _dropdown_backdrop == null or _dropdown_vb == null or anchor_btn == null:
		return
	for ch: Node in _dropdown_vb.get_children():
		_dropdown_vb.remove_child(ch)
		ch.queue_free()

	_dropdown_vb.add_child(RoyalAtelierThemeBuilder.make_section_header(section_title, _font_sans))
	var first_active_btn: Button = null
	for opt: Dictionary in options:
		var b: Button = Button.new()
		b.text = String(opt["label"])
		b.custom_minimum_size = Vector2(maxf(200.0, anchor_btn.size.x), 28.0)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var is_act: bool = bool(opt.get("active", false))
		RoyalAtelierThemeBuilder.apply_glass_pill_button(b, is_act, _font_sans, 12)
		var cb: Callable = opt["callback"] as Callable
		b.pressed.connect(func() -> void:
			close_dropdown()
			cb.call()
		)
		_dropdown_vb.add_child(b)
		if is_act or first_active_btn == null:
			first_active_btn = b

	_dropdown_backdrop.visible = true
	_dropdown_panel.reset_size()
	var vp_sz: Vector2 = get_viewport_rect().size
	var g_rect: Rect2 = anchor_btn.get_global_rect()
	var local_origin: Vector2 = get_global_transform_with_canvas().affine_inverse() * g_rect.position
	var est_h: float = 42.0 + float(options.size()) * 32.0
	var est_w: float = maxf(224.0, anchor_btn.size.x + 20.0)
	var px: float = clampf(local_origin.x, 12.0, maxf(12.0, vp_sz.x - est_w - 16.0))
	var py: float = local_origin.y + g_rect.size.y + 4.0
	if py + est_h > vp_sz.y - 16.0:
		py = maxf(16.0, local_origin.y - est_h - 4.0)
	_dropdown_panel.position = Vector2(px, py)
	if first_active_btn != null:
		first_active_btn.grab_focus()


func _build_revert_safety_modal() -> void:
	_revert_modal = ColorRect.new()
	_fill_parent_rect(_revert_modal)
	_revert_modal.color = Color(0.03, 0.02, 0.05, 0.66)
	_revert_modal.visible = false
	_revert_modal.z_index = 60
	add_child(_revert_modal)

	var center: CenterContainer = CenterContainer.new()
	_fill_parent_rect(center)
	_revert_modal.add_child(center)

	var dlg: PanelContainer = PanelContainer.new()
	dlg.custom_minimum_size = Vector2(430, 0)
	dlg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 14, 22.0, 20.0, 16)
	)
	center.add_child(dlg)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	dlg.add_child(vb)

	var ttl: Label = Label.new()
	ttl.text = "Keep Display Settings?"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font_serif != null:
		ttl.add_theme_font_override("font", _font_serif)
	ttl.add_theme_font_size_override("font_size", 17)
	ttl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	vb.add_child(ttl)

	_revert_msg_lbl = Label.new()
	_revert_msg_lbl.text = "Reverting to previous display mode in 15 seconds…"
	_revert_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_revert_msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font_sans != null:
		_revert_msg_lbl.add_theme_font_override("font", _font_sans)
	_revert_msg_lbl.add_theme_font_size_override("font_size", 13)
	_revert_msg_lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	vb.add_child(_revert_msg_lbl)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	vb.add_child(hb)

	var rev_btn: Button = Button.new()
	rev_btn.text = "Revert Now"
	rev_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rev_btn.custom_minimum_size = Vector2(0, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(rev_btn, false, _font_sans, 12)
	rev_btn.pressed.connect(_on_revert_now_pressed)
	hb.add_child(rev_btn)

	var keep_btn: Button = Button.new()
	keep_btn.text = "Keep Changes"
	keep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keep_btn.custom_minimum_size = Vector2(0, 38)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(keep_btn, _font_sans, 13)
	keep_btn.pressed.connect(_on_keep_display_pressed)
	hb.add_child(keep_btn)


# =============================================================================
# Synchronization with GraphicsManager & SaveManager
# =============================================================================
func sync_from_managers() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	var sm: Node = get_node_or_null("/root/SaveManager")
	_suppress_sync = true

	if gm != null:
		var wm: int = int(gm.get("window_mode"))
		var wm_order: PackedInt32Array = PackedInt32Array([1, 0, 2])
		for i: int in range(mini(_win_mode_btns.size(), wm_order.size())):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_win_mode_btns[i], wm == wm_order[i], _font_sans, 11)

		var res: Vector2i = gm.get("resolution") as Vector2i
		if _res_dropdown_btn != null:
			_res_dropdown_btn.text = "%d × %d  ▾" % [res.x, res.y]

		if _mon_row != null and _mon_dropdown_btn != null:
			var m_cnt: int = int(gm.call("get_monitor_count"))
			_mon_row.visible = m_cnt > 1
			_mon_dropdown_btn.text = "Display %d  ▾" % (int(gm.get("monitor_index")) + 1)

		var vs: int = int(gm.get("vsync_option"))
		var vs_names: PackedStringArray = PackedStringArray(["Off", "On", "Adaptive"])
		if _vsync_dropdown_btn != null:
			_vsync_dropdown_btn.text = "V-Sync: %s  ▾" % vs_names[clampi(vs, 0, 2)]

		var fps_cap: int = int(gm.get("max_fps"))
		if _fps_cap_dropdown_btn != null:
			_fps_cap_dropdown_btn.text = ("Max FPS: Unlimited  ▾" if fps_cap <= 0 else "Max FPS: %d  ▾" % fps_cap)

		var preset: int = int(gm.get("current_preset"))
		for pi: int in range(_preset_btns.size()):
			if pi == 4:
				_preset_btns[pi].visible = (preset == 4) or (not _is_compact_studio)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_preset_btns[pi], pi == preset, _font_sans, 11)

		var aa_names: PackedStringArray = PackedStringArray(["Off", "FXAA", "MSAA 2x", "MSAA 4x + FXAA"])
		if _aa_btn != null:
			_aa_btn.text = "AA: %s  ▾" % aa_names[clampi(int(gm.get("aa_mode")), 0, 3)]

		var sc_pct: int = int(roundf(float(gm.get("render_scale_3d")) * 100.0))
		var is_fsr: bool = (int(gm.get("upscaler_mode")) == 1 and sc_pct < 100)
		if _scale_btn != null:
			_scale_btn.text = "3D Scale: %d%% %s  ▾" % [sc_pct, ("FSR 2.2" if is_fsr else "Native" if sc_pct >= 100 else "Bilinear")]

		var sh_names: PackedStringArray = PackedStringArray(["Off", "Low (1024)", "Med (2048)", "High (4096)", "Ultra (Soft)"])
		if _shadow_btn != null:
			_shadow_btn.text = "Shadows: %s  ▾" % sh_names[clampi(int(gm.get("shadow_quality")), 0, 4)]

		var cl_names: PackedStringArray = PackedStringArray(["Low (18m)", "Med (28m)", "High (35m)", "Ultra (45m)"])
		if _cloth_lod_btn != null:
			_cloth_lod_btn.text = "Cloth LOD: %s  ▾" % cl_names[clampi(int(gm.get("cloth_lod_tier")), 0, 3)]

		var bl_names: PackedStringArray = PackedStringArray(["Off", "Balanced", "Cinema HDR"])
		if _bloom_btn != null:
			_bloom_btn.text = "Bloom: %s  ▾" % bl_names[clampi(int(gm.get("bloom_quality")), 0, 2)]

		var pf_names: PackedStringArray = PackedStringArray(["Off", "FPS", "FPS + ms"])
		if _perf_btn != null:
			_perf_btn.text = "FPS Badge: %s  ▾" % pf_names[clampi(int(gm.get("perf_overlay_mode")), 0, 2)]

		var st_idx: int = int(gm.get("anime_shader_style"))
		for si: int in range(_style_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_style_btns[si], si == st_idx, _font_sans, 11)

		var ht_mode: int = int(gm.get("anime_halftone_mode"))
		var ht_str_pct: float = roundf(float(gm.get("anime_halftone_strength")) * 100.0)
		var ht_scale_pct: float = roundf(float(gm.get("anime_halftone_scale")) * 100.0)
		for hi: int in range(_halftone_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_halftone_btns[hi], hi == ht_mode, _font_sans, 11)
		if _halftone_slider != null:
			_halftone_slider.set_value_no_signal(ht_str_pct)
			_halftone_slider.editable = (ht_mode > 0)
			_halftone_slider.modulate = Color(1, 1, 1, 1.0 if ht_mode > 0 else 0.42)
		if _halftone_val_lbl != null:
			_halftone_val_lbl.text = ("Off" if ht_mode == 0 else "%d%%" % int(ht_str_pct))
		if _halftone_scale_slider != null:
			_halftone_scale_slider.set_value_no_signal(ht_scale_pct)
			_halftone_scale_slider.editable = (ht_mode > 0)
			_halftone_scale_slider.modulate = Color(1, 1, 1, 1.0 if ht_mode > 0 else 0.42)
		if _halftone_scale_val_lbl != null:
			_halftone_scale_val_lbl.text = "%d%%" % int(ht_scale_pct)
			_halftone_scale_val_lbl.modulate = Color(1, 1, 1, 1.0 if ht_mode > 0 else 0.48)

		var ol_mode: int = int(gm.get("anime_outline_mode"))
		var ol_str_pct: float = roundf(float(gm.get("anime_outline_strength")) * 100.0)
		for oi: int in range(_outline_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_outline_btns[oi], oi == ol_mode, _font_sans, 11)
		if _outline_slider != null:
			_outline_slider.set_value_no_signal(ol_str_pct)
			_outline_slider.editable = (ol_mode > 0)
			_outline_slider.modulate = Color(1, 1, 1, 1.0 if ol_mode > 0 else 0.42)
		if _outline_val_lbl != null:
			_outline_val_lbl.text = ("Off" if ol_mode == 0 else "%d%%" % int(ol_str_pct))

		var op_prof: int = int(gm.get("optical_profile"))
		for opi: int in range(_optical_profile_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_optical_profile_btns[opi], opi == op_prof, _font_sans, 11)
		var sg_pct: float = roundf(float(gm.get("soft_glow_strength")) * 100.0)
		var hz_pct: float = roundf(float(gm.get("atmospheric_haze_strength")) * 100.0)
		var db_pct: float = roundf(float(gm.get("dof_blur_strength")) * 100.0)
		var df_m: float = roundf(float(gm.get("dof_focus_distance_m")))
		var dt_m: float = roundf(float(gm.get("dof_transition_span_m")))
		var ps_pct: float = roundf(float(gm.get("paint_strokes_strength")) * 100.0)
		var pf_m: float = roundf(float(gm.get("paint_strokes_from_m")))
		var pt_m: float = roundf(float(gm.get("paint_strokes_span_m")))
		var has_blur: bool = db_pct > 0.5
		var has_strokes: bool = ps_pct > 0.5
		if _soft_glow_slider != null:
			_soft_glow_slider.set_value_no_signal(sg_pct)
		if _soft_glow_val_lbl != null:
			_soft_glow_val_lbl.text = ("Off" if sg_pct <= 0.5 else "%d%%" % int(sg_pct))
		if _haze_slider != null:
			_haze_slider.set_value_no_signal(hz_pct)
		if _haze_val_lbl != null:
			_haze_val_lbl.text = ("Off" if hz_pct <= 0.5 else "%d%%" % int(hz_pct))
		if _dof_blur_slider != null:
			_dof_blur_slider.set_value_no_signal(db_pct)
		if _dof_blur_val_lbl != null:
			_dof_blur_val_lbl.text = ("Off" if db_pct <= 0.5 else "%d%%" % int(db_pct))
		if _dof_focus_slider != null:
			_dof_focus_slider.set_value_no_signal(df_m)
			_dof_focus_slider.editable = has_blur
			_dof_focus_slider.modulate = Color(1, 1, 1, 1.0 if has_blur else 0.42)
		if _dof_focus_val_lbl != null:
			_dof_focus_val_lbl.text = "%d m" % int(df_m)
		if _dof_trans_slider != null:
			_dof_trans_slider.set_value_no_signal(dt_m)
			_dof_trans_slider.editable = has_blur
			_dof_trans_slider.modulate = Color(1, 1, 1, 1.0 if has_blur else 0.42)
		if _dof_trans_val_lbl != null:
			_dof_trans_val_lbl.text = "%d m" % int(dt_m)
		var strokes_style: int = int(gm.get("paint_strokes_style"))
		for ss_s: int in range(_strokes_style_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_strokes_style_btns[ss_s], ss_s == strokes_style, _font_sans, 11)
			_strokes_style_btns[ss_s].modulate = Color(1, 1, 1, 1.0 if has_strokes else 0.42)
		if _paint_strokes_slider != null:
			_paint_strokes_slider.set_value_no_signal(ps_pct)
		if _paint_strokes_val_lbl != null:
			_paint_strokes_val_lbl.text = ("Off" if ps_pct <= 0.5 else "%d%%" % int(ps_pct))
		if _strokes_from_slider != null:
			_strokes_from_slider.set_value_no_signal(pf_m)
			_strokes_from_slider.editable = has_strokes
			_strokes_from_slider.modulate = Color(1, 1, 1, 1.0 if has_strokes else 0.42)
		if _strokes_from_val_lbl != null:
			_strokes_from_val_lbl.text = "%d m" % int(pf_m)
		if _strokes_span_slider != null:
			_strokes_span_slider.set_value_no_signal(pt_m)
			_strokes_span_slider.editable = has_strokes
			_strokes_span_slider.modulate = Color(1, 1, 1, 1.0 if has_strokes else 0.42)
		if _strokes_span_val_lbl != null:
			_strokes_span_val_lbl.text = "%d m" % int(pt_m)

		var clouds_on: bool = bool(gm.get("volumetric_clouds_enabled"))
		for ci_s: int in range(_clouds_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_clouds_btns[ci_s], (ci_s == 1) == clouds_on, _font_sans, 11)
		var forest_m: int = int(gm.get("distant_forest_mode"))
		for fi_s: int in range(_forest_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_forest_btns[fi_s], fi_s == forest_m, _font_sans, 11)
		var bd_m: int = int(gm.get("stage_backdrop_mode"))
		for bi_s: int in range(_backdrop_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_backdrop_btns[bi_s], bi_s == bd_m, _font_sans, 11)

	if sm != null:
		var fm_idx: int = clampi(int(sm.get("flight_control_mode")), 0, 2)
		for fi_s2: int in range(_flight_mode_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_flight_mode_btns[fi_s2], fi_s2 == fm_idx, _font_sans, 11)
		_sync_toggle_btn(_cb_wind_assist, bool(sm.get("flight_wind_assist")))
		_sync_toggle_btn(_cb_steady_cam, bool(sm.get("flight_steady_camera")))
		_sync_toggle_btn(_cb_invert_pitch, bool(sm.get("flight_invert_pitch")))
		_sync_toggle_btn(_cb_auto_gallop, bool(sm.get("auto_gallop_assist")))
		_sync_toggle_btn(_cb_race_guide, bool(sm.get("race_guide_enabled")))
		_sync_toggle_btn(_cb_rail_assist, bool(sm.get("race_rail_assist_enabled")))
		_sync_toggle_btn(_cb_cam_shake, bool(sm.get("camera_shake_enabled")))

	_suppress_sync = false


func _sync_toggle_btn(btn: Button, on: bool) -> void:
	if btn == null:
		return
	btn.set_pressed_no_signal(on)
	btn.text = "ON" if on else "OFF"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(btn, on, _font_sans, 12)


# =============================================================================
# Interaction Callbacks
# =============================================================================
func _on_select_window_mode(wm_val: int) -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var res: Vector2i = gm.get("resolution") as Vector2i
	var mon: int = int(gm.get("monitor_index"))
	var pending: bool = bool(gm.call("request_display_change", wm_val, res, mon))
	if not pending:
		toast_requested.emit("Window mode: %s" % String(gm.call("get_window_mode_label", wm_val)))


func _on_open_resolution_dropdown() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_res: Vector2i = gm.get("resolution") as Vector2i
	var list: Array = gm.call("get_available_resolutions") as Array
	var opts: Array[Dictionary] = []
	for item: Variant in list:
		var r: Vector2i = item as Vector2i
		opts.append({
			"label": "%d × %d" % [r.x, r.y],
			"active": r == cur_res,
			"callback": func() -> void:
				var wm: int = int(gm.get("window_mode"))
				var mon: int = int(gm.get("monitor_index"))
				var pending: bool = bool(gm.call("request_display_change", wm, r, mon))
				if not pending:
					toast_requested.emit("Resolution set to %d × %d" % [r.x, r.y])
		})
	_open_dropdown_near(_res_dropdown_btn, "Display Resolution", opts)


func _on_open_monitor_dropdown() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cnt: int = int(gm.call("get_monitor_count"))
	var cur_m: int = int(gm.get("monitor_index"))
	var opts: Array[Dictionary] = []
	for mi: int in range(cnt):
		var cap_m: int = mi
		opts.append({
			"label": "Display %d" % (mi + 1),
			"active": mi == cur_m,
			"callback": func() -> void:
				var wm: int = int(gm.get("window_mode"))
				var res: Vector2i = gm.get("resolution") as Vector2i
				gm.call("request_display_change", wm, res, cap_m)
		})
	_open_dropdown_near(_mon_dropdown_btn, "Target Display", opts)


func _on_open_vsync_dropdown() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_vs: int = int(gm.get("vsync_option"))
	var labels: PackedStringArray = PackedStringArray(["V-Sync Off", "V-Sync On (Recommended)", "Adaptive V-Sync"])
	var opts: Array[Dictionary] = []
	for vi: int in range(labels.size()):
		var cap_v: int = vi
		opts.append({
			"label": labels[vi],
			"active": vi == cur_vs,
			"callback": func() -> void:
				gm.call("set_vsync_and_fps", cap_v, int(gm.get("max_fps")))
				toast_requested.emit(labels[cap_v])
		})
	_open_dropdown_near(_vsync_dropdown_btn, "Vertical Sync", opts)


func _on_open_fps_cap_dropdown() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_cap: int = int(gm.get("max_fps"))
	var caps: PackedInt32Array = PackedInt32Array([0, 60, 120, 144, 240])
	var opts: Array[Dictionary] = []
	for c: int in caps:
		var cap_c: int = c
		var lbl: String = "Unlimited" if c == 0 else "%d FPS" % c
		opts.append({
			"label": lbl,
			"active": c == cur_cap,
			"callback": func() -> void:
				gm.call("set_vsync_and_fps", int(gm.get("vsync_option")), cap_c)
				toast_requested.emit("Frame limit: %s" % lbl)
		})
	_open_dropdown_near(_fps_cap_dropdown_btn, "Frame Rate Limit", opts)


func _on_select_quality_preset(preset_idx: int) -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	gm.call("apply_preset", preset_idx)
	toast_requested.emit("Quality Preset: %s" % String(gm.call("get_preset_label", preset_idx)))


func _on_open_aa_dropdown() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_aa: int = int(gm.get("aa_mode"))
	var labels: PackedStringArray = PackedStringArray(["Off", "FXAA (Fast)", "MSAA 2×", "MSAA 4× + FXAA"])
	var opts: Array[Dictionary] = []
	for ai: int in range(labels.size()):
		var cap_a: int = ai
		opts.append({
			"label": labels[ai],
			"active": ai == cur_aa,
			"callback": func() -> void:
				gm.call("set_aa_mode", cap_a)
				toast_requested.emit("Anti-Aliasing: %s" % labels[cap_a])
		})
	_open_dropdown_near(_aa_btn, "Anti-Aliasing", opts)


func _on_open_scale_dropdown() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_sc: int = int(roundf(float(gm.get("render_scale_3d")) * 100.0))
	var cur_up: int = int(gm.get("upscaler_mode"))
	var specs: Array[Dictionary] = [
		{"lbl": "100% (Native)", "sc": 1.00, "up": 0},
		{"lbl": "85% (FSR 2.2 Quality)", "sc": 0.85, "up": 1},
		{"lbl": "75% (FSR 2.2 Balanced)", "sc": 0.75, "up": 1},
		{"lbl": "67% (FSR 2.2 Performance)", "sc": 0.67, "up": 1},
		{"lbl": "75% (Bilinear)", "sc": 0.75, "up": 0},
	]
	var opts: Array[Dictionary] = []
	for sp: Dictionary in specs:
		var s_val: float = float(sp["sc"])
		var u_val: int = int(sp["up"])
		var s_lbl: String = String(sp["lbl"])
		opts.append({
			"label": s_lbl,
			"active": (int(roundf(s_val * 100.0)) == cur_sc and u_val == cur_up),
			"callback": func() -> void:
				gm.call("set_render_scale_and_upscaler", s_val, u_val)
				toast_requested.emit("3D Render Scale: %s" % s_lbl)
		})
	_open_dropdown_near(_scale_btn, "3D Render Scale & Upscaler", opts)


func _on_open_shadow_dropdown() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_sh: int = int(gm.get("shadow_quality"))
	var labels: PackedStringArray = PackedStringArray([
		"Off",
		"Low (1024 Hard)",
		"Medium (2048 Soft)",
		"High (4096 Soft)",
		"Ultra (4096 High-Filter)",
	])
	var opts: Array[Dictionary] = []
	for si: int in range(labels.size()):
		var cap_s: int = si
		opts.append({
			"label": labels[si],
			"active": si == cur_sh,
			"callback": func() -> void:
				gm.call("set_shadow_quality", cap_s)
				toast_requested.emit("Sun Shadows: %s" % labels[cap_s])
		})
	_open_dropdown_near(_shadow_btn, "Directional Sun Shadows", opts)


func _on_open_cloth_lod_dropdown() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_cl: int = int(gm.get("cloth_lod_tier"))
	var labels: PackedStringArray = PackedStringArray([
		"Low (18 m Cutoff)",
		"Medium (28 m Cutoff)",
		"High (35 m Planar-DAT)",
		"Ultra (45 m Full Field)",
	])
	var opts: Array[Dictionary] = []
	for ci: int in range(labels.size()):
		var cap_c: int = ci
		opts.append({
			"label": labels[ci],
			"active": ci == cur_cl,
			"callback": func() -> void:
				gm.call("set_cloth_lod_tier", cap_c)
				toast_requested.emit("Cloth & Spring LOD: %s" % labels[cap_c])
		})
	_open_dropdown_near(_cloth_lod_btn, "Cloth & Hair Physics Distance", opts)


func _on_open_bloom_dropdown() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_bl: int = int(gm.get("bloom_quality"))
	var labels: PackedStringArray = PackedStringArray(["Off", "Balanced AgX", "Cinema HDR"])
	var opts: Array[Dictionary] = []
	for bi: int in range(labels.size()):
		var cap_b: int = bi
		opts.append({
			"label": labels[bi],
			"active": bi == cur_bl,
			"callback": func() -> void:
				gm.call("set_bloom_quality", cap_b)
				toast_requested.emit("Post-FX Bloom: %s" % labels[cap_b])
		})
	_open_dropdown_near(_bloom_btn, "AgX Glow & Bloom", opts)


func _on_open_perf_dropdown() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_pf: int = int(gm.get("perf_overlay_mode"))
	var labels: PackedStringArray = PackedStringArray(["Off", "Live FPS", "Live FPS + Frame Time (ms)"])
	var opts: Array[Dictionary] = []
	for pi: int in range(labels.size()):
		var cap_p: int = pi
		opts.append({
			"label": labels[pi],
			"active": pi == cur_pf,
			"callback": func() -> void:
				gm.call("set_perf_overlay_mode", cap_p)
				toast_requested.emit("Performance Badge: %s" % labels[cap_p])
		})
	_open_dropdown_near(_perf_btn, "Performance Overlay", opts)


func _on_select_anime_style(style_idx: int) -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	gm.call("set_anime_shader_style", style_idx)
	toast_requested.emit("Anime Style: %s" % String(gm.call("get_anime_style_label", style_idx)))


func _on_select_halftone_mode(mode_idx: int) -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_str: float = float(gm.get("anime_halftone_strength"))
	if mode_idx > 0 and cur_str <= 0.02:
		cur_str = 0.50
	gm.call("set_anime_halftone", mode_idx, cur_str)
	var lbl: String = String(gm.call("get_halftone_mode_label", mode_idx)) if gm.has_method("get_halftone_mode_label") else ("No Halftone" if mode_idx == 0 else "Halftone")
	toast_requested.emit("Halftone: %s" % (lbl if mode_idx == 0 else "%s (%d%%)" % [lbl, int(roundf(cur_str * 100.0))]))


func _on_halftone_strength_changed(val_pct: float) -> void:
	if _suppress_sync:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_mode: int = int(gm.get("anime_halftone_mode"))
	if val_pct <= 0.5:
		cur_mode = 0
	elif cur_mode == 0:
		cur_mode = 1
	gm.call("set_anime_halftone", cur_mode, clampf(val_pct / 100.0, 0.0, 1.0))


func _on_halftone_scale_changed(val_pct: float) -> void:
	if _suppress_sync:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	gm.call("set_anime_halftone_scale", clampf(val_pct / 100.0, 0.25, 2.0))


func _on_select_outline_mode(mode_idx: int) -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_str: float = float(gm.get("anime_outline_strength"))
	if mode_idx > 0 and cur_str <= 0.02:
		cur_str = 1.00
	gm.call("set_anime_outline", mode_idx, cur_str)
	toast_requested.emit("Outlines: %s" % String(gm.call("get_outline_mode_label", mode_idx)))


func _on_outline_strength_changed(val_pct: float) -> void:
	if _suppress_sync:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	var cur_mode: int = int(gm.get("anime_outline_mode"))
	if cur_mode == 0 and val_pct > 1.0:
		cur_mode = 1
	gm.call("set_anime_outline", cur_mode, clampf(val_pct / 100.0, 0.0, 1.5))


func _on_select_optical_profile(prof_idx: int) -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	gm.call("set_optical_profile", prof_idx)
	toast_requested.emit("Optical Profile: %s" % String(gm.call("get_optical_profile_label", prof_idx)))


func _on_soft_glow_changed(val_pct: float) -> void:
	if _suppress_sync:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("set_soft_glow_strength"):
		gm.call("set_soft_glow_strength", clampf(val_pct / 100.0, 0.0, 2.0))


func _on_haze_changed(val_pct: float) -> void:
	if _suppress_sync:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("set_atmospheric_haze_strength"):
		gm.call("set_atmospheric_haze_strength", clampf(val_pct / 100.0, 0.0, 2.0))


func _on_dof_blur_changed(val_pct: float) -> void:
	if _suppress_sync:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("set_dof_blur_strength"):
		gm.call("set_dof_blur_strength", clampf(val_pct / 100.0, 0.0, 2.0))


func _on_dof_focus_changed(val_m: float) -> void:
	if _suppress_sync:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("set_dof_focus_distance_m"):
		gm.call("set_dof_focus_distance_m", clampf(val_m, 12.0, 160.0))


func _on_dof_trans_changed(val_m: float) -> void:
	if _suppress_sync:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("set_dof_transition_span_m"):
		gm.call("set_dof_transition_span_m", clampf(val_m, 80.0, 320.0))


func _on_select_strokes_style(style_idx: int) -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	gm.call("set_paint_strokes_style", style_idx)
	toast_requested.emit("Paint Strokes Style: %s" % String(gm.call("get_paint_strokes_style_label", style_idx)))


func _on_paint_strokes_changed(val_pct: float) -> void:
	if _suppress_sync:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("set_paint_strokes_strength"):
		gm.call("set_paint_strokes_strength", clampf(val_pct / 100.0, 0.0, 2.0))


func _on_strokes_from_changed(val_m: float) -> void:
	if _suppress_sync:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("set_paint_strokes_from_m"):
		gm.call("set_paint_strokes_from_m", val_m)


func _on_strokes_span_changed(val_m: float) -> void:
	if _suppress_sync:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("set_paint_strokes_span_m"):
		gm.call("set_paint_strokes_span_m", val_m)


func _on_select_volumetric_clouds(enabled: bool) -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("set_volumetric_clouds_enabled"):
		gm.call("set_volumetric_clouds_enabled", enabled)
	toast_requested.emit("Sky Clouds [F6]: %s" % ("3D Shinkai Clouds ON" if enabled else "Off (2D Sky Dome)"))


func _on_select_distant_forest_mode(mode_idx: int) -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("set_distant_forest_mode"):
		gm.call("set_distant_forest_mode", mode_idx)
		toast_requested.emit("Distant Forests [F7]: %s" % String(gm.call("get_distant_forest_mode_label", mode_idx)))


func _on_select_stage_backdrop_mode(mode_idx: int) -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("set_stage_backdrop_mode"):
		gm.call("set_stage_backdrop_mode", mode_idx)
		toast_requested.emit("Stage Backdrop [F8]: %s" % String(gm.call("get_stage_backdrop_mode_label", mode_idx)))


func _set_gameplay_flag(prop_name: String, on: bool, display_label: String) -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null:
		return
	sm.set(prop_name, on)
	if sm.has_method("save_gameplay_settings"):
		sm.call("save_gameplay_settings")
	toast_requested.emit("%s: %s" % [display_label, "ON" if on else "OFF"])


func _on_reset_defaults_pressed() -> void:
	close_dropdown()
	if _active_tab == 1:
		var sm: Node = get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method("reset_gameplay_settings"):
			sm.call("reset_gameplay_settings", true)
		toast_requested.emit("Gameplay & flight settings restored to defaults")
	else:
		var gm: Node = get_node_or_null("/root/GraphicsManager")
		if gm != null and gm.has_method("reset_to_defaults"):
			gm.call("reset_to_defaults", true, true)
		toast_requested.emit("Graphics & Anime Shader settings restored to defaults")


func _on_apply_and_save_pressed() -> void:
	close_dropdown()
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("save_settings"):
		gm.call("save_settings")
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("save_gameplay_settings"):
		sm.call("save_gameplay_settings")
	toast_requested.emit("Settings applied and saved")
	back_requested.emit()


func _on_display_revert_tick(seconds_left: int) -> void:
	if _revert_modal == null or _revert_msg_lbl == null:
		return
	_revert_modal.visible = true
	_revert_msg_lbl.text = "Keep the new display mode and resolution?\nAutomatically reverting in %d seconds…" % seconds_left


func _on_display_revert_resolved(kept: bool) -> void:
	if _revert_modal != null:
		_revert_modal.visible = false
	toast_requested.emit("Display changes saved" if kept else "Reverted to previous display settings")


func _on_revert_now_pressed() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("revert_display_change"):
		gm.call("revert_display_change")


func _on_keep_display_pressed() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("confirm_display_change"):
		gm.call("confirm_display_change")
