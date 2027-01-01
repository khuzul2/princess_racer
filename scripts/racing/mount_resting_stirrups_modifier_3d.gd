class_name MountRestingStirrupsModifier3D
extends SkeletonModifier3D
## Stirrups of a mount while nobody rides, as the approved sheets show them: the leathers hang straight down from the
## saddle flap and the irons lie flat along the girth. When the mount moves they swing to and fro like pendulums.
## Under a rider they stand out, as built, to take the boots.

const BOOT_TURN: float = deg_to_rad(20.0) ## as in `Harness.stirrups` of ground_tack.py
const SWING_MAX: float = deg_to_rad(20.0) ## reached softly, and less the more the mount rears, or the leathers cut the flank
const SWING_DAMPING: float = 4.0 ## per second
const IRON_FOLLOWS: float = 0.45 ## share of the leather's swing that the iron, hanging in its loop, takes up
const LEAP_M: float = 1.5 ## a saddle that is this much further on after one step was put there: the swing starts anew

var is_ridden: Callable = func() -> bool: return false
var manual_step_mode: bool = false ## the film tools call `step` themselves
var frozen: bool = false ## on a turntable they hang still

var _pendulums: Dictionary = {"L": Pendulum.new(), "R": Pendulum.new()}


class Pendulum:
	var angle: float = 0.0 ## forward positive
	var root: Vector3 = Vector3.INF
	var weight: Vector3 = Vector3.ZERO
	var velocity: Vector3 = Vector3.ZERO

	func reset() -> void:
		angle = 0.0
		root = Vector3.INF

	func step(at: Vector3, hang: Vector3, across: Vector3, length: float, limit: float, dt: float) -> void:
		if not root.is_finite() or at.distance_to(root) > LEAP_M:
			angle = 0.0
			velocity = Vector3.ZERO
		else:
			var carried: Vector3 = (at - root) / dt
			velocity = carried + (velocity - carried) * exp(-SWING_DAMPING * dt)
			var pull: Vector3 = weight + (velocity + Vector3.DOWN * 9.81 * dt) * dt - at
			angle = limit * tanh(hang.signed_angle_to(pull - across * pull.dot(across), across) / maxf(limit, 0.001))
			velocity = (at + hang.rotated(across, angle) * length - weight) / dt
		root = at
		weight = at + hang.rotated(across, angle) * length


static func fits(skel: Skeleton3D) -> bool:
	return skel.find_bone("Leather_L") >= 0 and skel.find_bone("Iron_L") >= 0


func step(delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null or delta <= 0.0 or frozen:
		return
	var turn: Basis = skel.global_basis.orthonormalized()
	for side: String in _pendulums:
		var leather: int = skel.find_bone("Leather_" + side)
		var across: Vector3 = _across(skel, leather)
		var down: Vector3 = _straight_down(skel, across)
		var tilt: float = down.angle_to(_carried(skel, leather) * Vector3.DOWN)
		var length: float = skel.get_bone_global_rest(leather).origin.distance_to(skel.get_bone_global_rest(skel.find_bone("Iron_" + side)).origin)
		(_pendulums[side] as Pendulum).step(skel.global_transform * skel.get_bone_global_pose(leather).origin, turn * down, turn * across,
			length * skel.global_basis.get_scale().y, SWING_MAX * (1.0 - smoothstep(0.2, 0.6, tilt)), minf(delta, 0.05))


func _process_modification_with_delta(delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return
	var ridden: bool = is_ridden.call()
	if ridden or frozen:
		for side: String in _pendulums:
			(_pendulums[side] as Pendulum).reset()
	if ridden:
		return # the skeleton has taken off the pose of the last frame
	if not manual_step_mode:
		step(delta)
	for side: String in _pendulums:
		var leather: int = skel.find_bone("Leather_" + side)
		var iron: int = skel.find_bone("Iron_" + side)
		var held: Basis = skel.get_bone_global_pose(skel.get_bone_parent(leather)).basis.orthonormalized()
		var across: Vector3 = _across(skel, leather)
		var down: Vector3 = _straight_down(skel, across)
		var swing: float = (_pendulums[side] as Pendulum).angle
		var hang: Vector3 = down.rotated(across, swing)
		var iron_hang: Vector3 = down.rotated(across, swing * IRON_FOLLOWS)
		var out: float = 1.0 if side == "R" else -1.0

		var strap_rest: Transform3D = skel.get_bone_global_rest(leather)
		var iron_rest: Transform3D = skel.get_bone_global_rest(iron)
		var strap: Basis = _frame(across.cross(hang), hang) * _frame(Vector3.FORWARD, (iron_rest.origin - strap_rest.origin).normalized()).inverse() * strap_rest.basis.orthonormalized()
		# under a boot the bow of the iron stands across the mount, turned by BOOT_TURN; hanging it lies along the girth
		var turn: Basis = _frame(-across.cross(iron_hang), iron_hang) * _frame(Vector3(out * cos(BOOT_TURN), 0.0, sin(BOOT_TURN)), Vector3.DOWN).inverse()
		skel.set_bone_pose_rotation(leather, (held.inverse() * strap).get_rotation_quaternion())
		skel.set_bone_pose_rotation(iron, (strap.inverse() * turn * iron_rest.basis.orthonormalized()).get_rotation_quaternion())


## How the bone that carries the leather has turned from its rest, in the skeleton's space.
static func _carried(skel: Skeleton3D, leather: int) -> Basis:
	var trunk: int = skel.get_bone_parent(leather)
	return skel.get_bone_global_pose(trunk).basis.orthonormalized() * skel.get_bone_global_rest(trunk).basis.orthonormalized().inverse()


## The mount's right in the skeleton's space, turned along with that bone.
static func _across(skel: Skeleton3D, leather: int) -> Vector3:
	return _carried(skel, leather) * Vector3.RIGHT


## Where gravity pulls, without the part that the barrel holds: the leathers swing fore and aft, not sideways.
static func _straight_down(skel: Skeleton3D, across: Vector3) -> Vector3:
	var gravity: Vector3 = skel.global_basis.orthonormalized().inverse() * Vector3.DOWN
	return (gravity - across * gravity.dot(across)).normalized()


## Axes with `y` exactly along `down` and `x` as close to `level` as that allows.
static func _frame(level: Vector3, down: Vector3) -> Basis:
	var x: Vector3 = (level - down * level.dot(down)).normalized()
	return Basis(x, down, x.cross(down))
