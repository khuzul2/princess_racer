class_name TargetKnockout3D
extends Node3D

## What a charged blow does to a target. A patrol knight flies off, tumbles, bounces, lies dizzy, gets up and walks back to
## his round. A training dummy loses its helmet and shield, or bursts into straw and comes back together.
## Child of its target. While it moves the body, the spring and the patrol of the target rest.

enum State {
	READY,
	BROKEN,
	FLYING,
	DIZZY,
	RISING,
	WALKING_BACK,
	BURST,
	REFORMING,
}

const GRAVITY_MPS2: float = 21.0
## Middle of the body above its foot, and how high it lies above the ground
const BODY_CENTER_M: float = 1.0
const LYING_HEIGHT_M: float = 0.40
## Way along the ground, way up and whole turns, for a light and a full charge
const FLIGHT_MPS: Array[Vector2] = [Vector2(1.5, 3.0), Vector2(4.8, 6.2), Vector2(7.4, 9.4)]
const FLIPS: Array[int] = [0, 0, 1]
const DIZZY_SEC: Array[float] = [0.5, 1.2, 2.1]
## A gallop faster than this throws him as much further, so that he flies ahead of the mount instead of dropping beside it.
const CARRIED_FROM_MPS: float = 4.0
const FASTEST_FLIGHT_MPS: float = 24.0
const RISE_SEC: float = 0.62
const BROKEN_SEC: float = 2.0
const BURST_SEC: float = 2.7
const REFORM_SEC: float = 0.85
const POP_SEC: float = 0.32
const RECALL_SEC: float = 0.42
## A wall, a balustrade or a bank stops him from this height on.
const WALL_PROBE_M: float = 0.55
const STEEPEST_STEP_M: float = 1.3
const WORLD_MASK: int = 1

## Pieces that come off, for a light and a full charge
const KNIGHT_PIECES: Array[Array] = [[], [&"Head"], [&"Head", &"ArmLeft", &"ArmRight"]]
const DUMMY_PIECES: Array[Array] = [[], [&"Head", &"Shield"], [&"Head", &"Shield", &"ArmLeft", &"ArmRight"]]
const CLATTERING_PIECES: Array[StringName] = [&"Head", &"Shield"]
const STRAW_DUST: Color = Color(0.95, 0.83, 0.55)


class LoosePiece:
	extends RefCounted
	var piece: BreakawayKit.Piece = null
	var attached: MeshInstance3D = null
	var body: RigidBody3D = null
	var is_loose: bool = false
	var recall_age: float = -1.0
	var recall_from: Transform3D = Transform3D.IDENTITY


var _target: TrainingDummyTarget3D = null
var _knight: DynamicPatrolDummy3D = null
var _pivot: Node3D = null
var _model: Node3D = null
var _kit: BreakawayKit = null
var _sprites: CombatSprites3D = null
var _sounds: CombatSounds3D = null
var _ground: Callable = Callable()
## Tells whether a blow is still frozen.
var _is_frozen: Callable = Callable()
## Tells whether nobody stands where a dummy wants to come back together.
var is_place_free: Callable = Callable()
var _ignored_bodies: Array[RID] = []
var _pieces: Array[LoosePiece] = []
var _model_root: Node3D = null
var _straw: StrawBurst3D = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _state: State = State.READY
var _age: float = 0.0
var _tier: int = 0
## A blow that landed but whose freeze is not over yet
var _has_next: bool = false
var _next_tier: int = 0
var _next_push: Vector3 = Vector3.FORWARD
var _next_speed_mps: float = 0.0
var _next_wait_sec: float = 0.0
var _push: Vector3 = Vector3.FORWARD

var _center: Vector3 = Vector3.ZERO
var _vel: Vector3 = Vector3.ZERO
var _turn: Quaternion = Quaternion.IDENTITY
var _turn_from: Quaternion = Quaternion.IDENTITY
var _tumble_axis: Vector3 = Vector3.RIGHT
var _face_yaw: float = 0.0
var _flight_sec: float = 1.0
var _bounces: int = 0
var _slide_age: float = 0.0
## He turns on his back like a beetle while he slides.
var _spin: float = 0.0
var _spin_rate: float = 0.0
var _start_ground_y: float = 0.0
var _foot_ws: Vector3 = Vector3.ZERO
var _path_t: float = 0.0
var _path_point: Vector3 = Vector3.ZERO
var _area_layer: int = 1
## The solid body of a straw dummy. It is gone while the dummy lies on the ground in pieces.
var _solid_bodies: Array[StaticBody3D] = []


