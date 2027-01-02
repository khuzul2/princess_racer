class_name RaceRailAssist
extends RefCounted

## Optional Mario-Kart-style gentle track rail assist for Solo Race and Tailor Race.
## Keeps a hands-off mount on the road and out of water beside the road (while allowing
## brook crossings ON the road), yields immediately to a held player turn, never turns
## the mount backwards, and never acts when braking, stopped, airborne high, or outside a race.

const CONFIG_PATH: String = "res://data/racing/race_guidance.json"

var road_half_width_fallback_m: float = 4.4
var bridge_safe_half_width_m: float = 2.9
var inner_deadzone_ratio: float = 0.42
var edge_margin_m: float = 0.75
var water_side_extra_margin_m: float = 1.25
var water_probe_offset_m: float = 1.8
var max_assist_corridor_m: float = 18.0
var lookahead_m: float = 15.0
var heading_align_gain: float = 2.1
var lateral_restore_gain: float = 0.48
var max_yaw_rate_rad_s: float = 1.65
var min_speed_mps: float = 1.2
var max_airborne_agl_m: float = 2.2
var override_steer_threshold: float = 0.25
var override_release_cooldown_sec: float = 0.45
var min_forward_dot: float = 0.15
var mouse_steer_yaw_threshold_rad: float = 0.04

var _override_cooldown: float = 0.0
var _hint_lap_s: float = NAN
var last_result: Dictionary = {}


func _init(config_path: String = CONFIG_PATH) -> void:
	apply_config(RaceGuide.load_config(config_path))


func apply_config(cfg: Dictionary) -> void:
	var r_raw: Variant = cfg.get("rail_assist", {})
	if not (r_raw is Dictionary):
		return
	var r: Dictionary = r_raw as Dictionary
	road_half_width_fallback_m = maxf(2.0, float(r.get("road_half_width_fallback_m", 4.4)))
	bridge_safe_half_width_m = maxf(1.5, float(r.get("bridge_safe_half_width_m", 2.9)))
	inner_deadzone_ratio = clampf(float(r.get("inner_deadzone_ratio", 0.42)), 0.0, 0.85)
	edge_margin_m = maxf(0.1, float(r.get("edge_margin_m", 0.75)))
	water_side_extra_margin_m = maxf(0.0, float(r.get("water_side_extra_margin_m", 1.25)))
	water_probe_offset_m = maxf(0.5, float(r.get("water_probe_offset_m", 1.8)))
	max_assist_corridor_m = maxf(5.0, float(r.get("max_assist_corridor_m", 18.0)))
	lookahead_m = maxf(4.0, float(r.get("lookahead_m", 15.0)))
	heading_align_gain = maxf(0.2, float(r.get("heading_align_gain", 2.1)))
	lateral_restore_gain = maxf(0.05, float(r.get("lateral_restore_gain", 0.48)))
	max_yaw_rate_rad_s = maxf(0.2, float(r.get("max_yaw_rate_rad_s", 1.65)))
	min_speed_mps = maxf(0.1, float(r.get("min_speed_mps", 1.2)))
	max_airborne_agl_m = maxf(0.5, float(r.get("max_airborne_agl_m", 2.2)))
	override_steer_threshold = clampf(float(r.get("override_steer_threshold", 0.25)), 0.05, 0.9)
	override_release_cooldown_sec = maxf(0.0, float(r.get("override_release_cooldown_sec", 0.45)))
	min_forward_dot = clampf(float(r.get("min_forward_dot", 0.15)), 0.0, 0.8)


func reset() -> void:
	_override_cooldown = 0.0
	_hint_lap_s = NAN
	last_result = {}


