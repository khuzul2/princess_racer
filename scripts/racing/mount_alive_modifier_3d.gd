class_name MountAliveModifier3D
extends SkeletonModifier3D

@export var breathing_enabled: bool = true
@export var blinking_enabled: bool = true
@export var ear_flick_enabled: bool = true
@export var jaw_alive_enabled: bool = true
@export var tail_wave_enabled: bool = true
@export var look_at_camera_enabled: bool = true
@export var wing_flutter_enabled: bool = true
@export var solid_wing_guard_enabled: bool = true
@export var frozen_for_turntable: bool = false

@export var breath_speed: float = 2.05
@export var breath_amplitude: float = 0.016
@export var max_look_yaw_deg: float = 16.0
@export var max_look_pitch_deg: float = 9.0
@export var look_smooth_speed: float = 4.2

var lift_overlay: Callable # takes off what MountCharacter has put on ahead of the skeleton's update, so that nothing turns twice
var ears_in_clips: bool = false # the clips move the ears themselves
var steady_forelegs: bool = false # they stand still while the chest between them widens
var has_wings: bool = false
var has_seated_rider: bool = false
var wind_gust_energy: float = 0.0
var override_look_target_ws: Vector3 = Vector3.ZERO
var use_override_look_target: bool = false
var _strike_bank_side: float = 0.0
var _strike_bank_elapsed: float = 0.0
var _strike_bank_duration: float = 0.0

var _time: float = 0.0
var _blink_timer: float = 2.4
var _blink_duration: float = 0.22
var _blink_elapsed: float = -1.0
var _ear_timer: float = 1.8
var _ear_elapsed: float = -1.0
var _ear_side: int = 0
var _current_yaw: float = 0.0
var _current_pitch: float = 0.0

var _cached_skel_id: int = 0
var _spine_indices: PackedInt32Array = PackedInt32Array()
var _idx_chest: int = -1
var _foreleg_indices: PackedInt32Array = PackedInt32Array()
var _foreleg_lean: PackedFloat32Array = PackedFloat32Array() # how far each foot stands beside its shoulder blade's own x axis
var _foreleg_slant: PackedByteArray = PackedByteArray() # 1: the blade leans inwards so far (lion) that a scale along its own x axis would lift the foot
var _neck_indices: PackedInt32Array = PackedInt32Array()
var _idx_head: int = -1
var _idx_jaw: int = -1
var _idx_ear_l: int = -1
var _idx_ear_r: int = -1
var _idx_lid_l: int = -1
var _idx_lid_r: int = -1
var _tail_indices: PackedInt32Array = PackedInt32Array()
var _whisker_l_indices: PackedInt32Array = PackedInt32Array()
var _whisker_r_indices: PackedInt32Array = PackedInt32Array()
var _wing_l_flutter_indices: PackedInt32Array = PackedInt32Array()
var _wing_r_flutter_indices: PackedInt32Array = PackedInt32Array()
var _idx_wing_sh_l: int = -1
var _idx_wing_sh_r: int = -1
var _idx_wing_el_l: int = -1
var _idx_wing_el_r: int = -1
var _idx_wing_wr_l: int = -1
var _idx_wing_wr_r: int = -1
var _wing_l_side_sign: float = -1.0
var _wing_r_side_sign: float = 1.0
var _mount_forward_sign: float = -1.0


func reset_procedural_state() -> void:
	_time = 0.0
	_blink_timer = 2.4
	_blink_elapsed = -1.0
	_ear_timer = 1.8
	_ear_elapsed = -1.0
	_ear_side = 0
	_current_yaw = 0.0
	_current_pitch = 0.0
	wind_gust_energy = 0.0
	_strike_bank_side = 0.0
	_strike_bank_elapsed = 0.0
	_strike_bank_duration = 0.0


func trigger_strike_wing_bank(side_sign: float, duration_sec: float = 0.38) -> void:
	## Coordinated Sky-Knight Wing Reflex: banks the strike-side wing +18 deg aft-upward during forward saber cuts!
	_strike_bank_side = signf(side_sign)
	_strike_bank_elapsed = 0.0
	_strike_bank_duration = maxf(0.12, duration_sec)


