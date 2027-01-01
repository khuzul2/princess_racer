@tool
class_name LayeredClothPhysicsModifier3D
extends SkeletonModifier3D

## Option P3 120 Hz Sub-Stepped Material-Compliance Cloth Physics Solver.
## Simulates all 4 bone links (_01.._04 + virtual hem tip) across up to 11 cloth-cage chains
## (3 Cape + 8 Radial Skirt) against 14 morph-adaptive body colliders, with per-material
## stiffness/drag/gravity/swing-cone/hoop-memory and bidirectional Skirt-Cupola <-> Cape
## compliance repulsion.

const SKIRT_CHAIN_ORDER: PackedStringArray = [
	"Skirt_F_L", "Skirt_FL", "Skirt_BL", "Skirt_B_L",
	"Skirt_B_R", "Skirt_BR", "Skirt_FR", "Skirt_F_R",
]
const CAPE_CHAIN_ORDER: PackedStringArray = ["Cape_L", "Cape_C", "Cape_R"]
const ALL_CHAIN_PREFIXES: PackedStringArray = [
	"Cape_L", "Cape_C", "Cape_R",
	"Skirt_F_L", "Skirt_FL", "Skirt_BL", "Skirt_B_L",
	"Skirt_B_R", "Skirt_BR", "Skirt_FR", "Skirt_F_R",
]

const CHORD_SAG_BOOST: float = 1.0824 # 1.0 / cos(PI / 8.0) for 8-azimuth skirt dome
const LOD0_HERO_DIST_M: float = 28.0
const LOD0_LEGACY_CPU_DIST_M: float = 12.0
const LOD0_MAX_ACTIVE_RACERS: int = 8
const LOD0_MAX_ACTIVE_RACERS_CPU: int = 1

enum ContactSolverMode {
	LEGACY_POLAR_BARRIER = 0,
	PLANAR_DAT = 1,
	PLANAR_DAT_HIGH_PLEAT = 2,
}

const ClothArmGuard = preload("res://scripts/character/cloth_arm_guard.gd")
## Movement of a leg in one frame from which on the frame is solved in several steps, and the length of these steps
const FAST_LEG_M: float = 0.12
const LEG_STEP_M: float = 0.08
const MAX_LEG_STEPS: int = 3
## How far the cloth may hang back when she whirls around herself, as in the charged cut. In all other moves her hips stay well within it.
const MAX_CLOTH_LAG_RAD: float = 0.7
## After a roll skirts and coats hang stiffly from her hips until these are upright (1 = upright), and for a moment longer
const UPRIGHT_HIPS: float = 0.85
const SKIRT_RELEASE_SEC: float = 0.08

static var _registered_modifiers: Array[LayeredClothPhysicsModifier3D] = []

@export var contact_solver_mode: ContactSolverMode = ContactSolverMode.PLANAR_DAT_HIGH_PLEAT:
	set(v):
		if contact_solver_mode != v:
			contact_solver_mode = v
			_lattice_needs_rebind = true
@export var force_lod0_override: bool = false

@export var cloth_physics_config: ClothMaterialPhysicsConfig = null:
	set(v):
		if cloth_physics_config != null and cloth_physics_config.changed.is_connected(_refresh_cached_material_params):
			cloth_physics_config.changed.disconnect(_refresh_cached_material_params)
		cloth_physics_config = v
		if cloth_physics_config != null and not cloth_physics_config.changed.is_connected(_refresh_cached_material_params):
			cloth_physics_config.changed.connect(_refresh_cached_material_params)
		_refresh_cached_material_params()
@export var debug_draw_collision_shells: bool = false:
	set(v):
		debug_draw_collision_shells = v
		if _debug_mesh_inst != null and is_instance_valid(_debug_mesh_inst):
			_debug_mesh_inst.visible = v

# Active chain configuration
## For a skirt that is short in front and long behind: in the saddle the cloth grid would fold it up like an accordion, as it does
## with short ones. It follows the skirt bones there, however long its back is.
var skirt_is_made_for_bones_in_saddle: bool = false
var _active_chains: Array[Dictionary] = []
var _active_skirt_indices: PackedInt32Array = PackedInt32Array()
var _active_cape_indices: PackedInt32Array = PackedInt32Array()
var _active_chain_names: PackedStringArray = PackedStringArray()

# Per-layer material & shell metadata
var _skirt_fabric_class: int = 1 # ROYAL_BROCADE default
var _cape_fabric_class: int = 5  # GLASS_ORGANZA_LACE default
var _skirt_shell_radii: Vector4 = Vector4.ZERO
var _rear_bustle_pad: float = 0.0
var _has_under_bloomers: bool = false

# Live morph-adaptive collider scaling factors (updated from PrincessProfile)
var _fat_mass: float = 0.0
var _muscle_mass: float = 0.0
var _stocky_slender: float = 0.0
var _bust_morph: float = 0.0
var _waist_morph: float = 0.0
var _hip_morph: float = 0.0
var _glute_morph: float = 0.0
var _thigh_morph: float = 0.0
var _arm_morph: float = 0.0
var _boot_collider_pad: float = 0.0
var _leg_flex_l: float = 0.0
var _leg_flex_r: float = 0.0

# External aerodynamic forcing & excitation sleep lock (0.0000 mm drift when Calm & stationary)
var _wind_accel_world: Vector3 = Vector3.ZERO
var _wind_vel_mps_world: Vector3 = Vector3.ZERO
var _jump_billow: float = 0.0
var _lod_throttled: bool = false
var _initialized_sim: bool = false
var _activity_blend: float = 0.0
var _has_prev_motion: bool = false
var _prev_skel_pos: Vector3 = Vector3.ZERO
var _prev_skel_yaw: float = 0.0
var _prev_limb_pos: PackedVector3Array = PackedVector3Array()

# Option W1-GPU Continuum Cloth Lattices (LOD0 GPU RGBAF Surface-Deform)
var _skirt_lattice: ContinuumClothLattice = null
var _outer_lattice: ContinuumClothLattice = null
var _outer_uses_skirt_cage: bool = false
var _arm_guard: ClothArmGuard = ClothArmGuard.new()
var _solver_space: Transform3D = Transform3D.IDENTITY # to skeleton space
var _upright_sec: float = 1.0 # since the last roll
var _lattice_blend: float = 0.0
var _bones_at_bind_rest: bool = false
var _equil_skipped_on_gpu: bool = false
var _bound_skirt_meshes: Array[MeshInstance3D] = []
var _bound_outer_meshes: Array[MeshInstance3D] = []
var _lattice_needs_rebind: bool = false
var _live_sculpt_drag_active: bool = false
var _last_lattice_rebind_msec: int = -10000

# Cached 14 body collider flat arrays (+ optional external mount/saddle world capsules) & 16 skeleton bone indices
var _col_a: PackedVector3Array = PackedVector3Array()
var _col_b: PackedVector3Array = PackedVector3Array()
var _col_r: PackedFloat32Array = PackedFloat32Array()
var _ext_world_a: PackedVector3Array = PackedVector3Array()
var _ext_world_b: PackedVector3Array = PackedVector3Array()
var _ext_world_r: PackedFloat32Array = PackedFloat32Array()
var _body_bones_cached: bool = false
var _b_hips: int = -1
var _b_spine: int = -1
var _b_chest: int = -1
var _b_uchest: int = -1
var _b_lul: int = -1
var _b_rul: int = -1
var _b_lll: int = -1
var _b_rll: int = -1
var _b_lf: int = -1
var _b_rf: int = -1
var _b_lua: int = -1
var _b_rua: int = -1
var _b_lla: int = -1
var _b_rla: int = -1
var _b_lh: int = -1
var _b_rh: int = -1
var _cached_skirt_p: Dictionary = {}
var _cached_cape_p: Dictionary = {}

# Debug wireframe visualizer
var _debug_mesh_inst: MeshInstance3D = null
var _debug_imm: ImmediateMesh = null
var _debug_mat: StandardMaterial3D = null


var preserve_gpu_on_reparent: bool = false


func _enter_tree() -> void:
	if not _registered_modifiers.has(self):
		_registered_modifiers.append(self)


func _exit_tree() -> void:
	_registered_modifiers.erase(self)
	if preserve_gpu_on_reparent:
		return
	# Release outer_lattice BEFORE skirt_lattice so uniform sets referencing skirt_lattice.live_state_buf_rid detach cleanly!
	if _outer_lattice != null:
		_outer_lattice.release_gpu()
	if _skirt_lattice != null:
		_skirt_lattice.release_gpu()


func _ready() -> void:
	if cloth_physics_config == null:
		cloth_physics_config = ClothMaterialPhysicsConfig.load_active_config()
	_refresh_cached_material_params()
	_setup_debug_visualizer()


func set_wind_velocity_mps(wind_mps_world: Vector3) -> void:
	_wind_vel_mps_world = wind_mps_world


func bind_continuum_meshes(
	skirt_meshes: Array[MeshInstance3D],
	outer_meshes: Array[MeshInstance3D],
	outer_uses_skirt_cage: bool = false,
	sleeve_meshes: Array[MeshInstance3D] = []
) -> void:
	_arm_guard.set_sleeve_meshes(sleeve_meshes)
	_bound_skirt_meshes = skirt_meshes
	_bound_outer_meshes = outer_meshes
	_outer_uses_skirt_cage = outer_uses_skirt_cage
	_rebuild_continuum_lattices()


func notify_morphs_changed() -> void:
	if not _bound_skirt_meshes.is_empty() or not _bound_outer_meshes.is_empty():
		_lattice_needs_rebind = true


func set_live_sculpt_drag_active(dragging: bool) -> void:
	var was_dragging: bool = _live_sculpt_drag_active
	_live_sculpt_drag_active = dragging
	if was_dragging and not dragging and _lattice_needs_rebind:
		_last_lattice_rebind_msec = -10000


func get_skirt_lattice() -> ContinuumClothLattice:
	return _skirt_lattice


func get_outer_lattice() -> ContinuumClothLattice:
	return _outer_lattice


func set_contact_solver_mode(mode: ContactSolverMode, force_lod0: bool = false) -> void:
	force_lod0_override = force_lod0
	var changed_mode: bool = (contact_solver_mode != mode)
	contact_solver_mode = mode
	if changed_mode and (not _bound_skirt_meshes.is_empty() or not _bound_outer_meshes.is_empty()):
		_rebuild_continuum_lattices()


func _rebuild_continuum_lattices() -> void:
	_lattice_needs_rebind = false
	_solver_space = Transform3D.IDENTITY
	_arm_guard.measure_again()
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return
	if _cached_skirt_p.is_empty() or _cached_cape_p.is_empty():
		_refresh_cached_material_params()

	var is_dat: bool = (contact_solver_mode != ContactSolverMode.LEGACY_POLAR_BARRIER)
	var is_high_pleat: bool = (contact_solver_mode == ContactSolverMode.PLANAR_DAT_HIGH_PLEAT)
	var full_gpu_or_forced: bool = ContinuumClothGpuSolver.is_gpu_available() or force_lod0_override
	var dat_iters: int = (6 if full_gpu_or_forced else 3) if is_high_pleat else (4 if is_dat else 2)

	# Release outer_lattice BEFORE skirt_lattice so outer uniform sets referencing skirt_lattice.live_state_buf_rid free cleanly first!
	if _outer_lattice != null:
		_outer_lattice.release_gpu()
	_outer_lattice = null
	if _skirt_lattice != null:
		_skirt_lattice.release_gpu()
	_skirt_lattice = null
	if not _bound_skirt_meshes.is_empty():
		var tier_s: int = int(roundf(float(_cached_skirt_p.get("lattice_res_tier", 0.0))))
		var s_nu: int = (28 if full_gpu_or_forced else 16) if is_high_pleat else (20 if (is_dat or tier_s >= 1) else 16)
		var s_nv: int = (18 if full_gpu_or_forced else 10) if is_high_pleat else (14 if (is_dat or tier_s >= 1) else 10)
		var sl: ContinuumClothLattice = ContinuumClothLattice.new()
		sl.use_planar_dat = is_dat
		sl.solver_iterations = dat_iters
		if sl.setup_and_bind_meshes(skel, _bound_skirt_meshes, true, s_nu, s_nv, float(_cached_skirt_p.get("mass_density", 0.26))):
			_skirt_lattice = sl

	if not _bound_outer_meshes.is_empty():
		var tier_c: int = int(roundf(float(_cached_cape_p.get("lattice_res_tier", 0.0))))
		var o_nu: int = (20 if tier_c >= 1 else 16) if _outer_uses_skirt_cage else (14 if tier_c >= 1 else 11)
		var o_nv: int = (14 if tier_c >= 1 else 10) if _outer_uses_skirt_cage else (13 if tier_c >= 1 else 10)
		if is_high_pleat:
			if full_gpu_or_forced:
				o_nu = 28 if _outer_uses_skirt_cage else 20
				o_nv = 18 if _outer_uses_skirt_cage else 16
			else:
				o_nu = 16 if _outer_uses_skirt_cage else 12
				o_nv = 10
		elif is_dat:
			o_nu = 20 if _outer_uses_skirt_cage else 14
			o_nv = 14 if _outer_uses_skirt_cage else 13
		var ol: ContinuumClothLattice = ContinuumClothLattice.new()
		ol.use_planar_dat = is_dat
		ol.solver_iterations = dat_iters
		var shared_y: float = _skirt_lattice.y_top if (_skirt_lattice != null and _skirt_lattice.is_initialized) else -999.0
		if ol.setup_and_bind_meshes(skel, _bound_outer_meshes, _outer_uses_skirt_cage, o_nu, o_nv, float(_cached_cape_p.get("mass_density", 0.24)), shared_y):
			_outer_lattice = ol
			_outer_lattice.apply_outer_skirt_barrier(_skirt_lattice)