func setup(target: TrainingDummyTarget3D, kit: BreakawayKit, sprites: CombatSprites3D, sounds: CombatSounds3D, ground: Callable, is_frozen: Callable, ignored_bodies: Array[RID]) -> void:
	_target = target
	_knight = target as DynamicPatrolDummy3D
	_kit = kit
	_sprites = sprites
	_sounds = sounds
	_ground = ground
	_is_frozen = is_frozen
	_ignored_bodies = ignored_bodies
	_pivot = target.get_spring_pivot()
	_model = _pivot.get_child(0) as Node3D if _pivot != target and _pivot.get_child_count() > 0 else null
	for n: Node in target.find_children("*", "StaticBody3D", true, false):
		_solid_bodies.append(n as StaticBody3D)


func _exit_tree() -> void:
	for lp: LoosePiece in _pieces:
		if lp.body != null and is_instance_valid(lp.body):
			lp.body.queue_free()
	_pieces.clear()


func get_state() -> State:
	return _state


func get_target() -> TrainingDummyTarget3D:
	return _target


func get_flight_velocity() -> Vector3:
	return _vel if _state == State.FLYING else Vector3.ZERO


## Middle of the body in the moment in which he flew off
func get_start_center() -> Vector3:
	return _foot_ws + Vector3(0.0, BODY_CENTER_M + 0.18, 0.0)


func get_body_center() -> Vector3:
	return _center if holds_body() and is_knight() else _target.global_position + Vector3(0.0, BODY_CENTER_M, 0.0)


func is_ready() -> bool:
	return _state == State.READY and not _has_next


func is_knight() -> bool:
	return _knight != null


## The spring of the target rests.
func holds_body() -> bool:
	return _state in [State.FLYING, State.DIZZY, State.RISING, State.BURST, State.REFORMING]


## The patrol of a knight rests.
func holds_walk() -> bool:
	return holds_body() or _state == State.WALKING_BACK


## True from the blow until he stands again.
func is_down() -> bool:
	return _state in [State.FLYING, State.DIZZY, State.BURST]


## A blow landed. He flies when its freeze is over, or after `wait_sec` for a blow that freezes nothing. A quick blow only
## throws up a knight who is already in the air or on the ground.
func strike(push_ws: Vector3, tier: int, speed_mps: float, wait_sec: float = 0.0) -> void:
	if _model == null or _state in [State.BURST, State.REFORMING]:
		return
	if tier <= 0 and not (is_knight() and is_down()):
		return
	if _has_next and tier <= _next_tier:
		return
	# A weaker blow doesn't slow him down before he has touched the ground.
	if _state == State.FLYING and _bounces == 0 and tier < _tier:
		return
	var flat: Vector3 = Vector3(push_ws.x, 0.0, push_ws.z)
	_next_push = flat.normalized() if flat.length_squared() > 1e-5 else Vector3.FORWARD
	_next_tier = clampi(tier, 0, 2)
	_next_speed_mps = speed_mps
	_next_wait_sec = wait_sec
	_has_next = true


## Builds what the first blow needs, behind the loading curtain.
func prepare() -> void:
	_ensure_pieces()
	for lp: LoosePiece in _pieces:
		if lp.body == null and (KNIGHT_PIECES if is_knight() else DUMMY_PIECES)[2].has(lp.piece.name):
			_build_body(lp)
	if not is_knight():
		_ensure_straw()


## Shows the pieces and the straw in front of the camera while the curtain is closed.
func show_for_warm_up(cam: Camera3D, on: bool) -> void:
	for lp: LoosePiece in _pieces:
		if lp.body == null:
			continue
		lp.body.visible = on
		if on and cam != null:
			lp.body.global_transform = cam.global_transform.translated_local(Vector3(0.0, 0.0, -5.0))
	if _straw == null:
		return
	if on and cam != null:
		_straw.burst(cam.global_transform * Vector3(0.0, -1.5, -5.0), Vector3.FORWARD, 1.0, Vector2.ZERO)
		_straw.advance(0.2)
	else:
		_straw.visible = false


