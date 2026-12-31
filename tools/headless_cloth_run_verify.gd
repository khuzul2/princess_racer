extends SceneTree

# Her skirts, coats and mantles have to hang around her legs while she runs about, not through them. She is driven on foot
# through the real Proving Grounds, and the cloth is read from the texture that the shaders draw it from, not from the solver.
# Between the two a wrong space once put every mantle far into her, while all checks of the solver passed. Also covers what the
# cloth needs from others: legs that do not jump from one frame to the next, and the guard that keeps a mantle over her sleeves.
# Needs --fixed-fps 60. Headless it measures the cloth solver on the CPU, with a Vulkan display the one on the GPU.

const PROVING_GROUNDS: String = "res://scenes/tracks/royal_proving_grounds.tscn"
const START: Vector3 = Vector3(-4.0, 0.0, 5.0)
const WARM_UP_FRAMES: int = 420
const SETTLE_FRAMES: int = 75
## Cloth that comes nearer to the middle of a leg than this has gone into it. Cloth that lies on a leg is at 8 cm.
const LEG_CORE_M: float = 0.05
## A leg in one frame, seen from her hips. In the fastest sprint it is half of that.
const MAX_LEG_STEP_M: float = 0.20
const MAX_GUARD_ERROR_M: float = 0.005
# Two bones for each part of a leg: where it starts and where it ends
const LEGS: PackedStringArray = [
	"LeftUpperLeg", "LeftLowerLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightLowerLeg", "RightFoot",
]
const CLOTHES: Dictionary = {
	"INNER_TOP": &"inner_01a_royal_jabot_poet", "MID_TOP": &"mid_01a_royal_brocade_corset",
	"LEGWEAR": &"leg_01b_twinbow_thigh_highs", "SHOES": &"shoe_01a_courser_buckled_boots",
}
# Outer coat, bottom, does the coat need the arm guard
const CASES: Array[Array] = [
	[&"outer_02a_sovereign_ermine_mantle", &"bottom_08a_swashbuckler_sash_trousers", true],
	[&"outer_05b_woodland_swallowtail_capelet", &"none", true],
	[&"outer_06a_gossamer_fairy_shawl", &"bottom_02b_boxpleat_laced_skort", true],
	[&"outer_08a_valkyrie_winged_surcoat", &"bottom_01a_highlow_ballgown_skirt", true],
	[&"outer_01a_open_cavalier_longcoat", &"bottom_08a_swashbuckler_sash_trousers", false],
]
# Name, frames, direction in degrees (0 = away from the camera), sprint, walk backwards
const ROUTE: Array[Array] = [
	["run", 45, 0.0, false, false], ["turn", 30, 90.0, false, false], ["turn back", 45, -90.0, false, false],
	["sprint", 50, 0.0, true, false], ["sprint back", 45, 180.0, true, false], ["stop", 25, NAN, false, false],
	["walk backwards", 45, 180.0, false, true],
]

var _explorer: OnFootExplorerController = null
var _skel: Skeleton3D = null
var _cloth: LayeredClothPhysicsModifier3D = null
var _move: Vector2 = Vector2.ZERO
var _sprint: bool = false
var _backwards: bool = false
var _phase: String = ""
var _nearest_m: float = INF
var _nearest_at: String = ""
var _leg_step_m: float = 0.0
var _leg_step_at: String = ""
var _guard_error_m: float = 0.0
var _legs: PackedVector3Array = PackedVector3Array()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	get_root().disable_3d = true # The picture of the world is not needed. The cloth is solved all the same.
	var grounds: Node3D = (load(PROVING_GROUNDS) as PackedScene).instantiate() as Node3D
	get_root().add_child(grounds)
	while Engine.get_process_frames() < WARM_UP_FRAMES or not bool(grounds.call("is_gpu_warmup_complete")):
		await process_frame
	_explorer = grounds.get("explorer") as OnFootExplorerController
	_explorer.use_external_input = true
	physics_frame.connect(_drive)
	if DisplayServer.get_name() != "headless":
		RenderingServer.frame_post_draw.connect(_look_at_cloth) # the solver on the GPU is ready only then

	var errors: PackedStringArray = PackedStringArray()
	for row: Array in CASES:
		var label: String = "%s over %s" % [row[0], row[1]]
		await _dress(row[0] as StringName, row[1] as StringName)
		if _cloth.get_outer_lattice() == null or not _cloth.get_outer_lattice().is_initialized:
			errors.append("%s: the coat has no cloth" % label)
			continue
		for part: Array in ROUTE:
			_phase = part[0]
			_move = Vector2.ZERO if is_nan(part[2]) else Vector2(sin(deg_to_rad(part[2])), -cos(deg_to_rad(part[2])))
			_sprint = part[3]
			_backwards = part[4]
			for _i: int in range(part[1]):
				await process_frame
		_phase = ""
		_move = Vector2.ZERO
		print("[cloth_run] %s: cloth comes to %.1f cm from the middle of a leg (%s), legs move up to %.0f cm in a frame (%s), arm guard %s" % [
			label, _nearest_m * 100.0, _nearest_at, _leg_step_m * 100.0, _leg_step_at,
			"%.1f mm off" % (_guard_error_m * 1000.0) if is_finite(_guard_error_m) else "missing" if bool(row[2]) else "none"])
		if _nearest_m < LEG_CORE_M:
			errors.append("%s: cloth goes through a leg, %.1f cm from its middle (%s)" % [label, _nearest_m * 100.0, _nearest_at])
		if _leg_step_m > MAX_LEG_STEP_M:
			errors.append("%s: a leg jumps by %.0f cm in one frame (%s)" % [label, _leg_step_m * 100.0, _leg_step_at])
		if bool(row[2]) and _guard_error_m > MAX_GUARD_ERROR_M:
			errors.append("%s: the arm guard is missing or not at her arms" % label)
		if not bool(row[2]) and is_finite(_guard_error_m):
			errors.append("%s: a coat with sleeves must not have an arm guard" % label)
	for fault: String in errors:
		printerr("[cloth_run] FAIL: %s" % fault)
	if errors.is_empty():
		print("[cloth_run] PASS: %d outfits, solver on the %s" % [CASES.size(), "GPU" if _cloth.get_outer_lattice().gpu_active else "CPU"])
	quit(0 if errors.is_empty() else 1)


