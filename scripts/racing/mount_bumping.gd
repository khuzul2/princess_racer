class_name MountBumping
extends RefCounted

## Weight-scaled bumping between ground mounts during races, Lion pounce weight
## bonus, and shared slowdown weight scaling for future mobs/obstacles.

const DEFAULT_WEIGHT_KG: float = 500.0
const DEFAULT_WIDTH_M: float = 1.0
const REFERENCE_WEIGHT_KG: float = 500.0
const MAX_HEIGHT_DIFF_M: float = 1.8
const SPEED_LOSS_BASE: float = 0.35
const MAX_SPEED_LOSS_FRACTION: float = 0.35
const LATERAL_PUSH_BASE_MPS: float = 7.0
const MIN_LATERAL_FRACTION: float = 0.25
const PUSH_DECAY_SEC: float = 0.4
const PAIR_COOLDOWN_SEC: float = 2.0
const LION_MOUNT_ID: StringName = &"mount_lion"
const LION_POUNCE_WEIGHT_MULT: float = 1.8
const FALLING_VY_THRESHOLD_MPS: float = -2.0

var _pair_cooldowns: Dictionary = {}
var total_bumps: int = 0
var last_step_bumps: Array[Dictionary] = []


func reset() -> void:
	_pair_cooldowns.clear()
	total_bumps = 0
	last_step_bumps.clear()


static func get_mount_weight_kg(mount_id: StringName) -> float:
	return maxf(1.0, MountStats.get_float(mount_id, "weight_kg", DEFAULT_WEIGHT_KG))


static func get_mount_width_m(mount_id: StringName) -> float:
	return maxf(0.1, MountStats.get_float(mount_id, "width_m", DEFAULT_WIDTH_M))


static func is_lion_pounce(mount_id: StringName, is_airborne: bool, vertical_vel_mps: float) -> bool:
	return mount_id == LION_MOUNT_ID and is_airborne and vertical_vel_mps < FALLING_VY_THRESHOLD_MPS


static func effective_weight_kg(
	mount_id: StringName,
	is_airborne: bool = false,
	vertical_vel_mps: float = 0.0
) -> float:
	var w: float = get_mount_weight_kg(mount_id)
	if is_lion_pounce(mount_id, is_airborne, vertical_vel_mps):
		return w * LION_POUNCE_WEIGHT_MULT
	return w


static func scaled_slowdown(base_fraction: float, weight_kg: float, max_fraction: float = MAX_SPEED_LOSS_FRACTION) -> float:
	if base_fraction <= 0.0:
		return 0.0
	var w: float = maxf(1.0, weight_kg)
	var scale: float = (2.0 * REFERENCE_WEIGHT_KG) / (w + REFERENCE_WEIGHT_KG)
	return clampf(base_fraction * scale, 0.0, max_fraction)


static func is_overlapping(
	pos_a: Vector3,
	width_a_m: float,
	pos_b: Vector3,
	width_b_m: float,
	max_height_diff_m: float = MAX_HEIGHT_DIFF_M
) -> bool:
	if absf(pos_a.y - pos_b.y) > max_height_diff_m:
		return false
	var min_dist: float = 0.5 * (maxf(0.0, width_a_m) + maxf(0.0, width_b_m))
	var dx: float = pos_a.x - pos_b.x
	var dz: float = pos_a.z - pos_b.z
	return (dx * dx + dz * dz) < (min_dist * min_dist)


static func compute_closing_speed_mps(
	pos_a: Vector3,
	vel_a: Vector3,
	pos_b: Vector3,
	vel_b: Vector3
) -> float:
	var sep: Vector3 = pos_a - pos_b
	var rel_v: Vector3 = vel_b - vel_a
	if sep.length_squared() > 1e-6:
		return maxf(0.0, rel_v.dot(sep.normalized()))
	return rel_v.length()


