class_name SoloRace
extends Node

const FONT_SERIF_PATH: String = "res://scenes/ui/fonts/Cinzel-Bold.ttf"
const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"
const PRINCE_TAILOR_ART_PATH: String = "res://scenes/ui/art/princes/prince_tailor.jpg"
const PRINCES_AND_CRAFTS_SCENE_PATH: String = "res://scenes/ui/princes_and_crafts.tscn"
const RACE_MODE_SOLO: String = "solo"
const RACE_MODE_TAILOR: String = "tailor"
const START_BEHIND_ARCH_M: float = 6.0
const RIVAL_START_LEAD_M: Array[float] = [2.6, 2.2, 1.8]
const PLACE_HYSTERESIS_M: float = 0.75
const COUNTDOWN_DURATION_SEC: float = 3.0
const GO_BANNER_DURATION_SEC: float = 0.9
const WAYPOINT_RADIUS_M: float = 22.0
const WAYPOINT_SPACING_M: float = 35.0
const ARCH_MARGIN_M: float = 18.0
const LOOKAHEAD_M: float = 22.0

static var _pending_race_launch: bool = false
static var _pending_race_mode: String = RACE_MODE_SOLO
static var _active_launch_mode: String = RACE_MODE_SOLO


static func request_next_proving_grounds_as_solo_race() -> void:
	_pending_race_launch = true
	_pending_race_mode = RACE_MODE_SOLO


static func request_next_proving_grounds_as_tailor_race() -> void:
	_pending_race_launch = true
	_pending_race_mode = RACE_MODE_TAILOR


static func consume_pending_solo_race_launch() -> bool:
	var was_pending: bool = _pending_race_launch
	_pending_race_launch = false
	_active_launch_mode = _pending_race_mode if was_pending else RACE_MODE_SOLO
	_pending_race_mode = RACE_MODE_SOLO
	return was_pending


static func clear_pending_solo_race_launch() -> void:
	_pending_race_launch = false
	_pending_race_mode = RACE_MODE_SOLO
	_active_launch_mode = RACE_MODE_SOLO


# =============================================================================
# Pure, Deterministic Solo Race Rules (unit-testable without a 3D scene)
# =============================================================================
class SoloRaceRules extends RefCounted:
	enum State {
		IDLE = 0,
		COUNTDOWN = 1,
		RACING = 2,
		FINISHED = 3,
	}

	const GATE_SEQUENCE: Array[int] = [1, 2, 0]

	var state: State = State.IDLE
	var race_mode: String = RACE_MODE_SOLO
	var total_racers: int = 1
	var prize_prince_id: String = ""
	var countdown_remaining_sec: float = 0.0
	var elapsed_sec: float = 0.0
	var gate_step: int = 0
	var has_paid: bool = false
	var last_payout: Dictionary = {}

	var waypoints: Array[Dictionary] = []
	var segment_wp_end: Array[int] = [0, 0, 0]
	var next_wp_index: int = 0


	func configure_mode(p_mode: String, p_total_racers: int = 1, p_prize_prince_id: String = "") -> void:
		race_mode = p_mode
		total_racers = maxi(1, p_total_racers)
		prize_prince_id = p_prize_prince_id.strip_edges().to_lower()


	func configure_waypoints(wps: Array[Dictionary], seg_ends: Array[int]) -> void:
		waypoints = wps.duplicate(true)
		segment_wp_end = seg_ends.duplicate()
		next_wp_index = 0


	func reset_waypoints() -> void:
		next_wp_index = 0


	func has_completed_segment_waypoints() -> bool:
		if waypoints.is_empty():
			return true
		if gate_step < 0 or gate_step >= segment_wp_end.size():
			return true
		return next_wp_index >= segment_wp_end[gate_step]


	func get_next_required_waypoint() -> Dictionary:
		if waypoints.is_empty() or has_completed_segment_waypoints():
			return {}
		if next_wp_index < 0 or next_wp_index >= waypoints.size():
			return {}
		return waypoints[next_wp_index]


	func update_position_xz(prev_xz: Vector2, curr_xz: Vector2, radius_m: float = WAYPOINT_RADIUS_M) -> int:
		if state != State.RACING or waypoints.is_empty():
			return 0
		var advanced: int = 0
		var same_pt: bool = prev_xz.distance_squared_to(curr_xz) < 1e-6
		while not has_completed_segment_waypoints() and next_wp_index < waypoints.size():
			var wp_xz: Vector2 = waypoints[next_wp_index]["pos_xz"] as Vector2
			var dist: float = curr_xz.distance_to(wp_xz) if same_pt else Geometry2D.get_closest_point_to_segment(wp_xz, prev_xz, curr_xz).distance_to(wp_xz)
			if dist <= radius_m:
				next_wp_index += 1
				advanced += 1
			else:
				break
		return advanced


	func start_countdown(duration_sec: float = COUNTDOWN_DURATION_SEC) -> void:
		state = State.COUNTDOWN
		countdown_remaining_sec = maxf(0.0, duration_sec)
		elapsed_sec = 0.0
		gate_step = 0
		next_wp_index = 0
		has_paid = false
		last_payout = {}
		if countdown_remaining_sec <= 0.0:
			state = State.RACING


	func is_input_blocked() -> bool:
		return state != State.RACING


	func is_racing() -> bool:
		return state == State.RACING


	func is_finished() -> bool:
		return state == State.FINISHED


	func get_countdown_display_number() -> int:
		if state != State.COUNTDOWN:
			return 0
		return maxi(1, int(ceilf(countdown_remaining_sec)))


	func get_expected_arch_index() -> int:
		if gate_step < 0 or gate_step >= GATE_SEQUENCE.size():
			return -1
		return GATE_SEQUENCE[gate_step]


	func get_total_gates() -> int:
		return GATE_SEQUENCE.size()


	func get_gates_completed() -> int:
		return clampi(gate_step, 0, GATE_SEQUENCE.size())


	func step(delta: float, paused: bool = false) -> Dictionary:
		var started_racing: bool = false
		if paused or delta <= 0.0:
			return {
				"state": state,
				"started_racing": false,
				"countdown_number": get_countdown_display_number(),
				"elapsed_sec": elapsed_sec,
			}

		if state == State.COUNTDOWN:
			countdown_remaining_sec = maxf(0.0, countdown_remaining_sec - delta)
			if countdown_remaining_sec <= 0.0:
				state = State.RACING
				started_racing = true
		elif state == State.RACING:
			elapsed_sec += delta

		return {
			"state": state,
			"started_racing": started_racing,
			"countdown_number": get_countdown_display_number(),
			"elapsed_sec": elapsed_sec,
		}


	func on_arch_crossed(cp_idx: int, is_forward: bool = true) -> Dictionary:
		if state != State.RACING:
			return {"accepted": false, "finished": false, "reason": "not_racing", "expected_arch": get_expected_arch_index()}
		var expected: int = get_expected_arch_index()
		if cp_idx != expected:
			return {"accepted": false, "finished": false, "reason": "wrong_gate", "expected_arch": expected}
		if not is_forward:
			return {"accepted": false, "finished": false, "reason": "wrong_direction", "expected_arch": expected}
		if not has_completed_segment_waypoints():
			return {"accepted": false, "finished": false, "reason": "missed_waypoints", "expected_arch": expected}

		gate_step += 1
		if gate_step >= GATE_SEQUENCE.size():
			state = State.FINISHED
			return {
				"accepted": true,
				"finished": true,
				"gate_step": gate_step,
				"time_sec": elapsed_sec,
			}

		return {
			"accepted": true,
			"finished": false,
			"gate_step": gate_step,
			"next_arch": get_expected_arch_index(),
		}


	func settle_finish_payout(prog: Progression, final_place_override: int = -1) -> Dictionary:
		var is_tailor: bool = (race_mode == RACE_MODE_TAILOR)
		var fallback_place: int = clampi(final_place_override, 1, total_racers) if (is_tailor and final_place_override >= 1) else Progression.get_solo_race_place()
		if state != State.FINISHED or has_paid or prog == null:
			return {
				"paid": false,
				"place": fallback_place,
				"total_racers": total_racers,
				"ribbons_earned": 0,
				"place_ribbons": 0,
				"bonus_ribbons": 0,
				"ribbons_total": prog.ribbons if prog != null else 0,
				"time_sec": elapsed_sec,
				"best_time_sec": prog.solo_race_best_time_sec if prog != null else 0.0,
				"is_new_best": false,
				"prince_type": "",
				"prince_awarded": false,
				"prince_count": prog.get_prince_count(prize_prince_id) if (prog != null and not prize_prince_id.is_empty()) else 0,
				"can_level_up_tailor": false,
				"tailor_next_tier": "",
			}

		has_paid = true
		var place: int = fallback_place
		var prize_id: String = prize_prince_id if is_tailor else ""
		var award_res: Dictionary = prog.award_finish(place, prize_id, -1 if is_tailor else Progression.get_solo_race_ribbons())
		var is_new_best: bool = false if is_tailor else prog.record_solo_race_time(elapsed_sec)
		var lvl_check: Dictionary = prog.can_level_up(prize_id) if (is_tailor and not prize_id.is_empty()) else {}
		last_payout = {
			"paid": bool(award_res.get("ok", false)),
			"place": place,
			"total_racers": total_racers,
			"ribbons_earned": int(award_res.get("total_ribbons_awarded", 0)),
			"place_ribbons": int(award_res.get("place_ribbons", 0)),
			"bonus_ribbons": int(award_res.get("bonus_ribbons", 0)),
			"ribbons_total": prog.ribbons,
			"time_sec": elapsed_sec,
			"best_time_sec": prog.solo_race_best_time_sec,
			"is_new_best": is_new_best,
			"prince_type": String(award_res.get("prince_type", "")),
			"prince_awarded": bool(award_res.get("prince_awarded", false)),
			"prince_count": prog.get_prince_count(prize_id) if not prize_id.is_empty() else 0,
			"can_level_up_tailor": bool(lvl_check.get("ok", false)),
			"tailor_next_tier": String(lvl_check.get("next_tier", "")),
		}
		return last_payout.duplicate(true)


	static func compute_live_place(
		player_progress_m: float,
		rival_progress_m: Array[float],
		rival_finished: Array[bool],
		prev_place: int = -1,
		hysteresis_m: float = 0.75
	) -> int:
		var n: int = rival_progress_m.size()
		var raw_place: int = 1
		for i: int in range(n):
			var r_fin: bool = (i < rival_finished.size() and rival_finished[i])
			if r_fin or rival_progress_m[i] > player_progress_m:
				raw_place += 1
		raw_place = clampi(raw_place, 1, 1 + n)
		if prev_place < 1 or hysteresis_m <= 0.0 or raw_place == prev_place:
			return raw_place
		var clamped_prev: int = clampi(prev_place, 1, 1 + n)
		if raw_place < clamped_prev:
			var place_up: int = 1
			for i: int in range(n):
				var r_fin: bool = (i < rival_finished.size() and rival_finished[i])
				if r_fin or rival_progress_m[i] > (player_progress_m - hysteresis_m):
					place_up += 1
			return clampi(mini(clamped_prev, place_up), 1, 1 + n)
		var place_down: int = 1
		for i: int in range(n):
			var r_fin: bool = (i < rival_finished.size() and rival_finished[i])
			if r_fin or rival_progress_m[i] > (player_progress_m + hysteresis_m):
				place_down += 1
		return clampi(maxi(clamped_prev, place_down), 1, 1 + n)


	static func compute_final_place_by_progress(
		player_progress_m: float,
		rival_progress_m: Array[float],
		rival_finished: Array[bool]
	) -> int:
		return compute_live_place(player_progress_m, rival_progress_m, rival_finished, -1, 0.0)


	static func compute_final_place(rivals_finished_before_player: int, total_rivals: int = 3) -> int:
		return clampi(1 + maxi(0, rivals_finished_before_player), 1, 1 + maxi(0, total_rivals))


	static func format_time(sec: float) -> String:
		if sec <= 0.0 or is_nan(sec) or is_inf(sec):
			return "--:--.--"
		var total_cs: int = int(roundf(sec * 100.0))
		var cs: int = total_cs % 100
		var total_s: int = total_cs / 100
		var secs: int = total_s % 60
		var mins: int = total_s / 60
		return "%02d:%02d.%02d" % [mins, secs, cs]


	static func format_place(place: int, p_total_racers: int = 1) -> String:
		var p: int = maxi(1, place)
		var suffix: String = "th"
		var mod100: int = p % 100
		if mod100 < 11 or mod100 > 13:
			match p % 10:
				1:
					suffix = "st"
				2:
					suffix = "nd"
				3:
					suffix = "rd"
		return "%d%s of %d" % [p, suffix, maxi(1, p_total_racers)]


	static func resolve_ground_mount_id(save_manager: Node, available_ground_ids: Array[StringName]) -> StringName:
		if available_ground_ids.is_empty():
			return &""
		var selected_id: StringName = &""
		if save_manager != null:
			var mp: Variant = save_manager.get("current_mounts_profile")
			if mp == null and save_manager.has_method("load_mounts_profile"):
				mp = save_manager.call("load_mounts_profile")
			if mp is Object:
				var raw_id: Variant = (mp as Object).get("equipped_ground_mount_id")
				if raw_id != null:
					selected_id = StringName(str(raw_id))

		if not selected_id.is_empty() and available_ground_ids.has(selected_id):
			var usable: bool = true
			if save_manager != null and save_manager.has_method("is_mount_owned"):
				usable = bool(save_manager.call("is_mount_owned", selected_id))
			if usable:
				return selected_id

		for mid: StringName in available_ground_ids:
			if save_manager == null or not save_manager.has_method("is_mount_owned") or bool(save_manager.call("is_mount_owned", mid)):
				return mid

		if save_manager != null and save_manager.has_method("is_standard_mode") and bool(save_manager.call("is_standard_mode")):
			return &""
		return available_ground_ids[0]


