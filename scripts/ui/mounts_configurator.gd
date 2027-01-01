extends Node3D

const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
const CHARACTER_CREATOR_SCENE: String = "res://scenes/ui/character_creator.tscn"
const MOUNT_CHAR_SCENE_PATH: String = "res://scenes/entities/mount_character.tscn"
const UI_ART_DIR: String = "res://scenes/ui/art"
const UI_CARDS_DIR: String = "res://scenes/ui/art/cards"
const FONT_SERIF_PATH: String = "res://scenes/ui/fonts/Cinzel-Bold.ttf"
const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"
const MAX_UNDO_STEPS: int = 20

const COL_GOLD_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD
const COL_GOLD_ACCENT: Color = RoyalAtelierThemeBuilder.GLASS_GOLD_LINE
const COL_IVORY_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN
const COL_MUTED_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED
const COL_PLUM_DARK: Color = RoyalAtelierThemeBuilder.GLASS_PANEL_BG
const COL_CARD_BG: Color = RoyalAtelierThemeBuilder.GLASS_CARD_BG
const COL_GOLD_LINE: Color = RoyalAtelierThemeBuilder.GLASS_BORDER

# V2 Symmetric 3-Sub-Tab Hierarchy: Royal Stables -> Mount | Accessories | Armory [Soon]
const TAB_META: Array[Dictionary] = [
	{"name": "Mount", "soon": false},
	{"name": "Accessories", "soon": false},
	{"name": "Armory  [Soon]", "soon": true},
]

const MOUNT_SECTIONS: PackedStringArray = [
	"Roster & Stats",
	"Coat & Wings",
	"Mane & Eyes",
]

const ACCESSORY_SLOTS_META: Array[Dictionary] = [
	{"label": "Royal Saddle", "channel": 0},
	{"label": "Shabrack Pad", "channel": 1},
	{"label": "Bridle & Reins", "channel": 0},
	{"label": "Caparison Trim", "channel": 2},
]

const SURFACE_TEXTURE_META: Array[Dictionary] = [
	{"idx": 0, "label": "Smooth Satin"},
	{"idx": 1, "label": "Silky Coat"},
	{"idx": 2, "label": "Plush Fur"},
	{"idx": 3, "label": "Gouache Ink"},
	{"idx": 4, "label": "Fine Scales"},
	{"idx": 5, "label": "Dragon Scutes"},
]

const WING_SURFACE_TEXTURE_META: Array[Dictionary] = [
	{"idx": -1, "label": "Match Coat"},
	{"idx": 0, "label": "Smooth Satin"},
	{"idx": 1, "label": "Feathered Silk"},
	{"idx": 2, "label": "Raptor Plume"},
	{"idx": 3, "label": "Gouache Ink"},
	{"idx": 4, "label": "Leathery Scale"},
	{"idx": 5, "label": "Dragon Scutes"},
]

const PATTERN_META: Array[Dictionary] = [
	{"idx": 0, "cat": "Solid", "label": "Solid"},
	{"idx": 1, "cat": "Spots", "label": "Dapple Rings"},
	{"idx": 2, "cat": "Spots", "label": "Blanket Spots"},
	{"idx": 3, "cat": "Spots", "label": "Cloud Rosettes"},
	{"idx": 4, "cat": "Patches", "label": "Tobiano Patches"},
	{"idx": 5, "cat": "Patches", "label": "Overo Splash"},
	{"idx": 6, "cat": "Patches", "label": "Royal Mantle"},
	{"idx": 7, "cat": "Stripes", "label": "Tiger Stripes"},
	{"idx": 8, "cat": "Stripes", "label": "Rib Brindle"},
	{"idx": 9, "cat": "Stripes", "label": "Dragon Chevrons"},
]

const IRIS_STYLE_LABELS: PackedStringArray = [
	"Classic Royal", "Starry", "Cat-Slit", "Blossom", "Mystic Rings", "Retro Cel"
]

const COAT_PRIMARY_SWATCHES: Array[Dictionary] = [
	{"name": "Royal Pearl", "c": Color(0.96, 0.94, 0.91, 1.0)},
	{"name": "Champagne Palomino", "c": Color(0.90, 0.77, 0.50, 1.0)},
	{"name": "Warm Chestnut", "c": Color(0.60, 0.31, 0.17, 1.0)},
	{"name": "Mahogany Bay", "c": Color(0.44, 0.20, 0.14, 1.0)},
	{"name": "Obsidian Knight", "c": Color(0.16, 0.15, 0.20, 1.0)},
	{"name": "Silver Dapple", "c": Color(0.70, 0.73, 0.79, 1.0)},
	{"name": "Sunlit Gold", "c": Color(0.88, 0.64, 0.24, 1.0)},
	{"name": "Crimson Scale", "c": Color(0.68, 0.14, 0.20, 1.0)},
	{"name": "Emerald Jade", "c": Color(0.14, 0.48, 0.36, 1.0)},
	{"name": "Sapphire Sky", "c": Color(0.20, 0.44, 0.78, 1.0)},
	{"name": "Amethyst Mystic", "c": Color(0.44, 0.26, 0.68, 1.0)},
	{"name": "Sakura Blossom", "c": Color(0.94, 0.74, 0.82, 1.0)},
]

const COAT_SECONDARY_SWATCHES: Array[Dictionary] = [
	{"name": "Ivory Cream", "c": Color(0.97, 0.93, 0.85, 1.0)},
	{"name": "Soft Champagne", "c": Color(0.92, 0.82, 0.62, 1.0)},
	{"name": "Honey Gold", "c": Color(0.88, 0.68, 0.32, 1.0)},
	{"name": "Warm Taupe", "c": Color(0.74, 0.64, 0.56, 1.0)},
	{"name": "Rose Mist", "c": Color(0.94, 0.78, 0.82, 1.0)},
	{"name": "Moon Silver", "c": Color(0.84, 0.88, 0.94, 1.0)},
	{"name": "Slate Shadow", "c": Color(0.32, 0.30, 0.38, 1.0)},
	{"name": "Velvet Obsidian", "c": Color(0.15, 0.13, 0.18, 1.0)},
]

const PAW_TIPS_SWATCHES: Array[Dictionary] = [
	{"name": "Snow Socks", "c": Color(0.97, 0.96, 0.94, 1.0)},
	{"name": "Ivory Cream", "c": Color(0.95, 0.90, 0.80, 1.0)},
	{"name": "Champagne Gold", "c": Color(0.90, 0.78, 0.46, 1.0)},
	{"name": "Warm Chestnut", "c": Color(0.56, 0.28, 0.16, 1.0)},
	{"name": "Espresso Bay", "c": Color(0.28, 0.20, 0.18, 1.0)},
	{"name": "Obsidian Boots", "c": Color(0.14, 0.13, 0.18, 1.0)},
	{"name": "Royal Lavender", "c": Color(0.76, 0.68, 0.92, 1.0)},
	{"name": "Storm Cobalt", "c": Color(0.22, 0.34, 0.58, 1.0)},
]

const PATTERN_COLOR_SWATCHES: Array[Dictionary] = [
	{"name": "Snow White", "c": Color(0.98, 0.97, 0.95, 1.0)},
	{"name": "Sovereign Gold", "c": Color(0.95, 0.78, 0.34, 1.0)},
	{"name": "Espresso Ink", "c": Color(0.20, 0.13, 0.11, 1.0)},
	{"name": "Royal Crimson", "c": Color(0.74, 0.14, 0.24, 1.0)},
	{"name": "Celestial Cyan", "c": Color(0.34, 0.82, 0.96, 1.0)},
	{"name": "Amethyst Rune", "c": Color(0.58, 0.34, 0.86, 1.0)},
	{"name": "Emerald Scale", "c": Color(0.18, 0.64, 0.44, 1.0)},
	{"name": "Rose Petal", "c": Color(0.95, 0.56, 0.70, 1.0)},
]

const WING_PALETTE_SWATCHES: Array[Dictionary] = [
	{"name": "Seraph Ivory", "p": Color(0.97, 0.95, 0.93, 1.0), "s": Color(0.86, 0.90, 0.98, 1.0), "t": Color(0.96, 0.82, 0.44, 1.0)},
	{"name": "Solar Phoenix", "p": Color(0.84, 0.24, 0.16, 1.0), "s": Color(0.96, 0.56, 0.20, 1.0), "t": Color(1.0, 0.88, 0.42, 1.0)},
	{"name": "Azure Griffin", "p": Color(0.24, 0.44, 0.76, 1.0), "s": Color(0.58, 0.80, 0.98, 1.0), "t": Color(0.96, 0.94, 0.88, 1.0)},
	{"name": "Emerald Wyrm", "p": Color(0.12, 0.44, 0.34, 1.0), "s": Color(0.30, 0.72, 0.54, 1.0), "t": Color(0.90, 0.78, 0.38, 1.0)},
	{"name": "Crimson Dragon", "p": Color(0.56, 0.10, 0.16, 1.0), "s": Color(0.86, 0.30, 0.22, 1.0), "t": Color(0.98, 0.78, 0.36, 1.0)},
	{"name": "Nightfall Raven", "p": Color(0.16, 0.15, 0.24, 1.0), "s": Color(0.32, 0.26, 0.48, 1.0), "t": Color(0.72, 0.64, 0.94, 1.0)},
	{"name": "Sakura Prism", "p": Color(0.94, 0.70, 0.82, 1.0), "s": Color(0.98, 0.88, 0.94, 1.0), "t": Color(0.98, 0.82, 0.46, 1.0)},
	{"name": "Bronze Eagle", "p": Color(0.56, 0.36, 0.20, 1.0), "s": Color(0.82, 0.64, 0.42, 1.0), "t": Color(0.24, 0.16, 0.12, 1.0)},
]

const MANE_SWATCHES: Array[Dictionary] = [
	{"name": "Sunlit Gold", "root": Color(0.86, 0.62, 0.20, 1.0), "tip": Color(1.0, 0.92, 0.56, 1.0)},
	{"name": "Moon Silver", "root": Color(0.68, 0.74, 0.86, 1.0), "tip": Color(0.98, 0.99, 1.0, 1.0)},
	{"name": "Chestnut Silk", "root": Color(0.38, 0.20, 0.12, 1.0), "tip": Color(0.76, 0.48, 0.26, 1.0)},
	{"name": "Obsidian Velvet", "root": Color(0.12, 0.11, 0.18, 1.0), "tip": Color(0.34, 0.32, 0.52, 1.0)},
	{"name": "Celestial Flame", "root": Color(0.82, 0.22, 0.14, 1.0), "tip": Color(1.0, 0.78, 0.28, 1.0)},
	{"name": "Sakura Ribbon", "root": Color(0.86, 0.42, 0.60, 1.0), "tip": Color(1.0, 0.82, 0.90, 1.0)},
	{"name": "Sapphire Mist", "root": Color(0.18, 0.44, 0.84, 1.0), "tip": Color(0.64, 0.90, 1.0, 1.0)},
	{"name": "Amethyst Aura", "root": Color(0.46, 0.26, 0.76, 1.0), "tip": Color(0.84, 0.70, 1.0, 1.0)},
	{"name": "Jade Breeze", "root": Color(0.14, 0.56, 0.44, 1.0), "tip": Color(0.62, 0.96, 0.80, 1.0)},
	{"name": "Crimson Royal", "root": Color(0.58, 0.10, 0.20, 1.0), "tip": Color(0.96, 0.38, 0.46, 1.0)},
]

const EYE_SWATCHES: Array[Dictionary] = [
	{"name": "Golden Amber", "top": Color(0.56, 0.28, 0.04, 1.0), "bot": Color(0.99, 0.84, 0.24, 1.0)},
	{"name": "Sapphire", "top": Color(0.08, 0.22, 0.62, 1.0), "bot": Color(0.36, 0.78, 0.98, 1.0)},
	{"name": "Emerald", "top": Color(0.06, 0.38, 0.22, 1.0), "bot": Color(0.38, 0.92, 0.58, 1.0)},
	{"name": "Ruby Crimson", "top": Color(0.56, 0.08, 0.16, 1.0), "bot": Color(0.98, 0.42, 0.46, 1.0)},
	{"name": "Amethyst", "top": Color(0.30, 0.12, 0.58, 1.0), "bot": Color(0.76, 0.54, 0.98, 1.0)},
	{"name": "Royal Brown", "top": Color(0.28, 0.14, 0.09, 1.0), "bot": Color(0.84, 0.56, 0.26, 1.0)},
	{"name": "Aqua Teal", "top": Color(0.05, 0.36, 0.44, 1.0), "bot": Color(0.42, 0.95, 0.92, 1.0)},
	{"name": "Rose Quartz", "top": Color(0.68, 0.16, 0.40, 1.0), "bot": Color(1.0, 0.66, 0.82, 1.0)},
]

const ACCENT_SWATCHES: Array[Dictionary] = [
	{"name": "Burnished Gold", "p": Color(0.32, 0.26, 0.22, 1.0), "s": Color(0.96, 0.82, 0.42, 1.0)},
	{"name": "Ivory Pearl", "p": Color(0.28, 0.24, 0.26, 1.0), "s": Color(0.97, 0.94, 0.86, 1.0)},
	{"name": "Obsidian Horn", "p": Color(0.14, 0.13, 0.17, 1.0), "s": Color(0.22, 0.20, 0.28, 1.0)},
	{"name": "Celestial Crystal", "p": Color(0.46, 0.58, 0.72, 1.0), "s": Color(0.74, 0.92, 1.0, 1.0)},
	{"name": "Ruby Ember", "p": Color(0.24, 0.14, 0.16, 1.0), "s": Color(0.92, 0.34, 0.36, 1.0)},
	{"name": "Jade Antler", "p": Color(0.20, 0.28, 0.24, 1.0), "s": Color(0.42, 0.88, 0.68, 1.0)},
]

const TACK_SINGLE_SWATCHES: Array[Dictionary] = [
	{"name": "Royal Crimson", "c": Color(0.56, 0.12, 0.22, 1.0)},
	{"name": "Rose Silk", "c": Color(0.92, 0.58, 0.70, 1.0)},
	{"name": "Sovereign Ivory", "c": Color(0.95, 0.92, 0.87, 1.0)},
	{"name": "Saddle Leather", "c": Color(0.42, 0.24, 0.14, 1.0)},
	{"name": "Sapphire Guard", "c": Color(0.16, 0.34, 0.68, 1.0)},
	{"name": "Emerald Ranger", "c": Color(0.14, 0.44, 0.34, 1.0)},
	{"name": "Amethyst Gala", "c": Color(0.38, 0.18, 0.58, 1.0)},
	{"name": "Obsidian Velvet", "c": Color(0.15, 0.12, 0.18, 1.0)},
	{"name": "Sovereign Gold", "c": Color(0.95, 0.78, 0.36, 1.0)},
	{"name": "Sterling Silver", "c": Color(0.82, 0.86, 0.92, 1.0)},
]

const TACK_PRESETS: Array[Dictionary] = [
	{"name": "Royal Crimson & Gold", "p": Color(0.56, 0.12, 0.22, 1.0), "s": Color(0.20, 0.10, 0.18, 1.0), "t": Color(0.95, 0.78, 0.36, 1.0)},
	{"name": "Ivory Sovereign", "p": Color(0.94, 0.91, 0.86, 1.0), "s": Color(0.72, 0.18, 0.30, 1.0), "t": Color(0.96, 0.80, 0.38, 1.0)},
	{"name": "Emerald Ranger", "p": Color(0.14, 0.44, 0.34, 1.0), "s": Color(0.12, 0.22, 0.18, 1.0), "t": Color(0.94, 0.80, 0.42, 1.0)},
	{"name": "Sapphire Sky-Guard", "p": Color(0.16, 0.34, 0.68, 1.0), "s": Color(0.12, 0.18, 0.36, 1.0), "t": Color(0.92, 0.86, 0.68, 1.0)},
	{"name": "Obsidian & Rose Gold", "p": Color(0.15, 0.12, 0.18, 1.0), "s": Color(0.46, 0.14, 0.28, 1.0), "t": Color(0.94, 0.68, 0.62, 1.0)},
	{"name": "Classic Saddle Leather", "p": Color(0.42, 0.24, 0.14, 1.0), "s": Color(0.62, 0.16, 0.24, 1.0), "t": Color(0.92, 0.76, 0.38, 1.0)},
	{"name": "Amethyst Gala", "p": Color(0.38, 0.18, 0.58, 1.0), "s": Color(0.18, 0.10, 0.28, 1.0), "t": Color(0.94, 0.84, 0.48, 1.0)},
	{"name": "Sakura Parade", "p": Color(0.88, 0.44, 0.60, 1.0), "s": Color(0.96, 0.88, 0.92, 1.0), "t": Color(0.96, 0.80, 0.40, 1.0)},
]

@onready var _world_env: WorldEnvironment = %WorldEnvironment
@onready var _key_light: DirectionalLight3D = %KeyLight
@onready var _camera: Camera3D = %Camera3D
@onready var _stage_anchor: Node3D = %MountStageAnchor
@onready var _root_control: Control = %RootControl

var _mount_char: Node3D = null
var _mounts_profile: Resource = null
var _princess_profile: PrincessProfile = null
var _active_mount_data: Resource = null
var _active_mount_id: StringName = &"mount_horse"
var _active_config: Dictionary = {}

# V2 Hierarchy State
var _active_tab: int = 0 # 0 = Mount, 1 = Accessories, 2 = Armory [Soon]
var _mount_sec: int = 0 # 0 = Roster & Stats, 1 = Coat & Wings, 2 = Mane & Eyes
var _active_domain: int = 0 # 0 = GROUND (Terrestrial), 1 = SKY (Flying)
var _active_coat_channel: int = 0 # 0..5: body_primary, body_secondary, muzzle_color, paw_tips_color, body_trim, pattern_color
var _active_accessory_slot: int = 0 # 0..3 into ACCESSORY_SLOTS_META
var _active_tack_channel: int = 0 # 0 = tack_primary, 1 = tack_secondary, 2 = tack_trim
var _active_gait: int = 0
var _active_cam_preset: String = "full"
var _preview_rider: bool = false
var _ui_hidden: bool = false

# 20-Step Undo & Unsaved Dirty Guard
var _undo_stack: Array[Dictionary] = []
var _is_dirty: bool = false
var _pending_leave_scene: String = ""
var _unsaved_modal: Control = null

var _font_serif: Font = null
var _font_sans: Font = null
var _art_cache: Dictionary = {}

# Top-Left Unified Nav + Left Frosted-Glass Card
var _top_nav_bar: Control = null
var _left_card: PanelContainer = null
var _tab_buttons: Array[Button] = []
var _mount_sec_row: HBoxContainer = null
var _mount_sec_btns: Array[Button] = []
var _content_scroll: ScrollContainer = null
var _content_vb: VBoxContainer = null

# Sticky Footer & Popovers
var _undo_btn: Button = null
var _rand_btn: Button = null
var _reset_btn: Button = null
var _save_btn: Button = null
var _rand_popover: PanelContainer = null
var _gait_popover: PanelContainer = null
var _mood_popover: PanelContainer = null

# Quiet 1-Row Top-Right Stage Bar & Nameplate
var _stage_bar_panel: PanelContainer = null
var _cam_preset_btns: Dictionary = {}
var _gait_dropdown_btn: Button = null
var _gait_popover_btns: Array[Button] = []
var _rider_stage_btn: Button = null
var _mood_dropdown_btn: Button = null
var _studio_toggle_btn: Button = null
var _fps_pill: PanelContainer = null
var _fps_label: Label = null
var _show_fps_badge: bool = false
var _nameplate_panel: PanelContainer = null
var _nameplate_title: Label = null
var _nameplate_sub: Label = null
var _unhide_btn: Button = null
var _toast_panel: PanelContainer = null
var _toast_label: Label = null

# Unified 3-Tab Right-Side Studio Drawer (1:1 Parity with Royal Persona)
var _studio_drawer: PanelContainer = null
var _studio_tab: int = 0
var _studio_tab_btns: Array[Button] = []
var _studio_lighting_box: VBoxContainer = null
var _studio_wind_cloth_box: VBoxContainer = null
var _studio_graphics_box: VBoxContainer = null
var _studio_settings_panel: RoyalSettingsPanel = null
var _gfx_quality_btns: Array[Button] = []
var _gfx_shadows_cb: CheckBox = null
var _gfx_fps_cb: CheckBox = null

