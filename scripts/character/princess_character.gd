class_name PrincessCharacter
extends Node3D

const BASE_PRINCESS_GLB: String = "res://assets/characters/princess_base/base_princess.glb"
const MASK_DIR: String = "res://assets/characters/princess_base/masks"
const UBER_SHADER_PATH: String = "res://shaders/anime_toon_uber.gdshader"
const OUTLINE_SHADER_PATH: String = "res://shaders/anime_toon_outline.gdshader"
const IRIS_SHADER_PATH: String = "res://shaders/anime_eye_iris.gdshader"
const SCLERA_SHADER_PATH: String = "res://shaders/anime_eye_sclera.gdshader"
const EYELASH_SHADER_PATH: String = "res://shaders/anime_eyelash.gdshader"
const BROW_STENCIL_SHADER_PATH: String = "res://shaders/anime_eye_brow_stencil.gdshader"
const CLOTH_TRANSLUCENT_SHADER_PATH: String = "res://shaders/anime_cloth_translucent.gdshader"
const COUTURE_TEX_DIR: String = "res://assets/characters/garments/textures"
const SOCKET_TRANSFORMS_JSON: String = "res://assets/characters/princess_base/socket_transforms.json"
const QuiverOnHip = preload("res://scripts/character/quiver_on_hip.gd")
const LegwearFoot = preload("res://scripts/character/legwear_foot.gd")
const MidUnderCoat = preload("res://scripts/character/mid_under_coat.gd")
const FlounceUnderMid = preload("res://scripts/character/flounce_under_mid.gd")
const GarmentBodyFit = preload("res://scripts/character/garment_body_fit.gd")

const CLOTH_SKIRT_CHAINS: PackedStringArray = [
	"Skirt_F_L", "Skirt_F_R", "Skirt_FL", "Skirt_FR",
	"Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R",
]
const CLOTH_CAPE_CHAINS: PackedStringArray = ["Cape_L", "Cape_C", "Cape_R"]
const CLOTH_CHAIN_PRIORITY: PackedStringArray = [
	"Cape_C", "Cape_L", "Cape_R",
	"Skirt_F_L", "Skirt_F_R", "Skirt_B_L", "Skirt_B_R",
	"Skirt_FL", "Skirt_FR", "Skirt_BL", "Skirt_BR",
]
const MAX_ACTIVE_SPRING_BONES: int = 28
const MAX_ACTIVE_CLOTH_CHAINS: int = 11

enum PoseMode {
	POSE_A_POSE = 0,
	POSE_ROYAL_IDLE = 1,
}

signal appearance_applied(profile: PrincessProfile)
signal hair_equipped(scalp_id: StringName, bangs_id: StringName, back_id: StringName)

@export var idle_motion_enabled: bool = true
@export var pose_mode: PoseMode = PoseMode.POSE_A_POSE
@export var cloth_physics_config: ClothMaterialPhysicsConfig = null
@export var hair_physics_config: HairPhysicsConfig = null
@export var debug_draw_collision_shells: bool = false:
	set(v):
		debug_draw_collision_shells = v
		if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
			_layered_cloth_mod.debug_draw_collision_shells = v

var appearance: PrincessAppearance = null
var aero: AerodynamicPhysicsController = null
var current_profile: PrincessProfile = null

var _rig_root: Node3D = null
var _skeleton: Skeleton3D = null
var _head_attach: BoneAttachment3D = null
var _neck_attach: BoneAttachment3D = null
var _chest_attach: BoneAttachment3D = null
var _hips_attach: BoneAttachment3D = null
var _l_thigh_attach: BoneAttachment3D = null
var _r_thigh_attach: BoneAttachment3D = null
var _l_wrist_attach: BoneAttachment3D = null
var _r_wrist_attach: BoneAttachment3D = null
var _l_hand_attach: BoneAttachment3D = null
var _r_hand_attach: BoneAttachment3D = null
var _l_ring_attach: BoneAttachment3D = null
var _r_ring_attach: BoneAttachment3D = null

# V10 Royal Wooden Training Armory Socket State
const TRAINING_WEAPON_PATHS: Dictionary = {
	"wooden_sword": "res://data/weapons/wooden_sword.tres",
	"wooden_lance": "res://data/weapons/wooden_lance.tres",
	"wooden_bow": "res://data/weapons/wooden_bow.tres",
}
var _equipped_weapon_id: StringName = &"unarmed"
var _equipped_weapon_data: WeaponData = null
var _equipped_weapon_node: Node3D = null
var _equipped_weapon_skel: Skeleton3D = null
var _equipped_quiver_node: Node3D = null
var _nocked_arrow_node: Node3D = null
var _weapon_mats: Array[ShaderMaterial] = []
var _weapon_spring_sims: Array[SpringBoneSimulator3D] = []
var _hair_root: Node3D = null
var _scalp_slot: Node3D = null
var _bangs_slot: Node3D = null
var _back_slot: Node3D = null
var _active_guard_sets: Array[Dictionary] = []

var _cloth_cage_sim: SpringBoneSimulator3D = null
var _layered_cloth_mod: LayeredClothPhysicsModifier3D = null
var _sculpt_dragging: bool = false
var _anim_controller: PrincessAnimationController = null
var _hair_physics_modifiers: Array[AnimeHairPhysicsModifier3D] = []
var _wardrobe_skinned_nodes: Dictionary = {} # slot_key -> Array[MeshInstance3D]
var _wardrobe_socket_nodes: Dictionary = {} # slot_key -> Array[Node3D]
var _wardrobe_slot_mats: Dictionary = {} # slot_key -> Array[ShaderMaterial]
var _wardrobe_spring_simulators: Array[SpringBoneSimulator3D] = []
var _equipped_wardrobe_ids: Dictionary = {} # slot_key -> StringName
var _equipped_wardrobe_fabrics: Dictionary = {} # slot_key -> int
var _socket_transforms_cache: Dictionary = {}
var _socket_transforms_loaded: bool = false
var _active_hat_compress: float = 0.0
var _active_hat_brim_y: float = 0.065
var _wide_gown_poise_override: bool = false
var _mannequin_peek_enabled: bool = false
var _legwear_is_covered: bool = false
var _base_lingerie_preview_enabled: bool = false
var _wardrobe_covers_feet: bool = false # a worn garment stands in for the skin of the shins and feet (zone 7)
var _sculpt_hl_bounds: Vector4 = Vector4.ZERO
var _sculpt_hl_z_mode: float = 0.0
var _sculpt_hl_color: Color = Color(0.32, 0.92, 0.68, 0.0)

var living_face: PrincessLivingFace = null
var _face_mats: Array[ShaderMaterial] = []
var _outline_face_mats: Array[ShaderMaterial] = []
var _body_mats: Array[ShaderMaterial] = []
var _outline_body_mats: Array[ShaderMaterial] = []
var _iris_mats: Array[ShaderMaterial] = []
var _eyelash_mats: Array[ShaderMaterial] = []
var _stencil_brow_mats: Array[ShaderMaterial] = []
var _hair_mats: Array[ShaderMaterial] = []
var _hair_outline_mats: Array[ShaderMaterial] = []
var _hair_accessory_mats: Array[ShaderMaterial] = []
var _spring_simulators: Array[SpringBoneSimulator3D] = []
var _active_spring_bones: int = 0

var _equipped_scalp_id: StringName = &""
var _equipped_bangs_id: StringName = &""
var _equipped_back_id: StringName = &""

var _idle_time: float = 0.0
var _wind_impulse: Vector3 = Vector3.ZERO
var _last_yaw: float = 0.0
var _last_light_forward_ws: Vector3 = Vector3(-0.491, -0.375, -0.786).normalized()
var _is_initialized: bool = false

var _atmo_rim_intensity: float = 0.28
var _atmo_rim_color: Color = Color(1.0, 0.93, 0.82, 1.0)
var _atmo_shadow_depth: float = 1.0
var _atmo_shadow_color: Color = Color(0.90, 0.74, 0.70, 1.0)
var _atmo_hair_shadow_color: Color = Color(0.76, 0.64, 0.72, 1.0)
var _atmo_dapple_intensity: float = 0.0
var _atmo_dapple_offset: float = 0.0
var _atmo_theatrical_twilight: bool = false
var _atmo_hemi_sky: Color = Color(0.82, 0.90, 1.0, 1.0)
var _atmo_hemi_ground: Color = Color(0.42, 0.36, 0.62, 1.0)

# V5 Mounted 3-Layer Collision Envelope State (Cloth Physics + Hair Guards + GPU Garment Envelope)
var _mounted_env_active: bool = false
var _mounted_env_a: PackedVector3Array = PackedVector3Array()
var _mounted_env_b: PackedVector3Array = PackedVector3Array()
var _mounted_env_r: PackedFloat32Array = PackedFloat32Array()
var _mounted_hair_guards: Dictionary = {} # sim_instance_id -> Array[SpringBoneCollisionCapsule3D]
var _dress_under_long_coat: bool = false

static var _shared_mask_cache: Dictionary = {}


var _is_reparenting_live: bool = false


func set_live_reparenting(active: bool) -> void:
	_is_reparenting_live = active
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
		_layered_cloth_mod.preserve_gpu_on_reparent = active


func _ready() -> void:
	ensure_initialized()


func _exit_tree() -> void:
	if _is_reparenting_live:
		return
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("unregister_spring_simulator"):
		for sim: SpringBoneSimulator3D in _spring_simulators:
			if is_instance_valid(sim):
				gm.call("unregister_spring_simulator", sim)
		for sim2: SpringBoneSimulator3D in _wardrobe_spring_simulators:
			if is_instance_valid(sim2):
				gm.call("unregister_spring_simulator", sim2)
		for sim_w: SpringBoneSimulator3D in _weapon_spring_sims:
			if is_instance_valid(sim_w):
				gm.call("unregister_spring_simulator", sim_w)
		if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
			gm.call("unregister_spring_simulator", _layered_cloth_mod)
		if _cloth_cage_sim != null and is_instance_valid(_cloth_cage_sim):
			gm.call("unregister_spring_simulator", _cloth_cage_sim)


func ensure_initialized() -> void:
	if _is_initialized:
		return
	_is_initialized = true
	_last_yaw = global_rotation.y
	_build_base_rig()


func _process(delta: float) -> void:
	if not _is_initialized or _rig_root == null:
		return

	_sync_face_sdf_basis()
	_sync_spring_guard_capsules()

	if _skeleton != null:
		_apply_pose_and_idle(delta)

	if aero != null:
		aero.step_aerodynamics(delta)

	_last_yaw = global_rotation.y
	_wind_impulse = _wind_impulse.lerp(Vector3.ZERO, minf(1.0, delta * 3.8))


func set_pose_mode(mode: PoseMode) -> void:
	pose_mode = mode
	if _skeleton != null:
		_apply_pose_and_idle(0.0)


func get_pose_mode() -> PoseMode:
	return pose_mode


func set_wide_gown_poise_override(enabled: bool) -> void:
	_wide_gown_poise_override = enabled
	if _skeleton != null:
		_apply_pose_and_idle(0.0)


func set_mannequin_peek(enabled: bool) -> void:
	if _mannequin_peek_enabled == enabled:
		return
	_mannequin_peek_enabled = enabled
	_sync_skinned_garment_visibility()
	if current_profile != null:
		_apply_wardrobe_tucks_and_zones(current_profile)


func is_mannequin_peek_enabled() -> bool:
	return _mannequin_peek_enabled


func set_base_lingerie_preview(enabled: bool) -> void:
	if _base_lingerie_preview_enabled == enabled:
		return
	_base_lingerie_preview_enabled = enabled
	_sync_skinned_garment_visibility()
	if current_profile != null:
		_apply_wardrobe_tucks_and_zones(current_profile)


func is_base_lingerie_preview_enabled() -> bool:
	return _base_lingerie_preview_enabled


func _is_skinned_slot_visible(slot_key: String) -> bool:
	if _mannequin_peek_enabled:
		return false
	if _base_lingerie_preview_enabled:
		if slot_key == "INNER_TOP" or slot_key == "MID_TOP" or slot_key == "BOTTOM" or slot_key == "OUTER_COAT":
			return false
		return true
	return not (slot_key == "LEGWEAR" and _legwear_is_covered)


func _sync_skinned_garment_visibility() -> void:
	for sk: Variant in _wardrobe_skinned_nodes.keys():
		var sk_s: String = String(sk)
		var vis: bool = _is_skinned_slot_visible(sk_s)
		var arr: Array = _wardrobe_skinned_nodes[sk] as Array
		for n: Variant in arr:
			if n is MeshInstance3D and is_instance_valid(n):
				(n as MeshInstance3D).visible = vis


func set_sculpt_zone_highlight(bounds: Vector4, z_mode: float, color: Color) -> void:
	_sculpt_hl_bounds = bounds
	_sculpt_hl_z_mode = z_mode
	_sculpt_hl_color = color
	for bm: ShaderMaterial in _body_mats:
		if bm != null:
			bm.set_shader_parameter("sculpt_zone_bounds", _sculpt_hl_bounds)
			bm.set_shader_parameter("sculpt_zone_z_mode", _sculpt_hl_z_mode)
			bm.set_shader_parameter("sculpt_zone_color", _sculpt_hl_color)
	for sk: Variant in _wardrobe_skinned_nodes.keys():
		if not _wardrobe_slot_mats.has(sk):
			continue
		var mats: Array = _wardrobe_slot_mats[sk] as Array
		for m_v: Variant in mats:
			if m_v is ShaderMaterial:
				var sm: ShaderMaterial = m_v as ShaderMaterial
				if sm.shader != null and sm.shader.resource_path == UBER_SHADER_PATH:
					sm.set_shader_parameter("sculpt_zone_bounds", _sculpt_hl_bounds)
					sm.set_shader_parameter("sculpt_zone_z_mode", _sculpt_hl_z_mode)
					sm.set_shader_parameter("sculpt_zone_color", _sculpt_hl_color)


func clear_sculpt_zone_highlight() -> void:
	set_sculpt_zone_highlight(Vector4.ZERO, 0.0, Color(0.32, 0.92, 0.68, 0.0))


func _has_wide_ballgown_equipped() -> bool:
	if _wide_gown_poise_override:
		return true
	var bot_id: StringName = _equipped_wardrobe_ids.get("BOTTOM", &"") as StringName
	if bot_id.is_empty() or bot_id == &"none":
		return false
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb != null:
		var gdata: GarmentData = wdb.call("get_garment", bot_id) as GarmentData
		if gdata != null and not gdata.active_cloth_chains.is_empty():
			return true
	var bot_s: String = String(bot_id)
	return (
		bot_s.begins_with("bottom_01a")
		or bot_s.begins_with("bottom_03a")
		or bot_s.begins_with("bottom_06a")
		or bot_s.begins_with("bottom_07b")
	)


func _apply_pose_and_idle(delta: float) -> void:
	if _skeleton == null:
		return
	# When active 22-clip PrincessAnimationController (or Mounted RiderSeatedModifier3D) drives the skeleton,
	# never overwrite limb poses with static Creator Stage A-pose / Royal-Idle angles!
	if _anim_controller != null and is_instance_valid(_anim_controller) and _anim_controller.active:
		return
	if _mounted_env_active:
		return
	var l_uarm: int = _skeleton.find_bone("LeftUpperArm")
	var r_uarm: int = _skeleton.find_bone("RightUpperArm")
	var l_larm: int = _skeleton.find_bone("LeftLowerArm")
	var r_larm: int = _skeleton.find_bone("RightLowerArm")
	var l_hand: int = _skeleton.find_bone("LeftHand")
	var r_hand: int = _skeleton.find_bone("RightHand")

	if pose_mode == PoseMode.POSE_ROYAL_IDLE:
		# Dress-aware Regal Royal Standing Idle Pose: relaxed feminine anime princess stance
		# (~20 deg from vertical torso for wide gowns, ~16 deg for slim outfits) with a soft
		# 14 deg forward-inward elbow bend so hands poise gracefully beside the hips & clear bell skirts.
		var wide_gown: bool = _has_wide_ballgown_equipped()
		var drop_rad: float = deg_to_rad(22.0 if wide_gown else 26.0)
		var fwd_rad: float = deg_to_rad(5.0 if wide_gown else 2.0)
		var elbow_rad: float = deg_to_rad(14.0 if wide_gown else 11.0)
		var wrist_rad: float = deg_to_rad(10.0 if wide_gown else 8.0)
		if l_uarm >= 0:
			var q_l: Quaternion = Quaternion(Vector3.FORWARD, -drop_rad) * Quaternion(Vector3.UP, fwd_rad)
			_skeleton.set_bone_pose_rotation(l_uarm, _skeleton.get_bone_rest(l_uarm).basis.get_rotation_quaternion() * q_l)
		if r_uarm >= 0:
			var q_r: Quaternion = Quaternion(Vector3.FORWARD, drop_rad) * Quaternion(Vector3.UP, -fwd_rad)
			_skeleton.set_bone_pose_rotation(r_uarm, _skeleton.get_bone_rest(r_uarm).basis.get_rotation_quaternion() * q_r)
		if l_larm >= 0:
			_skeleton.set_bone_pose_rotation(l_larm, _skeleton.get_bone_rest(l_larm).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, elbow_rad))
		if r_larm >= 0:
			_skeleton.set_bone_pose_rotation(r_larm, _skeleton.get_bone_rest(r_larm).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -elbow_rad))
		if l_hand >= 0:
			_skeleton.set_bone_pose_rotation(l_hand, _skeleton.get_bone_rest(l_hand).basis.get_rotation_quaternion() * Quaternion(Vector3.FORWARD, wrist_rad))
		if r_hand >= 0:
			_skeleton.set_bone_pose_rotation(r_hand, _skeleton.get_bone_rest(r_hand).basis.get_rotation_quaternion() * Quaternion(Vector3.FORWARD, -wrist_rad))
	else:
		for bi: int in [l_uarm, r_uarm, l_larm, r_larm, l_hand, r_hand]:
			if bi >= 0:
				_skeleton.set_bone_pose_rotation(bi, _skeleton.get_bone_rest(bi).basis.get_rotation_quaternion())

	if idle_motion_enabled:
		_idle_time += delta
		var chest_idx: int = _skeleton.find_bone("Chest")
		var head_idx: int = _skeleton.find_bone("Head")
		if chest_idx >= 0:
			var breath_pitch: float = sin(_idle_time * 1.9) * 0.012
			_skeleton.set_bone_pose_rotation(
				chest_idx,
				_skeleton.get_bone_rest(chest_idx).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, breath_pitch)
			)
		if head_idx >= 0:
			var head_sway: float = sin(_idle_time * 1.15) * 0.016
			_skeleton.set_bone_pose_rotation(
				head_idx,
				_skeleton.get_bone_rest(head_idx).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, head_sway)
			)


func _sync_spring_guard_capsules() -> void:
	if _active_guard_sets.is_empty():
		return
	var neck_ok: bool = _neck_attach != null and _neck_attach.is_inside_tree()
	var chest_ok: bool = _chest_attach != null and _chest_attach.is_inside_tree()
	for gset: Dictionary in _active_guard_sets:
		var neck_g: Node3D = gset.get("neck", null) as Node3D
		if neck_ok and is_instance_valid(neck_g) and neck_g.is_inside_tree():
			neck_g.global_position = _neck_attach.global_transform * Vector3(0.0, 0.02, -0.005)
		var chest_g: Node3D = gset.get("chest", null) as Node3D
		if chest_ok and is_instance_valid(chest_g) and chest_g.is_inside_tree():
			chest_g.global_position = _chest_attach.global_transform * Vector3(0.0, -0.02, -0.015)


func apply_wind_gust(impulse: Vector3 = Vector3(1.8, 0.25, 1.4)) -> void:
	_wind_impulse += impulse
	if aero != null:
		aero.trigger_wind_gust(impulse.length(), 1.8)


func set_wind_preset(preset: AerodynamicPhysicsController.WindPreset) -> void:
	if aero != null:
		aero.set_wind_preset(preset)


func cycle_wind_preset() -> AerodynamicPhysicsController.WindPreset:
	if aero != null:
		return aero.cycle_wind_preset()
	return AerodynamicPhysicsController.WindPreset.CALM


func get_wind_preset_label() -> String:
	return aero.get_wind_preset_label() if aero != null else "Calm"


func set_forward_speed(mps: float) -> void:
	if aero != null:
		aero.set_forward_speed(mps)


func set_wind_vector(strength_mps: float, horiz_deg: float, vert_deg: float) -> void:
	if aero != null:
		aero.set_wind_vector(strength_mps, horiz_deg, vert_deg)


func set_ambient_world_wind_mps(wind_ws: Vector3) -> void:
	if aero != null:
		aero.set_ambient_world_wind_mps(wind_ws)


func get_wind_vector_params() -> Dictionary:
	if aero != null:
		return aero.get_wind_vector_params()
	return {"strength_mps": 0.0, "horiz_deg": 0.0, "vert_deg": 0.0}


func trigger_jump_billow() -> void:
	if aero != null:
		aero.trigger_jump_billow()


func get_active_spring_bone_count() -> int:
	return _active_spring_bones


func get_cloth_cage_simulator() -> SpringBoneSimulator3D:
	return _cloth_cage_sim


func get_layered_cloth_modifier() -> LayeredClothPhysicsModifier3D:
	return _layered_cloth_mod


func get_animation_controller() -> PrincessAnimationController:
	return _anim_controller


func ensure_animation_controller() -> PrincessAnimationController:
	ensure_initialized()
	if _skeleton == null:
		return null
	if _anim_controller == null or not is_instance_valid(_anim_controller):
		for ci: int in range(_skeleton.get_child_count()):
			var cn: Node = _skeleton.get_child(ci)
			if cn is PrincessAnimationController:
				_anim_controller = cn as PrincessAnimationController
				break
	if _anim_controller == null or not is_instance_valid(_anim_controller):
		_anim_controller = PrincessAnimationController.new()
		_anim_controller.name = "PrincessAnimationController"
		_skeleton.add_child(_anim_controller)
	_anim_controller.bind_to_princess(self)
	_anim_controller.active = true
	_anim_controller.influence = 1.0
	_anim_controller.wide_gown_equipped = _has_wide_ballgown_equipped()
	# Enforce deterministic modifier ordering: PrincessAnimationController BEFORE GPU cloth & hair physics!
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod) and _layered_cloth_mod.get_parent() == _skeleton:
		_skeleton.move_child(_layered_cloth_mod, _skeleton.get_child_count() - 1)
	if _cloth_cage_sim != null and is_instance_valid(_cloth_cage_sim) and _cloth_cage_sim.get_parent() == _skeleton:
		_skeleton.move_child(_cloth_cage_sim, _skeleton.get_child_count() - 1)
	var post_mods: Array[Node] = []
	for i: int in range(_skeleton.get_child_count()):
		var ch: Node = _skeleton.get_child(i)
		if (ch is AnimeHairPhysicsModifier3D) or (ch is SpringBoneSimulator3D and ch != _cloth_cage_sim):
			post_mods.append(ch)
	for pm: Node in post_mods:
		_skeleton.move_child(pm, _skeleton.get_child_count() - 1)
	return _anim_controller


func get_cloth_physics_config() -> ClothMaterialPhysicsConfig:
	if cloth_physics_config == null:
		cloth_physics_config = ClothMaterialPhysicsConfig.load_active_config()
	return cloth_physics_config


func get_hair_physics_config() -> HairPhysicsConfig:
	if hair_physics_config == null:
		hair_physics_config = HairPhysicsConfig.load_active_config()
	return hair_physics_config


func get_hair_physics_modifiers() -> Array[AnimeHairPhysicsModifier3D]:
	return _hair_physics_modifiers


func set_debug_draw_collision_shells(enabled: bool) -> void:
	debug_draw_collision_shells = enabled


func reset_cloth_physics() -> void:
	if aero != null and is_instance_valid(aero):
		aero.reset_wind_history()
		aero.reset_jump()
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
		_layered_cloth_mod.reset_simulation()
	for hmod: AnimeHairPhysicsModifier3D in _hair_physics_modifiers:
		if hmod != null and is_instance_valid(hmod):
			hmod.reset_simulation()
	if _cloth_cage_sim != null and is_instance_valid(_cloth_cage_sim):
		_cloth_cage_sim.reset()


func get_hair_root() -> Node3D:
	return _hair_root


func get_rig_root() -> Node3D:
	return _rig_root


func get_stencil_brow_materials() -> Array[ShaderMaterial]:
	return _stencil_brow_mats


func get_face_materials() -> Array[ShaderMaterial]:
	return _face_mats


