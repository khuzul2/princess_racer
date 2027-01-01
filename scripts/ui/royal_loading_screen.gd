class_name RoyalLoadingScreen
extends CanvasLayer

## Full-screen Refined Royal Glass loading overlay with monotonic progress bar,
## non-blocking threaded scene loading, and time-budgeted staged build support.

signal finished

const NODE_NAME: String = "RoyalLoadingScreen"
const LAYER_INDEX: int = 120
const YIELD_BUDGET_USEC: int = 100000 # ~100 ms per frame slice
const SETTLE_FRAMES: int = 3
const STALL_LIMIT_USEC: int = 30000000 # a build that stops reporting has failed
const FADE_OUT_DURATION_SEC: float = 0.25

const FONT_SERIF_PATH: String = "res://scenes/ui/fonts/Cinzel-Bold.ttf"
const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"
const CREST_TEX_PATH: String = "res://scenes/ui/art/logo_winged_royal_crest.png"

const DESTINATION_TITLES: Dictionary = {
	"royal_proving_grounds": "Royal Proving Grounds",
	"character_creator": "Royal Persona",
	"mounts_configurator": "Royal Stables",
	"castle_screen": "My Castle",
	"main_menu": "Main Menu",
}

var _root_ctrl: Control = null
var _glow_rect: TextureRect = null
var _crest_rect: TextureRect = null
var _diamond_rect: TextureRect = null
var _title_label: Label = null
var _step_label: Label = null
var _percent_label: Label = null
var _progress_bar: ProgressBar = null
var _shimmer_rect: TextureRect = null
var _footer_label: Label = null

var _destination_name: String = "Loading"
var _progress: float = 0.0
var _stage_base: float = 0.0
var _stage_span: float = 0.0
var _anim_time: float = 0.0
var _last_yield_usec: int = 0

var _staging_active: bool = false
var _scene_building: bool = false
var _scene_build_done: bool = false
var _is_fading_out: bool = false
var _target_scene: Node = null


static func get_active(tree: SceneTree) -> RoyalLoadingScreen:
	if tree == null or tree.root == null:
		return null
	var node: Node = tree.root.get_node_or_null(NODE_NAME)
	if node is RoyalLoadingScreen and not node.is_queued_for_deletion():
		var scr: RoyalLoadingScreen = node as RoyalLoadingScreen
		if scr._staging_active and not scr._is_fading_out:
			return scr
	return null


static func is_active(tree: SceneTree) -> bool:
	if tree == null or tree.root == null:
		return false
	var node: Node = tree.root.get_node_or_null(NODE_NAME)
	return node is RoyalLoadingScreen and not node.is_queued_for_deletion()


static func resolve_destination_name(scene_path: String) -> String:
	var base: String = scene_path.get_file().get_basename().to_snake_case()
	if DESTINATION_TITLES.has(base):
		return String(DESTINATION_TITLES[base])
	var pretty: String = base.replace("_", " ").capitalize()
	return pretty if not pretty.is_empty() else "Royal Tournament"