func _process(delta: float) -> void:
	if _target == null or (_state == State.READY and not _has_next):
		return
	if _is_frozen.is_valid() and bool(_is_frozen.call()):
		return
	if _has_next:
		_next_wait_sec -= delta
		if _next_wait_sec <= 0.0:
			_has_next = false
			_begin_blow()
			return
	_age += delta
	match _state:
		State.BROKEN:
			_straw.advance(delta)
			if _age >= BROKEN_SEC:
				_straw.set_gather((_age - BROKEN_SEC) / RECALL_SEC)
				if _step_recall(delta, true):
					_show_intact(true)
					_straw.visible = false
					_state = State.READY
		State.FLYING:
			_step_flight(delta)
		State.DIZZY:
			_step_dizzy()
		State.RISING:
			_step_rise(delta)
		State.WALKING_BACK:
			_step_walk_back(delta)
		State.BURST:
			_step_burst(delta)
		State.REFORMING:
			_step_reform(delta)


func _begin_blow() -> void:
	if is_knight():
		_begin_flight()
		return
	_tier = _next_tier
	_push = _next_push
	_age = 0.0
	if _tier >= 2:
		_begin_burst()
	else:
		_show_pieces()
		_throw_pieces(DUMMY_PIECES[1])
		_straw_puff(0.4)
		_sprites.add_dust(_target.global_position + Vector3(0.0, 1.35, 0.0), _push * 0.9, 4, 0.62, 2.8, STRAW_DUST)
		_sounds.play(&"straw_burst", _target.global_position + Vector3(0.0, 1.0, 0.0), -5.0, 1.12)
		_state = State.BROKEN


# =============================================================================
# Knight
# =============================================================================
func _begin_flight() -> void:
	var is_first: bool = not holds_body()
	_tier = maxi(_next_tier, _tier) if not is_first else _next_tier
	_push = _next_push
	_age = 0.0
	_bounces = 0
	_slide_age = 0.0
	_spin = 0.0
	if is_first:
		_foot_ws = _target.global_position
		_start_ground_y = _foot_ws.y
		_center = _pivot.global_transform * Vector3(0.0, BODY_CENTER_M, 0.0)
		_turn = _pivot.global_transform.basis.get_rotation_quaternion()
		_reset_spring()
		_set_touchable(false)
		_show_pieces()
	_throw_pieces(KNIGHT_PIECES[_next_tier])
	var flight: Vector2 = FLIGHT_MPS[_next_tier]
	var extra: float = _get_carried_mps() if _next_tier > 0 else 0.0
	_vel = _push * minf(flight.x + extra, FASTEST_FLIGHT_MPS) + Vector3.UP * (flight.y + minf(extra * 0.12, 1.6))
	_tumble_axis = Vector3.UP.cross(_push).normalized()
	_face_yaw = atan2(_push.x, _push.z)
	_turn_from = _turn
	var down_m: float = maxf(0.0, _center.y - (_ground_y(_center) + LYING_HEIGHT_M))
	_flight_sec = (_vel.y + sqrt(_vel.y * _vel.y + 2.0 * GRAVITY_MPS2 * down_m)) / GRAVITY_MPS2
	_state = State.FLYING
	var foot: Vector3 = Vector3(_center.x, _ground_y(_center) + 0.05, _center.z)
	_sprites.add_dust(foot, _push * 0.4, [3, 5, 8][_next_tier], [0.45, 0.60, 0.80][_next_tier], [1.6, 2.6, 4.2][_next_tier])
	if _next_tier > 0:
		_sounds.play(&"launch", _center, -4.0 if _next_tier >= 2 else -9.0, 1.0 if _next_tier >= 2 else 1.16)


func _get_carried_mps() -> float:
	return maxf(0.0, _next_speed_mps - CARRIED_FROM_MPS)


func _get_lying_turn() -> Quaternion:
	return Quaternion(Vector3.UP, _spin) * Quaternion(_tumble_axis, PI * 0.5) * Quaternion(Vector3.UP, _face_yaw)