func apply_profile(profile: PrincessProfile, reload_hair: bool = true) -> void:
	ensure_initialized()
	if profile == null:
		return
	current_profile = profile

	# Pause cloth modifier while bone rests & wardrobe rebuild; _apply_wardrobe_tucks_and_zones reconfigures it.
	var prev_cloth_active: bool = false
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
		prev_cloth_active = _layered_cloth_mod.active
		_layered_cloth_mod.active = false

	# 1. Body proportions, 35 morphs, and jaw shape
	appearance.apply_profile(profile)

	# 2. Skin, makeup, brows, V2 face features & iris colors/styles
	var effective_brow_color: Color = profile.hair_root_color.darkened(0.42) if profile.match_brow_to_hair else profile.brow_color
	var eff_lip_fullness: float = clampf(0.25 + profile.get_morph("Mouth_Fullness") * 0.75, 0.0, 1.0)
	var eff_iris_scale: float = clampf(1.0 + profile.get_morph("Eye_Iris_Scale") * 0.45, 0.58, 1.32)
	var has_bangs: bool = (profile.hair_bangs_id != &"" and profile.hair_bangs_id != &"none")
	var skin_iro_outline: Color = Color(profile.skin_color.r * 0.40, profile.skin_color.g * 0.22, profile.skin_color.b * 0.20, 1.0)
	for fm: ShaderMaterial in _face_mats:
		fm.set_shader_parameter("base_tint", profile.skin_color)
		fm.set_shader_parameter("blush_color", profile.blush_color)
		fm.set_shader_parameter("blush_intensity", profile.blush_intensity)
		fm.set_shader_parameter("blush_style", profile.blush_style)
		fm.set_shader_parameter("eyeshadow_color", profile.eyeshadow_color)
		fm.set_shader_parameter("eyeshadow_intensity", profile.eyeshadow_intensity)
		fm.set_shader_parameter("lip_color", profile.lip_color)
		fm.set_shader_parameter("lip_intensity", profile.lip_intensity)
		fm.set_shader_parameter("lip_fullness", eff_lip_fullness)
		fm.set_shader_parameter("lip_gloss", profile.lip_gloss)
		fm.set_shader_parameter("mouth_style", profile.mouth_style)
		fm.set_shader_parameter("nose_style", profile.nose_style)
		fm.set_shader_parameter("nose_ink_intensity", profile.nose_ink_intensity)
		fm.set_shader_parameter("nose_sculpt_size", -profile.get_morph("Nose_Petite"))
		fm.set_shader_parameter("nose_sculpt_bridge", profile.get_morph("Nose_Bridge"))
		fm.set_shader_parameter("nose_sculpt_tilt", profile.get_morph("Nose_Upturned"))
		fm.set_shader_parameter("nose_sculpt_width", profile.get_morph("Nose_Width"))
		fm.set_shader_parameter("nose_sculpt_aquiline", profile.get_morph("Nose_Aquiline"))
		fm.set_shader_parameter("eye_lash_style", profile.eye_lash_style)
		fm.set_shader_parameter("lash_style", clampi(profile.lash_style, 0, 2))
		fm.set_shader_parameter("lash_length", clampf(profile.get_morph("Eye_Lash_Volume"), 0.0, 1.0))
		fm.set_shader_parameter("bangs_shadow_intensity", 0.65 if has_bangs else 0.0)
		fm.set_shader_parameter("freckle_color", profile.freckle_color)
		fm.set_shader_parameter("freckle_density", profile.freckle_density)
		fm.set_shader_parameter("freckle_size", profile.freckle_size)
		fm.set_shader_parameter("freckle_pattern", profile.freckle_pattern)
		fm.set_shader_parameter("mole_selector", profile.mole_selector)
		fm.set_shader_parameter("brow_style", profile.brow_style)
		fm.set_shader_parameter("brow_color", effective_brow_color)
		fm.set_shader_parameter("brow_arch", profile.get_morph("Brow_Arch"))
		fm.set_shader_parameter("brow_tilt", profile.get_morph("Brow_Tilt"))
		fm.set_shader_parameter("brow_thick", profile.get_morph("Brow_Thick"))
		fm.set_shader_parameter("brow_pos_y", profile.brow_pos_y)

	for ofm: ShaderMaterial in _outline_face_mats:
		ofm.set_shader_parameter("outline_color", skin_iro_outline)

	var lash_edge: Color = profile.hair_root_color.lerp(Color(0.32, 0.16, 0.15, 1.0), 0.55)
	var eff_lash_style: int = clampi(profile.lash_style, 0, 2)
	var eff_lash_len: float = clampf(profile.get_morph("Eye_Lash_Volume"), 0.0, 1.0)
	for elm: ShaderMaterial in _eyelash_mats:
		elm.set_shader_parameter("edge_tint", lash_edge)
		elm.set_shader_parameter("lash_style", eff_lash_style)
		elm.set_shader_parameter("lash_length", eff_lash_len)

	for sbm: ShaderMaterial in _stencil_brow_mats:
		sbm.set_shader_parameter("brow_style", profile.brow_style)
		sbm.set_shader_parameter("brow_tint", effective_brow_color)
		sbm.set_shader_parameter("brow_arch", profile.get_morph("Brow_Arch"))
		sbm.set_shader_parameter("brow_tilt", profile.get_morph("Brow_Tilt"))
		sbm.set_shader_parameter("brow_thick", profile.get_morph("Brow_Thick"))
		sbm.set_shader_parameter("brow_pos_y", profile.brow_pos_y)

	var eff_bot_primary: Color = profile.under_top_primary if profile.match_bottom_to_top else profile.under_bottom_primary
	var eff_bot_trim: Color = profile.under_top_trim if profile.match_bottom_to_top else profile.under_bottom_trim
	for bm: ShaderMaterial in _body_mats:
		bm.set_shader_parameter("base_tint", profile.skin_color)
		bm.set_shader_parameter("under_top_style", profile.under_top_style)
		bm.set_shader_parameter("under_bottom_style", profile.under_bottom_style)
		bm.set_shader_parameter("under_top_primary", profile.under_top_primary)
		bm.set_shader_parameter("under_top_trim", profile.under_top_trim)
		bm.set_shader_parameter("under_bottom_primary", eff_bot_primary)
		bm.set_shader_parameter("under_bottom_trim", eff_bot_trim)

	for obm: ShaderMaterial in _outline_body_mats:
		obm.set_shader_parameter("outline_color", skin_iro_outline)
		obm.set_shader_parameter("under_top_style", profile.under_top_style)
		obm.set_shader_parameter("under_bottom_style", profile.under_bottom_style)

	for im: ShaderMaterial in _iris_mats:
		im.set_shader_parameter("iris_top_color", profile.eye_primary_color)
		im.set_shader_parameter("iris_bottom_color", profile.eye_secondary_color)
		im.set_shader_parameter("iris_style", profile.iris_style)
		im.set_shader_parameter("iris_radius_scale", eff_iris_scale)

	# 3. Hair slots, colors & continuous length scaling
	if reload_hair or _equipped_scalp_id != profile.hair_scalp_id or _equipped_bangs_id != profile.hair_bangs_id or _equipped_back_id != profile.hair_back_id:
		equip_hair_slots(profile.hair_scalp_id, profile.hair_bangs_id, profile.hair_back_id)
	update_hair_colors(profile.hair_root_color, profile.hair_tip_color, profile.hair_trim_color, profile.hair_accent_mode)
	for hm: ShaderMaterial in _hair_mats:
		hm.set_shader_parameter("stubble_skin_color", profile.skin_color)
	for hmod_m: AnimeHairPhysicsModifier3D in _hair_physics_modifiers:
		if hmod_m != null and is_instance_valid(hmod_m):
			hmod_m.update_morph_profile(profile)
	update_hair_lengths(profile.hair_back_length, profile.hair_bangs_length)

	# 4. Milestone 2: 13-Slot Modular Wardrobe & Accessories
	if get_node_or_null("/root/WardrobeDB") == null and _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
		_layered_cloth_mod.active = prev_cloth_active
	equip_wardrobe_from_profile(profile, reload_hair, true)
	_sync_hat_crown_clamp_to_hair()
	_sync_atmosphere_to_materials()
	_sync_aero_targets()
	if _mounted_env_active:
		_sync_mounted_envelope_to_garments()
		_sync_mounted_hair_guards()

	_sync_face_sdf_basis()
	appearance_applied.emit(profile)


func apply_atmosphere_params(
	rim_intensity: float,
	rim_color: Color,
	shadow_depth: float,
	shadow_color: Color,
	dapple_intensity: float = 0.0,
	dapple_offset: float = 0.0,
	theatrical_twilight: bool = false,
	hemi_sky: Color = Color(0.82, 0.90, 1.0, 1.0),
	hemi_ground: Color = Color(0.42, 0.36, 0.62, 1.0)
) -> void:
	_atmo_rim_intensity = clampf(rim_intensity, 0.0, 2.0)
	_atmo_rim_color = rim_color
	_atmo_shadow_depth = clampf(shadow_depth, 0.2, 1.4)
	_atmo_shadow_color = shadow_color
	_atmo_hair_shadow_color = shadow_color.darkened(0.14)
	_atmo_dapple_intensity = clampf(dapple_intensity, 0.0, 1.0)
	_atmo_dapple_offset = clampf(dapple_offset, -1.0, 1.0)
	_atmo_theatrical_twilight = theatrical_twilight
	_atmo_hemi_sky = hemi_sky
	_atmo_hemi_ground = hemi_ground
	_sync_atmosphere_to_materials()


func _sync_atmosphere_to_materials() -> void:
	for m: ShaderMaterial in _face_mats:
		m.set_shader_parameter("backlight_rim_intensity", _atmo_rim_intensity)
		m.set_shader_parameter("backlight_rim_color", _atmo_rim_color)
		m.set_shader_parameter("shadow_depth", _atmo_shadow_depth)
		m.set_shader_parameter("shadow_color", _atmo_shadow_color)
		m.set_shader_parameter("dapple_intensity", _atmo_dapple_intensity)
		m.set_shader_parameter("dapple_offset", _atmo_dapple_offset)
		m.set_shader_parameter("theatrical_twilight_mode", _atmo_theatrical_twilight)
		m.set_shader_parameter("hemi_sky_color", _atmo_hemi_sky)
		m.set_shader_parameter("hemi_ground_color", _atmo_hemi_ground)
	for m: ShaderMaterial in _body_mats:
		m.set_shader_parameter("backlight_rim_intensity", _atmo_rim_intensity)
		m.set_shader_parameter("backlight_rim_color", _atmo_rim_color)
		m.set_shader_parameter("shadow_depth", _atmo_shadow_depth)
		m.set_shader_parameter("shadow_color", _atmo_shadow_color)
		m.set_shader_parameter("dapple_intensity", _atmo_dapple_intensity)
		m.set_shader_parameter("dapple_offset", _atmo_dapple_offset)
		m.set_shader_parameter("theatrical_twilight_mode", _atmo_theatrical_twilight)
		m.set_shader_parameter("hemi_sky_color", _atmo_hemi_sky)
		m.set_shader_parameter("hemi_ground_color", _atmo_hemi_ground)
	for m: ShaderMaterial in _hair_mats:
		m.set_shader_parameter("backlight_rim_intensity", _atmo_rim_intensity)
		m.set_shader_parameter("backlight_rim_color", _atmo_rim_color)
		m.set_shader_parameter("shadow_depth", _atmo_shadow_depth)
		m.set_shader_parameter("shadow_color", _atmo_hair_shadow_color)
		m.set_shader_parameter("dapple_intensity", _atmo_dapple_intensity)
		m.set_shader_parameter("dapple_offset", _atmo_dapple_offset)
		m.set_shader_parameter("theatrical_twilight_mode", _atmo_theatrical_twilight)
		m.set_shader_parameter("hemi_sky_color", _atmo_hemi_sky)
		m.set_shader_parameter("hemi_ground_color", _atmo_hemi_ground)
	for m: ShaderMaterial in _hair_accessory_mats:
		m.set_shader_parameter("backlight_rim_intensity", _atmo_rim_intensity)
		m.set_shader_parameter("backlight_rim_color", _atmo_rim_color)
		m.set_shader_parameter("shadow_depth", _atmo_shadow_depth)
		m.set_shader_parameter("shadow_color", _atmo_hair_shadow_color)
		m.set_shader_parameter("dapple_intensity", _atmo_dapple_intensity)
		m.set_shader_parameter("dapple_offset", _atmo_dapple_offset)
		m.set_shader_parameter("theatrical_twilight_mode", _atmo_theatrical_twilight)
		m.set_shader_parameter("hemi_sky_color", _atmo_hemi_sky)
		m.set_shader_parameter("hemi_ground_color", _atmo_hemi_ground)
	for wm_t: ShaderMaterial in _weapon_mats:
		if is_instance_valid(wm_t):
			wm_t.set_shader_parameter("backlight_rim_intensity", _atmo_rim_intensity)
			wm_t.set_shader_parameter("backlight_rim_color", _atmo_rim_color)
			wm_t.set_shader_parameter("shadow_depth", clampf(_atmo_shadow_depth, 0.35, 0.85))
			wm_t.set_shader_parameter("shadow_color", _atmo_shadow_color)
			wm_t.set_shader_parameter("dapple_intensity", _atmo_dapple_intensity)
			wm_t.set_shader_parameter("dapple_offset", _atmo_dapple_offset)
			wm_t.set_shader_parameter("theatrical_twilight_mode", _atmo_theatrical_twilight)
			wm_t.set_shader_parameter("hemi_sky_color", _atmo_hemi_sky)
			wm_t.set_shader_parameter("hemi_ground_color", _atmo_hemi_ground)
	for sk: Variant in _wardrobe_slot_mats.keys():
		var mats: Array = _wardrobe_slot_mats[sk] as Array
		for wm: Variant in mats:
			if wm is ShaderMaterial:
				var wmat: ShaderMaterial = wm as ShaderMaterial
				var is_trans_m: bool = (wmat.shader != null and wmat.shader.resource_path.ends_with("anime_cloth_translucent.gdshader"))
				wmat.set_shader_parameter("backlight_rim_intensity", _atmo_rim_intensity)
				wmat.set_shader_parameter("backlight_rim_color", _atmo_rim_color)
				wmat.set_shader_parameter("shadow_depth", clampf(_atmo_shadow_depth, 0.2, 1.2) if is_trans_m else clampf(_atmo_shadow_depth, 0.35, 0.85))
				wmat.set_shader_parameter("shadow_color", _atmo_shadow_color)
				if not is_trans_m:
					wmat.set_shader_parameter("dapple_intensity", _atmo_dapple_intensity)
					wmat.set_shader_parameter("dapple_offset", _atmo_dapple_offset)
					wmat.set_shader_parameter("theatrical_twilight_mode", _atmo_theatrical_twilight)
					wmat.set_shader_parameter("hemi_sky_color", _atmo_hemi_sky)
					wmat.set_shader_parameter("hemi_ground_color", _atmo_hemi_ground)


func update_hair_lengths(back_length: float, bangs_length: float) -> void:
	if _back_slot != null:
		var is_afro: bool = (_equipped_back_id == &"back_afro_puffs")
		HairRigHelper.apply_hair_length_scale(_back_slot, back_length, is_afro)
	if _bangs_slot != null:
		HairRigHelper.apply_hair_length_scale(_bangs_slot, bangs_length, false)


func update_hair_colors(root_color: Color, tip_color: Color, trim_color: Color, accent_mode: int = -1) -> void:
	var eff_mode: int = accent_mode
	if eff_mode < 0:
		eff_mode = current_profile.hair_accent_mode if current_profile != null else 0
	eff_mode = clampi(eff_mode, 0, 3)
	for hm: ShaderMaterial in _hair_mats:
		hm.set_shader_parameter("hair_root_color", root_color)
		hm.set_shader_parameter("hair_tip_color", tip_color)
		hm.set_shader_parameter("hair_trim_color", trim_color)
		hm.set_shader_parameter("hair_accent_mode", eff_mode)
	var hair_iro: Color = root_color.darkened(0.60)
	for hom: ShaderMaterial in _hair_outline_mats:
		hom.set_shader_parameter("outline_color", hair_iro)
	for am: ShaderMaterial in _hair_accessory_mats:
		am.set_shader_parameter("base_tint", trim_color)


func set_live_sculpt_drag_active(dragging: bool) -> void:
	var ended: bool = _sculpt_dragging and not dragging
	_sculpt_dragging = dragging
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
		_layered_cloth_mod.set_live_sculpt_drag_active(dragging)
	# the clothes are fitted to the new shape once she is let go: fitting every step of a drag stutters
	if ended and current_profile != null:
		_apply_wardrobe_tucks_and_zones(current_profile)


func set_hidden_body_zones(bitmask: int) -> void:
	var clamped: int = clampi(bitmask, 0, 127)
	# V12 Solid Sub-Garment Fix: NEVER discard body torso/armpits/pelvis/arms/thighs/calves (Zones 1-6)!
	# Restrict hard fragment discard ONLY to enclosed feet inside boots/shoes (Zone 7 = bit 6 = 64),
	# and recess tightly covered interior skin cleanly via armpit-safe `body_shrink_zones`!
	# Zone 7 is the whole lower leg, so it goes only if the outfit covers it: the stable hides it for any rider with
	# shoes, which left sandals, pumps and ankle boots empty.
	var discard_only_feet: int = clamped & 64 if _wardrobe_covers_feet else 0
	var shrink_zones: int = clamped & 63
	for bm: ShaderMaterial in _body_mats:
		bm.set_shader_parameter("hidden_body_zones", discard_only_feet)
		bm.set_shader_parameter("body_shrink_zones", shrink_zones)
	for obm: ShaderMaterial in _outline_body_mats:
		obm.set_shader_parameter("hidden_body_zones", discard_only_feet)
		obm.set_shader_parameter("body_shrink_zones", shrink_zones)


func equip_hair_slots(scalp_id: StringName, bangs_id: StringName, back_id: StringName) -> void:
	ensure_initialized()
	_clear_hair_slots()

	_equipped_scalp_id = scalp_id
	_equipped_bangs_id = bangs_id
	_equipped_back_id = back_id

	var root_col: Color = current_profile.hair_root_color if current_profile != null else Color(0.45, 0.25, 0.14, 1.0)
	var tip_col: Color = current_profile.hair_tip_color if current_profile != null else Color(0.86, 0.62, 0.34, 1.0)
	var trim_col: Color = current_profile.hair_trim_color if current_profile != null else Color(0.86, 0.22, 0.36, 1.0)

	_mount_hair_slot(_scalp_slot, scalp_id, HairModuleData.HairSlot.SCALP, root_col, tip_col, trim_col)
	_mount_hair_slot(_bangs_slot, bangs_id, HairModuleData.HairSlot.BANGS, root_col, tip_col, trim_col)
	_mount_hair_slot(_back_slot, back_id, HairModuleData.HairSlot.BACK, root_col, tip_col, trim_col)
	_last_yaw = global_rotation.y
	_wind_impulse = Vector3.ZERO
	for sim: SpringBoneSimulator3D in _spring_simulators:
		if is_instance_valid(sim):
			sim.reset()

	_enforce_spring_bone_budget()
	_sync_hair_back_cover()
	_sync_atmosphere_to_materials()
	if _mounted_env_active:
		_sync_mounted_hair_guards()
	hair_equipped.emit(scalp_id, bangs_id, back_id)


## How far the skirt of a dress goes in under a long coat. In the saddle a short skirt follows the bones, and her thighs
## come through it when it is pressed all the way.
func _coat_skirt_share() -> float:
	var grid: ContinuumClothLattice = _layered_cloth_mod.get_skirt_lattice() if _layered_cloth_mod != null else null
	return 0.5 if (_mounted_env_active and grid != null and grid.y_top - grid.y_bot < 0.42) else 1.0


func set_mounted_collision_envelope(
	active: bool,
	caps_a_ws: PackedVector3Array,
	caps_b_ws: PackedVector3Array,
	caps_r_ws: PackedFloat32Array
) -> void:
	var was_mounted: bool = _mounted_env_active
	_mounted_env_active = active and caps_a_ws.size() > 0 and caps_b_ws.size() > 0 and caps_r_ws.size() > 0
	# The cloth grid needs the full dress on foot and the tucked one in the saddle, see `_apply_wardrobe_tucks_and_zones`.
	if _dress_under_long_coat and was_mounted != _mounted_env_active:
		_set_slot_morph("BOTTOM", "Tuck_Coat", 1.0 if _mounted_env_active else 0.0)
		_set_slot_morph("BOTTOM", "Tuck_Coat_Skirt", 0.0)
		_bind_continuum_cloth_meshes()
		_set_slot_morph("BOTTOM", "Tuck_Coat", 1.0)
		_set_slot_morph("BOTTOM", "Tuck_Coat_Skirt", _coat_skirt_share())
	var n: int = mini(caps_a_ws.size(), mini(caps_b_ws.size(), caps_r_ws.size())) if _mounted_env_active else 0
	_mounted_env_a.resize(n)
	_mounted_env_b.resize(n)
	_mounted_env_r.resize(n)
	for i: int in range(n):
		_mounted_env_a[i] = caps_a_ws[i]
		_mounted_env_b[i] = caps_b_ws[i]
		_mounted_env_r[i] = maxf(0.01, caps_r_ws[i])

	# Layer 1: CPU LayeredClothPhysicsModifier3D & AnimeHairPhysicsModifier3D external mount+saddle capsules
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
		if _mounted_env_active:
			_layered_cloth_mod.set_external_world_colliders(_mounted_env_a, _mounted_env_b, _mounted_env_r)
		else:
			_layered_cloth_mod.clear_external_world_colliders()
	for hmod: AnimeHairPhysicsModifier3D in _hair_physics_modifiers:
		if hmod != null and is_instance_valid(hmod):
			if _mounted_env_active:
				hmod.set_external_world_colliders(_mounted_env_a, _mounted_env_b, _mounted_env_r)
			else:
				hmod.clear_external_world_colliders()

	# Layer 2: Legacy HairSpringSimulator MountBarrelGuard & SaddleCantleGuard
	_sync_mounted_hair_guards()

	# Layer 3: GPU Concentric Mounted Garment Envelope on INNER_TOP, BOTTOM, MID_TOP, OUTER_COAT + next_pass outlines
	_sync_mounted_envelope_to_garments()


func _sync_mounted_hair_guards() -> void:
	if not _mounted_env_active:
		for sim_id: Variant in _mounted_hair_guards.keys():
			var guards: Array = _mounted_hair_guards[sim_id] as Array
			for g: Variant in guards:
				if is_instance_valid(g) and g is Node:
					(g as Node).queue_free()
		_mounted_hair_guards.clear()
		return

	var n: int = _mounted_env_a.size()
	if n < 1:
		return
	var barrel_a: Vector3 = _mounted_env_a[0]
	var barrel_b: Vector3 = _mounted_env_b[0]
	var barrel_r: float = _mounted_env_r[0]
	var cantle_idx: int = mini(2, n - 1)
	var cantle_a: Vector3 = _mounted_env_a[cantle_idx]
	var cantle_b: Vector3 = _mounted_env_b[cantle_idx]
	var cantle_r: float = _mounted_env_r[cantle_idx]

	for sim: SpringBoneSimulator3D in _spring_simulators:
		if not is_instance_valid(sim) or not sim.is_inside_tree():
			continue
		var sid: int = sim.get_instance_id()
		var pair: Array = _mounted_hair_guards.get(sid, []) as Array
		if pair.size() != 2 or not is_instance_valid(pair[0]) or not is_instance_valid(pair[1]):
			var g_barrel: SpringBoneCollisionCapsule3D = SpringBoneCollisionCapsule3D.new()
			g_barrel.name = "MountBarrelGuard"
			sim.add_child(g_barrel)
			var g_cantle: SpringBoneCollisionCapsule3D = SpringBoneCollisionCapsule3D.new()
			g_cantle.name = "SaddleCantleGuard"
			sim.add_child(g_cantle)
			for si: int in range(sim.setting_count):
				sim.set_enable_all_child_collisions(si, true)
			pair = [g_barrel, g_cantle]
			_mounted_hair_guards[sid] = pair
		_position_world_capsule_guard(pair[0] as SpringBoneCollisionCapsule3D, barrel_a, barrel_b, barrel_r)
		_position_world_capsule_guard(pair[1] as SpringBoneCollisionCapsule3D, cantle_a, cantle_b, cantle_r)