static func compute_bump_response(
	weight_a_kg: float,
	weight_b_kg: float,
	pos_a: Vector3,
	pos_b: Vector3,
	fallback_right_ws: Vector3 = Vector3.RIGHT,
	vel_a: Vector3 = Vector3.ZERO,
	vel_b: Vector3 = Vector3.ZERO
) -> Dictionary:
	var wa: float = maxf(1.0, weight_a_kg)
	var wb: float = maxf(1.0, weight_b_kg)
	var w_sum: float = wa + wb
	var share_a: float = wb / w_sum
	var share_b: float = wa / w_sum

	var closing_speed_mps: float = compute_closing_speed_mps(pos_a, vel_a, pos_b, vel_b)
	var out_a: Dictionary = MountRules.bump_outcome(wa, wb, closing_speed_mps)
	var out_b: Dictionary = MountRules.bump_outcome(wb, wa, closing_speed_mps)
	var loss_a: float = float(out_a["speed_loss"])
	var loss_b: float = float(out_b["speed_loss"])
	var push_a_mps: float = float(out_a["push_mps"])
	var push_b_mps: float = float(out_b["push_mps"])

	var fb: Vector3 = Vector3(fallback_right_ws.x, 0.0, fallback_right_ws.z)
	var right_ws: Vector3 = fb.normalized() if fb.length_squared() > 1e-6 else Vector3.RIGHT
	var away_a: Vector3 = Vector3(pos_a.x - pos_b.x, 0.0, pos_a.z - pos_b.z)
	if away_a.length_squared() > 1e-6:
		away_a = away_a.normalized()
	else:
		away_a = right_ws
	var lat_a: float = away_a.dot(right_ws)
	if absf(lat_a) < MIN_LATERAL_FRACTION:
		var side_sign: float = signf(lat_a) if absf(lat_a) > 1e-4 else 1.0
		var target_lat: float = side_sign * MIN_LATERAL_FRACTION
		var along_fwd: Vector3 = away_a - right_ws * lat_a
		var fwd_len: float = along_fwd.length()
		var rem_fwd: float = sqrt(maxf(0.0, 1.0 - target_lat * target_lat))
		if fwd_len > 1e-6:
			away_a = along_fwd * (rem_fwd / fwd_len) + right_ws * target_lat
		else:
			away_a = right_ws * side_sign
	var away_b: Vector3 = -away_a

	return {
		"share_a": share_a,
		"share_b": share_b,
		"speed_loss_a": loss_a,
		"speed_loss_b": loss_b,
		"push_speed_a": push_a_mps,
		"push_speed_b": push_b_mps,
		"push_vel_a": away_a * push_a_mps,
		"push_vel_b": away_b * push_b_mps,
		"push_decay_sec": PUSH_DECAY_SEC,
		"closing_speed_mps": closing_speed_mps,
		"level_a": String(out_a["level"]),
		"level_b": String(out_b["level"]),
	}


static func compute_mount_bump(
	mount_a: StringName,
	pos_a: Vector3,
	airborne_a: bool,
	vy_a: float,
	mount_b: StringName,
	pos_b: Vector3,
	airborne_b: bool,
	vy_b: float,
	fallback_right_ws: Vector3 = Vector3.RIGHT,
	vel_a: Vector3 = Vector3.ZERO,
	vel_b: Vector3 = Vector3.ZERO
) -> Dictionary:
	var pounce_a: bool = is_lion_pounce(mount_a, airborne_a, vy_a)
	var pounce_b: bool = is_lion_pounce(mount_b, airborne_b, vy_b)
	var wa: float = effective_weight_kg(mount_a, airborne_a, vy_a)
	var wb: float = effective_weight_kg(mount_b, airborne_b, vy_b)
	var res: Dictionary = compute_bump_response(wa, wb, pos_a, pos_b, fallback_right_ws, vel_a, vel_b)
	res["weight_a_kg"] = wa
	res["weight_b_kg"] = wb
	res["pounce_a"] = pounce_a
	res["pounce_b"] = pounce_b
	return res


static func _make_pair_key(id_a: String, id_b: String) -> String:
	return "%s|%s" % [id_a, id_b] if id_a <= id_b else "%s|%s" % [id_b, id_a]


func step_cooldowns(delta: float) -> void:
	if delta <= 0.0 or _pair_cooldowns.is_empty():
		return
	var expired: Array[String] = []
	for k: Variant in _pair_cooldowns.keys():
		var ks: String = String(k)
		var rem: float = float(_pair_cooldowns[ks]) - delta
		if rem <= 0.0:
			expired.append(ks)
		else:
			_pair_cooldowns[ks] = rem
	for ks: String in expired:
		_pair_cooldowns.erase(ks)


func is_pair_safe(id_a: String, id_b: String) -> bool:
	var key: String = _make_pair_key(id_a, id_b)
	return float(_pair_cooldowns.get(key, 0.0)) > 0.0


func get_pair_cooldown(id_a: String, id_b: String) -> float:
	var key: String = _make_pair_key(id_a, id_b)
	return maxf(0.0, float(_pair_cooldowns.get(key, 0.0)))


func mark_pair_hit(id_a: String, id_b: String, cooldown_sec: float = PAIR_COOLDOWN_SEC) -> void:
	var key: String = _make_pair_key(id_a, id_b)
	_pair_cooldowns[key] = maxf(0.0, cooldown_sec)