func _get_lod0_substeps() -> int:
	if _lod_throttled:
		return 0
	if (_skirt_lattice == null or not _skirt_lattice.is_initialized) and (_outer_lattice == null or not _outer_lattice.is_initialized):
		return 0
	var gpu_avail: bool = ContinuumClothGpuSolver.is_gpu_available()
	var target_substeps: int = (3 if (gpu_avail or force_lod0_override) else 2) if contact_solver_mode == ContactSolverMode.PLANAR_DAT_HIGH_PLEAT else 2
	if force_lod0_override:
		return target_substeps
	var skel: Skeleton3D = get_skeleton()
	if skel == null or not skel.is_inside_tree():
		return 0
	var max_active_racers: int = LOD0_MAX_ACTIVE_RACERS if gpu_avail else LOD0_MAX_ACTIVE_RACERS_CPU
	var max_dist_m: float = LOD0_HERO_DIST_M if gpu_avail else LOD0_LEGACY_CPU_DIST_M
	var vp: Viewport = skel.get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		var rank_nc: int = 0
		for m: LayeredClothPhysicsModifier3D in _registered_modifiers:
			if not is_instance_valid(m) or not m.active or m._lod_throttled:
				continue
			var ms_nc: Skeleton3D = m.get_skeleton()
			if ms_nc == null or not ms_nc.is_inside_tree() or ms_nc.get_viewport() != vp:
				continue
			if m == self:
				break
			rank_nc += 1
		if rank_nc < max_active_racers:
			return 2 if (gpu_avail and not force_lod0_override and rank_nc >= 2) else target_substeps
		return 0

	var my_d2: float = cam.global_position.distance_squared_to(skel.global_position)
	if my_d2 > max_dist_m * max_dist_m:
		return 0
	var closer_cnt: int = 0
	var my_id: int = get_instance_id()
	for m: LayeredClothPhysicsModifier3D in _registered_modifiers:
		if m == self or not is_instance_valid(m) or not m.active or m._lod_throttled:
			continue
		var ms: Skeleton3D = m.get_skeleton()
		if ms == null or not ms.is_inside_tree() or ms.get_viewport() != vp:
			continue
		var d2: float = cam.global_position.distance_squared_to(ms.global_position)
		if d2 < my_d2 - 0.0001 or (absf(d2 - my_d2) <= 0.0001 and m.get_instance_id() < my_id):
			closer_cnt += 1
			if closer_cnt >= max_active_racers:
				return 0
	if gpu_avail and not force_lod0_override and closer_cnt >= 2:
		return 2
	return target_substeps


func _refresh_cached_material_params() -> void:
	if cloth_physics_config == null:
		return
	_cached_skirt_p = cloth_physics_config.get_class_params(_skirt_fabric_class)
	_cached_cape_p = cloth_physics_config.get_class_params(_cape_fabric_class)


func _ensure_body_bones_cached(skel: Skeleton3D) -> void:
	if _body_bones_cached or skel == null:
		return
	_b_hips = skel.find_bone("Hips")
	_b_spine = skel.find_bone("Spine")
	_b_chest = skel.find_bone("Chest")
	_b_uchest = skel.find_bone("UpperChest")
	_b_lul = skel.find_bone("LeftUpperLeg")
	_b_rul = skel.find_bone("RightUpperLeg")
	_b_lll = skel.find_bone("LeftLowerLeg")
	_b_rll = skel.find_bone("RightLowerLeg")
	_b_lf = skel.find_bone("LeftFoot")
	_b_rf = skel.find_bone("RightFoot")
	_b_lua = skel.find_bone("LeftUpperArm")
	_b_rua = skel.find_bone("RightUpperArm")
	_b_lla = skel.find_bone("LeftLowerArm")
	_b_rla = skel.find_bone("RightLowerArm")
	_b_lh = skel.find_bone("LeftHand")
	_b_rh = skel.find_bone("RightHand")
	_body_bones_cached = true


func _setup_debug_visualizer() -> void:
	if _debug_mesh_inst != null and is_instance_valid(_debug_mesh_inst):
		return
	_debug_imm = ImmediateMesh.new()
	_debug_mat = StandardMaterial3D.new()
	_debug_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_debug_mat.vertex_color_use_as_albedo = true
	_debug_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_debug_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_debug_mat.no_depth_test = true
	_debug_mat.render_priority = 10
	_debug_mesh_inst = MeshInstance3D.new()
	_debug_mesh_inst.name = "ClothCollisionDebugWireframe"
	_debug_mesh_inst.mesh = _debug_imm
	_debug_mesh_inst.material_override = _debug_mat
	_debug_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_debug_mesh_inst.visible = debug_draw_collision_shells
	add_child(_debug_mesh_inst)


func set_lod_throttled(throttled: bool) -> void:
	_lod_throttled = throttled
	if throttled:
		release_arm_guard()


## The cloth stops where it is when this modifier is switched off in the distance. Her arms go on, so the cape must not stay lifted for them.
func release_arm_guard() -> void:
	if _outer_lattice != null:
		_arm_guard.release(_outer_lattice)


func set_wind_forcing(wind_world: Vector3, jump_billow_val: float) -> void:
	_wind_accel_world = wind_world
	_jump_billow = clampf(jump_billow_val, -1.0, 1.5)


func _is_skirt_on_bones_in_saddle() -> bool:
	return _skirt_lattice != null and _skirt_lattice.is_initialized and (skirt_is_made_for_bones_in_saddle or _skirt_lattice.y_top - _skirt_lattice.y_bot < 0.42)


func set_external_world_colliders(
	ext_a: PackedVector3Array,
	ext_b: PackedVector3Array,
	ext_r: PackedFloat32Array
) -> void:
	var n: int = mini(ext_a.size(), mini(ext_b.size(), ext_r.size()))
	_ext_world_a.resize(n)
	_ext_world_b.resize(n)
	_ext_world_r.resize(n)
	for i: int in range(n):
		_ext_world_a[i] = ext_a[i]
		_ext_world_b[i] = ext_b[i]
		_ext_world_r[i] = maxf(0.01, ext_r[i])


func clear_external_world_colliders() -> void:
	var had_ext: bool = not _ext_world_a.is_empty()
	_ext_world_a.clear()
	_ext_world_b.clear()
	_ext_world_r.clear()
	if had_ext:
		_initialized_sim = false


func update_morph_profile(profile: PrincessProfile) -> void:
	if profile == null:
		return
	_fat_mass = clampf(profile.fat_mass, 0.0, 1.0)
	_muscle_mass = clampf(profile.muscle_mass, 0.0, 1.0)
	_stocky_slender = clampf(profile.stocky_slender, -1.0, 1.0)
	_bust_morph = clampf(profile.get_morph("Body_Bust_Size"), -0.5, 1.0)
	_waist_morph = clampf(profile.get_morph("Body_Waist_Fullness") - profile.get_morph("Body_Waist_Taper"), -1.0, 1.0)
	_hip_morph = clampf(profile.get_morph("Body_Hip_Width"), -0.4, 1.0)
	_glute_morph = clampf(profile.get_morph("Body_Glute_Volume"), -0.35, 1.0)
	_thigh_morph = clampf(profile.get_morph("Body_Thigh_Fullness"), -0.35, 1.0)
	_arm_morph = clampf(profile.get_morph("Body_Arm_Tone"), -0.35, 1.0)


func configure_chains(
	requested_chains: PackedStringArray,
	skirt_fabric_class: int,
	cape_fabric_class: int,
	skirt_radii: Vector4 = Vector4.ZERO,
	bustle_pad: float = 0.0,
	has_bloomers: bool = false,
	boot_pad: float = 0.0
) -> void:
	var skel: Skeleton3D = get_skeleton()
	_skirt_fabric_class = clampi(skirt_fabric_class, 0, 5)
	_cape_fabric_class = clampi(cape_fabric_class, 0, 5)
	_skirt_shell_radii = skirt_radii
	_rear_bustle_pad = maxf(0.0, bustle_pad)
	_has_under_bloomers = has_bloomers
	_boot_collider_pad = clampf(boot_pad, 0.0, 0.05)

	_active_chains.clear()
	_active_skirt_indices.clear()
	_active_cape_indices.clear()
	_active_chain_names.clear()

	if skel == null:
		return

	var req_set: Dictionary = {}
	for ch: String in requested_chains:
		req_set[ch] = true

	# Reset all 44 cloth-cage bones to rest first so unregistered chains never retain stale poses
	for pref_all: String in ALL_CHAIN_PREFIXES:
		for k: int in range(1, 5):
			var b_reset: int = skel.find_bone("%s_%02d" % [pref_all, k])
			if b_reset >= 0:
				skel.reset_bone_pose(b_reset)

	# Build active chains in deterministic order
	for pref: String in ALL_CHAIN_PREFIXES:
		if not req_set.has(pref):
			continue
		var bones: PackedInt32Array = PackedInt32Array()
		for k: int in range(1, 5):
			var bi: int = skel.find_bone("%s_%02d" % [pref, k])
			if bi >= 0:
				bones.append(bi)
		if bones.size() < 2:
			continue
		var parent_b: int = skel.get_bone_parent(bones[0])
		var is_cape: bool = pref.begins_with("Cape_")

		# Capture rest positions & segment lengths in skeleton space
		var rest_pts: PackedVector3Array = PackedVector3Array()
		for bi: int in bones:
			rest_pts.append(skel.get_bone_global_rest(bi).origin)
		# Virtual hem tip extending along final segment
		var last_dir: Vector3 = (rest_pts[rest_pts.size() - 1] - rest_pts[rest_pts.size() - 2]).normalized()
		if last_dir.length_squared() < 0.001:
			last_dir = Vector3(0.0, -1.0, 0.0)
		var seg_lens: PackedFloat32Array = PackedFloat32Array()
		for si: int in range(rest_pts.size() - 1):
			seg_lens.append(maxf(0.015, rest_pts[si].distance_to(rest_pts[si + 1])))
		var tip_len: float = seg_lens[seg_lens.size() - 1] * 0.95
		rest_pts.append(rest_pts[rest_pts.size() - 1] + last_dir * tip_len)
		seg_lens.append(tip_len)

		# Store rest offsets relative to parent bone rest so body height/pose changes stay anchored!
		var p_rest_inv: Transform3D = skel.get_bone_global_rest(parent_b).affine_inverse() if parent_b >= 0 else Transform3D.IDENTITY
		var local_rest_pts: PackedVector3Array = PackedVector3Array()
		var rest_dirs_local: PackedVector3Array = PackedVector3Array()
		for rp: Vector3 in rest_pts:
			local_rest_pts.append(p_rest_inv * rp)
		for si: int in range(local_rest_pts.size() - 1):
			var d: Vector3 = (local_rest_pts[si + 1] - local_rest_pts[si]).normalized()
			rest_dirs_local.append(d if d.length_squared() > 0.0001 else Vector3(0.0, -1.0, 0.0))

		var cur_arr: Array[Vector3] = []
		var prev_arr: Array[Vector3] = []
		var equil_arr: Array[Vector3] = []
		for rp: Vector3 in rest_pts:
			cur_arr.append(rp)
			prev_arr.append(rp)
			equil_arr.append(rp)

		# Pre-cache per-bone parent, rest basis, and child rest direction (zero per-frame rest lookups)
		var bone_parents: PackedInt32Array = PackedInt32Array()
		var bone_rest_bases: Array[Basis] = []
		var child_rest_dirs: PackedVector3Array = PackedVector3Array()
		for bi_i: int in range(bones.size()):
			var b_id: int = bones[bi_i]
			bone_parents.append(skel.get_bone_parent(b_id))
			bone_rest_bases.append(skel.get_bone_rest(b_id).basis)
			var c_dir: Vector3 = Vector3(0.0, 1.0, 0.0)
			if bi_i + 1 < bones.size():
				var next_o: Vector3 = skel.get_bone_rest(bones[bi_i + 1]).origin
				if next_o.length_squared() > 0.00001:
					c_dir = next_o.normalized()
			child_rest_dirs.append(c_dir)

		var chain_idx: int = _active_chains.size()
		_active_chains.append({
			"name": pref,
			"is_cape": is_cape,
			"parent": parent_b,
			"bones": bones,
			"bone_parents": bone_parents,
			"bone_rest_bases": bone_rest_bases,
			"child_rest_dirs": child_rest_dirs,
			"seg_lens": seg_lens,
			"local_rest_pts": local_rest_pts,
			"rest_dirs_local": rest_dirs_local,
			"cur_pts": cur_arr,
			"prev_pts": prev_arr,
			"equil_pts": equil_arr,
			"bind_col_caps": PackedFloat32Array(),
			"max_angle_deg": 0.0,
		})
		_active_chain_names.append(pref)
		if is_cape:
			_active_cape_indices.append(chain_idx)
		else:
			_active_skirt_indices.append(chain_idx)

	_ensure_body_bones_cached(skel)
	_refresh_cached_material_params()
	_calibrate_skirt_bind_collider_caps(skel)
	active = not _active_chains.is_empty()
	_initialized_sim = false
	reset_simulation()


func _calibrate_skirt_bind_collider_caps(skel: Skeleton3D) -> void:
	if skel == null:
		return
	_update_14_body_colliders(skel)
	var n_col: int = mini(14, _col_a.size())
	for ch: Dictionary in _active_chains:
		if bool(ch["is_cape"]):
			continue
		var p_idx: int = int(ch["parent"])
		var p_rest: Transform3D = skel.get_bone_global_rest(p_idx) if p_idx >= 0 else Transform3D.IDENTITY
		var lrp: PackedVector3Array = ch["local_rest_pts"] as PackedVector3Array
		var caps: PackedFloat32Array = PackedFloat32Array()
		caps.resize(lrp.size() * n_col)
		for k: int in range(lrp.size()):
			var rp: Vector3 = p_rest * lrp[k]
			for ci: int in range(n_col):
				var a: Vector3 = _col_a[ci]
				var b: Vector3 = _col_b[ci]
				var ab: Vector3 = b - a
				var ab_len2: float = ab.length_squared()
				var closest: Vector3 = a
				if ab_len2 > 0.000001:
					closest = a + ab * clampf((rp - a).dot(ab) / ab_len2, 0.0, 1.0)
				caps[k * n_col + ci] = maxf(0.02, rp.distance_to(closest) - 0.002)
		ch["bind_col_caps"] = caps


func get_active_chain_names() -> PackedStringArray:
	return _active_chain_names


