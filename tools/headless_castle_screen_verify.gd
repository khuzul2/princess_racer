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
const TEST_ROSTER_DIR: String = "user://_castle_verify_roster_tmp"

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

	# 4b. Verify Farm Animals (5 hens inside, 3 goats & 5 sheep inside/outside, <12k tris, anims, variants, zero click-blocking, roaming, ground lock, obstacle & peer safety)
	var animals: Array[FarmAnimal] = castle.get_farm_animals()
	_assert(animals.size() == 13, "Expected 13 farm animals in CastleScreen (got %d)" % animals.size())
	var sp_counts: Dictionary = {"hen": 0, "goat": 0, "sheep": 0}
	var goats_inside: int = 0
	var goats_outside: int = 0
	var sheep_inside: int = 0
	var sheep_outside: int = 0
	var hens_outside: int = 0
	var required_anims_by_sp: Dictionary = {
		"goat": ["idle", "walk", "graze", "head_shake"],
		"sheep": ["idle", "walk", "graze", "look_up"],
		"hen": ["idle", "walk", "peck", "flap"],
	}
	var landscape: CastlePaintedLandscape = castle.get("_painted_landscape") as CastlePaintedLandscape
	var mount_pts: Array[Vector3] = []
	if gm_node != null:
		mount_pts.append(gm_node.global_position)
	if fm_node != null:
		mount_pts.append(fm_node.global_position)

	for fa: FarmAnimal in animals:
		_assert(fa != null and is_instance_valid(fa), "FarmAnimal instance is valid")
		var sp: String = fa.get_species()
		sp_counts[sp] = int(sp_counts.get(sp, 0)) + 1
		var tris: int = fa.get_triangle_count()
		_assert(tris > 500 and tris < 12000, "FarmAnimal '%s' (%s) triangle count %d within (500..12000)" % [fa.name, sp, tris])
		_assert(FarmAnimal.get_variant_count(sp) >= 3, "Species '%s' supports >= 3 colour variants" % sp)

		var anames: PackedStringArray = fa.get_animation_names()
		for req_a: String in (required_anims_by_sp[sp] as Array):
			_assert(anames.has(req_a), "FarmAnimal '%s' (%s) has animation '%s' (got %s)" % [fa.name, sp, req_a, str(anames)])

		# Verify zero CollisionObject3D inside animal subtree so it never blocks clicking on places
		_assert(fa.find_children("*", "CollisionObject3D", true, false).is_empty(), "FarmAnimal '%s' has 0 CollisionObject3D nodes (never blocks clicking)" % fa.name)

		# Verify zone belongs to CastlePaintedLandscape.ANIMAL_ZONES and wander_rect fits inside zone
		var zdef: Dictionary = CastlePaintedLandscape.get_animal_zone_by_id(fa.get_zone_id())
		_assert(not zdef.is_empty(), "FarmAnimal '%s' references valid ANIMAL_ZONES id '%s'" % [fa.name, fa.get_zone_id()])
		if not zdef.is_empty():
			var zrect: Rect2 = zdef["rect"] as Rect2
			_assert(zrect.grow(0.02).encloses(fa.wander_rect), "FarmAnimal '%s' wander_rect stays inside zone '%s'" % [fa.name, fa.get_zone_id()])
			var is_inside: bool = String(zdef.get("side", "")) == "inside"
			if sp == "hen" and not is_inside:
				hens_outside += 1
			elif sp == "goat":
				if is_inside:
					goats_inside += 1
				else:
					goats_outside += 1
			elif sp == "sheep":
				if is_inside:
					sheep_inside += 1
				else:
					sheep_outside += 1

		# Verify code-driven colour variant switching round-trip
		var orig_v: int = fa.get_color_variant()
		fa.set_color_variant((orig_v + 1) % 3)
		_assert(fa.get_color_variant() == (orig_v + 1) % 3, "FarmAnimal '%s' colour variant switched from code" % fa.name)
		fa.set_color_variant(orig_v)

	_assert(int(sp_counts["hen"]) == 5, "Expected 5 hens (got %d)" % int(sp_counts["hen"]))
	_assert(int(sp_counts["goat"]) == 3, "Expected 3 goats (got %d)" % int(sp_counts["goat"]))
	_assert(int(sp_counts["sheep"]) == 5, "Expected 5 sheep (got %d)" % int(sp_counts["sheep"]))
	_assert(hens_outside == 0, "All hens stay inside walls (outside=%d)" % hens_outside)
	_assert(goats_inside >= 1 and goats_outside >= 1, "Goats present inside (%d) and outside (%d)" % [goats_inside, goats_outside])
	_assert(sheep_inside >= 1 and sheep_outside >= 1, "Sheep present inside (%d) and outside (%d)" % [sheep_inside, sheep_outside])

	# Verify every animal's safe_rect corners & center are clear of obstacles at full body_radius (catches Finding 2)
	var zone_overlap_hits: int = 0
	if landscape != null:
		for fa: FarmAnimal in animals:
			var sr: Rect2 = fa.call("_get_safe_rect") as Rect2
			var br: float = fa.get_body_radius()
			var test_pts: Array[Vector2] = [
				sr.position,
				Vector2(sr.end.x, sr.position.y),
				Vector2(sr.position.x, sr.end.y),
				sr.end,
				sr.get_center(),
			]
			for tp: Vector2 in test_pts:
				if landscape.is_animal_blocked(tp.x, tp.y, br, mount_pts):
					zone_overlap_hits += 1
					printerr("[headless_castle_screen_verify] Zone overlap: '%s' (%s) blocked at (%.2f, %.2f) r=%.2f" % [fa.name, fa.get_zone_id(), tp.x, tp.y, br])
	_assert(zone_overlap_hits == 0, "All farm animal safe_rects are clear of obstacles at full body_radius (overlaps=%d)" % zone_overlap_hits)

	# Simulate 20s at 60 FPS (1200 steps) to catch stuck animals, 1-frame WALK->IDLE loops,
	# full-radius obstacle hits, peer overlaps, and inverted slope roll/pitch (Findings 1, 2, 5)
	var prev_positions: Array[Vector2] = []
	var traveled: PackedFloat32Array = PackedFloat32Array()
	var prev_states: PackedInt32Array = PackedInt32Array()
	var walk_frame_runs: PackedInt32Array = PackedInt32Array()
	var one_frame_aborts: PackedInt32Array = PackedInt32Array()
	traveled.resize(animals.size())
	prev_states.resize(animals.size())
	walk_frame_runs.resize(animals.size())
	one_frame_aborts.resize(animals.size())
	for i: int in range(animals.size()):
		var fa: FarmAnimal = animals[i]
		prev_positions.append(Vector2(fa.global_position.x, fa.global_position.z))
		traveled[i] = 0.0
		prev_states[i] = int(fa.get_behavior_state())
		walk_frame_runs[i] = 0
		one_frame_aborts[i] = 0

	var sim_dt: float = 1.0 / 60.0
	var sim_out_of_zone: int = 0
	var sim_obstacle_hits: int = 0
	var sim_ground_err: float = 0.0
	var sim_peer_overlaps: int = 0
	var slope_roll_checked: int = 0
	var slope_roll_wrong: int = 0
	var slope_pitch_checked: int = 0
	var slope_pitch_wrong: int = 0

	for step_i: int in range(1200):
		for fa: FarmAnimal in animals:
			fa._process(sim_dt)
		for i: int in range(animals.size()):
			var fa: FarmAnimal = animals[i]
			var p: Vector3 = fa.global_position
			var p2: Vector2 = Vector2(p.x, p.z)
			traveled[i] += p2.distance_to(prev_positions[i])
			prev_positions[i] = p2

			var st_now: int = int(fa.get_behavior_state())
			if st_now == int(FarmAnimal.BehaviorState.WALK):
				walk_frame_runs[i] += 1
			else:
				if prev_states[i] == int(FarmAnimal.BehaviorState.WALK) and walk_frame_runs[i] == 1 and st_now == int(FarmAnimal.BehaviorState.IDLE):
					one_frame_aborts[i] += 1
				walk_frame_runs[i] = 0
			prev_states[i] = st_now

			if not fa.wander_rect.grow(0.05).has_point(p2):
				sim_out_of_zone += 1
			var gy: float = CastlePaintedLandscape.terrain_height_at(p.x, p.z)
			sim_ground_err = maxf(sim_ground_err, absf(p.y - gy))
			if landscape != null and landscape.is_animal_blocked(p.x, p.z, fa.get_body_radius(), mount_pts):
				sim_obstacle_hits += 1
			for j: int in range(i + 1, animals.size()):
				var fb: FarmAnimal = animals[j]
				var d2: float = Vector2(p.x - fb.global_position.x, p.z - fb.global_position.z).length()
				if d2 < (fa.get_body_radius() + fb.get_body_radius()) - 0.05:
					sim_peer_overlaps += 1

			# Check slope alignment sign once per second after initial settle (catches Finding 5)
			if step_i >= 60 and step_i % 60 == 0 and st_now != int(FarmAnimal.BehaviorState.WALK):
				var nrm: Vector3 = CastlePaintedLandscape.terrain_normal_at(p.x, p.z)
				var yaw_v: float = float(fa.get("_yaw"))
				var fwd: Vector3 = Vector3(-sin(yaw_v), 0.0, -cos(yaw_v))
				var rt: Vector3 = Vector3(cos(yaw_v), 0.0, -sin(yaw_v))
				var up_w: Vector3 = fa.global_basis.y.normalized()
				var n_rt: float = nrm.dot(rt)
				if absf(n_rt) > 0.03:
					slope_roll_checked += 1
					if up_w.dot(rt) * n_rt <= 0.0:
						slope_roll_wrong += 1
				var n_fwd: float = nrm.dot(fwd)
				if absf(n_fwd) > 0.03:
					slope_pitch_checked += 1
					if up_w.dot(fwd) * n_fwd <= 0.0:
						slope_pitch_wrong += 1

	var sim_moved: int = 0
	var max_one_frame_aborts: int = 0
	for i: int in range(animals.size()):
		max_one_frame_aborts = maxi(max_one_frame_aborts, one_frame_aborts[i])
		if traveled[i] > 0.5:
			sim_moved += 1
		else:
			printerr("[headless_castle_screen_verify] Stuck animal: '%s' traveled only %.3fm in 20s" % [animals[i].name, traveled[i]])
	_assert(sim_moved == animals.size(), "All farm animals actively roam over 20s at 60 FPS (moved=%d/%d)" % [sim_moved, animals.size()])
	_assert(max_one_frame_aborts == 0, "No farm animal hits 1-frame WALK->IDLE abort loops (max_aborts=%d)" % max_one_frame_aborts)
	_assert(sim_out_of_zone == 0, "Farm animals never leave their wander_rect (violations=%d)" % sim_out_of_zone)
	_assert(sim_ground_err < 0.02, "Farm animals stay flush on ground (max_err=%.4fm)" % sim_ground_err)
	_assert(sim_obstacle_hits == 0, "Farm animals never enter obstacle clearance at full body_radius (hits=%d)" % sim_obstacle_hits)
	_assert(sim_peer_overlaps == 0, "Farm animals avoid each other cleanly (overlaps=%d)" % sim_peer_overlaps)
	_assert(slope_roll_checked > 0 and slope_roll_wrong == 0, "Farm animals roll WITH cross-slopes, not into them (checked=%d, wrong=%d)" % [slope_roll_checked, slope_roll_wrong])
	_assert(slope_pitch_wrong == 0, "Farm animals pitch WITH terrain slopes (checked=%d, wrong=%d)" % [slope_pitch_checked, slope_pitch_wrong])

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

	# Verify farm animals receive night readability lift & moonlight rim under moonlit_pond (all surfaces, order-independent)
	castle.apply_lighting_preset("moonlit_pond", false)
	await process_frame
	for fa: FarmAnimal in animals:
		var fa_mats: Array = fa.get("_toon_mats") as Array
		_assert(not fa_mats.is_empty(), "FarmAnimal '%s' has anime_toon_uber materials" % fa.name)
		var body_mat_count: int = 0
		for sm_v: Variant in fa_mats:
			var sm_i: ShaderMaterial = sm_v as ShaderMaterial
			if sm_i == null:
				continue
			var mname: String = String(sm_i.get_meta("mat_name", ""))
			var emit_e: float = float(sm_i.get_shader_parameter("self_emission_energy"))
			var rim_i: float = float(sm_i.get_shader_parameter("backlight_rim_intensity"))
			if mname == "mat_eye":
				_assert(emit_e >= 0.03, "FarmAnimal '%s' eye has subtle night lift (%.3f)" % [fa.name, emit_e])
				_assert(rim_i >= 0.05, "FarmAnimal '%s' eye has subtle moonlit rim (%.3f)" % [fa.name, rim_i])
			else:
				body_mat_count += 1
				_assert(emit_e >= 0.05, "FarmAnimal '%s' surface '%s' has night readability lift (%.3f)" % [fa.name, mname, emit_e])
				_assert(rim_i >= 0.20, "FarmAnimal '%s' surface '%s' has moonlit rim light at night (%.3f)" % [fa.name, mname, rim_i])
		_assert(body_mat_count >= 1, "FarmAnimal '%s' has >= 1 non-eye body material" % fa.name)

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

	# 8. Regression checks for Findings 1, 2, 4, and 5 (isolated temp roster dir)
	await _verify_review_findings(packed)

	# 9. Standalone reuse checks for FarmAnimal (Findings 3 & 4)
	await _verify_farm_animal_reuse()

	_finish(logger)


