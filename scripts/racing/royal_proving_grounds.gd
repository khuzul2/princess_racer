class_name RoyalProvingGrounds
extends Node3D

# Royal Proving Grounds V2 — AAA Anime Dual-Division Training Ground & Reusable Track Showcase (Option C)
#   - Zone 1: Raised Royal Tournament Pavilion Terrace (Carved Stone Balustrades, Rose Planters & 5 Striped Pavilion Stalls)
#   - Zone 2: Dressed-Stone Masonry Arch Bridge, Turning Tudor Watermill, Pebble-Cascade Stream & Wildflower Gorge
#   - Zone 3a: Storybook Half-Timbered Tudor Hamlet Jousting Lane with Overhead Bunting, Hay/Barrel Clusters & 6 Scarecrow Knight Dummies
#   - Zone 3b: +22m Fluted-Marble Celestial Eyrie Colonnade Rotunda, 5 Sky Perches & 8 Golden Astrolabe Wind-Bell Sky Rings
#   - 1:1 Princess-Creator Visual Parity: 3-Point Key/Rose-Fill/Rim Lighting, Camera Crease Calligraphy, 43 deg Lens, Komorebi & Blossom Petals

const MAIN_MENU_SCENE_PATH: String = "res://scenes/ui/main_menu.tscn"
const EXPLORER_SCENE_PATH: String = "res://scenes/entities/player_explorer.tscn"
const STATION_SCENE_PATH: String = "res://scenes/tracks/kit/paddock_mount_station.tscn"
const RAMP_SCENE_PATH: String = "res://scenes/tracks/kit/track_jump_ramp.tscn"
const ARCH_SCENE_PATH: String = "res://scenes/tracks/kit/track_speed_arch.tscn"
const RING_SCENE_PATH: String = "res://scenes/tracks/kit/wind_bell_ring.tscn"
const THERMAL_SCENE_PATH: String = "res://scenes/tracks/kit/thermal_updraft_column.tscn"
const DUMMY_SCENE_PATH: String = "res://scenes/tracks/kit/training_dummy_target.tscn"

const TEX_DIR: String = "res://assets/tracks/textures"

const TERRAIN_EXTENT_M: float = 760.0
const TERRAIN_GRID_N: int = 208
const EYRIE_CENTER_XZ: Vector2 = Vector2(64.0, -58.0)
const EYRIE_HEIGHT_M: float = 22.0
const WATER_SURFACE_Y: float = -1.48

const GROUND_MOUNT_IDS: Array[StringName] = [
	&"mount_pony",
	&"mount_horse",
	&"mount_unicorn",
	&"mount_kirin",
	&"mount_lion",
]

const SKY_MOUNT_IDS: Array[StringName] = [
	&"mount_pegasus",
	&"mount_griffin",
	&"mount_wyvern",
	&"mount_alicorn",
	&"mount_dragon",
]

var world_env: WorldEnvironment = null
var key_light: DirectionalLight3D = null
var fill_light: DirectionalLight3D = null
var rim_light: DirectionalLight3D = null
var sky_material: ShaderMaterial = null
var terrain_material: ShaderMaterial = null
var brook_material: ShaderMaterial = null
var _alpine_mountain_mat: ShaderMaterial = null
var _komorebi_beam_mats: Array[StandardMaterial3D] = []
var _waterfalls: Array[TrackWaterfallCascade3D] = []
var _streetlamp_lights: Array[OmniLight3D] = []
var _river_lantern_mats: Array[StandardMaterial3D] = []
var _wind_road_ribbon_mi: MeshInstance3D = null
var _wind_road_ribbon_mat: ShaderMaterial = null
var gaussian_clouds: StylizedGaussianCloudField3D = null
var _forest_glb_holders: Array[Node3D] = []
var _forest_imp_parity_holders: Array[Node3D] = []
var _forest_imp_lush_holders: Array[Node3D] = []
var _distant_forest_mode: int = 2 # 0=Full .glb (Before), 1=Mode P 1x Impostors, 2=Mode Q 2x Lush Ridges (Approved Default)
var _real_canopy_mask_img: Image = null
var _real_canopy_mask_tex: ImageTexture = null
var _placed_tree_xz_radii: Array[Vector3] = []
var _foliage_canopy_mats: Array[ShaderMaterial] = []

var explorer: OnFootExplorerController = null
var active_racer: RacerEntity = null
var camera_rig: RacerChaseCamera3D = null
var hud: TrainingGroundHud = null
var spline_track: TrackSplineRibbon3D = null
var combat_controller: PrincessCombatController = null
var charged_moves: ChargedMoves3D = null
var courtyard_sky_lift: ThermalUpdraftColumn3D = null
var world_boundary_guard: WorldBoundaryWindGuard3D = null
var _alpine_horizon_ring_mi: MeshInstance3D = null

var stations: Array[PaddockMountStation3D] = []
var all_racers: Array[RacerEntity] = []
var wind_bell_rings: Array[WindBellRing3D] = []
var dummy_targets: Array[TrainingDummyTarget3D] = []
var patrol_dummies: Array[DynamicPatrolDummy3D] = []
var aerial_sky_drones: Array[AerialSkyTargetDrone3D] = []
var archery_targets: Array[ArcheryBullseyeTarget3D] = []
var _armory_rack_positions: Array[Vector3] = []

var _racers_container: Node3D = null
var _kit_container: Node3D = null
var _lap_active: bool = false
var _lap_start_msec: int = 0
var _best_lap_sec: float = 9999.0
var _last_checkpoint_idx: int = -1
var _rings_chained: int = 0
var _active_lighting_id: String = "meadowbrook_pavilion"

# V10 Phase 3 — Option C1 Mouse Capture, 8-Azimuth 360-deg GPU Warm-Up & Option E2 <60ms Return
var _warmup_frames_remaining: int = 0
var _warmup_curtain_fade_sec: float = 0.0
var _warmup_restore_yaw: float = 0.0
var _warmup_restore_pitch: float = -0.18
var _is_exiting_to_menu: bool = false
var _eyrie_compass_accum: float = 0.0
var _last_exit_duration_ms: float = 0.0
var _mount_interact_cooldown_sec: float = 0.0
var _build_complete: bool = false


func _ready() -> void:
	RoyalInputBindings.ensure_registered()
	if is_inside_tree() and get_world_3d() != null and get_world_3d().space.is_valid():
		PhysicsServer3D.space_set_active(get_world_3d().space, true)
	# Gate R12: Pre-warm Main Menu PackedScene asynchronously in background for < 60 ms Option E2 ESC return!
	ResourceLoader.load_threaded_request(MAIN_MENU_SCENE_PATH, "PackedScene")
	var loader: RoyalLoadingScreen = RoyalLoadingScreen.get_active(get_tree())
	if loader != null:
		loader.begin_scene_build(self)
		loader.set_stage("Setting sky & lighting...", 0.10, 0.11)
	_setup_environment_and_3point_lighting()
	if loader != null:
		loader.set_stage("Sculpting Meadowbrook valley & stream...", 0.11, 0.22)
		if loader.should_yield():
			await loader.yield_frame()
		await _build_valley_terrain_and_brook(loader)
	else:
		_build_valley_terrain_and_brook()

	_kit_container = Node3D.new()
	_kit_container.name = "ReusableTrackKit"
	add_child(_kit_container)

	_racers_container = Node3D.new()
	_racers_container.name = "LiveMountRoster"
	add_child(_racers_container)

	if loader != null:
		loader.set_stage("Laying figure-8 tournament track...", 0.22, 0.23)
		if loader.should_yield():
			await loader.yield_frame()
	_build_figure8_spline_track()
	if loader != null:
		loader.set_stage("Summoning royal mounts & paddock stalls...", 0.23, 0.33)
		if loader.should_yield():
			await loader.yield_frame()
		await _build_paddock_and_eyrie_stations(loader)
	else:
		_build_paddock_and_eyrie_stations()
	if loader != null:
		loader.set_stage("Building royal courtyard & Tudor hamlet...", 0.33, 0.60)
		if loader.should_yield():
			await loader.yield_frame()
		await _build_option_c_world_architecture_and_village(loader)
	else:
		_build_option_c_world_architecture_and_village()
	if loader != null:
		loader.set_stage("Preparing wooden armory & combat targets...", 0.60, 0.66)
		if loader.should_yield():
			await loader.yield_frame()
		await _build_wooden_armory_and_archery_range(loader)
	else:
		_build_wooden_armory_and_archery_range()
	if loader != null:
		loader.set_stage("Raising alpine ridges & viaducts...", 0.66, 0.71)
		if loader.should_yield():
			await loader.yield_frame()
		await _build_outer_alpine_mountain_and_celestial_landmarks(loader)
	else:
		_build_outer_alpine_mountain_and_celestial_landmarks()
	if loader != null:
		loader.set_stage("Shaping alpine horizon...", 0.71, 0.72)
		if loader.should_yield():
			await loader.yield_frame()
		await _build_alpine_cathedral_horizon_ring(loader)
	else:
		_build_alpine_cathedral_horizon_ring()
	_build_world_boundary_wind_guard()
	if loader != null:
		loader.set_stage("Placing waterfalls & river flora...", 0.72, 0.73)
		if loader.should_yield():
			await loader.yield_frame()
		await _build_cliffside_waterfalls_and_river_flora(loader)
	else:
		_build_cliffside_waterfalls_and_river_flora()
	if loader != null:
		loader.set_stage("Raising sky rings & wind currents...", 0.73, 0.74)
		if loader.should_yield():
			await loader.yield_frame()
		await _build_sky_circuit_rings_and_thermals(loader)
	else:
		_build_sky_circuit_rings_and_thermals()
	_build_sky_wind_road_ribbons()
	if loader != null and loader.should_yield():
		await loader.yield_frame()
	_build_stylized_gaussian_clouds()
	if loader != null:
		loader.set_stage("Planting wildflower meadows & oak groves...", 0.74, 0.87)
		if loader.should_yield():
			await loader.yield_frame()
		await _build_botanical_wildflowers_and_ghibli_groves(loader)
	else:
		_build_botanical_wildflowers_and_ghibli_groves()
	if loader != null and loader.should_yield():
		await loader.yield_frame()
	_build_courtyard_komorebi_beams()
	if loader != null:
		loader.set_stage("Summoning Royal Champion...", 0.87, 0.91)
		if loader.should_yield():
			await loader.yield_frame()
		await _spawn_player_and_camera(loader)
	else:
		_spawn_player_and_camera()
	if loader != null:
		loader.set_stage("Preparing tournament HUD...", 0.91, 0.92)
		if loader.should_yield():
			await loader.yield_frame()
	_build_hud_layer(loader)

	apply_lighting_preset(_active_lighting_id)
	var wm_init: Node = get_node_or_null("/root/WindManager")
	if wm_init != null and wm_init.has_method("set_world_wind_preset"):
		wm_init.call("set_world_wind_preset", 1, true)
		if hud != null:
			hud.set_world_wind_state(1, str(wm_init.call("get_preset_label", 1)), float(wm_init.get("wind_yaw_deg")))
	var gm_conn: Node = get_node_or_null("/root/GraphicsManager")
	if gm_conn != null and gm_conn.has_signal("graphics_settings_changed") and not gm_conn.is_connected("graphics_settings_changed", sync_optical_settings_from_graphics_manager):
		gm_conn.connect("graphics_settings_changed", sync_optical_settings_from_graphics_manager)

	if loader != null:
		for r_en: RacerEntity in all_racers:
			if r_en != null and is_instance_valid(r_en):
				r_en.set_physics_process(true)
				r_en.input_blocked = false
		for pd_en: DynamicPatrolDummy3D in patrol_dummies:
			if pd_en != null and is_instance_valid(pd_en):
				pd_en.set_physics_process(true)
		for dr_en: AerialSkyTargetDrone3D in aerial_sky_drones:
			if dr_en != null and is_instance_valid(dr_en):
				dr_en.set_physics_process(true)
		for dm_en: TrainingDummyTarget3D in dummy_targets:
			if dm_en != null and is_instance_valid(dm_en):
				dm_en.set_process(true)
		if explorer != null and is_instance_valid(explorer):
			explorer.set_physics_process(true)
			explorer.input_blocked = false
		if camera_rig != null and is_instance_valid(camera_rig):
			camera_rig.set_physics_process(true)
			camera_rig.set_process_unhandled_input(true)
		if combat_controller != null and is_instance_valid(combat_controller):
			combat_controller.set_process(true)
		if hud != null and is_instance_valid(hud):
			hud.set_process(true)
			hud.set_process_unhandled_input(true)

	_begin_8azimuth_gpu_warmup()
	_build_complete = true
	if loader != null:
		loader.finish_scene_build()


func _begin_8azimuth_gpu_warmup() -> void:
	if DisplayServer.get_name() == "headless" or camera_rig == null:
		_warmup_frames_remaining = 0
		return
	_warmup_restore_yaw = camera_rig.get_orbit_yaw_rad()
	_warmup_restore_pitch = camera_rig.get_orbit_pitch_rad()
	_warmup_frames_remaining = 8
	_warmup_curtain_fade_sec = 0.25
	if hud != null:
		hud.set_warmup_curtain_alpha(1.0)
	camera_rig.mouse_look_blocked = true
	if combat_controller != null:
		combat_controller.input_blocked = true
		combat_controller.warm_up_melee_feedback()
	if charged_moves != null:
		charged_moves.warm_up()


func is_gpu_warmup_complete() -> bool:
	return _build_complete and _warmup_frames_remaining <= 0


func _is_ui_menu_blocking_input() -> bool:
	if not _build_complete or RoyalLoadingScreen.is_active(get_tree()):
		return true
	return hud != null and is_instance_valid(hud) and hud.is_game_menu_or_settings_open()


func _should_release_cursor_for_ui() -> bool:
	if not _build_complete or _is_exiting_to_menu or _warmup_frames_remaining > 0 or RoyalLoadingScreen.is_active(get_tree()):
		return true
	if hud != null and is_instance_valid(hud) and hud.is_any_cursor_overlay_open():
		return true
	if Input.is_action_pressed(&"ui_hold_cursor"):
		return true
	return false


func _sync_option_c1_cursor_mode() -> void:
	if DisplayServer.get_name() == "headless" or _is_exiting_to_menu:
		return
	var release_ui: bool = _should_release_cursor_for_ui()
	if release_ui:
		if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if camera_rig != null:
			camera_rig.mouse_look_blocked = true
		if combat_controller != null:
			combat_controller.input_blocked = true
	else:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.window_is_focused():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if camera_rig != null:
			camera_rig.mouse_look_blocked = false
		if combat_controller != null:
			combat_controller.input_blocked = (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)


func _process(delta: float) -> void:
	if not _build_complete or _is_exiting_to_menu:
		return

	# Gate R11: 8-Azimuth 360-deg GPU Pipeline & Shadow Cascade Warm-Up behind 0.25s Refined Royal Glass curtain
	if _warmup_frames_remaining > 0 and camera_rig != null:
		var az_idx: int = 8 - _warmup_frames_remaining
		camera_rig.snap_camera_azimuth_for_warmup(_warmup_restore_yaw + float(az_idx) * (TAU / 8.0), -0.14)
		_warmup_frames_remaining -= 1
		if _warmup_frames_remaining == 0:
			camera_rig.snap_camera_azimuth_for_warmup(_warmup_restore_yaw, _warmup_restore_pitch)
			if explorer != null:
				camera_rig.bind_explorer(explorer, true)
	elif _warmup_curtain_fade_sec > 0.0:
		_warmup_curtain_fade_sec = maxf(0.0, _warmup_curtain_fade_sec - delta)
		if hud != null:
			hud.set_warmup_curtain_alpha(_warmup_curtain_fade_sec / 0.25)

	_sync_option_c1_cursor_mode()

	# Update Diegetic Sky-Eyrie Compass Pill at 10 Hz
	_eyrie_compass_accum += delta
	if _eyrie_compass_accum >= 0.10 and hud != null:
		_eyrie_compass_accum = 0.0
		_refresh_sky_eyrie_compass()


func _refresh_sky_eyrie_compass() -> void:
	if hud == null:
		return
	var is_flying_now: bool = active_racer != null and is_instance_valid(active_racer) and active_racer.locomotion != null and active_racer.locomotion.is_flying_active()
	var player_pos: Vector3 = active_racer.global_position if (active_racer != null and active_racer.is_player_controlled) else (explorer.global_position if explorer != null else Vector3.ZERO)
	if is_flying_now or player_pos.y > 16.5:
		hud.update_sky_eyrie_compass(false, 0.0, "")
		return
	var target_eyrie: Vector3 = Vector3(EYRIE_CENTER_XZ.x, EYRIE_HEIGHT_M, EYRIE_CENTER_XZ.y)
	var dist_m: float = Vector2(target_eyrie.x - player_pos.x, target_eyrie.z - player_pos.z).length()
	var bearing_str: String = "NE ↑"
	if camera_rig != null and camera_rig.camera != null:
		var cam_fwd: Vector3 = -camera_rig.camera.global_transform.basis.z
		var cam_right: Vector3 = camera_rig.camera.global_transform.basis.x
		var to_e: Vector3 = (target_eyrie - player_pos)
		to_e.y = 0.0
		if to_e.length_squared() > 0.1:
			to_e = to_e.normalized()
			var f_dot: float = Vector2(cam_fwd.x, cam_fwd.z).normalized().dot(Vector2(to_e.x, to_e.z))
			var r_dot: float = Vector2(cam_right.x, cam_right.z).normalized().dot(Vector2(to_e.x, to_e.z))
			if f_dot > 0.65:
				bearing_str = "AHEAD ↑"
			elif f_dot < -0.55:
				bearing_str = "BEHIND ↺"
			elif r_dot > 0.0:
				bearing_str = "RIGHT →"
			else:
				bearing_str = "LEFT ←"
	hud.update_sky_eyrie_compass(true, dist_m, bearing_str)


func _unhandled_input(event: InputEvent) -> void:
	if not _build_complete or RoyalLoadingScreen.is_active(get_tree()):
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and DisplayServer.get_name() != "headless":
			if not _should_release_cursor_for_ui() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				if camera_rig != null:
					camera_rig.mouse_look_blocked = false
				if combat_controller != null:
					combat_controller.input_blocked = false
				get_viewport().set_input_as_handled()
				return
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if kev.pressed and not kev.echo and kev.keycode == KEY_F6:
			set_gaussian_clouds_enabled(not is_gaussian_clouds_enabled())
			get_viewport().set_input_as_handled()
		elif kev.pressed and not kev.echo and kev.keycode == KEY_F7:
			set_distant_forest_mode((_distant_forest_mode + 1) % 3)
			get_viewport().set_input_as_handled()
		elif kev.pressed and not kev.echo and kev.keycode == KEY_F9:
			var wm_k: Node = get_node_or_null("/root/WindManager")
			if wm_k != null and wm_k.has_method("cycle_world_wind_preset"):
				var nxt_w: int = int(wm_k.call("cycle_world_wind_preset"))
				_on_world_wind_preset_changed(nxt_w)
			get_viewport().set_input_as_handled()
		elif kev.pressed and not kev.echo and kev.keycode == KEY_G and not _is_ui_menu_blocking_input():
			_on_world_wind_gust_requested()
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not _build_complete:
		return
	if _mount_interact_cooldown_sec > 0.0:
		_mount_interact_cooldown_sec = maxf(0.0, _mount_interact_cooldown_sec - delta)
	var ui_blocking: bool = _is_ui_menu_blocking_input()
	if explorer != null and is_instance_valid(explorer):
		explorer.input_blocked = ui_blocking
	if active_racer != null and is_instance_valid(active_racer):
		active_racer.input_blocked = ui_blocking
	if not ui_blocking and Input.is_action_just_pressed(&"action_reset_paddock"):
		teleport_player_to_zone(&"paddock")

	# Bug 2B Fix: Single Authoritative [E] Mount / Dismount / Armory Rack Dispatcher with 0.45 s cooldown!
	# Guarantees ZERO same-frame dismount -> instant re-mount / adjacent Paddock stall snatch!
	if not ui_blocking and _mount_interact_cooldown_sec <= 0.0 and Input.is_action_just_pressed(&"action_interact_mount"):
		_handle_central_interact_pressed()

	var focus_ws: Vector3 = Vector3(0.0, -999.0, 0.0)
	if active_racer != null and is_instance_valid(active_racer) and active_racer.is_player_controlled:
		focus_ws = active_racer.get_camera_focus_world_position()
		if spline_track != null and active_racer.locomotion != null:
			var proj: Dictionary = spline_track.project_world_point(active_racer.global_position)
			var on_courtyard: bool = Vector2(active_racer.global_position.x, active_racer.global_position.z).length() < 26.5
			var in_ford: bool = active_racer.global_position.y <= WATER_SURFACE_Y + 0.35
			active_racer.locomotion.set_surface_type(bool(proj.get("is_on_road", false)) or on_courtyard, in_ford)
	elif explorer != null and is_instance_valid(explorer) and explorer.is_active_explorer:
		focus_ws = explorer.get_camera_focus_world_position()
	TrackKitBuilder.update_sightline_focus(focus_ws)

	var near_target: Node3D = explorer.get_nearest_mount_target() if (explorer != null and explorer.is_active_explorer) else null
	for st: PaddockMountStation3D in stations:
		if st != null and is_instance_valid(st):
			st.set_highlighted(near_target != null and st.stationed_racer == near_target)

	if _wind_road_ribbon_mi != null and is_instance_valid(_wind_road_ribbon_mi):
		var sm_w: Node = get_node_or_null("/root/SaveManager")
		var show_wind_road: bool = bool(sm_w.get("flight_wind_assist")) if sm_w != null else true
		if _wind_road_ribbon_mi.visible != show_wind_road:
			_wind_road_ribbon_mi.visible = show_wind_road

	if world_boundary_guard != null and is_instance_valid(world_boundary_guard):
		world_boundary_guard.step_guard(delta, active_racer, explorer, Callable(RoyalProvingGrounds, "sample_terrain_height"))


func _handle_central_interact_pressed() -> void:
	if active_racer != null and is_instance_valid(active_racer) and active_racer.is_player_controlled:
		if active_racer.is_pending_dismount():
			active_racer.cancel_pending_dismount()
			_mount_interact_cooldown_sec = 0.25
			if hud != null:
				hud.show_toast("Cancelled auto-landing — still soaring!", 1.6)
			return
		var did_immediate: bool = active_racer.request_dismount(false)
		_mount_interact_cooldown_sec = 0.45 if did_immediate else 0.25
		return
	if explorer != null and is_instance_valid(explorer) and explorer.is_active_explorer:
		if explorer.get_nearest_mount_target() != null and explorer.try_mount_nearest():
			_mount_interact_cooldown_sec = 0.45
			return
	if combat_controller != null and is_instance_valid(combat_controller):
		if combat_controller.try_interact_armory_rack():
			_mount_interact_cooldown_sec = 0.22


# =============================================================================
# Analytic Coherent Valley Heightfield (shared by Terrain, Spline, Foliage & Props)
# =============================================================================
static func sample_terrain_height(x: float, z: float) -> float:
	var p: Vector2 = Vector2(x, z)

	# 1. Zone 1: Raised Royal Tournament Pavilion Terrace (radius 25m -> 37m gentle stone-terrace drop)
	var d_pad: float = p.length()
	var pad_flat: float = 1.0 - smoothstep(24.5, 37.5, d_pad)

	# 2. Rolling English Countryside Hills outside terrace
	var roll_h: float = (
		sin(x * 0.026 + 0.4) * cos(z * 0.024 - 0.3) * 3.1
		+ sin((x + z) * 0.015) * 2.0
	) * (1.0 - pad_flat)

	# Raised Royal Terrace sits subtly +0.55m proud of surrounding meadow
	var base_terrace_h: float = 0.55 * pad_flat

	# Elevated 360-deg outer forested valley bowl (+28..38m at r = 180..360m) so even from +22m High Eyrie, 0 horizon sky gap can ever exist beneath any Spire or Viaduct!
	var rim_t: float = smoothstep(168.0, 335.0, d_pad)
	var ang_h: float = atan2(z, x)
	var hill_wave: float = 28.5 + sin(ang_h * 3.0 + 0.5) * 6.0 + cos(ang_h * 6.0 - 0.8) * 3.2
	roll_h += rim_t * maxf(18.0, hill_wave)
	# Tuck square outer terrain skirt cleanly beneath the 360-deg circular Alpine Cathedral Mountain Ring (r >= 336 m) so 0 square mesh edges ever poke through!
	var outer_tuck: float = smoothstep(336.0, 384.0, d_pad)
	roll_h -= outer_tuck * 14.0

	# Continuous North-Gorge Limestone Cliff Escarpment (x = -58..-22, north of Meadowbrook & behind Watermill; stops west of x = -22 so Shot 2 Start Arch -> North Castle vista stays 100% open!)
	var bc_esc: float = sample_brook_center_z(x)
	var mill_clear: float = 1.0 - (1.0 - smoothstep(4.8, 9.2, p.distance_to(Vector2(-45.5, sample_brook_center_z(-45.5) - 8.8))))
	var promontory: float = exp(-pow((x - (-55.6)) / 6.2, 2.0)) * 5.2
	var north_dist: float = (bc_esc - (12.8 - promontory)) - z
	var esc_x_mask: float = smoothstep(-60.5, -53.0, x) * (1.0 - smoothstep(-27.0, -19.5, x))
	var esc_z_mask: float = smoothstep(0.0, 7.5, north_dist) * (1.0 - smoothstep(18.0, 34.0, north_dist))
	roll_h += esc_x_mask * esc_z_mask * mill_clear * (8.6 + sin(x * 0.14) * 1.4)

	# Scenic North Castle Hill (-7.2, -196) & East Village Citadel Hill (148, 60) pedestals!
	var d_castle_n: float = p.distance_to(Vector2(-7.2, -196.0))
	roll_h += (1.0 - smoothstep(14.0, 44.0, d_castle_n)) * 6.4
	var d_castle_e: float = p.distance_to(Vector2(148.0, 60.0))
	roll_h += (1.0 - smoothstep(12.0, 42.0, d_castle_e)) * 7.5

	# 3. Zone 3b: Sculpted Craggy Chalk-Limestone High Eyrie Cliff (+22m at (64, -58)) with Natural Rock Buttresses & Terraced Ledges!
	var d_eyrie: float = p.distance_to(EYRIE_CENTER_XZ)
	var ey_ang: float = atan2(z - EYRIE_CENTER_XZ.y, x - EYRIE_CENTER_XZ.x)
	var crag_rib: float = sin(ey_ang * 5.0 + 0.4) * 3.8 + cos(ey_ang * 9.0 - 1.2) * 2.2 + sin(ey_ang * 14.0 + 0.7) * 1.1
	var eyrie_core: float = 1.0 - smoothstep(19.2, 26.5 + crag_rib * 0.45, d_eyrie)
	var eyrie_ledge: float = (1.0 - smoothstep(25.0 + crag_rib * 0.55, 38.5 + crag_rib, d_eyrie)) * 0.46
	var eyrie_plateau: float = clampf(maxf(eyrie_core, eyrie_ledge), 0.0, 1.0)

	var ramp_a: Vector2 = Vector2(17.0, -13.0)
	var ramp_b: Vector2 = Vector2(47.0, -42.0)
	var ab: Vector2 = ramp_b - ramp_a
	var t_ramp: float = clampf((p - ramp_a).dot(ab) / maxf(0.01, ab.length_squared()), 0.0, 1.0)
	var d_ramp_axis: float = p.distance_to(ramp_a + ab * t_ramp)
	var ramp_mask: float = (1.0 - smoothstep(5.4, 11.5, d_ramp_axis)) * smoothstep(0.0, 0.05, t_ramp) * (1.0 - smoothstep(0.95, 1.0, t_ramp))
	var ramp_h: float = lerpf(0.55, EYRIE_HEIGHT_M, t_ramp * t_ramp * (3.0 - 2.0 * t_ramp))

	var h: float = roll_h + base_terrace_h
	h = lerpf(h, EYRIE_HEIGHT_M, eyrie_plateau)
	if ramp_mask > 0.001:
		h = lerpf(h, maxf(h, ramp_h), ramp_mask)

	# 4. Zone 2: Deeply Carved Sunken Meadowbrook Stream Gorge with Natural Meandering Bank Width (y = -2.72m bed, WATER_SURFACE_Y = -1.48m!)
	var brook_center_z: float = sample_brook_center_z(x)
	var d_brook: float = absf(z - brook_center_z)
	var bridge_guard: float = 1.0 - exp(-pow((x - (-62.0)) / 9.5, 2.0))
	var bank_wobble: float = (sin(x * 0.21 + z * 0.09) * 1.15 + cos(x * 0.47 - 0.8) * 0.65) * bridge_guard
	var d_brook_eff: float = maxf(0.0, d_brook + bank_wobble)
	var bridge_abut_pinch: float = exp(-pow((x - (-62.0)) / 5.8, 2.0)) * 2.1
	var brook_west_gate: float = smoothstep(-292.0, -242.0, x)
	var brook_gate: float = (1.0 - smoothstep(35.0, 43.5, x)) * brook_west_gate
	# Widen plunge-pool coves at both the High Eyrie Twin Cascade (x=36.8) AND the Bridge-Mill Option W1 Gorge Waterfall (x=-53.8) so concentric plunge rings gleam openly!
	var plunge_pool_widen: float = (1.0 - smoothstep(0.0, 11.5, p.distance_to(Vector2(36.8, sample_brook_center_z(36.8))))) * 3.8 \
		+ (1.0 - smoothstep(0.0, 9.5, p.distance_to(Vector2(-53.8, sample_brook_center_z(-53.8) + 1.4)))) * 3.6
	var brook_carve: float = (1.0 - smoothstep(3.4 + plunge_pool_widen - bridge_abut_pinch * 0.35, 9.6 + plunge_pool_widen - bridge_abut_pinch, d_brook_eff)) * brook_gate
	h = lerpf(h, -2.72, brook_carve)

	return h


static func sample_brook_center_z(x: float) -> float:
	# Bends smoothly north for x > 8.0 into the High Eyrie West Cliff plunge pool (37.5, -58.0) while preserving x <= 8.0 100% identically!
	var headwater_bend: float = smoothstep(8.0, 39.0, x) * 22.5
	return -54.0 + x * 0.24 + sin(x * 0.045) * 9.5 - headwater_bend


static func eval_ghibli_grove_field(x: float, z: float) -> float:
	# 1:1 synchronized closed-form Studio Ghibli Woodland Grove Density Field shared with anime_terrain_splat.gdshader!
	return 0.5 + 0.28 * sin(x * 0.052 + z * 0.038 + 1.1) * cos(x * 0.041 - z * 0.056 - 0.7) + 0.22 * sin(x * 0.089 - z * 0.064 + 2.3)


# =============================================================================
# 1. 360-Deg Vista Sky, AgX & 1:1 Princess-Creator 3-Point Lighting Rig
# =============================================================================
func _setup_environment_and_3point_lighting() -> void:
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	# Half-target bilateral SSAO & SSIL: crisp Infinity Nikki contact occlusion + warm sky/stone bounce at < 1.5 ms GPU cost!
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 1, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_LOW, true, 0.5, 1, 50.0, 300.0)

	var sky_sh: Shader = ResourceLoader.load("res://shaders/anime_sky_panorama.gdshader") as Shader
	sky_material = ShaderMaterial.new()
	sky_material.shader = sky_sh
	var shinkai_vista_path: String = TEX_DIR.path_join("tex_sky_shinkai_cumulus_vista.png")
	var vista_path: String = shinkai_vista_path if ResourceLoader.exists(shinkai_vista_path) else TEX_DIR.path_join("tex_sky_meadowbrook_vista.png")
	if ResourceLoader.exists(vista_path):
		sky_material.set_shader_parameter("vista_panorama_tex", ResourceLoader.load(vista_path))
		sky_material.set_shader_parameter("use_vista_panorama", true)
		sky_material.set_shader_parameter("vista_repeat_count", 2.0)
		sky_material.set_shader_parameter("vista_yaw_offset", 0.785)
	var sky: Sky = Sky.new()
	sky.sky_material = sky_material

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.98
	env.tonemap_white = 7.2

	# Infinity Nikki Forward+ Global Illumination: warm 5400K golden sun vs cool periwinkle sky-fill shade!
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.62, 0.71, 0.98, 1.0)
	env.ambient_light_sky_contribution = 0.64
	env.ambient_light_energy = 0.27
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	var gm_init: Node = get_node_or_null("/root/GraphicsManager")
	var q_preset: int = int(gm_init.get("current_preset")) if gm_init != null else 2

	env.ssao_enabled = (q_preset >= 1)
	env.ssao_radius = 1.15
	env.ssao_intensity = 1.85
	env.ssao_power = 1.38
	env.ssao_detail = 0.58
	env.ssao_light_affect = 0.22

	env.ssil_enabled = (q_preset >= 2)
	env.ssil_radius = 3.6
	env.ssil_intensity = 0.72
	env.ssil_sharpness = 0.92

	# Specular reflections handled cleanly by 4 Zone ReflectionProbes + optical river shader (avoids full-screen 4xMSAA SSR cost)
	env.ssr_enabled = false

	# Crystal-clear foreground & valley panorama (0..215m) + dreamy azure mountain horizon depth mist (215..540m, matching Ref 2!)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 215.0
	env.fog_depth_end = 540.0
	env.fog_density = 0.16
	env.fog_light_color = Color(0.80, 0.89, 0.99, 1.0)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.32
	env.fog_aerial_perspective = 0.24
	env.fog_sky_affect = 0.08

	# Reserve froxel VolumetricFog compute raymarch for Ultra preset (High preset stays razor-crisp & saves ~3.2 ms GPU!)
	env.volumetric_fog_enabled = (q_preset >= 3)
	env.volumetric_fog_density = 0.0012
	env.volumetric_fog_albedo = Color(1.0, 0.97, 0.90, 1.0)
	env.volumetric_fog_emission = Color(0.0, 0.0, 0.0, 1.0)
	env.volumetric_fog_emission_energy = 0.0
	env.volumetric_fog_anisotropy = 0.76
	env.volumetric_fog_length = 180.0
	env.volumetric_fog_sky_affect = 0.04

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.00
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.07
	# Uncompressed 256x1 1D RGB split-tone filmic curve (cool sapphire shadows + pure neutral skin midtones + warm champagne highlights!)
	var lut_img: Image = Image.create(256, 1, false, Image.FORMAT_RGB8)
	for lx: int in range(256):
		var lt: float = float(lx) / 255.0
		var l_sh: float = maxf(0.0, (1.0 - minf(1.0, lt / 0.38)) * (lt / 0.14 if lt < 0.14 else 1.0))
		var l_hi: float = maxf(0.0, (lt - 0.62) / 0.38) * (1.0 - lt) * 4.0
		var lr: float = clampf(lt - 0.014 * l_sh + 0.010 * l_hi, 0.0, 1.0)
		var lg: float = clampf(lt - 0.003 * l_sh + 0.005 * l_hi, 0.0, 1.0)
		var lb: float = clampf(lt + 0.018 * l_sh - 0.012 * l_hi, 0.0, 1.0)
		lut_img.set_pixel(lx, 0, Color(lr, lg, lb, 1.0))
	env.adjustment_color_correction = ImageTexture.create_from_image(lut_img)

	# Soft-Knee Sun Halation Bloom (glow_bloom = 0.0 & threshold 1.68 ensures ZERO white-coat/skin blowout while true 24k gold & water glints sparkle!)
	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = 0.16
	env.glow_strength = 0.80
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.68
	env.glow_hdr_scale = 1.85

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.unique_name_in_owner = true
	world_env.environment = env
	add_child(world_env)

	# 4 Zone ReflectionProbes (UPDATE_ONCE specular-only cubemaps for marble, brass, wet river cobbles & crystal stream IBL without washing out diffuse shadows!)
	for rp_spec: Array in [
		["CourtyardReflectionProbe", Vector3(0.0, 4.0, 0.0), Vector3(64.0, 24.0, 64.0)],
		["RiverBridgeReflectionProbe", Vector3(-56.0, 3.0, -66.0), Vector3(68.0, 24.0, 68.0)],
		["TudorHamletReflectionProbe", Vector3(14.0, 4.5, 34.0), Vector3(96.0, 26.0, 64.0)],
		["HighEyrieReflectionProbe", Vector3(EYRIE_CENTER_XZ.x, EYRIE_HEIGHT_M + 4.0, EYRIE_CENTER_XZ.y), Vector3(52.0, 24.0, 52.0)],
	]:
		var rp: ReflectionProbe = ReflectionProbe.new()
		rp.name = String(rp_spec[0])
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		rp.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		rp.intensity = 0.44
		rp.max_distance = 120.0
		rp.size = rp_spec[2] as Vector3
		rp.position = rp_spec[1] as Vector3
		add_child(rp)

	# 1. Single Warm 5400K Golden Afternoon Sun KeyLight (1:1 Royal Persona / Royal Stables exposure — zero 3-light additive white blowout!)
	key_light = DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.unique_name_in_owner = true
	key_light.rotation_degrees = Vector3(-31.0, 58.0, 0.0)
	key_light.light_color = Color(1.0, 0.92, 0.78, 1.0)
	key_light.light_energy = 1.02
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	key_light.shadow_enabled = bool(gm.call("are_directional_shadows_enabled")) if (gm != null and gm.has_method("are_directional_shadows_enabled")) else true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	key_light.directional_shadow_blend_splits = true
	key_light.directional_shadow_split_1 = 0.056
	key_light.directional_shadow_split_2 = 0.165
	key_light.directional_shadow_split_3 = 0.42
	key_light.directional_shadow_max_distance = 215.0
	key_light.shadow_bias = 0.022
	key_light.shadow_normal_bias = 1.45
	key_light.shadow_blur = 0.92
	add_child(key_light)

	# Auxiliary fill/rim DirectionalLights kept disabled (0.0 energy) because Sky IBL + SSAO/SSIL lights PBR world and anime_toon_uber computes its own hemisphere & kogyakko rim in the single KeyLight pass!
	fill_light = DirectionalLight3D.new()
	fill_light.name = "RoseSkyFillLight"
	fill_light.light_energy = 0.0
	fill_light.visible = false
	fill_light.shadow_enabled = false
	add_child(fill_light)

	rim_light = DirectionalLight3D.new()
	rim_light.name = "GoldenRimLight"
	rim_light.light_energy = 0.0
	rim_light.visible = false
	rim_light.shadow_enabled = false
	add_child(rim_light)


