extends Node

const SETTINGS_CFG_PATH: String = "user://graphics_settings.cfg"
const SETTINGS_VERSION: int = 1
const REVERT_TIMEOUT_SEC: float = 15.0

enum QualityPreset {
	LOW = 0,
	MEDIUM = 1,
	HIGH = 2,
	ULTRA = 3,
	CUSTOM = 4,
}

enum WindowMode {
	EXCLUSIVE_FULLSCREEN = 0,
	WINDOWED_FULLSCREEN = 1,
	WINDOWED = 2,
}

enum VSyncOption {
	OFF = 0,
	ON = 1,
	ADAPTIVE = 2,
}

enum AntiAliasingMode {
	OFF = 0,
	FXAA = 1,
	MSAA_2X = 2,
	MSAA_4X_FXAA = 3,
}

enum UpscalerMode {
	BILINEAR = 0,
	FSR2 = 1,
}

enum ShadowQuality {
	OFF = 0,
	LOW_1024 = 1,
	MEDIUM_2048 = 2,
	HIGH_4096 = 3,
	ULTRA_4096_SOFT = 4,
}

enum ClothLodTier {
	LOW_18M = 0,
	MEDIUM_28M = 1,
	HIGH_35M = 2,
	ULTRA_45M = 3,
}

enum BloomQuality {
	OFF = 0,
	BALANCED = 1,
	CINEMA = 2,
}

enum PerfOverlayMode {
	OFF = 0,
	FPS_ONLY = 1,
	FPS_AND_MS = 2,
}

enum AnimeShaderStyle {
	ROYAL_ATELIER = 0,
	SAKUGA_90S = 1,
	MODERN = 2,
	WATERCOLOR = 3,
	DRAMATIC = 4,
}

enum HalftoneMode {
	OFF = 0,
	MANGA_HALFTONE = 1,
	MANGA_HATCH = 2,
}

enum OutlineMode {
	OFF = 0,
	IRO_TRACE = 1,
	DARK_GENGA = 2,
	BOLD_COMIC = 3,
}

enum OpticalProfile {
	CRISP_ATELIER = 0,
	NIKKI_DREAM = 1,
	SHINKAI_CINEMA = 2,
	CUSTOM = 3,
}

enum PaintStrokesStyle {
	SOFT_DABS = 0,
	BRUSH_STROKES = 1,
	CRISP_PATCHES = 2,
}

enum DistantForestMode {
	FULL_DETAIL_FAR = 0,
	VALLEY_ONLY = 1,
	VALLEY_AND_HILLS = 2,
}

enum StageBackdropMode {
	CLASSIC_2D = 0,
	DEPTH_PARALLAX_B1 = 1,
	HYBRID_3D_B2 = 2,
}

signal preset_changed(preset: QualityPreset)
signal graphics_settings_changed()
signal display_revert_tick(seconds_left: int)
signal display_revert_resolved(kept: bool)

const SPRING_LOD_DISABLE_DISTANCE_M: float = 35.0
const SPRING_LOD_HYSTERESIS_M: float = 2.0

const STANDARD_RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1080),
	Vector2i(2560, 1440),
	Vector2i(3440, 1440),
	Vector2i(3840, 2160),
]

const MAX_FPS_OPTIONS: Array[int] = [0, 60, 120, 144, 240]
const RENDER_SCALE_OPTIONS: Array[float] = [0.50, 0.67, 0.75, 0.85, 1.00]

# Display State (Default: Windowed Fullscreen / Borderless)
var window_mode: WindowMode = WindowMode.WINDOWED_FULLSCREEN
var resolution: Vector2i = Vector2i(1920, 1080)
var monitor_index: int = 0
var vsync_option: VSyncOption = VSyncOption.ON
var max_fps: int = 0

# Render Quality State (Default: High)
var current_preset: QualityPreset = QualityPreset.HIGH
var aa_mode: AntiAliasingMode = AntiAliasingMode.MSAA_4X_FXAA
var render_scale_3d: float = 1.00
var upscaler_mode: UpscalerMode = UpscalerMode.BILINEAR
var shadow_quality: ShadowQuality = ShadowQuality.HIGH_4096
var cloth_lod_tier: ClothLodTier = ClothLodTier.HIGH_35M
var bloom_quality: BloomQuality = BloomQuality.BALANCED
var perf_overlay_mode: PerfOverlayMode = PerfOverlayMode.OFF

# 3-Layer Composable Anime Shader State (Gate 1 Locked Defaults)
var anime_shader_style: AnimeShaderStyle = AnimeShaderStyle.ROYAL_ATELIER
var anime_halftone_mode: HalftoneMode = HalftoneMode.OFF
var anime_halftone_strength: float = 0.50
var anime_halftone_scale: float = 1.00
var anime_outline_mode: OutlineMode = OutlineMode.IRO_TRACE
var anime_outline_strength: float = 1.00

# V5.1 Optical Lens, Pro-Mist Soft Glow & Gradual Aerial Haze State (Option B: Nikki Dream Default)
var optical_profile: OpticalProfile = OpticalProfile.NIKKI_DREAM
var soft_glow_strength: float = 1.00
var atmospheric_haze_strength: float = 1.00
var dof_blur_strength: float = 1.00
var dof_focus_distance_m: float = 24.0
var dof_transition_span_m: float = 165.0
var paint_strokes_strength: float = 1.00 # dabs of paint on distant things, see PaintStrokes3D
var paint_strokes_from_m: float = 24.0
var paint_strokes_span_m: float = 165.0
var paint_strokes_style: PaintStrokesStyle = PaintStrokesStyle.SOFT_DABS

# World & Stage Rendering Settings (Locked Gate Defaults: Clouds ON, Trees in Valley and Hills, Stage Option B1)
var volumetric_clouds_enabled: bool = true
var distant_forest_mode: DistantForestMode = DistantForestMode.VALLEY_AND_HILLS
var stage_backdrop_mode: StageBackdropMode = StageBackdropMode.DEPTH_PARALLAX_B1

var _tracked_spring_simulators: Array[Node3D] = []
var _is_cli_automated: bool = false

# 15-Second Display Revert Safety State
var _revert_pending: bool = false
var _revert_timer_sec: float = 0.0
var _revert_last_whole_sec: int = -1
var _prev_window_mode: WindowMode = WindowMode.WINDOWED_FULLSCREEN
var _prev_resolution: Vector2i = Vector2i(1920, 1080)
var _prev_monitor_index: int = 0

# Global Floating Performance Overlay (Layer 120)
var _perf_layer: CanvasLayer = null
var _perf_panel: PanelContainer = null
var _perf_label: Label = null
var _smoothed_fps: float = 60.0
var _smoothed_ms: float = 16.6