func step_assist(
	delta: float,
	enabled: bool,
	is_racing: bool,
	paused: bool,
	racer: RacerEntity,
	spline_track: TrackSplineRibbon3D,
	arch0_spline_s: float,
	total_len: float,
	input_state: Dictionary
) -> Dictionary:
	var res: Dictionary = {
		"active": false,
		"yaw_delta_rad": 0.0,
		"reason": "off",
		"lateral_m": 0.0,
		"water_near": false,
	}
	if not enabled or not is_racing or paused or delta <= 0.0:
		last_result = res
		return res
	if racer == null or not is_instance_valid(racer) or racer.locomotion == null:
		res["reason"] = "no_racer"
		last_result = res
		return res
	if spline_track == null or spline_track.curve == null or total_len <= 0.01:
		res["reason"] = "no_track"
		last_result = res
		return res

	# 1. Respect player steering override immediately (held turn, drift, or mouse steering always wins)
	var tele: Dictionary = racer.locomotion.get_telemetry()
	if bool(tele.get("is_drifting", false)):
		_override_cooldown = override_release_cooldown_sec
		res["reason"] = "drifting"
		last_result = res
		return res

	var move_vec: Vector2 = input_state.get("move", Vector2.ZERO) as Vector2
	var steer_in: float = clampf(-move_vec.x, -1.0, 1.0)
	var throttle_in: float = clampf(-move_vec.y, -1.0, 1.0)
	var brake_held: bool = bool(input_state.get("brake_held", false))

	if absf(steer_in) >= override_steer_threshold:
		_override_cooldown = override_release_cooldown_sec
		res["reason"] = "player_steer_override"
		last_result = res
		return res

	if bool(input_state.get("mouse_steers_mount", false)):
		var fwd_ms: Vector3 = -racer.global_transform.basis.z
		var cur_yaw_ms: float = atan2(-fwd_ms.x, -fwd_ms.z)
		var cam_yaw_ms: float = float(input_state.get("camera_yaw_rad", racer.camera_reference_yaw_rad))
		if absf(angle_difference(cur_yaw_ms, cam_yaw_ms)) >= mouse_steer_yaw_threshold_rad:
			_override_cooldown = override_release_cooldown_sec
			res["reason"] = "mouse_steer_override"
			last_result = res
			return res

	if _override_cooldown > 0.0:
		_override_cooldown = maxf(0.0, _override_cooldown - delta)
		res["reason"] = "override_cooldown"
		last_result = res
		return res

	# 2. Never act when airborne or flying
	if bool(tele.get("is_airborne", false)) or bool(tele.get("is_flying", false)):
		res["reason"] = "airborne"
		last_result = res
		return res

	# 3. Never act when braking, reversing, or stopped
	if brake_held or throttle_in < -0.10:
		res["reason"] = "braking"
		last_result = res
		return res

	var fwd_spd: float = racer.locomotion.get_forward_speed_mps()
	if fwd_spd < min_speed_mps:
		res["reason"] = "stopped"
		last_result = res
		return res

	# 4. Project onto road using RaceObstacles.compute_road_coords
	var coords: Dictionary = RaceObstacles.compute_road_coords(
		spline_track, arch0_spline_s, total_len, racer.global_position, _hint_lap_s
	)
	var lap_s: float = float(coords["lap_s"])
	var lat_m: float = float(coords["lateral_m"])
	var road_ground_y: float = float(coords["ground_y"])
	_hint_lap_s = lap_s
	res["lateral_m"] = lat_m

	# Secondary AGL guard (e.g. if ground telemetry wasn't yet stepped on a teleported test body)
	var agl: float = float(tele.get("altitude_agl_m", 0.0)) if tele.has("altitude_agl_m") else maxf(0.0, racer.global_position.y - maxf(RoyalProvingGrounds.sample_terrain_height(racer.global_position.x, racer.global_position.z), road_ground_y))
	if agl > max_airborne_agl_m:
		res["reason"] = "airborne"
		last_result = res
		return res

	if absf(lat_m) > max_assist_corridor_m:
		res["reason"] = "outside_corridor"
		last_result = res
		return res

	# 5. Sample road frame & ensure we NEVER turn the mount backwards
	var d_spline: float = fposmod(arch0_spline_s + lap_s, total_len)
	var frame: Dictionary = TailorRaceRival.sample_road_frame(spline_track, d_spline, total_len)
	var center_ws: Vector3 = frame["center_ws"] as Vector3
	var tang_ws: Vector3 = frame["tangent_ws"] as Vector3
	var right_ws: Vector3 = frame["right_ws"] as Vector3

	var tang_xz: Vector2 = Vector2(tang_ws.x, tang_ws.z)
	if tang_xz.length_squared() < 1e-5:
		res["reason"] = "bad_tangent"
		last_result = res
		return res
	tang_xz = tang_xz.normalized()

	var right_xz: Vector2 = Vector2(right_ws.x, right_ws.z)
	right_xz = right_xz.normalized() if right_xz.length_squared() > 1e-5 else Vector2(-tang_xz.y, tang_xz.x)

	var fwd3: Vector3 = -racer.global_transform.basis.z
	var fwd_xz: Vector2 = Vector2(fwd3.x, fwd3.z)
	if fwd_xz.length_squared() < 1e-5:
		res["reason"] = "bad_forward"
		last_result = res
		return res
	fwd_xz = fwd_xz.normalized()

	if fwd_xz.dot(tang_xz) <= min_forward_dot:
		res["reason"] = "not_facing_forward"
		last_result = res
		return res

	# 6. Predictive lookahead lateral check (steers smoothly before leaving road on curves)
	var pred_dist: float = clampf(fwd_spd * 0.55, 4.5, 13.0)
	var pred_ws: Vector3 = racer.global_position + Vector3(fwd_xz.x, 0.0, fwd_xz.y) * pred_dist
	var pred_coords: Dictionary = RaceObstacles.compute_road_coords(
		spline_track, arch0_spline_s, total_len, pred_ws, lap_s + pred_dist, 28.0
	)
	var pred_lat: float = float(pred_coords["lateral_m"])

	# 7. Compute safe half-width (tighter on bridge or when brook water lies beside the road)
	var half_road: float = (spline_track.road_width_m * 0.5) if spline_track.road_width_m > 1.0 else road_half_width_fallback_m
	var safe_half: float = maxf(1.5, half_road - edge_margin_m)

	if spline_track.bridge_clear_radius_m > 0.1:
		var d_bridge: float = Vector2(racer.global_position.x, racer.global_position.z).distance_to(spline_track.bridge_center_xz)
		if d_bridge < spline_track.bridge_clear_radius_m + 16.0:
			safe_half = minf(safe_half, bridge_safe_half_width_m)

	# Brook crossings ON the road are part of the road; only guard against water BESIDE the road.
	# Use elevated road surface height so bridge abutments over the riverbed are not treated as a ford.
	var center_gnd_y: float = RoyalProvingGrounds.sample_terrain_height(center_ws.x, center_ws.z)
	var center_surf_y: float = maxf(center_ws.y, center_gnd_y)
	var center_on_water: bool = RoyalProvingGrounds.is_in_brook(Vector3(center_ws.x, center_surf_y, center_ws.z))
	var water_near: bool = false
	if not center_on_water:
		var pred_side: float = 1.0 if pred_lat >= 0.0 else -1.0
		var probe_dist: float = half_road + water_probe_offset_m
		var probe_c_xz: Vector2 = Vector2(center_ws.x, center_ws.z) + right_xz * (pred_side * probe_dist)
		var probe_c_y: float = RoyalProvingGrounds.sample_terrain_height(probe_c_xz.x, probe_c_xz.y)
		if RoyalProvingGrounds.is_in_brook(Vector3(probe_c_xz.x, probe_c_y, probe_c_xz.y)):
			water_near = true
		else:
			var pred_d_spline: float = fposmod(arch0_spline_s + float(pred_coords["lap_s"]), total_len)
			var pred_frame: Dictionary = TailorRaceRival.sample_road_frame(spline_track, pred_d_spline, total_len)
			var p_center: Vector3 = pred_frame["center_ws"] as Vector3
			var p_right: Vector3 = pred_frame["right_ws"] as Vector3
			var p_right_xz: Vector2 = Vector2(p_right.x, p_right.z)
			p_right_xz = p_right_xz.normalized() if p_right_xz.length_squared() > 1e-5 else right_xz
			var p_center_y: float = maxf(p_center.y, RoyalProvingGrounds.sample_terrain_height(p_center.x, p_center.z))
			if not RoyalProvingGrounds.is_in_brook(Vector3(p_center.x, p_center_y, p_center.z)):
				var probe_p_xz: Vector2 = Vector2(p_center.x, p_center.z) + p_right_xz * (pred_side * probe_dist)
				var probe_p_y: float = RoyalProvingGrounds.sample_terrain_height(probe_p_xz.x, probe_p_xz.y)
				if RoyalProvingGrounds.is_in_brook(Vector3(probe_p_xz.x, probe_p_y, probe_p_xz.y)):
					water_near = true
		if not water_near and absf(pred_lat) > half_road - 0.5:
			var pred_y: float = RoyalProvingGrounds.sample_terrain_height(pred_ws.x, pred_ws.z)
			if RoyalProvingGrounds.is_in_brook(Vector3(pred_ws.x, pred_y, pred_ws.z)):
				water_near = true
		if water_near:
			safe_half = maxf(1.4, safe_half - water_side_extra_margin_m)
	res["water_near"] = water_near

	var deadzone: float = safe_half * inner_deadzone_ratio
	var eff_abs_lat: float = maxf(absf(lat_m), absf(pred_lat))
	var overshoot: float = maxf(0.0, eff_abs_lat - deadzone)
	if overshoot <= 0.01:
		res["reason"] = "in_deadzone"
		last_result = res
		return res

	# 8. Pure-pursuit target on the road ahead (never backwards)
	var urgency: float = clampf(overshoot / maxf(0.5, safe_half - deadzone), 0.15, 1.5)
	var la_spline_d: float = fposmod(arch0_spline_s + lap_s + lookahead_m, total_len)
	var la_frame: Dictionary = TailorRaceRival.sample_road_frame(spline_track, la_spline_d, total_len)
	var la_center: Vector3 = la_frame["center_ws"] as Vector3
	var la_right: Vector3 = la_frame["right_ws"] as Vector3
	var la_right_xz: Vector2 = Vector2(la_right.x, la_right.z)
	la_right_xz = la_right_xz.normalized() if la_right_xz.length_squared() > 1e-5 else right_xz

	var target_lat: float = clampf(lat_m, -deadzone * 0.55, deadzone * 0.55)
	var target_xz: Vector2 = Vector2(la_center.x, la_center.z) + la_right_xz * target_lat
	var to_target: Vector2 = target_xz - Vector2(racer.global_position.x, racer.global_position.z)
	if to_target.length_squared() < 1e-4:
		res["reason"] = "at_target"
		last_result = res
		return res
	to_target = to_target.normalized()
	if to_target.dot(tang_xz) <= 0.25:
		res["reason"] = "guard_no_reverse"
		last_result = res
		return res

	var cur_yaw: float = atan2(-fwd_xz.x, -fwd_xz.y)
	var desired_yaw: float = atan2(-to_target.x, -to_target.y)
	var yaw_err: float = angle_difference(cur_yaw, desired_yaw)

	# Add gentle inward pull if already near/past edge
	var edge_ratio: float = clampf((absf(lat_m) - deadzone) / maxf(0.5, safe_half - deadzone), 0.0, 1.5)
	var gain: float = heading_align_gain * clampf(urgency, 0.35, 1.35) + lateral_restore_gain * edge_ratio
	var yaw_rate: float = clampf(yaw_err * gain, -max_yaw_rate_rad_s, max_yaw_rate_rad_s)
	var yaw_delta: float = yaw_rate * delta

	racer.locomotion.apply_rail_assist_yaw(yaw_delta)
	res["active"] = true
	res["yaw_delta_rad"] = yaw_delta
	res["reason"] = "assisting_water" if water_near else "assisting_road"
	last_result = res
	return res