static func _rival_velocity(rv: TailorRaceRival) -> Vector3:
	var fwd: Vector3 = -rv.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	var right: Vector3 = rv.global_transform.basis.x
	right.y = 0.0
	right = right.normalized() if right.length_squared() > 1e-6 else Vector3.RIGHT
	return fwd * rv.current_speed_mps + right * rv.get_lateral_velocity_mps() + Vector3(0.0, rv.get_vertical_velocity_mps(), 0.0)


func step_race(
	delta: float,
	is_racing: bool,
	player: RacerEntity,
	rivals: Array[TailorRaceRival]
) -> int:
	last_step_bumps.clear()
	if not is_racing or delta <= 0.0:
		return 0

	step_cooldowns(delta)
	var hits: int = 0

	# 1. Player vs each active, non-finished rival
	if player != null and is_instance_valid(player) and not player.physics_frozen:
		var p_gloco: GroundLocomotionController = player.locomotion as GroundLocomotionController
		if p_gloco != null:
			var p_pos: Vector3 = player.global_position
			var p_width: float = get_mount_width_m(player.mount_id)
			var p_air: bool = not player.is_on_floor()
			var p_vy: float = player.velocity.y
			var p_vel: Vector3 = player.velocity
			for rv: TailorRaceRival in rivals:
				if rv == null or not is_instance_valid(rv) or rv.finished:
					continue
				var r_id: String = "rival_%d" % rv.rival_index
				if is_pair_safe("player", r_id):
					continue
				var r_pos: Vector3 = rv.global_position
				var r_width: float = get_mount_width_m(rv.mount_id)
				if not is_overlapping(p_pos, p_width, r_pos, r_width):
					continue
				var resp: Dictionary = compute_mount_bump(
					player.mount_id, p_pos, p_air, p_vy,
					rv.mount_id, r_pos, rv.is_airborne(), rv.get_vertical_velocity_mps(),
					rv.global_transform.basis.x,
					p_vel, _rival_velocity(rv)
				)
				resp["id_a"] = "player"
				resp["id_b"] = r_id
				last_step_bumps.append(resp)
				p_gloco.apply_bump(
					float(resp["speed_loss_a"]),
					resp["push_vel_a"] as Vector3,
					PUSH_DECAY_SEC
				)
				rv.apply_bump(
					float(resp["speed_loss_b"]),
					resp["push_vel_b"] as Vector3,
					PUSH_DECAY_SEC
				)
				mark_pair_hit("player", r_id, PAIR_COOLDOWN_SEC)
				hits += 1
				total_bumps += 1

	# 2. Rival vs rival (non-finished only)
	var n: int = rivals.size()
	for i: int in range(n):
		var ra: TailorRaceRival = rivals[i]
		if ra == null or not is_instance_valid(ra) or ra.finished:
			continue
		var id_a: String = "rival_%d" % ra.rival_index
		var pos_a: Vector3 = ra.global_position
		var width_a: float = get_mount_width_m(ra.mount_id)
		var air_a: bool = ra.is_airborne()
		var vy_a: float = ra.get_vertical_velocity_mps()
		var vel_a: Vector3 = _rival_velocity(ra)
		for j: int in range(i + 1, n):
			var rb: TailorRaceRival = rivals[j]
			if rb == null or not is_instance_valid(rb) or rb.finished:
				continue
			var id_b: String = "rival_%d" % rb.rival_index
			if is_pair_safe(id_a, id_b):
				continue
			var pos_b: Vector3 = rb.global_position
			var width_b: float = get_mount_width_m(rb.mount_id)
			if not is_overlapping(pos_a, width_a, pos_b, width_b):
				continue
			var resp_rr: Dictionary = compute_mount_bump(
				ra.mount_id, pos_a, air_a, vy_a,
				rb.mount_id, pos_b, rb.is_airborne(), rb.get_vertical_velocity_mps(),
				ra.global_transform.basis.x,
				vel_a, _rival_velocity(rb)
			)
			resp_rr["id_a"] = id_a
			resp_rr["id_b"] = id_b
			last_step_bumps.append(resp_rr)
			ra.apply_bump(
				float(resp_rr["speed_loss_a"]),
				resp_rr["push_vel_a"] as Vector3,
				PUSH_DECAY_SEC
			)
			rb.apply_bump(
				float(resp_rr["speed_loss_b"]),
				resp_rr["push_vel_b"] as Vector3,
				PUSH_DECAY_SEC
			)
			mark_pair_hit(id_a, id_b, PAIR_COOLDOWN_SEC)
			hits += 1
			total_bumps += 1

	return hits
