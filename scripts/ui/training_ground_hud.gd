class_name TrainingGroundHud
extends Control

# Option U3 — Style 1: Refined Royal Glass Proving Grounds HUD & Collapsible [Tab] Feel & Stage Lab.
# 100% compliant with docs/UI_STYLE_GUIDE.md (RoyalAtelierThemeBuilder.GLASS_*, Cinzel-Bold + Nunito-SemiBold).

const FONT_SERIF_PATH: String = "res://scenes/ui/fonts/Cinzel-Bold.ttf"
const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"

signal return_to_menu_requested()
signal whistle_mount_selected(mount_id: StringName)
signal recall_all_mounts_requested()
signal teleport_requested(zone_id: StringName)
signal lighting_preset_selected(preset_id: String)
signal feel_drawer_toggled(is_open: bool)
signal settings_overlay_toggled(is_open: bool)
signal gaussian_clouds_toggled(enabled: bool)
signal distant_forest_mode_cycled(mode: int)
signal world_wind_preset_cycled(preset_idx: int)
signal world_wind_dir_changed(yaw_deg: float)
signal world_wind_gust_requested()
signal weapon_slot_requested(weapon_id: StringName)
signal cursor_overlay_state_changed(is_open: bool)
signal solo_race_restart_requested()

var _font_serif: Font = null
var _font_sans: Font = null

var _top_left_bar: HBoxContainer = null
var _back_btn: Button = null
var _stage_bar_panel: PanelContainer = null
var _stage_nav_btns: Array[Button] = []
var _mode_title_lbl: Label = null
var _mode_sub_lbl: Label = null
var _lap_pill: PanelContainer = null
var _lap_lbl: Label = null

var _prompt_panel: PanelContainer = null
var _prompt_title_lbl: Label = null
var _prompt_sub_lbl: Label = null
var _prompt_target_3d: Node3D = null
var _prompt_visible: bool = false

var _telemetry_panel: PanelContainer = null
var _speed_lbl: Label = null
var _gait_badge_panel: PanelContainer = null
var _gait_lbl: Label = null
var _drift_bar_bg: Panel = null
var _drift_bar_fill: ColorRect = null
var _controls_hint_lbl: Label = null

var _whistle_popover: PanelContainer = null
var _teleport_popover: PanelContainer = null
var _world_popover: PanelContainer = null
var _world_btn: Button = null

var _feel_drawer: PanelContainer = null
var _feel_open: bool = false
var _fps_badge_lbl: Label = null
var _ab_perf_lbl: Label = null
var _ab_clouds_btn: Button = null
var _ab_clouds_on: bool = true
var _ab_forest_btn: Button = null
var _ab_forest_mode: int = 2
var _ab_wind_btn: Button = null
var _ab_wind_preset: int = 1
var _sl_wind_dir: HSlider = null
var _wind_dir_val_lbl: Label = null
var _sl_turn: HSlider = null
var _sl_grip: HSlider = null
var _sl_accel: HSlider = null
var _sl_pitch: HSlider = null
var _sl_fov: HSlider = null
var _sl_cam_stiff: HSlider = null
var _val_labels: Dictionary = {}
var _assist_btns: Dictionary = {}
var _flight_mode_btns: Array[Button] = []
var _bow_mode_btns: Array[Button] = []
var _lock_mode_btns: Array[Button] = []
var _style_btns: Array[Button] = []
var _gfx_btns: Array[Button] = []
var _opt_profile_btns: Array[Button] = []
var _sl_opt_glow: HSlider = null
var _sl_opt_haze: HSlider = null
var _sl_opt_dof: HSlider = null
var _sl_opt_focus: HSlider = null
var _sl_opt_trans: HSlider = null
var _strokes_style_btns: Array[Button] = []
var _sl_opt_strokes: HSlider = null
var _sl_opt_strokes_from: HSlider = null
var _sl_opt_strokes_span: HSlider = null

var _toast_panel: PanelContainer = null
var _toast_lbl: Label = null
var _toast_timer: float = 0.0
var _boundary_banner_panel: PanelContainer = null
var _boundary_banner_lbl: Label = null
var _boundary_active: bool = false
var _boundary_msg: String = ""
var _landing_dismount_active: bool = false
var _ui_hidden: bool = false
var _unhide_btn: Button = null

# In-Game ESC Royal Game Menu & Shared Graphics/Controls Settings Overlay (Style 1: Refined Royal Glass)
var _esc_menu_backdrop: ColorRect = null
var _esc_menu_resume_btn: Button = null
var _esc_mouse_steer_btn: Button = null
var _esc_race_guide_btn: Button = null
var _esc_rail_assist_btn: Button = null
var _esc_reset_btn: Button = null
var _esc_menu_open: bool = false
var _settings_panel: RoyalSettingsPanel = null
var _settings_open: bool = false
var _solo_race_mode: bool = false
var external_modal_open: bool = false
var _whistle_btn: Button = null
var _tp_btn: Button = null
var _feel_btn: Button = null
var _esc_feel_btn: Button = null
var _esc_gfx_btn: Button = null
var _esc_quit_btn: Button = null

# V10 Phase 3 — Combat Weapon Hotbar, Gold Bow Aim Reticle, Hit Callout, Armory Prompt, Sky-Eyrie Compass & GPU Warm-Up Curtain
var _eyrie_compass_pill: PanelContainer = null
var _eyrie_compass_lbl: Label = null
var _weapon_hotbar_panel: PanelContainer = null
var _weapon_slot_btns: Dictionary = {}
var _active_weapon_id: StringName = &"wooden_sword"
var _armory_prompt_panel: PanelContainer = null
var _armory_prompt_lbl: Label = null
var _bow_reticle_root: Control = null
var _bow_draw_fill: ColorRect = null
var _bow_cross_bars: Array[ColorRect] = []
var _combat_hit_panel: PanelContainer = null
var _combat_hit_head_lbl: Label = null
var _combat_hit_sub_lbl: Label = null
var _combat_hit_timer: float = 0.0
var _warmup_curtain: ColorRect = null

# V12 Combat Overlay: Spinning Royal Hard-Lock Crest, Soft-Lock Diamond, Lead-Pip & Hairline Radial Charge Arc!
var _combat_overlay_draw: Control = null
var _lock_hard_target: Node3D = null
var _lock_soft_target: Node3D = null
var _lock_lead_ws: Vector3 = Vector3.ZERO
var _lock_has_lead: bool = false
var _lock_spin_rad: float = 0.0
var _charge_active: bool = false
var _charge_ratio: float = 0.0
var _charge_tier: int = 0
var _charge_is_secondary: bool = false
var _charge_label: String = ""
var _charge_pill_panel: PanelContainer = null
var _charge_lbl_node: Label = null

var _bound_racer: RacerEntity = null
var _bound_camera: RacerChaseCamera3D = null
var _suppress_slider_cb: bool = false
var _smoothed_fps: float = 60.0
var _smoothed_ms: float = 16.6


func _ready() -> void:
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font_serif = ResourceLoader.load(FONT_SERIF_PATH) as Font
	_font_sans = ResourceLoader.load(FONT_SANS_PATH) as Font
	_build_ui()
	var gm_c: Node = get_node_or_null("/root/GraphicsManager")
	if gm_c != null and gm_c.has_signal("graphics_settings_changed") and not gm_c.is_connected("graphics_settings_changed", _sync_assists_and_graphics_buttons):
		gm_c.connect("graphics_settings_changed", _sync_assists_and_graphics_buttons)
	var sm_c: Node = get_node_or_null("/root/SaveManager")
	if sm_c != null and sm_c.has_signal("gameplay_settings_changed") and not sm_c.is_connected("gameplay_settings_changed", _sync_assists_and_graphics_buttons):
		sm_c.connect("gameplay_settings_changed", _sync_assists_and_graphics_buttons)
	_sync_assists_and_graphics_buttons()


func bind_camera_and_racer(cam_rig: RacerChaseCamera3D, racer: RacerEntity) -> void:
	_bound_camera = cam_rig
	_bound_racer = racer
	_sync_feel_sliders_from_active()
	_update_header_mode_text()


func populate_whistle_mounts(mounts_list: Array[MountData]) -> void:
	if _whistle_popover == null:
		return
	var vb: VBoxContainer = _whistle_popover.get_child(0) as VBoxContainer
	if vb == null:
		return
	for ch: Node in vb.get_children():
		vb.remove_child(ch)
		ch.queue_free()

	vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Royal Whistle  [R]", _font_sans, "Instant Summon"))
	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	var cols: HBoxContainer = HBoxContainer.new()
	cols.add_theme_constant_override("separation", 8)
	vb.add_child(cols)

	var col_g: VBoxContainer = VBoxContainer.new()
	col_g.add_theme_constant_override("separation", 4)
	cols.add_child(col_g)
	col_g.add_child(RoyalAtelierThemeBuilder.make_section_header("Terrestrial (5)", _font_sans))

	var col_s: VBoxContainer = VBoxContainer.new()
	col_s.add_theme_constant_override("separation", 4)
	cols.add_child(col_s)
	col_s.add_child(RoyalAtelierThemeBuilder.make_section_header("Sky-Wing (5)", _font_sans))

	var g_btns: Array[Button] = []
	var s_btns: Array[Button] = []
	var sm: Node = get_node_or_null("/root/SaveManager")
	for md: MountData in mounts_list:
		if md == null:
			continue
		var owned: bool = true
		if sm != null and sm.has_method("is_mount_owned"):
			owned = bool(sm.call("is_mount_owned", md.id))
		var b: Button = Button.new()
		b.text = md.display_name if owned else "%s  [Locked]" % md.display_name
		b.custom_minimum_size = Vector2(158, 28)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = not owned
		RoyalAtelierThemeBuilder.apply_glass_pill_button(b, false, _font_sans, 11)
		if not owned:
			b.add_theme_color_override("font_disabled_color", RoyalAtelierThemeBuilder.GLASS_TEXT_LOCKED)
		var mid_cap: StringName = md.id
		b.pressed.connect(func() -> void:
			if _whistle_popover == null or not _whistle_popover.visible:
				return
			_close_popovers()
			whistle_mount_selected.emit(mid_cap)
		)
		if md.domain == MountData.MountDomain.SKY:
			col_s.add_child(b)
			s_btns.append(b)
		else:
			col_g.add_child(b)
			g_btns.append(b)

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	var recall_btn: Button = Button.new()
	recall_btn.text = "Recall All Unmounted Steeds to Stalls"
	recall_btn.custom_minimum_size = Vector2(324, 28)
	recall_btn.focus_mode = Control.FOCUS_NONE
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(recall_btn, _font_sans, 11)
	recall_btn.pressed.connect(func() -> void:
		if _whistle_popover == null or not _whistle_popover.visible:
			return
		_close_popovers()
		recall_all_mounts_requested.emit()
	)
	vb.add_child(recall_btn)

	# Wire 2-column + bottom CTA gamepad focus neighbor chain
	for gi: int in range(g_btns.size()):
		var gb: Button = g_btns[gi]
		var prev_g: Control = recall_btn if gi == 0 else g_btns[gi - 1]
		var next_g: Control = recall_btn if gi == g_btns.size() - 1 else g_btns[gi + 1]
		gb.focus_neighbor_top = gb.get_path_to(prev_g)
		gb.focus_neighbor_bottom = gb.get_path_to(next_g)
		if gi < s_btns.size():
			gb.focus_neighbor_right = gb.get_path_to(s_btns[gi])
			gb.focus_neighbor_left = gb.get_path_to(s_btns[gi])
	for si: int in range(s_btns.size()):
		var sb2: Button = s_btns[si]
		var prev_s: Control = recall_btn if si == 0 else s_btns[si - 1]
		var next_s: Control = recall_btn if si == s_btns.size() - 1 else s_btns[si + 1]
		sb2.focus_neighbor_top = sb2.get_path_to(prev_s)
		sb2.focus_neighbor_bottom = sb2.get_path_to(next_s)
		if si < g_btns.size():
			sb2.focus_neighbor_left = sb2.get_path_to(g_btns[si])
			sb2.focus_neighbor_right = sb2.get_path_to(g_btns[si])
	if not g_btns.is_empty():
		recall_btn.focus_neighbor_top = recall_btn.get_path_to(g_btns[g_btns.size() - 1])
		recall_btn.focus_neighbor_bottom = recall_btn.get_path_to(g_btns[0])
		_whistle_popover.set_meta("initial_focus", g_btns[0])


func set_mount_prompt(show_now: bool, target_node: Node3D, title_str: String, sub_str: String) -> void:
	_prompt_visible = show_now and target_node != null
	_prompt_target_3d = target_node
	if _prompt_panel != null:
		_prompt_panel.visible = _prompt_visible and not _ui_hidden
	if _prompt_visible:
		_prompt_title_lbl.text = "[ E / Y ]  Mount %s" % title_str
		_prompt_sub_lbl.text = sub_str


func update_course_progress_text(lap_text: String) -> void:
	if _lap_pill == null or _lap_lbl == null:
		return
	_lap_pill.visible = (not lap_text.is_empty()) and (not _ui_hidden)
	_lap_lbl.text = lap_text