func _step_flight(delta: float) -> void:
	var from: Vector3 = _center
	_vel.y -= GRAVITY_MPS2 * delta
	_center += _vel * delta
	_bump_into_walls(from, delta)
	var ground_y: float = _ground_y(_center)
	if _bounces == 0:
		var s: float = clampf(_age / _flight_sec, 0.0, 1.0)
		var angle: float = (PI * 0.5 + TAU * float(FLIPS[_next_tier])) * (1.0 - pow(1.0 - s, 1.25))
		var facing: Quaternion = _turn_from.slerp(Quaternion(Vector3.UP, _face_yaw), smoothstep(0.0, 0.35, s))
		_turn = Quaternion(_tumble_axis, angle) * facing
		var least_y: float = ground_y + lerpf(LYING_HEIGHT_M, BODY_CENTER_M - 0.03, absf((_turn * Vector3.UP).y))
		if _center.y < least_y:
			if s < 0.62:
				_center.y = least_y
				_vel.y = maxf(_vel.y, 0.0)
			else:
				_land(ground_y)
	else:
		_slide_age += delta
		_spin += _spin_rate * delta
		_spin_rate *= exp(-2.6 * delta)
		# He rocks on his back while he slides.
		var rock: float = 0.34 * exp(-3.4 * _slide_age) * sin(_slide_age * 15.0)
		_turn = _turn_from.slerp(_get_lying_turn() * Quaternion(Vector3.RIGHT, rock), smoothstep(0.0, 0.10, _slide_age))
		var rest_y: float = ground_y + LYING_HEIGHT_M + absf(rock) * 0.35
		if _center.y <= rest_y:
			_center.y = rest_y
			if _vel.y < -1.4 and _bounces < 3:
				_land(ground_y)
			else:
				_vel.y = 0.0
				var slowed: float = exp(-6.5 * delta)
				_vel.x *= slowed
				_vel.z *= slowed
				if Vector2(_vel.x, _vel.z).length() < 0.35 and _slide_age > 0.30:
					_vel = Vector3.ZERO
					_state = State.DIZZY
					_age = 0.0
					if _tier > 0:
						_sounds.play(&"dizzy", _center, -7.0)
	_place_body()


func _land(ground_y: float) -> void:
	var hard: float = clampf(-_vel.y / 9.0, 0.15, 1.0)
	_bounces += 1
	_center.y = maxf(_center.y, ground_y + LYING_HEIGHT_M)
	_vel = Vector3(_vel.x * 0.60, -_vel.y * 0.42, _vel.z * 0.60)
	if _bounces == 1:
		_turn_from = _turn
		_spin_rate = (1.0 if _rng.randf() < 0.5 else -1.0) * lerpf(2.0, 9.5, hard) * (1.0 if _tier >= 2 else 0.6)
	var at: Vector3 = Vector3(_center.x, ground_y + 0.05, _center.z)
	_sprites.add_dust(at, _vel * 0.08, int(lerpf(3.0, 10.0, hard)), lerpf(0.45, 0.95, hard), lerpf(1.4, 3.4, hard))
	_sounds.play(&"armor_clatter", _center, lerpf(-16.0, -4.0, hard), 0.88)
	if _bounces == 1 and hard > 0.4:
		_sounds.play(&"hit_heavy", _center, lerpf(-14.0, -5.0, hard), 0.72)


## Turns him back at a wall, a balustrade or a bank, so that he never leaves the place in which he can walk.
func _bump_into_walls(from: Vector3, delta: float) -> void:
	var flat: Vector3 = Vector3(_vel.x, 0.0, _vel.z)
	if flat.length() < 0.3:
		return
	var dir: Vector3 = flat.normalized()
	var ground_y: float = _ground_y(from)
	var normal: Vector3 = Vector3.ZERO
	if is_inside_tree() and get_world_3d() != null and get_world_3d().direct_space_state != null:
		# Low for walls and balustrades, and as high as he flies for eaves and branches
		for height: float in [WALL_PROBE_M, maxf(WALL_PROBE_M, from.y - ground_y)]:
			var a: Vector3 = Vector3(from.x, ground_y + height, from.z)
			var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(a, a + dir * (0.55 + flat.length() * delta), WORLD_MASK, _ignored_bodies)
			var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
			if hit.is_empty() or not hit["collider"] is StaticBody3D:
				continue
			normal = hit["normal"] as Vector3
			normal.y = 0.0
			if normal.length() >= 0.35:
				break
			normal = Vector3.ZERO  # A slope that he can slide up
	if normal == Vector3.ZERO and absf(_terrain_y(_center) - _start_ground_y) > STEEPEST_STEP_M and absf(_terrain_y(_center) - _start_ground_y) > absf(_terrain_y(from) - _start_ground_y):
		normal = -dir
	if normal == Vector3.ZERO:
		return
	normal = normal.normalized()
	if flat.dot(normal) >= 0.0:
		return
	var back: Vector3 = flat.bounce(normal) * 0.30
	_center.x = from.x
	_center.z = from.z
	if flat.length() > 2.5:
		_sprites.add_dust(from + dir * 0.4, normal, 5, 0.6, 2.4)
		_sounds.play(&"armor_clatter", from, -5.0, 0.95)
	_vel.x = back.x
	_vel.z = back.z