# Wind & Rider Cloth Presets State
var _wind_strength_sl: HSlider = null
var _wind_horiz_sl: HSlider = null
var _wind_vert_sl: HSlider = null
var _wind_strength_lbl: Label = null
var _wind_horiz_lbl: Label = null
var _wind_vert_lbl: Label = null
var _wind_strength_val: float = 0.0
var _wind_horiz_val: float = 0.0
var _wind_vert_val: float = 0.0
var _wind_preset_btns: Array[Button] = []
var _rider_cloth_preset_btns: Dictionary = {}
var _rider_cloth_desc_lbl: Label = null
var _active_rider_cloth_preset: String = "royal_couture"

# Dynamic Content Controls
var _sliders: Dictionary = {}
var _slider_labels: Dictionary = {}
var _pickers: Dictionary = {}
var _picker_core_styles: Dictionary = {}
var _card_overlays: Dictionary = {}
var _iris_style_btns: Array[Button] = []
var _surface_tex_btns: Dictionary = {}
var _wing_surface_tex_btns: Dictionary = {}
var _pattern_btns: Dictionary = {}
var _wing_pattern_toggle_btn: Button = null

# Atmosphere Stage & Cinematography (1:1 RoyalStageBackdrop Parity)
var _stage_backdrop: RoyalStageBackdrop = null
var _atmo_preset_btns: Dictionary = {}
var _quick_mood_btns: Dictionary = {}
var _atmo_sliders: Dictionary = {}
var _atmo_slider_lbls: Dictionary = {}
var _atmo_sun_dots_row: HBoxContainer = null
var _atmo_shade_dots_row: HBoxContainer = null
var _atmo_preset_id: String = "royal_rose_garden"
var _atmo_is_twilight: bool = false
var _atmo_sun_yaw: float = 68.0
var _atmo_sun_pitch: float = 28.0
var _atmo_rim: float = 0.68
var _atmo_shade: float = 0.92
var _atmo_bloom: float = 0.28
var _atmo_dapple: float = 0.38
var _atmo_sun_color: Color = Color(1.0, 0.95, 0.86, 1.0)
var _atmo_shadow_color: Color = Color(0.76, 0.60, 0.62, 1.0)
var _atmo_rim_color: Color = Color(1.0, 0.92, 0.82, 1.0)
var _atmo_ambient_color: Color = Color(0.96, 0.90, 0.90, 1.0)
var _atmo_ambient_energy: float = 0.09
var _atmo_key_energy: float = 0.96
var _atmo_wall_color: Color = Color(0.32, 0.58, 0.90, 1.0)
var _atmo_hemi_sky: Color = Color(0.32, 0.58, 0.90, 1.0)
var _atmo_hemi_ground: Color = Color(0.90, 0.85, 0.78, 1.0)

# Turntable / Orbit / Pan / AABB Camera State
var _is_orbiting: bool = false
var _is_panning: bool = false
var _manual_orbited: bool = false
var _manual_panned: bool = false
var _turntable_yaw_deg: float = 148.0
var _turntable_yaw_target: float = 148.0
var _cam_pitch_deg: float = 8.0
var _cam_pitch_target: float = 8.0
var _cam_dist: float = 5.4
var _cam_dist_target: float = 5.4
var _focus_y: float = 1.15
var _focus_y_target: float = 1.15
var _h_offset_target: float = -0.52

var _smoothed_fps: float = 60.0
var _suppress_callbacks: bool = false
var _ui_ready: bool = false
var _toast_timer: float = 0.0


func _ready() -> void:
	var loader: RoyalLoadingScreen = RoyalLoadingScreen.get_active(get_tree())
	if loader != null:
		loader.begin_scene_build(self)
		loader.set_stage("Preparing royal stables...", 0.25, 0.36)
	_load_fonts()
	_setup_environment()
	_load_profiles()
	if loader != null:
		loader.set_stage("Preparing steed stage...", 0.36, 0.50)
		if loader.should_yield():
			await loader.yield_frame()
	_spawn_mount_character()
	if loader != null:
		loader.set_stage("Setting atmosphere backdrop...", 0.50, 0.60)
		if loader.should_yield():
			await loader.yield_frame()
	_setup_atmosphere_stage()
	if loader != null:
		loader.set_stage("Building stables interface...", 0.60, 0.72)
		if loader.should_yield():
			await loader.yield_frame()
	_build_shell_ui()
	if loader != null:
		loader.set_stage("Summoning companion mount...", 0.72, 0.88)
		if loader.should_yield():
			await loader.yield_frame()

	var req_domain: int = CastleNav.consume_mounts_domain()
	var initial_domain: int = req_domain if req_domain >= 0 else 0
	var fallback_id: StringName = &"mount_pegasus" if initial_domain == 1 else &"mount_horse"
	var initial_id: StringName = fallback_id
	if _mounts_profile != null:
		var eq_key: String = "equipped_flying_mount_id" if initial_domain == 1 else "equipped_ground_mount_id"
		var raw_eq: Variant = _mounts_profile.get(eq_key)
		if raw_eq != null:
			var eq_sn: StringName = StringName(str(raw_eq).strip_edges())
			if not eq_sn.is_empty():
				initial_id = eq_sn
	var sm_init: Node = get_node_or_null("/root/SaveManager")
	if sm_init != null and sm_init.has_method("is_standard_mode") and bool(sm_init.call("is_standard_mode")):
		var is_owned: bool = sm_init.has_method("is_mount_owned") and bool(sm_init.call("is_mount_owned", initial_id))
		if not is_owned:
			var owned_raw: Variant = sm_init.call("get_owned_mounts") if sm_init.has_method("get_owned_mounts") else []
			var domain_pool: PackedStringArray = SaveManager.FLYING_MOUNT_IDS_ALL if initial_domain == 1 else SaveManager.GROUND_MOUNT_IDS_ALL
			if owned_raw is Array:
				for item: Variant in owned_raw as Array:
					var sid: String = String(item)
					if domain_pool.has(sid):
						initial_id = StringName(sid)
						break
	_active_domain = initial_domain
	select_mount_by_id(initial_id)
	if loader != null:
		loader.set_stage("Framing stables camera...", 0.88, 0.96)
		if loader.should_yield():
			await loader.yield_frame()

	var initial_atmo: String = "royal_rose_garden"
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null:
		var active_id: String = str(sm.get("active_atmosphere_id")).strip_edges()
		if not active_id.is_empty():
			initial_atmo = active_id
	apply_atmosphere_preset(initial_atmo)

	select_tab(0)
	snap_camera_immediate()
	_undo_stack.clear()
	_mark_dirty(false)
	_refresh_undo_button()
	_ui_ready = true
	if loader != null:
		loader.finish_scene_build()
	if OS.get_cmdline_user_args().has("--quit"):
		call_deferred("_on_quit_cli")


func _on_quit_cli() -> void:
	get_tree().quit(0)


func _setup_environment() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("apply_anime_environment"):
		gm.call("apply_anime_environment", _world_env)
	else:
		var env: Environment = Environment.new()
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		_world_env.environment = env
	if _world_env.environment != null:
		_world_env.environment.background_mode = Environment.BG_COLOR
		_world_env.environment.background_color = Color(0.15, 0.09, 0.17, 1.0)
		_world_env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_world_env.environment.ambient_light_color = Color(0.98, 0.92, 0.90, 1.0)
		_world_env.environment.ambient_light_energy = 0.13
		_world_env.environment.tonemap_exposure = 0.95
	if _key_light != null:
		_key_light.rotation_degrees = Vector3(-22.0, 28.0, 0.0)
		_key_light.light_energy = 0.88
		_key_light.light_color = Color(1.0, 0.97, 0.93, 1.0)
		_key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_key_light.shadow_bias = 0.04
		_key_light.shadow_normal_bias = 1.4
		_key_light.shadow_blur = 1.2


func _load_profiles() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.has_method("load_mounts_profile"):
			_mounts_profile = sm.call("load_mounts_profile") as Resource
		elif sm.get("current_mounts_profile") != null:
			_mounts_profile = sm.get("current_mounts_profile") as Resource
		if sm.has_method("load_profile"):
			_princess_profile = sm.call("load_profile") as PrincessProfile
		elif sm.get("current_profile") != null:
			_princess_profile = sm.get("current_profile") as PrincessProfile
	if _princess_profile == null:
		_princess_profile = PrincessProfile.new()


func _spawn_mount_character() -> void:
	if ResourceLoader.exists(MOUNT_CHAR_SCENE_PATH):
		var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
		if packed != null:
			_mount_char = packed.instantiate() as Node3D
			_stage_anchor.add_child(_mount_char)
	_stage_anchor.rotation_degrees = Vector3(0.0, _turntable_yaw_deg, 0.0)


func _load_fonts() -> void:
	if ResourceLoader.exists(FONT_SERIF_PATH):
		_font_serif = ResourceLoader.load(FONT_SERIF_PATH) as Font
	if ResourceLoader.exists(FONT_SANS_PATH):
		_font_sans = ResourceLoader.load(FONT_SANS_PATH) as Font


func _card_tex(fname: String) -> Texture2D:
	var key: String = "card:" + fname
	if _art_cache.has(key):
		return _art_cache[key] as Texture2D
	var path: String = UI_CARDS_DIR.path_join(fname)
	var tex: Texture2D = ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null
	if tex != null:
		_art_cache[key] = tex
	return tex


static func _colors_close(a: Color, b: Color, eps: float = 0.032) -> bool:
	return absf(a.r - b.r) <= eps and absf(a.g - b.g) <= eps and absf(a.b - b.b) <= eps


func _process(delta: float) -> void:
	if not _ui_ready:
		return
	if delta > 0.0005:
		_smoothed_fps = lerpf(_smoothed_fps, clampf(1.0 / delta, 1.0, 240.0), 0.18)
	if _fps_label != null and _show_fps_badge:
		_fps_label.text = "%d FPS" % int(roundf(_smoothed_fps))

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_panel != null:
			if _toast_timer <= 0.0:
				_toast_panel.visible = false
				_toast_panel.modulate.a = 1.0
			elif _toast_timer < 0.40:
				_toast_panel.modulate.a = clampf(_toast_timer / 0.40, 0.0, 1.0)
			else:
				_toast_panel.modulate.a = 1.0

	if _camera != null:
		var t: float = minf(1.0, delta * 12.0)
		_cam_dist = lerpf(_cam_dist, _cam_dist_target, t)
		_focus_y = lerpf(_focus_y, _focus_y_target, t)
		_cam_pitch_deg = lerpf(_cam_pitch_deg, _cam_pitch_target, t)
		if not _is_orbiting:
			_turntable_yaw_deg = lerpf(_turntable_yaw_deg, _turntable_yaw_target, minf(1.0, delta * 8.0))
			if _stage_anchor != null:
				_stage_anchor.rotation_degrees.y = _turntable_yaw_deg
		_update_h_offset()
		_camera.h_offset = lerpf(_camera.h_offset, _h_offset_target, t)
		_apply_camera_transform()


func _apply_camera_transform() -> void:
	if _camera == null:
		return
	var pitch_rad: float = deg_to_rad(_cam_pitch_deg)
	var horiz: float = _cam_dist * cos(pitch_rad)
	var vert: float = _cam_dist * sin(pitch_rad)
	_camera.look_at_from_position(Vector3(0.0, _focus_y + vert, horiz), Vector3(0.0, _focus_y, 0.0), Vector3.UP)
	if _stage_backdrop != null:
		var face_excl: Vector4 = Vector4(0.0, -99.0, 0.0, 0.0)
		if _mount_char != null and _mount_char.has_method("get_rider_face_exclusion_sphere"):
			face_excl = _mount_char.call("get_rider_face_exclusion_sphere") as Vector4
		_stage_backdrop.update_camera_framing(_camera, _cam_dist, _focus_y, _turntable_yaw_deg, face_excl)


func _update_h_offset() -> void:
	if _ui_hidden:
		_h_offset_target = 0.0
		if _nameplate_panel != null:
			_nameplate_panel.anchor_left = 0.5
			_nameplate_panel.anchor_right = 0.5
		if _toast_panel != null:
			_toast_panel.anchor_left = 0.5
			_toast_panel.anchor_right = 0.5
		return
	var right_drawer_open: bool = (_studio_drawer != null and _studio_drawer.visible)
	var fov_rad: float = deg_to_rad(_camera.fov if _camera != null else 30.0)
	var half_h: float = _cam_dist * tan(fov_rad * 0.5)
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = vp_sz.x / maxf(vp_sz.y, 1.0)
	if right_drawer_open:
		_h_offset_target = -0.11 * half_h * aspect
		if _nameplate_panel != null:
			_nameplate_panel.anchor_left = 0.555
			_nameplate_panel.anchor_right = 0.555
		if _toast_panel != null:
			_toast_panel.anchor_left = 0.555
			_toast_panel.anchor_right = 0.555
	else:
		_h_offset_target = -0.32 * half_h * aspect
		if _nameplate_panel != null:
			_nameplate_panel.anchor_left = 0.667
			_nameplate_panel.anchor_right = 0.667
		if _toast_panel != null:
			_toast_panel.anchor_left = 0.667
			_toast_panel.anchor_right = 0.667


func _close_popovers() -> bool:
	var closed: bool = false
	if _studio_settings_panel != null and _studio_settings_panel.has_open_dropdown():
		_studio_settings_panel.close_dropdown()
		closed = true
	for pop: PanelContainer in [_rand_popover, _gait_popover, _mood_popover]:
		if pop != null and pop.visible:
			pop.visible = false
			closed = true
	return closed


func _unhandled_input(event: InputEvent) -> void:
	if not _ui_ready:
		return
	if _unsaved_modal != null and _unsaved_modal.visible:
		if event.is_action_pressed("ui_cancel"):
			_unsaved_modal.visible = false
			get_viewport().set_input_as_handled()
		return

	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_Z and ke.ctrl_pressed:
				undo_last_change()
				get_viewport().set_input_as_handled()
				return
			if ke.keycode == KEY_ESCAPE:
				if _ui_hidden:
					_set_ui_hidden(false)
				elif _close_popovers():
					pass
				elif _studio_drawer != null and _studio_drawer.visible:
					set_studio_drawer_open(false)
				else:
					_on_back_requested()
				get_viewport().set_input_as_handled()
				return
			if not ke.ctrl_pressed and not ke.alt_pressed:
				if ke.keycode == KEY_F8 and _stage_backdrop != null:
					var mode_lbl: String = _stage_backdrop.cycle_backdrop_mode()
					_apply_camera_transform()
					_set_toast("Backdrop (F8): %s" % mode_lbl)
					get_viewport().set_input_as_handled()
					return
				if ke.keycode == KEY_Q:
					select_tab((_active_tab + 2) % 3)
					get_viewport().set_input_as_handled()
					return
				if ke.keycode == KEY_E:
					select_tab((_active_tab + 1) % 3)
					get_viewport().set_input_as_handled()
					return
	elif event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_B:
				if _ui_hidden:
					_set_ui_hidden(false)
				elif _close_popovers():
					pass
				elif _studio_drawer != null and _studio_drawer.visible:
					set_studio_drawer_open(false)
				else:
					_on_back_requested()
				get_viewport().set_input_as_handled()
				return
			if jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
				select_tab((_active_tab + 2) % 3)
				get_viewport().set_input_as_handled()
				return
			if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				select_tab((_active_tab + 1) % 3)
				get_viewport().set_input_as_handled()
				return

	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var left_edge: float = 0.0 if _ui_hidden else vp_sz.x * 0.345
	var right_edge: float = (vp_sz.x - 462.0) if (not _ui_hidden and _studio_drawer != null and _studio_drawer.visible) else vp_sz.x

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		var on_stage: bool = (mb.position.x >= left_edge and mb.position.x <= right_edge)
		if mb.pressed and on_stage:
			_close_popovers()
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_orbiting = mb.pressed and on_stage
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_is_panning = mb.pressed and on_stage
		elif mb.pressed and on_stage and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_dist_target = clampf(_cam_dist_target * 0.88, 0.75, 26.0)
		elif mb.pressed and on_stage and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_dist_target = clampf(_cam_dist_target / 0.88, 0.75, 26.0)
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _is_orbiting:
			_manual_orbited = true
			_turntable_yaw_deg += mm.relative.x * 0.55
			_turntable_yaw_target = _turntable_yaw_deg
			_cam_pitch_target = clampf(_cam_pitch_target + mm.relative.y * 0.22, -14.0, 32.0)
			if _stage_anchor != null:
				_stage_anchor.rotation_degrees.y = _turntable_yaw_deg
		elif _is_panning:
			_manual_panned = true
			var pan_scale: float = clampf(_cam_dist * 0.0014, 0.0010, 0.0080)
			_focus_y_target = clampf(_focus_y_target + mm.relative.y * pan_scale, 0.20, 3.20)


func _get_mount_aabb() -> AABB:
	if _mount_char != null and _mount_char.has_method("get_visual_aabb"):
		var aabb: AABB = _mount_char.call("get_visual_aabb") as AABB
		if aabb.size.length() > 0.1:
			return aabb
	return AABB(Vector3(-0.8, 0.0, -1.2), Vector3(1.6, 2.0, 2.4))


func _get_head_focus() -> Vector3:
	if _mount_char != null and _mount_char.has_method("get_head_focus_local"):
		return _mount_char.call("get_head_focus_local") as Vector3
	var aabb: AABB = _get_mount_aabb()
	return Vector3(0.0, aabb.position.y + aabb.size.y * 0.78, aabb.size.z * 0.28)


func set_camera_preset(preset: String) -> void:
	_manual_panned = false
	var aabb: AABB = _get_mount_aabb()
	var fov_rad: float = deg_to_rad(_camera.fov if _camera != null else 30.0)
	var span_y: float = maxf(aabb.size.y, 1.2)
	var span_xz: float = maxf(aabb.size.x * 0.76, aabb.size.z * 0.66)
	var d_full: float = maxf((span_y * 1.22) / (2.0 * tan(fov_rad * 0.5)), (span_xz * 0.72) / (2.0 * tan(fov_rad * 0.5)))
	var has_wings: bool = bool(_active_mount_data.get("has_wings")) if _active_mount_data != null else false
	var wingspan: float = float(_active_mount_data.get("wingspan_m")) if _active_mount_data != null else 0.0

	match preset:
		"full":
			_active_cam_preset = "full"
			_focus_y_target = aabb.position.y + aabb.size.y * 0.50
			_cam_dist_target = clampf(d_full, 3.6, 7.6)
			_cam_pitch_target = 8.0
			if not _manual_orbited:
				_turntable_yaw_target = 148.0
		"saddle":
			_active_cam_preset = "saddle"
			var saddle_y: float = aabb.position.y + clampf(aabb.size.y * (0.58 if _preview_rider else 0.55), 0.92, 1.52)
			_focus_y_target = saddle_y
			_cam_dist_target = clampf(d_full * (0.84 if _preview_rider else 0.74), 3.10, 5.60)
			_cam_pitch_target = 9.0
			if not _manual_orbited:
				_turntable_yaw_target = 138.0
		"head":
			_active_cam_preset = "head"
			var hf: Vector3 = _get_head_focus()
			_focus_y_target = hf.y - 0.08
			_cam_dist_target = clampf(aabb.size.y * 1.35, 2.35, 3.85)
			_cam_pitch_target = 4.0
			if not _manual_orbited:
				_turntable_yaw_target = 152.0
		"wingspan":
			_active_cam_preset = "wingspan"
			_focus_y_target = aabb.position.y + aabb.size.y * 0.52
			var vp_sz: Vector2 = get_viewport().get_visible_rect().size
			var aspect: float = vp_sz.x / maxf(vp_sz.y, 1.0)
			var ws_span: float = maxf(wingspan, maxf(span_xz, 2.8))
			var clear_half_w_per_m: float = 0.56 * tan(fov_rad * 0.5) * aspect
			var d_ws_h: float = (ws_span * 0.58) / maxf(clear_half_w_per_m, 0.05)
			var d_ws_v: float = (span_y * 1.24) / (2.0 * tan(fov_rad * 0.5))
			_cam_dist_target = clampf(maxf(d_ws_h, d_ws_v), 5.2, 24.0)
			_cam_pitch_target = 16.0 if has_wings else 10.0
			if not _manual_orbited:
				_turntable_yaw_target = 150.0 if has_wings else 135.0
		"free":
			_set_toast("Scroll wheel to zoom (0.75m..26.0m), L-Drag Orbit, R-Drag Pan")
	_refresh_stage_cam_pills()
	_update_h_offset()


