class_name CastleScreen
extends Node3D

## Interactive 3D Cottage Castle hub screen with toon shading, live princess mounts,
## changeable persisted lighting presets, clickable 3D places with smooth camera glides,
## full keyboard/gamepad navigation, and Refined Royal Glass overlays.

const COTTAGE_GLB_PATH: String = "res://assets/castles/cottage/castle_cottage.glb"
const MOUNT_CHAR_SCENE_PATH: String = "res://scenes/entities/mount_character.tscn"
const FARM_ANIMAL_SCENE_PATH: String = "res://scenes/entities/farm_animal.tscn"
const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
const CASTLE_SCREEN_SCENE: String = "res://scenes/ui/castle_screen.tscn"
const CHARACTER_CREATOR_SCENE: String = "res://scenes/ui/character_creator.tscn"
const MOUNTS_CONFIGURATOR_SCENE: String = "res://scenes/ui/mounts_configurator.tscn"
const PRINCES_AND_CRAFTS_SCENE: String = "res://scenes/ui/princes_and_crafts.tscn"
const ROYAL_PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"
const UI_ART_DIR: String = "res://scenes/ui/art"
const FONT_SERIF_PATH: String = "res://scenes/ui/fonts/Cinzel-Bold.ttf"
const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"

const COL_GOLD_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD
const COL_IVORY_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN
const COL_MUTED_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED
const COL_TEXT_SHADOW: Color = Color(0.06, 0.02, 0.05, 0.82)

const PICK_COLLISION_LAYER: int = 1 << 10
const GLIDE_TO_PLACE_SEC: float = 0.65
const GLIDE_TO_MAIN_SEC: float = 0.55
const TOAST_DURATION_SEC: float = 3.2

enum NavState {
	OVERVIEW = 0,
	GLIDING_TO_PLACE = 1,
	AT_PLACE = 2,
	GLIDING_TO_MAIN = 3,
}

# Ordered naturally left-to-right across the overview diorama for intuitive Left/Right stepping
const PLACE_DEFS: Array[Dictionary] = [
	{"id": "place_eyrie", "cam": "camera_eyrie", "title": "Eyrie", "subtitle": "Flying Mounts • Royal Stables", "action": "mounts_sky", "label_lift": 2.45},
	{"id": "plot_2", "cam": "camera_plot_2", "title": "Building Plot 2", "subtitle": "Empty Craft Plot • Coming later", "action": "plot", "label_lift": 0.95},
	{"id": "plot_1", "cam": "camera_plot_1", "title": "Building Plot 1", "subtitle": "Empty Craft Plot • Coming later", "action": "plot", "label_lift": 0.95},
	{"id": "place_gate", "cam": "camera_gate", "title": "Castle Gate", "subtitle": "Solo Race, Tailor Race & Proving Grounds", "action": "gate", "label_lift": 1.35},
	{"id": "place_courtyard", "cam": "camera_courtyard", "title": "Courtyard", "subtitle": "Princes & Crafts", "action": "courtyard", "label_lift": 1.15},
	{"id": "place_mirror", "cam": "camera_mirror", "title": "Mirror", "subtitle": "Her Looks • Royal Persona", "action": "mirror", "label_lift": 1.25},
	{"id": "place_wardrobe", "cam": "camera_wardrobe", "title": "Wardrobe Tower", "subtitle": "Outfits & Accessories • Wardrobe", "action": "wardrobe", "label_lift": 1.55},
	{"id": "plot_3", "cam": "camera_plot_3", "title": "Building Plot 3", "subtitle": "Empty Craft Plot • Coming later", "action": "plot", "label_lift": 0.95},
	{"id": "plot_4", "cam": "camera_plot_4", "title": "Building Plot 4", "subtitle": "Empty Craft Plot • Coming later", "action": "plot", "label_lift": 0.95},
	{"id": "place_stables", "cam": "camera_stables", "title": "Stables", "subtitle": "Ground Mounts • Royal Stables", "action": "mounts_ground", "label_lift": 1.55},
]

@onready var _world_env: WorldEnvironment = %WorldEnvironment
@onready var _key_light: DirectionalLight3D = %KeyLight
@onready var _camera: Camera3D = %Camera3D
@onready var _cottage_holder: Node3D = %CottageHolder
@onready var _glow_lights_holder: Node3D = %GlowLightsHolder
@onready var _root_control: Control = %RootControl

# Test seam for headless verification (avoids leaving scene tree during activation tests)
var suppress_scene_transitions: bool = false
var last_transition_target: String = ""
var last_transition_detail: Dictionary = {}

var _lighting: CastleLightingController = CastleLightingController.new()
var _painted_landscape: CastlePaintedLandscape = null
var _cottage_root: Node3D = null
var _place_nodes: Dictionary = {} # place_id -> Node3D
var _place_aabbs: Dictionary = {} # place_id -> AABB (world space)
var _place_label_points: Dictionary = {} # place_id -> Vector3 (world space)
var _place_hover_weights: Dictionary = {} # place_id -> float
var _camera_anchors: Dictionary = {} # camera_name -> {"node": Node3D, "fov": float}
var _pick_bodies: Array[StaticBody3D] = []

var _spot_ground_mount: Node3D = null
var _spot_flying_mount: Node3D = null
var _ground_mount: Node3D = null
var _flying_mount: Node3D = null
var _farm_animals_holder: Node3D = null
var _farm_animals: Array[FarmAnimal] = []

var _state: NavState = NavState.OVERVIEW
var _hovered_place_id: String = ""
var _selected_place_idx: int = -1
var _active_place_id: String = ""
var _glide_t: float = 0.0
var _glide_duration: float = GLIDE_TO_PLACE_SEC
var _glide_from_xf: Transform3D = Transform3D.IDENTITY
var _glide_to_xf: Transform3D = Transform3D.IDENTITY
var _glide_from_fov: float = 36.0
var _glide_to_fov: float = 36.0
var _nav_input_source_mouse: bool = true

var _font_serif: Font = null
var _font_sans: Font = null
var _art_cache: Dictionary = {}

var _main_menu_btn: Button = null
var _header_title_lbl: Label = null
var _header_sub_lbl: Label = null
var _lighting_pill_btn: Button = null
var _lighting_popover: PanelContainer = null
var _lighting_popover_btns: Array[Button] = []

var _place_tag_panel: PanelContainer = null
var _place_tag_title: Label = null
var _place_tag_sub: Label = null
var _bottom_hint_panel: PanelContainer = null
var _bottom_hint_lbl: Label = null

var _gate_board_panel: PanelContainer = null
var _gate_btn_solo: Button = null
var _gate_btn_tailor: Button = null
var _gate_btn_proving: Button = null
var _gate_btn_back: Button = null

var _plot_note_panel: PanelContainer = null
var _plot_note_title: Label = null
var _plot_note_body: Label = null
var _plot_note_back_btn: Button = null

var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0
var _is_ready_complete: bool = false
var _is_transitioning: bool = false


func _ready() -> void:
	SoloRace.clear_pending_solo_race_launch()
	CastleNav.clear_return_hub()
	CastleNav.clear_pending_requests()
	TrackKitBuilder.clear_caches()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Reload saved princess & mount profiles from disk so discarded edits from
	# Royal Persona / Wardrobe / Royal Stables never leak into Castle or races.
	var sm_ready: Node = get_node_or_null("/root/SaveManager")
	if sm_ready != null:
		if sm_ready.has_method("load_profile"):
			sm_ready.call("load_profile")
		if sm_ready.has_method("load_mounts_profile"):
			sm_ready.call("load_mounts_profile")

	var loader: RoyalLoadingScreen = RoyalLoadingScreen.get_active(get_tree())
	if loader != null:
		loader.begin_scene_build(self)
		loader.set_stage("Opening My Castle...", 0.25, 0.40)

	_load_fonts()
	_lighting.setup_environment_and_sky(_world_env, _key_light, self)

	if loader != null:
		loader.set_stage("Building countryside cottage...", 0.40, 0.56)
		if loader.should_yield():
			await loader.yield_frame()
	_load_cottage_model()

	if loader != null:
		loader.set_stage("Planting painted meadows & groves...", 0.56, 0.74)
		if loader.should_yield():
			await loader.yield_frame()
	_painted_landscape = CastlePaintedLandscape.new()
	add_child(_painted_landscape)
	_painted_landscape.build_all(_cottage_root)
	_lighting.set_painted_landscape(_painted_landscape)

	if loader != null:
		loader.set_stage("Summoning royal mounts...", 0.74, 0.86)
		if loader.should_yield():
			await loader.yield_frame()
	_spawn_princess_mounts()
	_refresh_mount_pick_boxes()
	_spawn_farm_animals()

	if loader != null:
		loader.set_stage("Preparing castle interface...", 0.86, 0.94)
		if loader.should_yield():
			await loader.yield_frame()
	_build_hud()
	_snap_camera_to_anchor("camera_main")

	var wm: Node = get_node_or_null("/root/WindManager")
	if wm != null and wm.has_method("set_world_wind_preset"):
		wm.call("set_world_wind_preset", 1, true)

	var initial_preset: String = _resolve_initial_lighting_preset()
	apply_lighting_preset(initial_preset, false)

	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_signal("graphics_settings_changed") and not gm.is_connected("graphics_settings_changed", _on_graphics_settings_changed):
		gm.connect("graphics_settings_changed", _on_graphics_settings_changed)

	_is_ready_complete = true
	if loader != null:
		loader.finish_scene_build(false)


