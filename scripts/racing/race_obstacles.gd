class_name RaceObstacles
extends Node3D

## Race-only road obstacles for Solo Race and Tailor Race on the Proving Grounds.
## Uses existing kit props with NO solid colliders; hit detection is purely by
## track distance (lap_s), lateral offset, and height above the road surface.

const CONFIG_PATH: String = "res://data/racing/obstacles.json"
const KIND_LOW: String = "low"
const KIND_BLOCKER: String = "blocker"
const RACER_HALF_WIDTH_M: float = 0.42
const RACER_HALF_LENGTH_M: float = 0.55

var stumble_speed_keep_factor: float = 0.60
var stumble_duration_sec: float = 1.0

var rival_fail_chance_low: float = 0.18
var rival_fail_chance_blocker: float = 0.14
var rival_seed: int = 47109
var rival_lookahead_m: float = 28.0
var rival_lane_change_rate_mps: float = 4.4
var rival_pass_margin_m: float = 1.35
var rival_jump_trigger_lead_m: float = 6.5
var rival_jump_impulse_mps: float = 8.2

var entries: Array[Dictionary] = []
var spawned_nodes: Array[Node3D] = []
var road_width_m: float = 8.8

var _triggered_by_racer: Dictionary = {}


static func load_config(config_path: String = CONFIG_PATH) -> Dictionary:
	if config_path.is_empty() or not FileAccess.file_exists(config_path):
		return {}
	var f: FileAccess = FileAccess.open(config_path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func apply_config(cfg: Dictionary) -> void:
	var st_raw: Variant = cfg.get("stumble", {})
	if st_raw is Dictionary:
		var st_d: Dictionary = st_raw as Dictionary
		stumble_speed_keep_factor = clampf(float(st_d.get("speed_keep_factor", 0.60)), 0.1, 0.95)
		stumble_duration_sec = maxf(0.1, float(st_d.get("duration_sec", 1.0)))

	var ai_raw: Variant = cfg.get("rival_ai", {})
	if ai_raw is Dictionary:
		var ai_d: Dictionary = ai_raw as Dictionary
		rival_fail_chance_low = clampf(float(ai_d.get("fail_chance_low", 0.18)), 0.0, 1.0)
		rival_fail_chance_blocker = clampf(float(ai_d.get("fail_chance_blocker", 0.14)), 0.0, 1.0)
		rival_seed = int(ai_d.get("seed", 47109))
		rival_lookahead_m = maxf(6.0, float(ai_d.get("lookahead_m", 28.0)))
		rival_lane_change_rate_mps = maxf(0.5, float(ai_d.get("lane_change_rate_mps", 4.4)))
		rival_pass_margin_m = maxf(0.5, float(ai_d.get("pass_margin_m", 1.35)))
		rival_jump_trigger_lead_m = maxf(1.5, float(ai_d.get("jump_trigger_lead_m", 6.5)))
		rival_jump_impulse_mps = maxf(5.0, float(ai_d.get("jump_impulse_mps", 8.2)))

	entries.clear()
	var list_raw: Variant = cfg.get("obstacles", [])
	if list_raw is Array:
		for raw_item: Variant in list_raw as Array:
			if not (raw_item is Dictionary):
				continue
			var d: Dictionary = raw_item as Dictionary
			var sc_arr: Variant = d.get("scale", [1.0, 1.0, 1.0])
			var sc_vec: Vector3 = Vector3.ONE
			if sc_arr is Array and (sc_arr as Array).size() >= 3:
				sc_vec = Vector3(
					float((sc_arr as Array)[0]),
					float((sc_arr as Array)[1]),
					float((sc_arr as Array)[2])
				)
			entries.append({
				"id": String(d.get("id", "")),
				"kind": String(d.get("kind", KIND_LOW)).strip_edges().to_lower(),
				"prop": String(d.get("prop", "")),
				"lap_s": float(d.get("lap_s", 0.0)),
				"lateral_m": float(d.get("lateral_m", 0.0)),
				"half_width_m": maxf(0.2, float(d.get("half_width_m", 1.2))),
				"half_length_m": maxf(0.2, float(d.get("half_length_m", 0.6))),
				"clearance_height_m": maxf(0.2, float(d.get("clearance_height_m", 0.78))),
				"scale": sc_vec,
				"yaw_offset_deg": float(d.get("yaw_offset_deg", 0.0)),
				"y_sink_m": float(d.get("y_sink_m", 0.04)),
				"world_pos": Vector3.ZERO,
				"ground_y": 0.0,
			})


func setup(
	spline_track: TrackSplineRibbon3D,
	arch0_spline_s: float,
	total_len: float,
	config_path: String = CONFIG_PATH
) -> void:
	clear_spawned_props()
	reset_hit_state()
	apply_config(load_config(config_path))
	if spline_track == null or spline_track.curve == null or total_len <= 0.01:
		return
	road_width_m = maxf(4.0, spline_track.road_width_m)

	for i: int in range(entries.size()):
		var obs: Dictionary = entries[i]
		var lap_s: float = float(obs["lap_s"])
		var lat_m: float = float(obs["lateral_m"])
		var d_spline: float = fposmod(arch0_spline_s + lap_s, total_len)
		var sample: Dictionary = TailorRaceRival.sample_road_frame(spline_track, d_spline, total_len)
		var center_ws: Vector3 = sample["center_ws"] as Vector3
		var tangent_ws: Vector3 = sample["tangent_ws"] as Vector3
		var right_ws: Vector3 = sample["right_ws"] as Vector3

		var tang_flat: Vector3 = Vector3(tangent_ws.x, 0.0, tangent_ws.z)
		tang_flat = tang_flat.normalized() if tang_flat.length_squared() > 1e-5 else Vector3.FORWARD
		var right_flat: Vector3 = Vector3(right_ws.x, 0.0, right_ws.z)
		right_flat = right_flat.normalized() if right_flat.length_squared() > 1e-5 else tang_flat.cross(Vector3.UP).normalized()

		var pos_ws: Vector3 = center_ws + right_flat * lat_m
		var terrain_y: float = RoyalProvingGrounds.sample_terrain_height(pos_ws.x, pos_ws.z) + 0.04
		var ground_y: float = maxf(terrain_y, center_ws.y)
		pos_ws.y = ground_y
		obs["world_pos"] = pos_ws
		obs["ground_y"] = ground_y
		entries[i] = obs

		var prop_path: String = String(obs["prop"])
		if prop_path.is_empty():
			continue
		var spawn_pos: Vector3 = Vector3(pos_ws.x, ground_y - float(obs["y_sink_m"]), pos_ws.z)
		var road_yaw_deg: float = rad_to_deg(atan2(-tang_flat.x, -tang_flat.z))
		var total_yaw_deg: float = road_yaw_deg + float(obs["yaw_offset_deg"])
		var inst: Node3D = TrackKitBuilder.instantiate_glb_prop(
			self,
			prop_path,
			spawn_pos,
			Vector3(0.0, total_yaw_deg, 0.0),
			obs["scale"] as Vector3,
			0.0,
			false,
			true,
			290.0,
			false
		)
		if inst != null:
			inst.name = String(obs["id"]) if not String(obs["id"]).is_empty() else ("RaceObstacle_%d" % i)
			spawned_nodes.append(inst)


func clear_spawned_props() -> void:
	for n: Node3D in spawned_nodes:
		if n != null and is_instance_valid(n):
			n.queue_free()
	spawned_nodes.clear()


func reset_hit_state() -> void:
	_triggered_by_racer.clear()


func has_triggered(racer_key: String, obs_index: int) -> bool:
	if not _triggered_by_racer.has(racer_key):
		return false
	var hit_map: Dictionary = _triggered_by_racer[racer_key] as Dictionary
	return bool(hit_map.get(obs_index, false))


func check_racer_hit(
	racer_key: String,
	prev_lap_s: float,
	curr_lap_s: float,
	lateral_m: float,
	racer_world_y: float
) -> Dictionary:
	if entries.is_empty():
		return {"hit": false}

	# Ignore large discontinuities (teleports / lap wrap)
	var use_prev: float = prev_lap_s if absf(curr_lap_s - prev_lap_s) <= 40.0 else curr_lap_s
	var s_min: float = minf(use_prev, curr_lap_s)
	var s_max: float = maxf(use_prev, curr_lap_s)

	var hit_map: Dictionary = _triggered_by_racer.get(racer_key, {}) as Dictionary

	for i: int in range(entries.size()):
		if bool(hit_map.get(i, false)):
			continue
		var obs: Dictionary = entries[i]
		var obs_s: float = float(obs["lap_s"])
		var hit_half_l: float = float(obs["half_length_m"]) + RACER_HALF_LENGTH_M
		if s_max < (obs_s - hit_half_l) or s_min > (obs_s + hit_half_l):
			continue

		var obs_lat: float = float(obs["lateral_m"])
		var hit_half_w: float = float(obs["half_width_m"]) + RACER_HALF_WIDTH_M
		if absf(lateral_m - obs_lat) > hit_half_w:
			continue

		var height_above: float = racer_world_y - float(obs["ground_y"])
		var kind: String = String(obs["kind"])
		var clear_h: float = float(obs["clearance_height_m"])
		if kind == KIND_LOW and height_above >= clear_h:
			continue
		if kind == KIND_BLOCKER and height_above >= clear_h:
			continue

		hit_map[i] = true
		_triggered_by_racer[racer_key] = hit_map
		return {
			"hit": true,
			"obs_index": i,
			"obstacle": obs,
			"speed_keep_factor": stumble_speed_keep_factor,
			"duration_sec": stumble_duration_sec,
		}

	return {"hit": false}


func should_rival_fail(rival_index: int, obs_index: int, kind: String) -> bool:
	var chance: float = rival_fail_chance_low if kind == KIND_LOW else rival_fail_chance_blocker
	if chance <= 0.0:
		return false
	if chance >= 1.0:
		return true
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(rival_seed) ^ int((rival_index + 1) * 7919 + (obs_index + 1) * 104729)
	return rng.randf() < chance


func compute_safe_lane_around(obs: Dictionary, p_road_width_m: float = -1.0) -> float:
	var rw: float = p_road_width_m if p_road_width_m > 0.0 else road_width_m
	var half_road: float = rw * 0.5
	var obs_lat: float = float(obs["lateral_m"])
	var obs_hw: float = float(obs["half_width_m"])
	var free_left: float = (obs_lat - obs_hw) - (-half_road)
	var free_right: float = half_road - (obs_lat + obs_hw)
	var edge_pad: float = 0.95
	if free_right >= free_left:
		var desired_r: float = obs_lat + obs_hw + rival_pass_margin_m
		return clampf(desired_r, -half_road + edge_pad, half_road - edge_pad)
	var desired_l: float = obs_lat - obs_hw - rival_pass_margin_m
	return clampf(desired_l, -half_road + edge_pad, half_road - edge_pad)


func compute_rival_plan(
	rival_index: int,
	lap_s: float,
	base_lane_m: float,
	current_lane_m: float,
	is_airborne: bool
) -> Dictionary:
	var target_lane_m: float = base_lane_m
	var should_jump: bool = false

	var best_idx: int = -1
	var best_ahead: float = INF
	for i: int in range(entries.size()):
		var obs: Dictionary = entries[i]
		var ahead: float = float(obs["lap_s"]) - lap_s
		if ahead < -2.2 or ahead > rival_lookahead_m:
			continue
		if ahead < best_ahead:
			best_ahead = ahead
			best_idx = i

	if best_idx < 0:
		return {
			"target_lane_m": target_lane_m,
			"should_jump": false,
			"jump_impulse_mps": rival_jump_impulse_mps,
			"lane_change_rate_mps": rival_lane_change_rate_mps,
		}

	var obs: Dictionary = entries[best_idx]
	var kind: String = String(obs["kind"])
	var obs_lat: float = float(obs["lateral_m"])
	var obs_hw: float = float(obs["half_width_m"])
	var fail_this: bool = should_rival_fail(rival_index, best_idx, kind)

	if kind == KIND_BLOCKER:
		var overlaps_base: bool = absf(base_lane_m - obs_lat) <= (obs_hw + RACER_HALF_WIDTH_M + 0.55)
		if overlaps_base and not fail_this:
			target_lane_m = compute_safe_lane_around(obs)
	elif kind == KIND_LOW:
		var overlaps_cur: bool = absf(current_lane_m - obs_lat) <= (obs_hw + RACER_HALF_WIDTH_M + 0.25)
		if overlaps_cur and not fail_this and not is_airborne:
			if best_ahead >= 0.5 and best_ahead <= rival_jump_trigger_lead_m:
				should_jump = true

	return {
		"target_lane_m": target_lane_m,
		"should_jump": should_jump,
		"jump_impulse_mps": rival_jump_impulse_mps,
		"lane_change_rate_mps": rival_lane_change_rate_mps,
	}


static func get_free_road_width_m(obs: Dictionary, p_road_width_m: float = 8.8) -> float:
	var half_road: float = p_road_width_m * 0.5
	var obs_lat: float = float(obs.get("lateral_m", 0.0))
	var obs_hw: float = float(obs.get("half_width_m", 0.0))
	var free_left: float = maxf(0.0, (obs_lat - obs_hw) - (-half_road))
	var free_right: float = maxf(0.0, half_road - (obs_lat + obs_hw))
	return maxf(free_left, free_right)


static func compute_road_coords(
	spline_track: TrackSplineRibbon3D,
	arch0_spline_s: float,
	total_len: float,
	pos_ws: Vector3
) -> Dictionary:
	if spline_track == null or spline_track.curve == null or total_len <= 0.01:
		return {"lap_s": 0.0, "lateral_m": 0.0, "ground_y": pos_ws.y}
	var proj: Dictionary = spline_track.project_world_point(pos_ws)
	var d_spline: float = float(proj.get("progress_01", 0.0)) * total_len
	var lap_s: float = fposmod(d_spline - arch0_spline_s, total_len)
	if lap_s > total_len - 25.0 and pos_ws.distance_squared_to(spline_track.to_global(spline_track.curve.sample_baked(fposmod(arch0_spline_s, total_len), true))) < 400.0:
		lap_s -= total_len
	var sample: Dictionary = TailorRaceRival.sample_road_frame(spline_track, d_spline, total_len)
	var center_ws: Vector3 = sample["center_ws"] as Vector3
	var right_ws: Vector3 = sample["right_ws"] as Vector3
	var r_flat: Vector2 = Vector2(right_ws.x, right_ws.z)
	r_flat = r_flat.normalized() if r_flat.length_squared() > 1e-5 else Vector2.RIGHT
	var rel_xz: Vector2 = Vector2(pos_ws.x - center_ws.x, pos_ws.z - center_ws.z)
	var lateral_m: float = rel_xz.dot(r_flat)
	return {
		"lap_s": lap_s,
		"lateral_m": lateral_m,
		"ground_y": center_ws.y,
	}