static func _position_world_capsule_guard(cap: SpringBoneCollisionCapsule3D, a_ws: Vector3, b_ws: Vector3, r_ws: float) -> void:
	if cap == null or not is_instance_valid(cap) or not cap.is_inside_tree():
		return
	var mid: Vector3 = (a_ws + b_ws) * 0.5
	var axis: Vector3 = b_ws - a_ws
	var seg_len: float = axis.length()
	cap.radius = maxf(0.02, r_ws)
	cap.height = maxf(cap.radius * 2.0 + 0.01, seg_len + cap.radius * 2.0)
	var up_dir: Vector3 = (axis / seg_len) if seg_len > 0.001 else Vector3.UP
	var ref_v: Vector3 = Vector3.RIGHT if absf(up_dir.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var x_axis: Vector3 = ref_v.cross(up_dir).normalized()
	var z_axis: Vector3 = x_axis.cross(up_dir).normalized()
	cap.global_transform = Transform3D(Basis(x_axis, up_dir, z_axis), mid)


func _sync_mounted_envelope_to_garments() -> void:
	var tier_slots: Array[String] = ["INNER_TOP", "BOTTOM", "MID_TOP", "OUTER_COAT"]
	var n: int = _mounted_env_a.size()
	for tier: int in range(tier_slots.size()):
		var slot_key: String = tier_slots[tier]
		if not _wardrobe_slot_mats.has(slot_key):
			continue
		var mats: Array = _wardrobe_slot_mats[slot_key] as Array
		var tier_off: float = 0.008 + float(tier) * 0.0045
		# The cloth solver keeps a long coat out of these capsules, so the last one, at her lower back, would push a dress through it.
		var cap_count: int = mini(n, 3) if (_dress_under_long_coat and slot_key == "BOTTOM") else n
		for m: Variant in mats:
			if not (m is ShaderMaterial):
				continue
			var smat: ShaderMaterial = m as ShaderMaterial
			_apply_mounted_env_uniforms(smat, _mounted_env_active, tier_off, cap_count)
			if smat.next_pass is ShaderMaterial:
				_apply_mounted_env_uniforms(smat.next_pass as ShaderMaterial, _mounted_env_active, tier_off, cap_count)


func _apply_mounted_env_uniforms(mat: ShaderMaterial, is_active: bool, tier_off: float, cap_count: int) -> void:
	mat.set_shader_parameter("mounted_envelope_active", is_active)
	if not is_active:
		return
	mat.set_shader_parameter("mounted_tier_offset", tier_off)
	for ci: int in range(4):
		var src_i: int = mini(ci, maxi(cap_count - 1, 0))
		var ca: Vector3 = _mounted_env_a[src_i] if cap_count > 0 else Vector3.ZERO
		var cb: Vector3 = _mounted_env_b[src_i] if cap_count > 0 else Vector3.ZERO
		var cr: float = _mounted_env_r[src_i] if cap_count > 0 else 0.01
		mat.set_shader_parameter("mount_env_a%d" % ci, ca)
		mat.set_shader_parameter("mount_env_b%d" % ci, cb)
		mat.set_shader_parameter("mount_env_r%d" % ci, cr)


func _clear_hair_slots() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("unregister_spring_simulator"):
		for sim: SpringBoneSimulator3D in _spring_simulators:
			if is_instance_valid(sim):
				gm.call("unregister_spring_simulator", sim)
		for hmod: AnimeHairPhysicsModifier3D in _hair_physics_modifiers:
			if is_instance_valid(hmod):
				gm.call("unregister_spring_simulator", hmod)
	_spring_simulators.clear()
	_hair_physics_modifiers.clear()
	_mounted_hair_guards.clear()
	_active_guard_sets.clear()
	_hair_mats.clear()
	_hair_outline_mats.clear()
	_hair_accessory_mats.clear()
	_active_spring_bones = 0

	for holder: Node3D in [_scalp_slot, _bangs_slot, _back_slot]:
		if holder == null:
			continue
		for child: Node in holder.get_children():
			holder.remove_child(child)
			child.queue_free()


func _mount_hair_slot(
	holder: Node3D,
	item_id: StringName,
	slot: HairModuleData.HairSlot,
	root_col: Color,
	tip_col: Color,
	trim_col: Color
) -> void:
	if holder == null or item_id.is_empty() or item_id == &"none":
		return

	var scene_path: String = ""
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	var db_item: HairModuleData = wdb.call("get_hair_module", item_id) as HairModuleData if (wdb != null and wdb.has_method("get_hair_module")) else null
	if db_item != null and not db_item.scene_path.is_empty():
		scene_path = db_item.scene_path
	else:
		scene_path = "res://assets/characters/hair/%s.glb" % String(item_id)

	if not ResourceLoader.exists(scene_path):
		return

	var packed: Resource = ResourceLoader.load(scene_path)
	if not (packed is PackedScene):
		return

	var inst: Node = (packed as PackedScene).instantiate()
	if not (inst is Node3D):
		inst.queue_free()
		return

	var inst3d: Node3D = inst as Node3D
	inst3d.transform = Transform3D.IDENTITY
	holder.add_child(inst3d)

	var skin_col: Color = current_profile.skin_color if current_profile != null else Color(1.0, 0.94, 0.91, 1.0)
	var cfg: Dictionary = HairRigHelper.configure_hair_module_instance(
		inst3d,
		int(slot),
		root_col,
		tip_col,
		trim_col,
		skin_col,
		item_id,
		_skeleton,
		_rig_root,
		get_hair_physics_config()
	)
	for hm: Variant in cfg.get("hair_mats", []):
		if hm is ShaderMaterial:
			_hair_mats.append(hm as ShaderMaterial)
	for hom: Variant in cfg.get("hair_outline_mats", []):
		if hom is ShaderMaterial:
			_hair_outline_mats.append(hom as ShaderMaterial)
	for am: Variant in cfg.get("accessory_mats", []):
		if am is ShaderMaterial:
			_hair_accessory_mats.append(am as ShaderMaterial)
	var hmod: AnimeHairPhysicsModifier3D = cfg.get("hair_modifier", null) as AnimeHairPhysicsModifier3D
	if hmod != null:
		_hair_physics_modifiers.append(hmod)
		_active_spring_bones += int(cfg.get("spring_bone_count", 0))
		var gm_h: Node = get_node_or_null("/root/GraphicsManager")
		if gm_h != null and gm_h.has_method("register_spring_simulator"):
			gm_h.call("register_spring_simulator", hmod)
	var sim: SpringBoneSimulator3D = cfg.get("spring_sim", null) as SpringBoneSimulator3D
	if sim != null:
		_spring_simulators.append(sim)
		_active_spring_bones += int(cfg.get("spring_bone_count", 0))
		var gset: Dictionary = cfg.get("guards", {}) as Dictionary
		if not gset.is_empty():
			_active_guard_sets.append(gset)
		var gm: Node = get_node_or_null("/root/GraphicsManager")
		if gm != null and gm.has_method("register_spring_simulator"):
			gm.call("register_spring_simulator", sim)


func _build_base_rig() -> void:
	if not ResourceLoader.exists(BASE_PRINCESS_GLB):
		push_error("PrincessCharacter: Missing canonical rig at %s" % BASE_PRINCESS_GLB)
		return
	var packed: PackedScene = ResourceLoader.load(BASE_PRINCESS_GLB) as PackedScene
	if packed == null:
		return

	_rig_root = packed.instantiate() as Node3D
	_rig_root.name = "RigRoot"
	add_child(_rig_root)

	PrincessLivingFace.give_face(_rig_root)
	appearance = PrincessAppearance.new()
	appearance.name = "PrincessAppearance"
	add_child(appearance)
	appearance.bind_rig(_rig_root)
	_skeleton = appearance.get_skeleton()

	_apply_canonical_materials()
	living_face = PrincessLivingFace.new()
	living_face.name = "PrincessLivingFace"
	_skeleton.add_child(living_face)
	living_face.bind(self)
	_setup_hair_root_and_colliders()
	_setup_cloth_cage_simulator()

	aero = AerodynamicPhysicsController.new()
	aero.name = "AerodynamicPhysicsController"
	add_child(aero)
	aero.bind_rig(_rig_root)
	_sync_aero_targets()


func _setup_hair_root_and_colliders() -> void:
	if _skeleton == null:
		return

	_head_attach = BoneAttachment3D.new()
	_head_attach.name = "HeadAttachment"
	_head_attach.bone_name = "Head"
	_skeleton.add_child(_head_attach)

	_neck_attach = BoneAttachment3D.new()
	_neck_attach.name = "NeckAttachment"
	_neck_attach.bone_name = "Neck"
	_skeleton.add_child(_neck_attach)

	_chest_attach = BoneAttachment3D.new()
	_chest_attach.name = "UpperChestAttachment"
	_chest_attach.bone_name = "UpperChest"
	_skeleton.add_child(_chest_attach)

	# Compute exact HairRoot offset from imported socket relative to Head bone rest
	var hair_offset: Transform3D = Transform3D.IDENTITY
	var head_idx: int = _skeleton.find_bone("Head")
	var imported_hair_socket: Node3D = _rig_root.find_child("HairRoot", true, false) as Node3D
	if imported_hair_socket != null and head_idx >= 0:
		var head_global_rest: Transform3D = _skeleton.get_bone_global_rest(head_idx)
		var skel_global: Transform3D = _skeleton.global_transform
		var socket_in_skel: Transform3D = skel_global.affine_inverse() * imported_hair_socket.global_transform
		hair_offset = head_global_rest.affine_inverse() * socket_in_skel
		# Guard against non-unit scale or tiny float noise
		hair_offset.basis = Basis.IDENTITY

	_hair_root = Node3D.new()
	_hair_root.name = "HairRoot"
	_hair_root.transform = hair_offset
	_head_attach.add_child(_hair_root)

	_scalp_slot = Node3D.new()
	_scalp_slot.name = "ScalpSlot"
	_hair_root.add_child(_scalp_slot)

	_bangs_slot = Node3D.new()
	_bangs_slot.name = "BangsSlot"
	_hair_root.add_child(_bangs_slot)

	_back_slot = Node3D.new()
	_back_slot.name = "BackSlot"
	_hair_root.add_child(_back_slot)

	# Architecture §4 Layer 1 lower-body guard anchors ready for Milestone 2 skirt/cape cloth cage
	_hips_attach = BoneAttachment3D.new()
	_hips_attach.name = "HipsAttachment"
	_hips_attach.bone_name = "Hips"
	_skeleton.add_child(_hips_attach)

	_l_thigh_attach = BoneAttachment3D.new()
	_l_thigh_attach.name = "LeftUpperLegAttachment"
	_l_thigh_attach.bone_name = "LeftUpperLeg"
	_skeleton.add_child(_l_thigh_attach)

	_r_thigh_attach = BoneAttachment3D.new()
	_r_thigh_attach.name = "RightUpperLegAttachment"
	_r_thigh_attach.bone_name = "RightUpperLeg"
	_skeleton.add_child(_r_thigh_attach)

	_l_wrist_attach = BoneAttachment3D.new()
	_l_wrist_attach.name = "LeftWristAttachment"
	_l_wrist_attach.bone_name = "LeftLowerArm"
	_skeleton.add_child(_l_wrist_attach)

	_r_wrist_attach = BoneAttachment3D.new()
	_r_wrist_attach.name = "RightWristAttachment"
	_r_wrist_attach.bone_name = "RightLowerArm"
	_skeleton.add_child(_r_wrist_attach)

	_l_hand_attach = BoneAttachment3D.new()
	_l_hand_attach.name = "LeftHandAttachment"
	_l_hand_attach.bone_name = "LeftHand"
	_skeleton.add_child(_l_hand_attach)

	_r_hand_attach = BoneAttachment3D.new()
	_r_hand_attach.name = "RightHandAttachment"
	_r_hand_attach.bone_name = "RightHand"
	_skeleton.add_child(_r_hand_attach)

	_l_ring_attach = BoneAttachment3D.new()
	_l_ring_attach.name = "LeftRingAttachment"
	_l_ring_attach.bone_name = "LeftRingProximal"
	_skeleton.add_child(_l_ring_attach)

	_r_ring_attach = BoneAttachment3D.new()
	_r_ring_attach.name = "RightRingAttachment"
	_r_ring_attach.bone_name = "RightRingProximal"
	_skeleton.add_child(_r_ring_attach)


func _apply_canonical_materials() -> void:
	var uber_shader: Shader = _get_cached_shader(UBER_SHADER_PATH)
	var outline_shader: Shader = _get_cached_shader(OUTLINE_SHADER_PATH)
	var iris_shader: Shader = ResourceLoader.load(IRIS_SHADER_PATH) as Shader
	var sclera_shader: Shader = ResourceLoader.load(SCLERA_SHADER_PATH) as Shader
	var eyelash_shader: Shader = ResourceLoader.load(EYELASH_SHADER_PATH) as Shader
	var brow_stencil_shader: Shader = ResourceLoader.load(BROW_STENCIL_SHADER_PATH) as Shader

	var sdf_tex: Texture2D = _get_cached_mask("tex_face_sdf.png")
	var makeup_tex: Texture2D = _get_cached_mask("tex_face_makeup_rgba.png")
	var lip_detail_tex: Texture2D = _get_cached_mask("tex_lip_detail_rgba.png")
	var face_features_tex: Texture2D = _get_cached_mask("tex_face_features_atlas.png")
	var zones_tex: Texture2D = _get_cached_mask("tex_body_zones_mask.png")
	var skin_mask_tex: Texture2D = _get_cached_mask("tex_body_skin_mask.png")
	var clean_skin_tex: Texture2D = _get_cached_mask("tex_body_clean_skin.png")
	var under_tops_tex: Texture2D = _get_cached_mask("tex_under_tops_atlas.png")
	var under_bottoms_tex: Texture2D = _get_cached_mask("tex_under_bottoms_atlas.png")
	var under_bikini_tex: Texture2D = _get_cached_mask("tex_under_string_bikini_rgba.png")
	var iris_mask_tex: Texture2D = _get_cached_mask("tex_iris_mask_rgba.png")
	var brow_styles_tex: Texture2D = _get_cached_mask("tex_brow_styles_rgba.png")

	_face_mats.clear()
	_outline_face_mats.clear()
	_body_mats.clear()
	_outline_body_mats.clear()
	_iris_mats.clear()
	_eyelash_mats.clear()
	_stencil_brow_mats.clear()

	for mi: MeshInstance3D in appearance.get_mesh_instances():
		if mi.mesh == null:
			continue
		var mesh_name_l: String = mi.name.to_lower()
		for surf_i: int in range(mi.mesh.get_surface_count()):
			var orig_mat: Material = mi.mesh.surface_get_material(surf_i)
			var mat_name: String = orig_mat.resource_name if orig_mat != null else ""
			var mat_name_l: String = mat_name.to_lower()
			var imported_tex: Texture2D = null
			if orig_mat is BaseMaterial3D:
				imported_tex = (orig_mat as BaseMaterial3D).albedo_texture

			if mat_name_l.contains("iris") and iris_shader != null and iris_mask_tex != null:
				var im: ShaderMaterial = ShaderMaterial.new()
				im.shader = iris_shader
				if imported_tex != null:
					im.set_shader_parameter("albedo_tex", imported_tex)
				im.set_shader_parameter("iris_mask_tex", iris_mask_tex)
				mi.set_surface_override_material(surf_i, im)
				_iris_mats.append(im)
				continue

			var is_eye_or_detail: bool = (
				mat_name_l.contains("eye")
				or mat_name_l.contains("iris")
				or mat_name_l.contains("brow")
				or mat_name_l.contains("lash")
				or mat_name_l.contains("mouth")
				or mat_name_l.contains("highlight")
				or mat_name_l.contains("white")
				or mat_name_l.contains("line")
				or mat_name_l.contains("sweat")
			)

			if mat_name_l.contains("white") and sclera_shader != null:
				var scm: ShaderMaterial = ShaderMaterial.new()
				scm.shader = sclera_shader
				if imported_tex != null:
					scm.set_shader_parameter("albedo_tex", imported_tex)
				mi.set_surface_override_material(surf_i, scm)
				continue

			if (mat_name_l.contains("lash") or mat_name_l.contains("eyeline")) and eyelash_shader != null:
				var elm: ShaderMaterial = ShaderMaterial.new()
				elm.shader = eyelash_shader
				if imported_tex != null:
					elm.set_shader_parameter("albedo_tex", imported_tex)
				mi.set_surface_override_material(surf_i, elm)
				_eyelash_mats.append(elm)
				continue

			if is_eye_or_detail:
				if orig_mat is BaseMaterial3D:
					var clean_detail: BaseMaterial3D = (orig_mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					clean_detail.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					clean_detail.vertex_color_use_as_albedo = false
					if mat_name_l.contains("extra"):
						clean_detail.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						clean_detail.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
					elif mat_name_l.contains("white"):
						clean_detail.albedo_color = Color(0.93, 0.92, 0.95, 1.0)
					elif mat_name_l.contains("lash") or mat_name_l.contains("eyeline") or mat_name_l.contains("line"):
						clean_detail.albedo_color = Color(0.09, 0.05, 0.07, 1.0)
					elif mat_name_l.contains("mouth"):
						clean_detail.albedo_texture = null
						clean_detail.albedo_color = Color(0.32, 0.15, 0.17, 1.0)
					elif mat_name_l.contains("brow") and brow_styles_tex != null:
						clean_detail.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						clean_detail.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
					mi.set_surface_override_material(surf_i, clean_detail)
			elif mat_name_l.contains("face") or (mesh_name_l.contains("face") and not is_eye_or_detail):
				var fm: ShaderMaterial = ShaderMaterial.new()
				fm.shader = uber_shader
				if imported_tex != null:
					fm.set_shader_parameter("albedo_tex", imported_tex)
				fm.set_shader_parameter("is_face_sdf", sdf_tex != null)
				if sdf_tex != null:
					fm.set_shader_parameter("face_sdf_tex", sdf_tex)
				fm.set_shader_parameter("use_makeup_mask", makeup_tex != null)
				if makeup_tex != null:
					fm.set_shader_parameter("face_makeup_tex", makeup_tex)
				fm.set_shader_parameter("use_lip_detail", lip_detail_tex != null)
				if lip_detail_tex != null:
					fm.set_shader_parameter("lip_detail_tex", lip_detail_tex)
				fm.set_shader_parameter("use_face_features", face_features_tex != null)
				if face_features_tex != null:
					fm.set_shader_parameter("face_features_atlas", face_features_tex)
				fm.set_shader_parameter("use_brow_mask", brow_styles_tex != null)
				if brow_styles_tex != null:
					fm.set_shader_parameter("brow_styles_tex", brow_styles_tex)

				var outline_face: ShaderMaterial = ShaderMaterial.new()
				outline_face.shader = outline_shader
				outline_face.set_shader_parameter("outline_width", 0.0013)
				_outline_face_mats.append(outline_face)

				# Forward+ transparent stencil-read brow overlay chained via next_pass
				if brow_stencil_shader != null and brow_styles_tex != null:
					var sbm: ShaderMaterial = ShaderMaterial.new()
					sbm.shader = brow_stencil_shader
					sbm.render_priority = -2 # before the landscape's plants with soft edges, which may stand in front of her
					sbm.set_shader_parameter("use_brow_mask", true)
					sbm.set_shader_parameter("brow_styles_tex", brow_styles_tex)
					sbm.set_shader_parameter("brow_style", 0)
					sbm.set_shader_parameter("overlay_alpha", 0.30)
					outline_face.next_pass = sbm
					_stencil_brow_mats.append(sbm)

				fm.next_pass = outline_face
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.set_surface_override_material(surf_i, fm)
				_face_mats.append(fm)
			elif mat_name_l.contains("body") or mat_name_l.contains("skin") or mesh_name_l.contains("body"):
				var bm: ShaderMaterial = ShaderMaterial.new()
				bm.shader = uber_shader
				var has_undergarments: bool = under_tops_tex != null and under_bottoms_tex != null
				if clean_skin_tex != null:
					bm.set_shader_parameter("albedo_tex", clean_skin_tex)
					bm.set_shader_parameter("use_skin_mask", false)
				else:
					if imported_tex != null:
						bm.set_shader_parameter("albedo_tex", imported_tex)
					bm.set_shader_parameter("use_skin_mask", skin_mask_tex != null)
					if skin_mask_tex != null:
						bm.set_shader_parameter("skin_mask_tex", skin_mask_tex)
				bm.set_shader_parameter("use_undergarments", has_undergarments)
				if has_undergarments:
					bm.set_shader_parameter("under_tops_atlas", under_tops_tex)
					bm.set_shader_parameter("under_bottoms_atlas", under_bottoms_tex)
					if under_bikini_tex != null:
						bm.set_shader_parameter("under_bikini_atlas", under_bikini_tex)
				bm.set_shader_parameter("use_body_zone_mask", zones_tex != null)
				if zones_tex != null:
					bm.set_shader_parameter("body_zones_tex", zones_tex)

				var outline_body: ShaderMaterial = ShaderMaterial.new()
				outline_body.shader = outline_shader
				outline_body.set_shader_parameter("outline_width", 0.0020)
				outline_body.set_shader_parameter("use_undergarments", has_undergarments)
				if has_undergarments:
					outline_body.set_shader_parameter("under_tops_atlas", under_tops_tex)
					outline_body.set_shader_parameter("under_bottoms_atlas", under_bottoms_tex)
					if under_bikini_tex != null:
						outline_body.set_shader_parameter("under_bikini_atlas", under_bikini_tex)
				outline_body.set_shader_parameter("use_body_zone_mask", zones_tex != null)
				if zones_tex != null:
					outline_body.set_shader_parameter("body_zones_tex", zones_tex)
				bm.next_pass = outline_body

				mi.set_surface_override_material(surf_i, bm)
				_body_mats.append(bm)
				_outline_body_mats.append(outline_body)


func set_sun_direction(light_forward_ws: Vector3) -> void:
	if light_forward_ws.length_squared() > 0.0001:
		_last_light_forward_ws = light_forward_ws.normalized()
	_sync_face_sdf_basis()


func get_face_crease_exclusion_sphere() -> Vector4:
	if not is_inside_tree():
		return Vector4(0.0, -99.0, 0.0, 0.0)
	if _head_attach != null and _head_attach.is_inside_tree():
		var face_ws: Vector3 = _head_attach.global_transform * Vector3(0.0, 0.055, -0.055)
		return Vector4(face_ws.x, face_ws.y, face_ws.z, 0.115)
	if _skeleton != null and _skeleton.is_inside_tree():
		var head_idx: int = _skeleton.find_bone("Head")
		if head_idx >= 0:
			var head_xform: Transform3D = _skeleton.global_transform * _skeleton.get_bone_global_pose(head_idx)
			var face_ws: Vector3 = head_xform * Vector3(0.0, 0.055, -0.055)
			return Vector4(face_ws.x, face_ws.y, face_ws.z, 0.115)
	return Vector4(0.0, -99.0, 0.0, 0.0)


func get_visual_bounds_y() -> Vector2:
	ensure_initialized()
	var sole_y: float = 0.0
	var crown_y: float = current_profile.height_meters if current_profile != null else 1.63
	if _skeleton != null:
		var head_idx: int = _skeleton.find_bone("Head")
		if head_idx >= 0:
			var head_y: float = appearance.get_bone_global_pose_sync(head_idx).origin.y
			crown_y = maxf(crown_y, head_y + 0.22)
	var inv_root: Transform3D = global_transform.affine_inverse() if is_inside_tree() else Transform3D.IDENTITY
	for holder: Node3D in [_scalp_slot, _bangs_slot, _back_slot]:
		if holder == null:
			continue
		var stack: Array[Node] = [holder]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D:
				var mi: MeshInstance3D = n as MeshInstance3D
				if mi.mesh != null and mi.is_inside_tree():
					var aabb: AABB = mi.get_aabb()
					var to_local: Transform3D = inv_root * mi.global_transform
					for ci: int in range(8):
						var corner: Vector3 = to_local * aabb.get_endpoint(ci)
						crown_y = maxf(crown_y, corner.y)
			for ch: Node in n.get_children():
				stack.append(ch)
	return Vector2(sole_y, crown_y)


func _sync_face_sdf_basis() -> void:
	if _face_mats.is_empty():
		return
	var basis_src: Basis = _head_attach.global_transform.basis if _head_attach != null and _head_attach.is_inside_tree() else global_transform.basis
	var fwd: Vector3 = (-basis_src.z).normalized()
	var right: Vector3 = basis_src.x.normalized()
	var sun_r_dot: float = clampf(right.dot(-_last_light_forward_ws), -1.0, 1.0)
	for fm: ShaderMaterial in _face_mats:
		fm.set_shader_parameter("head_forward_ws", fwd)
		fm.set_shader_parameter("head_right_ws", right)
		fm.set_shader_parameter("sun_right_dot", sun_r_dot)


static func _get_cached_mask(filename: String) -> Texture2D:
	if _shared_mask_cache.has(filename):
		return _shared_mask_cache[filename] as Texture2D
	var res_path: String = MASK_DIR.path_join(filename)
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img: Image = Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_shared_mask_cache[filename] = tex
	return tex


# =============================================================================
# Milestone 2: 99-Bone Cloth-Cage SpringBoneSimulator3D & 13-Slot Modular Outfitting
# =============================================================================
func _setup_cloth_cage_simulator() -> void:
	if _skeleton == null:
		return
	if cloth_physics_config == null:
		cloth_physics_config = ClothMaterialPhysicsConfig.load_active_config()
	if not cloth_physics_config.changed.is_connected(_on_cloth_physics_config_changed):
		cloth_physics_config.changed.connect(_on_cloth_physics_config_changed)

	# Option P3 120 Hz Material-Compliance Cloth Physics Modifier (owns all 11 cloth-cage chains)
	_layered_cloth_mod = LayeredClothPhysicsModifier3D.new()
	_layered_cloth_mod.name = "LayeredClothPhysicsModifier"
	_layered_cloth_mod.cloth_physics_config = cloth_physics_config
	_layered_cloth_mod.debug_draw_collision_shells = debug_draw_collision_shells
	_layered_cloth_mod.active = false
	_layered_cloth_mod.set_meta("logic_enabled", false)
	_skeleton.add_child(_layered_cloth_mod)
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("register_spring_simulator"):
		gm.call("register_spring_simulator", _layered_cloth_mod)

	# Legacy SpringBoneSimulator3D shell kept inactive so LayeredClothPhysicsModifier3D drives all 4 links cleanly
	_cloth_cage_sim = SpringBoneSimulator3D.new()
	_cloth_cage_sim.name = "ClothCageSpringSimulator"
	_cloth_cage_sim.active = false
	_cloth_cage_sim.set_meta("logic_enabled", false)
	_cloth_cage_sim.set_meta("chain_names", PackedStringArray())
	_skeleton.add_child(_cloth_cage_sim)


func _on_cloth_physics_config_changed() -> void:
	_sync_material_flutter_scales()


func _sync_material_flutter_scales() -> void:
	var cfg: ClothMaterialPhysicsConfig = get_cloth_physics_config()
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb == null:
		return
	var has_mid: bool = not String(_equipped_wardrobe_ids.get("MID_TOP", &"")).is_empty() and (_equipped_wardrobe_ids.get("MID_TOP", &"") != &"none")
	var has_bot: bool = not String(_equipped_wardrobe_ids.get("BOTTOM", &"")).is_empty() and (_equipped_wardrobe_ids.get("BOTTOM", &"") != &"none")
	var has_out: bool = not String(_equipped_wardrobe_ids.get("OUTER_COAT", &"")).is_empty() and (_equipped_wardrobe_ids.get("OUTER_COAT", &"") != &"none")
	var has_inn: bool = not String(_equipped_wardrobe_ids.get("INNER_TOP", &"")).is_empty() and (_equipped_wardrobe_ids.get("INNER_TOP", &"") != &"none")
	var has_sho: bool = not String(_equipped_wardrobe_ids.get("SHOES", &"")).is_empty() and (_equipped_wardrobe_ids.get("SHOES", &"") != &"none")

	for sk: Variant in _wardrobe_slot_mats.keys():
		var sk_s: String = String(sk)
		var eq_id: StringName = _equipped_wardrobe_ids.get(sk_s, &"") as StringName
		if eq_id.is_empty() or eq_id == &"none":
			continue
		var gdata: GarmentData = wdb.call("get_garment", eq_id) as GarmentData
		if gdata == null:
			continue
		var eff_fc: int = current_profile.resolve_effective_fabric(eq_id, gdata) if current_profile != null else int(gdata.fabric_class)
		var mp: Dictionary = cfg.get_class_params(eff_fc)
		var fscale: float = float(mp["gpu_flutter_scale"])
		# Pillar 3: Covered-layer flutter suppression (eliminates blouse-through-corset & legwear-through-skirt flicker)
		if sk_s == "INNER_TOP" and (has_mid or has_bot or has_out):
			fscale = 0.0
		elif sk_s == "LEGWEAR" and (has_bot or has_sho):
			fscale = 0.0
		elif sk_s == "MID_TOP" and (has_out or has_inn):
			fscale = minf(fscale, 0.10)
		var mats: Array = _wardrobe_slot_mats[sk] as Array
		for m: Variant in mats:
			if m is ShaderMaterial:
				var smat: ShaderMaterial = m as ShaderMaterial
				smat.set_shader_parameter("material_flutter_scale", fscale)
				smat.set_shader_parameter("garment_layer_tier", gdata.layer_tier)
				if smat.next_pass is ShaderMaterial:
					var np: ShaderMaterial = smat.next_pass as ShaderMaterial
					np.set_shader_parameter("material_flutter_scale", fscale)
					np.set_shader_parameter("garment_layer_tier", gdata.layer_tier)


func _configure_cloth_cage_chains(requested_chains: PackedStringArray, min_float_grav: float) -> void:
	if _cloth_cage_sim == null or not is_instance_valid(_cloth_cage_sim) or _skeleton == null:
		return
	var req_set: Dictionary = {}
	for ch: String in requested_chains:
		req_set[ch] = true

	var ordered: PackedStringArray = PackedStringArray()
	for pref: String in CLOTH_CHAIN_PRIORITY:
		if req_set.has(pref):
			ordered.append(pref)
			if ordered.size() >= MAX_ACTIVE_CLOTH_CHAINS:
				break

	var registered: PackedStringArray = PackedStringArray()
	_cloth_cage_sim.setting_count = 0
	var setting_idx: int = 0
	for prefix: String in ordered:
		var root_b: int = _skeleton.find_bone(prefix + "_01")
		# 2-link stride chain (_01 -> _02 = 2 simulated joints per chain; _03/_04 ride smoothly as children)
		var end_b: int = _skeleton.find_bone(prefix + "_02")
		if root_b < 0 or end_b < 0:
			continue
		var is_cape: bool = prefix.begins_with("Cape_")
		_cloth_cage_sim.setting_count = setting_idx + 1
		_cloth_cage_sim.set_root_bone(setting_idx, root_b)
		_cloth_cage_sim.set_end_bone(setting_idx, end_b)
		_cloth_cage_sim.set_extend_end_bone(setting_idx, true)
		_cloth_cage_sim.set_end_bone_length(setting_idx, 0.22)
		_cloth_cage_sim.set_stiffness(setting_idx, 0.24 if is_cape else 0.36)
		_cloth_cage_sim.set_drag(setting_idx, 0.28 if is_cape else 0.34)
		_cloth_cage_sim.set_gravity(setting_idx, 0.55 if is_cape else 0.72)
		_cloth_cage_sim.set_gravity_direction(setting_idx, Vector3(0.0, -1.0, 0.0))
		_cloth_cage_sim.set_radius(setting_idx, 0.035)
		_cloth_cage_sim.set_enable_all_child_collisions(setting_idx, true)
		registered.append(prefix)
		setting_idx += 1

	var enabled: bool = not registered.is_empty()
	_cloth_cage_sim.set_meta("chain_names", registered)
	_cloth_cage_sim.set_meta("float_gravity_scale", min_float_grav)
	_cloth_cage_sim.set_meta("logic_enabled", enabled)
	_cloth_cage_sim.active = enabled
	if enabled:
		_cloth_cage_sim.reset()
	# Clear stale poses on any unregistered cloth cage bones (including when switching from cape+skirt to skirt-only)
	for prefix_all: String in CLOTH_CHAIN_PRIORITY:
		if not registered.has(prefix_all):
			for k: int in range(1, 5):
				var bidx: int = _skeleton.find_bone("%s_%02d" % [prefix_all, k])
				if bidx >= 0:
					_skeleton.reset_bone_pose(bidx)


func _load_socket_transforms() -> void:
	if _socket_transforms_loaded:
		return
	_socket_transforms_loaded = true
	# Safe deterministic fallbacks when socket_transforms.json hasn't been baked yet
	_socket_transforms_cache = {
		"headpiece": {"pos": [0.0, 0.145, 0.0], "rot_deg": [0.0, 0.0, 0.0]},
		"eyewear_eyes": {"pos": [0.0, 0.052, -0.092], "rot_deg": [0.0, 0.0, 0.0]},
		"eyewear_perched": {"pos": [0.0, 0.128, -0.082], "rot_deg": [-24.0, 0.0, 0.0]},
		"earring_l": {"pos": [0.072, 0.025, 0.004], "rot_deg": [0.0, 0.0, 0.0]},
		"earring_r": {"pos": [-0.072, 0.025, 0.004], "rot_deg": [0.0, 0.0, 0.0]},
		"wrist_l": {"pos": [0.0, 0.195, 0.0], "rot_deg": [0.0, 0.0, 0.0]},
		"wrist_r": {"pos": [0.0, 0.195, 0.0], "rot_deg": [0.0, 0.0, 0.0]},
		"ring_l": {"pos": [0.0, 0.018, 0.0], "rot_deg": [0.0, 0.0, 0.0]},
		"ring_r": {"pos": [0.0, 0.018, 0.0], "rot_deg": [0.0, 0.0, 0.0]},
		"neck_choker": {"pos": [0.0, 0.034, -0.013], "rot_deg": [0.0, 0.0, 0.0]},
		"neck_pendant": {"pos": [0.0, 0.073, 0.017], "rot_deg": [0.0, 0.0, 0.0]},
		"weapon_grip_r": {"pos": [0.0, 0.065, 0.0], "rot_deg": [0.0, 0.0, 0.0]},
		"weapon_grip_l": {"pos": [0.0, 0.065, 0.0], "rot_deg": [0.0, 0.0, 0.0]},
		"back_holster": {"pos": [0.0, 0.045, 0.14], "rot_deg": [-8.0, 0.0, 26.0]},
	}
	if FileAccess.file_exists(SOCKET_TRANSFORMS_JSON):
		var f: FileAccess = FileAccess.open(SOCKET_TRANSFORMS_JSON, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				var pd: Dictionary = parsed as Dictionary
				var src_map: Dictionary = pd["sockets"] as Dictionary if (pd.has("sockets") and pd["sockets"] is Dictionary) else pd
				for k: Variant in src_map.keys():
					_socket_transforms_cache[String(k)] = src_map[k]


func _get_socket_transform(socket_key: String) -> Transform3D:
	_load_socket_transforms()
	var entry: Variant = _socket_transforms_cache.get(socket_key, null)
	if not (entry is Dictionary):
		return Transform3D.IDENTITY
	var d: Dictionary = entry as Dictionary
	var pos_arr: Array = d.get("position", d.get("pos", [0.0, 0.0, 0.0])) as Array
	var p: Vector3 = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2])) if pos_arr.size() >= 3 else Vector3.ZERO
	var q_arr: Variant = d.get("quaternion", null)
	if q_arr is Array and (q_arr as Array).size() >= 4:
		var qa: Array = q_arr as Array
		var q: Quaternion = Quaternion(float(qa[0]), float(qa[1]), float(qa[2]), float(qa[3])).normalized()
		return Transform3D(Basis(q), p)
	var rot_arr: Array = d.get("euler_deg", d.get("rot_deg", d.get("rotation_deg", [0.0, 0.0, 0.0]))) as Array
	var r: Vector3 = Vector3(float(rot_arr[0]), float(rot_arr[1]), float(rot_arr[2])) if rot_arr.size() >= 3 else Vector3.ZERO
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z))), p)