func _place_body() -> void:
	_target.global_position = _center - Vector3(0.0, BODY_CENTER_M, 0.0)
	_target.rotation = Vector3(0.0, _face_yaw, 0.0)
	var local: Basis = Basis(Quaternion(Vector3.UP, _face_yaw).inverse() * _turn)
	_pivot.transform = Transform3D(local, Vector3(0.0, BODY_CENTER_M, 0.0) - local * Vector3(0.0, BODY_CENTER_M, 0.0))
	_knight._velocity_ws = _vel


func _step_dizzy() -> void:
	var k: float = _age / DIZZY_SEC[_tier]
	_turn = _get_lying_turn() * Quaternion(Vector3.FORWARD, sin(_age * 5.0) * 0.05)
	_place_body()
	_place_stars(1.0 - smoothstep(0.85, 1.0, k), smoothstep(0.0, 0.12, k))
	if k >= 1.0:
		_begin_rise()


## Stars that go around his head
func _place_stars(alpha: float, grow: float) -> void:
	if _tier <= 0 or alpha <= 0.0:
		return
	var head: Vector3 = _pivot.global_transform * Vector3(0.0, 1.62, 0.0) + Vector3(0.0, 0.42, 0.0)
	var count: int = 3 if _tier == 1 else 5
	for i: int in range(count):
		var a: float = TAU * float(i) / float(count) + _age * 5.2
		var off: Vector3 = Vector3(cos(a) * 0.46, sin(_age * 7.0 + float(i) * 2.0) * 0.05, sin(a) * 0.46)
		_sprites.place_star(head + off, lerpf(0.05, 0.27, grow) * (0.85 + 0.25 * sin(a)), sin(_age * 4.0 + float(i)) * 0.4, alpha)


func _begin_rise() -> void:
	_state = State.RISING
	_age = 0.0
	_turn_from = _turn
	_find_way_back()
	var way: Vector3 = _path_point - _center
	if Vector2(way.x, way.z).length() > 0.3:
		_face_yaw = atan2(-way.x, -way.z)
	_start_recall()


func _step_rise(delta: float) -> void:
	var k: float = clampf(_age / RISE_SEC, 0.0, 1.0)
	var ground_y: float = _ground_y(_center)
	# Up with a jump, a little too far, and then he stands.
	var up: float = 1.0 - pow(1.0 - k, 3.0) * cos(k * 7.0)
	_turn = _turn_from.slerpni(Quaternion(Vector3.UP, _face_yaw), clampf(up, 0.0, 1.0))
	var over: float = maxf(0.0, up - 1.0)
	_turn = _turn * Quaternion(Vector3.RIGHT, over * 1.6)
	_center.y = ground_y + lerpf(LYING_HEIGHT_M, BODY_CENTER_M, smoothstep(0.0, 0.55, k)) + sin(clampf(k * 1.25, 0.0, 1.0) * PI) * 0.34
	_place_body()
	_step_recall(delta, false)
	if k >= 1.0 and _step_recall(delta, true):
		_target.global_position = Vector3(_center.x, ground_y, _center.z)
		_pivot.transform = Transform3D.IDENTITY
		_sprites.add_dust(_target.global_position, Vector3.ZERO, 5, 0.5, 1.6)
		_show_intact(true)
		_reset_spring()
		_set_touchable(true)
		_state = State.WALKING_BACK
		_age = 0.0


## The place of his round that is nearest to him
func _find_way_back() -> void:
	var here: Transform3D = _target.global_transform
	var pivot_now: Transform3D = _pivot.transform
	var yaw_now: float = _knight._smoothed_yaw
	var t_now: float = _knight._patrol_t
	var best: float = INF
	for i: int in range(40):
		_knight._patrol_t = t_now + TAU * float(i) / 40.0
		_knight._snap_to_patrol_sample(0.0)
		var away: float = Vector2(_target.global_position.x - _center.x, _target.global_position.z - _center.z).length_squared()
		if away < best:
			best = away
			_path_t = _knight._patrol_t
			_path_point = _target.global_position
	_knight._patrol_t = t_now
	_knight._smoothed_yaw = yaw_now
	_target.global_transform = here
	_pivot.transform = pivot_now