# =============================================================================
# Scene Controller & Refined Royal Glass Race HUD / Result Overlay
# =============================================================================
var rules: SoloRaceRules = SoloRaceRules.new()
var race_mode: String = RACE_MODE_SOLO
var aborted_no_mount: bool = false
var abort_message: String = ""
var rivals: Array[TailorRaceRival] = []
var prince_banner_post: Node3D = null
var current_place: int = 1
var player_stamina: RaceStamina = null
var stamina_bar: RaceStaminaBar = null
var mount_bumping: MountBumping = MountBumping.new()
var obstacles: RaceObstacles = null
var race_guide: RaceGuide = null
var rail_assist: RaceRailAssist = RaceRailAssist.new()

var _grounds: RoyalProvingGrounds = null
var _arches_by_cp: Dictionary = {}
var _mount_switching_blocked: bool = false
var _waiting_for_ready: bool = false
var _go_banner_timer: float = 0.0
var _last_countdown_shown: int = -1
var _tailor_cfg: Dictionary = {}
var _prince_tailor_tex: Texture2D = null
var _player_progress_m: float = -START_BEHIND_ARCH_M

var _spline_total_len: float = 1.0
var _arch0_spline_s: float = 0.0
var _gate_lap_s: Array[float] = [300.0, 600.0, 900.0]
var _prev_racer_xz: Vector2 = Vector2.ZERO
var _has_prev_racer_xz: bool = false
var _last_move_dir_xz: Vector2 = Vector2.ZERO
var _missed_wp_warning_timer: float = 0.0
var _is_off_course: bool = false
var _return_beacon: Node3D = null
var _prev_player_obstacle_s: float = -START_BEHIND_ARCH_M
var _prev_player_obstacle_lat: float = 0.0
var _prev_player_obstacle_y: float = 0.0
var _has_prev_player_obstacle_s: bool = false

var _font_serif: Font = null
var _font_sans: Font = null

var _canvas_layer: CanvasLayer = null
var _hud_root: Control = null
var _race_hud_panel: PanelContainer = null
var _place_lbl: Label = null
var _clock_lbl: Label = null
var _gate_lbl: Label = null
var _nav_lbl: Label = null
var _best_lbl: Label = null
var _hint_lbl: Label = null

var _countdown_panel: PanelContainer = null
var _countdown_lbl: Label = null

var _result_backdrop: ColorRect = null
var _result_title_lbl: Label = null
var _result_place_lbl: Label = null
var _result_prince_box: VBoxContainer = null
var _result_prince_frame: PanelContainer = null
var _result_prince_rect: TextureRect = null
var _result_prince_headline_lbl: Label = null
var _result_prince_count_lbl: Label = null
var _result_prince_level_lbl: Label = null
var _result_best_row: HBoxContainer = null
var _result_time_lbl: Label = null
var _result_best_lbl: Label = null
var _result_new_best_badge: PanelContainer = null
var _result_earned_lbl: Label = null
var _result_total_lbl: Label = null
var _btn_race_again: Button = null
var _btn_princes_crafts: Button = null
var _btn_main_menu: Button = null


func is_tailor_race() -> bool:
	return race_mode == RACE_MODE_TAILOR


func setup(grounds: RoyalProvingGrounds) -> void:
	_grounds = grounds
	if _grounds == null:
		return

	race_mode = _active_launch_mode
	_active_launch_mode = RACE_MODE_SOLO
	if is_tailor_race():
		_tailor_cfg = Progression.get_tailor_race_config()
		rules.configure_mode(RACE_MODE_TAILOR, 4, "tailor")
		if ResourceLoader.exists(PRINCE_TAILOR_ART_PATH):
			_prince_tailor_tex = ResourceLoader.load(PRINCE_TAILOR_ART_PATH) as Texture2D
	else:
		rules.configure_mode(RACE_MODE_SOLO, 1, "")

	_font_serif = ResourceLoader.load(FONT_SERIF_PATH) as Font
	_font_sans = ResourceLoader.load(FONT_SANS_PATH) as Font

	_arches_by_cp.clear()
	for ar: TrackSpeedArch3D in _grounds.checkpoint_arches:
		if ar != null and is_instance_valid(ar):
			_arches_by_cp[ar.checkpoint_index] = ar

	if _grounds.courtyard_sky_lift != null and is_instance_valid(_grounds.courtyard_sky_lift):
		_grounds.courtyard_sky_lift.lift_enabled = false

	_build_road_waypoints()
	_setup_race_obstacles()
	_build_return_beacon()
	if is_tailor_race():
		_setup_tailor_race_elements()
	_build_overlay_ui()
	_setup_race_guide()

	if _grounds.hud != null:
		_grounds.hud.set_solo_race_mode(true, "Tailor Race" if is_tailor_race() else "Solo Race")
		if not _grounds.hud.solo_race_restart_requested.is_connected(restart_race):
			_grounds.hud.solo_race_restart_requested.connect(restart_race)
		if not _grounds.hud.cursor_overlay_state_changed.is_connected(_on_hud_overlay_changed):
			_grounds.hud.cursor_overlay_state_changed.connect(_on_hud_overlay_changed)

	if not _mount_selected_ground_steed():
		aborted_no_mount = true
		var mode_name: String = "Tailor Race" if is_tailor_race() else "Solo Race"
		abort_message = "No owned ground mount available for %s. Returning to Main Menu." % mode_name
		clear_pending_solo_race_launch()
		if _race_hud_panel != null:
			_race_hud_panel.visible = false
		if _countdown_panel != null:
			_countdown_panel.visible = false
		if _grounds.hud != null:
			_grounds.hud.show_toast(abort_message, 3.0)
		_abort_to_main_menu.call_deferred()
		return

	_mount_switching_blocked = true
	restart_race(true)


func _setup_tailor_race_elements() -> void:
	if _grounds == null:
		return
	var arch0: TrackSpeedArch3D = _arches_by_cp.get(0, null) as TrackSpeedArch3D
	prince_banner_post = TailorRaceRival.build_prince_banner_post(arch0, _prince_tailor_tex)
	_grounds.add_child(prince_banner_post)

	var factors_raw: Variant = _tailor_cfg.get("rival_speed_factors", [0.95, 0.86, 0.76])
	var factors: Array[float] = [0.95, 0.86, 0.76]
	if factors_raw is Array and (factors_raw as Array).size() >= 3:
		factors = [
			float((factors_raw as Array)[0]),
			float((factors_raw as Array)[1]),
			float((factors_raw as Array)[2]),
		]
	var lanes_raw: Variant = _tailor_cfg.get("rival_lane_offsets_m", [-2.6, 0.9, 2.6])
	var lanes: Array[float] = [-2.6, 0.9, 2.6]
	if lanes_raw is Array and (lanes_raw as Array).size() >= 3:
		lanes = [
			float((lanes_raw as Array)[0]),
			float((lanes_raw as Array)[1]),
			float((lanes_raw as Array)[2]),
		]
	var var_amp: float = float(_tailor_cfg.get("speed_variation_amplitude", 0.03))
	var var_freq: float = float(_tailor_cfg.get("speed_variation_freq_hz", 0.14))

	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	var presets: Array[Dictionary] = TailorRaceRival.build_rival_presets()
	var phases: Array[float] = [0.0, 2.1, 4.2]

	rivals.clear()
	for i: int in range(3):
		var pr: Dictionary = presets[i]
		var mid: StringName = pr["mount_id"] as StringName
		var md: MountData = null
		if wdb != null and wdb.has_method("get_mount"):
			md = wdb.call("get_mount", mid) as MountData
		if md == null:
			md = ResourceLoader.load("res://data/mounts/%s.tres" % String(mid)) as MountData
		if md == null:
			continue
		var m_cfg: Dictionary = md.default_config.duplicate(true)
		var overrides: Dictionary = pr["mount_overrides"] as Dictionary
		for k: Variant in overrides.keys():
			m_cfg[k] = overrides[k]

		var rival: TailorRaceRival = TailorRaceRival.new()
		rival.name = "TailorRaceRival_%d" % i
		_grounds.add_child(rival)
		rival.configure_rival(
			i,
			String(pr["name"]),
			md,
			m_cfg,
			pr["profile"] as PrincessProfile,
			factors[i],
			lanes[i],
			phases[i],
			var_amp,
			var_freq
		)
		rival.apply_atmosphere_from_grounds(_grounds)
		rivals.append(rival)


