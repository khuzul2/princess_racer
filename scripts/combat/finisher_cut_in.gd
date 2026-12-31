class_name FinisherCutIn
extends CanvasLayer

## The picture effects of a full charge that landed: focus lines around the blow, one soft flash, and a slanted strip
## with a close-up of her face, as in an anime. It runs on real time and never takes the control away.

const SCREEN_SHADER: Shader = preload("res://shaders/anime_finisher_screen.gdshader")

const FACE_VIEW_PX: Vector2i = Vector2i(1664, 384)
const OPEN_SEC: float = 0.09
const CLOSE_SEC: float = 0.12
const FLASH_SEC: float = 0.13
const STRIP_Y: float = 0.72
const STRIP_HALF_HEIGHT: float = 0.128
## What belongs to the picture of the game camera only moves to this layer: its ink lines, its petals, and the flashes,
## which would turn her white, because the shader of her face takes a lamp at full strength, however far away it is.
const GAME_CAMERA_ONLY_LAYER: int = 1 << 19

## Middle of the face in the space of the head bone, where the camera stands, and its lens
const FACE_CENTER: Vector3 = Vector3(0.0, 0.046, -0.075)
const CAMERA_WAY: Vector3 = Vector3(0.20, -0.035, -0.60)
const FACE_FOV_DEG: float = 14.0
## With the bow her arm is in front of her mouth, so only her eyes fill the strip, and her body stays out of it.
const EYES_CENTER: Vector3 = Vector3(0.0, 0.070, -0.08)
const EYES_CAMERA_WAY: Vector3 = Vector3(0.16, 0.05, -0.62)
const EYES_FOV_DEG: float = 9.5

## A determined look, added to her own face
const LOOK_MORPHS: Dictionary = {
	"Eye_Jitome": 0.32,
	"Mouth_Smirk_R": 0.60,
}
const LOOK_BROW_TILT: float = -0.95
const LOOK_BROW_POS_Y: float = -0.55

var _rect: ColorRect = null
var _mat: ShaderMaterial = null
var _view: SubViewport = null
var _camera: Camera3D = null

var _is_on: bool = false
var _age: float = 0.0
var _hold_sec: float = 0.5
var _with_face: bool = false
var _with_lines: bool = false
var _only_eyes: bool = false
var _focus_ws: Vector3 = Vector3.ZERO
var _warm_up_left: int = 0

var _princess: PrincessCharacter = null
var _skeleton: Skeleton3D = null
var _head_bone: int = -1
var _head_ws: Transform3D = Transform3D.IDENTITY
var _meshes_before: Array[Dictionary] = []
var _layers_before: Array[Dictionary] = []
var _materials_before: Array[Dictionary] = []


func _init() -> void:
	# Below the HUD, above the world
	layer = 0
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	_view = SubViewport.new()
	_view.name = "FaceView"
	_view.size = FACE_VIEW_PX
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.positional_shadow_atlas_size = 0
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_camera = Camera3D.new()
	_camera.name = "FaceCamera"
	_camera.fov = FACE_FOV_DEG
	_camera.near = 0.06
	_camera.far = 1.35
	_camera.cull_mask = 0xFFFFF & ~GAME_CAMERA_ONLY_LAYER
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.94, 0.93)
	env.ambient_light_energy = 0.62
	_camera.environment = env
	_view.add_child(_camera)
	_camera.current = true

	_mat = ShaderMaterial.new()
	_mat.shader = SCREEN_SHADER
	_mat.set_shader_parameter("face", _view.get_texture())
	_mat.set_shader_parameter("strip_y", STRIP_Y)
	_mat.set_shader_parameter("strip_half_height", STRIP_HALF_HEIGHT)
	_rect = ColorRect.new()
	_rect.name = "Screen"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	add_child(_rect)


func _exit_tree() -> void:
	_give_face_back()


## The ink lines and the petals in front of the game camera would lie over her face, too.
func keep_out_of_close_up(nodes: Array[Node]) -> void:
	for n: Node in nodes:
		if n is VisualInstance3D:
			(n as VisualInstance3D).layers = GAME_CAMERA_ONLY_LAYER


func is_on() -> bool:
	return _is_on


func shows_her_face() -> bool:
	return _is_on and _with_face


## `focus_ws` is the place of the blow. Without a face only the focus lines are drawn, without lines only the strip.
func play(princess: PrincessCharacter, focus_ws: Vector3, hold_sec: float, with_face: bool, with_lines: bool, only_eyes: bool = false) -> void:
	stop()
	_only_eyes = only_eyes
	_camera.fov = EYES_FOV_DEG if only_eyes else FACE_FOV_DEG
	_focus_ws = focus_ws
	_hold_sec = hold_sec
	_with_lines = with_lines
	_with_face = with_face and _take_face(princess)
	if not _with_face and not _with_lines:
		return
	_is_on = true
	_age = 0.0
	_mat.set_shader_parameter("tint_a", Color(0.98, 0.32, 0.52))
	visible = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _with_face else SubViewport.UPDATE_DISABLED
	_take_over_tones()
	_place_camera()
	_show(0.0)


func stop() -> void:
	_is_on = false
	_warm_up_left = 0
	visible = false
	if _view != null:
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_give_face_back()


## Draws the strip almost invisibly for some frames behind the loading curtain.
func warm_up(princess: PrincessCharacter, frames: int) -> void:
	play(princess, Vector3.ZERO, 10.0, true, true)
	_warm_up_left = frames


