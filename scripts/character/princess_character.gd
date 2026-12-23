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
var _l_ring_attach: BoneAttachment3D = null
var _r_ring_attach: BoneAttachment3D = null
var _hair_root: Node3D = null
var _scalp_slot: Node3D = null
var _bangs_slot: Node3D = null
var _back_slot: Node3D = null
var _active_guard_sets: Array[Dictionary] = []

var _cloth_cage_sim: SpringBoneSimulator3D = null
var _layered_cloth_mod: LayeredClothPhysicsModifier3D = null
var _hair_physics_modifiers: Array[AnimeHairPhysicsModifier3D] = []
var _wardrobe_skinned_nodes: Dictionary = {} # slot_key -> Array[MeshInstance3D]
var _wardrobe_socket_nodes: Dictionary = {} # slot_key -> Array[Node3D]
var _wardrobe_slot_mats: Dictionary = {} # slot_key -> Array[ShaderMaterial]
var _wardrobe_spring_simulators: Array[SpringBoneSimulator3D] = []
var _equipped_wardrobe_ids: Dictionary = {} # slot_key -> StringName
var _socket_transforms_cache: Dictionary = {}
var _socket_transforms_loaded: bool = false
var _active_hat_compress: float = 0.0
var _active_hat_brim_y: float = 0.065
var _wide_gown_poise_override: bool = false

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

static var _shared_mask_cache: Dictionary = {}


func _ready() -> void:
	ensure_initialized()


func _exit_tree() -> void:
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("unregister_spring_simulator"):
		for sim: SpringBoneSimulator3D in _spring_simulators:
			if is_instance_valid(sim):
				gm.call("unregister_spring_simulator", sim)
		for sim2: SpringBoneSimulator3D in _wardrobe_spring_simulators:
			if is_instance_valid(sim2):
				gm.call("unregister_spring_simulator", sim2)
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


func apply_profile(profile: PrincessProfile, reload_hair: bool = true) -> void:
	ensure_initialized()
	if profile == null:
		return
	current_profile = profile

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
	else:
		update_hair_colors(profile.hair_root_color, profile.hair_tip_color, profile.hair_trim_color)
	for hm: ShaderMaterial in _hair_mats:
		hm.set_shader_parameter("stubble_skin_color", profile.skin_color)
	update_hair_lengths(profile.hair_back_length, profile.hair_bangs_length)

	# 4. Milestone 2: 13-Slot Modular Wardrobe & Accessories
	equip_wardrobe_from_profile(profile, reload_hair)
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


func update_hair_colors(root_color: Color, tip_color: Color, trim_color: Color) -> void:
	for hm: ShaderMaterial in _hair_mats:
		hm.set_shader_parameter("hair_root_color", root_color)
		hm.set_shader_parameter("hair_tip_color", tip_color)
	var hair_iro: Color = root_color.darkened(0.60)
	for hom: ShaderMaterial in _hair_outline_mats:
		hom.set_shader_parameter("outline_color", hair_iro)
	for am: ShaderMaterial in _hair_accessory_mats:
		am.set_shader_parameter("base_tint", trim_color)


func set_hidden_body_zones(bitmask: int) -> void:
	var clamped: int = clampi(bitmask, 0, 127)
	for bm: ShaderMaterial in _body_mats:
		bm.set_shader_parameter("hidden_body_zones", clamped)
	for obm: ShaderMaterial in _outline_body_mats:
		obm.set_shader_parameter("hidden_body_zones", clamped)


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
	_sync_atmosphere_to_materials()
	if _mounted_env_active:
		_sync_mounted_hair_guards()
	hair_equipped.emit(scalp_id, bangs_id, back_id)


func set_mounted_collision_envelope(
	active: bool,
	caps_a_ws: PackedVector3Array,
	caps_b_ws: PackedVector3Array,
	caps_r_ws: PackedFloat32Array
) -> void:
	_mounted_env_active = active and caps_a_ws.size() > 0 and caps_b_ws.size() > 0 and caps_r_ws.size() > 0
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
		for m: Variant in mats:
			if not (m is ShaderMaterial):
				continue
			var smat: ShaderMaterial = m as ShaderMaterial
			_apply_mounted_env_uniforms(smat, _mounted_env_active, tier_off, n)
			if smat.next_pass is ShaderMaterial:
				_apply_mounted_env_uniforms(smat.next_pass as ShaderMaterial, _mounted_env_active, tier_off, n)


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

	appearance = PrincessAppearance.new()
	appearance.name = "PrincessAppearance"
	add_child(appearance)
	appearance.bind_rig(_rig_root)
	_skeleton = appearance.get_skeleton()

	_apply_canonical_materials()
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

	_l_ring_attach = BoneAttachment3D.new()
	_l_ring_attach.name = "LeftRingAttachment"
	_l_ring_attach.bone_name = "LeftRingProximal"
	_skeleton.add_child(_l_ring_attach)

	_r_ring_attach = BoneAttachment3D.new()
	_r_ring_attach.name = "RightRingAttachment"
	_r_ring_attach.bone_name = "RightRingProximal"
	_skeleton.add_child(_r_ring_attach)


func _apply_canonical_materials() -> void:
	var uber_shader: Shader = ResourceLoader.load(UBER_SHADER_PATH) as Shader
	var outline_shader: Shader = ResourceLoader.load(OUTLINE_SHADER_PATH) as Shader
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
		var mp: Dictionary = cfg.get_class_params(int(gdata.fabric_class))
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