func _setup_race_obstacles() -> void:
	_clear_race_obstacles()
	if _grounds == null or _grounds.spline_track == null:
		return
	obstacles = RaceObstacles.new()
	obstacles.name = "RaceObstacles"
	add_child(obstacles)
	obstacles.setup(_grounds.spline_track, _arch0_spline_s, _spline_total_len)


func _clear_race_obstacles() -> void:
	if obstacles != null and is_instance_valid(obstacles):
		obstacles.queue_free()
	obstacles = null


func _setup_race_guide() -> void:
	_clear_race_guide()
	if _grounds == null or _grounds.spline_track == null or _hud_root == null:
		return
	race_guide = RaceGuide.new()
	race_guide.name = "RaceGuide"
	add_child(race_guide)
	var arch0: TrackSpeedArch3D = _arches_by_cp.get(0, null) as TrackSpeedArch3D
	var arch0_pos: Vector3 = arch0.global_position if (arch0 != null and is_instance_valid(arch0)) else Vector3.ZERO
	race_guide.setup(_grounds.spline_track, arch0_pos, _hud_root, _font_serif, _font_sans, RaceGuide.CONFIG_PATH, _race_hud_panel)


func _clear_race_guide() -> void:
	if race_guide != null and is_instance_valid(race_guide):
		race_guide.set_all_visible(false)
		race_guide.queue_free()
	race_guide = null


func _exit_tree() -> void:
	_clear_player_stamina()
	if mount_bumping != null:
		mount_bumping.reset()
	_clear_race_obstacles()
	_clear_race_guide()


func _abort_to_main_menu() -> void:
	_clear_player_stamina()
	if mount_bumping != null:
		mount_bumping.reset()
	_clear_race_obstacles()
	_clear_race_guide()
	if _grounds != null and is_instance_valid(_grounds):
		_grounds._on_return_to_menu()


func _on_hud_overlay_changed(_is_open: bool) -> void:
	if _grounds != null and is_instance_valid(_grounds) and _grounds.active_racer != null and is_instance_valid(_grounds.active_racer):
		_grounds.active_racer.physics_frozen = should_freeze_racer()


func is_paused() -> bool:
	return _grounds != null and _grounds.hud != null and _grounds.hud.is_game_menu_or_settings_open()


func should_freeze_racer() -> bool:
	return aborted_no_mount or _waiting_for_ready or is_paused() or rules.state != SoloRaceRules.State.RACING


func is_input_blocked() -> bool:
	return aborted_no_mount or _waiting_for_ready or rules.is_input_blocked()


func is_mount_switching_blocked() -> bool:
	return _mount_switching_blocked


func is_result_open() -> bool:
	return _result_backdrop != null and _result_backdrop.visible


func is_waiting_for_ready() -> bool:
	return _waiting_for_ready


func _is_scene_ready_for_countdown() -> bool:
	if _grounds == null or not is_instance_valid(_grounds):
		return false
	if not _grounds.is_gpu_warmup_complete():
		return false
	if _grounds._warmup_curtain_fade_sec > 0.0:
		return false
	if RoyalLoadingScreen.is_active(get_tree()):
		return false
	return true


func _mount_selected_ground_steed() -> bool:
	if _grounds == null:
		return false
	var available_ground: Array[StringName] = []
	for r: RacerEntity in _grounds.all_racers:
		if r == null or not is_instance_valid(r):
			continue
		if RoyalProvingGrounds.GROUND_MOUNT_IDS.has(r.mount_id):
			available_ground.append(r.mount_id)
	var sm: Node = get_node_or_null("/root/SaveManager")
	var chosen_id: StringName = SoloRaceRules.resolve_ground_mount_id(sm, available_ground)
	if chosen_id.is_empty():
		return false
	_mount_switching_blocked = false
	var mounted_ok: bool = _grounds.whistle_and_mount_by_id(chosen_id)
	_mount_switching_blocked = true
	if not mounted_ok or _grounds.active_racer == null or not _grounds.active_racer.is_player_controlled:
		return false
	_apply_default_race_handling(_grounds.active_racer)
	return true


func _apply_default_race_handling(r: RacerEntity) -> void:
	if r == null:
		return
	if r.handling_profile != null:
		r.handling_profile.reset_tuning_multipliers()
	if player_stamina == null or player_stamina.mount_id != r.mount_id:
		player_stamina = RaceStamina.new(r.mount_id)
	var gloco: GroundLocomotionController = r.locomotion as GroundLocomotionController
	if gloco != null:
		gloco.race_stamina = player_stamina
	if stamina_bar != null:
		stamina_bar.set_unlock_fraction(player_stamina.unlock_fraction)


func _clear_player_stamina() -> void:
	if _grounds != null and is_instance_valid(_grounds):
		for r: RacerEntity in _grounds.all_racers:
			if r != null and is_instance_valid(r) and r.locomotion is GroundLocomotionController:
				(r.locomotion as GroundLocomotionController).race_stamina = null
		if _grounds.active_racer != null and is_instance_valid(_grounds.active_racer) and _grounds.active_racer.locomotion is GroundLocomotionController:
			(_grounds.active_racer.locomotion as GroundLocomotionController).race_stamina = null
	player_stamina = null


func _build_road_waypoints() -> void:
	if _grounds == null or _grounds.spline_track == null or _grounds.spline_track.curve == null:
		return
	var st: TrackSplineRibbon3D = _grounds.spline_track
	_spline_total_len = maxf(1.0, st.get_total_length_m())

	var arch0: TrackSpeedArch3D = _arches_by_cp.get(0, null) as TrackSpeedArch3D
	var arch1: TrackSpeedArch3D = _arches_by_cp.get(1, null) as TrackSpeedArch3D
	var arch2: TrackSpeedArch3D = _arches_by_cp.get(2, null) as TrackSpeedArch3D
	if arch0 == null or arch1 == null or arch2 == null:
		return

	_arch0_spline_s = float(st.project_world_point(arch0.global_position).get("progress_01", 0.0)) * _spline_total_len
	var s1: float = float(st.project_world_point(arch1.global_position).get("progress_01", 0.33)) * _spline_total_len
	var s2: float = float(st.project_world_point(arch2.global_position).get("progress_01", 0.66)) * _spline_total_len

	var lap_s1: float = fposmod(s1 - _arch0_spline_s, _spline_total_len)
	var lap_s2: float = fposmod(s2 - _arch0_spline_s, _spline_total_len)
	_gate_lap_s = [lap_s1, lap_s2, _spline_total_len]

	var seg_bounds: Array[Vector2] = [
		Vector2(0.0, lap_s1),
		Vector2(lap_s1, lap_s2),
		Vector2(lap_s2, _spline_total_len),
	]
	var wps: Array[Dictionary] = []
	var seg_ends: Array[int] = [0, 0, 0]

	for seg_i: int in range(3):
		var a_s: float = seg_bounds[seg_i].x + ARCH_MARGIN_M
		var b_s: float = seg_bounds[seg_i].y - ARCH_MARGIN_M
		if b_s > a_s + 5.0:
			var count: int = maxi(2, int(floorf((b_s - a_s) / WAYPOINT_SPACING_M)) + 1)
			for k: int in range(count):
				var frac: float = float(k) / float(maxi(1, count - 1))
				var ls: float = lerpf(a_s, b_s, frac)
				var p_ws: Vector3 = _sample_spline_world_at_lap_s(ls)
				wps.append({
					"pos_xz": Vector2(p_ws.x, p_ws.z),
					"pos_ws": p_ws,
					"lap_s": ls,
					"segment": seg_i,
				})
		seg_ends[seg_i] = wps.size()

	rules.configure_waypoints(wps, seg_ends)


func _sample_spline_world_at_lap_s(lap_s: float) -> Vector3:
	if _grounds == null or _grounds.spline_track == null or _grounds.spline_track.curve == null:
		return Vector3.ZERO
	var st: TrackSplineRibbon3D = _grounds.spline_track
	var d_spline: float = fposmod(_arch0_spline_s + lap_s, _spline_total_len)
	var p_local: Vector3 = st.curve.sample_baked(d_spline, true)
	var p_ws: Vector3 = st.to_global(p_local)
	p_ws.y = RoyalProvingGrounds.sample_terrain_height(p_ws.x, p_ws.z)
	return p_ws


func _build_return_beacon() -> void:
	if _grounds == null:
		return
	_return_beacon = Node3D.new()
	_return_beacon.name = "SoloRaceReturnBeacon"
	_return_beacon.visible = false
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.84, 0.32, 0.72)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	TrackKitBuilder.add_torus(_return_beacon, 2.2, 2.6, Vector3(0.0, 0.35, 0.0), Vector3.ZERO, mat, 28)
	TrackKitBuilder.add_torus(_return_beacon, 1.4, 1.7, Vector3(0.0, 1.8, 0.0), Vector3.ZERO, mat, 24)
	_grounds.add_child(_return_beacon)