static func change_to(tree: SceneTree, scene_path: String) -> Error:
	if tree == null or scene_path.is_empty():
		return ERR_INVALID_PARAMETER

	# Headless tools and validators keep synchronous change_scene_to_file behavior.
	if DisplayServer.get_name() == "headless":
		var resolved_h: String = CastleNav.peek_resolved_scene_path(scene_path)
		var used_hub_h: bool = (resolved_h != scene_path)
		var st_h: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(resolved_h)
		var err_h: Error = ERR_CANT_OPEN
		if st_h == ResourceLoader.THREAD_LOAD_LOADED:
			var packed_h: PackedScene = ResourceLoader.load_threaded_get(resolved_h) as PackedScene
			if packed_h != null:
				err_h = tree.change_scene_to_packed(packed_h)
		if err_h != OK:
			err_h = tree.change_scene_to_file(resolved_h)
		if err_h == OK and used_hub_h and CastleNav.get_return_hub() == resolved_h:
			CastleNav.clear_return_hub()
		return err_h

	# Ignore duplicate transition requests (e.g. double clicks) while a loading screen is active.
	if is_active(tree):
		var old: RoyalLoadingScreen = tree.root.get_node(NODE_NAME) as RoyalLoadingScreen
		if not old._is_fading_out:
			return OK
		# The last screen is only fading away: drop it, so that this change is not lost.
		old._staging_active = false
		old.finished.emit()
		tree.root.remove_child(old)
		old.queue_free()

	var resolved_path: String = CastleNav.peek_resolved_scene_path(scene_path)
	var used_return_hub: bool = (resolved_path != scene_path)

	var screen: RoyalLoadingScreen = RoyalLoadingScreen.new()
	screen.name = NODE_NAME
	screen.layer = LAYER_INDEX
	screen.process_mode = Node.PROCESS_MODE_ALWAYS
	screen._destination_name = resolve_destination_name(resolved_path)
	screen._staging_active = true
	screen._last_yield_usec = Time.get_ticks_usec()
	tree.root.add_child(screen)
	screen._run_transition(resolved_path, used_return_hub)
	return OK


static func attach_for_boot(tree: SceneTree, scene_path: String, owner_scene: Node) -> RoyalLoadingScreen:
	if tree == null or tree.root == null or DisplayServer.get_name() == "headless":
		return null
	if is_active(tree):
		return get_active(tree)
	var screen: RoyalLoadingScreen = RoyalLoadingScreen.new()
	screen.name = NODE_NAME
	screen.layer = LAYER_INDEX
	screen.process_mode = Node.PROCESS_MODE_ALWAYS
	screen._destination_name = resolve_destination_name(scene_path)
	screen._staging_active = true
	screen._scene_building = true
	screen._scene_build_done = false
	screen._target_scene = owner_scene
	screen._last_yield_usec = Time.get_ticks_usec()
	tree.root.add_child(screen)
	return screen


func _ready() -> void:
	_build_ui()
	_set_progress(0.0)
	_set_step_text("Preparing %s..." % _destination_name)
	_last_yield_usec = Time.get_ticks_usec()


func _input(event: InputEvent) -> void:
	# Also during the fade: the player cannot see yet what a key would do.
	if not _staging_active:
		return
	if event is InputEventKey or event is InputEventMouse or event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventAction or event is InputEventScreenTouch or event is InputEventScreenDrag:
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func _process(delta: float) -> void:
	_anim_time += clampf(delta, 0.0, 0.1)
	if _glow_rect != null:
		_glow_rect.modulate.a = 0.78 + 0.22 * sin(_anim_time * 1.9)
	if _crest_rect != null:
		_crest_rect.modulate.a = 0.92 + 0.08 * sin(_anim_time * 2.4 + 0.6)
	if _diamond_rect != null:
		_diamond_rect.pivot_offset = _diamond_rect.size * 0.5
		_diamond_rect.rotation = _anim_time * 1.25
	if _shimmer_rect != null and _progress_bar != null:
		var bar_w: float = maxf(1.0, _progress_bar.size.x)
		var fill_w: float = bar_w * _progress
		var shim_w: float = _shimmer_rect.size.x
		var cycle: float = fposmod(_anim_time * 0.72, 1.0)
		_shimmer_rect.position.x = lerpf(-shim_w, maxf(fill_w, 24.0), cycle)
		_shimmer_rect.visible = fill_w > 6.0


func _exit_tree() -> void:
	get_viewport().disable_3d = false


func present_first_frame() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	_last_yield_usec = Time.get_ticks_usec()


func begin_scene_build(scene_node: Node) -> void:
	_target_scene = scene_node
	_scene_building = true
	_scene_build_done = false
	_last_yield_usec = Time.get_ticks_usec()
	# The screen covers everything: not drawing the half-built 3D world makes each
	# frame of the build cheap.
	get_viewport().disable_3d = true


