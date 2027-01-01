class_name PrincessLivingFace
extends SkeletonModifier3D

## Keeps her face alive: she blinks, her eyes lead into a turn and the head follows, and her look changes with what she does.
## Her face with the shapes for all looks is built by tools/blender_mcp/living_face/build_living_face.py.
## Other scripts call show_look() for a moment, such as a lap or a blow, and look_into_turn() while she rides.

enum Look { CALM, SMILE, LAUGH, SMIRK, FOCUSED, GRITTED, SHOUT, WINCE, SURPRISED, WORRIED }

const FACE_GLB: String = "res://assets/characters/princess_base/princess_living_face.glb"
const MOUTH_PAINT: String = "res://assets/characters/princess_base/base_princess_F00_000_00_FaceMouth_00.png"
const MOUTH_SHADER: Shader = preload("res://shaders/princess_mouth.gdshader")
const MOUTH_LINE_COLOR: Color = Color(0.32, 0.15, 0.17)
const SWEAT_LIGHT: Color = Color(1.3, 1.3, 1.3)
const COUCHED_LANCE: StringName = &"anim_mount_lance_couched_charge"

## Shapes of the face that a look can use. Mouth_Smirk_R is also a slider of the character creator.
const SHAPES: Array[StringName] = [
	&"Expr_Joy_L", &"Expr_Joy_R", &"Expr_Eye_Wide", &"Expr_Eye_Angry", &"Expr_Eye_Sorrow", &"Expr_Mouth_A", &"Expr_Mouth_E",
	&"Expr_Mouth_O", &"Expr_Mouth_Joy", &"Expr_Mouth_Fun", &"Expr_Mouth_Sorrow", &"Expr_Mouth_Grit", &"Mouth_Smirk_R", &"Expr_Sweat",
	&"Expr_Mouth_Shout",
]
const JOY_L: int = 0
const JOY_R: int = 1
const LAST_EYE_SHAPE: int = 4
const GRIT: int = 11
const SMIRK_SLIDER: int = 12
const SWEAT: int = 13
## These part her lips, so the painted line of the shut mouth has to go.
const OPEN_MOUTHS: Array[int] = [5, 6, 7, 8, 10, 11, 14]
## Behind the shapes: what a look adds to her own brows (arch, tilt with the inner ends down, height) and to her blush
const ARCH: int = 15
const TILT: int = 16
const HEIGHT: int = 17
const BLUSH: int = 18
const CHANNELS: int = 19

const LOOKS: Dictionary = {
	Look.CALM: {&"Expr_Mouth_Fun": 0.30},
	Look.SMILE: {&"Expr_Mouth_Fun": 0.75, &"Expr_Joy_L": 0.12, &"Expr_Joy_R": 0.12, ARCH: 0.3, TILT: -0.15, HEIGHT: 0.25, BLUSH: 0.12},
	Look.LAUGH: {&"Expr_Joy_L": 1.0, &"Expr_Joy_R": 1.0, &"Expr_Mouth_Joy": 1.0, ARCH: 0.4, TILT: -0.3, HEIGHT: 0.5, BLUSH: 0.30},
	Look.SMIRK: {&"Expr_Eye_Angry": 0.55, &"Expr_Mouth_Fun": 0.35, &"Mouth_Smirk_R": 0.60, TILT: 1.0, HEIGHT: -0.25},
	Look.FOCUSED: {&"Expr_Eye_Angry": 0.50, TILT: 0.9, HEIGHT: -0.35},
	Look.GRITTED: {&"Expr_Eye_Angry": 0.75, &"Expr_Mouth_Grit": 1.0, &"Expr_Sweat": 1.0, TILT: 1.25, HEIGHT: -0.5},
	Look.SHOUT: {&"Expr_Joy_L": 0.15, &"Expr_Joy_R": 0.15, &"Expr_Eye_Angry": 0.85, &"Expr_Mouth_Shout": 1.0, TILT: 1.5, HEIGHT: -0.5},
	Look.WINCE: {&"Expr_Joy_L": 1.0, &"Expr_Eye_Angry": 0.65, &"Expr_Mouth_Grit": 0.9, &"Expr_Sweat": 1.0, TILT: 1.15, HEIGHT: -0.4},
	Look.SURPRISED: {&"Expr_Eye_Wide": 1.0, &"Expr_Mouth_O": 0.7, ARCH: 0.6, TILT: -0.2, HEIGHT: 0.9},
	Look.WORRIED: {&"Expr_Eye_Sorrow": 0.85, &"Expr_Mouth_Sorrow": 0.6, TILT: -1.2, HEIGHT: 0.2},
}
## A look snaps in within two or three frames and is held, as in a drawn film; a mood comes slowly.
const SNAP_SEC: float = 0.035
const LEAVE_SEC: float = 0.10
const MOOD_SEC: float = 0.16
const SOFT_LOOKS: Array[Look] = [Look.SMILE] # these come as slowly as a mood
## A drop of sweat stands still for a moment and then runs down her cheek.
const SWEAT_STANDS_SEC: float = 0.20
const SWEAT_RUNS_SEC: float = 0.90

