extends SceneTree
## Checks the princess's living face (scripts/character/princess_living_face.gd):
##   F1  it is her own face: same points, pictures and bones as in the locked model, and all shapes of the sliders
##   F2  every look shows, and leaves her face again
##   F3  she blinks, and her lids close all the way, also with sliders that change her eyes
##   F4  into a turn her eyes go first and her head follows, to the right side
##   F5  her face stands between animation and cloth, and holds still for the card pictures
## Run: godot --headless --fixed-fps 60 --script res://tools/headless_living_face_verify.gd

const BASE_GLB: String = "res://assets/characters/princess_base/base_princess.glb"

var _failed: int = 0
var _princess: PrincessCharacter = null
var _lf: PrincessLivingFace = null
var _face: MeshInstance3D = null
var _skel: Skeleton3D = null
var _head_seen: Vector2 = Vector2.ZERO # how far her head and eyes are really turned, in degrees to her left and up
var _eyes_seen: Vector2 = Vector2.ZERO


func _initialize() -> void:
	await process_frame
	_princess = (load("res://scenes/entities/princess_character.tscn") as PackedScene).instantiate() as PrincessCharacter
	root.add_child(_princess)
	_princess.ensure_initialized()
	_princess.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
	_princess.apply_profile(PrincessProfile.new(), true)
	_lf = _princess.living_face
	_face = _princess.get_rig_root().find_child("Princess_Face", true, false) as MeshInstance3D
	_skel = _lf.get_skeleton()
	_skel.skeleton_updated.connect(_see_bones)
	await _frames(10)
	_check_own_face()
	_check_open_mouths()
	await _check_looks()
	await _check_blink()
	await _check_turn()
	await _check_place_and_stillness()
	print("[headless_living_face_verify] %s" % ("ALL PASS" if _failed == 0 else "%d FAILED" % _failed))
	quit(1 if _failed > 0 else 0)


func _frames(n: int) -> void:
	for _i: int in n:
		await process_frame


func _assert(ok: bool, what: String) -> void:
	print("  %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failed += 1


## Only inside this signal the bones hold what the modifiers did to them.
func _see_bones() -> void:
	var head: int = _skel.find_bone("Head")
	_head_seen = _degrees(_skel.get_bone_pose_rotation(head) * _skel.get_bone_rest(head).basis.get_rotation_quaternion().inverse())
	_eyes_seen = _degrees(_skel.get_bone_pose_rotation(_skel.find_bone("Eye_L")))


func _degrees(turn: Quaternion) -> Vector2:
	var way: Vector3 = turn * Vector3.FORWARD
	return Vector2(rad_to_deg(atan2(-way.x, -way.z)), rad_to_deg(asin(clampf(way.y, -1.0, 1.0))))


func _shape(shape: String) -> float:
	return _face.get_blend_shape_value(_face.find_blend_shape_by_name(shape))


func _check_own_face() -> void:
	var scene: Node = (load(BASE_GLB) as PackedScene).instantiate()
	var own: ArrayMesh = (scene.find_child("Princess_Face", true, false) as MeshInstance3D).mesh as ArrayMesh
	var living: ArrayMesh = _face.mesh as ArrayMesh
	var strange: int = 0
	var same: bool = living.get_surface_count() >= own.get_surface_count()
	for s: int in own.get_surface_count() if same else 0:
		var a: Array = own.surface_get_arrays(s)
		var b: Array = living.surface_get_arrays(s)
		same = same and a[Mesh.ARRAY_VERTEX].size() == b[Mesh.ARRAY_VERTEX].size() and a[Mesh.ARRAY_INDEX].size() == b[Mesh.ARRAY_INDEX].size()
		var points: Dictionary = {} # the import may put them in another order
		for i: int in a[Mesh.ARRAY_VERTEX].size():
			points[_point(a, i)] = true
		for i: int in b[Mesh.ARRAY_VERTEX].size():
			strange += 0 if points.has(_point(b, i)) else 1
	_assert(same and strange == 0, "F1 the face has the points, normals, pictures and bones of the locked model (%d differ)" % strange)
	var missing: PackedStringArray = PackedStringArray()
	for i: int in own.get_blend_shape_count():
		if living.get_blend_shape_name(i) != own.get_blend_shape_name(i):
			missing.append(own.get_blend_shape_name(i))
	_assert(missing.is_empty(), "F1 all %d shapes of the sliders are there in the same order %s" % [own.get_blend_shape_count(), ", ".join(missing)])
	for shape: StringName in PrincessLivingFace.SHAPES:
		if _face.find_blend_shape_by_name(shape) < 0:
			missing.append(shape)
	_assert(missing.is_empty(), "F1 all shapes of the looks are there %s" % ", ".join(missing))
	scene.free()
	_check_lower_teeth(living)


## An anime mouth shows no lower teeth: they shrink to a point inside it, or a small jaw would let them out through her chin.
func _check_lower_teeth(living: ArrayMesh) -> void:
	for s: int in living.get_surface_count():
		if living.surface_get_material(s).resource_name != "mat_face_mouth":
			continue
		var pictures: PackedVector2Array = living.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV]
		var shapes: Array[Array] = living.surface_get_blend_shape_arrays(s)
		for shape: String in ["Expr_Mouth_A", "Expr_Mouth_O", "Expr_Mouth_Joy", "Expr_Mouth_Shout"]:
			var moved: PackedVector3Array = shapes[_face.find_blend_shape_by_name(shape)][Mesh.ARRAY_VERTEX]
			var box: AABB = AABB()
			var count: int = 0
			for i: int in moved.size():
				if pictures[i].x < 0.4 and pictures[i].y >= 0.25 and pictures[i].y < 0.5:
					box = AABB(moved[i], Vector3.ZERO) if count == 0 else box.expand(moved[i])
					count += 1
			_assert(count > 50 and box.get_longest_axis_size() < 0.0005, "F1 %s hides her lower teeth (%d points within %.2f mm)" % [shape, count, 1000.0 * box.get_longest_axis_size()])
		return
	_assert(false, "F1 the inside of her mouth is there")