func _exit_tree() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.cursor_set_shape(DisplayServer.CURSOR_ARROW)
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_signal("graphics_settings_changed") and gm.is_connected("graphics_settings_changed", _on_graphics_settings_changed):
		gm.disconnect("graphics_settings_changed", _on_graphics_settings_changed)
	var wm: Node = get_node_or_null("/root/WindManager")
	if wm != null and wm.has_method("set_ambient_disabled"):
		wm.call("set_ambient_disabled")
	TrackKitBuilder.clear_caches()


func _process(delta: float) -> void:
	if not _is_ready_complete:
		return

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_panel != null:
			_toast_panel.modulate.a = clampf(_toast_timer / 0.45, 0.0, 1.0)
			if _toast_timer <= 0.0:
				_toast_panel.visible = false

	# Smooth camera glides
	if _state == NavState.GLIDING_TO_PLACE or _state == NavState.GLIDING_TO_MAIN:
		_glide_t = minf(1.0, _glide_t + delta / maxf(0.05, _glide_duration))
		var e: float = _ease_in_out_cubic(_glide_t)
		_apply_interpolated_camera(e)
		if _glide_t >= 1.0:
			if _state == NavState.GLIDING_TO_PLACE:
				_complete_arrival_at_place(_active_place_id)
			else:
				_state = NavState.OVERVIEW
				_active_place_id = ""
				_sync_cursor_shape()
				_update_bottom_hint()

	# Smooth per-place hover highlight glow
	var lit_id: String = _get_highlighted_place_id()
	var step_rate: float = minf(1.0, delta * 12.0)
	for pd: Dictionary in PLACE_DEFS:
		var pid: String = String(pd["id"])
		var target_w: float = 1.0 if pid == lit_id else 0.0
		var cur_w: float = float(_place_hover_weights.get(pid, 0.0))
		var next_w: float = lerpf(cur_w, target_w, step_rate)
		if absf(next_w - target_w) < 0.005:
			next_w = target_w
		if not is_equal_approx(cur_w, next_w):
			_place_hover_weights[pid] = next_w
			_lighting.set_place_hover_weight(pid, next_w)

	_update_place_tag_overlay()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_ready_complete:
		return

	# Escape / Gamepad B / ui_cancel always steps back cleanly
	var is_cancel: bool = event.is_action_pressed("ui_cancel")
	if not is_cancel and event is InputEventKey:
		var ke_c: InputEventKey = event as InputEventKey
		is_cancel = ke_c.pressed and not ke_c.echo and ke_c.keycode == KEY_ESCAPE
	if not is_cancel and event is InputEventJoypadButton:
		var jb_c: InputEventJoypadButton = event as InputEventJoypadButton
		is_cancel = jb_c.pressed and jb_c.button_index == JOY_BUTTON_B
	if is_cancel:
		if _lighting_popover != null and _lighting_popover.visible:
			_close_lighting_popover()
		elif _is_top_bar_focused():
			_release_ui_focus()
		elif _state == NavState.OVERVIEW and _hovered_place_id.is_empty() and event is InputEventJoypadButton:
			_focus_top_bar_button(_main_menu_btn)
		else:
			go_back(false)
		get_viewport().set_input_as_handled()
		return

	# While an overlay board/note or lighting popover is open, let its focused buttons handle accept/arrows
	if _is_any_modal_or_popover_open():
		return

	if event is InputEventMouseMotion and _state == NavState.OVERVIEW:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_nav_input_source_mouse = true
		var hit_id: String = pick_place_at_screen_pos(mm.position)
		if hit_id != _hovered_place_id:
			_hovered_place_id = hit_id
			if not hit_id.is_empty():
				_selected_place_idx = _find_place_index(hit_id)
			_sync_cursor_shape()
			_update_bottom_hint()
		return

	if event is InputEventMouseButton and _state == NavState.OVERVIEW:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var hit_id: String = pick_place_at_screen_pos(mb.position)
			if not hit_id.is_empty():
				_hovered_place_id = hit_id
				_selected_place_idx = _find_place_index(hit_id)
				activate_place(hit_id, false)
				get_viewport().set_input_as_handled()
				return
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			go_back(false)
			get_viewport().set_input_as_handled()
			return

	# Keyboard arrows & Gamepad D-pad / shoulders step through places in OVERVIEW
	if _state == NavState.OVERVIEW:
		var step_dir: int = 0
		if event is InputEventKey:
			var ke: InputEventKey = event as InputEventKey
			if ke.pressed and not ke.echo:
				if ke.keycode == KEY_LEFT:
					step_dir = -1
				elif ke.keycode == KEY_RIGHT:
					step_dir = 1
				elif ke.keycode == KEY_UP:
					_focus_top_bar_button(_main_menu_btn)
					get_viewport().set_input_as_handled()
					return
				elif ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER or ke.keycode == KEY_SPACE:
					if _selected_place_idx >= 0 and _selected_place_idx < PLACE_DEFS.size():
						activate_place(String(PLACE_DEFS[_selected_place_idx]["id"]), false)
						get_viewport().set_input_as_handled()
						return
		elif event is InputEventJoypadButton:
			var jb: InputEventJoypadButton = event as InputEventJoypadButton
			if jb.pressed:
				if jb.button_index == JOY_BUTTON_DPAD_LEFT or jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
					step_dir = -1
				elif jb.button_index == JOY_BUTTON_DPAD_RIGHT or jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
					step_dir = 1
				elif jb.button_index == JOY_BUTTON_Y:
					_on_toggle_lighting_popover()
					get_viewport().set_input_as_handled()
					return
				elif jb.button_index == JOY_BUTTON_DPAD_UP or jb.button_index == JOY_BUTTON_START or jb.button_index == JOY_BUTTON_BACK:
					_focus_top_bar_button(_main_menu_btn)
					get_viewport().set_input_as_handled()
					return
				elif jb.button_index == JOY_BUTTON_A:
					if _selected_place_idx < 0:
						step_place(1)
					else:
						activate_place(String(PLACE_DEFS[_selected_place_idx]["id"]), false)
					get_viewport().set_input_as_handled()
					return
		elif event.is_action_pressed("ui_left"):
			step_dir = -1
		elif event.is_action_pressed("ui_right"):
			step_dir = 1
		elif event.is_action_pressed("ui_up"):
			_focus_top_bar_button(_main_menu_btn)
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("ui_accept"):
			if _selected_place_idx >= 0 and _selected_place_idx < PLACE_DEFS.size():
				activate_place(String(PLACE_DEFS[_selected_place_idx]["id"]), false)
				get_viewport().set_input_as_handled()
				return

		if step_dir != 0:
			_nav_input_source_mouse = false
			step_place(step_dir)
			get_viewport().set_input_as_handled()


# =============================================================================
# Public Query & Control API (also used by headless verification & visual capture)
# =============================================================================
func get_place_ids() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for pd: Dictionary in PLACE_DEFS:
		out.append(String(pd["id"]))
	return out


func get_place_node(place_id: String) -> Node3D:
	return _place_nodes.get(place_id, null) as Node3D


func get_camera_anchor(cam_name: String) -> Node3D:
	var entry: Variant = _camera_anchors.get(cam_name, null)
	if entry is Dictionary:
		return (entry as Dictionary).get("node", null) as Node3D
	return null


func get_ground_mount() -> Node3D:
	return _ground_mount


func get_flying_mount() -> Node3D:
	return _flying_mount


func get_farm_animals() -> Array[FarmAnimal]:
	return _farm_animals


func get_active_lighting_preset_id() -> String:
	return _lighting.active_preset_id


func get_lighting_controller() -> CastleLightingController:
	return _lighting


func get_selected_place_id() -> String:
	if _selected_place_idx >= 0 and _selected_place_idx < PLACE_DEFS.size():
		return String(PLACE_DEFS[_selected_place_idx]["id"])
	return ""


func get_hovered_place_id() -> String:
	return _hovered_place_id


func is_gate_board_open() -> bool:
	return _gate_board_panel != null and _gate_board_panel.visible


func is_plot_note_open() -> bool:
	return _plot_note_panel != null and _plot_note_panel.visible


func get_active_overlay_place_id() -> String:
	return _active_place_id if _state == NavState.AT_PLACE else ""


func step_place(delta_dir: int) -> String:
	if PLACE_DEFS.is_empty():
		return ""
	if _selected_place_idx < 0:
		_selected_place_idx = 0 if delta_dir >= 0 else (PLACE_DEFS.size() - 1)
	else:
		_selected_place_idx = posmod(_selected_place_idx + delta_dir, PLACE_DEFS.size())
	var pid: String = String(PLACE_DEFS[_selected_place_idx]["id"])
	_hovered_place_id = pid
	_update_bottom_hint()
	_update_place_tag_overlay()
	return pid


func set_hovered_place(place_id: String, immediate_glow: bool = false) -> void:
	var clean: String = place_id.strip_edges()
	if clean.is_empty() or _find_place_index(clean) < 0:
		_hovered_place_id = ""
		_selected_place_idx = -1
	else:
		_hovered_place_id = clean
		_selected_place_idx = _find_place_index(clean)
	if immediate_glow:
		for pd: Dictionary in PLACE_DEFS:
			var pid: String = String(pd["id"])
			var w: float = 1.0 if pid == _hovered_place_id else 0.0
			_place_hover_weights[pid] = w
			_lighting.set_place_hover_weight(pid, w)
	_sync_cursor_shape()
	_update_bottom_hint()
	_update_place_tag_overlay()