func equip_wardrobe_from_profile(profile: PrincessProfile, force_reload: bool = false, proportions_already_applied: bool = false) -> void:
	if profile == null or _skeleton == null:
		return
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb == null:
		return
	profile.sanitize_unknown_wardrobe_items(wdb)

	var needs_rebuild: bool = force_reload
	if not needs_rebuild:
		for sk: String in GarmentData.SLOT_KEYS:
			var desired: StringName = profile.get_equipped_item(sk)
			if _equipped_wardrobe_ids.get(sk, &"") != desired:
				needs_rebuild = true
				break
			if not desired.is_empty() and desired != &"none":
				var gd_chk: GarmentData = wdb.call("get_garment", desired) as GarmentData
				if gd_chk != null and int(_equipped_wardrobe_fabrics.get(sk, -99)) != profile.resolve_effective_fabric(desired, gd_chk):
					needs_rebuild = true
					break

	if needs_rebuild:
		_clear_all_wardrobe_slots()
		for sk: String in GarmentData.SLOT_KEYS:
			var item_id: StringName = profile.get_equipped_item(sk)
			_equipped_wardrobe_ids[sk] = item_id
			if item_id.is_empty() or item_id == &"none":
				_equipped_wardrobe_fabrics.erase(sk)
				continue
			var gdata: GarmentData = wdb.call("get_garment", item_id) as GarmentData
			if gdata == null or not gdata.is_valid():
				continue
			_equipped_wardrobe_fabrics[sk] = profile.resolve_effective_fabric(item_id, gdata)
			var pal: PackedColorArray = profile.get_slot_palette(sk, gdata.default_palette)
			if GarmentData.is_socket_slot(gdata.slot):
				_mount_socket_garment(sk, gdata, pal, profile)
			else:
				_mount_skinned_garment(sk, gdata, pal, profile)
		# Re-apply body proportions & morphs so newly mounted skinned garments match height/morphs immediately
		if proportions_already_applied:
			appearance.apply_morphs_only(profile)
		else:
			appearance.apply_profile(profile)
	else:
		# Live-update palettes, patterns/sparkle, and socket placement transforms without reloading .glbs
		for sk: String in GarmentData.SLOT_KEYS:
			var item_id: StringName = profile.get_equipped_item(sk)
			if item_id.is_empty() or item_id == &"none":
				continue
			var gdata: GarmentData = wdb.call("get_garment", item_id) as GarmentData
			if gdata == null:
				continue
			var pal: PackedColorArray = profile.get_slot_palette(sk, gdata.default_palette)
			update_wardrobe_slot_palette(sk, pal)
			update_wardrobe_slot_style(
				sk,
				profile.resolve_effective_pattern(item_id, gdata),
				profile.resolve_pattern_scale_float(item_id),
				profile.resolve_item_sparkle(item_id),
				gdata
			)
		_refresh_socket_placements(profile)

	_apply_wardrobe_tucks_and_zones(profile)
	var ac_w: PrincessAnimationController = get_animation_controller()
	set_quiver_mounted_posture((ac_w != null and ac_w.is_mounted_mode) or _mounted_env_active)


func _clear_all_wardrobe_slots() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	for sim: SpringBoneSimulator3D in _wardrobe_spring_simulators:
		if is_instance_valid(sim):
			if gm != null and gm.has_method("unregister_spring_simulator"):
				gm.call("unregister_spring_simulator", sim)
	_wardrobe_spring_simulators.clear()

	for sk: Variant in _wardrobe_skinned_nodes.keys():
		var arr: Array = _wardrobe_skinned_nodes[sk] as Array
		for n: Variant in arr:
			if n is MeshInstance3D and is_instance_valid(n):
				var mi: MeshInstance3D = n as MeshInstance3D
				appearance.unregister_garment_mesh(mi)
				if mi.get_parent() != null:
					mi.get_parent().remove_child(mi)
				mi.queue_free()
	_wardrobe_skinned_nodes.clear()

	for sk2: Variant in _wardrobe_socket_nodes.keys():
		var arr2: Array = _wardrobe_socket_nodes[sk2] as Array
		for n2: Variant in arr2:
			if n2 is Node3D and is_instance_valid(n2):
				var n3d: Node3D = n2 as Node3D
				if n3d.get_parent() != null:
					n3d.get_parent().remove_child(n3d)
				n3d.queue_free()
	_wardrobe_socket_nodes.clear()
	_wardrobe_slot_mats.clear()
	_equipped_wardrobe_fabrics.clear()
	_active_hat_compress = 0.0
	_active_hat_brim_y = 0.065


static var _shared_couture_cache: Dictionary = {}
static var _mirrored_mesh_cache: Dictionary = {}
var _hair_envelope_cache: Dictionary = {}


static func get_positive_winding_mirrored_mesh(src_mesh: Mesh) -> Mesh:
	if src_mesh == null:
		return null
	var key: int = src_mesh.get_instance_id()
	if _mirrored_mesh_cache.has(key):
		var cached: Variant = _mirrored_mesh_cache[key]
		if cached is Mesh and is_instance_valid(cached):
			return cached as Mesh
	var out_mesh: ArrayMesh = ArrayMesh.new()
	for si: int in range(src_mesh.get_surface_count()):
		var arrs: Array = src_mesh.surface_get_arrays(si).duplicate(true)
		if arrs.size() <= Mesh.ARRAY_VERTEX:
			continue
		var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
		for vi: int in range(verts.size()):
			var v: Vector3 = verts[vi]
			verts[vi] = Vector3(-v.x, v.y, v.z)
		arrs[Mesh.ARRAY_VERTEX] = verts

		if arrs[Mesh.ARRAY_NORMAL] is PackedVector3Array:
			var norms: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL] as PackedVector3Array
			for ni: int in range(norms.size()):
				var n: Vector3 = norms[ni]
				norms[ni] = Vector3(-n.x, n.y, n.z)
			arrs[Mesh.ARRAY_NORMAL] = norms

		if arrs[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
			var tangs: PackedFloat32Array = arrs[Mesh.ARRAY_TANGENT] as PackedFloat32Array
			var t_cnt: int = tangs.size() / 4
			for ti: int in range(t_cnt):
				var b4: int = ti * 4
				tangs[b4] = -tangs[b4]
				tangs[b4 + 3] = -tangs[b4 + 3]
			arrs[Mesh.ARRAY_TANGENT] = tangs

		if arrs[Mesh.ARRAY_INDEX] is PackedInt32Array:
			var idxs: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] as PackedInt32Array
			var tri_cnt: int = idxs.size() / 3
			for k: int in range(tri_cnt):
				var i3: int = k * 3
				var tmp: int = idxs[i3 + 1]
				idxs[i3 + 1] = idxs[i3 + 2]
				idxs[i3 + 2] = tmp
			arrs[Mesh.ARRAY_INDEX] = idxs
		else:
			var v_tri_cnt: int = verts.size() / 3
			for k2: int in range(v_tri_cnt):
				var b3: int = k2 * 3
				var tmp_v: Vector3 = verts[b3 + 1]
				verts[b3 + 1] = verts[b3 + 2]
				verts[b3 + 2] = tmp_v
			arrs[Mesh.ARRAY_VERTEX] = verts

		var prim: Mesh.PrimitiveType = Mesh.PRIMITIVE_TRIANGLES
		if src_mesh is ArrayMesh:
			prim = (src_mesh as ArrayMesh).surface_get_primitive_type(si)
		out_mesh.add_surface_from_arrays(prim, arrs)
		var surf_mat: Material = src_mesh.surface_get_material(si)
		if surf_mat != null:
			out_mesh.surface_set_material(si, surf_mat)
		if src_mesh is ArrayMesh:
			out_mesh.surface_set_name(si, (src_mesh as ArrayMesh).surface_get_name(si))
	_mirrored_mesh_cache[key] = out_mesh
	return out_mesh


static func apply_positive_winding_mirror_to_node(root_node: Node3D) -> void:
	if root_node == null:
		return
	var st: Array[Node] = [root_node]
	while not st.is_empty():
		var cur: Node = st.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null:
				mi.mesh = get_positive_winding_mirrored_mesh(mi.mesh)
			if mi.skin != null:
				var dskin: Skin = mi.skin.duplicate() as Skin
				for bi: int in range(dskin.get_bind_count()):
					var bp: Transform3D = dskin.get_bind_pose(bi)
					bp.origin.x = -bp.origin.x
					bp.basis.x.y = -bp.basis.x.y
					bp.basis.x.z = -bp.basis.x.z
					bp.basis.y.x = -bp.basis.y.x
					bp.basis.z.x = -bp.basis.z.x
					dskin.set_bind_pose(bi, bp)
				mi.skin = dskin
		elif cur is Skeleton3D:
			var skel: Skeleton3D = cur as Skeleton3D
			for sbi: int in range(skel.get_bone_count()):
				var rest_xf: Transform3D = skel.get_bone_rest(sbi)
				rest_xf.origin.x = -rest_xf.origin.x
				rest_xf.basis.x.y = -rest_xf.basis.x.y
				rest_xf.basis.x.z = -rest_xf.basis.x.z
				rest_xf.basis.y.x = -rest_xf.basis.y.x
				rest_xf.basis.z.x = -rest_xf.basis.z.x
				skel.set_bone_rest(sbi, rest_xf)
				skel.reset_bone_pose(sbi)
		for ch: Node in cur.get_children():
			st.append(ch)


static func _get_cached_couture_tex(filename: String) -> Texture2D:
	if _shared_couture_cache.has(filename):
		return _shared_couture_cache[filename] as Texture2D
	var res_path: String = COUTURE_TEX_DIR.path_join(filename)
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img: Image = Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_shared_couture_cache[filename] = tex
	return tex


static func _get_cached_shader(res_path: String) -> Shader:
	if _shared_couture_cache.has(res_path):
		return _shared_couture_cache[res_path] as Shader
	var sh: Shader = ResourceLoader.load(res_path) as Shader
	if sh != null:
		_shared_couture_cache[res_path] = sh
	return sh


## Neutral stand-in for tex_couture_ilm_ao_rgba.png, whose pleats and seams read as ribs on a shoe.
static func _get_flat_couture_ilm() -> Texture2D:
	if not _shared_couture_cache.has("flat_ilm"):
		var img: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.5, 1.0, 0.65, 0.0))
		_shared_couture_cache["flat_ilm"] = ImageTexture.create_from_image(img)
	return _shared_couture_cache["flat_ilm"] as Texture2D


