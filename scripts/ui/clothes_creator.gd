extends Node3D

## Royal Couturier — In-Game Clothes Creator & 107-Item Texture/UV Quality Auditor (Locked Option B: Sprints 2.3 & 2.4)
## Style 1 — Refined Royal Glass workspace uniting:
##   0. Archetype & Cut (Lingerie UV0_Body + 3D Master Archetypes, Parametric Cuts/Slits/Scallops/Flare, 6 Fabric Physics Classes, Custom PNG Upload)
##   1. Paint & Cutouts (Dual 3D Barycentric Raycast + 2D Pattern Canvas Brush, Heraldic Stamps, Alpha-Scissors + GPU SDF Auto-Border Binding)
##   2. Inspect & Audit (107 Built-In Garments + 16 Base Lingerie Quality Auditor, 8 Diagnostic Shader Modes, Texel Density & 2048px UV Guide Export)

const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
const CHARACTER_CREATOR_SCENE: String = "res://scenes/ui/character_creator.tscn"
const MOUNTS_CONFIGURATOR_SCENE: String = "res://scenes/ui/mounts_configurator.tscn"
const PRINCESS_CHAR_SCENE: PackedScene = preload("res://scenes/entities/princess_character.tscn")
const AUDIT_SHADER_PATH: String = "res://shaders/anime_garment_audit.gdshader"
const FONT_SERIF_PATH: String = "res://scenes/ui/fonts/Cinzel-Bold.ttf"
const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"
const MAX_DESIGN_UNDO: int = 20

const COL_GOLD_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD
const COL_GOLD_ACCENT: Color = RoyalAtelierThemeBuilder.GLASS_GOLD_LINE
const COL_IVORY_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN
const COL_MUTED_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED
const COL_LOCKED_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_LOCKED

const MODE_TABS: PackedStringArray = [
	"Archetype & Cut",
	"Paint & Cutouts",
	"Inspect & Audit",
]

const ARCHETYPE_CATEGORIES: Array[Dictionary] = [
	{
		"label": "Lingerie",
		"is_lingerie": true,
		"items": [
			{"id": &"__lingerie_top__", "label": "Lingerie Top", "is_bot": false, "style": 2},
			{"id": &"__lingerie_bot__", "label": "Lingerie Shorts", "is_bot": true, "style": 2},
			{"id": &"__lingerie_lace_top__", "label": "Lace Bralette", "is_bot": false, "style": 3},
			{"id": &"__lingerie_blank_top__", "label": "Blank Body Top", "is_bot": false, "style": -1},
		],
	},
	{
		"label": "Skirts",
		"is_lingerie": false,
		"slot": GarmentData.GarmentSlot.BOTTOM,
		"featured": [
			&"bottom_03a_centersplit_riding_skirt",
			&"bottom_01a_highlow_ballgown_skirt",
			&"bottom_02b_boxpleat_laced_skort",
			&"bottom_07b_arcane_ombre_handkerchief",
		],
	},
	{
		"label": "Tops & Corsets",
		"is_lingerie": false,
		"slot": GarmentData.GarmentSlot.MID_TOP,
		"alt_slot": GarmentData.GarmentSlot.INNER_TOP,
		"featured": [
			&"mid_01a_royal_brocade_corset",
			&"mid_08b_gothic_lace_corset",
			&"inner_01a_royal_jabot_poet",
			&"inner_07a_jewel_halter_camisole",
		],
	},
	{
		"label": "Coats & Capes",
		"is_lingerie": false,
		"slot": GarmentData.GarmentSlot.OUTER_COAT,
		"featured": [
			&"outer_01a_open_cavalier_longcoat",
			&"outer_08a_valkyrie_winged_surcoat",
			&"outer_03b_cropped_matador_bolero",
			&"outer_04a_courser_splittail_duster",
		],
	},
	{
		"label": "Legs & Hats",
		"is_lingerie": false,
		"slot": GarmentData.GarmentSlot.LEGWEAR,
		"alt_slot": GarmentData.GarmentSlot.HAT,
		"featured": [
			&"leg_03b_goldpiped_velvet_tights",
			&"hat_01b_cavalier_tricorne",
		],
	},
]

const FABRIC_LABELS: PackedStringArray = [
	"Silk Poplin",
	"Royal Brocade",
	"Plush Velvet",
	"Supple Leather",
	"Forged Plate",
	"Organza & Lace",
]

const WEAVE_LABELS: PackedStringArray = [
	"Smooth",
	"Tartan Plaid",
	"Chantilly Lace",
	"Chainmaille",
	"Quilted",
	"Royal Ermine",
]

const DYE_SWATCHES: Array[Color] = [
	Color(0.76, 0.14, 0.26, 1.0),
	Color(0.96, 0.94, 0.89, 1.0),
	Color(0.94, 0.79, 0.36, 1.0),
	Color(0.15, 0.13, 0.19, 1.0),
	Color(0.16, 0.32, 0.70, 1.0),
	Color(0.13, 0.48, 0.35, 1.0),
	Color(0.46, 0.24, 0.68, 1.0),
	Color(0.95, 0.72, 0.82, 1.0),
	Color(0.44, 0.24, 0.15, 1.0),
	Color(0.36, 0.74, 0.96, 1.0),
]

const AUDIT_MODES: Array[Dictionary] = [
	{"idx": -1, "label": "Lit Couture Final Render"},
	{"idx": 0, "label": "Texel Density + UV Checker"},
	{"idx": 1, "label": "UV2 3-Channel Dye Zones"},
	{"idx": 2, "label": "Filigree & Lace Cutout (R/B)"},
	{"idx": 3, "label": "Damask & Crevice AO (G)"},
	{"idx": 4, "label": "Tangent Normal & Seam Ink"},
	{"idx": 5, "label": "7-Zone Body Culling X-Ray"},
	{"idx": 6, "label": "COLOR_0 Outline Normals"},
	{"idx": 7, "label": "Planar-DAT Cloth Weights"},
]

const SLOT_TRI_BUDGETS: Dictionary = {
	"INNER_TOP": 1600,
	"MID_TOP": 1600,
	"OUTER_COAT": 2600,
	"BOTTOM": 3600,
	"LEGWEAR": 1400,
	"GLOVES": 1400,
	"SHOES": 1500,
	"HAT": 1400,
	"CROWN": 1200,
	"EYEWEAR": 900,
	"EARRINGS": 800,
	"BRACELETS": 900,
	"RINGS": 700,
}


class UvPatternDockCanvas extends Control:
	var host: Node = null
	var uv_tris: PackedVector2Array = PackedVector2Array()
	var uv2_zones: PackedColorArray = PackedColorArray()
	var cursor_uv: Vector2 = Vector2(-1.0, -1.0)
	var is_dragging_2d: bool = false

	func _gui_input(event: InputEvent) -> void:
		if host == null:
			return
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			var uv: Vector2 = Vector2(
				clampf(mb.position.x / maxf(1.0, size.x), 0.0, 1.0),
				clampf(mb.position.y / maxf(1.0, size.y), 0.0, 1.0)
			)
			cursor_uv = uv
			queue_redraw()
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					is_dragging_2d = true
					host.call("_on_uv_canvas_pointer_down", uv)
					accept_event()
				else:
					if is_dragging_2d:
						is_dragging_2d = false
						host.call("_on_uv_canvas_pointer_up")
						accept_event()
		elif event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			var uv2: Vector2 = Vector2(
				clampf(mm.position.x / maxf(1.0, size.x), 0.0, 1.0),
				clampf(mm.position.y / maxf(1.0, size.y), 0.0, 1.0)
			)
			cursor_uv = uv2
			if is_dragging_2d:
				host.call("_on_uv_canvas_pointer_drag", uv2)
				accept_event()
			queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT:
			cursor_uv = Vector2(-1.0, -1.0)
			queue_redraw()

	func _draw() -> void:
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.08, 0.06, 0.11, 0.96), true)

		var cells: int = 16
		var cw: float = size.x / float(cells)
		var ch: float = size.y / float(cells)
		for cy: int in range(cells):
			for cx: int in range(cells):
				var even: bool = ((cx + cy) % 2) == 0
				var c_bg: Color = Color(0.15, 0.11, 0.19, 0.88) if even else Color(0.10, 0.08, 0.14, 0.88)
				draw_rect(Rect2(Vector2(float(cx) * cw, float(cy) * ch), Vector2(cw, ch)), c_bg, true)

		if host != null:
			var des: CustomGarmentDesign = host.get("_design") as CustomGarmentDesign
			var mode_idx: int = int(host.get("_active_mode"))
			if des != null and mode_idx != 2:
				var base_c: Color = des.palette[0] if des.palette.size() > 0 else Color(0.7, 0.14, 0.26)
				draw_rect(rect, Color(base_c.r, base_c.g, base_c.b, 0.28), true)
				var up_tex: Texture2D = PrincessCharacter.load_custom_user_texture(des.uploaded_tex_path)
				if up_tex != null and des.uploaded_blend > 0.01:
					draw_texture_rect(up_tex, rect, true, Color(1, 1, 1, des.uploaded_blend * 0.78))
				var baker: CoutureLayerBaker = host.get("_baker") as CoutureLayerBaker
				if baker != null:
					var p_tex: Texture2D = baker.get_live_paint_texture()
					if p_tex != null:
						draw_texture_rect(p_tex, rect, false, Color.WHITE)
				# Visualize parametric hemline cut curve if enabled
				if des.use_parametric_cut:
					var flip_v: bool = (not des.is_skin_conformal) and (not GarmentData.is_socket_slot(des.slot))
					var prev_pt: Vector2 = Vector2.ZERO
					for sx: int in range(65):
						var u_s: float = float(sx) / 64.0
						var sc_w: float = des.cut_scallop_amp * absf(sin(u_s * PI * des.cut_scallop_freq))
						var as_w: float = des.cut_asymmetry * cos((u_s - 0.5) * TAU)
						var vmax: float = clampf(des.cut_hem_v_max + as_w - sc_w, 0.14, 1.0)
						var uv_y: float = (1.0 - vmax) if flip_v else vmax
						var cur_pt: Vector2 = Vector2(u_s * size.x, uv_y * size.y)
						if sx > 0:
							draw_line(prev_pt, cur_pt, Color(0.98, 0.84, 0.44, 0.95), 2.2, true)
						prev_pt = cur_pt

		# Draw real UV0 wireframe + UV2 zone highlights
		var tri_count: int = uv_tris.size() / 3
		var step: int = maxi(1, tri_count / 1100)
		var is_audit: bool = (host != null and int(host.get("_active_mode")) == 2)
		for ti: int in range(0, tri_count, step):
			var a: Vector2 = Vector2(clampf(uv_tris[ti * 3].x, 0.0, 1.0) * size.x, clampf(uv_tris[ti * 3].y, 0.0, 1.0) * size.y)
			var b: Vector2 = Vector2(clampf(uv_tris[ti * 3 + 1].x, 0.0, 1.0) * size.x, clampf(uv_tris[ti * 3 + 1].y, 0.0, 1.0) * size.y)
			var c: Vector2 = Vector2(clampf(uv_tris[ti * 3 + 2].x, 0.0, 1.0) * size.x, clampf(uv_tris[ti * 3 + 2].y, 0.0, 1.0) * size.y)
			if a.distance_to(b) > size.x * 0.44 or b.distance_to(c) > size.x * 0.44 or c.distance_to(a) > size.x * 0.44:
				continue
			var wcol: Color = Color(0.96, 0.86, 0.62, 0.36 if is_audit else 0.18)
			if ti < uv2_zones.size():
				var z2: Color = uv2_zones[ti]
				if z2.g > 0.35:
					wcol = Color(0.99, 0.84, 0.34, 0.72 if is_audit else 0.32)
				elif z2.r > 0.35:
					wcol = Color(0.38, 0.82, 1.0, 0.58 if is_audit else 0.28)
			draw_line(a, b, wcol, 1.0)
			draw_line(b, c, wcol, 1.0)
			draw_line(c, a, wcol, 1.0)

		# Center X = 0.5 symmetry guide
		var mid_x: float = size.x * 0.5
		for di: int in range(24):
			var y0: float = float(di) * (size.y / 24.0)
			draw_line(Vector2(mid_x, y0), Vector2(mid_x, y0 + size.y / 48.0), Color(0.42, 0.86, 1.0, 0.70), 1.4)

		# Live brush / stamp cursor + X-mirror ghost cursor
		if host != null and cursor_uv.x >= 0.0 and int(host.get("_active_mode")) == 1:
			var rad_px: float = maxf(4.0, float(host.get("_brush_radius_uv")) * size.x)
			var cp: Vector2 = Vector2(cursor_uv.x * size.x, cursor_uv.y * size.y)
			draw_arc(cp, rad_px, 0.0, TAU, 32, Color(1.0, 0.94, 0.68, 0.96), 1.8, true)
			if bool(host.get("_mirror_x")):
				var mp: Vector2 = Vector2((1.0 - cursor_uv.x) * size.x, cursor_uv.y * size.y)
				draw_arc(mp, rad_px, 0.0, TAU, 32, Color(0.42, 0.88, 1.0, 0.82), 1.4, true)

		draw_rect(rect, RoyalAtelierThemeBuilder.GLASS_BORDER, false, 1.0)


@onready var _world_env: WorldEnvironment = %WorldEnvironment
@onready var _key_light: DirectionalLight3D = %KeyLight
@onready var _rim_light: OmniLight3D = %StageRimGlow
@onready var _camera: Camera3D = %Camera3D
@onready var _stage_anchor: Node3D = %PrincessStageAnchor
@onready var _root_control: Control = %RootControl

var princess: PrincessCharacter = null
var profile: PrincessProfile = null
var _return_scene: String = CHARACTER_CREATOR_SCENE

var _font_serif: Font = null
var _font_sans: Font = null

var _stage_backdrop: RoyalStageBackdrop = null
var _atmo_preset_id: String = "royal_atelier"
var _baker: CoutureLayerBaker = null
var _design: CustomGarmentDesign = null
var _design_undo_stack: Array[Dictionary] = []

var _active_mode: int = 0 # 0 = Archetype & Cut, 1 = Paint & Cutouts, 2 = Inspect & Audit
var _active_cat_idx: int = 1 # Default Skirts
var _active_color_channel: int = 0
var _active_tool: int = 0 # 0=Paint, 1=TrimBrush, 2=Stamp, 3=ScissorsCut, 4=RestoreCut, 5=Ombre
var _active_stamp_id: String = "royal_rosette"
var _custom_sticker_path: String = ""
var _brush_color: Color = Color(0.96, 0.82, 0.42, 1.0)
var _brush_radius_uv: float = 0.032
var _stamp_rot_deg: float = 0.0
var _brush_opacity: float = 0.95
var _mirror_x: bool = true
var _active_stroke_layer_idx: int = -1
var _is_painting_3d: bool = false

# Audit State
var _audit_slot_idx: int = 4 # 0 = Base Lingerie, 1..13 = GarmentData.SLOT_KEYS + 1
var _audit_item_id: StringName = &"bottom_03a_centersplit_riding_skirt"
var _audit_lingerie_idx: int = 2
var _audit_vis_mode: int = 0 # -1 = Lit, 0..7 = anime_garment_audit.gdshader
var _last_audit_report: Dictionary = {}
var _saved_audit_mats: Array[Dictionary] = []

# Camera, Stage & Studio Drawer State
var _active_cam_preset: String = "full"
var _turntable_yaw_deg: float = 186.0
var _turntable_yaw_target: float = 186.0
var _cam_dist: float = 3.65
var _cam_dist_target: float = 3.65
var _focus_y: float = 0.90
var _focus_y_target: float = 0.90
var _h_offset_target: float = -0.22
var _is_orbiting: bool = false
var _show_uv_dock: bool = true
var _studio_open: bool = false
var _studio_tab: int = 0
var _ui_hidden: bool = false
var _is_dirty: bool = false
var _suppress_ui: bool = false
var _toast_timer: float = 0.0
var _pending_leave_scene: String = ""

# 3D Raycast Triangle Cache
var _ray_tri_a: PackedVector3Array = PackedVector3Array()
var _ray_tri_b: PackedVector3Array = PackedVector3Array()
var _ray_tri_c: PackedVector3Array = PackedVector3Array()
var _ray_uv_a: PackedVector2Array = PackedVector2Array()
var _ray_uv_b: PackedVector2Array = PackedVector2Array()
var _ray_uv_c: PackedVector2Array = PackedVector2Array()
var _ray_cache_dirty: bool = true

