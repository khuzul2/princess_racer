class_name RacerChaseCamera3D
extends Node3D

# Unified 3-Mode Gameplay Camera Rig with 1:1 Princess-Creator Stage Cinematography:
#   - Flattering anime medium-telephoto lens (43..55 deg)
#   - Forward+-safe screen-space Iro-Trace inner crease calligraphy (anime_screen_crease.gdshader) excluding Princess face
#   - Camera-following drifting blossom petals & golden komorebi light motes
#   - Spring-arm Jolt collision avoidance, speed-reactive FOV surge, drift-apex lateral lead & boost shake.

const CREASE_SHADER_PATH: String = "res://shaders/anime_screen_crease.gdshader"

signal target_lock_switch_requested(dir_sign: int)

enum CameraMode {
	EXPLORER_ON_FOOT = 0,
	GROUND_CHASE = 1,
	AERIAL_FLIGHT = 2,
}

@export var explorer_distance_m: float = 4.35
@export var ground_chase_distance_m: float = 5.45
@export var flight_base_distance_m: float = 6.75
@export var mouse_sensitivity: float = 0.0034
@export var stick_look_speed_rad_s: float = 2.45

var camera: Camera3D = null
var camera_mode: CameraMode = CameraMode.EXPLORER_ON_FOOT
var target_explorer: OnFootExplorerController = null
var target_racer: RacerEntity = null

var cam_stiffness_mult: float = 1.0
var fov_surge_mult: float = 1.0
var h_offset_norm: float = 0.0
var mouse_look_blocked: bool = false

var _orbit_yaw_rad: float = 0.0
var _orbit_pitch_rad: float = -0.20
var _manual_orbit_hold_sec: float = 0.0
var _is_mmb_dragging: bool = false
var _bow_aim_active: bool = false
var _bow_draw_ratio: float = 0.0
var _combat_lock_target: Node3D = null
var _combat_charge_fov_offset: float = 0.0
var _fp_head_hidden_princess: PrincessCharacter = null
var _lock_switch_cooldown: float = 0.0
var _lock_flick_accum_x: float = 0.0

var _smoothed_focus_ws: Vector3 = Vector3.ZERO
var _smoothed_dist_m: float = 4.5
var _smoothed_fov_deg: float = 43.0
var _smoothed_roll_rad: float = 0.0
var _smoothed_lateral_lead: float = 0.0
var _smoothed_aim_right_m: float = 0.0
var _smoothed_aim_up_m: float = 0.0
var _fp_eye_smoothed_y: float = 0.0
var _fp_eye_initialized: bool = false
var _shake_trauma: float = 0.0
var _shake_time: float = 0.0
var _hit_kick_rot: Vector3 = Vector3.ZERO
var _hit_kick_rot_vel: Vector3 = Vector3.ZERO
var _hit_kick_pos_ws: Vector3 = Vector3.ZERO
var _hit_kick_pos_vel_ws: Vector3 = Vector3.ZERO
var _initialized_pose: bool = false

var _crease_quad: MeshInstance3D = null
var _crease_mat: ShaderMaterial = null
var _cam_attrs: CameraAttributesPractical = null
var _paint_strokes: PaintStrokes3D = null
var _ambient_particles: CPUParticles3D = null
var _ambient_particle_mat: StandardMaterial3D = null
var _petal_tex: ImageTexture = null
var _orb_tex: ImageTexture = null


func _ready() -> void:
	top_level = true
	if camera == null:
		camera = Camera3D.new()
		camera.name = "GameplayCamera3D"
		camera.fov = 43.0
		camera.near = 0.12
		camera.far = 1420.0
		camera.current = true
		add_child(camera)
	_setup_optical_bokeh_dof()
	_setup_screen_crease_quad()
	_setup_camera_atmosphere_particles()


func _setup_optical_bokeh_dof() -> void:
	if camera == null:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("configure_dof_quality_on_rendering_server"):
		gm.call("configure_dof_quality_on_rendering_server")
	else:
		RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
		RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_MEDIUM, true)
	_cam_attrs = CameraAttributesPractical.new()
	if gm != null and gm.has_method("apply_dof_to_camera_attributes"):
		gm.call("apply_dof_to_camera_attributes", _cam_attrs, 0.0, false, 10.0)
	else:
		_cam_attrs.dof_blur_far_enabled = true
		_cam_attrs.dof_blur_far_distance = 24.0
		_cam_attrs.dof_blur_far_transition = 165.0
		_cam_attrs.dof_blur_near_enabled = false
		_cam_attrs.dof_blur_amount = 0.023
	camera.attributes = _cam_attrs
	_paint_strokes = PaintStrokes3D.new()
	camera.add_child(_paint_strokes)
	if gm != null:
		_paint_strokes.apply(gm.call("get_paint_strokes"), int(gm.get("paint_strokes_style")))