func set_strike_wing_bank_deterministic(side_sign: float, normalized_env: float) -> void:
	_strike_bank_side = signf(side_sign) if normalized_env > 0.005 else 0.0
	_strike_bank_duration = 1.0 if normalized_env > 0.005 else 0.0
	_strike_bank_elapsed = clampf(0.5 - 0.5 * (1.0 - normalized_env), 0.0, 1.0) if normalized_env > 0.005 else 0.0


func _process_modification_with_delta(delta: float) -> void:
	if frozen_for_turntable:
		return
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return
	if lift_overlay.is_valid():
		lift_overlay.call()
	var dt: float = clampf(delta, 0.0, 0.05)
	_time += dt
	wind_gust_energy = maxf(0.0, wind_gust_energy - dt * 1.8)
	if _strike_bank_duration > 0.0 and _strike_bank_elapsed < _strike_bank_duration:
		_strike_bank_elapsed += dt
		if _strike_bank_elapsed >= _strike_bank_duration:
			_strike_bank_side = 0.0
			_strike_bank_duration = 0.0

	if skel.get_instance_id() != _cached_skel_id:
		_cache_bone_indices(skel)

	if breathing_enabled:
		_apply_breathing(skel)
	if blinking_enabled:
		_apply_blinking(skel, dt)
	if ear_flick_enabled:
		_apply_ear_flicks(skel, dt)
	if jaw_alive_enabled:
		_apply_jaw_breathing(skel)
	if tail_wave_enabled:
		_apply_tail_wave(skel)
	if look_at_camera_enabled:
		_apply_head_look_at(skel, dt)
	if wing_flutter_enabled and has_wings:
		_apply_wing_flutter(skel)
	if solid_wing_guard_enabled and has_wings:
		_apply_solid_wing_guard(skel)