func set_world_label(short_lbl: String) -> void:
	if _world_btn != null:
		_world_btn.text = "World: %s ▾" % short_lbl


func set_gaussian_clouds_state(enabled: bool, puff_count: int = 0) -> void:
	_ab_clouds_on = enabled
	if _ab_clouds_btn == null:
		return
	if enabled:
		_ab_clouds_btn.text = "Gaussian Clouds [F6]: ON (%d puffs)" % puff_count if puff_count > 0 else "Gaussian Clouds [F6]: ON (After)"
	else:
		_ab_clouds_btn.text = "Gaussian Clouds [F6]: OFF (Before)"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_ab_clouds_btn, enabled, _font_sans, 11)


func set_distant_forest_mode_state(mode: int) -> void:
	_ab_forest_mode = clampi(mode, 0, 2)
	if _ab_forest_btn == null:
		return
	var names: PackedStringArray = PackedStringArray([
		"Distant Forest [F7]: Full Detail Far Out",
		"Distant Forest [F7]: Valley Only",
		"Distant Forest [F7]: Valley and Hills",
	])
	_ab_forest_btn.text = names[_ab_forest_mode]
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_ab_forest_btn, _ab_forest_mode > 0, _font_sans, 11)


func set_world_wind_state(preset_idx: int, label_text: String, yaw_deg: float) -> void:
	_ab_wind_preset = clampi(preset_idx, 0, 3)
	if _ab_wind_btn != null:
		_ab_wind_btn.text = "Wind [F9]: %s" % label_text
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_ab_wind_btn, _ab_wind_preset > 0, _font_sans, 11)
	var deg_360: float = fposmod(yaw_deg, 360.0)
	if _sl_wind_dir != null:
		_suppress_slider_cb = true
		_sl_wind_dir.value = deg_360
		_suppress_slider_cb = false
	if _wind_dir_val_lbl != null:
		_wind_dir_val_lbl.text = "%d°" % int(roundf(deg_360))


func show_toast(msg: String, duration_sec: float = 2.8) -> void:
	if _toast_panel == null or _toast_lbl == null:
		return
	_toast_lbl.text = msg
	_toast_panel.visible = not _ui_hidden
	_toast_panel.modulate.a = 1.0
	_toast_timer = duration_sec


func set_boundary_warning(is_active: bool, msg: String) -> void:
	_boundary_active = is_active
	_boundary_msg = msg
	_refresh_status_banner()


func set_landing_to_dismount_banner(active: bool) -> void:
	_landing_dismount_active = active
	_refresh_status_banner()


func _refresh_status_banner() -> void:
	if _boundary_banner_panel == null or _boundary_banner_lbl == null:
		return
	if _landing_dismount_active:
		_boundary_banner_lbl.text = "✦ Descending to Dismount…  Press [Space] or [E] to Cancel"
		_boundary_banner_panel.visible = not _ui_hidden and not _settings_open
	elif _boundary_active and not _boundary_msg.is_empty():
		_boundary_banner_lbl.text = _boundary_msg
		_boundary_banner_panel.visible = not _ui_hidden and not _settings_open
	else:
		_boundary_banner_panel.visible = false


func _release_all_ui_focus() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var foc: Control = vp.gui_get_focus_owner()
	if foc != null and is_instance_valid(foc):
		foc.release_focus()


func _set_popover_buttons_focusable(node: Node, focusable: bool) -> void:
	if node == null:
		return
	if node is Button:
		(node as Button).focus_mode = Control.FOCUS_ALL if focusable else Control.FOCUS_NONE
	for ch: Node in node.get_children():
		_set_popover_buttons_focusable(ch, focusable)


func set_feel_drawer_open(open_now: bool) -> void:
	if _solo_race_mode and open_now:
		return
	_feel_open = open_now
	_close_popovers()
	if _feel_drawer != null:
		_feel_drawer.visible = _feel_open and not _ui_hidden
	if _feel_open:
		_sync_feel_sliders_from_active()
		_sync_assists_and_graphics_buttons()
		if _sl_turn != null and _sl_turn.is_inside_tree() and _feel_drawer != null and _feel_drawer.visible:
			_sl_turn.grab_focus()
	else:
		_release_all_ui_focus()
	feel_drawer_toggled.emit(_feel_open)
	cursor_overlay_state_changed.emit(is_any_cursor_overlay_open())


func is_feel_drawer_open() -> bool:
	return _feel_open


func is_game_menu_or_settings_open() -> bool:
	return _esc_menu_open or _settings_open


func is_any_cursor_overlay_open() -> bool:
	return _esc_menu_open or _settings_open or _feel_open or _has_open_popover()


func set_game_menu_open(open: bool) -> void:
	_esc_menu_open = open
	if open:
		_close_popovers()
		if _feel_open:
			set_feel_drawer_open(false)
		if _settings_open:
			set_settings_open(false)
		_sync_assists_and_graphics_buttons()
	if _esc_menu_backdrop != null:
		_esc_menu_backdrop.visible = open
	if open and _esc_menu_resume_btn != null:
		_esc_menu_resume_btn.grab_focus()
	elif not open:
		_release_all_ui_focus()
	cursor_overlay_state_changed.emit(is_any_cursor_overlay_open())


func set_settings_open(open: bool, tab_idx: int = 0) -> void:
	_settings_open = open
	if open:
		_close_popovers()
		if _feel_open:
			set_feel_drawer_open(false)
		_esc_menu_open = false
		if _esc_menu_backdrop != null:
			_esc_menu_backdrop.visible = false
	if _settings_panel != null:
		_settings_panel.visible = open
		if open:
			_settings_panel.select_tab(tab_idx)
			_settings_panel.grab_initial_focus()
		else:
			_release_all_ui_focus()
	if _top_left_bar != null:
		_top_left_bar.visible = (not _ui_hidden) and (not open)
	if _telemetry_panel != null:
		_telemetry_panel.visible = (not _ui_hidden) and (not open)
	if _weapon_hotbar_panel != null:
		_weapon_hotbar_panel.visible = (not _ui_hidden) and (not open)
	if _toast_panel != null:
		var t_anchor: float = 0.69 if open else 0.5
		_toast_panel.anchor_left = t_anchor
		_toast_panel.anchor_right = t_anchor
	settings_overlay_toggled.emit(open)
	cursor_overlay_state_changed.emit(is_any_cursor_overlay_open())


func set_active_weapon(weapon_id: StringName) -> void:
	_active_weapon_id = weapon_id
	for k: Variant in _weapon_slot_btns.keys():
		var kid: StringName = StringName(String(k))
		var b: Button = _weapon_slot_btns[k] as Button
		if b != null:
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, kid == _active_weapon_id, _font_sans, 11)


func set_bow_reticle_state(is_aiming: bool, draw_ratio: float) -> void:
	if _bow_reticle_root == null:
		return
	_bow_reticle_root.visible = is_aiming and not _ui_hidden and not is_any_cursor_overlay_open()
	if not _bow_reticle_root.visible:
		return
	var r: float = clampf(draw_ratio, 0.0, 1.0)
	var spread_px: float = lerpf(16.0, 5.0, r)
	var ret_col: Color = Color(1.0, 0.88, 0.36, 0.96) if r >= 0.88 else Color(0.98, 0.95, 0.86, 0.88)
	if _bow_cross_bars.size() == 4:
		_bow_cross_bars[0].position = Vector2(-1.0, -spread_px - 9.0)
		_bow_cross_bars[1].position = Vector2(-1.0, spread_px)
		_bow_cross_bars[2].position = Vector2(-spread_px - 9.0, -1.0)
		_bow_cross_bars[3].position = Vector2(spread_px, -1.0)
		for bar: ColorRect in _bow_cross_bars:
			bar.color = ret_col
	if _bow_draw_fill != null:
		_bow_draw_fill.anchor_right = r
		_bow_draw_fill.color = Color(1.0, 0.84, 0.28, 0.98) if r >= 0.88 else Color(0.95, 0.78, 0.42, 0.85)


func show_combat_hit(headline: String, subline: String, is_critical: bool) -> void:
	if _combat_hit_panel == null or _combat_hit_head_lbl == null or _combat_hit_sub_lbl == null:
		return
	_combat_hit_head_lbl.text = headline
	_combat_hit_head_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34, 1.0) if is_critical else RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	_combat_hit_sub_lbl.text = subline
	_combat_hit_panel.visible = not _ui_hidden
	_combat_hit_panel.modulate.a = 1.0
	_combat_hit_timer = 1.65


func set_armory_prompt(show_now: bool, prompt_text: String) -> void:
	if _armory_prompt_panel == null or _armory_prompt_lbl == null:
		return
	_armory_prompt_lbl.text = prompt_text
	_armory_prompt_panel.visible = show_now and not _ui_hidden and not is_any_cursor_overlay_open()


func update_sky_eyrie_compass(show_now: bool, dist_m: float, bearing_label: String) -> void:
	if _eyrie_compass_pill == null or _eyrie_compass_lbl == null:
		return
	_eyrie_compass_pill.visible = show_now and not _ui_hidden and not _settings_open
	if _eyrie_compass_pill.visible:
		_eyrie_compass_lbl.text = "✦ Sky-Wing Perch & High Eyrie (+22m)  •  %d m %s" % [int(roundf(dist_m)), bearing_label]


func set_warmup_curtain_alpha(alpha_val: float) -> void:
	if _warmup_curtain == null:
		return
	var a: float = clampf(alpha_val, 0.0, 1.0)
	_warmup_curtain.color.a = a
	_warmup_curtain.visible = (a > 0.004)


func set_combat_lock_visuals(hard_t: Node3D, soft_t: Node3D, lead_pt_ws: Vector3, has_lead: bool) -> void:
	_lock_hard_target = hard_t
	_lock_soft_target = soft_t
	_lock_lead_ws = lead_pt_ws
	_lock_has_lead = has_lead


func set_combat_charge_state(is_charging: bool, ratio: float, tier: int, is_secondary: bool, label_str: String) -> void:
	_charge_active = is_charging
	_charge_ratio = clampf(ratio, 0.0, 1.0)
	_charge_tier = clampi(tier, 0, 2)
	_charge_is_secondary = is_secondary
	_charge_label = label_str
	var show_pill: bool = is_charging and not label_str.is_empty() and not _ui_hidden and not is_any_cursor_overlay_open()
	if _charge_pill_panel != null:
		_charge_pill_panel.visible = show_pill
		if show_pill:
			var is_bow_now: bool = _bow_reticle_root != null and _bow_reticle_root.visible
			var anchor_y: float = 0.50 if is_bow_now else 0.72
			_charge_pill_panel.anchor_top = anchor_y
			_charge_pill_panel.anchor_bottom = anchor_y
			_charge_pill_panel.offset_top = 42.0
			_charge_pill_panel.offset_bottom = 72.0
			var border_c: Color = Color(1.0, 0.56, 0.72, 0.96) if tier >= 2 else RoyalAtelierThemeBuilder.GLASS_GOLD_LINE
			_charge_pill_panel.add_theme_stylebox_override(
				"panel",
				RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_DRAWER_BG, border_c, 1, 10, 14.0, 4.0, 8)
			)
	if _charge_lbl_node != null and show_pill:
		_charge_lbl_node.text = label_str
		var lc: Color = Color(1.0, 0.74, 0.84, 1.0) if tier >= 2 else RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD
		_charge_lbl_node.add_theme_color_override("font_color", lc)


func set_solo_race_mode(active: bool, race_label: String = "Solo Race") -> void:
	_solo_race_mode = active
	var mode_label: String = race_label if not race_label.is_empty() else "Solo Race"
	if _whistle_btn != null:
		_whistle_btn.visible = not active
	if _tp_btn != null:
		_tp_btn.visible = not active
	if _world_btn != null:
		_world_btn.visible = not active
	if _feel_btn != null:
		_feel_btn.visible = not active
	if _esc_feel_btn != null:
		_esc_feel_btn.visible = not active
	if _esc_reset_btn != null:
		_esc_reset_btn.text = ("Restart %s  [F5]" % mode_label) if active else "Reset to Royal Courtyard"
	if _esc_menu_resume_btn != null:
		_esc_menu_resume_btn.text = ("Resume %s" % mode_label) if active else "Resume Proving Grounds"
	if _toast_panel != null:
		_toast_panel.offset_top = 152.0 if active else 68.0
		_toast_panel.offset_bottom = 188.0 if active else 104.0
	if _settings_panel != null:
		_settings_panel.set_race_mode_restrictions(active)
	var esc_chain: Array[Control] = []
	for b: Button in [_esc_menu_resume_btn, _esc_mouse_steer_btn, _esc_race_guide_btn, _esc_rail_assist_btn, _esc_gfx_btn, _esc_feel_btn, _esc_reset_btn, _esc_quit_btn]:
		if b != null and b.visible:
			esc_chain.append(b)
	if not esc_chain.is_empty():
		_wire_vertical_focus_chain(esc_chain)
	if active:
		_close_popovers()
		if _feel_open:
			set_feel_drawer_open(false)
		update_sky_eyrie_compass(false, 0.0, "")
		if _lap_pill != null:
			_lap_pill.visible = false