func _place_racer_at_start_line() -> void:
	if _grounds == null or _grounds.active_racer == null:
		return
	var start_pos: Vector3 = Vector3(6.0, RoyalProvingGrounds.sample_terrain_height(6.0, -25.0) + 0.12, -25.0)
	var fwd_dir: Vector3 = Vector3(-1.0, 0.0, 0.0)
	var p_lane: float = float(_tailor_cfg.get("player_lane_offset_m", -0.9)) if is_tailor_race() else 0.0

	if _grounds.spline_track != null and _grounds.spline_track.curve != null and _spline_total_len > 0.01:
		var sample: Dictionary = TailorRaceRival.sample_road_frame(_grounds.spline_track, fposmod(_arch0_spline_s, _spline_total_len), _spline_total_len)
		var center_ws: Vector3 = sample["center_ws"] as Vector3
		var tangent_ws: Vector3 = sample["tangent_ws"] as Vector3
		var right_ws: Vector3 = sample["right_ws"] as Vector3
		var tang_flat: Vector3 = Vector3(tangent_ws.x, 0.0, tangent_ws.z)
		if tang_flat.length_squared() > 1e-4:
			fwd_dir = tang_flat.normalized()
		var right_flat: Vector3 = Vector3(right_ws.x, 0.0, right_ws.z)
		right_flat = right_flat.normalized() if right_flat.length_squared() > 1e-4 else fwd_dir.cross(Vector3.UP).normalized()
		var grid_p: Vector3 = center_ws - fwd_dir * START_BEHIND_ARCH_M + right_flat * p_lane
		start_pos = Vector3(grid_p.x, RoyalProvingGrounds.sample_terrain_height(grid_p.x, grid_p.z) + 0.12, grid_p.z)
	else:
		var arch0: TrackSpeedArch3D = _arches_by_cp.get(0, null) as TrackSpeedArch3D
		if arch0 != null and is_instance_valid(arch0):
			var raw_fwd: Vector3 = -arch0.global_transform.basis.z
			raw_fwd.y = 0.0
			if raw_fwd.length_squared() > 0.001:
				fwd_dir = raw_fwd.normalized()
			var back_p: Vector3 = arch0.global_position - fwd_dir * START_BEHIND_ARCH_M
			if is_tailor_race():
				var arch_right: Vector3 = arch0.global_transform.basis.x
				arch_right.y = 0.0
				if arch_right.length_squared() > 0.001:
					arch_right = arch_right.normalized()
				back_p += arch_right * p_lane
			start_pos = Vector3(back_p.x, RoyalProvingGrounds.sample_terrain_height(back_p.x, back_p.z) + 0.12, back_p.z)

	var start_yaw: float = atan2(-fwd_dir.x, -fwd_dir.z)
	var r: RacerEntity = _grounds.active_racer
	r.global_position = start_pos
	r.global_rotation = Vector3(0.0, start_yaw, 0.0)
	r.velocity = Vector3.ZERO
	r.reset_visual_pose()
	r.finish_vault_immediately()
	if r.locomotion != null:
		r.locomotion.reset_state()
	if _grounds.camera_rig != null:
		_grounds.camera_rig.bind_racer(r, true)
	_prev_racer_xz = Vector2(start_pos.x, start_pos.z)
	_has_prev_racer_xz = true
	_last_move_dir_xz = Vector2(fwd_dir.x, fwd_dir.z).normalized()


func restart_race(wait_for_scene_ready: bool = false) -> void:
	if _grounds == null or aborted_no_mount:
		return
	_set_result_visible(false)
	if _grounds.combat_controller != null and is_instance_valid(_grounds.combat_controller):
		_grounds.combat_controller.clear_target_lock()
	_place_racer_at_start_line()
	_apply_default_race_handling(_grounds.active_racer)
	if player_stamina != null:
		player_stamina.reset()
	if mount_bumping != null:
		mount_bumping.reset()
	if obstacles != null:
		obstacles.reset_hit_state()
		obstacles.prepare_race_run()
	if rail_assist != null:
		rail_assist.reset()
	if race_guide != null:
		race_guide.reset_state()
	_prev_player_obstacle_s = -START_BEHIND_ARCH_M
	_prev_player_obstacle_lat = 0.0
	_prev_player_obstacle_y = 0.0
	_has_prev_player_obstacle_s = false
	rules.start_countdown(COUNTDOWN_DURATION_SEC)
	_waiting_for_ready = wait_for_scene_ready and not _is_scene_ready_for_countdown()
	_go_banner_timer = 0.0
	_last_countdown_shown = -1
	_missed_wp_warning_timer = 0.0
	_is_off_course = false
	_player_progress_m = -START_BEHIND_ARCH_M
	current_place = -1 if is_tailor_race() else 1
	if _return_beacon != null:
		_return_beacon.visible = false
	if race_guide != null:
		race_guide.set_all_visible(false)

	if is_tailor_race():
		for i: int in range(rivals.size()):
			var rv: TailorRaceRival = rivals[i]
			if rv != null and is_instance_valid(rv):
				var lead_m: float = RIVAL_START_LEAD_M[i] if i < RIVAL_START_LEAD_M.size() else 2.0
				var rv_start_s: float = minf(-0.8, -START_BEHIND_ARCH_M + lead_m)
				rv.reset_to_start(rv_start_s, _grounds.spline_track, _arch0_spline_s, _spline_total_len)

	if _grounds.active_racer != null:
		_grounds.active_racer.input_blocked = true
		_grounds.active_racer.physics_frozen = true
		_grounds.active_racer.velocity = Vector3.ZERO

	var rd: Node = get_node_or_null("/root/RaceDirector")
	if rd != null and rd.has_method("start_race"):
		rd.call("start_race", &"royal_proving_grounds_tailor" if is_tailor_race() else &"royal_proving_grounds_solo", 1)

	_refresh_race_hud()
	_refresh_countdown_banner()


func _is_crossing_arch_forward(racer: RacerEntity, arch: TrackSpeedArch3D) -> bool:
	if racer == null or arch == null:
		return true
	var arch_fwd: Vector3 = -arch.global_transform.basis.z
	var arch_fwd_xz: Vector2 = Vector2(arch_fwd.x, arch_fwd.z)
	if arch_fwd_xz.length_squared() < 1e-5:
		return true
	arch_fwd_xz = arch_fwd_xz.normalized()

	var move_xz: Vector2 = Vector2.ZERO
	if _has_prev_racer_xz:
		var curr_xz: Vector2 = Vector2(racer.global_position.x, racer.global_position.z)
		var disp: Vector2 = curr_xz - _prev_racer_xz
		if disp.length_squared() > 0.0004:
			move_xz = disp.normalized()
	if move_xz.length_squared() < 0.01:
		var vel_xz: Vector2 = Vector2(racer.velocity.x, racer.velocity.z)
		if vel_xz.length_squared() > 0.04:
			move_xz = vel_xz.normalized()
	if move_xz.length_squared() < 0.01 and _last_move_dir_xz.length_squared() > 0.01:
		move_xz = _last_move_dir_xz.normalized()
	if move_xz.length_squared() < 0.01:
		var rf: Vector3 = -racer.global_transform.basis.z
		var rf_xz: Vector2 = Vector2(rf.x, rf.z)
		if rf_xz.length_squared() > 1e-5:
			move_xz = rf_xz.normalized()
	if move_xz.length_squared() < 0.01:
		return true
	return move_xz.dot(arch_fwd_xz) > 0.15


func handle_arch_crossed(racer: RacerEntity, cp_idx: int) -> void:
	if _grounds == null or aborted_no_mount or racer != _grounds.active_racer:
		return
	if is_paused() or _waiting_for_ready:
		return
	var arch: TrackSpeedArch3D = _arches_by_cp.get(cp_idx, null) as TrackSpeedArch3D
	var is_fwd: bool = _is_crossing_arch_forward(racer, arch)
	var res: Dictionary = rules.on_arch_crossed(cp_idx, is_fwd)
	if not bool(res.get("accepted", false)):
		var reason: String = String(res.get("reason", ""))
		if reason == "missed_waypoints":
			_missed_wp_warning_timer = 3.0
			if _grounds.hud != null:
				_grounds.hud.show_toast("Missed road checkpoint! Go back to the road marker.", 2.6)
		elif reason == "wrong_direction":
			if _grounds.hud != null:
				_grounds.hud.show_toast("Wrong direction through gate! Turn around.", 2.2)
		_refresh_race_hud()
		return

	if bool(res.get("finished", false)):
		_finish_race()
	else:
		var step_done: int = int(res.get("gate_step", 0))
		if _grounds.hud != null:
			if step_done == 1:
				_grounds.hud.show_toast("Gate 1 / 3 Cleared  •  Ride to Gate 2!", 2.0)
			elif step_done == 2:
				_grounds.hud.show_toast("Gate 2 / 3 Cleared  •  Final Stretch to the Finish Arch!", 2.2)
		_refresh_race_hud()


func _finish_race() -> void:
	if _grounds == null:
		return
	if mount_bumping != null:
		mount_bumping.reset()
	if _return_beacon != null:
		_return_beacon.visible = false
	if race_guide != null:
		race_guide.set_all_visible(false)
	if _grounds.combat_controller != null and is_instance_valid(_grounds.combat_controller):
		_grounds.combat_controller.clear_target_lock()
	if _grounds.active_racer != null:
		_grounds.active_racer.input_blocked = true
		_grounds.active_racer.physics_frozen = true
		_grounds.active_racer.velocity = Vector3.ZERO
		if _grounds.active_racer.locomotion != null:
			_grounds.active_racer.locomotion.reset_state()
		_grounds.active_racer.reset_visual_pose()

	var sm: Node = get_node_or_null("/root/SaveManager")
	var prog: Progression = null
	if sm != null:
		prog = sm.get("current_progression") as Progression
		if prog == null and sm.has_method("load_progression"):
			prog = sm.call("load_progression") as Progression
	if prog == null:
		prog = Progression.new()

	var final_place: int = Progression.get_solo_race_place()
	if is_tailor_race():
		var player_finish_s: float = _compute_player_finish_progress_m()
		_player_progress_m = player_finish_s
		var r_prog: Array[float] = []
		var r_fin: Array[bool] = []
		for rv: TailorRaceRival in rivals:
			if rv != null and is_instance_valid(rv):
				r_prog.append(rv.lap_s)
				r_fin.append(rv.finished)
				rv.stop_at_finish()
		final_place = SoloRaceRules.compute_final_place_by_progress(player_finish_s, r_prog, r_fin)
		current_place = final_place

	var payout: Dictionary = rules.settle_finish_payout(prog, final_place)
	if bool(payout.get("paid", false)) and sm != null and sm.has_method("save_progression"):
		sm.call("save_progression", prog)

	var rd: Node = get_node_or_null("/root/RaceDirector")
	if rd != null and rd.has_method("set_race_state"):
		rd.call("set_race_state", RaceDirector.RaceState.FINISHED)

	_show_result_modal(payout)