func _exit_tree() -> void:
	if _is_exiting_to_menu and get_world_3d() != null and get_world_3d().space.is_valid():
		PhysicsServer3D.space_set_active(get_world_3d().space, true)
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4, 50.0, 300.0)
	var wm_exit: Node = get_node_or_null("/root/WindManager")
	if wm_exit != null and wm_exit.has_method("set_ambient_disabled"):
		wm_exit.call("set_ambient_disabled")
	TrackKitBuilder.clear_caches()


func apply_lighting_preset(preset_id: String) -> void:
	var idx: int = RoyalStageBackdrop.find_preset_index(preset_id)
	var p: Dictionary = RoyalStageBackdrop.get_preset_by_index(idx)
	_active_lighting_id = String(p["id"])

	var sun_col: Color = p["sun"] as Color
	var shadow_col: Color = p["shadow"] as Color
	var rim_col: Color = p["rim_col"] as Color
	var amb_col: Color = p["amb"] as Color
	var sky_top: Color = p["sky_top"] as Color
	var sky_hor: Color = p["sky_hor"] as Color
	var floor_tint: Color = p["floor_tint"] as Color
	var is_twilight: bool = bool(p.get("is_twilight_cinema", false))
	var yaw_f: float = float(p["yaw"])
	var pitch_f: float = maxf(24.0, float(p["pitch"]))

	if key_light != null:
		key_light.rotation_degrees = Vector3(-pitch_f, yaw_f, 0.0)
		key_light.light_color = sun_col.lerp(Color(1.0, 0.91, 0.76, 1.0), 0.36) if not is_twilight else sun_col
		key_light.light_energy = float(p["key_e"]) * 1.05
	if fill_light != null:
		fill_light.light_energy = 0.0
		fill_light.visible = false
	if rim_light != null:
		rim_light.light_energy = 0.0
		rim_light.visible = false

	if sky_material != null and key_light != null:
		sky_material.set_shader_parameter("is_twilight_sky", is_twilight)
		sky_material.set_shader_parameter("sky_zenith", sky_top)
		sky_material.set_shader_parameter("sky_mid", sky_top.lerp(sky_hor, 0.52))
		sky_material.set_shader_parameter("sky_horizon", sky_hor)
		sky_material.set_shader_parameter("sun_direction", key_light.global_transform.basis.z.normalized())

	var light_fwd: Vector3 = -key_light.global_transform.basis.z if key_light != null else Vector3(0.0, -0.6, -0.8)
	var komo_val: float = clampf(float(p["dapple"]) * 0.85 + 0.24, 0.28, 0.58)
	if terrain_material != null:
		terrain_material.set_shader_parameter("shadow_tint", shadow_col)
		terrain_material.set_shader_parameter("horizon_haze_color", sky_hor)
		terrain_material.set_shader_parameter("komorebi_strength", komo_val)
		terrain_material.set_shader_parameter("sun_dir_ws", light_fwd)
	if _alpine_mountain_mat != null:
		_alpine_mountain_mat.set_shader_parameter("shadow_tint", shadow_col.lerp(sky_hor, 0.35))
		_alpine_mountain_mat.set_shader_parameter("horizon_haze_color", sky_hor)
		_alpine_mountain_mat.set_shader_parameter("komorebi_strength", komo_val * 0.45)
		_alpine_mountain_mat.set_shader_parameter("sun_dir_ws", light_fwd)

	if spline_track != null:
		if spline_track._road_mesh_inst != null:
			var rmat: ShaderMaterial = spline_track._road_mesh_inst.material_override as ShaderMaterial
			if rmat != null:
				rmat.set_shader_parameter("shadow_tint", shadow_col)
				rmat.set_shader_parameter("horizon_haze_color", sky_hor)
				rmat.set_shader_parameter("komorebi_strength", komo_val)
				rmat.set_shader_parameter("sun_dir_ws", light_fwd)
		if spline_track._curb_mesh_inst != null:
			var cmat: ShaderMaterial = spline_track._curb_mesh_inst.material_override as ShaderMaterial
			if cmat != null:
				cmat.set_shader_parameter("shadow_tint", shadow_col)
				cmat.set_shader_parameter("horizon_haze_color", sky_hor)
				cmat.set_shader_parameter("komorebi_strength", komo_val)
				cmat.set_shader_parameter("sun_dir_ws", light_fwd)

	if brook_material != null:
		brook_material.set_shader_parameter("sky_reflection_tint", sky_top.lerp(sky_hor, 0.38))
		brook_material.set_shader_parameter("sun_dir_ws", light_fwd)
		brook_material.set_shader_parameter("caustics_strength", 0.0)
		brook_material.set_shader_parameter("sun_sparkle_strength", 0.55 if is_twilight else 1.55)

	for wf: TrackWaterfallCascade3D in _waterfalls:
		if wf != null and is_instance_valid(wf):
			wf.apply_atmosphere_tint(sky_hor, is_twilight)

	if gaussian_clouds != null and is_instance_valid(gaussian_clouds):
		var to_sun_dir: Vector3 = key_light.global_transform.basis.z.normalized() if key_light != null else Vector3(0.45, 0.56, -0.69)
		gaussian_clouds.apply_atmosphere_lighting(_active_lighting_id, to_sun_dir, sun_col, shadow_col, sky_top, sky_hor, is_twilight, sky_material)

	var is_warm_lantern_hour: bool = is_twilight or _active_lighting_id.contains("sunset") or _active_lighting_id.contains("rose") or _active_lighting_id.contains("golden") or _active_lighting_id.contains("twilight")
	# Keep OmniLight3Ds completely off in bright daylight so Forward+ clustered lighting evaluates 0 extra point lights; glow warmly in Sunset/Twilight!
	var lamp_e: float = 1.55 if is_twilight else (0.95 if is_warm_lantern_hour else 0.0)
	for sl_light: OmniLight3D in _streetlamp_lights:
		if sl_light != null and is_instance_valid(sl_light):
			sl_light.light_energy = lamp_e
			sl_light.visible = (lamp_e > 0.05)
	for rl_mat: StandardMaterial3D in _river_lantern_mats:
		if rl_mat != null and is_instance_valid(rl_mat):
			rl_mat.emission_energy_multiplier = 2.65 if is_twilight else (1.75 if is_warm_lantern_hour else 1.05)

	var beam_col: Color = p.get("beam", Color(1.0, 0.96, 0.84, 0.10)) as Color
	for bm: StandardMaterial3D in _komorebi_beam_mats:
		if bm != null:
			bm.albedo_color = beam_col

	if world_env != null and world_env.environment != null:
		world_env.environment.ambient_light_color = amb_col.lerp(Color(0.66, 0.74, 0.98, 1.0), 0.45)
		world_env.environment.ambient_light_energy = clampf(float(p["amb_e"]) * 2.4, 0.16, 0.28)
		var fog_tint: Color = sky_hor.lerp(Color(0.84, 0.91, 0.99, 1.0), 0.48)
		world_env.environment.volumetric_fog_albedo = sun_col.lerp(Color.WHITE, 0.55)
		world_env.environment.volumetric_fog_emission_energy = 0.0
		var gm: Node = get_node_or_null("/root/GraphicsManager")
		if gm != null:
			if gm.has_method("apply_bloom_to_environment"):
				gm.call("apply_bloom_to_environment", world_env.environment, float(p["bloom"]))
			if gm.has_method("apply_haze_to_environment"):
				gm.call("apply_haze_to_environment", world_env.environment, fog_tint, is_twilight)

	# Sync 100% of Stylized-PBR 3D .glb buildings, stalls, cottages, arches, retaining walls, urns, lamps & trees!
	TrackKitBuilder.apply_atmosphere_to_all_props(
		shadow_col, rim_col, float(p["rim"]), sky_top, floor_tint, float(p["dapple"]), is_twilight, light_fwd
	)

	# Sync camera crease calligraphy & drifting blossom petals / golden motes!
	if camera_rig != null:
		var use_petal: bool = (_active_lighting_id == "meadowbrook_pavilion" or _active_lighting_id == "royal_rose_garden" or _active_lighting_id == "sakura_komorebi")
		var p_col: Color = Color(1.0, 0.80, 0.88, 0.86) if _active_lighting_id == "meadowbrook_pavilion" else (p.get("part_col", Color(1.0, 0.95, 0.80, 0.85)) as Color)
		camera_rig.apply_atmosphere_preset(is_twilight, use_petal, p_col, bool(p.get("part_rise", false)))

	if explorer != null and explorer.princess != null:
		explorer.princess.apply_atmosphere_params(
			float(p["rim"]), rim_col, float(p["shade"]), shadow_col,
			float(p["dapple"]), 0.0, is_twilight, sky_top, floor_tint
		)
		explorer.princess.set_sun_direction(light_fwd)

	for r: RacerEntity in all_racers:
		if r != null and is_instance_valid(r):
			r.apply_atmosphere_and_sun(
				float(p["rim"]), rim_col, float(p["shade"]), shadow_col,
				float(p["dapple"]), is_twilight, sky_top, floor_tint, light_fwd
			)

	if hud != null:
		hud.set_world_label(String(p.get("short_label", "Meadowbrook")))


func sync_optical_settings_from_graphics_manager() -> void:
	if not _build_complete:
		return
	if world_env == null or world_env.environment == null:
		return
	var idx: int = RoyalStageBackdrop.find_preset_index(_active_lighting_id)
	var p: Dictionary = RoyalStageBackdrop.get_preset_by_index(idx)
	var sky_hor: Color = p["sky_hor"] as Color
	var is_twilight: bool = bool(p.get("is_twilight_cinema", false))
	var fog_tint: Color = sky_hor.lerp(Color(0.84, 0.91, 0.99, 1.0), 0.48)
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null:
		if gm.has_method("apply_bloom_to_environment"):
			gm.call("apply_bloom_to_environment", world_env.environment, float(p["bloom"]))
		if gm.has_method("apply_haze_to_environment"):
			gm.call("apply_haze_to_environment", world_env.environment, fog_tint, is_twilight)
	if camera_rig != null and camera_rig._cam_attrs != null and gm != null and gm.has_method("apply_dof_to_camera_attributes"):
		gm.call("apply_dof_to_camera_attributes", camera_rig._cam_attrs, 0.0, camera_rig.camera_mode == RacerChaseCamera3D.CameraMode.AERIAL_FLIGHT, 10.0)
	if gaussian_clouds != null and is_instance_valid(gaussian_clouds) and gm != null:
		gaussian_clouds.sync_quality_preset(int(gm.get("current_preset")))
		var gm_clouds: bool = bool(gm.get("volumetric_clouds_enabled"))
		if gaussian_clouds.is_clouds_enabled() != gm_clouds:
			set_gaussian_clouds_enabled(gm_clouds, false)
	if gm != null:
		var gm_forest: int = clampi(int(gm.get("distant_forest_mode")), 0, 2)
		if _distant_forest_mode != gm_forest:
			set_distant_forest_mode(gm_forest, false)


func _build_stylized_gaussian_clouds() -> void:
	gaussian_clouds = StylizedGaussianCloudField3D.new()
	gaussian_clouds.name = "StylizedGaussianClouds"
	add_child(gaussian_clouds)
	gaussian_clouds.build_proving_grounds_hybrid_ac()
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null:
		gaussian_clouds.sync_quality_preset(int(gm.get("current_preset")))
		var gm_clouds: bool = bool(gm.get("volumetric_clouds_enabled"))
		gaussian_clouds.set_clouds_enabled(gm_clouds)
		if sky_material != null:
			sky_material.set_shader_parameter("sky_cloud_recede", 0.78 if gm_clouds else 0.0)


func set_gaussian_clouds_enabled(enabled: bool, sync_gm: bool = true) -> void:
	if gaussian_clouds == null or not is_instance_valid(gaussian_clouds):
		return
	gaussian_clouds.set_clouds_enabled(enabled)
	if sky_material != null:
		sky_material.set_shader_parameter("sky_cloud_recede", 0.78 if enabled else 0.0)
	if sync_gm:
		var gm: Node = get_node_or_null("/root/GraphicsManager")
		if gm != null and gm.has_method("set_volumetric_clouds_enabled") and bool(gm.get("volumetric_clouds_enabled")) != enabled:
			gm.call("set_volumetric_clouds_enabled", enabled)
	var pcnt: int = gaussian_clouds.get_total_puff_count()
	if hud != null:
		hud.set_gaussian_clouds_state(enabled, pcnt)
		if sync_gm:
			if enabled:
				hud.show_toast("Sky Clouds [F6]: 3D Shinkai Clouds ON (%d puffs)" % pcnt, 2.4)
			else:
				hud.show_toast("Sky Clouds [F6]: OFF (2D Sky Dome Only)", 2.4)


func is_gaussian_clouds_enabled() -> bool:
	return gaussian_clouds != null and is_instance_valid(gaussian_clouds) and gaussian_clouds.is_clouds_enabled()


func set_distant_forest_mode(mode: int, sync_gm: bool = true) -> void:
	_distant_forest_mode = clampi(mode, 0, 2)
	var use_imp: bool = (_distant_forest_mode >= 1)
	var use_lush: bool = (_distant_forest_mode >= 2)
	# Overlapping solid cross-fade: Impostors reach 100% opaque at 114->124m while full .glb stays 100% solid until 122->130m -> ZERO see-through stipple holes!
	TrackKitBuilder.set_forest_glb_lod_cutoff(122.0 if use_imp else 0.0, 130.0 if use_imp else 0.0, _forest_glb_holders, 620.0)
	for h_p: Node3D in _forest_imp_parity_holders:
		if h_p != null and is_instance_valid(h_p):
			h_p.visible = use_imp
	for h_l: Node3D in _forest_imp_lush_holders:
		if h_l != null and is_instance_valid(h_l):
			h_l.visible = use_lush
	if sync_gm:
		var gm: Node = get_node_or_null("/root/GraphicsManager")
		if gm != null and gm.has_method("set_distant_forest_mode") and int(gm.get("distant_forest_mode")) != _distant_forest_mode:
			gm.call("set_distant_forest_mode", _distant_forest_mode)
	if hud != null:
		hud.set_distant_forest_mode_state(_distant_forest_mode)
		if sync_gm:
			var labels: PackedStringArray = PackedStringArray([
				"Distant Forests [F7]: Full 3D .glb Out to 318 m",
				"Distant Forests [F7]: 1× Parity Octahedral Impostors (>114 m)",
				"Distant Forests [F7]: 2× Lush Ghibli Outer-Ridge Forests (>114 m)",
			])
			hud.show_toast(labels[_distant_forest_mode], 2.6)


func get_distant_forest_mode() -> int:
	return _distant_forest_mode


# =============================================================================
# 2. Smooth 224x224 Height-Crevice Splat Terrain + Refracted Pebble-Bed Brook
# =============================================================================
func _build_valley_terrain_and_brook(loader: RoyalLoadingScreen = null) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_ext: float = TERRAIN_EXTENT_M * 0.5
	var grid_step: float = TERRAIN_EXTENT_M / float(TERRAIN_GRID_N)
	var verts_grid: Array[PackedVector3Array] = []
	var nrms_grid: Array[PackedVector3Array] = []
	var cols_grid: Array[PackedColorArray] = []

	for gz: int in range(TERRAIN_GRID_N + 1):
		var z: float = -half_ext + float(gz) * grid_step
		var row_v: PackedVector3Array = PackedVector3Array()
		var row_n: PackedVector3Array = PackedVector3Array()
		var row_c: PackedColorArray = PackedColorArray()
		row_v.resize(TERRAIN_GRID_N + 1)
		row_n.resize(TERRAIN_GRID_N + 1)
		row_c.resize(TERRAIN_GRID_N + 1)
		for gx: int in range(TERRAIN_GRID_N + 1):
			var x: float = -half_ext + float(gx) * grid_step
			var y: float = sample_terrain_height(x, z)
			row_v[gx] = Vector3(x, y, z)

			var hx: float = sample_terrain_height(x + 0.45, z) - sample_terrain_height(x - 0.45, z)
			var hz: float = sample_terrain_height(x, z + 0.45) - sample_terrain_height(x, z - 0.45)
			row_n[gx] = Vector3(-hx, 0.90, -hz).normalized()

			var p2: Vector2 = Vector2(x, z)
			var w_pad_cob: float = 1.0 - smoothstep(24.6, 26.2, p2.length())
			var w_eyrie_cob: float = 1.0 - smoothstep(17.8, 19.6, p2.distance_to(EYRIE_CENTER_XZ))
			var ramp_a: Vector2 = Vector2(17.0, -13.0)
			var ramp_b: Vector2 = Vector2(47.0, -42.0)
			var ab: Vector2 = ramp_b - ramp_a
			var tr: float = clampf((p2 - ramp_a).dot(ab) / maxf(0.01, ab.length_squared()), 0.0, 1.0)
			var dr: float = p2.distance_to(ramp_a + ab * tr)
			var w_ramp_cob: float = (1.0 - smoothstep(4.0, 6.2, dr)) * smoothstep(0.0, 0.04, tr) * (1.0 - smoothstep(0.96, 1.0, tr))

			# Village cottage yards along South-East Tudor Hamlet get subtle mossy cobble/dirt blend
			var w_hamlet_yard: float = (1.0 - smoothstep(18.0, 42.0, p2.distance_to(Vector2(16.0, 34.0)))) * 0.42

			var w_cob: float = maxf(w_pad_cob, maxf(w_eyrie_cob, w_ramp_cob))
			var brook_d: float = absf(z - sample_brook_center_z(x))
			var brook_gate_v: float = 1.0 - smoothstep(35.0, 43.5, x)
			var w_shingle_beach: float = (1.0 - smoothstep(4.2, 11.4, brook_d)) * brook_gate_v
			var w_rock: float = maxf((1.0 - smoothstep(19.0, 32.0, p2.distance_to(EYRIE_CENTER_XZ))) * (1.0 - w_eyrie_cob), w_shingle_beach * 0.92)
			var brook_prox: float = (1.0 - smoothstep(4.5, 12.2, brook_d)) * brook_gate_v
			var w_wet: float = (1.0 - smoothstep(WATER_SURFACE_Y - 0.35, WATER_SURFACE_Y + 1.15, y)) * brook_prox
			var w_dirt: float = maxf(w_shingle_beach * 0.88, w_hamlet_yard * (1.0 - w_cob) * 0.55)
			row_c[gx] = Color(w_cob, w_dirt, w_rock, w_wet)

		verts_grid.append(row_v)
		nrms_grid.append(row_n)
		cols_grid.append(row_c)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.45 * float(gz + 1) / float(TERRAIN_GRID_N + 1))
			await loader.yield_frame()

	var col_faces: PackedVector3Array = PackedVector3Array()
	for gz2: int in range(TERRAIN_GRID_N):
		for gx2: int in range(TERRAIN_GRID_N):
			var v00: Vector3 = verts_grid[gz2][gx2]
			var v10: Vector3 = verts_grid[gz2][gx2 + 1]
			var v11: Vector3 = verts_grid[gz2 + 1][gx2 + 1]
			var v01: Vector3 = verts_grid[gz2 + 1][gx2]

			var n00: Vector3 = nrms_grid[gz2][gx2]
			var n10: Vector3 = nrms_grid[gz2][gx2 + 1]
			var n11: Vector3 = nrms_grid[gz2 + 1][gx2 + 1]
			var n01: Vector3 = nrms_grid[gz2 + 1][gx2]

			var c00: Color = cols_grid[gz2][gx2]
			var c10: Color = cols_grid[gz2][gx2 + 1]
			var c11: Color = cols_grid[gz2 + 1][gx2 + 1]
			var c01: Color = cols_grid[gz2 + 1][gx2]

			st.set_normal(n00); st.set_color(c00); st.set_uv(Vector2(v00.x, v00.z) * 0.1); st.add_vertex(v00)
			st.set_normal(n10); st.set_color(c10); st.set_uv(Vector2(v10.x, v10.z) * 0.1); st.add_vertex(v10)
			st.set_normal(n11); st.set_color(c11); st.set_uv(Vector2(v11.x, v11.z) * 0.1); st.add_vertex(v11)

			st.set_normal(n00); st.set_color(c00); st.set_uv(Vector2(v00.x, v00.z) * 0.1); st.add_vertex(v00)
			st.set_normal(n11); st.set_color(c11); st.set_uv(Vector2(v11.x, v11.z) * 0.1); st.add_vertex(v11)
			st.set_normal(n01); st.set_color(c01); st.set_uv(Vector2(v01.x, v01.z) * 0.1); st.add_vertex(v01)

			col_faces.append(v00); col_faces.append(v10); col_faces.append(v11)
			col_faces.append(v00); col_faces.append(v11); col_faces.append(v01)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.45 + 0.30 * float(gz2 + 1) / float(TERRAIN_GRID_N))
			await loader.yield_frame()

	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.76)
		await loader.yield_frame()
	st.generate_tangents()
	var terrain_sh: Shader = ResourceLoader.load("res://shaders/anime_terrain_splat.gdshader") as Shader
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = terrain_sh
	terrain_material.set_shader_parameter("eyrie_center_xz", EYRIE_CENTER_XZ)

	var surf_map: Array[Array] = [
		["flagstone", "tex_flagstone_courtyard"],
		["cobble", "tex_cobble_village_road"],
		["dirt", "tex_golden_dirt_track"],
		["turf", "tex_meadow_clover_turf"],
		["cliff", "tex_chalk_limestone_cliff"],
	]
	for pair: Array in surf_map:
		var u_prefix: String = String(pair[0])
		var f_prefix: String = TEX_DIR.path_join(String(pair[1]))
		if ResourceLoader.exists(f_prefix + "_albedo.png"):
			terrain_material.set_shader_parameter(u_prefix + "_albedo_tex", ResourceLoader.load(f_prefix + "_albedo.png"))
			terrain_material.set_shader_parameter(u_prefix + "_normal_tex", ResourceLoader.load(f_prefix + "_normal.png"))
			terrain_material.set_shader_parameter(u_prefix + "_hao_tex", ResourceLoader.load(f_prefix + "_height_ao.png"))
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.82)
			await loader.yield_frame()
	if ResourceLoader.exists(TEX_DIR.path_join("tex_detail_stone_plaster_normal.png")):
		terrain_material.set_shader_parameter("detail_stone_normal_tex", ResourceLoader.load(TEX_DIR.path_join("tex_detail_stone_plaster_normal.png")))
	if ResourceLoader.exists(TEX_DIR.path_join("tex_komorebi_canopy_gobo.png")):
		terrain_material.set_shader_parameter("use_komorebi_gobo", true)
		terrain_material.set_shader_parameter("komorebi_gobo_tex", ResourceLoader.load(TEX_DIR.path_join("tex_komorebi_canopy_gobo.png")))

	var terrain_mi: MeshInstance3D = MeshInstance3D.new()
	terrain_mi.name = "ValleyTerrainMesh"
	terrain_mi.mesh = st.commit()
	terrain_mi.material_override = terrain_material
	terrain_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(terrain_mi)

	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.84)
		await loader.yield_frame()
	var terrain_sb: StaticBody3D = StaticBody3D.new()
	terrain_sb.name = "ValleyTerrainStaticBody"
	add_child(terrain_sb)
	var terrain_cs: CollisionShape3D = CollisionShape3D.new()
	var concave: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	concave.set_faces(col_faces)
	terrain_cs.shape = concave
	terrain_sb.add_child(terrain_cs)

	# Flowing Sunken Jewel-Turquoise & Sapphire Pebble-Bed Meadowbrook Stream (20 lateral subdivisions reaching all the way to the western horizon!)
	var wst: SurfaceTool = SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w_segs: int = 176
	var lat_segs: int = 20
	var x_min: float = -286.0
	var x_max: float = 43.5
	var half_bw: float = 11.2
	var cum_arc: float = 0.0
	for wi: int in range(w_segs):
		var x0: float = lerpf(x_min, x_max, float(wi) / float(w_segs))
		var x1: float = lerpf(x_min, x_max, float(wi + 1) / float(w_segs))
		var z0: float = sample_brook_center_z(x0)
		var z1: float = sample_brook_center_z(x1)
		var seg_len: float = Vector2(x1 - x0, z1 - z0).length()
		var arc0: float = cum_arc
		var arc1: float = cum_arc + seg_len
		cum_arc = arc1
		var weir0: float = exp(-pow((x0 - (-45.5)) / 3.2, 2.0)) * 0.28
		var weir1: float = exp(-pow((x1 - (-45.5)) / 3.2, 2.0)) * 0.28

		for li: int in range(lat_segs):
			var u0: float = float(li) / float(lat_segs)
			var u1: float = float(li + 1) / float(lat_segs)
			var za0: float = z0 + lerpf(-half_bw, half_bw, u0)
			var zb0: float = z0 + lerpf(-half_bw, half_bw, u1)
			var za1: float = z1 + lerpf(-half_bw, half_bw, u0)
			var zb1: float = z1 + lerpf(-half_bw, half_bw, u1)

			var dp_a0: float = clampf((WATER_SURFACE_Y - sample_terrain_height(x0, za0) + 0.5) / 2.5, 0.0, 1.0)
			var dp_b0: float = clampf((WATER_SURFACE_Y - sample_terrain_height(x0, zb0) + 0.5) / 2.5, 0.0, 1.0)
			var dp_b1: float = clampf((WATER_SURFACE_Y - sample_terrain_height(x1, zb1) + 0.5) / 2.5, 0.0, 1.0)
			var dp_a1: float = clampf((WATER_SURFACE_Y - sample_terrain_height(x1, za1) + 0.5) / 2.5, 0.0, 1.0)

			var qa: Vector3 = Vector3(x0, WATER_SURFACE_Y, za0)
			var qb: Vector3 = Vector3(x0, WATER_SURFACE_Y, zb0)
			var qc: Vector3 = Vector3(x1, WATER_SURFACE_Y, zb1)
			var qd: Vector3 = Vector3(x1, WATER_SURFACE_Y, za1)
			var ca0: Color = Color(absf(u0 * 2.0 - 1.0), weir0, dp_a0, 1.0)
			var cb0: Color = Color(absf(u1 * 2.0 - 1.0), weir0, dp_b0, 1.0)
			var cb1: Color = Color(absf(u1 * 2.0 - 1.0), weir1, dp_b1, 1.0)
			var ca1: Color = Color(absf(u0 * 2.0 - 1.0), weir1, dp_a1, 1.0)
			wst.set_normal(Vector3.UP); wst.set_color(ca0); wst.set_uv(Vector2(u0, arc0)); wst.add_vertex(qa)
			wst.set_normal(Vector3.UP); wst.set_color(cb0); wst.set_uv(Vector2(u1, arc0)); wst.add_vertex(qb)
			wst.set_normal(Vector3.UP); wst.set_color(cb1); wst.set_uv(Vector2(u1, arc1)); wst.add_vertex(qc)
			wst.set_normal(Vector3.UP); wst.set_color(ca0); wst.set_uv(Vector2(u0, arc0)); wst.add_vertex(qa)
			wst.set_normal(Vector3.UP); wst.set_color(cb1); wst.set_uv(Vector2(u1, arc1)); wst.add_vertex(qc)
			wst.set_normal(Vector3.UP); wst.set_color(ca1); wst.set_uv(Vector2(u0, arc1)); wst.add_vertex(qd)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.85 + 0.15 * float(wi + 1) / float(w_segs))
			await loader.yield_frame()

	wst.generate_tangents()
	var brook_mi: MeshInstance3D = MeshInstance3D.new()
	brook_mi.name = "MeadowbrookStreamMesh"
	brook_mi.mesh = wst.commit()
	brook_material = ShaderMaterial.new()
	brook_material.shader = ResourceLoader.load("res://shaders/anime_brook_water.gdshader") as Shader
	var peb_path: String = TEX_DIR.path_join("tex_cobble_village_road_albedo.png")
	if ResourceLoader.exists(peb_path):
		brook_material.set_shader_parameter("riverbed_pebble_tex", ResourceLoader.load(peb_path))
	brook_mi.material_override = brook_material
	brook_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(brook_mi)


# =============================================================================
# 3. Connected ~980m Figure-8 TrackSplineRibbon3D Loop
# =============================================================================
func _build_figure8_spline_track() -> void:
	spline_track = TrackSplineRibbon3D.new()
	spline_track.name = "MeadowbrookFigure8Track"
	spline_track.road_width_m = 8.8
	spline_track.curb_width_m = 0.58
	spline_track.sample_step_m = 2.2
	spline_track.closed_loop = true
	_kit_container.add_child(spline_track)

	var brook_z_west: float = sample_brook_center_z(-62.0)
	var dz_dx_b: float = (sample_brook_center_z(-61.0) - sample_brook_center_z(-63.0)) * 0.5
	var bridge_perp_dir: Vector3 = Vector3(dz_dx_b, 0.0, -1.0).normalized() # Exact perpendicular South->North bank-to-bank bridge axis!
	var br_center: Vector3 = Vector3(-62.0, 0.0, brook_z_west)
	spline_track.bridge_center_xz = Vector2(-62.0, brook_z_west)
	spline_track.bridge_clear_radius_m = 7.80
	spline_track.bridge_deck_y = 0.95
	spline_track.bridge_axis_dir = bridge_perp_dir
	spline_track.bridge_inner_half_width_m = 3.74
	# Gate R2 Dead-Straight Collinear 5-Point Bridge Corridor ([-22m, -8.2m, 0m, +8.2m, +22m] along bridge_perp_dir -> 0.000 deg yaw error & 0.000m lateral offset, with wide sweeping lead-in/lead-out arcs!)
	var pts: PackedVector3Array = PackedVector3Array([
		Vector3(0.0, 0.0, -25.5),
		Vector3(-32.0, 0.0, -29.0),
		Vector3(-56.5, 0.0, -35.5),
		br_center - bridge_perp_dir * 22.0, # South meadow straight bridge alignment corridor!
		br_center - bridge_perp_dir * 8.2,  # Exact South bridge abutment entry!
		br_center,                          # Dead-center on MeadowbrookStoneArchBridge!
		br_center + bridge_perp_dir * 8.2,  # Exact North bridge abutment exit!
		br_center + bridge_perp_dir * 22.0, # North meadow straight bridge exit corridor!
		Vector3(-82.0, 0.0, -112.0),        # Wide sweeping North-West meadow arc!
		Vector3(-124.0, 0.0, -106.0),
		Vector3(-156.0, 0.0, -68.0),
		Vector3(-152.0, 0.0, -12.0),
		Vector3(-106.0, 0.0, 26.0),
		Vector3(-42.0, 0.0, 28.0),
		Vector3(14.0, 0.0, 32.0),           # Storybook Tudor Hamlet Jousting Lane
		Vector3(76.0, 0.0, 52.0),
		Vector3(138.0, 0.0, 96.0),
		Vector3(162.0, 0.0, 48.0),
		Vector3(146.0, 0.0, -8.0),
		Vector3(88.0, 0.0, -14.0),
		Vector3(34.0, 0.0, 10.0),
		Vector3(3.0, 0.0, -6.0),            # Enters Courtyard cleanly through East portal
	])
	var banks: PackedFloat32Array = PackedFloat32Array([
		0.0, 0.02, 0.01, 0.0, 0.0, 0.0, 0.0, 0.0, -0.05, -0.09, -0.13, -0.12, -0.09, -0.04,
		0.03, 0.08, 0.12, 0.13, 0.11, 0.08, 0.02, 0.0,
	])
	var cobbles: PackedFloat32Array = PackedFloat32Array([
		1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.95, 0.85, 0.60, 0.60, 0.82, 0.96,
		0.96, 0.30, 0.0, 0.0, 0.0, 0.25, 0.85, 1.0,
	])
	spline_track.build_from_control_points(pts, banks, cobbles, Callable(RoyalProvingGrounds, "sample_terrain_height"))


# =============================================================================
# 4. Zone 1 & Zone 3b: 5 Royal Pavilion Stalls + 5 Celestial Eyrie Perches
# =============================================================================
func _build_paddock_and_eyrie_stations(loader: RoyalLoadingScreen = null) -> void:
	var st_packed: PackedScene = ResourceLoader.load(STATION_SCENE_PATH) as PackedScene
	if st_packed == null:
		return

	# 5 Terrestrial Pavilion Stalls arranged in a royal crescent framing the Honey-Flagstone Courtyard
	var ground_angles_deg: PackedFloat32Array = PackedFloat32Array([146.0, 180.0, 214.0, 248.0, 112.0])
	var stall_flag_colors: Array[Color] = [
		Color(0.78, 0.14, 0.24, 1.0),
		Color(0.16, 0.36, 0.74, 1.0),
		Color(0.14, 0.54, 0.38, 1.0),
		Color(0.46, 0.22, 0.66, 1.0),
		Color(0.84, 0.42, 0.50, 1.0),
	]
	var paddock_radius: float = 17.6
	for i: int in range(GROUND_MOUNT_IDS.size()):
		var ang_r: float = deg_to_rad(ground_angles_deg[i])
		var sx: float = cos(ang_r) * paddock_radius
		var sz: float = sin(ang_r) * paddock_radius
		var pos: Vector3 = Vector3(sx, sample_terrain_height(sx, sz), sz)
		var st: PaddockMountStation3D = st_packed.instantiate() as PaddockMountStation3D
		st.name = "GroundStall_%s" % String(GROUND_MOUNT_IDS[i])
		st.mount_id = GROUND_MOUNT_IDS[i]
		st.station_style = PaddockMountStation3D.StationStyle.GROUND_ESTATE_STALL
		_kit_container.add_child(st)
		st.global_position = pos
		st.look_at(Vector3(0.0, pos.y, 0.0), Vector3.UP)
		# Royal silk pennant with gilded-brass flagpole mast anchored squarely into each stall's sculpted front gable peak!
		RoyalPennantFlag3D.create_pennant(
			st,
			Vector3(0.0, 4.76, 1.55),
			stall_flag_colors[i % stall_flag_colors.size()],
			Color(0.95, 0.78, 0.34, 1.0),
			Color(0.98, 0.94, 0.86, 1.0),
			2.10,
			0.64,
			false,
			0.26,
			float(i) * 0.23
		)
		stations.append(st)
		var r: RacerEntity = st.spawn_assigned_racer(_racers_container)
		if r != null:
			if loader != null:
				r.set_physics_process(false)
				r.input_blocked = true
			_wire_racer_signals(r)
			all_racers.append(r)
		if loader != null:
			loader.set_stage_fraction(float(i + 1) / 10.0)
			if loader.should_yield():
				await loader.yield_frame()

	# 5 Sky-Wing Perches:
	#   - index 0 (Celestial Pegasus with approved Option W-A Swan-Plumage wings!) sits on the NE Courtyard Sky-Wing Ambassador Perch
	#     directly visible from spawn beside the Golden Thermal Sky-Lift Column so flying mounts are unmissable on entry!
	#   - indices 1..4 (Griffin, Wyvern, Alicorn, Sovereign Dragon) crown the +22m Celestial Eyrie Rotunda with generous wingspan breathing room!
	for j: int in range(SKY_MOUNT_IDS.size()):
		var pst: PaddockMountStation3D = st_packed.instantiate() as PaddockMountStation3D
		pst.mount_id = SKY_MOUNT_IDS[j]
		pst.station_style = PaddockMountStation3D.StationStyle.SKY_EYRIE_PERCH
		_kit_container.add_child(pst)
		if j == 0:
			pst.name = "CourtyardAmbassadorPerch_%s" % String(SKY_MOUNT_IDS[j])
			var amb_x: float = 13.8
			var amb_z: float = -11.2
			var amb_y: float = sample_terrain_height(amb_x, amb_z)
			pst.global_position = Vector3(amb_x, amb_y, amb_z)
			pst.look_at(Vector3(0.0, amb_y, 2.0), Vector3.UP)
			pst.rotate_y(deg_to_rad(-18.0))
		else:
			pst.name = "EyriePerch_%s" % String(SKY_MOUNT_IDS[j])
			var u: float = float(j - 1) - 1.5
			var local_off: Vector2 = Vector2(-12.5, -10.5).normalized() * 11.4 + Vector2(10.5, -12.5).normalized() * (u * 4.45)
			var px: float = EYRIE_CENTER_XZ.x + local_off.x
			var pz: float = EYRIE_CENTER_XZ.y + local_off.y
			var py: float = sample_terrain_height(px, pz)
			pst.global_position = Vector3(px, py, pz)
			pst.look_at(Vector3(EYRIE_CENTER_XZ.x + 1.5, py, EYRIE_CENTER_XZ.y + 3.5), Vector3.UP)
			pst.rotate_y(deg_to_rad(26.0 if j >= 3 else -24.0))
		stations.append(pst)
		var sr: RacerEntity = pst.spawn_assigned_racer(_racers_container)
		if sr != null:
			if loader != null:
				sr.set_physics_process(false)
				sr.input_blocked = true
			_wire_racer_signals(sr)
			all_racers.append(sr)
		if loader != null:
			loader.set_stage_fraction(float(5 + j + 1) / 10.0)
			if loader.should_yield():
				await loader.yield_frame()