# Wind & Cloth Studio Testing State
var _wind_strength_mps: float = 0.0
var _wind_horiz_deg: float = 0.0
var _wind_vert_deg: float = 0.0
var _active_cloth_preset_id: String = "royal_couture"

# UI Node References
var _top_nav_bar: Control = null
var _left_panel: PanelContainer = null
var _mode_tab_btns: Array[Button] = []
var _content_vb: VBoxContainer = null
var _undo_btn: Button = null
var _save_btn: Button = null
var _uv_dock_panel: PanelContainer = null
var _uv_canvas: UvPatternDockCanvas = null
var _uv_dock_toggle_btn: Button = null
var _stage_bar_panel: PanelContainer = null
var _cam_preset_btns: Dictionary = {}
var _mood_dropdown_btn: Button = null
var _mood_popover: PanelContainer = null
var _studio_btn: Button = null
var _studio_drawer: PanelContainer = null
var _studio_tab_btns: Array[Button] = []
var _studio_boxes: Array[VBoxContainer] = []
var _unhide_btn: Button = null
var _nameplate_panel: PanelContainer = null
var _nameplate_title: Label = null
var _nameplate_sub: Label = null
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _unsaved_modal: Control = null
var _file_dialog: FileDialog = null
var _file_dialog_for_sticker: bool = false


func _ready() -> void:
	_load_fonts()
	_setup_environment()
	_setup_stage_backdrop()
	_setup_baker()
	_spawn_princess()
	_build_ui_shell()
	_resolve_initial_launch_context()
	_apply_atmosphere("royal_atelier")
	snap_camera_immediate()
	_is_dirty = false
	_refresh_footer_buttons()

	if OS.get_cmdline_user_args().has("--quit"):
		call_deferred("_on_quit_cli")


func _on_quit_cli() -> void:
	get_tree().quit(0)


func _process(delta: float) -> void:
	_turntable_yaw_deg = lerpf(_turntable_yaw_deg, _turntable_yaw_target, minf(1.0, delta * 10.0))
	_cam_dist = lerpf(_cam_dist, _cam_dist_target, minf(1.0, delta * 10.0))
	_focus_y = lerpf(_focus_y, _focus_y_target, minf(1.0, delta * 10.0))
	if _stage_anchor != null:
		if absf(_stage_anchor.rotation_degrees.y - _turntable_yaw_deg) > 0.05:
			_ray_cache_dirty = true
		_stage_anchor.rotation_degrees.y = _turntable_yaw_deg
	if _camera != null:
		_camera.h_offset = lerpf(_camera.h_offset, _h_offset_target, minf(1.0, delta * 10.0))
	_apply_camera_transform()

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_panel != null:
			_toast_panel.modulate.a = clampf(_toast_timer / 0.45, 0.0, 1.0)
			if _toast_timer <= 0.0:
				_toast_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_ESCAPE:
				if _ui_hidden:
					_set_ui_hidden(false)
					get_viewport().set_input_as_handled()
					return
				if _mood_popover != null and _mood_popover.visible:
					_mood_popover.visible = false
					get_viewport().set_input_as_handled()
					return
				if _studio_open:
					_set_studio_open(false)
					get_viewport().set_input_as_handled()
					return
				_request_leave_to(_return_scene)
				get_viewport().set_input_as_handled()
				return
			if ke.keycode == KEY_Z and ke.ctrl_pressed:
				undo_last_action()
				get_viewport().set_input_as_handled()
				return
			if ke.keycode == KEY_Q and not (get_viewport().gui_get_focus_owner() is LineEdit):
				select_mode_tab(posmod(_active_mode - 1, MODE_TABS.size()))
				get_viewport().set_input_as_handled()
				return
			if ke.keycode == KEY_E and not (get_viewport().gui_get_focus_owner() is LineEdit):
				select_mode_tab(posmod(_active_mode + 1, MODE_TABS.size()))
				get_viewport().set_input_as_handled()
				return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		var vp_sz: Vector2 = get_viewport().get_visible_rect().size
		var in_stage: bool = (mb.position.x >= vp_sz.x * 0.345)
		if _uv_dock_panel != null and _uv_dock_panel.visible and _uv_dock_panel.get_global_rect().has_point(mb.position):
			in_stage = false
		if _studio_drawer != null and _studio_drawer.visible and _studio_drawer.get_global_rect().has_point(mb.position):
			in_stage = false

		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed and in_stage:
			_cam_dist_target = clampf(_cam_dist_target - 0.22, 1.35, 6.20)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed and in_stage:
			_cam_dist_target = clampf(_cam_dist_target + 0.22, 1.35, 6.20)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_is_orbiting = mb.pressed and in_stage
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and in_stage:
				if _mood_popover != null:
					_mood_popover.visible = false
				if _active_mode == 1 and _active_tool <= 4:
					var hit_uv: Vector2 = raycast_3d_paint_uv(mb.position)
					if hit_uv.x >= 0.0:
						_is_painting_3d = true
						_handle_paint_or_stamp_down(hit_uv)
						return
				_is_orbiting = true
			elif not mb.pressed:
				_is_orbiting = false
				if _is_painting_3d:
					_is_painting_3d = false
					_active_stroke_layer_idx = -1

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _is_painting_3d:
			var drag_uv: Vector2 = raycast_3d_paint_uv(mm.position)
			if drag_uv.x >= 0.0:
				_handle_paint_drag(drag_uv)
				if _uv_canvas != null:
					_uv_canvas.cursor_uv = drag_uv
					_uv_canvas.queue_redraw()
		elif _is_orbiting:
			_turntable_yaw_target += mm.relative.x * 0.48
			_ray_cache_dirty = true


func _load_fonts() -> void:
	if ResourceLoader.exists(FONT_SERIF_PATH):
		_font_serif = ResourceLoader.load(FONT_SERIF_PATH) as Font
	if ResourceLoader.exists(FONT_SANS_PATH):
		_font_sans = ResourceLoader.load(FONT_SANS_PATH) as Font


func _setup_environment() -> void:
	var env: Environment = Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.96
	env.tonemap_white = 6.0
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.14, 0.09, 0.16, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.96, 0.90, 0.90, 1.0)
	env.ambient_light_energy = 0.10
	env.glow_enabled = true
	env.glow_intensity = 0.24
	env.glow_strength = 0.68
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.38
	_world_env.environment = env


func _setup_stage_backdrop() -> void:
	_stage_backdrop = RoyalStageBackdrop.new()
	_stage_backdrop.name = "RoyalStageBackdrop"
	add_child(_stage_backdrop)
	_stage_backdrop.configure_stage(0.0, Vector2(0.0, -0.35), Vector3(0.0, 0.0, 0.78))


func _setup_baker() -> void:
	_baker = CoutureLayerBaker.new()
	_baker.name = "CoutureLayerBaker"
	add_child(_baker)
	_baker.layers_changed.connect(_on_baker_layers_changed)


func _spawn_princess() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("has_saved_profile") and bool(sm.call("has_saved_profile")):
		var loaded: PrincessProfile = sm.call("load_profile") as PrincessProfile
		profile = PrincessProfile.from_dict(loaded.to_dict()) if loaded != null else PrincessProfile.new()
	else:
		profile = PrincessProfile.new()
		profile.equipped_wardrobe["INNER_TOP"] = &"inner_01a_royal_jabot_poet"
		profile.equipped_wardrobe["MID_TOP"] = &"mid_01a_royal_brocade_corset"
		profile.equipped_wardrobe["BOTTOM"] = &"bottom_03a_centersplit_riding_skirt"
		profile.equipped_wardrobe["LEGWEAR"] = &"leg_03b_goldpiped_velvet_tights"
		profile.equipped_wardrobe["SHOES"] = &"shoe_01a_courser_buckled_boots"

	princess = PRINCESS_CHAR_SCENE.instantiate() as PrincessCharacter
	_stage_anchor.add_child(princess)
	_stage_anchor.rotation_degrees = Vector3(0.0, _turntable_yaw_deg, 0.0)
	princess.ensure_initialized()
	princess.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
	princess.apply_profile(profile, true)
	if _key_light != null:
		princess.set_sun_direction(-_key_light.global_transform.basis.z)


func _resolve_initial_launch_context() -> void:
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	var slot_k: String = ""
	var item_id: StringName = &""
	if wdb != null:
		if wdb.has_meta("couturier_return_scene"):
			_return_scene = str(wdb.get_meta("couturier_return_scene"))
			wdb.remove_meta("couturier_return_scene")
		if wdb.has_meta("couturier_launch_slot"):
			slot_k = str(wdb.get_meta("couturier_launch_slot"))
			wdb.remove_meta("couturier_launch_slot")
		if wdb.has_meta("couturier_launch_item_id"):
			item_id = StringName(str(wdb.get_meta("couturier_launch_item_id")))
			wdb.remove_meta("couturier_launch_item_id")

	if slot_k == "__LINGERIE_TOP__" or slot_k == "__BASE__":
		_active_cat_idx = 0
		if not item_id.is_empty() and wdb != null and wdb.has_method("get_custom_design"):
			var ex_l: CustomGarmentDesign = wdb.call("get_custom_design", item_id) as CustomGarmentDesign
			if ex_l != null:
				_load_design_for_editing(ex_l)
				return
		start_new_lingerie_design(false, profile.under_top_style, "Royal Lace Bralette")
		return
	if slot_k == "__LINGERIE_BOT__":
		_active_cat_idx = 0
		if not item_id.is_empty() and wdb != null and wdb.has_method("get_custom_design"):
			var ex_lb: CustomGarmentDesign = wdb.call("get_custom_design", item_id) as CustomGarmentDesign
			if ex_lb != null:
				_load_design_for_editing(ex_lb)
				return
		start_new_lingerie_design(true, profile.under_bottom_style, "Royal Lace Shorts")
		return

	if not item_id.is_empty() and item_id != &"none" and wdb != null:
		if wdb.has_method("get_custom_design"):
			var ex_des: CustomGarmentDesign = wdb.call("get_custom_design", item_id) as CustomGarmentDesign
			if ex_des != null:
				_load_design_for_editing(ex_des)
				return
		start_new_design_from_archetype(item_id)
		return

	if not slot_k.is_empty() and wdb != null:
		var sl_e: GarmentData.GarmentSlot = GarmentData.key_to_slot(slot_k)
		var arr: Array[GarmentData] = wdb.call("get_garments_by_slot", sl_e, false) as Array[GarmentData]
		if not arr.is_empty():
			start_new_design_from_archetype(arr[0].id)
			return

	start_new_design_from_archetype(&"bottom_03a_centersplit_riding_skirt", "Custom Royal Skirt")


# =============================================================================
# Public API (Used by UI & res://tools/headless_couturier_verify.gd)
# =============================================================================
func get_layer_baker() -> CoutureLayerBaker:
	return _baker


func get_current_design() -> CustomGarmentDesign:
	return _design


func select_mode_tab(idx: int) -> void:
	var clamped: int = clampi(idx, 0, MODE_TABS.size() - 1)
	if _active_mode == 2 and clamped != 2:
		_restore_from_audit_materials()
		_sync_live_design_to_princess(true)
	_active_mode = clamped
	for i: int in range(_mode_tab_btns.size()):
		RoyalAtelierThemeBuilder.apply_underline_subtab(_mode_tab_btns[i], i == _active_mode, false, _font_sans, 13)
	if _active_mode == 2:
		if _audit_slot_idx == 0:
			audit_lingerie_style(false, _audit_lingerie_idx)
		else:
			load_existing_item_for_audit(_audit_item_id)
	else:
		_extract_active_design_uv_wireframe()
	_populate_left_panel()
	_update_h_offset()


func start_new_lingerie_design(is_bottom: bool, base_style: int = 2, custom_name: String = "") -> void:
	_restore_from_audit_materials()
	var des: CustomGarmentDesign = CustomGarmentDesign.new()
	des.design_id = CustomGarmentDesign.generate_design_id("lingerie_bot" if is_bottom else "lingerie_top")
	des.display_name = custom_name if not custom_name.is_empty() else ("Custom Royal Shorts" if is_bottom else "Custom Lace Bralette")
	des.is_skin_conformal = true
	des.lingerie_slot = 1 if is_bottom else 0
	des.under_base_style = clampi(base_style, -1, 7)
	des.base_item_id = &"__lingerie_bot__" if is_bottom else &"__lingerie_top__"
	des.palette = PackedColorArray([
		profile.under_bottom_primary if is_bottom else profile.under_top_primary,
		Color(0.97, 0.94, 0.90, 1.0),
		profile.under_bottom_trim if is_bottom else profile.under_top_trim,
	])
	_design = des
	_design_undo_stack.clear()
	_baker.clear_all_layers(false)
	_active_cat_idx = 0
	set_camera_preset("lower" if is_bottom else "upper")
	_sync_live_design_to_princess(true)
	_extract_active_design_uv_wireframe()
	_populate_left_panel()
	_refresh_footer_buttons()


func start_new_design_from_archetype(archetype_id: StringName, custom_name: String = "") -> void:
	_restore_from_audit_materials()
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	var base_gd: GarmentData = (wdb.call("get_garment", archetype_id) as GarmentData) if wdb != null else null
	if base_gd != null and not base_gd.custom_design_id.is_empty() and base_gd.custom_design_ref is CustomGarmentDesign:
		_load_design_for_editing(base_gd.custom_design_ref as CustomGarmentDesign)
		return

	var des: CustomGarmentDesign = CustomGarmentDesign.new()
	des.design_id = CustomGarmentDesign.generate_design_id("couture")
	des.base_item_id = archetype_id
	des.is_skin_conformal = false
	if base_gd != null:
		des.display_name = custom_name if not custom_name.is_empty() else ("Custom %s" % base_gd.display_name)
		des.slot = base_gd.slot
		des.fabric_class = base_gd.fabric_class
		des.pattern_id = base_gd.pattern_id
		des.palette = profile.get_item_palette(archetype_id, base_gd.default_palette)
	else:
		des.display_name = custom_name if not custom_name.is_empty() else "Custom Royal Skirt"
		des.slot = GarmentData.GarmentSlot.BOTTOM
	_design = des
	_design_undo_stack.clear()
	_baker.clear_all_layers(false)
	_sync_cat_idx_for_slot(des.slot)
	_auto_camera_for_slot(des.slot)
	_sync_live_design_to_princess(true)
	_extract_active_design_uv_wireframe()
	_populate_left_panel()
	_refresh_footer_buttons()


func _load_design_for_editing(existing: CustomGarmentDesign) -> void:
	_restore_from_audit_materials()
	_design = CustomGarmentDesign.from_dict(existing.to_dict())
	_design_undo_stack.clear()
	_baker.load_layers_from_design(_design)
	if _design.is_skin_conformal:
		_active_cat_idx = 0
		set_camera_preset("lower" if _design.lingerie_slot == 1 else "upper")
	else:
		_sync_cat_idx_for_slot(_design.slot)
		_auto_camera_for_slot(_design.slot)
	_sync_live_design_to_princess(true)
	_extract_active_design_uv_wireframe()
	_populate_left_panel()
	_refresh_footer_buttons()


func apply_uploaded_texture(file_path: String, as_dye_mask: bool = false, uv_scale: Vector2 = Vector2.ONE) -> bool:
	if _design == null or file_path.is_empty():
		return false
	var abs_src: String = ProjectSettings.globalize_path(file_path) if (file_path.begins_with("res://") or file_path.begins_with("user://")) else file_path
	var img: Image = null
	if file_path.begins_with("res://") and ResourceLoader.exists(file_path):
		var tex: Texture2D = ResourceLoader.load(file_path) as Texture2D
		if tex != null:
			img = tex.get_image()
	if img == null and FileAccess.file_exists(abs_src):
		img = Image.load_from_file(abs_src)
	if img == null or img.is_empty():
		_show_toast("Could not load image: %s" % file_path.get_file())
		return false

	_push_design_undo()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var dir_p: String = _design.get_design_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_p))
	var dst_path: String = dir_p.path_join("uploaded_pattern.png")
	img.save_png(ProjectSettings.globalize_path(dst_path))
	PrincessCharacter.invalidate_custom_tex_cache(dir_p)

	_design.uploaded_tex_path = dst_path
	_design.uploaded_as_dye_mask = as_dye_mask
	_design.uploaded_uv_scale = uv_scale
	_mark_dirty(true)
	_sync_live_design_to_princess(false)
	if _uv_canvas != null:
		_uv_canvas.queue_redraw()
	_populate_left_panel()
	_show_toast("Loaded pattern texture (%dx%d)" % [img.get_width(), img.get_height()])
	return true