func activate_place(place_id: String = "", instant_glide: bool = false) -> String:
	if _is_transitioning or _state != NavState.OVERVIEW:
		return ""
	var target_id: String = place_id.strip_edges()
	if target_id.is_empty():
		target_id = get_selected_place_id()
	var idx: int = _find_place_index(target_id)
	if idx < 0:
		return ""
	_close_lighting_popover()
	_hide_place_overlays()
	_selected_place_idx = idx
	_hovered_place_id = target_id
	_active_place_id = target_id

	var def: Dictionary = PLACE_DEFS[idx]
	var cam_name: String = String(def["cam"])
	_start_camera_glide_to(cam_name, NavState.GLIDING_TO_PLACE, GLIDE_TO_PLACE_SEC)
	_sync_cursor_shape()
	if instant_glide or DisplayServer.get_name() == "headless":
		_glide_t = 1.0
		_apply_interpolated_camera(1.0)
		_complete_arrival_at_place(target_id)
	return target_id


func go_back(instant_glide: bool = false) -> void:
	if _is_transitioning:
		return
	if _lighting_popover != null and _lighting_popover.visible:
		_close_lighting_popover()
		return
	_release_ui_focus()
	if _state == NavState.AT_PLACE or _state == NavState.GLIDING_TO_PLACE:
		_hide_place_overlays()
		_start_camera_glide_to("camera_main", NavState.GLIDING_TO_MAIN, GLIDE_TO_MAIN_SEC)
		_sync_cursor_shape()
		if instant_glide or DisplayServer.get_name() == "headless":
			_glide_t = 1.0
			_apply_interpolated_camera(1.0)
			_state = NavState.OVERVIEW
			_active_place_id = ""
			_sync_cursor_shape()
			_update_bottom_hint()
		return
	if _state == NavState.OVERVIEW and not _hovered_place_id.is_empty():
		set_hovered_place("", false)


func apply_lighting_preset(preset_id: String, persist: bool = true) -> void:
	var mounts_arr: Array[Node3D] = []
	if _ground_mount != null:
		mounts_arr.append(_ground_mount)
	if _flying_mount != null:
		mounts_arr.append(_flying_mount)
	var p: Dictionary = _lighting.apply_lighting_preset(preset_id, _world_env, _key_light, mounts_arr, self, _farm_animals)
	var chosen_id: String = String(p["id"])
	var short_lbl: String = String(p.get("short_label", p.get("label", "Meadowbrook")))

	if _lighting_pill_btn != null:
		_lighting_pill_btn.text = "Lighting: %s ▾" % short_lbl
	_refresh_lighting_popover_styles()

	# Castle lighting is per-princess (castle only) and must never alter
	# preferred_atmosphere_id or SaveManager.active_atmosphere_id used by other screens.
	if persist:
		var sm: Node = get_node_or_null("/root/SaveManager")
		if sm != null:
			var prof: Variant = sm.get("current_profile")
			if prof is PrincessProfile:
				(prof as PrincessProfile).castle_lighting_preset_id = chosen_id
				var gm: Node = get_node_or_null("/root/GraphicsManager")
				var is_cli: bool = bool(gm.call("is_automated_cli_session")) if (gm != null and gm.has_method("is_automated_cli_session")) else (DisplayServer.get_name() == "headless")
				if not is_cli and sm.has_method("save_profile"):
					sm.call("save_profile", prof)


# =============================================================================
# 3D Cottage Loading, Toon Shading & Pick Colliders
# =============================================================================
func _load_cottage_model() -> void:
	if not ResourceLoader.exists(COTTAGE_GLB_PATH):
		push_error("[CastleScreen] Missing castle cottage GLB at %s" % COTTAGE_GLB_PATH)
		return
	var packed: PackedScene = ResourceLoader.load(COTTAGE_GLB_PATH) as PackedScene
	if packed == null:
		push_error("[CastleScreen] Failed to load PackedScene from %s" % COTTAGE_GLB_PATH)
		return

	_cottage_root = packed.instantiate() as Node3D
	if _cottage_root == null:
		return
	_cottage_root.name = "CastleCottageRoot"
	_cottage_holder.add_child(_cottage_root)

	# Locate all required place parents, mount spots, and camera rigs
	var place_ids: PackedStringArray = get_place_ids()
	for pid: String in place_ids:
		var pn: Node3D = _find_node_3d_by_name(_cottage_root, pid)
		if pn != null:
			_place_nodes[pid] = pn
			_place_hover_weights[pid] = 0.0
		else:
			push_warning("[CastleScreen] Missing place node '%s' in cottage GLB." % pid)

	_spot_ground_mount = _find_node_3d_by_name(_cottage_root, "spot_ground_mount")
	_spot_flying_mount = _find_node_3d_by_name(_cottage_root, "spot_flying_mount")

	var cam_names: PackedStringArray = PackedStringArray(["camera_main"])
	for pd: Dictionary in PLACE_DEFS:
		cam_names.append(String(pd["cam"]))
	for cn: String in cam_names:
		var anchor: Node3D = _find_node_3d_by_name(_cottage_root, cn)
		if anchor != null:
			var cam_child: Camera3D = _find_child_camera(anchor)
			var fov_val: float = 37.8
			if cam_child != null:
				fov_val = cam_child.fov
				cam_child.current = false
			_camera_anchors[cn] = {"node": anchor, "fov": fov_val}
		else:
			push_warning("[CastleScreen] Missing camera node '%s' in cottage GLB." % cn)

	# Apply game's anime_toon_uber.gdshader preserving base colours + vertex colours
	_lighting.bind_cottage_materials(_cottage_root, place_ids, _glow_lights_holder)

	# Compute world AABBs & attach crisp per-place static pick colliders
	_build_place_pick_colliders()


func _build_place_pick_colliders() -> void:
	for sb: StaticBody3D in _pick_bodies:
		if is_instance_valid(sb):
			sb.queue_free()
	_pick_bodies.clear()
	_place_aabbs.clear()
	_place_label_points.clear()

	# Add non-interactive solid blockers for cottage_house & env_wall so clicking through walls never selects behind them
	for blocker_name: String in ["cottage_house", "env_wall"]:
		var bn: Node3D = _find_node_3d_by_name(_cottage_root, blocker_name)
		if bn != null:
			_attach_mesh_pick_body(bn, "")

	for pd: Dictionary in PLACE_DEFS:
		var pid: String = String(pd["id"])
		var pn: Node3D = _place_nodes.get(pid, null) as Node3D
		if pn == null:
			continue
		var aabb: AABB = _compute_world_aabb(pn)
		_place_aabbs[pid] = aabb
		_place_label_points[pid] = _compute_place_label_world_pos(pid, aabb, float(pd["label_lift"]))
		_attach_mesh_pick_body(pn, pid)

		# Generous invisible hover box over small targets (mirror & roped plots) for effortless clicking
		if pid == "place_mirror" or pid.begins_with("plot_"):
			var pad_body: StaticBody3D = StaticBody3D.new()
			pad_body.name = "PickPad_%s" % pid
			pad_body.collision_layer = PICK_COLLISION_LAYER
			pad_body.collision_mask = 0
			pad_body.set_meta("place_id", pid)
			var cs: CollisionShape3D = CollisionShape3D.new()
			var box: BoxShape3D = BoxShape3D.new()
			if pid == "place_mirror":
				box.size = aabb.size + Vector3(0.45, 0.35, 0.45)
			else:
				box.size = Vector3(maxf(2.6, aabb.size.x * 0.92), maxf(0.85, aabb.size.y), maxf(2.4, aabb.size.z * 0.92))
			cs.shape = box
			pad_body.add_child(cs)
			_cottage_holder.add_child(pad_body)
			pad_body.global_position = aabb.get_center()
			_pick_bodies.append(pad_body)


func _attach_mesh_pick_body(root: Node3D, place_id: String) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	if meshes.is_empty():
		return
	var sb: StaticBody3D = StaticBody3D.new()
	sb.name = "PickBody_%s" % (place_id if not place_id.is_empty() else root.name)
	sb.collision_layer = PICK_COLLISION_LAYER
	sb.collision_mask = 0
	sb.set_meta("place_id", place_id)
	_cottage_holder.add_child(sb)
	var inv_sb: Transform3D = sb.global_transform.affine_inverse()
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var shape: ConcavePolygonShape3D = mi.mesh.create_trimesh_shape()
		if shape == null:
			continue
		shape.backface_collision = true
		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.shape = shape
		cs.transform = inv_sb * mi.global_transform
		sb.add_child(cs)
	_pick_bodies.append(sb)


func _refresh_mount_pick_boxes() -> void:
	var pairs: Array[Array] = [
		["place_stables", _ground_mount],
		["place_eyrie", _flying_mount],
	]
	for pair: Array in pairs:
		var pid: String = String(pair[0])
		var mount: Node3D = pair[1] as Node3D
		if mount == null or not is_instance_valid(mount):
			continue
		var m_aabb_local: AABB = mount.call("get_visual_aabb") as AABB if mount.has_method("get_visual_aabb") else AABB(Vector3(-0.7, 0.0, -1.0), Vector3(1.4, 1.8, 2.0))
		var m_aabb_world: AABB = _transform_aabb(mount.global_transform, m_aabb_local)
		if _place_aabbs.has(pid):
			var merged: AABB = (_place_aabbs[pid] as AABB).merge(m_aabb_world)
			_place_aabbs[pid] = merged
			var def_idx: int = _find_place_index(pid)
			var lift: float = float(PLACE_DEFS[def_idx]["label_lift"]) if def_idx >= 0 else 1.5
			_place_label_points[pid] = _compute_place_label_world_pos(pid, merged, lift)
		var sb: StaticBody3D = StaticBody3D.new()
		sb.name = "PickMount_%s" % pid
		sb.collision_layer = PICK_COLLISION_LAYER
		sb.collision_mask = 0
		sb.set_meta("place_id", pid)
		var cs: CollisionShape3D = CollisionShape3D.new()
		var bx: BoxShape3D = BoxShape3D.new()
		bx.size = m_aabb_world.size.max(Vector3(1.0, 1.2, 1.0))
		cs.shape = bx
		sb.add_child(cs)
		_cottage_holder.add_child(sb)
		sb.global_position = m_aabb_world.get_center()
		_pick_bodies.append(sb)


