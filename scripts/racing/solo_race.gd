class_name SoloRace
extends Node

const FONT_SERIF_PATH: String = "res://scenes/ui/fonts/Cinzel-Bold.ttf"
const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"
const START_BEHIND_ARCH_M: float = 6.0
const COUNTDOWN_DURATION_SEC: float = 3.0
const GO_BANNER_DURATION_SEC: float = 0.9
const WAYPOINT_RADIUS_M: float = 22.0
const WAYPOINT_SPACING_M: float = 35.0
const ARCH_MARGIN_M: float = 18.0
const LOOKAHEAD_M: float = 22.0

static var _pending_race_launch: bool = false


static func request_next_proving_grounds_as_solo_race() -> void:
	_pending_race_launch = true


static func consume_pending_solo_race_launch() -> bool:
	var was_pending: bool = _pending_race_launch
	_pending_race_launch = false
	return was_pending


static func clear_pending_solo_race_launch() -> void:
	_pending_race_launch = false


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
	var countdown_remaining_sec: float = 0.0
	var elapsed_sec: float = 0.0
	var gate_step: int = 0
	var has_paid: bool = false
	var last_payout: Dictionary = {}

	var waypoints: Array[Dictionary] = []
	var segment_wp_end: Array[int] = [0, 0, 0]
	var next_wp_index: int = 0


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


	func settle_finish_payout(prog: Progression) -> Dictionary:
		if state != State.FINISHED or has_paid or prog == null:
			return {
				"paid": false,
				"place": Progression.get_solo_race_place(),
				"ribbons_earned": 0,
				"ribbons_total": prog.ribbons if prog != null else 0,
				"time_sec": elapsed_sec,
				"best_time_sec": prog.solo_race_best_time_sec if prog != null else 0.0,
				"is_new_best": false,
				"prince_awarded": false,
			}

		has_paid = true
		var place: int = Progression.get_solo_race_place()
		var award_res: Dictionary = prog.award_finish(place, "")
		var is_new_best: bool = prog.record_solo_race_time(elapsed_sec)
		last_payout = {
			"paid": bool(award_res.get("ok", false)),
			"place": place,
			"ribbons_earned": int(award_res.get("total_ribbons_awarded", 0)),
			"ribbons_total": prog.ribbons,
			"time_sec": elapsed_sec,
			"best_time_sec": prog.solo_race_best_time_sec,
			"is_new_best": is_new_best,
			"prince_awarded": bool(award_res.get("prince_awarded", false)),
		}
		return last_payout.duplicate(true)


	static func format_time(sec: float) -> String:
		if sec <= 0.0 or is_nan(sec) or is_inf(sec):
			return "--:--.--"
		var total_cs: int = int(roundf(sec * 100.0))
		var cs: int = total_cs % 100
		var total_s: int = total_cs / 100
		var secs: int = total_s % 60
		var mins: int = total_s / 60
		return "%02d:%02d.%02d" % [mins, secs, cs]


	static func format_place(place: int) -> String:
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
		return "%d%s of 1" % [p, suffix]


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
var aborted_no_mount: bool = false
var abort_message: String = ""

var _grounds: RoyalProvingGrounds = null
var _arches_by_cp: Dictionary = {}
var _mount_switching_blocked: bool = false
var _waiting_for_ready: bool = false
var _go_banner_timer: float = 0.0
var _last_countdown_shown: int = -1

var _spline_total_len: float = 1.0
var _arch0_spline_s: float = 0.0
var _gate_lap_s: Array[float] = [300.0, 600.0, 900.0]
var _prev_racer_xz: Vector2 = Vector2.ZERO
var _has_prev_racer_xz: bool = false
var _last_move_dir_xz: Vector2 = Vector2.ZERO
var _missed_wp_warning_timer: float = 0.0
var _is_off_course: bool = false
var _return_beacon: Node3D = null

var _font_serif: Font = null
var _font_sans: Font = null

var _canvas_layer: CanvasLayer = null
var _race_hud_panel: PanelContainer = null
var _clock_lbl: Label = null
var _gate_lbl: Label = null
var _nav_lbl: Label = null
var _best_lbl: Label = null
var _hint_lbl: Label = null