func bake_and_publish_current_design(equip_on_profile: bool = true) -> CustomGarmentDesign:
	if _design == null:
		return null
	if _design.design_id.is_empty():
		_design.design_id = CustomGarmentDesign.generate_design_id("couture")
	var dir_p: String = _design.get_design_dir()
	var abs_dir: String = ProjectSettings.globalize_path(dir_p)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	_design.layers_data.clear()
	for l: Dictionary in _baker.layers:
		_design.layers_data.append(l.duplicate(true))
	_design.auto_border_mode = _baker.auto_border_mode
	_design.auto_border_px = _baker.auto_border_px
	_design.has_alpha_cutouts = _baker.has_any_cutout_layers()

	if not _baker.layers.is_empty():
		var baked: Dictionary = _baker.bake_flattened_images()
		var p_img: Image = baked.get("paint") as Image
		var b_img: Image = baked.get("border") as Image
		if p_img != null:
			var p_path: String = dir_p.path_join("albedo_cutout_rgba.png")
			p_img.save_png(ProjectSettings.globalize_path(p_path))
			_design.baked_overlay_path = p_path
		if b_img != null:
			var b_path: String = dir_p.path_join("cutout_border_rgba.png")
			b_img.save_png(ProjectSettings.globalize_path(b_path))
			_design.baked_cutout_mask_path = b_path
	else:
		_design.baked_overlay_path = ""
		_design.baked_cutout_mask_path = ""

	# Generate 256x256 4x MSAA Portrait Card PNG (or deterministic swatch badge under --headless)
	var card_path: String = dir_p.path_join("card.png")
	var card_img: Image = _capture_or_build_card_image()
	card_img.save_png(ProjectSettings.globalize_path(card_path))
	_design.icon_card_path = card_path

	PrincessCharacter.invalidate_custom_tex_cache(dir_p)
	_design.save_to_disk()

	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb != null and wdb.has_method("register_custom_design"):
		wdb.call("register_custom_design", _design)

	if equip_on_profile:
		var sm: Node = get_node_or_null("/root/SaveManager")
		var target_prof: PrincessProfile = (sm.get("current_profile") as PrincessProfile) if (sm != null and sm.get("current_profile") is PrincessProfile) else profile
		if target_prof != null:
			if _design.is_skin_conformal:
				if _design.lingerie_slot == 0:
					target_prof.custom_lingerie_top_id = _design.design_id
					target_prof.under_top_style = _design.under_base_style
					target_prof.under_top_primary = _design.palette[0]
					target_prof.under_top_trim = _design.palette[2]
				else:
					target_prof.custom_lingerie_bottom_id = _design.design_id
					target_prof.under_bottom_style = _design.under_base_style
					target_prof.under_bottom_primary = _design.palette[0]
					target_prof.under_bottom_trim = _design.palette[2]
			else:
				var sk_eq: String = GarmentData.slot_to_key(_design.slot)
				target_prof.set_equipped_item(sk_eq, _design.design_id)
				target_prof.set_item_palette(_design.design_id, _design.palette)
				target_prof.set_slot_palette(sk_eq, _design.palette)
			if sm != null and sm.has_method("save_profile"):
				sm.call("save_profile", target_prof)
			profile = PrincessProfile.from_dict(target_prof.to_dict())

	_mark_dirty(false)
	_show_toast("Published '%s' to Royal Wardrobe!" % _design.display_name)
	return _design


func load_existing_item_for_audit(item_id: StringName) -> Dictionary:
	_restore_from_audit_materials()
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	var gdata: GarmentData = (wdb.call("get_garment", item_id) as GarmentData) if wdb != null else null
	if gdata == null:
		return {"valid": false, "error": "Item not found: %s" % String(item_id)}

	_audit_item_id = item_id
	var skey: String = GarmentData.slot_to_key(gdata.slot)
	_audit_slot_idx = GarmentData.SLOT_KEYS.find(skey) + 1

	var audit_prof: PrincessProfile = PrincessProfile.from_dict(profile.to_dict())
	for sk: String in GarmentData.SLOT_KEYS:
		audit_prof.set_equipped_item(sk, item_id if sk == skey else &"")
	princess.apply_profile(audit_prof, false)
	_auto_camera_for_slot(gdata.slot)

	var meshes: Array[MeshInstance3D] = princess.get_wardrobe_slot_meshes(skey)
	var rep: Dictionary = _compute_meshes_quality_audit(meshes, skey, gdata.hidden_body_zones, gdata.display_name, String(item_id))
	_last_audit_report = rep
	_apply_audit_shader_mode(_audit_vis_mode, meshes, gdata.hidden_body_zones, not GarmentData.is_socket_slot(gdata.slot))
	_update_nameplate_for_audit(gdata.display_name, skey)
	if _active_mode == 2:
		_populate_left_panel()
	return rep


func audit_lingerie_style(is_bottom: bool, style_idx: int) -> Dictionary:
	_restore_from_audit_materials()
	_audit_slot_idx = 0
	_audit_lingerie_idx = clampi(style_idx, 0, 7)
	var audit_prof: PrincessProfile = PrincessProfile.from_dict(profile.to_dict())
	for sk: String in GarmentData.SLOT_KEYS:
		audit_prof.set_equipped_item(sk, &"")
	audit_prof.under_top_style = _audit_lingerie_idx
	audit_prof.under_bottom_style = _audit_lingerie_idx
	princess.apply_profile(audit_prof, false)
	set_camera_preset("lower" if is_bottom else "upper")

	var b_meshes: Array[MeshInstance3D] = princess.get_body_meshes()
	var title: String = "%s Lingerie Tile #%d (UV0_Body 2048x2048)" % ["Lower" if is_bottom else "Upper", _audit_lingerie_idx + 1]
	var rep: Dictionary = _compute_meshes_quality_audit(b_meshes, "UV0_BODY", 0, title, "under_%s_%d" % ["bot" if is_bottom else "top", _audit_lingerie_idx])
	_last_audit_report = rep
	_apply_audit_shader_mode(_audit_vis_mode, b_meshes, 0, false)
	_update_nameplate_for_audit(title, "BASE LINGERIE")
	if _active_mode == 2:
		_populate_left_panel()
	return rep


func set_audit_visualization_mode(mode_idx: int) -> void:
	_audit_vis_mode = clampi(mode_idx, -1, 7)
	if _audit_slot_idx == 0:
		var b_meshes: Array[MeshInstance3D] = princess.get_body_meshes()
		_restore_from_audit_materials()
		_apply_audit_shader_mode(_audit_vis_mode, b_meshes, 0, false)
	else:
		var wdb: Node = get_node_or_null("/root/WardrobeDB")
		var gd: GarmentData = (wdb.call("get_garment", _audit_item_id) as GarmentData) if wdb != null else null
		if gd != null:
			var sk: String = GarmentData.slot_to_key(gd.slot)
			var gms: Array[MeshInstance3D] = princess.get_wardrobe_slot_meshes(sk)
			_restore_from_audit_materials()
			_apply_audit_shader_mode(_audit_vis_mode, gms, gd.hidden_body_zones, not GarmentData.is_socket_slot(gd.slot))
	if _active_mode == 2:
		_populate_left_panel()


func export_uv_guide_png(out_path: String = "", res: int = 2048) -> String:
	var target_id: String = String(_audit_item_id) if _active_mode == 2 else (String(_design.base_item_id) if _design != null else "garment")
	if target_id.is_empty():
		target_id = "couture_template"
	var final_path: String = out_path
	if final_path.is_empty():
		var guide_dir: String = "user://uv_guides"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(guide_dir))
		final_path = guide_dir.path_join("uv_guide_%s.png" % target_id)

	var sz: int = clampi(res, 256, 4096)
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	# Subtle 16x16 dark checkerboard guide background
	var cell: int = maxi(8, sz / 16)
	for y: int in range(sz):
		var cy: int = y / cell
		for x: int in range(sz):
			var even: bool = (((x / cell) + cy) % 2) == 0
			img.set_pixel(x, y, Color(0.13, 0.10, 0.16, 1.0) if even else Color(0.09, 0.07, 0.12, 1.0))

	# Center X = 0.5 symmetry guide line
	var mid_x: int = sz / 2
	for y_m: int in range(sz):
		if (y_m / 12) % 2 == 0:
			img.set_pixel(mid_x, y_m, Color(0.35, 0.85, 1.0, 0.90))

	var tris: PackedVector2Array = _uv_canvas.uv_tris if _uv_canvas != null else PackedVector2Array()
	var zones: PackedColorArray = _uv_canvas.uv2_zones if _uv_canvas != null else PackedColorArray()
	var tcount: int = tris.size() / 3
	for ti: int in range(tcount):
		var a: Vector2i = Vector2i(clampi(int(round(tris[ti * 3].x * float(sz - 1))), 0, sz - 1), clampi(int(round(tris[ti * 3].y * float(sz - 1))), 0, sz - 1))
		var b: Vector2i = Vector2i(clampi(int(round(tris[ti * 3 + 1].x * float(sz - 1))), 0, sz - 1), clampi(int(round(tris[ti * 3 + 1].y * float(sz - 1))), 0, sz - 1))
		var c: Vector2i = Vector2i(clampi(int(round(tris[ti * 3 + 2].x * float(sz - 1))), 0, sz - 1), clampi(int(round(tris[ti * 3 + 2].y * float(sz - 1))), 0, sz - 1))
		if abs(a.x - b.x) > sz / 2 or abs(b.x - c.x) > sz / 2 or abs(c.x - a.x) > sz / 2:
			continue
		var lcol: Color = Color(0.92, 0.45, 0.58, 0.88)
		if ti < zones.size():
			var z: Color = zones[ti]
			if z.g > 0.35:
				lcol = Color(0.99, 0.84, 0.34, 0.95)
			elif z.r > 0.35:
				lcol = Color(0.36, 0.82, 1.0, 0.92)
		_draw_img_line(img, a, b, lcol, sz)
		_draw_img_line(img, b, c, lcol, sz)
		_draw_img_line(img, c, a, lcol, sz)

	var abs_out: String = ProjectSettings.globalize_path(final_path) if (final_path.begins_with("user://") or final_path.begins_with("res://")) else final_path
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	img.save_png(abs_out)
	_show_toast("Exported %dx%d UV Guide -> %s" % [sz, sz, final_path.get_file()])
	return final_path


static func _draw_img_line(img: Image, p0: Vector2i, p1: Vector2i, col: Color, sz: int) -> void:
	var dx: int = abs(p1.x - p0.x)
	var dy: int = -abs(p1.y - p0.y)
	var sx: int = 1 if p0.x < p1.x else -1
	var sy: int = 1 if p0.y < p1.y else -1
	var err: int = dx + dy
	var x: int = p0.x
	var y: int = p0.y
	var guard: int = 0
	while guard < sz * 3:
		guard += 1
		if x >= 0 and x < sz and y >= 0 and y < sz:
			img.set_pixel(x, y, col)
		if x == p1.x and y == p1.y:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy


# =============================================================================
# 3D Barycentric Raycast UV Picker (Sprint 2.4 Direct 3D Painting & Stamping)
# =============================================================================
func raycast_3d_paint_uv(screen_pos: Vector2) -> Vector2:
	if _camera == null or princess == null or _design == null:
		return Vector2(-1.0, -1.0)
	if _ray_cache_dirty:
		_rebuild_3d_raycast_cache()
	var ro: Vector3 = _camera.project_ray_origin(screen_pos)
	var rd: Vector3 = _camera.project_ray_normal(screen_pos)
	var best_t: float = 1.0e9
	var best_uv: Vector2 = Vector2(-1.0, -1.0)
	var n_tris: int = _ray_tri_a.size()

	for i: int in range(n_tris):
		var v0: Vector3 = _ray_tri_a[i]
		var e1: Vector3 = _ray_tri_b[i] - v0
		var e2: Vector3 = _ray_tri_c[i] - v0
		var h: Vector3 = rd.cross(e2)
		var a: float = e1.dot(h)
		if absf(a) < 1.0e-7:
			continue
		var f: float = 1.0 / a
		var s: Vector3 = ro - v0
		var u_b: float = f * s.dot(h)
		if u_b < 0.0 or u_b > 1.0:
			continue
		var q: Vector3 = s.cross(e1)
		var v_b: float = f * rd.dot(q)
		if v_b < 0.0 or (u_b + v_b) > 1.0:
			continue
		var t: float = f * e2.dot(q)
		if t > 0.05 and t < best_t:
			best_t = t
			var w0: float = 1.0 - u_b - v_b
			var hit_uv: Vector2 = _ray_uv_a[i] * w0 + _ray_uv_b[i] * u_b + _ray_uv_c[i] * v_b
			best_uv = Vector2(clampf(hit_uv.x, 0.0, 1.0), clampf(hit_uv.y, 0.0, 1.0))
	return best_uv