func _dress(coat: StringName, bottom: StringName) -> void:
	var profile: PrincessProfile = PrincessProfile.new()
	for slot: String in CLOTHES:
		profile.set_equipped_item(slot, CLOTHES[slot] as StringName)
	profile.set_equipped_item("OUTER_COAT", coat)
	profile.set_equipped_item("BOTTOM", bottom)
	var princess: PrincessCharacter = _explorer.setup_princess_from_save(profile)
	_skel = princess.appearance.get_skeleton()
	_cloth = princess.get_layered_cloth_modifier()
	if not _skel.skeleton_updated.is_connected(_look_at_legs):
		_skel.skeleton_updated.connect(_look_at_legs)
	_explorer.global_position = START
	_explorer.global_rotation = Vector3.ZERO
	_explorer.velocity = Vector3.ZERO
	for _i: int in range(SETTLE_FRAMES):
		await process_frame
	_nearest_m = INF
	_leg_step_m = 0.0
	_guard_error_m = 0.0
	_legs.clear()


func _drive() -> void:
	_explorer.camera_reference_yaw_rad = 0.0
	_explorer.external_move_input = _move
	_explorer.external_sprint = _sprint
	_explorer.has_combat_lock = _backwards
	_explorer.combat_lock_target_ws = _explorer.global_position + Vector3(0.0, 0.0, -3.0)


## Called when the pose of a frame is ready, and without a screen the cloth, too
func _look_at_legs() -> void:
	if _phase.is_empty():
		return
	var last_legs: PackedVector3Array = _legs.duplicate()
	_legs.clear()
	for bone: String in LEGS:
		_legs.append(_skel.get_bone_global_pose(_skel.find_bone(bone)).origin)
	for i: int in range(last_legs.size()):
		var step: float = last_legs[i].distance_to(_legs[i])
		if step > _leg_step_m:
			_leg_step_m = step
			_leg_step_at = _phase
	_guard_error_m = maxf(_guard_error_m, _get_guard_error())
	if DisplayServer.get_name() == "headless":
		_look_at_cloth()


func _look_at_cloth() -> void:
	if _phase.is_empty() or _legs.is_empty():
		return
	for cloth: ContinuumClothLattice in [_cloth.get_outer_lattice(), _cloth.get_skirt_lattice()]:
		if cloth == null or not cloth.is_initialized:
			continue
		var points: PackedFloat32Array = _drawn_points(cloth)
		for i: int in range(cloth.nu, cloth.nu * cloth.nv): # the first row is sewn to her
			var p: Vector3 = Vector3(points[i * 4], points[i * 4 + 1], points[i * 4 + 2])
			for l: int in range(0, _legs.size(), 2):
				var gap: float = p.distance_to(Geometry3D.get_closest_point_to_segment(p, _legs[l], _legs[l + 1]))
				if gap < _nearest_m:
					_nearest_m = gap
					_nearest_at = "%s, %s" % [_phase, "coat" if cloth == _cloth.get_outer_lattice() else "skirt"]


## The places of the cloth points as the vertex shader gets them, four numbers for each point
func _drawn_points(cloth: ContinuumClothLattice) -> PackedFloat32Array:
	var tex: Texture2D = cloth.get_active_lattice_texture()
	if tex is Texture2DRD:
		return RenderingServer.get_rendering_device().texture_get_data((tex as Texture2DRD).texture_rd_rid, 0).to_float32_array()
	# Without a screen a texture keeps its first picture, so take the one that was last sent to it
	return (cloth.get("_img") as Image).get_data().to_float32_array()


## How far the arm guard in the worst material is from her elbows. Infinite without a guard.
func _get_guard_error() -> float:
	var error: float = 0.0
	for mat: ShaderMaterial in _cloth.get_outer_lattice().bound_materials:
		for side: String in ["Left", "Right"]:
			var guard: Variant = mat.get_shader_parameter("arm_guard_elbow_" + side.left(1).to_lower())
			if not (guard is Vector4) or (guard as Vector4).w <= 0.0:
				return INF
			var elbow: Vector3 = _skel.get_bone_global_pose(_skel.find_bone(side + "LowerArm")).origin
			error = maxf(error, elbow.distance_to(Vector3(guard.x, guard.y, guard.z)))
	return error