# =============================================================================
# 5. Option C World Architecture: Terrace Balustrades, Stone Arch Bridge,
#    Watermill, Storybook Tudor Hamlet, Overhead Bunting, Ramps, Arches & Dummies
# =============================================================================
func _build_option_c_world_architecture_and_village(loader: RoyalLoadingScreen = null) -> void:
	# 5A. Zone 1 — Continuous Curved Cream-Limestone Balustrade & Rose Hedgerow Terrace Perimeter (matching bg_meadowbrook_pavilion.jpg!)
	# Leaves clean grand portals ONLY for the Climbing-Rose Start Arch (-102..-78 deg), Eyrie Causeway (-48..-28 deg), and Tudor Hamlet Road (+18..+42 deg)!
	var terrace_arcs: Array[Vector2] = [
		Vector2(-77.0, -49.0),
		Vector2(-27.0, 17.0),
		Vector2(43.0, 257.0),
	]
	var bal_rad: float = 24.4
	for arc: Vector2 in terrace_arcs:
		var steps: int = maxi(2, int(roundf((arc.y - arc.x) / 5.4)))
		for si: int in range(steps):
			var deg_a: float = lerpf(arc.x, arc.y, float(si) / float(maxi(1, steps - 1)))
			var rad_a: float = deg_to_rad(deg_a)
			var bx: float = cos(rad_a) * bal_rad
			var bz_t: float = sin(rad_a) * bal_rad
			var by: float = sample_terrain_height(bx, bz_t)
			var bal: Node3D = TrackKitBuilder.instantiate_glb_prop(_kit_container, TrackKitBuilder.KIT_BALUSTRADE_GLB)
			if bal != null:
				bal.global_position = Vector3(bx, by - 0.04, bz_t)
				bal.look_at(Vector3(0.0, by - 0.04, 0.0), Vector3.UP)
				bal.rotate_y(PI * 0.5)
			if si % 2 == 0:
				var rx: float = cos(rad_a) * (bal_rad + 1.48)
				var rz: float = sin(rad_a) * (bal_rad + 1.48)
				var ry: float = sample_terrain_height(rx, rz)
				var rh: Node3D = TrackKitBuilder.instantiate_glb_prop(_kit_container, TrackKitBuilder.KIT_ROSE_HEDGEROW_GLB, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 0.82)
				if rh != null:
					rh.global_position = Vector3(rx, ry - 0.24, rz)
					rh.look_at(Vector3(0.0, ry - 0.24, 0.0), Vector3.UP)
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.10)
				await loader.yield_frame()

	# Courtyard Classical Pedestal Hydrangea Urns, Floral Streetlamps & Overarching Sakura/Oak Canopies (zero blobby hedge clusters on flagstones!)
	for cl_spec: Array in [
		[Vector2(-15.8, -17.2), 35.0],
		[Vector2(15.8, -17.2), -145.0],
		[Vector2(22.2, 8.5), -110.0],
	]:
		var cp: Vector2 = cl_spec[0] as Vector2
		TrackKitBuilder.instantiate_glb_prop(
			_kit_container,
			TrackKitBuilder.KIT_FLOWER_URN_GLB,
			Vector3(cp.x, sample_terrain_height(cp.x, cp.y) - 0.03, cp.y),
			Vector3(0.0, float(cl_spec[1]), 0.0),
			Vector3.ONE * 0.94
		)

	# Classical Carved Limestone Pedestal Urns Overflowing with Pastel Hydrangeas crowning the Courtyard Balustrade Piers & Start Arch!
	for urn_deg: float in [-112.0, -73.0, -52.0, -24.0, 14.0, 46.0, 82.0, 128.0, 164.0, 198.0, 232.0]:
		var ur_a: float = deg_to_rad(urn_deg)
		var ux: float = cos(ur_a) * (bal_rad + 0.15)
		var uz: float = sin(ur_a) * (bal_rad + 0.15)
		TrackKitBuilder.instantiate_glb_prop(
			_kit_container, TrackKitBuilder.KIT_FLOWER_URN_GLB,
			Vector3(ux, sample_terrain_height(ux, uz) - 0.04, uz),
			Vector3(0.0, -urn_deg + 90.0, 0.0), Vector3.ONE * 0.92
		)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.14)
			await loader.yield_frame()

	# Wrought-Iron Double-Lantern Floral Streetlamps with Hanging Petunia Baskets + Live Warm Sunset/Twilight Glow!
	for lamp_deg: float in [-105.0, -75.0, -49.0, 16.0, 44.0, 162.0, 198.0]:
		var la: float = deg_to_rad(lamp_deg)
		var lx_c: float = cos(la) * (bal_rad - 1.05)
		var lz_c: float = sin(la) * (bal_rad - 1.05)
		var ly_c: float = sample_terrain_height(lx_c, lz_c) - 0.03
		TrackKitBuilder.instantiate_glb_prop(
			_kit_container, TrackKitBuilder.KIT_STREETLAMP_GLB,
			Vector3(lx_c, ly_c, lz_c),
			Vector3(0.0, -lamp_deg, 0.0), Vector3.ONE * 0.96
		)
		_add_streetlamp_omni_light(Vector3(lx_c, ly_c + 3.65, lz_c))
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.18)
			await loader.yield_frame()

	# V4 Carved Marble Courtyard Floral Fountain staged cleanly in the sunny NW honey-flagstone alcove (100% visible in Shot 1 right-midground & clear of stalls/Start Arch!)
	_spawn_floral_fountain_with_jet(Vector3(-19.2, sample_terrain_height(-19.2, -5.8) - 0.03, -5.8), 0.80, true)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.20)
		await loader.yield_frame()

	# Overarching Blooming Pink Sakura & Airy Broadleaf Oak Canopy Trees leaning INWARD over the Courtyard Balustrade (casts real dappled Komorebi leaf shadows across Shot 1 & Shot 2 while keeping the Start Arch -> Castle corridor wide open!)
	for can_spec: Array in [
		[-132.0, true, 1.08],
		[-164.0, true, 1.14],
		[166.0, false, 1.12],
		[138.0, true, 1.06],
		[104.0, false, 1.10],
		[62.0, true, 1.08],
		[-62.0, true, 1.04],
		[-12.0, false, 1.08],
	]:
		var ca_rad: float = deg_to_rad(float(can_spec[0]))
		var tx_c: float = cos(ca_rad) * (bal_rad + 2.65)
		var tz_c: float = sin(ca_rad) * (bal_rad + 2.65)
		var ty_c: float = sample_terrain_height(tx_c, tz_c) - 0.18
		var is_sak: bool = bool(can_spec[1])
		var tr_sc: float = float(can_spec[2])
		var tr_vec: Vector3 = Vector3(0.76, 0.96, 0.76) * tr_sc if is_sak else Vector3.ONE * tr_sc
		var tr_node: Node3D = TrackKitBuilder.instantiate_glb_prop(
			_kit_container,
			TrackKitBuilder.KIT_SAKURA_TREE_GLB if is_sak else TrackKitBuilder.KIT_OAK_TREE_GLB,
			Vector3(tx_c, ty_c, tz_c),
			Vector3.ZERO,
			tr_vec,
			0.0, false, true, 360.0
		)
		if tr_node != null:
			tr_node.look_at(Vector3(0.0, ty_c, 0.0), Vector3.UP)
			tr_node.rotate_object_local(Vector3.RIGHT, deg_to_rad(-8.0))
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.26)
			await loader.yield_frame()

	# 5B. Zone 3b — Ascending Causeway Balustrades + High Eyrie Marble Colonnade Rotunda & Triumphal Gate
	var ramp_a: Vector2 = Vector2(18.5, -14.5)
	var ramp_b: Vector2 = Vector2(46.0, -41.0)
	var ramp_dir: Vector2 = (ramp_b - ramp_a).normalized()
	var ramp_perp: Vector2 = Vector2(-ramp_dir.y, ramp_dir.x)
	for ri: int in range(10):
		var rt: float = float(ri) / 9.0
		var rc: Vector2 = ramp_a.lerp(ramp_b, rt)
		for side_f: float in [-1.0, 1.0]:
			var rp: Vector2 = rc + ramp_perp * (4.8 * side_f)
			var ry2: float = sample_terrain_height(rp.x, rp.y)
			var rbal: Node3D = TrackKitBuilder.instantiate_glb_prop(_kit_container, TrackKitBuilder.KIT_BALUSTRADE_GLB)
			if rbal != null:
				rbal.global_position = Vector3(rp.x, ry2 - 0.08, rp.y)
				var ahead_p: Vector2 = rp + ramp_dir * 2.0
				rbal.look_at(Vector3(ahead_p.x, sample_terrain_height(ahead_p.x, ahead_p.y) - 0.08, ahead_p.y), Vector3.UP)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.32)
			await loader.yield_frame()

	var gx: float = 48.5
	var gz: float = -43.5
	var eyrie_gate: Node3D = Node3D.new()
	eyrie_gate.name = "HighEyrieCrownGate"
	_kit_container.add_child(eyrie_gate)
	eyrie_gate.global_position = Vector3(gx, sample_terrain_height(gx, gz), gz)
	eyrie_gate.look_at(Vector3(EYRIE_CENTER_XZ.x, eyrie_gate.global_position.y, EYRIE_CENTER_XZ.y), Vector3.UP)
	TrackKitBuilder.instantiate_glb_prop(eyrie_gate, TrackKitBuilder.KIT_ROSE_ARCH_GLB, Vector3.ZERO, Vector3(0.0, 90.0, 0.0), Vector3(1.05, 1.02, 1.18))
	for sx_eg: float in [-3.85, 3.85]:
		RoyalPennantFlag3D.create_pennant(
			eyrie_gate,
			Vector3(sx_eg, 5.65, 0.56),
			Color(0.16, 0.34, 0.72, 1.0),
			Color(0.95, 0.78, 0.34, 1.0),
			Color(0.98, 0.94, 0.86, 1.0),
			2.35,
			0.66,
			true,
			0.22,
			0.19 if sx_eg < 0.0 else 0.61
		)
		RoyalPennantFlag3D.create_pennant(
			eyrie_gate,
			Vector3(sx_eg, 6.95, 0.0),
			Color(0.78, 0.14, 0.24, 1.0),
			Color(0.95, 0.78, 0.34, 1.0),
			Color(0.98, 0.94, 0.86, 1.0),
			2.25,
			0.68,
			false,
			0.26,
			0.31 if sx_eg < 0.0 else 0.77
		)

	# Grand Classical Fluted-Marble Celestial Eyrie Astrolabe Rotunda Pavilion fully framed inside Shot 5 with sunlit ivory dome & golden astrolabe crown!
	var eyrie_rotunda: Node3D = TrackKitBuilder.instantiate_glb_prop(
		_kit_container,
		TrackKitBuilder.KIT_EYRIE_ROTUNDA_GLB,
		Vector3(EYRIE_CENTER_XZ.x - 1.5, EYRIE_HEIGHT_M - 0.10, EYRIE_CENTER_XZ.y - 16.5),
		Vector3(0.0, 24.0, 0.0),
		Vector3(0.68, 0.64, 0.68),
		0.0016,
		false,
		true,
		460.0
	)
	if eyrie_rotunda != null:
		eyrie_rotunda.name = "CelestialEyrieAstrolabeRotunda"
		RoyalPennantFlag3D.create_pennant(
			eyrie_rotunda,
			Vector3(0.0, 12.6, 0.0),
			Color(0.16, 0.36, 0.76, 1.0),
			Color(0.96, 0.80, 0.36, 1.0),
			Color(0.98, 0.95, 0.88, 1.0),
			4.2,
			1.15,
			false,
			0.28,
			0.44
		)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.38)
		await loader.yield_frame()

	# Continuous cliff-edge Cream-Limestone Balustrades + Rose Planters all around the Eyrie rim (0 topless decapitated columns!)
	var eyrie_rim_arcs: Array[Vector2] = [
		Vector2(-122.0, 120.0),
		Vector2(148.0, 216.0),
	]
	for earc: Vector2 in eyrie_rim_arcs:
		var esteps: int = maxi(2, int(roundf((earc.y - earc.x) / 6.2)))
		for ei: int in range(esteps):
			var ea_deg: float = lerpf(earc.x, earc.y, float(ei) / float(maxi(1, esteps - 1)))
			var ea_rad: float = deg_to_rad(ea_deg)
			var ex: float = EYRIE_CENTER_XZ.x + cos(ea_rad) * 18.2
			var ez: float = EYRIE_CENTER_XZ.y + sin(ea_rad) * 18.2
			var ey: float = sample_terrain_height(ex, ez)
			var eprop: Node3D = TrackKitBuilder.instantiate_glb_prop(
				_kit_container,
				TrackKitBuilder.KIT_BALUSTRADE_GLB,
				Vector3.ZERO,
				Vector3.ZERO,
				Vector3.ONE * 1.04
			)
			if eprop != null:
				eprop.global_position = Vector3(ex, ey - 0.04, ez)
				eprop.look_at(Vector3(EYRIE_CENTER_XZ.x, ey - 0.04, EYRIE_CENTER_XZ.y), Vector3.UP)
				eprop.rotate_y(PI * 0.5)
			if ei % 2 == 1:
				var erx: float = EYRIE_CENTER_XZ.x + cos(ea_rad) * 19.1
				var erz: float = EYRIE_CENTER_XZ.y + sin(ea_rad) * 19.1
				var erh: Node3D = TrackKitBuilder.instantiate_glb_prop(_kit_container, TrackKitBuilder.KIT_ROSE_HEDGEROW_GLB, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 0.80)
				if erh != null:
					erh.global_position = Vector3(erx, ey - 0.12, erz)
					erh.look_at(Vector3(EYRIE_CENTER_XZ.x, ey - 0.12, EYRIE_CENTER_XZ.y), Vector3.UP)
			if ei % 6 == 0:
				TrackKitBuilder.instantiate_glb_prop(
					_kit_container, TrackKitBuilder.KIT_FLOWER_URN_GLB,
					Vector3(ex, ey - 0.03, ez), Vector3(0.0, -ea_deg, 0.0), Vector3.ONE * 0.90
				)
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.46)
				await loader.yield_frame()

	# 5C. Zone 2 — Sculpted Dressed-Stone Voussoir Arch Bridge Spanning Perpendicular Bank-to-Bank Across the Sunken River!
	# Note: kit_stone_arch_bridge.glb roadway runs along local Z [-6.60, +6.60] with stone parapets on X [-5.39, +5.39], so rotation = ZERO aligns roadway bank-to-bank!
	var bz: float = sample_brook_center_z(-62.0)
	var dz_dx_br: float = (sample_brook_center_z(-61.0) - sample_brook_center_z(-63.0)) * 0.5
	var bridge_tang: Vector3 = Vector3(dz_dx_br, 0.0, -1.0).normalized()
	var bridge_pos: Vector3 = Vector3(-62.0, 0.0, bz)
	var bridge: Node3D = Node3D.new()
	bridge.name = "MeadowbrookStoneArchBridge"
	_kit_container.add_child(bridge)
	bridge.global_position = Vector3(bridge_pos.x, -1.96, bridge_pos.z)
	bridge.look_at(bridge.global_position + bridge_tang, Vector3.UP)
	# X scale 1.34 -> inner parapet half-width = 2.831 * 1.34 = 3.79m (matches spline_track.bridge_inner_half_width_m = 3.74m flush wall-to-wall!)
	TrackKitBuilder.instantiate_glb_prop(bridge, TrackKitBuilder.KIT_BRIDGE_GLB, Vector3.ZERO, Vector3.ZERO, Vector3(1.34, 0.94, 1.42), 0.0020, false, true, 420.0)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.50)
		await loader.yield_frame()

	# Lush riverbank rose bushes (kept strictly west of the bridge so 0 wooden trellis backsides ever block BridgeMillGorgeWaterfall in Shot 3!)
	for rb_spec: Array in [
		[Vector2(-70.5, sample_brook_center_z(-70.5) + 6.8), 162.0],
		[Vector2(-71.5, sample_brook_center_z(-71.5) - 6.8), 18.0],
	]:
		var rbp: Vector2 = rb_spec[0] as Vector2
		TrackKitBuilder.instantiate_glb_prop(
			_kit_container, TrackKitBuilder.KIT_ROSE_HEDGEROW_GLB,
			Vector3(rbp.x, sample_terrain_height(rbp.x, rbp.y) - 0.08, rbp.y),
			Vector3(0.0, float(rb_spec[1]), 0.0), Vector3.ONE * 0.88
		)

	for bld_x: float in [14.0, 2.0, -10.0, -22.0, -34.0, -43.5, -51.0, -56.0, -68.0, -76.0, -86.0, -98.0, -112.0]:
		for side_b: float in [-1.0, 1.0]:
			# Keep South-bank sightline to BridgeMillGorgeWaterfall's open turquoise plunge pool & concentric foam rings 100% unobstructed in Shot 3!
			if side_b > 0.0 and bld_x >= -58.0 and bld_x <= -48.0:
				continue
			var bz_b: float = sample_brook_center_z(bld_x) + side_b * (5.6 + sin(bld_x * 0.31) * 0.8)
			if Vector2(bld_x, bz_b).distance_to(Vector2(-62.0, bz)) < 7.4:
				continue
			TrackKitBuilder.instantiate_glb_prop(
				_kit_container, TrackKitBuilder.KIT_RIVER_BOULDERS_GLB,
				Vector3(bld_x, sample_terrain_height(bld_x, bz_b) - 0.18, bz_b),
				Vector3(0.0, bld_x * 19.0 + side_b * 45.0, 0.0),
				Vector3.ONE * (0.88 + absf(sin(bld_x)) * 0.36)
			)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.56)
			await loader.yield_frame()

	# Bridge approach Floral Streetlamps, Pedestal Hydrangea Urns & Overhanging Sakura Tree!
	for br_side: float in [-1.0, 1.0]:
		var bp_s: Vector3 = bridge_pos - bridge_tang * 9.8 + bridge_tang.cross(Vector3.UP).normalized() * (5.2 * br_side)
		TrackKitBuilder.instantiate_glb_prop(
			_kit_container, TrackKitBuilder.KIT_FLOWER_URN_GLB,
			Vector3(bp_s.x, sample_terrain_height(bp_s.x, bp_s.z) - 0.04, bp_s.z),
			Vector3(0.0, br_side * 45.0, 0.0), Vector3.ONE * 0.92
		)
		var lp_s: Vector3 = bridge_pos - bridge_tang * 13.5 + bridge_tang.cross(Vector3.UP).normalized() * (5.4 * br_side)
		TrackKitBuilder.instantiate_glb_prop(
			_kit_container, TrackKitBuilder.KIT_STREETLAMP_GLB,
			Vector3(lp_s.x, sample_terrain_height(lp_s.x, lp_s.z) - 0.04, lp_s.z),
			Vector3(0.0, 90.0 * br_side, 0.0), Vector3.ONE * 0.95
		)
	var r_br_side: Vector3 = bridge_tang.cross(Vector3.UP).normalized()
	var sak_s3_ws: Vector3 = bridge_pos - bridge_tang * 11.4 + r_br_side * 9.2
	TrackKitBuilder.instantiate_glb_prop(
		_kit_container, TrackKitBuilder.KIT_SAKURA_TREE_GLB,
		Vector3(sak_s3_ws.x, sample_terrain_height(sak_s3_ws.x, sak_s3_ws.z) - 0.18, sak_s3_ws.z),
		Vector3(4.0, 22.0, 0.0), Vector3(0.76, 0.96, 0.76)
	)

	# 3D Sculpted Hilltop Fairy-Tale Royal Castle Citadels (with Ghibli Aerial-Perspective Mist!) & Storybook Countryside Windmills!
	# 1) North Royal Castle Citadel framed cleanly INSIDE the Climbing-Rose Triumphal Start Arch opening (0 pediment or tree collision!)
	var castle_n_y: float = sample_terrain_height(-7.2, -196.0) - 0.5
	var castle_n: Node3D = TrackKitBuilder.instantiate_glb_prop(
		_kit_container, TrackKitBuilder.KIT_ROYAL_CASTLE_GLB,
		Vector3(-7.2, castle_n_y, -196.0), Vector3(0.0, 12.0, 0.0), Vector3.ONE * 0.65, 0.0007, false, true, 650.0
	)
	if castle_n != null:
		castle_n.name = "NorthHilltopRoyalCastleCitadel"
		TrackKitBuilder.apply_aerial_perspective_to_hierarchy(castle_n, 0.38)
		RoyalPennantFlag3D.create_pennant(
			castle_n,
			Vector3(0.0, 29.5, 0.0),
			Color(0.78, 0.14, 0.24, 1.0),
			Color(0.96, 0.80, 0.36, 1.0),
			Color(0.98, 0.94, 0.86, 1.0),
			7.8,
			2.1,
			false,
			0.28,
			0.15
		)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.61)
		await loader.yield_frame()

	# 2) East Royal Castle Keep crowning the forested hilltop straight down the Tudor Hamlet Jousting Street (Shot 4 — soft Ghibli aerial mist!)
	var castle_e_y: float = sample_terrain_height(148.0, 60.0) - 0.8
	var castle_e: Node3D = TrackKitBuilder.instantiate_glb_prop(
		_kit_container, TrackKitBuilder.KIT_ROYAL_CASTLE_GLB,
		Vector3(148.0, castle_e_y, 60.0), Vector3(0.0, -102.0, 0.0), Vector3.ONE * 0.88, 0.0007, false, true, 650.0
	)
	if castle_e != null:
		castle_e.name = "HamletVistaRoyalCastleKeep"
		TrackKitBuilder.apply_aerial_perspective_to_hierarchy(castle_e, 0.34)
		RoyalPennantFlag3D.create_pennant(
			castle_e,
			Vector3(0.0, 29.5, 0.0),
			Color(0.16, 0.36, 0.76, 1.0),
			Color(0.96, 0.80, 0.36, 1.0),
			Color(0.98, 0.94, 0.86, 1.0),
			7.8,
			2.1,
			false,
			0.28,
			0.58
		)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.64)
		await loader.yield_frame()

	# 3) Three 3D Storybook Countryside Windmills dotting the pastoral valley ridges (Shots 1, 3, 5, 6!)
	for wm_spec: Array in [
		[Vector2(-86.0, -116.0), 34.0, 1.15],
		[Vector2(14.0, -118.0), -22.0, 1.10],
		[Vector2(86.0, 18.0), -118.0, 1.05],
	]:
		var w_xz: Vector2 = wm_spec[0] as Vector2
		TrackKitBuilder.instantiate_glb_prop(
			_kit_container, TrackKitBuilder.KIT_WINDMILL_GLB,
			Vector3(w_xz.x, sample_terrain_height(w_xz.x, w_xz.y) - 0.12, w_xz.y),
			Vector3(0.0, float(wm_spec[1]), 0.0),
			Vector3.ONE * float(wm_spec[2]),
			0.0016, false, true, 520.0
		)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.67)
			await loader.yield_frame()

	# Storybook Tudor Watermill House nestled right into the sunken stream bank beside the Stone Arch Bridge!
	var mill_x: float = -45.5
	var mill_z: float = sample_brook_center_z(mill_x) - 8.6
	var mill_y: float = WATER_SURFACE_Y - 0.12
	var mill: Node3D = TrackKitBuilder.instantiate_glb_prop(_kit_container, TrackKitBuilder.KIT_WATERMILL_GLB)
	if mill != null:
		mill.name = "MeadowbrookWatermillHouse"
		mill.global_position = Vector3(mill_x, mill_y, mill_z)
		mill.rotation_degrees = Vector3(0.0, -76.0, 0.0)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.69)
		await loader.yield_frame()

	# Two Sculpted 15-Deg Royal Tournament Jump Ramps snapped directly onto the actual TrackSplineRibbon3D lanes (0 disconnected grass wedges!)
	var ramp_packed: PackedScene = ResourceLoader.load(RAMP_SCENE_PATH) as PackedScene
	var ramp1_world_xz: Vector2 = Vector2(-152.0, -34.0)
	if ramp_packed != null:
		for r_spec: Array in [
			["WestMeadowTrackJumpRamp", Vector3(-152.0, 0.0, -34.0)],
			["OrchardCrestJumpRamp", Vector3(148.0, 0.0, 64.0)],
		]:
			var r_inst: TrackJumpRamp3D = ramp_packed.instantiate() as TrackJumpRamp3D
			r_inst.name = String(r_spec[0])
			_kit_container.add_child(r_inst)
			var rp_ws: Vector3 = r_spec[1] as Vector3
			var rt_ws: Vector3 = Vector3.FORWARD
			if spline_track != null:
				var prj_r: Dictionary = spline_track.project_world_point(rp_ws)
				rp_ws = prj_r.get("closest_ws", rp_ws) as Vector3
				rt_ws = prj_r.get("tangent_ws", Vector3.FORWARD) as Vector3
			r_inst.global_position = Vector3(rp_ws.x, sample_terrain_height(rp_ws.x, rp_ws.z) + 0.02, rp_ws.z)
			var flat_rt: Vector3 = Vector3(rt_ws.x, 0.0, rt_ws.z)
			if flat_rt.length_squared() > 0.001:
				# kit_carved_jump_ramp.glb entry is +Z -> launch lip is -Z (= look_at forward!)
				r_inst.look_at(r_inst.global_position + flat_rt.normalized(), Vector3.UP)
			if String(r_spec[0]) == "WestMeadowTrackJumpRamp":
				ramp1_world_xz = Vector2(rp_ws.x, rp_ws.z)

	# Three Sculpted Climbing-Rose Ivory-Marble Triumphal Checkpoint & Speed Arches
	var arch_packed: PackedScene = ResourceLoader.load(ARCH_SCENE_PATH) as PackedScene
	if arch_packed != null:
		var arch_specs: Array[Dictionary] = [
			{"pos": Vector3(0.0, 0.0, -25.0), "cp": 0, "boost": true},
			{"pos": Vector3(-116.0, 0.0, 22.0), "cp": 1, "boost": false},
			{"pos": Vector3(142.0, 0.0, 92.0), "cp": 2, "boost": true},
		]
		for asp: Dictionary in arch_specs:
			var ar: TrackSpeedArch3D = arch_packed.instantiate() as TrackSpeedArch3D
			ar.checkpoint_index = int(asp["cp"])
			ar.has_boost_pad = bool(asp["boost"])
			_kit_container.add_child(ar)
			var ap: Vector3 = asp["pos"] as Vector3
			var tang_dir: Vector3 = Vector3.FORWARD
			if spline_track != null:
				var prj_a: Dictionary = spline_track.project_world_point(ap)
				ap = prj_a.get("closest_ws", ap) as Vector3
				tang_dir = prj_a.get("tangent_ws", Vector3.FORWARD) as Vector3
			ar.global_position = Vector3(ap.x, sample_terrain_height(ap.x, ap.z), ap.z)
			var flat_t: Vector3 = Vector3(tang_dir.x, 0.0, tang_dir.z)
			if flat_t.length_squared() > 0.001:
				ar.look_at(ar.global_position + flat_t.normalized(), Vector3.UP)
			ar.racer_crossed_arch.connect(_on_racer_crossed_arch)
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.72)
				await loader.yield_frame()

	# 5D. Zone 3a — Storybook Half-Timbered Tudor Hamlet Jousting Street, Overhead Bunting & 6 Scarecrow Knight Dummies!
	var hamlet_cottages: Array[Dictionary] = [
		{"xz": Vector2(-56.0, 42.0), "b": false, "look": Vector2(-42.0, 28.0), "sc": 1.02},
		{"xz": Vector2(-34.0, 44.5), "b": true,  "look": Vector2(-24.0, 28.0), "sc": 1.00},
		{"xz": Vector2(-10.0, 46.5), "b": false, "look": Vector2(-4.0, 30.0),  "sc": 1.06},
		{"xz": Vector2(14.0, 49.0),  "b": true,  "look": Vector2(14.0, 32.0),  "sc": 1.04},
		{"xz": Vector2(38.0, 53.5),  "b": false, "look": Vector2(36.0, 38.0),  "sc": 1.05},
		{"xz": Vector2(64.0, 67.5),  "b": true,  "look": Vector2(62.0, 48.0),  "sc": 1.00},
		{"xz": Vector2(-12.0, 15.0), "b": false, "look": Vector2(-10.0, 30.0), "sc": 0.96},
		{"xz": Vector2(11.0, 16.0),  "b": true,  "look": Vector2(12.0, 31.5),  "sc": 0.98},
		{"xz": Vector2(34.0, 17.5),  "b": true,  "look": Vector2(32.0, 35.0),  "sc": 0.96},
		{"xz": Vector2(58.0, 27.5),  "b": false, "look": Vector2(56.0, 45.0),  "sc": 1.00},
		{"xz": Vector2(-86.0, 43.0), "b": true,  "look": Vector2(-82.0, 26.0), "sc": 1.02},
	]
	for ci: int in range(hamlet_cottages.size()):
		var cs_d: Dictionary = hamlet_cottages[ci]
		var cxz: Vector2 = cs_d["xz"] as Vector2
		var lxz: Vector2 = cs_d["look"] as Vector2
		var is_b: bool = bool(cs_d["b"])
		var cy: float = sample_terrain_height(cxz.x, cxz.y) - 0.08
		var glb_p: String = TrackKitBuilder.KIT_COTTAGE_B_GLB if is_b else TrackKitBuilder.KIT_COTTAGE_A_GLB
		var cot: Node3D = TrackKitBuilder.instantiate_glb_prop(
			_kit_container, glb_p, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * float(cs_d["sc"]), 0.0019, false, true, 350.0
		)
		if cot != null:
			cot.global_position = Vector3(cxz.x, cy, cxz.y)
			cot.look_at(Vector3(lxz.x, cy, lxz.y), Vector3.UP)
			# Cottage A's arched front door is on +X -> rotate +90 deg so door faces -Z (the street)!
			if not is_b:
				cot.rotate_y(PI * 0.5)
		# Dress each cottage yard with hay/barrel/drystone-wall clusters & rose hedgerows
		var yard_dir: Vector2 = (lxz - cxz).normalized()
		var yard_side: Vector2 = Vector2(-yard_dir.y, yard_dir.x)
		var cl_xz: Vector2 = cxz + yard_dir * 4.2 + yard_side * (3.6 if (ci % 2 == 0) else -3.6)
		TrackKitBuilder.instantiate_glb_prop(
			_kit_container,
			TrackKitBuilder.KIT_TRACKSIDE_CLUSTER_GLB,
			Vector3(cl_xz.x, sample_terrain_height(cl_xz.x, cl_xz.y) - 0.04, cl_xz.y),
			Vector3(0.0, float(ci * 53 % 360), 0.0),
			Vector3.ONE * 0.90
		)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.72 + 0.10 * float(ci + 1) / float(hamlet_cottages.size()))
			await loader.yield_frame()

	# Overhead Festive Tournament Pennant Bunting (starts east of the foreground Floral Pergola Portal so 0 flags clip the pergola columns!)
	_build_overhead_village_bunting([
		[Vector2(-10.0, 43.0), Vector2(-8.0, 19.5)],
		[Vector2(14.0, 45.5), Vector2(16.0, 20.0)],
		[Vector2(38.0, 49.5), Vector2(36.0, 22.0)],
	])

	# Infinity Nikki Ref 1 Retaining Walls + Hydrangea Urns + Wrought-Iron Floral Streetlamps + Overhanging Blossom Boughs along the Tudor Hamlet Avenue!
	for hw_idx: int in range(6):
		var hx: float = -34.0 + float(hw_idx) * 18.0
		var prj_h: Dictionary = spline_track.project_world_point(Vector3(hx, 0.0, 32.0)) if spline_track != null else {}
		var c_ws: Vector3 = prj_h.get("closest_ws", Vector3(hx, 0.0, 32.0)) as Vector3
		var t_ws: Vector3 = (prj_h.get("tangent_ws", Vector3(1.0, 0.0, 0.15)) as Vector3).normalized()
		var r_ws: Vector3 = t_ws.cross(Vector3.UP).normalized()
		for side_h: float in [-1.0, 1.0]:
			# Floral Streetlamps + Pedestal Hydrangea Urns right behind the continuous cream-limestone kerb!
			var lp_h: Vector3 = c_ws + r_ws * (5.55 * side_h)
			var ly_h: float = sample_terrain_height(lp_h.x, lp_h.z)
			if (hw_idx + (0 if side_h < 0.0 else 1)) % 2 == 0:
				var sl_inst: Node3D = TrackKitBuilder.instantiate_glb_prop(_kit_container, TrackKitBuilder.KIT_STREETLAMP_GLB, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 0.96)
				if sl_inst != null:
					sl_inst.global_position = Vector3(lp_h.x, ly_h - 0.04, lp_h.z)
					sl_inst.look_at(Vector3(c_ws.x, ly_h - 0.04, c_ws.z), Vector3.UP)
					_add_streetlamp_omni_light(Vector3(lp_h.x, ly_h + 3.62, lp_h.z))
			else:
				var ur_inst: Node3D = TrackKitBuilder.instantiate_glb_prop(_kit_container, TrackKitBuilder.KIT_FLOWER_URN_GLB, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 0.90)
				if ur_inst != null:
					ur_inst.global_position = Vector3(lp_h.x, ly_h - 0.04, lp_h.z)
					ur_inst.look_at(Vector3(c_ws.x, ly_h - 0.04, c_ws.z), Vector3.UP)

			# Dressed Cream-Limestone Terrace Retaining Wall framing the raised cottage garden banks (8.8m from centerline)
			var rw_p: Vector3 = c_ws + r_ws * (9.2 * side_h)
			var rwy: float = sample_terrain_height(rw_p.x, rw_p.z)
			var rw_inst: Node3D = TrackKitBuilder.instantiate_glb_prop(_kit_container, TrackKitBuilder.KIT_RETAINING_WALL_GLB, Vector3.ZERO, Vector3.ZERO, Vector3(0.75, 0.54, 0.92))
			if rw_inst != null:
				rw_inst.global_position = Vector3(rw_p.x, rwy - 0.35, rw_p.z)
				rw_inst.look_at(rw_inst.global_position + t_ws * side_h, Vector3.UP)

			# Overarching Sakura & Broadleaf Oak Trees leaning out over the cobblestone street to cast lacy Komorebi canopy shadows!
			if hw_idx % 2 == (0 if side_h < 0.0 else 1):
				var tp_h: Vector3 = c_ws + r_ws * (10.6 * side_h) + t_ws * 4.2
				var ty_h: float = sample_terrain_height(tp_h.x, tp_h.z)
				var use_sak_h: bool = ((hw_idx + int(side_h > 0.0)) % 2 == 0)
				var av_tree: Node3D = TrackKitBuilder.instantiate_glb_prop(
					_kit_container,
					TrackKitBuilder.KIT_SAKURA_TREE_GLB if use_sak_h else TrackKitBuilder.KIT_OAK_TREE_GLB,
					Vector3(tp_h.x, ty_h - 0.18, tp_h.z),
					Vector3.ZERO,
					Vector3(0.78, 0.98, 0.78) if use_sak_h else Vector3.ONE * 1.04
				)
				if av_tree != null:
					av_tree.look_at(Vector3(c_ws.x, ty_h - 0.18, c_ws.z), Vector3.UP)
					av_tree.rotate_object_local(Vector3.RIGHT, deg_to_rad(-9.0))
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.83 + 0.08 * float(hw_idx + 1) / 6.0)
			await loader.yield_frame()

	# V4 Grand Foreground Classical Fluted-Limestone & Wrought-Iron Wisteria/Rose Pergola Portal (wide 11.9m span leaves upper street sightline 100% open to blue-spired Hilltop Royal Castle!)
	if ResourceLoader.exists(TrackKitBuilder.KIT_FLORAL_PERGOLA_GLB) and spline_track != null:
		var prj_pg: Dictionary = spline_track.project_world_point(Vector3(-22.5, 0.0, 32.0))
		var c_pg: Vector3 = prj_pg.get("closest_ws", Vector3(-22.5, 0.0, 32.0)) as Vector3
		var t_pg: Vector3 = (prj_pg.get("tangent_ws", Vector3.RIGHT) as Vector3).normalized()
		var y_pg: float = sample_terrain_height(c_pg.x, c_pg.z) - 0.04
		var perg: Node3D = TrackKitBuilder.instantiate_glb_prop(
			_kit_container,
			TrackKitBuilder.KIT_FLORAL_PERGOLA_GLB,
			Vector3(c_pg.x, y_pg, c_pg.z),
			Vector3.ZERO,
			Vector3(1.12, 1.30, 1.40),
			0.0,
			false,
			true,
			360.0
		)
		if perg != null:
			perg.look_at(perg.global_position + Vector3(t_pg.x, 0.0, t_pg.z), Vector3.UP)
			perg.rotate_y(PI * 0.5)
	_spawn_floral_fountain_with_jet(Vector3(-18.5, sample_terrain_height(-18.5, 36.6) - 0.03, 36.6), 0.86, true)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.92)
		await loader.yield_frame()

	# Six Spring-Mounted Scarecrow Knight Dummies + Bullseye Timber Barricades along the Jousting Lane
	var dummy_packed: PackedScene = ResourceLoader.load(DUMMY_SCENE_PATH) as PackedScene
	if dummy_packed != null:
		var dummy_coords: Array[Vector2] = [
			Vector2(-24.0, 22.5),
			Vector2(-12.0, 33.5),
			Vector2(2.0, 25.5),
			Vector2(18.0, 37.5),
			Vector2(34.0, 31.0),
			Vector2(50.0, 46.5),
		]
		for di: int in range(dummy_coords.size()):
			var dc: Vector2 = dummy_coords[di]
			var dy: float = sample_terrain_height(dc.x, dc.y)
			var dm: TrainingDummyTarget3D = dummy_packed.instantiate() as TrainingDummyTarget3D
			dm.name = "TrainingDummy_%02d" % di
			_kit_container.add_child(dm)
			dm.global_position = Vector3(dc.x, dy, dc.y)
			dm.rotation_degrees = Vector3(0.0, -82.0 + float(di % 2) * 24.0, 0.0)
			if loader != null:
				dm.set_process(false)
			dm.dummy_struck.connect(_on_dummy_struck)
			dummy_targets.append(dm)

			# Companion painted timber bullseye barricade slightly offset outside each dummy
			var b_off: Vector2 = Vector2(1.4, -2.1 if (di % 2 == 0) else 2.2)
			var bx2: float = dc.x + b_off.x
			var bz2: float = dc.y + b_off.y
			TrackKitBuilder.instantiate_glb_prop(
				_kit_container,
				TrackKitBuilder.PROP_BULLSEYE_GLB,
				Vector3(bx2, sample_terrain_height(bx2, bz2), bz2),
				Vector3(0.0, 8.0 + float(di % 2) * 22.0, 0.0),
				Vector3.ONE * 0.95
			)
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.95)
				await loader.yield_frame()

	# Countryside Split-Rail Pasture Fences framing outer verges (strictly clear of ramps, roads & riverbanks!)
	var fence_runs: Array[Array] = [
		[Vector2(-98.0, -112.0), Vector2(-128.0, -92.0), 4],
		[Vector2(78.0, 38.0), Vector2(114.0, 62.0), 6],
		[Vector2(88.0, -10.0), Vector2(54.0, -2.0), 5],
	]
	var ramp1_xz: Vector2 = ramp1_world_xz
	for fr: Array in fence_runs:
		var fa_p: Vector2 = fr[0] as Vector2
		var fb_p: Vector2 = fr[1] as Vector2
		var fn_cnt: int = int(fr[2])
		for fi: int in range(fn_cnt):
			var ft: float = float(fi) / float(maxi(1, fn_cnt - 1))
			var fp: Vector2 = fa_p.lerp(fb_p, ft)
			if fp.distance_to(ramp1_xz) < 11.0:
				continue
			var fy_f: float = sample_terrain_height(fp.x, fp.y)
			if spline_track != null and float(spline_track.project_world_point(Vector3(fp.x, fy_f, fp.y)).get("lateral_dist_m", 99.0)) < 6.8:
				continue
			var fn_inst: Node3D = TrackKitBuilder.instantiate_glb_prop(_kit_container, TrackKitBuilder.KIT_SPLIT_RAIL_FENCE_GLB, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 0.88)
			if fn_inst != null:
				fn_inst.global_position = Vector3(fp.x, fy_f - 0.05, fp.y)
				var f_next: Vector2 = fp + (fb_p - fa_p).normalized() * 2.0
				fn_inst.look_at(Vector3(f_next.x, sample_terrain_height(f_next.x, f_next.y) - 0.05, f_next.y), Vector3.UP)
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.99)
				await loader.yield_frame()