func _physics_process(delta: float) -> void:
	if _grounds == null or aborted_no_mount or not _grounds._build_complete or _grounds._is_exiting_to_menu:
		return
	if _grounds.active_racer == null or not is_instance_valid(_grounds.active_racer):
		return
	if is_paused() or _waiting_for_ready or not rules.is_racing():
		return
	var curr_xz: Vector2 = Vector2(_grounds.active_racer.global_position.x, _grounds.active_racer.global_position.z)
	if not _has_prev_racer_xz:
		_prev_racer_xz = curr_xz
		_has_prev_racer_xz = true
	var disp: Vector2 = curr_xz - _prev_racer_xz
	if disp.length_squared() > 0.0004:
		_last_move_dir_xz = disp.normalized()
	rules.update_position_xz(_prev_racer_xz, curr_xz, WAYPOINT_RADIUS_M)
	_prev_racer_xz = curr_xz
	if obstacles != null and _grounds.spline_track != null:
		var r_pos: Vector3 = _grounds.active_racer.global_position
		var hint_s: float = _prev_player_obstacle_s if _has_prev_player_obstacle_s else NAN
		var r_coords: Dictionary = RaceObstacles.compute_road_coords(_grounds.spline_track, _arch0_spline_s, _spline_total_len, r_pos, hint_s)
		var cur_obs_s: float = float(r_coords["lap_s"])
		var cur_obs_lat: float = float(r_coords["lateral_m"])
		var prev_obs_s: float = _prev_player_obstacle_s if _has_prev_player_obstacle_s else cur_obs_s
		var prev_obs_lat: float = _prev_player_obstacle_lat if _has_prev_player_obstacle_s else cur_obs_lat
		var prev_obs_y: float = _prev_player_obstacle_y if _has_prev_player_obstacle_s else r_pos.y
		_prev_player_obstacle_s = cur_obs_s
		_prev_player_obstacle_lat = cur_obs_lat
		_prev_player_obstacle_y = r_pos.y
		_has_prev_player_obstacle_s = true
		var hit_res: Dictionary = obstacles.check_racer_hit("player", prev_obs_s, cur_obs_s, cur_obs_lat, r_pos.y, prev_obs_lat, prev_obs_y)
		if bool(hit_res.get("hit", false)):
			var gloco_hit: GroundLocomotionController = _grounds.active_racer.locomotion as GroundLocomotionController
			if gloco_hit != null:
				var keep_f: float = RaceObstacles.scaled_keep_factor(float(hit_res.get("speed_keep_factor", 0.60)), _grounds.active_racer.mount_id)
				gloco_hit.apply_obstacle_stumble(keep_f, float(hit_res.get("duration_sec", 1.0)))
	if player_stamina != null:
		if is_tailor_race():
			var r_progs: Array[float] = []
			for rv: TailorRaceRival in rivals:
				if rv != null and is_instance_valid(rv) and not rv.finished:
					r_progs.append(rv.lap_s)
			player_stamina.drafting = RaceStamina.is_drafting(_player_progress_m, r_progs, player_stamina.draft_range_m)
		else:
			player_stamina.drafting = false
	if is_tailor_race() and mount_bumping != null:
		mount_bumping.step_race(delta, rules.is_racing(), _grounds.active_racer, rivals)
	if rail_assist != null and _grounds.spline_track != null:
		var sm_ra: Node = get_node_or_null("/root/SaveManager")
		var ra_on: bool = bool(sm_ra.get("race_rail_assist_enabled")) if sm_ra != null else false
		var r_ent: RacerEntity = _grounds.active_racer
		var ra_in: Dictionary = r_ent.external_input_state if r_ent.use_external_input else r_ent._gather_live_input_state()
		rail_assist.step_assist(
			delta,
			ra_on,
			rules.is_racing(),
			is_paused(),
			r_ent,
			_grounds.spline_track,
			_arch0_spline_s,
			_spline_total_len,
			ra_in
		)


func _process(delta: float) -> void:
	if _grounds == null or aborted_no_mount or not _grounds._build_complete or _grounds._is_exiting_to_menu:
		return

	if _waiting_for_ready:
		if _is_scene_ready_for_countdown():
			_waiting_for_ready = false
		else:
			_refresh_countdown_banner()
			_refresh_race_hud()
			return

	var paused: bool = is_paused()
	var step_res: Dictionary = rules.step(delta, paused)

	if bool(step_res.get("started_racing", false)):
		_go_banner_timer = GO_BANNER_DURATION_SEC
		if _grounds.active_racer != null:
			_grounds.active_racer.physics_frozen = paused
			_prev_racer_xz = Vector2(_grounds.active_racer.global_position.x, _grounds.active_racer.global_position.z)
			_has_prev_racer_xz = true
		var rd: Node = get_node_or_null("/root/RaceDirector")
		if rd != null and rd.has_method("set_race_state"):
			rd.call("set_race_state", RaceDirector.RaceState.RACING)

	if _go_banner_timer > 0.0 and not paused:
		_go_banner_timer = maxf(0.0, _go_banner_timer - delta)
	if _missed_wp_warning_timer > 0.0 and not paused:
		_missed_wp_warning_timer = maxf(0.0, _missed_wp_warning_timer - delta)

	if _return_beacon != null and _return_beacon.visible:
		_return_beacon.rotation.y += delta * 1.8

	if is_tailor_race():
		var base_top_spd: float = 19.2
		if _grounds.active_racer != null and _grounds.active_racer.handling_profile != null:
			base_top_spd = _grounds.active_racer.handling_profile.top_speed_mps
		var is_race_active: bool = rules.is_racing()
		var rival_s_snapshot: Array[float] = []
		for rv: TailorRaceRival in rivals:
			rival_s_snapshot.append(rv.lap_s if (rv != null and is_instance_valid(rv)) else -999.0)
		for idx: int in range(rivals.size()):
			var rv: TailorRaceRival = rivals[idx]
			if rv != null and is_instance_valid(rv):
				var others: Array[float] = [_player_progress_m]
				for j: int in range(rivals.size()):
					if j != idx and rivals[j] != null and is_instance_valid(rivals[j]) and not rivals[j].finished:
						others.append(rival_s_snapshot[j])
				rv.step_rival(delta, is_race_active, paused, rules.elapsed_sec, base_top_spd, _grounds.spline_track, _arch0_spline_s, _spline_total_len, others, obstacles)

	_refresh_countdown_banner()
	_refresh_race_hud()
	_update_race_guide(delta, paused)


func _update_race_guide(delta: float, paused: bool) -> void:
	if race_guide == null or not is_instance_valid(race_guide):
		return
	var sm: Node = get_node_or_null("/root/SaveManager")
	var guide_on: bool = bool(sm.get("race_guide_enabled")) if sm != null else false
	var show_now: bool = (
		(not is_result_open())
		and (not aborted_no_mount)
		and (not _waiting_for_ready)
		and (not paused)
		and (rules.state == SoloRaceRules.State.COUNTDOWN or rules.state == SoloRaceRules.State.RACING)
	)
	var expected_cp: int = rules.get_expected_arch_index()
	var next_arch: TrackSpeedArch3D = _arches_by_cp.get(expected_cp, null) as TrackSpeedArch3D
	var gate_short: String = "FINISH"
	if expected_cp == 1:
		gate_short = "GATE 1"
	elif expected_cp == 2:
		gate_short = "GATE 2"
	var cam: Camera3D = null
	if _grounds != null and _grounds.camera_rig != null:
		cam = _grounds.camera_rig.camera
	var lap_s: float = _player_progress_m
	if _grounds != null and _grounds.active_racer != null and _grounds.spline_track != null:
		var coords: Dictionary = RaceObstacles.compute_road_coords(
			_grounds.spline_track, _arch0_spline_s, _spline_total_len, _grounds.active_racer.global_position, _prev_player_obstacle_s if _has_prev_player_obstacle_s else NAN
		)
		lap_s = float(coords["lap_s"])
	race_guide.update_guide(
		delta,
		guide_on,
		show_now,
		rules.is_racing(),
		paused,
		_grounds.active_racer if _grounds != null else null,
		cam,
		_grounds.spline_track if _grounds != null else null,
		_arch0_spline_s,
		_spline_total_len,
		lap_s,
		next_arch,
		gate_short,
		rivals,
		expected_cp == 0
	)


func _input(event: InputEvent) -> void:
	if _grounds == null or not _grounds._build_complete or _grounds._is_exiting_to_menu:
		return
	if not is_result_open():
		return

	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_ESCAPE:
				_on_main_menu_pressed()
			elif ke.keycode == KEY_LEFT or ke.keycode == KEY_UP:
				_cycle_result_focus(-1)
			elif ke.keycode == KEY_TAB or ke.keycode == KEY_DOWN or ke.keycode == KEY_RIGHT:
				_cycle_result_focus(1)
			elif ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER or ke.keycode == KEY_SPACE:
				_activate_focused_result_button()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_B:
				_on_main_menu_pressed()
			elif jb.button_index == JOY_BUTTON_A:
				_activate_focused_result_button()
			elif jb.button_index == JOY_BUTTON_DPAD_LEFT or jb.button_index == JOY_BUTTON_DPAD_UP:
				_cycle_result_focus(-1)
			elif jb.button_index == JOY_BUTTON_DPAD_RIGHT or jb.button_index == JOY_BUTTON_DPAD_DOWN:
				_cycle_result_focus(1)
		get_viewport().set_input_as_handled()
		return


func _get_result_buttons() -> Array[Button]:
	var out: Array[Button] = []
	for b: Button in [_btn_race_again, _btn_princes_crafts, _btn_main_menu]:
		if b != null and b.visible:
			out.append(b)
	return out


func _cycle_result_focus(step_dir: int) -> void:
	var btns: Array[Button] = _get_result_buttons()
	if btns.is_empty():
		return
	var cur_idx: int = -1
	for i: int in range(btns.size()):
		if btns[i].has_focus():
			cur_idx = i
			break
	var next_idx: int = 0 if cur_idx < 0 else posmod(cur_idx + step_dir, btns.size())
	btns[next_idx].grab_focus()


func _activate_focused_result_button() -> void:
	if _btn_main_menu != null and _btn_main_menu.visible and _btn_main_menu.has_focus():
		_on_main_menu_pressed()
	elif _btn_princes_crafts != null and _btn_princes_crafts.visible and _btn_princes_crafts.has_focus():
		_on_princes_crafts_pressed()
	else:
		_on_race_again_pressed()


func _refresh_countdown_banner() -> void:
	if _countdown_panel == null or _countdown_lbl == null:
		return
	if _waiting_for_ready or aborted_no_mount:
		_countdown_panel.visible = false
		return
	if rules.state == SoloRaceRules.State.COUNTDOWN:
		var num: int = rules.get_countdown_display_number()
		_countdown_panel.visible = true
		_countdown_panel.modulate.a = 1.0
		if num != _last_countdown_shown:
			_last_countdown_shown = num
			_countdown_lbl.text = str(num)
			_countdown_lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	elif _go_banner_timer > 0.0 and rules.state == SoloRaceRules.State.RACING:
		_countdown_panel.visible = true
		_countdown_lbl.text = "GO!"
		_countdown_lbl.add_theme_color_override("font_color", Color(0.56, 0.98, 0.72, 1.0))
		_countdown_panel.modulate.a = clampf(_go_banner_timer / 0.35, 0.0, 1.0)
	else:
		_countdown_panel.visible = false


