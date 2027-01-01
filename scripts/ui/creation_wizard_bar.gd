class_name CreationWizardBar
extends RefCounted

const WIZARD_SCENE: String = "res://scenes/ui/princess_creation_wizard.tscn"
const CHARACTER_LIST_SCENE: String = "res://scenes/ui/character_list.tscn"

var _creator: Node = null
var _root_control: Control = null
var _font_serif: Font = null
var _font_sans: Font = null

var _step: int = 2
var _char_id: String = ""
var _previous_active_id: String = ""

var bar_panel: PanelContainer = null
var _step_lbl: Label = null
var _back_btn: Button = null
var _cancel_btn: Button = null
var _next_btn: Button = null

var _cancel_modal: ColorRect = null
var _cancel_keep_btn: Button = null
var _cancel_confirm_btn: Button = null


func attach(creator: Node, root_control: Control, font_serif: Font, font_sans: Font) -> int:
	_creator = creator
	_root_control = root_control
	_font_serif = font_serif
	_font_sans = font_sans

	var sm: Node = creator.get_node_or_null("/root/SaveManager")
	if sm != null:
		var st: Dictionary = sm.get("creation_wizard_state") as Dictionary
		_step = clampi(int(st.get("step", 2)), 2, 3)
		_char_id = String(st.get("char_id", "")).strip_edges()
		_previous_active_id = String(st.get("previous_active_id", "")).strip_edges()

	_build_bar()
	_build_cancel_modal()
	_refresh_labels()
	return _step


func get_step() -> int:
	return _step


func set_visible_for_ui_toggle(vis: bool) -> void:
	if bar_panel != null:
		bar_panel.visible = vis


func is_cancel_modal_open() -> bool:
	return _cancel_modal != null and _cancel_modal.visible


func close_cancel_modal() -> void:
	if _cancel_modal != null:
		_cancel_modal.visible = false


func trigger_back() -> void:
	if is_cancel_modal_open():
		close_cancel_modal()
		return
	var sm: Node = _creator.get_node_or_null("/root/SaveManager") if _creator != null else null
	if _creator != null and _creator.has_method("save_for_creation_wizard"):
		_creator.call("save_for_creation_wizard", false)
	if _step == 3:
		_step = 2
		_update_saved_step(sm, 2)
		_refresh_labels()
		if _creator != null and _creator.has_method("select_main_mode"):
			_creator.call("select_main_mode", 0)
		return
	# Step 2 -> back to Step 1
	_update_saved_step(sm, 1)
	_goto_scene(WIZARD_SCENE)


func trigger_next() -> void:
	var sm: Node = _creator.get_node_or_null("/root/SaveManager") if _creator != null else null
	var unsaved_toast: String = ""
	if _creator != null and _creator.has_method("save_for_creation_wizard"):
		unsaved_toast = String(_creator.call("save_for_creation_wizard", true))
	if _step == 2:
		_step = 3
		_update_saved_step(sm, 3)
		_refresh_labels()
		if _creator != null and _creator.has_method("select_main_mode"):
			_creator.call("select_main_mode", 1)
		return
	# Step 3 -> forward to Step 4
	_update_saved_step(sm, 4, unsaved_toast)
	_goto_scene(WIZARD_SCENE)


func open_cancel_modal() -> void:
	if _cancel_modal != null:
		_cancel_modal.visible = true
		if _cancel_keep_btn != null:
			_cancel_keep_btn.grab_focus()


func _on_confirm_cancel() -> void:
	close_cancel_modal()
	var sm: Node = _creator.get_node_or_null("/root/SaveManager") if _creator != null else null
	if sm != null:
		if not _char_id.is_empty():
			sm.call("cancel_unfinished_character", _char_id, _previous_active_id)
		else:
			sm.call("exit_creation_wizard", _previous_active_id)
	_goto_scene(CHARACTER_LIST_SCENE)


func _update_saved_step(sm: Node, next_step: int, pending_toast: String = "") -> void:
	if sm == null:
		return
	if not _char_id.is_empty():
		sm.call("update_character_meta", _char_id, {"creation_step": next_step})
	var st: Dictionary = {
		"active": true,
		"char_id": _char_id,
		"step": next_step,
		"previous_active_id": _previous_active_id,
	}
	if not pending_toast.is_empty():
		st["pending_toast"] = pending_toast
	sm.set("creation_wizard_state", st)