func equip_wardrobe_from_profile(profile: PrincessProfile, force_reload: bool = false) -> void:
	if profile == null or _skeleton == null:
		return
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb == null:
		return

	var needs_rebuild: bool = force_reload
	if not needs_rebuild:
		for sk: String in GarmentData.SLOT_KEYS:
			var desired: StringName = profile.get_equipped_item(sk)
			if _equipped_wardrobe_ids.get(sk, &"") != desired:
				needs_rebuild = true
				break

	if needs_rebuild:
		_clear_all_wardrobe_slots()
		for sk: String in GarmentData.SLOT_KEYS:
			var item_id: StringName = profile.get_equipped_item(sk)
			_equipped_wardrobe_ids[sk] = item_id
			if item_id.is_empty() or item_id == &"none":
				continue
			var gdata: GarmentData = wdb.call("get_garment", item_id) as GarmentData
			if gdata == null or not gdata.is_valid():
				continue
			var pal: PackedColorArray = profile.get_slot_palette(sk, gdata.default_palette)
			if GarmentData.is_socket_slot(gdata.slot):
				_mount_socket_garment(sk, gdata, pal, profile)
			else:
				_mount_skinned_garment(sk, gdata, pal)
		# Re-apply body proportions & morphs so newly mounted skinned garments match height/morphs immediately
		appearance.apply_profile(profile)
	else:
		# Live-update palettes and socket placement transforms without reloading .glbs
		for sk: String in GarmentData.SLOT_KEYS:
			var item_id: StringName = profile.get_equipped_item(sk)
			if item_id.is_empty() or item_id == &"none":
				continue
			var gdata: GarmentData = wdb.call("get_garment", item_id) as GarmentData
			if gdata == null:
				continue
			var pal: PackedColorArray = profile.get_slot_palette(sk, gdata.default_palette)
			update_wardrobe_slot_palette(sk, pal)
		_refresh_socket_placements(profile)

	_apply_wardrobe_tucks_and_zones(profile)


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
	_active_hat_compress = 0.0
	_active_hat_brim_y = 0.065


static var _shared_couture_cache: Dictionary = {}
static var _custom_user_tex_cache: Dictionary = {}


static func invalidate_custom_tex_cache(path_prefix: String = "") -> void:
	if path_prefix.is_empty():
		_custom_user_tex_cache.clear()
		return
	var to_erase: Array[String] = []
	for k: Variant in _custom_user_tex_cache.keys():
		var ks: String = String(k)
		if ks.begins_with(path_prefix):
			to_erase.append(ks)
	for ek: String in to_erase:
		_custom_user_tex_cache.erase(ek)


static func load_custom_user_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _custom_user_tex_cache.has(path):
		return _custom_user_tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if path.begins_with("res://") and ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	if tex == null:
		var abs_p: String = ProjectSettings.globalize_path(path) if (path.begins_with("user://") or path.begins_with("res://")) else path
		if FileAccess.file_exists(abs_p):
			var img: Image = Image.load_from_file(abs_p)
			if img != null and not img.is_empty():
				img.generate_mipmaps()
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_custom_user_tex_cache[path] = tex
	return tex