func is_using_gpu_compute() -> bool:
	if not active or _lod_throttled:
		return false
	if (_skirt_lattice != null and _skirt_lattice.gpu_active) or (_outer_lattice != null and _outer_lattice.gpu_active):
		return true
	if ContinuumClothGpuSolver.is_gpu_available() and (not _bound_skirt_meshes.is_empty() or not _bound_outer_meshes.is_empty()):
		return true
	return false


func get_active_joint_count() -> int:
	# Reported against the 28-joint CPU spring-bone budget (2 logical joints per chain = 22 max for 11 chains)
	if not active or _lod_throttled:
		return 0
	return _active_chains.size() * 2


func get_max_swing_angle_deg(cape_only: bool = false) -> float:
	var max_a: float = 0.0
	for ch: Dictionary in _active_chains:
		if cape_only and not bool(ch["is_cape"]):
			continue
		if (not cape_only) and bool(ch["is_cape"]):
			continue
		max_a = maxf(max_a, float(ch.get("max_angle_deg", 0.0)))
	return max_a


func reset_simulation() -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return
	_ensure_body_bones_cached(skel)
	_update_14_body_colliders(skel)
	if _cached_skirt_p.is_empty() or _cached_cape_p.is_empty():
		_refresh_cached_material_params()
	_compute_static_equilibrium_poses(skel, _cached_skirt_p, _cached_cape_p)
	for ch: Dictionary in _active_chains:
		var equil: Array[Vector3] = ch["equil_pts"] as Array[Vector3]
		var cur: Array[Vector3] = ch["cur_pts"] as Array[Vector3]
		var prev: Array[Vector3] = ch["prev_pts"] as Array[Vector3]
		for i: int in range(equil.size()):
			cur[i] = equil[i]
			prev[i] = equil[i]
		ch["max_angle_deg"] = 0.0
		var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
		for bi: int in bones:
			skel.reset_bone_pose(bi)
	_lattice_blend = 0.0
	_set_solver_space(Transform3D.IDENTITY)
	if _b_hips < 0 or skel.get_bone_global_pose(_b_hips).basis.y.y > UPRIGHT_HIPS:
		_upright_sec = 1.0
	if _skirt_lattice != null and _skirt_lattice.is_initialized:
		_skirt_lattice.hang_stiffly(skel)
	if _outer_lattice != null and _outer_lattice.is_initialized:
		_outer_lattice.hang_stiffly(skel)
	_bones_at_bind_rest = true
	_equil_skipped_on_gpu = false
	_activity_blend = 0.0
	_has_prev_motion = false
	_prev_skel_pos = skel.global_position
	_prev_skel_yaw = skel.global_rotation.y
	_initialized_sim = true


func _process_modification_with_delta(delta: float) -> void:
	_step_cloth_solver(delta)


func _process_modification() -> void:
	_step_cloth_solver(get_process_delta_time())