func _refresh_stage_cam_pills() -> void:
	for k: Variant in _cam_preset_btns.keys():
		var ks: String = String(k)
		var btn: Button = _cam_preset_btns[ks] as Button
		if is_instance_valid(btn):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(btn, ks == _active_cam_preset, _font_sans, 12, ks != _active_cam_preset)


func snap_camera_immediate() -> void:
	_cam_dist = _cam_dist_target
	_focus_y = _focus_y_target
	_cam_pitch_deg = _cam_pitch_target
	_turntable_yaw_deg = _turntable_yaw_target
	if _stage_anchor != null:
		_stage_anchor.rotation_degrees.y = _turntable_yaw_deg
	_update_h_offset()
	if _camera != null:
		_camera.h_offset = _h_offset_target
	_apply_camera_transform()


func set_turntable_yaw(deg: float) -> void:
	_turntable_yaw_deg = deg
	_turntable_yaw_target = deg
	if _stage_anchor != null:
		_stage_anchor.rotation_degrees.y = deg


func get_mount_character() -> Node3D:
	return _mount_char


# =============================================================================
# Undo History, Dirty Tracking & Unified Navigation
# =============================================================================
func _push_undo_snapshot() -> void:
	if _suppress_callbacks or not _ui_ready:
		return
	var snap: Dictionary = {
		"mount_id": _active_mount_id,
		"domain": _active_domain,
		"config": _active_config.duplicate(true),
	}
	_undo_stack.append(snap)
	while _undo_stack.size() > MAX_UNDO_STEPS:
		_undo_stack.remove_at(0)
	_refresh_undo_button()


func _is_mount_owned_now(mount_id: StringName) -> bool:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("is_mount_owned"):
		return bool(sm.call("is_mount_owned", mount_id))
	return true


func _mark_dirty(dirty: bool) -> void:
	if _suppress_callbacks and dirty:
		return
	_is_dirty = dirty
	if _save_btn != null:
		if not _is_mount_owned_now(_active_mount_id):
			_save_btn.text = "Locked"
		else:
			_save_btn.text = "Equip & Save •" if _is_dirty else "Equip & Save"


func _refresh_undo_button() -> void:
	if _undo_btn == null:
		return
	var has_steps: bool = not _undo_stack.is_empty()
	_undo_btn.disabled = not has_steps
	_undo_btn.modulate.a = 1.0 if has_steps else 0.46
	_undo_btn.tooltip_text = ("Undo last change (%d step%s) — Ctrl+Z" % [_undo_stack.size(), "" if _undo_stack.size() == 1 else "s"]) if has_steps else "Nothing to undo (Ctrl+Z)"


func undo_last_change() -> void:
	if _undo_stack.is_empty():
		_set_toast("Nothing to undo.")
		return
	var snap: Dictionary = _undo_stack.pop_back()
	var prev_id: StringName = snap["mount_id"] as StringName
	var prev_cfg: Dictionary = (snap["config"] as Dictionary).duplicate(true)
	if prev_id != _active_mount_id:
		var prev_ready: bool = _ui_ready
		_ui_ready = false
		select_mount_by_id(prev_id)
		_ui_ready = prev_ready
	_active_config = prev_cfg
	_commit_config_change(false)
	_populate_active_content()
	_sync_ui_from_config()
	_refresh_undo_button()
	_mark_dirty(not _undo_stack.is_empty())
	_set_toast("Undid last change (%d remaining)" % _undo_stack.size())


func _request_leave_to(scene_path: String) -> void:
	_close_popovers()
	if _is_dirty and _unsaved_modal != null:
		_pending_leave_scene = scene_path
		_unsaved_modal.visible = true
		return
	RoyalLoadingScreen.change_to(get_tree(), scene_path)


func _on_back_requested() -> void:
	_request_leave_to(MAIN_MENU_SCENE)


func _on_switch_to_persona_requested() -> void:
	_request_leave_to(CHARACTER_CREATOR_SCENE)


# =============================================================================
# Mount Roster, Domain & Config Management
# =============================================================================
func _get_mounts_for_domain(domain_idx: int) -> Array[Resource]:
	var out: Array[Resource] = []
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb != null and wdb.has_method("get_mounts_by_domain"):
		var arr: Variant = wdb.call("get_mounts_by_domain", domain_idx)
		if arr is Array:
			for item: Variant in arr as Array:
				if item is Resource:
					out.append(item as Resource)
	return out


func _get_mount_data(mount_id: StringName) -> Resource:
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb != null and wdb.has_method("get_mount"):
		var res: Variant = wdb.call("get_mount", mount_id)
		if res is Resource:
			return res as Resource
	return null


func _default_config_for(md: Resource) -> Dictionary:
	var base: Dictionary = {
		"body_primary": Color(0.94, 0.90, 0.84, 1.0),
		"body_secondary": Color(0.97, 0.94, 0.88, 1.0),
		"body_trim": Color(0.88, 0.72, 0.36, 1.0),
		"muzzle_color": Color(0.94, 0.88, 0.82, 1.0),
		"paw_tips_color": Color(0.28, 0.20, 0.18, 1.0),
		"fur_collar_color": Color(0.96, 0.92, 0.86, 1.0),
		"surface_texture": 1,
		"wing_surface_texture": -1,
		"texture_relief": 0.68,
		"pattern_style": 0,
		"pattern_color": Color(0.98, 0.97, 0.95, 1.0),
		"pattern_intensity": 0.0,
		"pattern_scale": 1.0,
		"wing_pattern_enabled": true,
		"stocking_height": 0.35,
		"mane_root": Color(0.86, 0.62, 0.20, 1.0),
		"mane_tip": Color(1.0, 0.92, 0.56, 1.0),
		"wing_primary": Color(0.96, 0.94, 0.92, 1.0),
		"wing_secondary": Color(0.86, 0.90, 0.98, 1.0),
		"wing_tips": Color(0.96, 0.82, 0.44, 1.0),
		"eye_top": Color(0.56, 0.28, 0.04, 1.0),
		"eye_bottom": Color(0.99, 0.84, 0.24, 1.0),
		"iris_style": 0,
		"accent_primary": Color(0.28, 0.24, 0.22, 1.0),
		"accent_secondary": Color(0.96, 0.82, 0.42, 1.0),
		"show_tack": true,
		"tack_primary": Color(0.56, 0.12, 0.22, 1.0),
		"tack_secondary": Color(0.20, 0.10, 0.18, 1.0),
		"tack_trim": Color(0.95, 0.78, 0.36, 1.0),
	}
	if md != null and md.get("default_config") is Dictionary:
		var defs: Dictionary = md.get("default_config") as Dictionary
		for k: Variant in defs.keys():
			base[k] = defs[k]
	return base


func _cfg_color(key: String, fallback: Color = Color.WHITE) -> Color:
	var v: Variant = _active_config.get(key, fallback)
	if v is Color:
		return v as Color
	if v is String:
		return Color.from_string(v as String, fallback)
	return fallback


func select_domain(domain_idx: int) -> void:
	_close_popovers()
	_active_domain = clampi(domain_idx, 0, 1)
	_refresh_gait_ui()
	var list: Array[Resource] = _get_mounts_for_domain(_active_domain)
	if not list.is_empty():
		var target_id: StringName = list[0].get("id") as StringName
		if _mounts_profile != null:
			var eq_key: String = "equipped_ground_mount_id" if _active_domain == 0 else "equipped_flying_mount_id"
			var eq_val: Variant = _mounts_profile.get(eq_key)
			if eq_val is StringName and _get_mount_data(eq_val as StringName) != null:
				var eq_md: Resource = _get_mount_data(eq_val as StringName)
				if int(eq_md.get("domain")) == _active_domain:
					target_id = eq_val as StringName
		select_mount_by_id(target_id)
	else:
		_populate_active_content()


func select_mount_by_id(mount_id: StringName) -> void:
	var md: Resource = _get_mount_data(mount_id)
	if md == null:
		var list: Array[Resource] = _get_mounts_for_domain(_active_domain)
		if not list.is_empty():
			md = list[0]
			mount_id = md.get("id") as StringName
	if md == null:
		return

	if _ui_ready and mount_id != _active_mount_id:
		_push_undo_snapshot()
		if _is_mount_owned_now(mount_id):
			_mark_dirty(true)

	_active_mount_id = mount_id
	_active_mount_data = md
	_active_domain = int(md.get("domain"))

	var defaults: Dictionary = _default_config_for(md)
	if _mounts_profile != null and _mounts_profile.has_method("get_mount_config"):
		var stored: Variant = _mounts_profile.call("get_mount_config", mount_id, defaults)
		if stored is Dictionary:
			_active_config = (stored as Dictionary).duplicate(true)
		else:
			_active_config = defaults.duplicate(true)
	else:
		_active_config = defaults.duplicate(true)

	for k: Variant in defaults.keys():
		if not _active_config.has(k):
			_active_config[k] = defaults[k]

	if _mount_char != null and _mount_char.has_method("load_mount"):
		_mount_char.call("load_mount", md, _active_config)
		if _mount_char.has_method("set_gait_mode"):
			_mount_char.call("set_gait_mode", _active_gait)
		if _mount_char.has_method("set_rider_visible"):
			_mount_char.call("set_rider_visible", _preview_rider, _princess_profile)
		if _mount_char.has_method("set_wind_vector"):
			_mount_char.call("set_wind_vector", _wind_strength_val, _wind_horiz_val, _wind_vert_val)

	_apply_atmosphere_state()
	_update_nameplate()
	_refresh_gait_ui()
	_populate_active_content()
	_sync_ui_from_config()
	_mark_dirty(_is_dirty)
	_manual_orbited = false
	_auto_frame_for_current_view()


func _commit_config_change(mark_as_dirty: bool = true) -> void:
	if mark_as_dirty and _ui_ready:
		_mark_dirty(true)
	if _mounts_profile != null and _mounts_profile.has_method("set_mount_config"):
		_mounts_profile.call("set_mount_config", _active_mount_id, _active_config)
	if _mount_char != null and _mount_char.has_method("apply_mount_config"):
		_mount_char.call("apply_mount_config", _active_config)


func select_tab(tab_idx: int) -> void:
	_close_popovers()
	_active_tab = clampi(tab_idx, 0, TAB_META.size() - 1)
	_refresh_tab_buttons()
	if _mount_sec_row != null:
		_mount_sec_row.visible = (_active_tab == 0)
	_refresh_mount_sec_buttons()
	_populate_active_content()
	_sync_ui_from_config()
	_auto_frame_for_current_view()


func select_mount_section(sec_idx: int) -> void:
	_close_popovers()
	_active_tab = 0
	_mount_sec = clampi(sec_idx, 0, MOUNT_SECTIONS.size() - 1)
	_refresh_tab_buttons()
	if _mount_sec_row != null:
		_mount_sec_row.visible = true
	_refresh_mount_sec_buttons()
	_populate_active_content()
	_sync_ui_from_config()
	_auto_frame_for_current_view()


func _auto_frame_for_current_view() -> void:
	var has_wings: bool = bool(_active_mount_data.get("has_wings")) if _active_mount_data != null else false
	if _active_tab == 0:
		match _mount_sec:
			0:
				set_camera_preset("full")
			1:
				set_camera_preset("wingspan" if has_wings else "full")
			2:
				set_camera_preset("head")
	elif _active_tab == 1:
		set_camera_preset("saddle")
	else:
		set_camera_preset("full")


func set_gait_mode(mode: int) -> void:
	_active_gait = clampi(mode, 0, 3)
	if _mount_char != null and _mount_char.has_method("set_gait_mode"):
		_mount_char.call("set_gait_mode", _active_gait)
	_refresh_gait_ui()


func _get_gait_labels() -> PackedStringArray:
	return (
		PackedStringArray(["Idle", "Hover", "Soar", "Dive"])
		if _active_domain == 1
		else PackedStringArray(["Idle", "Trot", "Gallop", "Pounce" if _active_mount_id == &"mount_lion" else "Rear"])
	)


func _refresh_gait_ui() -> void:
	var labels: PackedStringArray = _get_gait_labels()
	if _gait_dropdown_btn != null:
		_gait_dropdown_btn.text = "Gait: %s ▾" % labels[clampi(_active_gait, 0, labels.size() - 1)]
	for i: int in range(mini(_gait_popover_btns.size(), labels.size())):
		_gait_popover_btns[i].text = labels[i]
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_gait_popover_btns[i], i == _active_gait, _font_sans, 12)


func set_rider_preview(enabled: bool) -> void:
	_preview_rider = enabled
	if _preview_rider:
		var sm: Node = get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method("load_profile"):
			_princess_profile = sm.call("load_profile") as PrincessProfile
	if _mount_char != null and _mount_char.has_method("set_rider_visible"):
		_mount_char.call("set_rider_visible", _preview_rider, _princess_profile)
	if _preview_rider:
		_apply_rider_cloth_preset(_active_rider_cloth_preset, false)
	if _rider_stage_btn != null:
		_rider_stage_btn.text = "Rider: ON" if _preview_rider else "Rider: OFF"
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_rider_stage_btn, _preview_rider, _font_sans, 12, not _preview_rider)
	if _active_cam_preset == "saddle":
		set_camera_preset("saddle")
	if _ui_ready:
		_set_toast("Princess rider seated in saddle!" if _preview_rider else "Princess rider hidden.")


func _update_nameplate() -> void:
	if _active_mount_data == null:
		return
	var dname: String = String(_active_mount_data.get("display_name"))
	var dom_str: String = "Terrestrial" if int(_active_mount_data.get("domain")) == 0 else "Flying"
	var tier_str: String = "Elite Sovereign" if int(_active_mount_data.get("tier")) == 1 else "Core Mount"
	if _nameplate_title != null:
		_nameplate_title.text = dname
	if _nameplate_sub != null:
		_nameplate_sub.text = "%s  •  %s" % [dom_str, tier_str]


# =============================================================================
# Style 1 — "Refined Royal Glass" Shell UI Builder (1:1 with Royal Persona)
# =============================================================================
func _build_shell_ui() -> void:
	for ch: Node in _root_control.get_children():
		_root_control.remove_child(ch)
		ch.queue_free()
	_tab_buttons.clear()
	_mount_sec_btns.clear()
	_cam_preset_btns.clear()
	_gait_popover_btns.clear()

	# 1. TOP-LEFT UNIFIED NAVIGATION BAR: [ ← Back ] + [ Royal Persona | Royal Stables ]
	var nav_info: Dictionary = RoyalAtelierThemeBuilder.build_unified_top_nav(
		_root_control,
		_font_serif,
		_font_sans,
		false,
		_on_back_requested,
		_on_switch_to_persona_requested
	)
	_top_nav_bar = nav_info["bar"] as Control

	# 2. LEFT FROSTED DARK-PLUM GLASS PANEL (33.5% width)
	_left_card = PanelContainer.new()
	_left_card.anchor_left = 0.0
	_left_card.anchor_top = 0.0
	_left_card.anchor_right = 0.335
	_left_card.anchor_bottom = 1.0
	_left_card.offset_left = 26.0
	_left_card.offset_top = 62.0
	_left_card.offset_right = 0.0
	_left_card.offset_bottom = -18.0
	_left_card.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(16.0, 14.0, false))
	_root_control.add_child(_left_card)

	var main_vb: VBoxContainer = VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 9)
	_left_card.add_child(main_vb)

	# 3 Underline Sub-Tabs: Mount | Accessories | Armory [Soon]
	var tab_row: HBoxContainer = HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	main_vb.add_child(tab_row)
	for ti: int in range(TAB_META.size()):
		var cap_ti: int = ti
		var meta: Dictionary = TAB_META[ti]
		var tb: Button = Button.new()
		tb.text = String(meta["name"])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 34)
		tb.pressed.connect(func() -> void: select_tab(cap_ti))
		tab_row.add_child(tb)
		_tab_buttons.append(tb)
	_wire_horizontal_focus(_tab_buttons)

	# Inner Section Pills for Tab 0 (Mount): Roster & Stats · Coat & Wings · Mane & Eyes
	_mount_sec_row = HBoxContainer.new()
	_mount_sec_row.add_theme_constant_override("separation", 5)
	main_vb.add_child(_mount_sec_row)
	for si: int in range(MOUNT_SECTIONS.size()):
		var cap_si: int = si
		var sb: Button = Button.new()
		sb.text = MOUNT_SECTIONS[si]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 30)
		sb.pressed.connect(func() -> void: select_mount_section(cap_si))
		_mount_sec_row.add_child(sb)
		_mount_sec_btns.append(sb)
	_wire_horizontal_focus(_mount_sec_btns)

	# Scrollable Interior
	_content_scroll = ScrollContainer.new()
	_content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_vb.add_child(_content_scroll)

	_content_vb = VBoxContainer.new()
	_content_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vb.add_theme_constant_override("separation", 10)
	_content_scroll.add_child(_content_vb)

	main_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# Sticky Footer: [ ↶ Undo ] [ Randomize ▾ ] [ Reset ] [ Equip & Save ]
	var cta_row: HBoxContainer = HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 7)
	main_vb.add_child(cta_row)

	_undo_btn = Button.new()
	_undo_btn.text = "↶ Undo"
	_undo_btn.custom_minimum_size = Vector2(78, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_undo_btn, false, _font_sans, 12)
	_undo_btn.pressed.connect(undo_last_change)
	cta_row.add_child(_undo_btn)

	_rand_btn = Button.new()
	_rand_btn.text = "Randomize ▾"
	_rand_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rand_btn.custom_minimum_size = Vector2(0, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_rand_btn, false, _font_sans, 12)
	_rand_btn.pressed.connect(func() -> void:
		var show_now: bool = not _rand_popover.visible
		_close_popovers()
		_rand_popover.visible = show_now
	)
	cta_row.add_child(_rand_btn)

	_reset_btn = Button.new()
	_reset_btn.text = "Reset"
	_reset_btn.custom_minimum_size = Vector2(74, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_reset_btn, false, _font_sans, 12)
	_reset_btn.pressed.connect(_on_reset_pressed)
	cta_row.add_child(_reset_btn)

	_save_btn = Button.new()
	_save_btn.text = "Equip & Save"
	_save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_btn.size_flags_stretch_ratio = 1.35
	_save_btn.custom_minimum_size = Vector2(0, 38)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_save_btn, _font_sans, 13)
	_save_btn.pressed.connect(_on_save_pressed)
	cta_row.add_child(_save_btn)

	var footer_btns: Array[Button] = [_undo_btn, _rand_btn, _reset_btn, _save_btn]
	_wire_horizontal_focus(footer_btns)

	_build_footer_popovers()

	# 3. SINGLE-ROW QUIET TOP-RIGHT STAGE BAR
	_build_quiet_stage_bar()

	# 4. BOTTOM-CENTER GLASS NAMEPLATE CAPSULE & FLOATING TOAST
	_nameplate_panel = PanelContainer.new()
	_nameplate_panel.anchor_left = 0.667
	_nameplate_panel.anchor_top = 1.0
	_nameplate_panel.anchor_right = 0.667
	_nameplate_panel.anchor_bottom = 1.0
	_nameplate_panel.offset_left = -175.0
	_nameplate_panel.offset_top = -68.0
	_nameplate_panel.offset_right = 175.0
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

	_nameplate_title = Label.new()
	_nameplate_title.text = "Royal Courser"
	_nameplate_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font_serif != null:
		_nameplate_title.add_theme_font_override("font", _font_serif)
	_nameplate_title.add_theme_font_size_override("font_size", 16)
	_nameplate_title.add_theme_color_override("font_color", COL_GOLD_TEXT)
	np_vb.add_child(_nameplate_title)

	_nameplate_sub = Label.new()
	_nameplate_sub.text = "Terrestrial  •  Core Mount"
	_nameplate_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_nameplate_sub, 11, COL_MUTED_TEXT)
	np_vb.add_child(_nameplate_sub)

	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.667
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_right = 0.667
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -225.0
	_toast_panel.offset_top = -104.0
	_toast_panel.offset_right = 225.0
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

	# Floating Show UI button (visible only when UI is hidden)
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
	_unhide_btn.pressed.connect(func() -> void: _set_ui_hidden(false))
	_root_control.add_child(_unhide_btn)

	# 5. UNIFIED 3-TAB RIGHT-SIDE STUDIO DRAWER (Lighting · Wind & Cloth · Graphics)
	_build_studio_drawer()

	# 6. UNSAVED CHANGES CONFIRMATION MODAL
	var on_confirm_save: Callable = func() -> void:
		if _is_mount_owned_now(_active_mount_id):
			_on_save_pressed()
		else:
			var sm: Node = get_node_or_null("/root/SaveManager")
			if sm != null and sm.has_method("save_mounts_profile") and _mounts_profile != null:
				if sm.call("save_mounts_profile", _mounts_profile) == OK:
					_mark_dirty(false)
		if not _pending_leave_scene.is_empty():
			RoyalLoadingScreen.change_to(get_tree(), _pending_leave_scene)
	var on_confirm_discard: Callable = func() -> void:
		_is_dirty = false
		var sm_disc: Node = get_node_or_null("/root/SaveManager")
		if sm_disc != null and sm_disc.has_method("load_mounts_profile"):
			_mounts_profile = sm_disc.call("load_mounts_profile") as Resource
		if not _pending_leave_scene.is_empty():
			RoyalLoadingScreen.change_to(get_tree(), _pending_leave_scene)
	_unsaved_modal = RoyalAtelierThemeBuilder.build_unsaved_confirm_modal(
		_root_control,
		_font_serif,
		_font_sans,
		on_confirm_save,
		on_confirm_discard
	)