const BLINK_CLOSE_SEC: float = 0.055
const BLINK_SHUT_SEC: float = 0.03
const BLINK_OPEN_SEC: float = 0.13
const BLINK_WAIT_SEC: Vector2 = Vector2(2.2, 5.5)
const BLINK_TWICE: float = 0.18
## How much further the lids have to go when a slider of the character creator has opened or narrowed her eyes
const LID_WAY: Dictionary = {"Eye_Size": 0.23, "Eye_Half_Lidded": -0.17, "Eye_Jitome": -0.18, "Eye_Narrow_Kitsune": -0.24}

## Degrees, to her left and up. The iris leaves its place in the white beyond these.
const EYES_MOST: Vector2 = Vector2(9.5, 6.0)
const HEAD_MOST: Vector2 = Vector2(13.0, 6.0)
const HEAD_SHARE: float = 0.6
const EYES_SEC: float = 0.035
const HEAD_SEC: float = 0.20
const TURN_GAZE_DEG: float = 21.0
const FULL_TURN_RAD_SEC: float = 2.4
## Steering with keys comes in taps. Her gaze goes into a turn at once and leaves it slowly, or her eyes would jump with every tap.
const GAZE_IN_SEC: float = 0.05
const GAZE_OUT_SEC: float = 0.5
## She looks back at a camera that is near and in front of her.
const CAMERA_NEAR_M: float = 6.0
const CAMERA_SIDE_DEG: float = 50.0
const CAMERA_EYES: float = 0.25

static var _living_mesh: ArrayMesh = null
static var _faces_made: int = 0

## No blinking, no looking around, only her own face: for pictures that have to come out the same every time
var still: bool = false
## In the menus: whether her head follows her eyes (if not, they stay on the camera), and whether she smiles into it now and then
var head_follows: bool = true
var smiles_at_camera: bool = false

var _princess: PrincessCharacter = null
var _face: MeshInstance3D = null
var _mouth: ShaderMaterial = null
var _shape_at: PackedInt32Array = PackedInt32Array()
var _blink_l_at: int = -1
var _blink_r_at: int = -1
var _sweat_run_at: int = -1
var _eye_l: int = -1
var _eye_r: int = -1
var _head: int = -1

var _look: Look = Look.CALM
var _look_left_sec: float = 0.0
var _look_strength: float = 1.0
var _look_stays: bool = false
var _blow_before: Vector2 = Vector2.ZERO
var _mood_strength: float = 1.0
var _next_look: Look = Look.CALM
var _next_hold_sec: float = 0.0
var _next_in_sec: float = 0.0
var _now: PackedFloat32Array = PackedFloat32Array()
var _goal: PackedFloat32Array = PackedFloat32Array()

var _blink_age: float = -1.0
var _blink_wait: float = 3.0
var _lid_way: float = 1.0
var _sweat_sec: float = 0.0

var _head_deg: Vector2 = Vector2.ZERO
var _eyes_deg: Vector2 = Vector2.ZERO
var _glance_deg: Vector2 = Vector2.ZERO
var _glance_left_sec: float = 3.0
var _looks_back: bool = true
var _steer: float = 0.0
var _steer_left_sec: float = 0.0
var _steer_gaze: float = 0.0
var _facing_before: float = INF
var _turn_rad_sec: float = 0.0