func _step_cloth_solver(delta_in: float) -> void:
	if _active_chains.is_empty() or _lod_throttled:
		if _debug_mesh_inst != null and _debug_mesh_inst.visible and _debug_imm != null:
			_debug_imm.clear_surfaces()
		return
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return
	if cloth_physics_config == null:
		cloth_physics_config = ClothMaterialPhysicsConfig.load_active_config()
	if not _initialized_sim:
		reset_simulation()

	var dt: float = delta_in
	if Engine.time_scale < 0.99:
		# In slow motion the cloth keeps its normal steps. In shorter ones every contact would kick it that much harder.
		dt = minf(delta_in / maxf(Engine.time_scale, 0.01), 1.0 / 60.0)
	if dt <= 0.0001 or dt > 0.10:
		dt = 1.0 / 60.0

	# Rebuild the 14 morph-adaptive body colliders in skeleton-local space
	var last_col_a: PackedVector3Array = _col_a.duplicate()
	var last_col_b: PackedVector3Array = _col_b.duplicate()
	_update_14_body_colliders(skel)
	if _outer_lattice != null and _outer_lattice.is_initialized and not _outer_lattice.is_cylindrical:
		_arm_guard.update(skel, _outer_lattice, _col_r[10])

	# Transform external wind into skeleton-local space once per frame
	var skel_inv_basis: Basis = skel.global_transform.basis.inverse()
	var wind_local: Vector3 = skel_inv_basis * _wind_accel_world
	var grav_dir_local: Vector3 = (skel_inv_basis * Vector3(0.0, -1.0, 0.0)).normalized()

	if _cached_skirt_p.is_empty() or _cached_cape_p.is_empty():
		_refresh_cached_material_params()
	var skirt_p: Dictionary = _cached_skirt_p
	var cape_p: Dictionary = _cached_cape_p

	# Track real external excitation (wind, jump, root linear/turntable motion, non-breathing limb motion)
	var excited: bool = (wind_local.length() > 0.015) or (absf(_jump_billow) > 0.01)
	var cur_pos: Vector3 = skel.global_position
	var cur_yaw: float = skel.global_rotation.y
	# Guard against instantaneous world-space teleports (> 1.5m in 1 frame): translate cached external mount capsules & suppress synthetic 1-frame warp velocity kick (0 mid-frame GPU buffer reset!)
	if _has_prev_motion:
		var jump_delta_ws: Vector3 = cur_pos - _prev_skel_pos
		if jump_delta_ws.length_squared() > 2.25:
			for ei: int in range(_ext_world_a.size()):
				_ext_world_a[ei] += jump_delta_ws
				_ext_world_b[ei] += jump_delta_ws
			_prev_skel_pos = cur_pos
			_prev_skel_yaw = cur_yaw
			_update_14_body_colliders(skel)
	var limb_now: PackedVector3Array = PackedVector3Array([
		skel.get_bone_global_pose(_b_lll).origin if _b_lll >= 0 else Vector3.ZERO,
		skel.get_bone_global_pose(_b_rll).origin if _b_rll >= 0 else Vector3.ZERO,
		skel.get_bone_global_pose(_b_lla).origin if _b_lla >= 0 else Vector3.ZERO,
		skel.get_bone_global_pose(_b_rla).origin if _b_rla >= 0 else Vector3.ZERO,
	])
	if _has_prev_motion and dt > 0.0001:
		var root_spd: float = cur_pos.distance_to(_prev_skel_pos) / dt
		var yaw_spd: float = absf(wrapf(cur_yaw - _prev_skel_yaw, -PI, PI)) / dt
		if root_spd > 0.03 or yaw_spd > 0.04:
			excited = true
		elif _prev_limb_pos.size() == 4:
			for li: int in range(4):
				if limb_now[li].distance_to(_prev_limb_pos[li]) / dt > 0.04:
					excited = true
					break
	_prev_skel_pos = cur_pos
	_prev_skel_yaw = cur_yaw
	_prev_limb_pos = limb_now
	_has_prev_motion = true

	var is_dat_mode: bool = (contact_solver_mode != ContactSolverMode.LEGACY_POLAR_BARRIER)
	var is_mounted_rider: bool = not _ext_world_a.is_empty()
	if is_dat_mode and is_mounted_rider:
		excited = true

	if excited:
		_activity_blend = minf(1.0, _activity_blend + dt * 6.0)
	else:
		_activity_blend = maxf(0.0, _activity_blend - dt / 0.35)

	# Exact 0.0000 mm calm idle lock when stationary (even with idle_motion_enabled = true!)
	if _activity_blend <= 0.001:
		_compute_static_equilibrium_poses(skel, skirt_p, cape_p)
		_equil_skipped_on_gpu = false
		_bones_at_bind_rest = false
		var was_active_lat: bool = _lattice_blend > 0.001
		_lattice_blend = 0.0
		_set_solver_space(Transform3D.IDENTITY)
		if _skirt_lattice != null and _skirt_lattice.is_initialized:
			_skirt_lattice.reset_to_skeleton_pose(skel)
			_skirt_lattice.set_blend_only(0.0)
			if was_active_lat:
				_skirt_lattice.update_outer_env_texture(0.014, 1.0)
		if _outer_lattice != null and _outer_lattice.is_initialized:
			_outer_lattice.reset_to_skeleton_pose(skel)
			_outer_lattice.set_blend_only(0.0)
		for ch: Dictionary in _active_chains:
			var equil: Array[Vector3] = ch["equil_pts"] as Array[Vector3]
			var cur: Array[Vector3] = ch["cur_pts"] as Array[Vector3]
			var prev: Array[Vector3] = ch["prev_pts"] as Array[Vector3]
			for k: int in range(equil.size()):
				cur[k] = equil[k]
				prev[k] = equil[k]
			_apply_chain_to_skeleton(skel, ch)
		if debug_draw_collision_shells:
			_draw_debug_wireframes(skel, skirt_p, cape_p)
		elif _debug_imm != null:
			_debug_imm.clear_surfaces()
		return

	if _lattice_needs_rebind and not _live_sculpt_drag_active:
		var now_ms: int = Time.get_ticks_msec()
		if now_ms - _last_lattice_rebind_msec >= 160:
			_last_lattice_rebind_msec = now_ms
			_rebuild_continuum_lattices()

	# Option W1-GPU LOD0 Continuum Cloth Lattice Path:
	# - Legacy Polar Barrier: Standing Hero < 12m (mounted riders fall back to post-IK 32-bone Skirt_* W3 chain solver).
	# - Planar-DAT Modes: Runs full 2D Continuum Cloth Lattice for standing garments & long mounted gowns/coats (>= 0.42 m drop);
	#   short mounted pleated skorts/mini-skirts (< 0.42 m drop) use the post-IK 32-bone Skirt_* seated straddle cone + GPU saddle envelope so 0 waist accordion-buckling occurs!
	var skirt_is_short_mounted: bool = is_mounted_rider and _is_skirt_on_bones_in_saddle()
	var outer_is_short_mounted: bool = is_mounted_rider and _outer_lattice != null and _outer_lattice.is_initialized and (_outer_lattice.y_top - _outer_lattice.y_bot) < 0.42
	var use_skirt_lat: bool = (_skirt_lattice != null and _skirt_lattice.is_initialized and not skirt_is_short_mounted)
	var use_outer_lat: bool = (_outer_lattice != null and _outer_lattice.is_initialized and not outer_is_short_mounted)
	var lod0_substeps: int = _get_lod0_substeps() if ((is_dat_mode or not is_mounted_rider) and (use_skirt_lat or use_outer_lat)) else 0
	if skirt_is_short_mounted and _skirt_lattice != null:
		_skirt_lattice.set_blend_only(0.0)
		_skirt_lattice.set_gpu_mounted_envelope_enabled(true)
	if outer_is_short_mounted and _outer_lattice != null:
		_outer_lattice.set_blend_only(0.0)
		_outer_lattice.set_gpu_mounted_envelope_enabled(true)
	if lod0_substeps > 0:
		if is_dat_mode:
			if is_mounted_rider:
				_lattice_blend = 1.0
				_activity_blend = 1.0
			else:
				_lattice_blend = minf(1.0, _lattice_blend + dt * 5.0)
			if skirt_is_short_mounted or outer_is_short_mounted:
				_compute_static_equilibrium_poses(skel, skirt_p, cape_p)
				for ch_mix: Dictionary in _active_chains:
					var is_cp_mix: bool = bool(ch_mix["is_cape"])
					var run_bone_mix: bool = (skirt_is_short_mounted and not is_cp_mix) or (outer_is_short_mounted and is_cp_mix)
					if run_bone_mix:
						var eq_mix: Array[Vector3] = ch_mix["equil_pts"] as Array[Vector3]
						var cur_mix: Array[Vector3] = ch_mix["cur_pts"] as Array[Vector3]
						var prev_mix: Array[Vector3] = ch_mix["prev_pts"] as Array[Vector3]
						for km: int in range(eq_mix.size()):
							cur_mix[km] = eq_mix[km]
							prev_mix[km] = eq_mix[km]
						_apply_chain_to_skeleton(skel, ch_mix)
					else:
						for bi_mix: int in (ch_mix["bones"] as PackedInt32Array):
							skel.reset_bone_pose(bi_mix)
				_bones_at_bind_rest = false
			elif not _bones_at_bind_rest:
				for ch_m: Dictionary in _active_chains:
					var bones_m: PackedInt32Array = ch_m["bones"] as PackedInt32Array
					for bi_m: int in bones_m:
						skel.reset_bone_pose(bi_m)
				_bones_at_bind_rest = true
			_equil_skipped_on_gpu = not (skirt_is_short_mounted or outer_is_short_mounted)
		else:
			_compute_static_equilibrium_poses(skel, skirt_p, cape_p)
			_equil_skipped_on_gpu = false
			_bones_at_bind_rest = false
			_lattice_blend = minf(1.0, _lattice_blend + dt * 5.0)
			# Keep Skirt_* and Cape_* bones at rest/equil pose so hardware skinning applies exact M_parent
			for ch: Dictionary in _active_chains:
				var equil: Array[Vector3] = ch["equil_pts"] as Array[Vector3]
				var cur: Array[Vector3] = ch["cur_pts"] as Array[Vector3]
				var prev: Array[Vector3] = ch["prev_pts"] as Array[Vector3]
				for k: int in range(equil.size()):
					cur[k] = equil[k]
					prev[k] = equil[k]
				_apply_chain_to_skeleton(skel, ch)

		# Derive physical m/s wind in skeleton-local space (supports both new 3-slider vector & legacy preset forcing)
		var wind_mps_local: Vector3 = skel_inv_basis * _wind_vel_mps_world
		if wind_mps_local.length_squared() < 0.001 and wind_local.length_squared() > 0.001:
			wind_mps_local = wind_local * 6.8

		var hips_o_l: Vector3 = skel.get_bone_global_pose(_b_hips).origin if _b_hips >= 0 else Vector3(0.0, 0.90, 0.0)
		var hips_up_y: float = skel.get_bone_global_pose(_b_hips).basis.y.y if _b_hips >= 0 else 1.0
		var upright_roll_fade: float = clampf((hips_up_y - 0.30) / 0.45, 0.0, 1.0)
		var waist_y_l: float = hips_o_l.y + 0.04
		var sk_env: PackedFloat32Array = PackedFloat32Array()
		var eff_blend: float = clampf(_lattice_blend * _activity_blend * upright_roll_fade, 0.0, 1.0)
		if upright_roll_fade <= 0.01:
			_set_solver_space(Transform3D.IDENTITY)
			_upright_sec = 0.0
			if use_skirt_lat:
				_skirt_lattice.hang_stiffly(skel)
			if use_outer_lat:
				_outer_lattice.hang_stiffly(skel)
			return

		# If skirts and coats were free as soon as she turns up from her back, they would fall around the wrong side of her legs and stay there
		if is_mounted_rider:
			_upright_sec = 1.0
		elif _upright_sec > 0.0 or hips_up_y > UPRIGHT_HIPS:
			_upright_sec = minf(1.0, _upright_sec + dt)
		var skirts_hang: bool = _upright_sec < SKIRT_RELEASE_SEC
		var skirt_blend: float = eff_blend * clampf((_upright_sec - SKIRT_RELEASE_SEC) / SKIRT_RELEASE_SEC, 0.0, 1.0)
		var is_coat: bool = use_outer_lat and _outer_lattice.is_cylindrical

		if _solver_space != Transform3D.IDENTITY:
			last_col_a = _solver_space.affine_inverse() * last_col_a
			last_col_b = _solver_space.affine_inverse() * last_col_b
		var skel_col_a: PackedVector3Array = _col_a
		var skel_col_b: PackedVector3Array = _col_b
		_set_solver_space(Transform3D.IDENTITY if is_mounted_rider or not is_dat_mode else _get_turned_solver_space(skel, dt))
		if _solver_space != Transform3D.IDENTITY:
			var to_solver: Transform3D = _solver_space.affine_inverse()
			_col_a = to_solver * _col_a
			_col_b = to_solver * _col_b
			wind_mps_local = to_solver.basis * wind_mps_local

		var leg_steps: int = 1 if is_mounted_rider else _count_leg_steps(last_col_a, last_col_b)
		# The steps share the inner steps of the solver, so that a slow computer does not get several times the work
		lod0_substeps = ceili(float(lod0_substeps) / float(leg_steps))
		var now_col_a: PackedVector3Array = _col_a.duplicate()
		var now_col_b: PackedVector3Array = _col_b.duplicate()
		for leg_step: int in range(1, leg_steps + 1):
			for ci: int in range(now_col_a.size() if leg_steps > 1 else 0):
				_col_a[ci] = last_col_a[ci].lerp(now_col_a[ci], float(leg_step) / float(leg_steps))
				_col_b[ci] = last_col_b[ci].lerp(now_col_b[ci], float(leg_step) / float(leg_steps))
			if use_skirt_lat and skirts_hang:
				_skirt_lattice.hang_stiffly(skel)
				if use_outer_lat:
					_outer_lattice.occ_env_enabled_for_outer = is_dat_mode
			elif use_skirt_lat:
				_skirt_lattice.set_gpu_mounted_envelope_enabled(is_mounted_rider)
				if is_dat_mode and is_mounted_rider and not _skirt_lattice.mounted_warm_started:
					_skirt_lattice.warm_start_mounted_drape(skel, _col_a, _col_b, _col_r, skirt_p, waist_y_l, null)
				_skirt_lattice.step_xpbd(skel, dt / leg_steps, wind_mps_local, _jump_billow, skirt_p, _col_a, _col_b, _col_r, PackedFloat32Array(), 0.0, 1.0, 1, 1, waist_y_l, lod0_substeps, null)
				var env_pad: float = clampf(float(skirt_p.get("shell_thickness_m", 0.012)) + 0.006, 0.012, 0.024)
				if not is_dat_mode:
					_skirt_lattice.update_outer_env_texture(env_pad, 0.55)
					if use_outer_lat:
						_outer_lattice.apply_outer_skirt_barrier(_skirt_lattice)
				elif use_outer_lat:
					# Standing uses 44x24 triangle-rasterized occupancy-only GPU sub-quad barrier (0 phantom hoop!);
					# Mounted disables 1D polar GPU barrier so horizontal horse-croup trains never radial-project!
					_outer_lattice.occ_env_enabled_for_outer = not is_mounted_rider
					_outer_lattice.occ_env_pad_for_outer = env_pad * 0.75
					if not (_skirt_lattice.gpu_active and _outer_lattice.gpu_active):
						_skirt_lattice.update_occupancy_env_texture_for_outer(skel, _outer_lattice, env_pad * 0.75, not is_mounted_rider)
				_skirt_lattice.upload_to_gpu(skel, skirt_blend)

			if is_coat and skirts_hang:
				_outer_lattice.hang_stiffly(skel)
			elif use_outer_lat:
				var active_sk_barrier: ContinuumClothLattice = _skirt_lattice if use_skirt_lat else null
				if active_sk_barrier == null and _outer_lattice.occ_env_enabled_for_outer:
					_outer_lattice.occ_env_enabled_for_outer = false
					_outer_lattice.switch_off_skirt_barrier()
				# Keep GPU mounted capsule envelope ALWAYS active for coats, capes & mantles so fabric glides cleanly over cantle, croup & wings!
				_outer_lattice.set_gpu_mounted_envelope_enabled(is_mounted_rider)
				if is_dat_mode and is_mounted_rider and not _outer_lattice.mounted_warm_started:
					_outer_lattice.warm_start_mounted_drape(skel, _col_a, _col_b, _col_r, cape_p, waist_y_l, active_sk_barrier)
				_outer_lattice.step_xpbd(skel, dt / leg_steps, wind_mps_local, _jump_billow, cape_p, _col_a, _col_b, _col_r, sk_env, 0.05, waist_y_l + 0.05, 16, 24, waist_y_l, lod0_substeps, active_sk_barrier)
				_outer_lattice.upload_to_gpu(skel, skirt_blend if is_coat else eff_blend)
		_col_a = skel_col_a
		_col_b = skel_col_b

		if debug_draw_collision_shells:
			_draw_debug_wireframes(skel, skirt_p, cape_p)
		elif _debug_imm != null:
			_debug_imm.clear_surfaces()
		return
	elif _lattice_blend > 0.001:
		_lattice_blend = 0.0 if (skirt_is_short_mounted or outer_is_short_mounted) else maxf(0.0, _lattice_blend - dt * 5.0)
		if _skirt_lattice != null and _skirt_lattice.is_initialized:
			_skirt_lattice.set_blend_only(0.0 if skirt_is_short_mounted else _lattice_blend)
		if _outer_lattice != null and _outer_lattice.is_initialized:
			_outer_lattice.set_blend_only(0.0 if outer_is_short_mounted else _lattice_blend)

	_compute_static_equilibrium_poses(skel, skirt_p, cape_p)
	_equil_skipped_on_gpu = false
	_bones_at_bind_rest = false

	# 120 Hz = 2 deterministic Verlet/XPBD sub-steps per frame
	var sub_dt: float = dt * 0.5
	var sub_dt2: float = sub_dt * sub_dt

	for _sub: int in range(2):
		# Pass A: Verlet integration toward collision-free equil_pts + angular cone + inelastic body collisions
		for ch_i: int in range(_active_chains.size()):
			var ch: Dictionary = _active_chains[ch_i]
			var is_cape: bool = bool(ch["is_cape"])
			var mp: Dictionary = cape_p if is_cape else skirt_p

			var mass: float = maxf(0.20, float(mp["mass_density"]))
			var stiff: float = clampf(float(mp["bending_stiffness"]), 0.05, 0.98)
			var drag: float = clampf(float(mp["air_drag"]), 0.05, 0.85)
			var grav_s: float = clampf(float(mp["gravity_scale"]), 0.1, 2.0)
			var max_swing_rad: float = deg_to_rad(clampf(float(mp["max_swing_deg"]), 5.0, 75.0))
			var shell_thick: float = float(mp["shell_thickness_m"])

			var seg_lens: PackedFloat32Array = ch["seg_lens"] as PackedFloat32Array
			var cur: Array[Vector3] = ch["cur_pts"] as Array[Vector3]
			var prev: Array[Vector3] = ch["prev_pts"] as Array[Vector3]
			var equil: Array[Vector3] = ch["equil_pts"] as Array[Vector3]
			var bind_caps: PackedFloat32Array = ch["bind_col_caps"] as PackedFloat32Array
			var n_pts: int = cur.size()

			# Pin root anchor exactly to equilibrium root
			cur[0] = equil[0]
			prev[0] = equil[0]

			var eff_wind_v: Vector3 = wind_local
			if skirt_is_short_mounted and not is_cape:
				max_swing_rad = minf(max_swing_rad, deg_to_rad(22.0))
				eff_wind_v = Vector3(wind_local.x * 0.34, minf(0.0, wind_local.y * 0.20), wind_local.z * 0.34)
			var damp: float = clampf(1.0 - drag * sub_dt * 11.0, 0.70, 0.98)
			# Authored rest pose is already 1g-draped; apply extra gravity/wind only when dynamically excited!
			var base_accel: Vector3 = grav_dir_local * (9.8 * grav_s * 0.18 * _activity_blend) + eff_wind_v * (1.35 / mass)

			for k: int in range(1, n_pts):
				var target_eq: Vector3 = equil[k]
				var vel: Vector3 = (cur[k] - prev[k]) * damp
				prev[k] = cur[k]

				var jump_f: Vector3 = Vector3.ZERO
				if absf(_jump_billow) > 0.01:
					var rad_xz: Vector3 = Vector3(cur[k].x, 0.0, cur[k].z)
					if rad_xz.length_squared() > 0.0001:
						rad_xz = rad_xz.normalized()
					else:
						rad_xz = Vector3(0.0, 0.0, 1.0)
					var billow_scale: float = clampf(1.35 / mass, 0.25, 2.2)
					jump_f = (rad_xz * 9.5 + Vector3(0.0, 4.2, 0.0)) * _jump_billow * billow_scale

				# LOD1 Option W3: gentle pendular compliance instead of harsh 145 rest-pose mousetrap spring
				var k_frac: float = float(k) / float(n_pts - 1)
				var spring_pull: Vector3 = (target_eq - cur[k]) * (stiff * 32.0 * (1.15 - 0.35 * k_frac))
				cur[k] += vel + (base_accel + jump_f + spring_pull) * sub_dt2

			# Distance & angular cone constraints (root -> tip)
			for k: int in range(1, n_pts):
				var parent_pt: Vector3 = cur[k - 1]
				var eq_dir: Vector3 = (equil[k] - equil[k - 1]).normalized()
				var dvec: Vector3 = cur[k] - parent_pt
				var dlen: float = dvec.length()
				var dir: Vector3 = (dvec / dlen) if dlen > 0.0001 else eq_dir

				var dot_r: float = clampf(dir.dot(eq_dir), -1.0, 1.0)
				var ang: float = acos(dot_r)
				if ang > max_swing_rad and ang > 0.0001:
					var axis: Vector3 = eq_dir.cross(dir)
					if axis.length_squared() > 0.000001:
						dir = eq_dir.rotated(axis.normalized(), max_swing_rad)
					else:
						dir = eq_dir
				cur[k] = parent_pt + dir * seg_lens[k - 1]

			# Collide nodes 1..n-1 against 14 morph-adaptive body colliders with inelastic XPBD projection
			var extra_r: float = shell_thick + (0.010 if is_cape else 0.006)
			var ch_nm_v: String = String(ch["name"])
			var is_rear_sk_v: bool = ch_nm_v.begins_with("Skirt_B")
			for k: int in range(1, n_pts):
				var pushed: Vector3 = _resolve_body_collisions_calibrated(cur[k], extra_r, is_cape, k, bind_caps)
				var parent_pt: Vector3 = cur[k - 1]
				if skirt_is_short_mounted and not is_cape:
					# Prevent gallop slipstream or croup recoil from flipping short pleated skort into a horizontal tabletop!
					var min_drop_k: float = 0.60 if is_rear_sk_v else 0.44
					pushed.y = minf(pushed.y, parent_pt.y - seg_lens[k - 1] * min_drop_k)
				var d2: Vector3 = pushed - parent_pt
				var l2: float = d2.length()
				if l2 > 0.0001:
					pushed = parent_pt + (d2 / l2) * seg_lens[k - 1]
				_apply_inelastic_projection(cur, prev, k, pushed)

		# Pass B: Azimuthal Crinoline Hoop-Memory Struts on active Skirt chains
		var hoop_mem: float = clampf(float(skirt_p["hoop_memory"]), 0.0, 1.0)
		if _active_skirt_indices.size() >= 4 and hoop_mem > 0.01:
			_solve_skirt_hoop_memory(skel, hoop_mem)

		# Pass C: Bidirectional Swept Skirt-Cupola <-> Dorsal Cape Compliance Repulsion
		if not _active_skirt_indices.is_empty() and not _active_cape_indices.is_empty():
			_solve_cape_vs_skirt_compliance(skel, skirt_p, cape_p)

	# Smoothly blend back into exact static equil_pts as _activity_blend decays toward 0.0
	if _activity_blend < 0.999:
		var settle_t: float = 1.0 - _activity_blend
		for ch: Dictionary in _active_chains:
			var equil: Array[Vector3] = ch["equil_pts"] as Array[Vector3]
			var cur: Array[Vector3] = ch["cur_pts"] as Array[Vector3]
			var prev: Array[Vector3] = ch["prev_pts"] as Array[Vector3]
			for k: int in range(1, cur.size()):
				cur[k] = cur[k].lerp(equil[k], settle_t * 0.35)
				prev[k] = prev[k].lerp(equil[k], settle_t * 0.35)

	# Pass D: Write solved node positions back into Skeleton3D bone rotations
	for ch: Dictionary in _active_chains:
		_apply_chain_to_skeleton(skel, ch)

	# Optional live 3D wireframe debug overlay
	if debug_draw_collision_shells:
		_draw_debug_wireframes(skel, skirt_p, cape_p)
	elif _debug_imm != null:
		_debug_imm.clear_surfaces()