func _ready() -> void:
	RoyalInputBindings.ensure_registered()
	_is_cli_automated = is_automated_cli_session()
	if not _is_cli_automated:
		var native_sz: Vector2i = _get_safe_screen_size(0)
		if native_sz.x >= 640 and native_sz.y >= 480:
			resolution = native_sz
		if FileAccess.file_exists(SETTINGS_CFG_PATH):
			load_settings(SETTINGS_CFG_PATH, true)
		else:
			_populate_subsettings_from_preset(QualityPreset.HIGH)
			apply_all_settings(true, false)
		_build_perf_overlay()
	else:
		_populate_subsettings_from_preset(current_preset)
		_apply_render_quality_to_engine()
		_apply_shader_globals_to_engine()


func _exit_tree() -> void:
	ContinuumClothGpuSolver.cleanup_shared_pipeline()


func _process(delta: float) -> void:
	_update_spring_bone_lod()
	if _revert_pending:
		_revert_timer_sec -= delta
		var whole_sec: int = maxi(0, int(ceilf(_revert_timer_sec)))
		if whole_sec != _revert_last_whole_sec:
			_revert_last_whole_sec = whole_sec
			display_revert_tick.emit(whole_sec)
		if _revert_timer_sec <= 0.0:
			revert_display_change()
	if _perf_panel != null and _perf_panel.visible and delta > 0.0002:
		var inst_fps: float = clampf(1.0 / delta, 1.0, 500.0)
		var inst_ms: float = clampf(delta * 1000.0, 0.5, 250.0)
		_smoothed_fps = lerpf(_smoothed_fps, inst_fps, 0.16)
		_smoothed_ms = lerpf(_smoothed_ms, inst_ms, 0.16)
		if perf_overlay_mode == PerfOverlayMode.FPS_ONLY:
			_perf_label.text = "%d FPS" % int(roundf(_smoothed_fps))
		else:
			_perf_label.text = "%d FPS  •  %.1f ms" % [int(roundf(_smoothed_fps)), _smoothed_ms]


func is_automated_cli_session() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	for arg: String in OS.get_cmdline_args():
		if arg == "--headless" or arg == "--quit" or arg == "--script" or arg == "-s" or arg.begins_with("--import"):
			return true
	for uarg: String in OS.get_cmdline_user_args():
		if (
			uarg == "--quit"
			or uarg == "--quit-after-capture"
			or uarg == "--start-creator"
			or uarg == "--start-mounts"
			or uarg == "--start-training"
			or uarg.begins_with("--mode=")
			or uarg.begins_with("--diag=")
		):
			return true
	return false


# =============================================================================
# Labels & Available Display Resolutions
# =============================================================================
func get_preset_label(preset: QualityPreset = current_preset) -> String:
	match preset:
		QualityPreset.LOW:
			return "Low (FXAA)"
		QualityPreset.MEDIUM:
			return "Medium (MSAA 2x)"
		QualityPreset.HIGH:
			return "High (MSAA 4x)"
		QualityPreset.ULTRA:
			return "Ultra (MSAA 4x + Glow)"
		QualityPreset.CUSTOM:
			return "Custom"
	return "High (MSAA 4x)"


func get_preset_short_label(preset: QualityPreset = current_preset) -> String:
	match preset:
		QualityPreset.LOW:
			return "Low"
		QualityPreset.MEDIUM:
			return "Medium"
		QualityPreset.HIGH:
			return "High"
		QualityPreset.ULTRA:
			return "Ultra"
		QualityPreset.CUSTOM:
			return "Custom"
	return "High"


func get_window_mode_label(wm: int) -> String:
	match wm:
		WindowMode.EXCLUSIVE_FULLSCREEN:
			return "Fullscreen"
		WindowMode.WINDOWED_FULLSCREEN:
			return "Windowed Fullscreen"
		WindowMode.WINDOWED:
			return "Windowed"
	return "Windowed Fullscreen"


func get_anime_style_label(st: int) -> String:
	match st:
		AnimeShaderStyle.ROYAL_ATELIER:
			return "Royal Atelier"
		AnimeShaderStyle.SAKUGA_90S:
			return "90s Sakuga"
		AnimeShaderStyle.MODERN:
			return "Modern"
		AnimeShaderStyle.WATERCOLOR:
			return "Watercolor"
		AnimeShaderStyle.DRAMATIC:
			return "Dramatic"
	return "Royal Atelier"


func get_halftone_mode_label(hm: int) -> String:
	match hm:
		HalftoneMode.OFF:
			return "No Halftone"
		HalftoneMode.MANGA_HALFTONE:
			return "Manga Halftone"
		HalftoneMode.MANGA_HATCH:
			return "Manga Hatch"
	return "No Halftone"


func get_outline_mode_label(om: int) -> String:
	match om:
		OutlineMode.OFF:
			return "Off"
		OutlineMode.IRO_TRACE:
			return "Iro-Trace"
		OutlineMode.DARK_GENGA:
			return "Dark Genga"
		OutlineMode.BOLD_COMIC:
			return "Bold Comic"
	return "Iro-Trace"


func get_optical_profile_label(op: int) -> String:
	match op:
		OpticalProfile.CRISP_ATELIER:
			return "Crisp Atelier"
		OpticalProfile.NIKKI_DREAM:
			return "Nikki Dream"
		OpticalProfile.SHINKAI_CINEMA:
			return "Shinkai Cinema"
		OpticalProfile.CUSTOM:
			return "Custom Optics"
	return "Nikki Dream"


func get_paint_strokes_style_label(style: int) -> String:
	match style:
		PaintStrokesStyle.SOFT_DABS:
			return "Soft Dabs"
		PaintStrokesStyle.BRUSH_STROKES:
			return "Brush Strokes"
		PaintStrokesStyle.CRISP_PATCHES:
			return "Crisp Patches"
	return "Soft Dabs"


func get_distant_forest_mode_label(mode: int) -> String:
	match mode:
		DistantForestMode.FULL_DETAIL_FAR:
			return "Full Detail Far Out"
		DistantForestMode.VALLEY_ONLY:
			return "Valley Only"
		DistantForestMode.VALLEY_AND_HILLS:
			return "Valley and Hills"
	return "Valley and Hills"


func get_stage_backdrop_mode_label(mode: int) -> String:
	match mode:
		StageBackdropMode.CLASSIC_2D:
			return "Classic 2D"
		StageBackdropMode.DEPTH_PARALLAX_B1:
			return "2.5D Bokeh (B1)"
		StageBackdropMode.HYBRID_3D_B2:
			return "Hybrid 3D (B2)"
	return "2.5D Bokeh (B1)"


