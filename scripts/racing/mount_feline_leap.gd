class_name MountFelineLeap
extends RefCounted
## The leap of the lion, laid over the running clip while he is in the air, as HOOFED_JUMP in `mount_character.gd` is for the hoofed mounts.
## His legs have other joints than theirs: an elbow that closes forward, a wrist, and paws that roll over the knuckles. He flies as in the
## keyframe "Heroic Pounce / Apex" of the approved movement sheet, both forelegs stretched ahead with hanging paws and both hind legs behind. Then he gathers
## the hind legs under an arched back and lands on the forepaws.

## Degrees from the standing pose: share of the leap, shoulder blade, upper foreleg, elbow, wrist, front knuckles, hip, stifle, hock,
## hind knuckles, arch of the back, neck, head. Forward is positive for blade, upper foreleg and hip.
const TABLE: Array[Array] = [
	[0.00, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -24.0, 22.0],
	[0.06, 4.0, 22.0, 38.0, -40.0, -8.0, 16.0, -24.0, 20.0, 0.0, 12.0, -27.0, 20.0],
	[0.19, 10.0, 42.0, 18.0, -60.0, -28.0, -26.0, 8.0, -14.0, -14.0, -10.0, -41.0, 12.0],
	[0.30, 12.0, 45.0, 0.0, -50.0, -36.0, -44.0, 12.0, -24.0, -26.0, -20.0, -39.0, 12.0],
	[0.42, 12.0, 47.0, 2.0, -50.0, -36.0, -44.0, 4.0, -16.0, -28.0, -18.0, -32.0, 17.0],
	[0.54, 12.0, 46.0, 10.0, -50.0, -34.0, -24.0, -26.0, 20.0, -18.0, -6.0, -21.0, 20.0],
	[0.66, 10.0, 44.0, 2.0, -34.0, -22.0, 8.0, -46.0, 40.0, -16.0, 10.0, -10.0, 24.0],
	[0.78, 6.0, 28.0, -2.0, 8.0, 4.0, 30.0, -42.0, 34.0, -6.0, 20.0, 0.0, 25.0],
	[0.89, 0.0, -4.0, 16.0, 8.0, 0.0, 26.0, -20.0, 12.0, 0.0, 12.0, -15.0, 25.0],
	[1.00, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -24.0, 22.0],
]
const LIMBS: Array[String] = ["Scapula_", "FrontThigh_", "FrontShin_", "FrontFetlock_", "FrontPastern_", "RearThigh_", "RearShin_", "RearHock_", "RearPastern_"]
const BACK_COLUMN: int = 10
## Share of the arch that each joint of the trunk takes, as in `tools/blender_mcp/ground_lion_gaits.py`. The pelvis turns against the back, so that the trunk as a whole keeps its slope.
const BACK: Dictionary[String, float] = {"Pelvis": 0.62, "Spine_01": -0.46, "Spine_02": -0.16, "Spine_03": -0.08, "Spine_04": -0.07, "Spine_05": -0.09, "Chest": -0.14}
const NECK: Dictionary[String, float] = {"Neck_01": 0.45, "Neck_02": 0.35, "Neck_03": 0.20}
const LEAD: float = 0.02 # one leg of each pair goes a little ahead of the other
## What his pounce (`anim_signature`) does to hair and rider, because the clip stays in place: share of the clip, the wind of the leap
## and how far she rises and folds forward (both 0 to 1), and how far his mane is thrown up; below 0 it is pressed down.
const POUNCE: Array[Array] = [
	[0.00, 0.0, 0.0, 0.0],
	[0.12, 0.0, 0.0, 0.0],
	[0.22, 0.0, 0.22, 0.0],
	[0.30, 0.08, 0.48, -0.25],
	[0.37, 0.60, 0.70, -0.50],
	[0.44, 1.0, 0.82, 0.45],
	[0.51, 1.0, 0.82, 1.20],
	[0.58, 0.90, 0.75, 1.35],
	[0.65, 0.45, 0.50, 0.70],
	[0.72, 0.05, 0.26, -0.50],
	[0.80, 0.0, 0.07, -0.10],
	[0.90, 0.0, 0.0, 0.0],
	[1.00, 0.0, 0.0, 0.0],
]
enum {POUNCE_WIND = 1, POUNCE_FOLD, POUNCE_THROW}

var _left: PackedInt32Array = PackedInt32Array()
var _right: PackedInt32Array = PackedInt32Array()
var _back: Dictionary[int, float] = {}
var _neck: Dictionary[int, float] = {}
var _head: int = -1


func _init(skel: Skeleton3D) -> void:
	for part: String in LIMBS:
		_left.append(skel.find_bone(part + "L"))
		_right.append(skel.find_bone(part + "R"))
	for joint: String in BACK:
		_back[skel.find_bone(joint)] = BACK[joint]
	for joint: String in NECK:
		_neck[skel.find_bone(joint)] = NECK[joint]
	_head = skel.find_bone("Head")


## Lays the pose at the share `u` of the leap over the skeleton with the weight `w`.
func lay(skel: Skeleton3D, u: float, w: float) -> void:
	for part: int in range(LIMBS.size()):
		_turn(skel, _left[part], sample(TABLE, clampf(u - LEAD, 0.0, 1.0), part + 1), w)
		_turn(skel, _right[part], sample(TABLE, clampf(u + LEAD, 0.0, 1.0), part + 1), w)
	var arch: float = sample(TABLE, u, BACK_COLUMN)
	for joint: int in _back:
		_turn(skel, joint, arch * _back[joint], w)
	var nod: float = sample(TABLE, u, BACK_COLUMN + 1)
	for joint: int in _neck:
		_turn(skel, joint, nod * _neck[joint], w * 0.85)
	_turn(skel, _head, sample(TABLE, u, BACK_COLUMN + 2), w * 0.85)


static func _turn(skel: Skeleton3D, bone: int, degrees: float, w: float) -> void:
	if bone < 0 or w <= 0.001:
		return
	var rest: Quaternion = skel.get_bone_rest(bone).basis.get_rotation_quaternion()
	var aim: Quaternion = rest * Quaternion(Vector3.RIGHT, deg_to_rad(degrees))
	skel.set_bone_pose_rotation(bone, skel.get_bone_pose_rotation(bone).slerp(aim, clampf(w, 0.0, 1.0)).normalized())


## Value of a column of such a table at the share `u`, smooth through its rows.
static func sample(table: Array[Array], u: float, column: int) -> float:
	var last: int = table.size() - 1
	var i: int = 0
	while i < last - 1 and u > float(table[i + 1][0]):
		i += 1
	var a: Array = table[maxi(i - 1, 0)]
	var b: Array = table[i]
	var c: Array = table[i + 1]
	var d: Array = table[mini(i + 2, last)]
	var span: float = float(c[0]) - float(b[0])
	var before: float = float(a[0]) - float(b[0]) if i > 0 else -span
	var after: float = float(d[0]) - float(b[0]) if i + 2 <= last else span * 2.0
	return cubic_interpolate_in_time(float(b[column]), float(c[column]), float(a[column]), float(d[column]), clampf((u - float(b[0])) / span, 0.0, 1.0), span, before, after)