var _sent: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Gives a freshly built princess the face with the shapes for all looks, before anything else has read her meshes.
static func give_face(rig_root: Node) -> void:
	var face: MeshInstance3D = rig_root.find_child("Princess_Face", true, false) as MeshInstance3D
	if face == null or not ResourceLoader.exists(FACE_GLB):
		return
	if _living_mesh == null:
		var scene: Node = (load(FACE_GLB) as PackedScene).instantiate()
		_living_mesh = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh as ArrayMesh
		scene.free()
		for i: int in face.mesh.get_surface_count():
			_living_mesh.surface_set_material(i, face.mesh.surface_get_material(i))
	face.mesh = _living_mesh


func _init() -> void:
	_faces_made += 1
	_rng.seed = _faces_made * 7046029254386353131 # seeds far apart, or two princesses side by side would blink together
	_blink_wait = _rng.randf_range(2.0, 4.5)
	_glance_left_sec = _rng.randf_range(2.5, 4.5)
	_now.resize(CHANNELS)
	_goal.resize(CHANNELS)


func bind(princess: PrincessCharacter) -> void:
	_princess = princess
	_face = princess.get_rig_root().find_child("Princess_Face", true, false) as MeshInstance3D
	if _face == null or _face.find_blend_shape_by_name(&"Expr_Blink_L") < 0:
		active = false
		return
	for shape: StringName in SHAPES:
		_shape_at.append(_face.find_blend_shape_by_name(shape))
	_blink_l_at = _face.find_blend_shape_by_name(&"Expr_Blink_L")
	_blink_r_at = _face.find_blend_shape_by_name(&"Expr_Blink_R")
	_sweat_run_at = _face.find_blend_shape_by_name(&"Expr_Sweat_Run")
	var skel: Skeleton3D = princess.appearance.get_skeleton()
	_eye_l = skel.find_bone("Eye_L")
	_eye_r = skel.find_bone("Eye_R")
	_head = skel.find_bone("Head")
	_paint_mouth()
	princess.appearance_applied.connect(_on_appearance_applied)
	skel.child_order_changed.connect(_stand_behind_controller, CONNECT_DEFERRED)


## The animation sets her head, cloth and hair follow it, so this comes in between, also after others have moved the nodes.
func _stand_behind_controller() -> void:
	var ac: PrincessAnimationController = _princess.get_animation_controller()
	if ac == null or not is_instance_valid(ac) or ac.get_parent() != get_parent() or get_index() == ac.get_index() + 1:
		return
	get_parent().move_child(self, ac.get_index() + (1 if get_index() > ac.get_index() else 0))


## Shows a look and holds it. A new look replaces the one before, and so does the face of her next charge, blow or shot.
## at_once: without the two or three frames on the way, and nothing but a new look replaces it
func show_look(look: Look, hold_sec: float, strength: float = 1.0, at_once: bool = false) -> void:
	_look = look
	_look_left_sec = hold_sec
	_look_strength = strength
	_look_stays = at_once
	_next_in_sec = 0.0
	if at_once:
		_set_goal(look, strength)
		_now = _goal.duplicate()
		_blink_age = -1.0
		_blink_wait = maxf(_blink_wait, 0.8)


## Shows a look a moment later, unless another one comes before it.
func show_look_soon(look: Look, wait_sec: float, hold_sec: float) -> void:
	_next_look = look
	_next_in_sec = wait_sec
	_next_hold_sec = hold_sec


## Also takes back a look that show_look_soon() has asked for.
func end_look() -> void:
	_look_left_sec = 0.0
	_look_stays = false
	_next_in_sec = 0.0


func get_look() -> Look:
	return _look if _look_left_sec > 0.0 else _mood()


## Steering of her mount, -1 to 1, positive to the left. Call it in every physics step.
func look_into_turn(steer: float) -> void:
	_steer = clampf(steer, -1.0, 1.0)
	_steer_left_sec = 0.12


func blink() -> void:
	if _blink_age < 0.0:
		_blink_age = 0.0