## Shapes of an open mouth that add up to more than 1 would bring the lower teeth out again, upside down.
func _check_open_mouths() -> void:
	for look: PrincessLivingFace.Look in PrincessLivingFace.LOOKS:
		var sum: float = 0.0
		for i: int in PrincessLivingFace.OPEN_MOUTHS:
			sum += float(PrincessLivingFace.LOOKS[look].get(PrincessLivingFace.SHAPES[i], 0.0))
		_assert(sum < 1.001, "F1 %s opens her mouth with %.2f of one shape" % [PrincessLivingFace.Look.keys()[look], sum])


func _point(arrays: Array, i: int) -> Array:
	return [arrays[Mesh.ARRAY_VERTEX][i], arrays[Mesh.ARRAY_NORMAL][i], arrays[Mesh.ARRAY_TEX_UV][i], arrays[Mesh.ARRAY_BONES][i * 4]]


func _check_looks() -> void:
	_lf._blink_age = -1.0
	_lf._blink_wait = 1000.0 # a blink would hide the shapes of her eyes
	for look: PrincessLivingFace.Look in PrincessLivingFace.LOOKS:
		_lf.show_look(look, 5.0)
		await _frames(50)
		var off: float = _off_from(look)
		var from_calm: float = _off_from(PrincessLivingFace.Look.CALM)
		_assert(off < 0.02 and _lf.get_look() == look and (look == PrincessLivingFace.Look.CALM or from_calm > 0.3), "F2 %s shows (off by %.3f, %.2f from her calm face)" % [PrincessLivingFace.Look.keys()[look], off, from_calm])
	_lf.end_look()
	await _frames(60)
	var left: float = _off_from(PrincessLivingFace.Look.CALM)
	_assert(left < 0.02 and _lf.get_look() == PrincessLivingFace.Look.CALM, "F2 the last look has left her face (%.3f)" % left)
	var least: float = 1.0 # below 1 the shader still paints an open mouth
	for look: PrincessLivingFace.Look in [PrincessLivingFace.Look.LAUGH, PrincessLivingFace.Look.GRITTED, PrincessLivingFace.Look.WINCE, PrincessLivingFace.Look.SHOUT]:
		_lf.show_look(look, 0.5)
		await _frames(90)
		for skin: ShaderMaterial in _princess.get_face_materials():
			least = minf(least, float(skin.get_shader_parameter("mouth_line_shown")))
	_assert(least == 1.0, "F2 after each open mouth her lips are shut for the shader too (%.4f)" % least)
	_lf.show_look_soon(PrincessLivingFace.Look.SMIRK, 0.2, 1.0)
	await _frames(6)
	var waits: bool = _lf.get_look() == PrincessLivingFace.Look.CALM
	await _frames(12)
	_assert(waits and _lf.get_look() == PrincessLivingFace.Look.SMIRK, "F2 a look can come a moment later")
	_lf.show_look_soon(PrincessLivingFace.Look.SMIRK, 0.2, 1.0)
	_lf.show_look(PrincessLivingFace.Look.WINCE, 1.0)
	await _frames(20)
	_assert(_lf.get_look() == PrincessLivingFace.Look.WINCE, "F2 a look that waits gives way to a newer one")
	_lf.show_look_soon(PrincessLivingFace.Look.SMIRK, 0.2, 1.0)
	_lf.end_look()
	await _frames(20)
	_assert(_lf.get_look() == PrincessLivingFace.Look.CALM, "F2 ending a look also takes back the one that waits")
	_lf.show_look(PrincessLivingFace.Look.WINCE, 0.3)
	_princess.visible = false
	await _frames(40)
	_princess.visible = true
	_assert(_lf.get_look() == PrincessLivingFace.Look.CALM, "F2 a look runs out while she is hidden")
	var ac: PrincessAnimationController = _princess.ensure_animation_controller()
	var held: Array[bool] = []
	for at_once: bool in [false, true]:
		_lf.show_look(PrincessLivingFace.Look.SMIRK, 5.0, 1.0, at_once)
		await _frames(3)
		ac.begin_melee_charge(&"wooden_sword", false)
		await _frames(3)
		held.append(ac.is_melee_charging() and _lf.get_look() == PrincessLivingFace.Look.SMIRK)
		ac.cancel_melee_charge()
		_lf.end_look()
		await _frames(3)
	_assert(held == [false, true], "F2 her next charge ends a look, but not one that a close-up holds")
	ac.is_mounted_mode = true
	ac.set_mounted_couched_lance(true)
	await _frames(30)
	_lf.show_look(PrincessLivingFace.Look.SMIRK, 5.0)
	ac.set_mounted_couched_lance(false)
	await _frames(90)
	_assert(ac.get_active_melee_clip().is_empty() and _lf.get_look() == PrincessLivingFace.Look.SMIRK, "F2 her smirk after a joust stays while she takes the lance up again")
	ac.is_mounted_mode = false
	_lf.end_look()
	_lf._blink_wait = 1.0