func _build_bar() -> void:
	bar_panel = PanelContainer.new()
	bar_panel.name = "CreationWizardBar"
	bar_panel.anchor_left = 0.0
	bar_panel.anchor_top = 0.0
	bar_panel.anchor_right = 0.0
	bar_panel.anchor_bottom = 0.0
	bar_panel.offset_left = 26.0
	bar_panel.offset_top = 12.0
	bar_panel.offset_right = 620.0
	bar_panel.offset_bottom = 54.0
	bar_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 10.0, 5.0, 8)
	)
	_root_control.add_child(bar_panel)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	bar_panel.add_child(hb)

	_back_btn = Button.new()
	_back_btn.text = "← Back"
	_back_btn.custom_minimum_size = Vector2(82, 30)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_back_btn, false, _font_sans, 12)
	_back_btn.pressed.connect(trigger_back)
	hb.add_child(_back_btn)

	_step_lbl = Label.new()
	_step_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_step_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font_sans != null:
		_step_lbl.add_theme_font_override("font", _font_sans)
	_step_lbl.add_theme_font_size_override("font_size", 12)
	_step_lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	hb.add_child(_step_lbl)

	_cancel_btn = Button.new()
	_cancel_btn.text = "Cancel"
	_cancel_btn.custom_minimum_size = Vector2(74, 30)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_cancel_btn, false, _font_sans, 12)
	_cancel_btn.pressed.connect(open_cancel_modal)
	hb.add_child(_cancel_btn)

	_next_btn = Button.new()
	_next_btn.text = "Next →"
	_next_btn.custom_minimum_size = Vector2(90, 30)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_next_btn, _font_sans, 12)
	_next_btn.pressed.connect(trigger_next)
	hb.add_child(_next_btn)

	_back_btn.focus_neighbor_right = _back_btn.get_path_to(_cancel_btn)
	_cancel_btn.focus_neighbor_left = _cancel_btn.get_path_to(_back_btn)
	_cancel_btn.focus_neighbor_right = _cancel_btn.get_path_to(_next_btn)
	_next_btn.focus_neighbor_left = _next_btn.get_path_to(_cancel_btn)


func _refresh_labels() -> void:
	if _step_lbl == null:
		return
	if _step == 2:
		_step_lbl.text = "Step 2 of 6  •  Body, Face & Hair"
	else:
		_step_lbl.text = "Step 3 of 6  •  Dress Her"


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
	if _font_serif != null:
		ttl.add_theme_font_override("font", _font_serif)
	ttl.add_theme_font_size_override("font_size", 18)
	ttl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	vb.add_child(ttl)

	var msg: Label = Label.new()
	msg.text = "Stop creating this princess? Her unfinished save will be removed and your previous princess will remain active."
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font_sans != null:
		msg.add_theme_font_override("font", _font_sans)
	msg.add_theme_font_size_override("font_size", 13)
	msg.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	vb.add_child(msg)

	var btn_hb: HBoxContainer = HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 10)
	vb.add_child(btn_hb)

	_cancel_keep_btn = Button.new()
	_cancel_keep_btn.text = "Keep Creating"
	_cancel_keep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel_keep_btn.custom_minimum_size = Vector2(0, 40)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_cancel_keep_btn, _font_sans, 13)
	_cancel_keep_btn.pressed.connect(close_cancel_modal)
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
	_cancel_keep_btn.focus_next = _cancel_keep_btn.get_path_to(_cancel_confirm_btn)
	_cancel_keep_btn.focus_previous = _cancel_keep_btn.get_path_to(_cancel_confirm_btn)
	_cancel_confirm_btn.focus_neighbor_left = _cancel_confirm_btn.get_path_to(_cancel_keep_btn)
	_cancel_confirm_btn.focus_neighbor_right = _cancel_confirm_btn.get_path_to(_cancel_keep_btn)
	_cancel_confirm_btn.focus_neighbor_top = _cancel_confirm_btn.get_path_to(_cancel_confirm_btn)
	_cancel_confirm_btn.focus_neighbor_bottom = _cancel_confirm_btn.get_path_to(_cancel_confirm_btn)
	_cancel_confirm_btn.focus_next = _cancel_confirm_btn.get_path_to(_cancel_keep_btn)
	_cancel_confirm_btn.focus_previous = _cancel_confirm_btn.get_path_to(_cancel_keep_btn)


func _goto_scene(scene_path: String) -> void:
	if _creator == null or not _creator.is_inside_tree():
		return
	var err: Error = RoyalLoadingScreen.change_to(_creator.get_tree(), scene_path)
	if err != OK:
		_creator.get_tree().change_scene_to_file(scene_path)