func pick_place_at_screen_pos(screen_pos: Vector2) -> String:
	if _camera == null or not is_inside_tree():
		return ""
	var origin: Vector3 = _camera.project_ray_origin(screen_pos)
	var dir: Vector3 = _camera.project_ray_normal(screen_pos)

	# 1. Exact Jolt 3D physics raycast against place meshes & mount boxes
	var w3d: World3D = get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + dir * 240.0, PICK_COLLISION_LAYER)
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var hit: Dictionary = w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var collider: Variant = hit.get("collider", null)
			if collider is Node:
				return String((collider as Node).get_meta("place_id", ""))
			return ""

	# 2. Analytical AABB fallback (if physics space hasn't stepped yet)
	var best_id: String = ""
	var best_dist: float = INF
	for pd: Dictionary in PLACE_DEFS:
		var pid: String = String(pd["id"])
		if not _place_aabbs.has(pid):
			continue
		var aabb: AABB = _place_aabbs[pid] as AABB
		var pt: Variant = aabb.intersects_ray(origin, dir)
		if pt is Vector3:
			var d: float = origin.distance_to(pt as Vector3)
			# Let smaller foreground places win cleanly over the sprawling cobblestone courtyard
			var bias: float = 2.8 if pid == "place_courtyard" else 0.0
			if d + bias < best_dist:
				best_dist = d + bias
				best_id = pid
	return best_id


# =============================================================================
# Current Princess's Ground & Flying Mounts
# =============================================================================
func _spawn_princess_mounts() -> void:
	if not ResourceLoader.exists(MOUNT_CHAR_SCENE_PATH):
		push_warning("[CastleScreen] Missing mount_character.tscn")
		return
	var packed: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	if packed == null:
		return

	var sm: Node = get_node_or_null("/root/SaveManager")
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	var mp: MountsProfile = null
	if sm != null:
		var raw_mp: Variant = sm.get("current_mounts_profile")
		if raw_mp == null and sm.has_method("load_mounts_profile"):
			raw_mp = sm.call("load_mounts_profile")
		if raw_mp is MountsProfile:
			mp = raw_mp as MountsProfile
	if mp == null:
		mp = MountsProfile.new()

	var ground_id: StringName = _resolve_princess_mount_id(mp, sm, false)
	var flying_id: StringName = _resolve_princess_mount_id(mp, sm, true)

	if _spot_ground_mount != null:
		_ground_mount = _instantiate_mount_at_spot(packed, _spot_ground_mount, ground_id, mp, wdb, sm, false)
	if _spot_flying_mount != null:
		_flying_mount = _instantiate_mount_at_spot(packed, _spot_flying_mount, flying_id, mp, wdb, sm, true)


func _resolve_princess_mount_id(mp: MountsProfile, sm: Node, is_flying: bool) -> StringName:
	var preferred: StringName = mp.equipped_flying_mount_id if is_flying else mp.equipped_ground_mount_id
	var allowed_pool: PackedStringArray = SaveManager.FLYING_MOUNT_IDS_ALL if is_flying else SaveManager.GROUND_MOUNT_IDS_ALL
	if sm != null and sm.has_method("is_standard_mode") and bool(sm.call("is_standard_mode")):
		if not preferred.is_empty() and allowed_pool.has(String(preferred)) and sm.has_method("is_mount_owned") and bool(sm.call("is_mount_owned", preferred)):
			return preferred
		var owned_raw: Variant = sm.call("get_owned_mounts") if sm.has_method("get_owned_mounts") else []
		if owned_raw is Array:
			for item: Variant in owned_raw as Array:
				var sid: String = String(item)
				if allowed_pool.has(sid):
					return StringName(sid)
		return &""
	var fallback: StringName = &"mount_pegasus" if is_flying else &"mount_horse"
	if preferred.is_empty():
		preferred = fallback
	return preferred


func _instantiate_mount_at_spot(
	packed: PackedScene,
	spot: Node3D,
	mount_id: StringName,
	mp: MountsProfile,
	wdb: Node,
	sm: Node,
	is_flying: bool
) -> Node3D:
	if mount_id.is_empty() or wdb == null or not wdb.has_method("get_mount"):
		return null
	var md: MountData = wdb.call("get_mount", mount_id) as MountData
	if md == null:
		var is_std: bool = sm != null and sm.has_method("is_standard_mode") and bool(sm.call("is_standard_mode"))
		if is_std:
			return null
		var fallback_id: StringName = &"mount_pegasus" if is_flying else &"mount_horse"
		md = wdb.call("get_mount", fallback_id) as MountData
	if md == null:
		return null

	var mount: Node3D = packed.instantiate() as Node3D
	if mount == null:
		return null
	mount.name = "CastleFlyingMount" if is_flying else "CastleGroundMount"
	spot.add_child(mount)

	var cfg: Dictionary = mp.get_mount_config(md.id, md.default_config)
	if mount.has_method("load_mount"):
		mount.call("load_mount", md, cfg)
	if mount.has_method("set_rider_visible"):
		mount.call("set_rider_visible", false)
	if mount.has_method("set_gait_mode"):
		mount.call("set_gait_mode", MountCharacter.GaitMode.IDLE)

	# Face the viewer: spot local -Z points directly toward camera_main.
	# If the mount rig's head points along local +Z (forward_sign > 0), rotate 180 deg so it faces local -Z!
	var fwd_sign: float = float(mount.call("get_mount_forward_sign")) if mount.has_method("get_mount_forward_sign") else 1.0
	var base_yaw: float = PI if fwd_sign >= 0.0 else 0.0
	# Graceful 3/4 turn facing the viewer so both profile and face read heroically (matching concept.jpg)
	var hero_turn: float = deg_to_rad(32.0) if is_flying else deg_to_rad(-24.0)
	mount.rotation = Vector3(0.0, base_yaw + hero_turn, 0.0)

	# Fit cleanly inside the open stable bay (2.56m wide x 2.72m tall) or atop the eyrie deck (2.68m square)
	var box: AABB = mount.call("get_visual_aabb") as AABB if mount.has_method("get_visual_aabb") else AABB(Vector3(-0.7, 0.0, -1.2), Vector3(1.4, 1.8, 2.4))
	var size_v: Vector3 = box.size.max(Vector3(0.3, 0.3, 0.3))
	var scale_f: float = 1.0
	if is_flying:
		# Eyrie wooden deck: keep head & wings cleanly framed in camera_eyrie while reading boldly in camera_main
		var by_h: float = 2.15 / size_v.y
		var by_z: float = 2.65 / size_v.z
		var by_w: float = 4.60 / size_v.x
		scale_f = clampf(minf(by_h, minf(by_z, by_w)), 0.56, 1.18)
	else:
		# Stable open center bay: clear opening 2.56m wide, 2.72m clear height under tie beams, ~3.2m clear depth
		var by_h: float = 2.22 / size_v.y
		var by_w: float = 2.00 / size_v.x
		var by_z: float = 2.60 / size_v.z
		scale_f = clampf(minf(by_h, minf(by_w, by_z)), 0.68, 1.18)

	mount.scale = Vector3.ONE * scale_f
	# Plant hooves/claws flush onto spot_ground_mount floor / spot_flying_mount deck
	mount.position = Vector3(0.0, -box.position.y * scale_f, 0.0)
	# Put mount meshes on render layer 2 so KeyLight illuminates & shadows them while castle OmniLights (layer 1) never blow them out at night
	_set_visual_layers_recursive(mount, 2)
	return mount


func _set_visual_layers_recursive(node: Node, layer_mask: int) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = layer_mask
	for ch: Node in node.get_children():
		_set_visual_layers_recursive(ch, layer_mask)


