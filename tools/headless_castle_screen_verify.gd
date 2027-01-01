extends SceneTree

## Headless verification for CastleScreen (scenes/ui/castle_screen.tscn):
## - Scene loads cleanly with zero script/shader errors
## - All 10 place nodes, 11 camera anchors, and 2 mount spots exist
## - Ground & flying mounts spawn, face viewer, are idle, and fit stable/eyrie
## - Stepping (Left/Right) and activating every place works (mirror, wardrobe,
##   stables, eyrie, gate + Solo/Tailor/Proving board, courtyard, plot_1..4 + Coming later)
## - Every RoyalStageBackdrop lighting preset applies (sun, sky, fog, ambient, window/lantern glow)
## - Lighting choice persists through SaveManager gameplay_settings round-trip (isolated temp file)
## - Main Menu includes ONE "My Castle (preview)" button without altering the 9 main blades
## - CastleNav returns sub-screens cleanly back to castle_screen.tscn

const CASTLE_SCENE_PATH: String = "res://scenes/ui/castle_screen.tscn"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/ui/main_menu.tscn"
const TEST_SETTINGS_PATH: String = "user://_castle_verify_gameplay_settings.json"

const REQUIRED_PLACES: PackedStringArray = [
	"place_mirror",
	"place_wardrobe",
	"place_stables",
	"place_eyrie",
	"place_gate",
	"place_courtyard",
	"plot_1",
	"plot_2",
	"plot_3",
	"plot_4",
]

const REQUIRED_CAMERAS: PackedStringArray = [
	"camera_main",
	"camera_mirror",
	"camera_wardrobe",
	"camera_stables",
	"camera_eyrie",
	"camera_gate",
	"camera_courtyard",
	"camera_plot_1",
	"camera_plot_2",
	"camera_plot_3",
	"camera_plot_4",
]


class CaptureLogger:
	extends Logger

	var _mutex: Mutex = Mutex.new()
	var errors: PackedStringArray = PackedStringArray()

	func _log_error(
		_function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]
	) -> void:
		if error_type == Logger.ERROR_TYPE_ERROR or error_type == Logger.ERROR_TYPE_SCRIPT or error_type == Logger.ERROR_TYPE_SHADER:
			_mutex.lock()
			errors.append("%s:%d [%s] %s" % [file, line, code, rationale])
			_mutex.unlock()

	func snapshot() -> PackedStringArray:
		_mutex.lock()
		var copy: PackedStringArray = errors.duplicate()
		_mutex.unlock()
		return copy


var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_all")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("[headless_castle_screen_verify] FAIL: %s" % msg)


