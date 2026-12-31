class_name DynamicPatrolDummy3D
extends TrainingDummyTarget3D

## V12 Reusable Sculpted Clockwork Ground Patrol Knight Dummy (`ground_patrol_knight_dummy.glb`).
## Dynamically walks/weaves along configurable figure-8 / loop patrol paths with smooth turn banking,
## golden stride-spark footprints, stagger knockback on weapon strikes, and velocity lead-pip reporting!

const PATROL_KNIGHT_GLB_PATH: String = "res://assets/mobs_and_obstacles/ground_patrol_knight_dummy.glb"

@export var patrol_center_xz: Vector2 = Vector2(10.0, 9.5)
@export var patrol_radius_x_m: float = 5.5
@export var patrol_radius_z_m: float = 3.8
@export var patrol_speed_mps: float = 3.4
@export var patrol_figure8: bool = true
@export var patrol_phase_offset: float = 0.0
@export var patrol_yaw_rad: float = 0.0

var height_sampler: Callable = Callable()

var _patrol_t: float = 0.0
var _stagger_pause_sec: float = 0.0
var _velocity_ws: Vector3 = Vector3.ZERO
var _smoothed_yaw: float = 0.0
var _stride_particles: CPUParticles3D = null


func _ready() -> void:
	_patrol_t = patrol_phase_offset
	super._ready()
	_snap_to_patrol_sample(0.0)


func get_velocity_world() -> Vector3:
	return _velocity_ws


func get_target_lock_world_position() -> Vector3:
	return global_position + Vector3(0.0, 1.24, 0.0)


func receive_weapon_strike(
	hit_pos_ws: Vector3,
	push_dir_ws: Vector3,
	damage: float,
	impact_speed_mps: float,
	weapon_label: String,
	with_puff: bool = true
) -> void:
	_stagger_pause_sec = clampf(0.45 + damage * 0.008, 0.45, 1.05)
	super.receive_weapon_strike(hit_pos_ws, push_dir_ws, damage, impact_speed_mps, weapon_label, with_puff)


func _physics_process(delta: float) -> void:
	if knockout != null and knockout.holds_walk():
		return
	if _stagger_pause_sec > 0.0:
		_stagger_pause_sec = maxf(0.0, _stagger_pause_sec - delta)
		_velocity_ws = _velocity_ws.lerp(Vector3.ZERO, minf(1.0, delta * 10.0))
		return

	var perim_est: float = maxf(8.0, TAU * sqrt(0.5 * (patrol_radius_x_m * patrol_radius_x_m + patrol_radius_z_m * patrol_radius_z_m)))
	var omega: float = (patrol_speed_mps / perim_est) * TAU
	_patrol_t += delta * omega
	var prev_pos: Vector3 = global_position
	_snap_to_patrol_sample(delta)
	if delta > 0.0005:
		_velocity_ws = (global_position - prev_pos) / delta


func _snap_to_patrol_sample(delta: float) -> void:
	var lx: float = cos(_patrol_t) * patrol_radius_x_m
	var lz: float = (sin(_patrol_t * 2.0) * 0.55 if patrol_figure8 else sin(_patrol_t)) * patrol_radius_z_m
	var c_y: float = cos(patrol_yaw_rad)
	var s_y: float = sin(patrol_yaw_rad)
	var wx: float = patrol_center_xz.x + lx * c_y - lz * s_y
	var wz: float = patrol_center_xz.y + lx * s_y + lz * c_y
	var wy: float = float(height_sampler.call(wx, wz)) if height_sampler.is_valid() else global_position.y

	# Evaluate analytical tangent for crisp forward heading & subtle corner lean
	var dt_eps: float = 0.04
	var t_n: float = _patrol_t + dt_eps
	var lx2: float = cos(t_n) * patrol_radius_x_m
	var lz2: float = (sin(t_n * 2.0) * 0.55 if patrol_figure8 else sin(t_n)) * patrol_radius_z_m
	var wx2: float = patrol_center_xz.x + lx2 * c_y - lz2 * s_y
	var wz2: float = patrol_center_xz.y + lx2 * s_y + lz2 * c_y
	var dir_xz: Vector2 = Vector2(wx2 - wx, wz2 - wz)
	if dir_xz.length_squared() > 1e-5:
		var target_yaw: float = atan2(-dir_xz.x, -dir_xz.y)
		var prev_y: float = _smoothed_yaw
		_smoothed_yaw = target_yaw if delta <= 0.0001 else lerp_angle(_smoothed_yaw, target_yaw, minf(1.0, delta * 9.5))
		rotation.y = _smoothed_yaw
		if _spring_pivot != null and absf(_tilt_angle_rad) < 0.05 and delta > 0.0005:
			var turn_r: float = clampf(angle_difference(prev_y, _smoothed_yaw) / delta, -3.0, 3.0)
			var bob_y: float = absf(sin(_patrol_t * 6.0)) * 0.045
			_spring_pivot.position.y = bob_y
			_spring_pivot.rotation.z = lerpf(_spring_pivot.rotation.z, clampf(turn_r * 0.08, -0.18, 0.18), minf(1.0, delta * 8.0))

	global_position = Vector3(wx, wy, wz)