func _rebuild_3d_raycast_cache() -> void:
	_ray_tri_a.clear()
	_ray_tri_b.clear()
	_ray_tri_c.clear()
	_ray_uv_a.clear()
	_ray_uv_b.clear()
	_ray_uv_c.clear()
	_ray_cache_dirty = false
	if princess == null or _design == null:
		return

	var target_meshes: Array[MeshInstance3D] = (
		princess.get_body_meshes()
		if _design.is_skin_conformal
		else princess.get_wardrobe_slot_meshes(GarmentData.slot_to_key(_design.slot))
	)
	var skel: Skeleton3D = princess.appearance.get_skeleton() if princess.appearance != null else null

	for mi: MeshInstance3D in target_meshes:
		if mi == null or mi.mesh == null:
			continue
		var xf_world: Transform3D = mi.global_transform
		var use_skin: bool = (skel != null and mi.skin != null and mi.skin.get_bind_count() > 0)
		var skin_mats: Array[Transform3D] = []
		if use_skin:
			xf_world = skel.global_transform
			var bc: int = mi.skin.get_bind_count()
			skin_mats.resize(bc)
			for bi: int in range(bc):
				var b_idx: int = mi.skin.get_bind_bone(bi)
				var b_name: String = String(mi.skin.get_bind_name(bi))
				if b_idx < 0 and not b_name.is_empty():
					b_idx = skel.find_bone(b_name)
				if b_idx >= 0 and b_idx < skel.get_bone_count():
					skin_mats[bi] = skel.get_bone_global_pose(b_idx) * mi.skin.get_bind_pose(bi)
				else:
					skin_mats[bi] = Transform3D.IDENTITY

		for si: int in range(mi.mesh.get_surface_count()):
			var arrs: Array = mi.mesh.surface_get_arrays(si)
			if arrs.size() <= Mesh.ARRAY_TEX_UV:
				continue
			var verts: PackedVector3Array = (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
			var uvs: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV] as PackedVector2Array
			if verts.is_empty() or uvs.size() != verts.size():
				continue

			# Apply active BlendShapes for accurate morphed surface hits
			var bs_count: int = mi.mesh.get_blend_shape_count()
			if bs_count > 0:
				var bs_arrs: Array = mi.mesh.surface_get_blend_shape_arrays(si)
				for bsi: int in range(mini(bs_count, bs_arrs.size())):
					var bw: float = mi.get_blend_shape_value(bsi)
					if absf(bw) > 0.002 and bs_arrs[bsi] is Array:
						var b_verts: PackedVector3Array = (bs_arrs[bsi] as Array)[Mesh.ARRAY_VERTEX] as PackedVector3Array
						if b_verts.size() == verts.size():
							for vi_b: int in range(verts.size()):
								verts[vi_b] += (b_verts[vi_b] - (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array)[vi_b]) * bw

			# Apply CPU skinning + custom_shape_flare
			var bones: PackedInt32Array = arrs[Mesh.ARRAY_BONES] as PackedInt32Array if (use_skin and arrs[Mesh.ARRAY_BONES] is PackedInt32Array) else PackedInt32Array()
			var weights: PackedFloat32Array = arrs[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array if (use_skin and arrs[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array) else PackedFloat32Array()
			var b_stride: int = 8 if bones.size() == verts.size() * 8 else 4
			var has_valid_skin: bool = use_skin and (bones.size() == verts.size() * b_stride) and (weights.size() == bones.size())
			var flare_val: float = _design.shape_flare if (not _design.is_skin_conformal) else 0.0
			var flip_v: bool = (not _design.is_skin_conformal) and (not GarmentData.is_socket_slot(_design.slot))

			var world_v: PackedVector3Array = PackedVector3Array()
			world_v.resize(verts.size())
			for vi: int in range(verts.size()):
				var lp: Vector3 = verts[vi]
				if has_valid_skin:
					var sp: Vector3 = Vector3.ZERO
					var wsum: float = 0.0
					var base_o: int = vi * b_stride
					for k: int in range(b_stride):
						var w: float = weights[base_o + k]
						if w > 0.0001:
							var b_id: int = bones[base_o + k]
							if b_id >= 0 and b_id < skin_mats.size():
								sp += (skin_mats[b_id] * lp) * w
								wsum += w
					if wsum > 0.001:
						lp = sp / wsum
				if absf(flare_val) > 0.001:
					var fl_v: float = (1.0 - clampf(uvs[vi].y, 0.0, 1.0)) if flip_v else clampf(uvs[vi].y, 0.0, 1.0)
					var rxz: Vector2 = Vector2(lp.x, lp.z)
					var rlen: float = rxz.length()
					if rlen > 0.002:
						var dr: Vector2 = (rxz / rlen) * (pow(fl_v, 1.25) * flare_val * 0.14)
						lp.x += dr.x
						lp.z += dr.y
				world_v[vi] = xf_world * lp

			var idx: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] as PackedInt32Array
			if idx.size() >= 3:
				for ti: int in range(0, idx.size() - 2, 3):
					var i0: int = idx[ti]
					var i1: int = idx[ti + 1]
					var i2: int = idx[ti + 2]
					_ray_tri_a.append(world_v[i0])
					_ray_tri_b.append(world_v[i1])
					_ray_tri_c.append(world_v[i2])
					_ray_uv_a.append(uvs[i0])
					_ray_uv_b.append(uvs[i1])
					_ray_uv_c.append(uvs[i2])


# =============================================================================
# 2D & 3D Unified Brush / Stamp / Alpha-Scissors Dispatch
# =============================================================================
func _on_uv_canvas_pointer_down(uv: Vector2) -> void:
	if _active_mode != 1:
		return
	_handle_paint_or_stamp_down(uv)


func _on_uv_canvas_pointer_drag(uv: Vector2) -> void:
	if _active_mode != 1:
		return
	_handle_paint_drag(uv)


func _on_uv_canvas_pointer_up() -> void:
	_active_stroke_layer_idx = -1


func _handle_paint_or_stamp_down(uv: Vector2) -> void:
	if _baker == null or _design == null:
		return
	_mark_dirty(true)
	var eff_col: Color = _brush_color
	eff_col.a = _brush_opacity
	match _active_tool:
		0: # Paint Brush (Full-Color Albedo)
			_active_stroke_layer_idx = _baker.begin_brush_stroke(false, false, uv, _brush_radius_uv, eff_col, _mirror_x, 0)
			_populate_left_panel()
		1: # Gold Trim Brush (Dynamic Trim Channel)
			_active_stroke_layer_idx = _baker.begin_brush_stroke(false, false, uv, _brush_radius_uv, eff_col, _mirror_x, 1)
			_populate_left_panel()
		2: # Heraldic / Couture Stamp
			_baker.add_stamp_layer(_active_stamp_id, uv, maxf(0.035, _brush_radius_uv * 2.4), _stamp_rot_deg, eff_col, _mirror_x, 0, _custom_sticker_path)
			_populate_left_panel()
		3: # Alpha-Scissors Cutout Brush
			_active_stroke_layer_idx = _baker.begin_brush_stroke(true, true, uv, _brush_radius_uv, Color.WHITE, _mirror_x, 2)
			_populate_left_panel()
		4: # Fabric Restore Brush
			_active_stroke_layer_idx = _baker.begin_brush_stroke(true, false, uv, _brush_radius_uv, Color.WHITE, _mirror_x, 2)
			_populate_left_panel()


func _handle_paint_drag(uv: Vector2) -> void:
	if _baker == null or _active_stroke_layer_idx < 0:
		return
	_baker.append_brush_point(_active_stroke_layer_idx, uv)


func _on_baker_layers_changed() -> void:
	if _design != null:
		_design.has_alpha_cutouts = _baker.has_any_cutout_layers()
	_sync_live_design_to_princess(false)
	if _uv_canvas != null:
		_uv_canvas.queue_redraw()
	_refresh_footer_buttons()


# =============================================================================
# Live 3D Princess Preview & Quality Audit Engine
# =============================================================================
func _sync_live_design_to_princess(rebuild_slot_mesh: bool) -> void:
	if princess == null or _design == null:
		return
	_ray_cache_dirty = true
	var p_tex: Texture2D = _baker.get_live_paint_texture() if (_baker != null and not _baker.layers.is_empty()) else null
	var b_tex: Texture2D = _baker.get_live_cutout_border_texture() if (_baker != null and not _baker.layers.is_empty()) else null

	if _design.is_skin_conformal:
		var preview_p: PrincessProfile = PrincessProfile.from_dict(profile.to_dict())
		preview_p.set_equipped_item("INNER_TOP", &"")
		preview_p.set_equipped_item("MID_TOP", &"")
		preview_p.set_equipped_item("OUTER_COAT", &"")
		if _design.lingerie_slot == 1:
			preview_p.set_equipped_item("BOTTOM", &"")
			preview_p.set_equipped_item("LEGWEAR", &"")
			preview_p.under_bottom_style = _design.under_base_style
			preview_p.under_bottom_primary = _design.palette[0]
			preview_p.under_bottom_trim = _design.palette[2]
		else:
			preview_p.under_top_style = _design.under_base_style
			preview_p.under_top_primary = _design.palette[0]
			preview_p.under_top_trim = _design.palette[2]
		if rebuild_slot_mesh:
			princess.apply_profile(preview_p, false)
		princess.apply_live_lingerie_preview(_design.lingerie_slot == 0, _design, p_tex, b_tex)
		_update_nameplate_text(_design.display_name, "Lingerie & Base Layer  •  UV0_Body")
		return

	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	var base_gd: GarmentData = (wdb.call("get_garment", _design.base_item_id) as GarmentData) if wdb != null else null
	var skey: String = GarmentData.slot_to_key(_design.slot)

	if rebuild_slot_mesh and wdb != null:
		# Register a transient preview entry so fabric_class changes rebuild ShaderMaterial cleanly
		var preview_id: StringName = &"__couturier_live_preview__"
		var orig_id: StringName = _design.design_id
		_design.design_id = preview_id
		var temp_gd: GarmentData = _design.to_garment_data(base_gd)
		_design.design_id = orig_id
		(wdb.get("custom_garments") as Dictionary)[preview_id] = temp_gd

		var preview_p2: PrincessProfile = PrincessProfile.from_dict(profile.to_dict())
		# Clear outer obscuring layers when designing inner tops or skirts so player clearly sees the active piece!
		if skey == "INNER_TOP":
			preview_p2.set_equipped_item("MID_TOP", &"")
			preview_p2.set_equipped_item("OUTER_COAT", &"")
		elif skey == "MID_TOP" or skey == "BOTTOM":
			preview_p2.set_equipped_item("OUTER_COAT", &"")
		elif skey == "LEGWEAR":
			preview_p2.set_equipped_item("BOTTOM", &"")
			preview_p2.set_equipped_item("OUTER_COAT", &"")
		preview_p2.set_equipped_item(skey, preview_id)
		preview_p2.set_item_palette(preview_id, _design.palette)
		preview_p2.set_slot_palette(skey, _design.palette)
		princess.apply_profile(preview_p2, false)
		(wdb.get("custom_garments") as Dictionary).erase(preview_id)

	# Dynamically sync hidden_body_zones whenever cutouts expose underlying skin
	if base_gd != null:
		var eff_zones: int = _design.compute_effective_hidden_zones(base_gd.hidden_body_zones)
		princess.set_hidden_body_zones(eff_zones)
	princess.apply_live_couture_slot_preview(skey, _design, p_tex, b_tex)
	_update_nameplate_text(_design.display_name, "%s  •  %s" % [skey.capitalize(), FABRIC_LABELS[int(_design.fabric_class)]])


func _extract_active_design_uv_wireframe() -> void:
	if _uv_canvas == null or princess == null or _design == null:
		return
	var meshes: Array[MeshInstance3D] = (
		princess.get_body_meshes()
		if _design.is_skin_conformal
		else princess.get_wardrobe_slot_meshes(GarmentData.slot_to_key(_design.slot))
	)
	var extracted: Dictionary = _extract_uv_arrays_from_meshes(meshes, not _design.is_skin_conformal)
	_uv_canvas.uv_tris = extracted["tris"] as PackedVector2Array
	_uv_canvas.uv2_zones = extracted["zones"] as PackedColorArray
	_uv_canvas.queue_redraw()


func _extract_uv_arrays_from_meshes(meshes: Array[MeshInstance3D], flip_uv2_y: bool) -> Dictionary:
	var tris: PackedVector2Array = PackedVector2Array()
	var zones: PackedColorArray = PackedColorArray()
	for mi: MeshInstance3D in meshes:
		if mi == null or mi.mesh == null:
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			var arrs: Array = mi.mesh.surface_get_arrays(s)
			if arrs.size() <= Mesh.ARRAY_TEX_UV:
				continue
			var uvs: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV] as PackedVector2Array
			var uv2s: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV2] as PackedVector2Array if (arrs.size() > Mesh.ARRAY_TEX_UV2 and arrs[Mesh.ARRAY_TEX_UV2] is PackedVector2Array) else PackedVector2Array()
			var idx: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] as PackedInt32Array
			if uvs.is_empty():
				continue
			if idx.size() >= 3:
				for i: int in range(0, idx.size() - 2, 3):
					var i0: int = idx[i]
					var i1: int = idx[i + 1]
					var i2: int = idx[i + 2]
					tris.append(uvs[i0])
					tris.append(uvs[i1])
					tris.append(uvs[i2])
					if uv2s.size() > maxi(i0, maxi(i1, i2)):
						var a2: Vector2 = (uv2s[i0] + uv2s[i1] + uv2s[i2]) / 3.0
						var tr_w: float = (1.0 - a2.y) if flip_uv2_y else a2.y
						zones.append(Color(clampf(a2.x, 0.0, 1.0), clampf(tr_w, 0.0, 1.0), 0.0, 1.0))
					else:
						zones.append(Color(0, 0, 0, 1))
	return {"tris": tris, "zones": zones}