func _cache_bone_indices(skel: Skeleton3D) -> void:
	_cached_skel_id = skel.get_instance_id()
	_spine_indices.clear()
	_neck_indices.clear()
	_tail_indices.clear()
	_foreleg_indices.clear()
	_foreleg_lean.clear()
	_foreleg_slant.clear()
	_whisker_l_indices.clear()
	_whisker_r_indices.clear()
	_wing_l_flutter_indices.clear()
	_wing_r_flutter_indices.clear()

	_idx_chest = skel.find_bone("Chest")
	for side: String in ["L", "R"]:
		var leg: int = skel.find_bone("Scapula_" + side)
		var foot: int = skel.find_bone("FrontFoot_" + side)
		if leg >= 0 and foot >= 0 and skel.get_bone_parent(leg) == _idx_chest:
			_foreleg_indices.append(leg)
			var reach: Vector3 = skel.get_bone_global_rest(leg).affine_inverse() * skel.get_bone_global_rest(foot).origin
			var slant: bool = absf(skel.get_bone_rest(leg).basis.x.normalized().x) < 0.995
			_foreleg_slant.append(1 if slant else 0)
			_foreleg_lean.append((skel.get_bone_rest(leg).basis * (reach * Vector3(1.0 if slant else 0.0, 1.0, 1.0))).x)
	_idx_head = skel.find_bone("Head")
	_idx_jaw = skel.find_bone("Jaw")
	_idx_ear_l = skel.find_bone("Ear_L")
	_idx_ear_r = skel.find_bone("Ear_R")
	_idx_lid_l = skel.find_bone("EyelidUpper_L")
	_idx_lid_r = skel.find_bone("EyelidUpper_R")
	_idx_wing_sh_l = skel.find_bone("WingShoulder_L")
	_idx_wing_sh_r = skel.find_bone("WingShoulder_R")
	_idx_wing_el_l = skel.find_bone("WingElbow_L")
	_idx_wing_el_r = skel.find_bone("WingElbow_R")
	_idx_wing_wr_l = skel.find_bone("WingWrist_L")
	_idx_wing_wr_r = skel.find_bone("WingWrist_R")
	if _idx_wing_sh_l >= 0:
		_wing_l_side_sign = -1.0 if skel.get_bone_global_rest(_idx_wing_sh_l).origin.x < 0.0 else 1.0
	if _idx_wing_sh_r >= 0:
		_wing_r_side_sign = 1.0 if skel.get_bone_global_rest(_idx_wing_sh_r).origin.x >= 0.0 else -1.0

	for i: int in range(1, 6):
		var s_idx: int = skel.find_bone("Spine_%02d" % i)
		if s_idx >= 0:
			_spine_indices.append(s_idx)
		var n_idx: int = skel.find_bone("Neck_%02d" % i)
		if n_idx >= 0:
			_neck_indices.append(n_idx)

	for i: int in range(1, 11):
		var t_idx: int = skel.find_bone("Tail_%02d" % i)
		if t_idx >= 0:
			_tail_indices.append(t_idx)

	for i: int in range(1, 4):
		var wl: int = skel.find_bone("Whisker_L_%02d" % i)
		if wl >= 0:
			_whisker_l_indices.append(wl)
		var wr: int = skel.find_bone("Whisker_R_%02d" % i)
		if wr >= 0:
			_whisker_r_indices.append(wr)

	# Discover wingtip / wrist / multi-finger WingDigit bones across avian & draconic wing rigs
	var bcount: int = skel.get_bone_count()
	for bi: int in range(bcount):
		var bname: String = skel.get_bone_name(bi)
		var is_flutter_bone: bool = (
			bname.begins_with("WingWrist_")
			or bname.begins_with("WingTip_")
			or bname.begins_with("WingDigit")
			or bname.begins_with("WingFeather")
		)
		if not is_flutter_bone:
			continue
		if bname.ends_with("_L") or bname.contains("_L_"):
			_wing_l_flutter_indices.append(bi)
		elif bname.ends_with("_R") or bname.contains("_R_"):
			_wing_r_flutter_indices.append(bi)

	var pelvis_idx: int = skel.find_bone("Pelvis")
	if _idx_head >= 0 and pelvis_idx >= 0:
		var dz: float = skel.get_bone_global_rest(_idx_head).origin.z - skel.get_bone_global_rest(pelvis_idx).origin.z
		_mount_forward_sign = 1.0 if dz >= 0.0 else -1.0


func _apply_breathing(skel: Skeleton3D) -> void:
	# Zero-Elevator-Bounce Guarantee: NEVER translate or pitch Pelvis/Root/Spine chains that carry planted legs.
	# Apply subtle lateral ribcage scale on Chest + gentle counter-breathing pitch strictly on Neck_01 & Head.
	var wave: float = sin(_time * breath_speed)
	if _idx_chest >= 0:
		var rest_sc: Vector3 = skel.get_bone_rest(_idx_chest).basis.get_scale()
		var expand_x: float = 1.0 + wave * 0.012
		skel.set_bone_pose_scale(_idx_chest, Vector3(rest_sc.x * expand_x, rest_sc.y, rest_sc.z))
		if steady_forelegs:
			for i: int in range(_foreleg_indices.size()):
				var leg: int = _foreleg_indices[i]
				skel.set_bone_pose_position(leg, (skel.get_bone_pose_position(leg) - Vector3(_foreleg_lean[i] * (expand_x - 1.0), 0.0, 0.0)) / Vector3(expand_x, 1.0, 1.0))
				if _foreleg_slant[i] == 0:
					skel.set_bone_pose_scale(leg, skel.get_bone_pose_scale(leg) / Vector3(expand_x, 1.0, 1.0))

	if not _neck_indices.is_empty():
		var n0: int = _neck_indices[0]
		var q_n0: Quaternion = skel.get_bone_pose_rotation(n0)
		skel.set_bone_pose_rotation(n0, (q_n0 * Quaternion(Vector3.RIGHT, wave * breath_amplitude * 0.60)).normalized())
	if _idx_head >= 0:
		var q_h: Quaternion = skel.get_bone_pose_rotation(_idx_head)
		skel.set_bone_pose_rotation(_idx_head, (q_h * Quaternion(Vector3.RIGHT, -wave * breath_amplitude * 0.35)).normalized())


