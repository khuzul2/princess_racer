extends SceneTree

# The quiver has to lie on her right hip with its strap to her belt. It must not float behind her, and it must not sink
# into her or her clothes. Measured on the finished pose with different clothes and bodies, on foot and in the saddle,
# while she draws the bow. In the saddle her skirt sways, so the gap is the mean of several looks, and the check needs
# --fixed-fps 60 to give the same numbers on every run. Wide skirts billow up there, so they are only measured on foot.
# The last part is about the time in which she doesn't aim: the place has to follow her clothes and the mount by itself.

## Between the strap and her clothes. The strap itself is 1 cm thick.
const MAX_GAP_M: float = 0.07
const MAX_SINK_M: float = 0.05
## Counted from straight behind her over her right side, and the height above the middle of her hips.
const RIGHT_HIP_DEG: Vector2 = Vector2(40.0, 80.0)
const HEIGHT_M: Vector2 = Vector2(-0.20, 0.0)
const HABIT: Dictionary = {
	"INNER_TOP": &"inner_01a_royal_jabot_poet", "MID_TOP": &"mid_01a_royal_brocade_corset", "OUTER_COAT": &"outer_03b_cropped_matador_bolero",
	"BOTTOM": &"bottom_02b_boxpleat_laced_skort", "LEGWEAR": &"leg_01b_twinbow_thigh_highs", "SHOES": &"shoe_01a_courser_buckled_boots",
}
const TROUSERS: Dictionary = {"BOTTOM": &"bottom_08a_swashbuckler_sash_trousers"}
const BALL_GOWN: Dictionary = {"BOTTOM": &"bottom_01a_highlow_ballgown_skirt"}
const NARROW_HIPS: Dictionary = {"Body_Hip_Width": -0.40, "Body_Glute_Volume": -0.30, "Body_Thigh_Fullness": -0.35}
const WIDE_HIPS: Dictionary = {"Body_Hip_Width": 1.0, "Body_Glute_Volume": 1.0, "Body_Thigh_Fullness": 1.0}
# Name, other clothes than the riding habit, body
const CASES: Array[Array] = [
	["riding habit", {}, {}],
	["no jacket", {"OUTER_COAT": &"none"}, {}],
	["long coat", {"OUTER_COAT": &"outer_01a_open_cavalier_longcoat"}, {}],
	["trousers", TROUSERS, {}],
	["bloomers", {"BOTTOM": &"bottom_05b_lace_pumpkin_bloomers"}, {}],
	["curvy", {}, {"height_meters": 1.62, "stocky_slender": 0.15, "fat_mass": 0.92}],
	["strong and tall", {}, {"height_meters": 1.78, "muscle_mass": 0.92}],
	["small and slender", {}, {"height_meters": 1.48, "stocky_slender": -0.8}],
	["narrow hips", {}, NARROW_HIPS],
	["narrow hips in trousers", TROUSERS, NARROW_HIPS],
	["wide hips", {}, WIDE_HIPS],
]
const WIDE_SKIRTS: Array[Array] = [
	["ball gown", BALL_GOWN, {}],
	["armored skirt", {"BOTTOM": &"bottom_06a_armored_tasset_skirt"}, {}],
	["handkerchief skirt", {"BOTTOM": &"bottom_07b_arcane_ombre_handkerchief"}, {}],
	["split skirt", {"BOTTOM": &"bottom_03a_centersplit_riding_skirt"}, {}],
	["court ballgown", {"BOTTOM": &"dress_01a_rose_court_ballgown"}, {}],
	["sundress", {"BOTTOM": &"dress_02a_meadow_sundress"}, {}],
	["star gown", {"BOTTOM": &"dress_03a_midnight_star_gown"}, {}],
	["riding dress", {"BOTTOM": &"dress_04a_ranger_riding_dress"}, {}],
]
const ANGLES: int = 72
const HEIGHTS: int = 45
const LOWEST_M: float = -0.40
const STEP_M: float = 0.02


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var errors: PackedStringArray = PackedStringArray()
	for mount_id: String in ["", "mount_horse"]:
		var pc: PrincessCharacter = PrincessCharacter.new()
		get_root().add_child(pc)
		pc.ensure_initialized()
		pc.apply_profile(_profile({}, {}))
		if not mount_id.is_empty():
			_add_mount(mount_id).attach_live_rider(pc)
		pc.equip_training_weapon(&"wooden_bow")
		var anim: PrincessAnimationController = pc.ensure_animation_controller()
		anim.is_mounted_mode = not mount_id.is_empty()
		anim.deterministic_clip_override = &"anim_mount_bow_parthian_aim_release" if anim.is_mounted_mode else &"anim_bow_aim_hold"
		anim.deterministic_clip_time_sec = anim.get_clip_length(anim.deterministic_clip_override) * 0.45
		for row: Array in CASES if anim.is_mounted_mode else CASES + WIDE_SKIRTS:
			var label: String = "%s, %s" % [row[0], "on foot" if mount_id.is_empty() else "in the saddle"]
			pc.apply_profile(_profile(row[1] as Dictionary, row[2] as Dictionary))
			var gap: float = 0.0
			var fault: String = ""
			var looks: int = 6 if anim.is_mounted_mode else 1
			for _look: int in range(looks):
				for _i: int in range(15):
					await process_frame
				var found: Array = await _look_at_quiver(pc)
				gap += float(found[0]) / float(looks)
				fault = String(found[1]) if fault.is_empty() else fault
			if fault.is_empty() and (gap > MAX_GAP_M or gap < -MAX_SINK_M):
				fault = "it floats" if gap > 0.0 else "it sinks in"
			print("[headless_quiver_verify] %s: %s, %.1f cm %s%s" % [
				"PASS" if fault.is_empty() else "FAIL", label, absf(gap) * 100.0, "off her clothes" if gap >= 0.0 else "inside her clothes",
				"" if fault.is_empty() else ": " + fault,
			])
			if not fault.is_empty():
				errors.append("%s: %s" % [label, fault])
	await _check_without_aiming(errors)
	print("[headless_quiver_verify] %s" % ("PASS: the quiver lies on her hip in all cases" if errors.is_empty() else "FAIL: " + "; ".join(errors)))
	quit(0 if errors.is_empty() else 1)