static func build_couture_garment_material(
	gdata: GarmentData,
	pal: PackedColorArray,
	is_metal_hint: bool,
	is_sheer_hint: bool,
	rim_intensity: float = 0.36,
	rim_color: Color = Color(1.0, 0.94, 0.84, 1.0),
	sh_depth: float = 0.72,
	sh_color: Color = Color(0.84, 0.62, 0.70, 1.0),
	dapple_int: float = 0.0,
	dapple_off: float = 0.0,
	twilight_mode: bool = false,
	hemi_sky: Color = Color(0.95, 0.96, 1.0, 1.0),
	hemi_ground: Color = Color(0.86, 0.76, 0.72, 1.0),
	has_mixed_sheer_surfaces: bool = false,
	override_fabric_class: int = -1,
	override_pattern_id: int = -1,
	pattern_scale: float = 1.0,
	sparkle_enabled: bool = false,
	jewel_mats: Vector3i = Vector3i(-1, -1, -1)
) -> ShaderMaterial:
	var p0: Color = pal[0] if pal.size() > 0 else Color(0.86, 0.22, 0.36, 1.0)
	var p1: Color = pal[1] if pal.size() > 1 else Color(0.97, 0.94, 0.89, 1.0)
	var p2: Color = pal[2] if pal.size() > 2 else Color(0.92, 0.75, 0.30, 1.0)
	var flip_v: bool = not GarmentData.is_socket_slot(gdata.slot)
	var fclass: int = clampi(override_fabric_class, 0, 5) if override_fabric_class >= 0 else int(gdata.fabric_class)
	var pat_id: int = clampi(override_pattern_id, 0, 9) if override_pattern_id >= 0 else clampi(gdata.pattern_id, 0, 9)
	var id_l: String = String(gdata.id).to_lower()
	var is_shoe: bool = gdata.slot == GarmentData.GarmentSlot.SHOES
	var is_leg_or_shoe: bool = (gdata.slot == GarmentData.GarmentSlot.LEGWEAR or is_shoe)
	if is_shoe and not is_metal_hint and fclass == int(GarmentData.FabricMaterialClass.FORGED_PLATE_METAL) and fclass == int(gdata.fabric_class):
		# The boot under the plates, which have a metal surface of their own. Also when a card or a style names the shoe's own class.
		fclass = int(GarmentData.FabricMaterialClass.SUPPLE_LEATHER)

	var filigree_tex: Texture2D = _get_cached_couture_tex("tex_couture_filigree_lace_rgba.png")
	var ilm_tex: Texture2D = _get_flat_couture_ilm() if is_shoe else _get_cached_couture_tex("tex_couture_ilm_ao_rgba.png")

	# Class 5: GLASS_ORGANZA_LACE -> noise-free translucent organza & Chantilly lace shader.
	# On mixed-surface garments (e.g. mat_cloth bloomers/socks + mat_sheer lace cuffs), keep mat_cloth/mat_metal opaque unless player explicitly selected Fairy Sheer!
	var use_translucent_pass: bool = is_sheer_hint or (
		fclass == int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE)
		and ((not has_mixed_sheer_surfaces) or override_fabric_class == int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE))
		and (not is_metal_hint)
	)
	if use_translucent_pass:
		var trans_shader: Shader = _get_cached_shader(CLOTH_TRANSLUCENT_SHADER_PATH)
		if trans_shader != null:
			var tmat: ShaderMaterial = ShaderMaterial.new()
			tmat.shader = trans_shader
			var is_lace: bool = (pat_id == 2)
			tmat.set_shader_parameter("use_uv2_palette", true)
			tmat.set_shader_parameter("invert_uv2_y", flip_v)
			tmat.set_shader_parameter("invert_flutter_v", flip_v)
			tmat.set_shader_parameter("primary_color", p0)
			tmat.set_shader_parameter("secondary_color", p1)
			tmat.set_shader_parameter("trim_color", p2)
			tmat.set_shader_parameter("garment_pattern_id", pat_id)
			tmat.set_shader_parameter("garment_pattern_scale", pattern_scale)
			tmat.set_shader_parameter("couture_glint_intensity", 1.18 if sparkle_enabled else 0.0)
			tmat.set_shader_parameter("is_lace_mode", is_lace)
			tmat.set_shader_parameter("use_couture_atlas", filigree_tex != null)
			if filigree_tex != null:
				tmat.set_shader_parameter("couture_filigree_lace_tex", filigree_tex)
			if ilm_tex != null:
				tmat.set_shader_parameter("couture_ilm_ao_tex", ilm_tex)
			if gdata.slot == GarmentData.GarmentSlot.EYEWEAR:
				tmat.set_shader_parameter("is_eyewear_lens", true)
				tmat.set_shader_parameter("base_opacity", 0.14)
				tmat.set_shader_parameter("fresnel_opacity_boost", 0.16)
				tmat.set_shader_parameter("filigree_intensity", 0.0)
				tmat.set_shader_parameter("pearl_sheen_intensity", 0.15)
			elif is_lace:
				tmat.set_shader_parameter("base_opacity", 0.34)
				tmat.set_shader_parameter("fresnel_opacity_boost", 0.28)
				tmat.set_shader_parameter("filigree_intensity", 0.45 if is_leg_or_shoe else 0.72)
				tmat.set_shader_parameter("couture_uv_scale", Vector2(2.2, 2.2))
				tmat.set_shader_parameter("pearl_sheen_intensity", 0.55)
			else:
				tmat.set_shader_parameter("base_opacity", 0.30)
				tmat.set_shader_parameter("fresnel_opacity_boost", 0.38)
				tmat.set_shader_parameter("filigree_intensity", 0.0 if is_leg_or_shoe else 0.92)
				tmat.set_shader_parameter("couture_uv_scale", Vector2(1.4, 1.4))
				tmat.set_shader_parameter("pearl_sheen_intensity", 0.86)
			tmat.set_shader_parameter("wind_flutter_strength", gdata.wind_flutter_strength)
			tmat.set_shader_parameter("backlight_rim_intensity", rim_intensity)
			tmat.set_shader_parameter("backlight_rim_color", rim_color)
			tmat.set_shader_parameter("shadow_depth", clampf(sh_depth, 0.2, 1.2))
			tmat.set_shader_parameter("shadow_color", sh_color)
			return tmat

	var uber_shader: Shader = _get_cached_shader(UBER_SHADER_PATH)
	var outline_shader: Shader = _get_cached_shader(OUTLINE_SHADER_PATH)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = uber_shader
	mat.set_shader_parameter("use_uv2_palette", true)
	mat.set_shader_parameter("invert_uv2_y", flip_v)
	mat.set_shader_parameter("invert_flutter_v", flip_v)
	mat.set_shader_parameter("primary_color", p0)
	mat.set_shader_parameter("secondary_color", p1)
	mat.set_shader_parameter("trim_color", p2)
	mat.set_shader_parameter("garment_pattern_id", pat_id)
	mat.set_shader_parameter("garment_pattern_scale", pattern_scale)
	mat.set_shader_parameter("is_sheer_fabric", false)
	mat.set_shader_parameter("sheer_opacity", 1.0)
	mat.set_shader_parameter("wind_flutter_strength", gdata.wind_flutter_strength)
	mat.set_shader_parameter("use_couture_atlas", filigree_tex != null)
	if filigree_tex != null:
		mat.set_shader_parameter("couture_filigree_lace_tex", filigree_tex)
	if ilm_tex != null:
		mat.set_shader_parameter("couture_ilm_ao_tex", ilm_tex)
	mat.set_shader_parameter("use_couture_lace_scissor", false)
	mat.set_shader_parameter("use_couture_normal", false)
	mat.set_shader_parameter("use_couture_baked_ao", false)
	mat.set_shader_parameter("couture_uv_scale", Vector2(1.0, 1.0))
	mat.set_shader_parameter("smooth_shade_side", is_shoe)
	mat.set_shader_parameter("couture_weave_strength", 0.0 if (is_shoe or fclass == int(GarmentData.FabricMaterialClass.SUPPLE_LEATHER)) else 1.0)

	var use_metal_matcap: bool = (fclass == int(GarmentData.FabricMaterialClass.FORGED_PLATE_METAL)) or is_metal_hint or (override_fabric_class < 0 and gdata.use_matcap and not is_shoe)
	if use_metal_matcap:
		# Class 4: FORGED_PLATE_METAL — crisp metallic MatCap gleam + engraved filigree (0 on chainmaille)
		mat.set_shader_parameter("couture_style", 1)
		mat.set_shader_parameter("use_matcap", true)
		mat.set_shader_parameter("matcap_intensity", 0.85)
		mat.set_shader_parameter("cel_threshold", 0.08)
		mat.set_shader_parameter("cel_softness", 0.018)
		mat.set_shader_parameter("couture_filigree_intensity", 0.0 if (pat_id == 3 or is_shoe) else 0.72)
		mat.set_shader_parameter("couture_damask_intensity", 0.0)
		mat.set_shader_parameter("couture_silk_sheen", 0.35)
		mat.set_shader_parameter("couture_velvet_fuzz", 0.0)
		mat.set_shader_parameter("couture_ink_intensity", 0.0 if is_shoe else 0.18)
		mat.set_shader_parameter("couture_glint_intensity", 0.35)
	elif fclass == int(GarmentData.FabricMaterialClass.ROYAL_BROCADE):
		# Class 1: ROYAL_BROCADE — Option B tailored Rose-Damask Jacquard + filigree + silk sheen + Gold MatCap on trim
		mat.set_shader_parameter("couture_style", 1)
		mat.set_shader_parameter("use_matcap", false)
		mat.set_shader_parameter("matcap_intensity", 0.0)
		mat.set_shader_parameter("cel_threshold", 0.06)
		mat.set_shader_parameter("cel_softness", 0.035)
		mat.set_shader_parameter("couture_damask_intensity", 0.98)
		mat.set_shader_parameter("couture_filigree_intensity", 0.94)
		mat.set_shader_parameter("couture_silk_sheen", 0.85)
		mat.set_shader_parameter("couture_velvet_fuzz", 0.14)
		mat.set_shader_parameter("couture_ink_intensity", 0.0 if is_shoe else 0.24)
		mat.set_shader_parameter("couture_glint_intensity", 0.12)
		var brocade_norm: Texture2D = _get_cached_couture_tex("tex_couture_brocade_normal.png")
		if brocade_norm != null:
			mat.set_shader_parameter("use_couture_normal", true)
			mat.set_shader_parameter("couture_normal_tex", brocade_norm)
			mat.set_shader_parameter("couture_normal_depth", 0.88)
	elif fclass == int(GarmentData.FabricMaterialClass.PLUSH_VELVET_DRAPE):
		# Class 2: PLUSH_VELVET_DRAPE — Option C gravity-draped fold normal & crevice AO + grazing velvet fuzz + arcane glints
		var is_arcane: bool = id_l.contains("arcane") or id_l.contains("starlight") or id_l.contains("celestial")
		mat.set_shader_parameter("couture_style", 2)
		mat.set_shader_parameter("use_matcap", false)
		mat.set_shader_parameter("matcap_intensity", 0.0)
		mat.set_shader_parameter("cel_threshold", 0.05)
		mat.set_shader_parameter("cel_softness", 0.11)
		mat.set_shader_parameter("couture_velvet_fuzz", 0.92)
		mat.set_shader_parameter("couture_damask_intensity", 0.0 if is_leg_or_shoe else 0.45)
		mat.set_shader_parameter("couture_filigree_intensity", 0.0 if is_leg_or_shoe else 0.82)
		mat.set_shader_parameter("couture_silk_sheen", 0.40)
		mat.set_shader_parameter("couture_ink_intensity", 0.0 if is_leg_or_shoe else 0.22)
		mat.set_shader_parameter("couture_glint_intensity", 0.95 if is_arcane else 0.15)
		if not is_leg_or_shoe:
			var drape_norm: Texture2D = _get_cached_couture_tex("tex_couture_drape_normal.png")
			if drape_norm != null:
				mat.set_shader_parameter("use_couture_normal", true)
				mat.set_shader_parameter("couture_normal_tex", drape_norm)
				mat.set_shader_parameter("couture_normal_depth", 0.95)
			var drape_ao: Texture2D = _get_cached_couture_tex("tex_couture_drape_ao.png")
			if drape_ao != null:
				mat.set_shader_parameter("use_couture_baked_ao", true)
				mat.set_shader_parameter("couture_baked_ao_tex", drape_ao)
	elif fclass == int(GarmentData.FabricMaterialClass.SUPPLE_LEATHER):
		# Class 3: SUPPLE_LEATHER — clean satin leather grain, subtle seam ink, Gold/Brass MatCap strictly on UV2 buckles
		mat.set_shader_parameter("couture_style", 1)
		mat.set_shader_parameter("use_matcap", false)
		mat.set_shader_parameter("matcap_intensity", 0.0)
		mat.set_shader_parameter("cel_threshold", 0.06)
		mat.set_shader_parameter("cel_softness", 0.045)
		mat.set_shader_parameter("couture_damask_intensity", 0.0)
		mat.set_shader_parameter("couture_filigree_intensity", 0.0)
		mat.set_shader_parameter("couture_silk_sheen", 0.48)
		mat.set_shader_parameter("couture_velvet_fuzz", 0.18)
		mat.set_shader_parameter("couture_ink_intensity", 0.0 if is_leg_or_shoe else 0.26)
		mat.set_shader_parameter("couture_glint_intensity", 0.0)
	else:
		# Class 0: SILK_POPLIN — crisp anime silk/poplin; filigree/ink gated to 0 on clean hosiery & glossy satin shoes
		mat.set_shader_parameter("couture_style", 1)
		mat.set_shader_parameter("use_matcap", false)
		mat.set_shader_parameter("matcap_intensity", 0.0)
		mat.set_shader_parameter("cel_threshold", 0.06)
		mat.set_shader_parameter("cel_softness", 0.028)
		mat.set_shader_parameter("couture_damask_intensity", 0.0)
		mat.set_shader_parameter("couture_filigree_intensity", 0.0 if is_leg_or_shoe else 0.55)
		mat.set_shader_parameter("couture_silk_sheen", 0.95 if gdata.slot == GarmentData.GarmentSlot.SHOES else (0.45 if gdata.slot == GarmentData.GarmentSlot.LEGWEAR else 0.88))
		mat.set_shader_parameter("couture_velvet_fuzz", 0.0)
		mat.set_shader_parameter("couture_ink_intensity", 0.0 if is_leg_or_shoe else 0.20)
		mat.set_shader_parameter("couture_glint_intensity", 0.0)

	var is_jewel_slot: bool = GarmentData.is_jewelry_slot(gdata.slot)
	var eff_jmats: Vector3i = jewel_mats if jewel_mats.x >= 0 else PrincessProfile.resolve_default_jewel_mats(gdata)
	mat.set_shader_parameter("is_jewelry_mode", is_jewel_slot)
	mat.set_shader_parameter("jewel_zone_mats", eff_jmats)
	if is_jewel_slot:
		mat.set_shader_parameter("use_couture_atlas", false)
		mat.set_shader_parameter("use_couture_normal", false)
		mat.set_shader_parameter("use_couture_baked_ao", false)
		mat.set_shader_parameter("couture_filigree_intensity", 0.0)
		mat.set_shader_parameter("couture_damask_intensity", 0.0)
		mat.set_shader_parameter("couture_ink_intensity", 0.0)

	if sparkle_enabled:
		mat.set_shader_parameter("couture_glint_intensity", 1.25)
	mat.set_shader_parameter("backlight_rim_intensity", rim_intensity)
	mat.set_shader_parameter("backlight_rim_color", rim_color)
	mat.set_shader_parameter("shadow_depth", clampf(sh_depth, 0.35, 0.85))
	mat.set_shader_parameter("shadow_color", sh_color)
	mat.set_shader_parameter("dapple_intensity", dapple_int)
	mat.set_shader_parameter("dapple_offset", dapple_off)
	mat.set_shader_parameter("theatrical_twilight_mode", twilight_mode)
	mat.set_shader_parameter("hemi_sky_color", hemi_sky)
	mat.set_shader_parameter("hemi_ground_color", hemi_ground)

	var omat: ShaderMaterial = ShaderMaterial.new()
	omat.shader = outline_shader
	omat.set_shader_parameter("outline_color", p0.darkened(0.68))
	omat.set_shader_parameter("outline_width", 0.0014 if GarmentData.is_socket_slot(gdata.slot) else 0.0016)
	omat.set_shader_parameter("is_sheer_fabric", false)
	omat.set_shader_parameter("sheer_opacity", 1.0)
	omat.set_shader_parameter("wind_flutter_strength", gdata.wind_flutter_strength)
	omat.set_shader_parameter("invert_flutter_v", flip_v)
	mat.next_pass = omat
	return mat


func _make_garment_shader_material(
	gdata: GarmentData,
	pal: PackedColorArray,
	is_metal_hint: bool,
	is_sheer_hint: bool,
	has_mixed_sheer_surfaces: bool = false,
	profile: PrincessProfile = null
) -> ShaderMaterial:
	var ov_fab: int = -1
	var ov_pat: int = -1
	var pat_sc: float = 1.0
	var spk: bool = false
	var jmats: Vector3i = Vector3i(-1, -1, -1)
	if profile != null:
		var st: Dictionary = profile.get_item_style(gdata.id)
		ov_fab = int(st.get("fabric", -1))
		ov_pat = int(st.get("pattern", -1))
		pat_sc = profile.resolve_pattern_scale_float(gdata.id)
		spk = bool(st.get("sparkle", false))
		if GarmentData.is_jewelry_slot(gdata.slot):
			jmats = profile.resolve_effective_jewel_mats(gdata.id, gdata)
	var gmat: ShaderMaterial = build_couture_garment_material(
		gdata,
		pal,
		is_metal_hint,
		is_sheer_hint,
		_atmo_rim_intensity,
		_atmo_rim_color,
		_atmo_shadow_depth,
		_atmo_shadow_color,
		_atmo_dapple_intensity,
		_atmo_dapple_offset,
		_atmo_theatrical_twilight,
		_atmo_hemi_sky,
		_atmo_hemi_ground,
		has_mixed_sheer_surfaces,
		ov_fab,
		ov_pat,
		pat_sc,
		spk,
		jmats
	)
	if gmat != null:
		gmat.set_shader_parameter("sculpt_zone_bounds", _sculpt_hl_bounds)
		gmat.set_shader_parameter("sculpt_zone_z_mode", _sculpt_hl_z_mode)
		gmat.set_shader_parameter("sculpt_zone_color", _sculpt_hl_color)
	return gmat


func _apply_garment_materials_to_mesh(mi: MeshInstance3D, gdata: GarmentData, pal: PackedColorArray, out_mats: Array, profile: PrincessProfile = null) -> void:
	if mi.mesh == null:
		return
	var scount: int = mi.mesh.get_surface_count()
	var has_sheer_surf: bool = false
	var has_opaque_surf: bool = false
	for si0: int in range(scount):
		var om0: Material = mi.get_active_material(si0)
		var mn0: String = om0.resource_name.to_lower() if om0 != null else ""
		if mn0.contains("sheer"):
			has_sheer_surf = true
		else:
			has_opaque_surf = true
	var mixed_sheer: bool = has_sheer_surf and has_opaque_surf
	for si: int in range(scount):
		var orig_mat: Material = mi.get_active_material(si)
		var mname: String = orig_mat.resource_name.to_lower() if orig_mat != null else ""
		var is_metal: bool = mname.contains("metal")
		var is_sheer: bool = mname.contains("sheer")
		var smat: ShaderMaterial = _make_garment_shader_material(gdata, pal, is_metal, is_sheer, mixed_sheer, profile)
		mi.set_surface_override_material(si, smat)
		out_mats.append(smat)


func _mount_skinned_garment(slot_key: String, gdata: GarmentData, pal: PackedColorArray, profile: PrincessProfile = null) -> void:
	if not ResourceLoader.exists(gdata.scene_path):
		return
	var packed: Resource = ResourceLoader.load(gdata.scene_path)
	if not (packed is PackedScene):
		return
	var inst: Node = (packed as PackedScene).instantiate()
	var mounted: Array = []
	var mats: Array = []
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch: Node in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.get_parent() != null:
				mi.get_parent().remove_child(mi)
			mi.owner = null
			# Mandatory instance-local Skin duplication (AGENTS.md §3 #5)
			if mi.skin != null:
				mi.skin = mi.skin.duplicate() as Skin
			mi.transform = Transform3D.IDENTITY
			mi.visible = _is_skinned_slot_visible(slot_key)
			_skeleton.add_child(mi)
			mi.skeleton = NodePath("..")
			appearance.register_garment_mesh(mi)
			var in_boots: bool = _wears_boots(profile)
			var shoe_s: String = String(profile.get_equipped_item("SHOES")) if profile != null else ""
			var see_through: bool = in_boots and profile.resolve_effective_fabric(StringName(shoe_s), null) == int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE)
			if slot_key == "LEGWEAR" and mi.mesh is ArrayMesh:
				var body_mi: MeshInstance3D = _skeleton.get_node_or_null("Princess_Body") as MeshInstance3D
				var foot_shows: bool = body_mi != null and (see_through or not in_boots or shoe_s.begins_with("shoe_06b")) # the sneakers end at the ankle
				var ankle_shows: bool = foot_shows and not (in_boots or shoe_s.begins_with("shoe_03a") or shoe_s.begins_with("shoe_05a")) # no strap around it
				var toes_fit: bool = not (see_through and shoe_s.begins_with("shoe_02a")) # its front plates lie close to them
				if foot_shows:
					mi.mesh = LegwearFoot.fitted(mi.mesh as ArrayMesh, body_mi.mesh as ArrayMesh, LegwearFoot.CUT_Y, ankle_shows and String(gdata.id).begins_with("leg_04b"), toes_fit)
				else:
					mi.mesh = LegwearFoot.above_boots(mi.mesh as ArrayMesh, StringName(shoe_s))
			elif in_boots and mi.mesh is ArrayMesh and mi.find_blend_shape_by_name("Tuck_Lower_Cuff") >= 0:
				var narrower: float = 0.0025
				if see_through and _is_slot_equipped(profile, "LEGWEAR"):
					narrower = 0.0 # the stocking shows and needs its room
				elif String(gdata.id).begins_with("bottom_04b"):
					narrower = 0.0045 if LegwearFoot.reaches_breeches(StringName(shoe_s)) else 0.0030 # the first boots hide the stockings
				mi.mesh = LegwearFoot.above_boots(mi.mesh as ArrayMesh, StringName(shoe_s), narrower, see_through)
			elif slot_key == "INNER_TOP" and gdata.id == &"inner_03a_pastoral_offshoulder" and mi.mesh is ArrayMesh and profile != null:
				if _tucks_offshoulder_flounce(profile):
					var body_mi_f: MeshInstance3D = _skeleton.get_node_or_null("Princess_Body") as MeshInstance3D
					if body_mi_f != null and body_mi_f.mesh is ArrayMesh:
						mi.mesh = FlounceUnderMid.tucked(mi.mesh as ArrayMesh, mi.skin, body_mi_f.mesh as ArrayMesh, body_mi_f.skin)
			elif slot_key == "MID_TOP" and mi.mesh is ArrayMesh and profile != null:
				var outer_id: StringName = profile.get_equipped_item("OUTER_COAT")
				if MidUnderCoat.is_long_coat(outer_id):
					var body_mi_c: MeshInstance3D = _skeleton.get_node_or_null("Princess_Body") as MeshInstance3D
					var coat_glass: bool = profile.resolve_effective_fabric(outer_id, null) == int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE)
					mi.mesh = MidUnderCoat.under_coat(mi.mesh as ArrayMesh, outer_id, body_mi_c.mesh as ArrayMesh if body_mi_c != null else null, coat_glass)
			_apply_garment_materials_to_mesh(mi, gdata, pal, mats, profile)
			mounted.append(mi)
	inst.queue_free()
	_wardrobe_skinned_nodes[slot_key] = mounted
	_wardrobe_slot_mats[slot_key] = mats


func _mount_socket_garment(slot_key: String, gdata: GarmentData, pal: PackedColorArray, profile: PrincessProfile) -> void:
	if not ResourceLoader.exists(gdata.scene_path):
		return
	var packed: Resource = ResourceLoader.load(gdata.scene_path)
	if not (packed is PackedScene):
		return

	var mats: Array = []
	var spawned: Array = []
	var attach_specs: Array[Dictionary] = _resolve_socket_attachments(gdata.slot, profile)
	for asp: Dictionary in attach_specs:
		var parent_attach: BoneAttachment3D = asp["parent"] as BoneAttachment3D
		if parent_attach == null:
			continue
		var inst: Node = (packed as PackedScene).instantiate()
		if not (inst is Node3D):
			inst.queue_free()
			continue
		var n3d: Node3D = inst as Node3D
		var xform: Transform3D = asp["xform"] as Transform3D
		if bool(asp.get("mirror_x", false)):
			apply_positive_winding_mirror_to_node(n3d)
		n3d.transform = xform
		n3d.set_meta("socket_side_tag", String(asp.get("tag", "center")))
		parent_attach.add_child(n3d)
		spawned.append(n3d)

		var stack: Array[Node] = [n3d]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D:
				_apply_garment_materials_to_mesh(cur as MeshInstance3D, gdata, pal, mats, profile)
			elif cur is Skeleton3D:
				_wire_socket_item_spring_bones(cur as Skeleton3D, gdata.float_gravity_scale, slot_key)
			for ch: Node in cur.get_children():
				stack.append(ch)

	_wardrobe_socket_nodes[slot_key] = spawned
	_wardrobe_slot_mats[slot_key] = mats


func _compute_anatomical_hand_dorsal_skel(is_left: bool) -> Vector3:
	if _skeleton == null:
		return Vector3(0.0, 0.94, -0.34).normalized()
	var prefix: String = "Left" if is_left else "Right"
	var b_hand: int = _skeleton.find_bone(prefix + "Hand")
	var b_mid: int = _skeleton.find_bone(prefix + "MiddleProximal")
	var b_idx: int = _skeleton.find_bone(prefix + "IndexProximal")
	var b_pnk: int = _skeleton.find_bone(prefix + "LittleProximal")
	if b_pnk < 0:
		b_pnk = _skeleton.find_bone(prefix + "PinkyProximal")
	if b_hand >= 0 and b_mid >= 0 and b_idx >= 0 and b_pnk >= 0:
		var p_hand: Vector3 = _skeleton.get_bone_global_rest(b_hand).origin
		var p_mid: Vector3 = _skeleton.get_bone_global_rest(b_mid).origin
		var p_idx: Vector3 = _skeleton.get_bone_global_rest(b_idx).origin
		var p_pnk: Vector3 = _skeleton.get_bone_global_rest(b_pnk).origin
		var v_along: Vector3 = (p_mid - p_hand).normalized()
		var v_radial: Vector3 = (p_idx - p_pnk).normalized()
		var d_ws: Vector3 = v_radial.cross(v_along) if is_left else v_along.cross(v_radial)
		if d_ws.length_squared() > 1e-6:
			return d_ws.normalized()
	return Vector3(0.0, 0.94, -0.34).normalized()


func _compute_live_limb_ring_or_wrist_xform(
	parent_bone_name: String,
	child_bone_name: String,
	t_along: float,
	is_left: bool,
	radial_scale: float,
	axial_scale: float = 1.0
) -> Transform3D:
	if _skeleton == null:
		return Transform3D.IDENTITY
	var b_par: int = _skeleton.find_bone(parent_bone_name)
	var b_ch: int = _skeleton.find_bone(child_bone_name)
	if b_par < 0 or b_ch < 0:
		return Transform3D.IDENTITY
	# child_bone is a direct child of parent_bone in VRM 1.0 -> its rest origin IS the exact parent-bone-local limb vector (including proportion scaling!)
	var seg_local: Vector3 = _skeleton.get_bone_rest(b_ch).origin
	if seg_local.length_squared() < 1e-7:
		return Transform3D.IDENTITY
	var y_axis: Vector3 = seg_local.normalized()
	var par_grest: Transform3D = _skeleton.get_bone_global_rest(b_par)
	var dorsal_skel: Vector3 = _compute_anatomical_hand_dorsal_skel(is_left)
	var dorsal_local: Vector3 = (par_grest.basis.inverse() * dorsal_skel).normalized()
	var dorsal_orth: Vector3 = dorsal_local - y_axis * dorsal_local.dot(y_axis)
	if dorsal_orth.length_squared() < 1e-6:
		dorsal_orth = Vector3.UP - y_axis * Vector3.UP.dot(y_axis)
	dorsal_orth = dorsal_orth.normalized()
	# In exported .glb space, +Y_mesh = distal limb/finger axis, -Z_mesh = dorsal gem/brooch top -> +Z_mesh = palmar (-dorsal_orth)
	var z_axis: Vector3 = -dorsal_orth
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	z_axis = x_axis.cross(y_axis).normalized()
	var b_scaled: Basis = Basis(x_axis * radial_scale, y_axis * axial_scale, z_axis * radial_scale)
	return Transform3D(b_scaled, seg_local * t_along)


func _has_volumetric_scalp_hair(profile: PrincessProfile) -> bool:
	var sid: StringName = profile.hair_scalp_id if profile != null else _equipped_scalp_id
	return (
		not sid.is_empty()
		and sid != &"none"
		and sid != &"scalp_clean_shaved"
		and sid != &"scalp_buzz_cut"
	)


func _measure_hair_crown_envelope(profile: PrincessProfile) -> Vector3:
	# Returns Vector3(apex_y, r_upper_y145, r_mid_y125) in HairRoot local space
	var sid: StringName = profile.hair_scalp_id if profile != null else _equipped_scalp_id
	if not _has_volumetric_scalp_hair(profile) or _scalp_slot == null:
		return Vector3(0.1755, 0.0875, 0.1042)
	if _hair_envelope_cache.has(sid):
		return _hair_envelope_cache[sid] as Vector3
	var max_y: float = 0.1755
	var r_145: float = 0.0875
	var r_125: float = 0.1042
	var st: Array[Node] = [_scalp_slot]
	while not st.is_empty():
		var cur: Node = st.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var m: Mesh = (cur as MeshInstance3D).mesh
			for si: int in range(m.get_surface_count()):
				var vs: PackedVector3Array = m.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array
				for v: Vector3 in vs:
					if v.y > max_y:
						max_y = v.y
					var rxz: float = Vector2(v.x, v.z).length()
					if v.y >= 0.138 and v.y <= 0.156:
						r_145 = maxf(r_145, rxz)
					if v.y >= 0.115 and v.y <= 0.136:
						r_125 = maxf(r_125, rxz)
		for ch: Node in cur.get_children():
			st.append(ch)
	var env: Vector3 = Vector3(max_y, r_145, r_125)
	_hair_envelope_cache[sid] = env
	return env