static func apply_custom_design_uniforms_to_material(
	mat: ShaderMaterial,
	des: CustomGarmentDesign,
	live_paint_tex: Texture2D = null,
	live_border_tex: Texture2D = null
) -> void:
	if mat == null:
		return
	if des == null:
		mat.set_shader_parameter("use_parametric_cut", false)
		mat.set_shader_parameter("custom_shape_flare", 0.0)
		mat.set_shader_parameter("use_custom_uploaded_tex", false)
		mat.set_shader_parameter("use_custom_paint_overlay", false)
		if mat.next_pass is ShaderMaterial:
			var np0: ShaderMaterial = mat.next_pass as ShaderMaterial
			np0.set_shader_parameter("use_parametric_cut", false)
			np0.set_shader_parameter("custom_shape_flare", 0.0)
			np0.set_shader_parameter("use_custom_paint_overlay", false)
		return

	mat.set_shader_parameter("use_parametric_cut", des.use_parametric_cut)
	mat.set_shader_parameter("cut_hem_v_max", des.cut_hem_v_max)
	mat.set_shader_parameter("cut_neckline_v_min", des.cut_neckline_v_min)
	mat.set_shader_parameter("cut_slit_depth_l", des.cut_slit_depth_l)
	mat.set_shader_parameter("cut_slit_depth_r", des.cut_slit_depth_r)
	mat.set_shader_parameter("cut_slit_angle_u", des.cut_slit_angle_u)
	mat.set_shader_parameter("cut_asymmetry", des.cut_asymmetry)
	mat.set_shader_parameter("cut_scallop_amp", des.cut_scallop_amp)
	mat.set_shader_parameter("cut_scallop_freq", des.cut_scallop_freq)
	mat.set_shader_parameter("cut_edge_trim_width", des.cut_edge_trim_width)
	mat.set_shader_parameter("custom_shape_flare", des.shape_flare)

	var up_tex: Texture2D = load_custom_user_texture(des.uploaded_tex_path)
	mat.set_shader_parameter("use_custom_uploaded_tex", up_tex != null and des.uploaded_blend > 0.001)
	if up_tex != null:
		mat.set_shader_parameter("custom_uploaded_tex", up_tex)
		mat.set_shader_parameter("custom_uv_scale", des.uploaded_uv_scale)
		mat.set_shader_parameter("custom_uv_offset", des.uploaded_uv_offset)
		mat.set_shader_parameter("custom_uv_rot", deg_to_rad(des.uploaded_uv_rot_deg))
		mat.set_shader_parameter("custom_uploaded_as_dye_mask", des.uploaded_as_dye_mask)
		mat.set_shader_parameter("custom_uploaded_blend", des.uploaded_blend)

	var p_tex: Texture2D = live_paint_tex if live_paint_tex != null else load_custom_user_texture(des.baked_overlay_path)
	var b_tex: Texture2D = live_border_tex if live_border_tex != null else load_custom_user_texture(des.baked_cutout_mask_path)
	var has_overlay: bool = (p_tex != null or b_tex != null)
	mat.set_shader_parameter("use_custom_paint_overlay", has_overlay)
	if p_tex != null:
		mat.set_shader_parameter("custom_paint_rgba_tex", p_tex)
	if b_tex != null:
		mat.set_shader_parameter("custom_cutout_border_tex", b_tex)

	if mat.next_pass is ShaderMaterial:
		var omat: ShaderMaterial = mat.next_pass as ShaderMaterial
		omat.set_shader_parameter("use_parametric_cut", des.use_parametric_cut)
		omat.set_shader_parameter("cut_hem_v_max", des.cut_hem_v_max)
		omat.set_shader_parameter("cut_neckline_v_min", des.cut_neckline_v_min)
		omat.set_shader_parameter("cut_slit_depth_l", des.cut_slit_depth_l)
		omat.set_shader_parameter("cut_slit_depth_r", des.cut_slit_depth_r)
		omat.set_shader_parameter("cut_slit_angle_u", des.cut_slit_angle_u)
		omat.set_shader_parameter("cut_asymmetry", des.cut_asymmetry)
		omat.set_shader_parameter("cut_scallop_amp", des.cut_scallop_amp)
		omat.set_shader_parameter("cut_scallop_freq", des.cut_scallop_freq)
		omat.set_shader_parameter("custom_shape_flare", des.shape_flare)
		omat.set_shader_parameter("use_custom_paint_overlay", b_tex != null)
		if b_tex != null:
			omat.set_shader_parameter("custom_cutout_border_tex", b_tex)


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
	has_mixed_sheer_surfaces: bool = false
) -> ShaderMaterial:
	var p0: Color = pal[0] if pal.size() > 0 else Color(0.86, 0.22, 0.36, 1.0)
	var p1: Color = pal[1] if pal.size() > 1 else Color(0.97, 0.94, 0.89, 1.0)
	var p2: Color = pal[2] if pal.size() > 2 else Color(0.92, 0.75, 0.30, 1.0)
	var flip_v: bool = not GarmentData.is_socket_slot(gdata.slot)
	var fclass: int = int(gdata.fabric_class)
	var id_l: String = String(gdata.id).to_lower()
	var is_leg_or_shoe: bool = (gdata.slot == GarmentData.GarmentSlot.LEGWEAR or gdata.slot == GarmentData.GarmentSlot.SHOES)

	var filigree_tex: Texture2D = _get_cached_couture_tex("tex_couture_filigree_lace_rgba.png")
	var ilm_tex: Texture2D = _get_cached_couture_tex("tex_couture_ilm_ao_rgba.png")
	var brocade_norm: Texture2D = _get_cached_couture_tex("tex_couture_brocade_normal.png")
	var drape_norm: Texture2D = _get_cached_couture_tex("tex_couture_drape_normal.png")
	var drape_ao: Texture2D = _get_cached_couture_tex("tex_couture_drape_ao.png")

	# Class 5: GLASS_ORGANZA_LACE -> noise-free translucent organza & Chantilly lace shader.
	# On mixed-surface garments (e.g. mat_cloth bloomers/socks + mat_sheer lace cuffs), keep mat_cloth/mat_metal opaque!
	var use_translucent_pass: bool = is_sheer_hint or (
		fclass == int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE)
		and (not has_mixed_sheer_surfaces)
		and (not is_metal_hint)
	)
	if use_translucent_pass:
		var trans_shader: Shader = ResourceLoader.load(CLOTH_TRANSLUCENT_SHADER_PATH) as Shader
		if trans_shader != null:
			var tmat: ShaderMaterial = ShaderMaterial.new()
			tmat.shader = trans_shader
			var is_lace: bool = (gdata.pattern_id == 2)
			tmat.set_shader_parameter("use_uv2_palette", true)
			tmat.set_shader_parameter("invert_uv2_y", flip_v)
			tmat.set_shader_parameter("invert_flutter_v", flip_v)
			tmat.set_shader_parameter("primary_color", p0)
			tmat.set_shader_parameter("secondary_color", p1)
			tmat.set_shader_parameter("trim_color", p2)
			tmat.set_shader_parameter("is_lace_mode", is_lace)
			tmat.set_shader_parameter("use_couture_atlas", filigree_tex != null)
			if filigree_tex != null:
				tmat.set_shader_parameter("couture_filigree_lace_tex", filigree_tex)
			if ilm_tex != null:
				tmat.set_shader_parameter("couture_ilm_ao_tex", ilm_tex)
			if gdata.slot == GarmentData.GarmentSlot.EYEWEAR:
				tmat.set_shader_parameter("base_opacity", 0.36)
				tmat.set_shader_parameter("fresnel_opacity_boost", 0.38)
				tmat.set_shader_parameter("filigree_intensity", 0.0)
				tmat.set_shader_parameter("pearl_sheen_intensity", 0.92)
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
			if gdata.custom_design_ref is CustomGarmentDesign:
				apply_custom_design_uniforms_to_material(tmat, gdata.custom_design_ref as CustomGarmentDesign)
			return tmat

	var uber_shader: Shader = ResourceLoader.load(UBER_SHADER_PATH) as Shader
	var outline_shader: Shader = ResourceLoader.load(OUTLINE_SHADER_PATH) as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = uber_shader
	mat.set_shader_parameter("use_uv2_palette", true)
	mat.set_shader_parameter("invert_uv2_y", flip_v)
	mat.set_shader_parameter("invert_flutter_v", flip_v)
	mat.set_shader_parameter("primary_color", p0)
	mat.set_shader_parameter("secondary_color", p1)
	mat.set_shader_parameter("trim_color", p2)
	mat.set_shader_parameter("garment_pattern_id", gdata.pattern_id)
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

	if fclass == int(GarmentData.FabricMaterialClass.FORGED_PLATE_METAL) or is_metal_hint or gdata.use_matcap:
		# Class 4: FORGED_PLATE_METAL — crisp metallic MatCap gleam + engraved filigree (0 on chainmaille)
		mat.set_shader_parameter("couture_style", 1)
		mat.set_shader_parameter("use_matcap", true)
		mat.set_shader_parameter("matcap_intensity", 0.85)
		mat.set_shader_parameter("cel_threshold", 0.08)
		mat.set_shader_parameter("cel_softness", 0.018)
		mat.set_shader_parameter("couture_filigree_intensity", 0.0 if gdata.pattern_id == 3 else 0.72)
		mat.set_shader_parameter("couture_damask_intensity", 0.0)
		mat.set_shader_parameter("couture_silk_sheen", 0.35)
		mat.set_shader_parameter("couture_velvet_fuzz", 0.0)
		mat.set_shader_parameter("couture_ink_intensity", 0.18)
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
		mat.set_shader_parameter("couture_ink_intensity", 0.24)
		mat.set_shader_parameter("couture_glint_intensity", 0.12)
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
		if drape_norm != null and not is_leg_or_shoe:
			mat.set_shader_parameter("use_couture_normal", true)
			mat.set_shader_parameter("couture_normal_tex", drape_norm)
			mat.set_shader_parameter("couture_normal_depth", 0.95)
		if drape_ao != null and not is_leg_or_shoe:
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
	if gdata.custom_design_ref is CustomGarmentDesign:
		apply_custom_design_uniforms_to_material(mat, gdata.custom_design_ref as CustomGarmentDesign)
	return mat