## While she aims, the pose sets the place in every frame. Otherwise every change has to set it.
func _check_without_aiming(errors: PackedStringArray) -> void:
	var pc: PrincessCharacter = PrincessCharacter.new()
	get_root().add_child(pc)
	pc.ensure_initialized()
	pc.apply_profile(_profile(BALL_GOWN, {}))
	pc.equip_training_weapon(&"wooden_bow")
	var quiver: Node3D = pc.get("_equipped_quiver_node") as Node3D
	var mount: MountCharacter = _add_mount("mount_horse")
	var ground: Node3D = Node3D.new()
	get_root().add_child(ground)
	var before: Transform3D = Transform3D.IDENTITY
	var is_mounted: bool = false
	for step: String in [
		"with the bow just taken", "after a change of clothes", "after a change of her body", "after mounting",
		"after a change of clothes in the saddle", "with the bow taken in the saddle", "after getting off",
	]:
		match step:
			"after a change of clothes":
				pc.apply_profile(_profile(TROUSERS, {}))
			"after a change of her body":
				pc.apply_profile(_profile(TROUSERS, WIDE_HIPS))
			"after mounting":
				mount.attach_live_rider(pc)
				is_mounted = true
			"after a change of clothes in the saddle":
				pc.apply_profile(_profile(BALL_GOWN, {}))
			"with the bow taken in the saddle":
				pc.clear_training_weapon()
				pc.equip_training_weapon(&"wooden_bow")
				quiver = pc.get("_equipped_quiver_node") as Node3D
				# The new quiver has the same place as the one before
				before = Transform3D.IDENTITY
			"after getting off":
				mount.detach_live_rider(ground)
				is_mounted = false
		for _i: int in range(4):
			await process_frame
		var now: Transform3D = quiver.transform
		pc.set_quiver_mounted_posture(is_mounted)
		var is_good: bool = now.is_equal_approx(quiver.transform) and not now.is_equal_approx(before)
		print("[headless_quiver_verify] %s: in its place %s" % ["PASS" if is_good else "FAIL", step])
		if not is_good:
			errors.append("not in its place " + step)
		before = now


func _add_mount(mount_id: String) -> MountCharacter:
	var mount: MountCharacter = (load("res://scenes/entities/mount_character.tscn") as PackedScene).instantiate() as MountCharacter
	get_root().add_child(mount)
	mount.load_mount(load("res://data/mounts/%s.tres" % mount_id) as MountData)
	return mount


func _profile(clothes: Dictionary, body: Dictionary) -> PrincessProfile:
	var prof: PrincessProfile = PrincessProfile.new()
	for slot: String in HABIT:
		prof.set_equipped_item(slot, clothes.get(slot, HABIT[slot]) as StringName)
	for key: String in body:
		if key.begins_with("Body_"):
			prof.set_morph(key, float(body[key]))
		else:
			prof.set(key, body[key])
	return prof


## The gap at the strap and what is wrong with the place. The finished pose can only be read while the skeleton reports it.
func _look_at_quiver(pc: PrincessCharacter) -> Array:
	var skel: Skeleton3D = pc.appearance.get_skeleton()
	var found: Array = []
	var on_pose: Callable = func() -> void:
		if found.is_empty():
			found.append(_measure_gap(pc, skel))
			found.append(_get_place_fault(pc, skel))
	skel.skeleton_updated.connect(on_pose)
	while found.is_empty():
		await process_frame
	skel.skeleton_updated.disconnect(on_pose)
	return found