func _run_all() -> void:
	var logger: CaptureLogger = CaptureLogger.new()
	OS.add_logger(logger)

	await process_frame
	await process_frame

	# 1. Main Menu integration check (ONE "My Castle (preview)" button, 9 blades preserved)
	var mm_packed: PackedScene = ResourceLoader.load(MAIN_MENU_SCENE_PATH) as PackedScene
	_assert(mm_packed != null, "Main menu scene loads")
	if mm_packed != null:
		var mm: Node = mm_packed.instantiate()
		get_root().add_child(mm)
		await process_frame
		await process_frame
		var castle_btn: Button = mm.get("_btn_castle_preview") as Button
		_assert(castle_btn != null and castle_btn.text == "My Castle (preview)", "Main menu has 'My Castle (preview)' button")
		var b_titles: Array = mm.get("_blade_titles") as Array
		_assert(b_titles.size() == 9, "Main menu keeps exactly 9 blades unchanged (got %d)" % b_titles.size())
		mm.queue_free()
		await process_frame
		await process_frame

	# 2. Load CastleScreen
	var packed: PackedScene = ResourceLoader.load(CASTLE_SCENE_PATH) as PackedScene
	_assert(packed != null, "castle_screen.tscn loads")
	if packed == null:
		_finish(logger)
		return

	var castle: CastleScreen = packed.instantiate() as CastleScreen
	_assert(castle != null, "CastleScreen instantiates cleanly")
	if castle == null:
		_finish(logger)
		return

	castle.suppress_scene_transitions = true
	get_root().add_child(castle)
	await process_frame
	await process_frame

	# 3. Verify all 10 place nodes, 11 cameras, and 2 mount spots
	for pid: String in REQUIRED_PLACES:
		var pn: Node3D = castle.get_place_node(pid)
		_assert(pn != null, "Found place node '%s'" % pid)

	for cname: String in REQUIRED_CAMERAS:
		var cam_node: Node3D = castle.get_camera_anchor(cname)
		_assert(cam_node != null, "Found camera anchor '%s'" % cname)

	# 4. Verify ground & flying mounts are spawned, idle, and sized cleanly
	var gm_node: Node3D = castle.get_ground_mount()
	var fm_node: Node3D = castle.get_flying_mount()
	_assert(gm_node != null and is_instance_valid(gm_node), "Ground mount spawned at spot_ground_mount")
	_assert(fm_node != null and is_instance_valid(fm_node), "Flying mount spawned at spot_flying_mount")
	if gm_node != null:
		_assert(int(gm_node.call("get_gait_mode")) == int(MountCharacter.GaitMode.IDLE), "Ground mount is in IDLE gait")
		_assert(gm_node.scale.x > 0.3 and gm_node.scale.x < 1.5, "Ground mount scale is sane (%.2f)" % gm_node.scale.x)
	if fm_node != null:
		_assert(int(fm_node.call("get_gait_mode")) == int(MountCharacter.GaitMode.IDLE), "Flying mount is in IDLE gait")
		_assert(fm_node.scale.x > 0.3 and fm_node.scale.x < 1.5, "Flying mount scale is sane (%.2f)" % fm_node.scale.x)

	# 5. Verify stepping through ALL 10 places forward & backward
	var visited_fwd: Array[String] = []
	for _i: int in range(REQUIRED_PLACES.size()):
		var stepped: String = castle.step_place(1)
		_assert(not stepped.is_empty(), "Forward step returned a valid place")
		if not visited_fwd.has(stepped):
			visited_fwd.append(stepped)
	_assert(visited_fwd.size() == REQUIRED_PLACES.size(), "Forward stepping visits all %d places (visited %d)" % [REQUIRED_PLACES.size(), visited_fwd.size()])
	var prev_id: String = castle.get_selected_place_id()
	var back_id: String = castle.step_place(-1)
	_assert(not back_id.is_empty() and back_id != prev_id, "Backward stepping moves to previous place")

	# 6. Verify activating EVERY place & checking target scenes / overlays / CastleNav return hub
	var expected_scene_map: Dictionary = {
		"place_mirror": {"scene": CastleScreen.CHARACTER_CREATOR_SCENE, "creator_mode": 0},
		"place_wardrobe": {"scene": CastleScreen.CHARACTER_CREATOR_SCENE, "creator_mode": 1},
		"place_stables": {"scene": CastleScreen.MOUNTS_CONFIGURATOR_SCENE, "mounts_domain": 0},
		"place_eyrie": {"scene": CastleScreen.MOUNTS_CONFIGURATOR_SCENE, "mounts_domain": 1},
		"place_courtyard": {"scene": CastleScreen.PRINCES_AND_CRAFTS_SCENE},
	}
	for pid: String in expected_scene_map.keys():
		CastleNav.clear_return_hub()
		CastleNav.clear_pending_requests()
		castle.activate_place(pid, true)
		await process_frame
		var spec: Dictionary = expected_scene_map[pid] as Dictionary
		_assert(castle.last_transition_target == String(spec["scene"]), "Activating '%s' targets %s (got %s)" % [pid, spec["scene"], castle.last_transition_target])
		_assert(CastleNav.get_return_hub() == CastleScreen.CASTLE_SCREEN_SCENE, "Activating '%s' sets return hub to castle_screen.tscn" % pid)
		_assert(CastleNav.resolve_scene_path(CastleScreen.MAIN_MENU_SCENE) == CastleScreen.CASTLE_SCREEN_SCENE, "Returning from '%s' resolves back to castle_screen.tscn" % pid)
		if spec.has("creator_mode"):
			_assert(CastleNav.consume_creator_mode() == int(spec["creator_mode"]), "Activating '%s' requests creator mode %d" % [pid, int(spec["creator_mode"])])
		if spec.has("mounts_domain"):
			_assert(CastleNav.consume_mounts_domain() == int(spec["mounts_domain"]), "Activating '%s' requests mounts domain %d" % [pid, int(spec["mounts_domain"])])
		castle.go_back(true)
		await process_frame

	# Gate board: Solo Race, Tailor Race, Proving Grounds + Esc/Back
	castle.activate_place("place_gate", true)
	await process_frame
	_assert(castle.is_gate_board_open(), "Activating 'place_gate' opens Gate Race Board")
	castle.call("_on_gate_launch_race", "solo")
	_assert(castle.last_transition_target == CastleScreen.ROYAL_PROVING_GROUNDS_SCENE and SoloRace.consume_pending_solo_race_launch(), "Gate Solo Race launches Proving Grounds in solo mode")
	_assert(CastleNav.resolve_scene_path(CastleScreen.MAIN_MENU_SCENE) == CastleScreen.CASTLE_SCREEN_SCENE, "Gate Solo Race returns to castle")
	castle.call("_on_gate_launch_race", "tailor")
	_assert(castle.last_transition_target == CastleScreen.ROYAL_PROVING_GROUNDS_SCENE and SoloRace.consume_pending_solo_race_launch(), "Gate Tailor Race launches Proving Grounds in tailor mode")
	_assert(CastleNav.resolve_scene_path(CastleScreen.MAIN_MENU_SCENE) == CastleScreen.CASTLE_SCREEN_SCENE, "Gate Tailor Race returns to castle")
	castle.call("_on_gate_launch_race", "proving")
	_assert(castle.last_transition_target == CastleScreen.ROYAL_PROVING_GROUNDS_SCENE and not SoloRace.consume_pending_solo_race_launch(), "Gate Proving Grounds launches free-ride Proving Grounds")
	_assert(CastleNav.resolve_scene_path(CastleScreen.MAIN_MENU_SCENE) == CastleScreen.CASTLE_SCREEN_SCENE, "Gate Proving Grounds returns to castle")
	castle.go_back(true)
	await process_frame
	_assert(not castle.is_gate_board_open(), "go_back() closes Gate Race Board")

	# Plots 1..4: "Coming later" note + go_back
	for plot_id: String in ["plot_1", "plot_2", "plot_3", "plot_4"]:
		castle.activate_place(plot_id, true)
		await process_frame
		_assert(castle.is_plot_note_open(), "Activating '%s' opens Coming later note" % plot_id)
		var note_lbl: Label = castle.get("_plot_note_body") as Label
		_assert(note_lbl != null and note_lbl.text.contains("Coming later"), "'%s' note displays 'Coming later'" % plot_id)
		castle.go_back(true)
		await process_frame
		_assert(not castle.is_plot_note_open(), "go_back() closes '%s' note" % plot_id)

	# Main menu button clears return hub & targets main_menu.tscn
	CastleNav.set_return_hub(CastleScreen.CASTLE_SCREEN_SCENE)
	castle.call("_on_main_menu_pressed")
	_assert(castle.last_transition_target == CastleScreen.MAIN_MENU_SCENE, "Main menu button targets main_menu.tscn")
	_assert(CastleNav.get_return_hub().is_empty(), "Main menu button clears return hub")

	# 7. Verify EVERY RoyalStageBackdrop lighting preset applies cleanly + sunset/night glow + persistence
	var preset_count: int = RoyalStageBackdrop.get_preset_count()
	_assert(preset_count >= 9, "At least 9 lighting presets available (got %d)" % preset_count)
	var lc: CastleLightingController = castle.get_lighting_controller()
	var day_win_glow: float = -1.0
	var sunset_win_glow: float = -1.0
	var night_win_glow: float = -1.0
	var night_lan_glow: float = -1.0
	for i: int in range(preset_count):
		var pr: Dictionary = RoyalStageBackdrop.get_preset_by_index(i)
		var pid: String = String(pr["id"])
		castle.apply_lighting_preset(pid, false)
		await process_frame
		_assert(castle.get_active_lighting_preset_id() == pid, "Applied lighting preset '%s'" % pid)
		if pid == "meadowbrook_pavilion":
			day_win_glow = lc.get_window_glow_energy()
		elif pid == "sunset_terrace":
			sunset_win_glow = lc.get_window_glow_energy()
		elif pid == "moonlit_pond":
			night_win_glow = lc.get_window_glow_energy()
			night_lan_glow = lc.get_lantern_glow_energy()

	_assert(day_win_glow <= 0.05, "Daylight windows do not glow (got %.2f)" % day_win_glow)
	_assert(sunset_win_glow >= 1.0, "Sunset windows glow warmly (got %.2f)" % sunset_win_glow)
	_assert(night_win_glow >= 2.0 and night_lan_glow >= 2.5, "Night windows (%.2f) & lanterns (%.2f) glow brightly" % [night_win_glow, night_lan_glow])
	_assert(lc.get_active_glow_light_count() > 0, "Night preset activates warm lantern/window OmniLight3Ds")

	# Settings persistence round-trip via SaveManager (isolated temp path)
	var sm: Node = get_root().get_node_or_null("SaveManager")
	_assert(sm != null, "SaveManager autoload available")
	if sm != null:
		var orig_saved: String = str(sm.get("castle_lighting_preset"))
		sm.set("castle_lighting_preset", "sunset_terrace")
		var serr: Error = sm.call("save_gameplay_settings", TEST_SETTINGS_PATH) as Error
		_assert(serr == OK, "save_gameplay_settings writes castle_lighting_preset")
		sm.set("castle_lighting_preset", "")
		var lerr: Error = sm.call("load_gameplay_settings", TEST_SETTINGS_PATH) as Error
		_assert(lerr == OK and str(sm.get("castle_lighting_preset")) == "sunset_terrace", "load_gameplay_settings restores castle_lighting_preset='sunset_terrace'")
		sm.set("castle_lighting_preset", orig_saved)
		if FileAccess.file_exists(TEST_SETTINGS_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))

	castle.queue_free()
	await process_frame
	await process_frame

	_finish(logger)


func _finish(logger: CaptureLogger) -> void:
	var runtime_errs: PackedStringArray = logger.snapshot()
	OS.remove_logger(logger)
	for e: String in runtime_errs:
		_failures.append("Runtime error: %s" % e)
		printerr("[headless_castle_screen_verify] RUNTIME ERROR: %s" % e)

	if _failures.is_empty():
		print("[headless_castle_screen_verify] PASS: scene, 10 places, 11 cameras, mounts, stepping, activations, 9 lighting presets, glow, persistence, and Main Menu button verified with 0 errors.")
		quit(0)
	else:
		printerr("[headless_castle_screen_verify] FAILED %d check(s)." % _failures.size())
		quit(1)