func _make_garment_shader_material(gdata: GarmentData, pal: PackedColorArray, is_metal_hint: bool, is_sheer_hint: bool, has_mixed_sheer_surfaces: bool = false) -> ShaderMaterial:
	return build_couture_garment_material(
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
		has_mixed_sheer_surfaces
	)


func _apply_garment_materials_to_mesh(mi: MeshInstance3D, gdata: GarmentData, pal: PackedColorArray, out_mats: Array) -> void:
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
		var smat: ShaderMaterial = _make_garment_shader_material(gdata, pal, is_metal, is_sheer, mixed_sheer)
		mi.set_surface_override_material(si, smat)
		out_mats.append(smat)


func _mount_skinned_garment(slot_key: String, gdata: GarmentData, pal: PackedColorArray) -> void:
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
			_skeleton.add_child(mi)
			mi.skeleton = NodePath("..")
			appearance.register_garment_mesh(mi)
			_apply_garment_materials_to_mesh(mi, gdata, pal, mats)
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
			xform.basis = xform.basis.scaled(Vector3(-1.0, 1.0, 1.0))
		n3d.transform = xform
		n3d.set_meta("socket_side_tag", String(asp.get("tag", "center")))
		parent_attach.add_child(n3d)
		spawned.append(n3d)

		var stack: Array[Node] = [n3d]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D:
				_apply_garment_materials_to_mesh(cur as MeshInstance3D, gdata, pal, mats)
			elif cur is Skeleton3D:
				_wire_socket_item_spring_bones(cur as Skeleton3D, gdata.float_gravity_scale, slot_key)
			for ch: Node in cur.get_children():
				stack.append(ch)

	_wardrobe_socket_nodes[slot_key] = spawned
	_wardrobe_slot_mats[slot_key] = mats