func get_available_resolutions(screen_idx: int = monitor_index) -> Array[Vector2i]:
	var native_sz: Vector2i = _get_safe_screen_size(screen_idx)
	var list: Array[Vector2i] = []
	for r: Vector2i in STANDARD_RESOLUTIONS:
		if r.x <= native_sz.x and r.y <= native_sz.y:
			list.append(r)
	if not list.has(native_sz) and native_sz.x >= 640 and native_sz.y >= 480:
		list.append(native_sz)
	if not list.has(resolution) and resolution.x >= 640 and resolution.y >= 480:
		list.append(resolution)
	list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y
	)
	if list.is_empty():
		list.append(Vector2i(1920, 1080))
	return list


func get_monitor_count() -> int:
	if DisplayServer.get_name() == "headless":
		return 1
	return maxi(1, DisplayServer.get_screen_count())


func _get_safe_screen_size(screen_idx: int) -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return Vector2i(1920, 1080)
	var cnt: int = maxi(1, DisplayServer.get_screen_count())
	var idx: int = clampi(screen_idx, 0, cnt - 1)
	var sz: Vector2i = DisplayServer.screen_get_size(idx)
	if sz.x < 640 or sz.y < 480:
		return Vector2i(1920, 1080)
	return sz


func get_active_cloth_lod_distance_m() -> float:
	match cloth_lod_tier:
		ClothLodTier.LOW_18M:
			return 18.0
		ClothLodTier.MEDIUM_28M:
			return 28.0
		ClothLodTier.HIGH_35M:
			return 35.0
		ClothLodTier.ULTRA_45M:
			return 45.0
	return SPRING_LOD_DISABLE_DISTANCE_M


func are_directional_shadows_enabled() -> bool:
	return shadow_quality != ShadowQuality.OFF


# =============================================================================
# Preset & Individual Parameter Mutators
# =============================================================================
func cycle_preset() -> QualityPreset:
	var base_idx: int = int(current_preset)
	var next_index: int = 0 if base_idx >= 3 else (base_idx + 1)
	apply_preset(next_index as QualityPreset)
	return current_preset


func _populate_subsettings_from_preset(preset: QualityPreset) -> void:
	match preset:
		QualityPreset.LOW:
			aa_mode = AntiAliasingMode.FXAA
			render_scale_3d = 0.75
			upscaler_mode = UpscalerMode.FSR2
			shadow_quality = ShadowQuality.LOW_1024
			cloth_lod_tier = ClothLodTier.LOW_18M
			bloom_quality = BloomQuality.OFF
			optical_profile = OpticalProfile.CUSTOM
			soft_glow_strength = 0.0
			atmospheric_haze_strength = 0.65
			dof_blur_strength = 0.0
			dof_focus_distance_m = 45.0
			dof_transition_span_m = 200.0
			paint_strokes_strength = 0.0
			paint_strokes_from_m = 45.0
			paint_strokes_span_m = 200.0
		QualityPreset.MEDIUM:
			aa_mode = AntiAliasingMode.MSAA_2X
			render_scale_3d = 1.00
			upscaler_mode = UpscalerMode.BILINEAR
			shadow_quality = ShadowQuality.MEDIUM_2048
			cloth_lod_tier = ClothLodTier.MEDIUM_28M
			bloom_quality = BloomQuality.BALANCED
			_populate_optical_profile_values(OpticalProfile.CRISP_ATELIER)
		QualityPreset.HIGH:
			aa_mode = AntiAliasingMode.MSAA_4X_FXAA
			render_scale_3d = 1.00
			upscaler_mode = UpscalerMode.BILINEAR
			shadow_quality = ShadowQuality.HIGH_4096
			cloth_lod_tier = ClothLodTier.HIGH_35M
			bloom_quality = BloomQuality.BALANCED
			_populate_optical_profile_values(OpticalProfile.NIKKI_DREAM)
		QualityPreset.ULTRA:
			aa_mode = AntiAliasingMode.MSAA_4X_FXAA
			render_scale_3d = 1.00
			upscaler_mode = UpscalerMode.BILINEAR
			shadow_quality = ShadowQuality.ULTRA_4096_SOFT
			cloth_lod_tier = ClothLodTier.ULTRA_45M
			bloom_quality = BloomQuality.CINEMA
			_populate_optical_profile_values(OpticalProfile.NIKKI_DREAM)
		QualityPreset.CUSTOM:
			pass


func _populate_optical_profile_values(profile: OpticalProfile) -> void:
	optical_profile = profile
	match profile:
		OpticalProfile.CRISP_ATELIER:
			soft_glow_strength = 0.60
			atmospheric_haze_strength = 0.60
			dof_blur_strength = 0.55
			dof_focus_distance_m = 45.0
			dof_transition_span_m = 200.0
			paint_strokes_strength = 0.60
			paint_strokes_from_m = 45.0
			paint_strokes_span_m = 200.0
		OpticalProfile.NIKKI_DREAM:
			soft_glow_strength = 1.00
			atmospheric_haze_strength = 1.00
			dof_blur_strength = 1.00
			dof_focus_distance_m = 24.0
			dof_transition_span_m = 165.0
			paint_strokes_strength = 1.00
			paint_strokes_from_m = 24.0
			paint_strokes_span_m = 165.0
		OpticalProfile.SHINKAI_CINEMA:
			soft_glow_strength = 1.40
			atmospheric_haze_strength = 1.40
			dof_blur_strength = 1.45
			dof_focus_distance_m = 18.0
			dof_transition_span_m = 145.0
			paint_strokes_strength = 1.30
			paint_strokes_from_m = 18.0
			paint_strokes_span_m = 145.0
		OpticalProfile.CUSTOM:
			pass


func apply_preset(preset: QualityPreset, save_now: bool = true) -> void:
	current_preset = preset
	if preset != QualityPreset.CUSTOM:
		_populate_subsettings_from_preset(preset)
	_apply_render_quality_to_engine()
	if save_now and not _is_cli_automated:
		save_settings()
	preset_changed.emit(current_preset)
	graphics_settings_changed.emit()


func set_aa_mode(mode: AntiAliasingMode, save_now: bool = true) -> void:
	aa_mode = mode
	current_preset = QualityPreset.CUSTOM
	_apply_render_quality_to_engine()
	if save_now and not _is_cli_automated:
		save_settings()
	preset_changed.emit(current_preset)
	graphics_settings_changed.emit()


func set_render_scale_and_upscaler(scale_val: float, upscaler: UpscalerMode, save_now: bool = true) -> void:
	render_scale_3d = clampf(scale_val, 0.50, 1.00)
	upscaler_mode = upscaler
	current_preset = QualityPreset.CUSTOM
	_apply_render_quality_to_engine()
	if save_now and not _is_cli_automated:
		save_settings()
	preset_changed.emit(current_preset)
	graphics_settings_changed.emit()


func set_shadow_quality(sq: ShadowQuality, save_now: bool = true) -> void:
	shadow_quality = sq
	current_preset = QualityPreset.CUSTOM
	_apply_render_quality_to_engine()
	if save_now and not _is_cli_automated:
		save_settings()
	preset_changed.emit(current_preset)
	graphics_settings_changed.emit()