func close_all_overlays_for_modal() -> void:
	_close_popovers()
	if _feel_open:
		set_feel_drawer_open(false)
	if _settings_open:
		set_settings_open(false)
	if _esc_menu_open:
		set_game_menu_open(false)
	if _ui_hidden:
		_set_ui_hidden(false)
	external_modal_open = true
	_release_all_ui_focus()


func _unhandled_input(event: InputEvent) -> void:
	if external_modal_open:
		return
	if event.is_action_pressed(&"ui_toggle_feel_lab"):
		if _solo_race_mode:
			return
		if _settings_open:
			set_settings_open(false)
		if _esc_menu_open:
			set_game_menu_open(false)
		set_feel_drawer_open(not _feel_open)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"action_whistle_mounts"):
		if _solo_race_mode:
			return
		if not is_game_menu_or_settings_open():
			_toggle_popover(_whistle_popover)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			if _ui_hidden:
				_set_ui_hidden(false)
				get_viewport().set_input_as_handled()
			elif _settings_open:
				if _settings_panel != null and _settings_panel.has_open_dropdown():
					_settings_panel.close_dropdown()
				else:
					set_settings_open(false)
					set_game_menu_open(true)
				get_viewport().set_input_as_handled()
			elif _esc_menu_open:
				# Option E2 (User-Approved): 2nd ESC press swiftly exits to Main Menu in < 60 ms!
				set_game_menu_open(false)
				return_to_menu_requested.emit()
				get_viewport().set_input_as_handled()
			elif _has_open_popover():
				_close_popovers()
				get_viewport().set_input_as_handled()
			elif _feel_open:
				set_feel_drawer_open(false)
				get_viewport().set_input_as_handled()
			else:
				set_game_menu_open(true)
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if delta > 0.0002:
		_smoothed_fps = lerpf(_smoothed_fps, clampf(1.0 / delta, 1.0, 500.0), 0.14)
		_smoothed_ms = lerpf(_smoothed_ms, clampf(delta * 1000.0, 0.5, 200.0), 0.14)
		if _fps_badge_lbl != null and _feel_open:
			_fps_badge_lbl.text = "%d FPS  •  %.1f ms" % [int(roundf(_smoothed_fps)), _smoothed_ms]
		if _ab_perf_lbl != null and _feel_open:
			var dc: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			var pr_m: float = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0
			_ab_perf_lbl.text = "Live GPU Load:  %d draws  •  %.2fM tris" % [dc, pr_m]

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_panel != null:
			_toast_panel.modulate.a = clampf(_toast_timer / 0.45, 0.0, 1.0)
			if _toast_timer <= 0.0:
				_toast_panel.visible = false

	if _combat_hit_timer > 0.0:
		_combat_hit_timer -= delta
		if _combat_hit_panel != null:
			_combat_hit_panel.modulate.a = clampf(_combat_hit_timer / 0.40, 0.0, 1.0)
			if _combat_hit_timer <= 0.0:
				_combat_hit_panel.visible = false

	_update_live_telemetry()
	_update_projected_mount_prompt()
	_lock_spin_rad = wrapf(_lock_spin_rad + delta * 1.85, 0.0, TAU)
	if _combat_overlay_draw != null:
		_combat_overlay_draw.visible = not _ui_hidden and not is_any_cursor_overlay_open()
		if _combat_overlay_draw.visible:
			_combat_overlay_draw.queue_redraw()


func _update_live_telemetry() -> void:
	if _speed_lbl == null:
		return
	if _bound_racer != null and is_instance_valid(_bound_racer) and _bound_racer.is_player_controlled:
		var tele: Dictionary = _bound_racer.get_telemetry()
		var kmh: float = float(tele.get("speed_kmh", 0.0))
		var mps: float = float(tele.get("speed_mps", 0.0))
		var gait_s: String = String(tele.get("gait_label", "IDLE"))
		var dtier: int = int(tele.get("drift_tier", 0))
		var dchg: float = float(tele.get("drift_charge", 0.0))
		var is_fly: bool = bool(tele.get("is_flying", false))

		_speed_lbl.text = "%02d km/h  (%.1f m/s)" % [int(roundf(kmh)), mps]
		_gait_lbl.text = gait_s

		var bar_col: Color = Color(0.26, 0.72, 1.0, 0.95)
		if dtier == 2:
			bar_col = Color(1.0, 0.36, 0.66, 0.98)
		elif dtier >= 3:
			bar_col = Color(1.0, 0.83, 0.28, 1.0)
		_drift_bar_fill.color = bar_col
		_drift_bar_fill.anchor_right = clampf(dchg, 0.0, 1.0)

		if is_fly:
			var sm_h: Node = get_node_or_null("/root/SaveManager")
			var fm_h: int = clampi(int(sm_h.get("flight_control_mode")), 0, 2) if sm_h != null else 0
			if fm_h == 1:
				_controls_hint_lbl.text = "Mouse X / A-D Turn • W/S Forward & Hover • Space Climb Up • Ctrl Descend/Land • Shift Surge • E Dismount"
			elif fm_h == 2:
				_controls_hint_lbl.text = "Hold W + Mouse Cruise • S/Idle 360° Hover & Bow Aim • Space Climb • Ctrl Land • Shift Surge • E Dismount"
			else:
				_controls_hint_lbl.text = "Mouse Aim Flight • W/S Surge & Hover • A/D Bank • Space Climb/Drift • Ctrl Land • Hold Alt Free-Look • E Dismount"
		else:
			if _solo_race_mode:
				_controls_hint_lbl.text = "Mouse Look • WASD Ride • Hold Shift: sprint • Space Jump/Drift • Tap/Hold LMB/RMB Attack"
			else:
				_controls_hint_lbl.text = "Mouse Look • WASD Ride • Space Jump/Drift • Tap/Hold LMB/RMB Attack & Charge • [Q] Lock • 1-3 Weapons • E Dismount"
	elif _bound_camera != null and _bound_camera.target_explorer != null:
		var ex: OnFootExplorerController = _bound_camera.target_explorer
		var spd: float = Vector2(ex.velocity.x, ex.velocity.z).length()
		_speed_lbl.text = "%02d km/h  (%.1f m/s)" % [int(roundf(spd * 3.6)), spd]
		_gait_lbl.text = "ON FOOT • SPRINT" if spd > 5.8 else ("ON FOOT • RUN" if spd > 2.6 else ("ON FOOT • WALK" if spd > 0.3 else "ON FOOT • IDLE"))
		_drift_bar_fill.anchor_right = 0.0
		_controls_hint_lbl.text = "WASD Run • Shift Sprint • Alt Roll • Tap/Hold LMB & RMB Attack/Charge • [Q] Target Lock • 1-3 Weapons • E Mount"


func _update_projected_mount_prompt() -> void:
	if not _prompt_visible or _prompt_panel == null or _prompt_target_3d == null or not is_instance_valid(_prompt_target_3d):
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return
	if _bound_camera == null or _bound_camera.camera == null or _ui_hidden:
		return
	var cam: Camera3D = _bound_camera.camera
	var world_pt: Vector3 = _prompt_target_3d.global_position + Vector3(0.0, 2.05, 0.0)
	if cam.is_position_behind(world_pt):
		_prompt_panel.visible = false
		return
	_prompt_panel.visible = true
	var scr: Vector2 = cam.unproject_position(world_pt)
	var vp_sz: Vector2 = get_viewport_rect().size
	var pw: float = maxf(240.0, _prompt_panel.size.x)
	var ph: float = maxf(54.0, _prompt_panel.size.y)
	_prompt_panel.position = Vector2(
		clampf(scr.x - pw * 0.5, 20.0, maxf(24.0, vp_sz.x - pw - 20.0)),
		clampf(scr.y - ph, 72.0, maxf(80.0, vp_sz.y - ph - 96.0))
	)


func _build_ui() -> void:
	# 1. Top-Left Header ([ <- Courtyard ] + [ ROYAL PROVING GROUNDS ] + Lap/Ring Pill)
	_top_left_bar = HBoxContainer.new()
	_top_left_bar.position = Vector2(22.0, 16.0)
	_top_left_bar.add_theme_constant_override("separation", 10)
	add_child(_top_left_bar)

	var back_btn: Button = Button.new()
	back_btn.text = "←  Courtyard"
	back_btn.custom_minimum_size = Vector2(124, 38)
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.tooltip_text = "Return to Main Menu (Esc)"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(back_btn, false, _font_sans, 13)
	back_btn.add_theme_stylebox_override(
		"normal",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 14.0, 6.0, 6)
	)
	back_btn.pressed.connect(func() -> void: return_to_menu_requested.emit())
	_back_btn = back_btn
	_top_left_bar.add_child(back_btn)

	var title_card: PanelContainer = PanelContainer.new()
	title_card.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 14.0, 5.0, 6)
	)
	_top_left_bar.add_child(title_card)
	var tvb: VBoxContainer = VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 0)
	title_card.add_child(tvb)
	_mode_title_lbl = Label.new()
	_mode_title_lbl.text = "ROYAL PROVING GROUNDS"
	_apply_serif(_mode_title_lbl, 14, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	tvb.add_child(_mode_title_lbl)
	_mode_sub_lbl = Label.new()
	_mode_sub_lbl.text = "On Foot  •  Royal Paddock Courtyard"
	_apply_sans(_mode_sub_lbl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	tvb.add_child(_mode_sub_lbl)

	_lap_pill = PanelContainer.new()
	_lap_pill.visible = false
	_lap_pill.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 12.0, 6.0, 6)
	)
	_top_left_bar.add_child(_lap_pill)
	_lap_lbl = Label.new()
	_apply_sans(_lap_lbl, 12, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_lap_pill.add_child(_lap_lbl)

	# 2. Top-Right Quiet Single-Row Stage Bar (1:1 parity with Configurators & Main Menu)
	_build_top_right_stage_bar()

	# 3. Diegetic Walk-Up Mount Proximity Card
	_prompt_panel = PanelContainer.new()
	_prompt_panel.visible = false
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 2, 11, 14.0, 8.0, 10)
	)
	add_child(_prompt_panel)
	var pvb: VBoxContainer = VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 2)
	_prompt_panel.add_child(pvb)
	_prompt_title_lbl = Label.new()
	_apply_serif(_prompt_title_lbl, 14, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	pvb.add_child(_prompt_title_lbl)
	_prompt_sub_lbl = Label.new()
	_apply_sans(_prompt_sub_lbl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	pvb.add_child(_prompt_sub_lbl)

	# 4. Bottom-Left Motion-Feel Telemetry & Controls Capsule
	_telemetry_panel = PanelContainer.new()
	_telemetry_panel.anchor_left = 0.0
	_telemetry_panel.anchor_top = 1.0
	_telemetry_panel.anchor_right = 0.0
	_telemetry_panel.anchor_bottom = 1.0
	_telemetry_panel.offset_left = 22.0
	_telemetry_panel.offset_top = -98.0
	_telemetry_panel.offset_right = 640.0
	_telemetry_panel.offset_bottom = -18.0
	_telemetry_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_telemetry_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 12, 14.0, 8.0, 8)
	)
	add_child(_telemetry_panel)

	var bvb: VBoxContainer = VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 5)
	_telemetry_panel.add_child(bvb)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	bvb.add_child(top_row)

	_speed_lbl = Label.new()
	_speed_lbl.text = "00 km/h  (0.0 m/s)"
	_apply_serif(_speed_lbl, 16, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	top_row.add_child(_speed_lbl)

	_gait_badge_panel = PanelContainer.new()
	_gait_badge_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 7, 10.0, 2.0)
	)
	top_row.add_child(_gait_badge_panel)
	_gait_lbl = Label.new()
	_gait_lbl.text = "ON FOOT • IDLE"
	_apply_sans(_gait_lbl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_gait_badge_panel.add_child(_gait_lbl)

	_drift_bar_bg = Panel.new()
	_drift_bar_bg.custom_minimum_size = Vector2(180, 10)
	_drift_bar_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drift_bar_bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_drift_bar_bg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_DRAWER_BG, RoyalAtelierThemeBuilder.GLASS_CARD_BORDER, 1, 5, 0.0, 0.0)
	)
	top_row.add_child(_drift_bar_bg)

	_drift_bar_fill = ColorRect.new()
	_drift_bar_fill.color = Color(0.26, 0.72, 1.0, 0.95)
	_drift_bar_fill.anchor_left = 0.0
	_drift_bar_fill.anchor_top = 0.0
	_drift_bar_fill.anchor_right = 0.0
	_drift_bar_fill.anchor_bottom = 1.0
	_drift_bar_bg.add_child(_drift_bar_fill)

	_controls_hint_lbl = Label.new()
	_controls_hint_lbl.text = "WASD Explore  •  Shift Run  •  Space Jump  •  E Mount  •  R Whistle  •  Tab Feel Lab  •  Esc Menu & Settings"
	_apply_sans(_controls_hint_lbl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	bvb.add_child(_controls_hint_lbl)

	# 5. Auto-Fading Floating Toast Banner
	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_top = 0.0
	_toast_panel.offset_left = -240.0
	_toast_panel.offset_right = 240.0
	_toast_panel.offset_top = 68.0
	_toast_panel.offset_bottom = 104.0
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_DRAWER_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 16.0, 6.0, 8)
	)
	add_child(_toast_panel)
	_toast_lbl = Label.new()
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_toast_lbl, 12, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_toast_panel.add_child(_toast_lbl)

	# 5b. Diegetic Estate Wind-Boundary / Auto-Flare Landing Status Banner
	_boundary_banner_panel = PanelContainer.new()
	_boundary_banner_panel.anchor_left = 0.5
	_boundary_banner_panel.anchor_right = 0.5
	_boundary_banner_panel.anchor_top = 0.0
	_boundary_banner_panel.offset_left = -280.0
	_boundary_banner_panel.offset_right = 280.0
	_boundary_banner_panel.offset_top = 110.0
	_boundary_banner_panel.offset_bottom = 144.0
	_boundary_banner_panel.visible = false
	_boundary_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boundary_banner_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 16.0, 5.0, 10)
	)
	add_child(_boundary_banner_panel)
	_boundary_banner_lbl = Label.new()
	_boundary_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_boundary_banner_lbl, 12, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_boundary_banner_panel.add_child(_boundary_banner_lbl)

	# 6. V10 Phase 3 — Combat Weapon Hotbar, Bow Reticle, Hit Callout, Sky-Eyrie Compass & GPU Warm-Up Curtain
	_build_combat_and_wayfinding_hud()

	# 7. Popovers, Right-Side Feel Lab Drawer, and In-Game ESC Royal Game Menu + Shared Settings Panel
	_build_popovers()
	_build_feel_lab_drawer()
	_build_esc_game_menu_and_settings()

	# 8. Sleek 0.25s Entry GPU Pipeline Warm-Up Curtain (highest z-index)
	_warmup_curtain = ColorRect.new()
	_warmup_curtain.name = "GpuWarmupEntryCurtain"
	_warmup_curtain.anchor_left = 0.0
	_warmup_curtain.anchor_top = 0.0
	_warmup_curtain.anchor_right = 1.0
	_warmup_curtain.anchor_bottom = 1.0
	_warmup_curtain.color = Color(0.06, 0.04, 0.09, 0.0)
	_warmup_curtain.visible = false
	_warmup_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warmup_curtain.z_index = 95
	add_child(_warmup_curtain)


