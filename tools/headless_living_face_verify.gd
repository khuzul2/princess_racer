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


func _initialize() -> void:
	await process_frame
	_princess = (load("res://scenes/entities/princess_character.tscn") as PackedScene).instantiate() as PrincessCharacter
	root.add_child(_princess)
	_princess.ensure_initialized()
	_princess.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
	_princess.apply_profile(PrincessProfile.new(), true)
	_lf = _princess.living_face
	_face = _princess.get_rig_root().find_child("Princess_Face", true, false) as MeshInstance3D
	await _frames(10)
	_check_own_face()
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


func _point(arrays: Array, i: int) -> Array:
	return [arrays[Mesh.ARRAY_VERTEX][i], arrays[Mesh.ARRAY_NORMAL][i], arrays[Mesh.ARRAY_TEX_UV][i], arrays[Mesh.ARRAY_BONES][i * 4]]


func _check_looks() -> void:
	for look: PrincessLivingFace.Look in PrincessLivingFace.LOOKS:
		var wanted: Dictionary = PrincessLivingFace.LOOKS[look]
		_lf.show_look(look, 5.0)
		await _frames(50)
		var off: float = 0.0
		for shape: StringName in PrincessLivingFace.SHAPES:
			if shape != &"Mouth_Smirk_R" and not String(shape).begins_with("Expr_Eye"): # a blink may hide the eyes' shapes
				off = maxf(off, absf(_shape(shape) - float(wanted.get(shape, 0.0))))
		var look_name: String = PrincessLivingFace.Look.keys()[look]
		_assert(off < 0.02 and _lf.get_look() == look, "F2 %s shows (off by %.3f)" % [look_name, off])
	_lf.end_look()
	await _frames(60)
	var calm: Dictionary = PrincessLivingFace.LOOKS[PrincessLivingFace.Look.CALM]
	var left: float = 0.0
	for shape: StringName in PrincessLivingFace.SHAPES:
		left = maxf(left, absf(_shape(shape) - float(calm.get(shape, 0.0))))
	_assert(left < 0.02 and _lf.get_look() == PrincessLivingFace.Look.CALM, "F2 the last look has left her face (%.3f)" % left)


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
				eyes_at_3 = _lf._eyes_deg.x * side
				head_at_3 = _lf._head_deg.x * side
		var head: float = _lf._head_deg.x * side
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
			least = minf(least, _lf._eyes_deg.x + _lf._head_deg.x)
			most = maxf(most, _lf._eyes_deg.x + _lf._head_deg.x)
	_assert(least > 3.0 and most - least < 8.0, "F4 taps on a steering key: her gaze stays between %.1f and %.1f degrees" % [least, most])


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
	var before: PackedFloat32Array = PackedFloat32Array()
	for i: int in _face.get_blend_shape_count():
		before.append(_face.get_blend_shape_value(i))
	for _i: int in 60 * 6:
		await process_frame
	for i: int in _face.get_blend_shape_count():
		moved = maxf(moved, absf(before[i] - _face.get_blend_shape_value(i)))
	_assert(moved < 0.001 and _shape("Expr_Mouth_Joy") < 0.01, "F5 for card pictures she holds still (%.4f)" % moved)
	_lf.still = false