func _get_place_fault(pc: PrincessCharacter, skel: Skeleton3D) -> String:
	var hips: Transform3D = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hips"))
	var lying: Transform3D = hips.affine_inverse() * (pc.get("_equipped_quiver_node") as Node3D).global_transform
	var around_deg: float = rad_to_deg(atan2(lying.origin.x, lying.origin.z))
	if around_deg < RIGHT_HIP_DEG.x or around_deg > RIGHT_HIP_DEG.y or lying.origin.y < HEIGHT_M.x or lying.origin.y > HEIGHT_M.y:
		return "it isn't on her right hip"
	if lying.basis.determinant() < 0.0:
		return "it is mirrored"
	var up: Vector3 = lying.basis.y.normalized()
	var outwards: Vector3 = Vector3(lying.origin.x, 0.0, lying.origin.z).normalized()
	if up.y < 0.75:
		return "it doesn't hang upright"
	if up.dot(outwards) > 0.0:
		return "the lower end lies nearer to her than the opening"
	if up.dot(outwards.cross(Vector3.UP)) < 0.0:
		return "the arrows lean to the front"
	# The strap is on the -X side of the model.
	if lying.basis.x.normalized().dot(outwards) < 0.75:
		return "the strap doesn't face her belt"
	return ""


func _measure_gap(pc: PrincessCharacter, skel: Skeleton3D) -> float:
	var quiver: Node3D = pc.get("_equipped_quiver_node") as Node3D
	var hips_inv: Transform3D = (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hips"))).affine_inverse()
	var outline: PackedFloat32Array = PackedFloat32Array()
	outline.resize(ANGLES * HEIGHTS)
	for mi: MeshInstance3D in pc.appearance.get_mesh_instances():
		if mi.mesh != null and mi.skin != null and mi.is_visible_in_tree():
			_add_to_outline(outline, mi, skel, hips_inv * skel.global_transform)
	var gap: float = INF
	for n: Node in quiver.find_children("*", "MeshInstance3D", true, false):
		var qm: MeshInstance3D = n as MeshInstance3D
		var to_quiver: Transform3D = quiver.global_transform.affine_inverse() * qm.global_transform
		for si: int in range(qm.mesh.get_surface_count()):
			for v: Vector3 in (qm.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var on_tube: Vector3 = to_quiver * v
				if on_tube.y < -0.15 or on_tube.y > 0.12:
					continue
				var p: Vector3 = hips_inv * quiver.global_transform * on_tube
				var cell: int = _cell(p)
				if cell >= 0 and outline[cell] > 0.0:
					gap = minf(gap, Vector2(p.x, p.z).length() - outline[cell])
	return gap


func _cell(p: Vector3) -> int:
	var row: int = floori((p.y - LOWEST_M) / STEP_M)
	if row < 0 or row >= HEIGHTS:
		return -1
	return posmod(floori(rad_to_deg(atan2(p.x, p.z)) * ANGLES / 360.0), ANGLES) * HEIGHTS + row


## The largest distance of the surface from the middle of the hips, for every direction and height.
func _add_to_outline(outline: PackedFloat32Array, mi: MeshInstance3D, skel: Skeleton3D, to_hips: Transform3D) -> void:
	var bone_xf: Array[Transform3D] = []
	for b: int in range(mi.skin.get_bind_count()):
		var bone: int = mi.skin.get_bind_bone(b)
		if bone < 0:
			bone = skel.find_bone(mi.skin.get_bind_name(b))
		bone_xf.append(to_hips * skel.get_bone_global_pose(maxi(0, bone)) * mi.skin.get_bind_pose(b))
	var is_relative: bool = (mi.mesh as ArrayMesh).blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
	for si: int in range(mi.mesh.get_surface_count()):
		var arr: Array = mi.mesh.surface_get_arrays(si)
		var rest: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var vs: PackedVector3Array = rest.duplicate()
		var shapes: Array = mi.mesh.surface_get_blend_shape_arrays(si)
		for s: int in range(shapes.size()):
			var weight: float = mi.get_blend_shape_value(s)
			if absf(weight) > 0.001:
				var moved: PackedVector3Array = (shapes[s] as Array)[Mesh.ARRAY_VERTEX]
				for i: int in range(vs.size()):
					vs[i] += (moved[i] if is_relative else moved[i] - rest[i]) * weight
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		@warning_ignore("integer_division")
		var per_vertex: int = bones.size() / vs.size()
		for i: int in range(vs.size()):
			var p: Vector3 = Vector3.ZERO
			for k: int in range(i * per_vertex, (i + 1) * per_vertex):
				if weights[k] > 0.0:
					p += (bone_xf[bones[k]] * vs[i]) * weights[k]
			vs[i] = p
		var index: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for t: int in range(0, index.size(), 3):
			var a: Vector3 = vs[index[t]]
			var ab: Vector3 = vs[index[t + 1]] - a
			var ac: Vector3 = vs[index[t + 2]] - a
			if absf(a.y) > 0.6:
				continue
			var steps: int = clampi(ceili(maxf(ab.length(), ac.length()) / 0.015), 1, 20)
			for u: int in range(steps + 1):
				for w: int in range(steps + 1 - u):
					var p: Vector3 = a + (ab * u + ac * w) / steps
					var cell: int = _cell(p)
					if cell >= 0:
						outline[cell] = maxf(outline[cell], Vector2(p.x, p.z).length())