func _apply_blinking(skel: Skeleton3D, dt: float) -> void:
	if _idx_lid_l < 0 and _idx_lid_r < 0:
		return
	var blink_w: float = 0.0
	if _blink_elapsed >= 0.0:
		_blink_elapsed += dt
		if _blink_elapsed >= _blink_duration:
			_blink_elapsed = -1.0
			_blink_timer = 3.2 + fmod(_time * 1.37, 2.1)
		else:
			var t: float = _blink_elapsed / _blink_duration
			if t < 0.35:
				blink_w = t / 0.35
			elif t < 0.50:
				blink_w = 1.0
			else:
				blink_w = maxf(0.0, 1.0 - (t - 0.50) / 0.50)
			blink_w = blink_w * blink_w * (3.0 - 2.0 * blink_w)
	else:
		_blink_timer -= dt
		if _blink_timer <= 0.0:
			_blink_elapsed = 0.0

	# Base eyelid pose on rest rotation (non-cumulative)
	var blink_rad: float = blink_w * 0.52 * _mount_forward_sign
	var q_blink: Quaternion = Quaternion(Vector3.RIGHT, blink_rad)
	if _idx_lid_l >= 0:
		var rest_l: Quaternion = skel.get_bone_rest(_idx_lid_l).basis.get_rotation_quaternion()
		skel.set_bone_pose_rotation(_idx_lid_l, (rest_l * q_blink).normalized())
	if _idx_lid_r >= 0:
		var rest_r: Quaternion = skel.get_bone_rest(_idx_lid_r).basis.get_rotation_quaternion()
		skel.set_bone_pose_rotation(_idx_lid_r, (rest_r * q_blink).normalized())


func _apply_ear_flicks(skel: Skeleton3D, dt: float) -> void:
	if _idx_ear_l < 0 and _idx_ear_r < 0:
		return
	var flick_w: float = 0.0
	if _ear_elapsed >= 0.0:
		_ear_elapsed += dt
		if _ear_elapsed >= 0.36:
			_ear_elapsed = -1.0
			_ear_timer = 2.6 + fmod(_time * 1.91, 2.8)
			_ear_side = (_ear_side + 1) % 3
		else:
			flick_w = sin((_ear_elapsed / 0.36) * PI)
	else:
		_ear_timer -= dt
		if _ear_timer <= 0.0:
			_ear_elapsed = 0.0

	# Base ear pose on rest rotation (non-cumulative)
	var idle_l: float = sin(_time * 1.35) * 0.035 + (flick_w * 0.22 if (_ear_side == 0 or _ear_side == 2) else 0.0)
	var idle_r: float = sin(_time * 1.35 + 0.9) * 0.035 + (flick_w * 0.22 if (_ear_side == 1 or _ear_side == 2) else 0.0)
	if _idx_ear_l >= 0:
		skel.set_bone_pose_rotation(_idx_ear_l, _ear_pose(skel, _idx_ear_l, idle_l))
	if _idx_ear_r >= 0:
		skel.set_bone_pose_rotation(_idx_ear_r, _ear_pose(skel, _idx_ear_r, -idle_r))


func _ear_pose(skel: Skeleton3D, bone: int, flick: float) -> Quaternion:
	var rest: Quaternion = skel.get_bone_rest(bone).basis.get_rotation_quaternion()
	if not ears_in_clips:
		return (rest * Quaternion(Vector3.FORWARD, flick)).normalized()
	# the clip has set the ear anew this frame; it flicks outward, away from the bridle, and only while the clip leaves it alone
	var posed: Quaternion = skel.get_bone_pose_rotation(bone)
	return (posed * Quaternion(Vector3.FORWARD, -flick * (1.0 - smoothstep(0.05, 0.20, posed.angle_to(rest))))).normalized()