# =============================================================================
# Living Farm Animals (5 Hens Inside, 3 Goats & 5 Sheep Inside & Outside)
# =============================================================================
func _spawn_farm_animals() -> void:
	if _farm_animals_holder != null and is_instance_valid(_farm_animals_holder):
		_farm_animals_holder.queue_free()
	_farm_animals.clear()

	if not ResourceLoader.exists(FARM_ANIMAL_SCENE_PATH):
		push_warning("[CastleScreen] Missing farm_animal.tscn at %s" % FARM_ANIMAL_SCENE_PATH)
		return
	var packed: PackedScene = ResourceLoader.load(FARM_ANIMAL_SCENE_PATH) as PackedScene
	if packed == null:
		return

	_farm_animals_holder = Node3D.new()
	_farm_animals_holder.name = "CastleFarmAnimals"
	add_child(_farm_animals_holder)

	# 5 hens inside walls, 3 goats (1 inside + 2 outside), 5 sheep (1 inside + 4 outside)
	# Uses all 7 CastlePaintedLandscape.ANIMAL_ZONES; outside zones optionally clip to
	# their camera-visible sub-rect (strictly within the zone) so all 13 read in camera_main!
	var roster: Array[Dictionary] = [
		# Inside walls — inner_west_lawn (2 hens + 1 Cotswold sheep)
		{"species": "hen",   "variant": 0, "zone": "inner_west_lawn",          "uv": Vector2(0.22, 0.24), "yaw": -2.35, "seed": 4101, "init": int(FarmAnimal.BehaviorState.WALK)},
		{"species": "hen",   "variant": 1, "zone": "inner_west_lawn",          "uv": Vector2(0.80, 0.28), "yaw": -1.10, "seed": 4102, "init": int(FarmAnimal.BehaviorState.GRAZE)},
		{"species": "sheep", "variant": 0, "zone": "inner_west_lawn",          "uv": Vector2(0.48, 0.74), "yaw": -2.65, "seed": 4103, "init": int(FarmAnimal.BehaviorState.GRAZE)},
		# Inside walls — inner_east_lawn (3 hens)
		{"species": "hen",   "variant": 2, "zone": "inner_east_lawn",          "uv": Vector2(0.24, 0.26), "yaw":  2.20, "seed": 4104, "init": int(FarmAnimal.BehaviorState.WALK)},
		{"species": "hen",   "variant": 0, "zone": "inner_east_lawn",          "uv": Vector2(0.76, 0.32), "yaw": -2.75, "seed": 4105, "init": int(FarmAnimal.BehaviorState.EXTRA)},
		{"species": "hen",   "variant": 1, "zone": "inner_east_lawn",          "uv": Vector2(0.50, 0.76), "yaw":  1.55, "seed": 4106, "init": int(FarmAnimal.BehaviorState.GRAZE)},
		# Inside walls — inner_south_east_green (1 cream goat)
		{"species": "goat",  "variant": 0, "zone": "inner_south_east_green",   "uv": Vector2(0.50, 0.50), "yaw":  2.40, "seed": 4107, "init": int(FarmAnimal.BehaviorState.WALK)},
		# Outside walls — outer_front_left_meadow (1 alpine chestnut goat, visible front-left sub-rect!)
		{"species": "goat",  "variant": 1, "zone": "outer_front_left_meadow",  "uv": Vector2(0.52, 0.45), "yaw": -2.15, "seed": 4108, "init": int(FarmAnimal.BehaviorState.WALK), "clip": Rect2(-12.2, 15.2, 6.6, 2.5)},
		# Outside walls — outer_front_right_meadow (2 sheep: ivory & oatmeal, visible front-right sub-rect!)
		{"species": "sheep", "variant": 0, "zone": "outer_front_right_meadow", "uv": Vector2(0.32, 0.45), "yaw":  2.30, "seed": 4109, "init": int(FarmAnimal.BehaviorState.GRAZE), "clip": Rect2(4.6, 15.2, 9.2, 2.6)},
		{"species": "sheep", "variant": 2, "zone": "outer_front_right_meadow", "uv": Vector2(0.72, 0.50), "yaw":  2.75, "seed": 4110, "init": int(FarmAnimal.BehaviorState.WALK), "clip": Rect2(4.6, 15.2, 9.2, 2.6)},
		# Outside walls — outer_east_pasture (1 silver goat + 1 Suffolk sheep, visible east meadow sub-rect!)
		{"species": "goat",  "variant": 2, "zone": "outer_east_pasture",       "uv": Vector2(0.42, 0.34), "yaw":  2.05, "seed": 4111, "init": int(FarmAnimal.BehaviorState.EXTRA), "clip": Rect2(15.8, 0.5, 4.2, 10.2)},
		{"species": "sheep", "variant": 1, "zone": "outer_east_pasture",       "uv": Vector2(0.55, 0.72), "yaw":  2.55, "seed": 4112, "init": int(FarmAnimal.BehaviorState.WALK), "clip": Rect2(15.8, 0.5, 4.2, 10.2)},
		# Outside walls — outer_west_paddock (1 bright Cotswold sheep behind the left wooden fence!)
		{"species": "sheep", "variant": 0, "zone": "outer_west_paddock",       "uv": Vector2(0.52, 0.58), "yaw": -2.20, "seed": 4113, "init": int(FarmAnimal.BehaviorState.EXTRA), "clip": Rect2(-23.6, -10.5, 6.6, 6.2)},
	]

	var mount_positions: Array[Vector3] = []
	if _ground_mount != null and is_instance_valid(_ground_mount):
		mount_positions.append(_ground_mount.global_position)
	if _flying_mount != null and is_instance_valid(_flying_mount):
		mount_positions.append(_flying_mount.global_position)

	var h_fn: Callable = Callable(CastlePaintedLandscape, "terrain_height_at")
	var n_fn: Callable = Callable(CastlePaintedLandscape, "terrain_normal_at")
	var landscape_ref: CastlePaintedLandscape = _painted_landscape
	var obs_fn: Callable = func(x: float, z: float, rad: float) -> bool:
		if landscape_ref != null and is_instance_valid(landscape_ref):
			return landscape_ref.is_animal_blocked(x, z, rad, mount_positions)
		return false

	for idx: int in range(roster.size()):
		var spec: Dictionary = roster[idx]
		var zone_id: String = String(spec["zone"])
		var zdef: Dictionary = CastlePaintedLandscape.get_animal_zone_by_id(zone_id)
		if zdef.is_empty():
			continue
		var rect: Rect2 = zdef["rect"] as Rect2
		if spec.has("clip"):
			rect = rect.intersection(spec["clip"] as Rect2)
		var uv: Vector2 = spec["uv"] as Vector2
		var start_xz: Vector2 = Vector2(
			rect.position.x + rect.size.x * uv.x,
			rect.position.y + rect.size.y * uv.y
		)
		var animal: FarmAnimal = packed.instantiate() as FarmAnimal
		if animal == null:
			continue
		animal.name = "Farm_%s_%02d" % [String(spec["species"]), idx + 1]
		animal.auto_start = false
		_farm_animals_holder.add_child(animal)
		animal.configure(
			String(spec["species"]),
			int(spec["variant"]),
			rect,
			start_xz,
			float(spec["yaw"]),
			int(spec["seed"]),
			zone_id,
			_farm_animals,
			h_fn,
			n_fn,
			obs_fn,
			int(spec["init"])
		)
		_farm_animals.append(animal)

	for fa: FarmAnimal in _farm_animals:
		fa.set_peers(_farm_animals)


# =============================================================================
# Camera Anchors & Smooth Glide
# =============================================================================
func _snap_camera_to_anchor(cam_name: String) -> void:
	if _camera == null or not _camera_anchors.has(cam_name):
		return
	var entry: Dictionary = _camera_anchors[cam_name] as Dictionary
	var anchor: Node3D = entry["node"] as Node3D
	if anchor == null:
		return
	_camera.global_transform = anchor.global_transform
	_camera.fov = float(entry["fov"])
	_camera.near = 0.1
	_camera.far = 1100.0


func _start_camera_glide_to(cam_name: String, target_state: NavState, duration_sec: float) -> void:
	if _camera == null:
		return
	var resolved_name: String = cam_name if _camera_anchors.has(cam_name) else "camera_main"
	if not _camera_anchors.has(resolved_name):
		return
	var entry: Dictionary = _camera_anchors[resolved_name] as Dictionary
	var anchor: Node3D = entry["node"] as Node3D
	if anchor == null:
		return
	_glide_from_xf = _camera.global_transform
	_glide_to_xf = anchor.global_transform
	_glide_from_fov = _camera.fov
	_glide_to_fov = float(entry["fov"])
	_glide_duration = maxf(0.05, duration_sec)
	_glide_t = 0.0
	_state = target_state


func _apply_interpolated_camera(weight: float) -> void:
	if _camera == null:
		return
	var t: float = clampf(weight, 0.0, 1.0)
	var pos: Vector3 = _glide_from_xf.origin.lerp(_glide_to_xf.origin, t)
	var q_from: Quaternion = _glide_from_xf.basis.orthonormalized().get_rotation_quaternion()
	var q_to: Quaternion = _glide_to_xf.basis.orthonormalized().get_rotation_quaternion()
	var q: Quaternion = q_from.slerp(q_to, t)
	_camera.global_transform = Transform3D(Basis(q), pos)
	_camera.fov = lerpf(_glide_from_fov, _glide_to_fov, t)


static func _ease_in_out_cubic(t: float) -> float:
	var c: float = clampf(t, 0.0, 1.0)
	if c < 0.5:
		return 4.0 * c * c * c
	var inv: float = -2.0 * c + 2.0
	return 1.0 - (inv * inv * inv) * 0.5


func _complete_arrival_at_place(place_id: String) -> void:
	var idx: int = _find_place_index(place_id)
	if idx < 0:
		_state = NavState.OVERVIEW
		return
	var def: Dictionary = PLACE_DEFS[idx]
	var action: String = String(def["action"])
	match action:
		"mirror":
			_transition_to_subscreen(CHARACTER_CREATOR_SCENE, {"creator_mode": 0, "place_id": place_id})
		"wardrobe":
			_transition_to_subscreen(CHARACTER_CREATOR_SCENE, {"creator_mode": 1, "place_id": place_id})
		"mounts_ground":
			_transition_to_subscreen(MOUNTS_CONFIGURATOR_SCENE, {"mounts_domain": 0, "place_id": place_id})
		"mounts_sky":
			_transition_to_subscreen(MOUNTS_CONFIGURATOR_SCENE, {"mounts_domain": 1, "place_id": place_id})
		"courtyard":
			_transition_to_subscreen(PRINCES_AND_CRAFTS_SCENE, {"place_id": place_id})
		"gate":
			_state = NavState.AT_PLACE
			_open_gate_race_board()
		"plot":
			_state = NavState.AT_PLACE
			_open_plot_note(String(def["title"]))
		_:
			_state = NavState.OVERVIEW