func _build_footer_popovers() -> void:
	_rand_popover = PanelContainer.new()
	_rand_popover.anchor_left = 0.0
	_rand_popover.anchor_top = 1.0
	_rand_popover.anchor_right = 0.0
	_rand_popover.anchor_bottom = 1.0
	_rand_popover.offset_left = 112.0
	_rand_popover.offset_top = -196.0
	_rand_popover.offset_right = 342.0
	_rand_popover.offset_bottom = -66.0
	_rand_popover.visible = false
	_rand_popover.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 10.0, 10.0, 12)
	)
	_root_control.add_child(_rand_popover)

	var rvb: VBoxContainer = VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 5)
	_rand_popover.add_child(rvb)
	for pair: Array in [
		["Randomize Coat & Mane", "coat"],
		["Randomize Saddle & Tack", "tack"],
		["Randomize All Mount Colors", "all"],
	]:
		var scope_id: String = String(pair[1])
		var b: Button = Button.new()
		b.text = String(pair[0])
		b.custom_minimum_size = Vector2(0, 30)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(b, false, _font_sans, 12)
		b.pressed.connect(func() -> void:
			_rand_popover.visible = false
			_randomize_scoped(scope_id)
		)
		rvb.add_child(b)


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

	for cp: Array in [["Full", "full"], ["Saddle", "saddle"], ["Head", "head"], ["Wings", "wingspan"]]:
		var lbl_s: String = String(cp[0])
		var key_s: String = String(cp[1])
		var cb: Button = Button.new()
		cb.text = lbl_s
		cb.custom_minimum_size = Vector2(50, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(cb, key_s == _active_cam_preset, _font_sans, 12, key_s != _active_cam_preset)
		cb.pressed.connect(func() -> void: set_camera_preset(key_s))
		hb.add_child(cb)
		_cam_preset_btns[key_s] = cb

	hb.add_child(_make_v_divider())

	_gait_dropdown_btn = Button.new()
	_gait_dropdown_btn.text = "Gait: Idle ▾"
	_gait_dropdown_btn.custom_minimum_size = Vector2(92, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_gait_dropdown_btn, false, _font_sans, 12, true)
	_gait_dropdown_btn.pressed.connect(func() -> void:
		var show_now: bool = not _gait_popover.visible
		_close_popovers()
		_gait_popover.visible = show_now
	)
	hb.add_child(_gait_dropdown_btn)

	_rider_stage_btn = Button.new()
	_rider_stage_btn.text = "Rider: OFF"
	_rider_stage_btn.custom_minimum_size = Vector2(82, 28)
	_rider_stage_btn.tooltip_text = "Seat your saved Princess on this mount"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_rider_stage_btn, false, _font_sans, 12, true)
	_rider_stage_btn.pressed.connect(func() -> void: set_rider_preview(not _preview_rider))
	hb.add_child(_rider_stage_btn)

	hb.add_child(_make_v_divider())

	_mood_dropdown_btn = Button.new()
	_mood_dropdown_btn.text = "Rose ▾"
	_mood_dropdown_btn.custom_minimum_size = Vector2(78, 28)
	_mood_dropdown_btn.tooltip_text = "Quick lighting mood preset"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_mood_dropdown_btn, false, _font_sans, 12, true)
	_mood_dropdown_btn.pressed.connect(func() -> void:
		var show_now: bool = not _mood_popover.visible
		_close_popovers()
		_mood_popover.visible = show_now
	)
	hb.add_child(_mood_dropdown_btn)

	_studio_toggle_btn = Button.new()
	_studio_toggle_btn.text = "Studio ▾"
	_studio_toggle_btn.custom_minimum_size = Vector2(78, 28)
	_studio_toggle_btn.tooltip_text = "Lighting, Wind & Cloth Physics, and Graphics Quality"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_studio_toggle_btn, false, _font_sans, 12, true)
	_studio_toggle_btn.pressed.connect(func() -> void:
		if _studio_drawer != null:
			set_studio_drawer_open(not _studio_drawer.visible)
	)
	hb.add_child(_studio_toggle_btn)

	hb.add_child(_make_v_divider())

	var hide_b: Button = Button.new()
	hide_b.text = "Hide"
	hide_b.custom_minimum_size = Vector2(50, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(hide_b, false, _font_sans, 12, true)
	hide_b.pressed.connect(func() -> void: _set_ui_hidden(true))
	hb.add_child(hide_b)

	_fps_pill = PanelContainer.new()
	_fps_pill.visible = _show_fps_badge
	_fps_pill.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(Color(0.14, 0.09, 0.18, 0.85), RoyalAtelierThemeBuilder.GLASS_DIVIDER, 1, 6, 8.0, 2.0)
	)
	hb.add_child(_fps_pill)
	_fps_label = Label.new()
	_fps_label.text = "60 FPS"
	_apply_sans(_fps_label, 11, COL_GOLD_TEXT)
	_fps_pill.add_child(_fps_label)

	# Gait Dropdown Popover
	_gait_popover = PanelContainer.new()
	_gait_popover.anchor_left = 1.0
	_gait_popover.anchor_top = 0.0
	_gait_popover.anchor_right = 1.0
	_gait_popover.anchor_bottom = 0.0
	_gait_popover.offset_left = -458.0
	_gait_popover.offset_top = 58.0
	_gait_popover.offset_right = -254.0
	_gait_popover.offset_bottom = 140.0
	_gait_popover.visible = false
	_gait_popover.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 10.0, 10.0, 12)
	)
	_root_control.add_child(_gait_popover)

	var gg: GridContainer = GridContainer.new()
	gg.columns = 2
	gg.add_theme_constant_override("h_separation", 6)
	gg.add_theme_constant_override("v_separation", 6)
	_gait_popover.add_child(gg)
	for gi: int in range(4):
		var cap_gi: int = gi
		var gb: Button = Button.new()
		gb.text = "Idle"
		gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gb.custom_minimum_size = Vector2(84, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(gb, gi == 0, _font_sans, 12)
		gb.pressed.connect(func() -> void:
			_gait_popover.visible = false
			set_gait_mode(cap_gi)
		)
		gg.add_child(gb)
		_gait_popover_btns.append(gb)

	# Quick Mood Dropdown Popover
	_mood_popover = PanelContainer.new()
	_mood_popover.anchor_left = 1.0
	_mood_popover.anchor_top = 0.0
	_mood_popover.anchor_right = 1.0
	_mood_popover.anchor_bottom = 0.0
	_mood_popover.offset_left = -336.0
	_mood_popover.offset_top = 58.0
	_mood_popover.offset_right = -112.0
	_mood_popover.offset_bottom = 176.0
	_mood_popover.visible = false
	_mood_popover.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 10.0, 10.0, 12)
	)
	_root_control.add_child(_mood_popover)

	var mg: GridContainer = GridContainer.new()
	mg.columns = 2
	mg.add_theme_constant_override("h_separation", 6)
	mg.add_theme_constant_override("v_separation", 6)
	_mood_popover.add_child(mg)
	_quick_mood_btns.clear()
	for qm: Dictionary in RoyalStageBackdrop.QUICK_MOOD_PRESETS:
		var qid: String = String(qm["id"])
		var qb: Button = Button.new()
		qb.text = String(qm["pill"])
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.custom_minimum_size = Vector2(96, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(qb, false, _font_sans, 12)
		qb.pressed.connect(func() -> void:
			_mood_popover.visible = false
			apply_atmosphere_preset(qid)
		)
		mg.add_child(qb)
		_quick_mood_btns[qid] = qb


func _make_v_divider() -> ColorRect:
	var cr: ColorRect = ColorRect.new()
	cr.color = RoyalAtelierThemeBuilder.GLASS_DIVIDER
	cr.custom_minimum_size = Vector2(1, 18)
	cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return cr


func _refresh_tab_buttons() -> void:
	for i: int in range(_tab_buttons.size()):
		var is_soon: bool = bool(TAB_META[i]["soon"])
		RoyalAtelierThemeBuilder.apply_underline_subtab(_tab_buttons[i], i == _active_tab, is_soon, _font_sans, 13)


func _refresh_mount_sec_buttons() -> void:
	for i: int in range(_mount_sec_btns.size()):
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_mount_sec_btns[i], i == _mount_sec, _font_sans, 12)


# =============================================================================
# 3-Tab Content Builders: Mount | Accessories | Armory [Soon]
# =============================================================================
func _clear_content() -> void:
	if _content_vb != null:
		for ch: Node in _content_vb.get_children():
			_content_vb.remove_child(ch)
			ch.queue_free()
	_sliders.clear()
	_slider_labels.clear()
	_pickers.clear()
	_picker_core_styles.clear()
	_card_overlays.clear()
	_iris_style_btns.clear()
	_surface_tex_btns.clear()
	_wing_surface_tex_btns.clear()
	_pattern_btns.clear()
	_wing_pattern_toggle_btn = null


func _populate_active_content() -> void:
	if not is_inside_tree():
		return
	_clear_content()
	if _active_tab == 0:
		match _mount_sec:
			0: _build_mount_roster_and_stats()
			1: _build_mount_coat_and_wings()
			2: _build_mount_mane_and_eyes()
	elif _active_tab == 1:
		_build_accessories_tab()
	else:
		RoyalAtelierThemeBuilder.build_armory_soon_panel(_content_vb, _font_serif, _font_sans, true)


func _build_mount_roster_and_stats() -> void:
	# Division Switcher: Terrestrial (5) | Flying (5)
	var div_hb: HBoxContainer = HBoxContainer.new()
	div_hb.add_theme_constant_override("separation", 6)
	_content_vb.add_child(div_hb)
	for di: int in range(2):
		var cap_di: int = di
		var db: Button = Button.new()
		db.text = "Terrestrial (5)" if di == 0 else "Flying (5)"
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.custom_minimum_size = Vector2(0, 30)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(db, _active_domain == di, _font_sans, 12)
		db.pressed.connect(func() -> void: select_domain(cap_di))
		div_hb.add_child(db)

	var mounts: Array[Resource] = _get_mounts_for_domain(_active_domain)
	var base_list: Array[Resource] = []
	var elite_list: Array[Resource] = []
	for m: Resource in mounts:
		if int(m.get("tier")) == 1:
			elite_list.append(m)
		else:
			base_list.append(m)

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Core Mounts", _font_sans))
	var base_grid: GridContainer = _make_card_grid(3)
	_content_vb.add_child(base_grid)
	for m: Resource in base_list:
		var mid: StringName = m.get("id") as StringName
		var mname: String = String(m.get("display_name"))
		var cap_id: StringName = mid
		base_grid.add_child(_make_mount_portrait_card(mname, "%s.png" % String(mid), "mount", mid, false, func() -> void:
			select_mount_by_id(cap_id)
		))

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Elite Sovereign Mounts", _font_sans))
	var elite_grid: GridContainer = _make_card_grid(2)
	_content_vb.add_child(elite_grid)
	for m: Resource in elite_list:
		var mid: StringName = m.get("id") as StringName
		var mname: String = String(m.get("display_name"))
		var cap_id: StringName = mid
		elite_grid.add_child(_make_mount_portrait_card(mname, "%s.png" % String(mid), "mount", mid, true, func() -> void:
			select_mount_by_id(cap_id)
		))

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Mount Attributes", _font_sans))

	var stat_card: PanelContainer = PanelContainer.new()
	stat_card.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_BG, RoyalAtelierThemeBuilder.GLASS_CARD_BORDER, 1, 10, 12.0, 10.0)
	)
	_content_vb.add_child(stat_card)

	var stat_vb: VBoxContainer = VBoxContainer.new()
	stat_vb.add_theme_constant_override("separation", 6)
	stat_card.add_child(stat_vb)

	var md: Resource = _active_mount_data
	var s_spd: float = float(md.get("stat_speed")) if md != null else 0.70
	var s_drf: float = float(md.get("stat_drift")) if md != null else 0.70
	var s_hp: float = float(md.get("stat_hp")) if md != null else 0.70
	var s_arm: float = float(md.get("stat_armor_cap")) if md != null else 0.70
	var drift_lbl: String = "Sky-Drift" if _active_domain == 1 else "Drift"

	_add_stat_bar(stat_vb, "Speed", s_spd)
	_add_stat_bar(stat_vb, drift_lbl, s_drf)
	_add_stat_bar(stat_vb, "Vitality / HP", s_hp)
	_add_stat_bar(stat_vb, "Armor Capacity", s_arm)

	if md != null and bool(md.get("ignores_heavy_armor_penalty")):
		var perk_lbl: Label = Label.new()
		perk_lbl.text = "✦ Heavy Royal Armor: Zero Speed Penalty"
		perk_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_apply_sans(perk_lbl, 11, COL_GOLD_TEXT)
		stat_vb.add_child(perk_lbl)


