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
const MAX_OBSTACLE_SLOWDOWN_FRACTION: float = 0.60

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
var _run_seed: int = 0
var _rival_fail_table: Dictionary = {}


static func scaled_keep_factor(base_keep_factor: float, mount_id: StringName) -> float:
	var base_loss: float = clampf(1.0 - base_keep_factor, 0.0, 0.9)
	var weight_kg: float = MountBumping.get_mount_weight_kg(mount_id)
	var loss: float = MountBumping.scaled_slowdown(base_loss, weight_kg, MAX_OBSTACLE_SLOWDOWN_FRACTION)
	return clampf(1.0 - loss, 0.1, 0.95)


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
	prepare_race_run(rival_seed)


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

		var pos_ws: Vector3 = center_ws + right_ws * lat_m
		var surface: Dictionary = _sample_road_surface(pos_ws, tangent_ws, right_ws)
		var ground_y: float = float(surface["ground_y"])
		var surface_normal: Vector3 = surface["normal"] as Vector3
		pos_ws.y = ground_y
		obs["world_pos"] = pos_ws
		obs["ground_y"] = ground_y
		entries[i] = obs

		var prop_path: String = String(obs["prop"])
		if prop_path.is_empty():
			continue
		var spawn_pos: Vector3 = Vector3(pos_ws.x, ground_y - float(obs["y_sink_m"]), pos_ws.z)
		var inst: Node3D = TrackKitBuilder.instantiate_glb_prop(
			self,
			prop_path,
			spawn_pos,
			Vector3.ZERO,
			obs["scale"] as Vector3,
			0.0,
			false,
			true,
			290.0,
			false
		)
		if inst != null:
			inst.name = String(obs["id"]) if not String(obs["id"]).is_empty() else ("RaceObstacle_%d" % i)
			var tang_surf: Vector3 = tang_flat - surface_normal * tang_flat.dot(surface_normal)
			tang_surf = tang_surf.normalized() if tang_surf.length_squared() > 1e-5 else tang_flat
			var right_surf: Vector3 = tang_surf.cross(surface_normal)
			right_surf = right_surf.normalized() if right_surf.length_squared() > 1e-5 else right_flat
			var road_basis: Basis = Basis(right_surf, surface_normal, -tang_surf).orthonormalized()
			var yaw_basis: Basis = Basis(Vector3.UP, deg_to_rad(float(obs["yaw_offset_deg"])))
			var sc_v: Vector3 = obs["scale"] as Vector3
			inst.global_transform = Transform3D((road_basis * yaw_basis).scaled_local(sc_v), spawn_pos)

			# Recenter asymmetric props so visible mesh AABB sits symmetrically on (lap_s, lateral_m)
			var ctr_off: Vector2 = _measure_prop_center_offset_rt(inst, pos_ws, right_flat, tang_flat)
			if ctr_off.length_squared() > 0.0004:
				var shift_xz: Vector3 = -(right_flat * ctr_off.x + tang_flat * ctr_off.y)
				var shifted_pos: Vector3 = Vector3(spawn_pos.x + shift_xz.x, ground_y, spawn_pos.z + shift_xz.z)
				var s2: Dictionary = _sample_road_surface(shifted_pos, tangent_ws, right_ws)
				var g2: float = float(s2["ground_y"])
				inst.global_position = Vector3(shifted_pos.x, g2 - float(obs["y_sink_m"]), shifted_pos.z)
			spawned_nodes.append(inst)


func _sample_road_surface(pos_ws: Vector3, tangent_ws: Vector3, right_ws: Vector3) -> Dictionary:
	var terrain_y: float = RoyalProvingGrounds.sample_terrain_height(pos_ws.x, pos_ws.z) + 0.04
	var fallback_y: float = maxf(terrain_y, pos_ws.y)
	var fallback_n: Vector3 = right_ws.cross(tangent_ws)
	if fallback_n.length_squared() > 1e-5:
		fallback_n = fallback_n.normalized()
		if fallback_n.y < 0.0:
			fallback_n = -fallback_n
	else:
		fallback_n = Vector3.UP

	if is_inside_tree() and get_world_3d() != null and get_world_3d().space.is_valid():
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(pos_ws.x, fallback_y + 4.0, pos_ws.z),
			Vector3(pos_ws.x, fallback_y - 4.0, pos_ws.z)
		)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			var col: Object = hit.get("collider") as Object
			var hit_n: Vector3 = hit.get("normal", Vector3.UP) as Vector3
			var hit_p: Vector3 = hit.get("position", pos_ws) as Vector3
			if col is StaticBody3D and not (col is TrackSpeedArch3D) and hit_n.y >= 0.55:
				return {"ground_y": hit_p.y, "normal": hit_n.normalized()}
	return {"ground_y": fallback_y, "normal": fallback_n}