func _project_xz_onto_road_range(pos_xz: Vector2, s_lo: float, s_hi: float) -> Dictionary:
	var best_s: float = clampf(s_lo, s_lo, s_hi)
	var best_d2: float = 1e18
	if _grounds == null or _grounds.spline_track == null or _spline_total_len <= 0.01:
		return {"s": best_s, "dist_sq": best_d2}

	var st: TrackSplineRibbon3D = _grounds.spline_track
	var pts: PackedVector3Array = st.get("_sampled_points") as PackedVector3Array
	var cum: PackedFloat32Array = st.get("_sampled_cum_dist") as PackedFloat32Array
	if pts != null and pts.size() >= 2 and cum != null and cum.size() == pts.size():
		var seg_count: int = pts.size() - 1
		for i: int in range(seg_count):
			var d0: float = cum[i]
			var d1: float = cum[i + 1]
			var seg_len: float = d1 - d0
			if seg_len <= 1e-4:
				continue
			var ls0: float = fposmod(d0 - _arch0_spline_s, _spline_total_len)
			var candidates: Array[float] = [ls0]
			if s_lo < 0.0 and ls0 >= _spline_total_len + s_lo - seg_len - 1.0:
				candidates.append(ls0 - _spline_total_len)
			if s_hi > _spline_total_len and ls0 <= s_hi - _spline_total_len + 1.0:
				candidates.append(ls0 + _spline_total_len)

			var a_ws: Vector3 = st.to_global(pts[i])
			var b_ws: Vector3 = st.to_global(pts[i + 1])
			var a_xz: Vector2 = Vector2(a_ws.x, a_ws.z)
			var b_xz: Vector2 = Vector2(b_ws.x, b_ws.z)
			var ab: Vector2 = b_xz - a_xz
			var ab2: float = maxf(1e-6, ab.length_squared())

			for base_ls: float in candidates:
				var end_ls: float = base_ls + seg_len
				if end_ls < s_lo or base_ls > s_hi:
					continue
				var t_min: float = clampf((s_lo - base_ls) / seg_len, 0.0, 1.0)
				var t_max: float = clampf((s_hi - base_ls) / seg_len, 0.0, 1.0)
				var t: float = clampf((pos_xz - a_xz).dot(ab) / ab2, t_min, t_max)
				var c_xz: Vector2 = a_xz + ab * t
				var d2: float = pos_xz.distance_squared_to(c_xz)
				if d2 < best_d2:
					best_d2 = d2
					best_s = base_ls + seg_len * t
		return {"s": best_s, "dist_sq": best_d2}

	var steps: int = maxi(8, int(ceilf((s_hi - s_lo) / 2.0)))
	for i: int in range(steps):
		var s0: float = lerpf(s_lo, s_hi, float(i) / float(steps))
		var s1: float = lerpf(s_lo, s_hi, float(i + 1) / float(steps))
		var p0: Vector3 = _sample_spline_world_at_lap_s(s0)
		var p1: Vector3 = _sample_spline_world_at_lap_s(s1)
		var a_xz: Vector2 = Vector2(p0.x, p0.z)
		var b_xz: Vector2 = Vector2(p1.x, p1.z)
		var ab: Vector2 = b_xz - a_xz
		var ab2: float = maxf(1e-6, ab.length_squared())
		var t: float = clampf((pos_xz - a_xz).dot(ab) / ab2, 0.0, 1.0)
		var d2: float = pos_xz.distance_squared_to(a_xz + ab * t)
		if d2 < best_d2:
			best_d2 = d2
			best_s = lerpf(s0, s1, t)
	return {"s": best_s, "dist_sq": best_d2}


func _compute_player_finish_progress_m() -> float:
	if _grounds == null or _grounds.active_racer == null:
		return _spline_total_len
	var r_xz: Vector2 = Vector2(_grounds.active_racer.global_position.x, _grounds.active_racer.global_position.z)
	var lo: float = maxf(0.0, _spline_total_len - 45.0)
	var hi: float = _spline_total_len + 12.0
	var proj: Dictionary = _project_xz_onto_road_range(r_xz, lo, hi)
	return minf(_spline_total_len, float(proj["s"]))


func _compute_road_navigation(r_pos: Vector3) -> Dictionary:
	var expected_cp: int = rules.get_expected_arch_index()
	var target_arch: TrackSpeedArch3D = _arches_by_cp.get(expected_cp, null) as TrackSpeedArch3D
	var fallback_target: Vector3 = target_arch.global_position if (target_arch != null and is_instance_valid(target_arch)) else r_pos
	var fallback_dist: float = Vector2(fallback_target.x - r_pos.x, fallback_target.z - r_pos.z).length()

	if _grounds == null or _grounds.spline_track == null or _grounds.spline_track.curve == null or rules.gate_step >= _gate_lap_s.size():
		return {
			"guide_ws": fallback_target,
			"dist_m": fallback_dist,
			"off_course": false,
			"return_ws": fallback_target,
		}

	var r_xz: Vector2 = Vector2(r_pos.x, r_pos.z)
	var gate_idx: int = clampi(rules.gate_step, 0, _gate_lap_s.size() - 1)
	var seg_start_s: float = 0.0 if gate_idx == 0 else _gate_lap_s[gate_idx - 1]
	var gate_s: float = _gate_lap_s[gate_idx]

	var search_lo: float = seg_start_s
	var search_hi: float = gate_s
	var next_wp: Dictionary = rules.get_next_required_waypoint()
	var has_pending_wp: bool = not next_wp.is_empty()
	if has_pending_wp:
		var wp_s: float = float(next_wp["lap_s"])
		var prev_s: float = seg_start_s
		if rules.next_wp_index > 0 and int(rules.waypoints[rules.next_wp_index - 1]["segment"]) == gate_idx:
			prev_s = float(rules.waypoints[rules.next_wp_index - 1]["lap_s"])
		search_lo = (-15.0 if (gate_idx == 0 and prev_s <= 0.1) else maxf(0.0, prev_s - 25.0))
		search_hi = minf(gate_s, wp_s + 25.0)
	else:
		search_lo = maxf(seg_start_s, gate_s - 65.0)
		search_hi = gate_s

	var proj: Dictionary = _project_xz_onto_road_range(r_xz, search_lo, search_hi)
	var best_s: float = float(proj["s"])
	var best_d2: float = float(proj["dist_sq"])
	if gate_idx == 0 and rules.next_wp_index == 0:
		var arch_frame: Dictionary = TailorRaceRival.sample_road_frame(_grounds.spline_track, fposmod(_arch0_spline_s, _spline_total_len), _spline_total_len)
		var c0: Vector3 = arch_frame["center_ws"] as Vector3
		var t0: Vector3 = arch_frame["tangent_ws"] as Vector3
		var f0_xz: Vector2 = Vector2(t0.x, t0.z)
		if f0_xz.length_squared() > 1e-5:
			f0_xz = f0_xz.normalized()
			var rel_xz: Vector2 = r_xz - Vector2(c0.x, c0.z)
			var signed_s: float = rel_xz.dot(f0_xz)
			var lat_s: float = absf(rel_xz.cross(f0_xz))
			if signed_s <= 0.0 and signed_s >= -20.0 and lat_s <= 18.0:
				best_s = signed_s
				best_d2 = lat_s * lat_s
	var lat_dist: float = sqrt(best_d2)

	var off_course: bool = false
	var return_ws: Vector3 = fallback_target
	if has_pending_wp:
		return_ws = next_wp["pos_ws"] as Vector3
		var skipped_to_arch: bool = (target_arch != null and r_xz.distance_to(Vector2(target_arch.global_position.x, target_arch.global_position.z)) < 26.0 and lat_dist > 22.0)
		if lat_dist > 30.0 or skipped_to_arch or _missed_wp_warning_timer > 0.0:
			off_course = true

	if off_course:
		var dist_to_wp: float = r_xz.distance_to(Vector2(return_ws.x, return_ws.z))
		return {
			"guide_ws": return_ws,
			"dist_m": dist_to_wp,
			"off_course": true,
			"return_ws": return_ws,
			"progress_m": best_s,
		}

	var road_dist_m: float = maxf(0.0, gate_s - best_s)
	var lookahead_s: float = minf(gate_s, best_s + LOOKAHEAD_M)
	var guide_ws: Vector3 = fallback_target if (road_dist_m <= LOOKAHEAD_M and not has_pending_wp) else _sample_spline_world_at_lap_s(lookahead_s)
	return {
		"guide_ws": guide_ws,
		"dist_m": road_dist_m,
		"off_course": false,
		"return_ws": return_ws,
		"progress_m": best_s,
	}


func _update_live_place(progress_m: float) -> void:
	if not is_tailor_race():
		current_place = 1
		return
	_player_progress_m = progress_m
	if not rules.is_racing():
		return
	var r_prog: Array[float] = []
	var r_fin: Array[bool] = []
	for rv: TailorRaceRival in rivals:
		if rv != null and is_instance_valid(rv):
			r_prog.append(rv.lap_s)
			r_fin.append(rv.finished)
	current_place = SoloRaceRules.compute_live_place(_player_progress_m, r_prog, r_fin, current_place, PLACE_HYSTERESIS_M)