var _countdown_panel: PanelContainer = null
var _countdown_lbl: Label = null

var _result_backdrop: ColorRect = null
var _result_place_lbl: Label = null
var _result_time_lbl: Label = null
var _result_best_lbl: Label = null
var _result_new_best_badge: PanelContainer = null
var _result_earned_lbl: Label = null
var _result_total_lbl: Label = null
var _btn_race_again: Button = null
var _btn_main_menu: Button = null


func setup(grounds: RoyalProvingGrounds) -> void:
	_grounds = grounds
	if _grounds == null:
		return

	_font_serif = ResourceLoader.load(FONT_SERIF_PATH) as Font
	_font_sans = ResourceLoader.load(FONT_SANS_PATH) as Font

	_arches_by_cp.clear()
	for ar: TrackSpeedArch3D in _grounds.checkpoint_arches:
		if ar != null and is_instance_valid(ar):
			_arches_by_cp[ar.checkpoint_index] = ar

	if _grounds.courtyard_sky_lift != null and is_instance_valid(_grounds.courtyard_sky_lift):
		_grounds.courtyard_sky_lift.lift_enabled = false

	_build_road_waypoints()
	_build_return_beacon()
	_build_overlay_ui()

	if _grounds.hud != null:
		_grounds.hud.set_solo_race_mode(true)
		if not _grounds.hud.solo_race_restart_requested.is_connected(restart_race):
			_grounds.hud.solo_race_restart_requested.connect(restart_race)
		if not _grounds.hud.cursor_overlay_state_changed.is_connected(_on_hud_overlay_changed):
			_grounds.hud.cursor_overlay_state_changed.connect(_on_hud_overlay_changed)

	if not _mount_selected_ground_steed():
		aborted_no_mount = true
		abort_message = "No owned ground mount available for Solo Race. Returning to Main Menu."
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


func _abort_to_main_menu() -> void:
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
	var arch0: TrackSpeedArch3D = _arches_by_cp.get(0, null) as TrackSpeedArch3D
	if arch0 != null and is_instance_valid(arch0):
		var raw_fwd: Vector3 = -arch0.global_transform.basis.z
		raw_fwd.y = 0.0
		if raw_fwd.length_squared() > 0.001:
			fwd_dir = raw_fwd.normalized()
		var back_p: Vector3 = arch0.global_position - fwd_dir * START_BEHIND_ARCH_M
		start_pos = Vector3(back_p.x, RoyalProvingGrounds.sample_terrain_height(back_p.x, back_p.z) + 0.12, back_p.z)

	var start_yaw: float = atan2(-fwd_dir.x, -fwd_dir.z)
	var r: RacerEntity = _grounds.active_racer
	r.global_position = start_pos
	r.global_rotation = Vector3(0.0, start_yaw, 0.0)
	r.velocity = Vector3.ZERO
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
	rules.start_countdown(COUNTDOWN_DURATION_SEC)
	_waiting_for_ready = wait_for_scene_ready and not _is_scene_ready_for_countdown()
	_go_banner_timer = 0.0
	_last_countdown_shown = -1
	_missed_wp_warning_timer = 0.0
	_is_off_course = false
	if _return_beacon != null:
		_return_beacon.visible = false

	if _grounds.active_racer != null:
		_grounds.active_racer.input_blocked = true
		_grounds.active_racer.physics_frozen = true
		_grounds.active_racer.velocity = Vector3.ZERO

	var rd: Node = get_node_or_null("/root/RaceDirector")
	if rd != null and rd.has_method("start_race"):
		rd.call("start_race", &"royal_proving_grounds_solo", 1)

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
	if _return_beacon != null:
		_return_beacon.visible = false
	if _grounds.combat_controller != null and is_instance_valid(_grounds.combat_controller):
		_grounds.combat_controller.clear_target_lock()
	if _grounds.active_racer != null:
		_grounds.active_racer.input_blocked = true
		_grounds.active_racer.physics_frozen = true
		_grounds.active_racer.velocity = Vector3.ZERO
		if _grounds.active_racer.locomotion != null:
			_grounds.active_racer.locomotion.reset_state()

	var sm: Node = get_node_or_null("/root/SaveManager")
	var prog: Progression = null
	if sm != null:
		prog = sm.get("current_progression") as Progression
		if prog == null and sm.has_method("load_progression"):
			prog = sm.call("load_progression") as Progression
	if prog == null:
		prog = Progression.new()

	var payout: Dictionary = rules.settle_finish_payout(prog)
	if bool(payout.get("paid", false)) and sm != null and sm.has_method("save_progression"):
		sm.call("save_progression", prog)

	var rd: Node = get_node_or_null("/root/RaceDirector")
	if rd != null and rd.has_method("set_race_state"):
		rd.call("set_race_state", RaceDirector.RaceState.FINISHED)

	_show_result_modal(payout)