func _step_walk_back(delta: float) -> void:
	if _knight._stagger_pause_sec > 0.0:
		_knight._stagger_pause_sec = maxf(0.0, _knight._stagger_pause_sec - delta)
		_knight._velocity_ws = Vector3.ZERO
		return
	var pos: Vector3 = _target.global_position
	var way: Vector3 = Vector3(_path_point.x - pos.x, 0.0, _path_point.z - pos.z)
	var step: float = maxf(2.6, _knight.patrol_speed_mps) * delta
	if way.length() <= step:
		_knight._patrol_t = _path_t
		_knight._smoothed_yaw = _target.rotation.y
		_state = State.READY
		return
	var dir: Vector3 = way.normalized()
	pos += dir * step
	pos.y = _ground_y(pos)
	_target.rotation.y = lerp_angle(_target.rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 9.5))
	_target.global_position = pos
	_knight._velocity_ws = dir * step / maxf(delta, 0.0005)
	if _target._tilt_vec == Vector3.ZERO:
		_pivot.position.y = absf(sin(_age * 9.0)) * 0.045


# =============================================================================
# Training dummy
# =============================================================================
func _begin_burst() -> void:
	_foot_ws = _target.global_position
	_state = State.BURST
	_reset_spring()
	_set_touchable(false)
	_target.remove_from_group(&"combat_targets")
	_clear_arrows()
	_show_pieces()
	var torso: LoosePiece = _get_piece(&"Torso")
	if torso != null:
		torso.attached.visible = false
	else:
		_model.visible = false
	_throw_pieces(DUMMY_PIECES[2])
	_straw_puff(1.0)
	_sprites.add_dust(_foot_ws + Vector3(0.0, 0.9, 0.0), _push * 0.7, 9, 0.95, 3.6, STRAW_DUST)
	_sounds.play(&"straw_burst", _foot_ws + Vector3(0.0, 1.0, 0.0), 0.0)
	_sounds.play(&"launch", _foot_ws + Vector3(0.0, 1.0, 0.0), -7.0, 1.08)


func _straw_puff(power: float) -> void:
	_ensure_straw()
	var here: Vector3 = _target.global_position
	var y: float = _ground_y(here)
	var slope: Vector2 = Vector2(_terrain_y(here + Vector3.RIGHT) - _terrain_y(here), _terrain_y(here + Vector3.BACK) - _terrain_y(here))
	_straw.burst(Vector3(here.x, y, here.z), _push, power, slope.limit_length(0.6))


func _step_burst(delta: float) -> void:
	_straw.advance(delta)
	# The post that is left swings.
	var swing: float = 0.42 * exp(-4.0 * _age) * sin(_age * 21.0 + 0.6)
	_pivot.basis = Basis(_target.global_transform.basis.inverse() * Vector3.UP.cross(_push).normalized(), swing)
	if _age >= BURST_SEC and (not is_place_free.is_valid() or bool(is_place_free.call(_foot_ws))):
		_state = State.REFORMING
		_age = 0.0
		_pivot.basis = Basis.IDENTITY
		_start_recall()
		_sounds.play(&"whoosh_big", _foot_ws + Vector3(0.0, 1.0, 0.0), -9.0, 1.35)


func _step_reform(delta: float) -> void:
	_straw.advance(delta)
	_straw.set_gather(_age / REFORM_SEC)
	var is_home: bool = _step_recall(delta, true)
	if _age < REFORM_SEC * 0.82 or not is_home:
		return
	if not _model.visible:
		_show_intact(true)
		_sprites.add_pop_stars(_foot_ws + Vector3(0.0, 1.5, 0.0), 6, 0.22)
		_sprites.add_dust(_foot_ws + Vector3(0.0, 0.2, 0.0), Vector3.ZERO, 6, 0.55, 2.0, STRAW_DUST)
		_sounds.play(&"hit_light", _foot_ws + Vector3(0.0, 1.0, 0.0), -8.0, 1.45)
	# He pops up too tall, then too short, and stands.
	var k: float = clampf((_age - REFORM_SEC * 0.82) / POP_SEC, 0.0, 1.0)
	var tall: float = 1.0 + 0.24 * exp(-4.5 * k) * cos(k * 13.0) * (1.0 - k)
	_pivot.scale = Vector3(1.0 / sqrt(tall), tall, 1.0 / sqrt(tall))
	if k >= 1.0:
		_pivot.transform = Transform3D.IDENTITY
		_straw.visible = false
		_reset_spring()
		_set_touchable(true)
		_target.add_to_group(&"combat_targets")
		_state = State.READY