func _verify_farm_animal_reuse() -> void:
	var fa_packed: PackedScene = ResourceLoader.load(CastleScreen.FARM_ANIMAL_SCENE_PATH) as PackedScene
	_assert(fa_packed != null, "FarmAnimal reuse: farm_animal.tscn loads")
	if fa_packed == null:
		return

	# Finding 3A: standalone editor placement at hillside (45, 6.2, -30) must keep Y and wander locally
	var fa_hill: FarmAnimal = fa_packed.instantiate() as FarmAnimal
	fa_hill.position = Vector3(45.0, 6.2, -30.0)
	get_root().add_child(fa_hill)
	await process_frame
	await process_frame
	for _s: int in range(180):
		fa_hill._process(1.0 / 60.0)
	_assert(absf(fa_hill.global_position.y - 6.2) < 0.02, "Finding 3A: standalone animal keeps hillside Y=6.2 (got %.2f)" % fa_hill.global_position.y)
	var hill_d: float = Vector2(fa_hill.global_position.x - 45.0, fa_hill.global_position.z + 30.0).length()
	_assert(hill_d < 4.5, "Finding 3A: standalone animal wanders near placement without teleporting (dist=%.2f)" % hill_d)
	fa_hill.queue_free()

	# Finding 3B: configure() before add_child() must not throw !is_inside_tree() errors
	var fa_pre: FarmAnimal = fa_packed.instantiate() as FarmAnimal
	fa_pre.configure("goat", 0, Rect2(8.0, 8.0, 4.0, 4.0), Vector2(10.0, 10.0), 0.0, 9001)
	get_root().add_child(fa_pre)
	await process_frame
	_assert(Vector2(fa_pre.global_position.x - 10.0, fa_pre.global_position.z - 10.0).length() < 0.5, "Finding 3B: configure() before add_child() lands at start_xz")
	fa_pre.queue_free()

	# Finding 4A: under a 90-deg Y-rotated parent, world facing must match world walk heading
	var rot_parent: Node3D = Node3D.new()
	rot_parent.rotation = Vector3(0.0, PI * 0.5, 0.0)
	get_root().add_child(rot_parent)
	var fa_rot: FarmAnimal = fa_packed.instantiate() as FarmAnimal
	fa_rot.auto_start = false
	rot_parent.add_child(fa_rot)
	fa_rot.configure("hen", 0, Rect2(-5.0, -5.0, 10.0, 10.0), Vector2(0.0, 0.0), 0.0, 9002, "", [], Callable(), Callable(), Callable(), int(FarmAnimal.BehaviorState.WALK))
	fa_rot.set("_target_xz", Vector2(0.0, -4.0))
	for _s2: int in range(15):
		fa_rot._process(1.0 / 60.0)
	var fwd_dot: float = (-fa_rot.global_basis.z).normalized().dot(Vector3(0.0, 0.0, -1.0))
	_assert(fwd_dot > 0.9, "Finding 4A: animal under 90-deg rotated parent faces world walk direction (dot=%.3f)" % fwd_dot)
	rot_parent.queue_free()
	await process_frame
	await process_frame