func _apply_inelastic_projection(cur: Array[Vector3], prev: Array[Vector3], k: int, new_p: Vector3) -> void:
	var corr: Vector3 = new_p - cur[k]
	var corr_len2: float = corr.length_squared()
	if corr_len2 > 1e-9:
		var n: Vector3 = corr / sqrt(corr_len2)
		var vel: Vector3 = cur[k] - prev[k]
		var vn: float = vel.dot(n)
		if vn < 0.0:
			vel -= n * vn
		cur[k] = new_p
		prev[k] = new_p - vel * 0.80


func _sample_skirt_cupola_target_r(
	t_drop: float,
	drop_ramp: float,
	env_r: float,
	rear_center_w: float,
	margin: float,
	is_lateral_cape: bool = false
) -> float:
	var bustle_gauss: float = exp(-pow((t_drop - 0.18) / 0.15, 2.0))
	var bustle_extra: float = minf(0.058, _rear_bustle_pad * 0.48) * bustle_gauss * rear_center_w
	var r_from_bones: float = maxf(env_r, lerpf(0.14, env_r, drop_ramp) + bustle_extra) * CHORD_SAG_BOOST + margin
	if _skirt_shell_radii.w > 0.05:
		var shell_r: float = 0.145
		if t_drop <= 0.15:
			shell_r = lerpf(0.145, _skirt_shell_radii.x, t_drop / 0.15)
		elif t_drop <= 0.45:
			shell_r = lerpf(_skirt_shell_radii.x, _skirt_shell_radii.y, (t_drop - 0.15) / 0.30)
		elif t_drop <= 0.75:
			shell_r = lerpf(_skirt_shell_radii.y, _skirt_shell_radii.z, (t_drop - 0.45) / 0.30)
		else:
			shell_r = lerpf(_skirt_shell_radii.z, _skirt_shell_radii.w, clampf((t_drop - 0.75) / 0.25, 0.0, 1.0))
		var morph_s: float = 1.0 + maxf(0.0, _fat_mass * 0.07 + _hip_morph * 0.05)
		# Full hip-to-hem chord-sag pad (0.078 m center, 0.088 m lateral Cape_L/R across wide 0.52 m mantles)
		var chord_pad: float = (0.088 if is_lateral_cape else 0.078) * smoothstep(0.05, 0.22, t_drop)
		var r_from_shell: float = shell_r * morph_s * 0.88 * drop_ramp + bustle_extra + maxf(0.036, chord_pad)
		return maxf(r_from_bones, r_from_shell)
	return r_from_bones


func _compute_static_equilibrium_poses(skel: Skeleton3D, skirt_p: Dictionary, cape_p: Dictionary) -> void:
	var hips_o: Vector3 = skel.get_bone_global_pose(_b_hips).origin if _b_hips >= 0 else Vector3(0.0, 0.90, 0.0)
	var waist_y: float = hips_o.y + 0.035
	var center_xz: Vector2 = Vector2(hips_o.x, hips_o.z)
	var margin: float = float(skirt_p.get("shell_thickness_m", 0.008)) + float(cape_p.get("shell_thickness_m", 0.004)) + 0.012

	# 1. Skirt static equilibrium:
	#    - Standing: exact authored rest pose anchored to parent bone (0.00 deg idle distortion!)
	#    - Mounted (Phase C2 — Alt M2 Regal Bell & Lap-Bridge, adapted from MIT azakhary/humanoit straddle support-halfspace):
	#      coordinate-exact post-IK 8-chain seated straddle cone + swept royal bustle bell + inner-cleft lap-bridge clearance.
	var is_mounted_eq: bool = not _ext_world_a.is_empty()
	var l_hip_sk: Vector3 = skel.get_bone_global_pose(_b_lul).origin if _b_lul >= 0 else hips_o
	var r_hip_sk: Vector3 = skel.get_bone_global_pose(_b_rul).origin if _b_rul >= 0 else hips_o
	var l_knee_sk: Vector3 = skel.get_bone_global_pose(_b_lll).origin if _b_lll >= 0 else l_hip_sk
	var r_knee_sk: Vector3 = skel.get_bone_global_pose(_b_rll).origin if _b_rll >= 0 else r_hip_sk
	var l_thigh_dir: Vector3 = (l_knee_sk - l_hip_sk).normalized() if l_knee_sk.distance_squared_to(l_hip_sk) > 1e-6 else Vector3(0.0, -1.0, 0.0)
	var r_thigh_dir: Vector3 = (r_knee_sk - r_hip_sk).normalized() if r_knee_sk.distance_squared_to(r_hip_sk) > 1e-6 else Vector3(0.0, -1.0, 0.0)
	var lap_mid_dir: Vector3 = ((l_thigh_dir + r_thigh_dir) * 0.5).normalized() if (l_thigh_dir + r_thigh_dir).length_squared() > 1e-6 else Vector3(0.0, -1.0, 0.0)
	var fwd_horiz: Vector3 = Vector3(lap_mid_dir.x, 0.0, lap_mid_dir.z)
	fwd_horiz = fwd_horiz.normalized() if fwd_horiz.length_squared() > 1e-6 else Vector3(0.0, 0.0, -1.0)
	var back_horiz: Vector3 = -fwd_horiz
	var sk_extra_pad: float = float(skirt_p.get("shell_thickness_m", 0.008)) + 0.008

	var is_short_mounted_sk: bool = is_mounted_eq and _is_skirt_on_bones_in_saddle()

	for si_idx: int in _active_skirt_indices:
		var ch_s: Dictionary = _active_chains[si_idx]
		var ch_name: String = String(ch_s["name"])
		var p_idx: int = int(ch_s["parent"])
		var p_xform: Transform3D = skel.get_bone_global_pose(p_idx) if p_idx >= 0 else Transform3D.IDENTITY
		var lrp: PackedVector3Array = ch_s["local_rest_pts"] as PackedVector3Array
		var seg_s: PackedFloat32Array = ch_s["seg_lens"] as PackedFloat32Array
		var eq_s: Array[Vector3] = ch_s["equil_pts"] as Array[Vector3]
		if not is_mounted_eq:
			for k: int in range(lrp.size()):
				eq_s[k] = p_xform * lrp[k]
			continue

		eq_s[0] = p_xform * lrp[0]
		var mid_rest: Vector3 = p_xform * lrp[mini(2, lrp.size() - 1)]
		var out_rad: Vector3 = Vector3(mid_rest.x - hips_o.x, 0.0, mid_rest.z - hips_o.z)
		out_rad = out_rad.normalized() if out_rad.length_squared() > 1e-6 else fwd_horiz
		var is_left_side: bool = mid_rest.distance_squared_to(l_knee_sk) <= mid_rest.distance_squared_to(r_knee_sk)
		var my_thigh_dir: Vector3 = l_thigh_dir if is_left_side else r_thigh_dir
		var thigh_lat: Vector3 = Vector3(my_thigh_dir.x, 0.0, my_thigh_dir.z)
		thigh_lat = thigh_lat.normalized() if thigh_lat.length_squared() > 1e-6 else out_rad

		for k: int in range(1, lrp.size()):
			var rest_pt: Vector3 = p_xform * lrp[k]
			var prev_rest: Vector3 = p_xform * lrp[k - 1]
			var rest_dir: Vector3 = (rest_pt - prev_rest).normalized()
			var seg_l: float = seg_s[k - 1] if (k - 1) < seg_s.size() else prev_rest.distance_to(rest_pt)
			var kt: float = float(k - 1) / float(maxi(1, lrp.size() - 2))
			var target_dir: Vector3 = rest_dir

			if is_short_mounted_sk:
				# Tailored short riding skort (< 0.42 m): arches cleanly over flexed two-point thighs & drapes in a 38-48 deg royal bell (0 horizontal tabletop!)
				if ch_name == "Skirt_FL" or ch_name == "Skirt_FR":
					var over_th_s: Vector3 = (my_thigh_dir + Vector3(0.0, 0.22, 0.0) + out_rad * 0.34).normalized()
					var fall_th_s: Vector3 = (Vector3(0.0, -0.84, 0.0) + thigh_lat * 0.44 + out_rad * 0.28).normalized()
					target_dir = over_th_s.lerp(fall_th_s, smoothstep(0.08, 0.65, kt)).normalized()
				elif ch_name == "Skirt_F_L" or ch_name == "Skirt_F_R":
					var bridge_up_s: Vector3 = (lap_mid_dir + Vector3(0.0, 0.20, 0.0) + out_rad * 0.24 + fwd_horiz * 0.22).normalized()
					var bridge_fall_s: Vector3 = (Vector3(0.0, -0.84, 0.0) + fwd_horiz * 0.38 + out_rad * 0.24).normalized()
					target_dir = bridge_up_s.lerp(bridge_fall_s, smoothstep(0.08, 0.68, kt)).normalized()
				elif ch_name == "Skirt_BL" or ch_name == "Skirt_BR":
					target_dir = (Vector3(0.0, -0.78, 0.0) + out_rad * 0.46 + back_horiz * 0.34).normalized()
				else:
					target_dir = (Vector3(0.0, -0.76, 0.0) + back_horiz * 0.52 + out_rad * 0.22).normalized()
			elif ch_name == "Skirt_FL" or ch_name == "Skirt_FR":
				var over_th: Vector3 = (my_thigh_dir + Vector3(0.0, 0.36, 0.0) + out_rad * 0.44).normalized()
				var fall_th: Vector3 = (Vector3(0.0, -0.88, 0.0) + thigh_lat * 0.55 + out_rad * 0.16).normalized()
				target_dir = over_th.lerp(fall_th, smoothstep(0.05, 0.85, kt)).normalized()
			elif ch_name == "Skirt_F_L" or ch_name == "Skirt_F_R":
				var bridge_up: Vector3 = (lap_mid_dir + Vector3(0.0, 0.38, 0.0) + out_rad * 0.26 + fwd_horiz * 0.16).normalized()
				var bridge_fall: Vector3 = (Vector3(0.0, -0.84, 0.0) + fwd_horiz * 0.44 + out_rad * 0.24).normalized()
				target_dir = bridge_up.lerp(bridge_fall, smoothstep(0.15, 0.90, kt)).normalized()
			elif ch_name == "Skirt_BL" or ch_name == "Skirt_BR":
				target_dir = (rest_dir + out_rad * 0.76 + back_horiz * 0.28 + Vector3(0.0, 0.28 * (1.0 - kt * 0.4), 0.0)).normalized()
			else:
				target_dir = (rest_dir + back_horiz * (0.62 * (1.0 - kt * 0.25)) + out_rad * 0.24 + Vector3(0.0, 0.48 * (1.0 - kt * 0.45), 0.0)).normalized()

			var cand_pt: Vector3 = eq_s[k - 1] + target_dir * seg_l
			for ci_r: int in range(_col_a.size()):
				if ci_r < (5 if is_short_mounted_sk else 6) or (ci_r >= 10 and ci_r < 14):
					continue
				if is_short_mounted_sk and ci_r >= 14:
					# Short skort vertices are strictly above y_bot (~0.66 m) and projected conformally by GPU mounted_envelope_active;
					# never push virtual ankle-length bone links _03/_04 upward (+Y) off the lower horse barrel!
					continue
				var ca_c: Vector3 = _col_a[ci_r]
				var cb_c: Vector3 = _col_b[ci_r]
				var cr_c: float = _col_r[ci_r] + ((0.034 if is_short_mounted_sk else 0.026) if (ci_r == 6 or ci_r == 7) else sk_extra_pad)
				var ab_c: Vector3 = cb_c - ca_c
				var ab2_c: float = ab_c.length_squared()
				var cl_c: Vector3 = ca_c + ab_c * (clampf((cand_pt - ca_c).dot(ab_c) / ab2_c, 0.0, 1.0) if ab2_c > 1e-6 else 0.0)
				var df_c: Vector3 = cand_pt - cl_c
				var d2_c: float = df_c.length_squared()
				if d2_c < cr_c * cr_c:
					var d_c: float = sqrt(maxf(d2_c, 1e-10))
					var n_c: Vector3 = (df_c / d_c) if d_c > 0.0001 else Vector3(0.0, 1.0, 0.0)
					if is_short_mounted_sk and (ci_r == 6 or ci_r == 7):
						# Clear cleanly UP & OVER the flexed two-point upper thigh (+18-34 mm shell margin -> 0 stocking poke!)
						n_c.y = maxf(n_c.y, 0.42)
						n_c = (n_c + out_rad * 0.25).normalized()
					elif is_short_mounted_sk:
						n_c.y = minf(n_c.y, 0.12)
						if Vector2(n_c.x, n_c.z).length_squared() < 0.01:
							n_c = Vector3(out_rad.x, 0.0, out_rad.z)
						n_c = n_c.normalized()
					elif (ci_r == 6 or ci_r == 7) and n_c.y < 0.15:
						n_c.y = 0.35
						n_c = n_c.normalized()
					cand_pt = cl_c + n_c * cr_c
			if is_short_mounted_sk:
				var min_eq_drop: float = 0.60 if ch_name.begins_with("Skirt_B") else 0.42
				cand_pt.y = minf(cand_pt.y, eq_s[k - 1].y - seg_l * min_eq_drop)
			var final_d: Vector3 = cand_pt - eq_s[k - 1]
			eq_s[k] = eq_s[k - 1] + (final_d.normalized() if final_d.length_squared() > 1e-8 else target_dir) * seg_l

	# 2. Cape static equilibrium = authored rest pose smoothly projected outside torso + glutes/rear-legs chord-sag curtain + sleeve-inflated arms + skirt cupola
	var cape_extra_r: float = float(cape_p.get("shell_thickness_m", 0.004)) + 0.036
	for ci_idx: int in _active_cape_indices:
		var ch_c: Dictionary = _active_chains[ci_idx]
		var p_idx: int = int(ch_c["parent"])
		var p_xform: Transform3D = skel.get_bone_global_pose(p_idx) if p_idx >= 0 else Transform3D.IDENTITY
		var lrp: PackedVector3Array = ch_c["local_rest_pts"] as PackedVector3Array
		var seg_c: PackedFloat32Array = ch_c["seg_lens"] as PackedFloat32Array
		var eq_c: Array[Vector3] = ch_c["equil_pts"] as Array[Vector3]
		eq_c[0] = p_xform * lrp[0]
		var is_lat_c: bool = (String(ch_c["name"]) != "Cape_C")
		for k: int in range(1, lrp.size()):
			var pt: Vector3 = p_xform * lrp[k]
			# Ensure full-length royal mantles clear wide glutes AND stepped-back contrapposto thighs/calves across the Cape_L-C-R chord!
			if not is_mounted_eq and pt.y < waist_y + 0.08:
				var max_body_z_at_y: float = hips_o.z + 0.14
				var max_ci: int = mini(10, _col_a.size())
				for bci: int in range(5, max_ci):
					var ca_b: Vector3 = _col_a[bci]
					var cb_b: Vector3 = _col_b[bci]
					var cr_b: float = _col_r[bci]
					var ymin_b: float = minf(ca_b.y, cb_b.y) - cr_b - 0.14
					var ymax_b: float = maxf(ca_b.y, cb_b.y) + cr_b + 0.14
					if pt.y >= ymin_b and pt.y <= ymax_b:
						var dy_b: float = cb_b.y - ca_b.y
						var tb: float = clampf((pt.y - ca_b.y) / dy_b, 0.0, 1.0) if absf(dy_b) > 0.001 else 0.5
						var sample_p: Vector3 = ca_b.lerp(cb_b, tb)
						max_body_z_at_y = maxf(max_body_z_at_y, sample_p.z + cr_b + 0.044)
				var min_rear_z: float = (max_body_z_at_y - 0.014) if is_lat_c else max_body_z_at_y
				if pt.z < min_rear_z:
					pt.z = min_rear_z
			# Project outside torso + sleeve-inflated lowered arms (+0.032 m sleeve pad on arms 10..13)
			pt = _resolve_body_collisions_calibrated(pt, cape_extra_r, true, k, PackedFloat32Array())
			# Project outside continuous C1-smooth 3D Skirt Cupola below waist_y + 0.015 down to floor-length hems!
			if not _active_skirt_indices.is_empty() and pt.y <= waist_y + 0.015:
				var rel_c: Vector2 = Vector2(pt.x, pt.z) - center_xz
				var r_cape: float = rel_c.length()
				var dir_xz: Vector2 = (rel_c / r_cape) if r_cape > 0.001 else Vector2(0.0, 1.0)
				var t_drop: float = clampf((waist_y - pt.y) / 0.78, 0.0, 1.0)
				var drop_u: float = clampf((waist_y + 0.015 - pt.y) / 0.16, 0.0, 1.0)
				var drop_ramp: float = drop_u * drop_u * (3.0 - 2.0 * drop_u) # C1 Hermite waist ramp
				var env_r: float = 0.0
				for si_idx: int in _active_skirt_indices:
					var eq_s: Array[Vector3] = _active_chains[si_idx]["equil_pts"] as Array[Vector3]
					for sk_k: int in range(1, eq_s.size()):
						var spt: Vector3 = eq_s[sk_k]
						if absf(spt.y - pt.y) <= 0.18:
							var s_rel: Vector2 = Vector2(spt.x, spt.z) - center_xz
							if s_rel.y > 0.0:
								env_r = maxf(env_r, s_rel.length())
				if env_r > 0.04 or _skirt_shell_radii.w > 0.05:
					var rear_center_w: float = clampf((dir_xz.y - 0.15) / 0.85, 0.0, 1.0)
					var r_target: float = _sample_skirt_cupola_target_r(t_drop, drop_ramp, env_r, rear_center_w, margin, is_lat_c)
					if r_cape < r_target:
						var push_d: float = r_target - r_cape
						var target_xz: Vector2 = Vector2(pt.x + dir_xz.x * push_d, pt.z + dir_xz.y * push_d)
						var par_c: Vector3 = eq_c[k - 1]
						var seg_len: float = seg_c[k - 1]
						var dxz: Vector2 = target_xz - Vector2(par_c.x, par_c.z)
						var dxz_len: float = dxz.length()
						if dxz_len < seg_len * 0.995:
							pt = Vector3(target_xz.x, par_c.y - sqrt(maxf(0.0, seg_len * seg_len - dxz_len * dxz_len)), target_xz.y)
						else:
							var cone_n: Vector3 = Vector3(dir_xz.x, 0.38, dir_xz.y).normalized()
							pt = pt + cone_n * push_d
			# Re-enforce exact segment length from parent equil node
			var par_e: Vector3 = eq_c[k - 1]
			var de: Vector3 = pt - par_e
			var le: float = de.length()
			eq_c[k] = (par_e + (de / le) * seg_c[k - 1]) if le > 0.0001 else (par_e + Vector3(0.0, -seg_c[k - 1], 0.0))


