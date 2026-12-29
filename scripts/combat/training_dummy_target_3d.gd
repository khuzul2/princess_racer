class_name TrainingDummyTarget3D
extends Node3D

# Milestone 5 / Proving Grounds Reusable Sculpted 3D .glb Scarecrow Knight Training Dummy (dummy_scarecrow_knight.glb).
# Provides tactile Jolt collision feedback (underdamped spring wobble + straw/spark burst) when struck.

signal dummy_struck(dummy: TrainingDummyTarget3D, impact_speed_mps: float)
signal dummy_weapon_hit(dummy: TrainingDummyTarget3D, damage: float, impact_speed_mps: float, weapon_label: String)

@export var model_yaw_deg: float = 90.0

var _spring_pivot: Node3D = null
var _tilt_axis: Vector3 = Vector3.RIGHT
var _tilt_angle_rad: float = 0.0
var _tilt_vel_rad_s: float = 0.0
var _hit_cooldown: float = 0.0
var _hit_area: Area3D = null
var _hit_sparks: CPUParticles3D = null


func _ready() -> void:
	add_to_group(&"combat_targets")
	_build_dummy()


func _process(delta: float) -> void:
	if _hit_cooldown > 0.0:
		_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	if absf(_tilt_angle_rad) > 0.001 or absf(_tilt_vel_rad_s) > 0.001:
		var accel: float = -78.0 * _tilt_angle_rad - 6.8 * _tilt_vel_rad_s
		_tilt_vel_rad_s += accel * delta
		_tilt_angle_rad = clampf(_tilt_angle_rad + _tilt_vel_rad_s * delta, -1.05, 1.05)
		if _spring_pivot != null:
			_spring_pivot.basis = Basis(_tilt_axis, _tilt_angle_rad)


func strike_from_direction(push_dir_ws: Vector3, speed_mps: float) -> void:
	if _hit_cooldown > 0.0:
		return
	_hit_cooldown = 0.35
	var local_push: Vector3 = (global_transform.basis.inverse() * Vector3(push_dir_ws.x, 0.0, push_dir_ws.z))
	if local_push.length_squared() < 0.001:
		local_push = Vector3.BACK
	local_push = local_push.normalized()
	_tilt_axis = Vector3.UP.cross(local_push).normalized()
	if _tilt_axis.length_squared() < 0.001:
		_tilt_axis = Vector3.RIGHT
	_tilt_vel_rad_s = clampf(5.5 + speed_mps * 0.42, 5.5, 15.5)
	if _hit_sparks != null:
		_hit_sparks.restart()
		_hit_sparks.emitting = true
	dummy_struck.emit(self, speed_mps)


func get_spring_pivot() -> Node3D:
	return _spring_pivot if _spring_pivot != null else self


func receive_weapon_strike(
	hit_pos_ws: Vector3,
	push_dir_ws: Vector3,
	damage: float,
	impact_speed_mps: float,
	weapon_label: String
) -> void:
	_hit_cooldown = 0.0  # Direct weapon/arrow combos always register immediately!
	strike_from_direction(push_dir_ws, maxf(4.5, impact_speed_mps + damage * 0.14))
	if _hit_sparks != null:
		_hit_sparks.global_position = hit_pos_ws
		_hit_sparks.restart()
		_hit_sparks.emitting = true
	dummy_weapon_hit.emit(self, damage, impact_speed_mps, weapon_label)


func _build_dummy() -> void:
	for ch: Node in get_children():
		remove_child(ch)
		ch.queue_free()

	_spring_pivot = Node3D.new()
	_spring_pivot.name = "SpringPivot"
	_spring_pivot.position = Vector3.ZERO
	add_child(_spring_pivot)

	# Sculpted 3D Stuffed Burlap Scarecrow Knight with Visored Steel Helmet & Heater Shield!
	TrackKitBuilder.instantiate_glb_prop(
		_spring_pivot,
		TrackKitBuilder.DUMMY_SCARECROW_GLB,
		Vector3.ZERO,
		Vector3(0.0, model_yaw_deg, 0.0),
		Vector3.ONE,
		0.0020
	)

	# Tactile straw & golden impact puff particles on strike
	_hit_sparks = CPUParticles3D.new()
	_hit_sparks.name = "StrawImpactPuff"
	_hit_sparks.position = Vector3(0.0, 1.25, 0.0)
	_hit_sparks.emitting = false
	_hit_sparks.one_shot = true
	_hit_sparks.explosiveness = 0.92
	_hit_sparks.amount = 18
	_hit_sparks.lifetime = 0.65
	_hit_sparks.direction = Vector3.UP
	_hit_sparks.spread = 135.0
	_hit_sparks.gravity = Vector3(0.0, -7.5, 0.0)
	_hit_sparks.initial_velocity_min = 2.4
	_hit_sparks.initial_velocity_max = 5.6
	var sq: QuadMesh = QuadMesh.new()
	sq.size = Vector2(0.085, 0.085)
	sq.material = TrackKitBuilder.make_soft_glow_particle_material(Color(0.96, 0.84, 0.46, 0.95), true, true)
	_hit_sparks.mesh = sq
	add_child(_hit_sparks)

	_hit_area = Area3D.new()
	_hit_area.name = "DummyStrikeArea"
	_hit_area.position = Vector3(0.0, 1.05, 0.0)
	add_child(_hit_area)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.78
	cap.height = 2.05
	cs.shape = cap
	_hit_area.add_child(cs)
	_hit_area.body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body is RacerEntity:
		var r: RacerEntity = body as RacerEntity
		var spd: float = r.locomotion.get_forward_speed_mps() if r.locomotion != null else 5.0
		var dir: Vector3 = (global_position - r.global_position).normalized()
		strike_from_direction(dir, maxf(4.0, spd))
		r.notify_dummy_impact(global_position + Vector3(0.0, 1.2, 0.0))
	elif body is OnFootExplorerController:
		var ex: OnFootExplorerController = body as OnFootExplorerController
		var dir2: Vector3 = (global_position - ex.global_position).normalized()
		strike_from_direction(dir2, maxf(3.0, ex.velocity.length()))