func _compute_meshes_quality_audit(
	meshes: Array[MeshInstance3D],
	slot_key: String,
	hidden_zones: int,
	display_title: String,
	raw_id: String
) -> Dictionary:
	var total_tris: int = 0
	var surface_count: int = 0
	var world_area_m2: float = 0.0
	var uv_area_norm: float = 0.0
	var out_of_bounds_uvs: int = 0
	var has_uv2: bool = false
	var has_color0: bool = false
	var has_custom0: bool = false
	var sum_prim: float = 0.0
	var sum_sec: float = 0.0
	var sum_trim: float = 0.0
	var zone_samples: int = 0
	var stretch_ratios: PackedFloat32Array = PackedFloat32Array()
	var flip_uv2: bool = (slot_key != "UV0_BODY" and not GarmentData.is_socket_slot(GarmentData.key_to_slot(slot_key)))

	for mi: MeshInstance3D in meshes:
		if mi == null or mi.mesh == null:
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			surface_count += 1
			var arrs: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var uvs: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV] as PackedVector2Array if arrs[Mesh.ARRAY_TEX_UV] is PackedVector2Array else PackedVector2Array()
			var uv2s: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV2] as PackedVector2Array if (arrs.size() > Mesh.ARRAY_TEX_UV2 and arrs[Mesh.ARRAY_TEX_UV2] is PackedVector2Array) else PackedVector2Array()
			if not uv2s.is_empty():
				has_uv2 = true
			if arrs.size() > Mesh.ARRAY_COLOR and arrs[Mesh.ARRAY_COLOR] is PackedColorArray and not (arrs[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty():
				has_color0 = true
			if arrs.size() > Mesh.ARRAY_CUSTOM0 and arrs[Mesh.ARRAY_CUSTOM0] != null:
				has_custom0 = true

			for uv_p: Vector2 in uvs:
				if uv_p.x < -0.02 or uv_p.x > 1.02 or uv_p.y < -0.02 or uv_p.y > 1.02:
					out_of_bounds_uvs += 1
			for u2_p: Vector2 in uv2s:
				var sw: float = clampf(u2_p.x, 0.0, 1.0)
				var tw: float = (1.0 - clampf(u2_p.y, 0.0, 1.0)) if flip_uv2 else clampf(u2_p.y, 0.0, 1.0)
				var pw: float = clampf(1.0 - maxf(sw, tw), 0.0, 1.0)
				sum_prim += pw
				sum_sec += sw
				sum_trim += tw
				zone_samples += 1

			var idx: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] as PackedInt32Array
			if idx.size() >= 3 and uvs.size() == verts.size():
				total_tris += idx.size() / 3
				for ti: int in range(0, idx.size() - 2, 3):
					var i0: int = idx[ti]
					var i1: int = idx[ti + 1]
					var i2: int = idx[ti + 2]
					var a3: float = (verts[i1] - verts[i0]).cross(verts[i2] - verts[i0]).length() * 0.5
					var du1: Vector2 = uvs[i1] - uvs[i0]
					var du2: Vector2 = uvs[i2] - uvs[i0]
					if absf(du1.x) > 0.45 or absf(du2.x) > 0.45:
						continue
					var a2: float = absf(du1.x * du2.y - du1.y * du2.x) * 0.5
					world_area_m2 += a3
					uv_area_norm += a2
					if a3 > 1.0e-6 and a2 > 1.0e-7:
						stretch_ratios.append(sqrt(a2) / sqrt(a3))

	var world_cm2: float = maxf(1.0, world_area_m2 * 10000.0)
	var tex_px2: float = uv_area_norm * 2048.0 * 2048.0
	var mean_px_per_cm: float = sqrt(maxf(1.0, tex_px2) / world_cm2)

	var max_stretch_pct: float = 0.0
	if stretch_ratios.size() > 4:
		var mean_r: float = 0.0
		for r: float in stretch_ratios:
			mean_r += r
		mean_r /= float(stretch_ratios.size())
		if mean_r > 1.0e-5:
			var accum_dev: float = 0.0
			for r2: float in stretch_ratios:
				accum_dev += absf(r2 - mean_r) / mean_r
			max_stretch_pct = (accum_dev / float(stretch_ratios.size())) * 100.0

	var budget: int = int(SLOT_TRI_BUDGETS.get(slot_key, 32000 if slot_key == "UV0_BODY" else 2600))
	var budget_ok: bool = (total_tris > 0 and total_tris <= budget)
	var density_ok: bool = (mean_px_per_cm >= 4.5)

	var z_names: PackedStringArray = PackedStringArray()
	var z_labels: PackedStringArray = ["Z1 Chest", "Z2 Waist", "Z3 Hips", "Z4 Arms", "Z5 Wrists", "Z6 Thighs", "Z7 Shins"]
	for zi: int in range(7):
		if ((hidden_zones >> zi) & 1) == 1:
			z_names.append(z_labels[zi])
	var zones_str: String = ", ".join(z_names) if not z_names.is_empty() else "None (0 Skin Zones Culled)"

	var denom_z: float = maxf(1.0, sum_prim + sum_sec + sum_trim)
	var p_pct: float = (sum_prim / denom_z) * 100.0 if zone_samples > 0 else 100.0
	var s_pct: float = (sum_sec / denom_z) * 100.0 if zone_samples > 0 else 0.0
	var t_pct: float = (sum_trim / denom_z) * 100.0 if zone_samples > 0 else 0.0

	if _uv_canvas != null:
		var ext: Dictionary = _extract_uv_arrays_from_meshes(meshes, flip_uv2)
		_uv_canvas.uv_tris = ext["tris"] as PackedVector2Array
		_uv_canvas.uv2_zones = ext["zones"] as PackedColorArray
		_uv_canvas.queue_redraw()

	return {
		"valid": total_tris > 0,
		"item_id": raw_id,
		"display_name": display_title,
		"slot_key": slot_key,
		"surfaces": surface_count,
		"tri_count": total_tris,
		"tri_budget": budget,
		"budget_ok": budget_ok,
		"atlas_res": "2048x2048 Linear Lossless",
		"mean_px_per_cm": snappedf(mean_px_per_cm, 0.1),
		"mean_stretch_pct": snappedf(max_stretch_pct, 0.1),
		"out_of_bounds_uvs": out_of_bounds_uvs,
		"has_uv2": has_uv2,
		"has_color0": has_color0,
		"has_custom0": has_custom0,
		"primary_pct": snappedf(p_pct, 0.1),
		"secondary_pct": snappedf(s_pct, 0.1),
		"trim_pct": snappedf(t_pct, 0.1),
		"hidden_zones_mask": hidden_zones,
		"hidden_zones_text": zones_str,
		"verdict": "PASS" if (budget_ok and density_ok) else "WARN",
	}


func _apply_audit_shader_mode(mode_idx: int, target_meshes: Array[MeshInstance3D], hidden_zones: int, flip_uv2: bool) -> void:
	if mode_idx < 0:
		return
	var audit_sh: Shader = ResourceLoader.load(AUDIT_SHADER_PATH) as Shader
	if audit_sh == null:
		return
	var smat: ShaderMaterial = ShaderMaterial.new()
	smat.shader = audit_sh
	smat.set_shader_parameter("audit_mode", mode_idx)
	smat.set_shader_parameter("is_body_xray_target", false)
	smat.set_shader_parameter("invert_uv2_y", flip_uv2)
	smat.set_shader_parameter("hidden_body_zones", hidden_zones)
	var fil_tex: Texture2D = PrincessCharacter._get_cached_couture_tex("tex_couture_filigree_lace_rgba.png")
	var ilm_tex: Texture2D = PrincessCharacter._get_cached_couture_tex("tex_couture_ilm_ao_rgba.png")
	var nrm_tex: Texture2D = PrincessCharacter._get_cached_couture_tex("tex_couture_brocade_normal.png")
	if fil_tex != null:
		smat.set_shader_parameter("couture_filigree_lace_tex", fil_tex)
	if ilm_tex != null:
		smat.set_shader_parameter("couture_ilm_ao_tex", ilm_tex)
	if nrm_tex != null:
		smat.set_shader_parameter("couture_normal_tex", nrm_tex)

	for mi: MeshInstance3D in target_meshes:
		if mi != null and mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				_saved_audit_mats.append({"mi": mi, "s": s, "mat": mi.get_surface_override_material(s)})
				mi.set_surface_override_material(s, smat)

	# In Mode 5 (7-Zone Body Culling X-Ray), temporarily uncull body zones & display color-coded Zone IDs on Princess_Body!
	if mode_idx == 5 and princess != null:
		princess.set_hidden_body_zones(0)
		var b_mat: ShaderMaterial = ShaderMaterial.new()
		b_mat.shader = audit_sh
		b_mat.set_shader_parameter("is_body_xray_target", true)
		b_mat.set_shader_parameter("hidden_body_zones", hidden_zones)
		var z_tex: Texture2D = PrincessCharacter._get_cached_mask("tex_body_zones_mask.png")
		if z_tex != null:
			b_mat.set_shader_parameter("body_zones_tex", z_tex)
		for bmi: MeshInstance3D in princess.get_body_meshes():
			if bmi != null and bmi.mesh != null and not target_meshes.has(bmi):
				for sb: int in range(bmi.mesh.get_surface_count()):
					var orig_m: Material = bmi.get_surface_override_material(sb)
					if orig_m != null and orig_m.resource_path != "":
						pass
					_saved_audit_mats.append({"mi": bmi, "s": sb, "mat": orig_m})
					bmi.set_surface_override_material(sb, b_mat)


func _restore_from_audit_materials() -> void:
	if _saved_audit_mats.is_empty():
		return
	for entry: Dictionary in _saved_audit_mats:
		var mi: MeshInstance3D = entry.get("mi") as MeshInstance3D
		if mi != null and is_instance_valid(mi):
			var si: int = int(entry.get("s", 0))
			if mi.mesh != null and si < mi.mesh.get_surface_count():
				mi.set_surface_override_material(si, entry.get("mat") as Material)
	_saved_audit_mats.clear()


# =============================================================================
# UI Shell Construction (Style 1 — Refined Royal Glass)
# =============================================================================
func _build_ui_shell() -> void:
	for ch: Node in _root_control.get_children():
		_root_control.remove_child(ch)
		ch.queue_free()
	_mode_tab_btns.clear()
	_cam_preset_btns.clear()
	_studio_tab_btns.clear()
	_studio_boxes.clear()

	# 1. Top-Left Unified Navigation ([ <- Back ] + [ Royal Persona | Royal Couturier | Royal Stables ])
	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.anchor_left = 0.0
	top_hb.anchor_top = 0.0
	top_hb.anchor_right = 0.335
	top_hb.anchor_bottom = 0.0
	top_hb.offset_left = 26.0
	top_hb.offset_top = 16.0
	top_hb.offset_right = 0.0
	top_hb.offset_bottom = 54.0
	top_hb.add_theme_constant_override("separation", 10)
	_root_control.add_child(top_hb)
	_top_nav_bar = top_hb

	var back_btn: Button = Button.new()
	back_btn.text = "←  Back"
	back_btn.custom_minimum_size = Vector2(96, 38)
	back_btn.tooltip_text = "Return to previous screen (Esc)"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(back_btn, false, _font_sans, 13)
	back_btn.add_theme_stylebox_override("normal", RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 9, 12.0, 5.0, 6))
	back_btn.pressed.connect(func() -> void: _request_leave_to(_return_scene))
	top_hb.add_child(back_btn)

	var sw_panel: PanelContainer = PanelContainer.new()
	sw_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sw_panel.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 4.0, 3.0, 6))
	top_hb.add_child(sw_panel)
	var sw_hb: HBoxContainer = HBoxContainer.new()
	sw_hb.add_theme_constant_override("separation", 4)
	sw_panel.add_child(sw_hb)

	for pair_nav: Array in [
		["Royal Persona", CHARACTER_CREATOR_SCENE, false],
		["Royal Couturier", "", true],
		["Royal Stables", MOUNTS_CONFIGURATOR_SCENE, false],
	]:
		var nb: Button = Button.new()
		nb.text = String(pair_nav[0])
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nb.custom_minimum_size = Vector2(0, 30)
		var is_act_n: bool = bool(pair_nav[2])
		var target_sc: String = String(pair_nav[1])
		RoyalAtelierThemeBuilder.apply_glass_pill_button(nb, is_act_n, _font_serif if _font_serif != null else _font_sans, 13, not is_act_n)
		if not is_act_n:
			nb.add_theme_color_override("font_color", COL_MUTED_TEXT)
			nb.pressed.connect(func() -> void: _request_leave_to(target_sc))
		sw_hb.add_child(nb)

	# 2. Left 33.5% Frosted Dark-Plum Glass Panel
	_left_panel = PanelContainer.new()
	_left_panel.anchor_left = 0.0
	_left_panel.anchor_top = 0.0
	_left_panel.anchor_right = 0.335
	_left_panel.anchor_bottom = 1.0
	_left_panel.offset_left = 26.0
	_left_panel.offset_top = 62.0
	_left_panel.offset_right = 0.0
	_left_panel.offset_bottom = -20.0
	_left_panel.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(16.0, 14.0, false))
	_root_control.add_child(_left_panel)

	var left_vb: VBoxContainer = VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 10)
	_left_panel.add_child(left_vb)

	var tab_row: HBoxContainer = HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	left_vb.add_child(tab_row)
	for mi_t: int in range(MODE_TABS.size()):
		var cap_t: int = mi_t
		var tb: Button = Button.new()
		tb.text = MODE_TABS[mi_t]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		RoyalAtelierThemeBuilder.apply_underline_subtab(tb, mi_t == _active_mode, false, _font_sans, 13)
		tb.pressed.connect(func() -> void: select_mode_tab(cap_t))
		tab_row.add_child(tb)
		_mode_tab_btns.append(tb)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_vb.add_child(scroll)

	_content_vb = VBoxContainer.new()
	_content_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vb.add_theme_constant_override("separation", 9)
	scroll.add_child(_content_vb)

	left_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	var footer_hb: HBoxContainer = HBoxContainer.new()
	footer_hb.add_theme_constant_override("separation", 7)
	left_vb.add_child(footer_hb)

	_undo_btn = Button.new()
	_undo_btn.text = "↶ Undo"
	_undo_btn.custom_minimum_size = Vector2(78, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_undo_btn, false, _font_sans, 12)
	_undo_btn.pressed.connect(undo_last_action)
	footer_hb.add_child(_undo_btn)

	var uv_exp_btn: Button = Button.new()
	uv_exp_btn.text = "UV Guide"
	uv_exp_btn.custom_minimum_size = Vector2(88, 38)
	uv_exp_btn.tooltip_text = "Export 2048x2048 UV Wireframe & Dye-Zone Guide PNG"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(uv_exp_btn, false, _font_sans, 12)
	uv_exp_btn.pressed.connect(func() -> void: export_uv_guide_png())
	footer_hb.add_child(uv_exp_btn)

	_save_btn = Button.new()
	_save_btn.text = "Bake & Save to Wardrobe"
	_save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_btn.custom_minimum_size = Vector2(0, 38)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_save_btn, _font_sans, 13)
	_save_btn.pressed.connect(func() -> void: bake_and_publish_current_design(true))
	footer_hb.add_child(_save_btn)

	# 3. Quiet Single-Row Top-Right Stage Bar
	_build_quiet_stage_bar()

	# 4. Docked Right-Side Interactive 2D Pattern Paint & UV0/UV2 Wireframe Canvas
	_uv_dock_panel = PanelContainer.new()
	_uv_dock_panel.anchor_left = 1.0
	_uv_dock_panel.anchor_top = 0.0
	_uv_dock_panel.anchor_right = 1.0
	_uv_dock_panel.anchor_bottom = 0.0
	_uv_dock_panel.offset_left = -464.0
	_uv_dock_panel.offset_top = 62.0
	_uv_dock_panel.offset_right = -24.0
	_uv_dock_panel.offset_bottom = 556.0
	_uv_dock_panel.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(12.0, 12.0, true))
	_root_control.add_child(_uv_dock_panel)

	var dock_vb: VBoxContainer = VBoxContainer.new()
	dock_vb.add_theme_constant_override("separation", 6)
	_uv_dock_panel.add_child(dock_vb)
	dock_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("2D Pattern & UV0/UV2 Canvas", _font_sans, "Synced Live to 3D"))

	_uv_canvas = UvPatternDockCanvas.new()
	_uv_canvas.host = self
	_uv_canvas.custom_minimum_size = Vector2(414, 414)
	_uv_canvas.mouse_default_cursor_shape = Control.CURSOR_CROSS
	dock_vb.add_child(_uv_canvas)

	var dock_hint: Label = Label.new()
	dock_hint.text = "L-Drag on 2D Canvas or 3D Princess to Paint/Cut  •  R-Drag 3D to Orbit"
	dock_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(dock_hint, 10, COL_MUTED_TEXT)
	dock_vb.add_child(dock_hint)

	# 5. Bottom-Center Glass Nameplate Capsule & Auto-Fading Toast
	_nameplate_panel = PanelContainer.new()
	_nameplate_panel.anchor_left = 0.56
	_nameplate_panel.anchor_top = 1.0
	_nameplate_panel.anchor_right = 0.56
	_nameplate_panel.anchor_bottom = 1.0
	_nameplate_panel.offset_left = -185.0
	_nameplate_panel.offset_top = -68.0
	_nameplate_panel.offset_right = 185.0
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
	_nameplate_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(_nameplate_title, 15, COL_GOLD_TEXT)
	np_vb.add_child(_nameplate_title)

	_nameplate_sub = Label.new()
	_nameplate_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_nameplate_sub, 11, COL_MUTED_TEXT)
	np_vb.add_child(_nameplate_sub)

	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.56
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_right = 0.56
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -235.0
	_toast_panel.offset_top = -104.0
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

	# 6. Shared 3-Tab Right-Side Studio Drawer + Show UI Pill + FileDialog + Unsaved Modal
	_build_studio_drawer()

	_unhide_btn = Button.new()
	_unhide_btn.text = "Show UI"
	_unhide_btn.anchor_left = 1.0
	_unhide_btn.anchor_right = 1.0
	_unhide_btn.offset_left = -124.0
	_unhide_btn.offset_top = 16.0
	_unhide_btn.offset_right = -24.0
	_unhide_btn.offset_bottom = 54.0
	_unhide_btn.visible = false
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_unhide_btn, false, _font_sans, 12)
	_unhide_btn.pressed.connect(func() -> void: _set_ui_hidden(false))
	_root_control.add_child(_unhide_btn)

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Image Files"])
	_file_dialog.size = Vector2i(820, 540)
	_file_dialog.file_selected.connect(_on_file_dialog_selected)
	_root_control.add_child(_file_dialog)

	var on_confirm_save: Callable = func() -> void:
		bake_and_publish_current_design(true)
		if not _pending_leave_scene.is_empty():
			get_tree().change_scene_to_file(_pending_leave_scene)
	var on_confirm_discard: Callable = func() -> void:
		_is_dirty = false
		if not _pending_leave_scene.is_empty():
			get_tree().change_scene_to_file(_pending_leave_scene)
	_unsaved_modal = RoyalAtelierThemeBuilder.build_unsaved_confirm_modal(
		_root_control,
		_font_serif,
		_font_sans,
		on_confirm_save,
		on_confirm_discard
	)


func _build_quiet_stage_bar() -> void:
	_stage_bar_panel = PanelContainer.new()
	_stage_bar_panel.anchor_left = 1.0
	_stage_bar_panel.anchor_right = 1.0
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

	for cp: Array in [["Full", "full"], ["Upper", "upper"], ["Lower", "lower"], ["Back", "back"]]:
		var lbl_c: String = String(cp[0])
		var key_c: String = String(cp[1])
		var cb: Button = Button.new()
		cb.text = lbl_c
		cb.custom_minimum_size = Vector2(48, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(cb, key_c == _active_cam_preset, _font_sans, 12, key_c != _active_cam_preset)
		cb.pressed.connect(func() -> void: set_camera_preset(key_c))
		hb.add_child(cb)
		_cam_preset_btns[key_c] = cb

	hb.add_child(_make_v_divider())

	_uv_dock_toggle_btn = Button.new()
	_uv_dock_toggle_btn.text = "2D UV: ON"
	_uv_dock_toggle_btn.custom_minimum_size = Vector2(82, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_uv_dock_toggle_btn, _show_uv_dock, _font_sans, 12, not _show_uv_dock)
	_uv_dock_toggle_btn.pressed.connect(func() -> void:
		_show_uv_dock = not _show_uv_dock
		if _show_uv_dock and _studio_open:
			_studio_open = false
			_studio_drawer.visible = false
			RoyalAtelierThemeBuilder.apply_glass_pill_button(_studio_btn, false, _font_sans, 12, true)
		_uv_dock_panel.visible = _show_uv_dock
		_uv_dock_toggle_btn.text = "2D UV: ON" if _show_uv_dock else "2D UV: OFF"
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_uv_dock_toggle_btn, _show_uv_dock, _font_sans, 12, not _show_uv_dock)
		_update_h_offset()
	)
	hb.add_child(_uv_dock_toggle_btn)

	hb.add_child(_make_v_divider())

	_mood_dropdown_btn = Button.new()
	_mood_dropdown_btn.text = "Atelier ▾"
	_mood_dropdown_btn.custom_minimum_size = Vector2(88, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_mood_dropdown_btn, false, _font_sans, 12, true)
	_mood_dropdown_btn.pressed.connect(func() -> void:
		if _mood_popover != null:
			_mood_popover.visible = not _mood_popover.visible
	)
	hb.add_child(_mood_dropdown_btn)

	_studio_btn = Button.new()
	_studio_btn.text = "Studio ▾"
	_studio_btn.custom_minimum_size = Vector2(78, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_studio_btn, false, _font_sans, 12, true)
	_studio_btn.pressed.connect(func() -> void: _set_studio_open(not _studio_open))
	hb.add_child(_studio_btn)

	var hide_b: Button = Button.new()
	hide_b.text = "Hide"
	hide_b.custom_minimum_size = Vector2(48, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(hide_b, false, _font_sans, 12, true)
	hide_b.pressed.connect(func() -> void: _set_ui_hidden(true))
	hb.add_child(hide_b)

	_mood_popover = PanelContainer.new()
	_mood_popover.anchor_left = 1.0
	_mood_popover.anchor_right = 1.0
	_mood_popover.offset_left = -320.0
	_mood_popover.offset_top = 58.0
	_mood_popover.offset_right = -120.0
	_mood_popover.visible = false
	_mood_popover.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 10.0, 10.0, 12)
	)
	_root_control.add_child(_mood_popover)
	var mvb: VBoxContainer = VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 4)
	_mood_popover.add_child(mvb)
	for pr: Dictionary in RoyalStageBackdrop.WORLD_PRESETS:
		var wid: String = String(pr["id"])
		var mb: Button = Button.new()
		mb.text = String(pr["label"])
		mb.custom_minimum_size = Vector2(176, 27)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(mb, false, _font_sans, 11)
		mb.pressed.connect(func() -> void:
			_mood_popover.visible = false
			_apply_atmosphere(wid)
		)
		mvb.add_child(mb)