func _update_14_body_colliders(skel: Skeleton3D) -> void:
	_ensure_body_bones_cached(skel)
	var p_hips: Vector3 = skel.get_bone_global_pose(_b_hips).origin if _b_hips >= 0 else Vector3(0.0, 0.90, 0.0)
	var p_spine: Vector3 = skel.get_bone_global_pose(_b_spine).origin if _b_spine >= 0 else p_hips + Vector3(0.0, 0.12, 0.0)
	var p_chest: Vector3 = skel.get_bone_global_pose(_b_chest).origin if _b_chest >= 0 else p_spine + Vector3(0.0, 0.14, 0.0)
	var p_uchest: Vector3 = skel.get_bone_global_pose(_b_uchest).origin if _b_uchest >= 0 else p_chest + Vector3(0.0, 0.10, 0.0)

	var p_lul: Vector3 = skel.get_bone_global_pose(_b_lul).origin if _b_lul >= 0 else p_hips + Vector3(0.09, -0.04, 0.0)
	var p_rul: Vector3 = skel.get_bone_global_pose(_b_rul).origin if _b_rul >= 0 else p_hips + Vector3(-0.09, -0.04, 0.0)
	var p_lll: Vector3 = skel.get_bone_global_pose(_b_lll).origin if _b_lll >= 0 else p_lul + Vector3(0.0, -0.40, 0.0)
	var p_rll: Vector3 = skel.get_bone_global_pose(_b_rll).origin if _b_rll >= 0 else p_rul + Vector3(0.0, -0.40, 0.0)
	var p_lf: Vector3 = skel.get_bone_global_pose(_b_lf).origin if _b_lf >= 0 else p_lll + Vector3(0.0, -0.38, 0.0)
	var p_rf: Vector3 = skel.get_bone_global_pose(_b_rf).origin if _b_rf >= 0 else p_rll + Vector3(0.0, -0.38, 0.0)

	var p_lua: Vector3 = skel.get_bone_global_pose(_b_lua).origin if _b_lua >= 0 else p_uchest + Vector3(0.14, 0.02, 0.0)
	var p_rua: Vector3 = skel.get_bone_global_pose(_b_rua).origin if _b_rua >= 0 else p_uchest + Vector3(-0.14, 0.02, 0.0)
	var p_lla: Vector3 = skel.get_bone_global_pose(_b_lla).origin if _b_lla >= 0 else p_lua + Vector3(0.16, -0.18, 0.0)
	var p_rla: Vector3 = skel.get_bone_global_pose(_b_rla).origin if _b_rla >= 0 else p_rua + Vector3(-0.16, -0.18, 0.0)
	var p_lh: Vector3 = skel.get_bone_global_pose(_b_lh).origin if _b_lh >= 0 else p_lla + Vector3(0.12, -0.18, 0.0)
	var p_rh: Vector3 = skel.get_bone_global_pose(_b_rh).origin if _b_rh >= 0 else p_rla + Vector3(-0.12, -0.18, 0.0)

	# Morph-adaptive radii scaling
	var frame_pad: float = _fat_mass * 0.026 + _muscle_mass * 0.012 + maxf(0.0, _stocky_slender) * 0.014 - maxf(0.0, -_stocky_slender) * 0.008
	var bloomer_pad: float = 0.022 if _has_under_bloomers else 0.0
	var r_pelvis: float = clampf(0.128 + frame_pad + _hip_morph * 0.024 + bloomer_pad, 0.105, 0.215)
	var r_waist: float = clampf(0.098 + frame_pad * 0.85 + (_waist_morph * (0.024 if _waist_morph >= 0.0 else 0.016)), 0.074, 0.165)
	var r_chest: float = clampf(0.118 + frame_pad * 0.90, 0.098, 0.185)
	var r_bust: float = clampf(0.068 + _fat_mass * 0.018 + maxf(0.0, _bust_morph) * 0.028, 0.055, 0.125)
	var r_glutes: float = clampf(0.116 + _fat_mass * 0.026 + (_glute_morph * (0.032 if _glute_morph >= 0.0 else 0.020)) + bloomer_pad, 0.088, 0.210)
	var r_thigh: float = clampf(0.074 + frame_pad * 0.72 + (_thigh_morph * (0.024 if _thigh_morph >= 0.0 else 0.016)) + bloomer_pad * 0.6 + _boot_collider_pad * 0.12, 0.056, 0.175)
	var r_calf: float = clampf(0.056 + frame_pad * 0.50 + minf(0.0, _thigh_morph) * 0.008 + _boot_collider_pad, 0.044, 0.135)
	var l_td: Vector3 = (p_lll - p_lul).normalized() if p_lll.distance_squared_to(p_lul) > 1e-5 else Vector3(0.0, -1.0, 0.0)
	var r_td: Vector3 = (p_rll - p_rul).normalized() if p_rll.distance_squared_to(p_rul) > 1e-5 else Vector3(0.0, -1.0, 0.0)
	_leg_flex_l = clampf((1.0 - clampf(-l_td.y, 0.0, 1.0)) / 0.24, 0.0, 1.0)
	_leg_flex_r = clampf((1.0 - clampf(-r_td.y, 0.0, 1.0)) / 0.24, 0.0, 1.0)
	var r_thigh_l: float = r_thigh + 0.045 * _leg_flex_l
	var r_thigh_r: float = r_thigh + 0.045 * _leg_flex_r
	var r_calf_l: float = r_calf + 0.024 * _leg_flex_l
	var r_calf_r: float = r_calf + 0.024 * _leg_flex_r
	var quad_lead_l: Vector3 = Vector3(0.0, 0.012 * _leg_flex_l, signf(l_td.z) * 0.024 * _leg_flex_l)
	var quad_lead_r: Vector3 = Vector3(0.0, 0.012 * _leg_flex_r, signf(r_td.z) * 0.024 * _leg_flex_r)
	var rad_uarm: float = clampf(0.044 + frame_pad * 0.45 + _arm_morph * 0.010, 0.033, 0.078)
	var rad_farm: float = clampf(0.036 + frame_pad * 0.35 + _arm_morph * 0.008, 0.028, 0.064)
	var knee_cap_up: Vector3 = Vector3(0.0, 0.038, -0.016) if _boot_collider_pad > 0.02 else Vector3.ZERO

	var ext_n: int = _ext_world_a.size() if skel.is_inside_tree() else 0
	var is_dat_cols: bool = (contact_solver_mode != ContactSolverMode.LEGACY_POLAR_BARRIER)
	var bridge_n: int = 2 if (ext_n > 0 and not is_dat_cols) else 0
	var total_n: int = 14 + ext_n + bridge_n
	if _col_a.size() != total_n:
		_col_a.resize(total_n)
		_col_b.resize(total_n)
		_col_r.resize(total_n)

	# 14 Morph-Adaptive Body Capsules/Spheres (in Godot skeleton space: -Z is front, +Z is rear)
	_set_col(0, p_hips + Vector3(0.0, -0.02, 0.0), p_hips + Vector3(0.0, -0.02, 0.0), r_pelvis)                 # Pelvis_Core
	_set_col(1, p_hips + Vector3(0.0, 0.02, 0.0), p_spine + Vector3(0.0, 0.02, 0.0), r_waist)                   # Waist_Spine
	_set_col(2, p_spine + Vector3(0.0, 0.04, 0.0), p_uchest, r_chest)                                           # Ribcage_Chest
	_set_col(3, p_uchest + Vector3(0.058, -0.035, -0.065), p_uchest + Vector3(0.058, -0.035, -0.065), r_bust)   # Bust_L
	_set_col(4, p_uchest + Vector3(-0.058, -0.035, -0.065), p_uchest + Vector3(-0.058, -0.035, -0.065), r_bust) # Bust_R
	_set_col(5, p_hips + Vector3(0.0, -0.055, 0.045), p_hips + Vector3(0.0, -0.055, 0.045), r_glutes)           # Glutes_Rear
	_set_col(6, p_lul + quad_lead_l * 0.4, p_lll + quad_lead_l, r_thigh_l)                                      # Thigh_L
	_set_col(7, p_rul + quad_lead_r * 0.4, p_rll + quad_lead_r, r_thigh_r)                                      # Thigh_R
	_set_col(8, p_lll + knee_cap_up + quad_lead_l * 0.5, p_lf, r_calf_l)                                        # Calf_L (+ knee-cop guard)
	_set_col(9, p_rll + knee_cap_up + quad_lead_r * 0.5, p_rf, r_calf_r)                                        # Calf_R (+ knee-cop guard)
	_set_col(10, p_lua, p_lla, rad_uarm)                                                                        # UpperArm_L
	_set_col(11, p_rua, p_rla, rad_uarm)                                                                        # UpperArm_R
	_set_col(12, p_lla, p_lh, rad_farm)                                                                         # Forearm_L
	_set_col(13, p_rla, p_rh, rad_farm)                                                                         # Forearm_R

	if ext_n > 0:
		var inv_skel: Transform3D = skel.global_transform.affine_inverse()
		var sc: Vector3 = skel.global_transform.basis.get_scale()
		var inv_scale: float = 1.0 / maxf(0.01, (sc.x + sc.y + sc.z) / 3.0)
		for ei: int in range(ext_n):
			_set_col(14 + ei, inv_skel * _ext_world_a[ei], inv_skel * _ext_world_b[ei], _ext_world_r[ei] * inv_scale)
		if bridge_n > 0:
			# Phase C2 (Alt M2): Post-IK inner-cleft transverse thigh lap-bridge capsules in skeleton-local space (used only by Legacy W3 chain solver!)
			var p_l1: Vector3 = p_lul.lerp(p_lll, 0.42)
			var p_r1: Vector3 = p_rul.lerp(p_rll, 0.42)
			_set_col(14 + ext_n, p_l1.lerp(p_r1, 0.18) + Vector3(0.0, 0.020, 0.0), p_l1.lerp(p_r1, 0.82) + Vector3(0.0, 0.020, 0.0), 0.082)
			var p_l2: Vector3 = p_lul.lerp(p_lll, 0.78)
			var p_r2: Vector3 = p_rul.lerp(p_rll, 0.78)
			_set_col(14 + ext_n + 1, p_l2.lerp(p_r2, 0.22) + Vector3(0.0, 0.016, 0.0), p_l2.lerp(p_r2, 0.78) + Vector3(0.0, 0.016, 0.0), 0.078)