## The largest difference between what her face shows and what the look asks for, with her own brows and blush below it
func _off_from(look: PrincessLivingFace.Look) -> float:
	var wanted: Dictionary = PrincessLivingFace.LOOKS[look]
	var off: float = 0.0
	for shape: StringName in PrincessLivingFace.SHAPES:
		off = maxf(off, absf(_shape(shape) - float(wanted.get(shape, 0.0))))
	var own: PrincessProfile = _princess.current_profile
	var skin: ShaderMaterial = _princess.get_face_materials()[0]
	off = maxf(off, absf(float(skin.get_shader_parameter("brow_arch")) - own.get_morph("Brow_Arch") - float(wanted.get(PrincessLivingFace.ARCH, 0.0))))
	off = maxf(off, absf(float(skin.get_shader_parameter("brow_tilt")) - own.get_morph("Brow_Tilt") - float(wanted.get(PrincessLivingFace.TILT, 0.0))))
	off = maxf(off, absf(float(skin.get_shader_parameter("brow_pos_y")) - own.brow_pos_y - float(wanted.get(PrincessLivingFace.HEIGHT, 0.0))))
	return maxf(off, absf(float(skin.get_shader_parameter("blush_intensity")) - clampf(own.blush_intensity + float(wanted.get(PrincessLivingFace.BLUSH, 0.0)), 0.0, 1.0)))


func _check_blink() -> void:
	var blinks: int = 0
	var shut_before: bool = false
	var most: float = 0.0
	for _i: int in 60 * 14:
		await process_frame
		var lid: float = _shape("Expr_Blink_L")
		most = maxf(most, lid)
		var shut: bool = lid > 0.8
		if shut and not shut_before:
			blinks += 1
		shut_before = shut
	_assert(blinks >= 2 and blinks <= 10 and most > 0.97, "F3 she blinks %d times in 14 s, lids shut to %.2f" % [blinks, most])
	var waits: Array[float] = []
	for _i: int in 4: # as many as stand side by side in a race
		var other: PrincessLivingFace = PrincessLivingFace.new()
		waits.append(other._blink_wait)
		other.free()
	waits.sort()
	var apart: float = INF
	for i: int in 3:
		apart = minf(apart, waits[i + 1] - waits[i])
	_assert(apart > 0.05, "F3 four princesses blink at different times (at least %.2f s apart)" % apart)
	var profile: PrincessProfile = _princess.current_profile.duplicate() as PrincessProfile
	profile.set_morph("Eye_Size", 1.0)
	_princess.apply_profile(profile, false)
	most = 0.0
	_lf._blink_age = -1.0
	_lf.blink()
	for _i: int in 12:
		await process_frame
		most = maxf(most, _shape("Expr_Blink_L"))
	_assert(most > 1.15, "F3 larger eyes need a longer way of the lids (%.2f)" % most)
	_lf.show_look(PrincessLivingFace.Look.LAUGH, 1.0)
	await _frames(20)
	_assert(_shape("Expr_Joy_L") > 1.15 and _shape("Expr_Joy_R") > 1.15, "F3 also when she laughs with her eyes shut (%.2f)" % _shape("Expr_Joy_L"))
	_lf.end_look()
	_princess.apply_profile(PrincessProfile.new(), false)