func _refresh_race_hud() -> void:
	if _race_hud_panel == null:
		return
	_race_hud_panel.visible = (not is_result_open()) and (not aborted_no_mount)
	if stamina_bar != null:
		var show_bar: bool = (not is_result_open()) and (not aborted_no_mount) and (not is_paused()) and (not _waiting_for_ready) and (rules.state == SoloRaceRules.State.COUNTDOWN or rules.state == SoloRaceRules.State.RACING)
		stamina_bar.visible = show_bar
		if show_bar and player_stamina != null:
			stamina_bar.set_state(player_stamina.fill, player_stamina.locked, player_stamina.sprinting, player_stamina.drafting)
	if not _race_hud_panel.visible:
		return

	if _clock_lbl != null:
		_clock_lbl.text = SoloRaceRules.format_time(rules.elapsed_sec)

	var expected_cp: int = rules.get_expected_arch_index()
	var gate_name: String = "Finish Arch"
	if expected_cp == 1:
		gate_name = "Gate 1 (West Meadow)"
	elif expected_cp == 2:
		gate_name = "Gate 2 (East Bend)"
	elif expected_cp == 0:
		gate_name = "Finish Arch (Courtyard)"
	if _gate_lbl != null:
		_gate_lbl.text = "Gate %d / %d  •  Next: %s" % [mini(rules.get_gates_completed() + 1, rules.get_total_gates()), rules.get_total_gates(), gate_name]

	if _nav_lbl != null:
		if _grounds != null and _grounds.active_racer != null:
			var r_pos: Vector3 = _grounds.active_racer.global_position
			var nav: Dictionary = _compute_road_navigation(r_pos)
			_update_live_place(float(nav.get("progress_m", 0.0)))
			var guide_ws: Vector3 = nav["guide_ws"] as Vector3
			var dist_m: float = float(nav["dist_m"])
			var off_course: bool = bool(nav["off_course"])
			_is_off_course = off_course
			var dir_label: String = _compute_direction_label(r_pos, guide_ws)
			if off_course:
				_nav_lbl.text = "GO BACK TO ROAD  •  %d m  •  %s" % [int(roundf(dist_m)), dir_label]
				_nav_lbl.add_theme_color_override("font_color", Color(1.0, 0.52, 0.40, 1.0))
				if _return_beacon != null:
					_return_beacon.global_position = nav["return_ws"] as Vector3
					_return_beacon.visible = true
			else:
				_nav_lbl.text = "%d m  •  %s" % [int(roundf(dist_m)), dir_label]
				_nav_lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
				if _return_beacon != null:
					_return_beacon.visible = false
		else:
			_nav_lbl.text = ""

	if _place_lbl != null:
		var show_live_place: bool = is_tailor_race() and (rules.is_racing() or rules.is_finished())
		_place_lbl.visible = show_live_place
		if show_live_place:
			_place_lbl.text = SoloRaceRules.format_place(maxi(1, current_place), rules.total_racers)
		else:
			_place_lbl.text = ""

	if _best_lbl != null:
		_best_lbl.visible = not is_tailor_race()
		if not is_tailor_race():
			var sm: Node = get_node_or_null("/root/SaveManager")
			var best_s: float = 0.0
			if sm != null and sm.get("current_progression") is Progression:
				best_s = (sm.get("current_progression") as Progression).solo_race_best_time_sec
			_best_lbl.text = "Best: %s" % SoloRaceRules.format_time(best_s)


func _compute_direction_label(from_ws: Vector3, to_ws: Vector3) -> String:
	var to_xz: Vector2 = Vector2(to_ws.x - from_ws.x, to_ws.z - from_ws.z)
	if to_xz.length_squared() < 0.01:
		return "HERE ✦"
	to_xz = to_xz.normalized()

	var fwd_v: Vector3 = Vector3.FORWARD
	var right_v: Vector3 = Vector3.RIGHT
	if _grounds != null and _grounds.camera_rig != null and _grounds.camera_rig.camera != null:
		fwd_v = -_grounds.camera_rig.camera.global_transform.basis.z
		right_v = _grounds.camera_rig.camera.global_transform.basis.x
	elif _grounds != null and _grounds.active_racer != null:
		fwd_v = -_grounds.active_racer.global_transform.basis.z
		right_v = _grounds.active_racer.global_transform.basis.x

	var fwd_xz: Vector2 = Vector2(fwd_v.x, fwd_v.z)
	var right_xz: Vector2 = Vector2(right_v.x, right_v.z)
	if fwd_xz.length_squared() < 0.001 or right_xz.length_squared() < 0.001:
		return "AHEAD ↑"
	fwd_xz = fwd_xz.normalized()
	right_xz = right_xz.normalized()

	var f_dot: float = fwd_xz.dot(to_xz)
	var r_dot: float = right_xz.dot(to_xz)
	if f_dot > 0.72:
		return "AHEAD ↑"
	if f_dot < -0.60:
		return "BEHIND ↺"
	if f_dot > 0.20:
		return "SLIGHT RIGHT ↗" if r_dot >= 0.0 else "SLIGHT LEFT ↖"
	return "RIGHT →" if r_dot >= 0.0 else "LEFT ←"