func _resolve_socket_attachments(slot: GarmentData.GarmentSlot, profile: PrincessProfile) -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	var jaw_w: float = 0.0
	if profile != null:
		jaw_w = clampf(
			0.65 * profile.get_morph("Face_Round")
			+ 0.75 * profile.get_morph("Face_Square")
			+ 0.35 * profile.fat_mass,
			-0.35,
			1.2
		)
	match slot:
		GarmentData.GarmentSlot.HAT:
			specs.append({"parent": _head_attach, "xform": _get_socket_transform("headpiece"), "mirror_x": false, "tag": "hat"})
		GarmentData.GarmentSlot.CROWN:
			var xf: Transform3D = _get_socket_transform("headpiece")
			var has_vol_hair: bool = _has_volumetric_scalp_hair(profile)
			var cid: String = String(profile.get_equipped_item("CROWN")).to_lower() if profile != null else ""
			var is_afro: bool = (profile != null and profile.hair_scalp_id == &"scalp_afro_puffs")
			var afro_boost: float = 1.08 if is_afro else 1.0
			var rad_sc: float = 1.02
			var hair_lift_y: float = -0.004
			var z_nudge: float = 0.0
			var x_nudge: float = 0.0
			if cid.contains("01a") or cid.contains("01b"):
				# Top Imperial / Gothic circlets: seat 6 mm into upper hair dome with snug 1.09x ring radius (zero floating overhang!)
				rad_sc = (1.09 * afro_boost) if has_vol_hair else 1.01
				hair_lift_y = -0.006 if has_vol_hair else -0.010
				z_nudge = -0.002 if has_vol_hair else 0.0
			elif cid.contains("02a") or cid.contains("02b"):
				# Peaked Princess Tiaras: side headband arms tuck cleanly into temple hair (1.03x) while front crest gleams out front
				rad_sc = (1.03 * afro_boost) if has_vol_hair else 0.98
				hair_lift_y = -0.004 if has_vol_hair else -0.008
				z_nudge = -0.004 if has_vol_hair else -0.001
			elif cid.contains("04a"):
				# Mini side-tilted idol coronet: nestle flush against upper-left hair slope
				rad_sc = 1.04 if has_vol_hair else 0.98
				hair_lift_y = -0.005 if has_vol_hair else -0.012
				x_nudge = 0.005 if has_vol_hair else 0.009
				z_nudge = -0.003 if has_vol_hair else 0.0
			elif cid.contains("03a"):
				# Elven Laurel Brow Circlet (low forehead band y ~ 0.100): clear front bangs cleanly while hugging temples
				rad_sc = (1.07 * afro_boost) if has_vol_hair else 0.99
				hair_lift_y = 0.002 if has_vol_hair else -0.004
				z_nudge = -0.008 if has_vol_hair else -0.001
			else:
				# Brow / Temple Circlets & Floral Wreaths (03b, 04b): hug front/side hair contour snugly (1.04x)
				rad_sc = (1.04 * afro_boost) if has_vol_hair else 0.97
				hair_lift_y = -0.002 if has_vol_hair else -0.006
				z_nudge = -0.003 if has_vol_hair else 0.0
			rad_sc *= (1.0 + 0.025 * maxf(0.0, jaw_w))
			# Pivot crown pitch around the crown band height (~0.135 m above HairRoot) so tilting doesn't swing the crown off the head!
			var pivot_y: float = 0.135
			var pitch_b: Basis = Basis(Vector3.RIGHT, deg_to_rad(profile.crown_tilt_deg))
			var scaled_b: Basis = (xf.basis * pitch_b).scaled(Vector3(rad_sc, 1.0, rad_sc))
			var pivot_shift: Vector3 = Vector3(0.0, pivot_y, 0.0) - (pitch_b * Vector3(0.0, pivot_y, 0.0))
			xf.origin += Vector3(x_nudge, hair_lift_y + profile.crown_height_offset, z_nudge) + pivot_shift
			xf.basis = scaled_b
			specs.append({"parent": _head_attach, "xform": xf, "mirror_x": false, "tag": "crown"})
		GarmentData.GarmentSlot.EYEWEAR:
			var has_hat: bool = _is_slot_equipped(profile, "HAT")
			var has_bangs: bool = (profile != null and not profile.hair_bangs_id.is_empty() and profile.hair_bangs_id != &"none")
			var sk_name: String = "eyewear_eyes"
			if profile.eyewear_perched:
				sk_name = "eyewear_perched_hat" if (has_hat and _socket_transforms_cache.has("eyewear_perched_hat")) else "eyewear_perched"
			var xf_e: Transform3D = _get_socket_transform(sk_name)
			if profile.eyewear_perched:
				if has_hat and sk_name == "eyewear_perched":
					xf_e.origin.y += 0.024
				elif has_bangs:
					xf_e.origin.y += 0.012
					xf_e.origin.z -= 0.014
			else:
				var nose_b: float = profile.get_morph("Nose_Bridge") if profile != null else 0.0
				xf_e.origin.z -= 0.0035 + 0.005 * maxf(0.0, nose_b)
			var w_sc_e: float = 1.045 + 0.045 * maxf(0.0, jaw_w)
			xf_e.basis = xf_e.basis.scaled(Vector3(w_sc_e, 1.02, 1.03))
			specs.append({"parent": _head_attach, "xform": xf_e, "mirror_x": false, "tag": "eyewear"})
		GarmentData.GarmentSlot.EARRINGS:
			var ear_id: String = String(profile.get_equipped_item("EARRINGS")).to_lower() if profile != null else ""
			var is_helix_cuff: bool = ear_id.contains("03a") or ear_id.contains("03b") or ear_id.contains("climber") or ear_id.contains("cuff")
			var ear_x: float = (0.0915 if is_helix_cuff else 0.0885) + 0.0045 * jaw_w
			var ear_y: float = 0.0190 if is_helix_cuff else 0.0140
			var ear_z: float = -0.0045 if is_helix_cuff else -0.0105
			var yaw_deg: float = 12.0 if is_helix_cuff else 38.0
			if profile.earring_side == 0 or profile.earring_side == 1:
				var xf_el: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(-yaw_deg)), Vector3(-ear_x, ear_y, ear_z))
				specs.append({"parent": _head_attach, "xform": xf_el, "mirror_x": true, "tag": "left"})
			if profile.earring_side == 0 or profile.earring_side == 2:
				var xf_er: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), Vector3(ear_x, ear_y, ear_z))
				specs.append({"parent": _head_attach, "xform": xf_er, "mirror_x": false, "tag": "right"})
		GarmentData.GarmentSlot.BRACELETS:
			var has_gloves_b: bool = _is_slot_equipped(profile, "GLOVES")
			var inner_b: StringName = profile.get_equipped_item("INNER_TOP") if profile != null else &""
			var outer_b: StringName = profile.get_equipped_item("OUTER_COAT") if profile != null else &""
			var has_long_sleeve: bool = (
				(not _base_lingerie_preview_enabled)
				and (not _mannequin_peek_enabled)
				and (
					inner_b == &"inner_01a_royal_jabot_poet"
					or inner_b == &"inner_01b_highcollar_lace_victorian"
					or inner_b == &"inner_02a_tailored_riding_shirt"
					or inner_b == &"inner_05a_ribbon_bishop_blouse"
					or outer_b == &"outer_01a_open_cavalier_longcoat"
					or outer_b == &"outer_04a_courser_splittail_duster"
					or outer_b == &"outer_07a_sky_captain_shearling_coat"
					or outer_b == &"outer_09a_cropped_racing_bomber"
				)
			)
			var arm_morph: float = 0.0
			if profile != null:
				arm_morph = (
					0.16 * maxf(0.0, profile.get_morph("Body_Arm_Tone"))
					+ 0.20 * profile.fat_mass
					+ 0.12 * profile.muscle_mass
					+ 0.10 * maxf(0.0, profile.stocky_slender)
					- 0.06 * maxf(0.0, -profile.stocky_slender)
				)
			var sleeve_mult: float = 1.24 if (has_gloves_b or has_long_sleeve) else 1.07
			var wrist_rad_sc: float = clampf((1.0 + arm_morph) * sleeve_mult, 0.96, 1.58)
			var t_wrist: float = 0.85 if not has_gloves_b else 0.82
			if profile.bracelet_side == 0 or profile.bracelet_side == 1:
				var xf_wl: Transform3D = _compute_live_limb_ring_or_wrist_xform("LeftLowerArm", "LeftHand", t_wrist, true, wrist_rad_sc, 1.0)
				specs.append({"parent": _l_wrist_attach, "xform": xf_wl, "mirror_x": true, "tag": "left"})
			if profile.bracelet_side == 0 or profile.bracelet_side == 2:
				var xf_wr: Transform3D = _compute_live_limb_ring_or_wrist_xform("RightLowerArm", "RightHand", t_wrist, false, wrist_rad_sc, 1.0)
				specs.append({"parent": _r_wrist_attach, "xform": xf_wr, "mirror_x": false, "tag": "right"})
		GarmentData.GarmentSlot.RINGS:
			var has_gloves_r: bool = _is_slot_equipped(profile, "GLOVES") and (not _mannequin_peek_enabled)
			var finger_morph: float = 0.0
			if profile != null:
				finger_morph = 0.14 * profile.fat_mass + 0.08 * maxf(0.0, profile.stocky_slender) + 0.05 * profile.muscle_mass
			var ring_rad_sc: float = clampf((1.07 + finger_morph) * (1.14 if has_gloves_r else 1.0), 1.02, 1.42)
			if profile.ring_hand == 0 or profile.ring_hand == 1:
				var xf_rl: Transform3D = _compute_live_limb_ring_or_wrist_xform("LeftRingProximal", "LeftRingIntermediate", 0.46, true, ring_rad_sc, 1.0)
				specs.append({"parent": _l_ring_attach, "xform": xf_rl, "mirror_x": true, "tag": "left"})
			if profile.ring_hand == 0 or profile.ring_hand == 2:
				var xf_rr: Transform3D = _compute_live_limb_ring_or_wrist_xform("RightRingProximal", "RightRingIntermediate", 0.46, false, ring_rad_sc, 1.0)
				specs.append({"parent": _r_ring_attach, "xform": xf_rr, "mirror_x": false, "tag": "right"})
		GarmentData.GarmentSlot.NECKLACE:
			var neck_id: StringName = profile.get_equipped_item("NECKLACE") if profile != null else &""
			var neck_id_l: String = String(neck_id).to_lower()
			var is_choker: bool = neck_id_l.contains("choker")
			var wdb_n: Node = get_node_or_null("/root/WardrobeDB")
			if wdb_n != null and wdb_n.has_method("get_garment") and not neck_id.is_empty():
				var gd_n: GarmentData = wdb_n.call("get_garment", neck_id) as GarmentData
				if gd_n != null and not gd_n.socket_id.is_empty():
					is_choker = (gd_n.socket_id == &"neck_choker")
			var sk_neck: String = "neck_choker" if is_choker else "neck_pendant"
			var xf_n: Transform3D = _get_socket_transform(sk_neck)
			var inner_n: StringName = profile.get_equipped_item("INNER_TOP") if profile != null else &""
			var has_high_collar: bool = (
				(not _base_lingerie_preview_enabled)
				and (not _mannequin_peek_enabled)
				and (
					inner_n == &"inner_01a_royal_jabot_poet"
					or inner_n == &"inner_01b_highcollar_lace_victorian"
					or inner_n == &"inner_02a_tailored_riding_shirt"
					or inner_n == &"inner_02b_chantilly_choker_lace"
					or inner_n == &"inner_04a_duelist_sleeveless_knit"
					or inner_n == &"inner_05b_knight_flared_doublet"
					or inner_n == &"inner_09a_cropped_baby_tee"
					or inner_n == &"inner_10a_cropped_sailor_top"
					or profile.get_equipped_item("BOTTOM") == &"dress_03a_midnight_star_gown"
					or profile.get_equipped_item("BOTTOM") == &"dress_04a_ranger_riding_dress"
				)
			)
			var neck_morph: float = 0.0
			if profile != null:
				neck_morph = (
					0.15 * profile.fat_mass
					+ 0.07 * maxf(0.0, profile.stocky_slender)
					+ 0.05 * profile.muscle_mass
					+ (0.04 * maxf(0.0, profile.get_morph("Body_Bust_Size")) if not is_choker else 0.0)
				)
			var collar_boost: float = (0.075 if is_choker else 0.090) if has_high_collar else 0.0
			var rad_sc_n: float = clampf(1.005 + neck_morph + collar_boost, 0.98, 1.38)
			xf_n.basis = xf_n.basis * Basis.from_scale(Vector3(rad_sc_n, 1.0, rad_sc_n))
			specs.append({
				"parent": _neck_attach if is_choker else _chest_attach,
				"xform": xf_n,
				"mirror_x": false,
				"tag": "necklace",
			})
	return specs


func _wire_socket_item_spring_bones(skel: Skeleton3D, float_grav_scale: float, slot_key: String = "") -> void:
	if skel == null or skel.get_bone_count() <= 1:
		return
	var dyn_roots: Array[int] = []
	for bi: int in range(skel.get_bone_count()):
		var bname: String = skel.get_bone_name(bi)
		if bname.contains("Dyn_") and bname.ends_with("_01"):
			dyn_roots.append(bi)
	if dyn_roots.is_empty():
		return
	var sim: SpringBoneSimulator3D = SpringBoneSimulator3D.new()
	sim.name = "SocketDynSpringSim"
	sim.set_meta("float_gravity_scale", float_grav_scale)
	sim.set_meta("is_socket_dyn", true)
	sim.set_meta("slot_key", slot_key)
	sim.set_meta("logic_enabled", true)
	skel.add_child(sim)
	var full_chains: Array[Dictionary] = []
	var sidx: int = 0
	for r_idx: int in dyn_roots:
		var end_idx: int = r_idx
		var cur: int = r_idx
		var chain_len: int = 1
		while true:
			var children: PackedInt32Array = skel.get_bone_children(cur)
			if children.is_empty():
				break
			cur = children[0]
			end_idx = cur
			chain_len += 1
		full_chains.append({"root": r_idx, "end": end_idx, "count": chain_len})
		sim.setting_count = sidx + 1
		sim.set_root_bone(sidx, r_idx)
		sim.set_end_bone(sidx, end_idx)
		sim.set_extend_end_bone(sidx, true)
		sim.set_end_bone_length(sidx, 0.05)
		sim.set_stiffness(sidx, 0.30)
		sim.set_drag(sidx, 0.16)
		sim.set_gravity(sidx, 0.14 * float_grav_scale)
		sim.set_gravity_direction(sidx, Vector3(0.0, -1.0, 0.0))
		sidx += 1
	sim.set_meta("full_chains", full_chains)
	_wardrobe_spring_simulators.append(sim)
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("register_spring_simulator"):
		gm.call("register_spring_simulator", sim)


func _refresh_socket_placements(profile: PrincessProfile) -> void:
	for sk: String in ["HAT", "CROWN", "EYEWEAR", "EARRINGS", "BRACELETS", "RINGS", "NECKLACE"]:
		if not _wardrobe_socket_nodes.has(sk):
			continue
		var nodes: Array = _wardrobe_socket_nodes[sk] as Array
		var specs: Array[Dictionary] = _resolve_socket_attachments(GarmentData.key_to_slot(sk), profile)
		if nodes.size() == specs.size():
			for i: int in range(nodes.size()):
				var n3d: Node3D = nodes[i] as Node3D
				if is_instance_valid(n3d):
					n3d.transform = specs[i]["xform"] as Transform3D


func update_wardrobe_slot_palette(slot_key: String, pal: PackedColorArray) -> void:
	if not _wardrobe_slot_mats.has(slot_key) or pal.size() < 3:
		return
	var mats: Array = _wardrobe_slot_mats[slot_key] as Array
	for m: Variant in mats:
		if m is ShaderMaterial:
			var smat: ShaderMaterial = m as ShaderMaterial
			smat.set_shader_parameter("primary_color", pal[0])
			smat.set_shader_parameter("secondary_color", pal[1])
			smat.set_shader_parameter("trim_color", pal[2])
			if smat.next_pass is ShaderMaterial:
				(smat.next_pass as ShaderMaterial).set_shader_parameter("outline_color", pal[0].darkened(0.68))


func update_wardrobe_slot_style(
	slot_key: String,
	pattern_id: int,
	pattern_scale: float,
	sparkle_enabled: bool,
	gdata: GarmentData = null
) -> void:
	if not _wardrobe_slot_mats.has(slot_key):
		return
	var id_l: String = String(gdata.id).to_lower() if gdata != null else ""
	var is_arcane: bool = id_l.contains("arcane") or id_l.contains("starlight") or id_l.contains("celestial")
	var fclass: int = int(_equipped_wardrobe_fabrics.get(slot_key, int(gdata.fabric_class) if gdata != null else 0))
	var base_glint: float = 0.0
	if fclass == int(GarmentData.FabricMaterialClass.FORGED_PLATE_METAL):
		base_glint = 0.35
	elif fclass == int(GarmentData.FabricMaterialClass.ROYAL_BROCADE):
		base_glint = 0.12
	elif fclass == int(GarmentData.FabricMaterialClass.PLUSH_VELVET_DRAPE):
		base_glint = 0.95 if is_arcane else 0.15
	var glint_val: float = 1.25 if sparkle_enabled else base_glint
	var mats: Array = _wardrobe_slot_mats[slot_key] as Array
	for m: Variant in mats:
		if m is ShaderMaterial:
			var smat: ShaderMaterial = m as ShaderMaterial
			smat.set_shader_parameter("garment_pattern_id", clampi(pattern_id, 0, 9))
			smat.set_shader_parameter("garment_pattern_scale", pattern_scale)
			smat.set_shader_parameter("couture_glint_intensity", glint_val)
			if smat.shader != null and smat.shader.resource_path == CLOTH_TRANSLUCENT_SHADER_PATH:
				smat.set_shader_parameter("is_lace_mode", pattern_id == 2)
			elif gdata != null and GarmentData.is_jewelry_slot(gdata.slot) and current_profile != null:
				smat.set_shader_parameter("jewel_zone_mats", current_profile.resolve_effective_jewel_mats(gdata.id, gdata))


func update_wardrobe_slot_jewel_mats(slot_key: String, jmats: Vector3i, sparkle_enabled: bool) -> void:
	if not _wardrobe_slot_mats.has(slot_key):
		return
	var mats: Array = _wardrobe_slot_mats[slot_key] as Array
	for m: Variant in mats:
		if m is ShaderMaterial:
			var smat: ShaderMaterial = m as ShaderMaterial
			smat.set_shader_parameter("jewel_zone_mats", jmats)
			smat.set_shader_parameter("couture_glint_intensity", 1.25 if sparkle_enabled else 0.25)


func _is_slot_equipped(profile: PrincessProfile, slot_key: String) -> bool:
	var item_id: StringName = profile.get_equipped_item(slot_key)
	if item_id.is_empty() or item_id == &"none":
		return false
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb != null and wdb.has_method("get_garment"):
		var gdict: Variant = wdb.get("garments")
		if gdict is Dictionary and not (gdict as Dictionary).is_empty():
			return wdb.call("get_garment", item_id) != null
	return true


## Which part of an inner top a sealed mid top covers, in heights of the model: from x up to y in front, z at the sides, w behind.
static func get_mid_top_occlusion_profile(mid_id: StringName, has_bottom: bool) -> Vector4:
	if (
		mid_id.is_empty()
		or mid_id == &"none"
		or mid_id == &"mid_07b_sky_aviator_harness"
		or mid_id == &"mid_09a_underbust_leather_cincher"
		or mid_id == &"mid_09b_jeweled_waist_sash"
	):
		return Vector4.ZERO
	var occ_prof: Vector4 = Vector4(0.900, 1.174, 1.116, 1.176)
	match mid_id:
		&"mid_01a_royal_brocade_corset", &"mid_08b_gothic_lace_corset":
			occ_prof = Vector4(0.900, 1.188, 1.161, 1.191)
		&"mid_05a_arcane_starlight_bustier":
			occ_prof = Vector4(0.905, 1.186, 1.163, 1.201)
		&"mid_02a_courser_leather_vest":
			occ_prof = Vector4(0.925, 1.205, 1.075, 1.255)
		&"mid_03b_valkyrie_engraved_cuirass":
			occ_prof = Vector4(0.935, 1.240, 1.075, 1.260)
		&"mid_04b_musketeer_epaulette_jerkin":
			occ_prof = Vector4(0.915, 1.188, 1.075, 1.260)
		&"mid_06b_highland_buckled_tartan":
			occ_prof = Vector4(0.925, 1.196, 1.075, 1.245)
	if has_bottom:
		occ_prof.x = minf(occ_prof.x, 0.855)
	return occ_prof


## The same in the shape of the profile: the frame and the inseam move the trunk, a fuller bust pulls the edge of the
## cups down. The body height scales the whole rig and changes nothing here.
func _shape_occlusion_profile(occ_prof: Vector4, profile: PrincessProfile) -> Vector4:
	const BUST_BONE_Y: float = 1.285                     # the front of the chest follows the upper chest alone
	var chest: float = appearance.get_shaped_height(BUST_BONE_Y) - BUST_BONE_Y
	var bust: float = chest - 0.0077 * profile.get_morph("Body_Bust_Size") - 0.0103 * profile.fat_mass
	var side: float = appearance.get_shaped_height(occ_prof.z) - occ_prof.z
	side = minf(side, 0.5 * (side + chest))              # below the arms the edge rises half as the upper chest, which rises less
	return Vector4(appearance.get_shaped_height(occ_prof.x), occ_prof.y + bust, occ_prof.z + side, appearance.get_shaped_height(occ_prof.w))


static func _is_strapless_mid(mid_id: StringName) -> bool:
	return mid_id in [&"mid_01a_royal_brocade_corset", &"mid_05a_arcane_starlight_bustier", &"mid_08b_gothic_lace_corset"]


func _tucks_offshoulder_flounce(profile: PrincessProfile) -> bool:
	if profile == null:
		return false
	var outer_id: StringName = profile.get_equipped_item("OUTER_COAT")
	if _is_slot_equipped(profile, "OUTER_COAT") and outer_id in [
		&"outer_01a_open_cavalier_longcoat",
		&"outer_03b_cropped_matador_bolero",
		&"outer_04a_courser_splittail_duster",
		&"outer_07a_sky_captain_shearling_coat",
		&"outer_09a_cropped_racing_bomber",
	]:
		return true
	var mid_id: StringName = profile.get_equipped_item("MID_TOP")
	if not _is_slot_equipped(profile, "MID_TOP") or _is_strapless_mid(mid_id):
		return false
	return (
		mid_id != &"mid_07b_sky_aviator_harness"
		and mid_id != &"mid_09a_underbust_leather_cincher"
		and mid_id != &"mid_09b_jeweled_waist_sash"
	)


static func get_mid_top_cup_arch(mid_id: StringName) -> float:
	if (
		mid_id.is_empty()
		or mid_id == &"none"
		or mid_id == &"mid_07b_sky_aviator_harness"
		or mid_id == &"mid_09a_underbust_leather_cincher"
		or mid_id == &"mid_09b_jeweled_waist_sash"
	):
		return 0.0
	match mid_id:
		&"mid_01a_royal_brocade_corset", &"mid_05a_arcane_starlight_bustier", &"mid_08b_gothic_lace_corset":
			return 0.055
		&"mid_02a_courser_leather_vest", &"mid_04b_musketeer_epaulette_jerkin", &"mid_06b_highland_buckled_tartan":
			return 0.038
		&"mid_03b_valkyrie_engraved_cuirass":
			return 0.025
		_:
			return 0.040


## Closed shoes that reach over the ankle: everything but the ribbon heels, the pumps, the sandals and the loafers.
func _wears_boots(profile: PrincessProfile) -> bool:
	if profile == null or not _is_slot_equipped(profile, "SHOES"):
		return false
	var shoe_s: String = String(profile.get_equipped_item("SHOES"))
	return not (shoe_s.begins_with("shoe_03") or shoe_s.begins_with("shoe_05a") or shoe_s.begins_with("shoe_06a"))


## Nobody sees stockings under long trousers that end in boots, and there is no room for them in the shaft. Glass shows them.
func _trousers_cover_legwear(profile: PrincessProfile, trousers: GarmentData) -> bool:
	const GLASS: int = int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE)
	if trousers == null or not trousers.tuck_lower_cuff or not _wears_boots(profile):
		return false
	var shoe_id: StringName = profile.get_equipped_item("SHOES")
	if profile.resolve_effective_fabric(trousers.id, trousers) == GLASS or profile.resolve_effective_fabric(shoe_id, null) == GLASS:
		return false
	return trousers.id != &"bottom_04b_aristocrat_knee_breeches" or LegwearFoot.reaches_breeches(shoe_id)