func _set_solver_space(to_skeleton: Transform3D) -> void:
	_solver_space = to_skeleton
	for lat: ContinuumClothLattice in [_skirt_lattice, _outer_lattice]:
		if lat != null:
			lat.solver_to_vertex = to_skeleton


## When she whirls around herself, the cloth hangs back, and without this she would turn through it. So from MAX_CLOTH_LAG_RAD on
## the space of the solver turns with her, together with all the cloth in it. Afterwards it swings back to the space of the skeleton.
func _get_turned_solver_space(skel: Skeleton3D, dt: float) -> Transform3D:
	if _b_hips < 0:
		return Transform3D.IDENTITY
	var hips: Transform3D = skel.get_bone_global_pose(_b_hips)
	var hips_turn: Basis = hips.basis * skel.get_bone_global_rest(_b_hips).basis.inverse()
	# First swing back, then turn along. One or the other in turns would shake the cloth to and fro when she holds a pose in the middle of a whirl.
	var space: Transform3D = _solver_space
	if not space.is_equal_approx(Transform3D.IDENTITY):
		space = space.interpolate_with(Transform3D.IDENTITY, 1.0 - exp(-8.0 * dt))
	var space_z: Vector3 = space.basis.z
	var ahead: float = wrapf(atan2(hips_turn.z.x, hips_turn.z.z) - atan2(space_z.x, space_z.z), -PI, PI)
	if absf(ahead) > MAX_CLOTH_LAG_RAD and hips_turn.y.y > 0.6: # not while she rolls over
		var turn: Basis = Basis(Vector3.UP, ahead - signf(ahead) * MAX_CLOTH_LAG_RAD)
		return Transform3D(turn, hips.origin - turn * hips.origin) * space
	return Transform3D.IDENTITY if space.is_equal_approx(Transform3D.IDENTITY) else space


## The cloth solver only sees where a leg is, not how it got there. A leg that moves further in one frame than it is thick, such as
## in a sprint at 30 frames per second, would pass through the cloth and stay outside of it. Then the frame is solved in several steps.
func _count_leg_steps(last_a: PackedVector3Array, last_b: PackedVector3Array) -> int:
	if last_a.size() != _col_a.size():
		return 1
	var furthest: float = 0.0
	for ci: int in range(6, 10): # thighs and calves
		furthest = maxf(furthest, maxf(last_a[ci].distance_to(_col_a[ci]), last_b[ci].distance_to(_col_b[ci])))
	return 1 if furthest < FAST_LEG_M else mini(ceili(furthest / LEG_STEP_M), MAX_LEG_STEPS)


func _set_col(idx: int, a: Vector3, b: Vector3, r: float) -> void:
	_col_a[idx] = a
	_col_b[idx] = b
	_col_r[idx] = r


func _resolve_external_colliders_only(pt: Vector3, extra_r: float) -> Vector3:
	var p: Vector3 = pt
	var n_c: int = _col_a.size()
	for ci: int in range(14, n_c):
		var a: Vector3 = _col_a[ci]
		var b: Vector3 = _col_b[ci]
		var rad: float = _col_r[ci] + extra_r
		var ab: Vector3 = b - a
		var ab_len2: float = ab.length_squared()
		var closest: Vector3 = a
		if ab_len2 > 0.000001:
			var t: float = clampf((p - a).dot(ab) / ab_len2, 0.0, 1.0)
			closest = a + ab * t
		var diff: Vector3 = p - closest
		var d2: float = diff.length_squared()
		if d2 < rad * rad:
			var d: float = sqrt(maxf(d2, 1e-10))
			var nrm: Vector3 = (diff / d) if d > 0.0001 else Vector3(0.0, 1.0, 0.0)
			p = closest + nrm * rad
	return p


func _resolve_body_collisions_calibrated(
	pt: Vector3,
	extra_r: float,
	is_cape: bool,
	node_k: int,
	bind_caps: PackedFloat32Array
) -> Vector3:
	var p: Vector3 = pt
	var n_c: int = _col_a.size()
	var has_caps: bool = (not is_cape) and (bind_caps.size() >= (node_k + 1) * 14)
	var morph_exp: float = maxf(0.0, _fat_mass * 0.022 + _hip_morph * 0.018 + _glute_morph * 0.018 + _thigh_morph * 0.016)
	var is_short_mounted_verlet: bool = (not is_cape) and n_c > 14 and _is_skirt_on_bones_in_saddle()
	for ci: int in range(n_c):
		if is_short_mounted_verlet and ci >= 14:
			continue
		var a: Vector3 = _col_a[ci]
		var b: Vector3 = _col_b[ci]
		var rad: float = _col_r[ci] + extra_r
		# For Skirt chains: cap human body collider radius (0..13) at neutral bind clearance ONLY when standing unflexed;
		# keep full un-capped Thigh/Calf radii (6..9) whenever legs stride/jump/roll OR when mounted (n_c > 14)!
		var leg_flex_active: bool = ((ci == 6 or ci == 8) and _leg_flex_l > 0.06) or ((ci == 7 or ci == 9) and _leg_flex_r > 0.06)
		if is_cape and ci >= 10 and ci < 14:
			rad += 0.032
		elif has_caps and ci < 14 and not ((n_c > 14 or leg_flex_active) and ci >= 6 and ci <= 9):
			rad = minf(rad, bind_caps[node_k * 14 + ci] + morph_exp)
		elif (not is_cape) and (n_c > 14 or leg_flex_active) and (ci == 6 or ci == 7):
			rad += (0.032 if is_short_mounted_verlet else 0.018)
		var ab: Vector3 = b - a
		var ab_len2: float = ab.length_squared()
		var closest: Vector3 = a
		if ab_len2 > 0.000001:
			var t: float = clampf((p - a).dot(ab) / ab_len2, 0.0, 1.0)
			closest = a + ab * t
		var diff: Vector3 = p - closest
		var d2: float = diff.length_squared()
		if d2 < rad * rad:
			var d: float = sqrt(maxf(d2, 1e-10))
			var nrm: Vector3 = (diff / d) if d > 0.0001 else Vector3(0.0, 0.0, 1.0)
			if (not is_cape) and n_c > 14 and (ci == 6 or ci == 7):
				nrm.y = maxf(nrm.y, 0.42 if is_short_mounted_verlet else 0.35)
				nrm = nrm.normalized()
			p = closest + nrm * rad
	return p


func _solve_skirt_hoop_memory(skel: Skeleton3D, hoop_mem: float) -> void:
	var n_sk: int = _active_skirt_indices.size()
	var center_xz: Vector2 = Vector2.ZERO
	if _b_hips >= 0:
		var ho: Vector3 = skel.get_bone_global_pose(_b_hips).origin
		center_xz = Vector2(ho.x, ho.z)

	# Maintain minimum crinoline dome radius (anchored to each bone's sculpted rest-pose radius, NOT outer mesh AABB!)
	for k: int in range(1, 5):
		for si: int in range(n_sk):
			var ch: Dictionary = _active_chains[_active_skirt_indices[si]]
			var cur: Array[Vector3] = ch["cur_pts"] as Array[Vector3]
			var lrp: PackedVector3Array = ch["local_rest_pts"] as PackedVector3Array
			if k >= cur.size() or k >= lrp.size():
				continue
			var p_idx: int = int(ch["parent"])
			var p_xform: Transform3D = skel.get_bone_global_pose(p_idx) if p_idx >= 0 else Transform3D.IDENTITY
			var rest_wp: Vector3 = p_xform * lrp[k]
			var rest_r: float = (Vector2(rest_wp.x, rest_wp.z) - center_xz).length()
			if rest_r > 0.04:
				var rel: Vector2 = Vector2(cur[k].x, cur[k].z) - center_xz
				var r_cur: float = rel.length()
				var min_hoop_r: float = rest_r * (0.84 + 0.16 * hoop_mem)
				if r_cur < min_hoop_r and r_cur > 0.001:
					var new_rel: Vector2 = rel * (lerpf(r_cur, min_hoop_r, hoop_mem * 0.65) / r_cur)
					cur[k] = Vector3(center_xz.x + new_rel.x, cur[k].y, center_xz.y + new_rel.y)

		# Azimuthal neighbor strut constraint (keeps brocade bell evenly distributed around 360 deg)
		for si: int in range(n_sk):
			var ch_a: Dictionary = _active_chains[_active_skirt_indices[si]]
			var ch_b: Dictionary = _active_chains[_active_skirt_indices[(si + 1) % n_sk]]
			var cur_a: Array[Vector3] = ch_a["cur_pts"] as Array[Vector3]
			var cur_b: Array[Vector3] = ch_b["cur_pts"] as Array[Vector3]
			if k >= cur_a.size() or k >= cur_b.size():
				continue
			var lrp_a: PackedVector3Array = ch_a["local_rest_pts"] as PackedVector3Array
			var lrp_b: PackedVector3Array = ch_b["local_rest_pts"] as PackedVector3Array
			var rest_chord: float = Vector2(lrp_a[k].x - lrp_b[k].x, lrp_a[k].z - lrp_b[k].z).length()
			var diff_xz: Vector2 = Vector2(cur_b[k].x - cur_a[k].x, cur_b[k].z - cur_a[k].z)
			var dist_xz: float = diff_xz.length()
			if dist_xz > 0.001 and rest_chord > 0.01:
				var min_chord: float = rest_chord * (0.82 + 0.16 * hoop_mem)
				if dist_xz < min_chord:
					var push: Vector2 = (diff_xz / dist_xz) * ((min_chord - dist_xz) * 0.5 * hoop_mem)
					cur_a[k] = Vector3(cur_a[k].x - push.x, cur_a[k].y, cur_a[k].z - push.y)
					cur_b[k] = Vector3(cur_b[k].x + push.x, cur_b[k].y, cur_b[k].z + push.y)


func _solve_cape_vs_skirt_compliance(skel: Skeleton3D, skirt_p: Dictionary, cape_p: Dictionary) -> void:
	var c_skirt: float = clampf(float(skirt_p["compliance"]), 0.0, 1.0)
	var c_cape: float = clampf(float(cape_p["compliance"]), 0.0, 1.0)
	var w_cape: float = c_cape / maxf(0.001, c_skirt + c_cape)
	var w_skirt: float = 1.0 - w_cape

	var margin: float = float(skirt_p["shell_thickness_m"]) + float(cape_p["shell_thickness_m"]) + 0.008
	var hips_o: Vector3 = skel.get_bone_global_pose(_b_hips).origin if _b_hips >= 0 else Vector3(0.0, 0.90, 0.0)
	var waist_y: float = hips_o.y + 0.035
	var center_xz: Vector2 = Vector2(hips_o.x, hips_o.z)

	for ci_idx: int in _active_cape_indices:
		var ch_c: Dictionary = _active_chains[ci_idx]
		var cur_c: Array[Vector3] = ch_c["cur_pts"] as Array[Vector3]
		var seg_c: PackedFloat32Array = ch_c["seg_lens"] as PackedFloat32Array
		var n_c: int = cur_c.size()

		for k: int in range(1, n_c):
			var pt: Vector3 = cur_c[k]
			# Strict waist-plane gate: 0.0 skirt repulsion above waist_y + 0.015 (upper back drapes naturally!)
			if pt.y > waist_y + 0.015:
				continue

			var rel_c: Vector2 = Vector2(pt.x, pt.z) - center_xz
			var r_cape: float = rel_c.length()
			var dir_xz: Vector2 = (rel_c / r_cape) if r_cape > 0.001 else Vector2(0.0, 1.0)

			var t_drop: float = clampf((waist_y - pt.y) / 0.78, 0.0, 1.0)
			var drop_u: float = clampf((waist_y + 0.015 - pt.y) / 0.16, 0.0, 1.0)
			var drop_ramp: float = drop_u * drop_u * (3.0 - 2.0 * drop_u)
			var is_lat_c: bool = (String(ch_c["name"]) != "Cape_C")

			var best_sk_idx: int = -1
			var best_sk_k: int = 1
			var best_score: float = 999.0
			var env_r: float = 0.0

			for si_idx: int in _active_skirt_indices:
				var ch_s: Dictionary = _active_chains[si_idx]
				var cur_s: Array[Vector3] = ch_s["cur_pts"] as Array[Vector3]
				for sk_k: int in range(1, cur_s.size()):
					var spt: Vector3 = cur_s[sk_k]
					var dy: float = absf(spt.y - pt.y)
					if dy > 0.17:
						continue
					var s_rel: Vector2 = Vector2(spt.x, spt.z) - center_xz
					var sr: float = s_rel.length()
					if s_rel.y > 0.0:
						env_r = maxf(env_r, sr)
					var s_dir: Vector2 = (s_rel / sr) if sr > 0.001 else Vector2(0.0, 1.0)
					var ang_diff: float = acos(clampf(dir_xz.dot(s_dir), -1.0, 1.0))
					var score: float = dy * 2.5 + ang_diff * 0.35
					if score < best_score:
						best_score = score
						best_sk_idx = si_idx
						best_sk_k = sk_k

			if best_sk_idx < 0 or env_r <= 0.04:
				continue

			# Smoothly ramp cupola from waist into true outer skirt mesh shell + Gaussian rear-center bustle bump
			var rear_center_w: float = clampf((dir_xz.y - 0.15) / 0.85, 0.0, 1.0)
			var r_target: float = _sample_skirt_cupola_target_r(t_drop, drop_ramp, env_r, rear_center_w, margin, is_lat_c)
			if r_cape < r_target:
				var delta: float = r_target - r_cape
				var push_cape: float = w_cape * delta
				var push_skirt: float = w_skirt * delta

				# Push skirt inward (clamped strictly outside body/bloomer inner floor!)
				var ch_s_hit: Dictionary = _active_chains[best_sk_idx]
				var cur_s_hit: Array[Vector3] = ch_s_hit["cur_pts"] as Array[Vector3]
				if push_skirt > 0.0001:
					var spt_h: Vector3 = cur_s_hit[best_sk_k]
					var s_rel_h: Vector2 = Vector2(spt_h.x, spt_h.z) - center_xz
					var sr_h: float = s_rel_h.length()
					var inner_floor: float = 0.148 + _fat_mass * 0.028 + _hip_morph * 0.024 + (0.022 if _has_under_bloomers else 0.0)
					var allowed_in: float = maxf(0.0, sr_h - inner_floor)
					var actual_in: float = minf(push_skirt, allowed_in)
					var remainder: float = push_skirt - actual_in
					push_cape += remainder
					if actual_in > 0.0001 and sr_h > 0.001:
						var s_in_dir: Vector2 = s_rel_h / sr_h
						cur_s_hit[best_sk_k] = Vector3(spt_h.x - s_in_dir.x * actual_in, spt_h.y, spt_h.z - s_in_dir.y * actual_in)

				# Push cape strictly outward/rearward with inelastic XPBD velocity projection!
				var target_xz: Vector2 = Vector2(pt.x + dir_xz.x * push_cape, pt.z + dir_xz.y * push_cape)
				var par_c: Vector3 = cur_c[k - 1]
				var seg_len: float = seg_c[k - 1]
				var dxz: Vector2 = target_xz - Vector2(par_c.x, par_c.z)
				var dxz_len: float = dxz.length()
				var new_cp: Vector3 = cur_c[k]
				if dxz_len < seg_len * 0.995:
					var dy_down: float = sqrt(maxf(0.0, seg_len * seg_len - dxz_len * dxz_len))
					new_cp = Vector3(target_xz.x, par_c.y - dy_down, target_xz.y)
				else:
					var pushed_p: Vector3 = Vector3(target_xz.x, pt.y, target_xz.y)
					var d_c: Vector3 = pushed_p - par_c
					var l_c: float = d_c.length()
					if l_c > 0.0001:
						new_cp = par_c + (d_c / l_c) * seg_len
				var prev_c: Array[Vector3] = ch_c["prev_pts"] as Array[Vector3]
				_apply_inelastic_projection(cur_c, prev_c, k, new_cp)