func _resolve_socket_attachments(slot: GarmentData.GarmentSlot, profile: PrincessProfile) -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	match slot:
		GarmentData.GarmentSlot.HAT:
			specs.append({"parent": _head_attach, "xform": _get_socket_transform("headpiece"), "mirror_x": false, "tag": "hat"})
		GarmentData.GarmentSlot.CROWN:
			var xf: Transform3D = _get_socket_transform("headpiece")
			xf.origin.y += profile.crown_height_offset
			xf.basis = xf.basis * Basis(Vector3.FORWARD, deg_to_rad(profile.crown_tilt_deg))
			specs.append({"parent": _head_attach, "xform": xf, "mirror_x": false, "tag": "crown"})
		GarmentData.GarmentSlot.EYEWEAR:
			var has_hat: bool = not profile.get_equipped_item("HAT").is_empty()
			var sk_name: String = "eyewear_eyes"
			if profile.eyewear_perched:
				sk_name = "eyewear_perched_hat" if (has_hat and _socket_transforms_cache.has("eyewear_perched_hat")) else "eyewear_perched"
			var xf_e: Transform3D = _get_socket_transform(sk_name)
			if profile.eyewear_perched and has_hat and sk_name == "eyewear_perched":
				xf_e.origin.y += 0.024
			specs.append({"parent": _head_attach, "xform": xf_e, "mirror_x": false, "tag": "eyewear"})
		GarmentData.GarmentSlot.EARRINGS:
			if profile.earring_side == 0 or profile.earring_side == 1:
				specs.append({"parent": _head_attach, "xform": _get_socket_transform("earring_l"), "mirror_x": true, "tag": "left"})
			if profile.earring_side == 0 or profile.earring_side == 2:
				specs.append({"parent": _head_attach, "xform": _get_socket_transform("earring_r"), "mirror_x": false, "tag": "right"})
		GarmentData.GarmentSlot.BRACELETS:
			if profile.bracelet_side == 0 or profile.bracelet_side == 1:
				specs.append({"parent": _l_wrist_attach, "xform": _get_socket_transform("wrist_l"), "mirror_x": true, "tag": "left"})
			if profile.bracelet_side == 0 or profile.bracelet_side == 2:
				specs.append({"parent": _r_wrist_attach, "xform": _get_socket_transform("wrist_r"), "mirror_x": false, "tag": "right"})
		GarmentData.GarmentSlot.RINGS:
			if profile.ring_hand == 0 or profile.ring_hand == 1:
				specs.append({"parent": _l_ring_attach, "xform": _get_socket_transform("ring_l"), "mirror_x": true, "tag": "left"})
			if profile.ring_hand == 0 or profile.ring_hand == 2:
				specs.append({"parent": _r_ring_attach, "xform": _get_socket_transform("ring_r"), "mirror_x": false, "tag": "right"})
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
	for sk: String in ["CROWN", "EYEWEAR"]:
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


func _is_slot_equipped(profile: PrincessProfile, slot_key: String) -> bool:
	var item_id: StringName = profile.get_equipped_item(slot_key)
	return (not item_id.is_empty()) and (item_id != &"none")


static func get_mid_top_occlusion_profile(mid_id: StringName, has_bottom: bool, height_meters: float = 1.63) -> Vector4:
	if mid_id.is_empty() or mid_id == &"none" or mid_id == &"mid_07b_sky_aviator_harness":
		return Vector4.ZERO
	var occ_prof: Vector4 = Vector4(0.900, 1.174, 1.116, 1.176)
	match mid_id:
		&"mid_01a_royal_brocade_corset", &"mid_08b_gothic_lace_corset":
			occ_prof = Vector4(0.900, 1.174, 1.116, 1.176)
		&"mid_05a_arcane_starlight_bustier":
			occ_prof = Vector4(0.905, 1.176, 1.116, 1.195)
		&"mid_02a_courser_leather_vest":
			occ_prof = Vector4(0.925, 1.192, 1.075, 1.255)
		&"mid_03b_valkyrie_engraved_cuirass":
			occ_prof = Vector4(0.935, 1.240, 1.075, 1.260)
		&"mid_04b_musketeer_epaulette_jerkin":
			occ_prof = Vector4(0.915, 1.188, 1.075, 1.260)
		&"mid_06b_highland_buckled_tartan":
			occ_prof = Vector4(0.925, 1.174, 1.075, 1.245)
	if has_bottom:
		occ_prof.x = minf(occ_prof.x, 0.855)
	var h_scale: float = clampf(height_meters / 1.63, 0.88, 1.14)
	return occ_prof * h_scale