func set_directional_shadows_enabled(enabled: bool, save_now: bool = true) -> void:
	if enabled and shadow_quality == ShadowQuality.OFF:
		set_shadow_quality(ShadowQuality.HIGH_4096, save_now)
	elif not enabled and shadow_quality != ShadowQuality.OFF:
		set_shadow_quality(ShadowQuality.OFF, save_now)


func set_cloth_lod_tier(tier: ClothLodTier, save_now: bool = true) -> void:
	cloth_lod_tier = tier
	current_preset = QualityPreset.CUSTOM
	if save_now and not _is_cli_automated:
		save_settings()
	preset_changed.emit(current_preset)
	graphics_settings_changed.emit()


func set_bloom_quality(bq: BloomQuality, save_now: bool = true) -> void:
	bloom_quality = bq
	current_preset = QualityPreset.CUSTOM
	_apply_render_quality_to_engine()
	if save_now and not _is_cli_automated:
		save_settings()
	preset_changed.emit(current_preset)
	graphics_settings_changed.emit()


func set_perf_overlay_mode(mode: PerfOverlayMode, save_now: bool = true) -> void:
	perf_overlay_mode = mode
	_sync_perf_overlay_visibility()
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_vsync_and_fps(vsync: VSyncOption, fps_cap: int, save_now: bool = true) -> void:
	vsync_option = vsync
	max_fps = maxi(0, fps_cap)
	_apply_vsync_and_fps_to_engine()
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


# =============================================================================
# Composable Anime Shader Style, Halftone & Outline Mutators
# =============================================================================
func set_anime_shader_style(style: AnimeShaderStyle, save_now: bool = true) -> void:
	anime_shader_style = style
	_apply_shader_globals_to_engine()
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_anime_halftone(mode: HalftoneMode, strength: float = -1.0, save_now: bool = true, scale_val: float = -1.0) -> void:
	anime_halftone_mode = mode
	if strength >= 0.0:
		anime_halftone_strength = clampf(strength, 0.0, 1.0)
	if scale_val > 0.0:
		anime_halftone_scale = clampf(scale_val, 0.25, 2.0)
	_apply_shader_globals_to_engine()
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_anime_halftone_scale(scale_val: float, save_now: bool = true) -> void:
	anime_halftone_scale = clampf(scale_val, 0.25, 2.0)
	_apply_shader_globals_to_engine()
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_anime_outline(mode: OutlineMode, strength: float = -1.0, save_now: bool = true) -> void:
	anime_outline_mode = mode
	if strength >= 0.0:
		anime_outline_strength = clampf(strength, 0.0, 1.5)
	_apply_shader_globals_to_engine()
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


# =============================================================================
# V5.1 Optical Lens, Soft Pro-Mist Glow, Aerial Haze & Gradual Camera DoF Mutators
# =============================================================================
func set_optical_profile(profile: OpticalProfile, save_now: bool = true) -> void:
	_populate_optical_profile_values(profile)
	if soft_glow_strength > 0.01 and bloom_quality == BloomQuality.OFF:
		bloom_quality = BloomQuality.BALANCED
	_apply_render_quality_to_engine()
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_soft_glow_strength(val: float, save_now: bool = true) -> void:
	soft_glow_strength = clampf(val, 0.0, 2.0)
	if soft_glow_strength > 0.01 and bloom_quality == BloomQuality.OFF:
		bloom_quality = BloomQuality.BALANCED
	optical_profile = OpticalProfile.CUSTOM
	_sync_active_scene_lights_and_environments()
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_atmospheric_haze_strength(val: float, save_now: bool = true) -> void:
	atmospheric_haze_strength = clampf(val, 0.0, 2.0)
	optical_profile = OpticalProfile.CUSTOM
	_sync_active_scene_lights_and_environments()
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_dof_blur_strength(val: float, save_now: bool = true) -> void:
	dof_blur_strength = clampf(val, 0.0, 2.0)
	optical_profile = OpticalProfile.CUSTOM
	configure_dof_quality_on_rendering_server()
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_dof_focus_distance_m(dist_m: float, save_now: bool = true) -> void:
	dof_focus_distance_m = clampf(dist_m, 12.0, 160.0)
	optical_profile = OpticalProfile.CUSTOM
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_dof_transition_span_m(span_m: float, save_now: bool = true) -> void:
	dof_transition_span_m = clampf(span_m, 80.0, 320.0)
	optical_profile = OpticalProfile.CUSTOM
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_paint_strokes_strength(val: float, save_now: bool = true) -> void:
	paint_strokes_strength = clampf(val, 0.0, 2.0)
	optical_profile = OpticalProfile.CUSTOM
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_paint_strokes_from_m(dist_m: float, save_now: bool = true) -> void:
	paint_strokes_from_m = clampf(dist_m, 12.0, 160.0)
	optical_profile = OpticalProfile.CUSTOM
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_paint_strokes_span_m(span_m: float, save_now: bool = true) -> void:
	paint_strokes_span_m = clampf(span_m, 40.0, 320.0)
	optical_profile = OpticalProfile.CUSTOM
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


## No optical profile has a style of its own: a new style keeps the profile, and a new profile keeps the style.
func set_paint_strokes_style(style: int, save_now: bool = true) -> void:
	paint_strokes_style = clampi(style, 0, 2) as PaintStrokesStyle
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


# =============================================================================
# World & Stage Rendering Mutators (Clouds [F6], Distant Forests [F7], Stage Backdrop [F8])
# =============================================================================
func set_volumetric_clouds_enabled(enabled: bool, save_now: bool = true) -> void:
	volumetric_clouds_enabled = enabled
	_sync_active_scene_lights_and_environments()
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_distant_forest_mode(mode: int, save_now: bool = true) -> void:
	distant_forest_mode = clampi(mode, 0, 2) as DistantForestMode
	_sync_active_scene_lights_and_environments()
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func set_stage_backdrop_mode(mode: int, save_now: bool = true) -> void:
	stage_backdrop_mode = clampi(mode, 0, 2) as StageBackdropMode
	if save_now and not _is_cli_automated:
		save_settings()
	graphics_settings_changed.emit()


func configure_dof_quality_on_rendering_server() -> void:
	if DisplayServer.get_name() == "headless":
		return
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
	var q: RenderingServer.DOFBlurQuality = (
		RenderingServer.DOF_BLUR_QUALITY_HIGH
		if current_preset == QualityPreset.ULTRA
		else RenderingServer.DOF_BLUR_QUALITY_MEDIUM
	)
	RenderingServer.camera_attributes_set_dof_blur_quality(q, true)


