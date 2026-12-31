class_name AerodynamicPhysicsController
extends Node

enum WindPreset {
	CALM = 0,
	BREEZE = 1,
	GALE = 2,
}

const WIND_PRESET_LABELS: PackedStringArray = ["Calm", "Breeze", "Gale"]
const JUMP_DURATION: float = 0.85

var wind_preset: WindPreset = WindPreset.CALM
var speed_mps: float = 0.0
var wind_strength_mps: float = 0.0
var wind_horiz_deg: float = 0.0
var wind_vert_deg: float = 0.0
var _use_vector_mode: bool = false
var _ambient_world_wind_mps: Vector3 = Vector3.ZERO
var _filtered_wind_mps_world: Vector3 = Vector3.ZERO

var _rig_root: Node3D = null
var _cloth_cage_sim: SpringBoneSimulator3D = null
var _layered_cloth_mod: LayeredClothPhysicsModifier3D = null
var _hair_physics_mods: Array[AnimeHairPhysicsModifier3D] = []
var _cloth_cage_chains: PackedStringArray = PackedStringArray()
var _spring_simulators: Array[SpringBoneSimulator3D] = []
var _aero_materials: Array[ShaderMaterial] = []

var _time_acc: float = 0.0
var _gust_timer: float = 0.0
var _gust_strength: float = 0.0
var _jump_active: bool = false
var _jump_time: float = 0.0
var _base_rig_y: float = 0.0
var suppress_rig_jump_y: bool = false
## While this answers true, the lift of a jump stays as it is: a blow that is frozen in the air holds all of her.
var is_jump_held: Callable = Callable()
var _prev_yaw: float = 0.0
var _has_prev_yaw: bool = false

var current_wind_local: Vector3 = Vector3.ZERO
var current_jump_billow: float = 0.0


func bind_rig(rig_root: Node3D) -> void:
	_rig_root = rig_root
	if _rig_root != null:
		_base_rig_y = _rig_root.position.y
		_prev_yaw = _rig_root.global_rotation.y
		_has_prev_yaw = true


func set_targets(simulators: Array[SpringBoneSimulator3D], materials: Array[ShaderMaterial]) -> void:
	_spring_simulators = simulators
	_aero_materials = materials


func set_cloth_cage_simulator(sim: SpringBoneSimulator3D, chain_names: PackedStringArray) -> void:
	_cloth_cage_sim = sim
	_cloth_cage_chains = chain_names


func set_layered_cloth_modifier(mod: LayeredClothPhysicsModifier3D) -> void:
	_layered_cloth_mod = mod


func set_hair_physics_modifiers(mods: Array[AnimeHairPhysicsModifier3D]) -> void:
	_hair_physics_mods = mods


func set_wind_preset(preset: WindPreset) -> void:
	_use_vector_mode = false
	wind_preset = preset
	if preset == WindPreset.CALM and speed_mps <= 0.05:
		wind_strength_mps = 0.0
		_filtered_wind_mps_world = Vector3.ZERO


func cycle_wind_preset() -> WindPreset:
	_use_vector_mode = false
	wind_preset = ((int(wind_preset) + 1) % 3) as WindPreset
	return wind_preset


func get_wind_preset_label() -> String:
	var idx: int = clampi(int(wind_preset), 0, WIND_PRESET_LABELS.size() - 1)
	return WIND_PRESET_LABELS[idx]


func set_forward_speed(mps: float) -> void:
	_use_vector_mode = false
	speed_mps = clampf(mps, 0.0, 28.0)
	if speed_mps <= 0.05 and wind_preset == WindPreset.CALM:
		wind_strength_mps = 0.0
		_filtered_wind_mps_world = Vector3.ZERO


func set_wind_vector(strength_mps: float, horiz_deg: float, vert_deg: float) -> void:
	_use_vector_mode = true
	wind_strength_mps = clampf(strength_mps, 0.0, 28.0)
	wind_horiz_deg = clampf(horiz_deg, -180.0, 180.0)
	wind_vert_deg = clampf(vert_deg, -45.0, 45.0)
	if wind_strength_mps < 0.005:
		wind_strength_mps = 0.0
		wind_preset = WindPreset.CALM
		speed_mps = 0.0


func get_wind_vector_params() -> Dictionary:
	return {
		"strength_mps": wind_strength_mps,
		"horiz_deg": wind_horiz_deg,
		"vert_deg": wind_vert_deg,
	}


func set_ambient_world_wind_mps(wind_ws: Vector3) -> void:
	_ambient_world_wind_mps = wind_ws.limit_length(28.0)


func trigger_wind_gust(strength: float = 1.6, duration: float = 1.8) -> void:
	_gust_strength = maxf(_gust_strength, strength)
	_gust_timer = maxf(_gust_timer, duration)


