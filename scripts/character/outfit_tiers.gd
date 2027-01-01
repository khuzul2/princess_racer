class_name OutfitTiers
extends RefCounted

const DATA_PATH: String = "res://data/progression/outfit_tiers.json"
const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"

const TIERS: Array[String] = [
	"base",
	"bronze",
	"silver",
	"gold",
	"platinum",
]

const TIER_LABELS: Dictionary = {
	"base": "Base",
	"bronze": "Bronze",
	"silver": "Silver",
	"gold": "Gold",
	"platinum": "Platinum",
}

const TIER_COLORS: Dictionary = {
	"base": Color(0.84, 0.80, 0.74, 1.0),      # warm grey linen
	"bronze": Color(0.86, 0.56, 0.36, 1.0),    # copper
	"silver": Color(0.79, 0.85, 0.93, 1.0),    # cool silver
	"gold": Color(0.97, 0.82, 0.38, 1.0),      # gold
	"platinum": Color(0.91, 0.87, 1.00, 1.0),  # pale iridescent white-violet
}

static var _loaded: bool = false
static var _tiers: Dictionary = {}
static var _font_cache: Font = null


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_tiers.clear()
	if not FileAccess.file_exists(DATA_PATH):
		push_warning("OutfitTiers: missing %s" % DATA_PATH)
		return
	var text: String = FileAccess.get_file_as_string(DATA_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("OutfitTiers: invalid JSON in %s" % DATA_PATH)
		return
	var raw_tiers: Variant = (parsed as Dictionary).get("tiers", {})
	if not (raw_tiers is Dictionary):
		push_warning("OutfitTiers: missing 'tiers' object in %s" % DATA_PATH)
		return
	for key: Variant in (raw_tiers as Dictionary).keys():
		_tiers[String(key)] = String((raw_tiers as Dictionary)[key])


static func reload() -> void:
	_loaded = false
	_ensure_loaded()


static func ordered_tiers() -> PackedStringArray:
	return PackedStringArray(TIERS)


static func is_valid_tier(tier: String) -> bool:
	return TIERS.has(tier)


static func get_all_tiers() -> Dictionary:
	_ensure_loaded()
	return _tiers.duplicate()


static func tier_of(id: String) -> String:
	_ensure_loaded()
	return String(_tiers.get(id, ""))


static func display_label(tier: String) -> String:
	return String(TIER_LABELS.get(tier, ""))


static func tier_color(tier: String) -> Color:
	return TIER_COLORS.get(tier, Color(0.84, 0.80, 0.74, 1.0)) as Color


static func _resolve_font(font: Font) -> Font:
	if font != null:
		return font
	if _font_cache == null and ResourceLoader.exists(FONT_SANS_PATH):
		_font_cache = load(FONT_SANS_PATH) as Font
	return _font_cache


static func make_badge(tier: String, font: Font = null) -> Control:
	var label_text: String = display_label(tier)
	var accent: Color = tier_color(tier)
	var pill: PanelContainer = PanelContainer.new()
	pill.name = "TierBadge"
	pill.anchor_left = 0.0
	pill.anchor_top = 0.0
	pill.anchor_right = 0.0
	pill.anchor_bottom = 0.0
	pill.offset_left = 5.0
	pill.offset_top = 5.0
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var fill_tint: Color = Color(accent.r * 0.28, accent.g * 0.28, accent.b * 0.28, 0.92)
	var bg_col: Color = Color(0.08, 0.05, 0.11, 0.90).lerp(fill_tint, 0.42 if tier == "platinum" else 0.34)
	var border_col: Color = Color(accent.r, accent.g, accent.b, 0.90)
	pill.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(bg_col, border_col, 1, 7, 5.0, 1.0)
	)

	var lbl: Label = Label.new()
	lbl.text = label_text if not label_text.is_empty() else tier.capitalize()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var resolved_font: Font = _resolve_font(font)
	if resolved_font != null:
		lbl.add_theme_font_override("font", resolved_font)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.22))
	lbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.01, 0.05, 0.88))
	lbl.add_theme_constant_override("shadow_offset_x", 0)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	pill.add_child(lbl)
	return pill


static func should_show_lock_mark(tier: String, save_manager: Node) -> bool:
	if tier.is_empty() or save_manager == null:
		return false
	if not save_manager.has_method("should_show_wardrobe_locks"):
		return false
	if not bool(save_manager.call("should_show_wardrobe_locks")):
		return false
	if save_manager.has_method("get_open_wardrobe_tiers"):
		var open: PackedStringArray = save_manager.call("get_open_wardrobe_tiers") as PackedStringArray
		return not open.has(tier)
	return tier != "base"


static func make_lock_mark(font: Font = null) -> Control:
	var pill: PanelContainer = PanelContainer.new()
	pill.name = "TierLockBadge"
	pill.anchor_left = 1.0
	pill.anchor_top = 0.0
	pill.anchor_right = 1.0
	pill.anchor_bottom = 0.0
	pill.offset_left = -52.0
	pill.offset_top = 5.0
	pill.offset_right = -5.0
	pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(
			Color(0.11, 0.06, 0.14, 0.90),
			Color(0.84, 0.68, 0.42, 0.72),
			1,
			7,
			5.0,
			1.0
		)
	)

	var lbl: Label = Label.new()
	lbl.text = "Locked"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var resolved_font: Font = _resolve_font(font)
	if resolved_font != null:
		lbl.add_theme_font_override("font", resolved_font)
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.85, 0.66, 0.96))
	lbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.01, 0.05, 0.88))
	lbl.add_theme_constant_override("shadow_offset_x", 0)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	pill.add_child(lbl)
	return pill