func _transition_to_subscreen(scene_path: String, detail: Dictionary) -> void:
	if _is_transitioning:
		return
	_state = NavState.AT_PLACE
	last_transition_target = scene_path
	last_transition_detail = detail.duplicate(true)

	CastleNav.set_return_hub(CASTLE_SCREEN_SCENE)
	if detail.has("creator_mode"):
		CastleNav.request_creator_mode(int(detail["creator_mode"]))
	if detail.has("mounts_domain"):
		CastleNav.request_mounts_domain(int(detail["mounts_domain"]))

	var race_mode: String = String(detail.get("race_mode", ""))
	if race_mode == "solo":
		SoloRace.request_next_proving_grounds_as_solo_race()
	elif race_mode == "tailor":
		SoloRace.request_next_proving_grounds_as_tailor_race()
	elif scene_path == ROYAL_PROVING_GROUNDS_SCENE:
		SoloRace.clear_pending_solo_race_launch()

	if suppress_scene_transitions:
		return

	_is_transitioning = true
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), scene_path)
	if err != OK:
		_is_transitioning = false
		CastleNav.clear_return_hub()
		CastleNav.clear_pending_requests()
		if race_mode == "solo" or race_mode == "tailor":
			SoloRace.clear_pending_solo_race_launch()
		_show_toast("Failed to open screen (error %d)" % err)
		go_back(false)


# =============================================================================
# Refined Royal Glass HUD (Top Bars, Floating Place Pill, Gate Board, Plot Note)
# =============================================================================
func _build_hud() -> void:
	for ch: Node in _root_control.get_children():
		_root_control.remove_child(ch)
		ch.queue_free()
	_lighting_popover_btns.clear()

	# 1. Top-Left Bar: [ Main menu ] + Princess Castle Nameplate Capsule
	var top_left: HBoxContainer = HBoxContainer.new()
	top_left.anchor_left = 0.0
	top_left.anchor_top = 0.0
	top_left.anchor_right = 0.0
	top_left.anchor_bottom = 0.0
	top_left.offset_left = 24.0
	top_left.offset_top = 18.0
	top_left.offset_right = 560.0
	top_left.offset_bottom = 60.0
	top_left.add_theme_constant_override("separation", 10)
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(top_left)

	_main_menu_btn = Button.new()
	_main_menu_btn.name = "MainMenuButton"
	_main_menu_btn.text = "Main menu"
	_main_menu_btn.custom_minimum_size = Vector2(124, 40)
	_main_menu_btn.tooltip_text = "Return to Main Menu"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_main_menu_btn, false, _font_sans, 13)
	_main_menu_btn.add_theme_stylebox_override(
		"normal",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 14.0, 6.0, 6)
	)
	_main_menu_btn.pressed.connect(_on_main_menu_pressed)
	top_left.add_child(_main_menu_btn)

	var header_card: PanelContainer = PanelContainer.new()
	header_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_card.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 16.0, 5.0, 6)
	)
	top_left.add_child(header_card)

	var header_vb: VBoxContainer = VBoxContainer.new()
	header_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	header_vb.add_theme_constant_override("separation", 0)
	header_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_card.add_child(header_vb)

	_header_title_lbl = Label.new()
	_header_title_lbl.text = "My Castle"
	_apply_serif(_header_title_lbl, 15, COL_GOLD_TEXT)
	header_vb.add_child(_header_title_lbl)

	_header_sub_lbl = Label.new()
	_header_sub_lbl.text = _format_princess_subtitle()
	_apply_sans(_header_sub_lbl, 11, COL_MUTED_TEXT)
	header_vb.add_child(_header_sub_lbl)

	# 2. Top-Right Lighting Chooser Bar (1:1 Style 1 Refined Royal Glass)
	var bar_panel: PanelContainer = PanelContainer.new()
	bar_panel.anchor_left = 1.0
	bar_panel.anchor_top = 0.0
	bar_panel.anchor_right = 1.0
	bar_panel.anchor_bottom = 0.0
	bar_panel.offset_top = 18.0
	bar_panel.offset_right = -24.0
	bar_panel.offset_bottom = 58.0
	bar_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bar_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 8.0, 4.0, 6)
	)
	_root_control.add_child(bar_panel)

	var bar_hb: HBoxContainer = HBoxContainer.new()
	bar_hb.add_theme_constant_override("separation", 6)
	bar_panel.add_child(bar_hb)

	_lighting_pill_btn = Button.new()
	_lighting_pill_btn.name = "LightingChooserBtn"
	_lighting_pill_btn.text = "Lighting: Meadowbrook ▾"
	_lighting_pill_btn.custom_minimum_size = Vector2(186, 30)
	_lighting_pill_btn.tooltip_text = "Choose Castle Lighting & Time of Day"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_lighting_pill_btn, false, _font_sans, 12, true)
	_lighting_pill_btn.pressed.connect(_on_toggle_lighting_popover)
	bar_hb.add_child(_lighting_pill_btn)

	# Wire top-bar horizontal focus & Down-to-return-to-3D browsing
	_main_menu_btn.focus_neighbor_left = _main_menu_btn.get_path_to(_lighting_pill_btn)
	_main_menu_btn.focus_neighbor_right = _main_menu_btn.get_path_to(_lighting_pill_btn)
	_main_menu_btn.focus_neighbor_top = _main_menu_btn.get_path_to(_main_menu_btn)
	_main_menu_btn.focus_neighbor_bottom = _main_menu_btn.get_path_to(_main_menu_btn)
	_lighting_pill_btn.focus_neighbor_left = _lighting_pill_btn.get_path_to(_main_menu_btn)
	_lighting_pill_btn.focus_neighbor_right = _lighting_pill_btn.get_path_to(_main_menu_btn)
	_lighting_pill_btn.focus_neighbor_top = _lighting_pill_btn.get_path_to(_lighting_pill_btn)
	_lighting_pill_btn.focus_neighbor_bottom = _lighting_pill_btn.get_path_to(_lighting_pill_btn)
	_main_menu_btn.gui_input.connect(_on_top_bar_btn_gui_input)
	_lighting_pill_btn.gui_input.connect(_on_top_bar_btn_gui_input)

	# Lighting Chooser Popover (all 9 RoyalStageBackdrop presets)
	_lighting_popover = PanelContainer.new()
	_lighting_popover.name = "LightingChooserPopover"
	_lighting_popover.anchor_left = 1.0
	_lighting_popover.anchor_top = 0.0
	_lighting_popover.anchor_right = 1.0
	_lighting_popover.anchor_bottom = 0.0
	_lighting_popover.offset_left = -252.0
	_lighting_popover.offset_top = 64.0
	_lighting_popover.offset_right = -24.0
	_lighting_popover.visible = false
	_lighting_popover.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 12, 12.0, 10.0, 14)
	)
	_root_control.add_child(_lighting_popover)

	var lvb: VBoxContainer = VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 4)
	_lighting_popover.add_child(lvb)
	lvb.add_child(RoyalAtelierThemeBuilder.make_section_header("Castle Lighting", _font_sans, "Saved automatically"))
	lvb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	var preset_count: int = RoyalStageBackdrop.get_preset_count()
	for i: int in range(preset_count):
		var pr: Dictionary = RoyalStageBackdrop.get_preset_by_index(i)
		var wid: String = String(pr["id"])
		var b: Button = Button.new()
		b.name = "LightingPreset_%s" % wid
		b.text = String(pr.get("label", wid))
		b.custom_minimum_size = Vector2(204, 29)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		RoyalAtelierThemeBuilder.apply_glass_pill_button(b, wid == _lighting.active_preset_id, _font_sans, 12)
		var cap_id: String = wid
		b.pressed.connect(func() -> void: _on_select_lighting_preset(cap_id))
		lvb.add_child(b)
		_lighting_popover_btns.append(b)

	for i: int in range(_lighting_popover_btns.size()):
		var cur_b: Button = _lighting_popover_btns[i]
		var prev_b: Button = _lighting_popover_btns[(i - 1 + _lighting_popover_btns.size()) % _lighting_popover_btns.size()]
		var next_b: Button = _lighting_popover_btns[(i + 1) % _lighting_popover_btns.size()]
		cur_b.focus_neighbor_top = cur_b.get_path_to(prev_b)
		cur_b.focus_neighbor_bottom = cur_b.get_path_to(next_b)
		cur_b.focus_neighbor_left = cur_b.get_path_to(cur_b)
		cur_b.focus_neighbor_right = cur_b.get_path_to(cur_b)
		cur_b.focus_previous = cur_b.get_path_to(prev_b)
		cur_b.focus_next = cur_b.get_path_to(next_b)

	# 3. Floating 3D-Projected Place Name Pill
	_place_tag_panel = PanelContainer.new()
	_place_tag_panel.name = "PlaceHoverTag"
	_place_tag_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_tag_panel.visible = false
	_place_tag_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 11, 16.0, 8.0, 12)
	)
	_root_control.add_child(_place_tag_panel)

	var tag_vb: VBoxContainer = VBoxContainer.new()
	tag_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	tag_vb.add_theme_constant_override("separation", 1)
	tag_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_tag_panel.add_child(tag_vb)

	_place_tag_title = Label.new()
	_place_tag_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(_place_tag_title, 16, COL_GOLD_TEXT)
	_place_tag_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_vb.add_child(_place_tag_title)

	_place_tag_sub = Label.new()
	_place_tag_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_place_tag_sub, 11, COL_IVORY_TEXT)
	_place_tag_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_vb.add_child(_place_tag_sub)

	# 4. Bottom-Center Quiet Controls Hint Capsule
	_bottom_hint_panel = PanelContainer.new()
	_bottom_hint_panel.anchor_left = 0.5
	_bottom_hint_panel.anchor_top = 1.0
	_bottom_hint_panel.anchor_right = 0.5
	_bottom_hint_panel.anchor_bottom = 1.0
	_bottom_hint_panel.offset_left = -310.0
	_bottom_hint_panel.offset_top = -50.0
	_bottom_hint_panel.offset_right = 310.0
	_bottom_hint_panel.offset_bottom = -16.0
	_bottom_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_hint_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 16.0, 6.0, 6)
	)
	_root_control.add_child(_bottom_hint_panel)

	_bottom_hint_lbl = Label.new()
	_bottom_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bottom_hint_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_sans(_bottom_hint_lbl, 12, COL_IVORY_TEXT)
	_bottom_hint_panel.add_child(_bottom_hint_lbl)
	_update_bottom_hint()

	# 5. Gate Race Board Overlay
	_build_gate_race_board()

	# 6. Building Plot "Coming later" Note Overlay
	_build_plot_note_panel()

	# 7. Auto-fading Toast Pill
	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -220.0
	_toast_panel.offset_top = -94.0
	_toast_panel.offset_right = 220.0
	_toast_panel.offset_bottom = -60.0
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	_toast_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_DRAWER_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 14.0, 5.0, 8)
	)
	_root_control.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_sans(_toast_label, 12, COL_GOLD_TEXT)
	_toast_panel.add_child(_toast_label)