func _build_studio_drawer() -> void:
	_studio_drawer = PanelContainer.new()
	_studio_drawer.anchor_left = 1.0
	_studio_drawer.anchor_top = 0.0
	_studio_drawer.anchor_right = 1.0
	_studio_drawer.anchor_bottom = 1.0
	_studio_drawer.offset_left = -410.0
	_studio_drawer.offset_top = 62.0
	_studio_drawer.offset_right = -24.0
	_studio_drawer.offset_bottom = -20.0
	_studio_drawer.visible = false
	_studio_drawer.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(14.0, 14.0, true))
	_root_control.add_child(_studio_drawer)

	var svb: VBoxContainer = VBoxContainer.new()
	svb.add_theme_constant_override("separation", 8)
	_studio_drawer.add_child(svb)

	var st_tabs: HBoxContainer = HBoxContainer.new()
	st_tabs.add_theme_constant_override("separation", 5)
	svb.add_child(st_tabs)
	var st_names: PackedStringArray = ["Lighting", "Wind & Cloth", "Graphics"]
	for si: int in range(3):
		var cap_s: int = si
		var sb: Button = Button.new()
		sb.text = st_names[si]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		RoyalAtelierThemeBuilder.apply_underline_subtab(sb, si == 0, false, _font_sans, 12)
		sb.pressed.connect(func() -> void:
			_studio_tab = cap_s
			for k: int in range(_studio_tab_btns.size()):
				RoyalAtelierThemeBuilder.apply_underline_subtab(_studio_tab_btns[k], k == _studio_tab, false, _font_sans, 12)
				_studio_boxes[k].visible = (k == _studio_tab)
		)
		st_tabs.add_child(sb)
		_studio_tab_btns.append(sb)

	# Tab 0: Lighting Worlds
	var box_light: VBoxContainer = VBoxContainer.new()
	box_light.add_theme_constant_override("separation", 7)
	svb.add_child(box_light)
	_studio_boxes.append(box_light)
	box_light.add_child(RoyalAtelierThemeBuilder.make_section_header("Royal World Stage", _font_sans))
	var wgrid: GridContainer = GridContainer.new()
	wgrid.columns = 2
	wgrid.add_theme_constant_override("h_separation", 6)
	wgrid.add_theme_constant_override("v_separation", 6)
	box_light.add_child(wgrid)
	for pr2: Dictionary in RoyalStageBackdrop.WORLD_PRESETS:
		var wid2: String = String(pr2["id"])
		var wb: Button = Button.new()
		wb.text = String(pr2.get("short_label", pr2["label"]))
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wb.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(wb, wid2 == _atmo_preset_id, _font_sans, 11)
		wb.pressed.connect(func() -> void: _apply_atmosphere(wid2))
		wgrid.add_child(wb)

	# Tab 1: Wind & Cloth Physics (Test custom cropped/cutout outfits in 3D wind!)
	var box_wind: VBoxContainer = VBoxContainer.new()
	box_wind.visible = false
	box_wind.add_theme_constant_override("separation", 7)
	svb.add_child(box_wind)
	_studio_boxes.append(box_wind)
	box_wind.add_child(RoyalAtelierThemeBuilder.make_section_header("3D Wind Tunnel Test (0 - 28 m/s)", _font_sans))
	var wp_row: HBoxContainer = HBoxContainer.new()
	wp_row.add_theme_constant_override("separation", 5)
	box_wind.add_child(wp_row)
	for wp_pair: Array in [["Calm", 0.0], ["Breeze", 6.5], ["Gale", 15.0], ["Storm", 24.0]]:
		var wspd: float = float(wp_pair[1])
		var wpb: Button = Button.new()
		wpb.text = String(wp_pair[0])
		wpb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wpb.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(wpb, false, _font_sans, 11)
		wpb.pressed.connect(func() -> void:
			_wind_strength_mps = wspd
			_apply_wind_to_princess()
		)
		wp_row.add_child(wpb)

	_add_bound_slider(box_wind, "Wind Speed (m/s)", 0.0, 28.0, 0.5, _wind_strength_mps, func(v: float) -> void:
		_wind_strength_mps = v
		_apply_wind_to_princess()
	)
	_add_bound_slider(box_wind, "Wind Yaw (deg)", -180.0, 180.0, 2.0, _wind_horiz_deg, func(v: float) -> void:
		_wind_horiz_deg = v
		_apply_wind_to_princess()
	)
	box_wind.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	box_wind.add_child(RoyalAtelierThemeBuilder.make_section_header("Planar-DAT Cloth Physics Presets", _font_sans))
	var cp_grid: GridContainer = GridContainer.new()
	cp_grid.columns = 2
	cp_grid.add_theme_constant_override("h_separation", 6)
	cp_grid.add_theme_constant_override("v_separation", 6)
	box_wind.add_child(cp_grid)
	var cp_buttons: Array[Button] = []
	for pidx: int in range(ClothMaterialPhysicsConfig.PRESET_IDS.size()):
		var pid_c: String = ClothMaterialPhysicsConfig.PRESET_IDS[pidx]
		var plabel: String = ClothMaterialPhysicsConfig.PRESET_DISPLAY_NAMES[pidx]
		var cpb: Button = Button.new()
		cpb.text = plabel
		cpb.tooltip_text = ClothMaterialPhysicsConfig.get_preset_description(pid_c)
		cpb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cpb.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(cpb, pid_c == _active_cloth_preset_id, _font_sans, 11)
		cp_buttons.append(cpb)
		cp_grid.add_child(cpb)
	for pidx: int in range(cp_buttons.size()):
		var pid_c: String = ClothMaterialPhysicsConfig.PRESET_IDS[pidx]
		var plabel: String = ClothMaterialPhysicsConfig.PRESET_DISPLAY_NAMES[pidx]
		var cpb: Button = cp_buttons[pidx]
		var on_cp_press: Callable = func() -> void:
			_active_cloth_preset_id = pid_c
			for bi: int in range(cp_buttons.size()):
				RoyalAtelierThemeBuilder.apply_glass_pill_button(
					cp_buttons[bi],
					ClothMaterialPhysicsConfig.PRESET_IDS[bi] == _active_cloth_preset_id,
					_font_sans,
					11
				)
			if princess != null:
				var cfg: ClothMaterialPhysicsConfig = princess.get_cloth_physics_config()
				if cfg != null:
					cfg.apply_preset(pid_c)
					cfg.save_overrides()
			_show_toast("Cloth Physics -> %s" % plabel)
		cpb.pressed.connect(on_cp_press)

	# Tab 2: Graphics (Shared 1:1 RoyalSettingsPanel Studio Graphics tab)
	var box_gfx: VBoxContainer = VBoxContainer.new()
	box_gfx.visible = false
	box_gfx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box_gfx.add_theme_constant_override("separation", 7)
	svb.add_child(box_gfx)
	_studio_boxes.append(box_gfx)
	var couturier_gfx_panel: RoyalSettingsPanel = RoyalSettingsPanel.new()
	couturier_gfx_panel.name = "StudioGraphicsPanel"
	box_gfx.add_child(couturier_gfx_panel)
	couturier_gfx_panel.setup_compact_studio_tab(_font_sans)
	couturier_gfx_panel.toast_requested.connect(_show_toast)


# =============================================================================
# Dynamic Left Panel Modes (0: Archetype & Cut, 1: Paint & Cutouts, 2: Audit)
# =============================================================================
func _populate_left_panel() -> void:
	if _content_vb == null:
		return
	for ch: Node in _content_vb.get_children():
		_content_vb.remove_child(ch)
		ch.queue_free()

	match _active_mode:
		0:
			_build_mode_archetype_and_cut()
		1:
			_build_mode_paint_and_cutouts()
		2:
			_build_mode_inspect_and_audit()


func _build_mode_archetype_and_cut() -> void:
	if _design == null:
		return
	var wdb: Node = get_node_or_null("/root/WardrobeDB")

	# Custom Name Entry
	var name_hb: HBoxContainer = HBoxContainer.new()
	name_hb.add_theme_constant_override("separation", 8)
	_content_vb.add_child(name_hb)
	var nl: Label = Label.new()
	nl.text = "Piece Name:"
	_apply_sans(nl, 12, COL_MUTED_TEXT)
	name_hb.add_child(nl)

	var ne: LineEdit = LineEdit.new()
	ne.text = _design.display_name
	ne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ne.custom_minimum_size = Vector2(0, 30)
	if _font_sans != null:
		ne.add_theme_font_override("font", _font_sans)
	ne.add_theme_font_size_override("font_size", 12)
	ne.add_theme_color_override("font_color", COL_GOLD_TEXT)
	ne.add_theme_stylebox_override("normal", RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_BG, RoyalAtelierThemeBuilder.GLASS_CARD_BORDER, 1, 7, 10.0, 4.0))
	ne.text_changed.connect(func(nt: String) -> void:
		_design.display_name = nt.strip_edges() if not nt.strip_edges().is_empty() else "Custom Couture Piece"
		_mark_dirty(true)
	)
	name_hb.add_child(ne)

	# Category Switcher
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Category (From Skin-Conformal Lingerie to Coats)", _font_sans))
	var cat_hb: HBoxContainer = HBoxContainer.new()
	cat_hb.add_theme_constant_override("separation", 4)
	_content_vb.add_child(cat_hb)
	for ci: int in range(ARCHETYPE_CATEGORIES.size()):
		var cap_ci: int = ci
		var cb: Button = Button.new()
		cb.text = String(ARCHETYPE_CATEGORIES[ci]["label"])
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(cb, ci == _active_cat_idx, _font_sans, 11)
		cb.pressed.connect(func() -> void:
			_active_cat_idx = cap_ci
			_populate_left_panel()
		)
		cat_hb.add_child(cb)

	var cmeta: Dictionary = ARCHETYPE_CATEGORIES[_active_cat_idx]
	var is_ling_cat: bool = bool(cmeta["is_lingerie"])
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Base Silhouette Archetype", _font_sans))
	var arch_grid: GridContainer = GridContainer.new()
	arch_grid.columns = 2
	arch_grid.add_theme_constant_override("h_separation", 6)
	arch_grid.add_theme_constant_override("v_separation", 6)
	_content_vb.add_child(arch_grid)

	if is_ling_cat:
		for litem: Dictionary in (cmeta["items"] as Array):
			var is_bot_l: bool = bool(litem["is_bot"])
			var st_l: int = int(litem["style"])
			var lbl_l: String = String(litem["label"])
			var act_l: bool = _design.is_skin_conformal and ((_design.lingerie_slot == 1) == is_bot_l) and (_design.under_base_style == st_l)
			var lb: Button = Button.new()
			lb.text = lbl_l
			lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lb.custom_minimum_size = Vector2(0, 32)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(lb, act_l, _font_sans, 11)
			lb.pressed.connect(func() -> void: start_new_lingerie_design(is_bot_l, st_l, "Custom %s" % lbl_l))
			arch_grid.add_child(lb)
	else:
		var cand_list: Array[GarmentData] = []
		if wdb != null:
			cand_list.append_array(wdb.call("get_garments_by_slot", cmeta["slot"], false) as Array[GarmentData])
			if cmeta.has("alt_slot"):
				cand_list.append_array(wdb.call("get_garments_by_slot", cmeta["alt_slot"], false) as Array[GarmentData])
		var shown: int = 0
		for gd_a: GarmentData in cand_list:
			if shown >= 8:
				break
			shown += 1
			var aid: StringName = gd_a.id
			var aname: String = gd_a.display_name
			var act_a: bool = (not _design.is_skin_conformal) and (_design.base_item_id == aid)
			var ab: Button = Button.new()
			ab.text = aname
			ab.clip_text = true
			ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ab.custom_minimum_size = Vector2(0, 32)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(ab, act_a, _font_sans, 11)
			ab.pressed.connect(func() -> void: start_new_design_from_archetype(aid))
			arch_grid.add_child(ab)

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# Parametric Cut & Silhouette Controls (for 3D Garments)
	if not _design.is_skin_conformal:
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Parametric Cut, Length & Silhouette (0.00 ms)", _font_sans))
		_add_bound_slider(_content_vb, "Hem / Sleeve Length", 0.22, 1.0, 0.01, _design.cut_hem_v_max, func(v: float) -> void:
			_design.use_parametric_cut = true
			_design.cut_hem_v_max = v
			_mark_dirty(true)
			_sync_live_design_to_princess(false)
			if _uv_canvas != null:
				_uv_canvas.queue_redraw()
		)
		_add_bound_slider(_content_vb, "Bell Flare & Volume", -0.30, 0.60, 0.01, _design.shape_flare, func(v: float) -> void:
			_design.shape_flare = v
			_mark_dirty(true)
			_sync_live_design_to_princess(false)
		)
		_add_bound_slider(_content_vb, "Side-Slit Depth (Twin)", 0.0, 0.72, 0.01, _design.cut_slit_depth_l, func(v: float) -> void:
			_design.use_parametric_cut = true
			_design.cut_slit_depth_l = v
			_design.cut_slit_depth_r = v
			_mark_dirty(true)
			_sync_live_design_to_princess(false)
		)
		_add_bound_slider(_content_vb, "Scallop Hem Wave", 0.0, 0.12, 0.005, _design.cut_scallop_amp, func(v: float) -> void:
			_design.use_parametric_cut = true
			_design.cut_scallop_amp = v
			_mark_dirty(true)
			_sync_live_design_to_princess(false)
			if _uv_canvas != null:
				_uv_canvas.queue_redraw()
		)
		_add_bound_slider(_content_vb, "High-Low Asymmetry", -0.36, 0.36, 0.01, _design.cut_asymmetry, func(v: float) -> void:
			_design.use_parametric_cut = true
			_design.cut_asymmetry = v
			_mark_dirty(true)
			_sync_live_design_to_princess(false)
			if _uv_canvas != null:
				_uv_canvas.queue_redraw()
		)
		_add_bound_slider(_content_vb, "Neckline / Top Cut", 0.0, 0.44, 0.01, _design.cut_neckline_v_min, func(v: float) -> void:
			_design.use_parametric_cut = true
			_design.cut_neckline_v_min = v
			_mark_dirty(true)
			_sync_live_design_to_princess(false)
		)

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Fabric Material & Physics Class", _font_sans))
		var fab_grid: GridContainer = GridContainer.new()
		fab_grid.columns = 3
		fab_grid.add_theme_constant_override("h_separation", 5)
		fab_grid.add_theme_constant_override("v_separation", 5)
		_content_vb.add_child(fab_grid)
		for fi: int in range(FABRIC_LABELS.size()):
			var cap_f: int = fi
			var fb: Button = Button.new()
			fb.text = FABRIC_LABELS[fi]
			fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			fb.custom_minimum_size = Vector2(0, 28)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(fb, int(_design.fabric_class) == fi, _font_sans, 11)
			fb.pressed.connect(func() -> void:
				_push_design_undo()
				_design.fabric_class = cap_f as GarmentData.FabricMaterialClass
				_mark_dirty(true)
				_sync_live_design_to_princess(true)
				_populate_left_panel()
			)
			fab_grid.add_child(fb)

		var wv_grid: GridContainer = GridContainer.new()
		wv_grid.columns = 3
		wv_grid.add_theme_constant_override("h_separation", 5)
		wv_grid.add_theme_constant_override("v_separation", 5)
		_content_vb.add_child(wv_grid)
		for wi: int in range(WEAVE_LABELS.size()):
			var cap_w: int = wi
			var wb_p: Button = Button.new()
			wb_p.text = WEAVE_LABELS[wi]
			wb_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			wb_p.custom_minimum_size = Vector2(0, 26)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(wb_p, _design.pattern_id == wi, _font_sans, 10)
			wb_p.pressed.connect(func() -> void:
				_design.pattern_id = cap_w
				_mark_dirty(true)
				_sync_live_design_to_princess(true)
				_populate_left_panel()
			)
			wv_grid.add_child(wb_p)

		# Custom PNG Upload Card
		var up_card: PanelContainer = PanelContainer.new()
		up_card.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_BG, RoyalAtelierThemeBuilder.GLASS_CARD_BORDER, 1, 8, 10.0, 8.0))
		_content_vb.add_child(up_card)
		var uvb: VBoxContainer = VBoxContainer.new()
		uvb.add_theme_constant_override("separation", 5)
		up_card.add_child(uvb)
		var uhb: HBoxContainer = HBoxContainer.new()
		uhb.add_theme_constant_override("separation", 6)
		uvb.add_child(uhb)
		var up_btn: Button = Button.new()
		up_btn.text = "Upload Pattern / Texture (PNG)..." if _design.uploaded_tex_path.is_empty() else ("Loaded: %s" % _design.uploaded_tex_path.get_file())
		up_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		up_btn.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(up_btn, not _design.uploaded_tex_path.is_empty(), _font_sans, 11)
		up_btn.pressed.connect(func() -> void:
			_file_dialog_for_sticker = false
			_file_dialog.popup_centered()
		)
		uhb.add_child(up_btn)
		if not _design.uploaded_tex_path.is_empty():
			var clr_b: Button = Button.new()
			clr_b.text = "Clear"
			clr_b.custom_minimum_size = Vector2(54, 28)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(clr_b, false, _font_sans, 11)
			clr_b.pressed.connect(func() -> void:
				_design.uploaded_tex_path = ""
				_mark_dirty(true)
				_sync_live_design_to_princess(false)
				_populate_left_panel()
			)
			uhb.add_child(clr_b)

		var mask_cb: CheckBox = CheckBox.new()
		mask_cb.text = "Map Uploaded Image as 3-Channel Dyeable Mask"
		mask_cb.button_pressed = _design.uploaded_as_dye_mask
		if _font_sans != null:
			mask_cb.add_theme_font_override("font", _font_sans)
		mask_cb.add_theme_font_size_override("font_size", 11)
		mask_cb.toggled.connect(func(on: bool) -> void:
			_design.uploaded_as_dye_mask = on
			_mark_dirty(true)
			_sync_live_design_to_princess(false)
		)
		uvb.add_child(mask_cb)
		_add_bound_slider(uvb, "Pattern UV Tiling", 0.25, 4.0, 0.05, _design.uploaded_uv_scale.x, func(v: float) -> void:
			_design.uploaded_uv_scale = Vector2(v, v)
			_mark_dirty(true)
			_sync_live_design_to_princess(false)
		)

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_build_3channel_palette_section()