# =============================================================================
# Display Mode & 15-Second Revert Safety Confirmation
# =============================================================================
func request_display_change(new_mode: WindowMode, new_res: Vector2i, new_monitor: int = monitor_index) -> bool:
	var clamped_mon: int = clampi(new_monitor, 0, get_monitor_count() - 1)
	var clean_res: Vector2i = Vector2i(maxi(640, new_res.x), maxi(480, new_res.y))
	var needs_confirm: bool = (
		not _is_cli_automated
		and (
			(new_mode == WindowMode.EXCLUSIVE_FULLSCREEN and window_mode != WindowMode.EXCLUSIVE_FULLSCREEN)
			or (clean_res != resolution and new_mode != WindowMode.WINDOWED_FULLSCREEN)
			or (clamped_mon != monitor_index)
		)
	)
	if needs_confirm and not _revert_pending:
		_prev_window_mode = window_mode
		_prev_resolution = resolution
		_prev_monitor_index = monitor_index

	window_mode = new_mode
	resolution = clean_res
	monitor_index = clamped_mon
	_apply_display_to_os()
	_apply_render_quality_to_engine()
	graphics_settings_changed.emit()

	if needs_confirm:
		_revert_pending = true
		_revert_timer_sec = REVERT_TIMEOUT_SEC
		_revert_last_whole_sec = int(ceilf(REVERT_TIMEOUT_SEC))
		display_revert_tick.emit(_revert_last_whole_sec)
		return true

	if not _is_cli_automated:
		save_settings()
	return false


func confirm_display_change() -> void:
	if not _revert_pending:
		return
	_revert_pending = false
	_revert_timer_sec = 0.0
	if not _is_cli_automated:
		save_settings()
	display_revert_resolved.emit(true)
	graphics_settings_changed.emit()


func revert_display_change() -> void:
	if not _revert_pending:
		return
	_revert_pending = false
	_revert_timer_sec = 0.0
	window_mode = _prev_window_mode
	resolution = _prev_resolution
	monitor_index = _prev_monitor_index
	_apply_display_to_os()
	_apply_render_quality_to_engine()
	if not _is_cli_automated:
		save_settings()
	display_revert_resolved.emit(false)
	graphics_settings_changed.emit()


func is_display_revert_pending() -> bool:
	return _revert_pending


func reset_to_defaults(apply_os_window: bool = true, save_now: bool = true, path: String = SETTINGS_CFG_PATH) -> void:
	_revert_pending = false
	_revert_timer_sec = 0.0
	window_mode = WindowMode.WINDOWED_FULLSCREEN
	monitor_index = 0
	resolution = _get_safe_screen_size(0)
	vsync_option = VSyncOption.ON
	max_fps = 0

	current_preset = QualityPreset.HIGH
	_populate_subsettings_from_preset(QualityPreset.HIGH)
	perf_overlay_mode = PerfOverlayMode.OFF

	anime_shader_style = AnimeShaderStyle.ROYAL_ATELIER
	anime_halftone_mode = HalftoneMode.OFF
	anime_halftone_strength = 0.50
	anime_halftone_scale = 1.00
	anime_outline_mode = OutlineMode.IRO_TRACE
	anime_outline_strength = 1.00

	_populate_optical_profile_values(OpticalProfile.NIKKI_DREAM)
	paint_strokes_style = PaintStrokesStyle.SOFT_DABS

	volumetric_clouds_enabled = true
	distant_forest_mode = DistantForestMode.VALLEY_AND_HILLS
	stage_backdrop_mode = StageBackdropMode.DEPTH_PARALLAX_B1

	apply_all_settings(apply_os_window, save_now, path)


func apply_all_settings(apply_os_window: bool = true, save_now: bool = false, path: String = SETTINGS_CFG_PATH) -> void:
	if apply_os_window and not _is_cli_automated:
		_apply_display_to_os()
	_apply_vsync_and_fps_to_engine()
	_apply_render_quality_to_engine()
	_apply_shader_globals_to_engine()
	_sync_perf_overlay_visibility()
	if save_now:
		save_settings(path)
	preset_changed.emit(current_preset)
	graphics_settings_changed.emit()


# =============================================================================
# Engine Application Backends
# =============================================================================
func _apply_display_to_os() -> void:
	if _is_cli_automated or DisplayServer.get_name() == "headless":
		return
	var cnt: int = get_monitor_count()
	monitor_index = clampi(monitor_index, 0, cnt - 1)
	DisplayServer.window_set_current_screen(monitor_index)

	match window_mode:
		WindowMode.EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
			DisplayServer.window_set_size(resolution)
		WindowMode.WINDOWED_FULLSCREEN:
			# Borderless native desktop fullscreen for instant Alt-Tab and razor-sharp 2D Refined Royal Glass UI
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		WindowMode.WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var screen_pos: Vector2i = DisplayServer.screen_get_position(monitor_index)
			var screen_sz: Vector2i = _get_safe_screen_size(monitor_index)
			var target_sz: Vector2i = Vector2i(
				mini(resolution.x, maxi(640, screen_sz.x - 40)),
				mini(resolution.y, maxi(480, screen_sz.y - 60))
			)
			DisplayServer.window_set_size(target_sz)
			var centered: Vector2i = screen_pos + (screen_sz - target_sz) / 2
			DisplayServer.window_set_position(Vector2i(maxi(screen_pos.x, centered.x), maxi(screen_pos.y + 24, centered.y)))


func _apply_vsync_and_fps_to_engine() -> void:
	Engine.max_fps = maxi(0, max_fps)
	if _is_cli_automated or DisplayServer.get_name() == "headless":
		return
	match vsync_option:
		VSyncOption.OFF:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		VSyncOption.ON:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		VSyncOption.ADAPTIVE:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ADAPTIVE)