func finish_scene_build(start_boot_finalize: bool = false) -> void:
	_scene_building = false
	_scene_build_done = true
	if is_inside_tree():
		get_viewport().disable_3d = false
	if start_boot_finalize:
		_finalize_and_fade_out()


func should_yield() -> bool:
	if not _staging_active or _is_fading_out or DisplayServer.get_name() == "headless" or not is_inside_tree():
		return false
	return (Time.get_ticks_usec() - _last_yield_usec) >= YIELD_BUDGET_USEC


func yield_frame() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	_last_yield_usec = Time.get_ticks_usec()


func set_stage(step_text: String, progress_from: float, progress_to: float = -1.0) -> void:
	_set_step_text(step_text)
	_stage_base = clampf(progress_from, 0.0, 1.0)
	if progress_to >= 0.0:
		_stage_span = maxf(0.0, clampf(progress_to, 0.0, 1.0) - _stage_base)
	else:
		_stage_span = 0.0
	_set_progress(_stage_base)


func set_stage_fraction(fraction: float) -> void:
	if _stage_span <= 0.0:
		return
	_set_progress(_stage_base + _stage_span * clampf(fraction, 0.0, 1.0))


func _set_step_text(step_text: String) -> void:
	if _step_label != null:
		_step_label.text = step_text


func _set_progress(value: float) -> void:
	var clamped: float = clampf(value, 0.0, 1.0)
	if clamped < _progress:
		return
	_progress = clamped
	if _progress_bar != null:
		_progress_bar.value = _progress * 100.0
	if _percent_label != null:
		_percent_label.text = "%d%%" % int(roundf(_progress * 100.0))


func _run_transition(scene_path: String, consume_return_hub: bool = false) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Draw at least one full frame of the loading screen before starting any heavy work.
	await present_first_frame()
	if not is_inside_tree():
		return

	var tree: SceneTree = get_tree()
	var old_scene: Node = tree.current_scene
	var is_grounds: bool = scene_path.get_file().get_basename().to_snake_case() == "royal_proving_grounds"
	var load_weight: float = 0.08 if is_grounds else 0.25

	_set_step_text("Loading %s..." % _destination_name)
	var packed: PackedScene = null
	var st: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(scene_path)
	if st == ResourceLoader.THREAD_LOAD_LOADED:
		packed = ResourceLoader.load_threaded_get(scene_path) as PackedScene
		_set_progress(load_weight)
	elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		packed = await _poll_threaded_load(scene_path, load_weight)
	else:
		var req_err: Error = ResourceLoader.load_threaded_request(scene_path, "PackedScene", false)
		if req_err != OK:
			_abort_with_error(old_scene, "Failed to load %s (error %d)" % [_destination_name, req_err])
			return
		packed = await _poll_threaded_load(scene_path, load_weight)

	if not is_inside_tree():
		return
	if packed == null:
		_abort_with_error(old_scene, "Failed to load %s." % _destination_name)
		return

	_set_step_text("Entering %s..." % _destination_name)
	_set_progress(load_weight)
	await yield_frame()
	if not is_inside_tree():
		return

	_scene_building = false
	_scene_build_done = false
	_target_scene = null
	var change_err: Error = tree.change_scene_to_packed(packed)
	if change_err != OK:
		_abort_with_error(old_scene, "Could not switch to %s (error %d)" % [_destination_name, change_err])
		return
	if consume_return_hub and CastleNav.get_return_hub() == scene_path:
		CastleNav.clear_return_hub()

	# Wait for the new scene to become current_scene (change_scene_to_packed runs deferred).
	var wait_frames: int = 0
	while is_inside_tree() and (tree.current_scene == old_scene or tree.current_scene == null) and wait_frames < 120:
		await tree.process_frame
		wait_frames += 1
	if not is_inside_tree():
		return

	_last_yield_usec = Time.get_ticks_usec()
	if _target_scene == null:
		_target_scene = tree.current_scene

	# If the new scene uses staged _ready(), wait until it signals completion.
	while is_inside_tree() and _scene_building and not _scene_build_done:
		# A script error ends a staged _ready() for good: never keep the player here.
		if not is_instance_valid(_target_scene) or Time.get_ticks_usec() - _last_yield_usec > STALL_LIMIT_USEC:
			push_error("[RoyalLoadingScreen] %s did not finish building." % _destination_name)
			break
		await tree.process_frame

	await _finalize_and_fade_out()