func _physics_process(_delta: float) -> void:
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

	_refresh_countdown_banner()
	_refresh_race_hud()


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
			elif ke.keycode == KEY_TAB or ke.keycode == KEY_UP or ke.keycode == KEY_DOWN or ke.keycode == KEY_LEFT or ke.keycode == KEY_RIGHT:
				_toggle_result_focus()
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
			elif jb.button_index == JOY_BUTTON_DPAD_LEFT or jb.button_index == JOY_BUTTON_DPAD_RIGHT or jb.button_index == JOY_BUTTON_DPAD_UP or jb.button_index == JOY_BUTTON_DPAD_DOWN:
				_toggle_result_focus()
		get_viewport().set_input_as_handled()
		return


func _toggle_result_focus() -> void:
	if _btn_race_again == null or _btn_main_menu == null:
		return
	if _btn_race_again.has_focus():
		_btn_main_menu.grab_focus()
	else:
		_btn_race_again.grab_focus()


func _activate_focused_result_button() -> void:
	if _btn_main_menu != null and _btn_main_menu.has_focus():
		_on_main_menu_pressed()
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
		search_lo = maxf(0.0, prev_s - 25.0)
		search_hi = minf(gate_s, wp_s + 25.0)
	else:
		search_lo = maxf(seg_start_s, gate_s - 65.0)
		search_hi = gate_s

	var best_s: float = search_lo
	var best_d2: float = 1e18
	var steps: int = maxi(4, int(ceilf((search_hi - search_lo) / 4.0)))
	for i: int in range(steps + 1):
		var ls: float = lerpf(search_lo, search_hi, float(i) / float(steps))
		var sp: Vector3 = _sample_spline_world_at_lap_s(ls)
		var d2: float = r_xz.distance_squared_to(Vector2(sp.x, sp.z))
		if d2 < best_d2:
			best_d2 = d2
			best_s = ls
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
		}

	var road_dist_m: float = maxf(0.0, gate_s - best_s)
	var lookahead_s: float = minf(gate_s, best_s + LOOKAHEAD_M)
	var guide_ws: Vector3 = fallback_target if (road_dist_m <= LOOKAHEAD_M and not has_pending_wp) else _sample_spline_world_at_lap_s(lookahead_s)
	return {
		"guide_ws": guide_ws,
		"dist_m": road_dist_m,
		"off_course": false,
		"return_ws": return_ws,
	}


func _refresh_race_hud() -> void:
	if _race_hud_panel == null:
		return
	_race_hud_panel.visible = (not is_result_open()) and (not aborted_no_mount)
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

	if _best_lbl != null:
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
	var time_sec: float = float(payout.get("time_sec", rules.elapsed_sec))
	var best_sec: float = float(payout.get("best_time_sec", time_sec))
	var is_new_best: bool = bool(payout.get("is_new_best", false))
	var earned: int = int(payout.get("ribbons_earned", 0))
	var total: int = int(payout.get("ribbons_total", 0))

	if _result_place_lbl != null:
		_result_place_lbl.text = SoloRaceRules.format_place(place)
	if _result_time_lbl != null:
		_result_time_lbl.text = SoloRaceRules.format_time(time_sec)
	if _result_best_lbl != null:
		_result_best_lbl.text = SoloRaceRules.format_time(best_sec)
	if _result_new_best_badge != null:
		_result_new_best_badge.visible = is_new_best
	if _result_earned_lbl != null:
		_result_earned_lbl.text = "+%d Royal Ribbons" % earned
	if _result_total_lbl != null:
		_result_total_lbl.text = "%d Royal Ribbons" % total

	_set_result_visible(true)
	if _btn_race_again != null and _btn_race_again.is_inside_tree():
		_btn_race_again.grab_focus()