func _build_combat_and_wayfinding_hud() -> void:
	# 1. Top-Center Diegetic Sky-Eyrie Compass Pill
	_eyrie_compass_pill = PanelContainer.new()
	_eyrie_compass_pill.anchor_left = 0.5
	_eyrie_compass_pill.anchor_right = 0.5
	_eyrie_compass_pill.anchor_top = 0.0
	_eyrie_compass_pill.offset_left = -195.0
	_eyrie_compass_pill.offset_right = 195.0
	_eyrie_compass_pill.offset_top = 16.0
	_eyrie_compass_pill.offset_bottom = 48.0
	_eyrie_compass_pill.visible = false
	_eyrie_compass_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eyrie_compass_pill.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 14.0, 5.0, 6)
	)
	add_child(_eyrie_compass_pill)
	_eyrie_compass_lbl = Label.new()
	_eyrie_compass_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_eyrie_compass_lbl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_eyrie_compass_pill.add_child(_eyrie_compass_lbl)

	# 2. Bottom-Right Refined Royal Glass 4-Slot Wooden Armory Hotbar ([1] Sword | [2] Lance | [3] Bow | [4] Unarmed)
	_weapon_hotbar_panel = PanelContainer.new()
	_weapon_hotbar_panel.anchor_left = 1.0
	_weapon_hotbar_panel.anchor_right = 1.0
	_weapon_hotbar_panel.anchor_top = 1.0
	_weapon_hotbar_panel.anchor_bottom = 1.0
	_weapon_hotbar_panel.offset_left = -430.0
	_weapon_hotbar_panel.offset_top = -62.0
	_weapon_hotbar_panel.offset_right = -22.0
	_weapon_hotbar_panel.offset_bottom = -18.0
	_weapon_hotbar_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 11, 8.0, 5.0, 8)
	)
	add_child(_weapon_hotbar_panel)

	var whb: HBoxContainer = HBoxContainer.new()
	whb.add_theme_constant_override("separation", 5)
	_weapon_hotbar_panel.add_child(whb)
	for wspec: Array in [
		[&"wooden_sword", "[1] Sword"],
		[&"wooden_lance", "[2] Lance"],
		[&"wooden_bow", "[3] Bow"],
		[&"unarmed", "[4] Poise"],
	]:
		var wid: StringName = wspec[0] as StringName
		var wb: Button = Button.new()
		wb.text = String(wspec[1])
		wb.custom_minimum_size = Vector2(92, 30)
		wb.focus_mode = Control.FOCUS_NONE
		RoyalAtelierThemeBuilder.apply_glass_pill_button(wb, wid == _active_weapon_id, _font_sans, 11)
		wb.pressed.connect(func() -> void: weapon_slot_requested.emit(wid))
		whb.add_child(wb)
		_weapon_slot_btns[String(wid)] = wb

	# 3. Armory Rack Interactive Prompt Pill (sits cleanly above bottom-right hotbar)
	_armory_prompt_panel = PanelContainer.new()
	_armory_prompt_panel.anchor_left = 0.5
	_armory_prompt_panel.anchor_right = 0.5
	_armory_prompt_panel.anchor_top = 1.0
	_armory_prompt_panel.anchor_bottom = 1.0
	_armory_prompt_panel.offset_left = -260.0
	_armory_prompt_panel.offset_right = 260.0
	_armory_prompt_panel.offset_top = -138.0
	_armory_prompt_panel.offset_bottom = -102.0
	_armory_prompt_panel.visible = false
	_armory_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_armory_prompt_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_DRAWER_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 14.0, 6.0, 8)
	)
	add_child(_armory_prompt_panel)
	_armory_prompt_lbl = Label.new()
	_armory_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_armory_prompt_lbl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_armory_prompt_panel.add_child(_armory_prompt_lbl)

	# 4. Centered Gold Bow Aim Reticle + Draw Meter (visible ONLY while aiming Recurve Bow)
	_bow_reticle_root = Control.new()
	_bow_reticle_root.anchor_left = 0.5
	_bow_reticle_root.anchor_top = 0.5
	_bow_reticle_root.anchor_right = 0.5
	_bow_reticle_root.anchor_bottom = 0.5
	_bow_reticle_root.visible = false
	_bow_reticle_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bow_reticle_root)

	var dot: ColorRect = ColorRect.new()
	dot.color = Color(1.0, 0.92, 0.52, 0.96)
	dot.size = Vector2(4.0, 4.0)
	dot.position = Vector2(-2.0, -2.0)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bow_reticle_root.add_child(dot)

	_bow_cross_bars.clear()
	for bar_sz: Vector2 in [Vector2(2.0, 9.0), Vector2(2.0, 9.0), Vector2(9.0, 2.0), Vector2(9.0, 2.0)]:
		var br: ColorRect = ColorRect.new()
		br.color = Color(0.98, 0.94, 0.84, 0.90)
		br.size = bar_sz
		br.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bow_reticle_root.add_child(br)
		_bow_cross_bars.append(br)

	var draw_bg: Panel = Panel.new()
	draw_bg.position = Vector2(-34.0, 28.0)
	draw_bg.size = Vector2(68.0, 5.0)
	draw_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw_bg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_DRAWER_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 3, 0.0, 0.0)
	)
	_bow_reticle_root.add_child(draw_bg)
	_bow_draw_fill = ColorRect.new()
	_bow_draw_fill.anchor_left = 0.0
	_bow_draw_fill.anchor_top = 0.0
	_bow_draw_fill.anchor_right = 0.0
	_bow_draw_fill.anchor_bottom = 1.0
	_bow_draw_fill.color = Color(1.0, 0.86, 0.34, 0.95)
	_bow_draw_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw_bg.add_child(_bow_draw_fill)

	# 5. Floating Combat Hit Score Callout (ROYAL BULLSEYE! +50 / COUCHED JOUST!)
	_combat_hit_panel = PanelContainer.new()
	_combat_hit_panel.anchor_left = 0.5
	_combat_hit_panel.anchor_right = 0.5
	_combat_hit_panel.anchor_top = 0.36
	_combat_hit_panel.offset_left = -140.0
	_combat_hit_panel.offset_right = 140.0
	_combat_hit_panel.offset_top = -36.0
	_combat_hit_panel.offset_bottom = 16.0
	_combat_hit_panel.visible = false
	_combat_hit_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_hit_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 14.0, 6.0, 8)
	)
	add_child(_combat_hit_panel)
	var ch_vb: VBoxContainer = VBoxContainer.new()
	ch_vb.add_theme_constant_override("separation", 1)
	_combat_hit_panel.add_child(ch_vb)
	_combat_hit_head_lbl = Label.new()
	_combat_hit_head_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(_combat_hit_head_lbl, 14, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	ch_vb.add_child(_combat_hit_head_lbl)
	_combat_hit_sub_lbl = Label.new()
	_combat_hit_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_combat_hit_sub_lbl, 10, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	ch_vb.add_child(_combat_hit_sub_lbl)

	# 6. V12 Full-Screen Vector Combat Overlay (Hard-Lock Crest, Soft-Lock Diamond, Velocity Lead-Pip & Radial Charge Ring!)
	_combat_overlay_draw = Control.new()
	_combat_overlay_draw.name = "CombatReticlesAndChargeOverlay"
	_combat_overlay_draw.anchor_left = 0.0
	_combat_overlay_draw.anchor_top = 0.0
	_combat_overlay_draw.anchor_right = 1.0
	_combat_overlay_draw.anchor_bottom = 1.0
	_combat_overlay_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_overlay_draw.draw.connect(_draw_combat_reticles_and_charge)
	add_child(_combat_overlay_draw)

	_charge_pill_panel = PanelContainer.new()
	_charge_pill_panel.name = "HoldToChargeGlassPill"
	_charge_pill_panel.anchor_left = 0.5
	_charge_pill_panel.anchor_right = 0.5
	_charge_pill_panel.anchor_top = 0.72
	_charge_pill_panel.anchor_bottom = 0.72
	_charge_pill_panel.offset_left = -148.0
	_charge_pill_panel.offset_right = 148.0
	_charge_pill_panel.offset_top = 42.0
	_charge_pill_panel.offset_bottom = 72.0
	_charge_pill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_charge_pill_panel.visible = false
	_charge_pill_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_DRAWER_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 14.0, 4.0, 8)
	)
	add_child(_charge_pill_panel)

	_charge_lbl_node = Label.new()
	_charge_lbl_node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_charge_lbl_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_serif(_charge_lbl_node, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_charge_pill_panel.add_child(_charge_lbl_node)


func _build_top_right_stage_bar() -> void:
	_stage_bar_panel = PanelContainer.new()
	_stage_bar_panel.anchor_left = 1.0
	_stage_bar_panel.anchor_right = 1.0
	_stage_bar_panel.offset_top = 16.0
	_stage_bar_panel.offset_right = -22.0
	_stage_bar_panel.offset_bottom = 54.0
	_stage_bar_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_stage_bar_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 8.0, 4.0, 6)
	)
	add_child(_stage_bar_panel)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	_stage_bar_panel.add_child(hb)

	var whistle_btn: Button = Button.new()
	_whistle_btn = whistle_btn
	whistle_btn.text = "Whistle [R] ▾"
	whistle_btn.custom_minimum_size = Vector2(110, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(whistle_btn, false, _font_sans, 12, true)
	whistle_btn.pressed.connect(func() -> void: _toggle_popover(_whistle_popover))
	hb.add_child(whistle_btn)

	hb.add_child(_make_v_div())

	var tp_btn: Button = Button.new()
	_tp_btn = tp_btn
	tp_btn.text = "Warp ▾"
	tp_btn.custom_minimum_size = Vector2(76, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(tp_btn, false, _font_sans, 12, true)
	tp_btn.pressed.connect(func() -> void: _toggle_popover(_teleport_popover))
	hb.add_child(tp_btn)

	hb.add_child(_make_v_div())

	_world_btn = Button.new()
	_world_btn.text = "World: Meadowbrook ▾"
	_world_btn.custom_minimum_size = Vector2(160, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_world_btn, false, _font_sans, 12, true)
	_world_btn.pressed.connect(func() -> void: _toggle_popover(_world_popover))
	hb.add_child(_world_btn)

	hb.add_child(_make_v_div())

	var feel_btn: Button = Button.new()
	_feel_btn = feel_btn
	feel_btn.text = "Feel Lab [Tab] ▾"
	feel_btn.custom_minimum_size = Vector2(124, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(feel_btn, false, _font_sans, 12, true)
	feel_btn.pressed.connect(func() -> void: set_feel_drawer_open(not _feel_open))
	hb.add_child(feel_btn)

	hb.add_child(_make_v_div())

	var settings_btn: Button = Button.new()
	settings_btn.text = "Settings [Esc]"
	settings_btn.custom_minimum_size = Vector2(110, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(settings_btn, false, _font_sans, 12, true)
	settings_btn.pressed.connect(func() -> void: set_settings_open(not _settings_open, 0))
	hb.add_child(settings_btn)

	hb.add_child(_make_v_div())

	var hide_btn: Button = Button.new()
	hide_btn.text = "Hide"
	hide_btn.custom_minimum_size = Vector2(52, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(hide_btn, false, _font_sans, 12, true)
	hide_btn.pressed.connect(func() -> void: _set_ui_hidden(true))
	hb.add_child(hide_btn)

	_stage_nav_btns = [_back_btn, whistle_btn, tp_btn, _world_btn, feel_btn, settings_btn, hide_btn]
	for nav_b: Button in _stage_nav_btns:
		if nav_b != null:
			nav_b.focus_mode = Control.FOCUS_NONE

	_unhide_btn = Button.new()
	_unhide_btn.focus_mode = Control.FOCUS_NONE
	_unhide_btn.text = "Show UI"
	_unhide_btn.anchor_left = 1.0
	_unhide_btn.anchor_right = 1.0
	_unhide_btn.offset_left = -122.0
	_unhide_btn.offset_top = 16.0
	_unhide_btn.offset_right = -22.0
	_unhide_btn.offset_bottom = 54.0
	_unhide_btn.visible = false
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_unhide_btn, false, _font_sans, 12)
	_unhide_btn.pressed.connect(func() -> void: _set_ui_hidden(false))
	add_child(_unhide_btn)


func _build_esc_game_menu_and_settings() -> void:
	# 1. Centered Refined Royal Glass ESC Pause / Game Menu Modal
	_esc_menu_backdrop = ColorRect.new()
	_esc_menu_backdrop.anchor_left = 0.0
	_esc_menu_backdrop.anchor_top = 0.0
	_esc_menu_backdrop.anchor_right = 1.0
	_esc_menu_backdrop.anchor_bottom = 1.0
	_esc_menu_backdrop.color = Color(0.03, 0.02, 0.06, 0.56)
	_esc_menu_backdrop.visible = false
	_esc_menu_backdrop.z_index = 45
	add_child(_esc_menu_backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.anchor_left = 0.0
	center.anchor_top = 0.0
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	_esc_menu_backdrop.add_child(center)

	var modal_card: PanelContainer = PanelContainer.new()
	modal_card.custom_minimum_size = Vector2(360, 0)
	modal_card.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 14, 24.0, 22.0, 18)
	)
	center.add_child(modal_card)

	var mvb: VBoxContainer = VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 10)
	modal_card.add_child(mvb)

	var ttl: Label = Label.new()
	ttl.text = "ROYAL GAME MENU"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(ttl, 18, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	mvb.add_child(ttl)

	var sub: Label = Label.new()
	sub.text = "Royal Proving Grounds  •  Press Esc again to Return to Main Menu"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(sub, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	mvb.add_child(sub)

	mvb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	_esc_menu_resume_btn = Button.new()
	_esc_menu_resume_btn.text = "Resume Proving Grounds"
	_esc_menu_resume_btn.custom_minimum_size = Vector2(0, 40)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_esc_menu_resume_btn, _font_sans, 13)
	_esc_menu_resume_btn.pressed.connect(func() -> void: set_game_menu_open(false))
	mvb.add_child(_esc_menu_resume_btn)

	_esc_mouse_steer_btn = Button.new()
	_esc_mouse_steer_btn.text = "Mouse Steers Mount: OFF"
	_esc_mouse_steer_btn.custom_minimum_size = Vector2(0, 36)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_esc_mouse_steer_btn, false, _font_sans, 12)
	_esc_mouse_steer_btn.pressed.connect(func() -> void: _on_toggle_assist("mouse_steers_mount"))
	mvb.add_child(_esc_mouse_steer_btn)

	_esc_race_guide_btn = Button.new()
	_esc_race_guide_btn.text = "Race Guide: OFF"
	_esc_race_guide_btn.custom_minimum_size = Vector2(0, 36)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_esc_race_guide_btn, false, _font_sans, 12)
	_esc_race_guide_btn.pressed.connect(func() -> void: _on_toggle_assist("race_guide_enabled"))
	mvb.add_child(_esc_race_guide_btn)

	_esc_rail_assist_btn = Button.new()
	_esc_rail_assist_btn.text = "Race Rail Assist: OFF"
	_esc_rail_assist_btn.custom_minimum_size = Vector2(0, 36)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_esc_rail_assist_btn, false, _font_sans, 12)
	_esc_rail_assist_btn.pressed.connect(func() -> void: _on_toggle_assist("race_rail_assist_enabled"))
	mvb.add_child(_esc_rail_assist_btn)

	var gfx_btn: Button = Button.new()
	_esc_gfx_btn = gfx_btn
	gfx_btn.text = "Graphics & Settings"
	gfx_btn.custom_minimum_size = Vector2(0, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(gfx_btn, false, _font_sans, 13)
	gfx_btn.pressed.connect(func() -> void: set_settings_open(true, 0))
	mvb.add_child(gfx_btn)

	var feel_m_btn: Button = Button.new()
	_esc_feel_btn = feel_m_btn
	feel_m_btn.text = "Feel & Wind Lab  [Tab]"
	feel_m_btn.custom_minimum_size = Vector2(0, 36)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(feel_m_btn, false, _font_sans, 12)
	feel_m_btn.pressed.connect(func() -> void:
		set_game_menu_open(false)
		set_feel_drawer_open(true)
	)
	mvb.add_child(feel_m_btn)

	var reset_court_btn: Button = Button.new()
	_esc_reset_btn = reset_court_btn
	reset_court_btn.text = "Reset to Royal Courtyard"
	reset_court_btn.custom_minimum_size = Vector2(0, 34)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(reset_court_btn, false, _font_sans, 12)
	reset_court_btn.pressed.connect(func() -> void:
		set_game_menu_open(false)
		if _solo_race_mode:
			solo_race_restart_requested.emit()
		else:
			teleport_requested.emit(&"paddock")
	)
	mvb.add_child(reset_court_btn)

	mvb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	var quit_menu_btn: Button = Button.new()
	_esc_quit_btn = quit_menu_btn
	quit_menu_btn.text = "←  Return to Main Menu  [Esc]"
	quit_menu_btn.custom_minimum_size = Vector2(0, 36)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(quit_menu_btn, false, _font_sans, 12)
	quit_menu_btn.pressed.connect(func() -> void:
		set_game_menu_open(false)
		return_to_menu_requested.emit()
	)
	mvb.add_child(quit_menu_btn)

	_wire_vertical_focus_chain([_esc_menu_resume_btn, _esc_mouse_steer_btn, _esc_race_guide_btn, _esc_rail_assist_btn, gfx_btn, feel_m_btn, reset_court_btn, quit_menu_btn])

	# 2. Full Shared Option-A RoyalSettingsPanel (Left 38.5% Glass Column / Right 61.5% Live 3D Proving Grounds!)
	_settings_panel = RoyalSettingsPanel.new()
	_settings_panel.name = "ProvingGroundsSettingsPanel"
	_settings_panel.visible = false
	_settings_panel.z_index = 50
	add_child(_settings_panel)
	_settings_panel.setup_full_option_a(_font_serif, _font_sans)
	_settings_panel.back_requested.connect(func() -> void:
		set_settings_open(false)
		set_game_menu_open(true)
	)
	_settings_panel.toast_requested.connect(show_toast)


func _build_popovers() -> void:
	_whistle_popover = _make_popover_card(-540.0, -196.0)
	_whistle_popover.add_child(VBoxContainer.new())

	_teleport_popover = _make_popover_card(-430.0, -220.0)
	var tvb: VBoxContainer = VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 4)
	_teleport_popover.add_child(tvb)
	tvb.add_child(RoyalAtelierThemeBuilder.make_section_header("Proving Ground Zones", _font_sans))
	var tp_btns: Array[Control] = []
	for z_pair: Array in [
		[&"paddock", "Central Royal Paddock (Ground Bays)"],
		[&"eyrie", "High Eyrie Launch Cliff (+24m Sky-Dock)"],
		[&"brook_ramp", "Meadowbrook Bridge & Splash Jump"],
		[&"dummy_lane", "Stuffed-Dummy Jousting Slalom"],
	]:
		var zb: Button = Button.new()
		zb.text = String(z_pair[1])
		zb.custom_minimum_size = Vector2(190, 28)
		zb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		zb.focus_mode = Control.FOCUS_NONE
		RoyalAtelierThemeBuilder.apply_glass_pill_button(zb, false, _font_sans, 11)
		var zid: StringName = z_pair[0] as StringName
		zb.pressed.connect(func() -> void:
			if _teleport_popover == null or not _teleport_popover.visible:
				return
			_close_popovers()
			teleport_requested.emit(zid)
		)
		tvb.add_child(zb)
		tp_btns.append(zb)
	_wire_vertical_focus_chain(tp_btns)
	if not tp_btns.is_empty():
		_teleport_popover.set_meta("initial_focus", tp_btns[0])

	_world_popover = _make_popover_card(-335.0, -125.0)
	var wvb: VBoxContainer = VBoxContainer.new()
	wvb.add_theme_constant_override("separation", 4)
	_world_popover.add_child(wvb)
	wvb.add_child(RoyalAtelierThemeBuilder.make_section_header("Lighting & Time of Day", _font_sans))
	var world_btns: Array[Control] = []
	for w_pair: Array in [
		["meadowbrook_pavilion", "Meadowbrook Daylight"],
		["royal_rose_garden", "Royal Rose Morning"],
		["golden_forest", "Golden Komorebi"],
		["sunset_terrace", "Amber Sunset"],
		["celestial_eyrie", "Celestial High-Sky"],
		["twilight_cinema", "Twilight Cinema"],
	]:
		var wb: Button = Button.new()
		wb.text = String(w_pair[1])
		wb.custom_minimum_size = Vector2(188, 27)
		wb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		wb.focus_mode = Control.FOCUS_NONE
		RoyalAtelierThemeBuilder.apply_glass_pill_button(wb, false, _font_sans, 11)
		var wid: String = String(w_pair[0])
		wb.pressed.connect(func() -> void:
			if _world_popover == null or not _world_popover.visible:
				return
			_close_popovers()
			lighting_preset_selected.emit(wid)
		)
		wvb.add_child(wb)
		world_btns.append(wb)
	_wire_vertical_focus_chain(world_btns)
	if not world_btns.is_empty():
		_world_popover.set_meta("initial_focus", world_btns[0])