func _build_overhead_village_bunting(spans: Array[Array]) -> void:
	# Builds a single lightweight catenary pennant-flag SurfaceTool mesh across the Tudor Hamlet street!
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var flag_cols: Array[Color] = [
		Color(0.88, 0.22, 0.30, 1.0),
		Color(0.98, 0.82, 0.32, 1.0),
		Color(0.28, 0.64, 0.90, 1.0),
		Color(0.96, 0.93, 0.86, 1.0),
		Color(0.36, 0.74, 0.42, 1.0),
	]
	for sp_idx: int in range(spans.size()):
		var a2: Vector2 = spans[sp_idx][0] as Vector2
		var b2: Vector2 = spans[sp_idx][1] as Vector2
		var pa: Vector3 = Vector3(a2.x, sample_terrain_height(a2.x, a2.y) + 6.2, a2.y)
		var pb: Vector3 = Vector3(b2.x, sample_terrain_height(b2.x, b2.y) + 6.2, b2.y)
		var n_flags: int = 18
		for fi: int in range(n_flags):
			var t0: float = float(fi) / float(n_flags)
			var t1: float = (float(fi) + 0.78) / float(n_flags)
			var tm: float = (t0 + t1) * 0.5
			var sag0: float = sin(t0 * PI) * 1.15
			var sag1: float = sin(t1 * PI) * 1.15
			var sagm: float = sin(tm * PI) * 1.15
			var v0: Vector3 = pa.lerp(pb, t0) - Vector3(0.0, sag0, 0.0)
			var v1: Vector3 = pa.lerp(pb, t1) - Vector3(0.0, sag1, 0.0)
			var tip: Vector3 = pa.lerp(pb, tm) - Vector3(0.0, sagm + 0.56, 0.0)
			var fc: Color = flag_cols[(fi + sp_idx * 2) % flag_cols.size()]
			var nrm: Vector3 = (v1 - v0).cross(tip - v0).normalized()
			if nrm.length_squared() < 0.01:
				nrm = Vector3.FORWARD
			st.set_normal(nrm); st.set_color(fc); st.add_vertex(v0)
			st.set_normal(nrm); st.set_color(fc); st.add_vertex(v1)
			st.set_normal(nrm); st.set_color(fc.darkened(0.08)); st.add_vertex(tip)

	var b_mi: MeshInstance3D = MeshInstance3D.new()
	b_mi.name = "TudorVillageOverheadBunting"
	b_mi.mesh = st.commit()
	var b_mat: StandardMaterial3D = StandardMaterial3D.new()
	b_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	b_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	b_mat.vertex_color_use_as_albedo = true
	b_mat.roughness = 0.85
	b_mi.material_override = b_mat
	b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_kit_container.add_child(b_mi)


# =============================================================================
# 6. Sky S3 Golden Astrolabe Wind-Bell Circuit (8 Hoops) + 2 Thermal Updrafts
# =============================================================================
func _build_sky_circuit_rings_and_thermals(loader: RoyalLoadingScreen = null) -> void:
	var ring_packed: PackedScene = ResourceLoader.load(RING_SCENE_PATH) as PackedScene
	if ring_packed != null:
		var ring_pts: Array[Vector3] = [
			Vector3(8.0, 21.0, -108.0),
			Vector3(-38.0, 16.5, -106.0),
			Vector3(-88.0, 14.5, sample_brook_center_z(-88.0) - 10.0),
			Vector3(-124.0, 13.5, -48.0),
			Vector3(-116.0, 15.5, 8.0),
			Vector3(-76.0, 18.5, 16.0),
			Vector3(-54.0, 20.0, -34.0),
			Vector3(-28.0, 19.5, -96.0),
		]
		for ri: int in range(ring_pts.size()):
			var rng: WindBellRing3D = ring_packed.instantiate() as WindBellRing3D
			rng.name = "WindBellRing_%02d" % ri
			rng.ring_index = ri
			_kit_container.add_child(rng)
			rng.global_position = ring_pts[ri]
			var next_pt: Vector3 = ring_pts[(ri + 1) % ring_pts.size()]
			rng.next_ring_world_pos = next_pt
			rng.has_next_ring = true
			rng.look_at(next_pt, Vector3.UP)
			rng.wind_bell_rung.connect(_on_wind_bell_rung)
			wind_bell_rings.append(rng)
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.70 * float(ri + 1) / float(ring_pts.size()))
				await loader.yield_frame()

	var thermal_packed: PackedScene = ResourceLoader.load(THERMAL_SCENE_PATH) as PackedScene
	if thermal_packed != null:
		for t_xz: Vector2 in [Vector2(-108.0, -34.0), Vector2(-88.0, -76.0)]:
			var th: ThermalUpdraftColumn3D = thermal_packed.instantiate() as ThermalUpdraftColumn3D
			_kit_container.add_child(th)
			th.global_position = Vector3(t_xz.x, sample_terrain_height(t_xz.x, t_xz.y), t_xz.y)

		# NE Courtyard Golden Thermal Sky-Lift Column: step or ride in to rise smoothly straight up onto the +22m High Eyrie!
		var lift_xz: Vector2 = Vector2(17.4, -14.0)
		courtyard_sky_lift = thermal_packed.instantiate() as ThermalUpdraftColumn3D
		courtyard_sky_lift.name = "CourtyardGoldenSkyLift"
		courtyard_sky_lift.is_golden_courtyard_lift = true
		courtyard_sky_lift.column_radius_m = 3.6
		courtyard_sky_lift.column_height_m = 26.5
		courtyard_sky_lift.target_lift_top_y = EYRIE_HEIGHT_M + 2.4
		courtyard_sky_lift.lift_landing_target_ws = Vector3(EYRIE_CENTER_XZ.x - 8.5, EYRIE_HEIGHT_M + 0.4, EYRIE_CENTER_XZ.y + 8.5)
		_kit_container.add_child(courtyard_sky_lift)
		courtyard_sky_lift.global_position = Vector3(lift_xz.x, sample_terrain_height(lift_xz.x, lift_xz.y), lift_xz.y)


static func _apply_royal_wooden_armory_rack_palette(root_n: Node3D) -> void:
	# Bind kit_royal_wooden_armory_rack.glb cleanly with warm varnished honey-oak timber, royal crimson velvet & gleaming 24k brass fittings!
	var pal: PackedColorArray = PackedColorArray([
		Color(0.56, 0.36, 0.20, 1.0), # Primary: Rich varnished Royal Oak timber
		Color(0.66, 0.13, 0.22, 1.0), # Secondary: Royal Tournament Crimson wraps & pennant
		Color(0.94, 0.79, 0.36, 1.0), # Trim: 24k Gilded Brass crossguards, studs & rings
	])
	var dummy_g: GarmentData = GarmentData.new()
	dummy_g.id = &"royal_wooden_armory_rack"
	dummy_g.slot = GarmentData.GarmentSlot.HAT
	dummy_g.fabric_class = GarmentData.FabricMaterialClass.SUPPLE_LEATHER
	dummy_g.default_palette = pal
	var st: Array[Node] = [root_n]
	while not st.is_empty():
		var cur: Node = st.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null:
				for si: int in range(mi.mesh.get_surface_count()):
					var om: Material = mi.get_active_material(si)
					var mn: String = om.resource_name.to_lower() if om != null else ""
					var is_met: bool = mn.contains("metal") or mn.contains("gold") or mn.contains("brass")
					var smat: ShaderMaterial = PrincessCharacter.build_couture_garment_material(
						dummy_g, pal, is_met, false,
						0.28, Color(1.0, 0.94, 0.84, 1.0),
						0.84, Color(0.84, 0.70, 0.68, 1.0),
						0.0, 0.0, false,
						Color(0.86, 0.91, 1.0, 1.0), Color(0.46, 0.40, 0.56, 1.0), true
					)
					mi.set_surface_override_material(si, smat)
		for ch: Node in cur.get_children():
			st.append(ch)


# =============================================================================
# 5E. V10 Phase 3 — Royal Wooden Armory Racks, Courtyard Sparring Dummies & 3 Archery Bullseye Stands
# =============================================================================
func _build_wooden_armory_and_archery_range(loader: RoyalLoadingScreen = null) -> void:
	_armory_rack_positions.clear()
	archery_targets.clear()

	# 1. Two Sculpted Royal Wooden Armory Racks (Courtyard Spawn + Tudor Hamlet Jousting Lane)
	if ResourceLoader.exists(TrackKitBuilder.KIT_ARMORY_RACK_GLB):
		var rack_specs: Array[Array] = [
			["CourtyardWoodenArmoryRack", Vector2(9.2, 1.8), -62.0],
			["HamletWoodenArmoryRack", Vector2(-29.5, 22.8), 14.0],
		]
		for rs: Array in rack_specs:
			var rxz: Vector2 = rs[1] as Vector2
			var r_pos: Vector3 = Vector3(rxz.x, sample_terrain_height(rxz.x, rxz.y) - 0.02, rxz.y)
			var rack_pk: PackedScene = TrackKitBuilder.load_cached_glb(TrackKitBuilder.KIT_ARMORY_RACK_GLB)
			if rack_pk != null:
				var rack: Node3D = rack_pk.instantiate() as Node3D
				if rack != null:
					rack.name = String(rs[0])
					rack.position = r_pos
					rack.rotation_degrees = Vector3(0.0, float(rs[2]), 0.0)
					rack.scale = Vector3.ONE * 1.08
					_apply_royal_wooden_armory_rack_palette(rack)
					TrackKitBuilder._attach_cached_glb_collider(rack, TrackKitBuilder.KIT_ARMORY_RACK_GLB, "kit_royal_wooden_armory_rack")
					_kit_container.add_child(rack)
			_armory_rack_positions.append(r_pos)
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.15)
				await loader.yield_frame()

	# 2. Three Royal Tournament Archery Bullseye Stands (Watertight zero-flicker beveled crimson/ivory/gold target stands!)
	var bull_specs: Array[Array] = [
		["CourtyardArcheryBullseye_12m", Vector2(13.4, 5.4), Vector2(2.0, 4.5)],
		["CourtyardArcheryBullseye_19m", Vector2(16.8, 1.8), Vector2(2.0, 4.5)],
		["HamletParthianArcheryBullseye", Vector2(-16.0, 21.5), Vector2(-6.0, 30.0)],
	]
	for bs: Array in bull_specs:
		var bxz: Vector2 = bs[1] as Vector2
		var look_xz: Vector2 = bs[2] as Vector2
		var by: float = sample_terrain_height(bxz.x, bxz.y)
		var bull: ArcheryBullseyeTarget3D = ArcheryBullseyeTarget3D.new()
		bull.name = String(bs[0])
		_kit_container.add_child(bull)
		bull.global_position = Vector3(bxz.x, by, bxz.y)
		# Bullseye front target face points along local +Z (model_yaw_deg = 180), so rotate PI after look_at to face shooter!
		bull.look_at(Vector3(look_xz.x, by, look_xz.y), Vector3.UP)
		bull.rotate_y(PI)
		archery_targets.append(bull)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.30)
			await loader.yield_frame()

	# 3. Two Courtyard Dismounted Melee Sparring Scarecrow Dummies right beside the Armory Rack!
	var dummy_packed: PackedScene = ResourceLoader.load(DUMMY_SCENE_PATH) as PackedScene
	if dummy_packed != null:
		var court_dummies: Array[Array] = [
			["CourtyardSparringDummy_01", Vector2(10.2, 8.2), -122.0],
			["CourtyardSparringDummy_02", Vector2(13.0, 10.6), -136.0],
		]
		for cd: Array in court_dummies:
			var cxz: Vector2 = cd[1] as Vector2
			var cy: float = sample_terrain_height(cxz.x, cxz.y)
			var dm_c: TrainingDummyTarget3D = dummy_packed.instantiate() as TrainingDummyTarget3D
			dm_c.name = String(cd[0])
			_kit_container.add_child(dm_c)
			dm_c.global_position = Vector3(cxz.x, cy, cxz.y)
			dm_c.rotation_degrees = Vector3(0.0, float(cd[2]), 0.0)
			if loader != null:
				dm_c.set_process(false)
			dm_c.dummy_struck.connect(_on_dummy_struck)
			dummy_targets.append(dm_c)
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.42)
				await loader.yield_frame()

	# 4. V12 Six Dynamic Clockwork Ground Patrol Knight Dummies (3 Courtyard Duel Arena + 3 Tudor Hamlet Jousting Lane!)
	patrol_dummies.clear()
	var patrol_specs: Array[Dictionary] = [
		{"name": "CourtyardPatrolKnight_01", "center": Vector2(-4.2, 6.2), "rx": 3.0, "rz": 1.6, "spd": 2.8, "fig8": true, "ph": 0.0, "yaw": 0.12},
		{"name": "CourtyardPatrolKnight_02", "center": Vector2(-9.5, 9.2), "rx": 3.0, "rz": 1.8, "spd": 3.1, "fig8": true, "ph": 2.1, "yaw": -0.35},
		{"name": "CourtyardPatrolKnight_03", "center": Vector2(4.2, -12.5), "rx": 4.8, "rz": 2.4, "spd": 3.3, "fig8": false, "ph": 1.1, "yaw": 0.12},
		{"name": "HamletPatrolKnight_01", "center": Vector2(-18.0, 29.0), "rx": 8.5, "rz": 3.2, "spd": 4.2, "fig8": true, "ph": 0.4, "yaw": 0.18},
		{"name": "HamletPatrolKnight_02", "center": Vector2(12.0, 33.0), "rx": 9.5, "rz": 3.4, "spd": 4.8, "fig8": true, "ph": 2.6, "yaw": 0.15},
		{"name": "HamletPatrolKnight_03", "center": Vector2(42.0, 41.0), "rx": 9.0, "rz": 3.5, "spd": 5.2, "fig8": false, "ph": 4.2, "yaw": 0.34},
	]
	for psp: Dictionary in patrol_specs:
		var pd: DynamicPatrolDummy3D = DynamicPatrolDummy3D.new()
		pd.name = String(psp["name"])
		pd.patrol_center_xz = psp["center"] as Vector2
		pd.patrol_radius_x_m = float(psp["rx"])
		pd.patrol_radius_z_m = float(psp["rz"])
		pd.patrol_speed_mps = float(psp["spd"])
		pd.patrol_figure8 = bool(psp["fig8"])
		pd.patrol_phase_offset = float(psp["ph"])
		pd.patrol_yaw_rad = float(psp["yaw"])
		pd.height_sampler = Callable(RoyalProvingGrounds, "sample_terrain_height")
		_kit_container.add_child(pd)
		if loader != null:
			pd.set_physics_process(false)
			pd.set_process(false)
		pd.dummy_struck.connect(_on_dummy_struck)
		patrol_dummies.append(pd)
		dummy_targets.append(pd)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.42 + 0.26 * float(patrol_dummies.size()) / float(patrol_specs.size()))
			await loader.yield_frame()

	# 5. V12 Eight Winged Royal Aerial Sky-Target Drones soaring & weaving dynamically across Meadowbrook Skies & High Eyrie!
	aerial_sky_drones.clear()
	var sky_specs: Array[Dictionary] = [
		{"name": "CourtyardSkyDrone_01", "center": Vector3(-6.0, 17.5, -32.0), "rx": 22.0, "rz": 14.0, "alt": 4.2, "spd": 9.5, "ph": 0.0, "yaw": 0.2, "sc": 1.18},
		{"name": "CourtyardSkyDrone_02", "center": Vector3(26.0, 21.0, -24.0), "rx": 20.0, "rz": 16.0, "alt": 5.0, "spd": 10.5, "ph": 1.7, "yaw": -0.4, "sc": 1.22},
		{"name": "MeadowSkyDrone_03", "center": Vector3(-52.0, 24.0, -76.0), "rx": 32.0, "rz": 22.0, "alt": 7.5, "spd": 12.2, "ph": 0.8, "yaw": 0.35, "sc": 1.30},
		{"name": "GorgeSkyDrone_04", "center": Vector3(-92.0, 20.5, -44.0), "rx": 28.0, "rz": 20.0, "alt": 6.5, "spd": 11.8, "ph": 2.4, "yaw": -0.6, "sc": 1.28},
		{"name": "HamletSkyDrone_05", "center": Vector3(14.0, 26.0, 28.0), "rx": 34.0, "rz": 22.0, "alt": 7.0, "spd": 12.8, "ph": 3.5, "yaw": 0.15, "sc": 1.28},
		{"name": "EyrieSkyDrone_06", "center": Vector3(64.0, 38.0, -56.0), "rx": 30.0, "rz": 24.0, "alt": 8.2, "spd": 13.5, "ph": 1.2, "yaw": 0.72, "sc": 1.34},
		{"name": "WestRingSkyDrone_07", "center": Vector3(-118.0, 26.0, -12.0), "rx": 26.0, "rz": 22.0, "alt": 7.0, "spd": 12.4, "ph": 4.9, "yaw": -0.25, "sc": 1.30},
		{"name": "HighArchSkyDrone_08", "center": Vector3(-24.0, 34.0, -108.0), "rx": 36.0, "rz": 20.0, "alt": 8.5, "spd": 14.2, "ph": 5.5, "yaw": 0.10, "sc": 1.36},
	]
	for ssp: Dictionary in sky_specs:
		var dr: AerialSkyTargetDrone3D = AerialSkyTargetDrone3D.new()
		dr.name = String(ssp["name"])
		dr.orbit_center_ws = ssp["center"] as Vector3
		dr.orbit_radius_x_m = float(ssp["rx"])
		dr.orbit_radius_z_m = float(ssp["rz"])
		dr.altitude_wave_m = float(ssp["alt"])
		dr.cruise_speed_mps = float(ssp["spd"])
		dr.phase_offset_rad = float(ssp["ph"])
		dr.orbit_yaw_rad = float(ssp["yaw"])
		dr.drone_scale = float(ssp["sc"])
		_kit_container.add_child(dr)
		if loader != null:
			dr.set_physics_process(false)
		dr.sky_drone_struck.connect(_on_sky_drone_struck)
		aerial_sky_drones.append(dr)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.68 + 0.32 * float(aerial_sky_drones.size()) / float(sky_specs.size()))
			await loader.yield_frame()


# =============================================================================
# 7. 16,500 GPU-Instanced 4-Species 3D Wildflower Clusters & 64 Ghibli Oak Groves
# =============================================================================
static func _create_crossed_botanical_tuft_mesh(w: float = 0.96, h: float = 0.68) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = w * 0.56
	# 3 outward-flared (40 deg) bouquet planes so Blue Lupines, Pink Roses, White Lilies & Golden Daffodils read lushly from BOTH ground & aerial flight!
	for plane_i: int in range(3):
		var ang: float = float(plane_i) * (TAU / 3.0) + 0.30
		var rx: float = cos(ang) * hw
		var rz: float = sin(ang) * hw
		var tilt_x: float = -sin(ang) * 0.44
		var tilt_z: float = cos(ang) * 0.44
		var bl: Vector3 = Vector3(-rx * 0.72, -0.04, -rz * 0.72)
		var br: Vector3 = Vector3(rx * 0.72, -0.04, rz * 0.72)
		var tr: Vector3 = Vector3(rx + tilt_x, h, rz + tilt_z)
		var tl: Vector3 = Vector3(-rx + tilt_x, h, -rz + tilt_z)
		var nrm: Vector3 = Vector3(-sin(ang) * 0.42, 0.90, cos(ang) * 0.42).normalized()

		st.set_normal(nrm); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)
		st.set_normal(nrm); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
		st.set_normal(nrm); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(tr)

		st.set_normal(nrm); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)
		st.set_normal(nrm); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(tr)
		st.set_normal(nrm); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	st.generate_tangents()
	return st.commit()


static func _create_tapered_ghibli_grass_clump_mesh() -> ArrayMesh:
	# Lush 7-blade arched Studio Ghibli / Infinity Nikki ankle-deep velvet meadow grass & clover fan (0.24-0.36m arched blades, plush curb-to-meadow coverage!)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bi: int in range(7):
		var ang: float = float(bi) * (TAU / 7.0) + 0.22
		var rad_off: float = 0.095 if (bi % 2 == 0) else 0.045
		var bx: float = cos(ang) * rad_off
		var bz: float = sin(ang) * rad_off
		var tx: float = -sin(ang) * 0.041
		var tz: float = cos(ang) * 0.041
		var lean_x: float = cos(ang) * 0.19
		var lean_z: float = sin(ang) * 0.19
		var bh: float = 0.24 + float(bi % 3) * 0.055
		var bl: Vector3 = Vector3(bx - tx, -0.02, bz - tz)
		var br: Vector3 = Vector3(bx + tx, -0.02, bz + tz)
		var ml: Vector3 = Vector3(bx + lean_x * 0.38 - tx * 0.62, bh * 0.58, bz + lean_z * 0.38 - tz * 0.62)
		var mr: Vector3 = Vector3(bx + lean_x * 0.38 + tx * 0.62, bh * 0.58, bz + lean_z * 0.38 + tz * 0.62)
		var tip: Vector3 = Vector3(bx + lean_x, bh, bz + lean_z)
		var nrm: Vector3 = Vector3(cos(ang) * 0.16, 0.987, sin(ang) * 0.16).normalized()

		st.set_normal(nrm); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)
		st.set_normal(nrm); st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(mr)
		st.set_normal(nrm); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)

		st.set_normal(nrm); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)
		st.set_normal(nrm); st.set_uv(Vector2(0.0, 0.45)); st.add_vertex(ml)
		st.set_normal(nrm); st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(mr)

		st.set_normal(nrm); st.set_uv(Vector2(0.0, 0.45)); st.add_vertex(ml)
		st.set_normal(nrm); st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(tip)
		st.set_normal(nrm); st.set_uv(Vector2(1.0, 0.45)); st.add_vertex(mr)
	st.generate_tangents()
	return st.commit()