func _check_turn() -> void:
	for side: float in [1.0, -1.0]:
		await _frames(80)
		_lf._glance_deg = Vector2.ZERO
		_lf._head_deg = Vector2.ZERO # a glance before must not count
		_lf._eyes_deg = Vector2.ZERO
		_lf._glance_left_sec = 5.0
		_lf._looks_back = false
		var eyes_at_3: float = 0.0
		var head_at_3: float = 0.0
		for i: int in 60:
			_lf.look_into_turn(side)
			await process_frame
			if i == 3:
				eyes_at_3 = _eyes_seen.x * side
				head_at_3 = _head_seen.x * side
		var head: float = _head_seen.x * side
		_assert(eyes_at_3 > 4.0 and head_at_3 < eyes_at_3 * 0.5 and head > 8.0, "F4 turn to her %s: after 4 frames eyes %.1f and head %.1f degrees, later head %.1f" % ["left" if side > 0.0 else "right", eyes_at_3, head_at_3, head])
	# Taps on a steering key, as with a keyboard: 4 frames pressed, 12 frames free. Her eyes must not jump with each of them.
	var least: float = INF
	var most: float = 0.0
	for i: int in 160:
		if i % 16 < 4:
			_lf.look_into_turn(1.0)
		else:
			_lf.look_into_turn(0.0)
		await process_frame
		if i >= 96:
			least = minf(least, _eyes_seen.x + _head_seen.x)
			most = maxf(most, _eyes_seen.x + _head_seen.x)
	_assert(least > 3.0 and most - least < 8.0, "F4 taps on a steering key: her gaze stays between %.1f and %.1f degrees" % [least, most])
	# Nothing else moves her head now, so a turn that adds up from frame to frame would show.
	_princess.idle_motion_enabled = false
	_lf._glance_left_sec = 5.0
	_lf._glance_deg = Vector2(15.0, 0.0)
	await _frames(200)
	_assert(_head_seen.x > 5.0 and _head_seen.x < PrincessLivingFace.HEAD_MOST.x + 1.0, "F4 her head stays where she looks (%.1f degrees)" % _head_seen.x)
	_princess.idle_motion_enabled = true


func _check_place_and_stillness() -> void:
	var ac: PrincessAnimationController = _princess.ensure_animation_controller()
	await _frames(3)
	var at_first: int = _lf.get_index() - ac.get_index()
	_lf.get_parent().move_child(_lf, 0)
	await _frames(3)
	_assert(ac.get_parent() == _lf.get_parent() and at_first == 1 and _lf.get_index() == ac.get_index() + 1, "F5 her face comes right after the animation, also after others have moved the nodes (%d, %d)" % [ac.get_index(), _lf.get_index()])
	_lf.still = true
	_lf.show_look(PrincessLivingFace.Look.LAUGH, 5.0)
	await _frames(2)
	var moved: float = 0.0
	var looked: float = 0.0
	var before: PackedFloat32Array = PackedFloat32Array()
	for i: int in _face.get_blend_shape_count():
		before.append(_face.get_blend_shape_value(i))
	for _i: int in 60 * 6:
		await process_frame
		for i: int in before.size():
			moved = maxf(moved, absf(before[i] - _face.get_blend_shape_value(i)))
		looked = maxf(looked, _eyes_seen.length())
	_assert(moved < 0.001 and looked < 0.1 and _off_from(PrincessLivingFace.Look.CALM) < 0.02, "F5 for card pictures she holds still (%.4f, eyes %.2f degrees)" % [moved, looked])
	_lf.still = false