func _process(delta: float) -> void:
	if not _is_on:
		return
	if _warm_up_left > 0:
		_warm_up_left -= 1
		_show(OPEN_SEC)
		if _warm_up_left <= 0:
			stop()
		return
	_age += SlowMotion.to_real_sec(delta)
	if _age >= _hold_sec + CLOSE_SEC or (_with_face and not is_instance_valid(_princess)):
		stop()
		return
	_show(_age)


func _show(age: float) -> void:
	var opened: float = 1.0 - pow(1.0 - clampf(age / OPEN_SEC, 0.0, 1.0), 3.0)
	var closed: float = clampf((age - _hold_sec) / CLOSE_SEC, 0.0, 1.0)
	_mat.set_shader_parameter("screen_px", _rect.size.max(Vector2.ONE))
	_mat.set_shader_parameter("time_sec", age)
	_mat.set_shader_parameter("open", opened * (1.0 - closed * closed) if _with_face else 0.0)
	# She comes in fast from the side, almost stands still, and leaves to the other side.
	var slide: float = lerpf(-0.55, -0.035, 1.0 - pow(1.0 - clampf(age / 0.13, 0.0, 1.0), 4.0)) + age * 0.13 + closed * closed * 0.7
	_mat.set_shader_parameter("slide", slide)
	_mat.set_shader_parameter("focus", (1.0 - closed) * smoothstep(0.0, 0.05, age) if _with_lines else 0.0)
	var flash: float = pow(clampf(1.0 - age / FLASH_SEC, 0.0, 1.0), 2.0) * 0.30 if _with_lines else 0.0
	_mat.set_shader_parameter("flash", flash)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and not cam.is_position_behind(_focus_ws) and _rect.size.x > 1.0:
		_mat.set_shader_parameter("focus_center", (cam.unproject_position(_focus_ws) / _rect.size).clamp(Vector2(0.2, 0.2), Vector2(0.8, 0.7)))


## The close-up gets the tones of the game picture.
func _take_over_tones() -> void:
	var game: Environment = get_viewport().find_world_3d().environment
	if game == null:
		return
	for prop: Dictionary in game.get_property_list():
		var prop_name: String = prop["name"]
		if prop_name.begins_with("tonemap_") or prop_name.begins_with("adjustment_"):
			_camera.environment.set(prop_name, game.get(prop_name))


# =============================================================================
# Her face
# =============================================================================
func _take_face(princess: PrincessCharacter) -> bool:
	if princess == null or not is_instance_valid(princess) or not princess.is_inside_tree() or not princess.is_visible_in_tree():
		return false
	var ac: PrincessAnimationController = princess.get_animation_controller()
	_skeleton = ac.get_skeleton() if ac != null else null
	if _skeleton == null:
		return false
	_head_bone = _skeleton.find_bone("Head")
	if _head_bone < 0:
		return false
	_princess = princess
	_head_ws = _skeleton.global_transform * _skeleton.get_bone_global_pose(_head_bone)
	_skeleton.skeleton_updated.connect(_on_skeleton_updated)
	for mi: MeshInstance3D in princess.appearance.get_mesh_instances():
		if mi == null or not is_instance_valid(mi) or mi.mesh == null:
			continue
		for morph: String in LOOK_MORPHS:
			var idx: int = mi.find_blend_shape_by_name(morph)
			if idx < 0:
				continue
			var before: float = mi.get_blend_shape_value(idx)
			_meshes_before.append({"node": mi, "idx": idx, "value": before})
			mi.set_blend_shape_value(idx, maxf(before, float(LOOK_MORPHS[morph])))
		if _only_eyes and not mi.name.to_lower().contains("face"):
			_layers_before.append({"node": mi, "layers": mi.layers})
			mi.layers = GAME_CAMERA_ONLY_LAYER
	for mat: ShaderMaterial in princess._face_mats + princess.get_stencil_brow_materials():
		_set_for_now(mat, "brow_tilt", LOOK_BROW_TILT)
		_set_for_now(mat, "brow_pos_y", LOOK_BROW_POS_Y)
	return true


func _set_for_now(mat: ShaderMaterial, param: String, value: float) -> void:
	var before: Variant = mat.get_shader_parameter(param)
	_materials_before.append({"mat": mat, "param": param, "value": before})
	mat.set_shader_parameter(param, value)


func _give_face_back() -> void:
	for d: Dictionary in _meshes_before:
		if is_instance_valid(d["node"]):
			(d["node"] as MeshInstance3D).set_blend_shape_value(int(d["idx"]), float(d["value"]))
	for d: Dictionary in _layers_before:
		if is_instance_valid(d["node"]):
			(d["node"] as MeshInstance3D).layers = int(d["layers"])
	for d: Dictionary in _materials_before:
		(d["mat"] as ShaderMaterial).set_shader_parameter(String(d["param"]), d["value"])
	_meshes_before.clear()
	_layers_before.clear()
	_materials_before.clear()
	if _skeleton != null and is_instance_valid(_skeleton) and _skeleton.skeleton_updated.is_connected(_on_skeleton_updated):
		_skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
	_princess = null
	_skeleton = null


## Only now the pose holds everything that turns her head on top of the animation.
func _on_skeleton_updated() -> void:
	_head_ws = _skeleton.global_transform * _skeleton.get_bone_global_pose(_head_bone)
	_place_camera()


func _place_camera() -> void:
	if not _with_face:
		return
	var size: float = _head_ws.basis.y.length()
	var turn: Basis = _head_ws.basis.orthonormalized()
	var face: Vector3 = _head_ws.origin + turn * (EYES_CENTER if _only_eyes else FACE_CENTER) * size
	var way: Vector3 = EYES_CAMERA_WAY if _only_eyes else CAMERA_WAY
	_camera.global_transform = Transform3D(Basis.IDENTITY, face + turn * way * size).looking_at(face, turn.y)