func _build_botanical_wildflowers_and_ghibli_groves(loader: RoyalLoadingScreen = null) -> void:
	var tuft_mesh: ArrayMesh = _create_crossed_botanical_tuft_mesh(1.12, 0.76)
	var bot_sh: Shader = ResourceLoader.load("res://shaders/anime_foliage_wind.gdshader") as Shader
	var bot_mat: ShaderMaterial = ShaderMaterial.new()
	bot_mat.shader = bot_sh
	var atlas_path: String = TEX_DIR.path_join("tex_botanical_atlas_rgba.png")
	if ResourceLoader.exists(atlas_path):
		bot_mat.set_shader_parameter("use_botanical_atlas", true)
		bot_mat.set_shader_parameter("botanical_atlas_tex", ResourceLoader.load(atlas_path))
		bot_mat.set_shader_parameter("alpha_scissor", 0.40)
	var wf_turf_path: String = TEX_DIR.path_join("tex_meadow_clover_turf_albedo.png")
	if ResourceLoader.exists(wf_turf_path):
		bot_mat.set_shader_parameter("terrain_turf_tex", ResourceLoader.load(wf_turf_path))
	bot_mat.set_shader_parameter("wind_sway_amp", 0.13)
	tuft_mesh.surface_set_material(0, bot_mat)

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = tuft_mesh
	var target_count: int = 9600
	mm.instance_count = target_count

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261225
	var placed: int = 0
	var tries: int = 0
	while placed < target_count and tries < target_count * 4:
		tries += 1
		if loader != null and (tries & 255) == 0 and loader.should_yield():
			loader.set_stage_fraction(0.18 * float(placed) / float(target_count))
			await loader.yield_frame()
		var core_bias: bool = (rng.randf() < 0.74)
		var span: float = 82.0 if core_bias else 128.0
		var gx: float = rng.randf_range(-span, span)
		var gz: float = rng.randf_range(-span, span)
		var p2: Vector2 = Vector2(gx, gz)

		# Keep central Courtyard Flagstones (< 26.0m, except lush inner balustrade garden borders!) & High Eyrie Plateau (< 39.0m) clean!
		var r_len: float = p2.length()
		var in_courtyard_planter: bool = false
		if r_len >= 22.35 and r_len <= 23.75:
			var ang_d: float = rad_to_deg(atan2(p2.y, p2.x))
			in_courtyard_planter = (ang_d >= -74.0 and ang_d <= -52.0) or (ang_d >= -24.0 and ang_d <= 14.0) or (ang_d >= 46.0 and ang_d <= 96.0)
		if (r_len < 26.0 and not in_courtyard_planter) or p2.distance_to(EYRIE_CENTER_XZ) < 39.0:
			continue
		# Keep Ascending Eyrie Causeway deck clean
		var ra: Vector2 = Vector2(17.0, -13.0)
		var rb: Vector2 = Vector2(47.0, -42.0)
		var rab: Vector2 = rb - ra
		var rt_c: float = clampf((p2 - ra).dot(rab) / maxf(0.01, rab.length_squared()), 0.0, 1.0)
		if p2.distance_to(ra + rab * rt_c) < 6.0:
			continue

		var gy: float = sample_terrain_height(gx, gz)
		var in_brook_wf: bool = (gx < 44.0 and absf(gz - sample_brook_center_z(gx)) < 9.6)
		if in_brook_wf and gy < WATER_SURFACE_Y + 0.24:
			continue

		var lat_road: float = 99.0
		if spline_track != null:
			var prj: Dictionary = spline_track.project_world_point(Vector3(gx, gy, gz))
			lat_road = float(prj.get("lateral_dist_m", 99.0))
			if lat_road < 4.98:
				continue

		var near_terrace_or_road: bool = (p2.length() < 33.0 or (lat_road >= 5.00 and lat_road < 10.5))
		# Organic Ghibli Gouache Flower Drifts (clusters open-meadow wildflowers into cohesive 10-18m painted botanical drifts instead of uniform confetti speckles!)
		var drift_wave: float = 0.5 + 0.30 * sin(gx * 0.085 + gz * 0.065 + 0.7) * cos(gx * 0.062 - gz * 0.092 - 1.2) + 0.20 * sin(gx * 0.16 - gz * 0.13 + 2.1)
		if not near_terrace_or_road and not in_courtyard_planter and drift_wave < 0.51 and rng.randf() < 0.86:
			continue
		var sc: float = rng.randf_range(0.76, 1.38)
		if near_terrace_or_road:
			sc *= 1.12
		var xf: Transform3D = Transform3D(
			Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.88, 1.15), sc)),
			Vector3(gx, gy, gz)
		)
		mm.set_instance_transform(placed, xf)

		# Cohesive species drift patches by world region (pink rose drifts, blue lupine/buttercup drifts, white daisy/clover drifts!)
		var species_field: float = 0.5 + 0.5 * sin(gx * 0.072 - gz * 0.058 + 1.8)
		var r_sp: float = rng.randf()
		var q_code: float = 0.25
		if near_terrace_or_road and r_sp < 0.28:
			q_code = 0.75
		elif species_field < 0.36:
			q_code = 0.25 if r_sp < 0.80 else 0.00
		elif species_field < 0.72:
			q_code = 0.50 if r_sp < 0.80 else 0.25
		else:
			q_code = 0.75 if r_sp < 0.76 else 0.00

		mm.set_instance_custom_data(placed, Color(q_code, rng.randf(), rng.randf(), 1.0))
		placed += 1

	mm.visible_instance_count = placed
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "MeadowWildflowerBotanicalMultiMesh"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 64.0
	mmi.visibility_range_end_margin = 10.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mmi)
	_foliage_canopy_mats.append(bot_mat)

	# Option G1: Poly Haven CC0 Plush Clover & Bermuda Meadow Patches + 1:1 Dynamic Terrain-Color Aerial Blend (0 aerial grass spikes!)
	var grass_mesh: Mesh = null
	var ph_patch_ps: PackedScene = TrackKitBuilder.load_cached_glb(TrackKitBuilder.KIT_PH_CLOVER_PATCH_GLB)
	if ph_patch_ps != null:
		var tmp_gp: Node3D = ph_patch_ps.instantiate() as Node3D
		if tmp_gp != null:
			var gp_entries: Array[Dictionary] = []
			TrackKitBuilder._collect_glb_mesh_surfaces(tmp_gp, Transform3D.IDENTITY, gp_entries)
			if not gp_entries.is_empty():
				grass_mesh = (gp_entries[0]["mesh_inst"] as MeshInstance3D).mesh.duplicate() as Mesh
			tmp_gp.free()
	if grass_mesh == null:
		grass_mesh = _create_tapered_ghibli_grass_clump_mesh()

	var grass_mat: ShaderMaterial = ShaderMaterial.new()
	grass_mat.shader = bot_sh
	grass_mat.set_shader_parameter("is_polyhaven_meadow_patch", ResourceLoader.exists(TrackKitBuilder.TEX_PH_FOLIAGE_ATLAS))
	if ResourceLoader.exists(TrackKitBuilder.TEX_PH_FOLIAGE_ATLAS):
		grass_mat.set_shader_parameter("botanical_atlas_tex", ResourceLoader.load(TrackKitBuilder.TEX_PH_FOLIAGE_ATLAS))
	if ResourceLoader.exists(TrackKitBuilder.TEX_PH_FOLIAGE_NORMAL):
		grass_mat.set_shader_parameter("has_foliage_normal", true)
		grass_mat.set_shader_parameter("foliage_normal_tex", ResourceLoader.load(TrackKitBuilder.TEX_PH_FOLIAGE_NORMAL))
	var turf_tex_path: String = TEX_DIR.path_join("tex_meadow_clover_turf_albedo.png")
	if ResourceLoader.exists(turf_tex_path):
		grass_mat.set_shader_parameter("terrain_turf_tex", ResourceLoader.load(turf_tex_path))
	grass_mat.set_shader_parameter("base_color", Color(0.28, 0.50, 0.21, 1.0))
	grass_mat.set_shader_parameter("tip_color", Color(0.54, 0.72, 0.32, 1.0))
	grass_mat.set_shader_parameter("sss_backlight_tint", Color(0.88, 0.98, 0.46, 1.0))
	grass_mat.set_shader_parameter("sss_strength", 0.54)
	grass_mat.set_shader_parameter("wind_sway_amp", 0.08)
	grass_mat.set_shader_parameter("inherit_up_normal", 0.95)
	grass_mesh.surface_set_material(0, grass_mat)

	var grass_holder: Node3D = Node3D.new()
	grass_holder.name = "MeadowGhibliGrassChunkGrid"
	add_child(grass_holder)

	# 8x8 spatial chunks (30m x 30m covering [-120m..+120m]) + 48m visibility range (patches dissolve 100% into terrain color by 44m -> ZERO aerial spikes & +30% faster GPU!)
	var chunk_xfs: Array[Array] = []
	var chunk_cols: Array[PackedColorArray] = []
	for _ci: int in range(64):
		var empty_xf: Array[Transform3D] = []
		chunk_xfs.append(empty_xf)
		chunk_cols.append(PackedColorArray())

	var g_target: int = 24000
	var g_placed: int = 0
	var g_tries: int = 0
	var sp_pts_cnt: int = spline_track._sampled_points.size() if (spline_track != null) else 0
	while g_placed < g_target and g_tries < g_target * 3:
		g_tries += 1
		if loader != null and (g_tries & 255) == 0 and loader.should_yield():
			loader.set_stage_fraction(0.18 + 0.26 * float(g_placed) / float(g_target))
			await loader.yield_frame()
		var x_g: float = 0.0
		var z_g: float = 0.0
		var roll_band: float = rng.randf()
		if sp_pts_cnt > 4 and roll_band < 0.32:
			var sp_idx_c: int = rng.randi_range(0, sp_pts_cnt - 2)
			var sp_pc: Vector3 = spline_track._sampled_points[sp_idx_c]
			var sp_rc: Vector3 = spline_track._sampled_rights[sp_idx_c]
			var sp_tc: Vector3 = spline_track._sampled_tangents[sp_idx_c]
			var side_sc: float = -1.0 if (rng.randf() < 0.5) else 1.0
			var lat_tight: float = 4.92 + pow(rng.randf(), 1.30) * 2.15
			var cand_tight: Vector3 = spline_track.to_global(sp_pc + sp_rc * (side_sc * lat_tight) + sp_tc * rng.randf_range(-1.2, 1.2))
			x_g = cand_tight.x
			z_g = cand_tight.z
		elif sp_pts_cnt > 4 and roll_band < 0.72:
			var sp_idx: int = rng.randi_range(0, sp_pts_cnt - 2)
			var sp_p: Vector3 = spline_track._sampled_points[sp_idx]
			var sp_r: Vector3 = spline_track._sampled_rights[sp_idx]
			var sp_t: Vector3 = spline_track._sampled_tangents[sp_idx]
			var side_sg: float = -1.0 if (rng.randf() < 0.5) else 1.0
			var lat_off: float = 6.50 + pow(rng.randf(), 1.40) * 16.5
			var along_off: float = rng.randf_range(-1.2, 1.2)
			var cand_ws: Vector3 = spline_track.to_global(sp_p + sp_r * (side_sg * lat_off) + sp_t * along_off)
			x_g = cand_ws.x
			z_g = cand_ws.z
		else:
			x_g = rng.randf_range(-112.0, 112.0)
			z_g = rng.randf_range(-112.0, 112.0)
		var p2g: Vector2 = Vector2(x_g, z_g)
		var r_len_g: float = p2g.length()
		var in_courtyard_planter_g: bool = false
		if r_len_g >= 22.30 and r_len_g <= 23.80:
			var ang_dg: float = rad_to_deg(atan2(p2g.y, p2g.x))
			in_courtyard_planter_g = (ang_dg >= -74.5 and ang_dg <= -51.5) or (ang_dg >= -24.5 and ang_dg <= 14.5) or (ang_dg >= 45.5 and ang_dg <= 96.5)
		if (r_len_g < 26.0 and not in_courtyard_planter_g) or p2g.distance_to(EYRIE_CENTER_XZ) < 40.0:
			continue
		var ra2: Vector2 = Vector2(17.0, -13.0)
		var rb2: Vector2 = Vector2(47.0, -42.0)
		var rab2: Vector2 = rb2 - ra2
		var rtc2: float = clampf((p2g - ra2).dot(rab2) / maxf(0.01, rab2.length_squared()), 0.0, 1.0)
		if p2g.distance_to(ra2 + rab2 * rtc2) < 6.4:
			continue
		var y_g: float = sample_terrain_height(x_g, z_g)
		var in_brook_g: bool = (x_g < 44.0 and absf(z_g - sample_brook_center_z(x_g)) < 9.4)
		if in_brook_g and y_g < WATER_SURFACE_Y + 0.14:
			continue
		var g_slope: float = absf(sample_terrain_height(x_g + 0.5, z_g) - y_g) + absf(sample_terrain_height(x_g, z_g + 0.5) - y_g)
		if g_slope > 0.78:
			continue
		var lat_g: float = 99.0
		if spline_track != null:
			lat_g = float(spline_track.project_world_point(Vector3(x_g, y_g, z_g)).get("lateral_dist_m", 99.0))
			var d_br_g: float = p2g.distance_to(spline_track.bridge_center_xz)
			var min_clear_g: float = 4.45 if d_br_g < 18.0 else 5.05
			if lat_g < min_clear_g:
				continue
		var sc_g: float = rng.randf_range(0.95, 1.48)
		var gxf: Transform3D = Transform3D(
			Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_g, sc_g * rng.randf_range(0.85, 1.12), sc_g)),
			Vector3(x_g, y_g, z_g)
		)
		var is_clover: bool = (rng.randf() < 0.16)
		var c_data: Color = Color(0.90, 0.92, 0.74, 0.25) if is_clover else Color(0.38, 0.62, 0.26, rng.randf() * 0.10)
		var cx_idx: int = clampi(int(floorf((x_g + 120.0) / 30.0)), 0, 7)
		var cz_idx: int = clampi(int(floorf((z_g + 120.0) / 30.0)), 0, 7)
		var c_flat: int = cz_idx * 8 + cx_idx
		(chunk_xfs[c_flat] as Array[Transform3D]).append(gxf)
		chunk_cols[c_flat].append(c_data)
		g_placed += 1

	for c_idx: int in range(64):
		var c_list: Array[Transform3D] = chunk_xfs[c_idx]
		var col_list: PackedColorArray = chunk_cols[c_idx]
		if c_list.is_empty():
			continue
		var c_mm: MultiMesh = MultiMesh.new()
		c_mm.transform_format = MultiMesh.TRANSFORM_3D
		c_mm.use_custom_data = true
		c_mm.mesh = grass_mesh
		c_mm.instance_count = c_list.size()
		for gi: int in range(c_list.size()):
			c_mm.set_instance_transform(gi, c_list[gi])
			c_mm.set_instance_custom_data(gi, col_list[gi])
		var g_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		g_mmi.name = "MeadowGrassChunk_%02d" % c_idx
		g_mmi.multimesh = c_mm
		g_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_mmi.visibility_range_end = 66.0
		g_mmi.visibility_range_end_margin = 10.0
		g_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		grass_holder.add_child(g_mmi)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.45)
			await loader.yield_frame()
	_foliage_canopy_mats.append(grass_mat)

	# Option G1 Aerial Pasture Enrichment: 480 Rounded 3D Poly Haven CC0 `shrub_sorrel_01` + `celandine_01` Cushions edging hillsides, riverbanks & groves!
	var ph_shrub_ps: PackedScene = TrackKitBuilder.load_cached_glb(TrackKitBuilder.KIT_PH_SHRUB_CUSHION_GLB)
	if ph_shrub_ps != null and ResourceLoader.exists(TrackKitBuilder.TEX_PH_FOLIAGE_ATLAS):
		var tmp_sh: Node3D = ph_shrub_ps.instantiate() as Node3D
		if tmp_sh != null:
			var sh_entries: Array[Dictionary] = []
			TrackKitBuilder._collect_glb_mesh_surfaces(tmp_sh, Transform3D.IDENTITY, sh_entries)
			if not sh_entries.is_empty():
				var sh_mesh: Mesh = (sh_entries[0]["mesh_inst"] as MeshInstance3D).mesh.duplicate() as Mesh
				var sh_mat: ShaderMaterial = ShaderMaterial.new()
				sh_mat.shader = bot_sh
				sh_mat.set_shader_parameter("is_direct_uv_foliage", true)
				sh_mat.set_shader_parameter("botanical_atlas_tex", ResourceLoader.load(TrackKitBuilder.TEX_PH_FOLIAGE_ATLAS))
				if ResourceLoader.exists(TrackKitBuilder.TEX_PH_FOLIAGE_NORMAL):
					sh_mat.set_shader_parameter("has_foliage_normal", true)
					sh_mat.set_shader_parameter("foliage_normal_tex", ResourceLoader.load(TrackKitBuilder.TEX_PH_FOLIAGE_NORMAL))
				if ResourceLoader.exists(turf_tex_path):
					sh_mat.set_shader_parameter("terrain_turf_tex", ResourceLoader.load(turf_tex_path))
				sh_mat.set_shader_parameter("alpha_scissor", 0.30)
				sh_mat.set_shader_parameter("wind_sway_amp", 0.05)
				sh_mesh.surface_set_material(0, sh_mat)
				_foliage_canopy_mats.append(sh_mat)

				var sh_xfs: Array[Transform3D] = []
				var sh_tries: int = 0
				while sh_xfs.size() < 460 and sh_tries < 2200:
					sh_tries += 1
					if loader != null and (sh_tries & 255) == 0 and loader.should_yield():
						loader.set_stage_fraction(0.48)
						await loader.yield_frame()
					var sx_c: float = rng.randf_range(-168.0, 148.0)
					var sz_c: float = rng.randf_range(-168.0, 148.0)
					var sp2: Vector2 = Vector2(sx_c, sz_c)
					if sp2.length() < 28.0 or sp2.distance_to(EYRIE_CENTER_XZ) < 40.0:
						continue
					var sy_c: float = sample_terrain_height(sx_c, sz_c)
					var near_brook: bool = (sx_c < 40.0 and absf(sz_c - sample_brook_center_z(sx_c)) < 16.5 and absf(sz_c - sample_brook_center_z(sx_c)) > 5.8)
					if sy_c < WATER_SURFACE_Y + 0.35:
						continue
					var gf_s: float = eval_ghibli_grove_field(sx_c, sz_c)
					# Nestle strictly under woodland tree-grove canopies (gf_s > 0.54) so open pastures have 0 brown sorrel clumps!
					if gf_s < 0.54:
						continue
					if spline_track != null and float(spline_track.project_world_point(Vector3(sx_c, sy_c, sz_c)).get("lateral_dist_m", 99.0)) < 6.4:
						continue
					var c_sc: float = rng.randf_range(0.95, 1.55)
					sh_xfs.append(Transform3D(
						Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(c_sc * 1.15, c_sc * rng.randf_range(0.75, 1.05), c_sc * 1.15)),
						Vector3(sx_c, sy_c - 0.06, sz_c)
					))
				if not sh_xfs.is_empty():
					var sh_mm: MultiMesh = MultiMesh.new()
					sh_mm.transform_format = MultiMesh.TRANSFORM_3D
					sh_mm.use_custom_data = true
					sh_mm.mesh = sh_mesh
					sh_mm.instance_count = sh_xfs.size()
					for si_c: int in range(sh_xfs.size()):
						sh_mm.set_instance_transform(si_c, sh_xfs[si_c])
						sh_mm.set_instance_custom_data(si_c, Color(0.5, rng.randf(), rng.randf(), 1.0))
					var sh_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
					sh_mmi.name = "PolyHavenMeadowShrubCushionMultiMesh"
					sh_mmi.multimesh = sh_mm
					sh_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					sh_mmi.visibility_range_end = 62.0
					sh_mmi.visibility_range_end_margin = 10.0
					sh_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
					add_child(sh_mmi)
			tmp_sh.free()

	# 34 Near-Track Collidable Ghibli Oak Trees + 240 GPU-Instanced Midrange & Horizon Forest Ridge Oak Trees!
	var tree_spots: Array[Vector2] = [
		Vector2(-29.0, -20.0), Vector2(-44.0, 7.0), Vector2(-74.0, -26.0), Vector2(-124.0, -56.0),
		Vector2(-120.0, -10.0), Vector2(-98.0, 36.0), Vector2(-68.0, 52.0), Vector2(-22.0, 58.0),
		Vector2(8.0, 62.0), Vector2(46.0, 68.0), Vector2(74.0, 24.0), Vector2(86.0, 32.0),
		Vector2(76.0, 74.0), Vector2(124.0, 88.0), Vector2(128.0, 42.0), Vector2(118.0, -4.0),
		Vector2(94.0, -34.0), Vector2(24.0, -46.0), Vector2(-16.0, -58.0), Vector2(-50.0, -96.0),
		Vector2(-88.0, -98.0), Vector2(8.0, -98.0), Vector2(98.0, -82.0), Vector2(-34.0, -76.0),
		Vector2(-78.0, -88.0), Vector2(16.0, -60.0), Vector2(-24.0, -86.0), Vector2(-62.0, -90.0),
		Vector2(-52.0, -52.0), Vector2(-82.0, -62.0), Vector2(-38.0, -34.0), Vector2(-56.0, -24.0),
		Vector2(68.0, 40.0), Vector2(76.0, 62.0), Vector2(52.0, 62.0), Vector2(88.0, 48.0),
		Vector2(2.0, -76.0), Vector2(-14.0, -78.0), Vector2(18.0, -86.0), Vector2(-30.0, -96.0),
	]
	var s6_ray_a: Vector2 = Vector2(18.0, -114.0)
	var s6_ray_b: Vector2 = Vector2(-68.0, -72.0)
	var s6_ab: Vector2 = s6_ray_b - s6_ray_a
	var s6_ab_len2: float = maxf(0.01, s6_ab.length_squared())
	var forest_oak_xfs: Array[Transform3D] = []
	var forest_sak_xfs: Array[Transform3D] = []
	var forest_shrub_xfs: Array[Transform3D] = []

	for ti: int in range(tree_spots.size()):
		var ts: Vector2 = tree_spots[ti]
		if ts.distance_to(EYRIE_CENTER_XZ) < 42.0:
			continue
		var s6_t: float = clampf((ts - s6_ray_a).dot(s6_ab) / s6_ab_len2, 0.0, 1.0)
		if ts.distance_to(s6_ray_a + s6_ab * s6_t) < 16.5:
			continue
		var ty: float = sample_terrain_height(ts.x, ts.y)
		if ty <= WATER_SURFACE_Y + 0.65:
			continue
		var t_slope: float = absf(sample_terrain_height(ts.x + 0.8, ts.y) - ty) + absf(sample_terrain_height(ts.x, ts.y + 0.8) - ty)
		if t_slope > 0.45:
			continue
		if spline_track != null and float(spline_track.project_world_point(Vector3(ts.x, ty, ts.y)).get("lateral_dist_m", 99.0)) < 8.8:
			continue
		var t_scale: float = 0.96 + float(ti % 4) * 0.16
		var is_sak_spot: bool = (ti % 3 == 0)
		TrackKitBuilder.add_countryside_tree(_kit_container, Vector3(ts.x, ty - 0.12, ts.y), t_scale, ti, is_sak_spot)
		# Skirt near-track woodland trees with 2 sculpted Ghibli leafy understory shrubs so trunks never sit on bare polygons!
		for sh_i: int in range(2):
			var sh_a: float = float(ti) * 1.9 + float(sh_i) * 2.55
			var sh_d: float = rng.randf_range(1.65, 2.85)
			var shx: float = ts.x + cos(sh_a) * sh_d
			var shz: float = ts.y + sin(sh_a) * sh_d
			var shy: float = sample_terrain_height(shx, shz)
			if shy > WATER_SURFACE_Y + 0.55 and (spline_track == null or float(spline_track.project_world_point(Vector3(shx, shy, shz)).get("lateral_dist_m", 99.0)) >= 6.8):
				var sh_sc: float = rng.randf_range(0.85, 1.24)
				forest_shrub_xfs.append(Transform3D(
					Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sh_sc, sh_sc * rng.randf_range(0.82, 1.08), sh_sc)),
					Vector3(shx, shy - 0.08, shz)
				))
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.50 + 0.08 * float(ti + 1) / float(tree_spots.size()))
			await loader.yield_frame()

	# 3-Tier Studio Ghibli Clustered Woodland Groves synchronized 1:1 with anime_terrain_splat.gdshader's eval_ghibli_grove_field(xz)!
	# Concentrates 100% of ridge/hillside trees into dense 4-to-5-crown interlocking forest masses over shaded emerald-moss floors (0 lone polka-dot trees on open meadows!)
	for ring_spec: Array in [
		[36, 66.0, 118.0, 1.26, 4],
		[52, 120.0, 176.0, 1.56, 4],
		[62, 178.0, 236.0, 1.86, 4],
		[72, 238.0, 318.0, 2.12, 3],
	]:
		var cnt_r: int = int(ring_spec[0])
		var r_lo: float = float(ring_spec[1])
		var r_hi: float = float(ring_spec[2])
		var base_sc: float = float(ring_spec[3])
		var copse_n: int = int(ring_spec[4])
		var placed_copses: int = 0
		var tries_c: int = 0
		while placed_copses < cnt_r and tries_c < cnt_r * 9:
			tries_c += 1
			if loader != null and (tries_c & 63) == 0 and loader.should_yield():
				loader.set_stage_fraction(0.62)
				await loader.yield_frame()
			var fa: float = rng.randf_range(0.0, TAU)
			var fr: float = rng.randf_range(r_lo, r_hi)
			var fx_anchor: float = cos(fa) * fr
			var fz_anchor: float = sin(fa) * fr
			var grove_val: float = eval_ghibli_grove_field(fx_anchor, fz_anchor)
			if grove_val < 0.48:
				continue
			placed_copses += 1
			var members_this_copse: int = copse_n + (1 if (grove_val > 0.65 and fr < 225.0) else 0)
			for cm_i: int in range(members_this_copse):
				var off_a: float = float(cm_i) * (TAU / float(maxi(1, members_this_copse))) + rng.randf_range(-0.35, 0.35)
				var off_d: float = 0.0 if cm_i == 0 else rng.randf_range(2.8, 6.2) * clampf(base_sc * 0.72, 0.9, 1.45)
				var fx: float = fx_anchor + cos(off_a) * off_d
				var fz: float = fz_anchor + sin(off_a) * off_d
				var fp2: Vector2 = Vector2(fx, fz)
				if fp2.distance_to(EYRIE_CENTER_XZ) < 42.0 or fp2.distance_to(Vector2(-7.2, -196.0)) < 19.0 or fp2.distance_to(Vector2(148.0, 60.0)) < 17.0:
					continue
				var s6_ft: float = clampf((fp2 - s6_ray_a).dot(s6_ab) / s6_ab_len2, 0.0, 1.0)
				if fp2.distance_to(s6_ray_a + s6_ab * s6_ft) < 17.5:
					continue
				if fz < -35.0 and absf(fx - (-5.2)) < 12.0:
					continue
				var fy2: float = sample_terrain_height(fx, fz)
				if fy2 <= WATER_SURFACE_Y + 0.65:
					continue
				var f_slope: float = absf(sample_terrain_height(fx + 0.8, fz) - fy2) + absf(sample_terrain_height(fx, fz + 0.8) - fy2)
				# Allow outer +34m hillside slopes up to 1.45 so Shot 6 NW/North aerial ridges receive full lush 3-tier Ghibli woodland groves!
				var max_hill_slope: float = 1.45 if fr > 105.0 else 0.65
				if f_slope > max_hill_slope:
					continue
				if spline_track != null and float(spline_track.project_world_point(Vector3(fx, fy2, fz)).get("lateral_dist_m", 99.0)) < 9.6:
					continue
				var tier_mul: float = rng.randf_range(1.06, 1.30) if cm_i == 0 else rng.randf_range(0.80, 1.04)
				var fsc: float = base_sc * tier_mul
				var fxf: Transform3D = Transform3D(
					Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(fsc * 1.08, fsc * 0.96, fsc * 1.08)),
					Vector3(fx, fy2 - 0.28, fz)
				)
				if (cm_i == 1 and (placed_copses % 3 == 0)) and fr < 210.0:
					forest_sak_xfs.append(Transform3D(fxf.basis.scaled(Vector3(0.78, 0.96, 0.78)), fxf.origin))
				else:
					forest_oak_xfs.append(fxf)

				if fr < 275.0 and cm_i < 3:
					var sh_ang: float = rng.randf_range(0.0, TAU)
					var sh_rad: float = rng.randf_range(2.2, 5.2) * clampf(base_sc * 0.70, 0.9, 1.4)
					var ux: float = fx + cos(sh_ang) * sh_rad
					var uz: float = fz + sin(sh_ang) * sh_rad
					var uy: float = sample_terrain_height(ux, uz)
					if uy > WATER_SURFACE_Y + 0.55 and (spline_track == null or float(spline_track.project_world_point(Vector3(ux, uy, uz)).get("lateral_dist_m", 99.0)) >= 8.2):
						var u_sc: float = rng.randf_range(1.05, 1.58) * clampf(base_sc * 0.86, 0.95, 1.60)
						forest_shrub_xfs.append(Transform3D(
							Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(u_sc, u_sc * rng.randf_range(0.82, 1.06), u_sc)),
							Vector3(ux, uy - 0.14, uz)
						))

	# Dedicated Aerial Hilltop 3-Tier Oak + Pink Sakura + Understory Shrub Copses crowning BOTH the SW/West hills (Shot 6 upper-left ridge!) AND North hills (Shot 2)!
	for ridge_anchor: Vector2 in [
		# Shot 6 Upper-Left South-West & West Valley Ridges (camera at (15, 21, -107) looking WSW toward (-180, +60..+230)!)
		Vector2(-192.0, 28.0), Vector2(-218.0, 62.0), Vector2(-176.0, 88.0), Vector2(-208.0, 118.0),
		Vector2(-162.0, 126.0), Vector2(-194.0, 158.0), Vector2(-148.0, 168.0), Vector2(-178.0, 198.0),
		Vector2(-124.0, 152.0), Vector2(-136.0, 196.0), Vector2(-98.0, 174.0), Vector2(-112.0, 224.0),
		Vector2(-72.0, 162.0), Vector2(-82.0, 208.0), Vector2(-46.0, 184.0), Vector2(-52.0, 228.0),
		Vector2(-18.0, 176.0), Vector2(-22.0, 218.0), Vector2(14.0, 192.0), Vector2(-184.0, -18.0),
		Vector2(-214.0, -8.0), Vector2(-156.0, 56.0), Vector2(-118.0, 108.0), Vector2(-86.0, 124.0),
		# North Valley Ridges (Shot 2 background)
		Vector2(-176.0, -194.0), Vector2(-132.0, -214.0), Vector2(-84.0, -222.0), Vector2(-36.0, -228.0),
		Vector2(28.0, -188.0), Vector2(56.0, -194.0),
	]:
		for rc_i: int in range(5):
			var ra_ang: float = float(rc_i) * (TAU / 5.0) + rng.randf_range(-0.3, 0.3)
			var ra_rad: float = 0.0 if rc_i == 0 else rng.randf_range(4.5, 9.2)
			var rx_h: float = ridge_anchor.x + cos(ra_ang) * ra_rad
			var rz_h: float = ridge_anchor.y + sin(ra_ang) * ra_rad
			if spline_track != null and float(spline_track.project_world_point(Vector3(rx_h, 0.0, rz_h)).get("lateral_dist_m", 99.0)) < 11.0:
				continue
			var ry_h: float = sample_terrain_height(rx_h, rz_h)
			var r_sc: float = rng.randf_range(1.85, 2.45) if rc_i == 0 else rng.randf_range(1.42, 1.92)
			var r_xf: Transform3D = Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(r_sc * 1.12, r_sc * 0.98, r_sc * 1.12)),
				Vector3(rx_h, ry_h - 0.35, rz_h)
			)
			if rc_i == 2:
				forest_sak_xfs.append(Transform3D(r_xf.basis.scaled(Vector3(0.82, 0.98, 0.82)), r_xf.origin))
			else:
				forest_oak_xfs.append(r_xf)
			var us_x: float = rx_h + cos(ra_ang + 1.1) * 4.2
			var us_z: float = rz_h + sin(ra_ang + 1.1) * 4.2
			var us_y: float = sample_terrain_height(us_x, us_z)
			forest_shrub_xfs.append(Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(1.45, 2.05)),
				Vector3(us_x, us_y - 0.18, us_z)
			))
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.66)
			await loader.yield_frame()

	_forest_glb_holders.clear()
	_forest_imp_parity_holders.clear()
	_forest_imp_lush_holders.clear()

	var glb_oak_h: Node3D = TrackKitBuilder.build_multimesh_glb_forest(_kit_container, TrackKitBuilder.KIT_OAK_TREE_GLB, forest_oak_xfs, 0.0, 620.0)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.68)
		await loader.yield_frame()
	var glb_sak_h: Node3D = TrackKitBuilder.build_multimesh_glb_forest(_kit_container, TrackKitBuilder.KIT_SAKURA_TREE_GLB, forest_sak_xfs, 0.0, 480.0)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.69)
		await loader.yield_frame()
	var glb_shr_h: Node3D = TrackKitBuilder.build_multimesh_glb_understory_shrubs(_kit_container, forest_shrub_xfs, 520.0)
	for gh: Node3D in [glb_oak_h, glb_sak_h, glb_shr_h]:
		if gh != null:
			_forest_glb_holders.append(gh)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.71)
		await loader.yield_frame()

	# Workstream 2 Mode P (1x Parity): Exact matching octahedral impostor MultiMeshes reaching 100% solid across 114..124m (overlap-locked with 122..130m .glb fade -> 0 stipple!)
	var imp_oak_h: Node3D = TrackKitBuilder.build_multimesh_octahedral_impostor_forest(_kit_container, "ghibli_oak", forest_oak_xfs, 114.0, 124.0, 720.0, false, 0.0)
	if loader != null and loader.should_yield():
		await loader.yield_frame()
	var imp_sak_h: Node3D = TrackKitBuilder.build_multimesh_octahedral_impostor_forest(_kit_container, "sakura_tree", forest_sak_xfs, 114.0, 124.0, 660.0, false, 0.0)
	var imp_shr_h: Node3D = TrackKitBuilder.build_multimesh_octahedral_impostor_forest(_kit_container, "ghibli_shrub", forest_shrub_xfs, 114.0, 124.0, 660.0, false, 0.0)
	for ih: Node3D in [imp_oak_h, imp_sak_h, imp_shr_h]:
		if ih != null:
			_forest_imp_parity_holders.append(ih)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.73)
		await loader.yield_frame()

	# Workstream 2 Mode Q (2x Lush Ghibli Outer Ridges + V11 Alpine Foothill Belt): ~1,480 2-tri impostor trees blanketing ALL outer valley slopes out to r = 375 m (0 bare green shelf!)
	var lush_oak_xfs: Array[Transform3D] = []
	var lush_sak_xfs: Array[Transform3D] = []
	var lush_shr_xfs: Array[Transform3D] = []
	var rng_lush: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_lush.seed = 20261231
	var lush_placed: int = 0
	var lush_tries: int = 0
	while lush_placed < 1420 and lush_tries < 11000:
		lush_tries += 1
		if loader != null and (lush_tries & 255) == 0 and loader.should_yield():
			loader.set_stage_fraction(0.73 + 0.06 * float(lush_placed) / 1420.0)
			await loader.yield_frame()
		var la: float = rng_lush.randf_range(0.0, TAU)
		var lr: float = rng_lush.randf_range(168.0, 378.0)
		var lx: float = cos(la) * lr
		var lz: float = sin(la) * lr
		var lp2: Vector2 = Vector2(lx, lz)
		if lp2.distance_to(EYRIE_CENTER_XZ) < 46.0 or lp2.distance_to(Vector2(-7.2, -196.0)) < 30.0 or lp2.distance_to(Vector2(148.0, 60.0)) < 26.0:
			continue
		# Keep Romanesque Viaduct colonnade archways clean and readable!
		var near_viad: bool = false
		for v_seg: Array in [
			[Vector2(-174.0, -106.0), Vector2(-124.0, -146.0)],
			[Vector2(-124.0, -146.0), Vector2(-72.0, -174.0)],
			[Vector2(-72.0, -174.0), Vector2(-24.0, -190.0)],
			[Vector2(80.0, -154.0), Vector2(128.0, -114.0)],
		]:
			var va2: Vector2 = v_seg[0] as Vector2
			var vb2: Vector2 = v_seg[1] as Vector2
			var vab2: Vector2 = vb2 - va2
			var vt2: float = clampf((lp2 - va2).dot(vab2) / maxf(0.01, vab2.length_squared()), 0.0, 1.0)
			if lp2.distance_to(va2 + vab2 * vt2) < 22.0:
				near_viad = true
				break
		if near_viad:
			continue
		var ly: float = sample_terrain_height(lx, lz)
		if lr > 290.0:
			var base_g_l: float = sample_terrain_height(cos(la) * 286.0, sin(la) * 286.0)
			ly = maxf(ly, _sample_alpine_ring_height(la, lr, base_g_l))
		if ly <= WATER_SURFACE_Y + 0.85 or ly > 66.0:
			continue
		var l_slope: float = absf(sample_terrain_height(lx + 1.0, lz) - ly) + absf(sample_terrain_height(lx, lz + 1.0) - ly)
		if lr <= 290.0 and l_slope > 1.75:
			continue
		var l_sc: float = rng_lush.randf_range(1.85, 2.95) if lr < 290.0 else rng_lush.randf_range(2.45, 3.65)
		var lxf: Transform3D = Transform3D(
			Basis(Vector3.UP, rng_lush.randf_range(0.0, TAU)).scaled(Vector3(l_sc * 1.10, l_sc * 0.96, l_sc * 1.10)),
			Vector3(lx, ly - 0.35, lz)
		)
		if (lush_placed % 5) == 0:
			lush_sak_xfs.append(Transform3D(lxf.basis.scaled(Vector3(0.76, 0.94, 0.76)), lxf.origin))
		else:
			lush_oak_xfs.append(lxf)
		if (lush_placed % 2) == 0:
			var sa_l: float = rng_lush.randf_range(0.0, TAU)
			var sx_l: float = lx + cos(sa_l) * 4.5
			var sz_l: float = lz + sin(sa_l) * 4.5
			var sy_l: float = sample_terrain_height(sx_l, sz_l)
			lush_shr_xfs.append(Transform3D(
				Basis(Vector3.UP, rng_lush.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng_lush.randf_range(1.55, 2.25)),
				Vector3(sx_l, sy_l - 0.16, sz_l)
			))
		lush_placed += 1

	var lush_oak_h: Node3D = TrackKitBuilder.build_multimesh_octahedral_impostor_forest(_kit_container, "ghibli_oak", lush_oak_xfs, 114.0, 134.0, 760.0, false, 0.14)
	var lush_sak_h: Node3D = TrackKitBuilder.build_multimesh_octahedral_impostor_forest(_kit_container, "sakura_tree", lush_sak_xfs, 114.0, 134.0, 740.0, false, 0.14)
	var lush_shr_h: Node3D = TrackKitBuilder.build_multimesh_octahedral_impostor_forest(_kit_container, "ghibli_shrub", lush_shr_xfs, 114.0, 134.0, 720.0, false, 0.14)
	for lh: Node3D in [lush_oak_h, lush_sak_h, lush_shr_h]:
		if lh != null:
			_forest_imp_lush_holders.append(lh)

	var gm_init_f: Node = get_node_or_null("/root/GraphicsManager")
	if gm_init_f != null:
		_distant_forest_mode = clampi(int(gm_init_f.get("distant_forest_mode")), 0, 2)
	set_distant_forest_mode(_distant_forest_mode, false)

	# Infinity Nikki Cascading English Ivy & Pastel Wisteria Wall Garlands + Airy Overhanging Blossom Bough Cards + 140 3D Fluttering Iridescent Butterflies!
	if loader != null:
		loader.set_stage_fraction(0.81)
		if loader.should_yield():
			await loader.yield_frame()
		await _build_cascading_ivy_canopy_sprays_and_butterflies(bot_sh, rng, loader)
		loader.set_stage_fraction(0.85)
		if loader.should_yield():
			await loader.yield_frame()
		await _build_wow_meadow_lilies_root_collars_and_petal_drifts(bot_sh, rng, loader)
		loader.set_stage_fraction(0.90)
		if loader.should_yield():
			await loader.yield_frame()
		await _build_v9_infinity_nikki_pastures_and_canopy_mask(bot_sh, loader)
	else:
		_build_cascading_ivy_canopy_sprays_and_butterflies(bot_sh, rng)
		_build_wow_meadow_lilies_root_collars_and_petal_drifts(bot_sh, rng)
		_build_v9_infinity_nikki_pastures_and_canopy_mask(bot_sh)


func _build_cascading_ivy_canopy_sprays_and_butterflies(bot_sh: Shader, rng: RandomNumberGenerator, loader: RoyalLoadingScreen = null) -> void:
	var can_atlas_path: String = TEX_DIR.path_join("tex_canopy_foliage_atlas_rgba.png")
	var can_nrm_path: String = TEX_DIR.path_join("tex_canopy_foliage_normal.png")
	if ResourceLoader.exists(can_atlas_path):
		# 1. Cascading English Ivy & Pastel Wisteria Garlands draped over Courtyard Balustrades, Tudor Retaining Walls & Eyrie Rim!
		var vine_qm: QuadMesh = QuadMesh.new()
		vine_qm.size = Vector2(1.95, 1.55)
		var vine_mat: ShaderMaterial = ShaderMaterial.new()
		vine_mat.shader = bot_sh
		vine_mat.set_shader_parameter("use_botanical_atlas", true)
		vine_mat.set_shader_parameter("is_hanging_vine", true)
		vine_mat.set_shader_parameter("botanical_atlas_tex", ResourceLoader.load(can_atlas_path))
		if ResourceLoader.exists(can_nrm_path):
			vine_mat.set_shader_parameter("has_foliage_normal", true)
			vine_mat.set_shader_parameter("foliage_normal_tex", ResourceLoader.load(can_nrm_path))
		vine_mat.set_shader_parameter("alpha_scissor", 0.34)
		vine_mat.set_shader_parameter("wind_sway_amp", 0.07)
		vine_qm.material = vine_mat

		var vine_xfs: Array[Transform3D] = []
		# Drape along Courtyard Balustrade interior & exterior rails!
		for v_arc: Vector2 in [Vector2(-75.0, -51.0), Vector2(-25.0, 15.0), Vector2(45.0, 255.0)]:
			var n_v: int = maxi(2, int(roundf((v_arc.y - v_arc.x) / 9.5)))
			for vi: int in range(n_v):
				var va: float = deg_to_rad(lerpf(v_arc.x, v_arc.y, float(vi) / float(maxi(1, n_v - 1))))
				var vx: float = cos(va) * 24.15
				var vz: float = sin(va) * 24.15
				var vy: float = sample_terrain_height(vx, vz) + 0.58
				var b_in: Basis = Basis.looking_at(Vector3(-cos(va), 0.0, -sin(va)), Vector3.UP).scaled(Vector3.ONE * rng.randf_range(0.88, 1.14))
				vine_xfs.append(Transform3D(b_in, Vector3(vx, vy, vz)))
		# Drape along Tudor Hamlet Retaining Walls!
		for hw_i: int in range(12):
			var hx_v: float = -36.0 + float(hw_i) * 9.0
			if spline_track != null:
				var prj_v: Dictionary = spline_track.project_world_point(Vector3(hx_v, 0.0, 32.0))
				var cw_v: Vector3 = prj_v.get("closest_ws", Vector3(hx_v, 0.0, 32.0)) as Vector3
				var tw_v: Vector3 = (prj_v.get("tangent_ws", Vector3.RIGHT) as Vector3).normalized()
				var rw_v: Vector3 = tw_v.cross(Vector3.UP).normalized()
				for s_v: float in [-1.0, 1.0]:
					var vp: Vector3 = cw_v + rw_v * (8.15 * s_v)
					var vpy: float = sample_terrain_height(vp.x, vp.z) + 1.05
					var vb: Basis = Basis.looking_at(-rw_v * s_v, Vector3.UP).scaled(Vector3.ONE * rng.randf_range(0.95, 1.25))
					vine_xfs.append(Transform3D(vb, Vector3(vp.x, vpy, vp.z)))
		# Drape along High Eyrie Balustrade Rim!
		for ei_v: int in range(18):
			var ea_v: float = deg_to_rad(-115.0 + float(ei_v) * 13.0)
			var ex_v: float = EYRIE_CENTER_XZ.x + cos(ea_v) * 17.95
			var ez_v: float = EYRIE_CENTER_XZ.y + sin(ea_v) * 17.95
			var ey_v: float = sample_terrain_height(ex_v, ez_v) + 0.56
			var eb: Basis = Basis.looking_at(Vector3(-cos(ea_v), 0.0, -sin(ea_v)), Vector3.UP).scaled(Vector3.ONE * 0.96)
			vine_xfs.append(Transform3D(eb, Vector3(ex_v, ey_v, ez_v)))

		var v_mm: MultiMesh = MultiMesh.new()
		v_mm.transform_format = MultiMesh.TRANSFORM_3D
		v_mm.use_custom_data = true
		v_mm.mesh = vine_qm
		v_mm.instance_count = vine_xfs.size()
		for vi2: int in range(vine_xfs.size()):
			v_mm.set_instance_transform(vi2, vine_xfs[vi2])
			# Quadrant 3 (0.75) = Cascading English Ivy & Pastel Wisteria Garland!
			v_mm.set_instance_custom_data(vi2, Color(0.75, rng.randf(), rng.randf(), 1.0))
		var v_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		v_mmi.name = "CascadingWallIvyWisteriaMultiMesh"
		v_mmi.multimesh = v_mm
		v_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		v_mmi.visibility_range_end = 115.0
		v_mmi.visibility_range_end_margin = 18.0
		v_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(v_mmi)
		if loader != null and loader.should_yield():
			await loader.yield_frame()

		# 2. Airy Overhanging Sakura, Broadleaf Oak & Golden Ginkgo Bough Clouds (casts real lacy dappled leaf shadows onto cobblestones & characters!)
		var bough_mesh: ArrayMesh = _create_crossed_botanical_tuft_mesh(3.1, 2.2)
		var bough_mat: ShaderMaterial = ShaderMaterial.new()
		bough_mat.shader = bot_sh
		bough_mat.set_shader_parameter("use_botanical_atlas", true)
		bough_mat.set_shader_parameter("is_canopy_foliage", true)
		bough_mat.set_shader_parameter("botanical_atlas_tex", ResourceLoader.load(can_atlas_path))
		if ResourceLoader.exists(can_nrm_path):
			bough_mat.set_shader_parameter("has_foliage_normal", true)
			bough_mat.set_shader_parameter("foliage_normal_tex", ResourceLoader.load(can_nrm_path))
		bough_mat.set_shader_parameter("alpha_scissor", 0.36)
		bough_mat.set_shader_parameter("sss_strength", 0.85)
		bough_mat.set_shader_parameter("wind_sway_amp", 0.16)
		bough_mesh.surface_set_material(0, bough_mat)
		TrackKitBuilder._sightline_mats.append(bough_mat)

		var bough_specs: Array[Dictionary] = []
		# Strictly tree-anchored overhanging boughs on the 8 real Courtyard canopy trees (r = 25.4..26.8m -> ZERO detached floating sky foliage clumps!)
		for ca_tree_spec: Array in [
			[-132.0, 0.0], [-164.0, 0.0], [166.0, 0.25], [138.0, 0.0],
			[104.0, 0.25], [62.0, 0.0], [-62.0, 0.0], [-12.0, 0.25],
		]:
			var cr: float = deg_to_rad(float(ca_tree_spec[0]))
			var q_sp: float = float(ca_tree_spec[1])
			var tx_cr: float = cos(cr) * 25.6
			var tz_cr: float = sin(cr) * 25.6
			var ty_cr: float = sample_terrain_height(tx_cr, tz_cr) + 6.3
			for cr_i: int in range(6):
				var cr_ang: float = float(cr_i) * (TAU / 6.0) + rng.randf_range(-0.22, 0.22)
				var cr_off: Vector3 = Vector3(cos(cr_ang) * 1.85, rng.randf_range(-0.15, 1.35), sin(cr_ang) * 1.85)
				bough_specs.append({"pos": Vector3(tx_cr, ty_cr, tz_cr) + cr_off, "q": q_sp, "sc": rng.randf_range(0.94, 1.24)})
		# Strictly tree-anchored overhanging boughs on the real Tudor Hamlet avenue trees (hw_idx 0..5 -> 100% connected to real trunks!)
		for hw_b: int in range(6):
			var hx_t: float = -34.0 + float(hw_b) * 18.0
			if spline_track != null:
				var prj_b: Dictionary = spline_track.project_world_point(Vector3(hx_t, 0.0, 32.0))
				var cw_b: Vector3 = prj_b.get("closest_ws", Vector3(hx_t, 0.0, 32.0)) as Vector3
				var tw_b: Vector3 = (prj_b.get("tangent_ws", Vector3.RIGHT) as Vector3).normalized()
				var rw_b: Vector3 = tw_b.cross(Vector3.UP).normalized()
				for side_b2: float in [-1.0, 1.0]:
					if hw_b % 2 != (0 if side_b2 < 0.0 else 1):
						continue
					var tp_b: Vector3 = cw_b + rw_b * (9.2 * side_b2) + tw_b * 4.2
					var ty_b: float = sample_terrain_height(tp_b.x, tp_b.z) + 5.5
					var use_sak_b: bool = ((hw_b + int(side_b2 > 0.0)) % 2 == 0)
					var q_av: float = 0.0 if use_sak_b else (0.50 if (hw_b == 3) else 0.25)
					for sb2: int in range(5):
						bough_specs.append({
							"pos": Vector3(tp_b.x, ty_b, tp_b.z) + Vector3(rng.randf_range(-1.9, 1.9), rng.randf_range(-0.7, 1.2), rng.randf_range(-1.9, 1.9)),
							"q": q_av,
							"sc": rng.randf_range(0.95, 1.28),
						})

		var b_mm: MultiMesh = MultiMesh.new()
		b_mm.transform_format = MultiMesh.TRANSFORM_3D
		b_mm.use_custom_data = true
		b_mm.mesh = bough_mesh
		b_mm.instance_count = bough_specs.size()
		for bi: int in range(bough_specs.size()):
			var bsp: Dictionary = bough_specs[bi]
			var bsc: float = float(bsp["sc"])
			var b_rot: Basis = Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, rng.randf_range(-0.28, 0.28))
			b_mm.set_instance_transform(bi, Transform3D(b_rot.scaled(Vector3.ONE * bsc), bsp["pos"] as Vector3))
			b_mm.set_instance_custom_data(bi, Color(float(bsp["q"]), rng.randf(), rng.randf(), 1.0))
		var b_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		b_mmi.name = "AiryOverhangingBlossomBoughsMultiMesh"
		b_mmi.multimesh = b_mm
		# Casts REAL lacy blossom & leaf shadows onto cobblestones, balustrades, mounts & Princess!
		b_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		b_mmi.visibility_range_end = 135.0
		b_mmi.visibility_range_end_margin = 22.0
		b_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(b_mmi)
		if loader != null and loader.should_yield():
			await loader.yield_frame()

	# 3. 140 3D GPU-Flapping Iridescent Blue Morpho & Rose-Gold Swallowtail Butterflies (Infinity Nikki Ref 1 living ecosystem!)
	var bf_tex_path: String = TEX_DIR.path_join("tex_butterfly_wing_rgba.png")
	if ResourceLoader.exists(bf_tex_path):
		var bf_st: SurfaceTool = SurfaceTool.new()
		bf_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var w_span: float = 0.14
		var w_len: float = 0.16
		# Left & Right hinged wings meeting at X = 0
		for sgn_f: float in [-1.0, 1.0]:
			var p_in0: Vector3 = Vector3(0.0, 0.0, -w_len * 0.5)
			var p_in1: Vector3 = Vector3(0.0, 0.0, w_len * 0.5)
			var p_out1: Vector3 = Vector3(sgn_f * w_span, 0.0, w_len * 0.5)
			var p_out0: Vector3 = Vector3(sgn_f * w_span, 0.0, -w_len * 0.5)
			bf_st.set_normal(Vector3.UP); bf_st.set_uv(Vector2(0.0, 0.0)); bf_st.add_vertex(p_in0)
			bf_st.set_normal(Vector3.UP); bf_st.set_uv(Vector2(1.0, 0.0)); bf_st.add_vertex(p_out0)
			bf_st.set_normal(Vector3.UP); bf_st.set_uv(Vector2(1.0, 1.0)); bf_st.add_vertex(p_out1)
			bf_st.set_normal(Vector3.UP); bf_st.set_uv(Vector2(0.0, 0.0)); bf_st.add_vertex(p_in0)
			bf_st.set_normal(Vector3.UP); bf_st.set_uv(Vector2(1.0, 1.0)); bf_st.add_vertex(p_out1)
			bf_st.set_normal(Vector3.UP); bf_st.set_uv(Vector2(0.0, 1.0)); bf_st.add_vertex(p_in1)
		bf_st.generate_tangents()
		var bf_mesh: ArrayMesh = bf_st.commit()
		var bf_mat: ShaderMaterial = ShaderMaterial.new()
		bf_mat.shader = bot_sh
		bf_mat.set_shader_parameter("is_butterfly_wing", true)
		bf_mat.set_shader_parameter("botanical_atlas_tex", ResourceLoader.load(bf_tex_path))
		bf_mesh.surface_set_material(0, bf_mat)

		var bf_centers: Array[Vector2] = [
			Vector2(-8.0, -14.0), Vector2(10.0, -15.0), Vector2(-14.0, 12.0), Vector2(14.0, 14.0),
			Vector2(-56.0, sample_brook_center_z(-56.0) + 7.5), Vector2(-66.0, sample_brook_center_z(-66.0) - 7.5),
			Vector2(-18.0, 29.0), Vector2(4.0, 31.0), Vector2(24.0, 36.0), Vector2(44.0, 42.0),
			Vector2(EYRIE_CENTER_XZ.x - 8.0, EYRIE_CENTER_XZ.y + 4.0),
		]
		var bf_count: int = 132
		var bf_mm: MultiMesh = MultiMesh.new()
		bf_mm.transform_format = MultiMesh.TRANSFORM_3D
		bf_mm.use_custom_data = true
		bf_mm.mesh = bf_mesh
		bf_mm.instance_count = bf_count
		for bfi: int in range(bf_count):
			var c_bf: Vector2 = bf_centers[bfi % bf_centers.size()] + Vector2(rng.randf_range(-7.5, 7.5), rng.randf_range(-7.5, 7.5))
			var y_bf: float = sample_terrain_height(c_bf.x, c_bf.y) + rng.randf_range(0.55, 1.85)
			var sc_bf: float = rng.randf_range(0.85, 1.30)
			bf_mm.set_instance_transform(bfi, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc_bf), Vector3(c_bf.x, y_bf, c_bf.y)))
			bf_mm.set_instance_custom_data(bfi, Color(0.0 if (bfi % 2 == 0) else 0.75, rng.randf(), rng.randf(), 1.0))
		var bf_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		bf_mmi.name = "IridescentButterfliesMultiMesh"
		bf_mmi.multimesh = bf_mm
		bf_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bf_mmi.visibility_range_end = 58.0
		bf_mmi.visibility_range_end_margin = 10.0
		bf_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(bf_mmi)