func _build_dummy() -> void:
	for ch: Node in get_children():
		remove_child(ch)
		ch.queue_free()

	_spring_pivot = Node3D.new()
	_spring_pivot.name = "SpringPivot"
	_spring_pivot.position = Vector3.ZERO
	add_child(_spring_pivot)

	var glb_path: String = PATROL_KNIGHT_GLB_PATH if ResourceLoader.exists(PATROL_KNIGHT_GLB_PATH) else TrackKitBuilder.DUMMY_SCARECROW_GLB
	var yaw_fix: float = 180.0 if glb_path == PATROL_KNIGHT_GLB_PATH else model_yaw_deg
	TrackKitBuilder.instantiate_glb_prop(
		_spring_pivot,
		glb_path,
		Vector3.ZERO,
		Vector3(0.0, yaw_fix, 0.0),
		Vector3.ONE,
		0.0020,
		false,
		true,
		260.0,
		false
	)

	# Warm champagne-gold clockwork sparkle footprints tracing its dynamic patrol path!
	_stride_particles = CPUParticles3D.new()
	_stride_particles.name = "ClockworkStrideSparks"
	_stride_particles.position = Vector3(0.0, 0.12, 0.0)
	_stride_particles.local_coords = false
	_stride_particles.amount = 14
	_stride_particles.lifetime = 0.65
	_stride_particles.direction = Vector3(0.0, 1.0, 0.0)
	_stride_particles.spread = 48.0
	_stride_particles.gravity = Vector3(0.0, -1.2, 0.0)
	_stride_particles.initial_velocity_min = 0.35
	_stride_particles.initial_velocity_max = 0.95
	var sp_q: QuadMesh = QuadMesh.new()
	sp_q.size = Vector2(0.095, 0.095)
	sp_q.material = TrackKitBuilder.make_soft_glow_particle_material(Color(1.0, 0.88, 0.44, 0.82), true, true)
	_stride_particles.mesh = sp_q
	add_child(_stride_particles)

	# Tactile impact burst on weapon strike
	_hit_sparks = CPUParticles3D.new()
	_hit_sparks.name = "KnightImpactSparks"
	_hit_sparks.position = Vector3(0.0, 1.25, 0.0)
	_hit_sparks.emitting = false
	_hit_sparks.one_shot = true
	_hit_sparks.explosiveness = 0.94
	_hit_sparks.amount = 22
	_hit_sparks.lifetime = 0.62
	_hit_sparks.direction = Vector3.UP
	_hit_sparks.spread = 145.0
	_hit_sparks.gravity = Vector3(0.0, -7.2, 0.0)
	_hit_sparks.initial_velocity_min = 2.8
	_hit_sparks.initial_velocity_max = 6.2
	var sq: QuadMesh = QuadMesh.new()
	sq.size = Vector2(0.10, 0.10)
	sq.material = TrackKitBuilder.make_soft_glow_particle_material(Color(1.0, 0.84, 0.36, 0.96), true, true)
	_hit_sparks.mesh = sq
	add_child(_hit_sparks)

	_hit_area = Area3D.new()
	_hit_area.name = "PatrolKnightStrikeArea"
	_hit_area.position = Vector3(0.0, 1.08, 0.0)
	add_child(_hit_area)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.84
	cap.height = 2.15
	cs.shape = cap
	_hit_area.add_child(cs)
	_hit_area.body_entered.connect(_on_body_entered)