func _build_mount_coat_and_wings() -> void:
	var md: Resource = _active_mount_data
	var lbl_wings: String = String(md.get("label_wings")) if (md != null and not String(md.get("label_wings")).is_empty()) else "Wings"
	var has_wings: bool = bool(md.get("has_wings")) if md != null else false

	# 1. Surface Texture (3x2 Glass Pills + Texture Relief Slider)
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Surface Texture", _font_sans))
	var st_grid: GridContainer = GridContainer.new()
	st_grid.columns = 3
	st_grid.add_theme_constant_override("h_separation", 5)
	st_grid.add_theme_constant_override("v_separation", 5)
	_content_vb.add_child(st_grid)
	var cur_st: int = clampi(int(_active_config.get("surface_texture", 1)), 0, 5)
	for sm: Dictionary in SURFACE_TEXTURE_META:
		var sidx: int = int(sm["idx"])
		var sb: Button = Button.new()
		sb.text = String(sm["label"])
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 28)
		sb.clip_text = true
		sb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		RoyalAtelierThemeBuilder.apply_glass_pill_button(sb, cur_st == sidx, _font_sans, 11)
		sb.pressed.connect(func() -> void:
			_push_undo_snapshot()
			_active_config["surface_texture"] = sidx
			_refresh_surface_texture_buttons()
			if sidx > 0 and float(_active_config.get("texture_relief", 0.68)) < 0.02: # as on dragon, wyvern and lion, where nothing would show
				_active_config["texture_relief"] = 0.3
				_sync_ui_from_config()
			_commit_config_change()
		)
		st_grid.add_child(sb)
		_surface_tex_btns[sidx] = sb

	var tr_grid: GridContainer = _make_slider_grid(1)
	_content_vb.add_child(tr_grid)
	_add_grid_slider(tr_grid, "texture_relief", "Texture Relief", 0.0, 1.0, 0.02, func(v: float) -> void:
		_active_config["texture_relief"] = v
		_commit_config_change()
	)

	# 2. Coat & Wing Pattern (Solid + 3-Col Categorized Spots / Patches / Stripes + Opacity & Scale)
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Coat & Wing Pattern", _font_sans))

	var cur_pat: int = clampi(int(_active_config.get("pattern_style", 0)), 0, 9)
	var solid_btn: Button = Button.new()
	solid_btn.text = "Solid"
	solid_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	solid_btn.custom_minimum_size = Vector2(0, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(solid_btn, cur_pat == 0, _font_sans, 11)
	solid_btn.pressed.connect(func() -> void: _apply_pattern_selection(0))
	_content_vb.add_child(solid_btn)
	_pattern_btns[0] = solid_btn

	var pat_grid: GridContainer = GridContainer.new()
	pat_grid.columns = 3
	pat_grid.add_theme_constant_override("h_separation", 5)
	pat_grid.add_theme_constant_override("v_separation", 4)
	_content_vb.add_child(pat_grid)
	for cat_lbl_s: String in ["Spots", "Patches", "Stripes"]:
		var cl: Label = Label.new()
		cl.text = cat_lbl_s
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_apply_sans(cl, 10, COL_GOLD_TEXT)
		pat_grid.add_child(cl)

	var pat_col_order: PackedInt32Array = PackedInt32Array([1, 4, 7, 2, 5, 8, 3, 6, 9])
	for pidx: int in pat_col_order:
		var cap_pidx: int = pidx
		var pmeta: Dictionary = PATTERN_META[pidx]
		var pb: Button = Button.new()
		pb.text = String(pmeta["label"])
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(0, 27)
		pb.clip_text = true
		pb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		RoyalAtelierThemeBuilder.apply_glass_pill_button(pb, cur_pat == pidx, _font_sans, 10)
		pb.pressed.connect(func() -> void: _apply_pattern_selection(cap_pidx))
		pat_grid.add_child(pb)
		_pattern_btns[pidx] = pb

	var sl_grid: GridContainer = _make_slider_grid(2)
	_content_vb.add_child(sl_grid)
	_add_grid_slider(sl_grid, "pattern_intensity", "Pattern Opacity", 0.0, 1.0, 0.02, func(v: float) -> void:
		_active_config["pattern_intensity"] = v
		_commit_config_change()
	)
	_add_grid_slider(sl_grid, "pattern_scale", "Pattern Scale", 0.60, 1.60, 0.05, func(v: float) -> void:
		_active_config["pattern_scale"] = v
		_commit_config_change()
	)

	# 3. 6 Anatomical Coat & Marking Color Zones (3x2 Grid + Swatch Dots + Paw/Stocking Height)
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Coat & Anatomical Zone Colors", _font_sans))

	var coat_keys: PackedStringArray = PackedStringArray([
		"body_primary", "body_secondary", "muzzle_color",
		"paw_tips_color", "body_trim", "pattern_color"
	])
	var coat_labels: PackedStringArray = PackedStringArray([
		"Body", "Underbelly", "Muzzle",
		"Paw / Leg Tips", "Dorsal / Trim", "Pattern"
	])
	_active_coat_channel = clampi(_active_coat_channel, 0, coat_keys.size() - 1)

	var ch_grid: GridContainer = GridContainer.new()
	ch_grid.columns = 3
	ch_grid.add_theme_constant_override("h_separation", 5)
	ch_grid.add_theme_constant_override("v_separation", 5)
	_content_vb.add_child(ch_grid)

	for ci: int in range(coat_keys.size()):
		var cap_ci: int = ci
		var ckey: String = coat_keys[ci]
		var ccol: Color = _cfg_color(ckey)
		var is_act: bool = (_active_coat_channel == ci)
		var pill_wrap: PanelContainer = PanelContainer.new()
		pill_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pill_wrap.add_theme_stylebox_override(
			"panel",
			RoyalAtelierThemeBuilder.make_glass_box(
				RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BG if is_act else RoyalAtelierThemeBuilder.GLASS_PILL_IDLE_BG,
				RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BORDER if is_act else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
				1,
				12,
				7.0,
				3.0
			)
		)
		ch_grid.add_child(pill_wrap)

		var phb: HBoxContainer = HBoxContainer.new()
		phb.add_theme_constant_override("separation", 5)
		pill_wrap.add_child(phb)

		var dot_panel: Panel = Panel.new()
		dot_panel.custom_minimum_size = Vector2(14, 14)
		dot_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dot_st: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(ccol, Color(1, 1, 1, 0.65), 1, 7, 0.0, 0.0)
		dot_panel.add_theme_stylebox_override("panel", dot_st)
		_picker_core_styles[ckey] = dot_st
		phb.add_child(dot_panel)

		var cpb: ColorPickerButton = ColorPickerButton.new()
		cpb.set_anchors_preset(Control.PRESET_FULL_RECT)
		cpb.flat = true
		cpb.edit_alpha = false
		cpb.color = ccol
		cpb.modulate = Color(1, 1, 1, 0.01)
		cpb.tooltip_text = "Custom %s" % coat_labels[ci]
		cpb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cpb.pressed.connect(func() -> void: _push_undo_snapshot())
		cpb.popup_closed.connect(func() -> void:
			_populate_active_content()
			_sync_ui_from_config()
		, CONNECT_DEFERRED)
		cpb.color_changed.connect(func(c: Color) -> void:
			if _suppress_callbacks:
				return
			_active_config[ckey] = c
			dot_st.bg_color = c
			_commit_config_change()
		)
		dot_panel.add_child(cpb)
		_pickers[ckey] = cpb

		var ch_btn: Button = Button.new()
		ch_btn.text = coat_labels[ci]
		ch_btn.flat = true
		ch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ch_btn.clip_text = true
		ch_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		ch_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if _font_sans != null:
			ch_btn.add_theme_font_override("font", _font_sans)
		ch_btn.add_theme_font_size_override("font_size", 10)
		ch_btn.add_theme_color_override("font_color", COL_GOLD_TEXT if is_act else COL_IVORY_TEXT)
		ch_btn.add_theme_color_override("font_hover_color", COL_GOLD_TEXT)
		ch_btn.add_theme_color_override("font_focus_color", COL_GOLD_TEXT)
		var ch_foc: StyleBoxFlat = StyleBoxFlat.new()
		ch_foc.bg_color = Color(0.96, 0.84, 0.48, 0.08)
		ch_foc.border_color = Color(0.96, 0.84, 0.48, 0.72)
		ch_foc.set_border_width_all(1)
		ch_foc.set_corner_radius_all(4)
		ch_btn.add_theme_stylebox_override("focus", ch_foc)
		ch_btn.pressed.connect(func() -> void:
			_active_coat_channel = cap_ci
			_populate_active_content()
			_sync_ui_from_config()
		)
		phb.add_child(ch_btn)

	var active_ckey: String = coat_keys[_active_coat_channel]
	var active_ccol: Color = _cfg_color(active_ckey)
	var swatch_src: Array[Dictionary] = COAT_PRIMARY_SWATCHES
	match _active_coat_channel:
		0: swatch_src = COAT_PRIMARY_SWATCHES
		1, 2: swatch_src = COAT_SECONDARY_SWATCHES
		3: swatch_src = PAW_TIPS_SWATCHES
		4, 5: swatch_src = PATTERN_COLOR_SWATCHES
	var cflow: HFlowContainer = _make_dot_flow()
	_content_vb.add_child(cflow)
	for sw: Dictionary in swatch_src:
		var col: Color = sw["c"] as Color
		var is_sel: bool = _colors_close(col, active_ccol)
		cflow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
			col, col, false, is_sel, String(sw["name"]),
			func() -> void:
				_push_undo_snapshot()
				_active_config[active_ckey] = col
				_commit_config_change()
				_populate_active_content()
				_sync_ui_from_config()
		))
	_add_flow_custom_dot(cflow, active_ckey + "_wheel", "Custom " + coat_labels[_active_coat_channel], active_ccol, func(c: Color) -> void:
		_active_config[active_ckey] = c
		if _picker_core_styles.has(active_ckey):
			(_picker_core_styles[active_ckey] as StyleBoxFlat).bg_color = c
		_commit_config_change()
	)

	var sh_grid: GridContainer = _make_slider_grid(1)
	_content_vb.add_child(sh_grid)
	_add_grid_slider(sh_grid, "stocking_height", "Paw / Stocking Height", 0.0, 1.0, 0.02, func(v: float) -> void:
		_active_config["stocking_height"] = v
		_commit_config_change()
	)

	# 4. Wings Section (Pattern Toggle + Wing Texture + Dual-Tone Swatches + 3 Custom Dots)
	if has_wings:
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		var whdr_hb: HBoxContainer = HBoxContainer.new()
		whdr_hb.add_theme_constant_override("separation", 8)
		_content_vb.add_child(whdr_hb)
		var whdr: Control = RoyalAtelierThemeBuilder.make_section_header(lbl_wings, _font_sans)
		whdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		whdr_hb.add_child(whdr)

		var wp_on: bool = bool(_active_config.get("wing_pattern_enabled", true))
		_wing_pattern_toggle_btn = Button.new()
		_wing_pattern_toggle_btn.text = "[✓] Apply Pattern to Wings" if wp_on else "[ ] Apply Pattern to Wings"
		_wing_pattern_toggle_btn.custom_minimum_size = Vector2(0, 24)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_wing_pattern_toggle_btn, wp_on, _font_sans, 10)
		_wing_pattern_toggle_btn.pressed.connect(func() -> void:
			_push_undo_snapshot()
			var next_on: bool = not bool(_active_config.get("wing_pattern_enabled", true))
			_active_config["wing_pattern_enabled"] = next_on
			_refresh_wing_pattern_toggle()
			_commit_config_change()
		)
		whdr_hb.add_child(_wing_pattern_toggle_btn)

		var wt_lbl: Label = Label.new()
		wt_lbl.text = "Wing Texture"
		_apply_sans(wt_lbl, 11, COL_MUTED_TEXT)
		_content_vb.add_child(wt_lbl)

		var cur_wst: int = clampi(int(_active_config.get("wing_surface_texture", -1)), -1, 5)
		var match_coat_btn: Button = Button.new()
		match_coat_btn.text = String(WING_SURFACE_TEXTURE_META[0]["label"])
		match_coat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		match_coat_btn.custom_minimum_size = Vector2(0, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(match_coat_btn, cur_wst == -1, _font_sans, 10)
		match_coat_btn.pressed.connect(func() -> void:
			_push_undo_snapshot()
			_active_config["wing_surface_texture"] = -1
			_refresh_wing_surface_texture_buttons()
			_commit_config_change()
		)
		_content_vb.add_child(match_coat_btn)
		_wing_surface_tex_btns[-1] = match_coat_btn

		var wst_grid: GridContainer = GridContainer.new()
		wst_grid.columns = 3
		wst_grid.add_theme_constant_override("h_separation", 5)
		wst_grid.add_theme_constant_override("v_separation", 4)
		_content_vb.add_child(wst_grid)
		for wi: int in range(1, WING_SURFACE_TEXTURE_META.size()):
			var wmeta: Dictionary = WING_SURFACE_TEXTURE_META[wi]
			var widx: int = int(wmeta["idx"])
			var wb: Button = Button.new()
			wb.text = String(wmeta["label"])
			wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			wb.custom_minimum_size = Vector2(0, 26)
			wb.clip_text = true
			wb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			RoyalAtelierThemeBuilder.apply_glass_pill_button(wb, cur_wst == widx, _font_sans, 10)
			wb.pressed.connect(func() -> void:
				_push_undo_snapshot()
				_active_config["wing_surface_texture"] = widx
				_refresh_wing_surface_texture_buttons()
				_commit_config_change()
			)
			wst_grid.add_child(wb)
			_wing_surface_tex_btns[widx] = wb
		for part: Control in [wt_lbl, match_coat_btn, wst_grid]: # painted wings show no other texture
			part.visible = not ResourceLoader.exists("res://assets/mounts/masks/%s_wing_detail.png" % _active_mount_id)

		var wflow: HFlowContainer = _make_dot_flow()
		_content_vb.add_child(wflow)
		var cur_wp: Color = _cfg_color("wing_primary")
		var cur_ws: Color = _cfg_color("wing_secondary")
		for sw: Dictionary in WING_PALETTE_SWATCHES:
			var wp: Color = sw["p"] as Color
			var ws: Color = sw["s"] as Color
			var wt: Color = sw["t"] as Color
			var is_sel: bool = _colors_close(wp, cur_wp) and _colors_close(ws, cur_ws)
			wflow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
				wp, ws, true, is_sel, String(sw["name"]),
				func() -> void:
					_push_undo_snapshot()
					_active_config["wing_primary"] = wp
					_active_config["wing_secondary"] = ws
					_active_config["wing_tips"] = wt
					_commit_config_change()
					_populate_active_content()
					_sync_ui_from_config()
			))
		var wpick: HFlowContainer = HFlowContainer.new()
		wpick.add_theme_constant_override("h_separation", 10)
		wpick.add_theme_constant_override("v_separation", 6)
		_content_vb.add_child(wpick)
		_add_inline_custom_dot(wpick, "wing_primary", "Coverts / Arm", _cfg_color("wing_primary"), func(c: Color) -> void:
			_active_config["wing_primary"] = c
			_commit_config_change()
		)
		_add_inline_custom_dot(wpick, "wing_secondary", "Pinions / Membrane", _cfg_color("wing_secondary"), func(c: Color) -> void:
			_active_config["wing_secondary"] = c
			_commit_config_change()
		)
		_add_inline_custom_dot(wpick, "wing_tips", "Feather / Wing Tips", _cfg_color("wing_tips"), func(c: Color) -> void:
			_active_config["wing_tips"] = c
			_commit_config_change()
		)


func _apply_pattern_selection(pidx: int) -> void:
	_push_undo_snapshot()
	_active_config["pattern_style"] = clampi(pidx, 0, 9)
	if pidx > 0 and float(_active_config.get("pattern_intensity", 0.0)) < 0.08:
		_active_config["pattern_intensity"] = 0.55
		_suppress_callbacks = true
		_set_slider_val("pattern_intensity", 0.55)
		_suppress_callbacks = false
	_refresh_pattern_buttons()
	_commit_config_change()


func _build_mount_mane_and_eyes() -> void:
	var md: Resource = _active_mount_data
	var lbl_mane: String = String(md.get("label_mane")) if (md != null and not String(md.get("label_mane")).is_empty()) else "Mane, Tail & Fur Ruff"
	var lbl_acc: String = String(md.get("label_accents")) if (md != null and not String(md.get("label_accents")).is_empty()) else "Hooves & Horn"

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header(lbl_mane, _font_sans))
	var mflow: HFlowContainer = _make_dot_flow()
	_content_vb.add_child(mflow)
	var cur_mr: Color = _cfg_color("mane_root")
	var cur_mt: Color = _cfg_color("mane_tip")
	var cur_fc: Color = _cfg_color("fur_collar_color")
	for sw: Dictionary in MANE_SWATCHES:
		var rc: Color = sw["root"] as Color
		var tc: Color = sw["tip"] as Color
		var is_sel: bool = _colors_close(rc, cur_mr) and _colors_close(tc, cur_mt)
		mflow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
			rc, tc, true, is_sel, String(sw["name"]),
			func() -> void:
				_push_undo_snapshot()
				_active_config["mane_root"] = rc
				_active_config["mane_tip"] = tc
				_commit_config_change()
				_populate_active_content()
				_sync_ui_from_config()
		))
	var mpick: HFlowContainer = HFlowContainer.new()
	mpick.add_theme_constant_override("h_separation", 12)
	mpick.add_theme_constant_override("v_separation", 6)
	_content_vb.add_child(mpick)
	_add_inline_custom_dot(mpick, "mane_root", "Root", cur_mr, func(c: Color) -> void:
		_active_config["mane_root"] = c
		_commit_config_change()
	)
	_add_inline_custom_dot(mpick, "mane_tip", "Tip", cur_mt, func(c: Color) -> void:
		_active_config["mane_tip"] = c
		_commit_config_change()
	)
	_add_inline_custom_dot(mpick, "fur_collar_color", "Fur Ruff", cur_fc, func(c: Color) -> void:
		_active_config["fur_collar_color"] = c
		_commit_config_change()
	)

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	var jewel_eyes: bool = not MountCharacter.CLEAN_EYES.has(String(_active_mount_id)) # the others have one plain kind of eye
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Anime Jewel Eyes" if jewel_eyes else "Eyes", _font_sans))

	var iris_grid: GridContainer = GridContainer.new()
	iris_grid.visible = jewel_eyes
	iris_grid.columns = 3
	iris_grid.add_theme_constant_override("h_separation", 5)
	iris_grid.add_theme_constant_override("v_separation", 5)
	_content_vb.add_child(iris_grid)
	for ii: int in range(IRIS_STYLE_LABELS.size()):
		var cap_ii: int = ii
		var ib: Button = Button.new()
		ib.text = IRIS_STYLE_LABELS[ii]
		ib.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ib.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(ib, int(_active_config.get("iris_style", 0)) == ii, _font_sans, 11)
		ib.pressed.connect(func() -> void:
			_push_undo_snapshot()
			_active_config["iris_style"] = cap_ii
			_refresh_iris_buttons()
			_commit_config_change()
		)
		iris_grid.add_child(ib)
		_iris_style_btns.append(ib)

	var eflow: HFlowContainer = _make_dot_flow()
	_content_vb.add_child(eflow)
	var cur_et: Color = _cfg_color("eye_top")
	var cur_eb: Color = _cfg_color("eye_bottom")
	for sw: Dictionary in EYE_SWATCHES:
		var tc: Color = sw["top"] as Color
		var bc: Color = sw["bot"] as Color
		var is_sel: bool = _colors_close(tc, cur_et) and _colors_close(bc, cur_eb)
		eflow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
			tc, bc, true, is_sel, String(sw["name"]),
			func() -> void:
				_push_undo_snapshot()
				_active_config["eye_top"] = tc
				_active_config["eye_bottom"] = bc
				_commit_config_change()
				_populate_active_content()
				_sync_ui_from_config()
		))
	var epick: HBoxContainer = HBoxContainer.new()
	epick.add_theme_constant_override("separation", 12)
	_content_vb.add_child(epick)
	_add_inline_custom_dot(epick, "eye_top", "Iris Top", cur_et, func(c: Color) -> void:
		_active_config["eye_top"] = c
		_commit_config_change()
	)
	_add_inline_custom_dot(epick, "eye_bottom", "Iris Glow", cur_eb, func(c: Color) -> void:
		_active_config["eye_bottom"] = c
		_commit_config_change()
	)

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header(lbl_acc, _font_sans))
	var aflow: HFlowContainer = _make_dot_flow()
	_content_vb.add_child(aflow)
	var cur_ap: Color = _cfg_color("accent_primary")
	var cur_as: Color = _cfg_color("accent_secondary")
	for sw: Dictionary in ACCENT_SWATCHES:
		var ap: Color = sw["p"] as Color
		var as_col: Color = sw["s"] as Color
		var is_sel: bool = _colors_close(ap, cur_ap) and _colors_close(as_col, cur_as)
		aflow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
			ap, as_col, true, is_sel, String(sw["name"]),
			func() -> void:
				_push_undo_snapshot()
				_active_config["accent_primary"] = ap
				_active_config["accent_secondary"] = as_col
				_commit_config_change()
				_populate_active_content()
				_sync_ui_from_config()
		))
	var apick: HBoxContainer = HBoxContainer.new()
	apick.add_theme_constant_override("separation", 12)
	_content_vb.add_child(apick)
	_add_inline_custom_dot(apick, "accent_primary", lbl_acc.get_slice(" & ", 0), cur_ap, func(c: Color) -> void:
		_active_config["accent_primary"] = c
		_commit_config_change()
	)
	_add_inline_custom_dot(apick, "accent_secondary", lbl_acc.get_slice(" & ", lbl_acc.get_slice_count(" & ") - 1), cur_as, func(c: Color) -> void:
		_active_config["accent_secondary"] = c
		_commit_config_change()
	)