static func make_lock_mark_if_needed(tier: String, save_manager: Node, font: Font = null) -> Control:
	if not should_show_lock_mark(tier, save_manager):
		return null
	return make_lock_mark(font)


static func filter_items(items: Array[GarmentData], selected_tier: String) -> Array[GarmentData]:
	if selected_tier.is_empty():
		return items
	var result: Array[GarmentData] = []
	for gd: GarmentData in items:
		if tier_of(String(gd.id)) == selected_tier:
			result.append(gd)
	return result


static func make_filter_row(
	items: Array[GarmentData],
	selected_tier: String,
	on_select: Callable,
	font_sans: Font = null
) -> HBoxContainer:
	var counts: Dictionary = {}
	for gd: GarmentData in items:
		var t: String = tier_of(String(gd.id))
		if not t.is_empty():
			counts[t] = int(counts.get(t, 0)) + 1

	var row: HBoxContainer = HBoxContainer.new()
	row.name = "TierFilterRow"
	row.add_theme_constant_override("separation", 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var resolved_font: Font = _resolve_font(font_sans)
	var keys: Array[String] = [""]
	keys.append_array(TIERS)

	for tier_key: String in keys:
		var cap_key: String = tier_key
		var is_all: bool = tier_key.is_empty()
		var is_active: bool = (selected_tier == tier_key)
		var count: int = items.size() if is_all else int(counts.get(tier_key, 0))
		var is_disabled: bool = (not is_all) and (count == 0) and (not is_active)

		var btn: Button = Button.new()
		btn.text = "All" if is_all else display_label(tier_key)
		btn.custom_minimum_size = Vector2(0, 22)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.disabled = is_disabled
		if is_all:
			btn.tooltip_text = "Show all tiers (%d)" % count
		elif count > 0:
			btn.tooltip_text = "%s (%d)" % [display_label(tier_key), count]
		else:
			btn.tooltip_text = "No %s pieces in this slot yet" % display_label(tier_key)

		_style_filter_button(btn, tier_key, is_active, is_disabled, resolved_font)
		btn.pressed.connect(func() -> void:
			if on_select.is_valid():
				on_select.call(cap_key)
		)
		row.add_child(btn)

	return row


static func _style_filter_button(
	btn: Button,
	tier_key: String,
	active: bool,
	disabled: bool,
	font_sans: Font
) -> void:
	var accent: Color = RoyalAtelierThemeBuilder.GLASS_GOLD_LINE if tier_key.is_empty() else tier_color(tier_key)
	var norm_bg: Color = RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BG if active else RoyalAtelierThemeBuilder.GLASS_PILL_IDLE_BG
	var norm_bd: Color = Color(accent.r, accent.g, accent.b, 0.92) if active else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER
	var st_norm: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(norm_bg, norm_bd, 1, 6, 4.0, 2.0)
	var st_hov: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(
		RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BG.lightened(0.06) if active else RoyalAtelierThemeBuilder.GLASS_PILL_HOVER_BG,
		Color(accent.r, accent.g, accent.b, 0.95),
		1,
		6,
		4.0,
		2.0
	)
	var st_prs: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(
		RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BG.darkened(0.10),
		Color(accent.r, accent.g, accent.b, 0.95),
		1,
		6,
		4.0,
		2.0
	)
	var st_foc: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(
		RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BG if active else RoyalAtelierThemeBuilder.GLASS_PILL_HOVER_BG,
		RoyalAtelierThemeBuilder.GLASS_GOLD_LINE,
		2,
		6,
		4.0,
		2.0
	)
	var st_dis: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(
		Color(0.12, 0.08, 0.16, 0.42),
		Color(0.56, 0.51, 0.58, 0.18),
		1,
		6,
		4.0,
		2.0
	)
	btn.add_theme_stylebox_override("normal", st_norm)
	btn.add_theme_stylebox_override("hover", st_hov)
	btn.add_theme_stylebox_override("pressed", st_prs)
	btn.add_theme_stylebox_override("focus", st_foc)
	btn.add_theme_stylebox_override("disabled", st_dis)
	if font_sans != null:
		btn.add_theme_font_override("font", font_sans)
	btn.add_theme_font_size_override("font_size", 10)
	var fg: Color = accent.lerp(Color.WHITE, 0.25) if active else RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", accent.lerp(Color.WHITE, 0.25))
	btn.add_theme_color_override("font_pressed_color", accent.lerp(Color.WHITE, 0.25))
	btn.add_theme_color_override("font_focus_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	btn.add_theme_color_override("font_disabled_color", RoyalAtelierThemeBuilder.GLASS_TEXT_LOCKED)
	btn.mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND


static func make_empty_notice(tier: String, font_sans: Font = null) -> Control:
	var mc: MarginContainer = MarginContainer.new()
	mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mc.add_theme_constant_override("margin_top", 20)
	mc.add_theme_constant_override("margin_left", 8)
	mc.add_theme_constant_override("margin_right", 8)
	var lbl: Label = Label.new()
	lbl.text = "No %s pieces in this slot yet." % display_label(tier)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var resolved_font: Font = _resolve_font(font_sans)
	if resolved_font != null:
		lbl.add_theme_font_override("font", resolved_font)
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	mc.add_child(lbl)
	return mc