func _clear_arrows() -> void:
	for n: Node in _pivot.get_children():
		if n is BluntPracticeArrow3D:
			(n as BluntPracticeArrow3D)._cleanup_self()


# =============================================================================
# Pieces
# =============================================================================
func _ensure_straw() -> void:
	if _straw == null:
		_straw = StrawBurst3D.new()
		_straw.name = "StrawBurst"
		add_child(_straw)


func _ensure_pieces() -> void:
	if _kit == null or not _pieces.is_empty():
		return
	var source: MeshInstance3D = _model as MeshInstance3D
	if source == null:
		for n: Node in _model.find_children("*", "MeshInstance3D", true, false):
			source = n as MeshInstance3D
			break
	var mat: Material = source.get_active_material(0) if source != null and source.mesh != null else null
	_model_root = Node3D.new()
	_model_root.name = "Pieces"
	_model_root.transform = _model.transform
	_model_root.visible = false
	_pivot.add_child(_model_root)
	for p: BreakawayKit.Piece in _kit.pieces:
		var lp: LoosePiece = LoosePiece.new()
		lp.piece = p
		lp.attached = MeshInstance3D.new()
		lp.attached.name = String(p.name)
		lp.attached.mesh = p.mesh
		lp.attached.material_override = mat
		lp.attached.transform = p.home
		_model_root.add_child(lp.attached)
		_pieces.append(lp)


func _get_piece(piece_name: StringName) -> LoosePiece:
	for lp: LoosePiece in _pieces:
		if lp.piece.name == piece_name:
			return lp
	return null


func _show_pieces() -> void:
	_ensure_pieces()
	if _pieces.is_empty():
		return
	for lp: LoosePiece in _pieces:
		if not lp.is_loose:
			lp.attached.visible = true
	_model_root.visible = true
	_model.visible = false


func _show_intact(with_flash: bool) -> void:
	for lp: LoosePiece in _pieces:
		_hide_body(lp)
	if _model_root != null:
		_model_root.visible = false
	_model.visible = true
	if with_flash:
		_sprites.add_sparkles(_target.global_position + Vector3(0.0, 1.3, 0.0), 0.5, 5, Color(1.0, 0.88, 0.52), Vector3.ZERO, 0.20)


func _throw_pieces(names: Array) -> void:
	for lp: LoosePiece in _pieces:
		if not names.has(lp.piece.name):
			if lp.is_loose and lp.recall_age != -1.0:
				# It was on its way back.
				lp.recall_age = -1.0
				lp.body.freeze = false
			continue
		if lp.body == null:
			_build_body(lp)
		if not lp.is_loose:
			lp.body.global_transform = lp.attached.global_transform
			_take_arrows_along(lp)
		lp.is_loose = true
		lp.recall_age = -1.0
		lp.attached.visible = false
		lp.body.visible = true
		lp.body.freeze = false
		lp.body.sleeping = false
		var away: Vector3 = lp.body.global_position - (_target.global_position + Vector3(0.0, 1.1, 0.0))
		away.y = 0.0
		var hard: float = 1.0 if _next_tier >= 2 else 0.84
		lp.body.linear_velocity = (_push * _rng.randf_range(2.0, 5.2) + away.limit_length(1.0) * _rng.randf_range(2.0, 4.0) + Vector3.UP * _rng.randf_range(5.2, 8.2)) * hard + _push * (_get_carried_mps() * _rng.randf_range(0.55, 0.95))
		var spin: Vector3 = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
		lp.body.angular_velocity = (spin.normalized() if spin.length_squared() > 0.01 else Vector3.RIGHT) * _rng.randf_range(7.0, 15.0) * hard


## An arrow that sticks in a piece flies off with it.
func _take_arrows_along(lp: LoosePiece) -> void:
	var box: AABB = lp.piece.mesh.get_aabb().grow(0.06)
	for n: Node in _pivot.get_children():
		if n is BluntPracticeArrow3D and box.has_point(lp.attached.global_transform.affine_inverse() * (n as Node3D).global_position):
			n.reparent(lp.body)


