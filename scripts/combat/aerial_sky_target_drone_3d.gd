class_name AerialSkyTargetDrone3D
extends Node3D

## V12 Reusable Sculpted Winged Royal Sky-Target Drone (`aerial_sky_target_drone.glb`).
## Dynamically soars along 3D figure-8 / Lissajous flight loops varying heading AND altitude across the skies!
## Strikeable by Mounted Aerial Sword Cleaves, Mounted Couched Sky-Lances, Tier 1/2 Charged Attacks & Recurve Bow Arrows!

const SKY_DRONE_GLB_PATH: String = "res://assets/mobs_and_obstacles/aerial_sky_target_drone.glb"

signal sky_drone_struck(drone: AerialSkyTargetDrone3D, damage: float, impact_speed_mps: float, weapon_label: String)

@export var orbit_center_ws: Vector3 = Vector3(-42.0, 24.0, -56.0)
@export var orbit_radius_x_m: float = 28.0
@export var orbit_radius_z_m: float = 20.0
@export var altitude_wave_m: float = 6.5
@export var cruise_speed_mps: float = 11.5
@export var phase_offset_rad: float = 0.0
@export var orbit_yaw_rad: float = 0.0
@export var drone_scale: float = 1.25

var _flight_t: float = 0.0
var _visual_pivot: Node3D = null
var _hit_area: Area3D = null
var _wake_particles: CPUParticles3D = null
var _hit_burst: CPUParticles3D = null
var _velocity_ws: Vector3 = Vector3.ZERO
var _smoothed_yaw: float = 0.0
var _stagger_timer: float = 0.0
var _stagger_spin_vel: float = 0.0
var _stagger_spin_ang: float = 0.0
var _hit_cooldown: float = 0.0


func _ready() -> void:
	add_to_group(&"combat_targets")
	_flight_t = phase_offset_rad
	_build_drone()
	_snap_to_flight_sample(0.0)


func is_aerial_target() -> bool:
	return true


func get_velocity_world() -> Vector3:
	return _velocity_ws


func get_spring_pivot() -> Node3D:
	return _visual_pivot if _visual_pivot != null else self


func get_target_lock_world_position() -> Vector3:
	return global_position + Vector3(0.0, 0.92 * drone_scale, 0.0)


func receive_weapon_strike(
	hit_pos_ws: Vector3,
	_push_dir_ws: Vector3,
	damage: float,
	impact_speed_mps: float,
	weapon_label: String,
	with_puff: bool = true
) -> void:
	_stagger_timer = 0.85
	# The mount flies on through the target. That is no second hit.
	_hit_cooldown = maxf(_hit_cooldown, 0.55)
	_stagger_spin_vel = clampf(11.5 + damage * 0.14, 11.0, 22.0)
	if with_puff and _hit_burst != null:
		_hit_burst.global_position = hit_pos_ws
		_hit_burst.restart()
		_hit_burst.emitting = true
	sky_drone_struck.emit(self, damage, impact_speed_mps, weapon_label)


func _physics_process(delta: float) -> void:
	if _hit_cooldown > 0.0:
		_hit_cooldown = maxf(0.0, _hit_cooldown - delta)

	var perim_est: float = maxf(30.0, TAU * sqrt(0.5 * (orbit_radius_x_m * orbit_radius_x_m + orbit_radius_z_m * orbit_radius_z_m)))
	var speed_scale: float = 0.35 if _stagger_timer > 0.0 else 1.0
	var omega: float = (cruise_speed_mps * speed_scale / perim_est) * TAU
	_flight_t += delta * omega

	var prev_pos: Vector3 = global_position
	_snap_to_flight_sample(delta)
	if delta > 0.0005:
		_velocity_ws = (global_position - prev_pos) / delta

	if _stagger_timer > 0.0:
		_stagger_timer = maxf(0.0, _stagger_timer - delta)
		_stagger_spin_ang += _stagger_spin_vel * delta
		_stagger_spin_vel = move_toward(_stagger_spin_vel, 0.0, 14.0 * delta)
	else:
		_stagger_spin_ang = lerp_angle(_stagger_spin_ang, 0.0, minf(1.0, delta * 8.0))

	if _visual_pivot != null:
		# Graceful hovering wingbeat heave + dramatic barrel-roll recoil when struck!
		var heave_y: float = sin(_flight_t * 14.0) * 0.14
		_visual_pivot.position.y = heave_y
		_visual_pivot.rotation.y = _stagger_spin_ang