func _paint_mouth() -> void:
	for i: int in _face.mesh.get_surface_count():
		var m: Material = _face.mesh.surface_get_material(i)
		var part: String = m.resource_name.to_lower() if m != null else ""
		if part.contains("mouth_line") or part.contains("sweat"):
			var flat: StandardMaterial3D = StandardMaterial3D.new()
			flat.resource_name = m.resource_name
			flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			flat.cull_mode = BaseMaterial3D.CULL_DISABLED
			flat.albedo_color = MOUTH_LINE_COLOR if part.contains("mouth_line") else SWEAT_LIGHT
			flat.vertex_color_use_as_albedo = part.contains("sweat")
			flat.vertex_color_is_srgb = true
			_face.set_surface_override_material(i, flat)
		elif part.contains("mouth"):
			_mouth = ShaderMaterial.new()
			_mouth.shader = MOUTH_SHADER
			_mouth.set_shader_parameter("paint", load(MOUTH_PAINT))
			_face.set_surface_override_material(i, _mouth)


## Her sliders have just been set, which also puts every shape of a look back to zero.
func _on_appearance_applied(profile: PrincessProfile) -> void:
	_sent.clear()
	_lid_way = 1.0
	for slider: String in LID_WAY:
		_lid_way += profile.get_morph(slider) * float(LID_WAY[slider])