func _apply_chain_to_skeleton(skel: Skeleton3D, ch: Dictionary) -> void:
	var bones: PackedInt32Array = ch["bones"] as PackedInt32Array
	var bone_parents: PackedInt32Array = ch["bone_parents"] as PackedInt32Array
	var bone_rest_bases: Array[Basis] = ch["bone_rest_bases"] as Array[Basis]
	var child_rest_dirs: PackedVector3Array = ch["child_rest_dirs"] as PackedVector3Array
	var cur: Array[Vector3] = ch["cur_pts"] as Array[Vector3]
	var lrp: PackedVector3Array = ch["local_rest_pts"] as PackedVector3Array
	var p_idx: int = int(ch["parent"])
	var p_xform: Transform3D = skel.get_bone_global_pose(p_idx) if p_idx >= 0 else Transform3D.IDENTITY
	var max_deg: float = 0.0

	for i: int in range(bones.size()):
		var bi: int = bones[i]
		if i + 1 >= cur.size():
			break
		var cur_dir_skel: Vector3 = (cur[i + 1] - cur[i]).normalized()
		if cur_dir_skel.length_squared() < 0.0001:
			continue

		var rest_dir_skel: Vector3 = ((p_xform * lrp[i + 1]) - (p_xform * lrp[i])).normalized()
		if rest_dir_skel.length_squared() > 0.0001:
			var ang_deg: float = rad_to_deg(acos(clampf(cur_dir_skel.dot(rest_dir_skel), -1.0, 1.0)))
			max_deg = maxf(max_deg, ang_deg)

		var b_parent: int = bone_parents[i]
		var bp_basis: Basis = skel.get_bone_global_pose(b_parent).basis if b_parent >= 0 else Basis.IDENTITY
		var rest_global_basis: Basis = bp_basis * bone_rest_bases[i]
		var rest_bone_dir_skel: Vector3 = (rest_global_basis * child_rest_dirs[i]).normalized()
		var delta_q_skel: Quaternion = Quaternion(rest_bone_dir_skel, cur_dir_skel)
		var target_global_basis: Basis = (Basis(delta_q_skel) * rest_global_basis).orthonormalized()
		var local_basis: Basis = (bp_basis.inverse() * target_global_basis).orthonormalized()
		skel.set_bone_pose_rotation(bi, local_basis.get_rotation_quaternion())

	ch["max_angle_deg"] = max_deg


func _draw_debug_wireframes(skel: Skeleton3D, skirt_p: Dictionary, cape_p: Dictionary) -> void:
	if _debug_imm == null:
		return
	_debug_imm.clear_surfaces()
	_debug_imm.surface_begin(Mesh.PRIMITIVE_LINES)

	# 1. Cyan: 14 morph-adaptive body colliders
	var col_body: Color = Color(0.20, 0.92, 0.98, 0.85)
	for ci: int in range(_col_a.size()):
		var a: Vector3 = _col_a[ci]
		var b: Vector3 = _col_b[ci]
		var r: float = _col_r[ci]
		_add_debug_circle(a, r, col_body, 14)
		if a.distance_squared_to(b) > 0.0004:
			_add_debug_circle(b, r, col_body, 14)
			_add_debug_line(a + Vector3(r, 0, 0), b + Vector3(r, 0, 0), col_body)
			_add_debug_line(a - Vector3(r, 0, 0), b - Vector3(r, 0, 0), col_body)
			_add_debug_line(a + Vector3(0, 0, r), b + Vector3(0, 0, r), col_body)
			_add_debug_line(a - Vector3(0, 0, r), b - Vector3(0, 0, r), col_body)

	# 2. Gold: Live 8-azimuth Skirt Crinoline Dome
	var col_skirt: Color = Color(0.98, 0.82, 0.28, 0.92)
	var n_sk: int = _active_skirt_indices.size()
	if n_sk >= 2:
		for si: int in range(n_sk):
			var cur_a: Array[Vector3] = _active_chains[_active_skirt_indices[si]]["cur_pts"] as Array[Vector3]
			var cur_b: Array[Vector3] = _active_chains[_active_skirt_indices[(si + 1) % n_sk]]["cur_pts"] as Array[Vector3]
			for k: int in range(cur_a.size() - 1):
				_add_debug_line(cur_a[k], cur_a[k + 1], col_skirt)
			for k: int in range(1, mini(cur_a.size(), cur_b.size())):
				_add_debug_line(cur_a[k], cur_b[k], col_skirt)

	# 3. Rose-Pink: Live Dorsal Cape chains + clearance spheres
	var col_cape: Color = Color(1.0, 0.48, 0.74, 0.95)
	var c_rad: float = float(cape_p["shell_thickness_m"]) + 0.016
	for ci_idx: int in _active_cape_indices:
		var cur_c: Array[Vector3] = _active_chains[ci_idx]["cur_pts"] as Array[Vector3]
		for k: int in range(cur_c.size() - 1):
			_add_debug_line(cur_c[k], cur_c[k + 1], col_cape)
			_add_debug_circle(cur_c[k + 1], c_rad, col_cape, 10)

	_debug_imm.surface_end()
	if _debug_mesh_inst != null and skel != null:
		_debug_mesh_inst.global_transform = skel.global_transform


func _add_debug_line(a: Vector3, b: Vector3, col: Color) -> void:
	_debug_imm.surface_set_color(col)
	_debug_imm.surface_add_vertex(a)
	_debug_imm.surface_set_color(col)
	_debug_imm.surface_add_vertex(b)


func _add_debug_circle(center: Vector3, radius: float, col: Color, segs: int = 12) -> void:
	var step: float = TAU / float(segs)
	for i: int in range(segs):
		var a0: float = float(i) * step
		var a1: float = float(i + 1) * step
		var p0: Vector3 = center + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1: Vector3 = center + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		_add_debug_line(p0, p1, col)


func get_physics_telemetry() -> Dictionary:
	var skel: Skeleton3D = get_skeleton()
	var skirt_deg_sum: float = 0.0
	var skirt_cnt: int = 0
	var cape_deg_sum: float = 0.0
	var cape_cnt: int = 0
	var body_pens: int = 0
	var cape_skirt_pens: int = 0

	if skel != null:
		if _equil_skipped_on_gpu:
			_update_14_body_colliders(skel)
			if _cached_skirt_p.is_empty() or _cached_cape_p.is_empty():
				_refresh_cached_material_params()
			_compute_static_equilibrium_poses(skel, _cached_skirt_p, _cached_cape_p)
			for ch_eq: Dictionary in _active_chains:
				var eq_t: Array[Vector3] = ch_eq["equil_pts"] as Array[Vector3]
				var cur_t: Array[Vector3] = ch_eq["cur_pts"] as Array[Vector3]
				for kt: int in range(eq_t.size()):
					cur_t[kt] = eq_t[kt]
			_equil_skipped_on_gpu = false
		for ch: Dictionary in _active_chains:
			var cur: Array[Vector3] = ch["cur_pts"] as Array[Vector3]
			var b_ids: PackedInt32Array = ch["bones"] as PackedInt32Array
			var is_cape: bool = bool(ch["is_cape"])
			if cur.size() >= 2 and b_ids.size() >= 2:
				var root_b: int = b_ids[0]
				var par_b: int = skel.get_bone_parent(root_b)
				var par_g: Transform3D = skel.get_bone_global_pose(par_b) if par_b >= 0 else Transform3D.IDENTITY
				var rest_dir: Vector3 = (par_g.basis * (ch["rest_dirs_local"] as PackedVector3Array)[0]).normalized()
				var live_dir: Vector3 = (cur[cur.size() - 1] - cur[0]).normalized()
				var deg: float = rad_to_deg(acos(clampf(rest_dir.dot(live_dir), -1.0, 1.0)))
				if is_cape:
					cape_deg_sum += deg
					cape_cnt += 1
				else:
					skirt_deg_sum += deg
					skirt_cnt += 1
			for k: int in range(1, cur.size()):
				var p: Vector3 = cur[k]
				var is_c_t: bool = bool(ch["is_cape"])
				var bcaps_t: PackedFloat32Array = ch["bind_col_caps"] as PackedFloat32Array
				var n_ct: int = _col_a.size()
				var has_ct: bool = (not is_c_t) and (bcaps_t.size() >= (k + 1) * 14)
				for ci: int in range(n_ct):
					var a: Vector3 = _col_a[ci]
					var b: Vector3 = _col_b[ci]
					var rad: float = minf(_col_r[ci], bcaps_t[k * 14 + ci]) if (has_ct and ci < 14 and not (n_ct > 14 and ci >= 6 and ci <= 9)) else _col_r[ci]
					var ab: Vector3 = b - a
					var ab_len2: float = ab.length_squared()
					var closest: Vector3 = a
					if ab_len2 > 0.000001:
						closest = a + ab * clampf((p - a).dot(ab) / ab_len2, 0.0, 1.0)
					if p.distance_to(closest) < rad - 0.003:
						body_pens += 1
						break

		# Check dorsal cape nodes against skirt cupola radius in XZ plane
		if not _active_skirt_indices.is_empty() and not _active_cape_indices.is_empty():
			var hips_p: Vector3 = skel.get_bone_global_pose(_b_hips).origin if _b_hips >= 0 else Vector3(0.0, 0.90, 0.0)
			for ci_idx: int in _active_cape_indices:
				var c_pts: Array[Vector3] = _active_chains[ci_idx]["cur_pts"] as Array[Vector3]
				for k: int in range(1, c_pts.size()):
					var cp: Vector3 = c_pts[k]
					if cp.z <= hips_p.z + 0.01 or cp.y > hips_p.y + 0.05:
						continue
					var c_horiz: Vector2 = Vector2(cp.x - hips_p.x, cp.z - hips_p.z)
					var c_r: float = c_horiz.length()
					# Find max skirt radius at similar height
					var max_sk_r: float = 0.0
					for si_idx: int in _active_skirt_indices:
						var s_pts: Array[Vector3] = _active_chains[si_idx]["cur_pts"] as Array[Vector3]
						for sk_k: int in range(1, s_pts.size()):
							var sp: Vector3 = s_pts[sk_k]
							if sp.z > hips_p.z and absf(sp.y - cp.y) < 0.14:
								var sr: float = Vector2(sp.x - hips_p.x, sp.z - hips_p.z).length()
								max_sk_r = maxf(max_sk_r, sr)
					if max_sk_r > 0.05 and c_r < max_sk_r - 0.012:
						cape_skirt_pens += 1

	var mean_sk: float = skirt_deg_sum / float(maxi(skirt_cnt, 1))
	var mean_cp: float = cape_deg_sum / float(maxi(cape_cnt, 1))
	var lod_mode: String = "LOD0_XPBD_GPU" if _lattice_blend > 0.25 else "LOD1_W3_CHAIN"
	if _lattice_blend > 0.001 and skel != null:
		if _skirt_lattice != null and _skirt_lattice.is_initialized:
			mean_sk = lerpf(mean_sk, _skirt_lattice.get_max_swing_deg(skel), _lattice_blend)
		if _outer_lattice != null and _outer_lattice.is_initialized:
			mean_cp = lerpf(mean_cp, _outer_lattice.get_max_swing_deg(skel), _lattice_blend)

	return {
		"mean_skirt_swing_deg": mean_sk,
		"mean_cape_swing_deg": mean_cp,
		"body_penetrations": body_pens,
		"cape_skirt_penetrations": cape_skirt_pens,
		"collider_count": _col_a.size(),
		"lod_mode": lod_mode,
		"lattice_blend": _lattice_blend,
	}