func _apply_jaw_breathing(skel: Skeleton3D) -> void:
	if _idx_jaw >= 0:
		var jaw_open: float = (0.5 + 0.5 * sin(_time * breath_speed - 0.6)) * 0.028 * (-_mount_forward_sign)
		var q_j: Quaternion = skel.get_bone_pose_rotation(_idx_jaw)
		skel.set_bone_pose_rotation(_idx_jaw, (q_j * Quaternion(Vector3.RIGHT, jaw_open)).normalized())

	# Optional gentle barbel whisker float on Kirin
	var gust_m: float = 1.0 + wind_gust_energy * 1.8
	for i: int in range(_whisker_l_indices.size()):
		var wl: int = _whisker_l_indices[i]
		var w_ang: float = sin(_time * 2.6 - float(i) * 0.65) * 0.045 * gust_m
		skel.set_bone_pose_rotation(wl, (skel.get_bone_pose_rotation(wl) * Quaternion(Vector3.UP, w_ang)).normalized())
	for i: int in range(_whisker_r_indices.size()):
		var wr: int = _whisker_r_indices[i]
		var w_ang: float = sin(_time * 2.6 - float(i) * 0.65 + 0.5) * 0.045 * gust_m
		skel.set_bone_pose_rotation(wr, (skel.get_bone_pose_rotation(wr) * Quaternion(Vector3.UP, -w_ang)).normalized())


func _apply_tail_wave(skel: Skeleton3D) -> void:
	var t_count: int = _tail_indices.size()
	if t_count == 0:
		return
	var gust_m: float = 1.0 + wind_gust_energy * 1.5
	for i: int in range(t_count):
		var t_idx: int = _tail_indices[i]
		var phase: float = _time * 2.15 - float(i) * 0.52
		var amp: float = lerpf(0.014, 0.036, float(i) / maxf(1.0, float(t_count - 1))) * gust_m
		var q_wave: Quaternion = Quaternion(Vector3.UP, sin(phase) * amp) * Quaternion(Vector3.RIGHT, cos(phase * 0.7) * amp * 0.35)
		skel.set_bone_pose_rotation(t_idx, (skel.get_bone_pose_rotation(t_idx) * q_wave).normalized())


func _apply_head_look_at(skel: Skeleton3D, dt: float) -> void:
	if _idx_head < 0 or not skel.is_inside_tree():
		return
	var target_ws: Vector3 = Vector3.ZERO
	var has_target: bool = false
	if use_override_look_target:
		target_ws = override_look_target_ws
		has_target = true
	else:
		var vp: Viewport = skel.get_viewport()
		var cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if cam != null and cam.is_inside_tree():
			target_ws = cam.global_position
			has_target = true

	var desired_yaw: float = 0.0
	var desired_pitch: float = 0.0
	if has_target:
		var head_local: Vector3 = skel.get_bone_global_pose(_idx_head).origin
		var target_local: Vector3 = skel.global_transform.affine_inverse() * target_ws
		var to_t: Vector3 = target_local - head_local
		if to_t.length_squared() > 0.04:
			var fwd_z: float = to_t.z * _mount_forward_sign
			if fwd_z > 0.15:
				var raw_yaw: float = atan2(to_t.x * _mount_forward_sign, fwd_z)
				var raw_pitch: float = atan2(-to_t.y, maxf(0.15, sqrt(to_t.x * to_t.x + fwd_z * fwd_z)))
				var max_y: float = deg_to_rad(max_look_yaw_deg)
				var max_p: float = deg_to_rad(max_look_pitch_deg)
				desired_yaw = clampf(raw_yaw, -max_y, max_y)
				desired_pitch = clampf(raw_pitch, -max_p, max_p)

	var alpha: float = minf(1.0, dt * look_smooth_speed)
	_current_yaw = lerpf(_current_yaw, desired_yaw, alpha)
	_current_pitch = lerpf(_current_pitch, desired_pitch, alpha)

	if absf(_current_yaw) < 0.0005 and absf(_current_pitch) < 0.0005:
		return

	# Distribute 55% of look-at smoothly across Neck_01..05 and 45% on Head in TRUE skeleton model space
	# (never rotating around bone-local +Y longitudinal snout axis, which rolled camera-side eyes under cheek skin!)
	var neck_n: int = _neck_indices.size()
	if neck_n > 0:
		var weight_sum: float = float(neck_n * (neck_n + 1)) * 0.5
		for i: int in range(neck_n):
			var w: float = (float(i + 1) / weight_sum) * 0.55
			var n_idx: int = _neck_indices[i]
			_rotate_bone_in_model_space(skel, n_idx, _current_yaw * w, _current_pitch * _mount_forward_sign * w)

	_rotate_bone_in_model_space(skel, _idx_head, _current_yaw * 0.45, _current_pitch * _mount_forward_sign * 0.45)