static func get_mid_top_cup_arch(mid_id: StringName, height_meters: float = 1.63) -> float:
	if mid_id.is_empty() or mid_id == &"none" or mid_id == &"mid_07b_sky_aviator_harness":
		return 0.0
	var h_scale: float = clampf(height_meters / 1.63, 0.88, 1.14)
	match mid_id:
		&"mid_01a_royal_brocade_corset", &"mid_05a_arcane_starlight_bustier", &"mid_08b_gothic_lace_corset":
			return 0.044 * h_scale
		&"mid_02a_courser_leather_vest", &"mid_04b_musketeer_epaulette_jerkin", &"mid_06b_highland_buckled_tartan":
			return 0.038 * h_scale
		&"mid_03b_valkyrie_engraved_cuirass":
			return 0.025 * h_scale
		_:
			return 0.040 * h_scale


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
	var skirt_crop_v: float = 1.0
	var outer_crop_v: float = 1.0

	var has_inner_top: bool = _is_slot_equipped(profile, "INNER_TOP")
	var inner_id: StringName = profile.get_equipped_item("INNER_TOP")
	var is_short_puff_inner: bool = (inner_id == &"inner_03a_pastoral_offshoulder" or inner_id == &"inner_08b_rebel_bandage_blouse")
	var has_mid_top: bool = _is_slot_equipped(profile, "MID_TOP")
	var mid_id: StringName = profile.get_equipped_item("MID_TOP")
	var has_sealed_mid: bool = has_mid_top and (mid_id != &"mid_07b_sky_aviator_harness")
	var has_bottom: bool = _is_slot_equipped(profile, "BOTTOM")
	var outer_id: StringName = profile.get_equipped_item("OUTER_COAT")
	var has_sleeved_outer: bool = (
		outer_id == &"outer_01a_open_cavalier_longcoat"
		or outer_id == &"outer_03b_cropped_matador_bolero"
		or outer_id == &"outer_04a_courser_splittail_duster"
		or outer_id == &"outer_07a_sky_captain_shearling_coat"
	)
	var has_gloves: bool = _is_slot_equipped(profile, "GLOVES")
	var shoe_id: StringName = profile.get_equipped_item("SHOES")
	var shoe_s: String = String(shoe_id)
	var has_boot_shoes: bool = (not shoe_id.is_empty()) and (shoe_id != &"none") and (not shoe_s.begins_with("shoe_03"))
	var boot_collider_pad: float = 0.0
	if shoe_s.begins_with("shoe_02") or shoe_s.begins_with("shoe_01"):
		boot_collider_pad = 0.032
	elif shoe_s.begins_with("shoe_04"):
		boot_collider_pad = 0.014

	_active_hat_compress = 0.0
	_active_hat_brim_y = 0.065

	if wdb != null:
		for sk: String in GarmentData.SLOT_KEYS:
			var item_id: StringName = profile.get_equipped_item(sk)
			if item_id.is_empty() or item_id == &"none":
				continue
			var gdata: GarmentData = wdb.call("get_garment", item_id) as GarmentData
			if gdata == null:
				continue
			var item_zones: int = gdata.hidden_body_zones
			# Sleeveless / halter / one-arm tops expose bare armpits/shoulders -> never cull Zone 1 (bit 0) skin!
			if (
				item_id == &"inner_04a_duelist_sleeveless_knit"
				or item_id == &"inner_07a_jewel_halter_camisole"
				or item_id == &"inner_08b_rebel_bandage_blouse"
				or item_id == &"mid_03b_valkyrie_engraved_cuirass"
				or item_id == &"mid_04b_musketeer_epaulette_jerkin"
			):
				item_zones &= ~1
			combined_zones |= item_zones
			if not gdata.active_cloth_chains.is_empty():
				for ch: String in gdata.active_cloth_chains:
					if not active_chains.has(ch):
						active_chains.append(ch)
				if sk == "BOTTOM":
					bot_has_skirt_chains = true
					skirt_fclass = int(gdata.fabric_class)
					skirt_radii = gdata.skirt_shell_radii
					bustle_pad = gdata.rear_bustle_pad
					has_bloomers = true
					if gdata.custom_design_ref is CustomGarmentDesign:
						var cdes_b: CustomGarmentDesign = gdata.custom_design_ref as CustomGarmentDesign
						if cdes_b.use_parametric_cut:
							skirt_crop_v = cdes_b.cut_hem_v_max
							if skirt_crop_v < 0.72:
								has_bloomers = false
				elif sk == "OUTER_COAT":
					# Pillar 4: Always assign OUTER_COAT's own fabric_class to _outer_lattice (whether Cape_* OR Skirt_*)!
					cape_fclass = int(gdata.fabric_class)
					if gdata.custom_design_ref is CustomGarmentDesign:
						var cdes_o: CustomGarmentDesign = gdata.custom_design_ref as CustomGarmentDesign
						if cdes_o.use_parametric_cut:
							outer_crop_v = cdes_o.cut_hem_v_max
					var uses_skirt_only: bool = false
					for ch2: String in gdata.active_cloth_chains:
						if ch2.begins_with("Skirt_"):
							uses_skirt_only = true
					if uses_skirt_only and not bot_has_skirt_chains:
						skirt_fclass = int(gdata.fabric_class)
						skirt_crop_v = outer_crop_v
			if sk == "HAT":
				_active_hat_compress = maxf(_active_hat_compress, gdata.hat_crown_compress)
				_active_hat_brim_y = gdata.hat_brim_y

	set_hidden_body_zones(combined_zones)
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
		_layered_cloth_mod.update_morph_profile(profile)
		_layered_cloth_mod.configure_chains(active_chains, skirt_fclass, cape_fclass, skirt_radii, bustle_pad, has_bloomers, boot_collider_pad)
		_layered_cloth_mod.set_meta("logic_enabled", _layered_cloth_mod.active)
		_bind_continuum_cloth_meshes()
		_layered_cloth_mod.set_custom_hem_crops(skirt_crop_v, outer_crop_v)
	_enforce_spring_bone_budget()
	_apply_pose_and_idle(0.0)
	_sync_material_flutter_scales()

	# Hide painted starter bandeau/shorts on Princess_Body whenever an opaque outer top or bottom is worn
	var eff_under_top: int = -1 if (has_inner_top or has_sealed_mid) else profile.under_top_style
	var eff_under_bot: int = -1 if has_bottom else profile.under_bottom_style
	var cdes_top: CustomGarmentDesign = null
	var cdes_bot: CustomGarmentDesign = null
	if wdb != null and wdb.has_method("get_custom_design"):
		if not has_inner_top and not has_sealed_mid and not profile.custom_lingerie_top_id.is_empty():
			cdes_top = wdb.call("get_custom_design", profile.custom_lingerie_top_id) as CustomGarmentDesign
			if cdes_top != null:
				eff_under_top = cdes_top.under_base_style
		if not has_bottom and not profile.custom_lingerie_bottom_id.is_empty():
			cdes_bot = wdb.call("get_custom_design", profile.custom_lingerie_bottom_id) as CustomGarmentDesign
			if cdes_bot != null:
				eff_under_bot = cdes_bot.under_base_style

	for bm: ShaderMaterial in _body_mats:
		bm.set_shader_parameter("under_top_style", eff_under_top)
		bm.set_shader_parameter("under_bottom_style", eff_under_bot)
		_bind_lingerie_overlay_to_body_mat(bm, true, cdes_top, null, null)
		_bind_lingerie_overlay_to_body_mat(bm, false, cdes_bot, null, null)
	for obm: ShaderMaterial in _outline_body_mats:
		obm.set_shader_parameter("under_top_style", eff_under_top)
		obm.set_shader_parameter("under_bottom_style", eff_under_bot)

	# Azimuth-aware bind-space covered-torso fragment discard + sweetheart breast-cup arch on INNER_TOP under sealed MID_TOP
	if _wardrobe_slot_mats.has("INNER_TOP"):
		var occ_prof: Vector4 = get_mid_top_occlusion_profile(mid_id, has_bottom, profile.height_meters) if has_sealed_mid else Vector4.ZERO
		var cup_arch: float = get_mid_top_cup_arch(mid_id, profile.height_meters) if has_sealed_mid else 0.0
		for im_v: Variant in (_wardrobe_slot_mats["INNER_TOP"] as Array):
			if im_v is ShaderMaterial:
				var imat: ShaderMaterial = im_v as ShaderMaterial
				imat.set_shader_parameter("occluded_mid_top_profile", occ_prof)
				imat.set_shader_parameter("occluded_mid_top_cup_arch", cup_arch)
				if imat.next_pass is ShaderMaterial:
					var np_mat: ShaderMaterial = imat.next_pass as ShaderMaterial
					np_mat.set_shader_parameter("occluded_mid_top_profile", occ_prof)
					np_mat.set_shader_parameter("occluded_mid_top_cup_arch", cup_arch)

	# Option M1 Automatic Corrective Tuck Morphs (gate Tuck_Sleeves strictly on sleeved coats / non-puff gloves)
	_set_slot_morph("INNER_TOP", "Tuck_Torso_Waist", 1.0 if has_mid_top else 0.0)
	_set_slot_morph("INNER_TOP", "Tuck_Waistband", 1.0 if (has_bottom and not has_mid_top) else 0.0)
	_set_slot_morph("INNER_TOP", "Tuck_Sleeves", 1.0 if (has_sleeved_outer or (has_gloves and not is_short_puff_inner)) else 0.0)
	_set_slot_morph("MID_TOP", "Tuck_Sleeves", 1.0 if (has_sleeved_outer or has_gloves) else 0.0)
	_set_slot_morph("BOTTOM", "Tuck_Lower_Cuff", 1.0 if has_boot_shoes else 0.0)

	# Phase B (Alt B2): Construction-ordered inter-layer contact occlusion bands (0 extra draw calls)
	_sync_layer_contact_bands(profile, has_mid_top, mid_id, has_bottom, outer_id)