func _build_gate_race_board() -> void:
	_gate_board_panel = PanelContainer.new()
	_gate_board_panel.name = "GateRaceBoard"
	_gate_board_panel.anchor_left = 0.0
	_gate_board_panel.anchor_top = 0.5
	_gate_board_panel.anchor_right = 0.0
	_gate_board_panel.anchor_bottom = 0.5
	_gate_board_panel.offset_left = 42.0
	_gate_board_panel.offset_top = -175.0
	_gate_board_panel.offset_right = 438.0
	_gate_board_panel.offset_bottom = 175.0
	_gate_board_panel.visible = false
	_gate_board_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 14, 20.0, 18.0, 16)
	)
	_root_control.add_child(_gate_board_panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_gate_board_panel.add_child(vb)

	var ttl: Label = Label.new()
	ttl.text = "Castle Gate Notice Board"
	_apply_serif(ttl, 19, COL_GOLD_TEXT)
	vb.add_child(ttl)

	var sub: Label = Label.new()
	sub.text = "Ride out from the gate to race or train."
	_apply_sans(sub, 12, COL_MUTED_TEXT)
	vb.add_child(sub)

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	_gate_btn_solo = _make_board_button(
		"Solo Race  —  1-Lap Time Trial",
		"icon_menu_steed.png",
		true,
		func() -> void: _on_gate_launch_race("solo")
	)
	vb.add_child(_gate_btn_solo)

	_gate_btn_tailor = _make_board_button(
		"Tailor Race  —  Win 1st for Tailor Prince",
		"icon_menu_crown.png",
		false,
		func() -> void: _on_gate_launch_race("tailor")
	)
	vb.add_child(_gate_btn_tailor)

	_gate_btn_proving = _make_board_button(
		"Royal Proving Grounds  —  Free Ride",
		"icon_menu_wing.png",
		false,
		func() -> void: _on_gate_launch_race("proving")
	)
	vb.add_child(_gate_btn_proving)

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	_gate_btn_back = Button.new()
	_gate_btn_back.text = "←  Back to Castle"
	_gate_btn_back.custom_minimum_size = Vector2(0, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_gate_btn_back, false, _font_sans, 12)
	_gate_btn_back.pressed.connect(func() -> void: go_back(false))
	vb.add_child(_gate_btn_back)

	var chain: Array[Button] = [_gate_btn_solo, _gate_btn_tailor, _gate_btn_proving, _gate_btn_back]
	for i: int in range(chain.size()):
		var cur_b: Button = chain[i]
		var prev_b: Button = chain[(i - 1 + chain.size()) % chain.size()]
		var next_b: Button = chain[(i + 1) % chain.size()]
		cur_b.focus_neighbor_top = cur_b.get_path_to(prev_b)
		cur_b.focus_neighbor_bottom = cur_b.get_path_to(next_b)
		cur_b.focus_neighbor_left = cur_b.get_path_to(cur_b)
		cur_b.focus_neighbor_right = cur_b.get_path_to(cur_b)
		cur_b.focus_previous = cur_b.get_path_to(prev_b)
		cur_b.focus_next = cur_b.get_path_to(next_b)


func _build_plot_note_panel() -> void:
	_plot_note_panel = PanelContainer.new()
	_plot_note_panel.name = "PlotComingLaterNote"
	_plot_note_panel.anchor_left = 0.0
	_plot_note_panel.anchor_top = 0.5
	_plot_note_panel.anchor_right = 0.0
	_plot_note_panel.anchor_bottom = 0.5
	_plot_note_panel.offset_left = 42.0
	_plot_note_panel.offset_top = -112.0
	_plot_note_panel.offset_right = 412.0
	_plot_note_panel.offset_bottom = 112.0
	_plot_note_panel.visible = false
	_plot_note_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 14, 22.0, 20.0, 16)
	)
	_root_control.add_child(_plot_note_panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_plot_note_panel.add_child(vb)

	_plot_note_title = Label.new()
	_plot_note_title.text = "Building Plot 1"
	_apply_serif(_plot_note_title, 19, COL_GOLD_TEXT)
	vb.add_child(_plot_note_title)

	vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	_plot_note_body = Label.new()
	_plot_note_body.text = "Coming later — future workshops and royal craft buildings will be constructed on this roped plot."
	_plot_note_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_sans(_plot_note_body, 13, COL_IVORY_TEXT)
	vb.add_child(_plot_note_body)

	_plot_note_back_btn = Button.new()
	_plot_note_back_btn.text = "←  Back to Castle"
	_plot_note_back_btn.custom_minimum_size = Vector2(0, 38)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_plot_note_back_btn, _font_sans, 13)
	_plot_note_back_btn.pressed.connect(func() -> void: go_back(false))
	vb.add_child(_plot_note_back_btn)
	var self_p: NodePath = _plot_note_back_btn.get_path_to(_plot_note_back_btn)
	_plot_note_back_btn.focus_neighbor_top = self_p
	_plot_note_back_btn.focus_neighbor_bottom = self_p
	_plot_note_back_btn.focus_neighbor_left = self_p
	_plot_note_back_btn.focus_neighbor_right = self_p
	_plot_note_back_btn.focus_previous = self_p
	_plot_note_back_btn.focus_next = self_p


func _make_board_button(label_txt: String, icon_name: String, is_primary: bool, cb: Callable) -> Button:
	var b: Button = Button.new()
	b.text = label_txt
	b.icon = _art(icon_name)
	b.expand_icon = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_constant_override("icon_max_width", 22)
	b.add_theme_constant_override("h_separation", 10)
	b.custom_minimum_size = Vector2(0, 48)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if is_primary:
		RoyalAtelierThemeBuilder.apply_emerald_cta_button(b, _font_sans, 13)
	else:
		RoyalAtelierThemeBuilder.apply_glass_pill_button(b, false, _font_sans, 13)
	b.pressed.connect(cb)
	return b


func _open_gate_race_board() -> void:
	_hide_place_overlays()
	if _gate_board_panel != null:
		_gate_board_panel.visible = true
	if _gate_btn_solo != null:
		_gate_btn_solo.grab_focus()
	_sync_cursor_shape()
	_update_bottom_hint()


func _open_plot_note(plot_title: String) -> void:
	_hide_place_overlays()
	if _plot_note_title != null:
		_plot_note_title.text = plot_title
	if _plot_note_panel != null:
		_plot_note_panel.visible = true
	if _plot_note_back_btn != null:
		_plot_note_back_btn.grab_focus()
	_sync_cursor_shape()
	_update_bottom_hint()


func _hide_place_overlays() -> void:
	if _gate_board_panel != null:
		_gate_board_panel.visible = false
	if _plot_note_panel != null:
		_plot_note_panel.visible = false


func _update_place_tag_overlay() -> void:
	if _place_tag_panel == null or _camera == null:
		return
	var lit_id: String = _get_highlighted_place_id()
	if lit_id.is_empty() or _state != NavState.OVERVIEW or (_lighting_popover != null and _lighting_popover.visible):
		_place_tag_panel.visible = false
		return

	var idx: int = _find_place_index(lit_id)
	if idx < 0 or not _place_label_points.has(lit_id):
		_place_tag_panel.visible = false
		return

	var def: Dictionary = PLACE_DEFS[idx]
	_place_tag_title.text = String(def["title"])
	_place_tag_sub.text = String(def["subtitle"])
	_place_tag_panel.visible = true
	_place_tag_panel.reset_size()

	var world_pt: Vector3 = _place_label_points[lit_id] as Vector3
	if _camera.is_position_behind(world_pt):
		_place_tag_panel.visible = false
		return
	var scr: Vector2 = _camera.unproject_position(world_pt)
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var tag_sz: Vector2 = _place_tag_panel.size
	var px: float = clampf(scr.x - tag_sz.x * 0.5, 22.0, maxf(22.0, vp_sz.x - tag_sz.x - 22.0))
	var py: float = clampf(scr.y - tag_sz.y - 12.0, 74.0, maxf(74.0, vp_sz.y - tag_sz.y - 68.0))
	_place_tag_panel.position = Vector2(px, py)


func _update_bottom_hint() -> void:
	if _bottom_hint_lbl == null:
		return
	if _state == NavState.AT_PLACE:
		_bottom_hint_lbl.text = "Enter / A choose  •  Esc / B return to castle overview"
		return
	var lit_id: String = _get_highlighted_place_id()
	if not lit_id.is_empty():
		var idx: int = _find_place_index(lit_id)
		var pname: String = String(PLACE_DEFS[idx]["title"]) if idx >= 0 else lit_id
		_bottom_hint_lbl.text = "‹  %s  ›   •   Click or Enter / A to visit   •   ← / → browse" % pname
	else:
		_bottom_hint_lbl.text = "Point & click a place to visit  •  ← / → browse  •  Enter / A visit  •  Esc / B back"