func _rotate_bone_in_model_space(skel: Skeleton3D, b_idx: int, yaw_rad: float, pitch_rad: float) -> void:
	if b_idx < 0:
		return
	var q_model: Quaternion = Quaternion(Vector3.UP, yaw_rad) * Quaternion(Vector3.RIGHT, pitch_rad)
	var p_idx: int = skel.get_bone_parent(b_idx)
	var p_basis: Basis = skel.get_bone_global_pose(p_idx).basis.orthonormalized() if p_idx >= 0 else Basis.IDENTITY
	var cur_g_basis: Basis = skel.get_bone_global_pose(b_idx).basis.orthonormalized()
	var new_l_basis: Basis = p_basis.inverse() * (Basis(q_model) * cur_g_basis)
	skel.set_bone_pose_rotation(b_idx, new_l_basis.orthonormalized().get_rotation_quaternion().normalized())


func _apply_wing_flutter(skel: Skeleton3D) -> void:
	var gust_boost: float = 1.0 + wind_gust_energy * 2.2
	for i: int in range(_wing_l_flutter_indices.size()):
		var bi: int = _wing_l_flutter_indices[i]
		var fl: float = sin(_time * 3.1 - float(i) * 0.35) * 0.020 * gust_boost
		skel.set_bone_pose_rotation(bi, (skel.get_bone_pose_rotation(bi) * Quaternion(Vector3.FORWARD, fl)).normalized())
	for i: int in range(_wing_r_flutter_indices.size()):
		var bi: int = _wing_r_flutter_indices[i]
		var fl: float = sin(_time * 3.1 - float(i) * 0.35) * 0.020 * gust_boost
		skel.set_bone_pose_rotation(bi, (skel.get_bone_pose_rotation(bi) * Quaternion(Vector3.FORWARD, -fl)).normalized())


func _apply_solid_wing_guard(skel: Skeleton3D) -> void:
	# Runtime medial wing-adduction clamp: prevents procedural banking/wind/flutter from pushing WingShoulder/WingElbow into the barrel.
	_clamp_wing_side_outward(skel, _idx_wing_sh_l, _idx_wing_el_l, _idx_wing_wr_l, _wing_l_side_sign)
	_clamp_wing_side_outward(skel, _idx_wing_sh_r, _idx_wing_el_r, _idx_wing_wr_r, _wing_r_side_sign)