func _bind_lingerie_overlay_to_body_mat(
	bm: ShaderMaterial,
	is_top: bool,
	des: CustomGarmentDesign,
	live_paint_tex: Texture2D = null,
	live_border_tex: Texture2D = null
) -> void:
	if bm == null:
		return
	var flag_param: String = "use_custom_lingerie_top" if is_top else "use_custom_lingerie_bottom"
	var rgba_param: String = "custom_lingerie_top_rgba" if is_top else "custom_lingerie_bot_rgba"
	var bord_param: String = "custom_lingerie_top_border" if is_top else "custom_lingerie_bot_border"
	if des == null:
		bm.set_shader_parameter(flag_param, false)
		return
	var p_tex: Texture2D = live_paint_tex if live_paint_tex != null else load_custom_user_texture(des.baked_overlay_path)
	var b_tex: Texture2D = live_border_tex if live_border_tex != null else load_custom_user_texture(des.baked_cutout_mask_path)
	var active: bool = (p_tex != null or b_tex != null)
	bm.set_shader_parameter(flag_param, active)
	if p_tex != null:
		bm.set_shader_parameter(rgba_param, p_tex)
	if b_tex != null:
		bm.set_shader_parameter(bord_param, b_tex)
	if des.palette.size() >= 3:
		if is_top:
			bm.set_shader_parameter("under_top_primary", des.palette[0])
			bm.set_shader_parameter("under_top_trim", des.palette[2])
		else:
			bm.set_shader_parameter("under_bottom_primary", des.palette[0])
			bm.set_shader_parameter("under_bottom_trim", des.palette[2])