func _build_accessories_tab() -> void:
	var mname: String = String(_active_mount_data.get("display_name")) if _active_mount_data != null else "Royal Mount"
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Equipped Accessory Slots — %s" % mname, _font_sans))

	var slot_grid: GridContainer = GridContainer.new()
	slot_grid.columns = 4
	slot_grid.add_theme_constant_override("h_separation", 5)
	_content_vb.add_child(slot_grid)
	for si: int in range(ACCESSORY_SLOTS_META.size()):
		var cap_si: int = si
		var smeta: Dictionary = ACCESSORY_SLOTS_META[si]
		var sb: Button = Button.new()
		sb.text = String(smeta["label"])
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 44)
		sb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		RoyalAtelierThemeBuilder.apply_glass_pill_button(sb, _active_accessory_slot == si, _font_sans, 11)
		sb.pressed.connect(func() -> void:
			_active_accessory_slot = cap_si
			_active_tack_channel = int(smeta["channel"])
			_populate_active_content()
			_sync_ui_from_config()
		)
		slot_grid.add_child(sb)

	# Action Row: [ Match Princess Outfit Colors ] + [ Show/Hide Tack ]
	var act_hb: HBoxContainer = HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 6)
	_content_vb.add_child(act_hb)

	var match_btn: Button = Button.new()
	match_btn.text = "Match Princess Outfit Colors"
	match_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match_btn.size_flags_stretch_ratio = 1.45
	match_btn.custom_minimum_size = Vector2(0, 34)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(match_btn, true, _font_sans, 12)
	match_btn.pressed.connect(_on_match_princess_outfit_colors)
	act_hb.add_child(match_btn)

	var show_tack_now: bool = bool(_active_config.get("show_tack", true))
	var vis_btn: Button = Button.new()
	vis_btn.text = "Hide Tack" if show_tack_now else "Show Tack"
	vis_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vis_btn.custom_minimum_size = Vector2(0, 34)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(vis_btn, not show_tack_now, _font_sans, 12)
	vis_btn.pressed.connect(func() -> void:
		_push_undo_snapshot()
		_active_config["show_tack"] = not show_tack_now
		_commit_config_change()
		_populate_active_content()
		_sync_ui_from_config()
	)
	act_hb.add_child(vis_btn)

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Saddle & Tack Colors", _font_sans))

	var tack_keys: PackedStringArray = PackedStringArray(["tack_primary", "tack_secondary", "tack_trim"])
	var tack_labels: PackedStringArray = PackedStringArray(["Leather", "Saddle Pad", "Metal Trim"])
	var ch_row: HBoxContainer = HBoxContainer.new()
	ch_row.add_theme_constant_override("separation", 6)
	_content_vb.add_child(ch_row)

	for ci: int in range(3):
		var cap_ci: int = ci
		var tkey: String = tack_keys[ci]
		var tcol: Color = _cfg_color(tkey)
		var is_act: bool = (_active_tack_channel == ci)
		var pill_wrap: PanelContainer = PanelContainer.new()
		pill_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pill_wrap.add_theme_stylebox_override(
			"panel",
			RoyalAtelierThemeBuilder.make_glass_box(
				RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BG if is_act else RoyalAtelierThemeBuilder.GLASS_PILL_IDLE_BG,
				RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BORDER if is_act else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
				1,
				14,
				8.0,
				3.0
			)
		)
		ch_row.add_child(pill_wrap)

		var phb: HBoxContainer = HBoxContainer.new()
		phb.add_theme_constant_override("separation", 6)
		pill_wrap.add_child(phb)

		var dot_panel: Panel = Panel.new()
		dot_panel.custom_minimum_size = Vector2(14, 14)
		dot_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dot_st: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(tcol, Color(1, 1, 1, 0.65), 1, 7, 0.0, 0.0)
		dot_panel.add_theme_stylebox_override("panel", dot_st)
		_picker_core_styles[tkey] = dot_st
		phb.add_child(dot_panel)

		var cpb: ColorPickerButton = ColorPickerButton.new()
		cpb.set_anchors_preset(Control.PRESET_FULL_RECT)
		cpb.flat = true
		cpb.edit_alpha = false
		cpb.color = tcol
		cpb.modulate = Color(1, 1, 1, 0.01)
		cpb.tooltip_text = "Custom %s color" % tack_labels[ci]
		cpb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cpb.pressed.connect(func() -> void: _push_undo_snapshot())
		cpb.popup_closed.connect(func() -> void:
			_populate_active_content()
			_sync_ui_from_config()
		, CONNECT_DEFERRED)
		cpb.color_changed.connect(func(c: Color) -> void:
			if _suppress_callbacks:
				return
			_active_config[tkey] = c
			dot_st.bg_color = c
			_commit_config_change()
		)
		dot_panel.add_child(cpb)
		_pickers[tkey] = cpb

		var ch_btn: Button = Button.new()
		ch_btn.text = tack_labels[ci]
		ch_btn.flat = true
		ch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ch_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if _font_sans != null:
			ch_btn.add_theme_font_override("font", _font_sans)
		ch_btn.add_theme_font_size_override("font_size", 11)
		ch_btn.add_theme_color_override("font_color", COL_GOLD_TEXT if is_act else COL_IVORY_TEXT)
		ch_btn.add_theme_color_override("font_hover_color", COL_GOLD_TEXT)
		ch_btn.add_theme_color_override("font_focus_color", COL_GOLD_TEXT)
		var ch_foc: StyleBoxFlat = StyleBoxFlat.new()
		ch_foc.bg_color = Color(0.96, 0.84, 0.48, 0.08)
		ch_foc.border_color = Color(0.96, 0.84, 0.48, 0.72)
		ch_foc.set_border_width_all(1)
		ch_foc.set_corner_radius_all(4)
		ch_btn.add_theme_stylebox_override("focus", ch_foc)
		ch_btn.pressed.connect(func() -> void:
			_active_tack_channel = cap_ci
			_populate_active_content()
			_sync_ui_from_config()
		)
		phb.add_child(ch_btn)

	var act_tkey: String = tack_keys[_active_tack_channel]
	var act_tcol: Color = _cfg_color(act_tkey)
	var tflow: HFlowContainer = _make_dot_flow()
	_content_vb.add_child(tflow)
	for sw: Dictionary in TACK_SINGLE_SWATCHES:
		var col: Color = sw["c"] as Color
		var is_sel: bool = _colors_close(col, act_tcol)
		tflow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
			col, col, false, is_sel, "%s (%s)" % [String(sw["name"]), tack_labels[_active_tack_channel]],
			func() -> void:
				_push_undo_snapshot()
				_active_config["show_tack"] = true
				_active_config[act_tkey] = col
				_commit_config_change()
				_populate_active_content()
				_sync_ui_from_config()
		))
	_add_flow_custom_dot(tflow, act_tkey + "_wheel", "Custom " + tack_labels[_active_tack_channel], act_tcol, func(c: Color) -> void:
		_active_config["show_tack"] = true
		_active_config[act_tkey] = c
		if _picker_core_styles.has(act_tkey):
			(_picker_core_styles[act_tkey] as StyleBoxFlat).bg_color = c
		_commit_config_change()
	)

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Court Tack Presets", _font_sans))

	var pgrid: GridContainer = GridContainer.new()
	pgrid.columns = 2
	pgrid.add_theme_constant_override("h_separation", 6)
	pgrid.add_theme_constant_override("v_separation", 6)
	_content_vb.add_child(pgrid)
	var cur_tp: Color = _cfg_color("tack_primary")
	var cur_tt: Color = _cfg_color("tack_trim")
	for pr: Dictionary in TACK_PRESETS:
		var tp: Color = pr["p"] as Color
		var ts: Color = pr["s"] as Color
		var tt: Color = pr["t"] as Color
		var pname: String = String(pr["name"])
		var is_match: bool = _colors_close(tp, cur_tp) and _colors_close(tt, cur_tt)
		var pb: Button = Button.new()
		pb.text = pname
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(0, 32)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(pb, is_match, _font_sans, 11)
		pb.pressed.connect(func() -> void:
			_push_undo_snapshot()
			_active_config["show_tack"] = true
			_active_config["tack_primary"] = tp
			_active_config["tack_secondary"] = ts
			_active_config["tack_trim"] = tt
			_commit_config_change()
			_populate_active_content()
			_sync_ui_from_config()
			_set_toast("Equipped %s Tack" % pname)
		)
		pgrid.add_child(pb)


func _on_match_princess_outfit_colors() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("load_profile"):
		_princess_profile = sm.call("load_profile") as PrincessProfile
	if _princess_profile == null:
		_princess_profile = PrincessProfile.new()

	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	var matched_pal: PackedColorArray = _princess_profile.outfit_palette.duplicate()
	for priority_slot: String in ["OUTER_COAT", "MID_TOP", "BOTTOM", "INNER_TOP"]:
		var eq_id: StringName = _princess_profile.get_equipped_item(priority_slot)
		if not eq_id.is_empty() and eq_id != &"none":
			var fallback_p: PackedColorArray = matched_pal
			if wdb != null:
				var gd: GarmentData = wdb.call("get_garment", eq_id) as GarmentData
				if gd != null and gd.default_palette.size() >= 3:
					fallback_p = gd.default_palette
			var p_cand: PackedColorArray = _princess_profile.get_item_palette(eq_id, fallback_p)
			if p_cand.size() >= 3:
				matched_pal = p_cand
				break

	if matched_pal.size() < 3:
		matched_pal = PackedColorArray([
			Color(0.56, 0.12, 0.22, 1.0),
			Color(0.95, 0.91, 0.87, 1.0),
			Color(0.94, 0.78, 0.36, 1.0),
		])

	_push_undo_snapshot()
	_active_config["show_tack"] = true
	_active_config["tack_primary"] = matched_pal[0]
	_active_config["tack_secondary"] = matched_pal[1]
	_active_config["tack_trim"] = matched_pal[2]
	_commit_config_change()
	if not _preview_rider:
		set_rider_preview(true)
	_populate_active_content()
	_sync_ui_from_config()
	_set_toast("Matched Saddle & Tack to %s's outfit!" % _princess_profile.princess_name)


# =============================================================================
# Actions & Sync
# =============================================================================
func _randomize_scoped(scope_id: String) -> void:
	_push_undo_snapshot()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()

	if scope_id == "coat" or scope_id == "all":
		_active_config["body_primary"] = COAT_PRIMARY_SWATCHES[rng.randi_range(0, COAT_PRIMARY_SWATCHES.size() - 1)]["c"] as Color
		_active_config["body_secondary"] = COAT_SECONDARY_SWATCHES[rng.randi_range(0, COAT_SECONDARY_SWATCHES.size() - 1)]["c"] as Color
		_active_config["body_trim"] = PATTERN_COLOR_SWATCHES[rng.randi_range(0, PATTERN_COLOR_SWATCHES.size() - 1)]["c"] as Color
		_active_config["muzzle_color"] = COAT_SECONDARY_SWATCHES[rng.randi_range(0, COAT_SECONDARY_SWATCHES.size() - 1)]["c"] as Color
		_active_config["paw_tips_color"] = PAW_TIPS_SWATCHES[rng.randi_range(0, PAW_TIPS_SWATCHES.size() - 1)]["c"] as Color
		_active_config["fur_collar_color"] = COAT_SECONDARY_SWATCHES[rng.randi_range(0, COAT_SECONDARY_SWATCHES.size() - 1)]["c"] as Color
		_active_config["stocking_height"] = snappedf(rng.randf_range(0.15, 0.70), 0.02)
		_active_config["surface_texture"] = rng.randi_range(0, 5)
		_active_config["wing_surface_texture"] = rng.randi_range(-1, 5)
		_active_config["texture_relief"] = snappedf(rng.randf_range(0.50, 0.90), 0.02)
		var pat_i: int = rng.randi_range(0, 9)
		_active_config["pattern_style"] = pat_i
		_active_config["pattern_color"] = PATTERN_COLOR_SWATCHES[rng.randi_range(0, PATTERN_COLOR_SWATCHES.size() - 1)]["c"] as Color
		_active_config["pattern_intensity"] = 0.0 if pat_i == 0 else snappedf(rng.randf_range(0.35, 0.85), 0.02)
		_active_config["pattern_scale"] = snappedf(rng.randf_range(0.75, 1.35), 0.05)
		_active_config["wing_pattern_enabled"] = rng.randf() > 0.25
		var msw: Dictionary = MANE_SWATCHES[rng.randi_range(0, MANE_SWATCHES.size() - 1)]
		_active_config["mane_root"] = msw["root"] as Color
		_active_config["mane_tip"] = msw["tip"] as Color
		var wsw: Dictionary = WING_PALETTE_SWATCHES[rng.randi_range(0, WING_PALETTE_SWATCHES.size() - 1)]
		_active_config["wing_primary"] = wsw["p"] as Color
		_active_config["wing_secondary"] = wsw["s"] as Color
		_active_config["wing_tips"] = wsw["t"] as Color
		var esw: Dictionary = EYE_SWATCHES[rng.randi_range(0, EYE_SWATCHES.size() - 1)]
		_active_config["eye_top"] = esw["top"] as Color
		_active_config["eye_bottom"] = esw["bot"] as Color
		_active_config["iris_style"] = rng.randi_range(0, IRIS_STYLE_LABELS.size() - 1)
		var asw: Dictionary = ACCENT_SWATCHES[rng.randi_range(0, ACCENT_SWATCHES.size() - 1)]
		_active_config["accent_primary"] = asw["p"] as Color
		_active_config["accent_secondary"] = asw["s"] as Color

	if scope_id == "tack" or scope_id == "all":
		var tsw: Dictionary = TACK_PRESETS[rng.randi_range(0, TACK_PRESETS.size() - 1)]
		_active_config["show_tack"] = true
		_active_config["tack_primary"] = tsw["p"] as Color
		_active_config["tack_secondary"] = tsw["s"] as Color
		_active_config["tack_trim"] = tsw["t"] as Color

	_commit_config_change()
	_populate_active_content()
	_sync_ui_from_config()
	_set_toast(
		"Randomized Coat & Mane!" if scope_id == "coat"
		else ("Randomized Saddle & Tack!" if scope_id == "tack" else "Randomized all royal steed colors!")
	)


func _on_randomize_pressed() -> void:
	_randomize_scoped("all")


func _on_reset_pressed() -> void:
	_push_undo_snapshot()
	var defaults: Dictionary = _default_config_for(_active_mount_data)
	_active_config = defaults.duplicate(true)
	if _mounts_profile != null and _mounts_profile.has_method("reset_mount_config"):
		_mounts_profile.call("reset_mount_config", _active_mount_id, defaults)
	_commit_config_change()
	_populate_active_content()
	_sync_ui_from_config()
	_set_toast("Reset %s to canonical royal colors." % (String(_active_mount_data.get("display_name")) if _active_mount_data != null else "mount"))


func _on_save_pressed() -> void:
	var dname: String = String(_active_mount_data.get("display_name")) if _active_mount_data != null else String(_active_mount_id)
	if not _is_mount_owned_now(_active_mount_id):
		_set_toast("%s is locked — cannot equip or save in Standard mode." % dname)
		return
	if _mounts_profile != null:
		if _active_domain == 0:
			_mounts_profile.set("equipped_ground_mount_id", _active_mount_id)
		else:
			_mounts_profile.set("equipped_flying_mount_id", _active_mount_id)
		if _mounts_profile.has_method("set_mount_config"):
			_mounts_profile.call("set_mount_config", _active_mount_id, _active_config)
	var sm: Node = get_node_or_null("/root/SaveManager")
	var err: Error = ERR_UNAVAILABLE
	if sm != null and sm.has_method("save_mounts_profile"):
		err = sm.call("save_mounts_profile", _mounts_profile) as Error
	var dom_lbl: String = "Terrestrial" if _active_domain == 0 else "Flying"
	if err == OK:
		var rejected_m: Array[String] = sm.get("last_unsaved_mount_ids") as Array[String] if sm != null else [] as Array[String]
		if not rejected_m.is_empty():
			_set_toast("Locked mount not saved in Standard mode.")
		else:
			_mark_dirty(false)
			_set_toast("Equipped %s (%s) & saved!" % [dname, dom_lbl])
	else:
		_set_toast("Save failed (error %d)." % err)


func _set_toast(msg: String) -> void:
	if _toast_label != null:
		_toast_label.text = msg
	if _toast_panel != null and _ui_ready and not _ui_hidden:
		_toast_panel.visible = true
		_toast_panel.modulate.a = 1.0
		_toast_timer = 2.4


func hide_toast_immediate() -> void:
	_toast_timer = 0.0
	if _toast_panel != null:
		_toast_panel.visible = false
		_toast_panel.modulate.a = 1.0


func _sync_ui_from_config() -> void:
	_suppress_callbacks = true
	_refresh_card_group("mount", _active_mount_id)
	_refresh_surface_texture_buttons()
	_refresh_wing_surface_texture_buttons()
	_refresh_pattern_buttons()
	_refresh_wing_pattern_toggle()
	_set_slider_val("texture_relief", float(_active_config.get("texture_relief", 0.68)))
	_set_slider_val("pattern_intensity", float(_active_config.get("pattern_intensity", 0.0)))
	_set_slider_val("pattern_scale", float(_active_config.get("pattern_scale", 1.0)))
	_set_slider_val("stocking_height", float(_active_config.get("stocking_height", 0.35)))
	for ck: String in [
		"body_primary", "body_secondary", "body_trim",
		"muzzle_color", "paw_tips_color", "pattern_color",
		"wing_primary", "wing_secondary", "wing_tips",
		"mane_root", "mane_tip", "fur_collar_color",
		"eye_top", "eye_bottom",
		"accent_primary", "accent_secondary",
		"tack_primary", "tack_secondary", "tack_trim"
	]:
		_set_picker_val(ck, _cfg_color(ck))
	_refresh_iris_buttons()
	_suppress_callbacks = false


func _refresh_surface_texture_buttons() -> void:
	if _surface_tex_btns.is_empty():
		return
	var cur: int = clampi(int(_active_config.get("surface_texture", 1)), 0, 5)
	for k: Variant in _surface_tex_btns.keys():
		var sidx: int = int(k)
		var b: Button = _surface_tex_btns[k] as Button
		if is_instance_valid(b):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, sidx == cur, _font_sans, 11)


func _refresh_wing_surface_texture_buttons() -> void:
	if _wing_surface_tex_btns.is_empty():
		return
	var cur: int = clampi(int(_active_config.get("wing_surface_texture", -1)), -1, 5)
	for k: Variant in _wing_surface_tex_btns.keys():
		var widx: int = int(k)
		var b: Button = _wing_surface_tex_btns[k] as Button
		if is_instance_valid(b):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, widx == cur, _font_sans, 10)


func _refresh_pattern_buttons() -> void:
	if _pattern_btns.is_empty():
		return
	var cur: int = clampi(int(_active_config.get("pattern_style", 0)), 0, 9)
	for k: Variant in _pattern_btns.keys():
		var pidx: int = int(k)
		var b: Button = _pattern_btns[k] as Button
		if is_instance_valid(b):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, pidx == cur, _font_sans, 11 if pidx == 0 else 10)


func _refresh_wing_pattern_toggle() -> void:
	if _wing_pattern_toggle_btn == null or not is_instance_valid(_wing_pattern_toggle_btn):
		return
	var wp_on: bool = bool(_active_config.get("wing_pattern_enabled", true))
	_wing_pattern_toggle_btn.text = "[✓] Apply Pattern to Wings" if wp_on else "[ ] Apply Pattern to Wings"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_wing_pattern_toggle_btn, wp_on, _font_sans, 10)


func _set_slider_val(key: String, val: float) -> void:
	if _sliders.has(key):
		(_sliders[key] as HSlider).value = val
	if _slider_labels.has(key):
		(_slider_labels[key] as Label).text = "%.2f" % val


func _set_picker_val(key: String, col: Color) -> void:
	if _pickers.has(key):
		(_pickers[key] as ColorPickerButton).color = col
	if _picker_core_styles.has(key):
		(_picker_core_styles[key] as StyleBoxFlat).bg_color = col


func _refresh_iris_buttons() -> void:
	if _iris_style_btns.is_empty():
		return
	var cur: int = clampi(int(_active_config.get("iris_style", 0)), 0, _iris_style_btns.size() - 1)
	for i: int in range(_iris_style_btns.size()):
		var b: Button = _iris_style_btns[i]
		if is_instance_valid(b):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, i == cur, _font_sans, 11)


func _refresh_card_group(group_key: String, selected_id: Variant) -> void:
	if not _card_overlays.has(group_key):
		return
	var grp: Dictionary = _card_overlays[group_key] as Dictionary
	for k: Variant in grp.keys():
		var entry: Dictionary = grp[k] as Dictionary
		var bg_p: Panel = entry["bg"] as Panel
		var cap_l: Label = entry["lbl"] as Label
		var is_sel: bool = (k == selected_id)
		if is_instance_valid(bg_p):
			bg_p.add_theme_stylebox_override(
				"panel",
				RoyalAtelierThemeBuilder.make_glass_box(
					RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BG if is_sel else RoyalAtelierThemeBuilder.GLASS_CARD_BG,
					RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BORDER if is_sel else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
					2 if is_sel else 1,
					8,
					0.0,
					0.0
				)
			)
		if is_instance_valid(cap_l):
			cap_l.add_theme_color_override("font_color", COL_GOLD_TEXT if is_sel else COL_IVORY_TEXT)


func _set_ui_hidden(hidden: bool) -> void:
	_ui_hidden = hidden
	_close_popovers()
	if _top_nav_bar != null:
		_top_nav_bar.visible = not hidden
	if _left_card != null:
		_left_card.visible = not hidden
	if _stage_bar_panel != null:
		_stage_bar_panel.visible = not hidden
	if _nameplate_panel != null:
		_nameplate_panel.visible = not hidden
	if _toast_panel != null and hidden:
		_toast_panel.visible = false
	if _studio_drawer != null and hidden:
		_studio_drawer.visible = false
	if _unhide_btn != null:
		_unhide_btn.visible = hidden
	_update_h_offset()