func _build_3channel_palette_section() -> void:
	if _design == null or _design.palette.size() < 3:
		return
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("3-Channel Piece Colors", _font_sans))
	var ch_hb: HBoxContainer = HBoxContainer.new()
	ch_hb.add_theme_constant_override("separation", 6)
	_content_vb.add_child(ch_hb)
	var ch_names: PackedStringArray = ["Primary", "Secondary", "Trim & Piping"]
	for ci: int in range(3):
		var cap_c: int = ci
		var cb: Button = Button.new()
		cb.text = ch_names[ci]
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(cb, _active_color_channel == ci, _font_sans, 11)
		cb.pressed.connect(func() -> void:
			_active_color_channel = cap_c
			_populate_left_panel()
		)
		ch_hb.add_child(cb)

	var flow: HFlowContainer = HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 7)
	flow.add_theme_constant_override("v_separation", 7)
	_content_vb.add_child(flow)
	var cur_c: Color = _design.palette[_active_color_channel]
	for sw_c: Color in DYE_SWATCHES:
		var cap_sw: Color = sw_c
		var is_sel: bool = absf(cur_c.r - sw_c.r) < 0.03 and absf(cur_c.g - sw_c.g) < 0.03 and absf(cur_c.b - sw_c.b) < 0.03
		var on_sw: Callable = func() -> void:
			_push_design_undo()
			_design.palette[_active_color_channel] = cap_sw
			_mark_dirty(true)
			_sync_live_design_to_princess(false)
			if _uv_canvas != null:
				_uv_canvas.queue_redraw()
			_populate_left_panel()
		flow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(cap_sw, cap_sw, false, is_sel, "Dye Swatch", on_sw, 28))

	var on_custom_c: Callable = func(nc: Color) -> void:
		_design.palette[_active_color_channel] = nc
		_mark_dirty(true)
		_sync_live_design_to_princess(false)
		if _uv_canvas != null:
			_uv_canvas.queue_redraw()
	var cdot: Dictionary = RoyalAtelierThemeBuilder.make_custom_color_dot(cur_c, "Custom Channel Color", on_custom_c, 28)
	flow.add_child(cdot["wrap"] as Control)


func _build_mode_paint_and_cutouts() -> void:
	if _design == null or _baker == null:
		return

	var hdr_hb: HBoxContainer = HBoxContainer.new()
	_content_vb.add_child(hdr_hb)
	var hl: Label = Label.new()
	hl.text = "Atelier Tools (Paint on 3D or 2D Canvas)"
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(hl, 12, RoyalAtelierThemeBuilder.GLASS_SEC_LABEL)
	hdr_hb.add_child(hl)

	var mir_cb: CheckBox = CheckBox.new()
	mir_cb.text = "X-Mirror"
	mir_cb.button_pressed = _mirror_x
	if _font_sans != null:
		mir_cb.add_theme_font_override("font", _font_sans)
	mir_cb.add_theme_font_size_override("font_size", 11)
	mir_cb.toggled.connect(func(on: bool) -> void: _mirror_x = on)
	hdr_hb.add_child(mir_cb)

	var tool_grid: GridContainer = GridContainer.new()
	tool_grid.columns = 3
	tool_grid.add_theme_constant_override("h_separation", 5)
	tool_grid.add_theme_constant_override("v_separation", 5)
	_content_vb.add_child(tool_grid)
	var tool_names: PackedStringArray = [
		"Paint Brush",
		"Gold Trim Brush",
		"Heraldic Stamp",
		"Alpha-Scissors",
		"Restore Fabric",
		"Add Ombre Wash",
	]
	for ti: int in range(tool_names.size()):
		var cap_ti: int = ti
		var tb: Button = Button.new()
		tb.text = tool_names[ti]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 32)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(tb, _active_tool == ti, _font_sans, 11)
		tb.pressed.connect(func() -> void:
			if cap_ti == 5:
				_baker.add_gradient_or_fill_layer(true, _brush_color, Color(_brush_color.r * 0.2, _brush_color.g * 0.1, _brush_color.b * 0.25, 0.0), _brush_opacity)
				_mark_dirty(true)
				_populate_left_panel()
			else:
				_active_tool = cap_ti
				_populate_left_panel()
		)
		tool_grid.add_child(tb)

	_add_bound_slider(_content_vb, "Brush / Stamp Size", 0.008, 0.16, 0.002, _brush_radius_uv, func(v: float) -> void: _brush_radius_uv = v)
	_add_bound_slider(_content_vb, "Opacity", 0.10, 1.0, 0.02, _brush_opacity, func(v: float) -> void: _brush_opacity = v)
	if _active_tool == 2:
		_add_bound_slider(_content_vb, "Stamp Rotation (deg)", -180.0, 180.0, 5.0, _stamp_rot_deg, func(v: float) -> void: _stamp_rot_deg = v)

	# Stamp Presets + Sticker PNG Upload
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Heraldic & Couture Stamps", _font_sans))
	var st_grid: GridContainer = GridContainer.new()
	st_grid.columns = 4
	st_grid.add_theme_constant_override("h_separation", 4)
	st_grid.add_theme_constant_override("v_separation", 4)
	_content_vb.add_child(st_grid)
	for sp: Dictionary in CoutureLayerBaker.STAMP_PRESETS:
		var sid: String = String(sp["id"])
		var sb_p: Button = Button.new()
		sb_p.text = String(sp["label"])
		sb_p.clip_text = true
		sb_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb_p.custom_minimum_size = Vector2(0, 27)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(sb_p, _active_stamp_id == sid and _custom_sticker_path.is_empty(), _font_sans, 10)
		sb_p.pressed.connect(func() -> void:
			_active_tool = 2
			_active_stamp_id = sid
			_custom_sticker_path = ""
			_populate_left_panel()
		)
		st_grid.add_child(sb_p)

	var up_st_btn: Button = Button.new()
	up_st_btn.text = "Upload Custom Sticker PNG..." if _custom_sticker_path.is_empty() else ("Sticker: %s" % _custom_sticker_path.get_file())
	up_st_btn.custom_minimum_size = Vector2(0, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(up_st_btn, not _custom_sticker_path.is_empty(), _font_sans, 11)
	up_st_btn.pressed.connect(func() -> void:
		_file_dialog_for_sticker = true
		_file_dialog.popup_centered()
	)
	_content_vb.add_child(up_st_btn)

	# 1-Click Alpha-Scissors Shape Cutters & Auto-Border Piping
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Quick Alpha-Scissors Cutters & Auto-Border Binding", _font_sans))
	var cut_row: HBoxContainer = HBoxContainer.new()
	cut_row.add_theme_constant_override("separation", 4)
	_content_vb.add_child(cut_row)
	var inv_v_cut: bool = (not _design.is_skin_conformal) and (not GarmentData.is_socket_slot(_design.slot))
	for qc: Array in [["Scallop Midi", "scallop_hem", 0.64], ["Sweetheart", "sweetheart", 0.22], ["Keyhole", "keyhole", 0.08], ["Twin Slits", "side_slits", 0.44]]:
		var q_lbl: String = String(qc[0])
		var q_id: String = String(qc[1])
		var q_v: float = float(qc[2])
		var qcb: Button = Button.new()
		qcb.text = q_lbl
		qcb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qcb.custom_minimum_size = Vector2(0, 27)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(qcb, false, _font_sans, 10)
		qcb.pressed.connect(func() -> void:
			_baker.add_parametric_cutter_layer(q_id, q_v, inv_v_cut)
			_mark_dirty(true)
			_populate_left_panel()
		)
		cut_row.add_child(qcb)

	var bord_row: HBoxContainer = HBoxContainer.new()
	bord_row.add_theme_constant_override("separation", 4)
	_content_vb.add_child(bord_row)
	var b_modes: PackedStringArray = ["No Border", "Gold Piping", "Scallop Lace", "Seam Stitch"]
	for bmi: int in range(b_modes.size()):
		var cap_bm: int = bmi
		var bmb: Button = Button.new()
		bmb.text = b_modes[bmi]
		bmb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bmb.custom_minimum_size = Vector2(0, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(bmb, _baker.auto_border_mode == bmi, _font_sans, 10)
		bmb.pressed.connect(func() -> void:
			_baker.set_auto_border_settings(cap_bm, _baker.auto_border_px)
			_mark_dirty(true)
			_populate_left_panel()
		)
		bord_row.add_child(bmb)

	# Brush Dye Palette
	var bflow: HFlowContainer = HFlowContainer.new()
	bflow.add_theme_constant_override("h_separation", 7)
	bflow.add_theme_constant_override("v_separation", 7)
	_content_vb.add_child(bflow)
	for bc: Color in DYE_SWATCHES:
		var cap_bc: Color = bc
		var sel_b: bool = absf(_brush_color.r - bc.r) < 0.03 and absf(_brush_color.g - bc.g) < 0.03 and absf(_brush_color.b - bc.b) < 0.03
		var on_bc: Callable = func() -> void:
			_brush_color = cap_bc
			_populate_left_panel()
		bflow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(cap_bc, cap_bc, false, sel_b, "Brush Color", on_bc, 26))
	var c_bdot: Dictionary = RoyalAtelierThemeBuilder.make_custom_color_dot(_brush_color, "Custom Brush Color", func(c: Color) -> void: _brush_color = c, 26)
	bflow.add_child(c_bdot["wrap"] as Control)

	# Non-Destructive Layer Stack
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	var lhdr: HBoxContainer = HBoxContainer.new()
	_content_vb.add_child(lhdr)
	var llbl: Label = Label.new()
	llbl.text = "Layer Stack (%d)" % _baker.layers.size()
	llbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(llbl, 12, RoyalAtelierThemeBuilder.GLASS_SEC_LABEL)
	lhdr.add_child(llbl)
	if not _baker.layers.is_empty():
		var clr_all: Button = Button.new()
		clr_all.text = "Clear All"
		clr_all.custom_minimum_size = Vector2(0, 24)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(clr_all, false, _font_sans, 10, true)
		clr_all.pressed.connect(func() -> void:
			_baker.clear_all_layers(true)
			_mark_dirty(true)
			_populate_left_panel()
		)
		lhdr.add_child(clr_all)

	if _baker.layers.is_empty():
		var el: Label = Label.new()
		el.text = "No paint or cutout layers yet — paint on the 3D Princess or 2D Canvas!"
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_apply_sans(el, 11, COL_MUTED_TEXT)
		_content_vb.add_child(el)
	else:
		for li: int in range(_baker.layers.size() - 1, -1, -1):
			var cap_li: int = li
			var ld: Dictionary = _baker.layers[li]
			var is_vis: bool = bool(ld.get("visible", true))
			var lcard: PanelContainer = PanelContainer.new()
			lcard.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_BG, RoyalAtelierThemeBuilder.GLASS_CARD_BORDER, 1, 7, 8.0, 5.0))
			_content_vb.add_child(lcard)
			var lrow: HBoxContainer = HBoxContainer.new()
			lrow.add_theme_constant_override("separation", 6)
			lcard.add_child(lrow)

			var vis_b: Button = Button.new()
			vis_b.text = "ON" if is_vis else "OFF"
			vis_b.custom_minimum_size = Vector2(40, 24)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(vis_b, is_vis, _font_sans, 10)
			vis_b.pressed.connect(func() -> void:
				_baker.toggle_layer_visible(cap_li)
				_mark_dirty(true)
				_populate_left_panel()
			)
			lrow.add_child(vis_b)

			var n_lbl: Label = Label.new()
			n_lbl.text = "%d. %s" % [li + 1, String(ld.get("name", "Layer"))]
			n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			n_lbl.clip_text = true
			_apply_sans(n_lbl, 11, COL_IVORY_TEXT if is_vis else COL_LOCKED_TEXT)
			lrow.add_child(n_lbl)

			var del_b: Button = Button.new()
			del_b.text = "×"
			del_b.custom_minimum_size = Vector2(26, 24)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(del_b, false, _font_sans, 12)
			del_b.pressed.connect(func() -> void:
				_baker.remove_layer(cap_li)
				_mark_dirty(true)
				_populate_left_panel()
			)
			lrow.add_child(del_b)