func _apply_wardrobe_tucks_and_zones(profile: PrincessProfile) -> void:
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	var combined_zones: int = 0
	var active_chains: PackedStringArray = PackedStringArray()
	var skirt_fclass: int = int(GarmentData.FabricMaterialClass.ROYAL_BROCADE)
	var cape_fclass: int = int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE)
	var skirt_radii: Vector4 = Vector4.ZERO
	var bustle_pad: float = 0.0
	var has_bloomers: bool = false
	var bot_has_skirt_chains: bool = false
	var outer_chain: String = ""

	var has_inner_top: bool = _is_slot_equipped(profile, "INNER_TOP")
	var inner_id: StringName = profile.get_equipped_item("INNER_TOP")
	var is_short_puff_inner: bool = (
		inner_id == &"inner_03a_pastoral_offshoulder"
		or inner_id == &"inner_08b_rebel_bandage_blouse"
		or inner_id == &"inner_09a_cropped_baby_tee"
		or inner_id == &"inner_10a_cropped_sailor_top"
		or inner_id == &"inner_11a_tiefront_puff_crop"
	)
	var has_mid_top: bool = _is_slot_equipped(profile, "MID_TOP")
	var mid_id: StringName = profile.get_equipped_item("MID_TOP")
	var has_sealed_mid: bool = (
		has_mid_top
		and mid_id != &"mid_07b_sky_aviator_harness"
		and mid_id != &"mid_09a_underbust_leather_cincher"
		and mid_id != &"mid_09b_jeweled_waist_sash"
	)
	var has_bottom: bool = _is_slot_equipped(profile, "BOTTOM")
	var outer_id: StringName = profile.get_equipped_item("OUTER_COAT")
	var has_sleeved_outer: bool = (
		outer_id == &"outer_01a_open_cavalier_longcoat"
		or outer_id == &"outer_03b_cropped_matador_bolero"
		or outer_id == &"outer_04a_courser_splittail_duster"
		or outer_id == &"outer_07a_sky_captain_shearling_coat"
		or outer_id == &"outer_09a_cropped_racing_bomber"
	)
	var has_gloves: bool = _is_slot_equipped(profile, "GLOVES")
	var glove_id: StringName = profile.get_equipped_item("GLOVES")
	var has_upper_arm_gloves: bool = glove_id in [&"glove_07a_arcane_rune_wraps", &"glove_09a_satin_opera_gloves"]
	var shoe_s: String = String(profile.get_equipped_item("SHOES"))
	var has_boot_shoes: bool = _wears_boots(profile)
	var boot_collider_pad: float = 0.0
	if shoe_s.begins_with("shoe_02") or shoe_s.begins_with("shoe_01") or shoe_s.begins_with("shoe_05b"):
		boot_collider_pad = 0.032
	elif shoe_s.begins_with("shoe_04") or shoe_s.begins_with("shoe_06b"):
		boot_collider_pad = 0.014

	_active_hat_compress = 0.0
	_active_hat_brim_y = 0.065
	var trousers: GarmentData = wdb.call("get_garment", profile.get_equipped_item("BOTTOM")) as GarmentData if wdb != null and has_bottom else null
	_legwear_is_covered = _trousers_cover_legwear(profile, trousers)

	if wdb != null:
		for sk: String in GarmentData.SLOT_KEYS:
			var item_id: StringName = profile.get_equipped_item(sk)
			if item_id.is_empty() or item_id == &"none":
				continue
			var gdata: GarmentData = wdb.call("get_garment", item_id) as GarmentData
			if gdata == null:
				continue
			var eff_slot_fc: int = profile.resolve_effective_fabric(item_id, gdata)
			var item_zones: int = 0 if eff_slot_fc == int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE) else gdata.hidden_body_zones
			# Sleeveless / halter / one-arm tops expose bare armpits/shoulders -> never cull Zone 1 (bit 0) skin!
			if (
				item_id == &"inner_04a_duelist_sleeveless_knit"
				or item_id == &"inner_07a_jewel_halter_camisole"
				or item_id == &"inner_08b_rebel_bandage_blouse"
				or item_id == &"inner_09b_sweetheart_bandeau_crop"
				or item_id == &"inner_10b_spaghetti_cropped_cami"
				or item_id == &"inner_11b_sidecutout_bodysuit"
				or item_id == &"mid_03b_valkyrie_engraved_cuirass"
				or item_id == &"mid_04b_musketeer_epaulette_jerkin"
				or item_id == &"mid_09a_underbust_leather_cincher"
				or item_id == &"mid_09b_jeweled_waist_sash"
			):
				item_zones &= ~1
			if sk == "LEGWEAR" and _legwear_is_covered:
				item_zones = 0 # it is not drawn, so the skin stays
			combined_zones |= item_zones
			if not gdata.active_cloth_chains.is_empty():
				for ch: String in gdata.active_cloth_chains:
					if not active_chains.has(ch):
						active_chains.append(ch)
				if sk == "BOTTOM":
					bot_has_skirt_chains = true
					skirt_fclass = eff_slot_fc
					skirt_radii = gdata.skirt_shell_radii
					bustle_pad = gdata.rear_bustle_pad
					has_bloomers = true
				elif sk == "OUTER_COAT":
					# Pillar 4: Always assign OUTER_COAT's own fabric_class to _outer_lattice (whether Cape_* OR Skirt_*)!
					cape_fclass = eff_slot_fc
					outer_chain = gdata.active_cloth_chains[0]
					var uses_skirt_only: bool = false
					for ch2: String in gdata.active_cloth_chains:
						if ch2.begins_with("Skirt_"):
							uses_skirt_only = true
					if uses_skirt_only and not bot_has_skirt_chains:
						skirt_fclass = cape_fclass
			if sk == "HAT":
				_active_hat_compress = maxf(_active_hat_compress, gdata.hat_crown_compress)
				_active_hat_brim_y = gdata.hat_brim_y
			elif sk == "CROWN" and String(item_id).contains("01a") and not _is_slot_equipped(profile, "HAT"):
				# Tuck very-top hair apex spikes gently inside crown_01a's closed crimson velvet cap while keeping sides full!
				_active_hat_compress = maxf(_active_hat_compress, 0.34)
				_active_hat_brim_y = 0.136

	var peek_base_or_mannequin: bool = _mannequin_peek_enabled or _base_lingerie_preview_enabled
	_wardrobe_covers_feet = (combined_zones & 64) != 0
	set_hidden_body_zones(0 if peek_base_or_mannequin else combined_zones)
	# A dress lies down under a long coat or a cape (keys from tools/blender_mcp/dress_coat_tucks.py). The cloth grid takes its
	# rest shape from the mesh at the bind, so the keys follow after it: the skirt keeps its full width in the grid, or her
	# legs come through it, and the narrow hips of `Tuck_Coat` would leave a ledge that throws the coat up. Only in the saddle
	# the grid needs `Tuck_Coat`, or the dress bulges over the coat.
	_dress_under_long_coat = outer_chain.begins_with("Skirt_") and GarmentData.is_one_piece_id(profile.get_equipped_item("BOTTOM"))
	var under_coat: float = 1.0 if _dress_under_long_coat else 0.0
	var outer_data: GarmentData = (wdb.call("get_garment", outer_id) as GarmentData) if (wdb != null and _is_slot_equipped(profile, "OUTER_COAT")) else null
	# A see-through cape hides nothing, whatever fabric she picks for it.
	var under_cape: bool = outer_chain.begins_with("Cape_") and cape_fclass != int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE) and not (outer_data != null and outer_data.is_sheer)
	_set_slot_morph("BOTTOM", "Tuck_Coat", under_coat if _mounted_env_active else 0.0)
	_set_slot_morph("BOTTOM", "Tuck_Coat_Skirt", 0.0)
	_set_slot_morph("BOTTOM", "Tuck_Cape", 0.0)
	# The fit follows the tucked sleeves, torso waist, waistband and lower cuffs
	_set_slot_morph("INNER_TOP", "Tuck_Sleeves", 1.0 if (has_sleeved_outer or (has_gloves and (not is_short_puff_inner or has_upper_arm_gloves))) else 0.0)
	_set_slot_morph("MID_TOP", "Tuck_Sleeves", 1.0 if (has_sleeved_outer or has_gloves) else 0.0)
	_set_slot_morph("GLOVES", "Tuck_Sleeves", 1.0 if has_sleeved_outer else 0.0)
	_set_slot_morph("BOTTOM", "Tuck_Sleeves", 1.0 if has_sleeved_outer else 0.0)
	var tuck_torso: bool = has_mid_top
	if inner_id == &"inner_03a_pastoral_offshoulder":
		# its flounce hangs over corsets and belts, but lies flat below a vest or a coat
		tuck_torso = _tucks_offshoulder_flounce(profile)
	_set_slot_morph("INNER_TOP", "Tuck_Torso_Waist", 1.0 if tuck_torso else 0.0)
	_set_slot_morph("INNER_TOP", "Tuck_Waistband", 1.0 if (has_bottom and not has_mid_top) else 0.0)
	_set_slot_morph("BOTTOM", "Tuck_Lower_Cuff", 1.0 if has_boot_shoes else 0.0)
	_set_slot_morph("LEGWEAR", "Tuck_Lower_Cuff", 1.0 if trousers != null and trousers.tuck_lower_cuff else 0.0)
	# Before the cloth bind, which takes its rest shape from the meshes
	# (a drag whose release never arrived must not leave the fit off)
	if not (_sculpt_dragging and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		GarmentBodyFit.fit(_skeleton.get_node_or_null("Princess_Body") as MeshInstance3D, _wardrobe_skinned_nodes, not bot_has_skirt_chains)
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
		_layered_cloth_mod.update_morph_profile(profile)
		_layered_cloth_mod.configure_chains(active_chains, skirt_fclass, cape_fclass, skirt_radii, bustle_pad, has_bloomers, boot_collider_pad)
		_layered_cloth_mod.set_meta("logic_enabled", _layered_cloth_mod.active)
		_bind_continuum_cloth_meshes()
	_enforce_spring_bone_budget()
	_apply_pose_and_idle(0.0)
	_sync_material_flutter_scales()
	_refresh_socket_placements(profile)

	# Hide painted starter bandeau/shorts on Princess_Body whenever an opaque outer top or bottom is worn (unless Mannequin/Base Peek or Fairy Sheer is active)
	var inner_opaque: bool = has_inner_top and (int(_equipped_wardrobe_fabrics.get("INNER_TOP", 0)) != int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE))
	var mid_opaque: bool = has_sealed_mid and (int(_equipped_wardrobe_fabrics.get("MID_TOP", 0)) != int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE))
	var bot_opaque: bool = has_bottom and (int(_equipped_wardrobe_fabrics.get("BOTTOM", 0)) != int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE))
	var dress_worn: bool = GarmentData.is_one_piece_id(profile.get_equipped_item("BOTTOM"))
	var hide_top_under: bool = (inner_opaque or mid_opaque or (dress_worn and bot_opaque)) and (not peek_base_or_mannequin)
	# Keep modest lower undergarments visible beneath flaring skirts (only hide under snug non-skirt trousers/leggings)
	var hide_bot_under: bool = bot_opaque and (not bot_has_skirt_chains) and (not peek_base_or_mannequin)
	var eff_under_top: int = -1 if hide_top_under else profile.under_top_style
	var eff_under_bot: int = -1 if hide_bot_under else profile.under_bottom_style

	for bm: ShaderMaterial in _body_mats:
		bm.set_shader_parameter("under_top_style", eff_under_top)
		bm.set_shader_parameter("under_bottom_style", eff_under_bot)
	for obm: ShaderMaterial in _outline_body_mats:
		obm.set_shader_parameter("under_top_style", eff_under_top)
		obm.set_shader_parameter("under_bottom_style", eff_under_bot)

	# Azimuth-aware bind-space covered-torso fragment discard + sweetheart breast-cup arch on INNER_TOP under sealed MID_TOP / opaque BOTTOM
	if _wardrobe_slot_mats.has("INNER_TOP"):
		var occ_prof: Vector4 = get_mid_top_occlusion_profile(mid_id, has_bottom) if has_sealed_mid else Vector4.ZERO
		var cup_arch: float = get_mid_top_cup_arch(mid_id) if has_sealed_mid else 0.0
		if inner_id == &"inner_03a_pastoral_offshoulder" and _is_strapless_mid(mid_id):
			# its flounce hangs over the edge of the corset: cut only the cloth below the flounce
			occ_prof = Vector4(occ_prof.x, 1.160, 1.155, 1.155)
			cup_arch = 0.0
		var occ_width: float = clampf(occ_prof.z / 1.116, 0.85, 1.16) * minf(1.0, appearance.get_shoulder_share())
		if has_sealed_mid:
			occ_prof = _shape_occlusion_profile(occ_prof, profile)
		var bot_occ_y: float = appearance.get_shaped_height(0.892) if (bot_opaque and not peek_base_or_mannequin) else -1.0
		for im_v: Variant in (_wardrobe_slot_mats["INNER_TOP"] as Array):
			if im_v is ShaderMaterial:
				var imat: ShaderMaterial = im_v as ShaderMaterial
				imat.set_shader_parameter("occluded_mid_top_profile", occ_prof)
				imat.set_shader_parameter("occluded_mid_top_cup_arch", cup_arch)
				imat.set_shader_parameter("occluded_mid_top_width", occ_width)
				imat.set_shader_parameter("occluded_bottom_max_y", bot_occ_y)
				if imat.next_pass is ShaderMaterial:
					var np_mat: ShaderMaterial = imat.next_pass as ShaderMaterial
					np_mat.set_shader_parameter("occluded_mid_top_profile", occ_prof)
					np_mat.set_shader_parameter("occluded_mid_top_cup_arch", cup_arch)
					np_mat.set_shader_parameter("occluded_mid_top_width", occ_width)
					np_mat.set_shader_parameter("occluded_bottom_max_y", bot_occ_y)

	# Dress coat/cape tucks apply after the cloth bind so the cloth lattice keeps its full skirt rest width
	_set_slot_morph("BOTTOM", "Tuck_Coat", under_coat)
	_set_slot_morph("BOTTOM", "Tuck_Coat_Skirt", under_coat * _coat_skirt_share())
	_set_slot_morph("BOTTOM", "Tuck_Cape", 1.0 if under_cape else 0.0)
	_sync_skinned_garment_visibility()

	# Phase B (Alt B2): Construction-ordered inter-layer contact occlusion bands (0 extra draw calls)
	_sync_layer_contact_bands(profile, has_mid_top, mid_id, has_bottom, outer_id)


func get_wardrobe_slot_meshes(slot_key: String) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if _wardrobe_skinned_nodes.has(slot_key):
		for n: Variant in (_wardrobe_skinned_nodes[slot_key] as Array):
			if n is MeshInstance3D and is_instance_valid(n):
				out.append(n as MeshInstance3D)
	if _wardrobe_socket_nodes.has(slot_key):
		for r: Variant in (_wardrobe_socket_nodes[slot_key] as Array):
			if r is Node and is_instance_valid(r):
				var st: Array[Node] = [r as Node]
				while not st.is_empty():
					var cur: Node = st.pop_back()
					if cur is MeshInstance3D:
						out.append(cur as MeshInstance3D)
					for ch: Node in cur.get_children():
						st.append(ch)
	return out


func get_body_meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if _skeleton == null:
		return out
	for ch: Node in _skeleton.get_children():
		if ch is MeshInstance3D:
			var mi: MeshInstance3D = ch as MeshInstance3D
			var nm: String = mi.name.to_lower()
			if nm.contains("body") or (not _is_mounted_garment_mesh(mi)):
				out.append(mi)
	return out


func _is_mounted_garment_mesh(mi: MeshInstance3D) -> bool:
	for sk: Variant in _wardrobe_skinned_nodes.keys():
		if (_wardrobe_skinned_nodes[sk] as Array).has(mi):
			return true
	return false


func _sync_layer_contact_bands(
	profile: PrincessProfile,
	has_mid_top: bool,
	mid_id: StringName,
	has_bottom: bool,
	outer_id: StringName
) -> void:
	var bot_id: StringName = profile.get_equipped_item("BOTTOM")
	var has_outer: bool = (not outer_id.is_empty()) and (outer_id != &"none")

	# 1. Skirt / Skort / Bloomers / Breeches hem contact shadow onto LEGWEAR & bare Princess_Body legs
	var leg_hem_y: float = -10.0
	if has_bottom and bot_id != &"bottom_08a_swashbuckler_sash_trousers":
		match bot_id:
			&"dress_03a_midnight_star_gown", &"dress_04a_ranger_riding_dress":
				leg_hem_y = -10.0 # slit or breeches below: a hem shadow would cross bare leg
			&"bottom_02b_boxpleat_laced_skort", &"bottom_05b_lace_pumpkin_bloomers":
				leg_hem_y = appearance.get_shaped_height(0.65)
			&"bottom_04b_aristocrat_knee_breeches":
				leg_hem_y = appearance.get_shaped_height(0.49)
			&"bottom_06a_armored_tasset_skirt":
				leg_hem_y = appearance.get_shaped_height(0.58)
			_:
				leg_hem_y = appearance.get_shaped_height(0.55)
	var leg_bands: Vector4 = Vector4(leg_hem_y, -10.0, -10.0, 1.0 if leg_hem_y > 0.0 else 0.0)

	for bm: ShaderMaterial in _body_mats:
		bm.set_shader_parameter("layer_contact_bands", leg_bands)

	# 2. Mid-top corset/cuirass upper edge & open outer-coat lapel contact bands onto INNER_TOP
	var bust_edge_y: float = -10.0
	if has_mid_top:
		var mid_occ: Vector4 = get_mid_top_occlusion_profile(mid_id, has_bottom)
		bust_edge_y = _shape_occlusion_profile(mid_occ, profile).y if mid_occ.y > 0.1 else appearance.get_shaped_height(1.18)
	var coat_open_x: float = -10.0
	if has_outer:
		match outer_id:
			&"outer_01a_open_cavalier_longcoat", &"outer_04a_courser_splittail_duster", &"outer_07a_sky_captain_shearling_coat", &"outer_08a_valkyrie_winged_surcoat":
				coat_open_x = 0.068
			&"outer_02a_sovereign_ermine_mantle", &"outer_05b_woodland_swallowtail_capelet", &"outer_06a_gossamer_fairy_shawl":
				coat_open_x = 0.078
			&"outer_03b_cropped_matador_bolero":
				coat_open_x = 0.072
			_:
				coat_open_x = 0.072
	var inner_active: bool = (bust_edge_y > 0.0) or (coat_open_x > 0.0)
	var inner_bands: Vector4 = Vector4(-10.0, bust_edge_y, coat_open_x, 2.0 if inner_active else 0.0)

	# 3. Mid-top waist peplum & open outer-coat flank contact bands onto BOTTOM
	var waist_peplum_y: float = appearance.get_shaped_height(0.95) if has_mid_top else -10.0
	var bot_active: bool = (waist_peplum_y > 0.0) or (coat_open_x > 0.0)
	var bottom_bands: Vector4 = Vector4(waist_peplum_y, -10.0, coat_open_x, 3.0 if bot_active else 0.0)

	for sk_v: Variant in _wardrobe_slot_mats.keys():
		var sk: String = String(sk_v)
		var slot_bands: Vector4 = Vector4(-10.0, -10.0, -10.0, 0.0)
		if sk == "LEGWEAR":
			slot_bands = leg_bands
		elif sk == "INNER_TOP":
			slot_bands = inner_bands
		elif sk == "BOTTOM":
			slot_bands = bottom_bands
		for sm_v: Variant in (_wardrobe_slot_mats[sk_v] as Array):
			if sm_v is ShaderMaterial:
				(sm_v as ShaderMaterial).set_shader_parameter("layer_contact_bands", slot_bands)


func _bind_continuum_cloth_meshes() -> void:
	if _layered_cloth_mod == null or not is_instance_valid(_layered_cloth_mod):
		return
	var skirt_meshes: Array[MeshInstance3D] = []
	var outer_meshes: Array[MeshInstance3D] = []
	var outer_uses_skirt_cage: bool = false
	if _wardrobe_skinned_nodes.has("BOTTOM"):
		for n: Variant in (_wardrobe_skinned_nodes["BOTTOM"] as Array):
			if n is MeshInstance3D and is_instance_valid(n):
				skirt_meshes.append(n as MeshInstance3D)
	if _wardrobe_skinned_nodes.has("OUTER_COAT"):
		var outer_id: StringName = _equipped_wardrobe_ids.get("OUTER_COAT", &"") as StringName
		var wdb: Node = get_node_or_null("/root/WardrobeDB")
		var outer_g: GarmentData = (wdb.call("get_garment", outer_id) as GarmentData) if (wdb != null and not outer_id.is_empty()) else null
		var outer_has_cape: bool = false
		var outer_has_skirt: bool = false
		if outer_g != null:
			for ch_n: String in outer_g.active_cloth_chains:
				if ch_n.begins_with("Cape_"):
					outer_has_cape = true
				elif ch_n.begins_with("Skirt_"):
					outer_has_skirt = true
		outer_uses_skirt_cage = outer_has_skirt and not outer_has_cape
		for n: Variant in (_wardrobe_skinned_nodes["OUTER_COAT"] as Array):
			if n is MeshInstance3D and is_instance_valid(n):
				if outer_has_cape or outer_has_skirt:
					outer_meshes.append(n as MeshInstance3D)
	var sleeve_meshes: Array[MeshInstance3D] = []
	for slot_key: String in ["INNER_TOP", "MID_TOP", "GLOVES"]:
		sleeve_meshes.append_array(get_wardrobe_slot_meshes(slot_key))
	_layered_cloth_mod.bind_continuum_meshes(skirt_meshes, outer_meshes, outer_uses_skirt_cage, sleeve_meshes)
	_sync_hair_back_cover()


func _sync_hair_back_cover() -> void:
	var cape: ContinuumClothLattice = _layered_cloth_mod.get_outer_lattice() if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod) else null
	var drape: TriangleMesh = cape.drape_surface() if cape != null and not _wardrobe_skinned_nodes.get("OUTER_COAT", []).is_empty() else null
	for hmod: AnimeHairPhysicsModifier3D in _hair_physics_modifiers:
		if is_instance_valid(hmod):
			if drape != null:
				hmod.set_back_cover(drape, cape.parent_bone_idx, cape.parent_bind_inv)
			else:
				hmod.set_back_cover(null)


func _count_simulator_joints(sim: SpringBoneSimulator3D) -> int:
	if sim == null or not is_instance_valid(sim) or not sim.active:
		return 0
	var skel: Skeleton3D = sim.get_parent() as Skeleton3D
	if skel == null:
		return 0
	var total: int = 0
	for si: int in range(sim.setting_count):
		var r_idx: int = sim.get_root_bone(si)
		var e_idx: int = sim.get_end_bone(si)
		if r_idx < 0 or e_idx < 0:
			continue
		var cur: int = e_idx
		var steps: int = 1
		while cur >= 0 and cur != r_idx and steps < 16:
			cur = skel.get_bone_parent(cur)
			steps += 1
		total += steps
	return total


func _apply_chain_trim(sim: SpringBoneSimulator3D, max_links_per_chain: int, max_chains: int) -> int:
	var skel: Skeleton3D = sim.get_parent() as Skeleton3D
	if skel == null:
		return 0
	var full_chains: Array = sim.get_meta("full_chains", []) as Array
	if full_chains.is_empty():
		return _count_simulator_joints(sim)

	var is_socket: bool = bool(sim.get_meta("is_socket_dyn", false))
	var float_grav: float = float(sim.get_meta("float_gravity_scale", 1.0))
	var hair_slot: int = int(sim.get_meta("hair_slot", HairRigHelper.HAIR_SLOT_BACK))
	var use_count: int = mini(full_chains.size(), max_chains)
	sim.setting_count = use_count
	var total_joints: int = 0

	for ci: int in range(use_count):
		var ch: Dictionary = full_chains[ci] as Dictionary
		var r_idx: int = int(ch["root"])
		var full_e: int = int(ch["end"])
		var e_idx: int = full_e
		var joints: int = int(ch["count"])

		if joints > max_links_per_chain:
			# Walk down from root along the chain to max_links_per_chain bones
			var path_bones: Array[int] = []
			var cur: int = full_e
			var guard_i: int = 0
			while cur >= 0 and guard_i < 16:
				path_bones.append(cur)
				if cur == r_idx:
					break
				cur = skel.get_bone_parent(cur)
				guard_i += 1
			path_bones.reverse()
			if path_bones.size() >= max_links_per_chain:
				e_idx = path_bones[max_links_per_chain - 1]
				joints = max_links_per_chain

		sim.set_root_bone(ci, r_idx)
		sim.set_end_bone(ci, e_idx)
		if is_socket:
			sim.set_extend_end_bone(ci, true)
			sim.set_end_bone_length(ci, 0.05)
			sim.set_stiffness(ci, 0.30)
			sim.set_drag(ci, 0.16)
			sim.set_gravity(ci, 0.14 * float_grav)
			sim.set_gravity_direction(ci, Vector3(0.0, -1.0, 0.0))
		else:
			var is_bangs: bool = (hair_slot == HairRigHelper.HAIR_SLOT_BANGS)
			sim.set_extend_end_bone(ci, false)
			sim.set_stiffness(ci, 1.65 if is_bangs else 0.95)
			sim.set_drag(ci, 0.42 if is_bangs else 0.32)
			sim.set_gravity(ci, 0.35 if is_bangs else 0.55)
			sim.set_gravity_direction(ci, Vector3(0.0, -1.0, 0.0))
			sim.set_radius(ci, 0.016 if is_bangs else 0.020)
			sim.set_enable_all_child_collisions(ci, true)
		total_joints += joints
	return total_joints


func _socket_slot_priority(slot_key: String) -> int:
	match slot_key:
		"HAT": return 0
		"CROWN": return 1
		"EARRINGS": return 2
		"EYEWEAR": return 3
		"BRACELETS": return 4
		"RINGS": return 5
		_: return 6