# =============================================================================
# Atmosphere Stage & Unified 3-Tab Studio Drawer (1:1 Parity with Royal Persona)
# =============================================================================
func _setup_atmosphere_stage() -> void:
	for legacy_name: String in [
		"AtelierFloor", "AtelierBackWall", "AtelierWainscoting", "AtelierGoldDado",
		"StainedGlassLeft", "StainedGlassRight", "ColumnLeft", "ColumnRight",
		"DraperyLeft", "DraperyRight", "AtelierArchBeam"
	]:
		var ln: Node3D = get_node_or_null(legacy_name) as Node3D
		if ln != null:
			ln.visible = false
			if ln is GeometryInstance3D:
				(ln as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var ped_marble: MeshInstance3D = get_node_or_null("PedestalMarble") as MeshInstance3D
	if ped_marble != null:
		var m_mat: StandardMaterial3D = StandardMaterial3D.new()
		m_mat.albedo_color = Color(0.88, 0.83, 0.78, 1.0)
		m_mat.roughness = 0.45
		ped_marble.set_surface_override_material(0, m_mat)
	var ped_rim: MeshInstance3D = get_node_or_null("PedestalGoldRim") as MeshInstance3D
	if ped_rim != null:
		var g_mat: StandardMaterial3D = StandardMaterial3D.new()
		g_mat.albedo_color = Color(0.74, 0.58, 0.28, 1.0)
		g_mat.metallic = 0.72
		g_mat.roughness = 0.28
		ped_rim.set_surface_override_material(0, g_mat)
	for ring_name: String in ["PedestalMagicRingOuter", "PedestalMagicRingInner"]:
		var ring: MeshInstance3D = get_node_or_null(ring_name) as MeshInstance3D
		if ring != null:
			var r_mat: StandardMaterial3D = StandardMaterial3D.new()
			r_mat.albedo_color = Color(0.95, 0.78, 0.38, 1.0)
			r_mat.metallic = 0.80
			r_mat.roughness = 0.22
			r_mat.emission_enabled = true
			r_mat.emission = Color(0.96, 0.76, 0.34, 1.0)
			r_mat.emission_energy_multiplier = 0.78
			ring.set_surface_override_material(0, r_mat)
	var ped_shadow: MeshInstance3D = get_node_or_null("PedestalContactShadow") as MeshInstance3D
	if ped_shadow != null:
		ped_shadow.visible = false

	_stage_backdrop = RoyalStageBackdrop.new()
	_stage_backdrop.name = "RoyalStageBackdrop"
	add_child(_stage_backdrop)
	_stage_backdrop.configure_stage(-0.168, Vector2(0.0, 0.0), Vector3(0.0, 0.0, 1.95))
	if _camera != null:
		_stage_backdrop.attach_screen_crease_pass(_camera)


func _build_studio_drawer() -> void:
	_studio_drawer = PanelContainer.new()
	_studio_drawer.anchor_left = 1.0
	_studio_drawer.anchor_top = 0.0
	_studio_drawer.anchor_right = 1.0
	_studio_drawer.anchor_bottom = 1.0
	_studio_drawer.offset_left = -456.0
	_studio_drawer.offset_top = 62.0
	_studio_drawer.offset_right = -24.0
	_studio_drawer.offset_bottom = -18.0
	_studio_drawer.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(16.0, 14.0, true))
	_studio_drawer.visible = false
	_root_control.add_child(_studio_drawer)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 9)
	_studio_drawer.add_child(root_vb)

	var hdr_hb: HBoxContainer = HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 4)
	root_vb.add_child(hdr_hb)
	_studio_tab_btns.clear()
	var st_labels: PackedStringArray = PackedStringArray(["Lighting", "Wind & Cloth", "Graphics"])
	for sti: int in range(st_labels.size()):
		var cap_sti: int = sti
		var sb: Button = Button.new()
		sb.text = st_labels[sti]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 32)
		sb.pressed.connect(func() -> void: set_studio_tab(cap_sti))
		hdr_hb.add_child(sb)
		_studio_tab_btns.append(sb)

	var close_b: Button = Button.new()
	close_b.text = "✕"
	close_b.custom_minimum_size = Vector2(30, 30)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(close_b, false, _font_sans, 12, true)
	close_b.pressed.connect(func() -> void: set_studio_drawer_open(false))
	hdr_hb.add_child(close_b)

	var dscroll: ScrollContainer = ScrollContainer.new()
	dscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(dscroll)

	var body_vb: VBoxContainer = VBoxContainer.new()
	body_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_vb.add_theme_constant_override("separation", 10)
	dscroll.add_child(body_vb)

	# --- STUDIO TAB 0: LIGHTING & 9 ROYAL WORLDS ---
	_studio_lighting_box = VBoxContainer.new()
	_studio_lighting_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_studio_lighting_box.add_theme_constant_override("separation", 9)
	body_vb.add_child(_studio_lighting_box)

	_studio_lighting_box.add_child(RoyalAtelierThemeBuilder.make_section_header("Atmosphere Worlds (9)", _font_sans))
	var pgrid: GridContainer = GridContainer.new()
	pgrid.columns = 2
	pgrid.add_theme_constant_override("h_separation", 6)
	pgrid.add_theme_constant_override("v_separation", 6)
	_studio_lighting_box.add_child(pgrid)
	_atmo_preset_btns.clear()
	for pr: Dictionary in RoyalStageBackdrop.WORLD_PRESETS:
		var pid: String = String(pr["id"])
		var pbtn: Button = Button.new()
		pbtn.text = String(pr["short_label"])
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.custom_minimum_size = Vector2(0, 30)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(pbtn, false, _font_sans, 12)
		pbtn.pressed.connect(func() -> void: apply_atmosphere_preset(pid))
		pgrid.add_child(pbtn)
		_atmo_preset_btns[pid] = pbtn

	_studio_lighting_box.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_studio_lighting_box.add_child(RoyalAtelierThemeBuilder.make_section_header("Cinematography", _font_sans))
	var sgrid: GridContainer = _make_slider_grid(2)
	_studio_lighting_box.add_child(sgrid)
	_atmo_sliders.clear()
	_atmo_slider_lbls.clear()
	_add_atmo_slider(sgrid, "sun_yaw", "Sun Angle", -180.0, 180.0, 1.0, func(v: float) -> void:
		_atmo_sun_yaw = v
		_apply_atmosphere_state()
	)
	_add_atmo_slider(sgrid, "sun_pitch", "Sun Elevation", -5.0, 70.0, 1.0, func(v: float) -> void:
		_atmo_sun_pitch = v
		_apply_atmosphere_state()
	)
	_add_atmo_slider(sgrid, "rim", "Rim Backlight", 0.0, 1.6, 0.02, func(v: float) -> void:
		_atmo_rim = v
		_apply_atmosphere_state()
	)
	_add_atmo_slider(sgrid, "shade", "Shade Contrast", 0.3, 1.4, 0.02, func(v: float) -> void:
		_atmo_shade = v
		_apply_atmosphere_state()
	)
	_add_atmo_slider(sgrid, "bloom", "Dreamy Bloom", 0.0, 1.0, 0.02, func(v: float) -> void:
		_atmo_bloom = v
		_apply_atmosphere_state()
	)
	_add_atmo_slider(sgrid, "dapple", "Dappled Komorebi", 0.0, 1.0, 0.02, func(v: float) -> void:
		_atmo_dapple = v
		_apply_atmosphere_state()
	)

	_studio_lighting_box.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_studio_lighting_box.add_child(RoyalAtelierThemeBuilder.make_section_header("Sunlight & Shadow Tints", _font_sans))
	_atmo_sun_dots_row = HBoxContainer.new()
	_atmo_sun_dots_row.add_theme_constant_override("separation", 7)
	_studio_lighting_box.add_child(_atmo_sun_dots_row)

	_atmo_shade_dots_row = HBoxContainer.new()
	_atmo_shade_dots_row.add_theme_constant_override("separation", 7)
	_studio_lighting_box.add_child(_atmo_shade_dots_row)
	_rebuild_atmo_tint_rows()

	# --- STUDIO TAB 1: STAGE 3D WIND & RIDER CLOTH PRESETS ---
	_studio_wind_cloth_box = VBoxContainer.new()
	_studio_wind_cloth_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_studio_wind_cloth_box.add_theme_constant_override("separation", 9)
	_studio_wind_cloth_box.visible = false
	body_vb.add_child(_studio_wind_cloth_box)
	_build_wind_and_cloth_tab(_studio_wind_cloth_box)

	# --- STUDIO TAB 2: GRAPHICS & PERFORMANCE (1:1 GraphicsManager Parity) ---
	_studio_graphics_box = VBoxContainer.new()
	_studio_graphics_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_studio_graphics_box.add_theme_constant_override("separation", 10)
	_studio_graphics_box.visible = false
	body_vb.add_child(_studio_graphics_box)
	_build_graphics_tab(_studio_graphics_box)

	set_studio_tab(0)


func _rebuild_atmo_tint_rows() -> void:
	if _atmo_sun_dots_row != null:
		for ch: Node in _atmo_sun_dots_row.get_children():
			_atmo_sun_dots_row.remove_child(ch)
			ch.queue_free()
		var slbl: Label = Label.new()
		slbl.text = "Sun"
		slbl.custom_minimum_size = Vector2(52, 0)
		_apply_sans(slbl, 12, COL_MUTED_TEXT)
		_atmo_sun_dots_row.add_child(slbl)
		for sw: Dictionary in RoyalStageBackdrop.SUN_TINT_SWATCHES:
			var sc: Color = sw["col"] as Color
			var is_sel: bool = _colors_close(sc, _atmo_sun_color)
			_atmo_sun_dots_row.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
				sc, sc, false, is_sel, String(sw["name"]),
				func() -> void:
					_atmo_sun_color = sc
					_atmo_rim_color = sc.lerp(Color(1.0, 0.96, 0.90, 1.0), 0.35)
					_apply_atmosphere_state()
					_rebuild_atmo_tint_rows()
			))
	if _atmo_shade_dots_row != null:
		for ch: Node in _atmo_shade_dots_row.get_children():
			_atmo_shade_dots_row.remove_child(ch)
			ch.queue_free()
		var shlbl: Label = Label.new()
		shlbl.text = "Shade"
		shlbl.custom_minimum_size = Vector2(52, 0)
		_apply_sans(shlbl, 12, COL_MUTED_TEXT)
		_atmo_shade_dots_row.add_child(shlbl)
		for sw: Dictionary in RoyalStageBackdrop.SHADOW_MOOD_SWATCHES:
			var shc: Color = sw["col"] as Color
			var is_sel: bool = _colors_close(shc, _atmo_shadow_color)
			_atmo_shade_dots_row.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
				shc, shc, false, is_sel, String(sw["name"]),
				func() -> void:
					_atmo_shadow_color = shc
					_apply_atmosphere_state()
					_rebuild_atmo_tint_rows()
			))


func _build_wind_and_cloth_tab(parent: VBoxContainer) -> void:
	parent.add_child(RoyalAtelierThemeBuilder.make_section_header("Stage 3D Wind Vector (Mount & Rider)", _font_sans))

	var qw_hb: HBoxContainer = HBoxContainer.new()
	qw_hb.add_theme_constant_override("separation", 5)
	parent.add_child(qw_hb)
	_wind_preset_btns.clear()
	for wp: Array in [["Calm", 0.0, 0.0], ["Breeze", 10.0, 12.0], ["Gale", 18.0, 18.0], ["Storm", 25.0, 24.0]]:
		var wtitle: String = String(wp[0])
		var wspd: float = float(wp[1])
		var whor: float = float(wp[2])
		var wb: Button = Button.new()
		wb.text = wtitle
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wb.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(wb, wspd == 0.0, _font_sans, 11)
		wb.pressed.connect(func() -> void:
			set_wind_vector_ui(wspd, whor, 0.0)
		)
		qw_hb.add_child(wb)
		_wind_preset_btns.append(wb)

	var gust_btn: Button = Button.new()
	gust_btn.text = "Wind Gust"
	gust_btn.custom_minimum_size = Vector2(82, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(gust_btn, false, _font_sans, 11)
	gust_btn.pressed.connect(func() -> void:
		if _mount_char != null and _mount_char.has_method("trigger_wind_gust"):
			_mount_char.call("trigger_wind_gust", 1.8)
		_set_toast("Royal wind gust applied!")
	)
	qw_hb.add_child(gust_btn)

	var jump_btn: Button = Button.new()
	jump_btn.text = "Jump"
	jump_btn.custom_minimum_size = Vector2(68, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(jump_btn, false, _font_sans, 11)
	jump_btn.pressed.connect(func() -> void:
		if _mount_char != null and _mount_char.has_method("trigger_jump_billow"):
			_mount_char.call("trigger_jump_billow")
		_set_toast("Royal leap & fur billow triggered!")
	)
	qw_hb.add_child(jump_btn)

	var wind_grid: GridContainer = GridContainer.new()
	wind_grid.columns = 3
	wind_grid.add_theme_constant_override("h_separation", 8)
	parent.add_child(wind_grid)

	var str_vb: VBoxContainer = VBoxContainer.new()
	str_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	str_vb.add_theme_constant_override("separation", 2)
	wind_grid.add_child(str_vb)
	_wind_strength_lbl = Label.new()
	_wind_strength_lbl.text = "Wind: 0.0 m/s"
	_apply_sans(_wind_strength_lbl, 11, COL_IVORY_TEXT)
	str_vb.add_child(_wind_strength_lbl)
	_wind_strength_sl = HSlider.new()
	_wind_strength_sl.min_value = 0.0
	_wind_strength_sl.max_value = 28.0
	_wind_strength_sl.step = 0.5
	_wind_strength_sl.value = 0.0
	_wind_strength_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.style_glass_slider(_wind_strength_sl)
	_wind_strength_sl.value_changed.connect(func(v: float) -> void:
		_wind_strength_val = v
		_apply_wind_vector_sliders()
	)
	str_vb.add_child(_wind_strength_sl)

	var hor_vb: VBoxContainer = VBoxContainer.new()
	hor_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hor_vb.add_theme_constant_override("separation", 2)
	wind_grid.add_child(hor_vb)
	_wind_horiz_lbl = Label.new()
	_wind_horiz_lbl.text = "Horiz: +0°"
	_apply_sans(_wind_horiz_lbl, 11, COL_IVORY_TEXT)
	hor_vb.add_child(_wind_horiz_lbl)
	_wind_horiz_sl = HSlider.new()
	_wind_horiz_sl.min_value = -180.0
	_wind_horiz_sl.max_value = 180.0
	_wind_horiz_sl.step = 5.0
	_wind_horiz_sl.value = 0.0
	_wind_horiz_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.style_glass_slider(_wind_horiz_sl)
	_wind_horiz_sl.value_changed.connect(func(v: float) -> void:
		_wind_horiz_val = v
		_apply_wind_vector_sliders()
	)
	hor_vb.add_child(_wind_horiz_sl)

	var vrt_vb: VBoxContainer = VBoxContainer.new()
	vrt_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vrt_vb.add_theme_constant_override("separation", 2)
	wind_grid.add_child(vrt_vb)
	_wind_vert_lbl = Label.new()
	_wind_vert_lbl.text = "Vert: +0°"
	_apply_sans(_wind_vert_lbl, 11, COL_IVORY_TEXT)
	vrt_vb.add_child(_wind_vert_lbl)
	_wind_vert_sl = HSlider.new()
	_wind_vert_sl.min_value = -45.0
	_wind_vert_sl.max_value = 45.0
	_wind_vert_sl.step = 1.0
	_wind_vert_sl.value = 0.0
	_wind_vert_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.style_glass_slider(_wind_vert_sl)
	_wind_vert_sl.value_changed.connect(func(v: float) -> void:
		_wind_vert_val = v
		_apply_wind_vector_sliders()
	)
	vrt_vb.add_child(_wind_vert_sl)

	parent.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	parent.add_child(RoyalAtelierThemeBuilder.make_section_header("Seated Rider Cloth Physics Presets", _font_sans))

	var preset_grid: GridContainer = GridContainer.new()
	preset_grid.columns = 3
	preset_grid.add_theme_constant_override("h_separation", 5)
	preset_grid.add_theme_constant_override("v_separation", 5)
	parent.add_child(preset_grid)
	_rider_cloth_preset_btns.clear()
	for pi: int in range(ClothMaterialPhysicsConfig.PRESET_IDS.size()):
		var pid: String = ClothMaterialPhysicsConfig.PRESET_IDS[pi]
		var pname: String = ClothMaterialPhysicsConfig.PRESET_DISPLAY_NAMES[pi]
		var pdesc: String = ClothMaterialPhysicsConfig.PRESET_DESCRIPTIONS[pi]
		var pb: Button = Button.new()
		pb.text = pname
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(0, 28)
		pb.tooltip_text = pdesc
		RoyalAtelierThemeBuilder.apply_glass_pill_button(pb, pid == _active_rider_cloth_preset, _font_sans, 11)
		pb.pressed.connect(func() -> void:
			if not _preview_rider:
				set_rider_preview(true)
			_apply_rider_cloth_preset(pid, true)
		)
		preset_grid.add_child(pb)
		_rider_cloth_preset_btns[pid] = pb

	_rider_cloth_desc_lbl = Label.new()
	_rider_cloth_desc_lbl.text = ClothMaterialPhysicsConfig.PRESET_DESCRIPTIONS[0]
	_rider_cloth_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_sans(_rider_cloth_desc_lbl, 11, COL_MUTED_TEXT)
	parent.add_child(_rider_cloth_desc_lbl)


func _apply_rider_cloth_preset(preset_id: String, show_feedback: bool) -> void:
	_active_rider_cloth_preset = preset_id
	if _mount_char != null and _mount_char.has_method("get_rider_character"):
		var rchar: PrincessCharacter = _mount_char.call("get_rider_character") as PrincessCharacter
		if rchar != null and is_instance_valid(rchar):
			rchar.get_cloth_physics_config().apply_preset(preset_id)
			rchar.get_cloth_physics_config().save_overrides()
	for pid: Variant in _rider_cloth_preset_btns.keys():
		var pb: Button = _rider_cloth_preset_btns[pid] as Button
		RoyalAtelierThemeBuilder.apply_glass_pill_button(pb, String(pid) == _active_rider_cloth_preset, _font_sans, 11)
	if _rider_cloth_desc_lbl != null:
		_rider_cloth_desc_lbl.text = ClothMaterialPhysicsConfig.get_preset_description(preset_id)
	if show_feedback:
		var p_idx: int = ClothMaterialPhysicsConfig.get_preset_index(preset_id)
		var p_name: String = ClothMaterialPhysicsConfig.PRESET_DISPLAY_NAMES[p_idx] if p_idx >= 0 else preset_id
		_set_toast("Rider Cloth Preset: %s" % p_name)


func _apply_wind_vector_sliders() -> void:
	if _wind_strength_lbl != null:
		_wind_strength_lbl.text = "Wind: %.1f m/s" % _wind_strength_val
	if _wind_horiz_lbl != null:
		var hs: String = "+" if _wind_horiz_val >= 0.0 else ""
		_wind_horiz_lbl.text = "Horiz: %s%.0f°" % [hs, _wind_horiz_val]
	if _wind_vert_lbl != null:
		var vs: String = "+" if _wind_vert_val >= 0.0 else ""
		_wind_vert_lbl.text = "Vert: %s%.0f°" % [vs, _wind_vert_val]
	if _mount_char != null and _mount_char.has_method("set_wind_vector"):
		_mount_char.call("set_wind_vector", _wind_strength_val, _wind_horiz_val, _wind_vert_val)
	var targets: PackedFloat32Array = PackedFloat32Array([0.0, 10.0, 18.0, 25.0])
	for wi: int in range(mini(_wind_preset_btns.size(), targets.size())):
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_wind_preset_btns[wi], absf(_wind_strength_val - targets[wi]) < 1.2, _font_sans, 11)


func set_wind_vector_ui(strength_mps: float, horiz_deg: float, vert_deg: float) -> void:
	_wind_strength_val = clampf(strength_mps, 0.0, 28.0)
	_wind_horiz_val = clampf(horiz_deg, -180.0, 180.0)
	_wind_vert_val = clampf(vert_deg, -45.0, 45.0)
	if _wind_strength_sl != null:
		_wind_strength_sl.set_value_no_signal(_wind_strength_val)
	if _wind_horiz_sl != null:
		_wind_horiz_sl.set_value_no_signal(_wind_horiz_val)
	if _wind_vert_sl != null:
		_wind_vert_sl.set_value_no_signal(_wind_vert_val)
	_apply_wind_vector_sliders()


func _build_graphics_tab(parent: VBoxContainer) -> void:
	_studio_settings_panel = RoyalSettingsPanel.new()
	_studio_settings_panel.name = "StudioGraphicsPanel"
	parent.add_child(_studio_settings_panel)
	_studio_settings_panel.setup_compact_studio_tab(_font_sans)
	_studio_settings_panel.toast_requested.connect(_set_toast)
	_sync_graphics_ui()


func _sync_graphics_ui() -> void:
	if _studio_settings_panel != null:
		_studio_settings_panel.sync_from_managers()
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and _key_light != null and gm.has_method("are_directional_shadows_enabled"):
		_key_light.shadow_enabled = bool(gm.call("are_directional_shadows_enabled"))
	if gm != null and _world_env != null and _world_env.environment != null and gm.has_method("apply_bloom_to_environment"):
		gm.call("apply_bloom_to_environment", _world_env.environment)


func set_studio_tab(tab_idx: int) -> void:
	_studio_tab = clampi(tab_idx, 0, 2)
	for i: int in range(_studio_tab_btns.size()):
		RoyalAtelierThemeBuilder.apply_underline_subtab(_studio_tab_btns[i], i == _studio_tab, false, _font_sans, 12)
	if _studio_lighting_box != null:
		_studio_lighting_box.visible = (_studio_tab == 0)
	if _studio_wind_cloth_box != null:
		_studio_wind_cloth_box.visible = (_studio_tab == 1)
	if _studio_graphics_box != null:
		_studio_graphics_box.visible = (_studio_tab == 2)
	if _studio_tab == 2:
		_sync_graphics_ui()


func set_studio_drawer_open(open: bool, tab_idx: int = -1) -> void:
	_close_popovers()
	if not open and _studio_settings_panel != null:
		_studio_settings_panel.close_dropdown()
	if tab_idx >= 0:
		set_studio_tab(tab_idx)
	if _studio_drawer != null:
		_studio_drawer.visible = open and (not _ui_hidden)
	if _studio_toggle_btn != null:
		_studio_toggle_btn.text = "Studio ▴" if open else "Studio ▾"
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_studio_toggle_btn, open, _font_sans, 12, not open)
	_update_h_offset()


