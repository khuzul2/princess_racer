class_name TrainingDummyTarget3D
extends Node3D

# Milestone 5 / Proving Grounds Reusable Sculpted 3D .glb Scarecrow Knight Training Dummy (dummy_scarecrow_knight.glb).
# Provides tactile Jolt collision feedback (underdamped spring wobble + straw/spark burst) when struck.

signal dummy_struck(dummy: TrainingDummyTarget3D, impact_speed_mps: float)
signal dummy_weapon_hit(dummy: TrainingDummyTarget3D, damage: float, impact_speed_mps: float, weapon_label: String)

const SPRING_STEP_SEC: float = 1.0 / 240.0

@export var model_yaw_deg: float = 90.0

## Set by ChargedMoves3D. While it throws or rebuilds the target, the spring and the patrol rest.
var knockout: TargetKnockout3D = null

var _spring_pivot: Node3D = null
var _tilt_vec: Vector3 = Vector3.ZERO
var _tilt_vec_vel: Vector3 = Vector3.ZERO
var _tilt_angle_rad: float = 0.0
var _tilt_vel_rad_s: float = 0.0
var _hit_cooldown: float = 0.0
var _hit_area: Area3D = null
## The mount or the walker that has run into it last
var struck_by: Node3D = null
var _hit_sparks: CPUParticles3D = null


func _ready() -> void:
	add_to_group(&"combat_targets")
	_build_dummy()


func _process(delta: float) -> void:
	if _hit_cooldown > 0.0:
		_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	if knockout != null and knockout.holds_body():
		return
	if _tilt_vec != Vector3.ZERO or _tilt_vec_vel != Vector3.ZERO:
		if _tilt_vec.length() < 0.001 and _tilt_vec_vel.length() < 0.001:
			_tilt_vec = Vector3.ZERO
			_tilt_vec_vel = Vector3.ZERO
			_tilt_angle_rad = 0.0
			_tilt_vel_rad_s = 0.0
			if _spring_pivot != null:
				_spring_pivot.basis = Basis.IDENTITY
			return
		# In short steps it swings the same way at every frame rate, and a long frame doesn't blow the spring up.
		var left_sec: float = minf(delta, 0.05)
		while left_sec > 0.0:
			var step: float = minf(left_sec, SPRING_STEP_SEC)
			left_sec -= step
			var ax: float = -78.0 * _tilt_vec.x - 6.8 * _tilt_vec_vel.x
			var ay: float = -140.0 * _tilt_vec.y - 9.0 * _tilt_vec_vel.y
			var az: float = -78.0 * _tilt_vec.z - 6.8 * _tilt_vec_vel.z
			_tilt_vec_vel += Vector3(ax, ay, az) * step
			_tilt_vec += _tilt_vec_vel * step
		var tilt_xz: Vector2 = Vector2(_tilt_vec.x, _tilt_vec.z)
		var tilt_xz_len: float = tilt_xz.length()
		if tilt_xz_len > 1.05:
			var scale_xz: float = 1.05 / tilt_xz_len
			_tilt_vec.x *= scale_xz
			_tilt_vec.z *= scale_xz
			tilt_xz *= scale_xz
			tilt_xz_len = 1.05
		_tilt_vec.y = clampf(_tilt_vec.y, -0.6, 0.6)
		if _tilt_vec.length() < 0.001 and _tilt_vec_vel.length() < 0.001:
			_tilt_vec = Vector3.ZERO
			_tilt_vec_vel = Vector3.ZERO
			_tilt_angle_rad = 0.0
			_tilt_vel_rad_s = 0.0
			if _spring_pivot != null:
				_spring_pivot.basis = Basis.IDENTITY
			return
		_tilt_angle_rad = tilt_xz_len
		_tilt_vel_rad_s = Vector2(_tilt_vec_vel.x, _tilt_vec_vel.z).length()
		if _spring_pivot != null:
			var full_angle: float = _tilt_vec.length()
			if full_angle < 0.0001:
				_spring_pivot.basis = Basis.IDENTITY
			else:
				_spring_pivot.basis = Basis(_tilt_vec / full_angle, full_angle)


func _add_strike_impulse(push_dir_ws: Vector3, tilt_speed_rad_s: float, twist_speed_rad_s: float) -> void:
	var local_push: Vector3 = global_transform.basis.inverse() * Vector3(push_dir_ws.x, 0.0, push_dir_ws.z)
	local_push.y = 0.0
	if local_push.length_squared() < 0.001:
		local_push = Vector3.BACK
	local_push = local_push.normalized()
	var impulse_axis: Vector3 = Vector3.UP.cross(local_push)
	if impulse_axis.length_squared() < 0.001:
		impulse_axis = Vector3.RIGHT
	else:
		impulse_axis = impulse_axis.normalized()
	_tilt_vec_vel += impulse_axis * tilt_speed_rad_s + Vector3.UP * twist_speed_rad_s
	var vel_len: float = _tilt_vec_vel.length()
	if vel_len > 16.0:
		_tilt_vec_vel *= (16.0 / vel_len)
	_tilt_angle_rad = Vector2(_tilt_vec.x, _tilt_vec.z).length()
	_tilt_vel_rad_s = Vector2(_tilt_vec_vel.x, _tilt_vec_vel.z).length()


func strike_from_direction(push_dir_ws: Vector3, speed_mps: float) -> void:
	if _hit_cooldown > 0.0 or (knockout != null and knockout.holds_body()):
		return
	_hit_cooldown = 0.35
	var tilt_speed: float = clampf(5.5 + speed_mps * 0.42, 5.5, 15.5)
	_add_strike_impulse(push_dir_ws, tilt_speed, 0.0)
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
	weapon_label: String,
	with_puff: bool = true
) -> void:
	var tilt_speed: float = clampf(4.6 + damage * 0.10 + impact_speed_mps * 0.35, 6.0, 15.0)
	var lever: Vector3 = hit_pos_ws - global_position
	lever.y = 0.0
	var flat_push: Vector3 = Vector3(push_dir_ws.x, 0.0, push_dir_ws.z)
	if flat_push.length_squared() > 0.0001:
		flat_push = flat_push.normalized()
	else:
		flat_push = Vector3.ZERO
	var twist_speed: float = clampf(lever.cross(flat_push).y * tilt_speed * 2.0, -6.0, 6.0)
	_hit_cooldown = 0.35
	_add_strike_impulse(push_dir_ws, tilt_speed, twist_speed)
	if with_puff and _hit_sparks != null:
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
	cap.radius = 0.86 # a mount that stops at its body from the front must still touch this
	cap.height = 2.05
	cs.shape = cap
	_hit_area.add_child(cs)
	_hit_area.body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	struck_by = body
	if body is RacerEntity:
		var r: RacerEntity = body as RacerEntity
		var spd: float = r.locomotion.get_forward_speed_mps() if r.locomotion != null else 5.0
		var dir: Vector3 = (global_position - r.global_position).normalized()
		strike_from_direction(dir, maxf(4.0, spd))
		r.notify_dummy_impact(global_position + Vector3(0.0, 1.2, 0.0))
	elif body is OnFootExplorerController:
		var ex: OnFootExplorerController = body as OnFootExplorerController
		var dir2: Vector3 = (global_position - ex.global_position).normalized()
		strike_from_direction(dir2, maxf(3.0, Vector2(ex.velocity.x, ex.velocity.z).length())) # a jump beside it is no bump
