class_name RaceStaminaBar
extends Control

## Bottom-centre race sprint stamina bar styled in Refined Royal Glass (gold/rose).
## Never intercepts mouse events.

const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"

const COL_FILL_READY: Color = Color(0.95, 0.78, 0.34, 0.96)
const COL_FILL_SPRINTING: Color = Color(0.96, 0.34, 0.56, 0.98)
const COL_FILL_LOCKED: Color = Color(0.50, 0.28, 0.38, 0.86)
const COL_TRACK_BG: Color = Color(0.14, 0.08, 0.18, 0.90)
const COL_DRAFT_HINT: Color = Color(0.68, 0.95, 1.0, 0.98)
const COL_TICK_MARK: Color = Color(1.0, 0.95, 0.82, 0.92)

var current_fill: float = 1.0
var is_locked: bool = false
var is_sprinting: bool = false
var is_drafting: bool = false
var unlock_fraction: float = 0.25

var _panel: PanelContainer = null
var _title_lbl: Label = null
var _draft_lbl: Label = null
var _track_bg: Panel = null
var _fill_bar: Panel = null
var _fill_style: StyleBoxFlat = null
var _unlock_tick: ColorRect = null
var _panel_style: StyleBoxFlat = null


func _init() -> void:
	name = "RaceStaminaBar"
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -168.0
	offset_right = 168.0
	offset_top = -76.0
	offset_bottom = -18.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	set_state(1.0, false, false, false)


func set_unlock_fraction(frac: float) -> void:
	unlock_fraction = clampf(frac, 0.0, 1.0)
	if _unlock_tick != null:
		_unlock_tick.anchor_left = unlock_fraction
		_unlock_tick.anchor_right = unlock_fraction
		_unlock_tick.visible = unlock_fraction > 0.0 and unlock_fraction < 1.0


func set_state(fill: float, locked: bool, sprinting: bool, drafting: bool) -> void:
	current_fill = clampf(fill, 0.0, 1.0)
	is_locked = locked
	is_sprinting = sprinting and not locked
	is_drafting = drafting

	if _fill_bar != null:
		_fill_bar.anchor_right = current_fill
		_fill_bar.visible = current_fill > 0.001

	if _fill_style != null:
		if is_locked:
			_fill_style.bg_color = COL_FILL_LOCKED
			_fill_style.border_color = Color(0.68, 0.42, 0.50, 0.65)
		elif is_sprinting:
			_fill_style.bg_color = COL_FILL_SPRINTING
			_fill_style.border_color = RoyalAtelierThemeBuilder.GLASS_GOLD_LINE
		else:
			_fill_style.bg_color = COL_FILL_READY
			_fill_style.border_color = Color(1.0, 0.92, 0.62, 0.72)

	if _panel_style != null:
		if is_locked:
			_panel_style.border_color = Color(0.68, 0.36, 0.46, 0.78)
		elif is_sprinting:
			_panel_style.border_color = COL_FILL_SPRINTING.lightened(0.18)
		else:
			_panel_style.border_color = RoyalAtelierThemeBuilder.GLASS_GOLD_LINE

	if _title_lbl != null:
		if is_locked:
			_title_lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
		else:
			_title_lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)

	if _draft_lbl != null:
		_draft_lbl.visible = is_drafting


func get_fill_color() -> Color:
	return _fill_style.bg_color if _fill_style != null else Color.WHITE


func _build_ui() -> void:
	var font_sans: Font = ResourceLoader.load(FONT_SANS_PATH) as Font if ResourceLoader.exists(FONT_SANS_PATH) else null

	_panel = PanelContainer.new()
	_panel.name = "StaminaGlassPanel"
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_style = RoyalAtelierThemeBuilder.make_glass_box(
		RoyalAtelierThemeBuilder.GLASS_PANEL_BG,
		RoyalAtelierThemeBuilder.GLASS_GOLD_LINE,
		1,
		12,
		14.0,
		8.0,
		10
	)
	_panel.add_theme_stylebox_override("panel", _panel_style)
	add_child(_panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.name = "StaminaVBox"
	vb.add_theme_constant_override("separation", 5)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(vb)

	var header: HBoxContainer = HBoxContainer.new()
	header.name = "StaminaHeader"
	header.add_theme_constant_override("separation", 8)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(header)

	_title_lbl = Label.new()
	_title_lbl.name = "SprintLabel"
	_title_lbl.text = "SPRINT  [Shift]"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font_sans != null:
		_title_lbl.add_theme_font_override("font", font_sans)
	_title_lbl.add_theme_font_size_override("font_size", 12)
	_title_lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	header.add_child(_title_lbl)

	_draft_lbl = Label.new()
	_draft_lbl.name = "DraftHintLabel"
	_draft_lbl.text = "DRAFTING ✦"
	_draft_lbl.visible = false
	_draft_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font_sans != null:
		_draft_lbl.add_theme_font_override("font", font_sans)
	_draft_lbl.add_theme_font_size_override("font_size", 11)
	_draft_lbl.add_theme_color_override("font_color", COL_DRAFT_HINT)
	header.add_child(_draft_lbl)

	var bar_holder: Control = Control.new()
	bar_holder.name = "BarTrackHolder"
	bar_holder.custom_minimum_size = Vector2(0.0, 12.0)
	bar_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bar_holder)

	_track_bg = Panel.new()
	_track_bg.name = "BarTrackBg"
	_track_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_track_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track_bg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(COL_TRACK_BG, RoyalAtelierThemeBuilder.GLASS_CARD_BORDER, 1, 6, 0.0, 0.0)
	)
	bar_holder.add_child(_track_bg)

	_fill_bar = Panel.new()
	_fill_bar.name = "BarFill"
	_fill_bar.anchor_left = 0.0
	_fill_bar.anchor_top = 0.0
	_fill_bar.anchor_right = 1.0
	_fill_bar.anchor_bottom = 1.0
	_fill_bar.offset_left = 1.0
	_fill_bar.offset_top = 1.0
	_fill_bar.offset_right = -1.0
	_fill_bar.offset_bottom = -1.0
	_fill_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_style = RoyalAtelierThemeBuilder.make_glass_box(COL_FILL_READY, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 5, 0.0, 0.0)
	_fill_bar.add_theme_stylebox_override("panel", _fill_style)
	bar_holder.add_child(_fill_bar)

	_unlock_tick = ColorRect.new()
	_unlock_tick.name = "UnlockThresholdTick"
	_unlock_tick.anchor_left = unlock_fraction
	_unlock_tick.anchor_right = unlock_fraction
	_unlock_tick.anchor_top = 0.0
	_unlock_tick.anchor_bottom = 1.0
	_unlock_tick.offset_left = -1.0
	_unlock_tick.offset_right = 1.0
	_unlock_tick.offset_top = -1.0
	_unlock_tick.offset_bottom = 1.0
	_unlock_tick.color = COL_TICK_MARK
	_unlock_tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_holder.add_child(_unlock_tick)