func set_atmosphere_drawer_open(open: bool) -> void:
	set_studio_drawer_open(open, 0)


func _add_atmo_slider(parent: GridContainer, key: String, label_text: String, min_v: float, max_v: float, step_v: float, on_change: Callable) -> void:
	var cell: VBoxContainer = VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 2)
	parent.add_child(cell)
	var top_hb: HBoxContainer = HBoxContainer.new()
	cell.add_child(top_hb)
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(lbl, 11, COL_IVORY_TEXT)
	top_hb.add_child(lbl)
	var val_lbl: Label = Label.new()
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_apply_sans(val_lbl, 11, COL_GOLD_ACCENT)
	top_hb.add_child(val_lbl)
	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.style_glass_slider(sl)
	cell.add_child(sl)
	sl.value_changed.connect(func(v: float) -> void:
		val_lbl.text = ("%.0f°" % v) if (key == "sun_yaw" or key == "sun_pitch") else ("%.2f" % v)
		if not _suppress_callbacks:
			on_change.call(v)
	)
	_atmo_sliders[key] = sl
	_atmo_slider_lbls[key] = val_lbl


func apply_atmosphere_preset(preset_id: String) -> void:
	var idx: int = RoyalStageBackdrop.find_preset_index(preset_id)
	var chosen: Dictionary = RoyalStageBackdrop.get_preset_by_index(idx)
	_atmo_preset_id = String(chosen["id"])
	_atmo_is_twilight = bool(chosen.get("is_twilight_cinema", false))
	_atmo_sun_yaw = float(chosen["yaw"])
	_atmo_sun_pitch = float(chosen["pitch"])
	_atmo_rim = float(chosen["rim"])
	_atmo_shade = float(chosen["shade"])
	_atmo_bloom = float(chosen["bloom"])
	_atmo_dapple = float(chosen["dapple"])
	_atmo_sun_color = chosen["sun"] as Color
	_atmo_shadow_color = chosen["shadow"] as Color
	_atmo_rim_color = chosen["rim_col"] as Color
	_atmo_ambient_color = chosen["amb"] as Color
	_atmo_ambient_energy = float(chosen["amb_e"])
	_atmo_key_energy = float(chosen["key_e"])
	_atmo_wall_color = chosen["sky_top"] as Color
	_atmo_hemi_sky = chosen["sky_top"] as Color
	_atmo_hemi_ground = chosen["floor_tint"] as Color

	var rim_node: OmniLight3D = get_node_or_null("StageRimGlow") as OmniLight3D
	if _stage_backdrop != null:
		_stage_backdrop.apply_world(_atmo_preset_id, _world_env, _key_light, rim_node, _mount_char)

	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("set_active_atmosphere_id"):
		sm.call("set_active_atmosphere_id", _atmo_preset_id)

	_sync_atmosphere_ui()
	_rebuild_atmo_tint_rows()
	_apply_atmosphere_state()
	if _ui_ready:
		_set_toast("Atmosphere: %s" % String(chosen["label"]))


func _sync_atmosphere_ui() -> void:
	var prev_sup: bool = _suppress_callbacks
	_suppress_callbacks = true
	var vals: Dictionary = {
		"sun_yaw": _atmo_sun_yaw, "sun_pitch": _atmo_sun_pitch,
		"rim": _atmo_rim, "shade": _atmo_shade,
		"bloom": _atmo_bloom, "dapple": _atmo_dapple,
	}
	for k: String in vals.keys():
		if _atmo_sliders.has(k):
			var v: float = float(vals[k])
			(_atmo_sliders[k] as HSlider).value = v
			if _atmo_slider_lbls.has(k):
				(_atmo_slider_lbls[k] as Label).text = ("%.0f°" % v) if (k == "sun_yaw" or k == "sun_pitch") else ("%.2f" % v)

	for dict_ref: Dictionary in [_atmo_preset_btns, _quick_mood_btns]:
		for pid: Variant in dict_ref.keys():
			var b: Button = dict_ref[pid] as Button
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, String(pid) == _atmo_preset_id, _font_sans, 12)

	if _mood_dropdown_btn != null:
		var short_mood: String = "Lighting"
		for qm: Dictionary in RoyalStageBackdrop.QUICK_MOOD_PRESETS:
			if String(qm["id"]) == _atmo_preset_id:
				short_mood = String(qm["pill"])
				break
		if short_mood == "Lighting":
			var cidx: int = RoyalStageBackdrop.find_preset_index(_atmo_preset_id)
			var pr: Dictionary = RoyalStageBackdrop.get_preset_by_index(cidx)
			short_mood = String(pr.get("short_label", "Mood")).split(" ")[0]
		_mood_dropdown_btn.text = "%s ▾" % short_mood
	_suppress_callbacks = prev_sup


func _apply_atmosphere_state() -> void:
	if _key_light != null:
		_key_light.rotation_degrees = Vector3(-_atmo_sun_pitch, _atmo_sun_yaw, 0.0)
		_key_light.light_color = _atmo_sun_color
		_key_light.light_energy = _atmo_key_energy
	if _world_env != null and _world_env.environment != null:
		var env: Environment = _world_env.environment
		env.background_color = _atmo_wall_color.darkened(0.22)
		env.ambient_light_color = _atmo_ambient_color
		env.ambient_light_energy = _atmo_ambient_energy
		env.tonemap_exposure = 0.95 + _atmo_bloom * 0.08
		env.glow_enabled = (_atmo_bloom > 0.02)
		env.glow_normalized = true
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
		env.glow_hdr_threshold = 1.36
		env.glow_intensity = 0.16 + _atmo_bloom * 0.38
		env.glow_bloom = 0.03 + _atmo_bloom * 0.09
		env.fog_enabled = false

	var rim_node: OmniLight3D = get_node_or_null("StageRimGlow") as OmniLight3D
	if rim_node != null:
		rim_node.visible = false
		rim_node.light_energy = 0.0

	if _mount_char != null:
		if _mount_char.has_method("apply_atmosphere_params"):
			_mount_char.call(
				"apply_atmosphere_params",
				_atmo_rim,
				_atmo_rim_color,
				_atmo_shade,
				_atmo_shadow_color,
				_atmo_dapple,
				0.0,
				_atmo_is_twilight,
				_atmo_hemi_sky,
				_atmo_hemi_ground
			)
		elif _mount_char.has_method("apply_stage_atmosphere"):
			_mount_char.call("apply_stage_atmosphere", _atmo_rim, _atmo_rim_color, _atmo_shade, _atmo_shadow_color, _atmo_dapple)
		if _key_light != null and _mount_char.has_method("set_sun_direction"):
			_mount_char.call("set_sun_direction", -_key_light.global_transform.basis.z)
	if _stage_backdrop != null:
		_stage_backdrop.update_live_sun_lighting(_atmo_sun_yaw, _atmo_sun_pitch, _atmo_sun_color, _atmo_shadow_color)


# =============================================================================
# Refined Royal Glass Widget Factories
# =============================================================================
func _wire_horizontal_focus(btns: Array[Button]) -> void:
	if btns.size() < 2:
		return
	for i: int in range(btns.size()):
		var prev_i: int = (i - 1 + btns.size()) % btns.size()
		var next_i: int = (i + 1) % btns.size()
		btns[i].focus_neighbor_left = btns[i].get_path_to(btns[prev_i])
		btns[i].focus_neighbor_right = btns[i].get_path_to(btns[next_i])


func _apply_sans(lbl: Label, sz: int, col: Color) -> void:
	if _font_sans != null:
		lbl.add_theme_font_override("font", _font_sans)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)


func _make_card_grid(cols: int) -> GridContainer:
	var g: GridContainer = GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 7)
	g.add_theme_constant_override("v_separation", 7)
	return g


func _make_slider_grid(cols: int = 2) -> GridContainer:
	var g: GridContainer = GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 7)
	return g


func _make_dot_flow() -> HFlowContainer:
	var f: HFlowContainer = HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 7)
	f.add_theme_constant_override("v_separation", 7)
	return f


func _add_stat_bar(parent: VBoxContainer, label_text: String, norm_val: float) -> void:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	parent.add_child(hb)

	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(108, 0)
	_apply_sans(lbl, 11, COL_IVORY_TEXT)
	hb.add_child(lbl)

	var pb: ProgressBar = ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = 100.0
	pb.value = clampf(norm_val * 100.0, 5.0, 100.0)
	pb.show_percentage = false
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.custom_minimum_size = Vector2(0, 9)
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pb.add_theme_stylebox_override(
		"background",
		RoyalAtelierThemeBuilder.make_glass_box(Color(0.10, 0.06, 0.14, 0.90), RoyalAtelierThemeBuilder.GLASS_CARD_BORDER, 1, 4, 0.0, 0.0)
	)
	pb.add_theme_stylebox_override(
		"fill",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_GOLD_LINE * Color(1, 1, 1, 0.90), Color(0, 0, 0, 0), 0, 4, 0.0, 0.0)
	)
	hb.add_child(pb)

	var vlbl: Label = Label.new()
	vlbl.text = "%d" % int(roundf(clampf(norm_val * 100.0, 0.0, 100.0)))
	vlbl.custom_minimum_size = Vector2(28, 0)
	vlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_apply_sans(vlbl, 11, COL_GOLD_TEXT)
	hb.add_child(vlbl)


func _make_mount_portrait_card(label_text: String, card_png: String, group_key: String, item_id: Variant, is_elite: bool, on_click: Callable) -> Control:
	var wrap: Control = Control.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.custom_minimum_size = Vector2(118, 112)

	var bg: Panel = Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(
			RoyalAtelierThemeBuilder.GLASS_CARD_BG,
			RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
			1,
			8,
			0.0,
			0.0
		)
	)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(bg)

	# Edge-to-edge STRETCH_KEEP_ASPECT_COVERED eliminates empty dark sidebars on wide Elite cards!
	var portrait: TextureRect = TextureRect.new()
	portrait.texture = _card_tex(card_png)
	portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait.offset_left = 3.0
	portrait.offset_top = 3.0
	portrait.offset_right = -3.0
	portrait.offset_bottom = -23.0
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(portrait)

	var cap_bg: ColorRect = ColorRect.new()
	cap_bg.color = Color(0.07, 0.04, 0.09, 0.82)
	cap_bg.anchor_left = 0.0
	cap_bg.anchor_top = 1.0
	cap_bg.anchor_right = 1.0
	cap_bg.anchor_bottom = 1.0
	cap_bg.offset_left = 2.0
	cap_bg.offset_top = -23.0
	cap_bg.offset_right = -2.0
	cap_bg.offset_bottom = -2.0
	cap_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(cap_bg)

	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.offset_left = 3.0
	lbl.offset_right = -3.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_apply_sans(lbl, 11, COL_IVORY_TEXT)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_bg.add_child(lbl)

	if is_elite:
		var badge_bg: PanelContainer = PanelContainer.new()
		badge_bg.offset_left = 7.0
		badge_bg.offset_top = 6.0
		badge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_bg.add_theme_stylebox_override(
			"panel",
			RoyalAtelierThemeBuilder.make_glass_box(Color(0.11, 0.06, 0.14, 0.86), RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 4, 5.0, 1.0)
		)
		wrap.add_child(badge_bg)
		var badge: Label = Label.new()
		badge.text = "ELITE"
		_apply_sans(badge, 9, COL_GOLD_TEXT)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_bg.add_child(badge)

	if group_key == "mount" and item_id is StringName and not _is_mount_owned_now(item_id as StringName):
		portrait.modulate = Color(0.58, 0.56, 0.62, 0.88)
		var lock_bg: PanelContainer = PanelContainer.new()
		lock_bg.anchor_left = 1.0
		lock_bg.anchor_right = 1.0
		lock_bg.offset_left = -56.0
		lock_bg.offset_top = 6.0
		lock_bg.offset_right = -6.0
		lock_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock_bg.add_theme_stylebox_override(
			"panel",
			RoyalAtelierThemeBuilder.make_glass_box(Color(0.18, 0.06, 0.12, 0.90), Color(0.88, 0.52, 0.58, 0.85), 1, 4, 5.0, 1.0)
		)
		wrap.add_child(lock_bg)
		var lock_lbl: Label = Label.new()
		lock_lbl.text = "LOCKED"
		lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_apply_sans(lock_lbl, 9, Color(0.98, 0.72, 0.76, 1.0))
		lock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock_bg.add_child(lock_lbl)

	if not _card_overlays.has(group_key):
		_card_overlays[group_key] = {}
	(_card_overlays[group_key] as Dictionary)[item_id] = {"bg": bg, "lbl": lbl}

	var hit: Button = Button.new()
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.flat = true
	hit.tooltip_text = label_text
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var hov_st: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(Color(1, 1, 1, 0.07), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 8, 0.0, 0.0)
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("hover", hov_st)
	hit.add_theme_stylebox_override("pressed", hov_st)
	hit.add_theme_stylebox_override("focus", hov_st)
	hit.pressed.connect(on_click)
	wrap.add_child(hit)
	return wrap


func _make_pattern_card(label_text: String, pattern_idx: int, on_click: Callable) -> Control:
	var wrap: Control = Control.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.custom_minimum_size = Vector2(132, 62)

	var bg: Panel = Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_BG, RoyalAtelierThemeBuilder.GLASS_CARD_BORDER, 1, 8, 0.0, 0.0)
	)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(bg)

	var tex_rect: TextureRect = TextureRect.new()
	tex_rect.texture = _get_pattern_preview_tex(pattern_idx)
	tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	tex_rect.offset_left = 3.0
	tex_rect.offset_top = 3.0
	tex_rect.offset_right = -3.0
	tex_rect.offset_bottom = -22.0
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(tex_rect)

	var cap_bg: ColorRect = ColorRect.new()
	cap_bg.color = Color(0.07, 0.04, 0.09, 0.82)
	cap_bg.anchor_left = 0.0
	cap_bg.anchor_top = 1.0
	cap_bg.anchor_right = 1.0
	cap_bg.anchor_bottom = 1.0
	cap_bg.offset_left = 2.0
	cap_bg.offset_top = -22.0
	cap_bg.offset_right = -2.0
	cap_bg.offset_bottom = -2.0
	cap_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(cap_bg)

	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_sans(lbl, 11, COL_IVORY_TEXT)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_bg.add_child(lbl)

	if not _card_overlays.has("pattern"):
		_card_overlays["pattern"] = {}
	(_card_overlays["pattern"] as Dictionary)[pattern_idx] = {"bg": bg, "lbl": lbl}

	var hit: Button = Button.new()
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.flat = true
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var hov_st: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(Color(1, 1, 1, 0.07), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 8, 0.0, 0.0)
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("hover", hov_st)
	hit.add_theme_stylebox_override("pressed", hov_st)
	hit.add_theme_stylebox_override("focus", hov_st)
	hit.pressed.connect(on_click)
	wrap.add_child(hit)
	return wrap


func _get_pattern_preview_tex(pattern_idx: int) -> Texture2D:
	var key: String = "pat_prev_aa:%d" % pattern_idx
	if _art_cache.has(key):
		return _art_cache[key] as Texture2D
	var w: int = 256
	var h: int = 88
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var base_c: Color = Color(0.34, 0.19, 0.28, 1.0)
	var pat_c: Color = Color(0.95, 0.84, 0.54, 1.0)
	for y: int in range(h):
		var vy: float = float(y) / float(h - 1)
		for x: int in range(w):
			var vx: float = float(x) / float(w - 1)
			var c: Color = base_c.lerp(base_c.darkened(0.22), vy)
			var m: float = 0.0
			match pattern_idx:
				1:
					var blaze: float = 1.0 - smoothstep(0.055, 0.085, absf(vx - 0.5))
					var socks: float = smoothstep(0.68, 0.76, vy)
					m = maxf(blaze, socks)
				2:
					var col_i: int = int(floorf(vx * 7.0))
					var gx: float = fposmod(vx * 7.0, 1.0) - 0.5
					var gy: float = fposmod(vy * 3.0 + (0.5 if (col_i % 2) == 1 else 0.0), 1.0) - 0.5
					var d: float = sqrt(gx * gx + gy * gy)
					var outer: float = 1.0 - smoothstep(0.28, 0.34, d)
					var inner: float = smoothstep(0.11, 0.17, d)
					m = outer * inner
				3:
					var wave: float = sin(vx * TAU * 4.5 + sin(vy * PI) * 1.4)
					m = smoothstep(0.20, 0.45, wave)
			c = c.lerp(pat_c, clampf(m, 0.0, 1.0))
			img.set_pixel(x, y, c)
	img.resize(128, 44, Image.INTERPOLATE_LANCZOS)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_art_cache[key] = tex
	return tex


func _add_flow_custom_dot(parent: Container, key: String, tip: String, initial_col: Color, on_change: Callable) -> void:
	var info: Dictionary = RoyalAtelierThemeBuilder.make_custom_color_dot(
		initial_col,
		tip,
		func(c: Color) -> void:
			if not _suppress_callbacks:
				on_change.call(c)
	)
	var cp: ColorPickerButton = info["picker"] as ColorPickerButton
	cp.pressed.connect(func() -> void: _push_undo_snapshot())
	parent.add_child(info["wrap"] as Control)
	_pickers[key] = cp
	_picker_core_styles[key] = info["core_style"] as StyleBoxFlat


func _add_inline_custom_dot(parent: Container, key: String, label_text: String, initial_col: Color, on_change: Callable) -> void:
	var pair: HBoxContainer = HBoxContainer.new()
	pair.add_theme_constant_override("separation", 5)
	parent.add_child(pair)
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_sans(lbl, 11, COL_MUTED_TEXT)
	pair.add_child(lbl)
	_add_flow_custom_dot(pair, key, label_text, initial_col, on_change)


func _make_glass_check(label_text: String) -> CheckBox:
	var cb: CheckBox = CheckBox.new()
	cb.text = label_text
	cb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if _font_sans != null:
		cb.add_theme_font_override("font", _font_sans)
	cb.add_theme_font_size_override("font_size", 12)
	cb.add_theme_color_override("font_color", COL_IVORY_TEXT)
	cb.add_theme_color_override("font_pressed_color", COL_GOLD_TEXT)
	cb.add_theme_color_override("font_hover_color", COL_GOLD_TEXT)
	cb.add_theme_color_override("font_hover_pressed_color", COL_GOLD_TEXT)
	cb.add_theme_color_override("font_focus_color", COL_GOLD_TEXT)
	return cb


func _add_grid_slider(parent: GridContainer, key: String, label_text: String, min_v: float, max_v: float, step_v: float, on_change: Callable) -> void:
	var cell: VBoxContainer = VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 2)
	parent.add_child(cell)

	var top_hb: HBoxContainer = HBoxContainer.new()
	cell.add_child(top_hb)
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(lbl, 11, COL_IVORY_TEXT)
	top_hb.add_child(lbl)

	var val_lbl: Label = Label.new()
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_apply_sans(val_lbl, 11, COL_GOLD_TEXT)
	top_hb.add_child(val_lbl)

	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.style_glass_slider(sl)
	cell.add_child(sl)

	val_lbl.text = "%.2f" % sl.value
	sl.drag_started.connect(func() -> void: _push_undo_snapshot())
	sl.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%.2f" % v
		if not _suppress_callbacks:
			on_change.call(v)
	)
	_sliders[key] = sl
	_slider_labels[key] = val_lbl