func _process_modification_with_delta(delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null or _face == null:
		return
	var dt: float = 0.0 if still else clampf(delta, 0.0, 0.1)
	_ease_look(dt)
	_step_blink(dt)
	if not _face.is_visible_in_tree(): # her looks go on meanwhile, so that none waits until she is seen again
		_facing_before = INF
		return
	if not still:
		_turn_eyes_and_head(skel, dt)
	_sweat_sec = _sweat_sec + dt if _now[SWEAT] > 0.3 else 0.0
	_show()


## What her look is while no moment asks for another one
func _mood() -> Look:
	_mood_strength = 1.0
	var ac: PrincessAnimationController = _princess.get_animation_controller()
	if ac == null or not is_instance_valid(ac):
		return Look.CALM
	if ac.is_melee_charging():
		return Look.GRITTED if ac.get_melee_charge_ratio() > 0.85 else Look.FOCUSED
	if ac.is_melee_attacking():
		var clip: StringName = ac.get_active_melee_clip()
		if ac.get_active_melee_fraction() > ac.get_melee_contact_fraction(clip) + 0.18:
			return Look.FOCUSED
		_mood_strength = 1.0 if String(clip).contains("heavy") or ac.last_melee_charge_tier > 0 else 0.6
		return Look.SHOUT
	if ac.is_bow_aiming_or_drawing() or ac.is_couched_lance_active():
		return Look.FOCUSED
	return Look.CALM


## True in the step in which she begins to charge, to strike or to aim.
func _starts_a_blow() -> bool:
	var ac: PrincessAnimationController = _princess.get_animation_controller()
	var now: Vector2 = Vector2.ZERO # what she does, and how far along her blow is
	if ac != null and is_instance_valid(ac):
		if ac.is_melee_charging():
			now.x = 1.0
		elif ac.is_bow_aiming_or_drawing() or ac.is_couched_lance_active() or ac.get_active_melee_clip() == COUCHED_LANCE:
			now.x = 3.0 # the thrust that ends a couched lance belongs to it
		elif ac.is_melee_attacking():
			now = Vector2(2.0, ac.get_active_melee_fraction())
	var starts: bool = now.x > 0.0 and (now.x != _blow_before.x or now.y < _blow_before.y - 0.05)
	_blow_before = now
	return starts


func _set_goal(look: Look, strength: float) -> void:
	var shapes: Dictionary = LOOKS[look]
	for i: int in CHANNELS:
		_goal[i] = float(shapes.get(SHAPES[i] if i < SHAPES.size() else i, 0.0)) * strength


func _ease_look(dt: float) -> void:
	if still:
		_look_left_sec = 0.0
		_next_in_sec = 0.0
		_set_goal(Look.CALM, 1.0)
		_now = _goal.duplicate()
		return
	if _starts_a_blow() and not _look_stays:
		end_look()
	if _next_in_sec > 0.0:
		_next_in_sec -= dt
		if _next_in_sec <= 0.0:
			show_look(_next_look, _next_hold_sec)
	var held: bool = _look_left_sec > 0.0
	var look: Look = get_look()
	_look_left_sec -= dt
	_set_goal(look, _look_strength if held else _mood_strength)
	for i: int in CHANNELS:
		var comes: bool = absf(_goal[i]) > absf(_now[i])
		var sec: float = (SNAP_SEC if comes else LEAVE_SEC) if held and look not in SOFT_LOOKS else MOOD_SEC
		_now[i] = lerpf(_now[i], _goal[i], 1.0 - exp(-dt / sec))


func _step_blink(dt: float) -> void:
	if _blink_age >= 0.0:
		_blink_age += dt
		if _blink_age > BLINK_CLOSE_SEC + BLINK_SHUT_SEC + BLINK_OPEN_SEC:
			_blink_age = -1.0
			_blink_wait = 0.10 if _rng.randf() < BLINK_TWICE else _rng.randf_range(BLINK_WAIT_SEC.x, BLINK_WAIT_SEC.y)
		return
	_blink_wait -= dt
	if _blink_wait <= 0.0:
		_blink_age = 0.0


func _blink_now() -> float:
	if still or _blink_age < 0.0:
		return 0.0
	var opening: float = clampf((_blink_age - BLINK_CLOSE_SEC - BLINK_SHUT_SEC) / BLINK_OPEN_SEC, 0.0, 1.0)
	return minf(_blink_age / BLINK_CLOSE_SEC, 1.0) * (1.0 - smoothstep(0.0, 1.0, opening))


func _turn_eyes_and_head(skel: Skeleton3D, dt: float) -> void:
	var back: Vector3 = skel.global_basis.z
	var facing: float = atan2(back.x, back.z)
	if _facing_before != INF and dt > 0.0:
		var turned: float = clampf(angle_difference(_facing_before, facing) / dt, -8.0, 8.0)
		_turn_rad_sec = lerpf(_turn_rad_sec, turned, 1.0 - exp(-dt / 0.12))
	_facing_before = facing
	_steer_left_sec -= dt
	if _steer_left_sec <= 0.0:
		_steer = 0.0
	var gaze_in: bool = absf(_steer) > absf(_steer_gaze) or _steer * _steer_gaze < 0.0
	_steer_gaze = lerpf(_steer_gaze, _steer, 1.0 - exp(-dt / (GAZE_IN_SEC if gaze_in else GAZE_OUT_SEC)))

	var head_pose: Transform3D = skel.get_bone_global_pose(_head)
	var turn: float = clampf(_steer_gaze + _turn_rad_sec / FULL_TURN_RAD_SEC, -1.0, 1.0)
	var to_camera: Vector2 = _way_to_camera(skel.global_transform * head_pose)
	_glance_left_sec -= dt
	if _glance_left_sec <= 0.0:
		_choose_glance(to_camera.is_finite())
	var at_camera: bool = to_camera.is_finite() and _looks_back and absf(turn) < 0.25
	var want: Vector2 = to_camera if at_camera else Vector2(turn * TURN_GAZE_DEG, 0.0) + _glance_deg

	# While she aims or strikes, the animation leads her head and only her eyes are free.
	var ac: PrincessAnimationController = _princess.get_animation_controller()
	var head_free: bool = head_follows and (ac == null or not (ac.is_bow_aiming_or_drawing() or ac.is_melee_attacking() or ac.is_melee_charging()))
	var head_goal: Vector2 = (want * HEAD_SHARE).clamp(-HEAD_MOST, HEAD_MOST) if head_free else Vector2.ZERO
	_head_deg = _head_deg.lerp(head_goal, 1.0 - exp(-dt / HEAD_SEC))
	# Drawn eyes seem to look at everybody who stands before them, so for the camera they hardly have to turn.
	var eyes_goal: Vector2 = (want - _head_deg) * (CAMERA_EYES if at_camera else 1.0)
	_eyes_deg = _eyes_deg.lerp(eyes_goal.clamp(-EYES_MOST, EYES_MOST), 1.0 - exp(-dt / EYES_SEC))

	skel.set_bone_pose_rotation(_head, _turn(_head_deg) * skel.get_bone_pose_rotation(_head))
	skel.set_bone_pose_rotation(_eye_l, _turn(_eyes_deg))
	skel.set_bone_pose_rotation(_eye_r, _turn(_eyes_deg))


static func _turn(deg: Vector2) -> Quaternion:
	return Quaternion(Vector3.UP, deg_to_rad(deg.x)) * Quaternion(Vector3.RIGHT, deg_to_rad(deg.y))


## Where the camera is as seen from her head, in degrees to her left and up. Not finite if it is far away or beside her.
func _way_to_camera(head_ws: Transform3D) -> Vector2:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return Vector2.INF
	var there: Vector3 = head_ws.basis.orthonormalized().inverse() * (cam.global_position - head_ws.origin) - Vector3(0.0, 0.06, 0.0)
	var way: Vector2 = Vector2(rad_to_deg(atan2(-there.x, -there.z)), rad_to_deg(atan2(there.y, Vector2(there.x, there.z).length())))
	return way if there.length() < CAMERA_NEAR_M and absf(way.x) < CAMERA_SIDE_DEG else Vector2.INF


## Eyes never rest on one point for long.
func _choose_glance(camera_near: bool) -> void:
	_looks_back = camera_near and (not _looks_back or not head_follows or _rng.randf() < 0.35)
	if _looks_back:
		_glance_left_sec = _rng.randf_range(2.5, 6.0)
		if smiles_at_camera and _look_left_sec <= 0.0 and _rng.randf() < 0.6:
			show_look(Look.SMILE, 2.4)
		return
	_glance_left_sec = _rng.randf_range(0.6, 1.3) if camera_near else _rng.randf_range(0.8, 2.6)
	_glance_deg = Vector2(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-3.0, 2.0))
	if camera_near:
		_glance_deg.x = signf(_glance_deg.x) * _rng.randf_range(9.0, 15.0)