func _snap_to_flight_sample(delta: float) -> void:
	# Smooth 3D figure-8 / Lissajous flight trajectory continuously varying BOTH heading and altitude!
	var lx: float = cos(_flight_t) * orbit_radius_x_m
	var lz: float = sin(_flight_t * 2.0) * 0.62 * orbit_radius_z_m
	var ly: float = sin(_flight_t * 1.5 + phase_offset_rad) * altitude_wave_m + cos(_flight_t * 0.75) * (altitude_wave_m * 0.35)
	var c_y: float = cos(orbit_yaw_rad)
	var s_y: float = sin(orbit_yaw_rad)
	var wx: float = orbit_center_ws.x + lx * c_y - lz * s_y
	var wz: float = orbit_center_ws.z + lx * s_y + lz * c_y
	var wy: float = orbit_center_ws.y + ly

	var dt_eps: float = 0.05
	var tn: float = _flight_t + dt_eps
	var lx2: float = cos(tn) * orbit_radius_x_m
	var lz2: float = sin(tn * 2.0) * 0.62 * orbit_radius_z_m
	var ly2: float = sin(tn * 1.5 + phase_offset_rad) * altitude_wave_m + cos(tn * 0.75) * (altitude_wave_m * 0.35)
	var wx2: float = orbit_center_ws.x + lx2 * c_y - lz2 * s_y
	var wz2: float = orbit_center_ws.z + lx2 * s_y + lz2 * c_y
	var wy2: float = orbit_center_ws.y + ly2

	var tang: Vector3 = Vector3(wx2 - wx, wy2 - wy, wz2 - wz)
	if tang.length_squared() > 1e-5:
		var flat_t: Vector2 = Vector2(tang.x, tang.z)
		if flat_t.length_squared() > 1e-5:
			var target_yaw: float = atan2(-flat_t.x, -flat_t.y)
			var prev_yaw: float = _smoothed_yaw
			_smoothed_yaw = target_yaw if delta <= 0.0001 else lerp_angle(_smoothed_yaw, target_yaw, minf(1.0, delta * 7.5))
			rotation.y = _smoothed_yaw
			if delta > 0.0005:
				var yaw_r: float = clampf(angle_difference(prev_yaw, _smoothed_yaw) / delta, -2.5, 2.5)
				# Bank INWARD into turns (+Z roll for +Y left turn!)
				rotation.z = lerpf(rotation.z, clampf(yaw_r * 0.32, -0.52, 0.52), minf(1.0, delta * 6.5))
		var pitch_t: float = clampf(asin(clampf(tang.normalized().y, -0.55, 0.55)) * 0.65, -0.34, 0.34)
		rotation.x = pitch_t if delta <= 0.0001 else lerpf(rotation.x, pitch_t, minf(1.0, delta * 6.0))

	global_position = Vector3(wx, wy, wz)


func _build_drone() -> void:
	for ch: Node in get_children():
		remove_child(ch)
		ch.queue_free()

	_visual_pivot = Node3D.new()
	_visual_pivot.name = "DroneVisualPivot"
	add_child(_visual_pivot)

	var glb_path: String = SKY_DRONE_GLB_PATH if ResourceLoader.exists(SKY_DRONE_GLB_PATH) else TrackKitBuilder.KIT_ASTROLABE_RING_GLB
	# aerial_sky_target_drone.glb has 2.84m wingspan along local Z and bullseye shield facing +X -> rotate 90 deg Y so wings span Left/Right (+-X)!
	TrackKitBuilder.instantiate_glb_prop(
		_visual_pivot,
		glb_path,
		Vector3.ZERO,
		Vector3(0.0, 90.0, 0.0),
		Vector3.ONE * drone_scale,
		0.0020,
		true,
		true,
		420.0,
		false
	)

	# Shimmering Golden Sky-Trail Ribbon Sparks (makes aerial targets thrillingly legible from 120m+!)
	_wake_particles = CPUParticles3D.new()
	_wake_particles.name = "GoldenSkyWake"
	_wake_particles.position = Vector3(0.0, 0.90 * drone_scale, 0.0)
	_wake_particles.local_coords = false
	_wake_particles.amount = 26
	_wake_particles.lifetime = 0.95
	_wake_particles.direction = Vector3(0.0, 0.0, 1.0)
	_wake_particles.spread = 22.0
	_wake_particles.gravity = Vector3.ZERO
	_wake_particles.initial_velocity_min = 0.5
	_wake_particles.initial_velocity_max = 1.4
	var wq: QuadMesh = QuadMesh.new()
	wq.size = Vector2(0.24, 0.24)
	wq.material = TrackKitBuilder.make_soft_glow_particle_material(Color(1.0, 0.88, 0.44, 0.86), true, true)
	_wake_particles.mesh = wq
	add_child(_wake_particles)

	# Impact starburst when struck by Bow, Aerial Sword, or Sky-Lance
	_hit_burst = CPUParticles3D.new()
	_hit_burst.name = "SkyDroneImpactBurst"
	_hit_burst.position = Vector3(0.0, 0.90 * drone_scale, 0.0)
	_hit_burst.emitting = false
	_hit_burst.one_shot = true
	_hit_burst.explosiveness = 0.95
	_hit_burst.amount = 32
	_hit_burst.lifetime = 0.72
	_hit_burst.spread = 180.0
	_hit_burst.gravity = Vector3(0.0, -2.5, 0.0)
	_hit_burst.initial_velocity_min = 3.5
	_hit_burst.initial_velocity_max = 8.5
	var bq: QuadMesh = QuadMesh.new()
	bq.size = Vector2(0.22, 0.22)
	bq.material = TrackKitBuilder.make_soft_glow_particle_material(Color(1.0, 0.76, 0.38, 0.96), true, true)
	_hit_burst.mesh = bq
	add_child(_hit_burst)

	# Generous 3D Combat Hitbox Area3D (catches Recurve Bow rays, Aerial Swords & Couched Sky-Lances cleanly!)
	_hit_area = Area3D.new()
	_hit_area.name = "SkyDroneStrikeArea"
	_hit_area.position = Vector3(0.0, 0.92 * drone_scale, 0.0)
	add_child(_hit_area)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var sph: SphereShape3D = SphereShape3D.new()
	sph.radius = 1.48 * drone_scale
	cs.shape = sph
	_hit_area.add_child(cs)
	_hit_area.body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _hit_cooldown > 0.0:
		return
	if body is RacerEntity:
		var r: RacerEntity = body as RacerEntity
		_hit_cooldown = 0.55
		var spd: float = r.locomotion.get_forward_speed_mps() if r.locomotion != null else 12.0
		var dir: Vector3 = (global_position - r.global_position).normalized()
		receive_weapon_strike(get_target_lock_world_position(), dir, roundf(24.0 + spd * 1.4), maxf(8.0, spd), "Aerial Fly-By")
		r.notify_dummy_impact(get_target_lock_world_position())