func _apply_render_quality_to_engine() -> void:
	var root_vp: Viewport = get_viewport()
	if root_vp != null:
		# Compute effective 3D render scale (combining Windowed Fullscreen virtual target resolution & render_scale_3d)
		var res_ratio: float = 1.0
		if not _is_cli_automated and window_mode == WindowMode.WINDOWED_FULLSCREEN:
			var native_sz: Vector2i = _get_safe_screen_size(monitor_index)
			if native_sz.y > 0 and resolution.y < native_sz.y:
				res_ratio = clampf(float(resolution.y) / float(native_sz.y), 0.50, 1.00)
		var eff_scale: float = clampf(render_scale_3d * res_ratio, 0.50, 1.00)

		var use_fsr2: bool = (upscaler_mode == UpscalerMode.FSR2 and eff_scale < 0.995 and DisplayServer.get_name() != "headless")
		root_vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if use_fsr2 else Viewport.SCALING_3D_MODE_BILINEAR
		root_vp.scaling_3d_scale = eff_scale

		# Godot 4 Vulkan Forward+ forbids MSAA 3D simultaneously with FSR2 (FSR2 provides temporal AA)
		if use_fsr2:
			root_vp.msaa_3d = Viewport.MSAA_DISABLED
			root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		else:
			match aa_mode:
				AntiAliasingMode.OFF:
					root_vp.msaa_3d = Viewport.MSAA_DISABLED
					root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
				AntiAliasingMode.FXAA:
					root_vp.msaa_3d = Viewport.MSAA_DISABLED
					root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
				AntiAliasingMode.MSAA_2X:
					root_vp.msaa_3d = Viewport.MSAA_2X
					root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
				AntiAliasingMode.MSAA_4X_FXAA:
					root_vp.msaa_3d = Viewport.MSAA_4X
					root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA

	if DisplayServer.get_name() != "headless":
		match shadow_quality:
			ShadowQuality.OFF:
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
			ShadowQuality.LOW_1024:
				RenderingServer.directional_shadow_atlas_set_size(1024, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
			ShadowQuality.MEDIUM_2048:
				RenderingServer.directional_shadow_atlas_set_size(2048, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
			ShadowQuality.HIGH_4096:
				RenderingServer.directional_shadow_atlas_set_size(4096, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
			ShadowQuality.ULTRA_4096_SOFT:
				RenderingServer.directional_shadow_atlas_set_size(4096, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
		configure_dof_quality_on_rendering_server()

	_sync_active_scene_lights_and_environments()


func _apply_shader_globals_to_engine() -> void:
	RenderingServer.global_shader_parameter_set("g_anime_shader_style", int(anime_shader_style))
	RenderingServer.global_shader_parameter_set("g_anime_halftone_mode", int(anime_halftone_mode))
	var eff_ht: float = clampf(anime_halftone_strength, 0.0, 1.0) if anime_halftone_mode != HalftoneMode.OFF else 0.0
	RenderingServer.global_shader_parameter_set("g_anime_halftone_strength", eff_ht)
	RenderingServer.global_shader_parameter_set("g_anime_halftone_scale", clampf(anime_halftone_scale, 0.25, 2.0))
	RenderingServer.global_shader_parameter_set("g_anime_outline_mode", int(anime_outline_mode))
	var eff_ol: float = clampf(anime_outline_strength, 0.0, 1.5) if anime_outline_mode != OutlineMode.OFF else 0.0
	RenderingServer.global_shader_parameter_set("g_anime_outline_strength", eff_ol)


func _sync_active_scene_lights_and_environments() -> void:
	var tree: SceneTree = get_tree()
	if tree == null or tree.current_scene == null:
		return
	var scene_root: Node = tree.current_scene
	var kl: DirectionalLight3D = scene_root.get_node_or_null("%KeyLight") as DirectionalLight3D
	if kl != null:
		kl.shadow_enabled = are_directional_shadows_enabled()
	var we: WorldEnvironment = scene_root.get_node_or_null("%WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		apply_bloom_to_environment(we.environment)
	if scene_root.has_method("sync_optical_settings_from_graphics_manager"):
		scene_root.call("sync_optical_settings_from_graphics_manager")


func apply_bloom_to_environment(env: Environment, base_world_bloom: float = 0.28) -> void:
	if env == null:
		return
	var q_mult: float = 0.0
	match bloom_quality:
		BloomQuality.OFF:
			q_mult = 0.0
		BloomQuality.BALANCED:
			q_mult = 1.0
		BloomQuality.CINEMA:
			q_mult = 1.18
	var eff_glow: float = q_mult * clampf(soft_glow_strength, 0.0, 2.0)
	if eff_glow <= 0.01:
		env.glow_enabled = false
		return
	# Multi-Mip "Black Pro-Mist 1/6" Soft-Knee Diffusion Glow (SCREEN blend prevents white-coat/skin blowout!)
	env.glow_enabled = true
	env.glow_normalized = true
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.22)
	env.set_glow_level(2, 0.46)
	env.set_glow_level(3, 0.68)
	env.set_glow_level(4, 0.85)
	env.set_glow_level(5, 0.78)
	env.set_glow_level(6, 0.52)
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = lerpf(1.38, 0.52, clampf(eff_glow * 0.56, 0.0, 1.0))
	env.glow_hdr_scale = 1.45
	env.glow_hdr_luminance_cap = 10.0
	env.glow_intensity = (0.32 + base_world_bloom * 0.42) * eff_glow
	env.glow_strength = lerpf(0.88, 1.05, clampf(eff_glow * 0.5, 0.0, 1.0))
	env.glow_bloom = 0.042 * clampf(eff_glow, 0.0, 1.65)


func apply_haze_to_environment(env: Environment, fog_tint: Color, is_twilight: bool = false) -> void:
	if env == null:
		return
	var eff_haze: float = clampf(atmospheric_haze_strength, 0.0, 2.0)
	if eff_haze <= 0.01:
		env.fog_enabled = false
		return
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = lerpf(115.0, 14.0, clampf(eff_haze * 0.56, 0.0, 1.0))
	env.fog_depth_end = lerpf(480.0, 320.0, clampf(eff_haze * 0.50, 0.0, 1.0))
	env.fog_depth_curve = 1.55
	env.fog_density = 0.42 * eff_haze
	env.fog_light_color = fog_tint
	env.fog_light_energy = 1.02
	env.fog_sun_scatter = (0.32 if is_twilight else 0.56) * clampf(eff_haze, 0.0, 1.45)
	env.fog_aerial_perspective = clampf(0.58 * eff_haze, 0.0, 0.88)
	env.fog_sky_affect = clampf(0.08 * eff_haze, 0.0, 0.16)


func apply_dof_to_camera_attributes(
	attrs: CameraAttributesPractical,
	speed_mps: float = 0.0,
	is_flying: bool = false,
	min_safe_focus_m: float = 8.5
) -> void:
	if attrs == null:
		return
	attrs.dof_blur_near_enabled = false
	var eff_dof: float = clampf(dof_blur_strength, 0.0, 2.0)
	attrs.dof_blur_far_enabled = eff_dof > 0.01
	attrs.dof_blur_far_distance = maxf(min_safe_focus_m, dof_focus_distance_m + _get_far_look_shift_m(speed_mps, is_flying))
	attrs.dof_blur_far_transition = maxf(80.0, dof_transition_span_m + (45.0 if is_flying else 0.0))
	attrs.dof_blur_amount = 0.023 * eff_dof * (0.86 if is_flying else 1.0)


## The paint strokes now: x how strong, y from which distance on (m), z over how many metres they grow. At speed and in
## flight they begin farther off, just as the blur of the lens does.
func get_paint_strokes(speed_mps: float = 0.0, is_flying: bool = false) -> Vector3:
	return Vector3(
		paint_strokes_strength,
		paint_strokes_from_m + _get_far_look_shift_m(speed_mps, is_flying),
		paint_strokes_span_m + (45.0 if is_flying else 0.0)
	)


static func _get_far_look_shift_m(speed_mps: float, is_flying: bool) -> float:
	return speed_mps * (0.68 if is_flying else 0.42) + (16.0 if is_flying else 0.0)


# =============================================================================
# Persistence (ConfigFile user://graphics_settings.cfg)
# =============================================================================
func save_settings(path: String = SETTINGS_CFG_PATH) -> Error:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("meta", "version", SETTINGS_VERSION)

	cfg.set_value("display", "window_mode", int(window_mode))
	cfg.set_value("display", "resolution_w", resolution.x)
	cfg.set_value("display", "resolution_h", resolution.y)
	cfg.set_value("display", "monitor_index", monitor_index)
	cfg.set_value("display", "vsync_option", int(vsync_option))
	cfg.set_value("display", "max_fps", max_fps)

	cfg.set_value("quality", "preset", int(current_preset))
	cfg.set_value("quality", "aa_mode", int(aa_mode))
	cfg.set_value("quality", "render_scale_3d", render_scale_3d)
	cfg.set_value("quality", "upscaler_mode", int(upscaler_mode))
	cfg.set_value("quality", "shadow_quality", int(shadow_quality))
	cfg.set_value("quality", "cloth_lod_tier", int(cloth_lod_tier))
	cfg.set_value("quality", "bloom_quality", int(bloom_quality))
	cfg.set_value("quality", "perf_overlay_mode", int(perf_overlay_mode))

	cfg.set_value("anime_shader", "style", int(anime_shader_style))
	cfg.set_value("anime_shader", "halftone_mode", int(anime_halftone_mode))
	cfg.set_value("anime_shader", "halftone_strength", anime_halftone_strength)
	cfg.set_value("anime_shader", "halftone_scale", anime_halftone_scale)
	cfg.set_value("anime_shader", "outline_mode", int(anime_outline_mode))
	cfg.set_value("anime_shader", "outline_strength", anime_outline_strength)

	cfg.set_value("optics", "profile", int(optical_profile))
	cfg.set_value("optics", "soft_glow_strength", soft_glow_strength)
	cfg.set_value("optics", "atmospheric_haze_strength", atmospheric_haze_strength)
	cfg.set_value("optics", "dof_blur_strength", dof_blur_strength)
	cfg.set_value("optics", "dof_focus_distance_m", dof_focus_distance_m)
	cfg.set_value("optics", "dof_transition_span_m", dof_transition_span_m)
	cfg.set_value("optics", "paint_strokes_strength", paint_strokes_strength)
	cfg.set_value("optics", "paint_strokes_from_m", paint_strokes_from_m)
	cfg.set_value("optics", "paint_strokes_span_m", paint_strokes_span_m)
	cfg.set_value("optics", "paint_strokes_style", int(paint_strokes_style))

	cfg.set_value("world_rendering", "volumetric_clouds_enabled", volumetric_clouds_enabled)
	cfg.set_value("world_rendering", "distant_forest_mode", int(distant_forest_mode))
	cfg.set_value("world_rendering", "stage_backdrop_mode", int(stage_backdrop_mode))

	return cfg.save(path)


func load_settings(path: String = SETTINGS_CFG_PATH, apply_os_window: bool = true) -> Error:
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load(path)
	if err != OK:
		return err

	window_mode = clampi(int(cfg.get_value("display", "window_mode", int(WindowMode.WINDOWED_FULLSCREEN))), 0, 2) as WindowMode
	var rw: int = maxi(640, int(cfg.get_value("display", "resolution_w", resolution.x)))
	var rh: int = maxi(480, int(cfg.get_value("display", "resolution_h", resolution.y)))
	resolution = Vector2i(rw, rh)
	monitor_index = clampi(int(cfg.get_value("display", "monitor_index", 0)), 0, get_monitor_count() - 1)
	vsync_option = clampi(int(cfg.get_value("display", "vsync_option", int(VSyncOption.ON))), 0, 2) as VSyncOption
	max_fps = maxi(0, int(cfg.get_value("display", "max_fps", 0)))

	current_preset = clampi(int(cfg.get_value("quality", "preset", int(QualityPreset.HIGH))), 0, 4) as QualityPreset
	aa_mode = clampi(int(cfg.get_value("quality", "aa_mode", int(AntiAliasingMode.MSAA_4X_FXAA))), 0, 3) as AntiAliasingMode
	render_scale_3d = clampf(float(cfg.get_value("quality", "render_scale_3d", 1.0)), 0.50, 1.00)
	upscaler_mode = clampi(int(cfg.get_value("quality", "upscaler_mode", int(UpscalerMode.BILINEAR))), 0, 1) as UpscalerMode
	shadow_quality = clampi(int(cfg.get_value("quality", "shadow_quality", int(ShadowQuality.HIGH_4096))), 0, 4) as ShadowQuality
	cloth_lod_tier = clampi(int(cfg.get_value("quality", "cloth_lod_tier", int(ClothLodTier.HIGH_35M))), 0, 3) as ClothLodTier
	bloom_quality = clampi(int(cfg.get_value("quality", "bloom_quality", int(BloomQuality.BALANCED))), 0, 2) as BloomQuality
	perf_overlay_mode = clampi(int(cfg.get_value("quality", "perf_overlay_mode", int(PerfOverlayMode.OFF))), 0, 2) as PerfOverlayMode

	anime_shader_style = clampi(int(cfg.get_value("anime_shader", "style", int(AnimeShaderStyle.ROYAL_ATELIER))), 0, 4) as AnimeShaderStyle
	anime_halftone_mode = clampi(int(cfg.get_value("anime_shader", "halftone_mode", int(HalftoneMode.OFF))), 0, 2) as HalftoneMode
	anime_halftone_strength = clampf(float(cfg.get_value("anime_shader", "halftone_strength", 0.50)), 0.0, 1.0)
	anime_halftone_scale = clampf(float(cfg.get_value("anime_shader", "halftone_scale", 1.00)), 0.25, 2.0)
	anime_outline_mode = clampi(int(cfg.get_value("anime_shader", "outline_mode", int(OutlineMode.IRO_TRACE))), 0, 3) as OutlineMode
	anime_outline_strength = clampf(float(cfg.get_value("anime_shader", "outline_strength", 1.00)), 0.0, 1.5)

	optical_profile = clampi(int(cfg.get_value("optics", "profile", int(OpticalProfile.NIKKI_DREAM))), 0, 3) as OpticalProfile
	soft_glow_strength = clampf(float(cfg.get_value("optics", "soft_glow_strength", 1.00)), 0.0, 2.0)
	atmospheric_haze_strength = clampf(float(cfg.get_value("optics", "atmospheric_haze_strength", 1.00)), 0.0, 2.0)
	dof_blur_strength = clampf(float(cfg.get_value("optics", "dof_blur_strength", 1.00)), 0.0, 2.0)
	dof_focus_distance_m = clampf(float(cfg.get_value("optics", "dof_focus_distance_m", 24.0)), 12.0, 160.0)
	dof_transition_span_m = clampf(float(cfg.get_value("optics", "dof_transition_span_m", 165.0)), 80.0, 320.0)
	# files from before the paint strokes: as strong as their profile has them, none where the blur is off, and as far as it
	var strokes: float = [0.60, 1.00, 1.30, 1.00][optical_profile] if dof_blur_strength > 0.01 else 0.0
	paint_strokes_strength = clampf(float(cfg.get_value("optics", "paint_strokes_strength", strokes)), 0.0, 2.0)
	paint_strokes_from_m = clampf(float(cfg.get_value("optics", "paint_strokes_from_m", dof_focus_distance_m)), 12.0, 160.0)
	paint_strokes_span_m = clampf(float(cfg.get_value("optics", "paint_strokes_span_m", dof_transition_span_m)), 40.0, 320.0)
	paint_strokes_style = clampi(int(cfg.get_value("optics", "paint_strokes_style", int(PaintStrokesStyle.SOFT_DABS))), 0, 2) as PaintStrokesStyle

	volumetric_clouds_enabled = bool(cfg.get_value("world_rendering", "volumetric_clouds_enabled", true))
	distant_forest_mode = clampi(int(cfg.get_value("world_rendering", "distant_forest_mode", int(DistantForestMode.VALLEY_AND_HILLS))), 0, 2) as DistantForestMode
	stage_backdrop_mode = clampi(int(cfg.get_value("world_rendering", "stage_backdrop_mode", int(StageBackdropMode.DEPTH_PARALLAX_B1))), 0, 2) as StageBackdropMode

	apply_all_settings(apply_os_window, false, path)
	return OK


# =============================================================================
# Global Performance Badge & Environment Factory
# =============================================================================
func _build_perf_overlay() -> void:
	if _perf_layer != null:
		return
	_perf_layer = CanvasLayer.new()
	_perf_layer.name = "RoyalPerfOverlayLayer"
	_perf_layer.layer = 120
	add_child(_perf_layer)

	var root_c: Control = Control.new()
	root_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_layer.add_child(root_c)

	_perf_panel = PanelContainer.new()
	_perf_panel.anchor_left = 1.0
	_perf_panel.anchor_top = 1.0
	_perf_panel.anchor_right = 1.0
	_perf_panel.anchor_bottom = 1.0
	_perf_panel.offset_right = -24.0
	_perf_panel.offset_bottom = -18.0
	_perf_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_perf_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_perf_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(
			RoyalAtelierThemeBuilder.GLASS_PANEL_BG,
			RoyalAtelierThemeBuilder.GLASS_BORDER,
			1,
			8,
			12.0,
			5.0,
			4
		)
	)
	root_c.add_child(_perf_panel)

	_perf_label = Label.new()
	_perf_label.text = "60 FPS"
	_perf_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://scenes/ui/fonts/Nunito-SemiBold.ttf"):
		var f: Font = ResourceLoader.load("res://scenes/ui/fonts/Nunito-SemiBold.ttf") as Font
		if f != null:
			_perf_label.add_theme_font_override("font", f)
	_perf_label.add_theme_font_size_override("font_size", 12)
	_perf_label.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_perf_panel.add_child(_perf_label)
	_sync_perf_overlay_visibility()


func _sync_perf_overlay_visibility() -> void:
	if _perf_panel != null:
		_perf_panel.visible = (perf_overlay_mode != PerfOverlayMode.OFF)


func create_anime_environment() -> Environment:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.42, 0.67, 0.96, 1.0)
	sky_mat.sky_horizon_color = Color(0.95, 0.88, 0.82, 1.0)
	sky_mat.ground_bottom_color = Color(0.45, 0.56, 0.36, 1.0)
	sky_mat.ground_horizon_color = Color(0.88, 0.84, 0.76, 1.0)
	sky_mat.sun_angle_max = 18.0
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.98, 0.92, 0.90, 1.0)
	env.ambient_light_energy = 0.15

	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.00
	env.tonemap_white = 6.0

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.00
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.10

	env.glow_strength = 0.65
	env.glow_hdr_threshold = 1.15
	apply_bloom_to_environment(env, 0.25)
	return env


func apply_anime_environment(world_env: WorldEnvironment) -> void:
	if world_env == null:
		return
	world_env.environment = create_anime_environment()


# =============================================================================
# Spring-Bone & Cloth Physics Distance LOD Throttling
# =============================================================================
func register_spring_simulator(simulator: Node3D) -> void:
	if simulator == null:
		return
	if not _tracked_spring_simulators.has(simulator):
		_tracked_spring_simulators.append(simulator)


func unregister_spring_simulator(simulator: Node3D) -> void:
	_tracked_spring_simulators.erase(simulator)


func get_active_spring_simulator_count() -> int:
	var active_count: int = 0
	for sim: Node3D in _tracked_spring_simulators:
		if is_instance_valid(sim) and _is_simulator_active(sim):
			active_count += 1
	return active_count


func _update_spring_bone_lod() -> void:
	if _tracked_spring_simulators.is_empty():
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null:
		return
	var cam_pos: Vector3 = cam.global_position
	var max_dist: float = get_active_cloth_lod_distance_m()
	var disable_sq: float = max_dist * max_dist
	var enable_dist: float = maxf(4.0, max_dist - SPRING_LOD_HYSTERESIS_M)
	var enable_sq: float = enable_dist * enable_dist

	for i: int in range(_tracked_spring_simulators.size() - 1, -1, -1):
		var sim: Node3D = _tracked_spring_simulators[i]
		if not is_instance_valid(sim):
			_tracked_spring_simulators.remove_at(i)
			continue
		var logic_enabled: bool = bool(sim.get_meta("logic_enabled", true))
		var currently_active: bool = _is_simulator_active(sim)
		if not logic_enabled:
			if currently_active:
				_set_simulator_active(sim, false)
			continue
		var dist_sq: float = cam_pos.distance_squared_to(sim.global_position)
		if currently_active and dist_sq > disable_sq:
			_set_simulator_active(sim, false)
		elif not currently_active and dist_sq < enable_sq:
			_set_simulator_active(sim, true)


func _is_simulator_active(sim: Node3D) -> bool:
	if sim is SkeletonModifier3D:
		return (sim as SkeletonModifier3D).active
	return sim.is_physics_processing()


func _set_simulator_active(sim: Node3D, enabled: bool) -> void:
	if sim is SkeletonModifier3D:
		(sim as SkeletonModifier3D).active = enabled
		if not enabled and sim.has_method("release_arm_guard"):
			sim.call("release_arm_guard")
	sim.set_physics_process(enabled)