func _sync_cursor_shape() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var want_hand: bool = (_state == NavState.OVERVIEW and not _hovered_place_id.is_empty() and not _is_any_modal_or_popover_open())
	DisplayServer.cursor_set_shape(DisplayServer.CURSOR_POINTING_HAND if want_hand else DisplayServer.CURSOR_ARROW)


# =============================================================================
# Callbacks & Helpers
# =============================================================================
func _on_main_menu_pressed() -> void:
	if _is_transitioning:
		return
	_close_lighting_popover()
	_hide_place_overlays()
	_state = NavState.OVERVIEW
	_active_place_id = ""
	_sync_cursor_shape()
	CastleNav.clear_return_hub()
	CastleNav.clear_pending_requests()
	SoloRace.clear_pending_solo_race_launch()
	last_transition_target = MAIN_MENU_SCENE
	last_transition_detail = {"source": "main_menu_button"}
	if suppress_scene_transitions:
		return
	_is_transitioning = true
	var err: Error = RoyalLoadingScreen.change_to(get_tree(), MAIN_MENU_SCENE)
	if err != OK:
		var fallback_err: Error = get_tree().change_scene_to_file(MAIN_MENU_SCENE)
		if fallback_err != OK:
			_is_transitioning = false


func _on_gate_launch_race(mode_key: String) -> void:
	if mode_key == "solo":
		_transition_to_subscreen(ROYAL_PROVING_GROUNDS_SCENE, {"race_mode": "solo", "place_id": "place_gate"})
	elif mode_key == "tailor":
		_transition_to_subscreen(ROYAL_PROVING_GROUNDS_SCENE, {"race_mode": "tailor", "place_id": "place_gate"})
	else:
		_transition_to_subscreen(ROYAL_PROVING_GROUNDS_SCENE, {"race_mode": "proving", "place_id": "place_gate"})


func _on_toggle_lighting_popover() -> void:
	if _is_transitioning or _lighting_popover == null:
		return
	if _state == NavState.GLIDING_TO_PLACE:
		_hide_place_overlays()
		_active_place_id = ""
		_start_camera_glide_to("camera_main", NavState.GLIDING_TO_MAIN, GLIDE_TO_MAIN_SEC)
	_lighting_popover.visible = not _lighting_popover.visible
	if _lighting_popover.visible:
		_refresh_lighting_popover_styles()
		var active_idx: int = RoyalStageBackdrop.find_preset_index(_lighting.active_preset_id)
		if active_idx >= 0 and active_idx < _lighting_popover_btns.size():
			_lighting_popover_btns[active_idx].grab_focus()
	else:
		_restore_overlay_or_release_focus()
	_sync_cursor_shape()


func _close_lighting_popover() -> void:
	if _lighting_popover != null and _lighting_popover.visible:
		_lighting_popover.visible = false
		_restore_overlay_or_release_focus()
		_sync_cursor_shape()


func _restore_overlay_or_release_focus() -> void:
	if _gate_board_panel != null and _gate_board_panel.visible and _gate_btn_solo != null:
		_gate_btn_solo.grab_focus()
	elif _plot_note_panel != null and _plot_note_panel.visible and _plot_note_back_btn != null:
		_plot_note_back_btn.grab_focus()
	else:
		_release_ui_focus()


func _focus_top_bar_button(btn: Button) -> void:
	if btn != null and btn.visible:
		btn.grab_focus()


func _is_top_bar_focused() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var owner_ctrl: Control = vp.gui_get_focus_owner()
	return owner_ctrl != null and (owner_ctrl == _main_menu_btn or owner_ctrl == _lighting_pill_btn)


func _on_top_bar_btn_gui_input(event: InputEvent) -> void:
	if _is_any_modal_or_popover_open():
		return
	var is_down: bool = event.is_action_pressed("ui_down")
	if not is_down and event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		is_down = ke.pressed and not ke.echo and ke.keycode == KEY_DOWN
	if not is_down and event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		is_down = jb.pressed and jb.button_index == JOY_BUTTON_DPAD_DOWN
	if is_down:
		_release_ui_focus()
		get_viewport().set_input_as_handled()


func _on_select_lighting_preset(preset_id: String) -> void:
	_close_lighting_popover()
	apply_lighting_preset(preset_id, true)
	var pr: Dictionary = RoyalStageBackdrop.get_preset_by_index(RoyalStageBackdrop.find_preset_index(preset_id))
	_show_toast("Lighting set to %s" % String(pr.get("label", preset_id)))


func _on_graphics_settings_changed() -> void:
	apply_lighting_preset(_lighting.active_preset_id, false)


func _refresh_lighting_popover_styles() -> void:
	var active_idx: int = RoyalStageBackdrop.find_preset_index(_lighting.active_preset_id)
	for i: int in range(_lighting_popover_btns.size()):
		var b: Button = _lighting_popover_btns[i]
		if is_instance_valid(b):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, i == active_idx, _font_sans, 12)


func _release_ui_focus() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		var owner_ctrl: Control = vp.gui_get_focus_owner()
		if owner_ctrl != null:
			owner_ctrl.release_focus()


func _is_any_modal_or_popover_open() -> bool:
	if _lighting_popover != null and _lighting_popover.visible:
		return true
	if _gate_board_panel != null and _gate_board_panel.visible:
		return true
	if _plot_note_panel != null and _plot_note_panel.visible:
		return true
	return false


func _get_highlighted_place_id() -> String:
	if _state == NavState.GLIDING_TO_PLACE or _state == NavState.AT_PLACE:
		return _active_place_id
	if _state != NavState.OVERVIEW:
		return ""
	if not _hovered_place_id.is_empty():
		return _hovered_place_id
	return get_selected_place_id()


func _resolve_initial_lighting_preset() -> String:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null:
		var prof: Variant = sm.get("current_profile")
		if prof is PrincessProfile:
			var per_princess: String = (prof as PrincessProfile).castle_lighting_preset_id.strip_edges()
			if not per_princess.is_empty():
				return per_princess
	return CastleLightingController.DEFAULT_LIGHTING_PRESET_ID


func _format_princess_subtitle() -> String:
	var pname: String = "Princess Aurelia"
	var mode_lbl: String = "Free"
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null:
		var prof: Variant = sm.get("current_profile")
		if prof is PrincessProfile:
			var clean: String = (prof as PrincessProfile).princess_name.strip_edges()
			if not clean.is_empty():
				pname = clean
		if sm.has_method("is_standard_mode") and bool(sm.call("is_standard_mode")):
			mode_lbl = "Standard"
	return "%s  •  %s Mode" % [pname, mode_lbl]


func _find_place_index(place_id: String) -> int:
	for i: int in range(PLACE_DEFS.size()):
		if String(PLACE_DEFS[i]["id"]) == place_id:
			return i
	return -1


func _find_node_3d_by_name(root: Node, target_name: String) -> Node3D:
	if root == null:
		return null
	if root.name == target_name and root is Node3D:
		return root as Node3D
	for ch: Node in root.get_children():
		var found: Node3D = _find_node_3d_by_name(ch, target_name)
		if found != null:
			return found
	return null


func _find_child_camera(root: Node) -> Camera3D:
	if root == null:
		return null
	if root is Camera3D:
		return root as Camera3D
	for ch: Node in root.get_children():
		var found: Camera3D = _find_child_camera(ch)
		if found != null:
			return found
	return null


func _collect_meshes(root: Node, out_list: Array[MeshInstance3D]) -> void:
	if root is MeshInstance3D:
		out_list.append(root as MeshInstance3D)
	for ch: Node in root.get_children():
		_collect_meshes(ch, out_list)


func _compute_world_aabb(root: Node3D) -> AABB:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	var first: bool = true
	var merged: AABB = AABB()
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var wb: AABB = _transform_aabb(mi.global_transform, mi.get_aabb())
		if first:
			merged = wb
			first = false
		else:
			merged = merged.merge(wb)
	if first:
		return AABB(root.global_position - Vector3.ONE * 0.5, Vector3.ONE)
	return merged


func _compute_place_label_world_pos(place_id: String, aabb: AABB, lift: float) -> Vector3:
	var center: Vector3 = aabb.get_center()
	if place_id == "place_courtyard":
		# Anchor courtyard tag cleanly over the central cobbled plaza in front of the porch
		return Vector3(0.35, 1.85, 2.2)
	return Vector3(center.x, aabb.end.y + lift * 0.25, center.z)


static func _transform_aabb(xf: Transform3D, box: AABB) -> AABB:
	var min_v: Vector3 = xf * box.get_endpoint(0)
	var max_v: Vector3 = min_v
	for i: int in range(1, 8):
		var p: Vector3 = xf * box.get_endpoint(i)
		min_v = min_v.min(p)
		max_v = max_v.max(p)
	return AABB(min_v, (max_v - min_v).max(Vector3(0.05, 0.05, 0.05)))


func _load_fonts() -> void:
	if ResourceLoader.exists(FONT_SERIF_PATH):
		_font_serif = ResourceLoader.load(FONT_SERIF_PATH) as Font
	if ResourceLoader.exists(FONT_SANS_PATH):
		_font_sans = ResourceLoader.load(FONT_SANS_PATH) as Font


func _art(fname: String) -> Texture2D:
	if _art_cache.has(fname):
		return _art_cache[fname] as Texture2D
	var path: String = UI_ART_DIR.path_join(fname)
	var tex: Texture2D = ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null
	_art_cache[fname] = tex
	return tex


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