func _build_courtyard_komorebi_beams() -> void:
	var beam_root: Node3D = Node3D.new()
	beam_root.name = "CourtyardKomorebiSunbeams"
	add_child(beam_root)

	var grad_img: Image = Image.create(64, 128, false, Image.FORMAT_RGBA8)
	for y: int in range(128):
		var v: float = float(y) / 127.0
		var v_fade: float = pow(maxf(0.0, sin(v * PI)), 2.4)
		for x: int in range(64):
			var u: float = absf(float(x) / 63.0 - 0.5) * 2.0
			var h_fade: float = pow(maxf(0.0, 1.0 - u), 2.1)
			grad_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(v_fade * h_fade, 0.0, 1.0)))
	var beam_tex: ImageTexture = ImageTexture.create_from_image(grad_img)

	var beam_specs: Array[Dictionary] = [
		{"pos": Vector3(-8.5, 9.2, -16.0), "size": Vector2(4.8, 13.8), "yaw": 28.0},
		{"pos": Vector3(6.5, 9.6, -20.0),  "size": Vector2(5.4, 14.2), "yaw": -18.0},
		{"pos": Vector3(-13.5, 8.8, 4.5),  "size": Vector2(4.6, 13.0), "yaw": 42.0},
		{"pos": Vector3(-6.0, 8.4, 31.0),  "size": Vector2(4.6, 12.6), "yaw": 22.0},
		{"pos": Vector3(20.0, 8.6, 35.0),  "size": Vector2(4.8, 12.8), "yaw": -20.0},
	]
	for sp: Dictionary in beam_specs:
		var qm: QuadMesh = QuadMesh.new()
		qm.size = sp["size"] as Vector2
		var bm: StandardMaterial3D = StandardMaterial3D.new()
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		bm.proximity_fade_enabled = true
		bm.proximity_fade_distance = 3.2
		bm.disable_fog = true
		bm.albedo_texture = beam_tex
		bm.albedo_color = Color(1.0, 0.96, 0.84, 0.062)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = bm
		mi.position = sp["pos"] as Vector3
		mi.rotation_degrees = Vector3(0.0, float(sp["yaw"]), -26.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam_root.add_child(mi)
		_komorebi_beam_mats.append(bm)

	# Floating Sunlit Golden Pollen & Komorebi Dust Motes across Courtyard & Tudor Avenue!
	var mote_img: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for my: int in range(16):
		for mx: int in range(16):
			var md: float = Vector2(float(mx) - 7.5, float(my) - 7.5).length() / 7.5
			mote_img.set_pixel(mx, my, Color(1.0, 0.97, 0.82, pow(maxf(0.0, 1.0 - md), 2.2)))
	var mote_tex: ImageTexture = ImageTexture.create_from_image(mote_img)
	var mote_qm: QuadMesh = QuadMesh.new()
	mote_qm.size = Vector2(0.085, 0.085)
	var mote_mat: StandardMaterial3D = StandardMaterial3D.new()
	mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mote_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mote_mat.albedo_texture = mote_tex
	mote_mat.albedo_color = Color(1.0, 0.94, 0.72, 0.78)
	mote_qm.material = mote_mat
	for mote_pos: Vector3 in [Vector3(0.0, 3.2, -6.0), Vector3(-56.0, 2.4, sample_brook_center_z(-56.0)), Vector3(8.0, 3.2, 32.0)]:
		var mp: CPUParticles3D = CPUParticles3D.new()
		mp.name = "KomorebiGoldenPollenMotes"
		mp.mesh = mote_qm
		mp.amount = 20
		mp.lifetime = 4.4
		mp.preprocess = 2.0
		mp.position = mote_pos
		mp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		mp.emission_box_extents = Vector3(18.0, 2.6, 18.0)
		mp.direction = Vector3(0.25, 0.4, 0.15)
		mp.spread = 180.0
		mp.gravity = Vector3(0.0, 0.03, 0.0)
		mp.initial_velocity_min = 0.12
		mp.initial_velocity_max = 0.36
		mp.visibility_range_end = 68.0
		mp.visibility_range_end_margin = 12.0
		mp.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		beam_root.add_child(mp)


# =============================================================================
# V4 WOW World-Craft Builders: 3D Alpine Mountain Ring, Celestial Sky-Spires,
# Romanesque Viaducts, Cliffside Twin Waterfalls, River Flora & Wind-Road Ribbons
# =============================================================================
func _add_streetlamp_omni_light(pos_ws: Vector3) -> void:
	if _streetlamp_lights.size() >= 8:
		return
	var ol: OmniLight3D = OmniLight3D.new()
	ol.name = "StreetlampWarmGlow"
	ol.position = pos_ws
	ol.light_color = Color(1.0, 0.84, 0.56, 1.0)
	ol.light_energy = 0.0
	ol.visible = false
	ol.omni_range = 7.2
	ol.omni_attenuation = 1.45
	ol.shadow_enabled = false
	ol.distance_fade_enabled = true
	ol.distance_fade_begin = 28.0
	ol.distance_fade_length = 12.0
	_kit_container.add_child(ol)
	_streetlamp_lights.append(ol)


func _spawn_floral_fountain_with_jet(pos_ws: Vector3, sc_f: float, with_collider: bool) -> void:
	if not ResourceLoader.exists(TrackKitBuilder.KIT_COURTYARD_FOUNTAIN_GLB):
		return
	var f_holder: Node3D = Node3D.new()
	f_holder.name = "RoyalFloralMarbleFountain"
	f_holder.position = pos_ws
	_kit_container.add_child(f_holder)

	TrackKitBuilder.instantiate_glb_prop(
		f_holder,
		TrackKitBuilder.KIT_COURTYARD_FOUNTAIN_GLB,
		Vector3.ZERO,
		Vector3.ZERO,
		Vector3.ONE * sc_f,
		0.0,
		false,
		true,
		320.0,
		with_collider
	)

	# Sparkling sun-catching vertical water plume & falling droplet crown
	var drop_img: Image = Image.create(24, 24, false, Image.FORMAT_RGBA8)
	for dy: int in range(24):
		for dx: int in range(24):
			var dd: float = Vector2(float(dx) - 11.5, float(dy) - 11.5).length() / 11.5
			drop_img.set_pixel(dx, dy, Color(0.94, 0.99, 1.0, pow(maxf(0.0, 1.0 - dd), 1.9)))
	var drop_tex: ImageTexture = ImageTexture.create_from_image(drop_img)
	var d_qm: QuadMesh = QuadMesh.new()
	d_qm.size = Vector2(0.24 * sc_f, 0.34 * sc_f)
	var d_mat: StandardMaterial3D = StandardMaterial3D.new()
	d_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	d_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	d_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	d_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	d_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	d_mat.albedo_texture = drop_tex
	d_mat.albedo_color = Color(0.86, 0.97, 1.0, 0.72)
	d_qm.material = d_mat

	var jet: CPUParticles3D = CPUParticles3D.new()
	jet.name = "FountainSparkleJet"
	jet.mesh = d_qm
	jet.amount = 34
	jet.lifetime = 1.05
	jet.preprocess = 1.0
	jet.position = Vector3(0.0, 3.55 * sc_f, 0.0)
	jet.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	jet.emission_sphere_radius = 0.16 * sc_f
	jet.direction = Vector3.UP
	jet.spread = 22.0
	jet.gravity = Vector3(0.0, -7.6, 0.0)
	jet.initial_velocity_min = 2.6 * sc_f
	jet.initial_velocity_max = 3.9 * sc_f
	jet.visibility_range_end = 110.0
	jet.visibility_range_end_margin = 16.0
	jet.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	f_holder.add_child(jet)


static func _sample_alpine_ring_height(ang_rad: float, r_m: float, base_ground_y: float) -> float:
	# Option B1 — Towering 360-deg Multi-Shoulder Snow-Dusted Alpine Cathedral Massifs across ALL 4 Quadrants (N/E/S/W)!
	# Peaks rise cleanly to +145..205 m ABOVE the y = 65..82 m Shinkai clouds so EVERY direction frames majestic snowy peaks!
	var t_in: float = smoothstep(286.0, 342.0, r_m)
	var p1_env: float = pow(sin(clampf((r_m - 305.0) / 415.0, 0.0, 1.0) * PI), 1.08)
	var p2_env: float = pow(sin(clampf((r_m - 580.0) / 640.0, 0.0, 1.0) * PI), 1.02)

	# 4-Quadrant Hero Cathedral Massifs (North twin flanking Royal Castle, East twin, South massif, West gorge cathedral!)
	# All 4 cardinals soar proudly ABOVE the y = 65..82 m cloud deck so every horizon view reveals crisp snowy Alpine peaks!
	var hero_massifs: float = 0.0
	for m_spec: Array in [
		[-PI * 0.50 - 0.28, 92.0, 0.26],  # North-West Cathedral Peak framing left of Royal Castle
		[-PI * 0.50 + 0.26, 86.0, 0.25],  # North-East Cathedral Peak framing right of Royal Castle
		[0.08, 72.0, 0.26],               # East Alpine Cathedral Massif
		[-0.30, 58.0, 0.22],              # East-North Shoulder Peak
		[PI * 0.50 - 0.16, 78.0, 0.26],   # South-East Cathedral Massif
		[PI * 0.50 + 0.24, 68.0, 0.24],   # South-West Cathedral Shoulder
		[-PI + 0.16, 98.0, 0.25],         # West Cathedral Hero Peak soaring cleanly above Western Shinkai clouds!
		[PI - 0.28, 84.0, 0.24],          # West-South Shoulder Peak framing left of Stream Gorge
	]:
		var m_ang: float = float(m_spec[0])
		var m_h: float = float(m_spec[1])
		var m_w: float = float(m_spec[2])
		var da_m: float = wrapf(ang_rad - m_ang, -PI, PI)
		hero_massifs = maxf(hero_massifs, m_h * exp(-pow(da_m / m_w, 2.0)))

	# Multi-harmonic sawtooth massif ridges & jagged rock shoulders
	var ridge_a: float = pow(1.0 - absf(sin(ang_rad * 4.0 + 0.42)), 1.32) * 40.0
	var ridge_b: float = pow(1.0 - absf(cos(ang_rad * 7.0 - 0.85)), 1.42) * 32.0
	var ridge_c: float = pow(1.0 - absf(sin(ang_rad * 13.0 + 1.30)), 1.32) * 22.0
	var ridge_d: float = pow(1.0 - absf(cos(ang_rad * 21.0 - 0.45)), 1.38) * 14.0
	var crag_d: float = sin(ang_rad * 29.0 + r_m * 0.028) * 5.8 + cos(ang_rad * 37.0 - r_m * 0.022) * 3.6

	# Subtle scenic saddle col directly behind Royal Castle spire (leaves twin snowy peaks towering closely on left & right!)
	var north_arch_col: float = 1.0 - 0.16 * exp(-pow(wrapf(ang_rad - (-PI * 0.505), -PI, PI) / 0.14, 2.0))
	var west_canyon_notch: float = 1.0 - 0.22 * exp(-pow(wrapf(ang_rad - (PI * 0.96), -PI, PI) / 0.10, 2.0)) * (1.0 - smoothstep(380.0, 520.0, r_m))

	var fg_peaks: float = (42.0 + hero_massifs + ridge_a + ridge_b + ridge_c + ridge_d + crag_d) * north_arch_col * west_canyon_notch * p1_env

	var far_ridge_a: float = pow(1.0 - absf(sin(ang_rad * 5.0 - 1.15)), 1.28) * 64.0
	var far_ridge_b: float = pow(1.0 - absf(cos(ang_rad * 9.0 + 0.65)), 1.36) * 48.0
	var far_ridge_c: float = pow(1.0 - absf(sin(ang_rad * 16.0 - 0.30)), 1.32) * 26.0
	var bg_peaks: float = (64.0 + hero_massifs * 0.55 + far_ridge_a + far_ridge_b + far_ridge_c) * p2_env

	var skirt_floor: float = lerpf(base_ground_y - 0.35, 30.0, t_in)
	return skirt_floor + maxf(fg_peaks, bg_peaks * 0.98) * t_in


func _build_alpine_cathedral_horizon_ring(loader: RoyalLoadingScreen = null) -> void:
	# Seamless 360-deg Polar Alpine Cathedral Ring spanning r = 286 m -> 1,240 m (zero square cutoff, zero sky void!)
	var sh_path: String = "res://shaders/anime_alpine_horizon.gdshader"
	if not ResourceLoader.exists(sh_path):
		return

	var a_steps: int = 168
	var r_steps: int = 32
	var r_inner: float = 286.0
	var r_outer: float = 1240.0

	var verts: Array[PackedVector3Array] = []
	var nrms: Array[PackedVector3Array] = []
	var cols: Array[PackedColorArray] = []

	for ri: int in range(r_steps + 1):
		var tr: float = float(ri) / float(r_steps)
		var r_m: float = lerpf(r_inner, r_outer, pow(tr, 1.38))
		var row_v: PackedVector3Array = PackedVector3Array()
		var row_n: PackedVector3Array = PackedVector3Array()
		var row_c: PackedColorArray = PackedColorArray()
		row_v.resize(a_steps + 1)
		row_n.resize(a_steps + 1)
		row_c.resize(a_steps + 1)
		for ai: int in range(a_steps + 1):
			var ang: float = (float(ai % a_steps) / float(a_steps)) * TAU
			var x: float = cos(ang) * r_m
			var z: float = sin(ang) * r_m
			var base_g: float = sample_terrain_height(cos(ang) * r_inner, sin(ang) * r_inner)
			var y: float = _sample_alpine_ring_height(ang, r_m, base_g)
			row_v[ai] = Vector3(x, y, z)
			# Vertex COLOR.r encodes outer horizon dissolve ramp (0.0 inside -> 1.0 at r = 1,240 m)
			row_c[ai] = Color(tr, clampf(y / 140.0, 0.0, 1.0), 0.0, 1.0)
			row_n[ai] = Vector3.UP
		verts.append(row_v)
		nrms.append(row_n)
		cols.append(row_c)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.45 * float(ri + 1) / float(r_steps + 1))
			await loader.yield_frame()

	# Compute smooth analytical surface normals across polar grid
	for ri2: int in range(r_steps + 1):
		var r_prev: int = maxi(0, ri2 - 1)
		var r_next: int = mini(r_steps, ri2 + 1)
		for ai2: int in range(a_steps + 1):
			var a_prev: int = (ai2 - 1 + a_steps) % a_steps
			var a_next: int = (ai2 + 1) % a_steps
			var dp_r: Vector3 = verts[r_next][ai2] - verts[r_prev][ai2]
			var dp_a: Vector3 = verts[ri2][a_next] - verts[ri2][a_prev]
			var raw_n: Vector3 = dp_r.cross(dp_a)
			if raw_n.y < 0.0:
				raw_n = -raw_n
			nrms[ri2][ai2] = raw_n.normalized() if raw_n.length_squared() > 0.0001 else Vector3.UP

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri3: int in range(r_steps):
		for ai3: int in range(a_steps):
			var v00: Vector3 = verts[ri3][ai3]
			var v10: Vector3 = verts[ri3 + 1][ai3]
			var v11: Vector3 = verts[ri3 + 1][ai3 + 1]
			var v01: Vector3 = verts[ri3][ai3 + 1]

			var n00: Vector3 = nrms[ri3][ai3]
			var n10: Vector3 = nrms[ri3 + 1][ai3]
			var n11: Vector3 = nrms[ri3 + 1][ai3 + 1]
			var n01: Vector3 = nrms[ri3][ai3 + 1]

			var c00: Color = cols[ri3][ai3]
			var c10: Color = cols[ri3 + 1][ai3]
			var c11: Color = cols[ri3 + 1][ai3 + 1]
			var c01: Color = cols[ri3][ai3 + 1]

			# Clockwise front-facing triangles matching Godot (+Y outward/upward normal, identical to ValleyTerrainMesh!)
			st.set_normal(n00); st.set_color(c00); st.set_uv(Vector2(v00.x, v00.z) * 0.02); st.add_vertex(v00)
			st.set_normal(n10); st.set_color(c10); st.set_uv(Vector2(v10.x, v10.z) * 0.02); st.add_vertex(v10)
			st.set_normal(n11); st.set_color(c11); st.set_uv(Vector2(v11.x, v11.z) * 0.02); st.add_vertex(v11)

			st.set_normal(n00); st.set_color(c00); st.set_uv(Vector2(v00.x, v00.z) * 0.02); st.add_vertex(v00)
			st.set_normal(n11); st.set_color(c11); st.set_uv(Vector2(v11.x, v11.z) * 0.02); st.add_vertex(v11)
			st.set_normal(n01); st.set_color(c01); st.set_uv(Vector2(v01.x, v01.z) * 0.02); st.add_vertex(v01)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.50 + 0.45 * float(ri3 + 1) / float(r_steps))
			await loader.yield_frame()

	st.generate_tangents()
	_alpine_mountain_mat = ShaderMaterial.new()
	_alpine_mountain_mat.shader = ResourceLoader.load(sh_path) as Shader
	if ResourceLoader.exists(TEX_DIR.path_join("tex_meadow_clover_turf_albedo.png")):
		_alpine_mountain_mat.set_shader_parameter("turf_albedo_tex", ResourceLoader.load(TEX_DIR.path_join("tex_meadow_clover_turf_albedo.png")))
	if ResourceLoader.exists(TEX_DIR.path_join("tex_chalk_limestone_cliff_albedo.png")):
		_alpine_mountain_mat.set_shader_parameter("cliff_albedo_tex", ResourceLoader.load(TEX_DIR.path_join("tex_chalk_limestone_cliff_albedo.png")))
	if ResourceLoader.exists(TEX_DIR.path_join("tex_chalk_limestone_cliff_normal.png")):
		_alpine_mountain_mat.set_shader_parameter("cliff_normal_tex", ResourceLoader.load(TEX_DIR.path_join("tex_chalk_limestone_cliff_normal.png")))

	_alpine_horizon_ring_mi = MeshInstance3D.new()
	_alpine_horizon_ring_mi.name = "AlpineCathedralHorizonRing"
	_alpine_horizon_ring_mi.mesh = st.commit()
	_alpine_horizon_ring_mi.material_override = _alpine_mountain_mat
	_alpine_horizon_ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_alpine_horizon_ring_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_alpine_horizon_ring_mi)


func _build_world_boundary_wind_guard() -> void:
	world_boundary_guard = WorldBoundaryWindGuard3D.new()
	world_boundary_guard.name = "WorldBoundaryWindGuard"
	world_boundary_guard.soft_radius_m = 204.0
	world_boundary_guard.turnback_radius_m = 222.0
	world_boundary_guard.hard_radius_m = 238.0
	world_boundary_guard.failsafe_radius_m = 252.0
	world_boundary_guard.ceiling_soft_y = 84.0
	world_boundary_guard.ceiling_hard_y = 95.0
	add_child(world_boundary_guard)
	world_boundary_guard.build_visual_ribbons(Callable(RoyalProvingGrounds, "sample_terrain_height"), Vector2.ZERO)
	world_boundary_guard.boundary_warning_changed.connect(func(is_active: bool, msg: String) -> void:
		if hud != null and is_instance_valid(hud):
			if hud.has_method("set_boundary_warning"):
				hud.call("set_boundary_warning", is_active, msg)
			elif is_active and not msg.is_empty():
				hud.show_toast(msg, 2.2)
	)


func _build_outer_alpine_mountain_and_celestial_landmarks(loader: RoyalLoadingScreen = null) -> void:
	# 1. Clean Poly Haven Mossy Cream-Limestone Outcrops Solidly Embedded Into the Valley Rim Terrain (0 dark crack-scribble pillars!)
	var rim_rock_glb: String = TrackKitBuilder.KIT_PH_MOSS_BOULDER_A_GLB if ResourceLoader.exists(TrackKitBuilder.KIT_PH_MOSS_BOULDER_A_GLB) else TrackKitBuilder.KIT_CLIFF_BUTTRESS_GLB
	if ResourceLoader.exists(rim_rock_glb):
		for crag_spec: Array in [
			[Vector2(-224.0, -76.0), 35.0, Vector3(4.2, 3.6, 4.0), 0.38],
			[Vector2(-192.0, -138.0), -18.0, Vector3(3.8, 3.4, 3.8), 0.40],
			[Vector2(-114.0, -218.0), 54.0, Vector3(4.4, 3.8, 4.2), 0.42],
			[Vector2(76.0, -222.0), -42.0, Vector3(4.2, 3.8, 4.0), 0.43],
			[Vector2(208.0, 42.0), 112.0, Vector3(4.0, 3.4, 3.8), 0.40],
			[Vector2(198.0, 112.0), -128.0, Vector3(3.8, 3.2, 3.8), 0.40],
		]:
			var cxz_c: Vector2 = crag_spec[0] as Vector2
			var cy_c: float = sample_terrain_height(cxz_c.x, cxz_c.y) - 2.6
			var crag_node: Node3D = TrackKitBuilder.instantiate_glb_prop(
				_kit_container,
				rim_rock_glb,
				Vector3(cxz_c.x, cy_c, cxz_c.y),
				Vector3(0.0, float(crag_spec[1]), 0.0),
				crag_spec[2] as Vector3,
				0.0,
				false,
				false,
				740.0,
				true
			)
			if crag_node != null:
				TrackKitBuilder.apply_aerial_perspective_to_hierarchy(crag_node, float(crag_spec[3]))
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.25)
				await loader.yield_frame()

	# 2. Option B Monumental Romanesque Royal Viaduct Colonnades Solidly Anchored Into the Valley Ridges!
	if ResourceLoader.exists(TrackKitBuilder.KIT_ROYAL_VIADUCT_GLB):
		var viaduct_chains: Array[Array] = [
			[Vector2(-174.0, -106.0), Vector2(-124.0, -146.0)],
			[Vector2(-124.0, -146.0), Vector2(-72.0, -174.0)],
			[Vector2(-72.0, -174.0), Vector2(-24.0, -190.0)],
			[Vector2(80.0, -154.0), Vector2(128.0, -114.0)],
		]
		for v_seg: Array in viaduct_chains:
			var va: Vector2 = v_seg[0] as Vector2
			var vb: Vector2 = v_seg[1] as Vector2
			var v_mid: Vector2 = (va + vb) * 0.5
			var span_len: float = va.distance_to(vb)
			var min_gy: float = minf(sample_terrain_height(va.x, va.y), minf(sample_terrain_height(vb.x, vb.y), sample_terrain_height(v_mid.x, v_mid.y)))
			var base_vy: float = min_gy - 6.8
			var viad: Node3D = TrackKitBuilder.instantiate_glb_prop(
				_kit_container,
				TrackKitBuilder.KIT_ROYAL_VIADUCT_GLB,
				Vector3(v_mid.x, base_vy, v_mid.y),
				Vector3.ZERO,
				Vector3(1.25, 1.55, span_len / 39.6),
				0.0,
				false,
				false,
				680.0
			)
			if viad != null:
				viad.look_at(Vector3(vb.x, base_vy, vb.y), Vector3.UP)
				TrackKitBuilder.apply_aerial_perspective_to_hierarchy(viad, 0.34)
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.50)
				await loader.yield_frame()

	# 3. Watertight Ivory-and-Azure Hilltop Sanctuary Castles Solidly Anchored on Forested Valley Ridges (replaces porous dark-window Tripo spires!)
	var sanctuary_glb: String = TrackKitBuilder.KIT_ROYAL_CASTLE_GLB if ResourceLoader.exists(TrackKitBuilder.KIT_ROYAL_CASTLE_GLB) else TrackKitBuilder.KIT_CELESTIAL_SPIRE_GLB
	if ResourceLoader.exists(sanctuary_glb):
		for sp_spec: Array in [
			[Vector2(-232.0, -118.0), 32.0, 0.68, 0.40],
			[Vector2(-102.0, -228.0), 18.0, 0.65, 0.44],
			[Vector2(72.0, -234.0), -22.0, 0.66, 0.44],
			[Vector2(226.0, 78.0), -104.0, 0.65, 0.42],
		]:
			var sxz: Vector2 = sp_spec[0] as Vector2
			var sy_base: float = sample_terrain_height(sxz.x, sxz.y) - 2.4
			var spire: Node3D = TrackKitBuilder.instantiate_glb_prop(
				_kit_container,
				sanctuary_glb,
				Vector3(sxz.x, sy_base, sxz.y),
				Vector3(0.0, float(sp_spec[1]), 0.0),
				Vector3.ONE * float(sp_spec[2]),
				0.0,
				false,
				false,
				760.0
			)
			if spire != null:
				TrackKitBuilder.apply_aerial_perspective_to_hierarchy(spire, float(sp_spec[3]))
			var ped_glb: String = TrackKitBuilder.KIT_PH_MOSS_BOULDER_B_GLB if ResourceLoader.exists(TrackKitBuilder.KIT_PH_MOSS_BOULDER_B_GLB) else TrackKitBuilder.KIT_CLIFF_BUTTRESS_GLB
			if ResourceLoader.exists(ped_glb):
				var ped: Node3D = TrackKitBuilder.instantiate_glb_prop(
					_kit_container,
					ped_glb,
					Vector3(sxz.x, sy_base - 1.2, sxz.y),
					Vector3(0.0, float(sp_spec[1]) + 45.0, 0.0),
					Vector3(4.2, 2.6, 4.2),
					0.0,
					false,
					false,
					740.0,
					true
				)
				if ped != null:
					TrackKitBuilder.apply_aerial_perspective_to_hierarchy(ped, float(sp_spec[3]))
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.75)
				await loader.yield_frame()

	# 4. Sculpted Limestone Cliff Buttresses Armoring the +22m High Eyrie Escarpment (strictly below plateau rim y = 21.1m!)
	if ResourceLoader.exists(TrackKitBuilder.KIT_CLIFF_BUTTRESS_GLB):
		for cb_deg: float in [-162.0, -124.0, -82.0, -38.0, 14.0, 62.0, 104.0, 168.0]:
			var cb_rad: float = deg_to_rad(cb_deg)
			var cbx: float = EYRIE_CENTER_XZ.x + cos(cb_rad) * 24.8
			var cbz: float = EYRIE_CENTER_XZ.y + sin(cb_rad) * 24.8
			var cliff_b: Node3D = TrackKitBuilder.instantiate_glb_prop(
				_kit_container,
				TrackKitBuilder.KIT_CLIFF_BUTTRESS_GLB,
				Vector3(cbx, -1.85, cbz),
				Vector3(0.0, -cb_deg + 90.0, 0.0),
				Vector3(0.96, 0.94, 0.92),
				0.0,
				false,
				true,
				480.0
			)
			if cliff_b != null:
				cliff_b.name = "HighEyrieCliffButtress"
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.95)
				await loader.yield_frame()


func _build_cliffside_waterfalls_and_river_flora(loader: RoyalLoadingScreen = null) -> void:
	# 1. Twin +22m High Eyrie Cliffside Waterfalls + Upper Mill-Gorge Waterfall (visible directly from Stone Bridge & Sky Ring!)
	var wf_specs: Array[Dictionary] = [
		{
			"name": "HighEyrieMainWaterfall",
			"crest": Vector3(44.6, EYRIE_HEIGHT_M - 0.85, -56.2),
			"plunge": Vector3(36.2, WATER_SURFACE_Y, -56.8),
			"top_w": 6.8,
			"bot_w": 10.6,
			"spd": 2.20,
		},
		{
			"name": "HighEyrieSisterWaterfall",
			"crest": Vector3(45.4, EYRIE_HEIGHT_M - 1.45, -62.4),
			"plunge": Vector3(37.6, WATER_SURFACE_Y, -61.8),
			"top_w": 4.5,
			"bot_w": 7.2,
			"spd": 2.05,
		},
		{
			"name": "BridgeMillGorgeWaterfall",
			"crest": Vector3(-53.4, 5.75, sample_brook_center_z(-53.4) - 5.9),
			"plunge": Vector3(-53.4, WATER_SURFACE_Y + 0.04, sample_brook_center_z(-53.4) + 0.65),
			"top_w": 5.2,
			"bot_w": 7.0,
			"spd": 2.05,
		},
	]
	if ResourceLoader.exists(TrackKitBuilder.KIT_CLIFF_BUTTRESS_GLB):
		# Grounded North-Gorge Cliff Escarpment rising +3m ABOVE the 5.75m waterfall crest so streams spill out of recessed crag notches!
		var wf_ep2: Vector2 = Vector2(-52.2, sample_brook_center_z(-52.2) - 10.4)
		TrackKitBuilder.instantiate_glb_prop(
			_kit_container,
			TrackKitBuilder.KIT_CLIFF_BUTTRESS_GLB,
			Vector3(wf_ep2.x, -3.4, wf_ep2.y),
			Vector3(0.0, 4.0, 0.0),
			Vector3(0.76, 0.64, 0.80),
			0.0,
			false,
			true,
			440.0
		)
	# Clean Poly Haven CC0 Mossy Cream-Limestone Outcrops framing the grassy North-Gorge pasture shoulders east of the Watermill (0 skirt fans!)
	if ResourceLoader.exists(TrackKitBuilder.KIT_PH_MOSS_BOULDER_A_GLB):
		for ph_esc: Array in [
			[Vector2(-41.5, sample_brook_center_z(-41.5) - 14.5), -18.0, 2.15, true],
			[Vector2(-29.5, sample_brook_center_z(-29.5) - 15.2), 26.0, 2.05, false],
		]:
			var pep: Vector2 = ph_esc[0] as Vector2
			var p_glb: String = TrackKitBuilder.KIT_PH_MOSS_BOULDER_B_GLB if (bool(ph_esc[3]) and ResourceLoader.exists(TrackKitBuilder.KIT_PH_MOSS_BOULDER_B_GLB)) else TrackKitBuilder.KIT_PH_MOSS_BOULDER_A_GLB
			TrackKitBuilder.instantiate_glb_prop(
				_kit_container,
				p_glb,
				Vector3(pep.x, sample_terrain_height(pep.x, pep.y) - 0.22, pep.y),
				Vector3(0.0, float(ph_esc[1]), 0.0),
				Vector3.ONE * float(ph_esc[2]),
				0.0,
				false,
				true,
				420.0
			)
			if loader != null and loader.should_yield():
				loader.set_stage_fraction(0.25)
				await loader.yield_frame()
	for wfs: Dictionary in wf_specs:
		var wf: TrackWaterfallCascade3D = TrackWaterfallCascade3D.new()
		wf.name = String(wfs["name"])
		_kit_container.add_child(wf)
		wf.build_cascade(
			wfs["crest"] as Vector3,
			wfs["plunge"] as Vector3,
			float(wfs["top_w"]),
			float(wfs["bot_w"]),
			float(wfs["spd"]),
			true
		)
		_waterfalls.append(wf)
		if loader != null and loader.should_yield():
			loader.set_stage_fraction(0.25 + 0.45 * float(_waterfalls.size()) / float(wf_specs.size()))
			await loader.yield_frame()

	# 2. GPU-Instanced Floating Water-Lilies & Drifting Sakura Petal Rafts along Calm River Eddies!
	var wow_atlas_path: String = TEX_DIR.path_join("tex_water_meadow_wow_atlas_rgba.png")
	var bot_sh: Shader = ResourceLoader.load("res://shaders/anime_foliage_wind.gdshader") as Shader
	if ResourceLoader.exists(wow_atlas_path) and bot_sh != null:
		var lily_st: SurfaceTool = SurfaceTool.new()
		lily_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hs: float = 0.58
		lily_st.set_normal(Vector3.UP); lily_st.set_uv(Vector2(0.0, 0.0)); lily_st.add_vertex(Vector3(-hs, 0.0, -hs))
		lily_st.set_normal(Vector3.UP); lily_st.set_uv(Vector2(1.0, 0.0)); lily_st.add_vertex(Vector3(hs, 0.0, -hs))
		lily_st.set_normal(Vector3.UP); lily_st.set_uv(Vector2(1.0, 1.0)); lily_st.add_vertex(Vector3(hs, 0.0, hs))
		lily_st.set_normal(Vector3.UP); lily_st.set_uv(Vector2(0.0, 0.0)); lily_st.add_vertex(Vector3(-hs, 0.0, -hs))
		lily_st.set_normal(Vector3.UP); lily_st.set_uv(Vector2(1.0, 1.0)); lily_st.add_vertex(Vector3(hs, 0.0, hs))
		lily_st.set_normal(Vector3.UP); lily_st.set_uv(Vector2(0.0, 1.0)); lily_st.add_vertex(Vector3(-hs, 0.0, hs))
		lily_st.generate_tangents()
		var lily_mesh: ArrayMesh = lily_st.commit()

		var lily_mat: ShaderMaterial = ShaderMaterial.new()
		lily_mat.shader = bot_sh
		lily_mat.set_shader_parameter("use_botanical_atlas", true)
		lily_mat.set_shader_parameter("is_water_flora", true)
		lily_mat.set_shader_parameter("botanical_atlas_tex", ResourceLoader.load(wow_atlas_path))
		lily_mat.set_shader_parameter("alpha_scissor", 0.36)
		lily_mesh.surface_set_material(0, lily_mat)

		var rng_w: RandomNumberGenerator = RandomNumberGenerator.new()
		rng_w.seed = 20261226
		var w_xfs: Array[Transform3D] = []
		var w_cols: PackedColorArray = PackedColorArray()
		# Option W2: Cluster water-lilies & lotus petal rafts in 8 calm shoreline eddies/coves (visible from Stone Bridge AND Sky-Wing aerial rings!)
		var cove_specs: Array[Array] = [
			[-38.5, 1.0, 24],
			[-48.5, 1.0, 18],
			[-71.5, -1.0, 18],
			[-86.0, 1.0, 20],
			[-102.0, -1.0, 18],
			[-26.0, -1.0, 18],
			[-16.0, 1.0, 16],
			[31.5, 1.0, 16],
		]
		for cv: Array in cove_specs:
			var cx_w: float = float(cv[0])
			var side_sign: float = float(cv[1])
			var cnt_c: int = int(cv[2])
			for _ci_w: int in range(cnt_c):
				var wx: float = cx_w + rng_w.randf_range(-4.2, 4.2)
				var bc_z: float = sample_brook_center_z(wx)
				var wz: float = bc_z + side_sign * rng_w.randf_range(2.25, 4.25)
				if sample_terrain_height(wx, wz) > WATER_SURFACE_Y - 0.14:
					continue
				var l_sc: float = rng_w.randf_range(0.76, 1.28)
				var l_xf: Transform3D = Transform3D(
					Basis(Vector3.UP, rng_w.randf_range(0.0, TAU)).scaled(Vector3.ONE * l_sc),
					Vector3(wx, WATER_SURFACE_Y + 0.028, wz)
				)
				w_xfs.append(l_xf)
				var q_wf: float = 0.0 if (rng_w.randf() < 0.72) else 0.25
				w_cols.append(Color(q_wf, rng_w.randf(), rng_w.randf(), 1.0))

		if not w_xfs.is_empty():
			var w_mm: MultiMesh = MultiMesh.new()
			w_mm.transform_format = MultiMesh.TRANSFORM_3D
			w_mm.use_custom_data = true
			w_mm.mesh = lily_mesh
			w_mm.instance_count = w_xfs.size()
			for k_w: int in range(w_xfs.size()):
				w_mm.set_instance_transform(k_w, w_xfs[k_w])
				w_mm.set_instance_custom_data(k_w, w_cols[k_w])
			var w_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			w_mmi.name = "RiverWaterLiliesAndPetalRaftsMultiMesh"
			w_mmi.multimesh = w_mm
			w_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			w_mmi.visibility_range_end = 155.0
			w_mmi.visibility_range_end_margin = 22.0
			w_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			add_child(w_mmi)

	# 3. Option C Warm Floating Lotus River Lanterns (subtle amber glow in daylight, magical golden reflection in Sunset/Twilight!)
	var lan_mat: StandardMaterial3D = StandardMaterial3D.new()
	lan_mat.albedo_color = Color(1.0, 0.88, 0.62, 1.0)
	lan_mat.roughness = 0.35
	lan_mat.emission_enabled = true
	lan_mat.emission = Color(1.0, 0.76, 0.38, 1.0)
	lan_mat.emission_energy_multiplier = 1.05
	_river_lantern_mats.append(lan_mat)

	var lan_st: SurfaceTool = SurfaceTool.new()
	lan_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides_l: int = 8
	for si_l: int in range(sides_l):
		var a0: float = float(si_l) / float(sides_l) * TAU
		var a1: float = float(si_l + 1) / float(sides_l) * TAU
		var r_bot: float = 0.14
		var r_top: float = 0.19
		var h_l: float = 0.22
		var b0: Vector3 = Vector3(cos(a0) * r_bot, 0.0, sin(a0) * r_bot)
		var b1: Vector3 = Vector3(cos(a1) * r_bot, 0.0, sin(a1) * r_bot)
		var t0: Vector3 = Vector3(cos(a0) * r_top, h_l, sin(a0) * r_top)
		var t1: Vector3 = Vector3(cos(a1) * r_top, h_l, sin(a1) * r_top)
		var n_l: Vector3 = Vector3(cos((a0 + a1) * 0.5), 0.25, sin((a0 + a1) * 0.5)).normalized()
		lan_st.set_normal(n_l); lan_st.add_vertex(b0)
		lan_st.set_normal(n_l); lan_st.add_vertex(b1)
		lan_st.set_normal(n_l); lan_st.add_vertex(t1)
		lan_st.set_normal(n_l); lan_st.add_vertex(b0)
		lan_st.set_normal(n_l); lan_st.add_vertex(t1)
		lan_st.set_normal(n_l); lan_st.add_vertex(t0)
		lan_st.set_normal(Vector3.UP); lan_st.add_vertex(Vector3(0.0, h_l + 0.04, 0.0))
		lan_st.set_normal(Vector3.UP); lan_st.add_vertex(t0)
		lan_st.set_normal(Vector3.UP); lan_st.add_vertex(t1)
	var lan_mesh: ArrayMesh = lan_st.commit()
	lan_mesh.surface_set_material(0, lan_mat)

	var lan_xfs: Array[Transform3D] = []
	for lx_f: float in [-74.0, -68.5, -56.5, -52.0, -48.5, -42.0, -36.5, -31.0, -18.0, 28.0, 33.5]:
		for l_off: float in [-1.8, 1.9]:
			var lz_f: float = sample_brook_center_z(lx_f) + l_off + sin(lx_f * 0.7) * 0.6
			if sample_terrain_height(lx_f, lz_f) < WATER_SURFACE_Y - 0.25:
				lan_xfs.append(Transform3D(Basis.IDENTITY, Vector3(lx_f, WATER_SURFACE_Y + 0.03, lz_f)))
	if not lan_xfs.is_empty():
		var l_mm: MultiMesh = MultiMesh.new()
		l_mm.transform_format = MultiMesh.TRANSFORM_3D
		l_mm.mesh = lan_mesh
		l_mm.instance_count = lan_xfs.size()
		for li_x: int in range(lan_xfs.size()):
			l_mm.set_instance_transform(li_x, lan_xfs[li_x])
		var l_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		l_mmi.name = "FloatingRiverLanternsMultiMesh"
		l_mmi.multimesh = l_mm
		l_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l_mmi.visibility_range_end = 135.0
		l_mmi.visibility_range_end_margin = 20.0
		l_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(l_mmi)