func _clamp_wing_side_outward(skel: Skeleton3D, sh_idx: int, el_idx: int, wr_idx: int, side_sign: float) -> void:
	if sh_idx < 0 or el_idx < 0:
		return
	var sh_o: Vector3 = skel.get_bone_global_pose(sh_idx).origin
	var el_o: Vector3 = skel.get_bone_global_pose(el_idx).origin

	# Seated-Rider Twist-Free Angelic V-Dihedral Guard:
	# Measure shoulder-to-wrist span angle (wr_o - sh_o) so flexed-wrist avian recovery upstrokes are detected accurately,
	# and rotate ONLY WingShoulder_L/R smoothly around model FORWARD to a 48-deg V-dihedral (zero WingElbow feather twist, 100% rider & lance clearance!).
	if has_seated_rider:
		var tip_o: Vector3 = skel.get_bone_global_pose(wr_idx).origin if wr_idx >= 0 else el_o
		var dy_up: float = tip_o.y - sh_o.y
		var bank_env: float = 0.0
		if _strike_bank_duration > 0.0 and _strike_bank_side != 0.0 and signf(side_sign) == signf(_strike_bank_side):
			var u_b: float = clampf(_strike_bank_elapsed / maxf(0.05, _strike_bank_duration), 0.0, 1.0)
			bank_env = sin(u_b * PI)
		if dy_up > 0.06:
			var dx_out: float = maxf(0.0, (tip_o.x - sh_o.x) * side_sign)
			var ang_from_vert: float = atan2(dx_out, dy_up)
			# Wing tips that stand behind the rider may stay steep there: those of dragon and wyvern at rest, feathered ones in a dive.
			var stands_behind: float = smoothstep(0.45, 0.70, (sh_o.z - tip_o.z) * _mount_forward_sign)
			var min_v_half_ang: float = deg_to_rad(lerpf(lerpf(48.0, 14.0, stands_behind), 72.0, bank_env))
			var need_roll: float = maxf(0.0, min_v_half_ang - ang_from_vert) * smoothstep(0.06, 0.20, dy_up)
			var aft_yaw: float = side_sign * _mount_forward_sign * (need_roll * 0.16 + deg_to_rad(24.0) * bank_env)
			var total_roll: float = side_sign * (need_roll + deg_to_rad(14.0) * bank_env)
			if absf(aft_yaw) > 0.001 or absf(total_roll) > 0.001:
				_rotate_wing_root_dihedral_model_space(skel, sh_idx, aft_yaw, total_roll)
		elif bank_env > 0.01:
			var aft_y2: float = side_sign * _mount_forward_sign * deg_to_rad(10.0) * bank_env
			_rotate_wing_root_dihedral_model_space(skel, sh_idx, aft_y2, 0.0)
		return

	var min_lat_el: float = 0.28
	var min_lat_wr: float = 0.30
	var el_lat: float = el_o.x * side_sign
	if el_lat < min_lat_el:
		var deficit: float = min_lat_el - el_lat
		var arm_len: float = maxf(0.15, sh_o.distance_to(el_o))
		var push_rad: float = clampf(asin(clampf(deficit / arm_len, 0.0, 0.92)), 0.0, 0.55)
		var yaw_corr: float = push_rad * (-side_sign) * _mount_forward_sign
		_rotate_bone_in_model_space(skel, sh_idx, yaw_corr, 0.0)
	if wr_idx >= 0:
		var el_o2: Vector3 = skel.get_bone_global_pose(el_idx).origin
		var wr_o: Vector3 = skel.get_bone_global_pose(wr_idx).origin
		var wr_lat: float = wr_o.x * side_sign
		if wr_lat < min_lat_wr:
			var deficit_w: float = min_lat_wr - wr_lat
			var fore_len: float = maxf(0.15, el_o2.distance_to(wr_o))
			var push_w: float = clampf(asin(clampf(deficit_w / fore_len, 0.0, 0.92)), 0.0, 0.55)
			var yaw_w: float = push_w * (-side_sign) * _mount_forward_sign
			_rotate_bone_in_model_space(skel, el_idx, yaw_w, 0.0)


static func _rotate_wing_root_dihedral_model_space(skel: Skeleton3D, b_idx: int, yaw_rad: float, roll_fwd_rad: float) -> void:
	if b_idx < 0:
		return
	var q_model: Quaternion = Quaternion(Vector3.UP, yaw_rad) * Quaternion(Vector3.FORWARD, roll_fwd_rad)
	var p_idx: int = skel.get_bone_parent(b_idx)
	var p_basis: Basis = skel.get_bone_global_pose(p_idx).basis.orthonormalized() if p_idx >= 0 else Basis.IDENTITY
	var cur_g_basis: Basis = skel.get_bone_global_pose(b_idx).basis.orthonormalized()
	var new_l_basis: Basis = p_basis.inverse() * (Basis(q_model) * cur_g_basis)
	skel.set_bone_pose_rotation(b_idx, new_l_basis.orthonormalized().get_rotation_quaternion().normalized())