func _setup_screen_crease_quad() -> void:
	if camera == null or not ResourceLoader.exists(CREASE_SHADER_PATH):
		return
	var crease_sh: Shader = ResourceLoader.load(CREASE_SHADER_PATH) as Shader
	if crease_sh == null:
		return
	_crease_mat = ShaderMaterial.new()
	_crease_mat.shader = crease_sh
	_crease_mat.render_priority = -2 # before the plants with soft edges, which may stand in front of her
	# Whisper-delicate Infinity Nikki couture inner crease relief only on close character/mount silhouettes (zero world cartoon lines!)
	_crease_mat.set_shader_parameter("line_opacity", 0.12)
	_crease_mat.set_shader_parameter("min_world_y", -25.0)
	_crease_mat.set_shader_parameter("max_subject_depth", 8.8)
	_crease_mat.set_shader_parameter("exclude_sphere_ws", Vector3(0.0, -99.0, 0.0))
	_crease_mat.set_shader_parameter("exclude_radius", 0.25)

	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	_crease_quad = MeshInstance3D.new()
	_crease_quad.name = "AnimeScreenCreaseQuad"
	_crease_quad.mesh = qm
	_crease_quad.material_override = _crease_mat
	_crease_quad.extra_cull_margin = 16384.0
	_crease_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(_crease_quad)


func _setup_camera_atmosphere_particles() -> void:
	if camera == null:
		return
	var orb_img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y: int in range(32):
		for x: int in range(32):
			var d: float = Vector2(float(x) - 15.5, float(y) - 15.5).length() / 15.0
			orb_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(clampf(1.0 - d, 0.0, 1.0), 1.9)))
	_orb_tex = ImageTexture.create_from_image(orb_img)

	var pet_img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y2: int in range(32):
		var ny: float = (float(y2) - 15.5) / 13.5
		for x2: int in range(32):
			var nx: float = (float(x2) - 15.5) / 9.5
			var notch: float = maxf(0.0, -ny - 0.55) * 0.45
			var dist: float = sqrt(nx * nx * (1.0 + ny * 0.25) + ny * ny) + notch
			var a: float = clampf((1.0 - dist) * 4.5, 0.0, 1.0)
			pet_img.set_pixel(x2, y2, Color(1.0, 1.0, 1.0, a))
	_petal_tex = ImageTexture.create_from_image(pet_img)

	_ambient_particles = CPUParticles3D.new()
	_ambient_particles.name = "CreatorBlossomAndMotes"
	_ambient_particles.local_coords = false
	_ambient_particles.position = Vector3(0.0, 1.2, -5.5)
	_ambient_particles.amount = 44
	_ambient_particles.lifetime = 5.8
	_ambient_particles.preprocess = 2.5
	_ambient_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_ambient_particles.emission_box_extents = Vector3(8.5, 3.6, 6.5)
	_ambient_particles.direction = Vector3(-0.35, -0.22, 0.12)
	_ambient_particles.spread = 36.0
	_ambient_particles.gravity = Vector3(0.0, -0.08, 0.0)
	_ambient_particles.initial_velocity_min = 0.25
	_ambient_particles.initial_velocity_max = 0.65
	_ambient_particles.scale_amount_min = 0.75
	_ambient_particles.scale_amount_max = 1.55

	var pq: QuadMesh = QuadMesh.new()
	pq.size = Vector2(0.075, 0.075)
	_ambient_particle_mat = StandardMaterial3D.new()
	_ambient_particle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ambient_particle_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_ambient_particle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ambient_particle_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_ambient_particle_mat.billboard_keep_scale = true
	_ambient_particle_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ambient_particle_mat.disable_fog = true
	_ambient_particle_mat.albedo_texture = _petal_tex
	_ambient_particle_mat.albedo_color = Color(1.0, 0.78, 0.86, 0.86)
	pq.material = _ambient_particle_mat
	_ambient_particles.mesh = pq
	camera.add_child(_ambient_particles)


func apply_atmosphere_preset(is_twilight: bool, use_petal: bool, part_col: Color, part_rise: bool) -> void:
	if _crease_mat != null:
		_crease_mat.set_shader_parameter("line_opacity", 0.24 if is_twilight else 0.12)
	if _ambient_particles != null and _ambient_particle_mat != null:
		_ambient_particle_mat.albedo_texture = _petal_tex if use_petal else _orb_tex
		_ambient_particle_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if use_petal else BaseMaterial3D.BLEND_MODE_ADD
		_ambient_particle_mat.albedo_color = part_col
		_ambient_particles.direction = Vector3(0.08, 0.35, 0.05) if part_rise else Vector3(-0.35, -0.22, 0.12)
		_ambient_particles.gravity = Vector3(0.0, 0.05, 0.0) if part_rise else Vector3(0.0, -0.08, 0.0)