func _build_body(lp: LoosePiece) -> void:
	var body: RigidBody3D = RigidBody3D.new()
	body.name = "Loose%s" % lp.piece.name
	body.top_level = true
	body.mass = 1.6
	body.continuous_cd = true
	# It falls on the world, but nobody stumbles over it.
	body.collision_layer = 0
	body.collision_mask = WORLD_MASK
	body.gravity_scale = 1.7
	var surface: PhysicsMaterial = PhysicsMaterial.new()
	surface.bounce = 0.34
	surface.friction = 0.75
	body.physics_material_override = surface
	body.freeze = true
	body.visible = false
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = lp.piece.mesh
	mi.material_override = lp.attached.material_override
	body.add_child(mi)
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = lp.piece.shape
	body.add_child(cs)
	if CLATTERING_PIECES.has(lp.piece.name) or is_knight():
		body.contact_monitor = true
		body.max_contacts_reported = 1
		body.body_entered.connect(_on_piece_hit_something.bind(body))
	for sb: StaticBody3D in _solid_bodies:
		body.add_collision_exception_with(sb)
	add_child(body)
	lp.body = body


func _on_piece_hit_something(_other: Node, body: RigidBody3D) -> void:
	var speed: float = body.linear_velocity.length()
	if speed > 1.6 and not body.freeze:
		_sounds.play(&"armor_clatter", body.global_position, lerpf(-20.0, -7.0, clampf(speed / 9.0, 0.0, 1.0)), 1.18)


func _hide_body(lp: LoosePiece) -> void:
	lp.is_loose = false
	lp.recall_age = -1.0
	lp.attached.visible = true
	if lp.body != null:
		lp.body.freeze = true
		lp.body.visible = false


func _start_recall() -> void:
	var i: int = 0
	for lp: LoosePiece in _pieces:
		if lp.is_loose and lp.recall_age < 0.0:
			lp.recall_from = lp.body.global_transform
			lp.body.freeze = true
			# One after the other
			lp.recall_age = -0.0001 - 0.07 * float(i)
			i += 1


## Loose pieces jump back to their places. True when all of them are there.
func _step_recall(delta: float, may_start: bool) -> bool:
	var is_home: bool = true
	for lp: LoosePiece in _pieces:
		if not lp.is_loose:
			continue
		if not lp.body.freeze:
			if may_start:
				_start_recall()
			is_home = false
			continue
		lp.recall_age += delta
		var k: float = clampf(lp.recall_age / RECALL_SEC, 0.0, 1.0)
		var e: float = k * k * (3.0 - 2.0 * k)
		var home: Transform3D = lp.attached.global_transform
		var at: Transform3D = lp.recall_from.interpolate_with(home, e)
		at.origin.y += sin(e * PI) * 0.9
		at.basis = at.basis * Basis(Vector3.UP, (1.0 - e) * 5.0)
		lp.body.global_transform = at
		if k < 1.0:
			is_home = false
			continue
		_hide_body(lp)
		_sprites.add_pop_stars(home.origin, 3, 0.15)
		_sounds.play(&"hit_light", home.origin, -13.0, 1.7)
	return is_home


# =============================================================================
# Target and ground
# =============================================================================
func _reset_spring() -> void:
	_target._tilt_vec = Vector3.ZERO
	_target._tilt_vec_vel = Vector3.ZERO
	_target._tilt_angle_rad = 0.0
	_target._tilt_vel_rad_s = 0.0
	if _knight != null:
		_knight._stagger_pause_sec = 0.0


## Nobody bumps into a target that lies on the ground or is gone. Arrows and blades still find a knight.
func _set_touchable(on: bool) -> void:
	if _target._hit_area == null:
		return
	_target._hit_area.set_deferred("monitoring", on)
	if is_knight():
		if _knight._stride_particles != null:
			_knight._stride_particles.emitting = on
		return
	if on:
		_target._hit_area.collision_layer = _area_layer
	elif _target._hit_area.collision_layer != 0:
		_area_layer = _target._hit_area.collision_layer
		_target._hit_area.collision_layer = 0
	for sb: StaticBody3D in _solid_bodies:
		sb.collision_layer = WORLD_MASK if on else 0


func _terrain_y(at: Vector3) -> float:
	return float(_ground.call(at.x, at.z)) if _ground.is_valid() else _foot_ws.y


## The ground or whatever stands on it below a point
func _ground_y(at: Vector3) -> float:
	var y: float = _terrain_y(at)
	if not is_inside_tree() or get_world_3d() == null or get_world_3d().direct_space_state == null:
		return y
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(at.x, maxf(at.y, y) + 0.3, at.z), Vector3(at.x, y - 0.5, at.z), WORLD_MASK, _ignored_bodies)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	return maxf(y, (hit["position"] as Vector3).y) if not hit.is_empty() and hit["collider"] is StaticBody3D else y