func _build_feel_lab_drawer() -> void:
	_feel_drawer = PanelContainer.new()
	_feel_drawer.anchor_left = 1.0
	_feel_drawer.anchor_right = 1.0
	_feel_drawer.anchor_top = 0.0
	_feel_drawer.anchor_bottom = 1.0
	_feel_drawer.offset_left = -386.0
	_feel_drawer.offset_top = 62.0
	_feel_drawer.offset_right = -22.0
	_feel_drawer.offset_bottom = -18.0
	_feel_drawer.visible = false
	_feel_drawer.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(14.0, 12.0, true))
	add_child(_feel_drawer)

	var sc: ScrollContainer = ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_feel_drawer.add_child(sc)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 7)
	sc.add_child(vb)

	var hdr_hb: HBoxContainer = HBoxContainer.new()
	vb.add_child(hdr_hb)
	var h_lbl: Label = Label.new()
	h_lbl.text = "Feel & Stage Lab"
	h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_serif(h_lbl, 15, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	hdr_hb.add_child(h_lbl)
	_fps_badge_lbl = Label.new()
	_fps_badge_lbl.text = "60 FPS  •  8.2 ms"
	_apply_sans(_fps_badge_lbl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	hdr_hb.add_child(_fps_badge_lbl)

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Visual Upgrades A/B Lab", _font_sans, "Instant Compare"))

	_ab_perf_lbl = Label.new()
	_ab_perf_lbl.text = "Live GPU Load:  -- draws  •  --M tris"
	_apply_sans(_ab_perf_lbl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	vb.add_child(_ab_perf_lbl)

	_ab_clouds_btn = Button.new()
	_ab_clouds_btn.text = "Gaussian Clouds [F6]: ON (After)"
	_ab_clouds_btn.custom_minimum_size = Vector2(0, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_ab_clouds_btn, true, _font_sans, 11)
	_ab_clouds_btn.pressed.connect(func() -> void:
		gaussian_clouds_toggled.emit(not _ab_clouds_on)
	)
	vb.add_child(_ab_clouds_btn)

	_ab_forest_btn = Button.new()
	_ab_forest_btn.text = "Distant Forest [F7]: Valley and Hills"
	_ab_forest_btn.custom_minimum_size = Vector2(0, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_ab_forest_btn, true, _font_sans, 11)
	_ab_forest_btn.pressed.connect(func() -> void:
		distant_forest_mode_cycled.emit((_ab_forest_mode + 1) % 3)
	)
	vb.add_child(_ab_forest_btn)

	var wind_row: HBoxContainer = HBoxContainer.new()
	wind_row.add_theme_constant_override("separation", 6)
	vb.add_child(wind_row)

	_ab_wind_btn = Button.new()
	_ab_wind_btn.text = "Wind [F9]: Spring Breeze (6 m/s)"
	_ab_wind_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ab_wind_btn.custom_minimum_size = Vector2(0, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_ab_wind_btn, true, _font_sans, 11)
	_ab_wind_btn.pressed.connect(func() -> void:
		world_wind_preset_cycled.emit((_ab_wind_preset + 1) % 4)
	)
	wind_row.add_child(_ab_wind_btn)

	var gust_btn: Button = Button.new()
	gust_btn.text = "Gust [G]"
	gust_btn.custom_minimum_size = Vector2(78, 28)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(gust_btn, _font_sans, 11)
	gust_btn.pressed.connect(func() -> void:
		world_wind_gust_requested.emit()
	)
	wind_row.add_child(gust_btn)

	var wd_row: HBoxContainer = HBoxContainer.new()
	wd_row.add_theme_constant_override("separation", 8)
	vb.add_child(wd_row)
	var wd_lbl: Label = Label.new()
	wd_lbl.text = "Wind Direction"
	_apply_sans(wd_lbl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	wd_row.add_child(wd_lbl)
	_sl_wind_dir = HSlider.new()
	_sl_wind_dir.min_value = 0.0
	_sl_wind_dir.max_value = 360.0
	_sl_wind_dir.step = 5.0
	_sl_wind_dir.value = 108.0
	_sl_wind_dir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sl_wind_dir.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	RoyalAtelierThemeBuilder.style_glass_slider(_sl_wind_dir)
	_sl_wind_dir.value_changed.connect(func(v: float) -> void:
		if _wind_dir_val_lbl != null:
			_wind_dir_val_lbl.text = "%d°" % int(roundf(v))
		if not _suppress_slider_cb:
			world_wind_dir_changed.emit(v)
	)
	wd_row.add_child(_sl_wind_dir)
	_wind_dir_val_lbl = Label.new()
	_wind_dir_val_lbl.text = "108°"
	_wind_dir_val_lbl.custom_minimum_size = Vector2(36, 0)
	_wind_dir_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_apply_sans(_wind_dir_val_lbl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	wd_row.add_child(_wind_dir_val_lbl)

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Live Mount & Camera Feel", _font_sans))

	_sl_turn = _add_tuning_slider(vb, "turn", "Turn & Bank Authority", 0.50, 1.80, 1.00)
	_sl_grip = _add_tuning_slider(vb, "grip", "Drift / Sky-Drift Grip", 0.50, 1.60, 1.00)
	_sl_accel = _add_tuning_slider(vb, "accel", "Accel & Boost Surge", 0.50, 1.80, 1.00)
	_sl_pitch = _add_tuning_slider(vb, "pitch", "Flight Pitch Authority", 0.50, 1.80, 1.00)
	_sl_fov = _add_tuning_slider(vb, "fov", "Speed FOV Breathing", 0.40, 1.80, 1.00)
	_sl_cam_stiff = _add_tuning_slider(vb, "stiff", "Camera Follow Stiffness", 0.50, 1.80, 1.00)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	vb.add_child(btn_row)

	var rst_btn: Button = Button.new()
	rst_btn.text = "Reset 1.0×"
	rst_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.apply_glass_pill_button(rst_btn, false, _font_sans, 11)
	rst_btn.pressed.connect(_on_reset_feel_pressed)
	btn_row.add_child(rst_btn)

	var save_btn: Button = Button.new()
	save_btn.text = "Save Steed Feel"
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(save_btn, _font_sans, 11)
	save_btn.pressed.connect(_on_save_feel_pressed)
	btn_row.add_child(save_btn)

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Sky-Wing Flight Style", _font_sans, "Option F1 Default"))

	var fm_hb: HBoxContainer = HBoxContainer.new()
	fm_hb.add_theme_constant_override("separation", 5)
	vb.add_child(fm_hb)
	_flight_mode_btns.clear()
	var fm_names: PackedStringArray = PackedStringArray(["Skyriding", "Arcade", "Hybrid"])
	for fmi: int in range(fm_names.size()):
		var fmb: Button = Button.new()
		fmb.text = fm_names[fmi]
		fmb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fmb.custom_minimum_size = Vector2(0, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(fmb, fmi == 0, _font_sans, 11)
		var fm_cap: int = fmi
		fmb.pressed.connect(func() -> void:
			var sm_f: Node = get_node_or_null("/root/SaveManager")
			if sm_f != null:
				sm_f.set("flight_control_mode", fm_cap)
				if sm_f.has_method("save_gameplay_settings"):
					sm_f.call("save_gameplay_settings")
			_sync_assists_and_graphics_buttons()
			show_toast("Sky-Wing Flight Style: %s" % fm_names[fm_cap], 2.0)
		)
		fm_hb.add_child(fmb)
		_flight_mode_btns.append(fmb)

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Bow Aiming Style", _font_sans, "Option A1 Default"))

	var bm_hb: HBoxContainer = HBoxContainer.new()
	bm_hb.add_theme_constant_override("separation", 5)
	vb.add_child(bm_hb)
	_bow_mode_btns.clear()
	var bm_names: PackedStringArray = PackedStringArray(["Over-Shoulder", "1st-Person", "3D Arc"])
	for bmi: int in range(bm_names.size()):
		var bmb: Button = Button.new()
		bmb.text = bm_names[bmi]
		bmb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bmb.custom_minimum_size = Vector2(0, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(bmb, bmi == 0, _font_sans, 11)
		var bm_cap: int = bmi
		bmb.pressed.connect(func() -> void:
			var sm_b: Node = get_node_or_null("/root/SaveManager")
			if sm_b != null:
				sm_b.set("bow_aim_mode", bm_cap)
				if sm_b.has_method("save_gameplay_settings"):
					sm_b.call("save_gameplay_settings")
			_sync_assists_and_graphics_buttons()
			show_toast("Bow Aiming Style: %s" % bm_names[bm_cap], 2.0)
		)
		bm_hb.add_child(bmb)
		_bow_mode_btns.append(bmb)

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Melee Target Lock", _font_sans, "Option L1 Default"))

	var lm_hb: HBoxContainer = HBoxContainer.new()
	lm_hb.add_theme_constant_override("separation", 5)
	vb.add_child(lm_hb)
	_lock_mode_btns.clear()
	var lm_names: PackedStringArray = PackedStringArray(["Hard + Soft", "Smart Soft", "Focus Cam"])
	for lmi: int in range(lm_names.size()):
		var lmb: Button = Button.new()
		lmb.text = lm_names[lmi]
		lmb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lmb.custom_minimum_size = Vector2(0, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(lmb, lmi == 0, _font_sans, 11)
		var lm_cap: int = lmi
		lmb.pressed.connect(func() -> void:
			var sm_l: Node = get_node_or_null("/root/SaveManager")
			if sm_l != null:
				sm_l.set("melee_lock_mode", lm_cap)
				if sm_l.has_method("save_gameplay_settings"):
					sm_l.call("save_gameplay_settings")
			_sync_assists_and_graphics_buttons()
			show_toast("Melee Target Lock: %s" % lm_names[lm_cap], 2.0)
		)
		lm_hb.add_child(lmb)
		_lock_mode_btns.append(lmb)

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Accessibility & Flight Assists", _font_sans))

	var ag_grid: GridContainer = GridContainer.new()
	ag_grid.columns = 2
	ag_grid.add_theme_constant_override("h_separation", 6)
	ag_grid.add_theme_constant_override("v_separation", 5)
	vb.add_child(ag_grid)

	for a_pair: Array in [
		["auto_gallop_assist", "Auto-Gallop"],
		["flight_wind_assist", "Wind-Road Assist"],
		["flight_steady_camera", "Steady Flight Cam"],
		["flight_invert_pitch", "Invert Flight Pitch"],
		["mouse_steers_mount", "Mouse Steers Mount"],
	]:
		var ab: Button = Button.new()
		ab.text = String(a_pair[1])
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ab.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(ab, false, _font_sans, 11)
		var prop_k: String = String(a_pair[0])
		ab.pressed.connect(func() -> void: _on_toggle_assist(prop_k))
		ag_grid.add_child(ab)
		_assist_btns[prop_k] = ab

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Composable Anime Shader Style", _font_sans))

	var st_grid: GridContainer = GridContainer.new()
	st_grid.columns = 3
	st_grid.add_theme_constant_override("h_separation", 5)
	st_grid.add_theme_constant_override("v_separation", 5)
	vb.add_child(st_grid)

	var st_names: PackedStringArray = PackedStringArray(["Atelier", "90s Sakuga", "Modern", "Watercolor", "Dramatic"])
	for si: int in range(st_names.size()):
		var sb: Button = Button.new()
		sb.text = st_names[si]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(sb, si == 0, _font_sans, 11)
		var s_cap: int = si
		sb.pressed.connect(func() -> void:
			var gm: Node = get_node_or_null("/root/GraphicsManager")
			if gm != null and gm.has_method("set_anime_shader_style"):
				gm.call("set_anime_shader_style", s_cap)
			_sync_assists_and_graphics_buttons()
		)
		st_grid.add_child(sb)
		_style_btns.append(sb)

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Render Quality Preset", _font_sans))

	var gx_hb: HBoxContainer = HBoxContainer.new()
	gx_hb.add_theme_constant_override("separation", 5)
	vb.add_child(gx_hb)
	var gx_names: PackedStringArray = PackedStringArray(["Low", "Med", "High", "Ultra"])
	for gi: int in range(gx_names.size()):
		var gb: Button = Button.new()
		gb.text = gx_names[gi]
		gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gb.custom_minimum_size = Vector2(0, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(gb, gi == 2, _font_sans, 11)
		var g_cap: int = gi
		gb.pressed.connect(func() -> void:
			var gm: Node = get_node_or_null("/root/GraphicsManager")
			if gm != null and gm.has_method("apply_preset"):
				gm.call("apply_preset", g_cap)
			_sync_assists_and_graphics_buttons()
		)
		gx_hb.add_child(gb)
		_gfx_btns.append(gb)

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Optical Lens & Atmosphere", _font_sans))

	var op_hb: HBoxContainer = HBoxContainer.new()
	op_hb.add_theme_constant_override("separation", 5)
	vb.add_child(op_hb)
	var op_names: PackedStringArray = PackedStringArray(["Crisp", "Nikki Dream", "Shinkai"])
	for opi: int in range(op_names.size()):
		var opb: Button = Button.new()
		opb.text = op_names[opi]
		opb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opb.custom_minimum_size = Vector2(0, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(opb, opi == 1, _font_sans, 11)
		var op_cap: int = opi
		opb.pressed.connect(func() -> void:
			var gm: Node = get_node_or_null("/root/GraphicsManager")
			if gm != null and gm.has_method("set_optical_profile"):
				gm.call("set_optical_profile", op_cap)
			_sync_assists_and_graphics_buttons()
		)
		op_hb.add_child(opb)
		_opt_profile_btns.append(opb)

	_sl_opt_glow = _add_optical_slider(vb, "opt_glow", "Soft Glow & Halation", 0.0, 200.0, 2.0, 100.0, "%")
	_sl_opt_haze = _add_optical_slider(vb, "opt_haze", "Atmospheric Haze", 0.0, 200.0, 2.0, 100.0, "%")
	_sl_opt_dof = _add_optical_slider(vb, "opt_dof", "Distant Lens Blur", 0.0, 200.0, 2.0, 100.0, "%")
	_sl_opt_focus = _add_optical_slider(vb, "opt_focus", "Lens Focus Distance", 12.0, 160.0, 1.0, 24.0, "m")
	_sl_opt_trans = _add_optical_slider(vb, "opt_trans", "Blur Transition Span", 80.0, 320.0, 5.0, 165.0, "m")
	var ss_lbl: Label = Label.new()
	ss_lbl.text = "Paint Strokes Style"
	_apply_sans(ss_lbl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	vb.add_child(ss_lbl)
	var ss_hb: HBoxContainer = HBoxContainer.new()
	ss_hb.add_theme_constant_override("separation", 5)
	vb.add_child(ss_hb)
	var ss_names: PackedStringArray = PackedStringArray(["Soft Dabs", "Brush Strokes", "Crisp Patches"])
	for ssi: int in range(ss_names.size()):
		var ssb: Button = Button.new()
		ssb.text = ss_names[ssi]
		ssb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ssb.custom_minimum_size = Vector2(0, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(ssb, ssi == 0, _font_sans, 11)
		var ss_cap: int = ssi
		ssb.pressed.connect(func() -> void:
			var gm: Node = get_node_or_null("/root/GraphicsManager")
			if gm != null:
				gm.call("set_paint_strokes_style", ss_cap)
		)
		ss_hb.add_child(ssb)
		_strokes_style_btns.append(ssb)
	_sl_opt_strokes = _add_optical_slider(vb, "opt_strokes", "Distant Paint Strokes", 0.0, 200.0, 2.0, 100.0, "%")
	_sl_opt_strokes_from = _add_optical_slider(vb, "opt_strokes_from", "Paint Strokes Distance", 12.0, 160.0, 1.0, 24.0, "m")
	_sl_opt_strokes_span = _add_optical_slider(vb, "opt_strokes_span", "Paint Strokes Span", 40.0, 320.0, 5.0, 165.0, "m")

	# Wire complete vertical & horizontal focus_neighbor_* chain across the entire Feel & Stage Lab drawer
	var assist_order: Array[Button] = [
		_assist_btns["auto_gallop_assist"] as Button,
		_assist_btns["flight_wind_assist"] as Button,
		_assist_btns["flight_steady_camera"] as Button,
		_assist_btns["flight_invert_pitch"] as Button,
		_assist_btns["mouse_steers_mount"] as Button,
	]
	var drawer_rows: Array[Array] = [
		[_ab_clouds_btn],
		[_ab_forest_btn],
		[_ab_wind_btn, gust_btn],
		[_sl_wind_dir],
		[_sl_turn],
		[_sl_grip],
		[_sl_accel],
		[_sl_pitch],
		[_sl_fov],
		[_sl_cam_stiff],
		[rst_btn, save_btn],
		[_flight_mode_btns[0], _flight_mode_btns[1], _flight_mode_btns[2]],
		[_bow_mode_btns[0], _bow_mode_btns[1], _bow_mode_btns[2]],
		[_lock_mode_btns[0], _lock_mode_btns[1], _lock_mode_btns[2]],
		[assist_order[0], assist_order[1]],
		[assist_order[2], assist_order[3]],
		[assist_order[4]],
		[_style_btns[0], _style_btns[1], _style_btns[2]],
		[_style_btns[3], _style_btns[4]],
		[_gfx_btns[0], _gfx_btns[1], _gfx_btns[2], _gfx_btns[3]],
		[_opt_profile_btns[0], _opt_profile_btns[1], _opt_profile_btns[2]],
		[_sl_opt_glow],
		[_sl_opt_haze],
		[_sl_opt_dof],
		[_sl_opt_focus],
		[_sl_opt_trans],
		[_strokes_style_btns[0], _strokes_style_btns[1], _strokes_style_btns[2]],
		[_sl_opt_strokes],
		[_sl_opt_strokes_from],
		[_sl_opt_strokes_span],
	]
	_wire_2d_focus_rows(drawer_rows)


func _add_tuning_slider(parent: VBoxContainer, key: String, title: String, min_v: float, max_v: float, def_v: float) -> HSlider:
	var row: HBoxContainer = HBoxContainer.new()
	parent.add_child(row)
	var tl: Label = Label.new()
	tl.text = title
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(tl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	row.add_child(tl)
	var vl: Label = Label.new()
	vl.text = "%.2f×" % def_v
	_apply_sans(vl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	row.add_child(vl)
	_val_labels[key] = vl

	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = 0.02
	sl.value = def_v
	sl.focus_mode = Control.FOCUS_ALL
	RoyalAtelierThemeBuilder.style_glass_slider(sl)
	sl.value_changed.connect(func(v: float) -> void: _on_feel_slider_changed(key, v))
	parent.add_child(sl)
	return sl


func _add_optical_slider(parent: VBoxContainer, key: String, title: String, min_v: float, max_v: float, step_v: float, def_v: float, unit_s: String) -> HSlider:
	var row: HBoxContainer = HBoxContainer.new()
	parent.add_child(row)
	var tl: Label = Label.new()
	tl.text = title
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(tl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	row.add_child(tl)
	var vl: Label = Label.new()
	vl.text = ("%d %s" % [int(roundf(def_v)), unit_s]) if unit_s == "m" else ("%d%%" % int(roundf(def_v)))
	_apply_sans(vl, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	row.add_child(vl)
	_val_labels[key] = vl

	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = def_v
	sl.focus_mode = Control.FOCUS_ALL
	RoyalAtelierThemeBuilder.style_glass_slider(sl)
	sl.value_changed.connect(func(v: float) -> void: _on_optical_slider_changed(key, v, unit_s))
	parent.add_child(sl)
	return sl


func _on_optical_slider_changed(key: String, val: float, unit_s: String) -> void:
	if _val_labels.has(key):
		var lbl: Label = _val_labels[key] as Label
		if unit_s == "m":
			lbl.text = "%d m" % int(roundf(val))
		else:
			lbl.text = "Off" if val <= 0.5 else "%d%%" % int(roundf(val))
	if _suppress_slider_cb:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm == null:
		return
	match key:
		"opt_glow": gm.call("set_soft_glow_strength", clampf(val / 100.0, 0.0, 2.0))
		"opt_haze": gm.call("set_atmospheric_haze_strength", clampf(val / 100.0, 0.0, 2.0))
		"opt_dof": gm.call("set_dof_blur_strength", clampf(val / 100.0, 0.0, 2.0))
		"opt_strokes": gm.call("set_paint_strokes_strength", clampf(val / 100.0, 0.0, 2.0))
		"opt_strokes_from": gm.call("set_paint_strokes_from_m", val)
		"opt_strokes_span": gm.call("set_paint_strokes_span_m", val)
		"opt_focus": gm.call("set_dof_focus_distance_m", clampf(val, 12.0, 160.0))
		"opt_trans": gm.call("set_dof_transition_span_m", clampf(val, 80.0, 320.0))


func _on_feel_slider_changed(key: String, val: float) -> void:
	if _val_labels.has(key):
		(_val_labels[key] as Label).text = "%.2f×" % val
	if _suppress_slider_cb:
		return
	if _bound_camera != null:
		if key == "fov":
			_bound_camera.fov_surge_mult = val
		elif key == "stiff":
			_bound_camera.cam_stiffness_mult = val
	if _bound_racer != null and _bound_racer.handling_profile != null:
		var hp: MountHandlingProfile = _bound_racer.handling_profile
		match key:
			"turn": hp.tune_turn_authority = val
			"grip": hp.tune_drift_grip = val
			"accel": hp.tune_accel_surge = val
			"pitch": hp.tune_flight_pitch_authority = val
			"fov": hp.tune_camera_fov_surge = val


func _sync_feel_sliders_from_active() -> void:
	_suppress_slider_cb = true
	if _bound_racer != null and _bound_racer.handling_profile != null:
		var hp: MountHandlingProfile = _bound_racer.handling_profile
		if _sl_turn != null: _sl_turn.value = hp.tune_turn_authority
		if _sl_grip != null: _sl_grip.value = hp.tune_drift_grip
		if _sl_accel != null: _sl_accel.value = hp.tune_accel_surge
		if _sl_pitch != null: _sl_pitch.value = hp.tune_flight_pitch_authority
		if _sl_fov != null: _sl_fov.value = hp.tune_camera_fov_surge
	if _bound_camera != null and _sl_cam_stiff != null:
		_sl_cam_stiff.value = _bound_camera.cam_stiffness_mult
	_suppress_slider_cb = false


func _on_reset_feel_pressed() -> void:
	if _bound_racer != null and _bound_racer.handling_profile != null:
		_bound_racer.handling_profile.reset_tuning_multipliers()
	if _bound_camera != null:
		_bound_camera.cam_stiffness_mult = 1.0
		_bound_camera.fov_surge_mult = 1.0
	_sync_feel_sliders_from_active()
	show_toast("Reset active handling & camera multipliers to 1.00×")


func _on_save_feel_pressed() -> void:
	if _bound_racer != null and _bound_racer.handling_profile != null:
		var err: Error = _bound_racer.handling_profile.save_user_override()
		if err == OK:
			show_toast("Saved %s handling preset to user profile!" % _bound_racer.get_mount_display_name())
		else:
			show_toast("Could not save handling preset (error %d)" % err)
	else:
		show_toast("Mount a steed first to save its species handling profile")


func _on_toggle_assist(prop_key: String) -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null:
		return
	var cur: bool = bool(sm.get(prop_key))
	sm.set(prop_key, not cur)
	if sm.has_method("save_gameplay_settings"):
		sm.call("save_gameplay_settings")
	_sync_assists_and_graphics_buttons()


func _sync_assists_and_graphics_buttons() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null:
		var fm_cur: int = clampi(int(sm.get("flight_control_mode")), 0, 2)
		for fi_m: int in range(_flight_mode_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_flight_mode_btns[fi_m], fi_m == fm_cur, _font_sans, 11)
		var bm_cur: int = clampi(int(sm.get("bow_aim_mode")), 0, 2)
		for bi_m: int in range(_bow_mode_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_bow_mode_btns[bi_m], bi_m == bm_cur, _font_sans, 11)
		var lm_cur: int = clampi(int(sm.get("melee_lock_mode")), 0, 2)
		for li_m: int in range(_lock_mode_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_lock_mode_btns[li_m], li_m == lm_cur, _font_sans, 11)
		for k: Variant in _assist_btns.keys():
			var ks: String = String(k)
			var btn: Button = _assist_btns[ks] as Button
			var on: bool = bool(sm.get(ks))
			RoyalAtelierThemeBuilder.apply_glass_pill_button(btn, on, _font_sans, 11)
		if _esc_mouse_steer_btn != null:
			var m_on: bool = bool(sm.get("mouse_steers_mount"))
			_esc_mouse_steer_btn.text = "Mouse Steers Mount: ON" if m_on else "Mouse Steers Mount: OFF"
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_esc_mouse_steer_btn, m_on, _font_sans, 12)
		if _esc_race_guide_btn != null:
			var rg_on: bool = bool(sm.get("race_guide_enabled"))
			_esc_race_guide_btn.text = "Race Guide: ON" if rg_on else "Race Guide: OFF"
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_esc_race_guide_btn, rg_on, _font_sans, 12)
		if _esc_rail_assist_btn != null:
			var ra_on: bool = bool(sm.get("race_rail_assist_enabled"))
			_esc_rail_assist_btn.text = "Race Rail Assist: ON" if ra_on else "Race Rail Assist: OFF"
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_esc_rail_assist_btn, ra_on, _font_sans, 12)

	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null:
		var st_i: int = int(gm.get("anime_shader_style"))
		var pr_i: int = int(gm.get("current_preset"))
		for i: int in range(_style_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_style_btns[i], i == st_i, _font_sans, 11)
		for j: int in range(_gfx_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_gfx_btns[j], j == pr_i, _font_sans, 11)
		var op_i: int = int(gm.get("optical_profile"))
		for k_op: int in range(_opt_profile_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_opt_profile_btns[k_op], k_op == op_i, _font_sans, 11)
		var ss_i: int = int(gm.get("paint_strokes_style"))
		for k_ss: int in range(_strokes_style_btns.size()):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_strokes_style_btns[k_ss], k_ss == ss_i, _font_sans, 11)
		_suppress_slider_cb = true
		var sg_p: float = roundf(float(gm.get("soft_glow_strength")) * 100.0)
		var hz_p: float = roundf(float(gm.get("atmospheric_haze_strength")) * 100.0)
		var db_p: float = roundf(float(gm.get("dof_blur_strength")) * 100.0)
		var ps_p: float = roundf(float(gm.get("paint_strokes_strength")) * 100.0)
		var pf_v: float = roundf(float(gm.get("paint_strokes_from_m")))
		var pt_v: float = roundf(float(gm.get("paint_strokes_span_m")))
		var df_v: float = roundf(float(gm.get("dof_focus_distance_m")))
		var dt_v: float = roundf(float(gm.get("dof_transition_span_m")))
		if _sl_opt_glow != null: _sl_opt_glow.set_value_no_signal(sg_p)
		if _sl_opt_haze != null: _sl_opt_haze.set_value_no_signal(hz_p)
		if _sl_opt_dof != null: _sl_opt_dof.set_value_no_signal(db_p)
		if _sl_opt_strokes != null: _sl_opt_strokes.set_value_no_signal(ps_p)
		if _sl_opt_strokes_from != null: _sl_opt_strokes_from.set_value_no_signal(pf_v)
		if _sl_opt_strokes_span != null: _sl_opt_strokes_span.set_value_no_signal(pt_v)
		if _sl_opt_focus != null: _sl_opt_focus.set_value_no_signal(df_v)
		if _sl_opt_trans != null: _sl_opt_trans.set_value_no_signal(dt_v)
		if _val_labels.has("opt_glow"): (_val_labels["opt_glow"] as Label).text = ("Off" if sg_p <= 0.5 else "%d%%" % int(sg_p))
		if _val_labels.has("opt_haze"): (_val_labels["opt_haze"] as Label).text = ("Off" if hz_p <= 0.5 else "%d%%" % int(hz_p))
		if _val_labels.has("opt_dof"): (_val_labels["opt_dof"] as Label).text = ("Off" if db_p <= 0.5 else "%d%%" % int(db_p))
		if _val_labels.has("opt_strokes"): (_val_labels["opt_strokes"] as Label).text = ("Off" if ps_p <= 0.5 else "%d%%" % int(ps_p))
		if _val_labels.has("opt_strokes_from"): (_val_labels["opt_strokes_from"] as Label).text = "%d m" % int(pf_v)
		if _val_labels.has("opt_strokes_span"): (_val_labels["opt_strokes_span"] as Label).text = "%d m" % int(pt_v)
		if _val_labels.has("opt_focus"): (_val_labels["opt_focus"] as Label).text = "%d m" % int(df_v)
		if _val_labels.has("opt_trans"): (_val_labels["opt_trans"] as Label).text = "%d m" % int(dt_v)
		_suppress_slider_cb = false


func _update_header_mode_text() -> void:
	if _mode_sub_lbl == null:
		return
	if _bound_racer != null and is_instance_valid(_bound_racer) and _bound_racer.is_player_controlled:
		var div_s: String = "Sky-Wing Division" if (_bound_racer.mount_data != null and _bound_racer.mount_data.domain == MountData.MountDomain.SKY) else "Ground Division"
		_mode_sub_lbl.text = "Riding %s  •  %s" % [_bound_racer.get_mount_display_name(), div_s]
	else:
		_mode_sub_lbl.text = "On Foot  •  Walk up to any Steed to Mount"


func _make_popover_card(off_l: float, off_r: float) -> PanelContainer:
	var pc: PanelContainer = PanelContainer.new()
	pc.anchor_left = 1.0
	pc.anchor_right = 1.0
	pc.offset_left = off_l
	pc.offset_top = 60.0
	pc.offset_right = off_r
	pc.visible = false
	pc.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 10.0, 10.0, 12)
	)
	add_child(pc)
	return pc


func _toggle_popover(target: PanelContainer) -> void:
	if target == null or _solo_race_mode:
		return
	var show_now: bool = not target.visible
	_close_popovers()
	target.visible = show_now
	_set_popover_buttons_focusable(target, show_now)
	if show_now and target.has_meta("initial_focus"):
		var init_c: Control = target.get_meta("initial_focus") as Control
		if init_c != null and is_instance_valid(init_c) and init_c.is_inside_tree():
			init_c.grab_focus()
	else:
		_release_all_ui_focus()
	cursor_overlay_state_changed.emit(is_any_cursor_overlay_open())


func _wire_horizontal_focus_chain(btns: Array[Button]) -> void:
	var valid: Array[Button] = []
	for b: Button in btns:
		if b != null and is_instance_valid(b):
			valid.append(b)
	var n: int = valid.size()
	for i: int in range(n):
		var cur: Button = valid[i]
		var prev_b: Button = valid[(i - 1 + n) % n]
		var next_b: Button = valid[(i + 1) % n]
		cur.focus_neighbor_left = cur.get_path_to(prev_b)
		cur.focus_neighbor_right = cur.get_path_to(next_b)


func _wire_vertical_focus_chain(ctrls: Array[Control]) -> void:
	var n: int = ctrls.size()
	for i: int in range(n):
		var cur: Control = ctrls[i]
		var prev_c: Control = ctrls[(i - 1 + n) % n]
		var next_c: Control = ctrls[(i + 1) % n]
		cur.focus_neighbor_top = cur.get_path_to(prev_c)
		cur.focus_neighbor_bottom = cur.get_path_to(next_c)


func _wire_2d_focus_rows(rows: Array[Array]) -> void:
	var nr: int = rows.size()
	for r: int in range(nr):
		var row_cur: Array = rows[r]
		var row_prev: Array = rows[(r - 1 + nr) % nr]
		var row_next: Array = rows[(r + 1) % nr]
		var nc: int = row_cur.size()
		for c: int in range(nc):
			var ctrl: Control = row_cur[c] as Control
			if ctrl == null:
				continue
			if not (ctrl is HSlider):
				var left_c: Control = row_cur[(c - 1 + nc) % nc] as Control
				var right_c: Control = row_cur[(c + 1) % nc] as Control
				ctrl.focus_neighbor_left = ctrl.get_path_to(left_c)
				ctrl.focus_neighbor_right = ctrl.get_path_to(right_c)
			var up_c: Control = row_prev[mini(c, row_prev.size() - 1)] as Control
			var dn_c: Control = row_next[mini(c, row_next.size() - 1)] as Control
			ctrl.focus_neighbor_top = ctrl.get_path_to(up_c)
			ctrl.focus_neighbor_bottom = ctrl.get_path_to(dn_c)


func _has_open_popover() -> bool:
	return (_whistle_popover != null and _whistle_popover.visible) or (_teleport_popover != null and _teleport_popover.visible) or (_world_popover != null and _world_popover.visible)


func _close_popovers() -> void:
	var had_any: bool = _has_open_popover()
	for p: PanelContainer in [_whistle_popover, _teleport_popover, _world_popover]:
		if p != null:
			p.visible = false
			_set_popover_buttons_focusable(p, false)
	_release_all_ui_focus()
	if had_any:
		cursor_overlay_state_changed.emit(is_any_cursor_overlay_open())


func _set_ui_hidden(hidden: bool) -> void:
	_ui_hidden = hidden
	_close_popovers()
	if hidden:
		_release_all_ui_focus()
	if _boundary_banner_panel != null and hidden:
		_boundary_banner_panel.visible = false
	elif not hidden:
		_refresh_status_banner()
	if _top_left_bar != null: _top_left_bar.visible = (not hidden) and (not _settings_open)
	if _stage_bar_panel != null: _stage_bar_panel.visible = not hidden
	if _telemetry_panel != null: _telemetry_panel.visible = (not hidden) and (not _settings_open)
	if _weapon_hotbar_panel != null: _weapon_hotbar_panel.visible = (not hidden) and (not _settings_open)
	if _eyrie_compass_pill != null and hidden: _eyrie_compass_pill.visible = false
	if _armory_prompt_panel != null and hidden: _armory_prompt_panel.visible = false
	if _bow_reticle_root != null and hidden: _bow_reticle_root.visible = false
	if _charge_pill_panel != null and hidden: _charge_pill_panel.visible = false
	if _feel_drawer != null: _feel_drawer.visible = (not hidden) and _feel_open
	if _esc_menu_backdrop != null: _esc_menu_backdrop.visible = (not hidden) and _esc_menu_open
	if _settings_panel != null: _settings_panel.visible = (not hidden) and _settings_open
	if _prompt_panel != null: _prompt_panel.visible = (not hidden) and _prompt_visible
	if _unhide_btn != null: _unhide_btn.visible = hidden


func _make_v_div() -> ColorRect:
	var cr: ColorRect = ColorRect.new()
	cr.color = RoyalAtelierThemeBuilder.GLASS_DIVIDER
	cr.custom_minimum_size = Vector2(1, 18)
	cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return cr


func _apply_serif(lbl: Label, sz: int, col: Color) -> void:
	if _font_serif != null:
		lbl.add_theme_font_override("font", _font_serif)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", Color(0.05, 0.02, 0.05, 0.85))
	lbl.add_theme_constant_override("shadow_offset_y", 2)


func _apply_sans(lbl: Label, sz: int, col: Color) -> void:
	if _font_sans != null:
		lbl.add_theme_font_override("font", _font_sans)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)


func _draw_combat_reticles_and_charge() -> void:
	if _combat_overlay_draw == null or _bound_camera == null or _bound_camera.camera == null:
		return
	var cam: Camera3D = _bound_camera.camera
	var vp_sz: Vector2 = _combat_overlay_draw.size
	var center: Vector2 = vp_sz * 0.5

	# 1. Hard-Lock Spinning Champagne-Gold Royal Crest Reticle ([Q / MMB / R3])
	if _lock_hard_target != null and is_instance_valid(_lock_hard_target) and _lock_hard_target.is_inside_tree():
		var lp_ws: Vector3 = _lock_hard_target.global_position + Vector3(0.0, 1.18, 0.0)
		if _lock_hard_target.has_method("get_target_lock_world_position"):
			lp_ws = _lock_hard_target.call("get_target_lock_world_position") as Vector3
		elif _lock_hard_target is ArcheryBullseyeTarget3D:
			lp_ws = (_lock_hard_target as ArcheryBullseyeTarget3D).get_bullseye_center_world()
		if not cam.is_position_behind(lp_ws):
			var sp: Vector2 = cam.unproject_position(lp_ws)
			var gold_c: Color = Color(1.0, 0.87, 0.42, 0.96)
			var rose_c: Color = Color(1.0, 0.56, 0.72, 0.90)
			var r_out: float = 22.0 + sin(_lock_spin_rad * 2.0) * 1.8
			# Rotating 4-point royal diamond crest
			var d_pts: PackedVector2Array = PackedVector2Array()
			for k: int in range(5):
				var a: float = _lock_spin_rad + float(k) * (PI * 0.5)
				d_pts.append(sp + Vector2(cos(a), sin(a)) * r_out)
			_combat_overlay_draw.draw_polyline(d_pts, gold_c, 2.2, true)
			# Counter-rotating inner ticks + glowing center dot
			for k2: int in range(4):
				var a2: float = -_lock_spin_rad * 0.8 + float(k2) * (PI * 0.5) + PI * 0.25
				var p_in: Vector2 = sp + Vector2(cos(a2), sin(a2)) * 9.0
				var p_out: Vector2 = sp + Vector2(cos(a2), sin(a2)) * 16.0
				_combat_overlay_draw.draw_line(p_in, p_out, rose_c, 2.0, true)
			_combat_overlay_draw.draw_circle(sp, 3.6, gold_c)
			# Moving Target Velocity Lead-Pip (for Patrol Knights & Sky Drones!)
			if _lock_has_lead and not cam.is_position_behind(_lock_lead_ws):
				var lsp: Vector2 = cam.unproject_position(_lock_lead_ws)
				if lsp.distance_to(sp) > 8.0:
					_combat_overlay_draw.draw_dashed_line(sp, lsp, Color(1.0, 0.88, 0.46, 0.62), 1.5, 5.0)
					_combat_overlay_draw.draw_arc(lsp, 7.5, 0.0, TAU, 20, Color(0.56, 0.92, 1.0, 0.92), 1.8, true)
	elif _lock_soft_target != null and is_instance_valid(_lock_soft_target) and _lock_soft_target.is_inside_tree():
		# 2. Subtle Floating Gold Soft-Lock Preview Diamond (Options L1 unlocked & L2)
		var sp_ws: Vector3 = _lock_soft_target.global_position + Vector3(0.0, 2.18, 0.0)
		if _lock_soft_target.has_method("get_target_lock_world_position"):
			sp_ws = (_lock_soft_target.call("get_target_lock_world_position") as Vector3) + Vector3(0.0, 0.92, 0.0)
		if not cam.is_position_behind(sp_ws):
			var sc_p: Vector2 = cam.unproject_position(sp_ws)
			var bob_px: float = sin(_lock_spin_rad * 2.4) * 3.0
			sc_p.y += bob_px
			if sc_p.is_finite() and Rect2(Vector2(-64.0, -64.0), vp_sz + Vector2(128.0, 128.0)).has_point(sc_p):
				var soft_pts: PackedVector2Array = PackedVector2Array([
					sc_p + Vector2(0.0, -9.0),
					sc_p + Vector2(7.5, 0.0),
					sc_p + Vector2(0.0, 9.0),
					sc_p + Vector2(-7.5, 0.0),
				])
				_combat_overlay_draw.draw_colored_polygon(soft_pts, Color(1.0, 0.88, 0.44, 0.82))
				var soft_ol: PackedVector2Array = soft_pts.duplicate()
				soft_ol.append(soft_pts[0])
				_combat_overlay_draw.draw_polyline(soft_ol, Color(0.18, 0.10, 0.22, 0.90), 1.5, true)

	# 3. Minimalist Hairline Radial Hold-to-Charge Gauge (bow-centered when aiming bow; clean lower-center anchor during melee!)
	if _charge_active and _charge_ratio > 0.01:
		var is_bow_arc: bool = _bow_reticle_root != null and _bow_reticle_root.visible
		var gauge_c: Vector2 = center if is_bow_arc else Vector2(vp_sz.x * 0.5, vp_sz.y * 0.72)
		var rad_c: float = 28.0 if not _charge_is_secondary else 32.0
		var start_a: float = -PI * 0.5
		var end_a: float = start_a + TAU * clampf(_charge_ratio, 0.02, 1.0)
		# Translucent Refined Royal Glass disc + crisp obsidian backing ring
		if not is_bow_arc:
			_combat_overlay_draw.draw_circle(gauge_c, rad_c + 4.0, Color(0.10, 0.07, 0.14, 0.62))
		_combat_overlay_draw.draw_arc(gauge_c, rad_c, 0.0, TAU, 36, Color(0.10, 0.07, 0.14, 0.72), 4.5, true)
		var arc_col: Color = Color(1.0, 0.58, 0.74, 0.98) if _charge_tier >= 2 else Color(1.0, 0.88, 0.42, 0.96)
		_combat_overlay_draw.draw_arc(gauge_c, rad_c, start_a, end_a, 36, arc_col, 3.4 if _charge_tier >= 2 else 2.6, true)
		if _charge_tier >= 2:
			var pulse_r: float = rad_c + 5.0 + sin(_lock_spin_rad * 7.0) * 2.2
			_combat_overlay_draw.draw_arc(gauge_c, pulse_r, 0.0, TAU, 36, Color(1.0, 0.90, 0.50, 0.80), 1.8, true)