func _verify_review_findings(castle_packed: PackedScene) -> void:
	var sm: Node = get_root().get_node_or_null("SaveManager")
	var wdb: Node = get_root().get_node_or_null("WardrobeDB")
	_assert(sm != null, "Findings test: SaveManager available")
	if sm == null:
		return

	_remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROSTER_DIR))
	sm.call("set_roster_base_dir", TEST_ROSTER_DIR)

	# --- Finding 1: Standard-mode wardrobe lock bypass & discarded Persona/Stables edits ---
	var created_std: Dictionary = sm.call("create_character", "Aurelia", CharacterRoster.MODE_STANDARD) as Dictionary
	_assert(bool(created_std.get("ok", false)), "Finding 1: created Standard princess")
	var std_id: String = str(sm.call("get_active_character_id"))
	_assert(not std_id.is_empty(), "Finding 1: active Standard character id resolved")
	_assert(sm.call("update_character_meta", std_id, {"owned_mounts": ["mount_pony"]}) == OK, "Finding 2: updated owned_mounts to ['mount_pony']")

	var saved_prof: PrincessProfile = sm.call("load_profile") as PrincessProfile
	saved_prof.princess_name = "Aurelia"
	saved_prof.preferred_atmosphere_id = "moonlit_pond"
	saved_prof.castle_lighting_preset_id = "sunset_terrace"
	saved_prof.set_equipped_item("INNER_TOP", &"inner_11a_tiefront_puff_crop")
	saved_prof.set_equipped_item("BOTTOM", &"bottom_12b_sleek_riding_leggings")
	sm.set("active_atmosphere_id", "moonlit_pond")
	_assert(sm.call("save_profile", saved_prof) == OK, "Finding 1: saved clean Standard profile")

	var saved_mp: MountsProfile = sm.call("load_mounts_profile") as MountsProfile
	saved_mp.equipped_ground_mount_id = &"mount_pony"
	saved_mp.equipped_flying_mount_id = &"mount_dragon" # unowned flying mount
	saved_mp.set_mount_config(&"mount_pony", {"coat_primary": Color(0.2, 0.4, 0.8, 1.0)})
	_assert(sm.call("save_mounts_profile", saved_mp) == OK, "Finding 1: saved clean mounts profile")

	# Simulate in-place mutations from Wardrobe/Persona/Stables followed by Discard
	var locked_item_id: StringName = &""
	if wdb != null:
		var gdict: Variant = wdb.get("garments")
		if gdict is Dictionary:
			for gid_v: Variant in (gdict as Dictionary).keys():
				var gid_s: String = String(gid_v)
				var gd: GarmentData = (gdict as Dictionary)[gid_v] as GarmentData
				if gd != null and gd.slot == GarmentData.GarmentSlot.OUTER_COAT and not bool(sm.call("is_wardrobe_item_allowed", StringName(gid_s))):
					locked_item_id = StringName(gid_s)
					break
	var dirty_prof: PrincessProfile = sm.get("current_profile") as PrincessProfile
	dirty_prof.princess_name = "DiscardedName"
	if not locked_item_id.is_empty():
		dirty_prof.set_equipped_item("OUTER_COAT", locked_item_id)
	var dirty_mp: MountsProfile = sm.get("current_mounts_profile") as MountsProfile
	dirty_mp.set_mount_config(&"mount_pony", {"coat_primary": Color(0.95, 0.05, 0.05, 1.0)})

	var c1: CastleScreen = castle_packed.instantiate() as CastleScreen
	c1.suppress_scene_transitions = true
	get_root().add_child(c1)
	await process_frame
	await process_frame

	var reloaded_prof: PrincessProfile = sm.get("current_profile") as PrincessProfile
	_assert(reloaded_prof.princess_name == "Aurelia", "Finding 1: Castle reloads saved name (got '%s')" % reloaded_prof.princess_name)
	if not locked_item_id.is_empty():
		_assert(reloaded_prof.get_equipped_item("OUTER_COAT") != locked_item_id, "Finding 1: Discarded locked outerwear does not leak into Castle/races")
	var sub_lbl: Label = c1.get("_header_sub_lbl") as Label
	_assert(sub_lbl != null and sub_lbl.text.contains("Aurelia"), "Finding 1: Castle nameplate shows saved princess name")
	var reloaded_mp: MountsProfile = sm.get("current_mounts_profile") as MountsProfile
	var reloaded_pony_cfg: Dictionary = reloaded_mp.get_mount_config(&"mount_pony", {})
	var coat_c: Color = reloaded_pony_cfg.get("coat_primary", Color.BLACK) as Color
	_assert(coat_c.is_equal_approx(Color(0.2, 0.4, 0.8, 1.0)), "Finding 1: Discarded mount coat color reverted from disk")

	# --- Finding 2: Standard-mode unowned mount fallbacks in Castle & Royal Stables ---
	_assert(c1.get_ground_mount() != null, "Finding 2: Owned ground mount spawned in Castle")
	_assert(c1.get_flying_mount() == null, "Finding 2: No unowned flying mount spawned in Castle when princess owns none")

	# Empty equipped_ground_mount_id in Standard mode must still pick owned mount_pony in Stables
	reloaded_mp.equipped_ground_mount_id = &""
	sm.call("save_mounts_profile", reloaded_mp)
	CastleNav.request_mounts_domain(0)
	var stables_packed: PackedScene = ResourceLoader.load(CastleScreen.MOUNTS_CONFIGURATOR_SCENE) as PackedScene
	_assert(stables_packed != null, "Finding 2: mounts_configurator.tscn loads")
	if stables_packed != null:
		var stables: Node = stables_packed.instantiate()
		get_root().add_child(stables)
		await process_frame
		await process_frame
		var active_mid: StringName = stables.get("_active_mount_id") as StringName
		_assert(active_mid == &"mount_pony", "Finding 2: Stables opens on owned mount_pony instead of locked fallback (got '%s')" % String(active_mid))
		stables.queue_free()
		await process_frame
		await process_frame

	# --- Finding 4: Per-princess Castle lighting never overwrites preferred_atmosphere_id / active_atmosphere_id ---
	_assert(c1.get_active_lighting_preset_id() == "sunset_terrace", "Finding 4: Castle loaded princess A's castle_lighting_preset_id ('sunset_terrace')")
	_assert(str(sm.get("active_atmosphere_id")) == "moonlit_pond", "Finding 4: Opening Castle did not alter SaveManager.active_atmosphere_id")
	_assert((sm.get("current_profile") as PrincessProfile).preferred_atmosphere_id == "moonlit_pond", "Finding 4: Opening Castle did not alter preferred_atmosphere_id")
	c1.apply_lighting_preset("meadowbrook_pavilion", true)
	await process_frame
	_assert(c1.get_active_lighting_preset_id() == "meadowbrook_pavilion", "Finding 4: Castle lighting changed to meadowbrook_pavilion")
	_assert((sm.get("current_profile") as PrincessProfile).castle_lighting_preset_id == "meadowbrook_pavilion", "Finding 4: castle_lighting_preset_id updated on princess A")
	_assert(str(sm.get("active_atmosphere_id")) == "moonlit_pond", "Finding 4: Changing Castle lighting preserved SaveManager.active_atmosphere_id")
	_assert((sm.get("current_profile") as PrincessProfile).preferred_atmosphere_id == "moonlit_pond", "Finding 4: Changing Castle lighting preserved preferred_atmosphere_id")
	sm.call("save_profile", sm.get("current_profile"))

	# Second princess keeps her own independent Castle lighting & atmosphere
	var created_b: Dictionary = sm.call("create_character", "Celestia", CharacterRoster.MODE_FREE) as Dictionary
	_assert(bool(created_b.get("ok", false)), "Finding 4: created second princess")
	var prof_b: PrincessProfile = sm.call("load_profile") as PrincessProfile
	prof_b.preferred_atmosphere_id = "royal_rose_garden"
	prof_b.castle_lighting_preset_id = "moonlit_pond"
	sm.set("active_atmosphere_id", "royal_rose_garden")
	sm.call("save_profile", prof_b)
	c1.queue_free()
	await process_frame
	await process_frame

	var c2: CastleScreen = castle_packed.instantiate() as CastleScreen
	c2.suppress_scene_transitions = true
	get_root().add_child(c2)
	await process_frame
	await process_frame
	_assert(c2.get_active_lighting_preset_id() == "moonlit_pond", "Finding 4: Princess B loads her own castle lighting ('moonlit_pond')")
	_assert(str(sm.get("active_atmosphere_id")) == "royal_rose_garden", "Finding 4: Princess B's active_atmosphere_id untouched")

	# --- Finding 5: Camera-glide & HUD overlap races, guarded activate_place(), stale CastleNav cleanup ---
	c2.set("_state", CastleScreen.NavState.GLIDING_TO_PLACE)
	c2.set("_active_place_id", "place_mirror")
	c2.set("_glide_t", 0.2)
	c2.last_transition_target = ""
	_assert(c2.activate_place("place_gate", true) == "", "Finding 5: activate_place() blocked while GLIDING_TO_PLACE")
	c2.call("_on_toggle_lighting_popover")
	_assert(int(c2.get("_state")) == int(CastleScreen.NavState.GLIDING_TO_MAIN), "Finding 5: Opening Lighting cancels GLIDING_TO_PLACE back to GLIDING_TO_MAIN")
	c2._process(1.0)
	_assert(int(c2.get("_state")) == int(CastleScreen.NavState.OVERVIEW) and c2.last_transition_target.is_empty(), "Finding 5: Cancelled glide finishes in OVERVIEW without yanking into sub-screen")
	c2.call("_close_lighting_popover")

	c2.set("_state", CastleScreen.NavState.GLIDING_TO_PLACE)
	c2.set("_active_place_id", "place_mirror")
	c2.set("_glide_t", 0.2)
	c2.call("_on_main_menu_pressed")
	_assert(int(c2.get("_state")) == int(CastleScreen.NavState.OVERVIEW), "Finding 5: Main Menu button cancels active glide")
	c2._process(1.0)
	_assert(c2.last_transition_target == CastleScreen.MAIN_MENU_SCENE, "Finding 5: Cancelled glide does not overwrite Main Menu transition")

	# Transition error cleans up CastleNav return hub, pending requests, and SoloRace
	c2.suppress_scene_transitions = false
	c2.call("_transition_to_subscreen", "", {"creator_mode": 1, "mounts_domain": 1, "race_mode": "solo"})
	_assert(CastleNav.get_return_hub().is_empty(), "Finding 5: Transition error clears CastleNav return hub")
	_assert(CastleNav.consume_creator_mode() == -1 and CastleNav.consume_mounts_domain() == -1, "Finding 5: Transition error clears CastleNav pending requests")
	_assert(not SoloRace.consume_pending_solo_race_launch(), "Finding 5: Transition error clears SoloRace pending launch")
	c2.suppress_scene_transitions = true

	c2.queue_free()
	await process_frame
	await process_frame

	sm.call("set_roster_base_dir", "user://")
	_remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROSTER_DIR))


func _remove_dir_recursive(abs_path: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_path):
		return
	var da: DirAccess = DirAccess.open(abs_path)
	if da == null:
		return
	da.list_dir_begin()
	var item: String = da.get_next()
	while not item.is_empty():
		if item != "." and item != "..":
			var child: String = abs_path.path_join(item)
			if da.current_is_dir():
				_remove_dir_recursive(child)
			else:
				DirAccess.remove_absolute(child)
		item = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(abs_path)


func _finish(logger: CaptureLogger) -> void:
	var runtime_errs: PackedStringArray = logger.snapshot()
	OS.remove_logger(logger)
	for e: String in runtime_errs:
		_failures.append("Runtime error: %s" % e)
		printerr("[headless_castle_screen_verify] RUNTIME ERROR: %s" % e)

	if _failures.is_empty():
		print("[headless_castle_screen_verify] PASS: scene, 10 places, 11 cameras, mounts, 13 farm animals (5 hens, 3 goats, 5 sheep), stepping, activations, 9 lighting presets, glow, persistence, and Main Menu button verified with 0 errors.")
		quit(0)
	else:
		printerr("[headless_castle_screen_verify] FAILED %d check(s)." % _failures.size())
		quit(1)
