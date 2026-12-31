class_name MountRestingStirrupsModifier3D
extends SkeletonModifier3D
## Stirrups of a mount while nobody rides, as the approved sheets show them: the leathers hang straight down from the
## saddle flap and the irons lie flat along the girth. Under a rider they stand out, as built, to take the boots.

const BOOT_TURN: float = deg_to_rad(20.0) ## as in `Harness.stirrups` of ground_tack.py

var is_ridden: Callable = func() -> bool: return false


static func fits(skel: Skeleton3D) -> bool:
	return skel.find_bone("Leather_L") >= 0 and skel.find_bone("Iron_L") >= 0


func _process_modification_with_delta(_delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null or bool(is_ridden.call()):
		return
	var gravity: Vector3 = skel.global_basis.orthonormalized().inverse() * Vector3.DOWN
	for side: String in ["L", "R"]:
		var leather: int = skel.find_bone("Leather_" + side)
		var iron: int = skel.find_bone("Iron_" + side)
		var trunk: int = skel.get_bone_parent(leather)
		var held: Basis = skel.get_bone_global_pose(trunk).basis.orthonormalized()
		var across: Vector3 = held * skel.get_bone_global_rest(trunk).basis.orthonormalized().inverse() * Vector3.RIGHT
		var hang: Vector3 = (gravity - across * gravity.dot(across)).normalized() # swings fore and aft; the barrel holds it sideways
		var ahead: Vector3 = across.cross(hang)
		var out: float = 1.0 if side == "R" else -1.0

		var strap_rest: Transform3D = skel.get_bone_global_rest(leather)
		var iron_rest: Transform3D = skel.get_bone_global_rest(iron)
		var strap: Basis = _frame(ahead, hang) * _frame(Vector3.FORWARD, (iron_rest.origin - strap_rest.origin).normalized()).inverse() * strap_rest.basis.orthonormalized()
		# under a boot the bow of the iron stands across the mount, turned by BOOT_TURN; hanging it lies along the girth
		var turn: Basis = _frame(-ahead, hang) * _frame(Vector3(out * cos(BOOT_TURN), 0.0, sin(BOOT_TURN)), Vector3.DOWN).inverse()
		skel.set_bone_pose_rotation(leather, (held.inverse() * strap).get_rotation_quaternion())
		skel.set_bone_pose_rotation(iron, (strap.inverse() * turn * iron_rest.basis.orthonormalized()).get_rotation_quaternion())


## Axes with `y` exactly along `down` and `x` as close to `level` as that allows.
static func _frame(level: Vector3, down: Vector3) -> Basis:
	var x: Vector3 = (level - down * level.dot(down)).normalized()
	return Basis(x, down, x.cross(down))