func _poll_threaded_load(scene_path: String, max_progress: float) -> PackedScene:
	var progress_arr: Array = []
	while is_inside_tree():
		var st: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(scene_path, progress_arr)
		if not progress_arr.is_empty():
			var frac: float = clampf(float(progress_arr[0]), 0.0, 1.0)
			_set_progress(frac * max_progress)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_set_progress(max_progress)
			return ResourceLoader.load_threaded_get(scene_path) as PackedScene
		if st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			return null
		await get_tree().process_frame
		_last_yield_usec = Time.get_ticks_usec()
	return null


func _finalize_and_fade_out() -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	var cur: Node = _target_scene if is_instance_valid(_target_scene) else tree.current_scene

	# Wait for Proving Grounds 8-azimuth GPU warmup if present.
	if cur != null and is_instance_valid(cur) and cur.has_method("is_gpu_warmup_complete"):
		var warmup_guard: int = 0
		while is_inside_tree() and is_instance_valid(cur) and not bool(cur.call("is_gpu_warmup_complete")) and warmup_guard < 120:
			_set_step_text("Warming up shaders & lighting...")
			var frac_w: float = clampf(float(warmup_guard + 1) / 9.0, 0.0, 1.0)
			_set_progress(lerpf(0.92, 0.98, frac_w))
			await tree.process_frame
			warmup_guard += 1

	# Let a few real frames draw behind the screen before revealing the scene.
	_set_step_text("Ready")
	_set_progress(1.0)
	for _i: int in range(SETTLE_FRAMES):
		if not is_inside_tree():
			return
		await tree.process_frame

	_is_fading_out = true
	var fade_t0_usec: int = Time.get_ticks_usec()
	while is_inside_tree():
		var elapsed_sec: float = float(Time.get_ticks_usec() - fade_t0_usec) / 1000000.0
		var alpha: float = clampf(1.0 - elapsed_sec / FADE_OUT_DURATION_SEC, 0.0, 1.0)
		if _root_ctrl != null:
			_root_ctrl.modulate.a = alpha
		if elapsed_sec >= FADE_OUT_DURATION_SEC:
			break
		await tree.process_frame

	if not _staging_active:
		return # already dropped for a newer screen
	_staging_active = false
	finished.emit()
	if get_parent() != null:
		get_parent().remove_child(self)
	queue_free()


func _abort_with_error(old_scene: Node, msg: String) -> void:
	push_error("[RoyalLoadingScreen] %s" % msg)
	if old_scene != null and is_instance_valid(old_scene):
		if old_scene.has_method("_show_toast"):
			old_scene.call("_show_toast", msg)
		elif old_scene.has_method("_set_toast"):
			old_scene.call("_set_toast", msg)
	_staging_active = false
	_is_fading_out = true
	finished.emit()
	if get_parent() != null:
		get_parent().remove_child(self)
	queue_free()