func bind_explorer(explorer: OnFootExplorerController, snap_now: bool = false) -> void:
	target_explorer = explorer
	target_racer = null
	camera_mode = CameraMode.EXPLORER_ON_FOOT
	if snap_now and explorer != null:
		_orbit_yaw_rad = explorer.global_rotation.y
		_orbit_pitch_rad = -0.18
		_smoothed_focus_ws = explorer.get_camera_focus_world_position()
		_smoothed_dist_m = explorer_distance_m
		_smoothed_fov_deg = 43.0
		_initialized_pose = true


func bind_racer(racer: RacerEntity, snap_now: bool = false) -> void:
	target_racer = racer
	camera_mode = CameraMode.AERIAL_FLIGHT if (racer != null and racer.handling_profile != null and racer.handling_profile.is_flying_mount and racer.locomotion != null and racer.locomotion.is_flying_active()) else CameraMode.GROUND_CHASE
	if racer != null:
		_manual_orbit_hold_sec = 0.0
		if snap_now:
			_orbit_yaw_rad = racer.global_rotation.y
			_orbit_pitch_rad = -0.20
			_smoothed_focus_ws = racer.get_camera_focus_world_position()
			_smoothed_fov_deg = 44.5
			_initialized_pose = true


func trigger_boost_shake(intensity: float = 0.35) -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and not bool(sm.get("camera_shake_enabled")):
		return
	_shake_trauma = clampf(_shake_trauma + intensity, 0.0, 1.0)


func trigger_hit_kick(strike_dir_ws: Vector3, strength: float) -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and not bool(sm.get("camera_shake_enabled")):
		return
	var s: float = clampf(strength, 0.0, 1.0)
	var dir_ws: Vector3 = strike_dir_ws.normalized() if strike_dir_ws.length_squared() > 0.0001 else -global_transform.basis.z.normalized()
	var cam_basis: Basis = camera.global_transform.basis if camera != null else global_transform.basis
	var d: Vector3 = (cam_basis.inverse() * dir_ws).normalized()
	var a: float = deg_to_rad(lerpf(0.10, 0.60, s))
	var wanted_rot: Vector3 = Vector3(
		a * (0.55 * d.y + 0.45),
		-a * d.x,
		-0.45 * a * d.x
	)
	var wanted_pos: Vector3 = dir_ws * lerpf(0.004, 0.030, s)
	var rot_vel: Vector3 = wanted_rot * (44.0 / 0.546)
	var pos_vel: Vector3 = wanted_pos * (44.0 / 0.546)
	if rot_vel.length_squared() > _hit_kick_rot_vel.length_squared():
		_hit_kick_rot_vel = rot_vel
	if pos_vel.length_squared() > _hit_kick_pos_vel_ws.length_squared():
		_hit_kick_pos_vel_ws = pos_vel


func _step_hit_kick_springs(delta: float) -> void:
	if (
		_hit_kick_rot == Vector3.ZERO
		and _hit_kick_rot_vel == Vector3.ZERO
		and _hit_kick_pos_ws == Vector3.ZERO
		and _hit_kick_pos_vel_ws == Vector3.ZERO
	):
		return
	const MAX_STEP: float = 1.0 / 240.0
	const OMEGA_SQ: float = 44.0 * 44.0
	const TWO_ZETA_OMEGA: float = 2.0 * 0.5 * 44.0
	var rem: float = delta
	while rem > 0.0:
		var dt: float = minf(rem, MAX_STEP)
		rem -= dt
		var rot_acc: Vector3 = -OMEGA_SQ * _hit_kick_rot - TWO_ZETA_OMEGA * _hit_kick_rot_vel
		_hit_kick_rot_vel += rot_acc * dt
		_hit_kick_rot += _hit_kick_rot_vel * dt
		var pos_acc: Vector3 = -OMEGA_SQ * _hit_kick_pos_ws - TWO_ZETA_OMEGA * _hit_kick_pos_vel_ws
		_hit_kick_pos_vel_ws += pos_acc * dt
		_hit_kick_pos_ws += _hit_kick_pos_vel_ws * dt
	if _hit_kick_rot.length() < 0.00001 and _hit_kick_rot_vel.length() < 0.00001:
		_hit_kick_rot = Vector3.ZERO
		_hit_kick_rot_vel = Vector3.ZERO
	if _hit_kick_pos_ws.length() < 0.00001 and _hit_kick_pos_vel_ws.length() < 0.00001:
		_hit_kick_pos_ws = Vector3.ZERO
		_hit_kick_pos_vel_ws = Vector3.ZERO