func _enforce_spring_bone_budget() -> void:
	# Hard <= 28 active simulated CPU spring joints per racer (architecture.md §1).
	# When LayeredClothPhysicsModifier3D runs on Vulkan GLSL Compute (0 CPU spring-bone cost),
	# do not starve hair chains (e.g. twin royal braids) of their full 5-link CPU continuum budget!
	var used: int = 0
	var has_cloth: bool = false
	var cloth_on_gpu: bool = false
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod) and _layered_cloth_mod.active:
		cloth_on_gpu = _layered_cloth_mod.is_using_gpu_compute()
		if not cloth_on_gpu:
			used += _layered_cloth_mod.get_active_joint_count()
		has_cloth = _layered_cloth_mod.get_active_joint_count() > 0
	elif _cloth_cage_sim != null and is_instance_valid(_cloth_cage_sim) and bool(_cloth_cage_sim.get_meta("logic_enabled", false)):
		_cloth_cage_sim.active = true
		used += _count_simulator_joints(_cloth_cage_sim)
		has_cloth = used > 0

	# Estimate full hair + socket demand to decide if hair should use 2-link stride compression
	var hair_full_total: int = 0
	for hsim: SpringBoneSimulator3D in _spring_simulators:
		if not is_instance_valid(hsim):
			continue
		for ch_v: Variant in (hsim.get_meta("full_chains", []) as Array):
			hair_full_total += int((ch_v as Dictionary).get("count", 0))

	var socket_full_total: int = 0
	for ssim: SpringBoneSimulator3D in _wardrobe_spring_simulators:
		if not is_instance_valid(ssim):
			continue
		for ch_v: Variant in (ssim.get_meta("full_chains", []) as Array):
			socket_full_total += int((ch_v as Dictionary).get("count", 0))

	var need_compress: bool = (used + hair_full_total + socket_full_total) > MAX_ACTIVE_SPRING_BONES

	# 1. Hair continuum modifiers & legacy simulators (highest visual priority, strictly <= MAX_ACTIVE_SPRING_BONES).
	# Prioritize BACK hair (long twin braids / ponytails seen from chase camera!) before short forehead bangs so back braids NEVER starve!
	var ordered_hmods: Array[AnimeHairPhysicsModifier3D] = []
	for hm_back: AnimeHairPhysicsModifier3D in _hair_physics_modifiers:
		if is_instance_valid(hm_back) and not hm_back.is_bangs_slot:
			ordered_hmods.append(hm_back)
	for hm_bangs: AnimeHairPhysicsModifier3D in _hair_physics_modifiers:
		if is_instance_valid(hm_bangs) and hm_bangs.is_bangs_slot:
			ordered_hmods.append(hm_bangs)

	for hmod: AnimeHairPhysicsModifier3D in ordered_hmods:
		if not is_instance_valid(hmod):
			continue
		var rem_h: int = MAX_ACTIVE_SPRING_BONES - used
		if rem_h < 2:
			hmod.set_max_active_joints(0)
			hmod.set_meta("logic_enabled", false)
			hmod.active = false
			continue
		hmod.set_max_active_joints(rem_h)
		hmod.set_meta("logic_enabled", true)
		hmod.active = true
		used += hmod.get_active_joint_count()

	for hsim: SpringBoneSimulator3D in _spring_simulators:
		if not is_instance_valid(hsim):
			continue
		var rem: int = MAX_ACTIVE_SPRING_BONES - used
		if rem < 2:
			hsim.set_meta("logic_enabled", false)
			hsim.active = false
			continue
		var max_links: int = 2 if (need_compress and (has_cloth or socket_full_total > 0)) else 6
		var max_chains: int = maxi(1, rem / max_links)
		var added: int = _apply_chain_trim(hsim, max_links, max_chains)
		if added > 0 and used + added <= MAX_ACTIVE_SPRING_BONES:
			hsim.set_meta("logic_enabled", true)
			hsim.active = true
			used += added
		else:
			hsim.set_meta("logic_enabled", false)
			hsim.active = false

	# 2. Socket simulators (HAT > CROWN > EARRINGS > EYEWEAR > BRACELETS > RINGS; excess charms rely on GPU UV.y flutter)
	var sorted_sockets: Array[SpringBoneSimulator3D] = []
	for ssim: SpringBoneSimulator3D in _wardrobe_spring_simulators:
		if is_instance_valid(ssim):
			sorted_sockets.append(ssim)
	sorted_sockets.sort_custom(func(a: SpringBoneSimulator3D, b: SpringBoneSimulator3D) -> bool:
		return _socket_slot_priority(String(a.get_meta("slot_key", ""))) < _socket_slot_priority(String(b.get_meta("slot_key", "")))
	)

	for ssim: SpringBoneSimulator3D in sorted_sockets:
		var rem: int = MAX_ACTIVE_SPRING_BONES - used
		if rem < 2:
			ssim.set_meta("logic_enabled", false)
			ssim.active = false
			continue
		var full_c: Array = ssim.get_meta("full_chains", []) as Array
		var sim_full_joints: int = 0
		for ch_v: Variant in full_c:
			sim_full_joints += int((ch_v as Dictionary).get("count", 0))
		var max_links: int = 6 if sim_full_joints <= rem else 2
		var max_chains: int = full_c.size() if max_links == 6 else mini(full_c.size(), rem / 2)
		if max_chains <= 0:
			ssim.set_meta("logic_enabled", false)
			ssim.active = false
			continue
		var added: int = _apply_chain_trim(ssim, max_links, max_chains)
		if added > 0 and used + added <= MAX_ACTIVE_SPRING_BONES:
			ssim.set_meta("logic_enabled", true)
			ssim.active = true
			used += added
		else:
			ssim.set_meta("logic_enabled", false)
			ssim.active = false

	# 3. Ground-truth total active spring joint count across ALL simulators
	var actual_total: int = 0
	for hmod: AnimeHairPhysicsModifier3D in _hair_physics_modifiers:
		if is_instance_valid(hmod) and hmod.active:
			actual_total += hmod.get_active_joint_count()
	for hsim: SpringBoneSimulator3D in _spring_simulators:
		actual_total += _count_simulator_joints(hsim)
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod) and _layered_cloth_mod.active:
		actual_total += _layered_cloth_mod.get_active_joint_count()
	elif _cloth_cage_sim != null and is_instance_valid(_cloth_cage_sim):
		actual_total += _count_simulator_joints(_cloth_cage_sim)
	for ssim: SpringBoneSimulator3D in _wardrobe_spring_simulators:
		actual_total += _count_simulator_joints(ssim)
	_active_spring_bones = actual_total


func _set_slot_morph(slot_key: String, morph_name: String, weight: float) -> void:
	if not _wardrobe_skinned_nodes.has(slot_key):
		return
	var arr: Array = _wardrobe_skinned_nodes[slot_key] as Array
	for n: Variant in arr:
		if n is MeshInstance3D and is_instance_valid(n):
			var mi: MeshInstance3D = n as MeshInstance3D
			var idx: int = mi.find_blend_shape_by_name(morph_name)
			if idx >= 0:
				mi.set_blend_shape_value(idx, weight)


func _sync_hat_crown_clamp_to_hair() -> void:
	for hm: ShaderMaterial in _hair_mats:
		hm.set_shader_parameter("hat_crown_compress", _active_hat_compress)
		hm.set_shader_parameter("hat_brim_y_local", _active_hat_brim_y)
	for hom: ShaderMaterial in _hair_outline_mats:
		hom.set_shader_parameter("hat_crown_compress", _active_hat_compress)
		hom.set_shader_parameter("hat_brim_y_local", _active_hat_brim_y)
	for hmod: AnimeHairPhysicsModifier3D in _hair_physics_modifiers:
		if hmod != null and is_instance_valid(hmod):
			hmod.set_hat_collider_state(_active_hat_compress, _active_hat_brim_y)


func _sync_aero_targets() -> void:
	if aero == null:
		return
	var sims: Array[SpringBoneSimulator3D] = []
	for s: SpringBoneSimulator3D in _spring_simulators:
		if is_instance_valid(s):
			sims.append(s)
	for ws: SpringBoneSimulator3D in _wardrobe_spring_simulators:
		if is_instance_valid(ws):
			sims.append(ws)
	if _cloth_cage_sim != null and is_instance_valid(_cloth_cage_sim) and _cloth_cage_sim.active:
		sims.append(_cloth_cage_sim)

	var mats: Array[ShaderMaterial] = []
	for hm: ShaderMaterial in _hair_mats:
		mats.append(hm)
	for sk: Variant in _wardrobe_slot_mats.keys():
		var arr: Array = _wardrobe_slot_mats[sk] as Array
		for m: Variant in arr:
			if m is ShaderMaterial:
				mats.append(m as ShaderMaterial)
	aero.set_targets(sims, mats)
	aero.set_hair_physics_modifiers(_hair_physics_modifiers)
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
		aero.set_layered_cloth_modifier(_layered_cloth_mod)
	if _cloth_cage_sim != null and is_instance_valid(_cloth_cage_sim):
		var cnames: PackedStringArray = _cloth_cage_sim.get_meta("chain_names", PackedStringArray()) as PackedStringArray
		aero.set_cloth_cage_simulator(_cloth_cage_sim, cnames)


# =============================================================================
# V10 Royal Wooden Training Armory Socket Attachment & Bow Draw IK Helpers
# =============================================================================
func get_equipped_training_weapon_id() -> StringName:
	return _equipped_weapon_id


func get_equipped_training_weapon_data() -> WeaponData:
	return _equipped_weapon_data


func get_equipped_training_weapon_node() -> Node3D:
	return _equipped_weapon_node


func clear_training_weapon() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	for sim_w: SpringBoneSimulator3D in _weapon_spring_sims:
		if is_instance_valid(sim_w):
			if gm != null and gm.has_method("unregister_spring_simulator"):
				gm.call("unregister_spring_simulator", sim_w)
	_weapon_spring_sims.clear()
	_weapon_mats.clear()
	if _nocked_arrow_node != null and is_instance_valid(_nocked_arrow_node):
		if _nocked_arrow_node.get_parent() != null:
			_nocked_arrow_node.get_parent().remove_child(_nocked_arrow_node)
		_nocked_arrow_node.queue_free()
	_nocked_arrow_node = null
	if _equipped_weapon_node != null and is_instance_valid(_equipped_weapon_node):
		if _equipped_weapon_node.get_parent() != null:
			_equipped_weapon_node.get_parent().remove_child(_equipped_weapon_node)
		_equipped_weapon_node.queue_free()
	_equipped_weapon_node = null
	_equipped_weapon_skel = null
	if _equipped_quiver_node != null and is_instance_valid(_equipped_quiver_node):
		if _equipped_quiver_node.get_parent() != null:
			_equipped_quiver_node.get_parent().remove_child(_equipped_quiver_node)
		_equipped_quiver_node.queue_free()
	_equipped_quiver_node = null
	_equipped_weapon_data = null
	_equipped_weapon_id = &"unarmed"


func _resolve_weapon_socket_parent(socket_key: String) -> BoneAttachment3D:
	match socket_key:
		"weapon_grip_l":
			return _l_hand_attach
		"quiver_hip_r":
			return _hips_attach
		"back_holster":
			return _chest_attach
		_:
			return _r_hand_attach


func _instantiate_styled_weapon_glb(glb_path: String, pal: PackedColorArray, flutter_strength: float) -> Node3D:
	if glb_path.is_empty() or not ResourceLoader.exists(glb_path):
		return null
	var packed: Resource = ResourceLoader.load(glb_path)
	if not (packed is PackedScene):
		return null
	var inst: Node = (packed as PackedScene).instantiate()
	if not (inst is Node3D):
		inst.queue_free()
		return null
	var root_n: Node3D = inst as Node3D

	var dummy_g: GarmentData = GarmentData.new()
	dummy_g.id = &"wooden_training_armory"
	dummy_g.slot = GarmentData.GarmentSlot.HAT
	dummy_g.fabric_class = GarmentData.FabricMaterialClass.SUPPLE_LEATHER
	dummy_g.wind_flutter_strength = flutter_strength
	dummy_g.default_palette = pal

	var st: Array[Node] = [root_n]
	while not st.is_empty():
		var cur: Node = st.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.skin != null:
				mi.skin = mi.skin.duplicate() as Skin
			_apply_garment_materials_to_mesh(mi, dummy_g, pal, _weapon_mats, null)
		elif cur is Skeleton3D:
			var skel_w: Skeleton3D = cur as Skeleton3D
			var dyn_roots: Array[int] = []
			for bi: int in range(skel_w.get_bone_count()):
				var bn: String = skel_w.get_bone_name(bi)
				if bn.contains("Dyn_") and bn.ends_with("_01"):
					dyn_roots.append(bi)
			if not dyn_roots.is_empty():
				var sim: SpringBoneSimulator3D = SpringBoneSimulator3D.new()
				sim.name = "WeaponDynSpringSim"
				sim.set_meta("is_socket_dyn", true)
				sim.set_meta("logic_enabled", true)
				skel_w.add_child(sim)
				var sidx: int = 0
				for r_idx: int in dyn_roots:
					var end_idx: int = r_idx
					var c_idx: int = r_idx
					while true:
						var kids: PackedInt32Array = skel_w.get_bone_children(c_idx)
						if kids.is_empty():
							break
						c_idx = kids[0]
						end_idx = c_idx
					sim.setting_count = sidx + 1
					sim.set_root_bone(sidx, r_idx)
					sim.set_end_bone(sidx, end_idx)
					sim.set_extend_end_bone(sidx, true)
					sim.set_end_bone_length(sidx, 0.05)
					sim.set_stiffness(sidx, 0.34)
					sim.set_drag(sidx, 0.18)
					sim.set_gravity(sidx, 0.14)
					sim.set_gravity_direction(sidx, Vector3(0.0, -1.0, 0.0))
					sidx += 1
				_weapon_spring_sims.append(sim)
				var gm: Node = get_node_or_null("/root/GraphicsManager")
				if gm != null and gm.has_method("register_spring_simulator"):
					gm.call("register_spring_simulator", sim)
		for ch: Node in cur.get_children():
			st.append(ch)
	return root_n


func equip_training_weapon(weapon_id: StringName) -> bool:
	ensure_initialized()
	clear_training_weapon()
	var wid_str: String = String(weapon_id).to_lower()
	if wid_str.is_empty() or wid_str == "unarmed" or wid_str == "none":
		return true
	if not TRAINING_WEAPON_PATHS.has(wid_str):
		push_warning("PrincessCharacter: Unknown training weapon '%s'" % wid_str)
		return false
	var tres_path: String = String(TRAINING_WEAPON_PATHS[wid_str])
	if not ResourceLoader.exists(tres_path):
		return false
	var wdata: WeaponData = ResourceLoader.load(tres_path) as WeaponData
	if wdata == null or not wdata.is_valid():
		return false

	var sk_key: String = String(wdata.socket_id)
	var parent_att: BoneAttachment3D = _resolve_weapon_socket_parent(sk_key)
	if parent_att == null:
		return false

	var w_node: Node3D = _instantiate_styled_weapon_glb(wdata.scene_path, wdata.default_palette, wdata.wind_flutter_strength)
	if w_node == null:
		return false
	w_node.name = "EquippedWeapon_" + wid_str
	var w_base_xf: Transform3D = _get_socket_transform(sk_key)
	if wid_str == "wooden_lance":
		# Hold jousting lance slightly closer to the weighted butt grip & cant gently forward-outward so the pommel NEVER skewers royal capes!
		var lance_cant: Basis = Basis(Vector3.FORWARD, deg_to_rad(8.0)) * Basis(Vector3.RIGHT, deg_to_rad(-14.0))
		var new_b: Basis = w_base_xf.basis * lance_cant
		var grip_slide: Vector3 = new_b.y * (0.28 if _has_equipped_outer_coat() else 0.14)
		w_base_xf = Transform3D(new_b, w_base_xf.origin + grip_slide)
	w_node.transform = w_base_xf
	parent_att.add_child(w_node)
	_equipped_weapon_node = w_node
	_equipped_weapon_skel = w_node.find_child("Skeleton3D", true, false) as Skeleton3D
	if _equipped_weapon_skel == null:
		var st_sk: Array[Node] = [w_node]
		while not st_sk.is_empty():
			var c_sk: Node = st_sk.pop_back()
			if c_sk is Skeleton3D:
				_equipped_weapon_skel = c_sk as Skeleton3D
				break
			for ch_sk: Node in c_sk.get_children():
				st_sk.append(ch_sk)

	if not wdata.companion_quiver_path.is_empty():
		var q_sk: String = String(wdata.companion_quiver_socket_id)
		var q_att: BoneAttachment3D = _resolve_weapon_socket_parent(q_sk)
		var q_node: Node3D = _instantiate_styled_weapon_glb(wdata.companion_quiver_path, wdata.companion_quiver_palette, 0.08)
		if q_att != null and q_node != null:
			q_node.name = "EquippedPracticeQuiver"
			q_att.add_child(q_node)
			_equipped_quiver_node = q_node
			var ac_q: PrincessAnimationController = get_animation_controller()
			set_quiver_mounted_posture((ac_q != null and ac_q.is_mounted_mode) or _mounted_env_active)

	if not wdata.projectile_arrow_path.is_empty():
		var a_pal: PackedColorArray = PackedColorArray([
			Color(0.839, 0.682, 0.471, 1.0),
			Color(0.659, 0.118, 0.227, 1.0),
			Color(0.910, 0.761, 0.369, 1.0),
		])
		var a_node: Node3D = _instantiate_styled_weapon_glb(wdata.projectile_arrow_path, a_pal, 0.0)
		if a_node != null:
			a_node.name = "NockedPracticeArrow"
			a_node.visible = false
			w_node.add_child(a_node)
			_nocked_arrow_node = a_node

	_equipped_weapon_data = wdata
	_equipped_weapon_id = StringName(wid_str)
	set_bow_draw_state(0.0, wid_str == "wooden_bow")
	_sync_atmosphere_to_materials()
	return true


func set_bow_draw_state(draw_ratio: float, show_nocked_arrow: bool = true) -> void:
	var t: float = clampf(draw_ratio, 0.0, 1.0)
	var max_pull_m: float = 0.44
	if _equipped_weapon_skel != null and is_instance_valid(_equipped_weapon_skel):
		var b_nock: int = _equipped_weapon_skel.find_bone("BowStringNock")
		var b_lu: int = _equipped_weapon_skel.find_bone("BowLimb_Upper")
		var b_ll: int = _equipped_weapon_skel.find_bone("BowLimb_Lower")
		if b_nock >= 0:
			var rest_n: Transform3D = _equipped_weapon_skel.get_bone_rest(b_nock)
			_equipped_weapon_skel.set_bone_pose_position(b_nock, rest_n.origin + Vector3(-max_pull_m * t, 0.0, 0.0))
		if b_lu >= 0:
			var rest_lu: Quaternion = _equipped_weapon_skel.get_bone_rest(b_lu).basis.get_rotation_quaternion()
			_equipped_weapon_skel.set_bone_pose_rotation(b_lu, (rest_lu * Quaternion(Vector3.BACK, deg_to_rad(14.5 * t))).normalized())
		if b_ll >= 0:
			var rest_ll: Quaternion = _equipped_weapon_skel.get_bone_rest(b_ll).basis.get_rotation_quaternion()
			_equipped_weapon_skel.set_bone_pose_rotation(b_ll, (rest_ll * Quaternion(Vector3.FORWARD, deg_to_rad(14.5 * t))).normalized())

	if _nocked_arrow_node != null and is_instance_valid(_nocked_arrow_node):
		_nocked_arrow_node.visible = show_nocked_arrow
		if show_nocked_arrow:
			# Arrow GLB has +Y_gl along shaft (0.00 m nock -> +0.78 m blunt head); rotate -90 deg around Z so +Y_gl points along +X_gl (toward target!)
			var nock_x: float = -0.158 - max_pull_m * t
			_nocked_arrow_node.transform = Transform3D(
				Basis(Vector3.BACK, deg_to_rad(-90.0)),
				Vector3(nock_x, 0.064, -0.020)
			)


func _has_equipped_outer_coat() -> bool:
	if not _wardrobe_skinned_nodes.has("OUTER_COAT"):
		return false
	var arr: Array = _wardrobe_skinned_nodes["OUTER_COAT"] as Array
	return not arr.is_empty()


func set_quiver_mounted_posture(mounted: bool) -> void:
	if _equipped_quiver_node == null or not is_instance_valid(_equipped_quiver_node):
		return
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	var skirt: GarmentData = wdb.call("get_garment", _equipped_wardrobe_ids.get("BOTTOM", &"")) as GarmentData if wdb != null else null
	var radii: Vector4 = skirt.skirt_shell_radii if skirt != null else Vector4.ZERO
	if skirt != null and skirt.quiver_skirt_radius > 0.0:
		radii.z = skirt.quiver_skirt_radius
	_equipped_quiver_node.transform = QuiverOnHip.place(mounted, radii, current_profile)


func set_bow_draw_to_world_target(draw_target_ws: Vector3, show_nocked_arrow: bool = true) -> void:
	if _equipped_weapon_node == null or not is_instance_valid(_equipped_weapon_node):
		return
	var p_local: Vector3 = _equipped_weapon_node.global_transform.affine_inverse() * draw_target_ws
	var shelf_local: Vector3 = Vector3(0.010, 0.066, -0.024)
	var pull_dist: float = clampf(-0.158 - p_local.x, 0.0, 0.62)
	var t_flex: float = clampf(pull_dist / 0.48, 0.0, 1.15)

	if _equipped_weapon_skel != null and is_instance_valid(_equipped_weapon_skel):
		var p_skel: Vector3 = _equipped_weapon_skel.global_transform.affine_inverse() * draw_target_ws
		var b_nock: int = _equipped_weapon_skel.find_bone("BowStringNock")
		var b_lu: int = _equipped_weapon_skel.find_bone("BowLimb_Upper")
		var b_ll: int = _equipped_weapon_skel.find_bone("BowLimb_Lower")
		if b_nock >= 0:
			_equipped_weapon_skel.set_bone_pose_position(b_nock, p_skel)
		if b_lu >= 0:
			var rest_lu: Quaternion = _equipped_weapon_skel.get_bone_rest(b_lu).basis.get_rotation_quaternion()
			_equipped_weapon_skel.set_bone_pose_rotation(b_lu, (rest_lu * Quaternion(Vector3.BACK, deg_to_rad(15.0 * t_flex))).normalized())
		if b_ll >= 0:
			var rest_ll: Quaternion = _equipped_weapon_skel.get_bone_rest(b_ll).basis.get_rotation_quaternion()
			_equipped_weapon_skel.set_bone_pose_rotation(b_ll, (rest_ll * Quaternion(Vector3.FORWARD, deg_to_rad(15.0 * t_flex))).normalized())

	if _nocked_arrow_node != null and is_instance_valid(_nocked_arrow_node):
		_nocked_arrow_node.visible = show_nocked_arrow
		if show_nocked_arrow:
			var shaft_dir: Vector3 = (shelf_local - p_local).normalized()
			if shaft_dir.length_squared() < 1e-5:
				shaft_dir = Vector3.RIGHT
			var x_orth: Vector3 = shaft_dir.cross(Vector3.FORWARD)
			if x_orth.length_squared() < 1e-5:
				x_orth = shaft_dir.cross(Vector3.UP)
			x_orth = x_orth.normalized()
			var z_orth: Vector3 = x_orth.cross(shaft_dir).normalized()
			_nocked_arrow_node.transform = Transform3D(Basis(x_orth, shaft_dir, z_orth), p_local)


func get_bow_arrow_shelf_world() -> Vector3:
	if _equipped_weapon_node != null and is_instance_valid(_equipped_weapon_node) and _equipped_weapon_node.is_inside_tree():
		return _equipped_weapon_node.global_transform * Vector3(0.18, 0.066, -0.024)
	if _l_hand_attach != null and is_instance_valid(_l_hand_attach) and _l_hand_attach.is_inside_tree():
		return _l_hand_attach.global_position + Vector3(0.0, 0.06, 0.0)
	return global_position + Vector3(0.0, 1.38, 0.0)


func set_weapon_charge_glow(intensity: float, tint_col: Color = Color(1.0, 0.85, 0.36, 1.0)) -> void:
	var clamped_i: float = clampf(intensity, 0.0, 2.2)
	var roots: Array[Node] = []
	if _equipped_weapon_node != null and is_instance_valid(_equipped_weapon_node):
		roots.append(_equipped_weapon_node)
	if _nocked_arrow_node != null and is_instance_valid(_nocked_arrow_node):
		roots.append(_nocked_arrow_node)
	for rn: Node in roots:
		var st: Array[Node] = [rn]
		while not st.is_empty():
			var cur: Node = st.pop_back()
			if cur is MeshInstance3D:
				var mi: MeshInstance3D = cur as MeshInstance3D
				if mi.mesh != null:
					for si: int in range(mi.mesh.get_surface_count()):
						var mat: Material = mi.get_surface_override_material(si)
						if mat == null:
							mat = mi.get_active_material(si)
						if mat is ShaderMaterial:
							var sm: ShaderMaterial = mat as ShaderMaterial
							sm.set_shader_parameter("weapon_charge_glow", clamped_i)
							sm.set_shader_parameter("weapon_charge_color", tint_col)
			for ch: Node in cur.get_children():
				st.append(ch)


func set_first_person_head_hidden(hidden: bool) -> void:
	# Option A2 True First-Person Bow ADS: cleanly hide head/hair/face/hats so eye camera has 0 clipping, restore instantly on RMB release!
	var vis: bool = not hidden
	if _scalp_slot != null and is_instance_valid(_scalp_slot):
		_scalp_slot.visible = vis
	if _bangs_slot != null and is_instance_valid(_bangs_slot):
		_bangs_slot.visible = vis
	if _back_slot != null and is_instance_valid(_back_slot):
		_back_slot.visible = vis
	for sk_k: String in ["HAT", "CROWN", "HEADBAND", "GLASSES", "EARRINGS", "HAIR_ACC_L", "HAIR_ACC_R"]:
		if _wardrobe_socket_nodes.has(sk_k):
			var arr_sn: Array = _wardrobe_socket_nodes[sk_k] as Array
			for sn_v: Variant in arr_sn:
				if sn_v is Node3D and is_instance_valid(sn_v):
					(sn_v as Node3D).visible = vis
	if appearance != null and is_instance_valid(appearance):
		var st_a: Array[Node] = [appearance]
		while not st_a.is_empty():
			var cn: Node = st_a.pop_back()
			if cn is MeshInstance3D:
				var nlow: String = cn.name.to_lower()
				if nlow.contains("face") or nlow.contains("head") or nlow.contains("eye") or nlow.contains("brow") or nlow.contains("lash") or nlow.contains("hair") or nlow.contains("mouth") or nlow.contains("teeth"):
					(cn as MeshInstance3D).visible = vis
			for ch_a: Node in cn.get_children():
				st_a.append(ch_a)