func _build_mode_inspect_and_audit() -> void:
	var wdb: Node = get_node_or_null("/root/WardrobeDB")

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Select Wardrobe Slot to Audit (107 Garments + 16 Lingerie)", _font_sans))
	var slot_flow: HFlowContainer = HFlowContainer.new()
	slot_flow.add_theme_constant_override("h_separation", 4)
	slot_flow.add_theme_constant_override("v_separation", 4)
	_content_vb.add_child(slot_flow)

	var sl_names: Array[String] = ["Base Lingerie"]
	for sk: String in GarmentData.SLOT_KEYS:
		sl_names.append(sk.capitalize().replace("_", " "))
	for si: int in range(sl_names.size()):
		var cap_si: int = si
		var sb: Button = Button.new()
		sb.text = sl_names[si]
		sb.custom_minimum_size = Vector2(0, 25)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(sb, _audit_slot_idx == si, _font_sans, 10)
		sb.pressed.connect(func() -> void:
			_audit_slot_idx = cap_si
			if cap_si == 0:
				audit_lingerie_style(false, _audit_lingerie_idx)
			elif wdb != null:
				var sl_e: GarmentData.GarmentSlot = (cap_si - 1) as GarmentData.GarmentSlot
				var items_a: Array[GarmentData] = wdb.call("get_garments_by_slot", sl_e, true) as Array[GarmentData]
				if not items_a.is_empty():
					load_existing_item_for_audit(items_a[0].id)
		)
		slot_flow.add_child(sb)

	# Item Grid in Active Slot
	var item_grid: GridContainer = GridContainer.new()
	item_grid.columns = 2
	item_grid.add_theme_constant_override("h_separation", 5)
	item_grid.add_theme_constant_override("v_separation", 5)
	_content_vb.add_child(item_grid)

	if _audit_slot_idx == 0:
		for li: int in range(8):
			var cap_l: int = li
			var lb: Button = Button.new()
			lb.text = "Lingerie Set #%d" % (li + 1)
			lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lb.custom_minimum_size = Vector2(0, 28)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(lb, _audit_lingerie_idx == li, _font_sans, 11)
			lb.pressed.connect(func() -> void: audit_lingerie_style(false, cap_l))
			item_grid.add_child(lb)
	elif wdb != null:
		var sl_e2: GarmentData.GarmentSlot = (_audit_slot_idx - 1) as GarmentData.GarmentSlot
		var items_s: Array[GarmentData] = wdb.call("get_garments_by_slot", sl_e2, true) as Array[GarmentData]
		for gd_i: GarmentData in items_s:
			var gid: StringName = gd_i.id
			var ib: Button = Button.new()
			ib.text = gd_i.display_name
			ib.clip_text = true
			ib.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ib.custom_minimum_size = Vector2(0, 28)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(ib, _audit_item_id == gid, _font_sans, 11)
			ib.pressed.connect(func() -> void: load_existing_item_for_audit(gid))
			item_grid.add_child(ib)

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("3D Diagnostic Shader Overlay", _font_sans))
	var vgrid: GridContainer = GridContainer.new()
	vgrid.columns = 2
	vgrid.add_theme_constant_override("h_separation", 5)
	vgrid.add_theme_constant_override("v_separation", 5)
	_content_vb.add_child(vgrid)
	for am: Dictionary in AUDIT_MODES:
		var midx: int = int(am["idx"])
		var mb_a: Button = Button.new()
		mb_a.text = String(am["label"])
		mb_a.clip_text = true
		mb_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb_a.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(mb_a, _audit_vis_mode == midx, _font_sans, 10)
		mb_a.pressed.connect(func() -> void: set_audit_visualization_mode(midx))
		vgrid.add_child(mb_a)

	# Automated Quality Audit Scorecard
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	var verd: String = str(_last_audit_report.get("verdict", "PASS"))
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Automated Quality Scorecard", _font_sans, "VERDICT: %s" % verd))

	var sc_card: PanelContainer = PanelContainer.new()
	sc_card.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_BG, RoyalAtelierThemeBuilder.GLASS_CARD_BORDER, 1, 8, 10.0, 8.0))
	_content_vb.add_child(sc_card)
	var sc_vb: VBoxContainer = VBoxContainer.new()
	sc_vb.add_theme_constant_override("separation", 4)
	sc_card.add_child(sc_vb)

	var rows: Array[Array] = [
		["Item ID", str(_last_audit_report.get("item_id", "-"))],
		["Atlas & Format", str(_last_audit_report.get("atlas_res", "2048x2048 Linear"))],
		["Mean Texel Density", "%.1f px/cm  (Stretch: %.1f%%)" % [float(_last_audit_report.get("mean_px_per_cm", 0.0)), float(_last_audit_report.get("mean_stretch_pct", 0.0))]],
		["Geometry Budget", "%d / %d tris  (%d surf)" % [int(_last_audit_report.get("tri_count", 0)), int(_last_audit_report.get("tri_budget", 0)), int(_last_audit_report.get("surfaces", 0))]],
		["UV2 Dye Balance", "P %.0f%%  •  S %.0f%%  •  T %.0f%%" % [float(_last_audit_report.get("primary_pct", 100.0)), float(_last_audit_report.get("secondary_pct", 0.0)), float(_last_audit_report.get("trim_pct", 0.0))]],
		["Culled Body Zones", str(_last_audit_report.get("hidden_zones_text", "None"))],
	]
	for r_pair: Array in rows:
		var rhb: HBoxContainer = HBoxContainer.new()
		sc_vb.add_child(rhb)
		var l_k: Label = Label.new()
		l_k.text = String(r_pair[0])
		l_k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_apply_sans(l_k, 11, COL_MUTED_TEXT)
		rhb.add_child(l_k)
		var l_v: Label = Label.new()
		l_v.text = String(r_pair[1])
		_apply_sans(l_v, 11, COL_GOLD_TEXT)
		rhb.add_child(l_v)

	var fork_btn: Button = Button.new()
	fork_btn.text = "Clone Audited Item into Couturier Editor →"
	fork_btn.custom_minimum_size = Vector2(0, 34)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(fork_btn, true, _font_sans, 12)
	fork_btn.pressed.connect(func() -> void:
		if _audit_slot_idx == 0:
			start_new_lingerie_design(false, _audit_lingerie_idx, "Custom Lace Set #%d" % (_audit_lingerie_idx + 1))
		else:
			start_new_design_from_archetype(_audit_item_id)
		select_mode_tab(0)
	)
	_content_vb.add_child(fork_btn)


# =============================================================================
# Helpers, Undo, Camera Framing & Card Thumbnail Baker
# =============================================================================
func _add_bound_slider(parent: VBoxContainer, label_txt: String, min_v: float, max_v: float, step_v: float, cur_v: float, on_chg: Callable) -> void:
	var hb: HBoxContainer = HBoxContainer.new()
	parent.add_child(hb)
	var l1: Label = Label.new()
	l1.text = label_txt
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(l1, 11, COL_IVORY_TEXT)
	hb.add_child(l1)
	var l2: Label = Label.new()
	l2.text = "%.2f" % cur_v
	_apply_sans(l2, 11, COL_GOLD_TEXT)
	hb.add_child(l2)

	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = cur_v
	RoyalAtelierThemeBuilder.style_glass_slider(sl)
	sl.value_changed.connect(func(nv: float) -> void:
		if _suppress_ui:
			return
		l2.text = "%.2f" % nv
		on_chg.call(nv)
	)
	parent.add_child(sl)


func _push_design_undo() -> void:
	if _design == null:
		return
	_design_undo_stack.append(_design.to_dict())
	while _design_undo_stack.size() > MAX_DESIGN_UNDO:
		_design_undo_stack.remove_at(0)
	_refresh_footer_buttons()


func undo_last_action() -> void:
	if _active_mode == 1 and _baker != null and _baker.can_undo():
		_baker.undo_step()
		_populate_left_panel()
		_refresh_footer_buttons()
		_show_toast("Undid paint / cutout step")
		return
	if not _design_undo_stack.is_empty():
		var prev_d: Dictionary = _design_undo_stack.pop_back()
		_design = CustomGarmentDesign.from_dict(prev_d)
		_sync_live_design_to_princess(true)
		_populate_left_panel()
		_refresh_footer_buttons()
		_show_toast("Undid design change")


func _mark_dirty(d: bool) -> void:
	_is_dirty = d
	_refresh_footer_buttons()


func _refresh_footer_buttons() -> void:
	if _undo_btn != null:
		var has_u: bool = (not _design_undo_stack.is_empty()) or (_baker != null and _baker.can_undo())
		_undo_btn.disabled = not has_u
		_undo_btn.modulate.a = 1.0 if has_u else 0.48
	if _save_btn != null:
		_save_btn.text = "Bake & Save to Wardrobe •" if _is_dirty else "Bake & Save to Wardrobe"


func set_camera_preset(preset: String) -> void:
	_active_cam_preset = preset
	match preset:
		"upper":
			_focus_y_target = 1.24
			_cam_dist_target = 2.05
			_turntable_yaw_target = 186.0
		"lower":
			_focus_y_target = 0.68
			_cam_dist_target = 2.55
			_turntable_yaw_target = 186.0
		"back":
			_focus_y_target = 0.94
			_cam_dist_target = 3.45
			_turntable_yaw_target = 6.0
		_:
			_active_cam_preset = "full"
			_focus_y_target = 0.92
			_cam_dist_target = 3.65
			_turntable_yaw_target = 186.0
	for k: Variant in _cam_preset_btns.keys():
		var ks: String = String(k)
		var cb: Button = _cam_preset_btns[ks] as Button
		if is_instance_valid(cb):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(cb, ks == _active_cam_preset, _font_sans, 12, ks != _active_cam_preset)
	_update_h_offset()


func _auto_camera_for_slot(s: GarmentData.GarmentSlot) -> void:
	match s:
		GarmentData.GarmentSlot.INNER_TOP, GarmentData.GarmentSlot.MID_TOP, GarmentData.GarmentSlot.HAT, GarmentData.GarmentSlot.CROWN, GarmentData.GarmentSlot.EYEWEAR, GarmentData.GarmentSlot.EARRINGS:
			set_camera_preset("upper")
		GarmentData.GarmentSlot.BOTTOM, GarmentData.GarmentSlot.LEGWEAR, GarmentData.GarmentSlot.SHOES:
			set_camera_preset("lower")
		_:
			set_camera_preset("full")


func _sync_cat_idx_for_slot(s: GarmentData.GarmentSlot) -> void:
	match s:
		GarmentData.GarmentSlot.BOTTOM:
			_active_cat_idx = 1
		GarmentData.GarmentSlot.INNER_TOP, GarmentData.GarmentSlot.MID_TOP:
			_active_cat_idx = 2
		GarmentData.GarmentSlot.OUTER_COAT:
			_active_cat_idx = 3
		_:
			_active_cat_idx = 4


func snap_camera_immediate() -> void:
	_cam_dist = _cam_dist_target
	_focus_y = _focus_y_target
	_turntable_yaw_deg = _turntable_yaw_target
	if _stage_anchor != null:
		_stage_anchor.rotation_degrees.y = _turntable_yaw_deg
	_update_h_offset()
	if _camera != null:
		_camera.h_offset = _h_offset_target
	_apply_camera_transform()


func _update_h_offset() -> void:
	if _camera == null:
		return
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = vp_sz.x / maxf(1.0, vp_sz.y)
	var half_h: float = _cam_dist_target * tan(deg_to_rad(_camera.fov * 0.5))
	var half_w: float = half_h * aspect
	if _ui_hidden:
		_h_offset_target = 0.0
	elif _studio_open or _show_uv_dock:
		# Center Princess optically between Left 33.5% panel and Right 24% UV/Studio dock (~55% X)!
		_h_offset_target = -half_w * 0.11
	else:
		_h_offset_target = -half_w * 0.33
	if _nameplate_panel != null:
		var cx: float = 0.555 if (_studio_open or _show_uv_dock) else 0.667
		_nameplate_panel.anchor_left = cx
		_nameplate_panel.anchor_right = cx
	if _toast_panel != null:
		var cxt: float = 0.555 if (_studio_open or _show_uv_dock) else 0.667
		_toast_panel.anchor_left = cxt
		_toast_panel.anchor_right = cxt


func _apply_camera_transform() -> void:
	if _camera == null:
		return
	var target: Vector3 = Vector3(0.0, _focus_y, 0.0)
	var cam_pos: Vector3 = Vector3(0.0, _focus_y + 0.14, _cam_dist)
	_camera.global_position = cam_pos
	_camera.look_at(target, Vector3.UP)
	if _stage_backdrop != null:
		_stage_backdrop.update_camera_framing(_camera, _cam_dist, _focus_y, _turntable_yaw_deg)


func _apply_atmosphere(preset_id: String) -> void:
	_atmo_preset_id = preset_id
	var pr: Dictionary = _stage_backdrop.apply_world(preset_id, _world_env, _key_light, _rim_light, princess) if _stage_backdrop != null else {}
	if _key_light != null and princess != null:
		princess.set_sun_direction(-_key_light.global_transform.basis.z)
	if _mood_dropdown_btn != null and pr.has("short_label"):
		_mood_dropdown_btn.text = "%s ▾" % String(pr["short_label"])


func _apply_wind_to_princess() -> void:
	if princess != null:
		princess.set_wind_vector(_wind_strength_mps, _wind_horiz_deg, _wind_vert_deg)


func _capture_or_build_card_image() -> Image:
	var vp: Viewport = get_viewport()
	var is_dummy: bool = (
		DisplayServer.get_name() == "headless"
		or RenderingServer.get_current_rendering_driver_name().to_lower().contains("dummy")
	)
	if not is_dummy and vp != null and vp.get_texture() != null:
		var full_im: Image = vp.get_texture().get_image()
		if full_im != null and not full_im.is_empty():
			full_im.convert(Image.FORMAT_RGBA8)
			var fw: int = full_im.get_width()
			var fh: int = full_im.get_height()
			var box_sz: int = mini(fh - 120, int(float(fw) * 0.34))
			if box_sz > 64:
				var cx: int = clampi(int(float(fw) * (0.555 if (_show_uv_dock or _studio_open) else 0.667)) - box_sz / 2, 0, fw - box_sz)
				var cy: int = clampi(64, 0, fh - box_sz)
				var crop: Image = Image.create(box_sz, box_sz, false, Image.FORMAT_RGBA8)
				crop.blit_rect(full_im, Rect2i(cx, cy, box_sz, box_sz), Vector2i.ZERO)
				crop.resize(256, 256, Image.INTERPOLATE_LANCZOS)
				return crop

	# Headless deterministic 256x256 portrait badge fallback
	var badge: Image = Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var c0: Color = _design.palette[0] if (_design != null and _design.palette.size() > 0) else Color(0.74, 0.14, 0.26, 1.0)
	var c2: Color = _design.palette[2] if (_design != null and _design.palette.size() > 2) else Color(0.95, 0.80, 0.36, 1.0)
	badge.fill(Color(0.13, 0.09, 0.17, 1.0))
	for y: int in range(36, 220):
		for x: int in range(56, 200):
			var edge: bool = (x < 62 or x > 193 or y < 42 or y > 213)
			badge.set_pixel(x, y, c2 if edge else c0)
	return badge


func _on_file_dialog_selected(path: String) -> void:
	if _file_dialog_for_sticker:
		_custom_sticker_path = path
		_active_tool = 2
		_populate_left_panel()
		_show_toast("Selected custom sticker: %s" % path.get_file())
	else:
		apply_uploaded_texture(path, _design.uploaded_as_dye_mask if _design != null else false, _design.uploaded_uv_scale if _design != null else Vector2.ONE)


func _set_studio_open(open: bool) -> void:
	_studio_open = open
	if _studio_open and _uv_dock_panel != null:
		_uv_dock_panel.visible = false
	elif _uv_dock_panel != null:
		_uv_dock_panel.visible = _show_uv_dock
	if _studio_drawer != null:
		_studio_drawer.visible = _studio_open
	if _studio_btn != null:
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_studio_btn, _studio_open, _font_sans, 12, not _studio_open)
	_update_h_offset()


func _set_ui_hidden(hidden: bool) -> void:
	_ui_hidden = hidden
	if _top_nav_bar != null:
		_top_nav_bar.visible = not hidden
	if _left_panel != null:
		_left_panel.visible = not hidden
	if _stage_bar_panel != null:
		_stage_bar_panel.visible = not hidden
	if _uv_dock_panel != null:
		_uv_dock_panel.visible = (not hidden) and _show_uv_dock and (not _studio_open)
	if _studio_drawer != null:
		_studio_drawer.visible = (not hidden) and _studio_open
	if _nameplate_panel != null:
		_nameplate_panel.visible = not hidden
	if _unhide_btn != null:
		_unhide_btn.visible = hidden
	_update_h_offset()


func _request_leave_to(scene_path: String) -> void:
	_restore_from_audit_materials()
	if _is_dirty and _unsaved_modal != null:
		_pending_leave_scene = scene_path
		_unsaved_modal.visible = true
		return
	get_tree().change_scene_to_file(scene_path)


func _update_nameplate_text(title_str: String, sub_str: String) -> void:
	if _nameplate_title != null:
		_nameplate_title.text = title_str
	if _nameplate_sub != null:
		_nameplate_sub.text = sub_str


func _update_nameplate_for_audit(title_str: String, slot_str: String) -> void:
	_update_nameplate_text(title_str, "Texture & UV Quality Audit  •  %s" % slot_str)


func _show_toast(msg: String) -> void:
	if _toast_label == null or _toast_panel == null:
		return
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_panel.modulate.a = 1.0
	_toast_timer = 3.2


func _make_v_divider() -> ColorRect:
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


func _apply_sans(lbl: Label, sz: int, col: Color) -> void:
	if _font_sans != null:
		lbl.add_theme_font_override("font", _font_sans)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