func _set_result_visible(show_now: bool) -> void:
	if _result_backdrop != null:
		_result_backdrop.visible = show_now
	if _race_hud_panel != null:
		_race_hud_panel.visible = (not show_now) and (not aborted_no_mount)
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

	_clock_lbl = Label.new()
	_clock_lbl.text = "00:00.00"
	_apply_serif(_clock_lbl, 24, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	top_row.add_child(_clock_lbl)

	_best_lbl = Label.new()
	_best_lbl.text = "Best: --:--.--"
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
	_hint_lbl.text = "[F5 / Backspace] Restart Race  •  [Esc] Game Menu"
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_hint_lbl, 10, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	rvb.add_child(_hint_lbl)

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
	modal_card.custom_minimum_size = Vector2(440.0, 0.0)
	modal_card.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 14, 26.0, 22.0, 18)
	)
	center.add_child(modal_card)

	var mvb: VBoxContainer = VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 10)
	modal_card.add_child(mvb)

	var title_lbl: Label = Label.new()
	title_lbl.text = "SOLO RACE COMPLETE"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(title_lbl, 22, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	mvb.add_child(title_lbl)

	_result_place_lbl = Label.new()
	_result_place_lbl.text = "1st of 1"
	_result_place_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_serif(_result_place_lbl, 16, RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN)
	mvb.add_child(_result_place_lbl)

	mvb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	_result_time_lbl = _add_result_row(mvb, "Finish Time", "00:00.00")

	var best_row: HBoxContainer = HBoxContainer.new()
	best_row.add_theme_constant_override("separation", 8)
	mvb.add_child(best_row)

	var best_key: Label = Label.new()
	best_key.text = "Best Time"
	best_key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(best_key, 13, RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED)
	best_row.add_child(best_key)

	_result_new_best_badge = PanelContainer.new()
	_result_new_best_badge.visible = false
	_result_new_best_badge.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(Color(0.54, 0.15, 0.28, 0.94), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 6, 8.0, 2.0)
	)
	best_row.add_child(_result_new_best_badge)
	var nb_lbl: Label = Label.new()
	nb_lbl.text = "NEW BEST"
	_apply_sans(nb_lbl, 10, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	_result_new_best_badge.add_child(nb_lbl)

	_result_best_lbl = Label.new()
	_result_best_lbl.text = "00:00.00"
	_apply_sans(_result_best_lbl, 14, RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD)
	best_row.add_child(_result_best_lbl)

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

	_btn_main_menu = Button.new()
	_btn_main_menu.text = "Main menu"
	_btn_main_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_main_menu.custom_minimum_size = Vector2(0.0, 42.0)
	_btn_main_menu.focus_mode = Control.FOCUS_ALL
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_btn_main_menu, false, _font_sans, 14)
	_btn_main_menu.pressed.connect(_on_main_menu_pressed)
	btn_row.add_child(_btn_main_menu)

	var p_to_menu: NodePath = _btn_race_again.get_path_to(_btn_main_menu)
	var p_to_again: NodePath = _btn_main_menu.get_path_to(_btn_race_again)
	_btn_race_again.focus_neighbor_right = p_to_menu
	_btn_race_again.focus_neighbor_left = p_to_menu
	_btn_race_again.focus_neighbor_bottom = p_to_menu
	_btn_race_again.focus_neighbor_top = p_to_menu
	_btn_race_again.focus_next = p_to_menu
	_btn_race_again.focus_previous = p_to_menu
	_btn_main_menu.focus_neighbor_left = p_to_again
	_btn_main_menu.focus_neighbor_right = p_to_again
	_btn_main_menu.focus_neighbor_top = p_to_again
	_btn_main_menu.focus_neighbor_bottom = p_to_again
	_btn_main_menu.focus_next = p_to_again
	_btn_main_menu.focus_previous = p_to_again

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