func apply_live_couture_slot_preview(
	slot_key: String,
	des: CustomGarmentDesign,
	live_paint_tex: Texture2D = null,
	live_border_tex: Texture2D = null
) -> void:
	if not _wardrobe_slot_mats.has(slot_key):
		return
	var mats: Array = _wardrobe_slot_mats[slot_key] as Array
	for m: Variant in mats:
		if m is ShaderMaterial:
			var sm: ShaderMaterial = m as ShaderMaterial
			if des != null and des.palette.size() >= 3:
				sm.set_shader_parameter("primary_color", des.palette[0])
				sm.set_shader_parameter("secondary_color", des.palette[1])
				sm.set_shader_parameter("trim_color", des.palette[2])
				sm.set_shader_parameter("garment_pattern_id", des.pattern_id)
				if sm.next_pass is ShaderMaterial:
					(sm.next_pass as ShaderMaterial).set_shader_parameter("outline_color", des.palette[0].darkened(0.68))
			apply_custom_design_uniforms_to_material(sm, des, live_paint_tex, live_border_tex)
	if des != null and _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod):
		if slot_key == "BOTTOM":
			_layered_cloth_mod.set_custom_hem_crops(des.cut_hem_v_max if des.use_parametric_cut else 1.0, _layered_cloth_mod._outer_hem_v_max)
		elif slot_key == "OUTER_COAT":
			_layered_cloth_mod.set_custom_hem_crops(_layered_cloth_mod._skirt_hem_v_max, des.cut_hem_v_max if des.use_parametric_cut else 1.0)


func apply_live_lingerie_preview(
	is_top: bool,
	des: CustomGarmentDesign,
	live_paint_tex: Texture2D = null,
	live_border_tex: Texture2D = null
) -> void:
	for bm: ShaderMaterial in _body_mats:
		if des != null:
			bm.set_shader_parameter("under_top_style" if is_top else "under_bottom_style", des.under_base_style)
		_bind_lingerie_overlay_to_body_mat(bm, is_top, des, live_paint_tex, live_border_tex)
	for obm: ShaderMaterial in _outline_body_mats:
		if des != null:
			obm.set_shader_parameter("under_top_style" if is_top else "under_bottom_style", des.under_base_style)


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
	var h_scale: float = clampf(profile.height_meters / 1.63, 0.88, 1.14)
	var bot_id: StringName = profile.get_equipped_item("BOTTOM")
	var has_outer: bool = (not outer_id.is_empty()) and (outer_id != &"none")

	# 1. Skirt / Skort / Bloomers / Breeches hem contact shadow onto LEGWEAR & bare Princess_Body legs
	var leg_hem_y: float = -10.0
	if has_bottom and bot_id != &"bottom_08a_swashbuckler_sash_trousers":
		match bot_id:
			&"bottom_02b_boxpleat_laced_skort", &"bottom_05b_lace_pumpkin_bloomers":
				leg_hem_y = 0.65 * h_scale
			&"bottom_04b_aristocrat_knee_breeches":
				leg_hem_y = 0.49 * h_scale
			&"bottom_06a_armored_tasset_skirt":
				leg_hem_y = 0.58 * h_scale
			_:
				leg_hem_y = 0.55 * h_scale
	var leg_bands: Vector4 = Vector4(leg_hem_y, -10.0, -10.0, 1.0 if leg_hem_y > 0.0 else 0.0)

	for bm: ShaderMaterial in _body_mats:
		bm.set_shader_parameter("layer_contact_bands", leg_bands)

	# 2. Mid-top corset/cuirass upper edge & open outer-coat lapel contact bands onto INNER_TOP
	var bust_edge_y: float = -10.0
	if has_mid_top:
		var mid_occ: Vector4 = get_mid_top_occlusion_profile(mid_id, has_bottom, profile.height_meters)
		bust_edge_y = mid_occ.y if mid_occ.y > 0.1 else (1.18 * h_scale)
	var coat_open_x: float = -10.0
	if has_outer:
		match outer_id:
			&"outer_01a_open_cavalier_longcoat", &"outer_04a_courser_splittail_duster", &"outer_07a_sky_captain_shearling_coat", &"outer_08a_valkyrie_winged_surcoat":
				coat_open_x = 0.068 * h_scale
			&"outer_02a_sovereign_ermine_mantle", &"outer_05b_woodland_swallowtail_capelet", &"outer_06a_gossamer_fairy_shawl":
				coat_open_x = 0.078 * h_scale
			&"outer_03b_cropped_matador_bolero":
				coat_open_x = 0.072 * h_scale
			_:
				coat_open_x = 0.072 * h_scale
	var inner_active: bool = (bust_edge_y > 0.0) or (coat_open_x > 0.0)
	var inner_bands: Vector4 = Vector4(-10.0, bust_edge_y, coat_open_x, 2.0 if inner_active else 0.0)

	# 3. Mid-top waist peplum & open outer-coat flank contact bands onto BOTTOM
	var waist_peplum_y: float = (0.95 * h_scale) if has_mid_top else -10.0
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
	_layered_cloth_mod.bind_continuum_meshes(skirt_meshes, outer_meshes, outer_uses_skirt_cage)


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
	# Hard <= 28 active simulated spring joints per racer (architecture.md §1)
	var used: int = 0
	var has_cloth: bool = false
	if _layered_cloth_mod != null and is_instance_valid(_layered_cloth_mod) and _layered_cloth_mod.active:
		used += _layered_cloth_mod.get_active_joint_count()
		has_cloth = used > 0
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

	# 1. Hair continuum modifiers & legacy simulators (highest visual priority, strictly <= MAX_ACTIVE_SPRING_BONES)
	for hmod: AnimeHairPhysicsModifier3D in _hair_physics_modifiers:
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