func _show() -> void:
	var shut: float = _blink_now()
	for i: int in SHAPES.size():
		var w: float = _now[i]
		if i <= JOY_R:
			w *= _lid_way
		elif i <= LAST_EYE_SHAPE:
			w *= 1.0 - shut
		elif i == SMIRK_SLIDER and _princess.current_profile != null:
			w = maxf(w, _princess.current_profile.get_morph("Mouth_Smirk_R"))
		_send_shape(_shape_at[i], w)
	_send_shape(_blink_l_at, shut * _lid_way * (1.0 - _now[JOY_L]))
	_send_shape(_blink_r_at, shut * _lid_way * (1.0 - _now[JOY_R]))
	_send_shape(_sweat_run_at, _now[SWEAT] * smoothstep(0.0, SWEAT_RUNS_SEC, _sweat_sec - SWEAT_STANDS_SEC))

	var open: float = 0.0
	for i: int in OPEN_MOUTHS:
		open += _now[i]
	_send_mouth(1.0 - smoothstep(0.02, 0.16, open), _now[GRIT])
	var profile: PrincessProfile = _princess.current_profile
	if profile == null:
		return
	_send_brow("brow_arch", profile.get_morph("Brow_Arch") + _now[ARCH])
	_send_brow("brow_tilt", profile.get_morph("Brow_Tilt") + _now[TILT])
	_send_brow("brow_pos_y", profile.brow_pos_y + _now[HEIGHT])
	if _is_new("blush", profile.blush_intensity + _now[BLUSH]):
		for m: ShaderMaterial in _princess.get_face_materials():
			m.set_shader_parameter("blush_intensity", clampf(profile.blush_intensity + _now[BLUSH], 0.0, 1.0))


## Leaves out steps too small to see, but not the last one to 0 or 1: her shader takes a line of 0.998 for an open mouth.
func _is_new(what: Variant, value: float) -> bool:
	var before: float = float(_sent.get(what, INF))
	if before == value or (absf(before - value) < 0.002 and value != 0.0 and value != 1.0):
		return false
	_sent[what] = value
	return true


func _send_shape(at: int, weight: float) -> void:
	if at >= 0 and _is_new(at, weight):
		_face.set_blend_shape_value(at, weight)


func _send_mouth(line_shown: float, gritted: float) -> void:
	if _is_new("line", line_shown):
		for m: ShaderMaterial in _princess.get_face_materials():
			m.set_shader_parameter("mouth_line_shown", line_shown)
	if _mouth != null and _is_new("gritted", gritted):
		_mouth.set_shader_parameter("gritted", gritted)


func _send_brow(what: String, value: float) -> void:
	if _is_new(what, value):
		for m: ShaderMaterial in _princess.get_face_materials() + _princess.get_stencil_brow_materials():
			m.set_shader_parameter(what, value)