func get_orbit_yaw_rad() -> float:
	return _orbit_yaw_rad


func get_orbit_pitch_rad() -> float:
	return _orbit_pitch_rad


func set_bow_aim_mode(active: bool, draw_ratio: float = 0.0) -> void:
	_bow_aim_active = active
	_bow_draw_ratio = clampf(draw_ratio, 0.0, 1.0) if active else 0.0
	if active:
		_manual_orbit_hold_sec = maxf(_manual_orbit_hold_sec, 0.45)


func set_combat_lock_target(tgt: Node3D) -> void:
	_combat_lock_target = tgt
	_lock_flick_accum_x = 0.0


func set_combat_charge_fov_offset(fov_deg: float) -> void:
	_combat_charge_fov_offset = clampf(fov_deg, -6.0, 4.0)


func _restore_fp_hidden_princess() -> void:
	if _fp_head_hidden_princess != null and is_instance_valid(_fp_head_hidden_princess):
		_fp_head_hidden_princess.set_first_person_head_hidden(false)
	_fp_head_hidden_princess = null


func snap_camera_azimuth_for_warmup(yaw_rad: float, pitch_rad: float = -0.14) -> void:
	_orbit_yaw_rad = wrapf(yaw_rad, -PI, PI)
	_orbit_pitch_rad = clampf(pitch_rad, -0.82, 0.34)
	_manual_orbit_hold_sec = 0.5
	var focus_pt: Vector3 = _smoothed_focus_ws
	if target_racer != null and is_instance_valid(target_racer) and target_racer.is_player_controlled:
		focus_pt = target_racer.get_camera_focus_world_position()
	elif target_explorer != null and is_instance_valid(target_explorer):
		focus_pt = target_explorer.get_camera_focus_world_position()
	var rot_b: Basis = Basis(Vector3.UP, _orbit_yaw_rad) * Basis(Vector3.RIGHT, _orbit_pitch_rad)
	global_position = focus_pt + rot_b.z * maxf(3.6, _smoothed_dist_m)
	if global_position.distance_squared_to(focus_pt) > 0.001:
		look_at(focus_pt, Vector3.UP)


func zoom_camera(step_m: float) -> void:
	explorer_distance_m = clampf(explorer_distance_m + step_m * 0.65, 2.6, 7.2)
	ground_chase_distance_m = clampf(ground_chase_distance_m + step_m, 3.8, 9.2)
	flight_base_distance_m = clampf(flight_base_distance_m + step_m * 1.15, 4.8, 12.0)