func _show_result_modal(payout: Dictionary) -> void:
	if _result_backdrop == null:
		return
	var place: int = int(payout.get("place", Progression.get_solo_race_place()))
	var total_r: int = int(payout.get("total_racers", rules.total_racers))
	var time_sec: float = float(payout.get("time_sec", rules.elapsed_sec))
	var best_sec: float = float(payout.get("best_time_sec", time_sec))
	var is_new_best: bool = bool(payout.get("is_new_best", false))
	var earned: int = int(payout.get("ribbons_earned", 0))
	var total: int = int(payout.get("ribbons_total", 0))

	if _result_title_lbl != null:
		_result_title_lbl.text = "TAILOR RACE COMPLETE" if is_tailor_race() else "SOLO RACE COMPLETE"
	if _result_place_lbl != null:
		_result_place_lbl.text = SoloRaceRules.format_place(place, total_r)
	if _result_time_lbl != null:
		_result_time_lbl.text = SoloRaceRules.format_time(time_sec)
	if _result_best_row != null:
		_result_best_row.visible = not is_tailor_race()
	if _result_best_lbl != null:
		_result_best_lbl.text = SoloRaceRules.format_time(best_sec)
	if _result_new_best_badge != null:
		_result_new_best_badge.visible = is_new_best and not is_tailor_race()
	if _result_earned_lbl != null:
		_result_earned_lbl.text = "+%d Royal Ribbons" % earned
	if _result_total_lbl != null:
		_result_total_lbl.text = "%d Royal Ribbons" % total

	if _result_prince_box != null:
		_result_prince_box.visible = is_tailor_race()
		if is_tailor_race():
			var won_first: bool = (place == Progression.get_prince_award_place())
			var prince_awarded: bool = bool(payout.get("prince_awarded", false))
			var bonus_r: int = int(payout.get("bonus_ribbons", 0))
			var p_count: int = int(payout.get("prince_count", 0))
			var max_lvl: int = Progression.get_max_craft_level()
			var can_lvl: bool = bool(payout.get("can_level_up_tailor", false))
			if _result_prince_frame != null:
				_result_prince_frame.visible = won_first and _prince_tailor_tex != null
			if _result_prince_rect != null and _prince_tailor_tex != null:
				_result_prince_rect.texture = _prince_tailor_tex
			if _result_prince_headline_lbl != null:
				if won_first:
					if prince_awarded:
						_result_prince_headline_lbl.text = "You snatched the Tailor Prince!"
					elif bonus_r > 0:
						_result_prince_headline_lbl.text = "You snatched the Tailor Prince! (+%d bonus Ribbons)" % bonus_r
					else:
						_result_prince_headline_lbl.text = "You snatched the Tailor Prince!"
					_result_prince_headline_lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
				else:
					_result_prince_headline_lbl.text = "1st place is needed to snatch the Tailor Prince."
					_result_prince_headline_lbl.add_theme_color_override("font_color", RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
			if _result_prince_count_lbl != null:
				_result_prince_count_lbl.visible = won_first
				_result_prince_count_lbl.text = "Tailor Princes held: %d / %d" % [p_count, max_lvl]
			if _result_prince_level_lbl != null:
				_result_prince_level_lbl.visible = won_first and can_lvl
				if can_lvl:
					var next_t: String = String(payout.get("tailor_next_tier", "")).capitalize()
					_result_prince_level_lbl.text = "Level up in Princes & Crafts (%s ready!)" % next_t if not next_t.is_empty() else "Level up in Princes & Crafts"

	if _btn_princes_crafts != null:
		_btn_princes_crafts.visible = is_tailor_race()
	_wire_result_button_focus()

	_set_result_visible(true)
	if _btn_race_again != null and _btn_race_again.is_inside_tree():
		_btn_race_again.grab_focus()


func _wire_result_button_focus() -> void:
	var btns: Array[Button] = _get_result_buttons()
	var n: int = btns.size()
	for i: int in range(n):
		var prev_b: Button = btns[(i - 1 + n) % n]
		var next_b: Button = btns[(i + 1) % n]
		var p_prev: NodePath = btns[i].get_path_to(prev_b)
		var p_next: NodePath = btns[i].get_path_to(next_b)
		btns[i].focus_neighbor_left = p_prev
		btns[i].focus_neighbor_top = p_prev
		btns[i].focus_previous = p_prev
		btns[i].focus_neighbor_right = p_next
		btns[i].focus_neighbor_bottom = p_next
		btns[i].focus_next = p_next


func _on_princes_crafts_pressed() -> void:
	clear_pending_solo_race_launch()
	_clear_player_stamina()
	_clear_race_obstacles()
	_set_result_visible(false)
	if _grounds == null or _grounds._is_exiting_to_menu:
		return
	_grounds._is_exiting_to_menu = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_grounds.set_process(false)
	_grounds.set_physics_process(false)
	if _grounds.camera_rig != null:
		_grounds.camera_rig.mouse_look_blocked = true
		_grounds.camera_rig.set_physics_process(false)
	if _grounds.combat_controller != null:
		_grounds.combat_controller.input_blocked = true
	if _grounds.charged_moves != null:
		_grounds.charged_moves.stop()
	if _grounds.is_inside_tree() and _grounds.get_world_3d() != null and _grounds.get_world_3d().space.is_valid():
		PhysicsServer3D.space_set_active(_grounds.get_world_3d().space, false)
	var rd: Node = get_node_or_null("/root/RaceDirector")
	if rd != null and rd.has_method("reset_race"):
		rd.call("reset_race")
	var wm_e: Node = get_node_or_null("/root/WindManager")
	if wm_e != null and wm_e.has_method("set_ambient_disabled"):
		wm_e.call("set_ambient_disabled")
	if _grounds.explorer != null and is_instance_valid(_grounds.explorer):
		_grounds.explorer.set_physics_process(false)
	for r_ex: RacerEntity in _grounds.all_racers:
		if r_ex != null and is_instance_valid(r_ex):
			r_ex.set_physics_process(false)
	if get_tree() != null:
		RoyalLoadingScreen.change_to(get_tree(), PRINCES_AND_CRAFTS_SCENE_PATH)


func _set_result_visible(show_now: bool) -> void:
	if _result_backdrop != null:
		_result_backdrop.visible = show_now
	if _race_hud_panel != null:
		_race_hud_panel.visible = (not show_now) and (not aborted_no_mount)
	if stamina_bar != null and show_now:
		stamina_bar.visible = false
	if _countdown_panel != null and show_now:
		_countdown_panel.visible = false
	if _grounds != null and _grounds.hud != null:
		if show_now:
			_grounds.hud.close_all_overlays_for_modal()
		else:
			_grounds.hud.external_modal_open = false
	if _grounds != null:
		_grounds._sync_option_c1_cursor_mode()


func _on_race_again_pressed() -> void:
	restart_race(false)


func _on_main_menu_pressed() -> void:
	clear_pending_solo_race_launch()
	_clear_player_stamina()
	_clear_race_obstacles()
	_set_result_visible(false)
	if _grounds != null:
		_grounds._on_return_to_menu()


# =============================================================================
# UI Construction (Style 1 — Refined Royal Glass)
# =============================================================================
func _build_overlay_ui() -> void:
	_canvas_layer = CanvasLayer.new()
	_canvas_layer.name = "SoloRaceHudLayer"
	_canvas_layer.layer = 12
	add_child(_canvas_layer)

	var root_ctrl: Control = Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas_layer.add_child(root_ctrl)
	_hud_root = root_ctrl

	# 1. Top-Center Solo Race HUD Capsule
	_race_hud_panel = PanelContainer.new()
	_race_hud_panel.anchor_left = 0.5
	_race_hud_panel.anchor_right = 0.5
	_race_hud_panel.anchor_top = 0.0
	_race_hud_panel.anchor_bottom = 0.0
	_race_hud_panel.offset_left = -210.0
	_race_hud_panel.offset_right = 210.0
	_race_hud_panel.offset_top = 16.0
	_race_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_race_hud_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 12, 18.0, 10.0, 10)
	)
	root_ctrl.add_child(_race_hud_panel)

	var rvb: VBoxContainer = VBoxContainer.new()
	rvb.alignment = BoxContainer.ALIGNMENT_CENTER
	rvb.add_theme_constant_override("separation", 3)
	rvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_race_hud_panel.add_child(rvb)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.add_theme_constant_override("separation", 16)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rvb.add_child(top_row)

	_place_lbl = Label.new()
	_place_lbl.text = "1st of 4"
	_place_lbl.visible = is_tailor_race()
	_apply_serif(_place_lbl, 22, RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	top_row.add_child(_place_lbl)

	_clock_lbl = Label.new()
	_clock_lbl.text = "00:00.00"
	_apply_serif(_clock_lbl, 24, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	top_row.add_child(_clock_lbl)

	_best_lbl = Label.new()
	_best_lbl.text = "Best: --:--.--"
	_best_lbl.visible = not is_tailor_race()
	_apply_sans(_best_lbl, 12, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	top_row.add_child(_best_lbl)

	_gate_lbl = Label.new()
	_gate_lbl.text = "Gate 1 / 3  •  Next: Gate 1"
	_gate_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_gate_lbl, 13, RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	rvb.add_child(_gate_lbl)

	_nav_lbl = Label.new()
	_nav_lbl.text = ""
	_nav_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_nav_lbl, 13, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	rvb.add_child(_nav_lbl)

	_hint_lbl = Label.new()
	_hint_lbl.text = "Hold Shift: sprint  •  [F5 / Backspace] Restart Race  •  [Esc] Game Menu"
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_hint_lbl, 10, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	rvb.add_child(_hint_lbl)

	# 1b. Bottom-Center Race Sprint Stamina Bar
	stamina_bar = RaceStaminaBar.new()
	stamina_bar.visible = false
	root_ctrl.add_child(stamina_bar)

	# 2. Center Countdown Banner (3, 2, 1, GO!)
	_countdown_panel = PanelContainer.new()
	_countdown_panel.anchor_left = 0.5
	_countdown_panel.anchor_right = 0.5
	_countdown_panel.anchor_top = 0.36
	_countdown_panel.anchor_bottom = 0.36
	_countdown_panel.offset_left = -96.0
	_countdown_panel.offset_right = 96.0
	_countdown_panel.offset_top = -52.0
	_countdown_panel.offset_bottom = 52.0
	_countdown_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_countdown_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 2, 16, 20.0, 12.0, 14)
	)
	root_ctrl.add_child(_countdown_panel)

	_countdown_lbl = Label.new()
	_countdown_lbl.text = "3"
	_countdown_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_serif(_countdown_lbl, 52, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_countdown_panel.add_child(_countdown_lbl)

	# 3. Centered Result Modal (Refined Royal Glass)
	_result_backdrop = ColorRect.new()
	_result_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_backdrop.color = Color(0.03, 0.02, 0.06, 0.62)
	_result_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_backdrop.visible = false
	_result_backdrop.z_index = 60
	root_ctrl.add_child(_result_backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_backdrop.add_child(center)

	var modal_card: PanelContainer = PanelContainer.new()
	modal_card.custom_minimum_size = Vector2(490.0 if is_tailor_race() else 440.0, 0.0)
	modal_card.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 14, 26.0, 22.0, 18)
	)
	center.add_child(modal_card)

	var mvb: VBoxContainer = VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 10)
	modal_card.add_child(mvb)

	_result_title_lbl = Label.new()
	_result_title_lbl.text = "TAILOR RACE COMPLETE" if is_tailor_race() else "SOLO RACE COMPLETE"
	_result_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(_result_title_lbl, 22, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	mvb.add_child(_result_title_lbl)

	_result_place_lbl = Label.new()
	_result_place_lbl.text = "1st of 1"
	_result_place_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(_result_place_lbl, 16, RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	mvb.add_child(_result_place_lbl)

	_result_prince_box = VBoxContainer.new()
	_result_prince_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_prince_box.add_theme_constant_override("separation", 6)
	_result_prince_box.visible = is_tailor_race()
	mvb.add_child(_result_prince_box)

	var frame_center: CenterContainer = CenterContainer.new()
	_result_prince_box.add_child(frame_center)

	_result_prince_frame = PanelContainer.new()
	_result_prince_frame.visible = false
	_result_prince_frame.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_CARD_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 2, 10, 6.0, 6.0, 8)
	)
	frame_center.add_child(_result_prince_frame)

	_result_prince_rect = TextureRect.new()
	_result_prince_rect.custom_minimum_size = Vector2(156.0, 196.0)
	_result_prince_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_result_prince_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_result_prince_frame.add_child(_result_prince_rect)

	_result_prince_headline_lbl = Label.new()
	_result_prince_headline_lbl.text = ""
	_result_prince_headline_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_prince_headline_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_serif(_result_prince_headline_lbl, 16, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_result_prince_box.add_child(_result_prince_headline_lbl)

	_result_prince_count_lbl = Label.new()
	_result_prince_count_lbl.text = ""
	_result_prince_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_result_prince_count_lbl, 13, RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	_result_prince_box.add_child(_result_prince_count_lbl)

	_result_prince_level_lbl = Label.new()
	_result_prince_level_lbl.text = ""
	_result_prince_level_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_result_prince_level_lbl, 13, Color(0.56, 0.98, 0.72, 1.0))
	_result_prince_box.add_child(_result_prince_level_lbl)

	mvb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	_result_time_lbl = _add_result_row(mvb, "Finish Time", "00:00.00")

	_result_best_row = HBoxContainer.new()
	_result_best_row.add_theme_constant_override("separation", 8)
	_result_best_row.visible = not is_tailor_race()
	mvb.add_child(_result_best_row)

	var best_key: Label = Label.new()
	best_key.text = "Best Time"
	best_key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(best_key, 13, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	_result_best_row.add_child(best_key)

	_result_new_best_badge = PanelContainer.new()
	_result_new_best_badge.visible = false
	_result_new_best_badge.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(Color(0.54, 0.15, 0.28, 0.94), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 6, 8.0, 2.0)
	)
	_result_best_row.add_child(_result_new_best_badge)
	var nb_lbl: Label = Label.new()
	nb_lbl.text = "NEW BEST"
	_apply_sans(nb_lbl, 10, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_result_new_best_badge.add_child(nb_lbl)

	_result_best_lbl = Label.new()
	_result_best_lbl.text = "00:00.00"
	_apply_sans(_result_best_lbl, 14, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_result_best_row.add_child(_result_best_lbl)

	_result_earned_lbl = _add_result_row(mvb, "Ribbons Earned", "+100 Royal Ribbons", RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_result_total_lbl = _add_result_row(mvb, "Ribbon Total", "100 Royal Ribbons", RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)

	mvb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	mvb.add_child(btn_row)

	_btn_race_again = Button.new()
	_btn_race_again.text = "Race again"
	_btn_race_again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_race_again.custom_minimum_size = Vector2(0.0, 42.0)
	_btn_race_again.focus_mode = Control.FOCUS_ALL
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_btn_race_again, _font_sans, 14)
	_btn_race_again.pressed.connect(_on_race_again_pressed)
	btn_row.add_child(_btn_race_again)

	_btn_princes_crafts = Button.new()
	_btn_princes_crafts.text = "Princes & Crafts"
	_btn_princes_crafts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_princes_crafts.custom_minimum_size = Vector2(0.0, 42.0)
	_btn_princes_crafts.focus_mode = Control.FOCUS_ALL
	_btn_princes_crafts.visible = is_tailor_race()
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_btn_princes_crafts, false, _font_sans, 14)
	_btn_princes_crafts.pressed.connect(_on_princes_crafts_pressed)
	btn_row.add_child(_btn_princes_crafts)

	_btn_main_menu = Button.new()
	_btn_main_menu.text = "Main menu"
	_btn_main_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_main_menu.custom_minimum_size = Vector2(0.0, 42.0)
	_btn_main_menu.focus_mode = Control.FOCUS_ALL
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_btn_main_menu, false, _font_sans, 14)
	_btn_main_menu.pressed.connect(_on_main_menu_pressed)
	btn_row.add_child(_btn_main_menu)

	_wire_result_button_focus()

	var esc_hint: Label = Label.new()
	esc_hint.text = "Press Esc or B to return to the Main Menu"
	esc_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(esc_hint, 11, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	mvb.add_child(esc_hint)


func _add_result_row(parent: VBoxContainer, key_text: String, val_text: String, val_col: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN) -> Label:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	parent.add_child(hb)

	var k_lbl: Label = Label.new()
	k_lbl.text = key_text
	k_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(k_lbl, 13, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	hb.add_child(k_lbl)

	var v_lbl: Label = Label.new()
	v_lbl.text = val_text
	_apply_sans(v_lbl, 14, val_col)
	hb.add_child(v_lbl)
	return v_lbl


func _apply_serif(lbl: Label, sz: int, col: Color) -> void:
	if _font_serif != null:
		lbl.add_theme_font_override("font", _font_serif)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", Color(0.06, 0.02, 0.05, 0.85))
	lbl.add_theme_constant_override("shadow_offset_y", 2)


func _apply_sans(lbl: Label, sz: int, col: Color) -> void:
	if _font_sans != null:
		lbl.add_theme_font_override("font", _font_sans)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