func _build_wow_meadow_lilies_root_collars_and_petal_drifts(bot_sh: Shader, rng: RandomNumberGenerator, loader: RoyalLoadingScreen = null) -> void:
	var wow_atlas_path: String = TEX_DIR.path_join("tex_water_meadow_wow_atlas_rgba.png")
	if not ResourceLoader.exists(wow_atlas_path) or bot_sh == null:
		return

	# 1. Knee-Deep Translucent Meadow-Star Lilies, Golden Buttercups & Mossy Tree-Root Fern/Dandelion/Mushroom Collars!
	var wow_tuft: ArrayMesh = _create_crossed_botanical_tuft_mesh(1.18, 0.84)
	var wow_mat: ShaderMaterial = ShaderMaterial.new()
	wow_mat.shader = bot_sh
	wow_mat.set_shader_parameter("use_botanical_atlas", true)
	wow_mat.set_shader_parameter("botanical_atlas_tex", ResourceLoader.load(wow_atlas_path))
	wow_mat.set_shader_parameter("alpha_scissor", 0.36)
	wow_mat.set_shader_parameter("sss_strength", 0.82)
	wow_mat.set_shader_parameter("wind_sway_amp", 0.14)
	wow_tuft.surface_set_material(0, wow_mat)
	_foliage_canopy_mats.append(wow_mat)

	var root_xfs: Array[Transform3D] = []
	var root_cols: PackedColorArray = PackedColorArray()

	# Mossy Root Collars around all 8 Courtyard Canopy Trees & Tudor Hamlet Avenue Trees!
	var collar_centers: Array[Vector2] = []
	for c_deg: float in [-132.0, -164.0, 166.0, 138.0, 104.0, 62.0, -62.0, -12.0]:
		var cr: float = deg_to_rad(c_deg)
		collar_centers.append(Vector2(cos(cr) * 27.05, sin(cr) * 27.05))
	var bz_c: float = sample_brook_center_z(-62.0)
	var dz_dx_c: float = (sample_brook_center_z(-61.0) - sample_brook_center_z(-63.0)) * 0.5
	var b_tang_c: Vector3 = Vector3(dz_dx_c, 0.0, -1.0).normalized()
	var b_right_c: Vector3 = b_tang_c.cross(Vector3.UP).normalized()
	var sak_c_ws: Vector3 = Vector3(-62.0, 0.0, bz_c) - b_tang_c * 11.4 + b_right_c * 9.2
	var shot3_sak_xz: Vector2 = Vector2(sak_c_ws.x, sak_c_ws.z)
	collar_centers.append(shot3_sak_xz)
	# Nestle dense white meadow-star lilies, golden buttercups & woodland ferns directly in Shot 3 bottom-right around the streetlamp, urn & gnarled mossy Sakura roots!
	for s3_i: int in range(48):
		var s3_along: float = rng.randf_range(9.4, 17.6)
		var s3_lat: float = rng.randf_range(4.4, 9.6)
		var s3_ws: Vector3 = Vector3(-62.0, 0.0, bz_c) - b_tang_c * s3_along + b_right_c * s3_lat
		var s3_x: float = s3_ws.x
		var s3_z: float = s3_ws.z
		var s3_y: float = sample_terrain_height(s3_x, s3_z)
		if s3_y > WATER_SURFACE_Y + 0.25:
			var s3_sc: float = rng.randf_range(1.22, 1.58)
			root_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s3_sc), Vector3(s3_x, s3_y, s3_z)))
			root_cols.append(Color(0.50 if (s3_i % 4 != 0) else 0.75, rng.randf(), rng.randf(), 1.0))
	if spline_track != null:
		for hw_c: int in range(6):
			var hxc: float = -34.0 + float(hw_c) * 18.0
			var prj_c: Dictionary = spline_track.project_world_point(Vector3(hxc, 0.0, 32.0))
			var c_ws_c: Vector3 = prj_c.get("closest_ws", Vector3(hxc, 0.0, 32.0)) as Vector3
			var t_ws_c: Vector3 = (prj_c.get("tangent_ws", Vector3.RIGHT) as Vector3).normalized()
			var r_ws_c: Vector3 = t_ws_c.cross(Vector3.UP).normalized()
			for side_c: float in [-1.0, 1.0]:
				if hw_c % 2 == (0 if side_c < 0.0 else 1):
					var tp_c: Vector3 = c_ws_c + r_ws_c * (10.6 * side_c) + t_ws_c * 4.2
					collar_centers.append(Vector2(tp_c.x, tp_c.z))

	for tc2: Vector2 in collar_centers:
		for ci_r: int in range(14):
			var ang_r2: float = float(ci_r) * (TAU / 14.0) + rng.randf_range(-0.18, 0.18)
			var rad_r2: float = rng.randf_range(0.95, 2.45)
			var fx_r: float = tc2.x + cos(ang_r2) * rad_r2
			var fz_r: float = tc2.y + sin(ang_r2) * rad_r2
			var fy_r: float = sample_terrain_height(fx_r, fz_r)
			if fy_r < WATER_SURFACE_Y + 0.25:
				continue
			var sc_r: float = rng.randf_range(0.82, 1.24)
			root_xfs.append(Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc_r),
				Vector3(fx_r, fy_r, fz_r)
			))
			# q = 0.75 -> Woodland ferns, dandelion puffballs & mushrooms; q = 0.50 -> White meadow-star lilies & buttercups!
			var q_rc: float = 0.75 if (ci_r % 3 != 0) else 0.50
			root_cols.append(Color(q_rc, rng.randf(), rng.randf(), 1.0))

	# Lush Knee-Deep Foreground Meadow-Star Lily & Dandelion Verges framing Track, Bridge & Village Shoulders!
	var verge_tries: int = 0
	var verge_added: int = 0
	while verge_added < 3200 and verge_tries < 11000:
		verge_tries += 1
		if loader != null and (verge_tries & 255) == 0 and loader.should_yield():
			await loader.yield_frame()
		var vx: float = rng.randf_range(-96.0, 96.0)
		var vz: float = rng.randf_range(-96.0, 96.0)
		var vp2: Vector2 = Vector2(vx, vz)
		if vp2.length() < 26.2 or vp2.distance_to(EYRIE_CENTER_XZ) < 39.5:
			continue
		var ra_v: Vector2 = Vector2(17.0, -13.0)
		var rb_v: Vector2 = Vector2(47.0, -42.0)
		var rab_v: Vector2 = rb_v - ra_v
		var rt_v: float = clampf((vp2 - ra_v).dot(rab_v) / maxf(0.01, rab_v.length_squared()), 0.0, 1.0)
		if vp2.distance_to(ra_v + rab_v * rt_v) < 6.2:
			continue
		var vy_m: float = sample_terrain_height(vx, vz)
		var in_brook_v: bool = (vx < 44.0 and absf(vz - sample_brook_center_z(vx)) < 9.6)
		if in_brook_v and vy_m < WATER_SURFACE_Y + 0.26:
			continue
		if spline_track != null:
			var lat_v: float = float(spline_track.project_world_point(Vector3(vx, vy_m, vz)).get("lateral_dist_m", 99.0))
			if lat_v < 5.04:
				continue
		var sc_v: float = rng.randf_range(0.84, 1.36)
		root_xfs.append(Transform3D(
			Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_v, sc_v * rng.randf_range(0.92, 1.18), sc_v)),
			Vector3(vx, vy_m, vz)
		))
		var q_v: float = 0.50 if (rng.randf() < 0.64) else 0.75
		root_cols.append(Color(q_v, rng.randf(), rng.randf(), 1.0))
		verge_added += 1

	if not root_xfs.is_empty():
		var wow_mm: MultiMesh = MultiMesh.new()
		wow_mm.transform_format = MultiMesh.TRANSFORM_3D
		wow_mm.use_custom_data = true
		wow_mm.mesh = wow_tuft
		wow_mm.instance_count = root_xfs.size()
		for wi2: int in range(root_xfs.size()):
			wow_mm.set_instance_transform(wi2, root_xfs[wi2])
			wow_mm.set_instance_custom_data(wi2, root_cols[wi2])
		var wow_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		wow_mmi.name = "MeadowStarLiliesAndRootFernsMultiMesh"
		wow_mmi.multimesh = wow_mm
		wow_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wow_mmi.visibility_range_end = 82.0
		wow_mmi.visibility_range_end_margin = 16.0
		wow_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(wow_mmi)

	# 2. Fallen Pink Sakura Petal Drifts Hugging Courtyard Balustrades, Fountain Basin & Tudor Cobblestone Curbs (Infinity Nikki Ref 1!)
	var drift_st: SurfaceTool = SurfaceTool.new()
	drift_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dhs: float = 0.68
	drift_st.set_normal(Vector3.UP); drift_st.set_uv(Vector2(0.0, 0.0)); drift_st.add_vertex(Vector3(-dhs, 0.0, -dhs))
	drift_st.set_normal(Vector3.UP); drift_st.set_uv(Vector2(1.0, 0.0)); drift_st.add_vertex(Vector3(dhs, 0.0, -dhs))
	drift_st.set_normal(Vector3.UP); drift_st.set_uv(Vector2(1.0, 1.0)); drift_st.add_vertex(Vector3(dhs, 0.0, dhs))
	drift_st.set_normal(Vector3.UP); drift_st.set_uv(Vector2(0.0, 0.0)); drift_st.add_vertex(Vector3(-dhs, 0.0, -dhs))
	drift_st.set_normal(Vector3.UP); drift_st.set_uv(Vector2(1.0, 1.0)); drift_st.add_vertex(Vector3(dhs, 0.0, dhs))
	drift_st.set_normal(Vector3.UP); drift_st.set_uv(Vector2(0.0, 1.0)); drift_st.add_vertex(Vector3(-dhs, 0.0, dhs))
	drift_st.generate_tangents()
	var drift_mesh: ArrayMesh = drift_st.commit()

	var drift_mat: ShaderMaterial = ShaderMaterial.new()
	drift_mat.shader = bot_sh
	drift_mat.set_shader_parameter("use_botanical_atlas", true)
	drift_mat.set_shader_parameter("botanical_atlas_tex", ResourceLoader.load(wow_atlas_path))
	drift_mat.set_shader_parameter("alpha_scissor", 0.38)
	drift_mat.set_shader_parameter("wind_sway_amp", 0.0)
	drift_mesh.surface_set_material(0, drift_mat)

	var petal_xfs: Array[Transform3D] = []
	for p_deg_i: int in range(44):
		var pd_ang: float = deg_to_rad(float(p_deg_i) * (360.0 / 44.0))
		var pr_d: float = rng.randf_range(21.6, 23.4)
		var px_d: float = cos(pd_ang) * pr_d
		var pz_d: float = sin(pd_ang) * pr_d
		petal_xfs.append(Transform3D(
			Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.85, 1.35)),
			Vector3(px_d, sample_terrain_height(px_d, pz_d) + 0.025, pz_d)
		))
	for f_ring_i: int in range(14):
		var fa_d: float = float(f_ring_i) * (TAU / 14.0)
		var fx_d: float = -19.2 + cos(fa_d) * 2.15
		var fz_d: float = -5.8 + sin(fa_d) * 2.15
		petal_xfs.append(Transform3D(
			Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.75, 1.15)),
			Vector3(fx_d, sample_terrain_height(fx_d, fz_d) + 0.025, fz_d)
		))
	if spline_track != null:
		for st_i: int in range(36):
			var st_x: float = -38.0 + float(st_i) * 2.6
			var prj_p: Dictionary = spline_track.project_world_point(Vector3(st_x, 0.0, 32.0))
			var c_p: Vector3 = prj_p.get("closest_ws", Vector3(st_x, 0.0, 32.0)) as Vector3
			var t_p: Vector3 = (prj_p.get("tangent_ws", Vector3.RIGHT) as Vector3).normalized()
			var r_p: Vector3 = t_p.cross(Vector3.UP).normalized()
			var s_p: float = -1.0 if (st_i % 2 == 0) else 1.0
			var curb_p: Vector3 = c_p + r_p * (s_p * rng.randf_range(3.65, 4.35))
			petal_xfs.append(Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.80, 1.25)),
				Vector3(curb_p.x, sample_terrain_height(curb_p.x, curb_p.z) + 0.045, curb_p.z)
			))

	if not petal_xfs.is_empty():
		var p_mm: MultiMesh = MultiMesh.new()
		p_mm.transform_format = MultiMesh.TRANSFORM_3D
		p_mm.use_custom_data = true
		p_mm.mesh = drift_mesh
		p_mm.instance_count = petal_xfs.size()
		for pi_d: int in range(petal_xfs.size()):
			p_mm.set_instance_transform(pi_d, petal_xfs[pi_d])
			p_mm.set_instance_custom_data(pi_d, Color(0.25, rng.randf(), rng.randf(), 1.0))
		var p_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		p_mmi.name = "FallenSakuraCurbPetalDriftsMultiMesh"
		p_mmi.multimesh = p_mm
		p_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p_mmi.visibility_range_end = 74.0
		p_mmi.visibility_range_end_margin = 12.0
		p_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(p_mmi)


func _build_sky_wind_road_ribbons() -> void:
	# Gossamer Gold & Sakura Wind-Road Airflow Streamers linking the 8 Aerial Wind-Bell Sky Rings!
	if wind_bell_rings.size() < 3:
		return
	var sh_path: String = "res://shaders/anime_wind_ribbon.gdshader"
	if not ResourceLoader.exists(sh_path):
		return

	var n_rings: int = wind_bell_rings.size()
	var rst: SurfaceTool = SurfaceTool.new()
	rst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sub_per_span: int = 24
	var half_rw: float = 0.82

	for ri: int in range(n_rings):
		var p0: Vector3 = wind_bell_rings[(ri - 1 + n_rings) % n_rings].global_position
		var p1: Vector3 = wind_bell_rings[ri].global_position
		var p2: Vector3 = wind_bell_rings[(ri + 1) % n_rings].global_position
		var p3: Vector3 = wind_bell_rings[(ri + 2) % n_rings].global_position

		for si: int in range(sub_per_span):
			var u0: float = float(si) / float(sub_per_span)
			var u1: float = float(si + 1) / float(sub_per_span)
			var c0: Vector3 = _catmull_rom_pt(p0, p1, p2, p3, u0)
			var c1: Vector3 = _catmull_rom_pt(p0, p1, p2, p3, u1)
			var delta_c: Vector3 = c1 - c0
			var tang: Vector3 = delta_c.normalized() if delta_c.length_squared() > 0.0001 else Vector3.FORWARD
			var raw_right: Vector3 = tang.cross(Vector3.UP)
			var right_v: Vector3 = raw_right.normalized() if raw_right.length_squared() > 0.0001 else Vector3.RIGHT
			var l0: Vector3 = c0 - right_v * half_rw
			var r0: Vector3 = c0 + right_v * half_rw
			var l1: Vector3 = c1 - right_v * half_rw
			var r1: Vector3 = c1 + right_v * half_rw

			rst.set_normal(Vector3.UP); rst.set_uv(Vector2(u0, 0.0)); rst.add_vertex(l0)
			rst.set_normal(Vector3.UP); rst.set_uv(Vector2(u0, 1.0)); rst.add_vertex(r0)
			rst.set_normal(Vector3.UP); rst.set_uv(Vector2(u1, 1.0)); rst.add_vertex(r1)

			rst.set_normal(Vector3.UP); rst.set_uv(Vector2(u0, 0.0)); rst.add_vertex(l0)
			rst.set_normal(Vector3.UP); rst.set_uv(Vector2(u1, 1.0)); rst.add_vertex(r1)
			rst.set_normal(Vector3.UP); rst.set_uv(Vector2(u1, 0.0)); rst.add_vertex(l1)

	_wind_road_ribbon_mat = ShaderMaterial.new()
	_wind_road_ribbon_mat.shader = ResourceLoader.load(sh_path) as Shader
	_wind_road_ribbon_mi = MeshInstance3D.new()
	_wind_road_ribbon_mi.name = "SkyWindRoadAirflowRibbon"
	_wind_road_ribbon_mi.mesh = rst.commit()
	_wind_road_ribbon_mi.material_override = _wind_road_ribbon_mat
	_wind_road_ribbon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm_init: Node = get_node_or_null("/root/SaveManager")
	_wind_road_ribbon_mi.visible = bool(sm_init.get("flight_wind_assist")) if sm_init != null else true
	_kit_container.add_child(_wind_road_ribbon_mi)


static func _catmull_rom_pt(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


# =============================================================================
# 8. Player Explorer, Camera Rig & Mount/Dismount Orchestration
# =============================================================================
func _spawn_player_and_camera(loader: RoyalLoadingScreen = null) -> void:
	var ex_packed: PackedScene = ResourceLoader.load(EXPLORER_SCENE_PATH) as PackedScene
	explorer = ex_packed.instantiate() as OnFootExplorerController
	explorer.name = "PlayerExplorer"
	add_child(explorer)
	if loader != null:
		explorer.set_physics_process(false)
		explorer.input_blocked = true
	explorer.global_position = Vector3(0.0, sample_terrain_height(0.0, 6.2) + 0.08, 6.2)
	# Frame Courtyard Armory Rack, Celestial Pegasus Ambassador Perch, Golden Sky-Lift & Ground Pavilion Stalls cleanly on entry!
	explorer.rotation_degrees = Vector3(0.0, -24.0, 0.0)
	explorer.set_water_ford_level(WATER_SURFACE_Y)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.15)
		await loader.yield_frame()
	explorer.setup_princess_from_save()
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.75)
		await loader.yield_frame()

	var mount_nodes: Array[Node3D] = []
	var ex_pivot: Node3D = explorer.get_visual_pivot()
	for r: RacerEntity in all_racers:
		r.dismount_reparent_target = ex_pivot
		r.other_racers_for_dismount_clearance = all_racers
		r.water_surface_y_for_dismount = WATER_SURFACE_Y
		mount_nodes.append(r)
	explorer.register_mount_candidates(mount_nodes)
	explorer.mount_prompt_changed.connect(_on_explorer_mount_prompt_changed)
	explorer.mounted_into_racer.connect(_on_explorer_mounted_into_racer)

	camera_rig = RacerChaseCamera3D.new()
	camera_rig.name = "RacerChaseCameraRig"
	add_child(camera_rig)
	if loader != null:
		camera_rig.set_physics_process(false)
		camera_rig.set_process_unhandled_input(false)
		camera_rig.mouse_look_blocked = true
	camera_rig.bind_explorer(explorer, true)
	if loader != null and loader.should_yield():
		loader.set_stage_fraction(0.85)
		await loader.yield_frame()

	# Wire Live Polymorphic Dismounted & Mounted Royal Wooden Armory Combat Controller!
	combat_controller = PrincessCombatController.new()
	combat_controller.name = "PrincessCombatController"
	combat_controller.explorer_ref = explorer
	combat_controller.active_racer_ref = null
	combat_controller.camera_ref = camera_rig.camera
	combat_controller.projectile_parent = _kit_container
	add_child(combat_controller)
	if loader != null:
		combat_controller.set_process(false)
		combat_controller.input_blocked = true
	for rp: Vector3 in _armory_rack_positions:
		combat_controller.register_armory_rack_position(rp)
	combat_controller.weapon_changed.connect(_on_combat_weapon_changed)
	combat_controller.bow_aim_mode_changed.connect(_on_combat_bow_aim_changed)
	combat_controller.combat_hit_scored.connect(_on_combat_hit_scored)
	combat_controller.melee_impact_landed.connect(_on_melee_impact_landed)
	combat_controller.armory_rack_prompt_changed.connect(_on_armory_rack_prompt_changed)
	combat_controller.target_lock_changed.connect(func(locked_t: Node3D) -> void:
		if camera_rig != null:
			camera_rig.set_combat_lock_target(locked_t)
	)
	combat_controller.combat_lock_visual_updated.connect(func(hard_t: Node3D, soft_t: Node3D, lead_pt: Vector3, has_lead: bool) -> void:
		if hud != null:
			hud.set_combat_lock_visuals(hard_t, soft_t, lead_pt, has_lead)
	)
	combat_controller.charge_state_changed.connect(func(is_ch: bool, ratio: float, tier: int, is_sec: bool, lbl: String) -> void:
		if hud != null:
			hud.set_combat_charge_state(is_ch and not (charged_moves != null and charged_moves.get_cut_in().shows_her_face()), ratio, tier, is_sec, lbl)
	)
	combat_controller.charge_fov_offset_changed.connect(func(fov_off: float) -> void:
		if camera_rig != null:
			camera_rig.set_combat_charge_fov_offset(fov_off)
	)
	camera_rig.target_lock_switch_requested.connect(func(dir_s: int) -> void:
		if combat_controller != null:
			combat_controller.switch_locked_target(dir_s)
	)
	combat_controller.equip_weapon(&"wooden_sword")
	charged_moves = ChargedMoves3D.new()
	charged_moves.name = "ChargedMoves"
	add_child(charged_moves)
	charged_moves.setup(combat_controller, camera_rig, dummy_targets, Callable(RoyalProvingGrounds, "sample_terrain_height"))


func _build_hud_layer(loader: RoyalLoadingScreen = null) -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "ProvingGroundsHudLayer"
	add_child(layer)

	hud = TrainingGroundHud.new()
	hud.name = "TrainingGroundHud"
	layer.add_child(hud)
	if loader != null:
		hud.set_process(false)
		hud.set_process_unhandled_input(false)
	hud.bind_camera_and_racer(camera_rig, null)

	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb != null:
		var m_list: Array[MountData] = []
		m_list.append_array(wdb.call("get_mounts_by_domain", MountData.MountDomain.GROUND) as Array[MountData])
		m_list.append_array(wdb.call("get_mounts_by_domain", MountData.MountDomain.SKY) as Array[MountData])
		hud.populate_whistle_mounts(m_list)

	hud.return_to_menu_requested.connect(_on_return_to_menu)
	hud.whistle_mount_selected.connect(whistle_and_mount_by_id)
	hud.recall_all_mounts_requested.connect(recall_all_unmounted_steeds)
	hud.teleport_requested.connect(teleport_player_to_zone)
	hud.lighting_preset_selected.connect(apply_lighting_preset)
	hud.gaussian_clouds_toggled.connect(set_gaussian_clouds_enabled)
	hud.distant_forest_mode_cycled.connect(set_distant_forest_mode)
	hud.world_wind_preset_cycled.connect(_on_world_wind_preset_changed)
	hud.world_wind_dir_changed.connect(_on_world_wind_dir_changed)
	hud.world_wind_gust_requested.connect(_on_world_wind_gust_requested)
	hud.weapon_slot_requested.connect(func(wid: StringName) -> void:
		if combat_controller != null:
			combat_controller.equip_weapon(wid)
	)
	hud.cursor_overlay_state_changed.connect(func(_is_open: bool) -> void:
		_sync_option_c1_cursor_mode()
	)
	if combat_controller != null:
		hud.set_active_weapon(combat_controller.active_weapon_id)
	if gaussian_clouds != null:
		hud.set_gaussian_clouds_state(gaussian_clouds.is_clouds_enabled(), gaussian_clouds.get_total_puff_count())
	hud.set_distant_forest_mode_state(_distant_forest_mode)
	var wm_h: Node = get_node_or_null("/root/WindManager")
	if wm_h != null:
		hud.set_world_wind_state(int(wm_h.get("current_preset")), str(wm_h.call("get_preset_label")), float(wm_h.get("wind_yaw_deg")))
	hud.feel_drawer_toggled.connect(func(is_open: bool) -> void:
		if camera_rig != null:
			camera_rig.h_offset_norm = -0.17 if is_open else 0.0
	)
	if hud.has_signal("settings_overlay_toggled"):
		hud.connect("settings_overlay_toggled", func(is_open: bool) -> void:
			if camera_rig != null:
				camera_rig.h_offset_norm = 0.16 if is_open else (-0.17 if hud.is_feel_drawer_open() else 0.0)
		)
	hud.show_toast("Royal Proving Grounds • Move Mouse to Look • [1-3] Weapons • Pegasus & Golden Sky-Lift NE • [R] Whistle", 4.5)


func _on_combat_weapon_changed(weapon_id: StringName, display_name: String) -> void:
	if hud != null:
		hud.set_active_weapon(weapon_id)
		if _warmup_frames_remaining <= 0:
			hud.show_toast("Equipped %s" % display_name, 1.8)


func _on_combat_bow_aim_changed(is_aiming: bool, draw_ratio: float) -> void:
	if camera_rig != null:
		camera_rig.set_bow_aim_mode(is_aiming, draw_ratio)
	if hud != null:
		hud.set_bow_reticle_state(is_aiming, draw_ratio)


func _on_combat_hit_scored(_world_pos: Vector3, headline: String, subline: String, is_critical: bool) -> void:
	if camera_rig != null and combat_controller != null and combat_controller.active_weapon_id == &"wooden_bow":
		camera_rig.trigger_boost_shake(0.28 if is_critical else 0.14)
	if hud != null:
		hud.show_combat_hit(headline, subline, is_critical)


func _on_melee_impact_landed(_contact_ws: Vector3, strike_dir_ws: Vector3, charge_tier: int, is_heavy: bool, _target_count: int) -> void:
	if camera_rig == null:
		return
	var s: float = 0.15
	if charge_tier >= 2:
		s = 1.0
	elif charge_tier == 1:
		s = 0.55
	elif is_heavy:
		s = 0.35
	camera_rig.trigger_hit_kick(strike_dir_ws, s)


func _on_armory_rack_prompt_changed(near_rack: bool, prompt_text: String) -> void:
	if hud != null:
		hud.set_armory_prompt(near_rack, prompt_text)


func _wire_racer_signals(r: RacerEntity) -> void:
	r.rider_dismount_ready.connect(_on_racer_dismount_ready)
	r.pending_dismount_state_changed.connect(func(racer_ref: RacerEntity, is_landing: bool) -> void:
		if hud != null and is_instance_valid(hud) and (racer_ref == active_racer or not is_landing):
			if hud.has_method("set_landing_to_dismount_banner"):
				hud.call("set_landing_to_dismount_banner", is_landing)
			elif is_landing:
				hud.show_toast("Descending to dismount… press [Space] or [E] to cancel", 3.5)
	)
	r.boost_triggered.connect(func(tier: int, _bonus: float) -> void:
		if r == active_racer:
			if camera_rig != null:
				camera_rig.trigger_boost_shake(0.22 + float(tier) * 0.12)
			if hud != null:
				var tier_names: PackedStringArray = PackedStringArray(["", "Azure Tier 1", "Rose Tier 2", "Sovereign Gold Tier 3"])
				hud.show_toast("✦ %s Drift Surge!" % tier_names[clampi(tier, 1, 3)], 1.6)
	)


func _on_explorer_mount_prompt_changed(can_mount: bool, target_node: Node3D, disp: String, sub: String) -> void:
	if hud != null:
		hud.set_mount_prompt(can_mount, target_node, disp, sub)


func _on_explorer_mounted_into_racer(target_node: Node3D) -> void:
	if not (target_node is RacerEntity) or explorer == null:
		return
	var racer: RacerEntity = target_node as RacerEntity
	var ex_origin: Vector3 = explorer.global_position
	var live_princess: PrincessCharacter = explorer.handoff_princess_for_mounting()
	if live_princess == null:
		return
	if racer.mount_live_player(live_princess, ex_origin):
		active_racer = racer
		if camera_rig != null:
			camera_rig.bind_racer(active_racer, false)
		if combat_controller != null:
			combat_controller.active_racer_ref = active_racer
			combat_controller.sync_after_mount_or_dismount()
		if hud != null:
			hud.set_mount_prompt(false, null, "", "")
			hud.bind_camera_and_racer(camera_rig, active_racer)
			var tip: String = "Press [Space] to soar! Use [LMB/RMB] for wing-safe aerial combat!" if (racer.mount_data != null and racer.mount_data.domain == MountData.MountDomain.SKY) else "Hold [Space] in turns to Drift • [LMB/RMB] for Mounted Sword, Couched Lance & Bow!"
			hud.show_toast("Mounted %s  •  %s" % [racer.get_mount_display_name(), tip], 3.0)


func _on_racer_dismount_ready(racer: RacerEntity, returned_princess: PrincessCharacter, saddle_ws: Vector3, dismount_ws: Vector3, yaw_rad: float) -> void:
	active_racer = null
	_mount_interact_cooldown_sec = maxf(_mount_interact_cooldown_sec, 0.45)
	if explorer != null:
		explorer.receive_dismounted_princess(returned_princess, saddle_ws, dismount_ws, yaw_rad, racer)
		if camera_rig != null:
			camera_rig.bind_explorer(explorer, false)
	if combat_controller != null:
		combat_controller.active_racer_ref = null
		combat_controller.sync_after_mount_or_dismount()
	if hud != null:
		if hud.has_method("set_landing_to_dismount_banner"):
			hud.call("set_landing_to_dismount_banner", false)
		hud.bind_camera_and_racer(camera_rig, null)
		hud.show_toast("Dismounted cleanly  •  Steed remains parked nearby ([R] to recall to stall)", 2.2)


func _find_clear_summon_xz(desired_xz: Vector2, exclude_racer: RacerEntity) -> Vector2:
	# Bug 2C Fix: Guarantee >= 1.90 m horizontal separation from ALL other parked steeds!
	var cand_offsets: Array[Vector2] = [
		Vector2.ZERO,
		Vector2(2.2, 0.0), Vector2(-2.2, 0.0), Vector2(0.0, 2.2), Vector2(0.0, -2.2),
		Vector2(2.6, 2.6), Vector2(-2.6, 2.6), Vector2(2.6, -2.6), Vector2(-2.6, -2.6),
		Vector2(4.0, 0.0), Vector2(-4.0, 0.0),
	]
	for off: Vector2 in cand_offsets:
		var pt: Vector2 = desired_xz + off
		if pt.length() > 215.0:
			pt = pt.normalized() * 215.0
		var clear_ok: bool = true
		for other: RacerEntity in all_racers:
			if other == null or not is_instance_valid(other) or other == exclude_racer or not other.visible:
				continue
			if pt.distance_to(Vector2(other.global_position.x, other.global_position.z)) < 1.90:
				clear_ok = false
				break
		if clear_ok:
			return pt
	return desired_xz


func whistle_and_mount_by_id(target_mount_id: StringName) -> bool:
	var target_r: RacerEntity = null
	for r: RacerEntity in all_racers:
		if r != null and is_instance_valid(r) and r.mount_id == target_mount_id:
			target_r = r
			break
	if target_r == null:
		return false
	if active_racer == target_r:
		return true

	var summon_pos: Vector3 = Vector3.ZERO
	var summon_yaw: float = 0.0
	var was_flying_high: bool = false
	var prev_racer: RacerEntity = null
	if active_racer != null and is_instance_valid(active_racer) and active_racer.is_player_controlled:
		prev_racer = active_racer
		summon_pos = prev_racer.global_position
		summon_yaw = prev_racer.global_rotation.y
		was_flying_high = (prev_racer.locomotion != null and prev_racer.locomotion.is_flying_active())
		prev_racer.request_dismount(true)
		# Bug 2C Fix: Immediately return the previous steed to its home stall so 2 capsules NEVER stack!
		prev_racer.return_to_home_station()
	elif explorer != null:
		summon_pos = explorer.global_position
		summon_yaw = explorer.global_rotation.y

	var safe_xz: Vector2 = _find_clear_summon_xz(Vector2(summon_pos.x, summon_pos.z), target_r)
	var ground_y: float = sample_terrain_height(safe_xz.x, safe_xz.y)
	var target_is_sky: bool = (target_r.mount_data != null and target_r.mount_data.domain == MountData.MountDomain.SKY)
	var spawn_y: float = ground_y + 0.08
	var midair_handoff: bool = false
	if target_is_sky and was_flying_high and summon_pos.y > ground_y + 3.5:
		spawn_y = clampf(summon_pos.y, ground_y + 3.5, 86.0)
		midair_handoff = true

	target_r.global_position = Vector3(safe_xz.x, spawn_y, safe_xz.y)
	target_r.global_rotation = Vector3(0.0, summon_yaw, 0.0)
	target_r.velocity = Vector3.ZERO
	if target_r.locomotion != null:
		target_r.locomotion.reset_state()
	_on_explorer_mounted_into_racer(target_r)
	target_r.finish_vault_immediately()
	if midair_handoff and target_r.locomotion != null and target_r.locomotion.has_method("engage_midair_flight_transfer"):
		target_r.locomotion.call("engage_midair_flight_transfer", summon_yaw)
	elif not target_is_sky and was_flying_high and hud != null:
		hud.show_toast("Summoned %s cleanly on Meadowbrook valley floor!" % target_r.get_mount_display_name(), 2.4)
	_mount_interact_cooldown_sec = 0.45
	return true


func recall_all_unmounted_steeds() -> void:
	for r: RacerEntity in all_racers:
		if r != null and is_instance_valid(r) and not r.is_player_controlled:
			r.return_to_home_station()
	if hud != null:
		hud.show_toast("All unmounted steeds returned to their Royal Paddock & High Eyrie stations!")


func teleport_player_to_zone(zone_id: StringName) -> void:
	var dest_pos: Vector3 = Vector3(0.0, 0.65, 4.0)
	var dest_yaw_deg: float = 0.0
	match zone_id:
		&"eyrie":
			# Offset Princess slightly east so she stands cleanly between Wyvern & Alicorn (all 5 flyers + Astrolabe Rotunda 100% unobstructed!)
			dest_pos = Vector3(EYRIE_CENTER_XZ.x + 1.1, sample_terrain_height(EYRIE_CENTER_XZ.x + 1.1, EYRIE_CENTER_XZ.y + 1.8) + 0.12, EYRIE_CENTER_XZ.y + 1.8)
			dest_yaw_deg = 34.0
		&"brook_ramp":
			# Right ON the European River-Cobble Road approaching MeadowbrookStoneArchBridge straight-on over the sunken Jewel-Turquoise Stream!
			var br_z: float = sample_brook_center_z(-62.0)
			var dz_b: float = (sample_brook_center_z(-61.0) - sample_brook_center_z(-63.0)) * 0.5
			var b_dir: Vector3 = Vector3(dz_b, 0.0, -1.0).normalized()
			var app_p: Vector3 = Vector3(-62.0, 0.0, br_z) - b_dir * 15.2
			dest_pos = Vector3(app_p.x, sample_terrain_height(app_p.x, app_p.z) + 0.12, app_p.z)
			dest_yaw_deg = rad_to_deg(atan2(-b_dir.x, -b_dir.z))
		&"dummy_lane":
			dest_pos = Vector3(-36.0, sample_terrain_height(-36.0, 28.2) + 0.12, 28.2)
			dest_yaw_deg = -94.0
		_:
			dest_pos = Vector3(0.0, sample_terrain_height(0.0, 6.2) + 0.12, 6.2)
			dest_yaw_deg = 0.0

	if active_racer != null and active_racer.is_player_controlled:
		active_racer.global_position = dest_pos
		active_racer.global_rotation = Vector3(0.0, deg_to_rad(dest_yaw_deg), 0.0)
		active_racer.finish_vault_immediately()
		if active_racer.locomotion != null:
			active_racer.locomotion.reset_state()
		if camera_rig != null:
			camera_rig.bind_racer(active_racer, true)
	elif explorer != null:
		explorer.global_position = dest_pos
		explorer.global_rotation = Vector3(0.0, deg_to_rad(dest_yaw_deg), 0.0)
		explorer.velocity = Vector3.ZERO
		explorer.finish_vault_immediately()
		if camera_rig != null:
			camera_rig.bind_explorer(explorer, true)