func _build_ui() -> void:
	var font_serif: Font = ResourceLoader.load(FONT_SERIF_PATH) as Font if ResourceLoader.exists(FONT_SERIF_PATH) else null
	var font_sans: Font = ResourceLoader.load(FONT_SANS_PATH) as Font if ResourceLoader.exists(FONT_SANS_PATH) else null

	_root_ctrl = Control.new()
	_root_ctrl.name = "LoadingRoot"
	_root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root_ctrl)

	# 1. Calm full-opaque obsidian-plum vertical gradient backdrop.
	var bg_grad: Gradient = Gradient.new()
	bg_grad.offsets = PackedFloat32Array([0.0, 0.42, 0.78, 1.0])
	bg_grad.colors = PackedColorArray([
		Color(0.07, 0.04, 0.10, 1.0),
		Color(0.11, 0.06, 0.15, 1.0),
		Color(0.15, 0.07, 0.17, 1.0),
		Color(0.06, 0.03, 0.09, 1.0),
	])
	var bg_tex: GradientTexture2D = GradientTexture2D.new()
	bg_tex.gradient = bg_grad
	bg_tex.width = 64
	bg_tex.height = 512
	bg_tex.fill = GradientTexture2D.FILL_LINEAR
	bg_tex.fill_from = Vector2(0.5, 0.0)
	bg_tex.fill_to = Vector2(0.5, 1.0)

	var bg_rect: TextureRect = TextureRect.new()
	bg_rect.name = "OpaqueGradientBackdrop"
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_rect.texture = bg_tex
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
	bg_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_root_ctrl.add_child(bg_rect)

	# 2. Soft breathing radial royal aura behind the glass card.
	var rad_grad: Gradient = Gradient.new()
	rad_grad.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	rad_grad.colors = PackedColorArray([
		Color(0.46, 0.14, 0.28, 0.28),
		Color(0.84, 0.70, 0.44, 0.08),
		Color(0.08, 0.05, 0.11, 0.0),
	])
	var rad_tex: GradientTexture2D = GradientTexture2D.new()
	rad_tex.gradient = rad_grad
	rad_tex.width = 256
	rad_tex.height = 256
	rad_tex.fill = GradientTexture2D.FILL_RADIAL
	rad_tex.fill_from = Vector2(0.5, 0.46)
	rad_tex.fill_to = Vector2(0.95, 0.46)

	_glow_rect = TextureRect.new()
	_glow_rect.name = "AmbientRoyalGlow"
	_glow_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glow_rect.texture = rad_tex
	_glow_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_glow_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ctrl.add_child(_glow_rect)

	# 3. Centered Refined Royal Glass card.
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ctrl.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.name = "RoyalGlassLoadingCard"
	card.custom_minimum_size = Vector2(680.0, 0.0)
	card.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(42.0, 32.0, true))
	center.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	card.add_child(vbox)

	# Crest emblem (uses canonical coat-of-arms art when available).
	if ResourceLoader.exists(CREST_TEX_PATH):
		var crest_tex: Texture2D = ResourceLoader.load(CREST_TEX_PATH) as Texture2D
		if crest_tex != null:
			_crest_rect = TextureRect.new()
			_crest_rect.name = "RoyalCrestEmblem"
			_crest_rect.texture = crest_tex
			_crest_rect.custom_minimum_size = Vector2(0.0, 92.0)
			_crest_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_crest_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_crest_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(_crest_rect)

	# Destination title in Cinzel-Bold champagne gold.
	_title_label = Label.new()
	_title_label.name = "DestinationLabel"
	_title_label.text = _destination_name
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_serif != null:
		_title_label.add_theme_font_override("font", font_serif)
	_title_label.add_theme_font_size_override("font_size", 30)
	_title_label.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_title_label.add_theme_color_override("font_shadow_color", Color(0.06, 0.02, 0.05, 0.85))
	_title_label.add_theme_constant_override("shadow_offset_y", 2)
	vbox.add_child(_title_label)

	# Gold hairline ornament with live-rotating heraldic diamond.
	var orn_row: HBoxContainer = HBoxContainer.new()
	orn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	orn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(orn_row)

	var left_line: ColorRect = ColorRect.new()
	left_line.color = RoyalAtelierThemeBuilder.GLASS_BORDER
	left_line.custom_minimum_size = Vector2(180.0, 1.0)
	left_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	orn_row.add_child(left_line)

	_diamond_rect = TextureRect.new()
	_diamond_rect.name = "HeraldicDiamond"
	_diamond_rect.texture = RoyalAtelierThemeBuilder.get_diamond_grabber(
		RoyalAtelierThemeBuilder.GLASS_GOLD_LINE,
		RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BG
	)
	_diamond_rect.custom_minimum_size = Vector2(16.0, 16.0)
	_diamond_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_diamond_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_diamond_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	orn_row.add_child(_diamond_rect)

	var right_line: ColorRect = ColorRect.new()
	right_line.color = RoyalAtelierThemeBuilder.GLASS_BORDER
	right_line.custom_minimum_size = Vector2(180.0, 1.0)
	right_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	orn_row.add_child(right_line)

	# Step text + percentage readout row.
	var info_row: HBoxContainer = HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 12)
	vbox.add_child(info_row)

	_step_label = Label.new()
	_step_label.name = "StepLabel"
	_step_label.text = "Loading..."
	_step_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if font_sans != null:
		_step_label.add_theme_font_override("font", font_sans)
	_step_label.add_theme_font_size_override("font_size", 14)
	_step_label.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	info_row.add_child(_step_label)

	_percent_label = Label.new()
	_percent_label.name = "PercentLabel"
	_percent_label.text = "0%"
	_percent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_percent_label.custom_minimum_size = Vector2(56.0, 0.0)
	if font_serif != null:
		_percent_label.add_theme_font_override("font", font_serif)
	_percent_label.add_theme_font_size_override("font_size", 15)
	_percent_label.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	info_row.add_child(_percent_label)

	# Progress bar with champagne-gold fill and subtle moving shimmer highlight.
	var bar_holder: Control = Control.new()
	bar_holder.custom_minimum_size = Vector2(0.0, 14.0)
	bar_holder.clip_contents = true
	vbox.add_child(bar_holder)

	_progress_bar = ProgressBar.new()
	_progress_bar.name = "ProgressBar"
	_progress_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false

	var bar_bg: StyleBoxFlat = StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.06, 0.04, 0.09, 0.94)
	bar_bg.border_color = RoyalAtelierThemeBuilder.GLASS_BORDER
	bar_bg.set_border_width_all(1)
	bar_bg.set_corner_radius_all(7)
	_progress_bar.add_theme_stylebox_override("background", bar_bg)

	var bar_fill: StyleBoxFlat = StyleBoxFlat.new()
	bar_fill.bg_color = RoyalAtelierThemeBuilder.GLASS_GOLD_LINE
	bar_fill.set_corner_radius_all(6)
	_progress_bar.add_theme_stylebox_override("fill", bar_fill)
	bar_holder.add_child(_progress_bar)

	var shim_grad: Gradient = Gradient.new()
	shim_grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	shim_grad.colors = PackedColorArray([
		Color(1.0, 0.98, 0.90, 0.0),
		Color(1.0, 0.98, 0.90, 0.55),
		Color(1.0, 0.98, 0.90, 0.0),
	])
	var shim_tex: GradientTexture2D = GradientTexture2D.new()
	shim_tex.gradient = shim_grad
	shim_tex.width = 96
	shim_tex.height = 8
	shim_tex.fill = GradientTexture2D.FILL_LINEAR
	shim_tex.fill_from = Vector2(0.0, 0.5)
	shim_tex.fill_to = Vector2(1.0, 0.5)

	_shimmer_rect = TextureRect.new()
	_shimmer_rect.name = "ProgressShimmer"
	_shimmer_rect.texture = shim_tex
	_shimmer_rect.size = Vector2(96.0, 14.0)
	_shimmer_rect.position = Vector2(-96.0, 0.0)
	_shimmer_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shimmer_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_shimmer_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shimmer_rect.visible = false
	bar_holder.add_child(_shimmer_rect)

	# Quiet muted footer subtitle.
	_footer_label = Label.new()
	_footer_label.name = "FooterHint"
	_footer_label.text = "Princess Combat Racer"
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_sans != null:
		_footer_label.add_theme_font_override("font", font_sans)
	_footer_label.add_theme_font_size_override("font_size", 11)
	_footer_label.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	vbox.add_child(_footer_label)