func trigger_jump_billow() -> void:
	_jump_active = true
	_jump_time = 0.0


func reset_jump() -> void:
	_jump_active = false
	_jump_time = 0.0
	current_jump_billow = 0.0
	_has_prev_yaw = false
	if _rig_root != null:
		_rig_root.position.y = _base_rig_y


func reset_wind_history() -> void:
	_has_prev_yaw = false


func is_jumping() -> bool:
	return _jump_active


func step_aerodynamics(delta: float) -> void:
	_time_acc += delta

	# 1. Compute target 3D physical wind velocity (m/s) in world space
	var back_dir_ws: Vector3 = Vector3(0.0, 0.0, 1.0)
	var right_dir_ws: Vector3 = Vector3(1.0, 0.0, 0.0)
	var up_dir_ws: Vector3 = Vector3(0.0, 1.0, 0.0)
	if _rig_root != null:
		back_dir_ws = _rig_root.global_basis.z.normalized()
		right_dir_ws = _rig_root.global_basis.x.normalized()
		up_dir_ws = _rig_root.global_basis.y.normalized()

	var target_wind_mps_world: Vector3 = Vector3.ZERO
	var wind_world: Vector3 = Vector3.ZERO

	if _use_vector_mode:
		if wind_strength_mps >= 0.005:
			var yr: float = deg_to_rad(wind_horiz_deg)
			var pr: float = deg_to_rad(wind_vert_deg)
			var w_dir_local: Vector3 = Vector3(sin(yr) * cos(pr), sin(pr), cos(yr) * cos(pr)).normalized()
			var w_dir_ws: Vector3 = (right_dir_ws * w_dir_local.x + up_dir_ws * w_dir_local.y + back_dir_ws * w_dir_local.z).normalized()
			# Gentle organic gust breath (+/- 8%) when wind is active
			var breath: float = 1.0 + 0.08 * sin(_time_acc * 3.2)
			target_wind_mps_world = w_dir_ws * (wind_strength_mps * breath)
		if _ambient_world_wind_mps.length_squared() > 0.0001:
			target_wind_mps_world = (target_wind_mps_world + _ambient_world_wind_mps).limit_length(28.0)
		# Smooth 0.28 s air-inertia filtering (snaps cleanly to exact 0.0000 at < 0.005!)
		var filt_alpha: float = 1.0 - exp(-delta / 0.28)
		_filtered_wind_mps_world = _filtered_wind_mps_world.lerp(target_wind_mps_world, filt_alpha)
		if target_wind_mps_world.length_squared() < 0.000025 and _filtered_wind_mps_world.length() < 0.005:
			_filtered_wind_mps_world = Vector3.ZERO
		wind_world = _filtered_wind_mps_world / 6.8
	else:
		# Legacy WindPreset + forward speed path (100% backward-compatible for existing tests)
		var preset_base: float = 0.0 if wind_preset == WindPreset.CALM else (0.58 if wind_preset == WindPreset.BREEZE else 1.48)
		if preset_base > 0.0001:
			var turb_x: float = sin(_time_acc * 2.3) * 0.45 + cos(_time_acc * 4.7) * 0.25
			var turb_z: float = cos(_time_acc * 1.9) * 0.35 + sin(_time_acc * 3.8) * 0.20
			wind_world = Vector3(
				preset_base * (0.82 + turb_x * 0.35),
				preset_base * 0.12 * sin(_time_acc * 3.1),
				preset_base * (0.28 + turb_z * 0.30)
			)

		if _gust_timer > 0.0:
			_gust_timer = maxf(0.0, _gust_timer - delta)
			var g_env: float = sin(clampf(_gust_timer / 1.8, 0.0, 1.0) * PI)
			wind_world += Vector3(1.15, 0.22, 0.48) * _gust_strength * g_env
			if _gust_timer <= 0.0:
				_gust_strength = 0.0

		if speed_mps > 0.05:
			var slip_norm: float = speed_mps / 28.0
			var slip_force: float = pow(slip_norm, 1.15) * 3.4
			wind_world += back_dir_ws * slip_force
			wind_world += right_dir_ws * (sin(_time_acc * (6.0 + slip_norm * 10.0)) * 0.26 * slip_norm)
			wind_world.y += 0.38 * slip_norm

		var target_legacy_mps: Vector3 = (wind_world * 6.8 + _ambient_world_wind_mps).limit_length(28.0)
		var filt_l: float = 1.0 - exp(-delta / 0.24)
		_filtered_wind_mps_world = _filtered_wind_mps_world.lerp(target_legacy_mps, filt_l)
		if target_legacy_mps.length_squared() < 0.000025 and _filtered_wind_mps_world.length() < 0.005:
			_filtered_wind_mps_world = Vector3.ZERO
		wind_world = _filtered_wind_mps_world / 6.8

	# 3. Interactive 0.85s Jump & Billow Arc on _rig_root
	var jump_force_y: float = 0.0
	var jump_billow: float = 0.0
	if _jump_active:
		if not (is_jump_held.is_valid() and bool(is_jump_held.call())):
			_jump_time += delta
		var u: float = clampf(_jump_time / JUMP_DURATION, 0.0, 1.0)
		var y_off: float = 0.0
		if u < 0.16:
			# Anticipation crouch
			var t0: float = u / 0.16
			y_off = -0.055 * sin(t0 * PI)
			jump_force_y = 0.25 * t0
			jump_billow = -0.15 * t0
		elif u < 0.48:
			# Launch upward (+a_y -> downward snap on coats & plumes)
			var t1: float = (u - 0.16) / 0.32
			y_off = 0.46 * sin(t1 * PI * 0.5)
			jump_force_y = lerpf(-1.65, 0.35, t1)
			jump_billow = lerpf(-0.35, 0.45, t1)
		elif u < 0.84:
			# Apex & descent (-v_y -> strong upward + radial outward open-coat, mantle, skirt & feather billow!)
			var t2: float = (u - 0.48) / 0.36
			y_off = 0.46 * cos(t2 * PI * 0.5)
			var billow_env: float = sin(t2 * PI)
			jump_force_y = 2.65 * (0.45 + 0.55 * billow_env)
			jump_billow = 1.35 * (0.35 + 0.65 * billow_env)
		else:
			# Crisp landing bounce & settle
			var t3: float = (u - 0.84) / 0.16
			y_off = -0.04 * sin(t3 * PI)
			jump_force_y = lerpf(0.85, 0.0, t3)
			jump_billow = lerpf(0.55, 0.0, t3)

		if _rig_root != null and not suppress_rig_jump_y:
			_rig_root.position.y = _base_rig_y + y_off

		if _jump_time >= JUMP_DURATION:
			_jump_active = false
			_jump_time = 0.0
			if _rig_root != null:
				_rig_root.position.y = _base_rig_y
	elif _rig_root != null and absf(_rig_root.position.y - _base_rig_y) > 0.0005:
		_rig_root.position.y = lerpf(_rig_root.position.y, _base_rig_y, minf(1.0, delta * 12.0))

	# 4. Turntable centrifugal whip (propagated to both cloth forcing and hair slipstream)
	var turntable_hair_slip_ws: Vector3 = Vector3.ZERO
	if _rig_root != null:
		var yaw_now: float = _rig_root.global_rotation.y
		if _has_prev_yaw and delta > 0.0001:
			var dyaw: float = wrapf(yaw_now - _prev_yaw, -PI, PI)
			var omega: float = clampf(dyaw / delta, -8.0, 8.0)
			if absf(omega) > 0.05:
				wind_world += right_dir_ws * (-omega * 0.24)
				turntable_hair_slip_ws = right_dir_ws * (-omega * 0.55) + back_dir_ws * (absf(omega) * 0.22)
				jump_billow = maxf(jump_billow, minf(absf(omega) * 0.10, 0.45))
		_prev_yaw = yaw_now
		_has_prev_yaw = true

	wind_world.y += jump_force_y * 0.36
	current_jump_billow = jump_billow

	# Convert world aerodynamic force into rig-local coordinates for GPU vertex shaders
	if _rig_root != null:
		current_wind_local = _rig_root.global_basis.inverse() * wind_world
	else:
		current_wind_local = wind_world

	# 5. Broadcast to all active SpringBoneSimulator3D chains (boosted response for supple socket plumes/spires/ribbons)
	for sim: SpringBoneSimulator3D in _spring_simulators:
		if not is_instance_valid(sim):
			continue
		var grav_scale: float = float(sim.get_meta("float_gravity_scale", 1.0))
		var is_socket_dyn: bool = bool(sim.get_meta("is_socket_dyn", false))
		var socket_mult: float = 1.95 if is_socket_dyn else 1.0
		var eff_force: Vector3 = wind_world * socket_mult * (0.48 + 0.56 * (1.0 / maxf(0.45, grav_scale)))
		if sim == _cloth_cage_sim:
			# Prevent low-gravity gossamer shawls/skirts from over-stretching or flipping over the face
			eff_force.y = minf(eff_force.y, 0.14)
			eff_force = eff_force.limit_length(2.4)
		elif is_socket_dyn:
			eff_force = eff_force.limit_length(3.8)
		else:
			# Tame hair SpringBoneSimulator3D force so hair trails gracefully downward-back (~25-35 deg), 0 horizontal 90 deg antennas!
			var h_mag: float = eff_force.length()
			if h_mag > 0.001:
				eff_force.y = minf(eff_force.y, 0.08) - h_mag * 0.22
				eff_force = eff_force.limit_length(0.58)
		if sim.has_method("set_external_force"):
			sim.call("set_external_force", eff_force)
		elif "external_force" in sim:
			sim.set("external_force", eff_force)

	# 5a. Forward physical m/s 3D wind vector + forcing + jump billow to Option W1-GPU / W3 LayeredClothPhysicsModifier3D
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
		_layered_cloth_mod.set_wind_velocity_mps(_filtered_wind_mps_world)
		_layered_cloth_mod.set_wind_forcing(wind_world, current_jump_billow)

	# 5a-ii. Forward physical m/s 3D wind velocity & jump state to Option H2 + H3 AnimeHairPhysicsModifier3D
	var hair_wind_ws: Vector3 = _filtered_wind_mps_world + turntable_hair_slip_ws
	for hmod: AnimeHairPhysicsModifier3D in _hair_physics_mods:
		if hmod != null and is_instance_valid(hmod):
			hmod.set_wind_and_jump_state(hair_wind_ws, _jump_active)

	# 5b. Radial Outward + Horizontal-Bell Jump Billow per-chain gravity direction on 99-bone Cloth Cage (fallback if active)
	if _cloth_cage_sim != null and is_instance_valid(_cloth_cage_sim) and _cloth_cage_sim.active:
		var rig_basis: Basis = _rig_root.global_basis if _rig_root != null else Basis.IDENTITY
		var billow_t: float = clampf(current_jump_billow, 0.0, 1.35)
		var slip_t: float = clampf(speed_mps / 28.0, 0.0, 1.0)
		var n_chains: int = mini(_cloth_cage_chains.size(), _cloth_cage_sim.setting_count)
		for ci: int in range(n_chains):
			var cname: String = _cloth_cage_chains[ci]
			var is_cape: bool = cname.begins_with("Cape_")
			var base_g: float = 0.55 if is_cape else 0.72
			if billow_t > 0.02:
				var rad_local: Vector3 = _chain_radial_dir_local(cname)
				var rad_ws: Vector3 = (rig_basis * rad_local).normalized()
				# Graceful 50-deg outward bell-cone on skirts & trailing horizontal wing-bell on capes (y <= 0.05, never flipping over face!)
				var flare_dir: Vector3 = (rad_ws * 0.96 + Vector3.DOWN * 0.18).normalized() if is_cape else (rad_ws * 0.86 + Vector3.DOWN * 0.58).normalized()
				_cloth_cage_sim.set_gravity_direction(ci, flare_dir)
				_cloth_cage_sim.set_gravity(ci, lerpf(base_g, 1.25 if is_cape else 1.22, minf(billow_t, 1.0)))
			elif slip_t > 0.08:
				var slip_dir: Vector3 = (Vector3.DOWN * (1.0 - slip_t * 0.42) + back_dir_ws * (slip_t * 1.05)).normalized()
				_cloth_cage_sim.set_gravity_direction(ci, slip_dir)
				_cloth_cage_sim.set_gravity(ci, lerpf(base_g, 1.35, slip_t))
			else:
				_cloth_cage_sim.set_gravity_direction(ci, Vector3.DOWN)
				_cloth_cage_sim.set_gravity(ci, base_g)

	# 6. Broadcast to all garment / accessory / hair ShaderMaterials & their outline next_pass
	for mat: ShaderMaterial in _aero_materials:
		if not is_instance_valid(mat):
			continue
		mat.set_shader_parameter("aero_wind_local", current_wind_local)
		mat.set_shader_parameter("aero_jump_billow", current_jump_billow)
		if mat.next_pass is ShaderMaterial:
			var np: ShaderMaterial = mat.next_pass as ShaderMaterial
			np.set_shader_parameter("aero_wind_local", current_wind_local)
			np.set_shader_parameter("aero_jump_billow", current_jump_billow)


func _chain_radial_dir_local(cname: String) -> Vector3:
	match cname:
		"Skirt_F_L": return Vector3(-0.38, 0.0, -0.92).normalized()
		"Skirt_F_R": return Vector3(0.38, 0.0, -0.92).normalized()
		"Skirt_FL": return Vector3(-0.88, 0.0, -0.48).normalized()
		"Skirt_FR": return Vector3(0.88, 0.0, -0.48).normalized()
		"Skirt_BL": return Vector3(-0.88, 0.0, 0.48).normalized()
		"Skirt_BR": return Vector3(0.88, 0.0, 0.48).normalized()
		"Skirt_B_L": return Vector3(-0.38, 0.0, 0.92).normalized()
		"Skirt_B_R": return Vector3(0.38, 0.0, 0.92).normalized()
		"Cape_L": return Vector3(-0.42, 0.0, 0.90).normalized()
		"Cape_C": return Vector3(0.0, 0.0, 1.0)
		"Cape_R": return Vector3(0.42, 0.0, 0.90).normalized()
		_: return Vector3(0.0, 0.0, 1.0)