func _measure_prop_center_offset_rt(root_node: Node3D, origin_ws: Vector3, right_flat: Vector3, tang_flat: Vector3) -> Vector2:
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(root_node, meshes)
	var min_r: float = INF
	var max_r: float = -INF
	var min_t: float = INF
	var max_t: float = -INF
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var xf: Transform3D = mi.global_transform
		for s_idx: int in range(mi.mesh.get_surface_count()):
			var arrs: Array = mi.mesh.surface_get_arrays(s_idx)
			if arrs.size() > Mesh.ARRAY_VERTEX and arrs[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
				for v: Vector3 in verts:
					var rel: Vector3 = (xf * v) - origin_ws
					var pr: float = rel.dot(right_flat)
					var pt: float = rel.dot(tang_flat)
					min_r = minf(min_r, pr)
					max_r = maxf(max_r, pr)
					min_t = minf(min_t, pt)
					max_t = maxf(max_t, pt)
	if min_r > max_r or min_t > max_t:
		return Vector2.ZERO
	return Vector2(0.5 * (min_r + max_r), 0.5 * (min_t + max_t))


func _collect_mesh_instances(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for ch: Node in node.get_children():
		_collect_mesh_instances(ch, out)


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
	racer_world_y: float,
	prev_lateral_m: float = NAN,
	prev_world_y: float = NAN
) -> Dictionary:
	if entries.is_empty():
		return {"hit": false}

	# Ignore large discontinuities (teleports / lap wrap)
	var is_continuous: bool = absf(curr_lap_s - prev_lap_s) <= 40.0
	var use_prev_s: float = prev_lap_s if is_continuous else curr_lap_s
	var use_prev_lat: float = prev_lateral_m if (is_continuous and not is_nan(prev_lateral_m)) else lateral_m
	var use_prev_y: float = prev_world_y if (is_continuous and not is_nan(prev_world_y)) else racer_world_y
	var ds: float = curr_lap_s - use_prev_s

	var hit_map: Dictionary = _triggered_by_racer.get(racer_key, {}) as Dictionary

	for i: int in range(entries.size()):
		if bool(hit_map.get(i, false)):
			continue
		var obs: Dictionary = entries[i]
		var obs_s: float = float(obs["lap_s"])
		var hit_half_l: float = float(obs["half_length_m"]) + RACER_HALF_LENGTH_M
		var obs_lo: float = obs_s - hit_half_l
		var obs_hi: float = obs_s + hit_half_l

		var t0: float = 0.0
		var t1: float = 1.0
		if absf(ds) < 1e-5:
			if curr_lap_s < obs_lo or curr_lap_s > obs_hi:
				continue
		else:
			var ta: float = (obs_lo - use_prev_s) / ds
			var tb: float = (obs_hi - use_prev_s) / ds
			var t_lo: float = minf(ta, tb)
			var t_hi: float = maxf(ta, tb)
			if t_hi < 0.0 or t_lo > 1.0:
				continue
			t0 = clampf(t_lo, 0.0, 1.0)
			t1 = clampf(t_hi, 0.0, 1.0)

		var obs_lat: float = float(obs["lateral_m"])
		var hit_half_w: float = float(obs["half_width_m"]) + RACER_HALF_WIDTH_M
		var lat_lo: float = obs_lat - hit_half_w
		var lat_hi: float = obs_lat + hit_half_w
		var lat0: float = lerpf(use_prev_lat, lateral_m, t0)
		var lat1: float = lerpf(use_prev_lat, lateral_m, t1)
		var dlat: float = lat1 - lat0

		var u0: float = t0
		var u1: float = t1
		if absf(dlat) < 1e-5:
			if lat0 < lat_lo or lat0 > lat_hi:
				continue
		else:
			var la: float = (lat_lo - lat0) / dlat
			var lb: float = (lat_hi - lat0) / dlat
			var l_lo: float = minf(la, lb)
			var l_hi: float = maxf(la, lb)
			if l_hi < 0.0 or l_lo > 1.0:
				continue
			u0 = lerpf(t0, t1, clampf(l_lo, 0.0, 1.0))
			u1 = lerpf(t0, t1, clampf(l_hi, 0.0, 1.0))

		var kind: String = String(obs["kind"])
		if kind == KIND_LOW:
			var clear_h: float = float(obs["clearance_height_m"])
			var min_y_overlap: float = minf(lerpf(use_prev_y, racer_world_y, u0), lerpf(use_prev_y, racer_world_y, u1))
			if (min_y_overlap - float(obs["ground_y"])) >= clear_h:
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


func prepare_race_run(seed_override: int = -1) -> void:
	if seed_override >= 0:
		_run_seed = seed_override
	else:
		var seeder: RandomNumberGenerator = RandomNumberGenerator.new()
		seeder.randomize()
		var next_seed: int = int(seeder.randi()) & 0x7fffffff
		if next_seed == _run_seed:
			next_seed = (next_seed + 1) & 0x7fffffff
		_run_seed = next_seed
	_rival_fail_table.clear()
	for rv_i: int in range(8):
		_build_rival_fail_row(rv_i)


func get_run_seed() -> int:
	return _run_seed


func _build_rival_fail_row(rival_index: int) -> Array[bool]:
	var row: Array[bool] = []
	row.resize(entries.size())
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(_run_seed) ^ int((rival_index + 1) * 7919)
	for oi: int in range(entries.size()):
		var kind: String = String(entries[oi]["kind"])
		var chance: float = rival_fail_chance_low if kind == KIND_LOW else rival_fail_chance_blocker
		if chance <= 0.0:
			row[oi] = false
		elif chance >= 1.0:
			row[oi] = true
		else:
			row[oi] = rng.randf() < chance
	_rival_fail_table[rival_index] = row
	return row


func should_rival_fail(rival_index: int, obs_index: int, kind: String) -> bool:
	var chance: float = rival_fail_chance_low if kind == KIND_LOW else rival_fail_chance_blocker
	if chance <= 0.0:
		return false
	if chance >= 1.0:
		return true
	var row: Array[bool]
	if _rival_fail_table.has(rival_index):
		row = _rival_fail_table[rival_index] as Array[bool]
	else:
		row = _build_rival_fail_row(rival_index)
	if obs_index < 0 or obs_index >= row.size():
		return false
	return row[obs_index]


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
	is_airborne: bool,
	rival_speed_mps: float = -1.0,
	jump_impulse_mps: float = -1.0
) -> Dictionary:
	var target_lane_m: float = base_lane_m
	var should_jump: bool = false
	var eff_jump_mps: float = jump_impulse_mps if jump_impulse_mps > 0.0 else rival_jump_impulse_mps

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
			"jump_impulse_mps": eff_jump_mps,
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
		var overlaps_cur: bool = absf(current_lane_m - obs_lat) <= (obs_hw + RACER_HALF_WIDTH_M)
		if overlaps_cur and not fail_this and not is_airborne:
			var trigger_lead: float = clampf(rival_speed_mps * (eff_jump_mps / GroundLocomotionController.GRAVITY_MPS2), 2.5, 11.5) if rival_speed_mps > 0.0 else rival_jump_trigger_lead_m
			if best_ahead >= 0.5 and best_ahead <= trigger_lead:
				should_jump = true

	return {
		"target_lane_m": target_lane_m,
		"should_jump": should_jump,
		"jump_impulse_mps": eff_jump_mps,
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
	pos_ws: Vector3,
	hint_lap_s: float = NAN,
	search_window_m: float = 35.0
) -> Dictionary:
	if spline_track == null or spline_track.curve == null or total_len <= 0.01:
		return {"lap_s": 0.0, "lateral_m": 0.0, "ground_y": pos_ws.y}

	var pts: PackedVector3Array = spline_track.get("_sampled_points") as PackedVector3Array
	var cum: PackedFloat32Array = spline_track.get("_sampled_cum_dist") as PackedFloat32Array
	var rights: PackedVector3Array = spline_track.get("_sampled_rights") as PackedVector3Array
	if pts == null or pts.size() < 2 or cum == null or cum.size() != pts.size():
		return {"lap_s": 0.0, "lateral_m": 0.0, "ground_y": pos_ws.y}

	var seg_count: int = pts.size() - 1
	var local_p: Vector3 = spline_track.to_local(pos_ws)
	var p_xz: Vector2 = Vector2(local_p.x, local_p.z)

	var best_seg: int = 0
	var best_t: float = 0.0
	var best_d2: float = INF

	var use_window: bool = not is_nan(hint_lap_s)
	if use_window:
		var hint_d: float = fposmod(arch0_spline_s + hint_lap_s, total_len)
		var center_seg: int = posmod(int(floorf((hint_d / total_len) * float(seg_count))), seg_count)
		var seg_step: float = total_len / float(seg_count)
		var half_segs: int = maxi(3, int(ceilf(search_window_m / maxf(0.1, seg_step))))
		for k: int in range(-half_segs, half_segs + 1):
			var si: int = posmod(center_seg + k, seg_count)
			var a_xz: Vector2 = Vector2(pts[si].x, pts[si].z)
			var b_xz: Vector2 = Vector2(pts[si + 1].x, pts[si + 1].z)
			var ab: Vector2 = b_xz - a_xz
			var ab2: float = maxf(1e-6, ab.length_squared())
			var t: float = clampf((p_xz - a_xz).dot(ab) / ab2, 0.0, 1.0)
			var d2: float = p_xz.distance_squared_to(a_xz + ab * t)
			if d2 < best_d2:
				best_d2 = d2
				best_seg = si
				best_t = t

	if not use_window or best_d2 > 22.0 * 22.0:
		best_d2 = INF
		for si: int in range(seg_count):
			var a_xz: Vector2 = Vector2(pts[si].x, pts[si].z)
			var b_xz: Vector2 = Vector2(pts[si + 1].x, pts[si + 1].z)
			var ab: Vector2 = b_xz - a_xz
			var ab2: float = maxf(1e-6, ab.length_squared())
			var t: float = clampf((p_xz - a_xz).dot(ab) / ab2, 0.0, 1.0)
			var d2: float = p_xz.distance_squared_to(a_xz + ab * t)
			if d2 < best_d2:
				best_d2 = d2
				best_seg = si
				best_t = t

	var d_spline: float = lerpf(cum[best_seg], cum[best_seg + 1], best_t)
	var raw_lap_s: float = fposmod(d_spline - arch0_spline_s, total_len)
	var lap_s: float = raw_lap_s
	if not is_nan(hint_lap_s):
		lap_s = hint_lap_s + wrapf(raw_lap_s - hint_lap_s, -total_len * 0.5, total_len * 0.5)
	elif raw_lap_s > total_len - 25.0:
		var arch0_ws: Vector3 = spline_track.to_global(spline_track.curve.sample_baked(fposmod(arch0_spline_s, total_len), true))
		if pos_ws.distance_squared_to(arch0_ws) < 400.0:
			lap_s -= total_len

	var center_local: Vector3 = pts[best_seg].lerp(pts[best_seg + 1], best_t)
	var center_ws: Vector3 = spline_track.to_global(center_local)
	var right_ws: Vector3 = Vector3.RIGHT
	if rights != null and rights.size() == pts.size():
		var r_local: Vector3 = rights[best_seg].lerp(rights[best_seg + 1], best_t)
		right_ws = (spline_track.global_transform.basis * r_local).normalized()
	var r_flat: Vector2 = Vector2(right_ws.x, right_ws.z)
	r_flat = r_flat.normalized() if r_flat.length_squared() > 1e-5 else Vector2.RIGHT
	var rel_xz: Vector2 = Vector2(pos_ws.x - center_ws.x, pos_ws.z - center_ws.z)
	var lateral_m: float = rel_xz.dot(r_flat)
	return {
		"lap_s": lap_s,
		"lateral_m": lateral_m,
		"ground_y": center_ws.y,
	}