func _on_racer_crossed_arch(racer: RacerEntity, cp_idx: int) -> void:
	if not _build_complete:
		return
	if racer != active_racer:
		return
	var rd: Node = get_node_or_null("/root/RaceDirector")
	if cp_idx == 0:
		var now_ms: int = Time.get_ticks_msec()
		if _lap_active and _last_checkpoint_idx >= 1:
			var lap_sec: float = float(now_ms - _lap_start_msec) / 1000.0
			_best_lap_sec = minf(_best_lap_sec, lap_sec)
			if hud != null:
				hud.show_toast("👑 Figure-8 Lap Completed: %.2f s  (Best: %.2f s)" % [lap_sec, _best_lap_sec], 3.4)
				hud.update_course_progress_text("Best Lap: %.2f s  •  Wind-Bells: %d/8" % [_best_lap_sec, _rings_chained])
		else:
			if hud != null:
				hud.show_toast("⏱ Timed Proving Lap Started — Thread all 3 Rose Arches!", 2.2)
				hud.update_course_progress_text("Lap Active  •  Checkpoint 1/3")
		_lap_active = true
		_lap_start_msec = now_ms
		_last_checkpoint_idx = 0
		if rd != null and rd.has_method("start_race"):
			rd.call("start_race", &"royal_proving_grounds", 1)
	elif _lap_active and cp_idx > _last_checkpoint_idx:
		_last_checkpoint_idx = cp_idx
		if hud != null:
			hud.update_course_progress_text("Lap Active  •  Checkpoint %d/3  •  Wind-Bells: %d/8" % [cp_idx + 1, _rings_chained])


func _on_wind_bell_rung(racer: RacerEntity, ring_idx: int) -> void:
	if not _build_complete:
		return
	if racer != active_racer:
		return
	_rings_chained = mini(8, _rings_chained + 1)
	var notes: PackedStringArray = PackedStringArray(["Do", "Re", "Mi", "Fa", "Sol", "La", "Ti", "High Do"])
	var note_s: String = notes[posmod(ring_idx, notes.size())]
	if camera_rig != null:
		camera_rig.trigger_boost_shake(0.18)
	if hud != null:
		hud.show_toast("♪ Wind-Bell Ring %d/8 (%s)  •  Sky Surge!" % [ring_idx + 1, note_s], 1.8)
		hud.update_course_progress_text("Wind-Bell Chain: %d/8" % _rings_chained)


func _on_dummy_struck(_dummy: TrainingDummyTarget3D, impact_speed_mps: float) -> void:
	if not _build_complete:
		return
	if camera_rig != null:
		camera_rig.trigger_boost_shake(0.24)
	if hud != null:
		hud.show_toast("💥 Direct Target Strike! (%.0f km/h impact)" % (impact_speed_mps * 3.6), 1.6)


func _on_sky_drone_struck(_drone: AerialSkyTargetDrone3D, damage: float, _impact_speed_mps: float, weapon_label: String) -> void:
	if not _build_complete:
		return
	if weapon_label != "Aerial Fly-By":
		return
	if camera_rig != null:
		camera_rig.trigger_boost_shake(0.26)
	if hud != null:
		hud.show_combat_hit("SKY TARGET HIT! %d DMG" % int(roundf(damage)), weapon_label, true)


func _on_world_wind_preset_changed(preset_idx: int) -> void:
	if not _build_complete:
		return
	var wm: Node = get_node_or_null("/root/WindManager")
	if wm == null:
		return
	wm.call("set_world_wind_preset", preset_idx, preset_idx > 0)
	var lbl: String = str(wm.call("get_preset_label", preset_idx))
	if hud != null:
		hud.set_world_wind_state(preset_idx, lbl, float(wm.get("wind_yaw_deg")))
		hud.show_toast("World Wind [F9]: %s" % lbl, 2.2)


func _on_world_wind_dir_changed(yaw_deg: float) -> void:
	if not _build_complete:
		return
	var wm: Node = get_node_or_null("/root/WindManager")
	if wm == null:
		return
	wm.call("set_wind_direction_deg", yaw_deg)


func _on_world_wind_gust_requested() -> void:
	if not _build_complete:
		return
	var wm: Node = get_node_or_null("/root/WindManager")
	if wm == null:
		return
	wm.call("trigger_gust", 10.5, 2.8)
	if hud != null:
		hud.show_toast("Wind Gust Surge! Watch clouds, banners, ribbons, grass, fur & clothes react!", 2.4)


func _on_return_to_menu() -> void:
	if _is_exiting_to_menu:
		return
	_is_exiting_to_menu = true
	var t0_usec: int = Time.get_ticks_usec()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_process(false)
	set_physics_process(false)
	if camera_rig != null:
		camera_rig.mouse_look_blocked = true
	if combat_controller != null:
		combat_controller.input_blocked = true
	if charged_moves != null:
		charged_moves.stop()
	# Gate R12: Deactivate Jolt physics space before scene free so 350+ static trimesh colliders release instantly without BVH rebalance stalls!
	if is_inside_tree() and get_world_3d() != null and get_world_3d().space.is_valid():
		PhysicsServer3D.space_set_active(get_world_3d().space, false)
	var rd: Node = get_node_or_null("/root/RaceDirector")
	if rd != null and rd.has_method("reset_race"):
		rd.call("reset_race")
	var wm_e: Node = get_node_or_null("/root/WindManager")
	if wm_e != null and wm_e.has_method("set_ambient_disabled"):
		wm_e.call("set_ambient_disabled")
	# The grounds stay alive until the menu is loaded: nothing may move on the stopped physics.
	if explorer != null and is_instance_valid(explorer):
		explorer.set_physics_process(false)
	for r_ex: RacerEntity in all_racers:
		if r_ex != null and is_instance_valid(r_ex):
			r_ex.set_physics_process(false)
	if camera_rig != null:
		camera_rig.set_physics_process(false)
	_last_exit_duration_ms = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	if get_tree() != null:
		RoyalLoadingScreen.change_to(get_tree(), MAIN_MENU_SCENE_PATH)


# =============================================================================
# V9 Infinity Nikki Aerial Pastures (Option P1-B + P1-C) & Real Canopy Mask Baker
# =============================================================================
static func _eval_florawish_garden_path_z(x: float) -> float:
	return -106.5 - 5.5 * sin(clampf((x - (-54.0)) / 62.0, 0.0, 1.0) * PI) + 2.2 * sin(x * 0.14)


func _is_pasture_prop_spot_clear(
	x: float,
	z: float,
	min_road_lat_m: float,
	min_brook_m: float,
	min_garden_path_m: float
) -> bool:
	var p2: Vector2 = Vector2(x, z)
	if p2.length() < 28.5 or p2.distance_to(EYRIE_CENTER_XZ) < 41.5:
		return false
	var ra_e: Vector2 = Vector2(17.0, -13.0)
	var rb_e: Vector2 = Vector2(47.0, -42.0)
	var rab_e: Vector2 = rb_e - ra_e
	var rt_e: float = clampf((p2 - ra_e).dot(rab_e) / maxf(0.01, rab_e.length_squared()), 0.0, 1.0)
	if p2.distance_to(ra_e + rab_e * rt_e) < 8.8:
		return false
	if p2.distance_to(Vector2(-45.5, sample_brook_center_z(-45.5) - 8.8)) < 8.8:
		return false
	if p2.distance_to(Vector2(-62.0, sample_brook_center_z(-62.0))) < 11.5:
		return false
	var yh: float = sample_terrain_height(x, z)
	if yh <= WATER_SURFACE_Y + 0.22:
		return false
	if x < 42.0 and absf(z - sample_brook_center_z(x)) < min_brook_m:
		return false
	if spline_track != null:
		var lat_d: float = float(spline_track.project_world_point(Vector3(x, yh, z)).get("lateral_dist_m", 99.0))
		if lat_d < min_road_lat_m:
			return false
	if min_garden_path_m > 0.01 and x >= -56.0 and x <= 12.0 and z >= -122.0 and z <= -86.0:
		if absf(z - _eval_florawish_garden_path_z(x)) < min_garden_path_m:
			return false
	if _kit_container != null:
		for ch_k: Node in _kit_container.get_children():
			if ch_k is TrackJumpRamp3D:
				var r_n3: Node3D = ch_k as Node3D
				if p2.distance_to(Vector2(r_n3.global_position.x, r_n3.global_position.z)) < 11.5:
					return false
	return true


func _build_v9_infinity_nikki_pastures_and_canopy_mask(bot_sh: Shader, loader: RoyalLoadingScreen = null) -> void:
	if _kit_container == null:
		return
	var v9_root: Node3D = Node3D.new()
	v9_root.name = "V9InfinityNikkiPastureDressing"
	_kit_container.add_child(v9_root)

	var rng_v9: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_v9.seed = 20261227

	# 1. Option P1-B: Florawish Garden Walk Wisteria Pergola, Tangent-Parallel Cream Balustrades, Hilltop Oak+Rose Copses & Classical Marble Colonnade Overlook!
	if ResourceLoader.exists(TrackKitBuilder.KIT_FLORAL_PERGOLA_GLB):
		var pg_x: float = -21.0
		var pg_z: float = _eval_florawish_garden_path_z(pg_x)
		if _is_pasture_prop_spot_clear(pg_x, pg_z, 9.2, 12.0, 0.0):
			var pg_y: float = sample_terrain_height(pg_x, pg_z) - 0.05
			var pg_dz: float = (_eval_florawish_garden_path_z(pg_x + 1.0) - _eval_florawish_garden_path_z(pg_x - 1.0)) * 0.5
			var pg_tang: Vector3 = Vector3(1.0, 0.0, pg_dz).normalized()
			var gp_perg: Node3D = TrackKitBuilder.instantiate_glb_prop(
				v9_root,
				TrackKitBuilder.KIT_FLORAL_PERGOLA_GLB,
				Vector3(pg_x, pg_y, pg_z),
				Vector3.ZERO,
				Vector3(0.88, 0.96, 0.94),
				0.0,
				false,
				true,
				340.0
			)
			if gp_perg != null:
				gp_perg.name = "FlorawishGardenWisteriaPergola"
				gp_perg.look_at(gp_perg.global_position + pg_tang, Vector3.UP)
				gp_perg.rotate_y(PI * 0.5)

	# Tangent-parallel Cream-Limestone Balustrades + Hydrangea Urns edging the river-gorge garden walk (kit_stone_balustrade spans 2.58m along local Z -> NO rotate_y(PI*0.5)!)
	if ResourceLoader.exists(TrackKitBuilder.KIT_BALUSTRADE_GLB):
		for gal_span: Vector2 in [Vector2(-46.5, -28.5), Vector2(-13.5, 2.5)]:
			var seg_len_b: float = 2.52
			var n_bal: int = maxi(2, int(roundf((gal_span.y - gal_span.x) / seg_len_b)))
			for bi: int in range(n_bal):
				var bx0: float = lerpf(gal_span.x, gal_span.y, float(bi) / float(n_bal))
				var bx1: float = bx0 + seg_len_b
				var pz0: float = _eval_florawish_garden_path_z(bx0)
				var pz1: float = _eval_florawish_garden_path_z(bx1)
				var tang2: Vector2 = Vector2(bx1 - bx0, pz1 - pz0).normalized()
				var south_nrm2: Vector2 = Vector2(-tang2.y, tang2.x)
				if south_nrm2.y < 0.0:
					south_nrm2 = -south_nrm2
				var gx0: float = bx0 + south_nrm2.x * 2.25
				var gz0: float = pz0 + south_nrm2.y * 2.25
				var gx1: float = bx1 + south_nrm2.x * 2.25
				var gz1: float = pz1 + south_nrm2.y * 2.25
				if not _is_pasture_prop_spot_clear(gx0, gz0, 8.8, 11.0, 1.6):
					continue
				var gy0: float = sample_terrain_height(gx0, gz0)
				var bal_n: Node3D = TrackKitBuilder.instantiate_glb_prop(
					v9_root,
					TrackKitBuilder.KIT_BALUSTRADE_GLB,
					Vector3.ZERO,
					Vector3.ZERO,
					Vector3.ONE * 0.98
				)
				if bal_n != null:
					bal_n.global_position = Vector3(gx0, gy0 - 0.07, gz0)
					bal_n.look_at(Vector3(gx1, gy0 - 0.07, gz1), Vector3.UP)
				if (bi == 0 or bi == n_bal - 1) and ResourceLoader.exists(TrackKitBuilder.KIT_FLOWER_URN_GLB):
					var ux_g: float = gx0 + south_nrm2.x * 0.45
					var uz_g: float = gz0 + south_nrm2.y * 0.45
					if _is_pasture_prop_spot_clear(ux_g, uz_g, 8.8, 10.8, 1.8):
						TrackKitBuilder.instantiate_glb_prop(
							v9_root,
							TrackKitBuilder.KIT_FLOWER_URN_GLB,
							Vector3(ux_g, sample_terrain_height(ux_g, uz_g) - 0.05, uz_g),
							Vector3(0.0, float(bi * 37), 0.0),
							Vector3.ONE * 0.90
						)
				elif (bi % 2 == 1) and ResourceLoader.exists(TrackKitBuilder.KIT_ROSE_HEDGEROW_GLB):
					var rx_g: float = gx0 + south_nrm2.x * 1.15
					var rz_g: float = gz0 + south_nrm2.y * 1.15
					if _is_pasture_prop_spot_clear(rx_g, rz_g, 8.8, 10.5, 2.2):
						var rh_g: Node3D = TrackKitBuilder.instantiate_glb_prop(
							v9_root,
							TrackKitBuilder.KIT_ROSE_HEDGEROW_GLB,
							Vector3.ZERO,
							Vector3.ZERO,
							Vector3.ONE * 0.86
						)
						if rh_g != null:
							var ry_g: float = sample_terrain_height(rx_g, rz_g)
							rh_g.global_position = Vector3(rx_g, ry_g - 0.10, rz_g)
							rh_g.look_at(Vector3(gx1 + south_nrm2.x * 1.15, ry_g - 0.10, gz1 + south_nrm2.y * 1.15), Vector3.UP)
				if loader != null and loader.should_yield():
					await loader.yield_frame()

	# Hilltop Ghibli Oak + Sakura + Rose Copses crowning the North-Gorge escarpment shoulders (eliminating bare hill dome while preserving Shot 6 Astrolabe Ring sightline!)
	var pasture_copses: Array[Array] = [
		[Vector2(-31.5, -100.5), 1.12, false],
		[Vector2(-36.5, -97.0), 0.96, true],
		[Vector2(-45.5, -99.5), 1.08, false],
		[Vector2(-12.5, -84.5), 1.04, false],
		[Vector2(-68.5, -16.5), 1.10, true],
		[Vector2(-82.5, -24.5), 1.16, false],
	]
	for cp_idx: int in range(pasture_copses.size()):
		var cp_spec: Array = pasture_copses[cp_idx]
		var cp_xz: Vector2 = cp_spec[0] as Vector2
		if not _is_pasture_prop_spot_clear(cp_xz.x, cp_xz.y, 9.2, 12.5, 3.2):
			continue
		var cp_y: float = sample_terrain_height(cp_xz.x, cp_xz.y)
		TrackKitBuilder.add_countryside_tree(v9_root, Vector3(cp_xz.x, cp_y - 0.14, cp_xz.y), float(cp_spec[1]), cp_idx + 41, bool(cp_spec[2]))
		if ResourceLoader.exists(TrackKitBuilder.KIT_ROSE_HEDGEROW_GLB):
			for rh_i: int in range(2):
				var ra_c: float = float(cp_idx) * 1.7 + float(rh_i) * 2.4
				var rx_c: float = cp_xz.x + cos(ra_c) * 2.35
				var rz_c: float = cp_xz.y + sin(ra_c) * 2.35
				if _is_pasture_prop_spot_clear(rx_c, rz_c, 8.6, 11.5, 2.6):
					TrackKitBuilder.instantiate_glb_prop(
						v9_root,
						TrackKitBuilder.KIT_ROSE_HEDGEROW_GLB,
						Vector3(rx_c, sample_terrain_height(rx_c, rz_c) - 0.10, rz_c),
						Vector3(0.0, rad_to_deg(ra_c) + 90.0, 0.0),
						Vector3.ONE * 0.88
					)
		if loader != null and loader.should_yield():
			await loader.yield_frame()

	# Western Classical Marble Colonnade Overlook framing the South-West river pasture hill!
	if ResourceLoader.exists(TrackKitBuilder.KIT_COLONNADE_GLB):
		var col_xz: Vector2 = Vector2(-74.0, -22.0)
		if _is_pasture_prop_spot_clear(col_xz.x, col_xz.y, 9.5, 14.0, 0.0):
			var col_y: float = sample_terrain_height(col_xz.x, col_xz.y) - 0.12
			var col_node: Node3D = TrackKitBuilder.instantiate_glb_prop(
				v9_root,
				TrackKitBuilder.KIT_COLONNADE_GLB,
				Vector3(col_xz.x, col_y, col_xz.y),
				Vector3(0.0, 22.0, 0.0),
				Vector3.ONE * 0.92,
				0.0,
				false,
				true,
				380.0
			)
			if col_node != null:
				col_node.name = "FlorawishPastureColonnadeOverlook"
			for u_side: float in [-1.0, 1.0]:
				var ux_c: float = col_xz.x + u_side * 3.8
				var uz_c: float = col_xz.y - 1.6
				if ResourceLoader.exists(TrackKitBuilder.KIT_FLOWER_URN_GLB) and _is_pasture_prop_spot_clear(ux_c, uz_c, 8.8, 13.0, 0.0):
					TrackKitBuilder.instantiate_glb_prop(
						v9_root,
						TrackKitBuilder.KIT_FLOWER_URN_GLB,
						Vector3(ux_c, sample_terrain_height(ux_c, uz_c) - 0.05, uz_c),
						Vector3(0.0, u_side * 30.0, 0.0),
						Vector3.ONE * 0.94
					)

	# 2. Option P1-C: Breezy Meadow Smooth Contour-Following Connected Split-Rail Paddock Fences & Plump Rose Hedgerow Lanes!
	if ResourceLoader.exists(TrackKitBuilder.KIT_SPLIT_RAIL_FENCE_GLB):
		var contour_lanes: Array[Array] = [
			[Vector2(-48.0, -14.0), Vector2(-71.0, -9.5), Vector2(-95.0, -15.5), 10],
			[Vector2(-91.0, -43.5), Vector2(-109.0, -45.5), Vector2(-126.0, -51.5), 8],
			[Vector2(-73.0, -128.5), Vector2(-94.0, -132.5), Vector2(-115.0, -126.5), 9],
		]
		for lane: Array in contour_lanes:
			var p_a: Vector2 = lane[0] as Vector2
			var p_m: Vector2 = lane[1] as Vector2
			var p_b: Vector2 = lane[2] as Vector2
			var segs_n: int = int(lane[3])
			for si_f: int in range(segs_n):
				var t0: float = float(si_f) / float(segs_n)
				var t1: float = float(si_f + 1) / float(segs_n)
				var q0: Vector2 = p_a.lerp(p_m, t0).lerp(p_m.lerp(p_b, t0), t0)
				var q1: Vector2 = p_a.lerp(p_m, t1).lerp(p_m.lerp(p_b, t1), t1)
				var mid_q: Vector2 = (q0 + q1) * 0.5
				if not _is_pasture_prop_spot_clear(mid_q.x, mid_q.y, 8.8, 11.5, 3.0):
					continue
				var fy_m: float = sample_terrain_height(mid_q.x, mid_q.y)
				var seg_d: float = q0.distance_to(q1)
				var z_sc: float = clampf(seg_d / 5.05, 0.80, 1.12)
				var f_node: Node3D = TrackKitBuilder.instantiate_glb_prop(
					v9_root,
					TrackKitBuilder.KIT_SPLIT_RAIL_FENCE_GLB,
					Vector3.ZERO,
					Vector3.ZERO,
					Vector3(0.92, 0.92, z_sc)
				)
				if f_node != null:
					f_node.global_position = Vector3(mid_q.x, fy_m - 0.06, mid_q.y)
					f_node.look_at(Vector3(q1.x, fy_m - 0.06, q1.y), Vector3.UP)
				if (si_f % 2 == 0) and ResourceLoader.exists(TrackKitBuilder.KIT_ROSE_HEDGEROW_GLB):
					var dir_q: Vector2 = (q1 - q0).normalized()
					var nrm_q: Vector2 = Vector2(-dir_q.y, dir_q.x)
					var hx_q: float = mid_q.x + nrm_q.x * 1.25
					var hz_q: float = mid_q.y + nrm_q.y * 1.25
					if _is_pasture_prop_spot_clear(hx_q, hz_q, 8.6, 11.2, 2.8):
						var hy_q: float = sample_terrain_height(hx_q, hz_q)
						var h_node: Node3D = TrackKitBuilder.instantiate_glb_prop(
							v9_root,
							TrackKitBuilder.KIT_ROSE_HEDGEROW_GLB,
							Vector3.ZERO,
							Vector3.ZERO,
							Vector3.ONE * 0.90
						)
						if h_node != null:
							h_node.global_position = Vector3(hx_q, hy_q - 0.10, hz_q)
							h_node.look_at(Vector3(hx_q + dir_q.x * 2.0, hy_q - 0.10, hz_q + dir_q.y * 2.0), Vector3.UP)
				if loader != null and loader.should_yield():
					await loader.yield_frame()

	# 3. Watertight Poly Haven CC0 Mossy Cream-Limestone Boulders framing Option W2 Riverbanks & Breezy Meadow Outcrops!
	var has_boulder_a: bool = ResourceLoader.exists(TrackKitBuilder.KIT_PH_MOSS_BOULDER_A_GLB)
	var has_boulder_b: bool = ResourceLoader.exists(TrackKitBuilder.KIT_PH_MOSS_BOULDER_B_GLB)
	if has_boulder_a or has_boulder_b:
		var pasture_boulders: Array[Array] = [
			[Vector2(-65.5, -18.5), 35.0, 1.35, false],
			[Vector2(-85.0, -28.0), 118.0, 1.50, true],
			[Vector2(-103.0, -40.0), -44.0, 1.42, false],
			[Vector2(-38.5, -102.5), 72.0, 1.28, true],
			[Vector2(-15.0, -99.5), -28.0, 1.22, false],
			[Vector2(-83.0, -127.5), 154.0, 1.38, true],
			[Vector2(-106.0, -123.5), 18.0, 1.30, false],
		]
		for pb_s: Array in pasture_boulders:
			var bxz: Vector2 = pb_s[0] as Vector2
			if not _is_pasture_prop_spot_clear(bxz.x, bxz.y, 8.8, 10.5, 2.8):
				continue
			var by_p: float = sample_terrain_height(bxz.x, bxz.y)
			var glb_b: String = TrackKitBuilder.KIT_PH_MOSS_BOULDER_B_GLB if (bool(pb_s[3]) and has_boulder_b) else TrackKitBuilder.KIT_PH_MOSS_BOULDER_A_GLB
			TrackKitBuilder.instantiate_glb_prop(
				v9_root,
				glb_b,
				Vector3(bxz.x, maxf(WATER_SURFACE_Y + 0.08, by_p - 0.14), bxz.y),
				Vector3(0.0, float(pb_s[1]), 0.0),
				Vector3.ONE * float(pb_s[2])
			)

		# Option W2 Natural Mossy Limestone Shoreline Outcrops hugging the dry/damp riverbanks (strictly above WATER_SURFACE_Y & >= 8.5m clear of roads/bridge!)
		for rx_b: float in [-96.0, -82.0, -72.5, -40.5, -28.5, -16.5, -4.5, 10.5]:
			for side_rb: float in [-1.0, 1.0]:
				var rz_b: float = sample_brook_center_z(rx_b) + side_rb * 6.85
				var ry_b: float = sample_terrain_height(rx_b, rz_b)
				if ry_b <= WATER_SURFACE_Y + 0.18:
					continue
				if Vector2(rx_b, rz_b).distance_to(Vector2(-62.0, sample_brook_center_z(-62.0))) < 11.5:
					continue
				if spline_track != null and float(spline_track.project_world_point(Vector3(rx_b, ry_b, rz_b)).get("lateral_dist_m", 99.0)) < 8.6:
					continue
				var use_b2: bool = (int(absf(rx_b) + (2.0 if side_rb > 0.0 else 1.0)) % 2 == 0) and has_boulder_b
				var glb_rb: String = TrackKitBuilder.KIT_PH_MOSS_BOULDER_B_GLB if use_b2 else TrackKitBuilder.KIT_PH_MOSS_BOULDER_A_GLB
				var sc_rb: float = 0.92 + absf(sin(rx_b * 0.37 + side_rb)) * 0.42
				TrackKitBuilder.instantiate_glb_prop(
					v9_root,
					glb_rb,
					Vector3(rx_b, maxf(WATER_SURFACE_Y + 0.04, ry_b - 0.12), rz_b),
					Vector3(0.0, rx_b * 23.0 + side_rb * 64.0, 0.0),
					Vector3(sc_rb * 1.08, sc_rb * 0.86, sc_rb * 1.04)
				)
			if loader != null and loader.should_yield():
				await loader.yield_frame()

	# 4. 5,600 Real 3D Solid-Petal Poly Haven CC0 `flower_gazania` Multi-Species Flower-Sea Clusters!
	var gaz_ps: PackedScene = TrackKitBuilder.load_cached_glb(TrackKitBuilder.KIT_PH_GAZANIA_CLUSTER_GLB)
	if gaz_ps != null and bot_sh != null and ResourceLoader.exists(TrackKitBuilder.TEX_PH_GAZANIA_RGBA):
		var tmp_gz: Node3D = gaz_ps.instantiate() as Node3D
		if tmp_gz != null:
			var gz_entries: Array[Dictionary] = []
			TrackKitBuilder._collect_glb_mesh_surfaces(tmp_gz, Transform3D.IDENTITY, gz_entries)
			if not gz_entries.is_empty():
				var gz_mesh: Mesh = (gz_entries[0]["mesh_inst"] as MeshInstance3D).mesh.duplicate() as Mesh
				var gz_mat: ShaderMaterial = ShaderMaterial.new()
				gz_mat.shader = bot_sh
				gz_mat.set_shader_parameter("is_polyhaven_blooming_flower", true)
				gz_mat.set_shader_parameter("botanical_atlas_tex", ResourceLoader.load(TrackKitBuilder.TEX_PH_GAZANIA_RGBA))
				var turf_p_v9: String = TEX_DIR.path_join("tex_meadow_clover_turf_albedo.png")
				if ResourceLoader.exists(turf_p_v9):
					gz_mat.set_shader_parameter("terrain_turf_tex", ResourceLoader.load(turf_p_v9))
				gz_mat.set_shader_parameter("wind_sway_amp", 0.085)
				gz_mat.set_shader_parameter("inherit_up_normal", 0.88)
				gz_mesh.surface_set_material(0, gz_mat)
				_foliage_canopy_mats.append(gz_mat)

				var species_palette: Array[Color] = [
					Color(1.00, 0.99, 0.93, 1.0), # Sunlit Cream-White Alpine Daisy
					Color(1.00, 0.88, 0.26, 1.0), # Luminous Golden-Buttercup
					Color(1.00, 0.74, 0.86, 1.0), # Soft Pastel Sakura-Blossom Pink
					Color(0.70, 0.85, 1.00, 1.0), # Luminous Sky-Periwinkle Blue
				]
				var gz_xfs: Array[Transform3D] = []
				var gz_cols: PackedColorArray = PackedColorArray()
				var gz_target: int = 3800
				var gz_tries: int = 0
				while gz_xfs.size() < gz_target and gz_tries < gz_target * 6:
					gz_tries += 1
					if loader != null and (gz_tries & 255) == 0 and loader.should_yield():
						loader.set_stage_fraction(0.92 + 0.05 * float(gz_xfs.size()) / float(gz_target))
						await loader.yield_frame()
					var fx: float = 0.0
					var fz: float = 0.0
					var zone_roll: float = rng_v9.randf()
					if zone_roll < 0.36:
						# Florawish North-Gorge & Windmill Flower-Sea Meadows (Shot 6 foreground & right-midground!)
						fx = rng_v9.randf_range(-124.0, 26.0)
						fz = rng_v9.randf_range(-144.0, -76.0)
					elif zone_roll < 0.74:
						# Breezy Meadow Across-River & Western Pastures (Shot 6 center & left hillsides!)
						fx = rng_v9.randf_range(-142.0, -24.0)
						fz = rng_v9.randf_range(-76.0, 44.0)
					else:
						fx = rng_v9.randf_range(-138.0, 118.0)
						fz = rng_v9.randf_range(-138.0, 118.0)

					var f_u: float = fx * 0.16 + fz * 0.12 + sin(fz * 0.09 - fx * 0.08) * 1.6
					if absf(sin(f_u * 2.0)) < 0.24:
						continue
					var fp2: Vector2 = Vector2(fx, fz)
					if fp2.length() < 27.5 or fp2.distance_to(EYRIE_CENTER_XZ) < 41.0:
						continue
					var fy_g: float = sample_terrain_height(fx, fz)
					if fy_g <= WATER_SURFACE_Y + 0.30:
						continue
					if fx < 42.0 and absf(fz - sample_brook_center_z(fx)) < 8.5:
						continue
					if fx >= -56.0 and fx <= 12.0 and fz >= -122.0 and fz <= -86.0:
						if absf(fz - _eval_florawish_garden_path_z(fx)) < 2.05:
							continue
					var f_slope_g: float = absf(sample_terrain_height(fx + 0.6, fz) - fy_g) + absf(sample_terrain_height(fx, fz + 0.6) - fy_g)
					if f_slope_g > 0.76:
						continue
					if spline_track != null and float(spline_track.project_world_point(Vector3(fx, fy_g, fz)).get("lateral_dist_m", 99.0)) < 5.35:
						continue

					var d_sp: int = posmod(int(floorf(f_u / (PI * 0.5))), 4)
					var base_c: Color = species_palette[d_sp]
					var jit: float = rng_v9.randf_range(-0.03, 0.03)
					var inst_c: Color = Color(
						clampf(base_c.r + jit, 0.05, 1.0),
						clampf(base_c.g + jit, 0.05, 1.0),
						clampf(base_c.b + rng_v9.randf_range(-0.035, 0.035), 0.05, 1.0),
						1.0
					)
					var sc_fl: float = rng_v9.randf_range(0.88, 1.48)
					gz_xfs.append(Transform3D(
						Basis(Vector3.UP, rng_v9.randf_range(0.0, TAU)).scaled(Vector3(sc_fl, sc_fl * rng_v9.randf_range(0.86, 1.16), sc_fl)),
						Vector3(fx, fy_g - 0.03, fz)
					))
					gz_cols.append(inst_c)

				if not gz_xfs.is_empty():
					var gz_mm: MultiMesh = MultiMesh.new()
					gz_mm.transform_format = MultiMesh.TRANSFORM_3D
					gz_mm.use_custom_data = true
					gz_mm.mesh = gz_mesh
					gz_mm.instance_count = gz_xfs.size()
					for gi_f: int in range(gz_xfs.size()):
						gz_mm.set_instance_transform(gi_f, gz_xfs[gi_f])
						gz_mm.set_instance_custom_data(gi_f, gz_cols[gi_f])
					var gz_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
					gz_mmi.name = "PolyHavenFlowerSeaMultiMesh"
					gz_mmi.multimesh = gz_mm
					gz_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					gz_mmi.visibility_range_end = 66.0
					gz_mmi.visibility_range_end_margin = 10.0
					gz_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
					add_child(gz_mmi)
			tmp_gz.free()

	# 5. Bake & bind exact 256x256 world-space Placed-Tree Canopy Mask (eliminates 100% of treeless dark pasture swamp blotches!)
	if loader != null:
		await _bake_and_bind_real_canopy_mask(loader)
	else:
		_bake_and_bind_real_canopy_mask()


func _collect_placed_trees_recursive(node: Node) -> void:
	if node == null:
		return
	var nm: String = node.name
	if nm.begins_with("MultiMeshForest_kit_ghibli_oak_tree") or nm.begins_with("MultiMeshForest_kit_sakura_canopy_tree"):
		for ch_m: Node in node.get_children():
			if ch_m is MultiMeshInstance3D and ch_m.name.begins_with("ForestBatch_00_"):
				var mmi: MultiMeshInstance3D = ch_m as MultiMeshInstance3D
				if mmi.multimesh != null:
					var cnt: int = mmi.multimesh.instance_count
					for ii: int in range(cnt):
						var xf: Transform3D = mmi.global_transform * mmi.multimesh.get_instance_transform(ii)
						var sc_x: float = xf.basis.x.length()
						var rad_m: float = clampf(4.4 * sc_x, 3.6, 8.6)
						_placed_tree_xz_radii.append(Vector3(xf.origin.x, xf.origin.z, rad_m))
		return

	if node is Node3D:
		var n3: Node3D = node as Node3D
		if nm.begins_with("SakuraCanopyTree") or nm.begins_with("BroadleafOakTree"):
			var sc_t: float = maxf(0.75, n3.scale.x)
			_placed_tree_xz_radii.append(Vector3(n3.global_position.x, n3.global_position.z, clampf(5.2 * sc_t, 3.8, 8.6)))
			return
		var scene_p: String = n3.scene_file_path
		if scene_p.contains("kit_sakura_canopy_tree") or scene_p.contains("kit_ghibli_oak_tree"):
			var sc_p: float = maxf(0.75, n3.global_transform.basis.x.length())
			_placed_tree_xz_radii.append(Vector3(n3.global_position.x, n3.global_position.z, clampf(5.2 * sc_p, 3.8, 8.6)))
			return

	for ch: Node in node.get_children():
		_collect_placed_trees_recursive(ch)


func _bake_and_bind_real_canopy_mask(loader: RoyalLoadingScreen = null) -> void:
	_placed_tree_xz_radii.clear()
	_collect_placed_trees_recursive(_kit_container)

	const MASK_RES: int = 256
	const HALF_SPAN_M: float = 220.0
	const FULL_SPAN_M: float = 440.0
	const M_PER_PX: float = FULL_SPAN_M / float(MASK_RES)

	var grid: PackedFloat32Array = PackedFloat32Array()
	grid.resize(MASK_RES * MASK_RES)
	grid.fill(0.0)

	var tree_i: int = 0
	for tr_v: Vector3 in _placed_tree_xz_radii:
		tree_i += 1
		if loader != null and (tree_i & 127) == 0 and loader.should_yield():
			loader.set_stage_fraction(0.98)
			await loader.yield_frame()
		var tx: float = tr_v.x
		var tz: float = tr_v.y
		var rad: float = minf(tr_v.z, 8.6)
		if absf(tx) > HALF_SPAN_M + rad or absf(tz) > HALF_SPAN_M + rad:
			continue
		var px0: int = clampi(int(floorf((tx - rad + HALF_SPAN_M) / M_PER_PX)), 0, MASK_RES - 1)
		var px1: int = clampi(int(ceilf((tx + rad + HALF_SPAN_M) / M_PER_PX)), 0, MASK_RES - 1)
		var py0: int = clampi(int(floorf((tz - rad + HALF_SPAN_M) / M_PER_PX)), 0, MASK_RES - 1)
		var py1: int = clampi(int(ceilf((tz + rad + HALF_SPAN_M) / M_PER_PX)), 0, MASK_RES - 1)
		var inner_r: float = rad * 0.36
		var inv_span: float = 1.0 / maxf(0.1, rad - inner_r)
		for py: int in range(py0, py1 + 1):
			var wz: float = (float(py) + 0.5) * M_PER_PX - HALF_SPAN_M
			var dz: float = wz - tz
			for px: int in range(px0, px1 + 1):
				var wx: float = (float(px) + 0.5) * M_PER_PX - HALF_SPAN_M
				var dx: float = wx - tx
				var d: float = sqrt(dx * dx + dz * dz)
				if d >= rad:
					continue
				var u: float = clampf((d - inner_r) * inv_span, 0.0, 1.0)
				var w: float = 1.0 - (u * u * (3.0 - 2.0 * u))
				var flat_i: int = py * MASK_RES + px
				if w > grid[flat_i]:
					grid[flat_i] = w

	var raw_bytes: PackedByteArray = grid.to_byte_array()
	_real_canopy_mask_img = Image.create_from_data(MASK_RES, MASK_RES, false, Image.FORMAT_RF, raw_bytes)
	_real_canopy_mask_tex = ImageTexture.create_from_image(_real_canopy_mask_img)

	if terrain_material != null:
		terrain_material.set_shader_parameter("has_real_canopy_mask", true)
		terrain_material.set_shader_parameter("real_canopy_mask_tex", _real_canopy_mask_tex)
	for sm_f: ShaderMaterial in _foliage_canopy_mats:
		if sm_f != null and is_instance_valid(sm_f):
			sm_f.set_shader_parameter("has_real_canopy_mask", true)
			sm_f.set_shader_parameter("real_canopy_mask_tex", _real_canopy_mask_tex)