func _unhandled_input(event: InputEvent) -> void:
	if mouse_look_blocked:
		_is_mmb_dragging = false
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_is_mmb_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_camera(-0.35)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_camera(0.35)
	elif event is InputEventMouseMotion:
		var captured: bool = (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
		if captured or _is_mmb_dragging:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			# While Hard-Locked in melee (not aiming Bow), sharp horizontal mouse flick switches locked target!
			if _combat_lock_target != null and is_instance_valid(_combat_lock_target) and not _bow_aim_active:
				_lock_flick_accum_x += mm.relative.x
				if _lock_switch_cooldown <= 0.0 and absf(_lock_flick_accum_x) >= 82.0:
					target_lock_switch_requested.emit(1 if _lock_flick_accum_x > 0.0 else -1)
					_lock_flick_accum_x = 0.0
					_lock_switch_cooldown = 0.30
				return
			var aim_sens_scale: float = 0.62 if _bow_aim_active else 1.0
			_orbit_yaw_rad = wrapf(_orbit_yaw_rad - mm.relative.x * mouse_sensitivity * aim_sens_scale, -PI, PI)
			_orbit_pitch_rad = clampf(_orbit_pitch_rad - mm.relative.y * mouse_sensitivity * aim_sens_scale, -0.82, 0.56)
			_manual_orbit_hold_sec = 1.65


func _physics_process(delta: float) -> void:
	if camera == null:
		return

	if _lock_switch_cooldown > 0.0:
		_lock_switch_cooldown = maxf(0.0, _lock_switch_cooldown - delta)
	_lock_flick_accum_x = move_toward(_lock_flick_accum_x, 0.0, 260.0 * delta)

	var stick_look: Vector2 = RoyalInputBindings.get_camera_stick_vector()
	if stick_look.length_squared() > 0.01:
		if _combat_lock_target != null and is_instance_valid(_combat_lock_target) and not _bow_aim_active:
			if _lock_switch_cooldown <= 0.0 and absf(stick_look.x) >= 0.78:
				target_lock_switch_requested.emit(1 if stick_look.x > 0.0 else -1)
				_lock_switch_cooldown = 0.32
		else:
			_orbit_yaw_rad = wrapf(_orbit_yaw_rad - stick_look.x * stick_look_speed_rad_s * delta, -PI, PI)
			_orbit_pitch_rad = clampf(_orbit_pitch_rad - stick_look.y * stick_look_speed_rad_s * 0.75 * delta, -0.82, 0.56)
			_manual_orbit_hold_sec = 1.15
	elif _manual_orbit_hold_sec > 0.0:
		_manual_orbit_hold_sec = maxf(0.0, _manual_orbit_hold_sec - delta)

	var desired_focus: Vector3 = _smoothed_focus_ws
	var desired_dist: float = explorer_distance_m
	var desired_fov: float = 43.0
	var desired_roll: float = 0.0
	var desired_lead_x: float = 0.0
	var active_princess: PrincessCharacter = null
	var cur_speed_mps: float = 0.0

	if target_racer != null and is_instance_valid(target_racer) and target_racer.is_player_controlled:
		var tele: Dictionary = target_racer.get_telemetry()
		var is_fly: bool = bool(tele.get("is_flying", false))
		var is_hover: bool = bool(tele.get("is_hovering", false))
		camera_mode = CameraMode.AERIAL_FLIGHT if is_fly else CameraMode.GROUND_CHASE
		desired_focus = target_racer.get_camera_focus_world_position()
		var free_look_fly: bool = is_fly and (Input.is_action_pressed(&"action_flight_free_look") or _is_mmb_dragging)
		if target_racer.mount_character != null:
			active_princess = target_racer.mount_character.get_rider_character()

		var spd: float = float(tele.get("speed_mps", 0.0))
		cur_speed_mps = spd
		var max_spd: float = target_racer.locomotion.get_max_reference_speed_mps() if target_racer.locomotion != null else 20.0
		var spd_norm: float = clampf(spd / maxf(1.0, max_spd), 0.0, 1.35)
		var eff_fov_mult: float = fov_surge_mult * (target_racer.handling_profile.tune_camera_fov_surge if target_racer.handling_profile != null else 1.0)
		var sm_cam: Node = get_node_or_null("/root/SaveManager")
		var mouse_steer_on: bool = bool(sm_cam.get("mouse_steers_mount")) if sm_cam != null else false
		var f_mode: int = clampi(int(sm_cam.get("flight_control_mode")), 0, 2) if sm_cam != null else 0

		if is_fly:
			var allow_free_360: bool = free_look_fly or _bow_aim_active or (f_mode == 2 and is_hover)
			if not allow_free_360:
				# Option F1 (Skyriding) / F2 (Arcade) / F3 (Cruise):
				# Keep camera cleanly framed behind the wings with a responsive steering lead envelope!
				# Never spins 180 deg sideways or underneath the mount's belly!
				var pitch_min_fly: float = -0.36 if f_mode == 1 else -0.58
				var pitch_max_fly: float = 0.16 if f_mode == 1 else 0.42
				_orbit_pitch_rad = clampf(_orbit_pitch_rad, pitch_min_fly, pitch_max_fly)

				# When steering with A/D keyboard without active mouse motion, smoothly track mount heading!
				var move_v_cam: Vector2 = RoyalInputBindings.get_move_vector()
				if absf(move_v_cam.x) > 0.15 and _manual_orbit_hold_sec < 1.35:
					_orbit_yaw_rad = lerp_angle(_orbit_yaw_rad, target_racer.global_rotation.y, minf(1.0, delta * 5.8 * cam_stiffness_mult))
				elif _manual_orbit_hold_sec <= 0.01:
					_orbit_yaw_rad = lerp_angle(_orbit_yaw_rad, target_racer.global_rotation.y, minf(1.0, delta * 3.8 * cam_stiffness_mult))

				# Clamp max camera-to-mount yaw lag so fast mouse sweeps curve cleanly behind wings (0 disorienting side-spin!)
				var max_lead_rad: float = deg_to_rad(28.0 if f_mode == 0 else (20.0 if f_mode == 1 else 26.0))
				var lag_err: float = angle_difference(target_racer.global_rotation.y, _orbit_yaw_rad)
				if absf(lag_err) > max_lead_rad:
					_orbit_yaw_rad = wrapf(target_racer.global_rotation.y + clampf(lag_err, -max_lead_rad, max_lead_rad), -PI, PI)

			target_racer.camera_reference_yaw_rad = _orbit_yaw_rad
			target_racer.camera_reference_pitch_rad = _orbit_pitch_rad
			target_racer.camera_free_look_held = free_look_fly
			target_racer.camera_bow_aim_active = _bow_aim_active
		else:
			target_racer.camera_reference_yaw_rad = _orbit_yaw_rad
			target_racer.camera_reference_pitch_rad = _orbit_pitch_rad
			target_racer.camera_free_look_held = false
			target_racer.camera_bow_aim_active = _bow_aim_active
			if _manual_orbit_hold_sec <= 0.01 and not _bow_aim_active and not mouse_steer_on and spd > 1.2:
				var auto_follow_rate: float = 4.2 * cam_stiffness_mult * clampf(0.25 + spd_norm, 0.25, 1.3)
				_orbit_yaw_rad = lerp_angle(_orbit_yaw_rad, target_racer.global_rotation.y, minf(1.0, delta * auto_follow_rate))
				var target_auto_pitch: float = -0.19 + float(tele.get("visual_pitch_rad", 0.0)) * 0.36
				_orbit_pitch_rad = lerpf(_orbit_pitch_rad, clampf(target_auto_pitch, -0.76, 0.26), minf(1.0, delta * 3.8))

		if is_fly:
			var df: Vector2 = FlightCamera3D.compute_wingspan_dolly_and_fov(
				target_racer.get_flight_extremity_world_points(),
				desired_focus,
				flight_base_distance_m,
				spd,
				max_spd,
				eff_fov_mult
			)
			desired_dist = df.x
			desired_fov = df.y
			var steady_cam: bool = bool(sm_cam.get("flight_steady_camera")) if sm_cam != null else false
			desired_roll = 0.0 if steady_cam else clampf(float(tele.get("visual_bank_rad", 0.0)) * 0.26, -0.20, 0.20)
		else:
			desired_dist = ground_chase_distance_m + spd_norm * 0.72
			desired_fov = clampf(44.0 + spd_norm * 9.5 * eff_fov_mult, 43.0, 55.5)
			if bool(tele.get("is_drifting", false)):
				desired_lead_x = clampf(-float(tele.get("visual_drift_yaw_rad", 0.0)) * 1.6, -0.65, 0.65)
		if _bow_aim_active:
			desired_dist = minf(desired_dist, 3.85 if not is_fly else 4.95)
			desired_fov = lerpf(37.5, 33.0, _bow_draw_ratio)
	elif target_explorer != null and is_instance_valid(target_explorer):
		camera_mode = CameraMode.EXPLORER_ON_FOOT
		desired_focus = target_explorer.get_camera_focus_world_position()
		target_explorer.camera_reference_yaw_rad = _orbit_yaw_rad
		desired_dist = 2.32 if _bow_aim_active else explorer_distance_m
		desired_fov = lerpf(36.5, 32.0, _bow_draw_ratio) if _bow_aim_active else 43.0
		active_princess = target_explorer.princess

	# V12 Hard-Lock Duel & Sky-Drone Camera Framing (Options L1 & L3): frames both Princess and locked opponent smoothly!
	if _combat_lock_target != null and is_instance_valid(_combat_lock_target) and _combat_lock_target.is_inside_tree() and not _bow_aim_active:
		var lock_pt_ws: Vector3 = _combat_lock_target.global_position + Vector3(0.0, 1.18, 0.0)
		if _combat_lock_target.has_method("get_target_lock_world_position"):
			lock_pt_ws = _combat_lock_target.call("get_target_lock_world_position") as Vector3
		elif _combat_lock_target is ArcheryBullseyeTarget3D:
			lock_pt_ws = (_combat_lock_target as ArcheryBullseyeTarget3D).get_bullseye_center_world()
		var to_tgt_cam: Vector3 = lock_pt_ws - desired_focus
		var to_dist: float = to_tgt_cam.length()
		if to_dist > 0.35:
			var lock_yaw: float = atan2(-to_tgt_cam.x, -to_tgt_cam.z)
			var elev_rad: float = asin(clampf(to_tgt_cam.y / to_dist, -0.68, 0.68))
			var lock_pitch: float = clampf(elev_rad - 0.14, -0.62, 0.46)
			_orbit_yaw_rad = lerp_angle(_orbit_yaw_rad, lock_yaw, minf(1.0, delta * 9.5))
			_orbit_pitch_rad = lerpf(_orbit_pitch_rad, lock_pitch, minf(1.0, delta * 8.5))
			if camera_mode == CameraMode.EXPLORER_ON_FOOT and target_explorer != null:
				target_explorer.camera_reference_yaw_rad = _orbit_yaw_rad
			desired_lead_x = clampf(desired_lead_x + 0.62, -0.88, 0.88)

	desired_fov = clampf(desired_fov + _combat_charge_fov_offset, 28.0, 62.0)

	# Option A2 True First-Person Bow ADS check (`SaveManager.bow_aim_mode == 1`)
	var sm_bow: Node = get_node_or_null("/root/SaveManager")
	var bow_aim_mode: int = clampi(int(sm_bow.get("bow_aim_mode")), 0, 2) if sm_bow != null else 0
	var use_fp_bow: bool = _bow_aim_active and (bow_aim_mode == 1) and active_princess != null and is_instance_valid(active_princess)
	if use_fp_bow:
		desired_fov = clampf(lerpf(42.0, 34.0, _bow_draw_ratio) + _combat_charge_fov_offset, 28.0, 62.0)
		if _fp_head_hidden_princess != active_princess:
			_restore_fp_hidden_princess()
			_fp_head_hidden_princess = active_princess
			_fp_head_hidden_princess.set_first_person_head_hidden(true)
	else:
		_restore_fp_hidden_princess()

	# Update Princess Head exclusion sphere on anime_screen_crease.gdshader so 4K face calligraphy stays spotless!
	if _crease_mat != null:
		var head_ws: Vector3 = Vector3(0.0, -999.0, 0.0)
		if active_princess != null and is_instance_valid(active_princess) and active_princess.appearance != null:
			var sk: Skeleton3D = active_princess.appearance.get_skeleton()
			if sk != null and sk.is_inside_tree():
				var hi: int = sk.find_bone("Head")
				if hi >= 0:
					head_ws = sk.global_transform * (sk.get_bone_global_pose(hi).origin + Vector3(0.0, 0.08, 0.0))
		_crease_mat.set_shader_parameter("exclude_sphere_ws", head_ws)
		_crease_mat.set_shader_parameter("exclude_radius", 0.26 if head_ws.y > -500.0 else 0.0)

	if not _initialized_pose:
		_smoothed_focus_ws = desired_focus
		_smoothed_dist_m = desired_dist
		_smoothed_fov_deg = desired_fov
		_initialized_pose = true

	var follow_k: float = minf(1.0, delta * 14.5 * cam_stiffness_mult)
	_smoothed_focus_ws = _smoothed_focus_ws.lerp(desired_focus, follow_k)
	_smoothed_dist_m = lerpf(_smoothed_dist_m, desired_dist, minf(1.0, delta * 7.5))
	_smoothed_fov_deg = lerpf(_smoothed_fov_deg, desired_fov, minf(1.0, delta * 7.5))
	_smoothed_roll_rad = lerpf(_smoothed_roll_rad, desired_roll, minf(1.0, delta * 6.0))
	_smoothed_lateral_lead = lerpf(_smoothed_lateral_lead, desired_lead_x, minf(1.0, delta * 5.5))
	# Over-the-Shoulder bow offset places Princess cleanly at left third (x ~ 33%) with unobstructed view of drawn bow & centered crosshair!
	var target_aim_r: float = (0.86 if camera_mode != CameraMode.EXPLORER_ON_FOOT else 0.64) if (_bow_aim_active and not use_fp_bow) else 0.0
	var target_aim_u: float = (0.30 if camera_mode != CameraMode.EXPLORER_ON_FOOT else 0.16) if (_bow_aim_active and not use_fp_bow) else 0.0
	_smoothed_aim_right_m = lerpf(_smoothed_aim_right_m, target_aim_r, minf(1.0, delta * 11.0))
	_smoothed_aim_up_m = lerpf(_smoothed_aim_up_m, target_aim_u, minf(1.0, delta * 11.0))

	var rot_basis: Basis = Basis(Vector3.UP, _orbit_yaw_rad) * Basis(Vector3.RIGHT, _orbit_pitch_rad)
	var look_focus: Vector3 = _smoothed_focus_ws + rot_basis.x * (_smoothed_lateral_lead + _smoothed_aim_right_m) + Vector3.UP * _smoothed_aim_up_m
	var ideal_cam_pos: Vector3 = look_focus + rot_basis.z * _smoothed_dist_m
	if use_fp_bow and active_princess != null:
		# Smooth 0.14s glide right into First-Person eye view behind the drawn Wooden Recurve Bow (0.00m parallax!)
		var fp_eye: Vector3 = _smoothed_focus_ws + Vector3(0.0, 0.24, 0.0) + rot_basis.x * 0.07 - rot_basis.z * 0.06
		if active_princess.appearance != null and active_princess.appearance.get_skeleton() != null:
			var sk_fp: Skeleton3D = active_princess.appearance.get_skeleton()
			var hi_fp: int = sk_fp.find_bone("Head")
			if hi_fp >= 0 and sk_fp.is_inside_tree():
				fp_eye = sk_fp.global_transform * (sk_fp.get_bone_global_pose(hi_fp).origin + Vector3(0.0, 0.09, 0.0)) + rot_basis.x * 0.06 - rot_basis.z * 0.08
		if not _fp_eye_initialized:
			_fp_eye_smoothed_y = fp_eye.y
			_fp_eye_initialized = true
		else:
			_fp_eye_smoothed_y = lerpf(_fp_eye_smoothed_y, fp_eye.y, 1.0 - exp(-16.0 * delta))
		fp_eye.y = _fp_eye_smoothed_y
		ideal_cam_pos = fp_eye
		look_focus = fp_eye - rot_basis.z * 18.0
	else:
		_fp_eye_initialized = false

	var safe_cam_pos: Vector3 = ideal_cam_pos if use_fp_bow else _resolve_spring_arm_occlusion(look_focus, ideal_cam_pos)

	if _shake_trauma > 0.001:
		_shake_time += delta * 34.0
		_shake_trauma = maxf(0.0, _shake_trauma - delta * 2.2)
		var mag: float = _shake_trauma * _shake_trauma * 0.085
		safe_cam_pos += rot_basis.x * sin(_shake_time * 1.3) * mag + rot_basis.y * cos(_shake_time * 1.9) * mag

	_step_hit_kick_springs(delta)
	global_position = safe_cam_pos
	if safe_cam_pos.distance_squared_to(look_focus) > 0.001:
		look_at(look_focus, Vector3.UP)
		# Vector3.BACK (+Z) matches RacerEntity._visual_pivot.rotation.z so camera gently tilts INTO turns!
		rotate_object_local(Vector3.BACK, _smoothed_roll_rad)
		if _hit_kick_rot != Vector3.ZERO:
			rotate_object_local(Vector3.UP, _hit_kick_rot.y)
			rotate_object_local(Vector3.RIGHT, _hit_kick_rot.x)
			rotate_object_local(Vector3.BACK, _hit_kick_rot.z)
	# After the camera has turned to its focus, or the turn would take a part of the push back.
	global_position += _hit_kick_pos_ws

	camera.fov = _smoothed_fov_deg
	# V5.1 Live-Tunable Ultra-Gradual Circular Bokeh Depth-of-Field (synced 1:1 with GraphicsManager + gentle speed lookahead!)
	if _cam_attrs != null:
		var gm: Node = get_node_or_null("/root/GraphicsManager")
		var is_fly_dof: bool = (camera_mode == CameraMode.AERIAL_FLIGHT)
		if gm != null and gm.has_method("apply_dof_to_camera_attributes"):
			gm.call("apply_dof_to_camera_attributes", _cam_attrs, cur_speed_mps, is_fly_dof, 10.0)
		else:
			_cam_attrs.dof_blur_far_enabled = true
			_cam_attrs.dof_blur_near_enabled = false
			_cam_attrs.dof_blur_far_distance = 40.0 if is_fly_dof else 24.0
			_cam_attrs.dof_blur_far_transition = 210.0 if is_fly_dof else 165.0
			_cam_attrs.dof_blur_amount = 0.0195 if is_fly_dof else 0.023
		if gm != null:
			_paint_strokes.apply(gm.call("get_paint_strokes", cur_speed_mps, is_fly_dof), int(gm.get("paint_strokes_style")))
	if absf(h_offset_norm) > 0.001:
		var vp: Viewport = get_viewport()
		var aspect: float = 16.0 / 9.0
		if vp != null:
			var sz: Vector2 = vp.get_visible_rect().size
			if sz.y > 1.0:
				aspect = sz.x / sz.y
		var half_w: float = _smoothed_dist_m * tan(deg_to_rad(camera.fov * 0.5)) * aspect
		camera.h_offset = half_w * h_offset_norm
	else:
		camera.h_offset = 0.0


func _resolve_spring_arm_occlusion(focus_ws: Vector3, desired_ws: Vector3) -> Vector3:
	if not is_inside_tree() or get_world_3d() == null:
		return desired_ws
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return desired_ws
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(focus_ws, desired_ws)
	var excl: Array[RID] = []
	if target_explorer != null and is_instance_valid(target_explorer):
		excl.append(target_explorer.get_rid())
	if target_racer != null and is_instance_valid(target_racer):
		excl.append(target_racer.get_rid())
	q.exclude = excl
	q.collide_with_areas = false
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty():
		var hp: Vector3 = hit["position"] as Vector3
		var nrm: Vector3 = hit["normal"] as Vector3
		var pulled: Vector3 = hp + nrm * 0.24
		if focus_ws.distance_to(pulled) < 1.15:
			return focus_ws + (desired_ws - focus_ws).normalized() * 1.15
		return pulled
	return desired_ws
